"""Makes the players' heads from the MakeHuman base model (CC0, see makehuman/LICENSE.ASSETS.md).

A head is the shared base mesh pushed around by "targets": lists of how far each point moves for, say, a wider jaw.
"""
import functools
import gzip
import os

import numpy as np

from hair import hairline
from shapes import smoothstep, vec

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.environ.get("MAKEHUMAN", os.path.join(HERE, "makehuman"))
# Where the middle of the eyes goes, to line up with the helmets and masks.
EYES = vec(0, -0.0800, 1.7665)
SCALE = 0.1
BASE = os.path.join(SOURCE, "base", "3dobjs", "base.obj")

# race: how much of each base face. Everything else is a target and its strength. A pair like "nose-hump" takes -1 to 1.
# The middle of all faces. Hair, beards and helmets are fitted to this one, and the game's shapes are measured from it.
MIDDLE = {"race": (0.62, 0.22, 0.16), "age": 0.22, "head/head-oval": 0.25, "eyes/eye-height2": -0.05, "mouth/mouth-angles": 0.25, "eyebrows/eyebrows-angle": 0.40, "neck/neck-scale-horiz": 0.35}
# The faces that players start from: 1 to 8, 9 to 14, 15 to 17 and 18 to 20 go with the peoples in players.json.
# Each is an invented mix. The shapes below are then added in amounts of a player's own.
HEADS = [
    {"race": (1.0, 0.0, 0.0), "age": 0.12, "head/head-square": 0.45, "chin/chin-width": 0.35, "nose/nose-hump": 0.25, "cheek/cheek-bones": 0.3, "eyes/eye-height2": -0.05, "mouth/mouth-angles": 0.3, "eyebrows/eyebrows-angle": 0.5},
    {"race": (0.92, 0.0, 0.08), "age": 0.05, "head/head-oval": 0.7, "nose/nose-scale-horiz": -0.4, "nose/nose-point": 0.3, "mouth/mouth-scale-horiz": 0.35, "chin/chin-width": -0.4, "eyes/eye-scale": 0.25, "mouth/mouth-angles": 0.5, "eyebrows/eyebrows-trans": 0.35, "eyebrows/eyebrows-angle": 0.35},
    {"race": (1.0, 0.0, 0.0), "age": 0.42, "head/head-rectangular": 0.8, "chin/chin-prominent": 0.5, "chin/chin-height": 0.35, "nose/nose-scale-vert": 0.35, "nose/nose-hump": 0.7, "cheek/cheek-volume": -0.6, "eyes/eye-height2": -0.18, "eyebrows/eyebrows-angle": 0.0},
    {"race": (0.9, 0.0, 0.1), "age": 0.18, "head/head-round": 0.8, "nose/nose-width2": 0.5, "nose/nose-point": 0.5, "nose/nose-scale-depth": -0.3, "chin/chin-height": -0.35, "head/head-fat": 0.30, "cheek/cheek-volume": 0.35, "eyes/eye-height2": -0.05, "mouth/mouth-angles": 0.4, "eyebrows/eyebrows-angle": 0.45},
    {"race": (1.0, 0.0, 0.0), "age": 0.28, "head/head-triangular": 0.6, "chin/chin-bones": 0.7, "chin/chin-width": 0.7, "nose/nose-point-width": 0.5, "nose/nose-curve": 0.4, "mouth/mouth-scale-horiz": -0.2, "eyes/eye-height2": -0.12, "mouth/mouth-angles": -0.1, "eyebrows/eyebrows-angle": 0.4},
    {"race": (0.92, 0.0, 0.08), "age": 0.08, "head/head-diamond": 0.7, "nose/nose-base": 0.4, "nose/nose-scale-vert": -0.35, "eyes/eye-trans-in": 0.25, "cheek/cheek-bones": 0.6, "chin/chin-cleft": 0.6, "eyes/eye-height2": 0.05, "mouth/mouth-angles": 0.4, "eyebrows/eyebrows-angle": 0.5},
    {"race": (1.0, 0.0, 0.0), "age": 0.52, "head/head-square": 0.8, "head/head-fat": 0.35, "nose/nose-volume": 0.6, "nose/nose-width3": 0.4, "chin/chin-width": 0.6, "eyes/eye-bag": 0.4, "eyes/eye-height2": -0.18, "eyes/eye-corner2": -0.4, "mouth/mouth-scale-horiz": 0.35, "eyebrows/eyebrows-angle": 0.6},
    {"race": (0.95, 0.0, 0.05), "age": 0.02, "head/head-invertedtriangular": 0.7, "chin/chin-height": 0.35, "chin/chin-prominent": -0.3, "nose/nose-scale-depth": 0.35, "nose/nose-width1": -0.4, "cheek/cheek-bones": 0.5, "mouth/mouth-upperlip-volume": -0.35, "eyes/eye-height2": 0.05, "eyes/eye-corner2": 0.35, "eyebrows/eyebrows-angle": 0.45},
    {"race": (0.1, 0.9, 0.0), "age": 0.12, "head/head-square": 0.45, "chin/chin-prominent": 0.3, "nose/nose-width1": -0.3, "eyes/eye-height2": -0.05, "mouth/mouth-angles": 0.3, "eyebrows/eyebrows-angle": 0.5},
    {"race": (0.3, 0.7, 0.0), "age": 0.28, "head/head-oval": 0.7, "cheek/cheek-bones": 0.6, "nose/nose-scale-horiz": -0.5, "chin/chin-width": 0.35, "nose/nose-hump": 0.4, "eyes/eye-height2": -0.12, "eyebrows/eyebrows-angle": 0.1},
    {"race": (0.0, 1.0, 0.0), "age": 0.18, "head/head-round": 0.8, "head/head-fat": 0.2, "cheek/cheek-volume": 0.3, "nose/nose-volume": 0.35, "chin/chin-height": -0.35, "eyes/eye-height2": 0.0, "mouth/mouth-angles": 0.6, "mouth/mouth-scale-horiz": 0.3, "eyebrows/eyebrows-angle": 0.6},
    {"race": (0.15, 0.85, 0.0), "age": 0.42, "head/head-rectangular": 0.8, "chin/chin-width": 0.55, "chin/chin-bones": 0.5, "nose/nose-scale-vert": 0.3, "cheek/cheek-volume": -0.5, "eyes/eye-bag": 0.3, "eyes/eye-height2": -0.18, "mouth/mouth-angles": 0.0, "eyebrows/eyebrows-angle": 0.45},
    {"race": (0.25, 0.75, 0.0), "age": 0.02, "head/head-invertedtriangular": 0.6, "chin/chin-width": -0.45, "nose/nose-point": 0.5, "nose/nose-width3": -0.5, "mouth/mouth-upperlip-volume": -0.4, "mouth/mouth-lowerlip-volume": -0.3, "eyes/eye-height2": 0.05, "eyebrows/eyebrows-trans": 0.4, "eyebrows/eyebrows-angle": 0.5},
    {"race": (0.45, 0.55, 0.0), "age": 0.22, "head/head-diamond": 0.7, "nose/nose-width2": -0.4, "nose/nose-curve": 0.5, "chin/chin-prominent": 0.5, "chin/chin-cleft": 0.4, "cheek/cheek-bones": 0.5, "eyes/eye-height2": -0.1, "eyes/eye-corner2": 0.35, "eyebrows/eyebrows-angle": 0.35},
    {"race": (0.1, 0.0, 0.9), "age": 0.12, "head/head-oval": 0.5, "chin/chin-width": 0.2, "nose/nose-scale-vert": 0.2, "eyes/eye-height2": 0.05, "mouth/mouth-angles": 0.4, "eyebrows/eyebrows-angle": 0.6},
    {"race": (0.0, 0.0, 1.0), "age": 0.28, "head/head-square": 0.7, "head/head-fat": 0.3, "cheek/cheek-bones": 0.5, "chin/chin-width": 0.45, "nose/nose-width2": 0.4, "eyes/eye-height2": 0.0, "mouth/mouth-scale-horiz": 0.3, "eyebrows/eyebrows-angle": 0.45},
    {"race": (0.25, 0.0, 0.75), "age": 0.05, "head/head-triangular": 0.5, "nose/nose-hump": 0.4, "nose/nose-width1": -0.3, "chin/chin-prominent": 0.4, "chin/chin-height": 0.25, "eyes/eye-height2": 0.0, "eyebrows/eyebrows-angle": 0.1, "mouth/mouth-angles": 0.1},
    {"race": (0.45, 0.1, 0.45), "age": 0.22, "head/head-rectangular": 0.6, "cheek/cheek-bones": 0.4, "chin/chin-prominent": 0.3, "eyes/eye-height2": -0.05, "mouth/mouth-angles": 0.3, "eyebrows/eyebrows-angle": 0.35},
    {"race": (0.75, 0.15, 0.10), "age": 0.32, "head/head-oval": 0.6, "nose/nose-hump": 0.9, "nose/nose-scale-vert": 0.3, "nose/nose-point": -0.4, "chin/chin-bones": 0.4, "eyes/eye-bag": 0.2, "eyes/eye-height2": -0.12, "eyebrows/eyebrows-trans": -0.3, "eyebrows/eyebrows-angle": 0.6},
    {"race": (0.4, 0.4, 0.2), "age": 0.15, "head/head-square": 0.55, "chin/chin-width": 0.45, "nose/nose-base": 0.4, "nose/nose-width3": 0.3, "mouth/mouth-scale-horiz": 0.3, "eyes/eye-height2": -0.05, "mouth/mouth-angles": 0.4, "eyebrows/eyebrows-angle": 0.45},
]
# Added to every face, the middle one too.
EVERYONE = {"eyes/eye-scale": 0.30, "ears/ear-wing": -0.35, "ears/ear-scale": -0.15}
# What can be added to any face, by the name the game uses for it. The game adds them in amounts from about -1 to 1, except
# for the last group, the expressions and age, which go from 0 to 1.
SHAPES = {
    "jaw": {"chin/chin-width": 0.75, "chin/chin-bones": 0.55, "head/head-triangular": 0.35},
    "chin": {"chin/chin-height": 0.55, "chin/chin-prominent": 0.55},
    "cheeks": {"cheek/cheek-volume": 0.75, "head/head-fat": 0.22, "neck/neck-double": 0.25},
    "nose_size": {"nose/nose-scale-depth": 0.55, "nose/nose-scale-vert": 0.35, "nose/nose-volume": 0.45},
    "nose_bridge": {"nose/nose-hump": 0.95, "nose/nose-curve": 0.35},
    "nose_width": {"nose/nose-width2": 0.55, "nose/nose-width3": 0.55, "nose/nose-scale-horiz": 0.35},
    "mouth": {"mouth/mouth-scale-horiz": 0.70},
    "eyes": {"eyes/eye-scale": 0.40, "eyes/eye-height2": 0.16},
    "brow_height": {"eyebrows/eyebrows-trans": 0.60},
    "ears": {"ears/ear-wing": 0.55, "ears/ear-scale": 0.40},
    # Smaller things, by luck.
    "cheekbones": {"cheek/cheek-bones": 0.70, "cheek/cheek-inner": 0.40},
    "nose_tip": {"nose/nose-point": 0.70, "nose/nose-base": 0.40},
    "nose_ball": {"nose/nose-point-width": 0.70, "nose/nose-flaring": 0.40},
    "lips": {"mouth/mouth-upperlip-volume": 0.45, "mouth/mouth-lowerlip-volume": 0.45, "mouth/mouth-upperlip-height": 0.40, "mouth/mouth-lowerlip-height": 0.35},
    "mouth_height": {"mouth/mouth-trans": 0.40},
    "eye_gap": {"eyes/eye-trans-in": -0.38},
    "eye_slant": {"eyes/eye-corner2": 0.50, "eyes/eye-corner1": -0.25},
    "eye_fold": {"eyes/eye-eyefold": 0.45, "eyes/eye-eyefold-angle": -0.60},
    "brow_angle": {"eyebrows/eyebrows-angle": 0.45},
    "temples": {"forehead/forehead-temple": 0.70},
    "forehead": {"forehead/forehead-trans": 0.55},
    "ear_lobes": {"ears/ear-lobe": 0.70, "ears/ear-rot": 0.40},
    "cleft": {"chin/chin-cleft": 0.70},
    "square": {"head/head-square": 0.45, "head/head-oval": -0.30},
    # One side of the face is never quite like the other.
    "uneven_jaw": {"asym/asym-jaw-1": 0.55, "asym/asym-cheek-1": 0.40},
    "uneven_nose": {"asym/asym-nose-1": 0.60, "asym/asym-nose-3": 0.35},
    "uneven_eyes": {"asym/asym-eye-1": 0.35, "asym/asym-brown-1": 0.50},
    "uneven_mouth": {"asym/asym-mouth-1": 0.50, "asym/asym-mouth-2": 0.30},
    "uneven_ears": {"asym/asym-ear-1": 0.55, "asym/asym-ear-3": 0.40},
    "aged": {"age": 0.60, "eyes/eye-bag": 0.35, "mouth/mouth-laugh-lines-in": 0.30, "cheek/cheek-volume": -0.25, "neck/neck-double": 0.25},
    "smile": {"units/mouth-corner-puller": 0.75, "units/eye-left-slit": 0.14, "units/eye-right-slit": 0.14},
    "grin": {"units/mouth-corner-puller": 0.95, "units/mouth-parling": 0.55, "units/eye-left-slit": 0.24, "units/eye-right-slit": 0.24, "cheek/cheek-trans": 0.20},
    "smirk": {"left/mouth-corner-puller": 0.95, "units/eye-left-slit": 0.12},
    "stern": {"units/eyebrows-left-down": 0.55, "units/eyebrows-right-down": 0.55, "units/mouth-compression": 0.50, "units/eye-left-slit": 0.18, "units/eye-right-slit": 0.18},
    "parted": {"units/mouth-open": 0.16, "units/mouth-part-later": 0.20},
}
RACES = ("caucasian", "african", "asian")
# What the two ends of a pair are called.
ENDS = (("decr", "incr"), ("down", "up"), ("concave", "convex"), ("in", "out"), ("backward", "forward"))


