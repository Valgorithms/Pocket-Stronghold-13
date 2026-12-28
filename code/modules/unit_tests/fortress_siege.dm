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
		TEST_ASSERT(iself(captain), "An elven army is one of elves")
		TEST_ASSERT(("war_The Silver Groves" in captain.faction), "The soldiers fight for their civilization")
		var/datum/ai_controller/goblin/controller = captain.ai_controller
		TEST_ASSERT_EQUAL(controller?.ally_faction, "war_The Silver Groves", "They spare each other")
		TEST_ASSERT(fort.siege?.siege, "It is a siege")
		for(var/mob/living/soldier as anything in soldiers)
			qdel(soldier)
	QDEL_NULL(fort.siege)

/// Attackers make for the nearest living dwarf wherever the fortress stands, and
/// creatures walk there on their own.
/datum/unit_test/siege_march
	var/list/old_dwarves

/datum/unit_test/siege_march/Destroy()
	if(old_dwarves)
		GLOB.dwarf_list = old_dwarves
	return ..()

/datum/unit_test/siege_march/Run()
	var/turf/start = run_loc_floor_bottom_left
	var/turf/end = locate(start.x + 4, start.y, start.z)
	old_dwarves = GLOB.dwarf_list
	GLOB.dwarf_list = list()
	TEST_ASSERT(isnull(siege_march_prey(start)), "with no dwarves there is no prey")
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, end)
	GLOB.dwarf_list = list(dwarf)
	TEST_ASSERT_EQUAL(siege_march_prey(start), dwarf, "they make for the dwarf")
	TEST_ASSERT_EQUAL(siege_march_leg(start, end), end, "a near goal is one leg")
	dwarf.faction = list("goblin") // no prey, so the march alone moves it. The dwarf itself may take a step meanwhile.

	var/mob/living/simple_animal/hostile/troll/siege/troll = allocate(/mob/living/simple_animal/hostile/troll/siege, start)
	var/list/way = siege_find_way(troll, end)
	TEST_ASSERT_EQUAL(length(way), 3, "the way ends one step from the dwarf")
	var/turf/middle = locate(start.x + 2, start.y, start.z)
	var/obj/structure/table/wood/table = allocate(/obj/structure/table/wood, middle)
	table.density = TRUE
	TEST_ASSERT(siege_step_cost(troll, middle, 0) > 1, "breaking through costs more than walking")
	qdel(table)
	var/datum/component/siege_march/march = troll.AddComponent(/datum/component/siege_march)
	var/until = world.time + 20 SECONDS
	UNTIL(get_dist(troll, dwarf) <= 1 || world.time > until)
	TEST_ASSERT(get_dist(troll, dwarf) <= 1, "the troll walks up to the dwarf")
	troll.death()
	march.process(1)
	TEST_ASSERT(QDELETED(march), "a dead attacker stops marching")

	// A person opens a door on the way, and finds no way through a locked one.
	var/mob/living/carbon/human/raider = allocate(/mob/living/carbon/human, start)
	var/obj/structure/mineral_door/door = allocate(/obj/structure/mineral_door/material, middle)
	TEST_ASSERT(siege_step_cost(raider, middle, 0) > 1, "a shut door slows a raider")
	raider.AddComponent(/datum/component/siege_march)
	until = world.time + 20 SECONDS
	UNTIL(get_dist(raider, dwarf) <= 1 || world.time > until)
	TEST_ASSERT(get_dist(raider, dwarf) <= 1, "the raider comes through the door")
	door.set_density(TRUE)
	var/datum/component/lock/lock = door.AddComponent(/datum/component/lock)
	lock.locked = TRUE
	TEST_ASSERT_EQUAL(siege_step_cost(raider, middle, 0), 0, "a locked door is no way in")
