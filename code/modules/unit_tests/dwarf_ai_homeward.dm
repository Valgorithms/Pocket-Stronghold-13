/// An unplayed dwarf far from the fortress that is hungry or thirsty, with nothing in sight,
/// goes home for food and drink, and on to the nearest water when home has none.
/datum/unit_test/dwarf_ai_homeward
	var/datum/fortress_state/old_fort
	var/list/field = list()
	var/list/made = list()

/datum/unit_test/dwarf_ai_homeward/Run()
	old_fort = GLOB.fortress
	GLOB.fortress = new /datum/fortress_state
	// A path along the bottom of the test level and one up its left side, clear of the test room.
	var/z = run_loc_floor_bottom_left.z
	for(var/turf/T as anything in block(locate(3, 3, z), locate(39, 5, z)) | block(locate(3, 3, z), locate(5, 30, z)))
		field[T] = T.type
		T.ChangeTurf(test_turf_type)
	var/turf/home = locate(4, 4, z)
	var/turf/far = locate(39, 4, z)
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Stray", "profession" = "Cook"), far)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	dwarf.drop_all_held_items()
	for(var/obj/item/I in far)
		qdel(I) // what it came with
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_THIRSTY - 10
	TEST_ASSERT(!dwarf_ai_basic_needs(dwarf, controller), "without a home there is nowhere to go")

	var/obj/structure/embark_wagon/wagon = new(home)
	made += wagon
	TEST_ASSERT_EQUAL(dwarf_ai_home(dwarf), wagon, "home is the wagon")
	walk_all(dwarf, controller)
	TEST_ASSERT(get_dist(dwarf, wagon) <= 8, "a thirsty dwarf walks home from afar, but stopped [get_dist(dwarf, wagon)] tiles from it")

	// Nothing to drink there: it isn't held back from its work, until it knows of water.
	TEST_ASSERT(!dwarf_ai_basic_needs(dwarf, controller), "a dwarf with nothing to drink at home goes on with its work")
	var/turf/pond = locate(4, 30, z)
	pond.ChangeTurf(/turf/open/water)
	GLOB.fortress.home_water_until = 0
	walk_all(dwarf, controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/drink) in controller.current_behaviors, "it walks from a dry home to the water, and drinks")
	controller.CancelActions()

	// A hungry one goes home as well.
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.set_nutrition(NUTRITION_LEVEL_HUNGRY - 10)
	dwarf.forceMove(far)
	walk_all(dwarf, controller)
	TEST_ASSERT(get_dist(dwarf, wagon) <= 8, "a hungry dwarf walks home from afar")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.forceMove(far)
	TEST_ASSERT(!dwarf_ai_basic_needs(dwarf, controller), "one that needs nothing stays where it is")

/// Sets dwarf down at the end of each leg it chooses, until it chooses none.
/datum/unit_test/dwarf_ai_homeward/proc/walk_all(mob/living/carbon/human/dwarf, datum/ai_controller/dwarf/controller)
	for(var/leg in 1 to 8)
		controller.CancelActions()
		controller.blackboard["dwarf_failed"] = list()
		if(!dwarf_ai_basic_needs(dwarf, controller) || !(locate(/datum/ai_behavior/dwarf_march/homeward) in controller.current_behaviors))
			return
		var/turf/spot = controller.current_movement_target
		TEST_ASSERT(get_dist(dwarf, spot) <= 30, "one leg is short enough for the path search")
		var/list/path = dwarf_ai_path(dwarf, spot, 2, 0)
		TEST_ASSERT(length(path), "there is a way to the end of the leg")
		dwarf.forceMove(path[length(path)])

/datum/unit_test/dwarf_ai_homeward/Destroy()
	QDEL_LIST(made)
	for(var/turf/T as anything in field)
		T.ChangeTurf(field[T])
	QDEL_NULL(GLOB.fortress)
	GLOB.fortress = old_fort
	return ..()
