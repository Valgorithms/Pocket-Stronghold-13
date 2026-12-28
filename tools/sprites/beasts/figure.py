"""Figures modelled in three dimensions round the bones of a skeleton and looked at from each side, so that every picture shows
the same body. Every part is a solid with a depth at each pixel, and what is nearer hides what is behind it: nothing is
painted in an order of its own. The parts are still filled flat, like everything flat_draw.py draws.
"""

import math

import numpy as np

from flat_draw import Sketch, curve, shifted, width_at

from .bones import plus, turn, turned

# How far each side is turned from the one in which it faces right.
VIEWS = {"east": 0, "northeast": 45, "north": 90, "northwest": 135, "west": 180, "southwest": -135, "south": -90, "southeast": -45}
WIDE, TALL, FEET = 144, 128, 111
# How much lower on the picture what is a pixel nearer stands: the figure is seen from that much above.
DEPTH = 0.3
# Two soft parts grow together where one stands out from the other by less than this.
JOIN = 4.0
SPECK = 9  # Pixels.
NOWHERE = -1e9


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


class Layer:
    """One solid as it is seen: its own sketch, and how near it is at each pixel of its mask. soft ones have no line where they
    grow out of each other, and the others have one wherever they meet anything. A whole one is not seen in specks: where only a
    few pixels of it would come through what hides it, they stay hidden."""

    whole = False

    def __init__(self, mask, near, tone, soft):
        self.sketch = Sketch(*mask.shape[::-1])
        self.mask, self.near, self.tone, self.soft = mask, np.where(mask, near, NOWHERE), tone, soft


class Figure:
    """The solids of a figure that is seen from one side. laid turns and moves the whole of it, for one that has fallen, and ink
    is the colour of its lines. depth is how much lower what is nearer stands, and feet where the ground is. back is how far it
    stands back, for one with a long head, so that it has room when it is seen from a side. wide is
    how wide the picture is, and tall how high. zoom makes all of it so
    many times as big."""

    def __init__(self, facing, ink, laid=(), depth=DEPTH, feet=FEET, back=0, wide=WIDE, tall=TALL, zoom=1.0):
        self.zoom = zoom
        self.layers, self.ink, self.wide, self.tall = [], ink, wide, tall
        self.depth, self.feet, self.back = depth, feet, back
        self.sideways, self.laid = VIEWS[facing], laid
        self.cos, self.sin = math.cos(math.radians(self.sideways)), math.sin(math.radians(self.sideways))

    def lay(self, point):
        for about, by in self.laid:
            point = plus(point, by) if about == "move" else turn(point, about, by)
        return point

    def near(self, point):
        a, r, _ = self.lay(point)
        return r * self.cos - a * self.sin

    def spot(self, point):
        """Where a place is on the picture, and how near it is."""
        a, r, u = (x * self.zoom for x in self.lay(point))
        near = r * self.cos - a * self.sin
        return self.wide / 2 + (a - self.back) * self.cos + r * self.sin, self.feet - u + near * self.depth, near

    def seen(self, point):
        return self.spot(point)[:2]

    def layer(self, mask, near, tone, soft=False):
        self.layers.append(Layer(mask, near, tone, soft))
        return self.layers[-1]

    def by_depth(self):
        """How near each solid is at each pixel, and their numbers there from the farthest to the nearest."""
        near = np.stack([layer.near for layer in self.layers])
        near += np.arange(len(self.layers))[:, None, None] * 1e-4
        first = near.argmax(axis=0)
        for i, layer in enumerate(self.layers):
            if layer.whole:
                for piece in pieces(layer.mask & (first == i)):
                    if len(piece) < SPECK:
                        near[i][tuple(np.transpose(piece))] = NOWHERE
        return near, np.argsort(near, axis=0)

    def finish(self):
        """The picture: at each pixel the nearest solid."""
        out = Sketch(self.wide, self.tall)
        if not self.layers:
            return out
        near, order = self.by_depth()
        first = order[-1]
        gap = np.take_along_axis(near, order[-1:], 0)[0]
        there = gap > NOWHERE / 2
        for i, layer in enumerate(self.layers):
            mine = there & (first == i)
            out.pixels[mine] = layer.sketch.pixels[mine]
        owner = np.where(there, first, -1)
        ink = np.array(self.ink + (255,), np.uint8)
        dark = (out.pixels == ink).all(axis=2)
        around = [shifted(owner + 1, dx, dy) - 1 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
        amid = np.logical_and.reduce([other >= 0 for other in around])
        soft = np.array([layer.soft for layer in self.layers] + [False])
        if len(self.layers) > 1:
            gap = gap - np.take_along_axis(near, order[-2:-1], 0)[0]
            joined = there & amid & dark & soft[owner] & soft[order[-2]] & (gap < JOIN)
            rim = np.zeros_like(joined)
            for i, layer in enumerate(self.layers):
                if layer.soft:
                    rim |= (owner == i) & ~layer.sketch.inside(layer.mask)
            for i, layer in enumerate(self.layers):
                out.pixels[joined & rim & (owner == i)] = layer.tone + (255,)
        lines = np.zeros_like(dark)
        for other, (dx, dy) in zip(around, ((1, 0), (-1, 0), (0, 1), (0, -1))):
            lines |= there & (other >= 0) & (owner > other) & ~(soft[owner] & soft[other]) & ~dark & ~shifted(dark, dx, dy)
        out.pixels[lines] = ink
        return out


def pieces(mask):
    """The parts of a mask that do not touch each other, as lists of pixels."""
    left, out = set(map(tuple, np.argwhere(mask).tolist())), []
    while left:
        piece = [left.pop()]
        for y, x in piece:
            for spot in [(y + dy, x + dx) for dy in (-1, 0, 1) for dx in (-1, 0, 1)]:
                if spot in left:
                    left.remove(spot)
                    piece.append(spot)
        out.append(piece)
    return out


def filled(near, mask):
    """near with a value at every pixel of mask, from the ones beside it."""
    for _ in range(12):
        empty = mask & (near < NOWHERE / 2)
        if not empty.any():
            break
        beside = np.maximum.reduce([np.roll(near, by, axis) for by, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1))])
        near = np.where(empty, beside, near)
    return near


