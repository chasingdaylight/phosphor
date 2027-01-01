# Figure editor

A page to view and change the constellation figures. It shows the Phosphor figures beside those of the IAU and Stellarium. It is one HTML file and needs no server.

## Build the page

You need only Zig. From the root of the repository:

```sh
zig build figure-editor
```

The first build downloads the other figures and some star numbers from GitHub and Wikidata into the folder `.zig-cache/figure-editor`. Later builds need no network.

Then open `figure-editor.html`, which Git ignores, in a browser.

| Option | What it sets |
| --- | --- |
| `-Dfigure-editor=FILE` | Where the page is written |
| `-Dfigure-cache=FOLDER` | Where the downloads are kept |
| `-Dfigure-set=FILE` | One more set to show; see [Add your own set](#add-your-own-set) |

A path that does not begin at a drive or the root is from the root of the repository.

## Edit

- Draw a line: drag from one star to another.
- Add or remove a line: click it, or its box at the left. Shift-click takes the longer of two overlapping lines.
- Zoom with the wheel, and drag the empty sky to move.
- Hide the removed lines: press H, or use the box below the drawing.
- Start with the lines of another set: "Begin with this" below its drawing.
- See all figures large, or save them as one picture: "Gallery".

Changes are kept only in that browser. "Save to a file" downloads the changed figures as `figures.json`; "Open a file" reads it again.

## Export a gallery

"Export a gallery page" downloads `constellations.html`, a page to share with the current figures. It has no editor and no other sets, and works offline.

- Click a figure to see it in the sky. There, drag to look around, zoom with the wheel or two fingers, and click another constellation to go to it. The arrow keys go to the previous and the next, Esc goes back.
- The sliders set the faintest magnitude shown and labeled. Boxes hide the names, letters, figures, neighbors, constellation names, and borders.
- The sources and licenses are at the foot. Leave them in when you share the page.

## The page that comes with Phosphor

`docs/constellations.html` is the same gallery with the built-in figures, the ones in `src/data/figures.txt`. Don't edit it, and don't export it from the editor.

`zig build` makes the page, without a browser or the network, and installs it beside the program. The copy in `docs/` is checked in, because the documentation links to it. `zig build test` fails when that copy is not what the build makes now. So, after a change to the data, the sources and licenses, or the templates and scripts in this folder, write it again:

```sh
zig build constellations
```

## Star names

The name shown is the first in `src/data/stars.csv`: the one approved by the International Astronomical Union, or else the first in the remarks of the Bright Star Catalogue. The others follow after "also".

The meaning after the first name is from the same table; those of the other names, in parentheses, are from `src/data/star_table/other_meanings.csv`. Its language is before it in square brackets, such as [Ar] for Arabic, with a key below the list from `src/data/star_table/languages.csv`. Other spellings have no meaning, nor do names that Allen, the source, does not explain.

## Add the changes to Phosphor

```sh
pixi run python tools/figure_chains.py figures.json src/data/figures.txt
zig build constellations
zig build test
zig build
```

The first command needs Python, which [Pixi](https://pixi.sh/) sets up from `pixi.toml`. It writes only the changed figures. Build the editor page again to start from the new ones.

## Add your own set

A set is a text file like `src/data/figures.txt`: each line has the name of a figure, a colon, and the stars that its lines join. Put it into the folder `figure-sets` in the root of the repository, which Git ignores, or name it with `-Dfigure-set=FILE`. The set is named after the file.

## Files

| File | What it does |
| --- | --- |
| `../../src/figure_pages.zig` | The program that writes both pages; the build runs it |
| `../../src/figure_pages/editor.zig`, `gallery.zig` | Put the editor and `docs/constellations.html` together |
| `../../src/figure_pages/StarTable.zig`, `sets.zig`, `outside.zig` | Read the star table and the sets; `Cache.zig` keeps the downloads |
| `../../src/figure_pages/regions.zig` | The regions of the constellations, and which stars are labeled |
| `../../src/figure_pages/content.zig`, `names.zig` | What the pages show: the figures, the stars, and their names |
| `../../src/figure_pages/credits.zig` | The sources and licenses for the exported page |
| `../../src/figure_pages/viewer.zig` | Puts the exported page together, for the editor and for the build |
| `../figure_chains.py`, `sets.py` | Write `figures.txt` from a saved file |
| `sky.js`, `labels.js`, `shared.css` | What the editor and the exported page share |
| `page.html`, `page.css` | The editor, without its data |
| `view.js`, `drawing.js`, `lines.js`, `editor.js`, `gallery.js`, `export.js`, `page.js` | Its script, joined in this order |
| `viewer/` | The exported page: `viewer.html` and `viewer.css`, `sphere.js` draws the sky, `viewer.js` is the rest |

The figures of the IAU and of Stellarium are not in this repository; `src/constants/figure_pages.zig` has their addresses. Their credits and terms are at the foot of the page.
