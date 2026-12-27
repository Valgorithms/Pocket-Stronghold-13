"""Give the creatures on four legs, eight legs and none to speak of their moving pictures.

BYOND shows the "movement" state of an icon by itself while a creature glides from tile to tile. A blow plays
"<state>_attack" once, and something to do between times "<state>_idle" or "<state>_look" (limb_creatures.dm). The dragon
breathes fire with "dragon_breath", and its own standing picture breathes in and out: the first frame of that is the one it is made from. Creatures on two legs with arms move on limbs
instead: see create_creature_masks.py.

Every frame is made out of the standing picture. A PLAN below says which boxes of it are legs, head and tail; these are
cut out, moved, and laid back over the body. Run it again after changing a standing picture; the states it made before
are replaced.

    python3 tools/sprites/create_creature_gaits.py [--preview folder]
"""
from math import cos, pi, sin
from pathlib import Path
import argparse
import sys

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))

import dmi  # noqa: E402

MOBS = ROOT / 'dwarfs/icons/mob'
SOUTH, NORTH, EAST, WEST = range(4)
FAR = 0.62    # the light on a far limb that is a copy of the near one


# ---- Taking a picture apart ----

class Puppet:
    """One view of a standing creature: its body, and the pieces cut out of it."""

    def __init__(self, picture):
        self.whole = picture
        self.body = picture.copy()
        self.pieces = {}

    def cut(self, name, *boxes, leave=0, stay=(), only=None, but=()):
        """Cuts out the boxes (x0, y0, x1, y1), both ends included. What is above row leave, or in one of the boxes of
        stay, is left on the body too, so that no hole shows where a limb joins it. only limits the piece to pixels of
        these colours, and but keeps those out of it."""
        piece = Image.new('RGBA', self.whole.size)
        for x0, y0, x1, y1 in boxes:
            for y in range(max(0, y0), min(self.whole.height, y1 + 1)):
                for x in range(max(0, x0), min(self.whole.width, x1 + 1)):
                    colour = self.body.getpixel((x, y))
                    if not colour[3] or (only and colour[:3] not in only) or colour[:3] in but:
                        continue
                    piece.putpixel((x, y), colour)
                    if y >= leave and not any(a <= x <= c and b <= y <= d for a, b, c, d in stay):
                        self.body.putpixel((x, y), (0, 0, 0, 0))
        self.pieces[name] = piece

    def copy(self, name, of, dx, dy=0, light=FAR, colour=None):
        """A limb of the far side that the picture doesn't show: that of the near side, darker or in one colour."""
        self.pieces[name] = Image.new('RGBA', self.whole.size)
        for y in range(self.whole.height):
            for x in range(self.whole.width):
                r, g, b, a = self.pieces[of].getpixel((x, y))
                if a and 0 <= x + dx < self.whole.width and 0 <= y + dy < self.whole.height:
                    self.pieces[name].putpixel((x + dx, y + dy), colour + (a,) if colour else (int(r * light), int(g * light), int(b * light), a))

    def frame(self, order, moves):
        """Lays the pieces over each other in this order, each as moves has it: name = function of a picture."""
        out = Image.new('RGBA', self.whole.size)
        for name in order:
            piece = self.body if name == 'body' else self.pieces[name]
            out.alpha_composite(moves[name](piece) if name in moves else piece)
        return out

    def healed(self, order, moves):
        """The same, and a crack of a pixel or two that opens between two pieces keeps the colour it had."""
        out = self.frame(order, moves)
        torn = out.copy()

        def solid(x, y):
            return 0 <= x < torn.width and 0 <= y < torn.height and torn.getpixel((x, y))[3]
        for y in range(out.height):
            for x in range(out.width):
                colour = self.whole.getpixel((x, y))
                if not colour[3] or torn.getpixel((x, y))[3]:
                    continue
                if any(any(solid(x - n * a, y - n * b) for n in (1, 2)) and any(solid(x + n * a, y + n * b) for n in (1, 2))
                       for a, b in ((1, 0), (0, 1), (1, 1), (1, -1))):
                    out.putpixel((x, y), colour)
        return out


# ---- Moving the pieces ----

def shifted(picture, offset):
    """The picture with every target pixel taken from offset(x, y), a place in it."""
    out = Image.new('RGBA', picture.size)
    source, target = picture.load(), out.load()
    for y in range(picture.height):
        for x in range(picture.width):
            a, b = offset(x, y)
            if 0 <= a < picture.width and 0 <= b < picture.height and source[a, b][3]:
                target[x, y] = source[a, b]
    return out


def slide(dx=0, dy=0):
    """Moves a piece, dy counted downwards."""
    dx, dy = round(dx), round(dy)
    return lambda picture: shifted(picture, lambda x, y: (x - dx, y - dy))


