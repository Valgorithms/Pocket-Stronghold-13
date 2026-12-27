"""Build the masks that cut two-legged creatures into moving limbs: dwarfs/icons/effects/limb_masks_<creature>.dmi.

People are cut by their separate body parts (create_limb_masks.py). A creature is one picture, so each PLAN here says
which boxes of that picture are its arms, legs and head; the rest is trunk. The joints that go with a plan are in
dwarfs/code/modules/limbs/limb_creatures.dm: move both together, a row counted from the top is at size / 2 - 0.5 minus
that row there. The undead are drawn on the human body and use its masks.

    python3 tools/sprites/create_creature_masks.py
"""
from pathlib import Path
import re

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'dwarfs/icons/effects'
MOBS = ROOT / 'dwarfs/icons/mob'
PARTS = ('torso', 'head', 'r_upper', 'r_fore', 'l_upper', 'l_fore', 'r_thigh', 'r_shin', 'l_thigh', 'l_shin', 'fill', 'solid', 'shadow')
SOUTH, NORTH, EAST, WEST = range(4)
GROW = 3    # how far a limb reaches past its skin, for what a creature wears or carries


def plan(icon, state, neck, shoulder, elbow, hip, knee, south, north, east, fill, size=32, over=1):
    """Rows are counted from the top of the picture.

    neck, shoulder, elbow, hip, knee   the row each joint is at
    south, north, east   limb: boxes (x0, y0, x1, y1), both ends included; the first limb that holds a pixel has it.
                         Side on, a limb of the far side that shows is given too, else it is a copy of the near one. The
                         near side is the right one heading east. West is east mirrored.
    fill   how many pixels ahead of the near arm the trunk (or the hip) behind it is taken from, side on
    over   rows two pieces share at a joint, so that a bent one stays whole
    """
    return dict(icon=icon, state=state, neck=neck, shoulder=shoulder, elbow=elbow, hip=hip, knee=knee, fill=fill, size=size,
                over=over, views=(south, north, east))


