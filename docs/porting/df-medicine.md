# Porting Dwarf Fortress health care

Sources, read through the wiki's API: `Health_care`, `Wound`, `Bone_doctor`, `Surgeon`, `Crutch` and `Soap`.

## What PS13 had

Bandages, hospital beds and tending (`fortress/hospital.dm`). Limbs could be cut off for good. The /tg/ surgery
code was still there, but no item started it.

## What this port takes

| Dwarf Fortress | PS13 (`fortress/medicine.dm`) |
| --- | --- |
| Broken bones are set by a bone doctor, then splinted or cast | A bone knits by itself in 40 minutes, four times as fast in a splint, and faster again when set |
| A crutch lets somebody with a bad leg walk | The same, held in a hand |
| Soap keeps wounds from getting infected | The same: a washed wound can't become infected |
| Infections come from dirty wounds and can kill | An infection grows, costs blood, and kills when it is grave |
| Surgery cuts out rotten tissue, on a table or in a bed | Surgery table; other tables and hospital beds work less well |
| Diagnosis comes first and is a job of its own | Examining the patient or the bed shows what is wrong |
| Surgeon, bone doctor, wound dresser, diagnoser and suturer are separate skills | One Medicine skill |
| Hospitals keep splints, crutches, cloth, soap and thread | Doctors fetch what lies in sight |

Wooden limbs are ours: Dwarf Fortress leaves the maimed as they are, which is no fun for a player.

## What it leaves out

- Plaster casts, gypsum and traction benches: splints do that job here.
- Suturing and thread: bandages stop bleeding.
- Water for washing: soap alone does.
- The crutch-walking skill.
- Sewing a cut limb back on.
- Nerve damage and scars.

## Code

- State is on `/obj/item/bodypart` (`broken`, `splinted`, `bone_set`, `open_wound`, `covered`, `infection`).
  `injure()` sets it from `receive_damage()`, `injury_life()` runs it from `Life()` while `H.injured`.
- A broken limb has `TRAIT_PARALYSIS` with the source `BROKEN_BONE_TRAIT`.
- Damage spread with `CANT_WOUND` (`take_overall_damage()`) never breaks a bone or opens a wound.
- `save_limbs()` and `load_limbs()` keep it in the fortress save.
- Unplayed dwarves use the same procs as a player's click (`dwarf_ai/dwarf_medicine.dm`).
- `/datum/unit_test/fortress_medicine` covers all of it.
