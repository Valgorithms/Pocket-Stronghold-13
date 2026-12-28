"""Draws big creatures the way the game's dragon is drawn: flat shapes in a few plain tones,
with one shade tone under each, far limbs in a darker flat tone, and lines in the creature's
own dark colour. Nothing is lit or rounded.

A Sketch is one picture. Shapes are closed curves through the points given, in pixels from the
top left; tubes (necks, tails, legs) follow a curve and change in width along it.
"""

import math

import numpy as np
from PIL import Image, ImageDraw

FINE = 4  # Shapes are cut out this many times finer, then taken pixel by pixel.


def curve(points, closed=False, steps=10):
    """A smooth line through points."""
    points = [tuple(map(float, p)) for p in points]
    count = len(points)
    line = []
    for i in range(count if closed else count - 1):
        if closed:
            a, b, c, d = (points[(i + k) % count] for k in (-1, 0, 1, 2))
        else:
            a, b, c, d = points[max(0, i - 1)], points[i], points[i + 1], points[min(count - 1, i + 2)]
        for step in range(steps):
            t = step / steps
            line.append(tuple(
                0.5 * (2 * b[k] + (c[k] - a[k]) * t + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * t * t
                       + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * t ** 3)
                for k in (0, 1)))
    if not closed:
        line.append(points[-1])
    return line


def width_at(widths, part):
    """The width of a tube at that part of its way along, from 0 to 1."""
    spot = part * (len(widths) - 1)
    low = min(int(spot), len(widths) - 2)
    return widths[low] + (widths[low + 1] - widths[low]) * (spot - low)


def place(points, x, y, degrees=0, flip=False, scale=1.0):
    """points turned about their origin (clockwise on screen), then moved to x, y."""
    turn = math.radians(degrees)
    out = []
    for px, py in points:
        px, py = px * scale, py * scale
        qx, qy = px * math.cos(turn) - py * math.sin(turn), px * math.sin(turn) + py * math.cos(turn)
        out.append((x + (-qx if flip else qx), y + qy))
    return out


def swing(points, hip, foot, forward, up):
    """A leg's points with its foot moved forward and up: the higher a point, the less it moves."""
    out = []
    for x, y in points:
        low = min(1.0, max(0.0, (y - hip) / (foot - hip)))
        out.append((x + forward * low, y - up * low))
    return out


def moved(points, *shifts):
    """A neck's or tail's points with the last ones shifted: shifts are (x, y) from the end back."""
    out = list(points)
    for i, (dx, dy) in enumerate(shifts, 1):
        out[-i] = (out[-i][0] + dx, out[-i][1] + dy)
    return out


class Sketch:
    def __init__(self, width=144, height=128):
        self.width, self.height = width, height
        self.pixels = np.zeros((height, width, 4), np.uint8)

    def over(self, other):
        """Lays another sketch over this one."""
        there = other.pixels[:, :, 3] > 0
        self.pixels[there] = other.pixels[there]

    def slide(self, other, dx):
        """The same, dx to the right."""
        there = other.pixels[:, :, 3].nonzero()
        for y, x in zip(*there):
            if 0 <= x + dx < self.width:
                self.pixels[y, x + dx] = other.pixels[y, x]

    def both_sides(self, draw):
        """Calls draw(sketch, side) for side 0 and 1, and lays the second on the other way round,
        so a pair of limbs is described once, on the left."""
        for side in (0, 1):
            half = Sketch(self.width, self.height)
            draw(half, side)
            if side:
                half.pixels = half.pixels[:, ::-1].copy()
            self.over(half)

    def even(self, draw):
        """Calls draw(sketch) and lays its left half on, then the same the other way round, so that
        what stands in the middle is the same on both sides to the pixel."""
        whole = Sketch(self.width, self.height)
        draw(whole)
        middle = self.width // 2
        whole.pixels[:, middle:] = whole.pixels[:, middle - 1::-1]
        self.over(whole)

    # Masks: which pixels a shape covers.

    def polygon(self, points):
        # Only the part of the picture it lies in is cut out fine.
        left, top = (max(0, math.floor(min(p[k] for p in points)) - 1) for k in (0, 1))
        right, low = (min(size, math.ceil(max(p[k] for p in points)) + 2) for k, size in ((0, self.width), (1, self.height)))
        mask = np.zeros((self.height, self.width), bool)
        if right <= left or low <= top:
            return mask
        image = Image.new("L", ((right - left) * FINE, (low - top) * FINE))
        ImageDraw.Draw(image).polygon([((x - left) * FINE, (y - top) * FINE) for x, y in points], fill=255)
        mask[top:low, left:right] = np.array(image.resize((right - left, low - top), Image.Resampling.BOX)) >= 128
        return mask

    def shape(self, points, sharp=False):
        return self.polygon(points if sharp else curve(points, closed=True))

    def tube(self, points, widths):
        """A limb along points; widths are its thickness at evenly spaced places along it."""
        line = curve(points, steps=16)
        image = Image.new("L", (self.width * FINE, self.height * FINE))
        pen = ImageDraw.Draw(image)
        for i, (x, y) in enumerate(line):
            r = width_at(widths, i / (len(line) - 1)) / 2
            pen.ellipse([(x - r) * FINE, (y - r) * FINE, (x + r) * FINE, (y + r) * FINE], fill=255)
        small = image.resize((self.width, self.height), Image.Resampling.BOX)
        return np.array(small) >= 128

    # Paint.

    def inside(self, mask):
        """mask without its outer line."""
        return mask & shifted(mask, 1, 0) & shifted(mask, -1, 0) & shifted(mask, 0, 1) & shifted(mask, 0, -1)

    def fill(self, mask, colour):
        self.pixels[mask] = colour + (255,)

    def part(self, mask, tone, line, shade=None, under=(1, 2), join=None):
        """A shape in one flat tone. shade colours the strip along its lower side, under pixels
        deep; join is a mask this shape grows out of, inside which it has no line."""
        self.fill(mask, tone)
        if shade:
            self.fill(mask & ~shifted(mask, -under[0], -under[1]), shade)
        edge = mask & ~self.inside(mask)
        if join is not None:
            edge &= ~join
        self.fill(edge, line)

    def stroke(self, points, colour, only=None):
        """A line one pixel wide, inside the mask only when one is given."""
        for a, b in zip(points, points[1:]):
            steps = max(1, int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) + 0.5))
            for i in range(steps + 1):
                self.dot(a[0] + (b[0] - a[0]) * i / steps, a[1] + (b[1] - a[1]) * i / steps, colour, only)

    def dot(self, x, y, colour, only=None):
        x, y = int(math.floor(x)), int(math.floor(y))
        if 0 <= x < self.width and 0 <= y < self.height and (only is None or only[y, x]):
            self.pixels[y, x] = colour + (255,)

    def image(self):
        return Image.fromarray(self.pixels)


def shifted(mask, dx, dy):
    """mask moved by dx, dy."""
    out = np.zeros_like(mask)
    h, w = mask.shape
    out[max(0, dy):h + min(0, dy), max(0, dx):w + min(0, dx)] = \
        mask[max(0, -dy):h + min(0, -dy), max(0, -dx):w + min(0, -dx)]
    return out
