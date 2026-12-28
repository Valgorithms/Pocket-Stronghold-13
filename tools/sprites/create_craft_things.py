"""Makes the pictures of dyeing, pottery, beekeeping, bone carving, gem setting and bookmaking.

- items/crafts.dmi: clay, pots, bone, trinkets, wax, honeycomb, the swarm, sheets, quires and codices.
- structures/crafts.dmi: the dyer's vat, kiln, hive, wild bees' nest, scribe's desk and bookcase.
  Nearly all of both are Civ13's pictures. Figurines, rings, amulets and totems are put into template colours, so that
  they show what they are made of, and the pots get an ash glaze.
- farming/growing.dmi, growable.dmi and seeds.dmi: the four dye plants, recoloured from the game's own crops.
- items/kitchen.dmi and structures/workshops.dmi: a sack and a quern with dye in them.
- palettes.dmi: bone and fired clay.

Run from the repository root, with a Civ13 checkout at hand:
    python3 tools/sprites/create_craft_things.py --civ13 ../Civ13 [--preview preview.png]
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
CLAY_STEPS = ["3a1712", "5a241b", "7a3426", "974432", "b0553e", "c4694c", "d57f5f", "e39a79", "efb898"]
BONE = ["3a2f22", "54452f", "6e5c40", "8c7854", "a8936c", "c2ae87", "d8c8a4", "e9ddc2", "f7f0de"]
GLAZE = (205, 188, 128)
CLAY = (176, 128, 104)
# Dye: its powder's colour.
DYES = {"blue": (62, 92, 190), "red": (178, 48, 52), "green": (56, 146, 92), "black": (58, 54, 66)}
# New plant: the crop it is made of, its dye, and which pixels change colour.
PLANTS = {
    "dimple_cup": ("plump_helmet", "blue", "purple"),
    "hide_root": ("turnip", "red", "root"),
    "blade_weed": ("onion", "green", "green"),
    "sliver_barb": ("pig_tail", "black", "all"),
}


def pixels(image):
    return np.array(image.convert("RGBA"))


def tint(image, colour, where=None):
    """The picture in one colour, as light and dark as it was."""
    p = pixels(image)
    light = p[:, :, :3].astype(float).mean(axis=2)
    if where is None:
        where = p[:, :, 3] > 0
    if not where.any():
        return image.convert("RGBA")
    share = light / max(np.percentile(light[where], 75), 1)
    new = np.clip(share[:, :, None] * np.array(colour, float), 0, 246)
    p[where, :3] = new[where].astype(np.uint8)
    return Image.fromarray(p)


def template(image):
    """The picture in the nine steps of the first template palette."""
    p = pixels(image)
    solid = p[:, :, 3] > 0
    light = p[:, :, :3].astype(float).mean(axis=2)
    low, high = light[solid].min(), light[solid].max()
    step = np.clip((light - low) / max(high - low, 1) * 8 + 0.5, 0, 8).astype(int)
    step = np.maximum(step, 1)
    p[solid, 0] = (20 * (step + 1))[solid]
    p[solid, 1:3] = 0
    p[solid, 3] = 255
    return Image.fromarray(p)


def glazed(pot):
    """An ash glaze runs down the pot and leaves its foot bare."""
    out = tint(pot, GLAZE)
    left, top, right, bottom = pot.getbbox()
    whole, glaze = pixels(pot), pixels(out)
    for x in range(left, right):
        edge = bottom - 3 - (x * 5 % 7 > 4)
        whole[top:edge, x] = glaze[top:edge, x]
    return Image.fromarray(whole)


def changed(plant, kind):
    """The pixels of a crop that take the dye's colour."""
    p = pixels(plant).astype(int)
    r, g, b, solid = p[:, :, 0], p[:, :, 1], p[:, :, 2], p[:, :, 3] > 0
    if kind == "purple":
        return solid & (b > g + 12)
    if kind == "root":
        return solid & (r > g + 8)
    if kind == "green":
        return solid & (g > r + 8)
    return solid


class Sheet:
    def __init__(self, path):
        self.path = os.path.join(ICONS, path)
        self.dmi = dmi.Dmi.from_file(self.path) if os.path.exists(self.path) else dmi.Dmi(32, 32)

    def get(self, name):
        return self.dmi.get_state(name)

    def put(self, name, frames, like=None):
        for old in [s for s in self.dmi.states if s.name == name]:
            self.dmi.states.remove(old)
        state = self.dmi.state(name)
        state.frames = [f.convert("RGBA") for f in (frames if isinstance(frames, list) else [frames])]
        if like is not None and like.delays:
            state.delays = list(like.delays)

    def save(self):
        self.dmi.to_file(self.path)


