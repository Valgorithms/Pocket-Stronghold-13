"""Draws icons/runtime/default_title.dmi: the title screen behind the lobby.

Run from the repository root:
    python3 tools/sprites/create_title.py [--preview preview.png]

A dwarven gate cut into a mountain at sunset, with the first dwarves on the road to it.
The picture is 608x480, the default 19x15 view. The lobby's boards cover the left and
right sides, so everything that matters is in the middle.
"""

import argparse
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

import beast_render  # noqa: E402
from beast_render import EAST, NORTH, SOUTH, WEST, Model, curve, ramp, render, vec  # noqa: E402
from create_trade import wagon  # noqa: E402
import dmi  # noqa: E402

W, H = 608, 480
OUTPUT = os.path.join(HERE, "..", "..", "icons", "runtime", "default_title.dmi")
HORIZON = 322
FOCAL = 600.0
CAMERA = 62.0
SUN = vec(-0.74, 0.50, -0.45) / np.linalg.norm(vec(-0.74, 0.50, -0.45))
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 - 0.47

rng = np.random.default_rng(13)
GRID = rng.random((256, 256))


def rgb(*colours):
    return np.array([[int(c[i:i + 2], 16) for i in (0, 2, 4)] for c in colours], dtype=float)


def noise(x, y):
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - xi, y - yi
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    g = lambda i, k: GRID[(yi + k) % 256, (xi + i) % 256]
    return (g(0, 0) * (1 - fx) + g(1, 0) * fx) * (1 - fy) + (g(0, 1) * (1 - fx) + g(1, 1) * fx) * fy


def fbm(x, y, octaves=5, ridged=False):
    total, size, gain = 0.0, 0.0, 1.0
    for i in range(octaves):
        n = noise(x * 2 ** i + i * 17.3, y * 2 ** i + i * 9.1)
        if ridged:
            n = (1 - np.abs(2 * n - 1)) ** 1.6
        total, size, gain = total + n * gain, size + gain, gain * 0.5
    return total / size


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ground(x, d):
    """The land's height x across and d away."""
    rough = fbm(x / 210 + 3.7, d / 210 + 1.2, 6, True)
    valley = 14 * fbm(x / 130, d / 130, 3) + 34 * smooth(120, 480, np.abs(x)) * smooth(150, 500, d)
    r = np.hypot(x * 0.92, d - 1330)
    peak = 520 * np.exp(-(r / 370) ** 1.35) * (0.50 + 0.72 * rough)
    sides = 330 * smooth(300, 620, np.abs(x)) * smooth(900, 1500, d) * (0.25 + 1.05 * rough)
    far = 620 * smooth(2100, 2900, d) * (0.18 + 0.95 * fbm(x / 520 + 8, d / 520, 5, True))
    # the crag the gate is cut into
    edge = np.abs(x) + 70 * (fbm(x / 60 + 4, d / 60, 3) - 0.5)
    crag = smooth(908, 1010, d + 60 * (rough - 0.5)) * smooth(300, 165, edge) * (255 + 120 * rough) * smooth(1700, 1300, d)
    return valley + np.maximum(np.maximum(np.maximum(peak, crag), sides), far)


def road(d):
    """How far across the road runs, d away."""
    return 58 * np.sin((d - 215) / 150) * smooth(1010, 420, d) - 26 * smooth(420, 190, d)


ROCK = rgb("241f33", "3a3149", "57475c", "7f6468", "b0846f", "dcae80")
SNOW = rgb("5a5f8a", "7d83a8", "a3a6c2", "cfc0c6", "f2d8c4", "fff0d6")
GRASS = rgb("14201f", "1f3228", "2f4a2f", "4a6636", "71823f", "a29b4e")
DIRT = rgb("33261f", "4d392a", "6b5038", "8c6b47", "b18a58", "d2ac72")
HAZE = rgb("c58a7c")[0]


def shade(colours, tone, dither):
    level = np.clip(tone * 5 + dither * 0.75, 0, 4.999)
    low = np.round(level).astype(int)
    return colours[np.clip(low, 0, 5)]


