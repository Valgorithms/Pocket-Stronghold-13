"""The roc: a bird of prey the size of a house."""

from flat_draw import Sketch, curve, place, swing

from . import EYE, EYE_LOW, GROUND, PUPIL, blow, glance, step, swell, wave

BROWN, SHADE, FAR, LINE = (152, 108, 68), (114, 78, 52), (82, 58, 50), (46, 30, 30)
FLIGHT, FLIGHT_SHADE = (100, 70, 56), (76, 54, 48)
PALE, PALE_SHADE = (232, 220, 186), (198, 180, 142)
GOLD, GOLD_SHADE = (238, 180, 64), (188, 126, 42)
TALON = (70, 62, 74)

# A wing's feathers as (root, tip), from its shoulder at 0, 0, for a wing out to the left.
OPEN_WING = [((-26, -22), tip) for tip in ((-51, -45), (-56, -35), (-57, -23), (-54, -11), (-48, -1))] + [
    ((-24, -16), (-39, 6)), ((-19, -11), (-30, 11)), ((-13, -7), (-20, 14)), ((-7, -3), (-11, 15))]
OPEN_COVER = [(4, 2), (-4, -8), (-16, -18), (-28, -28), (-34, -26), (-36, -18), (-32, -8), (-24, -2), (-15, 4), (-6, 8), (2, 8)]
SIDE_WING = [((-16, -34), tip) for tip in ((-30, -58), (-42, -53), (-52, -44), (-58, -32), (-59, -20), (-56, -8))] + [
    ((-14, -26), (-50, 3)), ((-10, -18), (-42, 10)), ((-6, -12), (-32, 14)), ((-2, -6), (-21, 16))]
SIDE_COVER = [(8, 2), (4, -14), (-4, -30), (-12, -43), (-20, -42), (-28, -34), (-32, -22), (-30, -10), (-22, 0), (-12, 8), (0, 10)]


def feather(s, root, tip, tone, line, wide=7.0):
    s.part(s.tube([root, ((root[0] + tip[0]) / 2, (root[1] + tip[1]) / 2 + 1), tip], [wide * 0.7, wide, wide, wide * 0.45]), tone, line)


def wing(s, x, y, degrees, feathers, cover, colours, reach=1.0):
    """A wing raised by turning it about its shoulder at x, y."""
    flight, coat, under, line = colours
    feathers = [[(px * reach, py * reach) for px, py in points] for points in feathers]
    cover = [(px * reach, py * reach) for px, py in cover]
    for i in range(len(feathers)):
        root, tip = place(feathers[i], x, y, degrees)
        feather(s, root, tip, flight, line)
    mask = s.shape(place(cover, x, y, degrees))
    s.part(mask, coat, line)
    # Two rows of short feathers along the wing, as a scalloped edge.
    for size, colour in ((0.78, under), (0.52, under)):
        for px, py in curve(place([(a * size, b * size) for a, b in cover[4:10]], x, y, degrees), steps=3):
            for dx, dy in ((-1, 0), (0, 1), (1, 1), (2, 0)):
                s.dot(px + dx, py + dy, colour, s.inside(mask))


NEAR_WING = (FLIGHT, BROWN, SHADE, LINE)
FAR_WING = (FLIGHT_SHADE, FAR, LINE, LINE)
BACK_WING = (FLIGHT, SHADE, FAR, LINE)


def foot_side(s, x, y, far=False):
    tone = GOLD_SHADE if far else GOLD
    for dx, wide in ((-5, 3.5), (9, 4)):
        s.part(s.tube([(x, y - 4), (x + dx * 0.6, y - 3), (x + dx, y - 1.5)], [wide, wide, 2.5]), tone, LINE)
    for dx in (-6, 10, 11):
        s.dot(x + dx, y - 1, TALON)
        s.dot(x + dx, y - 2, TALON)


