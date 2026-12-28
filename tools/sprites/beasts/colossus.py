"""The bronze colossus: a giant statue of a warrior in helmet and plate, bronze all through: only its shade changes.

It is one figure, put together from round parts on the skeleton in gait.py and looked at from each side, so that every picture
shows the same body. The parts are filled flat, like the other beasts'.
"""

import math

import numpy as np

from flat_draw import Sketch

from . import EYE, gait
from .bones import plus, turned
from .figure import Figure, Part, between, frame

BRONZE, SHADE, FAR, LINE = (206, 148, 76), (162, 106, 54), (112, 74, 46), (58, 36, 26)
GLINT = (236, 190, 116)
DEEP = (132, 86, 48)  # What lies under its plates.
DARK = (34, 24, 24)



def side_of(side, places):
    """places on a limb of the right side, or the same ones on the left."""
    return [(side * d, up) for d, up in places]


def draw_leg(f, leg, side, far):
    """A leg in plate: one plate round the thigh, a cap on the knee, a greave with bands and a boot of narrow plates. What is
    under them is darker."""
    tone, shade = (FAR, None) if far else (BRONZE, SHADE)
    under = Part(f, between(leg["hip"], leg["knee"]), [(0.12, 7, 7.4, 7.2), (-0.5, 7, 7, 7), (-1.1, 5.4, 5.6, 5.6)])
    under.paint(FAR if far else DEEP)
    foot = frame(leg["ankle"], (("right", leg["pitch"]),))
    low, top = -gait.ANKLE_UP, -gait.ANKLE_UP + 3
    heel, toe = -gait.HEEL_BACK - 1, gait.TOE_AHEAD + 1
    points = [foot(p) for p in ((heel, -5.4, low), (heel, 5.4, low), (heel, -5, 1), (heel, 5, 1), (4, -5.4, 1), (4, 5.4, 1),
                                (8, -7, low), (8, 7, low), (toe, -4.6, low), (toe, 4.6, low), (toe - 1, -4.2, top), (toe - 1, 4.2, top))]
    mask = f.cover(points)
    f.sketch.part(mask, tone, LINE, shade, (0, 2))
    if not far:
        for a, wide, up in ((5, 5.6, 0.8), (9, 5.6, -1)):
            f.sketch.stroke([f.seen(foot(p)) for p in ((a - 1, -wide - 1, low), (a, -wide, up), (a, wide, up), (a - 1, wide + 1, low))], SHADE, f.sketch.inside(mask))
    shin = Part(f, between(leg["knee"], leg["ankle"]), [(-0.02, 7, 6.2, 7), (-0.2, 7.8, 7.4, 7.8), (-0.42, 7.4, 8, 7.8), (-0.74, 6, 6, 6.2), (-0.96, 6.8, 6.6, 7)])
    shin.paint(tone, shade, (2, 1))
    thigh = Part(f, between(leg["hip"], leg["knee"]), [(-0.08, 8.4, 8.6, 8.4), (-0.3, 9.2, 9, 8.8), (-0.6, 8.4, 8.2, 8), (-0.9, 7.2, 7, 7.2)])
    thigh.paint(tone, shade, (2, 1))
    knee = Part(f, between(leg["knee"], leg["ankle"]), [(0.26, 5, 0, 4.4), (0.12, 8.4, 0, 7), (-0.08, 9.6, 0, 7.8), (-0.24, 6.4, 0, 5)])
    knee.paint(tone, shade, (0, 2))
    if far:
        return
    round_ = range(-180, 181, 30)
    thigh.line([(d, -0.76) for d in round_], SHADE)
    thigh.line(side_of(side, [(18, -0.22), (16, -0.5)]), GLINT, False)
    for up in (-0.7, -0.84):
        shin.line([(d, up) for d in round_], SHADE)
    shin.line(side_of(side, [(16, -0.32), (14, -0.6)]), GLINT, False)
    knee.line(side_of(side, [(14, 0.08), (12, -0.06)]), GLINT, False)


def draw_upper_arm(f, arm, side, far):
    tone, shade = (FAR, None) if far else (BRONZE, SHADE)
    upper = Part(f, frame(arm["shoulder"], arm["upper_turns"]), [(1, 6.6, 6.6, 6.2), (-8, 7, 6.6, 6.2), (-15, 6.2, 6.2, 5.8), (-20, 5.8, 6, 5.6)])
    upper.paint(tone, shade, (2, 1))


