"""Draws the buttons and slots around the game view in dark timber and brass.

Run from the repository root:
    python3 tools/sprites/create_hud.py [--preview preview.png]

It makes icons/hud/screen_dwarf.dmi, the "Dwarven" style that everybody starts with
(code/_onclick/hud/hud.dm), and paints the plates, intents, bags, talk wheel, alerts, radial
menus and the buttons at the side of screen_gen.dmi, screen_alert.dmi, radial.dmi and
midnight_extended.dmi to match. Those four hold other pictures too, which stay as they are. The colours are those of the lobby's boards
(create_lobby.py) and of the windows (tgui's dwarf theme).

Plates are plain: no lines or checks, because a screen full of them is hard on the eyes. A
button says what it does with a picture or a word, never with its colour alone.
"""

import argparse
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

FOLDER = os.path.join(HERE, "..", "..", "icons", "hud")
TILE = 32

CLEAR = (0, 0, 0, 0)
OUTLINE = (17, 12, 8, 250)
EDGE, EDGE_LOW = (92, 68, 42, 250), (54, 39, 25, 250)
FILL = (33, 26, 20, 240)
LIT = (72, 51, 28, 245)
BRASS, BRASS_LOW = (236, 188, 96, 255), (164, 122, 56, 255)
INK = (226, 214, 192, 255)
# the pictures of the slots stay dim, so that the things in them stand out
DIM = {"o": (164, 136, 88, 255), "#": (128, 104, 64, 255), "+": (90, 72, 45, 255), "-": (58, 45, 29, 255)}
BRIGHT = {"o": INK, "#": BRASS, "+": BRASS_LOW, "-": (92, 68, 38, 255)}

# What the old plates of screen_midnight.dmi are painted with, up to the opacity
OLD_PLATE = {(22, 22, 26), (36, 36, 40), (39, 39, 45), (41, 41, 47), (43, 43, 51), (54, 54, 60), (56, 56, 62), (56, 56, 63)}

LETTERS = {
    "A": ".##. #..# #..# #### #..# #..# #..#", "B": "###. #..# #..# ###. #..# #..# ###.",
    "C": ".### #... #... #... #... #... .###", "D": "###. #..# #..# #..# #..# #..# ###.",
    "E": "#### #... #... ###. #... #... ####", "G": ".### #... #... #.## #..# #..# .###",
    "H": "#..# #..# #..# #### #..# #..# #..#", "I": "# # # # # # #",
    "K": "#..# #..# #.#. ##.. #.#. #..# #..#", "L": "#... #... #... #... #... #... ####",
    "M": "#...# ##.## #.#.# #.#.# #...# #...# #...#", "N": "#..# ##.# ##.# #.## #.## #..# #..#",
    "O": ".##. #..# #..# #..# #..# #..# .##.", "P": "###. #..# #..# ###. #... #... #...",
    "R": "###. #..# #..# ###. #.#. #..# #..#", "S": ".### #... #... .##. ...# ...# ###.",
    "T": "### .#. .#. .#. .#. .#. .#.", "U": "#..# #..# #..# #..# #..# #..# .##.",
    "W": "#...# #...# #...# #.#.# #.#.# ##.## #...#", "Y": "#.# #.# #.# .#. .#. .#. .#.",
    "V": "#.# #.# #.# #.# #.# #.# .#.", "X": "#..# #..# #..# .##. #..# #..# #..#",
}

