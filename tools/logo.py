"""Generate the logo in docs/images/logo and the program icon in src/gui.

Usage: python tools/logo.py [--chrome CHROME_EXE]

The mark is a "p" drawn in one stroke of the beam: a decayed tail, the round
dome, and the live spot at the end. The icon shows it on the operator's
preview monitor, a beige case around a dome master, and the wordmark uses it
as its first letter.

The SVG files need nothing but Python; with --chrome, which draws them, the
PNG and ICO files are written too (needs pillow). The outputs are regenerated,
never edited by hand.
"""

import argparse
import math
import os
import pathlib
import subprocess
import tempfile

# From src/gui/theme.zig.
PHOSPHOR = '#9cff7a'

# Tail, head, spot, and glow.
DARK = ('#2a6236', PHOSPHOR, '#f4ffee', PHOSPHOR)
SMALL = ('#3f8a45', *DARK[1:])
MONO = ('currentColor', 'currentColor', 'currentColor', None)
# The letters of the wordmark, by the end of its file name.
LETTERS = {'': '#e2d7bb', '-light': '#1f2a23', '-mono': 'currentColor'}
# The size of the "p" on the monitor, and on the one of a single color.
FIT = .78
FIT_MONO = .82

# The beige cabinet of the monitor, the recess around its tube, and the tube,
# top to bottom or center to edge.
CASE = ('#e2d7bb', '#c0b290')
EDGE = '#f6efdc'
RIM = ('#84785c', '#efe6cd')
TUBE = ('#0e1a10', '#020403')
STARS = ((330, 112, 3), (206, 100, 2.5), (398, 196, 4), (416, 292, 2.5),
         (372, 356, 3), (300, 414, 4), (218, 392, 2.5), (104, 252, 3.5),
         (118, 330, 2.5), (256, 82, 2.5), (340, 318, 2), (256, 190, 2.5))

RADIUS = 118
STEM = 222
STEPS = 160
# Those of the About box, 64 at 100 percent, are among them.
ICO_SIZES = (16, 20, 24, 32, 40, 48, 64, 80, 96, 128, 256)
SMALL_BELOW = 40

ROOT = pathlib.Path(__file__).resolve().parent.parent
PICTURES = ROOT / 'docs' / 'images' / 'logo'
PROGRAM_ICON = ROOT / 'src' / 'gui' / 'phosphor.ico'


def blend(a, b, t):
    if a == b:
        return a
    pairs = [(int(a[i:i + 2], 16), int(b[i:i + 2], 16)) for i in (1, 3, 5)]
    return '#' + ''.join(f'{round(x + (y - x) * t):02x}' for x, y in pairs)


def beam_point(s, cx, cy):
    """The point at length s from the foot of the stem."""
    if s <= STEM:
        return cx - RADIUS, cy + STEM - s
    a = math.pi + (s - STEM) / RADIUS
    return cx + RADIUS * math.cos(a), cy + RADIUS * math.sin(a)


def beam(cx, cy, width, spot, end, colors):
    """The "p", its dome centered on cx, cy; end is the angle of the spot."""
    tail, head, core, glow = colors
    total = STEM + RADIUS * math.radians(180 + end)
    x, y = beam_point(total, cx, cy)
    trail = (f'<path d="M{cx - RADIUS} {cy + STEM}V{cy}'
             f'A{RADIUS} {RADIUS} 0 1 1 {x:.2f} {y:.2f}" fill="none" '
             f'stroke="{head if tail == head else "#fff"}" '
             f'stroke-width="{width}" stroke-linecap="round"/>')
    if tail != head:
        # The stroke cuts the pieces to shape, for a smooth edge.
        trail = (f'<mask id="beam" maskUnits="userSpaceOnUse" x="0" y="0" '
                 f'width="512" height="512">{trail}</mask>'
                 + decaying(cx, cy, width + 6, total, tail, head))
    parts = [trail]
    if glow:
        parts.append(f'<circle cx="{x:.2f}" cy="{y:.2f}" r="{spot * 3.2:.1f}"'
                     ' fill="url(#glow)"/>')
    parts.append(f'<circle cx="{x:.2f}" cy="{y:.2f}" r="{spot}" '
                 f'fill="{core}"/>')
    return ''.join(parts)


def decaying(cx, cy, width, total, tail, head):
    """Short opaque pieces, each over the end of the one before it."""
    parts = [f'<circle cx="{cx - RADIUS}" cy="{cy + STEM}" r="{width / 2}" '
             f'fill="{tail}"/>']
    step = total / STEPS
    for i in range(STEPS):
        points = [beam_point(max(0, step * (i + k)), cx, cy)
                  for k in (-0.5, 0, 0.5, 1)]
        line = ' '.join(f'{x:.2f},{y:.2f}' for x, y in points)
        color = blend(tail, head, min(1, 1.25 * i / (STEPS - 1)))
        parts.append(f'<polyline points="{line}" stroke="{color}"/>')
    return (f'<g mask="url(#beam)" fill="none" stroke-width="{width}" '
            'stroke-linejoin="round">'
            + ''.join(parts) + '</g>')


