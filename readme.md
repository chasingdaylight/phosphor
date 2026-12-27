# Phosphor

Digistar II vector graphics: file readers, a show interpreter and a beam renderer in Zig, with a Blender add-on on top. The formats and the show language were worked out from an archive of one theater's user files and from the vendor's guides; what a reader needs is stated here and in the source.

![The operator's window: the dome master, the audience's view, the button box and the command window](docs/images/window.png)

It plays the original show files as the planetarium did, in real time or to numbered frames for a modern dome, and shows them on the dome of a theater that you can walk around in:

![The same picture seen from a seat under the dome](docs/images/audience.png)

| A dome master | Another |
| --- | --- |
| ![A swinging ship over its audience, with defocused clouds](docs/images/dome-ship.png) | ![A ride with two arms inside a ring](docs/images/dome-ride.png) |

The pictures are from a show about an amusement park made on a Digistar II; the show itself is not included.

## Quick start

- The window: `phosphor SHOW.sfa --dsuser DIR`, where DIR is a copy of the theater's user files, the Digistar's `/dsuser`; File, Settings keeps it for the next time. Type commands of the show language, `edit NAME` to change a show, F11 for the full screen, `exit` to leave.
- Frames: `phosphor play SHOW.sfa OUTDIR --dsuser DIR --size 4096`.
- One model: `phosphor render OUT.png MODEL.vla`.
- What is wrong with a show: `phosphor check SHOW.sfa`.
- In Blender: see [Blender](#blender).

## Plan (2026-12-24)

- One core in Zig: the readers, the show interpreter and the renderer of a calligraphic (vector) display with a dome projection. It runs from the command line to replay old shows from the original files.
- A Blender add-on in Python that uses the same core: importers and exporters for the model formats, a render engine, and a show importer, so that Blender is the place to look at models, move the camera and make new animations.

## State

- The operator's window runs on Windows only for now, and so does drawing on the GPU, with Vulkan 1.3; without a fitting GPU the processor draws, and a test keeps the two pictures the same.
- `phosphor scan DIR` reads every model, animation and show under a folder and counts the outcomes. On the archive: 35,939 `.vla` (35,845 with records, 94 without), 37,831 `.vl` (37,699 read; 3 hold text; 129 damaged), 344 `.afa` (32,342 frames) and 337 `.af` (334 lists, 3 packed), which agrees with counts made independently with Python readers. Its 9,092 `.sfa` and 28 `.inc` give 542,680 commands; 203 lines are refused (unknown words, bad values). Its 7,762 `.sf` give 454,208. Of the 39,368 files that are there as a text and compiled, 7 shows and 7 models get from the compiled file what their text lacks, 112 differ, and 96 have a damaged compiled file beside a good text; of the 6,562 only compiled, 106 are damaged.
- `phosphor render OUT.png [options] MODEL...` renders a still dome master from the origin.
- `phosphor play SHOW.sfa OUTDIR --dsuser /path/to/dsuser` runs a show and writes dome master frames (`frame-NNNNNN.png`), then lists what it could not do. It draws on the GPU if there is one (`--cpu` for the processor) and writes the files on several cores. `--beam PERCENT` sets the thickness of the lines and `--exposure E` their brightness, as in the window and with the same defaults (60 and 0.75). Without `--to` it runs to the show's end, at most two hours.
- Compiled files (`.sf`, `.vl`, `.af`): shows, models and animations are often there twice, as a text and compiled. Phosphor reads both and compares them, in memory only: it never writes to the user files. The text counts, also where the two differ, since it is damaged far less often and is the author's last word. From the compiled file come the commands of an include file that is missing, a line or number with a damaged byte, the end of a text that was cut off, and the whole if there is no text, or it cannot be read. A text that was edited here, or is more than 10 minutes newer than its compiled file, is left as it is. What was done is told once per file, such as `winter: 3 commands missing or damaged in the text are taken from winter.sf`; nothing is said where the two agree. `play NAME.sf` plays the compiled show alone.
- `phosphor check SHOW.sfa...` lists the lines that are refused, and those that Phosphor takes, but the Digistar's compiler did not: an object that is not declared, one declared twice, a `/until` without a proper time, anything but `goto` in a tour, a missing quote, words after a command's end, a qualifier without a blank after a file name (`play show/clock 2`). The standard library's objects have to be declared too. Each comes with its line, column and reason, such as `'s' is too short; it could be scale or sharp`. It also tells how a show and its `.sf` go together.
- `phosphor serve` draws for another program over standard input and output. The Blender add-on uses it, so Blender's pictures are the program's own.
- The beam: the spot is a Gaussian core with a wide faint penumbra, and a line is the spot swept at constant speed, whose pieces add up without seams. The sharp core's sigma is 0.03 % of the picture's width. Light goes as the brightness asked for to the power 2.2, which is what keeps faint stars faint. Defocus widens both parts and moves energy into the penumbra without changing the total, so a defocused object is softer and dimmer. The phosphor saturates: light = 1 - exp(-energy), in green or white.
- The dome master is an ideal equidistant fisheye; lines are cut into short pieces where it bends them.
- Models are kept right-handed, in light-years, with +z the north celestial pole.
- Interpreted: every command of the show language.
- Objects: `declare` (a `local` one is known only to its file, and goes when the file has ended), `adjust` (`brightness`, `definition picture`, `characters`, `ibid` and `null`, `blink`, `scale`, `parameter`, `frame`, `animate`, `focus`, `sharp`, `draw`, `membership`; `depth` is taken, but has no effect), `make` (likewise), `draw`, `erase`, `reset`, `save`, `initialize`, `body` (`rendering`, `trail`). The standard library's objects (`stars`, `milkyway`, `phased`, ...) exist without a declaration, though the Digistar wanted one.
- Motion: `goto` (`cartesian`, `spherical`, `object`, also with a star, `relative`, `stop`, rates), `attitude` (`inertial`, `celestial`, `terrestrial`, `relative`, `stop`, rates), `face` (also with a `/roll rate`), `backaway`, `tour`, `set zenith`.
- Units: a distance without one is in light years; `km`, `au`, `ly` and `miles` may be shortened, so that `m` is a mile. A year of `date rate` and `date step` has 365.2425 days. Brightness, `animate` and `frame` are whole numbers. An angle that is no rate is kept within half a turn, so that a relative turn by -219 degrees goes 141 the other way.
- Dates: `date` (a number or a conventional date), `date now`, `date today [HH:MM]` in the local time of the computer, `date step`, `date rate`, `diurnal`.
- Time and files: `play`, `include`, `main`, `pause`, `continue`, `stop`, `end`, `synchronize`; `advance` and `set showtime` run the show fast up to a time, as fast as `set update` and `set advance` allow.
- Settings: `set brightness` (also of `trails`), `set directory`, `set blink`, `projector beam` and `projector lenscover`. Phosphor begins with the beam on and the cover open; `reset` moves neither.
- Told: `show message` and all the reports of `show`; with `/dome` they are written on the dome, until `clear /dome`.
- `buttons` in all forms; `body NAME orrery` shows a body's orbit.
- Taken and kept, but without a device to act on: `dials`, `output`, `psun`, `pmoon`, `set target`. `psun` and `pmoon` tell their settings.
- `/digistar/bin/reset`, a show file of the Digistar's own that others play, is built in.
- `galactic` and `precess` objects turn with the sky, but come no nearer when the observer travels. `precess` ones are drawn on the equator and equinox of the show's date, and `attitude terrestrial` stands on the Earth of that date.
- Guesses that the pictures rest on, each marked in the code: `/until` is linear, and each angle of an attitude or of the zenith goes the short way; an attitude is Rz(ra) Ry(-dec) Rx(hdg); obstinate objects stand in dome space untouched by the observer; the star field starts at full brightness, and is not seen until a show draws it; `focus` 0, 1, 2 and 3 are 100, 82, 58 and 0 percent of the most defocus; a `reset` keeps shapes and memberships; a member follows its parent's brightness, `focus`, `draw` and `sharp` until it is given one of its own; `face` turns the shortest way; the button box starts lit; a body of the solar system is a dot until a show gives it another shape; an observer or object that goes to a body moves along with it; a trail is drawn where the observer saw the body pass, at half its brightness unless `set brightness trails` says otherwise.
- More guesses, about time and files: a file's local objects stay until the last change it began is complete; `advance` takes a span of time, not a time of day of the show; a picture is due every 40 ms and passes over at most 1 s of the show, unless `set update` and `set advance` say otherwise; a `pause` with a time ends by itself; time code begins with the first `synchronize` and runs along with the show, so that `/wait` waits only for later codes; `save` keeps an object from one `reset`, and of the observer the place, the attitude and the date.
- And about the picture: the light of a depth-cued model falls with the distance in meters, or its square, from the strength in its file, and is never more than full; where text on the dome stands and how large it is; an orbit is a line at half brightness.

Not yet: time code from a device or a soundtrack, the window and the GPU on other systems than Windows (where `date today` takes local time for Universal Time), live output to a second display, and tours that go around their corners in a curve. `show dm star` has no number to tell. The beam's energies and widths are guesses set by eye, not measured against the real display.

## Where to find what

Every file begins with a line or two that say what it is for, and tests are in the `_test` folder beside what they test. A command line begins in `src/__main__.zig`, which hands it to the file of its subcommand in `src/cli/`; the window begins in `src/gui/run.zig`.

| To change or look up | Look in |
| --- | --- |
| **Show language** | |
| A command: how it is read | `src/show/parse.zig`, and `src/show/parse/` for dates, reports and devices; its result is an action of `src/show/Action.zig` |
| A command: what it does | `src/show/apply.zig` |
| Starting and stopping show files, and what is told to the operator | `src/show/Player.zig`; a file that plays, `src/show/Runner.zig` |
| Pauses, running fast, time code | `src/show/pace.zig`, `src/show/TimeCode.zig` |
| What the clock on the wall shows | `src/site/Moment.zig` |
| Commands and qualifiers, and how they are abbreviated | `src/show/words.zig`, `src/show/lex.zig` |
| Numbers, angles, distances and dates as written | `src/show/value.zig`, `src/show/calendar.zig` |
| The wording of errors, and the checks | `src/show/explain.zig`, `src/show/check.zig` |
| Includes, and a file as a list of timed actions | `src/show/Script.zig` |
| Compiled shows (`.sf`) | `src/show/compiled/`: the records, `Records.zig`; what each does, `read.zig`; putting text and compiled show together, `join.zig` and `mend.zig` |
| Which of a text and its compiled file counts, and what is damage or rounding | `src/twins.zig` |
| Objects, the observer and gradual changes | `src/show/Stage.zig`; one object, `src/show/Body.zig`; its rates, `src/show/motion.zig`; turning it, `src/show/attitude.zig` |
| Where files are looked for (`ad:`, `/dsuser`, `set directory`) | `src/show/Library.zig` |
| Objects that need no declaration | `src/show/reserved.zig`; how a name is found, `src/show/names.zig` |
| The Digistar's own show files | `src/show/system_shows.zig` |
| The standard objects (`ad:cube`, `ad:celestial` and so on) | `src/objects/catalog.zig` names them; the files beside it draw them; their sizes, `src/constants/standard_objects.zig`, `galaxies.zig` and `star_fields.zig` |
| The lens cover | `src/show/Cover.zig`; its shadow, `src/gpu/cover.zig`; its numbers, `src/constants/lens_cover.zig` |
| Drawing the stage on the dome; focus levels and frames | `src/show/paint.zig` |
| Button box, trails, letters, orbits | `src/show/ButtonBox.zig` and `src/show/buttons.zig`, the system buttons `src/show/system_buttons.zig`, `src/show/Trail.zig`, `src/show/glyphs.zig` (the font, `src/constants/font.zig`), `src/show/orbit.zig` |
| `show` reports, text on the dome | `src/show/report.zig`, `src/show/star_report.zig`, `src/show/dome_text.zig` |
| Dials and the projectors for the Sun and the Moon | `src/show/Devices.zig`, `src/show/DiscProjector.zig` |
| **Sky** | |
| Astronomical constants and units | `src/constants/physical.zig` |
| Largest picture, longest show, other limits | `src/constants/limits.zig` |
| Where a body is | `src/sky/Sky.zig`; the names shows use, `src/sky/Name.zig` |
| The planets | `src/sky/planets.zig`; their orbits, `src/constants/planets.zig` |
| The Moon | `src/sky/lunar.zig`; the terms of its motion, `src/constants/lunar.zig` |
| The other moons | `src/sky/moons.zig`; their orbits, `src/constants/moons.zig` |
| The orbit of Halley's comet | `src/constants/halley.zig` |
| The asteroid and comet slots | `src/sky/Slots.zig`; their usual values, `src/constants/small_bodies.zig` |
| Dates, precession, the ecliptic, places on an ellipse | `src/sky/clock.zig`, `src/sky/precession.zig`, `src/sky/ecliptic.zig`, `src/sky/kepler.zig` |
| The stars and their names | `src/sky/Stars.zig`, with the tables in `src/data/`, the stars' made by `tools/star_table.py`; when two stars count as the same, `src/constants/star_matching.zig` |
| The figures of the constellations | `src/data/figures.txt`, drawn by `src/objects/figures.zig`. To change them, use the editor in `tools/figures/`; its [readme](tools/figures/readme.md) says how |
| Other star catalogs: their files, downloads and terms | `src/sky/catalogs/`; the columns of the files, `src/constants/star_catalogs.zig` |
| **Picture** | |
| The beam's width, brightness and defocus, the phosphor's color | `src/constants/display.zig` |
| Drawing the beam's spot | `src/render/beam.zig` |
| Color and saturation | `src/render/tone.zig` |
| The fisheye | `src/render/View.zig` |
| Drawing a model | `src/render/draw.zig`; how its light falls with the distance, `src/render/depth.zig`; collecting its marks, `src/render/Raster.zig` |
| The same on the GPU | `src/gpu/Dome.zig`; the theater, `src/gpu/Scene.zig`; the shaders, `src/gpu/shaders/` |
| Model files (`.vla`, `.vl`) | `src/model/`, with the type in `src/model/Model.zig`; the two together, `src/model/join.zig`; the numbers of the format, `src/constants/compiled_model.zig` and `src/constants/vla.zig` |
| Animation files (`.afa`, `.af`) | `src/anim/`; the two together, `src/anim/join.zig`; the numbers of the format, `src/constants/compiled_model.zig` |
| **Window** | |
| Opening it and its loop | `src/gui/run.zig`; what the panes do, `src/gui/App.zig` |
| Where the panes are, and their colors | `src/gui/layout.zig`, `src/gui/theme.zig` |
| Text that scrolls and can be selected | `src/gui/TextView.zig`, drawn by `src/gui/MessagePane.zig` and `src/gui/ConsolePane.zig` |
| The menu | `src/gui/menu.zig` |
| The settings dialog and the planet editor | `src/gui/SettingsDialog.zig`, `src/gui/PlanetEditor.zig`; what they share, `src/gui/Form.zig`; what happens after OK, `src/gui/Preferences.zig` |
| About, the sources of the built-in data, the licenses | `src/gui/AboutDialog.zig`; the window that both lists use, `src/gui/NotesDialog.zig`; the table of sources and its notes, `src/data/sources.csv` and `src/data/sources.md`, joined in `src/gui/sources.zig`; the licenses, `src/data/licenses.md` and `src/gui/licenses.zig` |
| The text editor | `src/gui/Editor.zig`; which part gets which color, `src/show/highlight.zig` |
| Windows: its functions, types and numbers | `src/gui/win32/constants.zig` |
| Dark title bars, menus and controls | `src/gui/win32/dark.zig` |
| The command window: typing and answers | `src/console/Console.zig` |
| Its completion | `src/console/grammar.zig`, `src/console/complete.zig` |
| Its own commands, such as `cd` and `edit` | `src/console/shell.zig` |
| The audience's room and its seats | `src/theater/`; their sizes, `src/constants/theater.zig`; how the picture lights them, `src/constants/theater_light.zig` |
| **Site and Blender** | |
| The settings and their file | `src/site/Settings.zig`; their usual values, `src/constants/site.zig`, and the names of their variables, `src/constants/variables.zig`; what counts for a run, `src/site/Site.zig` |
| The Blender add-on | `blender/phosphor/`; the program's side, `src/cli/serve.zig` |

`src/gpu/vk.zig` is written by `tools/vk_bindings.py`; change it there. `blender/build_model.py` with `dsconvert/vla.py` (Python) was the first trial of the Blender side: it builds a `.blend` from `.vla` files and renders a fisheye view with Cycles. The add-on has taken its place.

## The window

```sh
phosphor [SHOW.sfa] [--dsuser /path/to/dsuser]
```

- Top left, the dome master in real time; below it, the clock, the files playing and the messages of the shows.
- Top middle, the audience's view: the same picture on the dome of a theater. Drag to look around, click a seat to sit in it or the floor to stand there; after a click there W A S D walk, E and Q go up and down, the wheel zooms, Backspace goes back to the first seat and view, and Esc gives the keys back to the command window.
- Top right, the button box: 15 buttons on each level, with labels of three rows of six characters as the shows program them, and a 16th that goes to the next level. The arrows below them go to the previous and the next level; between them is the present one. Beside it, in blue, four system buttons: the beam, lit while it is on; the lens cover, lit while it is closed; stop and reset, lit while pressed; and running or paused, lit while the show is paused. They do the same as `projector beam`, `projector lenscover`, `stop` with `reset`, and `pause` and `continue`, and their lamps follow those commands. Below the box the theater's settings: the dome's size, tilt, rim height and field, the picture's light, the beam's width and brightness (for the dome master too), and the seats (rows, rings or none). `--theater DIAMETER TILT RIM`, `--beam PERCENT` (width, default 60), `--exposure E` (brightness, 1 for 100 %, default 0.75) and `--seats` set them from the start.
- F11 fills the screen the window is on with the dome master, and Shift+F11 with the audience's view, where the mouse and the keys work as in the window; both are in the View menu too. A line below the audience's view has the pictures per second, the latest message of the shows, and what the keys do. Tab changes between the two, and Esc or either key goes back.
- Bottom right, the command window. It takes any command of the show language at the present time, and says why if it cannot. A list below the cursor offers what can come next: keywords, objects, qualifiers after `/`, and after `play` the shows and folders. Nothing in it is chosen until you press Down: Enter runs the line as typed, or takes the item chosen with Up and Down. Tab takes the chosen item, or else the first; a click takes any. Esc closes the list. With no list, Up and Down go through the commands typed before, in this run and earlier ones (kept in `phosphor/history.txt` in the user's local application data). `pause` and `continue` hold the show; `exit`, `quit` or `end` closes the window.
- The messages and the command window scroll back: with the wheel, their bar, or Page Up and Page Down. Drag over their text, or over the line on what is playing, to select it; Ctrl+C copies, Ctrl+V pastes, Ctrl+X cuts and Ctrl+A selects all, as do the Edit menu and the right mouse button. Shift with the arrow keys, Home or End selects in the line that is typed. Of several pasted lines each waits for Enter, one after the other; Esc drops the rest.
- The command window has commands of its own too. `cd FOLDER` changes where names in `play` and the like start, `cd ..` goes up, and `cd` alone goes back to the user files, `/dsuser`, where it begins. `ls` lists the folder it is in, and `ls FOLDER` another. `edit NAME` opens a file in the editor. `fade` fades the dome out in a second, and then resets everything.
- `stop` ends the show files that are playing, and no more: the picture stays, and motions under way go on. `reset` or `fade` clears the dome.
- The dialogs, the menu and the editor are dark, like the rest, unless Windows shows high contrast.
- Help, About tells the version, as does the window's title. Its Sources button shows where each kind of built-in data is from and under what terms, with the notes below: the name of a source opens its page in the browser, its terms open the licenses at the section on them, and a number at the end of a row leads to its note. Licenses shows the license of Phosphor and the [third-party licenses](src/data/licenses.md).
- `--dome N` sets the size the dome master is drawn at (default 2048), whatever size it is shown at.
- `--shot OUT.png --at S --type TEXT` draws the window into a file instead of opening it; `--full dome` or `--full audience` draws only that.

## The editor

`edit NAME` opens a show (`.sfa`), an include (`.inc`), a model (`.vla`) or an animation list (`.afa`) in a window of its own, while the show goes on. Without an extension it takes the first of these that there is; with one, it can begin a new file.

- Time codes, commands, qualifiers, names, numbers, strings and comments have their colors.
- In shows, what is wrong is underlined and listed below the text, by the same rules as `phosphor check`.
- Ctrl+S saves. Closing it, or leaving Phosphor, with changes that are not saved asks first.

## Settings

File, Settings has the site's settings. They are kept in a file of the kind the Digistar kept its own in, `site_info`: lines of `setenv NAME value`, next to the program. The window writes the file at its first start, with the values of the Boonshoft Museum of Discovery in Dayton, Ohio. Lines that Phosphor does not know stay as they are.

| Variable | Option | Meaning |
| --- | --- | --- |
| `PHOSPHOR_DSUSER` | `--dsuser DIR` | The copy of the user files, which shows call `/dsuser`; `../dsuser` if nothing says otherwise |
| `PHOSPHOR_AD` | `--ad DIR` | The standard object library, which shows call `ad:`. Usually empty: Phosphor has objects of its own for it. With a folder, what is in it comes first, and the built-in objects stand in for the rest; a path that begins with `/dsuser` is in the user files. Built in are dots, disks, grids, star fields, galaxies, constellations and their borders (`ad:bound88`, `ad:boundori`), globes and sky surveys |
| `DS_SITE` | | The site's name, for the window's title, after the program's version; Boonshoft Museum of Discovery in a new file |
| `DS_SITE_LATITUDE`, `DS_SITE_LONGITUDE` | `--site LAT LON` | Where `attitude terrestrial here` is, as `dd:mm:ss` or degrees; south and west are negative; `39:46` and `-84:12` if nothing says otherwise |
| `PHOSPHOR_DEFOCUS_CORE` | | An object as far out of focus as it goes: the width of its beam, in widths of the sharp beam; `12` if nothing says otherwise |
| `PHOSPHOR_DEFOCUS_PENUMBRA` | | The width of the glow around the beam, in widths of the beam; `2.5` if nothing says otherwise |
| `PHOSPHOR_DEFOCUS_SHARE` | | The part of the light in the glow, in percent, as far out of focus as it goes; `75` if nothing says otherwise |
| `PHOSPHOR_SCROLLBACK` | | How many lines the messages and the command window scroll back, from `100` to `1000000`; `10000` if nothing says otherwise |
| `PHOSPHOR_STARS` | | The star catalog: `sao` (built in, the usual one), `hyg`, `gaia`, `hipparcos` or `yale`; see [the stars](#the-stars) |
| `PHOSPHOR_STARS_HYG`, `PHOSPHOR_STARS_GAIA`, `PHOSPHOR_STARS_HIPPARCOS`, `PHOSPHOR_STARS_YALE` | | The file of each catalog |
| `PHOSPHOR_STARS_HYG_MIRRORS`, and so on | | Where that catalog is downloaded, in place of the built-in list: addresses with blanks between them, tried in that order; only in the file |
| any other name | | An alias: `setenv obj /dsuser/shows/objects` makes `obj:` a name for that folder |

The option counts before the environment variable, and that before the file. Aliases and mirrors are read from the file only.

## The planets

The Sun, the planets, Pluto, their moons, Halley's comet, and ten asteroids and comets of your own are built in; nothing has to be set up. Each goes on an ellipse, which for the planets and the moons changes slowly with time; the Moon has its own, longer calculation.

| Body | How far off, in degrees, as seen from what it goes around |
| --- | --- |
| Mercury, Venus, the Earth | under 0.01 from 1950 to 2050 |
| Mars, Uranus | 0.03 |
| Jupiter, Saturn | 0.14 and 0.16 |
| Neptune, Pluto | 0.016 |
| The planets back to 2000 BC | about 0.35 at most |
| The Moon | 0.004, and 12 km in distance, from 1950 to 2050; 0.08 at 2000 BC |
| The planets' larger moons, 1960 to 2040 | mostly under 0.5 |
| Phobos, Miranda, Hyperion, Phoebe | about 2 to 4 at worst |
| Jupiter's small outer moons | 4 to 32 at worst |

Halley's comet is right only around its return of 1986. A show's date is taken as it is, without the minute or so by which clocks and the planets' own time differ.

### The planet editor

File, Planet editor changes the ten bodies of your own, `asteroid1` to `asteroid5` and `comet1` to `comet5`, which shows can go to and draw like any other. `asteroid1` is Eris, `asteroid2` Sedna and `comet2` Hyakutake until you change them. Each has:

- the Julian date its numbers are for;
- inclination, ascending node and longitude of perihelion in degrees, on the ecliptic of J2000;
- semi-major axis in AU, the length of its year in tropical years (365.2422 days), and eccentricity;
- mean longitude at that date, in degrees;
- the body it goes around, usually the Sun;
- its radius in meters, which nothing is drawn by yet, and notes.

They are kept in `planets.csv` next to the program, which is written when you first press OK; `phosphor play` and the Blender add-on use them too.

## The stars

The star field, the 9,096 stars of the Bright Star Catalogue, and the names of some 2,000 of them are built in. Besides drawing `stars`, a show can go to a star or face it, by:

- its name: `goto object sirius`; in a show file saved as UTF-8 also in Chinese, Japanese or Korean (the command window takes plain letters only);
- its number in a catalog (`bs`, `hr`, `hd`, `sao`, `gc`): `goto object bs 4295` or `bs4295`;
- its letter or number in a constellation: `goto object tau cet`, `face object epsilon eridani`, `goto object 61 cyg`.

A star comes before an object of the same name there.

### Other star catalogs

The built-in stars are made from the SAO catalog and other sources that fit the MIT license: [the table](src/data/sources.csv) lists them, with [notes](src/data/sources.md), and so does Help, About, Sources. Their places are good to about an arc second, but most distances are only estimated, which shows when a show flies among the stars. File, Settings offers other catalogs. Choose one, and press Download, or Browse for a file that you have:

| Catalog | Terms | Files that Phosphor reads |
| --- | --- | --- |
| HYG | CC BY-SA 4.0 | `hyg_v44.csv` and the versions since 3 |
| Gaia DR3 | ESA, not for commercial use | A `.csv` of `gaia_source` from the Gaia archive; it lacks the brightest stars |
| Hipparcos | ESA, not for commercial use | `hip_main.dat`, or a table of I/239/hip_main from VizieR with tabs between the values |
| Yale Bright Star, 5th edition, the Digistar II's own | None stated | `bsc5.dat` or `catalog` from VizieR V/50 |

Each may be packed with gzip (`.gz`). Phosphor contains none of them: you get them from their publishers, and their terms bind you. A theater that sells tickets should ask ESA before it uses Gaia or Hipparcos.

A download goes to the `stars` folder in `%LOCALAPPDATA%\phosphor` and tries one server after another until one sends a proper file. If the built-in servers have moved, set others in `site_info`:

```sh
setenv PHOSPHOR_STARS_HYG_MIRRORS 'https://example.org/hyg.csv.gz https://example.com/hyg.csv'
```

Whichever is chosen, the stars stay the same 9,096 with the same names. They take the catalog's places, motions, magnitudes, spectral types and well-measured distances, and keep the built-in values where it has none. A new choice holds from the next start of a show.

## Blender

The add-on plays shows on Blender's timeline, imports models, and renders them with Phosphor's beam. It is tested with Blender 5.3 on Windows.

![A show on the timeline, drawn by the Phosphor engine](docs/images/blender-show.png)

To install it:

1. From the [release](https://github.com/chasingdaylight/phosphor/releases), get the program (`phosphor-vVERSION-x86_64-windows.zip`) and unpack it, and get `phosphor-blender-vVERSION.zip` and leave it zipped.
2. In Blender: Edit, Preferences, Get Extensions; in the menu at the top right, Install from Disk, and choose the zip (or drop it on the window).
3. In Preferences, Add-ons, open Phosphor and set the Phosphor program to the one you unpacked. Set User files to your copy of the Digistar's `/dsuser`, unless the settings beside the program have its whole path.

To play a show:

1. Start Blender and delete the cube, or it is on the dome too.
2. File, Import, Digistar II Show, and choose the `.sfa`. The scene becomes a dome master (2048 x 2048, 30 frames a second, as long as the show) with a camera that looks at the zenith.
3. Press 0 on the number pad for the camera's view, set the viewport's shading to Rendered (Z, 8), and press Space to play.
4. Render, Render Animation writes the frames.

The Phosphor panel in the render properties has the show, the frame it starts at, the beam's brightness and width, and the light's color, and lists what the show asked for that Phosphor could not do.

New Theater, in the same panel, makes a scene of a dome with seats that has the picture on it. Look around and walk there as anywhere in Blender (Shift and the key left of 1), and press Space to play; its shading must stay on Material Preview or Rendered.

![The same show from a seat in the theater scene](docs/images/blender-theater.png)

File, Import, Digistar II Model reads `.vla` and `.vl` as meshes: edges are lines, vertices without an edge are dots, one unit is one light-year. Any mesh, curve or text can be drawn that way with the Phosphor engine, together with a show or without one; "Set Up as Dome" in the render properties prepares a scene for it. Out of the camera's view, the Rendered viewport is a fisheye too, looking where you look. A model with a parameter gets the shape key `u`, which moves its points but does not change their brightness.

There is no sound, and the add-on does not export models or read animations (`.af`, `.afa`) by themselves yet.

## Install

The [releases](https://github.com/chasingdaylight/phosphor/releases) have the program for Windows (x86_64), the only system supported for now, as a single file; put it anywhere, in a folder of its own if you can, since the settings are written next to it. The program is not signed, so Windows may warn about it.

## Build

Zig 0.17.1, nothing else.

```sh
zig build test
zig build -Doptimize=fast
zig-out/bin/phosphor scan /path/to/dsuser
zig-out/bin/phosphor play /path/to/dsuser/SHOW.sfa out --dsuser /path/to/dsuser
```

## Branches and releases

Work goes to `dev`; `main` only takes releases, through a pull request from `dev`. When a merge into `main` brings a version (`build.zig.zon`) that has no tag, `.github/workflows/ci.yml` tags it, publishes the release with the program for each platform, and begins the next version on `dev`.

## Output and previews (2026-12-24)

- The lens cover (`projector lenscover open` and `close`) takes 5 seconds to turn open or shut, also while the show is paused or runs fast. The window shows it as gray glass over the dome master and as a shadow in the audience's view; in the full screen and in written frames the dome master itself goes dark.
- No projector lens correction: the output assumes an ideal 180-degree fisheye, and a theater's own system slices and warps it.
- Output follows today's fulldome convention, the dome master (IMERSA's fulldome file specifications, read 2026-12-24): a square frame holding a circular equidistant azimuthal fisheye of the hemisphere, zenith at the center, the front of the dome at the bottom of the frame, rear at the top; numbered lossless frames (PNG); 4096 x 4096 usual, 8192 x 8192 for 8K theaters; 30 frames a second recommended, 60 also common; audio separate.
- Two previews are wanted in Blender: the fisheye frame itself, and an audience view of that picture on a perfect dome (projected or LED) that the viewport camera can move around in, live.
