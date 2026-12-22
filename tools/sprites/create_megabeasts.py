"""Draws dwarfs/icons/mob/megabeasts.dmi: the hydra, the roc, the bronze colossus and
the forgotten beasts, each with an idle loop, a walking loop and a dead picture.

Run from the repository root:
    python3 tools/sprites/create_megabeasts.py [--preview preview.png]

Shapes follow Dwarf Fortress: a seven-headed reptile, a bird of prey the size of a
house, a giant bronze statue, and forgotten beasts built from its random body plans
(a spider, a shelled one-eyed blob and an eyeless brute with outside ribs).
"""

import argparse
import multiprocessing
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

from beast_render import DIRS, SOUTH, Model, curve, ramp, render, rot, vec  # noqa: E402
import dmi  # noqa: E402

SIZE = (144, 128)
FOOT = 17
FRAMES = 6
TAU = 2 * np.pi
OUTPUT = os.path.join(HERE, "..", "..", "dwarfs", "icons", "mob", "megabeasts.dmi")

IVORY = ramp("4a3f3a", "8f8068", "b8a888", "d8cba8", "efe6c8", "fffbe6")
DARK_CLAW = ramp("17141c", "26222c", "383240", "504858", "6e6678", "8c8496")


def wave(t, shift=0.0):
    return np.sin(TAU * (t + shift))


def step(t, shift=0.0, stride=7.0, lift=6.0):
    """A foot's (forward, up) through one walking loop."""
    a = TAU * (t + shift)
    return stride * np.cos(a), lift * max(0.0, np.sin(a))


# ---- hydra ----------------------------------------------------------------------

HYDRA = ramp("14261f", "24493a", "33694a", "4b8c55", "74b062", "a6d078")
HYDRA_BELLY = ramp("4a3d24", "7d6a3a", "a58d4c", "c8b266", "e2d288", "f4eab0")
HYDRA_MOUTH = ramp("2e0f16", "5a1a22", "842b30", "a84040", "c25a54", "d87a70")

# Where each head rests, spread so that no two hide each other from the front or the side.
HYDRA_HEADS = (
    (-49, 34, 54), (-37, 12, 75), (-18, 29, 90), (0, 47, 62), (18, 6, 92), (36, 42, 80), (49, 18, 57),
)


def hydra_head(m, at, aim, part, open_by, dead=False):
    """A snake-like head at a point, looking along aim (yaw, pitch)."""
    turn = rot("z", aim[0]) @ rot("x", aim[1]) * 1.25
    m.set_place(turn, at)
    m.ball((0, 1, 1), (5.6, 7, 4.6), HYDRA, part)
    m.ball((0, 8, 0.6), (3.9, 6.5, 2.9), HYDRA, part)
    m.set_place(turn @ rot("x", -open_by), at)
    m.ball((0, 6.5, -3.2), (3.5, 7, 1.7), HYDRA_BELLY, part + "jaw")
    m.set_place(turn, at)
    m.ball((0, 6, -1.8), (3.0, 6, 1.6), HYDRA_MOUTH, part + "mouth")
    for side in (-1, 1):
        m.tube([(side * 3.4, -2, 4), (side * 5.5, -8, 8)], (1.3, 0.5), IVORY, part + "horn")
        for y in (6, 10):
            m.tube([(side * 2.8, y, -1.2), (side * 2.8, y, -3.8)], (0.7, 0.4), IVORY, part + "teeth")
        if dead:
            m.mark((side * 4.0, 4.4, 3.4), ("k k", " k ", "k k"), {"k": "14261f"}, slack=6)
        else:
            m.mark((side * 4.0, 4.4, 3.2), ("yyy", "oky"), {"y": "ffe24a", "o": "ff9a20", "k": "14261f"},
                   facing=(side * 0.75, 0.75, 0.2), slack=4)
    m.set_place()


