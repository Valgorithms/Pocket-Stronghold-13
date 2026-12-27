// Level generators. Each reads the shared world column (column.dm) so the
// levels line up: hills carry on up through the sky levels, rivers and lakes
// follow the relief, and the stone layers bend under the fortress in Dwarf
// Fortress's order. Cave levels are, top to bottom: sedimentary rock with
// small pockets, the first cavern, solid metamorphic rock, the second cavern,
// and the magma sea in igneous intrusive rock.

GLOBAL_VAR_INIT(temperature_seed, 0)
GLOBAL_VAR(surface_z)

#define MAPGEN_CAVE_POCKETS "pockets"
#define MAPGEN_CAVE_CAVERN "cavern"
#define MAPGEN_CAVE_MAGMA "magma"

/// Index of x, y in a row-by-row grid of the world.
#define MAPGEN_INDEX(x, y) (((y) - 1) * world.maxx + (x))

/// Ore weights by host rock, from Dwarf Fortress's ore environments:
/// hematite and coal in sedimentary rock, native copper and gold in igneous
/// extrusive veins, galena and silver in metamorphic rock, cassiterite,
/// silver and platinum in granite and other intrusive rock, gems in
/// metamorphic and deep igneous rock. A little cassiterite and copper stay in
/// sedimentary rock so bronze is reachable from the first level.
/proc/mapgen_ores_for_layer(layer)
	var/static/list/sedimentary = list(
		/obj/item/stack/ore/coal = 40,
		/obj/item/stack/ore/smeltable/iron = 30,
		/obj/item/stack/ore/smeltable/copper = 15,
		/obj/item/stack/ore/smeltable/cassiterite = 10,
		/obj/item/stack/ore/smeltable/galena = 5)
	var/static/list/extrusive = list(
		/obj/item/stack/ore/smeltable/copper = 30,
		/obj/item/stack/ore/smeltable/iron = 25,
		/obj/item/stack/ore/smeltable/galena = 15,
		/obj/item/stack/ore/smeltable/gold = 10,
		/obj/item/stack/ore/smeltable/aluminum = 10,
		/obj/item/stack/ore/coal = 10)
	var/static/list/metamorphic = list(
		/obj/item/stack/ore/smeltable/galena = 25,
		/obj/item/stack/ore/smeltable/silver = 20,
		/obj/item/stack/ore/smeltable/copper = 15,
		/obj/item/stack/ore/smeltable/iron = 15,
		/obj/item/stack/ore/smeltable/gold = 10,
		/obj/item/stack/ore/gem/ruby = 5,
		/obj/item/stack/ore/gem/sapphire = 5,
		/obj/item/stack/ore/gem/glowgem = 5)
	var/static/list/intrusive = list(
		/obj/item/stack/ore/smeltable/cassiterite = 20,
		/obj/item/stack/ore/smeltable/silver = 15,
		/obj/item/stack/ore/smeltable/gold = 15,
		/obj/item/stack/ore/smeltable/platinum = 15,
		/obj/item/stack/ore/smeltable/iron = 10,
		/obj/item/stack/ore/gem/diamond = 8,
		/obj/item/stack/ore/gem/ruby = 6,
		/obj/item/stack/ore/gem/sapphire = 6,
		/obj/item/stack/ore/gem/glowgem = 5)
	var/static/list/fallback = list(/obj/item/stack/ore/coal = 1)
	switch(layer)
		if("s")
			return sedimentary
		if("e")
			return extrusive
		if("m")
			return metamorphic
		if("i")
			return intrusive
	return fallback

