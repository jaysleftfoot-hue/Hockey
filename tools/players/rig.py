"""Skeleton, posing and animations. Poses place the feet and stick, and the limbs are solved to reach them."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

import falls
import posts
from body import ANKLE, ELBOW, HIP, KNEE, LIE, SHOULDER, STICK_LENGTH, WRIST, proportioned

FPS = 30
FLIP = np.array([-1, 1, 1])

# name: (parent, start, end), on the figure as modelled.
MODEL_BONES = {
    "pelvis": (None, (0, 0, 0.99), (0, 0, 1.12)),
    "spine": ("pelvis", (0, 0, 1.12), (0, 0, 1.30)),
    "chest": ("spine", (0, 0, 1.30), (0, 0, 1.56)),
    "neck": ("chest", (0, 0.015, 1.58), (0, 0.01, 1.68)),
    "head": ("neck", (0, 0.01, 1.68), (0, 0.01, 1.92)),
}
for _side, _flip in (("_L", np.ones(3)), ("_R", FLIP)):
    MODEL_BONES["upper_arm" + _side] = ("chest", SHOULDER * _flip, ELBOW * _flip)
    MODEL_BONES["forearm" + _side] = ("upper_arm" + _side, ELBOW * _flip, WRIST * _flip)
    MODEL_BONES["hand" + _side] = ("forearm" + _side, WRIST * _flip, (WRIST + (WRIST - ELBOW) * 0.4) * _flip)
    MODEL_BONES["thigh" + _side] = ("pelvis", HIP * _flip, KNEE * _flip)
    MODEL_BONES["shin" + _side] = ("thigh" + _side, KNEE * _flip, ANKLE * _flip)
    MODEL_BONES["foot" + _side] = ("shin" + _side, ANKLE * _flip, (ANKLE + (0, -0.16, -0.05)) * _flip)
MODEL_BONES["stick"] = ("hand_R", (0, 0, 0), (0, -math.cos(LIE) * 0.3, -math.sin(LIE) * 0.3))
# The same bones at real proportions. The stick is not part of the body.
BONES = {name: bone if name == "stick" else (bone[0], proportioned(bone[1]), proportioned(bone[2])) for name, bone in MODEL_BONES.items()}

UPPER_ARM, FOREARM, THIGH, SHIN = (float(np.linalg.norm(BONES[name][2] - BONES[name][1])) for name in ("upper_arm_L", "forearm_L", "thigh_L", "shin_L"))
# Poses give the pelvis height for the figure as modelled; longer legs lift it so the knees bend the same amount.
LEGS = (THIGH + SHIN) / (np.linalg.norm(KNEE - HIP) + np.linalg.norm(ANKLE - KNEE))
GRIP = 0.100  # wrist to the middle of the fist
# The bottom edge of the skate's steel from toe to heel, as (y, z) from the spot on the ice under the ankle.
STEEL = [(-0.215, 0.022), (-0.205, 0.007), (-0.175, 0.0), (0.060, 0.0), (0.083, 0.006), (0.090, 0.022)]

# How far hands and feet fell short of their targets, by limb and clip.
worst_reach = {}
clip = ""


def make_armature():
    data = bpy.data.armatures.new("Skeleton")
    rig = bpy.data.objects.new("Skeleton", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (parent, start, end) in BONES.items():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = Vector(start), Vector(end)
        if parent:
            bone.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"
    return rig


def v(x):
    return Vector([float(c) for c in x])


def frame(direction, pole):
    y = direction.normalized()
    x = (pole - y * pole.dot(y)).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


def euler(lean=0.0, roll=0.0, turn=0.0):
    """Degrees. lean is forwards, roll drops the left side and turn is towards the player's left."""
    return (Matrix.Rotation(math.radians(turn), 3, "Z") @ Matrix.Rotation(math.radians(lean), 3, "X") @ Matrix.Rotation(math.radians(roll), 3, "Y"))


def moved(name, position, rotation):
    """How the bone's rest pose moves to put its start at position with the given rotation."""
    return Matrix.Translation(position) @ rotation.to_4x4() @ Matrix.Translation(-v(BONES[name][1]))


def solve(root, target, a, b, pole, label):
    """Two-bone reach. Returns the middle joint, the end and the bend direction."""
    line = target - root
    distance = line.length
    worst_reach[label, clip] = max(worst_reach.get((label, clip), 0.0), distance - (a + b))
    distance = min(max(distance, abs(a - b) + 0.01), (a + b) * 0.999)
    direction = line.normalized()
    bend = (pole - direction * pole.dot(direction)).normalized()
    along = (a * a - b * b + distance * distance) / (2 * distance)
    middle = root + direction * along + bend * math.sqrt(max(a * a - along * along, 0.0))
    return middle, root + direction * distance, bend


