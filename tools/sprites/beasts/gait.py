"""How the bronze colossus moves: a skeleton, its joints' limits and its gait, and checks on all of them.

Lengths are pixels of its picture and angles degrees. A place is (ahead, right, up) from the ground under its hips.

What the numbers rest on:
- Dynamic similarity: bodies of different sizes walk alike at the same Froude number, speed^2 / (gravity x leg). A person is
  32 pixels tall here and the colossus three times that, so that it swings its legs about 1.7 times slower than a person would
  for the same angles. The game moves it a tile in half a second, which sets its cadence: one step to a tile.
- Walking keeps each foot down for more than half of the time (duty factor 0.7 when very slow, 0.55 when fast).
- Hip 30 degrees bent as the heel lands and 10 to 20 stretched as the toes leave, knee 5 to 15 bent under the load and 60 at
  most in the swing, ankle 10 bent to 20 stretched.
- Shoulders turn against the hips, 150 to 180 degrees of the cycle apart and 4 to 8 degrees each way, and the head less.
- An arm is a pair of pendulums hung from the turning shoulders: the elbow trails the shoulder, and the wrist the elbow.
"""

import math

THIGH, SHIN, UPPER_ARM, FOREARM = 21.0, 21.0, 19.0, 17.0
HIP_ASIDE, SHOULDER_ASIDE = 10.5, 24.0
WAIST, SHOULDER_UP, NECK_UP = 3.0, 25.0, 30.0  # Above the hips.
ANKLE_UP, HEEL_BACK, BALL_AHEAD, TOE_AHEAD = 6.0, 5.0, 8.0, 13.0
STANCE_ASIDE = 13.0

# How far each joint turns at most, back and forward: a person's, from clinical tables of the range of motion.
LIMITS = {
    "hip": (-20, 120), "knee": (0, 135), "ankle": (-50, 20),
    "shoulder": (-50, 180), "shoulder_out": (-30, 160), "elbow": (0, 145),
    "wrist": (-60, 70), "wrist_aside": (-20, 30),
    "waist_turn": (-30, 30), "waist_lean": (-30, 60), "neck_turn": (-70, 70), "neck_nod": (-45, 45),
}

# One entry for each movement: how long it lasts in tenths of a second, in how many pictures, how far it goes over the ground,
# and how far it leans forward. Cadence is steps in a minute, stride the way between two landings of the same foot, and duty
# the part of the time a foot is down. A picture stays for a whole number of the game's twentieths of a second.
GAITS = {
    "stand": {"time": 24, "pictures": 8, "stride": 0, "cadence": 0, "duty": 1.0, "lean": 1.0},
    "walk": {"time": 10, "pictures": 20, "stride": 64, "cadence": 120, "duty": 0.62, "lean": 5.0},
    "attack": {"time": 9, "pictures": 18, "stride": 0, "cadence": 0, "duty": 1.0, "lean": 24.0},
    "idle": {"time": 30, "pictures": 20, "stride": 0, "cadence": 0, "duty": 1.0, "lean": 1.0},
}
HIPS_TURN, CHEST_TURN, HIPS_DROP = 6.0, 7.0, 2.5
SWAY, BOB = 1.6, 0.5
ELBOW_LATE, WRIST_LATE = 0.07, 0.14  # Of the cycle, after the shoulder.


def turn(point, about, degrees):
    """point turned about an axis: "right" bends forward what hangs down, "up" turns to the right, "ahead" lifts the right side."""
    a, r, u = point
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    if about == "right":
        return a * c - u * s, r, a * s + u * c
    if about == "up":
        return a * c - r * s, a * s + r * c, u
    return a, r * c - u * s, r * s + u * c


def turned(point, turns):
    for about, degrees in turns:
        point = turn(point, about, degrees)
    return point


def plus(a, b):
    return tuple(x + y for x, y in zip(a, b))


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * x * (x * (6 * x - 15) + 10)


def keys(marks, t):
    """The value at t between marks of (t, value), standing still at each of them."""
    for (a, before), (b, after) in zip(marks, marks[1:]):
        if t <= b:
            return before + (after - before) * smooth((t - a) / (b - a))
    return marks[-1][1]


def bend_leg(ahead, down):
    """The hip and the knee of a leg whose ankle is so far ahead of the hip and below it (inverse kinematics)."""
    reach = min(math.hypot(ahead, down), THIGH + SHIN - 0.02)
    knee = 180 - math.degrees(math.acos((THIGH ** 2 + SHIN ** 2 - reach ** 2) / (2 * THIGH * SHIN)))
    behind = math.degrees(math.acos((THIGH ** 2 + reach ** 2 - SHIN ** 2) / (2 * THIGH * reach)))
    return math.degrees(math.atan2(ahead, down)) + behind, knee


