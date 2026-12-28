"""Checks how the beasts that have a skeleton move: python3 tools/sprites/test_gait.py"""

import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from beasts import brute_gait, gait  # noqa: E402


class GaitTest(unittest.TestCase):
    def test_no_movement_has_a_fault(self):
        for moves in (gait, brute_gait):
            for doing in moves.GAITS:
                with self.subTest(beast=moves.__name__, doing=doing):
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
