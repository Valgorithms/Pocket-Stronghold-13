// Dwarf AI phase 7: autonomous Dwarf Fortress architect, trade-specialized labor,
// raw material supply chain, and ongoing colony maintenance.
//
// In Dwarf Fortress ("From Caravan to Happy Dwarves"), an embarking expedition:
// 1. delves an entryway staircase into rock storey -1 (avoiding damp/flooded stone
//    and cave-in spans), seals a 1-tile airlock doorway, and carves a 3-tile-wide
//    main corridor;
// 2. marks separate underground stockpiles (keeping stone & wood out of food, drink,
//    and general goods, as DF prescribes) and unloads the surface wagon crates;
// 3. carves an underground muddy farm chamber (digging surface soil and spreading
//    muddy farm plots for plump helmets, cave wheat, pig tails and sweet pods) and
//    builds the core workshops (job board, carpenter's table, workbench, craftsdwarf's
//    table);
// 4. carves private bedrooms scaling with population, a furnished tavern (tables,
//    chairs and drink barrel), and a temple;
// 5. expands into brewing & cooking (quern, brewery, stove, oven), smelting &
//    smithing (smelter, forge, anvil), tailoring & hospital care (loom, tailor's
//    table, hospital bed), tombs for the fallen, and a surface trade depot;
// 6. keeps materials and equipment flowing: splitting logs into planks, breaking up
//    the emptied embark wagon for timber, chiseling rough mined rocks into stone
//    bricks, smelting mined ore, crafting missing tools and cookware, and smoothing
//    and engraving underground halls and rooms.
//
// Every step uses real designations, real stockpiles/zones, and real blueprints that
// AI or player dwarves haul materials to and build by hand. Player designations,
// orders, work details, and burrows always take precedence.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define FORT_PLAN_STOREY -1
#define FORT_BRICK_TARGET 30
#define FORT_PLANK_TARGET 24
#define FORT_FUEL_LOG_RESERVE 2
#define FORT_INGOT_ANVIL_MIN 6
#define FORT_FARM_DIRT_NEED 5
#define FORT_SURFACE_TILLED_CAP 4

/datum/fortress_state
	/// Whether unplayed dwarves autonomously lay out, excavate, build, and maintain a fortress.
	var/auto_fort = TRUE
	/// Entrance stairwell turf connecting surface storey 0 to rock storey -1.
	var/turf/fort_stair_turf
	/// Cardinal direction from fort_stair_turf to its surface top landing (S.dir).
	var/fort_landing_dir = 0
	/// Cardinal direction along which the underground main corridor extends on storey -1.
	var/fort_axis_dir = 0
	/// Highest fortress architectural stage reached (0..5).
	var/fort_stage = 0

/mob/living/carbon/human/verb/fortress_toggle_autobuild()
	set name = "Toggle Auto-Build"
	set category = "Fortress"
	set desc = "Let unplayed dwarves lay out and expand the fortress on their own, or pause new autonomous plans."
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !fort.can_designate(src))
		to_chat(src, span_warning("Only the fortress's leader or manager may change autonomous fortress planning."))
		return
	fort.auto_fort = !fort.auto_fort
	to_chat(src, span_notice("Autonomous fortress planning is now [fort.auto_fort ? "on: unplayed dwarves will excavate, furnish and maintain the fortress" : "paused: dwarves will only work what is already marked out"]."))

/datum/fortress_state/proc/fort_plan_save_record(list/record)
	record["auto_fort"] = auto_fort
	record["fort_stage"] = fort_stage
	record["fort_landing_dir"] = fort_landing_dir
	record["fort_axis_dir"] = fort_axis_dir
	if(isturf(fort_stair_turf))
		record["fort_stair"] = list("x" = fort_stair_turf.x, "y" = fort_stair_turf.y, "z" = fort_stair_turf.z)

/datum/fortress_state/proc/fort_plan_load_record(list/record)
	if(!isnull(record["auto_fort"]))
		auto_fort = !!record["auto_fort"]
	if(isnum(record["fort_stage"]))
		fort_stage = clamp(round(record["fort_stage"]), 0, 5)
	if(record["fort_landing_dir"] in GLOB.cardinals)
		fort_landing_dir = record["fort_landing_dir"]
	if(record["fort_axis_dir"] in GLOB.cardinals)
		fort_axis_dir = record["fort_axis_dir"]
	fort_stair_turf = null
	var/list/stair = record["fort_stair"]
	if(islist(stair) && isnum(stair["x"]) && isnum(stair["y"]) && isnum(stair["z"]))
		fort_stair_turf = locate(stair["x"], stair["y"], stair["z"])

// ---- 1. coordinate geometry & DF damp/cave-in safety ----------------------------------

/// Translates relative fortress coordinates (forward along fort_axis_dir, lateral right > 0 / left < 0) to a turf.
/datum/fortress_state/proc/fort_rel_turf(fwd_steps, side_steps, turf/origin = fort_stair_turf, axis = fort_axis_dir)
	if(!isturf(origin) || !(axis in GLOB.cardinals))
		return null
	var/fx = (axis == EAST ? 1 : (axis == WEST ? -1 : 0))
	var/fy = (axis == NORTH ? 1 : (axis == SOUTH ? -1 : 0))
	var/right_dir = turn(axis, 90)
	var/rx = (right_dir == EAST ? 1 : (right_dir == WEST ? -1 : 0))
	var/ry = (right_dir == NORTH ? 1 : (right_dir == SOUTH ? -1 : 0))
	var/tx = origin.x + fwd_steps * fx + side_steps * rx
	var/ty = origin.y + fwd_steps * fy + side_steps * ry
	if(tx < 3 || tx > world.maxx - 2 || ty < 3 || ty > world.maxy - 2)
		return null
	return locate(tx, ty, origin.z)

/// List of valid turfs in the relative box [f1..f2] x [s1..s2].
/datum/fortress_state/proc/fort_rel_box(f1, f2, s1, s2)
	. = list()
	for(var/f in min(f1, f2) to max(f1, f2))
		for(var/s in min(s1, s2) to max(s1, s2))
			var/turf/T = fort_rel_turf(f, s)
			if(T)
				. += T

/// Bounding list(x1, y1, width, height, z) for a list of turfs, or null.
/proc/fort_turfs_bounds(list/turfs)
	if(!length(turfs))
		return null
	var/turf/first = turfs[1]
	var/min_x = first.x
	var/max_x = first.x
	var/min_y = first.y
	var/max_y = first.y
	for(var/turf/T as anything in turfs)
		min_x = min(min_x, T.x)
		max_x = max(max_x, T.x)
		min_y = min(min_y, T.y)
		max_y = max(max_y, T.y)
	return list(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1, first.z)

/// TRUE when cell (T, storey) holds water, magma, or loose liquid.
/proc/fort_cell_has_fluid(turf/T, storey)
	if(!T)
		return TRUE
	if(liquid_at(T, storey))
		return TRUE
	if(!storey)
		return istype(T, /turf/open/water) || istype(T, /turf/open/lava)
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	return !!D?.fluid

/// DF damp-stone & cave-in check: TRUE when (T, storey) can be safely excavated without
/// breaching water/magma (including diagonal corners) or causing an unsupported ceiling collapse.
/datum/fortress_state/proc/fort_tile_safe_to_dig(turf/T, storey = FORT_PLAN_STOREY)
	if(!T || T.x < 3 || T.x > world.maxx - 2 || T.y < 3 || T.y > world.maxy - 2)
		return FALSE
	// Never dig out the tile directly behind the entrance stairs on storey -1 if landing_dir != -axis_dir.
	if(isturf(fort_stair_turf) && storey == FORT_PLAN_STOREY && (fort_landing_dir in GLOB.cardinals))
		if(T == get_step(fort_stair_turf, fort_landing_dir))
			return FALSE
	// Never dig directly beneath surface water/lava or an open surface channel on storey -1.
	if(storey == FORT_PLAN_STOREY && (fort_cell_has_fluid(T, 0) || (T.is_dug_up() && T != fort_stair_turf)))
		return FALSE
	// Damp stone / diagonal fluid check on this storey.
	for(var/turf/N as anything in RANGE_TURFS(1, T))
		if(fort_cell_has_fluid(N, storey))
			return FALSE
	// Cave-in support check: every dug cell within 3 tiles must still keep at least one undug rock or built wall within 3 tiles.
	if(STOREY_IS_ROCK(storey))
		var/has_own_support = FALSE
		for(var/turf/S as anything in RANGE_TURFS(3, T))
			if(S == T)
				continue
			var/key = designation_key(S, storey)
			if((!storey_dug(S, storey) && !designations[key]) || storey_wall_at(S, storey))
				has_own_support = TRUE
				break
		if(!has_own_support)
			return FALSE
	return TRUE

/// TRUE when room_turfs has no safe undug rock left and at least half its tiles are walkable dug floor.
/datum/fortress_state/proc/fort_room_ready(list/room_turfs, storey = FORT_PLAN_STOREY)
	if(!length(room_turfs))
		return FALSE
	var/walkable_count = 0
	for(var/turf/T as anything in room_turfs)
		var/key = designation_key(T, storey)
		if(designation_rock_at(T, storey) && (designations[key] || fort_tile_safe_to_dig(T, storey)))
			return FALSE
		if(storey_floor_at(T, storey) && !storey_wall_at(T, storey) && !fort_cell_has_fluid(T, storey))
			walkable_count++
	return walkable_count >= max(1, round(length(room_turfs) / 2))

/// Designates every safe undug rock tile in turfs on storey. Returns how many safe/designated tiles remain undug.
/datum/fortress_state/proc/fort_designate_turfs(list/turfs, storey = FORT_PLAN_STOREY)
	var/remaining = 0
	for(var/turf/T as anything in turfs)
		if(designation_rock_at(T, storey))
			var/key = designation_key(T, storey)
			if(designations[key])
				remaining++
			else if(fort_tile_safe_to_dig(T, storey))
				remaining++
				if(length(designations) < DESIGNATE_MAX - 16)
					designate(T, storey, DESIGNATE_DIG)
	return remaining

// ---- 2. entrance stairwell selection & adoption ---------------------------------------

/// Surface reference point for the fortress (embark wagon, or trade depot / living surface dwarf of an active fortress).
/datum/fortress_state/proc/fort_surface_anchor()
	for(var/obj/structure/embark_wagon/W as anything in GLOB.embark_wagons)
		if(!QDELETED(W) && isturf(W.loc))
			return W.loc
	if(!embarked && !length(stockpiles))
		return null
	for(var/obj/structure/trade_depot/D as anything in GLOB.trade_depots)
		if(!QDELETED(D) && isturf(D.loc) && storey_of(D) == 0)
			return D.loc
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(!QDELETED(H) && H.stat != DEAD && isturf(H.loc) && storey_of(H) == 0)
			return H.loc
	return null

