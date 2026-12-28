"""How the titan moves: a hunched giant that goes on its feet and its long arms, its joints' limits and its gait.

What the numbers rest on:
- The game moves it a tile in 0.3 seconds. Its hips stand 54 pixels high, half as high again as the dragon's, and at the same
  pace a longer leg takes longer and fewer steps: four tiles in a stride of 1.2 seconds, 2.4 times the height of its hips, which
  is what animals of any size do at such a pace (speed^2 / (gravity x leg) is about 0.8).
- Apes that go on all fours set down a hand soon after the foot of the other side, and turn their shoulders against their hips
  (what brute_gait.py rests on). Their feet pass between their hands, so its hands go wide of its feet.
- Its shoulders and hips go up and down by a few parts in a hundred of their height.
- How it stands, on three limbs with its left hand held before its chest, is from the picture that it is drawn after. Its limits
  are a person's, but for a wrist that folds further. What it does in place is a choice.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from beasts.bones import keys, plus, report, turned  # noqa: E402
from beasts.four_legs import FourLegs  # noqa: E402

HELD = (13.0, 44.0, -55.0)  # Where its left hand is held, from where it would stand: ahead, up, and how far it tips.
NOD = 6.0


class Titan(FourLegs):
    THIGH, SHIN, UPPER_ARM, FOREARM = 29.0, 27.0, 38.0, 40.0
    HIPS_AT, HIPS_UP, CHEST_LONG, CHEST_HIGH = -20.0, 54.0, 38.0, 22.0
    HIP_ASIDE, FOOT_ASIDE, SHOULDER_ASIDE, HAND_ASIDE = 9.0, 10.0, 19.0, 27.0
    SOLES = {"leg": (8.0, 1.0, 9.0), "arm": (7.0, 3.0, 8.0)}
    STANDS = {"leg": 2.0, "arm": 8.0}
    REACHES = {"leg": -8.0, "arm": 4.0}
    TIPS = {"leg": 48, "arm": 34}
    HANGS = {"leg": 14, "arm": -60}
    LANDS = 90
    FOLDS = {"leg": (34, 76), "arm": (6, 44)}
    # A wrist at -90 has its hand in line with the forearm.
    LIMITS = {
        "hip": (-30, 120), "knee": (0, 145), "ankle": (-60, 50), "shoulder": (-85, 180), "elbow": (0, 150), "wrist": (-170, 10),
        "waist_turn": (-30, 30), "waist_lean": (-30, 60), "neck_turn": (-70, 70), "head_nod": (-45, 50), "head_tilt": (-30, 30), "jaw": (0, 50),
    }
    GAITS = {
        "stand": {"time": 32, "pictures": 10, "stride": 0, "cadence": 0},
        "walk": {"time": 12, "tile": 3, "pictures": 24, "stride": 128, "cadence": 200, "duty": 0.5, "arm_duty": 0.5, "late": 0.58},
        "attack": {"time": 11, "pictures": 22, "stride": 0, "cadence": 0},
        "idle": {"time": 30, "pictures": 20, "stride": 0, "cadence": 0},
    }
    HIPS_TURN, CHEST_TURN, HIPS_DROP, CHEST_DROP = 6.0, 5.0, 2.5, 2.5
    SWAY, BOB, CHEST_BOB = 1.5, 1.4, 1.6

    @staticmethod
    def share(upper, first, ahead, below):
        """Along the way from its shoulder to its hand, wherever that is: it raises an arm over its head."""
        along = ahead * math.sin(math.radians(first)) + below * math.cos(math.radians(first))
        return min(1.0, max(0.2, upper * along / (ahead * ahead + below * below)))

    @staticmethod
    def blow(t):
        """How far it has raised its left arm, and how far that has come down."""
        return keys(((0, 0), (0.36, 1), (0.44, 1), (0.6, 0), (1, 0)), t), keys(((0, 0), (0.43, 0), (0.6, 1), (0.7, 1), (1, 0)), t)

    def stance(self, t, doing):
        a, u, lean, yaw, roll = 0.0, 0.0, 0.0, 0.0, 0.0
        if doing == "stand":
            u, lean = 0.6 * math.sin(math.tau * t), 0.8 * math.sin(math.tau * t)
        elif doing == "attack":
            up, on = self.blow(t)
            a, u, lean, yaw, roll = -5 * up + 6 * on, -3 * up - 4 * on, -9 * up + 10 * on, -11 * up + 9 * on, 3 * on
        elif doing == "idle":
            down = keys(((0, 0), (0.3, 1), (0.7, 1), (1, 0)), t)
            u, lean = -2 * down, 3 * down
        elif doing == "asleep":
            u, lean = -36 + 0.7 * math.sin(math.tau * t), 24
        elif doing == "dead":
            u = -6
        return (self.HIPS_AT + a, 0, self.HIPS_UP + u), 0, 0, yaw, roll, lean

    def reach(self, t, doing, limb, side):
        if (limb, side) != ("arm", -1) or doing in ("asleep", "dead"):
            return None
        ahead, up, tips = HELD
        if doing == "stand":
            up += 1.2 * math.sin(math.tau * (t - 0.08)) + 1.2 * math.sin(math.tau * 0.08)
        elif doing == "attack":
            raised, on = self.blow(t)
            ahead, up = ahead + 6 * raised + 24 * on, up + 46 * raised - 34 * on
            tips += 75 * raised + 25 * on
        elif doing == "idle":
            # It scratches at its chest.
            busy = keys(((0, 0), (0.2, 1), (0.8, 1), (1, 0)), t)
            ahead, up = ahead - 5 * busy + 1.5 * busy * math.sin(math.tau * 5 * t), up + 4 * busy * math.cos(math.tau * 5 * t) - 2 * busy
        return ahead, up, tips

    def carriage(self, t, doing, body, chest):
        lean, chest_yaw = body["angles"]["waist_lean"], dict(body["chest_turns"])["up"]
        turn_to, nod, tilt, jaw = 0.1 * chest_yaw, NOD, 0.0, 14.0
        if doing == "walk":
            nod += 1.5 * math.cos(2 * math.tau * (t - 0.3))
            jaw += 2 * math.cos(2 * math.tau * (t - 0.1))
        elif doing == "stand":
            nod += 1.5 * math.sin(math.tau * (t - 0.12)) + 1.5 * math.sin(math.tau * 0.12)
            jaw += 1.5 * math.sin(math.tau * (t - 0.2)) + 1.5 * math.sin(math.tau * 0.2)
        elif doing == "attack":
            up, on = self.blow(t)
            nod += -12 * up + 12 * on
            jaw += 22 * keys(((0, 0), (0.3, 1), (0.6, 1), (0.8, 0), (1, 0)), t)
        elif doing == "idle":
            # It tilts its head this way and that, and its jaw chatters.
            look = keys(((0, 0), (0.18, 1), (0.42, 1), (0.6, -1), (0.82, -1), (1, 0)), t)
            tilt, turn_to = 16 * look, 26 * look
            jaw += 6 * keys(((0, 0), (0.2, 1), (0.8, 1), (1, 0)), t) * math.sin(math.tau * 6 * t)
        elif doing == "asleep":
            nod, jaw = 34, 4
        elif doing == "dead":
            nod, jaw = -8, 30
        neck = chest((self.CHEST_LONG + 4, 0, self.CHEST_HIGH + 2))
        if doing == "walk":  # Its head is steadier than its shoulders.
            still = (self.HIPS_AT + self.CHEST_LONG + 4, 0, self.HIPS_UP - self.BOB + self.CHEST_HIGH + 2)
            neck = tuple(a + 0.4 * (b - a) for a, b in zip(still, neck))
        turns = (("ahead", tilt), ("right", -nod), ("up", turn_to))
        return {"neck": neck, "head": plus(neck, turned((15, 0, -3), (("right", -0.5 * (nod - NOD)), ("up", 0.5 * turn_to)))), "head_turns": turns, "jaw": jaw,
                "angles": {**body["angles"], "neck_turn": turn_to - chest_yaw, "head_nod": nod - lean, "head_tilt": tilt, "jaw": jaw}}


moves = Titan()

if __name__ == "__main__":
    report(moves.GAITS, moves.pose, moves.faults)
