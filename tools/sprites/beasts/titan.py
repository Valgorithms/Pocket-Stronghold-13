"""The titan: a hunched black giant on two legs and two long arms, with a great round head, bare teeth, hooked claws and a warty back.

It is one figure on the skeleton in titan_gait.py, looked at from each side. It stands on three of its limbs and holds its
left hand before its chest.
"""

import math
import random

import numpy as np

from .bones import plus, turned
from .dragon import Spine, limb, rings
from .figure import Figure, Horn, Part, Solid, frame, lengthways
from .titan_gait import moves

HIDE, SHADE, FAR, LINE = (54, 48, 54), (40, 36, 42), (38, 34, 41), (20, 18, 22)
WARM, WARM_SHADE, RUST = (84, 67, 62), (64, 52, 51), (74, 57, 53)
WART, PALE, MOSS = (136, 111, 86), (186, 156, 112), (156, 144, 82)
CLAW, FAR_CLAW, TOOTH = (142, 112, 96), (74, 62, 62), (206, 182, 138)
WIDE, TALL, FEET = 200, 152, 129

# How thick it is from its rump (0) over the hips (1) and the middle (2) to the shoulders (3) and the neck (4): up, down and aside.
THICK = ((0, 4, 5, 6), (0.5, 9, 9, 11), (1, 12, 12, 13), (1.5, 18, 12, 16), (2, 27, 13, 20), (2.5, 32, 14, 23), (3, 29, 15, 23), (3.5, 17, 14, 17), (4, 7, 9, 9))
SKULL = [(-15, 5, 3, 7), (-11, 13, 7, 13), (-4, 18.5, 9, 16.5), (4, 20, 9, 17), (11, 18, 8.6, 16.5), (15.5, 13, 8, 14.5), (18, 7, 6.6, 11.5)]
JAW = [(-9, 1, 4, 8), (-5, 2, 7, 12.5), (2, 2, 8, 14), (9, 2, 8, 14), (14.5, 2, 7.4, 12.5), (17, 1.4, 6, 9.5)]
HINGE = (0, 0, -14.5)


def scattered(seed, count, low, high, wide):
    """Places on a skin, the same on its left and its right: how far round from the top, and how far along."""
    dice = random.Random(seed)
    spots = []
    while len(spots) < count:
        spot = (dice.uniform(3, wide), dice.uniform(low, high))
        if all(math.hypot((spot[0] - a) / 11, (spot[1] - b) / (high - low) * 9) > 1 for a, b in spots):
            spots.append(spot)
    return [(side * a, b, i) for i, (a, b) in enumerate(spots) for side in (1, -1)]


BACK_WARTS = scattered(7, 34, 0.5, 3.6, 78)
ARM_WARTS = [(d, u, i) for i, (d, u) in enumerate(((150, -0.1), (205, -0.18), (172, -0.3), (228, -0.36), (130, -0.4), (192, -0.5), (160, -0.64), (212, -0.7)))]
HEAD_WARTS = scattered(3, 30, -9, 17, 96)


def warts(part, places, tones):
    """Lumps two pixels wide, each with a darker foot."""
    inside = part.sketch.inside(part.mask)
    for degrees, along, i in places:
        if part.faces(degrees, along) > 0.15:
            x, y = part.spots([(degrees, along)])[0]
            tone = tones(degrees, i)
            for dx in (0, 1) if i % 3 else (0, 1, 2):
                part.sketch.dot(x + dx, y, tone, inside)
            part.sketch.dot(x + 1, y + 1, WARM_SHADE, inside)