@functools.lru_cache(None)
def target(name):
    """The points a target moves and how far."""
    with gzip.open(os.path.join(SOURCE, "base", "targets", name + ".target.gz"), "rt") as file:
        rows = [line.split() for line in file if line.strip() and not line.startswith("#")]
    return np.array([int(r[0]) for r in rows], dtype=int), np.array([[float(x) for x in r[1:4]] for r in rows]).reshape(-1, 3)


def moves(name, amount):
    """The target files for a setting and how much of each. Covers both sides of the face when they are separate."""
    folder, short = name.split("/")
    if folder in ("units", "left"):
        return [(os.path.join("expression", "units", "caucasian", short), amount)]
    if folder == "asym":
        return [(os.path.join(folder, short + "-l"), -0.5 * amount), (os.path.join(folder, short + "-r"), 0.5 * amount)]
    found = [f for f in [ending(folder, n, amount) for n in ("l-" + short, "r-" + short)] if f] or [ending(folder, short, amount)]
    if None in found:
        raise FileNotFoundError(name)
    return found


def ending(folder, name, amount):
    """The file and strength for a setting. When it has two ends, each has a file of its own."""
    for option in [""] + ["-" + pair[amount > 0] for pair in ENDS]:
        if os.path.exists(os.path.join(SOURCE, "base", "targets", folder, name + option + ".target.gz")):
            return os.path.join(folder, name + option), amount if option == "" else abs(amount)
    return None

