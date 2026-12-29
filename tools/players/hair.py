"""Makes the hairstyles that are longer than stubble. Everyone's head has the same shape above the hairline (see heads.py),
so each style fits all of them.

A style is made of locks: ribbons with strands painted on them, laid over the scalp by a comb, which is a function that says
which way hair goes at a point. Short and tightly curled hair is not in the model at all: the game stacks
see-through copies of the skin, and fuzz.gdshader decides where a hair passes through each of them.

Points are in the space the figures are modelled in, see body.py: x to the player's left, y to his back, z up.
"""
import math
import os

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from shapes import smoothstep, vec

CROWN = vec(0.012, 0.055, 1.866)
# Different locks in the picture, side by side. The last one is thin, for loose hairs and the edge of the hairline.
LOCKS = 4


def hairline(p):
    """How far above the hairline each point is, in metres. Below 0 is bare skin."""
    around = np.degrees(np.arctan2(np.abs(p[:, 0]), -(p[:, 1] + 0.008)))
    # Forehead, round the corners to the temples, sideburns in front of the ears, over the ears and down to the nape.
    edge = np.interp(around, [0, 14, 28, 38, 46, 54, 62, 70, 76, 81, 87, 100, 110, 122, 145, 180],
                     [1.8310, 1.8320, 1.8330, 1.8280, 1.8180, 1.8040, 1.7870, 1.7640, 1.7480, 1.7560, 1.7860, 1.7880, 1.7600, 1.7300, 1.6960, 1.6880])
    return p[:, 2] - edge


def helmet_edge(p):
    """The lower edge of a skater's helmet at each point, as in body.py."""
    a = np.degrees(np.arctan2(np.abs(p[:, 0]), -(p[:, 1] - 0.010)))
    return 1.808 - 0.062 * smoothstep(46, 72, a) + 0.022 * smoothstep(80, 100, a) - 0.052 * smoothstep(112, 150, a)


class Scalp:
    """The skin of the head to grow hair on: points and four-sided faces."""

    def __init__(self, points, faces):
        self.points, self.faces = points, faces
        # Hair passes over the ears, not along every fold of them.
        self.tree = BVHTree.FromPolygons([tuple(p) for p in points], [f for f in faces if not _is_ear(points[list(f)])])
        self.above = hairline(points)

    def nearest(self, point):
        spot, normal, _, _ = self.tree.find_nearest(Vector(point))
        return np.array(spot), np.array(normal)

    def roots(self, count, rng):
        """Points spread evenly over the scalp, from just below the hairline: of eight tries, the one furthest from the others."""
        spots = self._spots(count * 8, rng).reshape(count, 8, 3)
        chosen = np.empty((count, 3))
        chosen[0] = spots[0, 0]
        for i in range(1, count):
            away = ((spots[i][:, None] - chosen[None, :i]) ** 2).sum(axis=2).min(axis=1)
            chosen[i] = spots[i, np.argmax(away)]
        return chosen

    def _spots(self, count, rng):
        corners = [(f[0], f[i], f[i + 1]) for f in self.faces for i in range(1, len(f) - 1) if self.above[list(f)].min() > -0.004 and not _is_ear(self.points[list(f)])]
        a, b, c = [self.points[[t[i] for t in corners]] for i in range(3)]
        area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
        # Thicker along the front, where gaps would show.
        area *= 1 + 0.9 * smoothstep(0.03, 0.0, hairline((a + b + c) / 3))
        pick = rng.choice(len(corners), count, p=area / area.sum())
        u, v = np.sqrt(rng.random(count)), rng.random(count)
        return a[pick] * (1 - u)[:, None] + b[pick] * (u * (1 - v))[:, None] + c[pick] * (u * v)[:, None]


def _is_ear(p):
    middle = p.mean(axis=0)
    return 0.0755 < abs(middle[0]) and -0.018 < middle[1] < 0.032 and 1.71 < middle[2] < 1.797


def on_top(p):
    """1 on top of the head and 0 on the sides and back."""
    return float(smoothstep(1.800, 1.846, p[2]) * smoothstep(0.110, 0.065, p[1] + 0.4 * max(1.84 - p[2], 0)))


def at_front(p):
    return float(smoothstep(-0.035, -0.085, p[1]))


def from_crown(p):
    away = p - CROWN
    away[2] *= 0.6
    return away / max(np.linalg.norm(away), 1e-6)


def behind_ears(p, way):
    """Turns hair at the temples back, over and behind the ear."""
    share = float(smoothstep(0.020, -0.020, p[1]) * smoothstep(1.845, 1.800, p[2]))
    return way * (1 - share) + vec(0.12 * min(max(p[0] / 0.045, -1), 1), 1.0, -0.12) * share


# Each style gives, for a spot on the head: which way the hair goes, how long it is, and how far it stands off the head.

