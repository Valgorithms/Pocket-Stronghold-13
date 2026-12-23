"""The megabeasts and forgotten beasts, one or more to a file, drawn by create_megabeasts.py.

Each has a function (facing, t, walking), with facing "south", "north" or "east" and t from 0
to 1 through its loop, and one for its dead picture. West is east the other way round. Feet
stand at y = GROUND, and the middle of the picture is x = 72.
"""

import math

GROUND = 111

BONE, BONE_SHADE = (226, 222, 200), (170, 164, 140)
EYE, EYE_LOW, PUPIL = (252, 226, 80), (240, 160, 50), (40, 34, 40)


def wave(t, shift=0.0):
    return math.sin(math.tau * (t + shift))


def step(t, shift=0.0, stride=5.0, lift=4.0):
    """How far forward and up a foot is through one walking loop."""
    a = math.tau * (t + shift)
    return stride * math.cos(a), lift * max(0.0, math.sin(a))
