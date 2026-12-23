"""Draws winter over the surface: the ice in dwarfs/icons/turf/water.dmi and the snowy grass in
dwarfs/icons/turf/grass.dmi, from the water and grass states in the same files.

- ice-X-Y: one tile of a sheet of ice SHEET tiles wide and high (X and Y from 0, from its
  bottom left). The turf picks its tile by where it stands, so cracks run on from tile to tile.
- drift-N: the snow blown up against the banks, over the ice; N is the water-N it goes with.
- snow-N: grass-N under snow, its earth edge a low bank of snow.
- snow-255-V: open ground with some grass, a hollow or a few specks in it, V from 0. The turf
  picks one by a rule that never repeats across the map, and most ground is plain snow-255.

The water and grass states are kept as they are.

Run from the repository root:
    python3 tools/sprites/create_winter.py [--preview preview.png]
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

SIZE = 32
TURFS = os.path.join(HERE, "..", "..", "dwarfs", "icons", "turf")
WATER = os.path.join(TURFS, "water.dmi")
GRASS = os.path.join(TURFS, "grass.dmi")

# As ICE_SHEET and SNOW_PICTURES in dwarfs/code/modules/fortress/calendar.dm.
ICE_SHEET = 8
SNOW_PICTURES = 24

ICE = (150, 190, 212)
ICE_LIGHT = (164, 202, 221)
ICE_CLEAR = (131, 174, 201)
FROST = (188, 218, 231)
CRACK = (226, 241, 247)
CRACK_SHADE = (100, 146, 178)
SNOW = (224, 231, 238)
SNOW_SHADE = (209, 219, 229)
SNOW_DEEP = (188, 202, 217)
BLADES = ((78, 118, 36), (93, 138, 49), (120, 150, 84))

# The band of shallow water along a bank, which the drifts take the shape of.
SHALLOWS = {(26, 81, 113), (31, 86, 119), (17, 72, 105), (20, 75, 107)}


def noise(size, cell, seed):
    """Smooth noise from 0 to 1 that repeats every size pixels, in lumps about cell across."""
    rng = np.random.default_rng(seed)
    count = size // cell
    points = rng.random((count, count))
    place = np.arange(size) / cell
    low = place.astype(int)
    part = place - low
    part = part * part * (3 - 2 * part)
    high = (low + 1) % count
    rows = points[low] * (1 - part)[:, None] + points[high] * part[:, None]
    return rows[:, low] * (1 - part) + rows[:, high] * part


def rough_noise(size, cell, seed):
    return noise(size, cell, seed) * 0.65 + noise(size, max(2, cell // 4), seed + 1) * 0.35


def crack(sheet, rng, x, y, way, length, depth=0):
    """A crack wandering from (x, y), with side cracks: a white line shaded on its lower side."""
    size = sheet.shape[0]
    line = []
    turn = way
    for step in range(length):
        line.append((int(x) % size, int(y) % size))
        if step % 5 == 4:
            # Jagged, but never far from the way it set out.
            turn = way + rng.uniform(-0.6, 0.6)
        x += math.cos(turn)
        y += math.sin(turn)
        if depth < 2 and step > 4 and rng.random() < 0.06:
            aside = rng.choice((-1, 1)) * rng.uniform(0.6, 1.1)
            crack(sheet, rng, x, y, way + aside, int(length * rng.uniform(0.25, 0.5)), depth + 1)
    for px, py in line:
        below = (py + 1) % size
        if tuple(sheet[below, px]) != CRACK:
            sheet[below, px] = CRACK_SHADE
    for px, py in line:
        sheet[py, px] = CRACK


def ice_sheet():
    size = ICE_SHEET * SIZE
    sheet = np.zeros((size, size, 3), np.uint8)
    lumps = rough_noise(size, 32, 11)
    sheet[:] = ICE
    sheet[lumps > 0.58] = ICE_LIGHT
    sheet[lumps < 0.36] = ICE_CLEAR
    frost = rough_noise(size, 16, 23)
    sheet[frost > 0.73] = FROST
    rng = random.Random(7)
    # Short slanting glints, as on glass.
    for _ in range(ICE_SHEET * ICE_SHEET):
        x, y, length = rng.randrange(size), rng.randrange(size), rng.randint(3, 8)
        for i in range(length):
            sheet[(y - i) % size, (x + i) % size] = FROST
    for _ in range(ICE_SHEET * ICE_SHEET // 5):
        crack(sheet, rng, rng.randrange(size), rng.randrange(size), rng.uniform(0, math.tau), rng.randint(28, 64))
    return sheet


def drift(water):
    """Snow where the shallows of this water state are, reaching a little further out in lumps."""
    pixels = np.array(water.convert("RGBA"))[:, :, :3]
    shallow = np.zeros((SIZE, SIZE), bool)
    bank = np.zeros((SIZE, SIZE), bool)
    for y in range(SIZE):
        for x in range(SIZE):
            colour = tuple(int(c) for c in pixels[y, x])
            shallow[y, x] = colour in SHALLOWS
            bank[y, x] = abs(colour[2] - colour[0]) < 10
    image = Image.new("RGBA", (SIZE, SIZE))
    if not shallow.any():
        return image
    lumps = noise(SIZE, 4, 5)
    ys, xs = np.nonzero(bank)
    for y in range(SIZE):
        for x in range(SIZE):
            if bank[y, x]:
                image.putpixel((x, y), SNOW_DEEP + (255,))
                continue
            away = np.hypot(xs - x, ys - y).min() if len(xs) else 99
            reach = 2.5 + 5 * lumps[y, x]
            if away <= reach:
                colour = SNOW if away <= reach - 1.5 else SNOW_SHADE
                image.putpixel((x, y), colour + (255,))
            elif away <= reach + 1:
                image.putpixel((x, y), ICE_CLEAR + (255,))
    return image


def snowy(grass):
    """Grass under an even fall of snow. The earth round it is the snow's own edge."""
    pixels = np.array(grass.convert("RGBA"))
    earth = pixels[:, :, 0] > pixels[:, :, 1]
    result = pixels.copy()
    result[:, :, :3] = SNOW
    result[earth, :3] = SNOW_SHADE
    result[earth & (pixels[:, :, 0] <= 90), :3] = SNOW_DEEP
    return Image.fromarray(result)


