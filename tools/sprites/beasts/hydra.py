"""The hydra: a dark red beast on four legs with the body and the tail of the dragon, pale spines, and seven heads on long necks.

It is one figure on the skeleton in hydra_gait.py, looked at from each side. Its necks grow out of its chest, and each
is drawn round its own bones, so that whichever is nearest hides the others.
"""

import math

import numpy as np

from .bones import plus, turned
from .dragon import Spine, limb, rings
from .figure import Figure, Horn, Part, frame, lengthways
from .hydra_gait import moves

HIDE, RED, SHADE, LINE = (131, 80, 95), (164, 82, 88), (96, 66, 82), (46, 41, 21)
FAR, FAR_RED = (88, 62, 78), (116, 72, 86)
ORANGE, SPINE, CLAW = (232, 138, 62), (222, 174, 138), (214, 162, 128)
MOUTH, WHITE = (74, 34, 44), (236, 228, 212)
WIDE = 224

# As for the dragon, up to where its necks begin.
THICK = ((0, 1.2, 1.2, 1.2), (1, 2.6, 2.6, 2.6), (2, 4, 4, 4), (3, 5.5, 5.5, 5.5), (4, 7, 7, 7), (5, 8.5, 8.5, 8.5), (6, 10, 10, 10),
         (7, 11, 11.5, 12), (8, 10.5, 12, 12.5), (9, 12, 13, 13.5), (9.6, 10.5, 12, 12), (10, 6, 8, 7.5))
SKULL = [(-5, 3.4, 4, 4), (-2, 5.4, 5, 6), (2, 5.8, 4, 6.6), (6, 4.8, 3, 5.8), (10, 3.6, 2.8, 4.6), (14, 3.4, 3.4, 4.4), (17, 2.6, 3, 3.6), (18.6, 1.6, 2, 2.4)]
JAW = [(-4, 1, 3, 4), (-1, 1.4, 4.4, 5.4), (4, 1.2, 3.4, 5), (9, 1, 3, 4), (13, 1.2, 4, 3.6), (16, 0.8, 3.2, 2.4)]


def skin(part, low, high, step=0.5):
    """Its back is redder and its underside darker."""
    for u in np.arange(low, high - 0.01, step):
        end = min(high, u + step)
        part.patch([(-52, u), (-52, end), (0, end), (52, end), (52, u), (0, u)], RED, True)
        for side in (1, -1):
            part.patch([(side * 112, u), (side * 112, end), (side * 180, end), (side * 180, u)], SHADE, True)
    if low < 8 < high:
        # An orange patch on its belly.
        part.patch([(180 + 66 * math.cos(x), 8.1 + 0.6 * math.sin(x)) for x in np.arange(0, math.tau, 0.5)], ORANGE)


