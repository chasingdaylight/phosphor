"""The names of the stars, for the star table. They are from these, each
fetched once into the cache folder:

- the IAU Catalog of Star Names: the names that the International
  Astronomical Union has approved
- the remarks of the Bright Star Catalogue (V/50 at VizieR): older names
  and other spellings
- Wikidata: the names in Chinese, Japanese, and Korean, of a star or of the
  double star that it is a part of. Of its English names, which anyone may
  add, only those listed here (ALSO)

A name is given once: to the star that the first of these gives it to; of
several stars there, to one that the IAU has named, and of those to the
brightest. A letter or a number in a constellation or a catalog is no name
here; but a star with an English name that has none in another language is
given Wikidata's label in that language, whatever it is.
"""
import collections
import html.parser
import re
import unicodedata
import urllib.request

from . import sources

APPROVED = "https://exopla.net/star-names/modern-iau-star-names/"
REMARKS = "ftp/cats/V/50/notes.gz"

# A few words with capitals; between them the Arabic article, after them a
# Roman number.
NAME = re.compile(r"[A-Z][A-Za-z'-]+(?: (?:[A-Z][A-Za-z'-]+|al|el|I|II))*")
ROMAN = re.compile("[IVX]+")
# Which of several stars with the same letter.
INDEX = re.compile("[0-9¹²³⁴⁵⁶⁷⁸⁹]+")
# Remarks that are no names.
NO_NAME = {"Fl", "In Virgo"}
# A short form in common use.
ALSO = {"Rigel Kent"}

# What a star is a part of that shares its names: a star, a double star, a
# binary star, a multiple star, a pair of stars, a triple star system, a
# star system, a spectroscopic binary, an optical double.
WHOLES = ("Q523", "Q13890", "Q50053", "Q878367", "Q43001876", "Q2088753",
          "Q595871", "Q1993624", "Q3037794")
OF_STAR = "?it p:P528 ?s. ?s pq:P972 wd:Q499138; ps:P528 ?hr. "
# File: whose names are asked for.
QUESTIONS = {
    "names": OF_STAR + "BIND(?it AS ?named) ",
    "names-parts": (
        OF_STAR + "{ ?it wdt:P361 ?named } UNION { ?named wdt:P527 ?it } "
        "?named wdt:P31 ?kind_of. FILTER(?kind_of IN ("
        + ", ".join(f"wd:{it}" for it in WHOLES) + ")) "),
}
NAMED = (
    'SELECT DISTINCT ?hr ?kind ?name (LANG(?name) AS ?lang) WHERE {{ {} '
    '{{ ?named rdfs:label ?name BIND("label" AS ?kind) }} UNION '
    '{{ ?named skos:altLabel ?name BIND("alias" AS ?kind) }} '
    'FILTER(LANG(?name) IN ({})) }}')
# Language here: those of Wikidata, traditional script first.
LANGUAGES = {
    "en": ("en",),
    "zh": ("zh-hant", "zh-tw", "zh-hk", "zh-mo", "zh", "zh-hans", "zh-cn",
           "zh-sg"),
    "ja": ("ja",),
    "ko": ("ko",),
}
# A name is in the script of its language.
KANA = "\u3041-\u3096\u30a1-\u30fa\u30fc\u30fb"
SCRIPT = {
    "zh": re.compile("[\u4e00-\u9fff]{1,7}"),
    "ja": re.compile(f"[{KANA}\u4e00-\u9fff]+"),
    "ko": re.compile("[\uac00-\ud7a3]+"),
}
# What a constellation, a letter in one, a cluster, a galaxy, or a pair has:
# no star.
NO_STAR = {"zh": re.compile("(?<!帝)座$|座.+星$|星[团團系雲云]$|和"),
           "ja": re.compile("座|星[団系雲]$"),
           "ko": re.compile("자리|성[단운]$|은하$")}
# A label that may stand in for a name: of no catalog.
NO_CATALOG = re.compile("[^A-Za-z0-9]+")


class Table(html.parser.HTMLParser):
    """The rows of all tables of a page, as lists of texts."""

    def __init__(self):
        super().__init__()
        self.rows, self.within = [], False

    def handle_starttag(self, tag, attributes):
        if tag == "tr":
            self.rows.append([])
        elif tag in ("td", "th") and self.rows:
            self.rows[-1].append("")
            self.within = True

    def handle_endtag(self, tag):
        if tag in ("td", "th"):
            self.within = False

    def handle_data(self, text):
        if self.within:
            self.rows[-1][-1] += text


