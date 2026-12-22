// The land of a generated world, in Dwarf Fortress's order: the basic fields on a
// weighted mesh filled in fractally, sea along the edges, erosion by test rivers, rain
// shadows, temperature, rivers and lakes, biomes, volcanoes, and then the checks that
// reject a world the host's settings rule out (world_params.dm).
//
// All chance comes from the world's own seeded numbers (roll_number()), never rand(), because
// generation yields to the server between steps: the same seed and settings always make
// the same world.

/// Elevation, of 100, under which land is sea and from which it is mountain (DF's 100 and 300 of 400).
#define WORLD_SEA_LEVEL 25
#define WORLD_MOUNTAIN_LEVEL 75
/// Volcanism from which a volcano can stand, and elevation that counts as a peak.
#define WORLD_VOLCANO_VOLCANISM 90
#define WORLD_PEAK_ELEVATION 95

/datum/fortress_world
	/// The settings it was made from (world_params.dm to_list()), or null for an older world.
	var/list/params_used
	/// Tile indexes of volcanoes.
	var/list/volcanoes = list()
	/// Springs: river tiles no other river runs into. Counted by build_rivers().
	var/river_heads = 0
	/// What the generator is doing, for the World Designer.
	var/stage = ""
	var/roll_a = 1
	var/roll_b = 1
	var/roll_c = 1

// ---- seeded chance (Wichmann-Hill: every product stays exact in BYOND's numbers) ------

/datum/fortress_world/proc/seed_rolls(number)
	roll_a = number % 30000 + 1
	roll_b = round(number / 30) % 30000 + 1
	roll_c = (number * 7) % 30000 + 1
	for(var/i in 1 to 10)
		roll_unit()

/// 0 up to, not including, 1.
/datum/fortress_world/proc/roll_unit()
	roll_a = (171 * roll_a) % 30269
	roll_b = (172 * roll_b) % 30307
	roll_c = (170 * roll_c) % 30323
	. = roll_a / 30269 + roll_b / 30307 + roll_c / 30323
	. -= round(.)

/// A whole number from low to high.
/datum/fortress_world/proc/roll_number(low, high)
	return min(low + round(roll_unit() * (high - low + 1)), high)

/datum/fortress_world/proc/roll_chance(percent)
	return roll_unit() * 100 < percent

/datum/fortress_world/proc/roll_pick(list/from)
	return length(from) ? from[roll_number(1, length(from))] : null

// ---- fields --------------------------------------------------------------------

/// One value for a mesh point: a band of the range picked by weight, then a place in it.
/datum/fortress_world/proc/mesh_value(low, high, list/weights, total)
	if(total <= 0)
		return low + roll_unit() * (high - low)
	var/at = roll_unit() * total
	var/band = 1
	while(band < 5 && at >= weights[band])
		at -= weights[band]
		band++
	return low + (band - 1 + roll_unit()) * (high - low) / 5

