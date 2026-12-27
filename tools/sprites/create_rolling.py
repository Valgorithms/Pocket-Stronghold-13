"""Draws the things on wheels, standing, rolling and tipping out their load.

- minecart.dmi: minecart and minecart_full, front on and from the side, each standing and rolling (a movement
  state, which the client plays by itself while the cart glides from tile to tile), and minecart_tipping, played once
  with flick() when the cart tips its load out.
- trade.dmi: the wagon facing either way, standing and rolling. The standing wagon facing east is the picture everything
  else is made from; it is kept as it is.

Run from the repository root:
    python3 tools/sprites/create_rolling.py [--preview preview.png]
"""

import argparse
import math
import os
import sys

import numpy as np
from PIL import Image, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

STRUCTURES = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures")

RIM = (88, 40, 5, 255)
INSIDE = (30, 14, 2, 255)
GRAIN = (48, 31, 18, 255)
PLANK = (49, 24, 0, 255)
EDGE = (95, 61, 35, 255)
BAND = (70, 70, 70, 255)
RIVET = (48, 48, 48, 255)
TYRE = (30, 14, 2, 255)
SPOKE = (74, 60, 48, 255)
HUB = (104, 104, 104, 255)
STONE = [(62, 58, 56, 255), (84, 80, 77, 255), (106, 101, 97, 255), (126, 121, 116, 255)]
CLEAR = (0, 0, 0, 0)

ROLLING = 4     # pictures of a wheel on its way round; a spoke then stands where its neighbour stood
TIPPING = [0, 0.35, 0.8, 1, 1, 1, 0.7, 0.3]