def approved(cache, stars, letters, magnitude):
    """Name and HD number, of the stars wanted; of a name with marks, its
    plain spelling too."""
    by_hr = dict(stars)
    file = cache / "iau-names.html"
    if not file.exists():
        with urllib.request.urlopen(APPROVED, timeout=60) as it:
            file.write_bytes(it.read())
    table = Table()
    table.feed(file.read_text("utf-8"))
    rows = [[text.strip() for text in row] for row in table.rows]
    # At the head and again at the foot.
    titles = next(row for row in rows if row[:1] == ["proper names"])
    for row in rows:
        if len(row) != len(titles) or row == titles:
            continue
        it = dict(zip(titles, row))
        number = re.fullmatch(r"(HR|HD) 0*(\d+)", it["Designation"])
        hd = int(number[2]) if number else None
        if number and number[1] == "HR":
            hd = by_hr.get(hd)
        if it["Designation"].startswith("*"):
            # Double stars, by their letter: the brighter part.
            letter = INDEX.sub("", it["Bayer ID"])
            parts = [hd for _, hd in stars
                     if letter in (INDEX.sub("", own) for own in letters[hd])]
            hd = min(parts, key=magnitude.get, default=None)
        if hd in magnitude:
            name = it["proper names"]
            yield name, hd
            plain = "".join(c for c in unicodedata.normalize("NFD", name)
                            if not unicodedata.combining(c))
            if plain != name:
                yield plain, hd


def remarked(cache, by_hr):
    """Name and HD number, from the remarks on names."""
    lines = sources.lines_of(cache / "bright-notes.txt", REMARKS, {}, b"  ")
    remarks = collections.defaultdict(str)
    for line in lines:
        if line[7:11].strip() == "N:" and int(line[:5]) in by_hr:
            remarks[int(line[:5])] += " " + line[12:].strip()
    for hr, text in remarks.items():
        for piece in (it.strip() for it in re.split(r"[;.]", text)):
            if NAME.fullmatch(piece) and piece not in NO_NAME:
                # The first is in capitals.
                yield " ".join(
                    word.capitalize() if word.isupper()
                    and not ROMAN.fullmatch(word) else word
                    for word in piece.split()), by_hr[hr]


def is_name(text, language):
    if language == "en":
        return text in ALSO
    return (SCRIPT[language].fullmatch(text)
            and not NO_STAR[language].search(text))


def told(cache, by_hr):
    """From Wikidata, the best first: language, name, and HD number of the
    names, and the same of the labels that are no names."""
    codes = [code for group in LANGUAGES.values() for code in group]
    asked = ", ".join(f'"{code}"' for code in codes)
    found = []
    for part, (name, question) in enumerate(QUESTIONS.items()):
        for row in sources.answered(cache, name,
                                    NAMED.format(question, asked)):
            hr = re.fullmatch(r"(?:HR )?(\d+)", row["hr"])
            language = next(it for it, group in LANGUAGES.items()
                            if row["lang"] in group)
            if not hr or int(hr[1]) not in by_hr:
                continue
            found.append((
                part, row["kind"] != "label", codes.index(row["lang"]),
                row["name"], language, by_hr[int(hr[1])],
                bool(is_name(row["name"], language))))
    return ([(language, name, hd) for *_, name, language, hd, named
             in sorted(found) if named == wanted] for wanted in (True, False))


def names(cache, stars, letters, magnitude):
    """The names of each star by HD number and language, the one to show
    first, and the marks of the sources of the English ones. `stars` are HR
    and HD numbers in the order of the table."""
    by_hr = dict(stars)
    order = {hd: (magnitude[hd], place)
             for place, (_, hd) in enumerate(stars)}
    by_union = [("en", *it) for it in approved(
        cache, stars, letters, magnitude)]
    known = {hd for _, _, hd in by_union}
    proper, labels = told(cache, by_hr)
    lists = {"iau": by_union,
             "bright": [("en", *it) for it in remarked(cache, by_hr)],
             "wikidata": proper}
    found = collections.defaultdict(lambda: collections.defaultdict(list))
    source = collections.defaultdict(list)
    taken = set()
    for mark, listed in lists.items():
        # Python sorting keeps the order of a list among equals.
        for language, name, hd in sorted(
                listed, key=lambda it: (it[2] not in known, order[it[2]])):
            if name.lower() not in taken:
                taken.add(name.lower())
                found[hd][language].append(name)
                if language == "en":
                    source[hd].append(mark)
    for language, name, hd in labels:
        if (language != "en" and found[hd]["en"] and not found[hd][language]
                and NO_CATALOG.fullmatch(name)
                and name.lower() not in taken):
            taken.add(name.lower())
            found[hd][language].append(name)
    return found, source
