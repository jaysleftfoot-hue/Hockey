"""Falling over and getting up again. Both take as long as Contact.DOWN_TIME in sim/contact.gd."""

SECONDS = 2.6
# Which way the knees point: up with the foot on the ice, and down when kneeling or lying on the front.
UP, DOWN = (0, -1, 0.6), (0, -0.4, -1)


def feet(left, right):
    """Each foot is (x, y, height, pitch, toe_out, knee)."""
    return {side: {"at": foot[:3], "pitch": foot[3], "toe_out": foot[4], "edge": 0, "knee": foot[5]} for side, foot in (("_L", left), ("_R", right))}


def hand(at, thumb, fingers):
    return {"at": at, "thumb": thumb, "fingers": fingers}


def animate(rig, record, sequence, adjust, ready, stick_length):
    def stick(butt, way):
        size = sum(c * c for c in way) ** 0.5
        return {"heel": tuple(b + w / size * stick_length for b, w in zip(butt, way)), "shaft": way}

    # The ready stance with the lower hand described as a free one, so that it can let go of the stick.
    shaft = ready["shaft"]
    size = sum(c * c for c in shaft) ** 0.5
    grip = tuple(h - s / size * (stick_length - ready["low_hand"]) for h, s in zip(ready["heel"], shaft))
    start = adjust(ready, look_down=8, free_hand=hand(grip, shaft, ready["fingers_L"]),
                   feet={side: {**foot, "pitch": 0, "knee": (0.15 if side == "_L" else -0.15, -1, 0.1)} for side, foot in ready["feet"].items()})

    # Hit from the front: the skates shoot out and he lands on his backside, then on his back.
    rocked = adjust(start, pelvis=(0, 0.24, 0.74), lean=4, bend=4, look_down=-2, feet=feet((0.20, -0.22, 0.03, -14, 10, UP), (-0.19, -0.10, 0, -6, 12, UP)),
                    free_hand=hand((0.52, -0.34, 1.05), (-0.3, 0.2, 0.9), (0.4, -0.8, 0.2)), **stick((-0.30, -0.20, 1.02), (0.10, -0.84, -0.42)))
    sat = adjust(start, pelvis=(0, 0.24, 0.27), lean=-30, bend=26, look_down=-8, feet=feet((0.24, -0.56, 0.24, -34, 12, UP), (-0.20, -0.44, 0.16, -26, 14, UP)),
                 free_hand=hand((0.62, 0.36, 0.42), (-0.2, -0.9, 0.2), (0.4, 0.4, -0.8)), **stick((-0.48, -0.10, 0.62), (-0.18, -0.95, -0.25)))
    on_back = adjust(start, pelvis=(0, 0.16, 0.15), lean=-76, bend=22, look_down=-50, feet=feet((0.26, -0.66, 0.10, -52, 16, UP), (-0.20, -0.50, 0.24, -40, 16, UP)),
                     free_hand=hand((0.66, 0.34, 0.10), (0.1, -0.9, 0.2), (0.9, 0.2, -0.1)), **stick((-0.56, 0.18, 0.16), (-0.30, -0.95, -0.09)))
    sitting = adjust(start, pelvis=(0, 0.16, 0.16), lean=-8, bend=30, look_down=12, feet=feet((0.24, -0.54, 0.0, -18, 12, UP), (-0.18, -0.36, 0.0, -10, 14, UP)),
                     free_hand=hand((0.46, 0.34, 0.09), (0.1, -0.9, 0.2), (0.6, 0.5, -0.3)), **stick((-0.42, -0.26, 0.60), (-0.02, -0.93, -0.37)))

    # Hit from behind: he goes down on his hands and slides on his front.
    tripped = adjust(start, pelvis=(0, 0.02, 0.66), lean=52, bend=26, look_down=14, feet=feet((0.19, 0.16, 0.05, 22, 10, UP), (-0.19, 0.24, 0.03, 16, 12, UP)),
                     free_hand=hand((0.40, -0.74, 0.74), (-0.8, 0.0, 0.4), (0.1, -0.8, 0.5)), **stick((-0.26, -0.62, 0.78), (0.02, -0.90, -0.44)))
    diving = adjust(start, pelvis=(0, 0.06, 0.34), lean=74, bend=8, look_down=20, feet=feet((0.20, 0.72, 0.20, 58, 8, DOWN), (-0.18, 0.80, 0.16, 58, 8, DOWN)),
                    free_hand=hand((0.36, -0.86, 0.12), (-0.9, 0.0, 0.2), (0.1, -0.9, 0.3)), **stick((-0.30, -0.78, 0.18), (-0.04, -0.99, -0.10)))
    on_front = adjust(start, pelvis=(0, 0.06, 0.15), lean=84, bend=-10, look_down=30, feet=feet((0.20, 0.90, 0.10, 74, 10, DOWN), (-0.18, 0.90, 0.10, 74, 10, DOWN)),
                      free_hand=hand((0.40, -0.84, 0.07), (-0.9, 0.0, 0.2), (0.1, -0.95, 0.05)), **stick((-0.32, -0.76, 0.09), (-0.06, -0.99, -0.045)))
    crawling = adjust(start, pelvis=(0, 0.20, 0.45), lean=58, bend=14, look_down=24, feet=feet((0.17, 0.62, 0.11, 72, 6, DOWN), (-0.17, 0.62, 0.11, 72, 6, DOWN)),
                      free_hand=hand((0.30, -0.46, 0.08), (-0.9, 0.0, 0.2), (0.1, -0.9, 0.2)), **stick((-0.30, -0.42, 0.10), (-0.05, -0.99, -0.055)))

    # Both ways up go through one knee.
    kneeling = adjust(start, pelvis=(0, 0.14, 0.46), lean=26, bend=22, look_down=10, feet=feet((0.20, -0.20, 0.0, 0, 8, UP), (-0.17, 0.52, 0.10, 66, 6, DOWN)),
                      free_hand=hand((0.24, -0.34, 0.60), (-0.9, -0.1, 0.2), (0.1, -0.5, -0.8)), **stick((-0.30, -0.36, 0.70), (0.06, -0.90, -0.43)))
    rising = adjust(start, pelvis=(0.03, 0.14, 0.66), lean=38, bend=24, look_down=8, feet=feet((0.20, -0.14, 0.0, 0, 8, UP), (-0.18, 0.26, 0.02, 18, 10, UP)))

    up_again = ((0.76, kneeling), (0.89, rising), (1, start))
    record(rig, "fall_back", SECONDS, sequence((0, start), (0.06, rocked, True), (0.15, sat, True), (0.23, on_back), (0.44, on_back), (0.60, sitting), *up_again))
    record(rig, "fall_front", SECONDS, sequence((0, start), (0.07, tripped, True), (0.16, diving, True), (0.22, on_front), (0.42, on_front), (0.58, crawling), *up_again))
