"""The roc: a brown bird of prey the size of a house, always on the wing, with a golden beak, golden front edges to its wings and
golden feet stretched out in front of it.

It is one figure on the skeleton in roc_gait.py, looked at from each side. A wing is a sheet hung from its bones: every feather
has its place along them, and turns and folds with the bone that it grows from.
"""

import math

import numpy as np

from . import roc_gait
from .bones import plus, turned
from .figure import Figure, Horn, Part, Solid, between, frame, lengthways

BROWN, SHADE, LIGHT, LINE = (157, 132, 120), (131, 108, 104), (180, 154, 123), (59, 43, 49)
GREY = (118, 106, 102)
DARK, DARK_LIGHT = (94, 72, 91), (112, 100, 100)  # The wing and the thigh away from us.
EDGE, GOLD, GOLD_SHADE = (226, 172, 108), (246, 164, 58), (206, 120, 62)
WHITE = (244, 240, 230)
WIDE, TALL, FEET, ZOOM = 240, 184, 168, 1.18  # The picture: its wings reach high and far.

BODY = [(-21, 2.5, 3, 4), (-17, 5, 5.5, 6), (-10, 8, 8.5, 8.6), (-2, 9.6, 10.4, 10), (6, 9.6, 10.6, 10), (12, 8, 9.4, 8.6), (17, 5.8, 7, 6.6)]
SKULL = [(-7, 4.4, 5, 5), (-3, 6.4, 6, 6.6), (2, 6.8, 5.8, 6.8), (6, 5.6, 5, 5.6), (9, 3.8, 4, 4)]
# The feathers along a wing, from the body to its tip: on which bone and how far along it, how far back each points from its
# neighbour at the body (0) to the hand's own way (1), and how long it is.
FEATHERS = [("arm", 0.1, 0.0, 20), ("arm", 0.5, 0.02, 23), ("arm", 0.95, 0.05, 25), ("fore", 0.25, 0.08, 26), ("fore", 0.5, 0.13, 27),
            ("fore", 0.75, 0.2, 28), ("fore", 1.0, 0.3, 30), ("hand", 0.3, 0.44, 32), ("hand", 0.55, 0.6, 33), ("hand", 0.8, 0.77, 32),
            ("hand", 1.0, 0.93, 29)]


def wing(f, body, held, side, far, size=1.0):
    """The sheet of a wing with its feathers."""
    tone, light, low = (DARK, DARK_LIGHT, DARK) if far else (BROWN, LIGHT, SHADE)
    bones = {"arm": ("shoulder", "elbow"), "fore": ("elbow", "wrist"), "hand": ("wrist", "tip")}
    raised = {"arm": held["arm_up"], "fore": held["arm_up"] * 0.7 + held["hand_up"] * 0.3, "hand": held["hand_up"]}
    rows, tips = [], []
    for bone, part, way, long in FEATHERS:
        start, end = (held[name] for name in bones[bone])
        root = tuple(a + (b - a) * part for a, b in zip(start, end))
        back = 84 + (held["hand_back"] - 84) * way
        lift = raised[bone] * (0.92 if bone != "hand" else 1)

        def along(far_out, root=root, lift=lift, back=back):
            return plus(root, held["out"](far_out * size, lift, back))

        rows.append([along(x * long) for x in (-0.04, 0.2, 0.45, 0.78)])
        tips.append(along)
    # The sheet: its root lies inside the body, so that no gap opens there.
    first = tuple(np.add(rows[0][0], turned((2, -side * 5, 0), body["turns"])))
    inner = [tuple(np.add(p, turned((0, -side * 5, 0), body["turns"]))) for p in rows[0]]
    inner[0] = first
    sheet = Solid(f, [inner] + rows, False).paint(tone, soft=True)
    count = len(FEATHERS)
    for i, along in enumerate(tips):
        long = FEATHERS[i][3]
        finger = i >= count - 4
        widths = [5, 6, 5.4, 3] if finger else [6, 8.5, 8, 4]
        Horn(f, [along(long * 0.45), along(long * 0.8), along(long * (1.18 if finger else 1.0))], widths).paint(tone, soft=True)
        # A pale quill toward its end and a dark gap beside it.
        if not far:
            Horn(f, [along(long * 0.66), along(long * (1.05 if finger else 0.9))], [1.8, 1.8], [4.6, 3]).paint(LIGHT, soft=True, ink=LIGHT)
    # Short feathers in two rows over the long ones.
    if not far:
        for i in range(count - 1):
            a, b = (tips[k](FEATHERS[k][3] * 0.52) for k in (i, i + 1))
            low = tuple((x + y) / 2 + z for x, y, z in zip(a, b, np.subtract(tips[i](3), tips[i](0))))
            Horn(f, [a, low, b], [1.8, 1.8], [3, 3]).paint(SHADE, soft=True, ink=SHADE)
        # Dark gaps between the ends of the feathers.
        for i in range(count - 4):
            a, b = (tips[k](FEATHERS[k][3] * 0.86) for k in (i, i + 1))
            gap = tuple(x + (y - x) * 0.5 for x, y in zip(a, b))
            Horn(f, [gap, tuple(np.add(gap, np.subtract(tips[i](5), tips[i](0))))], [2, 2.2], [3.4, 3.4]).paint(DARK, soft=True, ink=DARK)
        # A grey patch behind its front edge.
        Horn(f, [tips[1](7), tips[3](7), tips[5](6)], [5, 6, 2], [1.6, 1.6]).paint(GREY, soft=True, ink=GREY)
    # The golden front edge.
    line = [held[name] for name in ("shoulder", "elbow", "wrist", "tip")]
    line[-1] = plus(line[-1], held["out"](3, held["hand_up"], held["hand_back"]))
    Horn(f, line, [6, 6, 5, 3], [1, 1]).paint(light, soft=True, ink=light)
    if not far:
        golden = [tuple((a + b) / 2 for a, b in zip(*line[:2]))] + line[1:]
        Horn(f, [plus(p, held["out"](-1.2, held["arm_up"], 90)) for p in golden], [2.6, 2.8, 2.8, 2.2], [3, 3]).paint(EDGE, soft=True, ink=EDGE)
    return sheet