def svg(w, h, body, glow, label='Phosphor'):
    defs = ''
    if glow:
        stops = ((0, .75), (.35, .28), (1, 0))
        defs = '<defs><radialGradient id="glow">' + ''.join(
            f'<stop offset="{o}" stop-color="{glow}" stop-opacity="{a}"/>'
            for o, a in stops) + '</radialGradient></defs>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" '
            f'role="img" aria-label="{label}">'
            '<!-- Written by tools/logo.py. -->'
            f'<title>{label}</title>{defs}{body}</svg>\n')


def gradient(name, top, bottom):
    return (f'<linearGradient id="{name}" x1="0" y1="0" x2="0" y2="1">'
            f'<stop offset="0" stop-color="{top}"/>'
            f'<stop offset="1" stop-color="{bottom}"/></linearGradient>')


def monitor(small=False, round_case=False, bold=False):
    """The "p" on the operator preview monitor: a dome master."""
    width, spot, end = (58, 48, 90) if small else (28, 27, 104)
    screen, scale = (222, .94) if small else (196, FIT)
    if bold:
        width, spot = 36, 34
    colors = SMALL if small else DARK
    body = ('<defs>' + gradient('case', *CASE) + gradient('rim', *RIM)
            + '<radialGradient id="tube"><stop offset="0" '
            f'stop-color="{TUBE[0]}"/><stop offset="1" '
            f'stop-color="{TUBE[1]}"/></radialGradient>'
            '<filter id="bloom" x="-30%" y="-30%" width="160%" height="160%">'
            '<feGaussianBlur stdDeviation="13" result="b"/><feMerge>'
            '<feMergeNode in="b"/><feMergeNode in="SourceGraphic"/>'
            '</feMerge></filter></defs>')
    if round_case:
        body += (f'<circle cx="256" cy="256" r="251" fill="url(#case)" '
                 f'stroke="{EDGE}" stroke-width="6"/>'
                 '<g transform="translate(256 256) scale(1.06) '
                 'translate(-256 -256)">')
    else:
        body += (f'<rect width="512" height="512" rx="{44 if small else 60}" '
                 'fill="url(#case)"/>')
    if not small and not round_case:
        body += (f'<rect x="5" y="5" width="502" height="502" rx="55" '
                 f'fill="none" stroke="{EDGE}" stroke-width="6" '
                 'stroke-opacity=".6"/>')
    if not small:
        body += (f'<circle cx="256" cy="256" r="{screen + 20}" '
                 'fill="url(#rim)"/>')
    body += f'<circle cx="256" cy="256" r="{screen}" fill="url(#tube)"/>'
    if not small:
        body += f'<g fill="{PHOSPHOR}">' + ''.join(
            f'<circle cx="{x}" cy="{y}" r="{size}" opacity="{size / 5}"/>'
            for x, y, size in STARS) + '</g>'
    letter = beam(256, 204, width, spot, end, colors)
    bloom = '' if small else ' filter="url(#bloom)"'
    body += (f'<g{bloom} transform="translate(264 250) scale({scale}) '
             f'translate(-256 -256)">{letter}</g>')
    if not small:
        # The room light on the glass.
        body += ('<path d="M85 208A177 177 0 0 1 168 102" fill="none" '
                 'stroke="#fff" stroke-opacity=".13" stroke-width="9" '
                 'stroke-linecap="round"/>')
    return body + ('</g>' if round_case else '')


def monitor_mono():
    """The monitor in one color, its tube cut out of the case."""
    return ('<path fill="currentColor" fill-rule="evenodd" d="M60 0H452'
            'a60 60 0 0 1 60 60V452a60 60 0 0 1 -60 60H60'
            'a60 60 0 0 1 -60 -60V60a60 60 0 0 1 60 -60Z'
            'M46 256a210 210 0 1 0 420 0a210 210 0 1 0 -420 0Z"/>'
            f'<g transform="translate(264 250) scale({FIT_MONO}) '
            'translate(-256 -256)">'
            + beam(256, 204, 38, 36, 104, MONO) + '</g>')


