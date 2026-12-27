"""Generate the surface and sky drawings in src/data.

Usage: python tools/sky_art.py CACHE_DIR OUTPUT_DIR [--only NAME ...]
                               [--preview DIR]

Needs numpy, scipy, pillow and contourpy. Downloads what is missing into
CACHE_DIR. The random seeds are fixed, so the same downloads give the same
files. The outputs are regenerated, never edited by hand.

Sources (terms and acknowledgments: src/data/licenses.md):
  earth.lines     Natural Earth v5.1.2, 1:110m coastlines and lakes
  moon.lines      NASA SVS 4720 "CGI Moon Kit" color map; IAU/USGS Gazetteer
                  of Planetary Nomenclature (crater centers and diameters)
  milkyway.lines  COBE DIRBE zodi-subtracted maps, through NASA SkyView
                  (no star catalog: those of ESA's Hipparcos, Tycho and Gaia
                  do not allow commercial use)
  m31.lines       drawn from published position, size and tilt
  m42.lines       drawn by hand from published positions
  ir*.dots        IRAS, IRIS reprocessing, through NASA SkyView
  radio*.dots     Dickey and Lockman 21 cm (1420 MHz) hydrogen map, SkyView
  gamma*.dots     Compton EGRET 10 channel map, SkyView
  xray.dots       HEAO 1 A-1 X-ray source catalog, HEASARC
"""

import argparse
import os

from sky_art import dots, globes, milkyway, nebulae, preview, sources, sphere

DRAWINGS = {
    'earth.lines': globes.earth,
    'moon.lines': globes.moon,
    'milkyway.lines': milkyway.milky_way,
    'm31.lines': nebulae.andromeda,
    'm42.lines': nebulae.orion,
    **dots.DRAWINGS,
}


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('cache')
    parser.add_argument('output')
    parser.add_argument('--only', nargs='+', choices=DRAWINGS, metavar='NAME',
                        default=list(DRAWINGS))
    parser.add_argument('--preview', metavar='DIR',
                        help='also write PNG pictures of the drawings')
    args = parser.parse_args()
    cache = sources.Cache(args.cache)
    os.makedirs(args.output, exist_ok=True)
    for name in args.only:
        about, strokes = DRAWINGS[name](cache)
        path = os.path.join(args.output, name)
        sphere.write(path, about, strokes)
        points = sum(len(line) for _, line in strokes)
        print(f'{name}: {len(strokes)} strokes, {points} points, '
              f'{os.path.getsize(path)} bytes', flush=True)
        if args.preview:
            os.makedirs(args.preview, exist_ok=True)
            preview.render(path, os.path.join(args.preview, name + '.png'))


if __name__ == '__main__':
    main()
