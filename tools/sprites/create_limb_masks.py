"""Build the masks that cut people into moving limbs: dwarfs/icons/effects/limb_masks_<body>.dmi.

The shared core's limb rig (core/core/modules/limbs/limb_rig.dm) draws a whole dressed person once, then shows them
through these masks, one piece per part. The masks come from the body parts in icons/mob/human_parts*.dmi, grown
outwards a few pixels so loose sleeves, boots and trousers go with the limb they cover. The method is Civ13's
(tests/sprites/create_dance_masks.py there); the rows are read off Pocket Stronghold's own bodies. The joints that go
with them are in dwarfs/code/modules/limbs/limb_bodies.dm: move both together.

    python3 tools/sprites/create_limb_masks.py
"""
from pathlib import Path
import re

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'dwarfs/icons/effects'
GREY = ROOT / 'icons/mob/human_parts_greyscale.dmi'
PLAIN = ROOT / 'icons/mob/human_parts.dmi'
PARTS = ('torso', 'lower', 'lower_wide', 'head', 'r_upper', 'r_fore', 'l_upper', 'l_fore', 'r_thigh', 'r_shin', 'l_thigh', 'l_shin', 'fill', 'solid', 'shadow')
LIMBS = ('head', 'chest', 'r_arm', 'l_arm', 'r_leg', 'l_leg')
GROW = 3          # how far a limb reaches past its skin
CAP = 2           # rows a forearm and a shin reach past their joint, rounded off, so a bent limb stays whole
NECK = 2          # rows of collar that go with the head, so a lifted chin shows no gap
SEAT = 1          # side on, how far the thigh and the arm reach past their skin at the back


class Body:
    """Where one people's limbs meet, in rows from the top of the picture."""
    def __init__(self, icon, states, shoulder, elbow, hands_end, waist, hip_top, knee, fill_shift):
        self.icon = icon
        self.states = states          # limb -> the states that draw it
        self.shoulder = shoulder      # arm rows down to here also stay on the trunk, so a raised arm leaves no notch
        self.elbow = elbow
        self.hands_end = hands_end    # sleeves and gloves stop here; what hangs lower beside a hand is coat
        self.waist = waist
        self.hip_top = hip_top        # a thigh starts this high under the trunk, so a raised leg stays joined to it
        self.knee = knee
        self.fill_shift = fill_shift  # the rig draws the trunk behind the near arm from this many pixels ahead


def states_of(kind, **more):
    return {limb: more.get(limb, (f'{kind}_{limb}',)) for limb in LIMBS}


BODIES = {
    'dwarf': Body(GREY, states_of('dwarf'), 15, 19, 24, 22, 21, 27, 5),
    'goblin': Body(PLAIN, states_of('goblin'), 16, 19, 23, 21, 21, 27, 4),
    'human': Body(GREY, states_of('human', head=('human_head_m',), chest=('human_chest_m',), r_arm=('human_r_arm', 'human_r_hand'),
                                  l_arm=('human_l_arm', 'human_l_hand')), 13, 16, 21, 20, 19, 26, 4),
    'elf': Body(GREY, states_of('elf', head=('elf_head_m',), chest=('elf_chest_m',), r_arm=('elf_r_arm', 'elf_r_hand'),
                                l_arm=('elf_l_arm', 'elf_l_hand')), 11, 14, 19, 18, 17, 25, 4),
}


