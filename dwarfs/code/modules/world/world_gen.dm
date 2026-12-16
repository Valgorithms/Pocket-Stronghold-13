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
// it in data/world/current.json until the host starts a new one. Generation follows
// DF's order in a smaller form: fields, poles and peaks, temperature, rivers and lakes,
// biomes, then civilizations and sites. A seed that gives no place for a dwarf
// civilization is rejected and the next seed tried.
//
// The option names follow DF's world generation screen; the definitions are our own.

#define WORLD_FILE "data/world/current.json"
#define WORLD_FORMAT 1
#define WORLD_MAX_TRIES 8

GLOBAL_DATUM(fortress_world, /datum/fortress_world)
GLOBAL_VAR_INIT(fortress_world_generating, FALSE)

/// The lobby's world: loaded from disk on first use, or null until one is generated.
/proc/fortress_world()
	RETURN_TYPE(/datum/fortress_world)
	if(!GLOB.fortress_world && fexists(WORLD_FILE))
		var/datum/fortress_world/loaded = new
		var/error = loaded.from_list(json_decode(file2text(WORLD_FILE)))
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

/// Moves the current world to data/world/archive/ and forgets it.
/proc/fortress_world_archive()
	var/datum/fortress_world/current = fortress_world()
	if(current)
		current.save("data/world/archive/[current.seed]-[time2text(world.realtime, "YYYYMMDDhhmmss")].json")
	fdel(WORLD_FILE)
	GLOB.fortress_world = null

/proc/fortress_world_generate_now(datum/world_params/params)
	GLOB.fortress_world_generating = TRUE
	if(!params)
		params = new
	var/started = REALTIMEOFDAY
	var/datum/fortress_world/generated
	var/seed = params.seed || rand(1, 999999)
	for(var/attempt in 1 to WORLD_MAX_TRIES)
		var/datum/fortress_world/candidate = new
		var/rejected = candidate.generate(params, seed)
		if(!rejected)
			generated = candidate
			break
		log_world("World generation: seed [seed] rejected ([rejected]); trying the next one.")
		seed = seed % 999999 + 1
	if(!generated)
		GLOB.fortress_world_generating = FALSE
		log_world("ERROR: World generation gave up after [WORLD_MAX_TRIES] seeds.")
		return null
	generated.save()
	GLOB.fortress_world = generated
	GLOB.fortress_world_generating = FALSE
	log_world("World generation: [generated.name], [generated.width]x[generated.height], seed [generated.seed], [length(generated.civs)] civilizations, [length(generated.sites)] sites, [DisplayTimeText(REALTIMEOFDAY - started)].")
	if(fortress_lobby())
		to_chat(world, span_boldnotice("The world of [generated.name] has been made. Parties may now embark."))
	return generated

/// What the host chose for the next world (DF's basic options). Every value has DF's
/// default for its world size.
/datum/world_params
	/// Region tiles on each side: 17, 33, 65, 129 (DF's default, Medium) or 257.
	var/size = 129
	/// 0 picks a seed at random.
	var/seed = 0
	/// 1 very low to 5 very high.
	var/civilizations = 3
	var/sites = 3
	var/savagery = 3
	var/minerals = 5

/// Civilizations at "medium" for each world size, as DF counts them.
/datum/world_params/proc/civ_count()
	var/list/medium = list("17" = 5, "33" = 9, "65" = 14, "129" = 24, "257" = 40)
	var/base = medium["[size]"] || 14
	return max(3, round(base * list(0.4, 0.7, 1, 1.4, 2)[clamp(civilizations, 1, 5)]))

/datum/world_params/proc/site_cap()
	var/list/medium = list("17" = 18, "33" = 68, "65" = 264, "129" = 1040, "257" = 1500)
	var/base = medium["[size]"] || 264
	return max(8, round(base * list(0.25, 0.5, 1, 1.5, 2)[clamp(sites, 1, 5)]))

/datum/fortress_world
	var/name
	var/seed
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
	/// Each: list("type", "name", "civ" (id or null), "tile")
	var/list/sites = list()
	/// tile index = site number, for tiles that hold a site
	var/list/site_at = list()
	var/sea_level
	var/mountain_level
	/// Per tile: tiles to the nearest site of an enemy (a civilization at war, or a
	/// necromancer tower). Worked out on first use, not saved.
	var/list/enemy_distance

