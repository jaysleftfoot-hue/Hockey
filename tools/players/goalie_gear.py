"""Goalie leg pads and blocker, built like real ones out of stuffed panels that are sewn together.

Sizes stay inside the real limits. Pads are up to 28 cm wide and 27 cm deep, with a boot of at least 18 cm, and they end no
higher above the middle of the knee than 45 % of the way to the hip. A blocker is up to 20.3 by 38.1 cm.
Every part is (vertices, faces, places, zones). Places are where a point sits on its own piece of gear, as (across, along,
depth) in metres, and the zone says which panel it belongs to. match/goalie_gear.gdshader paints by these.
"""
import math

import numpy as np

from shapes import loft, merge, ring, smoothstep, tube, unit, vec

# The panels, as in goalie_gear.gdshader.
FACE, ROLL, BACK, INSIDE, BOARD, BOARD_SIDE, CUFF, POCKET, GLOVE_BACK = range(9)

# The four constructions: where the outer roll and the face are broken, so that the pad can flex.
CONSTRUCTIONS = {"flat": [], "single": [0.500], "double": [0.452, 0.632], "classic": [0.235]}

# The middle of the left pad, and its front seen from the side: height and depth, from the toe to the top.
MIDDLE = 0.128
FRONT = np.array([(0.058, -0.325), (0.085, -0.306), (0.125, -0.272), (0.165, -0.238), (0.205, -0.212), (0.260, -0.193), (0.340, -0.184), (0.440, -0.180), (0.540, -0.182), (0.640, -0.192), (0.728, -0.205)])
# The leather is laid out flat for the artwork, from 0.066 to 0.836. These places on it, and all below, belong at these heights.
LEATHER = (0.066, 0.215, 0.500, 0.836)
HEIGHTS = (0.058, 0.205, 0.466, 0.728)
THICKNESS = [(0.066, 0.036), (0.150, 0.058), (0.300, 0.078), (0.600, 0.080), (0.750, 0.060), (0.836, 0.042)]
WIDTH = [(0.066, 0.85), (0.110, 0.935), (0.220, 0.984), (0.700, 0.984), (0.836, 0.94)]
SEAMS = (0.215, 0.665)


def spaced(low, high, step, rounding, extra=()):
    """Sample positions from low to high, closer together at the rounded ends and around seams."""
    ends = [k * rounding for k in (0, 0.08, 0.3, 0.6, 1.0)]
    middle = np.linspace(low + rounding, high - rounding, max(int((high - low - 2 * rounding) / step), 1) + 1)
    around = [z + d for z in extra for d in (-0.008, -0.004, -0.002, 0, 0.002, 0.004, 0.008) if low + rounding < z + d < high - rounding]
    values = np.unique(np.round(np.concatenate([[low + e for e in ends], [high - e for e in ends], middle, around]), 5))
    return values[np.concatenate([[True], np.diff(values) > 0.0005])]


def cushion(place, across, along, thickness, rounding, zone, relief=None, step=0.012, seams=(), back=None):
    """A stuffed panel. place(a, b, depth) puts a point of it in space, with depth 0 on the front and more towards the player."""
    a_all, b_all = spaced(*across, step, rounding), spaced(*along, step, rounding, seams)
    fill = thickness if callable(thickness) else (lambda b: thickness)
    fronts, backs = [], []
    for b in b_all:
        for a in a_all:
            from_edge = min(a - across[0], across[1] - a, b - along[0], along[1] - b)
            deep = fill(b)
            r = min(rounding, deep / 2)
            inset = r - math.sqrt(max(r * r - max(r - from_edge, 0) ** 2, 0))
            raised = relief(a, b) if relief else 0.0
            fronts.append((a, b, inset - raised))
            backs.append((a, b, deep - inset))
    n, m = len(a_all), len(b_all)
    border = [j for j in range(n)] + [i * n + n - 1 for i in range(1, m)] + [(m - 1) * n + j for j in range(n - 2, -1, -1)] + [i * n for i in range(m - 2, 0, -1)]
    # The sides have their own points, because the back is another panel.
    places = np.array(fronts + backs + [fronts[i] for i in border] + [backs[i] for i in border])
    zones = np.array([zone] * (n * m) + [BACK if back is None else back] * (n * m) + [zone] * (2 * len(border)), dtype=float)
    verts = np.array([place(*p) for p in places])
    faces, k, w, count = [], n * m, 2 * n * m, len(border)
    for i in range(m - 1):
        for j in range(n - 1):
            q = (i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j)
            faces += [q, tuple(k + x for x in reversed(q))]
    for i in range(count):
        e = (i + 1) % count
        faces.append((w + e, w + i, w + count + i, w + count + e))
    # Turn everything round when the panel is laid out left-handed.
    middle = verts.mean(axis=0)
    volume = sum(np.dot(verts[f[0]] - middle, np.cross(verts[f[1]] - middle, verts[f[2]] - middle)) for f in faces)
    if volume < 0:
        faces = [tuple(reversed(f)) for f in faces]
    return verts, faces, places * vec(1, 1, -1), zones


