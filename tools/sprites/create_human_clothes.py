"""Fits the clothes and armour, which are drawn for dwarves, to humans. Their necks and
shoulders are three pixels higher, and their feet are no lower.

Each state "tunic_red" gets a state "tunic_red_human", which the game picks by itself for a
human (/mob/living/carbon/get_used_icon). What hangs below the waist is made longer, and what
ends above it moves up whole. States that are here already are made anew.

Run from the repository root after a change to what a dwarf wears:
    python3 tools/sprites/create_human_clothes.py [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

CLOTHING = os.path.join(HERE, "..", "..", "dwarfs", "icons", "mob", "clothing")
SUFFIX = "_human"
HIGHER = 3
SKIRT = 26  # The row, from the top, above which a skirt is made longer.


def fitted(image):
    """The picture for a human: all above the skirt goes up, and its last row fills the gap."""
    out = Image.new("RGBA", image.size)
    out.paste(image.crop((0, HIGHER, image.width, SKIRT)), (0, 0))
    row = image.crop((0, SKIRT - 1, image.width, SKIRT))
    for y in range(SKIRT - HIGHER, SKIRT):
        out.paste(row, (0, y))
    out.paste(image.crop((0, SKIRT, image.width, image.height)), (0, SKIRT))
    return out


def moved_up(image):
    out = Image.new("RGBA", image.size)
    out.paste(image, (0, -HIGHER))
    return out


# File: how it is fitted.
FILES = {"under": fitted, "suit": moved_up, "hands": moved_up}


def refit(name, fit):
    path = os.path.join(CLOTHING, name + ".dmi")
    sheet = dmi.Dmi.from_file(path)
    sheet.states = [state for state in sheet.states if not state.name.endswith(SUFFIX)]
    for state in list(sheet.states):
        if state.name.endswith("_goblin"):
            continue
        human = sheet.state(state.name + SUFFIX, dirs=state.dirs)
        human.frames = [fit(image) for image in state.frames]
        human.delays = list(state.delays)
    return path, sheet


def preview(sheets, path):
    pictures = [state.frames[0] for sheet in sheets for state in sheet.states if state.name.endswith(SUFFIX)]
    out = Image.new("RGBA", (32 * 8, 32 * -(-len(pictures) // 8)), (98, 104, 92, 255))
    for i, image in enumerate(pictures):
        out.alpha_composite(image, (i % 8 * 32, i // 8 * 32))
    out.resize((out.width * 4, out.height * 4), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save a picture of them here")
    parser.add_argument("--no-write", action="store_true", help="leave the .dmi files alone")
    args = parser.parse_args()
    made = [refit(name, fit) for name, fit in FILES.items()]
    if args.preview:
        preview([sheet for _, sheet in made], args.preview)
    if not args.no_write:
        for path, sheet in made:
            sheet.to_file(path)
            print("wrote", os.path.normpath(path))


if __name__ == "__main__":
    main()
