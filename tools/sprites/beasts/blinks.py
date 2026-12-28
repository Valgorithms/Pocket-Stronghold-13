"""Finds bright spots that blink: ones that are gone in one picture of a loop and back in the next, or there in one alone.

A tooth or the tip of a horn a pixel or two wide does that when what hides it moves by a pixel. It reads as a flash, and
flashes hurt some who look at them, so create_megabeasts.py writes nothing with more than MOST such pixels.
"""

import numpy as np

BRIGHT = 185  # How light a pixel is that can flash, of 255.
FAR = 4  # What moves further than this between two pictures is not the same spot any more.
FEET = 36  # So far above the ground feet swing past each other faster than that, and are left out.
MOST = 3


def grown(mask, by):
    """mask with everything within by pixels of it."""
    out = mask
    for axis in (1, 2):
        out = np.logical_or.reduce([np.roll(out, i, axis) for i in range(-by, by + 1)])
    return out


def blinks(pictures):
    """How many bright pixels blink in the worst picture of a loop seen from one side."""
    pixels = np.stack([np.asarray(picture.convert("RGBA")) for picture in pictures]).astype(int)
    low = np.nonzero(pixels[..., 3].any((0, 2)))[0][-1]
    pixels = pixels[:, :max(1, low - FEET)]
    bright = (pixels[..., 3] > 0) & (pixels[..., :3] @ np.array((0.3, 0.59, 0.11)) > BRIGHT)
    near = grown(bright, FAR)
    alone = bright & ~np.roll(near, 1, 0) & ~np.roll(near, -1, 0)
    # The same the other way round: bright before and after, and nothing bright near it now.
    gone = np.roll(bright, 1, 0) & np.roll(grown(bright, 1), -1, 0) & ~near
    return int((alone | gone).sum((1, 2)).max())
