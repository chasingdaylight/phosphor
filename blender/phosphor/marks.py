"""The dots and lines of a scene, as the program takes them: edges are
lines, and vertices without an edge are dots."""

import numpy as np  # pyright: ignore[reportMissingImports]

LINE_LEVEL = 'line_brightness'  # on edges
# On edges of lines that fade: the brightness at the first vertex.
LINE_START = 'line_start_brightness'
DOT_LEVEL = 'dot_brightness'  # on vertices
TYPES = {'MESH', 'CURVE', 'SURFACE', 'FONT'}


def levels(mesh, name, domain, count, usual=1):
    attribute = mesh.attributes.get(name)
    if (
        attribute is None
        or attribute.domain != domain
        or attribute.data_type != 'FLOAT'
    ):
        return np.full(count, usual, np.float32)
    made = np.empty(count, np.float32)
    attribute.data.foreach_get('value', made)
    return made


def of_mesh(mesh):
    """Kinds, positions and brightness, in the mesh's own space."""
    points = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get('co', points)
    points = points.reshape(-1, 3)
    edges = np.empty(len(mesh.edges) * 2, np.int32)
    mesh.edges.foreach_get('vertices', edges)
    alone = np.ones(len(points), bool)
    alone[edges] = False
    lines = len(edges) // 2
    kinds = np.concatenate(
        (
            np.tile(np.float32((1, 2)), lines),
            np.zeros(np.count_nonzero(alone), np.float32),
        )
    )
    end = levels(mesh, LINE_LEVEL, 'EDGE', lines)
    start = levels(mesh, LINE_START, 'EDGE', lines, end)
    level = np.concatenate(
        (
            np.column_stack((start, end)).ravel(),
            levels(mesh, DOT_LEVEL, 'POINT', len(points))[alone],
        )
    )
    return kinds, np.concatenate((points[edges], points[alone])), level


def of_scene(depsgraph):
    """Records in world space."""
    seen = {}
    parts = [np.empty((0, 5), np.float32)]
    for instance in depsgraph.object_instances:
        thing = instance.object
        if thing.type not in TYPES or not instance.show_self:
            continue
        gain = thing.phosphor.brightness / 100
        if gain <= 0:
            continue
        key = (
            thing.original.as_pointer()
            if thing.type != 'MESH'
            else thing.data.as_pointer()
        )
        if key not in seen:
            mesh = thing.to_mesh()
            seen[key] = of_mesh(mesh) if mesh else None
            thing.to_mesh_clear()
        if seen[key] is None:
            continue
        kinds, points, level = seen[key]
        parts.append(
            np.column_stack(
                (kinds, moved(points, instance.matrix_world), level * gain)
            )
        )
    return np.concatenate(parts)


def moved(points, matrix):
    whole = np.array(matrix, np.float64)
    return (points @ whole[:3, :3].T + whole[:3, 3]).astype(np.float32)


# The camera looks along -z with +y up; the dome's zenith is +z and its
# front, at the bottom of the picture, -y.
CAMERA_TO_DOME = np.diag((-1.0, 1.0, -1.0, 1.0))


def to_dome(records, view):
    """`view` takes the world to the camera."""
    made = records.copy()
    made[:, 1:4] = moved(records[:, 1:4], CAMERA_TO_DOME @ np.array(view))
    return made
