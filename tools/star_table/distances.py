"""The most likely distances of the stars.

Three things are weighed, each by how sure it is:

- the magnitude, with the mean absolute magnitude of the spectral type
- the motion: stars of a kind drift past the Sun in much the same way, so
  one that moves far across the sky in a year is likely near
- the parallax, where one was measured

How far the stars of a kind stray from their mean magnitude and from their
common motion is not from elsewhere: for each group of types it is what makes
the stars of this very table likeliest. No newer distance is used, neither
here nor to choose any of the numbers below.
"""
import numpy

LIGHT_YEARS_PER_PARSEC = 3.261564
LIGHT_KM_PER_S = 299792.458
# The distances that are tried, in light years, and in how many steps: few to
# learn of a group, many to place a star.
NEAREST, FARTHEST = 3.0, 5000.0
ROUGH, FINE = 140, 600
# The mean errors of a parallax: 1.48 times the probable one, and what the
# observatories differ by, in thousandths of an arc second.
PROBABLE, OBSERVATORIES = 1.48, 4.0
# In km/s: of a measured velocity, and the least that stars of a group stray.
VELOCITY_ERROR, LEAST = 2.0, 4.0
# One star in ten strays much more than the others.
STRAYS = ((0.9, 1.0), (0.1, 2.8))
# Tried for a group: how much fainter it is than the table of absolute
# magnitudes says, and how much its stars differ.
FAINTER = numpy.arange(-1.5, 3.51, 0.25)
SPREADS = numpy.arange(0.3, 2.06, 0.25)
ROUNDS = 30
# To the center of the galaxy, along its turning, and to its north pole.
GALAXY = numpy.array([
    [-0.0548755604, -0.8734370902, -0.4838350155],
    [0.4941094279, -0.4448296300, 0.7469822445],
    [-0.8676661490, -0.1980763734, 0.4559837762]])


def group(kind):
    """What stars a type is weighed with."""
    letter, part, luminosity = kind
    hot = letter in "OBW"  # cspell:disable-line
    if luminosity in ("I", "Ia", "Iab", "Ib", "II"):
        return "hot supergiants" if hot else "supergiants"
    if hot:
        return "B8 and B9" if letter == "B" and part >= 8 else "O to B7"
    dwarf = luminosity in ("V", "IV")
    if letter in "AF":
        return letter + (" dwarfs" if dwarf else " giants")
    if dwarf:
        return "cool dwarfs"
    return f"{letter if letter in 'GK' else 'M'} giants"


def drift(ways, speeds):
    """The mean velocity of stars and how much they stray from it along each
    axis, from their speeds along these ways, away from the Sun."""
    near = numpy.ones(len(speeds), bool)
    stray = numpy.array([20.0, 15.0, 10.0])
    for _ in range(ROUNDS):
        weight = 1 / (ways**2 @ stray**2)
        mean = numpy.linalg.solve(
            (ways * weight[:, None]).T @ ways, ways.T @ (weight * speeds))
        off = speeds - ways @ mean
        near = off**2 * weight < 9
        squares = numpy.linalg.lstsq(
            ways[near]**2, off[near]**2, rcond=None)[0]
        stray = numpy.sqrt(numpy.maximum(squares, LEAST**2))
    return mean, stray


def by_motion(sky, across, speeds, mean, stray, tried):
    """How likely each distance is by the motion, as logarithms. `sky` has
    the ways to the east, to the north, and outward for each star."""
    ways = sky @ GALAXY.T
    usual = ways @ mean
    spread = numpy.einsum("nij,j,nkj->nik", ways, stray**2, ways)
    known = numpy.isfinite(speeds)
    found = numpy.zeros((len(sky), len(tried)))
    for share, wider in STRAYS:
        for some, parts in ((known, 3), (~known, 2)):
            if not some.any():
                continue
            size = (spread[some][:, :parts, :parts] * wider**2
                    + numpy.eye(parts) * VELOCITY_ERROR**2)
            off = [across[some][:, i, None] * tried - usual[some][:, i, None]
                   for i in (0, 1)]
            if parts == 3:
                off.append(numpy.repeat(
                    (speeds[some] - usual[some][:, 2])[:, None],
                    len(tried), axis=1))
            off = numpy.stack(off, 1)
            far = numpy.einsum(
                "nid,nij,njd->nd", off, numpy.linalg.inv(size), off)
            found[some] += (share * numpy.exp(-far / 2) * tried**2
                            / numpy.sqrt(numpy.linalg.det(size))[:, None])
    return numpy.log(found + 1e-300)