def read_obj(path):
    """Points, texture points, and faces as (group, point numbers, texture point numbers)."""
    points, places, faces, group = [], [], [], ""
    with open(path) as file:
        for line in file:
            parts = line.split()
            if not parts:
                continue
            if parts[0] == "v":
                points.append([float(x) for x in parts[1:4]])
            elif parts[0] == "vt":
                places.append([float(x) for x in parts[1:3]])
            elif parts[0] == "g":
                group = parts[1]
            elif parts[0] == "f":
                corners = [c.split("/") for c in parts[1:]]
                # Triangles are sometimes stored with the first corner repeated.
                corners = [c for i, c in enumerate(corners) if c[0] not in [d[0] for d in corners[:i]]]
                faces.append((group, [int(c[0]) - 1 for c in corners], [int(c[1]) - 1 for c in corners]))
    return np.array(points), np.array(places), faces


def shape(settings, points):
    """The base mesh with a head's settings applied, still in MakeHuman's own space (decimetres, y up)."""
    points = points.copy()

    def push(name, amount):
        index, move = target(name)
        points[index] += move * amount

    age = settings["age"]
    for era, share in (("young", 1 - age), ("old", age)):
        for race, part in zip(RACES, settings["race"]):
            if part * share:
                push("macrodetails/%s-male-%s" % (race, era), part * share)
        if share:
            push("macrodetails/universal-male-%s-maxmuscle-averageweight" % era, share * 0.7)
            push("macrodetails/universal-male-%s-averagemuscle-averageweight" % era, share * 0.3)
    for name, amount in list(settings.items()) + list(EVERYONE.items()):
        if "/" in name:
            for file, share in moves(name, amount):
                index, move = target(file)
                if name.startswith("left/"):
                    move = move * smoothstep(-0.06, 0.10, points[index][:, :1])
                points[index] += move * share
    return points


