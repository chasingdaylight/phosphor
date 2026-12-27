<!-- markdownlint-disable-next-line MD033 -->
<h1><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/logo/wordmark.svg"><img src="docs/images/logo/wordmark-light.svg" alt="Phosphor" height="110"></picture></h1>

Phosphor plays the original show files of an Evans & Sutherland Digistar II planetarium projector and draws them as its vector display did, in real time or as numbered frames for a modern dome.

![The operator's window: the dome master, the audience's view, the button box, the dials and the command window](docs/images/window.png)

## Features

- Plays shows (`.sfa`, `.sf`), models (`.vla`, `.vl`) and animations (`.afa`, `.af`), from their text, their compiled files, or both where one is damaged.
- Draws the beam as a real spot, with its glow, its focus and a phosphor that saturates, on the GPU or without one.
- Shows the dome master and, beside it, the dome of a theater that you can walk around in.
- Has the operator's controls: the button box, the dials and a command window that completes what you type.
- Knows the sky: the planets and their moons, 9,096 stars, the constellations, and star catalogs that you can add.
- Edits show files, and tells what is wrong with them.
- Writes numbered PNG frames for fulldome systems, up to 8K and beyond.
- Works in Blender, with an add-on that plays shows on the timeline and renders models.

![The same picture seen from a seat under the dome](docs/images/audience.png)

| A dome master | Another |
| --- | --- |
| ![A swinging ship over its audience, with defocused clouds](docs/images/dome-ship.png) | ![A ride with two arms inside a ring](docs/images/dome-ride.png) |

The pictures are from a show about an amusement park made on a Digistar II; the show itself is not included.

## Requirements

- Windows on x86_64.
- A GPU with Vulkan 1.3 is best; without one the processor draws.
- To play a theater's shows, a copy of its user files, the Digistar's `/dsuser`. Phosphor only reads them, unless you save a file in its editor.
- For the add-on, Blender; it is tested with 5.3.

## Quick start

1. Get `phosphor-vVERSION-x86_64-windows.zip` from the [releases](https://github.com/chasingdaylight/phosphor/releases) and unpack it, in a folder of its own if you can: the settings are written next to the program. It is not signed, so Windows may warn about it.
2. Start `phosphor`. In File, Settings, choose the folder with your copy of the user files.
3. In the command window at the bottom right, type `play` and a blank, pick a show from the list with a click or with Down and Enter, and press Enter to start it. `stop` ends the show, `reset` clears the dome, and F11 fills the screen.

Without user files there is still a sky to look at: type `draw stellar stars`.

From a command line:

```sh
phosphor SHOW.sfa --dsuser DIR
phosphor play SHOW.sfa OUTDIR --dsuser DIR --size 4096
phosphor check SHOW.sfa
```

The first opens the window with a show, the second writes its frames, and the third lists what is wrong with it.

## Documentation

[The documentation](docs/readme.md) has the details: [the window](docs/window.md), [the settings](docs/settings.md), [the planets and the stars](docs/sky.md), [the command line](docs/command-line.md), [Blender](docs/blender.md), [how shows are carried out](docs/shows.md), and [building and changing Phosphor](docs/development.md). Help, Documentation in the window opens it too.

## License

[MIT](LICENSE). The sources of the built-in data and their terms are in [a table](src/data/sources.csv), with [notes](src/data/sources.md) and [licenses](src/data/licenses.md).
