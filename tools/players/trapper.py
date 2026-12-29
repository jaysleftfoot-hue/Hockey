"""The goalie's catching glove. Its outlines are laid out like a photo of the open palm, half a millimetre to the pixel:
across runs from the cuff to the fingertips, down from the thumb to the little finger, and out is towards the viewer in metres."""
import math

import numpy as np

from mathutils import Vector
from mathutils.bvhtree import BVHTree

from goalie_gear import CUFF, GLOVE_BACK, POCKET
from shapes import blob, capsule, fuse, loft, merge, ring, smoothstep, tube, unit, vec

PIXEL = 0.0005


def at(across, down, out):
    """A spot in the photo as a point in hand space (x to the thumb, y to the fingertips, z to the back of the hand)."""
    return vec((575 - down) * PIXEL, (across - 430) * PIXEL, -out)


def curve(points, t):
    """Smooth curve through points, evenly paced, for t from 0 to 1. Scalars or arrays."""
    points = np.array([at(*p) for p in points])
    last = len(points) - 1
    fine = []
    for x in np.linspace(0, last, last * 16 + 1):
        i = min(int(x), last - 1)
        f = x - i
        p0, p1, p2, p3 = points[max(i - 1, 0)], points[i], points[i + 1], points[min(i + 2, last)]
        fine.append(0.5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f ** 2 + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3))
    fine = np.array(fine)
    length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(fine, axis=0), axis=1))])
    return np.stack([np.interp(np.asarray(t) * length[-1], length, fine[:, k]) for k in range(3)], axis=-1)


# The rim of the palm, from the bottom of the hinge round to the fingertips.
RIM = [(440, 712, 0.060), (510, 748, 0.070), (610, 742, 0.078), (710, 688, 0.080), (800, 595, 0.080), (862, 505, 0.074), (876, 455, 0.060), (850, 416, 0.040)]
# Where the palm meets the net, from the hinge to the fingertips.
WEB_EDGE = [(515, 494, 0.040), (600, 510, 0.026), (700, 494, 0.022), (790, 455, 0.028), (850, 416, 0.040)]
# The edge of the cuff beside the net, up to the tip of the thumb.
THUMB_EDGE = [(515, 494, 0.040), (520, 420, 0.055), (548, 310, 0.064), (570, 225, 0.062), (562, 180, 0.050)]
# The wall round the pocket: its deep edge, which holds the net, and its front edge.
DEEP = [(568, 190, 0.030), (650, 165, 0.004), (735, 185, -0.012), (792, 290, -0.014), (836, 420, 0.012)]
FRONT = [(552, 166, 0.056), (590, 136, 0.067), (650, 117, 0.075), (745, 114, 0.080), (838, 168, 0.080), (888, 300, 0.080), (906, 420, 0.074), (884, 500, 0.056)]
BOARD = [(125, 280), (260, 268), (392, 252), (470, 186), (532, 152), (566, 176), (550, 292), (508, 440), (462, 560), (446, 706), (300, 732), (125, 746)]


def board_front(across):
    return 0.086 - 0.010 * np.clip((across - 125) / 400, 0, 1)


def palm(u, v):
    """u runs from the hinge to the fingertips and v from the rim to the net. The middle is cupped."""
    point = curve(RIM, u) * (1 - v) + curve(WEB_EDGE, u) * v
    point[2] += 0.030 * math.sin(math.pi * v) ** 0.8 * math.sin(math.pi * min(u + 0.12, 1.0)) ** 0.6
    return point


def net(s, t):
    """The hanging net. s runs from the thumb to the outside wall and t from the palm to the top."""
    left, right = curve(THUMB_EDGE, t), curve(DEEP, 1 - 0.72 * t)
    bottom, top = curve(WEB_EDGE, s), curve(DEEP, 0.28 * s)
    corners = [curve(WEB_EDGE, 0), curve(DEEP, 1), curve(DEEP, 0), curve(DEEP, 0.28)]
    flat = (1 - s) * left + s * right + (1 - t) * bottom + t * top
    flat = flat - ((1 - s) * (1 - t) * corners[0] + s * (1 - t) * corners[1] + (1 - s) * t * corners[2] + s * t * corners[3])
    flat[2] += 0.034 * math.sin(math.pi * s) * math.sin(math.pi * t)
    return flat


