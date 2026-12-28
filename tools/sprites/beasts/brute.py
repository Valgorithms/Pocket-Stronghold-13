"""A forgotten beast: a huge eyeless brute with great horns, its ribs on the outside.

It is one figure on the skeleton in brute_gait.py, looked at from each side. Its left matches its right, and each bone keeps its
place and its curve while the beast turns: there is one rib, bent round a body like a barrel, and it grows from the same spike
in every picture.
"""

import math

import numpy as np

from flat_draw import Sketch, curve

from . import BONE, BONE_SHADE, brute_gait
from .bones import on_toes, plus, turned
from .figure import NOWHERE, Figure, Horn, Part, Solid, between, frame, lengthways

HIDE, SHADE, FAR, LINE = (152, 142, 160), (116, 106, 126), (82, 74, 94), (38, 32, 46)
MOUTH, GUM = (96, 34, 44), (150, 66, 70)

# The body as a barrel that lies along the spine: how far ahead of the hips each hoop is, and how far it goes up, down and to a side.
BARREL = [(-20, 6, 12, 12), (-16, 13, 18, 20), (-9, 21, 21, 26), (1, 28, 22, 30), (13, 33.5, 22, 32), (26, 36.5, 19, 33), (38, 35, 13, 31), (47, 29, 5, 25),
          (52, 22, -2, 17)]
# The spikes along the middle of the back, from the rump to the shoulders. A pair of ribs grows from each of the three in the middle.
SPIKES = (-15, -6, 4, 14, 27)
RIBBED = SPIKES[1:4]
# The rib: how far round the barrel it goes, in degrees from the top, how far it sweeps back on its way down and how far
# forward its tip comes again.
ROUND, BACK, TIP = 128, 5, 3
RIB_OVER = 6.0  # What stands out from the skin by less than this does not hide a rib.
SKULL = [(-7, 6, 9, 14), (0, 13, 11, 19), (8, 16, 11.5, 20.5), (17, 15, 11.5, 20.5), (27, 10, 11, 19.5), (35, 5, 10.5, 17), (39, 1, 9, 12)]
JAW = [(-2, 2, 6, 13), (6, 3, 11, 18), (16, 3, 12.5, 18.5), (27, 3, 11.5, 17), (33, 3, 9, 14), (36, 2, 5, 9)]
HINGE = (0, 0, -8)
HORN = ((2, 13, 7), (9, 30, 8), (21, 39, 19), (23, 33, 34))
TUSK = ((6, 17, -9), (13, 24, -15), (22, 28, -14), (27, 27, -5))


def barrel(body):
    """Where a spot of the body is. The spine twists, so that its rump goes with the hips and its shoulders with the chest."""
    hip, chest = body["hip_turns"], body["chest_turns"]
    roll, lean, yaw = (dict(chest)[about] for about in ("ahead", "right", "up"))

    def place(point):
        x = brute_gait.smooth((point[0] + 8) / 40)
        rump = dict(hip)
        turns = (("ahead", rump["ahead"] + (roll - rump["ahead"]) * x), ("right", lean), ("up", rump["up"] + (yaw - rump["up"]) * x))
        return plus(body["hips"], turned(point, turns))

    return lengthways(place)


def ribs(f, trunk):
    """The ribs lie on the skin, half sunk in it, so they stand out where they go over the edge of the body. Where they face us
    the hide of a thigh or a shoulder that swells under them does not close over them."""
    for start in RIBBED:
        for side in (1, -1):
            places, over = [], []
            for i in range(0, 25, 3):
                x = i / 24
                around, along = side * ROUND * x, start - BACK * math.sin(math.pi * x) + TIP * x ** 3
                places.append(trunk.at(around, trunk.ring(along), 0.8))
                over.append(RIB_OVER * min(1.0, max(0.0, 2.5 * trunk.faces(around, along))))
            Horn(f, places, [5.4, 5.6, 5.4, 4.8, 2.4], over).paint(BONE).layer.whole = True


def spikes(f, trunk):
    for start in SPIKES:
        ring = trunk.ring(start)
        Horn(f, [trunk.at(0, ring, -2), plus(trunk.at(0, ring, 11), (-3, 0, 0))], [7, 5.6, 3.4, 1.4]).paint(BONE)


