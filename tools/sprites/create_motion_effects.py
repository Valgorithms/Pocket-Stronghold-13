"""Draws dwarfs/icons/effects/motion.dmi: what flies about when a big thing moves.

- leaves_apple, leaves_pine, leaves_towercap: leaves, needles or spores that flutter down from
  a tree's crown under the axe.
- fall_dust: the dust a trunk raises along its length, soft and gone in a second.
- build_dust: a low puff to both sides of something set down on the middle tile.
- dig_dust: the puff and the chips where the rock of the middle tile breaks.
- clods: what a shovel turns over in a compost bin on the middle tile, in greys, so that the game can colour it. Loops.
- fire_breath: flames out of a dragon's jaws, one way for each way it faces. They come from the
  place MOUTHS has, and only once it has drawn breath (dragon_breath in dragon.dmi).

Run from the repository root:
    python3 tools/sprites/create_motion_effects.py [--preview preview.png]
"""

import argparse
import math
import os
import random
import sys

from PIL import Image, ImageOps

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
ROCK_DUST = ((150, 144, 138), (128, 122, 118))
CHIPS = ((122, 118, 116), (96, 92, 92), (150, 146, 142))
LEAF_FRAMES, DUST_FRAMES, PUFF_FRAMES, CLOD_FRAMES = 14, 9, 8, 10
# How far above the bottom of the tile the front boards of a compost bin end.
COMPOST = 18
# Fire from the hottest to where it goes out, each from that much heat on, and the smoke it leaves.
FIRE = ((1.25, (255, 232, 160, 245)), (0.8, (250, 184, 84, 240)), (0.48, (230, 126, 54, 235)), (0.26, (184, 78, 46, 215)))
SMOKE = (112, 100, 96)
BREATH_FRAMES, DRAWN_IN, BLOWN = 16, 4, 6
# Where the jaws are, counted from the top left, and which way they blow. West is east the other way round.
MOUTHS = {"south": ((48, 12), (0, 1)), "north": ((48, 92), (0, -1)), "east": ((8, 34), (0.93, 0.36))}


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


def billow(puffs, frames, density=150):
    """Puffs of dust that spread, rise and thin out. A puff: x, height, size, first frame,
    colour and how far it drifts aside."""
    for number in range(frames):
        image = Image.new("RGBA", (SIZE, SIZE))
        for x, y, size, late, colour, drift in puffs:
            age = number - late
            if age < 0:
                continue
            share = age / (frames - late)
            across = size * (0.5 + 1.1 * math.sqrt(share))
            strength = int(density * (1 - share) ** 1.3)
            rise = y + 7 * math.sqrt(share)
            middle = x + drift * math.sqrt(share)
            for px in range(int(middle - across), int(middle + across) + 2):
                for up in range(max(0, int(rise - across * 0.7)), int(rise + across * 0.7) + 2):
                    away = math.hypot((px - middle) / across, (up - rise) / (across * 0.7))
                    if away <= 1 and 0 <= px < SIZE and strength > 6:
                        old = image.getpixel((px, SIZE - 1 - up))[3]
                        new = strength if away < 0.65 else strength * 3 // 5
                        if new > old:
                            image.putpixel((px, SIZE - 1 - up), colour + (new,))
        yield image


def dust(seed):
    rng = random.Random(seed)
    puffs = [(6 + i * 7 + rng.uniform(-2, 2), rng.uniform(1, 5), rng.uniform(3.0, 5.5), rng.uniform(0, 1.5),
              rng.choice(DUST), 0) for i in range(13)]
    return billow(puffs, DUST_FRAMES, 105)


def build_dust(seed):
    rng = random.Random(seed)
    puffs = [(48 + side * (4 + 5 * i), rng.uniform(1, 3), rng.uniform(3.0, 4.5), rng.uniform(0, 1),
              rng.choice(DUST), side * rng.uniform(4, 8)) for side in (-1, 1) for i in range(3)]
    return billow(puffs, PUFF_FRAMES)


