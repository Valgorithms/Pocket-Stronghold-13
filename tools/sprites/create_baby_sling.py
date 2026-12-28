"""Draws baby_sling.dmi: a baby in a sling, laid over the clothes of whoever carries it
(dwarfs/code/modules/fortress/families.dm). It is still, and has the four ways a person faces.

Run from the repository root:
    python3 tools/sprites/create_baby_sling.py [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "mob", "baby_sling.dmi")

COLOURS = {
    "o": (74, 62, 52, 255),     # the edge of the cloth
    "c": (176, 156, 124, 255),  # cloth
    "l": (200, 182, 150, 255),  # cloth in the light
    "d": (138, 118, 92, 255),   # cloth in the shade
    "s": (226, 180, 146, 255),  # the baby's face
    "e": (70, 48, 40, 255),     # its closed eyes
    "h": (122, 84, 52, 255),    # its hair
}

# Left column and top row of each drawing on the tile, by the way the carrier faces.
FACINGS = (
    # south: the baby sits upright in the sling, on the chest
    (12, 15, (
        "d......d",
        ".d.oo.d.",
        "..ohho..",
        ".ohssho.",
        ".oesseo.",
        "oolsslo.",
        "olccccdo",
        ".occcdo.",
        "..oddo..",
        "...oo...",
    )),
    # north: only the straps show
    (12, 17, (
        "......d.",
        ".....d..",
        "....d...",
        "...d....",
        "..d.....",
        ".d......",
        "dd......",
    )),
    # east: the baby is before the chest, looking back at its carrier
    (15, 15, (
        "d......",
        ".d.oo..",
        "..ohho.",
        ".oshhho",
        ".oeshho",
        ".olssco",
        ".olcccd",
        "dolccdo",
        "..oddo.",
        "...oo..",
    )),
)


def draw(left, top, rows):
    image = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, letter in enumerate(row):
            if letter != ".":
                image.putpixel((left + x, top + y), COLOURS[letter])
    return image


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview")
    args = parser.parse_args()
    south, north, east = (draw(*facing) for facing in FACINGS)
    west = east.transpose(Image.FLIP_LEFT_RIGHT)
    sheet = dmi.Dmi(32, 32)
    state = sheet.state("sling", dirs=4)
    for frame in (south, north, east, west):
        state.frame(frame)
    sheet.to_file(OUT)
    if args.preview:
        view = Image.new("RGBA", (128, 32), (60, 90, 60, 255))
        for i, frame in enumerate((south, north, east, west)):
            view.alpha_composite(frame, (i * 32, 0))
        view.resize((1024, 256), Image.NEAREST).save(args.preview)


if __name__ == "__main__":
    main()
