"""A goalie closing the short side: standing against the post, and down with the near pad along the ice (reverse VH).

Each side is one clip, and match/post_hug.gd picks the moment in it: he stands from 0 to STAND, goes down until DOWN, stays
there until LOW and is up again at the end. The near skate is in the same place all along, so it never leaves the post.
"""
import math

STAND, DOWN, LOW, UP = 1.6, 1.94, 3.54, 4.0
# How far from the middle of the figure the sole of the near skate is. PostHug.REACH has the same number.
REACH = 0.62
# From the ankle to the sole, with the skate lying on its side.
SOLE = 0.14
# How far his head is turned towards the post, in degrees. The game turns it on from there, see PostHug.LOOK.
LOOK = 40
# How far the near skate is lifted between the two poses.
LIFT = 0.095


def near_low(sign):
    """The near leg lies along the goal line with the pad on its edge, the skate against the post and the knee inside."""
    return {"at": (sign * (REACH - SOLE), -0.09, 0.137), "toe_out": 12, "edge": -6, "pitch": 0, "knee": (-sign * 0.22, -0.30, -0.36), "kneel": 1, "front": (sign * 0.10, -0.99, 0)}


def far_low(sign):
    """The other skate stays on its edge out to the side, ready to push back across."""
    return {"at": (-sign * 0.50, -0.02, 0), "toe_out": 26, "edge": -14, "pitch": 6, "knee": (-sign * 0.42, -1, 0.05), "kneel": 0, "front": (0, -1, 0)}


def animate(rig, record, adjust, mix, spelled_out, goalie):
    free = goalie["free_hand"]
    for side, sign in (("left", 1), ("right", -1)):
        near, far = ("_L", "_R") if sign > 0 else ("_R", "_L")
        # The glove seals the post on his left. On his right that is the blocker's job, with the stick in front of it.
        if sign > 0:
            standing_arms = {"heel": (-0.02, -0.66, 0.012), "shaft": (0.34, -0.26, -0.93), "elbow_L": (0.2, 1, -0.4), "free_hand": dict(free, at=(0.47, -0.36, 0.86), fingers=(0.20, -0.70, 0.65))}
            low_arms = {"heel": (-0.12, -0.58, 0.012), "shaft": (0.42, -0.28, -0.86), "elbow_L": (0.1, 1, -0.2), "free_hand": dict(free, at=(0.45, -0.34, 0.62), fingers=(0.15, -0.60, 0.75))}
        else:
            standing_arms = {"heel": (-0.18, -0.68, 0.012), "shaft": (0.30, -0.30, -0.93), "elbow_R": (-0.2, 1, -0.4), "free_hand": dict(free, at=(0.30, -0.46, 0.86))}
            low_arms = {"heel": (-0.10, -0.60, 0.012), "shaft": (0.38, -0.30, -0.86), "elbow_R": (-0.1, 1, -0.2), "free_hand": dict(free, at=(0.36, -0.44, 0.66))}
        # Standing, his hips are over his skates and not behind them, or his back would be in the crossbar.
        standing = spelled_out(adjust(
            goalie, pelvis=(sign * 0.20, -0.035, 0.75), lean=23, bend=36, hip_roll=sign * 4, hip_turn=sign * 12, twist=sign * 14, chest_roll=sign * 4, look_turn=sign * LOOK, look_down=6,
            feet={near: {"at": (sign * (REACH - 0.060), 0.02, 0), "toe_out": 8, "edge": -4, "pitch": 0, "knee": (sign * 0.10, -1, 0), "kneel": 0, "front": (sign * 0.10, -0.99, 0)},
                  far: {"at": (-sign * 0.16, -0.04, 0), "toe_out": 10, "edge": -4, "pitch": 0, "knee": (-sign * 0.14, -1, 0), "kneel": 0, "front": (0, -1, 0)}}, **standing_arms))
        low = spelled_out(adjust(
            goalie, pelvis=(sign * 0.15, 0.08, 0.462), lean=8, bend=20, hip_roll=sign * 7, hip_turn=0, twist=sign * 14, chest_roll=sign * 7, look_turn=sign * LOOK, look_down=4,
            feet={near: near_low(sign), far: far_low(sign)}, **low_arms))

        def at(t, standing=standing, low=low, sign=sign, near=near):
            time = t * UP
            if time <= STAND:
                share, breath = 0.0, math.sin(2 * math.pi * time / STAND)
            elif time < DOWN:
                # He drops quickly, and gets up with a push.
                share, breath = ((time - STAND) / (DOWN - STAND)) ** 1.5, 0.0
            elif time <= LOW:
                share, breath = 1.0, math.sin(2 * math.pi * (time - DOWN) / (LOW - DOWN))
            else:
                left = 1.0 - (time - LOW) / (UP - LOW)
                share, breath = left * left * (3 - 2 * left), 0.0
            p = mix(standing, low, share)
            # The skate comes up a little on the way, so that the toe of the pad swings over the ice and not through it.
            x, y, z = p["feet"][near]["at"]
            p["feet"][near]["at"] = (x, y, z + LIFT * math.sin(math.pi * share ** 1.3))
            return adjust(p, bend=p["bend"] + 1.2 * breath, look_turn=p["look_turn"] + 3 * sign * breath)

        record(rig, "post_" + side, UP, at)