def leg(top, foot, dx, up=0, bend=0):
    """Swings a leg that hangs from row top: the foot dx pixels ahead and up pixels off the ground, the knee bend ahead."""
    up = round(up)
    low = foot - up
    middle = top + max(1, round((low - top) * 0.45))

    def offset(x, y):
        if y <= top:
            return x, y
        if y > low + 8:
            return x, -1
        share = min(1, (y - top) / max(1, low - top))
        return x - round(dx * share + bend * sin(pi * share)), y if y <= middle else y + up
    return lambda picture: shifted(picture, offset)


def fan(root, tip, dy, dx=0):
    """Moves a tail or a leg that points sideways from column root to column tip, more the further out."""
    def offset(x, y):
        share = max(0, min(1, (x - root) / (tip - root)))
        return x - round(dx * share), y - round(dy * share)
    return lambda picture: shifted(picture, offset)


def turn(angle, x, y, dx=0, dy=0):
    """Turns a piece on the point x, y, clockwise, and moves it."""
    c, s = cos(angle * pi / 180), sin(angle * pi / 180)

    def offset(a, b):
        a, b = a - x - dx, b - y - dy
        return round(x + c * a + s * b), round(y - s * a + c * b)
    return lambda picture: shifted(picture, offset)


def then(*moves):
    def both(picture):
        for move in moves:
            picture = move(picture)
        return picture
    return both


def step(t, reach, lift, still=0.6):
    """Where a foot is at a time of its round, 0 to 1: how far ahead of its middle, and how far off the ground."""
    t %= 1
    if t < still:
        return reach * (1 - 2 * t / still), 0
    u = (t - still) / (1 - still)
    return reach * -cos(pi * u), lift * sin(pi * u)


# ---- The creatures ----
# Each is a function of a view's picture and what it does ("walk", "attack", "idle", "look" and so on), which returns the frames.

STAND = 8
WALK = 8
STEPS = {'near_hind': 0, 'near_fore': 0.25, 'far_hind': 0.5, 'far_fore': 0.75}


def times(count):
    return [i / count for i in range(count)]


def goat(top, foot, legs, head, neck, front, graze, butt, scruff=None, reach=2.6, lift=2.4, tail=None):
    """legs: the boxes of each in the side view. head: its boxes, and neck the joint. front: the boxes of the two fore
    legs seen from ahead and from behind. graze: how far the head turns and comes down to do so, and butt how far it
    turns. scruff: the box of the back that slopes down with the neck. tail: its box side on, or None where the coat
    hides it, and the one that hangs down behind."""
    order = ('far_hind', 'far_fore', 'body', 'scruff', 'near_hind', 'near_fore', 'head')
    beside, behind = tail

    def side(picture, what):
        puppet = Puppet(picture)
        puppet.cut('head', *head)
        puppet.cut('scruff', *([scruff] if scruff else []))
        for name, boxes in legs.items():
            puppet.cut(name, *boxes, leave=26)
        frames = []
        if what == 'look':
            # It lifts its head and looks about, chews twice, and flicks its tail.
            names = order
            if beside:
                puppet.cut('tail', beside)
                names = ('tail',) + order
            for angle, dy, flick in LOOKS:
                moves = {'head': turn(angle, *neck, dy=dy)}
                if beside:
                    moves['tail'] = fan(beside[2] + 1, beside[0], -flick)
                frames.append(puppet.healed(names, moves))
        elif what == 'walk':
            for t in times(WALK):
                moves = {'head': slide(0, 0.8 + 0.8 * sin(4 * pi * t))}
                for name, start in STEPS.items():
                    dx, up = step(t + start, reach, lift)
                    moves[name] = leg(top, foot, dx, up)
                frames.append(puppet.frame(order, moves))
        elif what == 'attack':
            # The head goes down and back, and then the horns come up into whatever is there.
            for angle, dx in ((butt * 0.6, -1), (butt, -2), (butt, -1), (butt * 0.7, 0), (butt * 0.3, 0), (0, 0)):
                braced = leg(top, foot, -dx)
                moves = {'head': turn(angle, *neck, dx=dx), 'near_hind': braced, 'far_hind': braced}
                if scruff:
                    moves['scruff'] = fan(scruff[0] - 1, scruff[2] + 1, 3 * angle / butt)
                frames.append(puppet.frame(order, moves))
        else:
            angle, dy = graze
            for share, chew in ((0.5, 0), (1, 0), (1, 1), (1, 0), (1, 1), (1, 0), (1, 1), (0.5, 0)):
                moves = {'head': turn(angle * share, *neck, dy=dy * share - chew)}
                if scruff:
                    moves['scruff'] = fan(scruff[0] - 1, scruff[2] + 1, 0.8 * dy * share)
                frames.append(puppet.frame(order, moves))
        return frames

    def ahead(picture, what, facing):
        boxes, skull = front[facing]
        puppet = Puppet(picture)
        if skull:
            puppet.cut('head', *skull, leave=99 if facing == NORTH else 0)
        puppet.cut('right', *boxes[0], leave=26)
        puppet.cut('left', *boxes[1], leave=26)
        names = ('body', 'right', 'left') + (('head',) if skull else ())
        frames = []
        if what == 'look':
            if facing == NORTH:
                puppet.cut('tail', behind, leave=99)
                return [puppet.healed(names + ('tail',), {'tail': leg(behind[1], behind[3], dx)}) for dx in (1, 2, 1, -1, -2, -1, 1, 0)]
            return [puppet.healed(names, {'head': slide(dx, dy)}) for dx, dy in ((0, -1), (1, -1), (1, -1), (1, 0), (-1, -1), (-1, -1), (-1, 0), (0, 0))]
        if what == 'walk':
            for t in times(WALK):
                up = [step(t + start, 0, lift)[1] for start in (0, 0.5)]
                moves = {'right': leg(top, foot, 0, up[0]), 'left': leg(top, foot, 0, up[1])}
                if skull:
                    moves['head'] = slide(0, 0.8 + 0.8 * sin(4 * pi * t))
                frames.append(puppet.frame(names, moves))
        else:
            down = (2, 3, 3, 2, 1, 0) if what == 'attack' else (2, 4, 5, 4, 5, 4, 5, 2)
            for dy in down:
                frames.append(puppet.frame(names, {'head': slide(0, dy)} if skull else {}))
        return frames
    return side, ahead, ('walk', 'attack', 'idle', 'look')


