# Development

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

## Design

The formats and the show language were worked out from an archive of one theater's user files and from the vendor's guides.

- One core in Zig: the readers, the show interpreter and the renderer of a calligraphic (vector) display with a dome projection. It runs from the command line to replay old shows from the original files.
- A Blender add-on in Python that uses the same core: importers and exporters for the model formats, a render engine, and a show importer, so that Blender is the place to look at models, move the camera and make new animations.
- The operator's window runs on Windows only for now, and so does drawing on the GPU, with Vulkan 1.3; without a fitting GPU the processor draws, and a test keeps the two pictures the same.

## The readers, tested

On the archive: 35,939 `.vla` (35,845 with records, 94 without), 37,831 `.vl` (37,699 read; 3 hold text; 129 damaged), 344 `.afa` (32,342 frames) and 337 `.af` (334 lists, 3 packed), which agrees with counts made independently with Python readers. Its 9,092 `.sfa` and 28 `.inc` give 542,680 commands; 203 lines are refused (unknown words, bad values). Its 7,762 `.sf` give 454,208. Of the 39,368 files that are there as a text and compiled, 7 shows and 7 models get from the compiled file what their text lacks, 112 differ, and 96 have a damaged compiled file beside a good text; of the 6,562 only compiled, 106 are damaged.

## Where to find what

Every file begins with a line or two that say what it is for, and tests are in the `_test` folder beside what they test. A command line begins in `src/__main__.zig`, which hands it to the file of its subcommand in `src/cli/`; the window begins in `src/gui/run.zig`.

