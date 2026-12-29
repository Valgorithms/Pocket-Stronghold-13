// The Fortress Mode world: one generated world per lobby, shared by every party, so
// neighbours, towers and other fortresses sit on the same map (as in Dwarf Fortress:
// many forts, one world).
//
// A grid of region tiles, each with elevation, rainfall, temperature, drainage,
// volcanism, savagery and evil (0 to 100), a biome, trees, rivers and lakes. On top of
// the terrain: civilizations (dwarves, humans, elves, goblins, kobolds) with their sites,
// and necromancer towers. Embarking on a tile turns it into the fortress's site
// (tile_site), which the fortress map generator reads from cfg/fortress.json.
//
// The lobby generates the world once (in steps, so the server keeps running) and keeps
// it in data/world/current.json until the host starts a new one from the World Designer
// (world_designer.dm). Generation follows DF's order in a smaller form: the land
// (world_terrain.dm), civilizations and sites, beasts, then the years of history before
// play (world_history.dm), all from the host's settings (world_params.dm). A seed that
// misses one of the settings' least numbers is rejected and the next seed tried.
//
// The option names follow DF's world generation screen; the definitions are our own.

#define WORLD_FILE "data/world/current.json"
#define WORLD_FORMAT 1

GLOBAL_DATUM(fortress_world, /datum/fortress_world)
GLOBAL_VAR_INIT(fortress_world_generating, FALSE)
/// The world being generated right now, so windows can show its stage.
GLOBAL_DATUM(fortress_world_in_making, /datum/fortress_world)

/// The lobby's world: loaded from disk on first use, or null until one is generated.
/proc/fortress_world()
	RETURN_TYPE(/datum/fortress_world)
	if(!GLOB.fortress_world && fexists(WORLD_FILE))
		var/datum/fortress_world/loaded = new
		var/list/decoded
		try
			decoded = json_decode(file2text(WORLD_FILE))
		catch
			decoded = null
		var/error = loaded.from_list(decoded)
		if(error)
			log_world("ERROR: [WORLD_FILE]: [error]. A new world will be generated.")
		else
			GLOB.fortress_world = loaded
	return GLOB.fortress_world

/// Starts generating the lobby's world when it has none. Returns at once.
/proc/fortress_world_ensure()
	if(GLOB.fortress_world_generating || fortress_world())
		return
	GLOB.fortress_world_generating = TRUE
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(fortress_world_generate_now))

/// Keeps a copy of the current world in data/world/archive/, before another takes its place.
/proc/fortress_world_archive()
	var/datum/fortress_world/current = fortress_world()
	current?.save("data/world/archive/[current.seed]-[time2text(world.realtime, "YYYYMMDDhhmmss")].json")

/// Makes a world from settings without putting it in play. Returns it, or null when
/// every seed was rejected. report gets a line for each rejected seed.
/proc/fortress_world_make(datum/world_params/params, list/report)
	RETURN_TYPE(/datum/fortress_world)
	var/refusal = params.refusal()
	if(refusal)
		report?.Add("These settings can't make a world: [refusal].")
		return null
	var/seed = params.get_value("seed") || rand(1, 999999)
	for(var/attempt in 1 to params.get_value("max_tries"))
		var/datum/fortress_world/candidate = new
		GLOB.fortress_world_in_making = candidate
		var/rejected = candidate.generate(params, seed)
		GLOB.fortress_world_in_making = null
		if(!rejected)
			return candidate
		report?.Add("Seed [seed]: [rejected].")
		seed = seed % 999999 + 1
	return null

/// Puts a made world in play: the one before it is archived, and new embarks go here.
/proc/fortress_world_install(datum/fortress_world/made)
	if(!made.save())
		return FALSE
	GLOB.fortress_world = made
	log_world("World generation: [made.name], [made.width]x[made.height], seed [made.seed], [length(made.civs)] civilizations, [length(made.sites)] sites, [made.history_years] years.")
	if(fortress_lobby())
		to_chat(world, span_boldnotice("The world of [html_encode(made.name)] has been made. Parties may now embark."))
	return TRUE