def hydra(t, walking):
    m = Model()
    bob = wave(t) * (1.2 if walking else 0.8)
    belly = lambda p, w, a: np.where(np.sin(p[..., 1] * 16) > 0.55, -0.16, 0.0)
    m.ball((0, -8, 27 + bob), (18, 25, 15), HYDRA, "body", pattern=lambda p, w, a: np.where(
        (np.sin(w[..., 1] * 0.9) * np.sin(w[..., 0] * 0.9 + w[..., 2] * 0.9)) > 0.55, -0.22, 0.0))
    m.ball((0, 10, 30 + bob), (16, 13, 15), HYDRA, "body")
    m.ball((0, 3, 21 + bob), (13, 21, 11), HYDRA_BELLY, "belly", pattern=belly)
    tail = curve([(0, -28, 27 + bob), (3, -42, 17), (9 + 3 * wave(t), -52, 12), (15 + 6 * wave(t, 0.1), -58, 21)])
    m.tube(tail, (11, 7.5, 4.5, 1.0), HYDRA, "tail")
    for i in range(5):
        at = tail[3 + i * 4]
        m.tube([at + vec(0, 0, 8.6 - i * 1.7), at + vec(0, -3, 13 - i * 2.2)], (2.0, 0.5), HYDRA_BELLY, "spines")
    for i in range(5):
        y = 6 - i * 8
        top = 27 + bob + 14.4 * np.sqrt(max(0.05, 1 - ((y + 8) / 25) ** 2))
        m.tube([(0, y, top - 1), (0, y - 4, top + 5)], (2.4, 0.5), HYDRA_BELLY, "spines")
    for side in (-1, 1):
        for front in (1, -1):
            fy, fz = step(t, 0.0 if side * front > 0 else 0.5, 5, 5) if walking else (0, 0)
            hip = vec(side * 14, 11 if front > 0 else -20, 24 + bob)
            foot = vec(side * 20, (15 if front > 0 else -18) + fy, 3.5 + fz)
            knee = (hip + foot) / 2 + vec(side * 5, 5 if front > 0 else 3, 3)
            name = "leg%d%d" % (side, front)
            m.tube(curve([hip, knee, foot], 12), (8.5, 6.8, 5.0), HYDRA, name)
            m.ball(foot + vec(0, 3, -0.5), (5.4, 6.5, 3.2), HYDRA, name)
            for toe in (-1, 0, 1):
                tip = foot + vec(toe * 3.4, 9, -1.8)
                m.tube([tip, tip + vec(toe * 0.6, 3, -0.8)], (1.3, 0.6), IVORY, name + "claw")
    for i, rest in enumerate(HYDRA_HEADS):
        sway = vec(2.2 * wave(t, i * 0.29), 1.6 * wave(t, i * 0.37 + 0.2), 2.0 * wave(t, i * 0.41))
        head = vec(*rest) + sway
        root = vec(rest[0] * 0.20, 13 + (rest[1] - 28) * 0.10, 34 + bob)
        out = vec(rest[0] * 0.80, root[1] + 4 + (rest[1] - 20) * 0.35, root[2] + (rest[2] - root[2]) * 0.30)
        back = head + vec(rest[0] * 0.04, -10, -5)
        name = "neck%d" % i
        neck = curve([root, out, back, head], 22)
        m.tube(neck, (7.2, 5.4, 4.6, 4.2), HYDRA, name)
        m.tube(neck + vec(0, 2.2, -1.6), (5.6, 4.1, 3.4, 2.6), HYDRA_BELLY, name,
               pattern=lambda p, w, a: np.where((a * 15) % 1 < 0.35, -0.3, 0.0))
        hydra_head(m, head, (-rest[0] / 46 * 0.45, -0.12 + 0.1 * wave(t, i * 0.3)), "head%d" % i,
                   0.35 + 0.22 * wave(t, i * 0.23))
    return m


def hydra_dead():
    m = Model()
    m.ball((6, -20, 17), (29, 20, 18), HYDRA, "body", pattern=lambda p, w, a: np.where(
        (np.sin(w[..., 1] * 0.9 + w[..., 2] * 0.9) * np.sin(w[..., 0] * 0.9)) > 0.55, -0.22, 0.0))
    for i in range(6):
        x = 28 - i * 8.5
        top = 17 + 17.6 * np.sqrt(max(0.05, 1 - ((x - 6) / 29) ** 2))
        m.tube([(x, -22, top - 1), (x + 4, -22, top + 6)], (2.6, 0.5), HYDRA_BELLY, "spines")
    m.tube(curve([(30, -24, 13), (46, -22, 9), (56, -8, 5), (50, 6, 3)]), (11, 7.5, 4.5, 1), HYDRA, "tail")
    for x, end in ((-20, -40), (24, 42)):
        m.tube(curve([(x, -14, 14), ((x + end) / 2, -9, 17), (end, -4, 5)], 12), (9, 7, 5), HYDRA, "leg%d" % x)
        for toe in (-1, 0, 1):
            m.tube([(end + toe * 3.2, -1, 4), (end + toe * 4, 3, 2)], (1.6, 0.6), IVORY, "claw%d" % x)
    rests = ((-54, 9, 5), (-40, 24, 5), (-19, 31, 5), (3, 33, 5), (25, 31, 5), (43, 21, 5), (-14, 14, 17))
    for i, rest in enumerate(rests):
        head = vec(*rest)
        root = vec(rest[0] * 0.22, -4, 17)
        middle = (root + head) / 2 + vec(4 if i % 2 else -4, -2, 4)
        neck = curve([root, middle, head], 20)
        m.tube(neck, (7, 5.2, 4.6), HYDRA, "neck%d" % i)
        aim = np.arctan2(-(head - middle)[0], (head - middle)[1])
        hydra_head(m, head, (aim * 0.8, -0.05), "head%d" % i, 0.35, dead=True)
    return m


# ---- roc --------------------------------------------------------------------------

ROC = ramp("2b1a14", "4d2f20", "70462c", "94643c", "b98852", "dab077")
ROC_FLIGHT = ramp("22171a", "3e2b2c", "573c38", "735245", "926d54", "b48d68")
ROC_PALE = ramp("5a4632", "a08a68", "c8b48c", "e4d6b2", "f6eed4", "fffcf0")
ROC_GOLD = ramp("4d2a0c", "94560f", "c47c18", "e6a52a", "f8c94c", "ffe88c")


def feather(m, root, tip, width, colours, part, across, tone=0.0):
    root, tip = np.asarray(root, dtype=float), np.asarray(tip, dtype=float)
    side = np.asarray(across, dtype=float)
    side = side / np.linalg.norm(side) * width / 2
    m.plate([root - side * 0.6, root + (tip - root) * 0.55 - side, tip - side * 0.35, tip + side * 0.35,
             root + (tip - root) * 0.55 + side, root + side * 0.6], colours, part, tone)
    m.tube([root, tip], (0.6, 0.6), colours, part, pattern=lambda p, w, a: -0.25)