# How far the head of a goat that looks about is turned up, how far it comes down, and how far its tail goes up.
LOOKS = ((-5, 0, 0), (-10, -1, 2), (-12, -1, -1), (-12, -1, 2), (-9, 0, -1), (-11, -1, 0), (-9, 0, 0), (-4, 0, 0))

RAM = goat(
    22, 31,
    dict(near_hind=[(3, 22, 8, 31)], far_hind=[(9, 24, 14, 31)], near_fore=[(15, 22, 20, 31)], far_fore=[(21, 22, 25, 31)]),
    head=[(16, 0, 31, 12), (24, 13, 31, 21)], neck=(18, 11),
    front={SOUTH: (([(10, 25, 15, 31)], [(16, 25, 21, 31)]), [(6, 0, 25, 9), (10, 10, 21, 16)]), NORTH: (([(11, 25, 15, 31)], [(17, 25, 21, 31)]), None)},
    graze=(30, 8), butt=34, scruff=(8, 0, 15, 12), tail=(None, (13, 9, 17, 20)))
EWE = goat(
    22, 31,
    dict(near_hind=[(5, 22, 7, 31), (8, 28, 9, 31)], far_hind=[(10, 27, 14, 31)], near_fore=[(15, 22, 19, 31), (20, 30, 20, 31)], far_fore=[(20, 22, 24, 29), (21, 30, 24, 31)]),
    head=[(20, 0, 31, 9), (15, 10, 31, 14), (24, 15, 31, 22)], neck=(19, 13),
    front={SOUTH: (([(10, 25, 15, 31)], [(16, 25, 21, 31)]), [(9, 4, 22, 9), (10, 10, 21, 16)]), NORTH: (([(11, 25, 15, 31)], [(17, 25, 21, 31)]), None)},
    graze=(34, 7), butt=36, scruff=(5, 0, 14, 14), tail=(None, (13, 9, 17, 20)))
KID = goat(
    24, 31,
    dict(near_hind=[(4, 24, 8, 31)], far_hind=[(9, 26, 13, 31)], near_fore=[(14, 24, 17, 31)], far_fore=[(18, 26, 22, 31)]),
    head=[(16, 0, 31, 15), (19, 16, 31, 18), (24, 19, 31, 21)], neck=(20, 19),
    front={SOUTH: (([(10, 25, 15, 31)], [(16, 25, 21, 31)]), [(0, 0, 31, 23)]), NORTH: (([(10, 26, 15, 31)], [(16, 26, 21, 31)]), None)},
    graze=(48, 6), butt=34, reach=2.4, tail=((0, 15, 3, 19), (14, 14, 17, 19)))


