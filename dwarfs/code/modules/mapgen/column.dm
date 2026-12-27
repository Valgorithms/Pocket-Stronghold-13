// The world column: the parts of map generation every level shares.
//
// The old generator rolled fresh noise for each level, so nothing lined up:
// hills on the surface had nothing under them, water was noise blobs and
// lava rivers were random walks. The column is built once per round from the
// world seed, before the first level generates, and every level reads it:
//
// - relief: a height field quantised to whole levels, so a hill on the
//   surface carries on up through the sky levels as real rock
// - drainage: priority-flood over the height field, so lakes sit in hollows
//   and rivers follow the slope off the map edge, cutting gorges through hills
// - moisture and forest density, so groves gather along water
// - a stone layer offset, so the layer order under the fortress (sedimentary,
//   igneous extrusive, metamorphic, igneous intrusive, deepest last, as in
//   Dwarf Fortress) bends instead of following flat level boundaries
//
// Same seed, same column, so the world save (#40) still only stores what
// changed since generation.

#define MAPGEN_WATER_NONE 0
#define MAPGEN_WATER_RIVER 1
#define MAPGEN_WATER_LAKE 2

GLOBAL_DATUM(mapgen_column, /datum/mapgen_column)

/// The column for this round, built on first use.
/proc/mapgen_column()
	if(!GLOB.mapgen_column)
		GLOB.mapgen_column = new /datum/mapgen_column(world_seed(), embark_site())
	return GLOB.mapgen_column

/// Noise grid of world.maxx * world.maxy numbers, row by row.
/proc/mapgen_noise(seed, frequency, octaves = 5, lacunarity = 2, persistence = 0.5)
	var/cells = world.maxx * world.maxy
	var/res = LIBCALL(DFLIB, "fbm")("[world.maxx]", "[world.maxy]", "[seed]", "[frequency]", "[octaves]", "[lacunarity]", "[persistence]")
	var/list/values = new /list(cells)
	var/pos = 1
	var/idx = 1
	var/rlen = length(res)
	// Parse in chunks so we never keep a 90,000-element string list alive alongside values.
	while(pos <= rlen && idx <= cells)
		var/end = pos + 4096
		if(end <= rlen)
			var/comma = findtext(res, ",", end)
			end = comma ? comma : rlen + 1
		else
			end = rlen + 1
		var/list/chunk = splittext(copytext(res, pos, end), ",")
		for(var/s as anything in chunk)
			if(idx <= cells)
				values[idx++] = text2num(s)
		pos = end + 1
	return values

/// The value below which fraction of values lie. bins: histogram resolution.
/proc/mapgen_quantile(list/values, fraction, bins = 1024)
	var/low = INFINITY
	var/high = -INFINITY
	for(var/v in values)
		if(v < low)
			low = v
		if(v > high)
			high = v
	if(high <= low)
		return low
	var/list/counts = new /list(bins)
	for(var/i in 1 to bins)
		counts[i] = 0
	var/scale = (bins - 1) / (high - low)
	for(var/v in values)
		var/b = round((v - low) * scale) + 1
		counts[b]++
	var/target = fraction * length(values)
	var/seen = 0
	for(var/i in 1 to bins)
		seen += counts[i]
		if(seen >= target)
			return low + i / scale
	return high

/datum/mapgen_column
	var/seed
	/// The embark site's settings (embark_site.dm).
	var/datum/embark_site/site
	var/width
	var/height
	var/cells
	/// Continuous relief, row by row.
	var/list/relief
	/// Relief in whole levels above the surface: 0, 1 or 2.
	var/list/elevation
	/// MAPGEN_WATER_* per cell.
	var/list/water
	/// 0 to 1, wettest by water.
	var/list/moisture
	/// 0 to 1, tree density.
	var/list/forest
	/// Stone layer bend per cell, in levels.
	var/list/layer_offset
	/// Whole-map stone layer shift, in levels.
	var/layer_shift = 0
	/// TRUE for cells kept flat and dry around the embark site.
	var/list/embark
	/// Relief above which bare rock shows on the highest hilltops.
	var/bare_rock_relief = INFINITY
	/// Cavern openness for this world, 0 to 1, like Dwarf Fortress's
	/// CAVERN_LAYER_OPENNESS.
	var/cavern_openness = 0.4
	/// Fraction of cavern floor under water.
	var/cavern_water = 0.1
	/// How near a passage's middle line the rock is open.
	var/cavern_passage = 0.035
	/// Fraction of the magma level that is the magma sea; 0 for none.
	var/magma_sea = 0.27
	/// Great caverns under the site, from the top.
	var/cavern_layers = 2
	/// Surface cells of a volcano's magma pool: "[cell]" = TRUE.
	var/list/crater = list()