def joined(parts):
    verts, faces = merge([p[:2] for p in parts])
    return verts, faces, np.concatenate([p[2] for p in parts]), np.concatenate([p[3] for p in parts])


def flipped(part):
    """The same part for the other leg."""
    return part[0] * vec(-1, 1, 1), [tuple(reversed(f)) for f in part[1]], part[2], part[3]


def boot_share(points):
    """How much the bottom of a pad moves with the skate it is tied to, instead of the shin."""
    return 0.9 * smoothstep(0.27, 0.13, points[:, 2]) * (points[:, 1] < -0.10)


def on_pad(a, b, depth):
    z = np.interp(b, LEATHER, HEIGHTS)
    height, front = FRONT[:, 0], FRONT[:, 1]
    y = np.interp(z, height, front)
    # Smoothed over a few centimetres, so the boot sweeps forward in a curve.
    around = np.linspace(-0.03, 0.03, 7)
    y = np.mean(np.interp(z + around, height, front, left=None)) if height[0] + 0.03 < z < height[-1] - 0.03 else y
    slope = np.interp(z + 0.015, height, front) - np.interp(z - 0.015, height, front)
    run = np.interp(z + 0.015, height, height) - np.interp(z - 0.015, height, height)
    normal = unit(vec(0, run, -slope))
    # The face curves back a little towards both edges.
    return vec(MIDDLE + a * np.interp(b, *zip(*WIDTH)), y + 0.35 * a * a, z) + normal * depth


