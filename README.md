# convert

Digistar II models, animations and shows to Blender. The formats and the show language were worked out from an archive of user files and the vendor's guides.

## State

- `dsconvert/vla.py`: reads an ASCII model (`.vla`) into dots and strokes, right-handed, in light-years (+Z is the north celestial pole, +X is right ascension 0).
- `blender/build_model.py`: builds a `.blend` with one object per model (loose vertices for dots, edges for lines, the attributes `brightness` and `dot`, a shape key `u` for a parametric model, the model's frame in the property `digistar_frame`) and can render a fisheye view from the origin.

Not yet: compiled models (`.vl`), animations (`.af`), shows (`.sfa`), frames, the observer, planets.

## Use

Blender 5.1.

```sh
blender -b -P blender/build_model.py -- sky.blend stars.vla const88.vla --render sky.png --look 0.12 0.99 0 --fov 120
```

`docs/first-sky.png` is that command's picture with `dug/1996/ad/stars.vla` (the 9,094 stars) and `const88.vla`: Orion in the middle, north up.

## Choices

- Everything is native Blender: no intermediate model format. A show's `.blend` is to link the model library's collections, so models are shared between shows.
- Lines and dots get their width from the distance to the origin, so they look equally thin from there, like a vector display. This must follow the observer once shows move it.
- One Blender unit is one light-year.
