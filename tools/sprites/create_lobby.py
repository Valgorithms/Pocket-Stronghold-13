"""Draws dwarfs/icons/ui/lobby.dmi and lobby_notice.dmi: the boards of the lobby screen.

Run from the repository root:
    python3 tools/sprites/create_lobby.py [--preview preview.png]

Every button is a timber board on two chains, with a picture in a dark recess and its name in
the letters the windows use for their headings (tgui's dwarf theme has the same colours). A
board says with its picture and its words what it does, never with its colour alone. Its
states are <name>, <name>_highlighted (the mouse is over it) and <name>_disabled. The notice
is the board the lobby writes news on.

Add a button in BUTTONS and its picture in PICTURES, then put it on the screen in
code/_onclick/hud/new_player.dm. The preview shows the boards over the title picture.
"""

import argparse
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

ROOT = os.path.join(HERE, "..", "..")
FOLDER = os.path.join(ROOT, "dwarfs", "icons", "ui")
FONT = os.path.join(ROOT, "html", "fontloader", "fonts", "retroville.woff")

WIDE, TALL = 164, 36  # a board
CHAIN = 10  # the chains above it, up to the board it hangs from
NOTICE = (164, 200)

OUTLINE = (20, 13, 8)
GRAIN = -7
# fill, top edge, bottom edge, straps, letters
PLAIN = ((55, 37, 23), (86, 60, 37), (36, 24, 15), (128, 97, 52), (230, 188, 104))
OVER = ((78, 54, 33), (116, 82, 50), (50, 34, 21), (190, 146, 70), (252, 222, 146))
OFF = ((43, 39, 34), (58, 53, 47), (30, 27, 23), (78, 71, 60), (128, 118, 102))
RECESS = (24, 17, 11)
INK = (226, 214, 192)

# name: (words, picture)
BUTTONS = {
    "play": ("Play", "mountain"),
    "not_ready": ("Not ready", "box"),
    "ready": ("Ready", "tick"),
    "migrate": ("Migrate", "cart"),
    "watch": ("Watch", "eye"),
    "character": ("Character", "dwarf"),
    "settings": ("Settings", "gear"),
    "wiki": ("Wiki", "book"),
    "vote": ("Vote", "ballot"),
}