def roc_wing(m, side, raise_by, sweep, shoulder, reach=1.0):
    """One spread wing. raise_by lifts it (radians), sweep turns it backwards, reach scales it."""
    turn = rot("z", side * -sweep) @ rot("y", side * -raise_by) * reach
    out = lambda r, y, z: shoulder + turn @ vec(side * r, y, z)
    wrist_r = 27
    elbow, wrist = out(14, -3, 3), out(wrist_r, 3, 4)
    name = "wing%d" % side
    # flight feathers, from the body outwards, longest at the tip
    count = 11
    for i in range(count):
        k = i / (count - 1)
        r0 = 5 + (wrist_r - 3) * min(1, k * 1.45)
        y0 = -2 + 4 * k
        angle = np.radians(96 - 92 * max(0, k - 0.12) ** 1.15 * 1.12)
        length = 19 + 16 * np.sin(min(1, k * 1.15) * np.pi / 2)
        tip = out(r0 + np.cos(angle) * length, y0 - np.sin(angle) * length * 0.38 - 3 * k,
                  2 - np.sin(angle) * length)
        feather(m, out(r0, y0, 2), tip, 7.4 - 1.6 * k, ROC_FLIGHT, "%sf%d" % (name, i), turn @ vec(side * 1, 0.3, 0.25), 0.3)
    for i in range(8):
        k = i / 7
        r0 = 4 + 24 * k
        root = out(r0, 0, 4)
        tip = out(r0 + 3 + 9 * k, -4 + 4 * k, -12 + 5 * k)
        feather(m, root + vec(0, 0.8, 0), tip + vec(0, 2.4, 0), 6.6, ROC, "%sc%d" % (name, i), turn @ vec(side * 1, 0.2, 0.3), 0.18)
    m.tube(curve([shoulder, elbow, wrist, out(wrist_r + 6, 1, 3)], 14), (6.2, 4.4, 3.6, 1.6), ROC, name)


def roc_head(m, at, turn, dead=False):
    m.set_place(turn, at)
    m.ball((0, 0, 0), (7.6, 9, 7.6), ROC_PALE, "head")
    m.tube(curve([(0, 6, 0.4), (0, 13, 0.4), (0, 16.5, -5)], 12), (4.6, 3.8, 1.0), ROC_GOLD, "beak")
    m.tube([(0, 6, -3), (0, 12, -3.6)], (3, 1.2), ROC_GOLD, "beaklow")
    for i, x in enumerate((-4, 0, 4)):
        m.tube([(x, -5, 4), (x * 1.5, -13, 7 - abs(x) * 0.3)], (2.4, 0.7), ROC, "crest%d" % i)
    for side in (-1, 1):
        if dead:
            m.mark((side * 6, 4, 2), ("k k", " k ", "k k"), {"k": "2b1a14"}, slack=5)
        else:
            m.tube([(side * 7, 1, 4.6), (side * 4, 8, 3)], (1.2, 1.0), ROC, "brow%d" % side)
            m.mark((side * 6, 5.4, 1.2), ("rrr", "rkr"), {"r": "ff5a1f", "k": "1c1418"},
                   facing=(side * 0.75, 0.75, 0.2), slack=4)
    m.set_place()


def roc(t, walking):
    m = Model()
    # Walking, the roc beats its wings and skims the ground; standing, it holds them out.
    beat = wave(t)
    lift = (7 - 4 * beat) if walking else 0.8 * beat
    raise_by = (0.36 + 0.60 * beat) if walking else (0.52 + 0.09 * beat)
    bars = lambda p, w, a: np.where(np.sin(w[..., 2] * 1.5 + np.abs(w[..., 0]) * 0.8) > 0.62, -0.3, 0.0)
    m.ball((0, -3, 34 + lift), (14, 18, 14.5), ROC, "body", turn=rot("x", 0.45))
    m.ball((0, 5, 34 + lift), (11.5, 12, 14), ROC_PALE, "chest", turn=rot("x", 0.3), pattern=bars)
    m.tube(curve([(0, 5, 41 + lift), (0, 10, 51 + lift), (0, 13, 59 + lift)], 12), (10.5, 8.0, 7.2), ROC_PALE, "chest")
    roc_head(m, vec(0, 15, 63 + lift + 0.6 * wave(t, 0.2)), rot("z", 0 if walking else 0.12 * wave(t, 0.1)))
    for i in range(7):
        k = (i - 3) / 3
        feather(m, (k * 5, -17, 28 + lift), (k * 19, -43 + 4 * abs(k), 17 + lift + 2 * (1 - abs(k))), 7.5, ROC_FLIGHT,
                "tail%d" % i, (1, k * 0.4, 0.1), 0.1)
    for side in (-1, 1):
        fy, fz = (-9, 7 - 2 * beat) if walking else (0, 0)
        hip = vec(side * 7, 0, 25 + lift)
        ankle = vec(side * 10, -3 + fy, 11 + fz)
        foot = vec(side * 11, 3 + fy, 3 + fz)
        m.ball(hip + vec(side * 1.5, -1, -3), (6.5, 7.5, 9), ROC, "thigh%d" % side)
        m.tube([hip + vec(side * 2, -1, -8), ankle, foot], (3.4, 2.4, 2.6), ROC_GOLD, "shin%d" % side)
        for toe in (-1, 0, 1):
            tip = foot + vec(toe * 5, 8 - abs(toe) * 1.5, -1)
            m.tube([foot, tip], (2.3, 1.7), ROC_GOLD, "shin%d" % side)
            m.tube(curve([tip, tip + vec(toe * 1.2, 3, 0.6), tip + vec(toe * 1.6, 5, -2)], 6), (1.6, 1.2, 0.5), DARK_CLAW, "talon%d" % side)
        m.tube([foot, foot + vec(0, -6, -1)], (2, 0.9), DARK_CLAW, "talon%d" % side)
        roc_wing(m, side, raise_by, 0.62, vec(side * 9, -1, 44 + lift))
    return m


