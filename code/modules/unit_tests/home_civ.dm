/// The home civilization: the world names it for a site, the slot's site file takes
/// it, migrants are capped by the people left and by war, the liaison reports the
/// wealth and grants ranks, all of it survives a save, and a new migrant waits for
/// the roster members it is reserved for.
/datum/unit_test/home_civ
	var/list/made = list()

/datum/unit_test/home_civ/Run()
	var/datum/world_params/params = new
	params.set_size(33)
	var/datum/fortress_world/world_made
	for(var/seed in 4242 to 4249)
		var/datum/fortress_world/candidate = new
		if(!candidate.generate(params, seed))
			world_made = candidate
			break
	TEST_ASSERT(world_made, "a world is made")
	var/list/home = world_made.home_for(16, 16)
	TEST_ASSERT(islist(home), "a site has a home civilization")
	var/list/home_civ = world_made.civ_by_name(home["name"])
	TEST_ASSERT(home_civ && home_civ["race"] == "dwarf", "the home is a dwarf civilization")
	TEST_ASSERT(isnull(home_civ_check(home)), "the home block is valid")
	var/datum/embark_site/site = new
	TEST_ASSERT(isnull(site.load(list("seed" = 77, "home" = home))), "the slot's site file takes the home")
	var/datum/embark_site/bad_site = new
	TEST_ASSERT(bad_site.load(list("home" = list("name" = "X", "population" = -5))), "a bad home is refused")

	var/datum/fortress_state/fort = new
	fort.home = list("name" = "The Test Halls", "population" = 200, "settlements" = 3, "nearest" = "Testhill", "distance" = 4, "at_war" = FALSE)
	TEST_ASSERT_EQUAL(fort.migrant_cap(), 5, "one migrant for every 40 people at home")
	fort.home["at_war"] = TRUE
	TEST_ASSERT_EQUAL(fort.migrant_cap(), 2, "war halves the waves")
	fort.home["at_war"] = FALSE

	fort.created_wealth = 12345
	fort.title = FORTRESS_TITLE_TOWN
	fort.liaison_visit()
	TEST_ASSERT_EQUAL(fort.reported_wealth, 12345, "the liaison reports the wealth home")
	TEST_ASSERT_EQUAL(fort.noble_rank_name(), "barony", "a town becomes a barony")
	fort.title = FORTRESS_TITLE_METROPOLIS
	fort.liaison_visit()
	TEST_ASSERT_EQUAL(fort.noble_rank_name(), "duchy", "a metropolis becomes a duchy")
	fort.liaison_visit()
	TEST_ASSERT_EQUAL(fort.noble_rank_name(), "duchy", "no mountainhome without an artifact")
	fort.artifacts += "a test artifact"
	fort.liaison_visit()
	TEST_ASSERT_EQUAL(fort.noble_rank_name(), "mountainhome", "a duchy metropolis with an artifact becomes the mountainhome")

	var/datum/fortress_state/loaded = new
	loaded.load_record(json_decode(json_encode(fort.save_record())))
	TEST_ASSERT_EQUAL(loaded.home["name"], "The Test Halls", "the home survives a save")
	TEST_ASSERT_EQUAL(loaded.noble_rank, fort.noble_rank, "the rank survives a save")
	TEST_ASSERT_EQUAL(loaded.reported_wealth, 12345, "the reported wealth survives a save")

	var/mob/living/carbon/human/migrant = embark_make_dwarf(list("name" = "", "profession" = "Farmer", "skills" = list("farming" = SKILL_LEVEL_NOVICE)), run_loc_floor_bottom_left)
	made += migrant
	migrant.fortress_reserved = list("rosterkey")
	migrant.fortress_reserved_until = world.time + 5 MINUTES
	TEST_ASSERT(fortress_unclaimed_dwarf("Farmer", "strangerkey") != migrant, "a new migrant waits for its roster member")
	TEST_ASSERT_EQUAL(fortress_unclaimed_dwarf("Farmer", "rosterkey"), migrant, "the roster member can take it")
	migrant.fortress_reserved_until = world.time - 1
	TEST_ASSERT_EQUAL(fortress_unclaimed_dwarf("Farmer", "strangerkey"), migrant, "after the wait anyone may take it")

/datum/unit_test/home_civ/Destroy()
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
