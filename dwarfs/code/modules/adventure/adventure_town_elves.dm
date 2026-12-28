// How elves live in their own settlements (Adventure Mode). A town of theirs is planned and
// run like any other (adventure_town.dm, adventure_town_work.dm); this file has what is
// different. They work no metal: where others have a smith they have a bowyer, their tools
// and weapons have heads of wood and bone, and nothing forged lies on their stalls. They fell
// no trees, so the wood yard splits what the wind brought down. A weaver works the looms that
// stand in their houses.

/// What elves sell, all of it out of wood, cloth and the ground. Leather and tallow they would not take from
/// a dwarf either (race_refuses()).
/proc/elf_goods()
	var/static/list/goods = list("bow", "arrows", "wooden_spear", "wooden_shield", "tunic", "cloth", "bandages", "satchel", "torch", "splints",
		"crutch", "carrot", "potato", "beer")
	return goods

/datum/adventure_state/proc/is_elven()
	return place?["race"] == "elf"

/// TRUE when good id is sold in this place at all.
/datum/adventure_state/proc/sold_here(id)
	return !is_elven() || (id in elf_goods())

/// What an elven stall shows, or null anywhere else.
/datum/town_life/proc/elven_stall_goods(role)
	if(!state.is_elven())
		return null
	switch(role)
		if("grocer")
			return list("carrot", "potato", "carrot", "potato", "beer")
		if("outfitter")
			return list("tunic", "satchel", "wooden_shield", "tunic", "bandages", "torch")
	return list("bow", "arrows", "wooden_spear", "wooden_shield", "tunic", "cloth", "tunic", "bandages")

/// What lies on the table of the smithy, or of the bowyer.
/datum/town_life/proc/workshop_goods()
	return state.is_elven() ? list("bow", "bow", "arrows", "wooden_spear", "wooden_shield") : list("iron_sword", "iron_axe", "iron_spear", "iron_helmet")

// ---- the people -------------------------------------------------------------------

/// Elven towns saved before elves had a look of their own have humans living in them. They
/// are elves from now on, under the names they had, and nobody works the forge any more.
/// Whoever came from elsewhere stays as they are.
/datum/adventure_state/proc/make_elves_of(list/residents)
	for(var/list/resident as anything in residents)
		if(resident["race"] != "human" || resident["role"] == "retired adventurer")
			continue
		resident["race"] = "elf"
		resident -= "look"
		if(resident["role"] == "smith")
			resident["role"] = "villager"

/// What an elf wears for a role in their own town.
/proc/elf_outfit(role)
	switch(role)
		if("guard", "wanderer")
			return /datum/outfit/elf/archer
		if("bowyer")
			return /datum/outfit/elf/bowyer
		if("gardener")
			return /datum/outfit/elf/gardener
		if("woodcutter")
			return /datum/outfit/elf/gatherer
		if("herder")
			return /datum/outfit/elf/herder
		if("performer")
			return /datum/outfit/elf/bard
	return /datum/outfit/elf

/datum/outfit/elf
	name = "Elf"
	uniform = /obj/item/clothing/under/tunic/random
	shoes = /obj/item/clothing/shoes/leather_boots

/datum/outfit/elf/archer
	name = "Elven Archer"
	suit = /obj/item/clothing/suit/leather_vest
	suit_grade = 1
	suit_store = /obj/item/spear
	suit_store_materials = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/wood/pine/treated)
	suit_store_grade = 2
	back = /obj/item/gun/bow
	back_materials = list(PART_PLANKS = /datum/material/wood/pine/treated, PART_STRING = /datum/material/cloth/cotton)
	back_grade = 2
	belt = /obj/item/storage/quiver/arrows/full/wooden

/datum/outfit/elf/bowyer
	name = "Bowyer"
	r_hand = /obj/item/kitchen/knife
	r_hand_materials = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/bone)
	r_hand_grade = 2

/datum/outfit/elf/gardener
	name = "Elven Gardener"
	r_hand = /obj/item/hoe
	r_hand_materials = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/bone)
	r_hand_grade = 2

