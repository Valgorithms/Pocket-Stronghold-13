// Where the overseer puts the fortress, and the shape it gives it.
//
// Seen from above, on every level, with the corridors running east (way 1; -1 is the mirror image):
//
//     #  #####  #####
//     #  #####  #####
//     #  #####  #####       a room is 5 by 5, six tiles from the next, with a door in the middle
//     #  #####  #####
//     #  #####  #####
//          +      +
//     S############### ...  the corridor, three wide
//     .###############
//     s###############
//          +      +
//        ...    ...         and the rooms on the other side
//
// When the rock allows it a shorter corridor runs the other way too, behind the stairs. The rock at the
// stairs' backs stays, so one goes there between them.
//
// S are the stairs from the level above, s the stairs down to the next one. They swap places from
// level to level. The dwarf who digs them stands on the corridor's side, so they climb that way.
// Rock always stands within three tiles of everywhere, or the ceiling would come down.

/// Rooms along one side of a corridor.
#define OVERSEER_ROW 6
/// Slots before those of the corridor behind the stairs.
#define OVERSEER_FRONT_SLOTS (OVERSEER_ROW * 2)
/// How far from the wagon the stairs may be.
#define OVERSEER_SITE_RANGE 16
#define OVERSEER_SITE_MIN 5

/// The tile dx along the corridors and dy up from the stairs' middle.
/datum/overseer/proc/spot(dx, dy)
	return locate(x0 + dx * way, y0 + dy, z0)

/// Where the stairs down from storey are.
/datum/overseer/proc/stairs_spot(storey)
	return spot(0, (storey % 2) ? -1 : 1)

/// The way the stairs down at T climb, when they are the overseer's: towards the corridor.
/datum/overseer/proc/stairs_side(turf/T, storey)
	if(isnull(x0) || T != stairs_spot(storey))
		return null
	return way == 1 ? EAST : WEST

/// The first and last tile along the corridor of a slot's room, and the rows of it, as list(first dx, last dx, low dy, high dy, dy of the door).
/datum/overseer/proc/slot_box(slot)
	var/column = round(slot / 2)
	var/first = 2 + 6 * column
	if(slot >= OVERSEER_FRONT_SLOTS)
		first = -7 - 6 * (column - OVERSEER_ROW)
	return slot % 2 ? list(first, first + 4, -7, -3, -2) : list(first, first + 4, 3, 7, 2)

/// The tile dx, dy (each 0 to 4) of a room, counted from its back wall's first corner, so that every plan has its door at the front.
/datum/overseer/proc/room_spot(datum/overseer_room/room, dx, dy)
	var/list/box = slot_box(room.slot)
	return spot(box[1] + dx, room.slot % 2 ? box[3] + dy : box[4] - dy)

/// The room's door tile.
/datum/overseer/proc/room_door(datum/overseer_room/room)
	var/list/box = slot_box(room.slot)
	return spot(box[1] + 2, box[5])

/// The tiles of a room, without its door.
/datum/overseer/proc/room_turfs(datum/overseer_room/room)
	var/list/box = slot_box(room.slot)
	return block(spot(box[1], box[3]), spot(box[2], box[4]))

/// Every slot, the nearest to the stairs first.
/datum/overseer/proc/slots_by_distance()
	var/static/list/order
	if(!order)
		order = list()
		for(var/slot in 0 to OVERSEER_SLOTS - 1)
			var/list/box = slot_box(slot)
			order["[slot]"] = min(abs(box[1]), abs(box[2]))
		sortTim(order, GLOBAL_PROC_REF(cmp_numeric_asc), TRUE)
	return order

/// The corridor from the stairs to a slot's room, without the stairs' own column.
/datum/overseer/proc/corridor_turfs(slot)
	var/list/box = slot_box(slot)
	if(box[1] > 0)
		return block(spot(1, -1), spot(box[1] + 3, 1))
	return block(spot(-2, -1), spot(box[1] + 1, 1)) + spot(-1, 0)

