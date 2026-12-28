"""Draws what turns by wind and water: windmill.dmi, water_wheel.dmi, millwork.dmi (axles, gears and the shaft ends that
join them), axle_upright.dmi and millstone.dmi, all in dwarfs/icons/structures.

Everything is drawn in the template colours, so it is seen in what it is built of: timber in the first, metal in the
second, cloth in the third and stone in the fourth (materials.dm). Shafts lie in the middle of their tile, so the
pictures of neighbours meet.

Nothing here is striped or quick. A sail is one plain sheet of cloth. A loop is as long as it takes the next blade, board
or cog to come to the place of the one before it, so it goes on without a jump, and every frame moves less than three pixels.

Run from the repository root:
    python3 tools/sprites/create_millwork.py [--preview folder]
"""

import argparse
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
FINE = 4  # shapes are cut out this many times finer
DELAY = 2
LINE = (18, 17, 18)
WOOD, METAL, CLOTH, STONE, PLAIN = range(1, 6)
TEMPLATES = {
    WOOD: [(20 * n, 0, 0) for n in range(1, 10)],
    METAL: [(0, 20 * n, 0) for n in range(1, 10)],
    CLOTH: [(0, 0, 20 * n) for n in range(1, 10)],
    STONE: [(95, 18, 89), (125, 34, 118), (143, 46, 135), (160, 60, 152), (182, 77, 173), (203, 97, 195), (220, 115, 212),
            (238, 137, 230), (255, 159, 248)],
}


class Picture:
    def __init__(self, width, height):
        self.width, self.height = width, height
        self.kind = np.zeros((height, width), np.uint8)
        self.shade = np.zeros((height, width), np.uint8)
        self.plain = np.zeros((height, width, 3), np.uint8)
        self.alpha = np.full((height, width), 255, np.uint8)

    # What a shape covers.

    def cut(self, draw):
        image = Image.new("L", (self.width * FINE, self.height * FINE))
        draw(ImageDraw.Draw(image))
        return np.array(image.resize((self.width, self.height), Image.Resampling.BOX)) >= 128

    def polygon(self, points):
        return self.cut(lambda pen: pen.polygon([(x * FINE, y * FINE) for x, y in points], fill=255))

    def oval(self, x, y, rx, ry):
        return self.cut(lambda pen: pen.ellipse([(x - rx) * FINE, (y - ry) * FINE, (x + rx) * FINE, (y + ry) * FINE], fill=255))

    def bar(self, x1, y1, x2, y2, wide):
        """A straight piece from one point to the other."""
        long = math.hypot(x2 - x1, y2 - y1) or 1
        nx, ny = -(y2 - y1) / long * wide / 2, (x2 - x1) / long * wide / 2
        return self.polygon([(x1 + nx, y1 + ny), (x2 + nx, y2 + ny), (x2 - nx, y2 - ny), (x1 - nx, y1 - ny)])

    def box(self, x1, y1, x2, y2):
        """Whole pixels, the last ones included."""
        mask = np.zeros((self.height, self.width), bool)
        mask[max(0, y1):max(0, y2 + 1), max(0, x1):max(0, x2 + 1)] = True
        return mask

    # Paint.

    def fill(self, mask, kind, shade):
        self.kind[mask] = kind
        self.shade[mask] = np.clip(shade, 1, 9) if np.isscalar(shade) else np.clip(shade, 1, 9)[mask]

    def stain(self, mask, colour):
        self.kind[mask] = PLAIN
        self.plain[mask] = colour

    def darker(self, mask, by):
        """Shades what is there already."""
        mask = mask & (self.kind > 0) & (self.kind < PLAIN)
        self.shade[mask] = np.clip(self.shade[mask].astype(int) - by, 1, 9)

    def rimmed(self, mask, kind, shade, edge):
        """A flat shape with a darker edge of its own stuff."""
        self.fill(mask, kind, shade)
        self.fill(mask & ~inside(mask), kind, edge)

    def over(self, other):
        there = other.kind > 0
        for name in ("kind", "shade", "plain", "alpha"):
            getattr(self, name)[there] = getattr(other, name)[there]

    def pixels(self, line=True):
        out = np.zeros((self.height, self.width, 4), np.uint8)
        for kind, colours in TEMPLATES.items():
            there = self.kind == kind
            out[there, :3] = np.array(colours, np.uint8)[self.shade[there] - 1]
        out[self.kind == PLAIN, :3] = self.plain[self.kind == PLAIN]
        solid = self.kind > 0
        out[solid, 3] = self.alpha[solid]
        if line:
            padded = np.pad(solid, 1)
            beside = padded[:-2, 1:-1] | padded[2:, 1:-1] | padded[1:-1, :-2] | padded[1:-1, 2:]
            out[beside & ~solid] = (*LINE, 255)
        return out


