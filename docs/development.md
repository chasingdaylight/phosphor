# Contributing

How to build Phosphor, how it is laid out, and the reasons behind the design.

## Build and test

Zig 0.17.1, nothing else. The first build downloads [vulkan-zig](https://github.com/Snektron/vulkan-zig) and the Vulkan registry, which the Vulkan bindings are made from, and [zigwin32](https://github.com/randyos-org/zigwin32) for the functions and constants of Windows.

```sh
zig build test
zig build -Doptimize=fast
zig-out/bin/phosphor
```

The tests need no files from a real Digistar. The scripts in `tools/` regenerate the built-in data; they need Python with the packages in `pixi.toml` (`pixi install`).

## Branches and releases

Send pull requests to `dev`. CI does not run there, so run the tests yourself and say so in the pull request. `main` only takes releases, through a pull request from `dev`. When a merge into `main` brings a version (`build.zig.zon`) that has no tag, `.github/workflows/ci.yml` tags it, publishes the program for each platform, and begins the next version on `dev`.

## Layout

One core in Zig reads the files, runs the shows, and draws the dome for the command line, the window, and the Blender add-on. Each file begins with a line or two on what it is for. Tests are in the `_test` folder beside it.

| Folder | What is in it |
| --- | --- |
| `src/show/` | The show language: `parse.zig` reads a command, `apply.zig` runs it, `Stage.zig` holds what is on the dome |
| `src/model/`, `src/anim/` | The model and animation files |
| `src/objects/` | The standard objects (`ad:cube`, `ad:celestial`, and so on), named in `catalog.zig` |
| `src/sky/` | Where the stars, planets, and moons are |
| `src/render/`, `src/gpu/` | Drawing on the CPU, and on the GPU with Vulkan |
| `src/gui/`, `src/console/`, `src/theater/` | The window, its command window, and the theater |
| `src/site/` | The settings |
| `src/renderer/` | The process that draws: `run.zig` for the window, `Server.zig` for the Blender add-on in `blender/` |
| `src/link/` | The renderer protocol: `message.zig` has the messages, `wire.zig` their bytes |
| `src/cli/` | The subcommands |
| `src/constants/` | Named numbers, by subject |
| `src/data/` | The built-in data, with its sources and licenses |

## Things to know

- **Match the original.** Phosphor should look and behave like a Digistar II. The file formats and the show language were worked out from the vendor guides and a copy of the user files of one planetarium, some 90,000 files. That copy is not ours to publish, so it is not in this repository. [The page on shows](shows.md) lists what is still a guess.
- **Include nothing of the original.** The standard objects match the names, sizes, layout, and density of the Digistar, but are drawn by our own code or from open data. Differ only to correct an error, or where the original cannot be used.
- **Write down every source.** Data from elsewhere has its source in `src/data/sources.csv` and its terms in `src/data/licenses.md`, and must be free for commercial use. The Hipparcos and Gaia catalogs of ESA are not.
- **Change generated files in their generator.** `src/data/stars.csv`, `boundaries.txt`, `letters.txt`, `*.lines`, and `*.dots`, `src/constants/lunar.zig`, and the logo come from `tools/`; the constellation figures from the editor in [`tools/figures/`](../tools/figures/readme.md).
- **Expect damaged files.** A show or model may exist as text and compiled, and either may be broken. Phosphor reads both and repairs one from the other (`src/file_pairs.zig`).
- **The CPU and GPU must draw the same picture.** A test compares them, so a change to one needs the other. The test is skipped without Vulkan 1.3, unless you build with `-Drequire-gpu`; CI does so, with a Vulkan driver that runs on the CPU, and under the Vulkan validation layer, which reports misuse and what is not freed. The tests open no window, so check a change to the swapchain yourself with `VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation`, from the Vulkan SDK.
- **The window and the renderer are two processes.** The window runs the show and sends every change to the stage (`src/show/change.zig`) through shared memory, which also holds the models. The renderer applies the changes to its own stage, 50 ms later and by its own clock. It draws only the dome and the audience view, also in the separate windows, which it owns so that all show the same frame; the window draws the rest on the CPU and shows it through a Vulkan device of its own (`src/gui/Surface.zig`). It must not use GDI for that: while another process has a picture in the window, Windows shows GDI drawing only when that process goes on, so typing lagged, and a renderer that hung froze the window. To test a second renderer while Phosphor is running, use `phosphor --link NAME`.
- **There is one protocol,** in `src/link/message.zig`: over shared memory for the window, over a pipe for other programs. Blender controls the time and asks for each frame. The message numbers must stay the same.
- **Windows first.** The window and the GPU code run only on Windows for now; the core and the command line stay portable.
