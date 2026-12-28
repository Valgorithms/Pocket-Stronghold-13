/// What the plain vars of a thing don't hold comes back from a save as well: the values of armour
/// and weapons, cords, the halves of a brewery, captives, potted trees, chosen recipes, metal half
/// smelted, the taste of food and what ails a dwarf inside.
/datum/unit_test/world_save_kept

/// Fails the test and goes on, so one run names everything that came back wrong.
#define EXPECT(assertion, reason) if(!(assertion)) { Fail("Assertion failed: [reason]") }

/// The record of thing, the way a save file holds it. thing is gone afterwards.
/datum/unit_test/world_save_kept/proc/stored(atom/movable/thing)
	. = json_decode(json_encode(SSworld_save.save_atom(thing)))
	qdel(thing)

/// What comes back when thing is saved and loaded at T.
/datum/unit_test/world_save_kept/proc/reload(atom/movable/thing, turf/T)
	. = SSworld_save.load_atom(stored(thing), T)
	allocated += .

/// Every value of an armour or armour penetration datum, to compare.
/datum/unit_test/world_save_kept/proc/ratings(datum/values)
	. = list()
	for(var/name in list("sharp", "pierce", "blunt", "fire", "acid", "magic", "wound"))
		if(values && (name in values.vars))
			. += "[name] [values.vars[name]]"
	return jointext(., ", ")

/datum/unit_test/world_save_kept/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(A, NORTH)
	check_gear(A)
	check_workshops(A, B)
	check_mechanisms(A, C)
	check_cages(A)
	check_pot(A)
	check_dwarf(A)
	check_animals(A)

/datum/unit_test/world_save_kept/proc/check_gear(turf/A)
	var/obj/item/clothing/suit/heavy_plate/plate = new(A)
	plate.apply_material(/datum/material/steel)
	plate.update_stats(5)
	var/protection = ratings(plate.armor)
	EXPECT(plate.armor.sharp > 0, "a steel plate protects to begin with")
	var/list/record = stored(plate)
	plate = SSworld_save.load_atom(record, A)
	allocated += plate
	EXPECT(ratings(plate.armor) == protection, "armour comes back with its protection ([ratings(plate.armor)], not [protection])")
	EXPECT(plate.grade == 5, "armour comes back with its grade")
	// Saves from before the values were kept.
	record -= "s"
	plate = SSworld_save.load_atom(record, A)
	allocated += plate
	EXPECT(ratings(plate.armor) == protection, "armour in an older save gets its protection back ([ratings(plate.armor)], not [protection])")

	var/obj/item/zwei/zwei = new(A)
	zwei.update_stats(6)
	var/bite = ratings(zwei.armor_penetration)
	var/speed = zwei.melee_cd
	var/force = zwei.force
	var/parts = json_encode(zwei.grade_parts)
	record = stored(zwei)
	for(var/older in list(FALSE, TRUE))
		if(older)
			record -= "s"
		zwei = SSworld_save.load_atom(record, A)
		allocated += zwei
		var/when = older ? "in an older save" : "in a save"
		EXPECT(ratings(zwei.armor_penetration) == bite, "a sword [when] keeps its armour piercing ([ratings(zwei.armor_penetration)], not [bite])")
		EXPECT(zwei.melee_cd == speed && zwei.force == force, "a sword [when] keeps its speed and force")
		EXPECT(json_encode(zwei.grade_parts) == parts, "a sword [when] keeps the grades of its parts")

	var/obj/item/ingot/ingot = new(A)
	ingot.recipe = SSmaterials.smithing_recipes_type[/datum/smithing_recipe/locks]
	ingot = reload(ingot, A)
	EXPECT(ingot.recipe && ingot.recipe.type == /datum/smithing_recipe/locks, "an ingot half worked comes back as what it was to be")

	var/obj/item/reagent_containers/glass/bucket/bucket = new(A)
	bucket.reagents.add_reagent(/datum/reagent/consumable/nutriment, 5, list("plump helmet" = 2))
	bucket = reload(bucket, A)
	var/datum/reagent/food = bucket.reagents.get_reagent(/datum/reagent/consumable/nutriment)
	EXPECT(food && food.volume == 5 && food.data?["plump helmet"], "food comes back with its taste")