def limb_pixels(body):
    """(limb, direction) -> the pixels of its skin."""
    sheet = Image.open(body.icon)
    text = sheet.info['Description']
    sheet = sheet.convert('RGBA')
    cols = sheet.width // 32
    found, index = {(limb, d): set() for limb in LIMBS for d in range(4)}, 0
    for name, dirs, frames in re.findall(r'state = "([^"]*)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        for limb in LIMBS:
            if name in body.states[limb]:
                for d in range(4):
                    k = index + d
                    tile = sheet.crop(((k % cols) * 32, (k // cols) * 32, (k % cols) * 32 + 32, (k // cols) * 32 + 32))
                    found[limb, d] |= {(x, y) for y in range(32) for x in range(32) if tile.getpixel((x, y))[3]}
        index += int(dirs) * int(frames)
    assert all(found[limb, 0] for limb in LIMBS), 'a body part has no picture'
    return found


def owners(body, limbs, d):
    """Every pixel's limb: its own skin's, else the nearest arm or leg within GROW, else the trunk."""
    owner = {}
    order = LIMBS if d < 2 else ('head', 'chest', 'l_leg', 'r_leg', 'l_arm', 'r_arm')
    for limb in order:
        for p in limbs[limb, d]:
            owner[p] = limb
    if d >= 2:
        # Side on, the near arm lies over the trunk: east shows the right arm, west the left.
        near = 'r' if d == 2 else 'l'
        for p in limbs[near + '_arm', d]:
            owner[p] = near + '_arm'
    full = {}
    for y in range(32):
        for x in range(32):
            if (x, y) in owner:
                full[x, y] = owner[x, y]
                continue
            best = min(owner, key=lambda p: (p[0] - x) ** 2 + (p[1] - y) ** 2)
            far = (best[0] - x) ** 2 + (best[1] - y) ** 2 > GROW ** 2
            limb = owner[best]
            if limb.endswith('_arm') and y > body.elbow + 1 and (abs(best[0] - 15) >= abs(x - 15) or best[1] < y):
                limb = 'chest'  # between the hand and the body, or under the hand: coat or skirt, not sleeve
            if d >= 2 and limb.endswith(('_leg', '_arm')) and y < body.knee and (best[0] - x) * (1 if d == 2 else -1) > SEAT:
                limb = 'chest'  # a pack, behind the thigh or the hand: it leans with the back
            full[x, y] = 'chest' if far and limb != 'head' else limb
    return full


def capped(limbs, limb, d, x, rows):
    """Whether column x is in the rounded end of a limb, this many rows past its joint."""
    if not 1 <= rows <= CAP:
        return False
    columns = [px for px, _ in limbs[limb, d]]
    return bool(columns) and min(columns) + rows - 1 <= x <= max(columns) - rows + 1


def part_masks(body, full, limbs, d):
    masks = {part: set() for part in PARTS}
    for (x, y), limb in full.items():
        p = (x, y)
        masks['solid'].add(p)
        if ((x - 15.5) / 8) ** 2 + ((y - 29.5) / 2.2) ** 2 <= 1:
            masks['shadow'].add(p)
        side = limb[0]
        if y > body.elbow + 1:
            masks['lower_wide'].add(p)
        if limb == 'head':
            masks['head'].add(p)
        elif limb.endswith('_arm'):
            # The hand starts two rows under the elbow: a scrap of it on the upper arm's end looks like a second hand there.
            if y <= body.elbow or y == body.elbow + 1 and capped(limbs, side + '_arm', d, x, 1):
                masks[side + '_upper'].add(p)
            if body.elbow - 1 <= y <= body.hands_end or capped(limbs, side + '_arm', d, x, body.elbow - 1 - y):
                masks[side + '_fore'].add(p)
            if y <= body.shoulder or y > body.hands_end:
                masks['torso'].add(p)
        elif limb.endswith('_leg'):
            if y <= body.knee:
                masks[side + '_thigh'].add(p)
            if y >= body.knee - 1 or capped(limbs, side + '_leg', d, x, body.knee - 1 - y):
                masks[side + '_shin'].add(p)
            masks['lower'].add(p)
        else:
            masks['torso'].add(p)
            if y >= body.waist:
                masks['lower'].add(p)
        if limb == 'chest' and abs(x - 15) <= 2 and any((x, y - up) in limbs['head', d] for up in range(1, NECK + 1)):
            masks['head'].add(p)
        if limb == 'chest' and body.hip_top <= y < body.knee:
            for leg in ('r', 'l'):
                if capped(limbs, leg + '_leg', d, x, 1):
                    masks[leg + '_thigh'].add(p)
    return masks


def side_view(body, masks, d, limbs):
    """Side on, one arm and one leg are drawn for both: the far ones are copies of the near ones.
    'fill' is the trunk the near arm covers, drawn from the pixels in front of it."""
    if d < 2:
        return masks
    near = 'r' if d == 2 else 'l'
    far = 'l' if near == 'r' else 'r'
    for joint in ('_upper', '_fore'):
        masks['fill'] |= masks[near + joint]
        masks[far + joint] = set(masks[near + joint])
    for joint in ('_thigh', '_shin'):
        both = masks['r' + joint] | masks['l' + joint]
        masks['r' + joint], masks['l' + joint] = both, set(both)
    masks['torso'] -= masks['fill']
    # Only the trunk behind the arm, and a pixel of cloth at its back, and never from the arm itself.
    ahead = body.fill_shift if d == 2 else -body.fill_shift
    trunk = limbs['chest', d]
    arm = limbs[near + '_arm', d]
    step = 1 if d == 2 else -1
    masks['fill'] = {(x, y) for x, y in masks['fill']
                     if ((x, y) in trunk or (x + step, y) in trunk) and (x + ahead, y) in trunk and (x + ahead, y) not in arm}
    return masks


def save(sheet, lines, path):
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', '\n'.join(['# BEGIN DMI', 'version = 4.0', '\twidth = 32', '\theight = 32'] + lines + ['# END DMI', '']), zip=True)
    sheet.save(path, format='PNG', pnginfo=info)


def main():
    for name, body in BODIES.items():
        limbs = limb_pixels(body)
        by_dir = [side_view(body, part_masks(body, owners(body, limbs, d), limbs, d), d, limbs) for d in range(4)]
        sheet = Image.new('RGBA', (32 * 8, 32 * 8))
        lines, index = [], 0
        for part in PARTS:
            lines += [f'state = "{part}"', '\tdirs = 4', '\tframes = 1']
            for d in range(4):
                tile = Image.new('RGBA', (32, 32))
                for p in by_dir[d][part]:
                    tile.putpixel(p, (255, 255, 255, 255))
                sheet.paste(tile, ((index % 8) * 32, (index // 8) * 32))
                index += 1
        save(sheet, lines, OUT / f'limb_masks_{name}.dmi')
    # The people here are drawn with overlays alone: the rig wants an empty picture to lay them on.
    save(Image.new('RGBA', (32, 32)), ['state = ""', '\tdirs = 1', '\tframes = 1'], OUT / 'limb_blank.dmi')


if __name__ == '__main__':
    main()
