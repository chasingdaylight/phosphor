"""The skies in dots: infrared, radio, gamma rays, and X-rays.

A survey map becomes dots whose density follows the compressed intensity,
spread evenly (blue noise). The dots are in random order, so the first part
of a file is a fair, thinner sample of the same sky.
"""

import functools

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

from . import sphere

CELL = 0.5  # degrees per pixel of the maps
# How fast the gamma-ray dots get dimmer where they are fewer.
DIMMING = 1.5
# How many radio sources there are, and what the weakest that the catalog can
# have is, in thousandths of a jansky.
RADIO = 10000
WEAK = 100
# What it lacks, too strong or too wide for it: Cassiopeia A, Cygnus A, and the
# Crab nebula. Right ascension, declination, and flux, by the spectra of Baars
# et al. 1977, A&A 61, 99.
STRONGEST = [(350.86, 58.81, 2.1e6), (299.87, 40.73, 1.59e6),
             (83.63, 22.01, 9.4e5)]


def infrared(name, microns, count, strays, seed, cache):
    about = [f'The infrared sky at {microns} micrometers: brightness, then '
             'J2000 right ascension and declination.',
             'Density after the IRAS survey (IRIS reprocessing, from NASA '
             'SkyView); the strips it missed are filled in.']
    grid = remove_dust(cache.sky(f'{name}.fits'))
    density = cut(compress(blur(grid, 0.5), 0.7), 0.05)
    # Away from the Milky Way, keep what is also a cloud at 100 micrometers:
    # the dust near the Sun is not.
    clouds = blur(remove_dust(cache.sky('ir100.fits')), 1)
    density *= np.where(latitude() < 8, 1, np.clip(clouds / 8 - 1, 0, 1))
    dots = scatter(density, count, seed, strays)
    return about, [(0.5, dot) for dot in dots]


def radio(first, count, cache, strip=(-90, 90)):
    """The strongest sources in a strip of declination, after the first."""
    about = ['Radio sources at 1.4 GHz: brightness by the logarithm of the '
             'flux, then J2000 right ascension and declination.',
             'From the Northern Sky Catalog of White and Becker (1992), from '
             'HEASARC, which ends at declination -6, and three stronger ones.']
    rows = np.array([row[1:4] for row in cache.table('north20cm.txt')], float)
    rows = np.concatenate([STRONGEST, rows])
    rows = rows[np.argsort(-rows[:, 2], kind='stable')]
    top = rows[0, 2]
    if first:
        about.append(f'More sources between declination {strip[0]} and '
                     f'{strip[1]}, to add to radio.dots.')
    rows = rows[first:]
    rows = rows[(rows[:, 1] >= strip[0]) & (rows[:, 1] <= strip[1])][:count]
    level = np.log(rows[:, 2] / WEAK) / np.log(top / WEAK)
    return about, [(0.4 + 0.6 * up, [spot])
                   for up, spot in zip(level, rows[:, :2])]


def gamma(name, energies, smoothing, count, seed, cache):
    about = [f'The gamma-ray sky at {energies} MeV: brightness, then J2000 '
             'right ascension and declination.',
             'Density and brightness after the Compton EGRET survey, from '
             'NASA SkyView.']
    density = compress(blur(cache.sky(f'{name}.fits'), smoothing), 1.0)
    # The band fades out by 30 degrees; beyond, only the strong sources.
    band = cut(density, 0.05) * np.clip((28 - latitude()) / 22, 0, 1)
    excess = np.clip(density - blur(density, 6), 0, None)
    density = np.maximum(band, 2 * excess * strong_sources(cache))
    dots = scatter(density, count, seed)
    level = sample(density, dots[:, 0]) ** DIMMING
    return about, list(zip(np.round(0.3 + 0.4 * level, 2), dots))


def xray(cache):
    about = ['The sources of the HEAO 1 A-1 X-ray catalog (Wood et al. '
             '1984), from HEASARC: brightness by the',
             'logarithm of the count rate, then J2000 right ascension and '
             'declination.']
    rows = np.array([row[1:4] for row in cache.table('heao_a1.txt')], float)
    level = np.log(np.maximum(rows[:, 2], 1e-4))
    level = (level - level.min()) / (level.max() - level.min())
    return about, [(0.5 + 0.5 * up, [spot])
                   for up, spot in zip(level, rows[:, :2])]


DRAWINGS = {
    'ir12.dots': functools.partial(infrared, 'ir12', 12, 7800, 60, 12),
    'ir25.dots': functools.partial(infrared, 'ir25', 25, 8600, 30, 25),
    'ir60.dots': functools.partial(infrared, 'ir60', 60, 9400, 0, 60),
    'ir100.dots': functools.partial(infrared, 'ir100', 100, 9700, 0, 100),
    'radio.dots': functools.partial(radio, 0, RADIO),
    'radio1.dots': functools.partial(radio, RADIO, 500, strip=(53, 82)),
    'gamma70.dots': functools.partial(gamma, 'gamma70', '70 to 150', 1.5,
                                      9300, 70),
    'gamma150.dots': functools.partial(gamma, 'gamma150', '150 to 300', 1.1,
                                       9300, 150),
    'gamma300.dots': functools.partial(gamma, 'gamma300', '300 to 4000', 0.8,
                                       5000, 300),
    'xray.dots': xray,
}


