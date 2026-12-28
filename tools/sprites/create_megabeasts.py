"""Draws dwarfs/icons/mob/megabeasts.dmi, with the bronze colossus and
the forgotten beasts, and dragon.dmi, hydra.dmi, roc.dmi and titan.dmi beside it, whose pictures are larger. Each has a loop as it stands, a walking loop, a blow ("<beast>_attack"), something
it does now and then when it has nothing to do ("<beast>_idle") and a dead picture. The ones
that keep a lair also have a loop asleep.

The ones in ALL_ROUND are also drawn from between their sides, which the 2.5D view shows while it
is turned halfway between two of them (dwarfs/code/modules/free_view/creature_slants.dm). Those
states are named "<beast>_slant", "<beast>_slant_walk", "<beast>_slant_attack" and
"<beast>_slant_idle". Their directions are the ways the beast faces, seen by somebody who looks
from 45 degrees further clockwise: south is it facing the southeast of the picture.

Run from the repository root:
    python3 tools/sprites/create_megabeasts.py [--preview folder]

Shapes follow Dwarf Fortress: a long green dragon without wings, a seven-headed reptile, a bird of prey the size of a
house, a giant bronze statue, a hunched titan with a warty back, and forgotten beasts built from its random body plans
(a spider, a shelled one-eyed blob and an eyeless brute with outside ribs).

They are flat drawings, like the dwarves: plain tones, one darker tone
along the low side, thin lines, and far limbs in one dark tone. flat_draw.py holds the
drawing tools and beasts/ has one file for each beast. To add one, write its file there
and give it a line in BEASTS.

The bronze colossus is moved by a skeleton with a gait worked out from how people walk (beasts/gait.py), the horned brute
by one with four legs, after elephants and apes (beasts/brute_gait.py), and the dragon by one after crocodiles
(beasts/dragon_gait.py, on what four legs share in four_legs.py). The hydra goes as the dragon does, with seven necks (beasts/hydra_gait.py). The roc beats its wings as birds do (beasts/roc_gait.py), and the titan goes on its long arms as an ape does (beasts/titan_gait.py). Nothing is written while those find a foot that slides, a
joint past its limits or one that jumps, or bright spots that blink (beasts/blinks.py). All six are solids modelled round their bones, and what is nearer hides
what is behind it (beasts/figure.py).
"""

import argparse
import concurrent.futures
import os
import sys

from PIL import Image, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

from beasts.blinks import MOST, blinks  # noqa: E402
from beasts.blob import blob, blob_dead  # noqa: E402
from beasts import brute_gait, gait, roc_gait  # noqa: E402
from beasts.brute import brute, brute_dead  # noqa: E402
from beasts.colossus import colossus, colossus_asleep, colossus_dead  # noqa: E402
from beasts.dragon import WIDE, dragon, dragon_asleep, dragon_dead  # noqa: E402
from beasts.dragon_gait import moves as dragon_moves  # noqa: E402
from beasts import hydra as hydra_art  # noqa: E402
from beasts.hydra import hydra, hydra_asleep, hydra_dead  # noqa: E402
from beasts import roc as roc_art  # noqa: E402
from beasts.hydra_gait import moves as hydra_moves  # noqa: E402
from beasts.roc import roc, roc_asleep, roc_dead  # noqa: E402
from beasts import titan as titan_art  # noqa: E402
from beasts.titan import titan, titan_asleep, titan_dead  # noqa: E402
from beasts.titan_gait import moves as titan_moves  # noqa: E402
from beasts.spider import spider, spider_dead  # noqa: E402
import dmi  # noqa: E402

SIZE = (144, 128)
FRAMES = 6
# What a beast plays once: how many frames it takes and how long each lasts.
ONCE = {"attack": (8, 1.1), "idle": (12, 2.5)}
# What only some play: a dragon breathes fire, and looks around.
MORE = {"dragon": ("breath", "look")}
# The beasts that keep their own time: how many frames each movement takes and how long each lasts.
GAITS = {"colossus": gait, "forgotten_brute": brute_gait, "dragon": dragon_moves, "roc": roc_gait, "hydra": hydra_moves,
         "titan": titan_moves}
