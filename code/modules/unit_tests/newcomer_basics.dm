/// What a new player meets in the first hour: the ready wagon brings the hammer every
/// building needs, dead crops can be cleared, potatoes and onions grow in soil, blueprints
/// and tables take only what they need, and nobody arrives in the river.
/datum/unit_test/newcomer_basics/Run()
	var/datum/embark_plan/plan = new
	plan.play_now()
	TEST_ASSERT(plan.supplies["builder_hammer"], "Play Now brings a builder's hammer")
	TEST_ASSERT(plan.points_left() >= 0, "Play Now still fits the embark points")

	var/turf/T = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, T)

	// A crop that dies unripe can be cleared with an empty hand.
	var/obj/structure/farm_plot/soil/plot = allocate(/obj/structure/farm_plot/soil, get_step(T, EAST))
	for(var/seed_type in list(/obj/item/growable/seeds/potato, /obj/item/growable/seeds/onion))
		var/obj/item/growable/seeds/seeds = allocate(seed_type, T)
		TEST_ASSERT(plot.takes_seeds(seeds), "[seeds] grow in a soil plot")
	var/obj/structure/plant/crop = new /obj/structure/plant/garden/crop/turnip(plot.loc)
	plot.take_plant(crop)
	crop.plantdies()
	TEST_ASSERT(crop.dead && !crop.harvestable, "the crop died before it was ripe")
	crop.attack_hand(dwarf)
	TEST_ASSERT(QDELETED(crop) && !plot.myplant, "clicking a dead crop clears it from its plot")

	// A blueprint leaves alone what it has no use for.
	var/obj/structure/blueprint/smelter/print = allocate(/obj/structure/blueprint/smelter, get_step(T, NORTH))
	var/obj/item/stack/sheet/planks/planks = allocate(/obj/item/stack/sheet/planks, T, 10)
	print.attackby(planks, dwarf)
	TEST_ASSERT_EQUAL(planks.amount, 10, "a smelter blueprint takes no planks")
	TEST_ASSERT(!length(print.contents), "nothing was put in the blueprint")

	// A table with nothing chosen isn't hit with what the player meant to put on it.
	var/obj/structure/crafter/carpenter_table/table = allocate(/obj/structure/crafter/carpenter_table, get_step(T, NORTHEAST))
	var/obj/item/pickaxe/pickaxe = allocate(/obj/item/pickaxe, T)
	var/whole = table.obj_integrity
	table.attackby(pickaxe, dwarf)
	TEST_ASSERT_EQUAL(table.obj_integrity, whole, "a table with nothing chosen takes no blow")
	TEST_ASSERT(table.set_recipe(/datum/crafter_recipe/workbench_recipe/dagger), "a recipe can be chosen")
	TEST_ASSERT(table.set_recipe(/datum/crafter_recipe/workbench_recipe/s_shield), "another can be chosen while the table is empty")
	TEST_ASSERT(istype(table.selected_recipe, /datum/crafter_recipe/workbench_recipe/s_shield), "the new choice counts")
	var/obj/item/partial/dagger/blade = allocate(/obj/item/partial/dagger, T)
	table.attackby(blade, dwarf)
	TEST_ASSERT(blade.loc != table, "a table takes nothing its recipe doesn't need")
	TEST_ASSERT_EQUAL(table.obj_integrity, whole, "a table takes no blow from the wrong thing")
	table.attackby(planks, dwarf)
	TEST_ASSERT(!table.set_recipe(/datum/crafter_recipe/workbench_recipe/dagger), "the choice stands once something lies on the table")

	// Arrivals stand on dry land while there is any.
	var/turf/shore = get_step(get_step(T, NORTHEAST), NORTHEAST)
	var/old_type = shore.type
	shore = shore.ChangeTurf(/turf/open/water)
	var/list/spots = fortress_arrival_spots(T)
	var/wet = (shore in spots)
	shore.ChangeTurf(old_type)
	TEST_ASSERT(length(spots), "there is room to arrive")
	TEST_ASSERT(!wet, "nobody arrives in the water")

	// Everybody gets a tile of their own, also when the nearest ones run out.
	var/room = length(spots)
	var/list/taken = list()
	for(var/n in 1 to room)
		taken |= fortress_take_spot(spots, T)
	TEST_ASSERT_EQUAL(length(taken), room, "no tile is given out twice")
	TEST_ASSERT(!length(spots), "each tile given out is off the list")
	TEST_ASSERT(isturf(fortress_take_spot(spots, T)), "a late arrival still gets a tile")

/// The drink step ticks off when a drink stockpile is marked out.
/datum/unit_test/newcomer_drink_step/Run()
	var/datum/fortress_state/fort = new
	var/datum/stockpile/pile = new
	pile.kind = stockpile_kind("drink")
	fort.stockpiles += pile
	fort.check_first_steps()
	TEST_ASSERT(fort.first_steps_done["drink"], "a drink stockpile ticks off the drink step")