/datum/unit_test/world_save_kept/proc/check_workshops(turf/A, turf/B)
	var/obj/structure/crafter/workbench/bench = new(A)
	bench.selected_recipe = new /datum/crafter_recipe/workbench_recipe/dagger(bench)
	bench.busy = TRUE
	bench = reload(bench, A)
	EXPECT(bench.selected_recipe && bench.selected_recipe.type == /datum/crafter_recipe/workbench_recipe/dagger, "a workbench remembers its recipe")
	EXPECT(!bench.busy, "a workbench saved with somebody at it can be used after a load")
	EXPECT(!bench.ready, "a workbench with nothing on it is not ready")
	qdel(bench)

	var/obj/structure/smelter/smelter = new(A)
	smelter.add_smeted_amount(/obj/item/ingot, /datum/material/iron, 0.5)
	smelter = reload(smelter, A)
	EXPECT(smelter.smelting_buffer[/obj/item/ingot]?[/datum/material/iron] == 0.5, "a smelter keeps metal half smelted")
	qdel(smelter)

	var/obj/structure/loom/loom = new(A)
	loom.working = TRUE
	loom = reload(loom, A)
	EXPECT(!loom.working, "a loom saved with somebody at it can be used after a load")
	qdel(loom)

	// The halves come back in either order.
	for(var/right_first in list(FALSE, TRUE))
		var/list/left_record = stored(new /obj/structure/brewery/l(A))
		var/list/right_record = stored(new /obj/structure/brewery/r(B))
		var/obj/structure/brewery/l/left
		var/obj/structure/brewery/r/right
		if(right_first)
			right = SSworld_save.load_atom(right_record, B)
			left = SSworld_save.load_atom(left_record, A)
		else
			left = SSworld_save.load_atom(left_record, A)
			right = SSworld_save.load_atom(right_record, B)
		EXPECT(left.right == right && right.left == left, "the halves of a brewery find each other, [right_first ? "right" : "left"] one first")
		if(!QDELETED(left))
			qdel(left)
		if(!QDELETED(right))
			qdel(right)

/datum/unit_test/world_save_kept/proc/check_mechanisms(turf/A, turf/C)
	var/obj/structure/mechanism/lever/lever = new(A)
	lever.links += "2,0,0"
	lever.links += "3,1,-1"
	lever = reload(lever, A)
	EXPECT(length(lever.links) == 2 && ("2,0,0" in lever.links) && ("3,1,-1" in lever.links), "a lever keeps its cords")
	qdel(lever)

	var/obj/structure/floodgate/gate = new(C)
	gate.open = TRUE
	gate.channel = list("1,0", "2,0")
	gate = reload(gate, C)
	EXPECT(gate.open && length(gate.channel) == 2 && gate.channel[1] == "1,0", "a floodgate knows the water it let in")
	qdel(gate)

