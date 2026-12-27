"""The audience view: a scene with a dome that shows the dome master
of another scene, to look around in with the viewport."""

import math

import bpy  # pyright: ignore[reportMissingImports]
import numpy as np  # pyright: ignore[reportMissingImports]
from bpy.app.handlers import persistent  # pyright: ignore[reportMissingImports] # noqa: E501

from . import client, engine

RADIUS = 10.0
RIM = 2.2  # above the floor
SAMPLES = 16
RINGS, SECTORS = 48, 96
PICTURE_SIZES = {'view': 1536, 'render': 2048}
PICTURE = 'Phosphor Dome'
DARK = 0.008
# Kept: new memory for each picture would take most of the time.
FLOATS = {'made': np.empty(0, np.float32)}


def dome_mesh():
    """The half sphere, with the equidistant picture of the dome master."""
    points, places = [(0, 0, RADIUS)], [(0.5, 0.5)]
    for ring in range(1, RINGS + 1):
        angle = math.pi / 2 * ring / RINGS
        for sector in range(SECTORS):
            x, y = math.cos(math.tau * sector / SECTORS), math.sin(
                math.tau * sector / SECTORS
            )
            points.append(
                (
                    RADIUS * math.sin(angle) * x,
                    RADIUS * math.sin(angle) * y,
                    RADIUS * math.cos(angle),
                )
            )
            # From below, with the front (-y) at the bottom, -x is right.
            places.append(
                (0.5 - 0.5 * ring / RINGS * x, 0.5 + 0.5 * ring / RINGS * y)
            )
    faces = [(0, 1 + (s + 1) % SECTORS, 1 + s) for s in range(SECTORS)]
    for ring in range(RINGS - 1):
        inner, outer = 1 + ring * SECTORS, 1 + (ring + 1) * SECTORS
        for s in range(SECTORS):
            t = (s + 1) % SECTORS
            faces.append((inner + s, inner + t, outer + t, outer + s))
    mesh = bpy.data.meshes.new('Screen')
    mesh.from_pydata(points, [], faces)
    layer = mesh.uv_layers.new(name='Dome Master')
    for loop in mesh.loops:
        layer.data[loop.index].uv = places[loop.vertex_index]
    mesh.shade_smooth()
    return mesh


def room_mesh():
    """A floor and rows of seats that face the front."""
    floor = [
        (
            RADIUS * math.cos(math.tau * s / SECTORS),
            RADIUS * math.sin(math.tau * s / SECTORS),
            0,
        )
        for s in range(SECTORS)
    ]
    points, faces = list(floor), [tuple(range(SECTORS))]
    for row in range(-7, 9):
        for seat in range(-9, 10):
            x, y = seat * 0.65, row * 1.0
            if math.hypot(x, y) > RADIUS - 1.2 or seat == 0:
                continue
            for low, high in (
                ((-0.25, -0.25, 0.3), (0.25, 0.25, 0.45)),
                ((-0.25, 0.2, 0.45), (0.25, 0.3, 1.0)),
            ):
                base = len(points)
                points += [
                    (
                        x + (high if i & 1 else low)[0],
                        y + (high if i & 2 else low)[1],
                        (high if i & 4 else low)[2],
                    )
                    for i in range(8)
                ]
                faces += [
                    tuple(base + i for i in side)
                    for side in (
                        (0, 2, 3, 1),
                        (4, 5, 7, 6),
                        (0, 1, 5, 4),
                        (2, 6, 7, 3),
                        (0, 4, 6, 2),
                        (1, 3, 7, 5),
                    )
                ]
    mesh = bpy.data.meshes.new('Room')
    mesh.from_pydata(points, [], faces)
    return mesh


def dome_material(image):
    material = bpy.data.materials.new('Phosphor Dome')
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    texture = nodes.new('ShaderNodeTexImage')
    texture.image = image
    light = nodes.new('ShaderNodeEmission')
    links.new(texture.outputs['Color'], light.inputs['Color'])
    links.new(
        light.outputs[0],
        nodes.new('ShaderNodeOutputMaterial').inputs['Surface'],
    )
    return material


def room_material():
    material = bpy.data.materials.new('Phosphor Room')
    material.use_nodes = True
    surface = next(
        node
        for node in material.node_tree.nodes
        if node.type == 'BSDF_PRINCIPLED'
    )
    surface.inputs['Base Color'].default_value = 0.05, 0.05, 0.06, 1
    surface.inputs['Roughness'].default_value = 1
    return material


