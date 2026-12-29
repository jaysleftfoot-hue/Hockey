"""The skater's and goalie's shapes, part by part, in a relaxed pose with the arms out at 45 degrees.

Each part is (material, vertices, faces, bones). bones lists what the part may bend with.
Only the left side is modelled for paired parts; the right side is mirrored.
"""
import math

import numpy as np
from mathutils import Vector, noise

import goalie_gear
from shapes import (blob, capsule, cut, fuse, loft, merge, mirror, perpendicular, ring, shell, smoothstep, tube, unit, vec)
from skate import skate
from stick import LIE, STICK_LENGTH, stick
from trapper import trapper

ARM = unit(vec(1, 0, -1))
SHOULDER = vec(0.205, 0.015, 1.50)
ELBOW = SHOULDER + ARM * 0.30
WRIST = ELBOW + ARM * 0.27
HIP = vec(0.105, 0.0, 0.97)
KNEE = vec(0.115, 0.0, 0.54)
ANKLE = vec(0.125, 0.015, 0.14)

# The parts are modelled on a slightly short-legged figure, then moved to the proportions of a real 1.86 m player on skates.
# Heights as modelled, and where they belong: ice, ankle, knee, hip, shoulder, collar, chin, and everything above.
HEAD_SIZE = 1.04
# How much wider a goalie's chest protector and pants are than a skater's. The legs of his pants stay under 25.5 cm.
GOALIE_BULK = 1.17
GOALIE_PANTS = 1.14
# Where his sleeves end, as a part of the arm.
SLEEVE_END = 0.835
MODELLED = [0.0, 0.14, 0.54, 0.97, 1.50, 1.60, 1.64, 3.0]
REAL = [0.0, 0.14, 0.60, 1.06, 1.60, 1.668, 1.694, 1.694 + 1.36 * HEAD_SIZE]


def proportioned(points):
    """Moves points from the figure as modelled to real proportions."""
    result = np.array(points, dtype=float)
    # The head grows evenly in every direction, starting from the neck.
    size = 1 + (HEAD_SIZE - 1) * smoothstep(1.60, 1.66, result[..., 2])
    result[..., 0] *= size
    result[..., 1] = 0.010 + (result[..., 1] - 0.010) * size
    result[..., 2] = np.interp(result[..., 2], MODELLED, REAL)
    return result


ARMS = ["upper_arm_L", "forearm_L", "upper_arm_R", "forearm_R"]
TORSO = ["pelvis", "spine", "chest"]


def add_folds(verts, faces, strength):
    """Pushes the surface in and out to suggest creased cloth."""
    normals = vertex_normals(verts, faces)
    result = verts.copy()
    for i, p in enumerate(verts):
        side = vec(abs(p[0]), p[1], p[2])
        along = np.dot(side - SHOULDER, ARM) / 0.57
        sleeve = float(smoothstep(0.08, 0.3, along)) if side[0] > 0.24 else 0.0
        # Sleeves crease in rings, the body in long slanted folds that deepen towards the hem.
        ring_noise = noise.noise(Vector((along * 9.0 + p[0] * 2.0, p[1] * 7.0, (side[2] + side[0]) * 5.0)))
        long_noise = noise.noise(Vector((p[0] * 11.0 + p[2] * 3.0, p[1] * 11.0, p[2] * 3.2 + 7.0)))
        fine_noise = noise.noise(Vector((p[0] * 20.0 + p[2] * 9.0, p[1] * 20.0, p[2] * 9.0 + 3.0)))
        ridge = lambda n: 0.5 - abs(n) * 1.6
        body = ridge(long_noise) * (0.45 + 0.75 * float(smoothstep(1.45, 0.95, p[2])))
        sleeves = ridge(ring_noise) * (0.6 + 0.6 * math.exp(-((along - 0.55) / 0.16) ** 2))
        amount = body * (1 - sleeve) + sleeves * sleeve + 0.22 * fine_noise
        result[i] = p + normals[i] * amount * strength
    return result, faces


def vertex_normals(verts, faces):
    normals = np.zeros_like(verts)
    for face in faces:
        a, b, c = verts[face[0]], verts[face[1]], verts[face[2]]
        n = np.cross(b - a, c - a)
        for i in face:
            normals[i] += n
    lengths = np.linalg.norm(normals, axis=1, keepdims=True)
    return normals / np.maximum(lengths, 1e-12)


def drape(verts, faces, body, pinned, slack):
    """Lets cloth settle over a body with Blender's cloth simulation. slack is how much bigger than the body it is cut."""
    import bpy
    scene = bpy.context.scene
    objects = []
    for name, (v, f) in (("Body", body), ("Cloth", (verts, faces))):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(p) for p in v], [], f)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        objects.append(obj)
    solid, cloth = objects
    solid.modifiers.new("Collision", "COLLISION")
    solid.collision.thickness_outer = 0.004
    solid.collision.cloth_friction = 12
    group = cloth.vertex_groups.new(name="pinned")
    for i in np.nonzero(pinned > 0.01)[0]:
        group.add([int(i)], float(pinned[i]), "REPLACE")
    modifier = cloth.modifiers.new("Cloth", "CLOTH")
    settings = modifier.settings
    settings.quality = 6
    settings.mass = 0.25
    settings.tension_stiffness = settings.compression_stiffness = 12
    settings.shear_stiffness = 4
    settings.bending_stiffness = 0.9
    settings.vertex_group_mass = "pinned"
    settings.shrink_min = -slack
    modifier.collision_settings.distance_min = 0.004
    modifier.collision_settings.collision_quality = 3
    last = 36
    modifier.point_cache.frame_start, modifier.point_cache.frame_end = 1, last
    for at in range(1, last + 1):
        scene.frame_set(at)
    settled = cloth.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    result = np.array([p.co for p in settled.vertices])
    for obj in objects:
        bpy.data.objects.remove(obj)
    scene.frame_set(0)
    return without_snags(verts, result, faces)