def pose(p):
    """Turns a description of a pose into a movement matrix for every bone."""
    out = {}
    pelvis = euler(p["lean"], p.get("hip_roll", 0), p.get("hip_turn", 0))
    out["pelvis"] = moved("pelvis", v((*p["pelvis"][:2], ANKLE[2] + 0.02 + (p["pelvis"][2] - ANKLE[2] - 0.02) * LEGS)), pelvis)
    bend = p["bend"]
    spine = pelvis @ euler(bend * 0.5, 0, p.get("twist", 0) * 0.4)
    out["spine"] = moved("spine", out["pelvis"] @ v(BONES["spine"][1]), spine)
    chest = spine @ euler(bend * 0.5, p.get("chest_roll", 0), p.get("twist", 0) * 0.6)
    out["chest"] = moved("chest", out["spine"] @ v(BONES["chest"][1]), chest)
    # The head stays up and looks ahead however far the body leans.
    look = euler(p.get("look_down", 8), 0, p.get("look_turn", 0))
    out["neck"] = moved("neck", out["chest"] @ v(BONES["neck"][1]), chest.lerp(look, 0.55).to_quaternion().to_matrix())
    out["head"] = moved("head", out["neck"] @ v(BONES["head"][1]), look)

    for side, sign in (("_L", 1), ("_R", -1)):
        foot = p["feet"][side]
        heading = Matrix.Rotation(math.radians(sign * foot.get("toe_out", 0)), 3, "Z")
        rotation = heading @ Matrix.Rotation(math.radians(foot.get("pitch", 0)), 3, "X") @ Matrix.Rotation(math.radians(sign * foot.get("edge", 0)), 3, "Y")
        # "at" is where the blade meets the ice. Tipping the foot lifts it so the lowest bit of steel stays at that height.
        lowest = min((rotation @ Vector((0, y, z))).z for y, z in STEEL)
        ankle = v(foot["at"]) + rotation @ Vector((0, 0.0, ANKLE[2])) - Vector((0, 0, lowest))
        # With "kneel" at 1 the shin lies on the ice: "at" is the ankle itself, the shin and its pad face the way "front" says
        # and the skate follows them.
        kneel = foot.get("kneel", 0)
        ankle = ankle.lerp(v(foot["at"]), kneel)
        hip = out["pelvis"] @ v(BONES["thigh" + side][1])
        pole = v(foot["knee"]) if "knee" in foot else rotation @ Vector((0, -1, 0)) + Vector((sign * 0.15, 0, 0.1))
        knee, ankle, bend_way = solve(hip, ankle, THIGH, SHIN, pole, "leg")
        rest_pole = Vector((0, -1, 0))
        for name, start, end in (("thigh", hip, knee), ("shin", knee, ankle)):
            rest = v(BONES[name + side][2]) - v(BONES[name + side][1])
            facing = bend_way.lerp(v(foot["front"]), kneel) if kneel and name == "shin" else bend_way
            turned = frame(end - start, facing) @ frame(rest, rest_pole).transposed()
            out[name + side] = moved(name + side, start, turned)
        out["foot" + side] = moved("foot" + side, ankle, rotation.to_quaternion().slerp(turned.to_quaternion(), kneel).to_matrix())

    # The stick is placed by its heel and pointed back along "shaft".
    shaft = v(p["shaft"]).normalized()
    butt = v(p["heel"]) - shaft * STICK_LENGTH
    blade = v(p["blade"]) if "blade" in p else Vector((shaft.x, shaft.y, 0))
    rest_shaft, rest_blade = Vector((0, -math.cos(LIE), -math.sin(LIE))), Vector((0, -1, 0))
    stick = frame(shaft, blade) @ frame(rest_shaft, rest_blade).transposed()
    out["stick"] = Matrix.Translation(butt) @ stick.to_4x4()

    grips = {"_R": butt + shaft * p.get("top_hand", 0.05), "_L": butt + shaft * p.get("low_hand", 0.36)}
    for side, sign in (("_L", 1), ("_R", -1)):
        shoulder = out["chest"] @ v(BONES["upper_arm" + side][1])
        pole = v(p.get("elbow" + side, (sign * 0.9, 0.5, -0.5)))
        free = p.get("free_hand") if side == "_L" else None
        grip = v(free["at"]) if free else grips[side]
        thumb = v(free["thumb"]).normalized() if free else shaft
        reach = (grip - shoulder).normalized()
        # A hand can also say which way its fingers point.
        pointing = free.get("fingers") if free else p.get("fingers" + side)
        fingers = v(pointing) if pointing else None
        for _ in range(40):
            across = ((fingers or reach) - thumb * (fingers or reach).dot(thumb)).normalized()
            wrist = grip - across * GRIP
            elbow, wrist, bend_way = solve(shoulder, wrist, UPPER_ARM, FOREARM, pole, "arm" + side)
            # The hand follows the forearm and the forearm follows the hand. Going half way each time settles, where all the way can flip to and fro.
            reach = (reach + (wrist - elbow).normalized()).normalized()
        rest_pole = Vector((0, 1, 0))
        for name, start, end in (("upper_arm", shoulder, elbow), ("forearm", elbow, wrist)):
            rest = v(BONES[name + side][2]) - v(BONES[name + side][1])
            out[name + side] = moved(name + side, start, frame(end - start, bend_way) @ frame(rest, rest_pole).transposed())
        rest_hand = v(BONES["hand" + side][2]) - v(BONES["hand" + side][1])
        out["hand" + side] = moved("hand" + side, wrist, frame(across, thumb) @ frame(rest_hand, Vector((0, -1, 0))).transposed())
    return out


def key(rig, moves, at):
    rest = {bone.name: bone.matrix_local for bone in rig.data.bones}
    for bone in rig.pose.bones:
        target = moves[bone.name] @ rest[bone.name]
        if bone.parent:
            parent = moves[bone.parent.name] @ rest[bone.parent.name]
            local = rest[bone.parent.name].inverted() @ rest[bone.name]
            basis = local.inverted() @ parent.inverted() @ target
        else:
            basis = rest[bone.name].inverted() @ target
        location, rotation, _ = basis.decompose()
        bone.location = location
        if at > 0 and bone.rotation_quaternion.dot(rotation) < 0:
            rotation.negate()
        bone.rotation_quaternion = rotation
        bone.keyframe_insert("rotation_quaternion", frame=at)
        # Joints only rotate, apart from the body as a whole and the stick sliding in the hands.
        if bone.name in ("pelvis", "stick"):
            bone.keyframe_insert("location", frame=at)
        else:
            bone.location = (0, 0, 0)


def record(rig, name, seconds, function):
    """Samples function(0..1) into an animation."""
    global clip
    clip = name
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    rig.animation_data_create()
    rig.animation_data.action = action
    frames = round(seconds * FPS)
    for i in range(frames + 1):
        key(rig, pose(function(i / frames)), i)
    return action


def mix(a, b, t):
    """Blends two pose descriptions."""
    if isinstance(a, dict):
        return {k: mix(a[k], b[k], t) if k in a and k in b else (a.get(k, b.get(k))) for k in {**a, **b}}
    return tuple(np.array(a, dtype=float) * (1 - t) + np.array(b, dtype=float) * t) if isinstance(a, (tuple, list, np.ndarray)) else a * (1 - t) + b * t


def spelled_out(p):
    """Fills in what pose() would assume, so that poses which leave it out still blend smoothly with ones that don't."""
    shaft = v(p["shaft"]).normalized()
    return {"blade": (shaft.x, shaft.y, 0), "top_hand": 0.05, "low_hand": 0.36, "elbow_L": (0.9, 0.5, -0.5), "elbow_R": (-0.9, 0.5, -0.5), **p}


def sequence(*keys):
    """keys are (time, pose). Eases from each pose to the next, but goes straight through the ones marked (time, pose, True)."""
    through = [len(k) > 2 for k in keys]
    keys = [(time, spelled_out(p)) for time, p, *_ in keys]

    def at(t):
        for i, ((t0, a), (t1, b)) in enumerate(zip(keys, keys[1:])):
            if t <= t1:
                x = (t - t0) / (t1 - t0)
                if through[i + 1]:
                    x = x if through[i] else x * x
                else:
                    x = x * (2 - x) if through[i] else x * x * (3 - 2 * x)
                return mix(a, b, x)
        return keys[-1][1]
    return at


def cycle(*keys):
    """keys are (time, numbers) round a loop. Moves smoothly through them all without overshooting, so skates never dip into the ice."""
    times, values = np.array([k[0] for k in keys]), np.array([k[1] for k in keys], dtype=float)
    gaps = np.diff(np.append(times, times[0] + 1))[:, None]
    after = (np.roll(values, -1, axis=0) - values) / gaps
    before = np.roll(after, 1, axis=0)
    same_way = before * after > 0
    slopes = np.where(same_way, 2 * before * after / np.where(same_way, before + after, 1), 0)

    def at(t):
        t = (t - times[0]) % 1 + times[0]
        i = int(np.searchsorted(times, t, side="right")) - 1
        j, gap = (i + 1) % len(times), gaps[i]
        x = (t - times[i]) / gap
        return (values[i] * (1 + 2 * x) + slopes[i] * gap * x) * (1 - x) ** 2 + (values[j] * (3 - 2 * x) - slopes[j] * gap * (1 - x)) * x ** 2
    return at