def inside(mask):
    padded = np.pad(mask, 1)
    return mask & padded[:-2, 1:-1] & padded[2:, 1:-1] & padded[1:-1, :-2] & padded[1:-1, 2:]


def turned(x, y, reach, degrees, squash=1.0):
    angle = math.radians(degrees)
    return x + reach * math.cos(angle), y - reach * math.sin(angle) * squash


# ---- the windmill -----------------------------------------------------------------------------

MILL = 96
MILL_FRAMES = 24
MIDDLE = 48
HUB = 44
SAIL = 39


def tower(front):
    """A timber tower on a stone foot, under a small roof."""
    p = Picture(MILL, MILL)
    p.rimmed(p.polygon([(32.5, 95), (63.5, 95), (61.5, 84), (34.5, 84)]), STONE, 5, 3)
    p.fill(p.box(36, 85, 59, 85), STONE, 7)
    for x, y in ((41, 88), (52, 87), (57, 91), (46, 92), (36, 91)):
        p.fill(p.box(x, y, x + 3, y), STONE, 4)
    body = p.polygon([(35.5, 85), (60.5, 85), (55.5, 40), (40.5, 40)])
    shade = np.full((MILL, MILL), 5)
    xs = np.arange(MILL)
    for y in range(MILL):
        half = 7.5 + (y - 40) * 5 / 45
        across = (xs + 0.5 - MIDDLE) / max(1, half)
        shade[y] = np.where(across < -0.55, 5, np.where(across < 0.35, 6, np.where(across < 0.75, 5, 4)))
    p.fill(body, WOOD, shade)
    p.fill(body & ~inside(body), WOOD, 3)
    for y in (52, 64, 75): # where the boards meet
        p.darker(p.box(0, y, MILL - 1, y) & body, 1)
    if front:
        p.rimmed(p.polygon([(44, 85), (52, 85), (52, 74), (48, 71.5), (44, 74)]), WOOD, 3, 2)
        p.fill(p.box(50, 79, 50, 79), METAL, 7)
    else:
        p.rimmed(p.box(45, 62, 50, 68), WOOD, 2, 3)
    roof = p.polygon([(36.5, 42), (59.5, 42), (57, 35), (48, 28), (39, 35)])
    p.rimmed(roof, WOOD, 4, 2)
    p.fill(p.box(40, 40, 56, 40) & roof, WOOD, 3)
    return p


def sails(p, degrees, way):
    """Four sails seen from before (way 1) or behind (way -1)."""
    for blade in range(4):
        angle = degrees + 90 * blade
        along = math.radians(angle)
        ux, uy = math.cos(along) * way, -math.sin(along)
        vx, vy = -math.sin(along) * way, -math.cos(along)

        def at(reach, aside):
            return MIDDLE + ux * reach + vx * aside, HUB + uy * reach + vy * aside
        p.rimmed(p.polygon([at(11, -0.5), at(SAIL, -0.5), at(SAIL, -9.5), at(11, -7.5)]), CLOTH, 7 if way > 0 else 6, 5 if way > 0 else 4)
        p.fill(p.bar(*at(0, 0), *at(SAIL + 0.5, 0), 2.4), WOOD, 5)
    p.rimmed(p.oval(MIDDLE, HUB, 4, 4), METAL, 6, 3)
    p.fill(p.box(47, 43, 48, 43), METAL, 8)


