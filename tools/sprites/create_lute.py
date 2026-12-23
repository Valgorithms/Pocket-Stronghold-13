"""Draws the travelling bard's lute: a round pear-shaped belly with a carved rose, a short
neck, and a head bent sharply back from it. It is the state "lute" in three files, whose other
states are kept as they are:

- dwarfs/icons/items/misc_items.dmi: lying on the ground.
- dwarfs/icons/mob/inhand/righthand.dmi and lefthand.dmi: in a dwarf's hand, in the four
  directions. The part a dwarf's body would hide is left out, as the game draws held things
  over the body.

Run from the repository root:
    python3 tools/sprites/create_lute.py [--preview preview.png]
"""

import argparse
import math
import os
import sys

from PIL import Image, ImageChops, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import dmi  # noqa: E402

SIZE = 32
ICONS = os.path.join(HERE, "..", "..", "dwarfs", "icons")
ITEMS = os.path.join(ICONS, "items", "misc_items.dmi")
RIGHT_HAND = os.path.join(ICONS, "mob", "inhand", "righthand.dmi")
LEFT_HAND = os.path.join(ICONS, "mob", "inhand", "lefthand.dmi")
BODY_PARTS = os.path.join(ICONS, "mob", "mutant_bodyparts.dmi")
TUNICS = os.path.join(ICONS, "mob", "clothing", "under.dmi")

OUTLINE = (62, 33, 16, 255)
RIM = (128, 72, 32, 255)
BELLY = (196, 128, 62, 255)
BELLY_LIGHT = (222, 160, 88, 255)
ROSE = (84, 46, 22, 255)
NECK = (98, 55, 27, 255)
FRET = (150, 98, 56, 255)
STRING = (240, 222, 178, 255)

SOUTH, NORTH, EAST, WEST = range(4)


class Lute:
    """A lute seen from the front. Distances run along the neck from the middle of its belly."""

    def __init__(self, belly, neck, neck_half, head):
        self.belly = belly  # how wide the belly is, from its middle to its side
        self.shoulder = belly * 1.55  # where the belly has narrowed into the neck
        self.end = self.shoulder + neck  # where the head bends back
        self.neck_half = neck_half
        self.head = head  # how long the head is

    def width(self, along):
        """Half the lute's width there, or None past its ends."""
        if -self.belly <= along <= 0:
            return math.sqrt(self.belly ** 2 - along ** 2)
        if 0 < along <= self.shoulder:
            part = along / self.shoulder
            return self.neck_half + (self.belly - self.neck_half) * (1 - part ** 1.7)
        if self.shoulder < along <= self.end:
            return self.neck_half
        return None

    def colour(self, along, across, fine):
        """The colour at that point, or None where there is no lute."""
        wood = NECK if fine else FRET
        head_half = self.neck_half + (0.25 if fine else 0)
        if self.end - head_half * 2 < along <= self.end + 0.3 and 0 <= across <= self.head + self.neck_half:
            if across > self.neck_half:
                # The pegs stand out of the head by turns.
                return STRING if fine and int(across) % 3 == 0 and along > self.end - 1.2 else wood
        half = self.width(along)
        if half is None or abs(across) > half:
            return None
        if along > self.shoulder - self.belly * 0.25:
            if fine and abs(across) < 0.5:
                return STRING
            return FRET if fine and int(along) % 3 == 0 else wood
        if fine and -self.belly * 0.62 < along < -self.belly * 0.62 + 1.4 and abs(across) < self.belly * 0.45:
            return ROSE  # the bridge
        if along > -self.belly * 0.6 and abs(across) < (0.55 if fine else 0.4):
            return STRING
        if math.hypot(along - self.belly * 0.25, across) < self.belly * (0.32 if fine else 0.36):
            return ROSE
        if half - abs(across) < 1.1 and fine:
            return RIM
        return BELLY_LIGHT if across < -self.belly * 0.1 else BELLY


