/*
 * Chunked lazy materialization for rock (-1..-5) and sky (+1..+2) storeys.
 *
 * Instead of spawning ~160,000 storey pieces, ~3,800 trees, ~1,500 cave plants and running
 * 14 cave fbm() calls at server boot, each storey keeps a compact blueprint:
 * - Sky storeys (+1..+2) are planned from the already-built mapgen_column into a 90 KB
 *   1-char-per-cell string (lazy_cells) and materialized on demand in 16x16 chunks.
 * - Rock storeys (-1..-5) defer even their cave fbm() calls until the first time something
 *   touches that storey, using a shared /datum/mapgen_cave_params snapshot captured before
 *   GLOB.mapgen_column is freed. Once planned, they likewise materialize in 16x16 chunks.
 *
 * All generated atoms spawned during lazy materialization suppress GLOB.world_save_tracking
 * so untouched generated terrain never dirties world saves.
 */

/// Count of storey generators that still have unmaterialized chunks or deferred plans.
GLOBAL_VAR_INIT(storey_lazy_pending, 0)
/// Active lazy storey generators keyed by integer storey (alist for O(1) zero-string lookup).
GLOBAL_LIST_INIT(storey_lazy_gens, alist())

/// Lightweight snapshot of the world-column values rock storeys need, kept after
/// GLOB.mapgen_column is freed so deferred rock storeys generate bit-for-bit identically.
/datum/mapgen_cave_params
	var/seed = 0
	var/width = 0
	var/height = 0
	var/cells = 0
	var/cavern_layers = 2
	var/magma_sea = 0.27
	var/cavern_openness = 0.4
	var/cavern_passage = 0.035
	var/cavern_water = 0.1
	var/layer_shift = 0
	var/veins_per_patch = 2
	/// 1-char-per-cell string ("1" allowed, "0" disallowed) captured at boot on level z.
	var/allowed_mask
	/// Cell indices (in row-major order) where surface water lay, for depth-1 alluvial ore.
	var/list/alluvial_water
	/// Stone layer bend per cell, computed lazily on first rock storey plan and freed once done.
	var/list/layer_offset
	/// Remaining unplanned rock storey generators sharing this params datum.
	var/unplanned_count = 0

/datum/mapgen_cave_params/New(datum/mapgen_column/column, list/allowed)
	if(!column)
		return
	seed = column.seed
	width = column.width
	height = column.height
	cells = column.cells
	cavern_layers = column.cavern_layers
	magma_sea = column.magma_sea
	cavern_openness = column.cavern_openness
	cavern_passage = column.cavern_passage
	cavern_water = column.cavern_water
	layer_shift = column.layer_shift
	veins_per_patch = column.site ? column.site.veins_per_patch() : 2
	if(islist(allowed))
		var/list/buf = new /list(cells)
		for(var/i in 1 to cells)
			buf[i] = allowed[i] ? "1" : "0"
		allowed_mask = jointext(buf, "")
	if(islist(column.water))
		alluvial_water = list()
		for(var/i in 1 to cells)
			if(column.water[i])
				alluvial_water += i

/datum/mapgen_cave_params/Destroy()
	allowed_mask = null
	alluvial_water = null
	layer_offset = null
	return ..()

/datum/mapgen_cave_params/proc/sub_seed(n)
	return (seed + n * 1013) % 99991 + 1

/datum/mapgen_cave_params/proc/level_seed(lz, n)
	return sub_seed(100 + lz * 10 + n)

/datum/mapgen_cave_params/proc/ensure_layer_offset()
	if(layer_offset)
		return
	layer_offset = mapgen_noise(sub_seed(6), 0.01, 3)
	for(var/i in 1 to cells)
		layer_offset[i] = layer_offset[i] * 0.7

/datum/mapgen_cave_params/proc/layer_at(i, depth)
	if(!layer_offset)
		ensure_layer_offset()
	var/t = depth + layer_offset[i] + layer_shift
	if(t < 1.6)
		return "s"
	if(t < 2.7)
		return "e"
	if(t < 3.8)
		return "m"
	return "i"

/datum/mapgen_cave_params/proc/release_one()
	unplanned_count--
	if(unplanned_count <= 0)
		layer_offset = null
		allowed_mask = null
		alluvial_water = null

