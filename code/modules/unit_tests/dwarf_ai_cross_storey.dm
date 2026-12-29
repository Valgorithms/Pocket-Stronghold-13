/// Cross-storey dwarf AI navigation, needs, tools, designations, hauling, squad gear,
/// and 1-tile stair/corridor traffic yielding.
/datum/unit_test/dwarf_ai_cross_storey
	var/list/made = list()
	var/datum/fortress_state/old_fort

/datum/unit_test/dwarf_ai_cross_storey/Run()
	old_fort = GLOB.fortress
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort

	var/turf/base = run_loc_floor_bottom_left
	var/turf/t0 = base
	var/turf/t1 = locate(base.x + 1, base.y, base.z)
	var/turf/t2 = locate(base.x + 2, base.y, base.z)
	var/turf/t3 = locate(base.x + 3, base.y, base.z)

	// Carve a rock-storey (-1) tunnel from t0..t2 with stairs at t2->t3 climbing to storey 0.
	for(var/turf/T as anything in list(t0, t1, t2))
		allocate(/obj/structure/storey/dug, T, -1)
	var/obj/structure/storey/stairs/stairs = allocate(/obj/structure/storey/stairs, t2, 0, -1)
	stairs.setDir(EAST)

	// Place a food stockpile on storey 0 at t0..t1 (directly above the cave tunnel).
	var/datum/stockpile/surface_pile = fort.add_stockpile("Surface Supplies", "food", t0.x, t0.y, t0.z, 2, 1)
	TEST_ASSERT(istype(surface_pile, /datum/stockpile), "created surface food stockpile")

	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Deep", "profession" = "Miner"), t0)
	made += dwarf
	GLOB.dwarf_list -= dwarf
	dwarf.set_storey(-1)
	dwarf_ai_take(dwarf)
	dwarf.set_body_position(STANDING_UP)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "dwarf has AI controller on storey -1")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.drop_all_held_items()

	// 1. Overlapping (x, y) across storeys must NOT count as in_engagement_range.
	var/obj/structure/bed/hospital/hbed = allocate(/obj/structure/bed/hospital, t0)
	TEST_ASSERT_EQUAL(storey_of(hbed), 0, "hospital bed is on storey 0 directly over dwarf on storey -1")
	TEST_ASSERT(!controller.in_engagement_range(hbed, 1), "dwarf on storey -1 is not in engagement range of bed directly overhead on storey 0")

	// 2. Hungry cave dwarf finds food stored on storey 0 and climbs stairs to reach storey 0.
	var/obj/item/food/meat/steak = allocate(/obj/item/food/meat, t0)
	dwarf.set_nutrition(NUTRITION_LEVEL_STARVING)
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/eat) in controller.current_behaviors, "hungry cave dwarf queues cross-storey eat behavior")
	TEST_ASSERT_EQUAL(controller.current_movement_target, steak, "targets cooked food in surface stockpile")
	var/list/food_path = dwarf_ai_path(dwarf, steak, 1, 0)
	TEST_ASSERT(length(food_path) >= 3, "cross-storey path climbs stairs to surface food")
	controller.process(1)
	for(var/step_i in 1 to 10)
		if(storey_of(dwarf) == 0 && get_dist(dwarf, steak) <= 1)
			break
		controller.movement_cooldown = 0
		controller.repath_cooldown = 0
		controller.ai_movement.process(1)
	TEST_ASSERT_EQUAL(storey_of(dwarf), 0, "dwarf climbed stairs from storey -1 to storey 0")
	TEST_ASSERT(controller.in_engagement_range(steak, 1), "dwarf is now in engagement range on storey 0")
	controller.CancelActions()
	qdel(steak)
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)

	// 3. Thirsty underground dwarf finds a beer barrel on storey 0.
	dwarf.forceMove(t0)
	dwarf.set_storey(-1)
	var/obj/structure/barrel/beer_barrel = allocate(/obj/structure/barrel, t1)
	beer_barrel.reagents?.add_reagent(/datum/reagent/consumable/ethanol/beer, 30)
	dwarf.hydration = HYDRATION_LEVEL_THIRSTY - 10
	var/atom/found_drink = dwarf_ai_find_drink(dwarf, controller)
	TEST_ASSERT_EQUAL(found_drink, beer_barrel, "thirsty cave dwarf finds beer barrel on connected storey 0")
	qdel(beer_barrel)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL

	// 4. Surface dwarf sees underground rock designation on storey -1, fetches pickaxe from crate, and sets dwarf_target_storey = -1.
	var/turf/rock_target = locate(base.x, base.y + 1, base.z)
	TEST_ASSERT(fort.designate(rock_target, -1, "dig"), "designated rock on storey -1 adjacent to dug tunnel t0")
	var/obj/structure/closet/crate/wooden/tool_crate = allocate(/obj/structure/closet/crate/wooden, t1)
	tool_crate.opened = FALSE
	var/obj/item/pickaxe/pick = new /obj/item/pickaxe(tool_crate)
	made += pick
	dwarf.forceMove(t0)
	dwarf.set_storey(-1)
	TEST_ASSERT_EQUAL(dwarf_ai_loose_tool(dwarf, controller, TOOL_PICKAXE), pick, "cave dwarf finds pickaxe inside closed crate on storey 0")
	dwarf.put_in_hands(pick)
	dwarf.forceMove(t3)
	dwarf.set_storey(0)
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/dig) in controller.current_behaviors, "surface dwarf picks up connected-storey dig designation on storey -1")
	TEST_ASSERT_EQUAL(controller.blackboard["dwarf_target_storey"], -1, "dig behavior sets dwarf_target_storey to -1")
	controller.CancelActions()
	fort.undesignate(designation_key(rock_target, -1))
	dwarf.drop_all_held_items()

	// 5. Cross-storey hauling routes cave goods to a surface stockpile and sets dwarf_target_storey.
	var/datum/stockpile/wood_pile = fort.add_stockpile("Surface Timber", "wood", t3.x, t3.y, t3.z, 1, 1)
	TEST_ASSERT(istype(wood_pile, /datum/stockpile), "created surface wood stockpile")
	dwarf.forceMove(t0)
	dwarf.set_storey(-1)
	var/obj/item/log/timber = allocate(/obj/item/log, t1)
	timber.set_storey(-1)
	TEST_ASSERT_EQUAL(dwarf_haul_pile_for(dwarf, timber), wood_pile, "cave dwarf routes timber to surface wood stockpile")
	dwarf.put_in_hands(timber)
	controller.blackboard["dwarf_haul_item"] = timber
	controller.blackboard["dwarf_haul_pile"] = wood_pile
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/haul_drop) in controller.current_behaviors, "queued haul_drop across storeys")
	TEST_ASSERT_EQUAL(controller.blackboard["dwarf_target_storey"], 0, "haul_drop sets dwarf_target_storey to surface pile storey")
	controller.CancelActions()
	controller.blackboard["dwarf_haul_item"] = null
	controller.blackboard["dwarf_haul_pile"] = null
	dwarf.drop_all_held_items()

	// 6. 1-tile corridor traffic yield nudges an idle unbuckled AI blocker onto an open side tile.
	var/turf/yield_from = locate(base.x + 1, base.y + 2, base.z)
	var/turf/yield_blocked = locate(base.x + 2, base.y + 2, base.z)
	var/mob/living/carbon/human/blocker = allocate(/mob/living/carbon/human, yield_blocked)
	blocker.set_species(/datum/species/dwarf)
	GLOB.dwarf_list -= blocker
	blocker.set_storey(0)
	blocker.set_body_position(STANDING_UP)
	dwarf_ai_take(blocker)
	blocker.ai_controller.set_ai_status(AI_STATUS_OFF)
	dwarf.forceMove(yield_from)
	dwarf.set_storey(0)
	dwarf.set_body_position(STANDING_UP)
	TEST_ASSERT(dwarf_ai_yield_step(dwarf, yield_blocked, 0), "yield_step nudges idle blocker aside")
	TEST_ASSERT(get_turf(blocker) != yield_blocked, "blocker moved off the blocked tile")

/datum/unit_test/dwarf_ai_cross_storey/proc/plan(datum/ai_controller/dwarf/controller)
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/datum/unit_test/dwarf_ai_cross_storey/Destroy()
	if(old_fort)
		GLOB.fortress = old_fort
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
