"""Draws the elves: their bodies, ears, wounds and clothes, all cut from what is here for humans.

An elf is two pixels taller than a human, all of it leg, and narrower across the shoulders, the waist and the
limbs. So every picture of a human goes through the same two steps: slimmed() takes one column out of each side,
and lengthened() moves what is above the thighs up and makes the legs longer. Clothes go the same way as
the body, so they fit it.

- icons/mob/human_parts_greyscale.dmi: elf_head_m, elf_chest_f, elf_r_arm and so on.
- icons/mob/human_face.dmi: elf_ears, which the game lays over the hair (dwarfs/code/unsorted/elf.dm).
- icons/mob/dam_mob.dmi: the wounds, elf_head_10 and so on.
- dwarfs/icons/mob/wooden_limbs.dmi: wooden arms and legs.
- icons/mob/mob.dmi: handcuff1_elf.
- dwarfs/icons/mob/clothing/*.dmi: "tunic_red_elf" for every "tunic_red". The game picks it by itself for an elf
  (/mob/living/carbon/get_used_icon). Hats and what hangs on the back or the belt are moved by the game instead.

Run from the repository root, after create_human_clothes.py and create_medicine.py and before create_limb_masks.py:
    python3 tools/sprites/create_elves.py [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

ROOT = os.path.join(HERE, "..", "..")
MOB = os.path.join(ROOT, "icons", "mob")
GAME = os.path.join(ROOT, "dwarfs", "icons", "mob")
SUFFIX = "_elf"
SIZE = 32
HIGHER = 2   # How much taller than a human.
THIGH = 24   # The row of a human's thigh that is drawn again to make the leg longer.
SOUTH, NORTH, EAST, WEST = range(4)
# The outline, the shade and the light of a human's skin before it gets its colour.
SKIN = {"#": (218, 180, 178, 255), "+": (234, 217, 220, 255), "@": (255, 255, 255, 255)}


def slimmed(image, facing):
    """Without the column in the middle of each half, or side on without the one in front of the arm."""
    out = Image.new("RGBA", image.size)
    if facing in (SOUTH, NORTH):
        out.paste(image.crop((0, 0, 13, SIZE)), (1, 0))
        out.paste(image.crop((14, 0, 17, SIZE)), (14, 0))
        out.paste(image.crop((18, 0, SIZE, SIZE)), (17, 0))
    elif facing == EAST:
        out.paste(image.crop((0, 0, 16, SIZE)), (0, 0))
        out.paste(image.crop((17, 0, SIZE, SIZE)), (16, 0))
    else:
        out.paste(image.crop((0, 0, 14, SIZE)), (1, 0))
        out.paste(image.crop((15, 0, SIZE, SIZE)), (15, 0))
    return out


def raised(image):
    out = Image.new("RGBA", image.size)
    out.paste(image, (0, -HIGHER))
    return out


def lengthened(image):
    """All above the thigh goes up, and the thigh fills the gap."""
    out = Image.new("RGBA", image.size)
    out.paste(image.crop((0, HIGHER, SIZE, THIGH)), (0, 0))
    row = image.crop((0, THIGH, SIZE, THIGH + 1))
    for y in range(THIGH - HIGHER, THIGH):
        out.paste(row, (0, y))
    out.paste(image.crop((0, THIGH, SIZE, SIZE)), (0, THIGH))
    return out


# How each kind of picture is fitted: the head keeps its width, so that every hair style and hat sits on it.
def whole(image, facing):
    return slimmed(lengthened(image), facing)


def upper(image, facing):
    return slimmed(raised(image), facing)


def head(image, facing):
    return raised(image)


def feet(image, facing):
    return slimmed(image, facing)


PARTS = {
    "head_m": head, "head_f": head, "chest_m": whole, "chest_f": whole, "r_arm": upper, "l_arm": upper,
    "r_hand": upper, "l_hand": upper, "r_leg": whole, "l_leg": whole,
}
CLOTHES = {"under": whole, "suit": upper, "hands": upper, "feet": feet}

# The ears from the front; the other one is its mirror image, and from behind they are in the shade. Then side on,
# looking east. Each has its leftmost column and top row.
EAR_FRONT = (9, 3, (
    "#..",
    "#@#",
    ".#@",
    "..#",
))
EAR_SIDE = (12, 2, (
    "#...",
    "#@#.",
    ".#@#",
    ".#+#",
    "..#.",
))


def ears(facing):
    out = Image.new("RGBA", (SIZE, SIZE))
    left, top, rows = EAR_FRONT if facing in (SOUTH, NORTH) else EAR_SIDE
    for y, row in enumerate(rows, top):
        for x, mark in enumerate(row, left):
            if mark == ".":
                continue
            value = SKIN["+" if facing == NORTH and mark == "@" else mark]
            if facing in (SOUTH, NORTH):
                out.putpixel((x, y), value)
                out.putpixel((30 - x, y), value)
            else:
                out.putpixel((x if facing == EAST else 31 - x, y), value)
    return out


def refit(sheet, name, new_name, fit):
    """Adds state new_name, made from the human's state name."""
    old = sheet.get_state(name)
    state = sheet.state(new_name, dirs=old.dirs)
    for i, image in enumerate(old.frames):
        state.frames.append(fit(image, i % old.dirs))
    state.delays = list(old.delays)