/datum/map_generator
	/// TRUE when this storey generator materializes its pieces lazily in chunks.
	var/lazy_storey = FALSE
	/// TRUE once lazy_cells (and rock_mask/buried_ore/buried_trolls) have been planned.
	var/lazy_planned = FALSE
	/// Re-entrancy guard while a deferred rock storey is running its plan.
	var/tmp/lazy_planning_now = FALSE
	/// 1-char-per-cell blueprint string for lazy materialization.
	var/lazy_cells
	/// Working char list during generate_turfs()/generate_rest(); joined into lazy_cells and cleared.
	var/list/lazy_plan_buf
	/// Sparse alist of cell index -> cave plant typepath for lazy rock storeys.
	var/list/lazy_plants
	/// Flat list of chunk_x * chunk_y booleans: TRUE while that 16x16 chunk is unmaterialized.
	var/list/lazy_chunks
	var/lazy_chunks_x = 0
	var/lazy_chunks_y = 0
	var/lazy_chunks_remaining = 0
	/// Sparse alist of cell index -> TRUE for tiles materialized individually before their chunk.
	var/list/lazy_done_tiles
	/// Shared cave params for deferred rock storey planning.
	var/datum/mapgen_cave_params/lazy_cave_params
	/// TRUE while this generator contributes +1 to GLOB.storey_pieces_count.
	var/lazy_counted = FALSE

/datum/map_generator/Destroy()
	storey_lazy_deactivate()
	lazy_cave_params = null
	lazy_plan_buf = null
	return ..()

/// Registers this generator as an active lazy storey (either already planned or deferred).
/datum/map_generator/proc/storey_lazy_register()
	if(!storey)
		return
	if(GLOB.storey_lazy_gens[storey] != src)
		GLOB.storey_lazy_gens[storey] = src
		GLOB.storey_lazy_pending++
	if(!lazy_counted)
		lazy_counted = TRUE
		GLOB.storey_pieces_count++

/// Unregisters this generator and frees its chunk tables once all chunks are materialized (or on Destroy).
/datum/map_generator/proc/storey_lazy_deactivate()
	if(storey && GLOB.storey_lazy_gens[storey] == src)
		GLOB.storey_lazy_gens -= storey
		GLOB.storey_lazy_pending = max(0, GLOB.storey_lazy_pending - 1)
	if(lazy_counted)
		lazy_counted = FALSE
		GLOB.storey_pieces_count = max(0, GLOB.storey_pieces_count - 1)
	lazy_cells = null
	lazy_chunks = null
	lazy_plants = null
	lazy_done_tiles = null
	lazy_chunks_remaining = 0

/// Finalizes a planned 1-char-per-cell buffer into lazy_cells and marks non-empty 16x16 chunks pending.
/datum/map_generator/proc/storey_lazy_finish_plan(list/buf)
	var/maxx = world.maxx
	var/maxy = world.maxy
	lazy_cells = jointext(buf, "")
	lazy_plan_buf = null
	lazy_chunks_x = ((maxx - 1) >> STOREY_CHUNK_SHIFT) + 1
	lazy_chunks_y = ((maxy - 1) >> STOREY_CHUNK_SHIFT) + 1
	var/total_chunks = lazy_chunks_x * lazy_chunks_y
	lazy_chunks = new /list(total_chunks)
	lazy_chunks_remaining = 0
	for(var/y in 1 to maxy)
		var/cy = ((y - 1) >> STOREY_CHUNK_SHIFT)
		var/row_base = (y - 1) * maxx
		var/chunk_row = cy * lazy_chunks_x
		for(var/x in 1 to maxx)
			if(buf[row_base + x] == " ")
				continue
			var/cidx = chunk_row + ((x - 1) >> STOREY_CHUNK_SHIFT) + 1
			if(!lazy_chunks[cidx])
				lazy_chunks[cidx] = TRUE
				lazy_chunks_remaining++
	lazy_planned = TRUE
	if(lazy_chunks_remaining > 0)
		storey_lazy_register()
	else
		storey_lazy_deactivate()

/// Plans a deferred rock storey deterministically from world_seed() and lazy_cave_params.
/datum/map_generator/proc/storey_lazy_ensure_planned()
	if(lazy_planned || lazy_planning_now || !lazy_storey)
		return
	lazy_planning_now = TRUE
	var/was_tracking = GLOB.world_save_tracking
	GLOB.world_save_tracking = FALSE
	var/datum/mapgen_cave_params/params = lazy_cave_params
	rand_seed(world_seed() + level_z() * 7919)
	generate_turfs()
	rand_seed(world_seed() + level_z() * 7919 + 1)
	generate_rest()
	rand_seed(rand(1, 999999) + world.realtime % 1000003)
	if(params)
		if(storey == -1)
			params.alluvial_water = null
		params.release_one()
		lazy_cave_params = null
	GLOB.world_save_tracking = was_tracking
	lazy_planning_now = FALSE

