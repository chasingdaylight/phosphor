"""Makes a page to look at and edit the figures of the constellations.

usage: python tools/figure_editor.py CACHE_FOLDER figure-editor.html [SET...]

Open the page in a browser. Beside the figures that Phosphor has, those of
src/data/figures.txt, it shows those of the IAU and of Stellarium, which are
fetched once into the cache folder. Each SET is one more file like
figures.txt; the files in the folder figure-sets, which git ignores, are such
sets too. A set has the name of its file.

"Save to a file" writes figures.json; tools/figure_chains.py makes figures.txt
of it. Of the packages that pixi.toml has, only numpy is needed.
"""
import html
import json
import re
import sys
from pathlib import Path

from figures import credits, regions, sets

HERE = Path(__file__).parent / "figures"
OWN_SETS = Path(__file__).parents[1] / "figure-sets"
SHARED = ("sky.js", "labels.js")
SCRIPTS = SHARED + ("view.js", "drawing.js", "lines.js", "editor.js",
                    "gallery.js", "export.js", "page.js")
# The page that the editor exports; its data is put in there.
VIEWER = SHARED + ("viewer/sphere.js", "viewer/viewer.js")


def languages():
    """Language: its abbreviation."""
    return {it["language"]: it["abbreviation"]
            for it in sets.table("star_table/languages.csv")}


def tags(row, short):
    return [short[it] for it in row["language"].split("; ")]


def first_tags(short):
    """Name: the languages it is from."""
    return {row["name"]: tags(row, short)
            for row in sets.table("star_table/star_meanings.csv")}


def other_names(stars, short):
    """HR number: the names after the first, each with its meaning and
    languages if they are known."""
    names = {it["hr"]: [[it[more], "", []] for more in it
                        if re.fullmatch(r"name_\d+", more) and it[more]]
             for it in stars.all}
    for row in sets.table("star_table/other_meanings.csv"):
        those = names[int(row["hr"])]
        found = [it for it in those if it[0] == row["name"]]
        if not found:
            sys.exit(f"HR {row['hr']} has no other name {row['name']}")
        found[0][1:] = row["meaning"], tags(row, short)
    return names


def data(cache, files):
    """What the page shows, and the sources of what it exports."""
    stars = sets.Stars()
    all_sets = {"Phosphor": sets.listed(stars, sets.DATA / "figures.txt"),
                "IAU": sets.iau(stars, cache),
                "Stellarium": sets.stellarium(stars, cache)}
    all_sets |= {it.stem: sets.listed(stars, it) for it in files}
    all_sets = {name: sets.tidy(stars, it, exact=name == "Phosphor")
                for name, it in all_sets.items()}
    said = {sets.figure_name(it["name"]): it
            for it in sets.table("constellations.csv")}
    figures = []
    for key in sorted(said, key=lambda it: said[it]["latin"]) + [
            *sets.ASTERISMS]:
        name = said.get(key, {"latin": sets.ASTERISMS.get(key), "english": ""})
        figures.append({
            "key": key, "name": name["latin"], "english": name["english"],
            "asterism": key in sets.ASTERISMS,
            "sets": {it: lines[key] for it, lines in all_sets.items()
                     if lines.get(key)}})
    ends = {it["key"]: {hr for lines in it["sets"].values()
                        for line in lines for hr in line} for it in figures}
    borders = regions.rings()
    label = regions.labels(stars, borders, {it: ends[it]
                                            for it in sets.ASTERISMS})
    used = set().union(*ends.values(), *label.values())
    shown = [it for it in stars.all
             if it["mag"] <= regions.FAINTEST or it["hr"] in used]
    short = languages()
    first = first_tags(short)
    others = other_names(stars, short)
    return {
        "SETS": list(all_sets), "FIGURES": figures, "BORDERS": borders,
        "SKY": [[it["hr"], it["ra"], it["dec"], it["mag"]] for it in shown],
        "LABELS": {key: [
            [hr, *regions.word(it := stars.by_hr[hr]), it["constellation"]]
            for hr in those] for key, those in label.items()},
        "LANGUAGES": {tag: name for name, tag in short.items()},
        # The first name, then the others.
        "NAMES": {it["hr"]: [[it["name"], it["meaning"],
                              first.get(it["name"], [])], *others[it["hr"]]]
                  for it in shown if it["name"]}}, credits.page(shown)


def read(names):
    return "\n".join((HERE / it).read_text("utf-8") for it in names)


def filled(page, marks):
    for mark, text in marks.items():
        page = page.replace(mark, text)
    return page


def main():
    cache, output = Path(sys.argv[1]), Path(sys.argv[2])
    cache.mkdir(parents=True, exist_ok=True)
    found, origins = data(cache, sorted(OWN_SETS.glob("*.txt"))
                          + [Path(it) for it in sys.argv[3:]])
    found["VIEWER"] = filled(read(["viewer/viewer.html"]), {
        "<!-- sources -->": origins,
        "/* style */": read(["shared.css", "viewer/viewer.css"]),
        "/* script */": read(VIEWER)})
    # In a script, "<" could begin its end.
    values = "\n".join(
        f"const {name} = " + json.dumps(
            it, ensure_ascii=False, separators=(",", ":")
        ).replace("<", "\\u003c") + ";" for name, it in found.items())
    page = filled(read(["page.html"]), {
        "<!-- license -->": html.escape(sets.fetched(
            cache, "iau-lines-license.txt", sets.IAU_LICENSE).strip()),
        "/* style */": read(["shared.css", "page.css"]),
        "/* script */": values + "\n" + read(SCRIPTS)})
    output.write_text(page, "utf-8", newline="\n")
    print(f"{len(found['FIGURES'])} figures in {output}, "
          f"sets: {', '.join(found['SETS'])}")


if __name__ == "__main__":
    main()