def opened(folder, name, is_mine):
    path = os.path.join(folder, name)
    sheet = dmi.Dmi.from_file(path)
    sheet.states = [state for state in sheet.states if not is_mine(state.name)]
    return path, sheet


def draw_bodies():
    path, sheet = opened(MOB, "human_parts_greyscale.dmi", lambda name: name.startswith("elf_"))
    for part, fit in PARTS.items():
        refit(sheet, "human_" + part, "elf_" + part, fit)
    return path, sheet


def draw_ears():
    path, sheet = opened(MOB, "human_face.dmi", lambda name: name == "elf_ears")
    state = sheet.state("elf_ears", dirs=4)
    state.frames = [ears(facing) for facing in range(4)]
    return path, sheet


def draw_wounds():
    path, sheet = opened(MOB, "dam_mob.dmi", lambda name: name.startswith("elf_"))
    for name in [state.name for state in sheet.states if state.name.startswith("human_")]:
        fit = head if "_head_" in name else upper if "_arm_" in name else whole
        refit(sheet, name, "elf_" + name[len("human_"):], fit)
    return path, sheet


def draw_wooden_limbs():
    path, sheet = opened(GAME, "wooden_limbs.dmi", lambda name: name.startswith("elf_"))
    for name in [state.name for state in sheet.states if state.name.startswith("human_")]:
        refit(sheet, name, "elf_" + name[len("human_"):], upper if name.endswith("_arm") else whole)
    return path, sheet


def draw_handcuffs():
    path, sheet = opened(MOB, "mob.dmi", lambda name: name == "handcuff1_elf")
    refit(sheet, "handcuff1", "handcuff1_elf", upper)
    return path, sheet


def draw_clothes(name, fit):
    path, sheet = opened(os.path.join(GAME, "clothing"), name + ".dmi", lambda state: state.endswith(SUFFIX))
    names = [state.name for state in sheet.states]
    for state in names:
        if state.endswith(("_goblin", "_human")):
            continue
        # Boots are the same for dwarves and humans.
        refit(sheet, state + "_human" if state + "_human" in names else state, state + SUFFIX, fit)
    return path, sheet


def tinted(image, colour):
    out = image.copy()
    for y in range(SIZE):
        for x in range(SIZE):
            value = image.getpixel((x, y))
            out.putpixel((x, y), tuple(value[i] * colour[i] // 255 for i in range(3)) + (value[3],))
    return out


def preview(sheets, path):
    """Both bodies, bare and in each piece of clothing."""
    skin = (255, 224, 209)
    parts, face = sheets["bodies"], sheets["ears"]
    outfits = [None] + [(name, state.name) for name in CLOTHES for state in sheets[name].states if state.name.endswith(SUFFIX)]
    out = Image.new("RGBA", (SIZE * 8, SIZE * len(outfits)), (98, 104, 92, 255))
    for row, outfit in enumerate(outfits):
        for column in range(8):
            facing, sex = column % 4, "mf"[column // 4]
            person = Image.new("RGBA", (SIZE, SIZE))
            for part in ("chest_" + sex, "head_" + sex, "l_leg", "r_leg", "l_arm", "r_arm", "l_hand", "r_hand"):
                person.alpha_composite(tinted(parts.get_state("elf_" + part).frames[facing], skin))
            if outfit:
                person.alpha_composite(sheets[outfit[0]].get_state(outfit[1]).frames[facing])
            person.alpha_composite(tinted(face.get_state("elf_ears").frames[facing], skin))
            out.alpha_composite(person, (column * SIZE, row * SIZE))
    out.resize((out.width * 5, out.height * 5), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save a picture of them here")
    parser.add_argument("--no-write", action="store_true", help="leave the .dmi files alone")
    args = parser.parse_args()
    made = {"bodies": draw_bodies(), "ears": draw_ears(), "wounds": draw_wounds(), "wooden": draw_wooden_limbs(),
            "handcuffs": draw_handcuffs()}
    made |= {name: draw_clothes(name, fit) for name, fit in CLOTHES.items()}
    if args.preview:
        preview({name: sheet for name, (_, sheet) in made.items()}, args.preview)
    if not args.no_write:
        for path, sheet in made.values():
            sheet.to_file(path)
            print("wrote", os.path.normpath(path))


if __name__ == "__main__":
    main()