/// Allowed-area flags for level z, one per cell.
/datum/map_generator/proc/allowed_cells()
	var/list/allowed = new /list(world.maxx * world.maxy)
	for(var/turf/T as anything in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		if(T.loc.type in allowed_areas)
			allowed[MAPGEN_INDEX(T.x, T.y)] = TRUE
	return allowed

/// TRUE when every 8-neighbour of x, y is solid (or off the map).
/datum/map_generator/proc/buried(list/solid, x, y)
	for(var/dy in -1 to 1)
		var/ny = y + dy
		if(ny < 1 || ny > world.maxy)
			continue
		for(var/dx in -1 to 1)
			var/nx = x + dx
			if(nx < 1 || nx > world.maxx)
				continue
			if(!solid[MAPGEN_INDEX(nx, ny)])
				return FALSE
	return TRUE

/// Places natural rock at T: dormant when buried, else a mineral wall of
/// layer's stone at this generator's hardness.
/datum/map_generator/proc/place_rock(turf/T, layer, is_buried)
	if(is_buried)
		if(!istype(T, /turf/closed/rock_dormant))
			T.ChangeTurfQuick(/turf/closed/rock_dormant, flags = CHANGETURF_DEFER_CHANGE)
		return
	if(layer == "s")
		T = T.ChangeTurfQuick(/turf/closed/mineral/sand, flags = CHANGETURF_DEFER_CHANGE)
	else
		T = T.ChangeTurfQuick(/turf/closed/mineral/stone, flags = CHANGETURF_DEFER_CHANGE)
	T.set_hardness(hardness_level)

/// Places a natural stone floor of layer's stone at T.
/datum/map_generator/proc/place_rock_floor(turf/T, layer)
	T = T.ChangeTurfQuick(/turf/open/floor/rock, layer == "s" ? /datum/material/sandstone : /datum/material/stone, flags = CHANGETURF_DEFER_CHANGE)
	T.set_hardness(hardness_level)

/datum/map_generator/proc/place_tree(turf/T, tree_type)
	var/obj/structure/plant/tree/TR = new tree_type(T)
	if(storey)
		TR.set_storey(storey)
	TR.set_growthstage(rand(1, 7))
	TR.growthdelta += rand(-10 SECONDS, 1 MINUTES)
	TR.update_appearance(UPDATE_ICON)

/datum/map_generator/proc/generate_wild_plants(turf/center, list/plant_types, min_plants=1, max_plants=5)
	var/plant_type = pick(plant_types)
	for(var/i in 1 to rand(min_plants, max_plants))
		var/px = center.x + rand(-3, 3)
		var/py = center.y + rand(-3, 3)
		if(lazy_storey && storey)
			if(px < 1 || px > world.maxx || py < 1 || py > world.maxy)
				continue
			var/idx = MAPGEN_INDEX(px, py)
			if(!lazy_plan_buf || lazy_plan_buf[idx] != "d" || (lazy_plants && lazy_plants[idx]))
				continue
			if(!lazy_plants)
				lazy_plants = alist()
			lazy_plants[idx] = plant_type
			// Keep RNG aligned with eager plant spawning so ore/troll rolls stay identical.
			var/unused_stage = rand(0, 1)
			var/unused_delta = rand(0, 1)
			if(unused_stage && unused_delta)
				pass()
			continue
		var/turf/T = locate(px, py, z)
		if(!plant_ground(T))
			continue
		var/obj/structure/plant/plant = new plant_type(T)
		if(storey)
			plant.set_storey(storey)
		plant.growthstage = rand(0, plant.growthstages)
		plant.lifespan = INFINITY
		plant.growthdelta += rand(-plant.growthdelta*0.2, plant.growthdelta*0.6)
		plant.update_appearance(UPDATE_ICON)

/// TRUE when a wild plant may grow at T.
/datum/map_generator/proc/plant_ground(turf/T)
	return istype(T, /turf/open/floor/dirt) && !is_blocked_turf(T)

// ---------------------------------------------------------------- caves

/datum/map_generator/caves
	keys = list("ore", "plants", "mobs", "forest", "troll_rock")
	/// MAPGEN_CAVE_*: small pockets, a cavern, or the magma sea.
	var/cave_role = MAPGEN_CAVE_POCKETS
	/// Which great cavern this level is, counted from the top.
	var/cavern_number = 0
	/// Amount of troll spawn attempts per chunk in generate_rest()
	var/troll_amount = 0
	/// Levels below the surface.
	var/depth = 1
	/// One character per cell: "~" water, "!" lava, "d" dirt floor, "." stone
	/// floor, "#" rock. Only kept while generating.
	var/list/cell_kind

/datum/map_generator/caves/generate_turfs(list/shared_allowed)
	#ifdef TESTING
	var/start_timeofday = REALTIMEOFDAY
	#endif
	var/datum/mapgen_cave_params/params = lazy_cave_params
	var/datum/mapgen_column/column = params ? null : mapgen_column()
	if(storey)
		depth = -storey
	else
		depth = GLOB.surface_z ? max(GLOB.surface_z - z, 1) : depth
	var/cells = world.maxx * world.maxy
	var/allowed_mask = params?.allowed_mask
	var/list/allowed = allowed_mask ? null : (shared_allowed || allowed_cells())
	cell_kind = new /list(cells)

	var/cavern_layers = params ? params.cavern_layers : column.cavern_layers
	var/magma_sea = params ? params.magma_sea : column.magma_sea
	var/cavern_openness = params ? params.cavern_openness : column.cavern_openness
	var/cavern_passage = params ? params.cavern_passage : column.cavern_passage
	var/cavern_water = params ? params.cavern_water : column.cavern_water
	var/lz = level_z()
	var/seed1 = params ? params.level_seed(lz, 1) : column.level_seed(lz, 1)
	var/seed2 = params ? params.level_seed(lz, 2) : column.level_seed(lz, 2)
	var/seed3 = params ? params.level_seed(lz, 3) : column.level_seed(lz, 3)

	// A world may have fewer caverns, or no magma sea: that level is then rock with pockets.
	if(cave_role == MAPGEN_CAVE_CAVERN && cavern_number > cavern_layers)
		cave_role = MAPGEN_CAVE_POCKETS
	if(cave_role == MAPGEN_CAVE_MAGMA && !magma_sea)
		cave_role = MAPGEN_CAVE_POCKETS
	switch(cave_role)
		if(MAPGEN_CAVE_MAGMA)
			plan_magma(magma_sea, seed1, seed2)
		if(MAPGEN_CAVE_CAVERN)
			plan_open(cavern_openness, 0.018, cavern_passage, cavern_water, seed1, seed2, seed3)
		else
			plan_open(0.04, 0.03, 0.015, 0.08, seed1, seed2, seed3)

	var/list/mask = new /list(cells)
	// A rock storey (storey_rock.dm): undug rock is nothing at all, open ground is a dug cell.
	if(storey)
		if(lazy_storey)
			lazy_plan_buf = new /list(cells)
			for(var/i in 1 to cells)
				mask[i] = "-"
				lazy_plan_buf[i] = " "
				if(allowed_mask ? (copytext(allowed_mask, i, i + 1) != "1") : !allowed[i])
					continue
				var/layer = params ? params.layer_at(i, depth) : column.layer_at(i, depth)
				var/kind = cell_kind[i]
				if(kind == "#")
					mask[i] = layer
					continue
				lazy_plan_buf[i] = (kind == "." && layer == "s") ? "s" : kind
			rock_mask = jointext(mask, "")
			return
		for(var/y in 1 to world.maxy)
			for(var/x in 1 to world.maxx)
				var/i = MAPGEN_INDEX(x, y)
				mask[i] = "-"
				if(allowed_mask ? (copytext(allowed_mask, i, i + 1) != "1") : !allowed[i])
					continue
				var/layer = params ? params.layer_at(i, depth) : column.layer_at(i, depth)
				if(cell_kind[i] == "#")
					mask[i] = layer
					continue
				storey_place_cell(locate(x, y, z), storey, cell_kind[i], layer)
		rock_mask = jointext(mask, "")
		return
	var/list/solid = new /list(cells)
	for(var/i in 1 to cells)
		solid[i] = !allowed[i] || cell_kind[i] == "#"
	for(var/y in 1 to world.maxy)
		for(var/x in 1 to world.maxx)
			var/i = MAPGEN_INDEX(x, y)
			mask[i] = "-"
			if(!allowed[i])
				continue
			var/turf/T = locate(x, y, z)
			var/layer = column.layer_at(i, depth)
			switch(cell_kind[i])
				if("#")
					mask[i] = layer
					place_rock(T, layer, buried(solid, x, y))
				if("~")
					T.ChangeTurfQuick(/turf/open/water, flags = CHANGETURF_DEFER_CHANGE)
				if("!")
					T.ChangeTurfQuick(/turf/open/lava, flags = CHANGETURF_DEFER_CHANGE)
				if("d")
					T.ChangeTurfQuick(/turf/open/floor/dirt, flags = CHANGETURF_DEFER_CHANGE)
				else
					place_rock_floor(T, layer)
	rock_mask = jointext(mask, "")
	#ifdef TESTING
	var/time = (REALTIMEOFDAY - start_timeofday) / 10
	log_runtime("[type].generate_turfs() at z[z]: [time]s")
	#endif

/// Open ground covering openness of the level, joined by winding passages
/// of passage width, with water filling the wettest water_fraction of it
/// and dirt the next quarter.
/datum/map_generator/caves/proc/plan_open(openness, frequency, passage, water_fraction, seed1, seed2, seed3)
	var/cells = world.maxx * world.maxy
	var/list/rooms = mapgen_noise(seed1, frequency, 5)
	var/list/passages = mapgen_noise(seed2, 0.012, 3)
	var/list/wet = mapgen_noise(seed3, 0.025, 3)
	var/room_cut = mapgen_quantile(rooms, 1 - openness)
	var/list/open_wet = list()
	for(var/i in 1 to cells)
		if(rooms[i] >= room_cut || abs(passages[i]) < passage)
			cell_kind[i] = "."
			open_wet += wet[i]
		else
			cell_kind[i] = "#"
	if(!length(open_wet))
		return
	var/water_cut = mapgen_quantile(open_wet, 1 - water_fraction)
	var/dirt_cut = mapgen_quantile(open_wet, max(1 - water_fraction - 0.25, 0))
	for(var/i in 1 to cells)
		if(cell_kind[i] != ".")
			continue
		if(wet[i] >= water_cut)
			cell_kind[i] = "~"
		else if(wet[i] >= dirt_cut)
			cell_kind[i] = "d"

/// The magma sea: one or two broad bodies of lava with a stone shore, a few
/// lava tubes, and solid rock elsewhere.
/datum/map_generator/caves/proc/plan_magma(magma_fraction, seed1, seed2)
	var/cells = world.maxx * world.maxy
	var/list/sea = mapgen_noise(seed1, 0.008, 4)
	var/list/tubes = mapgen_noise(seed2, 0.01, 3)
	var/lava_cut = mapgen_quantile(sea, 1 - magma_fraction)
	var/shore_cut = mapgen_quantile(sea, max(1 - magma_fraction - 0.08, 0))
	for(var/i in 1 to cells)
		if(sea[i] >= lava_cut)
			cell_kind[i] = "!"
		else if(sea[i] >= shore_cut)
			cell_kind[i] = "."
		else if(abs(tubes[i]) < 0.012)
			cell_kind[i] = "!"
		else if(abs(tubes[i]) < 0.03)
			cell_kind[i] = "."
		else
			cell_kind[i] = "#"

/datum/map_generator/caves/plant_ground(turf/T)
	if(!storey)
		return ..()
	if(!T || !cell_kind || cell_kind[MAPGEN_INDEX(T.x, T.y)] != "d")
		return FALSE
	return !storey_locate_at(/obj/structure/plant, T, storey)

/datum/map_generator/caves/generate_rest()
	#ifdef TESTING
	var/start_timeofday = REALTIMEOFDAY
	#endif
	var/datum/mapgen_cave_params/params = lazy_cave_params
	var/datum/mapgen_column/column = params ? null : mapgen_column()

	// Fungus groves on cavern dirt.
	var/tree_chance = cave_role == MAPGEN_CAVE_CAVERN ? 22 : 6
	for(var/y in 1 to world.maxy)
		for(var/x in 1 to world.maxx)
			var/i = MAPGEN_INDEX(x, y)
			if(cell_kind[i] != "d" || !prob(tree_chance))
				continue
			if(storey && lazy_storey)
				if(lazy_plan_buf && lazy_plan_buf[i] == "d")
					lazy_plan_buf[i] = "T"
				var/unused_stage = rand(1, 7)
				var/unused_delta = rand(-10 SECONDS, 1 MINUTES)
				if(unused_stage && unused_delta)
					pass()
				continue
			var/turf/T = locate(x, y, z)
			if(storey || (istype(T, /turf/open/floor/dirt) && !T.is_blocked_turf()))
				place_tree(T, /obj/structure/plant/tree/towercap)

	for(var/turf/T in grid_turfs(z, 30, 4))
		generate_wild_plants(T, SSplants.cave_plants, 3, 7)

	var/veins = params ? params.veins_per_patch : column.site.veins_per_patch()
	for(var/turf/T in grid_turfs(z, 30, 2))
		if(veins < 2 && !prob(veins * 50))
			continue
		generate_ore(T, column, params)

	if(depth == 1)
		generate_alluvial(column, params)
	if(cave_role == MAPGEN_CAVE_MAGMA)
		generate_adamantine()

	for(var/turf/T in grid_turfs(z, 30, troll_amount))
		if(storey)
			var/index = MAPGEN_INDEX(T.x, T.y)
			if(cell_kind[index] == "#" && copytext(rock_mask, index, index + 1) != "s")
				LAZYSET(buried_trolls, "[T.x],[T.y]", TRUE)
			continue
		if(istype(T, /turf/closed/mineral/stone))
			var/turf/closed/mineral/stone/stone = T
			stone.has_troll = TRUE
		else if(istype(T, /turf/closed/rock_dormant))
			var/index = MAPGEN_INDEX(T.x, T.y)
			if(copytext(rock_mask, index, index + 1) != "s")
				LAZYSET(buried_trolls, "[T.x],[T.y]", TRUE)

	cell_kind = null
	if(storey && lazy_storey && lazy_plan_buf)
		storey_lazy_finish_plan(lazy_plan_buf)

	#ifdef TESTING
	var/time = (REALTIMEOFDAY - start_timeofday) / 10
	log_runtime("[type].generate_rest() at z[z]: [time]s")
	#endif

/// A vein of an ore that belongs in the host rock at center.
/datum/map_generator/caves/proc/generate_ore(turf/center, datum/mapgen_column/column, datum/mapgen_cave_params/params)
	var/idx = MAPGEN_INDEX(center.x, center.y)
	var/layer = params ? params.layer_at(idx, depth) : column.layer_at(idx, depth)
	var/obj/item/stack/ore/O = pickweight(mapgen_ores_for_layer(layer))
	var/vein_type = initial(O.vein_type)
	if(storey)
		storey_rock_vein(center, O, vein_type ? rand(1, 4) : 0)
		return
	if(!vein_type)
		if(istype(center, /turf/closed))
			rock_set_ore(center, O, rand(1, 5))
		return
	var/datum/vein/V = new vein_type(center)
	V.generate(O)
	qdel(V)

/// Small clusters of gold, cassiterite and platinum in the first rock under
/// rivers and lakes, like Dwarf Fortress's alluvial deposits.
/datum/map_generator/caves/proc/generate_alluvial(datum/mapgen_column/column, datum/mapgen_cave_params/params)
	var/static/list/alluvial = list(
		/obj/item/stack/ore/smeltable/cassiterite = 50,
		/obj/item/stack/ore/smeltable/gold = 40,
		/obj/item/stack/ore/smeltable/platinum = 10)
	if(params)
		var/maxx = world.maxx
		for(var/i in params.alluvial_water)
			if(!prob(1))
				continue
			var/x = (i - 1) % maxx + 1
			var/y = round((i - 1) / maxx) + 1
			if(storey)
				if(cell_kind[i] == "#" && !LAZYACCESS(buried_ore, "[x],[y]"))
					LAZYSET(buried_ore, "[x],[y]", list(pickweight(alluvial), rand(1, 3)))
				continue
			var/turf/T = locate(x, y, z)
			if(istype(T, /turf/closed) && !rock_has_ore(T))
				rock_set_ore(T, pickweight(alluvial), rand(1, 3))
		return
	for(var/y in 1 to world.maxy)
		for(var/x in 1 to world.maxx)
			var/i = MAPGEN_INDEX(x, y)
			if(!column.water[i] || !prob(1))
				continue
			if(storey)
				if(cell_kind[i] == "#" && !LAZYACCESS(buried_ore, "[x],[y]"))
					LAZYSET(buried_ore, "[x],[y]", list(pickweight(alluvial), rand(1, 3)))
				continue
			var/turf/T = locate(x, y, z)
			if(istype(T, /turf/closed) && !rock_has_ore(T))
				rock_set_ore(T, pickweight(alluvial), rand(1, 3))

/// Adamantine spires: a few small clusters in the rock beside the magma sea.
/datum/map_generator/caves/proc/generate_adamantine()
	var/list/shore = list()
	for(var/y in 2 to world.maxy - 1)
		for(var/x in 2 to world.maxx - 1)
			if(cell_kind[MAPGEN_INDEX(x, y)] != "#")
				continue
			for(var/n in list(MAPGEN_INDEX(x - 1, y), MAPGEN_INDEX(x + 1, y), MAPGEN_INDEX(x, y - 1), MAPGEN_INDEX(x, y + 1)))
				if(cell_kind[n] == "." || cell_kind[n] == "!")
					shore += locate(x, y, z)
					break
	for(var/k in 1 to min(rand(1, 3), length(shore)))
		if(storey)
			storey_rock_vein(pick_n_take(shore), /obj/item/stack/ore/smeltable/adamantine, rand(1, 3), FALSE)
			continue
		var/datum/vein/cluster/V = new(pick_n_take(shore))
		V.generate(/obj/item/stack/ore/smeltable/adamantine, FALSE)
		qdel(V)

/datum/map_generator/caves/bottom
	cave_role = MAPGEN_CAVE_MAGMA
	hardness_level = 5
	troll_amount = 25

/datum/map_generator/caves/bottom/generate_rest()
	if(!storey)
		GLOB.bottom_cave_z = z
	. = ..()

/datum/map_generator/caves/upper
	hardness_level = 1
	troll_amount = 4

/datum/map_generator/caves/middle_upper
	cave_role = MAPGEN_CAVE_CAVERN
	cavern_number = 1
	hardness_level = 2
	troll_amount = 8

/datum/map_generator/caves/middle
	hardness_level = 3
	troll_amount = 12

/datum/map_generator/caves/middle_bottom
	cave_role = MAPGEN_CAVE_CAVERN
	cavern_number = 2
	hardness_level = 4
	troll_amount = 18

// ---------------------------------------------------------------- surface

/datum/map_generator/surface
	keys = list("plants", "mobs", "forest")
	/// Levels above the surface. 0 on the surface itself.
	var/height_above = 0

/// Ground on a level: water, rock, or open ground with what covers it.
/datum/map_generator/surface/generate_turfs(list/shared_allowed)
	#ifdef TESTING
	var/start_timeofday = REALTIMEOFDAY
	#endif
	var/datum/mapgen_column/column = mapgen_column()
	if(storey > 0)
		height_above = storey
	else if(GLOB.surface_z)
		height_above = max(z - GLOB.surface_z, 0)
	var/cells = world.maxx * world.maxy
	var/list/allowed = shared_allowed || allowed_cells()
	var/list/mask = new /list(cells)
	// A storey over the surface (storey_surface.dm): hill rock is a floor and a natural wall, hilltops a floor.
	if(storey > 0)
		if(lazy_storey)
			lazy_plan_buf = new /list(cells)
			for(var/i in 1 to cells)
				mask[i] = "-"
				if(!allowed[i] || column.elevation[i] < height_above)
					lazy_plan_buf[i] = " "
					continue
				if(column.elevation[i] > height_above)
					lazy_plan_buf[i] = "W"
				else if(column.relief[i] >= column.bare_rock_relief)
					lazy_plan_buf[i] = "R"
				else
					lazy_plan_buf[i] = "G"
			rock_mask = jointext(mask, "")
			return
		for(var/y in 1 to world.maxy)
			for(var/x in 1 to world.maxx)
				var/i = MAPGEN_INDEX(x, y)
				mask[i] = "-"
				if(!allowed[i] || column.elevation[i] < height_above)
					continue
				storey_place_sky_cell(locate(x, y, z), storey, column.elevation[i] > height_above, column.relief[i] >= column.bare_rock_relief)
		rock_mask = jointext(mask, "")
		return
	var/list/solid = new /list(cells)
	for(var/i in 1 to cells)
		solid[i] = column.elevation[i] > height_above
	var/list/sand_noise = mapgen_noise(column.level_seed(z, 1), 0.05, 2)
	for(var/y in 1 to world.maxy)
		for(var/x in 1 to world.maxx)
			var/i = MAPGEN_INDEX(x, y)
			mask[i] = "-"
			if(!allowed[i])
				continue
			var/turf/T = locate(x, y, z)
			var/e = column.elevation[i]
			if(e > height_above)
				mask[i] = "e"
				place_rock(T, "e", buried(solid, x, y))
				continue
			if(e < height_above)
				continue // open sky, as mapped
			if(height_above)
				if(column.relief[i] >= column.bare_rock_relief)
					place_rock_floor(T, "e")
				else
					T.ChangeTurfQuick(/turf/open/floor/dirt/grass, flags = CHANGETURF_DEFER_CHANGE)
				continue
			if(column.crater["[i]"])
				if(column.crater["[i]"] == "lava")
					T.ChangeTurfQuick(/turf/open/lava, flags = CHANGETURF_DEFER_CHANGE)
				else
					place_rock_floor(T, "e")
			else if(column.water[i])
				T.ChangeTurfQuick(/turf/open/water, flags = CHANGETURF_DEFER_CHANGE)
			else if(column.near_water(i) && !column.embark[i])
				if(sand_noise[i] > -0.1)
					T.ChangeTurfQuick(/turf/open/floor/sand, flags = CHANGETURF_DEFER_CHANGE)
				else
					T.ChangeTurfQuick(/turf/open/floor/dirt, flags = CHANGETURF_DEFER_CHANGE)
			else if(!istype(T, /turf/open/floor/dirt/grass))
				T.ChangeTurfQuick(/turf/open/floor/dirt/grass, flags = CHANGETURF_DEFER_CHANGE)
	rock_mask = jointext(mask, "")
	#ifdef TESTING
	var/time = (REALTIMEOFDAY - start_timeofday) / 10
	log_runtime("[type].generate_turfs() at z[z]: [time]s")
	#endif

/datum/map_generator/surface/generate_rest()
	#ifdef TESTING
	var/start_timeofday = REALTIMEOFDAY
	#endif
	var/datum/mapgen_column/column = mapgen_column()
	// Groves where the forest field is dense, thinning out at its edges.
	var/max_chance = height_above ? 18 : 30
	for(var/y in 1 to world.maxy)
		for(var/x in 1 to world.maxx)
			var/i = MAPGEN_INDEX(x, y)
			if(column.elevation[i] != height_above || !prob(column.forest[i] * max_chance))
				continue
			if(storey && lazy_storey)
				if(!lazy_plan_buf || lazy_plan_buf[i] != "G")
					continue
				lazy_plan_buf[i] = prob(0.2) ? "A" : "P"
				var/unused_stage = rand(1, 7)
				var/unused_delta = rand(-10 SECONDS, 1 MINUTES)
				if(unused_stage && unused_delta)
					pass()
				continue
			var/turf/T = locate(x, y, z)
			if(storey)
				if(!storey_sky_grass(T, storey) || !(T.loc.type in allowed_areas))
					continue
			else if(!istype(T, /turf/open/floor/dirt) || T.is_blocked_turf() || !(T.loc.type in allowed_areas))
				continue
			place_tree(T, prob(0.2) ? /obj/structure/plant/tree/apple : /obj/structure/plant/tree/pine)

	if(storey && lazy_storey && lazy_plan_buf)
		storey_lazy_finish_plan(lazy_plan_buf)

	if(!storey)
		for(var/turf/T in grid_turfs(z, 30, 4))
			generate_wild_plants(T, SSplants.surface_plants, 3, 7)

	if(height_above)
		place_slopes(column)

	#ifdef TESTING
	var/time = (REALTIMEOFDAY - start_timeofday) / 10
	log_runtime("[type].generate_rest() at z[z]: [time]s")
	#endif

/// Natural stone stairs up the hillsides from the level below onto this
/// level's hilltops, a few per hill edge, like Dwarf Fortress's ramps.
/datum/map_generator/surface/proc/place_slopes(datum/mapgen_column/column)
	if(storey)
		storey_place_slopes(column)
		return
	var/below = z - 1
	var/list/placed = list()
	var/list/dirs = list(NORTH, SOUTH, EAST, WEST)
	for(var/y in 2 to world.maxy - 1)
		for(var/x in 2 to world.maxx - 1)
			var/i = MAPGEN_INDEX(x, y)
			if(column.elevation[i] != height_above - 1 || column.water[i] || !prob(10))
				continue
			for(var/dir in shuffle(dirs.Copy()))
				var/nx = x + (dir == EAST ? 1 : (dir == WEST ? -1 : 0))
				var/ny = y + (dir == NORTH ? 1 : (dir == SOUTH ? -1 : 0))
				if(column.elevation[MAPGEN_INDEX(nx, ny)] != height_above)
					continue
				var/turf/T = locate(x, y, below)
				if(!isopenturf(T) || T.is_blocked_turf() || !(T.loc.type in allowed_areas))
					break
				var/too_close = FALSE
				for(var/turf/other as anything in placed)
					if(abs(other.x - x) <= 5 && abs(other.y - y) <= 5)
						too_close = TRUE
						break
				if(too_close)
					break
				var/obj/structure/stairs/S = new(T)
				S.setDir(dir)
				placed += T
				break

/// The sky levels: hilltops and peaks that rise above the surface.
/datum/map_generator/surface/sky
	keys = list("plants")

#undef MAPGEN_CAVE_POCKETS
#undef MAPGEN_CAVE_CAVERN
#undef MAPGEN_CAVE_MAGMA
#undef MAPGEN_INDEX
