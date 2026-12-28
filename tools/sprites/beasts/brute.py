"""A forgotten beast: a huge eyeless brute with great horns, its ribs on the outside.

Its spikes, ribs, horns and tusks are measured once, for one side of the beast, and drawn from
those measurements in every picture. So its left matches its right, and each bone stays in its
place while the beast turns.
"""

import math

import numpy as np

from flat_draw import Sketch, curve, place, swing

from . import BONE, BONE_SHADE, GROUND, blow, step, swell, wave

HIDE, SHADE, FAR, LINE = (152, 142, 160), (116, 106, 126), (82, 74, 94), (38, 32, 46)
MOUTH, GUM = (96, 34, 44), (150, 66, 70)

# How much of what is ahead and of what is to the beast's right lies to the right of the picture.
TURNS = {"south": (0, -1), "southeast": (0.7, -0.7), "east": (1, 0), "northeast": (0.7, 0.7), "north": (0, 1)}
TILT = 0.2  # How much lower something is drawn for being nearer.
TILTS = {"northeast": 0.4, "north": 0.4}  # The same for the body from behind, where more of its back shows.

# The body from its side: (ahead of the picture's middle, height in the picture), and half its width.
BACK = ((-46, 80), (-44, 64), (-32, 46), (-14, 34), (6, 30), (22, 36), (30, 50))
BELLY = ((-46, 80), (-40, 90), (-28, 92), (-10, 88), (12, 82), (26, 68), (30, 50))
WIDE = 36
# The spikes along the middle of the back: where each stands, how high it is and how far it leans back.
SPIKES = ((-40, 10, 3), (-30, 10, 3), (-18, 11, 2), (-5, 11, 1), (8, 11, 0))
RIBBED = SPIKES[1:4]  # A pair of ribs grows from each of these.
# A horn and a tusk, from the middle of the head: (ahead, out to the side, down).
HORN = ((-5, 12, 1), (3, 30, -1), (9, 39, -14), (10, 32, -29))
TUSK = ((-3, 12, 15), (4, 25, 16), (10, 30, 5))
# The ribs that end on the breast: (ahead, out to the side, height in the picture).
BREAST = (((23, 6, 73), (19, 18, 72), (13, 27, 65)), ((20, 5, 82), (17, 16, 81), (11, 25, 75)), ((15, 4, 90), (12, 13, 91), (7, 20, 85)))


def seen(facing, ahead, right, y):
    """Where a point is in the picture: so far ahead of its middle, so far to the beast's right, and so high."""
    across, side = TURNS[facing]
    return 72 + ahead * across + right * side, y + TILTS.get(facing, TILT) * (right * across - ahead * side)


def skin(ahead, around):
    """The point of the body so far ahead, and so far around it from the back (0) over the flank to the belly (pi)."""
    top, low = (np.interp(ahead, *zip(*line)) for line in (BACK, BELLY))
    wide = WIDE * math.sqrt(max(0.0, 1 - ((ahead + 8) / 38) ** 2))
    return np.array((ahead, wide * math.sin(around), (top + low) / 2 - (low - top) / 2 * math.cos(around)))


def faces(facing, ahead, around, right):
    """Whether that point of the body is on the side that is seen."""
    out = np.cross(skin(ahead + 2, around) - skin(ahead - 2, around), skin(ahead, around + 0.05) - skin(ahead, around - 0.05))
    if out[1] < 0:
        out = -out
    across, side = TURNS[facing]
    return -side * out[0] + right * across * out[1] - TILTS.get(facing, TILT) * out[2] > 0.12 * np.linalg.norm(out)


def spikes(s, facing, up=0):
    """The row along the back, the farthest first."""
    row = SPIKES if TURNS[facing][1] < 0 else SPIKES[::-1]
    across = abs(TURNS[facing][0])
    for ahead, high, lean in row:
        if facing in TILTS:
            high *= 0.75
        y = np.interp(ahead, *zip(*BACK)) - up
        x, foot = seen(facing, ahead, 0, y)
        s.part(s.shape([(x - 4, foot + 5 + across), seen(facing, ahead - lean, 0, y - high), (x + 4, foot + 5 - across)], True), BONE, LINE)