def with_shape(name, amount):
    """The settings of the middle head with one of the shapes added."""
    settings = dict(MIDDLE)
    for part, strength in SHAPES[name].items():
        settings[part] = settings.get(part, 0) + strength * amount
    return settings

def place(points, shaped):
    """Moves points into the player's space, with the eyes where the helmet expects them."""
    eyes = (shaped[14598:14670].mean(axis=0) + shaped[14670:14742].mean(axis=0)) / 2
    p = (points - eyes) * SCALE
    return np.column_stack([p[:, 0], -p[:, 2], p[:, 1]]) + EYES


def fitted(folder, name, shaped):
    """A MakeHuman add-on, such as eyebrows, fitted to a head. Returns points, texture points and faces."""
    base = os.path.join(SOURCE, "system", folder, name)
    size, rows, reading, obj = {}, [], False, None
    with open(os.path.join(base, name + ".mhclo"), encoding="utf-8", errors="replace") as file:
        for line in file:
            parts = line.split()
            if not parts or parts[0].startswith("#"):
                continue
            if parts[0] == "obj_file":
                obj = parts[1]
            elif parts[0] in ("x_scale", "y_scale", "z_scale"):
                size["xyz".index(parts[0][0])] = (int(parts[1]), int(parts[2]), float(parts[3]))
            elif parts[0] == "verts":
                reading = True
            elif reading and parts[0].lstrip("-").isdigit():
                rows.append(parts)
            elif reading:
                reading = False
    scale = np.array([abs(shaped[size[i][0]][i] - shaped[size[i][1]][i]) / size[i][2] if i in size else 1.0 for i in range(3)])
    points = []
    for r in rows:
        if len(r) == 1:
            points.append(shaped[int(r[0])])
        else:
            corners, share, offset = [int(x) for x in r[:3]], np.array([float(x) for x in r[3:6]]), np.array([float(x) for x in r[6:9]])
            points.append(share @ shaped[corners] + offset * scale)
    _, places, faces = read_obj(os.path.join(base, obj))
    return np.array(points), places, [f[1:] for f in faces]


