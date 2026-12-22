"""Draws dwarfs/icons/effects/fortress.dmi and rockfall.dmi from the game's own sprites.

- mark_dig, mark_chop: the marks laid on rock to dig and trees to fell. A light tint over
  the whole tile and the pickaxe or axe of dwarfs/icons/items/tools.dmi on it, in greys so
  the game can colour them.
- engraving_*: the symbols of dwarfs/icons/structures/sign_symbols.dmi cut into stone: a dark
  groove with a light lower edge, so they show on dark and pale stone alike.
- notes: music notes drifting up from a player. Loops.
- dust_trickle: dust and grit running down from a ceiling that is about to give way. Loops.
- anvil_sparks: a few embers hopping off a glowing ingot under the hammer. Played once.
- rockfall (its own file, 64x64): stones from dwarfs/icons/structures/debris.dmi coming down in a cloud of dust
  that thins out over the rock they leave. Played once.

Run from the repository root:
    python3 tools/sprites/create_fortress_effects.py [--preview preview.png]
"""

import argparse
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

W, H = 32, 48
BIG, MARGIN = 64, 16  # the falling stones have a tile in the middle of a larger picture
ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
OUTPUT = os.path.join(ICONS, "effects", "fortress.dmi")
ROCKFALL = os.path.join(ICONS, "effects", "rockfall.dmi")
TINT = (255, 255, 255, 62)
OUTLINE = (30, 30, 30, 200)
GROOVE = (0, 0, 0, 150)
GROOVE_EDGE = (0, 0, 0, 215)
GROOVE_LIGHT = (255, 246, 228, 215)
SYMBOLS = ("dwarf", "pickaxe", "axe", "hammer", "anvil", "circle", "sword", "goblin")
NOTE = (
    "..oooo.",
    "..o##oo",
    "..o#o#o",
    "..o#ooo",
    "ooo#o..",
    "o###o..",
    "o###o..",
    "ooooo..",
)
NOTE_FILL = (250, 236, 190)
NOTE_EDGE = (52, 38, 28)
DUST = (128, 118, 106)
EMBERS = [(255, 214, 128), (246, 160, 62), (196, 92, 34)]  # cooling as they fly
ANVIL_TOP = 21  # pixels from the bottom of the tile up to the ingot
GRIT = [(150, 140, 126, 235), (112, 102, 92, 235), (84, 76, 70, 235)]


def sprite(path, name):
    sheet = dmi.Dmi.from_file(os.path.join(ICONS, path))
    for state in sheet.states:
        if state.name == name:
            return state.frames[0].convert("RGBA")
    raise SystemExit(f"{path} has no state {name}")


def greys(image, low, high, tone=(1, 1, 1)):
    """The sprite's template shades as greys from low to high, tinted by tone."""
    out = Image.new("RGBA", image.size)
    for x in range(image.width):
        for y in range(image.height):
            r, g, b, a = image.getpixel((x, y))
            if a:
                shade = low + (high - low) * min(1, max(r, g, b) / 180)
                out.putpixel((x, y), tuple(round(shade * t) for t in tone) + (a,))
    return out


def mark(tool):
    """A tinted tile with the tool on it, outlined so it reads on light and dark ground."""
    out = Image.new("RGBA", (W, H))
    out.paste(TINT, (0, H - 32, 32, H))
    picture = greys(sprite("items/tools.dmi", tool), 175, 255)
    box = picture.getbbox()
    picture = picture.crop(box)
    x = (32 - picture.width) // 2
    y = H - 32 + (32 - picture.height) // 2
    solid = picture.getchannel("A").point(lambda a: 255 if a else 0)
    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        out.paste(OUTLINE, (x + dx, y + dy), solid)
    out.paste(picture, (x, y), solid)
    return out


