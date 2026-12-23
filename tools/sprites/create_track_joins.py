"""Draws the bends and junctions of minecart track in dwarfs/icons/structures/minecart.dmi,
from the straight track in the same file, so every rail end meets the straight pieces beside it.

- corner_ne, corner_nw, corner_se, corner_sw: a bend joining the two sides it is named after.
- tee_n, tee_s, tee_e, tee_w: a straight run with a branch to the side it is named after.
- cross: two runs crossing.

The other states are kept as they are.

Run from the repository root:
    python3 tools/sprites/create_track_joins.py [--preview preview.png]
"""

import argparse
import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

SIZE = 32
MINECART = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures", "minecart.dmi")

# The middles of the two rails, the same across a standing run as down a lying one.
RAILS = (7.5, 27.5)
RAIL_HALF = 2.5
SLEEPER_HALF = 3
SLEEPER_OVERHANG = 2
# How far round a bend its sleepers lie, in degrees from the end on the north or south side.
BEND_SLEEPERS = (15, 45, 75)


def track_colours(standing):
    """The straight track's own colours: a rail and a sleeper, each from its edge to its middle."""
    rail = [standing.getpixel((5 + i, 0)) for i in range(3)]
    sleeper = [standing.getpixel((15, 3 + i)) for i in range(3)]
    return rail, sleeper


def bend(north, east, rail, sleeper):
    """A quarter turn round the tile's corner between the two sides."""
    image = Image.new("RGBA", (SIZE, SIZE))
    corner_x, corner_y = (SIZE if east else 0), (0 if north else SIZE)
    across = sorted(abs(corner_x - middle) for middle in RAILS)
    down = sorted(abs(corner_y - middle) for middle in RAILS)
    curves = []
    for a, b in zip(across, down):
        steps = [math.radians(i / 4) for i in range(361)]
        curves.append([(a * math.cos(t), b * math.sin(t)) for t in steps])

    def outline(t, reach):
        """The point reach of the way from the inner rail to the outer, t round the bend."""
        a = across[0] + (across[1] - across[0]) * reach
        b = down[0] + (down[1] - down[0]) * reach
        return a * math.cos(t), b * math.sin(t)

    for y in range(SIZE):
        for x in range(SIZE):
            px, py = abs(corner_x - x - 0.5), abs(corner_y - y - 0.5)
            near = min(math.dist((px, py), point) for curve in curves for point in curve)
            if near < RAIL_HALF:
                image.putpixel((x, y), rail[min(2, int(RAIL_HALF - near + 0.5))])
                continue
            for degrees in BEND_SLEEPERS:
                t = math.radians(degrees)
                (x0, y0), (x1, y1) = outline(t, 0), outline(t, 1)
                length = math.dist((x0, y0), (x1, y1))
                ux, uy = (x1 - x0) / length, (y1 - y0) / length
                along = (px - x0) * ux + (py - y0) * uy
                side = abs((px - x0) * uy - (py - y0) * ux)
                if not -SLEEPER_OVERHANG <= along <= length + SLEEPER_OVERHANG + RAIL_HALF:
                    continue
                # Sleepers narrow towards the inner rail, where they lie closest together.
                half = SLEEPER_HALF * (0.45 + 0.55 * min(1, max(0, along / length)))
                if side <= half:
                    image.putpixel((x, y), sleeper[min(2, int((half - side) / half * 3))])
    return image


def junction(standing, lying, rail, sides):
    """Straight runs laid over each other, reaching the sides named: sleepers under, rails over."""
    image = Image.new("RGBA", (SIZE, SIZE))
    through_standing = "n" in sides and "s" in sides
    low, high = RAILS[0] - RAIL_HALF, RAILS[1] + RAIL_HALF
    left = 0 if "w" in sides else low
    right = SIZE if "e" in sides else high
    top = 0 if "n" in sides else low
    bottom = SIZE if "s" in sides else high

    def is_rail(run, x, y):
        return run.getpixel((x, y)) in rail

    # The branch's sleepers stop at the through run's; at a crossing the standing run keeps its own.
    order = (lying, standing) if through_standing else (standing, lying)
    for rails_only in (False, True):
        for run in order:
            for y in range(SIZE):
                for x in range(SIZE):
                    if run is lying and not left <= x < right or run is standing and not top <= y < bottom:
                        continue
                    colour = run.getpixel((x, y))
                    if colour[3] and is_rail(run, x, y) >= rails_only:
                        if rails_only or run is order[1] or not covered(order[1], x, y):
                            image.putpixel((x, y), colour)
    return image


def covered(run, x, y):
    """TRUE when the tile's point lies between the rails of run, or within its sleepers' ends."""
    position = x if run.getpixel((7, 0))[3] else y
    return RAILS[0] - RAIL_HALF - SLEEPER_OVERHANG <= position < RAILS[1] + RAIL_HALF + 1


def draw(minecart):
    rails = next(state for state in minecart.states if state.name == "rails")
    standing, lying = rails.frames[0].convert("RGBA"), rails.frames[2].convert("RGBA")
    rail, sleeper = track_colours(standing)
    drawn = {}
    for north in (True, False):
        for east in (True, False):
            name = f"corner_{'n' if north else 's'}{'e' if east else 'w'}"
            drawn[name] = bend(north, east, rail, sleeper)
    for side, sides in (("n", "new"), ("s", "sew"), ("e", "nse"), ("w", "nsw")):
        drawn[f"tee_{side}"] = junction(standing, lying, rail, sides)
    drawn["cross"] = junction(standing, lying, rail, "nsew")
    return drawn


def preview(minecart, path):
    """Loops of track with every bend and junction, on plain ground, four times enlarged."""
    states = {state.name: state for state in minecart.states}
    plan = ["r-T-7", "|.|.|", "E-+-W", "|.|.|", "L-t-J"]
    names = {"r": "corner_se", "7": "corner_sw", "L": "corner_ne", "J": "corner_nw",
             "T": "tee_s", "t": "tee_n", "E": "tee_e", "W": "tee_w", "+": "cross"}
    sheet = Image.new("RGBA", (SIZE * 5, SIZE * 5), (70, 72, 76, 255))
    for row, line in enumerate(plan):
        for column, mark in enumerate(line):
            if mark == ".":
                continue
            frame = states["rails"].frames[2 if mark == "-" else 0] if mark in "-|" else states[names[mark]].frames[0]
            sheet.alpha_composite(frame.convert("RGBA"), (column * SIZE, row * SIZE))
    sheet.resize((sheet.width * 4, sheet.height * 4), Image.Resampling.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    args = parser.parse_args()
    minecart = dmi.Dmi.from_file(MINECART)
    drawn = draw(minecart)
    minecart.states = [state for state in minecart.states if state.name not in drawn]
    for name, image in drawn.items():
        minecart.state(name).frame(image)
    minecart.to_file(MINECART)
    if args.preview:
        preview(minecart, args.preview)


if __name__ == "__main__":
    main()
