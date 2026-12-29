/*
 * Going down through the ground, in the tilted (2.5D) view.
 *
 * Seen from the surface, people are drawn over the ground, also when they stand on stairs down through it. (Between two
 * storeys under the surface the raised floors cover them.) So the picture of whoever is in a shaft (storey_ways_down.dm)
 * gets a mask as large as the hole, which stays on the hole while the body goes on: the near edge covers them from the
 * feet up on the way down, and lets them out from the head down on the way up.
 */

/// Pixels across a mask, and half of it.
#define SINK_SIZE 160
#define SINK_HALF 80
/// How far down the mask lies when the body is in the middle of the ground beside the shaft, where nothing covers it.
#define SINK_AWAY 200
/// Pixels from the ground under a body to the lowest part of its picture, and from its middle to its side.
#define SINK_SOLE 6
#define SINK_WIDE 10

/// The part of the hole that a mask shows: all but what the near ground covers, for somebody between the surface and the
/// stairs, or the hole alone, for somebody all of whom is under the ground.
#define SINK_COVER "cover"
#define SINK_HOLE "hole"

/// Returns, for each column of pixels of a mask, list(lowest, highest) row of the hole from its middle, or null beside it.
/// joined has the directions in which another shaft opens into this one.
/proc/storey_hole_rows(bearing, squash, joined)
	var/static/list/known = list()
	var/key = "[bearing] [squash] [joined]"
	. = known[key]
	if(.)
		return
	. = list()
	var/east = sin(bearing)
	var/north = cos(bearing)
	var/list/squares = list(list(0, 0))
	for(var/way in GLOB.cardinals)
		if(joined & way)
			squares += list(list(way == EAST ? 32 : way == WEST ? -32 : 0, way == NORTH ? 32 : way == SOUTH ? -32 : 0))
	for(var/column in 1 to SINK_SIZE)
		var/x = column - SINK_HALF - 0.5
		var/low
		var/high
		for(var/row in 1 to SINK_SIZE)
			var/up = (row - SINK_HALF - 0.5) / squash
			var/map_x = x * north + up * east
			var/map_y = up * north - x * east
			for(var/list/square as anything in squares)
				if(abs(map_x - square[1]) <= 16 && abs(map_y - square[2]) <= 16)
					if(isnull(low))
						low = row
					high = row
					break
		. += list(isnull(low) ? null : list(low, high))
	known[key] = .

/// Returns the mask of a hole as an icon file: what is to be cut away for SINK_COVER, what is to be left for SINK_HOLE.
/proc/storey_hole_mask(kind, bearing, squash, joined)
	var/static/list/made = list()
	var/key = "[kind] [bearing] [squash] [joined]"
	. = made[key]
	if(.)
		return
	var/icon/I = icon('core/core/icons/free_view_tiles.dmi', "")
	I.Scale(SINK_SIZE, SINK_SIZE)
	var/list/rows = storey_hole_rows(bearing, squash, joined)
	for(var/column in 1 to SINK_SIZE)
		var/list/hole = rows[column]
		if(kind == SINK_HOLE)
			if(hole)
				I.DrawBox("#ffffff", column, hole[1], column, hole[2])
		else
			I.DrawBox("#ffffff", column, 1, column, hole ? hole[1] - 1 : SINK_HALF)
	. = fcopy_rsc(I)
	made[key] = .

/// The shaft that A is in, or on its way out of, for a view from over the ground: the tile of its hole, or null.
/datum/free_view/ps13/proc/shaft_of(atom/movable/A)
	if(!owner || owner.view_squash == 1 || !isturf(A.loc) || under_ground())
		return null
	var/datum/storey_step/S = A.storey_step_now()
	if(S?.off && !QDELETED(S.off) && !S.off.storey)
		return S.start
	return A.storey < 0 && storey_way_down(A.loc) ? A.loc : null

