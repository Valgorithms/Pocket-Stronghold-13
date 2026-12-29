/*
 * Storey helpers: which storey a thing is on and what a tile holds on a storey.
 *
 * Storey 0 is the turf itself. Over it a storey has a floor where a floor piece lies; under
 * it a rock storey has a floor where a dug cell lies, and everywhere else it is undug rock.
 * Everything of a storey (people, things, pieces) shares the surface tile, so tile lookups
 * that mean "here" must ask about the asker's storey: a bed in the cave below is not the bed
 * beside you. While the world has no storey pieces, each helper answers as plain z-level code.
 */

/// storey_of() (via storey_index_of()) and storey_pieces_on() are provided by
/// core/core/modules/storeys/storey_index.dm.

/// TRUE when A and B are on the same storey (always TRUE while the world has no storeys).
/proc/same_storey(atom/A, atom/B)
	if(!GLOB.storey_pieces_count)
		return TRUE
	return storey_of(A) == storey_of(B)

/// Turfs holding at least one movable with storey_opaque == TRUE: turf -> count.
GLOBAL_LIST_INIT(storey_opaque_turfs, alist())
/// Turfs holding at least one movable with storey_floor == TRUE: turf -> count.
GLOBAL_LIST_INIT(storey_floor_turfs, alist())

/atom/movable/var/tmp/turf/storey_opaque_tracked_turf
/atom/movable/var/tmp/turf/storey_floor_tracked_turf

/// Keeps GLOB.storey_opaque_turfs in sync with src.storey_opaque and src.loc. Idempotent.
/atom/movable/proc/storey_opaque_sync()
	var/turf/want = (storey_opaque && isturf(loc)) ? loc : null
	if(want == storey_opaque_tracked_turf)
		return
	if(storey_opaque_tracked_turf)
		var/prev = GLOB.storey_opaque_turfs[storey_opaque_tracked_turf] - 1
		if(prev > 0)
			GLOB.storey_opaque_turfs[storey_opaque_tracked_turf] = prev
		else
			GLOB.storey_opaque_turfs -= storey_opaque_tracked_turf
	storey_opaque_tracked_turf = want
	if(want)
		GLOB.storey_opaque_turfs[want] = (GLOB.storey_opaque_turfs[want] || 0) + 1

/// Keeps GLOB.storey_floor_turfs in sync with src.storey_floor and src.loc. Idempotent.
/atom/movable/proc/storey_floor_sync()
	var/turf/want = (storey_floor && isturf(loc)) ? loc : null
	if(want == storey_floor_tracked_turf)
		return
	if(storey_floor_tracked_turf)
		var/prev = GLOB.storey_floor_turfs[storey_floor_tracked_turf] - 1
		if(prev > 0)
			GLOB.storey_floor_turfs[storey_floor_tracked_turf] = prev
		else
			GLOB.storey_floor_turfs -= storey_floor_tracked_turf
	storey_floor_tracked_turf = want
	if(want)
		GLOB.storey_floor_turfs[want] = (GLOB.storey_floor_turfs[want] || 0) + 1

/// Returns the first piece of type on T on storey, or null.
/proc/storey_piece_at(turf/T, storey, type = /obj/structure/storey)
	STOREY_ENSURE(T, storey)
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, storey))
		if(istype(P, type) && !QDELETED(P))
			return P
	return null

/// Returns the wall on T on storey, or null.
/proc/storey_wall_at(turf/T, storey)
	return storey_piece_at(T, storey, /obj/structure/storey/wall)

/// TRUE when the rock storey of T has been dug out (a dug cell, open or not). Always TRUE for storey 0 and over.
/proc/storey_dug(turf/T, storey)
	if(storey >= 0)
		return TRUE
	return !!storey_piece_at(T, storey, /obj/structure/storey/dug)