def roc_dead():
    m = Model()
    for side, raise_by in ((-1, -0.16), (1, -0.10)):
        roc_wing(m, side, raise_by, 0.10 if side > 0 else 0.0, vec(side * 8, -2, 15), 0.88)
    m.ball((0, -4, 14), (15, 19, 12), ROC, "body")
    m.ball((0, 6, 13), (11.5, 11, 11), ROC_PALE, "chest",
           pattern=lambda p, w, a: np.where(np.sin(w[..., 1] * 1.5 + np.abs(w[..., 0]) * 0.8) > 0.62, -0.3, 0.0))
    for side in (-1, 1):
        shin = vec(side * 7, -4, 30)
        m.ball((side * 8, -4, 21), (5.5, 6, 7), ROC, "thigh%d" % side)
        m.tube([(side * 8, -4, 25), shin, shin + vec(side * 3, 2, 8)], (3, 2.4, 2.4), ROC_GOLD, "shin%d" % side)
        for toe in (-1, 0, 1):
            tip = shin + vec(side * 3 + toe * 4, 4, 13 - abs(toe) * 2)
            m.tube([shin + vec(side * 3, 2, 8), tip], (2, 1.5), ROC_GOLD, "shin%d" % side)
            m.tube([tip, tip + vec(toe * 1.5, 3, -1)], (1.4, 0.5), DARK_CLAW, "talon%d" % side)
    m.tube(curve([(0, 10, 13), (-6, 18, 9), (-15, 22, 8)], 12), (9, 7, 6.5), ROC_PALE, "neck")
    roc_head(m, vec(-20, 24, 9), rot("z", 0.75), dead=True)
    return m


# ---- bronze colossus ----------------------------------------------------------------

BRONZE = ramp("2e1a10", "5c3518", "8a5220", "b5762c", "d99e44", "f8d47c")
PATINA = ramp("16302c", "265048", "38756a", "55998a", "7cbca8", "a8dcc8")
BRONZE_DEEP = ramp("20120c", "3a2212", "56341a", "744a24", "966632", "b88648")


def verdigris(seed):
    """Dull green-black runs where water has stood on the bronze."""
    return lambda p, w, a: np.where(np.sin(w[..., 0] * 1.7 + seed) + np.sin(w[..., 2] * 0.45 + seed * 2.1) > 1.45, -0.32, 0.0)


def colossus_head(m, at, turn, dead=False):
    m.set_place(turn, at)
    m.ball((0, 0, 0), (8.6, 9.6, 10), BRONZE, "head", pattern=verdigris(1))
    m.ball((0, 5, -1), (6.2, 6.2, 8), BRONZE_DEEP, "face")
    m.tube([(0, 11, 5), (0, 12.2, -3)], (1.6, 1.4), BRONZE, "nose")
    for side in (-1, 1):
        m.tube([(side * 6.5, 7.6, 1), (side * 4.6, 9.6, -8)], (2.6, 2.2), BRONZE, "cheek%d" % side)
        m.tube([(side * 7, 7, 4), (side * 1, 11, 4)], (1.7, 1.7), BRONZE, "brow")
        glow = {"w": "3a2212", "o": "20120c"} if dead else {"w": "fff6b0", "o": "ff9a2a"}
        m.mark((side * 3.4, 11, 0.6), ("ow", "ow") if side < 0 else ("wo", "wo"), glow, facing=(0, 1, 0), slack=6)
        m.mark((side * 6.5, 9.6, 0.6), ("ww", "oo"), glow, facing=(side, 0, 0), slack=6)
    # a tall crest of standing plates, front to back over the helmet
    ridge = curve([(0, 10, 11), (0, 3, 14.5), (0, -7, 13), (0, -13, 3), (0, -13, -7)], 20)
    m.tube(ridge, (2.4, 3.2, 3.2, 2.8, 1.8), PATINA, "crest",
           pattern=lambda p, w, a: np.where((a * 11) % 1 < 0.3, -0.35, 0.0))
    m.set_place()


def colossus_arm(m, side, shoulder, elbow, hand, name):
    m.ball(shoulder, (9.5, 9.5, 9), BRONZE, name + "s", pattern=verdigris(side * 2))
    m.tube([shoulder + (elbow - shoulder) * 0.25, elbow], (6.8, 5.8), BRONZE, name)
    m.ball(elbow, 6.4, PATINA, name + "e")
    m.tube([elbow + (hand - elbow) * 0.12, hand], (6.2, 7.4), BRONZE, name + "l", pattern=verdigris(side))
    along = (hand - elbow) / np.linalg.norm(hand - elbow)
    m.tube([hand - along * 4, hand - along * 2.4], (8.0, 8.0), PATINA, name + "w")
    fist = hand + along * 5
    m.ball(fist, (7.2, 7.8, 7.2), BRONZE, name + "h")
    for i in range(4):
        m.ball(fist + vec(side * -1, -4.8 + i * 3.2, -4), (4.4, 1.9, 3.8), BRONZE, name + "f%d" % i)