def sky():
    y, x = np.mgrid[0:H, 0:W].astype(float)
    stops = rgb("26325c", "3d4877", "6a5f8c", "a87590", "dd8f7c", "f7b974", "ffdc8e")
    at = np.clip((y + BAYER[y.astype(int) % 4, x.astype(int) % 4] * 9) / HORIZON, 0, 1) ** 1.05 * 13
    out = stops[np.clip(np.round(at / 13 * 12) / 2, 0, 6).astype(int)]
    half = np.round(at / 13 * 12) % 2 == 1
    nxt = stops[np.clip(np.round(at / 13 * 12) / 2 + 1, 0, 6).astype(int)]
    out = np.where(half[..., None], (out + nxt) / 2, out)
    # the low sun and its glow, off to the left
    glow = np.exp(-np.hypot((x - 205) / 150, (y - 262) / 72) ** 2)
    out = out + np.round(glow * 5)[..., None] / 5 * vec(46, 34, 8)
    cloud = fbm(x / 170 + 2, y / 26 + 5, 5) + 0.10 * np.sin(y / 17)
    lit = fbm(x / 170 + 2.05, (y + 6) / 26 + 5, 5) + 0.10 * np.sin((y + 6) / 17)
    band = smooth(20, 90, y) * smooth(300, 210, y)
    thick = (cloud * (0.8 + 0.2 * band)) > 0.60
    out[thick] = out[thick] * 0.72 + vec(150, 92, 112) * 0.28
    edge = thick & (lit < 0.625)
    out[edge] = out[edge] * 0.45 + vec(255, 196, 142) * 0.55
    return np.clip(out, 0, 255)


def land(picture):
    """Draws the land from near to far, a column of pixels at a time."""
    cols = np.arange(W)
    top = np.full(W, H)
    distance = np.full((H, W), 1e9)
    rows = np.arange(H)[:, None]
    d = 95.0
    while d < 3400:
        x = (cols - W / 2 + 0.5) * d / FOCAL
        h = ground(x, d)
        y = np.round(HORIZON - (h - CAMERA) * FOCAL / d).astype(int)
        draw = y < top
        if draw.any():
            e = max(1.5, d / 260)
            slope = np.stack([-(ground(x + e, d) - h) / e, np.ones(W), -(ground(x, d + e) - h) / e])
            slope /= np.linalg.norm(slope, axis=0)
            light = np.clip(slope.T @ SUN, -0.25, 1) * 0.74 + 0.30
            light = light + 0.10 * (noise(x / 5, d / 5 + h / 4) - 0.5)
            up = slope[1]
            snow = (h + 70 * (noise(x / 26, d / 26) - 0.5) > 262) & (up > 0.42)
            green = (h < 96 + 46 * noise(x / 30, d / 30)) & (up > 0.62)
            wide = 13 + 5 * noise(x / 9, d / 9)
            path = np.abs(x - road(d)) < wide
            path &= d < 1010
            area = (rows >= np.maximum(y, 0)[None]) & (rows < top[None]) & draw[None]
            haze = np.round(smooth(700, 3300, d) * 0.62 * 12) / 12
            yy, xx = np.nonzero(area)
            dither = BAYER[yy % 4, xx % 4] * 0.9
            t = light[xx]
            c = shade(ROCK, t, dither)
            for mask, colours in ((green, GRASS), (snow, SNOW), (path, DIRT)):
                m = mask[xx]
                c[m] = shade(colours, t[m], dither[m])
            picture[yy, xx] = c * (1 - haze) + HAZE * haze
            distance[yy, xx] = d
            top = np.where(draw, np.maximum(y, 0), top)
        d *= 1.0016 if d > 500 else 1.0028
    return distance


# ---- the trees --------------------------------------------------------------------

PINE = rgb("0e1a1d", "162a27", "20402f", "355c38", "5c7a40", "93964c")


