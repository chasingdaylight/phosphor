# Blender

The add-on plays shows on the Blender timeline, imports models, and renders them with the Phosphor beam. The program draws every picture, so a show looks as it does in [the window](window.md). It is tested with Blender 5.3 on Windows.

![A show on the timeline, drawn by the Phosphor engine](images/blender-show.png)

## Install

1. From the [release](https://github.com/chasingdaylight/phosphor/releases), download the program, `phosphor-vVERSION-x86_64-windows.exe`. Download `phosphor-blender-vVERSION.zip` too, and leave it zipped. Take both from the same release.
2. In Blender, open Edit, Preferences, Get Extensions. In the menu at the top right, choose Install from Disk and the zip, or drop the zip on the window.
3. Open Phosphor in Preferences, Add-ons, and set Phosphor program to the downloaded file, or to a folder with a `phosphor.exe`. If it is empty, the add-on looks for `phosphor` on the `PATH`.
4. Set User files to your copy of `/dsuser` and Object library to the folder of the standard objects (`ad:`). Leave either empty to use [the settings](settings.md) beside the program.

## Play a show

1. Start Blender and delete the cube, or it will be on the dome too.
2. Choose File, Import, Digistar II Show, and the `.sfa`. The scene becomes a dome master (2048 x 2048, 30 frames a second, as long as the show) with a camera that looks at the zenith.
3. Press 0 on the number pad for the camera view, set the viewport shading to Rendered (Z, 8), and press Space to play. Playback drops frames to keep time.
4. Render, Render Animation writes the frames.

The Phosphor panel in the render properties has these settings:

| Setting | Default | Meaning |
| --- | --- | --- |
| Show | | The `.sfa` on the dome; empty for the scene alone |
| Starts at Frame | `1` | The frame at which the show begins; earlier frames show its start |
| Brightness | `60` | Beam brightness, `10` to `400` percent |
| Beam Width | `100` | Line thickness, `20` to `500` percent |
| Saturation | `50` | How green the light is, `0` to `100` percent; `0` is white |

The add-on asks the program for the beam defaults and ranges. It does not use the beam that the window saved.

Below them, the panel lists the first six things that the show asked for and Phosphor could not do.

The picture is a square as large as the shorter side of the resolution, in the middle of the frame, up to 16384 pixels. In the viewport, it is at most 2048 pixels.

## The theater

New Theater, in the same panel, makes a scene of a dome with seats and the picture on it. Look around and walk as usual in Blender (Shift and the key left of 1), and press Space to play. Keep the shading on Material Preview or Rendered.

![The same show from a seat in the theater scene](images/blender-theater.png)

- The room is a simple one of its own: a dome 20 meters wide with its rim 2.2 meters above the floor, and rows of seats. It does not follow the theater settings of the program.
- Dome Shows, in the Phosphor panel of the theater scene, is the scene on the dome. The dome follows the frame of the theater scene.
- The theater scene renders with EEVEE, so Render, Render Animation there writes the view from the seat. The dome picture is 1536 pixels in the viewport and 2048 in a render.

## Models

File, Import, Digistar II Model reads `.vla` and `.vl` as meshes, several at once if you choose so: edges are lines, vertices without an edge are dots, and one unit is one light-year. The program reads the files, so it must be set. A model with a parameter gets the shape key `u`, which moves its points but does not change their brightness.

The brightness, from 0 to 1, is in mesh attributes: `line_brightness` on edges, `line_start_brightness` on the edges of lines that fade, and `dot_brightness` on vertices. Without them, a mesh is drawn at full brightness.

The Phosphor engine draws any mesh, curve, surface, or text this way, with or without a show; faces are not filled. Set Up as Dome in the render properties prepares a scene for it. With the Phosphor engine, the object properties have a Phosphor panel too: Brightness, from 0 to 100 percent, dims one object. Outside the camera view, the Rendered viewport is a fisheye too, in the direction you look.

Not yet: sound, exporting models, and reading animations (`.af`, `.afa`) by themselves.