/proc/fortress_world_generate_now(datum/world_params/params)
	GLOB.fortress_world_generating = TRUE
	if(!params)
		params = new
	var/list/report = list()
	var/datum/fortress_world/generated = fortress_world_make(params, report)
	GLOB.fortress_world_generating = FALSE
	for(var/line in report)
		log_world("World generation: [line]")
	if(!generated)
		log_world("ERROR: World generation gave up.")
		return null
	fortress_world_install(generated)
	return generated

/datum/fortress_world
	var/name
	var/seed
	/// Tells two worlds made from one seed with different settings apart; null in older worlds.
	var/stamp
	var/width
	var/height
	var/created
	/// Per tile, row by row: numbers 0 to 100.
	var/list/elevation
	var/list/rainfall
	var/list/temperature
	var/list/drainage
	var/list/volcanism
	var/list/savagery
	var/list/evil
	var/list/trees
	/// Per tile: "ocean", "mountain", "glacier", "tundra", "desert", "marsh",
	/// "forest", "grassland" or "hills".
	var/list/biome
	/// Per tile: 0 none, 1 brook, 2 river, 3 major river.
	var/list/river
	/// Per tile: TRUE for a lake.
	var/list/lake
	/// Each: list("id", "race", "name", "capital" = tile index, "population", "at_war" = TRUE/FALSE)
	var/list/civs = list()
	/// Place names already given out while the world is made.
	var/list/names_used = list()
	/// Each: list("type", "name", "civ" (id or null), "tile")
	var/list/sites = list()
	/// tile index = site number, for tiles that hold a site
	var/list/site_at = list()
	var/sea_level
	var/mountain_level
	/// Per tile: tiles to the nearest site of an enemy (a civilization at war, or a
	/// necromancer tower). Worked out on first use, not saved.
	var/list/enemy_distance

/// TRUE when a fortress was founded in this very world.
/datum/fortress_world/proc/holds(datum/fortress_record/record)
	return record.world_seed == seed && record.world_stamp == stamp

/datum/fortress_world/proc/tile(x, y)
	return (y - 1) * width + x

/datum/fortress_world/proc/valid(x, y)
	return x >= 1 && y >= 1 && x <= width && y <= height

/// Returns null, or why the seed was rejected.
/datum/fortress_world/proc/generate(datum/world_params/params, world_seed)
	seed = world_seed
	width = params.get_value("width")
	height = params.get_value("height")
	created = time2text(world.realtime, "YYYY-MM-DD hh:mm")
	params_used = params.to_list()
	stamp = copytext(md5("[seed]-[json_encode(params_used["values"])]"), 1, 9)
	seed_rolls(seed)
	var/rejected = make_terrain(params)
	if(rejected)
		return rejected
	stage = "Placing civilizations"
	rejected = place_civilizations(params)
	if(rejected)
		return rejected
	place_megabeasts(params.get_value("megabeasts"))
	run_history(params.get_value("end_year"))
	name = params.custom_name || world_name()
	return null

/// Priority order by elevation (bucketed), each tile sends its rain to its lowest
/// neighbour. A tile with no lower neighbour and enough water becomes a lake.
/datum/fortress_world/proc/build_rivers()
	var/count = width * height
	var/list/flow = new /list(count)
	river = new /list(count)
	lake = new /list(count)
	var/list/buckets = new /list(101)
	for(var/b in 1 to 101)
		buckets[b] = list()
	for(var/i in 1 to count)
		flow[i] = rainfall[i] / 100
		river[i] = 0
		lake[i] = FALSE
		if(i % 4096 == 0)
			CHECK_TICK
		var/list/bucket = buckets[clamp(round(elevation[i]), 0, 100) + 1]
		bucket += i
	var/list/runs_to = new /list(count)
	for(var/b in 101 to 1 step -1)
		for(var/i in buckets[b])
			if(elevation[i] < sea_level)
				continue
			var/target = downhill(i)
			runs_to[i] = target
			if(target)
				flow[target] += flow[i]
			else if(flow[i] >= 3 * max(width / 33, 1))
				lake[i] = TRUE
		CHECK_TICK
	// Rivers by how much water passes through, scaled to the world's size.
	var/scale = max(width, height) / 33
	for(var/i in 1 to count)
		if(elevation[i] < sea_level || lake[i])
			continue
		var/f = flow[i] / max(scale, 0.5)
		river[i] = f >= 25 ? 3 : (f >= 8 ? 2 : (f >= 2.5 ? 1 : 0))
	// A river head is a river tile no other river runs into.
	var/list/fed = list()
	fed.len = count
	for(var/i in 1 to count)
		if(river[i] && runs_to[i])
			fed[runs_to[i]] = TRUE
	river_heads = 0
	for(var/i in 1 to count)
		if(river[i] && !fed[i])
			river_heads++