def claw(f, leg, side, far):
    """A feathered thigh, and a golden foot that reaches out ahead with its toes spread."""
    Part(f, between(leg["hip"], leg["knee"]), [(0.35, 5, 5, 4), (0, 7.4, 7, 5.6), (-0.5, 6.4, 6, 5.4), (-1, 4.6, 4.6, 4.4), (-1.2, 3, 3, 3)]).paint(
        DARK if far else BROWN, None if far else SHADE, soft=True)
    gold = GOLD_SHADE if far else GOLD
    Horn(f, [leg["knee"], tuple((a + b) / 2 for a, b in zip(leg["knee"], leg["ankle"])), leg["ankle"]], [6, 4.6, 5]).paint(gold)
    foot = frame(leg["ankle"], (("right", leg["lies"]),))
    for ahead, aside in ((6.5, -4), (7.5, 0), (6.5, 4), (-5, 0)):
        Horn(f, [foot((0, 0, -0.5)), foot((ahead * 0.6, aside * 0.7, -1.4)), foot((ahead, aside, -4))], [4, 3.8, 2.8]).paint(gold)
        Horn(f, [foot((ahead, aside, -4)), foot((ahead * 1.02, aside, -7.4))], [2.4, 1.2]).paint(LINE)


def tail(f, body):
    """A fan of long feathers."""
    root = body["root"]
    for i in (-3, 3, -2, 2, -1, 1, 0):
        turns = (("up", 15 * i * body["fan"]),) + body["turns"]
        ends = [plus(root, turned((-x, 0, 0.3 * (3 - abs(i))), turns)) for x in (-4, 9, 18, 26 - abs(i))]
        Horn(f, ends, [6, 8, 8.4, 4.4]).paint(BROWN if i % 2 else SHADE, soft=True)