def adjust(base, **changes):
    result = dict(base)
    result.update(changes)
    return result


# --- Skater ---

# The skater's blade lies flat when the shaft is 47 degrees from the ice, and the goalie's at about 62.
# Every skater pose tilts the pelvis the same amount, because the arms of one move often play over the legs of another.
READY = {
    "pelvis": (0, 0.16, 0.785), "lean": 30, "bend": 18, "twist": -10,
    "feet": {"_L": {"at": (0.19, -0.03, 0), "toe_out": 10, "edge": -4}, "_R": {"at": (-0.19, 0.06, 0), "toe_out": 12, "edge": -4}},
    "heel": (0.34, -0.96, 0.003), "shaft": (0.42, -0.58, -0.77), "low_hand": 0.40, "elbow_R": (-0.5, 1, 0), "fingers_R": (-0.03, -0.81, 0.59), "fingers_L": (-0.90, -0.24, -0.32),
}


def ready(t):
    breath = math.sin(t * 2 * math.pi)
    return adjust(READY, pelvis=(0, 0.16, 0.785 + 0.006 * breath), bend=18 - 1.5 * breath)


def skate(numbers, side, across):
    """A foot from (across, back, lift, toe_out, edge, pitch). across is 1 to measure towards the player's left and -1 for the right."""
    x, y, lift, toe_out, edge, pitch = numbers
    return {"at": (across * x, y, lift), "toe_out": toe_out, "edge": edge, "pitch": pitch}


# One leg's stride: it lands under the body, glides, pushes out and back until almost straight, then swings home low over the ice.
STRIDE = cycle((0.00, (0.06, -0.12, 0.0, 3, 3, 0)), (0.22, (0.07, -0.06, 0.0, 5, 0, 0)), (0.36, (0.17, 0.05, 0.0, 18, -13, 0)), (0.48, (0.38, 0.27, 0.0, 27, -27, 0)),
               (0.58, (0.62, 0.52, 0.0, 30, -38, 12)), (0.66, (0.62, 0.63, 0.05, 30, -32, 28)), (0.78, (0.38, 0.47, 0.065, 18, -15, 22)), (0.91, (0.13, 0.07, 0.035, 5, -1, 5)))

def stride(t):
    """One full skating cycle, a push from each leg. The body rides over the gliding skate and the shoulders turn against the hips."""
    reach = -math.cos(2 * math.pi * (t - 0.06))  # 1 when the left leg is stretched out and -1 for the right
    over = math.sin(2 * math.pi * (t + 0.05))  # 1 when the weight is on the left skate
    rise = math.cos(4 * math.pi * (t - 0.04))
    return adjust(READY, pelvis=(0.065 * over, 0.15, 0.755 + 0.014 * rise), bend=20 - 2 * rise, hip_roll=5 * reach, hip_turn=9 * reach,
                  twist=-10 - 15 * reach, chest_roll=-4 * reach + 3 * over, feet={"_L": skate(STRIDE(t), 1, 1), "_R": skate(STRIDE(t + 0.5), -1, -1)},
                  heel=(0.34 - 0.05 * reach + 0.03 * over, -0.97 - 0.02 * rise, 0.003))


def glide(t):
    sway = math.sin(2 * math.pi * t)
    return adjust(READY, pelvis=(0.012 * sway, 0.15, 0.765),
                  feet={"_L": {"at": (0.16, -0.13, 0), "toe_out": 3, "edge": -3}, "_R": {"at": (-0.16, 0.10, 0), "toe_out": 5, "edge": -4}},
                  heel=(0.34 + 0.03 * sway, -0.96, 0.003))


def lean(side):
    """A gliding turn: the body tips into it over the inside skate, which leads. side is 1 to turn left and -1 for right."""
    def at(t):
        sway = math.sin(2 * math.pi * t)
        inner, outer = ("_L", "_R") if side > 0 else ("_R", "_L")
        return adjust(READY, pelvis=(side * (0.22 + 0.008 * sway), 0.14, 0.725), hip_roll=side * 13, hip_turn=side * 6, chest_roll=side * 5, twist=-10 + side * 5,
                      feet={inner: {"at": (side * 0.10, -0.18, 0), "toe_out": 8, "edge": 17}, outer: {"at": (side * -0.17, 0.12, 0), "toe_out": -4, "edge": -22}},
                      heel=(0.34 + side * (0.23 if side > 0 else 0.15), -0.92, 0.003))
    return at


# Crossovers, measured towards the inside of the turn. The outer leg pushes, lifts over the inner skate and lands inside it.
CROSS_OUTER = cycle((0.00, (0.15, -0.24, 0.0, -10, -20, 0)), (0.18, (0.08, -0.14, 0.0, -6, -20, 0)), (0.34, (-0.10, 0.02, 0.0, 4, -26, 0)), (0.50, (-0.44, 0.28, 0.0, 14, -38, 10)),
                    (0.60, (-0.46, 0.36, 0.05, 14, -32, 20)), (0.76, (-0.17, 0.06, 0.12, 4, -20, 10)), (0.90, (0.07, -0.21, 0.08, -8, -20, 0)))
# The inner leg pushes underneath the body on its outside edge and comes back behind.
CROSS_INNER = cycle((0.45, (0.27, -0.10, 0.0, 8, 14, 0)), (0.64, (0.20, -0.01, 0.0, 6, 18, 0)), (0.80, (0.05, 0.14, 0.0, 0, 24, 0)), (0.96, (-0.21, 0.38, 0.0, -8, 32, 14)),
                    (1.05, (-0.19, 0.46, 0.05, -6, 24, 26)), (1.20, (0.08, 0.27, 0.06, 2, 14, 14)), (1.34, (0.25, -0.02, 0.03, 8, 12, 2)))


def crossover(side):
    """The powered turn. Keeps step with the stride so the two can be mixed."""
    def at(t):
        inner, outer = ("_L", "_R") if side > 0 else ("_R", "_L")
        if side > 0:
            t += 0.5
        push = math.sin(2 * math.pi * (t - 0.25))  # 1 when the outer leg is stretched out and -1 for the inner
        rise = math.cos(4 * math.pi * (t - 0.02))
        return adjust(READY, pelvis=(side * (0.25 - 0.03 * push), 0.13, 0.715 + 0.012 * rise), hip_roll=side * (15 - 4 * push), hip_turn=side * (4 - 9 * push),
                      chest_roll=side * (4 + 3 * push), twist=-10 + side * (4 + 10 * push), feet={inner: skate(CROSS_INNER(t), side, side), outer: skate(CROSS_OUTER(t), -side, side)},
                      heel=(0.34 + side * ((0.34 if side > 0 else 0.17) + 0.04 * push), -0.92, 0.003))
    return at


