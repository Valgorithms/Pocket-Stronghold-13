"""A forgotten beast: a huge spider with a red stripe down its back."""

from flat_draw import Sketch, curve

from . import EYE, EYE_LOW, GROUND, blow, swell, wave

BASE, SHADE, FAR, LINE = (116, 88, 146), (84, 62, 112), (60, 46, 84), (34, 26, 50)
RED, RED_SHADE = (206, 70, 62), (150, 46, 54)
FANG = (226, 210, 190)


def leg(s, points, look, foot, lift=0.0):
    """A leg of three joints: hip, knee, ankle, to a point on the ground."""
    tone, shade, joint = look
    hip, knee, ankle = points
    foot = (foot[0], foot[1] - lift)
    knee = (knee[0] + (foot[0] - points[2][0]) * 0.15, knee[1] - lift * 0.4)
    upper = s.tube([hip, knee], [7, 6])
    lower = s.tube([knee, ((knee[0] + foot[0]) / 2 + (foot[0] - knee[0]) * 0.18, (knee[1] + foot[1]) / 2 - 3), foot], [6, 5, 3])
    s.part(lower, tone, LINE, shade, (1, 0))
    s.part(upper, tone, LINE, shade, (0, 2))
    s.part(s.shape([(knee[0] - 4, knee[1] - 1), (knee[0], knee[1] - 4), (knee[0] + 4, knee[1] - 1), (knee[0] + 2, knee[1] + 3), (knee[0] - 2, knee[1] + 3)]), joint, LINE)


NEAR = (BASE, SHADE, RED)
AWAY = (FAR, None, RED_SHADE)


def heave(t, doing):
    """How far the body is up."""
    if doing == "attack":
        back, hit = blow(t)
        return 7 * back - 5 * hit
    return 1.5 * abs(wave(t, 0.1)) if doing == "walk" else 1.6 * wave(t)


def gape(t, doing):
    """How far its fangs are apart."""
    if doing == "attack":
        back, hit = blow(t)
        return 1 + 6 * back - hit
    return 1 + (2.5 * swell(t) * wave(4 * t) if doing == "idle" else 1.3 * wave(t, 0.2))


def stepping(t, i, doing, first=False, stride=5.0, lift=6.0):
    """Every other leg moves together. The first ones are raised before it strikes with them, and feel their way about
    when it has nothing to do."""
    if doing == "attack":
        back, hit = blow(t)
        return (-4 * back + 5 * hit, 26 * back) if first else (0.0, 0.0)
    if doing == "idle":
        return (4 * swell(t) * wave(2 * t, i / 2), 12 * swell(t) * max(0.0, wave(2 * t, 0.5 * (i % 2)))) if first else (0.0, 0.0)
    if doing != "walk":
        return 0.0, 0.0
    shift = 0.5 * (i % 2)
    return stride * wave(t, shift + 0.25), lift * max(0.0, wave(t, shift))


def fangs(s, x, y, open_by):
    def fang(half, side):
        half.part(half.tube([(67, y), (63 - open_by, y + 8), (67 - open_by / 2, y + 16)], [7, 6, 2]), RED, LINE, RED_SHADE, (1, 1))
        half.dot(67 - open_by / 2, y + 16, FANG)
        half.dot(67 - open_by / 2, y + 15, FANG)

    s.both_sides(fang)