def stretch_leg(hip, knee):
    """How far ahead of the hip and below it the ankle is (forward kinematics)."""
    a, b = math.radians(hip), math.radians(hip - knee)
    return THIGH * math.sin(a) + SHIN * math.sin(b), THIGH * math.cos(a) + SHIN * math.cos(b)


def foot_down(p, duty, stride):
    """A foot on the ground at p of its cycle: its ankle, and how far its toes point up. It lands on its heel, stands flat, and
    leaves over its ball, and whichever of them it rests on stays where it is."""
    sole = stride * (duty / 2 - p) - 1.5  # Its foot is longer before the ankle than behind it.
    if p < 0.1:
        pitch = 14 * (1 - smooth(p / 0.1))
        pivot = -HEEL_BACK
    else:
        pitch = -34 * max(0.0, (p - 0.2) / (duty - 0.2)) ** 1.6
        pivot = BALL_AHEAD
    a, _, u = turn((-pivot, 0, ANKLE_UP), "right", pitch)
    return sole + pivot + a, u, pitch


def hips(t, doing):
    """Where the middle of its hips is, and how they turn and drop: to the right, and the right side up."""
    if doing == "walk":
        middle = GAITS["walk"]["duty"] / 2  # The right foot is under it then.
        wave = math.cos(math.tau * (t - middle))
        return ((0, SWAY * wave, 45.7 + BOB * math.cos(2 * math.tau * (t - middle))),
                -HIPS_TURN * math.cos(math.tau * t), HIPS_DROP * wave)
    if doing == "attack":
        return (keys(((0, 0), (0.24, -2), (0.42, -2), (0.6, -6), (0.72, -6), (1, 0)), t), 0,
                keys(((0, 47.4), (0.24, 45), (0.42, 45), (0.6, 42.2), (0.72, 42.2), (1, 47.4)), t)), 0, 0
    if doing == "idle":
        over = keys(((0, 0), (0.2, 1), (0.8, 1), (1, 0)), t)
        return (0, -1.8 * over, 47.4 - 0.2 * over), 0, -1.5 * over
    return (0, 0, 47.4 + 0.2 * math.sin(math.tau * t)), 0, 0


def leg_swing(p, side):
    """Hip and knee of a leg on its way forward (forward kinematics): the hip leads, and the knee folds and unfolds behind it.
    It leaves and lands with the angles and the speeds the foot on the ground gives them."""
    duty = GAITS["walk"]["duty"]

    def held(q):
        return leg(q, side, True)[:2]

    e = 0.002
    out, home = held(duty), held(1.0)
    out_speed = [(b - a) / e for a, b in zip(held(duty - e), out)]
    home_speed = [(b - a) / e for a, b in zip(home, held(1.0 + e))]
    home_speed = [max(-250, min(250, speed)) for speed in home_speed]  # It gives a little as it takes the weight.
    x, long = (p - duty) / (1 - duty), 1 - duty
    angles = []
    for a, b, va, vb in zip(out, home, out_speed, home_speed):
        angles.append((2 * x ** 3 - 3 * x ** 2 + 1) * a + (x ** 3 - 2 * x ** 2 + x) * va * long
                      + (3 * x ** 2 - 2 * x ** 3) * b + (x ** 3 - x ** 2) * vb * long)
    fold = x ** 2 * (1 - x) ** 2 * 16
    return angles[0] + 26 * fold, angles[1] + 42 * fold


def leg(p, side, planted=False):
    """One leg at p of its own cycle, which begins as its heel lands: hip, knee, how far the toes point up, and whether it is down.
    side is 1 for the right."""
    gait = GAITS["walk"]
    t = p if side > 0 else p - 0.5
    middle, yaw, roll = hips(t, "walk")
    root = plus(middle, turned((0, side * HIP_ASIDE, 0), (("ahead", roll), ("up", yaw))))
    q = p % 1 if p >= 1 or not planted else p
    if q <= gait["duty"] or planted:
        ahead, up, pitch = foot_down(q, gait["duty"], gait["stride"])
        return (*bend_leg(ahead - root[0], root[2] - up), pitch, True)
    x = (q - gait["duty"]) / (1 - gait["duty"])
    return (*leg_swing(q, side), keys(((0, -34), (0.6, -14), (1, 14)), x), False)


