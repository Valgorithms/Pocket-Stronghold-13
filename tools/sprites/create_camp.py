"""Draws dwarfs/icons/structures/camp.dmi: the campfire and the tripod over it.

Run from the repository root:
    python3 tools/sprites/create_camp.py [--preview preview.png]

Flat drawings like the rest of the game: plain tones, one shade tone, thin lines. The campfire
is laid from the back to the front: "fire_ring", "tripod_back", "fire_logs" or "fire_logs_lit",
"fire_flames", then "fire_stones" and "tripod" before them all. The tripod is higher than one
tile. Each set of flames has several states that begin at another frame, so that two fires near
each other don't flicker in step.
"""

import argparse
import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

from flat_draw import Sketch  # noqa: E402
import dmi  # noqa: E402

SIZE = (32, 48)
GROUND = 48  # The tile is the lower 32 rows.
FRAMES = 6
STARTS = 3
OUTPUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures", "camp.dmi")

STONE, STONE_SHADE, STONE_LINE = (142, 140, 146), (102, 100, 110), (50, 48, 58)
ASH, ASH_SHADE = (92, 86, 86), (66, 60, 62)
WOOD, WOOD_SHADE, WOOD_LINE, WOOD_END = (132, 86, 50), (96, 60, 38), (52, 32, 24), (186, 140, 90)
COAL, GLOW = (58, 40, 38), (246, 126, 40)
FLAME, FLAME_MID, FLAME_CORE, FLAME_EDGE = (242, 120, 34), (252, 184, 56), (255, 240, 160), (190, 62, 26)

MIDDLE = (16, GROUND - 11)
# The stones of the ring, as degrees round it, and how large each is.
STONES = ((20, 3.1), (57, 3.5), (92, 3.2), (128, 3.6), (163, 3.0), (200, 2.7), (236, 3.0), (271, 2.6), (306, 3.1), (340, 2.7))


def stone(s, degrees, size):
    a = math.radians(degrees)
    x, y = MIDDLE[0] + 11.5 * math.cos(a), MIDDLE[1] + 6.5 * math.sin(a)
    lean = math.sin(degrees) * 0.6
    points = [(x - size, y + 1), (x - size * 0.7, y - size * 0.8 + lean), (x + size * 0.4, y - size * 0.9), (x + size, y - lean),
              (x + size * 0.8, y + size * 0.7), (x - size * 0.6, y + size * 0.8)]
    s.part(s.shape(points), STONE, STONE_LINE, STONE_SHADE, (0, 1))


def ring():
    s = Sketch(*SIZE)
    x, y = MIDDLE
    s.fill(s.shape([(x - 10, y), (x - 6, y - 5), (x + 6, y - 5), (x + 10, y), (x + 6, y + 5), (x - 6, y + 5)]), ASH_SHADE)
    s.fill(s.shape([(x - 7, y), (x - 3, y - 3), (x + 5, y - 3), (x + 7, y + 1), (x + 2, y + 3), (x - 5, y + 3)]), ASH)
    for degrees, size in STONES:
        if degrees > 180:
            stone(s, degrees, size)
    return s


def front_stones():
    s = Sketch(*SIZE)
    for degrees, size in STONES:
        if degrees <= 180:
            stone(s, degrees, size)
    return s


def log(s, start, end, wide, burning):
    s.part(s.tube([start, end], [wide, wide]), WOOD, WOOD_LINE, WOOD_SHADE, (0, 1))
    if burning:
        # The end that lies in the fire is coal.
        near = (start[0] * 0.45 + end[0] * 0.55, start[1] * 0.45 + end[1] * 0.55)
        coal = s.tube([near, end], [wide - 1, wide])
        s.part(coal, COAL, WOOD_LINE)
        s.stroke([(near[0], near[1]), (end[0], end[1] - 1)], GLOW, s.inside(coal))
    x, y = start
    s.fill(s.shape([(x - 1.6, y - 1.6), (x + 1.6, y - 1.6), (x + 1.6, y + 1.6), (x - 1.6, y + 1.6)]), WOOD_END)


def logs(burning):
    """Four logs leaning together over the ash."""
    s = Sketch(*SIZE)
    x, y = MIDDLE
    for start, end in (((x + 7, y - 3), (x + 1, y - 9)), ((x - 7, y - 3), (x - 1, y - 9)), ((x - 9, y + 2), (x + 1, y - 7)), ((x + 9, y + 2), (x, y - 7))):
        log(s, start, end, 4.6, burning)
    return s


def tongue(s, x, y, wide, high, lean, tone, line=None):
    """A flame standing on x, y, its tip bent aside by lean."""
    points = [(x - wide * 0.45, y), (x - wide * 0.55, y - high * 0.28), (x - wide * 0.2 + lean * 0.3, y - high * 0.62), (x + lean, y - high),
              (x + wide * 0.3 + lean * 0.4, y - high * 0.55), (x + wide * 0.55, y - high * 0.25), (x + wide * 0.42, y)]
    mask = s.shape(points)
    if line:
        s.part(mask, tone, line)
    else:
        s.fill(mask, tone)


