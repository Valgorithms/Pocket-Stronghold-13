"""A forgotten beast: a huge one-eyed blob with a spiral shell and long feelers."""

import math

from flat_draw import Sketch, curve, moved

from . import BONE, GROUND, blow, swell, wave

SHELL, SHELL_SHADE, SHELL_LINE = (212, 172, 104), (172, 130, 76), (72, 46, 32)
FLESH, SHADE, FAR, LINE = (100, 168, 156), (72, 130, 124), (50, 96, 98), (24, 50, 58)
WHITE, WHITE_SHADE, IRIS, PUPIL = (240, 234, 220), (204, 194, 184), (200, 66, 56), (40, 24, 30)


def feeler(s, points, wide, sway, far=False):
    dx, dy = sway
    points = moved(points, (dx, dy), (dx * 0.6, dy * 0.5))
    mask = s.tube(points, [wide, wide * 0.8, wide * 0.55, wide * 0.3])
    s.part(mask, FAR if far else FLESH, LINE, None if far else SHADE, (0, 2))
    if not far:
        for i, (x, y) in enumerate(curve(points, steps=4)[3:-2:3]):
            s.dot(x, y, SHADE, s.inside(mask))
            s.dot(x + 1, y, SHADE, s.inside(mask))


def swaying(t, i, doing, inwards=1):
    """Where the tip of a feeler is from where it rests. inwards is -1 where the middle lies to its left."""
    if doing == "attack":
        # They curl back and lash out.
        back, hit = blow(t, 0.04 * (i % 3))
        return (11 * back - 2 * hit) * inwards, -13 * back + 6 * hit
    size = 4 if doing == "walk" else 3.5 + (3 * swell(t) if doing == "idle" else 0)
    return size * wave(t, i * 0.23) + 0.8 * (size - 2.5) * inwards, size * 0.6 * wave(t, i * 0.23 + 0.25)


def heave(t, doing):
    """How far the shell is up."""
    if doing == "attack":
        back, hit = blow(t)
        return 3 * back - 2 * hit
    return (1.5 if doing == "walk" else 1.2) * wave(t)


def blink(t, doing):
    """Whether its eye is shut."""
    return doing == "idle" and (0.3 < t < 0.42 or 0.55 < t < 0.65)


def spikes(s, places):
    """Bone spikes on the shell: where, and which way they point."""
    for x, y, degrees in places:
        a = math.radians(degrees)
        tip = (x + 9 * math.cos(a), y - 9 * math.sin(a))
        side = (3.5 * math.sin(a), 3.5 * math.cos(a))
        s.part(s.shape([(x - side[0], y - side[1]), tip, (x + side[0], y + side[1])], True), BONE, SHELL_LINE)


def eye(s, x, y, size, look=0.0, shut=False):
    ball = s.shape([(x + size * math.cos(a), y + size * 0.95 * math.sin(a)) for a in (i * math.tau / 12 for i in range(12))])
    if shut:
        s.part(ball, FLESH, LINE, SHADE, (0, 3))
        s.stroke(curve([(x - size + 1, y), (x, y + size * 0.4), (x + size - 1, y)]), LINE)
        return
    s.part(ball, WHITE, LINE, WHITE_SHADE, (0, 3))
    s.fill(s.shape([(x + look + size * 0.5 * math.cos(a), y + 1 + size * 0.52 * math.sin(a)) for a in (i * math.tau / 10 for i in range(10))]), IRIS)
    s.fill(s.shape([(x + look - 1.6, y + 1), (x + look, y + 1 - size * 0.42), (x + look + 1.6, y + 1), (x + look, y + 1 + size * 0.42)]), PUPIL)
    # The heavy lid.
    lid = s.shape([(x - size - 2, y - size * 0.25), (x - size * 0.8, y - size - 1), (x, y - size - 3), (x + size * 0.8, y - size - 1),
                   (x + size + 2, y - size * 0.25), (x, y - size * 0.45)])
    s.part(lid, FLESH, LINE)