def head_side(s, x, y, dead=False):
    """The head in profile, facing right."""
    def at(points):
        return place(points, x, y)

    for tip in ((-15, -9), (-16, -4), (-14, 1)):
        s.part(s.shape(at([(-4, -7), tip, (-6, tip[1] + 6)]), True), BROWN, LINE)
    s.part(s.shape(at([(-9, 8), (-10, -2), (-5, -10), (3, -11), (9, -7), (10, 0), (7, 6), (2, 9)])), PALE, LINE, PALE_SHADE, (0, 2))
    beak = s.shape(at([(7, -5), (13, -6), (19, -3), (21, 3), (19, 9), (17, 4), (12, 4), (7, 3)]))
    s.part(beak, GOLD, LINE, GOLD_SHADE, (0, 2))
    s.stroke(at([(7, 1), (12, 1.5), (16, 1)]), LINE)
    s.dot(*at([(12, -3)])[0], LINE)
    if dead:
        s.stroke(at([(1, -2), (3, -1), (5, -2)]), LINE)
        return
    s.stroke(at([(-1, -6), (3, -5), (7, -3)]), LINE)
    for dx, dy in ((2, -4), (3, -4), (4, -4), (2, -3), (3, -3), (4, -3), (5, -3), (3, -2), (4, -2)):
        s.dot(x + dx, y + dy, EYE if dy < -2 else EYE_LOW)
    s.dot(x + 4, y - 3, PUPIL)
    s.dot(x + 4, y - 4, PUPIL)


def pose(t, doing, facing):
    """How far the wings are raised, in degrees, how far the body bobs, and where the head is from where it rests."""
    if doing == "walk":
        return 13 * wave(t), 1.2 * wave(t, 0.5), (0, 0)
    if doing == "attack":
        # It rears up with its wings high, and hacks down with its beak as they beat.
        back, hit = blow(t)
        (ax, ay), (bx, by) = {"east": ((-6, -2), (16, 24)), "south": ((0, -4), (0, 24)), "north": ((0, 3), (0, -5))}[facing]
        return 15 * back - 11 * hit, 3 * back - 3 * hit, (ax * back + bx * hit, ay * back + by * hit)
    if doing == "idle":
        # It shakes out its feathers and looks about.
        look = glance(t)
        head = (3 * look, 5 * max(0.0, -look)) if facing == "east" else (3 * look, 0)
        return 4 + 9 * swell(t) * wave(3 * t), 1.5 * swell(t), head
    return 6 * wave(t), 1.2 * wave(t, 0.4), (0, 0.8 * wave(t, 0.15))


def roc_east(t, doing):
    s = Sketch()
    walking = doing == "walk"
    raised, bob, (hx, hy) = pose(t, doing, "east")
    near, far = (step(t, shift, 6, 5) if walking else (0, 0) for shift in (0.0, 0.5))

    def up(points):
        return [(x, y - bob) for x, y in points]

    wing(s, 80, 58 - bob, raised * 0.6 + 12, SIDE_WING, SIDE_COVER, FAR_WING, 0.8)
    s.part(s.tube([(76, 90), (76 + far[0] / 2, 98 - far[1] / 2), (78 + far[0], 108 - far[1])], [8, 5, 5]), GOLD_SHADE, LINE)
    foot_side(s, 78 + far[0], GROUND - 1 - far[1], True)
    for tip in ((22, 86), (20, 93), (24, 100)):
        feather(s, (48, 82 - bob), (tip[0], tip[1] - bob + wave(t, 0.2)), FLIGHT, LINE, 8)
    s.part(s.shape(up([(74, 72), (80 + hx * 0.4, 50 + hy * 0.4), (88 + hx, 38 + hy), (99 + hx, 42 + hy), (99 + hx * 0.8, 54 + hy * 0.8), (96, 72 + hy * 0.2), (86, 90), (72, 92)])),
           PALE, LINE, PALE_SHADE, (0, 3))
    body = s.shape(up([(40, 84), (44, 72), (56, 60), (72, 54), (84, 58), (86, 72), (80, 88), (66, 96), (50, 94)]))
    s.part(body, BROWN, LINE, SHADE, (0, 4))
    for x, y in up(((84, 62), (90, 66), (85, 74), (90, 56), (84, 82))):
        s.stroke([(x, y), (x + 1, y + 1), (x + 2, y)], PALE_SHADE)
    thigh = s.shape(up([(56, 82), (68, 78), (76, 86), (72, 98), (64, 100), (57, 94)]))
    s.part(s.tube([(66, 94 - bob), (65 + near[0] / 2, 101 - near[1] / 2), (67 + near[0], 108 - near[1])], [8, 6, 6]), GOLD, LINE)
    foot_side(s, 67 + near[0], GROUND - near[1])
    s.part(thigh, BROWN, LINE, SHADE, (0, 3), join=s.shape(up([(50, 74), (80, 74), (78, 90), (52, 90)])))
    wing(s, 72, 64 - bob, raised * 0.8 - 4, SIDE_WING, SIDE_COVER, NEAR_WING, 0.95)
    head_side(s, 94 + round(hx), round(36 - bob * 0.5 + hy))
    return s


