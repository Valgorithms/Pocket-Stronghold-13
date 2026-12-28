"""Adds what a crop leaves behind to dwarfs/icons/farming/growing.dmi, as "<species>-cut".

It is made out of the crop's own picture of itself fully grown: stubble or a stump, all cut off
at one height with pale ends, or the hole that a root was pulled out of. A bush that is picked
again and again is as small as it was half grown.

Run from the repository root, again after changing a grown plant:
    python3 tools/sprites/create_cut_plants.py [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

FILE = os.path.join(HERE, "..", "..", "dwarfs", "icons", "farming", "growing.dmi")
SIZE = 32
# How many rows of pixels are left standing.
CUT = {"barley": 5, "cave_wheat": 5, "cotton": 6, "pig_tail": 4, "plump_helmet": 4, "dimple_cup": 4, "sliver_barb": 4}
SOWN_THICK = ("barley", "cave_wheat")
PULLED = ("turnip", "carrot", "potato", "onion", "hide_root", "blade_weed")
PICKED = ("sweet_pod",)
HOLE, EARTH, CLOD = (44, 30, 26), (92, 66, 48), (122, 90, 64)


def pale(colour, share):
    return tuple(int(c + (light - c) * share) for c, light in zip(colour[:3], (244, 232, 200))) + (255,)


def cut(grown, left, thick):
    """The plant with everything above its lowest rows gone. The cut is ragged and its ends are pale. One sown thick
    stands in tufts, with the earth between them."""
    out = Image.new("RGBA", grown.size)
    ground = grown.getbbox()[3]
    for x in range(SIZE):
        if thick and x % 6 > 2 + x // 6 % 2:
            continue
        top = ground - left + (x * 7 % 5 > 2) - (x * 5 % 7 > 4)
        for y in range(top, ground):
            colour = grown.getpixel((x, y))
            if colour[3]:
                out.putpixel((x, y), pale(colour, 0.45) if y == top else colour)
    return out


def pulled(grown):
    """A hole with loose earth round it, and a leaf or two that tore off."""
    out = Image.new("RGBA", grown.size)
    box = grown.getbbox()
    middle, ground = (box[0] + box[2]) // 2, box[3] - 3
    for dx, dy, colour in [(dx, 0, HOLE) for dx in range(-2, 3)] + [(dx, -1, HOLE) for dx in range(-1, 2)] + [
            (-3, 0, EARTH), (-4, 1, EARTH), (-3, 1, CLOD), (-2, 1, EARTH), (0, 1, EARTH), (1, 1, CLOD), (2, 1, EARTH), (3, 0, CLOD),
            (4, 1, EARTH), (3, -1, EARTH), (-3, -1, CLOD), (-2, -1, EARTH), (2, -1, CLOD)]:
        out.putpixel((middle + dx, ground + dy), colour + (255,))
    leaves = [c for c in (grown.getpixel((x, y)) for y in range(box[1], (box[1] + box[3]) // 2) for x in range(box[0], box[2])) if c[3]]
    for (dx, dy), colour in zip(((5, 0), (6, 0), (6, -1), (-6, 0), (-5, 0)), (leaves[0], leaves[len(leaves) // 2], leaves[-1], leaves[1], leaves[len(leaves) // 3])):
        out.putpixel((middle + dx, ground + dy), colour)
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview")
    args = parser.parse_args()
    sheet = dmi.Dmi.from_file(FILE)
    every = (*CUT, *PULLED, *PICKED)
    page = Image.new("RGB", (len(every) * SIZE, 2 * SIZE), (92, 70, 54))
    for i, species in enumerate(every):
        grown = sheet.get_state(species + "-5").frames[0].convert("RGBA")
        if species in CUT:
            picture = cut(grown, CUT[species], species in SOWN_THICK)
        elif species in PULLED:
            picture = pulled(grown)
        else:
            picture = sheet.get_state(species + "-3").frames[0].convert("RGBA")
        for state in [state for state in sheet.states if state.name == species + "-cut"]:
            sheet.states.remove(state)
        sheet.state(species + "-cut").frame(picture)
        page.paste(grown, (i * SIZE, 0), grown)
        page.paste(picture, (i * SIZE, SIZE), picture)
    sheet.to_file(FILE)
    if args.preview:
        page.resize((page.width * 5, page.height * 5), Image.NEAREST).save(args.preview)


if __name__ == "__main__":
    main()
