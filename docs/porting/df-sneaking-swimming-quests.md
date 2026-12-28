# Porting Dwarf Fortress sneaking, swimming and more of an adventurer's quests

Sneaking and the quests are Adventure Mode's. Swimming holds in both modes.

## What PS13 had

An adventurer could only walk up to a foe and fight. There were quests to slay, to clear, to recover and to carry a
letter. Deep loose water drowned everybody alike after a while, and the middle of a lake was as shallow as its shore.

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| An adventurer sneaks: slower, and foes don't know of them until they notice | `/datum/sneaking` (`modules/adventure/sneaking.dm`), for everybody, on the key N |
| Noticing goes by distance, light, sight cones and the Ambusher skill | The same, once a second for each foe: `chance_for()`. Sight is full ahead, 40% at the sides, none behind |
| Noise gives them away | Steps, heavy armour, talk, shots and fights, each with its own reach |
| Attacks from hiding can't be avoided and hit harder | The first blow or shot never misses, isn't parried and does 1.6 times the harm and more with skill |
| Companions sneak along | The same, nearly as well as the one they follow, and they start no fight |
| Swimming is a skill; without it people drown | `modules/liquids/swimming.dm`: stamina for every two seconds in deep water, by skill and load |
| Lakes have depth | A lake is deep where no ground is within two tiles |
| Agreements to recover a thing from a site, to rescue people and to guide them | Quests to steal, rescue and escort (`modules/adventure/adventure_errands.dm`) |

## How it works

- Foes pick whom they fight in four places: `CanAttack()` of hostile animals, `seen()` of goblins at home, the raiders'
  look round (`goblin_subtrees.dm`) and `notice()` of the great beasts. Each asks `other.unnoticed_by(foe)`. A new foe that
  picks its own must ask it too, and overrides `watch_sight()` when it sleeps or sees less far.
- The hidden threats of a fortress (`hidden_threats.dm`) use the same idea the other way round: there the foe is hidden from
  dwarves. A foe that lies in wait (`lurking`) notices like any other, but the player isn't told.
- `begin_hidden_blow()` and `end_hidden_blow()` stand round every melee blow and shot. `hidden_blow` is what the harm is
  multiplied by.
- `deep_water(T, storey)` says where people swim. Loose water calls `stay_afloat()` from `soak()`, a lake from `Life()`.
- Nobody who isn't played walks into deep water. `may_swim` lets a follower do it when there is no other way and
  `dares_to_swim()`. `dwarf_ai_leave_liquid()` gets them out again, from lakes too.
- `quests_about()` and `describe_quest()` write the quests in the lobby. Whoever the party looks after is in
  `adventure_state.charges`, saved among the companions with the id of their quest as `charge`.
- `adventure_travel()` stops a party with a traveller halfway along its road, `stops` times, at an ambush.
- `adventure_place["alarmed"]` is the visit in which a foe went for somebody of the party. A theft without it pays more.

`/datum/unit_test/adventure_sneaking`, `fortress_swimming`, `fortress_liquids/swimming`, `adventure_errands` and
`adventure_store/errands` cover it. `tools/sprites/create_sneaking.py` draws the eye.

## What it leaves out

- Footprints, smell and tracking.
- Picking pockets, and stealing from people at peace with the party.
- Diving, and foes that swim after somebody or are dragged down by their armour.
- Shoving or throwing somebody into the water.
- Captives in towers and caves, and quests from anybody but a settlement's leader and its travellers.
- Riding across water.
