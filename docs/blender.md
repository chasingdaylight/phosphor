# Blender

The add-on plays shows on Blender's timeline, imports models, and renders them with Phosphor's beam. It is tested with Blender 5.3 on Windows.

![A show on the timeline, drawn by the Phosphor engine](images/blender-show.png)

## Install

1. From the [release](https://github.com/chasingdaylight/phosphor/releases), get the program (`phosphor-vVERSION-x86_64-windows.zip`) and unpack it, and get `phosphor-blender-vVERSION.zip` and leave it zipped.
2. In Blender: Edit, Preferences, Get Extensions; in the menu at the top right, Install from Disk, and choose the zip (or drop it on the window).
3. In Preferences, Add-ons, open Phosphor and set the Phosphor program to the one you unpacked. Set User files to your copy of the Digistar's `/dsuser`, unless the settings beside the program have its whole path.

## Play a show

1. Start Blender and delete the cube, or it is on the dome too.
2. File, Import, Digistar II Show, and choose the `.sfa`. The scene becomes a dome master (2048 x 2048, 30 frames a second, as long as the show) with a camera that looks at the zenith.
3. Press 0 on the number pad for the camera's view, set the viewport's shading to Rendered (Z, 8), and press Space to play.
4. Render, Render Animation writes the frames.

The Phosphor panel in the render properties has the show, the frame it starts at, the beam's brightness and width, and the light's color, and lists what the show asked for that Phosphor could not do.

## The theater

New Theater, in the same panel, makes a scene of a dome with seats that has the picture on it. Look around and walk there as anywhere in Blender (Shift and the key left of 1), and press Space to play; its shading must stay on Material Preview or Rendered.

![The same show from a seat in the theater scene](images/blender-theater.png)

## Models

File, Import, Digistar II Model reads `.vla` and `.vl` as meshes: edges are lines, vertices without an edge are dots, one unit is one light-year. Any mesh, curve or text can be drawn that way with the Phosphor engine, together with a show or without one; "Set Up as Dome" in the render properties prepares a scene for it. Out of the camera's view, the Rendered viewport is a fisheye too, looking where you look. A model with a parameter gets the shape key `u`, which moves its points but does not change their brightness.

There is no sound, and the add-on does not export models or read animations (`.af`, `.afa`) by themselves yet.
