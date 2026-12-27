"""The bronze colossus: a giant statue of a warrior, green with age."""

from flat_draw import Sketch, curve, place

from . import EYE, GROUND, blow, glance, step, swell, wave

BRONZE, SHADE, FAR, LINE = (206, 148, 76), (162, 106, 54), (112, 74, 46), (58, 36, 26)
GLINT = (236, 190, 116)
PATINA, PATINA_SHADE = (98, 164, 144), (70, 126, 114)
DARK = (34, 24, 24)


def patch(s, mask, points, colour=PATINA):
    """A run of verdigris on a part."""
    s.fill(s.shape(points) & s.inside(mask), colour)


def rivets(s, places, colour=SHADE):
    for x, y in places:
        s.dot(x, y, colour)
        s.dot(x, y + 1, LINE)


def leg_front(half, side, lift, front):
    """The left leg, seen from the front or the back."""
    def at(points):
        return [(x, y - lift * min(1, max(0, (y - 70) / 30))) for x, y in points]

    thigh = half.shape(at([(53, 76), (69, 76), (68, 90), (53, 90)]), True)
    half.part(thigh, SHADE, LINE)
    shin = half.shape(at([(51, 87), (55, 84), (66, 84), (69, 87), (67, 105), (52, 105)]), True)
    half.part(shin, BRONZE, LINE, SHADE, (2, 0))
    if front:
        half.stroke(at([(60, 86), (60, 103)]), SHADE)
        half.stroke(at([(57, 88), (57, 95)]), GLINT)
    else:
        half.stroke(curve(at([(55, 90), (60, 96), (65, 90)])), SHADE)
    patch(half, shin, at([(50, 98), (58, 101), (68, 97), (69, 106), (50, 106)]))
    foot = half.shape(at([(50, 103), (68, 103), (70, 111), (46, 111)]), True)
    half.part(foot, BRONZE, LINE, SHADE, (0, 2))
    if front:
        for x in (52, 58, 64):
            half.stroke(at([(x, 107), (x, 110)]), LINE)


def arm_front(half, side, drop, front, out=0.0, bend=0.0):
    """The left arm hanging from its shoulder, drop pixels lower, held out from the side by so many degrees and bent up
    at the elbow by so many more."""
    def at(points):
        if out or bend:
            if min(y for x, y in points) >= 60:
                points = place([(x - 41, y - 63) for x, y in points], 41, 63, bend)
            points = place([(x - 43, y - 43) for x, y in points], 43, 43, out)
            return [(x, y + drop) for x, y in points]
        return [(x, y + drop * min(1, max(0, (y - 44) / 20))) for x, y in points]

    upper = half.shape(at([(37, 44), (50, 44), (47, 64), (36, 64)]), True)
    half.part(upper, BRONZE, LINE, SHADE, (2, 0))
    patch(half, upper, at([(36, 50), (42, 49), (43, 59), (38, 64)]))
    fore = half.shape(at([(33, 62), (48, 62), (46, 82), (34, 82)]), True)
    half.part(fore, SHADE, LINE)
    for y in (66, 77):
        half.stroke(at([(35, y), (46, y)]), LINE)
    half.stroke(at([(37, 69), (37, 74)]), GLINT)
    fist = half.shape(at([(33, 80), (46, 80), (48, 86), (46, 94), (36, 95), (32, 90)]), True)
    half.part(fist, BRONZE, LINE, SHADE, (0, 2))
    if front:
        for y in (85, 89):
            half.stroke(at([(41, y), (46, y)]), LINE)
    shoulder = half.shape([(34, 48), (35, 39), (42, 33), (52, 34), (55, 42), (52, 50), (42, 52)])
    half.part(shoulder, BRONZE, LINE, SHADE, (0, 3))
    patch(half, shoulder, [(34, 44), (40, 34), (48, 33), (44, 38), (39, 46)])
    rivets(half, ((38, 48), (43, 49), (48, 48)))


