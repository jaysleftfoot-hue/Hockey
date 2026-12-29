"""The hockey skate for the left foot. Its outlines are laid out like a photo of the outer side with the toe to the right:
across runs from the heel of the steel to the toe and down from above the tendon guard to the ice, half a millimetre to the pixel."""
import math

import numpy as np

from shapes import blob, loft, merge, ring, smoothstep, tube, unit, vec
from trapper import outward, sheet

# match/skates_sticks.gdshaderinc places the artwork by these two, and by the heights of the collar, guard, tongue, toe cap and holder below.
PIXEL = 0.000494
# The middle of the boot from side to side.
MIDDLE = 0.125


def at(across, down, x=0.0):
    return vec(MIDDLE + x, 0.105 - (across - 40) * PIXEL, (680 - down) * PIXEL)


# Slices through the boot from the toe, over the instep and round the heel to the collar. Each has its front (or top) point and its back
# (or bottom) point in the photo, half width, how square it is at the back and the front, how much it narrows to the front, and a sideways shift.
SLICES = np.array([
    (661, 486, 661, 520, 0.012, 2.2, 2.0, 0.00, -0.0050),
    (653, 466, 655, 536, 0.0255, 2.6, 2.2, 0.05, -0.0048),
    (632, 446, 636, 545, 0.0375, 3.0, 2.3, 0.10, -0.0042),
    (596, 427, 600, 550, 0.0455, 3.4, 2.4, 0.16, -0.0030),
    (545, 408, 548, 553, 0.0490, 3.6, 2.4, 0.24, -0.0015),
    (488, 383, 470, 554, 0.0490, 3.6, 2.4, 0.34, 0.0),
    (437, 354, 372, 551, 0.0445, 3.4, 2.4, 0.38, 0.0),
    (398, 324, 275, 531, 0.0412, 3.2, 2.4, 0.36, 0.0),
    (374, 298, 175, 507, 0.0400, 3.0, 2.4, 0.32, 0.0),
    (360, 276, 100, 492, 0.0395, 2.6, 2.4, 0.26, 0.0),
    (352, 256, 70, 462, 0.0395, 2.3, 2.4, 0.20, 0.0),
    (347, 236, 68, 405, 0.0405, 2.1, 2.4, 0.16, 0.0),
    (342, 219, 82, 335, 0.0432, 2.1, 2.4, 0.12, 0.0),
    (336, 203, 93, 245, 0.0478, 2.1, 2.4, 0.08, 0.0),
    (328, 186, 97, 166, 0.0508, 2.1, 2.4, 0.05, 0.0),
])
TOP = len(SLICES) - 1
# How far the collar dips at the sides, between its high back and the laces.
SCOOP = 0.011


def slice_at(t):
    """The slice t of the way along the list, smoothly between its neighbours."""
    i = min(int(t), TOP - 1)
    f = t - i
    p0, p1, p2, p3 = SLICES[max(i - 1, 0)], SLICES[i], SLICES[i + 1], SLICES[min(i + 2, TOP)]
    return 0.5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f ** 2 + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3)


def outline(t, angles):
    """Points round a slice. Angle 0 is the front, a quarter turn is the player's left and a half turn is the back."""
    fx, fy, bx, by, wide, square_back, square_front, narrow, shift = slice_at(t)
    front, back = at(fx, fy), at(bx, by)
    c, s = np.cos(angles), np.sin(angles)
    power = 2 / np.where(c > 0, square_front, square_back)
    v = np.sign(c) * np.abs(c) ** power
    x = wide * np.sign(s) * np.abs(s) ** power * (1 - narrow * ((v + 1) / 2) ** 2) + shift
    dip = SCOOP * smoothstep(11.5, TOP, t) * s ** 2
    return (front + back) / 2 + v[:, None] * (front - back) / 2 + x[:, None] * vec(1, 0, 0) - dip[:, None] * vec(0, 0, 1)