def colossus_leg(m, side, hip, knee, foot, name):
    m.tube([hip, knee], (8.6, 7.0), BRONZE, name, pattern=verdigris(side * 3))
    m.tube([knee + vec(0, 0, -2), foot + vec(0, 0, 5)], (7.4, 6.4), BRONZE, name + "l", pattern=verdigris(side))
    m.ball(knee + vec(0, 2, 0), (7.2, 7.2, 6.4), PATINA, name + "k")
    m.block(foot + vec(0, 4, 0), (15, 22, 7), BRONZE, name + "f", taper=0.82)
    m.tube([foot + vec(0, 0, 5), foot + vec(0, 0, 6.5)], (7.8, 7.8), PATINA, name + "a")


def colossus_torso(m, base, turn):
    m.set_place(turn, base)
    m.ball((0, 0, 2), (13.5, 10, 9), BRONZE, "waist")
    m.ball((0, 0, 15), (15, 10.5, 13), BRONZE, "belly", pattern=lambda p, w, a: np.where(
        (np.abs(p[..., 0]) < 0.07) | (np.abs(np.sin(p[..., 2] * 5)) < 0.13), -0.4, 0.0) * (p[..., 1] > 0.3))
    m.ball((0, -1, 27), (21, 12.5, 12), BRONZE, "chest", pattern=verdigris(0.4))
    for side in (-1, 1):
        m.ball((side * 8.5, 6.5, 27), (9, 6.8, 7.6), BRONZE, "pec%d" % side)
    m.tube([(0, 0, 36), (0, 1, 42)], (8.5, 7.2), BRONZE_DEEP, "neck")
    m.ball((0, 0, -1), (14.6, 11.4, 3.6), PATINA, "belt")
    m.ball((0, 11, -1), (4, 2.2, 4), BRONZE, "buckle")
    for i in range(12):
        a = TAU * i / 12
        m.block((np.cos(a) * 14.4, np.sin(a) * 11, -8), (7.4, 2.4, 12), BRONZE if i % 2 else BRONZE_DEEP, "kilt%d" % i,
                turn=rot("z", a - np.pi / 2) @ rot("x", 0.22), tone=0.1)
    m.set_place()


def colossus(t, walking):
    m = Model()
    swing = wave(t) if walking else 0.0
    breath = 0.0 if walking else 0.8 * wave(t)
    drop = 2.0 * abs(np.cos(TAU * t)) if walking else 0.0
    base = vec(1.5 * swing, 0, 44 - drop)
    lean = rot("x", -0.04) @ rot("z", 0.16 * swing)
    colossus_torso(m, base, lean)
    at = lambda *p: base + lean @ vec(*p)
    colossus_head(m, at(0, 3, 50 + breath * 0.6), rot("z", 0.10 * swing + (0 if walking else 0.10 * wave(t, 0.25))))
    for side in (-1, 1):
        fy, fz = step(t, 0.25 if side > 0 else 0.75, 8, 7) if walking else (0, 0)
        foot = vec(side * 12, fy - 1, 3.5 + fz)
        hip = base + vec(side * 8.5, 0, -5)
        colossus_leg(m, side, hip, (hip + foot) / 2 + vec(side * 1, 3.5 + fz * 0.5, 2), foot, "leg%d" % side)
        reach = -fy * 1.1
        shoulder = at(side * 24, 0, 30 + breath)
        elbow = shoulder + vec(side * 7.5, -2 + reach * 0.5, -18)
        colossus_arm(m, side, shoulder, elbow, elbow + vec(side * 0.5, 8 + reach * 0.9, -14 + breath), "arm%d" % side)
    return m


def colossus_dead():
    """The broken statue it leaves: a fallen torso with its limbs snapped off round it."""
    m = Model()
    lie = rot("z", 0.35) @ rot("y", -1.42)
    colossus_torso(m, vec(8, -4, 13), lie)
    colossus_head(m, vec(-43, 14, 9), rot("z", 0.5) @ rot("y", -0.6), dead=True)
    colossus_leg(m, 1, vec(24, 4, 10), vec(38, 9, 10), vec(50, 16, 4), "leg1")
    m.tube([(20, -14, 9), (36, -22, 8)], (8.4, 7), BRONZE, "leg2", pattern=verdigris(2))
    m.ball((37, -22, 8), (4, 6.2, 6.2), BRONZE_DEEP, "leg2end")
    colossus_arm(m, -1, vec(-22, 12, 9), vec(-12, 24, 8), vec(4, 27, 8), "arm1")
    m.tube([(-36, -14, 8), (-50, -8, 7)], (6.6, 7.2), BRONZE, "arm2", pattern=verdigris(1))
    m.ball((-35, -14, 8), (3.4, 5.4, 5.4), BRONZE_DEEP, "arm2end")
    for i, (x, y, s) in enumerate(((22, 24, 3.4), (30, 20, 2.4), (-30, 26, 2.6), (-22, -20, 3), (14, 28, 2), (50, -4, 2.8))):
        m.block((x, y, s / 2), (s * 2, s * 1.6, s * 1.4), PATINA if i % 2 else BRONZE, "bit%d" % i, turn=rot("z", i * 0.9), taper=0.6)
    return m


# ---- forgotten beasts -------------------------------------------------------------------

SPIDER = ramp("140d1e", "2a1c3c", "412c58", "5e4278", "82619c", "ac8cc0")
SPIDER_MARK = ramp("3a0c14", "74161e", "a82428", "d43c34", "f06a4c", "ffa07a")


