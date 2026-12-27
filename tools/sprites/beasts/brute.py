"""A forgotten beast: a huge eyeless brute with great horns, its ribs on the outside."""

from flat_draw import Sketch, curve, place, swing

from . import BONE, BONE_SHADE, GROUND, blow, step, swell, wave

HIDE, SHADE, FAR, LINE = (152, 142, 160), (116, 106, 126), (82, 74, 94), (38, 32, 46)
MOUTH, GUM = (96, 34, 44), (150, 66, 70)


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
    for x, y, high in ((54, 30, 9), (63, 25, 10), (72, 23, 12), (81, 25, 10), (90, 30, 9)):
        s.part(s.shape(up([(x - 4, y + 4), (x, y - high), (x + 4, y + 4)]), True), BONE, LINE)
    body = s.shape(up([(36, 46), (48, 30), (72, 24), (96, 30), (108, 46), (104, 68), (94, 88), (72, 94), (50, 88), (40, 68)]))
    s.part(body, HIDE, LINE, SHADE, (0, 4))

    def cage(half, side):
        ribs(half, [up(points) for points in ([(66, 78), (54, 76), (45, 68)], [(67, 86), (56, 85), (47, 78)], [(68, 93), (59, 93), (52, 87)])])

    s.both_sides(cage)
    s.both_sides(lambda half, side: arm_front(half, side, arms[side], True))

    def horns(half, side):
        horn(half, [(60, 46 - nod), (42, 44 - nod), (33, 32 - nod), (40, 18 - nod)], [11, 10, 7, 2])
        horn(half, [(60, 60 - nod), (48, 64 - nod), (44, 58 - nod)], [6, 5, 2])

    s.both_sides(horns)
    jaw = s.shape([(52, 66 - nod), (92, 66 - nod), (91, 78 - nod + gape), (82, 84 - nod + gape), (62, 84 - nod + gape), (53, 78 - nod + gape)])
    s.part(jaw, SHADE, LINE)
    s.fill(s.shape([(56, 64 - nod), (88, 64 - nod), (87, 75 - nod + gape), (80, 79 - nod + gape), (64, 79 - nod + gape), (57, 75 - nod + gape)]), MOUTH)
    s.fill(s.shape([(64, 73 - nod + gape), (80, 73 - nod + gape), (78, 79 - nod + gape), (66, 79 - nod + gape)]), GUM)
    skull = s.shape([(52, 64 - nod), (52, 52 - nod), (58, 42 - nod), (72, 38 - nod), (86, 42 - nod), (92, 52 - nod), (92, 64 - nod), (84, 67 - nod), (72, 65 - nod), (60, 67 - nod)])
    s.part(skull, HIDE, LINE, SHADE, (0, 3))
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

    s.both_sides(lambda half, side: horn(half, up([(58, 34), (42, 34), (33, 22), (40, 8)]), [11, 10, 7, 2]))
    s.part(s.shape(up([(56, 36), (62, 24), (72, 21), (82, 24), (88, 36), (80, 44), (64, 44)])), SHADE, LINE)
    s.both_sides(lambda half, side: arm_front(half, side, arms[side], False))
    body = s.shape(up([(38, 48), (50, 34), (72, 29), (94, 34), (106, 48), (102, 70), (94, 88), (84, 97), (60, 97), (50, 88), (42, 70)]))
    s.part(body, HIDE, LINE, SHADE, (0, 4))

    def back(half, side):
        half.stroke(up(curve([(50, 42), (56, 50), (64, 52)])), SHADE)
        ribs(half, [up(points) for points in ([(69, 56), (56, 58), (46, 68)], [(69, 65), (57, 67), (48, 76)], [(69, 74), (59, 76), (52, 84)])])

    s.both_sides(back)
    s.both_sides(lambda half, side: leg_front(half, side, lifts[1 - side], False))
    s.part(s.shape(up([(52, 82), (62, 78), (82, 78), (92, 82), (88, 95), (72, 99), (56, 95)])), HIDE, LINE, SHADE, (0, 3),
           join=s.shape(up([(50, 70), (94, 70), (92, 89), (52, 89)])))
    s.stroke(up([(71.5, 88), (71.5, 97)]), SHADE)
    for y, high in ((38, 6), (48, 7), (58, 7), (68, 6), (78, 5)):
        s.part(s.shape(up([(68, y + 5), (72, y - high), (76, y + 5)]), True), BONE, LINE)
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
    for x, y, lean in ((32, 60, -5), (42, 46, -4), (54, 36, -3), (67, 30, -2), (80, 29, 0)):
        s.part(s.shape(up([(x - 4, y + 6), (x + lean, y - 11), (x + 5, y + 4)]), True), BONE, LINE)
    body = s.shape(up([(26, 80), (28, 64), (40, 46), (58, 34), (78, 30), (94, 36), (102, 50), (98, 68), (84, 82), (62, 88), (44, 92), (32, 90)]))
    s.part(body, HIDE, LINE, SHADE, (0, 4))
    ribs(s, [up(points) for points in ([(46, 47), (40, 64), (47, 82)], [(57, 41), (51, 60), (58, 80)], [(68, 38), (63, 56), (68, 76)])])
    horn(s, [(104, 46 - nod), (116, 38 - nod), (122, 26 - nod), (118, 12 - nod)], [10, 9, 6, 2], True)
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
    horn(s, [(98, 50 - nod), (106, 38 - nod), (118, 32 - nod), (131, 34 - nod)], [12, 10, 7, 2])
    horn(s, [(94, 66 - nod), (100, 78 - nod), (110, 80 - nod)], [6, 5, 2])
    near_leg = swing([(26, 78), (38, 70), (52, 76), (54, 90), (46, 99), (48, 103), (56, 109), (32, 109), (32, 98), (27, 90)], 76, GROUND, *feet[2])
    s.part(s.shape(near_leg), HIDE, LINE, SHADE, (-2, 0), join=s.shape(up([(28, 66), (56, 66), (54, 84), (30, 84)])))
    claws(s, [(x + feet[2][0], 111 - feet[2][1]) for x in (40, 47, 54)])
    near_arm = swing([(64, 50), (76, 42), (90, 50), (92, 66), (86, 80), (86, 96), (94, 109), (70, 109), (68, 92), (64, 74)], 56, GROUND, *feet[3])
    s.part(s.shape(near_arm), HIDE, LINE, SHADE, (-2, 0), join=s.shape(up([(66, 40), (90, 40), (90, 58), (66, 60)])))
    claws(s, [(x + feet[3][0], 111 - feet[3][1]) for x in (77, 84, 91)])
    s.stroke(up(curve([(72, 58), (70, 66), (73, 74)])), SHADE)
    return s