def sails_aside(p, degrees):
    """The same from the side, turning at the east end of the tower: a near sail hides a far one."""
    x = 60.5
    p.fill(p.box(55, HUB - 2, 60, HUB + 1), WOOD, 4)
    p.fill(p.box(55, HUB - 2, 60, HUB - 2), WOOD, 6)
    blades = []
    for blade in range(4):
        angle = math.radians(degrees + 90 * blade)
        blades.append((math.cos(angle), math.sin(angle)))
    for near, up in sorted(blades):
        def at(reach, aside):
            # aside lies in the round of the sails too, and leans a little out of it
            return x + 1 - aside * 0.42, HUB - (reach * up + aside * near) + 0.22 * (reach * near - aside * up)
        p.fill(p.polygon([at(11, 0), at(SAIL, 0), at(SAIL, -9), at(11, -7)]), CLOTH, 6) # too narrow for an edge
        p.fill(p.bar(*at(0, 0), *at(SAIL + 0.5, 0), 2.4), WOOD, 5)
    p.rimmed(p.box(59, HUB - 3, 63, HUB + 2), METAL, 6, 3)


def windmill(degrees):
    """South, north, east, west."""
    south = tower(True)
    sails(south, degrees, 1)
    north = Picture(MILL, MILL)
    sails(north, degrees, -1)
    north.over(tower(False))
    east = tower(False)
    sails_aside(east, degrees)
    east = east.pixels()
    return [south.pixels(), north.pixels(), east, east[:, ::-1]]


# ---- the water wheel --------------------------------------------------------------------------

WHEEL = 64
WHEEL_FRAMES = 12
AXIS = 47.5 # the middle of the tile it stands on
RIM = 20
WATERLINE = 56


def sunk(pixels):
    """What is under the water shows through it, less and less."""
    pixels = pixels.copy()
    for y in range(WATERLINE, WHEEL):
        row = pixels[y]
        there = row[:, 3] > 0
        row[there, 3] = max(0, 110 - (y - WATERLINE) * 14)
    return pixels


def wheel_facing(degrees):
    """Its shaft runs north and south."""
    p = Picture(WHEEL, WHEEL)
    for board in range(8):
        a = degrees + 45 * board
        p.fill(p.bar(*turned(32, AXIS, RIM - 4, a), *turned(32, AXIS, RIM + 3.5, a), 3.4), WOOD, 4)
    ring = p.oval(32, AXIS, RIM, RIM) & ~p.oval(32, AXIS, RIM - 4.6, RIM - 4.6)
    for board in range(4):
        a = degrees + 45 * board
        p.fill(p.bar(*turned(32, AXIS, -RIM + 3, a), *turned(32, AXIS, RIM - 3, a), 2.2), WOOD, 4)
    p.fill(ring, WOOD, 6)
    p.fill(ring & ~inside(ring), WOOD, 4)
    p.rimmed(p.oval(32, AXIS, 5, 5), WOOD, 5, 3)
    out = sunk(p.pixels())
    shaft = shaft_down(48, 63, WHEEL, WHEEL, 32)
    there = shaft[:, :, 3] > 0
    out[there] = shaft[there]
    return out


def shaft_down(top, bottom, width, height, middle):
    """The end of a shaft that comes towards us."""
    p = Picture(width, height)
    for i, tone in enumerate((4, 6, 7, 6, 5, 3)):
        p.fill(p.box(middle - 3 + i, top, middle - 3 + i, bottom), WOOD, tone)
    p.fill(p.box(middle - 3, top, middle + 2, top + 1), METAL, 5)
    out = p.pixels(line=False)
    for y in range(top, bottom + 1):
        for x in (middle - 4, middle + 3):
            out[y, x] = (*LINE, 255)
    return out