def head(f, body, awake):
    at = frame(body["head"], body["head_turns"])
    jaw = frame(plus(body["head"], turned((5, 0, -1.6), body["head_turns"])), (("right", -body["beak"]),) + body["head_turns"])
    # A crest of three feathers with golden tips, swept back.
    for aside, long in ((3.4, 0.7), (-3.4, 0.7), (0, 1.15)):
        places = [at((-1, aside * 0.8, 4.5)), at((-1 - 5 * long, aside, 4.5 + 5.5 * long)), at((-1 - 11 * long, aside * 1.2, 4.5 + 9 * long))]
        crest = Horn(f, places, [6.4, 4.8, 1.6]).paint(LIGHT, soft=True)
        crest.sketch.fill(crest.sketch.tube([f.seen(p) for p in crest.places[-9:]], [3, 1.6]) & crest.sketch.inside(crest.mask), EDGE)
    Horn(f, [jaw((-1, 0, -1.2)), jaw((4, 0, -1.6)), jaw((7, 0, -2))], [5, 4, 2]).paint(GOLD_SHADE)
    Part(f, lengthways(at), SKULL, 0.9).paint(BROWN, SHADE, (0, 2), soft=True)
    # The beak: hooked over the lower one.
    Horn(f, [at((5.5, 0, 0.6)), at((10, 0, 1)), at((13.6, 0, -1.6)), at((13.8, 0, -5.4))], [7.6, 6.6, 4.6, 1.8], [1, 1]).paint(GOLD, GOLD_SHADE, (0, 1))
    for side in (1, -1):
        out = turned((0.35, side * 0.94, 0), body["head_turns"])
        facing_us = out[1] * f.cos - out[0] * f.sin
        # From behind its wing would hide the white of its eye at every beat, and make it blink.
        if facing_us > 0.6 or f.laid:
            Horn(f, [at((3.6, side * 6, 1.4)), at((5.2, side * 5.4, 1.2))], [3.4, 3.2] if awake else [1.6, 1.6], [3, 3]).paint(WHITE if awake else LINE, ink=LINE)
        if facing_us > -0.1 or f.laid:
            Horn(f, [at((0.4, side * 6.2, 4)), at((7.4, side * 4.2, 2.2))], [1.8, 1.8], [4, 4]).paint(LINE)
            Horn(f, [at((9.6, side * 2.6, 1.6)), at((10.2, side * 2.6, 1.4))], [1.4, 1.4], [2.4, 2.4]).paint(LINE)


def figure(body, facing, awake=True, shadow=True, **stands):
    f = Figure(facing, LINE, **{"depth": 0.26, "feet": FEET, "wide": WIDE, "tall": TALL, "zoom": ZOOM, **stands})
    trunk = frame(body["middle"], body["turns"])
    body["root"] = trunk(roc_gait.TAIL_ROOT)
    tail(f, body)
    Part(f, lengthways(trunk), BODY, 0.95).paint(BROWN, SHADE, (0, 3), soft=True)
    # Its neck, thick with feathers.
    first, last = trunk((8, 0, 0)), body["head"]
    middle = plus(body["neck"], (0, 0, 1))
    Horn(f, [first, middle, last], [18, 15, 11.5]).paint(BROWN, soft=True)
    # Pale feathers on its breast.
    for ahead, aside, low in ((14, 0, -7.5), (11, 4.6, -8.4), (11, -4.6, -8.4), (7, 0, -11), (6, 6.6, -8.8), (6, -6.6, -8.8)):
        spot = [trunk((ahead + 1.6 - 1.6 * abs(x), aside + 1.8 * x, low)) for x in (-1, 0, 1)]
        Horn(f, spot, [1.7, 1.7], [6, 6]).paint(LIGHT, soft=True, ink=LIGHT)
    turned_away = abs(f.sin) < 0.9  # Seen from its front or its back, neither side is the far one.
    for side in (1, -1):
        far = turned_away and awake and side * f.cos < 0
        wing(f, body, body["wings"][side], side, far, 1.0 if awake or f.laid else 0.8)
        claw(f, body["claws"][side], side, far)
    head(f, body, awake)
    picture = f.finish()
    # Marks run out to the edge of what they lie on: the line around it all goes over them.
    whole = picture.pixels[:, :, 3] > 0
    picture.fill(whole & ~picture.inside(whole), LINE)
    if shadow:
        # Where it is over the ground.
        rows, columns = np.ogrid[:f.tall, :f.wide]
        x, y = f.seen((body["middle"][0], 0, 0))
        there = ((columns + 0.5 - x) / 29) ** 2 + ((rows + 0.5 - y) / 8) ** 2 < 1
        picture.pixels[there & (picture.pixels[:, :, 3] == 0)] = LINE + (70,)
    return picture


def roc(facing, t, doing):
    return figure(roc_gait.pose(t, doing), facing)


def roc_asleep(t):
    """Perched, with folded wings and its head sunk on its breast."""
    return figure(roc_gait.pose(t, "asleep"), "southeast", False)


def roc_dead():
    """On its back with its wings flung out."""
    return figure(roc_gait.pose(0, "dead"), "east", False, False, laid=(("ahead", 180), ("move", (0, 0, 14))), depth=0.5, feet=FEET - 52)
