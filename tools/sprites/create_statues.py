"""Makes the pictures of statues, pedestals, display cases and trophies.

- structures/statues.dmi: every figure on its plinth, in template colours, so that it shows the stone or metal it is of.
- items/statues.dmi: the same statues small, as they are carried and lie about, and the trophies.
- structures/displays.dmi: the pedestal and the two display cases, each in a part behind what is shown and one before it.
- mob/inhand/statues_left.dmi, statues_right.dmi: a statue carried in both arms, and a trophy by its neck.

The people are the game's own dwarves and goblins in their own clothes and arms, and the beasts and trophies are cut from
the beasts of the game. Only the robes, the tower, the plinths and the cases are drawn here.

Run from the repository root:
    python3 tools/sprites/create_statues.py [--preview preview.png]
"""

import argparse
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402
from flat_draw import Sketch  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
FACES = os.path.join(HERE, "..", "..", "icons", "mob", "human_face.dmi")
SOUTH, NORTH, EAST, WEST = range(4)

# A statue's sheet, and where its figure's feet stand on it: a plinth is below that line.
WIDE, HIGH = 48, 48
FEET = 39
PLINTH = 9

BODY = "mob/mutant_bodyparts.dmi"
UNDER = "mob/clothing/under.dmi"
SUIT = "mob/clothing/suit.dmi"
SHOES = "mob/clothing/feet.dmi"
GLOVES = "mob/clothing/hands.dmi"
HEAD = "mob/clothing/head.dmi"
LEFT = "mob/inhand/lefthand.dmi"
RIGHT = "mob/inhand/righthand.dmi"

sheets = {}


def frame(sheet, name, facing=SOUTH):
    """One picture of the game's, still one."""
    path = sheet if os.path.isabs(sheet) else os.path.join(ICONS, sheet)
    if path not in sheets:
        sheets[path] = dmi.Dmi.from_file(path)
    state = next(s for s in sheets[path].states if s.name == name and not s.movement)
    return np.array(state.frames[facing if state.dirs > 1 else 0].convert("RGBA")).astype(int)


# ---- shapes in nine steps of light, -1 for nothing -------------------------------------------


def light(p):
    """How light each pixel is, from 0 to 1. A template colour counts by its step."""
    colour, solid = p[:, :, :3], p[:, :, 3] > 60
    template = (np.count_nonzero(colour, axis=2) <= 1) & (colour.max(axis=2) <= 180) & (colour.max(axis=2) % 20 == 0)
    out = (colour * (0.3, 0.55, 0.15)).sum(axis=2) / 255
    out = np.where(template, colour.max(axis=2) / 180, out)
    return out, solid


def steps(p, low, high, soft=1.0):
    """A picture between two steps of light, the lightest of it at high and the darkest at low."""
    value, solid = light(p)
    out = np.full(value.shape, -1)
    if not solid.any():
        return out
    dark, bright = np.percentile(value[solid], (4, 97))
    share = np.clip((value - dark) / max(bright - dark, 0.05), 0, 1) ** soft
    out[solid] = np.rint(low + share * (high - low)).astype(int)[solid]
    return out


def over(below, above, dx=0, dy=0):
    """above laid on below, moved by dx, dy."""
    h, w = below.shape
    ys, xs = (above >= 0).nonzero()
    for y, x in zip(ys, xs):
        if 0 <= y + dy < h and 0 <= x + dx < w:
            below[y + dy, x + dx] = above[y, x]
    return below


def shift(mask, dx, dy):
    out = np.zeros_like(mask)
    h, w = mask.shape
    out[max(0, dy):h + min(0, dy), max(0, dx):w + min(0, dx)] = \
        mask[max(0, -dy):h + min(0, -dy), max(0, -dx):w + min(0, -dx)]
    return out


def carved(shape):
    """The outline of a carving is dark, and the side away from the light a shade darker."""
    out, solid = shape.copy(), shape >= 0
    inner = solid & shift(solid, 1, 0) & shift(solid, -1, 0) & shift(solid, 0, 1) & shift(solid, 0, -1)
    out[solid & ~inner] = np.maximum(out[solid & ~inner] - 2, 1)
    away = solid & inner & ~shift(solid, -2, 0)
    out[away] = np.maximum(out[away] - 1, 1)
    return out


# Clothes are darker than beasts and the ruler's cloak: what a figure in clothes gets for each step, or it is lost before a stone floor.
LIFTED = np.array([1, 2, 3, 4, 6, 7, 8, 8, 8])


def lifted(shape):
    return np.where(shape >= 0, LIFTED[np.clip(shape, 0, 8)], -1)


def blank(h=HIGH, w=WIDE):
    return np.full((h, w), -1)