def leg_front(half, lift, tone=GOLD):
    half.part(half.tube([(60, 92), (59, 100 - lift / 2), (58, 107 - lift)], [8, 6, 6]), tone, LINE)
    for tip in (49, 58, 66):
        half.part(half.tube([(58, 107 - lift), ((58 + tip) / 2, 108 - lift), (tip, 109.5 - lift)], [4, 4, 3]), tone, LINE)
        for dx in (0, 1):
            half.dot(tip - 1 + dx, round(GROUND - lift), TALON)


def roc_south(t, doing):
    s = Sketch()
    walking = doing == "walk"
    raised, bob, (hx, hy) = pose(t, doing, "south")
    lifts = [step(t, shift, 6, 5)[1] if walking else 0 for shift in (0.0, 0.5)]

    def up(points):
        return [(x, y - bob) for x, y in points]

    for tip in ((62, 100), (72, 103), (82, 100)):
        feather(s, (72, 84 - bob), (tip[0], tip[1] - bob), FLIGHT_SHADE, LINE, 8)
    s.both_sides(lambda half, side: wing(half, 61, 58 - bob, raised, OPEN_WING, OPEN_COVER, BACK_WING, 0.92))
    s.both_sides(lambda half, side: leg_front(half, lifts[side]))
    s.part(s.shape(up([(54, 62), (62, 50), (72, 46), (82, 50), (90, 62), (90, 80), (84, 94), (72, 98), (60, 94), (54, 80)])), BROWN, LINE, SHADE, (0, 3))
    breast = s.shape(up([(62, 44), (72, 40), (82, 44), (85, 62), (82, 80), (72, 90), (62, 80), (59, 62)]))
    s.fill(breast, PALE)
    for y, xs in ((58, (66, 76)), (65, (62, 71, 80)), (72, (66, 76)), (79, (71,))):
        for x in xs:
            s.stroke(up([(x - 1, y), (x + 0.5, y + 2), (x + 2, y)]), PALE_SHADE)

    def thigh(half, side):
        half.part(half.shape(up([(52, 80), (60, 78), (67, 84), (65, 95), (58, 98), (52, 92)])), BROWN, LINE, SHADE, (0, 3))

    s.both_sides(thigh)
    y = round(33 - bob * 0.5 + hy)
    head = Sketch()

    def crest(half, side):
        for tip in ((61, y - 13), (58, y - 7), (60, y - 1)):
            half.part(half.shape([(69, y - 8), tip, (65, tip[1] + 6)], True), BROWN, LINE)

    head.both_sides(crest)
    head.part(head.shape([(63, y - 2), (66, y - 9), (72, y - 11), (78, y - 9), (81, y - 2), (79, y + 6), (75, y + 10), (69, y + 10), (65, y + 6)]),
           PALE, LINE, PALE_SHADE, (0, 2))

    def eye(half, side):
        half.fill(half.shape([(63, y - 6), (70, y - 4), (70, y + 1), (64, y)], True), SHADE)
        half.stroke([(64, y - 5), (70, y - 3)], LINE)
        for x, row in ((66, -4), (65, -3), (66, -3), (67, -3), (66, -2), (67, -2)):
            half.dot(x, y + row, EYE if row < -2 else EYE_LOW)
        half.dot(67, y - 3, PUPIL)
        half.dot(67, y - 2, PUPIL)

    head.both_sides(eye)
    head.part(head.shape([(69, y - 2), (75, y - 2), (77, y + 4), (74, y + 10), (72, y + 13), (70, y + 10), (67, y + 4)]), GOLD, LINE, GOLD_SHADE, (0, 2))
    head.dot(70, y + 1, LINE)
    head.dot(73, y + 1, LINE)
    s.slide(head, round(hx))
    return s