def limb(f, leg, kind, far):
    """An arm or a leg with its foot. They grow into the body and into each other without a line."""
    tone, shade = (FAR, None) if far else (HIDE, SHADE)
    up, heel, ball = leg["sole"]
    wide, toe = (10.5, 13) if kind == "arm" else (9, 13)
    foot = on_toes(leg["ankle"], leg["pitch"], up, ball, toe)
    if kind == "arm":
        upper = [(0.4, 9, 9, 7), (0.2, 14, 13, 10), (0, 16, 15, 12.5), (-0.45, 15.5, 14.5, 13), (-0.85, 13, 12.5, 12), (-1.2, 9, 9, 9)]
        lower = [(0.1, 10, 10, 9.5), (-0.3, 11.5, 11, 11), (-0.75, 10.5, 10, 10.5), (-1.08, 10, 9.5, 10.5)]
    else:
        upper = [(0.5, 8, 10, 6), (0.2, 13.5, 13.5, 10.5), (-0.3, 15, 14.5, 13), (-0.8, 12.5, 12, 11.5), (-1.15, 8.5, 8.5, 8.5)]
        lower = [(0.1, 9, 9, 9), (-0.5, 9, 9, 9), (-1.1, 8.5, 8.5, 9)]
    Part(f, between(leg["joint"], leg["ankle"]), lower).paint(tone, shade, (1, 1), True)
    block = Solid(f, [[foot((a, r, z)) for r, z in ((-w, -up), (w, -up), (w * 0.9, top), (-w * 0.9, top))]
                      for a, w, top in ((-heel - 4, wide - 2, 1), (ball, wide, 1), (toe - 3, wide * 0.86, 5 - up), (toe, wide * 0.7, 1 - up))])
    block.paint(tone, shade, (0, 2), True)
    thick = Part(f, between(leg["root"], leg["joint"]), upper).paint(tone, shade, (1, 2), True)
    if not far:
        side = math.copysign(1, leg["root"][1])
        thick.line([(side * d, z) for d, z in ((62, -0.1), (74, -0.4), (66, -0.75))], SHADE)
        for x in (-wide * 0.34, wide * 0.34):
            block.stroke([foot(p) for p in ((toe - 3, x, -up + 5), (toe - 6, x, 0))], SHADE)
    # Three claws on the toes, which spread and stand out as it lifts them to strike.
    spread = brute_gait.smooth((leg["pitch"] - 30) / 60)
    bow, long = 11 - 8 * spread, 4.5 + 4 * spread
    for d in (-48, 0, 48):
        a, x = toe - bow + bow * math.cos(math.radians(d)), wide * 0.95 * math.sin(math.radians(d))
        Horn(f, [foot((a - 2, x, 4 - up)), foot((a + long, x, 0.5 - up))], [6, 5, 3.6, 1.6]).paint(BONE_SHADE if far else BONE)


def horn(s, line, widths, far=False):
    """A horn or a tusk along a line of the picture. A long one has rings."""
    mask = s.tube(line, widths)
    s.part(mask, BONE_SHADE if far else BONE, LINE, None if far else BONE_SHADE, (0, 1))
    if len(widths) > 3:
        for x, y in curve(line, steps=4)[2:-3:3]:
            s.stroke([(x - 1, y - 2), (x + 1, y + 2)], BONE_SHADE, s.inside(mask))


def rim(rows, inset=0.0, up=0.0, count=25):
    """Round the edge of a jaw from its right corner over the front to its left one, as (ahead, right, up)."""
    long = rows[-1][0] - 5 - inset
    out = []
    for i in range(count):
        c, s = math.cos(math.pi * (i / (count - 1) - 0.5)), -math.sin(math.pi * (i / (count - 1) - 0.5))
        out.append((5 + long * c ** 0.6, math.copysign(abs(s) ** 0.55, s) * (18 - inset), up))
    return out


def tooth(s, x, y, long, down=1):
    for i in range(long):
        for dx in range(2 if i < long - 1 or down < 0 else 1):
            s.dot(x + dx, y + i * down, BONE)


def teeth(f, body, place, edge, sizes, down):
    """The teeth of a jaw: each stands before the mouth at its spot of the edge."""
    for i, long in sizes:
        if not facing_out(f, body, i):
            continue
        x, y, near = f.spot(place(edge[i]))
        alone = Sketch()
        tooth(alone, x - 0.5, y, long, down)
        mask = alone.pixels[:, :, 3] > 0
        f.layer(mask, np.where(mask, near + 8, NOWHERE), BONE, True).sketch.over(alone)


def bony(f, places, widths, far):
    """A horn or a tusk. A long one has rings."""
    it = Horn(f, places, widths).paint(BONE_SHADE if far else BONE, None if far else BONE_SHADE, (0, 1))
    if len(widths) > 3:
        for place in it.places[6:-10:12]:
            x, y = f.seen(place)
            it.sketch.stroke([(x - 1, y - 2), (x + 1, y + 2)], BONE_SHADE, it.sketch.inside(it.mask))


