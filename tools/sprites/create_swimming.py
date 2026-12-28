"""Draws dwarfs/icons/effects/swimming.dmi: the water in front of somebody who swims, up to their neck.

It is cut from the open water of create_liquids.py like the water in front of somebody who wades, but it reaches
further down and to the sides, over legs that kick, and fades into the lake there. Its picture is 48 by 48, with
the swimmer's own tile in the upper middle.

Run from the repository root:
    python3 tools/sprites/create_swimming.py
"""

import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE)]

import dmi  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
TILE = 32
SIZE = 48
# The line of the water, and how far below the tile it reaches.
SURFACE = 19
FOOT = 44
ALPHA = 225


def swim():
    water = dmi.Dmi.from_file(os.path.join(ICONS, "turf", "water.dmi"))
    tile = np.array(water.get_state("water-255-1-1").frames[0].convert("RGBA"))
    pixels = np.tile(tile, (2, 2, 1))[TILE // 2:TILE // 2 + SIZE, TILE // 2:TILE // 2 + SIZE].copy()
    ys, xs = np.mgrid[0:SIZE, 0:SIZE] + 0.5
    across = np.abs(xs - SIZE / 2) / 20
    top = SURFACE + 3 * across ** 3
    foot = FOOT - 9 * across ** 3
    inside = (across <= 1) & (ys > top) & (ys < foot)
    rim = inside & (ys < top + 1) & (across < 0.6)
    pixels[rim, :3] = np.clip(pixels[rim, :3].astype(int) + (16, 26, 30), 0, 255)
    # Gone by the last pixels at the sides and below.
    fade = np.clip(np.minimum((1 - across) * 20, foot - ys) / 9, 0, 1)
    pixels[:, :, 3] = np.where(inside, ALPHA * fade, 0)
    return Image.fromarray(pixels)


def main():
    sheet = dmi.Dmi(SIZE, SIZE)
    sheet.state("swim").frame(swim())
    sheet.to_file(os.path.join(ICONS, "effects", "swimming.dmi"))


if __name__ == "__main__":
    main()
