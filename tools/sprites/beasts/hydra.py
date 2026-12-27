"""The hydra: a scaled beast on four legs with seven heads."""

from flat_draw import Sketch, curve, moved, place, swing, width_at

from . import BONE, BONE_SHADE, EYE, EYE_LOW, GROUND, PUPIL, blow, step, swell, wave

BASE, SHADE, FAR = (112, 156, 98), (80, 122, 84), (58, 92, 74)
LINE, FAR_LINE = (32, 54, 50), (40, 66, 58)
BELLY, BELLY_SHADE = (200, 188, 132), (160, 150, 104)
MOUTH = (110, 46, 50)

# How a neck and its head are coloured: in front, in the second row, and far off.
NEAR = {"tone": BASE, "shade": SHADE, "line": LINE, "belly": BELLY, "bands": BELLY_SHADE, "bone": BONE}
SECOND = {"tone": SHADE, "shade": FAR, "line": LINE, "belly": BELLY_SHADE, "bands": FAR, "bone": BONE}
AWAY = {"tone": FAR, "shade": None, "line": FAR_LINE, "belly": BELLY_SHADE, "bands": FAR, "bone": BONE_SHADE}


def head_side(s, x, y, degrees, look, jaw=0.0, left=False, dead=False):
    """A head in profile, facing right unless left. The neck meets it at x, y."""
    def at(points):
        return place(points, x, y, degrees, left)

    s.part(s.shape(at([(-1, -7), (-5, -11), (-11, -14), (-6, -7), (-3, -4)]), True),
           FAR_LINE if look is AWAY else look["bone"], look["line"])
    s.part(s.shape(at([(-3, -4), (-10, -5), (-4, 0)]), True), look["tone"], look["line"])
    s.part(s.shape(at([(-3, 1), (-9, 3), (-2, 5)]), True), look["tone"], look["line"])
    lower = [(-3, 1), (3, 3 + jaw / 3), (12, 5 + jaw), (18, 4 + jaw), (18, 7 + jaw), (11, 9 + jaw), (3, 8 + jaw / 3), (-3, 6)]
    s.part(s.shape(at(lower)), look["shade"] or look["tone"], look["line"])
    if jaw >= 1:
        s.fill(s.shape(at([(3, 3), (14, 3), (16, 4 + jaw), (6, 4 + jaw / 2)]), True), MOUTH)
    top = s.shape(at([(-5, 4), (-5, -3), (-1, -8), (5, -8), (10, -5), (16, -4), (20, -1), (20, 3), (13, 4), (4, 4)]))
    s.part(top, look["tone"], look["line"], look["shade"], (0, 2))
    for tooth in (9, 12, 15, 18):
        for low in (4, 5):
            s.dot(*at([(tooth, low)])[0], look["bone"])
    if dead:
        s.stroke(at([(2, -4), (4, -2), (7, -2)]), look["line"])
        return
    s.stroke(at([(2, -5), (9, -4)]), look["line"])
    if look is AWAY:
        for ex in (4.5, 5.5):
            s.dot(*at([(ex, -2.5)])[0], EYE_LOW)
        return
    # The eye is never turned, so it keeps its shape as the head nods.
    ex, ey = (round(c) for c in at([(5, -2.5)])[0])
    for dx, dy in ((-1, -1), (0, -1), (-2, 0), (-1, 0), (0, 0), (1, 0), (-1, 1), (0, 1)):
        s.dot(ex + dx, ey + dy, EYE if dy < 0 else EYE_LOW)
    for dy in (-1, 0, 1):
        s.dot(ex - left, ey + dy, PUPIL)
    s.dot(*at([(17.5, -1.5)])[0], look["line"])


def half_skull(half, x, y, look):
    """The horn and spikes on the left of a head seen from the front or the back."""
    def at(points):
        return [(x - px, y + py) for px, py in points]

    half.part(half.shape(at([(3, -7), (7, -17), (9, -18), (8, -8), (6, -5)]), True), look["bone"], look["line"])
    half.part(half.shape(at([(6, -4), (12, -7), (8, 0)]), True), look["tone"], look["line"])
    half.part(half.shape(at([(6, 1), (11, 2), (6, 5)]), True), look["tone"], look["line"])


