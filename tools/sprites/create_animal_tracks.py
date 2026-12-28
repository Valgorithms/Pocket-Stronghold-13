"""Draws dwarfs/icons/effects/animal_tracks.dmi: the tracks wild animals leave (wildlife/animal_tracks.dm).

- hoof: the split hooves of goats and sheep, left and right in turn.
- bird: a chicken's three toes and one behind.
- paw: a bear's broad pads with the claws before them.
- claws: small holes in two rows, where a spider or a crab went.
- foot: a troll's big bare feet.
- each also as <name>_blood, with drops of blood in and beside them.

A track is pressed into the ground: a dark hollow with a lighter rim on the side away from the light. All four
directions; the picture for north is drawn, the others are turned.

Run from the repository root:
    python3 tools/sprites/create_animal_tracks.py [--preview preview.png]
"""

import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

OUTPUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "effects", "animal_tracks.dmi")
SIZE = 32
HOLLOW = (30, 21, 16, 225)
SOFT = (42, 30, 22, 170)
RIM = (190, 164, 124, 150)
BLOOD = ((142, 24, 22, 240), (104, 14, 16, 225))

# Each print from above, going north: '#' the hollow, '+' its softer edge.
PRINTS = {
    "hoof": (
        "##.##",
        "##.##",
        "##.##",
        "##.##",
        "+#.#+",
    ),
    "bird": (
        "#..#..#",
        ".#.#.#.",
        "..###..",
        "...#...",
        "...+...",
    ),
    "paw": (
        "#.#.#.#",
        ".......",
        "##.#.##",
        ".+###+.",
        ".#####.",
        ".#####.",
        "..+++..",
    ),
    "claws": (
        "##",
        "##",
        "+.",
    ),
    "foot": (
        "#.##..",
        "#.##.+",
        ".####+",
        "######",
        "+####.",
        ".####.",
        ".####.",
        ".+##+.",
    ),
}
# Where the prints stand: the column and row of the top left corner.
PLACES = {
    "hoof": ((9, 2), (17, 9), (9, 17), (17, 24)),
    "bird": ((8, 4), (17, 13), (8, 22)),
    "paw": ((7, 3), (18, 18)),
    "claws": ((8, 2), (6, 9), (8, 16), (6, 24), (22, 5), (24, 13), (22, 20), (24, 27)),
    "foot": ((7, 3), (19, 19)),
}
DROPS = (
    (14, 5), (15, 5), (14, 6), (15, 6), (23, 13), (23, 14), (13, 15), (14, 15), (13, 16), (14, 16),
    (15, 16), (14, 17), (7, 23), (8, 23), (15, 27), (16, 27), (15, 28), (16, 28), (14, 28),
)


def north(kind, bloody):
    image = Image.new("RGBA", (SIZE, SIZE))
    pixels = image.load()
    for number, (left, top) in enumerate(PLACES[kind]):
        rows = PRINTS[kind]
        if number % 2:
            rows = [row[::-1] for row in rows]  # the other foot
        for y, row in enumerate(rows):
            for x, mark in enumerate(row):
                if mark != ".":
                    pixels[left + x, top + y] = HOLLOW if mark == "#" else SOFT
    if bloody:
        for number, (x, y) in enumerate(DROPS):
            pixels[x, y] = BLOOD[number % 3 == 2]
    return image


def rim(image):
    """The lighter edge under every hollow. It is added after turning, so that the light stays where it is."""
    pixels = image.load()
    done = image.copy()
    out = done.load()
    for x in range(SIZE):
        for y in range(1, SIZE):
            if not pixels[x, y][3] and pixels[x, y - 1] in (HOLLOW, SOFT):
                out[x, y] = RIM
    return done


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    parsed = parser.parse_args()
    sheet = dmi.Dmi(SIZE, SIZE)
    turns = (Image.Transpose.ROTATE_180, None, Image.Transpose.ROTATE_270, Image.Transpose.ROTATE_90)  # south, north, east, west
    shown = []
    for kind in PRINTS:
        for bloody in (False, True):
            state = sheet.state(kind + ("_blood" if bloody else ""), dirs=4)
            drawn = north(kind, bloody)
            for turn in turns:
                picture = rim(drawn if turn is None else drawn.transpose(turn))
                state.frame(picture)
                shown.append(picture)
    sheet.to_file(OUTPUT)
    if parsed.preview:
        big = Image.new("RGBA", (8 * SIZE, len(PRINTS) * SIZE), (112, 84, 58, 255))
        for number, picture in enumerate(shown):
            big.alpha_composite(picture, (number % 8 * SIZE, number // 8 * SIZE))
        big.resize((big.width * 5, big.height * 5), Image.Resampling.NEAREST).save(parsed.preview)


if __name__ == "__main__":
    main()