/// The nearest place to go on building, as list(storey, slot), or null when all the rock is used. near: a room it should be close to.
/datum/overseer/proc/free_slot(datum/overseer_room/near)
	var/list/taken = list()
	for(var/datum/overseer_room/room as anything in rooms)
		taken["[room.storey] [room.slot]"] = TRUE
	for(var/storey in -1 to -OVERSEER_LEVELS step -1)
		if(!dwarf_ai_pick_bites(pick_hardness, storey) || (storey < deepest && !level_open(storey)))
			return null
		var/list/fits
		for(var/key in slots_by_distance())
			var/slot = text2num(key)
			if(taken["[storey] [slot]"] || !slot_fits(storey, slot))
				continue
			if(!near)
				return list(storey, slot)
			var/off = abs(slot_box(slot)[1] - slot_box(near.slot)[1])
			if(!fits || off < fits[3])
				fits = list(storey, slot, off)
		if(fits)
			return fits
		CHECK_TICK
	return null

/// TRUE when the stairs down to storey can still be dug, or are there.
/datum/overseer/proc/level_open(storey)
	var/turf/T = stairs_spot(storey + 1)
	var/turf/landing = spot(1, (storey + 1) % 2 ? -1 : 1)
	if(!T || !landing)
		return FALSE
	if(storey_piece_at(T, storey + 1, /obj/structure/storey/stairs))
		return TRUE
	// On a level not dug yet the rock is still in the way of its own stairs.
	return storey < -1 ? !storey_wall_at(T, storey) : stairs_room(T, 0)

/// TRUE when a room fits in a slot of storey: solid rock, with rock all round, and nothing of anybody's there.
/datum/overseer/proc/slot_fits(storey, slot)
	var/list/box = slot_box(slot)
	var/turf/low = spot(box[1] - 1, box[3] - 1)
	var/turf/high = spot(box[2] + 1, box[4] + 1)
	if(!low || !high)
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/turf/T as anything in block(low, high))
		var/along = (T.x - x0) * way
		var/up = T.y - y0
		if(up == box[5]) // the wall towards the corridor may have a door already
			continue
		if(along < box[1] || along > box[2] || up < box[3] || up > box[4])
			// A neighbour of the overseer's own may touch the wall from the other side, never be in it.
			if(storey_dug(T, storey))
				return FALSE
			continue
		if(storey_dug(T, storey) || !storey_rock_layer(T, storey) || !fort.may_plan_at(T, storey))
			return FALSE
	// The corridor on the way there: rock to dig, or dry ground.
	for(var/turf/T as anything in corridor_turfs(slot))
		var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
		if(D ? (D.fluid || D.open || D.channel) : !!storey_wall_at(T, storey))
			return FALSE
	return TRUE

// ---- the first look ----------------------------------------------------------------------