/datum/fortress_world/proc/tile(x, y)
	return (y - 1) * width + x

/datum/fortress_world/proc/valid(x, y)
	return x >= 1 && y >= 1 && x <= width && y <= height

/// A field of noise scaled to 0..100.
/datum/fortress_world/proc/field(sub, frequency, octaves = 5)
	var/list/raw = fbm(width, height, (seed * 31 + sub) % 2000000 + 1, frequency, octaves)
	var/count = width * height
	var/list/values = new /list(count)
	var/low = INFINITY
	var/high = -INFINITY
	for(var/i in 1 to count)
		var/v = text2num(raw[i])
		values[i] = v
		low = min(low, v)
		high = max(high, v)
	var/span = max(high - low, 0.0001)
	for(var/i in 1 to count)
		values[i] = (values[i] - low) * 100 / span
	return values

/// Returns null, or why the seed was rejected.
/datum/fortress_world/proc/generate(datum/world_params/params, world_seed)
	seed = world_seed
	width = params.size
	height = params.size
	created = time2text(world.realtime, "YYYY-MM-DD hh:mm")
	var/count = width * height
	var/frequency = 3 / width // about three highs and lows across any world

	// 1. Basic fields.
	elevation = field(1, frequency, 6)
	rainfall = field(2, frequency * 1.3, 4)
	drainage = field(3, frequency * 1.6, 4)
	volcanism = field(4, frequency * 2, 3)
	savagery = field(5, frequency * 1.5, 3)
	evil = field(6, frequency * 1.2, 3)
	var/list/heat = field(7, frequency, 3)
	CHECK_TICK

	// 2. Ocean edges and peaks: the land falls away toward the edges.
	for(var/y in 1 to height)
		for(var/x in 1 to width)
			var/edge = min(x - 1, y - 1, width - x, height - y) / max(width / 2, 1)
			var/i = tile(x, y)
			if(edge < 0.18)
				elevation[i] = elevation[i] * (0.45 + edge * 3)
	sea_level = mapgen_quantile(elevation, 0.22)
	mountain_level = mapgen_quantile(elevation, 0.88)
	// Savagery and evil are mostly calm and benign, with rare extremes, as in DF.
	var/savage_scale = list(0.6, 0.8, 1, 1.2, 1.4)[clamp(params.savagery, 1, 5)]
	for(var/i in 1 to count)
		savagery[i] = clamp(round(savagery[i] * savage_scale), 0, 100)
		evil[i] = round(clamp((evil[i] - 30) * 1.4, 0, 100))
	CHECK_TICK

	// 3. Temperature: a pole on one side, colder up high.
	var/pole = seed % 3 // 0 north, 1 south, 2 both
	temperature = new /list(count)
	for(var/y in 1 to height)
		var/latitude
		switch(pole)
			if(0)
				latitude = (y - 1) / max(height - 1, 1)
			if(1)
				latitude = (height - y) / max(height - 1, 1)
			else
				latitude = 1 - abs((y - 1) / max(height - 1, 1) - 0.5) * 2
		for(var/x in 1 to width)
			var/i = tile(x, y)
			var/above_sea = max(elevation[i] - sea_level, 0)
			temperature[i] = round(clamp(latitude * 85 + heat[i] * 0.25 - above_sea * 0.45, 0, 100))
	CHECK_TICK

	// 4. Rivers and lakes: rain runs downhill and gathers.
	build_rivers()
	CHECK_TICK

	// 5. Biomes and trees.
	biome = new /list(count)
	trees = new /list(count)
	for(var/i in 1 to count)
		var/e = elevation[i]
		var/t = temperature[i]
		var/r = rainfall[i]
		var/kind
		if(e < sea_level)
			kind = "ocean"
		else if(e >= mountain_level)
			kind = "mountain"
		else if(t < 8)
			kind = "glacier"
		else if(t < 22)
			kind = "tundra"
		else if(r < 18 && t >= 45)
			kind = "desert"
		else if(drainage[i] < 22 && r >= 45)
			kind = "marsh"
		else if(r >= 55)
			kind = "forest"
		else if(e >= mountain_level - (mountain_level - sea_level) * 0.25)
			kind = "hills"
		else
			kind = "grassland"
		biome[i] = kind
		var/growth = 0
		switch(kind)
			if("forest")
				growth = 55 + r * 0.45
			if("grassland", "hills")
				growth = r * 0.45
			if("marsh")
				growth = r * 0.35
			if("tundra")
				growth = r * 0.15
		trees[i] = round(clamp(growth, 0, 100))
		rainfall[i] = round(r)
		drainage[i] = round(drainage[i])
		volcanism[i] = round(volcanism[i])
		elevation[i] = round(e)
	CHECK_TICK

	// 6. Civilizations and sites.
	var/rejected = place_civilizations(params)
	if(rejected)
		return rejected
	place_megabeasts()
	name = world_name()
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
		var/list/bucket = buckets[clamp(round(elevation[i]), 0, 100) + 1]
		bucket += i
	var/list/offsets = list(list(-1, 0), list(1, 0), list(0, -1), list(0, 1))
	for(var/b in 101 to 1 step -1)
		for(var/i in buckets[b])
			if(elevation[i] < sea_level)
				continue
			var/x = (i - 1) % width + 1
			var/y = round((i - 1) / width) + 1
			var/low = elevation[i]
			var/target = 0
			for(var/list/o in offsets)
				var/nx = x + o[1]
				var/ny = y + o[2]
				if(!valid(nx, ny))
					continue
				var/n = tile(nx, ny)
				if(elevation[n] < low)
					low = elevation[n]
					target = n
			if(target)
				flow[target] += flow[i]
			else if(flow[i] >= 3 * max(width / 33, 1))
				lake[i] = TRUE
		CHECK_TICK
	// Rivers by how much water passes through, scaled to the world's size.
	var/scale = width / 33
	for(var/i in 1 to count)
		if(elevation[i] < sea_level || lake[i])
			continue
		var/f = flow[i] / max(scale, 0.5)
		river[i] = f >= 25 ? 3 : (f >= 8 ? 2 : (f >= 2.5 ? 1 : 0))

