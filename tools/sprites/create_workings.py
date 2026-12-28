"""Draws the workings between two standing pictures, played once with flick() when a thing is
used: gates, levers, traps, crates and the drawbridge. The standing pictures are kept and the
moving ones are cut from them, so the script can be run again after redrawing one.

- gates.dmi: <gate>_opening and <gate>_closing, the leaves swinging on their posts, and
  <gate>_l_opening for the lower half of a gate in a fence that runs north and south.
- mechanisms.dmi: lever_throwing, lever_returning, pull_cord_pulling, pressure_plate_press,
  rock_drop_falling and rock_drop_hauling.
- crate.dmi: wooden_opening and wooden_closing.
- drawbridge.dmi: the lowered bridge, its end on the bank and its underside, each for the four ways it
  falls; the game tips the pieces itself (drawbridge.dm). drawbridge_raised.dmi: the bridge on end.
  drawbridge_faces.dmi: the pieces for the tilted view. Their timber is in the template colours of the first material (red),
  their iron in iron's own.

Run from the repository root:
    python3 tools/sprites/create_workings.py [--preview preview.png]
"""

import argparse
import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

STRUCTURES = os.path.join(HERE, "..", "..", "dwarfs", "icons", "structures")
WOOD = [(20 * n, 0, 0, 255) for n in range(1, 10)]
SOUTH, NORTH, EAST, WEST = range(4)  # as the pictures of a state with four directions lie


def pixels_of(image):
    return np.array(image.convert("RGBA"))


def add(sheet, name, frames, delays, dirs=1):
    """Adds state name to the sheet, in place of an older one. frames holds every direction in turn."""
    sheet.states = [s for s in sheet.states if s.name != name]
    state = sheet.state(name, dirs=dirs)
    state.frames = [Image.fromarray(f) if isinstance(f, np.ndarray) else f for f in frames]
    state.delays = list(delays)


# ---- gates ----------------------------------------------------------------------------------


def swing(leaf, hinge, away, across, slope, onto):
    """Draws leaf (pixels, clear round it) turned on the column hinge: its far side comes to
    across of its width, and is moved slope of its width down. away is 1 when it lies to the
    right of the hinge and -1 to the left."""
    ys, xs = np.nonzero(leaf[:, :, 3])
    if not len(xs):
        return
    wide = max(abs(x - hinge) for x in xs) + 1
    for step in range(max(1, round(wide * across))):
        source = hinge + away * min(wide - 1, int((step + 0.5) / across))
        down = round(slope * (step + 0.5) / across)
        for y in np.nonzero(leaf[:, source, 3])[0]:
            if 0 <= y + down < onto.shape[0]:
                onto[y + down, hinge + away * step] = leaf[y, source]


def part(pixels, keep):
    """The pixels where keep(x, y) is true, y from the top."""
    out = np.zeros_like(pixels)
    for y, x in zip(*np.nonzero(pixels[:, :, 3])):
        if keep(x, y):
            out[y, x] = pixels[y, x]
    return out


