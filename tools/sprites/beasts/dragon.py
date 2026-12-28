"""The dragon: long and green, without wings, with an upright neck, rosy plates down its throat and belly, spines along its back,
two long horns and a heavy lower jaw, deepest at its chin.

It is one figure on the skeleton in dragon_gait.py, looked at from each side. One line runs through it from the tip of its tail
to its head, and its skin, plates and spines all go by that line.
"""

import math

import numpy as np

from .bones import on_toes, plus, turned
from .dragon_gait import moves
from .figure import Figure, Horn, Part, Solid, between, frame, lengthways

HIDE, SHADE, FAR, LINE = (143, 149, 59), (112, 108, 66), (74, 82, 62), (46, 41, 21)
PLATE, PLATE_LINE = (244, 176, 152), (207, 122, 96)
SPINE, GOLD = (250, 190, 168), (228, 198, 102)
HORN, HORN_SHADE, TIP = (176, 150, 124), (126, 104, 104), (250, 226, 180)
WIDE = 208  # The picture: it is longer than the other beasts.
MOUTH, WHITE = (112, 46, 44), (252, 244, 232)

# How thick it is along its line: how far up, down and to each side the skin is, from the tip of the tail (0) over its root (6),
# the hips (7), the middle of the back (8), the shoulders (9) and the foot of the neck (10) to the middle of the neck and the head.
THICK = ((0, 1.2, 1.2, 1.2), (1, 2.6, 2.6, 2.6), (2, 4, 4, 4), (3, 5.5, 5.5, 5.5), (4, 7, 7, 7), (5, 8.5, 8.5, 8.5), (6, 10, 10, 10),
         (7, 11, 11.5, 12), (8, 10.5, 12, 12.5), (9, 11, 12.5, 12.5), (10, 9.5, 11, 10.5), (11, 7.5, 8, 8), (12, 6.5, 7, 7))
SKULL = [(-7, 4, 6, 6), (-2, 8, 8, 9.5), (5, 9, 8, 10.5), (11, 7, 7, 8.4), (17, 4.6, 6, 6.6), (24, 4.5, 5.5, 7), (28, 3, 4, 5)]
JAW = [(-2, 2, 3, 7), (5, 2, 4.5, 8), (11, 2, 4.6, 7), (16, 2, 5.4, 6.2), (20, 1.8, 7.4, 5.4), (23.5, 1.5, 8.4, 4.2), (25.5, 1, 5.6, 3)]
HINGE = (1, 0, -5)


class Spine:
    """The line through it and the frame of each spot of it."""

    def __init__(self, body):
        hip, chest = (dict(body[part])["up"] for part in ("hip_turns", "chest_turns"))
        hips = body["hips"]
        shoulders = plus(hips, turned((moves.CHEST_LONG - 2, 0, moves.CHEST_HIGH + 2), body["chest_turns"]))
        middle = plus(tuple((a + b) / 2 for a, b in zip(hips, shoulders)), (0, 0, 1))
        self.points = np.array(list(reversed(body["tail"][:7])) + [hips, middle, shoulders, body["neck"], body["throat"], body["head"]])
        self.faces = [0] * 7 + [hip, (hip + chest) / 2, chest, chest, (chest + body["faces"]) / 2, body["faces"]]
        self.count, self.spots = len(self.points) - 1, {}

    def spot(self, u):
        """Where the line is at u, and which way right and up are there."""
        if u in self.spots:
            return self.spots[u]
        i = min(max(int(u), 0), self.count - 1)
        x = u - i
        a, b, c, d = (self.points[min(max(k, 0), self.count)] for k in range(i - 1, i + 3))
        place = 0.5 * (2 * b + (c - a) * x + (2 * a - 5 * b + 4 * c - d) * x * x + (3 * b - a - 3 * c + d) * x ** 3)
        ahead = 0.5 * ((c - a) + 2 * (2 * a - 5 * b + 4 * c - d) * x + 3 * (3 * b - a - 3 * c + d) * x * x)
        ahead /= np.linalg.norm(ahead)
        yaw = math.radians(np.interp(u, range(self.count + 1), self.faces))
        aside = np.array((-math.sin(yaw), math.cos(yaw), 0))
        aside -= ahead * aside.dot(ahead)
        aside /= np.linalg.norm(aside)
        self.spots[u] = tuple(tuple(map(float, v)) for v in (place, aside, np.cross(ahead, aside)))
        return self.spots[u]

    def place(self, point):
        """Where what is so far above it, to its right and along it is."""
        above, right, u = point
        spot, aside, up = self.spot(u)
        return tuple(p + a * right + b * above for p, a, b in zip(spot, aside, up))


