/// Dwarf AI, phase 2: an AI dwarf claims a hauling order, carries loose goods of the
/// order's kind to its stockpile, and the order is done once none are left in sight.
/// Goods already in a stockpile stay put.
/datum/unit_test/fortress_dwarf_hauling
	var/list/made = list()
	var/datum/stockpile/pile
	var/datum/job_order/order

/datum/unit_test/fortress_dwarf_hauling/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Hauler", "profession" = "Miner"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "the dwarf is run by the AI")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL

	var/result = fort.add_stockpile("Test larder", "food", base.x + 2, base.y + 2, base.z, 1, 1)
	TEST_ASSERT(istype(result, /datum/stockpile), "a food stockpile is marked out: [result]")
	pile = result
	var/turf/pile_turf = locate(base.x + 2, base.y + 2, base.z)
	var/obj/item/food/meat/stored = allocate(/obj/item/food/meat, pile_turf)
	var/obj/item/food/meat/loose = allocate(/obj/item/food/meat, locate(base.x + 1, base.y, base.z))

	order = fort.post_order(dwarf, "Haul 1 food to the Test larder stockpile.")
	TEST_ASSERT(order, "a hauling order is posted")
	order.kind = JOB_ORDER_KIND_HAUL
	order.stockpile_name = pile.name

	plan(controller)
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_CLAIMED, "the dwarf claims the hauling order")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/haul_pick) in controller.current_behaviors, "it goes to pick up goods")
	TEST_ASSERT_EQUAL(controller.current_movement_target, loose, "it picks the loose meat, not the stored meat")
	TEST_ASSERT(!dwarf_haul_goods(dwarf, controller, stored), "goods in a stockpile stay put")

	var/datum/ai_behavior/dwarf_need/haul_pick/pick = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/haul_pick)
	TEST_ASSERT(pick.use(dwarf, controller, loose), "the dwarf picks the meat up")
	controller.CancelActions()
	TEST_ASSERT(loose in dwarf.held_items, "it carries the meat")

	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/haul_drop) in controller.current_behaviors, "it carries the meat to the stockpile")
	TEST_ASSERT_EQUAL(controller.current_movement_target, pile_turf, "the stockpile tile is the destination")
	var/datum/ai_behavior/dwarf_need/haul_drop/drop = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/haul_drop)
	TEST_ASSERT(drop.use(dwarf, controller, pile_turf), "the dwarf puts the meat down")
	controller.CancelActions()
	TEST_ASSERT_EQUAL(loose.loc, pile_turf, "the meat is in the stockpile")

	plan(controller)
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "with nothing left to haul the order is done")

/datum/unit_test/fortress_dwarf_hauling/proc/plan(datum/ai_controller/dwarf/controller)
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/datum/unit_test/fortress_dwarf_hauling/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	if(pile)
		fort.remove_stockpile(pile)
	if(order)
		fort.orders -= order.id
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