/datum/outfit/elf/gatherer
	name = "Wood Gatherer"
	back = /obj/item/axe
	back_materials = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/bone)
	back_grade = 2

/datum/outfit/elf/herder
	name = "Elven Herder"
	l_hand = /obj/item/reagent_containers/glass/bucket
	l_hand_materials = list(PART_PLANKS = /datum/material/wood/pine/treated, PART_INGOT = /datum/material/wood/pine/treated)

/datum/outfit/elf/bard
	name = "Elven Bard"
	l_hand = /obj/item/lute

/// Arrows shaved to a point, for people who work no metal.
/obj/item/storage/quiver/arrows/full/wooden
	arrow_materials = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/wood/pine/treated)
	arrow_grade = 2
	craft_value = 8

/// What elves say over their work, or null for what anybody says.
/proc/elf_town_lines(role, part)
	if(part == TOWN_EVENING && !(role in list("guard", "innkeeper", "performer", "wanderer")))
		return null
	switch(role)
		if("trader")
			return list("A bow, bent from one branch.", "This cloth was on the loom yesterday.", "Look all you like.", "No iron here. You won't need it.")
		if("grocer")
			return list("Bread, baked this morning!", "Carrots, pulled today!", "The roots are sweet this year.", "Mind the flies.")
		if("bowyer")
			return list("With the grain. Always with the grain.", "This one wants to be a bow.", "Mind the shavings.", "Straight enough to fly.")
		if("woodcutter")
			return list("This one came down in the storm.", "Mind the splinters.", "The wind was kind to us this week.")
		if("weaver")
			return list("One more row.", "The blue came out well.", "Who has my shuttle?")
		if("guard")
			return list("All quiet.", "Walk softly.", "I see you.", "Nothing under the trees.")
	return null

// ---- the bowyer and the weaver -------------------------------------------------------

/// The bowyer's: a roof on three walls like a smithy, with a table to shape wood on.
/datum/adventure_town/proc/build_bowyer(datum/town_lot/lot)
	for(var/b in 0 to lot.d - 1)
		for(var/a in 0 to lot.w - 1)
			var/turf/T = state.at(lot.x_of(a, b), lot.y_of(a, b))
			T = T.ChangeTurf(floor, /turf/open/floor/dirt)
			T.roofed = TRUE
			if(!a || a == lot.w - 1 || b == lot.d - 1)
				T.PlaceOnTop(wall)
	put_stack(lot, /obj/item/stack/sheet/planks, 1, 4, 40, /datum/material/wood/pine/treated)
	town.note_in(lot, "bow wood", 1, 3, "in")
	// The table is two tiles long from west to east, whichever way the building looks.
	var/across = lot.facing & (NORTH|SOUTH)
	var/turf/one = state.at(lot.x_of(3, 4), lot.y_of(3, 4))
	var/turf/other = across ? state.at(lot.x_of(4, 4), lot.y_of(4, 4)) : state.at(lot.x_of(3, 3), lot.y_of(3, 3))
	var/obj/structure/crafter/carpenter_table/bench = new(one.x < other.x ? one : other)
	bench.apply_material(list(PART_PLANKS = /datum/material/wood/pine/treated, PART_INGOT = /datum/material/bone))
	if(across)
		town.note_in(lot, "bow bench", 3, 3, "in")
	else
		town.note_in(lot, "bow bench", 4, 3, "less")
	put_barrel(lot, 6, 4)
	town.note_in(lot, "barrel", 6, 3, "in")
	for(var/i in 1 to 3)
		put(lot, /obj/item/log, 1, 1)
	put_tables(lot, 5, 0, 6, 0)
	town.note_in(lot, "smith goods", 5, 1, "out")
	town.note_in(lot, "smith table", 5, 0)
	town.note_in(lot, "smith table", 6, 0)
	town.note_in(lot, "customer", 5, -1, "in")
	put_torch(lot, 2, 4, "in")
	put_sign(lot, 0, -1, "Bows", "axe")

