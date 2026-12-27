# The window

```sh
phosphor [SHOW.sfa] [--dsuser /path/to/dsuser]
```

![The operator window](images/window.png)

## The dome master

The dome master is at the top left, in real time. Below it are the show clock, the date and time of the sky, the files playing, and the show messages. The sky time is in the site time zone, with the offset from Universal Time on that day (`UTC-6`).

A show keeps running in real time while the window is minimized, covered, or waiting on a menu.

## The audience view

At the top middle is the same picture on a theater dome.

- Drag to look around, and use the wheel to zoom.
- Click a seat to sit in it, or the floor to stand there.
- After a click, W A S D walk, and E and Q go up and down. Backspace returns to the first seat and view, and Esc gives the keys back to the command window.

## The button box

At the top right are the 15 buttons of a level, labeled by the show, and a 16th that goes to the next level. The arrows below go to the previous and next level, with the current one between them.

Four green buttons beside the box are for [the renderer](#the-renderer): its state, its frame rate, whether it is in sync, and a restart.

Four blue system buttons are at the right:

| Button | Lit while | Same as |
| --- | --- | --- |
| Beam | The beam is on | `projector beam` |
| Lens cover | The cover is closed | `projector lenscover` |
| Stop and reset | Pressed | `stop` and `reset` |
| Running or paused | The show is paused | `pause` and `continue` |

## The renderer

A separate process draws the dome and the audience view, so motion on the dome continues even if the window is busy or hangs.

- `RENDER` is the state: `OK`, `BEGINS`, `STUCK` (no picture for two seconds), `DOWN` (it has ended), or `BY CPU` (no renderer; the window draws the dome itself, with `--cpu` or without a suitable GPU).
- `FPS` is the frame rate of the renderer. The number beside the clock is for the window.
- `IN SYNC` turns to `LATE` for a moment when a command arrives too late to be drawn in time. The renderer then gets the whole state of the show again; a press sends it at once.
- `RESTART RENDER` starts a new renderer, which continues where the show is.

A renderer that ends by itself is restarted, unless it ran for less than ten seconds. After an error of the GPU, as when its driver was reset, the window starts over with it too, and says so in the command window. If the window crashes, the picture stays in a window of its own. Start Phosphor again to take it over, or close it to end it. The show files that were playing do not continue.

Only one renderer runs at a time. If another Phosphor window is using it, or it does not answer or is another version, Phosphor asks before ending it. Closing the window ends the renderer too.

## The dials

Below the button box are two columns of four dials. Drag around a dial or use the wheel over it. Shift makes a turn ten times finer, Ctrl ten times coarser. A dial moves its value from where it is, even while a show is moving it.

The menu beside a dial selects the object (first entry) and what to turn: attitude, position, distance, the zenith, their rates, the date and its rate, brightness, trails, size, a model parameter, or animation. The value below the menu can be typed, copied, and pasted. Enter or a click elsewhere applies it, Esc cancels, and Tab goes to the next dial.

In a show, the `dials` commands set the menus, and `dials 1 scale 5` sets how far a turn of the first column goes. `DIALS ON` turns all dials off and on, like `dials off` and `dials on`. A full `reset` puts the notches back to the top.

## The command window

At the bottom right is the command window. It runs any command of the show language now, and explains what it cannot run.

A list below the cursor offers what can come next: keywords, objects, qualifiers after `/`, and shows and folders after `play`.

- Up and Down select an item, and Enter takes it. With nothing selected, Enter runs the line as typed.
- Tab takes the selected item, or the first one. A click takes any item. Esc closes the list.
- With no list, Up and Down go through earlier commands, also from earlier runs (kept in `%LOCALAPPDATA%\phosphor\history.txt`).

`pause` and `continue` hold the show; `exit`, `quit`, or `end` closes the window. `stop` ends the show files that are playing, but the picture stays and motions under way continue. `reset` or `fade` clears the dome.

The prompt shows the current folder. These commands are not in the show language:

- `cd FOLDER` changes the folder where names start, `cd ..` goes up, and `cd` alone returns to the user files, `/dsuser`.
- `pwd` prints the path of the current folder.
- `ls` lists the current folder, and `ls FOLDER` another.
- `edit NAME` opens a file in the editor.
- `fade` fades the dome out in a second, then resets everything.

Models and animations load in the background from the start of a show. An object keeps its earlier picture until its new one has loaded. `phosphor play` and `--shot` wait for everything instead.

## Copying and scrolling

- Scroll the messages and the command window with the wheel, the scroll bar, or Page Up and Page Down.
- Drag to select text there or in the line on what is playing. Shift with the arrow keys, Home, or End selects in the typed line.
- Ctrl+C copies, Ctrl+V pastes, Ctrl+X cuts, and Ctrl+A selects all. The Edit menu and the right mouse button have the same.
- When several lines are pasted, each waits for Enter. Esc drops the rest.

## Full screen

F11 fills the screen with the dome master, and Shift+F11 with the audience view, where the mouse and keys work as in the window. Both are in the View menu too. Tab switches between them, and Esc or either key goes back. A line below the audience view shows the frame rate, the latest show message, and the keys.

## The theater and the beam

View, Theater opens a window that stays open beside the main one and shows changes at once. It has:

- the diameter, tilt, rim height, and field of the dome;
- the seats: rows, rings, or none;
- the width and brightness of the beam, which change the dome master too;
- the light of the picture, which only changes the audience view.

Changes are saved when it closes, and `phosphor play` uses the saved beam too. For one run, use `--theater DIAMETER TILT RIM`, `--beam PERCENT` (width), `--exposure E` (brightness, 1 for 100 %), and `--seats`.

## The editor

`edit NAME` opens a show (`.sfa`), an include (`.inc`), a model (`.vla`), or an animation list (`.afa`) in its own window while the show continues. Without an extension, it opens the first of these that exists. With one, it can start a new file.

- Each part of a line has its own color.
- In shows, errors are underlined and listed below the text, by the same rules as `phosphor check`.
- Ctrl+S saves. Closing with unsaved changes asks first.

## Help

- Documentation opens these pages in the browser.
- Constellations opens [a page with the built-in figures](constellations.html) in the browser. It is in the `docs` folder that comes with the program, and works offline.
- Statistics shows how much data there is (stars, names, constellations, planets, standard objects, time zones) and where to change it. Its notes compare the stars with Hipparcos (ESA), the planets and moons with Horizons (JPL), and the standard objects with those of a Digistar II, with the ten largest errors of each. Star errors are always for the built-in stars, even if another catalog is chosen.
- About shows the version. Sources lists where the built-in data is from and its terms, with links to the source, the license, and the notes. Licenses shows the license of Phosphor and the [third-party licenses](../src/data/licenses.md).

The dialogs, menu, and editor are dark, unless Windows is set to high contrast.

## Options

Besides those in [the settings](settings.md):

- `--dome N` sets the size at which the dome master is drawn (default 2048), whatever size it is shown at.
- `--shot OUT.png --at S --type TEXT` draws the window into a file instead of opening it; `--full dome` or `--full audience` draws only that view.