def sheet(grid, thickness, away):
    """A padded sheet from a grid of points on its front. away says which way it thickens at each point."""
    grid = np.array(grid)
    m, n = grid.shape[:2]
    normals = np.cross(np.gradient(grid, axis=0), np.gradient(grid, axis=1))
    normals /= np.maximum(np.linalg.norm(normals, axis=2, keepdims=True), 1e-12)
    normals *= np.where(np.sum(normals * away, axis=2, keepdims=True) < 0, -1, 1)
    # The sheet is fullest in the middle and pinched where its edges are sewn.
    edge = np.minimum.outer(np.minimum(np.arange(m), np.arange(m)[::-1]) / 3.0, np.ones(n))
    edge = np.minimum(edge, np.minimum(np.arange(n), np.arange(n)[::-1])[None, :] / 3.0)
    full = 0.45 + 0.55 * np.clip(edge, 0, 1)[:, :, None] ** 0.5
    verts = np.concatenate([grid.reshape(-1, 3), (grid + normals * thickness * full).reshape(-1, 3)])
    k, faces = m * n, []
    for i in range(m - 1):
        for j in range(n - 1):
            a, b, c, d = i * n + j, (i + 1) * n + j, (i + 1) * n + j + 1, i * n + j + 1
            faces += [(d, c, b, a), (k + a, k + b, k + c, k + d)]
    border = [i * n for i in range(m)] + [(m - 1) * n + j for j in range(1, n)] + [i * n + n - 1 for i in range(m - 2, -1, -1)] + [j for j in range(n - 2, 0, -1)]
    for a, b in zip(border, border[1:] + border[:1]):
        faces.append((a, b, k + b, k + a))
    return verts, faces


def outward(part, middle):
    """Turns the faces to point away from middle if they mostly do not."""
    verts, faces = part
    volume = 0.0
    for f in faces:
        for i in range(1, len(f) - 1):
            volume += np.dot(verts[f[0]] - middle, np.cross(verts[f[i]] - middle, verts[f[i + 1]] - middle))
    return part if volume > 0 else (verts, [tuple(reversed(f)) for f in faces])


def lacing(points, count, reach, inward):
    """Loops of white lace round a bound edge. inward says which way the leather lies."""
    loops = []
    for t in (np.arange(count) + 0.5) / count:
        middle, ahead = curve(points, t), unit(curve(points, min(t + 0.02, 1)) - curve(points, max(t - 0.02, 0)))
        side = unit(inward(t) - middle)
        side = unit(side - ahead * np.dot(side, ahead))
        up = np.cross(ahead, side)
        spots = []
        for a in np.linspace(0, 2 * math.pi, 13):
            spots.append(middle + side * (0.004 + reach * math.cos(a)) + up * 0.0098 * math.sin(a) + ahead * 0.0055 * math.cos(a))
        loops.append(tube(spots, [0.0021] * 13, 6, 1))
    return loops


def dashes(line, spacing=0.0048):
    """Stitches along a list of points."""
    line = np.array(line)
    length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    spot = lambda d: np.array([np.interp(d, length, line[:, k]) for k in range(3)])
    return [tube([spot(d), spot(d + spacing * 0.6)], [0.00065] * 2, 4, 1) for d in np.arange(0, length[-1] - spacing, spacing)]


class Back:
    """Lays panels, piping and straps over the back of the glove."""

    def __init__(self, part):
        self.tree = BVHTree.FromPolygons([tuple(v) for v in part[0]], part[1])

    def height(self, p):
        hit = self.tree.ray_cast(Vector((p[0], p[1], 0.3)), Vector((0, 0, -1)))[0]
        return (hit or self.tree.find_nearest(Vector((p[0], p[1], 0.03)))[0]).z

    def panel(self, edge, other, lift, m=36, n=14):
        """A padded panel between two edges, given as spots in the photo."""
        t = np.linspace(0, 1, m)
        a, b = (curve([(x, y, 0) for x, y in points], t) for points in (edge, other))
        grid = np.array([a + (b - a) * k for k in np.linspace(0, 1, n)]).transpose(1, 0, 2)
        z = np.array([[self.height(p) for p in row] for row in grid])
        for _ in range(3):
            padded = np.pad(z, 1, mode="edge")
            z = np.maximum(z, (padded[:-2, 1:-1] + padded[2:, 1:-1] + padded[1:-1, :-2] + padded[1:-1, 2:]) / 4)
        rise = np.minimum.outer(np.sin(math.pi * np.linspace(0.02, 0.98, m)) * 3, np.ones(n)) * np.sin(math.pi * np.linspace(0.04, 0.96, n))
        grid[:, :, 2] = z + 0.002 + lift * np.clip(rise, 0, 1) ** 0.6
        return outward(sheet(grid, 0.007, vec(0, 0, -1)), grid.mean(axis=(0, 1)) - vec(0, 0, 0.004))

    def line(self, points, lift, count=40):
        spots = curve([(x, y, 0) for x, y in points], np.linspace(0, 1, count))
        return [vec(p[0], p[1], self.height(p) + lift) for p in spots]

    def piping(self, points, radius=0.0032):
        return tube(self.line(points, 0.003), [radius] * 40, 8, 1, hint=(0, 0, 1))


