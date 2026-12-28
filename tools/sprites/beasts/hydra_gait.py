"""How the hydra moves: the dragon's body and legs (dragon_gait.py), as fast and with the same gait, and seven necks in place of
the one, each with a mind of its own.

How the necks stand and what they do are choices, as are their limits. They sway one after another, so that no two do the
same at once, and three of the heads strike in turn, as fast as it bites in the game.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from beasts.bones import keys, plus, report, turned  # noqa: E402
from beasts.dragon_gait import SLEEPS, TAIL, Dragon  # noqa: E402

# Each neck: how far to the side and how high it begins, how far it turns aside, how steeply its two halves rise, how long each
# is, how far its head hangs, and when it moves. The middle one is the tallest, and the others stand in pairs.
NECKS = (
    (0.0, 7.0, 0, 98, 60, 24.0, 14, 0.0),
    (5.0, 5.0, 34, 96, 22, 22.0, 10, 0.31), (-5.0, 5.0, -34, 96, 22, 22.0, 10, 0.64),
    (8.0, 1.0, 66, 44, 46, 22.0, 8, 0.82), (-8.0, 1.0, -66, 44, 46, 22.0, 8, 0.17),
    (8.0, -3.0, 11, 6, 32, 20.0, 8, 0.48), (-8.0, -3.0, -11, 6, 32, 20.0, 8, 0.93),
)
# How each lies as it sleeps: how far it turns aside, and how its two halves lie.
RESTS = ((0, 14, -26), (38, 6, -24), (-38, 6, -24), (78, 0, -18), (-78, 0, -18), (18, -6, -18), (-18, -6, -18))
STRIKES = {0: 0.0, 3: 0.1, 4: 0.2}  # Which heads strike in a blow, and how much later than the first.


class Hydra(Dragon):
    LIMITS = {**{k: v for k, v in Dragon.LIMITS.items() if k not in ("neck_turn", "jaw")}, "low_neck": (-60, 120), "high_neck": (-90, 125),
              "neck_turn": (-90, 90), "jaw": (0, 50)}
    GAITS = {name: dict(Dragon.GAITS[name]) for name in ("stand", "walk", "attack", "idle")}
    GAITS["attack"].update(time=10, pictures=20)

    @staticmethod
    def thrown(t, late=0.1):
        """How far a head has drawn back for a bite, and how far it has struck then. The body goes with the one in the middle."""
        return (keys(((0, 0), (0.28 + late, 1), (0.33 + late, 1), (0.46 + late, 0), (1, 0)), t),
                keys(((0, 0), (0.32 + late, 0), (0.46 + late, 1), (0.53 + late, 1), (1, 0)), t))

    def carriage(self, t, doing, body, chest):
        lean, chest_yaw = body["angles"]["waist_lean"], dict(body["chest_turns"])["up"]
        angles, heads = dict(body["angles"]), []
        for i, (aside, high_up, yaw, low, high, long, nod, late) in enumerate(NECKS):
            jaw, head_to = 3.0, 0.0

            def wave(after, times=1):
                """A slow swing that is at rest at 0."""
                return math.sin(math.tau * (times * t - late - after)) + math.sin(math.tau * (late + after))

            if doing == "walk":
                low += 3 * math.cos(2 * math.tau * (t - 0.2) + late)
                high += 5 * math.cos(math.tau * (t - 0.27 - late))
                yaw += 4 * math.cos(math.tau * (t - 0.1 - late)) - 0.6 * chest_yaw
                nod += 3 * math.cos(math.tau * (t - 0.36 - late))
            elif doing == "stand":
                low, high = low + 2 * wave(0.03), high + 4 * wave(0.1)
                yaw += 4 * wave(0.2)
                nod += 3 * wave(0.16)
            elif doing == "attack":
                if i in STRIKES:
                    back, on = self.thrown(t, STRIKES[i])
                    low, high = low + (13 if i == 0 else 18) * back - (62 if i == 0 else 40) * on, high + 24 * back - (96 if i == 0 else 62) * on
                    yaw *= 1 - 0.75 * on
                    nod += 10 * on - 6 * back
                    s = STRIKES[i]
                    jaw += keys(((0, 0), (0.24 + s, 32), (0.38 + s, 34), (0.48 + s, 0), (1, 0)), t)
                else:
                    # The others rear back and hiss.
                    up = keys(((0, 0), (0.3 + 0.2 * late, 1), (0.6, 1), (1, 0)), t)
                    low, high, jaw = low + 6 * up, high + 14 * up, jaw + 22 * up
            elif doing == "idle":
                # One after another they look about, and two of them snap at each other.
                look = keys(((0, 0), (0.12 + 0.3 * late, 1), (0.34 + 0.3 * late, 1), (0.56 + 0.3 * late, -0.7), (1, 0)), t)
                head_to, high = 24 * look, high + 8 * abs(look)
                yaw += 6 * look
                if i in (1, 2):
                    turn_to = keys(((0, 0), (0.4, 0), (0.5, 1), (0.72, 1), (0.88, 0), (1, 0)), t)
                    head_to = head_to * (1 - turn_to) - math.copysign(48, aside) * turn_to
                    jaw += 26 * keys(((0, 0), (0.5, 0), (0.56, 1), (0.61, 0), (0.67, 1), (0.74, 0), (1, 0)), t)
            elif doing == "asleep":
                yaw, low, high = RESTS[i]
                low, nod, jaw = low + 0.8 * math.sin(math.tau * (t - late)), 4, 0
            elif doing == "dead":
                low, high, nod, jaw = low * 0.35, high * 0.2 - 10, 0, 16
            root = chest((self.CHEST_LONG + 3, aside, self.CHEST_HIGH + high_up))
            faces = chest_yaw + yaw
            middle = plus(root, turned((long, 0, 0), (("right", low - lean), ("up", faces))))
            head = plus(middle, turned((long, 0, 0), (("right", high - lean), ("up", chest_yaw + yaw * 0.7))))
            heads.append({"root": root, "middle": middle, "head": head, "jaw": jaw, "side": aside,
                          "turns": (("right", -nod), ("up", chest_yaw + yaw * 0.55 + head_to))})
            angles.update({("low_neck", i): low - lean, ("high_neck", i): high - lean, ("neck_turn", i): yaw, ("head_nod", i): nod,
                           ("head_turn", i): head_to, ("jaw", i): jaw})

        def swings(i):
            """How far aside a spot of its tail is."""
            if doing == "walk":
                return 1.6 * i * -math.cos(math.tau * (t - 0.08 * i))
            if doing == "stand":
                return i * (math.sin(math.tau * (t - 0.05 * i)) + math.sin(math.tau * 0.05 * i))
            if doing == "attack":
                back, on = self.thrown(t)
                return 2.0 * i * (back - on)
            return 2.4 * i * keys(((0, 0), (0.3, 1), (0.6, -1), (1, 0)), t) if doing == "idle" else 0

        sway = [swings(i) for i in range(len(TAIL))]
        angles["tail"] = math.degrees(math.atan2(sway[-1] - sway[2], 30))
        return {"heads": heads, "tail": self.tail(body, SLEEPS if doing == "asleep" else TAIL, sway), "angles": angles}


moves = Hydra()

if __name__ == "__main__":
    report(moves.GAITS, moves.pose, moves.faults)
