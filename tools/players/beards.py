"""Makes the hair of beards and moustaches: small cards with a few coarse hairs painted on them, rooted all over the part of
the face where a beard grows. match/beard.gdshader cuts them to the length and shape of each kind of beard.

Every point of a card holds on to three points of the skin, so the game can move it along with any face and expression.
Points are in the space the figures are modelled in, see body.py: x to the player's left, y to his back, z up.
"""
import math
import os

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import body
import heads
from shapes import smoothstep, vec

# Different cards in the picture, side by side: thick ones first, and the last one has only a few loose hairs.
CARDS = 4
MOUTH = 1.6940
# Name: number of cards, pieces in each, width, and how long hair is on the cheek, along the jaw, on the chin, under the
# nose and on the neck, all in metres.
SETS = {
    "short": (6400, 3, 0.0044, (0.0065, 0.0085, 0.0105, 0.0095, 0.0050)),
    "long": (5200, 5, 0.0056, (0.0110, 0.0190, 0.0270, 0.0135, 0.0110)),
}


def lip_edge(x):
    """How far the upper lip reaches above the line of the mouth."""
    return 0.0084 * max(1 - (abs(x) / 0.0262) ** 2, 0) ** 0.62


def comb(p, normal, lengths):
    """Which way a beard grows at a point, how long it is there and how steeply it stands up."""
    side, sign = abs(p[0]), math.copysign(1, p[0])
    cheek, jaw, chin, lip, neck = lengths
    is_lip = float(smoothstep(0.036, 0.030, side) * smoothstep(MOUTH - 0.001, MOUTH + 0.003, p[2]) * smoothstep(-0.070, -0.080, p[1]))
    low = float(smoothstep(1.704, 1.678, p[2]))
    is_chin = float(smoothstep(0.034, 0.014, side) * smoothstep(1.684, 1.668, p[2]) * smoothstep(-0.050, -0.075, p[1]))
    under = float(smoothstep(-0.25, -0.75, normal[2]))
    # Down and a little forward on the cheeks, forward on the chin, and forward and down from the neck.
    way = vec(-3.0 * p[0], -0.40 + 0.25 * low, -1.0)
    way = way * (1 - is_chin) + vec(-5.0 * p[0], -0.42, -1.0) * is_chin
    way = way * (1 - under) + vec(-2.0 * p[0], -0.75, -0.75) * under
    # From under the nose out to both sides, turning down round the corners of the mouth.
    out = float(smoothstep(0.0, 0.007, side) * smoothstep(0.034, 0.021, side))
    way = way * (1 - is_lip) + vec(sign * (0.10 + 1.05 * out), 0.0, -0.80) * is_lip
    length = cheek + (jaw - cheek) * low
    length += (chin - length) * is_chin
    is_neck = float(smoothstep(1.655, 1.636, p[2]) * smoothstep(-0.085, -0.055, p[1]))
    length += (neck - length) * is_neck
    # Hair right under the lower lip is short.
    tuft = float(smoothstep(1.674, 1.684, p[2]) * smoothstep(0.028, 0.020, side) * (p[2] < MOUTH))
    length += (min(chin, 0.0080) - length) * tuft * (1 - is_lip)
    # On the lip only as long as it takes to hang a little over the edge.
    reach = max(p[2] - (MOUTH + lip_edge(p[0]) - 0.0030), 0.0035) * (1.15 + 0.9 * out)
    length += (min(lip, reach if side < 0.024 else lip) - length) * is_lip
    return way / np.linalg.norm(way), length, 0.55 + 0.20 * is_chin - 0.15 * is_lip


def noise(p, size, seed):
    """Something between -1 and 1 that changes slowly over the face."""
    q = np.asarray(p) / size + seed * 7.3
    return (math.sin(q[0] * 2.1 + 1.7 * math.sin(q[2] * 1.3)) + math.sin(q[2] * 2.7 + 1.3 * math.sin(q[1] * 1.9 + q[0])) + math.sin(q[1] * 2.3 + q[2])) / 3