def skirt(s, xs, sway):
    """Hanging strips of bronze from the belt down."""
    for i, (a, b) in enumerate(zip(xs, xs[1:])):
        lean = sway * (1 if i % 2 else -1)
        strip = s.shape([(a, 66), (b, 66), (b + lean, 84), ((a + b) / 2 + lean, 87), (a + lean, 84)], True)
        s.part(strip, SHADE if i % 2 else BRONZE, LINE)
        if i % 3 == 1:
            patch(s, strip, [(a, 78), (b, 76), (b + 1, 88), (a, 88)], PATINA_SHADE)
        rivets(s, (((a + b) / 2, 70),), LINE)


def helm_front(s, y, front, lit=True):
    crest = s.shape([(68, y - 12), (72, y - 15), (76, y - 12), (76, y - 2), (68, y - 2)])
    s.part(crest, PATINA, LINE)
    for low in (-11, -8, -5):
        s.stroke([(70, y + low), (73, y + low)], PATINA_SHADE)
    helm = s.shape([(61, y + 4), (62, y - 5), (67, y - 10), (77, y - 10), (82, y - 5), (83, y + 4), (81, y + 15), (75, y + 18), (69, y + 18), (63, y + 15)])
    s.part(helm, BRONZE, LINE, SHADE, (2, 1))
    if not front:
        s.stroke([(71.5, y - 9), (71.5, y + 10)], SHADE)
        s.part(s.shape([(61, y + 10), (83, y + 10), (86, y + 18), (58, y + 18)], True), BRONZE, LINE, SHADE, (0, 2))
        s.fill(s.shape([(69, y - 10), (75, y - 10), (75, y + 7), (72, y + 11), (69, y + 7)]) & helm, PATINA)
        return

    def face(half, side):
        # The slot of a warrior's helmet: eyes, and an opening down the middle.
        half.fill(half.shape([(64, y + 1), (70, y + 3), (72, y + 3), (72, y + 7), (69, y + 7), (65, y + 5)], True), DARK)
        half.fill(half.shape([(70, y + 6), (72, y + 6), (72, y + 17), (70, y + 16)], True), DARK)
        if lit:
            for x, row in ((66, 3), (67, 3), (67, 4), (68, 4), (66, 4)):
                half.dot(x, y + row, EYE)
        half.stroke([(64, y), (70, y + 2)], LINE)

    s.both_sides(face)
    s.part(s.shape([(70, y - 6), (74, y - 6), (73.6, y + 9), (70.4, y + 9)], True), BRONZE, LINE)
    patch(s, helm, [(76, y - 10), (83, y - 6), (83, y + 1), (79, y - 2)])


def torso(s, front):
    body = s.shape([(50, 38), (60, 33), (84, 33), (94, 38), (94, 50), (88, 66), (56, 66), (50, 50)], True)
    s.part(body, BRONZE, LINE, SHADE, (2, 2))
    if front:
        s.stroke([(71.5, 37), (71.5, 64)], SHADE)
        s.stroke(curve([(54, 46), (62, 51), (71, 48), (72, 48), (81, 51), (89, 46)]), SHADE)
        for low in (55, 60):
            s.stroke([(62, low), (69, low)], SHADE)
            s.stroke([(74, low), (81, low)], SHADE)
        s.stroke([(58, 39), (58, 43)], GLINT)
        s.stroke([(59, 38), (59, 41)], GLINT)
    else:
        s.stroke([(71.5, 38), (71.5, 64)], SHADE)
        s.stroke(curve([(55, 40), (62, 50), (70, 54)]), SHADE)
        s.stroke(curve([(88, 40), (81, 50), (73, 54)]), SHADE)
    patch(s, body, [(84, 33), (95, 38), (95, 48), (90, 56), (88, 44)])
    patch(s, body, [(56, 58), (62, 62), (66, 67), (56, 67)])


def heave(t, doing):
    """How many pixels the upper body is up."""
    if doing == "walk":
        return round(1.5 * abs(wave(t)))
    if doing == "attack":
        back, hit = blow(t)
        return round(back - 4 * hit)
    return round(0.5 + 0.5 * wave(t))


