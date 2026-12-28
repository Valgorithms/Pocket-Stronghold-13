"""Draws what evil land needs (dwarfs/code/modules/fortress/evil_lands.dm, evil_fog.dm and risen_dead.dm).

- dwarfs/icons/effects/evil.dmi, stains: what foul rain leaves on somebody, in the four directions. It keeps to
  the pixels that every people's body covers, so it moves with the limbs. Pale: the game
  gives it the colour of the rain.
- dwarfs/icons/effects/evil_fog.dmi, puff1 to puff4: one puff of a bank of fog, 160x160, thinning out to nothing
  at its edge. Pale as well.
- dwarfs/icons/structures/grave.dmi, mound1 to mound3: a grave of fresh earth with a stone at its head.

Run from the repository root, after create_limb_masks.py if a body changed:
    python3 tools/sprites/create_evil.py [--preview preview.png]
"""

import argparse
import os
import random
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402
from create_limb_masks import BODIES, limb_pixels  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
PUFF = 160
# Fresh earth, from the shade to the light.
EARTH = ((58, 40, 30), (78, 55, 40), (98, 71, 50), (117, 87, 61), (136, 104, 74))
# Field stone, likewise.
STONE = ((62, 62, 64), (84, 84, 85), (108, 108, 107), (132, 131, 127))


def common_body():
    """For each direction, the pixels of skin every people has."""
    common = [np.ones((32, 32), bool) for _ in range(4)]
    for body in BODIES.values():
        limbs = limb_pixels(body)
        for way in range(4):
            skin = np.zeros((32, 32), bool)
            for (_limb, direction), found in limbs.items():
                if direction == way:
                    for x, y in found:
                        skin[y, x] = True
            common[way] &= skin
    return common


def stains(body, seed):
    """Spatters and a few runs down from them."""
    rng = random.Random(seed)
    pixels = np.zeros((32, 32, 4), np.uint8)
    pixels[:, :, :3] = 255
    spots = [(x, y) for y, x in zip(*np.nonzero(body))]

    def dab(x, y, alpha):
        if 0 <= x < 32 and 0 <= y < 32 and body[y, x]:
            pixels[y, x, 3] = max(pixels[y, x, 3], alpha)

    for _ in range(13):
        x, y = rng.choice(spots)
        dab(x, y, 190)
        for dx, dy in ((1, 0), (0, 1), (1, 1), (-1, 0), (0, -1)):
            if rng.random() < 0.55:
                dab(x + dx, y + dy, rng.choice((110, 140, 165)))
        if rng.random() < 0.45:
            for down in range(1, rng.randint(3, 5)):
                dab(x, y + down, 170 - 25 * down)
    return Image.fromarray(pixels)


