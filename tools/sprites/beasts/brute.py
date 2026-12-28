"""A forgotten beast: a huge eyeless brute with great horns, its ribs on the outside.

It is one figure on the skeleton in brute_gait.py, looked at from each side. Its left matches its right, and each bone keeps its
place and its curve while the beast turns: there is one rib, bent round a body like a barrel, and it grows from the same spike
in every picture.
"""

import math

import numpy as np

from flat_draw import Sketch, curve, shifted

from . import BONE, BONE_SHADE, brute_gait
from .bones import plus, turned
from .figure import Figure, Part, between, frame, hull

HIDE, SHADE, FAR, LINE = (152, 142, 160), (116, 106, 126), (82, 74, 94), (38, 32, 46)
MOUTH, GUM = (96, 34, 44), (150, 66, 70)

# The body as a barrel that lies along the spine: how far ahead of the hips each hoop is, and how far it goes up, down and to a side.
BARREL = [(-20, 6, 12, 12), (-16, 13, 18, 20), (-9, 21, 21, 26), (1, 28, 22, 30), (13, 33.5, 22, 32), (26, 36.5, 19, 33), (38, 35, 13, 31), (47, 29, 5, 25),
          (52, 22, -2, 17)]
# The spikes along the middle of the back, from the rump to the shoulders. A pair of ribs grows from each of the three in the middle.
SPIKES = (-13, -3, 8, 19, 31)
RIBBED = SPIKES[1:4]
# The rib: how far round the barrel it goes, in degrees from the top, how far it sweeps back on its way down and how far
# forward its tip comes again.
ROUND, BACK, TIP = 128, 5, 3
SKULL = [(-7, 6, 9, 14), (0, 13, 11, 19), (8, 16, 11.5, 20.5), (17, 15, 11.5, 20.5), (27, 10, 11, 19.5), (35, 5, 10.5, 17), (39, 1, 9, 12)]
JAW = [(-2, 2, 6, 13), (6, 3, 11, 18), (16, 3, 12.5, 18.5), (27, 3, 11.5, 17), (33, 3, 9, 14), (36, 2, 5, 9)]
HINGE = (0, 0, -8)
HORN = ((2, 13, 7), (9, 30, 8), (21, 39, 19), (23, 33, 34))
TUSK = ((6, 17, -9), (13, 24, -15), (22, 28, -14), (27, 27, -5))


def lengthways(place):
    """A part's frame laid down, so that its rings stand across the beast: 0 degrees is its top and 90 its right."""
    return lambda point: place((point[2], point[1], point[0]))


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


def bone(f, mask):
    f.sketch.part(mask, BONE, LINE)


def ribs(f, trunk):
    """The ribs lie on the skin, so where they go over the edge of the body they stand out of it."""
    s = f.sketch
    skin = trunk.mask.copy()
    for dx, dy in ((0, -1), (0, -2), (1, 0), (-1, 0)):
        skin |= shifted(trunk.mask, dx, dy)
    for start in sorted(RIBBED, key=lambda x: f.near((x, 0, 0))):
        for side in sorted((1, -1), key=lambda side: f.near((0, side, 0))):
            spots = []
            for i in range(25):
                x = i / 24
                spots.append((side * ROUND * x, start - BACK * math.sin(math.pi * x) + TIP * x ** 3))
            # From where it comes into sight to where it goes out of it.
            seen = [i for i, spot in enumerate(spots) if trunk.faces(*spot) > -0.08]
            if len(seen) < 5:
                continue
            shown = spots[seen[0]:seen[-1] + 1]
            line = [f.seen(trunk.at(d, trunk.ring(up), 0.8)) for d, up in shown[::3] + shown[-1:]]
            ends = seen[-1] == 24
            whole = [5.4, 5.6, 5.4, 4.8, 2.4]
            widths = [whole[min(4, round(4 * i / 24))] for i in np.linspace(seen[0], seen[-1], 6)] if not ends else [5.4, 5.5, 5.2, 4.6, 2.4]
            bone(f, s.tube(line, widths) & skin)


def spikes(f, trunk):
    for start in sorted(SPIKES, key=lambda x: f.near((x, 0, 0))):
        ring = trunk.ring(start)
        foot, tip = f.seen(trunk.at(0, ring, -4)), f.seen(plus(trunk.at(0, ring, 11), (-3, 0, 0)))
        s = f.sketch
        bone(f, s.shape([(foot[0] - 4, foot[1]), tip, (foot[0] + 4, foot[1])], True))


def claws(f, seen, places, lit, long=3.5):
    """Three claws on the toes, which point where the toes do."""
    for a, r, up in sorted(places, key=lambda spot: seen(spot)[1]):
        root, tip = seen((a - 2, r, up + 6)), seen((a + long, r, up))
        x, y = tip[0] - root[0], tip[1] - root[1]
        size = max(math.hypot(x, y), 0.1)
        across = (-y / size * 3, x / size * 3)
        tip = (tip[0] + x / size, tip[1] + y / size)
        mask = f.sketch.shape([(root[0] + across[0], root[1] + across[1]), tip, (root[0] - across[0], root[1] - across[1])], True)
        f.sketch.part(mask, BONE if lit else BONE_SHADE, LINE)