/// A terrain field from the settings, row by row, in DF's own range for it.
/datum/fortress_world/proc/field(id, datum/world_params/params)
	RETURN_TYPE(/list)
	var/low = params.get_value("[id]_min")
	var/high = params.get_value("[id]_max")
	var/mesh = params.get_value("[id]_mesh")
	var/span = high - low
	// The fractal needs a side of 2^n + 1; other sizes are read off the next one up.
	var/side = 17
	while(side < max(width, height))
		side = (side - 1) * 2 + 1
	var/list/weights = list()
	var/total = 0
	for(var/band in 1 to 5)
		var/weight = mesh > 1 ? params.get_value("[id]_w[band]") : 0
		weights += weight
		total += weight
	var/step = max((side - 1) / (mesh > 1 ? 2 ** (mesh - 1) : 1), 1)
	var/list/grid = new /list(side * side)
	for(var/y = 1, y <= side, y += step)
		for(var/x = 1, x <= side, x += step)
			grid[(y - 1) * side + x] = mesh_value(low, high, weights, total)
	// Midpoints, halving the step each time: the average of the points around them, moved
	// by the variance for that direction.
	var/x_rough = params.get_value("[id]_x") / 400 * span * 0.3
	var/y_rough = params.get_value("[id]_y") / 400 * span * 0.3
	while(step > 1)
		var/half = step / 2
		var/scale = step / (side - 1)
		var/dx = x_rough * scale
		var/dy = y_rough * scale
		for(var/y = 1, y <= side, y += step)
			for(var/x = 1 + half, x <= side, x += step)
				var/i = (y - 1) * side + x
				grid[i] = clamp((grid[i - half] + grid[i + half]) / 2 + (roll_unit() * 2 - 1) * dx, low, high)
		for(var/y = 1 + half, y <= side, y += step)
			for(var/x = 1, x <= side, x += step)
				var/i = (y - 1) * side + x
				grid[i] = clamp((grid[i - half * side] + grid[i + half * side]) / 2 + (roll_unit() * 2 - 1) * dy, low, high)
			for(var/x = 1 + half, x <= side, x += step)
				var/i = (y - 1) * side + x
				grid[i] = clamp((grid[i - half] + grid[i + half] + grid[i - half * side] + grid[i + half * side]) / 4 + (roll_unit() * 2 - 1) * (dx + dy) / 2, low, high)
			CHECK_TICK
		step = half
	var/list/values = new /list(width * height)
	var/least = INFINITY
	var/most = -INFINITY
	for(var/y in 1 to height)
		var/gy = round((y - 1) * (side - 1) / max(height - 1, 1)) * side
		for(var/x in 1 to width)
			var/v = grid[gy + round((x - 1) * (side - 1) / max(width - 1, 1)) + 1]
			values[(y - 1) * width + x] = v
			least = min(least, v)
			most = max(most, v)
	// With no mesh a lucky seed may never reach the ends of the range: stretch it to them,
	// unless the host asked for nearly even land.
	if(mesh <= 1 && most > least && (most - least) * 2 > span)
		var/stretch = span / (most - least)
		for(var/i in 1 to length(values))
			values[i] = low + (values[i] - least) * stretch
	return values

// ---- the land ---------------------------------------------------------------

/// Makes the terrain. Returns null, or why the world is rejected.
/datum/fortress_world/proc/make_terrain(datum/world_params/params)
	var/count = width * height
	stage = "Raising the land"
	elevation = field("elevation", params)
	for(var/i in 1 to count)
		elevation[i] /= 4
	sea_level = WORLD_SEA_LEVEL
	mountain_level = WORLD_MOUNTAIN_LEVEL
	flood_edges(params.get_value("complete_ocean"), params.get_value("partial_ocean"))
	rainfall = field("rainfall", params)
	drainage = field("drainage", params)
	volcanism = field("volcanism", params)
	savagery = field("savagery", params)
	place_evil(params.get_value("evil_tiles"))

	stage = "Running rivers"
	build_rivers()
	if(river_heads < params.get_value("river_min"))
		return "only [river_heads] river heads of [params.get_value("river_min")]"
	erode(params.get_value("erosion_cycles"), params.get_value("erode_extremes"))
	if(params.get_value("orographic"))
		rain_shadows()

	stage = "Setting the climate"
	set_temperature(params)
	stage = "Filling rivers and lakes"
	build_rivers()
	stage = "Growing plants"
	set_biomes()
	var/rejected = verify_terrain(params)
	if(rejected)
		return rejected
	return place_volcanoes(params.get_value("volcano_min"))