class Face:
    """The skin to grow on. points are in the order in which they are in the model."""

    def __init__(self, points, normals, polygons, growth):
        self.points, self.normals, self.growth = points, normals, growth
        self.triangles = np.array([(f[0], f[i], f[i + 1]) for f in polygons for i in range(1, len(f) - 1)])
        middle = points[self.triangles].mean(axis=1)
        # Not the inside of the mouth.
        a, b, c = [points[self.triangles[:, i]] for i in range(3)]
        cross = np.cross(b - a, c - a)
        facing = np.einsum("ij,ij->i", cross, middle - vec(0, 0.0, 1.69))
        lips = (np.abs(middle[:, 0]) < 0.024) & (np.abs(middle[:, 2] - MOUTH) < 0.004)
        good = (np.linalg.norm(cross, axis=1) > 1e-9) & ~((facing < 0) & (np.abs(middle[:, 0]) < 0.03) & (middle[:, 2] > 1.66)) & ~lips
        self.triangles = self.triangles[good]
        self.areas = np.linalg.norm(cross[good], axis=1) / 2
        self.tree = BVHTree.FromPolygons([tuple(p) for p in points], [tuple(int(i) for i in t) for t in self.triangles])

    def nearest(self, p):
        """The nearest skin: the point, the way it faces, its three corners and their shares."""
        spot, _, number, _ = self.tree.find_nearest(Vector(p))
        corners = self.triangles[number]
        shares = self._shares(np.array(spot), corners)
        normal = shares @ self.normals[corners]
        return np.array(spot), normal / np.linalg.norm(normal), corners, shares

    def _shares(self, p, corners):
        a, b, c = self.points[corners]
        n = np.cross(b - a, c - a)
        size = n @ n
        shares = np.array([np.cross(c - b, p - b) @ n, np.cross(a - c, p - c) @ n, np.cross(b - a, p - a) @ n]) / size
        shares = np.clip(shares, 0, 1)
        return shares / shares.sum()

    def roots(self, count, rng):
        """Spots to grow from, evenly spread. Any number of them from the start are evenly spread too."""
        spots = self._spots(count * 10, rng).reshape(count, 10, 3)
        chosen = np.empty((count, 3))
        chosen[0] = spots[0, 0]
        for i in range(1, count):
            # Of ten tries, the one furthest from all others.
            away = ((spots[i][:, None] - chosen[None, :i]) ** 2).sum(axis=2).min(axis=1)
            chosen[i] = spots[i, np.argmax(away)]
        return chosen

    def _spots(self, count, rng):
        growth = self.growth[self.triangles].mean(axis=1)
        middle = self.points[self.triangles].mean(axis=1)
        weight = self.areas * (growth > 0.03) * (0.35 + 0.65 * growth)
        lip = (np.abs(middle[:, 0]) < 0.036) & (middle[:, 2] > MOUTH) & (middle[:, 1] < -0.075)
        weight *= np.where(lip, 2.4, 1.0)
        pick = rng.choice(len(weight), count, p=weight / weight.sum())
        u, v = np.sqrt(rng.random(count)), rng.random(count)
        a, b, c = [self.points[self.triangles[pick, i]] for i in range(3)]
        return a * (1 - u)[:, None] + b * (u * (1 - v))[:, None] + c * (u * v)[:, None]


# The chin strap's line on one side, as in body.py.
STRAP = np.array([(0.0885, -0.006, 1.758), (0.0765, -0.022, 1.722), (0.0590, -0.050, 1.676), (0.0320, -0.082, 1.6465), (0, -0.0935, 1.6420)])