def neck(f, one, far, awake):
    """A neck with its head."""
    hide, red, shade = (FAR, FAR_RED, FAR) if far else (HIDE, RED, SHADE)
    root, middle, end = (one[part] for part in ("root", "middle", "head"))
    behind = tuple(a + (a - b) * 0.25 for a, b in zip(root, middle))
    throat = Horn(f, [behind, root, middle, end], [13, 13, 10, 8]).paint(hide, shade, (0, 1))
    # A red band along its front, which is its upper side where it lies.
    ahead = np.array(turned((1, 0, 0), one["turns"]))
    places, faces = [], []
    for place, before, after in ((root, behind, middle), (middle, root, end), (end, middle, end)):
        along = np.subtract(after, before)
        along = along / np.linalg.norm(along)
        out = ahead - along * ahead.dot(along) + np.array((0, 0, 0.35))
        out = out / (np.linalg.norm(out) or 1)
        faces.append(out[1] * f.cos - out[0] * f.sin)
        places.append(f.seen(np.array(place) + out * 2.8))
    if min(faces[:2]) > -0.3 or f.laid:
        throat.sketch.fill(throat.sketch.tube(places, [5, 4.4, 4]) & throat.sketch.inside(throat.mask), red)
    at = frame(end, one["turns"])
    jaw = frame(plus(end, turned((0, 0, -3), one["turns"])), (("right", -one["jaw"]),) + one["turns"])
    Part(f, lengthways(jaw), JAW, 0.85).paint(hide, shade, (0, 1), soft=True)
    if one["jaw"] > 8:
        Horn(f, [jaw((3, 0, 1.4)), jaw((13, 0, 1))], [5, 3], [4, 3]).paint(MOUTH, soft=True, ink=MOUTH)
    skull = Part(f, lengthways(at), SKULL, 0.85).paint(red, hide, (0, 2), soft=True)
    aside = abs(f.cos) > 0.1 or bool(f.laid)
    for side in (1, -1):
        # Its mouth, with fangs in the same dark tone, a pale brow over the eye, and its nostrils.
        out = turned((0.4, side * 0.9, 0), one["turns"])
        if out[1] * f.cos - out[0] * f.sin > -0.2 or f.laid:
            lip = ((18.4, 1, -2), (16, 4, -3), (10, 5, -2.2), (4, 6.6, -1.6), (1, 6.8, 0.6)) if aside else ((18.4, 0.5, -2), (16.5, 3.4, -3))
            Horn(f, [at((a, side * r, u)) for a, r, u in lip], [1.2, 1.2], [1.4, 1.4]).paint(LINE)
            for a, r in ((8, 5), (14.5, 4.2)):
                if a > 10 or aside:
                    Horn(f, [at((a, side * r, -2.4)), at((a, side * r, -5.2))], [2, 1.1], [1, 1]).paint(LINE)
            if awake and out[1] * f.cos - out[0] * f.sin > 0.2:
                Horn(f, [at((5, side * 5.4, 1.5)), at((7.8, side * 5, 1.1))], [3, 2.8], [3, 3]).paint(FAR_RED if far else WHITE, ink=LINE)
            else:
                Horn(f, [at((4.6, side * 5.8, 1.4)), at((8, side * 5, 1))], [1.4, 1.4], [3, 3]).paint(LINE)
            Horn(f, [at((1.4, side * 5.4, 4.6)), at((9, side * 4, 3))], [2, 1.8], [3, 3]).paint(red if far else SPINE, soft=True, ink=red if far else SPINE)
            Horn(f, [at((16, side * 2, 2)), at((16.6, side * 2, 1.8))], [1.3, 1.3], [2, 2]).paint(LINE)
    return skull


def figure(body, facing, awake=True, **stands):
    f = Figure(facing, LINE, **{"depth": 0.19, "feet": 113, "back": 8, "wide": WIDE, **stands})
    turn_of = dict(body["chest_turns"])["up"]
    front = plus(body["hips"], turned((moves.CHEST_LONG + 9, 0, moves.CHEST_HIGH + 2), body["chest_turns"]))
    spine = Spine(body, ((front, turn_of),))
    for low, high in ((0, 6.5), (6, 10)):
        part = Part(f, spine.place, rings(low, high, thick=THICK), 0.9).paint(HIDE, soft=True)
        skin(part, low, high)
    for u in np.arange(0.9, 9.4, 0.42) if abs(f.cos) > 0.1 else np.arange(4.9, 9.4, 1.0):
        top = float(np.interp(u, [row[0] for row in THICK], [row[1] for row in THICK]))
        size = float(np.interp(u, (0, 4, 7, 9.4), (3, 5.5, 6, 4)))
        Horn(f, [spine.place((top - 1.5, 0, u)), spine.place((top + size, 0, u - 0.14))], [5, 3.4, 1.2]).paint(SPINE, ORANGE, (0, 2))
    for (kind, side), leg in body["legs"].items():
        limb(f, leg, kind, f.near(leg["rest"]) < (0 if abs(f.cos) > 0.9 else -18), (HIDE, SHADE, FAR), (RED, CLAW, FAR_RED))
    for one in body["heads"]:
        neck(f, one, abs(f.sin) < 0.9 and one["side"] * f.cos < -0.1 and not f.laid, awake)
    return f


def hydra(facing, t, doing):
    return figure(moves.pose(t, doing), facing).finish()


def hydra_asleep(t):
    return figure(moves.pose(t, "asleep"), "east", False, depth=0.5, feet=98, back=0).finish()


def hydra_dead():
    """Fallen on its side, its legs towards us."""
    return figure(moves.pose(0, "dead"), "east", False, laid=(("ahead", 90), ("move", (0, 24, 12))), depth=0.6, feet=88, back=4).finish()
