"""Draws dwarfs/icons/structures/trade.dmi: the covered wagon the first dwarves and the
caravans ride in, and the trade depot's stall.

Run from the repository root:
    python3 tools/sprites/create_trade.py [--preview preview.png]
"""

import argparse
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

from beast_render import EAST, SOUTH, Model, ramp, render, vec  # noqa: E402
import dmi  # noqa: E402

SIZE = (64, 64)
FOOT = 11
OUTPUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures", "trade.dmi")

WOOD = ramp("1f0f0b", "4a2519", "683625", "824b34", "a06446", "bd8260")
PALE_WOOD = ramp("2a1810", "5e3c26", "805636", "a07248", "bf9060", "dab17e")
IRON = ramp("16171c", "30333c", "494e59", "656b77", "878e9a", "b0b7c0")
CLOTH = ramp("4a3d30", "8d7d66", "ae9d82", "ccbd9e", "e2d6b8", "f4ecd6")
RED = ramp("35100e", "6c201c", "8e2e26", "b04434", "cc6248", "e68c68")
GOLD = ramp("4a2a10", "8a5316", "bd7e22", "e4ab3a", "f8d060", "fff0a0")


def wheel(m, x, y, r, name):
    ring = [(x, y + np.cos(a) * r, r + np.sin(a) * r) for a in np.linspace(0, 2 * np.pi, 41)]
    for i in range(4):
        a = np.pi * i / 4 + 0.2
        d = vec(0, np.cos(a), np.sin(a)) * (r - 1)
        m.tube([vec(x, y, r) - d, vec(x, y, r) + d], (0.7, 0.7), PALE_WOOD, name + "spoke")
    m.tube(ring, (1.0, 1.0), IRON, name)
    m.tube([(x, y + (p[1] - y) * 0.84, r + (p[2] - r) * 0.84) for p in ring], (1.0, 1.0), WOOD, name + "rim")
    m.ball((x, y, r), (2.4, 2.1, 2.1), IRON, name + "hub")


def wagon():
    m = Model()
    m.set_place(np.eye(3) * 0.94)
    for side in (-1, 1):
        wheel(m, side * 11.5, -14, 8.5, "back%d" % side)
        wheel(m, side * 11.5, 12, 7, "front%d" % side)
    for y, z in ((-14, 8.5), (12, 7)):
        m.tube([(-11, y, z), (11, y, z)], (1.4, 1.4), WOOD, "axle")
    m.block((0, -1, 11.5), (17, 46, 3), WOOD, "bed")
    for side in (-1, 1):  # the plank sides
        for i in range(3):
            m.block((side * 9, -1, 14.6 + i * 3.1), (1.6, 46 + i, 2.9), PALE_WOOD if i == 1 else WOOD, "plank%d%d" % (side, i), tone=0.18)
        for y in (-22, -8, 6, 20):
            m.block((side * 10.2, y, 17.4), (1.2, 2, 10.5), WOOD, "post%d%d" % (side, y), tone=0.3)
    for y in (-24, 22):
        m.block((0, y, 17.5), (18, 1.6, 9), WOOD, "end%d" % y)
    # the driver's board and the pole the animals pulled
    m.block((0, 25, 19), (17, 5, 1.6), PALE_WOOD, "seat", tone=0.2)
    m.tube([(0, 22, 9), (0, 33, 4), (0, 37, 2.5)], (1.3, 1.1), WOOD, "pole")
    m.tube([(-6, 35, 3.6), (6, 35, 3.6)], (1.1, 1.1), PALE_WOOD, "yoke")
    # the cloth over bent hoops, sagging between them
    ys = np.linspace(-24, 17, 25)
    arch = np.linspace(0, np.pi, 17)
    hoop = lambda y: 1 - 0.07 * np.sin((y + 24) / 41 * np.pi * 4) ** 2
    skin = [[(np.cos(a) * -10.4, y, 23.5 + np.sin(a) ** 0.75 * 15 * hoop(y)) for a in arch] for y in ys]
    for i in range(len(ys) - 1):
        dip = -0.10 if hoop((ys[i] + ys[i + 1]) / 2) < 0.97 else 0.08
        for k in range(len(arch) - 1):
            m.plate([skin[i][k], skin[i + 1][k], skin[i + 1][k + 1], skin[i][k + 1]], CLOTH, "cloth", dip)
    for i in (0, 6, 12, 18, 24):
        m.tube(skin[i], (0.62, 0.62), CLOTH, "cloth", pattern=lambda p, w, a: -0.35)
    return m