def back_ribs(s, facing, body, up=0, sides=(1, -1)):
    """The ribs of the back, as far as they are seen, on its right (1) and its left (-1)."""
    for right in sides:
        for ahead, *_ in RIBBED:
            line = []
            for around in (0.12 + 0.1 * i for i in range(19)):
                along = ahead - 6 * math.sin(1.5 * around)
                if not faces(facing, along, around, right):
                    if line:
                        break
                    continue
                a, r, y = skin(along, around)
                line.append(seen(facing, a, right * r, y - up))
            if len(line) > 3:
                s.part(s.tube(line, [5, 4, 2]) & body, BONE, LINE)


def breast_ribs(s, facing, up=0, sides=(1, -1)):
    for right in sides:
        ribs(s, [[seen(facing, ahead, right * aside, y - up) for ahead, aside, y in rib] for rib in BREAST])


def beside(facing, x, y, bone, right):
    """A horn or a tusk of the head whose middle is at x, y, on its right (1) or its left (-1)."""
    across, side = TURNS[facing]
    return [(x + ahead * across + right * aside * side, y + down + TILT * (right * aside * across - ahead * side))
            for ahead, aside, down in bone]


def pose(t, doing):
    """How far the body is up, how far the head is besides, and how wide its jaws are."""
    if doing == "attack":
        back, hit = blow(t)
        return 2 * back - 3 * hit, 3 * back - 4 * hit, 1.5 + 6 * back
    bob = 1.8 * abs(wave(t)) if doing == "walk" else 0.9 + 0.9 * wave(t)
    if doing == "idle":
        # It yawns and shakes its head.
        return bob, 3 * swell(t) + 1.5 * swell(t) * wave(4 * t), 1.5 + 7 * swell(t) ** 2
    return bob, 1.4 * wave(t, 0.2), 1.5 + 1.5 * wave(t, 0.3)


def striking(t, side):
    """How far forward and up the arm is that it strikes with."""
    back, hit = blow(t)
    return (-6 * back + 12 * hit, 30 * back) if side == 0 else (0, 0)


def claws(s, places, far=False):
    for x, y in places:
        s.part(s.shape([(x - 3, y - 6), (x + 3, y - 6), (x + 0.5, y + 1)], True), BONE_SHADE if far else BONE, LINE)


def tooth(s, x, y, down, wide=2):
    for up in range(down):
        for dx in range(wide if up < down - 1 else 1):
            s.dot(x + dx, y + up, BONE)


def horn(s, points, widths, far=False):
    mask = s.tube(points, widths)
    s.part(mask, BONE_SHADE if far else BONE, LINE, None if far else BONE_SHADE, (0, 1))
    for x, y in curve(points, steps=4)[2:-3:3]:
        s.stroke([(x - 1, y - 2), (x + 1, y + 2)], BONE_SHADE, s.inside(mask))


def ribs(s, arcs):
    for points in arcs:
        s.part(s.tube(points, [5, 4, 2]), BONE, LINE)


def arm_front(half, side, lift, front):
    def at(points):
        return swing(points, 50, GROUND, 0, lift)

    lower = half.shape(at([(20, 70), (36, 72), (40, 92), (42, 104), (38, 109), (18, 109), (16, 102), (18, 88)]))
    half.part(lower, HIDE, LINE, SHADE, (2, 0))
    upper = half.shape(at([(24, 48), (38, 36), (54, 42), (52, 58), (38, 78), (24, 80), (18, 72)]))
    half.part(upper, HIDE, LINE, SHADE, (0, 3), join=half.shape([(42, 36), (70, 36), (70, 62), (46, 60)]))
    half.stroke(at(curve([(30, 54), (28, 62), (30, 70)])), SHADE)
    if front:
        claws(half, [(x, 111 - lift) for x in (21, 28, 35)])
        half.stroke(at([(24, 98), (24, 102)]), SHADE)
        half.stroke(at([(32, 98), (32, 102)]), SHADE)
    else:
        claws(half, [(x, 111 - lift) for x in (19, 25)], True)