# Backwards: each skate in turn carves a C, out in front and back under the body, without leaving the ice.
C_CUT = cycle((0.00, (0.15, 0.08, 0.0, -2, -4, 0)), (0.13, (0.23, 0.02, 0.0, -26, -14, 0)), (0.27, (0.37, -0.17, 0.0, -14, -24, 0)), (0.40, (0.33, -0.31, 0.0, 14, -18, 0)),
              (0.54, (0.19, -0.23, 0.0, 16, -6, 0)), (0.76, (0.14, 0.00, 0.0, 3, -3, 0)))


def backward(t):
    push = math.sin(2 * math.pi * (t - 0.05))
    return adjust(READY, pelvis=(-0.045 * push, 0.19, 0.75), bend=8, hip_roll=3 * push, hip_turn=-7 * push, twist=-10 + 7 * push,
                  feet={"_L": skate(C_CUT(t), 1, 1), "_R": skate(C_CUT(t + 0.5), -1, -1)}, heel=(0.36 + 0.04 * push, -0.86, 0.003))


def stop(t):
    """Both skates turned across the way the player is going, dug in ahead of a body that leans back against it."""
    shudder = math.sin(4 * math.pi * t)
    return adjust(READY, pelvis=(0, 0.25, 0.715 + 0.004 * shudder), hip_turn=38, bend=14, twist=-34, hip_roll=-6,
                  feet={"_L": {"at": (0.17, 0.05 + 0.004 * shudder, 0), "toe_out": 68, "edge": 20}, "_R": {"at": (-0.08, -0.42 + 0.004 * shudder, 0), "toe_out": -76, "edge": -28}},
                  heel=(0.40, -0.86, 0.003))


def sprint(t):
    """Chasing without the puck: the top hand alone holds the stick, and the free arm swings against the legs."""
    p = stride(t)
    swing = 0.5 - 0.5 * math.cos(2 * math.pi * (t - 0.06))  # 1 with the left leg stretched out and the arm in front
    return adjust(p, bend=p["bend"] + 2, twist=-14 * (2 * swing - 1), heel=(0.16, -1.42, 0.003), shaft=(0.26, -0.78, -0.57), fingers_R=(-0.25, -0.65, -0.35), elbow_R=(-0.9, 0.5, -0.2),
                  elbow_L=(0.7, 0.8, 0.1), free_hand=mix({"at": (0.50, 0.24, 1.10), "thumb": (-0.5, 0.3, 0.8), "fingers": (0.25, 0.35, -0.9)}, {"at": (0.26, -0.62, 1.00), "thumb": (-0.3, 0.2, 0.9), "fingers": (-0.1, -0.95, 0.1)}, swing))


# The top hand rolls over, palm up, as a shot finishes.
ROLLED = (0.95, -0.15, 0.05)
# Shots use the legs too: the weight goes from the back skate, on the side of the blade, to the front one, and the back leg comes off the ice.
LOADED = {"pelvis": (0.08, 0.22, 0.755), "feet": {"_L": {"at": (0.28, 0.26, 0), "toe_out": 28, "edge": -6}, "_R": {"at": (-0.20, -0.24, 0), "toe_out": 8, "edge": -5}}}
PLANTED = {"pelvis": (-0.03, 0.03, 0.715), "feet": {"_L": {"at": (0.30, 0.48, 0), "toe_out": 32, "edge": -16, "pitch": 14}, "_R": {"at": (-0.16, -0.40, 0), "toe_out": 4, "edge": -3}}}
FINISHED = {"pelvis": (-0.09, -0.08, 0.735), "feet": {"_L": {"at": (0.22, 0.66, 0.34), "toe_out": 30, "edge": -8, "pitch": 58}, "_R": {"at": (-0.13, -0.36, 0), "toe_out": 4, "edge": 0}}}
WINDUP = adjust(READY, **LOADED, twist=30, bend=14, heel=(0.86, -0.30, 0.56), shaft=(0.84, 0.13, -0.50), blade=(0.5, 0.3, 0.8), low_hand=0.32, elbow_R=(-0.5, -0.3, -0.9), fingers_R=(0.48, -0.58, 0.66), fingers_L=(-0.35, -0.85, -0.38))
STRIKE = adjust(READY, **PLANTED, twist=-14, bend=24, heel=(0.34, -0.94, 0.003), shaft=(0.46, -0.52, -0.745), fingers_R=(0.25, -0.75, 0.55))
FOLLOW = adjust(STRIKE, **FINISHED, twist=-46, bend=12, heel=(-0.42, -1.30, 1.10), shaft=(-0.20, -0.94, 0.06), blade=(-0.3, -0.2, 0.9), fingers_R=ROLLED)
# A wrist shot never leaves the ice behind the player: the blade draws back, sweeps through and finishes low, pointing at the net.
DRAW = adjust(READY, **LOADED, twist=16, bend=20, heel=(0.58, -0.60, 0.003), shaft=(0.66, -0.26, -0.76), low_hand=0.36)
SNAP = adjust(READY, **PLANTED, twist=-20, bend=20, heel=(0.20, -1.06, 0.02), shaft=(0.32, -0.66, -0.786), low_hand=0.40, fingers_R=(0.35, -0.70, 0.45))
POINT = adjust(READY, **FINISHED, twist=-36, bend=14, heel=(-0.16, -1.48, 0.74), shaft=(-0.02, -0.96, -0.18), blade=(-0.35, -0.7, 0.35), low_hand=0.40, fingers_R=ROLLED)
PASS_BACK = adjust(READY, twist=8, heel=(0.58, -0.64, 0.01), shaft=(0.66, -0.26, -0.76))
PASS_THROUGH = adjust(READY, twist=-26, heel=(0.04, -1.08, 0.08), shaft=(0.20, -0.72, -0.80))


# On the bench: leaning forward a little, stick upright between the knees.
SEATED = {
    "pelvis": (0, 0.02, 0.56), "lean": 6, "bend": 24, "twist": 0, "look_down": 4,
    "feet": {"_L": {"at": (0.17, -0.42, 0), "toe_out": 10, "knee": (0.12, -1, 0.6)}, "_R": {"at": (-0.17, -0.38, 0), "toe_out": 12, "knee": (-0.12, -1, 0.6)}},
    "heel": (0.06, -0.62, 0.02), "shaft": (0.22, -0.10, -0.97), "blade": (0.8, -0.6, 0), "top_hand": 0.50, "low_hand": 0.76,
}
# On his feet behind the boards, with the stick held close and upright so it stays clear of them.
STANDING = adjust(SEATED, blade=(1, -0.05, 0), pelvis=(0, 0.06, 0.88), lean=8, bend=14, heel=(0.24, -0.30, 0.34), shaft=(0.26, -0.02, -0.96), top_hand=0.56, low_hand=0.80,
                  feet={"_L": {"at": (0.15, -0.02, 0), "toe_out": 10}, "_R": {"at": (-0.15, 0.05, 0), "toe_out": 12}})
