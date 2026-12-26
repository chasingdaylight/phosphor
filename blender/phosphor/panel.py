"""The Phosphor panels in the scene's and an object's properties."""

import bpy  # pyright: ignore[reportMissingImports]

from . import client, marks

MOST_PROBLEMS = 6


class PHOSPHOR_PT_render(bpy.types.Panel):
    bl_label = 'Phosphor'
    bl_space_type = 'PROPERTIES'
    bl_region_type = 'WINDOW'
    bl_context = 'render'

    def draw(self, context):
        layout = self.layout
        layout.use_property_split = True
        scene = context.scene
        settings = scene.phosphor
        if settings.source:
            layout.prop(settings, 'source')
            return
        if scene.render.engine != 'PHOSPHOR':
            layout.operator('scene.phosphor_set_up')
            return
        try:
            client.program()
        except client.PhosphorError as error:
            layout.label(text=str(error), icon='ERROR')
        column = layout.column()
        column.prop(settings, 'show')
        column.prop(settings, 'show_start')
        column = layout.column()
        column.prop(settings, 'exposure')
        column.prop(settings, 'width')
        column.prop(settings, 'color')
        layout.operator('scene.phosphor_theater')
        problems = client.client('view').problems if settings.show else []
        if problems:
            box = layout.box().column(align=True)
            box.label(text='The show could not do:', icon='INFO')
            for line in problems[:MOST_PROBLEMS]:
                box.label(text=line)
            if len(problems) > MOST_PROBLEMS:
                box.label(text=f'and {len(problems) - MOST_PROBLEMS} more')


class PHOSPHOR_PT_object(bpy.types.Panel):
    bl_label = 'Phosphor'
    bl_space_type = 'PROPERTIES'
    bl_region_type = 'WINDOW'
    bl_context = 'object'
    COMPAT_ENGINES = {'PHOSPHOR'}

    @classmethod
    def poll(cls, context):
        return (
            context.engine in cls.COMPAT_ENGINES
            and context.object
            and context.object.type in marks.TYPES
        )

    def draw(self, context):
        self.layout.use_property_split = True
        self.layout.prop(context.object.phosphor, 'brightness')


CLASSES = (PHOSPHOR_PT_render, PHOSPHOR_PT_object)


def register():
    for cls in CLASSES:
        bpy.utils.register_class(cls)


def unregister():
    for cls in reversed(CLASSES):
        bpy.utils.unregister_class(cls)
