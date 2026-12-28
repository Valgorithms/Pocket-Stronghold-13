/// The windows for making things: what they show, and that they take only what the game allows.
/datum/unit_test/making_windows

/datum/unit_test/making_windows/proc/check_things(list/things, what)
	TEST_ASSERT(length(things), "[what]: there is something to pick from")
	for(var/list/thing as anything in things)
		TEST_ASSERT(length(thing["name"]), "[what]: [thing["id"]] has a name")
		TEST_ASSERT(length(thing["picture"]) > 60, "[what]: [thing["name"]] has a picture")
		for(var/list/need as anything in thing["needs"])
			TEST_ASSERT(length(need["name"]) && need["amount"] > 0, "[what]: [thing["name"]] says what it needs and how much")

/datum/unit_test/making_windows/proc/empty_hands(mob/living/carbon/human/dwarf)
	for(var/obj/item/held in dwarf.held_items)
		qdel(held)

/datum/unit_test/making_windows/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, base)
	dwarf.set_species(/datum/species/dwarf)
	usr = dwarf // whoever clicks in a window

	workshop(dwarf, get_step(base, EAST))
	anvil(dwarf, get_step(base, NORTH))
	stack(dwarf)
	hammer(dwarf)
	cookbook(dwarf)

/datum/unit_test/making_windows/proc/workshop(mob/living/carbon/human/dwarf, turf/spot)
	for(var/kind in subtypesof(/obj/structure/crafter))
		var/obj/structure/crafter/table = kind
		check_things(workshop_recipes(initial(table.used_recipe_type)), "[kind]")

	var/obj/structure/crafter/workbench/bench = allocate(/obj/structure/crafter/workbench, spot)
	var/datum/tgui/ui = new(dwarf, bench, "_Workshop")
	bench.ui_act("choose", list("id" = "/datum/crafter_recipe/tailor_recipe"), ui)
	TEST_ASSERT(!bench.selected_recipe, "a workbench doesn't sew")
	bench.ui_act("choose", list("id" = "/obj/item/dagger"), ui)
	TEST_ASSERT(!bench.selected_recipe, "only a recipe can be picked")
	bench.ui_act("choose", list("id" = "/datum/crafter_recipe/workbench_recipe/dagger"), ui)
	TEST_ASSERT(istype(bench.selected_recipe, /datum/crafter_recipe/workbench_recipe/dagger), "a dagger can be picked")

	var/obj/item/partial/dagger/blade = allocate(/obj/item/partial/dagger, spot)
	bench.attackby(blade, dwarf)
	var/list/data = bench.ui_data(dwarf)
	TEST_ASSERT_EQUAL(data["have"]["/obj/item/partial/dagger"], 1, "the window counts what lies on the table")
	TEST_ASSERT(data["begun"] && !data["ready"], "one part of two is there")
	bench.ui_act("choose", list("id" = "/datum/crafter_recipe/workbench_recipe/sword"), ui)
	TEST_ASSERT(istype(bench.selected_recipe, /datum/crafter_recipe/workbench_recipe/dagger), "nothing else can be picked while something lies there")
	bench.ui_act("take_back", list(), ui)
	TEST_ASSERT_EQUAL(blade.loc, bench.loc, "what lay on the table comes back")
	TEST_ASSERT(!length(bench.contents), "the table is empty again")

	bench.attackby(blade, dwarf)
	bench.attackby(allocate(/obj/item/weapon_hilt, spot), dwarf)
	TEST_ASSERT(bench.ui_data(dwarf)["ready"], "everything is there")
	bench.selected_recipe.crafting_time = 0
	bench.assemble(dwarf)
	TEST_ASSERT(locate(/obj/item/dagger) in spot, "the dagger is made")
	TEST_ASSERT(!bench.selected_recipe && !bench.busy, "the table is free again")
	qdel(ui)

/datum/unit_test/making_windows/proc/anvil(mob/living/carbon/human/dwarf, turf/spot)
	check_things(anvil_recipes(), "anvil")
	var/obj/structure/anvil/anvil = allocate(/obj/structure/anvil, spot)
	anvil.apply_material(/datum/material/iron)
	TEST_ASSERT(!length(anvil.ui_data(dwarf)), "an empty anvil has nothing to show")
	var/obj/item/ingot/ingot = allocate(/obj/item/ingot, anvil)
	ingot.apply_material(/datum/material/copper)
	anvil.current_ingot = ingot
	TEST_ASSERT(anvil.why_not(dwarf), "nobody forges without a hammer")
	dwarf.put_in_hands(allocate(/obj/item/smithing_hammer, spot))
	TEST_ASSERT(anvil.why_not(dwarf), "nobody forges a cold ingot")
	ingot.set_temp(MAX_INGOT_TEMP)
	TEST_ASSERT(!anvil.why_not(dwarf), "a hot ingot can be worked")

	var/datum/tgui/ui = new(dwarf, anvil, "_Anvil")
	TEST_ASSERT(!("/datum/smithing_recipe/steel" in anvil.ui_data(dwarf)["fitting"]), "copper doesn't become steel")
	anvil.ui_act("choose", list("id" = "/datum/smithing_recipe/steel"), ui)
	TEST_ASSERT(!ingot.recipe, "and the anvil refuses it")
	anvil.ui_act("choose", list("id" = "/datum/smithing_recipe/dagger"), ui)
	TEST_ASSERT(istype(ingot.recipe, /datum/smithing_recipe/dagger), "copper becomes a dagger")
	anvil.ui_act("choose", list("id" = "/datum/smithing_recipe/sword"), ui)
	TEST_ASSERT(istype(ingot.recipe, /datum/smithing_recipe/dagger), "a choice stands")

	hammering(anvil, ingot, dwarf, ui)
	qdel(ui)
	empty_hands(dwarf)