/// The stairs piece connecting storey 0 and storey -1 at T, or null.
/proc/fort_entrance_stairs_at(turf/T)
	if(!isturf(T))
		return null
	for(var/obj/structure/storey/stairs/S in storey_pieces_on(T, 0))
		if(S.storey == 0 && S.from_storey == FORT_PLAN_STOREY)
			return S
	return null

/// Scores a candidate underground axis from stair_turf (higher = more dry diggable rock within bounds).
/datum/fortress_state/proc/fort_score_axis(turf/stair_turf, landing_dir, axis_dir)
	if(!isturf(stair_turf) || axis_dir == landing_dir || !(axis_dir in GLOB.cardinals))
		return -1
	var/score = (axis_dir == REVERSE_DIR(landing_dir)) ? 20 : 0
	for(var/f in 1 to 24)
		for(var/s in -6 to 6 step 3)
			var/turf/T = fort_rel_turf(f, s, stair_turf, axis_dir)
			if(!T)
				if(f <= 14)
					return -1
				continue
			if(fort_cell_has_fluid(T, FORT_PLAN_STOREY))
				if(f <= 8 && abs(s) <= 3)
					return -1
				score -= 4
			else
				score += 1
	return score

/// Adopts an existing nearby player-dug staircase (0 -> -1), or picks a clean surface spot near the wagon to dig one.
/datum/fortress_state/proc/fort_ensure_entrance()
	if(!storey_map())
		return FALSE
	if(isturf(fort_stair_turf) && (fort_landing_dir in GLOB.cardinals) && (fort_axis_dir in GLOB.cardinals))
		var/obj/structure/storey/stairs/existing = fort_entrance_stairs_at(fort_stair_turf)
		if(existing)
			if(existing.dir in GLOB.cardinals)
				fort_landing_dir = existing.dir
				if(fort_axis_dir == fort_landing_dir)
					fort_axis_dir = REVERSE_DIR(fort_landing_dir)
			return TRUE
		var/turf/landing = get_step(fort_stair_turf, fort_landing_dir)
		if(landing && !fort_cell_has_fluid(fort_stair_turf, 0) && !fort_cell_has_fluid(fort_stair_turf, FORT_PLAN_STOREY) && storey_walkable(landing, 0))
			return TRUE
		fort_stair_turf = null

	var/turf/anchor = fort_surface_anchor()
	if(!anchor)
		return FALSE

	// 1. Adopt any existing stairs (0 -> -1) within 16 tiles of the anchor (e.g. dug by a player).
	var/obj/structure/storey/stairs/best_stairs
	var/best_stair_dist = INFINITY
	for(var/turf/T as anything in RANGE_TURFS(16, anchor))
		var/obj/structure/storey/stairs/S = fort_entrance_stairs_at(T)
		if(!S || !(S.dir in GLOB.cardinals))
			continue
		var/dist = get_dist(anchor, T)
		if(dist < best_stair_dist)
			best_stair_dist = dist
			best_stairs = S
	if(best_stairs)
		var/turf/ST = get_turf(best_stairs)
		var/ldir = best_stairs.dir
		var/best_axis = 0
		var/best_axis_score = -1
		for(var/cand_axis in list(REVERSE_DIR(ldir), turn(ldir, 90), turn(ldir, -90)))
			var/sc = fort_score_axis(ST, ldir, cand_axis)
			if(sc > best_axis_score)
				best_axis_score = sc
				best_axis = cand_axis
		if(best_axis)
			fort_stair_turf = ST
			fort_landing_dir = ldir
			fort_axis_dir = best_axis
			return TRUE

	// 2. Otherwise pick a clean, dry surface floor 4..9 tiles from the anchor with solid underground rock below.
	var/turf/best_turf
	var/best_ldir = 0
	var/best_adir = 0
	var/best_total = -1
	for(var/turf/T as anything in RANGE_TURFS(9, anchor))
		var/dist = get_dist(anchor, T)
		if(dist < 4 || dist > 9)
			continue
		if(!istype(T, /turf/open/floor/dirt) && !istype(T, /turf/open/floor/rock) && !istype(T, /turf/open/floor/sand))
			continue
		if(T.is_blocked_turf(TRUE, storey = 0) || fort_cell_has_fluid(T, 0) || fort_cell_has_fluid(T, FORT_PLAN_STOREY))
			continue
		if(stockpile_at(T, 0) || storey_locate_at(/obj/structure, T, 0))
			continue
		var/near_water = FALSE
		for(var/turf/N as anything in RANGE_TURFS(1, T))
			if(fort_cell_has_fluid(N, 0) || fort_cell_has_fluid(N, FORT_PLAN_STOREY))
				near_water = TRUE
				break
		if(near_water)
			continue
		for(var/ldir in GLOB.cardinals)
			var/turf/landing = get_step(T, ldir)
			if(!landing || !storey_walkable(landing, 0) || landing.is_blocked_turf(TRUE, storey = 0) || fort_cell_has_fluid(landing, 0))
				continue
			if(storey_locate_at(/obj/structure, landing, 0))
				continue
			var/adir = REVERSE_DIR(ldir)
			var/sc = fort_score_axis(T, ldir, adir)
			if(sc < 0)
				continue
			var/total = sc + (10 - dist) * 3
			if(total > best_total)
				best_total = total
				best_turf = T
				best_ldir = ldir
				best_adir = adir
	if(best_turf)
		fort_stair_turf = best_turf
		fort_landing_dir = best_ldir
		fort_axis_dir = best_adir
		return TRUE
	return FALSE

// ---- 3. blueprint & zone placement helpers --------------------------------------------

/// Counts existing built instances + pending blueprints targeting structure_type on z (and optional storey).
/datum/fortress_state/proc/fort_count_planned_or_built(structure_type, blueprint_type, z_level, filter_storey = null)
	. = 0
	for(var/obj/structure/blueprint/bp as anything in GLOB.fortress_blueprints)
		if(QDELETED(bp) || !isturf(bp.loc) || bp.z != z_level)
			continue
		if(!isnull(filter_storey) && storey_of(bp) != filter_storey)
			continue
		if((blueprint_type && istype(bp, blueprint_type)) || (structure_type && ispath(bp.target_structure, structure_type)))
			.++
	if(!structure_type)
		return
	if(ispath(structure_type, /obj/structure/bed/hospital))
		for(var/obj/structure/bed/hospital/B as anything in GLOB.hospital_beds)
			if(!QDELETED(B) && isturf(B.loc) && B.z == z_level && (isnull(filter_storey) || storey_of(B) == filter_storey))
				.++
		return
	if(ispath(structure_type, /obj/structure/bed))
		for(var/obj/structure/bed/B as anything in GLOB.sleeping_beds)
			if(!QDELETED(B) && isturf(B.loc) && B.z == z_level && (isnull(filter_storey) || storey_of(B) == filter_storey))
				.++
		return
	if(ispath(structure_type, /obj/structure/trade_depot))
		for(var/obj/structure/trade_depot/D as anything in GLOB.trade_depots)
			if(!QDELETED(D) && isturf(D.loc) && D.z == z_level)
				.++
		return
	if(ispath(structure_type, /obj/structure/job_board))
		for(var/obj/structure/job_board/JB as anything in GLOB.job_boards)
			if(!QDELETED(JB) && isturf(JB.loc) && JB.z == z_level)
				.++
		return
	if(!isturf(fort_stair_turf))
		return
	for(var/obj/structure/S in range(32, fort_stair_turf)) // any storey: checked against filter_storey below
		if(QDELETED(S) || !istype(S, structure_type))
			continue
		if(!isnull(filter_storey) && storey_of(S) != filter_storey)
			continue
		.++

/// TRUE when a blueprint of bp_type can be cleanly placed at (T, storey) inside allowed_turfs without blocking doorways.
/proc/fort_can_place_blueprint_at(turf/T, storey, bp_type, list/allowed_turfs = null, list/keep_clear = null)
	if(!isturf(T))
		return FALSE
	var/obj/structure/blueprint/proto = bp_type
	var/xs = initial(proto.x_size) || 1
	var/ys = initial(proto.y_size) || 1
	if(T.x + xs - 1 > world.maxx || T.y + ys - 1 > world.maxy)
		return FALSE
	for(var/turf/C as anything in block(T, locate(T.x + xs - 1, T.y + ys - 1, T.z)))
		if(allowed_turfs && !(C in allowed_turfs))
			return FALSE
		if(keep_clear && (C in keep_clear))
			return FALSE
		if(!storey_walkable(C, storey) || storey_wall_at(C, storey) || fort_cell_has_fluid(C, storey))
			return FALSE
		if(storey_piece_at(C, storey, /obj/structure/storey/stairs) || storey_piece_at(C, storey, /obj/structure/storey/ladder))
			return FALSE
		for(var/atom/movable/AM as anything in storey_contents_at(C, storey))
			if(istype(AM, /obj/structure/blueprint) || (istype(AM, /obj/structure) && !istype(AM, /obj/structure/storey)))
				return FALSE
	return TRUE

/// Places one blueprint of bp_type on the first valid tile of room_turfs (avoiding keep_clear aisles).
/datum/fortress_state/proc/fort_place_room_blueprint(list/room_turfs, storey, bp_type, list/keep_clear = null, face_dir = SOUTH)
	for(var/turf/T as anything in room_turfs)
		if(!fort_can_place_blueprint_at(T, storey, bp_type, room_turfs, keep_clear))
			continue
		var/obj/structure/blueprint/placed = storey_new(bp_type, T, storey)
		placed.setDir(face_dir)
		placed.update_appearance()
		return placed
	return null

/// Places a door blueprint on doorway turf T on storey if neither a door nor blueprint stands there yet.
/datum/fortress_state/proc/fort_ensure_door_at(turf/T, storey = FORT_PLAN_STOREY)
	if(!isturf(T) || !storey_walkable(T, storey) || storey_wall_at(T, storey) || fort_cell_has_fluid(T, storey))
		return FALSE
	if(storey_locate_at(/obj/structure/mineral_door, T, storey) || storey_locate_at(/obj/structure/blueprint, T, storey))
		return FALSE
	var/obj/structure/blueprint/door/placed = storey_new(/obj/structure/blueprint/door, T, storey)
	placed.update_appearance()
	return TRUE