# Over the boards with the knees pulled up.
TUCKED = adjust(READY, pelvis=(0, 0.12, 0.80), bend=30, heel=(0.55, -0.85, 0.55), shaft=(0.60, -0.66, -0.45),
                feet={"_L": {"at": (0.16, -0.26, 0.44), "toe_out": 8, "pitch": 14}, "_R": {"at": (-0.16, -0.06, 0.40), "toe_out": 8, "pitch": 24}})


def sit(t):
    """Breathing hard after a shift, and looking up and down the ice."""
    breath, look = math.sin(6 * math.pi * t), math.sin(2 * math.pi * t)
    return adjust(SEATED, bend=24 - 2 * breath, look_turn=16 * look)


def stand(t):
    shift = math.sin(2 * math.pi * t)
    return adjust(STANDING, pelvis=(0.02 * shift, 0.06, 0.88), look_turn=12 * shift)


def cheer(t):
    """Stick held high in one hand while the other punches the air. Only the upper body is used, so players can cheer as they skate."""
    pump = math.sin(4 * math.pi * t)
    return adjust(READY, bend=-28 - 3 * pump, twist=0, look_down=-12, fingers_R=None,
                  heel=(-0.60, -0.42, 2.42 + 0.05 * pump), shaft=(-0.30, -0.10, 0.93), blade=(-0.6, -0.5, 0.1), top_hand=0.38,
                  free_hand={"at": (0.44, -0.22, 1.80 + 0.08 * pump), "thumb": (-0.9, -0.3, 0.2)}, elbow_L=(0.9, 0.2, -0.6), elbow_R=(-0.9, 0.2, -0.6))


def fist_pump(t):
    """The stick trails in one hand and the other fist drives up from the hip."""
    pump = math.sin(4 * math.pi * t)
    up = 0.5 + 0.5 * pump
    return adjust(READY, bend=-14 - 8 * pump, twist=-8 + 10 * pump, look_down=-6,
                  heel=(-0.42, -0.98, 0.10 + 0.03 * pump), shaft=(0.03, -0.62, -0.665),
                  free_hand={"at": (0.36 - 0.04 * up, -0.34 - 0.10 * up, 0.98 + 0.46 * up), "thumb": (0.55, -0.1, 0.8), "fingers": (-0.2, -0.75, 0.35 + 0.5 * up)},
                  elbow_L=(0.6, 0.6, -0.9))


# --- Upright: easing off during play, and everything players do while play is stopped ---

# Off the puck and between whistles players stand up: nearly straight legs, one skate ahead of the other.
CRUISE = {
    "pelvis": (0, 0.08, 0.905), "lean": 13, "bend": 12, "twist": -6, "look_down": 5,
    "feet": {"_L": {"at": (0.20, -0.17, 0), "toe_out": 6, "edge": -3}, "_R": {"at": (-0.20, 0.15, 0), "toe_out": 9, "edge": -4}},
    "heel": (0.30, -0.90, 0.003), "shaft": (0.36, -0.50, -0.80), "low_hand": 0.24, "elbow_R": (-0.5, 1, 0), "fingers_R": (-0.03, -0.81, 0.59), "fingers_L": (-0.90, -0.24, -0.32),
}


def cruise(turn):
    """An easy glide. turn is 1 to curve left, -1 for right and 0 for straight on."""
    def at(t):
        sway = math.sin(2 * math.pi * t)
        breath = math.sin(4 * math.pi * t)
        feet = CRUISE["feet"]
        if turn:
            inner, outer = ("_L", "_R") if turn > 0 else ("_R", "_L")
            feet = {inner: {"at": (turn * 0.13, -0.20, 0), "toe_out": 7, "edge": 11}, outer: {"at": (turn * -0.20, 0.14, 0), "toe_out": -3, "edge": -14}}
        return adjust(CRUISE, pelvis=(0.028 * sway + 0.13 * turn, 0.08, 0.902 - 0.025 * abs(turn) + 0.004 * breath), bend=12 - breath, hip_roll=1.5 * sway + 8 * turn,
                      chest_roll=-1.5 * sway + 3 * turn, feet=feet, heel=(0.30 + 0.03 * sway + 0.12 * turn, -0.90, 0.003))
    return at


# Half-hearted pushes, to keep moving without hurrying. In step with the stride, so the two can be mixed.
STROLL = cycle((0.00, (0.09, -0.15, 0.0, 4, 2, 0)), (0.24, (0.10, -0.08, 0.0, 6, 0, 0)), (0.38, (0.18, 0.05, 0.0, 16, -8, 0)), (0.52, (0.32, 0.22, 0.0, 24, -18, 4)),
               (0.62, (0.42, 0.36, 0.02, 24, -20, 18)), (0.72, (0.36, 0.36, 0.05, 20, -14, 22)), (0.90, (0.15, -0.04, 0.03, 7, -1, 4)))


def stroll(t):
    reach, over = -math.cos(2 * math.pi * (t - 0.06)), math.sin(2 * math.pi * (t + 0.05))
    return adjust(CRUISE, pelvis=(0.055 * over, 0.09, 0.880 + 0.012 * math.cos(4 * math.pi * (t - 0.04))), lean=16, bend=13, hip_roll=3 * reach, hip_turn=6 * reach,
                  twist=-6 - 10 * reach, chest_roll=-2 * reach, feet={"_L": skate(STROLL(t), 1, 1), "_R": skate(STROLL(t + 0.5), -1, -1)}, heel=(0.30 - 0.04 * reach, -0.90, 0.003))


def wave(t, times=1, late=0.0):
    return math.sin(2 * math.pi * (times * t - late))


def one_handed(hand, thumb=(-0.25, -0.95, 0.1), fingers=(0.05, -0.15, -1), **changes):
    """Stick trailing in the top hand, with the other one free."""
    return adjust(CRUISE, **{**dict(heel=(0.0, -1.06, 0.003), shaft=(0.20, -0.60, -0.775), twist=0, fingers_R=(-0.10, -0.75, -0.20), elbow_R=(-0.8, 0.8, -0.3),
                                    elbow_L=(0.7, 0.8, -0.2), free_hand={"at": hand, "thumb": thumb, "fingers": fingers}), **changes})


# The clips from here to shove() are for the upper body only: the legs keep gliding.
def thighs(t):
    """Both hands on the stick, held across the thighs."""
    return adjust(CRUISE, lean=9, bend=11 - wave(t, 2), twist=5 * wave(t), heel=(0.82, -0.36, 0.86), shaft=(0.98, -0.08, -0.15), blade=(0.25, -0.95, 0.1), top_hand=0.32, low_hand=0.80,
                  elbow_L=(0.9, 0.7, 0), elbow_R=(-0.9, 0.7, 0), fingers_R=(-0.1, -0.55, -0.8), fingers_L=(-0.1, -0.75, 0.5))


