# Blender

The add-on plays shows on the Blender timeline, imports models, and renders them with the Phosphor beam. It is tested with Blender 5.3 on Windows.

![A show on the timeline, drawn by the Phosphor engine](images/blender-show.png)

## Install

1. From the [release](https://github.com/chasingdaylight/phosphor/releases), download and unpack the program, `phosphor-vVERSION-x86_64-windows.zip`. Download `phosphor-blender-vVERSION.zip` too, but leave it zipped.
2. In Blender, open Edit, Preferences, Get Extensions. In the menu at the top right, choose Install from Disk and the zip, or drop the zip on the window.
3. Open Phosphor in Preferences, Add-ons, and set Phosphor program to the unpacked one. Set User files to your copy of `/dsuser`, unless the settings beside the program have its whole path.

## Play a show

1. Start Blender and delete the cube, or it will be on the dome too.
2. Choose File, Import, Digistar II Show, and the `.sfa`. The scene becomes a dome master (2048 x 2048, 30 frames a second, as long as the show) with a camera that looks at the zenith.
3. Press 0 on the number pad for the camera view, set the viewport shading to Rendered (Z, 8), and press Space to play.
4. Render, Render Animation writes the frames.

The Phosphor panel in the render properties sets the show, its start frame, the beam brightness and width, and the light color. It also lists what the show asked for that Phosphor could not do.

## The theater

New Theater, in the same panel, makes a scene of a dome with seats and the picture on it. Look around and walk as usual in Blender (Shift and the key left of 1), and press Space to play. Keep the shading on Material Preview or Rendered.

![The same show from a seat in the theater scene](images/blender-theater.png)

## Models

File, Import, Digistar II Model reads `.vla` and `.vl` as meshes: edges are lines, vertices without an edge are dots, and one unit is one light year. A model with a parameter gets the shape key `u`, which moves its points but does not change their brightness.

The Phosphor engine draws any mesh, curve, or text this way, with or without a show; "Set Up as Dome" in the render properties prepares a scene for it. Outside the camera view, the Rendered viewport is a fisheye too, in the direction you look.

Not yet: sound, exporting models, and reading animations (`.af`, `.afa`) by themselves.
