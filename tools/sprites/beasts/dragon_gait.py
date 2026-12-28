"""How the dragon moves: a skeleton on four legs with a long neck and a tail, its joints' limits and its gait.

What the numbers rest on:
- The game moves it a tile in 0.3 seconds. Beside a dwarf of 32 pixels that is fast for its legs (speed^2 / (gravity x leg) is
  about 1.2), and animals of any size take strides of about 2.4 times the height of their hips at such a pace. So it goes two
  and a half tiles in a stride, which is as much as its long body allows before a hind foot runs into the hand ahead of it.
- The fastest big crocodiles trot (Hutchinson and others 2019): the foot of one side and the hand of the other move together, and
  each is down for about half of the time. An alligator's hand lands 0.465 of a stride after the foot of its side (Willey and
  others 2004), so that one pair lands just before the other leaves, and it is never off the ground.
- Like any reptile it bends its body from side to side as it goes: the hips turn against the shoulders, and the tail follows the
  hips late, the later the nearer its tip. How far it does is a choice, as are the joints' limits and what it does in place.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from beasts.bones import keys, plus, report, turned  # noqa: E402
from beasts.four_legs import FourLegs  # noqa: E402

# The tail at rest, from its root behind the hips to its tip: it bows up behind the hips, dips and curls up at its end.
TAIL = ((-10, 0, 3), (-20, 0, 6), (-29, 0, 6), (-40, 0, 1), (-49, 0, -4), (-57, 0, -3), (-61, 0, 7))
# Asleep it lies round, its tail before it.
SLEEPS = ((-11, 1, -3), (-20, 6, -7), (-27, 15, -10), (-28, 26, -11), (-21, 35, -12), (-10, 40, -12), (1, 41, -11))
LOW_NECK, HIGH_NECK = 16.5, 18.5  # Its two halves,
RISES, NOD = (62.0, 82.0), 8.0  # how steeply each rises, and how far its head hangs.


class Dragon(FourLegs):
    THIGH, SHIN, UPPER_ARM, FOREARM = 19.0, 19.0, 20.0, 19.0
    HIPS_AT, HIPS_UP, CHEST_LONG, CHEST_HIGH = -18.5, 36.0, 47.0, 0.0
    HIP_ASIDE, FOOT_ASIDE, SHOULDER_ASIDE, HAND_ASIDE = 10.0, 15.0, 10.0, 15.0
    SOLES = {"leg": (9.0, -4.0, 8.0), "arm": (7.0, 2.0, 7.0)}  # Its hind legs stand on their toes.
    STANDS = {"leg": -5.0, "arm": 3.0}
    REACHES = {"leg": -10.0, "arm": 0.0}
    TIPS = {"leg": 46, "arm": 34}
    HANGS = {"leg": 20, "arm": -60}
    LANDS = 60
    FOLDS = {"leg": (26, 62), "arm": (-14, 50)}
    LIMITS = {
        "hip": (-25, 100), "knee": (0, 140), "ankle": (-60, 100), "shoulder": (-85, 90), "elbow": (0, 140), "wrist": (-85, 80),
        "waist_turn": (-30, 30), "waist_lean": (-30, 40), "low_neck": (-10, 110), "high_neck": (-30, 125), "neck_turn": (-60, 60),
        "head_nod": (-40, 60), "head_turn": (-50, 50), "jaw": (0, 50), "tail": (-45, 45),
    }
    GAITS = {
        "stand": {"time": 30, "pictures": 10, "stride": 0, "cadence": 0},
        "walk": {"time": 7.5, "tile": 3, "pictures": 15, "stride": 80, "cadence": 320, "duty": 0.47, "arm_duty": 0.48, "late": 0.465},
        "attack": {"time": 9, "pictures": 18, "stride": 0, "cadence": 0},
        "breath": {"time": 14, "pictures": 28, "stride": 0, "cadence": 0},
        "idle": {"time": 24, "pictures": 20, "stride": 0, "cadence": 0},
        "look": {"time": 44, "pictures": 22, "stride": 0, "cadence": 0},
    }
    HIPS_TURN, CHEST_TURN, HIPS_DROP, CHEST_DROP = 7.0, 5.0, 2.0, 2.0
    SWAY, BOB, CHEST_BOB = 1.0, 0.8, 1.0

    @staticmethod
    def thrown(t):
        """How far it has drawn back for a bite, from 0 to 1, and how far it has thrown itself forward then."""
        return keys(((0, 0), (0.36, 1), (0.42, 1), (0.6, 0), (1, 0)), t), keys(((0, 0), (0.4, 0), (0.6, 1), (0.68, 1), (1, 0)), t)

    @staticmethod
    def blown(t):
        """The same for its breath: it fills its chest, and leans into the fire until that ends."""
        return keys(((0, 0), (0.24, 1), (0.28, 1), (0.42, 0), (1, 0)), t), keys(((0, 0), (0.28, 0), (0.42, 1), (0.78, 1), (1, 0)), t)

    @staticmethod
    def glance(t):
        return keys(((0, 0), (0.18, 1), (0.42, 1), (0.62, -1), (0.84, -1), (1, 0)), t)

    def stance(self, t, doing):
        a, u, lean, yaw = 0.0, 0.0, 0.0, 0.0
        if doing == "stand":
            u, lean = 0.5 * math.sin(math.tau * t), 0.6 * math.sin(math.tau * t)
        elif doing in ("attack", "breath"):
            # It crouches back on its hind legs, and throws itself forward onto its hands.
            back, on = self.thrown(t) if doing == "attack" else self.blown(t)
            a, u, lean = (3.5 * on - 5 * back, -2 * back - 2 * on, 5 * on - 5 * back) if doing == "attack" else (on - 3 * back, -back - on, 2 * on - 4 * back)
        elif doing == "look":
            yaw = 4 * self.glance(t)
        elif doing == "idle":
            u = -1.5 * keys(((0, 0), (0.3, 1), (0.7, 1), (1, 0)), t)
        elif doing == "asleep":
            u = -20.5 + 0.7 * math.sin(math.tau * t)
        elif doing == "dead":
            u = -6
        return (self.HIPS_AT + a, 0, self.HIPS_UP + u), 0, 0, yaw, 0, lean

    def reach(self, t, doing, limb, side):
        if doing == "idle" and (limb, side) == ("arm", 1):
            # It scrapes the ground with a hand.
            up = keys(((0, 0), (0.12, 1), (0.24, 0.15), (0.38, 0.1), (0.5, 0)), min(t, 0.5))
            on = keys(((0, 0), (0.16, 1), (0.24, 1), (0.42, -0.4), (0.5, 0)), min(t, 0.5))
            return 6 * on, 5 * up, -10 * up
        return None

    @staticmethod
    def tail(body, rests, sway, lift=0.0):
        """Where its tail is. Its root turns with the hips, and the rest swings from there."""
        hips = dict(body["hip_turns"])["up"]
        return [plus(body["hips"], turned((a, r + sway[i], u + lift * (i / 6) ** 1.5), (("up", hips * max(0.0, 1 - i / 4)),)))
                for i, (a, r, u) in enumerate(rests)]

    def carriage(self, t, doing, body, chest):
        low, high = RISES
        turn_to, nod, head_to, jaw, lift = 0.0, NOD, 0.0, 3.0, 0.0
        lean, chest_yaw = body["angles"]["waist_lean"], dict(body["chest_turns"])["up"]
        sway = [0.0] * len(TAIL)

        def wave(late):
            """A slow swing that is at rest at 0."""
            return math.sin(math.tau * (t - late)) + math.sin(math.tau * late)

        if doing == "walk":
            # The neck takes back what the chest turns, and the tail follows the hips.
            turn_to = 0.6 * -chest_yaw
            low += 3 * math.cos(2 * math.tau * (t - 0.2))
            high += 3 * math.cos(2 * math.tau * (t - 0.27))
            nod += 1.5 * math.cos(2 * math.tau * (t - 0.33))
            sway = [1.6 * i * -math.cos(math.tau * (t - 0.08 * i)) for i in range(len(TAIL))]
        elif doing == "stand":
            low, high = low + 1.5 * wave(0.03), high + 2 * wave(0.08)
            nod += 1.5 * wave(0.12)
            sway = [1.0 * i * wave(0.05 * i) for i in range(len(TAIL))]
        elif doing in ("attack", "breath"):
            back, on = self.thrown(t) if doing == "attack" else self.blown(t)
            low, high = (low + 24 * back - 50 * on, high + 26 * back - 106 * on) if doing == "attack" else (low + 18 * back - 30 * on, high + 22 * back - 66 * on)
            nod += -8 * back + 18 * on if doing == "attack" else -14 * back + 10 * on
            jaw += keys(((0, 0), (0.3, 32), (0.5, 34), (0.62, 0), (1, 0)) if doing == "attack"
                        else ((0, 0), (0.26, 4), (0.4, 36), (0.78, 36), (0.94, 0), (1, 0)), t)
            lift = 8 * on - 4 * back
            sway = [2.0 * i * (back - on) * (1 if doing == "attack" else 0.5) for i in range(len(TAIL))]
        elif doing == "look":
            look = self.glance(t)
            turn_to, head_to = 20 * look, 20 * look
            up = keys(((0, 0), (0.15, 1), (0.85, 1), (1, 0)), t)
            low, high, nod = low + 8 * up, high + 4 * up, nod - 6 * up
            sway = [-1.8 * i * look for i in range(len(TAIL))]
        elif doing == "idle":
            # It lowers its neck, shakes its head and flicks its tail.
            down = keys(((0, 0), (0.35, 1), (0.6, 1), (1, 0)), t)
            shake = keys(((0, 0), (0.45, 0), (0.58, 1), (0.7, 1), (0.88, 0), (1, 0)), t) * math.sin(math.tau * 4 * t)
            low, high, nod = low - 16 * down, high - 30 * down, nod + 10 * down
            head_to, turn_to = 12 * shake, 3 * shake
            sway = [2.4 * i * keys(((0, 0), (0.3, 1), (0.6, -1), (1, 0)), t) for i in range(len(TAIL))]
        elif doing == "asleep":
            low, high, turn_to, nod, jaw = 4, -22, 140, 2, 0
        elif doing == "dead":
            low, high, nod, jaw = 30, 10, -4, 18
        faces = chest_yaw + turn_to
        neck = chest((self.CHEST_LONG + 4, 0, self.CHEST_HIGH + 5))
        middle = plus(neck, turned((LOW_NECK, 0, 0), (("right", low - lean), ("up", chest_yaw + turn_to * 0.5))))
        head = plus(middle, turned((HIGH_NECK, 0, 0), (("right", high - lean), ("up", faces))))
        tail = self.tail(body, SLEEPS if doing == "asleep" else TAIL, sway, lift)
        bent = math.degrees(math.atan2(sway[-1] - sway[2], 30))
        return {"neck": neck, "throat": middle, "head": head, "head_turns": (("ahead", -50 if doing == "dead" else 0), ("right", -nod), ("up", faces + head_to)), "jaw": jaw, "tail": tail,
                "faces": faces,
                "angles": {**body["angles"], "low_neck": low - lean, "high_neck": high - lean, "neck_turn": turn_to, "head_nod": nod,
                           "head_turn": head_to, "jaw": jaw, "tail": bent}}


moves = Dragon()

if __name__ == "__main__":
    report(moves.GAITS, moves.pose, moves.faults)
