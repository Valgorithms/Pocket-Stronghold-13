# Porting Dwarf Fortress children and petitions

Births, children who grow up, and what people ask of the fortress. Sources, read through the wiki's API: `Children`,
`Marriage`, `Petition`.

## What PS13 had

Friendships and marriages between players' dwarves (`fortress/relationships.dm`), migrants, and tavern visitors who
left again (`fortress/visitors.dm`). Snatchers took sleeping grown dwarves, since there were no children.

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| Married women and men have children, up to a limit set by the player | The same, one child for three grown dwarves, 2 to 12 (`fortress/families.dm`) |
| Nine months until the birth, one year as a baby in its mother's arms | A season each, half an hour of play |
| Children play, follow their parents and do a few chores | The same (`dwarf_ai/dwarf_children.dm`) |
| Children hold no office, serve in no squad and join no guild | The same (`fortress/children.dm`) |
| Snatchers steal children | The same, and grown sleepers where there are none |
| A child comes of age at eighteen | After two years of running about, with a trade of its parents |
| Kin never marry, and grieve for each other | The same |
| Performers ask for residency, groups for a place to live, dwarves for a temple | Petitions, answered by the leader (`fortress/petitions.dm`) |
| An agreement that is broken makes the petitioners unhappy | A year to keep a promise; everybody is glad or resents it |

## What it changes

- A player's dwarf has no child unless its player ticked **Hope for a child**.
- Nobody can play a child, take off its clothes or give it ale.
- Raiders and beasts leave children alone. In Dwarf Fortress they don't.
- The dwarves also ask for a tavern, which Dwarf Fortress leaves to the player.

## How it works

- Kin are kept by real name, like bonds, in `families`. A baby is a record, not a mob, until it walks. Its carrier shows
  it in a sling, `BABY_SLING_LAYER`, drawn by `tools/sprites/create_baby_sling.py`.
- A child is a dwarf with `child_born` set, always under the dwarf AI. `is_child()` is what other systems ask.
- A child is drawn smaller with its `transform`. A turned view draws people through a hidden picture that is small
  already, so it must not use the transform a second time (`limbs/limb_turned.dm`).

## What it leaves out

- Guilds, guildhalls and libraries.
- Petitions for citizenship and to slay beasts. A performer who stays is a citizen at once.
- Twins, and dwarves who never marry or want no children.