def pine(picture, x, base, tall, haze=0.0, seed=0):
    tall = int(tall)
    for i in range(tall):
        k = i / tall
        y = base - i
        if not 0 <= y < H:
            continue
        if k < 0.09:
            half, colours, tone = max(0.5, tall * 0.02), DIRT, 0.2
        else:
            tier = ((k - 0.09) / 0.91 * (3 + tall // 26)) % 1
            half = (1 - k) * tall * 0.23 * (1.12 - 0.52 * tier) + 0.4
            colours, tone = PINE, 0.62 - 0.45 * (1 - tier) * 0.7
        for px in range(int(np.floor(x - half)), int(np.ceil(x + half)) + 1):
            if not 0 <= px < W or abs(px - x) > half + 0.6 * (GRID[(y * 3 + seed) % 256, (px * 5) % 256] - 0.5):
                continue
            side = (px - x) / (half + 0.5)
            c = shade(colours, np.array([tone - 0.34 * side + 0.16 * (GRID[(y + seed) % 256, px % 256] - 0.5)]),
                      np.array([BAYER[y % 4, px % 4]]))[0]
            picture[y, px] = c * (1 - haze) + HAZE * haze


def forest(picture):
    spots = []
    while len(spots) < 330:
        d = 260 + 900 * rng.random() ** 0.8
        x = (rng.random() - 0.5) * W * d / FOCAL * 1.05
        if abs(x - road(d)) < 40 + d * 0.02 or fbm(np.array(x / 90), np.array(d / 90), 3) < 0.46:
            continue
        if (abs(x) < 165 and d > 720) or (abs(x) < 330 and d > 890):
            continue
        spots.append((d, x))
    for d, x in sorted(spots, reverse=True):
        h = float(ground(np.array(x), np.array(d)))
        if h > 150:
            continue
        y = int(round(HORIZON - (h - CAMERA) * FOCAL / d))
        pine(picture, int(round(W / 2 + x * FOCAL / d)), y + 1, (27 + 14 * rng.random()) * FOCAL / d * 0.95,
             round(float(smooth(700, 3300, d)) * 0.6, 2), int(d))


# ---- the gate -----------------------------------------------------------------------

STONE = ramp("1d1828", "3b3145", "5a4a5b", "80686c", "ae8a78", "dcb48c")
DARK_STONE = ramp("171322", "292236", "3f3448", "5a4957", "7d6466", "a5836f")
GOLD = ramp("4a2a10", "8a5316", "bd7e22", "e4ab3a", "f8d060", "fff0a0")
STEEL = ramp("1a1d26", "3a404e", "586070", "7c8696", "a8b0ba", "dfe2e0")


def dwarf(cloth, beard, skin=None, pose="walk", tool="axe", big=1.0):
    """A stout dwarf: helmet, long beard, belted coat and boots."""
    if skin is None:
        skin = ramp("4a2418", "8a4a34", "b06a4a", "cf8c66", "e6ac84", "f6cca4")
    boot = ramp("150e0e", "2c1c18", "432c22", "5c4030", "7a5a44", "9a7a5c")
    m = Model()
    m.set_place(np.eye(3) * big)
    stride = 4.0 if pose == "walk" else 0.0
    for side in (-1, 1):
        y = side * stride
        m.tube([(side * 5, 0, 15), (side * 6, y, 4)], (5.2, 4.2), boot, "leg%d" % side)
        m.ball((side * 6, y + 3, 3), (4.4, 6.6, 3.4), boot, "boot%d" % side)
    m.ball((0, 0, 23), (12.5, 9.5, 12.5), cloth, "coat")
    m.tube([(0, 0, 16), (0, 0, 11)], (11.6, 12.4), cloth, "coat")
    m.ball((0, 0, 17.4), (13, 10, 2.2), boot, "belt")
    m.ball((0, 10, 17.4), (2.8, 1.6, 2.6), GOLD, "buckle")
    m.ball((0, 1, 38), (8, 8, 8), skin, "head")
    m.ball((0, 9, 37), (2.4, 2.6, 2.2), skin, "nose")
    m.ball((0, 5.4, 32), (7.8, 5.8, 6), beard, "beard")
    m.tube([(0, 7.6, 31), (0, 10.6, 23), (0, 11.2, 17)], (6.6, 5.0, 1.4), beard, "beard",
           pattern=lambda p, w, a: np.where(np.sin(w[..., 0] * 1.9) > 0.6, -0.24, 0.0))
    m.ball((0, 0, 41.5), (9.2, 9.2, 7.4), STEEL, "helmet")
    m.tube([(0, 9, 41), (0, -9, 41)], (1.0, 1.0), GOLD, "ridge")
    m.ball((0, 0, 40), (9.8, 9.8, 1.8), GOLD, "rim")
    for side in (-1, 1):
        m.tube(curve([(side * 8, 0, 43), (side * 14, 0, 46), (side * 15, 0, 53)], 8), (2.4, 1.9, 0.6),
               ramp("4a3f3a", "8f8068", "b8a888", "d8cba8", "efe6c8", "fffbe6"), "horn%d" % side)
        m.mark((side * 3.4, 9, 39.4), ("k",), {"k": "1c1418"}, facing=(0, 1, 0), slack=4)
    hand = vec(14, 7, 22)
    m.tube(curve([(11, 0, 30), (16, -1, 24), hand], 8), (5, 4.4, 3.6), cloth, "arm1")
    m.ball(hand, 3.4, skin, "hand1")
    other = vec(-15, 3 if tool != "lantern" else 11, 19 if tool != "lantern" else 27)
    m.tube(curve([(-11, 0, 30), (-16, 0, 25), other], 8), (5, 4.4, 3.6), cloth, "arm2")
    m.ball(other, 3.4, skin, "hand2")
    wood = ramp("1f0f0b", "4a2519", "683625", "824b34", "a06446", "bd8260")
    if tool == "lantern":
        m.tube([other, other + vec(0, 2, -5)], (0.7, 0.7), STEEL, "ring")
        m.ball(other + vec(0, 2, -9), (3.4, 3.4, 4.6), ramp("7a3a10", "ffb040", "ffd060", "ffe890", "fff6c0", "ffffff"), "lamp")
    elif tool == "guard":
        m.tube([(14, 9, 2), (14, 9, 62)], (1.4, 1.4), wood, "haft")
        m.ball((14, 9, 55), (8, 1.8, 7), STEEL, "blade")
    else:  # over the shoulder
        end = vec(11, -13, 45)
        m.tube([hand, end], (1.4, 1.4), wood, "haft")
        if tool == "pick":
            m.tube(curve([end + vec(-11, 0, -4), end + vec(0, 0, 2), end + vec(11, 0, -4)], 10), (0.7, 2.1, 0.7), STEEL, "blade")
        else:
            m.ball(end + vec(5, 0, 0), (7.5, 1.8, 7), STEEL, "blade")
    m.set_place()
    return m


def facade():
    """The gate: stepped stone front, pillars, a deep arch and a bearded face above it."""
    m = Model()
    m.block((0, -8, 58), (150, 10, 116), DARK_STONE, "wall", taper=0.93)
    m.block((0, -3, 4), (166, 24, 8), STONE, "step1")
    m.block((0, 3, 1.6), (178, 30, 3.2), STONE, "step2")
    m.block((0, -2, 119), (150, 16, 9), STONE, "lintel")
    m.block((0, -3, 129), (118, 13, 11), STONE, "upper", taper=0.86)
    m.block((0, -4, 141), (66, 11, 13), STONE, "crown", taper=0.6)
    for side in (-1, 1):
        for i, x in enumerate((29, 66)):
            m.block((side * x, 0, 11), (17, 13, 7), STONE, "foot%d%d" % (side, i))
            m.block((side * x, 0, 60), (12.5, 11, 94), STONE, "pillar%d%d" % (side, i), tone=0.05)
            for k in (-3.2, 0, 3.2):
                m.block((side * x + k, 5.6, 60), (0.9, 0.4, 88), DARK_STONE, "flute%d%d%d" % (side, i, k), tone=-0.3)
            m.block((side * x, 0, 109), (17, 14, 8), STONE, "head%d%d" % (side, i))
            m.block((side * x, 6.6, 109), (6, 1.4, 4), GOLD, "sign%d%d" % (side, i))
    return m


def paste(picture, image, x, y, glow=None):
    """Puts a rendered picture down with its bottom middle at x, y."""
    a = np.array(image)
    h, w = a.shape[:2]
    left, top = int(x - w // 2), int(y - h)
    for r in range(h):
        for c in range(w):
            if a[r, c, 3] and 0 <= top + r < H and 0 <= left + c < W:
                picture[top + r, left + c] = a[r, c, :3]


def light(picture, x, y, wide, tall, colour, strength, steps=5):
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    k = np.exp(-np.hypot((xx - x) / wide, (yy - y) / tall) ** 2)
    k = np.floor(k * steps + BAYER[yy.astype(int) % 4, xx.astype(int) % 4] * 0.8 + 0.5).clip(0, steps) / steps * strength
    picture += k[..., None] * (np.array(colour, dtype=float) - picture * 0.25)
    np.clip(picture, 0, 255, out=picture)


def gate(picture):
    cx, base = W // 2, 352
    paste(picture, render(facade(), SOUTH, (190, 176), 8), cx, base + 8)
    # the way in: an arch with the light of the halls behind it
    arch = np.zeros((H, W), dtype=bool)
    yy, xx = np.mgrid[0:H, 0:W]
    floor, spring = base - 9, base - 58
    arch |= (np.abs(xx - cx) < 20) & (yy <= floor) & (yy > spring)
    arch |= (np.hypot(xx - cx, yy - spring) < 20) & (yy <= spring)
    rim = np.zeros_like(arch)
    rim |= (np.abs(xx - cx) < 23) & (yy <= floor) & (yy > spring)
    rim |= (np.hypot(xx - cx, yy - spring) < 23.5) & (yy <= spring)
    picture[rim] = rgb("dcae80")[0]
    picture[rim & (xx > cx + 8)] = rgb("80686c")[0]
    hall = rgb("4a1f14", "8a3a18", "c9661f", "f09a34", "ffc85a", "ffeaa0")
    depth = 1 - np.hypot((xx - cx) / 24, (yy - (floor - 14)) / 58)
    picture[arch] = shade(hall, np.clip(depth, 0, 1), BAYER[yy % 4, xx % 4])[arch]
    for inset, tone in ((5, 0), (10, 1)):  # nested arches further in
        ring = np.abs(np.where(yy > spring + inset, np.abs(xx - cx), np.hypot(xx - cx, yy - spring - inset)) - (20 - inset)) < 1.1
        picture[ring & arch] = hall[1 + tone]
    # a stern bearded face over the arch
    face = ("....gggggggg....", "..ggGGGGGGGGgg..", ".gGGggggggggGGg.", ".gg..........gg.", ".g.oo..gg..oo.g.", "...oo..gg..oo...",
            ".......gg.......", "..GGGGggggGGGG..", ".GGGgGGGGGGgGGG.", ".GGgGGgGGgGGgGG.", "..GgGGgGGgGGgG..", "...gGGgGGgGGg...", "....GGgGGgGG....",
            ".....GgGGgG.....", "......gGGg......", ".......GG.......")
    tones = {"g": rgb("bd7e22")[0], "G": rgb("f8d060")[0], "o": rgb("fff6c0")[0]}
    for r, row in enumerate(face):
        for c, letter in enumerate(row):
            if letter in tones:
                picture[base - 113 + r, cx - 8 + c] = tones[letter]
    # windows cut in the mountain above the gate
    for x, y in ((-60, 172), (-22, 186), (22, 186), (60, 172), (0, 206),
                 (-98, 132), (100, 128), (-40, 160), (42, 160)):
        px, py = cx + x, base - y
        picture[py - 1:py + 7, px - 2:px + 3] = rgb("1d1828")[0]
        picture[py + 1:py + 6, px - 1:px + 2] = rgb("ffc85a")[0]
        picture[py, px] = rgb("ffeaa0")[0]
    for side in (-1, 1):  # stone guards on the steps
        paste(picture, render(dwarf(STONE, DARK_STONE, STONE, "stand", "guard", 1.25), SOUTH, (90, 100), 8), cx + side * 104, base + 10)
        for x in (47,):  # braziers
            px, py = cx + side * x, base - 14
            picture[py:py + 9, px - 1:px + 2] = rgb("1d1828")[0]
            picture[py - 2:py + 1, px - 4:px + 5] = rgb("3b3145")[0]
            for r, half in enumerate((3, 3, 2, 2, 1, 1, 0)):
                picture[py - 3 - r, px - half:px + half + 1] = rgb("ff8a24" if r > 3 else "ffd060")[0]
            light(picture, px, py - 4, 20, 20, (255, 150, 60), 0.34)
    light(picture, cx, floor - 6, 48, 34, (255, 160, 70), 0.40)
    light(picture, cx, floor + 24, 74, 17, (255, 160, 70), 0.34)


# ---- the name -------------------------------------------------------------------------

LETTERS = {  # strokes on a 4 by 6 grid, cut like runes: no curves
    "P": "00-06 06-36 36-45 45-44 44-33 33-03", "O": "10-01 01-05 05-16 16-36 36-45 45-41 41-30 30-10",
    "C": "41-30 30-10 10-01 01-05 05-16 16-36 36-45", "K": "00-06 46-13 13-40", "E": "40-00 00-06 06-46 03-33",
    "T": "20-26 06-46", "S": "01-10 10-30 30-41 41-42 42-33 33-13 13-04 04-05 05-16 16-36 36-45",
    "R": "00-06 06-36 36-45 45-44 44-33 33-03 23-40", "N": "00-06 06-40 40-46", "G": "45-36 36-16 16-05 05-01 01-10 10-30 30-41 41-43 43-23",
    "H": "00-06 40-46 03-43", "L": "06-00 00-40", "D": "00-06 06-26 26-44 44-42 42-20 20-00",
}


def name(picture, text, middle, top, unit, gap):
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    step = 4 * unit + gap
    left = middle - (len(text) * step - gap) / 2
    near = np.full((H, W), 1e9)
    for i, letter in enumerate(text):
        for stroke in LETTERS[letter].split():
            a, b = (vec(left + i * step + int(p[0]) * unit, top + (6 - int(p[1])) * unit) for p in stroke.split("-"))
            ab = b - a
            t = np.clip(((xx - a[0]) * ab[0] + (yy - a[1]) * ab[1]) / (ab @ ab), 0, 1)
            near = np.minimum(near, np.maximum(np.abs(xx - a[0] - t * ab[0]), np.abs(yy - a[1] - t * ab[1])))
    thick = unit * 0.36
    solid = near <= thick
    around = near <= thick + 2.2
    down = np.roll(around, 3, 0)
    picture[down | around] = rgb("1a1020")[0]
    metal = rgb("8a4a16", "b8741f", "dc9c34", "f4c452", "ffe48a", "fff6c8")
    tone = 0.95 - (yy - top) / (6 * unit) * 0.72
    picture[solid] = shade(metal, tone, BAYER[yy.astype(int) % 4, xx.astype(int) % 4])[solid]
    picture[solid & ~np.roll(solid, 1, 0)] = metal[5]
    picture[solid & ~np.roll(solid, -1, 0)] = metal[0]


def draw():
    picture = sky()
    land(picture)
    forest(picture)
    gate(picture)
    # the first dwarves, coming up the road
    beast_render.LIGHT = vec(-0.66, 0.62, 0.42) / np.linalg.norm(vec(-0.66, 0.62, 0.42))
    red = ramp("260c10", "541a1c", "7c2a26", "a24030", "c86440", "e89460")
    blue = ramp("10182a", "1e3150", "2f4a70", "466890", "6e90ac", "a4bcc4")
    green = ramp("101d16", "1f3a28", "315638", "4c764a", "76985c", "a8bc7c")
    ginger = ramp("3a1408", "74300e", "a84c16", "d06c22", "ec9440", "ffc070")
    grey = ramp("38343c", "6a6468", "8e8688", "b2aaa6", "d6cec4", "f6f0e2")
    brown = ramp("1c100c", "3a2216", "573622", "755034", "98704c", "bc9468")
    shadow = lambda x, y, w: light(picture, x, y, w, 4, (0, 0, 0), -0.55)
    crowd = (
        (render(dwarf(blue, brown, tool="pick", big=0.62), NORTH, (60, 60), 7), 300, 392, 11),
        (render(dwarf(green, ginger, tool="axe", big=0.70), NORTH, (60, 64), 7), 333, 405, 12),
        (render(wagon(), WEST, (64, 64), 11, 4).resize((96, 96), Image.NEAREST), 235, 446, 40),
        (render(dwarf(red, grey, tool="lantern", big=1.05), EAST, (90, 90), 10), 312, 452, 17),
        (render(dwarf(blue, ginger, tool="pick", big=1.12), NORTH, (100, 96), 10), 372, 464, 18),
    )
    for image, x, y, w in crowd:
        shadow(x, y - 7, w)
        paste(picture, image, x, y)
    light(picture, 325, 424, 34, 30, (255, 190, 90), 0.34)
    for x, base, tall in ((14, 484, 210), (62, 490, 158), (112, 494, 112), (594, 486, 224), (548, 492, 166), (498, 496, 118)):
        pine(picture, x, base, tall, 0.0, x)
    name(picture, "POCKET", W // 2, 16, 5.0, 9)
    name(picture, "STRONGHOLD", W // 2, 57, 4.6, 8)
    return Image.fromarray(np.clip(picture, 0, 255).astype(np.uint8), "RGB")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", help="also save the picture here")
    parser.add_argument("--no-write", action="store_true", help="leave the .dmi alone")
    args = parser.parse_args()
    image = draw().quantize(160, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGBA")
    if args.preview:
        image.save(args.preview)
    if not args.no_write:
        sheet = dmi.Dmi(W, H)
        sheet.state("").frame(image)
        sheet.to_file(OUTPUT)
        print("wrote", os.path.normpath(OUTPUT))


if __name__ == "__main__":
    main()
