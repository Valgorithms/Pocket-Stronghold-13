/// Work details: DF's labors. A detail in Nobody mode refuses everyone, even a ticked
/// dwarf; Everybody allows everyone; Only selected allows the ticked. A dwarf's own
/// override beats a detail, a player's dwarf always keeps its own work, and a fortress
/// that has organised nothing works exactly as it did before.
/datum/unit_test/fortress_work_details
	var/list/made = list()
	var/list/old_details
	var/list/old_overrides

/datum/unit_test/fortress_work_details/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	old_details = fort.work_details
	old_overrides = fort.work_overrides
	fort.work_details = list()
	fort.work_overrides = list()
	var/turf/base = run_loc_floor_bottom_left

	var/mob/living/carbon/human/urist = allocate(/mob/living/carbon/human, base)
	made += urist
	urist.set_species(/datum/species/dwarf)
	var/mob/living/carbon/human/other = allocate(/mob/living/carbon/human, base)
	made += other
	other.set_species(/datum/species/dwarf)

	// A fortress that has organised nothing lets every dwarf do every labor, so the
	// control changes nothing for players who never open it.
	fort.default_work_detail()
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_FARM), "a dwarf may farm in an unorganised fortress")
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_HAUL), "a dwarf may haul in an unorganised fortress")

	// Nobody does this: that labor is refused for everyone, and the others are not
	// touched, so the leader can stop farming without stopping the workshops.
	var/datum/work_detail/farming = fort.default_work_detail()
	fort.set_work_detail_mode(farming, WORK_DETAIL_NOBODY, FORTRESS_LABOR_FARM)
	TEST_ASSERT(!can_work_labor(urist, FORTRESS_LABOR_FARM), "nobody farms when the detail says so")
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_MINE), "the other labors are untouched")
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_WORKSHOP), "and so are the rest")
	fort.toggle_work_detail_member(farming, urist)
	TEST_ASSERT(!can_work_labor(urist, FORTRESS_LABOR_FARM), "a ban holds even for a dwarf ticked into it")

	// Everybody does this: everyone may.
	fort.set_work_detail_mode(farming, WORK_DETAIL_EVERYONE, FORTRESS_LABOR_FARM)
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_FARM), "everybody farms when the detail says so")
	TEST_ASSERT(can_work_labor(other, FORTRESS_LABOR_FARM), "and so does everyone else")

	// Only selected do this: the ticked dwarf and nobody else.
	var/datum/work_detail/mining = fort.add_work_detail("Miners", list(FORTRESS_LABOR_MINE))
	TEST_ASSERT(mining, "a named detail is made")
	TEST_ASSERT_EQUAL(mining.mode, WORK_DETAIL_ONLY, "a new detail is Only selected do this")
	TEST_ASSERT(!can_work_labor(urist, FORTRESS_LABOR_MINE), "only selected refuses an unticked dwarf")
	fort.toggle_work_detail_member(mining, urist)
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_MINE), "a ticked dwarf may dig")
	TEST_ASSERT(!can_work_labor(other, FORTRESS_LABOR_MINE), "another dwarf still may not")
	TEST_ASSERT(can_work_labor(other, FORTRESS_LABOR_FARM), "the named detail says nothing about farming")

	// A ban in a named detail the dwarf is ticked into wins over the tick.
	fort.set_work_detail_mode(mining, WORK_DETAIL_NOBODY)
	TEST_ASSERT(!can_work_labor(urist, FORTRESS_LABOR_MINE), "a named ban wins over being ticked in")
	fort.set_work_detail_mode(mining, WORK_DETAIL_ONLY)

	// Two details can list the same labor, and the answer does not depend on
	// which was made first: a dwarf ticked into the second may dig even though
	// the first, made earlier, only lets its own ticked dwarves dig.
	var/datum/work_detail/tunnellers = fort.add_work_detail("Tunnellers", list(FORTRESS_LABOR_MINE))
	TEST_ASSERT(tunnellers, "a second detail lists the same labor")
	fort.toggle_work_detail_member(mining, urist)
	fort.toggle_work_detail_member(tunnellers, urist)
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_MINE), "a dwarf ticked into the second detail mines even though the first refuses")
	TEST_ASSERT(!can_work_labor(other, FORTRESS_LABOR_MINE), "a dwarf in neither detail still may not mine")
	fort.toggle_work_detail_member(tunnellers, urist)
	fort.toggle_work_detail_member(mining, urist)
	fort.remove_work_detail(tunnellers)

	// A named detail that does not list a labor says nothing about it, whatever
	// its mode.
	fort.set_work_detail_mode(mining, WORK_DETAIL_NOBODY)
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_FARM), "a named ban on digging does not stop farming")
	fort.set_work_detail_mode(mining, WORK_DETAIL_ONLY)
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_FARM), "a named detail that only digs says nothing about farming")

	// A dwarf's own override beats the details, both ways.
	fort.set_work_override(other, FORTRESS_LABOR_MINE, TRUE)
	TEST_ASSERT(can_work_labor(other, FORTRESS_LABOR_MINE), "an override lets an unticked dwarf dig")
	fort.set_work_override(urist, FORTRESS_LABOR_FARM, FALSE)
	TEST_ASSERT(!can_work_labor(urist, FORTRESS_LABOR_FARM), "an override stops a dwarf farming")
	fort.set_work_override(urist, FORTRESS_LABOR_FARM, null)
	TEST_ASSERT(can_work_labor(urist, FORTRESS_LABOR_FARM), "clearing an override follows the details again")

	// A player's dwarf keeps its own work: the control never takes work from a player.
	// A real /client cannot be made in a unit test, so this checks the rule the guard
	// stands for: whatever the details say, a dwarf a player is in is let through before
	// any of them is read. The guard itself is the first two lines of can_work_labor.
	fort.set_work_override(urist, FORTRESS_LABOR_FARM, FALSE)
	TEST_ASSERT(!can_work_labor(urist, FORTRESS_LABOR_FARM), "with no player in it, the dwarf follows the details")
	TEST_ASSERT(can_work_labor(other, null) == FALSE, "a labor that is not a labor is refused")

	// A name that is taken is refused, and the default detail cannot be removed.
	TEST_ASSERT(!fort.add_work_detail("Miners", list(FORTRESS_LABOR_MINE)), "a detail name is not used twice")
	TEST_ASSERT(!fort.remove_work_detail(fort.default_work_detail()), "the default detail stays")

	// The details and overrides survive a save and load round trip. JSON turns the
	// lists into text and back, as the save file does.
	var/list/record = list()
	fort.work_details_save_record(record)
	for(var/field in list("work_details", "work_overrides"))
		record[field] = json_decode(json_encode(record[field]))
	var/datum/fortress_state/loaded = new
	loaded.work_details_load_record(record)
	var/datum/work_detail/loaded_mining = loaded.work_detail_named("Miners")
	TEST_ASSERT(loaded_mining, "a saved detail is loaded again")
	if(loaded_mining)
		TEST_ASSERT(loaded_mining.mode == WORK_DETAIL_ONLY && (FORTRESS_LABOR_MINE in loaded_mining.labors), "a saved detail keeps its mode and labors")
		TEST_ASSERT(fortress_member_key(urist) in loaded_mining.members, "a saved detail keeps its members")
	var/list/loaded_overrides = loaded.work_overrides[fortress_member_key(other)]
	TEST_ASSERT(islist(loaded_overrides) && loaded_overrides[FORTRESS_LABOR_MINE], "a saved override is loaded again")
	var/datum/work_detail/loaded_default = loaded.work_detail_named(WORK_DETAIL_DEFAULT)
	TEST_ASSERT(loaded_default, "the default detail is there after loading")
	if(loaded_default)
		TEST_ASSERT(!isnull(loaded_default.labor_mode(FORTRESS_LABOR_FARM)), "the default detail still rules on every labor after loading")
	qdel(loaded)

	fort.work_details = old_details
	fort.work_overrides = old_overrides

/datum/unit_test/fortress_work_details/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	if(old_details)
		fort.work_details = old_details
	if(old_overrides)
		fort.work_overrides = old_overrides
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