/// Every kind of blow does what the window says it does, and only blows a hammer can strike count.
/datum/unit_test/making_windows/proc/hammering(obj/structure/anvil/anvil, obj/item/ingot/ingot, mob/living/carbon/human/dwarf, datum/tgui/ui)
	var/list/data = anvil.ui_data(dwarf)
	var/datum/forging/work = anvil.forging
	TEST_ASSERT_EQUAL(length(data["spots"]), 2, "two spots want a blow")
	TEST_ASSERT(abs(data["spots"][1] - data["spots"][2]) > data["width"], "and lie apart")

	// Known places, and nothing in the way of the next blow.
	work.spots = list(0.3, 0.8)
	anvil.ui_act("blow", list("place" = 0.3), ui)
	TEST_ASSERT_EQUAL(ingot.progress_current, 2, "a true blow does the work of two")
	TEST_ASSERT(work.spots[1] != 0.3 && work.spots[2] == 0.8, "a spot worked down gives way to another")
	anvil.ui_act("blow", list("place" = 0.8), ui)
	TEST_ASSERT_EQUAL(ingot.progress_current, 2, "two blows at once count for one")
	work.last_time -= 4
	anvil.ui_act("blow", list("place" = 0.8), ui)
	TEST_ASSERT_EQUAL(ingot.progress_current, 2, "the hammer can't cross half the metal in that time")
	work.last_time = 0
	anvil.ui_act("blow", list("place" = "0.8"), ui)
	anvil.ui_act("blow", list("well" = TRUE), ui)
	TEST_ASSERT_EQUAL(ingot.progress_current, 2, "a blow has to fall somewhere")
	anvil.ui_act("blow", list("place" = 0.8 + data["width"] * 0.4), ui)
	TEST_ASSERT_EQUAL(ingot.progress_current, 3, "a blow on the side of a spot does the work of one")

	var/whole = ingot.durability
	work.spots = list(0.3, 0.8)
	work.last_time = 0
	anvil.ui_act("blow", list("place" = 0.8 - data["width"] * 0.7), ui)
	TEST_ASSERT(ingot.progress_current == 3 && ingot.durability == whole, "a blow just beside a spot glances off")
	TEST_ASSERT_EQUAL(work.spots[2], 0.8, "and leaves the spot standing")
	work.last_time = 0
	anvil.ui_act("blow", list("place" = 0.55), ui)
	TEST_ASSERT_EQUAL(ingot.durability, whole - 1, "a blow anywhere else wears the ingot")

	var/wide = anvil.ui_data(dwarf)["width"]
	ingot.set_temp(50)
	TEST_ASSERT(anvil.ui_data(dwarf)["width"] < wide, "cooling metal gives less room")
	ingot.set_temp(MAX_INGOT_TEMP)

	while(!ingot.is_forged())
		work.last_time = 0
		TEST_ASSERT(work.strike(dwarf, work.spots[1]), "a blow falls")
	data = anvil.ui_data(dwarf)
	TEST_ASSERT_EQUAL(data["work"], data["needed"], "the piece is done, and no further than that")
	work.last_time = 0
	anvil.ui_act("blow", list("place" = work.spots[1]), ui)
	TEST_ASSERT_EQUAL(ingot.progress_current, data["needed"], "a finished piece takes no more blows")

	var/grade = ingot.grade
	anvil.ui_act("go_on", list(), ui)
	TEST_ASSERT(ingot.grade == grade + 1 && !ingot.progress_current, "it can be worked finer")
	TEST_ASSERT(anvil.ui_data(dwarf)["pass_time"] < data["pass_time"], "with a faster hammer")
	anvil.ui_act("go_on", list(), ui)
	TEST_ASSERT_EQUAL(ingot.grade, grade + 1, "one round at a time")
	ingot.grade = 40
	data = anvil.ui_data(dwarf)
	TEST_ASSERT(data["pass_time"] >= 0.7 && data["width"] > 0, "the hammer has a top speed")

	ingot.durability = 1
	work.spots = list(0.3, 0.8)
	work.last_time = 0
	anvil.ui_act("blow", list("place" = 0.55), ui)
	TEST_ASSERT(QDELETED(ingot) && !anvil.current_ingot, "one bad blow too many breaks the ingot")
	TEST_ASSERT(anvil.ui_data(dwarf)["broken"], "and the window shows it")

