"""Adds the sleeping dragon to dwarfs/icons/mob/112x80.dmi.

It is made from the dragon's own picture of itself dead, which lies as a sleeper would: its
eyes are drawn shut, its cut tail and the blood are taken away and a whole tail is laid round
its feet, and its back rises and falls.

Run from the repository root:
    python3 tools/sprites/create_dragon_asleep.py [--preview preview.png]
"""

import argparse
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

from flat_draw import Sketch  # noqa: E402
import dmi  # noqa: E402

FILE = os.path.join(HERE, "..", "..", "dwarfs", "icons", "mob", "112x80.dmi")
NAME = "dragon_asleep"

BASE, SHADE, LINE, DARK = (146, 161, 185), (101, 115, 146), (66, 76, 110), (42, 47, 78)
FRAMES, DELAY = 4, 8


def asleep(dead, breath):
    """The sleeper, with its back breath pixels higher."""
    s = Sketch(*dead.size)
    s.pixels = np.array(dead)
    # The crosses that stand for dead eyes, and the lids drawn in their place.
    for box in ((50, 45, 56, 53), (65, 48, 72, 56)):
        there = s.pixels[box[1]:box[3], box[0]:box[2]]
        there[(there[:, :, :3] == DARK).all(axis=2) | (there[:, :, :3] == LINE).all(axis=2)] = BASE + (255,)
    s.stroke([(49, 49), (50, 50), (51, 51), (54, 51), (55, 50)], DARK)
    s.stroke([(64, 51), (65, 52), (67, 53), (70, 53), (72, 52), (73, 51)], DARK)
    # The tail lies whole, out from behind the shoulder and round to the front.
    s.pixels[44:, :35] = 0
    s.pixels[70:, :48] = 0
    tail = Sketch(*dead.size)
    tail.part(tail.tube([(38, 50), (24, 50), (12, 58), (12, 69), (24, 74), (38, 74), (47, 71)], [13, 12, 11, 9, 7, 5, 1.5]), BASE, LINE, SHADE, (0, 3))
    rest = Sketch(*dead.size)
    rest.pixels[:, 33:] = s.pixels[:, 33:]
    s.over(tail)
    s.over(rest)
    if breath:
        # All above the shoulders goes up, and the row it leaves is drawn twice.
        s.pixels[:39] = s.pixels[1:40].copy()
    return s.image()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save the frames here")
    parser.add_argument("--no-write", action="store_true", help="leave the .dmi alone")
    args = parser.parse_args()
    sheet = dmi.Dmi.from_file(FILE)
    sheet.states = [state for state in sheet.states if state.name != NAME]
    dead = sheet.get_state("dragon_dead").frames[0]
    state = sheet.state(NAME)
    state.frames = [asleep(dead, i * 2 // FRAMES) for i in range(FRAMES)]
    state.delays = [DELAY] * FRAMES
    if args.preview:
        out = Image.new("RGBA", (dead.width * 3, dead.height), (98, 104, 92, 255))
        for i, image in enumerate((dead, state.frames[0], state.frames[-1])):
            out.alpha_composite(image, (i * dead.width, 0))
        out.resize((out.width * 4, out.height * 4), Image.NEAREST).save(args.preview)
    if not args.no_write:
        sheet.to_file(FILE)
        print("wrote", os.path.normpath(FILE))


if __name__ == "__main__":
    main()
