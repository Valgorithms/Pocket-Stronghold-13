/*
 * Ways down through the ground, in the tilted (2.5D) view.
 *
 * Seen from the surface, the map's own ground is flat and whole, and whatever stands is drawn over it. So stairs or a
 * ladder down to storey -1 would stand on the grass like a block, a storey high. Their tile gets a hole instead: its own
 * picture is left out, and the way down goes on a plane under the ground, with the sides of the shaft round it. The
 * ground beside the hole then covers what it should, from every side. The light of the tile falls on all of it, as it
 * does on the ground, so these pieces aren't lit one by one.
 */

/// How many pixels of a shaft's side have one shade. Each band is darker than the one over it.
#define SHAFT_BAND 8
/// The depth, in pixels, at which a shaft would be black, and the most of its colour that a piece loses.
#define SHAFT_DARK 44
#define SHAFT_DARKEST 0.85
/// How thick the ground is over a room that lies beside the shaft.
#define SHAFT_CEILING 16

/// What lies beside a shaft, on one of its sides: the shaft of another way down, a room, or solid ground.
#define SHAFT_JOINED 0
#define SHAFT_ROOM 1
#define SHAFT_CLOSED 2

/// The stairs or ladder that lead down from the surface at T, or null.
/proc/storey_way_down(turf/T)
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, 0))
		if(!P.storey && !QDELETED(P) && (istype(P, /obj/structure/storey/stairs) || istype(P, /obj/structure/storey/ladder)))
			return P
	return null

/// TRUE when A is a way down through the ground that this view stands on.
/datum/free_view/ps13/proc/leads_down(atom/A)
	return !under_ground() && isturf(A.loc) && storey_way_down(A.loc) == A

/// What lies on the side of the shaft at T toward way.
/datum/free_view/ps13/proc/shaft_beside(turf/T, way)
	var/turf/beside = get_step(T, way)
	if(beside && storey_way_down(beside))
		return SHAFT_JOINED
	if(beside && storey_dug(beside, -1) && !storey_wall_at(beside, -1))
		return SHAFT_ROOM
	return SHAFT_CLOSED

/// How the light lies on the ground at T: the picture of it that a turf carries under its own.
/datum/free_view/ps13/proc/ground_light_key(turf/T)
	var/mutable_appearance/light = T.lighting_object?.current_underlay
	return light ? "[light.icon_state][islist(light.color) ? jointext(light.color, " ") : light.color]" : ""

/datum/free_view/ps13/proc/shaft_key(turf/T)
	. = ",down[ground_light_key(T)]"
	for(var/way in GLOB.cardinals)
		. += ",[shaft_beside(T, way)]"

/datum/free_view/ps13/solid_pieces(atom/A, shape, seen)
	. = ..()
	if(shape == TILT_SHAPE_CLIMB && leads_down(A))
		sink(A, ., seen)

/// Puts pieces, those of the way down A, in a hole in the ground.
/datum/free_view/ps13/proc/sink(atom/A, list/pieces, seen)
	var/turf/T = A.loc
	var/ground = fv_ground_of(T)
	var/sides = istype(T, /turf/open/floor/dirt) || istype(T, /turf/open/floor/sand) ? "#7a5a3c" : "#7d7a78" // earth or rock
	for(var/list/piece as anything in pieces)
		var/image/step = piece[1]
		step.mouse_opacity = MOUSE_OPACITY_TRANSPARENT // as the way itself: what is clicked is its tile
	for(var/way in GLOB.cardinals)
		if(!(seen & turn(way, 180)))
			continue // the ground hides the near sides
		var/beside = shaft_beside(T, way)
		if(beside == SHAFT_JOINED)
			continue
		var/x = way == EAST ? 1 : way == WEST ? -1 : 0
		var/y = way == NORTH ? 1 : way == SOUTH ? -1 : 0
		for(var/deep = 0, deep < TILT_STOREY, deep += SHAFT_BAND)
			var/icon/cut = tilt_climb_art(fv_walls_ic, "rock", TILT_STOREY - deep - SHAFT_BAND + 1, TILT_STOREY - deep)
			var/colour = beside == SHAFT_ROOM && deep >= SHAFT_CEILING ? "#000000" : sides
			pieces += list(solid_piece(T, cut, "", colour, upright_place(x * 16, y * 16, y, -x), -deep - SHAFT_BAND, SHAFT_BAND, -1, -1))
	for(var/list/piece as anything in pieces)
		var/image/I = piece[1]
		var/deep = ground - piece[3] - piece[4]
		I.plane = STOREY_BELOW_THING_PLANE
		I.color = free_view_blend_rgb(piece[7], "#000000", clamp(deep / SHAFT_DARK, 0, SHAFT_DARKEST))
		piece[7] = null // the light of the tile is on it already
	// Black, just where the ground was, and under the steps and sides of every shaft in view. It takes the clicks.
	var/list/under = solid_piece(T, fv_tiles_ic, "white", "#000000", flat_place(0, 0), 0, 0, -1, 0)
	var/image/black = under[1]
	black.plane = STOREY_BELOW_GROUND_PLANE
	under[7] = null
	pieces += list(under)
	// The hole: nothing is left of the ground but the light on it.
	var/list/hole = blank_piece(T)
	var/image/none = hole[1]
	none.underlays = T.underlays
	pieces += list(hole)

/datum/free_view/ps13/solid_keep(list/had, list/pieces)
	if(!length(had) || !length(pieces))
		return ..()
	var/image/was = had[1][1]
	var/image/now = pieces[1][1]
	if(was.plane != now.plane)
		return list() // the way down was over the ground, or is now: none of its pictures can stay
	var/image/hole = pieces[length(pieces)][1]
	. = ..()
	if(hole.override && isturf(hole.loc))
		var/image/kept = pieces[length(pieces)][1]
		kept.underlays = hole.underlays // the light may be another one

#undef SHAFT_BAND
#undef SHAFT_DARK
#undef SHAFT_DARKEST
#undef SHAFT_CEILING
#undef SHAFT_JOINED
#undef SHAFT_ROOM
#undef SHAFT_CLOSED
