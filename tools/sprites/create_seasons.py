"""Draws the seasons of the surface, from the summer pictures in the same files.

In dwarfs/icons/farming/growing_tree_96x96.dmi, for every apple-N and pine-N (and apple-ripe):
- apple-N-spring: blossom among the leaves.
- apple-N-autumn: the leaves turned, light where the light falls.
- apple-N-winter: no leaves, bare branches with snow along them.
- apple-N-bare: no leaves and no snow, for evil land.
- pine-N-winter: snow on the boughs. A pine looks the same the rest of the year.
In dwarfs/icons/turf/grass.dmi:
- autumn-N: grass-N gone dry and yellow, its earth edge as it was.
- blight-N: grass-N grey and withered, for evil land.
In dwarfs/icons/effects/motion.dmi:
- leaves_apple_autumn: the falling leaves of an apple tree in autumn.

The summer pictures are kept as they are. A tree sways in every season as in create_sway.py,
so run that one first after redrawing a tree, and then this one.

Run from the repository root:
    python3 tools/sprites/create_seasons.py [--preview preview.png]
"""

import argparse
import math
import os
import random
import re
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402
from create_sway import DELAY, FRAMES, bend  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
TREES = os.path.join(ICONS, "farming", "growing_tree_96x96.dmi")
GRASS = os.path.join(ICONS, "turf", "grass.dmi")
MOTION = os.path.join(ICONS, "effects", "motion.dmi")

# The leaves of an apple tree, from the deepest shade to the light, and what they turn to.
AUTUMN_LEAVES = {
    (12, 46, 68): (84, 34, 34),
    (19, 76, 76): (122, 52, 36),
    (30, 111, 80): (161, 78, 38),
    (51, 152, 75): (201, 116, 46),
    (90, 197, 79): (226, 158, 72),
}
BLOSSOM = ((246, 222, 226), (236, 194, 204), (214, 160, 178))
AUTUMN_GRASS = {
    (113, 165, 61): (176, 158, 74),
    (102, 153, 51): (164, 144, 66),
    (93, 138, 49): (149, 130, 60),
    (78, 118, 36): (128, 112, 50),
    (63, 99, 26): (109, 97, 42),
    (66, 109, 24): (115, 101, 43),
    (63, 93, 32): (106, 92, 44),
    (56, 77, 34): (94, 80, 42),
}
BLIGHT_GRASS = {
    (113, 165, 61): (126, 129, 101),
    (102, 153, 51): (118, 121, 94),
    (93, 138, 49): (108, 110, 87),
    (78, 118, 36): (93, 95, 74),
    (63, 99, 26): (80, 82, 63),
    (66, 109, 24): (84, 86, 66),
    (63, 93, 32): (78, 79, 62),
    (56, 77, 34): (69, 69, 55),
}
BARK = ((57, 31, 33), (93, 44, 40), (138, 72, 54), (191, 111, 74))
SNOW = (224, 231, 238)
SNOW_SHADE = (196, 209, 222)
APPLES = {(225, 47, 58), (236, 83, 92), (188, 33, 47), (239, 128, 134)}
SEASONAL = re.compile(r"-(spring|autumn|winter|bare)$")


def recolour(pixels, colours):
    out = pixels.copy()
    for old, new in colours.items():
        out[(pixels[:, :, :3] == old).all(axis=2) & (pixels[:, :, 3] > 0), :3] = new
    return out


def drawn(pixels):
    return pixels[:, :, 3] > 0


def is_leaf(pixels):
    """Leaves are greener or bluer than they are red, wood is not."""
    red, green, blue = (pixels[:, :, i].astype(int) for i in range(3))
    return drawn(pixels) & ((green > red) | (blue > red))


