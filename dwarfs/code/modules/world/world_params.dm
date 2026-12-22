// The settings a Fortress Mode world is made from (World Designer). Names and ranges
// follow Dwarf Fortress's world generation screen and its world_gen.txt, so a host who
// knows one knows the other; the definitions are our own.
//
// Every setting is one number in a table (world_param_specs()), which gives its group on
// the Advanced page, range, default, and the DF token and position it is read from. The
// Basic page's choices (size, civilizations, sites, beasts, savagery, minerals) only set
// groups of these numbers, as in DF.
//
// Presets: data/world/presets/<name>.json keeps the host's own. The built-in ones are
// DF's region and island sets for each size (world_builtin_presets()). A host can also
// paste a parameter set from DF's world_gen.txt (from_world_gen_txt()): settings that
// change nothing in this game are listed as skipped.

#define WORLD_PRESET_FOLDER "data/world/presets/"
#define WORLD_PRESET_LIMIT 40
#define WORLD_PASTE_LIMIT 20000

/// The six terrain fields: id = list(label, DF token, DF frequency token, highest value, default min, default max).
/proc/world_field_specs()
	var/static/list/fields = list(
		"elevation" = list("Elevation", "ELEVATION", "ELEVATION_FREQUENCY", 400, 1, 400),
		"rainfall" = list("Rainfall", "RAINFALL", "RAIN_FREQUENCY", 100, 0, 100),
		"temperature" = list("Temperature", "TEMPERATURE", "TEMPERATURE_FREQUENCY", 1000, 25, 75),
		"drainage" = list("Drainage", "DRAINAGE", "DRAINAGE_FREQUENCY", 100, 0, 100),
		"volcanism" = list("Volcanism", "VOLCANISM", "VOLCANISM_FREQUENCY", 100, 0, 100),
		"savagery" = list("Savagery", "SAVAGERY", "SAVAGERY_FREQUENCY", 100, 0, 100))
	return fields