def wheel_aside(degrees):
    """Its shaft runs west and east, and its boards come down before us."""
    p = Picture(WHEEL, WHEEL)
    top, bottom = AXIS - RIM - 1.5, AXIS + RIM + 1.5
    p.fill(p.polygon([(25, top + 1), (39, top + 1), (39, bottom), (25, bottom)]), WOOD, 4)
    boards = []
    for board in range(8):
        a = math.radians(degrees + 45 * board)
        if math.cos(a) > 0.05:
            boards.append((AXIS - (RIM + 1) * math.sin(a), max(1.6, 4.6 * math.cos(a))))
    for y, high in boards:
        up = max(top + 1, y - high / 2) # none stands out over the rim, or the wheel would seem to hop
        p.fill(p.polygon([(24, up), (40, up), (40, y + high / 2), (24, y + high / 2)]), WOOD, 5)
    for x in (24, 37):
        side = p.polygon([(x, top + 1), (x + 3, top + 1), (x + 3, bottom), (x, bottom)])
        p.fill(side, WOOD, 6 if x < 30 else 5)
    p.fill(p.box(24, int(top) + 1, 39, int(top) + 2), WOOD, 7)
    out = sunk(p.pixels())
    shaft = Picture(WHEEL, WHEEL)
    for i, tone in enumerate((5, 7, 6, 5, 4, 3)):
        for x1, x2 in ((16, 22), (41, 47)):
            shaft.fill(shaft.box(x1, 45 + i, x2, 45 + i), WOOD, tone)
    for x in (21, 41):
        shaft.fill(shaft.box(x, 45, x + 1, 50), METAL, 5)
    ends = shaft.pixels(line=False)
    for y in (44, 51):
        for x1, x2 in ((16, 22), (41, 47)):
            ends[y, x1:x2 + 1] = (*LINE, 255)
    there = ends[:, :, 3] > 0
    out[there] = ends[there]
    return out


def water_wheel(degrees):
    facing = wheel_facing(degrees)
    aside = wheel_aside(degrees)
    return [facing, facing[:, ::-1], aside, aside]


# ---- axles, gears and shaft ends ----------------------------------------------------------------

TILE = 32
AXLE_FRAMES = 12
GEAR_FRAMES = 16
ROUND = (5, 7, 6, 5, 4, 3)


def shaft_tones(turn):
    """The six rows of a lying shaft. A lath nailed along it comes over the top and goes down, a shade lighter."""
    tones = list(ROUND)
    for lath in range(3):
        angle = 120 * (lath + turn)
        if angle % 360 <= 180:
            row = round(2.5 - 2.5 * math.cos(math.radians(angle % 360)))
            tones[row] += 1
    return tones


def shaft_across(turn, x1, x2, width=TILE, height=TILE, top=13):
    p = Picture(width, height)
    for i, tone in enumerate(shaft_tones(turn)):
        p.fill(p.box(x1, top + i, x2, top + i), WOOD, tone)
    return p


def shaft_along(turn, y1, y2, width=TILE, height=TILE, left=13):
    p = Picture(width, height)
    for i, tone in enumerate(shaft_tones(turn)):
        p.fill(p.box(left + i, y1, left + i, y2), WOOD, tone)
    return p


def lined(p, across):
    """A line along the sides of a shaft, but not across its ends, where the next one goes on."""
    out = p.pixels(line=False)
    solid = out[:, :, 3] > 0
    padded = np.pad(solid, 1)
    beside = padded[:-2, 1:-1] | padded[2:, 1:-1] if across else padded[1:-1, :-2] | padded[1:-1, 2:]
    out[beside & ~solid] = (*LINE, 255)
    return out


def laid(under, *upper):
    under = under.copy()
    for pixels in upper:
        there = pixels[:, :, 3] > 0
        under[there] = pixels[there]
    return under


def axle(turn):
    """South, north, east, west: the way it runs."""
    trestle = Picture(TILE, TILE)
    for x in (6, 23):
        trestle.fill(trestle.box(x, 17, x + 2, 24), WOOD, 4)
        trestle.fill(trestle.box(x - 1, 23, x + 3, 24), WOOD, 3)
    band = Picture(TILE, TILE)
    for x in (7, 24):
        band.fill(band.box(x, 13, x, 18), METAL, 5)
        band.fill(band.box(x, 14, x, 14), METAL, 7)
    across = laid(trestle.pixels(), lined(shaft_across(turn, 0, 31), True), band.pixels(line=False))
    sill = Picture(TILE, TILE)
    for y in (6, 23):
        sill.fill(sill.box(9, y, 22, y + 2), WOOD, 4)
        sill.fill(sill.box(9, y + 2, 22, y + 2), WOOD, 3)
    band = Picture(TILE, TILE)
    for y in (7, 24):
        band.fill(band.box(13, y, 18, y), METAL, 5)
        band.fill(band.box(14, y, 14, y), METAL, 7)
    along = laid(sill.pixels(), lined(shaft_along(turn, 0, 31), False), band.pixels(line=False))
    return [along, along, across, across]