# The padded roll outside the fingers, the woven panels beside it and the wrist strap, seen through the glove from the front.
ROLL = [(440, 716), (560, 722), (680, 672), (780, 582), (836, 500)], [(470, 668), (560, 664), (650, 622), (735, 548), (800, 480)]
FINGERS = [(474, 658), (560, 654), (646, 612), (730, 540), (788, 478)], [(506, 575), (580, 566), (650, 546), (715, 510), (774, 468)]
KNUCKLES = [(376, 700), (370, 600), (382, 490)], [(456, 676), (490, 580), (524, 500)]
STRAP = [(286, 712), (282, 600), (296, 476)], [(350, 712), (346, 600), (354, 476)]
TAB = [(292, 566), (292, 520), (300, 480)], [(342, 566), (342, 520), (350, 480)]


def trapper():
    """Returns (leather, coloured graphics, black bindings, white laces, black woven panels) in hand space, and the panel of
    every point of the leather for goalie_gear.gdshader."""
    # The flat board over the wrist and thumb, in one piece.
    n = len(BOARD)
    verts = np.array([at(x, y, board_front(x)) for x, y in BOARD] + [at(x, y, board_front(x) - 0.030) for x, y in BOARD])
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    board = fuse([outward((verts, faces), verts.mean(axis=0))], 0.0045, 5, 0.35)
    # The padded back of the hand, the thumb and the finger stalls.
    flat = lambda across, down, z, rx, rz: ring(at(across, down, -z), rx, rz, 2.5, (1, 0, 0), (0, 0, 1))
    back = [loft([flat(150, 598, 0.004, 0.058, 0.038), flat(250, 598, 0.005, 0.060, 0.039), flat(350, 598, 0.008, 0.068, 0.040), flat(450, 600, 0.013, 0.070, 0.036),
                  flat(580, 598, 0.013, 0.060, 0.022), flat(690, 570, 0.006, 0.045, 0.012)], 36, 6), capsule((0.040, 0.020, 0.002), (0.172, 0.048, -0.040), 0.034, 0.020)]
    hand = []
    for u in np.linspace(0, 1, 30):
        # Fuller over the knuckles, with a ridge for each finger.
        hand.append([palm(u, v) + vec(0, 0, 0.004 + (0.030 * math.sin(math.pi * v) ** 0.6 + 0.004 * abs(math.sin(4 * math.pi * v))) * math.sin(math.pi * min(u * 0.9 + 0.12, 1)) ** 0.6)
                     for v in np.linspace(0.03, 0.97, 33)])
    back = fuse(back + [outward(sheet(hand, 0.016, vec(0, 0, 1)), np.mean(hand, axis=(0, 1)) + vec(0, 0, 0.008))], 0.005, 3, 0.4)

    over = Back(back)
    roll = over.panel(*ROLL, 0.013)
    strap = over.panel(*STRAP, 0.005)
    woven = [over.panel(*FINGERS, 0.004), over.panel(*KNUCKLES, 0.004)]
    tab = Back(merge([back, strap])).panel(*TAB, 0.004, 20)
    # The padded cuff flares out round the wrist.
    cuff = loft([flat(128, 598, 0.004, 0.073, 0.052), flat(136, 598, 0.004, 0.080, 0.059), flat(165, 598, 0.004, 0.075, 0.054), flat(215, 598, 0.004, 0.066, 0.045), flat(262, 598, 0.004, 0.056, 0.034)], 40, 6)

    # The palm tucks under the board at the hinge.
    cup = [[palm(0, v) + vec(0, -k * 0.024, k * 0.006) for v in np.linspace(0, 1, 18)] for k in (1.0, 0.5)]
    cup = sheet(cup + [[palm(u, v) for v in np.linspace(0, 1, 18)] for u in np.linspace(0, 1, 40)], 0.011, vec(0, 0, 1))
    cup = outward(cup, cup[0].mean(axis=0))
    wall, sides = [], []
    for t in np.linspace(0, 1, 40):
        deep, front = curve(DEEP, t), curve(FRONT, t)
        away = unit((front - at(690, 330, 0)) * vec(1, 1, 0))
        sides.append([away] * 12)
        wall.append([deep + (front - deep) * k + away * 0.012 * math.sin(math.pi * k) for k in np.linspace(0, 1, 12)])
    wall = outward(sheet(wall, 0.014, np.array(sides)), at(690, 330, 0))
    lip = tube([curve(FRONT, t) for t in np.linspace(0, 1, 26)], [0.0085] * 26, 12, 2, hint=(0, 0, 1))
    leather = [board, back, cup, wall, lip, roll, strap, cuff]
    zones = np.concatenate([[zone] * len(part[0]) for part, zone in zip(leather, (CUFF, GLOVE_BACK, POCKET, POCKET, GLOVE_BACK, GLOVE_BACK, GLOVE_BACK, GLOVE_BACK))])

    along = np.linspace(0, 1, 30)
    black = [tube([curve(points, t) for t in along], [0.0078] * 30, 10, 1, hint=(0, 0, 1)) for points in (RIM, WEB_EDGE, THUMB_EDGE)]
    black.append(tube([curve(DEEP, t) for t in along], [0.0055] * 30, 8, 1, hint=(0, 0, 1)))
    # The bound edge of the cuff and the strap behind it.
    black.append(tube([at(126, y, 0.071) for y in np.linspace(284, 742, 8)], [0.012] * 8, 12, 2, flat=0.55, hint=(0, 1, 0)))
    black.append(blob(at(372, 768, 0.026), (0.014, 0.062, 0.010), 3.0))
    black += [over.piping(edge) for edge in (ROLL[0], ROLL[1], FINGERS[1], *KNUCKLES, *STRAP)]
    black.append(tube([at(129, 598, -0.004) + vec(0.078 * math.copysign(abs(math.cos(a)) ** 0.8, math.cos(a)), 0, 0.057 * math.copysign(abs(math.sin(a)) ** 0.8, math.sin(a))) for a in np.linspace(0, 2 * math.pi, 41)], [0.0045] * 41, 8, 1))
    # Straps behind the net.
    for s in (0.20, 0.48, 0.76):
        points = [net(s + 0.05 * math.sin(math.pi * t), t) + vec(0, 0, 0.007 * math.sin(math.pi * t)) for t in np.linspace(0, 0.95, 14)]
        black.append(tube(points, [0.0085] * 14, 10, 1, flat=0.35, hint=(0, 0, 1)))

    # Each lace leans one way and then the other, meeting its neighbours to make six-sided holes.
    white, across, rows = [], 7, 8
    for i in range(across):
        points = [net((i + 0.5) / across, 0.0)]
        for j in range(rows):
            s = (i + 0.5 + (0.41 if (i + j) % 2 else -0.41)) / across
            points += [net(np.clip(s, 0.01, 0.99), (j + 0.28) / rows), net(np.clip(s, 0.01, 0.99), (j + 0.72) / rows)]
        points.append(net((i + 0.5) / across, 0.985))
        white.append(tube(points, [0.0029] * len(points), 8, 2))
    white += lacing(RIM, 17, 0.0105, lambda t: palm(np.clip(t, 0.05, 0.9), 0.4))
    white += lacing(WEB_EDGE, 10, 0.0095, lambda t: palm(np.clip(t, 0.05, 0.9), 0.7))
    white += lacing(THUMB_EDGE, 9, 0.0095, lambda t: curve(THUMB_EDGE, t) + vec(0, -0.02, 0))

    # A sweeping stripe across the board, and stitching.
    line = [(136, 665, 0), (250, 622, 0), (366, 562, 0), (438, 476, 0), (500, 350, 0), (546, 214, 0)]
    stripe = []
    for t in np.linspace(0, 1, 40):
        spot, ahead = curve(line, t), unit(curve(line, min(t + 0.02, 1)) - curve(line, max(t - 0.02, 0)))
        side = vec(ahead[1], -ahead[0], 0)
        width = 0.0105 * (1 - 0.72 * smoothstep(0.25, 0.75, t))
        row = [spot + side * width * k for k in np.linspace(-1, 1, 5)]
        stripe.append([p * vec(1, 1, 0) + vec(0, 0, -board_front(p[1] / PIXEL + 430) - 0.0012) for p in row])
    stripe = outward(sheet(stripe, 0.004, vec(0, 0, 1)), np.array(stripe).mean(axis=(0, 1)))

    on_board = lambda spots: [at(x, y, board_front(x) + 0.0004) for x, y in spots]
    thread = dashes(on_board([(142, 298), (262, 286), (398, 270), (474, 208), (526, 176)])) + dashes(on_board([(142, 728), (300, 714), (432, 690)]))
    for k in range(5):
        edge, start = 0.86 - 0.12 * k, 0.14 + 0.06 * k
        path = [palm(u, edge) for u in np.linspace(0.74, start, 24)] + [palm(start, v) for v in np.linspace(edge, 0.22, 10)[1:]]
        thread += dashes([p + vec(0, 0, -0.0004) for p in path])
    thread += dashes(over.line([(500, 696), (580, 694), (680, 646), (770, 566)], 0.0155))
    return merge(leather), merge([stripe, tab]), merge(black + thread), merge(white), merge(woven), zones