def without_snags(before, after, faces):
    """Pulls back the odd point that the cloth simulation left far from its neighbours."""
    edges = np.array([(f[i], f[(i + 1) % len(f)]) for f in faces for i in range(len(f))])
    edges = np.concatenate([edges, edges[:, ::-1]])
    moved = after - before
    count = np.maximum(np.bincount(edges[:, 0], minlength=len(before)), 1)[:, None]
    for _ in range(60):
        around = np.zeros_like(moved)
        np.add.at(around, edges[:, 0], moved[edges[:, 1]])
        around /= count
        snagged = np.linalg.norm(moved - around, axis=1) > 0.004
        if not snagged.any():
            break
        moved[snagged] = around[snagged]
    return before + moved


NECK = (0.088, 0.091)


def neck_reach(p):
    """1 on the edge of the neck hole, less inside it and more outside."""
    return np.hypot(p[:, 0] / NECK[0], (p[:, 1] - 0.010) / NECK[1]) + 10.0 * (p[:, 2] < 1.50)


def with_only(verts, faces, keep):
    """Drops every other face and the points nobody uses. Also returns the points on the edges of the holes."""
    used = np.unique(np.concatenate([np.array(f) for f in keep]))
    number = np.full(len(verts), -1)
    number[used] = np.arange(len(used))
    verts, faces = verts[used].copy(), [[int(number[i]) for i in f] for f in keep]
    # Only the edge of an opening belongs to a single face.
    count = {}
    for f in faces:
        for i in range(len(f)):
            edge = tuple(sorted((f[i], f[(i + 1) % len(f)])))
            count[edge] = count.get(edge, 0) + 1
    return verts, faces, np.unique([i for edge, uses in count.items() if uses == 1 for i in edge])


def without_caps(verts, faces, low):
    """Opens the bottom and the neck, with clean edges."""
    reach = neck_reach(verts)
    verts, faces, rim = with_only(verts, faces, [f for f in faces if verts[list(f)][:, 2].max() >= low and reach[list(f)].max() > 1.0])
    bottom, top = rim[verts[rim, 2] < 1.2], rim[verts[rim, 2] > 1.2]
    verts[bottom, 2] = low
    reach = neck_reach(verts[top])
    verts[top, 0] /= reach
    verts[top, 1] = 0.010 + (verts[top, 1] - 0.010) / reach
    neck = float(np.median(verts[top, 2]))
    verts[top, 2] = neck
    return verts, faces, neck


def along_sleeve(verts):
    """How far down the sleeve each point is, from 0 at the shoulder to 1 at the wrist."""
    return (np.column_stack([np.abs(verts[:, 0]), verts[:, 1:]]) - SHOULDER) @ ARM / 0.57


def without_ends(verts, faces):
    """Opens the wide sleeves of a goalie, with clean edges."""
    # The waist is just as far down, but not as far out.
    out = 0.42
    along = along_sleeve(verts)
    verts, faces, rim = with_only(verts, faces, [f for f in faces if along[list(f)].min() < SLEEVE_END or abs(verts[f[0], 0]) < out])
    along = along_sleeve(verts)
    rim = rim[(along[rim] > SLEEVE_END - 0.05) & (np.abs(verts[rim, 0]) > out)]
    verts[rim] += np.outer((SLEEVE_END - along[rim]) * 0.57, ARM) * np.column_stack([np.sign(verts[rim, 0]), np.ones(len(rim)), np.ones(len(rim))])
    return verts, faces


