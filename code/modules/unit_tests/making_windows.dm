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

	anvil.ui_act("blow", list("well" = TRUE), ui)
	anvil.ui_act("blow", list("well" = TRUE), ui)
	TEST_ASSERT_EQUAL(ingot.progress_current, 1, "two blows at once count for one")
	anvil.next_blow = 0
	var/whole = ingot.durability
	anvil.ui_act("blow", list("well" = FALSE), ui)
	TEST_ASSERT_EQUAL(ingot.durability, whole - 1, "a bad blow wears the ingot")
	for(var/i in 1 to ingot.progress_need)
		anvil.next_blow = 0
		anvil.ui_act("blow", list("well" = TRUE), ui)
	var/list/data = anvil.ui_data(dwarf)
	TEST_ASSERT_EQUAL(data["blows"], data["needed"], "the piece is done")
	anvil.next_blow = 0
	anvil.ui_act("blow", list("well" = TRUE), ui)
	TEST_ASSERT_EQUAL(ingot.progress_current, data["needed"], "a finished piece takes no more blows")
	var/grade = ingot.grade
	anvil.ui_act("go_on", list(), ui)
	TEST_ASSERT(ingot.grade == grade + 1 && !ingot.progress_current, "it can be worked finer")
	qdel(ui)
	empty_hands(dwarf)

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
