"""What the beasts that move by a skeleton share: turns, joints that bend, and the checks on how they move.

Lengths are pixels of the picture and angles degrees. A place is (ahead, right, up) from the ground under the beast. A pose is a
dictionary with "angles", each joint's angle by its name, and "legs": where each foot's "ankle" is, how far its toes point up
("pitch") and whether it is "down".
"""

import math

TILE = 32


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


def on_toes(ankle, pitch, up, ball, tip):
    """Puts what is described from an ankle where its foot is. up is how high the ankle stands, and ball and tip are how far
    ahead of it the foot rests and ends. The toes bend at the ball as the heel lifts, so that they never dip into the ground."""
    high = plus(ankle, turn((ball, 0, -up), "right", pitch))[2]
    toes = max(pitch, -math.degrees(math.asin(min(1.0, max(0.0, high / (tip - ball))))))

    def place(point):
        a, r, u = point
        if a > ball:
            ahead, _, above = turn((a - ball, 0, u + up), "right", toes - pitch)
            a, u = ball + ahead, above - up
        return plus(ankle, turn((a, r, u), "right", pitch))

    return place


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * x * (x * (6 * x - 15) + 10)


def keys(marks, t):
    """The value at t between marks of (t, value), standing still at each of them."""
    for (a, before), (b, after) in zip(marks, marks[1:]):
        if t <= b:
            return before + (after - before) * smooth((t - a) / (b - a))
    return marks[-1][1]


def bend(ahead, down, upper, lower):
    """The first joint's angle and the second's bend for a limb that ends so far ahead of its root and below it (inverse
    kinematics). It bends as a knee does, and a limb that bends as an elbow does is the same one seen the other way round."""
    reach = min(math.hypot(ahead, down), upper + lower - 0.02)
    fold = 180 - math.degrees(math.acos((upper ** 2 + lower ** 2 - reach ** 2) / (2 * upper * lower)))
    behind = math.degrees(math.acos((upper ** 2 + reach ** 2 - lower ** 2) / (2 * upper * reach)))
    return math.degrees(math.atan2(ahead, down)) + behind, fold


def stretch(first, second, upper, lower):
    """How far ahead of its root and below it a limb ends (forward kinematics)."""
    a, b = math.radians(first), math.radians(first - second)
    return upper * math.sin(a) + lower * math.sin(b), upper * math.cos(a) + lower * math.cos(b)


def swing(p, duty, held, folds, fastest=250):
    """The joints of a limb on its way forward (forward kinematics): the first leads, and the others fold and unfold behind it.
    held gives them while the foot is down. It leaves and lands with the angles and the speeds they have there."""
    e = 0.002
    out, home = held(duty), held(1.0)
    out_speed = [(b - a) / e for a, b in zip(held(duty - e), out)]
    home_speed = [(b - a) / e for a, b in zip(home, held(1.0 + e))]
    home_speed = [max(-fastest, min(fastest, speed)) for speed in home_speed]  # It gives a little as it takes the weight.
    x, long = (p - duty) / (1 - duty), 1 - duty
    fold = x ** 2 * (1 - x) ** 2 * 16
    return tuple((2 * x ** 3 - 3 * x ** 2 + 1) * a + (x ** 3 - 2 * x ** 2 + x) * va * long
                 + (3 * x ** 2 - 2 * x ** 3) * b + (x ** 3 - x ** 2) * vb * long + most * fold
                 for a, b, va, vb, most in zip(out, home, out_speed, home_speed, folds))


def find_faults(doing, gait, pose, limits, resting):
    """What is wrong with a movement: joints past their limits, feet that slide or sink, joints that snap, ends that don't meet.
    resting gives the spots of a foot that can carry it."""
    found, fine = [], 240
    count, loops = gait["pictures"], doing in ("walk", "stand")
    poses = [pose(i / fine, doing) for i in range(fine + 1)]
    for i, now in enumerate(poses):
        for name, value in now["angles"].items():
            low, high = limits[name if isinstance(name, str) else name[0]]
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
        for side in a["legs"]:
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
    if gait["stride"]:
        feet = len(poses[0]["legs"])
        if abs(gait["cadence"] * gait["time"] / 600 - feet) > 0.01:
            found.append(f"{doing}: {gait['cadence']} steps a minute are not {feet} in {gait['time'] / 10} seconds")
        if abs(gait["stride"] / gait["time"] - TILE / gait["tile"]) > 0.01:
            found.append(f"{doing}: a stride of {gait['stride']} in {gait['time'] / 10} seconds is not how fast the game moves it")
    return found


def measures(doing, pose):
    """The least and the most of every angle in a movement, for whoever changes it."""
    poses = [pose(i / 120, doing) for i in range(121)]
    return {name: (min(p["angles"][name] for p in poses), max(p["angles"][name] for p in poses)) for name in poses[0]["angles"]}


def report(gaits, pose, faults):
    for doing, gait in gaits.items():
        print(doing, gait)
        for joint, (low, high) in measures(doing, pose).items():
            if isinstance(joint, str) or 1 in joint:
                print(f"  {joint if isinstance(joint, str) else ' '.join(map(str, joint[:-1]))}: {low:.0f} to {high:.0f}")
        for fault in faults(doing):
            print("  FAULT", fault)
