/// Adventure Mode NPC life: cross-storey companion following, post-combat party wound
/// bandaging, town guard assault response, shopkeeper stall greetings, and kobold lookout
/// fallback on alarm.
/datum/unit_test/adventure_npc_life

/datum/unit_test/adventure_npc_life/Run()
	var/datum/adventure_state/A = adventure_level("settlement")
	A.place["race"] = "human"
	A.place["peaceful"] = TRUE

	// 1. Cross-storey companion following across stairs.
	var/turf/t_top = A.at(-6, 0)
	var/turf/t_bottom = get_step(t_top, EAST)
	var/turf/t_goal = get_step(t_bottom, EAST)
	allocate(/obj/structure/storey/dug, t_bottom, -1)
	allocate(/obj/structure/storey/dug, t_goal, -1)
	allocate(/obj/structure/storey/stairs, t_top, 0, -1)

	var/mob/living/carbon/human/leader = adventure_make_person(t_goal, "dwarf", MALE, "Party Leader", /datum/outfit/dwarf/swordsdwarf)
	GLOB.dwarf_list -= leader
	leader.set_storey(-1)
	var/mob/living/carbon/human/comp = adventure_make_person(t_top, "dwarf", FEMALE, "Party Companion", /datum/outfit/dwarf/axedwarf, list("medicine" = SKILL_LEVEL_NOVICE))
	GLOB.dwarf_list -= comp
	comp.cached_multiplicative_actions_slowdown = 0.1
	A.add_companion(comp)
	var/datum/ai_controller/dwarf/companion/comp_ctrl = comp.ai_controller
	comp_ctrl.set_ai_status(AI_STATUS_OFF)

	var/list/stair_path = dwarf_ai_path(comp, leader, 2, storey_of(leader))
	TEST_ASSERT(islist(stair_path) && length(stair_path) >= 1, "companion cross-storey path across stairs exists")

	// Even when horizontally within required_distance (2 tiles), different storey keeps follow active.
	comp_ctrl.queue_behavior(/datum/ai_behavior/adventure_follow, leader)
	TEST_ASSERT_EQUAL(length(comp_ctrl.current_behaviors), 1, "adventure_follow queues across storeys")
	comp_ctrl.ProcessBehavior(0.5, comp_ctrl.current_behaviors[1])
	TEST_ASSERT_EQUAL(length(comp_ctrl.current_behaviors), 1, "adventure_follow does not terminate early before matching leader storey")
	comp.forceMove(t_bottom)
	comp.set_storey(-1)
	comp_ctrl.ProcessBehavior(0.5, comp_ctrl.current_behaviors[1])
	TEST_ASSERT_EQUAL(length(comp_ctrl.current_behaviors), 0, "adventure_follow finishes once companion reaches leader storey within range")

	// 2. Out-of-combat companion wound bandaging.
	leader.forceMove(A.at(-4, -2))
	leader.set_storey(0)
	comp.forceMove(A.at(-3, -2))
	comp.set_storey(0)
	comp.drop_all_held_items()
	A.bodies["somebody"] = leader
	var/obj/item/stack/bandage/roll = new(comp, 3)
	comp.put_in_hands(roll)
	var/obj/item/bodypart/arm = leader.get_bodypart(BODY_ZONE_L_ARM)
	arm.receive_damage(18, 0)
	arm.open_wound = TRUE
	arm.covered = FALSE
	arm.generic_bleedstacks = 3
	TEST_ASSERT(adventure_wound_to_bind(leader) == arm, "bleeding limb is selected for companion bandaging")
	TEST_ASSERT(A.tend_wounds(comp, comp_ctrl), "companion starts binding nearby party member's bleeding limb")
	var/until = world.time + 10 SECONDS
	while(world.time < until && !arm.covered)
		sleep(0.5 SECONDS)
	TEST_ASSERT(arm.covered && arm.generic_bleedstacks == 0, "companion bandaging stops bleeding and covers the wound")

	// 3. Town guard assault alarm and shopkeeper greeting.
	var/datum/place_plan/town/plan = new(new /datum/adventure_dice(11), 16)
	plan.lay_square()
	plan.lay_roads()
	plan.lay_stalls(1)
	A.town = new(A, plan.kept())
	var/datum/town_life/town = A.town
	var/list/grocer_entry = list("name" = "Test Grocer", "race" = "human", "gender" = MALE, "role" = "grocer", "stall" = 1)
	var/list/guard_entry = list("name" = "Test Guard", "race" = "human", "gender" = FEMALE, "role" = "guard", "watch" = 1)
	var/list/wanderer_entry = list("name" = "Test Wanderer", "race" = "dwarf", "gender" = MALE, "role" = "wanderer")
	GLOB.fortress.adventure_place["residents"] = list(grocer_entry, guard_entry, wanderer_entry)
	var/mob/living/carbon/human/grocer = A.spawn_resident(grocer_entry, A.at(2, 2))
	var/mob/living/carbon/human/guard = A.spawn_resident(guard_entry, A.at(4, 2))
	var/mob/living/carbon/human/wanderer = A.spawn_resident(wanderer_entry, A.at(6, 2))
	GLOB.dwarf_list -= list(grocer, guard, wanderer)
	grocer.ai_controller.set_ai_status(AI_STATUS_OFF)
	guard.ai_controller.set_ai_status(AI_STATUS_OFF)
	wanderer.ai_controller.set_ai_status(AI_STATUS_OFF)

	var/obj/item/stack/bandage/pocket_roll = locate() in wanderer.GetAllContents()
	TEST_ASSERT(istype(pocket_roll) && pocket_roll.amount >= 1, "spawned wanderer carries bandages")

	var/mob/living/carbon/human/shopper = allocate(/mob/living/carbon/human)
	shopper.forceMove(A.at(2, 4))
	town.next_line = 0
	TEST_ASSERT(town.greet_customer(grocer), "shopkeeper greets a nearby non-resident shopper")
	TEST_ASSERT_EQUAL(grocer.dir, NORTH, "shopkeeper turns to face the approaching shopper")
	town.next_line = 0
	TEST_ASSERT(!town.greet_customer(grocer), "shopkeeper greeting is throttled so it does not spam")

	shopper.a_intent = INTENT_HARM
	A.on_resident_attack_hand(grocer, shopper)
	TEST_ASSERT(town.is_aggressor(shopper), "harm-intent attack on a resident marks the attacker as a town aggressor")
	var/datum/ai_controller/dwarf/townsfolk/guard_ctrl = guard.ai_controller
	var/datum/ai_controller/dwarf/townsfolk/grocer_ctrl = grocer.ai_controller
	TEST_ASSERT_EQUAL(A.threat_to(guard, 10, guard_ctrl), shopper, "town guard treats the resident's attacker as an active threat")
	TEST_ASSERT_EQUAL(grocer_ctrl.look_out(grocer), shopper, "civilian resident notices the active aggressor to flee")

	// 4. Kobold outside lookout fallback on alarm.
	var/datum/den_life/den = new(A, list("spots" = list(
		"den guard" = list(list(0, -4, SOUTH)),
		"den lookout" = list(list(0, -7, SOUTH)),
	)))
	var/mob/living/simple_animal/hostile/retaliate/kobold/lair/lookout = allocate(/mob/living/simple_animal/hostile/retaliate/kobold/lair)
	lookout.toggle_ai(AI_OFF)
	lookout.move_to_delay = 0
	den.move_in(lookout)
	lookout.forceMove(den.turf_at(den.spot("den lookout")))
	lookout.den_until = world.time + 12 SECONDS
	shopper.forceMove(A.at(0, -10))
	den.alarm(lookout, shopper)
	TEST_ASSERT_EQUAL(lookout.den_until, 0, "den alarm clears outside lookout timer")
	den.live(lookout)
	TEST_ASSERT(get_dist(lookout, den.turf_at(den.spot("den guard"))) < get_dist(den.turf_at(den.spot("den lookout")), den.turf_at(den.spot("den guard"))), "outside kobold lookout steps back toward the cave guard post on alarm")
	qdel(den)
	A.bodies = list()
	qdel(leader)

/datum/unit_test/adventure_npc_life/Destroy()
	for(var/mob/living/carbon/human/H in GLOB.human_list)
		if(H.adventure_role)
			QDEL_NULL(H.ai_controller)
			qdel(H)
	adventure_level_done()
	return ..()
