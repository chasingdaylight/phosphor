"""Small sketches of the Andromeda Galaxy and the Orion nebula."""

import numpy as np

from . import sphere

# Position, shape, and tilt as published in the RC3 galaxy catalog. It has a
# length of 3.17 degrees; 2.5 is that of the Digistar drawing, without the
# faint rim.
M31_CENTER = (10.685, 41.269)
M31_AXES = (2.5 / 2, 2.5 / 2 * 61.7 / 190.5)
M31_ANGLE = 35

# The Trapezium.
M42_CENTER = (83.819, -5.387)
# Offsets from it in arc minutes, east and north. The nebula is 85 by 60 wide
# and opens to the south; the dark bay ("fish's mouth") cuts in from the
# northeast.
M42_WINGS = [(3, 3), (11, 6), (20, 3), (27, -9), (30, -26), (24, -46),
             (12, -60), (-4, -66), (-18, -56), (-27, -36), (-30, -14),
             (-26, 6), (-16, 17), (-6, 19), (0, 9), (3, 3)]
M42_BRIGHT = [(1, 2), (5, -1), (4, -5), (-1, -6), (-6, -3), (-7, 3),
              (-3, 5), (1, 2)]
# M43, the detached patch north of the bay.
M43 = [(5, 6), (9, 9), (7, 14), (2, 12), (5, 6)]


def andromeda(_cache):
    about = ['The Andromeda galaxy M31: brightness, then J2000 right '
             'ascension and declination.',
             'Our own sketch, from the published position, shape and tilt.']
    major, minor = M31_AXES
    parts = [(0.5, 1, 16), (0.7, 0.55, 12), (1, 0.13, 6)]
    return about, [
        (brightness, sphere.ellipse(M31_CENTER, major * scale, minor * scale,
                                    M31_ANGLE, sides))
        for brightness, scale, sides in parts]


def orion(_cache):
    about = ['The Orion nebula M42 with M43: brightness, then J2000 right '
             'ascension and declination.',
             'Our own sketch, drawn by hand around the position of the '
             'Trapezium.']
    parts = [(0.5, M42_WINGS), (1, M42_BRIGHT), (0.7, M43)]
    return about, [(brightness, sphere.around(M42_CENTER,
                                              np.array(line) / 60))
                   for brightness, line in parts]
