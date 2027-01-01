# Contributing

How to build Phosphor, how it is laid out, and the reasons behind the design.

## Build and test

Zig 0.17.1, nothing else. The first build downloads [vulkan-zig](https://github.com/Snektron/vulkan-zig) and the Vulkan registry, which the Vulkan bindings are made from, and [zigwin32](https://github.com/randyos-org/zigwin32) for the functions and constants of Windows. It also downloads the two fonts of the window, Arimo and RHyperCommitMono, as archives from the releases of [fonts](https://github.com/chasingdaylight/fonts/releases); `build.zig.zon` names each archive.

```sh
zig build test
zig build -Doptimize=fast
zig-out/bin/phosphor
```

The tests need no files from a real Digistar. The scripts in `tools/` regenerate the built-in data; they need Python with the packages in `pixi.toml` (`pixi install`).

`docs/constellations.html` is generated too: the build makes it from the data, the sources, the licenses, and the scripts in `tools/figures/`. It is checked in, and the program has it in it, as it has the other pages: `zig build` writes the checked-in page again, and a test fails when it differs from what the build makes. `zig build constellations` writes only the page, and `zig build program` builds only the program, with the page and the pictures as they are.

### The pictures of these pages

On Windows, `zig build` also makes the pictures in `docs/images/` that `src/constants/doc_pictures.zig` names. A picture with labels is an SVG file: the screenshot is a PNG file inside it, and the labels are shapes over it, with the letters as outlines. The program takes them itself (`phosphor doc-pictures`) from a scene of its own, `src/gui/doc_pictures/scene.sfa` and the two files that it plays, in windows that never appear on the screen, and is then built once more with the new pictures for the help window. That takes a few seconds, and it uses only what is built in.

- A picture file is written only if the picture changed by more than the tolerance in that file, so `git status` shows which pictures a change touched. Look at them, and commit them with the change.
- After a build that changed a picture, the next build takes the pictures once more and changes nothing.
- Each picture has a maker in `src/gui/doc_pictures/`, which places crops and labels by the boxes of the layout. A new picture needs a name in `doc_pictures.zig`, a maker in `table.zig`, and a page that shows it; the build and a test check them. The build begins a new picture as a blank file, since the program cannot be built without the pictures that its pages show.
- The pictures that `made_elsewhere` names in `doc_pictures.zig` are not made by the build. The two of [the Blender page](blender.md) are screenshots of Blender, which `tools/blender_pictures.py` takes; its first lines say how to run it. Take them again after a change to the beam, the colors, or the add-on panels.
- `-Dno-doc-pictures` leaves the pictures as they are, and so does a computer without Vulkan 1.3, or a build for another platform. `zig build test` does not make them.
- CI makes them with another graphics driver and only warns when one differs. The run then has the differing pictures as the artifact `doc-pictures`. If your change was meant to alter them, build on Windows and commit the pictures. If not, compare the artifact with the checked-in pictures: a real difference is an error in the change.

## Branches and releases

Send pull requests to `dev`. CI does not run there, so run the tests yourself and say so in the pull request. `main` only takes releases, through a pull request from `dev`. When a merge into `main` brings a version (`build.zig.zon`) that has no tag, `.github/workflows/ci.yml` tags it, publishes it, and begins the next version on `dev`. A release has the program for each platform as one file, the page of the constellations, the documentation as a zip, and the Blender add-on. If the pull request that was merged already built and tested exactly these files, the release publishes those and does not build or test again.

## Layout

One core in Zig reads the files, runs the shows, and draws the dome for the command line, the window, and the Blender add-on. Each file begins with a line or two on what it is for. Tests are in the `_test` folder beside it.

| Folder | What is in it |
| --- | --- |
| `src/show/` | The show language: `parse.zig` reads a command, `apply.zig` runs it, `Stage.zig` holds what is on the dome, `DisplayList.zig` lists what it shows at one moment, `paint.zig` draws that list, and `dome_master.zig` gives its lines as short pieces, and its dots, on the dome master |
| `src/model/`, `src/anim/` | The model and animation files |
| `src/objects/` | The standard objects (`ad:cube`, `ad:celestial`, and so on), named in `catalog.zig` |
| `src/sky/` | Where the stars, planets, and moons are |
| `src/render/`, `src/gpu/` | Drawing on the CPU, and on the GPU with Vulkan. `Lines.zig` draws lines in space over a picture; its shaders are a file of their own, and only a program that draws lines has them. `Overlay.zig` is how a program draws over the canvas before `src/gui/Surface.zig` shows it or `src/gui/shot.zig` reads it back; Phosphor itself gives none |
| `src/gui/`, `src/console/`, `src/theater/` | The window, its command window, and the theater. `widgets.zig` draws boxes with words (buttons, lamps, and value boxes), value boxes being edited, choices, check boxes, and sliders on a canvas, with one inset for the text of a choice, of the rows of its list, and of a value box, `word_wrap.zig` cuts text into lines at blanks, `text_rows.zig` gives the text panes their rows from it, and `scroll_bar.zig` draws the thin bar of a scrolled pane |
| `src/gui/doc_pictures/` | What takes the pictures of these pages |
| `src/site/` | The settings |
| `src/dial_box/` | The dial box on a serial port: `Reader.zig` has the thread, `Session.zig` what to do with the bytes |
| `src/renderer/` | The process that draws: `run.zig` for the window, `Server.zig` for the Blender add-on in `blender/` |
| `src/link/` | The renderer protocol: `message.zig` has the messages, `wire.zig` their bytes |
| `src/cli/` | The subcommands |
| `src/constants/` | Named numbers, by subject |
| `src/data/` | The built-in data, with its sources and licenses |
| `src/figure_pages/` | What the build runs to write `docs/constellations.html` and the figure editor; not part of the program |

## Things to know

- **Match the original.** Phosphor should look and behave like a Digistar II. The file formats and the show language were worked out from the vendor guides and a copy of the user files of one planetarium, some 90,000 files. That copy is not ours to publish, so it is not in this repository. [The page on shows](shows.md) lists what is still a guess.
- **Include nothing of the original.** The standard objects match the names, sizes, layout, and density of the Digistar, but are drawn by our own code or from open data. Differ only to correct an error, or where the original cannot be used.
- **Write down every source.** Data from elsewhere has its source in `src/data/sources.csv` and its terms in `src/data/licenses.md`, and must be free for commercial use. The Hipparcos and Gaia catalogs of ESA are not.
- **Change generated files in their generator.** `src/data/stars.csv`, `boundaries.txt`, `letters.txt`, `*.lines`, and `*.dots`, `src/constants/lunar.zig`, and the logo come from `tools/`; the constellation figures from the editor in [`tools/figures/`](https://github.com/chasingdaylight/phosphor/blob/main/tools/figures/readme.md), whose page says how `docs/constellations.html` is made.
- **Expect damaged files.** A show or model may exist as text and compiled, and either may be broken. Phosphor reads both and repairs one from the other (`src/file_pairs.zig`).
- **What is shown and how it is drawn are apart.** `src/show/DisplayList.zig` walks the stage once and lists each model with its map to dome space and what it takes from the objects it is a member of: brightness, focus, and passes. The painter only draws the entries. Ask the list what is on the dome, and do not walk the stage again.
- **The CPU and GPU must draw the same picture.** A test compares them, so a change to one needs the other. The test is skipped without Vulkan 1.3, unless you build with `-Drequire-gpu`; CI does so, with a Vulkan driver that runs on the CPU, and under the Vulkan validation layer, which reports misuse and what is not freed. The tests open no window, so check a change to the swapchain yourself with `VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation`, from the Vulkan SDK.
- **The window and the renderer are two processes.** The window runs the show and sends every change to the stage (`src/show/change.zig`) through shared memory, which also holds the models. The renderer applies the changes to its own stage, 50 ms later and by its own clock. It draws only the dome and the theater view, also in the separate windows, which it owns so that all show the same frame; the window draws the rest on the CPU and shows it through a Vulkan device of its own (`src/gui/Surface.zig`). It must not use GDI for that: while another process has a picture in the window, Windows shows GDI drawing only when that process goes on, so typing lagged, and a renderer that hung froze the window. To test a second renderer while Phosphor is running, use `phosphor --link NAME`.
- **There is one protocol,** in `src/link/message.zig`: over shared memory for the window, over a pipe for other programs. Blender controls the time and asks for each frame. The message numbers must stay the same.
- **Windows first.** The window and the GPU code run only on Windows for now; the core and the command line stay portable.
