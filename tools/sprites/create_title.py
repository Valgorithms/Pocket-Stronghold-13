"""Draws icons/runtime/default_title.dmi: the title screen behind the lobby.

Run from the repository root:
    python3 tools/sprites/create_title.py [--preview preview.png]

A small fortress in play, put together only from the game's own sprites: every tile, wall,
tree, workshop, dwarf and wagon is a picture from the game's icon files, at its real size,
and coloured with the game's own material palettes. The name hangs on the lobby's boards.
Change the scene in MAP and draw(). The picture is 608x480, the default 19x15 view. The
lobby's boards cover columns 1-5 and 14-18 of the upper half.
"""

import argparse
import functools
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

ROOT = os.path.join(HERE, "..", "..")
OUTPUT = os.path.join(ROOT, "icons", "runtime", "default_title.dmi")
TILE = 32
SOUTH, NORTH, EAST, WEST = range(4)  # the order of directions in a .dmi

# # rock, W stone wall, t hall floor, c cave floor, s soil, g grass, w water, f field
MAP = """
###################
###################
###################
#####WWWWWWWWW#####
#ccc#WtttttttW#ccc#
#ccc#WtttttttW#ccc#
#ccc#WtttttttW#ccc#
##c##WtttttttW#####
##c##WWWWtWWWW#####
##sgggggsssgggggg##
ggsgggggsssgggggggg
gggfffgggssgggggggg
gggfffgggsssggggwww
gggggggggssssgggwww
ggggggggssssggggggw
""".split()
COLUMNS, ROWS = len(MAP[0]), len(MAP)


# ---- reading the game's icons --------------------------------------------------------

@functools.lru_cache(None)
def icon_file(path):
    folder = "" if path.startswith("icons/") else "dwarfs/icons/"
    return dmi.Dmi.from_file(os.path.join(ROOT, folder + path + ".dmi"))


@functools.lru_cache(None)
def palette(name):
    return list(icon_file("palettes").get_state(name).frames[0].convert("RGB").getdata())


@functools.lru_cache(None)
def sprite(path, state, materials=(), facing=SOUTH, tint=None):
    """One picture from the game, with its template colours swapped for materials."""
    found = icon_file(path).get_state(state)
    image = found.frames[facing if found.dirs > 1 else 0].convert("RGBA")
    pixels = np.array(image)
    source = pixels.copy()
    for i, material in enumerate(materials):
        for old, new in zip(palette("template%d" % (i + 1)), palette(material)):
            pixels[(source[..., :3] == old).all(-1), :3] = new
    if tint:
        pixels[..., :3] = pixels[..., :3] * np.array(tint) // 255
    return Image.fromarray(pixels)


def corners(column, row, same):
    """The game's 8-direction smoothing number for a tile."""
    def like(dx, dy):
        x, y = min(max(column + dx, 0), COLUMNS - 1), min(max(row + dy, 0), ROWS - 1)
        return MAP[y][x] in same
    n, s, e, w = like(0, -1), like(0, 1), like(1, 0), like(-1, 0)
    number = n + 2 * s + 4 * e + 8 * w
    number += 16 * (n and e and like(1, -1)) + 32 * (s and e and like(1, 1))
    return number + 64 * (s and w and like(-1, 1)) + 128 * (n and w and like(-1, -1))


# ---- the scene -----------------------------------------------------------------------

STONE = ("soapstone",)
WOOD = "pine_inside"
SKIN = {"pale": (255, 224, 209), "light": (252, 204, 179), "tan": (233, 180, 140)}


def dwarf(tunic, hair, beard, skin="light", facing=SOUTH, head=None, suit=None, right=None, left=None, back=None, cut="mullet"):
    """A dwarf put together the way the game does it: body, clothes, hair, gear."""
    image = Image.new("RGBA", (TILE, TILE))

    def add(path, state, materials=(), tint=None):
        image.alpha_composite(sprite(path, state, materials, facing, tint))
    if back and facing != NORTH:
        add("mob/clothing/back/back", *back)
    for part in ("chest", "head", "r_leg", "l_leg", "r_arm", "l_arm"):
        add("icons/mob/human_parts_greyscale", "dwarf_" + part, tint=SKIN[skin])
    add("icons/mob/human_face", "eyes_dwarf", tint=(70, 90, 120))
    add("mob/clothing/under", tunic, ("steel",))
    add("mob/clothing/feet", "boots", ("leather",))
    if suit:
        add("mob/clothing/suit", *suit)
    add("icons/mob/human_face", "facial_" + beard, tint=hair)
    if head:
        add("mob/clothing/head", *head)
    else:
        add("icons/mob/human_face", "hair_" + cut, tint=hair)
    if back and facing == NORTH:
        add("mob/clothing/back/back", *back)
    if right:
        add("mob/inhand/righthand", *right)
    if left:
        add("mob/inhand/lefthand", *left)
    return image


