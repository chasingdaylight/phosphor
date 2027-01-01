"""Spectral types, and the absolute magnitudes that go with them."""
import collections
import functools
import re
import statistics

from star_table import sources

CLASSES = "OBAFGKM"  # cspell:disable-line
# The mean absolute magnitudes of the types, by luminosity class.
ABSOLUTE = sources.TABLES / "absolute_magnitudes.csv"
# Most that are only called I are Ib.
ALSO = {"I": "Ib"}
# From the most common to the rarest, of the stars seen with the eye.
COMMON = {"OBAF": ("V", "III", "IV", "II", "I"),  # cspell:disable-line
          "GKM": ("III", "IV", "II", "V", "I")}
# Carbon, S, and Wolf-Rayet stars, which the table of magnitudes lacks, and
# what they are counted as: giants of class M with their own number, and
# the earliest type that it has.
ODD = {"C": ("M", None, "III"), "N": ("M", None, "III"),
       "R": ("M", None, "III"), "S": ("M", None, "III"),
       "W": ("O", 6, "V")}
PREFIXES = {"d": "V", "g": "III", "sg": "IV", "c": "Ib"}


def spectrum(text):
    """The class, its number, and the luminosity class, "" if not said."""
    first = re.split(r"[+&]", text)[0].strip()
    # The hydrogen lines of a star with odd metals tell its true type.
    found = re.search(r"h([A-M])(\d(?:\.\d)?)?", first)
    found = found or re.match(
        # cspell:disable-next-line
        r"(?:sd|sg|[dgc])?([OBAFGKMCNRSW])(\d(?:\.\d)?)?", first)
    if not found:
        return None
    said = re.search(r"III|II|IV|Iab|Ia|Ib|I|V", first[found.end(1):])
    prefix = re.match(r"(sg|[dgc])[A-M]", first)
    luminosity = said[0] if said else PREFIXES[prefix[1]] if prefix else ""
    return found[1], float(found[2] or 5), luminosity


def agreed(texts):
    """One type of the several that a star was given."""
    found = [it for it in map(spectrum, texts) if it]
    if not found:
        return None
    odd = [it for it in found if it[0] in ODD]
    if 2 * len(odd) > len(found):
        return odd[0]
    found = [it for it in found if it[0] not in ODD]
    sure = [it for it in found if it[2]]
    # Ia, Iab, and Ib are first counted as one.
    votes = collections.Counter(it[2].rstrip("ab") for it in sure)
    # cspell:disable-next-line
    order = COMMON["OBAF" if found[0][0] in "OBAF" else "GKM"]
    luminosity = max(order, key=lambda it: votes[it]) if sure else ""
    kept = [it for it in found if it[2].rstrip("ab") == luminosity]
    finer = collections.Counter(it[2] for it in kept if it[2] != "I")
    if finer:
        luminosity = finer.most_common(1)[0][0]
    scale = [10 * CLASSES.index(it[0]) + it[1] for it in kept]
    middle = round(statistics.median(scale))
    return CLASSES[middle // 10], middle % 10, luminosity


@functools.cache
def known(luminosity):
    """The types that the table has a magnitude for, in order, as numbers
    from O0 on, and their magnitudes."""
    rows = [(10 * CLASSES.index(row["type"][0]) + int(row["type"][1:]),
             row[luminosity]) for row in sources.rows_of(ABSOLUTE)]
    return sorted((at, float(value)) for at, value in rows if value)


def absolute(kind):
    """Between the types of the table; before the first and after the last
    that it has for the luminosity class, theirs."""
    letter, part, luminosity = kind
    if letter in ODD:
        letter, fixed, luminosity = ODD[letter]
        part = part if fixed is None else fixed
    rows = known(ALSO.get(luminosity, luminosity))
    at = min(max(10 * CLASSES.index(letter) + part, rows[0][0]), rows[-1][0])
    low, high = next(pair for pair in zip(rows, rows[1:] + rows[-1:])
                     if pair[0][0] <= at <= pair[1][0])
    if low[0] == high[0]:
        return low[1]
    share = (at - low[0]) / (high[0] - low[0])
    return low[1] + share * (high[1] - low[1])


def types(texts, rows, wanted):
    """Those of Wikidata, then those of the catalogs."""
    found, source = {}, {}
    for hd in wanted:
        own = [("wikidata", agreed([text])) for text in texts[hd]]
        # The first that says a luminosity class, or else the first.
        kinds = [it for it in own if it[1]] + [
            (mark, kind) for mark, it in rows[hd] if (kind := agreed([it]))]
        if kinds:
            source[hd], (letter, part, luminosity) = next(
                (it for it in kinds if it[1][2]), kinds[0])
            usual = [order[0] for letters, order in COMMON.items()
                     if letter in letters]
            found[hd] = letter, part, luminosity or "".join(usual)
    return found, source