/// Setting id = list(group, label, lowest, highest, default, DF token or null, position in the token, help, choices or null).
/// A setting with choices holds the choice's number, counted from 0.
/proc/world_param_specs()
	var/static/list/specs
	if(specs)
		return specs
	var/list/made = list()
	var/list/yes_no = list("No", "Yes")
	made["width"] = list("Size and history", "Width", 17, 257, 129, "DIM", 1, "Region tiles from west to east.")
	made["height"] = list("Size and history", "Height", 17, 257, 129, "DIM", 2, "Region tiles from north to south.")
	made["seed"] = list("Size and history", "Seed", 0, 999999, 0, "SEED", 1, "The same seed and settings make the same world. 0 picks one at random.")
	made["end_year"] = list("Size and history", "Years of history", 2, 1000, 125, "END_YEAR", 1, "How long wars, beasts and settlers shape the world before play.")
	made["embark_points"] = list("Size and history", "Embark points", 0, 10000, EMBARK_POINTS, "EMBARK_POINTS", 1, "What a party may spend on its first wagon.")
	made["max_tries"] = list("Size and history", "Seeds to try", 1, 50, 8, null, 0, "How many seeds may be rejected before the generator gives up.")

	var/list/fields = world_field_specs()
	for(var/id in fields)
		var/list/field = fields[id]
		var/group = field[1]
		var/low = id == "temperature" ? -1000 : 0
		made["[id]_min"] = list(group, "Lowest", low, field[4], field[5], field[2], 1, "The least any tile can have.")
		made["[id]_max"] = list(group, "Highest", low, field[4], field[6], field[2], 2, "The most any tile can have.")
		made["[id]_x"] = list(group, "East-west variance", 0, 3200, 400, field[2], 3, "How sharply it changes from west to east.")
		made["[id]_y"] = list(group, "North-south variance", 0, 3200, 400, field[2], 4, "How sharply it changes from north to south.")
		made["[id]_mesh"] = list(group, "Mesh", 1, 6, 1, field[3], 1, "How many areas the weights below are drawn for. Ignore draws none.", list("-", "Ignore", "2x2", "4x4", "8x8", "16x16", "32x32"))
		for(var/band in 1 to 5)
			made["[id]_w[band]"] = list(group, "Weight of [(band - 1) * 20]-[band * 20]%", 0, 100, 1, field[3], band + 1, "How often an area is this far up the range.")

	made["pole"] = list("Shape", "Poles", 0, 4, 4, "POLE", 1, "Which edges are cold.", list("None", "North", "South", "North and south", "Chance"))
	made["complete_ocean"] = list("Shape", "Edges all sea", 0, 4, 0, "COMPLETE_OCEAN_EDGE_MIN", 1, "Edges of the map that are open sea from end to end.")
	made["partial_ocean"] = list("Shape", "Edges partly sea", 0, 4, 2, "PARTIAL_OCEAN_EDGE_MIN", 1, "Edges of the map with some sea on them.")
	made["peak_min"] = list("Shape", "Fewest peaks", 0, 100, 0, "PEAK_NUMBER_MIN", 1, "A world with fewer mountain peaks is rejected.")
	made["volcano_min"] = list("Shape", "Volcanoes", 0, 100, 1, "VOLCANO_MIN", 1, "A world without room for this many is rejected.")
	made["river_min"] = list("Shape", "Fewest river heads", 0, 800, 0, "RIVER_MINS", 1, "A world with fewer springs is rejected.")
	made["erosion_cycles"] = list("Shape", "Erosion cycles", 0, 1000, 50, "EROSION_CYCLE_COUNT", 1, "How long rivers wear down the land.")
	made["erode_extremes"] = list("Shape", "Erode cliffs", 0, 1, 1, "PERIODICALLY_ERODE_EXTREMES", 1, "Wears the steepest cliffs down into slopes.", yes_no)
	made["orographic"] = list("Shape", "Rain shadows", 0, 1, 1, "OROGRAPHIC_PRECIPITATION", 1, "Mountains catch the rain and leave dry land behind them.", yes_no)

	var/list/regions = list("marsh" = "SWAMP", "desert" = "DESERT", "forest" = "FOREST", "mountain" = "MOUNTAINS",
		"ocean" = "OCEAN", "glacier" = "GLACIER", "tundra" = "TUNDRA", "grassland" = "GRASSLAND", "hills" = "HILLS")
	for(var/biome in regions)
		made["min_[biome]"] = list("Least land", "Fewest [biome] tiles", 0, 66049, 0, "REGION_COUNTS:[regions[biome]]", 1, "A world with fewer is rejected.")

	made["cavern_layers"] = list("Underground", "Cavern layers", 0, 2, 2, "CAVERN_LAYER_COUNT", 1, "Great caverns under each fortress.")
	made["cavern_open_min"] = list("Underground", "Openness, least", 0, 100, 30, "CAVERN_LAYER_OPENNESS_MIN", 1, "Share of a cavern that is open ground.")
	made["cavern_open_max"] = list("Underground", "Openness, most", 0, 100, 50, "CAVERN_LAYER_OPENNESS_MAX", 1, "Share of a cavern that is open ground.")
	made["cavern_passage_min"] = list("Underground", "Passages, least", 0, 100, 50, "CAVERN_LAYER_PASSAGE_DENSITY_MIN", 1, "How wide the winding passages are.")
	made["cavern_passage_max"] = list("Underground", "Passages, most", 0, 100, 50, "CAVERN_LAYER_PASSAGE_DENSITY_MAX", 1, "How wide the winding passages are.")
	made["cavern_water_min"] = list("Underground", "Water, least", 0, 100, 15, "CAVERN_LAYER_WATER_MIN", 1, "How much of a cavern lies under water.")
	made["cavern_water_max"] = list("Underground", "Water, most", 0, 100, 50, "CAVERN_LAYER_WATER_MAX", 1, "How much of a cavern lies under water.")
	made["magma"] = list("Underground", "Magma sea", 0, 1, 1, "HAVE_BOTTOM_LAYER_1", 1, "The deepest level holds a sea of magma, with adamantine beside it.", yes_no)
	made["mineral_scarcity"] = list("Underground", "Mineral scarcity", 100, 100000, 100, "MINERAL_SCARCITY", 1, "100 puts ore everywhere, 50000 makes it very rare.")

	made["civs"] = list("Civilizations", "Civilizations", 1, 300, 24, "TOTAL_CIV_NUMBER", 1, "How many peoples settle the world.")
	made["population"] = list("Civilizations", "Population", 100, 100000, 5760, "TOTAL_CIV_POPULATION", 1, "Everyone in all civilizations together.")
	made["site_cap"] = list("Civilizations", "Most sites", 1, 2000, 1040, "SITE_CAP", 1, "Towns, holds and halls that all civilizations may found.")
	made["dwarf_required"] = list("Civilizations", "Dwarves required", 0, 1, 1, "PLAYABLE_CIVILIZATION_REQUIRED", 1, "A world without a dwarf civilization is rejected.", yes_no)
	for(var/race in list("dwarf", "human", "elf", "goblin", "kobold"))
		made["race_[race]"] = list("Civilizations", "[capitalize(race)] civilizations", 0, 1, 1, null, 0, "Whether this people appears.", yes_no)

	made["megabeasts"] = list("Threats", "Megabeasts", 0, 75, 6, "MEGABEAST_CAP", 1, "Named beasts with a lair on the map.")
	made["towers"] = list("Threats", "Necromancer towers", 0, 40, 4, null, 0, "Towers that send sieges of the dead.")
	made["evil_tiles"] = list("Threats", "Sinister tiles", 0, 66049, 660, "EVIL_SQ_COUNTS", 0, "Tiles where the land itself is evil.")
	specs = made
	return specs