def roc_north(t, doing):
    s = Sketch()
    walking = doing == "walk"
    raised, bob, (hx, hy) = pose(t, doing, "north")
    lifts = [step(t, shift, 6, 5)[1] if walking else 0 for shift in (0.0, 0.5)]

    def up(points):
        return [(x, y - bob) for x, y in points]

    s.both_sides(lambda half, side: leg_front(half, lifts[side], GOLD_SHADE))
    y = round(33 - bob * 0.5 + hy)
    head = Sketch()

    def crest(half, side):
        for tip in ((61, y - 13), (58, y - 7), (60, y - 1)):
            half.part(half.shape([(69, y - 8), tip, (65, tip[1] + 6)], True), BROWN, LINE)

    head.both_sides(crest)
    head.part(head.shape([(63, y - 2), (66, y - 9), (72, y - 11), (78, y - 9), (81, y - 2), (81, y + 12), (84, y + 24), (72, y + 28), (60, y + 24), (63, y + 12)]),
           PALE, LINE)
    for x, low in ((67, 2), (75, 2), (71, 8), (66, 14), (76, 14)):
        head.stroke([(x, y + low), (x + 1, y + low + 2), (x + 2, y + low)], PALE_SHADE)
    s.slide(head, round(hx))
    s.both_sides(lambda half, side: wing(half, 61, 58 - bob, raised, OPEN_WING, OPEN_COVER, NEAR_WING, 0.92))
    body = s.shape(up([(54, 62), (62, 54), (72, 57), (82, 54), (90, 62), (89, 80), (82, 94), (72, 97), (62, 94), (55, 80)]))
    s.part(body, BROWN, LINE, SHADE, (0, 3))
    for low, xs in ((66, (64, 72, 80)), (74, (60, 68, 76, 84)), (82, (64, 72, 80))):
        for x in xs:
            s.stroke(up([(x - 2, low), (x, low + 2), (x + 2, low)]), SHADE)
    for tip in ((54, 101), (90, 101), (60, 105), (84, 105), (66, 107), (78, 107), (72, 108)):
        feather(s, (72 + (tip[0] - 72) * 0.3, 86 - bob), (tip[0], tip[1] - bob), FLIGHT, LINE, 8)
    s.part(s.shape(up([(60, 82), (72, 78), (84, 82), (82, 91), (72, 94), (62, 91)])), BROWN, LINE, SHADE, (0, 2), join=s.shape(up([(58, 74), (86, 74), (84, 86), (60, 86)])))
    return s


def roc(facing, t, doing):
    return {"south": roc_south, "north": roc_north, "east": roc_east}[facing](t, doing)