def draw(civ):
    def theirs(sheet, name):
        return dmi.Dmi.from_file(os.path.join(civ, "icons", sheet)).get_state(name)

    def whole(sheet, name):
        state = theirs(sheet, name)
        return list(state.frames), state

    made = []
    items = Sheet("items/crafts.dmi")
    pots = "obj/pottery_designs.dmi"
    for pot in ("jug", "cup", "bowl"):
        plain = theirs(pots, pot).frames[0]
        items.put(pot, plain)
        items.put(f"{pot}_glazed", glazed(plain))
    for tail in ("", "_2", "_3"):
        items.put(f"clay{tail}", tint(theirs("obj/materials.dmi", f"claylump{tail}").frames[0], CLAY))
    bone = theirs("obj/materials.dmi", "sheet-bone").frames[0]
    items.put("bone", tint(bone, (226, 212, 180)))
    poses = ("standing", "seated", "raised", "kneeling")
    for number, pose in enumerate(poses, 1):
        items.put(f"figurine_{number}", template(theirs("obj/statue_poses.dmi", f"figurine_{pose}").frames[0]))
    items.put("ring", template(theirs("obj/jewellery.dmi", "ring").frames[0]))
    items.put("ring_gem", theirs("obj/jewellery.dmi", "ring_gem").frames[0])
    items.put("amulet", template(theirs("obj/jewellery.dmi", "pendant").frames[0]))
    gem = theirs("obj/jewellery.dmi", "pendant_gem").frames[0]
    items.put("amulet_gem", gem)
    # On anything else the stone sits in the middle.
    middle = Image.new("RGBA", (32, 32))
    box = gem.getbbox()
    middle.paste(gem.crop(box), (16 - (box[2] - box[0]) // 2, 17))
    items.put("set_gem", middle)
    items.put("totem", template(theirs("obj/mining.dmi", "fossil_skull1").frames[0]))
    items.put("honeycomb", theirs("farming/bee_products.dmi", "honeycomb").frames[0])
    items.put("wax", theirs("farming/wild_bees.dmi", "beeswax").frames[0])
    cluster = pixels(theirs("farming/kept_hives.dmi", "swarm_cluster").frames[0])
    items.put("swarm", Image.fromarray(cluster))
    items.put("sheet", theirs("obj/bureaucracy.dmi", "paper").frames[0])
    items.put("quire", theirs("obj/bureaucracy.dmi", "paper_stack").frames[0])
    items.put("quire_written", theirs("obj/bureaucracy.dmi", "paper_stack_words").frames[0])
    for number, book in enumerate(("book10", "book11", "book12", "book13"), 1):
        items.put(f"codex_{number}", theirs("obj/library.dmi", book).frames[0])
    items.save()
    made.append(items)

    builds = Sheet("structures/crafts.dmi")
    builds.put("kiln", theirs("obj/workshop_machines.dmi", "lime_kiln").frames[0])
    builds.put("kiln_firing", *whole("obj/workshop_machines.dmi", "lime_kiln_on"))
    builds.put("hive", theirs("farming/kept_hives.dmi", "log_hive").frames[0])
    builds.put("hive_bees", *whole("farming/kept_hives.dmi", "log_hive_bees"))
    builds.put("nest", *whole("farming/wild_bees.dmi", "nest"))
    builds.put("bees", *whole("farming/wild_bees.dmi", "bee_swarm"))
    for books in range(6):
        builds.put(f"bookcase_{books}", theirs("obj/library.dmi", f"book-{books}").frames[0])
    desk = theirs("obj/structures.dmi", "good_desk").frames[0].convert("RGBA")
    quill = theirs("obj/library.dmi", "scrolls3").frames[0].convert("RGBA")
    paper = theirs("obj/bureaucracy.dmi", "paper_words").frames[0].convert("RGBA")
    ink = quill.crop((0, 0, 14, 32))
    top = desk.getbbox()[1]
    desk.alpha_composite(ink, (3, max(top + 5 - ink.getbbox()[3], 0)))
    sheet = paper.crop(paper.getbbox())
    sheet = sheet.resize((sheet.width - 2, 8), Image.NEAREST)
    desk.alpha_composite(sheet, (17, top + 1))
    builds.put("scribe_desk", desk)
    vat = theirs("obj/late_mining.dmi", "cyanide_vat").frames[0]
    p = pixels(vat)
    liquid = np.isin(p[:, :, 0], (0x74, 0x90, 0xAA)) & (np.arange(32)[:, None] < 11) & (p[:, :, 3] > 0)
    # An empty vat is dark inside, and the dye is laid over it in its own colour.
    over = np.zeros_like(p)
    over[liquid] = 255
    grey = p[:, :, :3].mean(axis=2)
    over[liquid, :3] = np.clip(grey[liquid] * 1.6, 150, 246)[:, None].astype(np.uint8)
    p[liquid, :3] = (p[liquid, :3] * np.array([0.45, 0.4, 0.38])).astype(np.uint8)
    builds.put("dye_vat", Image.fromarray(p))
    builds.put("dye_vat_dye", Image.fromarray(over))
    builds.save()
    made.append(builds)

    growing, growable, seeds = Sheet("farming/growing.dmi"), Sheet("farming/growable.dmi"), Sheet("farming/seeds.dmi")
    for name, (crop, dye, kind) in PLANTS.items():
        for stage in ("1", "2", "3", "4", "5", "cut"):
            frame = growing.get(f"{crop}-{stage}").frames[0]
            # The hole a root was pulled out of is earth.
            pulled = stage == "cut" and kind in ("root", "green")
            growing.put(f"{name}-{stage}", frame if pulled else tint(frame, DYES[dye], changed(frame, kind)))
        growing.put(f"{name}-dead", growing.get(f"{crop}-dead").frames[0])
        # An onion's harvest is its bulb, a blade weed's the whole plant.
        frame = growing.get("onion-5").frames[0].rotate(-35, center=(16, 24)) if crop == "onion" else growable.get(crop).frames[0]
        if crop == "onion":
            box = frame.getbbox()
            moved = Image.new("RGBA", (32, 32))
            moved.paste(frame.crop(box), (16 - (box[2] - box[0]) // 2, 16 - (box[3] - box[1]) // 2))
            frame = moved
        growable.put(name, tint(frame, DYES[dye], changed(frame, kind)))
        bag = seeds.get("seeds").frames[0]
        p = pixels(bag)
        # The seeds are the pale pixels in the mouth of the bag.
        pale = (p[:, :, 3] > 0) & (p[:, :, :3].min(axis=2) > 120)
        seeds.put(name, tint(bag, tuple(min(c + 30, 255) for c in DYES[dye]), pale))
    for sheet in (growing, growable, seeds):
        sheet.save()
        made.append(sheet)

    kitchen, workshops = Sheet("items/kitchen.dmi"), Sheet("structures/workshops.dmi")
    for sheet, full, empty, name in ((kitchen, "bag_flour", "bag", "bag_dye"), (workshops, "millstone_open_flour", "millstone_open", "millstone_open_dye")):
        flour, bare = sheet.get(full).frames[0], sheet.get(empty).frames[0]
        f = pixels(flour)
        powder = (f != pixels(bare)).any(axis=2) & (f[:, :, 3] > 0) & (f[:, :, :3].min(axis=2) > 120)
        for dye, colour in DYES.items():
            sheet.put(f"{name}_{dye}", tint(flour, colour, powder))
        sheet.save()
        made.append(sheet)

    palettes = Sheet("palettes.dmi")
    for name, steps in (("bone", BONE), ("clay", CLAY_STEPS)):
        strip = Image.new("RGBA", (9, 1))
        for x, colour in enumerate(steps):
            strip.putpixel((x, 0), tuple(int(colour[i:i + 2], 16) for i in (0, 2, 4)) + (255,))
        palettes.put(name, strip)
    palettes.save()
    return made


def preview(sheets, path):
    wanted = tuple(PLANTS) + ("bag_dye", "millstone_open_dye")
    frames = [s.frames[0] for sheet in sheets for s in sheet.dmi.states
              if os.path.basename(sheet.path) == "crafts.dmi" or s.name.startswith(wanted)]
    out = Image.new("RGBA", (12 * 100, (len(frames) + 11) // 12 * 100), (112, 108, 98, 255))
    for i, frame in enumerate(frames):
        out.alpha_composite(frame.convert("RGBA").resize((96, 96), Image.NEAREST), (i % 12 * 100, i // 12 * 100))
    out.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--civ13", required=True, help="a Civ13 checkout")
    parser.add_argument("--preview", help="also write an enlarged picture of them all here")
    args = parser.parse_args()
    sheets = draw(args.civ13)
    if args.preview:
        preview(sheets, args.preview)


if __name__ == "__main__":
    main()
