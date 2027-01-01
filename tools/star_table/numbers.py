"""Which stars there are, for the star table: the HR number of each, and its
HD number. From these:

- Wikidata: the HD number of most stars that have an HR number
- the Revised Harvard Photometry of 1908, which gave the HR numbers: the rows
  of the stars for which Wikidata has no HD number, several, or a doubtful
  one, typed in from the scan (harvard_numbers.csv)
- the Henry Draper Catalogue (III/135A at VizieR): the HD number of each
  typed row, found by its Durchmusterung number, or else by its place and
  magnitude, both for 1900

A typed row has no hour of right ascension. The stars are numbered in the
order of their right ascension, so the hour is that of a neighbor.
"""
import bisect
import collections
import re
import sys

from . import sources

TYPED = sources.TABLES / "harvard_numbers.csv"
# The numbers go this far.
LAST = 9110
# Entries that are no stars, and are left out: old novae, clusters, and a
# galaxy.
NO_STARS = {92, 95, 182, 1057, 1841, 2472, 2496, 3515, 3671, 6309, 6515,
            7189, 7539, 8296}
QUESTION = ("SELECT DISTINCT ?hr ?hd WHERE { "
            + sources.IN_CATALOG.format("star", "hr", "Q499138")
            + "OPTIONAL {" + sources.IN_CATALOG.format("star", "hd", "Q111130")
            + "} }")
DURCHMUSTERUNG = re.compile(r"\s*(?:BD|CD|CP)([+-])([\d ]\d)\s*(\d+)")

# How far a typed row may be from the star of the same Durchmusterung
# number: zones, degrees, and minutes of right ascension.
ZONES = 1
DEGREES = 0.12
MINUTES = 0.6
# The same for a star of the same magnitude, found by its place alone.
SAME_DEGREES = 1.5 / 60
SAME_MINUTES = 0.15
SAME_MAGNITUDE = 0.005
# Hours between a star and the neighbors by number, at most.
HOURS = 1


def said(cache):
    """The HD numbers that Wikidata has for each HR number."""
    found = collections.defaultdict(set)
    for row in sources.answered(cache, "numbers", QUESTION):
        hr = re.fullmatch(r"(?:HR )?(\d+)", row["hr"])
        hd = re.fullmatch(r"(?:HD )?(\d+)[A-Z]?", row["hd"])
        if hr and 0 < int(hr[1]) <= LAST:
            found[int(hr[1])] |= {int(hd[1])} if hd else set()
    return found


def degrees(text):
    sign, whole, minutes = re.fullmatch(
        r"\s*([+-]?)(\d+) (\d+(?:\.\d+)?)\s*", text).groups()
    return (-1 if sign == "-" else 1) * (int(whole) + float(minutes) / 60)


def entries(draper):
    """The stars of the Henry Draper Catalogue, as it has them for 1900."""
    for row in draper:
        try:
            hour, minutes = row["RAB1900"].split()
            it = {"hd": int(row["HD"]), "hour": int(hour),
                  "minutes": float(minutes), "dec": degrees(row["DEB1900"])}
        except (AttributeError, ValueError):
            continue
        it["south"] = row["DEB1900"].strip().startswith("-")
        try:
            it["magnitude"] = float(row["Ptm"])
        except ValueError:
            it["magnitude"] = None
        if number := DURCHMUSTERUNG.match(row["DM"]):
            it["zone"], it["number"] = int(number[2]), int(number[3])
        yield it


def across(a, b):
    """Minutes of right ascension between two, whatever their hours."""
    return min(abs(a - b), 60 - abs(a - b))


def hours_apart(a, b):
    return min(abs(a - b), 24 - abs(a - b))


def typed_row(row):
    magnitude = row["magnitude"]
    return {"number": int(row["durchmusterung"]),
            "minutes": float(row["ra_minutes"]),
            "dec": degrees(row["declination"]),
            "south": row["declination"].startswith("-"),
            "zone": int(row["declination"].lstrip("+-").split()[0]),
            "magnitude": float(magnitude) if magnitude[0].isdigit() else None}


def alike(it, row):
    """Whether a star of the catalog can be that of a typed row."""
    if it["south"] != row["south"]:
        return False
    off = abs(it["dec"] - row["dec"])
    aside = across(it["minutes"], row["minutes"])
    if (it.get("number") == row["number"]
            and abs(it["zone"] - row["zone"]) <= ZONES
            and off < DEGREES and aside < MINUTES):
        return True
    return (None not in (it["magnitude"], row["magnitude"])
            and abs(it["magnitude"] - row["magnitude"]) < SAME_MAGNITUDE
            and off < SAME_DEGREES and aside < SAME_MINUTES)


def pairs(cache, draper):
    """HR and HD number of each star, in the order of the HR numbers."""
    typed = {int(row["hr"]): typed_row(row)
             for row in sources.rows_of(TYPED)}
    told = said(cache)
    found = {hr: min(hds) for hr, hds in told.items()
             if hr not in typed and hr not in NO_STARS and len(hds) == 1}
    lacking = set(range(1, LAST + 1)) - set(found) - set(typed) - NO_STARS
    if lacking:
        sys.exit(f"HR {sorted(lacking)}: Wikidata has no one HD number; "
                 f"type their rows into {TYPED.name}")
    catalog = list(entries(draper))
    hour = {it["hd"]: it["hour"] + it["minutes"] / 60 for it in catalog}
    taken = set(found.values())
    sure = sorted(hr for hr, hd in found.items() if hd in hour)
    by_zone = collections.defaultdict(list)
    for it in catalog:
        by_zone[it["south"], round(abs(it["dec"]))].append(it)
    for hr, row in sorted(typed.items()):
        at = bisect.bisect(sure, hr)
        near = [hour[found[it]] for it in sure[max(at - 1, 0):at + 1]]
        zone = round(abs(row["dec"]))
        can = [it for around in (zone - 1, zone, zone + 1)
               for it in by_zone[row["south"], around]
               if it["hd"] not in taken and alike(it, row) and any(
                   hours_apart(it["hour"] + it["minutes"] / 60, other)
                   < HOURS for other in near)]
        magnitudes = {it["magnitude"] for it in can}
        if not can:
            sys.exit(f"HR {hr}: not in the Henry Draper Catalogue")
        if len(magnitudes) > 1 and None not in magnitudes:
            if row["magnitude"] is None:
                sys.exit(f"HR {hr}: several stars, and no magnitude")
            found[hr] = min(can, key=lambda it: (
                abs(it["magnitude"] - row["magnitude"]), it["hd"]))["hd"]
        else:
            # The parts of a double star that the catalog has as alike.
            found[hr] = min(it["hd"] for it in can)
    if len(set(found.values())) < len(found):
        sys.exit("two HR numbers with one HD number")
    return sorted(found.items())