def rings(low, high, step=0.25):
    out = []
    for u in np.arange(low, high + step / 2, step):
        out.append((u, *(float(np.interp(u, [row[0] for row in THICK], [row[k] for row in THICK])) for k in (1, 2, 3))))
    return out


def skin(part, low, high, step=0.5):
    """The lower half of its hide is darker, and plates lie across its throat and belly, as far as its hind legs."""
    for u in np.arange(low, high - 0.01, step):
        end = min(high, u + step)
        under = 150 if u >= 7 else 180
        for side in (1, -1):
            part.patch([(side * 74, u), (side * 74, end), (side * under, end), (side * under, u)], SHADE, True)
    for u in np.arange(max(low, 7), high - 0.01, step):
        end = min(high, u + step)
        part.patch([(130, u), (130, end), (180, end), (230, end), (230, u), (180, u)], PLATE, True)
    for u in np.arange(max(low, 7) + step, high - 0.01, step):
        part.line([(130, u), (180, u), (230, u)], PLATE_LINE)


def limb(f, leg, kind, far):
    """A leg with its foot. They grow into the body and into each other without a line."""
    tone, shade = (FAR, None) if far else (HIDE, SHADE)
    up, heel, ball = leg["sole"]
    wide, toe = (6, 10) if kind == "arm" else (6, 11)
    foot = on_toes(leg["ankle"], leg["pitch"], up, ball, toe)
    if kind == "arm":
        upper = [(0.3, 5, 5, 4), (0.1, 8, 7.5, 6), (-0.3, 8, 7.5, 6.2), (-0.75, 5.5, 5.5, 5), (-1.1, 4.5, 4.5, 4.5)]
        lower = [(0.1, 4.5, 5, 4.5), (-0.4, 4.4, 4.6, 4.2), (-0.8, 3.6, 3.6, 3.7), (-1.08, 3.4, 3.4, 3.8)]
    else:
        upper = [(0.4, 6, 6, 4), (0.15, 9.5, 9, 7), (-0.3, 10, 8.5, 7.5), (-0.75, 7.5, 6, 6), (-1.12, 5, 4.6, 4.6)]
        lower = [(0.1, 5, 5, 4.6), (-0.4, 4.4, 5, 4.4), (-0.8, 3.5, 4, 3.7), (-1.08, 3.4, 3.6, 3.6)]
    # The foot below its ankle, and its flat toes.
    sole = Part(f, between(leg["ankle"], foot((ball - 2, 0, 2.5 - up))), [(0.15, 3, 3, 3.4), (0, 3.5, 3.6, 3.7), (-0.6, 3.4, 3.4, 4), (-1, 3, 3, 4.6)])
    sole.paint(tone, soft=True)
    Solid(f, [[foot((a, r, z)) for r, z in ((-w, -up), (w, -up), (w * 0.8, top), (-w * 0.8, top))]
              for a, w, top in ((ball - 6, wide - 2, 3 - up), (ball - 3, wide, 5 - up), (toe - 2, wide, 4 - up), (toe, wide * 0.8, 2 - up))]
          ).paint(tone, shade, (0, 1), True)
    parts = [Part(f, between(leg["joint"], leg["ankle"]), lower).paint(tone, soft=True),
             Part(f, between(leg["root"], leg["joint"]), upper).paint(tone, soft=True)]
    if not far:
        # Its limbs are darker behind.
        for part in parts + [sole]:
            top = 0.0 if part is parts[1] else part.rings[0][0]
            part.patch([(105, top), (100, -0.5), (105, part.rings[-1][0]), (180, part.rings[-1][0]), (255, part.rings[-1][0]), (260, -0.5), (255, top), (180, top)],
                       SHADE, True)
    for x in (-5, 0, 5):
        Horn(f, [foot((toe - 5, x * 0.8, 4 - up)), foot((toe, x, 2.6 - up))], [4.6, 4.4]).paint(FAR if far else GOLD)
        Horn(f, [foot((toe, x, 2.4 - up)), foot((toe + 4.5, x * 1.15, 0.6 - up))], [3.6, 1.4]).paint(HORN_SHADE if far else HORN)


