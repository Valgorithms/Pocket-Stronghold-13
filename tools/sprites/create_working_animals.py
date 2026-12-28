"""Draw the working animals: dogs, pigs, cattle and horses, with their young, their dead and what they carry.

The standing pictures and the walks and gallops are Civ13's (icons/mob/animal*.dmi and icons/mob/gaits/), our own game.
Here they get coats of their own: the wolves of Civ13 become dogs, its cattle are brown all over and bigger than a goat,
and its horses are drawn at the size of a dwarf's world. What they do between times (graze, root, look about, butt and
bite) is made out of the standing picture as in create_creature_gaits.py. Saddles, packs and the war dog's coat are painted here, frame by
frame, so that they stay on the back that carries them.

    dwarfs/icons/mob/working_animals.dmi   dogs and pigs, 32x32
    dwarfs/icons/mob/big_animals.dmi       cattle and horses, 64x64
    dwarfs/icons/items/animal_gear.dmi     their hides, a saddle and pack bags

Every animal has a standing state, a "movement" state of the same name that BYOND plays while it glides, and the same
pair again as "<state>_run". A horse has "<state>_front" as well: what of it stands before its rider.

Run from the repository root, with a Civ13 checkout at hand:
    python3 tools/sprites/create_working_animals.py --civ13 ../Civ13
"""
from pathlib import Path
import argparse
import sys

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
sys.path.insert(0, str(ROOT / 'tools/sprites'))

import dmi  # noqa: E402
from create_creature_gaits import Puppet, slide, turn  # noqa: E402

SOUTH, NORTH, EAST, WEST = range(4)
CLEAR = (0, 0, 0, 0)


def colours(text):
    return [tuple(int(word[i:i + 2], 16) for i in (0, 2, 4)) for word in text.split()]


# ---- Coats, dark to light ----

DOGS = {
    'brown': colours('2a1c15 4b3323 6e4b31 8f6844 b18a5f d3b68c'),
    'grey': colours('211f22 3b383b 59555a 78736f 98928a c2bbad'),
    'tan': colours('3a2a1d 6b5036 94744c b8966a d4b88c ecdcbc'),
}
CATTLE = {
    'red': colours('29120b 482113 69331a 8b4a22 aa6432 c98a50'),
    'dun': colours('33241a 5a4129 7f6040 a18159 bf9f74 dcc49a'),
}
BULLS = {
    'red': colours('1f0f0a 381a10 552915 743c1c 8f5129 ac7040'),
    'dun': colours('241a14 41301f 5e4731 7b6143 987c58 b89c74'),
}
PIGS = {
    'pink': None,
    'dark': colours('33211b 543930 755247 936d5c ae8a75 cbab94'),
}
HORN = colours('4a4034 7d7059 aa9c7c d3c6a3')
HOOF = colours('1b1614 2e2723 453c35 5e534a')
UDDER = colours('c99a8c b38073')
EYE = (22, 14, 10)
MUZZLE = colours('7a5a49 a28370')

LEATHER = colours('2b1a10 4a2e1a 6b4526 8a5e36 a97b4b')
CLOTH = colours('2f2a24 5a5040 7c7059 9d9073 bdb193')
BLANKET = colours('2c3038 434a55 5d6672')
IRON = colours('3a3d42 6d7278 a3a8ac')


def light(colour):
    return colour[0] * 0.3 + colour[1] * 0.59 + colour[2] * 0.11


def grey(colour):
    return max(colour[:3]) - min(colour[:3]) < 14


def ramped(value, low, high, ramp):
    """The colour of ramp for a light between low and high."""
    share = (value - low) / (high - low)
    return ramp[max(0, min(len(ramp) - 1, int(share * len(ramp))))] + (255,)


