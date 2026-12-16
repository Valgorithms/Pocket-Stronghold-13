/// Fallen fortresses: a fortress whose dwarves all died has fallen; the lobby sees it
/// in the save, hands it to new dwarves, and the slot lets the next wagon come.
/datum/unit_test/fortress_reclaim
	var/root = "data/test_reclaim/"

/datum/unit_test/fortress_reclaim/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("fallen", "reclaims", "embarked"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)

	// Slot side: a fortress falls only once every dwarf is dead.
	fort.fallen = FALSE
	fort.embarked = TRUE
	var/list/alive = list()
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD)
			alive += H
	if(!length(alive))
		var/mob/living/carbon/human/last = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
		last.set_species(/datum/species/dwarf)
		alive += last
	fort.check_fallen()
	TEST_ASSERT(!fort.fallen, "A fortress with a living dwarf has not fallen")
	var/list/record = fort.save_record()
	TEST_ASSERT(record["fallen"] == FALSE, "The fallen flag is saved")

	fort.fallen = TRUE
	fort.reclaims = 0
	var/datum/embark_site/site = embark_site()
	var/old_reclaim = site.reclaim
	var/old_from_file = site.from_file
	site.from_file = TRUE
	site.reclaim = 0
	TEST_ASSERT(!fortress_reclaim_check(), "A fallen fortress nobody reclaimed stays fallen")
	site.reclaim = 1
	TEST_ASSERT(fortress_reclaim_check(), "A reclaimed fortress stands again")
	TEST_ASSERT(!fort.fallen && !fort.embarked && fort.reclaims == 1, "Reclaiming lets the next wagon come")
	TEST_ASSERT(!fortress_reclaim_check(), "A reclaim is only applied once")
	site.reclaim = old_reclaim
	site.from_file = old_from_file

	// Lobby side.
	fdel(root)
	var/datum/fortress_store/store = new
	store.root = root
	store.load()
	var/datum/fortress_record/hold = store.create("Fallen Hold", "oldkey", list(), list("seed" = 4411, "relief" = 50, "river" = "none"), TRUE)
	TEST_ASSERT(!store.is_fallen(hold), "A fortress with no save has not fallen")
	text2file(json_encode(list("fallen" = TRUE, "reclaims" = 0, "chronicle" = list(list("time" = "Year 1, early spring", "text" = "Seven dwarves arrived.")))), "[root][hold.id]/save/fortress.json")
	TEST_ASSERT(store.is_fallen(hold), "The lobby sees a fallen fortress in its save")
	var/list/state = store.saved_state(hold)
	TEST_ASSERT_EQUAL(length(state["chronicle"]), 1, "The lobby reads the chronicle from the save")
	hold.state = FORTRESS_STATE_PARKED
	store.reclaim(hold, "newkey", list("newkey", "friendkey"))
	TEST_ASSERT_EQUAL(hold.owner, "newkey", "The reclaimer owns the fortress")
	TEST_ASSERT(hold.is_member("friendkey"), "The reclaimer's party are its members")
	TEST_ASSERT_EQUAL(hold.site["reclaim"], 1, "The site counts the reclaim")
	TEST_ASSERT(islist(hold.embark), "A reclaim brings a wagon")
	TEST_ASSERT_EQUAL(hold.state, FORTRESS_STATE_QUEUED, "A reclaimed fortress is queued")
	TEST_ASSERT(!store.is_fallen(hold), "A fortress being reclaimed is no longer up for reclaiming")
	var/list/config = hold.slot_config()
	var/datum/embark_site/check = new
	TEST_ASSERT(isnull(check.load(config)), "The slot config with a reclaim count loads")
	TEST_ASSERT_EQUAL(check.reclaim, 1, "The slot sees the reclaim count")
	fdel(root)

	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)