/// Ensures a stockpile or location/room zone of kind exists covering room_turfs on storey.
/datum/fortress_state/proc/fort_ensure_zone(zone_name, kind, list/room_turfs, storey = FORT_PLAN_STOREY, one_per_fort = TRUE)
	if(!fort_room_ready(room_turfs, storey))
		return null
	if(one_per_fort)
		for(var/datum/stockpile/S as anything in stockpiles)
			if(S.kind == kind)
				return S
	var/list/bounds = fort_turfs_bounds(room_turfs)
	if(!bounds)
		return null
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.z == bounds[5] && S.storey == storey && S.x1 <= bounds[1] + bounds[3] - 1 && bounds[1] <= S.x2 && S.y1 <= bounds[2] + bounds[4] - 1 && bounds[2] <= S.y2)
			return S
	var/chosen_name = stockpile_named(zone_name) ? free_zone_name(kind) : zone_name
	var/res = add_stockpile(chosen_name, kind, bounds[1], bounds[2], bounds[5], bounds[3], bounds[4], storey)
	return istype(res, /datum/stockpile) ? res : null

/// Planned underground farm plot tiles inside the Phase 2 farm chamber (leaving a central walking aisle).
/datum/fortress_state/proc/fort_farm_spots()
	. = list()
	if(!isturf(fort_stair_turf) || !(fort_axis_dir in GLOB.cardinals) || !storey_map())
		return
	for(var/f in list(8, 9, 11, 12))
		for(var/s in list(-6, -5, -4))
			var/turf/T = fort_rel_turf(f, s)
			if(T && storey_floor_at(T, FORT_PLAN_STOREY) && !storey_wall_at(T, FORT_PLAN_STOREY) && !fort_cell_has_fluid(T, FORT_PLAN_STOREY))
				. += T

// ---- 4. staged Dwarf Fortress architectural planner (SSfortress) ----------------------

/// Runs every 30s on SSfortress (and on embark arrival): advances the fortress's
/// underground excavation, stockpiles, workshops, farms, bedrooms, tavern, temple,
/// industry, hospital, tombs, and trade depot as previous rooms finish.
/datum/fortress_state/proc/check_fort_plan()
	if(!auto_fort || GLOB.adventure || fallen)
		return
	var/has_ai_worker = FALSE
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(!QDELETED(H) && H.stat != DEAD && !H.is_child() && dwarf_ai_allowed(H) && !H.client && !ps13_discord_mob_played(H))
			has_ai_worker = TRUE
			break
	if(!has_ai_worker)
		return
	if(!storey_map())
		return
	if(!fort_ensure_entrance())
		return
	// Wait until a miner finishes carving the entrance stairwell down into storey -1.
	if(!fort_entrance_stairs_at(fort_stair_turf))
		return

	var/z_lvl = fort_stair_turf.z
	// Cap active blueprints placed by the auto-planner so haulers/builders finish current benches before queuing dozens more.
	var/pending_bps = 0
	for(var/obj/structure/blueprint/bp as anything in GLOB.fortress_blueprints)
		if(!QDELETED(bp) && bp.z == z_lvl)
			pending_bps++

	// ---- PHASE 1: Entryway Airlock, Main Spine (f=1..7), and Segregated Stockpiles ----
	var/list/p1_spine = fort_rel_box(1, 1, 0, 0) + fort_rel_box(2, 7, -1, 1)
	var/list/p1_left_door = fort_rel_box(4, 4, -2, -2)
	var/list/p1_food_room = fort_rel_box(2, 4, -6, -3)
	var/list/p1_drink_room = fort_rel_box(5, 6, -6, -3)
	var/list/p1_right_door = fort_rel_box(4, 4, 2, 2)
	var/list/p1_wood_stone_room = fort_rel_box(2, 4, 3, 6)
	var/list/p1_general_room = fort_rel_box(5, 6, 3, 6)

	var/p1_undug = 0
	p1_undug += fort_designate_turfs(p1_spine)
	p1_undug += fort_designate_turfs(p1_left_door + p1_food_room + p1_drink_room)
	p1_undug += fort_designate_turfs(p1_right_door + p1_wood_stone_room + p1_general_room)

	fort_ensure_zone("Larder", "food", p1_food_room, FORT_PLAN_STOREY)
	fort_ensure_zone("Cellar", "drink", p1_drink_room, FORT_PLAN_STOREY)
	fort_ensure_zone("Timber and Stone", "stone and wood", p1_wood_stone_room, FORT_PLAN_STOREY)
	fort_ensure_zone("Storehouse", STOCKPILE_ANYTHING, p1_general_room, FORT_PLAN_STOREY)

	var/turf/airlock_turf = fort_rel_turf(1, 0)
	if(airlock_turf && pending_bps < 6)
		if(fort_ensure_door_at(airlock_turf, FORT_PLAN_STOREY))
			pending_bps++
	if(pending_bps < 6 && !fort_count_planned_or_built(/obj/structure/job_board, /obj/structure/blueprint/job_board, z_lvl))
		var/list/jb_spots = fort_rel_box(2, 3, -1, -1) + fort_rel_box(2, 3, 1, 1)
		if(fort_place_room_blueprint(jb_spots, FORT_PLAN_STOREY, /obj/structure/blueprint/job_board))
			pending_bps++

	fort_stage = max(fort_stage, 1)
	if(p1_undug > 6)
		return

	// ---- PHASE 2: Underground Muddy Farm Chamber & Core Craft Workshops (f=8..13) ----
	var/list/p2_spine = fort_rel_box(8, 13, -1, 1)
	var/list/p2_farm_door = fort_rel_box(10, 10, -2, -2)
	var/list/p2_farm_room = fort_rel_box(8, 12, -6, -3)
	var/list/p2_shop_door = fort_rel_box(10, 10, 2, 2)
	var/list/p2_shop_room = fort_rel_box(8, 12, 3, 7)
	var/list/p2_shop_aisle = fort_rel_box(10, 10, 2, 5) + fort_rel_box(8, 12, 3, 3)

	var/p2_undug = 0
	p2_undug += fort_designate_turfs(p2_spine)
	p2_undug += fort_designate_turfs(p2_farm_door + p2_farm_room)
	p2_undug += fort_designate_turfs(p2_shop_door + p2_shop_room)

	if(fort_room_ready(p2_shop_room, FORT_PLAN_STOREY))
		var/list/core_shops = list(
			list(/obj/structure/crafter/carpenter_table, /obj/structure/blueprint/large/carpenters_table),
			list(/obj/structure/crafter/workbench, /obj/structure/blueprint/large/workbench),
			list(/obj/structure/crafter/stonecutter_table, /obj/structure/blueprint/craftsdwarf_table),
		)
		for(var/list/shop_spec as anything in core_shops)
			if(pending_bps >= 8)
				break
			if(!fort_count_planned_or_built(shop_spec[1], shop_spec[2], z_lvl))
				if(fort_place_room_blueprint(p2_shop_room, FORT_PLAN_STOREY, shop_spec[2], p2_shop_aisle))
					pending_bps++

	fort_stage = max(fort_stage, 2)
	if(p2_undug > 6)
		return

	// ---- PHASE 3: Tavern / Dining Hall, Temple, and Private Bedrooms (f=14..22) ----
	var/list/p3_spine = fort_rel_box(14, 22, -1, 1)
	var/list/p3_tavern_door = fort_rel_box(16, 16, -2, -2)
	var/list/p3_tavern_room = fort_rel_box(14, 18, -7, -3)
	var/list/p3_tavern_aisle = fort_rel_box(16, 16, -5, -2) + fort_rel_box(14, 18, -3, -3)
	var/list/p3_temple_door = fort_rel_box(21, 21, -2, -2)
	var/list/p3_temple_room = fort_rel_box(20, 22, -6, -3)

	var/p3_undug = 0
	p3_undug += fort_designate_turfs(p3_spine)
	p3_undug += fort_designate_turfs(p3_tavern_door + p3_tavern_room)
	p3_undug += fort_designate_turfs(p3_temple_door + p3_temple_room)

	// Private 2x2 bedrooms scaling with living adult/child population (up to 12 alcoves across two sub-halls).
	var/wanted_beds = clamp(population(), 4, 12)
	var/list/bed_hall_1 = fort_rel_box(16, 16, 2, 10)
	p3_undug += fort_designate_turfs(bed_hall_1)
	var/list/bedroom_specs = list(
		list(14, 15, 3, 4, 15, 3),
		list(17, 18, 3, 4, 17, 3),
		list(14, 15, 6, 7, 15, 6),
		list(17, 18, 6, 7, 17, 6),
		list(14, 15, 9, 10, 15, 9),
		list(17, 18, 9, 10, 17, 9),
	)
	if(wanted_beds > 6)
		p3_undug += fort_designate_turfs(fort_rel_box(21, 21, 2, 10))
		bedroom_specs += list(
			list(19, 20, 3, 4, 20, 3),
			list(22, 23, 3, 4, 22, 3),
			list(19, 20, 6, 7, 20, 6),
			list(22, 23, 6, 7, 22, 6),
			list(19, 20, 9, 10, 20, 9),
			list(22, 23, 9, 10, 22, 9),
		)
	var/bedrooms_needed = min(wanted_beds, length(bedroom_specs))
	for(var/bi in 1 to bedrooms_needed)
		var/list/bspec = bedroom_specs[bi]
		var/list/broom = fort_rel_box(bspec[1], bspec[2], bspec[3], bspec[4])
		p3_undug += fort_designate_turfs(broom)
		if(fort_room_ready(broom, FORT_PLAN_STOREY))
			fort_ensure_zone("Quarters [bi]", FORTRESS_BEDROOM, broom, FORT_PLAN_STOREY, one_per_fort = FALSE)
			var/has_bed_here = FALSE
			for(var/turf/BT as anything in broom)
				if(storey_locate_at(/obj/structure/bed, BT, FORT_PLAN_STOREY) || storey_locate_at(/obj/structure/blueprint/bed, BT, FORT_PLAN_STOREY))
					has_bed_here = TRUE
					break
			if(!has_bed_here && pending_bps < 10)
				var/turf/door_step = fort_rel_turf(bspec[5], bspec[6])
				if(fort_place_room_blueprint(broom, FORT_PLAN_STOREY, /obj/structure/blueprint/bed, door_step ? list(door_step) : null))
					pending_bps++

	// Furnish Tavern & Temple once dug.
	if(fort_room_ready(p3_tavern_room, FORT_PLAN_STOREY))
		fort_ensure_zone("The Hearth Hall", FORTRESS_TAVERN, p3_tavern_room, FORT_PLAN_STOREY)
		var/turf/tav_door = fort_rel_turf(16, -2)
		if(tav_door && pending_bps < 10 && fort_ensure_door_at(tav_door, FORT_PLAN_STOREY))
			pending_bps++
		var/tables_here = 0
		var/chairs_here = 0
		var/barrels_here = 0
		for(var/turf/TT as anything in p3_tavern_room)
			for(var/atom/movable/AM as anything in storey_contents_at(TT, FORT_PLAN_STOREY))
				if(istype(AM, /obj/structure/table) || istype(AM, /obj/structure/blueprint/wood_table) || istype(AM, /obj/structure/blueprint/stone_table))
					tables_here++
				else if(istype(AM, /obj/structure/chair) || istype(AM, /obj/structure/blueprint/wood_chair) || istype(AM, /obj/structure/blueprint/stone_chair))
					chairs_here++
				else if(istype(AM, /obj/structure/barrel) || istype(AM, /obj/structure/blueprint/barrel))
					barrels_here++
		if(tables_here < 2 && pending_bps < 10)
			if(fort_place_room_blueprint(p3_tavern_room, FORT_PLAN_STOREY, /obj/structure/blueprint/stone_table, p3_tavern_aisle))
				pending_bps++
		if(chairs_here < 4 && pending_bps < 10)
			if(fort_place_room_blueprint(p3_tavern_room, FORT_PLAN_STOREY, /obj/structure/blueprint/stone_chair, p3_tavern_aisle))
				pending_bps++
		if(barrels_here < 1 && pending_bps < 10)
			if(fort_place_room_blueprint(p3_tavern_room, FORT_PLAN_STOREY, /obj/structure/blueprint/barrel, p3_tavern_aisle))
				pending_bps++

	if(fort_room_ready(p3_temple_room, FORT_PLAN_STOREY))
		fort_ensure_zone("Shrine of the Mountain", FORTRESS_TEMPLE, p3_temple_room, FORT_PLAN_STOREY)
		var/turf/tem_door = fort_rel_turf(21, -2)
		if(tem_door && pending_bps < 10 && fort_ensure_door_at(tem_door, FORT_PLAN_STOREY))
			pending_bps++

	fort_stage = max(fort_stage, 3)
	if(p3_undug > 6)
		return

	// ---- PHASE 4: Brewery & Kitchen, Smithy & Foundry, Tailoring, Hospital, Tomb & Surface Trade Depot ----
	var/list/p4_spine = fort_rel_box(23, 28, -1, 1)
	var/list/p4_kitchen_door = fort_rel_box(26, 26, -2, -2)
	var/list/p4_kitchen_room = fort_rel_box(24, 28, -7, -3)
	var/list/p4_kitchen_aisle = fort_rel_box(26, 26, -5, -2) + fort_rel_box(24, 28, -3, -3)
	var/list/p4_smithy_door = fort_rel_box(26, 26, 2, 2)
	var/list/p4_smithy_room = fort_rel_box(24, 28, 3, 7)
	var/list/p4_smithy_aisle = fort_rel_box(26, 26, 2, 5) + fort_rel_box(24, 28, 3, 3)

	var/p4_undug = 0
	p4_undug += fort_designate_turfs(p4_spine)
	p4_undug += fort_designate_turfs(p4_kitchen_door + p4_kitchen_room)
	p4_undug += fort_designate_turfs(p4_smithy_door + p4_smithy_room)

	if(fort_room_ready(p4_kitchen_room, FORT_PLAN_STOREY))
		var/list/kitchen_shops = list(
			list(/obj/structure/quern, /obj/structure/blueprint/quern),
			list(/obj/structure/stove, /obj/structure/blueprint/stove),
			list(/obj/structure/brewery/l, /obj/structure/blueprint/large/brewery),
			list(/obj/structure/barrel, /obj/structure/blueprint/barrel),
			list(/obj/structure/oven, /obj/structure/blueprint/oven),
		)
		for(var/list/kspec as anything in kitchen_shops)
			if(pending_bps >= 10)
				break
			var/want_count = (kspec[1] == /obj/structure/barrel) ? 2 : 1
			if(fort_count_planned_or_built(kspec[1], kspec[2], z_lvl, FORT_PLAN_STOREY) < want_count)
				if(fort_place_room_blueprint(p4_kitchen_room, FORT_PLAN_STOREY, kspec[2], p4_kitchen_aisle))
					pending_bps++

	if(fort_room_ready(p4_smithy_room, FORT_PLAN_STOREY))
		if(pending_bps < 10 && !fort_count_planned_or_built(/obj/structure/smelter, /obj/structure/blueprint/smelter, z_lvl))
			if(fort_place_room_blueprint(p4_smithy_room, FORT_PLAN_STOREY, /obj/structure/blueprint/smelter, p4_smithy_aisle))
				pending_bps++
		if(pending_bps < 10 && !fort_count_planned_or_built(/obj/structure/forge, /obj/structure/blueprint/forge, z_lvl))
			if(fort_place_room_blueprint(p4_smithy_room, FORT_PLAN_STOREY, /obj/structure/blueprint/forge, p4_smithy_aisle))
				pending_bps++
		if(pending_bps < 10 && !fort_count_planned_or_built(/obj/structure/anvil, /obj/structure/blueprint/anvil, z_lvl) && fort_count_ingots_near() >= FORT_INGOT_ANVIL_MIN)
			if(fort_place_room_blueprint(p4_smithy_room, FORT_PLAN_STOREY, /obj/structure/blueprint/anvil, p4_smithy_aisle))
				pending_bps++
		//Quench water barrel in the smithy for forging.
		var/smithy_barrel = FALSE
		for(var/turf/ST as anything in p4_smithy_room)
			if(storey_locate_at(/obj/structure/barrel, ST, FORT_PLAN_STOREY) || storey_locate_at(/obj/structure/blueprint/barrel, ST, FORT_PLAN_STOREY))
				smithy_barrel = TRUE
				break
		if(!smithy_barrel && pending_bps < 10)
			if(fort_place_room_blueprint(p4_smithy_room, FORT_PLAN_STOREY, /obj/structure/blueprint/barrel, p4_smithy_aisle))
				pending_bps++

	// Loom, Tailor's Table, and Hospital Bed once fiber/cloth exists.
	if(pending_bps < 10 && fort_room_ready(p2_shop_room, FORT_PLAN_STOREY) && fort_has_textile_fiber())
		if(!fort_count_planned_or_built(/obj/structure/loom, /obj/structure/blueprint/loom, z_lvl))
			if(fort_place_room_blueprint(p2_shop_room, FORT_PLAN_STOREY, /obj/structure/blueprint/loom, p2_shop_aisle))
				pending_bps++
		if(pending_bps < 10 && !fort_count_planned_or_built(/obj/structure/crafter/tailor_table, /obj/structure/blueprint/tailor_table, z_lvl))
			if(fort_place_room_blueprint(p2_shop_room, FORT_PLAN_STOREY, /obj/structure/blueprint/tailor_table, p2_shop_aisle))
				pending_bps++
	if(pending_bps < 10 && !fort_count_planned_or_built(/obj/structure/bed/hospital, /obj/structure/blueprint/hospital_bed, z_lvl) && fort_has_cloth_near())
		var/list/hosp_room = fort_rel_box(29, 31, 3, 5)
		var/list/hosp_door = fort_rel_box(30, 30, 2, 2)
		fort_designate_turfs(fort_rel_box(29, 31, -1, 1) + hosp_door + hosp_room)
		if(fort_room_ready(hosp_room, FORT_PLAN_STOREY))
			if(fort_place_room_blueprint(hosp_room, FORT_PLAN_STOREY, /obj/structure/blueprint/hospital_bed, hosp_door))
				pending_bps++

	// Surface Trade Depot near the entrance so caravans can trade.
	if(pending_bps < 10 && !fort_count_planned_or_built(/obj/structure/trade_depot, /obj/structure/blueprint/trade_depot, z_lvl))
		fort_place_surface_depot()

	// Tomb & Sarcophagus whenever a fallen dwarf needs burial.
	if(pending_bps < 10 && fort_needs_tomb())
		var/list/tomb_room = fort_rel_box(29, 31, -5, -3)
		var/list/tomb_door = fort_rel_box(30, 30, -2, -2)
		fort_designate_turfs(fort_rel_box(29, 31, -1, 1) + tomb_door + tomb_room)
		if(fort_room_ready(tomb_room, FORT_PLAN_STOREY))
			fort_ensure_zone("Hall of Ancestors", FORTRESS_TOMB, tomb_room, FORT_PLAN_STOREY, one_per_fort = FALSE)
			if(fort_place_room_blueprint(tomb_room, FORT_PLAN_STOREY, /obj/structure/blueprint/sarcophagus, tomb_door))
				pending_bps++

	if(!p4_undug)
		fort_stage = max(fort_stage, 5)
	else
		fort_stage = max(fort_stage, 4)