# # the letters' colour, + half of it, o bone white
PICTURES = {
    "mountain": """
..................
.........##.......
........####......
........#oo#......
.......#ooo+#.....
.......##o++#.....
..#...####+++#....
.###..#####++#....
.#+######+++++#...
####+####++++++#..
#####+###+++++++#.
#######++++##+++##
######+++####++++#
######++######+++#
#####+++##..##+++#
#####+++##..##+++#
#####+++##..##+++#
..................
""",
    "box": """
..................
..................
..##############..
..#............#..
..#............#..
..#............#..
..#............#..
..#............#..
..#............#..
..#............#..
..#............#..
..#............#..
..#............#..
..#............#..
..#............#..
..##############..
..................
..................
""",
    "tick": """
..................
...............oo.
..###########.ooo.
..#..........ooo..
..#.........ooo...
..#........ooo#...
..#.......ooo.#...
..#oo....ooo..#...
..#ooo..ooo...#...
..#.oooooo....#...
..#..oooo.....#...
..#...oo......#...
..#...........#...
..#...........#...
..#...........#...
..#############...
..................
..................
""",
    "cart": """
..................
..................
....######........
...#oooooo###.....
..#oooooooooo#....
..#o+ooooo+oo#....
..#o+ooooo+oo#....
..#o+ooooo+oo#....
..#o+ooooo+oo#....
.##############...
.#++++++++++++###.
.##############..#
...####...####....
..#+..+#.#+..+#...
..#.##.#.#.##.#...
..#+..+#.#+..+#...
...####...####....
..................
""",
    "eye": """
..................
..................
..................
..................
......######......
....##oooooo##....
...#ooo####ooo#...
..#ooo##++##ooo#..
.#ooo##+..+##ooo#.
.#ooo##+..+##ooo#.
..#ooo##++##ooo#..
...#ooo####ooo#...
....##oooooo##....
......######......
..................
..................
..................
..................
""",
    "dwarf": """
......######......
....##+++++###....
...#++######++#...
...############...
..##############..
..#oooooooooooo#..
..#oo..oooo..oo#..
..#oo..oooo..oo#..
..#ooooo++ooooo#..
..+#oo##++##oo#+..
..+############+..
..+####....####+..
...+##########+...
...+##########+...
....+########+....
.....+######+.....
......+####+......
........##........
""",
    "gear": """
..................
.......####.......
.......####.......
...##.######.##...
..############+...
..#####++#####+...
...###+..+####....
..###+....+###+...
.####......####+..
.####......####+..
..###+....+###+...
...###+..+####....
..#####++#####+...
..############+...
...##.######.##...
.......####.......
.......####.......
..................
""",
    "book": """
..................
..................
..#####....#####..
.#ooooo#..#ooooo#.
.#ooooo+##+ooooo#.
.#o+++o+##+o+++o#.
.#ooooo+##+ooooo#.
.#o+++o+##+o+++o#.
.#ooooo+##+ooooo#.
.#o+++o+##+o+++o#.
.#ooooo+##+ooooo#.
.#o++oo+##+o++oo#.
.#ooooo+##+ooooo#.
.#######+++######.
.+++++++##++++++..
........##........
..................
..................
""",
    "ballot": """
..................
.....oooooooo.....
.....o......o.....
.....o.oo.o.o.....
.....o..oo..o.....
.....o.o..o.o.....
.....o......o.....
..##.o......o.##..
..#############+..
..#++++++++++++#..
.################.
.#++++++++++++++#.
.#++++++++++++++#.
.#+++++####+++++#.
.#+++++####+++++#.
.#++++++++++++++#.
.################.
..................
""",
}


def tone(colour, by):
    return tuple(max(0, min(255, part + by)) for part in colour)


def mixed(a, b, part):
    return tuple(round(x + (y - x) * part) for x, y in zip(a, b))


def chains(picture, xs, top, bottom):
    """Two chains from top to bottom: a link seen from the front, then one from the side."""
    draw = ImageDraw.Draw(picture)
    light, dark = (112, 104, 94), (52, 47, 42)
    for x in xs:
        for y in range(bottom, top - 1, -1):
            link = (bottom - y) % 10
            if link < 6:
                for side in (x, x + 5):
                    draw.point((side, y), light if side == x else dark)
                if link in (0, 5):
                    draw.line((x + 1, y, x + 4, y), dark if link == 0 else light)
            if link >= 5 or link == 0:
                draw.line((x + 2, y, x + 3, y), light)


def plank(picture, left, top, wide, tall, colours):
    """A timber board with a strap at each end."""
    fill, high, low, strap, _ = colours
    draw = ImageDraw.Draw(picture)
    right, bottom = left + wide - 1, top + tall - 1
    draw.rounded_rectangle((left, top, right, bottom), 2, OUTLINE)
    draw.rectangle((left + 1, top + 1, right - 1, bottom - 1), fill)
    draw.line((left + 2, top + 1, right - 2, top + 1), high)
    draw.line((left + 2, bottom - 1, right - 2, bottom - 1), low)
    # a few lines of grain, hardly darker than the board
    for i, (start, length) in enumerate(((0.12, 0.3), (0.55, 0.34), (0.3, 0.42), (0.08, 0.22), (0.66, 0.2))):
        y = top + 5 + round(i * (tall - 10) / 4)
        draw.line((left + round(wide * start), y, left + round(wide * (start + length)), y), tone(fill, GRAIN))
    for x in (left + 1, right - 4):
        draw.rectangle((x, top + 1, x + 3, bottom - 1), strap)
        draw.line((x, top + 1, x, bottom - 1), tone(strap, 24))
        draw.line((x + 3, top + 1, x + 3, bottom - 1), tone(strap, -34))
        for y in (top + 4, bottom - 5):
            draw.rectangle((x + 1, y, x + 2, y + 1), tone(strap, -60))