/// What a Basic page choice of 1 (very low) to 5 (very high) sets, and where each world size starts.
/proc/world_size_class(tiles)
	return tiles <= 17 ? 1 : (tiles <= 33 ? 2 : (tiles <= 65 ? 3 : (tiles <= 129 ? 4 : 5)))

/datum/world_params
	/// Setting id = number, for every id in world_param_specs().
	var/list/values = list()
	/// The name for the world, or null for a random one.
	var/custom_name
	/// The preset's own name.
	var/title = "Custom"

/datum/world_params/New(size = 129)
	var/list/specs = world_param_specs()
	for(var/id in specs)
		values[id] = specs[id][5]
	set_size(size)

/datum/world_params/proc/get_value(id)
	return values[id]

/// Sets one setting, held to its range and to whole numbers. FALSE when there is no such setting.
/datum/world_params/proc/set_value(id, value)
	var/list/spec = world_param_specs()[id]
	if(!spec || !isnum(value))
		return FALSE
	values[id] = clamp(round(value), spec[3], spec[4])
	return TRUE

/// A square world, with everything that grows with size at its medium.
/datum/world_params/proc/set_size(tiles)
	set_value("width", tiles)
	set_value("height", tiles)
	scale_to_size()

/datum/world_params/proc/scale_to_size()
	set_civilizations(3)
	set_sites(3)
	set_beasts(3)
	var/class = size_class()
	set_value("towers", list(1, 1, 2, 4, 8)[class])
	set_value("evil_tiles", values["width"] * values["height"] * 0.04)
	set_value("volcano_min", list(0, 1, 1, 2, 4)[class])

/datum/world_params/proc/size_class()
	return world_size_class(max(values["width"], values["height"]))

// The Basic page. level runs from 1 (very low) to 5 (very high).

/datum/world_params/proc/set_civilizations(level)
	var/count = max(3, round(list(5, 9, 14, 24, 40)[size_class()] * list(0.4, 0.7, 1, 1.4, 2)[clamp(level, 1, 5)]))
	set_value("civs", count)
	set_value("population", count * 240)