/// Places a surface Trade Depot blueprint on a clear 3x3 patch 5..11 tiles from fort_stair_turf.
/datum/fortress_state/proc/fort_place_surface_depot()
	if(!isturf(fort_stair_turf))
		return FALSE
	var/turf/landing = get_step(fort_stair_turf, fort_landing_dir)
	for(var/turf/T as anything in RANGE_TURFS(11, fort_stair_turf))
		var/dist = get_dist(fort_stair_turf, T)
		if(dist < 5 || dist > 11)
			continue
		var/clear_patch = TRUE
		for(var/turf/N as anything in RANGE_TURFS(1, T))
			if(N == fort_stair_turf || N == landing || !storey_walkable(N, 0) || N.is_blocked_turf(TRUE, storey = 0) || fort_cell_has_fluid(N, 0))
				clear_patch = FALSE
				break
			if(stockpile_at(N, 0) || storey_locate_at(/obj/structure, N, 0))
				clear_patch = FALSE
				break
		if(!clear_patch)
			continue
		var/obj/structure/blueprint/trade_depot/bp = storey_new(/obj/structure/blueprint/trade_depot, T, 0)
		bp.update_appearance()
		return TRUE
	return FALSE

/// Counts metal ingots available around the fortress.
/datum/fortress_state/proc/fort_count_ingots_near()
	. = 0
	if(!isturf(fort_stair_turf))
		return
	for(var/atom/movable/AM in range(28, fort_stair_turf)) // any storey: fortress supply count across surface & caves
		if(istype(AM, /obj/item/ingot) && isturf(AM.loc))
			.++
		else if(istype(AM, /obj/structure/closet/crate))
			for(var/obj/item/ingot/I in AM.contents)
				.++

/// TRUE when pig tail, cotton, wool, string, or cloth exists around the fortress.
/datum/fortress_state/proc/fort_has_textile_fiber()
	if(!isturf(fort_stair_turf))
		return FALSE
	for(var/atom/movable/AM in range(28, fort_stair_turf)) // any storey: checks surface & underground stores
		if(istype(AM, /obj/item/stack/sheet/cloth) || istype(AM, /obj/item/stack/sheet/string) || istype(AM, /obj/item/stack/sheet/wool) || istype(AM, /obj/item/growable/pig_tail) || istype(AM, /obj/item/growable/cotton))
			return TRUE
		if(istype(AM, /obj/structure/closet/crate))
			for(var/obj/item/inner in AM.contents)
				if(istype(inner, /obj/item/stack/sheet/cloth) || istype(inner, /obj/item/stack/sheet/string) || istype(inner, /obj/item/stack/sheet/wool))
					return TRUE
	return FALSE

