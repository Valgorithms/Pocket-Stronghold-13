"""How the horned forgotten beast moves: a skeleton on four legs, its joints' limits and its gait, and checks on all of them.

Lengths are pixels of its picture and angles degrees. A place is (ahead, right, up) from the ground under the middle of it.

What the numbers rest on:
- The game moves it a tile in 0.3 seconds. Beside a dwarf of 32 pixels that is fast for its legs (speed^2 / (gravity x leg) is
  about 1.5), and at that pace elephants take strides of two to three times the height of their hips. So it goes three tiles in
  a stride, and has each foot down for a little less than half of the time.
- It never leaves the ground: its feet land one after another, as an elephant's do however fast it goes.
- It is built as a gorilla is, with long arms and short legs, and walks on its fists. Apes mostly set down the left hand
  soon after the right foot. So its shoulders turn against its hips.
- Its hands are down a little longer than its feet, and its hips and shoulders go up and down by 4 to 9 parts in a hundred
  of their height.
- A heavy foot swings low, and an elephant's wrist folds by more than 80 degrees to clear the ground.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from beasts.bones import bend, find_faults, keys, plus, report, smooth, stretch, swing, turn, turned  # noqa: E402

THIGH, SHIN, UPPER_ARM, FOREARM = 18.0, 16.5, 25.0, 24.0
HIPS_AT, HIPS_UP, HIP_ASIDE, FOOT_ASIDE = -24.0, 37.0, 15.0, 17.0
CHEST_LONG, CHEST_HIGH, SHOULDER_ASIDE, HAND_ASIDE = 40.0, 16.0, 32.0, 39.0  # From the hips to the shoulders.
NECK_LONG, NECK_HIGH = 46.0, 16.0
# A foot and a hand: how high the ankle or the wrist is, how far behind it the heel is, and how far ahead what it leaves over.
SOLES = {"leg": (6.0, 5.0, 9.0), "arm": (8.0, 5.0, 8.0)}

# How far each joint turns at most. A person's, from clinical tables of the range of motion, but the wrist folds as far back as an elephant's.
LIMITS = {
    "hip": (-20, 120), "knee": (0, 135), "ankle": (-50, 45),
    "shoulder": (-50, 180), "shoulder_out": (-30, 160), "elbow": (0, 145), "wrist": (-85, 70),
    "waist_turn": (-30, 30), "waist_lean": (-30, 60), "neck_turn": (-70, 70), "neck_nod": (-45, 45), "jaw": (0, 50),
}

# One entry for each movement, as in gait.py. duty is a foot's, and arm_duty a hand's. late is how much of the cycle after
# the foot of its side a hand lands. lean is how far the chest goes down.
GAITS = {
    "stand": {"time": 24, "pictures": 8, "stride": 0, "cadence": 0, "duty": 1.0, "lean": 0.0},
    "walk": {"time": 9, "tile": 3, "pictures": 18, "stride": 96, "cadence": 800 / 3, "duty": 0.42, "arm_duty": 0.43, "late": 0.62, "lean": -1.0},
    "attack": {"time": 9, "pictures": 18, "stride": 0, "cadence": 0, "duty": 1.0, "lean": -5.0},
    "idle": {"time": 30, "pictures": 20, "stride": 0, "cadence": 0, "duty": 1.0, "lean": 0.0},
}
HIPS_TURN, CHEST_TURN, HIPS_DROP, CHEST_DROP = 5.0, 4.0, 2.5, 2.0
SWAY, BOB, CHEST_BOB = 1.2, 1.2, 1.6


def foot_down(p, limb):
    """A foot or a hand on the ground at p of its cycle: its ankle or wrist, and how far its toes point up. It lands on its heel,
    stands flat, and leaves over its toes or its knuckles, and whichever of them it rests on stays where it is."""
    gait = GAITS["walk"]
    duty = gait["duty"] if limb == "leg" else gait["arm_duty"]
    up, heel, ball = SOLES[limb]
    middle = gait["stride"] * (duty / 2 - p) + (-3.5 if limb == "leg" else 2)
    if p < 0.08:
        pitch, pivot = 9 * (1 - smooth(p / 0.08)), -heel
    else:
        pitch, pivot = -(46 if limb == "leg" else 17) * max(0.0, (p - 0.16) / (duty - 0.16)) ** 1.7, ball
    a, _, u = turn((-pivot, 0, up), "right", pitch)
    return middle + pivot + a, u, pitch


def trunk(t, doing):
    """The middle of its hips, how they turn and drop, how its chest does, and how far that leans down."""
    if doing == "walk":
        gait = GAITS["walk"]
        foot, hand = gait["duty"] / 2, gait["late"] + gait["arm_duty"] / 2  # The right ones are under it then.
        lean = gait["lean"] - math.degrees(CHEST_BOB / CHEST_LONG) * math.cos(2 * math.tau * (t - hand))
        return ((HIPS_AT, SWAY * math.cos(math.tau * (t - foot)), HIPS_UP - 1.5 + BOB * math.cos(2 * math.tau * (t - foot))),
                -HIPS_TURN * math.cos(math.tau * t), HIPS_DROP * math.cos(math.tau * (t - foot)),
                -CHEST_TURN * math.cos(math.tau * (t - gait["late"])), CHEST_DROP * math.cos(math.tau * (t - hand)), lean)
    if doing == "attack":
        # It rears a little, leans on its left hand and comes down with the blow.
        back = keys(((0, 0), (0.34, 1), (0.42, 1), (0.6, -0.5), (0.7, -0.5), (1, 0)), t)
        return ((HIPS_AT - 6 * back, -2 * abs(back), HIPS_UP - 1.5 * abs(back)), 2 * back, 0, 9 * back, 5 * back, GAITS["attack"]["lean"] * back)
    if doing == "idle":
        over = keys(((0, 0), (0.25, 1), (0.75, 1), (1, 0)), t)
        return (HIPS_AT - 1.5 * over, 0, HIPS_UP - 0.5 * over), 0, 0, 0, 0, -3 * over
    return (HIPS_AT, 0, HIPS_UP + 0.2 * math.sin(math.tau * t)), 0, 0, 0, 0, 0.5 * math.sin(math.tau * (t - 0.05))


def roots(t, doing, side):
    """Where the hip and the shoulder of a side are, and how the hips and the chest are turned."""
    middle, yaw, roll, chest_yaw, chest_roll, lean = trunk(t, doing)
    hip_turns = (("ahead", roll), ("up", yaw))
    chest_turns = (("ahead", chest_roll), ("right", -lean), ("up", chest_yaw))
    return (plus(middle, turned((0, side * HIP_ASIDE, 0), hip_turns)),
            plus(middle, turned((CHEST_LONG, side * SHOULDER_ASIDE, CHEST_HIGH), chest_turns)), hip_turns, chest_turns)


def held(limb, side, ahead, up, t, doing):
    """The angles of a limb whose ankle or wrist is at that place."""
    root = roots(t, doing, side)[0 if limb == "leg" else 1]
    if limb == "leg":
        return bend(ahead - root[0], root[2] - up, THIGH, SHIN)
    shoulder, elbow = bend(root[0] - ahead, root[2] - up, UPPER_ARM, FOREARM)
    return -shoulder, elbow


def step(t, limb, side):
    """A limb as it walks: its two angles, how far its toes point up, and whether it is down."""
    gait = GAITS["walk"]
    first = (0 if limb == "leg" else gait["late"]) + (0 if side > 0 else 0.5)
    duty = gait["duty"] if limb == "leg" else gait["arm_duty"]
    under = HIPS_AT if limb == "leg" else HIPS_AT + CHEST_LONG
    p = (t - first) % 1

    def down(at):
        at = at - 1 if at >= 1 else at
        ahead, up, _ = foot_down(at, limb)
        return held(limb, side, under + ahead, up, at + first, "walk")

    if p <= duty:
        return (*down(p), foot_down(p, limb)[2], True)
    pitch = foot_down(duty, limb)[2]
    x = (p - duty) / (1 - duty)
    if limb == "leg":
        return (*swing(p, duty, down, (20, 54)), keys(((0, pitch), (0.6, -18), (1, 9)), x), False)
    shoulder, elbow = swing(p, duty, down, (18, 52))
    # The hand hangs from the wrist, folded back, and opens to land.
    return shoulder, elbow, shoulder + elbow + keys(((0, pitch - sum(down(duty))), (0.4, -74), (1, 9 - sum(down(1.0)))), x), False


def pose(t, doing):
    """Its joints' places and angles at t, from 0 to 1 through a movement."""
    middle, yaw, roll, chest_yaw, chest_roll, lean = trunk(t, doing)
    _, _, hip_turns, chest_turns = roots(t, doing, 1)
    # The head keeps looking where it goes: the neck takes back what the chest turns and leans.
    turn_to, nod, tilt, jaw = 0.12 * chest_yaw, 0.15 * lean, 0, 31.0
    if doing == "walk":
        jaw += 1.5 * math.cos(2 * math.tau * (t - 0.1))
    elif doing == "attack":
        jaw += keys(((0, 0), (0.32, 14), (0.62, 14), (1, 0)), t)
        nod += keys(((0, 0), (0.36, -3), (0.44, -3), (0.62, 5), (0.74, 5), (1, 0)), t)
    elif doing == "idle":
        # It yawns, and shakes its head as it closes its jaws.
        jaw += keys(((0, 0), (0.28, 17), (0.5, 17), (0.68, 0), (1, 0)), t)
        nod += keys(((0, 0), (0.3, -8), (0.5, -8), (0.66, 0), (1, 0)), t)
        shake = keys(((0, 0), (0.52, 0), (0.6, 1), (0.7, -1), (0.8, 0.8), (0.88, -0.4), (0.95, 0), (1, 0)), t)
        turn_to, tilt = 11 * shake, 3 * shake
    else:
        jaw += 1.2 * math.sin(math.tau * (t - 0.15))
    head_turns = (("ahead", tilt), ("right", -nod), ("up", turn_to))
    neck = plus(middle, turned((NECK_LONG, 0, NECK_HIGH), chest_turns))
    if doing == "walk":  # It keeps its head less unsteady than its shoulders are.
        still = (HIPS_AT + NECK_LONG, 0, HIPS_UP - 2.5 + NECK_HIGH)
        neck = tuple(a + 0.4 * (b - a) for a, b in zip(still, neck))
    out = {"hips": middle, "hip_turns": hip_turns, "chest_turns": chest_turns, "neck": neck, "head_turns": head_turns, "jaw": jaw, "legs": {},
           "angles": {"waist_turn": chest_yaw - yaw, "waist_lean": lean, "neck_turn": turn_to - chest_yaw, "neck_nod": nod - lean, "jaw": jaw}}
    for limb in ("leg", "arm"):
        upper, lower = (THIGH, SHIN) if limb == "leg" else (UPPER_ARM, FOREARM)
        for side in (1, -1):
            root = roots(t, doing, side)[0 if limb == "leg" else 1]
            aside, outward = side * (FOOT_ASIDE if limb == "leg" else HAND_ASIDE), 0
            if doing == "walk":
                first, second, pitch, down = step(t, limb, side)
            else:
                stands = HIPS_AT - 1 if limb == "leg" else HIPS_AT + CHEST_LONG
                first, second = held(limb, side, stands, SOLES[limb][0], t, doing)
                pitch, down = 0, True
                if doing == "attack" and limb == "arm" and side > 0:
                    first, second = held(limb, side, stands, SOLES[limb][0], 0, "stand")
                    # The shoulder leads the blow, the elbow opens after it, and the hand comes last.
                    def at(marks, late=0.0):
                        return keys(tuple((m if m in (0, 1) else m + late, value) for m, value in marks), t)
                    part = at(((0, 0), (0.12, 1), (0.8, 1), (1, 0)))
                    first += part * at(((0, 0), (0.36, 84), (0.43, 84), (0.6, 42), (0.68, 42), (1, 0)))
                    second += part * at(((0, 0), (0.36, 24), (0.43, 24), (0.6, -6), (0.68, -6), (0.84, 16), (1, 0)), 0.05)
                    pitch = part * (first + second + at(((0, -20), (0.36, -34), (0.43, -34), (0.6, -40), (0.68, -40), (1, -20)), 0.06))
                    outward = at(((0, 0), (0.36, 4), (0.43, 4), (0.58, -14), (0.68, -10), (1, 0)))
                    down = t in (0, 1)
            if limb == "leg":
                ahead, below = stretch(first, second, upper, lower)
                part = upper * math.cos(math.radians(first)) / below
            else:
                ahead, below = stretch(first, -second, upper, lower)
                part = upper * math.cos(math.radians(first)) / (upper + lower)
            swung = math.radians(outward)
            end = (root[0] + ahead, aside + side * abs(below) * math.sin(swung), root[2] - below * math.cos(swung))
            joint = (root[0] + upper * math.sin(math.radians(first)), root[1] + (end[1] - root[1]) * part + side * (3 if limb == "arm" else 1),
                     root[2] - upper * math.cos(math.radians(first)))
            out["legs"][limb, side] = {"root": root, "joint": joint, "ankle": end, "pitch": pitch, "down": down, "sole": SOLES[limb],
                                      "rest": (HIPS_AT if limb == "leg" else HIPS_AT + CHEST_LONG, side * (FOOT_ASIDE if limb == "leg" else HAND_ASIDE), 0)}
            if limb == "leg":
                out["angles"].update({("hip", side): first, ("knee", side): second, ("ankle", side): pitch - (first - second)})
            else:
                out["angles"].update({("shoulder", side): first, ("elbow", side): second, ("shoulder_out", side): outward + 9,
                                      ("wrist", side): pitch - (first + second)})
    return out


def resting(foot):
    """Where the heel and the ball of a foot are, or the same of a hand."""
    up, heel, ball = foot["sole"]
    return [plus(foot["ankle"], turn((ahead, 0, -up), "right", foot["pitch"])) for ahead in (-heel, ball)]


def faults(doing):
    return find_faults(doing, GAITS[doing], pose, LIMITS, resting)


if __name__ == "__main__":
    report(GAITS, pose, faults)