def jersey(bulk):
    """Returns the draped jersey, where each point was before draping (its print belongs there) and the height of the neck hole."""
    b = bulk
    u, v = vec(0, 1, 0), unit(vec(1, 0, 1))
    at = lambda t: SHOULDER + ARM * 0.57 * t

    def shape(torso_size, sleeve_size, pads):
        t, a = b * torso_size, b * sleeve_size
        torso = loft([
            ring((0, 0.0, 0.865), 0.236 * t, 0.186 * t, 2.3),
            ring((0, 0.0, 0.95), 0.230 * t, 0.178 * t, 2.4),
            ring((0, 0.0, 1.08), 0.224 * t, 0.166 * t, 2.5),
            ring((0, -0.005, 1.22), 0.238 * t, 0.168 * t, 2.6),
            ring((0, -0.005, 1.36), 0.252 * t, 0.170 * t, 2.6),
            ring((0, 0.0, 1.46), 0.246 * t, 0.158 * t, 2.4),
            ring((0, 0.005, 1.535), 0.200 * t, 0.134 * t, 2.2),
            ring((0, 0.01, 1.585), 0.128 * torso_size, 0.104 * torso_size, 2.1),
            ring((0, 0.010, 1.622), 0.083 * torso_size, 0.086 * torso_size, 2.0),
        ], 48, 6)
        sleeve = loft([
            ring(at(-0.18), 0.070 * a, 0.062 * a, 2, u, v),
            ring(at(0.02), 0.108 * a, 0.094 * a, 2.1, u, v),
            ring(at(0.16), 0.104 * a, 0.097 * a, 2, u, v),
            ring(at(0.38), 0.090 * a, 0.087 * a, 2, u, v),
            ring(at(0.53), 0.088 * a, 0.086 * a, 2, u, v),
            ring(at(0.72), 0.078 * a, 0.078 * a, 2, u, v),
            ring(at(0.90), 0.056 * sleeve_size, 0.056 * sleeve_size, 2, u, v),
        ], 32, 6)
        # Shoulder pads square off the shoulders, sloping up to the neck.
        cap = blob(SHOULDER + vec(0.006, 0, -0.006), (0.112 * b * pads, 0.118 * b * pads, 0.084 * b * pads), 2.4)
        slope = tube([(0.045, 0.012, 1.566), (0.115, 0.012, 1.550), (0.200, 0.012, 1.520)], [0.060 * pads] * 3, 20, 4)
        made = [torso, sleeve, mirror(sleeve), cap, mirror(cap), slope, mirror(slope)]
        if b > 1:
            # A goalie's chest and arm protector: a flat front, square shoulders and thick blocks down the arms.
            outside = unit(np.cross(vec(0, 1, 0), ARM))
            outside = outside if outside[0] > 0 else -outside
            block = lambda t, size: blob(at(t) + outside * 0.030 + vec(0, -0.022, 0), np.array(size) * sleeve_size, 3.2, [vec(0, 1, 0), outside, ARM])
            blocks = [blob(SHOULDER + vec(0.012, -0.016, 0.004), (0.112 * pads, 0.128 * pads, 0.092 * pads), 3.0), block(0.27, (0.108, 0.082, 0.088)), block(0.69, (0.092, 0.070, 0.110))]
            made += [blob((0, -0.105, 1.375), (0.212 * torso_size, 0.110 * torso_size, 0.165), 3.2)] + blocks + [mirror(part) for part in blocks]
        return made

    verts, faces = fuse(shape(1.0, 1.0, 1.0), 0.0088, 12, 0.6)
    verts, faces, neck = without_caps(verts, faces, verts[:, 2].min() + 0.012)
    if b > 1:
        verts, faces = without_ends(verts, faces)
    # The body and pads underneath are slimmer than the jersey, so the cloth has room to hang.
    under = fuse(shape(0.84, 0.74, 0.97), 0.012, 4, 0.5)
    # It hangs outside the pants, with room for the thighs to move.
    seat = pants(GOALIE_PANTS if bulk > 1 else 1.0)
    under = merge([under, (seat[0] + vertex_normals(*seat) * 0.014, seat[1])])
    held = (0.74, 0.80) if b > 1 else (0.80, 0.86)
    pinned = np.maximum(smoothstep(1.35, 1.12, neck_reach(verts)), smoothstep(*held, along_sleeve(verts)) * (np.abs(verts[:, 0]) > 0.3))
    return drape(verts, faces, under, pinned, 0.06), faces, verts, neck


def pants(bulk):
    """Stiff padded hockey pants."""
    b = bulk
    hips = loft([
        ring((0, 0.01, 1.08), 0.150 * b, 0.115 * b, 2.3),
        ring((0, 0.01, 0.98), 0.182 * b, 0.134 * b, 2.5),
        ring((0, 0.01, 0.89), 0.204 * b, 0.150 * b, 2.6),
        ring((0, 0.008, 0.82), 0.190 * b, 0.142 * b, 2.5),
    ], 40, 5)
    leg = loft([
        ring((0.098, 0.005, 0.93), 0.096 * b, 0.128 * b, 2.6),
        ring((0.113, -0.002, 0.80), 0.116 * b, 0.146 * b, 2.7),
        ring((0.120, -0.008, 0.68), 0.110 * b, 0.136 * b, 2.8),
        ring((0.122, -0.010, 0.590), 0.107 * b, 0.129 * b, 2.8),
        ring((0.122, -0.010, 0.566), 0.102 * b, 0.123 * b, 2.8),
    ], 32, 5)
    # Pads built into the shell: down the front of the thigh, and round the outside of it.
    thigh = blob((0.116, -0.112 * b, 0.735), (0.062 * b, 0.040, 0.108), 3.0, [(1, 0, 0), (0, 1, -0.06), (0, 0.06, 1)])
    hip = blob((0.186 * b, 0.005, 0.790), (0.040, 0.082 * b, 0.120), 3.0)
    verts, faces = fuse([hips, leg, mirror(leg), thigh, mirror(thigh), hip, mirror(hip)], 0.0095, 3, 0.5)
    return add_folds(verts, faces, 0.0025)


def sock():
    # From the bottom up, so that its outside faces out. The end is hidden in the padding of the skate's collar and slopes with it.
    verts, faces = loft([
        ring((0.125, 0.0192, 0.235), 0.0449, 0.0545, 2.2, v=(0, 0.999, 0.030)),
        ring((0.125, 0.0198, 0.249), 0.0468, 0.0530, 2.2, v=(0, 0.996, 0.088)),
        ring((0.124, 0.013, 0.276), 0.056, 0.064, 2.1),
        ring((0.122, 0.002, 0.315), 0.074, 0.087, 2.3),
        ring((0.119, -0.006, 0.38), 0.083, 0.098, 2.4),
        ring((0.116, -0.012, 0.485), 0.084, 0.098, 2.5),
        ring((0.115, -0.012, 0.560), 0.092, 0.106, 2.4),
        ring((0.113, -0.004, 0.64), 0.082, 0.086, 2.2),
    ], 32, 7)
    creased = add_folds(verts, faces, 0.004)[0]
    return verts + (creased - verts) * smoothstep(0.255, 0.290, verts[:, 2])[:, None], faces