def trail(t):
    sway = wave(t)
    return one_handed((0.38, -0.04 - 0.05 * sway, 0.83), bend=8 - wave(t, 2), twist=4 * sway, heel=(0.04 * sway, -1.06, 0.003))


def tap(side):
    """An arm held out for a glove tap, on the left (1) or the right (-1)."""
    def at(t):
        bump = 0.05 * wave(t, 2)
        if side > 0:
            return one_handed((0.62 + bump, -0.42, 1.34), thumb=(-0.35, 0.4, 0.85), fingers=(0.85, -0.5, 0.05), elbow_L=(0.6, 0.6, -0.7), twist=8, bend=6)
        return one_handed((0.36, -0.10, 0.85), heel=(-0.44, -1.05, 0.10), shaft=(0.12, -0.55, -0.83), elbow_R=(-0.6, 0.6, -0.7), fingers_R=(-0.95, -0.25, 0.0), twist=-8, bend=6)
    return at


def pat(t):
    """Tapping the goalie on the pads with the stick."""
    swing = 0.5 + 0.5 * wave(t, 2)
    return one_handed((0.40, -0.10, 0.88), heel=(0.02 + 0.10 * swing, -1.42, 0.30 + 0.10 * swing), shaft=(0.10, -0.80, -0.55), bend=16, look_down=16)


def hug(t):
    squeeze = wave(t, 2)
    return one_handed((0.24, -0.56 - 0.02 * squeeze, 1.46), thumb=(-0.4, 0.1, 0.9), fingers=(-0.65, -0.72, 0.1), elbow_L=(0.95, 0.1, -0.1), lean=14, bend=16 + 2 * squeeze, look_down=14, look_turn=10 * wave(t),
                      heel=(-0.44, -0.78, 2.62), shaft=(-0.06, -0.20, 0.97), blade=(-0.3, -0.9, 0.1), elbow_R=(-0.95, 0.1, -0.1), fingers_R=(0.6, -0.75, 0.1), top_hand=0.22)


def slump(t):
    """Head and shoulders down after a goal against."""
    return one_handed((0.33, -0.10, 0.80), bend=28 + 2 * wave(t, 2), look_down=40 + 4 * wave(t), look_turn=10 * wave(t), heel=(-0.03, -1.10, 0.003))


def shake(t):
    """'What did I do?' The head goes from side to side and the free hand is held out."""
    return one_handed((0.50, -0.42 - 0.04 * wave(t), 1.14 + 0.05 * wave(t, 2)), thumb=(0.75, 0.25, 0.35), fingers=(0.35, -0.85, 0.15), elbow_L=(0.6, 0.6, -0.8), look_turn=30 * wave(t, 2), look_down=6, bend=7)


def shove(t):
    """Gloves up, pushing with the stick held across the chest."""
    push = wave(t, 2) + 0.4 * wave(t, 3)
    return adjust(CRUISE, bend=15 + 4 * push, twist=12 * wave(t), look_down=4, heel=(0.76, -0.56 - 0.06 * push, 1.12), shaft=(0.97, -0.05, -0.12), blade=(0.2, -0.3, 0.9), top_hand=0.36, low_hand=0.92,
                  elbow_L=(0.8, 0.5, -0.5), elbow_R=(-0.8, 0.5, -0.5), fingers_R=(-0.1, -0.95, 0.2), fingers_L=(-0.1, -0.95, 0.2))


# A body check: he stops skating, sinks into bent knees with the shoulder turned in, drives up through the other man and settles again.
SUNK = adjust(READY, pelvis=(0, 0.14, 0.69), lean=34, bend=24, twist=14, look_down=2, feet={"_L": {"at": (0.22, -0.20, 0), "toe_out": 6, "edge": -4}, "_R": {"at": (-0.20, 0.16, 0), "toe_out": 14, "edge": -6}},
              heel=(0.52, -0.80, 0.36), shaft=(0.74, -0.44, -0.52))
DRIVEN = adjust(READY, pelvis=(0.02, 0.02, 0.80), lean=30, bend=12, twist=30, chest_roll=6, look_down=0, feet={"_L": {"at": (0.22, -0.22, 0), "toe_out": 8, "edge": -4}, "_R": {"at": (-0.24, 0.34, 0), "toe_out": 24, "edge": -16, "pitch": 8}},
                heel=(0.66, -0.70, 0.62), shaft=(0.88, -0.28, -0.36))


def battle(t):
    """Leaning on someone over the puck: bent low on wide skates, digging with short jabs of the stick."""
    push, dig = wave(t), wave(t, 3)
    return adjust(READY, pelvis=(0.03 * push, 0.16, 0.72 + 0.012 * wave(t, 2)), lean=36, bend=26 + 3 * wave(t, 2), twist=-4 + 7 * push, chest_roll=3 * push, look_down=20,
                  feet={"_L": {"at": (0.27, -0.10, 0), "toe_out": 16, "edge": -10}, "_R": {"at": (-0.27, 0.16, 0), "toe_out": 20, "edge": -10}},
                  heel=(0.28 + 0.05 * dig, -0.92 - 0.03 * push, 0.003))


def tired(t):
    """Bent over with the stick across the knees, getting his breath back."""
    breath = wave(t, 3)
    return adjust(CRUISE, pelvis=(0, 0.24, 0.83 + 0.008 * breath), lean=46, bend=26 - 3 * breath, twist=0, look_down=16 + 8 * wave(t),
                  feet={"_L": {"at": (0.27, -0.03, 0), "toe_out": 12, "edge": -6}, "_R": {"at": (-0.27, 0.03, 0), "toe_out": 12, "edge": -6}},
                  heel=(0.80, -0.32, 0.63), shaft=(0.985, 0.0, -0.10), blade=(0.1, -0.95, 0.1), top_hand=0.36, low_hand=0.90, elbow_L=(0.9, 0.5, 0.1), elbow_R=(-0.9, 0.5, 0.1),
                  fingers_R=(-0.1, -0.4, -0.9), fingers_L=(-0.1, -0.8, 0.4))


def lined_up(t):
    """A winger leaning in for the faceoff."""
    return adjust(READY, pelvis=(0.012 * wave(t), 0.20, 0.745), lean=36, bend=20 - wave(t, 2), heel=(0.32, -1.02, 0.003),
                  feet={"_L": {"at": (0.30, -0.10, 0), "toe_out": 14, "edge": -9}, "_R": {"at": (-0.30, 0.12, 0), "toe_out": 16, "edge": -9}})