def arm(t, doing, side):
    """An arm: shoulder forward and out, how far it is turned in, elbow, and the wrist forward and aside."""
    if doing == "walk":
        # It goes forward with the other leg.
        def swing(late):
            return -side * math.cos(math.tau * (t - late))
        return -3 + 17 * swing(0), 7, 0, 20 + 11 * swing(ELBOW_LATE), 6 * swing(WRIST_LATE), 3 * swing(WRIST_LATE)
    if doing == "attack":
        # Both fists go up over its head and come down together. The elbows open after the shoulders, and the wrists last.
        def at(marks, late):
            return keys(tuple((m if m in (0, 1) else m + late, value) for m, value in marks), t)
        return (at(((0, 0), (0.32, 120), (0.42, 120), (0.58, 38), (0.72, 38), (1, 0)), 0), at(((0, 7), (0.3, 22), (0.42, 22), (0.58, 4), (0.72, 4), (1, 7)), 0),
                at(((0, 0), (0.3, 20), (0.42, 20), (0.58, 16), (0.72, 16), (1, 0)), 0),
                at(((0, 14), (0.22, 124), (0.42, 124), (0.58, 22), (0.72, 22), (1, 14)), 0.03),
                at(((0, 0), (0.3, -18), (0.42, -18), (0.58, 14), (0.72, 14), (1, 0)), 0.05), 0)
    if doing == "idle" and side > 0:
        # It lifts a fist before its eyes, and turns it over.
        def raised(late, high):
            return keys(((0, 0), (0.28 + late, high), (0.68 + late, high), (1, 0)), t)
        look = keys(((0, 0), (0.4, 0), (0.48, 1), (0.56, -1), (0.64, 0), (1, 0)), t)
        return raised(0, 48), 7 + raised(0, 4), raised(0, 26), 14 + raised(0.03, 98), raised(0.06, 14) + 12 * look, 8 * look
    late = math.sin(math.tau * (t - 0.1)) if doing == "stand" else 0
    return 0, 7, 0, 14 + 0.8 * late, 0, 0


def pose(t, doing):
    """Its joints' places and angles at t, from 0 to 1 through a movement."""
    middle, yaw, roll = hips(t, doing)
    gait, breath = GAITS[doing], math.sin(math.tau * t) if doing == "stand" else 0
    chest = {"walk": CHEST_TURN * math.cos(math.tau * (t - 0.03)), "idle": keys(((0, 0), (0.25, -7), (0.7, -7), (1, 0)), t)}.get(doing, 0)
    lean = keys(((0, 1), (0.3, -9), (0.42, -9), (0.6, 24), (0.72, 24), (1, 1)), t) if doing == "attack" else gait["lean"] + 0.4 * breath
    if doing == "walk":
        lean += 1.2 * math.cos(2 * math.tau * (t - 0.05))
    # The head keeps looking where it goes: the neck takes back what the chest turns and leans.
    look = keys(((0, 0), (0.3, 16), (0.7, 16), (1, 0)), t) if doing == "idle" else 0.12 * chest
    nod = {"idle": keys(((0, 0), (0.3, 14), (0.7, 14), (1, 0)), t), "attack": keys(((0, 0), (0.3, -6), (0.42, -6), (0.6, 14), (0.72, 14), (1, 0)), t)}.get(doing, 0.15 * lean)
    hip_turns = (("ahead", roll), ("up", yaw))
    chest_turns = (("right", -lean), ("ahead", -0.3 * roll), ("up", chest))
    head_turns = (("right", -nod), ("up", look))
    waist = plus(middle, turned((0, 0, WAIST), hip_turns))
    neck = plus(waist, turned((0, 0, NECK_UP - WAIST), chest_turns))
    if doing == "walk":  # It keeps its head half as unsteady as its hips are.
        neck = (neck[0], neck[1] * 0.5, neck[2] - 0.5 * (middle[2] - 45.7))
    out = {"hips": middle, "hip_turns": hip_turns, "waist": waist, "chest_turns": chest_turns, "neck": neck, "head_turns": head_turns,
           "legs": {}, "arms": {}, "angles": {"waist_turn": chest - yaw, "waist_lean": lean, "neck_turn": look - chest, "neck_nod": nod - lean}}
    for side in (1, -1):
        root = plus(middle, turned((0, side * HIP_ASIDE, 0), hip_turns))
        aside = side * STANCE_ASIDE
        if doing == "walk":
            hip, knee, pitch, down = leg(t if side > 0 else t + 0.5, side)
            aside = side * (HIP_ASIDE - 1.0)
        else:
            hip, knee = bend_leg(-root[0], root[2] - ANKLE_UP)
            pitch, down = 0, True
        ahead, below = stretch_leg(hip, knee)
        ankle = (root[0] + ahead, aside, root[2] - below)
        part = THIGH * math.cos(math.radians(hip)) / below
        joint = (root[0] + THIGH * math.sin(math.radians(hip)), root[1] + (aside - root[1]) * part, root[2] - THIGH * math.cos(math.radians(hip)))
        out["legs"][side] = {"hip": root, "knee": joint, "ankle": ankle, "pitch": pitch, "down": down}
        shoulder = plus(waist, turned((0, side * SHOULDER_ASIDE, SHOULDER_UP - WAIST), chest_turns))
        forward, outward, inward, elbow, wrist, wrist_aside = arm(t, doing, side)
        upper = (("ahead", side * outward), ("right", forward), ("up", 0)) + chest_turns[2:]
        lower = (("right", elbow), ("up", -side * inward)) + upper
        hand = (("right", wrist), ("ahead", -side * wrist_aside)) + lower
        bend = plus(shoulder, turned((0, 0, -UPPER_ARM), upper))
        out["arms"][side] = {"shoulder": shoulder, "elbow": bend, "wrist": plus(bend, turned((0, 0, -FOREARM), lower)),
                             "upper_turns": upper, "lower_turns": lower, "hand_turns": hand}
        out["angles"].update({(name, side): value for name, value in (
            ("hip", hip), ("knee", knee), ("ankle", pitch - (hip - knee)), ("shoulder", forward), ("shoulder_out", outward),
            ("elbow", elbow), ("wrist", wrist), ("wrist_aside", wrist_aside))})
    return out