# The glove is modelled in hand space: x towards the thumb, y out from the wrist, z the back of the hand.
HAND_AXES = np.array([vec(0, -1, 0), ARM, unit(vec(1, 0, 1))])


GLOVE_SIZE = 1.22
# The catching glove was traced from a photo. At this size it is 113 cm round, inside the limit of 114.3.
CATCHER_SIZE = 0.88


def from_hand(part, size=1.0):
    return WRIST + part[0] * size @ HAND_AXES, part[1]


def glove():
    cuff = loft([
        ring((0, -0.092, 0.002), 0.080, 0.076, 2.5, (1, 0, 0), (0, 0, -1)), ring((0, -0.04, 0.004), 0.070, 0.064, 2.5, (1, 0, 0), (0, 0, -1)),
        ring((0, 0.012, 0.006), 0.052, 0.045, 2.4, (1, 0, 0), (0, 0, -1)),
    ], 28, 4)
    palm = [blob((0, 0.050, 0.010), (0.053, 0.046, 0.034), 2.8), blob((0, -0.002, 0.010), (0.047, 0.04, 0.038), 2.5)]
    # Chunky padded rolls across the back of the hand.
    rolls = [blob((0, y, 0.046), (0.054, 0.0128, 0.019), 3.0) for y in (-0.004, 0.024, 0.052, 0.080)]
    fingers = []
    for i in range(4):
        x, size = 0.039 - 0.026 * i, (0.0145, 0.0152, 0.0150, 0.0135)[i]
        fingers += [capsule((x, 0.080, 0.024), (x, 0.116, 0.004), size), capsule((x, 0.116, 0.004), (x, 0.106, -0.028), size * 0.96),
                    capsule((x, 0.106, -0.028), (x, 0.076, -0.040), size * 0.92),
                    blob((x, 0.101, 0.026), (0.0128, 0.0135, 0.0125), 2.8), blob((x, 0.127, 0.000), (0.0126, 0.0110, 0.0145), 2.8)]
    thumb = [capsule((0.045, 0.020, -0.004), (0.058, 0.060, -0.018), 0.0185, 0.0165), capsule((0.058, 0.060, -0.018), (0.046, 0.088, -0.036), 0.0165, 0.014)]
    thumb.append(blob((0.060, 0.050, -0.006), (0.013, 0.026, 0.016), 2.8, [(0.9, -0.3, 0), (0.3, 0.9, 0), (0, 0, 1)]))
    hand = fuse(palm + rolls + fingers + thumb, 0.0046, 1, 0.6)
    # The flared cuff has a raised panel on the back.
    panel = blob((0, -0.052, 0.064), (0.050, 0.036, 0.014), 4.0, [(1, 0, 0), (0, 0.985, -0.17), (0, 0.17, 0.985)])
    return from_hand(hand, GLOVE_SIZE), from_hand(fuse([cuff, panel], 0.0065, 2, 0.6), GLOVE_SIZE)


def collar():
    """The undershirt round the neck. Heads are made separately, in heads.py."""
    return loft([ring((0, 0.018, 1.545), 0.092, 0.092), ring((0, 0.016, 1.600), 0.073, 0.075), ring((0, 0.012, 1.650), 0.0665, 0.0705), ring((0, 0.011, 1.662), 0.062, 0.066)], 32, 4)

# Visors, cages and bubbles stand in front of the face. Height, how far they reach to the side, and how far ahead for a half
# visor and for a full guard, all from the middle of the head. The longest nose needs 0.150 at 1.71 to 1.73, and a chin
# with a full beard 0.143 at 1.65.
GUARD = [(1.600, 0.070, 0.132, 0.132), (1.625, 0.084, 0.148, 0.148), (1.650, 0.095, 0.158, 0.160), (1.685, 0.103, 0.160, 0.168),
         (1.715, 0.106, 0.158, 0.169), (1.745, 0.1075, 0.1535, 0.163), (1.785, 0.1075, 0.1465, 0.150), (1.822, 0.1055, 0.1385, 0.1395), (1.870, 0.102, 0.126, 0.126)]


def guard_point(azimuth, z, lift=0.0, full=True):
    """The point of a face guard this many degrees from straight ahead, at this height."""
    heights, wide, half, whole = np.array(GUARD).T

    def smooth(values):
        slope = np.gradient(values, heights)
        i = int(np.clip(np.searchsorted(heights, z) - 1, 0, len(heights) - 2))
        step = heights[i + 1] - heights[i]
        t = (z - heights[i]) / step
        return (values[i] * (2 * t ** 3 - 3 * t ** 2 + 1) + values[i + 1] * (3 * t ** 2 - 2 * t ** 3)
                + step * (slope[i] * (t ** 3 - 2 * t ** 2 + t) + slope[i + 1] * (t ** 3 - t ** 2)))

    a = math.radians(azimuth)
    return vec(math.sin(a) * (smooth(wide) + lift), 0.012 - math.cos(a) * (smooth(whole if full else half) + lift), z)