/// A loom against the back wall of an elven home, beside its middle.
/datum/adventure_town/proc/put_house_loom(datum/town_lot/lot)
	var/a = round(lot.w / 2) + 1
	if(a >= lot.w - 2) // the bed is there
		a -= 2
	var/obj/structure/loom/loom = put(lot, /obj/structure/loom, a, lot.d - 2)
	loom.apply_material(list(PART_PLANKS = /datum/material/wood/pine/treated, PART_INGOT = /datum/material/bone))
	town.note_in(lot, "house loom", a, lot.d - 3, "in")

/// Takes planks to the table, shapes something out of them and puts it on show.
/datum/ai_controller/dwarf/townsfolk/proc/bowyer_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/list/bench = town.spot("bow bench")
	if(!bench)
		return null
	. = list()
	if(!storey_locate_at(/obj/item/stack/sheet/planks, town.front_of(bench)))
		. += list(list(town.spot("bow wood"), PROC_REF(act_take_planks), 3))
	. += list(list(bench, PROC_REF(act_carve)))
	. += list(list(town.spot("smith goods"), PROC_REF(act_show), "smith table"))
	. += list(list(town.spot("smith goods"), PROC_REF(act_wait), 10))

/datum/ai_controller/dwarf/townsfolk/proc/act_carve(mob/living/carbon/human/H, datum/town_life/town)
	var/turf/bench = get_step(H, H.dir)
	var/obj/item/knife = dwarf_ai_tool(H, TOOL_KNIFE)
	var/obj/item/stack/sheet/planks/planks = carried(H, /obj/item/stack/sheet/planks)
	if(planks && !lay(H, planks, bench))
		return FALSE
	planks = storey_locate_at(/obj/item/stack/sheet/planks, bench)
	if(!planks || !knife || !rest(H, town, 1) || !dwarf_ai_wield(H, knife))
		return FALSE
	small_talk(H, town, 15)
	for(var/work in list("saw", "chisel", "saw"))
		playsound(bench, 'dwarfs/sounds/structures/crafters/carpenter.ogg', 40, TRUE)
		if(!toil(H, planks, 6, work) || QDELETED(town) || QDELETED(planks) || planks.loc != bench)
			return FALSE
	qdel(planks)
	return take(H, adventure_make_good(pick(town.workshop_goods()), bench)) && rest(H, town, 1)

/// Weaves at a loom in one of the houses and takes the cloth to the trader.
/datum/ai_controller/dwarf/townsfolk/proc/weaver_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/list/at_loom = town.any("house loom", H)
	if(!at_loom || round_number % 3 == 2)
		return villager_steps(H, town)
	. = list(list(at_loom, PROC_REF(act_weave)))
	for(var/list/other as anything in GLOB.fortress.adventure_place["residents"])
		if(other["role"] != "trader" || other["dead"])
			continue
		. += list(list(town.spot("customer", other["stall"]), PROC_REF(act_show), "stall [other["stall"]]"))
		return

/datum/ai_controller/dwarf/townsfolk/proc/act_weave(mob/living/carbon/human/H, datum/town_life/town)
	var/turf/T = get_step(H, H.dir)
	var/obj/structure/loom/loom = storey_locate_at(/obj/structure/loom, T)
	if(!loom || loom.working)
		return FALSE
	var/obj/item/stack/sheet/cloth/cloth = storey_locate_at(/obj/item/stack/sheet/cloth, T) // from a round that was broken off
	if(!cloth)
		if(!loom.ready)
			var/obj/item/stack/sheet/string/thread = new(H.loc, 5)
			thread.apply_material(/datum/material/cloth/cotton)
			if(!take(H, thread) || !rest(H, town, 2))
				return FALSE
			H.limb_use(loom, thread)
			loom.attackby(thread, H)
			if(!QDELETED(thread) && thread.loc == H)
				H.dropItemToGround(thread)
			if(!loom.ready || !rest(H, town, 1))
				return FALSE
		small_talk(H, town)
		loom.attack_hand(H)
		if(QDELETED(loom))
			return FALSE
		cloth = storey_locate_at(/obj/item/stack/sheet/cloth, T)
	return take(H, cloth) && rest(H, town, 1)
