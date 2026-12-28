"""Figures that are put together from round parts in space and looked at from each side, so that every picture shows the same body.
The parts are filled flat, like everything flat_draw.py draws.
"""

import math

import numpy as np

from flat_draw import Sketch, curve

from .bones import plus, turn, turned

# How far each side is turned from the one in which it faces right.
VIEWS = {"east": 0, "northeast": 45, "north": 90, "northwest": 135, "west": 180, "southwest": -135, "south": -90, "southeast": -45}
MIDDLE, FEET = 72, 106
# How much lower on the picture what is a pixel nearer stands: on the ground as much as in the 2.5D view, so that a planted
# foot goes with the ground, and less from the hips up, which would look seen from above.
GROUND_DEPTH, BODY_DEPTH = 0.625, 0.26


def hull(points):
    """The outline around points."""
    points = sorted(set((round(x, 3), round(y, 3)) for x, y in points))
    sides = []
    for row in (points, points[::-1]):
        side = []
        for p in row:
            while len(side) > 1 and (side[-1][0] - side[-2][0]) * (p[1] - side[-2][1]) <= (side[-1][1] - side[-2][1]) * (p[0] - side[-2][0]):
                side.pop()
            side.append(p)
        sides += side[:-1]
    return sides


class Figure:
    """A sketch of things that have a place and a depth. laid turns and moves the whole of it, for one that has fallen, and ink
    is the colour of its lines. ground and body are how much lower what is nearer stands, and feet where the ground is. back is
    how far it stands back, for one with a long head, so that it has room when it is seen from a side.
    A beast with its feet far apart would stand on a slope: rest is where the foot that is being drawn rests. That much of its
    way to the middle is seen only as still tells, while what the foot moves from there is seen in full."""

    def __init__(self, facing, ink, laid=(), ground=GROUND_DEPTH, body=BODY_DEPTH, feet=FEET, still=None, back=0):
        self.sketch, self.ink = Sketch(), ink
        self.ground, self.body, self.feet, self.still, self.back, self.rest = ground, body, feet, still, back, None
        self.sideways, self.laid = VIEWS[facing], laid
        self.cos, self.sin = math.cos(math.radians(self.sideways)), math.sin(math.radians(self.sideways))

    def lay(self, point):
        for about, by in self.laid:
            point = plus(point, by) if about == "move" else turn(point, about, by)
        return point

    def near(self, point):
        a, r, _ = self.lay(point)
        return r * self.cos - a * self.sin

    def seen(self, point):
        a, r, u = self.lay(point)
        near = r * self.cos - a * self.sin
        high = min(1.0, max(0.0, u / 45))
        lower = near * (self.ground + (self.body - self.ground) * high)
        if self.rest:
            lower -= self.near(self.rest) * (self.ground - self.still) * (1 - high)
        return MIDDLE + (a - self.back) * self.cos + r * self.sin, self.feet - u + lower

    def cover(self, points):
        return self.sketch.polygon(hull([self.seen(p) for p in points]))


class Part:
    """A round part: rings of (up, ahead, behind, aside), from one end to the other, in a frame of its own."""

    def __init__(self, figure, place, rings, square=0.8):
        self.figure, self.place, self.rings, self.square = figure, place, rings, square
        loops = [[self.at(d, i) for d in range(0, 360, 12)] for i in range(len(rings))]
        self.mask = np.zeros((128, 144), bool)
        for a, b in zip(loops, loops[1:]):
            self.mask |= figure.cover(a + b)

    def at(self, degrees, ring, out=0.0):
        """The spot so many degrees to the right of its front, at that ring or between two."""
        low = min(int(ring), len(self.rings) - 2)
        up, ahead, behind, aside = (x + (y - x) * (ring - low) for x, y in zip(self.rings[low], self.rings[low + 1]))
        c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
        c, s = (math.copysign(abs(v) ** self.square, v) for v in (c, s))
        return self.place(((ahead if c > 0 else behind) * c + (out if c > 0 else -out) * abs(c), aside * s + out * s, up))

    def ring(self, up):
        """The ring at that height."""
        for i, (a, b) in enumerate(zip(self.rings, self.rings[1:])):
            if min(a[0], b[0]) <= up <= max(a[0], b[0]):
                return i + (up - a[0]) / ((b[0] - a[0]) or 1)
        return 0 if abs(up - self.rings[0][0]) < abs(up - self.rings[-1][0]) else len(self.rings) - 1

    def faces(self, degrees, up):
        """Whether that spot is on the side that is seen, from 1 for the middle of it to -1."""
        ring = self.ring(up)
        middle = self.place((0, 0, up))
        spot = self.at(degrees, ring)
        whole = math.dist(self.figure.lay(spot), self.figure.lay(middle)) or 1
        return (self.figure.near(spot) - self.figure.near(middle)) / whole

    def paint(self, tone, shade=None, under=(1, 2), join=None):
        self.figure.sketch.part(self.mask, tone, self.figure.ink, shade, under, join)
        return self

    def spots(self, places):
        return [self.figure.seen(self.at(d, self.ring(up))) for d, up in places]

    def line(self, places, colour, round_=True):
        """A line over its skin through places of (degrees, up), as far as it is seen."""
        places = curve(places) if round_ and len(places) > 2 else [(a[0] + (b[0] - a[0]) * i / 8, a[1] + (b[1] - a[1]) * i / 8)
                                                                  for a, b in zip(places, places[1:]) for i in range(9)]
        inside = self.figure.sketch.inside(self.mask)
        for a, b in zip(places, places[1:]):
            if self.faces(*a) > 0.12 and self.faces(*b) > 0.12:
                self.figure.sketch.stroke(self.spots([a, b]), colour, inside)

    def patch(self, places, colour, sharp=False):
        """A patch of another colour on its skin, round places of (degrees, up)."""
        fine = curve(places, closed=True) if not sharp else [(a[0] + (b[0] - a[0]) * i / 6, a[1] + (b[1] - a[1]) * i / 6)
                                                          for a, b in zip(places, places[1:] + places[:1]) for i in range(6)]
        shown = [p for p in fine if self.faces(*p) > 0]
        if len(shown) > len(fine) / 5:
            self.figure.sketch.fill(self.figure.sketch.polygon(self.spots(shown)) & self.figure.sketch.inside(self.mask), colour)

    def dots(self, places, colour):
        inside = self.figure.sketch.inside(self.mask)
        for place in places:
            if self.faces(*place) > 0.2:
                self.figure.sketch.dot(*self.spots([place])[0], colour, inside)


def frame(start, turns):
    """Puts what is described from a joint where that joint is and turns it with it."""
    return lambda point: plus(start, turned(point, turns))


def between(start, end):
    """The same for a part that goes from one joint to the next: up is 0 at the first and -1 at the second."""
    down = np.subtract(end, start)
    long = np.linalg.norm(down)
    down = down / long
    ahead = np.array((1.0, 0, 0)) - down[0] * down
    ahead /= np.linalg.norm(ahead)
    right = np.cross(-down, ahead)
    return lambda point: tuple(np.array(start) + ahead * point[0] + right * point[1] - down * point[2] * long)
