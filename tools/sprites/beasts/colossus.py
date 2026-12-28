"""The bronze colossus: a giant statue of a warrior in helmet, cuirass and greaves, green with age.

It is one figure, put together from round parts on the skeleton in gait.py and looked at from each side, so that every picture
shows the same body. The parts are filled flat, like the other beasts'.
"""

import math

import numpy as np

from flat_draw import Sketch, curve

from . import EYE, gait
from .gait import plus, turn, turned

BRONZE, SHADE, FAR, LINE = (206, 148, 76), (162, 106, 54), (112, 74, 46), (58, 36, 26)
GLINT = (236, 190, 116)
PATINA, PATINA_SHADE = (98, 164, 144), (70, 126, 114)
DARK = (34, 24, 24)

# How far each side is turned from the one in which it faces right.
VIEWS = {"east": 0, "northeast": 45, "north": 90, "northwest": 135, "west": 180, "southwest": -135, "south": -90, "southeast": -45}
MIDDLE, FEET = 72, 106
# How much lower on the picture what is a pixel nearer stands: on the ground as much as in the 2.5D view, so that a planted
# foot goes with the ground, and less from the hips up, which would look seen from above.
GROUND_DEPTH, BODY_DEPTH = 0.625, 0.26
STRIPS = 14  # Round its belt.


def hull(points):
    """The outline around points."""
    points = sorted(set((round(x, 3), round(y, 3)) for x, y in points))
    sides = []
    for row in (points, points[::-1]):
        side = []
        for p in row:
            while len(side) > 1 and (side[-1][0] - side[-2][0]) * (p[1] - side[-2][1]) <= (side[-1][1] - side[-2][1]) * (p[0] - side[-2][0]):
                side.pop()
            side.append(p)
        sides += side[:-1]
    return sides


class Figure:
    """A sketch of things that have a place and a depth. laid turns and moves the whole of it, for one that has fallen."""

    def __init__(self, facing, laid=()):
        self.sketch = Sketch()
        self.sideways, self.laid = VIEWS[facing], laid
        self.cos, self.sin = math.cos(math.radians(self.sideways)), math.sin(math.radians(self.sideways))

    def lay(self, point):
        for about, by in self.laid:
            point = plus(point, by) if about == "move" else turn(point, about, by)
        return point

    def near(self, point):
        a, r, _ = self.lay(point)
        return r * self.cos - a * self.sin

    def seen(self, point):
        a, r, u = self.lay(point)
        near = r * self.cos - a * self.sin
        depth = GROUND_DEPTH + (BODY_DEPTH - GROUND_DEPTH) * min(1.0, max(0.0, u / 45))
        return MIDDLE + a * self.cos + r * self.sin, FEET - u + near * depth

    def cover(self, points):
        return self.sketch.polygon(hull([self.seen(p) for p in points]))