def spider(t, walking, dead=False):
    m = Model()
    low = 0 if not dead else -13
    bob = 0 if dead else (wave(t * 2 if walking else t) * 0.9)
    body = 27 + low + bob
    m.ball((0, -25, body + 9), (20, 22, 18), SPIDER, "abdomen", pattern=lambda p, w, a: np.where(
        np.sin(p[..., 1] * 11 + np.abs(p[..., 0]) * 4) > 0.8, -0.28, 0.0))
    # a red blaze down the back
    for i, (y, r) in enumerate(((-12, 4.2), (-20, 6), (-29, 5), (-37, 3))):
        k = np.sqrt(max(0.02, 1 - ((y + 25) / 22) ** 2))
        m.ball((0, y, body + 9 + 18 * k - 1.6), (r, 3.6, 3), SPIDER_MARK, "blaze")
    m.ball((0, 5, body), (13, 15, 10.5), SPIDER, "thorax")
    m.ball((0, 19, body - 1), (11, 9.5, 9), SPIDER, "head")
    for side in (-1, 1):
        chew = 0 if dead else 1.4 * wave(t, 0.2)
        m.tube(curve([(side * 5, 26, body - 4), (side * (8 + chew), 33, body - 8), (side * (3 + chew), 35, body - 15)], 10),
               (3.6, 2.8, 0.7), SPIDER_MARK, "fang%d" % side)
        for x, y, z, big in ((3.2, 28, 2.4, 1), (7.4, 25, 3.6, 1), (3, 26, 6.4, 0), (9.6, 21, 1.6, 0)):
            rows = ("aab", "abb") if big else ("a",)
            m.mark((side * x, y, body + z - 1), rows, {"a": "5a3d74" if dead else "ffd84a", "b": "2a1c3c" if dead else "ff5a2a"},
                   facing=(side * (0.2 if x < 6 else 0.8), 0.8, 0.3), slack=5)
        for i in range(4):
            spread = (0.95, 0.35, -0.30, -0.95)[i]
            fy, fz = step(t, (i * 0.25 + (0.5 if side > 0 else 0)) % 1, 5, 6) if walking else (0, 0)
            hip = vec(side * 10, 12 - i * 6, body)
            # the front pair reaches past the head, so the face shows from the side
            far = vec(side * (47 - 7 * abs(spread)), 5 + spread * (40 if i == 0 else 32) + fy, 2 + fz)
            if dead:  # curled inwards over the body
                far = vec(side * (13 + 3 * i), 10 + spread * 20, body + 18 + 3 * (i % 2))
                knee = vec(side * (34 - 3 * abs(spread)), 6 + spread * 28, body + 15)
            else:
                knee = hip + (far - hip) * 0.50 + vec(side * 3, 0, 27 + (0.8 * wave(t, i * 0.2) if not walking else 0) + fz * 0.4)
            shin = knee + (far - knee) * 0.45 + vec(side * 5, spread * 3, 3 if not dead else 5)
            name = "leg%d%d" % (side, i)
            bands = lambda p, w, a: np.where((a * 4) % 1 < 0.22, -0.4, 0.0)
            m.tube(curve([hip, knee, shin, far], 20), (4.4, 3.4, 3.0, 1.0), SPIDER, name, pattern=bands)
            m.ball(knee, 3.9, SPIDER_MARK, name)
    return m


SHELL = ramp("33200f", "6a4420", "95682e", "bd9044", "dcb868", "f4dc9c")
FLESH = ramp("10292e", "1f4d52", "2f7070", "46968c", "70bca4", "a6dec0")
EYE = ramp("4a3a40", "a89a98", "d0c6bc", "ece6d8", "fbf8ee", "ffffff")


def blob(t, walking, dead=False):
    m = Model()
    squash = 0 if dead else (1.6 * wave(t) if walking else 0.9 * wave(t))
    top = 0 if not dead else -9
    # the shell: whorls stacked and shrinking towards a leaning point
    if dead:
        tip = rot("y", 0.5)
        m.set_place(tip, vec(-7, 0, 14) - tip @ vec(0, 0, 14))
    for i in range(6):
        k = i / 5
        r = 34 * (1 - k) ** 0.85 + 5
        m.ball((2.5 * np.sin(i * 1.3) * k, -9 - 10 * k, 24 + top + squash + 43 * k), (r, r * 0.92, 13 - 5 * k), SHELL, "whorl%d" % i,
               pattern=lambda p, w, a: np.where(np.sin(np.arctan2(p[..., 1], p[..., 0]) * 9) > 0.8, -0.28, 0.0))
    for i in range(9):
        a = TAU * i / 9 + 0.35
        root = vec(np.cos(a) * 31, -9 + np.sin(a) * 28, 27 + top + squash)
        m.tube([root, root + vec(np.cos(a) * 9, np.sin(a) * 8, 8)], (3.6, 0.7), IVORY, "horn%d" % i)
    m.set_place()
    m.ball((0, 2, 10), (38 - squash, 32, 11 + squash * 0.7), FLESH, "foot", pattern=lambda p, w, a: np.where(
        np.sin(w[..., 0] * 0.8) * np.sin(w[..., 1] * 0.8) > 0.72, 0.3, 0.0))
    m.ball((0, 22, 19 + squash * 0.6 + top * 0.8), (19, 14, 15), FLESH, "hood")
    if dead:
        m.tube(curve([(-12, 34, 12), (0, 37, 10), (12, 34, 12)], 10), (2.2, 2.4, 2.2), FLESH, "lid")
    else:
        look = 2.0 * wave(t, 0.1)
        m.ball((0, 29, 21 + squash * 0.6), (12, 9, 11), EYE, "eye")
        m.ball((look, 33.5, 20.5 + squash * 0.6), (7, 5.2, 7), SPIDER_MARK, "iris")
        m.ball((look, 36.5, 20.5 + squash * 0.6), (2.6, 3.4, 5.2), DARK_CLAW, "pupil")
        m.mark((look - 3, 38, 25 + squash * 0.6), ("ww", "ww"), {"w": "ffffff"}, facing=(0, 1, 0), slack=8)
    for i in range(8):
        a = np.radians((-28, 2, 32, 62, 118, 148, 178, 208)[i])
        root = vec(np.cos(a) * 28, 5 + np.sin(a) * 24, 9)
        curl = wave(t, i * 0.31)
        reach = 21 + (4 * wave(t, i * 0.5) if walking else 1.5 * curl)
        if i in (3, 4):
            reach *= 0.62
        out = vec(np.cos(a), np.sin(a), 0)
        side = vec(-np.sin(a), np.cos(a), 0)
        if dead:
            pts = [root, root + out * 10 + side * 3 + vec(0, 0, -5), root + out * 19 - side * 4 + vec(0, 0, -6)]
        else:
            pts = [root, root + out * reach * 0.55 + vec(0, 0, 2), root + out * reach + side * 4 * curl + vec(0, 0, 9 + 3 * curl),
                   root + out * (reach - 4) + side * (4 + 4 * curl) + vec(0, 0, 18 + 3 * curl)]
        m.tube(curve(pts, 18), (7.0, 5.2, 3.6, 1.6), FLESH, "arm%d" % i,
               pattern=lambda p, w, a: np.where((a * 9) % 1 < 0.28, 0.32, 0.0))
    return m