/// Places civilizations and their sites. Returns null, or why the world was rejected.
/datum/fortress_world/proc/place_civilizations(datum/world_params/params)
	civs = list()
	sites = list()
	site_at = list()
	var/count = params.civ_count()
	var/cap = params.site_cap()
	// Races by share of civilizations; at least one of each of the first three.
	var/list/races = list("dwarf", "human", "elf", "goblin")
	for(var/n in 5 to count)
		races += pick(prob(30) ? "dwarf" : null, "human", "elf", "goblin", "kobold")
	var/list/taken = list()
	var/next_id = 1
	for(var/race in races)
		if(!race)
			continue
		var/capital = find_home(race, taken)
		if(!capital)
			if(race == "dwarf" && !length(civs))
				return "no mountain for a dwarf civilization"
			continue
		var/list/civ = list("id" = next_id++, "race" = race, "name" = civ_name(race), "capital" = capital,
			"population" = rand(80, 400), "at_war" = (race == "goblin"))
		civs += list(civ)
		add_site(capital, home_type(race, TRUE), civ["id"])
		taken["[capital]"] = TRUE
	if(!civ_of_race("dwarf"))
		return "no dwarf civilization"
	// Towns around each capital until the site cap.
	var/towns = max(0, round((cap - length(sites)) / max(length(civs), 1)))
	towns = min(towns, 6 + round(width / 16))
	for(var/list/civ in civs)
		var/home = civ["capital"]
		var/hx = (home - 1) % width + 1
		var/hy = round((home - 1) / width) + 1
		for(var/n in 1 to towns)
			if(length(sites) >= cap)
				break
			var/spread = 2 + round(width / 10)
			var/x = clamp(hx + rand(-spread, spread), 1, width)
			var/y = clamp(hy + rand(-spread, spread), 1, height)
			var/i = tile(x, y)
			if(taken["[i]"] || !suits(civ["race"], i, FALSE))
				continue
			taken["[i]"] = TRUE
			add_site(i, home_type(civ["race"], FALSE), civ["id"])
		CHECK_TICK
	// Necromancer towers in the most sinister places.
	for(var/n in 1 to max(1, round(width / 32)))
		var/best = 0
		for(var/try_n in 1 to 40)
			var/i = rand(1, width * height)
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
		var/i = rand(1, width * height)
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
	var/list/site = list("type" = type, "name" = site_name(type), "civ" = civ_id, "tile" = i)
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
/// fortress slot reads as "neighbours" to send raids and sieges.
/datum/fortress_world/proc/hostile_neighbours(x, y, range = 12, limit = 6)
	RETURN_TYPE(/list)
	var/list/found = list()
	for(var/list/site in sites)
		if(!is_enemy_site(site))
			continue
		var/i = site["tile"]
		var/distance = max(abs((i - 1) % width + 1 - x), abs(round((i - 1) / width) + 1 - y))
		if(distance > range)
			continue
		var/list/civ = site["civ"] ? civ_by_id(site["civ"]) : null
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
		found.Cut(limit + 1)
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
	return list(
		"seed" = text2num(copytext(md5("[seed]-[x]-[y]"), 1, 6), 16) % 999999 + 1,
		"relief" = relief,
		"trees" = trees[i],
		"river" = rivers[river[i] + 1],
		"lakes" = near_lake ? TRUE : FALSE,
		"temperature" = temperature[i],
		"evil" = evil[i],
		"savagery" = savagery[i])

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
		return "[site["name"]], a [site["type"]], stands there."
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
	if(evil[i] >= 66)
		parts += "sinister"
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
		if(embark_refusal(x, y, occupied))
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

