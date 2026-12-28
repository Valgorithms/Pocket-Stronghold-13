/*
 * Steps, as the tilted (2.5D) view shows them.
 *
 * On the server a step is over as soon as it is made: whoever takes a stair is on the other storey at once, so reach
 * and sight never find them half way. The client glides them over the ground by itself, but along the map, not along the
 * turned ground, and never up or down. So while somebody's view is tilted, each step leaves how far the body still is
 * from its new tile: a slide for people on level ground (free_view_step_slide()), and a /datum/storey_step for things
 * and for whoever goes up or down. The view (straight.dm and rising.dm in core/core/modules/free_view) runs the
 * pictures, and the camera of whoever steps, by it.
 */

/datum/storey_step
	/// world.time when the glide began, and the deciseconds it takes.
	var/started = 0
	var/time = 0
	/// Where it goes, and from where.
	var/turf/start
	var/turf/end
	var/from_storey = 0
	var/to_storey = 0
	/// Pixels over the surface in the middle of the tile it leaves.
	var/from_height = 0
	/// Pixels east and north from where it goes to where it began.
	var/east = 0
	var/north = 0
	/// Pixels it is higher (or, less than 0, lower) than where it goes: in the middle of the tile it leaves, and at the edge between the two.
	var/first = 0
	var/bend = 0

/// The step this was last drawn in, for a thing, or for somebody who went up or down.
/atom/movable/var/tmp/datum/storey_step/storey_step

/// Returns how high something on storey of T is over the surface, in pixels, in the middle of the tile or at its edge toward way.
/proc/storey_stand_height(turf/T, storey, way = NONE)
	. = storey * TILT_STOREY
	for(var/obj/structure/storey/stairs/S in storey_pieces_on(T, storey))
		if(S.from_storey != storey)
			continue
		var/part = way == S.dir ? 1 : (way && way == REVERSE_DIR(S.dir) ? 0 : 0.5)
		return . + (S.storey - storey) * TILT_STOREY * part

/// Notes a step that this just made, from a storey of a tile to where it is now, for the tilted views to draw.
/// Whatever puts it on the tile beside counts: the client glides that as well, and a camera that is moved so would snap back after every step.
/atom/movable/proc/storey_step_made(turf/from, from_storey)
	var/datum/storey_step/before = storey_step
	storey_step = null
	if(!isturf(from) || !isturf(loc) || from.z != z || get_dist(from, loc) != 1)
		if(ismob(src) && from != loc)
			var/mob/elsewhere = src
			elsewhere.straight_slide = null
		return
	var/way = get_dir(from, loc)
	var/height = storey_stand_height(from, from_storey)
	var/edge = (storey_stand_height(from, from_storey, way) + storey_stand_height(loc, storey, REVERSE_DIR(way))) / 2
	var/second = moving_diagonally == SECOND_DIAG_STEP
	// A step at a slant is two steps at once.
	if(second && before?.started == world.time && before.end == from)
		from = before.start
		from_storey = before.from_storey
		height = before.from_height
	var/time = max(world.tick_lag, world.icon_size / (glide_size || 8) * world.tick_lag)
	var/now = storey_stand_height(loc, storey)
	var/mob/walker = ismob(src) ? src : null
	if(walker && height == now && edge == now)
		var/list/slide = second ? walker.straight_slide : null
		var/list/lag = slide && slide[3] == world.time ? slide : list(0, 0)
		walker.free_view_step_slide(lag[1] + (from.x - x) * world.icon_size, lag[2] + (from.y - y) * world.icon_size, time)
		return
	var/datum/storey_step/S = new
	S.started = world.time
	S.time = time
	S.start = from
	S.end = loc
	S.from_storey = from_storey
	S.to_storey = storey
	S.from_height = height
	S.east = (from.x - x) * world.icon_size
	S.north = (from.y - y) * world.icon_size
	if(walker)
		var/list/slide = second ? walker.straight_slide : null
		if(slide && slide[3] == world.time) // level the first way, up or down the second
			S.east += slide[1]
			S.north += slide[2]
		walker.straight_slide = null
	S.first = height - now
	S.bend = edge - now
	storey_step = S

/// This went from storey old to another one. When it was put there in the very tick it was moved to this tile, the way up or down is part of that step.
/mob/proc/storey_step_rises(old)
	if(moving_diagonally || !isturf(loc))
		return
	var/datum/storey_step/S = storey_step
	var/list/slide = straight_slide
	if(S?.started == world.time && S.end == loc)
		storey_step_made(S.start, S.from_storey)
	else if(slide && slide[3] == world.time)
		storey_step_made(locate(x + slide[1] / world.icon_size, y + slide[2] / world.icon_size, z), old)

/// Returns the step this is drawn in now, or null.
/atom/movable/proc/storey_step_now()
	var/datum/storey_step/S = storey_step
	return S && world.time < S.started + S.time && loc == S.end && storey == S.to_storey ? S : null

/// Returns how much higher the body is than where it ends, in later deciseconds.
/datum/storey_step/proc/height_left(later = 0)
	var/part = clamp((world.time - started + later) / time, 0, 1) * 2
	return part < 1 ? first + (bend - first) * part : bend * (2 - part)

// ---- What the tilted view asks ----

/datum/free_view/ps13/fv_mob_climb_now(atom/movable/A)
	return A.storey_step ? A.storey_step_now() : null

/datum/free_view/ps13/fv_climb_started(datum/storey_step/S)
	return S ? S.started : 0

/datum/free_view/ps13/fv_climb_time(datum/storey_step/S)
	return S ? S.time : 0

/datum/free_view/ps13/fv_climb_stands_on(datum/storey_step/S)
	var/datum/storey_view/SV = under_ground()
	return S.to_storey - (SV ? SV.base : 0)

/datum/free_view/ps13/fv_climb_seen_from(datum/storey_step/S)
	return fv_climb_stands_on(S)

// The eyes of a player go from one storey to the other in one even move, as long as the step.
/datum/free_view/ps13/fv_climb_view_left(datum/storey_step/S, later)
	return (S.from_storey - S.to_storey) * TILT_STOREY * (1 - clamp((world.time - S.started + later) / S.time, 0, 1))

/datum/free_view/ps13/fv_climb_at(datum/storey_step/S, later)
	var/left = 1 - clamp((world.time - S.started + later) / S.time, 0, 1)
	return list(S.east * left, S.north * left, S.height_left(later))

/datum/free_view/ps13/fv_climb_first_lag(datum/storey_step/S)
	return list(S.east, S.north)

/datum/free_view/ps13/fv_climb_steps(datum/storey_step/S, include_end = FALSE)
	var/gone = world.time - S.started
	var/list/moments = list()
	for(var/moment in list(S.time / 2, S.time))
		if(moment <= gone)
			continue
		moments += moment - gone
		if(include_end)
			moments += moment - gone + world.tick_lag
	return free_view_steps(moments)

/datum/free_view/ps13/fv_climb_start_turf(datum/storey_step/S)
	return S.start

// Until it passes the edge between the two tiles, the body is in front of what the tile it leaves is in front of.
// Coming up onto stairs it stays so to the end, or the steps it is over would cover its lower half.
/datum/free_view/ps13/fv_climb_order_ends(datum/storey_step/S, along, east, north)
	return list((S.from_storey - S.to_storey) * TILT_LEVEL + max(0, along) * TILT_ROW, 0, S.bend < 0 ? S.time : S.time / 2)
