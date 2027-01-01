<!-- markdownlint-disable-next-line MD033 -->
<h1><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/logo/wordmark.svg"><img src="docs/images/logo/wordmark-light.svg" alt="Phosphor" height="110"></picture></h1>

Phosphor plays the original show files of an Evans & Sutherland Digistar II planetarium projector and draws them like its vector display, in real time or as frames for a modern dome.

**Phosphor is an independent emulation of the Digistar II and contains none of its software. Digistar is a trademark of Evans & Sutherland, a Cosm company. Neither company made, sponsors, or endorses Phosphor, or has any part in it.**

![The operator window: the dome master, the theater view, the button box, the dials, and the command window](docs/images/window.svg)

## Features

- Plays shows (`.sfa`, `.sf`), models (`.vla`, `.vl`), and animations (`.afa`, `.af`), and repairs damaged files from their text or compiled copy.
- Models the beam: glow, focus, and a phosphor that saturates, on the GPU or CPU.
- Shows the dome master beside a theater that you can walk around in.
- Has the operator controls: the button box, the dials, and a command window with completion.
- Includes the planets, their moons, 9,096 stars, and the constellations, and reads other star catalogs.
- Edits show files and points out errors.
- Writes numbered PNG frames for fulldome systems, up to 8K and beyond.
- Has a Blender add-on that plays shows on the timeline and renders models.

![The dome seen from a seat at house right, with the projector in the pit along the bottom edge](docs/images/theater.png)

![The dome seen from the desk of the operator](docs/images/operator.png)

| The winter sky | The solar system |
| --- | --- |
| ![A dome master of the winter sky: stars, the Milky Way, constellation figures, and the ecliptic](docs/images/dome-winter-sky.png) | ![A dome master of the planets from above, with their trails](docs/images/dome-solar-system.png) |

The program makes these pictures itself from what is built in.

## Requirements

- Windows on x86_64.
- Preferably a GPU with Vulkan 1.3; without one, the CPU draws.
- For the shows of a theater, a copy of its user files (`/dsuser` on the Digistar). Phosphor only reads them, unless you save a file in its editor.
- For the add-on, Blender (tested with 5.3).

## Quick start

1. Get `phosphor-vVERSION-x86_64-windows.exe` from the [releases](https://github.com/chasingdaylight/phosphor/releases) and put it into a folder of its own, since the settings are saved next to the program. It is one file, with its help pages in it. It is not signed, so Windows may warn about it.
2. Start it, and choose the folder of your user files in File, Settings.
3. In the command window, type `play` and a space, pick a show from the list, and press Enter. `stop` ends the show, `reset` clears the dome, and F11 fills the screen.

Without user files, try `draw stellar stars`.

From a command line:

```sh
phosphor SHOW.sfa --dsuser DIR
phosphor play SHOW.sfa OUTDIR --dsuser DIR --size 4096
phosphor check SHOW.sfa
```

These open the window with a show, write its frames, and list its errors.

## Documentation

See [the documentation](docs/readme.md), or Help, Documentation in the window. To build or change Phosphor, see [contributing](docs/development.md).

## License

[MIT](LICENSE). The sources of the built-in data and their terms are in [a table](src/data/sources.csv), with [notes](src/data/sources.md) and [licenses](src/data/licenses.md).