/// Spawns the generated storey pieces, trees, and cave plants for one blueprint cell at T.
/datum/map_generator/proc/storey_lazy_spawn_cell(turf/T, idx, code)
	if(!T || code == " ")
		return
	if(storey > 0)
		switch(code)
			if("W")
				storey_place_sky_cell(T, storey, TRUE, TRUE)
			if("R")
				storey_place_sky_cell(T, storey, FALSE, TRUE)
			if("G")
				var/obj/structure/storey/floor/F = storey_place_sky_cell(T, storey, FALSE, FALSE)
				if(F && surface_is_frozen())
					F.icon_state = "snow-0"
			if("P")
				var/obj/structure/storey/floor/F = storey_place_sky_cell(T, storey, FALSE, FALSE)
				if(F && surface_is_frozen())
					F.icon_state = "snow-0"
				place_tree(T, /obj/structure/plant/tree/pine)
			if("A")
				var/obj/structure/storey/floor/F = storey_place_sky_cell(T, storey, FALSE, FALSE)
				if(F && surface_is_frozen())
					F.icon_state = "snow-0"
				place_tree(T, /obj/structure/plant/tree/apple)
		return
	switch(code)
		if(".")
			storey_place_cell(T, storey, ".", "e")
		if("s")
			storey_place_cell(T, storey, ".", "s")
		if("d")
			storey_place_cell(T, storey, "d", "e")
		if("~")
			storey_place_cell(T, storey, "~", "e")
		if("!")
			storey_place_cell(T, storey, "!", "e")
		if("T")
			storey_place_cell(T, storey, "d", "e")
			place_tree(T, /obj/structure/plant/tree/towercap)
	if(lazy_plants)
		var/plant_type = lazy_plants[idx]
		if(plant_type)
			lazy_plants -= idx
			var/obj/structure/plant/plant = new plant_type(T)
			plant.set_storey(storey)
			plant.growthstage = rand(0, plant.growthstages)
			plant.lifespan = INFINITY
			plant.growthdelta += rand(-plant.growthdelta * 0.2, plant.growthdelta * 0.6)
			plant.update_appearance(UPDATE_ICON)

/// Materializes the single 16x16 chunk (cx, cy) on this generator's storey.
/datum/map_generator/proc/storey_lazy_materialize_chunk(cx, cy)
	if(lazy_planning_now)
		return
	if(!lazy_planned)
		storey_lazy_ensure_planned()
	if(!lazy_chunks || cx < 1 || cy < 1 || cx > lazy_chunks_x || cy > lazy_chunks_y)
		return
	var/cidx = (cy - 1) * lazy_chunks_x + cx
	if(!lazy_chunks[cidx])
		return
	lazy_chunks[cidx] = FALSE
	lazy_chunks_remaining--

	var/maxx = world.maxx
	var/maxy = world.maxy
	var/x1 = (cx - 1) * STOREY_CHUNK_SIZE + 1
	var/y1 = (cy - 1) * STOREY_CHUNK_SIZE + 1
	var/x2 = min(maxx, cx * STOREY_CHUNK_SIZE)
	var/y2 = min(maxy, cy * STOREY_CHUNK_SIZE)
	var/cells_str = lazy_cells
	var/list/done_tiles = lazy_done_tiles

	var/was_tracking = GLOB.world_save_tracking
	GLOB.world_save_tracking = FALSE
	for(var/y in y1 to y2)
		var/row_base = (y - 1) * maxx
		for(var/x in x1 to x2)
			var/idx = row_base + x
			if(done_tiles && done_tiles[idx])
				done_tiles -= idx
				continue
			var/code = copytext(cells_str, idx, idx + 1)
			if(code == " ")
				continue
			storey_lazy_spawn_cell(locate(x, y, z), idx, code)
	GLOB.world_save_tracking = was_tracking

	if(lazy_chunks_remaining <= 0)
		storey_lazy_deactivate()

/// Materializes only tile T on this storey (used by world_save so saving/loading one dirty turf
/// never forces 255 neighbour tiles to materialize).
/datum/map_generator/proc/storey_lazy_materialize_tile(turf/T)
	if(!T || T.z != z || lazy_planning_now)
		return
	if(!lazy_planned)
		storey_lazy_ensure_planned()
	if(!lazy_chunks)
		return
	var/cx = ((T.x - 1) >> STOREY_CHUNK_SHIFT) + 1
	var/cy = ((T.y - 1) >> STOREY_CHUNK_SHIFT) + 1
	var/cidx = (cy - 1) * lazy_chunks_x + cx
	if(!lazy_chunks[cidx])
		return
	var/idx = (T.y - 1) * world.maxx + T.x
	if(lazy_done_tiles && lazy_done_tiles[idx])
		return
	if(!lazy_done_tiles)
		lazy_done_tiles = alist()
	lazy_done_tiles[idx] = TRUE
	var/code = copytext(lazy_cells, idx, idx + 1)
	if(code == " ")
		return
	var/was_tracking = GLOB.world_save_tracking
	GLOB.world_save_tracking = FALSE
	storey_lazy_spawn_cell(T, idx, code)
	GLOB.world_save_tracking = was_tracking

