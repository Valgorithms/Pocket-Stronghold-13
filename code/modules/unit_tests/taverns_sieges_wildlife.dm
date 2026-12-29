/// Tavern chair seating, barrel sipping, visitor mingling/rumors, caravan merchant
/// calls, armed goblin siege barrier breaching & ranged archery, and wildlife herd nudging.
/datum/unit_test/taverns_sieges_wildlife
	var/list/made = list()
	var/datum/fortress_state/old_fort

/datum/unit_test/taverns_sieges_wildlife/Run()
	old_fort = GLOB.fortress
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort

	var/turf/base = run_loc_floor_bottom_left
	var/turf/t1 = locate(base.x + 1, base.y, base.z)

	// 1. Tavern patrons prefer free chairs, buckle in, sip from tavern barrels, and unbuckle when done.
	var/datum/stockpile/tavern = fort.add_stockpile("Stone Mug", FORTRESS_TAVERN, base.x, base.y, base.z, 3, 2)
	allocate(/obj/structure/table, locate(base.x, base.y + 1, base.z))
	var/obj/structure/chair/wood/chair = allocate(/obj/structure/chair/wood, t1)
	var/obj/structure/barrel/ale = allocate(/obj/structure/barrel, base)
	ale.reagents?.add_reagent(/datum/reagent/consumable/ethanol/beer, 30)

	var/mob/living/carbon/human/patron = embark_make_dwarf(list("name" = "Urist Patron", "profession" = "Miner"), base)
	made += patron
	GLOB.dwarf_list -= patron
	dwarf_ai_take(patron)
	patron.set_body_position(STANDING_UP)
	var/datum/ai_controller/dwarf/ctrl = patron.ai_controller
	TEST_ASSERT_EQUAL(dwarf_ai_spot_in(patron, ctrl, tavern), t1, "tavern spot lookup prefers unoccupied chair tile")
	patron.forceMove(t1)
	var/datum/ai_behavior/dwarf_need/visit/visit = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/visit)
	ctrl.blackboard["dwarf_social_kind"] = FORTRESS_TAVERN
	TEST_ASSERT(visit.use(patron, ctrl, t1), "patron settles into tavern")
	TEST_ASSERT_EQUAL(patron.buckled, chair, "patron buckles into tavern chair")
	patron.hydration = HYDRATION_LEVEL_THIRSTY
	ctrl.blackboard["dwarf_tavern_act_at"] = 0
	dwarf_ai_tavern_idle(patron, ctrl, tavern)
	TEST_ASSERT(patron.hydration > HYDRATION_LEVEL_THIRSTY, "seated patron draws a drink from adjacent tavern barrel")
	ctrl.blackboard["dwarf_tavern_until"] = 0
	dwarf_ai_social(patron, ctrl)
	TEST_ASSERT(isnull(patron.buckled), "patron unbuckles from chair when tavern stay ends")

	// 2. Tavern visitor generates contextual rumors and unbuckles cleanly on leave.
	var/mob/living/carbon/human/visitor = fort.visitor_arrive(list("civ" = "Ironpeak", "race" = "dwarf"), tavern, "storyteller")
	made += visitor
	TEST_ASSERT(findtext(fort.visitor_rumor_text(visitor), "Ironpeak") || length(fort.visitor_rumor_text(visitor)) > 10, "visitor produces non-empty travel rumor")
	fort.visitor_mingle(visitor, tavern, TRUE)
	fort.visitor_leave(visitor)
	TEST_ASSERT(QDELETED(visitor), "visitor leaves cleanly")

	// 3. Caravan merchant calls out when a dwarf stands near the parked wagon/depot.
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, locate(base.x + 4, base.y, base.z))
	var/datum/caravan/C = fort.caravan_arrive(list("copper" = 2), quiet = TRUE)
	TEST_ASSERT(!isnull(C), "caravan parked at depot")
	patron.forceMove(locate(base.x + 3, base.y, base.z))
	GLOB.dwarf_list |= patron
	TEST_ASSERT(fort.caravan_merchant_call(), "caravan merchants call out to nearby dwarf")
	GLOB.dwarf_list -= patron
	QDEL_NULL(fort.caravan)
	qdel(depot)

	// 4. Armed goblin siege raider costs & batters locked doors, while unarmed plain human cannot.
	var/turf/door_turf = locate(base.x + 2, base.y + 3, base.z)
	var/obj/structure/mineral_door/door = allocate(/obj/structure/mineral_door/material, door_turf)
	var/datum/component/lock/lock = door.AddComponent(/datum/component/lock)
	lock.locked = TRUE
	var/mob/living/carbon/human/plain_human = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y + 3, base.z))
	TEST_ASSERT_EQUAL(siege_step_cost(plain_human, door_turf, 0), 0, "unarmed non-goblin human cannot breach locked door")

	var/mob/living/carbon/human/goblin_raider = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y + 3, base.z))
	new /datum/ai_controller/goblin(goblin_raider)
	var/obj/item/axe/war_axe = allocate(/obj/item/axe, goblin_raider.loc)
	goblin_raider.put_in_active_hand(war_axe)
	TEST_ASSERT_EQUAL(siege_step_cost(goblin_raider, door_turf, 0), 12, "armed goblin raider plans breach through locked door")
	var/before_hp = door.get_integrity()
	TEST_ASSERT(siege_batter_obstacle(goblin_raider, door_turf, 0), "goblin raider batters blocking locked door")
	TEST_ASSERT(door.get_integrity() < before_hp, "locked door took breach damage")

	// 5. Goblin archer fires bow from range when clear line of sight holds.
	var/mob/living/carbon/human/archer = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y + 4, base.z))
	var/obj/item/gun/bow/bow = allocate(/obj/item/gun/bow, archer.loc)
	var/obj/item/ammo_casing/caseless/bow_arrow/arrow = allocate(/obj/item/ammo_casing/caseless/bow_arrow, archer.loc)
	archer.put_in_active_hand(bow)
	archer.put_in_inactive_hand(arrow)
	var/mob/living/carbon/human/target_dwarf = allocate(/mob/living/carbon/human, locate(base.x + 4, base.y + 4, base.z))
	archer.next_move = 0
	TEST_ASSERT(goblin_try_ranged_attack(archer, target_dwarf), "goblin archer chambers arrow and fires at ranged target")

	// 6. Wildlife herd nudge moves peaceful animals away from nearby fortress fires.
	var/turf/goat_start = locate(base.x + 2, base.y + 2, base.z)
	var/mob/living/simple_animal/goat/goat = allocate(/mob/living/simple_animal/goat, goat_start)
	SSwildlife.adopt(goat)
	var/obj/effect/fortress_fire/fire = allocate(/obj/effect/fortress_fire, locate(base.x + 1, base.y + 2, base.z))
	SSwildlife.nudge_herds()
	TEST_ASSERT(get_dist(goat, fire) > 1, "wild goat steps away from nearby fortress fire")
	SSwildlife.release(goat)
	qdel(fire)

/datum/unit_test/taverns_sieges_wildlife/Destroy()
	if(old_fort)
		GLOB.fortress = old_fort
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
