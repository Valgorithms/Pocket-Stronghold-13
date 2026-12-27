"""Lets a slow light pass through the orb of the beacon: adds the later frames to the state
beacon in dwarfs/icons/structures/workshops.dmi. The first frame is the still picture and is
kept, so the script can be run again after redrawing it.

Run from the repository root:
    python3 tools/sprites/create_beacon.py [--preview preview.png]
"""

import argparse
import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

SHEET = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures", "workshops.dmi")
# The orb's own greys, dark to light, and one lighter for the middle of the light.
GREYS = [(0x1B, 0x18, 0x1A), (0x24, 0x1F, 0x24), (0x2D, 0x2A, 0x34), (0x38, 0x36, 0x48), (0x41, 0x43, 0x5D),
         (0x48, 0x4F, 0x71), (0x57, 0x62, 0x88), (0x6B, 0x78, 0xA0)]
ORB_BOTTOM = 16  # the orb is above this row, the handle below
FRAMES = 14
REST, STEP = 25, 2.5


def lit(still, share):
    """The orb with the light at share of its way, from the lower left over the top to the right."""
    turn = math.pi * (1.15 - 1.3 * share)
    x, y = 15.5 + 6.0 * math.cos(turn), 10.5 - 4.5 * math.sin(turn)
    strength = math.sin(math.pi * share)
    image = still.copy()
    for px in range(32):
        for py in range(ORB_BOTTOM):
            pixel = still.getpixel((px, py))
            if pixel[:3] not in GREYS or not pixel[3] or pixel[:3] == GREYS[0]:
                continue
            near = 1 - math.hypot(px - x, (py - y) * 1.2) / 6.0
            steps = 0 if near <= 0 else round(3 * near * strength)
            image.putpixel((px, py), GREYS[min(GREYS.index(pixel[:3]) + steps, len(GREYS) - 1)] + (255,))
    return image


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    args = parser.parse_args()
    sheet = dmi.Dmi.from_file(SHEET)
    state = next(s for s in sheet.states if s.name == "beacon")
    still = state.frames[0].convert("RGBA")
    state.frames = [still] + [lit(still, n / FRAMES) for n in range(1, FRAMES)]
    state.delays = [REST] + [STEP] * (FRAMES - 1)
    sheet.to_file(SHEET)
    if args.preview:
        page = Image.new("RGB", (len(state.frames) * 32, 32), (90, 110, 80))
        for n, frame in enumerate(state.frames):
            page.paste(frame, (n * 32, 0), frame)
        page.resize((page.width * 4, 128), Image.NEAREST).save(args.preview)


if __name__ == "__main__":
    main()
