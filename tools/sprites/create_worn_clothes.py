"""Makes dwarfs/icons/items/worn_clothes.dmi: the marks on worn clothes, and cloth scraps.

- worn, threadbare, tattered, rags: a swatch of cloth in the lower right corner of the item's
  picture, a little more gone each time. It says how the item is, whatever the item looks like.
- scraps: three torn pieces of cloth.

Run from the repository root:
    python3 tools/sprites/create_worn_clothes.py [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "items", "worn_clothes.dmi")

# o edge, a cloth, b its shaded side, t loose thread
MARK_COLOURS = {"o": "33241d", "a": "e9ddc3", "b": "bfab86", "t": "e9ddc3"}
MARKS = {
    "worn": [
        "ooooooooo",
        "oaaaaaabo",
        "oaaaaaabo",
        "oaaaaaabo",
        "oaaaaaabo",
        "oaaaaabbo",
        "oabobbbbo",
        "ooo.oooo.",
        ".......t.",
    ],
    "threadbare": [
        "ooooooooo",
        "oaaaaaabo",
        "oaaooaabo",
        "oaao.oabo",
        "oaao.oabo",
        "oaaaoabbo",
        "obobabobo",
        "oo.oboooo",
        "....o..t.",
    ],
    "tattered": [
        "ooooooooo",
        "oaaaaaao.",
        "oaaaaao..",
        "oaaaabo..",
        "oaaaoo...",
        "oabbo..t.",
        "obbo.....",
        "ooo..t...",
        ".........",
    ],
    "rags": [
        "ooooo....",
        "oaaao..t.",
        "oabo.....",
        "oao...t..",
        "oo.......",
        "....t....",
        ".t.....t.",
        ".........",
        ".........",
    ],
}

# Each scrap: its outline, the side in shade, and its tones (edge, cloth, shade).
SCRAPS = [
    ([(4, 11), (8, 8), (11, 10), (15, 6), (19, 9), (18, 13), (20, 17), (14, 17), (11, 20), (8, 17), (5, 17), (6, 14)],
     [(20, 17), (14, 17), (11, 20), (8, 17), (14, 14), (18, 13)], ("6d5550", "cdbcae", "a99389")),
    ([(14, 13), (20, 10), (23, 12), (28, 10), (27, 15), (29, 19), (24, 20), (21, 24), (18, 21), (14, 22), (15, 18)],
     [(29, 19), (24, 20), (21, 24), (18, 21), (22, 18), (27, 15)], ("7a5a3c", "c49a68", "9c7549")),
    ([(6, 20), (10, 16), (14, 18), (18, 16), (19, 21), (22, 24), (17, 25), (13, 28), (10, 25), (5, 26), (7, 23)],
     [(22, 24), (17, 25), (13, 28), (10, 25), (14, 23), (19, 21)], ("8a7672", "f4ecdf", "cfc0b4")),
]


def paint(rows, colours, left, top):
    """A 32 by 32 picture with rows drawn from left, top."""
    out = Image.new("RGBA", (32, 32))
    for y, row in enumerate(rows):
        for x, letter in enumerate(row):
            if letter != ".":
                out.putpixel((left + x, top + y), rgb(colours[letter]))
    return out


def rgb(colour):
    return tuple(int(colour[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def scraps():
    """Flat torn pieces, one over the other, each with a darker edge and a shaded side."""
    out = Image.new("RGBA", (32, 32))
    draw = ImageDraw.Draw(out)
    for outline, shade, (edge, cloth, dark) in SCRAPS:
        draw.polygon(outline, fill=rgb(cloth))
        draw.polygon(shade, fill=rgb(dark))
        draw.line(outline + outline[:1], fill=rgb(edge))
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview")
    args = parser.parse_args()
    sheet = dmi.Dmi(32, 32)
    for name, rows in MARKS.items():
        sheet.state(name).frame(paint(rows, MARK_COLOURS, 22, 22))
    sheet.state("scraps").frame(scraps())
    sheet.to_file(OUT)
    if args.preview:
        items = os.path.dirname(OUT)
        shown = [("clothing/under.dmi", "tunic_white"), ("clothing/under.dmi", "tunic_black"),
                 ("clothing/feet.dmi", "boots"), ("clothing/gloves.dmi", "leather_gloves")]
        view = Image.new("RGBA", (5 * 192, 4 * 192), (70, 60, 50, 255))
        for column, mark in enumerate(sheet.states):
            for row, (path, state) in enumerate(shown):
                base = [s for s in dmi.Dmi.from_file(os.path.join(items, path)).states if s.name == state][0].frames[0]
                picture = Image.new("RGBA", (32, 32))
                if mark.name != "scraps":
                    picture.alpha_composite(base)
                picture.alpha_composite(mark.frames[0])
                view.alpha_composite(picture.resize((192, 192), 0), (column * 192, row * 192))
        view.save(args.preview)


if __name__ == "__main__":
    main()