def engraving(symbol):
    """A sign symbol at twice its size, sunk into the tile and lit from the upper left."""
    small = sprite("structures/sign_symbols.dmi", symbol)
    cut = set()
    for x in range(small.width * 2):
        for y in range(small.height * 2):
            if small.getpixel((x // 2, y // 2))[3]:
                cut.add((x + (W - small.width * 2) // 2, y + H - 16 - small.height))
    out = Image.new("RGBA", (W, H))
    for x, y in cut:
        shaded = (x - 1, y) not in cut or (x, y - 1) not in cut
        out.putpixel((x, y), GROOVE_EDGE if shaded else GROOVE)
        for lit in ((x + 1, y), (x, y + 1)):
            if lit not in cut:
                out.putpixel(lit, GROOVE_LIGHT)
    return out


def notes(count=12):
    """Three notes drifting up and fading, a third of the way apart."""
    frames = []
    for n in range(count):
        frame = Image.new("RGBA", (W, H))
        for i, (left, sway) in enumerate(((20, 2), (6, -2), (14, 2))):
            age = ((n + i * count // 3) % count) / count
            x = left + round(sway * math.sin(age * math.pi * 2))
            y = 16 - round(14 * age)
            alpha = round(255 * min(1, (1 - age) * 2))
            for row, line in enumerate(NOTE):
                for column, mark_ in enumerate(line):
                    if mark_ != ".":
                        frame.putpixel((x + column, y + row), (NOTE_FILL if mark_ == "#" else NOTE_EDGE) + (alpha,))
        frames.append(frame)
    return frames


def stones():
    """The separate stones in the rubble sprites, largest first."""
    found = []
    for name in ("stone", "rock_small"):
        image = greys(sprite("structures/debris.dmi", name), 58, 165, (1, 0.96, 0.9))
        left = image.getchannel("A").point(lambda a: 255 if a else 0)
        while left.getbbox():
            box = left.getbbox()
            x = next(x for x in range(box[0], box[2]) if left.getpixel((x, box[1])))
            ImageDraw.floodfill(left, (x, box[1]), 128)
            piece = left.point(lambda v: 255 if v == 128 else 0)
            left = left.point(lambda v: 0 if v == 128 else v)
            box = piece.getbbox()
            if (box[2] - box[0]) * (box[3] - box[1]) >= 24:
                cut = Image.new("RGBA", image.size)
                cut.paste(image, (0, 0), piece)
                found.append(cut.crop(box))
    return sorted(found, key=lambda s: -s.width * s.height)


def cloud(rng, strength, spread):
    """Dust boiling up over the tile in the middle of a big picture, strength 0 to 1."""
    mask = Image.new("L", (BIG, BIG))
    draw = ImageDraw.Draw(mask)
    for _ in range(16):
        r = rng.randint(4, 9)
        x = 32 + round(rng.gauss(0, 8 + spread * 0.6))
        y = BIG - MARGIN - 13 - round(rng.gauss(0, 7) + spread * 0.5)
        x, y = min(max(x, r + 5), BIG - r - 5), min(max(y, r + 5), BIG - r - 5)
        draw.ellipse((x - r, y - r, x + r, y + r), fill=rng.randint(150, 255))
    mask = mask.filter(ImageFilter.GaussianBlur(2)).point(lambda v: round(v * strength))
    out = Image.new("RGBA", (BIG, BIG), DUST + (0,))
    out.putalpha(mask)
    return out


def rockfall(seed):
    rng = random.Random(seed)
    pieces = stones()
    falling = []
    for i in range(10):
        i += seed
        piece = pieces[i % len(pieces)]
        if i % 2:
            piece = piece.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        ground = MARGIN + 1 + (i * 11) % 23
        left = MARGIN + 1 + (i * 19) % (30 - piece.width)
        falling.append((piece, left, ground, rng.uniform(0, 1.6)))
    falling.sort(key=lambda f: -f[2])
    frames = []
    # Thick for a second after the landing: the new rock can take that long to show.
    strengths = (0.45, 0.7, 0.85, 0.9, 0.9, 0.9, 0.88, 0.85, 0.8, 0.74, 0.66, 0.58, 0.5, 0.4, 0.3, 0.2, 0.12, 0.05)
    settle, last = 11, len(strengths)
    for n, strength in enumerate(strengths):
        frame = cloud(random.Random(11 + seed), strength, n / 2)
        for piece, x, ground, wait in falling:
            height = max(0, 34 - 6 * max(0, n + 1 - wait) ** 2)
            top = BIG - piece.height - ground - round(height)
            faded = piece.copy()
            if n > settle:  # the stones settle into the rock
                faded.putalpha(piece.getchannel("A").point(lambda a, n=n: a * (last - n) // (last - settle)))
            if top >= 0:
                layer = Image.new("RGBA", (BIG, BIG))
                layer.paste(faded, (x, top))
                frame.alpha_composite(layer)
        frame.alpha_composite(cloud(random.Random(40 + seed), strength * 0.45, n / 2))
        frames.append(frame)
    return frames


def dust_trickle(count=8):
    rng = random.Random(3)
    grains = [(rng.randint(4, 27), rng.randrange(count), rng.randint(2, 26), rng.choice(GRIT)) for _ in range(16)]
    frames = []
    for n in range(count):
        frame = Image.new("RGBA", (W, H))
        for x, start, ground, colour in grains:
            fallen = (n - start) % count
            y = H - 1 - ground - round((H - 1 - ground) * (1 - (fallen / (count - 1)) ** 1.6))
            for i in range(2 if fallen < count - 1 else 1):
                if y - i >= 0:
                    frame.putpixel((x, y - i), colour[:3] + (colour[3] if not i else 110,))
        frames.append(frame)
    return frames


def anvil_sparks(count=7):
    """Embers thrown up from the top of an anvil in low arcs, dimming as they fall."""
    rng = random.Random(8)
    embers = [(rng.uniform(-2.6, 2.6), rng.uniform(2.6, 5.4), rng.randint(0, 2)) for _ in range(10)]
    frames = []
    for n in range(count):
        frame = Image.new("RGBA", (W, H))
        for across, up, last in embers:
            if n > count - 1 - last:
                continue
            x = 16 + round(across * (n + 1))
            y = H - ANVIL_TOP - round(up * (n + 1) - 0.55 * (n + 1) ** 2)
            if 0 <= x < W and 0 <= y < H:
                frame.putpixel((x, y), EMBERS[n * len(EMBERS) // count] + (255 - 22 * n,))
        frames.append(frame)
    return frames


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--preview", help="also write an enlarged picture of every frame here")
    args = parser.parse_args()
    states = {
        "mark_dig": [mark("pickaxe")],
        "mark_chop": [mark("axe")],
        "dust_trickle": dust_trickle(),
        "notes": notes(),
        "anvil_sparks": anvil_sparks(),
    }
    for symbol in SYMBOLS:
        states[f"engraving_{symbol}"] = [engraving(symbol)]
    out = dmi.Dmi(W, H)
    for name, frames in states.items():
        state = out.state(name)
        for frame in frames:
            state.frame(frame, delay=2 if name == "notes" else 1)
        if name == "anvil_sparks":
            state.loop = 1
    out.to_file(OUTPUT)
    falling = [rockfall(seed) for seed in range(4)]
    out = dmi.Dmi(BIG, BIG)
    state = out.state("rockfall", dirs=4)  # one fall for each way the effect may face
    state.loop = 1
    for moment in zip(*falling):
        for frame in moment:
            state.frame(frame)
    state.delays = [1] * state.framecount
    out.to_file(ROCKFALL)
    if args.preview:
        rows = list(states.values()) + falling
        sheet = Image.new("RGBA", ((BIG + 2) * len(falling[0]), (BIG + 2) * len(rows)), (45, 42, 40, 255))
        for row, frames in enumerate(rows):
            for i, frame in enumerate(frames):
                sheet.alpha_composite(frame, (i * (BIG + 2), row * (BIG + 2)))
        sheet.resize((sheet.width * 2, sheet.height * 2), Image.Resampling.NEAREST).save(args.preview)


if __name__ == "__main__":
    main()