def roc_asleep(t):
    """Sitting low with its wings folded and its head sunk on its breast."""
    s = Sketch()
    breath = 0.5 + 0.5 * wave(t)
    for tip in ((60, 112), (72, 113), (84, 112)):
        feather(s, (72, 96), tip, FLIGHT_SHADE, LINE, 8)
    s.part(s.shape([(46, 92), (52, 74), (62, 64 - breath), (72, 62 - breath), (82, 64 - breath), (92, 74), (98, 92), (94, 105), (84, 111),
                    (60, 111), (50, 105)]), BROWN, LINE, SHADE, (0, 4))
    s.fill(s.shape([(60, 80), (72, 74), (84, 80), (88, 94), (82, 107), (72, 109), (62, 107), (56, 94)]), PALE)
    for y, xs in ((97, (62, 71, 80)), (103, (66, 76))):
        for x in xs:
            s.stroke([(x - 1, y), (x + 0.5, y + 2), (x + 2, y)], PALE_SHADE)

    def folded(half, side):
        # The long feathers lie down along the flank, under the coat of short ones.
        for root, tip in (((46, 84), (39, 113)), ((50, 86), (46, 114)), ((54, 88), (53, 113))):
            feather(half, root, tip, FLIGHT, LINE, 8)
        coat = half.shape([(58, 68 - breath), (48, 72 - breath), (40, 84), (38, 98), (46, 103), (56, 99), (61, 86)])
        half.part(coat, SHADE, LINE)
        for low in (80, 88, 95):
            for x in (43, 48, 53):
                half.stroke([(x - 2, low), (x, low + 2), (x + 2, low)], FAR, half.inside(coat))

    s.both_sides(folded)
    y = round(68 - breath)

    def crest(half, side):
        for tip in ((61, y - 13), (58, y - 7), (60, y - 1)):
            half.part(half.shape([(69, y - 8), tip, (65, tip[1] + 6)], True), BROWN, LINE)

    s.both_sides(crest)
    s.part(s.shape([(62, y - 2), (66, y - 9), (72, y - 11), (78, y - 9), (82, y - 2), (81, y + 7), (76, y + 12), (68, y + 12), (63, y + 7)]),
           PALE, LINE, PALE_SHADE, (0, 2))
    s.both_sides(lambda half, side: half.stroke([(64, y - 2), (65, y - 1), (68, y - 1), (69, y - 2)], LINE))
    s.part(s.shape([(69, y), (75, y), (77, y + 6), (74, y + 12), (72, y + 15), (70, y + 12), (67, y + 6)]), GOLD, LINE, GOLD_SHADE, (0, 2))
    s.dot(70, y + 3, LINE)
    s.dot(73, y + 3, LINE)
    return s


def roc_dead():
    """On its back, its wings flung out and its feet in the air."""
    s = Sketch()
    s.both_sides(lambda half, side: wing(half, 60, 92, -34, OPEN_WING, OPEN_COVER, BACK_WING, 0.8))
    for tip in ((62, 66), (72, 63), (82, 66)):
        feather(s, (72, 80), tip, FLIGHT, LINE, 8)

    def leg(half, side):
        half.part(half.tube([(62, 84), (60, 74), (57, 68)], [8, 6, 5]), GOLD, LINE)
        for tip in ((50, 64), (55, 60), (61, 62)):
            half.part(half.tube([(57, 68), tip], [4, 3]), GOLD, LINE)
            half.dot(tip[0], tip[1] - 1, TALON)

    s.both_sides(leg)
    s.part(s.shape([(54, 86), (62, 78), (72, 76), (82, 78), (90, 86), (90, 100), (82, 110), (72, 112), (62, 110), (54, 100)]), BROWN, LINE, SHADE, (0, 3))
    s.fill(s.shape([(62, 88), (72, 82), (82, 88), (84, 100), (78, 112), (66, 112), (60, 100)]), PALE)
    for x, y in ((66, 92), (76, 92), (71, 99), (64, 104), (78, 104)):
        s.stroke([(x - 1, y), (x + 0.5, y + 2), (x + 2, y)], PALE_SHADE)
    s.part(s.tube([(72, 104), (78, 112), (86, 114)], [18, 15, 14]), PALE, LINE, PALE_SHADE, (0, 2), join=s.shape([(60, 90), (84, 90), (84, 108), (62, 110)]))
    head_side(s, 90, 113, True)
    return s