def guard_sheet(bottom, top, reach, thickness, columns, rows, full):
    """A clear sheet of this shape. bottom(azimuth) is the height of its lower edge."""
    verts, faces = [], []
    for lift in (0.0, -thickness):
        for i in range(columns + 1):
            a = -reach + 2 * reach * i / columns
            verts += [guard_point(a, z, lift, full) for z in np.linspace(bottom(a), top, rows + 1)]
    stride, n = rows + 1, (columns + 1) * (rows + 1)
    for i in range(columns):
        a, b = i * stride, (i + 1) * stride
        for j in range(rows):
            faces += [(a + j, b + j, b + j + 1, a + j + 1), (n + a + j, n + a + j + 1, n + b + j + 1, n + b + j)]
        faces += [(a, n + a, n + b, b), (a + rows, b + rows, n + b + rows, n + a + rows)]
    last = columns * stride
    for j in range(rows):
        faces += [(j, j + 1, n + j + 1, n + j), (last + j, n + last + j, n + last + j + 1, last + j + 1)]
    return np.array(verts), faces


def helmet():
    center, radii = (0, 0.010, 1.796), (0.0990, 0.1245, 0.1060)

    def edge(azimuth):
        a = abs(azimuth)
        # Level brow, down in front of the ears, up over them, then round the back of the neck.
        return 1.808 - 0.062 * float(smoothstep(46, 72, a)) + 0.022 * float(smoothstep(80, 100, a)) - 0.052 * float(smoothstep(112, 150, a))

    def bump(azimuth, elevation, point):
        groove = lambda value, width: math.exp(-(value / width) ** 2)
        a, x = abs(azimuth), abs(point[0])
        # Two shells: the front one overlaps the back one, with a raised spine and a sculpted line above the temples.
        overlap = 0.0035 * float(smoothstep(101, 97, a + 0.25 * elevation))
        spine = 0.0050 * float(smoothstep(0.036, 0.029, x)) * float(smoothstep(6, 20, elevation))
        temple = 0.0038 * float(smoothstep(0, 5, elevation - 30 + 0.22 * a)) * float(smoothstep(96, 80, a))
        rim = 0.0025 * groove(point[2] - edge(azimuth), 0.006)
        return overlap + spine + temple + rim

    dome = shell(center, radii, edge, 0.009, columns=160, rows=44, bump=bump)
    vents, slots = [], []
    for s in (1, -1):
        for x0, x1, y0, y1 in ((0.018, 0.018, -0.075, -0.035), (0.018, 0.018, 0.045, 0.085), (0.052, 0.060, -0.062, -0.022), (0.058, 0.052, 0.035, 0.075), (0.080, 0.083, -0.030, -0.002)):
            line = []
            for t in np.linspace(0, 1, 5):
                x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
                rest = 1 - (x / radii[0]) ** 2 - ((y - center[1]) / radii[1]) ** 2
                line.append((vec(s * x, y, center[2] + radii[2] * math.sqrt(max(rest, 0))), unit(vec(s * x / radii[0] ** 2, (y - center[1]) / radii[1] ** 2, math.sqrt(max(rest, 0)) / radii[2]))))
            # A slot sunk into the shell with dark foam at the bottom.
            slots.append(tube([p + n * 0.004 for p, n in line], [0.0058, 0.0070, 0.0072, 0.0070, 0.0058], 12, 4))
            vents.append(tube([p - n * 0.0055 for p, n in line], [0.0048, 0.0062, 0.0064, 0.0062, 0.0048], 8, 4))
        # Screws that hold the visor and the strap.
        vents.append(blob((s * 0.0985, -0.020, 1.770), (0.0035, 0.0050, 0.0050)))
    for slot in slots:
        dome = cut(dome, slot)
    half = [(0.0885, -0.006, 1.758), (0.0765, -0.022, 1.722), (0.0590, -0.050, 1.676), (0.0320, -0.082, 1.6465)]
    strap = tube(half + [(0, -0.0935, 1.6420)] + [(-x, y, z) for x, y, z in half[::-1]], [0.0042] * 9, 8, 4)
    cup = blob((0, -0.0930, 1.6440), (0.0190, 0.0085, 0.0075), 2.6)
    visor = guard_sheet(lambda a: 1.740 + 0.024 * (abs(a) / 70) ** 3, 1.811, 70, 0.0012, 40, 6, False)
    return dome, merge(vents + [strap, cup]), visor

# --- Goalie gear ---

# Height, middle, half width and half depth of the mask, from the crown to the chin.
MASK = np.array([
    (1.930, 0.006, 0.030, 0.042), (1.918, 0.006, 0.064, 0.082), (1.888, 0.004, 0.093, 0.117), (1.845, 0.000, 0.109, 0.137), (1.795, -0.004, 0.114, 0.144),
    (1.745, -0.012, 0.113, 0.144), (1.705, -0.030, 0.104, 0.130), (1.672, -0.052, 0.087, 0.107), (1.645, -0.072, 0.069, 0.084), (1.615, -0.090, 0.051, 0.062), (1.588, -0.100, 0.037, 0.046),
])
MASK_POWER = 2.25


def mask_ring(z):
    order = MASK[::-1]
    return [np.interp(z, order[:, 0], order[:, k]) for k in (1, 2, 3)]


def shell_end(z):
    """How far back the front shell reaches: past the ear at the top, less at the jaw."""
    return np.interp(z, (1.66, 1.86, 1.90, 1.93), (0.040, 0.068, 0.062, 0.030))


def mask_relief(y, z):
    """The sculpted steps that stand out from the smooth mask."""
    # The upper shell overhangs the cheeks along a line that drops towards the back.
    ledge = z - np.interp(y, (-0.15, 0.07), (1.831, 1.773))
    step = 0.0065 * float(smoothstep(-0.004, 0.003, ledge)) * (1 - 0.65 * float(smoothstep(0.02, 0.09, ledge)))
    # A second ridge sweeps up and back from the brow.
    sweep = z - np.interp(y, (-0.14, 0.05), (1.850, 1.905))
    ridge = 0.0040 * math.exp(-(sweep / 0.007) ** 2) * float(smoothstep(0.06, 0.0, y))
    # The back edge flares away from the head.
    flare = 0.0075 * float(smoothstep(-0.045, 0.0, y - shell_end(z))) * float(smoothstep(1.905, 1.865, z))
    return step + ridge + flare


