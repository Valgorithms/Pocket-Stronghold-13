"""Draws the rain and snow in dwarfs/icons/effects/weather.dmi (dwarfs/code/modules/fortress/weather_view.dm).

- drop and flake: one drop of rain and one flake of snow, which the game's own window lets fall as particles.
- foul_drop: a drop of the foul rain of evil land, thicker and pale, which takes the colour of its kind.
- rain-X-Y, snow-X-Y and foul-X-Y: one tile of a sheet of falling rain or snow SHEET tiles wide and high (X and Y
  from 0, from its bottom left), for the page that shows the game in a browser. A tile shows the part
  it stands on, so the drops run on from tile to tile.

Everything is thin, pale and see-through, and fades in and out as it falls, so nothing flickers.

Run from the repository root:
    python3 tools/sprites/create_weather.py
"""

import math
import os
import random
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

TARGET = os.path.join(HERE, "..", "..", "dwarfs", "icons", "effects", "weather.dmi")
TILE = 32
# As WEATHER_SHEET in dwarfs/code/modules/fortress/weather_view.dm.
SHEET = 4
SIZE = TILE * SHEET

RAIN = (178, 203, 224)
SNOW = (252, 253, 255)
SNOW_SHADE = (138, 156, 180)
# The pixels of a drop, from its top: (across, down, how much of its strength), and a colour of its own if it has one.
DROP = [(0 if down < 5 else -1, down, 0.35 + 0.065 * down) for down in range(10)]
# As long, but two pixels wide at its lower end.
FOUL = (232, 232, 228)
FOUL_DROP = [(0, down, 0.3 + 0.07 * down) for down in range(10)] + [(1, down, 0.2 + 0.08 * down) for down in range(5, 10)]
# The shade under a flake lets it show against the snow that lies.
FLAKE = [(0, 0, 1), (1, 0, 0.9), (0, 1, 0.9), (1, 1, 0.8), (2, 1, 0.45, SNOW_SHADE), (1, 2, 0.45, SNOW_SHADE), (0, 2, 0.3, SNOW_SHADE)]


def put(pixels, x, y, colour, alpha):
    height, width = pixels.shape[:2]
    x, y = round(x) % width, round(y) % height
    if alpha > pixels[y, x, 3]:
        pixels[y, x] = (*colour, round(alpha))


def one(shape, colour, alpha):
    pixels = np.zeros((TILE, TILE, 4), np.uint8)
    for across, down, share, *own in shape:
        put(pixels, 15 + across, 11 + down, own[0] if own else colour, alpha * share)
    return Image.fromarray(pixels)


def falling(shape, colour, alpha, count, frames, way, sway, seed):
    """The sheet's frames. Each drop falls once a round, from a place and a moment of its own."""
    rng = random.Random(seed)
    drops = [(rng.uniform(0, SIZE), rng.uniform(0, SIZE), rng.randrange(frames), rng.uniform(0, math.tau), rng.uniform(0.7, 1))
             for _ in range(count)]
    sheets = []
    for number in range(frames):
        pixels = np.zeros((SIZE, SIZE, 4), np.uint8)
        for x, y, start, turn, strength in drops:
            age = (number + start) % frames
            seen = min(1, (age + 1) / (frames * 0.25), (frames - age) / (frames * 0.25))
            here_x = x + way[0] * age + sway * math.sin(turn + math.tau * age / frames)
            for across, down, share, *own in shape:
                put(pixels, here_x + across, y + way[1] * age + down, own[0] if own else colour, alpha * share * strength * seen)
        sheets.append(pixels)
    return sheets


def main():
    icon = dmi.Dmi(TILE, TILE)
    for name, shape, colour in (("drop", DROP, RAIN), ("flake", FLAKE, SNOW), ("foul_drop", FOUL_DROP, FOUL)):
        icon.state(name).frame(one(shape, colour, 255))
    for name, sheets, delay in (("rain", falling(DROP, RAIN, 120, 26, 8, (-2, 22), 0, 5), 1),
                                ("snow", falling(FLAKE, SNOW, 190, 34, 24, (0, 5), 5, 9), 1.5),
                                ("foul", falling(FOUL_DROP, FOUL, 100, 34, 10, (-1, 15), 0, 7), 1)):
        for x in range(SHEET):
            for y in range(SHEET):
                state = icon.state(f"{name}-{x}-{y}")
                top = SIZE - TILE * (y + 1)
                for pixels in sheets:
                    state.frame(Image.fromarray(pixels[top:top + TILE, TILE * x:TILE * (x + 1)]), delay=delay)
    icon.to_file(TARGET)


if __name__ == "__main__":
    main()
