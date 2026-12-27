"""File, Import, Digistar II model."""

# Blender's properties are annotations that are not types.
# flake8: noqa: F722, F821
# pyright: reportInvalidTypeForm=false

import os

import bpy  # pyright: ignore[reportMissingImports]
import numpy as np  # pyright: ignore[reportMissingImports]
from bpy.props import CollectionProperty, StringProperty  # pyright: ignore[reportMissingImports] # noqa: E501
from bpy_extras.io_utils import ImportHelper  # pyright: ignore[reportMissingImports] # noqa: E501

from . import client, marks


def build(name, records, parametric):
    """A mesh object; a parametric model gets the shape key "u"."""
    kinds = records[:, 0]
    # A line goes to its record from the one before.
    ends = np.flatnonzero(kinds == 2)
    ends = ends[ends > 0]
    ends = ends[kinds[ends - 1] != 0]
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(records))
    mesh.vertices.foreach_set('co', records[:, 1:4].ravel())
    mesh.edges.add(len(ends))
    mesh.edges.foreach_set(
        'vertices', np.column_stack((ends - 1, ends)).astype(np.int32).ravel()
    )
    lines = mesh.attributes.new(marks.LINE_LEVEL, 'FLOAT', 'EDGE')
    lines.data.foreach_set('value', records[ends, 4].copy())
    if np.any(records[ends - 1, 4] != records[ends, 4]):
        starts = mesh.attributes.new(marks.LINE_START, 'FLOAT', 'EDGE')
        starts.data.foreach_set('value', records[ends - 1, 4].copy())
    # A pen move that no line follows is no dot.
    dots = mesh.attributes.new(marks.DOT_LEVEL, 'FLOAT', 'POINT')
    dots.data.foreach_set(
        'value', np.where(kinds == 0, records[:, 4], 0).astype(np.float32)
    )
    mesh.update()
    thing = bpy.data.objects.new(name, mesh)
    if parametric:
        thing.shape_key_add(name='Basis')
        key = thing.shape_key_add(name='u')
        key.data.foreach_set('co', (records[:, 1:4] + records[:, 5:8]).ravel())
        key.value = 0
    return thing


class PHOSPHOR_OT_import_model(bpy.types.Operator, ImportHelper):
    bl_description = (
        'Import Digistar II models as dots and lines; '
        'one unit is one light-year'
    )

    bl_idname = 'import_scene.phosphor_model'
    bl_label = 'Import Digistar II Model'
    bl_options = {'REGISTER', 'UNDO'}

    filename_ext = '.vla'
    filter_glob: StringProperty(default='*.vla;*.vl', options={'HIDDEN'})
    files: CollectionProperty(
        type=bpy.types.OperatorFileListElement, options={'HIDDEN', 'SKIP_SAVE'}
    )
    directory: StringProperty(
        subtype='DIR_PATH', options={'HIDDEN', 'SKIP_SAVE'}
    )

    def execute(self, context):
        names = [
            os.path.join(self.directory, file.name)
            for file in self.files
            if file.name
        ]
        for thing in context.selected_objects:
            thing.select_set(False)
        read = 0
        for path in names or [self.filepath]:
            try:
                records, parametric = client.client('render').model(path)
            except client.PhosphorError as error:
                self.report({'ERROR'}, f'{os.path.basename(path)}: {error}')
                continue
            thing = build(
                os.path.splitext(os.path.basename(path))[0],
                records,
                parametric,
            )
            context.collection.objects.link(thing)
            thing.select_set(True)
            context.view_layer.objects.active = thing
            read += 1
        return {'FINISHED'} if read else {'CANCELLED'}


def entry(self, _context):
    self.layout.operator(
        PHOSPHOR_OT_import_model.bl_idname,
        text='Digistar II Model (.vla, .vl)',
    )


def register():
    bpy.utils.register_class(PHOSPHOR_OT_import_model)
    bpy.types.TOPBAR_MT_file_import.append(entry)


def unregister():
    bpy.types.TOPBAR_MT_file_import.remove(entry)
    bpy.utils.unregister_class(PHOSPHOR_OT_import_model)