/proc/cmp_world_site_score(list/a, list/b)
	return b[2] - a[2]

// Names, from our own syllables.
/datum/fortress_world/proc/syllables(list/parts, count)
	var/text = ""
	for(var/n in 1 to count)
		text += pick(parts)
	return capitalize(text)

/datum/fortress_world/proc/world_name()
	return "[syllables(list("ur", "dra", "kel", "mor", "ast", "bel", "un", "gor", "thal", "ves"), 2)] [pick("Reach", "Expanse", "Deep", "Wilds", "Marches", "Lands")]"

/datum/fortress_world/proc/civ_name(race)
	switch(race)
		if("dwarf")
			return "The [pick("Iron", "Granite", "Deep", "Hammer", "Anvil", "Silver", "Stone")] [pick("Halls", "Clans", "Kin", "Brotherhood", "Hold")]"
		if("human")
			return "The [pick("River", "Golden", "High", "Free", "Green", "Northern")] [pick("Kingdom", "Realm", "League", "Crown")]"
		if("elf")
			return "The [pick("Leaf", "Dawn", "Willow", "Star", "Moss")] [pick("Court", "Circle", "Grove")]"
		if("goblin")
			return "The [pick("Black", "Ash", "Blood", "Screaming", "Gnawing")] [pick("Horde", "Pits", "Tyranny", "Host")]"
		if("kobold")
			return "The [pick("Sneaking", "Mud", "Rat", "Twitching")] [pick("Burrows", "Tribe", "Nest")]"
	return "The Wanderers"

/datum/fortress_world/proc/site_name(type)
	var/list/starts = list("Cragg", "Dun", "Ash", "Holl", "Mire", "Thorn", "Stav", "Gil", "Brae", "Oak", "Kar", "Vel")
	var/list/ends = list("mouth", "ford", "hold", "barrow", "spire", "dell", "mere", "gate", "fall", "wick", "deep", "rest")
	return "[pick(starts)][pick(ends)]"

// Saving and loading.
/datum/fortress_world/proc/to_list()
	return list(
		"format" = WORLD_FORMAT,
		"name" = name, "seed" = seed, "width" = width, "height" = height, "created" = created,
		"sea_level" = sea_level, "mountain_level" = mountain_level,
		"elevation" = elevation, "rainfall" = rainfall, "temperature" = temperature, "drainage" = drainage,
		"volcanism" = volcanism, "savagery" = savagery, "evil" = evil, "trees" = trees,
		"biome" = biome, "river" = river, "lake" = lake,
		"civs" = civs, "sites" = sites, "economy" = economy_to_list())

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
	return TRUE

#undef WORLD_FILE
#undef WORLD_FORMAT
#undef WORLD_MAX_TRIES
