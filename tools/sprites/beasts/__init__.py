"""The megabeasts and forgotten beasts, one or more to a file, drawn by create_megabeasts.py.

Each has a function (facing, t, doing), with facing "south", "north" or "east", t from 0 to 1
through its loop, and doing one of "stand", "walk", "attack" and "idle", and one for its dead
picture. West is east the other way round. Feet stand at y = GROUND, and the middle of the
picture is x = 72.

A beast in ALL_ROUND (create_megabeasts.py) is drawn from "southeast" and "northeast" as well. A point so far ahead of the middle of the
beast and so far to its right is 0.7 of ahead - right to the right of the picture's middle from
the southeast, and 0.7 of ahead + right from the northeast. What is nearer stands a little lower.
One in SOLID, the bronze colossus, is a figure that is looked at from all eight.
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


def between(marks, t):
    """What lies at t between marks of (t, value, value...), in straight lines from one to the next."""
    for (a, *before), (b, *after) in zip(marks, marks[1:]):
        if t <= b:
            part = (t - a) / (b - a)
            return [x + (y - x) * part for x, y in zip(before, after)]
    return list(marks[-1][1:])


def blow(t, late=0.0):
    """How far a blow is drawn back and how far it has struck home, both 0 to 1. late is how much later it begins."""
    return between(((0, 0, 0), (0.28, 1, 0), (0.42, 1, 0), (0.56, 0, 1), (0.68, 0, 1), (1, 0, 0)), min(1.0, max(0.0, t - late)))


def glance(t):
    """Where one that looks about has its head: 1 to one side, then -1 to the other."""
    return between(((0, 0), (0.15, 1), (0.4, 1), (0.6, -1), (0.8, -1), (1, 0)), t)[0]


def swell(t):
    """Something that grows and dies away again."""
    return math.sin(math.pi * t)