def shell_front(s, low):
    """The shell from the front or the back: a dome of three whorls, one on another."""
    whorls = ((50, 82, 28), (43, 59, 28), (30, 38, 25))
    spikes(s, ((24, 76 - low, 165), (120, 76 - low, 15), (32, 54 - low, 150), (112, 54 - low, 30), (46, 32 - low, 125), (98, 32 - low, 55), (72, 24 - low, 90)))
    for wide, y, high in reversed(whorls):
        y -= low
        whorl = s.shape([(72 - wide, y + high * 0.35), (72 - wide * 0.86, y - high * 0.3), (72, y - high * 0.62), (72 + wide * 0.86, y - high * 0.3),
                         (72 + wide, y + high * 0.35), (72 + wide * 0.8, y + high * 0.75), (72, y + high * 0.95), (72 - wide * 0.8, y + high * 0.75)])
        s.part(whorl, SHELL, SHELL_LINE, SHELL_SHADE, (0, 4))
        for part in (-0.6, -0.2, 0.25, 0.65):
            x = 72 + wide * part
            s.stroke(curve([(x, y - high * 0.3), (x + part * 3, y + high * 0.1), (x + part * 2, y + high * 0.45)]), SHELL_SHADE)


def blob_south(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob = heave(t, doing)
    s.both_sides(lambda half, side: feeler(half, [(44, 96), (24, 92), (10, 84), (8, 70)], 13, swaying(t, side + 5, doing), True))
    s.part(s.shape([(20, 104), (24, 90), (48, 82), (96, 82), (120, 90), (124, 104), (112, 111), (32, 111)]), SHADE, LINE)
    shell_front(s, bob)
    spread = 2 * wave(t, 0.5) if walking else wave(t, 0.5)
    skirt = [(26 - spread, 109), (30, 98), (46, 91), (60, 86), (72, 84), (84, 86), (98, 91), (114, 98), (118 + spread, 109), (72, 112)]
    s.part(s.shape(skirt), FLESH, LINE, SHADE, (0, 3))

    def front(half, side):
        feeler(half, [(46, 102), (30, 106), (18, 100), (16, 88)], 13, swaying(t, side, doing))
        feeler(half, [(58, 104), (46, 113), (32, 114), (24, 108)], 12, swaying(t, side + 2, doing))
        feeler(half, [(64, 86), (56, 72), (52, 62), (44, 58)], 7, swaying(t, side + 3, doing))

    s.both_sides(front)
    eye(s, 72, 92 - bob * 0.5, 13, 3 * wave(t, 0.1), blink(t, doing))
    s.stroke(curve([(64, 109), (72, 111), (80, 109)]), LINE)
    return s


def blob_north(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob = heave(t, doing)

    def back(half, side):
        feeler(half, [(60, 60), (46, 40), (38, 30), (28, 28)], 7, swaying(t, side + 3, doing), True)
        feeler(half, [(40, 94), (20, 92), (9, 84), (8, 72)], 13, swaying(t, side, doing), True)

    s.both_sides(back)
    spread = 2 * wave(t, 0.5) if walking else wave(t, 0.5)
    skirt = s.shape([(17 - spread, 108), (22, 95), (44, 88), (100, 88), (122, 95), (127 + spread, 108), (100, 112), (44, 112)])
    s.part(skirt, FLESH, LINE, SHADE, (0, 3))
    for x, y in ((28, 102), (36, 106), (108, 102), (100, 107), (84, 108), (58, 108)):
        s.dot(x, y, SHADE)
        s.dot(x + 1, y, SHADE)
    shell_front(s, bob)
    s.both_sides(lambda half, side: feeler(half, [(36, 104), (24, 110), (14, 108), (8, 98)], 10, swaying(t, side + 2, doing)))
    return s


def shell_side(s, x, y, turn=0.0):
    """The shell from the side: one long spiral."""
    def at(points):
        c, d = math.cos(turn), math.sin(turn)
        return [(x + px * c - py * d, y + px * d + py * c) for px, py in points]

    for px, py, degrees in ((-37, -10, 170), (-29, -27, 140), (-13, -38, 110), (7, -39, 82), (25, -30, 52), (36, -14, 25)):
        (bx, by), = at([(px, py)])
        spikes(s, ((bx, by, degrees - math.degrees(turn)),))
    rim = s.shape(at([(-41, 8), (-40, -10), (-29, -29), (-8, -40), (14, -39), (32, -26), (40, -6), (40, 16), (30, 30), (0, 34), (-28, 28)]))
    s.part(rim, SHELL, SHELL_LINE, SHELL_SHADE, (0, 5))
    # The groove winds in from the opening of the shell to its middle, and ribs cross each turn.
    winding = []
    for i in range(121):
        a = math.radians(35 + i * 7.2)
        r = 37.0 * math.exp(-i * 0.0165)
        winding.append((-1 + r * 1.02 * math.cos(a), -3 + r * 0.92 * math.sin(a)))
    s.stroke(at(winding), SHELL_LINE, s.inside(rim))
    s.stroke([(px, py + 1) for px, py in at(winding)], SHELL_SHADE, s.inside(rim))
    for i in range(4, 84, 7):
        px, py = winding[i]
        next_in = winding[min(120, i + 50)]
        s.stroke(at(curve([(px * 0.94, py * 0.94), ((px + next_in[0]) / 2 + 1.5, (py + next_in[1]) / 2 - 1), (next_in[0] * 1.12, next_in[1] * 1.12)])), SHELL_SHADE, s.inside(rim))
    s.stroke(at(winding), SHELL_LINE, s.inside(rim))


def blob_east(t, doing):
    s = Sketch()
    walking = doing == "walk"
    bob = heave(t, doing)
    creep = 3 * wave(t, 0.5) if walking else wave(t, 0.5)
    feeler(s, [(104, 74), (112, 58), (118, 46), (130, 42)], 7, swaying(t, 3, doing, -1), True)
    feeler(s, [(104, 98), (124, 100), (133, 92), (135, 78)], 12, swaying(t, 5, doing, -1), True)
    body = s.shape([(4 - creep, 109), (14, 98), (30, 92), (70, 92), (92, 82), (100, 70), (114, 68), (124, 76), (126, 92), (120 + creep, 110), (70, 112), (20, 112)])
    s.part(body, FLESH, LINE, SHADE, (0, 4))
    shell_side(s, 58, 60 - bob)
    s.part(s.shape([(20, 98), (34, 92), (56, 95), (80, 92), (94, 82), (98, 92), (88, 101), (58, 104), (32, 104)]), FLESH, LINE, SHADE, (0, 2),
           join=s.shape([(10, 97), (100, 88), (110, 112), (10, 112)]))
    for x, y in ((24, 105), (40, 108), (62, 108), (84, 106), (104, 100), (98, 106)):
        s.dot(x, y, SHADE)
        s.dot(x + 1, y, SHADE)
    eye(s, 113, 82 - bob * 0.5, 11, 3 + 2 * wave(t, 0.1), blink(t, doing))
    s.stroke(curve([(110, 101), (117, 103), (123, 100)]), LINE)
    feeler(s, [(102, 78), (100, 62), (104, 50), (114, 46)], 7, swaying(t, 4, doing, -1))
    feeler(s, [(100, 104), (116, 112), (130, 111), (137, 102)], 12, swaying(t, 0, doing, -1))
    feeler(s, [(84, 104), (74, 112), (60, 114), (50, 110)], 11, swaying(t, 1, doing, -1))
    return s


def blob(facing, t, doing):
    return {"south": blob_south, "north": blob_north, "east": blob_east}[facing](t, doing)


def blob_dead():
    """Its shell rolled over, its flesh spilled out and its eye shut."""
    s = Sketch()
    shell_side(s, 58, 70, -0.6)
    s.part(s.shape([(30, 108), (40, 98), (60, 96), (84, 90), (104, 88), (122, 94), (130, 106), (118, 114), (70, 116), (38, 115)]), FLESH, LINE, SHADE, (0, 4))
    feeler(s, [(48, 106), (32, 110), (20, 108), (10, 112)], 12, (0, 0))
    feeler(s, [(66, 110), (56, 117), (42, 118), (32, 116)], 11, (0, 0))
    feeler(s, [(118, 104), (130, 108), (136, 114), (128, 119)], 11, (0, 0))
    feeler(s, [(92, 110), (86, 117), (76, 119), (68, 118)], 10, (0, 0))
    eye(s, 104, 101, 11, shut=True)
    return s
