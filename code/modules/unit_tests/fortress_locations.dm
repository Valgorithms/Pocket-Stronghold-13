/// Taverns and temples: dwarves in company at a furnished tavern have a good time,
/// prayer works only in a temple, and a richer temple ranks higher.
/datum/unit_test/fortress_locations

/datum/unit_test/fortress_locations/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/old_piles = fort.stockpiles
	fort.stockpiles = list()
	var/turf/base = run_loc_floor_bottom_left

	var/mob/living/carbon/human/first = allocate(/mob/living/carbon/human, base)
	first.set_species(/datum/species/dwarf)
	var/mob/living/carbon/human/second = allocate(/mob/living/carbon/human, base)
	second.set_species(/datum/species/dwarf)
	TEST_ASSERT(istext(fort.pray(first)), "There is nowhere to pray without a temple")

	var/datum/stockpile/tavern = fort.add_stockpile("Mead Hall", FORTRESS_TAVERN, base.x, base.y, base.z, 3, 3)
	TEST_ASSERT(istype(tavern), "A tavern is marked out")
	TEST_ASSERT_EQUAL(tavern.kind, FORTRESS_TAVERN, "It keeps the tavern kind")
	TEST_ASSERT_EQUAL(length(tavern.dwarves_inside()), 2, "Both dwarves are in the tavern")
	fort.check_locations()
	var/datum/component/mood/mood = first.GetComponent(/datum/component/mood)
	if(mood)
		TEST_ASSERT(!mood.mood_events["tavern"], "A tavern without a table gives nothing")
	allocate(/obj/structure/table, locate(base.x + 1, base.y + 1, base.z))
	TEST_ASSERT(tavern.tavern_furnished(), "A table furnishes the tavern")
	fort.check_locations()
	if(mood)
		TEST_ASSERT(mood.mood_events["tavern"], "Dwarves in company at the tavern have a good time")
	TEST_ASSERT(findtext(json_encode(fort.zones_ui_data()), "Mead Hall"), "The Stocks page names the tavern")
	TEST_ASSERT_EQUAL(fort.post_hauling_orders(first, list("food" = 50)), 0, "A tavern gets no hauling orders")
	fort.remove_stockpile(tavern)

	var/datum/stockpile/temple = fort.add_stockpile("Shrine of Stone", FORTRESS_TEMPLE, base.x, base.y, base.z, 2, 2)
	TEST_ASSERT_EQUAL(temple_rank(temple.location_value()), 1, "A bare temple is a shrine")
	TEST_ASSERT_EQUAL(temple_rank(600), 2, "A richer one is a temple")
	TEST_ASSERT_EQUAL(temple_rank(3000), 3, "A rich one is a temple complex")
	TEST_ASSERT_EQUAL(fort.pray(first), 1, "A dwarf prays at the shrine")
	TEST_ASSERT(istext(fort.pray(first)), "Not again so soon")
	if(mood)
		TEST_ASSERT(mood.mood_events["prayed"], "Prayer gives a good thought")

	var/list/record = list()
	fort.stockpiles_save_record(record)
	var/datum/fortress_state/loaded = new
	loaded.stockpiles_load_record(json_decode(json_encode(record)))
	var/datum/stockpile/copy = loaded.stockpiles[1]
	TEST_ASSERT_EQUAL(copy.kind, FORTRESS_TEMPLE, "A saved temple stays a temple")
	qdel(loaded)

	fort.remove_stockpile(temple)
	fort.stockpiles = old_piles
