"""Draws dwarfs/icons/structures/strongholds.dmi: what stands about a necromancer's tower and a
goblin fortress in Adventure Mode.

Run from the repository root:
    python3 tools/sprites/create_strongholds.py [--preview preview.png]

Flat drawings like the rest of the game: plain tones, one shade tone, thin lines. "gravestone1" to
"gravestone3", "open_grave" (dug from below), "secret_slab" (the secrets of life and death, cut in
stone), "scroll_shelf", "skull_stake", and "chain" with "chain_held", the part that lies over the
ankles of whoever is on it (both in the red tones that take the colour of a metal). A tile is the
lower 32 rows of a picture.
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

from flat_draw import Sketch  # noqa: E402
import dmi  # noqa: E402

SIZE = (32, 48)
OUTPUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures", "strongholds.dmi")

STONE, STONE_SHADE, STONE_LINE = (128, 128, 134), (96, 96, 106), (48, 47, 57)
MOSS = (94, 112, 70)
SLAB, SLAB_SHADE, SLAB_LINE, GLYPH = (84, 80, 96), (62, 58, 74), (32, 28, 42), (178, 128, 214)
EARTH, EARTH_SHADE, EARTH_LINE, PIT = (112, 82, 56), (86, 62, 44), (54, 38, 30), (30, 22, 22)
WOOD, WOOD_SHADE, WOOD_LINE, WOOD_DARK = (120, 80, 50), (92, 58, 38), (50, 31, 24), (62, 40, 30)
PAPER, PAPER_SHADE, RIBBON = (214, 200, 164), (176, 158, 122), (138, 44, 46)
COVERS = ((116, 48, 48), (62, 78, 104), (74, 92, 60), (128, 96, 48), (88, 62, 102))
BONE, BONE_SHADE, BONE_LINE = (226, 220, 200), (184, 174, 150), (72, 62, 54)

METAL, METAL_LIGHT, METAL_LINE = (100, 0, 0), (160, 0, 0), (60, 0, 0)


def rows(s, lines, colour):
    """Little strokes: (first x, y, how many)."""
    for x, y, count in lines:
        s.stroke([(x, y), (x + count - 1, y)], colour)


def earth_at(s, x, y, wide):
    s.part(s.shape([(x - wide, y + 1), (x - wide * 0.5, y - 2), (x + wide * 0.5, y - 2), (x + wide, y + 1), (x, y + 3)]), EARTH, EARTH_LINE, EARTH_SHADE, (0, 1))


def gravestone(kind):
    s = Sketch(*SIZE)
    if kind == 1:  # rounded
        points = [(9, 40), (9, 26), (12, 21), (16, 19.5), (20, 21), (23, 26), (23, 40)]
        s.part(s.shape(points, True), STONE, STONE_LINE, STONE_SHADE, (1, 0))
        rows(s, [(13, 26, 7), (14, 29, 5), (13, 32, 6)], STONE_SHADE)
        rows(s, [(10, 38, 4), (10, 37, 2)], MOSS)
    elif kind == 2:  # leans, with a corner gone
        points = [(8, 40), (11, 23), (17, 22), (20, 26), (24, 25), (22, 41)]
        s.part(s.shape(points, True), STONE, STONE_LINE, STONE_SHADE, (1, 0))
        rows(s, [(13, 28, 6), (13, 31, 7)], STONE_SHADE)
        rows(s, [(18, 39, 4), (20, 38, 2)], MOSS)
    else:  # a cross
        s.part(s.shape([(13, 41), (13, 30), (8, 30), (8, 25), (13, 25), (13, 18), (19, 18), (19, 25), (24, 25), (24, 30), (19, 30), (19, 41)], True), STONE, STONE_LINE, STONE_SHADE, (1, 0))
    earth_at(s, 16, 42, 10)
    return s


def open_grave():
    """A hole with the earth thrown up round it."""
    s = Sketch(*SIZE)
    s.part(s.shape([(4, 34), (7, 23), (16, 20), (26, 23), (29, 34), (26, 43), (15, 45), (6, 42)]), EARTH, EARTH_LINE, EARTH_SHADE, (0, 2))
    s.part(s.shape([(9, 34), (10, 26), (22, 26), (23, 34), (21, 39), (11, 39)]), PIT, EARTH_LINE)
    # Where hands clawed at the edge.
    for x in (12, 14, 16):
        s.stroke([(x, 39), (x - 0.5, 42)], EARTH_LINE)
    for x, y in ((5, 45), (28, 43), (27, 21), (3, 27)):
        s.fill(s.shape([(x - 1, y - 1), (x + 1, y - 1), (x + 1, y + 1), (x - 1, y + 1)], True), EARTH)
    return s


def secret_slab():
    s = Sketch(*SIZE)
    s.part(s.shape([(6, 45), (6, 39), (26, 39), (26, 45)], True), SLAB_SHADE, SLAB_LINE)
    s.part(s.shape([(8, 40), (8, 13), (11, 9), (21, 9), (24, 13), (24, 40)], True), SLAB, SLAB_LINE, SLAB_SHADE, (2, 0))
    # A ring with a line through it, and what is written under it.
    ring = s.shape([(12, 17), (16, 13), (20, 17), (16, 21)])
    s.fill(ring & ~s.inside(ring), GLYPH)
    s.stroke([(16, 12), (16, 22)], GLYPH)
    rows(s, [(11, 25, 3), (15, 25, 2), (18, 25, 3), (11, 28, 2), (14, 28, 4), (19, 28, 2), (11, 31, 4), (16, 31, 3), (12, 34, 2), (15, 34, 4)], GLYPH)
    return s


def scroll_shelf():
    s = Sketch(*SIZE)
    s.part(s.shape([(2, 45), (2, 10), (30, 10), (30, 45)], True), WOOD, WOOD_LINE, WOOD_SHADE, (1, 1))
    for top, things in ((13, "bbsb.bb"), (23, "ss.bbbs"), (33, "b.bsss.")):
        s.fill(s.shape([(4, top), (28, top), (28, top + 9), (4, top + 9)], True), WOOD_DARK)
        s.stroke([(4, top + 9), (27, top + 9)], WOOD_LINE)
        for i, thing in enumerate(things):
            x = 5 + i * 3
            low = top + 8
            if thing == "b":
                cover = COVERS[(i * 2 + top) % len(COVERS)]
                high = 5 + (i + top) % 3
                s.fill(s.shape([(x, low + 1), (x, low + 1 - high), (x + 3, low + 1 - high), (x + 3, low + 1)], True), cover)
                s.stroke([(x, low), (x, low + 1 - high)], WOOD_LINE)
            elif thing == "s":  # rolls lying on one another, seen from their ends
                for up in (0, 3):
                    s.fill(s.shape([(x, low + 1 - up), (x, low - 1 - up), (x + 3, low - 1 - up), (x + 3, low + 1 - up)], True), PAPER if up else PAPER_SHADE)
                    s.dot(x + 1, low - up, RIBBON)
    return s


def skull_stake():
    s = Sketch(*SIZE)
    earth_at(s, 16, 43, 6)
    s.part(s.tube([(16.5, 42), (15.5, 17)], [3.6, 2.6]), WOOD, WOOD_LINE)
    s.stroke([(14, 28), (18, 27)], RIBBON)
    s.stroke([(14, 29), (18, 28)], RIBBON)
    s.stroke([(18, 29), (20, 33)], RIBBON)
    skull = s.shape([(10.5, 15), (12, 10), (16, 8.5), (20, 10), (21.5, 15), (19, 18.5), (13, 18.5)])
    s.part(skull, BONE, BONE_LINE, BONE_SHADE, (0, 1))
    s.part(s.shape([(13, 17), (19, 17), (19, 21.5), (13, 21.5)], True), BONE, BONE_LINE)
    for x in (13, 17):
        s.fill(s.shape([(x, 13), (x + 2.6, 13), (x + 2.6, 16), (x, 16)], True), BONE_LINE)
    s.dot(15.5, 17, BONE_LINE)
    for x in (14, 16, 18):
        s.dot(x, 19, BONE_LINE)
    return s


def links(s, points):
    """A chain: long links seen flat, and short ones seen from the edge between them."""
    for i, (x, y) in enumerate(points):
        if i % 2:
            s.stroke([(x, y), (x + 1, y)], METAL_LINE)
            continue
        for dx, dy in ((0, -1), (1, -1), (-1, 0), (2, 0), (0, 1), (1, 1)):
            s.dot(x + dx, y + dy, METAL_LIGHT if dy < 0 else METAL)


def shackle(s, x, y):
    s.stroke([(x - 2, y), (x + 2, y)], METAL_LIGHT)
    s.stroke([(x - 2, y + 1), (x + 2, y + 1)], METAL)
    s.stroke([(x - 2, y + 2), (x + 2, y + 2)], METAL_LINE)


def ring_bolt(s):
    s.part(s.shape([(1, 36), (6, 36), (6, 40), (1, 40)], True), METAL, METAL_LINE)
    s.dot(3, 38, METAL_LIGHT)


def chain():
    s = Sketch(*SIZE)
    ring_bolt(s)
    links(s, [(7, 40), (9, 42), (12, 43), (14, 43), (17, 42), (19, 41), (22, 42)])
    for x, y in ((25, 40), (26, 40), (24, 41), (27, 41), (24, 42), (24, 43), (27, 43), (25, 44), (26, 44)):  # open
        s.dot(x, y, METAL_LIGHT if y < 42 else METAL)
    return s


def chain_held():
    s = Sketch(*SIZE)
    ring_bolt(s)
    links(s, [(6, 41), (8, 43), (10, 44)])
    shackle(s, 13, 43)
    s.stroke([(16, 44), (17, 44)], METAL)
    shackle(s, 20, 43)
    return s


def build():
    sheet = dmi.Dmi(*SIZE)
    pictures = [(f"gravestone{kind}", gravestone(kind)) for kind in (1, 2, 3)]
    pictures += [("open_grave", open_grave()), ("secret_slab", secret_slab()), ("scroll_shelf", scroll_shelf()), ("skull_stake", skull_stake())]
    pictures += [("chain", chain()), ("chain_held", chain_held())]
    for name, picture in pictures:
        sheet.state(name).frames = [picture.image()]
    return sheet


def preview(sheet, path):
    out = Image.new("RGBA", (SIZE[0] * len(sheet.states), SIZE[1]), (98, 90, 80, 255))
    for i, state in enumerate(sheet.states):
        out.alpha_composite(state.frames[0], (i * SIZE[0], 0))
    out.resize((out.width * 6, out.height * 6), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save a picture of it all here")
    parser.add_argument("--no-write", action="store_true", help="leave the .dmi alone")
    args = parser.parse_args()
    sheet = build()
    if args.preview:
        preview(sheet, args.preview)
    if not args.no_write:
        sheet.to_file(OUTPUT)
        print("wrote", os.path.normpath(OUTPUT))


if __name__ == "__main__":
    main()