def gate_frames(shut, opened, kind, way):
    """The pictures between a shut gate and an open one, from nearly shut to nearly open."""
    is_iron = lambda pixels: lambda x, y: pixels[y, x, 1] > pixels[y, x, 0]  # noqa: E731
    frames = []
    for turn in (25, 50, 72):
        turn = math.radians(turn)
        if way in (SOUTH, NORTH):
            columns = np.nonzero(shut[:, :, 3].any(axis=0))[0]
            left, right = columns[0], columns[-1]
            post = 6 if kind == "wooden_gate" else 8
            if kind == "wooden_gate":
                frame = part(shut, lambda x, y: x < left + post or x > right - post)
                middle = (left + right + 1) // 2
                leaves = ((part(shut, lambda x, y: left + post <= x < middle), left + post, 1),
                          (part(shut, lambda x, y: middle <= x <= right - post), right - post, -1))
            else:
                frame = part(shut, lambda x, y: not is_iron(shut)(x, y) or x < left + post)
                iron = part(shut, lambda x, y: is_iron(shut)(x, y) and x >= left + post)
                leaves = ((iron, left + post, 1),)
            # An open leaf stands back from the fence, so its far side is higher up the picture.
            for leaf, hinge, away in leaves:
                swing(leaf, hinge, away, max(0.15, math.cos(turn)), -0.5 * math.sin(turn), frame)
        else:
            columns = np.nonzero(shut[:, :, 3].any(axis=0))[0]
            hinge = columns[0] - 1
            if kind == "wooden_gate":
                frame = part(opened, lambda x, y: x > hinge)
                leaf = part(opened, lambda x, y: x <= hinge)
                rows = np.nonzero(leaf[:, :, 3].any(axis=1))[0]
                gap = next(y for y in range(rows[0], rows[-1]) if not leaf[y, :, 3].any())
                leaves = ((part(leaf, lambda x, y: y < gap), 1), (part(leaf, lambda x, y: y > gap), -1))
            else:
                hinge = columns[0] + 4
                frame = part(opened, lambda x, y: not is_iron(opened)(x, y))
                leaves = ((part(opened, lambda x, y: is_iron(opened)(x, y) and x <= hinge), 1),)
            # From here the leaves are seen edge on while shut, and come round to face the eye.
            for leaf, down in leaves:
                swing(leaf, hinge, -1, max(0.15, math.sin(turn)), down * 0.75 * math.cos(turn), frame)
        frames.append(frame)
    return frames


def draw_gates(sheet):
    delays = [1.2, 1.2, 1.2]
    for kind in ("wooden_gate", "stone_gate"):
        between = []
        for way in range(4):
            shut = pixels_of(sheet.get_state(kind).frames[way])
            opened = pixels_of(sheet.get_state(kind + "_open").frames[way])
            between.append(gate_frames(shut, opened, kind, way))
        order = [between[way][n] for n in range(3) for way in range(4)]
        add(sheet, kind + "_opening", order, delays, 4)
        add(sheet, kind + "_closing", [between[way][n] for n in (2, 1, 0) for way in range(4)], delays, 4)
        # The lower half is drawn over whoever stands in the gateway; it takes the same turn.
        lower = [pixels_of(f) for f in sheet.get_state(kind + "_l_open").frames[:4]]
        halves = []
        for n in range(3):
            for way in range(4):
                rows = np.nonzero(lower[way][:, :, 3].any(axis=1))[0]
                top = rows[0] if len(rows) else 99
                halves.append(part(between[way][n], lambda x, y: y >= top and (
                    kind == "wooden_gate" or between[way][n][y, x, 0] > between[way][n][y, x, 1])))
        add(sheet, kind + "_l_opening", halves, delays, 4)


# ---- levers and traps -----------------------------------------------------------------------


def is_wood(pixel):
    r, g, b = (int(c) for c in pixel[:3])
    return pixel[3] == 255 and r - b > 28


def draw_lever(sheet):
    left, right = (pixels_of(sheet.get_state(n).frames[0]) for n in ("lever", "lever_pulled"))
    socket = max(y for y in range(32) if left[y, :, 3].any() and not any(
        left[y, x, 3] and not is_wood(left[y, x]) for x in range(32) if left[y, x, 3] and left[y, x, :3].sum() > 200))
    frames = []
    for turn in (0.3, 0.62):
        frame = right.copy()
        frame[:socket + 1] = 0
        for y in range(socket + 1):
            a, b = np.nonzero(left[y, :, 3])[0], np.nonzero(right[y, :, 3])[0]
            if not len(a) or not len(b):
                continue
            aside = round((b.mean() - a.mean()) * turn)
            for x in a:
                frame[y, min(31, x + aside)] = left[y, x]
        frames.append(frame)
    add(sheet, "lever_throwing", frames, [1, 1])
    add(sheet, "lever_returning", frames[::-1], [1, 1])