def mask_front(x, z, lift=0.0):
    """The point on the front of the mask at (x, z), raised off the surface by lift."""
    middle, wide, deep = mask_ring(z)
    rest = max(1 - (abs(x) / wide) ** MASK_POWER, 0) ** (1 / MASK_POWER)
    return (x * (1 + lift * 2), middle - deep * rest - lift, z)


def mask_side(y, z, lift=0.0):
    """The point on the left side of the mask at (y, z), and which way it faces."""
    def across(y, z):
        middle, wide, deep = mask_ring(z)
        return wide * max(1 - (abs(y - middle) / deep) ** MASK_POWER, 0) ** (1 / MASK_POWER)

    e = 0.004
    x = across(y, z)
    normal = unit(vec(1, -(across(y + e, z) - across(y - e, z)) / (2 * e), -(across(y, z + e) - across(y, z - e)) / (2 * e)))
    return vec(x, y, z) + normal * (lift + mask_relief(y, z)), normal


def strip(points, normals, half_width, half_thickness=0.0012):
    """A flat elastic strap lying on a surface."""
    rings = []
    for i, p in enumerate(points):
        d = unit(points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)])
        rings.append(ring(p, half_width, half_thickness, 5.0, np.cross(normals[i], d), normals[i]))
    return loft(rings, 20, 3)


def prism(profile, width=0.25):
    """A solid with rounded corners from an outline in (y, z), stretched from side to side."""
    points = np.array(profile, dtype=float)
    for _ in range(3):
        after = np.roll(points, -1, axis=0)
        points = np.stack([points * 0.75 + after * 0.25, points * 0.25 + after * 0.75], axis=1).reshape(-1, 2)
    y, z = points[:, 0], points[:, 1]
    if np.dot(y, np.roll(z, -1)) < np.dot(z, np.roll(y, -1)):
        points = points[::-1]
    n = len(points)
    verts = np.array([(s * width, y, z) for s in (1, -1) for y, z in points])
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    return verts, faces + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]


def buckle(point, normal, along, half_width):
    """A square plastic slider around a strap."""
    across = np.cross(normal, along)
    corner = lambda a, b: point + along * a * 0.0115 + across * b * (half_width + 0.0015) + normal * 0.0022
    corners = [corner(1, 1), corner(1, -1), corner(-1, -1), corner(-1, 1)]
    return merge([capsule(corners[k], corners[(k + 1) % 4], 0.0018, segments=8) for k in range(4)])