def head_front(s, x, y, look):
    x, y = round(x), round(y)
    layer = Sketch()
    layer.both_sides(lambda half, side: half_skull(half, 72, y, look))

    def at(points):
        return [(72 + px, y + py) for px, py in points]

    jaw = layer.shape(at([(-5, 5), (5, 5), (5, 11), (2, 13), (-2, 13), (-5, 11)]))
    layer.part(jaw, look["shade"], look["line"])
    top = layer.shape(at([(-8, -4), (-5, -9), (0, -8), (5, -9), (8, -4), (7, 1), (5, 4), (6, 8), (3, 10), (-3, 10),
                          (-6, 8), (-5, 4), (-7, 1)]))
    layer.part(top, look["tone"], look["line"], look["shade"], (0, 1))

    def face(half, side):
        for ex, ey in ((4, -3), (5, -3), (6, -3), (3, -2), (4, -2), (5, -2), (6, -2), (4, -1), (5, -1), (6, -1)):
            half.dot(72 - ex, y + ey, EYE if ey < -1 else EYE_LOW)
        half.dot(72 - 4, y - 2, PUPIL)
        half.dot(72 - 4, y - 1, PUPIL)
        half.stroke([(72 - 3, y - 4), (72 - 7, y - 5)], look["line"])
        half.dot(72 - 2, y + 5, look["line"])
        for tooth in (2, 4):
            half.dot(72 - tooth, y + 9, look["bone"])
            half.dot(72 - tooth, y + 10, look["bone"])

    layer.both_sides(face)
    s.slide(layer, x - 72)


def head_back(s, x, y, look):
    """The back of a head, with the scales down its skull."""
    x, y = round(x), round(y)
    layer = Sketch()
    layer.both_sides(lambda half, side: half_skull(half, 72, y, look))

    def at(points):
        return [(72 + px, y + py) for px, py in points]

    skull = layer.shape(at([(-7, -5), (0, -9), (7, -5), (8, 1), (6, 7), (0, 10), (-6, 7), (-8, 1)]))
    layer.part(skull, look["tone"], look["line"], look["shade"], (0, 2))
    for low in (-5, 0):
        layer.stroke(at([(-4, low), (-0.5, low + 3), (3, low)]), look["shade"])
    s.slide(layer, x - 72)


def neck(s, points, widths, look, belly=None):
    """A neck. belly is where its pale side lies across it: 0 down the middle, 1 or -1 to a side."""
    mask = s.tube(points, widths)
    s.part(mask, look["tone"], look["line"], look["shade"], (1, 1))
    if belly is None:
        return
    line = curve(points, steps=16)
    middle, across = [], []
    for i, (x, y) in enumerate(line):
        (ax, ay), (bx, by) = line[max(0, i - 1)], line[min(len(line) - 1, i + 1)]
        size = ((bx - ax) ** 2 + (by - ay) ** 2) ** 0.5 or 1
        wide = width_at(widths, i / (len(line) - 1))
        nx, ny = -(by - ay) / size, (bx - ax) / size
        middle.append((x + nx * belly * wide * 0.3, y + ny * belly * wide * 0.3))
        across.append((nx * wide * 0.19, ny * wide * 0.19))
    pale = s.tube(middle[::4] + [middle[-1]], [wide * 0.38 for wide in widths]) & s.inside(mask)
    s.fill(pale, look["belly"])
    for (x, y), (nx, ny) in list(zip(middle, across))[4::7]:
        s.stroke([(x - nx, y - ny), (x + nx, y + ny)], look["bands"], pale)


def claws(s, x, y, step_by=3, count=3, colour=BONE):
    for i in range(count):
        for dx in (0, 1):
            for up in (1, 2):
                s.dot(x + i * step_by + dx, y - up, colour)


def scales(s, places):
    for x, y in places:
        for dx, dy in ((0, 0), (1, 1), (2, 0)):
            s.dot(x + dx, y + dy, SHADE)