/// Masks picture I of A by the hole of the shaft that A is in, or takes the mask off. Returns how the mask goes on from there
/// (sink_run()), or null when it stays or is on its way already.
/datum/free_view/ps13/proc/sink_picture(image/I, atom/movable/A)
	var/turf/hole = shaft_of(A)
	if(!hole)
		if(length(I.filters))
			I.filters = null
			I.appearance_flags &= ~KEEP_TOGETHER
		return null
	var/bearing = round(bearing_now(), 5) % 360
	var/squash = owner.view_squash
	var/joined = NONE
	for(var/way in GLOB.cardinals)
		var/turf/beside = get_step(hole, way)
		if(beside && storey_way_down(beside))
			joined |= way
	var/datum/storey_step/S = A.storey_step_now()
	// Between the stairs and the foot of the shaft no part of a body is over the ground.
	var/kind = S && S.from_storey < 0 && S.to_storey < 0 ? SINK_HOLE : SINK_COVER
	var/list/first = sink_place(A, S, hole, 0, kind, bearing, squash, joined)
	var/key = "[S ? "[S.started] [S.start.x] [S.start.y]" : "[first[1]] [first[2]]"] [kind] [bearing] [joined]"
	if(length(I.filters) && I.filters[key])
		return null
	I.appearance_flags |= KEEP_TOGETHER // the mask is for all that is drawn on it
	I.filters = null
	var/mask = storey_hole_mask(kind, bearing, squash, joined)
	if(kind == SINK_COVER)
		I.filters += filter(type = "alpha", name = key, icon = mask, x = first[1], y = first[2], flags = MASK_INVERSE)
	else
		I.filters += filter(type = "alpha", name = key, icon = mask, x = first[1], y = first[2])
	if(!S)
		return null
	. = list(key)
	var/gone = world.time - S.started
	var/half = S.time / 2 - gone
	if(half > 0)
		. += list(sink_place(A, S, hole, half, kind, bearing, squash, joined) + half)
	. += list(sink_place(A, S, hole, S.time - gone, kind, bearing, squash, joined) + (S.time - max(gone, S.time / 2)))

/// Moves the mask of picture I along run: its name, and then list(right, up, deciseconds to get there) for each part of the way.
/// (The client leaves the mask where it is until the end when a part of its way takes no time.)
/datum/free_view/ps13/proc/sink_run(image/I, list/run)
	var/list/place = run[2]
	animate(I.filters[run[1]], x = place[1], y = place[2], time = place[3], flags = ANIMATION_PARALLEL)
	for(var/k in 3 to length(run))
		place = run[k]
		animate(x = place[1], y = place[2], time = place[3])

/// Where the mask lies on the picture of A, in later deciseconds: list(right, up) of its middle.
/datum/free_view/ps13/proc/sink_place(atom/movable/A, datum/storey_step/S, turf/hole, later, kind, bearing, squash, joined)
	var/list/lag = S ? fv_climb_at(S, later) : list(0, 0, 0)
	var/east = (A.x - hole.x) * world.icon_size + lag[1]
	var/north = (A.y - hole.y) * world.icon_size + lag[2]
	var/x = east * cos(bearing) - north * sin(bearing)
	var/y = (east * sin(bearing) + north * cos(bearing)) * squash
	var/deep = -(storey_stand_height(A.loc, A.storey) + lag[3])
	. = list(-x, deep - y - TILT_FOOT)
	if(kind != SINK_COVER || !S)
		return
	// Half of the step goes over the ground beside the hole, which covers nothing: the mask comes from far below, or goes there.
	var/part = clamp((world.time - S.started + later) / S.time, 0, 1) * 2 - 1
	var/beside = S.to_storey < 0 ? -part : part
	if(beside > 0)
		.[2] -= SINK_AWAY * beside
	// At the edge the near ground is not yet in front of all of the body, which stands on it with one side. The rest is let go of bit by bit.
	var/most = 0
	var/list/rows = storey_hole_rows(bearing, squash, joined)
	for(var/column in max(1, round(SINK_HALF + x - SINK_WIDE)) to min(SINK_SIZE, round(SINK_HALF + x + SINK_WIDE)))
		var/list/row = rows[column]
		most = max(most, (row ? row[1] - 1 : SINK_HALF) - SINK_HALF - y + SINK_SOLE)
	.[2] -= most * clamp(1 + beside, 0, 1)

/datum/free_view/ps13/fv_run_climbing(image/I, list/matrices, list/angles, each, datum/C)
	// The client plays a picture as it was when its movement began, so the mask has to be on it before.
	var/atom/movable/A = upright_of(I)
	var/list/run
	if(A)
		run = sink_picture(I, A)
		if(!fades[I])
			I.alpha = rise_alpha(C, rise_fades(A, C))
	. = ..()
	if(run)
		sink_run(I, run)

/datum/free_view/ps13/creature_picture(mob/M)
	var/image/I = ..()
	if(I && !M.storey_step_now() && (M.storey < 0 || length(I.filters)))
		sink_picture(I, M)
	return I

/datum/free_view/ps13/raise_picture(atom/A, list/pic, list/angles, each, list/sets)
	. = ..()
	var/atom/movable/AM = A
	var/image/I = pic[FREE_PIC_IMAGE]
	if(istype(AM) && I && pic[FREE_PIC_STANDS] && !AM.storey_step_now() && (AM.storey < 0 || length(I.filters)))
		sink_picture(I, AM)

#undef SINK_SIZE
#undef SINK_HALF
#undef SINK_AWAY
#undef SINK_SOLE
#undef SINK_WIDE
#undef SINK_COVER
#undef SINK_HOLE