def spot(t, angle, lift=0.0):
    """A point on the boot, and which way the leather faces there."""
    around = outline(t, np.array([angle - 0.03, angle, angle + 0.03]))
    e = 0.06
    ahead = outline(min(t + e, TOP), np.array([angle]))[0] - outline(max(t - e, 0), np.array([angle]))[0]
    normal = unit(np.cross(ahead, around[2] - around[0]))
    middle = outline(t, np.array([0.0, math.pi])).mean(axis=0)
    if np.dot(normal, around[1] - middle) < 0:
        normal = -normal
    return around[1] + normal * lift, normal


def beside(t, distance):
    """The angle that lies this far round the boot from the middle of the laces."""
    angles = np.linspace(0, math.pi * 0.8, 120)
    line = outline(t, angles)
    length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    return math.copysign(float(np.interp(abs(distance), length, angles)), distance)


def skin(rings):
    """A closed tube through rings of points."""
    n = len(rings[0])
    verts = np.concatenate(rings + [np.mean(rings[0], axis=0)[None], np.mean(rings[-1], axis=0)[None]])
    faces, last = [], (len(rings) - 1) * n
    for r in range(len(rings) - 1):
        faces += [(r * n + k, r * n + (k + 1) % n, (r + 1) * n + (k + 1) % n, (r + 1) * n + k) for k in range(n)]
    for k in range(n):
        faces += [(len(verts) - 2, (k + 1) % n, k), (len(verts) - 1, last + k, last + (k + 1) % n)]
    return outward((verts, faces), verts.mean(axis=0))


def band_round(t, count, lift):
    """A ring of points round the boot. lift is how far off the surface, as a number or for each angle."""
    # Closer together at the front and back, where the boot bends most.
    turn = np.linspace(0, 2 * math.pi, count, endpoint=False)
    angles = turn - 0.18 * np.sin(2 * turn)
    lift = np.broadcast_to(lift(angles) if callable(lift) else lift, count)
    return np.array([spot(t, a, up)[0] for a, up in zip(angles, lift)])


def ribbon(points, normals, half_width, half_thickness=0.0008, steps=2):
    """A flat lace."""
    rings = []
    for i, p in enumerate(points):
        ahead = unit(points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)])
        rings.append(ring(p, half_width, half_thickness, 3.0, np.cross(normals[i], ahead), normals[i]))
    return loft(rings, 6, steps)


def boot():
    """The stiff shell with its padded collar, open at the top."""
    pad = lambda t: 0.0016 * math.sin(math.pi * np.clip((t - 12.9) / 1.2, 0, 1)) ** 0.7
    rings = [band_round(t, 36, pad(t)) for t in np.concatenate([np.linspace(3.2, 12.8, 27), np.linspace(13.0, TOP, 7)])]
    # The lining rolls over the top edge and goes down inside.
    rings += [band_round(TOP, 36, -0.0022) + vec(0, 0, 0.0022), band_round(TOP, 36, -0.0050) + vec(0, 0, 0.0008), band_round(13.6, 36, -0.0065), band_round(13.4, 36, -0.0068)]
    return skin(rings)


def toe_cap():
    lip = [band_round(t, 34, lift) for t, lift in ((4.10, 0.0026), (4.22, 0.0022), (4.24, -0.0005))]
    return skin([band_round(t, 34, 0.0024) for t in (0, 0.35, 0.8, 1.3, 1.9, 2.5, 3.1, 3.7)] + lip)


# The edge of the sole under the boot: across, down and half width.
SOLE = [(92, 489, 0.012), (99, 491, 0.022), (118, 496, 0.028), (150, 503, 0.031), (200, 514, 0.031), (290, 536, 0.031), (380, 553, 0.036), (470, 557, 0.042), (550, 555, 0.042), (608, 549, 0.036), (640, 543, 0.025), (652, 539, 0.014)]


def sole():
    return loft([ring(at(x, y), wide, 0.0032, 5.0, (1, 0, 0), (0, 0, 1)) for x, y, wide in SOLE], 8, 2)