class Part:
    """A round part: rings of (up, ahead, behind, aside), from one end to the other, in a frame of its own."""

    def __init__(self, figure, place, rings, square=0.8):
        self.figure, self.place, self.rings, self.square = figure, place, rings, square
        loops = [[self.at(d, i) for d in range(0, 360, 12)] for i in range(len(rings))]
        self.mask = np.zeros((128, 144), bool)
        for a, b in zip(loops, loops[1:]):
            self.mask |= figure.cover(a + b)

    def at(self, degrees, ring, out=0.0):
        """The spot so many degrees to the right of its front, at that ring or between two."""
        low = min(int(ring), len(self.rings) - 2)
        up, ahead, behind, aside = (x + (y - x) * (ring - low) for x, y in zip(self.rings[low], self.rings[low + 1]))
        c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
        c, s = (math.copysign(abs(v) ** self.square, v) for v in (c, s))
        return self.place(((ahead if c > 0 else behind) * c + (out if c > 0 else -out) * abs(c), aside * s + out * s, up))

    def ring(self, up):
        """The ring at that height."""
        for i, (a, b) in enumerate(zip(self.rings, self.rings[1:])):
            if min(a[0], b[0]) <= up <= max(a[0], b[0]):
                return i + (up - a[0]) / ((b[0] - a[0]) or 1)
        return 0 if abs(up - self.rings[0][0]) < abs(up - self.rings[-1][0]) else len(self.rings) - 1

    def faces(self, degrees, up):
        """Whether that spot is on the side that is seen, from 1 for the middle of it to -1."""
        ring = self.ring(up)
        middle = self.place((0, 0, up))
        spot = self.at(degrees, ring)
        whole = math.dist(self.figure.lay(spot), self.figure.lay(middle)) or 1
        return (self.figure.near(spot) - self.figure.near(middle)) / whole

    def paint(self, tone, shade=None, under=(1, 2), join=None):
        self.figure.sketch.part(self.mask, tone, LINE, shade, under, join)
        return self

    def spots(self, places):
        return [self.figure.seen(self.at(d, self.ring(up))) for d, up in places]

    def line(self, places, colour=SHADE, round_=True):
        """A line over its skin through places of (degrees, up), as far as it is seen."""
        places = curve(places) if round_ and len(places) > 2 else [(a[0] + (b[0] - a[0]) * i / 8, a[1] + (b[1] - a[1]) * i / 8)
                                                                  for a, b in zip(places, places[1:]) for i in range(9)]
        inside = self.figure.sketch.inside(self.mask)
        for a, b in zip(places, places[1:]):
            if self.faces(*a) > 0.12 and self.faces(*b) > 0.12:
                self.figure.sketch.stroke(self.spots([a, b]), colour, inside)

    def patch(self, places, colour=PATINA, sharp=False):
        """A patch of another colour on its skin, round places of (degrees, up)."""
        fine = curve(places, closed=True) if not sharp else [(a[0] + (b[0] - a[0]) * i / 6, a[1] + (b[1] - a[1]) * i / 6)
                                                          for a, b in zip(places, places[1:] + places[:1]) for i in range(6)]
        shown = [p for p in fine if self.faces(*p) > 0]
        if len(shown) > len(fine) / 5:
            self.figure.sketch.fill(self.figure.sketch.polygon(self.spots(shown)) & self.figure.sketch.inside(self.mask), colour)

    def dots(self, places, colour=LINE):
        inside = self.figure.sketch.inside(self.mask)
        for place in places:
            if self.faces(*place) > 0.2:
                self.figure.sketch.dot(*self.spots([place])[0], colour, inside)


def frame(start, turns):
    """Puts what is described from a joint where that joint is and turns it with it."""
    return lambda point: plus(start, turned(point, turns))


def between(start, end):
    """The same for a part that goes from one joint to the next: up is 0 at the first and -1 at the second."""
    down = np.subtract(end, start)
    long = np.linalg.norm(down)
    down = down / long
    ahead = np.array((1.0, 0, 0)) - down[0] * down
    ahead /= np.linalg.norm(ahead)
    right = np.cross(-down, ahead)
    return lambda point: tuple(np.array(start) + ahead * point[0] + right * point[1] - down * point[2] * long)


def side_of(side, places):
    """places on a limb of the right side, or the same ones on the left."""
    return [(side * d, up) for d, up in places]


def draw_leg(f, leg, side, far):
    tone, shade = (FAR, None) if far else (BRONZE, SHADE)
    thigh = Part(f, between(leg["hip"], leg["knee"]), [(0.1, 8.4, 8.4, 8.6), (-0.5, 8, 8, 8), (-1.02, 6.6, 6.2, 6.8)])
    thigh.paint(FAR if far else SHADE)
    foot = frame(leg["ankle"], (("right", leg["pitch"]),))
    low, top = -gait.ANKLE_UP, -gait.ANKLE_UP + 3
    heel, toe = -gait.HEEL_BACK - 1, gait.TOE_AHEAD + 1
    points = [foot(p) for p in ((heel, -5.4, low), (heel, 5.4, low), (heel, -5, 1), (heel, 5, 1), (4, -5.4, 1), (4, 5.4, 1),
                                (8, -7.6, low), (8, 7.6, low), (toe, -6.8, low), (toe, 6.8, low), (toe, -6.4, top), (toe, 6.4, top))]
    mask = f.cover(points)
    f.sketch.part(mask, tone, LINE, shade, (0, 2))
    if not far and f.near(plus(leg["ankle"], (1, 0, 0))) > f.near(leg["ankle"]) + 0.3:
        for aside in (-3.4, 0, 3.4):
            f.sketch.stroke([f.seen(foot((a, aside, u))) for a, u in ((9.5, top - 0.6), (toe - 0.2, low + 1.6))], LINE, f.sketch.inside(mask))
    shin = Part(f, between(leg["knee"], leg["ankle"]), [(0.2, 4.4, 4, 5), (0.08, 7.6, 6, 7.4), (-0.12, 8, 7, 8), (-0.4, 7.4, 8.2, 8), (-0.8, 5.8, 6, 6), (-1.02, 6.4, 6.4, 6.6)])
    shin.paint(tone, shade, (2, 1))
    if far:
        return
    shin.patch(side_of(side, [(-60, -0.62), (10, -0.74), (70, -0.6), (150, -0.72), (160, -1.02), (20, -1.02), (-70, -1.02)]))
    shin.line([(-46, 0.0), (0, -0.16), (46, 0.0)], LINE)
    shin.line([(0, -0.2), (0, -0.92)])
    shin.line(side_of(side, [(24, -0.24), (22, -0.5)]), GLINT, False)
    shin.line([(140, -0.2), (180, -0.6), (220, -0.2)])