def spider_south(t, doing):
    s = Sketch()
    bob = heave(t, doing)
    abdomen = [(36, 48), (42, 26), (58, 14), (72, 11), (86, 14), (102, 26), (108, 48), (100, 66), (84, 76), (60, 76), (44, 66)]

    def legs(half, side):
        for i, (knee, foot) in enumerate((((38, 44), (24, 92)), ((29, 52), (12, 100)), ((33, 62), (18, 108)), ((44, 68), (36, 111)))):
            _, lift = stepping(t, i + side, doing, i == 3)
            leg(half, [(62, 72 - bob + i), (knee[0], knee[1] - bob), foot], AWAY if i == 0 else NEAR, (foot[0], foot[1]), lift)

    mask = s.shape([(x, y - bob * 0.5) for x, y in abdomen])
    s.part(mask, BASE, LINE, SHADE, (0, 5))
    stripe(s, mask, [(72, y - bob * 0.5) for y in (13, 24, 36, 48)])
    s.both_sides(legs)
    front = s.shape([(56, 70 - bob), (62, 60 - bob), (72, 57 - bob), (82, 60 - bob), (88, 70 - bob), (86, 82 - bob), (79, 90 - bob), (65, 90 - bob), (58, 82 - bob)])
    fangs(s, 72, round(86 - bob), gape(t, doing))
    s.part(front, BASE, LINE, SHADE, (0, 3))

    def eyes(half, side):
        y = round(74 - bob)
        for x, low, size in ((65, 0, 4), (60, -3, 3), (68, 6, 2), (63, 6, 2)):
            for dx in range(size):
                for dy in range(size):
                    if size < 4 or (dx, dy) not in ((0, 0), (3, 0), (0, 3), (3, 3)):
                        half.dot(x + dx, y + low + dy, EYE if dy < size / 2 else EYE_LOW)
        half.dot(67, y + 1, LINE)
        half.dot(67, y + 2, LINE)
        half.stroke([(64, y - 2), (69, y)], LINE)

    s.both_sides(eyes)
    return s


def stripe(s, mask, points, wide=5):
    """The red marks down its back, broken into plates."""
    for i, (x, y) in enumerate(points):
        half = wide - i % 2
        s.part(s.shape([(x - half, y - 1), (x, y - 4), (x + half, y - 1), (x + half - 2, y + 5), (x, y + 6), (x - half + 2, y + 5)]) & s.inside(mask), RED, RED_SHADE)


def spider_north(t, doing):
    s = Sketch()
    bob = heave(t, doing)
    s.part(s.shape([(58, 42 - bob), (64, 34 - bob), (72, 32 - bob), (80, 34 - bob), (86, 42 - bob), (84, 56 - bob), (60, 56 - bob)]), SHADE, LINE)

    def legs(half, side):
        for i, (knee, foot) in enumerate((((44, 28), (32, 74)), ((32, 34), (14, 88)), ((28, 46), (12, 102)), ((36, 58), (24, 111)))):
            _, lift = stepping(t, i + side, doing, i == 0)
            leg(half, [(62, 46 - bob + i * 2), (knee[0], knee[1] - bob), foot], AWAY if i < 2 else NEAR, foot, lift)

    s.both_sides(legs)
    abdomen = s.shape([(x, y - bob * 0.5) for x, y in
                       [(38, 74), (44, 54), (58, 44), (72, 42), (86, 44), (100, 54), (106, 74), (99, 92), (84, 102), (72, 104), (60, 102), (45, 92)]])
    s.part(abdomen, BASE, LINE, SHADE, (0, 5))
    stripe(s, abdomen, [(72, y - bob * 0.5) for y in (48, 59, 70, 81, 91)], 6)

    def folds(half, side):
        for y in (60, 74, 87):
            half.stroke(curve([(47 + abs(y - 74) * 0.3, y - bob * 0.5), (54, y + 3 - bob * 0.5), (61, y + 4 - bob * 0.5)]), SHADE)

    s.both_sides(folds)
    s.part(s.shape([(68, 99), (76, 99), (74, 107), (70, 107)]), SHADE, LINE)
    return s


