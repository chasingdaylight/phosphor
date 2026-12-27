"""The Earth and the Moon."""

import contourpy
import numpy as np
from scipy import ndimage

from . import sphere

COAST_TOLERANCE = 0.45
MIN_ISLAND = 1.8
MIN_LAKE = 2.5
MOON_RADIUS_KM = 1737.4
# The shore of the maria, a contour of the smoothed color map: gray level and
# tolerance.
SHORE = 152, 0.45
MIN_MARE = 4.5
# Mare Frigoris is paler than the others: gray level, and the box of its
# longitudes and latitudes.
FRIGORIS = 164, (-48, 40), (48, 66)

# The craters drawn, and all others this wide, in km.
CRATERS = '''
    Tycho Copernicus Kepler Aristarchus Plato Langrenus Proclus Theophilus
    Tsiolkovskiy Clavius Ptolemaeus Alphonsus Arzachel Cyrillus Catharina
    Petavius Grimaldi Gassendi Archimedes Aristoteles Eudoxus Posidonius
    Eratosthenes Cleomedes Endymion Atlas Hercules Schickard Longomontanus
    Maginus Albategnius Hipparchus Furnerius Piccolomini Fracastorius
    Purbach Walther Macrobius Bullialdus Pitatus Stofler Maurolycus Janssen
    Vendelinus Riccioli Aristillus Humboldt Bailly Hertzsprung Korolev
    Apollo Gagarin Mendeleev Poincare Planck Schrodinger Compton Fabry
    d_Alembert Campbell Birkhoff Mach Aitken Jackson Leibnitz Landau Fermi
    Milne Pasteur Rowland Lorentz Galois Oppenheimer
'''.split()
OTHER_CRATERS = 140
# The two great ring scarps of Mare Orientale: center, diameters in km.
ORIENTALE = ((-94.7, -19.9), (620, 930))
# The bright rays: crater, bearing from north through east, length.
RAYS = {
    'Tycho': [(12, 34), (48, 40), (250, 18), (325, 30)],
    'Copernicus': [(20, 12), (75, 10), (130, 9), (190, 12), (245, 10),
                   (300, 13)],
    'Kepler': [(40, 8), (110, 7), (180, 8), (260, 10), (325, 7)],
}


def earth(cache):
    about = ['Coastlines and the largest lakes of the Earth: brightness, '
             'then east longitude and latitude.',
             'From Natural Earth v5.1.2, 1:110m (public domain).']
    strokes = []
    for feature in cache.json('coast.json')['features']:
        line = np.array(feature['geometry']['coordinates'])
        if sphere.extent(line) >= MIN_ISLAND:
            strokes.append((1, sphere.simplify(line, COAST_TOLERANCE)))
    for feature in cache.json('lakes.json')['features']:
        for ring in feature['geometry']['coordinates']:
            if sphere.extent(ring) >= MIN_LAKE:
                line = sphere.simplify(ring, COAST_TOLERANCE)
                strokes.append((0.7, line))
    return about, strokes


def moon(cache):
    about = ['Maria, craters and rays of the Moon: brightness, then east '
             'longitude and latitude.',
             'Maria: contours of the color map of NASA SVS 4720, CGI Moon '
             'Kit. Craters: IAU/USGS Gazetteer',
             'of Planetary Nomenclature. Rays: drawn by hand.']
    strokes = maria(cache.gray('moon.jpg'))
    craters = cache.craters()
    chosen = [name for name, (_, _, diameter) in craters.items()
              if diameter >= OTHER_CRATERS]
    chosen += [name.replace('_', ' ') for name in CRATERS]
    for name in dict.fromkeys(chosen):
        lon, lat, diameter = craters[name]
        radius = np.degrees(diameter / 2 / MOON_RADIUS_KM)
        sides = 7 if radius < 1.2 else 10 if radius < 3 else 15
        strokes.append((1, sphere.ellipse(
            (lon, lat), radius, radius, 0, sides)))
    center, rings = ORIENTALE
    for diameter in rings:
        radius = np.degrees(diameter / 2 / MOON_RADIUS_KM)
        strokes.append((1, sphere.ellipse(center, radius, radius, 0, 20)))
    for name, rays in RAYS.items():
        lon, lat, diameter = craters[name.replace("_", " ")]
        start = 1.6 * np.degrees(diameter / 2 / MOON_RADIUS_KM)
        for bearing, length in rays:
            way = np.array([np.sin(np.radians(bearing)),
                            np.cos(np.radians(bearing))])
            middle = start + 0.4 * (length - start)
            line = sphere.around((lon, lat), [way * start, way * middle,
                                              way * length])
            strokes.append((1, line))
    return about, strokes


def maria(gray):
    """Outlines of the dark plains on a map centered on longitude 0."""
    step = gray.shape[1] / 360
    smooth = ndimage.gaussian_filter(gray, 0.75 * step,
                                     mode=('nearest', 'wrap'))
    lon = (np.arange(gray.shape[1]) + 0.5) / step - 180
    lat = 90 - (np.arange(gray.shape[0]) + 0.5) / step
    contours = contourpy.contour_generator(lon, lat, smooth)
    strokes = []
    shore, tolerance = SHORE
    for line in contours.lines(shore):
        if (sphere.extent(line) >= MIN_MARE
                and np.abs(line[:, 1]).max() < 72):
            strokes.append((1, sphere.simplify(line, tolerance)))
    level, east, north = FRIGORIS
    inside = (lon >= east[0]) & (lon <= east[1])
    rows = (lat >= north[0]) & (lat <= north[1])
    contours = contourpy.contour_generator(lon[inside], lat[rows],
                                           smooth[np.ix_(rows, inside)])
    for line in contours.lines(level):
        if sphere.extent(line) >= MIN_MARE:
            strokes.append((1, sphere.simplify(line, tolerance)))
    return strokes