PLANS = {
    'troll': plan(
        'hostile.dmi', 'troll', neck=10, shoulder=8, elbow=15, hip=21, knee=26, fill=7, over=2,
        south=dict(head=[(11, 0, 20, 10)], r_arm=[(0, 5, 8, 14), (0, 15, 7, 27)], l_arm=[(23, 5, 31, 14), (24, 15, 31, 27)],
                   r_leg=[(0, 22, 15, 31)], l_leg=[(16, 22, 31, 31)]),
        north=dict(head=[(11, 0, 20, 7)], l_arm=[(0, 5, 8, 14), (0, 15, 7, 27)], r_arm=[(23, 5, 31, 14), (24, 15, 31, 27)],
                   l_leg=[(0, 22, 15, 31)], r_leg=[(16, 22, 31, 31)]),
        east=dict(head=[(12, 0, 31, 6), (15, 7, 31, 10)], r_arm=[(8, 8, 13, 23), (10, 24, 13, 27)],
                  r_leg=[(0, 22, 31, 31)])),
    'kobold': plan(
        'hostile.dmi', 'kobold', neck=22, shoulder=0, elbow=26, hip=27, knee=29, fill=4,
        south=dict(head=[(0, 0, 31, 21), (0, 22, 16, 22), (0, 23, 14, 24)], r_arm=[(0, 25, 11, 28)], l_arm=[(19, 23, 31, 28)],
                   r_leg=[(0, 28, 15, 31)], l_leg=[(16, 28, 31, 31)]),
        north=dict(head=[(0, 0, 31, 21), (19, 22, 31, 22)], l_arm=[(0, 23, 11, 28)], r_arm=[(20, 24, 31, 28)],
                   l_leg=[(0, 28, 15, 31)], r_leg=[(16, 28, 31, 31)]),
        east=dict(head=[(0, 0, 31, 22), (20, 23, 31, 23), (19, 24, 20, 24)], r_arm=[(0, 23, 13, 24), (0, 25, 12, 28)],
                  l_arm=[(20, 25, 31, 27)], l_leg=[(0, 28, 15, 31)], r_leg=[(16, 28, 31, 31)])),
    'kobold2': plan(
        'hostile.dmi', 'kobold2', neck=24, shoulder=0, elbow=26, hip=28, knee=29, fill=2,
        south=dict(head=[(0, 0, 31, 24)], r_arm=[(0, 25, 11, 28)], l_arm=[(19, 25, 31, 28)],
                   r_leg=[(0, 29, 15, 31)], l_leg=[(16, 29, 31, 31)]),
        north=dict(head=[(0, 0, 31, 24)], l_arm=[(0, 25, 11, 28)], r_arm=[(19, 25, 31, 28)],
                   l_leg=[(0, 29, 15, 31)], r_leg=[(16, 29, 31, 31)]),
        east=dict(head=[(0, 0, 31, 24)], r_arm=[(13, 25, 13, 25), (14, 26, 15, 26), (14, 27, 14, 27)], r_leg=[(0, 29, 31, 31)])),
    'plumpman': plan(
        'hostile.dmi', 'plumpman', neck=21, shoulder=0, elbow=25, hip=28, knee=30, fill=5,
        south=dict(head=[(0, 0, 31, 20), (13, 21, 17, 22)], r_arm=[(0, 22, 10, 24), (0, 25, 9, 29)], l_arm=[(20, 22, 31, 24), (21, 25, 31, 29)],
                   r_leg=[(0, 29, 15, 31)], l_leg=[(16, 29, 31, 31)]),
        north=dict(head=[(0, 0, 31, 20), (14, 21, 18, 22)], l_arm=[(0, 22, 11, 24), (0, 25, 10, 29)], r_arm=[(21, 22, 31, 24), (22, 25, 31, 29)],
                   l_leg=[(0, 29, 16, 31)], r_leg=[(17, 29, 31, 31)]),
        east=dict(head=[(0, 0, 31, 20), (14, 21, 31, 21), (16, 22, 31, 22)],
                  r_arm=[(12, 22, 13, 25), (14, 25, 14, 25), (13, 26, 17, 26), (15, 27, 18, 27), (16, 28, 17, 28)], r_leg=[(0, 29, 31, 31)])),
    'bear': plan(
        '64x64.dmi', 'bear', neck=22, shoulder=30, elbow=36, hip=50, knee=57, fill=-9, size=64, over=3,
        south=dict(head=[(0, 0, 63, 22)], r_arm=[(0, 27, 24, 46)], l_arm=[(40, 27, 63, 43), (37, 36, 39, 43)],
                   r_leg=[(0, 51, 31, 63)], l_leg=[(32, 51, 63, 63)]),
        north=dict(head=[(0, 0, 63, 22)], l_arm=[(0, 27, 23, 43)], r_arm=[(40, 27, 63, 46)],
                   l_leg=[(0, 51, 31, 63)], r_leg=[(32, 51, 63, 63)]),
        east=dict(head=[(0, 0, 63, 22)], r_arm=[(29, 25, 35, 29), (30, 30, 37, 34), (33, 35, 40, 41)], r_leg=[(25, 51, 63, 63)])),
}


