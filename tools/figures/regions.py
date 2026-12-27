"""The regions of the constellations, and the stars to label in them."""
import collections

import numpy as np

from . import sets

# Stars to this magnitude are drawn, and can be labeled.
FAINTEST = 6
# Each region has labels for so many stars, however faint they are.
LEAST = 5
# Degrees. Of stars closer than this, only the brightest is labeled.
CLOSE = 0.05
LETTERS = "αβγδεζηθικλμνξοπρστυφχψω"  # cspell:disable-line


def rings():
    """The borders of each constellation, as closed lines of right
    ascension and declination; from the pieces in boundaries.txt."""
    pieces = collections.defaultdict(list)
    for line in (sets.DATA / "boundaries.txt").read_text("utf-8").split("\n"):
        if line and line[0] != "#":
            pair, points = line.split(": ")
            points = [tuple(map(float, it.split()))
                      for it in points.split(", ")]
            for name in pair.split():
                pieces[name].append(points)
    found = {}
    for name, left in pieces.items():
        found[name] = []
        while left:
            ring = list(left.pop())
            while ring[0] != ring[-1]:
                piece = next(it for it in left if ring[-1] in (it[0], it[-1]))
                left.remove(piece)
                ring += (piece if piece[0] == ring[-1] else piece[::-1])[1:]
            found[name].append(ring[:-1])
    return found


def units(ra, dec):
    ra, dec = np.radians(ra), np.radians(dec)
    return np.stack([np.cos(dec) * np.cos(ra), np.cos(dec) * np.sin(ra),
                     np.sin(dec)], -1)


def homes(stars, borders):
    """The constellation that each star is in, by HR number."""
    ra, dec = (np.array([it[what] for it in stars.all])
               for what in ("ra", "dec"))
    place, ra, dec = units(ra, dec), np.radians(ra), np.radians(dec)
    east = np.stack([-np.sin(ra), np.cos(ra), 0 * ra], -1)
    north = np.stack([-np.sin(dec) * np.cos(ra), -np.sin(dec) * np.sin(ra),
                      np.cos(dec)], -1)
    found = {}
    for name, those in borders.items():
        for ring in those:
            corners = units(*np.array(ring + ring[:1]).T)
            some = np.nonzero((place @ corners.T).min(1) > -0.5)[0]
            angle = np.arctan2(east[some] @ corners.T, north[some] @ corners.T)
            # Once around the star, if it is inside.
            turned = ((np.diff(angle, axis=1) + np.pi) % (2 * np.pi)
                      - np.pi).sum(1)
            for i in some[abs(turned) > np.pi]:
                found[stars.all[i]["hr"]] = name
    return found


def word(star):
    """The letter, the Flamsteed number, or the HR number."""
    if star["bayer"]:
        return LETTERS[int(star["bayer"]) - 1], star["bayer_index"]
    return star["flamsteed"] or f"HR {star['hr']}", ""


def labels(stars, borders, asterisms):
    """Of each region or asterism the stars to label, the brightest first."""
    there = collections.defaultdict(list)
    for hr, name in homes(stars, borders).items():
        there[name].append(stars.by_hr[hr])
    for name, those in asterisms.items():
        there[name] = [stars.by_hr[hr] for hr in those]
    found = {}
    for name, those in there.items():
        found[name] = some = []
        for star in sorted(those, key=lambda it: (it["mag"], it["hr"])):
            if len(some) >= LEAST and star["mag"] > FAINTEST:
                break
            beside = {it["hr"] for _, it in stars.within(
                star["ra"], star["dec"], CLOSE)}
            if not beside & set(some):
                some.append(star["hr"])
    return found