def shaft_end(turn, wide=4):
    """From the edge of a tile to the machine on it, for each side. wide is how far in it goes from the sides."""
    out = {}
    for way in ("south", "north"):
        y1, y2 = (26, 31) if way == "south" else (0, 3)
        p = shaft_along(turn, y1, y2)
        p.fill(p.box(13, y1 if way == "south" else y2, 18, y1 if way == "south" else y2), METAL, 5)
        out[way] = lined(p, False)
    for way in ("east", "west"):
        x1, x2 = (32 - wide, 31) if way == "east" else (0, wide - 1)
        p = shaft_across(turn, x1, x2)
        p.fill(p.box(x1 if way == "east" else x2, 13, x1 if way == "east" else x2, 18), METAL, 5)
        out[way] = lined(p, True)
    return out


def gears(degrees, engaged=True):
    """A cogwheel lying on a frame, and the handle that lets it out of line."""
    p = Picture(TILE, TILE)
    for x in (3, 26):
        p.fill(p.box(x, 11, x + 2, 27), WOOD, 4)
        p.fill(p.box(x, 11, x + 2, 11), WOOD, 6)
    p.fill(p.box(6, 14, 25, 23), WOOD, 2)
    p.fill(p.box(3, 24, 28, 27), WOOD, 3)
    p.fill(p.box(3, 24, 28, 24), WOOD, 4)
    y = 15 if engaged else 18
    squash = 0.72
    p.fill(p.oval(16, y + 3, 13.6, 13.6 * squash) & (p.kind > 0), WOOD, 1) # its shadow on the frame
    for low in (4, 3, 2, 1): # its side
        p.fill(p.oval(16, y + low, 10.5, 10.5 * squash), WOOD, 3)
    cogs = []
    for cog in range(12):
        cogs.append(turned(16, y, 11.4, degrees + 30 * cog, squash))
    for cx, cy in cogs:
        p.fill(p.oval(cx, cy + 1.5, 1.7, 2.2), WOOD, 3)
        p.fill(p.oval(cx, cy, 1.7, 1.5), WOOD, 6)
    face = p.oval(16, y, 10.5, 10.5 * squash)
    p.rimmed(face, WOOD, 6, 5)
    for spoke in range(4): # openings between the spokes
        a = degrees + 45 + 90 * spoke
        hx, hy = turned(16, y, 5.6, a, squash)
        p.fill(p.oval(hx, hy, 2.1, 1.6), WOOD, 4)
    p.rimmed(p.oval(16, y, 2.8, 2.3), METAL, 6, 4)
    grip = Picture(TILE, TILE)
    if engaged:
        grip.fill(grip.bar(6, 25, 3.5, 17, 1.8), METAL, 5)
        grip.fill(grip.oval(3.5, 16, 1.6, 1.6), WOOD, 7)
    else:
        grip.fill(grip.bar(6, 25, 10.5, 28, 1.8), METAL, 5)
        grip.fill(grip.oval(11.5, 28.5, 1.6, 1.6), WOOD, 7)
    return laid(p.pixels(), grip.pixels())


def post(turn, height=48):
    """An upright axle, from its socket in the floor to the ceiling."""
    p = Picture(TILE, height)
    p.rimmed(p.oval(16, height - 11, 8, 4.5), WOOD, 4, 3)
    p.rimmed(p.oval(16, height - 13, 6, 3.4), METAL, 5, 3)
    for i, tone in enumerate(shaft_tones(turn)):
        p.fill(p.box(13 + i, 2, 13 + i, height - 12), WOOD, tone)
    for y in (4, height - 18):
        for i, tone in enumerate((4, 6, 5, 5, 4, 3)):
            p.fill(p.box(13 + i, y, 13 + i, y + 1), METAL, tone)
    return p.pixels()


# ---- the millstone ------------------------------------------------------------------------------