| To change or look up | Look in |
| --- | --- |
| **Show language** | |
| A command: how it is read | `src/show/parse.zig`, and `src/show/parse/` for dates, reports and devices; its result is an action of `src/show/Action.zig` |
| A command: what it does | `src/show/apply.zig` |
| Starting and stopping show files, and what is told to the operator | `src/show/Player.zig`; a file that plays, `src/show/Runner.zig` |
| Tours: the curve | `src/show/Tour.zig`; which body has one, `src/show/tours.zig` |
| Reading models while the window goes on | `src/show/Ahead.zig` |
| Pauses, running fast, time code | `src/show/pace.zig`, `src/show/TimeCode.zig` |
| What the clock on the wall shows | `src/site/Moment.zig` |
| Time zones | `src/site/time_zone.zig`; the database's file, read by `src/site/tz/Zones.zig`, `src/site/tz/when.zig` and `src/site/tz/compile.zig`, renewed by `src/site/tz/Update.zig`, and built in from `src/data/tzdata.zi` |
| Downloads, and saving files whole or not at all | `src/web.zig`, `src/files.zig` |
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
| Dials | `src/show/dials/Dials.zig`; what they can turn, `src/show/dials/variable.zig`; turns from outside the program, `src/show/dials/Input.zig`; how far a turn goes, `src/constants/dials.zig` |
| Projectors for the Sun and the Moon | `src/show/Devices.zig`, `src/show/DiscProjector.zig` |
| **Sky** | |
| The timing of the window's pictures | `src/gui/Frames.zig`; its numbers, `src/constants/frames.zig` |
| Astronomical constants and units | `src/constants/physical.zig` |
| Largest picture, longest show, other limits | `src/constants/limits.zig` |
| Where a body is | `src/sky/Sky.zig`; the names shows use, `src/sky/Name.zig` |
| The planets | `src/sky/planets.zig`; their orbits, `src/constants/planets.zig` and `planet_waves.zig` |
| The Moon | `src/sky/lunar.zig`; the terms of its motion, `src/constants/lunar.zig` |
| The other moons | `src/sky/moons.zig`; their orbits, `src/constants/moons.zig` and `moon_waves.zig` |
| The orbit of Halley's comet | `src/constants/halley.zig` |
| The asteroid and comet slots | `src/sky/Slots.zig`; their usual values, `src/constants/small_bodies.zig` |
| Dates, precession, the ecliptic, places on an ellipse | `src/sky/clock.zig`, `src/sky/precession.zig`, `src/sky/ecliptic.zig`, `src/sky/kepler.zig` |
| The stars and their names | `src/sky/Stars.zig`, with the tables in `src/data/`, the stars' made by `tools/star_table.py`; when two stars count as the same, `src/constants/star_matching.zig` |
| The figures of the constellations | `src/data/figures.txt`, drawn by `src/objects/figures.zig`. To change them, use the editor in `tools/figures/`; its [readme](../tools/figures/readme.md) says how |
| Other star catalogs: their files, downloads and terms | `src/sky/catalogs/`; the columns of the files, `src/constants/star_catalogs.zig` |
| **Picture** | |
| The beam's width, brightness and defocus, the phosphor's color | `src/constants/display.zig` |
| Drawing the beam's spot | `src/render/beam.zig`; its Gaussian, on the GPU too, `src/render/gaussian.zig` |
| Color and saturation | `src/render/tone.zig` |
| The fisheye | `src/render/View.zig` |
| Drawing a model | `src/render/draw.zig`; how its light falls with the distance, `src/render/depth.zig`; collecting its marks, `src/render/Raster.zig` |
| The same on the GPU | `src/gpu/Dome.zig`; the theater, `src/gpu/Scene.zig`; the shaders, `src/gpu/shaders/` |
| Model files (`.vla`, `.vl`) | `src/model/`, with the type in `src/model/Model.zig`; the two together, `src/model/join.zig`; the numbers of the format, `src/constants/compiled_model.zig` and `src/constants/vla.zig` |
| Animation files (`.afa`, `.af`) | `src/anim/`; the two together, `src/anim/join.zig`; the numbers of the format, `src/constants/compiled_model.zig` |
| **Window** | |
| Opening it and its loop | `src/gui/run.zig`; what the panes do, `src/gui/App.zig` |
| Where the panes are, and their colors | `src/gui/layout.zig`, `src/constants/layout.zig`, `src/gui/theme.zig` |
| The dials | `src/gui/DialPane.zig`, `src/gui/knob.zig`; their menus, `src/gui/DialChoice.zig`; typing a value, `src/gui/ValueField.zig` |
| The clock of the sky | `src/gui/show_clock.zig` |
| Text that scrolls and can be selected | `src/gui/TextView.zig`, drawn by `src/gui/MessagePane.zig` and `src/gui/ConsolePane.zig` |
| The menu | `src/gui/menu.zig`; the pages it opens, `src/constants/links.zig` |
| The settings dialog, the planet editor and the theater's window | `src/gui/SettingsDialog.zig`, `src/gui/PlanetEditor.zig`, `src/gui/TheaterDialog.zig`; what they share, `src/gui/Form.zig`; what happens after OK, `src/gui/Preferences.zig` |
| About, the sources of the built-in data, the licenses | `src/gui/AboutDialog.zig`; the window that both lists use, `src/gui/NotesDialog.zig`; the table of sources and its notes, `src/data/sources.csv` and `src/data/sources.md`, joined in `src/gui/sources.zig`; the licenses, `src/data/licenses.md` and `src/gui/licenses.zig` |
| The text editor | `src/gui/Editor.zig`; which part gets which color, `src/show/highlight.zig` |
| The logo and the program's icon | `docs/images/logo/` and `src/gui/phosphor.ico`, all written by `tools/logo.py`; change them there |
| Windows: its functions, types and numbers | `src/gui/win32/constants.zig` |
| Dark title bars, menus and controls | `src/gui/win32/dark.zig` |
| The command window: typing and answers | `src/console/Console.zig` |
| Its completion | `src/console/grammar.zig`, `src/console/complete.zig` |
| Its own commands, such as `cd` and `edit` | `src/console/shell.zig` |
| The audience's room and its seats | `src/theater/`; what can be set, `src/theater/Settings.zig`; their sizes and usual values, `src/constants/theater.zig`; how the picture lights them, `src/constants/theater_light.zig` |
| **Site and Blender** | |
| The settings and their file | `src/site/Settings.zig`; their usual values, `src/constants/site.zig`, and the names of their variables, `src/constants/variables.zig`; what counts for a run, `src/site/Site.zig` |
| The Blender add-on | `blender/phosphor/`; the program's side, `src/cli/serve.zig` |

`src/gpu/vk.zig` is written by `tools/vk_bindings.py`; change it there. `blender/build_model.py` with `dsconvert/vla.py` (Python) was the first trial of the Blender side: it builds a `.blend` from `.vla` files and renders a fisheye view with Cycles. The add-on has taken its place.
