/// Dwarf AI, phase 3: the storey-aware path search, digging and felling designations.
/// An AI miner goes to dig marked rock with the pick it carries; a dwarf without an
/// axe fetches one before felling a marked tree; finished designations clear.
/datum/unit_test/fortress_dwarf_labour
	var/list/made = list()

/datum/unit_test/fortress_dwarf_labour/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Digger", "profession" = "Miner"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "the dwarf is run by the AI")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL

	var/list/path = dwarf_ai_path(dwarf, locate(base.x + 2, base.y + 2, base.z), 0)
	TEST_ASSERT_EQUAL(length(path), 4, "the path search walks four steps to the far corner")

	var/turf/rock = locate(base.x + 2, base.y, base.z)
	rock = rock.ChangeTurf(/turf/closed/mineral/stone)
	TEST_ASSERT(dwarf_ai_tool(dwarf, TOOL_PICKAXE), "the miner carries a pick")
	TEST_ASSERT(fort.designate(rock, 0, "dig"), "rock is marked for digging")
	var/obj/effect/designation/mark = locate() in rock
	TEST_ASSERT(mark && mark.layer > rock.layer, "the mark shows on top of the rock")
	TEST_ASSERT(!fort.designate(locate(base.x + 1, base.y + 1, base.z), 0, "dig"), "open floor can't be marked for digging")
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/dig) in controller.current_behaviors, "an AI miner goes to dig the marked rock")
	TEST_ASSERT_EQUAL(controller.current_movement_target, rock, "it digs the marked tile")
	controller.CancelActions()
	var/stood_at = dwarf.pixel_x
	var/matrix/stance = matrix(dwarf.transform)
	dwarf.work_swing(rock)
	TEST_ASSERT_EQUAL(dwarf.pixel_x, stood_at, "a swing at the rock ends where it began")
	TEST_ASSERT(dwarf.transform ~= stance, "and in the same stance")

	var/obj/structure/anvil/anvil = allocate(/obj/structure/anvil, locate(base.x + 1, base.y + 1, base.z))
	var/obj/item/ingot/ingot = allocate(/obj/item/ingot, anvil)
	anvil.current_ingot = ingot
	anvil.hit(dwarf)
	TEST_ASSERT_EQUAL(ingot.progress_current, 1, "a blow on the anvil works the ingot")
	var/obj/effect/temp_visual/anvil_sparks/embers = locate() in get_turf(anvil)
	TEST_ASSERT(embers, "and embers fly off it")
	qdel(embers)
	anvil.miss(dwarf)
	TEST_ASSERT(!(locate(/obj/effect/temp_visual/anvil_sparks) in get_turf(anvil)), "a bad blow throws none")
	TEST_ASSERT_EQUAL(dwarf.pixel_x, stood_at, "the smith ends each blow where it began")
	TEST_ASSERT(dwarf.transform ~= stance, "and in the same stance")
	qdel(anvil)

	var/turf/dug = rock.ChangeTurf(/turf/open/floor/rock)
	fort.check_designations()
	TEST_ASSERT(!fort.designations[designation_key(dug, 0)], "the designation clears once the rock is dug")

	var/obj/structure/plant/tree/tree = allocate(/obj/structure/plant/tree/towercap, locate(base.x + 2, base.y + 2, base.z))
	TEST_ASSERT(fort.designate(get_turf(tree), 0, "chop"), "a tree is marked for felling")
	var/obj/item/axe/axe = allocate(/obj/item/axe, locate(base.x + 1, base.y, base.z))
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fetch_tool) in controller.current_behaviors, "a dwarf without an axe fetches one")
	TEST_ASSERT_EQUAL(controller.current_movement_target, axe, "it goes for the loose axe")
	var/datum/ai_behavior/dwarf_need/fetch_tool/fetch = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/fetch_tool)
	TEST_ASSERT(fetch.use(dwarf, controller, axe), "it picks the axe up")
	controller.CancelActions()
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/chop) in controller.current_behaviors, "with an axe it goes to fell the tree")
	TEST_ASSERT_EQUAL(controller.current_movement_target, tree, "it fells the marked tree")
	controller.CancelActions()
	qdel(tree)
	fort.check_designations()
	TEST_ASSERT(!length(fort.designations), "a felled tree's designation clears")

/datum/unit_test/fortress_dwarf_labour/proc/plan(datum/ai_controller/dwarf/controller)
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/datum/unit_test/fortress_dwarf_labour/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/key in fort.designations.Copy())
		fort.undesignate(key)
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