def draw_upper_arm(f, arm, side, far):
    tone, shade = (FAR, None) if far else (BRONZE, SHADE)
    upper = Part(f, frame(arm["shoulder"], arm["upper_turns"]), [(1, 6.6, 6.6, 6.2), (-8, 7, 6.6, 6.2), (-15, 6.2, 6.2, 5.8), (-20, 5.8, 6, 5.6)])
    upper.paint(tone, shade, (2, 1))
    if not far:
        upper.patch(side_of(side, [(60, -8), (120, -7), (150, -14), (90, -17), (40, -13)]))


def draw_shoulder(f, arm, side, far):
    lifted = tuple((about, 0.45 * by) if i < 2 else (about, by) for i, (about, by) in enumerate(arm["upper_turns"]))
    cap = Part(f, frame(arm["shoulder"], lifted), [(-10, 10.4, 10.4, 10.2), (-5, 10.8, 10.6, 10.4), (0, 10, 9.8, 9.8), (4.5, 7.6, 7.4, 7.4), (6.5, 2, 2, 2)])
    cap.paint(FAR if far else BRONZE, None if far else SHADE, (0, 3))
    if far:
        return
    cap.patch(side_of(side, [(20, 2), (70, 4), (130, 3), (150, 0), (100, 0.6), (60, -0.5)]))
    for up in (-1, -5.6):
        cap.line([(d, up) for d in range(-180, 181, 30)], SHADE)
    cap.dots([(d, -7.2) for d in range(-160, 181, 40)])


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
    fore.patch(side_of(side, [(80, -5), (140, -6), (150, -12), (90, -11)]), PATINA_SHADE)
    for up in (-4, -7):
        hand.line([(-50, up), (50, up)], LINE, False)


def skirt_strips(f, body):
    """The strips of bronze that hang from its belt, the farthest first: each is pushed out by the thigh behind it."""
    place = frame(body["hips"], body["hip_turns"])
    out = []
    for i in range(STRIPS):
        degrees = 360 * (i + 0.5) / STRIPS
        c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
        leg = body["legs"][1 if s > 0 else -1]
        pushed = leg["knee"][0] - leg["hip"][0]
        push = (max(0, pushed - 5) if c > 0 else min(0, pushed + 5)) * abs(c) * 0.75

        def corner(turned_by, up, wide, more=0.0):
            a = math.radians(degrees + turned_by)
            return place((11.6 * wide * math.cos(a) + more, 18.4 * wide * math.sin(a), up))

        half = 180 / STRIPS
        points = [corner(-half, 3, 1), corner(half, 3, 1), corner(half, -13, 1.16, push * 0.85), corner(0, -16, 1.18, push), corner(-half, -13, 1.16, push * 0.85)]
        out.append((f.near(points[3]) - f.near(place((0, 0, -16))), i, points))
    return sorted(out)


def draw_strips(f, strips, far):
    for _, i, points in strips:
        mask = f.cover(points)
        if far:
            f.sketch.part(mask, FAR, LINE)
            continue
        f.sketch.part(mask, BRONZE, LINE, SHADE, (0, 3))
        if i in (1, 4, STRIPS - 5, STRIPS - 2):
            ends = [tuple(p[k] + (q[k] - p[k]) * 0.55 for k in range(3)) for p, q in ((points[0], points[4]), (points[1], points[2]))]
            f.sketch.fill(f.cover(ends + points[2:]) & f.sketch.inside(mask), PATINA_SHADE)
        middle = [(points[0][k] + points[1][k]) / 2 * 0.72 + points[3][k] * 0.28 for k in range(3)]
        f.sketch.dot(*f.seen(middle), LINE, f.sketch.inside(mask))


