"""Makes pictures that only the tilted (2.5D) view shows:

- structures/bed_faces.dmi: the bed cut into the pieces it is built of there: its mattress from above, its long side,
  its two ends, and the upper edges of these. The colours and the quilt are those of bed.dmi. "head" and "foot" are the
  ends from outside; "head_in" and "foot_in" are what shows of them over the mattress. The bed's head is in the east.
- effects/tilt_walls.dmi: what walls are built of, with --civ13. They are Civ13's own pictures (icons/effects/tilt_walls.dmi,
  drawn there by tests/sprites/create_wall_sides.py), nearly white, which the game multiplies with the colour of a wall.

Run from the repository root:
    python3 tools/sprites/create_tilt_things.py [--civ13 path/to/Civ13] [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
WALLS = ("rock", "stone", "blocks", "planks", "logs")

# Columns and rows are counted from 0 at the top left, as in the picture.
QUILT_LEFT, QUILT_RIGHT = 2, 28  # the mattress between the ends
QUILT_ROWS = (15, 23)  # the quilt from above, in the bed's own picture
QUILT_EDGE = 23  # the first row of the mattress's side
DEEP = (6, 26)  # the rows the bed takes up, seen from above
PILLOW = (22, 28, 9, 23)
PILLOW_WHITE, PILLOW_EDGE, PILLOW_SHADE = (244, 241, 235, 255), (233, 225, 216, 255), (211, 201, 187, 255)
WOOD = [(43, 24, 27), (64, 34, 37), (84, 43, 42), (105, 57, 49), (130, 75, 52), (156, 91, 59), (179, 113, 62), (199, 142, 78)]
FEET = 30  # the lowest row of the bed's legs
MATTRESS_TOP = 23  # the row the mattress reaches up to, seen from the side
HEAD_TOP, FOOT_TOP = 10, 14


def wood(shade):
    return WOOD[shade] + (255,)


def blank():
    return Image.new("RGBA", (32, 32))


def mattress(bed):
    """The bed from above: quilt from end to end, and the pillow at its head."""
    out = blank()
    top, bottom = QUILT_ROWS
    for y in range(*DEEP):
        for x in range(QUILT_LEFT, QUILT_RIGHT + 1):
            # The pillow of the bed's own picture lies on the last columns, so the quilt there is that of the first ones.
            colour = bed.getpixel((QUILT_LEFT + (x - QUILT_LEFT) % 18, top + (y - DEEP[0]) % (bottom - top)))
            out.putpixel((x, y), colour)
    for x in range(QUILT_LEFT, QUILT_RIGHT + 1):
        out.putpixel((x, DEEP[0]), PILLOW_SHADE)
        out.putpixel((x, DEEP[1] - 1), PILLOW_SHADE)
    left, right, top, bottom = PILLOW
    for y in range(top, bottom + 1):
        for x in range(left, right + 1):
            rim = x in (left, right) or y in (top, bottom)
            if rim and x in (left, right) and y in (top, bottom):
                continue
            out.putpixel((x, y), PILLOW_EDGE if rim else PILLOW_WHITE)
    for y in range(top + 1, bottom + 1):
        out.putpixel((left - 1, y), PILLOW_SHADE)
    return out


def side(bed):
    """The long side: the bed's own picture without the quilt that is seen from above."""
    out = bed.copy()
    for y in range(QUILT_EDGE):
        for x in range(QUILT_LEFT, QUILT_RIGHT + 1):
            out.putpixel((x, y), (0, 0, 0, 0))
    return out


def end(top, inside):
    """An end of the bed: boards between two posts, over the legs."""
    out = blank()
    left, right = DEEP[0], DEEP[1] - 1
    for y in range(top, MATTRESS_TOP if inside else FEET + 1):
        for x in range(left, right + 1):
            post = min(x - left, right - x) < 2
            if y < top + 1:
                shade = 7 if post else 6
            elif post:
                shade = 5 if y < MATTRESS_TOP else 2
                shade -= (x in (left, right))
            elif y > MATTRESS_TOP + 3:
                continue  # between the legs
            elif y < MATTRESS_TOP:
                board = (y - top - 1) % 4
                shade = 3 if board == 3 else 4 + (board == 0)
            else:
                shade = 1 + (y == MATTRESS_TOP)
            out.putpixel((x, y), wood(shade))
    return out


def rim(first, last):
    """The upper edge of an end, from above."""
    out = blank()
    for y in range(*DEEP):
        for x in range(first, last + 1):
            out.putpixel((x, y), wood(7 if min(y - DEEP[0], DEEP[1] - 1 - y) < 2 else 6))
    return out


def draw_bed():
    bed = dmi.Dmi.from_file(os.path.join(ICONS, "structures", "bed.dmi")).get_state("wooden").frames[0].convert("RGBA")
    sheet = dmi.Dmi(32, 32)
    for name, picture in (("top", mattress(bed)), ("side", side(bed)), ("head", end(HEAD_TOP, False)), ("head_in", end(HEAD_TOP, True)),
                          ("foot", end(FOOT_TOP, False)), ("foot_in", end(FOOT_TOP, True)), ("head_rim", rim(29, 31)), ("foot_rim", rim(0, 1))):
        state = dmi.State(sheet, name)
        state.frames = [picture]
        sheet.states.append(state)
    sheet.to_file(os.path.join(ICONS, "structures", "bed_faces.dmi"))
    return sheet


def copy_walls(civ13):
    theirs = dmi.Dmi.from_file(os.path.join(civ13, "icons", "effects", "tilt_walls.dmi"))
    sheet = dmi.Dmi(theirs.width, theirs.height)
    for name in WALLS:
        state = dmi.State(sheet, name)
        state.frames = [theirs.get_state(name).frames[0]]
        sheet.states.append(state)
    sheet.to_file(os.path.join(ICONS, "effects", "tilt_walls.dmi"))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--civ13")
    parser.add_argument("--preview")
    args = parser.parse_args()
    sheet = draw_bed()
    if args.civ13:
        copy_walls(args.civ13)
    if args.preview:
        page = Image.new("RGB", (len(sheet.states) * 34, 32), (70, 92, 60))
        for x, state in enumerate(sheet.states):
            page.paste(state.frames[0], (x * 34, 0), state.frames[0])
        page.resize((page.width * 5, page.height * 5), Image.NEAREST).save(args.preview)


if __name__ == "__main__":
    main()