def draw(t):
    """A centre over the dot, low and wide with a hand far down the stick."""
    return adjust(READY, pelvis=(0.015 * wave(t), 0.26, 0.69), lean=46, bend=28, twist=-4, look_down=26, heel=(0.16 + 0.03 * wave(t, 2), -1.02, 0.003), shaft=(0.36, -0.52, -0.775), low_hand=0.54,
                  feet={"_L": {"at": (0.42, -0.02, 0), "toe_out": 20, "edge": -14}, "_R": {"at": (-0.42, 0.04, 0), "toe_out": 20, "edge": -14}})


def hurt(t):
    """Bent over an arm held against the ribs, with one skate carrying the weight."""
    return one_handed((0.06, -0.36, 1.06), thumb=(-0.2, 0.2, 0.95), fingers=(-0.95, 0.2, 0.0), elbow_L=(0.9, 0.2, -0.4), pelvis=(-0.07 + 0.01 * wave(t), 0.14, 0.835), lean=26, bend=30 + 2 * wave(t, 2), chest_roll=8,
                      look_down=34, look_turn=6 * wave(t), heel=(-0.10, -1.16, 0.003),
                      feet={"_L": {"at": (0.17, 0.10, 0.03), "toe_out": 8, "pitch": 14}, "_R": {"at": (-0.15, -0.06, 0), "toe_out": 8, "edge": -2}})


def bench_tap(t):
    """Leaning over the boards with a glove out for the scorers going by."""
    bump = wave(t, 2)
    return adjust(STANDING, bend=20 + 2 * bump, look_down=10, heel=(0.06, -0.34, 0.08), free_hand={"at": (0.16, -0.68 - 0.03 * bump, 1.24 + 0.03 * bump), "thumb": (-0.3, 0.1, 0.9), "fingers": (0.0, -1, 0.05)}, elbow_L=(0.7, 0.5, -0.7))

# --- Goalie ---

GOALIE = {
    "pelvis": (0, 0.19, 0.73), "lean": 21, "bend": 46, "twist": 0, "look_down": 6, "top_hand": 0.51,
    "feet": {"_L": {"at": (0.33, 0.0, 0), "toe_out": 12, "edge": -6, "knee": (0.24, -1, 0), "kneel": 0}, "_R": {"at": (-0.33, 0.0, 0), "toe_out": 12, "edge": -6, "knee": (-0.24, -1, 0), "kneel": 0}},
    "heel": (-0.14, -0.84, 0.012), "shaft": (0.37, -0.32, -0.93), "blade": (1, -0.19, 0), "fingers_R": (-0.53, -0.85, 0.08),
    "free_hand": {"at": (0.52, -0.38, 0.94), "thumb": (-0.80, 0.10, 0.55), "fingers": (0.45, -0.45, 0.70)},
}


def goalie_ready(t):
    """Never quite still: shifts from skate to skate, bounces in the knees and keeps the glove working."""
    sway, bounce = math.sin(2 * math.pi * t), math.sin(4 * math.pi * t + 0.6)
    return adjust(GOALIE, pelvis=(0.030 * sway, 0.19 + 0.008 * bounce, 0.728 + 0.014 * bounce), bend=46 - 2 * bounce, hip_roll=2 * sway, chest_roll=-1.5 * sway,
                  heel=(-0.15 + 0.02 * sway, -0.83, 0.012),
                  free_hand=dict(GOALIE["free_hand"], at=(0.52 + 0.03 * sway, -0.38 - 0.015 * bounce, 0.94 + 0.03 * bounce)))


# Shuffling sideways: the back skate digs in and pushes, the front one slides away, then the back one closes up.
SHUFFLE_LEAD = cycle((0.00, (0.30, 0.0, 0.0, 10, -2, 0)), (0.45, (0.43, -0.02, 0.0, 14, -8, 0)), (0.80, (0.34, 0.0, 0.0, 11, -4, 0)))
SHUFFLE_PUSH = cycle((0.00, (0.27, 0.0, 0.0, 12, -8, 0)), (0.35, (0.46, 0.05, 0.0, 20, -22, 0)), (0.55, (0.43, 0.04, 0.012, 18, -14, 4)), (0.85, (0.28, 0.0, 0.006, 12, -8, 0)))


def shuffle(side):
    def at(t):
        lead, back = ("_L", "_R") if side > 0 else ("_R", "_L")
        wave = math.sin(2 * math.pi * (t - 0.12))
        feet = {lead: skate(SHUFFLE_LEAD(t), side, side), back: skate(SHUFFLE_PUSH(t), -side, -side)}
        for name, foot in feet.items():
            foot["knee"] = GOALIE["feet"][name]["knee"]
        return adjust(GOALIE, pelvis=(side * (0.02 + 0.045 * wave), 0.19, 0.715 - 0.012 * wave), hip_roll=side * 3 * wave, feet=feet,
                      heel=(-0.14 + side * 0.05 * wave, -0.86, 0.012), free_hand=dict(GOALIE["free_hand"], at=(0.52 + side * 0.03 * wave, -0.38, 0.94)))
    return at


def kneeling(across=0.0):
    """Both knees down, with the pads on their inner edges to make a wall along the ice."""
    return {side: {"at": (sign * 0.66 + across, -0.10, 0.137), "toe_out": 12, "edge": -6, "knee": (-sign * 0.25, -0.85, -0.55), "kneel": 1, "front": (sign * 0.26, -0.965, 0)}
            for side, sign in (("_L", 1), ("_R", -1))}


BUTTERFLY = adjust(GOALIE, pelvis=(0, 0.04, 0.482), lean=14, bend=16, heel=(-0.10, -0.66, 0.012), feet=kneeling(), free_hand=dict(GOALIE["free_hand"], at=(0.56, -0.40, 0.80)))
# The catching glove snaps out high to the left, the body following it.
GLOVE_SAVE = adjust(BUTTERFLY, pelvis=(0.10, 0.04, 0.485), feet=kneeling(0.09), hip_roll=5, chest_roll=9, twist=8, look_turn=22, heel=(-0.02, -0.68, 0.012),
                    free_hand=dict(GOALIE["free_hand"], at=(0.80, -0.36, 1.08), fingers=(0.55, -0.35, 0.80)), elbow_L=(0.6, 0.5, -0.9))
# The blocker and stick punch out to the right.
BLOCKER_SAVE = adjust(BUTTERFLY, pelvis=(-0.10, 0.04, 0.485), feet=kneeling(-0.09), hip_roll=-5, chest_roll=-9, twist=-8, look_turn=-22, heel=(-0.42, -0.58, 0.14), shaft=(0.26, -0.30, -0.88),
                      elbow_R=(-0.8, 0.5, -0.6), fingers_R=(-0.92, -0.05, -0.30), free_hand=dict(GOALIE["free_hand"], at=(0.42, -0.42, 0.82)))


GOALIE_SEATED = adjust(GOALIE, pelvis=(0, 0.02, 0.58), lean=6, bend=20, heel=(-0.10, -0.60, 0.012),
                       feet={"_L": {"at": (0.27, -0.50, 0), "toe_out": 8, "knee": (0.15, -1, 0.6)}, "_R": {"at": (-0.27, -0.50, 0), "toe_out": 8, "knee": (-0.15, -1, 0.6)}},
                       free_hand=dict(GOALIE["free_hand"], at=(0.34, -0.42, 0.78)))