def limb(f, leg, kind, tone, shade, join=None):
    """An arm or a leg with its foot. join is the part of the body that it grows out of."""
    f.rest = leg["rest"]
    away = f.near((1, 0, 0)) < -0.3
    up, heel, _ = leg["sole"]
    foot = frame(leg["ankle"], (("right", leg["pitch"]),))
    under = f.near(foot((4, 0, -up)))

    def seen(point):
        """The foot is short and thick, so its sole is seen nearly flat."""
        point = foot(point)
        x, y = f.seen(point)
        return x, y - (f.near(point) - under) * (f.ground - f.still)

    wide, toe = (10.5, 13) if kind == "arm" else (9, 13)
    spread = brute_gait.smooth((leg["pitch"] - 30) / 60)  # It spreads its claws as it lifts them to strike.
    bow = 11 - 8 * spread
    toes = [(toe - bow + bow * math.cos(math.radians(d)), wide * 0.8 * math.sin(math.radians(d)), -up) for d in (-75, 0, 75)]
    if kind == "arm":
        upper = [(0.4, 9, 9, 7), (0.2, 14, 13, 10), (0, 16, 15, 12.5), (-0.45, 15.5, 14.5, 13), (-0.85, 13, 12.5, 12), (-1.2, 9, 9, 9)]
        lower = [(0.1, 10, 10, 9.5), (-0.3, 11.5, 11, 11), (-0.75, 10.5, 10, 10.5), (-1.08, 10, 9.5, 10.5)]
    else:
        upper = [(0.5, 8, 10, 6), (0.2, 13, 13, 9), (-0.3, 14.5, 14, 11.5), (-0.8, 12, 11.5, 11), (-1.15, 8.5, 8.5, 8.5)]
        lower = [(0.1, 9, 9, 9), (-0.5, 9, 9, 9), (-1.1, 8.5, 8.5, 9)]
    if tone == FAR and kind == "arm":
        upper = [(up_, ahead * 0.85, behind * 0.85, aside * 0.85) for up_, ahead, behind, aside in [(0.15, 9, 9, 8)] + upper[2:]]
    if away:
        claws(f, seen, toes, spread > 0, 3.5 + 4 * spread)
    fore = Part(f, between(leg["joint"], leg["ankle"]), lower)
    thick = Part(f, between(leg["root"], leg["joint"]), upper)
    block = f.sketch.polygon(hull([seen(p) for p in ((-heel - 3, -wide + 2, -up), (-heel - 3, wide - 2, -up), (-heel - 4, -wide + 2, 1), (-heel - 4, wide - 2, 1),
                                       (4, -wide, -up), (4, wide, -up), (toe, -wide * 0.7, -up), (toe, wide * 0.7, -up),
                                       (toe - 3, -wide * 0.8, -up + 6), (toe - 3, wide * 0.8, -up + 6), (6, -wide + 1, 1), (6, wide - 1, 1))]))
    whole = fore.mask | thick.mask | block
    f.sketch.part(whole, tone, LINE, shade, (2 if f.cos * f.sin <= 0 else -2, 1), join)
    if tone != FAR:
        # The heavy upper part hangs over the lower one.
        f.sketch.fill(thick.mask & ~shifted(thick.mask, 0, -2) & f.sketch.inside(whole), SHADE)
        side = math.copysign(1, leg["root"][1])
        thick.line([(side * d, up) for d, up in ((62, -0.1), (74, -0.4), (66, -0.75))], SHADE)
    if not away:
        claws(f, seen, toes, tone != FAR, 3.5 + 4 * spread)
        if tone != FAR:
            for r in (-wide * 0.34, wide * 0.34):
                f.sketch.stroke([seen(p) for p in ((toe - 3, r, -up + 6), (toe - 5, r, 1))], SHADE, f.sketch.inside(whole))
    f.rest = None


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