def hen(neck, head, base, near, far, face, nape):
    """neck: the joint. head: the boxes of head and neck, and base the bit of neck that stays on the body too. near, far:
    the legs in the side view. face, nape: the box of the head seen from
    ahead and from behind."""
    hip = (14, 26)
    # How far the neck and the body turn down, side on, and how far the head comes down seen from ahead.
    peck = ((30, 12, 2), (70, 34, 6), (78, 40, 8), (60, 34, 6), (78, 40, 8), (40, 20, 4), (10, 4, 1))

    def side(picture, what):
        puppet = Puppet(picture)
        puppet.cut('head', *head, stay=[base])
        puppet.cut('near', *near)
        puppet.cut('far', *far)
        order = ('far', 'near', 'body', 'head')
        frames = []
        if what == 'walk':
            for t in times(WALK):
                # The head waits while the body walks on under it, and is thrust ahead with every step.
                bob = round(1.2 * sin(4 * pi * t))
                (ndx, nup), (fdx, fup) = step(t, 2.4, 2), step(t + 0.5, 2.4, 2)
                frames.append(puppet.frame(order, {'head': slide(bob), 'near': leg(27, 31, ndx, nup), 'far': leg(27, 31, fdx, fup)}))
        elif what == 'look':
            # The head jerks from one place to the next and waits there.
            for angle, dx, dy in ((-12, 0, -1), (-12, 0, -1), (14, 1, 0), (14, 1, 0), (-6, -1, -1), (-6, -1, -1), (0, 0, 0)):
                frames.append(puppet.healed(order, {'head': turn(angle, *neck, dx=dx, dy=dy)}))
        else:
            for down, tip, _ in peck:
                frames.append(puppet.frame(order, {'head': then(turn(down, *neck), turn(tip, *hip)), 'body': turn(tip, *hip)}))
        return frames

    def ahead(picture, what, facing):
        puppet = Puppet(picture)
        puppet.cut('head', face if facing == SOUTH else nape)
        puppet.cut('right', (9, 28, 15, 31))
        puppet.cut('left', (16, 28, 23, 31))
        order = ('right', 'left', 'body', 'head') if facing == SOUTH else ('right', 'left', 'head', 'body')
        frames = []
        if what == 'walk':
            for t in times(WALK):
                moves = {name: leg(27, 31, 0, step(t + start, 0, 2)[1]) for name, start in (('right', 0), ('left', 0.5))}
                moves['head'] = slide(0, 0.6 + 0.6 * sin(4 * pi * t))
                frames.append(puppet.frame(order, moves))
        elif what == 'look':
            for dx, dy in ((1, -1), (1, -1), (-1, -1), (-1, -1), (1, 0), (1, 0), (0, 0)):
                frames.append(puppet.healed(order, {'head': slide(dx, dy)}))
        else:
            for _, _, dy in peck:
                frames.append(puppet.frame(order, {'head': slide(0, dy if facing == SOUTH else dy * 0.6)}))
        return frames
    return side, ahead, ('walk', 'idle', 'look')


def chick():
    def side(picture, what):
        puppet = Puppet(picture)
        puppet.cut('near', (13, 30, 15, 31))
        puppet.copy('far', 'near', 1)
        order = ('far', 'near', 'body')
        if what == 'walk':
            return [puppet.frame(order, {'body': slide(0, -(i % 4 >= 2)), 'near': slide(*(round(v) for v in (step(t, 1.6, 0)[0], -step(t, 0, 1)[1]))),
                                         'far': slide(*(round(v) for v in (step(t + 0.5, 1.6, 0)[0], -step(t + 0.5, 0, 1)[1])))})
                    for i, t in enumerate(times(WALK))]
        return [puppet.frame(order, {'body': turn(angle, 14, 29)}) for angle in (18, 40, 50, 36, 50, 24, 0)]

    def ahead(picture, what, facing):
        puppet = Puppet(picture)
        puppet.cut('right', (12, 30, 13, 31))
        puppet.cut('left', (18, 30, 19, 31))
        order = ('right', 'left', 'body')
        if what == 'walk':
            return [puppet.frame(order, {'body': slide(round(sin(2 * pi * t)), -(i % 4 >= 2)), 'right': slide(0, -(2 <= i < 4)), 'left': slide(0, -(6 <= i))})
                    for i, t in enumerate(times(WALK))]
        return [puppet.frame(order, {'body': slide(0, dy)}) for dy in (1, 2, 3, 2, 3, 1, 0)]
    return side, ahead, ('walk', 'idle')


