/datum/ritual
	var/name = "ritual"
	var/true_name = "basetirual" // to identify ritual in dwarf altar.perform_rite()
	var/desc = ""
	var/cost = 0
	/// What its picture in the altar's window shows, or null.
	var/shown

/datum/ritual/summon_seeds
	name = "Ritual of earth"
	true_name = "seeds"
	desc = "Two to four seeds for your farms."
	cost = 150
	shown = /obj/item/growable/seeds/plump_helmet

/datum/ritual/summon_dwarf
	name = "Ritual of mitosis"
	true_name = "dwarf"
	desc = "A new dwarf rises from the altar as soon as somebody without a body answers."
	cost = 300

/datum/ritual/summon_frog
	name = "Ritual of quack"
	true_name = "frog"
	desc = "A frog. It bites back."
	cost = 500
	shown = /mob/living/simple_animal/hostile/retaliate/frog

/datum/ritual/summon_tools
	name = "Ritual of metal"
	true_name = "tools"
	desc = "A smithing hammer, tongs, a builder's hammer, a chisel and a pickaxe."
	cost = 800
	shown = /obj/item/smithing_hammer