def leg_front(half, side, lift, front):
    points = swing([(48, 82), (62, 80), (64, 94), (61, 104), (62, 109), (44, 109), (46, 98)], 82, GROUND, 0, lift)
    half.part(half.shape(points), FAR if front else HIDE, LINE, None if front else SHADE, (2, 0))
    claws(half, [(x, 111 - lift) for x in (48, 54, 60)], front)


def brute_south(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob, nod, gape = pose(t, doing)
    nod += bob
    lifts = [step(t, shift, 6, 6)[1] if walking else 0 for shift in (0.0, 0.5)]
    arms = [striking(t, side)[1] for side in (0, 1)] if doing == "attack" else lifts

    def up(points):
        return [(x, y - bob) for x, y in points]

    s.both_sides(lambda half, side: leg_front(half, side, lifts[1 - side], True))
    s.even(lambda whole: spikes(whole, "south", bob + 9))
    body = s.shape(up([(36, 46), (48, 30), (72, 24), (96, 30), (108, 46), (104, 68), (94, 88), (72, 94), (50, 88), (40, 68)]))
    s.even(lambda whole: whole.part(body, HIDE, LINE, SHADE, (0, 4)))

    s.both_sides(lambda half, side: breast_ribs(half, "south", bob, (1,)))
    s.both_sides(lambda half, side: arm_front(half, side, arms[side], True))

    def horns(half, side):
        horn(half, beside("south", 72, 46 - nod, HORN, 1), [11, 10, 7, 2])
        horn(half, beside("south", 72, 46 - nod, TUSK, 1), [6, 5, 2])

    s.both_sides(horns)

    def head(whole):
        jaw = whole.shape([(52, 66 - nod), (92, 66 - nod), (91, 78 - nod + gape), (82, 84 - nod + gape), (62, 84 - nod + gape), (53, 78 - nod + gape)])
        whole.part(jaw, SHADE, LINE)
        whole.fill(whole.shape([(56, 64 - nod), (88, 64 - nod), (87, 75 - nod + gape), (80, 79 - nod + gape), (64, 79 - nod + gape), (57, 75 - nod + gape)]), MOUTH)
        whole.fill(whole.shape([(64, 73 - nod + gape), (80, 73 - nod + gape), (78, 79 - nod + gape), (66, 79 - nod + gape)]), GUM)
        skull = whole.shape([(52, 64 - nod), (52, 52 - nod), (58, 42 - nod), (72, 38 - nod), (86, 42 - nod), (92, 52 - nod), (92, 64 - nod), (84, 67 - nod), (72, 65 - nod), (60, 67 - nod)])
        whole.part(skull, HIDE, LINE, SHADE, (0, 3))

    s.even(head)
    y = round(65 - nod)

    def face(half, side):
        # Smooth skin where the eyes would be, and slits to smell with.
        half.stroke(curve([(56, y - 15), (62, y - 13), (67, y - 9)]), SHADE)
        half.stroke(curve([(62, y - 20), (66, y - 18), (69, y - 14)]), SHADE)
        half.stroke([(69, y - 8), (68, y - 5)], LINE)
        for x, long in ((58, 6), (62, 4), (66, 5), (70, 4)):
            tooth(half, x, y, long)
        for x, long in ((60, 4), (65, 3)):
            for up_by in range(long):
                half.dot(x, round(78 - nod + gape) - up_by, BONE)
                half.dot(x + 1, round(78 - nod + gape) - up_by, BONE)

    s.both_sides(face)
    return s


def brute_north(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob, nod, gape = pose(t, doing)
    nod += bob
    lifts = [step(t, shift, 6, 6)[1] if walking else 0 for shift in (0.0, 0.5)]
    arms = [striking(t, side)[1] for side in (0, 1)] if doing == "attack" else lifts

    def up(points):
        return [(x, y - bob) for x, y in points]

    s.both_sides(lambda half, side: horn(half, beside("north", 72, 38 - nod, HORN, -1), [11, 10, 7, 2]))
    s.even(lambda whole: whole.part(whole.shape(up([(56, 36), (62, 24), (72, 21), (82, 24), (88, 36), (80, 44), (64, 44)])), SHADE, LINE))
    s.both_sides(lambda half, side: arm_front(half, side, arms[side], False))
    body = s.shape(up([(38, 48), (50, 34), (72, 29), (94, 34), (106, 48), (102, 70), (94, 88), (84, 97), (60, 97), (50, 88), (42, 70)]))
    s.even(lambda whole: whole.part(body, HIDE, LINE, SHADE, (0, 4)))

    s.both_sides(lambda half, side: back_ribs(half, "north", body, bob, (-1,)))
    s.both_sides(lambda half, side: leg_front(half, side, lifts[1 - side], False))
    rump = s.shape(up([(52, 82), (62, 78), (82, 78), (92, 82), (88, 95), (72, 99), (56, 95)]))
    s.even(lambda whole: whole.part(rump, HIDE, LINE, SHADE, (0, 3), join=s.shape(up([(50, 70), (94, 70), (92, 89), (52, 89)]))))
    s.even(lambda whole: whole.stroke(up([(71.5, 88), (71.5, 97)]), SHADE))
    s.even(lambda whole: spikes(whole, "north", bob))
    return s


def brute_east(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob, nod, gape = pose(t, doing)
    nod += bob
    feet = [step(t, shift, 7, 6) if walking else (0, 0) for shift in (0.5, 0.0, 0.0, 0.5)]  # far leg, far arm, near leg, near arm
    if doing == "attack":
        feet[3] = striking(t, 0)

    def up(points):
        return [(x, y - bob) for x, y in points]

    far_leg = swing([(44, 74), (60, 74), (62, 90), (56, 100), (64, 108), (42, 108), (44, 96)], 76, 108, *feet[0])
    s.part(s.shape(far_leg), FAR, LINE)
    claws(s, [(x + feet[0][0], 109 - feet[0][1]) for x in (56, 62)], True)
    far_arm = swing([(82, 48), (98, 50), (106, 70), (104, 88), (110, 108), (92, 108), (90, 88), (84, 70)], 56, 108, *feet[1])
    s.part(s.shape(far_arm), FAR, LINE)
    claws(s, [(x + feet[1][0], 109 - feet[1][1]) for x in (98, 105)], True)
    spikes(s, "east", bob)
    body = s.shape(up([(26, 80), (28, 64), (40, 46), (58, 34), (78, 30), (94, 36), (102, 50), (98, 68), (84, 82), (62, 88), (44, 92), (32, 90)]))
    s.part(body, HIDE, LINE, SHADE, (0, 4))
    back_ribs(s, "east", body, bob)
    horn(s, beside("east", 105, 46 - nod, HORN, -1), [11, 10, 7, 2], True)
    jaw = s.shape([(90, 68 - nod), (104, 72 - nod), (122, 72 - nod + gape), (130, 70 - nod + gape), (129, 78 - nod + gape), (118, 84 - nod + gape), (100, 82 - nod + gape / 2)])
    s.part(jaw, SHADE, LINE)
    s.fill(s.shape([(100, 66 - nod), (128, 66 - nod), (127, 73 - nod + gape), (104, 75 - nod + gape / 2)]), MOUTH)
    skull = s.shape([(86, 70 - nod), (86, 52 - nod), (96, 42 - nod), (110, 42 - nod), (122, 50 - nod), (133, 58 - nod), (133, 67 - nod), (118, 69 - nod), (104, 70 - nod)])
    s.part(skull, HIDE, LINE, SHADE, (0, 3), join=s.shape(up([(76, 40), (90, 40), (92, 74), (76, 74)])))
    y = round(68 - nod)
    s.stroke([(127, y - 9), (129, y - 6)], LINE)
    s.stroke(curve([(106, y - 15), (113, y - 14), (119, y - 10)]), SHADE)
    for x, long in ((106, 4), (111, 5), (116, 4), (121, 6), (126, 5), (130, 4)):
        tooth(s, x, y, long)
    for x, long in ((109, 3), (118, 4), (125, 3)):
        for up_by in range(long):
            s.dot(x, round(74 - nod + gape) - up_by, BONE)
            s.dot(x + 1, round(74 - nod + gape) - up_by, BONE)
    horn(s, beside("east", 105, 46 - nod, HORN, 1), [11, 10, 7, 2])
    horn(s, beside("east", 105, 46 - nod, TUSK, 1), [6, 5, 2])
    near_leg = swing([(26, 78), (38, 70), (52, 76), (54, 90), (46, 99), (48, 103), (56, 109), (32, 109), (32, 98), (27, 90)], 76, GROUND, *feet[2])
    s.part(s.shape(near_leg), HIDE, LINE, SHADE, (-2, 0), join=s.shape(up([(28, 66), (56, 66), (54, 84), (30, 84)])))
    claws(s, [(x + feet[2][0], 111 - feet[2][1]) for x in (40, 47, 54)])
    near_arm = swing([(64, 50), (76, 42), (90, 50), (92, 66), (86, 80), (86, 96), (94, 109), (70, 109), (68, 92), (64, 74)], 56, GROUND, *feet[3])
    s.part(s.shape(near_arm), HIDE, LINE, SHADE, (-2, 0), join=s.shape(up([(66, 40), (90, 40), (90, 58), (66, 60)])))
    claws(s, [(x + feet[3][0], 111 - feet[3][1]) for x in (77, 84, 91)])
    s.stroke(up(curve([(72, 58), (70, 66), (73, 74)])), SHADE)
    return s


def aslant(foot, away=False):
    """How far across and up a foot is, seen from between two sides, that is so far forward and up."""
    ahead, lift = foot
    return 0.7 * ahead, lift + (0.14 if away else -0.14) * ahead


def feet_aslant(t, doing, away=False):
    """The far leg, the far arm, the near leg and the near arm, which strikes."""
    feet = [step(t, shift, 7, 6) if doing == "walk" else (0, 0) for shift in (0.5, 0.0, 0.0, 0.5)]
    if doing == "attack":
        feet[3] = striking(t, 0)
    return [aslant(foot, away) for foot in feet]


def brute_southeast(t, doing):
    """From between its front and its right side. Whatever is nearer stands a little lower."""
    s = Sketch()
    bob, nod, gape = pose(t, doing)
    nod += bob
    far_leg, far_arm, near_leg, near_arm = feet_aslant(t, doing)

    def up(points):
        return [(x, y - bob) for x, y in points]

    def head(points):
        return [(x, y - nod) for x, y in points]

    def low(points):
        return [(x, y - nod + gape) for x, y in points]

    leg = swing([(52, 80), (70, 80), (73, 94), (70, 101), (73, 106), (54, 106), (55, 97)], 80, 106, *far_leg)
    s.part(s.shape(leg), FAR, LINE)
    claws(s, [(x + far_leg[0], 108 - far_leg[1]) for x in (60, 66, 71)], True)
    arm = swing([(92, 50), (106, 40), (122, 48), (126, 64), (121, 78), (120, 92), (123, 107), (99, 107), (100, 90), (94, 74)], 54, 107, *far_arm)
    s.part(s.shape(arm), HIDE, LINE, SHADE, (2, 0))
    claws(s, [(x + far_arm[0], 109 - far_arm[1]) for x in (105, 112, 119)])
    spikes(s, "southeast", bob + 3)
    body = s.shape(up([(28, 80), (30, 64), (38, 48), (51, 35), (68, 28), (84, 29), (98, 38), (105, 52), (104, 70), (98, 86), (84, 94), (64, 95), (46, 93), (33, 90)]))
    s.part(body, HIDE, LINE, SHADE, (0, 4))
    back_ribs(s, "southeast", body, bob)
    breast_ribs(s, "southeast", bob)
    leg = swing([(27, 78), (37, 70), (50, 76), (52, 90), (46, 99), (49, 103), (54, 109), (30, 109), (31, 99), (27, 90)], 76, 109, *near_leg)
    s.part(s.shape(leg), HIDE, LINE, SHADE, (-2, 0), join=s.shape(up([(29, 66), (54, 66), (52, 84), (31, 84)])))
    claws(s, [(x + near_leg[0], 111 - near_leg[1]) for x in (38, 45, 52)])

    def reach(points):
        return swing(points, 50, 112, *near_arm)

    s.part(s.shape(reach([(43, 70), (61, 72), (66, 92), (69, 106), (66, 112), (42, 112), (40, 104), (42, 88)])), HIDE, LINE, SHADE, (2, 0))
    s.part(s.shape(reach([(44, 58), (57, 48), (70, 51), (74, 64), (65, 79), (50, 83), (41, 77), (39, 67)])), HIDE, LINE, SHADE, (0, 3),
           join=s.shape(up([(45, 44), (62, 38), (80, 44), (80, 68), (64, 64), (52, 56)])))
    s.stroke(reach(curve([(48, 62), (46, 69), (48, 76)])), SHADE)
    claws(s, [(x + near_arm[0], 114 - near_arm[1]) for x in (48, 56, 64)])
    for x in (52, 60):
        s.stroke(reach([(x, 101), (x, 105)]), SHADE)

    horn(s, beside("southeast", 97, 46 - nod, HORN, -1), [11, 10, 7, 2])
    horn(s, beside("southeast", 97, 46 - nod, TUSK, -1), [6, 5, 2])
    jaw = s.shape(head([(80, 66), (120, 66)]) + low([(123, 72), (119, 82), (106, 87), (92, 85), (82, 78)]))
    s.part(jaw, SHADE, LINE)
    s.fill(s.shape(head([(86, 65), (120, 65)]) + low([(120, 73), (115, 79), (104, 82), (93, 80), (87, 74)])), MOUTH)
    s.fill(s.shape(low([(98, 75), (113, 74), (114, 79), (104, 82), (97, 81)])), GUM)
    skull = s.shape(head([(77, 65), (76, 53), (82, 43), (95, 38), (108, 41), (117, 49), (124, 57), (125, 65), (118, 68), (106, 69), (92, 67), (83, 68)]))
    s.part(skull, HIDE, LINE, SHADE, (0, 3))
    y = round(66 - nod)
    s.stroke(curve([(87, y - 15), (95, y - 14), (103, y - 9)]), SHADE)
    s.stroke(curve([(97, y - 21), (103, y - 19), (108, y - 14)]), SHADE)
    s.stroke(curve([(119, y - 13), (116, y - 12), (114, y - 9)]), SHADE)
    s.stroke([(110, y - 8), (109, y - 5)], LINE)
    s.stroke([(117, y - 8), (118, y - 5)], LINE)
    for x, long in ((87, 4), (92, 5), (97, 4), (102, 6), (107, 4), (111, 5), (115, 4), (119, 6)):
        tooth(s, x, y + 1, long)
    for x, high, long in ((91, 78, 3), (97, 80, 4), (110, 80, 4), (116, 77, 3)):
        for up_by in range(long):
            s.dot(x, round(high - nod + gape) - up_by, BONE)
            s.dot(x + 1, round(high - nod + gape) - up_by, BONE)
    horn(s, beside("southeast", 97, 46 - nod, HORN, 1), [11, 10, 7, 2])
    horn(s, beside("southeast", 97, 46 - nod, TUSK, 1), [6, 5, 2])
    return s


def brute_northeast(t, doing):
    """From between its back and its right side."""
    s = Sketch()
    bob, nod, gape = pose(t, doing)
    nod += bob
    far_leg, far_arm, near_leg, near_arm = feet_aslant(t, doing, True)

    def up(points):
        return [(x, y - bob) for x, y in points]

    def head(points):
        return [(x, y - nod) for x, y in points]

    arm = swing([(40, 60), (58, 60), (60, 90), (60, 105), (40, 105), (41, 90)], 60, 105, *far_arm)
    s.part(s.shape(arm), FAR, LINE)
    for right in (-1, 1):
        horn(s, beside("northeast", 97, 43 - nod, HORN, right), [11, 10, 7, 2])
    s.part(s.shape(head([(82, 46), (85, 31), (96, 24), (108, 26), (117, 34), (124, 45), (123, 54), (104, 60)])), SHADE, LINE)
    body = s.shape(up([(28, 80), (31, 62), (41, 45), (55, 33), (72, 28), (88, 31), (100, 42), (106, 56), (104, 72), (98, 86), (86, 94), (66, 98), (46, 96), (33, 90)]))
    s.part(body, HIDE, LINE, SHADE, (0, 4))
    back_ribs(s, "northeast", body, bob)

    def reach(points):
        return swing(points, 50, GROUND, *near_arm)

    s.part(s.shape(reach([(98, 70), (117, 70), (120, 90), (122, 104), (118, 110), (98, 110), (95, 103), (97, 88)])), HIDE, LINE, SHADE, (2, 0))
    s.part(s.shape(reach([(94, 47), (108, 38), (121, 46), (127, 62), (123, 76), (112, 81), (98, 77), (92, 62)])), HIDE, LINE, SHADE, (0, 3),
           join=s.shape(up([(84, 36), (104, 36), (102, 62), (86, 62)])))
    s.stroke(reach(curve([(116, 54), (118, 62), (116, 71)])), SHADE)
    claws(s, [(x + near_arm[0], 111 - near_arm[1]) for x in (114, 120)], True)

    leg = swing([(30, 80), (46, 80), (49, 94), (47, 102), (49, 109), (30, 109), (31, 98)], 82, 109, *far_leg)
    s.part(s.shape(leg), HIDE, LINE, SHADE, (2, 0), join=s.shape(up([(30, 70), (50, 70), (50, 88), (32, 88)])))
    claws(s, [(x + far_leg[0], 110 - far_leg[1]) for x in (40, 46)], True)
    leg = swing([(52, 80), (70, 76), (78, 88), (74, 98), (75, 105), (78, 112), (54, 112), (55, 100)], 82, 112, *near_leg)
    s.part(s.shape(leg), HIDE, LINE, SHADE, (2, 0), join=s.shape(up([(48, 68), (76, 68), (74, 90), (50, 90)])))
    claws(s, [(x + near_leg[0], 113 - near_leg[1]) for x in (68, 75)], True)
    s.part(s.shape(up([(31, 82), (42, 78), (60, 78), (74, 84), (72, 96), (56, 100), (40, 97), (32, 92)])), HIDE, LINE, SHADE, (0, 3),
           join=s.shape(up([(26, 68), (80, 68), (78, 92), (28, 90)])))
    s.stroke(up(curve([(43, 86), (45, 92), (45, 98)])), SHADE)
    spikes(s, "northeast", bob)
    return s


def brute(facing, t, doing):
    return {"south": brute_south, "north": brute_north, "east": brute_east,
            "southeast": brute_southeast, "northeast": brute_northeast}[facing](t, doing)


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
        ribs(half, ([(69, 64), (52, 68), (42, 80)], [(69, 73), (55, 77), (46, 90)], [(69, 82), (58, 86), (51, 97)]))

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
