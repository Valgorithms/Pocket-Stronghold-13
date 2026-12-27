"""Draws what is seen for a moment when people hand something over or pour it out.

- dwarfs/icons/effects/handed.dmi: "purse" and "letter", which are no things of their own in the
  game but go from hand to hand.
- dwarfs/icons/effects/pouring.dmi: "pour" and "slosh", one way for each side somebody pours
  from. pour runs into something low, slosh goes up over the rim of a barrel as high as two
  people. "_grain" is the same with grain. "fall" comes down from the storey above, through a
  murder hole. In greys, so that the game can colour them. The thing poured into stands on the
  middle tile.

Run from the repository root:
    python3 tools/sprites/create_handed.py [--preview preview.png]
"""

import argparse
import os
import random
import sys

from PIL import Image, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

EFFECTS = os.path.join(HERE, "..", "..", "dwarfs", "icons", "effects")
SMALL = 32
PICTURES = {
    # A leather purse tied at the neck, with a coin on its way out.
    "purse": ({"o": (52, 34, 26), "l": (172, 116, 66), "b": (142, 90, 52), "d": (108, 66, 42), "t": (206, 178, 120), "g": (244, 204, 92), "h": (198, 146, 52)}, (
        "...oo..gg.",
        "..olbo.gh.",
        "..otto....",
        "..otto....",
        ".olbbbo...",
        "ollbbbdo..",
        "olbbbbdo..",
        "obbbbddo..",
        ".obdddo...",
        "..oooo....")),
    # A folded letter with a seal.
    "letter": ({"o": (92, 74, 54), "p": (236, 224, 190), "s": (206, 190, 150), "r": (178, 52, 44)}, (
        "ooooooooooo",
        "ospppppppso",
        "opspppppspo",
        "oppsprpsppo",
        "opppsrspppo",
        "opppppppppo",
        "ooooooooooo")),
}

SIZE, FRAMES, DELAY = 96, 11, 1
# How many pictures it takes to tip a bucket over.
TIPPING = 2
# How many drops and grains there are.
BITS, GRAINS = 170, 100
# Where it leaves the left hand, how high the arc is and where it ends, by the side it comes from. Counted from the
# bottom left of the picture; the middle tile starts at 32, 32. West is east the other way round, and the game turns
# the others round for the right hand.
WAYS = {
    "pour": {"south": ((36, 29), 6, (46, 50)), "north": ((60, 79), 3, (50, 51)), "east": ((66, 57), 4, (51, 50))},
    "fall": {"south": ((48, 95), 0, (48, 36))},
    "slosh": {"south": ((36, 29), 14, (46, 81)), "north": ((60, 79), 10, (50, 82)), "east": ((66, 57), 16, (51, 81))},
}


def picture(name):
    colours, rows = PICTURES[name]
    out = Image.new("RGBA", (SMALL, SMALL))
    left, top = (SMALL - len(rows[0])) // 2, (SMALL - len(rows)) // 2
    for y, row in enumerate(rows):
        for x, key in enumerate(row):
            if key != ".":
                out.putpixel((left + x, top + y), colours[key] + (255,))
    return out


def stream(kind, side, grain, seed):
    """Drops or grains, one after the other along an arc, and what splashes where they land."""
    rng = random.Random(seed)
    (x0, y0), arch, (x1, y1) = WAYS[kind][side]
    flight = 4 if kind == "slosh" else 2.6
    last = FRAMES - TIPPING - 2 - flight
    count = GRAINS if grain else BITS
    bits = [(i * last / count, rng.uniform(-1.6, 1.6), rng.uniform(-1.2, 1.2), rng.choice((200, 224, 244)), rng.random()) for i in range(count)]
    for number in range(FRAMES):
        image = Image.new("RGBA", (SIZE, SIZE))

        def dot(x, y, light, strength=255):
            x, y = round(x), SIZE - 1 - round(y)
            if 0 <= x < SIZE and 0 <= y < SIZE:
                image.putpixel((x, y), (light, light, light, strength))

        for start, aside, along, light, luck in bits:
            age = number - TIPPING - start
            if age < 0:
                continue
            share = (age + along * 0.12) / flight
            if share < 1:
                share = max(0.0, share)
                spread = aside * (0.5 + share)
                x = x0 + (x1 - x0) * share + spread
                # Highest in the middle of the way, and by arch pixels over the straight line.
                y = y0 + (y1 - y0) * share + arch * 4 * share * (1 - share)
                dot(x, y, light)
                if grain:
                    if luck < 0.4:
                        dot(x + 1, y, light - 40)
                else:
                    # A drop is drawn out along its way, so that they run together.
                    dot(x, y - 1, light - 22)
                    dot(x + 1, y, light - 12, 235)
                    dot(x + 1, y - 1, light - 34, 235)
            elif age < flight + 2 and luck < 0.2:
                late = age - flight
                dot(x1 + aside * (2.5 + 2 * late), y1 + 3.2 * late * (2 - late) * (0.6 + luck), light, 220 if late < 1 else 140)
        yield image


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview")
    args = parser.parse_args()
    small = dmi.Dmi(SMALL, SMALL)
    for name in PICTURES:
        small.state(name).frame(picture(name))
    small.to_file(os.path.join(EFFECTS, "handed.dmi"))
    sheet = dmi.Dmi(SIZE, SIZE)
    for kind in WAYS:
        if len(WAYS[kind]) == 1:
            state = sheet.state(kind, loop=1)
            for image in stream(kind, "south", False, 7):
                state.frame(image, delay=DELAY)
            continue
        for grain in (False, True):
            state = sheet.state(kind + ("_grain" if grain else ""), dirs=4, loop=1)
            for south, north, east in zip(*(stream(kind, side, grain, 7) for side in ("south", "north", "east"))):
                state.frames += [south, north, east, ImageOps.mirror(east)]
                state.delays.append(DELAY)
    sheet.to_file(os.path.join(EFFECTS, "pouring.dmi"))
    if args.preview:
        page = Image.new("RGB", (FRAMES * SIZE, 7 * SIZE), (96, 88, 80))
        for i, state in enumerate(sheet.states[:3]):
            for row, side in enumerate((0, 2)):
                for x, frame in enumerate(state.frames[side::4]):
                    page.paste(frame, (x * SIZE, (i * 2 + row) * SIZE), frame)
        for i, state in enumerate(small.states):
            big = state.frames[0].resize((SIZE, SIZE), Image.NEAREST)
            page.paste(big, (i * SIZE, 6 * SIZE), big)
        page.save(args.preview)


if __name__ == "__main__":
    main()