def draw_shoulder(f, arm, side, far):
    """A plate over the shoulder with a tall spike at its outer end and a short one at the inner end."""
    lifted = tuple((about, 0.45 * by) if i < 2 else (about, by) for i, (about, by) in enumerate(arm["upper_turns"]))
    place = frame(arm["shoulder"], lifted)
    for aside, high in sorted(((7, 12), (-5, 7.5)), key=lambda spike: f.near(place((0, side * spike[0], 0)))):
        root, tip = [f.seen(place((a, side * aside, 1))) for a in (-3, 3)], f.seen(place((0, side * (aside + math.copysign(2.4, aside)), 4 + high)))
        middle = tuple((x + y) / 2 for x, y in zip(*root))
        x, y = tip[0] - middle[0], tip[1] - middle[1]
        x, y = 4.4 * x / math.hypot(x, y), 4.4 * y / math.hypot(x, y)
        mask = f.sketch.polygon([(middle[0] + y, middle[1] - x), tip, (middle[0] - y, middle[1] + x)])
        f.sketch.part(mask, FAR if far else GLINT, LINE, None if far else BRONZE, (1, 0))
    cap = Part(f, place, [(-7, 9, 9, 9), (-4, 10, 9.8, 10), (0, 10, 9.8, 10.2), (3, 8.8, 8.6, 9.4), (5, 6, 6, 7)], 0.72)
    cap.paint(FAR if far else BRONZE, None if far else SHADE, (0, 3))
    if far:
        return
    cap.line([(d, -3.4) for d in range(-180, 181, 30)], LINE)
    cap.line(side_of(side, [(-20, 1.6), (24, 1.6)]), GLINT, False)


def draw_forearm(f, arm, side, far):
    tone, shade = (FAR, None) if far else (BRONZE, SHADE)
    fore = Part(f, frame(arm["elbow"], arm["lower_turns"]), [(4, 5, 5, 4.8), (0, 7, 7, 6.6), (-5, 7.6, 7.4, 7.2), (-12, 6.8, 6.8, 6.6), (-17.5, 6.4, 6.4, 6.2)])
    fore.paint(FAR if far else SHADE)
    hand = Part(f, frame(arm["wrist"], arm["hand_turns"]), [(1, 5, 5, 4.6), (-2, 7.4, 6.4, 6), (-8, 8, 6.8, 6.6), (-12, 6.2, 5.4, 5.4)], 0.6)
    hand.paint(tone, shade, (0, 2))
    if far:
        return
    for up in (-1.5, -15):
        fore.line([(d, up) for d in range(-180, 181, 30)], LINE)
    fore.line(side_of(side, [(50, -4), (48, -11)]), GLINT, False)
    for up in (-4, -7):
        hand.line([(-50, up), (50, up)], LINE, False)


def draw_torso(f, body):
    chest = Part(f, frame(body["waist"], body["chest_turns"]),
                 [(11, 13.8, 12.6, 18.8), (13, 15, 12.6, 20), (18, 15, 13.6, 21), (22.5, 10.4, 11, 18), (26, 7, 7, 10), (28, 5, 5, 6)])
    chest.paint(BRONZE, SHADE, (1, 2))
    chest.line([(0, 23), (0, 11.5)], SHADE, False)
    for side in (1, -1):
        chest.line(side_of(side, [(2, 13.4), (30, 12.6), (56, 14), (72, 18)]), SHADE)
        chest.line(side_of(side, [(176, 9), (150, 11), (128, 17)]), SHADE)
        chest.line(side_of(side, [(26, 20), (30, 16)]), GLINT, False)
    chest.line([(180, 23), (180, 11.5)], SHADE, False)
    chest.line([(-60, 24), (0, 21), (60, 24)], LINE)