def grass_tuft(image, rng):
    """A few blades of grass standing out of the snow, with its shade at their feet."""
    x, y = rng.randint(8, SIZE - 9), rng.randint(10, SIZE - 5)
    for _ in range(rng.randint(3, 7)):
        foot, height, lean = x + rng.randint(-5, 5), rng.randint(2, 5), rng.choice((-1, 0, 0, 1))
        base = y + rng.randint(-1, 2)
        image.putpixel((foot, base + 1), SNOW_DEEP + (255,))
        for up in range(height):
            colour = BLADES[min(2, up * 3 // height)]
            image.putpixel((foot + (lean if up > height // 2 else 0), base - up), colour + (255,))


def hollow(image, rng):
    """A shallow dip in the snow."""
    x, y = rng.uniform(11, SIZE - 11), rng.uniform(9, SIZE - 9)
    wide, high = rng.uniform(5, 10), rng.uniform(2.5, 5)
    ragged = rough_noise(SIZE, 8, rng.randrange(1000))
    for py in range(SIZE):
        for px in range(SIZE):
            if math.hypot((px + 0.5 - x) / wide, (py + 0.5 - y) / high) < 0.6 + 0.4 * ragged[py, px]:
                image.putpixel((px, py), SNOW_SHADE + (255,))


def specks(image, rng):
    for _ in range(rng.randint(2, 5)):
        image.putpixel((rng.randrange(SIZE), rng.randrange(SIZE)), SNOW_SHADE + (255,))


def tiles(sheet, count):
    """The tiles of a sheet of pixels as (x, y, tile), with y counted from the bottom."""
    for y in range(count):
        for x in range(count):
            top = (count - 1 - y) * SIZE
            yield x, y, sheet[top:top + SIZE, x * SIZE:(x + 1) * SIZE]


def states_of(sprites, name):
    return {state.name: state.frames[0] for state in sprites.states if state.name.startswith(name + "-")}


def keep(sprites, name):
    sprites.states = [state for state in sprites.states if state.name.startswith(name + "-")]


def draw_ice(water):
    keep(water, "water")
    for name, picture in states_of(water, "water").items():
        water.state(name.replace("water", "drift")).frame(drift(picture))
    for x, y, tile in tiles(ice_sheet(), ICE_SHEET):
        water.state(f"ice-{x}-{y}").frame(Image.fromarray(tile).convert("RGBA"))


def draw_snow(grass):
    keep(grass, "grass")
    for name, picture in states_of(grass, "grass").items():
        grass.state(name.replace("grass", "snow")).frame(snowy(picture))
    rng = random.Random(31)
    open_ground = states_of(grass, "snow")["snow-255"]
    for number in range(SNOW_PICTURES):
        image = open_ground.copy()
        specks(image, rng)
        if number % 3 == 0:
            grass_tuft(image, rng)
        elif number % 3 == 1:
            hollow(image, rng)
        grass.state(f"snow-255-{number}").frame(image)


def preview(water, grass, path):
    """A frozen pond in snowy grass, as the game lays it out, three times enlarged."""
    plan = [
        "................", "................", "....######......", "...#########....", "..############..",
        "..############..", "..#######..###..", "...######..###..", "....##########..", "......######....",
        "................", "................",
    ]
    ice, snow = states_of(water, "ice"), states_of(grass, "snow")
    drifts = states_of(water, "drift")
    height, width = len(plan), len(plan[0])
    sheet = Image.new("RGBA", (width * SIZE, height * SIZE))
    # As in icon_smoothing.dm: north, south, east, west, then the corners between joined sides.
    sides = ((1, 0, -1), (2, 0, 1), (4, 1, 0), (8, -1, 0))
    corners = ((16, 1, -1, 5), (32, 1, 1, 6), (64, -1, 1, 10), (128, -1, -1, 9))

    def same(row, column, mark):
        return not (0 <= row < height and 0 <= column < width) or plan[row][column] == mark

    for row in range(height):
        for column in range(width):
            mark = plan[row][column]
            joined = sum(bit for bit, dx, dy in sides if same(row + dy, column + dx, mark))
            joined += sum(bit for bit, dx, dy, need in corners
                          if joined & need == need and same(row + dy, column + dx, mark))
            place = (column * SIZE, row * SIZE)
            up = height - 1 - row
            if mark == "#":
                sheet.alpha_composite(ice[f"ice-{column % ICE_SHEET}-{up % ICE_SHEET}"], place)
                sheet.alpha_composite(drifts[f"drift-{joined}"], place)
            else:
                name = f"snow-{joined}"
                number = (column * column * 7 + up * up * 11 + column * up * 13 + column * 5 + up * 3) % 61
                if joined == 255 and number < SNOW_PICTURES:
                    name += f"-{number}"
                sheet.alpha_composite(snow[name].convert("RGBA"), place)
    sheet.resize((sheet.width * 3, sheet.height * 3), Image.Resampling.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    args = parser.parse_args()
    water, grass = dmi.Dmi.from_file(WATER), dmi.Dmi.from_file(GRASS)
    draw_ice(water)
    draw_snow(grass)
    water.to_file(WATER)
    grass.to_file(GRASS)
    if args.preview:
        preview(water, grass, args.preview)


if __name__ == "__main__":
    main()