RED, BROWN, BLOND, GREY, BLACK = (176, 74, 34), (112, 70, 42), (226, 178, 92), (190, 190, 196), (58, 48, 46)


def ground(picture):
    for row in range(ROWS):
        for column in range(COLUMNS):
            kind = MAP[row][column]
            at = (column * TILE, row * TILE)
            if kind == "#":
                number = corners(column, row, "#W")
                picture.alpha_composite(sprite("turf/walls_cavern", "rockwall-%d" % number), at)
                if (column, row) in ORES:
                    ore = ORES[column, row]
                    picture.alpha_composite(sprite("turf/ores/" + ore, "%s-%d" % (ore, number)), at)
            elif kind == "W":
                picture.alpha_composite(sprite("turf/walls_stone", "rich_wall-%d" % corners(column, row, "W"), STONE), at)
            elif kind == "t":
                picture.alpha_composite(sprite("turf/floors", "big_tiles", STONE), at)
            elif kind == "c":
                picture.alpha_composite(sprite("turf/floors", "stone", STONE), at)
            elif kind == "w":
                picture.alpha_composite(sprite("turf/water", "water-%d" % corners(column, row, "w")), at)
            elif kind == "f":
                picture.alpha_composite(sprite("turf/floors", "soil_tilled"), at)
            else:
                picture.alpha_composite(sprite("turf/floors", "soil"), at)
                if kind == "g":
                    picture.alpha_composite(sprite("turf/grass", "grass-%d" % corners(column, row, "g#W")), at)


