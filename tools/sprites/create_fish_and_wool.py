"""Makes the pictures of sheep, wool, shears, fish and fishing rods.

- animals.dmi: sheep_m, sheep_f (with and without _shorn) and sheep_lamb, standing and dead. They are the
  brown goats in a fleece, with a dark face and dark legs; the ewe has no horns. The shorn ones lose the
  outer curls. Run create_creature_gaits.py --only with their names afterwards for their movements.
- fishing.dmi: the rod, shears, wool, the fish, fillets and dishes. The rod, shears, wool, trout and catfish
  are Civ13's pictures, the first two with their wood and metal in template colours. The other fish
  are recoloured from them, and the dishes are put together from the game's own plates, pots and sticks.
- inhand/fishing_left.dmi and fishing_right.dmi: the rod and the shears in the hand.

Run from the repository root, with a Civ13 checkout at hand:
    python3 tools/sprites/create_fish_and_wool.py --civ13 ../Civ13 [--preview preview.png]
"""

import argparse
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
FLEECE = [(74, 66, 62), (112, 102, 94), (150, 140, 128), (184, 175, 160), (212, 204, 189), (232, 226, 212), (243, 239, 228)]
SHORN = [(84, 62, 56), (124, 96, 84), (160, 130, 114), (190, 160, 142), (211, 184, 166), (224, 201, 184), (232, 213, 198)]
FACE = [(26, 22, 24), (40, 34, 36), (54, 47, 48), (68, 60, 60), (84, 75, 74)]
SOUTH, NORTH, EAST, WEST = range(4)

# The face and the legs in each view: boxes left, top, right, bottom.
PARTS = {
    "m": {SOUTH: [(11, 9, 20, 17), (8, 27, 23, 31)], NORTH: [(8, 27, 23, 31)], EAST: [(23, 9, 31, 20), (0, 27, 31, 31)]},
    "f": {SOUTH: [(11, 7, 20, 16), (8, 27, 23, 31)], NORTH: [(8, 27, 23, 31)], EAST: [(23, 7, 31, 20), (0, 27, 31, 31)]},
    "baby": {SOUTH: [(11, 14, 20, 23), (8, 28, 23, 31)], NORTH: [(8, 28, 23, 31)], EAST: [(23, 12, 31, 21), (0, 28, 31, 31)]},
}


def pixels(image):
    return np.array(image.convert("RGBA"))


def is_horn(p):
    """The goats are brown and their horns grey or blue."""
    r, b = p[:, :, 0].astype(int), p[:, :, 2].astype(int)
    return (p[:, :, 3] > 0) & (b >= r) & (p[:, :, :3].sum(axis=2) > 150)


def ramp(p, where, colours, low, high):
    light = p[:, :, :3].astype(int).sum(axis=2)
    step = np.clip((light - low) * len(colours) / max(1, high - low), 0, len(colours) - 1).astype(int)
    p[where, :3] = np.array(colours, dtype=np.uint8)[step[where]]