def facing(side):
    """The raised strip that carries the eyelets. Its front end slides in under the toe cap."""
    grid = []
    for t in evenly(4.05, TOP - 0.05, 22):
        near = 0.0115 + 0.0035 * (t - 4.7) / 9
        grid.append([spot(t, beside(t, side * d), 0.0004 - 0.0034 * smoothstep(4.5, 4.2, t))[0] for d in np.linspace(near, near + 0.0245, 6)])
    grid = np.array(grid)
    return outward(sheet(grid, 0.0036, grid - grid.mean(axis=1, keepdims=True) * vec(0, 1, 1) - vec(MIDDLE, 0, 0) + vec(0, -0.02, 0.01)), grid.mean(axis=(0, 1)))


def evenly(first, last, count):
    """Slices spaced evenly along the middle of the laces."""
    t = np.linspace(first, last, 200)
    line = np.array([spot(x, 0.0)[0] for x in t])
    length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    return np.interp(np.linspace(0, length[-1], count), length, t)


EYELETS = evenly(4.65, TOP - 0.45, 8)


def eyelet(t, side, lift=0.0042):
    return spot(t, beside(t, side * (0.0215 + 0.0035 * (t - 4.7) / 9)), lift)


def eyelets():
    """Metal rings, with a dark hole in each."""
    metal, holes = [], []
    for t in EYELETS:
        for side in (1, -1):
            point, normal = eyelet(t, side)
            u = unit(np.cross(normal, vec(1, 0, 0.01)))
            v = np.cross(normal, u)
            circle = lambda size, up, n=6: np.array([point + (u * math.cos(a) + v * math.sin(a)) * size + normal * up for a in np.linspace(0, 2 * math.pi, n, endpoint=False)])
            rows = np.concatenate([circle(0.0050, -0.0010), circle(0.0028, 0.0008)])
            metal.append(outward((rows, [(k, (k + 1) % 6, (k + 1) % 6 + 6, k + 6) for k in range(6)]), point - normal * 0.004))
            holes.append(outward((circle(0.0031, 0.0005), [tuple(range(6))]), point - normal * 0.004))
    return merge(metal), merge(holes)


def laces(loops):
    """Flat laces that cross between the eyelets, tied in a bow."""
    parts = []

    def across(t0, side, t1, height):
        start, up0 = eyelet(t0, side, 0.0050)
        end, up1 = eyelet(t1, -side, 0.0050)
        edge0, _ = spot(t0 + (t1 - t0) * 0.28, beside(t0, side * 0.0105), 0.0062 + height)
        middle, up = spot((t0 + t1) / 2, 0.0, 0.0066 + height)
        edge1, _ = spot(t0 + (t1 - t0) * 0.72, beside(t1, -side * 0.0105), 0.0062 + height)
        points = [start - up0 * 0.003, start + unit(edge0 - start) * 0.003 + up0 * 0.0008, edge0, middle, edge1, end - unit(end - edge1) * 0.003 + up1 * 0.0008, end - up1 * 0.003]
        parts.append(ribbon(points, [up0, up0, unit(up0 + up), up, unit(up + up1), up1, up1], 0.0036, steps=1))

    across(EYELETS[0], 1, EYELETS[0], 0)
    for i in range(6):
        across(EYELETS[i], 1, EYELETS[i + 1], 0.0)
        across(EYELETS[i], -1, EYELETS[i + 1], 0.0014)
    knot, up = spot(EYELETS[6] + 0.1, 0.0, 0.0105)
    parts.append(blob(knot, (0.0075, 0.0050, 0.0062), 2.6, segments=8, rows=5))
    down = unit(vec(0, -0.55, -1.0) - up * np.dot(vec(0, -0.55, -1.0), up))
    for side in (1, -1):
        # The loops flop out to the sides and the ends hang down.
        out = unit(vec(side, 0, 0) + down * 0.55)
        loop = [knot, knot + out * 0.016 + up * 0.0075, knot + out * 0.034 + up * 0.0060 + down * 0.004, knot + out * 0.042 + up * 0.0010 + down * 0.010, knot + out * 0.030 + down * 0.012 + up * 0.0015, knot + out * 0.010 + down * 0.005 + up * 0.0015]
        flat = [up, up, unit(up + out), out, unit(out - up), -up]
        parts.append(ribbon(loop, flat, 0.0034))
        tail = [knot, knot + down * 0.012 + vec(side * 0.007, 0, 0) + up * 0.005, knot + down * 0.030 + vec(side * 0.013, 0, 0) + up * 0.003, knot + down * loops + vec(side * 0.021, 0, 0) + up * 0.004]
        parts.append(ribbon(tail, [up] * 4, 0.0034, steps=1))
    return parts


