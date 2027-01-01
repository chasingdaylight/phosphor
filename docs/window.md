# The window

```sh
phosphor [SHOW.sfa] [--dsuser /path/to/dsuser]
```

![The window, with the names of its parts](images/window.svg)

`Messages` has the files that are playing and the messages of the show. A show keeps running in real time while the window is minimized, covered, or waiting on a menu.

## The dome master

![The dome master and its three clocks](images/clocks.svg)

| Clock | What it tells |
| --- | --- |
| `Sync SMPTE` | The time code that the show follows, or dashes until a show gives one with `synchronize`, and the frames per second to expect from it, which [the theater](#the-theater-and-the-beam) sets |
| `Render SMPTE` | The time code of the show once it asks for one with `synchronize`. Until then, the show clock, which starts with the program and stops in a pause. The label has the frames per second in use. |
| `Sky` | The date and time of the sky in the site time zone, with the offset from Universal Time (`UTC-6`), and the Julian date |

- A show begins with 50 pictures a second, as on a Digistar II, or as many as the theater says. `set update` changes the rate.
- 23.976, 29.97, and 59.94 pictures a second are counted as those rates, drop-frame or not as the theater says.
- The clocks are not in the full screen, the separate windows, or saved pictures of the dome.

## Stepping a paused show

![The step buttons and the jog wheel](images/stepping.svg)

| Step | How |
| --- | --- |
| One picture | A button, Alt+Left or Alt+Right, the View menu, the mouse wheel over the jog wheel, or Alt with the mouse wheel anywhere |
| One second | Shift with a button, or Alt+Down (back) or Alt+Up (forward) |
| Any number | Press on the jog wheel, and move the mouse left or right. Right is forward, and one turn is one second. |

A button or a key that is held repeats. Every pane, the full screen, and the separate windows show the moment at once.

- The steps work only in a pause that lasts until `continue` or the pause button, not in one that ends by itself. Otherwise, the buttons and the wheel are not there, and the keys do nothing.
- A step back undoes everything since that moment: what the show did, typed commands, buttons, dials, and messages. A step forward does it again. Beyond where the show had come, each step lets the show run on for one picture and leaves it paused.
- If you continue the show, type a command, press a button, or turn a dial at an earlier moment, what came after it is discarded for good, as in an undo history.
- The steps go back as far as the last `reset` (also from a show file or `Stop & Reset`), a change of the settings, or the start of the program. The command window says so when you get there.
- The past is played as it was: a show file changed on disk since then, the clock that `date now` read, and the models that were loaded stay what they were.
- A file that waits for a time code keeps waiting through a step forward.
- A long step back in an old part of the show may take a moment. At most 256 MiB of the past are kept, which the `History` view of [the inspector](#inspector) lists.

## The status bar

- It has the pictures shown per second, such as `Window 60 fps`, and whether a show is playing.
- It says when the beam is off or the lens cover is closed.
- If the computer slept, or the program stood still for more than a second, the show runs fast to the present, and the dome shows it on the way. The bar fills from the left, and the `Render` button says `Fast Forward`. A pause stops this too.
- If a frame takes more than a second, or the renderer gives no sign of life for two, the command window says for how long.

## The theater view

It shows the same picture on a theater dome, at first from the desk of the operator.

| To | Do this |
| --- | --- |
| Look around | Drag |
| Zoom | The mouse wheel over the view, or Z and C after a click |
| Sit or stand somewhere | Click a seat or the floor |
| Walk | W A S D after a click; E and Q go up and down |
| Return to the first seat and view | Backspace |
| Give the keys back to the command window | Esc |

## The button box

![The button box, and the buttons for the projector, the show, and the lights](images/button-box.svg)

A level has 15 buttons, which the show labels and programs with `buttons`. The 16th goes to the next level.

| Button | Lit while | A press |
| --- | --- | --- |
| `Lens Cover` | The cover is closed | As `projector lenscover` |
| `Beam` | The beam is on | As `projector beam` |
| `Stop & Reset` | Pressed | As `stop` and `reset` |
| `Render` | There is [a renderer](#the-renderer); the label is its state | Starts a new renderer |
| `Running` or `Paused` | The show is paused | As `pause` and `continue` |
| `House Lights` | They are on | Turns the white lights of the room on or off |
| `Strobe Flash` | It flashes | Lights the whole room with one white flash |
| `Cove Lights` | They are up or going up; the label is how far | Fades them up or down |

- The cove lights fill the dome and the room with a color. A fade takes 10 seconds. A press during a fade stops it, and the next press turns it back.
- The house lights outshine the cove lights.
- The color of the cove lights and how long the flash takes to fade are [settings](#the-theater-and-the-beam).
- `lights` does the same [as a command](shows.md#only-in-phosphor).
- The lights work while the show is paused, and a `reset` leaves them as they are. They never change the dome master.

## The renderer

A separate process draws the dome and the theater view, so the dome keeps moving even if the window is busy. The `Render` button shows its state, and a press starts a new renderer, which continues where the show is.

| Label | State |
| --- | --- |
| `OK` | It draws |
| `Begins` | It is starting |
| `Fast Forward` | The show is catching up; see [the status bar](#the-status-bar) |
| `Stuck` | No picture for two seconds |
| `Down` | It has ended |
| `by CPU` | There is no renderer: the window draws the dome master itself, with `--cpu` or without a suitable GPU, and there is no theater view |

- A renderer that ends by itself is restarted, unless it ran for less than ten seconds. After an error of the GPU, as when its driver was reset, the window starts over with it too.
- If the window crashes, the picture stays in a window of its own. Start Phosphor again to take it over, or close it to end it. The show files that were playing do not continue.
- Only one renderer runs at a time. If another Phosphor window is using it, or it does not answer or is another version, Phosphor asks before ending it. Closing the window ends the renderer too.

## The dials

![The dials, with the menu and the value of each](images/dials.svg)

- To turn a dial, press on it, and move the mouse left or right. The mouse wheel turns the dial under the pointer, or the dial that is held.
- Shift makes a turn ten times finer, and Ctrl ten times coarser.
- A dial moves its value from where it is, even while a show is moving it.
- A value can be typed, copied, and pasted, unless the menu says `none`. Enter or a click elsewhere applies it, Esc cancels, and Tab goes to the next dial.
- In a show, the `dials` commands set the menus, and `dials 1 scale 5` sets how far a turn of the first column goes. `Dials On` does the same as `dials off` and `dials on`.
- A full `reset` puts the notches back to the top.
- A SunDials box on a serial port turns these dials too; see [the dial box](dial-box.md#using-it-with-phosphor).

![The menu of a dial](images/dial-menu.png)

The first entry of a menu selects the object. The others select what to turn: attitude, position, distance, the zenith, their rates, the date and its rate, brightness, trails, size, a model parameter, or animation.

## The command window

![The command window, with the list of what can come next](images/command-window.png)

It runs any command of the show language now, and explains what it cannot run. The list offers keywords, objects, qualifiers after `/`, and shows and folders after `play`.

| Key | With the list | Without it |
| --- | --- | --- |
| Up, Down | Select an item | Go through earlier commands, also from earlier runs (kept in `%LOCALAPPDATA%\phosphor\history.txt`) |
| Enter | Takes the selected item; with nothing selected, runs the line as typed | Runs the line |
| Tab | Takes the selected item, or the first one | |
| Esc | Closes the list | |

A click takes any item of the list.

- `pause` and `continue` hold the show; `exit`, `quit`, or `end` closes the window.
- `stop` ends the show files that are playing, but the picture stays and motions under way continue. `reset` or `fade` clears the dome.

The prompt shows the current folder. These commands are not in the show language:

| Command | What it does |
| --- | --- |
| `cd FOLDER` | Changes the folder where names start. `cd ..` goes up, and `cd` alone returns to the user files, `/dsuser`. |
| `pwd` | Prints the path of the current folder |
| `ls [FOLDER]` | Lists the current folder, or another |
| `edit NAME` | Opens a file in [the editor](#the-editor) |
| `man NAME`, `help NAME` | Prints the section of the language reference on a command, as `man goto` or `help adj`, or on a topic, as `man times`. Alone, it lists all commands and topics. |
| `fade` | Fades the dome out in a second, then resets everything |

Models and animations load in the background. An object keeps its earlier picture until its new one has loaded.

## Inspector

![The inspector, with its menu open](images/inspector.png)

| View | What it lists |
| --- | --- |
| `Playing` | The files that play, as a tree with the newest on top. The files that a file started hang below it. Each has the command it is at (`cmd 9/31` is the ninth of 31), and the main show is followed by `(main)` in bold. |
| `Frames` | What is drawn in each frame (stellar, obstinate, galactic, and precess): each object with how many models it has and its brightness |
| `Stellar`, `Obstinate`, `Galactic`, `Precess` | That frame alone, or `(nothing drawn)` |
| `Objects` | The objects that each file declared for itself, then those that all files share |
| `Status` | The show time, the date, the speed, the renderer with its pictures per second, and counts of what the show has going |
| `History` | What is kept for [stepping a paused show](#stepping-a-paused-show): where it begins and why, how far back the steps reach, how many pictures back the show is now, and each snapshot with its time and size |

Nothing there can be changed, but its text can be selected and copied.

## Copying and scrolling

- Scroll the messages, the inspector, and the command window with the wheel, the scroll bar, or Page Up and Page Down.
- A long line continues on the next row, broken at a blank. Copied, it is one line again.
- Drag to select text there or in the line on what is playing. Shift with the arrow keys, Home, or End selects in the typed line.
- Ctrl+C copies, Ctrl+V pastes, Ctrl+X cuts, and Ctrl+A selects all. The Edit menu and the right mouse button have the same.
- When several lines are pasted, each waits for Enter. Esc drops the rest.

## Full screen

| Key | What it does |
| --- | --- |
| F11 | Fills the screen with the dome master |
| Shift+F11 | Fills the screen with the theater view, where the mouse and keys work as in the window |
| Tab | Switches between the two |
| Esc, or either key again | Goes back |

Both are in the View menu too. A line below the theater view shows the frame rate, the latest show message, and the keys.

## Separate windows

View, Separate window opens the dome master or the theater in a window of its own, for instance on another monitor. There can be one of each. They show the same frame as the main window at the same moment.

- A window opens on a monitor without a Phosphor window, if there is one. While Phosphor runs, it opens again where it was closed.
- It can be resized and maximized. F11 fills its screen, and F11 or Esc goes back. The dome master then has nothing around it, for a projector.
- The separate theater has a visitor of its own. The mouse and keys work as in the theater view, and the view in the main window stays where it is.
- The windows stay open while the main window is minimized, restarts, or crashes. Closing the main window closes them.

## The theater and the beam

![The window of View, Theater](images/theater-dialog.png)

View, Theater opens this window. It stays open beside the main one and shows changes at once. [The settings](settings.md) have the limits of each value.

- The seats are in rows (in three sections, as in Dayton), in rings, or left out.
- The beam width, brightness, and saturation change the dome master too. The lights of the picture, the room, and the seats change only the theater view.
- The taper of the strobe is the seconds in which its flash fades to dark.
- The render rate is the pictures per second of a show until it sets its own.
- The sync rate is the frames per second of the time code that the show follows: `As render`, or 23.976, 24, 25, 29.97, 30, 50, 59.94, 60, or 120.

Changes are saved when it closes, and `phosphor play` uses the saved beam too. For one run, use `--theater DIAMETER TILT RIM`, `--beam PERCENT` (width), `--exposure E` (brightness, 1 for 100 %), and `--seats`.

## The editor

![The editor, with an error underlined and listed](images/editor.png)

`edit NAME` opens a show (`.sfa`), an include (`.inc`), a model (`.vla`), or an animation list (`.afa`) in its own window while the show continues. Without an extension, it opens the first of these that exists. With one, it can start a new file.

- Errors are underlined, and listed under Problems below the text; click a line number there to go to that line. In shows, they are found by the same rules as `phosphor check`. In models and animation lists, they are the lines that Phosphor skips: a setting that it does not know, a point that it cannot read, and a last point without its pair.
- Ctrl+S saves. Closing with unsaved changes asks first.

## Help

![The help window](images/help.png)

| Help menu | What it opens |
| --- | --- |
| Documentation | These pages, which are part of the program and need no network. `Back` returns from a link, and a link to the web opens the browser. The text can be selected and copied. |
| Language reference | The same window on the [reference of the show language](../src/data/reference.md): every command, its options, and how it may be shortened |
| Constellations | [A page with the built-in figures](https://github.com/chasingdaylight/phosphor/releases/latest#constellations) in the browser. It comes with the program and works offline. |
| Statistics | How much data there is, and where to change it |
| About Phosphor | The version. `Sources...` lists where the built-in data is from and its terms. `Licenses...` shows the license of Phosphor and the [third-party licenses](../src/data/licenses.md). |

![The statistics](images/statistics.png)

The notes of the statistics compare the stars with Hipparcos (ESA), the planets and moons with Horizons (JPL), and the standard objects with those of a Digistar II. Star errors are always for the built-in stars, even if another catalog is chosen.

![About Phosphor](images/about.png)

The dialogs, menu, and editor are dark, unless Windows is set to high contrast.

## Options

Besides those in [the settings](settings.md):

- `--dome N` sets the size at which the dome master is drawn (default 2048), whatever size it is shown at.
- `--shot OUT.png --at S --type TEXT` draws the window into a file instead of opening it; `--full dome` or `--full theater` draws only that view.