/// TRUE when T has something to stand on at storey: the turf at storey 0, a floor piece over it, a dug cell with a floor under it.
/proc/storey_floor_at(turf/T, storey)
	if(!T)
		return FALSE
	if(!storey)
		return !isopenspace(T) || storey_floor_thing(T, 0)
	STOREY_ENSURE(T, storey)
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, storey))
		if(!P.floor || QDELETED(P))
			continue
		// Stairs are a floor at their foot only; at their top the tile is the open stairwell.
		if(istype(P, /obj/structure/storey/stairs))
			var/obj/structure/storey/stairs/S = P
			if(S.from_storey == storey)
				return TRUE
			continue
		if(P.storey == storey)
			return TRUE
	return storey_floor_thing(T, storey)

/// TRUE when T has a thing on storey that is walked on as a floor (a lowered drawbridge): storey_floor set.
/proc/storey_floor_thing(turf/T, storey)
	if(!GLOB.storey_floor_turfs[T])
		return FALSE
	for(var/atom/movable/AM as anything in T)
		if(AM.storey_floor && AM.storey == storey)
			return TRUE
	return FALSE

/// TRUE when nothing of the tile stops the eye or a body between storey and the one over it: no floor over it.
/proc/storey_open_above(turf/T, storey)
	if(storey >= STOREY_TOP)
		return FALSE
	if(storey + 1 == 0)
		return isopenspace(T)
	if(storey + 1 < 0)
		var/obj/structure/storey/dug/D = storey_piece_at(T, storey + 1, /obj/structure/storey/dug)
		return D?.open
	return !storey_floor_at(T, storey + 1)

/// TRUE when storey of T has no floor, so what is on it would fall to the storey under it.
/proc/storey_open_below(turf/T, storey)
	if(storey <= STOREY_BOTTOM)
		return FALSE
	return storey_open_above(T, storey - 1)

/// TRUE when a mover on storey could stand on T: a floor there and no wall. Things on the tile are checked by Enter().
/proc/storey_walkable(turf/T, storey)
	if(!T)
		return FALSE
	if(!storey)
		return !T.density
	STOREY_ENSURE(T, storey)
	var/has_floor = FALSE
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, storey))
		if(QDELETED(P))
			continue
		if(istype(P, /obj/structure/storey/wall))
			return FALSE
		if(istype(P, /obj/structure/storey/dug))
			var/obj/structure/storey/dug/D = P
			if(D.fluid == "lava")
				return FALSE
			if(D.floor && D.storey == storey)
				has_floor = TRUE
			continue
		if(!P.floor)
			continue
		if(istype(P, /obj/structure/storey/stairs))
			var/obj/structure/storey/stairs/S = P
			if(S.from_storey == storey)
				has_floor = TRUE
			continue
		if(P.storey == storey)
			has_floor = TRUE
	return has_floor || storey_floor_thing(T, storey)

/// Returns the first atom of type on T on who's storey, or null.
/proc/storey_locate(type, turf/T, atom/who)
	if(!T)
		return null
	if(!GLOB.storey_pieces_count)
		return locate(type) in T
	return storey_locate_at(type, T, storey_of(who))

/// Returns the first atom of type on T on storey, or null.
/proc/storey_locate_at(type, turf/T, storey = 0)
	if(!T)
		return null
	if(!GLOB.storey_pieces_count)
		return locate(type) in T
	STOREY_ENSURE(T, storey)
	for(var/atom/movable/A as anything in T)
		if(istype(A, type) && !QDELETED(A) && A.storey == storey)
			return A
	return null

/// Returns what is on T on who's storey, for a for-in loop over a tile: T itself while the world has no storeys.
/proc/storey_contents(turf/T, atom/who)
	if(!T || !GLOB.storey_pieces_count)
		return T
	return storey_contents_at(T, storey_of(who))

/// Returns what is on T on storey, for a for-in loop over a tile: T itself while the world has no storeys.
/proc/storey_contents_at(turf/T, storey = 0)
	if(!T || !GLOB.storey_pieces_count)
		return T
	. = list()
	STOREY_ENSURE(T, storey)
	for(var/atom/movable/A as anything in T) // any storey: filtered to storey
		if(A.storey == storey)
			. += A