HIDE = ramp("1c1a20", "37333c", "524c56", "706974", "938b94", "b8b0b4")
RAW = ramp("2c0a10", "5c141c", "8a2428", "b03c38", "cc5e50", "e48a74")


def brute(t, walking, dead=False):
    """Eyeless, with its ribs outside its hide: a great maw on long knuckled arms."""
    m = Model()
    heave = 0 if dead else wave(t) * (1.0 if walking else 1.4)
    down = -17 if dead else 0
    heave += down
    m.ball((0, -20, 34 + heave * 0.5), (15, 17, 14), HIDE, "hips")
    m.ball((0, 2, 47 + heave), (23, 21, 20), HIDE, "body")
    m.ball((0, 6, 38 + heave), (16, 17, 15), RAW, "gut", pattern=lambda p, w, a: np.where(np.sin(w[..., 2] * 1.3) > 0.6, -0.25, 0.0))
    for side in (-1, 1):
        for i in range(5):
            y = 14 - i * 7.5
            r = 1 - 0.05 * i
            z = 47 + heave - i * 1.5
            m.tube(curve([(side * 2, y - 3, z + 20 * r), (side * 17 * r, y - 1, z + 13 * r), (side * 25 * r, y + 1, z - 1),
                          (side * 18 * r, y + 4, z - 14 * r)], 14), (2.4, 2.5, 2.1, 0.8), IVORY, "rib%d%d" % (side, i))
    for i in range(7):
        y = 18 - i * 7.5
        z = 66 + heave - max(0, i - 2) * 4.2
        m.tube([(0, y, z), (0, y - 3, z + 8 - i * 0.5)], (3.0, 0.6), IVORY, "spine%d" % i)
    head = vec(0, 27, 44 + heave * 1.3)
    if dead:
        head = vec(3, 34, 17)
    gape = 0.30 + (0.0 if dead else 0.16 * wave(t, 0.15))
    m.ball(head + vec(0, 1, 6), (13, 14, 9), HIDE, "head")
    m.ball(head + vec(0, 2, -2), (10.5, 12, 7), RAW, "maw", pattern=lambda p, w, a: -0.45)
    jaw = head + vec(0, 2, -9 - gape * (0 if dead else 9))
    m.ball(jaw, (12, 13.5, 5), HIDE, "jaw")
    for i in range(9):
        a = np.radians(8 + i * 20.5)
        rim = vec(np.cos(a) * 11, 3 + np.sin(a) * 11.5, 0)
        long = 7.5 if i in (2, 6) else 5
        m.tube([head + rim + vec(0, 0, 1), head + rim * vec(0.95, 0.97, 1) + vec(0, 0, 1 - long)], (1.7, 0.5), IVORY, "teeth%d" % i)
        if i % 2:
            m.tube([jaw + rim + vec(0, 0, 3), jaw + rim * vec(0.95, 0.97, 1) + vec(0, 0, 9)], (1.7, 0.5), IVORY, "lowteeth%d" % i)
    if dead:
        m.tube(curve([head + vec(2, 10, -3), head + vec(5, 19, -11), head + vec(11, 24, -14)], 10), (3.6, 3.2, 2.2), RAW, "tongue")
    for side in (-1, 1):
        m.tube(curve([head + vec(side * 9, -2, 11), head + vec(side * 22, 0, 16), head + vec(side * 27, 9, 25), head + vec(side * 20, 14, 33)], 16),
               (4.6, 3.8, 2.6, 0.7), IVORY, "horn%d" % side, pattern=lambda p, w, a: np.where((a * 8) % 1 < 0.25, -0.35, 0.0))
        m.mark(head + vec(side * 2.6, 15, 8), ("k", "k"), {"k": "1c1a20"}, facing=(0, 1, 0), slack=5)
        fy, fz = step(t, 0.0 if side > 0 else 0.5, 7, 7) if walking else (0, 0)
        shoulder = vec(side * 23, 9, 53 + heave)
        hand = vec(side * 32, 17 + fy, 6 + fz)
        elbow = vec(side * 40, 3 + fy * 0.4, 31 + fz * 0.6)
        if dead:
            hand, elbow = vec(side * 45 - 4, 30, 6), vec(side * 44, 8, 17)
        m.tube(curve([shoulder, elbow, hand], 16), (11, 7.4, 6.6), HIDE, "arm%d" % side)
        m.ball(hand + vec(0, 2, 0), (8, 7.5, 6), HIDE, "arm%d" % side)
        for k in (-1, 0, 1):
            base = hand + vec(k * 4.6, 7, -1)
            m.tube(curve([base, base + vec(k, 5, 0.5), base + vec(k, 8, -4)], 6), (2.4, 1.8, 0.6), IVORY, "claw%d%d" % (side, k))
        by, bz = step(t, 0.5 if side > 0 else 0.0, 5, 5) if walking else (0, 0)
        toe = vec(side * (36 if dead else 15), -20 + by, 4 + bz)
        m.tube(curve([(side * 11, -22, 30 + down), (side * (28 if dead else 18), -14 + by * 0.5, 17 + bz * 0.5 + down * 0.3), toe], 10), (9, 7, 5), HIDE, "leg%d" % side)
        m.ball(toe + vec(0, 4, -0.6), (6, 7.5, 3.6), HIDE, "leg%d" % side)
        for k in (-1, 0, 1):
            m.tube([toe + vec(k * 3.6, 10, -1.6), toe + vec(k * 4, 14, -2.6)], (1.5, 0.6), IVORY, "toe%d" % side)
    return m