def draw_head(f, body, awake):
    head = frame(body["head"], body["head_turns"])
    jaw = frame(plus(body["head"], turned(HINGE, body["head_turns"])), (("right", -body["jaw"]),) + body["head_turns"])
    tilted = lengthways(head)
    for side in (1, -1):
        # A long horn that sweeps up and back, and a shorter one behind the cheek.
        for line, widths in ((((2, 5, 6), (-6, 8, 12), (-10, 11, 20), (-9, 12.5, 28)), [7, 6.2, 4.8, 1.8]), (((-3, 8.5, 0), (-10, 12, 3), (-16, 13.5, 8)), [5.6, 4.4, 1.6])):
            places = [head((a, side * r, u)) for a, r, u in line]
            horn = Horn(f, places, widths).paint(HORN, HORN_SHADE, (1, 1))
            if widths[0] > 6:
                horn.sketch.fill(horn.sketch.tube([f.seen(p) for p in horn.places[-9:]], [3, 1.6]) & horn.sketch.inside(horn.mask), TIP)
    # The lower jaw, and what is seen between the jaws.
    Part(f, lengthways(jaw), JAW, 0.8).paint(HIDE, SHADE, (0, 3), soft=True)
    if body["jaw"] > 8:
        edge = [(4, 7), (12, 6.4), (19, 5.2), (23, 3)]
        round_ = [(a, r) for a, r in edge] + [(24, 0)] + [(a, -r) for a, r in reversed(edge)]
        Solid(f, [[jaw((a, r * 0.85, 1.5)) for a, r in round_], [head((a, r * 0.9, -5)) for a, r in round_]], False).paint(MOUTH, soft=True, ink=MOUTH)
    skull = Part(f, tilted, SKULL, 0.8).paint(HIDE, SHADE, (0, 2))
    for side in (1, -1):
        # Fangs along the upper jaw, in one dark tone: pale ones blink as the head moves.
        for a, r, long in ((9, 7.5, 3), (14, 7, 3.4), (19, 6.2, 3.4), (24, 5, 4)):
            Horn(f, [head((a, side * r, -4.5)), head((a, side * r, -4.5 - long))], [2.6, 1.2]).paint(LINE)
        # An angry golden brow over a pale eye, and golden nostrils.
        out = turned((0.5, side * 0.87, 0), body["head_turns"])
        if out[1] * f.cos - out[0] * f.sin > -0.55 or f.laid:
            Horn(f, [head((a, side * r, u)) for a, r, u in ((8, 9.4, 2.6), (12.4, 8, 1.6))], [4.6, 4] if awake else [2, 2],
                 [2.5, 3]).paint(WHITE if awake else LINE, ink=LINE)
            Horn(f, [head((12, side * 8.9, 1.7)), head((12.6, side * 8.6, 1.5))], [2.2, 2.2], [3.5, 3.5]).paint(LINE)
        Horn(f, [head((0, side * 8.4, 8)), head((7, side * 9.2, 7)), head((14, side * 6.2, 4.6))], [3.4, 4, 2.6], [1, 3, 3]).paint(GOLD)
        Horn(f, [head((25.5, side * 3, 3.6)), head((26.5, side * 3, 3.2))], [2, 2], [2, 2]).paint(LINE)
    return skull


def figure(body, facing, awake=True, **stands):
    f = Figure(facing, LINE, **{"depth": 0.19, "feet": 113, "back": 22, "wide": WIDE, **stands})
    spine = Spine(body)
    for low, high in ((0, 6.5), (6, 10), (9.5, 12)):
        part = Part(f, spine.place, rings(low, high), 0.9).paint(HIDE, soft=True)
        skin(part, low, high)
    # Spines along the back, the biggest over the hips, and one at the tip of the tail.
    # Seen from its front or its back they stand behind each other, and fewer of them are drawn.
    for u in np.arange(0.9, 11.9, 0.42 if abs(f.cos) > 0.1 else 1.0):
        top = float(np.interp(u, [row[0] for row in THICK], [row[1] for row in THICK]))
        size = float(np.interp(u, (0, 4, 7, 9, 12), (4, 6.5, 6.5, 5, 5)))
        Horn(f, [spine.place((top - 1.5, 0, u)), spine.place((top + size, 0, u - 0.12))], [5.4, 3.6, 1.2]).paint(SPINE, PLATE_LINE, (0, 2))
    Horn(f, [spine.place((0, 0, 0.3)), spine.place((1, 0, -0.0)), plus(spine.place((0, 0, 0)), (1, 0, 8))], [4, 5, 1.4]).paint(SPINE, PLATE_LINE, (1, 0))
    for (kind, side), leg in body["legs"].items():
        limb(f, leg, kind, f.near(leg["rest"]) < (0 if abs(f.cos) > 0.9 else -18))
    draw_head(f, body, awake)
    return f


def dragon(facing, t, doing):
    return figure(moves.pose(t, doing), facing).finish()


def dragon_asleep(t):
    return figure(moves.pose(t, "asleep"), "east", False, depth=0.5, feet=98, back=0).finish()


def dragon_dead():
    """Fallen on its side, its legs towards us."""
    return figure(moves.pose(0, "dead"), "east", False, laid=(("ahead", 90), ("move", (0, 24, 12))), depth=0.6, feet=92, back=4).finish()