/// Places civilizations and their sites. Returns null, or why the world was rejected.
/datum/fortress_world/proc/place_civilizations(datum/world_params/params)
	civs = list()
	sites = list()
	site_at = list()
	var/count = params.get_value("civs")
	var/cap = params.get_value("site_cap")
	var/people = params.get_value("population") / count
	var/list/allowed = list()
	for(var/race in list("dwarf", "human", "elf", "goblin", "kobold"))
		if(params.get_value("race_[race]"))
			allowed += race
	// One of each of the first four, then the rest by chance.
	var/list/races = allowed - "kobold"
	if(!length(races))
		races = allowed.Copy()
	if(length(races) > count)
		races.Cut(count + 1)
	while(length(races) < count)
		races += roll_pick(allowed)
	var/list/taken = list()
	var/next_id = 1
	for(var/race in races)
		var/capital = find_home(race, taken)
		if(!capital)
			continue
		var/list/civ = list("id" = next_id++, "race" = race, "name" = new_civ_name(race), "capital" = capital,
			"population" = max(round(people * (0.4 + roll_unit() * 1.2)), 20), "at_war" = (race == "goblin"))
		civs += list(civ)
		add_site(capital, home_type(race, TRUE), civ["id"])
		taken["[capital]"] = TRUE
		CHECK_TICK
	if(params.get_value("dwarf_required") && !civ_of_race("dwarf"))
		return "no mountain for a dwarf civilization"
	if(!length(civs))
		return "no land for any civilization"
	// Towns around each capital until the site cap.
	var/towns = max(0, round((cap - length(sites)) / max(length(civs), 1)))
	towns = min(towns, 6 + round(width / 16))
	// A young world has few settlements yet.
	towns = round(towns * min(0.3 + params.get_value("end_year") / 140, 1))
	for(var/list/civ in civs)
		var/home = civ["capital"]
		var/hx = (home - 1) % width + 1
		var/hy = round((home - 1) / width) + 1
		for(var/n in 1 to towns)
			if(length(sites) >= cap)
				break
			var/spread = 2 + round(width / 10)
			var/x = clamp(hx + roll_number(-spread, spread), 1, width)
			var/y = clamp(hy + roll_number(-spread, spread), 1, height)
			var/i = tile(x, y)
			if(taken["[i]"] || !suits(civ["race"], i, FALSE))
				continue
			taken["[i]"] = TRUE
			add_site(i, home_type(civ["race"], FALSE), civ["id"])
		CHECK_TICK
	// Necromancer towers in the most sinister places.
	for(var/n in 1 to params.get_value("towers"))
		var/best = 0
		for(var/try_n in 1 to 40)
			var/i = roll_number(1, width * height)
			if(biome[i] == "ocean" || taken["[i]"])
				continue
			if(!best || evil[i] > evil[best])
				best = i
		if(best)
			taken["[best]"] = TRUE
			add_site(best, "tower", null)
	return null

/datum/fortress_world/proc/civ_of_race(race)
	for(var/list/civ in civs)
		if(civ["race"] == race)
			return civ
	return null

/datum/fortress_world/proc/civ_by_id(id)
	for(var/list/civ in civs)
		if(civ["id"] == id)
			return civ
	return null

/datum/fortress_world/proc/suits(race, i, capital)
	var/kind = biome[i]
	switch(race)
		if("dwarf")
			return kind == "mountain" || (!capital && kind == "hills")
		if("human")
			return kind in list("grassland", "hills", "forest")
		if("elf")
			return kind == "forest"
		if("goblin")
			return kind != "ocean" && kind != "glacier" && (capital ? evil[i] >= 20 || kind == "mountain" : TRUE)
		if("kobold")
			return kind in list("hills", "forest", "mountain")
	return FALSE