def standing(line, half_widths, curl, thickness, out, columns, square, notch=0.0):
    """An upright padded flap from its middle line in (depth, height). curl is the radius it wraps round the leg with, and out is -1 at the front of the leg and 1 behind it.
    square is how square its top corners are, and notch how deep the dip is in the middle of the top."""
    line = np.array(line, dtype=float)
    k = np.linspace(0, 1, len(line))
    fine = np.concatenate([np.linspace(0, 0.70, 8), 0.70 + 0.30 * np.sin(np.linspace(0, math.pi / 2, 7))[1:]])
    y, z, wide = (np.interp(fine, k, values) for values in (line[:, 0], line[:, 1], half_widths))
    top = np.clip((fine - 0.70) / 0.30, 0, 1)
    wide = wide * np.maximum(1 - top ** square, 0.02) ** (1 / square)
    grid = []
    for r in range(len(fine)):
        x = np.linspace(-1, 1, columns) * wide[r]
        grid.append(np.column_stack([MIDDLE + x, y[r] - out * x ** 2 / (2 * curl), z[r] - notch * top[r] ** 2 * np.exp(-(x / 0.010) ** 2)]))
    grid = np.array(grid)
    return outward(sheet(grid, thickness, vec(0, out, 0.2)), grid.mean(axis=(0, 1)) + vec(0, out * thickness / 2, 0))


def tongue(goalie):
    """The tongue, broad and squared off at the top, and the soft felt behind it where it shows."""
    line = [(-0.036, 0.180), (-0.0425, 0.212), (-0.0485, 0.240), (-0.0575, 0.262), (-0.0695, 0.281), (-0.0790, 0.295)]
    wide = [0.012, 0.016, 0.029, 0.037, 0.036, 0.032]
    if goalie:
        line, wide = line[:5], wide[:4] + [0.030]
    felt = [(y + 0.0032, z + 0.0030 * i / (len(line) - 1)) for i, (y, z) in enumerate(line)]
    return merge([standing(line, wide, 0.050, 0.0062, -1, 13, 4.0), standing(felt[2:], [w + 0.0026 for w in wide[2:]], 0.050, 0.0042, -1, 9, 4.0)])


def guard(goalie):
    """The tendon guard, which grows out of the back of the collar. Goalies only have a small loop to pull the skate on by."""
    if goalie:
        return tube([at(94, 306), at(78, 282), at(76, 228), at(98, 196)], [0.0060, 0.0065, 0.0065, 0.0060], 8, 3, flat=0.35, hint=(0, 1, 0.2))
    line = [(0.0735, 0.188), (0.0748, 0.200), (0.0762, 0.214), (0.0768, 0.232), (0.0802, 0.260), (0.0885, 0.287), (0.0965, 0.309)]
    return standing(line, [0.0030, 0.0095, 0.0175, 0.0245, 0.0265, 0.0310, 0.0320], 0.044, 0.0055, 1, 15, 3.2, 0.007)

def pedestal(levels):
    """One leg of the holder. Each level gives its back and front in the photo and its half width, from the bottom up."""
    rings = []
    for (x0, y0), (x1, y1), wide, square in levels:
        back, front = at(x0, y0), at(x1, y1)
        rings.append(ring((back + front) / 2, wide, np.linalg.norm(front - back) / 2, square, (1, 0, 0), back - front))
    return loft(rings, 24, 2)


