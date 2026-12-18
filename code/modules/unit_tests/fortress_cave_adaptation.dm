/// Dwarf Fortress cave adaptation: time underground accumulates for dwarves only,
/// causes no ill effects underground, and sun exposure on an irritated or nauseated
/// dwarf applies the negative thought/symptoms and cures adaptation.
/datum/unit_test/fortress_cave_adaptation/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/saved_surface = GLOB.surface_z
	var/saved_minutes = fort.caravan_minutes
	var/turf/base = run_loc_floor_bottom_left
	var/turf/spot = locate(base.x + 1, base.y + 1, base.z)

	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human/species/dwarf, spot)
	var/mob/living/carbon/human/human = allocate(/mob/living/carbon/human, spot)
	var/mob/living/carbon/human/goblin = allocate(/mob/living/carbon/human, spot)
	goblin.set_species(/datum/species/goblin)

	// Underground: below GLOB.surface_z.
	GLOB.surface_z = base.z + 1
	fort.caravan_minutes = 0
	TEST_ASSERT(is_underground(dwarf), "A tile below surface_z should be underground")
	TEST_ASSERT(!is_on_surface(dwarf), "A tile below surface_z should not be on the surface")
	TEST_ASSERT(!winter_holds(dwarf), "Winter should not hold underground")

	// Time underground accumulates for dwarves only.
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, 0, "A fresh dwarf starts with no cave adaptation")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_stage(), CAVE_ADAPTATION_STAGE_NONE, "A fresh dwarf is not cave adapted")
	fort.check_cave_adaptation()
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_TICK_MINUTES, "One underground tick adds CAVE_ADAPTATION_TICK_MINUTES")

	human.tick_cave_adaptation(CAVE_ADAPTATION_IRRITATED_MINUTES)
	goblin.tick_cave_adaptation(CAVE_ADAPTATION_IRRITATED_MINUTES)
	TEST_ASSERT_EQUAL(human.cave_adaptation, 0, "Humans never accumulate cave adaptation")
	TEST_ASSERT_EQUAL(goblin.cave_adaptation, 0, "Goblins never accumulate cave adaptation")

	// Thresholds: irritated at 1 year, nauseated at 1.5 years, capped at 2 years.
	dwarf.tick_cave_adaptation(CAVE_ADAPTATION_IRRITATED_MINUTES)
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_stage(), CAVE_ADAPTATION_STAGE_IRRITATED, "1 year underground reaches irritated stage")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_label(), "irritated by the sun", "Irritated stage label matches DF")

	dwarf.tick_cave_adaptation(CAVE_ADAPTATION_NAUSEATED_MINUTES)
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_MAX_MINUTES, "Cave adaptation caps at CAVE_ADAPTATION_MAX_MINUTES")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_stage(), CAVE_ADAPTATION_STAGE_NAUSEATED, "1.5+ years underground reaches nauseated stage")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation_label(), "nauseated by the sun", "Nauseated stage label matches DF")

	// No ill effects occur underground even at max adaptation.
	var/datum/component/mood/mood = dwarf.GetComponent(/datum/component/mood)
	TEST_ASSERT(mood, "Test dwarf should have a mood component")
	var/before_dizziness = dwarf.dizziness
	var/before_stamina = dwarf.staminaloss
	fort.check_cave_adaptation()
	TEST_ASSERT(isnull(mood.mood_events[CAVE_ADAPTATION_MOOD_CATEGORY]), "No sun sickness mood event occurs underground")
	TEST_ASSERT_EQUAL(dwarf.dizziness, before_dizziness, "No dizziness occurs underground")
	TEST_ASSERT_EQUAL(dwarf.staminaloss, before_stamina, "No fatigue occurs underground")
	TEST_ASSERT_EQUAL(dwarf.cave_adaptation, CAVE_ADAPTATION_MAX_MINUTES, "Underground time never reduces cave adaptation")

	// Surface exposure in spring (not winter): is_on_surface is TRUE while winter_holds is FALSE.
	GLOB.surface_z = base.z
	TEST_ASSERT(is_on_surface(dwarf), "A tile at surface_z should be on the surface")
	TEST_ASSERT(!is_underground(dwarf), "A tile at surface_z should not be underground")
	TEST_ASSERT(!winter_holds(dwarf), "Surface in spring is not winter")

	// Sun exposure on a nauseated dwarf applies the bad thought, symptoms, and cures adaptation.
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

	// Persistence across fortress save/load.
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

	// Clean up any vomit decals dropped during the nausea test.
	for(var/obj/effect/decal/cleanable/vomit/V in range(2, spot))
		qdel(V)

	GLOB.surface_z = saved_surface
	fort.caravan_minutes = saved_minutes