def flames(t):
    s = Sketch(*SIZE)
    x, y = MIDDLE[0], MIDDLE[1] - 1

    def wave(shift, times=1):
        return math.sin(math.tau * (t * times + shift))

    # Two at the sides behind the tall one, then the paler fire inside them.
    tongue(s, x - 5, y, 7, 13 + 2.5 * wave(0.1), -1.5 + 1.2 * wave(0.4), FLAME, FLAME_EDGE)
    tongue(s, x + 5, y, 7, 12 + 2.5 * wave(0.6), 1.5 + 1.2 * wave(0.8), FLAME, FLAME_EDGE)
    tongue(s, x, y + 1, 10, 21 + 2 * wave(0.35), 1.8 * wave(0.0), FLAME, FLAME_EDGE)
    tongue(s, x, y + 1, 11, 12 + 1.5 * wave(0.5), 1.2 * wave(0.05), FLAME_MID)
    tongue(s, x + 0.5 * wave(0.2), y + 1, 6, 7.5 + 1.2 * wave(0.7), 0.8 * wave(0.1), FLAME_CORE)
    # A spark that rises and goes out.
    high = (t + 0.3) % 1
    if high < 0.7:
        s.dot(x + 3 + 2 * high, y - 19 - 9 * high, FLAME_MID)
    return s


def small_flames(t):
    """What still burns on a few planks."""
    s = Sketch(*SIZE)
    for x, y, high, shift in ((11, GROUND - 14, 9, 0.0), (19, GROUND - 11, 11, 0.45)):
        lean = 1.2 * math.sin(math.tau * (t + shift))
        high += 1.8 * math.sin(math.tau * (t + shift + 0.3))
        tongue(s, x, y, 6, high, lean, FLAME, FLAME_EDGE)
        tongue(s, x, y, 5, high * 0.55, lean * 0.5, FLAME_MID)
    return s


def tripod_back():
    s = Sketch(*SIZE)
    s.part(s.tube([(16, 8), (18, GROUND - 17)], [3, 3]), WOOD_SHADE, WOOD_LINE)
    return s


def tripod():
    """Two poles tied to the one behind them, and a chain down to the pot."""
    s = Sketch(*SIZE)
    x, top = 16, 6
    for low in range(top + 4, top + 15):
        s.dot(x - 1, low, STONE if low % 2 else STONE_LINE)
        s.dot(x, low, STONE_LINE if low % 2 else STONE)
    for foot in ((x - 13, GROUND - 5), (x + 13, GROUND - 5)):
        s.part(s.tube([(x + (x - foot[0]) * 0.14, top - 2), foot], [3.4, 3.6]), WOOD, WOOD_LINE)
    s.part(s.shape([(x - 3, top), (x + 3, top), (x + 3, top + 4), (x - 3, top + 4)], True), WOOD_END, WOOD_LINE)
    return s


def build():
    sheet = dmi.Dmi(*SIZE)
    for name, picture in (("fire_ring", ring()), ("fire_stones", front_stones()), ("fire_logs", logs(False)), ("fire_logs_lit", logs(True)), ("tripod_back", tripod_back()), ("tripod", tripod())):
        sheet.state(name).frames = [picture.image()]
    for name, draw in (("fire_flames", flames), ("small_flames", small_flames)):
        for start in range(STARTS):
            state = sheet.state(f"{name}{start + 1}")
            state.frames = [draw((i + start * FRAMES // STARTS) / FRAMES).image() for i in range(FRAMES)]
            state.delays = [1.4] * FRAMES
    return sheet


def preview(sheet, path):
    def laid(*names, frame=0):
        out = Image.new("RGBA", SIZE)
        for name in names:
            frames = sheet.get_state(name).frames
            out.alpha_composite(frames[frame % len(frames)])
        return out

    pictures = [laid("fire_ring", "fire_stones"), laid("fire_ring", "fire_logs", "fire_stones"),
                laid("fire_ring", "tripod_back", "fire_logs", "fire_stones", "tripod")]
    pictures += [laid("fire_ring", "fire_logs_lit", "fire_flames1", "fire_stones", frame=i) for i in range(FRAMES)]
    pictures.append(laid("fire_ring", "tripod_back", "fire_logs_lit", "fire_flames1", "fire_stones", "tripod"))
    pictures += [laid("small_flames1", frame=i) for i in (0, 3)]
    out = Image.new("RGBA", (SIZE[0] * len(pictures), SIZE[1]), (98, 104, 92, 255))
    for i, image in enumerate(pictures):
        out.alpha_composite(image, (i * SIZE[0], 0))
    out.resize((out.width * 5, out.height * 5), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save a picture of it all here")
    parser.add_argument("--no-write", action="store_true", help="leave the .dmi alone")
    args = parser.parse_args()
    sheet = build()
    if args.preview:
        preview(sheet, args.preview)
    if not args.no_write:
        sheet.to_file(OUTPUT)
        print("wrote", os.path.normpath(OUTPUT))


if __name__ == "__main__":
    main()
