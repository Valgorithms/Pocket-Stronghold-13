"""Makes the water and the magma move: adds the later frames to the pictures in
dwarfs/icons/turf/water.dmi and dwarfs/icons/turf/lava.dmi. The first frame of every state is
the still picture and is kept, so the script can be run again after redrawing one.

- water-N: glints come up, drift and go out, and along a bank the shallows lap.
- water-255-X-Y, lava-255-X-Y: open water and magma as one sheet SHEET tiles wide and high (X
  and Y from 0, from its bottom left), so that a lake doesn't glint in rows. The turf picks its
  tile by where it stands.
- lava-N: the crust creeps, a shade at a time, and bubbles rise and burst.
- dwarfs/icons/effects/liquid.dmi, water-N and lava-N: a puddle of loose water or magma on a floor, joined
  to the sides N says (0 to 14), with a ragged edge. In the middle of a flood the open sheet is shown.
- liquid.dmi, wade-N: the water in front of somebody who stands in it, up to the knees, the belt or the chest.

Everything is slow and close to the colour under it: nothing here may flash.

Run from the repository root:
    python3 tools/sprites/create_liquids.py [--preview preview.png]
"""

import argparse
import math
import os
import random
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402
from create_winter import SHALLOWS, noise  # noqa: E402

SIZE = 32
TURFS = os.path.join(HERE, "..", "..", "dwarfs", "icons", "turf")
WATER = os.path.join(TURFS, "water.dmi")
LAVA = os.path.join(TURFS, "lava.dmi")
PUDDLES = os.path.join(HERE, "..", "..", "dwarfs", "icons", "effects", "liquid.dmi")

# As LIQUID_SHEET in dwarfs/code/turfs/open.dm.
SHEET = 4
FRAMES = 12
WATER_DELAY = 4
LAVA_DELAY = 6

DEEPS = {(19, 56, 93), (16, 53, 91), (24, 61, 99), (30, 67, 105)}
# From the dark crust to the brightest vein.
HEAT = [(195, 50, 34), (225, 60, 35), (255, 106, 31), (255, 146, 56), (255, 182, 94)]
# How much a glint lightens the water: its ends, its middle, and a lap along the bank.
GLINT_END, GLINT_MIDDLE, LAP = (4, 7, 8), (9, 14, 16), (6, 8, 8)


def pixels_of(image):
    return np.array(image.convert("RGBA"))


def lighten(pixels, x, y, by):
    for i in range(3):
        pixels[y, x, i] = min(255, int(pixels[y, x, i]) + by[i])


def is_in(pixels, colours):
    found = np.zeros(pixels.shape[:2], bool)
    for colour in colours:
        found |= (pixels[:, :, :3] == colour).all(axis=2)
    return found


# ---- water ----------------------------------------------------------------------------------


def glints(count, size, seed, inside):
    rng = random.Random(seed)
    made = []
    for _ in range(count):
        x = rng.uniform(4, 27) if inside else rng.uniform(0, size)
        y = rng.randint(3, 28) if inside else rng.randrange(size)
        made.append((x, y, rng.randint(3, 6), rng.randrange(FRAMES), rng.randint(7, 10), rng.choice((-1, 1))))
    return made


def draw_glints(pixels, wet, made, number):
    size = pixels.shape[0]
    for x, y, reach, start, life, way in made:
        age = (number - start) % FRAMES
        if age > life:
            continue
        half = reach * math.sin(math.pi * age / life)
        if half < 0.75:
            continue
        middle = x + way * (age - life / 2) * 0.4
        for px in range(math.floor(middle - half), math.ceil(middle + half) + 1):
            away = abs(px - middle)
            if away > half:
                continue
            for row, by in ((0, GLINT_MIDDLE if away < half * 0.55 and half > 2 else GLINT_END),
                            (1, GLINT_END if away < half - 2 else None)):
                at = (y + row) % size, px % size
                if by and wet[at]:
                    lighten(pixels, at[1], at[0], by)


def lap(pixels, still, shallow, number):
    """A paler line that runs in over the shallows to the bank, broken up in lumps."""
    dry = ~(shallow | is_in(still, DEEPS))
    if not dry.any():
        return
    ys, xs = np.nonzero(dry)
    lumps = noise(SIZE, 4, 31)
    front = 6.5 - number * 0.75
    if front < 0:
        return
    for y, x in zip(*np.nonzero(shallow)):
        away = np.hypot(xs - x, ys - y).min()
        if abs(away - front) < 0.7 and lumps[y, x] > 0.3:
            lighten(pixels, x, y, LAP)


