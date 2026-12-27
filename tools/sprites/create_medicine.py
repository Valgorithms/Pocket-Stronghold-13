"""Makes the hospital's pictures: splints, soap, crutches, wooden limbs and the surgery table.

Run from the repository root, with a checkout of Civ13/Civ13 beside it or named:
    python3 tools/sprites/create_medicine.py --civ13 ../Civ13 [--preview preview.png]

Splints, soap and the wooden arm and leg are Civ13's own pictures. The arm and leg are moved to
where a dwarf's limbs are. The crutch is the game's stick with a padded bar across its end, and
the table is the wooden table under a sheet; both keep the wood palette of what they come from.
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE)]

import dmi  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
DIRS = ("S", "N", "E", "W")
SHEET, SHEET_SHADE, SHEET_LINE = (232, 226, 212, 255), (204, 196, 180, 255), (150, 140, 126, 255)
PAD, PAD_SHADE = (214, 200, 172, 255), (170, 152, 124, 255)
WOOD, WOOD_SHADE = (180, 0, 0, 255), (92, 0, 0, 255)  # Replaced below by the stick's own two tones.


def read(path):
    return dmi.Dmi.from_file(path)


def frame(source, state, way=0):
    found = source.get_state(state)
    return found.frames[way if found.dirs > 1 else 0].convert("RGBA")


def moved(picture, x, y):
    out = Image.new("RGBA", picture.size)
    out.paste(picture, (x, y))
    return out


def stick_tones(stick):
    """The light and the dark tone of the stick."""
    tones = sorted({colour for _, colour in stick.getcolors() if colour[3]}, key=sum)
    return tones[-1], tones[0]


def crutch_item(stick):
    out = stick.copy()
    corner = max((x - y, x, y) for x in range(32) for y in range(32) if stick.getpixel((x, y))[3])
    x, y = corner[1] - 1, corner[2] + 1
    for step in range(-4, 5):
        for deep in range(3):
            spot = (x + step + (deep + 1) // 2, y + step - deep // 2)
            if 0 <= spot[0] < 32 and 0 <= spot[1] < 32:
                out.putpixel(spot, PAD_SHADE if deep == 1 or abs(step) == 4 else PAD)
    return out


def crutch_held(way, left):
    """A crutch from under the arm to the ground. The far hand's is behind the body."""
    out = Image.new("RGBA", (32, 32))
    near = "W" if left else "E"
    x = {"S": 22 if left else 8, "N": 8 if left else 22, "E": 18 if left else 13, "W": 18 if left else 13}[way]
    if way in ("E", "W") and way != near:
        for y in range(25, 30):
            out.putpixel((x, y), WOOD_SHADE)
        return out
    for y in range(15, 31):
        out.putpixel((x, y), WOOD_SHADE if y > 25 else WOOD)
    wide = 1 if way in ("E", "W") else 2
    for step in range(-wide, wide + 1):
        out.putpixel((x + step, 13), PAD)
        out.putpixel((x + step, 14), PAD_SHADE)
    return out


def dwarf_leg(peg):
    """The peg shortened from the top: its cup comes down onto the shaft."""
    box = peg.getbbox()
    if not box:
        return peg  # The far leg is behind the near one.
    top = box[1]
    out = peg.copy()
    out.paste((0, 0, 0, 0), (0, 0, 32, top + 3))
    out.paste(peg.crop((0, top, 32, top + 4)), (0, top + 3))
    return out


def surgery_table(table):
    out = table.copy()
    for y in range(1, 26):
        for x in range(5, 27):
            edge = x in (5, 26) or y == 25
            out.putpixel((x, y), SHEET_LINE if edge else SHEET_SHADE if y > 21 or (x * 7 + y * 3) % 29 == 0 else SHEET)
    return out


def add(target, name, frames):
    state = target.state(name, dirs=len(frames))
    for picture in frames:
        state.frame(picture)


def main():
    global WOOD, WOOD_SHADE
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--civ13", default=os.path.join(HERE, "..", "..", "..", "Civ13"))
    parser.add_argument("--preview")
    args = parser.parse_args()
    civ13 = lambda *path: read(os.path.join(args.civ13, "icons", *path))  # noqa: E731

    parts = read(os.path.join(ICONS, "items", "components.dmi"))
    limbs = civ13("mob", "human_races", "masks", "prosthesis.dmi")
    stick = frame(parts, "stick")
    WOOD, WOOD_SHADE = stick_tones(stick)

    items = dmi.Dmi(32, 32)
    add(items, "splint", [frame(civ13("obj", "wooden_splint.dmi"), "wooden_splint")])
    for size in range(1, 5):
        add(items, f"soap_{size}", [frame(civ13("obj", "items.dmi"), f"soap_lard_{size}")])
    add(items, "crutch", [crutch_item(stick)])
    add(items, "wooden_arm", [frame(limbs, "arm_wood")])
    add(items, "wooden_leg", [frame(limbs, "pegleg")])

    held = []
    for side in ("left", "right"):
        sheet = dmi.Dmi(32, 32)
        splint = civ13("mob", "items", f"{side}hand_wooden_splint.dmi")
        add(sheet, "splint", [frame(splint, "wooden_splint", way) for way in range(4)])
        add(sheet, "crutch", [crutch_held(way, side == "left") for way in DIRS])
        held.append((f"medicine_{side}.dmi", sheet))

    worn = dmi.Dmi(32, 32)
    for side in ("l", "r"):
        arms = [frame(limbs, f"arm_wood_{side}", way) for way in range(4)]
        legs = [frame(limbs, f"pegleg_{side}", way) for way in range(4)]
        add(worn, f"human_{side}_arm", arms)
        add(worn, f"human_{side}_leg", legs)
        out = 1 if side == "l" else -1
        add(worn, f"dwarf_{side}_arm", [moved(arm, step, 2) for arm, step in zip(arms, (out, -out, 0, 0))])
        add(worn, f"dwarf_{side}_leg", [dwarf_leg(leg) for leg in legs])

    table = dmi.Dmi(32, 32)
    add(table, "surgery_table", [surgery_table(frame(read(os.path.join(ICONS, "structures", "wood_table.dmi")), "wood_table-0"))])

    files = [(("items", "medicine.dmi"), items), (("mob", "wooden_limbs.dmi"), worn), (("structures", "surgery_table.dmi"), table)]
    files += [(("mob", "inhand", name), sheet) for name, sheet in held]
    for path, sheet in files:
        sheet.to_file(os.path.join(ICONS, *path))
    if args.preview:
        rows = [[f for state in sheet.states for f in state.frames] for _, sheet in files]
        page = Image.new("RGBA", (max(map(len, rows)) * 128, len(rows) * 128), (90, 110, 90, 255))
        for y, row in enumerate(rows):
            for x, picture in enumerate(row):
                page.alpha_composite(picture.convert("RGBA").resize((128, 128), Image.NEAREST), (x * 128, y * 128))
        page.save(args.preview)


if __name__ == "__main__":
    main()