def things():
    """Everything standing on the map: (column, row, picture). Rows sort who is in front, after
    anything flat on the floor."""
    steel, helm = ("chestplate_heavy", ("steel",)), ("helmet_heavy", ("steel",))
    tool = (WOOD, "iron")
    halberd = ("halberd", tool)
    found = [
        # the hall: a throne between the forge and the brewery
        (9, 4, sprite("structures/chairs", "throne", ("soapstone", "gold"))),
        (9, 4.02, dwarf("tunic_purple", GREY, "longbeard", "pale", head=("king_crown",), right=("king_scepter",))),
        (6, 4, sprite("structures/32x64", "forge_working", STONE)),
        (12, 4, sprite("structures/32x64", "bf_working", ("iron", "soapstone"))),
        (7, 5, sprite("structures/workshops", "anvil", ("iron",))),
        (6, 5, dwarf("tunic_smith", RED, "fullbeard", facing=EAST, right=("smithing_hammer", tool))),
        (11, 4, sprite("structures/workshops", "barrel_closed", (WOOD, "iron"))),
        (12, 6, sprite("structures/workshops", "barrel_closed", (WOOD, "iron"))),
        (12, 7, sprite("structures/crate", "wooden", (WOOD, "iron"))),
        (6, 7, sprite("structures/crate", "wooden", (WOOD, "iron"))),
        (11, 5, dwarf("tunic_green", BLOND, "dwarf", facing=EAST, left=("log", (WOOD, WOOD)))),
        (8, 6, sprite("structures/wood_table", "wood_table-4", (WOOD,))),
        (9, 6, sprite("structures/wood_table", "wood_table-12", (WOOD,))),
        (10, 6, sprite("structures/wood_table", "wood_table-8", (WOOD,))),
        (7, 6.1, dwarf("tunic_blue", BROWN, "longbeard", facing=EAST, cut="braid")),
        (11, 6.1, dwarf("tunic_red", BLACK, "fullbeard", "tan", facing=WEST)),
        # guards at the gate
        (8, 9, dwarf("chainmail", BROWN, "longbeard", head=helm, suit=steel, right=halberd)),
        (10, 9, dwarf("chainmail", RED, "longbeard", head=helm, suit=steel, left=halberd)),
        # the first wagon and the seven who came with it
        (6.6, 13, sprite("structures/trade", "wagon")),
        (8, 14, sprite("structures/crate", "wooden", (WOOD, "iron"))),
        (8.4, 12, dwarf("tunic_red", BLOND, "longbeard", right=("pickaxe", tool))),
        (9.6, 11.2, dwarf("tunic_aqua", RED, "fullbeard", facing=NORTH, back=("axe", tool), cut="d")),
        (10.3, 12.6, dwarf("tunic_yellow", GREY, "dwarf", "pale", facing=WEST, left=("crate", (WOOD, "iron")))),
        (8.8, 13.6, dwarf("tunic_brown", BLACK, "longbeard", "tan", facing=EAST, right=("shovel", tool))),
        (10.6, 14, sprite("mob/animals", "goat_brown_m", facing=WEST)),
        # the trade depot
        (13, 11, sprite("structures/trade", "depot")),
        (13, 12, dwarf("tunic_green", BROWN, "dwarf", facing=NORTH, cut="braid")),
        # the farm
        (6.2, 11.3, dwarf("tunic_brown", BLOND, "fullbeard", facing=WEST, right=("hoe", tool), cut="mullet")),
        # ore from the mine
        (2, 10, sprite("structures/minecart", "minecart_full")),
        (3.2, 9.4, dwarf("tunic_gray", RED, "longbeard", facing=WEST, right=("pickaxe", tool))),
        (1, 5, sprite("structures/debris", "rock_large", STONE)),
        (3, 6, sprite("structures/debris", "rock_small", STONE)),
        # bedrooms
        (15, 4, sprite("structures/bed", "wooden", (WOOD, "cloth"))),
        (17, 4, sprite("structures/bed", "wooden", (WOOD, "cloth"))),
        (15, 6, sprite("structures/crate", "wooden", (WOOD, "iron"))),
    ]
    for row in range(7, 11):
        found.append((2, row, sprite("structures/minecart", "rails"), "floor"))
    for row in (11, 12):
        for column in (3, 4, 5):
            found.append((column, row, sprite("farming/growing", "barley-5" if row == 11 else "plump_helmet-5")))
    pines = ((0, 11, 7), (1.2, 12.6, 6), (0, 14, 7), (2.6, 14.3, 7), (4.4, 14.4, 5), (5.4, 9.6, 5), (17.8, 10, 7), (16, 10.4, 6), (14.8, 9.6, 5), (18.2, 11.6, 6),
             (12.6, 14.4, 7), (14.4, 13.6, 6))
    for column, row, size in pines:
        found.append((column, row, sprite("farming/growing_tree_96x96", "pine-%d" % size)))
    for i, (column, row) in enumerate(((7, 10), (12, 13), (11.6, 9.4), (7.4, 11), (15.4, 11.6), (4.6, 10), (13.6, 14), (4, 13.6))):
        found.append((column, row, sprite("farming/decoration", "flower%d" % (i % 6 + 1))))
    # torches on the walls
    for column, row in TORCHES:
        found.append((column, row, sprite("structures/wall_mount", "sconce_on", ("iron",))))
    return found


ORES = {(4, 8): "gold", (14, 8): "ruby", (16, 8): "silver", (1, 3): "gold", (3, 3): "iron", (16, 3): "sapphire", (0, 9): "iron"}
TORCHES = ((7, 3), (11, 3), (7, 8), (11, 8))
LAMPS = [(c, r, 3.4, 0.42) for c, r in TORCHES] + [(6, 4, 3, 0.5), (12, 4, 3, 0.5), (9, 9, 4, 0.3), (9, 5.5, 5, 0.25), (2, 6, 3, 0.2), (16, 6, 3, 0.2)]


def place(picture, column, row, image):
    """Wide pictures sit in the middle of their tile and tall ones stand on it."""
    x = int(column * TILE) + (TILE - image.width) // 2
    y = int(row * TILE) + TILE - image.height
    layer = Image.new("RGBA", picture.size)
    layer.paste(image, (x, y))
    picture.alpha_composite(layer)


def light(picture, lamps):
    """Evening light, with a warm pool around each lamp: (column, row, tiles wide, strength)."""
    yy, xx = np.mgrid[0:picture.height, 0:picture.width].astype(float) / TILE
    shade = np.empty((picture.height, picture.width, 3))
    shade[:] = (0.74, 0.76, 0.88)
    for column, row, wide, strength in lamps:
        near = np.clip(1 - np.hypot(xx - column - 0.5, yy - row - 0.5) / wide, 0, 1) ** 1.4
        shade += near[..., None] * strength * np.array((1.0, 0.72, 0.36))
    pixels = np.array(picture.convert("RGB"))
    return Image.fromarray(np.clip(pixels * np.minimum(shade, 1.45), 0, 255).astype(np.uint8)).convert("RGBA")


