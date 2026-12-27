"""Lets the plants of the surface sway in the wind: adds the later frames to the trees in
dwarfs/icons/farming/growing_tree_96x96.dmi, the crops in growing.dmi and the flowers in
decoration.dmi. The first frame of every state is the still picture and is kept, so the
script can be run again after redrawing one.

A plant bends from its foot: each row of the picture slides aside by a pixel or two, the top
the furthest and first. What grows underground has no wind and stands still, and so do dead
plants and sprouts.

Run from the repository root:
    python3 tools/sprites/create_sway.py
"""

import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

FARMING = os.path.join(HERE, "..", "..", "dwarfs", "icons", "farming")
FRAMES = 8
DELAY = 6
# How far the top of a plant this high goes, in pixels.
REACH = ((48, 1.9), (26, 1.4), (0, 1.0))
# Lower plants stand still.
LEAST_HEIGHT = 8
SWAYING = {
    "growing_tree_96x96.dmi": ("apple", "pine"),
    "growing.dmi": ("sweet_pod", "barley", "cotton", "turnip", "carrot", "potato", "onion"),
    "decoration.dmi": ("flower",),
}


def bend(still, number):
    pixels = np.array(still.convert("RGBA"))
    rows = np.nonzero(pixels[:, :, 3].any(axis=1))[0]
    top, foot = rows[0], rows[-1]
    height = foot - top + 1
    reach = next(far for high, far in REACH if height >= high)
    bent = np.zeros_like(pixels)
    for y in range(top, foot + 1):
        up = (foot - y) / height
        # The top leads, the lower parts follow.
        when = math.tau * number / FRAMES - (1 - up) * 0.9 * math.sin(math.pi * number / FRAMES)
        aside = round(reach * up ** 1.2 * math.sin(when))
        # A field of grain runs on into the next tile, so its rows go round.
        bent[y] = np.roll(pixels[y], aside, axis=0)
    return Image.fromarray(bent)


def main():
    for file, kinds in SWAYING.items():
        path = os.path.join(FARMING, file)
        sheet = dmi.Dmi.from_file(path)
        for state in sheet.states:
            still = state.frames[0]
            kind = state.name.split("-")[0].rstrip("0123456789")
            box = still.getbbox()
            if kind not in kinds or state.name.endswith("-dead"):
                continue
            if not box or box[3] - box[1] < LEAST_HEIGHT:
                continue
            state.frames = [still] + [bend(still, number) for number in range(1, FRAMES)]
            state.delays = [DELAY] * FRAMES
        sheet.to_file(path)


if __name__ == "__main__":
    main()