/// Work of a high grade can come out of the water as a masterwork, each piece by its own chance.
/datum/unit_test/masterwork_from_the_anvil

/datum/unit_test/masterwork_from_the_anvil/Run()
	TEST_ASSERT_EQUAL(masterwork_chance(5), 0, "the fifth grade is as far as it goes for sure")
	TEST_ASSERT_EQUAL(masterwork_chance(MASTERWORK_SURE_GRADE), 100, "and there is a grade that never fails")
	var/obj/structure/barrel/barrel = allocate(/obj/structure/barrel)
	barrel.reagents.add_reagent(/datum/reagent/water, 100)
	var/obj/item/tongs/tongs = allocate(/obj/item/tongs)
	var/obj/item/ingot/ingot = new(tongs)
	ingot.recipe = SSmaterials.smithing_recipes_type[/datum/smithing_recipe/locks] // two to four of them
	ingot.progress_current = ingot.progress_need + 1
	ingot.grade = MASTERWORK_SURE_GRADE
	barrel.reagents.expose(ingot, TOUCH, 10)
	var/made = 0
	for(var/obj/item/lock/lock in barrel.loc)
		made++
		TEST_ASSERT_EQUAL(lock.grade, 6, "every piece of sure work is a masterwork")
		allocated += lock
	TEST_ASSERT(made >= 2, "the locks are made")

/datum/unit_test/making_windows/proc/stack(mob/living/carbon/human/dwarf)
	var/obj/item/stack/sheet/tallow/tallow = allocate(/obj/item/stack/sheet/tallow, dwarf.loc, 3)
	dwarf.put_in_hands(tallow)
	check_things(tallow.ui_static_data(dwarf)["recipes"], "tallow")
	var/datum/stack_recipe/candle = tallow.recipes[1]
	candle.time = 0
	var/datum/tgui/ui = new(dwarf, tallow, "_Stack")
	tallow.ui_act("make", list("id" = REF(candle), "times" = 0.01), ui)
	tallow.ui_act("make", list("id" = REF(candle), "times" = 3), ui)
	tallow.ui_act("make", list("id" = REF(dwarf), "times" = 1), ui)
	TEST_ASSERT_EQUAL(tallow.amount, 3, "a part of a candle, three in one go or something else can't be asked for")
	tallow.ui_act("make", list("id" = REF(candle), "times" = 1), ui)
	TEST_ASSERT_EQUAL(tallow.amount, 2, "a candle takes one piece of tallow")
	TEST_ASSERT(locate(/obj/item/flashlight/fueled/candle) in dwarf, "the candle is in the other hand")
	candle.time = 30
	qdel(ui)
	empty_hands(dwarf)

/datum/unit_test/making_windows/proc/hammer(mob/living/carbon/human/dwarf)
	var/obj/item/builder_hammer/hammer = allocate(/obj/item/builder_hammer, dwarf.loc)
	dwarf.put_in_hands(hammer)
	check_things(hammer.blueprints_data(), "building hammer")
	TEST_ASSERT_EQUAL(length(hammer.blueprints_data()), length(hammer.buildable_blueprints()), "every blueprint is shown")
	var/datum/tgui/ui = new(dwarf, hammer, "_BuilderHammer")
	hammer.ui_act("select_blueprint", list("path" = "/obj/structure/blueprint/large"), ui)
	TEST_ASSERT(!hammer.selected_blueprint, "what the window doesn't show can't be picked")
	hammer.ui_act("select_blueprint", list("path" = "/obj/structure/blueprint/door"), ui)
	TEST_ASSERT_EQUAL(hammer.selected_blueprint, /obj/structure/blueprint/door, "a door can be picked")
	empty_hands(dwarf)

/datum/unit_test/making_windows/proc/cookbook(mob/living/carbon/human/dwarf)
	check_things(GLOB.cookbook.dishes(), "cookbook")
	var/list/data = GLOB.cookbook.ui_static_data(dwarf)
	var/all = length(GLOB.cookbook.dishes())
	TEST_ASSERT_EQUAL(length(data["dishes"]) + data["unknown"], all, "every dish is known or counted as unknown")
	TEST_ASSERT(data["unknown"] > 0, "a beginner doesn't know every dish")
	var/datum/skill/cooking = dwarf.get_skill(/datum/skill/cooking)
	cooking.level = 11
	TEST_ASSERT_EQUAL(length(GLOB.cookbook.ui_static_data(dwarf)["dishes"]), all, "a legendary cook knows them all")