def pictogram(picture, left, top, name, colour, off):
    marks = {"#": colour, "+": mixed(colour, RECESS, 0.5), "o": mixed(INK, RECESS, 0.55) if off else INK}
    for y, row in enumerate(PICTURES[name].split()):
        for x, mark in enumerate(row):
            if mark in marks:
                picture.putpixel((left + x, top + y), marks[mark] + (255,))


def words(picture, text, left, middle, colour):
    font = ImageFont.truetype(FONT, 16)
    draw = ImageDraw.Draw(picture)
    draw.fontmode = "1"  # the letters are made of whole pixels
    top = middle - 11
    draw.text((left + 1, top + 1), text, OUTLINE, font)
    draw.text((left, top), text, colour, font)
    return left + font.getlength(text)


def button(text, art, colours, off=False):
    picture = Image.new("RGBA", (WIDE, TALL + CHAIN))
    chains(picture, (16, WIDE - 22), 0, CHAIN)
    plank(picture, 0, CHAIN, WIDE, TALL, colours)
    draw = ImageDraw.Draw(picture)
    draw.rectangle((7, CHAIN + 6, 30, CHAIN + TALL - 7), RECESS)
    draw.line((7, CHAIN + TALL - 7, 30, CHAIN + TALL - 7), colours[1])
    pictogram(picture, 10, CHAIN + 9, art, colours[4], off)
    end = words(picture, text, 35, CHAIN + TALL // 2, colours[4])
    assert end <= WIDE - 6, f"{text} does not fit on its board"
    return picture


def notice(wide=NOTICE[0], tall=NOTICE[1]):
    """The board for news: a timber frame round dark slate."""
    picture = Image.new("RGBA", (wide, tall))
    plank(picture, 0, 0, wide, tall, PLAIN)
    draw = ImageDraw.Draw(picture)
    draw.rectangle((7, 6, wide - 8, tall - 7), (22, 19, 16))
    draw.rectangle((7, 6, wide - 8, tall - 7), None, OUTLINE)
    draw.line((8, tall - 7, wide - 8, tall - 7), PLAIN[1])
    return picture


def long_chains(tall):
    picture = Image.new("RGBA", (NOTICE[0], tall))
    chains(picture, (16, NOTICE[0] - 22), 0, tall)
    return picture


def save(pictures, name):
    first = next(iter(pictures.values()))
    icon = dmi.Dmi(*first.size)
    for state, picture in pictures.items():
        icon.state(state).frame(picture)
    icon.to_file(os.path.join(FOLDER, name))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save the boards over the title picture here")
    args = parser.parse_args()
    boards = {}
    for name, (text, art) in BUTTONS.items():
        boards[name] = button(text, art, PLAIN)
        boards[name + "_highlighted"] = button(text, art, OVER)
        boards[name + "_disabled"] = button(text, art, OFF, off=True)
    save(boards, "lobby.dmi")
    save({"notice": notice()}, "lobby_notice.dmi")
    save({"chains": long_chains(24)}, "lobby_chains.dmi")
    if args.preview:
        title = Image.open(os.path.join(ROOT, "icons", "runtime", "default_title.dmi")).convert("RGBA")
        for x in (2, title.width - WIDE - 2):
            title.alpha_composite(long_chains(24), (x, -0))
        title.alpha_composite(notice(), (2, 22))
        for i, state in enumerate(("play_highlighted", "character", "settings", "wiki", "vote_disabled")):
            title.alpha_composite(boards[state], (title.width - WIDE - 2, 14 + i * (TALL + CHAIN - 2)))
        title.convert("RGB").save(args.preview)


if __name__ == "__main__":
    main()