def draw_belly(f, body):
    """Its belly, darker under the armour of its chest and of its hips. It bends with the waist: its lower end goes
    with the hips and its upper one with the chest."""
    low, high = dict(body["hip_turns"]), dict(body["chest_turns"])

    def place(point):
        x = min(1.0, max(0.0, point[2] / 12))
        turns = tuple((about, low.get(about, 0) + (high.get(about, 0) - low.get(about, 0)) * x) for about in ("right", "ahead", "up"))
        return plus(body["hips"], turned(point, turns))

    belly = Part(f, place, [(-2, 9.6, 9.6, 14), (5, 9.6, 9.4, 13.6), (17, 11, 10.4, 16.4)])
    belly.paint(DEEP)
    for side in (1, -1):
        for up in (2.2, 6.2, 10.2):  # The muscles of its belly, in pairs.
            belly.patch(side_of(side, [(6, up), (34, up), (34, up + 3), (6, up + 3)]), SHADE, True)


def draw_loins(f, body):
    """What the thighs and the plate of the hips leave open between the legs."""
    place = frame(body["hips"], body["hip_turns"])
    mask = f.cover([place(p) for a in (8, -8) for p in ((a, -8, 0), (a, 8, 0), (a, -7, -5), (a, 7, -5), (a * 0.5, -3, -11), (a * 0.5, 3, -11))])
    f.sketch.part(mask, SHADE, LINE)


def draw_hips(f, body):
    """A plate round its hips."""
    place = frame(body["hips"], body["hip_turns"])
    plate = Part(f, place, [(-4.4, 10.2, 10.2, 15.4), (-2, 10.8, 10.6, 15.8), (1.6, 10.4, 10, 14.8)])
    plate.paint(BRONZE, SHADE, (0, 2))
    plate.line([(d, -1.2) for d in range(-180, 181, 30)], SHADE)


def draw_helm(f, start, turns, lit=True):
    place = frame(start, turns)
    helm = Part(f, place, [(-4, 9.4, 11.4, 10), (1, 9.8, 9.8, 9.4), (6, 11, 10.2, 10.2), (11, 11, 11, 10.4), (15.5, 9, 10, 8.8), (18.5, 5, 6.4, 5.4), (19.5, 1, 1, 1)], 0.9)
    # The crest stands along the middle of it, from the brow to the nape.
    inner = [(10, 14), (6, 18), (0, 19.5), (-6.2, 18), (-10.6, 13), (-11.4, 7), (-10.8, 1)]
    outer = [(13.6, 17), (8.4, 22.6), (-0.4, 24.4), (-9.4, 22.2), (-15.6, 15.6), (-17, 7), (-15, -3)]
    crest = np.zeros_like(helm.mask)
    for i in range(len(inner) - 1):
        crest |= f.cover([place((a, r, u)) for a, u in (inner[i], inner[i + 1], outer[i], outer[i + 1]) for r in (-2.6, 2.6)])

    def draw_crest():
        f.sketch.part(crest, SHADE, LINE)
        for (a, u), (b, v) in zip(inner, outer):
            r = 2.6 if f.near(place((0, 1, 0))) > f.near(place((0, 0, 0))) else -2.6
            f.sketch.stroke([f.seen(place((a, r, u))), f.seen(place((b, r, v)))], DEEP, f.sketch.inside(crest))

    behind = f.near(place((-1, 0, 8))) > f.near(place((1, 0, 8))) + 0.5
    if not behind:
        draw_crest()
    helm.paint(BRONZE, SHADE, (1, 2))
    # The slot of a warrior's helmet: eyes, and an opening down the middle.
    helm.patch([(-8, 5), (8, 5), (10, -3.4), (-10, -3.4)], DARK, True)
    for side in (1, -1):
        helm.patch(side_of(side, [(6, 5.4), (30, 4.4), (62, 6.6), (66, 8.6), (34, 9.2), (8, 8)]), DARK, True)
        if lit:
            helm.dots(side_of(side, [(d, up) for d in (28, 34, 40, 46) for up in (6, 7)]), EYE)
        helm.line(side_of(side, [(8, 9.6), (34, 10.8), (70, 9.8)]), LINE)
    helm.patch([(-5, 11), (5, 11), (4.4, 3.4), (-4.4, 3.4)], BRONZE, True)
    helm.line([(72, 6), (64, 1), (60, -3)], SHADE)
    helm.line([(-72, 6), (-64, 1), (-60, -3)], SHADE)
    if behind:
        draw_crest()