def compact(points, faces):
    """Drops points that no face uses."""
    used = np.unique(np.concatenate([f[0] for f in faces]))
    number = np.full(len(points), -1)
    number[used] = np.arange(len(used))
    return points[used], [([int(number[i]) for i in f[0]], f[1]) for f in faces], used


# The part of the MakeHuman skin picture that holds the head: left, top, right, bottom.
AREA = (0.630, 0.170, 1.000, 0.860)
# Pictures cut out for the game, grouped by which heads they suit.
SKINS = {
    "light": ["young_caucasian_male", "young_caucasian_male2", "middleage_caucasian_male", "toigo_light_skin_male_freckles", "toigo_light_skin_male_ginger",
              "toigo_light_skin_male_bronze", "jartur69_middleage_slavic_male_with_genitals_and_beard"],
    "dark": ["young_african_male", "middleage_african_male", "mindfront_skin_male_african_middleage"],
    "asian": ["young_asian_male", "middleage_asian_male"],
}

# The eyebrow pictures.
BROWS = (1, 4, 5, 8, 9, 12)


def tuck_neck(p):
    """Keeps the neck inside the undershirt collar."""
    limit = np.interp(p[:, 2], [1.545, 1.600, 1.650, 1.662], [0.080, 0.062, 0.0575, 0.0560])
    reach = np.hypot(p[:, 0], p[:, 1] - 0.014)
    amount = smoothstep(1.672, 1.650, p[:, 2]) * smoothstep(-0.075, -0.050, p[:, 1])
    factor = 1 - amount * (1 - np.minimum(limit / np.maximum(reach, 1e-6), 1))
    return np.column_stack([p[:, 0] * factor, (p[:, 1] - 0.014) * factor + 0.014, p[:, 2]])


