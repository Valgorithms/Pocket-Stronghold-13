"""A small renderer that turns simple solid shapes into cel-shaded pixel sprites.

A creature is described once, in its own space (x across, y forward, z up, one unit
a pixel), and drawn from each side, so its four directions always agree with each
other. Every shape has a colour ramp (outline, then dark to light) and a part name;
where a near part covers a far one, a dark line is drawn between them.
"""

import numpy as np
from PIL import Image

SOUTH, NORTH, EAST, WEST = "south", "north", "east", "west"
DIRS = (SOUTH, NORTH, EAST, WEST)  # the order a DMI stores them in
PITCH = 0.30  # radians the camera looks down by
LIGHT = np.array([-0.30, 0.78, 0.55])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
STEPS = np.array([-0.05, 0.30, 0.62, 0.90])


def vec(*v):
    return np.array(v, dtype=float)


def ramp(*colours):
    """Six hex colours: the outline, then five tones from dark to light."""
    return np.array([[int(c[i:i + 2], 16) for i in (0, 2, 4)] for c in colours], dtype=np.uint8)


def rot(axis, angle):
    """A rotation matrix about 'x', 'y' or 'z'."""
    c, s = np.cos(angle), np.sin(angle)
    return {
        "x": np.array([[1, 0, 0], [0, c, -s], [0, s, c]]),
        "y": np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]),
        "z": np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]]),
    }[axis]


def curve(points, count=24):
    """A smooth line through points (Catmull-Rom)."""
    pts = [np.array(p, dtype=float) for p in points]
    pts = [2 * pts[0] - pts[1]] + pts + [2 * pts[-1] - pts[-2]]
    out = []
    spans = len(pts) - 3
    for i in range(count + 1):
        at = min(i / count * spans, spans - 1e-9)
        k, t = int(at), at - int(at)
        a, b, c, d = pts[k:k + 4]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out)


def beside(values, dy, dx, empty):
    """The array moved one pixel, with empty where nothing moved in."""
    out = np.full_like(values, empty)
    h, w = values.shape
    out[max(dy, 0):h + min(dy, 0), max(dx, 0):w + min(dx, 0)] = values[max(-dy, 0):h + min(-dy, 0), max(-dx, 0):w + min(-dx, 0)]
    return out


def view_matrix(facing):
    turn = {
        SOUTH: [[1, 0, 0], [0, 0, 1], [0, 1, 0]],
        NORTH: [[-1, 0, 0], [0, 0, 1], [0, -1, 0]],
        EAST: [[0, 1, 0], [0, 0, 1], [-1, 0, 0]],
        WEST: [[0, -1, 0], [0, 0, 1], [1, 0, 0]],
    }[facing]
    c, s = np.cos(PITCH), np.sin(PITCH)
    # rows: screen right, screen up, towards the viewer
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]]) @ np.array(turn, dtype=float)


class Model:
    """A list of shapes. Points go through self.place, so a part can be moved whole."""

    def __init__(self):
        self.shapes = []
        self.marks = []
        self.matrix = np.eye(3)
        self.shift = np.zeros(3)

    def place(self, p):
        return self.matrix @ np.asarray(p, dtype=float) + self.shift

    def set_place(self, matrix=None, shift=None):
        self.matrix = np.eye(3) if matrix is None else matrix
        self.shift = np.zeros(3) if shift is None else np.asarray(shift, dtype=float)

    def ball(self, centre, radii, colours, part, turn=None, pattern=None):
        """An ellipsoid. pattern(local, model) gives a tone change per pixel."""
        radii = np.broadcast_to(np.asarray(radii, dtype=float), 3)
        axes = self.matrix @ (np.eye(3) if turn is None else turn) @ np.diag(radii)
        self.shapes.append(("ball", self.place(centre), axes, colours, part, pattern, 0.0))

    def tube(self, points, sizes, colours, part, pattern=None):
        """A round tube along points; sizes are radii spread evenly along it."""
        pts = np.array([self.place(p) for p in points])
        lengths = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
        total = max(lengths[-1], 1e-6)
        at = np.linspace(0, total, max(2, int(total / 0.8) + 1))
        radii = np.interp(at / total, np.linspace(0, 1, len(sizes)), sizes)
        line = np.stack([np.interp(at, lengths, pts[:, k]) for k in range(3)], axis=1)
        for p, r, a in zip(line, radii, at):
            self.shapes.append(("ball", p, np.eye(3) * max(r, 0.62), colours, part, pattern, a / total))

    def plate(self, corners, colours, part, tone=0.0):
        """A flat many-sided plate, seen from both sides."""
        pts = [self.place(p) for p in corners]
        for i in range(1, len(pts) - 1):
            self.shapes.append(("tri", pts[0], pts[i], pts[i + 1], colours, part, tone))

    def block(self, centre, size, colours, part, turn=None, taper=1.0, tone=0.0):
        """A box; taper narrows its top."""
        turn = np.eye(3) if turn is None else turn
        half = np.asarray(size, dtype=float) / 2
        c = {}
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    k = taper if sz > 0 else 1.0
                    c[sx, sy, sz] = np.asarray(centre) + turn @ (vec(sx * k, sy * k, sz) * half)
        for f in (
            [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)], [(-1, 1, -1), (1, 1, -1), (1, 1, 1), (-1, 1, 1)],
            [(-1, -1, -1), (-1, 1, -1), (-1, 1, 1), (-1, -1, 1)], [(1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)],
            [(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)], [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1)],
        ):
            self.plate([c[k] for k in f], colours, part, tone)

    def mark(self, point, rows, colours, facing=None, slack=2.5):
        """Pixels stamped where point shows: rows of text, colours by letter. With
        facing (a direction in model space), only seen from that side."""
        towards = None if facing is None else self.matrix @ np.asarray(facing, dtype=float)
        self.marks.append((self.place(point), rows, colours, towards, slack))


