# Porting Dwarf Fortress thieves, snatchers, ambushes, werebeasts and vampires

Sources, read through the wiki's API: `Thief` (which covers snatchers), `Kobold`, `Ambush`, `Werebeast` and `Vampire`.

## What PS13 had

Goblin raids and sieges that everybody is told of (`fortress/siege.dm`), and kobolds in caves in Adventure Mode.
Nothing came to a fortress unseen.

## What this port takes

| Dwarf Fortress | PS13 (`dwarfs/code/modules/fortress/`) |
| --- | --- |
| Thieves, snatchers and ambushers are hidden until a dwarf or a pet comes near | `/datum/component/skulking`: nobody sees the mob until a dwarf that is awake or a tame animal spots it (`hidden_threats.dm`) |
| Kobold thieves go for one thing, take it and run for the map edge | The same; they pick locks (`thieves.dm`) |
| Kobolds that have stolen enough send ambushes | After four thefts (`THEFTS_FOR_AMBUSH`) |
| Snatchers carry children off | There are no children: they take a sleeping dwarf nobody plays or has played (`snatchers.dm`) |
| Whoever is carried off lives on with the goblins | A captive is saved with the fortress and may escape |
| An ambush squad springs up when one of it is found | The same, and a raid from then on (`ambushes.dm`) |
| Werebeasts come at the full moon, break down doors, and only a bite passes on the curse | The same, with one full moon a season (`werebeasts.dm`) |
| Both changes heal the werebeast of everything | The same |
| One metal harms a werebeast ten times as much, others half | Four times as much, and half |
| A vampire comes with migrants, needs no food or sleep, and drinks from sleepers, who usually die | The same, but a healthy victim survives (`vampires.dm`) |
| Witnesses, bite marks and interrogation find it out | The same, through the justice system |

A player's dwarf that is cursed stays in its player's hands, and a player never gets a vampire to play. Nobody
loses a character to a snatcher.

## What it leaves out

- The false names of vampires, their strength, and drinking a vampire's blood to become one.
- Werebeasts of other kinds than bears.
- Thieves that come for food, drink or artifacts, and master thieves.
- Ambushes by elves and humans.
- Raiding or trading for captives.

## Code

- `COMSIG_LIVING_DEATH` ends the hiding. `mob.skulking` is `SKULK_HIDDEN` or `SKULK_SEEN`.
- Skulkers walk with `/datum/component/siege_march`, which takes a new goal through `send_to()`. `picks_locks` lets a
  mob through locked doors.
- While a dwarf is a werebeast its body is inside the beast (`beast_form`, `person`) with `notransform` and `GODMODE`.
  `move_player()` hands the player over, with a client or from Discord.
- Captives, the count of thefts, vampires and curses are in the fortress save.
- `/datum/unit_test/fortress_hidden_threats` covers all of it.