def tuck_hair(p, gap=0.0):
    """Flattens hair so that it fits under a helmet. The game does the same to the tops of the ears."""
    center, size = vec(0, 0.010, 1.796), vec(0.0875, 0.1115, 0.0945) - gap
    reach = np.linalg.norm((p - center) / size, axis=1)
    covered = smoothstep(1.735, 1.762, p[:, 2]) * np.maximum(smoothstep(-0.085, -0.060, p[:, 1]), smoothstep(1.800, 1.814, p[:, 2]))
    return center + (p - center) * (1 - covered * (1 - np.minimum(1 / np.maximum(reach, 1e-6), 1)))[:, None]


def first(base):
    """Where every point of the base mesh is on the middle head."""
    shaped = shape(MIDDLE, base[0])
    return tuck_neck(place(shaped, shaped))

def beard(p):
    """How thickly a beard grows at each point of the first head."""
    side = np.abs(p[:, 0])
    # The edge runs from the sideburns down across the cheeks to the corners of the mouth.
    edge = np.interp(p[:, 1], [-0.115, -0.085, -0.045, -0.031, -0.018, 0.000], [1.706, 1.709, 1.723, 1.752, 1.774, 1.776])
    # Wide soft edges: the game draws the line where a kind of beard ends somewhere along them. The lips are left out there too.
    jaw = smoothstep(edge + 0.011, edge - 0.012, p[:, 2]) * smoothstep(0.022, -0.024, p[:, 1] + 0.25 * (1.70 - p[:, 2])) * smoothstep(1.612, 1.660, p[:, 2])
    lip = smoothstep(0.038, 0.024, side) * smoothstep(1.7175, 1.7135, p[:, 2]) * smoothstep(-0.075, -0.090, p[:, 1])
    ears = smoothstep(-0.024, -0.014, p[:, 1]) * smoothstep(0.0670, 0.0705, side) * smoothstep(1.698, 1.704, p[:, 2])
    return np.maximum(jaw, lip) * (1 - ears)