def move_water(sheet):
    for state in [s for s in sheet.states if s.name.startswith("water-") and s.name.count("-") == 1]:
        still = pixels_of(state.frames[0])
        shallow = is_in(still, SHALLOWS)
        wet = shallow | is_in(still, DEEPS)
        made = glints(3, SIZE, int(state.name.split("-")[1]) + 3, True)
        frames = [state.frames[0]]
        for number in range(1, FRAMES):
            pixels = still.copy()
            draw_glints(pixels, wet, made, number)
            lap(pixels, still, shallow, number)
            frames.append(Image.fromarray(pixels))
        set_frames(state, frames, WATER_DELAY)
    open_water = pixels_of(sheet.get_state("water-255").frames[0])
    size = SHEET * SIZE
    wide = np.tile(open_water, (SHEET, SHEET, 1))
    made = glints(5 * SHEET * SHEET, size, 77, False)
    frames = []
    for number in range(FRAMES):
        pixels = wide.copy()
        draw_glints(pixels, np.ones((size, size), bool), made, number)
        frames.append(pixels)
    cut_sheet(sheet, "water-255", frames, WATER_DELAY)


# ---- magma ----------------------------------------------------------------------------------


def heat_of(pixels):
    """Every pixel's place in HEAT, -1 where it is no magma."""
    found = np.full(pixels.shape[:2], -1)
    for i, colour in enumerate(HEAT):
        found[(pixels[:, :, :3] == colour).all(axis=2)] = i
    return found


def smooth(level):
    """The heat with soft edges between the shades, and still the same picture when rounded."""
    known = level >= 0
    total, weight = np.zeros(level.shape), np.zeros(level.shape)
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            share = math.exp(-(dx * dx + dy * dy) / 3)
            there = np.roll(known, (dy, dx), (0, 1))
            total += np.where(there, np.roll(level, (dy, dx), (0, 1)), 0) * share
            weight += there * share
    soft = total / np.maximum(weight, 1e-6)
    return np.clip(soft, level - 0.42, level + 0.42)


def creep(still, open_still, turn, number, bubbles=()):
    """The magma of one frame: each spot warms and cools by under one shade, at its own time.
    Where the picture is that of open magma it moves as open magma does, so tiles join."""
    level, open_level = heat_of(still), heat_of(open_still)
    known = level >= 0
    swing = np.sin(math.tau * (number / FRAMES + turn)) - np.sin(math.tau * turn)
    soft = np.where(level == open_level, smooth(open_level), smooth(level))
    warm = np.clip(np.rint(soft + 0.42 * swing), 0, len(HEAT) - 1).astype(int)
    size = still.shape[0]
    for x, y, start in bubbles:
        age = (number - start) % FRAMES
        if age > 6:
            continue
        # It swells, stands a moment and bursts into a ring that closes again.
        across = (0.8, 1.5, 2.3, 2.6, 2.6, 3.2, 2.0)[age]
        for dy in range(-4, 5):
            for dx in range(-4, 5):
                away = math.hypot(dx, dy)
                at = (y + dy) % size, (x + dx) % size
                if away > across or not known[at]:
                    continue
                if age < 5:
                    warm[at] = 3 if away < across - 1 or dx - dy < -1 else 2
                elif away > across - 1.2:
                    warm[at] = min(4, warm[at] + 1)
    pixels = still.copy()
    for i, colour in enumerate(HEAT):
        pixels[known & (warm == i), :3] = colour
    return pixels


def move_lava(sheet):
    turn = noise(SIZE, 8, 5) * 1.6
    open_still = pixels_of(sheet.get_state("lava-255").frames[0])
    for state in [s for s in sheet.states if s.name.count("-") == 1]:
        still = pixels_of(state.frames[0])
        frames = [state.frames[0]] + [Image.fromarray(creep(still, open_still, turn, n)) for n in range(1, FRAMES)]
        set_frames(state, frames, LAVA_DELAY)
    size = SHEET * SIZE
    wide, turn = np.tile(open_still, (SHEET, SHEET, 1)), np.tile(turn, (SHEET, SHEET))
    rng = random.Random(4)
    bubbles = [(rng.randrange(size), rng.randrange(size), rng.randrange(FRAMES)) for _ in range(13)]
    cut_sheet(sheet, "lava-255", [creep(wide, wide, turn, n, bubbles) for n in range(FRAMES)], LAVA_DELAY)


# ---- puddles --------------------------------------------------------------------------------


