"""Makes the pictures of the fortress's traps and siege engines, and of what an army brings against it.

- siege.dmi (ballista and its bolts), catapult.dmi, ram.dmi, portcullis.dmi and floodgate.dmi are
  Civ13's pictures, with their timber turned to the template colours of the first material (red), so
  that each is seen in the wood it is built of. What a picture lacks between two states is cut from
  them. The catapult and the ram also have movement states, in which their wheels turn.
- plank_bridge.dmi: planks (laid, running the way they face) and bundle (the boards tied up).
- traps.dmi: weapon_trap, weapon_trap_striking and weapon_trap_jammed; spikes, spikes_up,
  spikes_rising and spikes_sinking. They are drawn on the slab of the pressure plate.

Run from the repository root, with a Civ13 checkout at hand:
    python3 tools/sprites/create_defences.py --civ13 ../Civ13 [--preview preview.png]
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
SHADES = 9
ROLLING = 4  # pictures of a wheel on its way round
CORD = [(196, 176, 122, 255), (150, 130, 84, 255)]
IRON = [(36, 38, 42, 255), (62, 65, 71, 255), (92, 96, 103, 255), (128, 132, 139, 255), (168, 172, 178, 255)]


def pixels_of(image):
    return np.array(image.convert("RGBA"))


def add(sheet, name, frames, delays=(1,), dirs=1, movement=False):
    state = sheet.state(name, dirs=dirs)
    state.movement = movement
    state.frames = [Image.fromarray(f) if isinstance(f, np.ndarray) else f for f in frames]
    state.delays = list(delays)


def is_wood(p, least=42):
    """Where the timber is: brown, while cord and cloth are paler and iron is grey or blue. least is how brown, in percent."""
    r, g, b = (p[:, :, i].astype(int) for i in range(3))
    return (p[:, :, 3] == 255) & (r > g) & (g > b) & ((r - b) * 100 > r * least)


def timbered(sources, least=42):
    """The pictures with their timber in template colours, on one scale of light for all."""
    pictures = [pixels_of(s) for s in sources]
    light = np.concatenate([p[is_wood(p, least)][:, :3].astype(int).sum(axis=1) for p in pictures] or [np.zeros(1)])
    low, high = np.percentile(light, 4), np.percentile(light, 93)
    out = []
    for p in pictures:
        wood = is_wood(p, least)
        shade = 1 + (p[:, :, :3].astype(int).sum(axis=2) - low) * (SHADES - 1) / max(1, high - low)
        shade = np.clip(np.rint(shade), 1, SHADES).astype(np.uint8)
        q = p.copy()
        q[wood, 0] = shade[wood] * 20
        q[wood, 1:3] = 0
        out.append(q)
    return out


def take(source, names, least=42):
    """Timbered frames of each state named, all on one scale: name = list of frames."""
    states = [source.get_state(n) for n in names]
    frames = timbered([f for s in states for f in s.frames], least)
    out = {}
    for s in states:
        out[s.name], frames = frames[:len(s.frames)], frames[len(s.frames):]
    return out


# ---- Civ13's pictures -------------------------------------------------------------------------


def draw_ballista(civ13):
    source = dmi.Dmi.from_file(os.path.join(civ13, "icons", "obj", "siege_engines.dmi"))
    got = take(source, ["ballista", "ballista_loaded", "ballista_bolt", "bolt_flight"])
    sheet = dmi.Dmi(32, 32)
    add(sheet, "ballista", got["ballista"], dirs=4)
    add(sheet, "ballista_loaded", got["ballista_loaded"], dirs=4)
    # The arms fly forward and shake once: loosed, drawn half back again, at rest.
    add(sheet, "ballista_loosing", got["ballista"] + got["ballista_loaded"] + got["ballista"], (1, 0.5, 2), 4)
    tipped = got["ballista_bolt"][0]
    bare = tipped.copy()
    head = (bare[:, :, 3] == 255) & (bare[:, :, 2] > 0)
    grey = bare[:, :, :3].astype(int).sum(axis=2) // 3
    bare[head, 0] = np.clip(grey[head] // 22, 2, 9) * 20
    bare[head, 1:3] = 0
    add(sheet, "ballista_bolt", [bare])
    add(sheet, "ballista_bolt_tipped", [tipped])
    add(sheet, "ballista_bolt_flight", [got["bolt_flight"][1]])  # its head to the north
    return sheet


def seam(picture, cx, cy, reach, turn):
    """The picture with the wheel at cx, cy turned: the seam between its boards lies at turn degrees."""
    out = picture.copy()
    for y in range(-reach, reach + 1):
        for x in range(-reach, reach + 1):
            far = math.hypot(x, y)
            if far > reach + 0.2 or not out[cy + y, cx + x, 3]:
                continue
            if out[cy + y, cx + x, 2]:  # the iron of the hub stays
                continue
            across = abs(x * math.sin(math.radians(turn)) - y * math.cos(math.radians(turn)))
            out[cy + y, cx + x, 0] = 40 if across < 0.6 else 80
    return out


def rolling(standing, wheels):
    """The four directions of a thing on wheels, its wheels turned a quarter of the way in each picture.
    wheels holds the middles of the wheels in the picture facing east and how far they reach."""
    frames = []
    wide = standing[0].shape[1]
    for n in range(ROLLING):
        south, north, east, west = (p.copy() for p in standing)
        for cx, cy, reach in wheels:
            east = seam(east, cx, cy, reach, n * 45)
            west = seam(west, wide - 1 - cx, cy, reach, 180 - n * 45)
        frames += [south, north, east, west]
    return frames


def draw_ram(civ13):
    source = dmi.Dmi.from_file(os.path.join(civ13, "icons", "obj", "siege_engines.dmi"))
    got = take(source, ["ram", "ram_swing"], 55)  # the hides over it are brown too
    sheet = dmi.Dmi(32, 32)
    add(sheet, "ram", got["ram"], dirs=4)
    add(sheet, "ram", rolling(got["ram"], [(8, 24, 2), (19, 24, 2)]), [2] * ROLLING, 4, movement=True)
    add(sheet, "ram_swing", got["ram_swing"], (1.5, 1, 1.5, 1.5), 4)
    return sheet


def draw_plank_bridge():
    """Three long boards side by side on two battens, and the same boards tied up to be carried."""
    rng = np.random.default_rng(13)
    along = np.zeros((32, 32, 4), np.uint8)  # running north and south
    for board, left in enumerate((3, 12, 21)):
        shade = (6, 7, 6)[board]
        for x in range(left, left + 9):
            edge = x - left
            for y in range(32):
                level = shade + (1 if edge == 1 else 0) - (1 if edge == 7 else 0)
                along[y, x] = (level * 20, 0, 0, 255)
            along[:, left + 8] = (40, 0, 0, 255)
        for _ in range(5):  # the grain: short strokes a shade darker
            x, y, long = left + rng.integers(1, 7), rng.integers(0, 27), rng.integers(3, 6)
            along[y:y + long, x, 0] = (shade - 1) * 20
    along[:, 2] = (40, 0, 0, 255)
    for y in (4, 25):
        along[y:y + 3, 2:30] = (100, 0, 0, 255)
        along[y, 2:30, 0] = 120
        along[y + 3, 2:30, 0] = 60
        for x in (7, 16, 25):
            along[y + 1, x] = IRON[1]
    across = np.rot90(along).copy()
    bundle = np.zeros((32, 32, 4), np.uint8)
    for y in range(32):
        for x in range(32):
            # Lying from the lower left to the upper right.
            down, side = ((x - 15.5) - (y - 15.5)) * 0.7071, ((x - 15.5) + (y - 15.5)) * 0.7071
            if abs(down) > 17.2 or abs(side) > 5.2:
                continue
            level = 7 if side < -1.8 else 6 if side < 1.8 else 5
            if abs(down) > 16.3 or abs(side) > 4.4:
                level = 2
            elif abs(abs(side) - 1.8) < 0.45:
                level = 3
            bundle[y, x] = (level * 20, 0, 0, 255)
            if 8 < abs(down) < 10 and level != 2:
                bundle[y, x] = CORD[0] if abs(down) < 9 else CORD[1]
    sheet = dmi.Dmi(32, 32)
    add(sheet, "planks", [along, along, across, across], dirs=4)
    add(sheet, "bundle", [bundle])
    return sheet


def draw_catapult(civ13):
    source = dmi.Dmi.from_file(os.path.join(civ13, "icons", "obj", "catapult.dmi"))
    got = take(source, ["catapult0", "catapult1", "catapult_fire"])
    sheet = dmi.Dmi(64, 64)
    add(sheet, "catapult", got["catapult0"], dirs=4)
    add(sheet, "catapult_loaded", got["catapult1"], dirs=4)
    for name, frames in (("catapult", got["catapult0"]), ("catapult_loaded", got["catapult1"])):
        add(sheet, name, rolling(frames, [(17, 54, 3), (46, 54, 3)]), [2] * ROLLING, 4, movement=True)
    add(sheet, "catapult_loosing", got["catapult_fire"], source.get_state("catapult_fire").delays, 4)
    return sheet


def draw_portcullis(civ13):
    source = dmi.Dmi.from_file(os.path.join(civ13, "icons", "obj", "siege_engines.dmi"))
    places = ["", "_w", "_c", "_e", "_n", "_m", "_s"]
    got = take(source, ["portcullis_" + kind + p for p in places for kind in ("closed", "open", "moving")])
    sheet = dmi.Dmi(32, 32)
    for p in places:
        between = got["portcullis_moving" + p]
        add(sheet, "shut" + p, got["portcullis_closed" + p])
        add(sheet, "open" + p, got["portcullis_open" + p])
        add(sheet, "rising" + p, between, [3] * len(between))
        add(sheet, "falling" + p, between[::-1], [0.7] * len(between))
    return sheet


def draw_floodgate(civ13):
    source = dmi.Dmi.from_file(os.path.join(civ13, "icons", "obj", "flood_defences.dmi"))
    got = take(source, ["sluice_gate", "sluice_gate_open"])
    shut, opened = got["sluice_gate"][0], got["sluice_gate_open"][0]
    changed = np.nonzero((shut != opened).any(axis=(1, 2)))[0]
    low, high = changed[-1] + 1, changed[0]
    frames = []
    for share in (0.35, 0.7):  # the water shows from the bottom up
        frame = shut.copy()
        edge = round(low - (low - high) * share)
        frame[edge:] = opened[edge:]
        frames.append(frame)
    sheet = dmi.Dmi(32, 32)
    add(sheet, "floodgate", [shut])
    add(sheet, "floodgate_open", [opened])
    add(sheet, "floodgate_rising", frames, (3, 3))
    add(sheet, "floodgate_falling", frames[::-1], (2, 2))
    return sheet


# ---- traps in the floor -----------------------------------------------------------------------


def spike(canvas, x, foot, tall):
    """An iron spike standing at x, its foot on row foot, three wide at the foot and one at the tip."""
    for up in range(tall):
        y = foot - up
        half = 1 if up < tall * 0.6 else 0
        for dx in range(-half, half + 1):
            canvas[y, x + dx] = IRON[1] if dx < 0 else IRON[3] if dx == 0 else IRON[2]
        if up == tall - 1:
            canvas[y, x] = IRON[4]
    for dx in (-2, 2):
        canvas[foot, x + dx] = IRON[0]


def blade(canvas, x, foot, tall):
    """A broad blade standing out of its slit, edge up."""
    for up in range(tall):
        y = foot - up
        for dx in range(-2, 3):
            if up >= tall - 1 and abs(dx) == 2:
                continue
            canvas[y, x + dx] = IRON[4] if up == tall - 1 else IRON[3] if dx < 1 else IRON[2]
        canvas[y, x - 2 if up < tall - 1 else x - 1] = IRON[1]


SPIKES = [(9, 14), (16, 13), (23, 14), (12, 19), (20, 19), (9, 24), (16, 24), (23, 24)]
SLITS = [(11, 15), (21, 15), (16, 19), (10, 23), (22, 23)]


def draw_traps():
    plate = pixels_of(dmi.Dmi.from_file(os.path.join(STRUCTURES, "mechanisms.dmi")).get_state("pressure_plate").frames[0])
    holes, slits = plate.copy(), plate.copy()
    for x, y in SPIKES:
        holes[y, x - 1:x + 2] = IRON[0]
        holes[y + 1, x - 1:x + 2] = IRON[2]
    for x, y in SLITS:
        slits[y, x - 3:x + 4] = IRON[0]
        slits[y + 1, x - 3:x + 4] = IRON[2]

    def spikes(tall):
        frame = holes.copy()
        for x, y in SPIKES:
            spike(frame, x, y, tall)
        return frame

    def blades(tall, only=SLITS):
        frame = slits.copy()
        for x, y in only:
            blade(frame, x, y, tall)
        return frame

    sheet = dmi.Dmi(32, 32)
    add(sheet, "spikes", [holes])
    add(sheet, "spikes_up", [spikes(12)])
    add(sheet, "spikes_rising", [spikes(4), spikes(10), spikes(13)], (0.5, 0.5, 1))
    add(sheet, "spikes_sinking", [spikes(9), spikes(5), spikes(2)], (1, 1, 1))
    add(sheet, "weapon_trap", [slits])
    add(sheet, "weapon_trap_striking", [blades(5), blades(11), blades(12), blades(8), blades(3)], (0.5, 0.5, 2, 1, 1))
    add(sheet, "weapon_trap_jammed", [blades(7, SLITS[1:4])])
    return sheet


def preview(sheets, path):
    rows = [(sheet, state) for sheet in sheets for state in sheet.states]
    across = max(min(16, len(s.frames)) * (sheet.width + 2) for sheet, s in rows)
    page = Image.new("RGB", (across, sum(sheet.height + 2 for sheet, _ in rows)), (96, 92, 84))
    y = 0
    for sheet, state in rows:
        for i, frame in enumerate(state.frames[:16]):
            page.paste(frame, (i * (sheet.width + 2), y), frame)
        y += sheet.height + 2
    page.resize((page.width * 2, page.height * 2), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--civ13", required=True)
    parser.add_argument("--preview")
    args = parser.parse_args()
    done = []
    for name, sheet in (("siege.dmi", draw_ballista(args.civ13)), ("catapult.dmi", draw_catapult(args.civ13)),
                        ("portcullis.dmi", draw_portcullis(args.civ13)), ("floodgate.dmi", draw_floodgate(args.civ13)),
                        ("traps.dmi", draw_traps()), ("ram.dmi", draw_ram(args.civ13)),
                        ("plank_bridge.dmi", draw_plank_bridge())):
        sheet.to_file(os.path.join(STRUCTURES, name))
        done.append(sheet)
    if args.preview:
        preview(done, args.preview)


if __name__ == "__main__":
    main()