/datum/world_params/proc/set_sites(level)
	set_value("site_cap", max(8, round(list(18, 68, 264, 1040, 1500)[size_class()] * list(0.25, 0.5, 1, 1.5, 2)[clamp(level, 1, 5)])))

/datum/world_params/proc/set_beasts(level)
	set_value("megabeasts", max(1, round(list(2, 2, 3, 6, 12)[size_class()] * list(0.5, 0.75, 1, 2, 4)[clamp(level, 1, 5)])))

/datum/world_params/proc/set_savagery(level)
	var/static/list/weights = list(list(8, 3, 1, 0, 0), list(4, 3, 2, 1, 0), list(1, 1, 1, 1, 1), list(0, 1, 2, 3, 4), list(0, 0, 1, 3, 8))
	level = clamp(level, 1, 5)
	set_value("savagery_mesh", level == 3 ? 1 : 3)
	for(var/band in 1 to 5)
		set_value("savagery_w[band]", weights[level][band])

/datum/world_params/proc/set_minerals(level)
	set_value("mineral_scarcity", list(50000, 10000, 2500, 500, 100)[clamp(level, 1, 5)])

/// Sets a Basic page choice by name. FALSE when there is no such choice.
/datum/world_params/proc/set_basic(what, level)
	switch(what)
		if("civilizations")
			set_civilizations(level)
		if("sites")
			set_sites(level)
		if("beasts")
			set_beasts(level)
		if("savagery")
			set_savagery(level)
		if("minerals")
			set_minerals(level)
		else
			return FALSE
	return TRUE

/// Which level each Basic page choice stands at now, or 0 where the settings match none of them.
/datum/world_params/proc/basic_levels()
	var/static/list/choices = list(
		"civilizations" = list("civs", "population"),
		"sites" = list("site_cap"),
		"beasts" = list("megabeasts"),
		"savagery" = list("savagery_mesh", "savagery_w1", "savagery_w2", "savagery_w3", "savagery_w4", "savagery_w5"),
		"minerals" = list("mineral_scarcity"))
	. = list()
	var/datum/world_params/trial = new
	trial.values = values.Copy()
	for(var/what in choices)
		.[what] = 0
		for(var/level in list(3, 1, 2, 4, 5))
			trial.set_basic(what, level)
			var/same = TRUE
			for(var/id in choices[what])
				same = same && trial.values[id] == values[id]
			if(same)
				.[what] = level
				break

/// Why these settings can never make a world, or null.
/datum/world_params/proc/refusal()
	for(var/id in world_field_specs())
		if(values["[id]_min"] > values["[id]_max"])
			return "the lowest [id] is above the highest"
		var/weight = 0
		for(var/band in 1 to 5)
			weight += values["[id]_w[band]"]
		if(values["[id]_mesh"] > 1 && !weight)
			return "[id] uses a mesh but all its weights are 0"
	for(var/part in list("cavern_open", "cavern_passage", "cavern_water"))
		if(values["[part]_min"] > values["[part]_max"])
			return "the least [replacetext(part, "_", " ")] is above the most"
	if(values["complete_ocean"] + values["partial_ocean"] > 4)
		return "a map has only four edges for the sea"
	if(values["complete_ocean"] + values["partial_ocean"] && values["elevation_min"] >= 100)
		return "sea needs a lowest elevation under 100"
	if(values["dwarf_required"] && !values["race_dwarf"])
		return "dwarves are required but switched off"
	if(values["dwarf_required"] && values["elevation_max"] < 300)
		return "dwarves need mountains, which need a highest elevation of 300 or more"
	if(values["volcano_min"] && values["volcanism_max"] < 90)
		return "volcanoes need a highest volcanism of 90 or more"
	var/any_race = FALSE
	for(var/race in list("dwarf", "human", "elf", "goblin", "kobold"))
		any_race = any_race || values["race_[race]"]
	if(!any_race)
		return "every people is switched off"
	return null

/datum/world_params/proc/to_list()
	return list("title" = title, "name" = custom_name, "values" = values.Copy())