/// A capital for a new civilization, away from the others. Null when none fits.
/datum/fortress_world/proc/find_home(race, list/taken)
	var/best = 0
	var/best_gap = -1
	for(var/try_n in 1 to 200)
		var/i = roll_number(1, width * height)
		if(taken["[i]"] || !suits(race, i, TRUE))
			continue
		var/gap = nearest_site_distance(i)
		if(gap > best_gap)
			best = i
			best_gap = gap
	return best

/datum/fortress_world/proc/home_type(race, capital)
	switch(race)
		if("dwarf")
			return capital ? "mountain hall" : "hillocks"
		if("human")
			return capital ? "town" : "hamlet"
		if("elf")
			return "forest retreat"
		if("goblin")
			return "dark fortress"
		if("kobold")
			return "cave"
	return "camp"

/datum/fortress_world/proc/add_site(i, type, civ_id)
	var/list/site = list("type" = type, "name" = site_name(), "civ" = civ_id, "tile" = i)
	sites += list(site)
	site_at["[i]"] = length(sites)

/// The home civilization of a fortress at (x, y): the dwarf civilization with the
/// nearest settlement. Returns the "home" block a fortress slot reads, or null.
/datum/fortress_world/proc/home_for(x, y)
	var/list/best_civ
	var/list/best_site
	var/best_distance
	for(var/list/site in sites)
		var/list/civ = civ_by_id(site["civ"])
		if(!civ || civ["race"] != "dwarf")
			continue
		var/i = site["tile"]
		var/distance = max(abs((i - 1) % width + 1 - x), abs(round((i - 1) / width) + 1 - y))
		if(isnull(best_distance) || distance < best_distance)
			best_distance = distance
			best_site = site
			best_civ = civ
	if(!best_civ)
		return null
	var/settlements = 0
	var/capital_name
	for(var/list/site in sites)
		if(site["civ"] == best_civ["id"])
			settlements++
			if(site["tile"] == best_civ["capital"])
				capital_name = site["name"]
	var/at_war = FALSE
	for(var/list/civ in civs)
		if(civ["at_war"] && civ["id"] != best_civ["id"])
			at_war = TRUE
	return list(
		"name" = best_civ["name"],
		"population" = best_civ["population"],
		"settlements" = settlements,
		"capital" = capital_name || best_site["name"],
		"nearest" = best_site["name"],
		"distance" = best_distance,
		"at_war" = at_war)

/// Hostile sites within range regions of (x, y), nearest first, at most limit: what a
/// fortress slot reads as "neighbours" to send raids and sieges. Kobolds are at war with
/// nobody but steal from everybody: the nearest of them is always among the neighbours.
/datum/fortress_world/proc/hostile_neighbours(x, y, range = 12, limit = 6)
	RETURN_TYPE(/list)
	var/list/found = list()
	for(var/list/site in sites)
		var/list/civ = site["civ"] ? civ_by_id(site["civ"]) : null
		if(!is_enemy_site(site) && civ?["race"] != "kobold")
			continue
		var/i = site["tile"]
		var/distance = max(abs((i - 1) % width + 1 - x), abs(round((i - 1) / width) + 1 - y))
		if(distance > range)
			continue
		var/race = civ ? civ["race"] : (site["type"] == "lair" ? "megabeast" : "necromancer")
		var/list/entry = list("name" = site["name"], "type" = site["type"],
			"race" = race, "civ" = civ ? civ["name"] : null, "distance" = distance)
		if(site["type"] == "lair")
			entry["beast"] = site["beast"]
			entry["kind"] = site["kind"]
		var/at = 1
		for(var/list/other in found)
			if(other["distance"] > distance)
				break
			at++
		found.Insert(at, list(entry))
	if(length(found) > limit)
		var/list/thieves
		for(var/list/entry in found)
			if(entry["race"] == "kobold")
				thieves = entry
				break
		found.Cut(limit + 1)
		if(thieves && !(thieves in found))
			found += list(thieves)
	return found