PACES = {name: {doing: (pace["pictures"], pace["time"] / pace["pictures"]) for doing, pace in moves.GAITS.items()} for name, moves in GAITS.items()}
OUTPUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "mob")
# The beasts that need larger pictures than the others: each has a file of its own.
WIDER = {"dragon": (WIDE, SIZE[1]), "hydra": (hydra_art.WIDE, SIZE[1]), "roc": (roc_art.WIDE, roc_art.TALL),
         "titan": (titan_art.WIDE, titan_art.TALL)}

# Icon state: the living beast, the dead one, and how long a frame lasts as it stands and as it walks, unless it is in PACES.
BEASTS = {
    "dragon": (dragon, dragon_dead, None, None),
    "hydra": (hydra, hydra_dead, None, None),
    "roc": (roc, roc_dead, None, None),
    "colossus": (colossus, colossus_dead, None, None),
    "titan": (titan, titan_dead, None, None),
    "forgotten_spider": (spider, spider_dead, 2.5, 1),
    "forgotten_blob": (blob, blob_dead, 3, 2),
    "forgotten_brute": (brute, brute_dead, None, None),
}

# The beasts that are drawn from between their sides too.
ALL_ROUND = ("colossus", "forgotten_brute", "dragon", "roc", "hydra", "titan")

# The beasts that are one figure looked at from every side. The others' left is their right the other way round.
SOLID = (colossus, brute, dragon, roc, hydra, titan)

# The beasts that keep a lair, asleep: the drawing, how many frames it takes and how long each lasts.
SLEEPERS = {
    "dragon": (dragon_asleep, 8, 5),
    "hydra": (hydra_asleep, 8, 5),
    "roc": (roc_asleep, 8, 5),
    "titan": (titan_asleep, 8, 5),
    "colossus": (colossus_asleep, 1, 1),
}


def sides(beast, t, doing):
    """One moment of a beast from the south, north, east and west."""
    south, north, east = (beast(facing, t, doing).image() for facing in ("south", "north", "east"))
    return [south, north, east, beast("west", t, doing).image() if beast in SOLID else ImageOps.mirror(east)]


def slants(beast, t, doing):
    """The same moment from between them: it faces southeast, northwest, northeast and southwest."""
    if beast in SOLID:
        return [beast(facing, t, doing).image() for facing in ("southeast", "northwest", "northeast", "southwest")]
    southeast, northeast = (beast(facing, t, doing).image() for facing in ("southeast", "northeast"))
    return [southeast, ImageOps.mirror(northeast), northeast, ImageOps.mirror(southeast)]


def moments(pool, draw, beast, parts, doing):
    """The pictures of all moments of a movement, one after another. Several are drawn at once."""
    count = len(parts)
    return [image for images in pool.map(draw, [beast] * count, parts, [doing] * count) for image in images]


def build(names, pool, size=SIZE):
    sheet = dmi.Dmi(*size)
    for name in names:
        alive, dead, stand_delay, walk_delay = BEASTS[name]
        paces = PACES.get(name) or {"stand": (FRAMES, stand_delay), "walk": (FRAMES, walk_delay), **ONCE}
        for doing in ("stand", "walk"):
            count, delay = paces[doing]
            state = sheet.state(name, dirs=4, movement=doing == "walk")
            state.frames = moments(pool, sides, alive, [i / count for i in range(count)], doing)
            state.delays = [delay] * count
        once = (*ONCE, *MORE.get(name, ()))
        for doing in once:
            count, delay = paces[doing]
            state = sheet.state(f"{name}_{doing}", dirs=4, loop=dmi.LOOP_ONCE)
            state.frames = moments(pool, sides, alive, [i / (count - 1) for i in range(count)], doing)
            state.delays = [delay] * count
        if name in ALL_ROUND:
            for doing in ("stand", "walk"):
                count, delay = paces[doing]
                state = sheet.state(f"{name}_slant" + ("_walk" if doing == "walk" else ""), dirs=4)
                state.frames = moments(pool, slants, alive, [i / count for i in range(count)], doing)
                state.delays = [delay] * count
            for doing in once:
                count, delay = paces[doing]
                state = sheet.state(f"{name}_slant_{doing}", dirs=4, loop=dmi.LOOP_ONCE)
                state.frames = moments(pool, slants, alive, [i / (count - 1) for i in range(count)], doing)
                state.delays = [delay] * count
        sheet.state(name + "_dead").frames = [dead().image()]
        if name in SLEEPERS:
            asleep, count, delay = SLEEPERS[name]
            state = sheet.state(name + "_asleep")
            state.frames = [asleep(i / count).image() for i in range(count)]
            state.delays = [delay] * count
    return sheet