/// TRUE when woven cloth sheets exist around the fortress (for hospital beds / sacks).
/datum/fortress_state/proc/fort_has_cloth_near()
	var/total = 0
	if(!isturf(fort_stair_turf))
		return FALSE
	for(var/atom/movable/AM in range(28, fort_stair_turf)) // any storey: checks surface & underground stores
		if(istype(AM, /obj/item/stack/sheet/cloth))
			var/obj/item/stack/sheet/cloth/C = AM
			total += C.amount
		else if(istype(AM, /obj/structure/closet/crate))
			for(var/obj/item/stack/sheet/cloth/C in AM.contents)
				total += C.amount
		if(total >= 2)
			return TRUE
	return FALSE

/// TRUE when a dead unburied fortress dwarf exists and no empty sarcophagus/blueprint is ready.
/datum/fortress_state/proc/fort_needs_tomb()
	var/unburied = 0
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(!QDELETED(H) && H.stat == DEAD && isturf(H.loc))
			unburied++
	if(!unburied || !isturf(fort_stair_turf))
		return FALSE
	var/free_graves = 0
	for(var/obj/structure/blueprint/sarcophagus/bp as anything in GLOB.fortress_blueprints)
		if(!QDELETED(bp) && bp.z == fort_stair_turf.z)
			free_graves++
	for(var/obj/structure/closet/crate/sarcophagus/S in range(32, fort_stair_turf)) // any storey: counts empty tombs in fortress
		if(!QDELETED(S) && !(locate(/mob/living/carbon/human) in S.contents))
			free_graves++
	return free_graves < unburied

// ---- 5. Dwarf Fortress profession & skill-specialized labor dispatch ------------------

/// Dispatches trade-matched work first based on H's profession, explicit labor assignments,
/// and trained skills, before falling back to general colony labor.
/proc/dwarf_ai_work_by_trade(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/prof = H.fortress_profession
	var/is_miner = (prof == "Miner") || labor_given_by_name(H, FORTRESS_LABOR_MINE) || (H.get_skill_level(/datum/skill/mining) >= SKILL_LEVEL_ADEQUATE)
	var/is_logger = (prof == "Woodcutter") || (H.get_skill_level(/datum/skill/logging) >= SKILL_LEVEL_ADEQUATE) || (H.get_skill_level(/datum/skill/carpentry) >= SKILL_LEVEL_ADEQUATE)
	var/is_mason_builder = (prof == "Mason" || prof == "Builder") || (H.get_skill_level(/datum/skill/masonry) >= SKILL_LEVEL_ADEQUATE) || (H.get_skill_level(/datum/skill/construction) >= SKILL_LEVEL_ADEQUATE)
	var/is_farmer = (prof == "Farmer") || labor_given_by_name(H, FORTRESS_LABOR_FARM) || (H.get_skill_level(/datum/skill/farming) >= SKILL_LEVEL_ADEQUATE)
	var/is_cook = (prof == "Cook") || (H.get_skill_level(/datum/skill/cooking) >= SKILL_LEVEL_ADEQUATE)
	var/is_smith = (prof == "Blacksmith") || (H.get_skill_level(/datum/skill/smithing) >= SKILL_LEVEL_ADEQUATE)

	if(is_miner && can_work_labor(H, FORTRESS_LABOR_MINE))
		if(dwarf_ai_dig_fort_entrance(H, controller))
			return TRUE
		if(dwarf_ai_labour_kind(H, controller, chop_only = FALSE))
			return TRUE
		if(dwarf_ai_dig_farm_soil(H, controller))
			return TRUE

	if(is_logger)
		if(can_work_labor(H, FORTRESS_LABOR_MINE) && dwarf_ai_labour_kind(H, controller, chop_only = TRUE))
			return TRUE
		if(can_work_labor(H, FORTRESS_LABOR_MINE) && dwarf_ai_break_empty_wagon(H, controller))
			return TRUE
		if(can_work_labor(H, FORTRESS_LABOR_WORKSHOP) && dwarf_ai_saw_planks(H, controller))
			return TRUE
		if(can_work_labor(H, FORTRESS_LABOR_MINE) && dwarf_ai_auto_chop(H, controller))
			return TRUE

	if(is_mason_builder && can_work_labor(H, FORTRESS_LABOR_WORKSHOP))
		if(dwarf_ai_build_blueprint(H, controller))
			return TRUE
		if(dwarf_ai_chisel_bricks(H, controller))
			return TRUE
		if(dwarf_ai_smooth_or_engrave(H, controller))
			return TRUE

	if(is_farmer && can_work_labor(H, FORTRESS_LABOR_FARM))
		if(dwarf_ai_farm(H, controller))
			return TRUE
		if(dwarf_ai_lay_farm_plots(H, controller))
			return TRUE
		if(dwarf_ai_till_surface_soil(H, controller))
			return TRUE
		if(dwarf_ai_shear(H, controller) || dwarf_ai_husbandry(H, controller) || dwarf_ai_keep_bees(H, controller))
			return TRUE

	if(is_cook && can_work_labor(H, FORTRESS_LABOR_WORKSHOP))
		if(dwarf_ai_craft(H, controller))
			return TRUE

	if(is_smith && can_work_labor(H, FORTRESS_LABOR_WORKSHOP))
		if(dwarf_ai_craft(H, controller))
			return TRUE
		if(dwarf_ai_auto_smelt_ore(H, controller))
			return TRUE
		if(dwarf_ai_auto_equip_fort(H, controller))
			return TRUE

	return FALSE

/// Filtered designation worker so Miners prioritize rock/channel designations and Woodcutters prioritize tree-felling designations.
/proc/dwarf_ai_labour_kind(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, chop_only = FALSE)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !length(fort.designations))
		return FALSE
	var/storey = storey_of(H)
	var/list/best_same
	var/best_same_dist = INFINITY
	var/list/best_conn
	var/best_conn_score = INFINITY
	for(var/key in fort.designations)
		var/kind = fort.designations[key]
		if(chop_only ? (kind != DESIGNATE_CHOP) : (kind == DESIGNATE_CHOP))
			continue
		var/list/spot = fort.designation_spot_cached(key)
		if(!spot)
			continue
		var/spot_storey = spot[2]
		var/delta = abs(spot_storey - storey)
		if(delta > DWARF_AI_MAX_STOREY_DELTA)
			continue
		var/turf/T = spot[1]
		if(T.z != H.z || controller.has_failed(T) || !fort.burrow_allows_tile(H, T, spot_storey))
			continue
		var/dist = get_dist(H, T)
		if(dist > DWARF_AI_PATH_RANGE)
			continue
		if(delta == 0 && dist >= best_same_dist)
			continue
		var/conn_score = dist + delta * 8
		if(delta > 0 && (best_same || conn_score >= best_conn_score))
			continue
		if(!designation_open(kind, T, spot_storey))
			continue
		if(kind != DESIGNATE_CHOP && !dwarf_ai_stand_beside(H, T, spot_storey))
			continue
		if(delta == 0)
			best_same_dist = dist
			best_same = list(key, T, spot_storey, kind)
		else
			best_conn_score = conn_score
			best_conn = list(key, T, spot_storey, kind)
	var/list/job = best_same || best_conn
	if(!job)
		return FALSE
	var/behaviour = chop_only ? TOOL_AXE : TOOL_PICKAXE
	if(!dwarf_ai_tool(H, behaviour))
		var/obj/item/tool = dwarf_ai_loose_tool(H, controller, behaviour)
		if(!tool)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tool)
		return TRUE
	controller.blackboard["dwarf_work_storey"] = job[3]
	if(job[4] == DESIGNATE_DIG)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/dig, job[2])
	else if(job[4] == DESIGNATE_CHANNEL)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/dig/channel, job[2])
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/chop, designation_tree_at(job[2], job[3]))
	return TRUE

// ---- 6. raw material processing & ongoing colony maintenance --------------------------

/// General material processing called for any available worker when blueprints/reserves need planks, bricks, or ingots.
/proc/dwarf_ai_process_materials(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(can_work_labor(H, FORTRESS_LABOR_MINE) && dwarf_ai_dig_fort_entrance(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_WORKSHOP))
		if(dwarf_ai_saw_planks(H, controller))
			return TRUE
		if(dwarf_ai_chisel_bricks(H, controller))
			return TRUE
	return FALSE

/// Ongoing fortress maintenance after hauling & basic survival checks.
/proc/dwarf_ai_fort_upkeep(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(can_work_labor(H, FORTRESS_LABOR_MINE))
		if(dwarf_ai_dig_fort_entrance(H, controller))
			return TRUE
		if(dwarf_ai_break_empty_wagon(H, controller))
			return TRUE
		if(dwarf_ai_dig_farm_soil(H, controller))
			return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_FARM))
		if(dwarf_ai_lay_farm_plots(H, controller))
			return TRUE
		if(dwarf_ai_till_surface_soil(H, controller))
			return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_WORKSHOP))
		if(dwarf_ai_auto_smelt_ore(H, controller))
			return TRUE
		if(dwarf_ai_auto_equip_fort(H, controller))
			return TRUE
		if(dwarf_ai_smooth_or_engrave(H, controller))
			return TRUE
	return FALSE

/// Digs the planned surface entrance stairwell down into storey -1 from its cardinal top landing.
/proc/dwarf_ai_dig_fort_entrance(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !fort.auto_fort || GLOB.adventure || !storey_map())
		return FALSE
	if(!isturf(fort.fort_stair_turf) || !(fort.fort_landing_dir in GLOB.cardinals))
		return FALSE
	if(fort_entrance_stairs_at(fort.fort_stair_turf))
		return FALSE
	if(fort.fort_stair_turf.z != H.z || abs(storey_of(H)) > DWARF_AI_MAX_STOREY_DELTA)
		return FALSE
	var/turf/landing = get_step(fort.fort_stair_turf, fort.fort_landing_dir)
	if(!landing || controller.has_failed(landing) || !fort.burrow_allows_tile(H, landing, 0))
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_PICKAXE))
		var/obj/item/pick = dwarf_ai_loose_tool(H, controller, TOOL_PICKAXE)
		if(!pick)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, pick)
		return TRUE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fort_dig_entrance, landing)
	return TRUE

/datum/ai_behavior/dwarf_need/fort_dig_entrance
	required_distance = 0

/datum/ai_behavior/dwarf_need/fort_dig_entrance/setup(datum/ai_controller/controller, turf/landing)
	. = ..()
	if(!.)
		return FALSE
	controller.blackboard["dwarf_target_storey"] = 0

/datum/ai_behavior/dwarf_need/fort_dig_entrance/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/landing)
	var/datum/fortress_state/fort = GLOB.fortress
	return fort && isturf(fort.fort_stair_turf) && !fort_entrance_stairs_at(fort.fort_stair_turf)

