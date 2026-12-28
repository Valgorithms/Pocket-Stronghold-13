"""Checks how the beasts that have a skeleton move: python3 tools/sprites/test_gait.py"""

import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from beasts import brute, brute_gait, colossus, dragon, gait, hydra, roc, roc_gait, titan  # noqa: E402
from beasts.blinks import MOST, blinks  # noqa: E402
from beasts.bones import on_toes  # noqa: E402
from beasts.dragon_gait import moves as dragon_moves  # noqa: E402
from beasts.hydra_gait import moves as hydra_moves  # noqa: E402
from beasts.titan_gait import moves as titan_moves  # noqa: E402
from beasts.figure import pieces  # noqa: E402
from PIL import Image  # noqa: E402


def name_of(moves):
    return getattr(moves, "__name__", type(moves).__name__)


class GaitTest(unittest.TestCase):
    SPOTS = [(y, x) for y in range(4, 124, 4) for x in range(4, 140, 4)]

    def test_no_movement_has_a_fault(self):
        for moves in (gait, brute_gait, dragon_moves, roc_gait, hydra_moves, titan_moves):
            for doing in moves.GAITS:
                with self.subTest(beast=name_of(moves), doing=doing):
                    self.assertEqual(moves.faults(doing), [])

    def test_the_brute_never_leaves_the_ground(self):
        for i in range(240):
            legs = brute_gait.pose(i / 240, "walk")["legs"]
            self.assertTrue(any(leg["down"] for leg in legs.values()), i)

    def test_the_brute_walks_the_same_on_both_sides(self):
        for i in range(24):
            one, other = (brute_gait.pose(i / 24 + half, "walk")["angles"] for half in (0, 0.5))
            for joint in ("hip", "knee", "ankle", "shoulder", "elbow", "wrist"):
                self.assertAlmostEqual(one[joint, 1], other[joint, -1], 5)

    def test_what_is_nearer_hides_what_is_behind_it(self):
        """However its solids are listed, the picture shows the same one at each pixel."""
        for beast, moves in ((brute, brute_gait), (colossus, gait), (dragon, dragon_moves)):
            for facing in ("northeast", "southeast", "west"):
                figure = beast.figure(moves.pose(0.4, "walk"), facing)
                # Where two solids share a skin, as along a neck, either may show.
                nearest = [[layer for layer in figure.layers if layer.near[y, x] > max(other.near[y, x] for other in figure.layers) - 0.02]
                           for y, x in self.SPOTS]
                shown = figure.finish().pixels
                figure.layers.reverse()
                again = figure.finish().pixels
                for (y, x), layers in zip(self.SPOTS, nearest):
                    if layers[0].mask[y, x] and tuple(shown[y, x][:3]) != figure.ink:
                        tones = [tone for layer in layers for tone in (tuple(layer.sketch.pixels[y, x][:3]), layer.tone)]
                        self.assertIn(tuple(shown[y, x][:3]), tones, (facing, x, y))
                self.assertGreater((shown == again).all(axis=2).mean(), 0.985)

    def test_the_dragon_trots_the_same_on_both_sides(self):
        for i in range(15):
            one, other = (dragon_moves.pose(i / 15 + half, "walk")["angles"] for half in (0, 0.5))
            for joint in ("hip", "knee", "ankle", "shoulder", "elbow", "wrist"):
                self.assertAlmostEqual(one[joint, 1], other[joint, -1], 5)

    def test_the_dragons_legs_keep_clear_of_each_other(self):
        class Short(type(dragon_moves)):
            CHEST_LONG = 36.0

        for doing in dragon_moves.GAITS:
            self.assertLess(dragon_moves.crossing(doing)[0], 0.75, doing)
        self.assertTrue([fault for fault in Short().faults("walk") if "into each other" in fault])

    def test_the_hydras_necks_stand_the_same_on_both_sides(self):
        heads = hydra_moves.pose(0, "asleep")["heads"]
        self.assertEqual(len(heads), 7)
        for one, other in zip(heads[1::2], heads[2::2]):
            self.assertAlmostEqual(one["root"][1], -other["root"][1])
        still = hydra.figure(hydra_moves.pose(0, "stand"), "south").finish().pixels
        self.assertGreater((still == still[:, ::-1]).all(axis=2).mean(), 0.97)

    def test_the_titan_goes_the_same_on_both_sides_and_holds_up_its_left_hand(self):
        for i in range(24):
            one, other = (titan_moves.pose(i / 24 + half, "walk")["angles"] for half in (0, 0.5))
            for joint in ("hip", "knee", "ankle", "shoulder", "elbow", "wrist"):
                self.assertAlmostEqual(one[joint, 1], other[joint, -1], 5)
        legs = titan_moves.pose(0, "stand")["legs"]
        self.assertEqual([key for key, leg in legs.items() if not leg["down"]], [("arm", -1)])
        for facing in ("southeast", "west"):
            self.assertLessEqual(blinks([titan.titan(facing, i / 24, "walk").image() for i in range(24)]), MOST, facing)

    def test_the_roc_beats_both_wings_alike_and_keeps_off_the_ground(self):
        for doing in roc_gait.GAITS:
            for i in range(24):
                body = roc_gait.pose(i / 24, doing)
                self.assertGreater(roc_gait.lowest(body), 0, doing)
                for joint in ("elbow", "wrist", "tip"):
                    (a, r, u), (b, s, v) = (body["wings"][side][joint] for side in (1, -1))
                    self.assertLess(abs(a - b) + abs(r + s) + abs(u - v), 1e-6, doing)

    def test_the_white_of_the_rocs_eye_does_not_blink_as_it_flies(self):
        for facing in ("east", "northeast", "southwest"):
            self.assertLessEqual(blinks([roc.roc(facing, i / 16, "walk").image() for i in range(16)]), MOST, facing)

    def test_nothing_bright_blinks_as_the_dragon_walks(self):
        for facing in ("southeast", "west"):
            self.assertLessEqual(blinks([dragon.dragon(facing, i / 15, "walk").image() for i in range(15)]), MOST, facing)

    def test_a_blinking_tooth_is_found(self):
        def picture(shows):
            image = Image.new("RGBA", (40, 80))
            image.paste((90, 100, 40, 255), (5, 5, 35, 78))
            if shows:
                image.paste((250, 245, 235, 255), (18, 20, 20, 23))
            return image

        steady = [True] * 6
        self.assertEqual(blinks([picture(shows) for shows in steady]), 0)
        for shows in ([False, True, False, False, False, False], [True, True, True, False, True, True]):
            self.assertEqual(blinks([picture(show) for show in shows]), 6, shows)

    def test_the_ribs_come_through_the_hide_in_no_specks(self):
        for facing in ("northeast", "west", "south", "southeast"):
            for i in range(0, 18, 3):
                figure = brute.figure(brute_gait.pose(i / 18, "walk"), facing)
                nearest = figure.by_depth()[1][-1]
                ribs = [(k, layer) for k, layer in enumerate(figure.layers) if layer.whole]
                self.assertEqual(len(ribs), 6)
                for k, layer in ribs:
                    self.assertFalse([piece for piece in pieces(layer.mask & (nearest == k)) if len(piece) < 5], (facing, i, k))

    def test_toes_never_dip_into_the_ground(self):
        for moves, soles in ((brute_gait, brute_gait.SOLES), (gait, None)):
            for i in range(120):
                for key, leg in moves.pose(i / 120, "walk")["legs"].items():
                    up, _, ball = soles[key[0]] if soles else (gait.ANKLE_UP, 0, gait.BALL_AHEAD)
                    tip = 13 if soles else gait.TOE_AHEAD + 1
                    foot = on_toes(leg["ankle"], leg["pitch"], up, ball, tip)
                    for ahead in (ball, (ball + tip) / 2, tip):
                        self.assertGreater(foot((ahead, 0, -up))[2], -0.75, (name_of(moves), i, key))

    def test_a_sliding_hand_of_the_brute_is_found(self):
        real = brute_gait.pose

        def slide(t, doing):
            body = real(t, doing)
            hand = body["legs"]["arm", 1]
            hand["ankle"] = gait.plus(hand["ankle"], (30 * t, 0, 0))
            return body

        with mock.patch.object(brute_gait, "pose", slide):
            self.assertTrue(any("slides" in fault for fault in brute_gait.faults("walk")))

    def walk_with(self, name, change):
        """What is found in a walk once change has been made to each of its poses."""
        real = gait.pose

        def changed(t, doing):
            body = real(t, doing)
            change(t, body)
            return body

        with mock.patch.object(gait, "pose", changed):
            found = gait.faults("walk")
        self.assertTrue(any(name in fault for fault in found), found[:3])

    def test_a_sliding_foot_is_found(self):
        def slide(t, body):
            foot = body["legs"][1]
            foot["ankle"] = gait.plus(foot["ankle"], (20 * t, 0, 0))
        self.walk_with("slides", slide)

    def test_a_joint_past_its_limit_is_found(self):
        self.walk_with("past its", lambda t, body: body["angles"].update({("elbow", 1): -10}))

    def test_a_snapping_joint_is_found(self):
        self.walk_with("snaps", lambda t, body: body["angles"].update({("elbow", 1): 20 if t < 0.5 else 30}))

    def test_a_loop_that_does_not_close_is_found(self):
        self.walk_with("from where it began", lambda t, body: body["angles"].update({("elbow", 1): 20 + 10 * t}))


if __name__ == "__main__":
    unittest.main()
