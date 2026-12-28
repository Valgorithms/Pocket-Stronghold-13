/// Dwarf Fortress cave adaptation: time underground accumulates on the fortress
/// play-time clock for dwarves only, causes no ill effects underground, and sun
/// exposure on an irritated or nauseated dwarf applies the negative thought/symptoms
/// and cures adaptation.
/datum/unit_test/fortress_cave_adaptation
	var/saved_surface
	var/saved_minutes
	var/saved_cave_minute
	var/turf/test_spot
	var/saved_globals = FALSE

/datum/unit_test/fortress_cave_adaptation/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	saved_surface = GLOB.surface_z
	saved_minutes = fort.caravan_minutes
	saved_cave_minute = fort.cave_adaptation_minute
	saved_globals = TRUE

	var/turf/base = run_loc_floor_bottom_left
	test_spot = locate(base.x + 1, base.y + 1, base.z)

	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human/species/dwarf, test_spot)
	var/mob/living/carbon/human/human = allocate(/mob/living/carbon/human, test_spot)
	var/mob/living/carbon/human/goblin = allocate(/mob/living/carbon/human, test_spot)
	goblin.set_species(/datum/species/goblin)

	// Underground: below GLOB.surface_z.
	GLOB.surface_z = base.z + 1
	fort.caravan_minutes = 0
	fort.cave_adaptation_minute = 0
	TEST_ASSERT(is_underground(dwarf), "A tile below surface_z should be underground")
	TEST_ASSERT(!is_on_surface(dwarf), "A tile below surface_z should not be on the surface")
	TEST_ASSERT(!winter_holds(dwarf), "Winter should not hold underground")

	// Paused fortress (caravan_minutes did not advance): nothing accumulates.
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, 0, "A fresh dwarf starts with no cave adaptation")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_stage(), CAVE_ADAPTATION_STAGE_NONE, "A fresh dwarf is not cave adapted")
	fort.check_cave_adaptation()
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, 0, "Paused fortress time does not accumulate cave adaptation")

	// Advancing caravan_minutes advances cave adaptation by the exact delta, without double-counting.
	fort.caravan_minutes += CAVE_ADAPTATION_TICK_MINUTES
	fort.check_cave_adaptation()
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_TICK_MINUTES, "One elapsed play tick adds CAVE_ADAPTATION_TICK_MINUTES")
	fort.check_cave_adaptation()
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_TICK_MINUTES, "Re-checking the same minute does not double-count")

	// Offline parked dwarves (FORTRESS_ASLEEP_TRAIT) are skipped, matching skill rust.
	ADD_TRAIT(dwarf, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	fort.caravan_minutes += CAVE_ADAPTATION_TICK_MINUTES
	fort.check_cave_adaptation()
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_TICK_MINUTES, "An offline parked dwarf does not accumulate cave adaptation")
	REMOVE_TRAIT(dwarf, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)

	human.tick_cave_adaptation(CAVE_ADAPTATION_IRRITATED_MINUTES)
	goblin.tick_cave_adaptation(CAVE_ADAPTATION_IRRITATED_MINUTES)
	TEST_ASSERT_EQUAL(human.cave_adaptation, 0, "Humans never accumulate cave adaptation")
	TEST_ASSERT_EQUAL(goblin.cave_adaptation, 0, "Goblins never accumulate cave adaptation")

	// Thresholds: irritated at 1 year, nauseated at 1.5 years, capped at 2 years.
	fort.caravan_minutes += CAVE_ADAPTATION_IRRITATED_MINUTES
	fort.check_cave_adaptation()
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_stage(), CAVE_ADAPTATION_STAGE_IRRITATED, "1 year underground reaches irritated stage")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_label(), "irritated by the sun", "Irritated stage label matches DF")

	fort.caravan_minutes += CAVE_ADAPTATION_NAUSEATED_MINUTES
	fort.check_cave_adaptation()
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_MAX_MINUTES, "Cave adaptation caps at CAVE_ADAPTATION_MAX_MINUTES")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_stage(), CAVE_ADAPTATION_STAGE_NAUSEATED, "1.5+ years underground reaches nauseated stage")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_label(), "nauseated by the sun", "Nauseated stage label matches DF")

	// No ill effects occur underground even at max adaptation.
	var/datum/component/mood/mood = dwarf.GetComponent(/datum/component/mood)
	TEST_ASSERT(mood, "Test dwarf should have a mood component")
	var/before_dizziness = dwarf.dizziness
	var/before_stamina = dwarf.staminaloss
	fort.caravan_minutes += CAVE_ADAPTATION_TICK_MINUTES
	fort.check_cave_adaptation()
	TEST_ASSERT(isnull(mood.mood_events[CAVE_ADAPTATION_MOOD_CATEGORY]), "No sun sickness mood event occurs underground")
	TEST_ASSERT_EQUAL(dwarf.dizziness, before_dizziness, "No dizziness occurs underground")
	TEST_ASSERT_EQUAL(dwarf.staminaloss, before_stamina, "No fatigue occurs underground")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_MAX_MINUTES, "Underground time never reduces cave adaptation")

	// Surface exposure in spring (not winter): is_on_surface is TRUE while winter_holds is FALSE.
	GLOB.surface_z = base.z
	fort.caravan_minutes = 0
	fort.cave_adaptation_minute = 0
	GLOB.outdoors.pass_time(fort, 0) // the sky still has the hour that an earlier test left, which may be night
	TEST_ASSERT(GLOB.outdoors.sun_is_up(), "The sun should be up in the first minutes of a fortress")
	TEST_ASSERT(is_on_surface(dwarf), "A tile at surface_z should be on the surface")
	TEST_ASSERT(!is_underground(dwarf), "A tile at surface_z should not be underground")
	TEST_ASSERT(!winter_holds(dwarf), "Surface in spring is not winter")

	// Paused fortress on the surface does not tick either; resuming triggers sun sickness.
	fort.check_cave_adaptation()
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_MAX_MINUTES, "Paused tick on surface does not trigger sun sickness")
	fort.caravan_minutes += CAVE_ADAPTATION_TICK_MINUTES
	fort.check_cave_adaptation()
	var/datum/mood_event/nausea_event = mood.mood_events[CAVE_ADAPTATION_MOOD_CATEGORY]
	TEST_ASSERT(istype(nausea_event, /datum/mood_event/cave_adaptation_nauseated), "Sun exposure on a nauseated dwarf applies the nauseated thought")
	TEST_ASSERT(nausea_event.mood_change < 0, "Nauseated sun thought is negative")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, 0, "Enduring the sun cures cave adaptation back to zero")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_stage(), CAVE_ADAPTATION_STAGE_NONE, "Cured dwarf returns to unadapted stage")
	TEST_ASSERT(dwarf.dizziness >= CAVE_ADAPTATION_NAUSEATED_DIZZINESS, "Nauseated sun exposure causes dizziness")
	TEST_ASSERT(dwarf.staminaloss > before_stamina, "Nauseated sun exposure causes fatigue")

	// Sun exposure on an irritated dwarf applies the irritated thought and cures adaptation.
	dwarf.cave_adaptation = CAVE_ADAPTATION_IRRITATED_MINUTES
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_stage(), CAVE_ADAPTATION_STAGE_IRRITATED, "Dwarf set to irritated threshold is irritated")
	var/list/examine_lines = dwarf.examine(human)
	TEST_ASSERT(findtext(examine_lines.Join("\n"), "irritated by the sun"), "Examine notes irritated cave adaptation stage")
	dwarf.tick_cave_adaptation()
	var/datum/mood_event/irritated_event = mood.mood_events[CAVE_ADAPTATION_MOOD_CATEGORY]
	TEST_ASSERT(istype(irritated_event, /datum/mood_event/cave_adaptation_irritated), "Sun exposure on an irritated dwarf applies the irritated thought")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, 0, "Enduring irritation cures cave adaptation")

	// Sub-threshold adaptation on the surface neither triggers sickness nor increases.
	SEND_SIGNAL(dwarf, COMSIG_CLEAR_MOOD_EVENT, CAVE_ADAPTATION_MOOD_CATEGORY)
	dwarf.cave_adaptation = CAVE_ADAPTATION_IRRITATED_MINUTES * 0.5
	dwarf.tick_cave_adaptation()
	TEST_ASSERT(isnull(mood.mood_events[CAVE_ADAPTATION_MOOD_CATEGORY]), "Sub-threshold adaptation does not trigger sun sickness")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_IRRITATED_MINUTES * 0.5, "Sub-threshold adaptation does not accumulate on the surface")

	// Fortress clock persistence (prevents double-counting across save/load, including legacy saves).
	var/datum/fortress_state/saved_fort = new
	saved_fort.caravan_minutes = 42.5
	saved_fort.cave_adaptation_minute = 42.5
	var/list/fort_record = json_decode(json_encode(saved_fort.save_record()))
	var/datum/fortress_state/loaded_fort = new
	loaded_fort.load_record(fort_record)
	TEST_ASSERT_EQUAL(loaded_fort.cave_adaptation_minute, 42.5, "cave_adaptation_minute survives fortress save")
	var/list/legacy_record = fort_record.Copy()
	legacy_record -= "cave_adaptation_minute"
	var/datum/fortress_state/legacy_fort = new
	legacy_fort.load_record(legacy_record)
	TEST_ASSERT_EQUAL(legacy_fort.cave_adaptation_minute, 42.5, "Legacy saves initialize cave_adaptation_minute to caravan_minutes")

	// Dwarf cave_adaptation persistence across save/load.
	dwarf.real_name = "Urist Caveadapt"
	dwarf.fortress_owner = "caveadaptowner"
	dwarf.cave_adaptation = CAVE_ADAPTATION_NAUSEATED_MINUTES
	var/list/record = json_decode(json_encode(SSworld_save.save_dwarf(dwarf)))
	qdel(dwarf)
	var/mob/living/carbon/human/reloaded = SSworld_save.load_dwarf(record)
	TEST_ASSERT(reloaded, "Saved dwarf reloads cleanly")
	allocated += reloaded
	TEST_ASSERT_EQUAL(reloaded.cave_adaptation, CAVE_ADAPTATION_NAUSEATED_MINUTES, "Cave adaptation survives fortress save")
	TEST_ASSERT_EQUAL(reloaded.cave_adaptation_stage(), CAVE_ADAPTATION_STAGE_NAUSEATED, "Reloaded dwarf keeps nauseated stage")

/datum/unit_test/fortress_cave_adaptation/Destroy()
	if(test_spot)
		for(var/obj/effect/decal/cleanable/vomit/V in range(2, test_spot))
			qdel(V)
	if(saved_globals)
		GLOB.surface_z = saved_surface
		GLOB.fortress.caravan_minutes = saved_minutes
		GLOB.fortress.cave_adaptation_minute = saved_cave_minute
	return ..()