def puff(seed):
    """A wide, soft cloud, thickest in the middle and gone long before its edge."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:PUFF, 0:PUFF] - (PUFF - 1) / 2
    thick = np.exp(-(x ** 2 + (y * 1.15) ** 2) / (2 * 27 ** 2)) * 0.55
    light = np.zeros((PUFF, PUFF))
    for number in range(16):
        angle, out = number * 2.4 + rng.uniform(-0.7, 0.7), 40 * np.sqrt((number + 0.3) / 16) * rng.uniform(0.7, 1.1)
        cx, cy, size = np.cos(angle) * out, np.sin(angle) * out * 0.8, rng.uniform(10, 19)
        cloud = np.exp(-(((x - cx) ** 2 + ((y - cy) * 1.2) ** 2) / (2 * size ** 2)))
        thick += cloud * rng.uniform(0.08, 0.3)
        light += cloud * (cy * -0.012 + rng.uniform(-0.3, 0.3))
    far = np.clip(np.hypot(x, y) / (PUFF / 2 - 2), 0, 1)
    alpha = (1 - np.exp(-0.95 * thick)) * (1 - far ** 2) ** 2
    shade = np.clip(232 + 24 * light, 205, 255)
    pixels = np.zeros((PUFF, PUFF, 4), np.uint8)
    pixels[:, :, 0] = pixels[:, :, 1] = pixels[:, :, 2] = shade.round()
    pixels[:, :, 3] = (alpha * 235).round()
    return Image.fromarray(pixels)


def mound(seed):
    """A low heap of loose earth, lit from above, with a rough stone at its head."""
    rng = random.Random(seed)
    pixels = np.zeros((32, 32, 4), np.uint8)
    middle_x, middle_y, half_x, half_y = 15.5, 20.0, 8.0, 9.0
    wobble = [rng.uniform(-0.1, 0.1) for _ in range(14)]
    for y in range(32):
        for x in range(32):
            across, down = (x - middle_x) / half_x, (y - middle_y) / half_y
            turn = (np.arctan2(down, across) / (2 * np.pi) + 0.5) * 14
            low, part = int(turn) % 14, turn - int(turn)
            far = (abs(across) ** 3 + abs(down) ** 3) ** (1 / 3) + wobble[low] * (1 - part) + wobble[(low + 1) % 14] * part
            if far > 1.12:
                continue
            level = 2.7 - down * 0.9 - across * 0.3 - far * 1.1 + rng.uniform(-0.45, 0.45)
            # The earth thins out into the grass, crumb by crumb.
            solid = 255 if far < 0.84 else 215 if far < 0.96 else rng.choice((0, 0, 120, 170))
            pixels[y, x] = (*EARTH[max(0, min(4, round(level)))], solid)
    for _ in range(7):  # clods, light above and dark below
        x, y = rng.randint(11, 20), rng.randint(15, 24)
        pixels[y, x, :3], pixels[y + 1, x, :3] = EARTH[3], EARTH[1]
    lean = rng.choice((-1, 0, 1))
    for y in range(6, 14):  # the stone, a little askew
        wide = (2, 3, 4, 4, 4, 4, 4, 4)[y - 6]
        left = 16 - wide + (lean if y < 9 else 0)
        for x in range(left, left + 2 * wide):
            level = 3 if y == 6 or (x == left and y < 11) else 1 if x == left + 2 * wide - 1 or y > 12 else 2
            if rng.random() < 0.16:
                level -= 1
            pixels[y, x] = (*STONE[level], 255)
    return Image.fromarray(pixels)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    options = parser.parse_args()
    bodies = common_body()

    icon = dmi.Dmi(32, 32)
    state = icon.state("stains", dirs=4)
    state.frames = [stains(body, 40 + way) for way, body in enumerate(bodies)]
    icon.to_file(os.path.join(ICONS, "effects", "evil.dmi"))

    fog = dmi.Dmi(PUFF, PUFF)
    for number in range(1, 5):
        fog.state(f"puff{number}").frame(puff(number))
    fog.to_file(os.path.join(ICONS, "effects", "evil_fog.dmi"))

    graves = dmi.Dmi(32, 32)
    for number in range(1, 4):
        graves.state(f"mound{number}").frame(mound(number))
    graves.to_file(os.path.join(ICONS, "structures", "grave.dmi"))

    if options.preview:
        grass = dmi.Dmi.from_file(os.path.join(ICONS, "turf", "grass.dmi"))
        ground = next(s for s in grass.states if s.name == "blight-255").frames[0].convert("RGBA")
        picture = Image.new("RGBA", (640, 224))
        for x in range(0, 640, 32):
            for y in range(0, 224, 32):
                picture.paste(ground, (x, y))
        for number in range(4):
            shown = fog.states[number].frames[0].copy()
            shown.putalpha(shown.getchannel("A").point(lambda a: a * 200 // 255))
            tint = Image.new("RGBA", shown.size, ((163, 146, 114), (195, 204, 210), (117, 128, 108), (163, 146, 114))[number] + (255,))
            tinted = Image.fromarray((np.array(shown).astype(int) * np.array(tint) // 255).astype(np.uint8))
            picture.alpha_composite(tinted, (PUFF * number, 0))
        for way in range(4):
            body = np.zeros((32, 32, 4), np.uint8)
            body[bodies[way]] = (188, 150, 120, 255)
            picture.alpha_composite(Image.fromarray(body), (32 * way, 176))
            dirt = np.array(state.frames[way]).copy()
            dirt[:, :, :3] = (110, 42, 42)
            picture.alpha_composite(Image.fromarray(dirt), (32 * way, 176))
        for number in range(3):
            picture.alpha_composite(graves.states[number].frames[0], (160 + 40 * number, 176))
        picture.resize((picture.width * 4, picture.height * 4), 0).save(options.preview)


if __name__ == "__main__":
    main()
