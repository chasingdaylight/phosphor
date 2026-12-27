# The window

```sh
phosphor [SHOW.sfa] [--dsuser /path/to/dsuser]
```

![The operator's window](images/window.png)

## The dome master

The dome master in real time is at the top left. Below it are the clock of the show and, at the right, the date and time of its sky, then the files playing and the messages of the shows. The sky's time is told in the site's time zone, with its difference from Universal Time on that day (`UTC-6`), and follows every change of the date.

A show goes on in real time while the window is minimized, behind others or kept waiting by a menu; when it is seen again it shows where the show is by then.

## The audience's view

At the top middle is the same picture on the dome of a theater. Drag to look around, click a seat to sit in it or the floor to stand there; after a click there W A S D walk, E and Q go up and down, the wheel zooms, Backspace goes back to the first seat and view, and Esc gives the keys back to the command window.

## The button box

At the top right are 15 buttons on each level, with labels of three rows of six characters as the shows program them, and a 16th that goes to the next level. The arrows below them go to the previous and the next level; between them is the present one.

Beside the box, in blue, are four system buttons: the beam, lit while it is on; the lens cover, lit while it is closed; stop and reset, lit while pressed; and running or paused, lit while the show is paused. They do the same as `projector beam`, `projector lenscover`, `stop` with `reset`, and `pause` and `continue`, and their lamps follow those commands.

## The dials

Below the button box are two columns of four dials. Drag around a dial or use the wheel over it to turn it: what it turns is moved over from where it is, also while a show is moving it. Shift makes a turn ten times finer, Ctrl ten times coarser.

The menu beside a dial chooses what it turns: attitude, position, distance, the zenith, each of their rates, the date and how fast it goes by, brightness, trails, size, a model's parameter or animation; its first entry chooses of which object. Below the menu is the present value, which can be typed, copied and pasted: Enter or a click elsewhere applies it, Esc does not, Tab goes on to the next dial.

A show's `dials` commands set the menus, `dials 1 scale 5` how far a turn of the first column goes, and `DIALS ON` turns them all off and on, as `dials off` and `dials on` do. A full `reset` puts the notches back to the top.

## The command window

At the bottom right is the command window. It takes any command of the show language at the present time, and says why if it cannot.

A list below the cursor offers what can come next: keywords, objects, qualifiers after `/`, and after `play` the shows and folders. Nothing in it is chosen until you press Down: Enter runs the line as typed, or takes the item chosen with Up and Down. Tab takes the chosen item, or else the first; a click takes any. Esc closes the list. With no list, Up and Down go through the commands typed before, in this run and earlier ones (kept in `phosphor/history.txt` in the user's local application data).

`pause` and `continue` hold the show; `exit`, `quit` or `end` closes the window.

The folder that names start from is shown before the line that you type, as a whole path. In a narrow window its beginning is left out.

It has commands of its own too:

- `cd FOLDER` changes where names in `play` and the like start, `cd ..` goes up, and `cd` alone goes back to the user files, `/dsuser`, where it begins.
- `pwd` prints the whole path of the folder it is in.
- `ls` lists the folder it is in, and `ls FOLDER` another.
- `edit NAME` opens a file in the editor.
- `fade` fades the dome out in a second, and then resets everything.

`stop` ends the show files that are playing, and no more: the picture stays, and motions under way go on. `reset` or `fade` clears the dome.

Models and animations are read in the background, those of a show from when it starts, so that the window and the show go on meanwhile. What is due before it is read appears as soon as it is; until then the object shows what it did before. `phosphor play` and pictures made with `--shot` wait for everything instead.

## Copying and scrolling

The messages and the command window scroll back: with the wheel, their bar, or Page Up and Page Down. Drag over their text, or over the line on what is playing, to select it; Ctrl+C copies, Ctrl+V pastes, Ctrl+X cuts and Ctrl+A selects all, as do the Edit menu and the right mouse button. Shift with the arrow keys, Home or End selects in the line that is typed. Of several pasted lines each waits for Enter, one after the other; Esc drops the rest.

## Full screen

F11 fills the screen the window is on with the dome master, and Shift+F11 with the audience's view, where the mouse and the keys work as in the window; both are in the View menu too. A line below the audience's view has the pictures per second, the latest message of the shows, and what the keys do. Tab changes between the two, and Esc or either key goes back.

## The theater and the beam

View, Theater opens a window for the theater and the projector's beam: the dome's diameter, tilt, rim height and field, the beam's width and brightness, the picture's light, and the seats (rows, rings or none). It stays open beside the main window, and what you change is seen at once. The beam's width and brightness are how the projector draws, so they change the dome master too; the picture's light only makes the finished picture, and the room that it lights, brighter or darker in the audience's view. What you changed is saved when the window closes, and `phosphor play` uses the saved beam too.

`--theater DIAMETER TILT RIM`, `--beam PERCENT` (width), `--exposure E` (brightness, 1 for 100 %) and `--seats` set them for one run.

## The editor

`edit NAME` opens a show (`.sfa`), an include (`.inc`), a model (`.vla`) or an animation list (`.afa`) in a window of its own, while the show goes on. Without an extension it takes the first of these that there is; with one, it can begin a new file.

- Time codes, commands, qualifiers, names, numbers, strings and comments have their colors.
- In shows, what is wrong is underlined and listed below the text, by the same rules as `phosphor check`.
- Ctrl+S saves. Closing it, or leaving Phosphor, with changes that are not saved asks first.

## Help

Help, Documentation opens these pages in the browser. Help, About tells the version, as does the window's title.

Its Sources button shows where each kind of built-in data is from and under what terms, with the notes below: the name of a source opens its page in the browser, its terms open the licenses at the section on them, and a number at the end of a row leads to its note. Licenses shows the license of Phosphor and the [third-party licenses](../src/data/licenses.md).

The dialogs, the menu and the editor are dark, like the rest, unless Windows shows high contrast.

## Options

Besides the ones in [the settings](settings.md):

- `--dome N` sets the size the dome master is drawn at (default 2048), whatever size it is shown at.
- `--shot OUT.png --at S --type TEXT` draws the window into a file instead of opening it; `--full dome` or `--full audience` draws only that.
