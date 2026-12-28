"""Draws the slow life of things that work by themselves, cut from their own standing pictures:

- workshops.dmi: tanning_rack_wet_hide and tanning_rack_dry_hide, a hide that swells a little in the
  draught and, wet, drips; and demijohn_fermenting, bubbles that rise through the glass and lift its
  stopper.
- the lit lanterns, lying about (equipment.dmi), at a belt (belt.dmi) and on a fence
  (fence_decoration.dmi): their light grows and fades by a shade over four seconds. Never let it
  jump: a flickering light can bring on a migraine.

The first frame of each state is its standing picture, so the script can be run again.

Run from the repository root:
    python3 tools/sprites/create_slow_things.py [--preview preview.png]
"""

import argparse
import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")

HIDE_FRAMES, HIDE_DELAY = 16, 2.5
# The columns and rows of the hide that are free of the frame, and the row of its lower edge between the legs.
HIDE_FREE = (8, 21, 7, 23)
# Where drops leave the wet hide, and in which frame. They fall to row GROUND.
DRIPS = ((12, 24, 1), (18, 24, 8), (8, 25, 5))
GROUND = 29
DROP, SPLASH = (222, 196, 190, 235), (222, 196, 190, 130)

BUBBLE_FRAMES, BUBBLE_DELAY = 20, 2
# Where bubbles start in the glass, in which frame, and which way they sway.
BUBBLES = ((11, 17, 0, 1), (17, 17, 4, -1), (14, 16, 9, 1), (19, 17, 13, -1), (13, 17, 16, 1))
BUBBLE, BUBBLE_EDGE = (236, 246, 226), (190, 222, 176)
# The rows of the stopper, and the frames in which it is lifted.
STOPPER, LIFTED = (4, 8), (8, 9, 17, 18)

GLOW_FRAMES, GLOW_DELAY = 20, 2
# How much of its light a lantern loses at its dimmest: the flame, and the shine round it.
FLAME_DIMS, SHINE_DIMS = 0.07, 0.18


def is_template(colour):
    """The reds that the game swaps for the colours of a material."""
    return colour[1] == 0 and colour[2] == 0


def lit(colour, by):
    return tuple(min(255, max(0, round(c * by))) for c in colour[:3]) + (colour[3],)


def hide(still, wet):
    left, right, top, bottom = HIDE_FREE
    for number in range(HIDE_FRAMES):
        image = still.copy()
        turn = 2 * math.pi * number / HIDE_FRAMES
        swell = (1 - math.cos(turn)) / 2
        for y in range(top, bottom + 1):
            for x in range(left, right + 1):
                colour = still.getpixel((x, y))
                if not colour[3] or is_template(colour):
                    continue
                # The light runs over the belly of the hide as it fills and empties, from left to right.
                inside = math.sin(math.pi * (x - left) / (right - left)) * math.sin(math.pi * (y - top) / (bottom - top))
                image.putpixel((x, y), lit(colour, 1 + 0.1 * inside * swell * math.sin(0.9 * (x - left) / 2 - turn)))
        if swell > 0.6:
            # Filled, its lower edge hangs a pixel lower.
            for x in range(14, 18):
                edge = max(y for y in range(top, 25) if still.getpixel((x, y))[3])
                image.putpixel((x, edge + 1), still.getpixel((x, edge)))
        if wet:
            for x, y, start in DRIPS:
                age = (number - start) % HIDE_FRAMES
                if age < 3:
                    image.putpixel((x, y), DROP)
                elif age < 6:
                    row = y + (2, 4, GROUND - y)[age - 3]
                    for up in (0, 1):
                        image.putpixel((x, min(GROUND, row) - up), DROP)
                elif age < 8:
                    for aside in (-1, 1) if age == 6 else (-2, 2):
                        image.putpixel((x + aside, GROUND), SPLASH)
        yield image


def ferment(still):
    for number in range(BUBBLE_FRAMES):
        image = still.copy()
        for x, y, start, way in BUBBLES:
            age = (number - start) % BUBBLE_FRAMES
            row = y - age
            if row < 9:
                continue
            # They sway on their way up and gather in the neck.
            share = min(1, age / 5)
            column = round(x + (15.5 - x) * share ** 1.5 + way * math.sin(age * 1.3) * (1 - share))
            for ox, oy in ((0, 0), (1, 0), (0, 1)) if row > 11 else ((0, 0),):
                at = (column + ox, row + oy)
                under = image.getpixel(at)
                if under[3] and not is_template(under):
                    image.putpixel(at, (BUBBLE if (ox, oy) == (0, 0) else BUBBLE_EDGE) + (235,))
        if number in LIFTED:
            for row in range(*STOPPER):
                for x in range(12, 20):
                    image.putpixel((x, row - 1), still.getpixel((x, row)))
        yield image


def glow(still):
    for number in range(GLOW_FRAMES):
        dim = (1 - math.cos(2 * math.pi * number / GLOW_FRAMES)) / 2
        image = still.copy()
        for y in range(still.height):
            for x in range(still.width):
                colour = still.getpixel((x, y))
                if not colour[3] or is_template(colour):
                    continue
                if colour[3] < 128:
                    image.putpixel((x, y), colour[:3] + (round(colour[3] * (1 - SHINE_DIMS * dim)),))
                else:
                    image.putpixel((x, y), lit(colour, 1 - FLAME_DIMS * dim))
        yield image


def redraw(path, name, draw, delay, like=None):
    """Puts the frames that draw makes of each direction of state like in state name."""
    path = os.path.join(ICONS, path)
    sheet = dmi.Dmi.from_file(path)
    source = next(state for state in sheet.states if state.name == (like or name))
    state = next((state for state in sheet.states if state.name == name), None) or sheet.state(name, dirs=source.dirs)
    ways = [list(draw(frame.convert("RGBA"))) for frame in source.frames[:source.dirs]]
    state.frames = [way[number] for number in range(len(ways[0])) for way in ways]
    state.delays = [delay] * len(ways[0])
    sheet.to_file(path)
    return ways[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview")
    args = parser.parse_args()
    workshops = "structures/workshops.dmi"
    rows = [
        redraw(workshops, "tanning_rack_wet_hide", lambda still: hide(still, True), HIDE_DELAY),
        redraw(workshops, "tanning_rack_dry_hide", lambda still: hide(still, False), HIDE_DELAY),
        redraw(workshops, "demijohn_fermenting", ferment, BUBBLE_DELAY, like="demijohn"),
        redraw("items/equipment.dmi", "lantern_on", glow, GLOW_DELAY),
        redraw("mob/clothing/belt.dmi", "lantern_on", glow, GLOW_DELAY),
        redraw("structures/fence_decoration.dmi", "stone_fence_lamp_on", glow, GLOW_DELAY),
        redraw("structures/fence_decoration.dmi", "wood_fence_lamp_on", glow, GLOW_DELAY),
    ]
    if args.preview:
        page = Image.new("RGB", (max(len(row) for row in rows) * 32, len(rows) * 32), (96, 88, 80))
        for y, row in enumerate(rows):
            for x, frame in enumerate(row):
                page.paste(frame, (x * 32, y * 32), frame)
        page.resize((page.width * 4, page.height * 4), Image.NEAREST).save(args.preview)


if __name__ == "__main__":
    main()
