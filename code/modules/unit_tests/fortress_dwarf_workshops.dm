/// Dwarf AI, phase 4: workshop orders and strange moods. An AI dwarf claims a
/// workshop order, fetches the part, sets it in the workshop and goes to assemble;
/// the order is done once enough are made. An AI dwarf can be struck by a mood and
/// goes to claim the workshop it wants.
/datum/unit_test/fortress_dwarf_workshops
	var/list/made = list()
	var/datum/job_order/order

/datum/unit_test/fortress_dwarf_workshops/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Joiner", "profession" = "Carpenter"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "the dwarf is run by the AI")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.drop_all_held_items()

	var/obj/structure/crafter/carpenter_table/table = allocate(/obj/structure/crafter/carpenter_table, locate(base.x + 1, base.y + 1, base.z))
	var/obj/item/stack/sheet/planks/planks = allocate(/obj/item/stack/sheet/planks, locate(base.x + 2, base.y, base.z))

	order = fort.post_workshop_order(dwarf, "regular plate", /obj/item/reagent_containers/glass/plate/regular, 1)
	TEST_ASSERT(order, "a workshop order is posted")
	TEST_ASSERT_EQUAL(order.kind, JOB_ORDER_KIND_MAKE, "it is a typed workshop order")

	plan(controller)
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_CLAIMED, "the dwarf claims the workshop order")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fetch_tool) in controller.current_behaviors, "it fetches the part")
	TEST_ASSERT_EQUAL(controller.current_movement_target, planks, "the part is the planks")
	var/datum/ai_behavior/dwarf_need/fetch_tool/fetch = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/fetch_tool)
	TEST_ASSERT(fetch.use(dwarf, controller, planks), "it picks the planks up")
	controller.CancelActions()

	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/craft_add) in controller.current_behaviors, "it takes the planks to the table")
	var/datum/ai_behavior/dwarf_need/craft_add/add = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/craft_add)
	TEST_ASSERT(add.use(dwarf, controller, table), "it sets the planks in the table")
	controller.CancelActions()
	TEST_ASSERT(table.ready, "the plate is ready to assemble")

	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/craft_assemble) in controller.current_behaviors, "it goes to assemble the plate")
	controller.CancelActions()

	var/obj/item/plate = allocate(/obj/item/reagent_containers/glass/plate/regular, base)
	record_created_wealth(plate)
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "the order is done once a plate is made")

	// A strange mood.
	QDEL_NULL(table.selected_recipe)
	table.contents.Cut()
	table.ready = FALSE
	TEST_ASSERT(dwarf in fort.mood_candidates(), "an AI dwarf can be struck by a mood")
	if(fort.mood)
		fort.end_mood()
	TEST_ASSERT(fort.start_mood(dwarf, "fey"), "the mood strikes")
	fort.mood.workshop_type = /obj/structure/crafter/carpenter_table
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/mood_work) in controller.current_behaviors, "the dwarf goes to claim a workshop for its mood")
	TEST_ASSERT_EQUAL(controller.current_movement_target, table, "it claims the carpenter's table")
	controller.CancelActions()
	fort.end_mood(dwarf)

/datum/unit_test/fortress_dwarf_workshops/proc/plan(datum/ai_controller/dwarf/controller)
	// The test cancels each behavior by hand, which marks its target as out of reach.
	controller.blackboard["dwarf_failed"] = list()
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/datum/unit_test/fortress_dwarf_workshops/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	if(order)
		fort.orders -= order.id
	if(fort.mood)
		fort.end_mood()
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