def leg_pad(construction):
    """Returns the stuffed panels, black straps and white toe ties of the left pad."""
    breaks = CONSTRUCTIONS[construction]
    low, high = LEATHER[0], LEATHER[-1]
    groove = lambda z, at, deep=0.0065: -deep * math.exp(-((z - at) / 0.0035) ** 2)
    thick = lambda z: np.interp(z, *zip(*THICKNESS))
    classic = construction == "classic"
    edges = (-0.088, 0.088) if classic else (-0.140, 0.080)

    def face(a, z):
        up = sum(groove(z, s) for s in SEAMS)
        if classic:
            # Three rolls across the knee.
            for middle in (0.472, 0.528, 0.584):
                up += 0.017 * math.sqrt(max(1 - ((z - middle) / 0.0275) ** 2, 0))
            return up
        for at in breaks:
            up += groove(z, at, 0.010)
        # The middle panel of the shin stands out a little.
        return up + 0.004 * max(0, min(1, (min(a - edges[0], edges[1] - a) - 0.020) / 0.006)) * (SEAMS[0] < z < SEAMS[1])

    parts = [cushion(on_pad, edges, (low, high), thick, 0.011, FACE, face, 0.020, SEAMS + tuple(breaks) + ((0.445, 0.500, 0.556, 0.611) if classic else ()))]
    lift = 0.022 if classic else 0.010
    ends = [low] + breaks + [high]
    for k in range(len(ends) - 1):
        span = (ends[k] + (0.0015 if k else 0), ends[k + 1] - (0.0015 if k < len(ends) - 2 else 0))
        for sides in ([(0.089, 0.140), (-0.140, -0.089)] if classic else [(0.081, 0.140)]):
            raised = lambda a, z, depth: on_pad(a, z, depth - lift)
            parts.append(cushion(raised, sides, span, lambda z: thick(z) + lift, 0.022 if classic else 0.012, ROLL, step=0.022))

    # The knee lands on a stack of blocks on the inside.
    for k, (inner, outer) in enumerate(((-0.142, -0.117), (-0.116, -0.094))):
        block = lambda a, z, depth, x=MIDDLE + inner: vec(x + depth, a, z)
        parts.append(cushion(block, (-0.115, 0.040 - 0.012 * k), (0.462, 0.618), outer - inner, 0.008, INSIDE, step=0.02, back=INSIDE))
    # Wings wrap round the calf.
    for start, end, side in ((58, 152, -1), (62, 122, 1)):
        def wing(a, z, depth):
            angle, r = math.radians(start) + a / 0.118, 0.122 - 0.06 * max(0.36 - z, 0) - depth
            return vec(0.121 + side * math.sin(angle) * r, -0.006 - math.cos(angle) * r * 1.06, z)
        parts.append(cushion(wing, (0, math.radians(end - start) * 0.118), (0.268, 0.452), 0.014, 0.006, INSIDE, step=0.014, back=INSIDE))

    straps = []
    for z, start, end, r in ((0.300, 78, 282, 0.121), (0.405, 78, 282, 0.127)):
        rings = []
        for angle in np.radians(np.linspace(start, end, 15)):
            out = vec(math.sin(angle), -math.cos(angle), 0)
            rings.append(ring(vec(0.121, -0.006, z) + out * vec(r, r * 1.08, 0), 0.0135, 0.0018, 5.0, (0, 0, 1), out))
        straps.append(loft(rings, 12, 2))
        out = unit(vec(math.sin(math.radians(100)), -math.cos(math.radians(100)), 0))
        at, along = vec(0.121, -0.006, z) + out * vec(r + 0.003, r * 1.08 + 0.003, 0), vec(-out[1], out[0], 0)
        square = [at + along * i * 0.013 + vec(0, 0, j * 0.017) for i, j in ((1, 1), (1, -1), (-1, -1), (-1, 1), (1, 1))]
        straps.append(tube(square, [0.0024] * 5, 6, 1))
    ties = [tube([on_pad(s * 0.022, 0.092, 0.030), vec(MIDDLE + s * 0.016, -0.225, 0.082), vec(MIDDLE - s * 0.006, -0.170, 0.092)], [0.0032] * 3, 6, 4) for s in (1, -1)]
    return joined(parts), merge(straps), merge(ties)


# The blocker is in hand space: x to the thumb, y out from the wrist and z the back of the hand. Its board leans from the
# stick towards the forearm.
UPWARDS = unit(vec(0.97, -0.24, 0))
SIDEWAYS = unit(vec(0.24, 0.97, 0))
HAND = vec(0.034, 0.058, 0.112)


def blocker():
    """Returns the stuffed panels, and the cuff round the wrist."""
    def board(a, along, depth):
        bend = 1.5 * max(abs(along) - 0.085, 0) ** 2 + 0.5 * a * a
        return HAND + SIDEWAYS * a + UPWARDS * along - vec(0, 0, depth + bend)

    def face(a, along):
        from_edge = min(0.100 - abs(a), 0.188 - abs(along))
        return -0.004 * math.exp(-((from_edge - 0.019) / 0.003) ** 2)

    parts = [cushion(board, (-0.100, 0.100), (-0.188, 0.188), 0.028, 0.008, BOARD, face, 0.012, back=BOARD_SIDE)]
    # The side board covers the fingers, and a roll the thumb.
    side = lambda a, along, depth: board(0.100 - depth, along, a)
    parts.append(cushion(side, (0.020, 0.112), (-0.135, 0.120), 0.017, 0.007, BOARD_SIDE, step=0.02, back=BOARD_SIDE))
    under = lambda a, along, depth: board(a, along, 0.026 + depth)
    for low, high in ((0.098, 0.128), (0.130, 0.160)):
        parts.append(cushion(under, (-0.040, 0.080), (low, high), 0.030, 0.012, BOARD_SIDE, step=0.02, back=BOARD_SIDE))
    flat = lambda y, rx, rz: ring((0, y, 0.006), rx, rz, 2.5, (1, 0, 0), (0, 0, -1))
    cuff = loft([flat(-0.118, 0.082, 0.070), flat(-0.108, 0.088, 0.076), flat(-0.070, 0.080, 0.067), flat(-0.020, 0.066, 0.054), flat(0.015, 0.058, 0.046)], 32, 4)
    return joined(parts), cuff