/datum/mapgen_column/New(world_seed, datum/embark_site/site)
	seed = world_seed
	src.site = site || new /datum/embark_site
	width = world.maxx
	height = world.maxy
	cells = width * height
	#ifdef TESTING
	var/start_timeofday = REALTIMEOFDAY
	#endif
	cavern_openness = rand(30, 50) / 100
	cavern_water = rand(5, 15) / 100
	magma_sea = rand(22, 32) / 100
	layer_shift = rand(-35, 35) / 100
	apply_underground()
	build_relief()
	build_drainage()
	build_crater()
	build_moisture()
	build_forest()
	// layer_offset is only needed by cave rock-layer queries; built lazily on first layer_at().
	#ifdef TESTING
	var/time = (REALTIMEOFDAY - start_timeofday) / 10
	log_runtime("mapgen column built in [time]s")
	#endif

/datum/mapgen_column/Destroy()
	site = null
	relief = null
	elevation = null
	water = null
	moisture = null
	forest = null
	layer_offset = null
	embark = null
	crater = null
	return ..()

/datum/mapgen_column/proc/build_layer_offset()
	layer_offset = mapgen_noise(sub_seed(6), 0.01, 3)
	for(var/i in 1 to cells)
		layer_offset[i] = layer_offset[i] * 0.7

/// The world settings' word over chance, where the site has any. (Chance is still rolled
/// first, so a site without them generates as it always did.)
/datum/mapgen_column/proc/apply_underground()
	if(!isnull(site.cavern_open))
		cavern_openness = clamp(site.cavern_open, 2, 85) / 100
	if(!isnull(site.cavern_water))
		cavern_water = site.cavern_water * 0.003
	if(!isnull(site.cavern_passage))
		cavern_passage = site.cavern_passage * 0.0007
	if(!isnull(site.cavern_layers))
		cavern_layers = site.cavern_layers
	if(!isnull(site.magma) && !site.magma)
		magma_sea = 0

/// A volcano's pool of magma on low ground, well away from the embark site.
/datum/mapgen_column/proc/build_crater()
	if(!site.volcano)
		return
	var/margin = min(20, round(min(width, height) / 5))
	var/spot_x
	var/spot_y
	for(var/n in 1 to 60)
		// From the seed alone, so the same site always has its volcano in the same place.
		var/x = margin + text2num(copytext(md5("[seed]-crater-x-[n]"), 1, 5), 16) % max(width - margin * 2, 1)
		var/y = margin + text2num(copytext(md5("[seed]-crater-y-[n]"), 1, 5), 16) % max(height - margin * 2, 1)
		var/clear = TRUE
		for(var/dy in -12 to 12 step 4)
			for(var/dx in -12 to 12 step 4)
				if(x + dx < 1 || x + dx > width || y + dy < 1 || y + dy > height)
					continue
				if(embark[(y + dy - 1) * width + x + dx])
					clear = FALSE
		if(clear)
			spot_x = x
			spot_y = y
			break
	if(!spot_x)
		return
	for(var/dy in -7 to 7)
		for(var/dx in -7 to 7)
			var/x = spot_x + dx
			var/y = spot_y + dy
			if(x < 1 || x > width || y < 1 || y > height)
				continue
			var/i = (y - 1) * width + x
			var/distance = dx * dx + dy * dy
			if(distance > 49)
				continue
			water[i] = MAPGEN_WATER_NONE
			elevation[i] = 0
			crater["[i]"] = distance <= 20 ? "lava" : "rock"

/// A seed for one noise field, from the world seed.
/datum/mapgen_column/proc/sub_seed(n)
	return (seed + n * 1013) % 99991 + 1

/// Seed for field n of level z.
/datum/mapgen_column/proc/level_seed(z, n)
	return sub_seed(100 + z * 10 + n)

/// Cells of /area/fortress/surface on the surface level, the embark site.
/datum/mapgen_column/proc/embark_bounds()
	if(!GLOB.surface_z)
		return null
	var/minx = INFINITY
	var/miny = INFINITY
	var/maxx = -INFINITY
	var/maxy = -INFINITY
	for(var/turf/T as anything in block(locate(1, 1, GLOB.surface_z), locate(width, height, GLOB.surface_z)))
		if(!istype(T.loc, /area/fortress/surface) || T.density)
			continue
		minx = min(minx, T.x)
		miny = min(miny, T.y)
		maxx = max(maxx, T.x)
		maxy = max(maxy, T.y)
	if(minx == INFINITY)
		return null
	return list(minx, miny, maxx, maxy)

