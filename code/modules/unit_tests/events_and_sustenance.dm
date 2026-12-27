/// Verifies Rank 1 (random events enabled in cfg/game_options.txt, threat earliest_start
/// timed from persisted fortress age rather than server uptime) and Rank 2 (AI dwarves
/// eat edible crops as well as cooked food, and drink from flasks and barrels, preferring
/// alcohol while rejecting non-potable reagents).
/datum/unit_test/events_and_sustenance
	var/list/made = list()
	var/datum/fortress_state/old_fort

/datum/unit_test/events_and_sustenance/Run()
	old_fort = GLOB.fortress
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort

	// --- Rank 1: random events config & fortress-age threat timing ---
	var/cfg_path = fexists("cfg/game_options.txt") ? "cfg/game_options.txt" : "../cfg/game_options.txt"
	if(fexists(cfg_path))
		var/cfg_text = file2text(cfg_path)
		TEST_ASSERT(findtext(cfg_text, "\nALLOW_RANDOM_EVENTS") || copytext(cfg_text, 1, 20) == "ALLOW_RANDOM_EVENTS", "cfg/game_options.txt enables ALLOW_RANDOM_EVENTS")

	fort.title = FORTRESS_TITLE_HAMLET
	fort.caravan_minutes = 5
	var/datum/round_event_control/goblin_raid/raid = new
	raid.earliest_start = 30 MINUTES
	raid.min_players = 1
	TEST_ASSERT(!raid.canSpawnEvent(1), "goblin raid waits while fortress age is below earliest_start")

	// Simulating a resumed saved fortress whose persisted age is past 30 minutes even at low world.time.
	fort.caravan_minutes = 35
	TEST_ASSERT_EQUAL(fort.fortress_age(), 35 MINUTES, "fortress_age reports persisted caravan_minutes in deciseconds")
	TEST_ASSERT(raid.canSpawnEvent(1), "goblin raid unlocks from persisted fortress age on a resumed fortress")
	qdel(raid)

	// Strange mood also unlocks from fortress age.
	var/datum/round_event_control/strange_mood/mood_ctrl = new
	mood_ctrl.earliest_start = 30 MINUTES
	mood_ctrl.min_players = 1
	fort.caravan_minutes = 10
	TEST_ASSERT(!mood_ctrl.canSpawnEvent(1), "strange mood waits before fortress age reaches earliest_start")
	qdel(mood_ctrl)

	// A fortress that wakes from its save keeps the pause its events still had, and its raid count.
	var/datum/round_event_control/goblin_raid/live_raid = locate() in SSevents.control
	var/datum/round_event_control/megabeast_attack/live_beast = locate() in SSevents.control
	var/list/before = list(live_raid.occurrences, live_raid.next_occurrence, live_beast.occurrences, live_beast.next_occurrence)
	live_raid.occurrences = 3
	live_raid.next_occurrence = world.time + 15 MINUTES
	live_beast.occurrences = 1
	live_beast.next_occurrence = world.time + 90 MINUTES
	var/list/saved = json_decode(json_encode(fort.save_record()))
	live_raid.occurrences = 0
	live_raid.next_occurrence = 0
	live_beast.occurrences = 0
	live_beast.next_occurrence = 0
	var/datum/fortress_state/woken = new
	GLOB.fortress = woken
	woken.load_record(saved)
	var/list/lobby_save = woken.save_record()["events"]
	var/lobby_wait = lobby_save["[live_raid.type]"]["wait"]
	var/lobby_next = live_raid.next_occurrence
	events_start_waits()
	var/raid_times = live_raid.occurrences
	var/raid_wait = live_raid.next_occurrence - world.time
	var/beast_times = live_beast.occurrences
	var/beast_wait = live_beast.next_occurrence - world.time
	live_raid.occurrences = before[1]
	live_raid.next_occurrence = before[2]
	live_beast.occurrences = before[3]
	live_beast.next_occurrence = before[4]
	GLOB.fortress = fort
	qdel(woken)
	TEST_ASSERT(!lobby_next && lobby_wait > 14 MINUTES, "the pause waits for play to start, and saving before then keeps it")
	TEST_ASSERT_EQUAL(raid_times, 3, "a woken fortress remembers how many raids came")
	TEST_ASSERT(raid_wait > 14 MINUTES && raid_wait <= 15 MINUTES, "a woken fortress keeps the pause before the next raid")
	TEST_ASSERT_EQUAL(beast_times, 0, "an event limited per run of the server may come again")
	TEST_ASSERT(beast_wait > 89 MINUTES && beast_wait <= 90 MINUTES, "a woken fortress keeps the pause before the next megabeast")

	// A beast that finds no way in didn't come, and tries again soon.
	var/datum/round_event_control/forgotten_beast/sleeper = new
	sleeper.occurrences = 1
	sleeper.next_occurrence = world.time + 60 MINUTES
	var/datum/round_event/forgotten_beast/visit = new
	visit.control = sleeper
	var/turf/old_breach = GLOB.deep_breach_turf
	GLOB.deep_breach_turf = null
	visit.start()
	GLOB.deep_breach_turf = old_breach
	SSevents.running -= visit
	TEST_ASSERT_EQUAL(sleeper.occurrences, 0, "a beast with nowhere to wake didn't come")
	TEST_ASSERT(sleeper.next_occurrence <= world.time + 1 MINUTES, "and it is tried again soon")

	// An old fortress's events keep an even pace; an overlong round's speed up.
	var/old_role = CONFIG_GET(string/fortress_role)
	fort.caravan_minutes = 600
	CONFIG_SET(string/fortress_role, "fort")
	SSevents.adjust_frequency_by_time_passed()
	var/fort_pace = SSevents.frequency_lower
	CONFIG_SET(string/fortress_role, "round")
	SSevents.adjust_frequency_by_time_passed()
	var/round_pace = SSevents.frequency_lower
	CONFIG_SET(string/fortress_role, old_role)
	SSevents.resetFrequency()
	TEST_ASSERT_EQUAL(fort_pace, initial(SSevents.frequency_lower), "a saved fortress's events keep an even pace")
	TEST_ASSERT_EQUAL(round_pace, 15 SECONDS, "an overlong round's events still speed up")

	// --- Rank 2: NPC dwarves eat edible crops and drink from flasks and barrels ---
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Hungry", "profession" = "Miner"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "dwarf has AI controller")
	dwarf.drop_all_held_items()
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.set_nutrition(NUTRITION_LEVEL_STARVING)

	// Offer edible crops: plump helmet, turnip, potato, carrot.
	var/list/crop_types = list(
		/obj/item/growable/plump_helmet,
		/obj/item/growable/turnip,
		/obj/item/growable/potato,
		/obj/item/growable/carrot,
	)
	for(var/crop_type in crop_types)
		var/obj/item/growable/crop = allocate(crop_type, locate(base.x + 1, base.y, base.z))
		TEST_ASSERT(dwarf_ai_is_edible(crop), "[crop.name] is recognized as edible")
		TEST_ASSERT(dwarf_ai_usable(dwarf, controller, crop), "[crop.name] is usable by AI dwarf")
		TEST_ASSERT_EQUAL(dwarf_ai_find_food(dwarf, controller), crop, "hungry dwarf finds [crop.name]")
		crop.rotten = TRUE
		TEST_ASSERT(!dwarf_ai_usable(dwarf, controller, crop), "rotten [crop.name] is rejected")
		qdel(crop)

	// Non-edible crop (cave wheat) is not eaten raw.
	var/obj/item/growable/cave_wheat/wheat = allocate(/obj/item/growable/cave_wheat, locate(base.x + 1, base.y, base.z))
	TEST_ASSERT(!dwarf_ai_is_edible(wheat), "inedible cave wheat is not recognized as edible food")
	qdel(wheat)

	// Thirsty dwarf finds and drinks from a full beer flask.
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_THIRSTY - 20
	var/obj/item/reagent_containers/glass/flask/flask = allocate(/obj/item/reagent_containers/glass/flask, locate(base.x + 1, base.y, base.z))
	flask.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer, 40)
	TEST_ASSERT(dwarf_ai_is_drink_vessel(flask), "beer flask is recognized as a drink vessel")
	TEST_ASSERT_EQUAL(dwarf_ai_find_drink(dwarf, controller), flask, "thirsty dwarf finds full beer flask")
	var/datum/ai_behavior/dwarf_need/drink/drink_act = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/drink)
	TEST_ASSERT(drink_act.use(dwarf, controller, flask), "thirsty dwarf drinks from beer flask")
	TEST_ASSERT(flask in dwarf.held_items, "dwarf holds the flask to drink")
	dwarf.drop_all_held_items()
	qdel(flask)

	// Thirsty dwarf drinks from a barrel of beer (even if closed) and rejects a barrel of lye/poison.
	var/obj/structure/barrel/beer_barrel = allocate(/obj/structure/barrel, locate(base.x + 1, base.y, base.z))
	beer_barrel.open = FALSE
	beer_barrel.reagents.flags = NONE
	beer_barrel.reagents.add_reagent(/datum/reagent/consumable/ethanol/wine/plump, 60)
	TEST_ASSERT_EQUAL(dwarf_ai_find_drink(dwarf, controller), beer_barrel, "thirsty dwarf finds plump helmet wine barrel")
	var/vol_before = beer_barrel.reagents.total_volume
	TEST_ASSERT(drink_act.use(dwarf, controller, beer_barrel), "thirsty dwarf opens and drinks from wine barrel")
	TEST_ASSERT(beer_barrel.open, "closed barrel was opened to drink")
	TEST_ASSERT(beer_barrel.reagents.total_volume < vol_before, "drinking from barrel consumed wine")
	qdel(beer_barrel)

	// Non-potable barrel (vinegar) is ignored.
	var/obj/structure/barrel/bad_barrel = allocate(/obj/structure/barrel, locate(base.x + 1, base.y, base.z))
	bad_barrel.reagents.add_reagent(/datum/reagent/consumable/vinegar, 50)
	TEST_ASSERT(!dwarf_ai_usable(dwarf, controller, bad_barrel), "non-potable barrel is not treated as drinkable")
	qdel(bad_barrel)

	// Alcohol vessel is preferred over plain water vessel at equal or slightly nearer distance.
	var/obj/item/reagent_containers/glass/cup/water_cup = allocate(/obj/item/reagent_containers/glass/cup, locate(base.x + 1, base.y, base.z))
	water_cup.reagents.add_reagent(/datum/reagent/water, 30)
	var/obj/item/reagent_containers/glass/flask/ale_flask = allocate(/obj/item/reagent_containers/glass/flask, locate(base.x + 2, base.y, base.z))
	ale_flask.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer/barley, 30)
	TEST_ASSERT_EQUAL(dwarf_ai_find_drink(dwarf, controller), ale_flask, "thirsty dwarf prefers alcohol flask over plain water cup")
	qdel(water_cup)
	qdel(ale_flask)

/datum/unit_test/events_and_sustenance/Destroy()
	for(var/mob/M as anything in made)
		if(!QDELETED(M))
			qdel(M)
	made.Cut()
	if(old_fort)
		qdel(GLOB.fortress)
		GLOB.fortress = old_fort
	return ..()