def make(settings, base, first):
    """Parts of a head as {material: (points, texture points, faces, numbers of the points in the base mesh)}.
    Every head has the same points and faces in the same order."""
    points, places, faces = base
    shaped = shape(settings, points)
    placed = tuck_neck(place(shaped, shaped))
    # Everyone shares the middle head's shape above the hairline, so that hairstyles fit.
    above = hairline(first)
    shared = smoothstep(-0.024, 0.002, above)[:, None] * smoothstep(1.735, 1.762, first[:, 2])[:, None]
    # The ears grow out of the side of the head, but are everyone's own.
    shared = shared * (1 - smoothstep(0.0735, 0.0785, np.abs(first[:, 0])) * smoothstep(1.805, 1.795, first[:, 2]))[:, None]
    placed = placed * (1 - shared) + first * shared
    left, top, right, bottom = AREA
    inside = (places[:, 0] > left) & (1 - places[:, 1] > top) & (1 - places[:, 1] < bottom)
    keep = (first[:, 2] > 1.53) & (np.abs(first[:, 0]) < 0.115)
    skin, teeth = [], []
    lips = len(places)
    for name, corners, spots in faces:
        if name == "body" and keep[corners].all():
            if inside[spots].all():
                skin.append((corners, spots))
            elif first[corners][:, 2].min() > 1.66 and first[corners][:, 1].max() < 0.0 and np.abs(first[corners][:, 0]).max() < 0.04:
                # The insides of the mouth and eye sockets are painted like the dark line between the lips.
                skin.append((corners, [lips + i for i in range(len(corners))]))
            elif first[corners][:, 2].max() < 1.73:
                # The sides of the neck are elsewhere in the picture, so they get a plain piece of cheek.
                skin.append((corners, [lips + 4 + i for i in range(len(corners))]))
        elif name in ("helper-upper-teeth", "helper-lower-teeth"):
            teeth.append((corners, spots))
    cropped = np.column_stack([(places[:, 0] - left) / (right - left), 1 - (1 - places[:, 1] - top) / (bottom - top)])
    # A tiny square rather than a single spot, because lighting needs to know which way the picture runs.
    line = [((0.910 + x - left) / (right - left), 1 - (0.5165 + y - top) / (bottom - top)) for x, y in ((0, 0), (0.001, 0), (0.001, 0.001), (0, 0.001))]
    cheek = [(0.665 + x, 0.40 + y) for x, y in ((0, 0), (0.002, 0), (0.002, 0.002), (0, 0.002))]
    cropped = np.vstack([cropped, line, cheek])
    parts = {"skin": (placed, cropped, skin), "teeth": (place(shaped, shaped), places, teeth)}
    for material, folder, name in (("eye", "eyes", "low-poly"), ("brow", "eyebrows", "eyebrow001"), ("lash", "eyelashes", "eyelashes01")):
        p, t, f = fitted(folder, name, shaped)
        p = place(p, shaped)
        if material == "brow":
            # Just clear of the skin.
            p = p + vec(0, -0.0010, 0.0003) + np.column_stack([np.sign(p[:, 0]) * 0.0004, p[:, 0] * 0, p[:, 0] * 0])
        parts[material] = (p, t, f)
    result = {}
    for material, (p, t, f) in parts.items():
        p, f, used = compact(p, f)
        result[material] = (p, t, f, used)
    return result

def weights(p):
    """How much each point follows the head rather than the neck. The whole jaw goes with the head."""
    return smoothstep(1.612, 1.682, p[:, 2] + 0.9 * np.maximum(-p[:, 1] - 0.025, 0))


# --- Pictures ---

def brows_in_place(pixels, number):
    """One eyebrow of a picture, put where the first picture has its two, so that all of them fit the same model."""
    height, width = pixels.shape[:2]
    # The one with its thick end on the left is at the top or the bottom.
    alpha = pixels[..., 3]
    rows = np.nonzero(alpha.max(axis=1) > 0.15)[0]
    share = np.convolve(alpha.sum(axis=1), np.ones(15) / 15, "same")
    middle = rows[0] + int((rows[-1] - rows[0]) * 0.35)
    middle += int(np.argmin(share[middle:rows[0] + int((rows[-1] - rows[0]) * 0.65)]))
    one = pixels[middle:] if number in (9, 12) else pixels[:middle]
    solid = one[..., 3] > 0.15
    r, c = np.nonzero(solid.sum(axis=1) > 3)[0], np.nonzero(solid.sum(axis=0) > 1)[0]
    one = one[r[0]:r[-1] + 1, c[0]:c[-1] + 1]
    result = np.zeros_like(pixels)
    result[..., :3] = one[..., :3][one[..., 3] > 0.5].mean(axis=0)
    wide = int(width * 0.905)
    tall = min(int(len(one) * wide / one.shape[1]), int(height * 0.205))
    x, y = np.linspace(0, one.shape[1] - 1, wide), np.linspace(0, len(one) - 1, tall)
    x0, y0 = np.minimum(x.astype(int), one.shape[1] - 2), np.minimum(y.astype(int), len(one) - 2)
    u, v = (x - x0)[None, :, None], (y - y0)[:, None, None]
    drawn = (one[y0][:, x0] * (1 - u) + one[y0][:, x0 + 1] * u) * (1 - v) + (one[y0 + 1][:, x0] * (1 - u) + one[y0 + 1][:, x0 + 1] * u) * v
    left = int(width * 0.035)
    for middle_row, piece in ((0.397, drawn), (0.667, drawn[:, ::-1])):
        top = int(height * middle_row) - tall // 2
        result[top:top + tall, left:left + wide] = piece
    return result