def depot():
    """A plank platform with a counter, goods and a plain cloth awning."""
    m = Model()
    for x in (-21, 0, 21):
        for y in (-13, 13):
            m.block((x, y, 2), (4, 4, 4), WOOD, "leg%d%d" % (x, y))
    m.block((0, 0, 5), (52, 34, 2.6), WOOD, "deck")
    for i in range(6):
        m.block((0, -14.2 + i * 5.7, 6.8), (52, 5, 1.2), PALE_WOOD if i % 2 else WOOD, "board%d" % i, tone=-0.1)
    for x in (-22.5, 22.5):
        m.tube([(x, -13, 6), (x, -13, 41)], (1.5, 1.5), WOOD, "post%d" % x)
        m.tube([(x, 9, 6), (x, 9, 33)], (1.5, 1.5), WOOD, "front%d" % x)
    # the awning: one plain colour (no bold stripes), with a scalloped front edge
    for i in range(8):
        x0, x1 = -26 + i * 6.5, -19.5 + i * 6.5
        m.plate([(x0, -15, 42), (x1, -15, 42), (x1, 13, 33), (x0, 13, 33)], RED, "awning", -0.25)
        mid = (x0 + x1) / 2
        m.plate([(x0, 13, 33), (x1, 13, 33), (x1, 13.4, 30.4), (mid, 13.4, 28.6), (x0, 13.4, 30.4)], RED, "edge", -0.1)
    # the counter with a pair of scales
    m.block((-3, 2, 12), (26, 7, 9), WOOD, "counter")
    m.block((-3, 2, 17), (29, 9, 1.6), PALE_WOOD, "top", tone=0.1)
    for x in (-10, -3, 4):
        m.block((x, 5.8, 12), (0.9, 0.5, 8), WOOD, "groove%d" % x, tone=-0.5)
    m.tube([(-3, 3, 18), (-3, 3, 26)], (0.8, 0.8), GOLD, "scales")
    m.tube([(-9, 3, 25), (3, 3, 26)], (0.7, 0.7), GOLD, "scales")
    for x, z in ((-9, 20.4), (3, 21.4)):
        m.tube([(x, 3, z), (x, 3, z + 4.6)], (0.62, 0.62), IRON, "string%d" % x)
        m.ball((x, 3, z), (3, 2.4, 1.2), GOLD, "pan%d" % x)
    # goods at both ends
    m.block((17, 6, 11.5), (10, 9, 8.6), PALE_WOOD, "crate")
    for z in (8.6, 14.4):
        m.block((17, 10.8, z), (10.4, 0.7, 1.6), WOOD, "slat%d" % z, tone=0.1)
    m.block((16, 5, 18), (7, 6, 4.6), WOOD, "box")
    m.tube([(-20, 11, 7), (-20, 11, 11), (-20, 11, 15)], (3.7, 4.5, 3.7), WOOD, "barrel")
    for z in (8.8, 14.2):
        m.block((-20, 15.2, z), (7, 0.6, 1.1), IRON, "hoop%d" % z)
    m.ball((9, 12, 9.4), (4.2, 3.6, 3.8), CLOTH, "sack")
    m.ball((9, 12, 13.4), (1.5, 1.4, 1.4), CLOTH, "sacktop")
    return m


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save an enlarged picture here")
    args = parser.parse_args()
    sheet = dmi.Dmi(*SIZE)
    shown = Image.new("RGBA", (SIZE[0] * 2, SIZE[1]), (74, 112, 48, 255))
    for i, (name, model, facing, centre) in enumerate((("wagon", wagon(), EAST, 5.5), ("depot", depot(), SOUTH, 0))):
        image = render(model, facing, SIZE, FOOT, centre)
        box = image.getbbox()
        if box[0] < 1 or box[1] < 1 or box[2] > SIZE[0] - 1 or box[3] > SIZE[1] - 1:
            print("cut off at the edge:", name, box)
            return 1
        shown.alpha_composite(image, (i * SIZE[0], 0))
        sheet.state(name).frame(image)
    if args.preview:
        shown.resize((shown.width * 8, shown.height * 8), Image.NEAREST).save(args.preview)
    sheet.to_file(OUTPUT)
    print("wrote", os.path.normpath(OUTPUT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