def cat(top, legs, tail, back_tail, front, reach, lift, head, face):
    """legs: as for goats. tail, back_tail: its boxes side on and seen from behind, and the columns of its root and tip.
    head: its box side on, and the joint of the neck. face: the box of the head seen from ahead and from behind."""
    order = ('tail', 'far_hind', 'far_fore', 'body', 'near_hind', 'near_fore')
    flick = (0, 1.5, 3, 2, -1, -2, 1, 2.5, 0)

    def side(picture, what):
        puppet = Puppet(picture)
        boxes, root, tip = tail
        puppet.cut('tail', *boxes)
        for name, held in legs.items():
            puppet.cut(name, *held, leave=30)
        if what == 'look':
            box, neck = head
            puppet.cut('head', box, stay=[(box[0], box[3] - 1, neck[0] + 1, box[3])])
            return [puppet.healed(order + ('head',), {'head': turn(angle, *neck, dy=dy)}) for angle, dy in GLANCES]
        if what != 'walk':
            return [puppet.frame(order, {'tail': fan(root, tip, -dy)}) for dy in flick]
        frames = []
        for t in times(WALK):
            moves = {'body': slide(0, 0.5 - 0.6 * cos(4 * pi * t)), 'tail': fan(root, tip, 1.5 * sin(2 * pi * t))}
            for name, start in STEPS.items():
                moves[name] = leg(top, 31, *step(t + start, reach, lift))
            frames.append(puppet.frame(order, moves))
        return frames

    def ahead(picture, what, facing):
        puppet = Puppet(picture)
        names = ('body', 'right', 'left')
        if facing == NORTH and back_tail:
            boxes, root, tip = back_tail
            puppet.cut('tail', *boxes)
            names = ('body', 'right', 'left', 'tail')
        puppet.cut('right', *front[0], leave=30)
        puppet.cut('left', *front[1], leave=30)
        frames = []
        if what == 'look':
            puppet.cut('head', face, stay=[(face[0] + 2, face[3], face[2] - 2, face[3])])
            return [puppet.healed(names + ('head',), {'head': slide(dx)}) for dx in (0, 1, 1, 1, 0, -1, -1, 0)]
        if what != 'walk':
            for dy in flick:
                frames.append(puppet.frame(names, {'tail': fan(root, tip, -dy)} if 'tail' in names else {'body': slide(0, dy > 2)}))
            return frames
        for t in times(WALK):
            moves = {name: leg(top, 31, 0, step(t + start, 0, lift)[1]) for name, start in (('right', 0), ('left', 0.5))}
            moves['body'] = slide(0, 0.5 - 0.6 * cos(4 * pi * t))
            if 'tail' in names:
                moves['tail'] = fan(root, tip, 1.5 * sin(2 * pi * t))
            frames.append(puppet.frame(names, moves))
        return frames
    return side, ahead, ('walk', 'idle', 'look')


# How far the head of a cat that looks about is turned up, and how far it comes down.
GLANCES = ((-8, 0), (-14, -1), (-14, -1), (-14, -1), (-4, 0), (8, 0), (8, 0), (0, 0))


def furmogus():
    """It rocks along on two stumps."""
    blow = (-6, -10, 0, 9, 9, 4, 0)

    def side(picture, what):
        puppet = Puppet(picture)
        if what == 'walk':
            return [puppet.frame(('body',), {'body': turn(5 * sin(2 * pi * t), 19, 30, dy=-abs(round(1.6 * sin(2 * pi * t))))}) for t in times(WALK)]
        return [puppet.frame(('body',), {'body': turn(angle, 19, 30)}) for angle in blow]

    def ahead(picture, what, facing):
        puppet = Puppet(picture)
        if what == 'walk':
            return [puppet.frame(('body',), {'body': turn(7 * sin(2 * pi * t), 16 + 4 * sin(2 * pi * t), 28)}) for t in times(WALK)]
        return [puppet.frame(('body',), {'body': slide(0, angle / 3)}) for angle in blow]
    return side, ahead, ('walk', 'attack')


def spider():
    # Side on: the three legs that show, rear to front, with the knee above the body and the shin below it.
    shins = dict(rear=((1, 19, 6, 28), 17, 28, 0), middle=((8, 18, 12, 29), 17, 29, 0.5), fore=((15, 19, 20, 29), 18, 29, 0.25))
    knees = dict(rear=(3, 3, 6, 9), middle=(10, 4, 13, 8), fore=(15, 7, 18, 11))
    # From ahead and behind: the left three from top to bottom, and the right ones their mirror image.
    seen = {SOUTH: ([(0, 4, 9, 9), (0, 10, 4, 11), (0, 12, 3, 15)], [(4, 10, 9, 15), (0, 16, 4, 19)], [(5, 16, 9, 19), (3, 20, 9, 26)]),
            NORTH: ([(3, 5, 9, 10)], [(3, 11, 9, 14), (1, 15, 4, 19)], [(5, 15, 9, 19), (2, 20, 9, 26)])}

    def side(picture, what):
        puppet = Puppet(picture)
        for name in shins:
            puppet.cut(name, shins[name][0], leave=20)
            puppet.cut(name + ' knee', knees[name], leave=99)
        order = ('body', 'rear knee', 'middle knee', 'fore knee', 'rear', 'middle', 'fore')

        def pose(feet, body=0):
            moves = {'body': slide(body)}
            for name, (dx, up) in feet.items():
                _, top, foot, _ = shins[name]
                moves[name] = then(leg(top, foot, dx - body, up), slide(body))
                moves[name + ' knee'] = slide(body, -min(1, up))
            return puppet.frame(order, moves)
        still = dict.fromkeys(shins, (0, 0))
        if what == 'walk':
            return [pose({name: step(t + shins[name][3], 2.2, 3) for name in shins}) for t in times(WALK)]
        if what == 'attack':
            # It rears up on the hind legs and comes down with the fore ones.
            return [pose(dict(still, fore=fore), body) for body, fore in ((-1, (1, 3)), (-2, (3, 7)), (-1, (4, 7)), (2, (4, 2)), (2, (2, 0)), (0, (0, 0)))]
        return [pose(dict(still, **{name: (1, up)})) for name, up in (('fore', 2), ('fore', 0), ('fore', 2), ('fore', 0), ('rear', 2), ('rear', 0), ('fore', 0))]

    def ahead(picture, what, facing):
        puppet = Puppet(picture)
        names = []
        for i, boxes in enumerate(seen[facing]):
            puppet.cut(f'left {i}', *boxes)
            puppet.cut(f'right {i}', *[(31 - c, b, 31 - a, d) for a, b, c, d in boxes])
            names += [f'left {i}', f'right {i}']
        order = names + ['body']
        fore = 2 if facing == SOUTH else 0
        towards = 1 if facing == SOUTH else -1

        def pose(feet, body=0):
            moves = {'body': slide(0, body * towards)}
            for name in names:
                dy = feet.get(name, 0)
                root, tip = (9, 1) if name.startswith('left') else (22, 30)
                moves[name] = fan(root, tip, dy)
            return puppet.frame(order, moves)
        frames = []
        if what == 'walk':
            for t in times(WALK):
                feet = {}
                for i in range(3):
                    for name, start in ((f'left {i}', 0), (f'right {i}', 0.5)):
                        way, up = step(t + start + 0.5 * (i % 2), 1.6, 2)
                        feet[name] = way * towards - up
                frames.append(pose(feet))
        elif what == 'attack':
            for body, dy in ((-1, -3), (-1, -5), (0, -5), (2, 0), (2, 2), (0, 0)):
                frames.append(pose({f'left {fore}': dy, f'right {fore}': dy}, body))
        else:
            for name, dy in (('left', -2), ('left', 0), ('left', -2), ('left', 0), ('right', -2), ('right', 0), ('right', 0)):
                frames.append(pose({f'{name} {fore}': dy}))
        return frames
    return side, ahead