# ---- the file -----------------------------------------------------------------------------

# name: (living model, dead model, how far forward its middle sits, idle delay, walking delay)
BEASTS = {
    "hydra": (hydra, hydra_dead, 1, 2.5, 1.5),
    "roc": (roc, roc_dead, -4, 3, 1),
    "colossus": (colossus, colossus_dead, 2, 4, 2),
    "forgotten_spider": (spider, lambda: spider(0, False, True), 2, 2.5, 1),
    "forgotten_blob": (blob, lambda: blob(0, False, True), 2, 3, 2),
    "forgotten_brute": (brute, lambda: brute(0, False, True), 2, 3, 1.5),
}


def frame(model, facing, centre):
    image = render(model, facing, SIZE, FOOT, centre)
    box = image.getbbox()
    if box[0] < 1 or box[1] < 1 or box[2] > SIZE[0] - 1 or box[3] > SIZE[1] - 1:
        image.info["cut"] = box
    return image


def draw(job):
    """All of one beast's states: (name, walking, delay, frames), and any frame cut off."""
    name, frames = job
    alive, dead, centre, idle_delay, walk_delay = BEASTS[name]
    states, cut = [], []

    def add(model, facing, middle, *where):
        image = frame(model, facing, middle)
        if "cut" in image.info:
            cut.append((name, *where, facing, image.info["cut"]))
        return image

    for walking, delay in ((False, idle_delay), (True, walk_delay)):
        pictures = []
        for i in range(frames):
            model = alive(i / frames, walking)
            pictures += [add(model, facing, centre, "walk" if walking else "idle", i) for facing in DIRS]
        states.append((name, walking, delay, pictures))
    # the dead picture sits a little further up its frame, as it lies towards the viewer
    states.append((name + "_dead", False, None, [add(dead(), SOUTH, 14, "dead", 0)]))
    return states, cut


def build(names, frames=FRAMES):
    sheet, cut = dmi.Dmi(*SIZE), []
    with multiprocessing.Pool() as pool:
        for states, missing in pool.map(draw, [(name, frames) for name in names], chunksize=1):
            cut += missing
            for name, walking, delay, pictures in states:
                state = sheet.state(name, dirs=1 if delay is None else 4, movement=walking)
                state.frames = pictures
                if delay is not None:
                    state.delays = [delay] * frames
    return sheet, cut


def preview(sheet, path, zoom=2):
    """The first idle and a walking frame of each beast from every side, and it dead."""
    names = [s.name for s in sheet.states if s.name.endswith("_dead")]
    out = Image.new("RGBA", (SIZE[0] * 9, SIZE[1] * len(names)), (98, 104, 92, 255))
    for row, dead_name in enumerate(names):
        idle, walk = (s for s in sheet.states if s.name == dead_name[:-5])
        pictures = idle.frames[:4] + walk.frames[4:8] + sheet.get_state(dead_name).frames
        for col, image in enumerate(pictures):
            out.alpha_composite(image, (col * SIZE[0], row * SIZE[1]))
    out.resize((out.width * zoom, out.height * zoom), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", nargs="*", choices=list(BEASTS), help="draw these alone, for a preview")
    parser.add_argument("--preview", help="also save a picture of every beast here")
    parser.add_argument("--no-write", action="store_true", help="leave the .dmi alone")
    args = parser.parse_args()
    sheet, cut = build(args.only or list(BEASTS), 2 if args.no_write else FRAMES)
    if args.preview:
        preview(sheet, args.preview)
    for entry in cut:
        print("cut off at the edge:", *entry)
    if cut:
        return 1
    if not args.no_write and not args.only:
        sheet.to_file(OUTPUT)
        print("wrote", os.path.normpath(OUTPUT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