# How each head draws back and then strikes, by the side it is seen from: 0 to 3 are the near ones, 7 the one in the middle.
BLOWS = {
    "east": {0: ((-9, 1), (18, 16)), 1: ((-14, -4), (5, 16)), 2: ((-16, -8), (1, 4)), 3: ((-14, -6), (1, 5)),
             4: ((-7, 3), (16, 10)), 5: ((-12, 4), (12, 12)), 6: ((-12, -4), (1, 10))},
    "south": {0: ((9, -8), (-1, 16)), 1: ((9, -8), (-1, 16)), 2: ((9, -5), (-3, 15)), 3: ((9, -5), (-3, 15)),
              4: ((3, -4), (-3, 16)), 5: ((3, -4), (-3, 16)), 7: ((0, 2), (0, 26))},
    "north": {0: ((8, 6), (-1, -10)), 1: ((8, 6), (-1, -10)), 2: ((8, 8), (-3, -10)), 3: ((8, 8), (-3, -10)),
              4: ((3, 8), (-3, -7)), 5: ((3, 8), (-3, -7)), 7: ((0, 12), (0, 2))},
}


def sway(t, i, doing, facing):
    """How far head i is from where it rests, and how wide its jaws are."""
    if doing == "attack":
        # They don't all strike at once.
        back, hit = blow(t, 0.05 * (i * 3 % 5))
        (ax, ay), (bx, by) = BLOWS[facing][i]
        return ax * back + bx * hit, ay * back + by * hit, 9 * back + 4 * hit
    if doing == "walk":
        return 1.4 * wave(t, i * 0.37), wave(t, i * 0.37 + 0.3), max(0.0, 4 * wave(t, i * 0.29))
    # They weave about, and now and then more than that. The picture ends where the outer ones rest, so these go inwards.
    far = 2.8 + (3 * swell(t) if doing == "idle" else 0)
    inwards = 0 if i in (4, 5, 7) else -0.6 * (far - 1.4) if facing == "east" else 0.6 * (far - 1.4)
    dx, dy = far * wave(t, i * 0.37) + inwards * 1.6, far * 0.6 * wave(t if doing == "stand" else 2 * t, i * 0.37 + 0.3)
    return dx, dy + 0.65 * (far - 1.4), max(0.0, (4 if doing == "stand" else 8 * swell(t)) * wave(t, i * 0.29))


def heave(t, doing):
    """How far the body is up."""
    if doing == "attack":
        back, hit = blow(t)
        return 3 * back - 2 * hit
    return abs(wave(t)) if doing == "walk" else 0.8 + 0.8 * wave(t)


