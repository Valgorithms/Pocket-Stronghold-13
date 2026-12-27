"""Makes the werebear and the snatcher's sack.

Run from the repository root:
    python3 tools/sprites/create_hidden_threats.py [--preview preview.png]

The werebear is the game's bear with a darker, greyer coat and glowing eyes, on the same outline, so
that the bear's limb masks fit it. The sack is the game's own sack, bigger; the
full one is tied shut and bulges.
"""

import argparse
import colorsys
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE)]

import dmi  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
WAYS = ("S", "N", "E", "W")
EYE, EYE_GLOW = (255, 210, 70, 255), (214, 120, 34, 255)


def read(*path):
    return dmi.Dmi.from_file(os.path.join(ICONS, *path))


def frames(source, state):
    return [f.convert("RGBA") for f in source.get_state(state).frames]


def dark_coat(picture):
    out = picture.copy()
    for x in range(out.width):
        for y in range(out.height):
            r, g, b, a = out.getpixel((x, y))
            if a:
                h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
                r, g, b = colorsys.hsv_to_rgb(h, s * 0.45, v * 0.72)
                out.putpixel((x, y), (int(r * 255), int(g * 255), int(b * 255), a))
    return out


def with_eyes(picture, eyes):
    for x, y in eyes:
        picture.putpixel((x, y), EYE)
        picture.putpixel((x, y + 1), EYE_GLOW)
    return picture


def add(target, name, pictures):
    state = target.state(name, dirs=len(pictures))
    for picture in pictures:
        state.frame(picture)


def sack(small, wide, high):
    """A sack at wide x high, standing on the ground in the middle of the tile."""
    box = small.getbbox()
    out = Image.new("RGBA", (32, 32))
    out.paste(small.crop(box).resize((wide, high), Image.NEAREST), ((32 - wide) // 2, 31 - high))
    return out


# The widths of a tied sack from its mouth down: the gathered cloth, the cord, the shoulders, the load.
TIED = (6, 7, 5, 4, 6, 9, 12, 14, 15, 16, 16, 17, 17, 17, 17, 16, 16, 15, 13)


def tied(small, wide, high):
    """A full sack tied shut, in the colours of the game's sack and lit from the right like it."""
    colours = sorted({c for _, c in small.getcolors(1024) if c[3]}, key=lambda c: sum(c[:3]))
    dark, shade, cloth, light = (colours[int(len(colours) * part)] for part in (0.15, 0.45, 0.7, 0.9))
    out = Image.new("RGBA", (wide, high))
    for y in range(high):
        row = y * len(TIED) // high
        width = max(2, round(TIED[row] * wide / 17))
        left = (wide - width) // 2
        for x in range(width):
            across = (x + 0.5) / width
            colour = dark if across < 0.12 or y == high - 1 else shade if across < 0.45 else cloth if across < 0.85 else light
            if row == 3:
                colour = dark
            elif row > 6 and (x * 5 + y * 3) % 11 == 0 and 0.2 < across < 0.8:
                colour = shade if colour == cloth else dark
            out.putpixel((left + x, y), colour)
    return out


def slung(small, way, left, full):
    """Held by its neck. A full one hangs over the shoulder, on the back."""
    out = Image.new("RGBA", (32, 32))
    size = (15, 17) if full else (7, 9)
    picture = tied(small, *size) if full else small.crop(small.getbbox()).resize(size, Image.NEAREST)
    side = 1 if (way == "S") == left else -1
    if way in "SN":
        middle, top = 16 + side * (5 if full else 8), 9 if full else 20
        if full and way == "S":  # Behind the body: only the side that stands out shows.
            body = Image.new("L", size, 255)
            for x in range(size[0]):
                if abs(middle - size[0] // 2 + x - 15.5) < 6:
                    for y in range(size[1]):
                        body.putpixel((x, y), 0)
            picture.putalpha(Image.composite(picture.getchannel("A"), Image.new("L", size), body))
    else:
        back = -1 if way == "E" else 1
        near = (way == "W") == left
        if not full and not near:
            return out
        middle, top = 16 + (back * 9 if full else 0), 10 if full else 20
    out.paste(picture, (middle - size[0] // 2, top))
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview")
    args = parser.parse_args()

    bear = read("mob", "64x64.dmi")
    beast = dmi.Dmi(64, 64)
    eyes = {"S": BEAR_EYES_SOUTH, "N": (), "E": BEAR_EYES_EAST, "W": [(63 - x, y) for x, y in BEAR_EYES_EAST]}
    add(beast, "werebear", [with_eyes(dark_coat(f), eyes[way]) for f, way in zip(frames(bear, "bear"), WAYS)])
    add(beast, "werebear_dead", [dark_coat(f) for f in frames(bear, "bear_dead")])

    small = frames(read("items", "kitchen.dmi"), "bag")[0]
    items = dmi.Dmi(32, 32)
    add(items, "sack", [sack(small, 18, 12)])
    add(items, "sack_full", [sack(tied(small, 22, 25), 22, 25)])
    files = [(("mob", "werebeast.dmi"), beast), (("items", "snatch_sack.dmi"), items)]
    for side in ("left", "right"):
        held = dmi.Dmi(32, 32)
        for state in ("sack", "sack_full"):
            add(held, state, [slung(small, way, side == "left", state == "sack_full") for way in WAYS])
        files.append((("mob", "inhand", f"snatch_sack_{side}.dmi"), held))

    for path, sheet in files:
        sheet.to_file(os.path.join(ICONS, *path))
    if args.preview:
        rows = [[f for state in sheet.states for f in state.frames] for _, sheet in files]
        page = Image.new("RGBA", (max(map(len, rows)) * 200, len(rows) * 200), (90, 110, 90, 255))
        for y, row in enumerate(rows):
            for x, picture in enumerate(row):
                page.alpha_composite(picture.convert("RGBA").resize((192, 192), Image.NEAREST), (x * 200, y * 200))
        page.save(args.preview)


# Read off the bear's pictures.
BEAR_EYES_SOUTH = [(30, 11), (34, 11)]
BEAR_EYES_EAST = [(35, 11)]

if __name__ == "__main__":
    main()
