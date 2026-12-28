"""How a beast on four legs is moved by a skeleton: its legs, its body between them, a tail behind it and a neck before it.

A beast is a FourLegs with sizes, limits and gaits of its own (dragon_gait.py). Lengths are pixels of the picture and angles
degrees. A place is (ahead, right, up) from the ground under the middle of it. A pose holds "hips", how they and the chest are
turned, its "legs", what bends in "angles", and whatever else the beast adds in carriage().
"""

import math
from itertools import combinations

import numpy as np

from .bones import bend, find_faults, keys, plus, smooth, stretch, swing, turn, turned


class FourLegs:
    # Lengths of the bones, where the hips are, and how far ahead of them and above them the shoulders are.
    THIGH, SHIN, UPPER_ARM, FOREARM = 20.0, 20.0, 21.0, 22.0
    HIPS_AT, HIPS_UP, CHEST_LONG, CHEST_HIGH = -20.0, 40.0, 34.0, 4.0
    # How far from the middle the joints and the feet are.
    HIP_ASIDE, FOOT_ASIDE, SHOULDER_ASIDE, HAND_ASIDE = 13.0, 16.0, 15.0, 17.0
    # A foot and a hand: how high the ankle or the wrist is, how far behind it the foot begins to rest, and how far ahead what
    # it leaves over. One that stands on its toes begins ahead of its ankle, so that the second is less than 0.
    SOLES = {"leg": (6.0, 5.0, 9.0), "arm": (8.0, 5.0, 8.0)}
    # How far ahead of its root each foot stands.
    STANDS = {"leg": 0.0, "arm": 0.0}
    # How far ahead of the middle of its step each root is, how far each foot tips as it leaves, how it hangs on its way
    # forward, and how much more its two joints fold then.
    REACHES = {"leg": 0.0, "arm": 0.0}
    TIPS = {"leg": 40, "arm": 30}
    HANGS = {"leg": -30, "arm": -60}
    # The fastest a joint turns back as its foot lands, in degrees a stride: less keeps the foot from reaching out too far.
    LANDS = 250
    FOLDS = {"leg": (20, 54), "arm": (18, 52)}
    LIMITS = {}
    # One entry for each movement: its time in tenths of a second and in how many pictures, how long a stride is, how many
    # steps a minute, how much of the cycle a foot and a hand are down, and how much of it after its foot the hand of a side
    # lands. tile is how long the game takes to move it one tile.
    GAITS = {}
    # How far the hips and the chest turn and drop in a walk, and how far the body goes to a side and up and down.
    HIPS_TURN, CHEST_TURN, HIPS_DROP, CHEST_DROP = 5.0, 4.0, 2.0, 2.0
    SWAY, BOB, CHEST_BOB = 1.0, 1.2, 1.2

    def foot_down(self, p, limb):
        """A foot or a hand on the ground at p of its cycle: its ankle or wrist, and how far its toes point up. It lands on the
        back of what it rests on, stands flat, and leaves over the front of it, and whichever it rests on stays where it is."""
        gait = self.GAITS["walk"]
        duty = gait["duty"] if limb == "leg" else gait["arm_duty"]
        up, heel, ball = self.SOLES[limb]
        middle = gait["stride"] * (duty / 2 - p) + self.REACHES[limb]
        if p < 0.08:
            pitch, pivot = 7 * (1 - smooth(p / 0.08)), -heel
        else:
            pitch, pivot = -self.TIPS[limb] * max(0.0, (p - 0.16) / (duty - 0.16)) ** 1.7, ball
        a, _, u = turn((-pivot, 0, up), "right", pitch)
        return middle + pivot + a, u, pitch

    def trunk(self, t, doing):
        """The middle of its hips, how they turn and drop, how its chest does, and how far that leans down."""
        if doing != "walk":
            return self.stance(t, doing)
        gait = self.GAITS["walk"]
        foot, hand = gait["duty"] / 2, gait["late"] + gait["arm_duty"] / 2  # The right ones are under it then.
        lean = -math.degrees(self.CHEST_BOB / self.CHEST_LONG) * math.cos(2 * math.tau * (t - hand))
        return ((self.HIPS_AT, self.SWAY * math.cos(math.tau * (t - foot)), self.HIPS_UP - self.BOB * (1 + math.cos(2 * math.tau * (t - foot)))),
                -self.HIPS_TURN * math.cos(math.tau * t), self.HIPS_DROP * math.cos(math.tau * (t - foot)),
                -self.CHEST_TURN * math.cos(math.tau * (t - gait["late"])), self.CHEST_DROP * math.cos(math.tau * (t - hand)), lean)

    def stance(self, t, doing):
        """The same while its feet stay where they are."""
        return (self.HIPS_AT, 0, self.HIPS_UP), 0, 0, 0, 0, 0

    def carriage(self, t, doing, body, chest):
        """What the beast has besides a body and legs, to go with its pose. chest puts a place from its shoulders where that is."""
        return {}

    def reach(self, t, doing, limb, side):
        """Where a foot is that has left its place while the beast stands: how far ahead, how far up and how far it tips."""
        return None

    def roots(self, t, doing, side):
        """Where the hip and the shoulder of a side are, and how the hips and the chest are turned."""
        middle, yaw, roll, chest_yaw, chest_roll, lean = self.trunk(t, doing)
        hip_turns = (("ahead", roll), ("up", yaw))
        chest_turns = (("ahead", chest_roll), ("right", -lean), ("up", chest_yaw))
        return (plus(middle, turned((0, side * self.HIP_ASIDE, 0), hip_turns)),
                plus(middle, turned((self.CHEST_LONG, side * self.SHOULDER_ASIDE, self.CHEST_HIGH), chest_turns)), hip_turns, chest_turns)

    def bones(self, limb):
        return (self.THIGH, self.SHIN) if limb == "leg" else (self.UPPER_ARM, self.FOREARM)

    def under(self, limb):
        return self.HIPS_AT + (0 if limb == "leg" else self.CHEST_LONG)

    def held(self, limb, side, ahead, up, t, doing):
        """The angles of a limb whose ankle or wrist is at that place. An elbow bends the other way than a knee."""
        root = self.roots(t, doing, side)[0 if limb == "leg" else 1]
        if limb == "leg":
            return bend(ahead - root[0], root[2] - up, *self.bones(limb))
        shoulder, elbow = bend(root[0] - ahead, root[2] - up, *self.bones(limb))
        return -shoulder, elbow

    def step(self, t, limb, side):
        """A limb as it walks: its two angles, how far its toes point up, and whether it is down."""
        gait = self.GAITS["walk"]
        first = (0 if limb == "leg" else gait["late"]) + (0 if side > 0 else 0.5)
        duty = gait["duty"] if limb == "leg" else gait["arm_duty"]
        p = (t - first) % 1

        def down(at):
            at = at - 1 if at >= 1 else at
            ahead, up, _ = self.foot_down(at, limb)
            return self.held(limb, side, self.under(limb) + ahead, up, at + first, "walk")

        if p <= duty:
            return (*down(p), self.foot_down(p, limb)[2], True)
        x = (p - duty) / (1 - duty)
        one, two = swing(p, duty, down, self.FOLDS[limb], self.LANDS)
        # The foot hangs from its ankle on the way forward, and opens to land.
        way = -1 if limb == "leg" else 1
        lower, last, first_ = one + way * two, down(duty), down(1.0)
        return one, two, lower + keys(((0, self.foot_down(duty, limb)[2] - (last[0] + way * last[1])), (0.45, self.HANGS[limb]),
                                       (1, 7 - (first_[0] + way * first_[1]))), x), False

    def pose(self, t, doing):
        """Its joints' places and angles at t, from 0 to 1 through a movement."""
        middle, yaw, _, chest_yaw, _, lean = self.trunk(t, doing)
        _, _, hip_turns, chest_turns = self.roots(t, doing, 1)
        out = {"hips": middle, "hip_turns": hip_turns, "chest_turns": chest_turns, "legs": {},
               "angles": {"waist_turn": chest_yaw - yaw, "waist_lean": lean}}
        for limb in ("leg", "arm"):
            upper, lower = self.bones(limb)
            for side in (1, -1):
                root = self.roots(t, doing, side)[0 if limb == "leg" else 1]
                aside = side * (self.FOOT_ASIDE if limb == "leg" else self.HAND_ASIDE)
                stands = self.under(limb) + self.STANDS[limb]
                if doing == "walk":
                    first, second, pitch, down = self.step(t, limb, side)
                else:
                    ahead, up, pitch = self.reach(t, doing, limb, side) or (0, 0, 0)
                    first, second = self.held(limb, side, stands + ahead, self.SOLES[limb][0] + up, t, doing)
                    down = not (ahead or up or pitch)
                ahead, below = stretch(first, second if limb == "leg" else -second, upper, lower)
                end = (root[0] + ahead, aside, root[2] - below)
                part = self.share(upper, first, ahead, below)
                joint = (root[0] + upper * math.sin(math.radians(first)), root[1] + (aside - root[1]) * part + side * 2,
                         root[2] - upper * math.cos(math.radians(first)))
                out["legs"][limb, side] = {"root": root, "joint": joint, "ankle": end, "pitch": pitch, "down": down, "sole": self.SOLES[limb],
                                          "rest": (stands, aside, 0)}
                names = ("hip", "knee", "ankle") if limb == "leg" else ("shoulder", "elbow", "wrist")
                lies = first - second if limb == "leg" else first + second
                out["angles"].update({(name, side): angle for name, angle in zip(names, (first, second, pitch - lies))})
        out.update(self.carriage(t, doing, out, lambda place: plus(middle, turned(place, chest_turns))))
        return out

    @staticmethod
    def share(upper, first, ahead, below):
        """How much of the way out to the side a limb has gone at its knee or its elbow."""
        return upper * math.cos(math.radians(first)) / below

    @staticmethod
    def resting(foot):
        """Where a foot or a hand begins to rest and what it leaves over."""
        up, heel, ball = foot["sole"]
        return [plus(foot["ankle"], turn((ahead, 0, -up), "right", foot["pitch"])) for ahead in (-heel, ball)]

    @staticmethod
    def spots(limb, leg):
        """Balls that fill a leg from the middle of its upper part down to its toes, as places and how thick it is there."""
        root, joint, ankle = (np.array(leg[part]) for part in ("root", "joint", "ankle"))
        thick = (8.5, 5, 4.4) if limb == "leg" else (7.5, 4.7, 4)
        out = [(root + (joint - root) * i / 12, thick[0] + (thick[1] - thick[0]) * i / 12) for i in range(8, 13)]
        out += [(joint + (ankle - joint) * i / 12, thick[1] + (thick[2] - thick[1]) * i / 12) for i in range(13)]
        out += [(np.array((ankle[0] + on, ankle[1], max(3.0, ankle[2] - 4))), 5.5) for on in (0, 5, 9)]
        return np.array([place for place, _ in out]), np.array([size for _, size in out])

    def crossing(self, doing):
        """How deep any two of its legs run into each other in a movement, at most, and when."""
        worst = (0.0, 0.0, None)
        for i in range(36):
            legs = {key: self.spots(key[0], leg) for key, leg in self.pose(i / 36, doing)["legs"].items()}
            for one, other in combinations(legs, 2):
                (a, size), (b, wide) = legs[one], legs[other]
                deep = (size[:, None] + wide[None] - np.linalg.norm(a[:, None] - b[None], axis=2)).max()
                worst = max(worst, (float(deep), i / 36, (one, other)), key=lambda entry: entry[0])
        return worst

    def faults(self, doing):
        found = find_faults(doing, self.GAITS[doing], self.pose, self.LIMITS, self.resting)
        for i in range(120):
            for (limb, side), leg in self.pose(i / 120, doing)["legs"].items():
                for bone, one, other in zip(self.bones(limb), ("root", "joint"), ("joint", "ankle")):
                    if not found and math.dist(leg[one], leg[other]) > 1.3 * bone:
                        found.append(f"{doing}: the {limb} on side {side} is stretched to {math.dist(leg[one], leg[other]) / bone:.1f} of a bone at {i / 120:.2f}")
        deep, when, which = self.crossing(doing)
        if deep > 0.75:
            found.append(f"{doing}: legs {which[0]} and {which[1]} run {deep:.1f} pixels into each other at {when:.2f}")
        return found