# o light, # brass, + shade, - dark
PICTURES = {
    "walk": """
....oooo.....
...o###+o....
...###oo.....
...###o##....
...+#oooo....
....ooooo....
..+#+ooo#....
.+####o##....
.+#+#####+...
.oo+#####oo..
...------....
...###+##....
..###.+##....
..##...##+...
.---...----..
""",
    "run": """
.......oooo....
......o###+o...
......###oo....
......###o##...
......+#oooo...
......+ooooo...
++...+##ooo....
...+####o##.oo.
..o#+#######o..
+++o+####+.....
....------.....
...###+####....
..###...+##....
---......##....
-.........---..
""",
    "crawl": """
............oooo..
...........o###+o.
...........###oo..
..++++++++####o##.
.+############oooo
.+############ooo.
.--------#####.o..
.##+....##+.##+...
.##+....##..+##...
.----...oo...oo...
""",

    "uniform": """
.....oo----oo.....
...oo##+--+##oo...
..o####+--+####o..
.o#####++++#####o.
o###############+o
o###+########+##+o
.###+########+##+.
.+++.########.+++.
.....########.....
.....########.....
.....--------.....
.....---oo---.....
.....########.....
....o########+....
....o###++###+....
....###+++++##....
....++++..++++....
""",
    "suit": """
..oo..........oo..
.o##oo......oo##+.
o#####oooooo#####+
o######+--+######+
+######+--+######+
.++###########+++.
...o####+-####+...
...o####+-####+...
...o####+-####+...
...+####+-####+...
....###+..+###....
....------------..
....o##+##+##+....
....o##+##+##+....
....o##+##+##+....
....++++++++++....
""",
    "head": """
.......oooo.......
.....oo####++.....
....o###++###+....
...o####++####+...
..o#####++#####+..
..o#####++#####+..
.o######++######+.
.oooooooooooooooo.
.-####-----####--.
.o##-...++...-##+.
.o##-...++...-##+.
.o##-...++...-##+.
.o###-..++..-###+.
.+###+..++..+###+.
..+##+......+##+..
...+++......+++...
""",
    "mask": """
....oooooooooo....
...o##########+...
..o############+..
..o##--####--##+..
..o#-..-##-..-#+..
..o##--####--##+..
..o####+##+####+..
..+####+##+####+..
..+#####++#####+..
...+##------##+...
...+##########+...
....+########+....
.....+######+.....
......+####+......
.......++++.......
""",
    "glasses": """
.oooooo....oooooo.
o##--##+--o##--##+
o#-..-#+--o#-..-#+
o#-..-#+..o#-..-#+
o##--##+..o##--##+
.++++++....++++++.
""",
    "ears": """
.....ooooo.....
...oo#####++...
..o###---###+..
..o##-...-##+..
.o##-..oo.-##+.
.o##-.o##+-##+.
.o##-.o#+-.##+.
..++..o#+..##+.
......o##+-##+.
......+####+-..
.....o###+-....
.....o##+......
....+###+......
....+##+.......
.....++........
""",
    "neck": """
..oo..........oo..
.o#+..........+#o.
.o#+..........+#o.
.o#+..........+#o.
..o#+........+#o..
..o#+........+#o..
...o#+......+#o...
....o#+....+#o....
.....o#+..+#o.....
......o####o......
.....o##++##+.....
.....o#+oo+#+.....
.....o#+oo+#+.....
.....+##++##+.....
......+####+......
.......+++........
""",
    "back": """
......------......
.....-......-.....
....oooooooooo....
...o##########+...
..o############+..
..o############+..
..o++++++++++++-..
..o####-++-####+..
..+####-oo-####+..
...o###-++-###+...
...o##########+...
..oo##########++..
.o#o#-------##+#+.
.o#o#-######-#+#+.
.o#o#-######-#+#+.
.o#o#-######-#+#+.
..+o##------##++..
...+++++++++++....
""",
    "belt": """
oooooooooooooooooo
###+##oooooo##+###
###+##o----o##+###
###+##o-##-o##+###
###+##o----o##+###
###+##oooooo##+###
++++++++++++++++++
""",
    "suit_storage": """
.............oo.
............o#+.
...........o#+..
..........o#+...
.........o#+....
........o#+.....
.......o#+......
......o#+.......
.o+..o#+........
.o#+o#+.........
..o##+..........
...###+.........
..o#+###+.......
.o#+..+##.......
o#+.....+.......
++..............
""",
    "pocket": """
.....-....-.....
....-oooooo-....
.....######.....
.....-oooo-.....
....o######+....
...o########+...
..o##########+..
..o##########+..
..o##########+..
..o##########+..
..+##########+..
...+########+...
....++++++++....
""",
    "gloves": """
....oo.oo.........
.oo.o#+o#+........
.o#+o#+o#+oo......
.o#+o#+o#+o#+.....
.o#+######o#+.....
.o##########+.oo..
.o##########+o##+.
.o#############+..
.o############+...
.o##########++....
..o########+......
..o########+......
...--------.......
..oooooooooo......
..o########+......
..o########+......
..++++++++++......
""",
    "shoes": """
.oooooo...oooooo..
.o####+...o####+..
.------...------..
.o####+...o####+..
.o####+...o####+..
.o####+...o####+..
.o####+...o####+..
.o#####oo.o#####oo
.o########o#######
.+################
.-----------------
.-----------------
""",
    "hand": """
..oo..oo..oo......
.o##+o##+o##+.....
.o##+o##+o##+oo...
.o##+o##+o##+##+..
.o##+o##+o##+##+..
.o###########o#+..
.o#############+..
.o#############+oo
.o#############o#+
.o##############+.
.o#############+..
..o###########+...
...o#########+....
...o########+.....
...o########+.....
...++++++++++.....
""",
    "craft": """
.oooooo..
.o####++.
.++##++..
...-+....
...-+....
...-+....
...-+....
...-+....
""",
    "area_edit": """
ooo..+++o.
o##oo++##o
o##o#++##o
o#oo-#++#o
o##o#-+##o
o##o#++#oo
.oo.oo+...
""",
    "talk_wheel": """
.oooooooo.
o########o
o#-##-##-o
o########o
.oooo#oo#.
...o#o....
...oo.....
""",
    "skills": """
....oo....
....##....
oooo##oooo
.o######+.
..o####+..
..o####+..
.o##++##+.
.o++..+++.
""",
    "up": """
....oo....
...o##+...
..o####+..
.o######+.
o###++###+
...o##+...
...o##+...
...o##+...
...++++...
""",
    "down": """
...oooo...
...o##+...
...o##+...
...o##+...
oooo##oooo
.o######+.
..o####+..
...o##+...
....++....
""",
    "emotes": """
..oooooo..
.o######+.
o##-##-##+
o##-##-##+
o########+
o#-####-#+
o##----##+
.+######+.
..++++++..
""",
    "arrow": """
...ooooo
.....##o
....##.o
...##..o
..##....
""",
    "help": """
....o..o....
.o..#o.#o.o.
.#o.#o.#o.#o
.#o.#o.#o.#o
.#o.#o.#o.#o
.#oo#oo#oo#o
o.#########o
#o#########o
.##########o
..########o.
...######o..
...######o..
""",
    "disarm": """
.........oo.
........oo#.
.......oo#..
.......o#...
............
#o..o.......
.#oo#o......
..##o.......
.##.#o......
##...#......
#...........
............
""",
    "grab": """
............
..oo.oo.oo..
.o##o##o##o.
.o##-##-##oo
.o##-##-##-#
.oooooooo#-#
.o########-#
.#########-#
..########+.
..#########.
...#######..
...-------..
""",
    "harm": """
..........oo
.........oo#
........oo#.
.......oo#..
......oo#...
.....oo#....
#o..oo#.....
.#ooo#......
..##o.......
.##.#o......
##...#......
#...........
""",
}


