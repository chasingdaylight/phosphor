# Figure editor

A page to view and change the constellation figures. It shows the Phosphor figures beside those of the IAU and Stellarium. It is one HTML file and needs no server.

## Build the page

You need Python 3.10 or later with NumPy. [Pixi](https://pixi.sh/) sets up both from `pixi.toml`. From the root of the repository:

```sh
pixi run python tools/figure_editor.py CACHE_FOLDER figure-editor.html
```

Without Pixi, run `pip install numpy` and leave out `pixi run`.

`CACHE_FOLDER` is any folder outside the repository. The first build downloads the other figures and some star numbers from GitHub and Wikidata into it. Later builds need no network.

Then open `figure-editor.html`, which Git ignores, in a browser.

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

`docs/constellations.html` is such a page. Don't edit it; when the figures change, export it again with only the built-in set loaded.

- Click a figure to see it in the sky. There, drag to look around, zoom with the wheel or two fingers, and click another constellation to go to it. The arrow keys go to the previous and the next, Esc goes back.
- The sliders set the faintest magnitude shown and labeled. Boxes hide the names, letters, figures, neighbors, constellation names, and borders.
- The sources and licenses are at the foot. Leave them in when you share the page.

## Star names

The name shown is the first in `src/data/stars.csv`: the one approved by the International Astronomical Union, or else the first in the remarks of the Bright Star Catalogue. The others follow after "also".

The meaning after the first name is from the same table; those of the other names, in parentheses, are from `src/data/star_table/other_meanings.csv`. Its language is before it in square brackets, such as [Ar] for Arabic, with a key below the list from `src/data/star_table/languages.csv`. Other spellings have no meaning, nor do names that Allen, the source, does not explain.

## Add the changes to Phosphor

```sh
pixi run python tools/figure_chains.py figures.json src/data/figures.txt
zig build test
zig build
```

The first command writes only the changed figures. Build the page again to start from the new ones.

## Add your own set

A set is a text file like `src/data/figures.txt`: each line has the name of a figure, a colon, and the stars that its lines join. Put it into the folder `figure-sets` in the root of the repository, which Git ignores, or add it to the end of the build command. The set is named after the file.

## Files

| File | What it does |
| --- | --- |
| `../figure_editor.py` | Builds the page |
| `../figure_chains.py` | Writes `figures.txt` from a saved file |
| `sets.py` | Reads the star table and the sets |
| `regions.py` | The regions of the constellations, and which stars are labeled |
| `credits.py` | The sources and licenses for the exported page |
| `sky.js`, `labels.js`, `shared.css` | What the editor and the exported page share |
| `page.html`, `page.css` | The editor, without its data |
| `view.js`, `drawing.js`, `lines.js`, `editor.js`, `gallery.js`, `export.js`, `page.js` | Its script, joined in this order |
| `viewer/` | The exported page: `sphere.js` draws the sky, `viewer.js` is the rest |

The figures of the IAU and of Stellarium are not in this repository; `sets.py` has their addresses. Their credits and terms are at the foot of the page.