def dragon():
    shade = (66, 76, 110)

    def side(picture, what):
        puppet = Puppet(picture)
        # The near legs, which join the body above, and then what shows of the far ones: those are drawn anew behind it.
        puppet.cut('near_fore', (61, 50, 70, 61), (61, 62, 72, 64), (61, 65, 75, 68), (64, 69, 84, 79), leave=62, but=[shade])
        puppet.cut('near_hind', (30, 58, 41, 64), (30, 65, 41, 71), (30, 72, 50, 79), leave=64, but=[shade])
        puppet.cut('rest', (70, 55, 86, 75), (28, 55, 36, 70), (38, 66, 50, 76), only=[shade])
        puppet.cut('rest', (37, 65, 50, 79), (62, 65, 86, 79))
        puppet.copy('far_fore', 'near_fore', 4, -5, colour=shade)
        puppet.copy('far_hind', 'near_hind', 3, -5, colour=shade)
        puppet.cut('gum', (94, 53, 108, 57), leave=99)
        puppet.cut('jaw', (80, 47, 93, 56), (94, 53, 108, 60), stay=[(80, 47, 93, 53)])
        puppet.copy('mouth', 'gum', 0, colour=(93, 43, 51))
        puppet.cut('head', (72, 0, 111, 60))
        puppet.cut('tail', (0, 34, 27, 62))
        puppet.cut('wing', (39, 14, 56, 29), stay=[(50, 24, 56, 29)])
        order = ('far_hind', 'far_fore', 'tail', 'body', 'wing', 'mouth', 'jaw', 'head', 'near_hind', 'near_fore')
        tops = dict(near_hind=(56, 79), near_fore=(48, 79), far_hind=(51, 74), far_fore=(43, 74))

        def pose(feet, head=0, tail=0, wing=0, bite=0):
            nod = fan(72, 111, head)
            moves = {'head': nod, 'jaw': then(turn(bite, 82, 48), nod), 'mouth': then(turn(bite * 0.35, 82, 48), nod), 'tail': fan(28, 1, tail), 'wing': turn(wing, 57, 28)}
            for name, (dx, up) in feet.items():
                moves[name] = leg(*tops[name], dx, up)
            return puppet.frame(order, moves)
        if what == 'walk':
            return [pose({name: step(t + start, 6, 6) for name, start in STEPS.items()}, head=1.6 * sin(4 * pi * t), tail=3 * sin(2 * pi * t),
                         wing=5 * sin(2 * pi * t)) for t in times(WALK)]
        if what == 'attack':
            return [pose({}, *moment) for moment in ((-4, 1, 8, 6), (-8, 3, 14, 16), (-7, 3, 14, 20), (3, 0, 4, 18), (5, -2, 0, 0), (2, -1, 0, 0), (0, 0, 0, 0))]
        if what == 'breath':
            # It draws its head back to take in air, and then blows with its jaws wide open.
            return [pose({}, *moment) for moment in ((-3, 1, 6), (-7, 2, 12, 2), (-9, 3, 16, 4), (-2, 1, 10, 16), (2, 0, 6, 20), (1, -1, 5, 20),
                                                     (3, -1, 4, 19), (1, 0, 3, 20), (2, 0, 2, 17), (1, 0, 1, 6), (0, 0, 0, 0))]
        if what == 'stand':
            return [picture] + [pose({}, 1.3 * sin(2 * pi * t), 3 * sin(2 * pi * (t - 0.15)) + 2.4, 4 * sin(2 * pi * t)) for t in times(STAND)[1:]]
        if what == 'look':
            return [pose({}, *moment) for moment in ((-2, 1), (-5, 1, 1), (-6, 0, 2), (-6, -2, 2), (-4, -3, 1), (1, -1), (4, 1), (4, 2, 0, 5), (3, 1, 0, 3), (0, 0))]
        return [pose({}, *moment) for moment in ((0, 1), (1, 2), (2, 3, 2), (2, 2, 4), (1, 0, 4), (0, -1, 2), (0, 0))]

    def ahead(picture, what, facing):
        puppet = Puppet(picture)
        if facing == SOUTH:
            legs = dict(right=([(40, 58, 49, 69), (39, 69, 53, 74)], 55, 74), left=([(57, 60, 65, 70), (55, 71, 71, 79)], 55, 79))
            boxes, root, tip = (81, 28, 111, 51), 80, 97
        else:
            legs = dict(right=([(36, 65, 54, 79)], 60, 79), left=([(65, 64, 82, 79)], 60, 79))
            boxes, root, tip = (0, 50, 37, 64), 38, 15
        for name, (held, _, _) in legs.items():
            puppet.cut(name, *held, leave=held[0][1] + 4)
        puppet.cut('tail', boxes)
        order = ('tail', 'body', 'right', 'left')

        def pose(ups=(0, 0), body=0, tail=0):
            moves = {'body': slide(0, body), 'tail': fan(root, tip, tail)}
            for (name, (_, top, foot)), up in zip(legs.items(), ups):
                moves[name] = leg(top, foot, 0, up)
            return puppet.frame(order, moves)
        if what == 'walk':
            frames = []
            for t in times(WALK):
                ups = []
                for (name, (_, _, foot)), start in zip(legs.items(), (0, 0.5)):
                    way, up = step(t + start, 2.5, 5)
                    # A foot that is ahead stands lower in the picture, or higher when it is seen from behind.
                    ups.append(max(foot - 79, up + (-way if facing == SOUTH else way) + (0 if foot < 79 else 2.5)))
                frames.append(pose(ups, 0.5 - 0.6 * cos(4 * pi * t), 3 * sin(2 * pi * t)))
            return frames
        if what == 'attack':
            towards = 1 if facing == SOUTH else -0.5
            return [pose(body=dy * towards, tail=tail) for dy, tail in ((-1, 2), (-3, 4), (-3, 5), (3, 0), (4, -3), (2, -1), (0, 0))]
        if what == 'breath':
            towards = 1 if facing == SOUTH else -0.5
            return [pose(body=dy * towards, tail=tail) for dy, tail in ((-1, 1), (-3, 3), (-4, 4), (1, 3), (3, 1), (2, 0), (3, -1), (2, -1), (3, -1), (1, 0), (0, 0))]
        if what == 'stand':
            return [picture] + [pose(body=0.6 - 0.6 * cos(2 * pi * t), tail=3 * sin(2 * pi * t)) for t in times(STAND)[1:]]
        if what == 'look':
            return [pose(body=dy, tail=tail) for dy, tail in ((0, 1), (-1, 3), (-1, 4), (-1, 2), (0, -1), (0, -3), (0, -4), (0, -2), (0, -1), (0, 0))]
        return [pose(tail=tail) for tail in (1, 2, 3, 2, 0, -1, 0)]
    return side, ahead, ('stand', 'walk', 'attack', 'breath', 'idle', 'look')