def pictures(icon, state, size):
    """The four views of a state, as {(x, y)} of what is drawn."""
    sheet = Image.open(MOBS / icon)
    text = sheet.info['Description']
    sheet = sheet.convert('RGBA')
    cols, index = sheet.width // size, 0
    for name, body in re.findall(r'state = "(.*?)"\n((?:\t.*\n)*)', text):
        dirs, frames = (int(re.search(rf'{what} = (\d+)', body).group(1)) for what in ('dirs', 'frames'))
        if name == state:
            tiles = [sheet.crop((k % cols * size, k // cols * size, (k % cols + 1) * size, (k // cols + 1) * size)) for k in range(index, index + 4)]
            return [{(x, y) for y in range(size) for x in range(size) if tile.getpixel((x, y))[3]} for tile in tiles]
        index += dirs * frames
    raise SystemExit(f'{icon} has no state {state}')


def owners(skin, boxes, size):
    """Every pixel's limb: as the boxes say, and round the creature that of the nearest pixel."""
    own = {}
    for x, y in skin:
        own[x, y] = next((limb for limb, held in boxes.items() if any(a <= x <= c and b <= y <= d for a, b, c, d in held)), 'chest')
    full = dict(own)
    for y in range(size):
        for x in range(size):
            if (x, y) not in own:
                near = min(own, key=lambda p: (p[0] - x) ** 2 + (p[1] - y) ** 2)
                far = (near[0] - x) ** 2 + (near[1] - y) ** 2 > GROW ** 2
                full[x, y] = 'chest' if far and own[near] != 'head' else own[near]
    return own, full


def cut(plan, skin, boxes, side):
    """Part = its pixels, for one view."""
    size, over = plan['size'], plan['over']
    own, full = owners(skin, boxes, size)
    masks = {part: set() for part in PARTS}
    middle = size / 2 - 0.5
    columns = {leg: [x for (x, y), limb in own.items() if limb == leg and y <= plan['knee'] + 1] for leg in ('r_leg', 'l_leg')}
    for (x, y), limb in full.items():
        p = (x, y)
        masks['solid'].add(p)
        if ((x - middle) / (size / 4)) ** 2 + ((y - size + 2.5) / (size / 14.5)) ** 2 <= 1:
            masks['shadow'].add(p)
        if limb == 'head':
            masks['head'].add(p)
        elif limb.endswith('_arm'):
            if y <= plan['elbow'] + over - 1:
                masks[limb[0] + '_upper'].add(p)
            if y >= plan['elbow'] - over + 1:
                masks[limb[0] + '_fore'].add(p)
            if y <= plan['shoulder'] and not side:
                masks['torso'].add(p)
        elif limb.endswith('_leg'):
            if y <= plan['knee'] + over - 1:
                masks[limb[0] + '_thigh'].add(p)
            if y >= plan['knee'] - over + 1:
                masks[limb[0] + '_shin'].add(p)
        else:
            masks['torso'].add(p)
            if plan['neck'] < y <= plan['neck'] + over and any((x, y - up) in own and own[x, y - up] == 'head' for up in range(1, over + 1)):
                masks['head'].add(p)  # a bit of collar goes with the head, so that a lifted chin shows no gap
            if y >= plan['hip'] - over:
                for leg, held in columns.items():
                    if held and min(held) <= x <= max(held) and p in skin:
                        masks[leg[0] + '_thigh'].add(p)  # a thigh starts under the trunk
    if not side:
        return masks
    # Heading east. A far limb that doesn't show is a copy of the near one.
    for joint in ('_upper', '_fore', '_thigh', '_shin'):
        masks['l' + joint] = masks['l' + joint] or set(masks['r' + joint])
    for x, y in [p for p, limb in own.items() if limb == 'r_arm']:
        if own.get((x + plan['fill'], y)) in ('chest', 'r_leg'):
            masks['fill'].add((x, y))
        elif own.get((x - 1, y)) == 'chest' or own.get((x + 1, y)) == 'chest':
            masks['torso'].add((x, y))  # nothing to fill it with: what is there stays
    return masks


def mirrored(masks, size, shift):
    """The same heading west: left and right change places."""
    other = {'r': 'l', 'l': 'r'}
    out = {}
    for part, held in masks.items():
        name = other[part[0]] + part[1:] if part[1:2] == '_' else part
        out[name] = {(size - 1 - x + shift, y) for x, y in held if 0 <= size - 1 - x + shift < size}
    return out


def save(sheet, lines, size, path):
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', '\n'.join(['# BEGIN DMI', 'version = 4.0', f'\twidth = {size}', f'\theight = {size}'] + lines + ['# END DMI', '']), zip=True)
    sheet.save(path, format='PNG', pnginfo=info)


def main():
    for name, plan_ in PLANS.items():
        size = plan_['size']
        skins = pictures(plan_['icon'], plan_['state'], size)
        south, north, east = (cut(plan_, skins[d], plan_['views'][d], d == EAST) for d in (SOUTH, NORTH, EAST))
        shift = max(range(-2, 3), key=lambda dx: len(skins[WEST] & {(size - 1 - x + dx, y) for x, y in skins[EAST]}))
        views = (south, north, east, mirrored(east, size, shift))
        sheet = Image.new('RGBA', (size * 8, size * 7))
        lines, index = [], 0
        for part in PARTS:
            lines += [f'state = "{part}"', '\tdirs = 4', '\tframes = 1']
            for masks in views:
                tile = Image.new('RGBA', (size, size))
                for p in masks[part]:
                    tile.putpixel(p, (255, 255, 255, 255))
                sheet.paste(tile, (index % 8 * size, index // 8 * size))
                index += 1
        save(sheet, lines, size, OUT / f'limb_masks_{name}.dmi')
    # The empty picture the rig lays a big creature on.
    save(Image.new('RGBA', (64, 64)), ['state = ""', '\tdirs = 1', '\tframes = 1'], 64, OUT / 'limb_blank_64.dmi')


if __name__ == '__main__':
    main()