def curls(p, fleece):
    """Lays small locks over the fleece, so that it does not look like a goat's smooth coat."""
    for y in range(1, 31):
        for x in range(1, 31):
            if not (fleece[y, x] and fleece[y + 1, x] and fleece[y, x - 1]):
                continue
            spot = (x + 3 * (y // 3 % 2)) % 6, y % 3
            change = {(1, 0): 14, (2, 0): 14, (4, 1): 0, (0, 1): -16, (3, 1): -16, (1, 2): -20, (2, 2): -20}.get(spot, 0)
            p[y, x, :3] = np.clip(p[y, x, :3].astype(int) + change, 0, 246)


def edge(solid):
    around = np.pad(solid, 1)
    return solid & ~(around[:-2, 1:-1] & around[2:, 1:-1] & around[1:-1, :-2] & around[1:-1, 2:])


def sheep(goat, kind, view, shorn):
    p = pixels(goat)
    if view == WEST:
        return Image.fromarray(np.array(sheep(goat.transpose(Image.FLIP_LEFT_RIGHT), kind, EAST, shorn))[:, ::-1])
    horn = is_horn(p)
    solid = p[:, :, 3] > 0
    dark = np.zeros((32, 32), bool)
    for left, top, right, bottom in PARTS[kind].get(view, []):
        dark[top:bottom + 1, left:right + 1] = True
    coat = solid & ~horn
    if kind == "f":
        # A ewe has no horns: what stood over the head is gone, and what lay on it is fleece.
        rows = np.arange(32)[:, None]
        gone = horn & (rows < np.argmax(coat.sum(axis=1) > 3) + 1)
        p[gone] = 0
        solid &= ~gone
        coat = solid
        horn &= False
    if shorn:
        off = edge(solid) & ~dark & (np.arange(32)[:, None] < 26) & ~horn
        p[off] = 0
        solid &= ~off
        coat &= ~off
    light = p[:, :, :3].astype(int).sum(axis=2)
    low, high = np.percentile(light[coat], 3), np.percentile(light[coat], 97)
    face = coat & dark
    fleece = coat & ~dark
    ramp(p, fleece, SHORN if shorn else FLEECE, low, high)
    ramp(p, face, FACE, low, high)
    if not shorn:
        curls(p, fleece & ~edge(solid))
    p[solid, 3] = 255
    return Image.fromarray(p)


def replace(sheet, name, frames):
    for old in [s for s in sheet.states if s.name == name and not s.movement]:
        sheet.states.remove(old)
    sheet.state(name, dirs=4 if len(frames) == 4 else 1).frames = frames


def draw_sheep(sheet):
    for kind, name in (("m", "sheep_m"), ("f", "sheep_f"), ("baby", "sheep_lamb")):
        goat = next(s for s in sheet.states if s.name == f"goat_brown_{kind}" and not s.movement)
        dead = sheet.get_state(f"goat_brown_{kind}_dead").frames[0]
        for shorn in (False, True) if kind != "baby" else (False,):
            tail = "_shorn" if shorn else ""
            replace(sheet, name + tail, [sheep(goat.frames[view], kind, view, shorn) for view in range(4)])
            replace(sheet, f"{name}{tail}_dead", [sheep(dead, kind, None, shorn)])


def tinted(picture, colours):
    """The picture on a ramp of other colours."""
    p = pixels(picture)
    solid = p[:, :, 3] > 60
    light = p[:, :, :3].astype(int).sum(axis=2)
    ramp(p, solid, colours, np.percentile(light[solid], 4), np.percentile(light[solid], 96))
    p[~solid] = 0
    p[solid, 3] = 255
    return Image.fromarray(p)


def template(picture, channel):
    """The picture in the template colours of one material: 0 is the first (red), 1 the second (green)."""
    p = pixels(picture)
    solid = p[:, :, 3] > 60
    light = p[:, :, :3].astype(int).sum(axis=2)
    low, high = np.percentile(light[solid], 4), np.percentile(light[solid], 96)
    shade = np.clip(np.rint(1 + (light - low) * 8 / max(1, high - low)), 1, 9).astype(np.uint8)
    p[~solid] = 0
    p[solid, :3] = 0
    p[solid, channel] = shade[solid] * 20
    p[solid, 3] = 255
    return Image.fromarray(p)


def rod(picture):
    """The wood in template colours, and the line as it is."""
    p = pixels(picture)
    r, g, b = (p[:, :, i].astype(int) for i in range(3))
    wood = (p[:, :, 3] > 60) & (r - b > 22)
    only = p.copy()
    only[~wood] = 0
    out = pixels(template(Image.fromarray(only), 0))
    line = (p[:, :, 3] > 60) & ~wood
    out[line] = p[line]
    out[line, 3] = 255
    return Image.fromarray(out)


def sized(picture, width, height):
    box = picture.getbbox()
    small = picture.crop(box).resize((width, height), Image.NEAREST)
    out = Image.new("RGBA", (32, 32))
    out.paste(small, ((32 - width) // 2, (32 - height) // 2))
    return out


def soup(picture):
    """What is in the bowl gets the colour of a pale fish broth."""
    p = pixels(picture)
    inside = (p[:, :, 3] > 0) & (p[:, :, 1] > 40)
    ramp(p, inside, BROTH, 200, 460)
    return Image.fromarray(p)


def over(under, top, x=0, y=0):
    out = under.convert("RGBA").copy()
    lay = Image.new("RGBA", out.size)
    lay.paste(top, (x, y))
    out.alpha_composite(lay)
    return out


PERCH = [(34, 38, 22), (74, 84, 38), (118, 126, 52), (160, 160, 74), (196, 188, 108), (222, 214, 160)]
PALE = [(92, 72, 78), (152, 124, 128), (196, 170, 170), (220, 200, 198), (236, 222, 218), (244, 236, 232)]
OLM = [(112, 74, 74), (176, 126, 120), (212, 164, 154), (228, 190, 178), (238, 210, 198), (244, 224, 214)]
FILLET = [(150, 92, 74), (196, 136, 110), (224, 172, 144), (236, 196, 170), (243, 215, 194), (248, 230, 214)]
BROTH = [(150, 138, 92), (178, 166, 116), (200, 190, 142), (218, 210, 170)]
COOKED = [(82, 44, 20), (122, 70, 30), (160, 98, 42), (190, 126, 58), (214, 156, 82), (232, 186, 114)]


def draw_items(civ13):
    icons = lambda *path: dmi.Dmi.from_file(os.path.join(civ13, "icons", *path))  # noqa: E731
    things, stuff, food = icons("obj", "items.dmi"), icons("obj", "materials.dmi"), icons("obj", "food", "food.dmi")
    species = icons("obj", "food", "fish_species.dmi")
    ours = dmi.Dmi.from_file(os.path.join(ICONS, "items", "food.dmi"))
    kitchen = dmi.Dmi.from_file(os.path.join(ICONS, "items", "kitchen.dmi"))
    parts = dmi.Dmi.from_file(os.path.join(ICONS, "items", "components.dmi"))
    of = lambda sheet, name: sheet.get_state(name).frames[0].convert("RGBA")  # noqa: E731
    trout, catfish = of(species, "trout"), of(species, "catfish")
    baked = tinted(sized(trout, 20, 9), COOKED)
    whole = {
        "trout": trout, "catfish": catfish, "perch": tinted(sized(trout, 17, 9), PERCH),
        "cave_fish": tinted(sized(of(food, "salmon"), 19, 9), PALE), "olm": tinted(sized(of(food, "rawfish"), 24, 6), OLM),
    }
    sheet = dmi.Dmi(32, 32)
    out = {
        "fishing_rod": rod(of(things, "fishing")),
        "shears": template(of(things, "coppershears"), 0),
        "wool": of(stuff, "woolpile"),
        **whole,
        "fillet": tinted(of(food, "fishfillet"), FILLET),
        # The skewer is a bare stick with a small fish on it.
        "fish_skewer": over(of(parts, "stick"), baked.rotate(45, Image.NEAREST)),
        "baked_fish": baked,
        "sheet_fish": over(over(of(kitchen, "sheet"), baked, 0, -4), baked, 2, 2),
        "fish_soup": soup(of(ours, "potato_soup")),
        "cooking_pot_fish_soup": soup(of(kitchen, "cooking_pot_potato_soup")),
        "hide_sheep": tinted(of(parts, "hide_goat_brown"), FLEECE),
    }
    for name, picture in out.items():
        sheet.state(name).frame(picture)
    return sheet


def draw_held(civ13):
    for side in ("left", "right"):
        source = dmi.Dmi.from_file(os.path.join(civ13, "icons", "mob", "items", f"{side}hand_weapons.dmi"))
        ours = dmi.Dmi.from_file(os.path.join(ICONS, "mob", "inhand", f"{side}hand.dmi"))
        sheet = dmi.Dmi(32, 32)
        sheet.state("fishing_rod", dirs=4).frames = [rod(f) for f in source.get_state("fishing").frames[:4]]
        sheet.state("shears", dirs=4).frames = [template(f, 0) for f in ours.get_state("chisel").frames[:4]]
        yield os.path.join("mob", "inhand", f"fishing_{side}.dmi"), sheet


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--civ13", default=os.path.join(HERE, "..", "..", "..", "Civ13"))
    parser.add_argument("--preview", help="a picture of everything drawn, instead of changing the icons")
    args = parser.parse_args()
    path = os.path.join("mob", "animals.dmi")
    animals = dmi.Dmi.from_file(os.path.join(ICONS, path))
    draw_sheep(animals)
    files = [(path, animals), (os.path.join("items", "fishing.dmi"), draw_items(args.civ13)), *draw_held(args.civ13)]
    if not args.preview:
        for name, sheet in files:
            sheet.to_file(os.path.join(ICONS, name))
        return
    rows = [[f for s in animals.states if s.name.startswith("sheep") and not s.movement and s.name.count("_") < 4 and len(s.frames) in (1, 4) for f in s.frames]]
    rows = [rows[0][i:i + 13] for i in range(0, len(rows[0]), 13)] + [[f for s in sheet.states for f in s.frames] for _, sheet in files[1:]]
    page = Image.new("RGBA", (max(map(len, rows)) * 96, len(rows) * 96), (96, 112, 84, 255))
    for y, row in enumerate(rows):
        for x, picture in enumerate(row):
            page.alpha_composite(picture.convert("RGBA").resize((96, 96), Image.NEAREST), (x * 96, y * 96))
    page.save(args.preview)


if __name__ == "__main__":
    main()