def plate(picture, left, top, right, bottom, fill=FILL, edge=EDGE, low=EDGE_LOW, open_below=False):
    """A plain plate with a thin timber edge. One that is open below goes on into the plate under it."""
    draw = ImageDraw.Draw(picture)
    if open_below:
        bottom += 4
    layer = Image.new("RGBA", (TILE, TILE + 8))
    on = ImageDraw.Draw(layer)
    on.rounded_rectangle((left, top, right, bottom), 2, OUTLINE)
    on.rectangle((left + 1, top + 1, right - 1, bottom - 1), low)
    on.line((left + 1, top + 1, right - 1, top + 1), edge)
    on.line((left + 1, top + 1, left + 1, bottom - 1), edge)
    on.rectangle((left + 2, top + 2, right - 2, bottom - 2), OUTLINE)
    on.rectangle((left + 3, top + 3, right - 3, bottom - 3), fill)
    del draw
    picture.paste(layer.crop((0, 0, TILE, TILE)), (0, 0), layer.crop((0, 0, TILE, TILE)))


def blank():
    return Image.new("RGBA", (TILE, TILE), CLEAR)


def pictogram(picture, name, middle, colours=DIM, mirrored=False):
    """One of PICTURES with its middle here."""
    rows = PICTURES[name].split()
    wide, tall = max(map(len, rows)), len(rows)
    left, top = round(middle[0] - wide / 2), round(middle[1] - tall / 2)
    for y, row in enumerate(rows):
        row = row.ljust(wide, ".")
        for x, mark in enumerate(row[::-1] if mirrored else row):
            if mark in colours and 0 <= left + x < picture.width and 0 <= top + y < picture.height:
                picture.putpixel((left + x, top + y), colours[mark])


