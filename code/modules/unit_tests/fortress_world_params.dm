/// World settings: ranges hold, the Basic page sets the numbers behind it, DF's
/// world_gen.txt reads and writes, and presets are kept.
/datum/unit_test/fortress_world_params

/datum/unit_test/fortress_world_params/Run()
	var/list/specs = world_param_specs()
	for(var/id in specs)
		var/list/spec = specs[id]
		TEST_ASSERT(spec[3] <= spec[5] && spec[5] <= spec[4], "[id]'s default lies in its range")
	var/datum/world_params/params = new
	TEST_ASSERT(isnull(params.refusal()), "the default settings can make a world: [params.refusal()]")
	params.set_value("cavern_layers", 9)
	TEST_ASSERT_EQUAL(params.get_value("cavern_layers"), 2, "a setting is held to its range")
	TEST_ASSERT(!params.set_value("no_such_setting", 1), "an unknown setting is refused")
	params.set_size(33)
	TEST_ASSERT_EQUAL(params.get_value("civs"), 9, "a Smaller world has nine civilizations at medium, as in DF")
	params.set_civilizations(5)
	TEST_ASSERT_EQUAL(params.get_value("civs"), 18, "very high doubles them")
	params.set_minerals(1)
	TEST_ASSERT_EQUAL(params.get_value("mineral_scarcity"), 50000, "very rare minerals are DF's 50000")
	params.set_value("dwarf_required", 1)
	params.set_value("elevation_max", 200)
	TEST_ASSERT(params.refusal(), "dwarves without mountains are refused before any seed is tried")

	var/list/skipped = list()
	var/datum/world_params/pasted = new
	var/text = {"\[VERSION:0.47.05]
\[WORLD_GEN]
	\[TITLE:LAND_OF FIRE]
	\[SEED:Seed text]
	\[ELEVATION:1:400:1600:800]
	\[ELEVATION_FREQUENCY:3:0:1:2:3:4]
	\[DIM:65:33]
	\[POLE:NORTH_AND_SOUTH]
	\[TITAN_NUMBER:33]
	\[REGION_COUNTS:SWAMP:12:7:6]
	\[EVIL_SQ_COUNTS:10:20:30]
	\[MINERAL_SCARCITY:2500]
\[WORLD_GEN]
	\[TITLE:SECOND SET]
	\[MINERAL_SCARCITY:100]"}
	var/error = pasted.from_world_gen_txt(text, skipped)
	TEST_ASSERT(isnull(error), "a DF parameter set is read: [error]")
	TEST_ASSERT_EQUAL(pasted.title, "LAND OF FIRE", "only the first set is read")
	TEST_ASSERT_EQUAL(pasted.get_value("width"), 65, "DIM gives the width")
	TEST_ASSERT_EQUAL(pasted.get_value("height"), 33, "and the height")
	TEST_ASSERT_EQUAL(pasted.get_value("elevation_x"), 1600, "a setting before DIM is kept")
	TEST_ASSERT_EQUAL(pasted.get_value("elevation_w5"), 4, "mesh weights are read")
	TEST_ASSERT_EQUAL(pasted.get_value("pole"), 3, "poles are read")
	TEST_ASSERT_EQUAL(pasted.get_value("min_marsh"), 12, "least biome tiles are read")
	TEST_ASSERT_EQUAL(pasted.get_value("evil_tiles"), 60, "evil squares are added up")
	TEST_ASSERT_EQUAL(pasted.get_value("mineral_scarcity"), 2500, "minerals are read")
	TEST_ASSERT(pasted.get_value("seed"), "a seed in words becomes a number")
	TEST_ASSERT(("TITAN_NUMBER" in skipped) && !("ELEVATION" in skipped), "what changes nothing is listed as skipped")
	var/datum/world_params/again = new
	TEST_ASSERT(isnull(again.from_world_gen_txt(pasted.to_world_gen_txt())), "our own export reads back")
	for(var/id in specs)
		if(specs[id][6])
			TEST_ASSERT_EQUAL(again.get_value(id), pasted.get_value(id), "[id] survives the export")
	TEST_ASSERT(again.from_world_gen_txt("nothing here"), "text without settings is refused")

	TEST_ASSERT(isnull(world_preset_save("Unit test world", pasted)), "a preset is kept")
	var/datum/world_params/loaded = world_preset("Unit test world")
	TEST_ASSERT_EQUAL(loaded?.get_value("elevation_x"), 1600, "and loads again")
	TEST_ASSERT(world_preset_save("Medium region", pasted), "a built-in preset can't be replaced")
	TEST_ASSERT(world_preset_delete("Unit test world"), "a preset can be deleted")
	TEST_ASSERT(isnull(world_preset("Unit test world")), "and is gone")

/// Made worlds: the same seed and settings give the same world, every setting that can
/// reject one does, history leaves its marks, and the settings reach a fortress's site.
/datum/unit_test/fortress_world_settings

/datum/unit_test/fortress_world_settings/Run()
	for(var/shape in list("Smaller region", "Smaller island"))
		var/datum/world_params/preset = world_preset(shape)
		preset.set_value("seed", 4242)
		var/list/report = list()
		TEST_ASSERT(fortress_world_make(preset, report), "[shape] makes a world: [jointext(report, " ")]")

	var/datum/world_params/params = new(33)
	params.set_value("seed", 777)
	params.set_value("max_tries", 20)
	params.set_value("end_year", 300)
	var/datum/fortress_world/first = fortress_world_make(params)
	var/datum/fortress_world/second = fortress_world_make(params)
	TEST_ASSERT(first && second, "the settings make a world")
	TEST_ASSERT_EQUAL(json_encode(second.elevation), json_encode(first.elevation), "one seed gives one land")
	TEST_ASSERT_EQUAL(json_encode(second.sites), json_encode(first.sites), "and one set of sites")
	TEST_ASSERT_EQUAL(second.name, first.name, "and one name")
	TEST_ASSERT_EQUAL(second.stamp, first.stamp, "and one stamp")
	TEST_ASSERT(length(first.volcanoes), "a Smaller world has its volcano")
	TEST_ASSERT_EQUAL(first.history_years, 300, "the years are kept")
	TEST_ASSERT(length(first.history) > length(first.civs), "history has more to tell than the founding of capitals")
	for(var/n in 2 to length(first.history))
		TEST_ASSERT(first.history[n]["year"] >= first.history[n - 1]["year"], "history is told in order")
	for(var/list/site in first.sites)
		if(site["type"] == "ruin")
			TEST_ASSERT(!first.is_enemy_site(site), "a ruin is nobody's enemy")

	params.set_value("mineral_scarcity", 10000)
	params.set_value("cavern_layers", 1)
	params.set_value("magma", 0)
	params.set_value("embark_points", 300)
	var/datum/fortress_world/poor = fortress_world_make(params)
	TEST_ASSERT(poor.stamp != first.stamp, "other settings on the same seed are another world")
	var/x = (poor.volcanoes[1] - 1) % poor.width + 1
	var/y = round((poor.volcanoes[1] - 1) / poor.width) + 1
	var/datum/embark_site/site = new
	TEST_ASSERT(isnull(site.load(poor.tile_site(x, y))), "the site takes the world's settings")
	TEST_ASSERT_EQUAL(site.cavern_layers, 1, "one cavern")
	TEST_ASSERT_EQUAL(site.magma, 0, "no magma sea")
	TEST_ASSERT_EQUAL(site.volcano, TRUE, "a volcano on its own tile")
	TEST_ASSERT_EQUAL(site.veins_per_patch(), 0.5, "rare minerals are a quarter of the ore")
	var/datum/embark_site/old_site = new
	old_site.load(list("seed" = 5, "relief" = 10, "trees" = 20, "river" = "none", "lakes" = FALSE))
	TEST_ASSERT_EQUAL(old_site.signature(), "10;20;none;0", "sites from older worlds keep their save signature")
	var/datum/embark_plan/plan = new
	plan.budget = poor.embark_points()
	plan.play_now()
	TEST_ASSERT(plan.points_left() >= 0, "Play Now fits a poor world's embark points")
	TEST_ASSERT(isnull(plan.from_list(plan.to_list())), "and the plan stays valid")

	params.set_value("min_ocean", 1000)
	params.set_value("max_tries", 2)
	var/list/report = list()
	TEST_ASSERT(isnull(fortress_world_make(params, report)), "a world that can't have enough sea is rejected")
	TEST_ASSERT_EQUAL(length(report), 2, "after as many seeds as the host allows")
	TEST_ASSERT(findtext(report[1], "ocean"), "and the report names what was missing")