def directions():
    """The unit vectors of the pixel centers."""
    lon, lat = np.meshgrid(np.arange(0, 360, CELL) + CELL / 2,
                           np.arange(-90, 90, CELL) + CELL / 2)
    return sphere.vectors(np.stack([lon.ravel(), lat.ravel()], axis=1))


def latitude():
    """The distance of each pixel from the galactic plane, in degrees."""
    up = np.degrees(np.arcsin(directions() @ sphere.GALACTIC[2]))
    return np.abs(up).reshape(round(180 / CELL), -1)


def fill(grid):
    """Bridge pixels without data along each circle of declination."""
    grid = grid.copy()
    columns = np.arange(grid.shape[1])
    for row in grid:
        good = np.isfinite(row)
        # The rims of a gap are unreliable, so take the medians beside it.
        soft = ndimage.median_filter(np.where(good, row, np.inf), 9,
                                     mode='wrap')
        soft = np.where(np.isfinite(soft), soft, np.nan)
        known = good & np.isfinite(soft)
        row[~good] = np.interp(columns[~good], columns[known], soft[known],
                               period=len(row))
    return grid


def blur(grid, sigma):
    """Gaussian blur by sigma degrees, wider in RA toward the poles."""
    out = ndimage.gaussian_filter1d(grid, sigma / CELL, axis=0)
    lat = np.arange(-90, 90, CELL) + CELL / 2
    for row, up in zip(out, lat):
        width = min(sigma / CELL / np.cos(np.radians(up)), 180)
        row[:] = ndimage.gaussian_filter1d(row, width, mode='wrap')
    return out


def remove_dust(grid):
    """The sky without the smooth glow of the warm dust near the Sun.

    That glow is a wide blur of the clear sky, with the Milky Way and the
    sources left out. The gaps cross it, so away from the Milky Way they get
    the plain level of the rest of the sky.
    """
    gap = ~np.isfinite(grid)
    grid = np.clip(fill(grid), 0, None)
    away = latitude() > 15
    clear = away & ~gap & (grid < np.percentile(grid[away], 93))
    glow = blur(np.where(clear, grid, 0), 5)
    glow /= np.maximum(blur(clear.astype(float), 5), 1e-3)
    rest = np.clip(grid - 1.15 * glow, 0, None)
    rim = ndimage.binary_dilation(gap, iterations=3) & away
    rest[rim] = rest[away & ~rim].mean() / 2
    return rest


def strong_sources(cache):
    """Soft discs on the gamma-ray sources away from the galactic plane.

    They are found on the map of the highest energies, the sharpest one.
    """
    density = compress(blur(cache.sky('gamma300.fits'), 0.8), 1.0)
    peaks = (density - blur(density, 6) > 0.075) & (latitude() > 18)
    return np.clip(20 * blur(peaks.astype(float), 1.5), 0, 1)


def cut(density, level):
    """Take a level off the density, so that the faint sky gets no dots."""
    return np.clip(density - level, 0, None) / (1 - level)


def compress(grid, power):
    """Density from 0 to 1: a power of the intensity."""
    lat = np.arange(-90, 90, CELL) + CELL / 2
    weight = np.repeat(np.cos(np.radians(lat)), grid.shape[1])
    order = np.argsort(grid.ravel())
    share = np.cumsum(weight[order])
    top = grid.ravel()[order][np.searchsorted(share, 0.997 * share[-1])]
    return np.clip(grid / top, 0, 1) ** power


def sample(density, points):
    """The density at (longitude, latitude) points."""
    column = (points[:, 0] / CELL).astype(int) % density.shape[1]
    row = np.clip(((points[:, 1] + 90) / CELL).astype(int), 0,
                  density.shape[0] - 1)
    return density[row, column]


def scatter(density, count, seed, strays=0):
    """Blue-noise dots: no two closer than a radius set by the density.

    Of the count, strays are spread evenly over the whole sky; fewer than 30
    find no radius.
    """
    random = np.random.default_rng(seed)
    if strays:
        dots = np.concatenate([
            scatter(density, count - strays, seed),
            scatter(np.ones_like(density), strays, seed + 1)])
        return random.permutation(dots)
    pool = []
    while sum(map(len, pool)) < 12 * count:
        size = 200000
        spots = np.stack([random.uniform(0, 360, size), np.degrees(
            np.arcsin(random.uniform(-1, 1, size)))], axis=1)
        pool.append(spots[random.random(size) < sample(density, spots)])
    points = np.concatenate(pool)[:12 * count]
    unit = sphere.vectors(points)
    tree = cKDTree(unit)
    radius = 1 / np.sqrt(sample(density, points))
    # The discs of half the radius cannot cover more than the sphere.
    lat = np.arange(-90, 90, CELL) + CELL / 2
    mean = np.average(density.mean(axis=1), weights=np.cos(np.radians(lat)))
    low, high = 0.0, 4 * np.sqrt(mean / count)
    best = None
    while best is None or len(best) > max(1.02 * count, count + 5):
        scale = (low + high) / 2
        chosen = darts(tree, unit, scale * radius)
        if len(chosen) >= count:
            low, best = scale, chosen
        else:
            high = scale
    return points[best[:count]][:, None, :]


def darts(tree, unit, radius):
    """Indexes of the points kept, taking them in order."""
    near = tree.query_ball_point(unit, np.minimum(radius, 0.5))
    free = np.ones(len(unit), bool)
    chosen = []
    for index, others in enumerate(near):
        if free[index]:
            chosen.append(index)
            free[others] = False
    return np.array(chosen)
