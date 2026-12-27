"""Where the data of the exported page is from, as HTML: the rows of
src/data/sources.csv that it uses, their notes, and their terms."""
import html
import re

from . import sets

# What the page does not show, of the data of the rows.
UNUSED = {"Distances (parallax)", "Distances (spectral)", "motions",
          "Spectral types", "Radial velocities", "Names (CJK)"}
# What the terms say on other data: a paragraph or an item of a list that
# begins so, with the list below it.
OTHERS = re.compile(r"""^(The[ ]drawings[ ]acknowledge:\n\n(-.*\n?)+
                        |-[ ]The[ ]unnamed[ ]asteroids.*\n)""", re.M | re.X)
PHOSPHOR = "phosphor-mit"


def slug(title):
    return re.sub("[^a-z0-9-]", "", title.lower().replace(" ", "-"))


def sections(file):
    """Title and text of the sections of a Markdown file, by their slugs."""
    parts = re.split(r"^## (.+)\n", file.read_text("utf-8"), flags=re.M)
    return {slug(title): (title, text.strip())
            for title, text in zip(parts[1::2], parts[2::2])}


def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"&lt;(https?://\S+?)&gt;", r'<a href="\1">\1</a>', text)
    return re.sub(r"`([^`]+)`", r"<code>\1</code>", text)


def marked_up(text):
    """The little Markdown that the files have: paragraphs, lists, code."""
    made = []
    for i, part in enumerate(re.split(r"^```\w*\n", text, flags=re.M)):
        if i % 2:
            made.append(f"<pre>{html.escape(part.strip(), quote=False)}</pre>")
            continue
        for block in filter(None, map(str.strip, part.split("\n\n"))):
            lines = block.split("\n")
            if all(it.startswith("- ") for it in lines):
                items = "".join(f"<li>{inline(it[2:])}</li>" for it in lines)
                made.append(f"<ul>{items}</ul>")
            else:
                made.append(f"<p>{inline(block)}</p>")
    return "\n".join(made)


def used(stars):
    """The rows on what the page shows of these stars."""
    # The numbers and letters of all stars are from these two.
    marks = {"bright", "wikidata"}
    for star in stars:
        for column in ("angles_from", "magnitude_from", "name_from"):
            marks.update(star[column].split())
    for row in sets.table("sources.csv"):
        if row["category"] not in ("Stars", "Constellations"):
            continue
        if row["mark"] and not marks & set(row["mark"].split()):
            continue
        if row["data"] in UNUSED:
            continue
        # A list, unless the commas are in brackets.
        data = ([row["data"]] if "(" in row["data"]
                else row["data"].split(", "))
        if data := [it for it in data if it not in UNUSED]:
            yield row | {"data": ", ".join(data)}


def parts(kind, wanted, known):
    for name in wanted:
        title, text = known[name]
        yield (f'<section id="{kind}-{name}"><h3>{html.escape(title)}</h3>\n'
               f"{marked_up(text)}</section>")


def page(stars):
    """The table, the notes, and the terms."""
    rows = list(used(stars))
    notes = sections(sets.DATA / "sources.md")
    terms = sections(sets.DATA / "licenses.md")
    for name, (title, text) in terms.items():
        terms[name] = title, OTHERS.sub("", text).strip()
    license_text = (sets.DATA.parents[1] / "LICENSE").read_text("utf-8")
    terms[PHOSPHOR] = "Phosphor (MIT)", f"```text\n{license_text}\n```\n"
    asked = dict.fromkeys(it for row in rows for it in row["notes"].split())
    lines = []
    for row in rows:
        source = html.escape(row["source"])
        if row["url"]:
            source = f'<a href="{html.escape(row["url"])}">{source}</a>'
        about = ", ".join(
            f'<a href="#" data-to="note-{it}">{html.escape(notes[it][0])}</a>'
            for it in row["notes"].split())
        lines.append(
            f"<tr><td>{row['category']}: {html.escape(row['data'])}</td>"
            f'<td>{source}</td><td><a href="#" data-to="terms-'
            f'{row["license"]}">{html.escape(row["terms"])}</a></td>'
            f"<td>{about}</td></tr>")
    return "\n".join([
        "<table><thead><tr><th>Data</th><th>Source</th><th>Terms</th>"
        "<th>Notes</th></tr></thead><tbody>", *lines, "</tbody></table>",
        "<h2>Notes</h2>", *parts("note", asked, notes),
        "<h2>Terms</h2>",
        *parts("terms", dict.fromkeys(it["license"] for it in rows), terms)])
