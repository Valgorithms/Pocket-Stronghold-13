/// Dwarf AI, phase 5: an AI dwarf in a squad puts on the uniform and takes a weapon,
/// walks to its station and holds it, fights an enemy instead of running, and runs
/// again once the squad stands down. Unclaimed dwarves keep their squad place across
/// saves and when a player claims them.
/datum/unit_test/fortress_dwarf_military
	var/list/made = list()
	var/list/old_squads

/datum/unit_test/fortress_dwarf_military/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	old_squads = fort.squads
	fort.squads = list()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Guard", "profession" = "Miner"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "the dwarf is run by the AI")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.drop_all_held_items()

	var/key = fortress_member_key(dwarf)
	TEST_ASSERT(findtext(key, "dwarf-") == 1, "an unclaimed dwarf gets a saved id as its key")
	TEST_ASSERT_EQUAL(fortress_member_key(dwarf), key, "the key stays the same")

	var/datum/squad/squad = new
	squad.id = "1"
	squad.name = "Test Guard"
	squad.members[key] = dwarf.real_name
	squad.uniform = list(/obj/item/clothing/head/leather_helmet)
	fort.squads[squad.id] = squad
	TEST_ASSERT_EQUAL(fort.squad_of(dwarf), squad, "the AI dwarf is in the squad")

	// No order: no duty.
	TEST_ASSERT(isnull(dwarf_ai_on_duty(dwarf)), "a squad without orders leaves its dwarves to work")

	var/turf/spot = locate(base.x + 2, base.y + 2, base.z)
	squad.order = SQUAD_ORDER_STATION
	squad.order_spot = list(spot.x, spot.y, spot.z)
	squad.order_storey = storey_of(dwarf)
	TEST_ASSERT_EQUAL(dwarf_ai_on_duty(dwarf), squad, "a squad on station puts its dwarves on duty")

	// Gear first: the helmet and a club lying beside it.
	var/obj/item/clothing/head/leather_helmet/helmet = allocate(/obj/item/clothing/head/leather_helmet, locate(base.x + 1, base.y, base.z))
	var/obj/item/club/club = allocate(/obj/item/club, locate(base.x, base.y + 1, base.z))
	for(var/i in 1 to 2)
		plan(controller)
		TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/take_gear) in controller.current_behaviors, "the soldier goes for its gear ([i])")
		var/obj/item/gear = controller.current_movement_target
		TEST_ASSERT(gear == helmet || gear == club, "the gear is the helmet or the club ([i])")
		var/datum/ai_behavior/dwarf_need/take_gear/take = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/take_gear)
		TEST_ASSERT(take.use(dwarf, controller, gear), "the soldier puts it on ([i])")
		controller.CancelActions()
	TEST_ASSERT(!length(fort.missing_uniform(dwarf, squad)), "the soldier wears the uniform")
	TEST_ASSERT_EQUAL(dwarf_ai_weapon(dwarf), club, "the soldier holds the club")
	TEST_ASSERT(fort.is_ready_soldier(dwarf), "it is a ready soldier")

	// Then the station.
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_march) in controller.current_behaviors, "the soldier marches to its station")
	TEST_ASSERT_EQUAL(controller.current_movement_target, spot, "it heads for the order's spot")
	controller.CancelActions()
	dwarf.forceMove(locate(base.x + 2, base.y + 1, base.z))
	plan(controller)
	TEST_ASSERT(!length(controller.current_behaviors), "at its station the soldier holds its post")

	// An enemy: the soldier fights instead of running.
	var/mob/living/simple_animal/hostile/troll/troll = allocate(/mob/living/simple_animal/hostile/troll, locate(base.x + 1, base.y + 1, base.z))
	troll.AIStatus = AI_OFF
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_fight) in controller.current_behaviors, "the soldier fights the troll")
	TEST_ASSERT(!(locate(/datum/ai_behavior/dwarf_flee) in controller.current_behaviors), "it does not run")
	TEST_ASSERT_EQUAL(controller.current_movement_target, troll, "it goes for the troll")
	var/troll_health = troll.health
	for(var/i in 1 to 10)
		dwarf.next_move = 0
		dwarf_ai_strike(dwarf, troll)
		if(troll.health < troll_health)
			break
		sleep(1)
	TEST_ASSERT(troll.health < troll_health, "the soldier's blows land")
	controller.CancelActions()

	// Stood down, the dwarf runs like anyone else.
	squad.order = SQUAD_ORDER_NONE
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_flee) in controller.current_behaviors, "a stood-down soldier runs from the troll")
	controller.CancelActions()
	qdel(troll)

	// Saves keep the station's storey and the unclaimed dwarf's key.
	squad.order = SQUAD_ORDER_STATION
	squad.order_storey = 2
	var/list/record = fort.squads_save_record(list())
	fort.squads = list()
	fort.squads_load_record(json_decode(json_encode(record)))
	var/datum/squad/loaded = fort.squads[squad.id]
	TEST_ASSERT_EQUAL(loaded?.order_storey, 2, "the station's storey survives a save")
	var/list/dwarf_record = SSworld_save.save_dwarf(dwarf)
	TEST_ASSERT_EQUAL(dwarf_record["uid"], key, "the dwarf's id is saved with it")

	// A player claims the dwarf: its squad place follows.
	fort.rekey_squad_member(key, "militaryclaimkey")
	TEST_ASSERT(("militaryclaimkey" in loaded.members) && !(key in loaded.members), "the squad place moves to the claiming player")

/datum/unit_test/fortress_dwarf_military/proc/plan(datum/ai_controller/dwarf/controller)
	// The test cancels each behavior by hand, which marks its target as out of reach.
	controller.blackboard["dwarf_failed"] = list()
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/datum/unit_test/fortress_dwarf_military/Destroy()
	if(old_squads)
		GLOB.fortress.squads = old_squads
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