def dark_world():
    world = bpy.data.worlds.new('Dark')
    world.use_nodes = True
    for node in world.node_tree.nodes:
        if node.type == 'BACKGROUND':
            node.inputs['Color'].default_value = DARK, DARK, DARK, 1
    return world


def picture():
    image = bpy.data.images.get(PICTURE)
    if image is None:
        image = bpy.data.images.new(
            PICTURE, PICTURE_SIZES['view'], PICTURE_SIZES['view']
        )
    return image


def show(theater, use):
    """Puts the picture of the source scene on the dome."""
    source = theater.phosphor.source
    if source is None or source == theater:
        return
    if source.frame_current != theater.frame_current:
        source.frame_set(theater.frame_current)
    layer = source.view_layers[0]
    if layer.depsgraph is None:
        layer.update()
    size = PICTURE_SIZES[use]
    pixels = engine.dome_picture(
        use,
        source,
        layer.depsgraph,
        engine.world_to_camera(source.camera),
        size,
    )
    image = picture()
    if image.size[0] != size:
        image.scale(size, size)
    if FLOATS['made'].size != pixels.size:
        FLOATS['made'] = np.empty(pixels.size, np.float32)
    image.pixels.foreach_set(
        np.multiply(
            pixels.reshape(-1), np.float32(1 / 255), out=FLOATS['made']
        )
    )
    image.update()


@persistent
def frame_changed(scene, _depsgraph=None):
    if scene.phosphor.source is None:
        return
    try:
        show(
            scene,
            (
                'render'
                if bpy.app.is_job_running('RENDER') or bpy.app.background
                else 'view'
            ),
        )
    except client.PhosphorError as error:
        print('Phosphor:', error)


class PHOSPHOR_OT_theater(bpy.types.Operator):
    """Make a scene of a theater whose dome shows this scene, and go to it"""

    bl_idname = 'scene.phosphor_theater'
    bl_label = 'New Theater'
    bl_options = {'REGISTER', 'UNDO'}

    @classmethod
    def poll(cls, context):
        return context.scene.phosphor.source is None

    def execute(self, context):
        source = context.scene
        theater = bpy.data.scenes.new('Theater')
        theater.phosphor.source = source
        theater.view_settings.view_transform = 'Standard'
        theater.render.fps, theater.render.fps_base = (
            source.render.fps,
            source.render.fps_base,
        )
        theater.frame_start, theater.frame_end = (
            source.frame_start,
            source.frame_end,
        )
        theater.eevee.taa_render_samples = SAMPLES
        theater.sync_mode = source.sync_mode
        theater.frame_current = source.frame_current
        theater.world = dark_world()
        for name, mesh, material in (
            ('Screen', dome_mesh(), dome_material(picture())),
            ('Room', room_mesh(), room_material()),
        ):
            mesh.materials.append(material)
            thing = bpy.data.objects.new(name, mesh)
            thing.location.z = RIM if name == 'Screen' else 0
            theater.collection.objects.link(thing)
        lens = bpy.data.cameras.new('Seat')
        lens.lens_unit, lens.angle, lens.clip_start = (
            'FOV',
            math.radians(100),
            0.05,
        )
        seat = bpy.data.objects.new('Seat', lens)
        seat.location = 0, 5.5, 1.3
        # Toward the front, and up.
        seat.rotation_euler = math.radians(90 + 30), 0, math.pi
        theater.collection.objects.link(seat)
        theater.camera = seat
        context.window.scene = theater
        theater.frame_set(theater.frame_current)
        for area in context.window.screen.areas:
            if area.type == 'VIEW_3D':
                space = area.spaces.active
                space.shading.type = 'MATERIAL'
                space.shading.use_scene_world = True
                space.overlay.show_overlays = False
                space.region_3d.view_perspective = 'CAMERA'
        return {'FINISHED'}


def register():
    bpy.utils.register_class(PHOSPHOR_OT_theater)
    bpy.app.handlers.frame_change_post.append(frame_changed)


def unregister():
    bpy.app.handlers.frame_change_post.remove(frame_changed)
    bpy.utils.unregister_class(PHOSPHOR_OT_theater)
