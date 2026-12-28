"""Draws the screw pump, dwarfs/icons/structures/screw_pump.dmi: pump and pump_working, facing the way it
gives out. The pipe and the crank are in the template colours of the first material (red), so each pump
is seen in the metal it is built of; the blocks under it are plain stone.

The screw shows through a slot in the pipe. While somebody turns the crank its thread creeps
along, a shade darker than the rest, and the crank goes round once in eight frames.

Run from the repository root:
    python3 tools/sprites/create_screw_pump.py [--preview preview.png]
"""

import argparse
import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures", "screw_pump.dmi")
SIZE = 32
FRAMES = 8
DELAY = 2
STONE = [(58, 56, 54), (80, 77, 74), (101, 97, 93), (120, 116, 111)]
DARK = (22, 22, 26)


def metal(shade):
    """Shade 1 (darkest) to 9 of the first material."""
    return max(1, min(9, shade)) * 20, 0, 0


class Picture:
    def __init__(self):
        self.pixels = np.zeros((SIZE, SIZE, 4), np.uint8)

    def dot(self, x, y, colour):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.pixels[y, x] = (*colour, 255)

    def box(self, x1, y1, x2, y2, colour):
        for y in range(y1, y2 + 1):
            for x in range(x1, x2 + 1):
                self.dot(x, y, colour)

    def block(self, x1, y1, x2, y2):
        """A dressed stone: a lit top, a darker front and a dark foot."""
        self.box(x1, y1, x2, y2, STONE[1])
        self.box(x1, y1, x2, y1 + 1, STONE[3])
        self.box(x1, y1 + 2, x2, y1 + 2, STONE[2])
        self.box(x1, y2, x2, y2, STONE[0])
        self.box(x1, y1 + 1, x1, y2, STONE[0])
        self.box(x2, y1 + 1, x2, y2, STONE[0])


ROUND = (2, 5, 7, 8, 7, 6, 5, 4, 3, 2)


def crank(picture, x, y, turn, across):
    """The handle, seen from the side when the pipe lies across and end on when it points at us."""
    angle = math.tau * turn / FRAMES
    if across:
        reach = round(4 * math.sin(angle))
        picture.box(x, min(y, y + reach), x, max(y, y + reach), metal(5))
        picture.box(x - 2, y + reach, x, y + reach, metal(8))
    else:
        dx, dy = round(4 * math.cos(angle)), round(3 * math.sin(angle))
        for step in range(5):
            picture.dot(x + round(dx * step / 4), y + round(dy * step / 4), metal(5))
        picture.dot(x + dx, y + dy, metal(9))
        picture.dot(x + dx, y + dy - 1, metal(7))
    picture.dot(x, y, metal(3))


def lying(turn):
    """Giving out to the east. The west one is its mirror image."""
    p = Picture()
    p.block(4, 20, 10, 28)
    p.block(20, 20, 26, 28)
    for i, shade in enumerate(ROUND):
        y = 12 + i
        p.box(4, y, 29, y, metal(shade))
        for x in range(8, 24):
            if 2 <= i <= 6: # the slot over the screw
                thread = (x - i - turn) % 8 < 3
                p.dot(x, y, metal(shade - (4 if thread else 2)))
    for x in (4, 5, 24, 25, 28, 29): # bands
        for i, shade in enumerate(ROUND):
            p.dot(x, 12 + i, metal(shade + (1 if x % 2 else -1)))
    p.box(29, 14, 30, 19, DARK)
    crank(p, 3, 16, turn, True)
    return p.pixels


def upright(turn, away):
    """Giving out to the south, or away to the north."""
    p = Picture()
    p.block(7, 5, 24, 11)
    p.block(7, 21, 24, 28)
    for i, shade in enumerate(ROUND):
        x = 11 + i
        p.box(x, 3, x, 28, metal(shade))
        for y in range(8, 22):
            if 2 <= i <= 6:
                thread = (y + i + (turn if away else -turn)) % 8 < 3
                p.dot(x, y, metal(shade - (4 if thread else 2)))
    for y in (3, 4, 22, 23, 27, 28):
        for i, shade in enumerate(ROUND):
            p.dot(11 + i, y, metal(shade + (1 if y % 2 else -1)))
    if away:
        p.box(13, 2, 18, 3, DARK)
        crank(p, 16, 26, turn, False)
    else:
        p.box(13, 25, 18, 28, DARK)
        p.box(12, 24, 19, 24, metal(8))
        crank(p, 16, 4, turn, False)
    return p.pixels


def outlined(pixels):
    """A dark line round it, as on the other machines."""
    solid = pixels[:, :, 3] > 0
    padded = np.pad(solid, 1)
    beside = padded[:-2, 1:-1] | padded[2:, 1:-1] | padded[1:-1, :-2] | padded[1:-1, 2:]
    pixels = pixels.copy()
    pixels[beside & ~solid] = (18, 17, 18, 255)
    return Image.fromarray(pixels)


def draw(turn):
    """In the order of the directions of a dmi: south, north, east, west."""
    east = lying(turn)
    return [outlined(p) for p in (upright(turn, False), upright(turn, True), east, east[:, ::-1])]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    args = parser.parse_args()
    sheet = dmi.Dmi(SIZE, SIZE)
    still = sheet.state("pump", dirs=4)
    still.frames, still.delays = draw(1), [1]
    working = sheet.state("pump_working", dirs=4)
    working.frames, working.delays = [f for turn in range(FRAMES) for f in draw(turn)], [DELAY] * FRAMES
    sheet.to_file(OUT)
    if args.preview:
        page = Image.new("RGBA", (4 * SIZE, 2 * SIZE), (74, 68, 62, 255))
        for row, turn in enumerate((1, 4)):
            for i, frame in enumerate(draw(turn)):
                p = np.array(frame)
                red = (p[:, :, 1] == 0) & (p[:, :, 2] == 0) & (p[:, :, 3] > 0)
                p[red, :3] = (p[red, :1] * [0.85, 0.87, 0.92]).astype(np.uint8) + 20
                page.alpha_composite(Image.fromarray(p), (i * SIZE, row * SIZE))
        page.resize((page.width * 6, page.height * 6), Image.NEAREST).convert("RGB").save(args.preview)


if __name__ == "__main__":
    main()