def hydra_east(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob = heave(t, doing)
    feet = [step(t, shift) if walking else (0, 0) for shift in (0.5, 0.0, 0.0, 0.5)]  # far hind, far fore, near hind, near fore

    def up(points):
        return [(x, y - bob) for x, y in points]

    for foot, points in ((feet[0], [(52, 74), (64, 74), (66, 88), (60, 97), (63, 104), (71, 109), (54, 109), (52, 98), (50, 86)]),
                         (feet[1], [(90, 72), (102, 72), (103, 88), (99, 98), (102, 104), (111, 109), (92, 109), (91, 98), (88, 86)])):
        s.part(s.shape(swing(points, 74, 109, *foot)), FAR, FAR_LINE)
        claws(s, points[5][0] - 7 + foot[0], round(109 - foot[1]), 3, 2, BONE_SHADE)
    tail = moved([(42, 76), (28, 88), (14, 88), (7, 74), (9, 62)], (2 * wave(t, 0.1), 0), (1.5 * wave(t), 0))
    s.part(s.tube(up(tail), [22, 15, 10, 6, 2]), BASE, LINE, SHADE, (0, 3))
    for i, (points, head, degrees) in enumerate((([(82, 68), (72, 50), (60, 42), (60, 30)], (62, 25), -8),
                                                 ([(86, 66), (94, 48), (88, 32), (96, 20)], (99, 16), 0),
                                                 ([(90, 70), (106, 62), (106, 48), (116, 44)], (120, 42), 10))):
        dx, dy, _ = sway(t, i + 4, doing, "east")
        neck(s, up(moved(points, (dx, dy), (dx / 2, dy / 2))), [15, 11, 9, 8], AWAY)
        head_side(s, head[0] + dx, head[1] + dy - bob, degrees + dy * 2, AWAY)
    body = s.shape(up([(32, 76), (36, 64), (48, 57), (64, 57), (80, 54), (94, 60), (98, 74), (90, 88), (72, 93), (52, 92), (38, 88)]))
    s.part(body, BASE, LINE, SHADE, (0, 4))
    s.fill(s.shape(up([(56, 88), (76, 87), (90, 80), (98, 72), (97, 80), (88, 90), (72, 94), (56, 93)])) & s.inside(body), BELLY_SHADE)
    for i, (points, head, degrees) in enumerate((([(82, 66), (76, 48), (74, 35), (80, 22)], (82, 16), -4),
                                                 ([(88, 66), (100, 56), (100, 40), (110, 30)], (113, 26), 6),
                                                 ([(92, 72), (108, 74), (110, 64), (118, 64)], (120, 64), 10),
                                                 ([(90, 76), (102, 86), (112, 88), (117, 86)], (119, 87), 14))):
        dx, dy, jaw = sway(t, i, doing, "east")
        neck(s, up(moved(points, (dx, dy), (dx / 2, dy / 2))), [17, 13, 10, 9], NEAR, 1)
        head_side(s, head[0] + dx, head[1] + dy - bob, degrees + dy * 2, NEAR, jaw)
    s.fill(s.shape(up([(74, 62), (86, 58), (94, 66), (92, 78), (80, 82), (72, 74)])), BASE)
    # What lies in shade on the flank, as flat shapes.
    for points in ([(56, 74), (64, 70), (66, 82), (60, 90), (54, 91), (60, 84)], [(72, 62), (80, 74), (77, 86), (70, 88), (75, 76)]):
        s.fill(s.shape(up(points)) & s.inside(body), SHADE)
    core = s.shape(up([(38, 68), (60, 64), (92, 64), (90, 80), (40, 82)]))
    for foot, points, first in ((feet[2], [(35, 76), (45, 67), (57, 73), (60, 84), (54, 92), (46, 97), (48, 102), (55, 106), (60, 111),
                                           (42, 111), (38, 105), (35, 97), (39, 91), (36, 84)], 51),
                                (feet[3], [(75, 73), (89, 70), (93, 82), (90, 94), (89, 102), (95, 106), (101, 111), (83, 111),
                                           (80, 103), (79, 94), (75, 85)], 92)):
        points = swing(points, 74, GROUND, *foot)
        s.part(s.shape(points), BASE, LINE, SHADE, (-2, 0), join=core)
        claws(s, first + foot[0], round(GROUND - foot[1]))
    s.stroke(up(curve([(42, 74), (45, 71), (49, 70)])), SHADE)
    s.stroke(up(curve([(82, 77), (84, 82), (82, 87)])), SHADE)
    scales(s, up(((46, 62), (54, 60), (61, 63), (68, 59), (52, 65), (65, 67), (83, 62), (87, 66))))
    for x, y in up(((44, 58), (52, 55), (60, 55), (68, 54))):
        s.part(s.shape([(x - 3, y + 3), (x - 3, y - 5), (x + 4, y + 2)], True), SHADE, LINE)
    return s


def hydra_south(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob = heave(t, doing)
    lifts = [step(t, shift)[1] if walking else 0 for shift in (0.0, 0.5)]

    def up(points):
        return [(x, y - bob) for x, y in points]

    s.part(s.tube(moved([(84, 88), (104, 100), (120, 98), (127, 84)], (2 * wave(t), 0), (wave(t), 0)), [16, 12, 8, 2]), FAR, FAR_LINE)

    def back(half, side):
        hind = swing([(50, 74), (58, 74), (56, 92), (58, 106), (42, 106), (46, 90)], 74, 106, 0, lifts[1 - side])
        half.part(half.shape(hind), FAR, FAR_LINE)
        dx, dy, _ = sway(t, side + 4, doing, "south")
        neck(half, up(moved([(66, 74), (46, 66), (42, 46), (47, 36)], (dx, dy), (dx / 2, 0))), [15, 12, 10, 9], AWAY, 0)
        head_front(half, 47 + dx, 26 + dy - bob, SECOND)

    s.both_sides(back)
    body = s.shape(up([(48, 80), (52, 66), (62, 58), (72, 56), (82, 58), (92, 66), (96, 80), (92, 94), (82, 100), (72, 101), (62, 100), (52, 94)]))
    s.part(body, BASE, LINE, SHADE, (0, 3))
    s.fill(s.shape(up([(60, 74), (72, 70), (84, 74), (86, 88), (80, 97), (72, 98), (64, 97), (58, 88)])) & body, BELLY)
    for y, ends in ((82, (60, 84)), (87, (60, 84)), (92, (63, 81))):
        s.stroke(up([(ends[0], y), (ends[1], y)]), BELLY_SHADE)

    def front(half, side):
        dx, dy, jaw = sway(t, side, doing, "south")
        neck(half, up(moved([(62, 78), (44, 84), (34, 78), (26, 66)], (dx, dy), (dx / 2, dy / 2))), [17, 13, 10, 9], NEAR, 1)
        head_side(half, 24 + dx, 62 + dy - bob, -6 - dy * 2, NEAR, jaw, left=True)
        dx, dy, jaw = sway(t, side + 2, doing, "south")
        neck(half, up(moved([(64, 72), (48, 60), (36, 56), (30, 42)], (dx, dy), (dx / 2, dy / 2))), [16, 12, 10, 9], NEAR, 1)
        head_side(half, 27 + dx, 36 + dy - bob, -10 - dy * 2, NEAR, jaw, left=True)
        lift = lifts[side]
        leg = swing([(44, 84), (52, 77), (62, 80), (64, 89), (59, 98), (59, 104), (65, 108), (65, 111), (39, 111), (40, 107), (47, 102),
                     (46, 95)], 80, GROUND, 0, lift)
        half.part(half.shape(leg), BASE, LINE, SHADE, (1, 0), join=half.shape(up([(54, 70), (66, 70), (64, 84), (52, 84)])))
        claws(half, 42, round(GROUND - lift), 8)
        for x in (48, 56):
            half.stroke([(x, 105 - lift), (x, 109 - lift)], LINE)
        half.stroke(curve([(50, 85), (52, 82), (56, 81)]), SHADE)

    s.both_sides(front)
    dx, dy, _ = sway(t, 7, doing, "south")
    neck(s, up(moved([(72, 80), (72, 60), (72, 41), (72, 27)], (dx, dy), (dx / 2, 0))), [20, 14, 11, 10], NEAR, 0)
    head_front(s, 72 + dx, 21 + dy - bob, NEAR)
    return s


def hydra_north(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob = heave(t, doing)
    lifts = [step(t, shift)[1] if walking else 0 for shift in (0.0, 0.5)]

    def up(points):
        return [(x, y - bob) for x, y in points]

    dx, dy, _ = sway(t, 7, doing, "north")
    neck(s, up(moved([(72, 70), (72, 56), (72, 41), (72, 27)], (dx, dy), (dx / 2, 0))), [18, 13, 11, 10], SECOND)
    head_back(s, 72 + dx, 21 + dy - bob, SECOND)

    def front(half, side):
        dx, dy, jaw = sway(t, side, doing, "north")
        neck(half, up(moved([(62, 74), (46, 82), (35, 77), (27, 66)], (dx, dy), (dx / 2, dy / 2))), [17, 13, 10, 9], SECOND)
        head_side(half, 24 + dx, 62 + dy - bob, -6 - dy * 2, SECOND, jaw, left=True)
        dx, dy, jaw = sway(t, side + 2, doing, "north")
        neck(half, up(moved([(64, 70), (48, 60), (36, 56), (30, 42)], (dx, dy), (dx / 2, dy / 2))), [16, 12, 10, 9], NEAR)
        head_side(half, 27 + dx, 36 + dy - bob, -10 - dy * 2, NEAR, jaw, left=True)
        fore = swing([(50, 74), (58, 74), (57, 92), (58, 105), (42, 105), (47, 90)], 74, 105, 0, lifts[1 - side])
        half.part(half.shape(fore), FAR, FAR_LINE)
        dx, dy, _ = sway(t, side + 4, doing, "north")
        neck(half, up(moved([(65, 72), (50, 58), (45, 46), (47, 34)], (dx, dy), (dx / 2, 0))), [16, 13, 11, 10], NEAR)
        head_back(half, 47 + dx, 27 + dy - bob, NEAR)

    s.both_sides(front)
    body = s.shape(up([(46, 82), (50, 66), (61, 57), (72, 55), (83, 57), (94, 66), (98, 82), (94, 96), (84, 101), (72, 102), (60, 101), (50, 96)]))
    s.part(body, BASE, LINE, SHADE, (0, 3))
    s.both_sides(lambda half, side: half.fill(half.shape(up([(62, 70), (57, 80), (60, 92), (54, 90), (52, 80), (55, 70)])), SHADE))
    scales(s, up(((56, 64), (64, 61), (79, 61), (86, 65), (65, 69), (77, 70))))

    def hind(half, side):
        lift = lifts[side]
        leg = swing([(42, 88), (50, 77), (61, 79), (64, 90), (57, 99), (57, 105), (62, 111), (38, 111), (41, 106), (46, 101), (43, 95)],
                    80, GROUND, 0, lift)
        half.part(half.shape(leg), BASE, LINE, SHADE, (1, 0), join=half.shape(up([(50, 74), (68, 72), (74, 90), (66, 97), (52, 90)])))
        half.stroke([(x, y - lift) for x, y in curve([(47, 99), (51, 101), (56, 99)])], SHADE)

    s.both_sides(hind)
    tail = moved([(72, 82), (74, 95), (66, 105), (50, 107), (34, 103), (22, 92), (19, 80)], (2 * wave(t), 0), (1.5 * wave(t, 0.9), 0))
    s.part(s.tube(tail, [22, 18, 14, 11, 8, 5, 2]), BASE, LINE, SHADE, (0, 3), join=s.shape(up([(58, 66), (86, 66), (86, 88), (58, 88)])))
    for x, y, high in ((72, 62, 5), (72, 73, 5), (73, 84, 4), (73, 94, 3)):
        s.part(s.shape(up([(x - 3, y + high), (x, y - high), (x + 3, y + high)]), True), SHADE, LINE)
    return s


def hydra(facing, t, doing):
    return {"south": hydra_south, "north": hydra_north, "east": hydra_east}[facing](t, doing)


def hydra_dead():
    return hydra_down(0, 2)


def hydra_asleep(t):
    return hydra_down(0.5 + 0.5 * wave(t), 0)


def hydra_down(breath, jaw):
    """Slumped on its belly, its necks spread over the ground. Its back rises as it breathes in."""
    s = Sketch()

    def up(points):
        return [(x, y - 2 * breath * max(0.0, 107 - y) / 44) for x, y in points]

    s.part(s.tube([(90, 84), (112, 78), (126, 84), (134, 76)], [20, 13, 8, 2]), SHADE, LINE, FAR, (0, 2))

    def back(half, side):
        neck(half, [(62, 84), (44, 80), (30, 86), (26, 88)], [15, 12, 10, 9], SECOND)
        head_side(half, 24, 88, -8, SECOND, left=True, dead=True)

    s.both_sides(back)
    body = s.shape(up([(36, 92), (40, 76), (54, 66), (72, 63), (90, 66), (104, 76), (108, 92), (100, 104), (72, 107), (44, 104)]))
    s.part(body, BASE, LINE, SHADE, (0, 4))
    scales(s, up(((52, 74), (62, 70), (80, 70), (90, 75), (58, 80), (84, 80))))
    for x, y in up(((72, 63), (72, 72), (72, 81))):
        s.part(s.shape([(x - 4, y + 4), (x, y - 5), (x + 4, y + 4)], True), SHADE, LINE)

    def front(half, side):
        half.part(half.shape([(38, 88), (50, 84), (54, 96), (44, 104), (30, 106), (28, 101), (38, 98)]), BASE, LINE, SHADE, (0, 2))
        claws(half, 30, 106, 3)
        neck(half, [(62, 92), (50, 104), (36, 110), (28, 109)], [16, 13, 10, 9], NEAR)
        head_side(half, 25, 108, -4, NEAR, jaw, left=True, dead=True)
        neck(half, [(66, 94), (62, 104), (56, 112), (50, 115)], [15, 12, 10, 9], NEAR)
        head_side(half, 48, 115, -14, NEAR, left=True, dead=True)

    s.both_sides(front)
    neck(s, [(72, 88), (74, 100), (72, 110), (78, 115)], [18, 14, 11, 9], NEAR)
    head_side(s, 80, 115, 4, NEAR, jaw, dead=True)
    return s