def goalie_mask():
    """The painted shell, wire cage, elastic straps, plastic buckles, dark padding and back plate."""
    layer = lambda inset: loft([ring((0, y, z - inset * (1 if z > 1.8 else -1) * (abs(z - 1.78) > 0.1)), w - inset, d - inset, MASK_POWER) for z, y, w, d in MASK[::-1]], 112, 13)
    outer, faces = layer(0.0)
    inner = layer(0.0060)
    for verts in (outer, inner[0]):
        for i, (x, y, z) in enumerate(verts):
            verts[i] += unit(vec(x, y - 0.01, (z - 1.78) * 0.7)) * mask_relief(y, z)
    # Seen from the side, the face opening reaches back past the cheekbones, so the face is in open air.
    window = prism([(-0.30, 1.8275), (-0.10, 1.8268), (-0.036, 1.8190), (-0.030, 1.8060), (-0.046, 1.7450), (-0.058, 1.7200), (-0.085, 1.7020), (-0.125, 1.6880), (-0.30, 1.6840)])
    # The bottom edge is high beside the neck, then plunges to the chin.
    under = prism([(0.30, 1.700), (0.03, 1.693), (-0.020, 1.689), (-0.042, 1.668), (-0.064, 1.636), (-0.105, 1.608), (-0.35, 1.600), (-0.35, 1.40), (0.30, 1.40)])
    behind = loft([ring((0, float(shell_end(z)) + 0.2, z), 0.3, 0.2, 9) for z in (1.58, 1.66, 1.78, 1.86, 1.885, 1.91, 1.93, 1.99)], 40, 2)
    shell_part = cut(cut(cut(cut((outer, faces), inner), window), under), behind)
    # The back plate tucks under the front shell and curves down to the nape.
    plate = shell((0, 0.0, 1.788), (0.102, 0.133, 0.128), lambda a: 1.722 - 0.036 * float(smoothstep(70, 20, abs(a - 180))), 0.006, (105, 255), 62, 60, 24)

    dark, straps, plastic = [], [], []
    # Round vents go right through the shell.
    for y, z, size in ((0.004, 1.8925, 0.0125), (-0.066, 1.8990, 0.0100), (-0.010, 1.7680, 0.0085), (0.018, 1.7400, 0.0085), (-0.080, 1.6620, 0.0095)):
        point, normal = mask_side(y, z)
        for s in (vec(1, 1, 1), vec(-1, 1, 1)):
            shell_part = cut(shell_part, capsule((point - normal * 0.022) * s, (point + normal * 0.022) * s, size, segments=28))
    for s in (1, -1):
        spot = vec(s * 0.066, 0.092, 1.852)
        way = unit((spot - vec(0, 0, 1.788)) / vec(0.102, 0.133, 0.128) ** 2)
        plate = cut(plate, capsule(spot - way * 0.03, spot + way * 0.03, 0.0095, segments=20))

    # Wide elastic straps along the sides, and across the back plate.
    back_radii = vec(0.102, 0.133, 0.128)

    def on_plate(azimuth, z, lift=0.0025):
        a, up = math.radians(azimuth), (z - 1.788) / back_radii[2]
        flat = math.sqrt(max(1 - up * up, 0))
        point = vec(0, 0, 1.788) + vec(math.sin(a) * flat, -math.cos(a) * flat, up) * back_radii
        normal = unit((point - vec(0, 0, 1.788)) / back_radii ** 2)
        return point + normal * lift, normal

    for z0, z1, y0, y1 in ((1.8420, 1.8240, -0.030, 0.034), (1.7060, 1.7080, -0.036, 0.034)):
        wide = 0.0140 if z0 > 1.8 else 0.0105
        found = [mask_side(y, z0 + (z1 - z0) * (y - y0) / (y1 - y0), 0.0025) for y in np.linspace(y0, y1, 10)]
        points, normals = [f[0] for f in found], [f[1] for f in found]
        # The strap then drops over the back edge onto the plate.
        tail = [on_plate(a, z1 + (0.004 if z0 > 1.8 else 0.028) * t) for a, t in ((128, 0.7), (142, 0.9), (158, 1.0))]
        side_strap = strip(points + [t[0] for t in tail], normals + [t[1] for t in tail], wide)
        slider = buckle(points[4] , normals[4], unit(points[5] - points[3]), wide)
        straps += [side_strap, mirror(side_strap)]
        plastic += [slider, mirror(slider)]
    # The top one starts on the crown of the front shell, then lies on the plate.
    top = [(vec(0, 0.008, 1.9325), vec(0, 0, 1)), (vec(0, 0.027, 1.9320), vec(0, 0, 1))]
    top += [on_plate(180, 1.788 + back_radii[2] * math.sqrt(1 - (y / back_radii[1]) ** 2)) for y in (0.043, 0.060, 0.078, 0.095, 0.109, 0.119)]
    straps.append(strip([t[0] for t in top], [t[1] for t in top], 0.0150))

    wire = 0.0022
    # The cage is a box of wire: it bulges forward of the face and wraps back along the sides.
    bow = lambda x, z: vec(*mask_front(x, z, 0.0095 + 0.015 * max(1 - (x / 0.100) ** 2, 0) * max(1 - ((z - 1.757) / 0.085) ** 2, 0)))
    flank = lambda y, z: mask_side(y, z, 0.0065)[0]
    half = [bow(0.040, 1.8370), bow(0.074, 1.8335), flank(-0.058, 1.8260), flank(-0.026, 1.8130), flank(-0.034, 1.7750), flank(-0.045, 1.7350),
            flank(-0.062, 1.7100), flank(-0.092, 1.6940), bow(0.046, 1.6810)]
    other = lambda points: [p * vec(-1, 1, 1) for p in points]
    loop = [bow(0, 1.8375)] + half + [bow(0, 1.6780)] + other(half)[::-1]
    bars = [tube(loop + loop[:1], [wire * 1.2] * (len(loop) + 1), 8, 5)]

    def across(points):
        """A wire from one side of the cage to the other."""
        bars.append(tube(points + other(points[:-1])[::-1], [wire] * (len(points) * 2 - 1), 8, 4))

    # "Cat eye" wires leave a clear view, with crossed wires over the mouth.
    across([flank(-0.036, 1.7650), flank(-0.068, 1.7830), bow(0.074, 1.7960), bow(0.036, 1.8050), bow(0, 1.8080)])
    across([flank(-0.047, 1.7320), flank(-0.075, 1.7400), bow(0.072, 1.7440), bow(0.036, 1.7455), bow(0, 1.7460)])
    across([flank(-0.080, 1.7000), bow(0.064, 1.7080), bow(0.034, 1.7140), bow(0, 1.7155)])
    for s in (vec(1, 1, 1), vec(-1, 1, 1)):
        for points in ([bow(0.0055, 1.8375), bow(0.0055, 1.8200), bow(0.0055, 1.8080)],
                       [bow(0.074, 1.8335), bow(0.0755, 1.8150), bow(0.0740, 1.7960), bow(0.0720, 1.7440), bow(0.0620, 1.7080), bow(0.046, 1.6810)],
                       [bow(0.036, 1.7455), bow(0.027, 1.7150), bow(0.018, 1.6790)]):
            bars.append(tube([p * s for p in points], [wire] * len(points), 8, 4, hint=(1, 0, 0)))
        # Screws and the clips that hold the cage.
        for screw, wire_spot in ((vec(*mask_front(0.044, 1.8465, 0.007)), bow(0.040, 1.8370)), (flank(-0.012, 1.8060), flank(-0.028, 1.8060)),
                                 (flank(-0.030, 1.7280), flank(-0.047, 1.7310)), (vec(*mask_front(0.022, 1.6680, 0.006)), bow(0.022, 1.6785))):
            bars.append(blob(screw * s, (0.0055, 0.0055, 0.0055)))
            bars.append(tube([screw * s, wire_spot * s], [0.0036, 0.0036], 8, 2))
    # A sweatband under the brow and a chin cup.
    dark.append(tube([mask_front(x, 1.8310, -0.012) for x in np.linspace(-0.085, 0.085, 9)], [0.0065] * 9, 8, 4))
    dark.append(tube([mask_front(x, 1.6790, -0.012) for x in np.linspace(-0.045, 0.045, 7)], [0.0060] * 7, 8, 4))
    return shell_part, merge(bars), merge(straps), merge(plastic), merge(dark), plate