def by_magnitude(magnitudes, usual, fainter, spread, tried):
    absolute = magnitudes[:, None] - 5 * numpy.log10(
        tried / (10 * LIGHT_YEARS_PER_PARSEC))
    off = (absolute - usual[:, None] - fainter) / spread
    return -off**2 / 2 - numpy.log(spread)


def by_parallax(parallaxes, tried):
    """`parallaxes` has the size and the probable error, or NaN."""
    size, error = parallaxes.T[:, :, None]
    error = numpy.hypot(PROBABLE * error, OBSERVATORIES)
    off = (1000 * LIGHT_YEARS_PER_PARSEC / tried - size) / error
    return numpy.nan_to_num(-off**2 / 2, nan=0.0)


def likeliest(magnitudes, usual, others, tried):
    """The two numbers for a group that suit all its stars best."""
    def suits(pair):
        found = by_magnitude(magnitudes, usual, *pair, tried) + others
        most = found.max(1)
        return (most + numpy.log(
            numpy.exp(found - most[:, None]).sum(1))).sum()
    return max(((fainter, spread) for fainter in FAINTER
                for spread in SPREADS), key=suits)


def estimated(stars):
    """Light years by HD number. `stars` has for each its HD number: the
    direction in degrees and the motion in arc seconds a year to the east and
    the north, the magnitude, the type, its absolute magnitude, the velocity
    away from the Sun in km/s or None, and the parallax and its probable
    error in thousandths of an arc second, or None."""
    groups = {}
    for hd, star in sorted(stars.items()):
        groups.setdefault(group(star["kind"]), []).append(hd)
    found = {}
    rough, fine = (numpy.geomspace(NEAREST, FARTHEST, steps)
                   for steps in (ROUGH, FINE))
    for name, hds in sorted(groups.items()):
        own = [stars[hd] for hd in hds]
        ra, dec, east, north, magnitudes, usual = numpy.array(
            [[star[key] for key in (
                "ra", "dec", "east", "north", "magnitude", "absolute")]
             for star in own]).T
        ra, dec = numpy.radians(ra), numpy.radians(dec)
        outward = numpy.stack([numpy.cos(dec) * numpy.cos(ra),
                               numpy.cos(dec) * numpy.sin(ra),
                               numpy.sin(dec)], 1)
        eastward = numpy.stack(
            [-numpy.sin(ra), numpy.cos(ra), 0 * ra], 1)
        sky = numpy.stack(
            [eastward, numpy.cross(outward, eastward), outward], 1)
        # In km/s for each light year.
        across = numpy.radians(
            numpy.stack([east, north], 1) / 3600) * LIGHT_KM_PER_S
        speeds = numpy.array([
            numpy.nan if star["speed"] is None else star["speed"]
            for star in own])
        parallaxes = numpy.array([
            star["parallax"] or (numpy.nan, numpy.nan) for star in own])
        measured = numpy.isfinite(speeds)
        mean, stray = drift((outward @ GALAXY.T)[measured], speeds[measured])

        def others(tried):
            return (by_motion(sky, across, speeds, mean, stray, tried)
                    + by_parallax(parallaxes, tried))
        fainter, spread = likeliest(
            magnitudes, usual, others(rough), rough)
        sums = others(fine) + by_magnitude(
            magnitudes, usual, fainter, spread, fine)
        sums = numpy.cumsum(numpy.exp(sums - sums.max(1)[:, None]), 1)
        # As likely nearer as farther.
        for hd, row in zip(hds, sums / sums[:, -1:]):
            found[hd] = float(numpy.exp(
                numpy.interp(0.5, row, numpy.log(fine))))
        print(f"{name}: {len(hds)} stars, {fainter:+.2f} mag, "
              f"spread {spread:.2f}, strays {stray.round(1)} km/s")
    return found