def each(picture, paint):
    """A copy with paint(x, y, colour) for every solid pixel, and none of the shadows on the ground."""
    out = Image.new('RGBA', picture.size)
    source, target = picture.load(), out.load()
    for y in range(picture.height):
        for x in range(picture.width):
            colour = source[x, y]
            if colour[3] >= 160:
                target[x, y] = paint(x, y, colour)
    return out


def dog(ramp):
    def paint(x, y, colour):
        r, g, b, _ = colour
        if min(r, g) - b > 30:    # the yellow eyes of a wolf
            return EYE + (255,) if r > 180 else ramp[2] + (255,)
        return ramped(light(colour), 46, 226, ramp)
    return lambda picture: each(picture, paint)


def cow(ramp, udder=UDDER):
    """One coat all over, with the udder and the horns in colours of their own. A white patch of Civ13's cow is only a shade
    lighter here than a black one."""
    tones = {0xfe: 4, 0xeb: 4, 0xc1: 2, 0xb1: 2, 0x43: 3, 0x2a: 2, 0x19: 1}

    def coat(picture):
        def edge(x, y):
            return any(not (0 <= a < picture.width and 0 <= b < picture.height) or picture.getpixel((a, b))[3] < 160
                       for a, b in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)))

        def paint(x, y, colour):
            r, g, b, _ = colour
            if b - g > 25 and r > 200:
                return udder[r < 249] + (255,)
            if r - g > 25:    # a horn, or a spot of red
                return (HORN[2] if y < 20 else ramp[3]) + (255,)
            tone = tones[min(tones, key=lambda known: abs(known - r))]
            if y >= picture.height - 3 and tone < 4:
                return HOOF[1 if tone < 3 else 2] + (255,)
            return ramp[0 if tone == 1 and edge(x, y) else tone] + (255,)
        return each(picture, paint)
    return coat


def pig(ramp):
    if not ramp:
        return lambda picture: each(picture, lambda x, y, colour: colour)

    def paint(x, y, colour):
        if light(colour) > 235 or (grey(colour) and light(colour) > 150):
            return HORN[3] + (255,)    # tusks
        return ramped(light(colour), 85, 222, ramp)
    return lambda picture: each(picture, paint)


def same(picture):
    return each(picture, lambda x, y, colour: colour)


# ---- Sizes ----

def doubled(picture):
    """Twice the size with its slopes kept smooth: a corner takes the colour of its two neighbours when they are the same."""
    size, source = picture.size, picture.load()
    out = Image.new('RGBA', (size[0] * 2, size[1] * 2))
    target = out.load()

    def at(x, y):
        return source[x, y] if 0 <= x < size[0] and 0 <= y < size[1] else CLEAR
    for y in range(size[1]):
        for x in range(size[0]):
            here, up, down, left, right = at(x, y), at(x, y - 1), at(x, y + 1), at(x - 1, y), at(x + 1, y)
            target[2 * x, 2 * y] = left if left == up and up != right and left != down else here
            target[2 * x + 1, 2 * y] = right if up == right and up != left and right != down else here
            target[2 * x, 2 * y + 1] = left if left == down and left != up and down != right else here
            target[2 * x + 1, 2 * y + 1] = right if down == right and left != down and up != right else here
    return out


def shrunk(picture, share):
    """The picture at a share of its size, on the same ground and about the same middle. Every pixel gets the colour that
    has most of its ground, and the dark outline wins a tie, so that it stays whole."""
    if share == 1:
        return picture
    size, source = picture.width, picture.load()
    out = Image.new('RGBA', picture.size)
    target = out.load()

    def spans(at, middle):
        first, last = (at - middle) / share + middle, (at + 1 - middle) / share + middle
        return [(n, min(last, n + 1) - max(first, n)) for n in range(max(0, int(first)), min(size, int(last) + 1)) if min(last, n + 1) > max(first, n)]
    across, down = [spans(x, size / 2) for x in range(size)], [spans(y, size) for y in range(size)]
    for y in range(size):
        for x in range(size):
            votes, empty = {}, 0
            for b, high in down[y]:
                for a, wide in across[x]:
                    colour = source[a, b]
                    if colour[3] < 128:
                        empty += high * wide
                    else:
                        votes[colour] = votes.get(colour, 0) + high * wide * (1.25 if light(colour) < 48 else 1)
            if votes and sum(votes.values()) > empty * 0.95:
                target[x, y] = max(votes, key=votes.get)
    return out