/datum/ai_behavior/dwarf_need/fort_dig_entrance/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/landing)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || storey_of(H) != 0 || get_turf(H) != landing || !isturf(fort.fort_stair_turf))
		return FALSE
	var/obj/item/pick = dwarf_ai_tool(H, TOOL_PICKAXE)
	if(!pick || !dwarf_ai_wield(H, pick))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_dig_entrance), H, controller, fort.fort_stair_turf, pick)
	return TRUE

/proc/dwarf_ai_run_dig_entrance(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/stair_turf, obj/item/pick)
	if(!QDELETED(H) && istype(stair_turf) && !QDELETED(pick) && storey_of(H) == 0 && H.Adjacent(stair_turf))
		H.face_atom(stair_turf)
		stair_turf.try_digdown(pick, H)
		if(fort_entrance_stairs_at(stair_turf))
			GLOB.fortress?.check_fort_plan()
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// Counts missing planks and stone bricks across active blueprints on H's z-level.
/proc/dwarf_ai_blueprint_deficits(z_level)
	var/need_planks = 0
	var/need_stone = 0
	for(var/obj/structure/blueprint/bp as anything in GLOB.fortress_blueprints)
		if(QDELETED(bp) || !isturf(bp.loc) || bp.z != z_level)
			continue
		if(length(bp.reqs))
			for(var/req in bp.reqs)
				var/miss = max(0, bp.get_req_amount(req) - bp.get_amount(req))
				if(!miss)
					continue
				if(req == /obj/item/stack/sheet/planks || req == PART_PLANKS || (islist(req) && (PART_PLANKS in req)))
					need_planks += miss
				if(req == /obj/item/stack/sheet/stone || req == PART_STONE)
					need_stone += miss
		else if(istype(bp, /obj/structure/blueprint/wall) || istype(bp, /obj/structure/blueprint/floor))
			var/have_amt = length(bp.contents) ? bp.get_amount(bp.contents[1].type) : 0
			var/miss_wf = max(0, bp.get_req_amount(null) - have_amt)
			if(istype(bp, /obj/structure/blueprint/floor/wooden))
				need_planks += miss_wf
			else
				need_stone += miss_wf
	return list("planks" = need_planks, "stone" = need_stone)

/// Splits large logs and saws logs into planks with an axe when plank reserves fall below target.
/proc/dwarf_ai_saw_planks(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!length(GLOB.fortress?.stockpiles) && !length(GLOB.fortress_blueprints))
		return FALSE
	var/list/deficits = dwarf_ai_blueprint_deficits(H.z)
	var/target_planks = max(FORT_PLANK_TARGET, deficits["planks"] + 8)
	var/have_planks = 0
	var/have_coal = FALSE
	var/small_logs = 0
	var/obj/item/log/best_log
	var/best_score = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, 18))
		if(istype(AM, /obj/item/stack/sheet/planks))
			var/obj/item/stack/sheet/planks/P = AM
			have_planks += P.amount
			continue
		if(istype(AM, /obj/item/stack/ore/coal))
			have_coal = TRUE
			continue
		if(istype(AM, /obj/item/log))
			if(!istype(AM, /obj/item/log/large))
				small_logs++
			if(!controller.has_failed(AM) && isturf(AM.loc))
				var/sc = dwarf_ai_storey_dist(H, AM) - (istype(AM, /obj/item/log/large) ? 5 : 0)
				if(sc < best_score)
					best_score = sc
					best_log = AM
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			var/sc = dwarf_ai_storey_dist(H, AM)
			for(var/obj/item/inner in AM.contents)
				if(istype(inner, /obj/item/stack/sheet/planks))
					var/obj/item/stack/sheet/planks/P = inner
					have_planks += P.amount
				else if(istype(inner, /obj/item/stack/ore/coal))
					have_coal = TRUE
				else if(istype(inner, /obj/item/log) && !controller.has_failed(inner))
					if(!istype(inner, /obj/item/log/large))
						small_logs++
					if(sc < best_score)
						best_score = sc
						best_log = inner
	if(have_planks >= target_planks || !best_log)
		return FALSE
	// Preserve a couple fuel logs for stoves/smelters when coal is absent, unless planks are critically low.
	if(!istype(best_log, /obj/item/log/large) && !have_coal && have_planks >= max(8, deficits["planks"]) && small_logs <= FORT_FUEL_LOG_RESERVE)
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_AXE))
		var/obj/item/axe = dwarf_ai_loose_tool(H, controller, TOOL_AXE)
		if(!axe)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, axe)
		return TRUE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fort_saw_log, best_log)
	return TRUE

/datum/ai_behavior/dwarf_need/fort_saw_log/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/log/L)
	if(QDELETED(L) || !istype(L))
		return FALSE
	if(isturf(L.loc))
		return dwarf_ai_storey_near(H, L)
	if(istype(L.loc, /obj/structure/closet/crate))
		return dwarf_ai_crate_usable(H, controller, L.loc, TRUE)
	return FALSE

/datum/ai_behavior/dwarf_need/fort_saw_log/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/log/L)
	var/obj/item/axe = dwarf_ai_tool(H, TOOL_AXE)
	if(!axe || !dwarf_ai_wield(H, axe))
		return FALSE
	if(istype(L.loc, /obj/structure/closet/crate))
		var/obj/structure/closet/crate/C = L.loc
		if(!same_storey(H, C) || !dwarf_ai_crate_usable(H, controller, C))
			return FALSE
		if(!C.opened && !C.open(H))
			return FALSE
		if(QDELETED(L) || L.loc != C)
			return FALSE
		L.forceMove(get_turf(C))
		L.set_storey(storey_of(C))
	if(!isturf(L.loc) || !same_storey(H, L))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 20 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_saw_log), H, controller, L, axe)
	return TRUE

/proc/dwarf_ai_run_saw_log(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/log/L, obj/item/axe)
	if(!QDELETED(H) && !QDELETED(L) && !QDELETED(axe) && isturf(L.loc) && same_storey(H, L))
		H.a_intent = INTENT_HELP
		H.face_atom(L)
		H.limb_use(L, axe)
		L.attackby(axe, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// Breaks down an embark wagon into 6 treated logs once stockpiles exist and its nearby wagon crates are unloaded.
/proc/dwarf_ai_break_empty_wagon(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !fort.auto_fort || !length(fort.stockpiles) || abs(storey_of(H)) > DWARF_AI_MAX_STOREY_DELTA)
		return FALSE
	var/obj/structure/embark_wagon/target_wagon
	for(var/obj/structure/embark_wagon/W as anything in GLOB.embark_wagons)
		if(QDELETED(W) || !isturf(W.loc) || W.z != H.z || controller.has_failed(W) || get_dist(H, W) > DWARF_AI_PATH_RANGE)
			continue
		if(!fort.burrow_allows_tile(H, W.loc, storey_of(W)))
			continue
		var/crates_still_loaded = FALSE
		for(var/obj/structure/closet/crate/C in range(6, W)) // any storey: checked with same_storey(W, C)
			if(C.name == "wagon crate" && same_storey(W, C) && !fort.stockpile_at(C.loc, storey_of(C)) && (locate(/obj/item) in C.contents))
				crates_still_loaded = TRUE
				break
		if(!crates_still_loaded)
			target_wagon = W
			break
	if(!target_wagon)
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_AXE))
		var/obj/item/axe = dwarf_ai_loose_tool(H, controller, TOOL_AXE)
		if(!axe)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, axe)
		return TRUE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fort_break_wagon, target_wagon)
	return TRUE

/datum/ai_behavior/dwarf_need/fort_break_wagon/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/embark_wagon/W)
	return !QDELETED(W) && isturf(W.loc) && dwarf_ai_storey_near(H, W)

/datum/ai_behavior/dwarf_need/fort_break_wagon/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/embark_wagon/W)
	if(!same_storey(H, W))
		return FALSE
	var/obj/item/axe = dwarf_ai_tool(H, TOOL_AXE)
	if(!axe || !dwarf_ai_wield(H, axe))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 15 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_break_wagon), H, controller, W, axe)
	return TRUE

/proc/dwarf_ai_run_break_wagon(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/embark_wagon/W, obj/item/axe)
	if(!QDELETED(H) && !QDELETED(W) && !QDELETED(axe) && same_storey(H, W))
		H.a_intent = INTENT_HELP
		H.face_atom(W)
		H.limb_use(W, axe)
		W.attackby(axe, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// Chisels rough mined rocks (/obj/item/stack/ore/stone) into stone bricks (/obj/item/stack/sheet/stone) with a chisel.
/proc/dwarf_ai_chisel_bricks(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!length(GLOB.fortress?.stockpiles) && !length(GLOB.fortress_blueprints))
		return FALSE
	var/list/deficits = dwarf_ai_blueprint_deficits(H.z)
	var/target_bricks = max(FORT_BRICK_TARGET, deficits["stone"] + 8)
	var/have_bricks = 0
	var/obj/item/stack/ore/stone/best_rock
	var/best_score = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, 18))
		if(istype(AM, /obj/item/stack/sheet/stone))
			var/obj/item/stack/sheet/stone/B = AM
			have_bricks += B.amount
			continue
		if(istype(AM, /obj/item/stack/ore/stone) && !controller.has_failed(AM) && isturf(AM.loc))
			var/sc = dwarf_ai_storey_dist(H, AM)
			if(sc < best_score)
				best_score = sc
				best_rock = AM
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			var/sc = dwarf_ai_storey_dist(H, AM)
			for(var/obj/item/inner in AM.contents)
				if(istype(inner, /obj/item/stack/sheet/stone))
					var/obj/item/stack/sheet/stone/B = inner
					have_bricks += B.amount
				else if(istype(inner, /obj/item/stack/ore/stone) && !controller.has_failed(inner) && sc < best_score)
					best_score = sc
					best_rock = inner
	if(have_bricks >= target_bricks || !best_rock)
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_CHISEL))
		var/obj/item/chisel = dwarf_ai_loose_tool(H, controller, TOOL_CHISEL)
		if(!chisel)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, chisel)
		return TRUE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fort_chisel_rock, best_rock)
	return TRUE

/datum/ai_behavior/dwarf_need/fort_chisel_rock/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/stack/ore/stone/R)
	return dwarf_ai_item_accessible(H, controller, R, TRUE)

/datum/ai_behavior/dwarf_need/fort_chisel_rock/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/stack/ore/stone/R)
	var/obj/item/chisel = dwarf_ai_tool(H, TOOL_CHISEL)
	if(!chisel || !dwarf_ai_wield(H, chisel))
		return FALSE
	if(istype(R.loc, /obj/structure/closet/crate))
		var/obj/structure/closet/crate/C = R.loc
		if(!same_storey(H, C) || !dwarf_ai_crate_usable(H, controller, C))
			return FALSE
		if(!C.opened && !C.open(H))
			return FALSE
		if(QDELETED(R) || R.loc != C)
			return FALSE
		R.forceMove(get_turf(C))
		R.set_storey(storey_of(C))
	if(!isturf(R.loc) || !same_storey(H, R))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 10 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_chisel_rock), H, controller, R, chisel)
	return TRUE

