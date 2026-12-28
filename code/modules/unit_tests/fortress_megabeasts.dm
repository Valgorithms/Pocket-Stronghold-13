/// Megabeasts: world generation gives named beasts lairs, fortresses in range see
/// them as neighbours, a beast that comes and dies stays dead in the save, and the
/// lobby marks its lair slain so no fortress sees it again.
/datum/unit_test/fortress_megabeasts

/datum/unit_test/fortress_megabeasts/Run()
	var/datum/world_params/params = new
	params.set_size(33)
	var/datum/fortress_world/made
	for(var/seed in 4242 to 4249)
		var/datum/fortress_world/candidate = new
		if(!candidate.generate(params, seed))
			made = candidate
			break
	TEST_ASSERT(made, "a world is made")
	var/list/lair
	for(var/list/site in made.sites)
		if(site["type"] == "lair")
			lair = site
			break
	TEST_ASSERT(lair, "world generation makes a megabeast lair")
	TEST_ASSERT(istext(lair["beast"]) && (lair["kind"] in megabeast_kinds()), "the lair has a named beast of a known kind")
	TEST_ASSERT(made.is_enemy_site(lair), "a living beast's lair is hostile")
	var/lx = (lair["tile"] - 1) % made.width + 1
	var/ly = round((lair["tile"] - 1) / made.width) + 1
	var/list/beast_entry
	for(var/list/entry in made.hostile_neighbours(lx, ly, 12, 20))
		if(entry["race"] == "megabeast" && entry["beast"] == lair["beast"])
			beast_entry = entry
	TEST_ASSERT(beast_entry, "a fortress near the lair sees the beast as a neighbour")
	TEST_ASSERT_EQUAL(beast_entry["kind"], lair["kind"], "the neighbour entry says what the beast is")
	TEST_ASSERT(isnull(neighbours_check(list(beast_entry))), "the entry is a valid neighbour")

	// Slot side.
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/old_slain = fort.slain_beasts
	var/old_title = fort.title
	var/chronicle_len = length(fort.chronicle)
	fort.slain_beasts = list()
	var/datum/embark_site/site = embark_site()
	var/old_from_file = site.from_file
	var/old_neighbours = site.neighbours
	site.from_file = TRUE
	site.neighbours = list(list("name" = "The Ash Cave", "type" = "lair", "race" = "megabeast", "beast" = "Urthog", "kind" = "hydra", "distance" = 3))
	var/list/coming = fortress_megabeast()
	TEST_ASSERT(coming && coming["beast"] == "Urthog", "the nearest living beast is the one that comes")

	for(var/kind in megabeast_kinds())
		var/path = megabeast_path(kind)
		var/mob/living/simple_animal/hostile/cave_dragon/megabeast/test_beast = allocate(path, run_loc_floor_bottom_left)
		TEST_ASSERT_EQUAL(test_beast.kind, kind, "[kind] makes the right beast")
		var/list/pictures = icon_states(test_beast.icon)
		TEST_ASSERT(test_beast.icon_state in pictures, "the [kind] has a picture")
		TEST_ASSERT(test_beast.icon_dead in pictures, "the [kind] has a dead picture")
		qdel(test_beast)

	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast = megabeast_arrive(coming, run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(beast.name, "Urthog the hydra", "the beast keeps its world name")
	var/mob/living/carbon/human/hero = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	hero.real_name = "Hero Urist"
	beast.note_attacker(hero)
	beast.death(FALSE)
	TEST_ASSERT_EQUAL(fort.slain_beasts["Urthog"], "Hero Urist", "the fortress remembers who killed the beast")
	TEST_ASSERT(length(fort.chronicle) > chronicle_len, "the chronicle tells of it")
	TEST_ASSERT(!fort.beast_slain("Urthog", "Someone"), "a beast dies only once")
	TEST_ASSERT(isnull(fortress_megabeast()), "a slain beast never comes again")

	// A titan flings whoever it hits away from itself.
	var/turf/near = get_step(run_loc_floor_bottom_left, EAST)
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/titan/titan = allocate(megabeast_path("titan"), run_loc_floor_bottom_left)
	titan.toggle_ai(AI_OFF)
	hero.forceMove(near)
	titan.strike_effect(hero)
	sleep(1 SECONDS)
	TEST_ASSERT(hero.x > near.x, "a titan flings whoever it hits")

	var/list/record = fort.save_record()
	var/datum/fortress_state/loaded = new
	loaded.megabeast_load_record(json_decode(json_encode(record)))
	TEST_ASSERT_EQUAL(loaded.slain_beasts["Urthog"], "Hero Urist", "slain beasts are saved")
	var/list/relations = json_decode(json_encode(fort.relations_record()))
	TEST_ASSERT("Urthog" in relations["slain"], "relations.json tells the lobby")
	qdel(loaded)

	// Lobby side: the lair falls quiet for everyone.
	TEST_ASSERT_EQUAL(made.absorb_fortress_slain(list("slain" = list(lair["beast"])), "Boatmurdered"), 1, "the lobby takes in the kill")
	TEST_ASSERT(lair["slain"] && lair["slain_by"] == "Boatmurdered", "the lair is marked slain")
	TEST_ASSERT(!made.is_enemy_site(lair), "a slain beast's lair is not hostile")
	TEST_ASSERT_EQUAL(made.absorb_fortress_slain(list("slain" = list(lair["beast"])), "Boatmurdered"), 0, "a kill is taken in once")
	for(var/list/entry in made.hostile_neighbours(lx, ly, 12, 20))
		TEST_ASSERT(entry["beast"] != lair["beast"], "no fortress sees the slain beast")

	fort.slain_beasts = old_slain
	fort.title = old_title
	site.from_file = old_from_file
	site.neighbours = old_neighbours