def draw_torso(f, body):
    chest = Part(f, frame(body["waist"], body["chest_turns"]),
                 [(-1, 11, 10.6, 17), (5, 11.6, 10.8, 17.8), (12, 15, 12.6, 20), (18, 15, 13.6, 21), (22.5, 10.4, 11, 18), (26, 7, 7, 10), (28, 5, 5, 6)])
    chest.paint(BRONZE, SHADE, (1, 2))
    for side in (1, -1):
        chest.patch(side_of(side, [(38, 22), (70, 24), (100, 20), (95, 11), (66, 13), (52, 17)]))
        chest.patch(side_of(side, [(180, 24), (150, 23), (140, 17), (160, 16), (180, 19)]))
    chest.line([(0, 23), (0, 1)], SHADE, False)
    for side in (1, -1):
        chest.line(side_of(side, [(2, 11.5), (30, 10), (56, 12), (72, 17)]))
        chest.line(side_of(side, [(6, 7.5), (30, 7.5)]), SHADE, False)
        chest.line(side_of(side, [(6, 3.5), (28, 3.5)]), SHADE, False)
        chest.line(side_of(side, [(176, 9), (150, 11), (128, 17)]))
        chest.line(side_of(side, [(26, 20), (30, 16)]), GLINT, False)
    chest.line([(180, 23), (180, 0)], SHADE, False)
    chest.line([(-60, 24), (0, 21), (60, 24)], LINE)


def draw_belt(f, body):
    belt = Part(f, frame(body["hips"], body["hip_turns"]), [(2, 12.4, 12, 18.8), (4.6, 12.2, 11.8, 18.4)])
    belt.paint(PATINA_SHADE)
    if belt.faces(0, 3) > 0.3:
        place = frame(body["hips"], body["hip_turns"])
        buckle = f.cover([place((13.4, r, u)) for r, u in ((-4.6, -1), (4.6, -1), (5.6, 3), (4, 6.4), (-4, 6.4), (-5.6, 3))])
        f.sketch.part(buckle, BRONZE, LINE)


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
        f.sketch.part(crest, PATINA, LINE)
        for (a, u), (b, v) in zip(inner, outer):
            r = 2.6 if f.near(place((0, 1, 0))) > f.near(place((0, 0, 0))) else -2.6
            f.sketch.stroke([f.seen(place((a, r, u))), f.seen(place((b, r, v)))], PATINA_SHADE, f.sketch.inside(crest))

    behind = f.near(place((-1, 0, 8))) > f.near(place((1, 0, 8))) + 0.5
    if not behind:
        draw_crest()
    helm.paint(BRONZE, SHADE, (1, 2))
    for side in (1, -1):
        helm.patch(side_of(side, [(100, 5), (150, 6), (160, -2), (110, -2)]))
    # The slot of a warrior's helmet: eyes, and an opening down the middle.
    helm.patch([(-8, 5), (8, 5), (10, -3.4), (-10, -3.4)], DARK, True)
    for side in (1, -1):
        helm.patch(side_of(side, [(6, 5.4), (30, 4.4), (62, 6.6), (66, 8.6), (34, 9.2), (8, 8)]), DARK, True)
        if lit:
            helm.dots(side_of(side, [(d, up) for d in (28, 34, 40, 46) for up in (6, 7)]), EYE)
        helm.line(side_of(side, [(8, 9.6), (34, 10.8), (70, 9.8)]), LINE)
    helm.patch([(-5, 11), (5, 11), (4.4, 3.4), (-4.4, 3.4)], BRONZE, True)
    helm.line([(72, 6), (64, 1), (60, -3)])
    helm.line([(-72, 6), (-64, 1), (-60, -3)])
    if behind:
        draw_crest()


def figure(body, facing, lit=True, laid=(), without=()):
    """The colossus in a pose, from one side. without are the parts that lie elsewhere."""
    f = Figure(facing, laid)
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
    strips = skirt_strips(f, body)
    draw_strips(f, strips[:7], True)
    for i, (side, leg) in enumerate(legs):
        draw_leg(f, leg, side, aside and i == 0)
    draw_strips(f, strips[7:], False)
    draw_torso(f, body)
    draw_belt(f, body)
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
    f = Figure("south", (("ahead", -68), ("move", (8, 47, 10))))
    draw_helm(f, (0, 0, 0), (("up", 4),), lit=False)
    s.over(f.sketch)
    f = Figure("south", (("ahead", -72), ("move", (18, -12, 9))))
    draw_forearm(f, {"elbow": (0, 0, 0), "wrist": (0, 0, -gait.FOREARM), "lower_turns": (("up", 20),), "hand_turns": (("up", 20),)}, 1, False)
    s.over(f.sketch)
    for x, y, tone in ((50, 112, BRONZE), (66, 117, PATINA), (44, 119, SHADE), (122, 111, BRONZE)):
        s.part(s.polygon([(x - 3, y), (x, y - 3), (x + 3, y - 1), (x + 2, y + 2), (x - 2, y + 2)]), tone, LINE)
    return s
