"""Small modelling toolkit: closed shapes as (vertices, faces), fused into smooth surfaces.

Axes are Blender's: +x is the player's left, -y is forward and +z is up. Units are metres.
"""
import math

import bpy
import numpy as np


def vec(*xyz):
    return np.array(xyz, dtype=float)


def unit(v):
    length = np.linalg.norm(v)
    return v / length if length > 1e-9 else v


def ring(center, rx, ry, power=2.0, u=(1, 0, 0), v=(0, 1, 0)):
    """An oval cross-section. power 2 is an ellipse and higher values are boxier."""
    return np.concatenate([center, [rx, ry, power], u, v]).astype(float)


def loft(rings, segments=32, steps=6):
    """A closed tube through the rings, smoothly interpolated between them."""
    rings = np.array(rings)
    samples = []
    last = len(rings) - 1
    for i in range(last):
        p0, p1 = rings[max(i - 1, 0)], rings[i]
        p2, p3 = rings[i + 1], rings[min(i + 2, last)]
        for step in range(steps):
            t = step / steps
            samples.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t ** 2
                                  + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    samples.append(rings[last])

    angles = np.linspace(0, 2 * math.pi, segments, endpoint=False)
    cos, sin = np.cos(angles), np.sin(angles)
    verts = []
    for s in samples:
        u, v = unit(s[6:9]), unit(s[9:12])
        exponent = 2.0 / s[5]
        a = np.sign(cos) * np.abs(cos) ** exponent * max(s[3], 1e-4)
        b = np.sign(sin) * np.abs(sin) ** exponent * max(s[4], 1e-4)
        verts.append(s[:3] + a[:, None] * u + b[:, None] * v)
    count = len(samples)
    faces = []
    for r in range(count - 1):
        for k in range(segments):
            n = (k + 1) % segments
            faces.append((r * segments + k, r * segments + n, (r + 1) * segments + n, (r + 1) * segments + k))
    verts = np.concatenate(verts)
    start, end = len(verts), len(verts) + 1
    verts = np.vstack([verts, samples[0][:3], samples[-1][:3]])
    top = (count - 1) * segments
    for k in range(segments):
        n = (k + 1) % segments
        faces.append((start, n, k))
        faces.append((end, top + k, top + n))
    return verts, faces


def perpendicular(direction, hint=(0, 1, 0)):
    d = unit(np.array(direction, dtype=float))
    h = np.array(hint, dtype=float)
    if abs(np.dot(d, h)) > 0.95:
        h = vec(1, 0, 0)
    u = unit(np.cross(h, d))
    return u, np.cross(d, u)


def tube(points, radii, segments=14, steps=3, flat=1.0, hint=(0, 1, 0)):
    """A round tube through points. flat squashes it along the hint direction."""
    points = [np.array(p, dtype=float) for p in points]
    rings = []
    for i, p in enumerate(points):
        d = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
        u, v = perpendicular(d, hint)
        rings.append(ring(p, radii[i], radii[i] * flat, 2.0, u, v))
    return loft(rings, segments, steps)


def capsule(a, b, ra, rb=None, segments=14):
    rb = ra if rb is None else rb
    a, b = np.array(a, dtype=float), np.array(b, dtype=float)
    d = unit(b - a)
    u, v = perpendicular(d)
    rings = []
    for angle in np.linspace(-math.pi / 2, 0, 5):
        rings.append(ring(a + d * math.sin(angle) * ra, max(math.cos(angle), 0.05) * ra, max(math.cos(angle), 0.05) * ra, 2, u, v))
    for angle in np.linspace(0, math.pi / 2, 5):
        rings.append(ring(b + d * math.sin(angle) * rb, max(math.cos(angle), 0.05) * rb, max(math.cos(angle), 0.05) * rb, 2, u, v))
    return loft(rings, segments, 1)


