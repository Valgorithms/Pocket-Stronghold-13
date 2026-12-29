/// Round-server (FORTRESS_ROLE round) autonomous companion dwarves, hybrid AI migrant
/// waves when no observer ghosts volunteer, and observer ghost takeover.
/datum/unit_test/round_ai_dwarves
	var/list/made = list()
	var/list/old_dwarves
	var/datum/fortress_state/old_fort
	var/old_from_file
	var/old_ai_work

/datum/unit_test/round_ai_dwarves/Run()
	old_fort = GLOB.fortress
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort
	old_dwarves = GLOB.dwarf_list.Copy()
	GLOB.dwarf_list = list()

	var/datum/embark_site/site = embark_site()
	old_from_file = site.from_file
	old_ai_work = site.ai_work
	site.from_file = FALSE
	site.ai_work = TRUE

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/solo = embark_make_dwarf(list("name" = "Urist Solo", "profession" = "Miner"), base)
	solo.fortress_owner = "solotestkey"
	fortress_wake_dwarf(solo)
	made += solo

	// 1. Round start crew tops up around a solo player with distinct professions and active AI.
	var/list/companions = fortress_round_crew_arrive(force = TRUE, target_override = 4)
	made += companions
	TEST_ASSERT_EQUAL(length(companions), 3, "spawns 3 AI companions to reach target headcount of 4")
	var/saw_builder = FALSE
	for(var/mob/living/carbon/human/C as anything in companions)
		TEST_ASSERT(dwarf_ai_running(C), "companion [C.real_name] is actively run by dwarf_ai")
		TEST_ASSERT(!C.fortress_owner, "companion starts unclaimed")
		if(C.fortress_profession == "Builder")
			saw_builder = TRUE
	TEST_ASSERT(saw_builder || (locate(/obj/item/builder_hammer) in GLOB.world_items), "round embark guarantees builder capability")

	// Mark the embark companions claimed before testing latejoin lookup on a new migrant wave.
	for(var/mob/living/carbon/human/C as anything in companions)
		C.fortress_owner = "embarkcompanionkey"

	// 1b. Targets larger than the 7-entry embark plan cycle professions cleanly to reach the target.
	var/list/extra_companions = fortress_round_crew_arrive(force = TRUE, target_override = 10)
	made += extra_companions
	TEST_ASSERT_EQUAL(length(extra_companions), 6, "tops up beyond 7-entry embark plan to reach target headcount of 10")
	for(var/mob/living/carbon/human/EC as anything in extra_companions)
		EC.fortress_owner = "embarkcompanionkey"

	// 2. Migrant wave on a round server (!fort.home) with 0 waiting ghosts spawns AI migrants.
	var/datum/round_event/ghost_role/migrant_wave/wave = new
	wave.processing = FALSE
	SSevents.running -= wave
	wave.spawn_turf = locate(base.x + 3, base.y, base.z)
	wave.spawns = 2
	var/res = wave.spawn_role()
	made += wave.spawned_mobs
	TEST_ASSERT_EQUAL(res, SUCCESSFUL_SPAWN, "migrant wave succeeds with AI migrants when no ghosts are waiting")
	TEST_ASSERT_EQUAL(length(wave.spawned_mobs), 2, "spawned 2 autonomous AI migrants")
	var/mob/living/carbon/human/migrant = wave.spawned_mobs[1]
	migrant.fortress_profession = "Fisherdwarf"
	TEST_ASSERT(dwarf_ai_running(migrant), "round migrant is run by dwarf_ai")
	TEST_ASSERT_EQUAL(fortress_unclaimed_dwarf(migrant.fortress_profession, "latejoinkey"), migrant, "latejoin lookup finds AI migrant")

	// 3. Observer ghost takeover claims an unclaimed AI dwarf cleanly and blocks double-claiming.
	var/mob/living/carbon/human/migrant_two = wave.spawned_mobs[2]
	var/mob/dead/observer/ghost = allocate(/mob/dead/observer, base)
	ghost.ckey = "ghostclaimkey"
	TEST_ASSERT(observer_claim_dwarf(ghost, migrant), "observer claims unclaimed AI migrant")
	TEST_ASSERT_EQUAL(migrant.fortress_owner, "ghostclaimkey", "claimed dwarf records new owner")
	var/mob/dead/observer/ghost2 = allocate(/mob/dead/observer, base)
	ghost2.ckey = "ghostclaimkey"
	TEST_ASSERT(!observer_claim_dwarf(ghost2, migrant_two), "player who already owns a living dwarf cannot claim a second one")
	var/mob/dead/observer/ghost3 = allocate(/mob/dead/observer, base)
	ghost3.ckey = "otherghostkey"
	TEST_ASSERT(!observer_claim_dwarf(ghost3, migrant), "already-claimed dwarf cannot be claimed by another observer")
	qdel(wave)

/datum/unit_test/round_ai_dwarves/Destroy()
	var/datum/embark_site/site = embark_site()
	if(!isnull(old_from_file))
		site.from_file = old_from_file
	if(!isnull(old_ai_work))
		site.ai_work = old_ai_work
	if(old_fort)
		GLOB.fortress = old_fort
	for(var/obj/structure/embark_wagon/W as anything in GLOB.embark_wagons.Copy())
		if(get_dist(W, run_loc_floor_bottom_left) <= 6)
			qdel(W)
	for(var/obj/structure/closet/crate/wooden/C in range(6, run_loc_floor_bottom_left))
		if(C.name == "wagon crate")
			qdel(C)
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	if(islist(old_dwarves))
		GLOB.dwarf_list = list()
		for(var/mob/living/carbon/human/H as anything in old_dwarves)
			if(!QDELETED(H))
				GLOB.dwarf_list += H
	return ..()
