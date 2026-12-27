"""File, Import, Digistar II show; and what makes a scene a dome."""

# Blender properties are annotations that are not types.
# flake8: noqa: F722, F821
# pyright: reportInvalidTypeForm=false

import math

import bpy  # pyright: ignore[reportMissingImports]
from bpy.props import StringProperty  # pyright: ignore[reportMissingImports]
from bpy_extras.io_utils import ImportHelper  # pyright: ignore[reportMissingImports] # noqa: E501

from . import client

FRAMES_PER_SECOND = 30
DOME_SIZE = 2048


def set_up(scene):
    """A square dome master of the sky above, in true colors."""
    scene.render.engine = 'PHOSPHOR'
    scene.render.resolution_x = scene.render.resolution_y = DOME_SIZE
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.look = 'None'
    camera = bpy.data.objects.new('Dome', bpy.data.cameras.new('Dome'))
    # Looks at the zenith, with -y, the front, at the bottom.
    camera.rotation_euler = 0, math.pi, 0
    scene.collection.objects.link(camera)
    scene.camera = camera


class PHOSPHOR_OT_set_up(bpy.types.Operator):
    bl_description = (
        'Render this scene as a dome master: the Phosphor engine, '
        'a square picture, and a camera that looks straight up'
    )

    bl_idname = 'scene.phosphor_set_up'
    bl_label = 'Set Up as Dome'
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        set_up(context.scene)
        return {'FINISHED'}


class PHOSPHOR_OT_import_show(bpy.types.Operator, ImportHelper):
    """Play a Digistar II show on the timeline of this scene"""

    bl_idname = 'import_scene.phosphor_show'
    bl_label = 'Import Digistar II Show'
    bl_options = {'REGISTER', 'UNDO'}

    filename_ext = '.sfa'
    filter_glob: StringProperty(default='*.sfa', options={'HIDDEN'})

    def execute(self, context):
        scene = context.scene
        viewer = client.client('view')
        try:
            viewer.load(self.filepath)
        except client.PhosphorError as error:
            self.report({'ERROR'}, str(error))
            return {'CANCELLED'}
        if scene.render.engine != 'PHOSPHOR':
            set_up(scene)
        scene.render.fps, scene.render.fps_base = FRAMES_PER_SECOND, 1
        # In time, if need be with fewer pictures.
        scene.sync_mode = 'FRAME_DROP'
        scene.phosphor.show = self.filepath
        scene.phosphor.show_start = scene.frame_start = 1
        scene.frame_end = 1 + math.ceil(viewer.seconds * FRAMES_PER_SECOND)
        scene.frame_set(1)
        if viewer.problems:
            self.report(
                {'WARNING'},
                f'{len(viewer.problems)} things in the show could not be '
                'done; see the Phosphor panel',
            )
        return {'FINISHED'}


def entry(self, _context):
    self.layout.operator(
        PHOSPHOR_OT_import_show.bl_idname, text='Digistar II Show (.sfa)'
    )


CLASSES = (PHOSPHOR_OT_set_up, PHOSPHOR_OT_import_show)


def register():
    for cls in CLASSES:
        bpy.utils.register_class(cls)
    bpy.types.TOPBAR_MT_file_import.append(entry)


def unregister():
    bpy.types.TOPBAR_MT_file_import.remove(entry)
    for cls in reversed(CLASSES):
        bpy.utils.unregister_class(cls)