def blob(center, radii, power=2.0, axes=None, segments=28, rows=18):
    """An ellipsoid, or a rounded box when power is above 2."""
    axes = np.eye(3) if axes is None else np.array([unit(np.array(a, dtype=float)) for a in axes])
    exponent = 2.0 / power
    rings = []
    for angle in np.linspace(-math.pi / 2, math.pi / 2, rows):
        c, s = max(math.cos(angle), 1e-3) ** exponent, math.copysign(abs(math.sin(angle)) ** exponent, angle)
        rings.append(ring(np.array(center, dtype=float) + axes[2] * s * radii[2], c * radii[0], c * radii[1], power, axes[0], axes[1]))
    return loft(rings, segments, 1)


def merge(parts):
    verts, faces, offset = [], [], 0
    for v, f in parts:
        verts.append(v)
        faces.extend(tuple(i + offset for i in face) for face in f)
        offset += len(v)
    return np.concatenate(verts), faces


def mirror(part):
    verts, faces = part
    return verts * vec(-1, 1, 1), [tuple(reversed(face)) for face in faces]


def _make_object(part, name="temp"):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in part[0]], [], part[1])
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _evaluate(obj):
    result = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    verts = np.empty(len(result.vertices) * 3)
    result.vertices.foreach_get("co", verts)
    faces = [tuple(p.vertices) for p in result.polygons]
    return verts.reshape(-1, 3), faces


def fuse(parts, voxel, smooth=4, keep=1.0):
    """Melts overlapping closed shapes into one skin. keep below 1 thins out the triangles."""
    obj = _make_object(merge(parts))
    remesh = obj.modifiers.new("remesh", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = voxel
    if smooth:
        relax = obj.modifiers.new("smooth", "SMOOTH")
        relax.factor = 0.5
        relax.iterations = smooth
    if keep < 1.0:
        thin = obj.modifiers.new("thin", "DECIMATE")
        thin.ratio = keep
    result = _evaluate(obj)
    bpy.data.objects.remove(obj)
    return result


def cut(part, cutter):
    """Removes cutter's volume from part."""
    obj, tool = _make_object(part), _make_object(cutter)
    boolean = obj.modifiers.new("cut", "BOOLEAN")
    boolean.operation = "DIFFERENCE"
    boolean.object = tool
    result = _evaluate(obj)
    bpy.data.objects.remove(obj)
    bpy.data.objects.remove(tool)
    return result


def shell(center, radii, bottom, thickness, azimuths=(-180, 180), top=90.0, columns=64, rows=18, bump=None):
    """A piece of a hollow ellipsoid. bottom(azimuth) is the height of its lower edge;
    azimuth 0 is straight ahead and positive is towards the player's left."""
    center, radii = np.array(center, dtype=float), np.array(radii, dtype=float)
    closed = azimuths[1] - azimuths[0] >= 360
    count = columns if closed else columns + 1
    layers = []
    for inset in (0.0, thickness):
        r = radii - inset
        grid = []
        for i in range(count):
            azimuth = math.radians(azimuths[0] + (azimuths[1] - azimuths[0]) * i / columns)
            low = math.asin(np.clip((bottom(math.degrees(azimuth)) - center[2]) / r[2], -0.99, 0.99))
            high = math.radians(top) if top < 90 else math.pi / 2 - 0.02
            for j in range(rows + 1):
                e = low + (high - low) * j / rows
                direction = vec(math.sin(azimuth) * math.cos(e), -math.cos(azimuth) * math.cos(e), math.sin(e))
                point = center + direction * r
                if bump and inset == 0.0:
                    point = point + direction * bump(math.degrees(azimuth), math.degrees(e), point)
                grid.append(point)
        layers.append(grid)
    verts = np.array(layers[0] + layers[1])
    n, stride = len(layers[0]), rows + 1
    faces = []
    for i in range(count if closed else count - 1):
        a, b = i * stride, ((i + 1) % count) * stride
        for j in range(rows):
            faces.append((a + j, b + j, b + j + 1, a + j + 1))
            faces.append((n + a + j, n + a + j + 1, n + b + j + 1, n + b + j))
        faces.append((a, n + a, n + b, b))
        faces.append((a + rows, b + rows, n + b + rows, n + a + rows))
    if not closed:
        for a, flip in ((0, False), ((count - 1) * stride, True)):
            for j in range(rows):
                quad = (a + j, a + j + 1, n + a + j + 1, n + a + j)
                faces.append(tuple(reversed(quad)) if flip else quad)
    return verts, faces


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
