/// Sleep and rooms: dwarves tire, sleep makes up for it and brings a thought about the place,
/// the AI goes to the right bed, a free bedroom is claimed, rooms are ranked, assigned, judged,
/// saved and freed, and a tomb takes its dead.
/datum/unit_test/fortress_sleep
	var/list/made = list()
	var/list/old_piles
	var/list/old_positions
	var/datum/fortress_state/loaded

/datum/unit_test/fortress_sleep/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	old_piles = fort.stockpiles
	old_positions = fort.positions
	fort.stockpiles = list()
	fort.positions = list()
	var/turf/base = run_loc_floor_bottom_left

	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Drowsy", "profession" = "Miner"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	var/datum/component/mood/mood = dwarf.GetComponent(/datum/component/mood)
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.drop_all_held_items()

	// Tiredness is a thought, never a sleep.
	fort.check_sleep()
	TEST_ASSERT(dwarf.awake_minutes >= 0 && dwarf.awake_minutes <= 16, "a new dwarf has been up for a while")
	TEST_ASSERT_EQUAL(dwarf.sleep_words(), "rested", "and is rested")
	TEST_ASSERT(!dwarf_ai_sleep(dwarf, controller), "a rested dwarf stays up")
	dwarf.awake_minutes = 70
	fort.check_sleep()
	TEST_ASSERT_EQUAL(dwarf.awake_minutes, 70.5, "an awake dwarf tires")
	TEST_ASSERT_EQUAL(dwarf.sleep_words(), "exhausted", "after an hour it is exhausted")
	TEST_ASSERT_EQUAL(dwarf.stat, CONSCIOUS, "being exhausted puts nobody to sleep")
	TEST_ASSERT(istype(mood.mood_events["tired"], /datum/mood_event/tired/exhausted), "but it is a bad thought")
	TEST_ASSERT(findtext(jointext(dwarf.get_status_tab_items(), "\n"), "Sleep: exhausted"), "the status tab shows it")

	// Beds: the hospital's is not for sleeping; a free bedroom comes before a bed in the open.
	allocate(/obj/structure/bed/hospital, locate(base.x + 1, base.y, base.z))
	TEST_ASSERT_EQUAL(dwarf_ai_find_sleeping_bed(dwarf, controller), null, "nobody sleeps in the hospital")
	var/obj/structure/bed/open_bed = allocate(/obj/structure/bed, locate(base.x + 1, base.y + 1, base.z))
	TEST_ASSERT_EQUAL(dwarf_ai_find_sleeping_bed(dwarf, controller), open_bed, "a bed outside the bedrooms is anyone's")
	var/datum/stockpile/bedroom = fort.add_stockpile("Urist's Hole", FORTRESS_BEDROOM, base.x + 3, base.y + 2, base.z, 2, 2)
	TEST_ASSERT(istype(bedroom) && stockpile_is_zone(bedroom.kind), "a bedroom is marked out and holds no goods")
	TEST_ASSERT(!bedroom.room_furnished(), "a bedroom needs a bed")
	var/obj/structure/bed/own_bed = allocate(/obj/structure/bed, locate(base.x + 3, base.y + 2, base.z))
	TEST_ASSERT(bedroom.room_furnished(), "a bed furnishes it")
	TEST_ASSERT_EQUAL(dwarf_ai_find_sleeping_bed(dwarf, controller), own_bed, "a free bedroom comes first")

	// It goes to bed, claims the bedroom, and wakes rested.
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/sleep_in_bed) in controller.current_behaviors, "a tired dwarf goes to bed")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	dwarf.forceMove(get_turf(own_bed))
	var/obj/item/pickaxe/pick = allocate(/obj/item/pickaxe, base)
	dwarf.put_in_hands(pick)
	var/datum/ai_behavior/dwarf_need/sleep_in_bed/to_bed = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/sleep_in_bed)
	TEST_ASSERT(to_bed.use(dwarf, controller, own_bed), "it lies down")
	TEST_ASSERT(dwarf.buckled == own_bed && dwarf.stat == UNCONSCIOUS, "and sleeps in the bed")
	TEST_ASSERT(bedroom.belongs_to(dwarf), "the bedroom is its own now")
	dwarf.asleep_since = world.time - 141 SECONDS
	dwarf.SetSleeping(0)
	TEST_ASSERT_EQUAL(dwarf.stat, CONSCIOUS, "it wakes")
	TEST_ASSERT_EQUAL(dwarf.awake_minutes, 0, "well rested")
	TEST_ASSERT(!dwarf.buckled, "and out of bed")
	TEST_ASSERT(pick in dwarf.held_items, "with its pick in hand again")
	TEST_ASSERT(!mood.mood_events["tired"], "it isn't tired any more")
	TEST_ASSERT(istype(mood.mood_events["slept"], /datum/mood_event/slept_bedroom), "it slept in its own bedroom")

	// Being hurt wakes a sleeper, with only the rest it had.
	dwarf.awake_minutes = 50
	TEST_ASSERT(dwarf.fall_asleep(60 SECONDS), "it sleeps on the ground")
	TEST_ASSERT_EQUAL(dwarf_ai_find_downed_patient(allocate(/mob/living/carbon/human, base)), null, "nobody carries a sleeper to the hospital")
	dwarf.asleep_since = world.time - 10 SECONDS
	dwarf.apply_damage(5, BRUTE)
	TEST_ASSERT(!dwarf.IsSleeping(), "a blow wakes it")
	TEST_ASSERT(dwarf.awake_minutes > 45 && dwarf.awake_minutes < 48, "ten seconds on the ground are little rest")
	TEST_ASSERT(istype(mood.mood_events["slept"], /datum/mood_event/slept_bedroom), "and too short for a thought")

	// Another dwarf keeps out of the owned bedroom, but a spouse shares it.
	var/mob/living/carbon/human/other = embark_make_dwarf(list("name" = "Urist Other", "profession" = "Mason"), base)
	made += other
	dwarf_ai_take(other)
	TEST_ASSERT_EQUAL(dwarf_ai_find_sleeping_bed(other, other.ai_controller), open_bed, "nobody sleeps in another's bedroom")
	fort.spouses[other.real_name] = dwarf.real_name
	var/shared = dwarf_ai_find_sleeping_bed(other, other.ai_controller)
	fort.spouses -= other.real_name
	TEST_ASSERT_EQUAL(shared, own_bed, "a spouse shares the bedroom")
	fort.remove_stockpile(bedroom)
	bedroom = null
	qdel(own_bed)
	qdel(open_bed)

	// No bed at all: only a very tired dwarf lies down where it is.
	dwarf.awake_minutes = 35
	TEST_ASSERT(!dwarf_ai_sleep(dwarf, controller), "a tired dwarf without a bed works on")
	dwarf.awake_minutes = 50
	TEST_ASSERT(dwarf_ai_sleep(dwarf, controller) && dwarf.IsSleeping(), "a very tired one sleeps on the ground")
	dwarf.SetSleeping(0)

	// Offices: assigned, ranked, one each, and expected by officials.
	var/datum/stockpile/office = fort.add_stockpile("Office", FORTRESS_OFFICE, base.x, base.y + 3, base.z, 2, 1)
	var/datum/stockpile/second = fort.add_stockpile("Spare", FORTRESS_OFFICE, base.x + 2, base.y + 4, base.z, 1, 1)
	TEST_ASSERT_EQUAL(office.room_rank_name(3), "office", "rooms have a rank")
	TEST_ASSERT(fort.assign_room(office, dwarf), "the office is assigned")
	TEST_ASSERT(fort.assign_room(second, dwarf), "another is assigned")
	TEST_ASSERT(!office.owner_name && second.belongs_to(dwarf), "a dwarf has one office")
	fort.assign_room(office, dwarf)
	fort.set_position(FORTRESS_POSITION_MANAGER, dwarf, TRUE)
	fort.check_rooms()
	TEST_ASSERT(istype(mood.mood_events["position_office"], /datum/mood_event/unfit_room), "an office without a chair annoys the manager")
	allocate(/obj/structure/chair/stone, locate(base.x, base.y + 3, base.z))
	fort.check_rooms()
	TEST_ASSERT(istype(mood.mood_events["position_office"], /datum/mood_event/fitting_room), "a chair makes it do")
	fort.set_position(FORTRESS_POSITION_MANAGER, null)
	fort.check_rooms()
	TEST_ASSERT(!mood.mood_events["position_office"], "a dwarf without a position expects nothing")

	// Tombs and saving.
	var/datum/stockpile/tomb = fort.add_stockpile("Vault", FORTRESS_TOMB, base.x, base.y + 1, base.z, 1, 1)
	fort.assign_room(tomb, dwarf)
	TEST_ASSERT(findtext(json_encode(fort.zones_ui_data()), "\"owner\":\"Urist Drowsy\""), "the Stocks page names a room's owner")
	var/list/record = list()
	fort.stockpiles_save_record(record)
	loaded = new
	loaded.stockpiles_load_record(json_decode(json_encode(record)))
	var/datum/stockpile/copy = loaded.stockpile_named("Vault")
	TEST_ASSERT(copy && copy.kind == FORTRESS_TOMB && copy.belongs_to(dwarf), "a saved room keeps its owner")
	var/obj/structure/closet/crate/sarcophagus/grave = allocate(/obj/structure/closet/crate/sarcophagus, locate(base.x, base.y + 1, base.z))
	dwarf.death()
	dwarf.forceMove(grave)
	fort.check_rooms()
	TEST_ASSERT(tomb.occupied, "the dead dwarf rests in its tomb")
	TEST_ASSERT(!fort.assign_room(tomb, other), "nobody else gets it")
	TEST_ASSERT(!office.owner_name, "its office is free")
	var/datum/component/mood/mourner = other.GetComponent(/datum/component/mood)
	TEST_ASSERT(mourner.mood_events["tomb"], "the others are comforted")

/datum/unit_test/fortress_sleep/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/datum/stockpile/S as anything in fort.stockpiles.Copy())
		fort.remove_stockpile(S)
	fort.stockpiles = old_piles
	fort.positions = old_positions
	QDEL_NULL(loaded)
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
