# Figure editor

A page to look at the figures of the constellations and to change them. It shows Phosphor's figures beside those of the IAU and of Stellarium. It is one HTML file that opens in a browser; it needs no server.

## Build the page

You need Python 3.10 or later with NumPy. [Pixi](https://pixi.sh/) sets up both from the `pixi.toml` of this repository. From the root of the repository:

```sh
pixi run python tools/figure_editor.py CACHE_FOLDER figure-editor.html
```

Without Pixi, run `pip install numpy` and leave out `pixi run`.

`CACHE_FOLDER` is any folder outside the repository; it is made if it is not there. The first build fetches the other figures and some star numbers from GitHub and Wikidata into it. Later builds need no network.

Then open `figure-editor.html` in a browser. Git ignores that file.

## Edit

- Draw a line: drag from one star to another.
- Put a line in or out: click it, or its box at the left. Shift-click takes the longer of two lines that overlap.
- Zoom with the wheel, and drag the empty sky to move.
- Hide the lines that are out: press H, or use the box below the drawing.
- Begin with the lines of another set: "Begin with this" below its drawing.
- See all figures large: "Gallery". They can be saved there as one picture.

The browser keeps the changes, but only that browser. "Save to a file" downloads `figures.json`, with the figures that were changed; "Open a file" reads it again.

## Export a gallery

"Export a gallery page" downloads `constellations.html`, a page of its own with the figures as they are now, to look at and to share. It has no editor and none of the other sets, and it needs no server and no network.

- The gallery shows all figures. Click one to see it in the sky around it.
- There, drag to look around, zoom with the wheel or two fingers, and click another constellation to go to it. The arrow keys go to the previous and the next, Esc goes back.
- One slider says to which magnitude stars are shown, the other to which they have labels. Boxes hide the names, the letters, the figures, the neighbors, the names of the constellations and the borders.
- At its foot are the sources and the licenses of what is in it, from `sources.csv`, `sources.md` and `licenses.md` in `src/data/`. Leave them in when you share the page.

## Names of the stars

The name shown is the first in `src/data/stars.csv`: the one that the International Astronomical Union has approved, or else the first in the remarks of the Bright Star Catalogue. The other names are listed after "also". The meaning after the first name is its own; those of the others, in parentheses, are from `src/data/star_table/other_meanings.csv`. Before a meaning is the language of the name in square brackets, such as [Ar] for Arabic; below the list is what the abbreviations stand for, from `src/data/star_table/languages.csv`. Other spellings have none, nor do names that Allen, the source, does not explain.

## Put the changes into Phosphor

```sh
pixi run python tools/figure_chains.py figures.json src/data/figures.txt
zig build test
zig build
```

The first command writes the changed figures to `src/data/figures.txt` and leaves the others as they are. Build the page again to begin with the new ones.

## Add a set of your own

A set is a text file like `src/data/figures.txt`: in each line the name of a figure, a colon, and the stars that its lines join. Put it into a folder `figure-sets` in the root of the repository, which Git ignores, or name it at the end of the command that builds the page. The set has the name of the file, without `.txt`.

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

The figures of the IAU and of Stellarium are not in this repository; `sets.py` has their addresses. Their credits and terms are at the foot of the page, under "Credits".
