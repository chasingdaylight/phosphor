"""The band of the Milky Way as seen from the Earth.

Slanted strokes across the band, as in an engraving, brighten and fade with
the glow: strong in the star clouds, faint or absent in the dark rifts. They
are a degree apart, so that they run together when out of focus. All of it is
worked out in galactic coordinates.
"""

import numpy as np
from scipy import ndimage

from . import sphere

STEP = 360 / 1024  # degrees per pixel of the glow
# The ratio of the brightness at 1.25 and 2.2 micrometers without dust, how
# strongly the light we see fades as it falls, and the glow of the dust in
# MJy/sr that halves the starlight.
CLEAR_COLOR = 1.4
REDDENING = 2.5
DUST_SCALE = 40
# The share of the starlight that lies in front of the dust.
FOREGROUND = 0.05
# The galactic latitude where the band has faded out.
EDGE = 23
# The hatching, in degrees: distance between strokes along the galactic plane,
# their slant to it, how far from it they reach, and how often they may change.
SPACING = 1.125
SLANT = 62
REACH = 26
SAMPLE = 1
# The brightness by the glow, and its steps, too small to be seen.
GLOW = [0.06, 0.2, 0.45, 0.75]
SHADES = [0, 0.29, 0.63, 0.98]
SHADE_STEP = 0.07
# The Magellanic Clouds: center, then ellipses as (brightness, semi-major,
# semi-minor axis, position angle, sides), after their published sizes.
LARGE_CLOUD = ((80.9, -69.75), [(0.4, 3.9, 3.2, 170, 14),
                                (0.7, 1.9, 0.75, 115, 10)])
SMALL_CLOUD = ((13.2, -72.8), [(0.4, 2.0, 1.1, 45, 10),
                               (0.7, 0.95, 0.4, 45, 7)])


def milky_way(cache):
    about = ['The Milky Way and the Magellanic Clouds: brightness, then '
             'J2000 right ascension and declination.',
             'Our own drawing, after the starlight and dust in the maps of '
             'COBE DIRBE, from NASA SkyView.']
    glow = visible_glow(cache.sky('starlight.fits'), cache.sky('dust.fits'))
    lines = hatching(glow)
    strokes = [(brightness, sphere.from_galactic(line))
               for brightness, line in lines]
    for center, ellipses in (LARGE_CLOUD, SMALL_CLOUD):
        strokes += [(brightness, sphere.ellipse(center, *shape))
                    for brightness, *shape in ellipses]
    return about, strokes


def visible_glow(near_infrared, dust):
    """The glow of the stars as the eye would see it, from 0 to 1.

    The infrared shows the stars behind the dust as well. Dust reddens and
    dims them, by the ratio of the brightness at 1.25 and at 2.2 micrometers
    and by its own glow at 100 micrometers; so the dark rifts come out.
    """
    blue, red = (clean(band) for band in near_infrared)
    color = np.clip(blue / np.maximum(red, 1e-3) / CLEAR_COLOR, 0, 1.15)
    veil = 1 + np.clip(clean(dust) - 5, 0, None) / DUST_SCALE
    seen = FOREGROUND + (1 - FOREGROUND) * color ** REDDENING / veil
    glow = np.sqrt(np.clip(blue, 0, None) * seen)
    lat = np.abs(np.arange(glow.shape[0]) * STEP - 90)
    dark = np.median(glow[(lat > 20) & (lat < 25)])
    fade = np.clip((EDGE - lat) / 8, 0, 1)[:, None] ** 0.5
    return fade * np.clip(
        (glow - dark) / (np.percentile(glow, 99) - dark), 0, 1)


def clean(band):
    """Drop single bright stars, smooth, and take off the even background."""
    band = ndimage.median_filter(band, 5, mode='wrap')
    band = soften(band, 0.6)
    return band - np.percentile(band, 3)


def soften(grid, sigma):
    return ndimage.gaussian_filter(grid, sigma / STEP,
                                   mode=('nearest', 'wrap'))


def hatching(glow):
    """Slanted strokes across the band, cut where the glow changes."""
    soft = soften(glow, 0.8)
    lines = []
    way = np.array([np.cos(np.radians(SLANT)), np.sin(np.radians(SLANT))])
    up = np.arange(-REACH, REACH + SAMPLE / 2, SAMPLE)
    for start in np.arange(0, 360, SPACING):
        # Alternate strokes are moved along by half a sample, so that the
        # cuts do not line up.
        along = up + (SAMPLE / 2 if start / SPACING % 2 else 0)
        path = sphere.around((start, 0), along[:, None] * way)
        middle = sphere.around((start, 0), (along[1:, None] - SAMPLE / 2)
                               * way)
        level = np.array([soft[pixel(spot)] for spot in middle])
        shade = np.round(np.interp(level, GLOW, SHADES) / SHADE_STEP)
        first = 0
        for last in range(1, len(shade) + 1):
            if last == len(shade) or shade[last] != shade[first]:
                if shade[first] > 0:
                    lines.append((shade[first] * SHADE_STEP,
                                  path[[first, last]]))
                first = last
    return lines


def pixel(spot):
    return int((spot[1] + 90) / STEP), int(spot[0] / STEP) % int(360 / STEP)