def textures(folder):
    """Cuts the pictures the game needs out of the MakeHuman packs. Skipped if the packs are not there."""
    import bpy
    import glob

    def load(path):
        image = bpy.data.images.load(path)
        width, height = image.size
        pixels = np.empty(width * height * 4, dtype=np.float32)
        image.pixels.foreach_get(pixels)
        bpy.data.images.remove(image)
        # Blender stores pictures from the bottom up.
        return pixels.reshape(height, width, 4)[::-1]

    def save(pixels, name, mode, size=None, normal=False):
        height, width = pixels.shape[:2]
        image = bpy.data.images.new(name, width, height, alpha=True)
        image.alpha_mode = "CHANNEL_PACKED"
        image.pixels.foreach_set(np.ascontiguousarray(pixels[::-1], dtype=np.float32).ravel())
        if size:
            image.scale(*size)
        image.file_format = mode
        path = os.path.join(folder, name + (".jpg" if mode == "JPEG" else ".png"))
        image.filepath_raw = path
        image.save(quality=94) if mode == "JPEG" else image.save()
        with open(path + ".import", "w", newline="\n") as file:
            # Compressed for the graphics card, with smaller copies for when the player is far away.
            file.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=%s\ncompress/normal_map=%d\nmipmaps/generate=true\n' % ("true" if mode == "JPEG" else "false", 1 if normal else 2))

    def crop(pixels):
        height, width = pixels.shape[:2]
        left, top, right, bottom = [int(round(a * b / 4)) * 4 for a, b in zip(AREA, (width, height, width, height))]
        return pixels[top:bottom, left:right]

    if not glob.glob(os.path.join(SOURCE, "*", "skins")):
        print("no skin packs, keeping the pictures already made")
        return
    os.makedirs(folder, exist_ok=True)
    for kind, names in SKINS.items():
        for number, name in enumerate(names):
            found = [p for p in glob.glob(os.path.join(SOURCE, "*", "skins", name, "*.png")) if not p.endswith(("NRM.png", "SPEC.png"))]
            save(crop(load(found[0])), "skin_%s_%d" % (kind, number), "JPEG")
    # The detail picture has scars on one cheek, so the clean side is mirrored over it.
    detail = crop(load(glob.glob(os.path.join(SOURCE, "*", "skins", "mindfront_aksel_skin", "*NRM.png"))[0])).copy()
    middle = int(round((0.5165 - AREA[1]) / (AREA[3] - AREA[1]) * len(detail)))
    count = min(middle, len(detail) - middle)
    flipped = detail[middle:middle + count][::-1].copy()
    flipped[..., 1] = 1 - flipped[..., 1]
    detail[middle - count:middle] = flipped
    save(detail, "skin_detail", "PNG", normal=True)
    for name in ("blue", "brown", "brownlight", "green", "grey", "lightblue"):
        save(load(os.path.join(SOURCE, "system", "eyes", "materials", name + "_eye.png")), "eye_" + name, "PNG", (512, 512))
    for number in BROWS:
        save(brows_in_place(load(os.path.join(SOURCE, "system", "eyebrows", "eyebrow%03d" % number, "eyebrow%03d.png" % number)), number), "brow_%d" % number, "PNG")
    save(load(os.path.join(SOURCE, "system", "eyelashes", "eyelashes01", "eyelashes01.png")), "lash", "PNG", (256, 256))