/// Peaceful civilizations other than the home one with a settlement within range
/// regions of (x, y), nearest first, at most limit: what a fortress slot reads as
/// "traders" for other races' caravans (foreign_trade.dm).
/datum/fortress_world/proc/trade_partners(x, y, home_name, range = 24, limit = 4)
	RETURN_TYPE(/list)
	var/list/found = list()
	for(var/list/civ in civs)
		if(civ["at_war"] || civ["name"] == home_name || !(civ["race"] in list("dwarf", "human", "elf")))
			continue
		var/list/best_site
		var/best_distance
		for(var/list/site in sites)
			if(site["civ"] != civ["id"])
				continue
			var/i = site["tile"]
			var/distance = max(abs((i - 1) % width + 1 - x), abs(round((i - 1) / width) + 1 - y))
			if(isnull(best_distance) || distance < best_distance)
				best_distance = distance
				best_site = site
		if(!best_site || best_distance > range)
			continue
		var/list/entry = list("civ" = civ["name"], "race" = civ["race"], "nearest" = best_site["name"], "distance" = best_distance, "population" = civ["population"])
		var/at = 1
		for(var/list/other in found)
			if(other["distance"] > best_distance)
				break
			at++
		found.Insert(at, list(entry))
	if(length(found) > limit)
		found.Cut(limit + 1)
	return found

/datum/fortress_world/proc/nearest_site_distance(i)
	var/x = (i - 1) % width + 1
	var/y = round((i - 1) / width) + 1
	var/nearest = width + height
	for(var/list/site in sites)
		var/s = site["tile"]
		var/d = max(abs((s - 1) % width + 1 - x), abs(round((s - 1) / width) + 1 - y))
		nearest = min(nearest, d)
	return nearest

/// The nearest site of a civilization at war, and how far it is, or null.
/datum/fortress_world/proc/nearest_enemy(i)
	var/x = (i - 1) % width + 1
	var/y = round((i - 1) / width) + 1
	var/list/best
	var/best_d = INFINITY
	for(var/list/site in sites)
		if(!is_enemy_site(site))
			continue
		var/s = site["tile"]
		var/d = max(abs((s - 1) % width + 1 - x), abs(round((s - 1) / width) + 1 - y))
		if(d < best_d)
			best = site
			best_d = d
	return best ? list(best, best_d) : null

/datum/fortress_world/proc/is_enemy_site(list/site)
	if(site["held_by"])
		return FALSE // a fortress conquered it (site_changes.dm)
	var/list/civ = site["civ"] ? civ_by_id(site["civ"]) : null
	if(civ)
		return civ["at_war"]
	return site["type"] == "tower" || (site["type"] == "lair" && !site["slain"])

/// Fills enemy_distance: a breadth-first spread from every enemy site, which on a
/// grid with diagonal steps gives the same count of tiles as nearest_enemy.
/datum/fortress_world/proc/enemy_distances()
	RETURN_TYPE(/list)
	if(enemy_distance)
		return enemy_distance
	var/count = width * height
	var/list/distance = new /list(count)
	var/list/frontier = list()
	for(var/list/site in sites)
		if(is_enemy_site(site) && isnull(distance[site["tile"]]))
			distance[site["tile"]] = 0
			frontier += site["tile"]
	var/step = 0
	while(length(frontier))
		step++
		var/list/next = list()
		for(var/i in frontier)
			var/x = (i - 1) % width + 1
			var/y = round((i - 1) / width) + 1
			for(var/dy in -1 to 1)
				for(var/dx in -1 to 1)
					if(!valid(x + dx, y + dy))
						continue
					var/n = tile(x + dx, y + dy)
					if(isnull(distance[n]))
						distance[n] = step
						next += n
		frontier = next
	for(var/i in 1 to count)
		if(isnull(distance[i]))
			distance[i] = width + height // no enemies at all
	enemy_distance = distance
	return distance

