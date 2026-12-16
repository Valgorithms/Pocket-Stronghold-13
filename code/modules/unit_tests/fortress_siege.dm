/// Sieges: an attack holds off caravans, the attackers retreat once half have fallen,
/// and the attack ends when none are left. War sieges march from a civ at war.
/datum/unit_test/fortress_siege

/datum/unit_test/fortress_siege/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	QDEL_NULL(fort.siege)
	var/turf/base = run_loc_floor_bottom_left

	var/list/attackers = list()
	for(var/n in 1 to 4)
		attackers += allocate(/mob/living/simple_animal/hostile/troll/siege, base)
	var/datum/fortress_siege/siege = fort.start_siege("The Vile Hordes", "goblin", attackers, TRUE)
	TEST_ASSERT_EQUAL(fort.siege, siege, "The fortress is under siege")
	TEST_ASSERT_EQUAL(siege.start_count, 4, "Every attacker is counted")
	var/mob/living/simple_animal/hostile/troll/siege/troll = attackers[1]
	TEST_ASSERT(troll.environment_smash & ENVIRONMENT_SMASH_WALLS, "Siege trolls break walls")

	var/caravan_due = fort.next_caravan
	fort.check_caravan()
	TEST_ASSERT_EQUAL(fort.next_caravan, caravan_due, "No caravan comes during a siege")

	fort.check_siege()
	TEST_ASSERT(!siege.retreat_at, "A whole army does not retreat")
	for(var/n in 1 to 2)
		var/mob/living/L = attackers[n]
		L.death()
	fort.check_siege()
	TEST_ASSERT(siege.retreat_at, "Once half have fallen the rest retreat")

	for(var/n in 3 to 4)
		var/mob/living/L = attackers[n]
		L.death()
	fort.check_siege()
	TEST_ASSERT(!fort.siege, "With no attackers left the siege is over")
	var/list/last = fort.chronicle[length(fort.chronicle)]
	TEST_ASSERT(findtext(last["text"], "siege was broken"), "The chronicle tells how the siege ended")

	// A war siege from a civilization at war.
	var/list/soldiers = spawn_war_siege(list("civ" = "The Silver Groves", "race" = "elf", "distance" = 3), 3)
	if(length(soldiers))
		TEST_ASSERT_EQUAL(length(soldiers), 3, "The army marches")
		var/mob/living/carbon/human/captain = soldiers[1]
		TEST_ASSERT(("war_The Silver Groves" in captain.faction), "The soldiers fight for their civilization")
		var/datum/ai_controller/goblin/controller = captain.ai_controller
		TEST_ASSERT_EQUAL(controller?.ally_faction, "war_The Silver Groves", "They spare each other")
		TEST_ASSERT(fort.siege?.siege, "It is a siege")
		for(var/mob/living/soldier as anything in soldiers)
			qdel(soldier)
	QDEL_NULL(fort.siege)
