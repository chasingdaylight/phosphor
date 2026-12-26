"""The render engine: the dome master, a round fisheye picture of the
half of space before the camera, with the show on the same dome."""

import bpy  # pyright: ignore[reportMissingImports]
import gpu  # pyright: ignore[reportMissingImports]
import numpy as np  # pyright: ignore[reportMissingImports]
from bpy_extras.view3d_utils import location_3d_to_region_2d  # pyright: ignore[reportMissingImports] # noqa: E501
from gpu_extras.presets import draw_texture_2d  # pyright: ignore[reportMissingImports] # noqa: E501
from mathutils import Matrix  # pyright: ignore[reportMissingImports]

from . import client, marks

# Bytes as shown on a screen to scene linear light.
SCREEN = np.arange(256) / 255
LINEAR = np.where(
    SCREEN <= 0.04045, SCREEN / 12.92, ((SCREEN + 0.055) / 1.055) ** 2.4
).astype(np.float32)
LARGEST_VIEW = 2048
PANELS_OF_OTHERS = {
    'RENDER_PT_format',
    'RENDER_PT_frame_range',
    'RENDER_PT_output',
    'RENDER_PT_encoding',
    'RENDER_PT_encoding_video',
    'RENDER_PT_time_stretching',
    'RENDER_PT_color_management',
    'CAMERA_PT_lens',
}


def world_to_camera(camera):
    """Without the camera's scale; the world itself if there is none."""
    return (
        camera.matrix_world.normalized().inverted()
        if camera
        else Matrix.Rotation(np.pi, 4, 'Y')
    )


def dome_picture(use, scene, depsgraph, view, size, records=None):
    """Bytes of the dome master for the scene as it stands."""
    settings = scene.phosphor
    if records is None:
        records = marks.of_scene(depsgraph)
    return client.client(use).frame(
        size,
        settings.look(),
        marks.to_dome(records, view),
        bpy.path.abspath(settings.show),
        settings.time(scene),
    )


def frame_on_screen(context, scene):
    """Middle and height of the camera's frame in the viewport."""
    camera = scene.camera
    places = [
        location_3d_to_region_2d(
            context.region, context.region_data, camera.matrix_world @ corner
        )
        for corner in camera.data.view_frame(scene=scene)
    ]
    if None in places:
        return None
    x, y = [place.x for place in places], [place.y for place in places]
    return (
        (min(x) + max(x)) / 2,
        (min(y) + max(y)) / 2,
        min(max(x) - min(x), max(y) - min(y)),
    )


class PhosphorEngine(bpy.types.RenderEngine):
    bl_idname = 'PHOSPHOR'
    bl_label = 'Phosphor'
    bl_use_preview = False
    bl_use_eevee_viewport = True

    def render(self, depsgraph):
        scene = depsgraph.scene
        width, height = self.resolution_x, self.resolution_y
        size = max(16, min(width, height))
        try:
            picture = dome_picture(
                'render', scene, depsgraph, world_to_camera(scene.camera), size
            )
        except client.PhosphorError as error:
            self.report({'ERROR'}, str(error))
            self.error_set(str(error))
            return
        canvas = np.zeros((height, width, 4), np.float32)
        canvas[..., 3] = 1
        across, up = (width - size) // 2, (height - size) // 2
        if across >= 0 and up >= 0:
            canvas[up: up + size, across: across + size] = LINEAR[picture]
        result = self.begin_result(0, 0, width, height)
        result.layers[0].passes['Combined'].rect.foreach_set(canvas.ravel())
        self.end_result(result)

    # The viewport

    def view_update(self, context, depsgraph):
        self.records = marks.of_scene(depsgraph)
        self.tag_redraw()

    def view_draw(self, context, depsgraph):
        scene = depsgraph.scene
        region = context.region
        place = (
            region.width / 2,
            region.height / 2,
            min(region.width, region.height),
        )
        if context.region_data.view_perspective == 'CAMERA':
            view = world_to_camera(scene.camera)
            place = frame_on_screen(context, scene) or place
        else:
            view = context.region_data.view_matrix.copy()
        x, y, side = place
        size = int(min(max(side, 16), LARGEST_VIEW))
        try:
            picture = dome_picture(
                'view',
                scene,
                depsgraph,
                view,
                size,
                getattr(self, 'records', None),
            )
        except client.PhosphorError as error:
            self.update_stats('Phosphor', str(error))
            return
        self.update_stats('', '')
        data = gpu.types.Buffer('FLOAT', picture.size, LINEAR[picture].ravel())
        texture = gpu.types.GPUTexture(
            (size, size), format='RGBA16F', data=data
        )
        gpu.state.blend_set('NONE')
        draw_texture_2d(texture, (x - side / 2, y - side / 2), side, side)


def panels():
    return [
        panel
        for name in PANELS_OF_OTHERS
        if hasattr(panel := getattr(bpy.types, name, None), 'COMPAT_ENGINES')
    ]


def register():
    bpy.utils.register_class(PhosphorEngine)
    for panel in panels():
        panel.COMPAT_ENGINES.add(PhosphorEngine.bl_idname)


def unregister():
    for panel in panels():
        panel.COMPAT_ENGINES.discard(PhosphorEngine.bl_idname)
    bpy.utils.unregister_class(PhosphorEngine)