def arms_front(t, doing, side):
    """How far an arm hangs lower, is held out and is bent: the arguments of arm_front()."""
    if doing == "attack":
        # Both fists go up, and come down in front of it.
        back, hit = blow(t)
        return 8 * hit, 80 * back ** 1.7 - 14 * hit, 90 * back ** 0.3
    if doing == "idle":
        # It lifts one fist before its eyes and clenches it.
        up = min(1.0, 1.6 * swell(t)) if side == 0 else 0
        return 0, 24 * up, 118 * up + (6 * wave(4 * t) if up == 1 else 0)
    return wave(t, 0.25 + side / 2) if doing == "stand" else 0, 0, 0


def colossus_front(t, doing, front, lit=True):
    s = Sketch()
    walking = doing == "walk"
    bob = heave(t, doing)
    lifts = [step(t, shift, 6, 6)[1] if walking else 0 for shift in (0.0, 0.5)]
    legs, top = Sketch(), Sketch()
    legs.both_sides(lambda half, side: leg_front(half, side, lifts[side], front))
    skirt(top, (52, 60, 68, 76, 84, 92), 1.2 * wave(t) if walking else 0.5 * wave(t))
    torso(top, front)
    top.part(top.shape([(54, 63), (90, 63), (91, 69), (53, 69)], True), PATINA_SHADE, LINE)
    if front:
        top.part(top.shape([(68, 62), (76, 62), (78, 66), (76, 71), (68, 71), (66, 66)], True), BRONZE, LINE)
    top.both_sides(lambda half, side: arm_front(half, side, -lifts[1 - side] * 0.7, front) if walking else
                   arm_front(half, side, arms_front(t, doing, side)[0], front, *arms_front(t, doing, side)[1:]))
    helm = Sketch()
    helm_front(helm, 19 + (round(2 * blow(t)[1]) if doing == "attack" else 0), front, lit)
    top.slide(helm, round(3 * glance(t)) if doing == "idle" else 0)
    s.over(legs)
    lay(s, top, bob)
    return s


def lay(s, top, bob):
    """The upper body over the legs, bob pixels up."""
    raised = Sketch()
    if bob >= 0:
        raised.pixels[:raised.height - bob] = top.pixels[bob:]
    else:
        raised.pixels[-bob:] = top.pixels[:bob]
    s.over(raised)


def leg_side(s, turn, lift, far):
    """A leg swung about the hip."""
    tone, shade = (FAR, None) if far else (BRONZE, SHADE)

    def at(points):
        return [(x, y - lift) for x, y in place([(px - 71, py - 72) for px, py in points], 71, 72, turn)]

    s.part(s.shape(at([(62, 74), (80, 74), (79, 90), (64, 90)]), True), shade or tone, LINE)
    shin = s.shape(at([(62, 86), (78, 85), (80, 90), (77, 104), (64, 104)]), True)
    s.part(shin, tone, LINE, shade, (-2, 0))
    if not far:
        s.stroke(at([(75, 88), (74, 95)]), GLINT)
        patch(s, shin, at([(60, 97), (68, 100), (80, 97), (80, 106), (60, 106)]))
    ankle = at([(70, 104)])[0]
    foot = s.shape([(ankle[0] - 8, GROUND - 8 - lift), (ankle[0] + 7, GROUND - 8 - lift), (ankle[0] + 18, GROUND - 3 - lift),
                    (ankle[0] + 18, GROUND - lift), (ankle[0] - 9, GROUND - lift)], True)
    s.part(foot, tone, LINE, shade, (0, 2))


def arm_side(s, turn, far, bend=-12.0):
    """An arm swung about its shoulder, with the forearm bent up in front by -bend degrees."""
    tone, shade = (FAR, None) if far else (BRONZE, SHADE)

    def at(points, more=0.0):
        points = place([(px, py - 20) for px, py in points], 0, 20, more)
        return place(points, 71, 42, turn)

    upper = s.shape(at([(-7, 0), (7, 0), (6, 22), (-6, 22)]), True)
    s.part(upper, tone, LINE, shade, (-2, 0))
    fore = s.shape(at([(-7, 19), (7, 19), (6, 39), (-5, 39)], bend), True)
    s.part(fore, shade or tone, LINE)
    fist = s.shape(at([(-6, 37), (6, 37), (8, 43), (6, 51), (-4, 52), (-7, 46)], bend), True)
    s.part(fist, tone, LINE, shade, (0, 2))
    if far:
        return
    patch(s, upper, at([(-7, 6), (0, 7), (1, 17), (-6, 22)]))
    for low in (23, 34):
        s.stroke(at([(-5, low), (6, low)], bend), LINE)
    for low in (42, 46):
        s.stroke(at([(1, low), (7, low)], bend), LINE)
    s.stroke(at([(3, 25), (3, 31)], bend), GLINT)