def cut_off(sheet):
    """The frames whose drawing runs into the edge of the picture."""
    inside = (1, 1, sheet.width - 1, sheet.height - 1)
    for state in sheet.states:
        for i, image in enumerate(state.frames):
            box = image.getbbox()
            if any(a < b for a, b in zip(box[:2], inside[:2])) or any(a > b for a, b in zip(box[2:], inside[2:])):
                yield state.name, "walking" if state.movement else "still", i, box


def blinking(sheet):
    """The loops in which bright spots blink."""
    for state in sheet.states:
        count = len(state.delays)
        if state.loop != dmi.LOOP_ONCE and count > 2:
            for side in range(state.dirs):
                spots = blinks(state.frames[side::state.dirs])
                if spots > MOST:
                    yield state.name, "walking" if state.movement else "still", side, spots


def strips(sheet, folder):
    """A picture for every movement a beast plays once, its frames beside each other from the east, south and north."""
    os.makedirs(folder, exist_ok=True)
    for state in sheet.states:
        if state.name.rpartition("_")[2] not in (*ONCE, "breath", "look"):
            continue
        count = len(state.delays)
        out = Image.new("RGBA", (sheet.width * count, sheet.height * 3), (98, 104, 92, 255))
        for i in range(count):
            for row, side in enumerate((2, 0, 1)):
                out.alpha_composite(state.frames[i * 4 + side], (i * sheet.width, row * sheet.height))
        out.save(os.path.join(folder, state.name + ".png"))


def preview(sheet, path, zoom=2):
    """A standing and a walking frame of each beast from every side, and it dead, asleep and from between its sides."""
    names = [s.name for s in sheet.states if s.name.endswith("_dead")]
    out = Image.new("RGBA", (sheet.width * 14, sheet.height * len(names)), (98, 104, 92, 255))
    for row, dead_name in enumerate(names):
        still, walk = (s for s in sheet.states if s.name == dead_name[:-5])
        pictures = still.frames[:4] + walk.frames[4:8] + sheet.get_state(dead_name).frames
        pictures += [state.frames[0] for state in sheet.states if state.name == dead_name[:-5] + "_asleep"]
        pictures += [image for state in sheet.states if state.name == dead_name[:-5] + "_slant" for image in state.frames[:4]]
        for col, image in enumerate(pictures):
            out.alpha_composite(image, (col * sheet.width, row * sheet.height))
    out.resize((out.width * zoom, out.height * zoom), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", nargs="*", choices=list(BEASTS), help="draw these alone, for a preview")
    parser.add_argument("--preview", help="also save pictures of every beast in this folder")
    parser.add_argument("--strips", help="also save the frames of their blows and idle movements in this folder")
    parser.add_argument("--no-write", action="store_true", help="leave the .dmi alone")
    args = parser.parse_args()
    with concurrent.futures.ProcessPoolExecutor() as pool:
        names = args.only or list(BEASTS)
        sheets = {"megabeasts": build([name for name in names if name not in WIDER], pool)}
        sheets.update({name: build([name], pool, WIDER[name]) for name in names if name in WIDER})
    for file, sheet in sheets.items():
        if args.preview and sheet.states:
            os.makedirs(args.preview, exist_ok=True)
            preview(sheet, os.path.join(args.preview, file + ".png"))
        if args.strips:
            strips(sheet, args.strips)
    cut = [entry for sheet in sheets.values() for entry in cut_off(sheet)]
    for entry in cut:
        print("cut off at the edge:", *entry)
    flashes = [entry for sheet in sheets.values() for entry in blinking(sheet)]
    for entry in flashes:
        print("bright spots blink:", *entry)
    wrong = [(name, fault) for name, moves in GAITS.items() for doing in moves.GAITS for fault in moves.faults(doing)]
    for name, fault in wrong:
        print(f"{name} moves wrongly:", fault)
    if cut or flashes or wrong:
        return 1
    if not args.no_write and not args.only:
        for file, sheet in sheets.items():
            sheet.to_file(os.path.join(OUTPUT, file + ".dmi"))
            print("wrote", os.path.normpath(os.path.join(OUTPUT, file + ".dmi")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
