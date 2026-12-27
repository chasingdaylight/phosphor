"""What the user sets: the add-on's preferences, the scene's and the
objects' properties."""

# Blender's properties are annotations that are not types.
# flake8: noqa: F722, F821
# pyright: reportInvalidTypeForm=false

import bpy  # pyright: ignore[reportMissingImports]
from bpy.props import (  # pyright: ignore[reportMissingImports]
    EnumProperty,
    FloatProperty,
    IntProperty,
    PointerProperty,
    StringProperty,
)

from . import client


def changed(_self, context):
    """Has the viewports draw again."""
    for window in context.window_manager.windows:
        for area in window.screen.areas:
            if area.type == 'VIEW_3D':
                area.tag_redraw()


def object_changed(self, _context):
    """The dependency graph does not follow an add-on's properties."""
    self.id_data.update_tag()


class PhosphorPreferences(bpy.types.AddonPreferences):
    bl_idname = __package__

    program: StringProperty(
        name='Phosphor program',
        subtype='FILE_PATH',
        description='The phosphor program from the release, or its folder',
    )
    dsuser: StringProperty(
        name='User files',
        subtype='DIR_PATH',
        description='The copy of the Digistar\'s /dsuser; if empty, '
        'what the settings beside the program say',
    )
    library: StringProperty(
        name='Object library',
        subtype='DIR_PATH',
        description='The standard objects, ad:; if empty, '
        'what the settings beside the program say',
    )

    def draw(self, _context):
        column = self.layout.column()
        column.prop(self, 'program')
        column.prop(self, 'dsuser')
        column.prop(self, 'library')
        try:
            column.label(text=f'Uses {client.program()}', icon='CHECKMARK')
        except client.PhosphorError as error:
            column.label(text=str(error), icon='ERROR')


class PhosphorScene(bpy.types.PropertyGroup):
    show: StringProperty(
        name='Show',
        subtype='FILE_PATH',
        update=changed,
        options={'ANIMATABLE', 'PATH_SUPPORTS_BLEND_RELATIVE'},
        description='A show file (.sfa) to play on the dome',
    )
    show_start: IntProperty(
        name='Starts at Frame',
        default=1,
        update=changed,
        description='The frame at which the show begins',
    )
    # These two as in src/constants/theater.zig.
    exposure: FloatProperty(
        name='Brightness',
        default=75,
        min=0,
        soft_max=400,
        subtype='PERCENTAGE',
        update=changed,
        description='The brightness of the beam',
    )
    width: FloatProperty(
        name='Beam Width',
        default=100,
        min=10,
        max=400,
        subtype='PERCENTAGE',
        update=changed,
        description='The thickness of the lines',
    )
    color: EnumProperty(
        name='Light',
        update=changed,
        items=(
            ('GREEN', 'Phosphor', 'The green of the projector\'s tube'),
            ('WHITE', 'White', 'White light'),
        ),
    )
    source: PointerProperty(
        name='Dome Shows',
        type=bpy.types.Scene,
        description='The scene whose dome picture is on this theater\'s dome',
    )

    def look(self):
        return self.exposure / 100, self.width / 100, self.color == 'WHITE'

    def time(self, scene):
        rate = scene.render.fps / scene.render.fps_base
        return (scene.frame_current_final - self.show_start) / rate


class PhosphorObject(bpy.types.PropertyGroup):
    brightness: FloatProperty(
        name='Brightness',
        default=100,
        min=0,
        max=100,
        subtype='PERCENTAGE',
        update=object_changed,
        description='The brightness of the object\'s dots and lines',
    )


CLASSES = (PhosphorPreferences, PhosphorScene, PhosphorObject)


def register():
    for cls in CLASSES:
        bpy.utils.register_class(cls)
    bpy.types.Scene.phosphor = PointerProperty(type=PhosphorScene)
    bpy.types.Object.phosphor = PointerProperty(type=PhosphorObject)


def unregister():
    client.stop_all()
    del bpy.types.Object.phosphor
    del bpy.types.Scene.phosphor
    for cls in reversed(CLASSES):
        bpy.utils.unregister_class(cls)