def figure(body, facing, lit=True, laid=(), without=()):
    """The colossus in a pose, from one side. without are the parts that lie elsewhere."""
    f = Figure(facing, LINE, laid)
    aside = abs(f.cos) > 0.3
    middle = f.near(body["waist"])
    legs = sorted(body["legs"].items(), key=lambda item: f.near(item[1]["hip"]) if aside else f.near(item[1]["knee"]))
    arms = sorted(((side, arm) for side, arm in body["arms"].items()), key=lambda item: f.near(item[1]["shoulder"]))

    def behind(a, b):
        return f.near(tuple((x + y) / 2 for x, y in zip(a, b))) < middle - 4

    def is_far(arm):
        return aside and f.near(arm["shoulder"]) < middle - 4

    for side, arm in arms:
        far = is_far(arm)
        if behind(arm["elbow"], arm["wrist"]):
            draw_forearm(f, arm, side, far)
        if behind(arm["shoulder"], arm["elbow"]):
            draw_upper_arm(f, arm, side, far)
            draw_shoulder(f, arm, side, far and abs(f.cos) > 0.9)
    for i, (side, leg) in enumerate(legs):
        if i == aside:  # Between the far leg and the near one, and behind both from the front.
            draw_loins(f, body)
        draw_leg(f, leg, side, aside and i == 0)
    draw_belly(f, body)
    draw_hips(f, body)
    draw_torso(f, body)
    over = [arm for side, arm in arms if not behind(arm["elbow"], arm["wrist"]) and f.near(arm["wrist"]) > middle + 7]
    if over and "helm" not in without:
        draw_helm(f, body["neck"], body["head_turns"], lit)
    for side, arm in arms:
        if not behind(arm["shoulder"], arm["elbow"]):
            draw_upper_arm(f, arm, side, is_far(arm))
        if not behind(arm["elbow"], arm["wrist"]) and ("forearm" not in without or is_far(arm)):
            draw_forearm(f, arm, side, is_far(arm))
        if not behind(arm["shoulder"], arm["elbow"]):
            draw_shoulder(f, arm, side, False)
    if not over and "helm" not in without:
        draw_helm(f, body["neck"], body["head_turns"], lit)
    return f


def colossus(facing, t, doing):
    sketch = figure(gait.pose(t, doing), facing).sketch
    return even(sketch) if facing in ("south", "north") and doing in ("stand", "attack") else sketch


def even(sketch):
    """The same to the pixel on both sides, for when both do the same."""
    out = Sketch()
    out.even(lambda whole: whole.over(sketch))
    return out


def colossus_asleep(t):
    """Standing as still as any statue, with no light in its eyes."""
    return even(figure(gait.pose(0, "stand"), "south", lit=False).sketch)


def colossus_dead():
    """Toppled on its back and broken: its head and a forearm have come off, and the light has gone out of its eyes."""
    s = Sketch()
    body = gait.pose(0, "stand")
    knee = body["legs"][-1]["knee"]
    body["legs"][-1]["knee"] = plus(knee, (3, 0, 0))
    arm = body["arms"][1]
    arm["upper_turns"] = (("ahead", 6), ("right", 8))
    laid = (("right", 90), ("move", (60, 0, 20)))
    f = figure(body, "east", laid=laid, without=("helm", "forearm"))
    # The cracks it broke along.
    for crack in ([(-2, 5), (4, 3), (-1, 0), (3, -4), (0, -8)], [(-39, 6), (-37, 2), (-40, -1), (-38, -4)]):
        f.sketch.stroke([(f.seen((0, 20, 64 + x))[0], 92 - y) for x, y in crack], LINE, f.sketch.inside(f.sketch.pixels[:, :, 3] > 0))
    s.over(f.sketch)
    # What came off lies before it.
    f = Figure("south", LINE, (("ahead", -68), ("move", (8, 47, 10))))
    draw_helm(f, (0, 0, 0), (("up", 4),), lit=False)
    s.over(f.sketch)
    f = Figure("south", LINE, (("ahead", -72), ("move", (18, -12, 9))))
    draw_forearm(f, {"elbow": (0, 0, 0), "wrist": (0, 0, -gait.FOREARM), "lower_turns": (("up", 20),), "hand_turns": (("up", 20),)}, 1, False)
    s.over(f.sketch)
    for x, y, tone in ((50, 112, BRONZE), (66, 117, DEEP), (44, 119, SHADE), (122, 111, BRONZE)):
        s.part(s.polygon([(x - 3, y), (x, y - 3), (x + 3, y - 1), (x + 2, y + 2), (x - 2, y + 2)]), tone, LINE)
    return s