/// The fortress site settings for embarking on a tile (cfg/fortress.json's format).
/datum/fortress_world/proc/tile_site(x, y)
	var/i = tile(x, y)
	var/high_neighbours = 0
	for(var/dy in -1 to 1)
		for(var/dx in -1 to 1)
			if((dx || dy) && valid(x + dx, y + dy) && biome[tile(x + dx, y + dy)] == "mountain")
				high_neighbours++
	var/relief = clamp(round((elevation[i] - sea_level) / max(mountain_level - sea_level, 1) * 70 + high_neighbours * 4), 0, 100)
	var/list/rivers = list("none", "brook", "river", "major")
	var/near_lake = lake[i]
	for(var/dy in -1 to 1)
		for(var/dx in -1 to 1)
			if(valid(x + dx, y + dy) && lake[tile(x + dx, y + dy)])
				near_lake = TRUE
	. = list(
		"seed" = text2num(copytext(md5("[seed]-[x]-[y]"), 1, 6), 16) % 999999 + 1,
		"relief" = relief,
		"trees" = trees[i],
		"river" = rivers[river[i] + 1],
		"lakes" = near_lake ? TRUE : FALSE,
		"temperature" = temperature[i],
		"rainfall" = rainfall[i],
		"evil" = evil[i],
		"savagery" = savagery[i])
	. += evil_site(i)
	if(params_used)
		. += underground_site(x, y)

/// The settings that reach under a fortress, for the site on a tile.
/// Ranges give each tile a value of its own. Worlds from before the World Designer have none.
/datum/fortress_world/proc/underground_site(x, y)
	var/datum/world_params/params = new
	if(params.from_list(params_used))
		return list()
	. = list(
		"cavern_layers" = params.get_value("cavern_layers"),
		"magma" = params.get_value("magma"),
		"minerals" = params.get_value("mineral_scarcity"),
		"volcano" = (tile(x, y) in volcanoes) ? TRUE : FALSE)
	for(var/part in list("cavern_open", "cavern_passage", "cavern_water"))
		var/low = params.get_value("[part]_min")
		var/high = params.get_value("[part]_max")
		.[part] = low + text2num(copytext(md5("[seed]-[x]-[y]-[part]"), 1, 5), 16) % (high - low + 1)

/// What a party may spend on its first wagon in this world.
/datum/fortress_world/proc/embark_points()
	if(!params_used || !islist(params_used["values"]) || !isnum(params_used["values"]["embark_points"]))
		return EMBARK_POINTS
	return params_used["values"]["embark_points"]

/// Can a fortress be founded here? Returns null, or why not.
/datum/fortress_world/proc/embark_refusal(x, y, list/occupied)
	if(!valid(x, y))
		return "That place is off the map."
	var/i = tile(x, y)
	if(biome[i] == "ocean")
		return "That is open sea."
	if(lake[i])
		return "That is a lake."
	if(site_at["[i]"])
		var/list/site = sites[site_at["[i]"]]
		return "[site["name"]], [site_type_text(site["type"])], stands there."
	if(occupied && occupied["[i]"])
		return "Another fortress stands there."
	return null

/// A one-line description of a tile for lists and the site panel.
/datum/fortress_world/proc/describe(x, y)
	var/i = tile(x, y)
	var/list/parts = list(biome[i])
	parts += list("", "brook", "river", "major river")[river[i] + 1]
	if(trees[i] >= 60)
		parts += "heavily wooded"
	else if(trees[i] >= 30)
		parts += "wooded"
	if(temperature[i] < 15)
		parts += "freezing"
	if(savagery[i] >= 66)
		parts += "savage"
	else if(savagery[i] <= 20)
		parts += "calm"
	if(evil[i] >= EVIL_LAND)
		parts += "sinister"
	if(i in volcanoes)
		parts += "a volcano"
	var/list/enemy = nearest_enemy(i)
	if(enemy)
		var/list/site = enemy[1]
		parts += "[enemy[2]] tiles from [site["name"]]"
	var/list/kept = list()
	for(var/part in parts)
		if(part)
			kept += part
	return jointext(kept, ", ")