def finer(rows, times):
    """rows with that many steps between each two of them."""
    steps = np.linspace(0, len(rows) - 1, (len(rows) - 1) * times + 1)
    low = np.minimum(steps.astype(int), len(rows) - 2)
    part = (steps - low).reshape((-1,) + (1,) * (rows.ndim - 1))
    return rows[low] * (1 - part) + rows[low + 1] * part


class Solid:
    """A skin over loops of places, from one end to the other, or over open rows of them."""

    def __init__(self, figure, loops, closed=True):
        self.figure, self.layer = figure, None
        if closed:
            loops = [[tuple(np.mean(loops[0], axis=0))] * len(loops[0])] + loops + [[tuple(np.mean(loops[-1], axis=0))] * len(loops[0])]
            loops = [loop + loop[:1] for loop in loops]
        spots = np.array([[figure.spot(p) for p in loop] for loop in loops])
        self.mask = np.zeros((figure.tall, figure.wide), bool)
        for a, b in zip(spots, spots[1:]):
            if closed:
                self.mask |= Sketch(figure.wide, figure.tall).polygon(hull(np.concatenate((a, b))[:, :2]))
            else:
                for i in range(len(a) - 1):
                    self.mask |= Sketch(figure.wide, figure.tall).polygon(hull(np.concatenate((a[i:i + 2], b[i:i + 2]))[:, :2]))
        for _ in range(2):
            wide = np.abs(np.diff(spots[:, :, :2], axis=0)).max()
            spots = finer(spots, max(1, math.ceil(wide / 0.7))).transpose(1, 0, 2)
        x, y, near = spots.reshape(-1, 3).T
        x, y = np.floor(x).astype(int), np.floor(y).astype(int)
        good = (x >= 0) & (x < figure.wide) & (y >= 0) & (y < figure.tall)
        self.near = np.full((figure.tall, figure.wide), NOWHERE)
        np.maximum.at(self.near, (y[good], x[good]), near[good])
        self.near = filled(self.near, self.mask)

    @property
    def sketch(self):
        return self.layer.sketch

    def paint(self, tone, shade=None, under=(1, 2), soft=False, ink=None):
        self.layer = self.figure.layer(self.mask, self.near, tone, soft)
        self.sketch.part(self.mask, tone, ink or self.figure.ink, shade, under)
        return self

    def stroke(self, points, colour):
        """A line through places on it."""
        self.sketch.stroke([self.figure.seen(p) for p in points], colour, self.sketch.inside(self.mask))


