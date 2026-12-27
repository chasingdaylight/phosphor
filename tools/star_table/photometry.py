"""Magnitudes for the star table: V, on Johnson's scale.

The best are from the Photoelectric Catalogue of the U.S. Naval Observatory
(II/4 at VizieR), the middle one of all that it has of a star. Magnitudes of
the Henry Draper Catalogue, for most of the other stars, were estimated by
eye or from photographs; they are put on the same scale by what the two
catalogs say of the stars that both have, by spectral type and brightness.

Of many double stars only the light of both parts at once was measured. Where
the table has the parts as stars of their own, it is divided between them, as
their magnitudes in the Henry Draper Catalogue say.
"""
import collections
import math
import statistics

from . import sources

FILE = "ftp/cats/II/4/catalog.dat"
# Higher running numbers are not in the printed catalog.
PRINTED = 21000
# A measure farther than this from both older magnitudes is of another part
# of a double star, of a variable star at another time, or an error.
OTHER = 0.45
# So many measures that agree are believed up to this far.
ENOUGH, WIDER = 2, 0.6
# Measures of one star differ by less.
SAME = 0.06
# Differences over this are not of the scale.
USUAL = 0.3
ROUNDS = 4


def measured(cache, stars, doubles):
    """The magnitude by HD number, by double the one of all its parts, and
    the stars whose measures agree with each other."""
    by_hr = dict(stars)
    listed = collections.Counter(by_hr.values())
    double = {hd: parts for parts in doubles for hd in parts}
    found, by_number, of_double, whole = (
        collections.defaultdict(list) for _ in range(4))
    for line in sources.lines_of(cache / "photoelectric.dat", FILE, {}, b""):
        value = line[119:125].strip()
        # E: an error is likely; $: the magnitude is uncertain.
        if (not value or line[1] == "E" or line[125] == "$"
                or int(line[5:10] or 0) >= PRINTED):
            continue
        hr, hd = line[31:35].strip(), line[10:16].strip()
        if hr and int(hr) in by_hr:
            star, into = by_hr[int(hr)], found
        elif not hr and hd and listed[int(hd)] == 1:
            star, into = int(hd), by_number
        else:
            continue
        # P: with a companion known from photographs.
        letters = line[55:59].strip().replace("P", "")
        if star in double and (letters or line[3] == "D"):
            of_double[star].append((letters, into, float(value)))
        else:
            into[star].append(float(value))
    for star, measures in of_double.items():
        others = {letters for hd in double[star] if hd != star
                  for letters, *_ in of_double.get(hd, ()) if letters}
        for letters, into, value in measures:
            # AB is one part where the other is C, else it is the whole.
            if len(letters) == 1 or letters and (
                    "A" not in letters
                    or any(not set(it) & set(letters) for it in others)):
                into[star].append(value)
            elif len(letters or "AB") >= len(double[star]):
                whole[double[star]].append(value)
    single = {hd: statistics.median(values)
              for hd, values in (by_number | found).items()}
    trusted = {hd for hd, values in (by_number | found).items()
               if hd not in double
               and len(values) >= ENOUGH
               and max(values) - min(values) < 2 * SAME}
    whole = {parts: statistics.median(values)
             for parts, values in whole.items()
             if not all(hd in single for hd in parts)}
    # As bright as the whole, it was of the whole after all.
    for parts, value in whole.items():
        for hd in parts:
            if hd in single and single[hd] < value + SAME:
                del single[hd]
    return single, whole, trusted


def divided(whole, parts):
    """The magnitudes of the parts of doubles, from that of the whole and
    those that say how they differ."""
    found = {}
    for hds, value in whole.items():
        if not all(hd in parts for hd in hds):
            continue
        together = -2.5 * math.log10(
            sum(10 ** (-0.4 * parts[hd]) for hd in hds))
        if abs(value - together) <= OTHER:
            found |= {hd: parts[hd] + value - together for hd in hds}
    return found


def agreeing(values, trusted, *older):
    """Those that one of the older magnitudes is near."""
    return {hd: value for hd, value in values.items()
            if any(hd in it and abs(value - it[hd])
                   <= (WIDER if hd in trusted else OTHER) for it in older)}


def terms(value, kind):
    """What a correction is a sum of shares of."""
    letter, part, _ = kind
    place = "OBAFGKM".find(letter)  # cspell:disable-line
    # Carbon stars and the like are red.
    warmth = ((place if place >= 0 else 6) + part / 10 - 3) / 3
    # Few stars that both catalogs have are brighter or fainter.
    faint = min(max(value, 2), 7.5) - 6
    return (1, warmth, warmth**2, warmth**3, faint, faint**2, faint * warmth)


def solved(rows):
    """The shares that fit best, from rows of terms and a value."""
    size = len(rows[0][0])
    sums = [[sum(it[i] * it[j] for it, _ in rows) for j in range(size)]
            + [sum(it[i] * value for it, value in rows)] for i in range(size)]
    for i in range(size):
        best = max(range(i, size), key=lambda row: abs(sums[row][i]))
        sums[i], sums[best] = sums[best], sums[i]
        sums[i] = [it / sums[i][i] for it in sums[i]]
        for row in range(size):
            if row != i:
                sums[row] = [a - sums[row][i] * b
                             for a, b in zip(sums[row], sums[i])]
    return [row[size] for row in sums]


def corrected(older, sure, kind):
    """The older magnitudes on the scale of the sure ones."""
    rows = [(terms(older[hd], kind[hd]), sure[hd] - older[hd])
            for hd in sorted(sure) if hd in older]
    shares = [0] * len(rows[0][0])
    for _ in range(ROUNDS):
        shares = solved([
            (it, value) for it, value in rows
            if abs(value - sum(a * b for a, b in zip(it, shares))) < USUAL])
    return {hd: value + sum(a * b for a, b in zip(
        terms(value, kind[hd]), shares)) for hd, value in older.items()}