def helm_side(s, x, y, degrees=0, eye=EYE):
    """The helmet in profile, facing right, its crest running from the brow to the nape."""
    def at(points):
        return place(points, x, y, degrees)

    crest = s.shape(at([(9, -11), (10, -16), (0, -19), (-11, -15), (-17, -5), (-18, 8), (-15, 14), (-11, 12), (-12, 0), (-8, -8), (0, -11)]))
    s.part(crest, PATINA, LINE)
    for a, b in (((5, -12), (6, -16)), ((-2, -12), (-3, -17)), ((-8, -9), (-11, -13)), ((-12, -2), (-16, -4)), ((-13, 6), (-17, 6))):
        s.stroke(at([a, b]), PATINA_SHADE)
    helm = s.shape(at([(-11, 2), (-8, -8), (0, -12), (8, -9), (11, -1), (13, 6), (11, 7), (10, 16), (3, 17), (1, 9), (-5, 12), (-11, 13)]))
    s.part(helm, BRONZE, LINE, SHADE, (0, 2))
    s.fill(s.shape(at([(3, 2), (11, 1), (11, 5), (6, 6)]), True), DARK)
    if eye:
        for px, py in ((7, 3), (8, 3), (8, 4)):
            s.dot(*at([(px + 0.5, py + 0.5)])[0], eye)
    s.stroke(at([(2, 0), (10, -1)]), LINE)
    s.stroke(at([(8, 7), (8, 14)]), LINE)
    patch(s, helm, at([(-11, 0), (-6, -2), (-5, 6), (-11, 13)]))


