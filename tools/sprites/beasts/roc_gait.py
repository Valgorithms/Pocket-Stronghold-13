"""How the roc flies: a skeleton of body, neck, two wings of three bones each and two legs, its joints' limits and its wingbeats.

What the numbers rest on:
- Birds beat their wings about 0.88 x sqrt(mass) / wing area times a second (https://pmc.ncbi.nlm.nih.gov/articles/PMC11152310).
  A bird of 150 kilograms on 10 square metres of wing would do that once a second. The roc hovers a little slower than
  that and chases faster, which is a choice.
- A pigeon's arm swings from 65 degrees above the level to 17 below it, and its hand from 68 above to 81 below. The way down and
  the way up take about the same time (https://pmc.ncbi.nlm.nih.gov/articles/PMC12068018).
- On the way up the elbow and the wrist fold, by about 90 degrees when a bird climbs steeply, most near the middle of that way,
  and the wrist later than the elbow. The body stands 53 degrees steep then (chukars, https://pmc.ncbi.nlm.nih.gov/articles/PMC3655074).
- How far its wings fold as it hovers and chases, its lean in the chase, the joints' limits and the blow are choices.

Lengths are pixels of the picture and angles degrees. A place is (ahead, right, up) from the ground under the middle of it.
A bone of a wing has two angles: how far it is raised, and how far back it points from straight out.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from beasts.bones import find_faults, keys, plus, report, turned  # noqa: E402

ARM, FOREARM, HAND = 19.0, 23.0, 15.0  # The bones of a wing.
SHOULDER, HIP, NECK_ROOT, TAIL_ROOT = (11.0, 6.0, 5.0), (-7.0, 5.0, -5.0), (15.0, 0.0, 3.0), (-19.0, 0.0, 0.0)
THIGH, SHANK = 12.0, 13.0
NECK = 11.0
LIMITS = {
    "pitch": (-10, 85), "arm_up": (-75, 85), "hand_up": (-90, 90), "arm_back": (-5, 85), "elbow": (0, 135), "wrist": (0, 160),
    "hip": (-60, 100), "knee": (0, 130), "head_turn": (-60, 60), "head_nod": (-40, 60), "neck": (-20, 100), "beak": (0, 35),
}
GAITS = {
    "stand": {"time": 12, "pictures": 24, "stride": 0},
    "walk": {"time": 8, "tile": 2, "pictures": 16, "stride": 0},
    "attack": {"time": 10, "pictures": 20, "stride": 0},
    "idle": {"time": 24, "pictures": 48, "stride": 0},
}
HOVER = {"pitch": 44.0, "up": 47.0, "ahead": 0.0, "hip": 62.0, "knee": 30.0, "neck": 58.0, "nod": 8.0, "turn": 0.0, "beak": 0.0, "fan": 1.0}
CHASE = {"pitch": 16.0, "up": 52.0, "ahead": 0.0, "hip": -34.0, "knee": 22.0, "neck": 24.0, "nod": 4.0, "turn": 0.0, "beak": 0.0, "fan": 0.55}


def beat(t, middle, wide, late=0.07):
    """A wing at t of its beat, which begins at the top: how far the arm and the hand are raised, and how far each joint folds."""
    arm = middle + wide * math.cos(math.tau * t)
    hand = middle - 8 + 1.35 * wide * math.cos(math.tau * (t - late))

    def folding(at):
        return ((1 + math.cos(math.tau * (t - at))) / 2) ** 2

    return arm, hand, folding(0.72), folding(0.76)


def wing(arm_up, hand_up, elbow, wrist):
    """The angles of a wing whose joints are folded that much, from 0 for stretched out to 1."""
    back = 14 + 34 * elbow
    return {"arm_up": arm_up, "hand_up": hand_up, "arm_back": back, "elbow": 26 + 62 * elbow, "wrist": 26 + 72 * wrist}


def state(t, doing):
    """How it holds itself: its body as in HOVER, and its wings."""
    now = dict(HOVER)
    if doing == "walk":
        now = dict(CHASE)
        # The body rises as the wings press down, and sinks as they go up. The head stays where it is.
        now["up"] += 2.5 * -math.cos(math.tau * (t - 0.08))
        now["pitch"] += 3 * math.cos(math.tau * (t - 0.2))
        return now, wing(*beat(t, 22, 41))
    if doing in ("stand", "idle"):
        beats = t if doing == "stand" else 2 * t
        now["up"] += 2 * -math.cos(math.tau * (beats - 0.08))
        now["pitch"] += 2 * math.cos(math.tau * (beats - 0.2))
        now["hip"] += 3 * math.cos(math.tau * (beats - 0.35))
        if doing == "idle":
            now["turn"] = 42 * keys(((0, 0), (0.16, 1), (0.4, 1), (0.6, -1), (0.84, -1), (1, 0)), t)
            now["nod"] += 10 * keys(((0, 0), (0.2, 1), (0.4, 1), (0.52, 0), (0.64, 1), (0.84, 1), (1, 0)), t)
            now["knee"] += 24 * keys(((0, 0), (0.3, 1), (0.5, 0), (1, 0)), t)
        return now, wing(*beat(beats, 34, 30))
    if doing == "attack":
        # It throws itself back with its wings high and its feet drawn up, and comes down on what it strikes, feet first.
        back = keys(((0, 0), (0.34, 1), (0.42, 1), (0.6, 0), (1, 0)), t)
        on = keys(((0, 0), (0.4, 0), (0.58, 1), (0.68, 1), (1, 0)), t)
        still = beat(0, 34, 30)
        now.update(up=HOVER["up"] + 2 * -math.cos(-math.tau * 0.08) + 5 * back - 13 * on, ahead=-6 * back + 13 * on,
                   pitch=HOVER["pitch"] + 2 * math.cos(math.tau * 0.2) + 16 * back + 8 * on,
                   hip=HOVER["hip"] + 3 * math.cos(math.tau * 0.35) - 22 * back + 14 * on, knee=HOVER["knee"] + 62 * back - 22 * on,
                   neck=HOVER["neck"] + 14 * back - 26 * on, nod=HOVER["nod"] + 12 * on, beak=30 * keys(((0, 0), (0.3, 1), (0.66, 1), (0.8, 0), (1, 0)), t))
        return now, wing(still[0] + 6 * back - 58 * on, still[1] + 10 * back - 84 * on, still[2] + 0.12 * on, still[3] + 0.1 * on)
    if doing == "asleep":
        breath = 0.5 + 0.5 * math.sin(math.tau * t)
        now.update(up=25.0 + 0.8 * breath, pitch=34.0, hip=70.0, knee=126.0, neck=70.0, nod=30.0, fan=0.35)
        return now, {"arm_up": -68.0, "hand_up": -60.0, "arm_back": 82.0, "elbow": 132.0, "wrist": 136.0}
    if doing == "dead":
        now.update(up=9.0, pitch=0.0, hip=20.0, knee=84.0, neck=0.0, nod=-6.0, beak=22.0, fan=0.8)
        return now, {"arm_up": 4.0, "hand_up": 0.0, "arm_back": 6.0, "elbow": 26.0, "wrist": 34.0}
    raise ValueError(doing)


def bone(side, long, raised, back):
    """Where a bone of a wing ends, from where it begins, for a body that lies level."""
    a, b = math.radians(raised), math.radians(back)
    return -long * math.sin(b), side * long * math.cos(b) * math.cos(a), long * math.cos(b) * math.sin(a)


def pose(t, doing):
    """Its joints' places and angles at t, from 0 to 1 through a movement."""
    now, held = state(t, doing)
    middle = (now["ahead"], 0, now["up"])
    turns = (("right", now["pitch"]),)

    def body(place):
        return plus(middle, turned(place, turns))

    wings, legs = {}, {}
    for side in (1, -1):
        def out(long, raised, back, side=side):
            return turned(bone(side, long, raised, back), turns)

        shoulder = body((SHOULDER[0], side * SHOULDER[1], SHOULDER[2]))
        fore_back = held["arm_back"] - held["elbow"]
        hand_back = fore_back + held["wrist"]
        elbow = plus(shoulder, out(ARM, held["arm_up"], held["arm_back"]))
        wrist = plus(elbow, out(FOREARM, held["arm_up"] * 0.9 + held["hand_up"] * 0.1, fore_back))
        tip = plus(wrist, out(HAND, held["hand_up"], hand_back))
        wings[side] = {"shoulder": shoulder, "elbow": elbow, "wrist": wrist, "tip": tip, "out": out, "hand_back": hand_back,
                       "arm_up": held["arm_up"], "hand_up": held["hand_up"]}
        hip = body((HIP[0], side * HIP[1], HIP[2]))
        knee = plus(hip, turned((0, side * 1.5, -THIGH), (("right", now["hip"]),)))
        lower = now["hip"] - now["knee"]
        ankle = plus(knee, turned((0, side * 1.0, -SHANK), (("right", lower),)))
        legs[side] = {"hip": hip, "knee": knee, "ankle": ankle, "lies": lower}
    neck = body(NECK_ROOT)
    head = plus(neck, turned((NECK, 0, 0), (("right", now["neck"]), ("up", now["turn"] * 0.3))))
    if doing in ("stand", "walk", "idle"):
        head = (head[0], head[1], head[2] - 0.7 * (now["up"] - (CHASE if doing == "walk" else HOVER)["up"]))
    return {"middle": middle, "turns": turns, "wings": wings, "claws": legs, "neck": neck, "head": head,
            "head_turns": (("right", -now["nod"]), ("up", now["turn"])), "beak": now["beak"], "fan": now["fan"], "legs": {},
            "angles": {"pitch": now["pitch"], "hip": now["hip"], "knee": now["knee"], "neck": now["neck"], "head_nod": now["nod"],
                       "head_turn": now["turn"], "beak": now["beak"], **held}}


def lowest(body):
    """How far above the ground its feet and the tips of its long feathers are."""
    return min([foot["ankle"][2] - 6 for foot in body["claws"].values()]
               + [wing["wrist"][2] + wing["out"](46, wing["hand_up"], wing["hand_back"])[2] for wing in body["wings"].values()])


def faults(doing):
    found = find_faults(doing, GAITS[doing], pose, LIMITS, None)
    low = min(lowest(pose(i / 60, doing)) for i in range(61))
    if low < 0:
        found.append(f"{doing}: it reaches {-low:.1f} pixels under the ground")
    return found


if __name__ == "__main__":
    report(GAITS, pose, faults)
    for doing in GAITS:
        print(doing, "lowest", round(min(lowest(pose(i / 60, doing)) for i in range(61)), 1))