/// Ensures the chunk containing T on storey s is materialized.
/proc/storey_lazy_ensure(turf/T, s)
	var/datum/map_generator/G = GLOB.storey_lazy_gens[s]
	if(!G || T.z != G.z || G.lazy_planning_now)
		return
	if(!G.lazy_planned)
		G.storey_lazy_ensure_planned()
		if(!G.lazy_chunks)
			return
	var/cx = ((T.x - 1) >> STOREY_CHUNK_SHIFT) + 1
	var/cy = ((T.y - 1) >> STOREY_CHUNK_SHIFT) + 1
	if(G.lazy_chunks[(cy - 1) * G.lazy_chunks_x + cx])
		G.storey_lazy_materialize_chunk(cx, cy)

/// Ensures every chunk overlapping rectangle (x1..x2, y1..y2) on level z, storey s is materialized.
/proc/storey_lazy_ensure_rect(x1, y1, x2, y2, z, s)
	if(!GLOB.storey_lazy_pending || !s)
		return
	var/datum/map_generator/G = GLOB.storey_lazy_gens[s]
	if(!G || z != G.z || G.lazy_planning_now)
		return
	if(!G.lazy_planned)
		G.storey_lazy_ensure_planned()
		if(!G.lazy_chunks)
			return
	var/cx1 = ((max(1, x1) - 1) >> STOREY_CHUNK_SHIFT) + 1
	var/cy1 = ((max(1, y1) - 1) >> STOREY_CHUNK_SHIFT) + 1
	var/cx2 = ((min(world.maxx, x2) - 1) >> STOREY_CHUNK_SHIFT) + 1
	var/cy2 = ((min(world.maxy, y2) - 1) >> STOREY_CHUNK_SHIFT) + 1
	for(var/cy in cy1 to cy2)
		for(var/cx in cx1 to cx2)
			if(G.lazy_chunks && G.lazy_chunks[(cy - 1) * G.lazy_chunks_x + cx])
				G.storey_lazy_materialize_chunk(cx, cy)

/// Ensures sky storeys (+1..+N) for tile T (used by 2.5D free_view on visible surface tiles).
/proc/storey_lazy_ensure_sky(turf/T)
	if(!GLOB.storey_lazy_pending || !T)
		return
	for(var/s in GLOB.storey_lazy_gens)
		if(s <= 0)
			continue
		storey_lazy_ensure(T, s)

/// World-save bit for a storey (-1 -> 1, -2 -> 2, ..., +1 -> 1<<16, etc.) for unplanned-storey tracking.
/proc/storey_lazy_bit(s)
	if(s < 0 && s >= -16)
		return 1 << (-s - 1)
	if(s > 0 && s <= 8)
		return 1 << (15 + s)
	return 0

/// Called by world_save before saving turf T: materializes tile T on every planned lazy storey
/// and returns a bitmask of unplanned (completely untouched) storeys skipped so saving a surface
/// edit never triggers cave generation.
/proc/storey_lazy_prepare_save(turf/T)
	if(!GLOB.storey_lazy_pending || !T)
		return 0
	var/skipped_mask = 0
	for(var/s in GLOB.storey_lazy_gens.Copy())
		var/datum/map_generator/G = GLOB.storey_lazy_gens[s]
		if(!G || T.z != G.z)
			continue
		if(!G.lazy_planned)
			skipped_mask |= storey_lazy_bit(s)
			continue
		G.storey_lazy_materialize_tile(T)
	return skipped_mask

/// Called by world_save before wiping T.contents on load_cell: materializes tile T on every
/// lazy storey NOT marked skipped in skipped_mask (so old saves with skipped_mask == 0 and
/// modified storeys replace generated pieces cleanly without leaving duplicate blueprints).
/proc/storey_lazy_prepare_load(turf/T, skipped_mask = 0)
	if(!GLOB.storey_lazy_pending || !T)
		return
	for(var/s in GLOB.storey_lazy_gens.Copy())
		var/datum/map_generator/G = GLOB.storey_lazy_gens[s]
		if(!G || T.z != G.z)
			continue
		var/bit = storey_lazy_bit(s)
		if(bit && (skipped_mask & bit))
			continue
		G.storey_lazy_materialize_tile(T)