def comb_short(p, rng):
    top, front = on_top(p), at_front(p)
    way = from_crown(p) + vec(0.70, 0.15, 0.55) * front * top + vec(0, 0.15, -0.75) * (1 - top)
    return way, 0.018 + 0.016 * top, 0.0024 + 0.0100 * top


def comb_messy(p, rng):
    top, front = on_top(p), at_front(p)
    swirl = vec(math.sin(p[1] * 70 + p[0] * 40), math.cos(p[0] * 65), 0.2 * math.sin(p[0] * 90 + p[1] * 50))
    way = from_crown(p) + swirl * 0.75 + vec(0.35, -0.35, 0.10) * front * top + vec(0, 0.20, -0.85) * (1 - top)
    return way, 0.022 + 0.030 * top, 0.0035 + 0.0145 * top


def comb_spiky(p, rng):
    top, front = on_top(p), at_front(p)
    way = from_crown(p) * 0.35 + vec(0.15 * np.sign(p[0]), -0.25 + 0.55 * front, 0.4) * top + vec(0, 0.15, -0.8) * (1 - top)
    return way, 0.017 + 0.009 * top, 0.0024 + 0.0215 * top


def comb_side(p, rng):
    # Parted above the left eye.
    top, part = on_top(p), 0.036
    if p[0] > part or top < 0.25:
        way = vec(0.45 * np.sign(p[0]), 0.60, -0.9)
        return way, 0.029 + 0.006 * top, 0.0030 + 0.004 * top
    return vec(-1.0, 0.50, 0.10), 0.062, 0.0050 + 0.0130 * float(smoothstep(part, part - 0.034, p[0]))


def comb_back(p, rng):
    top = on_top(p)
    way = behind_ears(p, vec(0.12 * p[0] / 0.07 + 0.14 * math.sin(p[0] * 120 + p[1] * 30), 1.0, 0.25 * top - 0.45 * (1 - top)))
    return way, 0.032 + 0.045 * top, 0.0035 + 0.0140 * top * float(smoothstep(0.08, -0.05, p[1]))


def comb_slick(p, rng):
    top = on_top(p)
    way = behind_ears(p, vec(0.18 * p[0] / 0.07, 1.0, -0.40 * (1 - top)))
    return way, 0.050 + 0.040 * top, 0.0032 + 0.0050 * top


def comb_curly(p, rng):
    top = on_top(p)
    way = from_crown(p) + rng.normal(0, 0.5, 3) + vec(0, 0, -0.35) * (1 - top)
    return way, 0.018 + 0.024 * top, 0.0045 + 0.0125 * top


def comb_flow(p, rng):
    """Swept back over the ears and flicking out at the nape: what curls out from under a helmet."""
    top = on_top(p)
    # It turns to the sides little by little, or it would split into two halves on top.
    side = min(max((p[0] - 0.008) / 0.045, -1), 1)
    low = float(smoothstep(1.760, 1.715, p[2]))
    back = vec(0.42 * side, 1.0, 0.05)
    down = behind_ears(p, vec(0.25 * side * low, 0.65, -1.0))
    return back * (0.25 + top) + down * (1 - top), 0.072 + 0.055 * float(smoothstep(-0.09, 0.05, p[1])), 0.0055 + 0.0105 * top + 0.0110 * low


def comb_long(p, rng):
    top = on_top(p)
    side = min(max((p[0] - 0.010) / 0.040, -1), 1)
    back = vec(0.55 * side, 0.85, -0.15)
    down = behind_ears(p, vec(0.02 * side, 0.30, -1.0))
    return back * (0.30 + top) + down * (1 - top), 0.115 + 0.090 * float(smoothstep(-0.09, 0.05, p[1])), 0.0075 + 0.0085 * top


RIBBONS = {
    # comb, number of locks, pieces in each, width, how far locks sway, size of curls
    "short": (comb_short, 4600, 3, 0.0044, 0.22, 0.0),
    "messy": (comb_messy, 2700, 5, 0.0054, 0.30, 0.0),
    "spiky": (comb_spiky, 3300, 3, 0.0043, 0.17, 0.0),
    "side_part": (comb_side, 2700, 4, 0.0056, 0.11, 0.0),
    "swept_back": (comb_back, 2700, 5, 0.0056, 0.11, 0.0),
    "slicked_back": (comb_slick, 2300, 5, 0.0060, 0.05, 0.0),
    "curly": (comb_curly, 1700, 7, 0.0055, 0.30, 0.0044),
    "flow": (comb_flow, 2400, 7, 0.0062, 0.12, 0.0),
    "long": (comb_long, 2200, 9, 0.0066, 0.09, 0.0),
}
# Locks that curl a little towards the end: how much, and how long one wave is.
WAVES = {"messy": (0.0030, 0.055), "flow": (0.0034, 0.075), "long": (0.0042, 0.095), "swept_back": (0.0014, 0.070)}