/// Takes what it knows from decoded JSON; anything missing or unknown keeps its default.
/// Returns null, or what is wrong.
/datum/world_params/proc/from_list(list/data)
	if(!islist(data) || !islist(data["values"]))
		return "not a world preset"
	var/list/given = data["values"]
	for(var/id in world_param_specs())
		if(isnum(given[id]))
			set_value(id, given[id])
	title = fortress_clean_name("[data["title"]]") || "Custom"
	custom_name = istext(data["name"]) ? fortress_clean_name(data["name"]) : null
	return null

/datum/world_params/proc/copy()
	RETURN_TYPE(/datum/world_params)
	var/datum/world_params/other = new
	other.from_list(to_list())
	return other

// ---- world_gen.txt --------------------------------------------------------------

/// Tokens of DF's that say the same in other words: value text = number.
/proc/world_pole_number(text)
	switch(uppertext(text))
		if("NONE")
			return 0
		if("NORTH")
			return 1
		if("SOUTH")
			return 2
		if("NORTH_AND_SOUTH")
			return 3
	return 4

/// Reads the first parameter set of a pasted world_gen.txt over the defaults.
/// Returns null, or what is wrong. skipped gets the tokens that change nothing here.
/datum/world_params/proc/from_world_gen_txt(text, list/skipped)
	if(!istext(text) || length(text) > WORLD_PASTE_LIMIT)
		return "the text is too long; paste one parameter set"
	// Token (with its first value, for REGION_COUNTS) = the settings it holds, by position.
	var/list/by_token = list()
	var/list/specs = world_param_specs()
	for(var/id in specs)
		var/token = specs[id][6]
		if(!token)
			continue
		LAZYINITLIST(by_token[token])
		by_token[token][id] = specs[id][7]
	var/known = 0
	var/sets = 0
	var/first = TRUE
	for(var/piece in splittext(text, "\["))
		if(first) // what stands before the first bracket
			first = FALSE
			continue
		var/close = findtext(piece, "]")
		if(!close)
			continue
		var/list/parts = splittext(copytext(piece, 1, close), ":")
		var/token = uppertext(trim(parts[1]))
		parts.Cut(1, 2)
		if(token == "WORLD_GEN")
			sets++
			if(sets > 1)
				break
			continue
		if(token == "TITLE")
			title = fortress_clean_name(replacetext(jointext(parts, " "), "_", " ")) || "Pasted"
			known++
			continue
		if(token == "CUSTOM_NAME")
			custom_name = fortress_clean_name(jointext(parts, " "))
			known++
			continue
		if(token == "REGION_COUNTS" && length(parts))
			token = "REGION_COUNTS:[uppertext(trim(parts[1]))]"
			parts.Cut(1, 2)
		if(!by_token[token] || !length(parts))
			if(skipped && token)
				skipped |= token
			continue
		if(token == "DIM")
			// The rest of a set never depends on where DIM stands in it.
			var/list/kept = values.Copy()
			values["width"] = clamp(round(text2num(parts[1]) || 129), 17, 257)
			values["height"] = clamp(round(text2num(parts[min(2, length(parts))]) || 129), 17, 257)
			var/list/sized = list("width", "height")
			scale_to_size()
			for(var/id in kept)
				if(!(id in sized) && kept[id] != specs[id][5])
					values[id] = kept[id]
			known++
			continue
		if(token == "SEED")
			var/seed_text = jointext(parts, ":")
			var/number = text2num(seed_text)
			if(!isnum(number) || number < 1 || number > 999999 || "[number]" != seed_text)
				number = text2num(copytext(md5(seed_text), 1, 6), 16) % 999999 + 1
			set_value("seed", number)
			known++
			continue
		if(token == "POLE")
			set_value("pole", world_pole_number(trim(parts[1])))
			known++
			continue
		if(token == "EVIL_SQ_COUNTS")
			var/total = 0
			for(var/part in parts)
				total += text2num(part) || 0
			set_value("evil_tiles", total)
			known++
			continue
		for(var/id in by_token[token])
			var/at = by_token[token][id]
			var/number = at <= length(parts) ? text2num(parts[at]) : null
			if(isnum(number))
				set_value(id, number)
		known++
	if(!known)
		return "no world generation settings were found in it"
	return null