# ---- What they wear ----

def top(picture, x):
    """The highest solid row of column x."""
    for y in range(picture.height):
        if picture.getpixel((x, y))[3]:
            return y
    return picture.height


def highest(picture):
    box = picture.getbbox()
    return box[1] if box else picture.height


def facing_east(draw):
    """What draw does to a picture that looks east, for one that looks west."""
    return lambda picture, *more: ImageOps.mirror(draw(ImageOps.mirror(picture), *more))


def war_coat(picture, view, standing):
    """A coat of boiled leather over a war dog's back, and a collar with iron studs."""
    if view == WEST:
        return facing_east(war_coat)(picture, EAST, ImageOps.mirror(standing))
    out = picture.copy()

    def dye(x, y, ramp, studs=False):
        if 0 <= x < out.width and 0 <= y < out.height and picture.getpixel((x, y))[3]:
            value = light(picture.getpixel((x, y)))
            out.putpixel((x, y), (IRON[2] if studs else ramped(value, 20, 190, ramp)[:3]) + (255,))
    if view == EAST:
        for x in range(7, 19):
            edge = top(picture, x)
            for y in range(edge, edge + (5 if x in (7, 18) else 6)):
                dye(x, y, LEATHER[:4])
            dye(x, edge + 6, LEATHER[:1])
        dy = top(picture, 19) - top(standing, 19)
        for n, (x, y) in enumerate(((19, 11), (20, 12), (21, 13), (22, 14), (23, 15))):
            for wide in (0, 1):
                dye(x, y + dy + wide, LEATHER[:3], studs=not wide and n % 2)
        return out
    dy = highest(picture) - highest(standing)
    if view == SOUTH:
        for x in range(12, 20):
            dye(x, 15 + dy, LEATHER[:3], studs=x % 3 == 0)
            dye(x, 16 + dy, LEATHER[:2])
    else:
        for y in range(11, 20):
            for x in range(12, 20):
                dye(x, y + dy, LEATHER[:4] if y > 12 else LEATHER[:2])
        for x in (13, 16, 19):
            dye(x, 11 + dy, LEATHER, studs=True)
    return out


def saddle(picture, view, standing):
    """A saddle by itself, for the back of the horse in picture."""
    if view == WEST:
        return facing_east(saddle)(picture, EAST, ImageOps.mirror(standing))
    out = Image.new('RGBA', picture.size)

    def dot(x, y, colour):
        out.putpixel((x, y), colour + (255,))
    if view == EAST:
        back = [top(picture, x) for x in range(64)]
        for x in range(22, 33):    # the blanket under it
            for y in range(back[x], back[x] + (6 if x in (22, 32) else 7)):
                dot(x, y, BLANKET[1])
            dot(x, back[x] + (5 if x in (22, 32) else 6), BLANKET[0])
        level = min(back[24:31])
        for x in range(23, 32):    # the seat, higher before and behind
            rise = {23: 3, 24: 2, 30: 2, 31: 3}.get(x, 1)
            for y in range(level - rise, level + 2):
                dot(x, y, LEATHER[1] if y == level + 1 else LEATHER[3 if y == level - rise else 2])
        for y in range(level + 2, level + 8):    # the flap
            for x in range(25, 30):
                dot(x, y, LEATHER[1] if x in (25, 29) or y == level + 7 else LEATHER[2])
        for y in range(level + 8, 64):    # the girth, down to the belly
            if not picture.getpixel((27, y))[3]:
                break
            dot(27, y, LEATHER[0])
        for x, y in ((26, 8), (26, 9), (25, 10), (27, 10), (25, 11), (26, 11), (27, 11)):    # the stirrup
            dot(x, level + y, IRON[1] if y > 9 else LEATHER[0])
        return out
    dy = highest(picture) - highest(standing)
    rows = range(26, 33) if view == SOUTH else range(36, 44)
    for n, y in enumerate(rows):
        for x in range(20, 44):
            if not picture.getpixel((x, y + dy))[3]:
                continue
            edge = not picture.getpixel((x - 1, y + dy))[3] or not picture.getpixel((x + 1, y + dy))[3]
            seat = abs(x - 30) < 5
            shade = (LEATHER[1] if n in (0, len(rows) - 1) else LEATHER[3 if n < 3 else 2]) if seat else BLANKET[0 if edge else 1]
            dot(x, y + dy, shade)
    return out