def throat_guard():
    """A curved plastic plate that hangs from the chin of the mask in front of the throat."""
    rows = []
    for z in np.linspace(1.628, 1.475, 16):
        # Rounded at the bottom.
        half = 0.074 * max(1 - (max(1.515 - z, 0) / 0.050) ** 2, 0) ** 0.5
        rows.append([(x, -0.156 + 7.0 * x * x, z) for x in np.linspace(-half, half, 17)])
    front = np.array(rows).reshape(-1, 3)
    n = len(front)
    faces = []
    for r in range(15):
        for k in range(16):
            a = r * 17 + k
            faces += [(a, a + 17, a + 18, a + 1), (n + a, n + a + 1, n + a + 18, n + a + 17)]
    rim = list(range(17)) + [r * 17 + 16 for r in range(1, 16)] + list(range(15 * 17 + 15, 15 * 17 - 1, -1)) + [r * 17 for r in range(14, 0, -1)]
    faces += [(a, b, n + b, n + a) for a, b in zip(rim, rim[1:] + rim[:1])]
    return np.concatenate([front, front + vec(0, 0.003, 0)]), faces


def pads(construction):
    """One pair of leg pads, as in build()."""
    left, straps, ties = goalie_gear.leg_pad(construction)
    right = goalie_gear.flipped(left)
    return [("pad", *left[:2], ["shin_L", "foot_L"], *left[2:]), ("pad", *right[:2], ["shin_R", "foot_R"], *right[2:]),
            ("fitting", *straps, ["shin_L"]), ("fitting", *mirror(straps), ["shin_R"]), ("lace", *ties, ["foot_L"]), ("lace", *mirror(ties), ["foot_R"])]


def build(goalie):
    """Everything the player wears, as a list of (material, vertices, faces, bones). Cloth adds where its points were before
    draping. Goalie gear adds where each point sits on its own piece, and in which panel. Leg pads are separate, see pads()."""
    parts = []

    def add(material, part, bones):
        parts.append((material, part[0], part[1], bones))

    def add_pair(material, part, bones):
        add(material, part, [b + "_L" for b in bones])
        add(material, mirror(part), [b + "_R" for b in bones])

    bulk = GOALIE_BULK if goalie else 1.0
    draped, faces, flat, edge = jersey(bulk)
    parts.append(("jersey", draped, faces, TORSO + ARMS, flat))
    # A ribbed band finishes the neck.
    around = np.linspace(0, 2 * math.pi, 41)
    band = tube([(NECK[0] * math.sin(a), 0.010 - NECK[1] * math.cos(a), edge + 0.003) for a in around], [0.0105] * 41, 10, 2, hint=(0, 0, 1))
    add("glove_trim", band, ["chest"])
    seat, seat_faces = pants(GOALIE_PANTS if goalie else 1.0)
    # The part always hidden by the jersey is pulled in to leave room for it to move.
    seat = seat * np.column_stack([1 - (0.22 if goalie else 0.14) * smoothstep(0.88 if goalie else 0.90, 0.98, seat[:, 2])] * 2 + [np.ones(len(seat))])
    add("pants", (seat, seat_faces), ["pelvis", "thigh_L", "thigh_R"])
    add_pair("sock", sock(), ["thigh", "shin"])
    shell, trim, flaps, holder, steel, laces = skate(goalie)
    for material, part in (("boot", shell), ("toe", trim), ("holder", holder), ("steel", steel), ("lace", laces)):
        add_pair(material, part, ["foot"])
    # The tongue and tendon guard give when the ankle bends.
    add_pair("toe", flaps, ["foot", "shin"])
    add("base", collar(), ["neck", "chest"])

    hand, cuff = glove()
    if goalie:
        mask, cage, straps, plastic, padding, plate = goalie_mask()
        add("helmet", plate, ["head"])
        add("holder", plastic, ["head"])
        add("mask", mask, ["head"])
        add("steel", cage, ["head"])
        add("strap", straps, ["head"])
        add("fitting", padding, ["head"])
        *pieces, zones = trapper()
        leather = pieces[0][0]
        catcher, trim, bindings, laces, woven = [from_hand(part, CATCHER_SIZE) for part in pieces]
        parts.append(("pad", *catcher, ["hand_L"], leather, zones))
        add("pad_trim", trim, ["hand_L"])
        add("fitting", bindings, ["hand_L"])
        add("lace", laces, ["hand_L"])
        add("base", woven, ["hand_L"])
        (verts, faces, places, zones), cuff = goalie_gear.blocker()
        add("glove", mirror(hand), ["hand_R"])
        # The undershirt inside the open sleeves.
        add_pair("base", tube([ELBOW + ARM * d for d in (0.05, 0.15, 0.25)], [0.066, 0.060, 0.050], 20), ["forearm"])
        add("glove", mirror(from_hand(cuff)), ["hand_R"])
        parts.append(("pad", *mirror(from_hand((verts, faces))), ["hand_R"], places, zones))
    else:
        dome, fittings, visor = helmet()
        add("helmet", dome, ["head"])
        add("fitting", fittings, ["head"])
        add("visor", visor, ["head"])
        add_pair("glove", hand, ["hand"])
        add_pair("glove_trim", cuff, ["hand", "forearm"])
    shaft, tape = stick(goalie)
    add("stick", shaft, ["stick"])
    add("tape", tape, ["stick"])
    return parts