def draw_head(f, body):
    at = frame(body["head"], body["head_turns"])
    jaw = frame(plus(body["head"], turned(HINGE, body["head_turns"])), (("right", -body["jaw"]),) + body["head_turns"])
    lower = Part(f, lengthways(jaw), JAW, 0.95).paint(WARM, WARM_SHADE, (0, 3), soft=False)
    lower.patch([(110, -8), (110, 2), (180, 4), (250, 2), (250, -8), (180, -8)], HIDE)
    # The dark of its mouth, and its teeth all the way round it.
    around = [(math.cos(math.radians(d)), math.sin(math.radians(d))) for d in range(-110, 111, 20)]
    mouth = Solid(f, [[at((1 + 13.6 * c, 13 * s, -7)) for c, s in around], [jaw((1 + 13 * c, 12.4 * s, 1)) for c, s in around]], False).paint(LINE)
    for side in (1, -1):
        last = None
        for degrees in range(6, 100, 13):
            c, s = math.cos(math.radians(degrees)), side * math.sin(math.radians(degrees))
            x, top, near = f.spot(at((1 + 13.6 * c, 13 * s, -8)))
            below = f.spot(jaw((1 + 13 * c, 12.4 * s, 4)))[1]
            if near < f.near(at((1, 0, -8))) or last is not None and abs(round(x) - last) < 3:
                continue
            last = round(x)
            # Square teeth, an upper and a lower one, with a dark line between them.
            top, below = round(top) + 1, round(below) + 1
            middle = (top + below + 1) // 2
            for y in range(top - 1, below + 1):
                for dx in (0, 1):
                    if y < min(middle, top + 4) or y > max(middle, below - 3):
                        mouth.sketch.dot(last - dx, y, TOOTH, mouth.sketch.inside(mouth.mask))
    skull = Part(f, lengthways(at), SKULL, 0.95).paint(WARM, WARM_SHADE, (0, 2))
    skull.patch([(100, -15), (100, -5), (75, -9), (60, -15)], HIDE)
    skull.patch([(-100, -15), (-100, -5), (-75, -9), (-60, -15)], HIDE)
    warts(skull, HEAD_WARTS, lambda degrees, i: PALE if i % 3 == 0 else WART)
    for ahead, side, up in ((18.4, 4.5, 8.5), (17, 9, 8), (17.4, 2.5, 12), (15.8, 7, 13), (14.4, 3, 16.5), (16.4, 11, 2)):
        for over in (side, -side):
            spot = at((ahead - 1, over, up))
            x, y, near = f.spot(spot)
            if near > skull.near[int(y), int(x)] - 3:
                skull.sketch.dot(x, y, WART, skull.sketch.inside(skull.mask))
                skull.sketch.dot(x + 1, y, WART, skull.sketch.inside(skull.mask))
    # Two holes for a nose, and none for eyes: only hollows.
    for side in (1, -1):
        Horn(f, [at((17, side * 1.6, 1.6)), at((17.2, side * 2, -0.8))], [2.6, 2.6], [2, 2]).paint(LINE)
        Horn(f, [at((14.6, side * 7, 6)), at((13.6, side * 9.6, 5.4))], [4, 3.4], [2, 2]).paint(WARM_SHADE, ink=WARM_SHADE)


def figure(body, facing, **stands):
    f = Figure(facing, LINE, **{"depth": 0.2, "feet": FEET, "back": 6, "wide": WIDE, "tall": TALL, **stands})
    turn_of = dict(body["chest_turns"])["up"]
    body["tail"] = [plus(body["hips"], turned((-9, 0, -7), body["hip_turns"]))]
    spine = Spine(body, ((body["neck"], turn_of),))
    trunk = Part(f, spine.place, rings(0, 4, 0.2, THICK), 0.95).paint(HIDE, SHADE, (0, 3), soft=True)
    # Its back is brown, with moss along the top.
    for u in np.arange(0.2, 3.8, 0.2):
        edge = 66 + 10 * math.sin(5 * u)
        trunk.patch([(-edge, u), (-edge, u + 0.2), (0, u + 0.2), (edge, u + 0.2), (edge, u), (0, u)], WARM, True)
    warts(trunk, BACK_WARTS, lambda degrees, i: MOSS if abs(degrees) < 34 else PALE if i % 4 == 0 else WART)
    # A row of lumps grows along its back, with a lower one on each side.
    for i, u in enumerate(np.arange(0.9, 3.5, 0.32)):
        for degrees, wide in ((0, 7 - 1.5 * (i % 2)), (24, 5 + i % 2), (-24, 5 + i % 2)):
            lump = trunk.at(degrees, trunk.ring(u + (0.16 if degrees else 0)), -1)
            Horn(f, [lump, plus(lump, (1.5, 0, 0.5))], [wide, wide - 1]).paint(MOSS if not degrees else WART, WARM_SHADE, (0, 2), soft=True)
    Horn(f, [spine.place((0, 0, 3.2)), body["neck"], body["head"]], [26, 22, 18]).paint(HIDE, soft=True)
    for (kind, side), leg in body["legs"].items():
        parts = limb(f, leg, kind, abs(f.sin) < 0.9 and side * f.cos < -0.1 and not f.laid, (HIDE, RUST, FAR), (HIDE, CLAW, FAR_CLAW), True)
        if kind == "arm":
            warts(parts[1], ARM_WARTS, lambda degrees, i: MOSS if i % 2 else WART)
    draw_head(f, body)
    return f


def titan(facing, t, doing):
    return figure(moves.pose(t, doing), facing).finish()


def titan_asleep(t):
    return figure(moves.pose(t, "asleep"), "southeast").finish()


def titan_dead():
    """Fallen on its side, its limbs towards us."""
    return figure(moves.pose(0, "dead"), "east", laid=(("ahead", 90), ("move", (0, 34, 14))), depth=0.6, feet=FEET - 26, back=4).finish()
