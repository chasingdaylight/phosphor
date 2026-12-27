"""The star table and the sets of constellation figures, for the editor.

A set has the lines of each figure, as pairs of HR numbers.
"""
import bisect
import csv
import json
import math
import re
import sys
from pathlib import Path

from star_table import sources

DATA = Path(__file__).parents[2] / "src/data"
GREEK = """alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu
nu xi omicron pi rho sigma tau upsilon phi chi psi omega""".split()
ASTERISMS = {"dip": "Big Dipper", "ldp": "Little Dipper",
             "str": "Summer Triangle", "wtr": "Winter Triangle",
             "wcr": "Winter Circle"}
# Phosphor's names, where they are others.
NAMES = {"crv": "cor"}

IAU = ("https://raw.githubusercontent.com/ofrohn/d3-celestial/master/data/"
       "constellations.lines.json")
IAU_LICENSE = ("https://raw.githubusercontent.com/ofrohn/d3-celestial/master/"
               "LICENSE")
STELLARIUM = ("https://raw.githubusercontent.com/Stellarium/stellarium/"
              "v0.19.2/skycultures/western/constellationship.fab")
# Stars by Hipparcos number; `{}` is a list of these.
HIPPARCOS = """SELECT ?hip ?hr ?hd ?ra ?dec WHERE {{ VALUES ?hip {{ {} }}
?it p:P528 ?s. ?s ps:P528 ?hip.
OPTIONAL {{ ?it p:P528 ?a. ?a ps:P528 ?hr; pq:P972 wd:Q499138 }}
OPTIONAL {{ ?it p:P528 ?b. ?b ps:P528 ?hd; pq:P972 wd:Q111130 }}
OPTIONAL {{ ?it wdt:P6257 ?ra; wdt:P6258 ?dec }} }}"""
AT_ONCE = 100

# Degrees. A star is looked for this far from a given place.
NEAR = 0.3
# A degree off counts like so many magnitudes.
OFF = 20
# Within so many degrees of a star, one that is so many magnitudes brighter
# is the one that is meant.
MEANT = ((0.02, 0), (0.15, 0.5), (0.45, 1))


def table(name):
    with open(DATA / name, encoding="utf-8", newline="") as file:
        return list(csv.DictReader(it for it in file if it[0] != "#"))


class Stars:
    def __init__(self):
        self.all = table("stars.csv")
        for star in self.all:
            star["hr"] = int(star["hr"])
            star["ra"], star["dec"] = (
                float(star[it]) for it in ("ra_deg", "dec_deg"))
            star["mag"] = float(star["vmag"])
            star["figure"] = figure_name(star["constellation"])
        self.all.sort(key=lambda it: it["dec"])
        self.by_hr = {it["hr"]: it for it in self.all}
        self.by_hd = {int(it["hd"]): it for it in self.all}

    def find(self, name):
        """As `Stars.find` in src/sky/Stars.zig reads names."""
        word, where = name.split()
        if word == "hr":
            return self.by_hr[int(where)]
        column, value = (("bayer", str(GREEK.index(word) + 1))
                         if word in GREEK else ("flamsteed", word))
        found = [it for it in self.all if it[column] == value
                 and it["constellation"].lower() == where]
        return min(found, key=lambda it: it["mag"], default=None)

    def within(self, ra, dec, reach):
        """Pairs of the distance in degrees and the star."""
        found = []
        first = bisect.bisect(self.all, dec - reach, key=lambda it: it["dec"])
        for star in self.all[first:]:
            if star["dec"] >= dec + reach:
                break
            east = (star["ra"] - ra + 180) % 360 - 180
            far = math.hypot(east * math.cos(math.radians(dec)),
                             star["dec"] - dec)
            if far < reach:
                found.append((far, star))
        return found

    def at(self, ra, dec):
        """The star that a figure must have at a place, or None."""
        found = self.within(ra, dec, NEAR)
        return min(found, key=lambda it: it[1]["mag"] + OFF * it[0],
                   default=(0, None))[1]

    def meant(self, hr, others):
        """The star that is meant, where a set has a faint one beside it.
        Not one of the others, but for the brighter part of a double."""
        star = self.by_hr[hr]
        best = star
        for far, other in self.within(star["ra"], star["dec"], MEANT[-1][0]):
            if other["mag"] < best["mag"] and any(
                    far < reach and star["mag"] - other["mag"] >= brighter
                    and (not brighter or other["hr"] not in others)
                    for reach, brighter in MEANT):
                best = other
        return best["hr"]


