"""Pictures of the drawings, green on black, to judge them by eye."""

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from . import sphere

GLOBES = ('earth', 'moon')
SMALL = ('m31', 'm42')


def read(path):
    strokes = []
    with open(path, encoding='ascii') as file:
        for line in file:
            if not line.startswith('#'):
                cells = [float(cell) for cell in line.split()]
                strokes.append((cells[0], np.reshape(cells[1:], (-1, 2))))
    return strokes


def render(path, target):
    strokes = read(path)
    if any(name in path.replace('\\', '/').split('/')[-1] for name in GLOBES):
        views = [globe(strokes, lon) for lon in (0, 90, 180, 270)]
        image = Image.new('L', (1600, 1600))
        for index, view in enumerate(views):
            image.paste(view, (index % 2 * 800, index // 2 * 800))
    elif any(name in path for name in SMALL):
        image = closeup(strokes)
    else:
        image = whole_sky(strokes)
    glow = image.filter(ImageFilter.GaussianBlur(2))
    level = np.clip(np.asarray(image, float) + 0.5 * np.asarray(glow, float),
                    0, 255)
    color = np.stack([level * 0.35, level, level * 0.45], axis=2)
    Image.fromarray(color.astype(np.uint8)).save(target)


def draw(pen, brightness, spots):
    ink = int(255 * brightness)
    if len(spots) == 1:
        x, y = spots[0]
        pen.ellipse([x - 0.8, y - 0.8, x + 0.8, y + 0.8], fill=ink)
    else:
        pen.line([tuple(spot) for spot in spots], fill=ink, width=2)


def globe(strokes, lon):
    """Orthographic, from above the equator at one longitude."""
    image = Image.new('L', (800, 800))
    pen = ImageDraw.Draw(image)
    turn = np.radians(lon)
    axes = np.array([[-np.sin(turn), np.cos(turn), 0], [0, 0, 1],
                     [np.cos(turn), np.sin(turn), 0]])
    for brightness, line in strokes:
        seen = sphere.vectors(line) @ axes.T
        for start, end in zip(seen, seen[1:]):
            if start[2] > 0 and end[2] > 0:
                draw(pen, brightness, [(400 + 385 * p[0], 400 - 385 * p[1])
                                       for p in (start, end)])
    return image


def whole_sky(strokes):
    """Hammer's equal-area map in galactic coordinates, center at middle."""
    image = Image.new('L', (1800, 920))
    pen = ImageDraw.Draw(image)
    for brightness, line in strokes:
        if len(line) > 1:
            unit = sphere.vectors(line)
            steps = np.linspace(0, len(line) - 1, 8 * len(line))
            bent = np.stack([np.interp(steps, np.arange(len(line)), axis)
                             for axis in unit.T], axis=1)
            line = sphere.degrees(
                bent / np.linalg.norm(bent, axis=1)[:, None])
        spot = sphere.to_galactic(line)
        lon = np.radians((spot[:, 0] + 180) % 360 - 180)
        lat = np.radians(spot[:, 1])
        size = np.sqrt(1 + np.cos(lat) * np.cos(lon / 2))
        x = 900 - 890 * np.cos(lat) * np.sin(lon / 2) / size
        y = 460 - 445 * np.sin(lat) / size
        if np.ptp(lon) < np.pi:
            draw(pen, brightness, np.stack([x, y], axis=1))
    return image


def closeup(strokes):
    """North up, east left, to fill the picture."""
    image = Image.new('L', (700, 700))
    pen = ImageDraw.Draw(image)
    everything = np.concatenate([line for _, line in strokes])
    middle = (everything.min(axis=0) + everything.max(axis=0)) / 2
    shrink = np.array([-np.cos(np.radians(middle[1])), -1])
    scale = 640 / (np.ptp(everything, axis=0) * np.abs(shrink)).max()
    for brightness, line in strokes:
        draw(pen, brightness, 350 + (line - middle) * shrink * scale)
    return image