/// Tiles that fit what a party asked for, best first (DF's Find Desired Location).
/// wants: any of "river", "wooded", "mountain", "calm", "far_from_enemies", "warm".
/datum/fortress_world/proc/find_sites(list/wants, list/occupied, limit = 12)
	var/list/scored = list()
	var/count = width * height
	var/list/distance = ("far_from_enemies" in wants) ? enemy_distances() : null
	for(var/i in 1 to count)
		var/x = (i - 1) % width + 1
		var/y = round((i - 1) / width) + 1
		if(embark_refusal(x, y, occupied) || evil[i] >= EVIL_LAND) // nobody is sent to evil land unasked
			continue
		var/score = rand(0, 5)
		if("river" in wants)
			if(!river[i])
				continue
			score += river[i] * 5
		if("wooded" in wants)
			if(trees[i] < 30)
				continue
			score += trees[i] / 5
		if("mountain" in wants)
			var/near = FALSE
			for(var/dy in -1 to 1)
				for(var/dx in -1 to 1)
					if(valid(x + dx, y + dy) && biome[tile(x + dx, y + dy)] == "mountain")
						near = TRUE
			if(!near)
				continue
			score += 10
		if("calm" in wants)
			if(savagery[i] > 33 || evil[i] > 33)
				continue
			score += 10 - savagery[i] / 10
		if("warm" in wants)
			if(temperature[i] < 40)
				continue
			score += temperature[i] / 10
		if(distance)
			if(distance[i] < width / 6)
				continue
			score += distance[i]
		scored += list(list(i, score))
		if(i % 512 == 0)
			CHECK_TICK
	sortTim(scored, GLOBAL_PROC_REF(cmp_world_site_score))
	var/list/best = list()
	for(var/list/entry in scored)
		best += entry[1]
		if(length(best) >= limit)
			break
	return best

/// A good place for whoever doesn't want to choose: a river, woods, mild land and no enemy near.
/// Asks for less where the world has no such place. Returns its index, or null when no place is free.
/datum/fortress_world/proc/easy_site(list/occupied)
	for(var/list/wants in list(
		list("river", "wooded", "calm", "warm", "far_from_enemies"),
		list("river", "wooded", "calm", "far_from_enemies"),
		list("river", "wooded", "calm"),
		list("river", "wooded"),
		list("river"),
		list()))
		var/list/best = find_sites(wants, occupied, 1)
		if(length(best))
			return best[1]
	return null

/proc/cmp_world_site_score(list/a, list/b)
	return b[2] - a[2]

// Names, from our own syllables.
/datum/fortress_world/proc/syllables(list/parts, count)
	var/text = ""
	for(var/n in 1 to count)
		text += roll_pick(parts)
	return capitalize(text)

/datum/fortress_world/proc/world_name()
	return "[syllables(list("ur", "dra", "kel", "mor", "ast", "bel", "un", "gor", "thal", "ves"), 2)] [roll_pick(list("Reach", "Expanse", "Deep", "Wilds", "Marches", "Lands"))]"

/// A name no other civilization of this world has.
/datum/fortress_world/proc/new_civ_name(race)
	for(var/attempt in 1 to 12)
		. = civ_name(race)
		if(!civ_by_name(.))
			return
	return "[.] of [syllables(list("ur", "dra", "kel", "mor", "ast", "bel", "un", "gor"), 2)]"

/datum/fortress_world/proc/civ_name(race)
	switch(race)
		if("dwarf")
			return "The [roll_pick(list("Iron", "Granite", "Deep", "Hammer", "Anvil", "Silver", "Stone"))] [roll_pick(list("Halls", "Clans", "Kin", "Brotherhood", "Hold"))]"
		if("human")
			return "The [roll_pick(list("River", "Golden", "High", "Free", "Green", "Northern"))] [roll_pick(list("Kingdom", "Realm", "League", "Crown"))]"
		if("elf")
			return "The [roll_pick(list("Leaf", "Dawn", "Willow", "Star", "Moss"))] [roll_pick(list("Court", "Circle", "Grove"))]"
		if("goblin")
			return "The [roll_pick(list("Black", "Ash", "Blood", "Screaming", "Gnawing"))] [roll_pick(list("Horde", "Pits", "Tyranny", "Host"))]"
		if("kobold")
			return "The [roll_pick(list("Sneaking", "Mud", "Rat", "Twitching"))] [roll_pick(list("Burrows", "Tribe", "Nest"))]"
	return "The Wanderers"

