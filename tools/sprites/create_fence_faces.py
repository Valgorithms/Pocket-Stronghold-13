"""Makes structures/fence_faces.dmi: fences and fence gates cut into the pieces they are built of in the tilted (2.5D) view,
from their own pictures (wooden_fence.dmi, stone_fence.dmi, gates.dmi). The reds and greens in them become the colours of
the material in the game, as in those.

For each of "wood" and "stone":
- "<kind>-front-<way>": the side of a stretch of fence, one tile long, with a post in the middle. <way> says where it goes
  on: 4 to the right, 8 to the left, 12 both, 0 neither. The half post at the end is half of the one on the tile's edge.
- "<kind>-caps-<way>": the upper ends of these posts, from above.
- "stone-top-<way>", "stone-topns-<way>": the upper side of the wall between the posts, from above, going east (4) and
  west (8), or north (4) and south (8).
- "<kind>-leaves", "<kind>-leaf_l", "<kind>-leaf_r": both leaves of a gate, and each by itself, hung on its left or right.
Everything stands on the lowest row.

Run from the repository root:
    python3 tools/sprites/create_fence_faces.py [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures")
SIZE = 32
WAYS = (0, 4, 8, 12)
# Rows are counted from 1 at the bottom, columns from 1 at the left, as in the game.
FENCE_FOOT = 4  # the lowest row of a fence's picture
GATE_FOOT, GATE_LEFT = 23, 16  # the same of a gate's, and how many columns lie left of its tile
LEAVES = (4, 29)  # the columns between the posts of a gate
# The bars of the iron gate are one pixel wide and would come and go on a turned view, so there are fewer of two pixels:
# {first column: the column of the gate's own bar}
BARS = {5: 5, 9: 8, 13: 14, 18: 18, 22: 24, 26: 27}
KINDS = {
    # last row of the side, rows of the cap's own picture, how wide the cap is
    "wood": ("wooden_fence.dmi", "wood_fence", 22, (25, 24, 24, 24, 23, 23), 6),
    "stone": ("stone_fence.dmi", "stone_fence", 23, (26, 25, 24, 26, 25, 24, 25, 26), 8),
}
WALL_TOP = 18  # the last row of the stone wall's side
WALL_ROWS = (20, 19, 20, 19, 20, 19)  # rows its upper side is made of


def frame(sheet, state):
    return sheet.get_state(state).frames[0].convert("RGBA")


def get(picture, x, row):
    return picture.getpixel((x - 1, picture.height - row))


def put(picture, x, row, colour):
    picture.putpixel((x - 1, picture.height - row), colour)


def blank():
    return Image.new("RGBA", (SIZE, SIZE))


def front(fence, last, cap_wide, wall):
    """The side of a fence, without what its picture shows of its upper side."""
    out = blank()
    for x in range(1, SIZE + 1):
        from_post = min(abs(x - 0.5 - at) for at in (0, 16, 32))
        for row in range(FENCE_FOOT, last + 1):
            if wall and from_post > cap_wide / 2 - 1 and WALL_TOP < row < last:
                continue
            put(out, x, row - FENCE_FOOT + 1, get(fence, x, row))
    return out


def caps(fence, way, rows, wide):
    """The upper ends of the posts: the one in the middle, and halves of those on the tile's edges."""
    cap = Image.new("RGBA", (wide, wide))
    left = 16 - wide // 2
    for y, row in enumerate(rows):
        for x in range(wide):
            shift = (x + y * 3) % wide if wide > 6 else x  # stone: no row twice
            put(cap, x + 1, wide - y, get(fence, left + 1 + shift, row))
    if wide == 6:
        # A round-edged board: its picture's own rim all round, and the lightest colours in the middle.
        for y in (2, 3):
            for x in (2, 3):
                put(cap, x + 1, wide - y, get(fence, left + 2 + x % 2, 25))
        for x in (0, wide - 1):
            for y in (0, wide - 1):
                put(cap, x + 1, wide - y, (0, 0, 0, 0))
    out = blank()
    low = 16 - wide // 2
    for at in [16] + ([32] if way & 4 else []) + ([0] if way & 8 else []):
        out.paste(cap, (at - wide // 2, low))
    return out


def wall_top(fence, way):
    """The upper side of the wall between the posts."""
    out = blank()
    spans = ([(20, 29)] if way & 4 else []) + ([(4, 13)] if way & 8 else [])
    for first, last in spans:
        for y, row in enumerate(WALL_ROWS):
            for x in range(first, last + 1):
                along = first + 1 + (x - first + y * 3) % (last - first - 2)
                colour = get(fence, along if first > 16 else along + 16, row)
                put(out, x, 19 - y, colour)
    return out


def leaves(gate, first, last, bars):
    out = blank()
    for row in range(GATE_FOOT, GATE_FOOT + SIZE):
        line = [get(gate, x + GATE_LEFT, row) for x in range(LEAVES[0], LEAVES[1] + 1)]
        rail = sum(1 for colour in line if colour[3]) > len(line) / 2
        for x in range(first, last + 1):
            colour = line[x - LEAVES[0]]
            if bars and not rail:
                own = [bar for start, bar in BARS.items() if start <= x <= start + 1]
                colour = line[own[0] - LEAVES[0]] if own else (0, 0, 0, 0)
            put(out, x, row - GATE_FOOT + 1, colour)
    return out


def draw():
    sheet = dmi.Dmi(SIZE, SIZE)

    def add(name, picture):
        state = dmi.State(sheet, name)
        state.frames = [picture]
        sheet.states.append(state)

    gates = dmi.Dmi.from_file(os.path.join(ICONS, "gates.dmi"))
    for kind, (path, base, last, cap_rows, cap_wide) in KINDS.items():
        fences = dmi.Dmi.from_file(os.path.join(ICONS, path))
        whole = frame(fences, base + "-12")
        for way in WAYS:
            add("%s-front-%d" % (kind, way), front(frame(fences, "%s-%d" % (base, way)), last, cap_wide, kind == "stone"))
            add("%s-caps-%d" % (kind, way), caps(whole, way, cap_rows, cap_wide))
            if way and kind == "stone":
                top = wall_top(whole, way)
                add("%s-top-%d" % (kind, way), top)
                add("%s-topns-%d" % (kind, way), top.transpose(Image.ROTATE_90))
        gate = frame(gates, {"wood": "wooden_gate", "stone": "stone_gate"}[kind])
        middle = (LEAVES[0] + LEAVES[1]) // 2
        add(kind + "-leaves", leaves(gate, *LEAVES, kind == "stone"))
        add(kind + "-leaf_l", leaves(gate, LEAVES[0], middle, kind == "stone"))
        add(kind + "-leaf_r", leaves(gate, middle + 1, LEAVES[1], kind == "stone"))
    sheet.to_file(os.path.join(ICONS, "fence_faces.dmi"))
    return sheet


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview")
    args = parser.parse_args()
    sheet = draw()
    if args.preview:
        wide = 8
        page = Image.new("RGBA", (wide * 34, (len(sheet.states) + wide - 1) // wide * 34), (90, 90, 90, 255))
        for number, state in enumerate(sheet.states):
            page.alpha_composite(state.frames[0], (number % wide * 34 + 1, number // wide * 34 + 1))
        page.resize((page.width * 4, page.height * 4), Image.NEAREST).save(args.preview)


if __name__ == "__main__":
    main()
