"""Draws dwarfs/icons/structures/cage.dmi: the cage trap, in two halves so a captive can
stand between them.

- cage: the whole set trap, for blueprints and menus.
- back: the plank floor with its trigger plate, the back posts and bars, the back of the roof.
- front_open: the front posts and roof, with the gate of bars thrown back over the roof.
- front_shut: the same with the gate down.
- front_closing: the gate falling, played once when the trap goes off.

Timber is drawn in the first material's template colours (red) and iron in the second's
(green), so the game lays its palettes over them (code/__HELPERS/materials.dm).

Run from the repository root:
    python3 tools/sprites/create_cage.py [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

W, H = 32, 48
OUTPUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures", "cage.dmi")
PALETTES = os.path.join(HERE, "..", "..", "dwarfs", "icons", "palettes.dmi")
WOOD = [(20 * n, 0, 0, 255) for n in range(1, 10)]
IRON = [(0, 20 * n, 0, 255) for n in range(1, 10)]
SHADOW = (0, 0, 0, 70)

# Heights above the bottom of the tile.
FLOOR_FRONT, FLOOR_BACK = 3, 13
ROOF_FRONT, ROOF_BACK = 35, 43
BARS = (8, 13, 18, 23)


class Canvas:
    def __init__(self):
        self.image = Image.new("RGBA", (W, H))

    def dot(self, x, y, colour):
        if 0 <= x < W and 0 <= y < H:
            self.image.putpixel((x, H - 1 - y), colour)

    def post(self, x, bottom, top, wood, tone=0):
        """An upright timber four pixels wide, lit from the left."""
        for y in range(bottom, top + 1):
            for i, shade in enumerate((0, 6, 5, 2)):
                grain = -1 if i in (1, 2) and (y * 5 + i * 3 + x) % 11 == 0 else 0
                self.dot(x + i, y, wood[max(0, shade + grain - (tone if i else 0))])
        for i in range(4):
            self.dot(x + i, bottom, wood[0])
            self.dot(x + i, top, wood[0])

    def beam(self, y, left, right, wood, tone=0):
        """A timber four pixels high lying across, lit from above."""
        for x in range(left, right + 1):
            for i, shade in enumerate((0, 3, 5, 7)):
                grain = -1 if i and (x * 7 + i * 5) % 13 == 0 else 0
                self.dot(x, y + i, wood[max(0, shade + grain - (tone if i else 0))])
        for i in range(4):
            self.dot(left, y + i, wood[0])
            self.dot(right, y + i, wood[0])

    def nail(self, x, y):
        self.dot(x, y, IRON[7])
        self.dot(x + 1, y, IRON[4])
        self.dot(x, y - 1, IRON[3])
        self.dot(x + 1, y - 1, IRON[1])


def back():
    c = Canvas()
    for x in range(2, 31):
        c.dot(x, 0, SHADOW)
    # the plank floor, boards running from front to back
    for y in range(FLOOR_FRONT, FLOOR_BACK + 1):
        inset = round((y - FLOOR_FRONT) / 5)
        for x in range(2 + inset, 30 - inset):
            board = (x - 16) // 4
            seam = (x - 16) % 4 == 0
            c.dot(x, y, WOOD[1 if seam else 3 + board % 2 - (1 if y > FLOOR_BACK - 3 else 0)])
    # the trigger plate and the cord from it up a back post
    for y in range(6, 10):
        for x in range(12, 20):
            edge = y in (6, 9) or x in (12, 19)
            c.dot(x, y, IRON[1 if edge else 5 if y == 8 else 4])
    for i, x in enumerate(range(20, 25)):
        c.dot(x, 9 + i, WOOD[7])
    # the back bars, further off and so darker and thinner
    for x in BARS:
        for y in range(FLOOR_BACK, ROOF_BACK):
            c.dot(x, y, IRON[3])
            c.dot(x + 1, y, IRON[1])
    for x in range(6, 26):
        c.dot(x, 27, IRON[3])
        c.dot(x, 26, IRON[1])
    c.post(3, FLOOR_BACK - 1, ROOF_BACK, WOOD, 2)
    c.post(25, FLOOR_BACK - 1, ROOF_BACK, WOOD, 2)
    c.beam(ROOF_BACK - 1, 3, 28, WOOD, 1)
    return c


def frame():
    """The front posts, the sill and the roof, without the gate."""
    c = Canvas()
    # side timbers of the roof, from the front beam to the back one
    for y in range(ROOF_FRONT + 3, ROOF_BACK):
        inset = round((y - ROOF_FRONT) / 5)
        for i, shade in enumerate((0, 6, 4, 0)):
            c.dot(1 + inset + i, y, WOOD[shade])
            c.dot(30 - inset - i, y, WOOD[(0, 4, 6, 0)[i]])
    c.beam(0, 0, 31, WOOD)
    c.post(0, 0, ROOF_FRONT + 2, WOOD)
    c.post(28, 0, ROOF_FRONT + 2, WOOD)
    c.beam(ROOF_FRONT, 0, 31, WOOD)
    for x in (1, 29):
        for y in (2, ROOF_FRONT + 2):
            c.nail(x, y)
    return c


def bars(c, bottom, top, points):
    """Upright iron bars, with spikes at the bottom if points."""
    for x in BARS:
        for y in range(bottom, top + 1):
            c.dot(x, y, IRON[7])
            c.dot(x + 1, y, IRON[4])
        if points:
            c.dot(x, bottom - 1, IRON[6])
            c.dot(x + 1, bottom - 1, IRON[2])


def band(c, y, left=4, right=27):
    for x in range(left, right + 1):
        c.dot(x, y + 1, IRON[6])
        c.dot(x, y, IRON[2])
    for x in BARS:
        c.dot(x, y + 1, IRON[8])


def gate_down(drop):
    """The gate hanging from the front beam, its lower edge drop pixels under it."""
    c = frame()
    bottom = ROOF_FRONT - drop
    bars(c, bottom, ROOF_FRONT - 1, True)
    if drop > 6:
        band(c, bottom + 3)
    if drop > 20:
        band(c, bottom + 17)
    return c


def front_open():
    c = frame()
    # the gate leans back over the roof on its hinges, foreshortened, spikes up
    bars(c, ROOF_FRONT + 4, H - 3, False)
    for x in BARS:
        c.dot(x, H - 2, IRON[8])
    band(c, H - 6, 6, 25)
    for x in (8, 22):  # hinges
        for i in range(3):
            c.dot(x + i, ROOF_FRONT + 2, IRON[6])
            c.dot(x + i, ROOF_FRONT + 1, IRON[2])
    return c


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--preview", help="also write an enlarged picture in game colours here")
    args = parser.parse_args()

    shut = ROOF_FRONT - 4
    whole = back()
    whole.image.alpha_composite(front_open().image)
    states = {
        "cage": [whole],
        "back": [back()],
        "front_open": [front_open()],
        "front_shut": [gate_down(shut)],
        "front_closing": [gate_down(9), gate_down(22), gate_down(shut)],
    }
    out = dmi.Dmi(W, H)
    for name, frames in states.items():
        state = out.state(name)
        for c in frames:
            state.frame(c.image, delay=1)
        if len(frames) > 1:
            state.loop = 1
    out.to_file(OUTPUT)
    if args.preview:
        preview(states, args.preview)


def preview(states, path, zoom=6):
    """Each front over the back, in treated pine and iron."""
    palettes = {s.name: s.frames[0].convert("RGBA") for s in dmi.Dmi.from_file(PALETTES).states}
    swap = {}
    for template, material in (("template1", "pine_inside"), ("template2", "iron")):
        for x in range(9):
            swap[palettes[template].getpixel((x, 0))] = palettes[material].getpixel((x, 0))
    fronts = [c for name, frames in states.items() if name.startswith("front") for c in frames]
    sheet = Image.new("RGBA", ((W + 8) * len(fronts), H + 8), (84, 104, 62, 255))
    for i, front in enumerate(fronts):
        for half in (states["back"][0], front):
            picture = half.image.copy()
            picture.putdata([swap.get(p, p) for p in picture.getdata()])
            sheet.alpha_composite(picture, (4 + i * (W + 8), 4))
    sheet.resize((sheet.width * zoom, sheet.height * zoom), Image.NEAREST).save(path)


if __name__ == "__main__":
    main()
