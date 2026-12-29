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
	/// The stairs or ladder it came off, for as long as the body is still on the way between their ends. Null for a step from anywhere else.
	var/obj/structure/storey/off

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

/// The stairs or ladder that something on storey of T stands on, or null.
/proc/storey_way_at(turf/T, storey)
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, storey))
		if(QDELETED(P))
			continue
		if(istype(P, /obj/structure/storey/stairs))
			var/obj/structure/storey/stairs/S = P
			if(S.from_storey == storey)
				return S
		else if(istype(P, /obj/structure/storey/ladder))
			return P
	return null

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
	S.off = storey_way_at(from, from_storey)
	storey_step = S
	if(S.off)
		storey_comes_off(time)

/// How far off somebody may be who looks straight down on what comes off stairs.
#define STOREY_OFF_REACH 20

/// This came off stairs or a ladder. The storeys at both ends still see it until its step is over, time from now.
/atom/movable/proc/storey_comes_off(time)
	storey_off_seen()
	addtimer(CALLBACK(src, PROC_REF(storey_off_seen)), time + world.tick_lag, TIMER_UNIQUE | TIMER_OVERRIDE)
	if(!storey || !storey_coming_off(src, 0))
		return
	// Whoever looks straight down from the surface doesn't see it sink: for them it would walk on over the ground.
	var/list/flat = list()
	for(var/client/C as anything in GLOB.clients)
		if(C.view_squash == 1 && C.eye && !storey_of(C.eye) && get_dist(C.eye, src) <= STOREY_OFF_REACH)
			flat += C
	if(!length(flat))
		return
	var/list/hide = list()
	hide[src] = TRUE
	storey_hide_hung(src, hide)
	for(var/atom/movable/hidden as anything in hide)
		var/image/B = image(null, hidden)
		B.override = TRUE
		B.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
		flick_overlay(B, flat, time + world.tick_lag)

#undef STOREY_OFF_REACH

/// Shows this to those who see it come off stairs, and hides it from them when it is off.
/atom/movable/proc/storey_off_seen()
	if(QDELETED(src) || !isturf(loc))
		return
	if(storey)
		storey_hide_from_surface()
	if(length(SSstorey_views.views))
		storey_thing_moved(src)
	if(!storey_step_now())
		for(var/datum/free_view/ps13/V in free_view_straights)
			V.rise_over(src)

/// TRUE while thing, in a tilted view, still comes off stairs or a ladder between its own storey and s.
/proc/storey_coming_off(atom/movable/thing, s)
	var/datum/storey_step/S = thing.storey_step
	return S?.off && !QDELETED(S.off) && thing.storey_step_now() && storey_shares(S.off, s)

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
// Going up off them toward the viewer it is still behind their back, which reaches as high as the floor it comes out on.
/datum/free_view/ps13/fv_climb_order_ends(datum/storey_step/S, along, east, north)
	var/rows = S.off && S.to_storey > S.from_storey ? along : max(0, along)
	return list((S.from_storey - S.to_storey) * TILT_LEVEL + rows * TILT_ROW, 0, S.bend < 0 ? S.time : S.time / 2)

/// What picture I shows upright and whole: somebody, or a thing that stands. Null for one of the sides of a thing.
/datum/free_view/ps13/proc/upright_of(image/I)
	var/atom/A = I.loc
	return creatures[A] == I || shown[A]?[FREE_PIC_IMAGE] == I ? A : null

/// How the picture of A fades on its step S: 1 for in, -1 for out, 0 for not at all. No ceiling is drawn over the storey that this view looks at, so
/// whoever comes down into it would stand there all at once at the top of the stairs, and whoever goes up out of it be gone as suddenly.
/datum/free_view/ps13/proc/rise_fades(atom/movable/A, datum/storey_step/S)
	if(!owner || owner.view_squash == 1 || A == owner.eye || A == owner.mob)
		return 0
	var/own = storey_of(owner.eye)
	if(S.from_storey > own && S.to_storey <= own)
		return 1
	return S.from_storey <= own && S.to_storey > own ? -1 : 0

/// The alpha of a picture that fades so on step S, now: in on the first half, out on the second.
/datum/free_view/ps13/proc/rise_alpha(datum/storey_step/S, way)
	var/part = clamp((world.time - S.started) / S.time, 0, 1) * 2
	return way > 0 ? 255 * min(part, 1) : way < 0 ? 255 * min(2 - part, 1) : 255

/datum/free_view/ps13/fv_climb_apply_fade(image/I, datum/storey_step/S)
	var/way = fades[I] || !upright_of(I) ? 0 : rise_fades(I.loc, S)
	if(!way)
		return
	var/gone = world.time - S.started
	var/half = S.time / 2 - gone
	if(way > 0)
		if(half > 0)
			animate(I, alpha = 255, time = half, flags = ANIMATION_PARALLEL)
		return
	if(half > 0)
		animate(I, alpha = 255, time = half, flags = ANIMATION_PARALLEL)
		animate(alpha = 0, time = S.time / 2)
	else
		animate(I, alpha = 0, time = S.time - gone, flags = ANIMATION_PARALLEL)

/// A is off the stairs, and hidden where it went out of sight: its picture is whole again for when it comes back.
/datum/free_view/ps13/proc/rise_over(atom/movable/A)
	var/image/I = creatures[A] || shown[A]?[FREE_PIC_IMAGE]
	if(I && !fades[I])
		I.alpha = 255