/// Sinks the land toward the edges the settings want under the sea.
/datum/fortress_world/proc/flood_edges(complete, partial)
	var/list/edges = list(1, 2, 3, 4) // north, south, west, east (row 1 is north)
	for(var/n in 1 to min(complete + partial, 4))
		var/edge = roll_pick(edges)
		edges -= edge
		var/whole = n <= complete
		var/along = edge <= 2 ? width : height
		var/across = edge <= 2 ? height : width
		var/reach = max(round(across * 0.16), 2)
		// A partly flooded edge gets a bay over the middle of a random stretch.
		var/bay = roll_number(round(along * 0.25), round(along * 0.75))
		var/bay_half = max(round(along * 0.2), 2)
		for(var/a in 1 to along)
			var/strength = whole ? 1 : clamp(1.5 - abs(a - bay) / bay_half, 0, 1)
			if(!strength)
				continue
			for(var/d in 0 to reach)
				var/x
				var/y
				switch(edge)
					if(1)
						x = a
						y = 1 + d
					if(2)
						x = a
						y = height - d
					if(3)
						x = 1 + d
						y = a
					if(4)
						x = width - d
						y = a
				if(!valid(x, y))
					continue
				var/i = tile(x, y)
				var/kept = clamp(0.15 + d / reach * 0.85, 0, 1)
				elevation[i] *= 1 - strength * (1 - kept)

/// Makes the most evil tiles_wanted tiles sinister (66 or more) and the rest milder.
/datum/fortress_world/proc/place_evil(tiles_wanted)
	var/datum/world_params/plain = new
	evil = field("drainage", plain) // an even field from 0 to 100 of its own
	var/count = length(evil)
	var/cut = tiles_wanted > 0 ? mapgen_quantile(evil, clamp(1 - tiles_wanted / count, 0, 1)) : INFINITY
	for(var/i in 1 to count)
		var/v = evil[i]
		if(v >= cut && tiles_wanted > 0)
			evil[i] = round(66 + (v - cut) / max(100 - cut, 1) * 34)
		else
			evil[i] = round(v / (cut == INFINITY ? 100 : max(cut, 1)) * 60)

/// Lowest of the four neighbours of a tile, or 0 when none is lower.
/datum/fortress_world/proc/downhill(i)
	var/x = (i - 1) % width + 1
	var/low = elevation[i]
	. = 0
	if(x > 1 && elevation[i - 1] < low)
		low = elevation[i - 1]
		. = i - 1
	if(x < width && elevation[i + 1] < low)
		low = elevation[i + 1]
		. = i + 1
	if(i > width && elevation[i - width] < low)
		low = elevation[i - width]
		. = i - width
	if(i <= width * (height - 1) && elevation[i + width] < low)
		. = i + width

/// Wears the land down: rivers cut their beds toward the tile they run to, and (with
/// extremes) cliffs slump. One pass stands for fifty of DF's cycles.
/datum/fortress_world/proc/erode(cycles, extremes)
	var/count = width * height
	for(var/pass in 1 to min(CEILING(cycles / 50, 1), 20))
		stage = "Eroding the land ([pass * 50] cycles)"
		for(var/i in 1 to count)
			var/e = elevation[i]
			if(e < sea_level)
				continue
			var/to_tile = downhill(i)
			if(!to_tile)
				continue
			var/drop = e - elevation[to_tile]
			if(river[i])
				elevation[i] = max(e - drop * 0.25 * river[i], min(e, sea_level))
			else if(extremes && drop > 12)
				elevation[i] = e - (drop - 12) / 3
			if(i % 2048 == 0)
				CHECK_TICK

/// Wet wind from the west: slopes that face it catch its rain, the land behind them stays dry.
/datum/fortress_world/proc/rain_shadows()
	for(var/y in 1 to height)
		var/shadow = 0
		var/last = sea_level
		for(var/x in 1 to width)
			var/i = tile(x, y)
			var/e = max(elevation[i], sea_level)
			var/rise = e - last
			last = e
			if(e <= sea_level)
				shadow = max(shadow - 8, 0) // the sea wets the wind again
				continue
			var/change = -shadow
			if(rise > 0 && e > 50)
				change += rise * 1.5
				shadow = min(shadow + rise * 1.2, 45)
			else
				shadow = max(shadow - 2, 0)
			rainfall[i] = clamp(rainfall[i] + change, 0, 100)

