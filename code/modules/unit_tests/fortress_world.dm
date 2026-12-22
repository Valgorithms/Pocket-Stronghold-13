/// The Fortress Mode world generator: a small world has land, sea, mountains and a
/// dwarf civilization, every land tile gives a valid fortress site, Find Site keeps
/// to what was asked, and the world survives a save and load.
/datum/unit_test/fortress_world
	var/path = "data/test_world.json"

/datum/unit_test/fortress_world/Run()
	var/datum/world_params/params = new
	params.set_size(33)
	var/datum/fortress_world/made
	for(var/seed in 4242 to 4249)
		var/datum/fortress_world/candidate = new
		if(!candidate.generate(params, seed))
			made = candidate
			break
	TEST_ASSERT(made, "one of eight seeds makes a world")
	TEST_ASSERT_EQUAL(length(made.biome), 33 * 33, "every tile has a biome")
	TEST_ASSERT("ocean" in made.biome, "the world has sea")
	TEST_ASSERT("mountain" in made.biome, "the world has mountains")
	TEST_ASSERT(made.civ_of_race("dwarf"), "a dwarf civilization exists to embark from")
	TEST_ASSERT(length(made.sites) >= length(made.civs), "every civilization has a capital")

	var/land_x
	var/land_y
	for(var/y in 1 to made.height)
		for(var/x in 1 to made.width)
			var/i = made.tile(x, y)
			if(made.biome[i] == "ocean")
				TEST_ASSERT(made.embark_refusal(x, y), "nobody embarks on open sea")
				continue
			var/datum/embark_site/site = new
			var/error = site.load(made.tile_site(x, y))
			TEST_ASSERT(isnull(error), "tile ([x], [y]) gives a valid site: [error]")
			if(!land_x && !made.embark_refusal(x, y))
				land_x = x
				land_y = y
	TEST_ASSERT(land_x, "some land is free to embark on")
	var/list/occupied = list("[made.tile(land_x, land_y)]" = TRUE)
	TEST_ASSERT(made.embark_refusal(land_x, land_y, occupied), "a tile with a fortress is taken")

	for(var/i in made.find_sites(list("river"), list()))
		TEST_ASSERT(made.river[i], "Find Site with a river only lists tiles with one")
	for(var/i in made.find_sites(list("calm"), list()))
		TEST_ASSERT(made.savagery[i] <= 33 && made.evil[i] <= 33, "Find Site calm only lists calm tiles")

	var/datum/world_map_view/view = new(null, made)
	var/list/shown = view.ui_static_data(null)
	for(var/layer in list("biome", "water", "elevation", "rainfall", "temperature", "savagery", "evil"))
		TEST_ASSERT_EQUAL(length(shown[layer]), 33 * 33, "the World Map sends one [layer] character per tile")
	TEST_ASSERT_EQUAL(length(shown["sites"]), length(made.sites), "the World Map shows every site")
	var/list/panel = view.tile_panel(land_x, land_y, list())
	TEST_ASSERT(isnull(panel["refusal"]), "the site panel offers a free land tile for embark")
	qdel(view)

	TEST_ASSERT(made.save(path), "the world saves")
	var/datum/fortress_world/loaded = new
	TEST_ASSERT(isnull(loaded.from_list(json_decode(file2text(path)))), "the world loads")
	TEST_ASSERT_EQUAL(loaded.name, made.name, "the name is kept")
	TEST_ASSERT_EQUAL(loaded.biome[100], made.biome[100], "the terrain is kept")
	TEST_ASSERT_EQUAL(length(loaded.sites), length(made.sites), "the sites are kept")
	TEST_ASSERT_EQUAL(loaded.describe(land_x, land_y), made.describe(land_x, land_y), "a tile reads the same after loading")

/datum/unit_test/fortress_world/Destroy()
	fdel(path)
	return ..()