def blossoming(pixels, seed):
    """Clusters of blossom, thicker where the light falls."""
    rng = random.Random(seed)
    out = pixels.copy()
    leaf = is_leaf(pixels)
    spots = [(x, y) for y, x in zip(*np.nonzero(leaf))]
    for _ in range(max(3, len(spots) // 16)):
        x, y = rng.choice(spots)
        light = int(pixels[y, x, 1])
        if light < 100 and rng.random() < 0.7:
            continue
        for dx, dy, shade in ((0, 0, 0), (1, 0, 1), (0, 1, 1), (-1, 0, 0), (0, -1, 0), (1, 1, 2)):
            if (dx or dy) and rng.random() < 0.35:
                continue
            px, py = x + dx, y + dy
            if 0 <= px < 96 and 0 <= py < 96 and leaf[py, px]:
                out[py, px, :3] = BLOSSOM[min(2, shade + (light < 100))]
    return out


def bare(pixels, seed, snow=0.45):
    """The tree without its leaves: its trunk, with branches where the crown was, and snow along so much of them."""
    rng = random.Random(seed)
    leaf = is_leaf(pixels)
    red = (pixels[:, :, None, :3] == np.array(sorted(APPLES))).all(axis=3).any(axis=2)
    leaf |= red & drawn(pixels)
    out = pixels.copy()
    out[leaf] = 0
    ys, xs = np.nonzero(leaf)
    if len(ys) < 400:  # a young tree has branches already
        return snow_along(out, rng, snow)
    top, bottom, left, right = ys.min(), ys.max(), xs.min(), xs.max()
    middle_x, middle_y = (left + right) / 2, (top + bottom) / 2
    half_x, half_y = (right - left) / 2 - 1, (bottom - top) / 2 - 1
    wood = drawn(out)
    # Where the trunk goes into the crown, at its narrowest.
    neck = next(y for y in range(bottom, 0, -1) if leaf[y].any() and wood[y].any() and not leaf[y + 3:].any())
    row = np.nonzero(wood[neck + 2])[0]
    foot_x, wide = row.mean(), len(row)
    out[:neck + 1][wood[:neck + 1]] = 0
    strokes = []
    high = neck - top

    def grow(x, y, way, length, thick, depth):
        """One branch, up from (x, y), and the two or three it ends in."""
        end = way * 0.55 if depth < 2 else way  # the big ones bend back up
        for step in range(round(length)):
            share = step / length
            strokes.append((x, y, thick * (1 - 0.3 * share), depth))
            lean = way + (end - way) * share
            x += math.sin(lean)
            y -= math.cos(lean)
            if ((x - middle_x) / half_x) ** 2 + ((y - middle_y) / half_y) ** 2 > 1 and y < neck - high * 0.3:
                return
        if depth == 4:
            return
        for side in (-1, 1):
            grow(x, y, max(-1.5, min(1.5, end + side * rng.uniform(0.3, 0.55))),
                 length * rng.uniform(0.6, 0.85), thick * 0.62, depth + 1)

    for way, far in ((-0.95, 0.42), (-0.35, 0.44), (0.3, 0.46), (0.9, 0.4)):
        grow(foot_x + way * wide * 0.3, neck + 3, way + rng.uniform(-0.08, 0.08), high * far, wide * 0.42, 0)
    # The thin ones first, so that the thick ones lie over them.
    for x, y, thick, _depth in sorted(strokes, key=lambda stroke: stroke[2]):
        first = round(x - thick / 2)
        last = max(first, round(x + thick / 2) - 1)
        for px in range(first, last + 1):
            share = (px - first) / max(1, last - first)
            shade = BARK[1] if last == first else BARK[0 if share < 0.3 else 1 if share < 0.65 else 2]
            if 0 <= px < 96 and 0 <= round(y) < 96:
                out[round(y), px] = (*shade, 255)
    return snow_along(out, rng, snow, below=neck)


def snow_along(pixels, rng, share, below=96):
    """Snow on what faces the sky."""
    out = pixels.copy()
    solid = drawn(pixels)
    for y, x in zip(*np.nonzero(solid)):
        if y and not solid[y - 1, x] and y < below and rng.random() < share:
            out[y, x, :3] = SNOW if rng.random() < 0.75 else SNOW_SHADE
    return out


def snowy_pine(pixels, seed):
    """Snow on the light side of the boughs: the lightest green, and some of the next under it."""
    rng = random.Random(seed)
    out = pixels.copy()
    leaf = is_leaf(pixels)
    light = leaf & (pixels[:, :, 1] >= 140)
    for y, x in zip(*np.nonzero(light)):
        above = y and leaf[y - 1, x] and not light[y - 1, x]
        if above or not leaf[y - 1, x]:
            out[y, x, :3] = SNOW
        elif rng.random() < 0.55:
            out[y, x, :3] = SNOW_SHADE
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    options = parser.parse_args()

    trees = dmi.Dmi.from_file(TREES)
    trees.states = [state for state in trees.states if not SEASONAL.search(state.name)]
    shown = []
    for summer in list(trees.states):
        kind = summer.name.split("-")[0]
        if kind not in ("apple", "pine"):
            continue
        pixels = np.array(summer.frames[0].convert("RGBA"))
        pixels[pixels[:, :, 3] == 0] = 0
        if kind == "apple":
            looks = {"spring": blossoming(pixels, summer.name),
                     "autumn": recolour(pixels, AUTUMN_LEAVES),
                     "winter": bare(pixels, summer.name),
                     "bare": bare(pixels, summer.name, 0)}
        else:
            looks = {"winter": snowy_pine(pixels, summer.name)}
        for season, look in looks.items():
            still = Image.fromarray(look)
            state = trees.state(f"{summer.name}-{season}")
            state.frames = [still] + [bend(still, number) for number in range(1, FRAMES)]
            state.delays = [DELAY] * FRAMES
            shown.append((state.name, still))
    trees.to_file(TREES)

    grass = dmi.Dmi.from_file(GRASS)
    grass.states = [state for state in grass.states if not state.name.startswith(("autumn-", "blight-"))]
    for look, colours in (("autumn", AUTUMN_GRASS), ("blight", BLIGHT_GRASS)):
        for summer in list(grass.states):
            if summer.name.startswith("grass-"):
                state = grass.state(summer.name.replace("grass-", f"{look}-"))
                state.frames = [Image.fromarray(recolour(np.array(summer.frames[0].convert("RGBA")), colours))]
    grass.to_file(GRASS)

    motion = dmi.Dmi.from_file(MOTION)
    motion.states = [state for state in motion.states if state.name != "leaves_apple_autumn"]
    summer = next(state for state in motion.states if state.name == "leaves_apple")
    state = motion.state("leaves_apple_autumn")
    state.frames = [Image.fromarray(recolour(np.array(frame.convert("RGBA")), AUTUMN_LEAVES)) for frame in summer.frames]
    state.delays = list(summer.delays)
    motion.to_file(MOTION)

    if options.preview:
        seasons = ("spring", "autumn", "winter", "bare")
        ground = {"spring": (70, 110, 50), "autumn": (118, 104, 48), "winter": (206, 214, 222), "bare": (118, 121, 94)}
        picture = Image.new("RGBA", (96 * 8, 96 * 5), (70, 110, 50, 255))
        for row, season in enumerate((*seasons, "pine")):
            picks = [still for name, still in shown if (name.startswith("pine") if row == 4 else name.startswith("apple") and name.endswith(season))]
            picture.paste(Image.new("RGBA", (96 * 8, 96), (*ground.get(season, ground["winter"]), 255)), (0, 96 * row))
            for column, still in enumerate(picks):
                picture.alpha_composite(still, (96 * column, 96 * row))
        picture.resize((picture.width * 2, picture.height * 2), 0).save(options.preview)


if __name__ == "__main__":
    main()