def add(sheet, name, frames, delays=None, dirs=1, movement=False):
    """Adds state name to the sheet, in place of an older one of its kind. frames holds every direction in turn."""
    sheet.states = [s for s in sheet.states if s.name != name or bool(s.movement) != movement]
    state = sheet.state(name, dirs=dirs)
    state.movement = movement
    state.frames = [f if isinstance(f, Image.Image) else Image.fromarray(f) for f in frames]
    state.delays = list(delays) if delays else [1] * (len(frames) // dirs)


# ---- minecart -------------------------------------------------------------------------------


def wheel(canvas, cx, cy, turn, radius=4):
    """An iron-shod wheel with four spokes, turned a share of the way from one spoke to the next."""
    for y in range(-radius, radius + 1):
        for x in range(-radius, radius + 1):
            far = math.hypot(x, y)
            if far > radius + 0.3:
                continue
            colour = TYRE
            if far < 1.2:
                colour = HUB
            elif far < radius - 0.6:
                angle = (math.degrees(math.atan2(y, x)) - turn * 90) % 90
                off = min(angle, 90 - angle)
                colour = SPOKE if math.sin(math.radians(off)) * far < 0.75 else TYRE
            canvas[cy + y, cx + x] = colour


def load_heap(canvas, left, right, top):
    """Lumps of stone heaped over the rim of a tub, which has its rim on row top."""
    middle = (left + right) / 2
    wide = (right - left) / 2
    for x in range(left, right + 1):
        share = 1 - abs(x - middle) / (wide + 0.5)
        high = round(5.4 * share ** 0.6 + (1.0 if (x * 7) % 5 < 2 else 0))
        for up in range(high):
            lump = ((x + up * 2) // 3 + up // 2 * 2) % 3
            shade = lump + (1 if up >= high - 2 else 0)
            if (x + up * 2) % 3 == 0 and up < high - 1:
                shade = 0
            canvas[top - up, x] = STONE[min(3, shade)]


def cart_side(turn=0, tip=0, full=False):
    """The cart from the side, facing east. tip leans its tub over the front wheel, 1 being all the way."""
    tub = np.zeros((32, 32, 4), np.uint8)
    top, bottom = 12, 21
    if full:
        load_heap(tub, 5, 26, top + 1)
    for x in range(3, 29):
        tub[top, x] = RIM
        tub[top + 1, x] = INSIDE if not full and 4 < x < 27 else RIM
    for y in range(top + 2, bottom + 1):
        inward = (y - top - 2) // 2
        left, right = 4 + inward, 27 - inward
        for x in range(left, right + 1):
            row = y - top - 2
            colour = PLANK if row % 3 else GRAIN
            if row % 3 == 1 and (x * 5 + row) % 11 == 0:
                colour = GRAIN
            if x in (left, right):
                colour = RIM
            elif x in (left + 1,):
                colour = EDGE
            tub[y, x] = colour
        for x in (9, 10, 21, 22):
            tub[y, x] = RIVET if (y - top) % 3 == 0 and x in (9, 22) else BAND
    tub[bottom, 9:23] = RIM
    canvas = np.zeros((32, 32, 4), np.uint8)
    canvas[22, 7:25] = RIVET
    canvas[23, 7:25] = TYRE
    if tip:
        tub = tilt(tub, 21, 21, 38 * tip)
    wheel(canvas, 9, 24, turn)
    wheel(canvas, 22, 24, turn)
    seen = tub[:, :, 3] > 0
    canvas[seen] = tub[seen]
    # The tub hangs between the wheels, so the wheels show over its foot.
    if not tip:
        wheel(canvas, 9, 24, turn)
        wheel(canvas, 22, 24, turn)
    return canvas


def tilt(picture, cx, cy, degrees):
    """The picture turned clockwise about cx, cy."""
    turned = np.zeros_like(picture)
    s, c = math.sin(math.radians(degrees)), math.cos(math.radians(degrees))
    for y in range(32):
        for x in range(32):
            sx = round((x - cx) * c + (y - cy) * s + cx)
            sy = round(-(x - cx) * s + (y - cy) * c + cy)
            if 0 <= sx < 32 and 0 <= sy < 32:
                turned[y, x] = picture[sy, sx]
    return turned


def cart_front(front, turn=0, tip=0, full=False, behind=False):
    """The cart front on, from the picture the game had. tip opens the tub to whoever stands before it."""
    canvas = np.array(front.convert("RGBA"))
    # What shows of the wheels front on is the tread, which runs down them.
    for left in (5, 17) if not behind else (6, 18):
        for x in range(left, left + 5):
            for y in range(24, 29):
                if canvas[y, x][3] and tuple(canvas[y, x]) == TYRE and (y - round(turn * 4)) % 4 == 0:
                    canvas[y, x] = GRAIN
    if full:
        heap = np.zeros_like(canvas)
        load_heap(heap, 6, 25, 14)
        seen = (heap[:, :, 3] > 0)
        canvas[seen] = heap[seen]
    if tip:
        down = round(3 * tip)
        tub = canvas[12:24].copy()
        canvas[12:24] = 0
        if behind:
            # Leaning away: its rim goes up and the back of it shows.
            grown = np.array(Image.fromarray(tub).resize((32, 12 + down), Image.NEAREST))
            canvas[12 - down:24] = grown
        else:
            # Leaning this way: the rim drops, and more of the inside shows over it.
            for y in range(12):
                seen = tub[y, :, 3] > 0
                canvas[min(27, 12 + down + y)][seen] = tub[y][seen]
            for y in range(down):
                canvas[12 + y, 6 + (y == 0):28 - (y == 0)] = INSIDE if y else RIM
    return canvas


def draw_cart(path):
    sheet = dmi.Dmi.from_file(path)
    kept = [s for s in sheet.states if s.name == "minecart" and not s.movement][0].frames[0]
    front = kept.convert("RGBA")

    def views(**how):
        south = Image.fromarray(cart_front(front, **how))
        north = ImageOps.mirror(Image.fromarray(cart_front(front, behind=True, **how)))
        east = Image.fromarray(cart_side(**how))
        west = ImageOps.mirror(Image.fromarray(cart_side(**dict(how))))
        return [south, north, east, west]

    for name, full in (("minecart", False), ("minecart_full", True)):
        add(sheet, name, views(full=full), dirs=4)
        frames = []
        for n in range(ROLLING):
            frames += views(turn=n / ROLLING, full=full)
        add(sheet, name, frames, [1] * ROLLING, dirs=4, movement=True)
    frames = []
    for tip in TIPPING:
        frames += views(tip=tip)
    add(sheet, "minecart_tipping", frames, [1, 1, 1, 1, 2, 2, 1, 1], dirs=4)
    sheet.to_file(path)
    return sheet


# ---- wagon ----------------------------------------------------------------------------------

WHEELS = ((13, 48, 9), (37, 49, 8))    # the middle of each wheel in the picture, and how far its spokes go


def wagon_rolling(picture, share):
    """The wagon with its wheels turned a share of the way from one spoke to the next."""
    source = np.array(picture)
    out = source.copy()
    for cx, cy, reach in WHEELS:
        s, c = math.sin(math.radians(45 * share)), math.cos(math.radians(45 * share))
        for y in range(-reach, reach + 1):
            for x in range(-reach, reach + 1):
                if 1.5 < math.hypot(x, y) < reach - 1.4:
                    out[cy + y, cx + x] = source[cy + round(-x * s + y * c), cx + round(x * c + y * s)]
    return Image.fromarray(out)


def draw_wagon(path):
    sheet = dmi.Dmi.from_file(path)
    kept = [s for s in sheet.states if s.name == "wagon" and not s.movement][0].frames[0].convert("RGBA")
    back = ImageOps.mirror(kept)
    add(sheet, "wagon", [kept, kept, kept, back], dirs=4)
    frames = []
    for n in range(4):
        turned = wagon_rolling(kept, n / 4)
        frames += [turned, turned, turned, ImageOps.mirror(turned)]
    add(sheet, "wagon", frames, [1.5] * 4, dirs=4, movement=True)
    sheet.to_file(path)
    return sheet


def preview(sheets, path):
    rows = []
    for sheet, names in sheets:
        for state in sheet.states:
            if state.name in names:
                rows.append((sheet, state))
    wide = max(len(state.frames) // state.dirs for _, state in rows)
    out = Image.new("RGBA", (wide * 66 * 3, sum(state.dirs * (sheet.height + 2) * 3 for sheet, state in rows)), (92, 104, 84, 255))
    y = 0
    for sheet, state in rows:
        for d in range(state.dirs):
            for n in range(len(state.frames) // state.dirs):
                picture = state.frames[n * state.dirs + d].resize((sheet.width * 3, sheet.height * 3), Image.NEAREST)
                out.alpha_composite(picture, (n * (sheet.width + 2) * 3, y))
            y += (sheet.height + 2) * 3
    out.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview")
    options = parser.parse_args()
    cart = draw_cart(os.path.join(STRUCTURES, "minecart.dmi"))
    wagon = draw_wagon(os.path.join(STRUCTURES, "trade.dmi"))
    if options.preview:
        preview(((cart, ("minecart", "minecart_full", "minecart_tipping")),), options.preview)
        preview(((wagon, ("wagon",)),), options.preview.replace(".png", "_wagon.png"))


if __name__ == "__main__":
    main()