def under_strap(p):
    """How much the chin strap or its cup presses on the beard: 0 from a centimetre away, 0.6 beside it and 1 right under it."""
    q = vec(abs(p[0]), p[1], p[2])
    away = 9.0
    for a, b in zip(STRAP[:-1], STRAP[1:]):
        t = np.clip((q - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
        away = min(away, np.linalg.norm(q - a - (b - a) * t))
    cup = np.linalg.norm((q - vec(0, -0.0930, 1.6440)) / vec(2.0, 1.0, 1.0))
    away = min(away, cup - 0.0045)
    return 1.0 if away < 0.0068 else 0.6 * float(smoothstep(0.0170, 0.0095, away))


def grow(face, name, seed):
    """All cards of one set. Returns points, faces and what each point knows, see build_heads.py."""
    count, pieces, width, lengths = SETS[name]
    rng = np.random.default_rng(seed + 60)
    points, faces, spots, origins, tones, holds, rises, shares_all = [], [], [], [], [], [], [], []
    for number, root in enumerate(face.roots(count, rng)):
        spot, normal, corners, shares = face.nearest(root)
        growth = float(shares @ face.growth[corners])
        way, length, stand = comb(spot, normal, lengths)
        edge = float(smoothstep(0.02, 0.50, growth))
        length *= rng.uniform(0.72, 1.18) * (0.50 + 0.50 * edge) * (1 + 0.22 * noise(spot, 0.012, 3))
        # Tufts lean together, and every card a little its own way.
        across = np.cross(way, normal)
        across /= max(np.linalg.norm(across), 1e-6)
        way = way + across * (0.34 * noise(spot, 0.010, 1) + rng.normal(0, 0.24)) + rng.normal(0, 0.10, 3)
        stand *= (0.45 + 0.55 * edge) * rng.uniform(0.35, 1.45)
        lock = CARDS - 1 if rng.random() < 0.35 - 0.25 * edge or growth < 0.12 else int(rng.integers(CARDS - 1))
        roll, luck, mirrored = rng.normal(0, 0.45), number / count, rng.random() < 0.5
        place = spot.copy()
        pressed = 0.0
        p = spot - normal * 0.0004
        hold = (spot, normal, corners, shares)
        start = len(points)
        under = float(smoothstep(-0.10, -0.80, normal[2]))
        for k in range(pieces + 1):
            t = k / pieces
            flat = way - normal * (way @ normal)
            flat /= max(np.linalg.norm(flat), 1e-6)
            # It leaves the skin at an angle and then bends down.
            lean = stand * (1 - 0.55 * t)
            step = flat * math.cos(lean) + normal * math.sin(lean) + vec(0, 0, -0.45 * t)
            step /= np.linalg.norm(step)
            if k:
                p = p + step * length / pieces
                found = face.nearest(p)
                # As long as it lies on the skin it goes along with what is under it.
                if np.linalg.norm(found[0] - hold[0]) < 1.8 * length / pieces and np.linalg.norm(p - found[0]) < 0.0075:
                    hold = found
                    normal = found[1]
                height = (p - hold[0]) @ hold[1]
                if height < 0.0007:
                    p = p + hold[1] * (0.0007 - height)
            side = np.cross(step, hold[1])
            side /= max(np.linalg.norm(side), 1e-6)
            side = side * math.cos(roll) + hold[1] * math.sin(roll) * min(t * 2, 1)
            half = 0.5 * width * (0.85 + 0.25 * t) * (0.7 + 0.3 * edge)
            # What goes under the strap stays there.
            pressed = max(under_strap(p), under_strap(np.array(face.tree.find_nearest(Vector(p))[0]))) if pressed < 1 else 1.0
            middle = body.proportioned(np.array(hold[0])[None])[0]
            for s in (-1, 1):
                q = body.proportioned((p + side * s * half)[None])[0]
                high = float((q - middle) @ hold[1])
                points.append(q - hold[1] * high)
                rises.append(high)
                spots.append(((lock + 0.5 + 0.5 * (-s if mirrored else s)) / CARDS, 1 - t))
                origins.append(place)
                # Dark deep inside, light outside.
                deep = 0.30 + 0.70 * min(t * 0.55 + max(high, 0) / (0.55 * length) * 0.55, 1.0)
                tones.append((deep * (1 - 0.30 * under), luck, growth, pressed))
                holds.append(hold[2])
                shares_all.append(hold[3])
        # A hair that goes under the strap is already bent down before it gets there.
        for i in range(len(tones) - 3, start - 1, -1):
            tones[i] = tones[i][:3] + (max(tones[i][3], 0.6 * tones[i + 2][3]),)
        for k in range(pieces):
            a = start + 2 * k
            faces.append((a, a + 1, a + 3, a + 2))
    return [np.array(v) for v in (points, spots, origins, tones, holds, shares_all, rises)] + [faces]


def whiskers(folder):
    """Draws the hairs on the cards: coarse, a little wavy, and each its own tone (red), luck (green) and round shape (blue)."""
    import bpy
    rng = np.random.default_rng(11)
    height, wide = 512, 256
    down = np.linspace(0, 1, height)[:, None]
    across = np.arange(wide)[None, :] + 0.5
    picture = np.zeros((height, wide * CARDS, 4), dtype=np.float32)
    for card in range(CARDS):
        color = np.full((height, wide, 3), 0.5)
        alpha = np.zeros((height, wide))
        for _ in range((20, 16, 12, 7)[card]):
            start, tip = rng.uniform(0.08, 0.92), rng.normal(0, 0.11)
            bend = rng.uniform(0.0, 0.045) * np.sin(down * rng.uniform(2.5, 8) + rng.uniform(0, 6))
            middle = np.clip(start + tip * down + bend * down, 0.02, 0.98) * wide
            # They start at different heights, or the roots of a card would show as a row.
            begin = rng.uniform(0.0, 0.42) if rng.random() < 0.8 else 0.0
            end = begin + (1 - begin) * rng.uniform(0.60, 1.0)
            half = rng.uniform(2.0, 3.9) * np.clip((end - down) / 0.35, 0, 1) ** 0.6 * np.clip((down - begin) / 0.05, 0, 1) ** 0.5
            offset = (across - middle) / np.maximum(half, 0.5)
            cover = np.clip(half - np.abs(across - middle) + 0.5, 0, 1) * (half > 0.05)
            tone, luck = rng.uniform(0.32, 0.78), rng.random()
            own = np.stack([tone + 0.14 * (1 - np.clip(np.abs(offset), 0, 1)), np.full_like(cover, luck), np.clip(0.5 + 0.5 * offset, 0, 1)], axis=2)
            color = color * (1 - cover[..., None]) + own * cover[..., None]
            alpha = np.maximum(alpha, cover)
        # Fill the gaps with the nearest hair's values, so that smaller copies of the picture don't mix in grey.
        filled = alpha > 0.5
        for shift in (1, 2, 4, 8, 16, 32, 64):
            for way in (shift, -shift):
                moved, there = np.roll(color, way, axis=1), np.roll(filled, way, axis=1)
                use = ~filled & there
                color[use] = moved[use]
                filled = filled | use
        picture[:, card * wide:(card + 1) * wide, :3] = color
        picture[:, card * wide:(card + 1) * wide, 3] = alpha
    image = bpy.data.images.new("whiskers", wide * CARDS, height, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "CHANNEL_PACKED"
    image.pixels.foreach_set(np.ascontiguousarray(picture[::-1]).ravel())
    image.file_format = "PNG"
    path = os.path.join(folder, "whiskers.png")
    image.filepath_raw = path
    image.save()
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w", newline="\n") as file:
            file.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\nmipmaps/generate=true\n')