/// Warmth by the settings' own field, the poles, and height.
/datum/fortress_world/proc/set_temperature(datum/world_params/params)
	var/pole = params.get_value("pole")
	if(pole == 4)
		pole = roll_number(1, 3)
	temperature = field("temperature", params)
	for(var/y in 1 to height)
		var/down = (y - 1) / max(height - 1, 1)
		var/warmth = 0.5
		switch(pole)
			if(1)
				warmth = down
			if(2)
				warmth = 1 - down
			if(3)
				warmth = 1 - abs(down - 0.5) * 2
		for(var/x in 1 to width)
			var/i = tile(x, y)
			var/above_sea = max(elevation[i] - sea_level, 0)
			temperature[i] = round(clamp(temperature[i] + (warmth - 0.5) * 80 - above_sea * 0.35, 0, 100))

/datum/fortress_world/proc/set_biomes()
	var/count = width * height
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
		savagery[i] = round(savagery[i])
		elevation[i] = round(e)
		if(i % 4096 == 0)
			CHECK_TICK

/// The host's least numbers. Returns null, or the first one this land misses.
/datum/fortress_world/proc/verify_terrain(datum/world_params/params)
	var/list/land = list()
	var/peaks = 0
	for(var/i in 1 to width * height)
		land[biome[i]]++
		if(elevation[i] >= WORLD_PEAK_ELEVATION)
			peaks++
	for(var/kind in list("marsh", "desert", "forest", "mountain", "ocean", "glacier", "tundra", "grassland", "hills"))
		var/wanted = params.get_value("min_[kind]")
		if((land[kind] || 0) < wanted)
			return "only [land[kind] || 0] [kind] tiles of [wanted]"
	if(peaks < params.get_value("peak_min"))
		return "only [peaks] peaks of [params.get_value("peak_min")]"
	var/complete = 0
	var/partial = 0
	for(var/edge in 1 to 4)
		var/along = edge <= 2 ? width : height
		var/sea = 0
		for(var/a in 1 to along)
			var/i = edge == 1 ? tile(a, 1) : (edge == 2 ? tile(a, height) : (edge == 3 ? tile(1, a) : tile(width, a)))
			if(biome[i] == "ocean")
				sea++
		if(sea == along)
			complete++
		else if(sea)
			partial++
	if(complete < params.get_value("complete_ocean"))
		return "only [complete] edges all sea of [params.get_value("complete_ocean")]"
	// An edge that turned out all sea serves as partly sea too.
	if(complete - params.get_value("complete_ocean") + partial < params.get_value("partial_ocean"))
		return "only [partial] edges partly sea of [params.get_value("partial_ocean")]"
	return null

/// Volcanoes on the hottest rock, well apart.
/datum/fortress_world/proc/place_volcanoes(wanted)
	volcanoes = list()
	if(!wanted)
		return null
	var/list/spots = list()
	for(var/i in 1 to width * height)
		if(volcanism[i] >= WORLD_VOLCANO_VOLCANISM && biome[i] != "ocean" && !lake[i])
			spots += i
	var/apart = max(round(width / 16), 1)
	while(length(volcanoes) < wanted && length(spots))
		var/i = roll_pick(spots)
		spots -= i
		var/near = FALSE
		for(var/other in volcanoes)
			if(tile_distance(i, other) < apart)
				near = TRUE
				break
		if(!near)
			volcanoes += i
	if(length(volcanoes) < wanted)
		return "room for only [length(volcanoes)] volcanoes of [wanted]"
	return null

/// Tiles between two tile indexes, moving in any of eight directions.
/datum/fortress_world/proc/tile_distance(a, b)
	return max(abs((a - 1) % width - (b - 1) % width), abs(round((a - 1) / width) - round((b - 1) / width)))

#undef WORLD_SEA_LEVEL
#undef WORLD_MOUNTAIN_LEVEL
#undef WORLD_VOLCANO_VOLCANISM
#undef WORLD_PEAK_ELEVATION