/// TRUE when A and B are on storeys that do not touch: different storeys of a tile are out of reach of each other.
/proc/storey_out_of_reach(atom/A, atom/B)
	if(!GLOB.storey_pieces_count || !A || !B)
		return FALSE
	// A turf is reached from every storey: what is done to it lands on the doer's storey.
	if(isturf(A) || isturf(B) || isarea(A) || isarea(B))
		return FALSE
	var/a = storey_of(A)
	var/b = storey_of(B)
	if(a == b)
		return FALSE
	// Ways between storeys are in reach from both their ends.
	for(var/atom/end as anything in list(A, B))
		var/other = end == A ? b : a
		if(istype(end, /obj/structure/storey/stairs))
			var/obj/structure/storey/stairs/S = end
			if(other == S.from_storey || other == S.storey)
				return FALSE
		if(istype(end, /obj/structure/storey/ladder))
			var/obj/structure/storey/ladder/L = end
			if(other == L.from_storey || other == L.storey)
				return FALSE
	return TRUE

/// TRUE when A and B are within dist tiles of each other on the same storey (or a way between their storeys).
/proc/within_reach(atom/A, atom/B, dist = 1)
	if(!A || !B)
		return FALSE
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	if(!TA || !TB || TA.z != TB.z || get_dist(TA, TB) > dist)
		return FALSE
	return !storey_out_of_reach(A, B)

/// TRUE when A and B are joined from storey to storey: the same storey, or a way between their storeys on either tile.
/proc/storey_connected(atom/A, atom/B)
	if(!GLOB.storey_pieces_count)
		return TRUE
	var/a = storey_of(A)
	var/b = storey_of(B)
	if(a == b)
		return TRUE
	if(abs(a - b) != 1)
		return FALSE
	var/low = min(a, b)
	for(var/turf/T as anything in list(get_turf(A), get_turf(B)))
		STOREY_ENSURE(T, low)
		for(var/obj/structure/storey/P as anything in storey_pieces_on(T, low))
			if((istype(P, /obj/structure/storey/stairs) || istype(P, /obj/structure/storey/ladder)) && P.storey == low + 1)
				return TRUE
	return FALSE

/// What someone on storey sees when they look at tile T: its top piece there or under open air, the surface
/// turf, or null for undug rock.
/proc/storey_seen_at(turf/T, storey)
	for(var/s = storey, s >= STOREY_BOTTOM, s--)
		if(!s)
			return T
		if(STOREY_IS_ROCK(s) && !storey_dug(T, s))
			return null
		var/list/pieces = storey_drawn_pieces(T, s)
		if(length(pieces))
			return storey_piece_at(T, s, /obj/structure/storey/wall) || pieces[length(pieces)]
	return null

/// Returns a description of storey for players: "the surface", "1 storey up", "3 storeys down".
/proc/storey_name(storey)
	if(!storey)
		return "the surface"
	var/n = abs(storey)
	return "[n] storey[n == 1 ? "" : "s"] [storey > 0 ? "up" : "down"]"

/// Puts this movable on storey. Returns TRUE when it moved there.
/atom/movable/proc/set_storey(new_storey)
	if(!STOREY_VALID(new_storey))
		return FALSE
	if(new_storey == storey)
		return TRUE
	if(new_storey && isturf(loc))
		STOREY_ENSURE(loc, new_storey)
	var/old = storey
	storey = new_storey
	storey_visibility_update()
	// Its lights (and those it carries) now light another storey (lighting_source.dm).
	for(var/datum/light_source/L as anything in light_sources)
		L.update()
	if(length(SSstorey_views.views))
		storey_thing_moved(src)
		if(length(light_sources) || length(affected_dynamic_lights))
			storey_light_changed(get_turf(src), old) // its light left there
	if(free_view_straights && ismob(src))
		var/mob/walker = src
		walker.storey_step_rises(old)
	SEND_SIGNAL(src, COMSIG_MOVABLE_STOREY_CHANGED, old, new_storey)
#ifdef CORE_HAS_ASSETS
	if(ismob(src))
		ps13_asset_on_zone_transition(src, null, new_storey)
#endif
	// What it carries is on its storey through storey_of(); what stands with it (buckled, pulled) follows.
	for(var/atom/movable/buckled as anything in buckled_mobs)
		buckled.set_storey(new_storey)
	return TRUE