/proc/dwarf_ai_run_chisel_rock(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/stack/ore/stone/R, obj/item/chisel)
	if(!QDELETED(H) && !QDELETED(R) && !QDELETED(chisel) && isturf(R.loc) && same_storey(H, R))
		H.a_intent = INTENT_HELP
		H.face_atom(R)
		H.limb_use(R, chisel)
		R.attackby(chisel, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

// ---- 7. underground muddy farm plot laying & surface soil gathering -------------------

/// Finds the next dug underground farm chamber tile that still needs a muddy farm plot, or null.
/datum/fortress_state/proc/fort_next_missing_farm_spot(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	for(var/turf/T as anything in fort_farm_spots())
		if(controller?.has_failed(T) || !burrow_allows_tile(H, T, FORT_PLAN_STOREY))
			continue
		if(storey_locate_at(/obj/structure/farm_plot, T, FORT_PLAN_STOREY) || storey_locate_at(/obj/structure/plant, T, FORT_PLAN_STOREY))
			continue
		if(T.is_blocked_turf(TRUE, storey = FORT_PLAN_STOREY))
			continue
		return T
	return null

/// Spreads dirt stacks (>= 5) onto planned underground farm room tiles to create muddy cave farm plots.
/proc/dwarf_ai_lay_farm_plots(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !fort.auto_fort || GLOB.adventure || !storey_map())
		return FALSE
	var/turf/farm_spot = fort.fort_next_missing_farm_spot(H, controller)
	if(!farm_spot || get_dist(H, farm_spot) > DWARF_AI_PATH_RANGE)
		return FALSE
	// Check if H already holds or carries 5+ dirt (or can merge another dirt stack into a held smaller stack).
	var/obj/item/stack/dirt/held_dirt
	for(var/obj/item/stack/dirt/D in H.held_items)
		held_dirt = D
		break
	if(!held_dirt)
		for(var/obj/item/stack/dirt/D as anything in dwarf_ai_stowed_items(H))
			held_dirt = D
			break
	if(held_dirt && held_dirt.get_amount() >= FORT_FARM_DIRT_NEED)
		controller.blackboard["dwarf_farm_plot_storey"] = FORT_PLAN_STOREY
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fort_lay_plot, farm_spot)
		return TRUE
	// Look for a loose/crated dirt stack to pick up or combine.
	var/obj/item/stack/dirt/best_dirt
	var/best_score = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, 18))
		if(istype(AM, /obj/item/stack/dirt) && AM != held_dirt && isturf(AM.loc) && !controller.has_failed(AM))
			var/obj/item/stack/dirt/D = AM
			if(!held_dirt && D.get_amount() < FORT_FARM_DIRT_NEED)
				// Only pick up a partial stack if another loose dirt stack exists to merge with.
				var/total_loose = 0
				for(var/atom/movable/other as anything in dwarf_ai_supply_candidates(H, 18))
					if(istype(other, /obj/item/stack/dirt))
						var/obj/item/stack/dirt/OD = other
						total_loose += OD.get_amount()
				if(total_loose < FORT_FARM_DIRT_NEED)
					continue
			var/sc = dwarf_ai_storey_dist(H, D)
			if(sc < best_score)
				best_score = sc
				best_dirt = D
		else if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			var/sc = dwarf_ai_storey_dist(H, AM)
			for(var/obj/item/stack/dirt/D in AM.contents)
				if(!controller.has_failed(D) && (held_dirt || D.get_amount() >= FORT_FARM_DIRT_NEED) && sc < best_score)
					best_score = sc
					best_dirt = D
	if(best_dirt)
		if(held_dirt && (held_dirt in H.held_items))
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fort_merge_dirt, best_dirt)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, best_dirt)
		return TRUE
	return dwarf_ai_dig_farm_soil(H, controller)

/datum/ai_behavior/dwarf_need/fort_merge_dirt/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/stack/dirt/D)
	return dwarf_ai_item_accessible(H, controller, D, TRUE)

/datum/ai_behavior/dwarf_need/fort_merge_dirt/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/stack/dirt/D)
	var/obj/item/stack/dirt/held
	for(var/obj/item/stack/dirt/HD in H.held_items)
		held = HD
		break
	if(!held)
		return dwarf_ai_take_item(H, D, controller)
	if(istype(D.loc, /obj/structure/closet/crate))
		var/obj/structure/closet/crate/C = D.loc
		if(!same_storey(H, C) || !dwarf_ai_crate_usable(H, controller, C))
			return FALSE
		if(!C.opened && !C.open(H))
			return FALSE
		if(QDELETED(D))
			return FALSE
		D.forceMove(get_turf(C))
		D.set_storey(storey_of(C))
	if(!same_storey(H, D))
		return FALSE
	D.merge(held)
	return held.get_amount() >= FORT_FARM_DIRT_NEED || QDELETED(D)

/datum/ai_behavior/dwarf_need/fort_lay_plot/setup(datum/ai_controller/controller, turf/T)
	. = ..()
	if(!.)
		return FALSE
	controller.blackboard["dwarf_target_storey"] = controller.blackboard["dwarf_farm_plot_storey"]

/datum/ai_behavior/dwarf_need/fort_lay_plot/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/s = controller.blackboard["dwarf_farm_plot_storey"]
	return isturf(T) && storey_floor_at(T, s) && !storey_locate_at(/obj/structure/farm_plot, T, s)

/datum/ai_behavior/dwarf_need/fort_lay_plot/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/s = controller.blackboard["dwarf_farm_plot_storey"]
	if(storey_of(H) != s)
		return FALSE
	var/obj/item/stack/dirt/dirt
	for(var/obj/item/stack/dirt/D in H.held_items)
		if(D.get_amount() >= FORT_FARM_DIRT_NEED)
			dirt = D
			break
	if(!dirt)
		for(var/obj/item/stack/dirt/D as anything in dwarf_ai_stowed_items(H))
			if(D.get_amount() >= FORT_FARM_DIRT_NEED && dwarf_ai_withdraw_stowed(H, D, controller))
				dirt = D
				break
	if(!dirt || !dwarf_ai_wield(H, dirt))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 15 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_lay_plot), H, controller, T, s, dirt)
	return TRUE

/proc/dwarf_ai_run_lay_plot(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T, storey, obj/item/stack/dirt/dirt)
	if(!QDELETED(H) && !QDELETED(dirt) && isturf(T) && storey_of(H) == storey && H.Adjacent(T))
		H.face_atom(T)
		storey_lay_plot(T, storey, dirt, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// Digs topsoil on a safe, out-of-the-way surface dirt tile (never digging through an already-dug channel!)
/// when underground farm chambers still need dirt to lay muddy farm plots.
/proc/dwarf_ai_dig_farm_soil(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !fort.auto_fort || GLOB.adventure || !storey_map() || abs(storey_of(H)) > DWARF_AI_MAX_STOREY_DELTA)
		return FALSE
	if(!fort.fort_next_missing_farm_spot(H, controller))
		return FALSE
	var/total_dirt = 0
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, 18))
		if(istype(AM, /obj/item/stack/dirt))
			var/obj/item/stack/dirt/D = AM
			total_dirt += D.get_amount()
		else if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			for(var/obj/item/stack/dirt/D in AM.contents)
				total_dirt += D.get_amount()
	if(total_dirt >= FORT_FARM_DIRT_NEED * 2)
		return FALSE

	var/turf/anchor = fort.fort_stair_turf || fort.fort_surface_anchor() || get_turf(H)
	if(!anchor || anchor.z != H.z)
		return FALSE
	var/turf/open/floor/dirt/best_soil
	var/best_dist = INFINITY
	for(var/turf/open/floor/dirt/soil in RANGE_TURFS(14, anchor))
		if(soil.digged_up || soil.is_blocked_turf(TRUE, storey = 0) || controller.has_failed(soil))
			continue
		if(get_dist(anchor, soil) < 5 || get_dist(H, soil) > DWARF_AI_PATH_RANGE)
			continue
		if(!fort.burrow_allows_tile(H, soil, 0) || fort.stockpile_at(soil, 0) || storey_locate_at(/obj/structure, soil, 0))
			continue
		var/near_wagon_or_water = FALSE
		for(var/obj/structure/embark_wagon/W as anything in GLOB.embark_wagons)
			if(W.z == soil.z && get_dist(W, soil) <= 4)
				near_wagon_or_water = TRUE
				break
		if(!near_wagon_or_water)
			for(var/turf/N as anything in RANGE_TURFS(1, soil))
				if(fort_cell_has_fluid(N, 0))
					near_wagon_or_water = TRUE
					break
		if(near_wagon_or_water)
			continue
		var/dist = get_dist(H, soil)
		if(dist < best_dist)
			best_dist = dist
			best_soil = soil
	if(!best_soil)
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_SHOVEL) && !dwarf_ai_tool(H, TOOL_PICKAXE))
		var/obj/item/tool = dwarf_ai_loose_tool(H, controller, TOOL_SHOVEL) || dwarf_ai_loose_tool(H, controller, TOOL_PICKAXE)
		if(!tool)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tool)
		return TRUE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fort_dig_soil, best_soil)
	return TRUE

/datum/ai_behavior/dwarf_need/fort_dig_soil/setup(datum/ai_controller/controller, turf/T)
	. = ..()
	if(!.)
		return FALSE
	controller.blackboard["dwarf_target_storey"] = 0

/datum/ai_behavior/dwarf_need/fort_dig_soil/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/dirt/T)
	return istype(T) && !T.digged_up

/datum/ai_behavior/dwarf_need/fort_dig_soil/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/dirt/T)
	if(storey_of(H) != 0 || !istype(T) || T.digged_up)
		return FALSE
	var/obj/item/tool = dwarf_ai_tool(H, TOOL_SHOVEL) || dwarf_ai_tool(H, TOOL_PICKAXE)
	if(!tool || !dwarf_ai_wield(H, tool))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 15 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_dig_soil), H, controller, T, tool)
	return TRUE