/datum/mapgen_column/proc/build_relief()
	var/list/base = mapgen_noise(sub_seed(1), 0.007, 5)
	var/list/ridges = mapgen_noise(sub_seed(2), 0.011, 4)
	var/list/mountains = mapgen_noise(sub_seed(3), 0.004, 3)
	// Some embarks are flat, some are ringed by mountains.
	var/mountain_bias = site.mountain_bias()
	relief = new /list(cells)
	for(var/i in 1 to cells)
		var/ridge = 1 - abs(ridges[i])
		ridge *= ridge
		var/mountain = clamp((mountains[i] + 0.2 + mountain_bias) * 1.5, 0, 1)
		relief[i] = base[i] * 0.6 + ridge * mountain * 0.9
	base = null
	ridges = null
	mountains = null

	// Flat, slightly raised ground around the embark site: rivers go round it
	// and no cliff walls the wagon in.
	embark = new /list(cells)
	var/list/bounds = embark_bounds()
	if(bounds)
		var/flat = mapgen_quantile(relief, 0.45)
		for(var/y in 1 to height)
			for(var/x in 1 to width)
				var/dx = max(bounds[1] - x, 0, x - bounds[3])
				var/dy = max(bounds[2] - y, 0, y - bounds[4])
				var/d = max(dx, dy)
				var/i = (y - 1) * width + x
				if(d <= 4)
					embark[i] = TRUE
				var/w = clamp(1 - (d - 6) / 18, 0, 1)
				if(w <= 0)
					continue
				relief[i] = relief[i] * (1 - w) + flat * w
				if(d <= 6)
					relief[i] = max(relief[i], flat)

	// Whole levels. Seed decides how hilly: 72% to 90% of the map is low ground.
	var/low_fraction = rand(72, 90) / 100
	var/hill = mapgen_quantile(relief, low_fraction)
	var/peak = mapgen_quantile(relief, low_fraction + (1 - low_fraction) * 0.55)
	bare_rock_relief = mapgen_quantile(relief, low_fraction + (1 - low_fraction) * 0.85)
	elevation = new /list(cells)
	for(var/i in 1 to cells)
		var/r = relief[i]
		elevation[i] = r >= peak ? 2 : (r >= hill ? 1 : 0)
		if(embark[i])
			elevation[i] = 0

/// Priority-flood (Barnes et al. 2014) with a bucket queue: fills hollows,
/// gives every cell a downhill receiver toward the map edge, then gathers
/// flow down those receivers. Lakes are filled hollows; rivers are cells
/// that gather enough flow.
/datum/mapgen_column/proc/build_drainage()
	var/low = INFINITY
	var/high = -INFINITY
	for(var/v in relief)
		low = min(low, v)
		high = max(high, v)
	var/span = max(high - low, 0.0001)
	var/bins = 4096
	var/scale = (bins - 1) / span
	var/list/buckets = new /list(bins)
	var/list/heads = new /list(bins)
	for(var/b in 1 to bins)
		buckets[b] = list()
		heads[b] = 1
	var/list/filled = relief.Copy()
	var/list/receiver = new /list(cells)
	var/list/closed = new /list(cells)
	var/list/order = new /list(cells)
	var/popped = 0

	for(var/y in 1 to height)
		for(var/x in 1 to width)
			if(x != 1 && y != 1 && x != width && y != height)
				continue
			var/i = (y - 1) * width + x
			closed[i] = TRUE
			var/list/edge_bucket = buckets[round((filled[i] - low) * scale) + 1]
			edge_bucket += i

	var/current = 1
	while(current <= bins)
		var/list/bucket = buckets[current]
		var/head = heads[current]
		if(head > length(bucket))
			current++
			continue
		var/c = bucket[head]
		heads[current] = head + 1
		popped++
		order[popped] = c
		var/cx = (c - 1) % width + 1
		var/cy = round((c - 1) / width) + 1
		for(var/dy in -1 to 1)
			var/ny = cy + dy
			if(ny < 1 || ny > height)
				continue
			for(var/dx in -1 to 1)
				var/nx = cx + dx
				if(nx < 1 || nx > width || (!dx && !dy))
					continue
				var/n = (ny - 1) * width + nx
				if(closed[n])
					continue
				closed[n] = TRUE
				receiver[n] = c
				filled[n] = max(relief[n], filled[c])
				var/nb = round((filled[n] - low) * scale) + 1
				var/list/target = buckets[max(nb, current)]
				target += n
		// Free finished buckets as we go.
		if(heads[current] > length(bucket) && current < bins)
			buckets[current] = list()
			heads[current] = 1
			current++

	var/list/flow = new /list(cells)
	for(var/i in 1 to cells)
		flow[i] = 1
	for(var/k in popped to 1 step -1)
		var/c = order[k]
		var/r = receiver[c]
		if(r)
			flow[r] += flow[c]

	water = new /list(cells)
	var/river_flow = max(12, cells / 90) * site.river_scale()
	var/lakes = site.has_lakes()
	var/lake_depth = span * 0.02
	for(var/i in 1 to cells)
		if(embark[i])
			water[i] = MAPGEN_WATER_NONE
			continue
		if(flow[i] >= river_flow)
			water[i] = MAPGEN_WATER_RIVER
		else if(lakes && filled[i] - relief[i] > lake_depth && !elevation[i])
			water[i] = MAPGEN_WATER_LAKE
		else
			water[i] = MAPGEN_WATER_NONE
	// Big rivers run two or three tiles wide.
	var/list/wide = list()
	for(var/i in 1 to cells)
		if(flow[i] >= river_flow * 4)
			wide += i
	for(var/i in wide)
		var/x = (i - 1) % width + 1
		for(var/n in list(i - 1, i + 1, i - width, i + width))
			if(n < 1 || n > cells || embark[n])
				continue
			if((n == i - 1 && x == 1) || (n == i + 1 && x == width))
				continue
			water[n] = MAPGEN_WATER_RIVER
	// Rivers cut gorges through the hills.
	for(var/i in 1 to cells)
		if(water[i])
			elevation[i] = 0