BROWN_HEN = hen((18, 18), [(16, 0, 31, 16), (18, 17, 31, 18)], (16, 15, 20, 18), [(11, 28, 14, 31)], [(15, 28, 19, 31)], (14, 0, 21, 16), (8, 0, 20, 14))
WHITE_HEN = hen((20, 18), [(17, 0, 31, 15), (20, 16, 23, 17)], (16, 14, 22, 17), [(11, 28, 13, 29), (13, 30, 15, 31)], [(15, 28, 17, 29), (16, 30, 20, 31)], (17, 0, 23, 16), (8, 0, 14, 15))
CAT = cat(
    26, dict(near_hind=[(12, 27, 14, 31)], far_hind=[(10, 28, 11, 31)], near_fore=[(23, 27, 25, 31)], far_fore=[(21, 28, 22, 31)]),
    tail=([(0, 22, 8, 29)], 9, 1), back_tail=([(4, 25, 9, 29)], 11, 6), front=([(12, 28, 15, 31)], [(16, 28, 20, 31)]), reach=2.4, lift=1.8,
    head=((21, 14, 31, 23), (22, 21)), face=(11, 15, 22, 23))
KITTEN = cat(
    27, dict(near_hind=[(13, 28, 14, 31)], far_hind=[(11, 29, 12, 31)], near_fore=[(20, 28, 21, 31)], far_fore=[(18, 29, 19, 31)]),
    tail=([(4, 25, 9, 30)], 10, 6), back_tail=None, front=([(13, 28, 15, 31)], [(16, 28, 19, 31)]), reach=1.8, lift=1.6,
    head=((18, 20, 31, 27), (19, 25)), face=(13, 21, 20, 26))