STONE_FRAMES = 24
HIGH = 48
MEAL = {
    "grain": [(176, 134, 58), (202, 160, 80)],
    "flour": [(214, 208, 192), (236, 232, 220)],
    "dye_blue": [(36, 52, 118), (56, 76, 152)],
    "dye_red": [(120, 30, 34), (154, 48, 46)],
    "dye_green": [(38, 92, 50), (58, 122, 66)],
    "dye_black": [(26, 25, 30), (46, 44, 52)],
}


def drum(p, y, rx, ry, high, tone):
    """A round stone: its side in soft light from the left, and its top."""
    shade = np.full((p.height, p.width), tone - 1)
    xs = (np.arange(p.width) + 0.5 - 16) / rx
    shade[:] = np.where(xs < -0.7, tone - 1, np.where(xs < 0.2, tone, np.where(xs < 0.7, tone - 1, tone - 2)))
    side = p.oval(16, y, rx, ry)
    for low in range(1, high + 1):
        side |= p.oval(16, y + low, rx, ry)
    p.fill(side, STONE, shade)
    top = p.oval(16, y, rx, ry)
    p.rimmed(top, STONE, tone + 1, tone)
    return side, top


def millstone(degrees):
    p = Picture(TILE, HIGH)
    for x in (3, 26): # the far legs of the hopper
        p.fill(p.box(x, 12, x + 1, 36), WOOD, 3)
    drum(p, 36, 13, 6, 6, 4)
    p.darker(p.oval(16, 35, 11, 5), 2)
    drum(p, 27, 12, 5.5, 6, 5)
    # The iron it is turned by lies across its top, with a clamp on either side of the rim.
    for end in (0, 180):
        x, y = turned(16, 27, 9.5, degrees + end, 5.5 / 12)
        p.fill(p.bar(16, 27, x, y, 2), METAL, 5)
        p.fill(p.oval(x, y, 1.6, 1.3), METAL, 6)
        x, y = turned(16, 27, 12, degrees + end, 5.5 / 12)
        if math.sin(math.radians(degrees + end)) < -0.1:
            p.fill(p.box(round(x) - 1, round(y), round(x), round(y) + 4), METAL, 4)
    p.fill(p.oval(16, 27, 2.6, 1.8), METAL, 4)
    # The hopper.
    p.rimmed(p.polygon([(8, 9), (24, 9), (18.5, 21), (13.5, 21)]), WOOD, 5, 4)
    p.darker(p.polygon([(19, 9), (24, 9), (18.5, 21), (17, 21)]), 1)
    p.rimmed(p.oval(16, 9, 8.5, 3.4), WOOD, 6, 5)
    p.fill(p.oval(16, 9.3, 6.6, 2.2), WOOD, 2)
    p.fill(p.box(4, 13, 8, 14), WOOD, 4)
    p.fill(p.box(23, 13, 27, 14), WOOD, 4)
    for x in (3, 26):
        p.fill(p.box(x, 11, x + 2, 41), WOOD, 5)
        p.fill(p.box(x + 2, 11, x + 2, 41), WOOD, 4)
    # Where the meal comes out.
    p.rimmed(p.polygon([(10, 40), (22, 40), (23, 46), (9, 46)]), WOOD, 5, 4)
    p.fill(p.polygon([(11.5, 41.5), (20.5, 41.5), (21, 44.5), (11, 44.5)]), WOOD, 2)
    return p.pixels()


def meal(kind, hopper):
    p = Picture(TILE, HIGH)
    dark, light = MEAL[kind]
    if hopper:
        p.stain(p.oval(16, 9, 6.2, 2.2), dark)
        p.stain(p.oval(15.5, 8.4, 4, 1.3), light)
    else:
        p.stain(p.polygon([(12, 42), (20, 42), (20.6, 44.4), (11.4, 44.4)]), dark)
        p.stain(p.oval(15.5, 42.8, 3, 1.1), light)
    return p.pixels(line=False)


# ---- putting it together --------------------------------------------------------------------------


def images(frames):
    return [Image.fromarray(f) for f in frames]