/// A name no other place in this world has, as long as there are names left.
/datum/fortress_world/proc/site_name()
	var/static/list/starts = list("Cragg", "Dun", "Ash", "Holl", "Mire", "Thorn", "Stav", "Gil", "Brae", "Oak", "Kar", "Vel",
		"Fen", "Rook", "Amber", "Grim", "Wind", "Salt", "Birch", "Tal", "Mor", "Eld", "Stone", "Raven")
	var/static/list/ends = list("mouth", "ford", "hold", "barrow", "spire", "dell", "mere", "gate", "fall", "wick", "deep", "rest",
		"march", "reach", "well", "crest", "moor", "haven", "bridge", "stead")
	for(var/attempt in 1 to 10)
		. = "[roll_pick(starts)][roll_pick(ends)]"
		if(attempt > 5)
			. = "[roll_pick(list("New", "Old", "Upper", "Lower", "Far"))] [.]"
		if(!names_used[.])
			break
	names_used[.] = TRUE

/// A site type as it reads in a sentence: "a town", "the hillocks".
/proc/site_type_text(type)
	return type == "hillocks" ? "the hillocks" : "a [type]"

// Saving and loading.
/datum/fortress_world/proc/to_list()
	return list(
		"format" = WORLD_FORMAT,
		"name" = name, "seed" = seed, "width" = width, "height" = height, "created" = created,
		"sea_level" = sea_level, "mountain_level" = mountain_level,
		"elevation" = elevation, "rainfall" = rainfall, "temperature" = temperature, "drainage" = drainage,
		"volcanism" = volcanism, "savagery" = savagery, "evil" = evil, "trees" = trees,
		"biome" = biome, "river" = river, "lake" = lake,
		"civs" = civs, "sites" = sites, "economy" = economy_to_list(),
		"stamp" = stamp, "params" = params_used, "volcanoes" = volcanoes, "history_years" = history_years, "history" = history, "retired" = retired)

/datum/fortress_world/proc/from_list(list/data)
	if(!islist(data) || data["format"] != WORLD_FORMAT)
		return "not a world of this format"
	width = data["width"]
	height = data["height"]
	if(!isnum(width) || !isnum(height) || width < 8 || height < 8 || width > 257 || height > 257)
		return "bad size"
	var/count = width * height
	for(var/key in list("elevation", "rainfall", "temperature", "drainage", "volcanism", "savagery", "evil", "trees", "biome", "river", "lake"))
		if(!islist(data[key]) || length(data[key]) != count)
			return "[key] does not cover the map"
		vars[key] = data[key]
	if(!islist(data["civs"]) || !islist(data["sites"]))
		return "civilizations or sites missing"
	name = data["name"]
	seed = data["seed"]
	created = data["created"]
	sea_level = data["sea_level"]
	mountain_level = data["mountain_level"]
	civs = data["civs"]
	sites = data["sites"]
	site_at = list()
	for(var/n in 1 to length(sites))
		var/list/site = sites[n]
		site_at["[site["tile"]]"] = n
	stamp = istext(data["stamp"]) ? data["stamp"] : null
	params_used = islist(data["params"]) ? data["params"] : null
	volcanoes = islist(data["volcanoes"]) ? data["volcanoes"] : list()
	history_years = isnum(data["history_years"]) ? data["history_years"] : 0
	history = islist(data["history"]) ? data["history"] : list()
	retired = islist(data["retired"]) ? data["retired"] : list()
	seed_rolls(rand(1, 999999)) // only names suggested to players from here on
	economy_from_list(data["economy"])
	return null

/datum/fortress_world/proc/save(path = WORLD_FILE)
	var/text = json_encode(to_list())
	rustg_file_write(text, "[path].tmp")
	if(file2text("[path].tmp") != text)
		log_world("ERROR: could not write [path].tmp")
		return FALSE
	rustg_file_write(text, path)
	fdel("[path].tmp")
	return file2text(path) == text

#undef WORLD_FILE
#undef WORLD_FORMAT