def spider_east(t, doing):
    s = Sketch()
    bob = heave(t, doing)

    def up(points, part=1.0):
        return [(x, y - bob * part) for x, y in points]

    for i, (knee, foot) in enumerate((((56, 36), (44, 108)), ((74, 30), (66, 108)), ((96, 30), (96, 108)), ((116, 34), (136, 108)))):
        along, lift = stepping(t, i, doing, i == 3)
        leg(s, [(72 + i * 7, 72 - bob), (knee[0], knee[1] - bob), foot], AWAY, (foot[0] + along * 0.8, foot[1]), lift)
    abdomen = s.shape(up([(5, 62), (8, 44), (22, 30), (40, 26), (58, 34), (70, 50), (72, 66), (62, 78), (42, 86), (22, 84), (9, 76)], 0.5))
    s.part(abdomen, BASE, LINE, SHADE, (0, 6))
    for x, y in up(((12, 45), (23, 35), (37, 31), (51, 35), (62, 45)), 0.5):
        s.part(s.shape([(x - 5, y + 2), (x, y - 4), (x + 5, y + 2), (x, y + 6)]) & s.inside(abdomen), RED, RED_SHADE)
    for points in ([(20, 52), (18, 64), (23, 75)], [(34, 48), (32, 62), (37, 77)], [(49, 51), (49, 63), (53, 74)]):
        s.stroke(up(curve(points), 0.5), SHADE)
    s.part(s.shape(up([(6, 60), (2, 64), (6, 69), (11, 69)], 0.5)), SHADE, LINE)
    open_by = gape(t, doing)
    s.part(s.tube(up([(118, 82), (126 + open_by, 89), (122 + open_by, 99)]), [8, 7, 2]), RED_SHADE, LINE)
    front = s.shape(up([(64, 68), (72, 58), (88, 55), (104, 58), (117, 62), (126, 71), (124, 82), (112, 88), (92, 86), (72, 80)]))
    s.part(front, BASE, LINE, SHADE, (0, 3))
    s.stroke(up(curve([(101, 58), (98, 66), (100, 76)])), SHADE)
    s.part(s.tube(up([(113, 84), (120 + open_by, 91), (115 + open_by, 102)]), [8, 7, 2]), RED, LINE, RED_SHADE, (1, 1))
    y = round(67 - bob)
    for x, low, size in ((114, 0, 5), (110, -3, 3), (121, 4, 2), (116, 8, 2), (111, 6, 2)):
        for dx in range(size):
            for dy in range(size):
                if size < 5 or (dx, dy) not in ((0, 0), (4, 0), (0, 4), (4, 4)):
                    s.dot(x + dx, y + low + dy, EYE if dy < size / 2 else EYE_LOW)
    for low in (1, 2, 3):
        s.dot(117, y + low, LINE)
    s.stroke([(113, y - 2), (119, y)], LINE)
    for i, (knee, foot) in enumerate((((46, 44), (30, 110)), ((64, 38), (54, 110)), ((83, 38), (80, 110)), ((99, 40), (100, 110)))):
        along, lift = stepping(t, i + 1, doing, i == 3)
        leg(s, [(70 + i * 7, 78 - bob), (knee[0], knee[1] - bob), foot], NEAR, (foot[0] + along * 0.8, foot[1]), lift)
    return s


def spider(facing, t, doing):
    return {"south": spider_south, "north": spider_north, "east": spider_east}[facing](t, doing)


def spider_dead():
    """On its back, its legs curled over it."""
    s = Sketch()

    def behind(half, side):
        for hip, knee, foot in (((62, 82), (38, 62), (56, 44)), ((60, 86), (26, 72), (40, 50))):
            half.part(half.tube([knee, ((knee[0] + foot[0]) / 2 - 3, (knee[1] + foot[1]) / 2 - 3), foot], [6, 5, 2]), FAR, LINE)
            half.part(half.tube([hip, knee], [7, 6]), FAR, LINE)

    s.both_sides(behind)
    abdomen = s.shape([(36, 88), (42, 70), (58, 60), (72, 58), (86, 60), (102, 70), (108, 88), (98, 102), (72, 107), (46, 102)])
    s.part(abdomen, SHADE, LINE, FAR, (0, 5))
    s.part(s.shape([(66, 70), (78, 70), (73, 77), (78, 84), (66, 84), (71, 77)], True), RED, RED_SHADE)
    fangs(s, 72, 104, 1)
    s.part(s.shape([(56, 98), (64, 90), (72, 88), (80, 90), (88, 98), (84, 109), (72, 112), (60, 109)]), BASE, LINE, SHADE, (0, 3))

    def front(half, side):
        for x, y in ((62, 100), (67, 104)):
            half.stroke([(x, y), (x + 2, y + 2)], LINE)
            half.stroke([(x + 2, y), (x, y + 2)], LINE)
        for hip, knee, foot in (((60, 94), (28, 86), (44, 66)), ((62, 98), (32, 102), (22, 80))):
            half.part(half.tube([knee, ((knee[0] + foot[0]) / 2 - 3, (knee[1] + foot[1]) / 2), foot], [6, 5, 2]), BASE, LINE, SHADE, (1, 0))
            half.part(half.tube([hip, knee], [7, 6]), BASE, LINE, SHADE, (0, 2))
            half.part(half.shape([(knee[0] - 4, knee[1]), (knee[0], knee[1] - 4), (knee[0] + 4, knee[1]), (knee[0], knee[1] + 4)]), RED, LINE)

    s.both_sides(front)
    return s