/proc/dwarf_ai_run_dig_soil(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/dirt/T, obj/item/tool)
	if(!QDELETED(H) && !QDELETED(tool) && istype(T) && !T.digged_up && storey_of(H) == 0 && H.Adjacent(T))
		H.face_atom(T)
		T.try_digdown(tool, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// Tills up to FORT_SURFACE_TILLED_CAP naturally irrigated riverside/lakeside dirt tiles on the surface when underground plots aren't up yet.
/proc/dwarf_ai_till_surface_soil(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !fort.auto_fort || GLOB.adventure || surface_is_frozen() || abs(storey_of(H)) > DWARF_AI_MAX_STOREY_DELTA)
		return FALSE
	if(length(GLOB.farm_plots) + length(GLOB.tilled_fields) >= FORT_SURFACE_TILLED_CAP)
		return FALSE
	var/turf/anchor = fort.fort_stair_turf || fort.fort_surface_anchor() || get_turf(H)
	if(!anchor || anchor.z != H.z)
		return FALSE
	var/turf/open/floor/dirt/best_bank
	var/best_dist = INFINITY
	for(var/turf/open/floor/dirt/bank in RANGE_TURFS(16, anchor))
		if(bank.digged_up || bank.is_blocked_turf(TRUE, storey = 0) || controller.has_failed(bank))
			continue
		if(get_dist(H, bank) > DWARF_AI_PATH_RANGE || !fort.burrow_allows_tile(H, bank, 0) || fort.stockpile_at(bank, 0))
			continue
		if(storey_locate_at(/obj/structure, bank, 0))
			continue
		if(!(locate(/turf/open/water) in range(1, bank)))
			continue
		var/dist = get_dist(H, bank)
		if(dist < best_dist)
			best_dist = dist
			best_bank = bank
	if(!best_bank)
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_HOE))
		var/obj/item/hoe = dwarf_ai_loose_tool(H, controller, TOOL_HOE)
		if(!hoe)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, hoe)
		return TRUE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fort_till_soil, best_bank)
	return TRUE

/datum/ai_behavior/dwarf_need/fort_till_soil/setup(datum/ai_controller/controller, turf/T)
	. = ..()
	if(!.)
		return FALSE
	controller.blackboard["dwarf_target_storey"] = 0

/datum/ai_behavior/dwarf_need/fort_till_soil/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/dirt/T)
	return istype(T) && !T.digged_up && !surface_is_frozen()

/datum/ai_behavior/dwarf_need/fort_till_soil/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/dirt/T)
	if(storey_of(H) != 0 || !istype(T) || T.digged_up)
		return FALSE
	var/obj/item/hoe = dwarf_ai_tool(H, TOOL_HOE)
	if(!hoe || !dwarf_ai_wield(H, hoe))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 20 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_till_soil), H, controller, T, hoe)
	return TRUE

/proc/dwarf_ai_run_till_soil(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/dirt/T, obj/item/hoe)
	if(!QDELETED(H) && !QDELETED(hoe) && istype(T) && !T.digged_up && storey_of(H) == 0 && H.Adjacent(T))
		H.a_intent = INTENT_HELP
		H.face_atom(T)
		H.limb_use(T, hoe)
		T.attackby(hoe, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

// ---- 8. autonomous ore smelting, tool/cookware equipping & room smoothing/engraving ---

/// Smelts mined metal ore at an available smelter when metal bar reserves are under 16.
/proc/dwarf_ai_auto_smelt_ore(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !fort.auto_fort || GLOB.adventure)
		return FALSE
	if(fort.fort_count_ingots_near() >= 16)
		return FALSE
	return dwarf_ai_smelt(H, controller)

/// Keeps essential tools, cookware, sacks, and drinking cups stocked once workshops are built.
/proc/dwarf_ai_auto_equip_fort(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !fort.auto_fort || GLOB.adventure)
		return FALSE
	var/list/failed_eq = controller.blackboard["dwarf_fort_equip_failed"]
	if(!islist(failed_eq))
		failed_eq = list()
		controller.blackboard["dwarf_fort_equip_failed"] = failed_eq

	var/static/list/upkeep_gear = list(
		/obj/item/pickaxe = 2,
		/obj/item/axe = 2,
		/obj/item/builder_hammer = 1,
		/obj/item/chisel = 1,
		/obj/item/hoe = 1,
		/obj/item/shovel = 1,
		/obj/item/kitchen/knife = 1,
		/obj/item/reagent_containers/glass/cooking_pot = 1,
		/obj/item/reagent_containers/glass/baking_sheet = 1,
		/obj/item/reagent_containers/glass/sack = 2,
		/obj/item/reagent_containers/glass/cup/wooden = 4,
	)
	var/list/candidates = dwarf_ai_supply_candidates(H, 18)
	for(var/gear_path in upkeep_gear)
		var/until = failed_eq[gear_path]
		if(until && world.time < until)
			continue
		var/want = upkeep_gear[gear_path]
		var/have = 0
		for(var/mob/living/carbon/human/D as anything in GLOB.dwarf_list)
			if(!QDELETED(D) && D.stat != DEAD && D.z == H.z && (locate(gear_path) in D.GetAllContents()))
				have++
				if(have >= want)
					break
		if(have < want)
			for(var/atom/movable/AM as anything in candidates)
				if(istype(AM, gear_path))
					have++
				else if(istype(AM, /obj/structure/closet/crate))
					for(var/obj/item/inner in AM.contents)
						if(istype(inner, gear_path))
							have++
				if(have >= want)
					break
		if(have >= want)
			continue
		if(dwarf_ai_make(H, controller, gear_path, null))
			return TRUE
		failed_eq[gear_path] = world.time + 2 MINUTES
	return FALSE

/// Masons smooth rough underground rock floors in rooms/taverns/temples/corridors into tiles,
/// and engrave finished tiled floors in taverns, temples, and assigned rooms to raise value and mood.
/proc/dwarf_ai_smooth_or_engrave(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || !fort.auto_fort || GLOB.adventure || !storey_map())
		return FALSE
	// Only spend masonry time on smoothing/engraving once basic building bricks aren't starved.
	var/list/deficits = dwarf_ai_blueprint_deficits(H.z)
	if(deficits["stone"] > 0)
		return FALSE
	var/turf/open/floor/rock/rough_proto = /turf/open/floor/rock
	var/rough_state = initial(rough_proto.icon_state)
	var/turf/best_smooth
	var/best_smooth_storey = FORT_PLAN_STOREY
	var/best_smooth_score = INFINITY
	var/turf/best_engrave
	var/best_engrave_storey = FORT_PLAN_STOREY
	var/best_engrave_score = INFINITY

	for(var/datum/stockpile/S as anything in fort.stockpiles)
		if(S.z != H.z || !STOREY_IS_ROCK(S.storey) || abs(S.storey - storey_of(H)) > DWARF_AI_MAX_STOREY_DELTA)
			continue
		var/is_high_value_room = (S.kind == FORTRESS_TAVERN || S.kind == FORTRESS_TEMPLE || stockpile_is_room(S.kind))
		for(var/turf/T as anything in S.turfs())
			if(controller.has_failed(T) || get_dist(H, T) > DWARF_AI_PATH_RANGE || !fort.burrow_allows_tile(H, T, S.storey))
				continue
			var/score = get_dist(H, T) + abs(S.storey - storey_of(H)) * 8 + (is_high_value_room ? 0 : 15)
			var/obj/structure/storey/dug/D = storey_piece_at(T, S.storey, /obj/structure/storey/dug)
			if(D && !D.open && !D.fluid && D.icon_state == rough_state && !storey_wall_at(T, S.storey))
				if(score < best_smooth_score)
					best_smooth_score = score
					best_smooth = T
					best_smooth_storey = S.storey
				continue
			if(is_high_value_room && can_engrave(T, S.storey) && !fort.engravings[engraving_key(T, S.storey)])
				if(score < best_engrave_score)
					best_engrave_score = score
					best_engrave = T
					best_engrave_storey = S.storey

	var/turf/chosen = best_smooth || best_engrave
	if(!chosen)
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_CHISEL))
		var/obj/item/chisel = dwarf_ai_loose_tool(H, controller, TOOL_CHISEL)
		if(!chisel)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, chisel)
		return TRUE
	controller.blackboard["dwarf_masonry_storey"] = best_smooth ? best_smooth_storey : best_engrave_storey
	controller.blackboard["dwarf_masonry_engrave"] = !best_smooth
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fort_masonry_floor, chosen)
	return TRUE

/datum/ai_behavior/dwarf_need/fort_masonry_floor/setup(datum/ai_controller/controller, turf/T)
	. = ..()
	if(!.)
		return FALSE
	controller.blackboard["dwarf_target_storey"] = controller.blackboard["dwarf_masonry_storey"]

/datum/ai_behavior/dwarf_need/fort_masonry_floor/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/s = controller.blackboard["dwarf_masonry_storey"]
	if(!isturf(T) || !STOREY_IS_ROCK(s))
		return FALSE
	if(controller.blackboard["dwarf_masonry_engrave"])
		return can_engrave(T, s) && !GLOB.fortress?.engravings[engraving_key(T, s)]
	var/obj/structure/storey/dug/D = storey_piece_at(T, s, /obj/structure/storey/dug)
	var/turf/open/floor/rock/rough_proto = /turf/open/floor/rock
	return D && !D.open && !D.fluid && D.icon_state == initial(rough_proto.icon_state) && !storey_wall_at(T, s)

/datum/ai_behavior/dwarf_need/fort_masonry_floor/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/s = controller.blackboard["dwarf_masonry_storey"]
	if(storey_of(H) != s)
		return FALSE
	var/obj/item/chisel/chisel = dwarf_ai_tool(H, TOOL_CHISEL)
	if(!chisel || !dwarf_ai_wield(H, chisel))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 20 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_masonry_floor), H, controller, T, s, chisel, !!controller.blackboard["dwarf_masonry_engrave"])
	return TRUE

/proc/dwarf_ai_run_masonry_floor(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T, storey, obj/item/chisel/chisel, do_engrave)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!QDELETED(H) && !QDELETED(chisel) && fort && isturf(T) && storey_of(H) == storey && H.Adjacent(T))
		H.face_atom(T)
		if(!do_engrave)
			storey_chisel(T, storey, chisel, H)
		else if(can_engrave(T, storey) && !fort.engravings[engraving_key(T, storey)])
			var/subject = pick(fort.engraving_subjects())
			if(chisel.use_tool(T, H, 8 SECONDS, volume = 50, used_skill = /datum/skill/masonry) && !QDELETED(H) && storey_of(H) == storey && H.Adjacent(T) && can_engrave(T, storey) && !fort.engravings[engraving_key(T, storey)])
				var/grade = fort.engraving_grade(H)
				if(fort.engrave(T, H, subject, grade, storey))
					H.adjust_experience(/datum/skill/masonry, rand(4, 8))
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

#undef BB_DWARF_BUSY_UNTIL
#undef FORT_PLAN_STOREY
#undef FORT_BRICK_TARGET
#undef FORT_PLANK_TARGET
#undef FORT_FUEL_LOG_RESERVE
#undef FORT_INGOT_ANVIL_MIN
#undef FORT_FARM_DIRT_NEED
#undef FORT_SURFACE_TILLED_CAP