def wordmark(picture, fit, color, glow):
    """The name, its first letter the monitor with the "p" on the screen.

    That one counts as a capital: it stands on the baseline, as tall as an
    "h", which the size of the monitor is chosen for.
    """
    r, arch, gap = RADIUS, 98, 92
    capital = 304
    base = capital + STEM
    cy, top = base - r, base - 2 * r
    x = 36 + 512 / fit + 78
    y = capital - (250 + (204 - 256) * fit) / fit
    first = (f'<g transform="translate(36 {y:.2f}) scale({1 / fit:.4f})">'
             f'{picture}</g>')
    paths = []
    for letter in 'hosphor':
        if letter == 'h':
            paths.append(f'M{x:.2f} {base}V{cy - STEM}M{x:.2f} {top + arch}'
                         f'a{arch} {arch} 0 0 1 {2 * arch} 0V{base}')
            x += 2 * arch
        elif letter in 'op':
            paths.append(f'M{x:.2f} {cy}a{r} {r} 0 1 1 {2 * r} 0'
                         f'a{r} {r} 0 1 1 {-2 * r} 0')
            if letter == 'p':
                paths.append(f'M{x:.2f} {cy}V{cy + STEM}')
            x += 2 * r
        elif letter == 's':
            rx, ry = 70, r / 2
            dx, dy = rx * math.cos(.45), ry * math.sin(.45)
            mid = x + rx
            paths.append(
                f'M{mid + dx:.2f} {top + ry - dy:.2f}'
                f'A{rx} {ry} 0 0 0 {mid:.2f} {top}'
                f'A{rx} {ry} 0 0 0 {mid:.2f} {cy}'
                f'A{rx} {ry} 0 0 1 {mid:.2f} {base}'
                f'A{rx} {ry} 0 0 1 {mid - dx:.2f} {base - ry + dy:.2f}')
            x += 2 * rx
        else:
            paths.append(f'M{x:.2f} {base}V{top + arch}'
                         f'a{arch} {arch} 0 0 1 {arch} {-arch}h14')
            x += arch + 14
        x += gap - {'o': 22, 's': 6}.get(letter, 0)
    width = round(x - gap + 48)
    body = (first + f'<path d="{"".join(paths)}" fill="none" stroke="{color}" '
            'stroke-width="36" stroke-linecap="round" '
            'stroke-linejoin="round"/>')
    return svg(width, 728, body, glow)


def draw(chrome, path, size):
    """The SVG file as a transparent picture, size pixels square."""
    from PIL import Image
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
        page = os.path.join(folder, 'page.html')
        shot = os.path.join(folder, 'shot.png')
        with open(page, 'w', encoding='utf-8') as file:
            file.write('<body style="margin:0"><img style="display:block" '
                       f'width="{size}" height="{size}" '
                       f'src="{path.as_uri()}">')
        subprocess.run(
            [chrome, '--headless', '--disable-gpu', '--hide-scrollbars',
             '--allow-file-access-from-files',
             '--default-background-color=00000000',
             '--user-data-dir=' + os.path.join(folder, 'profile'),
             f'--window-size={size},{size}', '--screenshot=' + shot,
             pathlib.Path(page).as_uri()],
            check=True, capture_output=True)
        with Image.open(shot) as image:
            return image.convert('RGBA')


def write_rasters(chrome):
    from PIL import Image
    large = draw(chrome, PICTURES / 'icon.svg', 1024)
    small = draw(chrome, PICTURES / 'icon-small.svg', 1024)
    images = [(small if size < SMALL_BELOW else large).resize(
        (size, size), Image.Resampling.LANCZOS) for size in ICO_SIZES]
    images[-1].save(PROGRAM_ICON, sizes=[(size, size) for size in ICO_SIZES],
                    append_images=images[:-1])
    large.resize((512, 512), Image.Resampling.LANCZOS).save(
        PICTURES / 'icon-512.png', optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--chrome', metavar='EXE',
                        help='also write the PNG and ICO files')
    args = parser.parse_args()
    PICTURES.mkdir(parents=True, exist_ok=True)
    files = {
        'icon.svg': svg(512, 512, monitor(), PHOSPHOR),
        'icon-small.svg': svg(512, 512, monitor(small=True), PHOSPHOR),
        'mark-round.svg': svg(512, 512, monitor(round_case=True), PHOSPHOR),
        'mark-mono.svg': svg(512, 512, monitor_mono(), None),
    }
    for name, color in LETTERS.items():
        if name == '-mono':
            text = wordmark(monitor_mono(), FIT_MONO, color, None)
        else:
            text = wordmark(monitor(bold=True), FIT, color, PHOSPHOR)
        files[f'wordmark{name}.svg'] = text
    for name, text in files.items():
        with open(PICTURES / name, 'w', encoding='utf-8', newline='\n') as out:
            out.write(text)
    if args.chrome:
        write_rasters(args.chrome)


if __name__ == '__main__':
    main()
