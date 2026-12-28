"""Build a .blend from Digistar II models and optionally render a view.

Run: blender -b -P blender/build_model.py -- OUT.blend MODEL.vla...
     [--render OUT.png] [--look X Y Z] [--fov DEGREES] [--size PIXELS]

Each model becomes a mesh object in a collection of its own name:
loose vertices for dots, edges for lines, the point attribute
"brightness" (0 to 1) and "dot" (true on dots).  A parametric model
gets the shape key "u" (0 to 1).  A Geometry Nodes modifier makes the
points and lines renderable with a width that grows with the distance
from the origin, so that they look equally thin from there.
One Blender unit is one light-year; +Z is the north celestial pole.
"""

import math
import os
import sys

import bpy  # pyright: ignore[reportMissingImports]
from mathutils import Vector  # pyright: ignore[reportMissingImports]

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from dsconvert import vla  # noqa: E402

LINE_WIDTH = 0.0007   # radius per unit of distance (radians)
DOT_WIDTH = 0.0016
GROUP = 'DigistarVectors'
MATERIAL = 'DigistarPhosphor'


def phosphor():
    """Emission material driven by the brightness attribute."""
    material = bpy.data.materials.get(MATERIAL)
    if material:
        return material
    material = bpy.data.materials.new(MATERIAL)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    attribute = nodes.new('ShaderNodeAttribute')
    attribute.attribute_name = 'brightness'
    emission = nodes.new('ShaderNodeEmission')
    emission.inputs['Color'].default_value = (0.65, 1.0, 0.48, 1.0)
    scale = nodes.new('ShaderNodeMath')
    scale.operation = 'MULTIPLY'
    scale.inputs[1].default_value = 4.0
    output = nodes.new('ShaderNodeOutputMaterial')
    links.new(attribute.outputs['Fac'], scale.inputs[0])
    links.new(scale.outputs[0], emission.inputs['Strength'])
    links.new(emission.outputs[0], output.inputs['Surface'])
    return material


def vector_nodes():
    """Node group: dots to points, edges to tubes, width by distance."""
    tree = bpy.data.node_groups.get(GROUP)
    if tree:
        return tree
    tree = bpy.data.node_groups.new(GROUP, 'GeometryNodeTree')
    tree.interface.new_socket('Geometry', in_out='INPUT',
                              socket_type='NodeSocketGeometry')
    tree.interface.new_socket('Geometry', in_out='OUTPUT',
                              socket_type='NodeSocketGeometry')
    nodes, links = tree.nodes, tree.links
    group_in = nodes.new('NodeGroupInput')
    group_out = nodes.new('NodeGroupOutput')

    def distance_times(factor):
        position = nodes.new('GeometryNodeInputPosition')
        length = nodes.new('ShaderNodeVectorMath')
        length.operation = 'LENGTH'
        multiply = nodes.new('ShaderNodeMath')
        multiply.operation = 'MULTIPLY'
        multiply.inputs[1].default_value = factor
        links.new(position.outputs[0], length.inputs[0])
        links.new(length.outputs['Value'], multiply.inputs[0])
        return multiply.outputs[0]

    is_dot = nodes.new('GeometryNodeInputNamedAttribute')
    is_dot.data_type = 'BOOLEAN'
    is_dot.inputs['Name'].default_value = 'dot'
    points = nodes.new('GeometryNodeMeshToPoints')
    links.new(group_in.outputs[0], points.inputs['Mesh'])
    links.new(is_dot.outputs['Attribute'], points.inputs['Selection'])
    brightness = nodes.new('GeometryNodeInputNamedAttribute')
    brightness.data_type = 'FLOAT'
    brightness.inputs['Name'].default_value = 'brightness'
    grow = nodes.new('ShaderNodeMath')
    grow.operation = 'MULTIPLY_ADD'
    grow.inputs[1].default_value = 1.5
    grow.inputs[2].default_value = 0.4
    size = nodes.new('ShaderNodeMath')
    size.operation = 'MULTIPLY'
    links.new(brightness.outputs['Attribute'], grow.inputs[0])
    links.new(grow.outputs[0], size.inputs[0])
    links.new(distance_times(DOT_WIDTH), size.inputs[1])
    links.new(size.outputs[0], points.inputs['Radius'])

    curve = nodes.new('GeometryNodeMeshToCurve')
    links.new(group_in.outputs[0], curve.inputs['Mesh'])
    radius = nodes.new('GeometryNodeSetCurveRadius')
    links.new(curve.outputs[0], radius.inputs['Curve'])
    links.new(distance_times(LINE_WIDTH), radius.inputs['Radius'])
    join = nodes.new('GeometryNodeJoinGeometry')
    links.new(points.outputs[0], join.inputs[0])
    profile = nodes.new('GeometryNodeCurvePrimitiveCircle')
    profile.inputs['Resolution'].default_value = 4
    profile.inputs['Radius'].default_value = 1.0
    tube = nodes.new('GeometryNodeCurveToMesh')
    links.new(radius.outputs[0], tube.inputs['Curve'])
    links.new(profile.outputs['Curve'], tube.inputs['Profile Curve'])
    if 'Scale' in tube.inputs:
        # Blender 4.5 and later take the width here, not from the radius.
        links.new(distance_times(LINE_WIDTH), tube.inputs['Scale'])
    links.new(tube.outputs[0], join.inputs[0])
    material = nodes.new('GeometryNodeSetMaterial')
    material.inputs['Material'].default_value = phosphor()
    links.new(join.outputs[0], material.inputs['Geometry'])
    links.new(material.outputs[0], group_out.inputs[0])
    return tree