def bag(out, x0, y0, x1, y1, ramp):
    """A full bag with round corners, light from the upper left."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            corner = (x in (x0, x1)) + (y in (y0, y1))
            if corner == 2:
                continue
            if corner:
                shade = ramp[0]
            elif y == y0 + 1 or x == x0 + 1:
                shade = ramp[4]
            elif y >= y1 - 2 or x == x1 - 1:
                shade = ramp[2]
            else:
                shade = ramp[3]
            out.putpixel((x, y), shade + (255,))


def packs(picture, view, standing):
    """The packs of a pack horse by themselves: a bag on either side and a roll over the back."""
    if view == WEST:
        return facing_east(packs)(picture, EAST, ImageOps.mirror(standing))
    out = Image.new('RGBA', picture.size)
    if view == EAST:
        level = min(top(picture, x) for x in range(22, 32))
        for x in range(20, 34):
            for y in range(level, level + 3):
                out.putpixel((x, y), LEATHER[1] + (255,))
        bag(out, 21, level - 5, 32, level, CLOTH)
        bag(out, 20, level + 2, 32, level + 12, LEATHER)
        for y in range(level - 5, level + 13):    # the straps
            for x in (23, 29):
                out.putpixel((x, y), LEATHER[0] + (255,))
        for x in (23, 29):
            out.putpixel((x, level + 8), IRON[2] + (255,))
        return out
    dy = highest(picture) - highest(standing)
    level = (28 if view == SOUTH else 38) + dy
    for x in range(20, 41):
        for y in range(level, level + 3):
            out.putpixel((x, y), LEATHER[1] + (255,))
    bag(out, 23, level - 4, 37, level + 2, CLOTH)
    bag(out, 17, level + 2, 23, level + 13, LEATHER)
    bag(out, 37, level + 2, 43, level + 13, LEATHER)
    for x in (26, 34):
        for y in range(level - 4, level + 3):
            out.putpixel((x, y), LEATHER[0] + (255,))
    return out


# ---- What they do ----
# Each returns the frames of one view that looks south, north or east; west is east turned over.

LOOK = ((-4, 0), (-9, -1), (-10, -1), (-10, -1), (-8, 0), (-10, -1), (-8, 0), (-3, 0))
SIDEWAYS = ((0, -1), (1, -1), (1, -1), (1, 0), (-1, -1), (-1, -1), (-1, 0), (0, 0))
CHEW = ((0.35, 0), (0.75, 0), (1, 0), (1, 1), (1, 0), (1, 1), (1, 0), (1, 1), (0.7, 0), (0.3, 0))


def doing(plan, picture, view, what):
    """The frames of what an animal does with its head. plan: head side on (its boxes, the joint of the neck and what
    stays on the body), the head from ahead and from behind, how far it turns and comes down to eat, and to butt."""
    puppet = Puppet(picture)
    if view == EAST:
        puppet.cut('head', *plan['head'], stay=plan.get('stay', ()))
        neck = plan['neck']
        order = ('body', 'head')
        if what == 'look':
            return [puppet.healed(order, {'head': turn(angle, *neck, dy=dy)}) for angle, dy in LOOK]
        if what == 'idle':
            angle, dy = plan['eat']
            return [puppet.healed(order, {'head': turn(angle * share, *neck, dx=-share, dy=dy * share - chew)}) for share, chew in CHEW]
        angle, reach = plan['blow']
        frames = []
        for share, dx in ((0.5, -1), (1, -2), (1, reach), (0.6, reach), (0.3, 1), (0, 0)):
            frames.append(puppet.healed(order, {'head': turn(angle * share, *neck, dx=dx), 'body': slide(max(0, dx) // 2)}))
        return frames
    face = plan['face'] if view == SOUTH else plan['nape']
    if not face:
        return [picture] * (len(LOOK) if what == 'look' else len(CHEW) if what == 'idle' else 6)
    puppet.cut('head', *face, leave=99 if view == NORTH or plan.get('whole') else 0)
    order = ('body', 'head')
    if what == 'look':
        return [puppet.healed(order, {'head': slide(dx, dy)}) for dx, dy in SIDEWAYS]
    if what == 'idle':
        down = plan['eat'][1] * 0.6 + 2 if view == SOUTH else 1
        return [puppet.healed(order, {'head': slide(0, down * share - chew)}) for share, chew in CHEW]
    return [puppet.healed(order, {'head': slide(0, dy if view == SOUTH else 0)}) for dy in (1, 3, 4, 3, 1, 0)]


DOG = dict(head=[(18, 0, 31, 11), (22, 12, 31, 16)], neck=(20, 13), face=[(10, 0, 21, 15)], nape=[(10, 0, 21, 9)], eat=(26, 5), blow=(-12, 0))
PUP = dict(head=[(19, 0, 31, 14)], neck=(20, 15), face=[(10, 0, 21, 15)], nape=None, eat=(34, 4), blow=(-10, 0))
PIG = dict(head=[(24, 0, 31, 26)], neck=(24, 21), face=[(12, 19, 19, 24)], nape=None, eat=(22, 4), blow=(-14, 0), whole=True, dead=(26, [(4, 26, 8, 31), (18, 26, 22, 31)], 14))
PIGLET = dict(head=[(18, 0, 31, 27)], neck=(18, 24), face=None, nape=None, eat=(20, 2), blow=(-10, 1), dead=(27, [(7, 27, 11, 31), (17, 27, 21, 31)], 8))
COW = dict(head=[(38, 27, 63, 35), (39, 36, 63, 44)], neck=(40, 41), face=[(22, 20, 42, 36)], nape=None, eat=(36, 6), blow=(24, 1), eyes=(5, 3), muzzle=(3, 4, 3), dead=(54, [(18, 54, 28, 63), (32, 54, 42, 63)], 40))
BULL = dict(head=[(38, 18, 63, 40)], neck=(40, 37), face=[(22, 18, 42, 36)], nape=None, eat=(36, 6), blow=(30, 1), eyes=(10, 3), muzzle=(3, 4, 3), dead=(53, [(17, 53, 28, 63), (32, 53, 43, 63)], 40))
CALF = dict(head=[(36, 40, 63, 45), (37, 46, 63, 51)], neck=(37, 49), face=[(25, 38, 39, 46)], nape=None, eat=(34, 4), blow=(20, 1), eyes=(3, 2), muzzle=(2, 2, 2), dead=(57, [(23, 57, 29, 63), (32, 57, 38, 63)], 36))
HORSE = dict(head=[(35, 0, 63, 33), (39, 34, 63, 37)], neck=(39, 39), face=None, nape=None, eat=(84, 4), blow=(0, 0))
FOAL = dict(head=[(32, 0, 63, 47), (35, 48, 63, 49)], neck=(34, 50), face=None, nape=None, eat=(70, 3), blow=(0, 0))


def views(frames, count):
    """A state's frames in the order of a file, from {view: [frames]}."""
    return [frames[view][i] for i in range(count) for view in (SOUTH, NORTH, EAST, WEST)]