def dig_dust(seed):
    rng = random.Random(seed)
    puffs = [(rng.uniform(36, 60), rng.uniform(4, 20), rng.uniform(4.0, 6.5), rng.uniform(0, 1.2),
              rng.choice(ROCK_DUST), rng.uniform(-5, 5)) for _ in range(8)]
    chips = [(rng.uniform(40, 56), rng.uniform(8, 20), rng.uniform(-2.6, 2.6), rng.uniform(1.5, 4.0),
              rng.uniform(0, 7), rng.choice(CHIPS), rng.random() < 0.5) for _ in range(9)]
    for number, image in enumerate(billow(puffs, PUFF_FRAMES, 135)):
        for x, y, aside, up, ground, colour, big in chips:
            high = max(ground, y + up * number - 1.3 * number * number)
            across = x + aside * min(number, 4)
            if number == PUFF_FRAMES - 1 and not big:
                continue
            for ox, oy in ((0, 0), (1, 0), (0, 1), (1, 1)) if big else ((0, 0),):
                at = (round(across) + ox, SIZE - 1 - round(high) - oy)
                shade = colour if oy or not big else tuple(c * 3 // 4 for c in colour)
                image.putpixel(at, shade + (255 if number < PUFF_FRAMES - 1 else 130,))
        yield image


def clods(seed):
    """Lumps that hop up out of the bin and fall back in, one after the other."""
    rng = random.Random(seed)
    lumps = [(rng.uniform(39, 56), rng.uniform(-2.5, 2.5), rng.uniform(5, 9), i * CLOD_FRAMES / 9, rng.choice((150, 185, 215)), rng.random() < 0.6) for i in range(9)]
    for number in range(CLOD_FRAMES):
        image = Image.new("RGBA", (SIZE, SIZE))
        for x, aside, high, start, light, big in lumps:
            share = ((number - start) % CLOD_FRAMES) / 6
            if share > 1:
                continue
            for ox, oy in ((0, 0), (1, 0), (0, 1), (1, 1)) if big else ((0, 0), (1, 0)):
                shade = light if oy else light * 3 // 4
                image.putpixel((round(x + aside * share) + ox, SIZE - 1 - round(COMPOST + high * 4 * share * (1 - share)) - oy), (shade, shade, shade, 255))
        yield image


def fire_breath(facing, seed):
    """Flames that roll out of the jaws, swell on their way and end as smoke."""
    rng = random.Random(seed)
    (x, y), (ahead, down) = MOUTHS[facing]
    puffs = [(DRAWN_IN + i * BLOWN / 34, rng.uniform(9, 13), rng.uniform(-0.3, 0.3), rng.uniform(4.6, 6.4), rng.uniform(7, 12)) for i in range(34)]
    for number in range(BREATH_FRAMES):
        heat, smoke = [[0.0] * SIZE for _ in range(SIZE)], [[0.0] * SIZE for _ in range(SIZE)]
        for start, speed, aside, life, size in puffs:
            age = number - start
            if not 0 <= age < life:
                continue
            share = age / life
            far = speed * life * (1 - (1 - share) ** 1.7)
            across = size * (0.35 + 0.65 * math.sqrt(share))
            cx = x + (ahead - aside * down) * far
            cy = y + (down + aside * ahead) * far - 10 * share * share
            for py in range(max(0, int(cy - 2 * across)), min(SIZE, int(cy + 2 * across) + 1)):
                for px in range(max(0, int(cx - 2 * across)), min(SIZE, int(cx + 2 * across) + 1)):
                    near = math.exp(-2.2 * ((px - cx) ** 2 + (py - cy) ** 2) / across ** 2)
                    heat[py][px] += near * (1 - share ** 1.4)
                    smoke[py][px] += near * max(0.0, share - 0.55) * 2
        image = Image.new("RGBA", (SIZE, SIZE))
        for py in range(SIZE):
            for px in range(SIZE):
                tone = next((colour for least, colour in FIRE if heat[py][px] >= least), None)
                if not tone and smoke[py][px] > 0.22:
                    tone = SMOKE + (90 if smoke[py][px] < 0.45 else 130,)
                if tone:
                    image.putpixel((px, py), tone)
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
    for name, frames in (("build_dust", build_dust(4)), ("dig_dust", dig_dust(12))):
        state = sheet.state(name, loop=1)
        for image in frames:
            state.frame(image, delay=1.2)
    state = sheet.state("clods")
    for image in clods(3):
        state.frame(image, delay=1)
    state = sheet.state("fire_breath", dirs=4, loop=1)
    for south, north, east in zip(*(fire_breath(facing, 21) for facing in ("south", "north", "east"))):
        state.frames += [south, north, east, ImageOps.mirror(east)]
        state.delays.append(1)
    sheet.to_file(OUTPUT)
    if args.preview:
        page = Image.new("RGB", (BREATH_FRAMES * SIZE, 10 * SIZE), (70, 92, 60))
        for y in range(3):
            for x, frame in enumerate(state.frames[y::4]):
                page.paste(frame, (x * SIZE, (7 + y) * SIZE), frame)
        for y, state in enumerate(sheet.states[:7]):
            for x, frame in enumerate(state.frames):
                page.paste(frame, (x * SIZE, y * SIZE), frame)
        page.save(args.preview)


if __name__ == "__main__":
    main()