def build(path):
    """Make the object for one model file and link it into the scene."""
    model = vla.read(path)
    name = os.path.splitext(os.path.basename(path))[0]
    points = list(model.dots)
    deltas = list(model.dot_deltas)
    edges = []
    for stroke, stroke_deltas in zip(model.strokes, model.stroke_deltas):
        first = len(points)
        points.extend(stroke)
        deltas.extend(stroke_deltas)
        edges.extend((first + i, first + i + 1)
                     for i in range(len(stroke) - 1))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([p[:3] for p in points], edges, [])
    brightness = mesh.attributes.new('brightness', 'FLOAT', 'POINT')
    brightness.data.foreach_set('value', [p[3] for p in points])
    dot = mesh.attributes.new('dot', 'BOOLEAN', 'POINT')
    dot.data.foreach_set('value', [i < len(model.dots)
                                   for i in range(len(points))])
    obj = bpy.data.objects.new(name, mesh)
    if model.parametric:
        obj.shape_key_add(name='Basis')
        key = obj.shape_key_add(name='u')
        for i, (point, delta) in enumerate(zip(points, deltas)):
            key.data[i].co = Vector(point[:3]) + Vector(delta[:3])
    obj['digistar_frame'] = model.frame
    obj['digistar_source'] = path
    for key, value in model.header.items():
        obj['vla_' + key] = value
    modifier = obj.modifiers.new('Digistar vectors', 'NODES')
    modifier.node_group = vector_nodes()
    collection = bpy.data.collections.new(name)
    collection.objects.link(obj)
    bpy.context.scene.collection.children.link(collection)
    for warning in model.warnings:
        print('%s: %s' % (path, warning))
    print('%s: %d dots, %d strokes' % (name, len(model.dots),
                                       len(model.strokes)))


def render(path, look, fov, size):
    """Render a fisheye view from the origin toward look."""
    scene = bpy.context.scene
    data = bpy.data.cameras.new('Dome')
    data.type = 'PANO'
    data.panorama_type = 'FISHEYE_EQUIDISTANT'
    data.fisheye_fov = math.radians(fov)
    data.clip_start, data.clip_end = 1e-4, 1e7
    camera = bpy.data.objects.new('Dome', data)
    camera.rotation_euler = Vector(look).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 32
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.world.use_nodes = True
    background = scene.world.node_tree.nodes.get('Background')
    if background:
        background.inputs['Color'].default_value = (0, 0, 0, 1)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index('--') + 1:]
    options = {'--render': None, '--look': (0.0, 0.0, 1.0),
               '--fov': 180.0, '--size': 1600}
    files = []
    while args:
        word = args.pop(0)
        if word == '--look':
            options[word] = tuple(float(args.pop(0)) for _ in range(3))
        elif word in ('--fov',):
            options[word] = float(args.pop(0))
        elif word == '--size':
            options[word] = int(args.pop(0))
        elif word == '--render':
            options[word] = args.pop(0)
        else:
            files.append(word)
    out, models = files[0], files[1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if not bpy.context.scene.world:
        bpy.context.scene.world = bpy.data.worlds.new('World')
    for path in models:
        build(path)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out))
    if options['--render']:
        render(os.path.abspath(options['--render']), options['--look'],
               options['--fov'], options['--size'])


main()