def puddle_shape(joined):
    """How far inside the edge of a puddle each pixel is, below 0 outside it."""
    ys, xs = np.mgrid[0:SIZE, 0:SIZE] + 0.5
    # Beyond a side it joins the puddle goes on; elsewhere it ends 3 pixels before the tile does.
    left, right = (-20 if joined & 8 else 3), (52 if joined & 4 else 29)
    top, bottom = (-20 if joined & 1 else 3), (52 if joined & 2 else 29)
    corner = 8
    dx = np.maximum(np.maximum(left + corner - xs, xs - (right - corner)), 0)
    dy = np.maximum(np.maximum(top + corner - ys, ys - (bottom - corner)), 0)
    inside = corner - np.hypot(dx, dy)
    ragged = (noise(SIZE, 4, 12) - 0.5) * 3.2
    # Where it runs on into the next tile the edge has to meet that one's.
    rim = np.minimum(np.minimum(xs, SIZE - xs), np.minimum(ys, SIZE - ys))
    return inside + ragged * np.clip(rim / 4, 0, 1)


def draw_puddles(water, lava):
    sheet = dmi.Dmi(SIZE, SIZE)
    for kind, source, delay, edge in (("water", water, WATER_DELAY, (10, 16, 18)), ("lava", lava, LAVA_DELAY, (-28, -16, -8))):
        for joined in range(15):
            shape = puddle_shape(joined)
            frames = []
            for frame in source.get_state(f"{kind}-255-1-1").frames:
                pixels = pixels_of(frame).astype(int)
                rim = (shape >= 0) & (shape < 1.6)
                pixels[rim, :3] = np.clip(pixels[rim, :3] + edge, 0, 255)
                pixels[shape < 0] = 0
                frames.append(Image.fromarray(pixels.astype(np.uint8)))
            set_frames(sheet.state(f"{kind}-{joined}"), frames, delay)
    return sheet


def draw_wading(sheet, water):
    """The water in front of somebody: a low mound with a paler top edge, clearer the shallower it is."""
    open_water = pixels_of(water.get_state("water-255-1-1").frames[0])
    ys, xs = np.mgrid[0:SIZE, 0:SIZE] + 0.5
    for number, (up_to, alpha) in enumerate(((6, 150), (11, 185), (17, 215)), 1):
        # Rounded at the shoulders and at the foot, where it goes over into the water around it.
        across = np.abs(xs - SIZE / 2) / 13
        top = SIZE - up_to + 3 * across ** 3
        foot = SIZE - 2 * across ** 3
        inside = (across <= 1) & (ys > top) & (ys < foot)
        pixels = open_water.copy()
        rim = inside & (ys < top + 1)
        pixels[rim, :3] = np.clip(pixels[rim, :3].astype(int) + (16, 26, 30), 0, 255)
        pixels[:, :, 3] = np.where(inside, np.where(across > 0.85, alpha * 0.6, alpha), 0)
        sheet.state(f"wade-{number}").frames = [Image.fromarray(pixels)]


# ---- both -----------------------------------------------------------------------------------


def set_frames(state, frames, delay):
    state.frames = frames
    state.delays = [delay] * len(frames)


def cut_sheet(sheet, name, frames, delay):
    sheet.states = [s for s in sheet.states if not s.name.startswith(name + "-")]
    for x in range(SHEET):
        for y in range(SHEET):
            state = sheet.state(f"{name}-{x}-{y}")
            top = (SHEET - 1 - y) * SIZE
            set_frames(state, [Image.fromarray(f[top:top + SIZE, x * SIZE:(x + 1) * SIZE]) for f in frames], delay)


def preview(water, lava, path):
    """Three moments of a pool of each, for a look at the art."""
    shots = []
    for sheet, name in ((water, "water"), (lava, "lava")):
        for number in (0, 4, 8):
            shot = Image.new("RGBA", (6 * SIZE, 5 * SIZE))
            for x in range(6):
                for y in range(5):
                    shape = sum(bit for bit, inside in ((1, y < 4), (2, y > 0), (4, x < 5), (8, x > 0)) if inside)
                    for bit, both in ((16, 5), (32, 6), (64, 10), (128, 9)):
                        shape |= bit if shape & both == both else 0
                    state = f"{name}-{shape}" if shape != 255 else f"{name}-255-{x % SHEET}-{y % SHEET}"
                    shot.paste(sheet.get_state(state).frames[number], (x * SIZE, (4 - y) * SIZE))
            shots.append(shot)
    page = Image.new("RGB", (3 * 6 * SIZE + 16, 2 * 5 * SIZE + 8))
    for i, shot in enumerate(shots):
        page.paste(shot, (i % 3 * (6 * SIZE + 8), i // 3 * (5 * SIZE + 8)))
    page.resize((page.width * 2, page.height * 2), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    args = parser.parse_args()
    water, lava = dmi.Dmi.from_file(WATER), dmi.Dmi.from_file(LAVA)
    move_water(water)
    move_lava(lava)
    water.to_file(WATER)
    lava.to_file(LAVA)
    puddles = draw_puddles(water, lava)
    draw_wading(puddles, water)
    puddles.to_file(PUDDLES)
    if args.preview:
        preview(water, lava, args.preview)


if __name__ == "__main__":
    main()