def picture(lute, x, y, degrees, fine, flip=1):
    """The lute with the middle of its belly at x, y and its neck up at that angle from level."""
    turn = math.radians(degrees)
    image = Image.new("RGBA", (SIZE, SIZE))
    for py in range(SIZE):
        for px in range(SIZE):
            dx, dy = px + 0.5 - x, y - py - 0.5
            along = dx * math.cos(turn) + dy * math.sin(turn)
            across = (dx * math.sin(turn) - dy * math.cos(turn)) * flip
            colour = lute.colour(along, across, fine)
            if colour:
                image.putpixel((px, py), colour)
    outlined = image.copy()
    for py in range(SIZE):
        for px in range(SIZE):
            if image.getpixel((px, py))[3]:
                continue
            beside = [(px + 1, py), (px - 1, py), (px, py + 1), (px, py - 1)]
            if any(0 <= bx < SIZE and 0 <= by < SIZE and image.getpixel((bx, by))[3] for bx, by in beside):
                outlined.putpixel((px, py), OUTLINE)
    return outlined


def dwarf(direction):
    """A dwarf in a tunic, to see what the body hides."""
    parts = {state.name: state for state in dmi.Dmi.from_file(BODY_PARTS).states}
    tunic = next(state for state in dmi.Dmi.from_file(TUNICS).states if state.name == "tunic_green")
    image = Image.new("RGBA", (SIZE, SIZE))
    for part in ("chest_m", "head_m", "l_leg", "r_leg", "l_arm", "r_arm"):
        image.alpha_composite(parts[f"dwarf_{part}"].frames[direction].convert("RGBA"))
    image.alpha_composite(tunic.frames[direction].convert("RGBA"))
    return image


def behind(image, body):
    """What still shows of image with body in front of it, past the body's own outline."""
    image = image.copy()
    for y in range(SIZE):
        solid = [x for x in range(SIZE) if body.getpixel((x, y))[3]]
        for x in range(min(solid, default=0), max(solid, default=-1) + 1):
            image.putpixel((x, y), (0, 0, 0, 0))
    return image


def in_right_hand():
    """South, north, east and west, played across the belly."""
    small = Lute(belly=3.9, neck=4, neck_half=0.6, head=1.6)
    front = picture(small, 11.5, 21, 36, False)
    side = picture(small, 15.5, 21, 38, False)
    return [
        front,
        # Seen from behind, the belly swells out past the elbow.
        behind(ImageChops.offset(ImageOps.mirror(front), 4, 0), dwarf(NORTH)),
        side,
        behind(ImageOps.mirror(side), dwarf(WEST)),
    ]


def in_left_hand(right):
    """The right hand's pictures the other way round, with east and west changed over."""
    return [ImageOps.mirror(right[direction]) for direction in (SOUTH, NORTH, WEST, EAST)]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview")
    args = parser.parse_args()
    ground = picture(Lute(belly=7.2, neck=6, neck_half=1.5, head=5), 11.5, 19.5, 45, True)
    right = in_right_hand()
    left = in_left_hand(right)
    for path, frames in ((ITEMS, [ground]), (RIGHT_HAND, right), (LEFT_HAND, left)):
        sprites = dmi.Dmi.from_file(path)
        sprites.states = [state for state in sprites.states if state.name != "lute"]
        state = sprites.state("lute", dirs=len(frames))
        for frame in frames:
            state.frame(frame)
        sprites.to_file(path)
    if args.preview:
        sheet = Image.new("RGBA", (SIZE * 5, SIZE * 2), (92, 94, 98, 255))
        sheet.alpha_composite(ground, (0, 0))
        for row, frames in enumerate((right, left)):
            for direction, frame in enumerate(frames):
                sheet.alpha_composite(dwarf(direction), ((direction + 1) * SIZE, row * SIZE))
                sheet.alpha_composite(frame, ((direction + 1) * SIZE, row * SIZE))
        sheet.resize((sheet.width * 8, sheet.height * 8), Image.Resampling.NEAREST).save(args.preview)


if __name__ == "__main__":
    main()