def draw_head(f, body):
    head = frame(body["neck"], body["head_turns"])
    hinge = plus(body["neck"], turned(HINGE, body["head_turns"]))
    jaw = frame(hinge, (("right", -body["jaw"]),) + body["head_turns"])
    for side in (1, -1):
        far = abs(f.cos) > 0.9 and f.near(head((0, side, 0))) < f.near(head((0, 0, 0)))
        bony(f, [head((a, side * r, u)) for a, r, u in HORN], [11, 10, 7, 2.4], far)
        bony(f, [head((a, side * r, u)) for a, r, u in TUSK], [6, 5, 2.4], far)
    Part(f, lengthways(jaw), JAW, 0.7).paint(SHADE, soft=True)
    inner, outer = rim(JAW, 2.5, 3), rim(SKULL, 1, -10)
    # What is seen between the jaws.
    low, high = [jaw(p) for p in rim(JAW, 5, 1)], [head(p) for p in rim(SKULL, 5, -8)]
    mouth = Solid(f, [low, high], False).paint(MOUTH, soft=True, ink=MOUTH)
    tongue = [tuple(a + (b - a) * 0.5 for a, b in zip(low[i], high[i])) for i in range(17, 6, -1)]
    mouth.sketch.fill(mouth.sketch.polygon([f.seen(p) for p in low[7:18] + tongue]) & mouth.mask, GUM)
    teeth(f, body, jaw, inner, ((3, 3), (6, 4), (9, 3), (15, 3), (18, 4), (21, 3)), -1)
    teeth(f, body, head, outer, ((1, 3), (3, 4), (5, 5), (7, 4), (9, 6), (11, 4), (13, 4), (15, 6), (17, 4), (19, 5), (21, 4), (23, 3)), 1)
    skull = Part(f, lengthways(head), SKULL, 0.72).paint(HIDE, SHADE, (0, 3))
    for side in (1, -1):
        # Smooth skin where the eyes would be, and slits to smell with.
        for places in ([(52, 13), (46, 21), (30, 28)], [(28, 9), (25, 16), (14, 23)]):
            skull.line([(side * d, up) for d, up in places], SHADE)
        if 0.5 * side * f.cos - 0.87 * f.sin > 0.1:
            skull.stroke([head(p) for p in ((37, side * 5, -0.5), (39, side * 4, -5))], LINE)


def facing_out(f, body, i, count=25):
    """Whether that place on the edge of its jaws is on the side that is seen."""
    out = math.radians(90 - 180 * i / (count - 1))
    a, r, _ = turned((math.cos(out), math.sin(out), 0), body["head_turns"])
    return r * f.cos - a * f.sin > -0.05


def figure(body, facing):
    f = Figure(facing, LINE, depth=0.22, feet=110, back=13)
    trunk = Part(f, barrel(body), BARREL, 0.92).paint(HIDE, SHADE, (0, 4), True)
    ribs(f, trunk)
    spikes(f, trunk)
    for (kind, _), leg in body["legs"].items():
        limb(f, leg, kind, f.near(leg["rest"]) < (0 if abs(f.cos) > 0.9 else -18))
    draw_head(f, body)
    return f


def even(sketch):
    """The same to the pixel on both sides, for when both do the same."""
    out = Sketch()
    out.even(lambda whole: whole.over(sketch))
    return out


def brute(facing, t, doing):
    sketch = figure(brute_gait.pose(t, doing), facing).finish()
    return even(sketch) if facing in ("south", "north") and doing == "stand" else sketch


def brute_dead():
    """Fallen on its face, its arms flung forward and its tongue out."""
    s = Sketch()

    def row(whole, feet):
        for y in feet:
            whole.part(whole.shape([(68, y + 5), (72, y - 10), (76, y + 5)], True), BONE, LINE)

    s.even(lambda whole: row(whole, (56,)))
    s.both_sides(lambda half, side: half.part(half.shape([(28, 100), (26, 88), (38, 80), (50, 88), (48, 104), (34, 107)]), FAR, LINE))
    body = s.shape([(32, 96), (36, 76), (50, 62), (72, 56), (94, 62), (108, 76), (112, 96), (96, 106), (48, 106)])
    s.even(lambda whole: whole.part(body, HIDE, LINE, SHADE, (0, 4)))

    def cage(half, side):
        for points in ([(69, 64), (52, 68), (42, 80)], [(69, 73), (55, 77), (46, 90)], [(69, 82), (58, 86), (51, 97)]):
            half.part(half.tube(points, [5, 4, 2]), BONE, LINE)

    s.both_sides(cage)
    s.even(lambda whole: row(whole, (62, 71, 80)))

    def arms(half, side):
        arm = half.shape([(40, 88), (48, 82), (54, 92), (44, 104), (28, 110), (12, 113), (6, 107), (14, 101), (28, 98)])
        half.part(arm, HIDE, LINE, SHADE, (0, 3))
        for x, y in ((6, 105), (5, 110), (9, 114)):
            half.part(half.shape([(x + 4, y - 3), (x - 4, y + 1), (x + 5, y + 2)], True), BONE, LINE)
        horn(half, [(58, 98), (44, 98), (36, 108), (42, 118)], [11, 10, 7, 2])

    s.both_sides(arms)
    s.fill(s.shape([(56, 106), (88, 106), (86, 117), (58, 117)]), MOUTH)
    s.part(s.tube([(76, 112), (82, 118), (92, 119), (98, 116)], [9, 8, 7, 4]), GUM, LINE)
    skull = s.shape([(52, 110), (52, 98), (60, 89), (72, 86), (84, 89), (92, 98), (92, 110), (84, 113), (72, 111), (60, 113)])
    s.even(lambda whole: whole.part(skull, HIDE, LINE, SHADE, (0, 3)))

    def face(half, side):
        half.stroke(curve([(56, 97), (62, 99), (67, 102)]), SHADE)
        half.stroke([(69, 103), (68, 106)], LINE)
        for x, long in ((57, 5), (62, 4), (67, 4)):
            tooth(half, x, 111, long)

    s.both_sides(face)
    return s