def polygon(points, step, h=HIGH, w=WIDE):
    image = Image.new("L", (w * 4, h * 4))
    ImageDraw.Draw(image).polygon([(x * 4, y * 4) for x, y in points], fill=255)
    solid = np.array(image.resize((w, h), Image.Resampling.BOX)) >= 128
    return np.where(solid, step, -1)


def box(shape, x1, y1, x2, y2, step):
    shape[y1:y2 + 1, x1:x2 + 1] = step


def small(shape, width, height):
    """A shape no bigger than width by height, each pixel the usual step of what falls on it."""
    ys, xs = (shape >= 0).nonzero()
    shape = shape[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = shape.shape
    scale = min(width / w, height / h, 1)
    if scale == 1:
        return shape
    nh, nw = max(int(h * scale + 0.5), 1), max(int(w * scale + 0.5), 1)
    out = np.full((nh, nw), -1)
    for y in range(nh):
        for x in range(nw):
            part = shape[int(y * h / nh):max(int((y + 1) * h / nh), int(y * h / nh) + 1),
                         int(x * w / nw):max(int((x + 1) * w / nw), int(x * w / nw) + 1)]
            solid = part[part >= 0]
            if solid.size * 2 >= part.size:
                # Dark lines carry the shape: they weigh more than the flats between them.
                out[y, x] = int(np.percentile(solid, 38))
    return out


# ---- people ------------------------------------------------------------------------------------


def person(clothes, race="dwarf", sex="m", facing=SOUTH, skin=(4, 7)):
    """One of the game's people, dressed. clothes: (sheet, state, low, high) each, from the skin out."""
    shape = blank(32, 32)
    for part in ("chest_" + sex, "r_leg", "l_leg", "r_arm", "l_arm", "head_" + sex):
        over(shape, steps(frame(BODY, f"{race}_{part}", facing), *skin))
    for sheet, state, low, high in clothes:
        over(shape, steps(frame(sheet, state, facing), low, high))
    return shape


BEARD = (FACES, "facial_fullbeard", 6, 8)
TUNIC = (UNDER, "tunic_brown", 2, 5)
BOOTS = (SHOES, "boots", 1, 4)
MAIL = [(UNDER, "chainmail", 2, 5), (SHOES, "sabatons", 2, 6), (SUIT, "chestplate_heavy", 2, 7),
        (GLOVES, "plate_gloves", 3, 7)]


def stand(shape, figure, dx=0, dy=0):
    """The figure on the sheet, its feet on the plinth."""
    ys, _ = (figure >= 0).nonzero()
    return over(shape, figure, 8 + dx, FEET - 1 - ys.max() + dy)


def founder(tool, sex="m"):
    clothes = [TUNIC, BOOTS] + ([BEARD] if sex == "m" else [(FACES, "facial_longbeard", 5, 8)]) + [(RIGHT, tool, 3, 8)]
    return stand(blank(), carved(person(clothes, sex=sex)))


def ruler():
    clothes = [(UNDER, "tunic_white", 3, 6), BOOTS, (FACES, "facial_longbeard", 6, 8), (HEAD, "king_crown", 5, 8)]
    shape = blank()
    # A cloak falls from the shoulders to the heels.
    over(shape, carved(over(polygon([(17, 22), (31, 22), (35, 39), (13, 39)], 3),
                            polygon([(18, 23), (20, 23), (18, 38), (15, 38)], 4))))
    stand(shape, carved(person(clothes)))
    return stand(shape, steps(frame(RIGHT, "king_scepter"), 3, 8), dy=-1)


def held(shape, figure, thing, dx=0, dy=0):
    """The figure with thing before it, and its hand before that again: thing goes through the fist."""
    stand(shape, figure, dx, dy)
    over(shape, thing)
    ys, _ = (figure >= 0).nonzero()
    fist = figure.copy()
    keep = np.zeros_like(fist, bool)
    keep[18:23, 7:11] = True
    fist[~keep] = -1
    return over(shape, fist, 8 + dx, FEET - 1 - ys.max() + dy)


def warrior():
    figure = carved(person(MAIL + [BEARD, (HEAD, "helmet_heavy", 2, 7), (LEFT, "small_shield", 3, 7)]))
    return held(blank(), figure, long_axe(16, 1, 37))


def long_axe(x, top, length):
    """A two-handed axe held upright."""
    shape = blank()
    box(shape, x, top, x, top + length, 5)
    box(shape, x + 1, top, x + 1, top + length, 2)
    for side in (-1, 1):
        for n, half in enumerate((2, 3, 3, 4, 5), 1):
            column = x + (1 + n if side > 0 else -n)
            shape[top + 6 - half:top + 6 + half + 1, column] = 7 if n == 5 else 5
            shape[[top + 6 - half, top + 6 + half], column] = 3
    return shape


def battle():
    """A goblin on its knees before a dwarf."""
    shape = blank()
    goblin = person([(UNDER, "loincloth_goblin", 1, 3)], race="goblin", facing=WEST, skin=(2, 6))
    goblin[25:] = -1
    stand(shape, carved(goblin), 10)
    dwarf = carved(person(MAIL + [BEARD, (HEAD, "helmet_light", 2, 7)]))
    return held(shape, dwarf, long_axe(9, 1, 37), -7)


def raised_arms(shape, shoulders, hands, sleeve, hand):
    """Both arms lifted: shoulders and hands are (how far from the middle, how low) on the right side."""
    for side in (-1, 1):
        (sx, sy), (hx, hy) = shoulders, hands
        over(shape, polygon([(24 + side * (sx - 2), sy - 1), (24 + side * (sx + 2), sy + 3),
                             (24 + side * (hx + 2), hy + 2), (24 + side * (hx - 2), hy + 1)], sleeve))
        box(shape, min(24 + side * (hx - 1), 24 + side * (hx + 1)), hy - 1, max(24 + side * (hx - 1), 24 + side * (hx + 1)),
            hy + 1, hand)
    return shape


def god(kind):
    """Somebody in a long robe, larger than a dwarf: one lifts both hands, the other leans on a great hammer."""
    shape = blank()
    robe = polygon([(18, 15), (30, 15), (33, 39), (15, 39)], 4)
    for x, step in ((17, 5), (19, 6), (20, 3), (23, 5), (24, 6), (25, 3), (28, 5), (30, 3), (31, 2)):
        column = (robe[:, x] >= 0) & (np.arange(HIGH) > 21)
        robe[column, x] = step
    robe[24:26, 17:32] = np.where(robe[24:26, 17:32] >= 0, 2, -1)
    over(shape, robe)
    if kind == "raised":
        for side in (-1, 1):
            over(shape, polygon([(24 + side * 7, 17), (24 + side * 13, 9), (24 + side * 11, 19)], 3))
        raised_arms(shape, (6, 15), (12, 6), 5, 7)
    else:
        over(shape, polygon([(29, 15), (32, 18), (31, 26), (25, 28), (25, 25), (28, 22)], 5))
        box(shape, 23, 25, 25, 28, 7)
        over(shape, polygon([(19, 15), (16, 18), (13, 22), (15, 25), (20, 21)], 5))
    shape = carved(shape)
    if kind != "raised":
        hammer = blank()
        box(hammer, 12, 9, 13, 38, 5)
        hammer[9:39, 13] = 2
        box(hammer, 7, 3, 18, 10, 6)
        box(hammer, 7, 3, 18, 4, 7)
        box(hammer, 7, 9, 18, 10, 3)
        hammer[4:10, [9, 16]] = 4
        over(shape, hammer)
        box(shape, 12, 22, 14, 25, 7)
        shape[25, 12:15] = 4
    # The game's own dwarven head, under a hood.
    head = steps(frame(BODY, "dwarf_head_m"), 5, 8)
    ys, xs = (head >= 0).nonzero()
    top = 6 - ys.min()
    over(shape, carved(polygon([(18, 6), (21, 3), (27, 3), (30, 6), (31, 17), (17, 17)], 3)))
    over(shape, head, 8, top)
    return over(shape, steps(frame(FACES, "facial_longbeard"), 5, 8), 8, top)


def fallen():
    """A bareheaded warrior with both hands on a sword set point down: for those who died."""
    shape = stand(blank(), carved(person(MAIL + [(FACES, "facial_longbeard", 6, 8)])))
    sword = blank()
    box(sword, 23, 22, 25, 38, 6)
    sword[22:39, 25] = 3
    sword[22:39, 23] = 8
    box(sword, 19, 26, 29, 27, 7)
    box(sword, 19, 27, 29, 27, 3)
    sword[20:22, 23:26] = 7
    over(shape, sword)
    for side in (-1, 1):  # the arms, bent to the hilt
        over(shape, carved(polygon([(24 + side * 9, 21), (24 + side * 6, 20), (24, 22), (24, 26), (24 + side * 6, 27)], 5)))
    box(shape, 22, 22, 26, 25, 7)
    shape[23:26:2, 22:27] = 5
    return shape


def treasure():
    """A dwarf lifts a crown over its head."""
    shape = blank()
    figure = blank(32, 32)
    for part in ("chest_m", "r_leg", "l_leg", "head_m"):
        over(figure, steps(frame(BODY, f"dwarf_{part}"), 4, 7))
    tunic = steps(frame(UNDER, "tunic_brown"), 2, 5)
    tunic[:, :10] = tunic[:, 22:] = -1  # its sleeves are up
    over(figure, tunic)
    for sheet, state, low, high in (BOOTS, BEARD):
        over(figure, steps(frame(sheet, state), low, high))
    raised_arms(shape, (6, 23), (9, 11), 4, 7)
    shape = carved(shape)
    stand(shape, carved(figure))
    crown = blank()
    box(crown, 16, 9, 32, 12, 6)
    box(crown, 16, 9, 32, 9, 8)
    box(crown, 16, 12, 32, 12, 3)
    for x, top in ((16, 5), (20, 4), (24, 1), (28, 4), (32, 5)):
        crown[top:9, x] = 7
        crown[top + 2:9, max(x - 1, 16):min(x + 1, 32) + 1] = 6
        crown[top, x] = 8
    crown[10:12, [19, 24, 29]] = 8
    return over(shape, crown)


def tower():
    """The fortress itself: a gate between two towers under a keep."""
    shape = blank()
    box(shape, 18, 10, 30, 38, 5)
    box(shape, 28, 10, 30, 38, 3)
    for x in (18, 22, 26, 29):
        box(shape, x, 7, x + 1, 9, 6)
    for left in (11, 30):
        box(shape, left, 20, left + 7, 38, 5)
        box(shape, left, 20, left + 1, 38, 6)
        box(shape, left + 6, 20, left + 7, 38, 3)
        for x in (left, left + 3, left + 6):
            box(shape, x, 17, x + 1, 19, 6)
        box(shape, left + 3, 25, left + 4, 28, 1)
    box(shape, 21, 14, 22, 17, 1)
    box(shape, 26, 14, 27, 17, 1)
    box(shape, 21, 27, 27, 38, 1)
    shape[27, [21, 27]] = 5
    for x in (22, 24, 26):
        box(shape, x, 28, x, 38, 3)
    for y in (31, 35):
        box(shape, 22, y, 26, y, 3)
    for y in (22, 24):
        box(shape, 19, y, 29, y, 4)
    return carved(shape)


# ---- beasts -------------------------------------------------------------------------------------


def outlined(figure):
    """The figure with a dark line around it."""
    h, w = figure.shape
    out = np.full((h + 2, w + 2), -1)
    out[1:-1, 1:-1] = figure
    solid = out >= 0
    around = shift(solid, 1, 0) | shift(solid, -1, 0) | shift(solid, 0, 1) | shift(solid, 0, -1)
    out[around & ~solid] = 1
    return out


def beast(sheet, state, facing, width=40, height=33, low=2, high=7, thin=False):
    """A beast of the game, made small. One with thin legs keeps its dark line inside its shape."""
    figure = small(steps(frame(sheet, state, facing), low, high), width, height)
    figure = np.pad(figure, 1, constant_values=-1) if thin else outlined(figure)
    if thin:
        solid = figure >= 0
        inner = solid & shift(solid, 1, 0) & shift(solid, -1, 0) & shift(solid, 0, 1) & shift(solid, 0, -1)
        figure[solid & ~inner] = 1
    h, w = figure.shape
    return over(blank(), figure, 24 - w // 2, FEET - h + 1)


class Drawing:
    """A beast drawn for its statue, part by part, each with its own dark line."""

    def __init__(self):
        self.sketch, self.shape = Sketch(WIDE, HIGH), blank()

    def lay(self, mask, tone, shade=None, line=1):
        part = np.where(mask, tone, -1)
        if shade is not None:
            part[mask & ~shift(mask, -1, -2)] = shade
        part[mask & ~self.sketch.inside(mask)] = line
        over(self.shape, part)

    def tube(self, points, widths, tone, shade=None, line=1):
        self.lay(self.sketch.tube(points, widths), tone, shade, line)

    def round(self, points, tone, shade=None, line=1):
        self.lay(self.sketch.shape(points), tone, shade, line)

    def sharp(self, points, tone, shade=None, line=1):
        self.lay(self.sketch.shape(points, sharp=True), tone, shade, line)

    def dots(self, spots, tone):
        for x, y in spots:
            self.shape[y, x] = tone


def dragon():
    """It sits up with one wing spread."""
    d = Drawing()
    d.sharp([(27, 20), (33, 6), (41, 3), (39, 9), (43, 12), (38, 16), (39, 21), (30, 24)], 3)  # the far wing
    d.tube([(15, 34), (8, 37), (4, 32), (7, 26)], [6, 4.5, 3, 1.6], 5, 3)
    d.tube([(24, 24), (26, 31), (25, 38)], [6, 4.5, 4], 3)
    d.tube([(17, 32), (21, 25), (26, 19)], [13, 12, 9], 5, 3)
    d.tube([(26, 20), (31, 14), (28, 8), (31, 5)], [8, 6, 5, 5], 5, 3)
    d.round([(11, 32), (15, 25), (21, 27), (22, 34), (19, 38), (12, 38)], 6, 4)
    d.round([(15, 36), (22, 36), (24, 38), (15, 39)], 6, 4)
    d.tube([(28, 22), (31, 30), (30, 38)], [6, 5, 4], 6, 4)
    d.round([(28, 37), (33, 36), (35, 38), (28, 39)], 6, 4)
    d.sharp([(23, 21), (19, 8), (9, 2), (11, 8), (4, 10), (9, 15), (4, 20), (12, 21), (15, 25)], 4)  # the near wing
    for tip in ((10, 3), (5, 11), (5, 19)):
        for x, y in line_between((21, 19), tip):
            d.shape[y, x] = 7
    d.sharp([(28, 2), (33, 1), (41, 6), (41, 9), (34, 11), (29, 9)], 6, 4)
    d.sharp([(28, 3), (22, 0), (30, 1)], 7, None, 3)
    d.dots([(33, 4), (34, 4)], 1)
    d.dots([(36, 9), (38, 9), (40, 9)], 8)
    return d.shape


def hydra():
    """Five heads on one body."""
    d = Drawing()
    for neck, head in (([(24, 25), (18, 17), (19, 10)], (17, 6)), ([(27, 24), (34, 19), (37, 13)], (36, 9))):
        d.tube(neck, [7, 5, 4], 3)
        snake_head(d, *head, 3)
    d.tube([(13, 33), (6, 37), (3, 31), (5, 25)], [7, 5, 3, 1.6], 5, 3)
    d.tube([(26, 28), (28, 38)], [6, 5], 3)
    d.tube([(14, 32), (20, 27), (28, 27)], [12, 14, 11], 5, 3)
    d.round([(9, 32), (13, 26), (19, 28), (19, 35), (17, 39), (10, 39)], 6, 4)
    d.tube([(30, 28), (32, 38)], [7, 5], 6, 4)
    for neck, head in (([(26, 25), (25, 15), (27, 7)], (26, 3)), ([(29, 26), (36, 23), (37, 19)], (37, 17)),
                       ([(30, 28), (37, 31), (38, 27)], (38, 25))):
        d.tube(neck, [8, 5.5, 4.5], 6, 4)
        snake_head(d, *head, 6)
    return d.shape


def snake_head(d, x, y, tone):
    d.sharp([(x - 2, y), (x + 2, y - 2), (x + 8, y + 1), (x + 8, y + 3), (x + 2, y + 5), (x - 1, y + 4)], tone, max(tone - 2, 1))
    d.dots([(x + 3, y + 1)], 1)
    if tone > 4:
        d.dots([(x + 5, y + 3), (x + 7, y + 3)], 8)


def line_between(a, b):
    count = max(abs(b[0] - a[0]), abs(b[1] - a[1]))
    return [(round(a[0] + (b[0] - a[0]) * i / count), round(a[1] + (b[1] - a[1]) * i / count)) for i in range(count + 1)]


# ---- the plinth ------------------------------------------------------------------------------------


def on_plinth(figure, half=13):
    """The figure on a moulded plinth, its shadow on the top of it."""
    shape = blank()
    left, right = 24 - half, 23 + half
    top = FEET - 3
    box(shape, left + 1, top, right - 1, top + 2, 6)  # its top, seen from a little above
    box(shape, left, top + 3, right, top + 3, 8)
    box(shape, left, top + 4, right, top + 4, 4)
    box(shape, left + 2, top + 5, right - 2, top + 8, 5)
    box(shape, left + 5, top + 6, right - 5, top + 7, 3)  # a panel for the name
    box(shape, left + 1, top + 9, right - 1, top + 9, 6)
    box(shape, left, top + 10, right, top + 11, 4)
    box(shape, left, top + 11, right, top + 11, 2)
    for x1, x2, y1, y2 in ((right, right, top + 3, top + 11), (right - 2, right - 2, top + 5, top + 8)):
        shape[y1:y2 + 1, x1:x2 + 1] = np.maximum(shape[y1:y2 + 1, x1:x2 + 1] - 2, 1)
    feet = [x for x in range(WIDE) if (figure[FEET - 3:FEET, x] >= 0).any()]
    for x in feet:
        for y in range(top + 1, top + 3):
            if left < x + 1 < right:
                shape[y, x + 1] = 4
    return over(shape, figure)


# ---- trophies ---------------------------------------------------------------------------------------

MEGA = "mob/megabeasts.dmi"
# What is cut off a beast: its picture, which way it looks, and the line cut along.
TROPHIES = {
    "head_dragon": ("mob/112x80.dmi", "dragon", EAST, [(72, 24), (70, 4), (92, 4), (112, 30), (112, 60), (94, 57), (82, 48), (73, 44)]),
    "head_hydra": (MEGA, "hydra", EAST, [(70, 3), (79, 4), (84, 10), (99, 14), (100, 25), (84, 26), (82, 36), (72, 36), (72, 25)]),
    "head_roc": (MEGA, "roc", EAST, [(84, 27), (88, 24), (101, 24), (115, 30), (115, 46), (100, 46), (99, 55), (84, 55), (85, 42)]),
    "head_colossus": (MEGA, "colossus", SOUTH, [(60, 3), (84, 3), (84, 37), (60, 37)]),
    "horn_brute": (MEGA, "forgotten_brute", EAST, [(91, 51), (92, 42), (99, 33), (110, 27), (133, 28), (131, 34), (117, 37), (108, 44), (104, 54), (93, 55)]),
    "fang_spider": (MEGA, "forgotten_spider", EAST, [(109, 80), (117, 79), (127, 83), (132, 92), (126, 100), (116, 105), (113, 100), (119, 95)]),
    "shell_blob": (MEGA, "forgotten_blob", EAST, [(12, 10), (99, 10), (97, 70), (88, 88), (76, 93), (40, 93), (24, 84), (12, 60)]),
}


def usual(colours):
    """The colour most of these pixels have, dark lines counting for more."""
    count = {}
    for c in map(tuple, colours):
        count[c] = count.get(c, 0) + (1.7 if sum(c[:3]) < 160 else 1)
    return max(count, key=count.get)


def trophy(sheet, state, facing, line, size=30):
    """That part of a beast, on a sheet of 32 by 32, resting on the lower edge."""
    p = frame(sheet, state, facing)
    h, w = p.shape[:2]
    p[polygon(line, 1, h, w) < 0] = 0
    solid = p[:, :, 3] > 60
    # A dark line where it was cut.
    whole = frame(sheet, state, facing)[:, :, 3] > 60
    edge = solid & ~(shift(solid, 1, 0) & shift(solid, -1, 0) & shift(solid, 0, 1) & shift(solid, 0, -1))
    border = whole & shift(whole, 1, 0) & shift(whole, -1, 0) & shift(whole, 0, 1) & shift(whole, 0, -1)
    p[edge & border, :3] = (p[edge & border, :3] * 0.4).astype(int)
    ys, xs = solid.nonzero()
    p = p[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = p.shape[:2]
    scale = min(size / w, size / h, 1)
    if h <= 32 and w <= 32:
        scale = 1
    nh, nw = int(h * scale + 0.5), int(w * scale + 0.5)
    out = np.zeros((32, 32, 4), int)
    top, left = 31 - nh if nh < 32 else 0, (32 - nw) // 2
    for y in range(nh):
        for x in range(nw):
            part = p[int(y / scale):max(int((y + 1) / scale), int(y / scale) + 1),
                     int(x / scale):max(int((x + 1) / scale), int(x / scale) + 1)].reshape(-1, 4)
            there = part[part[:, 3] > 60]
            if len(there) * 2 >= len(part):
                out[top + y, left + x] = usual(there)
    return out


# ---- pedestals and cases -------------------------------------------------------------------------------

GLASS = (176, 208, 214)
CLOTH = ((74, 26, 36), (96, 34, 46), (120, 46, 58))


def pedestal():
    """A short column. Things stand on the middle of its top, 17 pixels under the upper edge of the sheet's middle."""
    shape = blank(48, 32)
    box(shape, 7, 25, 24, 27, 6)  # the top, seen from above
    box(shape, 6, 28, 25, 28, 8)
    box(shape, 6, 29, 25, 30, 5)
    box(shape, 8, 31, 23, 31, 3)
    for x in range(9, 23):  # the shaft, with flutes
        shape[32:42, x] = (6, 5, 3)[(x - 9) % 3] if x < 19 else (5, 4, 2)[(x - 9) % 3]
    box(shape, 8, 42, 23, 42, 6)
    box(shape, 7, 43, 24, 44, 5)
    box(shape, 6, 45, 25, 45, 6)
    box(shape, 6, 46, 25, 47, 3)
    shape[28:31, 25] = shape[45:48, 25] = 2
    shape[25:28, [7, 24]] = 4
    return shape


def panes(p, x1, y1, x2, y2):
    """Glass over what is there: a faint tint, and one soft gleam across it."""
    for y in range(y1, y2 + 1):
        for x in range(x1, x2 + 1):
            if p[y, x, 3] == 0:
                gleam = 4 <= (x - x1) + (y - y1) * 0.6 <= 8
                p[y, x] = GLASS + ((70,) if gleam else (30,))


def wooden_case():
    """A cabinet on legs with a glazed upper part, lined with cloth. Returns what is behind the things in it, and before them."""
    back = blank(48, 32)
    box(back, 2, 9, 29, 31, 3)
    behind = template(back)
    for y in range(11, 31):
        for x in range(4, 28):
            behind[y, x] = CLOTH[2 if y > 27 else 0 if y < 13 or x < 6 else 1] + (255,)
    front = blank(48, 32)
    box(front, 1, 6, 30, 6, 8)  # the lid
    box(front, 1, 7, 30, 8, 6)
    box(front, 1, 9, 30, 9, 3)
    for x in (2, 28):  # the posts
        box(front, x, 10, x + 1, 30, 6 if x < 9 else 5)
        front[10:31, x + 1] = 3
    box(front, 1, 31, 30, 31, 8)
    box(front, 1, 32, 30, 33, 5)
    box(front, 2, 34, 29, 42, 5)  # the cabinet, with two doors
    box(front, 2, 34, 29, 34, 2)
    for left in (4, 17):
        box(front, left, 36, left + 10, 41, 6)
        box(front, left + 1, 37, left + 10, 41, 4)
        box(front, left + 1, 37, left + 9, 40, 5)
    front[36:42, 16] = 2
    front[38:40, [14, 18]] = 8
    box(front, 2, 43, 29, 43, 3)
    for x in (3, 26):
        box(front, x, 44, x + 2, 47, 4)
        front[44:48, x + 2] = 2
    front[7:44, 30] = np.where(front[7:44, 30] >= 0, 2, -1)
    before = template(front)
    panes(before, 4, 10, 27, 30)
    return behind, before


def glass_case():
    """Glass on all sides in a thin metal frame, on a metal foot. Taller than the wooden one, and seen through."""
    back = blank(48, 32)
    box(back, 5, 6, 26, 6, 3)
    box(back, 5, 6, 5, 33, 3)
    box(back, 26, 6, 26, 33, 3)
    behind = template(back)
    for y in range(29, 35):
        for x in range(4, 28):
            behind[y, x] = CLOTH[2 if y > 30 else 1] + (255,)
    front = blank(48, 32)
    box(front, 3, 3, 28, 3, 8)
    box(front, 3, 4, 28, 5, 5)
    for x in (3, 27):
        box(front, x, 6, x, 34, 7)
        box(front, x + 1, 6, x + 1, 34, 3)
    box(front, 2, 35, 29, 35, 8)
    box(front, 2, 36, 29, 37, 5)
    box(front, 4, 38, 27, 43, 4)
    box(front, 6, 39, 25, 42, 5)
    box(front, 6, 39, 25, 39, 3)
    box(front, 3, 44, 28, 44, 6)
    box(front, 2, 45, 29, 47, 4)
    box(front, 2, 47, 29, 47, 2)
    front[36:48, 29] = np.where(front[36:48, 29] >= 0, 2, -1)
    before = template(front)
    panes(before, 5, 6, 26, 34)
    return behind, before


def padlock(left, top):
    """The lock on a case's door."""
    shape = blank(48, 32)
    box(shape, left, top + 2, left + 4, top + 5, 6)
    box(shape, left, top + 5, left + 4, top + 5, 3)
    shape[top:top + 2, [left + 1, left + 3]] = 5
    shape[top, left + 1:left + 4] = 7
    shape[top + 3:top + 5, left + 2] = 1
    return template(shape)


# ---- colours ------------------------------------------------------------------------------------------


def template(shape, number=0):
    """The nine steps as the first or second template palette's colours."""
    h, w = shape.shape
    p = np.zeros((h, w, 4), np.uint8)
    solid = shape >= 0
    p[solid, number] = (20 * (np.clip(shape, 0, 8) + 1))[solid]
    p[solid, 3] = 255
    return p


def picture(p):
    return Image.fromarray(p.astype(np.uint8))


STATUES = {
    "founder_1": lambda: founder("pickaxe"),
    "founder_2": lambda: founder("smithing_hammer"),
    "founder_3": lambda: founder("builder_hammer", "f"),
    "ruler": ruler,
    "warrior": warrior,
    "battle": battle,
    "god_1": lambda: god("raised"),
    "god_2": lambda: god("hammer"),
    "fallen": fallen,
    "treasure": treasure,
    "fortress": tower,
    "beast_dragon": dragon,
    "beast_hydra": hydra,
    "beast_roc": lambda: beast("mob/megabeasts.dmi", "roc", EAST),
    "beast_colossus": lambda: beast("mob/megabeasts.dmi", "colossus", SOUTH),
    "beast_brute": lambda: beast("mob/megabeasts.dmi", "forgotten_brute", EAST),
    "beast_spider": lambda: beast("mob/megabeasts.dmi", "forgotten_spider", EAST, thin=True),
}
# Those that stand wider than the rest.
BROAD = {"battle": 17, "beast_brute": 16, "beast_hydra": 16, "beast_spider": 17, "beast_dragon": 15}


# ---- small, and in the hand ----------------------------------------------------------------------------


def low_plinth(figure, half=13):
    """The figure on a slab, for carrying about."""
    left, right = 24 - half, 23 + half
    shape = blank()
    box(shape, left, FEET - 1, right, FEET - 1, 6)
    box(shape, left, FEET, right, FEET, 8)
    box(shape, left, FEET + 1, right, FEET + 2, 4)
    shape[FEET:FEET + 3, right] = 2
    return over(shape, figure)


def on_sheet(shape, x, bottom, size=32):
    """The shape with its middle at x and its lowest pixel above bottom."""
    h, w = shape.shape
    return over(blank(size, size), shape, x - w // 2, bottom - h)


def in_arms(p, facing):
    """A big thing held before the chest: what the body hides from behind is left out."""
    if facing != NORTH:
        return p
    body = person([TUNIC], facing=NORTH) >= 0
    p = p.copy()
    p[body] = 0
    return p


def carried(shape, facing):
    x = {SOUTH: 16, NORTH: 16, EAST: 23, WEST: 9}[facing]
    return in_arms(template(on_sheet(shape, x, 27)), facing)


# Where a thing that hangs from a fist is, by hand and by the way its holder looks: its middle and its top.
HANDS = {"left": {SOUTH: (22, 18), NORTH: (8, 18), EAST: (23, 18), WEST: (13, 18)},
         "right": {SOUTH: (9, 18), NORTH: (23, 18), EAST: (18, 18), WEST: (8, 18)}}


def by_the_neck(p, hand, facing, size=13):
    """A trophy small, held by where it was cut."""
    ys, xs = (p[:, :, 3] > 0).nonzero()
    p = p[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = p.shape[:2]
    scale = min(size / w, size / h, 1)
    nh, nw = max(int(h * scale + 0.5), 1), max(int(w * scale + 0.5), 1)
    out = np.zeros((32, 32, 4), int)
    middle, top = HANDS[hand][facing]
    for y in range(nh):
        for x in range(nw):
            part = p[int(y / scale):int((y + 1) / scale) + 1, int(x / scale):int((x + 1) / scale) + 1].reshape(-1, 4)
            there = part[part[:, 3] > 0]
            column = middle - nw // 2 + (nw - 1 - x if facing == WEST else x)
            if len(there) * 2 >= len(part) and 0 <= column < 32 and top + y < 32:
                out[top + y, column] = usual(there)
    return in_arms(out, facing)


class Sheet:
    def __init__(self, path, width=32, height=32):
        self.path = os.path.join(ICONS, path)
        self.dmi = dmi.Dmi(width, height)

    def put(self, name, frames):
        frames = frames if isinstance(frames, list) else [frames]
        state = self.dmi.state(name, dirs=len(frames))
        state.frames = [picture(p) for p in frames]

    def save(self):
        self.dmi.to_file(self.path)


def draw():
    big, little = Sheet("structures/statues.dmi", WIDE, HIGH), Sheet("items/statues.dmi")
    shown = Sheet("structures/displays.dmi", 32, 48)
    hands = {side: Sheet(f"mob/inhand/statues_{side}.dmi") for side in HANDS}
    for name, figure in STATUES.items():
        shape = figure() if name.startswith("beast") or name == "ruler" else lifted(figure())
        big.put(name, template(on_plinth(shape, BROAD.get(name, 13))))
        little.put(name, template(on_sheet(small(low_plinth(shape, BROAD.get(name, 13)), 32, 32), 16, 32)))
    in_hand = small(low_plinth(lifted(founder("smithing_hammer")), 7), 15, 19)
    for name, part in TROPHIES.items():
        p = trophy(*part)
        little.put(name, p)
        for side, sheet in hands.items():
            sheet.put(name, [by_the_neck(p, side, facing) for facing in (SOUTH, NORTH, EAST, WEST)])
    for sheet in hands.values():
        sheet.put("statue", [carried(in_hand, facing) for facing in (SOUTH, NORTH, EAST, WEST)])
    shown.put("pedestal", template(pedestal()))
    for name, case, lock in (("case_wood", wooden_case, (14, 33)), ("case_glass", glass_case, (14, 37))):
        behind, before = case()
        shown.put(name, behind)
        shown.put(f"{name}_front", before)
        whole = behind.copy()
        there = before[:, :, 3] > 0
        whole[there] = before[there]
        shown.put(f"{name}_plan", whole)
        shown.put(f"{name}_lock", padlock(*lock))
    made = [big, little, shown] + list(hands.values())
    for sheet in made:
        sheet.save()
    return made


def preview(made, path, scale=5):
    """Every picture enlarged, all ways it faces."""
    frames = [f for sheet in made for state in sheet.dmi.states for f in state.frames]
    out = Image.new("RGBA", (10 * 50 * scale, (len(frames) + 9) // 10 * 50 * scale), (112, 108, 98, 255))
    for i, f in enumerate(frames):
        out.alpha_composite(f.convert("RGBA").resize((f.width * scale, f.height * scale), Image.NEAREST),
                            (i % 10 * 50 * scale, i // 10 * 50 * scale))
    out.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also write an enlarged picture of them all here")
    args = parser.parse_args()
    made = draw()
    if args.preview:
        preview(made, args.preview)


if __name__ == "__main__":
    main()