/datum/unit_test/world_save_kept/proc/check_cages(turf/A)
	var/obj/structure/cage_trap/cage = new(A)
	var/mob/living/simple_animal/hostile/troll/troll = new(A)
	troll.adjustBruteLoss(7)
	var/health = troll.health
	cage.shut_in(troll)
	EXPECT(!SSworld_save.keep_animal(troll), "a caged animal is not saved a second time beside its cage")
	cage = reload(cage, A)
	EXPECT(istype(cage.captive, /mob/living/simple_animal/hostile/troll) && cage.captive.loc == cage, "a caged animal comes back in its cage")
	EXPECT(cage.density && !cage.loaded, "its cage comes back shut")
	EXPECT(cage.captive?.health == health, "a caged animal keeps its wounds")
	cage.release()
	EXPECT(locate(/mob/living/simple_animal/hostile/troll) in A, "a caged animal can be let out after a load")
	for(troll in A)
		qdel(troll)
	qdel(cage)

	cage = new(A)
	var/mob/living/carbon/human/species/goblin/goblin = new(A)
	var/goblin_name = goblin.real_name
	var/obj/item/pickaxe/pick = new(A)
	goblin.put_in_hand(pick, 1, TRUE)
	cage.shut_in(goblin)
	cage = reload(cage, A)
	var/mob/living/carbon/human/captive = cage.captive
	EXPECT(isgoblin(captive) && captive.loc == cage && captive.real_name == goblin_name, "a caged goblin comes back in its cage")
	EXPECT(istype(captive?.held_items[1], /obj/item/pickaxe), "a caged goblin keeps what it held")
	EXPECT(captive && !HAS_TRAIT(captive, TRAIT_KNOCKEDOUT), "a caged goblin is awake")
	qdel(captive)
	qdel(cage)

/datum/unit_test/world_save_kept/proc/check_pot(turf/A)
	var/obj/structure/sapling_pot/pot = new(A)
	pot.has_dirt = TRUE
	pot.waterlevel = 40
	var/obj/structure/plant/tree/towercap/tree = new(null)
	tree.growthstage = 2
	pot.hold_plant(tree)
	pot = reload(pot, A)
	EXPECT(istype(pot.myplant, /obj/structure/plant/tree/towercap) && pot.myplant.growthstage == 2, "a potted tree comes back as tall as it was")
	EXPECT(pot.myplant?.plot == pot, "a potted tree grows in its pot")
	qdel(pot)

/datum/unit_test/world_save_kept/proc/check_dwarf(turf/A)
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human/species/dwarf, A)
	dwarf.setToxLoss(11)
	dwarf.setOxyLoss(9)
	dwarf.blood_volume = 400
	var/obj/item/organ/liver = dwarf.getorganslot(ORGAN_SLOT_LIVER)
	liver?.setOrganDamage(20)
	var/list/record = json_decode(json_encode(SSworld_save.save_dwarf(dwarf)))
	qdel(dwarf)
	dwarf = SSworld_save.load_dwarf(record)
	allocated += dwarf
	EXPECT(round(dwarf.getToxLoss()) == 11, "a dwarf stays poisoned")
	EXPECT(round(dwarf.getOxyLoss()) == 9, "a dwarf stays short of breath")
	EXPECT(round(dwarf.blood_volume) == 400, "a dwarf's lost blood stays lost")
	liver = dwarf.getorganslot(ORGAN_SLOT_LIVER)
	EXPECT(liver?.damage == 20, "a dwarf's hurt liver stays hurt")

	// A founder is made asleep, with its tools in its hands.
	var/mob/living/carbon/human/sleeper = allocate(/mob/living/carbon/human/species/dwarf, A)
	fortress_put_to_sleep(sleeper)
	var/datum/outfit/outfit = new
	outfit.r_hand = /obj/item/pickaxe
	outfit.l_hand = /obj/item/shovel
	sleeper.equipOutfit(outfit)
	EXPECT(locate(/obj/item/pickaxe) in sleeper.held_items, "somebody asleep is given what the right hand is to hold")
	EXPECT(locate(/obj/item/shovel) in sleeper.held_items, "somebody asleep is given what the left hand is to hold")

/datum/unit_test/world_save_kept/proc/check_animals(turf/A)
	var/mob/living/simple_animal/pet/cat/cat = allocate(/mob/living/simple_animal/pet/cat, A)
	var/obj/structure/cage_trap/cage = allocate(/obj/structure/cage_trap, A)
	if(A.z in SSworld_save.saved_levels())
		EXPECT(SSworld_save.keep_animal(cat), "a cat is kept wherever it strolls")
	cat.forceMove(cage)
	EXPECT(!SSworld_save.keep_animal(cat), "a cat in a cage is left to the cage")
	cat.forceMove(A)

#undef EXPECT