class Horn(Solid):
    """A round thing along a line of places, with its thickness at evenly spaced spots of it. over is how much nearer than it is
    each place counts, for what lies on a skin that folds and swells: only what stands out further than that hides it."""

    def __init__(self, figure, places, widths, over=None):
        self.figure, self.layer = figure, None
        steps = 16
        flat, high = curve([p[:2] for p in places], steps=steps), curve([(p[2], 0) for p in places], steps=steps)
        self.places = [(a, r, u) for (a, r), (u, _) in zip(flat, high)]
        self.near = np.full((figure.tall, figure.wide), NOWHERE)
        for i, place in enumerate(self.places):
            x, y, near = figure.spot(place)
            near += width_at(over, i / (len(self.places) - 1)) if over else 0
            size = max(0.6, figure.zoom * width_at(widths, i / (len(self.places) - 1)) / 2)
            left, top = (max(0, int(v - size) - 1) for v in (x, y))
            here = self.near[top:max(top, int(y + size) + 2), left:max(left, int(x + size) + 2)]
            down, along = np.ogrid[top:top + here.shape[0], left:left + here.shape[1]]
            inside = size ** 2 - (along + 0.5 - x) ** 2 - (down + 0.5 - y) ** 2
            np.copyto(here, np.maximum(here, near + np.sqrt(np.maximum(inside, 0))), where=inside >= 0)
        self.mask = self.near > NOWHERE / 2


class Part(Solid):
    """A round part: rings of (up, ahead, behind, aside), from one end to the other, in a frame of its own."""

    def __init__(self, figure, place, rings, square=0.8):
        self.place, self.rings, self.square = place, rings, square
        self.figure = figure
        super().__init__(figure, [[self.at(d, i) for d in range(0, 360, 12)] for i in range(len(rings))])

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

    def spots(self, places):
        return [self.figure.seen(self.at(d, self.ring(up))) for d, up in places]

    def line(self, places, colour, round_=True):
        """A line over its skin through places of (degrees, up), as far as it is seen."""
        places = curve(places) if round_ and len(places) > 2 else [(a[0] + (b[0] - a[0]) * i / 8, a[1] + (b[1] - a[1]) * i / 8)
                                                                  for a, b in zip(places, places[1:]) for i in range(9)]
        inside = self.sketch.inside(self.mask)
        for a, b in zip(places, places[1:]):
            if self.faces(*a) > 0.12 and self.faces(*b) > 0.12:
                self.sketch.stroke(self.spots([a, b]), colour, inside)

    def patch(self, places, colour, sharp=False):
        """A patch of another colour on its skin, round places of (degrees, up)."""
        fine = curve(places, closed=True) if not sharp else [(a[0] + (b[0] - a[0]) * i / 6, a[1] + (b[1] - a[1]) * i / 6)
                                                          for a, b in zip(places, places[1:] + places[:1]) for i in range(6)]
        shown = [p for p in fine if self.faces(*p) > 0]
        if len(shown) > len(fine) / 5:
            self.sketch.fill(self.sketch.polygon(self.spots(shown)) & self.sketch.inside(self.mask), colour)

    def dots(self, places, colour):
        inside = self.sketch.inside(self.mask)
        for place in places:
            if self.faces(*place) > 0.2:
                self.sketch.dot(*self.spots([place])[0], colour, inside)


def lengthways(place):
    """A part's frame laid down, so that its rings stand across what it lies along: 0 degrees is its top and 90 its right."""
    return lambda point: place((point[2], point[1], point[0]))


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