def figure_name(constellation):
    name = constellation.lower()
    return NAMES.get(name, name)


def tidy(stars, chains, exact=False):
    """The lines of chains of HR numbers, each once, by figure; to the stars
    that are meant, if they are not exact."""
    found = {}
    for figure, those in chains.items():
        ends = {hr for chain in those for hr in chain}
        meant = {hr: hr if exact else stars.meant(hr, ends) for hr in ends}
        found[figure] = sorted({
            tuple(sorted((meant[a], meant[b])))
            for chain in those for a, b in zip(chain, chain[1:])
            if meant[a] != meant[b]})
    return found


def listed(stars, file):
    """A set from a file like src/data/figures.txt."""
    chains = {}
    for line in Path(file).read_text("utf-8").splitlines():
        if line and line[0] != "#":
            figure, names = line.split(": ")
            found = [stars.find(it) for it in names.split(", ")]
            if None in found:
                sys.exit(f"{file}: a star is not in the table: {line}")
            chains.setdefault(figure, []).append([it["hr"] for it in found])
    return chains


def fetched(cache, name, address):
    file = cache / name
    if not file.exists():
        file.write_bytes(sources.ask(address, {}))
    return file.read_text("utf-8")


def iau(stars, cache):
    """The figures of the IAU and Sky & Telescope, as traced by O. Frohn."""
    chains = {}
    for it in json.loads(fetched(cache, "iau-lines.json", IAU))["features"]:
        # Serpens has two parts.
        figure = chains.setdefault(figure_name(it["id"][:3]), [])
        for line in it["geometry"]["coordinates"]:
            found = [stars.at(ra % 360, dec) for ra, dec in line]
            if None in found:
                sys.exit(f"{it['id']}: no star at a corner")
            figure.append([star["hr"] for star in found])
    return chains


def stellarium(stars, cache):
    """The western figures of Stellarium 0.19.2."""
    rows = [line.split() for line in fetched(
        cache, "stellarium-lines.fab", STELLARIUM).splitlines()]
    rows = [it for it in rows if len(it) > 3 and it[0][0] != "#"]
    wanted = sorted({it for row in rows for it in row[2:]}, key=int)
    by_hip = {}
    for i in range(0, len(wanted), AT_ONCE):
        some = " ".join(f'"HIP {it}"' for it in wanted[i:i + AT_ONCE])
        for row in sources.answered(
                cache, f"hipparcos-{i // AT_ONCE}", HIPPARCOS.format(some)):
            star = numbered(stars, row)
            if star:
                by_hip.setdefault(row["hip"].split()[1], star["hr"])
    if lost := [it for it in wanted if it not in by_hip]:
        print(f"Stellarium's stars that the table lacks: HIP {lost}")
    chains = {}
    for name, _, *ends in rows:
        chains.setdefault(figure_name(name), []).extend(
            [by_hip[a], by_hip[b]] for a, b in zip(ends[::2], ends[1::2])
            if a in by_hip and b in by_hip)
    return chains


def numbered(stars, row):
    for column, those in (("hr", stars.by_hr), ("hd", stars.by_hd)):
        number = re.match(r"H[RD] (\d+)", row[column])
        if number and int(number[1]) in those:
            return those[int(number[1])]
    return row["ra"] and stars.at(float(row["ra"]), float(row["dec"]))