/// Finds the best place for the stairs near the wagon. Returns TRUE when there is one.
/datum/overseer/proc/find_site()
	var/turf/hub
	for(var/obj/structure/embark_wagon/wagon as anything in GLOB.embark_wagons)
		if(!QDELETED(wagon) && isturf(wagon.loc) && !storey_of(wagon))
			hub = wagon.loc
			break
	if(!hub)
		var/obj/structure/trade_depot/depot = fortress_trade_depot()
		hub = depot && !storey_of(depot) ? get_turf(depot) : null
	if(!hub)
		return FALSE
	var/reach = OVERSEER_SITE_RANGE + 2 + 6 * OVERSEER_ROW
	var/west = max(hub.x - reach, 1)
	var/east = min(hub.x + reach, world.maxx)
	var/south = max(hub.y - OVERSEER_SITE_RANGE - 9, 1)
	var/north = min(hub.y + OVERSEER_SITE_RANGE + 9, world.maxy)
	var/wide = east - west + 1
	// For every level how much of the ground north-west of each tile is not solid rock, so that a box is four lookups.
	var/list/levels = list()
	for(var/level in 1 to OVERSEER_LEVELS)
		var/datum/map_generator/G = storey_rock_generator(-level)
		G?.storey_lazy_ensure_planned() // a level nobody has been to yet has no rock before this
		if(!G?.rock_mask)
			break
		var/list/sums = list()
		sums.len = (wide + 1) * (north - south + 2)
		for(var/i in 1 to wide + 1)
			sums[i] = 0
		for(var/y in south to north)
			var/row = (y - south + 1) * (wide + 1)
			var/running = 0
			sums[row + 1] = 0
			var/line = copytext(G.rock_mask, (y - 1) * world.maxx + west, (y - 1) * world.maxx + east + 1)
			for(var/i in 1 to wide)
				if(text2ascii(line, i) == 45) // "-"
					running++
				sums[row + i + 1] = sums[row + i + 1 - (wide + 1)] + running
		levels += list(sums)
		CHECK_TICK
	if(!length(levels))
		return FALSE
	var/list/best = list()
	for(var/turf/T as anything in RANGE_TURFS(OVERSEER_SITE_RANGE, hub))
		CHECK_TICK
		if(get_dist(T, hub) < OVERSEER_SITE_MIN)
			continue
		if(!istype(T, /turf/open/floor) || T.is_blocked_turf(TRUE, storey = 0))
			continue
		for(var/direction in list(1, -1))
			var/turf/landing = locate(T.x + direction, T.y, T.z)
			if(!istype(landing, /turf/open/floor) || landing.is_blocked_turf(TRUE, storey = 0))
				continue
			var/score = 0
			var/worth = 1
			for(var/list/sums as anything in levels)
				// The foot of the stairs, the next ones and the ground between.
				if(!overseer_solid(sums, wide, west, south, east, north, T.x, T.y - 1, direction, -1, 2, -2, 2))
					break
				for(var/slot in 0 to OVERSEER_SLOTS - 1)
					var/list/box = slot_box(slot)
					if(overseer_solid(sums, wide, west, south, east, north, T.x, T.y - 1, direction, box[1] - 1, box[2] + 1, box[3] - 1, box[4] + 1))
						score += worth
				worth *= 0.7
			if(!score)
				continue
			best["[T.x] [T.y] [direction]"] = score - get_dist(T, hub) * 0.15
	while(length(best))
		var/top
		for(var/key in best)
			if(!top || best[key] > best[top])
				top = key
		best -= top
		var/list/parts = splittext(top, " ")
		x0 = text2num(parts[1])
		y0 = text2num(parts[2]) - 1 // the first stairs are north of the middle
		z0 = hub.z
		way = text2num(parts[3])
		if(level_open(-1) && free_slot())
			return TRUE
		CHECK_TICK
	x0 = null
	return FALSE

/// TRUE when the box from dx1, dy1 to dx2, dy2 of stairs at x, y is all rock, by the sums of find_site().
/proc/overseer_solid(list/sums, wide, west, south, east, north, x, y, direction, dx1, dx2, dy1, dy2)
	var/left = min(x + dx1 * direction, x + dx2 * direction)
	var/right = max(x + dx1 * direction, x + dx2 * direction)
	var/low = y + dy1
	var/high = y + dy2
	if(left < west || right > east || low < south || high > north)
		return FALSE
	var/below = (low - south) * (wide + 1)
	var/above = (high - south + 1) * (wide + 1)
	return sums[above + right - west + 2] - sums[above + left - west + 1] - sums[below + right - west + 2] + sums[below + left - west + 1] == 0

// ---- digging -----------------------------------------------------------------------------

/// Marks what is left to dig of a room and the way to it, and moves on to its furniture when all is dug.
/datum/overseer/proc/dig_room(datum/overseer_room/room)
	var/datum/fortress_state/fort = GLOB.fortress
	// The stairs first, level by level.
	for(var/storey in 0 to room.storey + 1 step -1)
		var/turf/T = stairs_spot(storey)
		if(storey_piece_at(T, storey, /obj/structure/storey/stairs))
			continue
		// The corridor's first tiles, to stand on.
		if(storey)
			for(var/turf/first as anything in block(spot(0, -1), spot(2, 1)))
				fort.designate(first, storey, DESIGNATE_DIG)
		fort.designate(T, storey, DESIGNATE_STAIRS)
		return
	var/left = 0
	var/list/tiles = block(spot(0, -1), spot(0, 1)) + corridor_turfs(room.slot) + room_door(room) + room_turfs(room)
	for(var/turf/T as anything in tiles)
		if(storey_dug(T, room.storey))
			continue
		left++
		fort.designate(T, room.storey, DESIGNATE_DIG)
	if(!left)
		room.stage = OVERSEER_FURNISHING
		room.rounds = 0

#undef OVERSEER_SITE_RANGE
#undef OVERSEER_SITE_MIN
#undef OVERSEER_ROW
#undef OVERSEER_FRONT_SLOTS
