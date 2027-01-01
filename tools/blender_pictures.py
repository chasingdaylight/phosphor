"""Takes the two Blender pictures of the documentation, blender-show.png
and blender-theater.png: a show in the Phosphor engine, and the theater
scene made from it. Blender opens a window for it.

usage: blender --window-geometry 100 60 1720 1080 --python
    tools/blender_pictures.py -- PROGRAM SHOW FRAME OUT_FOLDER [DSUSER]

PROGRAM is the folder of phosphor.exe, and SHOW a folder and a show file in
it, as `FOLDER/thempark/main.sfa` is: the panel then shows only that much
of the path. Set BLENDER_USER_RESOURCES to an empty folder first, so that
the settings of your own Blender are neither used nor changed.
"""
import os
import shutil
import sys
import tempfile
import traceback

import addon_utils  # pyright: ignore[reportMissingImports]
import bpy  # pyright: ignore[reportMissingImports]

ARGS = sys.argv[sys.argv.index('--') + 1:]
PROGRAM, SHOW, OUT = ARGS[0], ARGS[1], ARGS[3]
FRAME = int(ARGS[2])
DSUSER = ARGS[4] if len(ARGS) > 4 else ''
ADDON = os.path.join(os.path.dirname(__file__), '..', 'blender')
# Seconds for Blender to draw before each picture.
DRAW_TIME = 10.0


def areas(kind):
    window = bpy.context.window_manager.windows[0]
    return window, [a for a in window.screen.areas if a.type == kind]


def fill_view(window, area):
    """Makes the camera frame fill the view."""
    region = [r for r in area.regions if r.type == 'WINDOW'][0]
    with bpy.context.temp_override(window=window, area=area, region=region):
        bpy.ops.view3d.view_center_camera()


def show_render_panel():
    for area in areas('PROPERTIES')[1]:
        area.spaces.active.context = 'RENDER'


def take(name):
    window, _ = areas('VIEW_3D')
    with bpy.context.temp_override(window=window):
        bpy.ops.screen.screenshot(filepath=os.path.join(OUT, name))


def begin():
    sys.path.append(os.path.abspath(ADDON))
    addon_utils.enable('phosphor', default_set=True)
    settings = bpy.context.preferences.addons['phosphor'].preferences
    settings.program, settings.dsuser = PROGRAM, DSUSER
    sys.modules['phosphor'].settings.program_changed(None, None)
    for thing in list(bpy.data.objects):
        bpy.data.objects.remove(thing)
    # Beside the folder of the show, so that the panel has a short path.
    folder, name = os.path.split(os.path.dirname(os.path.abspath(SHOW)))
    scratch = tempfile.mkdtemp()
    link = os.path.join(scratch, name)
    os.symlink(os.path.join(folder, name), link, target_is_directory=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(scratch, 'show.blend'))
    window, views = areas('VIEW_3D')
    file = os.path.join(link, os.path.basename(SHOW))
    with bpy.context.temp_override(window=window, area=views[0]):
        bpy.ops.import_scene.phosphor_show(filepath=file)
    window.scene.phosphor.show = f'//{name}/{os.path.basename(SHOW)}'
    window.scene.frame_set(FRAME)
    space = views[0].spaces.active
    space.region_3d.view_perspective = 'CAMERA'
    space.shading.type = 'RENDERED'
    space.overlay.show_overlays = False
    fill_view(window, views[0])
    show_render_panel()
    return scratch


def theater():
    take('blender-show.png')
    window, views = areas('VIEW_3D')
    with bpy.context.temp_override(window=window, area=views[0]):
        bpy.ops.scene.phosphor_theater()
    fill_view(window, areas('VIEW_3D')[1][0])
    show_render_panel()


def end(scratch):
    take('blender-theater.png')
    sys.modules['phosphor'].client.stop_all()
    shutil.rmtree(scratch, ignore_errors=True)
    bpy.ops.wm.quit_blender()


def steps():
    scratch = begin()
    yield DRAW_TIME
    theater()
    yield DRAW_TIME
    end(scratch)


RUN = steps()


def step():
    try:
        return next(RUN)
    except StopIteration:
        return None
    except Exception:
        traceback.print_exc()
        bpy.ops.wm.quit_blender()
        return None


bpy.context.preferences.view.show_splash = False
bpy.app.timers.register(step, first_interval=2.0)