# ---- the name ------------------------------------------------------------------------

LETTERS = {  # strokes on a 4 by 6 grid, cut like runes: no curves
    "P": "00-06 06-36 36-45 45-44 44-33 33-03", "O": "10-01 01-05 05-16 16-36 36-45 45-41 41-30 30-10",
    "C": "41-30 30-10 10-01 01-05 05-16 16-36 36-45", "K": "00-06 46-13 13-40", "E": "40-00 00-06 06-46 03-33",
    "T": "20-26 06-46", "S": "01-10 10-30 30-41 41-42 42-33 33-13 13-04 04-05 05-16 16-36 36-45",
    "R": "00-06 06-36 36-45 45-44 44-33 33-03 23-40", "N": "00-06 06-40 40-46", "G": "45-36 36-16 16-05 05-01 01-10 10-30 30-41 41-43 43-23",
    "H": "00-06 40-46 03-43", "L": "06-00 00-40", "D": "00-06 06-26 26-44 44-42 42-20 20-00",
}


def board(picture, left, top, wide, tall):
    """A longer copy of the lobby's own board, on its own chains."""
    plank = sprite("ui/lobbyv3/loadoutscreen", "bg")
    chain = sprite("ui/lobbyv3/chains", "chains2").crop((0, 0, 10, 124))
    for x in (left + 8, left + wide - 18):
        picture.alpha_composite(chain.crop((0, 124 - top - 4, 10, 124)), (x, 0))
    half = wide // 2
    for x, source in ((0, 0), (half, plank.width - half)):
        picture.alpha_composite(plank.crop((source, 0, source + half, tall // 2)), (left + x, top))
        picture.alpha_composite(plank.crop((source, plank.height - tall // 2, source + half, plank.height)), (left + x, top + tall // 2))


def name(picture, text, middle, top, unit, gap):
    """Letters in the gold of the game's palette."""
    pixels = np.array(picture)
    yy, xx = np.mgrid[0:picture.height, 0:picture.width].astype(float)
    step = 4 * unit + gap
    left = middle - (len(text) * step - gap) / 2
    near = np.full(yy.shape, 1e9)
    for i, letter in enumerate(text):
        for stroke in LETTERS[letter].split():
            a, b = (np.array((left + i * step + int(p[0]) * unit, top + (6 - int(p[1])) * unit)) for p in stroke.split("-"))
            ab = b - a
            t = np.clip(((xx - a[0]) * ab[0] + (yy - a[1]) * ab[1]) / (ab @ ab), 0, 1)
            near = np.minimum(near, np.maximum(np.abs(xx - a[0] - t * ab[0]), np.abs(yy - a[1] - t * ab[1])))
    solid = near <= unit * 0.36
    gold = np.array(palette("gold"))
    pixels[near <= unit * 0.36 + 1.5, :3] = palette("wood_treated")[0]
    tone = np.clip(7 - (yy - top) / (6 * unit) * 5, 1, 7).astype(int)
    pixels[solid, :3] = gold[tone][solid]
    pixels[solid & ~np.roll(solid, 1, 0), :3] = gold[8]
    pixels[solid & ~np.roll(solid, -1, 0), :3] = gold[0]
    picture.paste(Image.fromarray(pixels))


def draw():
    picture = Image.new("RGBA", (COLUMNS * TILE, ROWS * TILE), (0, 0, 0, 255))
    ground(picture)
    for column, row, image, *flat in sorted(things(), key=lambda thing: (len(thing) == 3, thing[1])):
        place(picture, column, row, image)
    picture = light(picture, LAMPS)
    board(picture, 172, 12, 264, 78)
    name(picture, "POCKET", 304, 20, 4.6, 7)
    name(picture, "STRONGHOLD", 304, 54, 4.6, 6)
    return picture


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save the picture here")
    args = parser.parse_args()
    picture = draw()
    if args.preview:
        picture.convert("RGB").save(args.preview)
    sheet = dmi.Dmi(*picture.size)
    sheet.state("").frame(picture)
    sheet.to_file(OUTPUT)
    print("wrote", os.path.normpath(OUTPUT))


if __name__ == "__main__":
    main()