def draw_cord(sheet):
    slack, pulled = (pixels_of(sheet.get_state(n).frames[0]) for n in ("pull_cord", "pull_cord_pulled"))
    # The handle is the lowest thing to the right of the post, and the cord grows above it.
    right = 14
    low = max(y for y in range(26) if slack[y, 17:, 3].any())
    handle = low - 4
    frames = []
    for down in (2, 5):
        frame = slack.copy()
        frame[handle:28, right:] = 0
        for i in range(down):
            frame[handle + i, right:] = slack[handle - 1, right:]
        frame[handle + down:low + 1 + down, right:] = slack[handle:low + 1, right:]
        frames.append(frame)
    add(sheet, "pull_cord_pulling", frames + [pulled, pulled] + frames[::-1], [1, 1, 3, 2, 1.5, 1.5])


def draw_plate(sheet):
    up, down = (pixels_of(sheet.get_state(n).frames[0]) for n in ("pressure_plate", "pressure_plate_pressed"))
    add(sheet, "pressure_plate_press", [down, up], [7, 1])


def draw_stones(sheet):
    hung, fallen = (pixels_of(sheet.get_state(n).frames[0]) for n in ("rock_drop", "rock_drop_empty"))

    def is_stone(p, y, x):
        return p[y, x, 3] == 255 and not is_wood(p[y, x]) and int(p[y, x, :3].sum()) > 150

    rows = [y for y in range(16, 32) if sum(is_stone(fallen, y, x) for x in range(32)) > 5]
    top = rows[0] - 1
    heap = np.zeros_like(fallen)
    bare = fallen.copy()
    for y in range(top, 32):
        for x in range(4, 28):
            if fallen[y, x, 3] and not (fallen[y, x] == hung[y, x]).all():
                heap[y, x] = fallen[y, x]
                bare[y, x] = hung[y, x]
    frames = []
    # Each stone falls by itself: the heap is cut in columns that set out one after another.
    for number in range(5):
        frame = bare.copy()
        for x in range(32):
            late = (x // 5 * 3) % 4 * 0.35
            fell = max(0.0, number + 0.6 - late) / 2.6
            up = round(13 * max(0.0, 1 - fell * fell))
            if up == 0 and number in (3, 4) and (x // 5) % 2 == 0:
                up = 2 if number == 3 else 1
            for y in range(top, 32):
                if heap[y, x, 3] and y - up >= 0:
                    # Bunched together while high, as they hung in the net.
                    at = round(16 + (x - 16) * (1 - 0.45 * up / 13))
                    frame[y - up, at] = heap[y, x]
        frames.append(frame)
    add(sheet, "rock_drop_falling", frames, [1, 1, 1, 1, 1])
    # Hauled up again, hand over hand, while somebody works at it (STONE_FALL_RESET_TIME).
    hauled = []
    for up in (1, 2, 4, 5, 7, 8, 10, 11, 12):
        frame = bare.copy()
        for x in range(32):
            for y in range(top, 32):
                if heap[y, x, 3]:
                    at = round(16 + (x - 16) * (1 - 0.45 * up / 13))
                    frame[y - up, at] = heap[y, x]
        hauled.append(frame)
    add(sheet, "rock_drop_hauling", hauled, [3.5] * len(hauled))


# ---- crates ---------------------------------------------------------------------------------


def draw_crate(sheet):
    shut, opened = (pixels_of(sheet.get_state(n).frames[0]) for n in ("wooden", "wooden_open"))
    rows = np.nonzero(opened[:, :, 3].any(axis=1))[0]
    lid_top = rows[0]
    shut_top = np.nonzero(shut[:, :, 3].any(axis=1))[0][0]
    # The lid is what stands above the dark inside of the box.
    inside = next(y for y in range(lid_top + 3, rows[-1]) if opened[y, 8:24, 0].max() <= 40)
    frames = []
    for share in (0.35, 0.75):
        frame = opened.copy()
        frame[:inside] = 0
        high = max(1, round((inside - lid_top) * share))
        for i in range(high):
            frame[inside - 1 - i] = opened[inside - 1 - int(i / share)]
        frames.append(frame)
    assert shut_top > lid_top
    add(sheet, "wooden_opening", frames, [1, 1])
    add(sheet, "wooden_closing", frames[::-1], [1, 1])


# ---- the drawbridge -------------------------------------------------------------------------

W, H = 32, 80
LENGTH = 32
LANDING = 22  # how far its end reaches onto the bank
STANDS = 44  # how tall it stands in the flat view: BRIDGE_STANDS in drawbridge.dm
IRON = [(36, 38, 42, 255), (62, 65, 71, 255), (92, 96, 103, 255), (128, 132, 139, 255)]


def deck():
    """The top of one segment from above, boards lying across, with an iron strap down each
    side: rows from its near edge. Segments join side by side and end to end."""
    rows = np.zeros((LENGTH, W, 4), np.uint8)
    for y in range(LENGTH):
        board, in_board = divmod(y, 8)
        for x in range(W):
            shade = (1, 5, 5, 4, 5, 5, 6, 7)[in_board]
            if in_board and (x * 5 + board * 11 + in_board * 7) % 13 == 0:
                shade -= 1
            # A butt joint, at another place in every other board.
            if x == (9, 22, 14, 27)[board] and in_board:
                shade = 2
            rows[y, x] = WOOD[shade]
    for left in (3, 26):
        for y in range(LENGTH):
            rows[y, left], rows[y, left + 1], rows[y, left + 2] = IRON[2], IRON[1], IRON[0]
            if y % 8 == 4:
                rows[y, left], rows[y, left + 1] = IRON[3], IRON[2]
    return rows


def underside():
    """The other side, seen while the bridge stands: boards, and two beams across them."""
    rows = deck()
    for y in range(LENGTH):
        for x in range(W):
            if rows[y, x, 1] == 0:
                rows[y, x, 0] = max(20, int(rows[y, x, 0]) - 20)
    for low in (5, 21):
        for i, shade in enumerate((1, 3, 4, 5, 6)):
            for x in range(W):
                rows[low + i, x] = WOOD[shade - (1 if (x * 3 + i) % 11 == 0 else 0)]
        for left in (3, 26):
            rows[low + 1:low + 4, left:left + 3] = IRON[1]
            rows[low + 3, left] = IRON[3]
    return rows


def landing(rows):
    """The end of the bridge that lies on the far bank: the last boards, and an iron shoe across them."""
    out = np.zeros_like(rows)
    out[:LANDING] = rows[:LANDING]
    for i, shade in enumerate((1, 3, 2, 0)):
        out[LANDING - 4 + i, :] = IRON[shade]
    for x in (4, 15, 27):  # the bolts
        out[LANDING - 3, x] = IRON[0]
    return out


def turned(rows):
    """rows, from the hinge outwards, as four pictures lying on the ground: falling south, north, east and west."""
    north = rows[::-1]
    return [np.rot90(north, 2), north, np.rot90(north, -1), np.rot90(north, 1)]


def on_canvas(picture):
    """picture at the bottom of a canvas that is tall enough for the standing bridge."""
    canvas = np.zeros((H, W, 4), np.uint8)
    canvas[H - picture.shape[0]:] = picture
    return canvas


def upright(rows):
    """The deck standing on end, STANDS pixels tall, with its end boards along the top."""
    picture = np.zeros((STANDS, W, 4), np.uint8)
    for up in range(STANDS):
        picture[STANDS - 1 - up] = rows[min(LENGTH - 1, int(up / STANDS * LENGTH))]
    picture[0, :], picture[1, :] = WOOD[8], WOOD[7]
    for x in (1, 28):  # what is left of the chains, slack from the corners
        for i in range(12):
            picture[2 + i, x + (i % 4 > 1)] = IRON[3 if i % 4 < 2 else 1]
    return picture


def edge_on(mirror):
    """The standing deck from its side: its thickness, over the whole tile's depth."""
    picture = np.zeros((LENGTH + STANDS, W, 4), np.uint8)
    for y in range(LENGTH + STANDS):
        for i, shade in enumerate((2, 5, 6, 5, 3)):
            top = y < LENGTH
            picture[y, i] = WOOD[shade + 2 if top else shade - (y % 8 == 0)]
    return picture[:, ::-1] if mirror else picture


def draw_bridge(path):
    """Four pictures each, for the way the bridge falls. The hinge is on the other side of its first tile."""
    sheet = dmi.Dmi(W, LENGTH)
    top, under = deck(), underside()
    for name, rows in (("lowered", top), ("landing", landing(top)), ("lowered_under", under), ("landing_under", landing(under))):
        add(sheet, name, turned(rows), [1], 4)
    add(sheet, "folded", [np.zeros((LENGTH, W, 4), np.uint8)], [1])
    sheet.to_file(path)
    return sheet


def draw_bridge_raised(path):
    """The standing bridge in the flat view. From the south one sees the underside of one that falls south, and the
    deck of one that falls north. Both stand at the bottom of their tile: what is north of it lies in the dark, and
    a picture that reached up there would be cut off."""
    sheet = dmi.Dmi(W, H)
    top, under = deck(), underside()
    add(sheet, "raised", [on_canvas(p) for p in (upright(under), upright(top), edge_on(False), edge_on(True))], [1], 4)
    sheet.to_file(path)
    return sheet


def draw_bridge_faces(path):
    """The same for the tilted view, which stands and tips the pieces itself: their bottom is the end by the hinge."""
    sheet = dmi.Dmi(W, LENGTH)
    top, under = deck(), underside()
    for name, rows in (("lowered", top), ("landing", landing(top)), ("lowered_under", under), ("landing_under", landing(under))):
        add(sheet, name, [rows[::-1].copy()], [1])
    edge = np.zeros((LENGTH, W, 4), np.uint8)
    for y in range(LENGTH):
        edge[y, :] = WOOD[(7, 6, 6, 5, 6, 6, 7, 4)[y % 8]]
    add(sheet, "edge", [edge], [1])
    sheet.to_file(path)
    return sheet


def preview(sheets, path):
    rows = []
    for sheet, names in sheets:
        for name in names:
            rows.append((sheet, sheet.get_state(name)))
    across = max(len(state.frames) for _, state in rows)
    page = Image.new("RGB", (across * 66, sum(sheet.height + 2 for sheet, _ in rows)), (70, 92, 60))
    y = 0
    for sheet, state in rows:
        for i, frame in enumerate(state.frames):
            page.paste(frame, (i * 66, y), frame)
        y += sheet.height + 2
    page.resize((page.width * 2, page.height * 2), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    args = parser.parse_args()
    done = []
    for file, draw in (("gates.dmi", (draw_gates,)), ("mechanisms.dmi", (draw_lever, draw_cord, draw_plate, draw_stones)),
                       ("crate.dmi", (draw_crate,))):
        path = os.path.join(STRUCTURES, file)
        sheet = dmi.Dmi.from_file(path)
        for work in draw:
            work(sheet)
        sheet.to_file(path)
        done.append((sheet, [s.name for s in sheet.states if s.name.endswith(("ing", "_press"))]))
    done.append((draw_bridge(os.path.join(STRUCTURES, "drawbridge.dmi")), ["lowered", "landing", "lowered_under"]))
    done.append((draw_bridge_raised(os.path.join(STRUCTURES, "drawbridge_raised.dmi")), ["raised"]))
    draw_bridge_faces(os.path.join(STRUCTURES, "drawbridge_faces.dmi"))
    if args.preview:
        preview(done, args.preview)


if __name__ == "__main__":
    main()