def ribbon(scalp, style, seed):
    """Returns points, faces, picture spots, (shade, luck, place above the hairline), roots and the way each point faces."""
    comb, count, pieces, width, sway, curl = RIBBONS[style]
    wave, wave_length = WAVES.get(style, (0.0, 1.0))
    rng = np.random.default_rng(seed)
    points, faces, spots, tones, origins, facing, highs = [], [], [], [], [], [], []
    for number, root in enumerate(scalp.roots(count, rng)):
        above = float(hairline(root[None])[0])
        spot, normal = scalp.nearest(root)
        way, length, lift = comb(root, rng)
        if style not in ("long", "flow"):
            # Cut short at the back of the neck.
            length *= 0.35 + 0.65 * float(smoothstep(1.700, 1.745, root[2]))
        # Shorter and flatter towards the hairline, so that it fades out instead of ending in an edge.
        edge = float(smoothstep(0.0, 0.022, above))
        # One in twelve is a loose lock that lies on the outside.
        loose = number % 12 == 0
        length *= rng.uniform(0.70, 1.12) * (0.55 + 0.45 * edge)
        lift *= (rng.uniform(1.05, 1.25) if loose else rng.uniform(0.25, 1.05)) * (0.30 + 0.70 * edge)
        lean = rng.normal(0, sway * (1.7 if loose else 1.0), 3)
        thin = loose or above < (0.010 if style in ("short", "messy", "spiky") else 0.006)
        luck, lock, turn, spin = rng.random(), LOCKS - 1 if thin else rng.integers(LOCKS - 1), rng.random() * math.tau, rng.choice([-1, 1])
        mirrored = rng.random() < 0.5
        start = len(points)
        previous = None
        for k in range(pieces + 1):
            t = k / pieces
            if k:
                now, _, _ = comb(spot, rng) if style != "curly" else (way, 0, 0)
                way = 0.45 * way + 0.55 * now
            # Long hair leaves the head behind the ears and hangs from there.
            hanging = k > 0 and style in ("long", "flow") and spot[2] < 1.752 and spot[1] > -0.030
            if hanging:
                out = vec(spot[0], spot[1] - 0.012, 0)
                out /= max(np.linalg.norm(out), 1e-6)
                # It spreads out over the collar and shoulders, and flow turns up at the ends.
                way = vec(0, 0.05, -1) + out * ((0.10 if style == "long" else 0.45 * t) + 0.5 * float(smoothstep(1.665, 1.630, spot[2]))) + lean * 0.5
                spot = spot + way / max(np.linalg.norm(way), 0.35) * length / pieces * (0.08 + 0.92 * float(smoothstep(1.618, 1.645, spot[2])))
                normal = out
            flat = way + lean - normal * np.dot(way + lean, normal)
            flat /= max(np.linalg.norm(flat), 1e-6)
            if k and not hanging:
                spot, normal = scalp.nearest(spot + flat * length / pieces)
            rise = math.sin(min(t / 0.45, 1.0) * math.pi / 2) - (0.05 if style == "spiky" else 0.45) * max(t - 0.45, 0)
            # Never quite down on the skin, or it shows through between the locks.
            height = lift * rise - 0.0010 * (1 - t) + 0.0016 * min(t * 3, 1.0)
            if style == "spiky":
                height = lift * t - 0.0010 * (1 - t)
            p = spot + normal * height
            side = np.cross(flat, normal)
            if curl:
                angle = turn + spin * t * length / 0.0042 * 0.55
                p = p + (side * math.cos(angle) + normal * (0.6 + math.sin(angle))) * curl * min(t * 3, 1.0)
            if wave:
                angle = turn + t * length / wave_length * math.tau
                p = p + (side * math.cos(angle) + normal * 0.5 * (1 + math.sin(angle))) * wave * smoothstep(0.1, 0.6, t)
            if hanging and p[2] < 1.668:
                # Outside the collar.
                reach = math.hypot(p[0], p[1] - 0.012)
                p[:2] = vec(0, 0.012, 0)[:2] + (p[:2] - vec(0, 0.012, 0)[:2]) * max((0.086 + 0.5 * max(1.640 - p[2], 0)) / max(reach, 1e-6), 1.0)
            if previous is not None and np.linalg.norm(p - previous) < 1e-5:
                p = p + flat * 1e-4
            previous = p
            half = 0.5 * width * (0.62 + 0.45 * math.sin(math.pi * min(t + 0.25, 1.0)))
            for s in (-1, 1):
                points.append(p + side * s * half - normal * half * 0.18)
                spots.append(((lock + 0.5 + 0.5 * (-s if mirrored else s)) / LOCKS, 1 - t))
                # Hair is darker deep down, where less light gets.
                tones.append((0.36 + 0.64 * min(max(height, 0) / 0.010, 1.0) * (0.55 + 0.45 * t) + (0.20 if thin else 0.0), luck, above))
                origins.append(root)
                # Light falls on the hair as a whole, with each lock a little rounded.
                facing.append(normal + side * s * 0.22 + flat * 0.22 * t)
        # Nothing grows through the ears.
        lock_points = np.array(points[start:])
        if (((np.abs(lock_points[:, 0]) > 0.0735) & (lock_points[:, 1] > -0.011) & (lock_points[:, 1] < 0.028) & (lock_points[:, 2] > 1.712) & (lock_points[:, 2] < 1.773)).any() or ((lock_points[:, 1] < -0.030) & (lock_points[:, 2] < 1.720)).any()):
            for values in (points, spots, tones, origins, facing):
                del values[start:]
            continue
        highs.append(lift)
        for k in range(pieces):
            a = start + 2 * k
            faces.append((a, a + 1, a + 3, a + 2))
    points = np.array(points)
    # The outside of every ribbon faces out.
    a, b, c = [points[[f[i] for f in faces]] for i in range(3)]
    outward = np.einsum("ij,ij->i", np.cross(b - a, c - a), a - vec(0, 0.010, 1.790)) > 0
    faces = [f if out else f[::-1] for f, out in zip(faces, outward)]
    # The lowest locks first, because the game draws them in this order.
    heights = np.array(highs)
    faces = [faces[i] for i in np.argsort(np.repeat(heights, pieces), kind="stable")]
    facing = np.array(facing)
    facing /= np.maximum(np.linalg.norm(facing, axis=1, keepdims=True), 1e-6)
    return points, faces, np.array(spots), np.clip(np.array(tones), [0, 0, -1], [1, 1, 1]), np.array(origins), facing


