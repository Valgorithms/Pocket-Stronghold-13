"""Draws dwarfs/icons/effects/motion.dmi: what flies about when a big thing moves.

- leaves_apple, leaves_pine, leaves_towercap: leaves, needles or spores that flutter down from
  a tree's crown under the axe.
- fall_dust: the dust a trunk raises along its length, soft and gone in a second.

Run from the repository root:
    python3 tools/sprites/create_motion_effects.py [--preview preview.png]
"""

import argparse
import math
import os
import random
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

OUTPUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "effects", "motion.dmi")
SIZE = 96
LEAVES = {
    "apple": ((52, 152, 74), (31, 106, 83), (94, 200, 80)),
    "pine": ((31, 120, 74), (24, 84, 62), (40, 142, 84)),
    "towercap": ((214, 206, 196), (188, 176, 168), (232, 228, 222)),
}
DUST = ((168, 152, 126), (146, 130, 106))
LEAF_FRAMES, DUST_FRAMES = 14, 9


def leaves(kind, seed):
    rng = random.Random(seed)
    made = [(rng.uniform(22, 74), rng.uniform(34, 78), rng.uniform(0, 4), rng.uniform(4.5, 6.5),
             rng.uniform(0, math.tau), rng.choice(LEAVES[kind])) for _ in range(22)]
    for number in range(LEAF_FRAMES):
        image = Image.new("RGBA", (SIZE, SIZE))
        for x, y, late, speed, turn, colour in made:
            age = number - late
            low = 3 + (x * 7) % 9
            if age < 0 or number > LEAF_FRAMES - 3 and (x * 13) % 3 < number - LEAF_FRAMES + 3:
                continue
            high = max(low, y - age * speed)
            falling = high > low
            at = round(x + (3 * math.sin(turn + age * 0.9) if falling else 3 * math.sin(turn + (y - low) / speed * 0.9)))
            row = SIZE - 1 - round(high)
            image.putpixel((at, row), colour + (255,))
            image.putpixel((at + 1, row), colour + (255,))
            # It turns over as it falls: flat, then on edge.
            if falling and math.sin(turn + age * 1.7) > 0:
                image.putpixel((at + 1, row - 1), colour + (255,))
        yield image


def dust(seed):
    rng = random.Random(seed)
    puffs = [(6 + i * 7 + rng.uniform(-2, 2), rng.uniform(1, 5), rng.uniform(3.0, 5.5), rng.uniform(0, 1.5),
              rng.choice(DUST)) for i in range(13)]
    for number in range(DUST_FRAMES):
        image = Image.new("RGBA", (SIZE, SIZE))
        for x, y, size, late, colour in puffs:
            age = number - late
            if age < 0:
                continue
            share = age / (DUST_FRAMES - late)
            across = size * (0.5 + 1.1 * math.sqrt(share))
            strength = int(105 * (1 - share) ** 1.3)
            rise = y + 7 * math.sqrt(share)
            for px in range(int(x - across), int(x + across) + 2):
                for up in range(max(0, int(rise - across * 0.7)), int(rise + across * 0.7) + 2):
                    away = math.hypot((px - x) / across, (up - rise) / (across * 0.7))
                    if away <= 1 and 0 <= px < SIZE and strength > 6:
                        old = image.getpixel((px, SIZE - 1 - up))[3]
                        new = strength if away < 0.65 else strength * 3 // 5
                        if new > old:
                            image.putpixel((px, SIZE - 1 - up), colour + (new,))
        yield image


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    args = parser.parse_args()
    sheet = dmi.Dmi(SIZE, SIZE)
    for i, kind in enumerate(LEAVES):
        state = sheet.state("leaves_" + kind, loop=1)
        for image in leaves(kind, 5 + i):
            state.frame(image, delay=1.5)
    state = sheet.state("fall_dust", loop=1)
    for image in dust(9):
        state.frame(image, delay=1.2)
    sheet.to_file(OUTPUT)
    if args.preview:
        page = Image.new("RGB", (LEAF_FRAMES * SIZE, 4 * SIZE), (70, 92, 60))
        for y, state in enumerate(sheet.states):
            for x, frame in enumerate(state.frames):
                page.paste(frame, (x * SIZE, y * SIZE), frame)
        page.save(args.preview)


if __name__ == "__main__":
    main()