def word_width(text):
    return sum(len(LETTERS[letter].split()[0]) + 1 for letter in text) - 1


def word(picture, text, left, top, colour=INK):
    for letter in text:
        rows = LETTERS[letter].split()
        for y, row in enumerate(rows):
            for x, mark in enumerate(row):
                if mark == "#" and 0 <= left + x < TILE and 0 <= top + y < TILE:
                    picture.putpixel((left + x, top + y), colour)
        left += len(rows[0]) + 1


def centred(picture, text, top, colour=INK, middle=16):
    word(picture, text, round(middle - word_width(text) / 2), top, colour)


def slot(name, small=False, letter=None, mirrored=False, picture_name=None):
    picture = blank()
    edge = 2 if small else 0
    plate(picture, edge, edge, 31 - edge, 31 - edge)
    pictogram(picture, picture_name or name, (16, 17 if letter else 16), mirrored=mirrored)
    if letter:
        word(picture, letter, 4 if letter == "R" else 24, 4, DIM["o"])
    return picture


def action(text, top, on=False):
    """A flat button with a word: drop, throw, rest."""
    picture = blank()
    plate(picture, 1, top, 30, top + 13, LIT if on else FILL, *((BRASS, BRASS_LOW) if on else (EDGE, EDGE_LOW)))
    centred(picture, text, top + 4, BRASS if on else INK)
    return picture


def gait(text, name):
    """How the player moves, with the word for it."""
    picture = blank()
    plate(picture, 1, 1, 30, 31)
    centred(picture, text, 5)
    pictogram(picture, name, (16, 21), {"o": INK, "#": (196, 160, 98, 255), "+": BRASS_LOW, "-": (92, 68, 38, 255)})
    return picture