/// Wettest by water, drying out over 24 tiles, broken up by noise.
/datum/mapgen_column/proc/build_moisture()
	var/list/distance = new /list(cells)
	var/list/queue = list()
	for(var/i in 1 to cells)
		if(water[i])
			distance[i] = 0
			queue += i
	var/head = 1
	while(head <= length(queue))
		var/c = queue[head++]
		var/d = distance[c] + 1
		if(d > 24)
			continue
		var/x = (c - 1) % width + 1
		for(var/n in list(c - 1, c + 1, c - width, c + width))
			if(n < 1 || n > cells || !isnull(distance[n]))
				continue
			if((n == c - 1 && x == 1) || (n == c + 1 && x == width))
				continue
			distance[n] = d
			queue += n
	var/list/noise = mapgen_noise(sub_seed(4), 0.02, 3)
	moisture = new /list(cells)
	for(var/i in 1 to cells)
		var/wet = isnull(distance[i]) ? 0 : 1 - distance[i] / 25
		moisture[i] = clamp(wet * 0.7 + (noise[i] + 1) * 0.25 - 0.1, 0, 1)

/// Groves: clearing noise plus moisture, none on the embark site.
/datum/mapgen_column/proc/build_forest()
	var/list/noise = mapgen_noise(sub_seed(5), 0.012, 4)
	var/woodland = site.woodland()
	forest = new /list(cells)
	for(var/i in 1 to cells)
		if(embark[i] || water[i] || crater["[i]"])
			forest[i] = 0
			continue
		forest[i] = clamp(noise[i] * 1.4 + moisture[i] * 0.6 - 0.25 + woodland, 0, 1)

/// Stone layer at cell i, depth levels below the surface: "s" sedimentary,
/// "e" igneous extrusive, "m" metamorphic, "i" igneous intrusive.
/datum/mapgen_column/proc/layer_at(i, depth)
	if(!layer_offset)
		build_layer_offset()
	var/t = depth + layer_offset[i] + layer_shift
	if(t < 1.6)
		return "s"
	if(t < 2.7)
		return "e"
	if(t < 3.8)
		return "m"
	return "i"

/// TRUE when any 8-neighbour of cell i holds water.
/datum/mapgen_column/proc/near_water(i, range = 1)
	var/x = (i - 1) % width + 1
	var/y = round((i - 1) / width) + 1
	for(var/dy in -range to range)
		var/ny = y + dy
		if(ny < 1 || ny > height)
			continue
		for(var/dx in -range to range)
			var/nx = x + dx
			if(nx < 1 || nx > width)
				continue
			if(water[(ny - 1) * width + nx])
				return TRUE
	return FALSE

#undef MAPGEN_WATER_NONE
#undef MAPGEN_WATER_RIVER
#undef MAPGEN_WATER_LAKE