def goalie_sit(t):
    breath = math.sin(2 * math.pi * t)
    return adjust(GOALIE_SEATED, bend=20 - 1.5 * breath)


GOALIE_STANDING = adjust(GOALIE, pelvis=(0, 0.10, 0.86), lean=8, bend=14, heel=(-0.09, -0.47, 0.012), top_hand=0.38,
                         feet={"_L": {"at": (0.22, 0.0, 0), "toe_out": 10}, "_R": {"at": (-0.22, 0.0, 0), "toe_out": 10}},
                         free_hand=dict(GOALIE["free_hand"], at=(0.42, -0.30, 1.05)))


def goalie_stand(t):
    return adjust(GOALIE_STANDING, bend=14 + math.sin(2 * math.pi * t))


def goalie_relax(t):
    """Play has stopped: he stands up, loosens his shoulders and looks around."""
    return adjust(GOALIE_STANDING, pelvis=(0.03 * wave(t), 0.10, 0.86), bend=13 + 2 * wave(t, 2), hip_roll=2 * wave(t), look_turn=22 * wave(t, 1, 0.2), look_down=8,
                  free_hand=dict(GOALIE["free_hand"], at=(0.44, -0.26, 1.08 + 0.02 * wave(t, 2))))


def goalie_slump(t):
    """Beaten: staring at the ice with his arms hanging."""
    return adjust(GOALIE_STANDING, pelvis=(0.02 * wave(t), 0.13, 0.84), lean=14, bend=26 + 2 * wave(t, 2), look_down=42, look_turn=8 * wave(t), free_hand=dict(GOALIE["free_hand"], at=(0.40, -0.30, 0.96)))


def goalie_cover(t):
    """Down on the ice with the glove over the puck."""
    return adjust(BUTTERFLY, pelvis=(0, 0.05, 0.478), lean=42, bend=38 + 2 * wave(t, 2), look_down=26 + 8 * wave(t), elbow_L=(0.8, 0.4, 0.3),
                  free_hand={"at": (0.20, -0.70, 0.17), "thumb": (-0.95, -0.1, 0.1), "fingers": (0.1, -0.95, -0.35)})


def goalie_raise(t):
    """Glove and stick in the air for a goal at the other end."""
    pump = wave(t, 2)
    return adjust(GOALIE_STANDING, bend=2, look_down=-6, heel=(-0.46, -0.66, 2.30 + 0.05 * pump), shaft=(-0.06, -0.20, 0.97), blade=(-0.7, -0.6, 0.1), fingers_R=(-0.4, -0.8, 0.4),
                  free_hand={"at": (0.46, -0.28, 1.74 + 0.07 * pump), "thumb": (-0.9, -0.2, 0.2), "fingers": (0.2, -0.3, 0.9)}, elbow_L=(0.9, 0.2, -0.6))


def save(pose):
    """Down in 0.18 seconds, there until the rebound is dealt with, and back up in half a second."""
    return sequence((0, GOALIE), (0.13, pose), (0.62, pose), (1, GOALIE))


def animate(rig, goalie):
    if goalie:
        record(rig, "ready", 2.0, goalie_ready)
        record(rig, "sit", 4.0, goalie_sit)
        record(rig, "stand", 4.0, goalie_stand)
        record(rig, "relax", 5.0, goalie_relax)
        record(rig, "slump", 4.0, goalie_slump)
        record(rig, "cover", 2.0, goalie_cover)
        record(rig, "raise", 1.2, goalie_raise)
        record(rig, "shuffle_left", 0.7, shuffle(1))
        record(rig, "shuffle_right", 0.7, shuffle(-1))
        record(rig, "save", 1.4, save(BUTTERFLY))
        record(rig, "glove", 1.4, save(GLOVE_SAVE))
        record(rig, "blocker", 1.4, save(BLOCKER_SAVE))
        posts.animate(rig, record, adjust, mix, spelled_out, GOALIE)
    else:
        record(rig, "ready", 2.0, ready)
        record(rig, "sit", 4.0, sit)
        record(rig, "stand", 4.0, stand)
        record(rig, "hop", 0.7, sequence((0, STANDING), (0.30, TUCKED), (0.60, TUCKED), (1, READY)))
        record(rig, "glide", 1.6, glide)
        record(rig, "lean_left", 1.6, lean(1))
        record(rig, "lean_right", 1.6, lean(-1))
        # These five take a step in time with each other.
        record(rig, "skate", 1.1, stride)
        record(rig, "sprint", 1.1, sprint)
        record(rig, "cross_left", 1.1, crossover(1))
        record(rig, "cross_right", 1.1, crossover(-1))
        record(rig, "backward", 1.1, backward)
        record(rig, "stop", 0.5, stop)
        # In step with each other, like the strides.
        record(rig, "cruise", 2.2, cruise(0))
        record(rig, "cruise_left", 2.2, cruise(1))
        record(rig, "cruise_right", 2.2, cruise(-1))
        record(rig, "stroll", 1.4, stroll)
        for name, seconds, function in (("thighs", 3.0, thighs), ("trail", 3.0, trail), ("tap", 0.8, tap(1)), ("tap_right", 0.8, tap(-1)), ("pat", 0.8, pat), ("hug", 1.6, hug), ("slump", 4.0, slump),
                                        ("shake", 2.0, shake), ("shove", 1.2, shove), ("tired", 4.0, tired), ("lined_up", 2.0, lined_up), ("draw", 1.6, draw), ("hurt", 3.0, hurt), ("bench_tap", 0.8, bench_tap)):
            record(rig, name, seconds, function)
        # Both shots leave the blade at 0.35 seconds, passes at 0.15 and saves are made at 0.17. skater_figure.gd lists these too.
        record(rig, "shoot", 0.8, sequence((0, READY), (0.25, WINDUP), (0.4375, STRIKE, True), (0.68, FOLLOW), (1, READY)))
        record(rig, "wrist", 0.8, sequence((0, READY), (0.24, DRAW), (0.4375, SNAP, True), (0.62, POINT), (0.70, POINT), (1, READY)))
        # The shoulder lands at 0.28 seconds.
        record(rig, "check", 0.9, sequence((0, READY), (0.22, SUNK), (0.38, DRIVEN), (0.52, DRIVEN), (1, READY)))
        record(rig, "battle", 1.8, battle)
        record(rig, "pass", 0.55, sequence((0, READY), (0.14, PASS_BACK), (0.42, PASS_THROUGH), (1, READY)))
        falls.animate(rig, record, sequence, adjust, READY, STICK_LENGTH)
        record(rig, "cheer", 1.2, cheer)
        record(rig, "fist_pump", 1.2, fist_pump)