CREATURES = {
    'goat_brown_m': ('animals.dmi', RAM), 'goat_blue_m': ('animals.dmi', RAM),
    'goat_brown_f': ('animals.dmi', EWE), 'goat_blue_f': ('animals.dmi', EWE),
    'goat_brown_baby': ('animals.dmi', KID), 'goat_blue_baby': ('animals.dmi', KID),
    'sheep_m': ('animals.dmi', RAM), 'sheep_m_shorn': ('animals.dmi', RAM), 'sheep_f': ('animals.dmi', EWE), 'sheep_f_shorn': ('animals.dmi', EWE),
    'sheep_lamb': ('animals.dmi', KID),
    'chicken_brown': ('animals.dmi', BROWN_HEN), 'chicken_white': ('animals.dmi', WHITE_HEN), 'chicken_baby': ('animals.dmi', chick()),
    'cat': ('animals.dmi', CAT), 'kitten': ('animals.dmi', KITTEN), 'furmogus': ('animals.dmi', furmogus()),
    'spider': ('hostile.dmi', spider()), 'dragon': ('112x80.dmi', dragon()),
}
# How long a frame lasts, in tenths of a second.
DELAYS = {'stand': 2, 'walk': 0.6, 'attack': 0.7, 'breath': 0.7, 'idle': 2, 'look': 2.5}
SLOWER = {'dragon': 1.8}


def frames_of(state, side, ahead, what):
    """The frames of all four views in the order a state holds them."""
    views = [state.frames[d] for d in (SOUTH, NORTH, EAST, WEST)]
    south, north, east = ahead(views[SOUTH], what, SOUTH), ahead(views[NORTH], what, NORTH), side(views[EAST], what)
    west = [ImageOps.mirror(frame) for frame in side(ImageOps.mirror(views[WEST]), what)]
    return [frame for four in zip(south, north, east, west) for frame in four], len(east)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--preview', help='a folder to put enlarged strips of the frames in instead of changing the icons')
    parser.add_argument('--only', help='the creatures to draw, with commas between')
    options = parser.parse_args()
    sheets = {}
    for name, (icon, (side, ahead, *more)) in CREATURES.items():
        if options.only and name not in options.only.split(','):
            continue
        sheet = sheets.setdefault(icon, dmi.Dmi.from_file(str(MOBS / icon)))
        standing = next(state for state in sheet.states if state.name == name and not state.movement)
        moving = None
        for what in more[0] if more else ('walk', 'attack', 'idle'):
            label = name if what == 'walk' else f'{name}_{what}'
            frames, count = frames_of(standing, side, ahead, what)
            if options.preview:
                preview(Path(options.preview) / f'{name}_{what}.png', frames, count)
                continue
            if what == 'stand':
                moving = frames
                continue
            old = [state for state in sheet.states if state.name == label and state is not standing and state.movement == (what == 'walk')]
            for state in old:
                sheet.states.remove(state)
            state = sheet.state(label, dirs=4, movement=what == 'walk', loop=dmi.LOOP_UNLIMITED if what == 'walk' else dmi.LOOP_ONCE)
            state.frames = frames
            state.delays = [round(DELAYS[what] * SLOWER.get(name, 1), 2)] * count
        if moving:
            standing.frames = moving
            standing.delays = [round(DELAYS['stand'] * SLOWER.get(name, 1), 2)] * (len(moving) // 4)
    if not options.preview:
        for icon, sheet in sheets.items():
            sheet.to_file(str(MOBS / icon))


def preview(path, frames, count):
    size, zoom = frames[0].size, 5 if frames[0].width < 64 else 2
    strip = Image.new('RGB', (count * (size[0] * zoom + 4), 3 * (size[1] * zoom + 4)), (70, 90, 60))
    for i in range(count):
        for row, view in enumerate((EAST, SOUTH, NORTH)):
            frame = frames[i * 4 + view]
            frame = frame.resize((size[0] * zoom, size[1] * zoom), Image.NEAREST)
            strip.paste(frame, (i * (size[0] * zoom + 4), row * (size[1] * zoom + 4)), frame)
    strip.save(path)


if __name__ == '__main__':
    main()