def resting(foot):
    """Where the heel and the ball of a foot are."""
    return [plus(foot["ankle"], turn((ahead, 0, -ANKLE_UP), "right", foot["pitch"])) for ahead in (-HEEL_BACK, BALL_AHEAD)]


def faults(doing):
    """What is wrong with a movement: joints past their limits, feet that slide or sink, joints that snap, ends that don't meet."""
    gait, found, fine = GAITS[doing], [], 240
    count, loops = gait["pictures"], doing in ("walk", "stand")
    poses = [pose(i / fine, doing) for i in range(fine + 1)]
    for i, now in enumerate(poses):
        for name, value in now["angles"].items():
            low, high = LIMITS[name if isinstance(name, str) else name[0]]
            if not low <= value <= high:
                found.append(f"{doing}: {name} is at {value:.0f} at {i / fine:.2f}, past its {low} to {high}")
        for side, foot in now["legs"].items():
            for spot in resting(foot):
                if spot[2] < -0.6:
                    found.append(f"{doing}: foot {side} is {-spot[2]:.1f} under the ground at {i / fine:.2f}")
            if foot["down"] and min(spot[2] for spot in resting(foot)) > 0.6:
                found.append(f"{doing}: foot {side} is off the ground at {i / fine:.2f}, when it should carry it")
    # The spot a foot rests on stays where it is on the ground, while the body goes on over it.
    shown = [pose(i / count, doing) for i in range(count + 1)] if loops else [pose(i / (count - 1), doing) for i in range(count)]
    part = 1 / count if loops else 1 / (count - 1)
    for i, (a, b) in enumerate(zip(shown, shown[1:])):
        for side in (1, -1):
            if not (a["legs"][side]["down"] and b["legs"][side]["down"]):
                continue
            slid = min(math.dist((p[0], p[1]), (q[0] + gait["stride"] * part, q[1]))
                       for p, q in zip(resting(a["legs"][side]), resting(b["legs"][side])))
            if slid > 0.75:
                found.append(f"{doing}: foot {side} slides {slid:.1f} pixels after picture {i + 1}")
    # Nothing jumps: between two moments a joint never turns much more than just before.
    for name in poses[0]["angles"]:
        line = [now["angles"][name] for now in poses]
        speeds = [b - a for a, b in zip(line, line[1:])]
        if loops:
            speeds.append(speeds[0])
        worst = max(abs(b - a) for a, b in zip(speeds, speeds[1:]))
        if worst > 1.6:
            found.append(f"{doing}: {name} snaps, {worst:.1f} degrees more from one moment to the next")
        if abs(line[-1] - line[0]) > 0.01:
            found.append(f"{doing}: {name} ends {line[-1] - line[0]:.1f} degrees from where it began")
    # What plays once begins and ends as it stands.
    if not loops:
        still = pose(0, "stand")["angles"]
        for name, value in poses[0]["angles"].items():
            if abs(value - still[name]) > 3:
                found.append(f"{doing}: {name} begins {value - still[name]:.1f} degrees from where it stands")
    if gait["stride"] and abs(gait["cadence"] * gait["time"] / 600 - 2) > 0.01:
        found.append(f"{doing}: {gait['cadence']} steps a minute are not two in {gait['time'] / 10} seconds")
    return found


def measures(doing):
    """The least and the most of every angle in a movement, for whoever changes it."""
    poses = [pose(i / 120, doing) for i in range(121)]
    return {name: (min(p["angles"][name] for p in poses), max(p["angles"][name] for p in poses)) for name in poses[0]["angles"]}


if __name__ == "__main__":
    for movement in GAITS:
        print(movement, GAITS[movement])
        for joint, (low, high) in measures(movement).items():
            if isinstance(joint, str) or joint[1] > 0:
                print(f"  {joint if isinstance(joint, str) else joint[0]}: {low:.0f} to {high:.0f}")
        for fault in faults(movement):
            print("  FAULT", fault)