def draw_head(f, body):
    s, body_depth = f.sketch, f.body
    f.body = 0.2  # It hangs before the body rather than below it.
    head = frame(body["neck"], body["head_turns"])
    hinge = plus(body["neck"], turned(HINGE, body["head_turns"]))
    jaw = frame(hinge, (("right", -body["jaw"]),) + body["head_turns"])
    middle = f.near(head((15, 0, 0)))
    towards = f.near(plus(body["neck"], (1, 0, 0))) - f.near(body["neck"])  # 1 when it looks at us, -1 when away.
    aside = abs(f.cos) > 0.9

    def bones(points, widths, after, much):
        for side in (1, -1):
            a, r, u = points[0] if len(widths) > 3 else points[1]
            if (f.near(head((a, side * r, u))) > middle - much) == after:
                horn(s, [f.seen(head((a, side * r, u))) for a, r, u in points], widths, aside and not after)

    bones(HORN, [11, 10, 7, 2], False, 3)
    bones(TUSK, [6, 5, 2], False, 9)
    Part(f, lengthways(jaw), JAW, 0.7).paint(SHADE)
    inner, outer = rim(JAW, 2.5, 3), rim(SKULL, 1, -10)
    if towards > -0.3:
        inside = f.cover([jaw(p) for p in inner] + [head(p) for p in outer])
        s.fill(inside, MOUTH)
        if towards > 0.3:
            s.fill(f.cover([jaw((a, r * 0.55, 3)) for a, r, _ in rim(JAW, 6, 3)]) & inside, GUM)
        for i, long in ((3, 3), (6, 4), (9, 3), (15, 3), (18, 4), (21, 3)):
            if facing_out(f, body, i):
                x, y = f.seen(jaw(inner[i]))
                tooth(s, x - 0.5, y, long, -1)
    skull = Part(f, lengthways(head), SKULL, 0.72)
    skull.paint(HIDE if towards > -0.3 else SHADE, SHADE if towards > -0.3 else None, (0, 3))
    if towards > -0.3:
        for i, long in ((1, 3), (3, 4), (5, 5), (7, 4), (9, 6), (11, 4), (13, 4), (15, 6), (17, 4), (19, 5), (21, 4), (23, 3)):
            if facing_out(f, body, i):
                x, y = f.seen(head(outer[i]))
                tooth(s, x - 0.5, y, long)
        for side in (1, -1):
            # Smooth skin where the eyes would be, and slits to smell with.
            for places in ([(52, 13), (46, 21), (30, 28)], [(28, 9), (25, 16), (14, 23)]):
                places = [(side * d, up) for d, up in places]
                if towards > 0.9:
                    s.stroke(curve(skull.spots(places)), SHADE, s.inside(skull.mask))
                else:
                    skull.line(places, SHADE)
            if 0.5 * side * f.cos - 0.87 * f.sin > 0.1:
                s.stroke([f.seen(head(p)) for p in ((37, side * 5, -0.5), (39, side * 4, -5))], LINE, s.inside(skull.mask))
    bones(TUSK, [6, 5, 2], True, 9)
    bones(HORN, [11, 10, 7, 2], True, 3)
    f.body = body_depth


def facing_out(f, body, i, count=25):
    """Whether that place on the edge of its jaws is on the side that is seen."""
    out = math.radians(90 - 180 * i / (count - 1))
    a, r, _ = turned((math.cos(out), math.sin(out), 0), body["head_turns"])
    return r * f.cos - a * f.sin > -0.05


def figure(body, facing):
    f = Figure(facing, LINE, ground=0.5, body=0.34, feet=107, still=0.12, back=13)
    side_on, behind = abs(f.cos) > 0.9, f.sin > 0.3
    limbs = {True: [], False: []}
    for (kind, side), leg in body["legs"].items():
        limbs[f.near(leg["rest"]) > -10].append((f.near(leg["rest"]), kind, side, leg))
    for part in limbs.values():
        part.sort(key=lambda item: (item[1] == "arm", item[0]) if not behind else (item[1] == "leg", item[0]))
    if behind:
        draw_head(f, body)
    for _, kind, side, leg in limbs[False]:
        dark = side_on or kind == "leg" or facing in ("northeast", "northwest")
        limb(f, leg, kind, FAR if dark else HIDE, None if dark else SHADE)
    if not behind:
        spikes(f, Part(f, barrel(body), BARREL, 0.92))
    trunk = Part(f, barrel(body), BARREL, 0.92)
    trunk.paint(HIDE, SHADE, (0, 4))
    ribs(f, trunk)
    if side_on:
        draw_head(f, body)
    head = f.near(plus(body["neck"], (15, 0, 0)))
    over = [part for part in limbs[True] if part[1] == "arm" and part[3]["ankle"][2] > 34 and f.near(part[3]["ankle"]) > head]

    def near_limb(kind, side, leg):
        # It grows out of the body without a line between them.
        inward = -side * (12 if kind == "arm" else 8)
        a, r, u = leg["root"]
        join = f.cover([(a + x, r + inward * y, u + z) for x in (-9, 9) for y in (0, 1.6) for z in (-4, 13)])
        limb(f, leg, kind, HIDE, SHADE, join & trunk.mask)

    for part in limbs[True]:
        if part not in over:
            near_limb(*part[1:])
    if behind:
        spikes(f, trunk)
    elif not side_on:
        draw_head(f, body)
    for part in over:
        near_limb(*part[1:])
    return f


def even(sketch):
    """The same to the pixel on both sides, for when both do the same."""
    out = Sketch()
    out.even(lambda whole: whole.over(sketch))
    return out


def brute(facing, t, doing):
    sketch = figure(brute_gait.pose(t, doing), facing).sketch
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