/// These settings as a DF parameter set, for the tokens they share.
/datum/world_params/proc/to_world_gen_txt()
	var/list/lines = list("\[WORLD_GEN]", "\t\[TITLE:[uppertext(title)]]")
	if(custom_name)
		lines += "\t\[CUSTOM_NAME:[custom_name]]"
	var/list/specs = world_param_specs()
	var/list/by_token = list()
	for(var/id in specs)
		var/token = specs[id][6]
		if(token)
			LAZYINITLIST(by_token[token])
			by_token[token] += id
	for(var/token in by_token)
		if(token == "SEED" && !values["seed"])
			continue
		var/list/numbers = list()
		if(token == "POLE")
			numbers += list("NONE", "NORTH", "SOUTH", "NORTH_AND_SOUTH", "NORTH_AND_OR_SOUTH")[values["pole"] + 1]
		else if(token == "EVIL_SQ_COUNTS")
			numbers += list(0, 0, values["evil_tiles"])
		else
			for(var/id in by_token[token])
				numbers += values[id]
			if(token == "RIVER_MINS")
				numbers += values["river_min"]
			else if(findtext(token, "REGION_COUNTS"))
				numbers += list(0, 0)
		lines += "\t\[[token]:[jointext(numbers, ":")]]"
	return jointext(lines, "\n")

// ---- presets ----------------------------------------------------------------

/// The presets every host has: a region and an island of each size.
/proc/world_builtin_presets()
	var/static/list/presets
	if(!presets)
		presets = list()
		var/list/sizes = list("Pocket" = 17, "Smaller" = 33, "Small" = 65, "Medium" = 129, "Large" = 257)
		for(var/size_name in sizes)
			for(var/shape in list("region", "island"))
				var/datum/world_params/params = new(sizes[size_name])
				params.title = "[size_name] [shape]"
				if(shape == "island")
					params.set_value("complete_ocean", 4)
					params.set_value("partial_ocean", 0)
				presets[params.title] = params
	return presets

/proc/world_preset_path(name)
	return "[WORLD_PRESET_FOLDER][ckey(name)].json"

/// The host's own presets: name = settings.
/proc/world_saved_presets()
	. = list()
	for(var/file in flist(WORLD_PRESET_FOLDER))
		if(copytext(file, -5) != ".json")
			continue
		var/list/data = safe_json_decode(file2text("[WORLD_PRESET_FOLDER][file]"))
		var/datum/world_params/params = new
		if(!params.from_list(data))
			.[params.title] = params

/// A preset by name, the host's own first, as a copy to work on. Null when there is none.
/proc/world_preset(name)
	RETURN_TYPE(/datum/world_params)
	var/datum/world_params/found = world_saved_presets()[name] || world_builtin_presets()[name]
	return found?.copy()

/// Keeps settings as a preset. Returns null, or why not.
/proc/world_preset_save(name, datum/world_params/params)
	name = fortress_clean_name(name)
	if(!name || !ckey(name))
		return "That name can't be used."
	if(name in world_builtin_presets())
		return "[name] is a built-in preset. Pick another name."
	var/list/saved = world_saved_presets()
	var/path = world_preset_path(name)
	if(!fexists(path) && length(saved) >= WORLD_PRESET_LIMIT)
		return "You can keep at most [WORLD_PRESET_LIMIT] presets. Delete one first."
	params.title = name
	var/text = json_encode(params.to_list())
	rustg_file_write(text, path)
	return file2text(path) == text ? null : "The preset could not be saved."

/proc/world_preset_delete(name)
	if(!(name in world_saved_presets()))
		return FALSE
	fdel(world_preset_path(name))
	return TRUE

#undef WORLD_PRESET_FOLDER
#undef WORLD_PRESET_LIMIT
#undef WORLD_PASTE_LIMIT