def colossus_east(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob = heave(t, doing)
    reach = 13 if walking else 0
    near, far = -reach * wave(t, 0.25), -reach * wave(t, 0.75)
    lift_near, lift_far = (5 * max(0.0, wave(t, shift)) if walking else 0 for shift in (0.0, 0.5))
    top, behind = Sketch(), Sketch()
    # The far arm, the near one and the head.
    arms, nod = [(0, -12), (0, -12)], 0
    if walking:
        arms = [(-far, -12), (-near, -12)]
    elif doing == "attack":
        back, hit = blow(t)
        arms = [(-88 * back - 52 * hit, -12 - 44 * back)] * 2
        nod = 12 * hit - 4 * back
    elif doing == "idle":
        up = min(1.0, 1.6 * swell(t))
        arms = [(0, -12), (-22 * up, -12 - 100 * up + (6 * wave(4 * t) if up == 1 else 0))]
        nod = 6 * glance(t)
    arm_side(behind, arms[0][0], True, arms[0][1])
    lay(s, behind, bob)
    leg_side(s, far, lift_far, True)
    leg_side(s, near, lift_near, False)
    skirt(top, (58, 65, 72, 79, 86), 1.2 * wave(t) if walking else 0.5 * wave(t))
    body = top.shape([(60, 38), (66, 33), (80, 33), (87, 41), (88, 50), (84, 66), (60, 66), (57, 52)], True)
    top.part(body, BRONZE, LINE, SHADE, (0, 2))
    top.stroke(curve([(78, 52), (84, 53), (88, 50)]), SHADE)
    top.stroke([(82, 38), (84, 42)], GLINT)
    patch(top, body, [(57, 46), (62, 48), (64, 60), (58, 66)])
    top.part(top.shape([(57, 63), (87, 63), (88, 69), (57, 69)], True), PATINA_SHADE, LINE)
    arm_side(top, arms[1][0], False, arms[1][1])
    shoulder = top.shape([(59, 46), (61, 37), (70, 33), (80, 37), (83, 46), (76, 53), (65, 53)])
    top.part(shoulder, BRONZE, LINE, SHADE, (0, 3))
    patch(top, shoulder, [(60, 44), (64, 36), (72, 34), (68, 40), (63, 49)])
    rivets(top, ((64, 49), (71, 50), (78, 48)))
    helm_side(top, 73, 21, nod)
    lay(s, top, bob)
    return s


def colossus(facing, t, doing):
    if facing == "east":
        return colossus_east(t, doing)
    return colossus_front(t, doing, facing == "south")


def colossus_asleep(t):
    """Standing as still as any statue, with no light in its eyes."""
    return colossus_front(0.75, "asleep", True, lit=False)


def colossus_dead():
    """Toppled on its side and broken: the light has gone out of its eyes."""
    s = Sketch()
    ground = 114
    s.part(s.shape([(96, ground - 26), (126, ground - 24), (127, ground - 12), (98, ground - 12)], True), FAR, LINE)
    s.part(s.shape([(124, ground - 28), (134, ground - 32), (137, ground - 10), (125, ground - 10)], True), FAR, LINE)
    body = s.shape([(44, ground - 32), (76, ground - 34), (82, ground - 28), (82, ground - 2), (48, ground), (38, ground - 10), (38, ground - 24)], True)
    s.part(body, BRONZE, LINE, SHADE, (0, 4))
    s.stroke([(46, ground - 17), (80, ground - 17)], SHADE)
    for x in (60, 68):
        s.stroke([(x, ground - 27), (x, ground - 20)], SHADE)
    patch(s, body, [(38, ground - 30), (50, ground - 33), (58, ground - 34), (50, ground - 26), (40, ground - 16)])
    for i, x in enumerate((82, 82, 82, 82)):
        y = ground - 29 + i * 7
        s.part(s.shape([(x, y), (x + 18, y), (x + 21, y + 3.5), (x + 18, y + 7), (x, y + 7)], True), SHADE if i % 2 else BRONZE, LINE)
    s.part(s.shape([(78, ground - 31), (84, ground - 31), (84, ground), (78, ground)], True), PATINA_SHADE, LINE)
    leg = s.shape([(102, ground - 15), (126, ground - 14), (127, ground - 1), (102, ground - 1)], True)
    s.part(leg, BRONZE, LINE, SHADE, (0, 3))
    patch(s, leg, [(116, ground - 16), (128, ground - 16), (128, ground), (118, ground)])
    s.part(s.shape([(125, ground - 18), (134, ground - 22), (138, ground), (125, ground)], True), BRONZE, LINE, SHADE, (0, 3))
    arm = s.shape([(50, ground - 24), (60, ground - 25), (66, ground - 10), (57, ground - 6)], True)
    s.part(arm, BRONZE, LINE, SHADE, (2, 0))
    s.part(s.shape([(57, ground - 9), (67, ground - 13), (88, ground - 6), (86, ground + 2), (62, ground + 2)], True), SHADE, LINE)
    s.part(s.shape([(86, ground - 7), (96, ground - 6), (98, ground), (92, ground + 3), (85, ground + 2)], True), BRONZE, LINE, SHADE, (0, 2))
    s.part(s.shape([(43, ground - 27), (52, ground - 33), (62, ground - 29), (62, ground - 20), (52, ground - 16), (44, ground - 19)]), BRONZE, LINE, SHADE, (0, 3))
    helm_side(s, 24, ground - 13, -78, None)
    # The cracks it broke along, and what fell from them.
    s.stroke([(70, ground - 33), (72, ground - 27), (69, ground - 22), (73, ground - 16), (71, ground - 11)], LINE)
    s.stroke([(110, ground - 14), (112, ground - 9), (109, ground - 5), (111, ground - 2)], LINE)
    for x, y, tone in ((42, ground + 1, BRONZE), (104, ground + 3, PATINA), (72, ground + 5, SHADE), (112, ground + 4, BRONZE)):
        s.part(s.shape([(x - 3, y), (x, y - 3), (x + 3, y - 1), (x + 2, y + 2), (x - 2, y + 2)], True), tone, LINE)
    return s
