"""Draws dwarfs/icons/ui/sneaking.dmi: the eye among the alerts of somebody who sneaks, on the
stone disc the other alerts of the fortress have (dwarfs/icons/ui/alerts.dmi).

- "hidden": the eye is shut, and dull;
- "watched": it is half open;
- "noticed": it is wide open.

Run from the repository root:
    python3 tools/sprites/create_sneaking.py [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE)]

import dmi  # noqa: E402

UI = os.path.join(HERE, "..", "..", "dwarfs", "icons", "ui")

INKS = {
    "d": "7a3a10",  # the shade under a line
    "o": "c8621a",  # a line in the dull metal of the disc's arrow
    "y": "ffc21f",  # a bright line
    "w": "efe2c0",  # the white of the eye
    "s": "c2b08a",  # and its shade under the lid
    "i": "b5481a",  # the iris
    "b": "1d1513",  # the pupil
    "l": "fff2b0",  # a glint
}

EYES = {
    "hidden": [
        "....................",
        "....................",
        "....................",
        "....................",
        "o..................o",
        "oo................oo",
        "doo..............ood",
        ".dooo..........oood.",
        "..ddoooo....oooodd..",
        "....ddoooooooodd....",
        "...o..dddddddd..o...",
        "..oo...o....o...oo..",
        "..d...oo....oo...d..",
        "......d......d......",
    ],
    "watched": [
        "....................",
        "....................",
        "....................",
        "......oooooooo......",
        "...oooooooooooooo...",
        "..ooooddddddddoooo..",
        ".oooddssiibbiissdooo",
        "ooddsswwiibbiiwwssoo",
        ".oowwwwwwiiiiwwwwoo.",
        "..ddoowwwwwwwwoodd..",
        "....ddoooooooodd....",
        "......dddddddd......",
        "....................",
        "....................",
    ],
    "noticed": [
        "......yyyyyyyy......",
        "...yyyyddddddyyyy...",
        "..yyddssiiiissddyy..",
        ".yydsswiiiiiiwssdyy.",
        ".ydswwiilbbiiiwwsdy.",
        "yydwwwiibbbbiiwwwdyy",
        "yywwwwiibbbbiiwwwwyy",
        ".yywwwiiibbiiiwwwyy.",
        "..yywwwiiiiiiwwwyy..",
        "...yyywwiiiiwwyyy...",
        "....ddyyyyyyyydd....",
        "......dddddddd......",
        "....................",
        "....................",
    ],
}


def disc():
    alerts = dmi.Dmi.from_file(os.path.join(UI, "alerts.dmi"))
    return next(state for state in alerts.states if state.name == "king_sense").frames[0].convert("RGBA")


def eye(name):
    picture = disc()
    # The runes across the middle would show round the eye.
    stone = picture.getpixel((16, 12))
    for x in range(4, 28):
        for y in range(9, 23):
            if picture.getpixel((x, y))[3] and 5 < x < 27:
                picture.putpixel((x, y), stone)
    rows = EYES[name]
    for y, row in enumerate(rows):
        for x, ink in enumerate(row):
            if ink != ".":
                value = INKS[ink]
                picture.putpixel((6 + x, 9 + y), tuple(int(value[i:i + 2], 16) for i in (0, 2, 4)) + (255,))
    return picture


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview")
    arguments = parser.parse_args()
    sheet = dmi.Dmi(32, 32)
    for name in EYES:
        sheet.state(name).frame(eye(name))
    sheet.to_file(os.path.join(UI, "sneaking.dmi"))
    if arguments.preview:
        big = Image.new("RGBA", (len(EYES) * 272, 272), "#1b1b1b")
        for i, name in enumerate(EYES):
            picture = eye(name).resize((256, 256), Image.NEAREST)
            big.paste(picture, (i * 272 + 8, 8), picture)
        big.save(arguments.preview)


if __name__ == "__main__":
    main()
