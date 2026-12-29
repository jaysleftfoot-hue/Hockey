"""The skaters' and goalie's sticks. Each runs from the butt end at the origin down SHAFT to a blade lying on the ice.

Outlines are given in metres from the heel, as (forward, up), for the lower and the upper edge."""
import math

import numpy as np

from shapes import loft, merge, ring, unit, vec

# match/skates_sticks.gdshaderinc places the artwork by the length, the lie and the goalie's tilt.
STICK_LENGTH = 1.36
LIE = math.radians(47)
SHAFT = vec(0, -math.cos(LIE), -math.sin(LIE))
HEEL = SHAFT * STICK_LENGTH
# Half the thickness and half the width of the shaft.
SHAFT_SIZE = (0.0102, 0.0150)

# (lower edge, upper edge, half thickness, squareness) from the shaft, round the heel and out to the toe.
BLADE = [
    ((-0.120, 0.107), (-0.098, 0.127), 0.0100, 6.0), ((-0.0785, 0.0625), (-0.0565, 0.0835), 0.0095, 5.5), ((-0.0520, 0.0350), (-0.0290, 0.0700), 0.0082, 4.5),
    ((-0.0330, 0.0165), (-0.0050, 0.0640), 0.0070, 4.0), ((-0.0120, 0.0040), (0.0220, 0.0610), 0.0060, 3.6), ((0.0200, 0.0004), (0.0500, 0.0600), 0.0052, 3.4),
    ((0.0750, 0.0000), (0.0900, 0.0620), 0.0046, 3.4), ((0.1450, 0.0008), (0.1500, 0.0655), 0.0042, 3.4), ((0.2100, 0.0035), (0.2100, 0.0685), 0.0038, 3.4),
    ((0.2500, 0.0085), (0.2500, 0.0680), 0.0035, 3.2), ((0.2760, 0.0130), (0.2760, 0.0660), 0.0032, 3.0), ((0.2920, 0.0205), (0.2920, 0.0595), 0.0029, 2.6), ((0.2995, 0.0320), (0.2995, 0.0480), 0.0024, 2.2),
]
# Goalies hold the paddle much more upright, so their blade is turned up from the skater's by this much. These points are for the blade
# flat on the ice, which is a little below the end of the shaft.
GOALIE_TILT = math.radians(19)
GOALIE_BLADE = [
    ((-0.1205, 0.1650), (-0.0420, 0.2000), 0.0120, 6.0), ((-0.0920, 0.1015), (-0.0135, 0.1365), 0.0118, 6.0), ((-0.0760, 0.0630), (0.0045, 0.1055), 0.0112, 5.5),
    ((-0.0610, 0.0240), (0.0210, 0.0910), 0.0104, 5.0), ((-0.0400, 0.0000), (0.0400, 0.0835), 0.0092, 4.5), ((-0.0080, -0.0075), (0.0620, 0.0820), 0.0078, 4.0),
    ((0.0600, -0.0078), (0.0900, 0.0827), 0.0066, 3.6), ((0.1500, -0.0078), (0.1550, 0.0842), 0.0058, 3.6), ((0.2600, -0.0060), (0.2600, 0.0842), 0.0052, 3.6),
    ((0.3150, -0.0010), (0.3150, 0.0812), 0.0046, 3.2), ((0.3430, 0.0085), (0.3430, 0.0720), 0.0040, 2.8), ((0.3570, 0.0230), (0.3570, 0.0580), 0.0032, 2.4), ((0.3610, 0.0350), (0.3610, 0.0470), 0.0024, 2.2),
]

def curve(forward, up, reach, bend):
    """How far the blade bends to the forehand side, which is the player's right. The face also opens towards the toe."""
    t = np.clip(forward / reach, 0, 1)
    return -bend * t ** 2.3 - 0.10 * t * (0.030 - up)


def across(low, high, half, power, reach, tilt, bend):
    """A slice of the blade between two points on its edges."""
    c, s = math.cos(tilt), math.sin(tilt)
    points = [HEEL + vec(curve(f, up, reach, bend), up * s - f * c, f * s + up * c) for f, up in (low, high)]
    along = unit(points[1] - points[0])
    return ring((points[0] + points[1]) / 2, half, np.linalg.norm(points[1] - points[0]) / 2, power, np.cross(along, vec(0, -1, 0)), along)


def along_shaft(t, half, wide, power=5.0):
    return ring(SHAFT * t, half, wide, power, (1, 0, 0), np.cross(SHAFT, vec(1, 0, 0)))


def wraps(rings, segments, rise=0.0007):
    """Tape wound round something: every turn overlaps the one before with a small step."""
    stepped = []
    for before, after in zip(rings, rings[1:]):
        for r, up in ((before, 0.0), (after * 0.94 + before * 0.06, rise)):
            r = r.copy()
            r[3:5] += up
            stepped.append(r)
    return loft(stepped + [rings[-1]], segments, 1)


def between(rings, t):
    """A slice part of the way between two others, as loft makes them."""
    i = min(int(t), len(rings) - 2)
    f = t - i
    p0, p1, p2, p3 = rings[max(i - 1, 0)], rings[i], rings[i + 1], rings[min(i + 2, len(rings) - 1)]
    return 0.5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f ** 2 + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3)


def stick(goalie):
    """Returns (shaft and blade, tape)."""
    # The last number is how far the toe bends round. It makes the skaters' curve 11 mm deep.
    outline, reach, tilt, bend = (GOALIE_BLADE, 0.36, GOALIE_TILT, 0.024) if goalie else (BLADE, 0.30, 0.0, 0.038)
    blade = [across(*row, reach, tilt, bend) for row in outline]
    half, wide = SHAFT_SIZE
    if goalie:
        # The shoulder where the shaft widens into the paddle.
        top = [along_shaft(t, h, w, 5.5) for t, h, w in ((0.0, half, wide), (0.590, half, wide), (0.612, 0.0112, 0.0180), (0.655, 0.0118, 0.0390), (0.675, 0.0120, 0.0425), (0.90, 0.0120, 0.0430))]
    else:
        # It narrows a little into the blade.
        top = [along_shaft(t, h, w) for t, h, w in ((0.0, half, wide), (0.60, half, wide), (1.05, 0.0100, 0.0148))]
    wood = loft(top + blade, 20, 3)

    # Slices of the finished blade, so the tape follows it exactly.
    first, last, turns = (5.2, 9.6, 20) if goalie else (5.2, 9.6, 17)
    distance = np.cumsum([0.0] + [np.linalg.norm(b[:3] - a[:3]) for a, b in zip(blade, blade[1:])])
    stops = np.interp(np.linspace(np.interp(first, range(len(blade)), distance), np.interp(last, range(len(blade)), distance), turns), distance, range(len(blade)))
    covered = []
    for t in stops:
        r = between(blade, t)
        r[3:5] += (0.0009, 0.0014)
        covered.append(r)
    grip = [along_shaft(t, half + 0.0011, wide + 0.0011, 4.0) for t in np.linspace(0.030, 0.200, 9)]
    # Extra turns of tape make a knob on the end.
    knob = [along_shaft(t, half + r, wide + r, p) for t, r, p in ((-0.0060, -0.0040, 3.0), (-0.0050, 0.0020, 3.2), (0.0, 0.0044, 3.6), (0.012, 0.0050, 3.8), (0.024, 0.0048, 3.8), (0.031, 0.0036, 3.8), (0.034, 0.0008, 4.0))]
    return wood, merge([wraps(covered, 20), wraps(grip, 12, 0.0008), loft(knob, 16, 1)])