def brute(facing, t, doing):
    return {"south": brute_south, "north": brute_north, "east": brute_east}[facing](t, doing)


def brute_dead():
    """Fallen on its face, its arms flung forward and its tongue out."""
    s = Sketch()
    for x, y, high in ((50, 62, 9), (61, 56, 10), (72, 54, 11), (83, 56, 10), (94, 62, 9)):
        s.part(s.shape([(x - 4, y + 5), (x, y - high), (x + 4, y + 5)], True), BONE, LINE)
    s.both_sides(lambda half, side: half.part(half.shape([(28, 100), (26, 88), (38, 80), (50, 88), (48, 104), (34, 107)]), FAR, LINE))
    body = s.shape([(32, 96), (36, 76), (50, 62), (72, 56), (94, 62), (108, 76), (112, 96), (96, 106), (48, 106)])
    s.part(body, HIDE, LINE, SHADE, (0, 4))

    def cage(half, side):
        ribs(half, ([(66, 64), (52, 68), (42, 80)], [(67, 72), (55, 77), (46, 90)], [(67, 81), (58, 86), (51, 97)]))

    s.both_sides(cage)

    def arms(half, side):
        arm = half.shape([(40, 88), (48, 82), (54, 92), (44, 104), (28, 110), (12, 113), (6, 107), (14, 101), (28, 98)])
        half.part(arm, HIDE, LINE, SHADE, (0, 3))
        for x, y in ((6, 105), (5, 110), (9, 114)):
            half.part(half.shape([(x + 4, y - 3), (x - 4, y + 1), (x + 5, y + 2)], True), BONE, LINE)
        horn(half, [(58, 98), (44, 98), (36, 108), (42, 118)], [11, 10, 7, 2])

    s.both_sides(arms)
    s.fill(s.shape([(56, 106), (88, 106), (86, 117), (58, 117)]), MOUTH)
    s.part(s.tube([(76, 112), (82, 118), (92, 119), (98, 116)], [9, 8, 7, 4]), GUM, LINE)
    s.part(s.shape([(52, 110), (52, 98), (60, 89), (72, 86), (84, 89), (92, 98), (92, 110), (84, 113), (72, 111), (60, 113)]), HIDE, LINE, SHADE, (0, 3))

    def face(half, side):
        half.stroke(curve([(56, 97), (62, 99), (67, 102)]), SHADE)
        half.stroke([(69, 103), (68, 106)], LINE)
        for x, long in ((57, 5), (62, 4), (67, 4)):
            tooth(half, x, 111, long)

    s.both_sides(face)
    return s