def body(old):
    """The body to aim at. It keeps its shape: zone_sel looks up where on it the player clicked."""
    source = old.get_state("zone_sel").frames[0].convert("RGBA")
    picture = whole_plate()
    tones = {4: (44, 34, 24, 255), 5: (104, 88, 64, 255), 6: (128, 110, 82, 255), 7: (164, 146, 114, 255), 8: BRASS, 9: (206, 190, 158, 255)}
    for y in range(3, TILE):
        for x in range(8, 25):
            pixel = source.getpixel((x, y))
            shade = min(9, sum(pixel[:3]) // 48)
            if pixel[3] and shade >= (5 if y < 9 else 4):
                picture.putpixel((x, y), tones[shade])
    word(picture, "R", 4, 4, DIM["o"])
    word(picture, "L", 24, 4, DIM["o"])
    return picture


def swap(part):
    """The tab over the two hands, half on each tile."""
    picture = blank()
    whole = Image.new("RGBA", (TILE * 2, TILE))
    side = blank()
    plate(side, 13, 22, 40, 31, open_below=True)
    whole.paste(side.crop((13, 0, 32, 32)), (13, 0))
    side = blank()
    plate(side, -9, 22, 30, 31, open_below=True)
    whole.paste(side.crop((0, 0, 31, 32)), (32, 0))
    left = 32 - word_width("SWAP") // 2
    tile = whole.crop((part * TILE, 0, (part + 1) * TILE, TILE))
    picture.paste(tile, (0, 0))
    word(picture, "SWAP", left - part * TILE, 25)
    return picture


def corner(name, left=False):
    """The small square buttons in a corner of their tile."""
    picture = blank()
    x = 0 if left else 16
    plate(picture, x, 16, x + 15, 31)
    pictogram(picture, name, (x + 8, 24), BRIGHT)
    return picture


def frame(colour, low):
    picture = blank()
    draw = ImageDraw.Draw(picture)
    draw.rounded_rectangle((2, 2, 29, 29), 2, None, colour, 2)
    draw.line((4, 29, 27, 29), low)
    draw.line((29, 4, 29, 27), low)
    return picture


INTENTS = {  # name: (left, top, plate when chosen, picture when chosen)
    "help": (0, 0, (52, 92, 40, 255), (214, 240, 186, 255)),
    "disarm": (16, 0, (40, 78, 112, 255), (196, 224, 250, 255)),
    "harm": (0, 16, (128, 38, 28, 255), (255, 214, 196, 255)),
    "grab": (16, 16, (132, 92, 24, 255), (255, 232, 168, 255)),
}


def ghostly(colour, part):
    return tuple(round(a + (b - a) * part) for a, b in zip(FILL, colour))


def intents(chosen):
    """The four intents in one button; the chosen one is lit and has a bright edge."""
    picture = blank()
    for name, (left, top, lit, ink) in INTENTS.items():
        on = name == chosen
        plate(picture, left, top, left + 15, top + 15, lit if on else FILL, *((INK, INK) if on else (EDGE, EDGE_LOW)))
        main = ink if on else ghostly(ink, 0.45)
        colours = {"#": main, "o": INK if on else ghostly(ink, 0.6), "+": ghostly(main, 0.6), "-": ghostly(main, 0.3)}
        pictogram(picture, name, (left + 8, top + 8), colours)
    return picture


def intent(name):
    picture = blank()
    lit, ink = INTENTS[name][2:]
    plate(picture, 0, 0, 31, 31, lit)
    centred(picture, name.upper(), 5, INK)
    pictogram(picture, name, (16, 20), {"#": ink, "o": INK, "+": ghostly(ink, 0.6), "-": ghostly(ink, 0.3)})
    return picture


def whole_plate(left=0, fill=FILL, edge=EDGE, low=EDGE_LOW):
    picture = blank()
    plate(picture, left, left, 31 - left, 31 - left, fill, edge, low)
    return picture


def style():
    """Every state a style has to have."""
    old = dmi.Dmi.from_file(os.path.join(FOLDER, "screen_midnight.dmi"))
    lit = (LIT, BRASS, BRASS_LOW)
    toggle = slot("uniform", small=True)
    ImageDraw.Draw(toggle).rectangle((19, 5, 26, 10), FILL)
    pictogram(toggle, "arrow", (23, 8), BRIGHT)
    equip = blank()
    plate(equip, 0, 22, 12, 31, open_below=True)
    word(equip, "E", 4, 25)
    one_hand = blank()
    plate(one_hand, 0, 22, 40, 31, open_below=True)
    word(one_hand, "S", 27, 25)
    made = {
        "uniform": slot("uniform"), "suit": slot("suit"), "back": slot("back", True), "belt": slot("belt", True),
        "mask": slot("mask"), "glasses": slot("glasses"), "ears": slot("ears"), "head": slot("head"),
        "suit_storage": slot("suit_storage"), "pocket": slot("pocket", True), "gloves": slot("gloves"),
        "shoes": slot("shoes"), "neck": slot("neck"),
        "hand_r": slot("hand_r", letter="R", picture_name="hand"), "hand_l": slot("hand_l", letter="L", mirrored=True, picture_name="hand"),
        "hand_active": frame(BRASS, BRASS_LOW), "toggle": toggle,
        "pull": action("PULL", 1, True), "act_resist": action("RESIST", 17), "act_drop": action("DROP", 17),
        "act_throw_off": action("THROW", 1), "act_throw_on": action("THROW", 1, True),
        "act_rest0": action("REST", 17, True), "act_rest": action("REST", 17), "act_equip": equip,
        "swap_1": swap(0), "swap_2": swap(1), "swap_1_m": one_hand,
        "harm": intent("harm"), "help": intent("help"), "disarm": intent("disarm"), "grab": intent("grab"),
        "walking": gait("WALK", "walk"), "crawling": gait("CRAWL", "crawl"), "running": gait("RUN", "run"), "zone_sel": body(old),
        "craft": corner("craft"), "area_edit": corner("area_edit"), "talk_wheel": corner("talk_wheel"), "skills": corner("skills", left=True),
        "template": whole_plate(), "template_active": whole_plate(0, *lit), "template_small": whole_plate(2),
    }
    missing = {state.name for state in old.states} ^ set(made)
    assert not missing, f"not the states of a style: {missing}"
    return made


def talk(text):
    picture = whole_plate()
    centred(picture, text, 12)
    return picture


def bag_close():
    """The narrow end of an open bag, with an arrow to shut it."""
    picture = blank()
    plate(picture, 0, 1, 11, 30, FILL)
    for i in range(4):
        ImageDraw.Draw(picture).line((4 + i, 16 - i, 4 + i, 16 + i), BRASS)
    return picture


def general():
    """The states of screen_gen.dmi that go with the style."""
    pull = whole_plate(0, LIT, BRASS, BRASS_LOW)
    centred(pull, "STOP", 7)
    centred(pull, "PULL", 18)
    made = {name: intents(name) for name in INTENTS}
    made.update({
        "block": plate_low(), "backpack_close": bag_close(), "template": whole_plate(), "pull": pull, "talk_wheel": corner("talk_wheel"),
        "talk_help": talk("HELP"), "talk_hello": talk("HELLO"), "talk_stop": talk("STOP"), "talk_bye": talk("BYE"), "talk_come": talk("COME"),
        "talk_thanks": talk("THX"), "talk_out": talk("OUT"), "talk_yes": talk("YES"), "talk_no": talk("NO"),
    })
    return made


def plate_low():
    """A square of an open bag: as wide as its tile, a little lower."""
    picture = blank()
    plate(picture, 0, 1, 31, 30, FILL)
    return picture


MEAL = {"-": (62, 34, 16, 255), "+": (142, 86, 34, 255), "#": (186, 124, 54, 255), "o": (228, 178, 104, 255), "w": (244, 236, 216, 255)}
MEALS = {
    "loaf": """
...--------...
.--oooooooo--.
-ooo-oo-oo-oo-
-oo-##-##-##o-
-##-##-##-##+-
-############-
-+##########+-
-++########++-
.-++++++++++-.
..----------..
""",
    "mug": """
..wwww.www....
.wwwwwwwwww...
.wwwwowwwow---
.-owoo-oow-++-
.-ooo#-##o-.+-
.-oo##-###-.+-
.-oo##-###-.+-
.-o###-###-.+-
.-o###-###-++-
.-o###-###---.
.-####-##+-...
.-++++-+++-...
.----------...
""",
}
MEALS_OF = {"hungry": "loaf", "starving": "loaf", "fat": "loaf", "thirsty": "mug", "dehydrated": "mug", "overhydrated": "mug"}


def alert(state, picture, onto):
    """An alert: hunger is about bread and thirst about ale, and the rest have a plain plate."""
    if state not in MEALS_OF:
        return repaint(picture, onto)
    picture = picture.convert("RGBA")
    ImageDraw.Draw(picture).rectangle((0, 0, 18, 31), CLEAR)
    PICTURES[state] = MEALS[MEALS_OF[state]]
    pictogram(picture, state, (11, 15), MEAL)
    return picture


def repaint(picture, onto):
    """An old picture with its lined plate changed for a plain one."""
    picture = picture.convert("RGBA")
    for y in range(picture.height):
        for x in range(picture.width):
            pixel = picture.getpixel((x, y))
            if pixel[3] > 200 and pixel[:3] in OLD_PLATE:
                picture.putpixel((x, y), onto.getpixel((x, y)))
    return picture


RADIAL_GLYPHS = {(128, 168, 192): INK, (96, 135, 160): (206, 178, 124, 255)}


def radial(name, picture):
    """The radial menu's slices are plain, and its words and arrows bone white instead of blue."""
    if name in ("radial_slice", "radial_slice_focus"):
        made = blank()
        lit = name.endswith("focus")
        plate(made, 3, 3, 28, 28, LIT if lit else FILL, *((BRASS, BRASS_LOW) if lit else (EDGE, EDGE_LOW)))
        return made
    if name in ("radial_center", "radial_center_focus"):
        made = blank()
        lit = name.endswith("focus")
        plate(made, 8, 8, 23, 23, LIT if lit else FILL, *((BRASS, BRASS_LOW) if lit else (EDGE, EDGE_LOW)))
        for i in range(8):
            for x in (12 + i, 19 - i):
                made.putpixel((x, 12 + i), INK)
        return made
    if name == "radial_highlight":
        return Image.new("RGBA", (TILE, TILE), (236, 188, 96, 60))
    if name.startswith("radial_"):
        picture = picture.convert("RGBA")
        for y in range(TILE):
            for x in range(TILE):
                r, g, b, a = picture.getpixel((x, y))
                if a > 100 and r + 14 < b < r + 100 and r < 180:
                    light = (r + g + b) // 3
                    near = INK if light > 145 else (206, 178, 124, 255) if light > 95 else (38, 28, 18, 255)
                    picture.putpixel((x, y), near[:3] + (a,))
        return picture
    return picture


def update(name, change, unused=()):
    """Rewrites the pictures of a shared .dmi that change(state, picture) gives a new one."""
    path = os.path.join(FOLDER, name)
    icon = dmi.Dmi.from_file(path)
    touched = len(icon.states)
    icon.states = [state for state in icon.states if state.name not in unused]
    touched -= len(icon.states)
    for state in icon.states:
        for i, picture in enumerate(state.frames):
            new = change(state.name, picture)
            if new is not None and new.tobytes() != picture.convert("RGBA").tobytes():
                state.frames[i] = new
                touched += 1
    if touched:
        icon.to_file(path)
    print(f"{name}: {touched} pictures changed")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save the new style three times as large here")
    args = parser.parse_args()
    made = style()
    icon = dmi.Dmi(TILE, TILE)
    for state, picture in made.items():
        icon.state(state).frame(picture)
    icon.to_file(os.path.join(FOLDER, "screen_dwarf.dmi"))
    shared = general()
    update("screen_gen.dmi", lambda state, picture: shared.get(state))
    template = whole_plate()
    update("screen_alert.dmi", lambda state, picture: alert(state, picture, template))
    update("radial.dmi", radial)
    side = {"multiz_up": corner("up", left=True), "multiz_down": corner("down", left=True), "emotes": corner("emotes", left=True)}
    update("midnight_extended.dmi", lambda state, picture: side.get(state), unused=("emotes_anim",))
    if args.preview:
        every = {**made, **side, **{"gen " + name: picture for name, picture in shared.items()}}
        across = 12
        sheet = Image.new("RGB", (across * 100, (len(every) + across - 1) // across * 112), (74, 92, 66))
        draw = ImageDraw.Draw(sheet)
        for i, (state, picture) in enumerate(every.items()):
            x, y = i % across * 100, i // across * 112
            sheet.paste(picture.resize((96, 96), 0), (x, y + 13), picture.resize((96, 96), 0))
            draw.text((x + 2, y), state, (255, 255, 255))
        sheet.save(args.preview)


if __name__ == "__main__":
    main()