def render(model, facing, size, foot, centre=0.0):
    """Draws a model as an RGBA image. foot is the ground's height from the bottom
    edge; centre moves the creature along its own length in the side views."""
    width, height = size
    view = view_matrix(facing)
    origin = np.array([width / 2, foot, 0.0])
    depth = np.full((height, width), -1e9)
    tone = np.zeros((height, width))
    part_of = np.zeros((height, width), dtype=int)
    colour_of = np.zeros((height, width), dtype=int)
    ramps, parts = [], {}
    ramp_index = {}
    slide = vec(0, -centre, 0)

    def ramp_number(colours):
        key = colours.tobytes()
        if key not in ramp_index:
            ramp_index[key] = len(ramps)
            ramps.append(colours)
        return ramp_index[key]

    def window(lo, hi):
        x0, y0 = np.floor(lo[:2]).astype(int)
        x1, y1 = np.ceil(hi[:2]).astype(int) + 1
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, width), min(y1, height)
        if x0 >= x1 or y0 >= y1:
            return None
        gy, gx = np.mgrid[y0:y1, x0:x1]
        return (slice(y0, y1), slice(x0, x1)), gx + 0.5, gy + 0.5

    for shape in model.shapes:
        if shape[0] == "ball":
            _, at, axes, colours, part, pattern, along = shape
            c = view @ (at + slide) + origin
            m = view @ axes
            reach = np.sqrt((m ** 2).sum(axis=1))
            got = window(c - reach, c + reach)
            if not got:
                continue
            area, gx, gy = got
            inv = np.linalg.inv(m)
            q = inv.T @ inv
            ex, ey = gx - c[0], gy - c[1]
            b = q[0, 2] * ex + q[1, 2] * ey
            k = q[0, 0] * ex * ex + 2 * q[0, 1] * ex * ey + q[1, 1] * ey * ey - 1
            disc = b * b - q[2, 2] * k
            hit = disc >= 0
            ez = (-b + np.sqrt(np.maximum(disc, 0))) / q[2, 2]
            d = c[2] + ez
            hit &= d > depth[area]
            if not hit.any():
                continue
            e = np.stack([ex, ey, ez], axis=-1)
            n = e @ q
            n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
            shade = n @ LIGHT
            if pattern:
                shade = shade + pattern(e @ inv.T, (e + c - origin) @ view, along)
        else:
            _, a, b_, c_, colours, part, extra = shape
            a, b_, c_ = (view @ (p + slide) + origin for p in (a, b_, c_))
            got = window(np.minimum(np.minimum(a, b_), c_), np.maximum(np.maximum(a, b_), c_))
            normal = np.cross(b_ - a, c_ - a)
            size_of = np.linalg.norm(normal)
            if not got or abs(normal[2]) < 1e-6 * max(size_of, 1):
                continue
            area, gx, gy = got
            normal = normal / size_of * np.sign(normal[2])
            det = (b_[0] - a[0]) * (c_[1] - a[1]) - (c_[0] - a[0]) * (b_[1] - a[1])
            u = ((gx - a[0]) * (c_[1] - a[1]) - (c_[0] - a[0]) * (gy - a[1])) / det
            v = ((b_[0] - a[0]) * (gy - a[1]) - (gx - a[0]) * (b_[1] - a[1])) / det
            d = a[2] + u * (b_[2] - a[2]) + v * (c_[2] - a[2])
            hit = (u >= -0.01) & (v >= -0.01) & (u + v <= 1.01) & (d > depth[area])
            if not hit.any():
                continue
            shade = np.full(gx.shape, normal @ LIGHT + extra)
        depth[area][hit] = d[hit]
        tone[area][hit] = shade[hit]
        part_of[area][hit] = parts.setdefault(part, len(parts) + 1)
        colour_of[area][hit] = ramp_number(colours)

    solid = part_of > 0
    level = 1 + (tone[..., None] > STEPS).sum(axis=-1)
    # Lines where a nearer part covers a further one.
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        near = beside(depth, dy, dx, -1e9)
        other = beside(part_of, dy, dx, 0)
        level[solid & (other > 0) & (other != part_of) & (near > depth + 1.2)] = 0
    # The outline round the whole creature, one pixel outside it.
    lookup = np.array(ramps)
    out = np.zeros((height, width, 4), dtype=np.uint8)
    out[solid, :3] = lookup[colour_of, level][solid]
    out[solid, 3] = 255
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        rim = beside(solid, dy, dx, False) & ~solid & (out[..., 3] == 0)
        out[rim, :3] = lookup[beside(colour_of, dy, dx, 0), 0][rim]
        out[rim, 3] = 255

    for at, rows, colours, towards, slack in model.marks:
        if towards is not None and (view @ towards)[2] < 0.15:
            continue
        p = view @ (at + slide) + origin
        left = int(round(p[0] - len(rows[0]) / 2))
        top = int(round(p[1] + len(rows) / 2)) - 1
        cx, cy = int(np.clip(p[0], 0, width - 1)), int(np.clip(p[1], 0, height - 1))
        if depth[cy, cx] > p[2] + slack:
            continue
        for r, row in enumerate(rows):
            for k, letter in enumerate(row):
                x, y = left + k, top - r
                if letter != " " and 0 <= x < width and 0 <= y < height and solid[y, x]:
                    c = colours[letter]
                    out[y, x, :3] = [int(c[i:i + 2], 16) for i in (0, 2, 4)]
    return Image.fromarray(out[::-1].copy(), "RGBA")