def still_and_turning(sheet, name, draw, count, dirs=1):
    """name stands still, and name_turning goes round. draw(part of the loop) gives every direction, or one picture."""
    still = sheet.state(name, dirs=dirs)
    first = draw(0)
    still.frames, still.delays = images(first if dirs > 1 else [first]), [1]
    turning = sheet.state(name + "_turning", dirs=dirs)
    turning.frames, turning.delays = [], []
    for i in range(count):
        frame = draw(i / count)
        turning.frames += images(frame if dirs > 1 else [frame])
        turning.delays.append(DELAY)


def make():
    sheets = {}
    mill = sheets["windmill"] = dmi.Dmi(MILL, MILL)
    still_and_turning(mill, "windmill", lambda part: windmill(20 + 90 * part), MILL_FRAMES, 4)
    wheel = sheets["water_wheel"] = dmi.Dmi(WHEEL, WHEEL)
    still_and_turning(wheel, "wheel", lambda part: water_wheel(12 - 45 * part), WHEEL_FRAMES, 4)
    work = sheets["millwork"] = dmi.Dmi(TILE, TILE)
    still_and_turning(work, "axle", axle, AXLE_FRAMES, 4)
    for way in ("south", "north", "east", "west"):
        still_and_turning(work, "end_" + way, lambda part, side=way: shaft_end(part)[side], AXLE_FRAMES)
    for way in ("east", "west"): # a pump is slimmer than its tile
        still_and_turning(work, "end_long_" + way, lambda part, side=way: shaft_end(part, 7)[side], AXLE_FRAMES)
    still_and_turning(work, "gears", lambda part: gears(8 + 90 * part), GEAR_FRAMES)
    apart = work.state("gears_apart")
    apart.frames, apart.delays = images([gears(8, False)]), [1]
    upright = sheets["axle_upright"] = dmi.Dmi(TILE, 48)
    still_and_turning(upright, "axle", post, AXLE_FRAMES)
    stone = sheets["millstone"] = dmi.Dmi(TILE, HIGH)
    still_and_turning(stone, "millstone", lambda part: millstone(25 + 180 * part), STONE_FRAMES)
    for kind in MEAL:
        for hopper in (True, False):
            state = stone.state(("hopper_" if hopper else "trough_") + kind)
            state.frames, state.delays = images([meal(kind, hopper)]), [1]
    return sheets


def seen(image, colours):
    """A picture in the colours of real stuff."""
    p = np.array(image)
    out = p.copy()
    for kind, palette in colours.items():
        for a, b in zip(TEMPLATES[kind], palette):
            out[(p[:, :, 0] == a[0]) & (p[:, :, 1] == a[1]) & (p[:, :, 2] == a[2]) & (p[:, :, 3] > 0), :3] = b[:3]
    return Image.fromarray(out)


def preview(sheets, folder):
    os.makedirs(folder, exist_ok=True)
    palettes = {s.name: [s.frames[0].convert("RGBA").getpixel((x, 0)) for x in range(9)]
                for s in dmi.Dmi.from_file(os.path.join(ICONS, "palettes.dmi")).states}
    colours = {WOOD: palettes["pine"], METAL: palettes["iron"], CLOTH: palettes["cloth"], STONE: palettes["soapstone"]}
    for name, sheet in sheets.items():
        rows = []
        for state in sheet.states:
            count = len(state.delays)
            picks = [0] if count == 1 else [0, count // 3, 2 * count // 3]
            rows += [seen(state.frames[f * state.dirs + d], colours) for f in picks for d in range(state.dirs)]
        wide = 4 if sheet.width > 40 else 8
        page = Image.new("RGBA", (wide * sheet.width, math.ceil(len(rows) / wide) * sheet.height), (88, 104, 62, 255))
        for i, image in enumerate(rows):
            page.alpha_composite(image, ((i % wide) * sheet.width, i // wide * sheet.height))
        scale = 3 if sheet.width > 40 else 5
        page.resize((page.width * scale, page.height * scale), Image.NEAREST).convert("RGB").save(os.path.join(folder, name + ".png"))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    args = parser.parse_args()
    sheets = make()
    for name, sheet in sheets.items():
        sheet.to_file(os.path.join(ICONS, "structures", name + ".dmi"))
    if args.preview:
        preview(sheets, args.preview)


if __name__ == "__main__":
    main()