class Sheet:
    def __init__(self, size):
        self.file = dmi.Dmi(size, size)

    def state(self, name, frames, delay=1, dirs=4, movement=False, once=False):
        state = self.file.state(name, dirs=dirs, movement=movement, loop=dmi.LOOP_ONCE if once else dmi.LOOP_UNLIMITED)
        for frame in frames:
            state.frame(frame, delay=delay)
        state.delays = [delay] * (len(frames) // dirs)
        return state

    def animal(self, name, standing, walk, run, dead, plan=None, wear=None, doings=('idle', 'look', 'attack')):
        """standing: four pictures. walk, run: (frames, delay). wear(picture, view, standing) dresses every one."""
        def dressed(frames):
            return [wear(frame, i % 4, standing[i % 4]) for i, frame in enumerate(frames)] if wear else list(frames)
        shown = dressed(standing)
        self.state(name, shown)
        self.state(name, dressed(walk[0]), walk[1], movement=True)
        self.state(name + '_run', shown)
        self.state(name + '_run', dressed(run[0]), run[1], movement=True)
        if dead:
            self.state(name + '_dead', [dead], dirs=1)
        if not plan:
            return
        for what in doings:
            frames = {view: doing(plan, standing[view], view, what) for view in (SOUTH, NORTH, EAST)}
            frames[WEST] = [ImageOps.mirror(frame) for frame in frames[EAST]]
            count = len(frames[EAST])
            self.state('%s_%s' % (name, what), dressed(views(frames, count)), {'idle': 2, 'look': 2.5, 'attack': 0.7}[what], once=True)


def fallen(picture, plan, reach=70):
    """An animal on its side: the legs stretch out ahead, and the body and the head lie on the ground. plan has "dead": the
    lowest row of the body side on, a box for every leg whose upper left corner is about the joint, and how far the head
    turns down."""
    belly, legs, bowed = plan['dead']
    puppet = Puppet(picture)
    down, moves = picture.height - 1 - belly, {}
    for n, box in enumerate(legs):
        puppet.cut(str(n), box, leave=belly)
        moves[str(n)] = turn(-reach, box[0] + 1, box[1] + 1, dy=down - 2)
    puppet.cut('head', *plan['head'], leave=99)
    moves['body'] = slide(0, down)
    moves['head'] = turn(bowed, *plan['neck'], dy=down + bowed // 8)
    for x0, y0, x1, y1 in plan['head']:
        puppet.body.paste(CLEAR, (x0 + 1, y0, x1 + 1, y1 + 1))
    return puppet.healed([str(n) for n in range(len(legs))] + ['body', 'head'], moves)


def faces(frames, plan, ramp):
    """Eyes and a pale muzzle for cattle seen from ahead, whose dark faces show none. plan has "eyes": how many rows below
    the highest they are and how far from the middle, and "muzzle": its first row below the eyes, how high it is and how
    far it reaches from the middle."""
    (down, apart), (below, high, wide) = plan['eyes'], plan['muzzle']
    for i in range(SOUTH, len(frames), 4):
        frame = frames[i]
        y = highest(frame) + down

        def dot(x, y, colour):
            if frame.getpixel((x, y))[3]:
                frame.putpixel((x, y), colour + (255,))
        for side in (-1, 1):
            x = 31 - apart if side < 0 else 32 + apart
            dot(x, y - 1, ramp[4])
            dot(x + side, y, ramp[3])
            dot(x, y, EYE)
            if high > 2:
                dot(x, y + 1, EYE)
                dot(x + side, y + 1, ramp[2])
        for row in range(high):
            reach = wide - (row in (0, high - 1))
            for x in range(32 - reach, 32 + reach):
                dot(x, y + below + row, MUZZLE[0 if row == high - 1 else 1])
        for x in (32 - wide + 1, 31 + wide - 1):
            dot(x, y + below + high // 2, EYE)
    return frames


# ---- What lies about ----

SADDLE_ITEM = """
................................
................................
................................
................................
................................
................................
................................
................................
......aa........................
.....adda...............aa......
.....adcca.............adda.....
.....acdcca...........adcca.....
......accdcaa.......aadcca......
......abccddcaaaaaaadddccba.....
.......abcccddddddddddccba......
.......aabbcccccccccccbbaa......
......aeeaabbbbbbbbbbbaaeea.....
......aeeeeaaaaaaaaaaaeeeea.....
.......aaeeaccccccccbaeeaa......
.........aaaccdddcccba..........
...........accddccccba..........
...........acccccccbba..........
...........abccccccbba..........
............abbbbbbba...........
............aaaaiaaa............
...............ii...............
..............i..i..............
.............i....i.............
.............iiiiii.............
................................
................................
................................
"""


def saddle_item():
    """A saddle as it lies on the ground, side on."""
    tones = {'a': LEATHER[0], 'b': LEATHER[1], 'c': LEATHER[2], 'd': LEATHER[3], 'e': BLANKET[1], 'i': IRON[2]}
    out = Image.new('RGBA', (32, 32))
    for y, line in enumerate(SADDLE_ITEM.split()):
        for x, mark in enumerate(line):
            if mark in tones:
                out.putpixel((x, y), tones[mark] + (255,))
    return out


def packs_item():
    """Two bags on a broad strap."""
    out = Image.new('RGBA', (32, 32))
    for x in range(6, 26):
        for y in range(9, 13):
            out.putpixel((x, y), LEATHER[0 if y in (9, 12) else 1] + (255,))
    for x0 in (3, 17):
        bag(out, x0, 11, x0 + 11, 25, LEATHER)
        for y in range(9, 18):
            out.putpixel((x0 + 5, y), LEATHER[0] + (255,))
        for x in range(x0 + 1, x0 + 11):    # the flap
            out.putpixel((x, 16), LEATHER[0] + (255,))
        for x in (x0 + 5, x0 + 6):
            out.putpixel((x, 18), IRON[2] + (255,))
    return out


def hides():
    """Name and picture of every hide, from those of the goat and the cat."""
    known = {state.name: state.frames[0].convert('RGBA') for state in dmi.Dmi.from_file(str(ROOT / 'dwarfs/icons/items/components.dmi')).states}

    def dyed(name, ramp):
        lights = [light(known[name].getpixel((x, y))) for x in range(32) for y in range(32) if known[name].getpixel((x, y))[3]]
        return each(known[name], lambda x, y, colour: ramped(light(colour), min(lights), max(lights) + 1, ramp))
    yield 'hide_cattle', dyed('hide_goat_brown', CATTLE['red'])
    yield 'hide_horse', dyed('hide_goat_brown', colours('2a1a12 412a1b 5b3b25 744c30 8d6140 a47a56'))
    yield 'hide_pig', dyed('hide_goat_brown', colours('9c5f4c b87a63 cd937a dcab93 e9c2ad f2d6c5'))
    yield 'hide_dog', dyed('hide_cat', DOGS['brown'])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--civ13', default=str(ROOT.parent / 'Civ13'))
    options = parser.parse_args()
    source = {}
    for sheet in ('animal', 'animal_64', 'gaits/animal', 'gaits/animal_64'):
        source[sheet] = {state.name: state for state in dmi.Dmi.from_file('%s/icons/mob/%s.dmi' % (options.civ13, sheet)).states}

    def taken(sheet, name, coat, share=1, double=False):
        """standing, walk, run and dead of an animal of Civ13, in a coat and at a size of its own."""
        def made(state):
            frames = [coat(frame.convert('RGBA')) for frame in state.frames]
            return [shrunk(doubled(frame) if double else frame, share) for frame in frames]
        gaits = source['gaits/' + sheet]
        dead = source[sheet].get(name + '_dead')
        return (made(source[sheet][name]), (made(gaits[name]), gaits[name].delays[0]), (made(gaits[name + '-run']), gaits[name + '-run'].delays[0]),
                made(dead)[0] if dead else None)

    small = Sheet(32)
    for colour, ramp in DOGS.items():
        dog_pictures = taken('animal', 'greywolf', dog(ramp))
        small.animal('dog_' + colour, *dog_pictures, plan=DOG)
        small.animal('dog_%s_war' % colour, *dog_pictures[:3], None, plan=DOG, wear=war_coat)
        small.animal('dog_%s_pup' % colour, *taken('animal', 'greywolf_cub', dog(ramp)), plan=PUP)
    for colour, ramp in PIGS.items():
        for name, of, plan in (('sow', 'pig_gilt', PIG), ('boar', 'pig_boar', PIG), ('piglet', 'pig_piglet', PIGLET)):
            standing, walk, run, _ = taken('animal', of, pig(ramp))
            small.animal('%s_%s' % (name, colour), standing, walk, run, fallen(standing[EAST], plan), plan=plan)
    small.file.to_file(str(ROOT / 'dwarfs/icons/mob/working_animals.dmi'))

    big = Sheet(64)
    for colour in CATTLE:
        for name, of, coat, share, plan in (('cow', 'cow', cow(CATTLE[colour]), 0.7, COW), ('bull', 'bull', cow(BULLS[colour]), 0.75, BULL),
                                            ('calf', 'cow', cow(CATTLE[colour], CATTLE[colour][2:4]), 0.45, CALF)):
            standing, walk, run, _ = taken('animal', of, coat, share, True)
            for frames in (standing, walk[0], run[0]):
                faces(frames, plan, (BULLS if name == 'bull' else CATTLE)[colour])
            big.animal('%s_%s' % (name, colour), standing, walk, run, fallen(standing[EAST], plan), plan=plan)
    first = None
    for colour, number in HORSES.items():
        pictures = taken('animal_64', 'horse' + number, same, HORSE_SIZE)
        first = first or pictures
        big.animal('horse_' + colour, *pictures, plan=HORSE, doings=('idle', 'look'))
        big.animal('foal_' + colour, *taken('animal_64', 'foal' + number, same, FOAL_SIZE), plan=FOAL, doings=('idle', 'look'))
        gaits, fore = source['gaits/animal_64'], 'horse%s_riding' % number
        for state, frames, run in ((source['animal_64'][fore], None, ''), (gaits[fore], True, ''), (source['animal_64'][fore], None, '_run'), (gaits[fore + '-run'], True, '_run')):
            big.state('horse_%s%s_front' % (colour, run), [shrunk(same(frame.convert('RGBA')), HORSE_SIZE) for frame in state.frames], state.delays[0] if frames else 1, movement=bool(frames))
    standing, walk, run, _ = first
    for name, wear in (('saddle', saddle), ('packs', packs)):
        for (frames, delay), way, moving in (((standing, 1), '', False), (walk, '', True), ((standing, 1), '_run', False), (run, '_run', True)):
            big.state(name + way, [wear(frame, i % 4, standing[i % 4]) for i, frame in enumerate(frames)], delay, movement=moving)
    big.file.to_file(str(ROOT / 'dwarfs/icons/mob/big_animals.dmi'))

    gear = Sheet(32)
    for name, picture in (*hides(), ('saddle', saddle_item()), ('packs', packs_item())):
        gear.state(name, [picture], dirs=1)
    gear.file.to_file(str(ROOT / 'dwarfs/icons/items/animal_gear.dmi'))


HORSE_SIZE = 0.75
FOAL_SIZE = 0.7
HORSES = {'bay': '', 'black': '2', 'dun': '3', 'grey': '4'}


if __name__ == '__main__':
    main()
