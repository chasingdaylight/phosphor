# phosphor-renderer

Digistar II vector graphics: file readers, a show interpreter and a beam renderer in Zig, with a Blender add-on on top. The formats and the show language were worked out from an archive of user files and the vendor's guides.

## Plan (2026-12-24)

- One core in Zig: the readers, the show interpreter and the renderer of a calligraphic (vector) display with a dome projection. It runs from the command line to replay old shows from the original files.
- A Blender add-on in Python that uses the same core: importers and exporters for the model formats, a render engine, and a show importer, so that Blender is the place to look at models, move the camera and make new animations.

## State

- `src/model/`: the model type (`Model.zig`; right-handed, light-years, +z the north celestial pole), the ASCII reader (`vla.zig`) and the compiled reader (`vl.zig`).
- `src/anim/`: animations (`Animation.zig`): the ASCII list (`afa.zig`) and the compiled file in both forms, frame names and packed frames (`af.zig`).
- `src/render/`: the beam renderer. `View.zig` is the dome master's ideal equidistant fisheye; `beam.zig` deposits the spot for a dot and the spot swept at constant speed for a line (pieces of a line add up without seams); the spot is a Gaussian core with a wide faint penumbra, and defocus widens both and moves energy into the penumbra without changing the total, so a defocused object is softer and dimmer; `draw.zig` draws a model, cutting lines into pieces of half a degree; `png.zig` writes the picture (light = 1 - exp(-energy), phosphor green or white).
- `phosphor scan DIR` reads every model and animation under a folder and counts the outcomes. On the archive: 35,939 `.vla` (35,845 with records, 94 without), 37,831 `.vl` (37,699 read; 3 hold text; 129 damaged), 344 `.afa` (32,342 frames) and 337 `.af` (334 lists, 3 packed).
- `phosphor render OUT.png [options] MODEL...` renders a still dome master from the origin. `docs/orion.png` (`--fov 120 --up 0.12 0.99 0 --front 0 0 -1` with `stars.vla` and `const88.vl` of `dug/1996/ad`) shows the same sky as the Blender trial's `docs/first-sky.png`; `docs/milkyway-sharp.png` and `docs/milkyway-defocused.png` show the standard Milky Way model as drawn and with `--focus 4`, both at `--exposure 0.9`.
- `blender/build_model.py` with `dsconvert/vla.py` (Python): the first trial of the Blender side; it builds a `.blend` from `.vla` files and renders a fisheye view with Cycles. To be replaced by the add-on.

Not yet: shows (`.sfa`, `.sf`), frames and the observer, animation playback, depth cueing, image sequences, the add-on, a GPU path. The beam's energies and widths are first guesses, not measured against the real display. The depth-cued brightness of a `.vl` is not decoded (`raw_depth_brightness`).

## Build

Zig 0.17.1.

```sh
zig build test
zig build -Doptimize=fast
zig-out/bin/phosphor scan /path/to/files
```

## Output and previews (2026-12-24)

- No projector lens correction: the output assumes an ideal 180-degree fisheye, and a theater's own system slices and warps it.
- Output follows today's fulldome convention, the dome master (IMERSA's fulldome file specifications, read 2026-12-24): a square frame holding a circular equidistant azimuthal fisheye of the hemisphere, zenith at the center, the front of the dome at the bottom of the frame, rear at the top; numbered lossless frames (PNG); 4096 x 4096 usual, 8192 x 8192 for 8K theaters; 30 frames a second recommended, 60 also common; audio separate.
- Two previews are wanted in Blender: the fisheye frame itself, and an audience view of that picture on a perfect dome (projected or LED) that the viewport camera can move around in, live.
