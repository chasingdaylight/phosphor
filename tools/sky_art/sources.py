"""Downloads and readers of the source data."""

import io
import json
import os
import struct
import time
import urllib.parse
import urllib.request
import zipfile

import numpy as np
from PIL import Image

NATURAL_EARTH = ('https://raw.githubusercontent.com/nvkelso/'
                 'natural-earth-vector/v5.1.2/geojson/')
SVS = 'https://assets.science.nasa.gov/content/dam/science/cds/svs/a000000/'
SKYVIEW = ('https://skyview.gsfc.nasa.gov/current/cgi/runquery.pl?'
           'Position=0,0&Projection=Car&Size=360,180&Return=FITS&')
EQUATORIAL = SKYVIEW + 'Coordinates=J2000&Pixels=720,360&Survey='
GALACTIC = SKYVIEW + 'Coordinates=Galactic&Pixels=1024,512&Survey='
HEASARC = 'https://heasarc.gsfc.nasa.gov/xamin/vo/tap/sync?'
QUERY = {'REQUEST': 'doQuery', 'LANG': 'ADQL', 'FORMAT': 'text'}
HEAO_QUERY = 'SELECT name,ra,dec,count_rate FROM a1 ORDER BY name'
RADIO_QUERY = 'SELECT name,ra,dec,flux_20_cm FROM north20cm ORDER BY name'

URLS = {
    'coast.json': NATURAL_EARTH + 'ne_110m_coastline.geojson',
    'lakes.json': NATURAL_EARTH + 'ne_110m_lakes.geojson',
    'moon.jpg': SVS + 'a004700/a004720/lroc_color_2k.jpg',
    'moon_names.zip': ('https://asc-planetarynames-data.s3.us-west-2.'
                       'amazonaws.com/MOON_nomenclature_center_pts.zip'),
    # ebins: first channel (from 0), channels per plane, planes. A plane is
    # the sum of its channels.
    'starlight.fits': GALACTIC + 'COBE+DIRBE/ZSMA&ebins=0,1,2',
    'dust.fits': GALACTIC + 'COBE+DIRBE/ZSMA&ebins=7,1,1',
    'ir12.fits': EQUATORIAL + 'IRIS+12',
    'ir25.fits': EQUATORIAL + 'IRIS+25',
    'ir60.fits': EQUATORIAL + 'IRIS+60',
    'ir100.fits': EQUATORIAL + 'IRIS+100',
    'gamma70.fits': EQUATORIAL + 'EGRET+(3D)&ebins=2,2,1',
    'gamma150.fits': EQUATORIAL + 'EGRET+(3D)&ebins=4,1,1',
    'gamma300.fits': EQUATORIAL + 'EGRET+(3D)&ebins=5,4,1',
    'heao_a1.txt': HEASARC + urllib.parse.urlencode(
        QUERY | {'QUERY': HEAO_QUERY}),
    'north20cm.txt': HEASARC + urllib.parse.urlencode(
        QUERY | {'QUERY': RADIO_QUERY, 'MAXREC': 100000}),
}
MAGIC = {'.fits': b'SIMPLE', '.jpg': b'\xff\xd8', '.zip': b'PK',
         '.json': b'{', '.txt': b'name'}


class Cache:
    """The downloaded sources, by the names in URLS."""

    def __init__(self, folder):
        self.folder = folder
        os.makedirs(folder, exist_ok=True)

    def path(self, name):
        path = os.path.join(self.folder, name)
        if not os.path.exists(path):
            data = download(URLS[name], MAGIC[os.path.splitext(name)[1]])
            with open(path, 'wb') as file:
                file.write(data)
        return path

    def json(self, name):
        with open(self.path(name), encoding='utf-8') as file:
            return json.load(file)

    def gray(self, name):
        """An image as an array of brightness, 0 to 255, first row north."""
        return np.asarray(Image.open(self.path(name)).convert('L'), float)

    def sky(self, name):
        """A SkyView map as an array [latitude, longitude].

        Rows run from south to north, columns from longitude 0 eastward.
        Pixels without data are NaN. A map of several bands has the band as
        its first index.
        """
        with open(self.path(name), 'rb') as file:
            grid = read_fits(file.read())
        if len(grid) == 1:
            grid = grid[0]
        return np.roll(grid[..., ::-1], -(grid.shape[-1] // 2), axis=-1)

    def craters(self):
        """Lunar craters: name to (longitude, latitude, diameter in km)."""
        with zipfile.ZipFile(self.path('moon_names.zip')) as archive:
            table = next(n for n in archive.namelist() if n.endswith('.dbf'))
            rows = read_dbf(archive.read(table))
        return {row['clean_name']: (float(row['center_lon']),
                                    float(row['center_lat']),
                                    float(row['diameter']))
                for row in rows if row['type'].startswith('Crater')}

    def table(self, name):
        """Rows of a text table with | between the columns, header dropped."""
        with open(self.path(name), encoding='ascii') as file:
            rows = [line.split('|') for line in file if '|' in line]
        return [[cell.strip() for cell in row] for row in rows[1:]]


def download(url, magic):
    """Fetch one file, retrying: SkyView turns requests away when busy."""
    for _ in range(5):
        with urllib.request.urlopen(url, timeout=300) as answer:
            data = answer.read()
        if data.startswith(magic):
            return data
        time.sleep(15)
    raise RuntimeError(f'unexpected answer from {url}')


def read_fits(data):
    """The first image of a FITS file as an array of floats."""
    cards = {}
    end = 0
    while not data[end:end + 80].startswith(b'END '):
        card = data[end:end + 80].decode('latin-1')
        if card[8:10] == '= ':
            cards[card[:8].strip()] = card[10:].split('/')[0].strip()
        end += 80
    start = (end // 2880 + 1) * 2880
    shape = [int(cards[f'NAXIS{axis}'])
             for axis in range(int(cards['NAXIS']), 0, -1)]
    kind = {'-32': '>f4', '-64': '>f8'}[cards['BITPIX']]
    count = int(np.prod(shape))
    return np.frombuffer(data, kind, count, start).reshape(shape).astype(float)


def read_dbf(data):
    """The rows of a dBase table as dictionaries of text."""
    count, header, width = struct.unpack('<IHH', data[4:12])
    fields = []
    at = 32
    while data[at] != 13:
        name = data[at:at + 11].split(b'\0')[0].decode('ascii')
        fields.append((name, data[at + 16]))
        at += 32
    rows = io.BytesIO(data[header:header + count * width])
    table = []
    for _ in range(count):
        rows.read(1)
        table.append({name: rows.read(size).decode('utf-8', 'replace').strip()
                      for name, size in fields})
    return table