def under_helmet(points, faces, squash):
    """The part of a hairstyle that shows with a helmet on. Returns the points, moved to fit, and the faces that are left."""
    high = points[:, 2] - helmet_edge(points)
    moved = squash(points)
    share = smoothstep(-0.006, 0.004, high)[:, None]
    return points * (1 - share) + moved * share, [f for f in faces if high[list(f)].min() < 0.010]


def strands(folder):
    """Draws the locks of hair used on the ribbons: strand by strand, running together towards the tips."""
    import bpy
    rng = np.random.default_rng(4)
    height, wide = 512, 256
    down = np.linspace(0, 1, height)[:, None]
    across = np.arange(wide)[None, :] + 0.5
    picture = np.zeros((height, wide * LOCKS, 4), dtype=np.float32)
    for lock in range(LOCKS):
        thin = lock == LOCKS - 1
        color, alpha = np.full((height, wide), 0.5), np.zeros((height, wide))
        # Strands run together into a few tips.
        tips = np.linspace(0.18, 0.82, 4) + rng.uniform(-0.05, 0.05, 4)
        ends = rng.uniform(0.78, 1.0, 4)
        for _ in range(14 if thin else 60):
            start = rng.uniform(0.06, 0.94)
            tip = int(np.argmin(np.abs(tips - start - rng.normal(0, 0.10))))
            pull = rng.uniform(0.35, 0.85)
            # They start at different heights, or the roots would show as a row.
            begin = rng.uniform(0.0, 0.22)
            bend = rng.uniform(0.0, 0.020) * np.sin(down * rng.uniform(3, 8) + rng.uniform(0, 6))
            middle = (start + (tips[tip] - start) * pull * down ** 1.6 + bend * down) * wide
            end = ends[tip] * rng.uniform(0.72, 1.0)
            half = rng.uniform(1.0, 2.6) * np.clip((end - down) / 0.45, 0, 1) ** 0.7
            cover = np.clip(half - np.abs(across - middle) + 0.5, 0, 1) * np.clip((down - begin) / 0.03, 0, 1)
            # The light catches the middle of a strand.
            tone = rng.uniform(0.30, 0.68) + 0.10 * np.clip(1 - np.abs(across - middle) / np.maximum(half, 0.5), 0, 1)
            color = color * (1 - cover) + tone * cover
            alpha = np.maximum(alpha, cover)
        picture[:, lock * wide:(lock + 1) * wide, :3] = color[..., None]
        picture[:, lock * wide:(lock + 1) * wide, 3] = alpha
    image = bpy.data.images.new("strands", wide * LOCKS, height, alpha=True)
    image.alpha_mode = "CHANNEL_PACKED"
    image.pixels.foreach_set(np.ascontiguousarray(picture[::-1]).ravel())
    image.file_format = "PNG"
    path = os.path.join(folder, "strands.png")
    image.filepath_raw = path
    image.save()
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w", newline="\n") as file:
            file.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\nmipmaps/generate=true\n')