def holder(goalie):
    """The white plastic that holds the steel: a leg under the heel, a leg under the ball of the foot and a braced rail between them."""
    rear = pedestal([((41, 648), (345, 648), 0.0062, 5), ((42, 622), (322, 624), 0.0068, 5), ((51, 588), (262, 596), 0.0085, 4.5), ((62, 550), (240, 566), 0.0125, 4), ((71, 516), (244, 545), 0.0180, 3.6),
                     ((76, 503), (256, 535), 0.0225, 3.4), ((76, 500), (264, 534), 0.0285, 3.4), ((88, 493), (262, 527), 0.0275, 3.4)])
    front = pedestal([((400, 648), (657, 648), 0.0062, 5), ((424, 626), (657, 624), 0.0068, 5), ((474, 602), (655, 594), 0.0095, 4.5), ((470, 586), (652, 574), 0.0150, 4),
                      ((452, 577), (650, 565), 0.0250, 3.4), ((440, 575), (650, 561), 0.0335, 3.2), ((444, 562), (640, 549), 0.0325, 3.2)])
    rail_top = 612 if goalie else 624
    rail = loft([ring(at(x, (top + 648) / 2), 0.0062, (648 - top) * PIXEL / 2, 5.0, (1, 0, 0), (0, 0, 1)) for x, top in ((70, 624), (240, 618), (310, rail_top), (430, rail_top), (490, 618), (640, 624))], 12, 2)

    def brace(a, b, wide=0.0040):
        """A flat strut across the opening."""
        a, b = at(*a), at(*b)
        return loft([ring(p, w, wide, 4.0, (1, 0, 0), np.cross(b - a, vec(1, 0, 0))) for p, w in ((a, 0.0090), (a * 0.5 + b * 0.5, 0.0058), (b, 0.0050))], 8, 2)

    struts = [brace((246, 548), (372, 636)), brace((462, 584), (376, 636), 0.0034)]
    if goalie:
        struts += [brace((330, 632), (372, 552), 0.0040), brace((330, 632), (296, 540), 0.0040)]
    return merge([rear, front, rail] + struts)


def steel(goalie):
    """The runner. Skaters' steel is rounded at both ends, and goalies' is longer, flatter and squarer."""
    if goalie:
        profile = [(34, 640)] + [(56 - 22 * math.cos(a), 662 + 18 * math.sin(a)) for a in np.linspace(0, math.pi / 2, 6)] + [(646 + 22 * math.sin(a), 662 + 18 * math.cos(a)) for a in np.linspace(0, math.pi / 2, 6)] + [(668, 640)]
    else:
        # A slight curve along the bottom, like a real sharpened blade.
        rocker = [(x, 680 - 1.6 * (abs(x - 340) / 260) ** 2.5) for x in np.linspace(110, 580, 9)]
        profile = [(41, 640)] + [(72 - 32 * math.cos(a), 652 + 26 * math.sin(a)) for a in np.linspace(0, math.pi / 2, 7)] + rocker + [(596 + 62 * math.sin(a), 640 + 38 * math.cos(a)) for a in np.linspace(0, math.pi / 2, 7)]
    n, half = len(profile), 0.0020 if goalie else 0.0016
    verts = np.array([at(x, y, s * half) for s in (1, -1) for x, y in profile])
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    return outward((verts, faces), verts.mean(axis=0))


def held(points):
    """How firmly the boot holds what stands in it: fully inside the collar, and less and less up the shin, so the sock bends in a long curve."""
    return smoothstep(0.430, 0.248, points[:, 2])


def flex(points):
    """How much of the tongue and the stiffer tendon guard moves with the shin instead of the foot."""
    return (1 - held(points)) * np.where(points[:, 1] > 0.03, 0.45, 1.0)


def skate(goalie):
    """Returns (shell, black trim, flexible black trim, holder, steel and eyelets, laces)."""
    metal, holes = eyelets()
    trim = merge([toe_cap(), sole(), facing(1), facing(-1), holes])
    return boot(), trim, merge([tongue(goalie), guard(goalie)]), holder(goalie), merge([steel(goalie), metal]), merge(laces(0.046))
