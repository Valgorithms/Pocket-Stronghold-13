/// Smarter default dwarf AI: crate-aware needs/tools/hauling, full-hand recovery,
/// autonomous embark upkeep (hub gathering, wild foraging, tree chopping, blueprint
/// building, fire extinguishing), designation priority, burrow & work-detail respect,
/// and browser-played dwarf protection.
/datum/unit_test/dwarf_ai_smart
	var/list/made = list()
	var/datum/fortress_state/old_fort
	var/datum/stockpile/pile
	var/datum/burrow/burrow
	var/datum/work_detail/ban_detail
	var/datum/discord_watch/ps13/watch

/datum/unit_test/dwarf_ai_smart/Run()
	old_fort = GLOB.fortress
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Smart", "profession" = "Miner"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "dwarf gets AI controller")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.drop_all_held_items()

	// 1. Crate-aware food, drink, and tool acquisition (closed wagon crate).
	var/obj/structure/embark_wagon/wagon = allocate(/obj/structure/embark_wagon, locate(base.x, base.y + 1, base.z))
	made += wagon
	var/obj/structure/closet/crate/wooden/crate = allocate(/obj/structure/closet/crate/wooden, locate(base.x + 1, base.y, base.z))
	crate.name = "wagon crate"
	crate.opened = FALSE
	made += crate
	var/obj/item/food/meat/ration = new /obj/item/food/meat(crate)
	var/obj/item/reagent_containers/food/drinks/drinkingglass/drink = new /obj/item/reagent_containers/food/drinks/drinkingglass(crate)
	drink.reagents?.add_reagent(/datum/reagent/water, 10)
	var/obj/item/axe/axe = new /obj/item/axe(crate)

	dwarf.set_nutrition(NUTRITION_LEVEL_STARVING)
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/eat) in controller.current_behaviors, "hungry dwarf sees food inside closed wagon crate")
	TEST_ASSERT_EQUAL(controller.current_movement_target, crate, "dwarf walks to the crate holding the food")
	var/datum/ai_behavior/dwarf_need/eat/eat = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/eat)
	TEST_ASSERT(eat.use(dwarf, controller, ration), "eat.use opens crate and takes food")
	TEST_ASSERT(crate.opened, "crate was opened")
	TEST_ASSERT(ration in dwarf.held_items, "dwarf holds the ration")
	controller.CancelActions()
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.drop_all_held_items()

	// Thirsty dwarf sees drink inside crate.
	crate.close()
	drink.forceMove(crate)
	dwarf.hydration = HYDRATION_LEVEL_THIRSTY - 10
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/drink) in controller.current_behaviors, "thirsty dwarf sees drink inside closed crate")
	TEST_ASSERT_EQUAL(controller.current_movement_target, crate, "dwarf walks to crate for drink")
	controller.CancelActions()
	dwarf.hydration = HYDRATION_LEVEL_NORMAL

	// Loose tool lookup sees axe inside crate.
	var/obj/item/found_axe = dwarf_ai_loose_tool(dwarf, controller, TOOL_AXE)
	TEST_ASSERT_EQUAL(found_axe, axe, "dwarf_ai_loose_tool finds axe inside crate")
	var/datum/ai_behavior/dwarf_need/fetch_tool/fetch = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/fetch_tool)
	TEST_ASSERT(fetch.use(dwarf, controller, axe), "fetch_tool opens crate and picks up axe")
	TEST_ASSERT(axe in dwarf.held_items, "dwarf holds the axe")
	controller.CancelActions()

	// 2. Hands-full recovery: holding two unrelated non-stack items does not block picking up a tool.
	var/obj/item/food/meat/rock1 = allocate(/obj/item/food/meat, base)
	var/obj/item/food/meat/rock2 = allocate(/obj/item/food/meat, base)
	dwarf.drop_all_held_items()
	TEST_ASSERT(dwarf.put_in_hands(rock1), "fill hand 1")
	TEST_ASSERT(dwarf.put_in_hands(rock2), "fill hand 2")
	var/obj/item/pick = allocate(/obj/item/pickaxe, locate(base.x + 1, base.y, base.z))
	TEST_ASSERT(dwarf_ai_take_item(dwarf, pick, controller), "dwarf_ai_take_item frees a hand and picks up tool")
	TEST_ASSERT(pick in dwarf.held_items, "pick is now held")
	// Active haul item must never be dropped by dwarf_ai_free_hand.
	controller.blackboard["dwarf_haul_item"] = pick
	var/obj/item/food/meat/rock3 = allocate(/obj/item/food/meat, base)
	TEST_ASSERT(dwarf_ai_take_item(dwarf, rock3, controller), "free_hand preserves hauled item")
	TEST_ASSERT(pick in dwarf.held_items, "hauled item stays in hand")
	controller.blackboard["dwarf_haul_item"] = null
	dwarf.drop_all_held_items()

	// 3. Autonomous embark upkeep with NO stockpiles, NO designations, NO orders.
	// Move loose food items away so foraging/gathering trigger cleanly.
	qdel(ration)
	qdel(rock1)
	qdel(rock2)
	qdel(rock3)
	qdel(pick)
	// Scattered loose item > 3 tiles from wagon gets gathered back near wagon.
	var/obj/item/log/stray_log = allocate(/obj/item/log, locate(base.x + 4, base.y + 1, base.z))
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/hub_pick) in controller.current_behaviors, "autonomous upkeep gathers stray goods near wagon")
	TEST_ASSERT_EQUAL(controller.current_movement_target, stray_log, "targets the stray log")
	var/datum/ai_behavior/dwarf_need/hub_pick/hpick = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/hub_pick)
	TEST_ASSERT(hpick.use(dwarf, controller, stray_log), "picks up stray log")
	controller.CancelActions()
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/hub_drop) in controller.current_behaviors, "carries stray log back toward wagon")
	var/turf/hub_spot = controller.current_movement_target
	var/datum/ai_behavior/dwarf_need/hub_drop/hdrop = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/hub_drop)
	TEST_ASSERT(hdrop.use(dwarf, controller, hub_spot), "drops stray log near wagon")
	TEST_ASSERT(get_dist(stray_log, wagon) <= 3, "stray log ended up near wagon")
	controller.CancelActions()

	// Ripe wild edible plant gets foraged when food is low.
	var/obj/structure/plant/garden/crop/carrot/wild = allocate(/obj/structure/plant/garden/crop/carrot, locate(base.x + 2, base.y + 2, base.z))
	wild.harvestable = TRUE
	wild.dead = FALSE
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/farm_harvest) in controller.current_behaviors, "autonomous upkeep forages ripe wild plant when food is low")
	TEST_ASSERT_EQUAL(controller.current_movement_target, wild, "targets the ripe wild plant")
	controller.CancelActions()
	qdel(wild)

	// 4. Autonomous tree chopping respects work details and burrows.
	var/obj/structure/plant/tree/towercap/tree = allocate(/obj/structure/plant/tree/towercap, locate(base.x + 3, base.y + 3, base.z))
	qdel(stray_log)
	dwarf.put_in_hands(axe)
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/chop) in controller.current_behaviors, "autonomous upkeep chops nearby surface tree when wood is low")
	controller.CancelActions()

	// Work detail ban on mining stops autonomous chopping.
	ban_detail = fort.add_work_detail("No Mining Test", list(FORTRESS_LABOR_MINE), WORK_DETAIL_NOBODY)
	plan(controller)
	TEST_ASSERT(!(locate(/datum/ai_behavior/dwarf_need/chop) in controller.current_behaviors), "work detail ban blocks autonomous tree chopping")
	controller.CancelActions()
	fort.remove_work_detail(ban_detail)
	ban_detail = null

	// 5. Player designation beats autonomous upkeep.
	var/turf/rock = locate(base.x + 2, base.y, base.z)
	var/old_rock = rock.type
	rock = rock.ChangeTurf(/turf/closed/mineral/stone)
	var/obj/item/pick2 = allocate(/obj/item/pickaxe, base)
	dwarf.put_in_hands(pick2)
	TEST_ASSERT(fort.designate(rock, 0, "dig"), "player designates rock to dig")
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/dig) in controller.current_behaviors, "player dig designation takes priority over autonomous tree chopping")
	controller.CancelActions()
	fort.undesignate(designation_key(rock, 0))
	rock.ChangeTurf(old_rock)
	qdel(tree)

	// 6. Placed blueprint gets built before autonomous upkeep.
	var/obj/structure/blueprint/job_board/bp = allocate(/obj/structure/blueprint/job_board, locate(base.x + 1, base.y + 2, base.z))
	var/obj/item/stack/sheet/planks/planks = allocate(/obj/item/stack/sheet/planks, base, 2)
	dwarf.drop_all_held_items()
	dwarf.put_in_hands(planks)
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/blueprint_add) in controller.current_behaviors, "AI dwarf adds carried materials to blueprint")
	var/datum/ai_behavior/dwarf_need/blueprint_add/badd = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/blueprint_add)
	TEST_ASSERT(badd.use(dwarf, controller, bp), "adds planks to blueprint")
	controller.CancelActions()
	var/obj/item/builder_hammer/hammer = allocate(/obj/item/builder_hammer, base)
	dwarf.put_in_hands(hammer)
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/blueprint_build) in controller.current_behaviors, "AI dwarf builds completed blueprint with builder hammer")
	controller.CancelActions()
	qdel(bp)

	// 7. Wagon crate unloading into matching stockpile.
	var/result = fort.add_stockpile("Smart Larder", "food", base.x + 4, base.y, base.z, 1, 1)
	TEST_ASSERT(istype(result, /datum/stockpile), "food stockpile created")
	pile = result
	crate.close()
	var/obj/item/food/meat/packed = new /obj/item/food/meat(crate)
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/haul_pick) in controller.current_behaviors, "AI unloads matching goods from closed wagon crate into stockpile")
	TEST_ASSERT_EQUAL(controller.current_movement_target, crate, "walks to the wagon crate to unload")
	var/datum/ai_behavior/dwarf_need/haul_pick/hup = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/haul_pick)
	TEST_ASSERT(hup.use(dwarf, controller, packed), "pulls meat out of crate for hauling")
	controller.CancelActions()
	controller.blackboard["dwarf_haul_item"] = null
	controller.blackboard["dwarf_haul_pile"] = null
	dwarf.drop_all_held_items()
	qdel(packed)

	// 8. Nearby fortress fire gets extinguished.
	var/turf/fire_turf = locate(base.x + 1, base.y + 1, base.z)
	var/obj/item/log/fuel = allocate(/obj/item/log, fire_turf)
	var/obj/effect/fortress_fire/fire = start_fortress_fire(fire_turf, 0)
	TEST_ASSERT(fire, "fortress fire started")
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/extinguish_fire) in controller.current_behaviors, "AI dwarf prioritizes extinguishing nearby fire")
	var/datum/ai_behavior/dwarf_need/extinguish_fire/ext = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/extinguish_fire)
	TEST_ASSERT(ext.use(dwarf, controller, fire), "extinguishes the fire")
	TEST_ASSERT(QDELETED(fire), "fire effect deleted")
	controller.CancelActions()
	qdel(fuel)

	// 9. Civilian alert burrow and browser-played dwarf protection (ps13_discord_mob_played).
	burrow = fort.create_burrow(dwarf, "Safe Hold", base.x, base.y, base.x, base.y, base.z, 0)
	TEST_ASSERT(burrow, "burrow created")
	fort.set_civilian_alert(dwarf, TRUE, burrow.id)
	TEST_ASSERT_EQUAL(fort.active_burrow_for(dwarf), burrow, "AI dwarf restricted by civilian alert burrow")

	// Simulate active browser/Discord Activity player taking control of dwarf.
	var/datum/discord_activity/ps13/DA = discord_activity()
	if(!islist(DA.watches))
		DA.watches = list()
	watch = new
	watch.playing = TRUE
	watch.target_ref = REF(dwarf)
	DA.watches["test_smart_ai_watch"] = watch
	TEST_ASSERT(ps13_discord_mob_played(dwarf), "ps13_discord_mob_played reports active browser player")
	TEST_ASSERT(!dwarf_ai_running(dwarf), "dwarf_ai_running returns FALSE for browser-played dwarf")
	TEST_ASSERT(!controller.able_to_run(), "AI controller stops running for browser-played dwarf")
	TEST_ASSERT(can_work_labor(dwarf, FORTRESS_LABOR_MINE), "work details never restrict browser-played dwarf")
	TEST_ASSERT(isnull(fort.active_burrow_for(dwarf)), "civilian alert burrow never restricts browser-played dwarf")
	DA.watches -= "test_smart_ai_watch"
	QDEL_NULL(watch)
	fort.set_civilian_alert(dwarf, FALSE, null)

	// 10. Stowed item in satchel is withdrawn cleanly for blueprint & crafting (never stuck in fetch_tool loop),
	// and survival crafting never hijacks a workshop running a different selected_recipe.
	var/obj/item/old_back = dwarf.get_item_by_slot(ITEM_SLOT_BACK)
	if(old_back)
		dwarf.dropItemToGround(old_back)
	var/obj/item/storage/satchel/bag = allocate(/obj/item/storage/satchel, base)
	TEST_ASSERT(dwarf.equip_to_slot_if_possible(bag, ITEM_SLOT_BACK, disable_warning = TRUE, bypass_equip_delay_self = TRUE), "satchel equips to back slot")
	dwarf.drop_all_held_items()
	var/obj/structure/blueprint/job_board/bp2 = allocate(/obj/structure/blueprint/job_board, locate(base.x + 1, base.y + 2, base.z))
	var/obj/item/stack/sheet/planks/stowed_planks = new /obj/item/stack/sheet/planks(bag, 2)
	TEST_ASSERT(dwarf_ai_is_stowed(dwarf, stowed_planks), "planks are stowed inside satchel")
	var/obj/item/found_bp_mat = dwarf_ai_find_blueprint_mat(dwarf, controller, bp2, /obj/item/stack/sheet/planks)
	TEST_ASSERT_EQUAL(found_bp_mat, stowed_planks, "blueprint finds stowed planks in backpack")
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/blueprint_add) in controller.current_behaviors, "stowed planks queue blueprint_add, not fetch_tool")
	var/datum/ai_behavior/dwarf_need/blueprint_add/badd2 = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/blueprint_add)
	TEST_ASSERT(badd2.use(dwarf, controller, bp2), "blueprint_add withdraws stowed planks and adds them")
	controller.CancelActions()
	qdel(bp2)

	var/obj/structure/crafter/workbench/wb = allocate(/obj/structure/crafter/workbench, locate(base.x + 2, base.y + 2, base.z))
	wb.selected_recipe = new /datum/crafter_recipe/workbench_recipe/shovel(wb)
	wb.ready = TRUE
	dwarf.drop_all_held_items()
	TEST_ASSERT(!dwarf_ai_survival_craft(dwarf, controller), "survival craft does not hijack a workshop running a different selected_recipe")
	qdel(wb)

/datum/unit_test/dwarf_ai_smart/proc/plan(datum/ai_controller/dwarf/controller)
	controller.blackboard["dwarf_failed"] = list()
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/datum/unit_test/dwarf_ai_smart/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	if(watch)
		var/datum/discord_activity/ps13/DA = discord_activity()
		DA.watches -= "test_smart_ai_watch"
		QDEL_NULL(watch)
	if(burrow)
		fort.civilian_alert_active = FALSE
		fort.active_alert_burrow = null
		fort.burrows -= burrow.id
		QDEL_NULL(burrow)
	if(ban_detail)
		fort.remove_work_detail(ban_detail)
	if(pile)
		fort.remove_stockpile(pile)
	if(old_fort)
		GLOB.fortress = old_fort
		qdel(fort)
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
