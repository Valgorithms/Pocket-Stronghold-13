/*
 * Walking on storeys.
 *
 * A mover walks the storey it is on: turf/Enter() asks storey_walkable() instead of the
 * turf's own density when the mover is off the surface, and only things on the same storey
 * can block it or be bumped. Stairs climb the way they face: from the stairs tile, at their
 * foot, a step in their direction goes up to the storey of their top; from the tile in front
 * of them at the top, a step back onto them goes down to their foot. Ladders are climbed by
 * hand (attack_hand), going to their other end without moving.
 */

/// Storey a mover will be on after a step from from_turf to to_turf: its own, or the other end of the stairs it takes.
/proc/storey_step_target(atom/movable/mover, turf/from_turf, turf/to_turf)
	return storey_step_from(mover.storey, from_turf, to_turf)

/// The same for anything standing on storey of from_turf.
/proc/storey_step_from(storey, turf/from_turf, turf/to_turf)
	if(!isturf(from_turf) || !isturf(to_turf))
		return storey
	var/dir = get_dir(from_turf, to_turf)
	// Up: off the stairs at their foot, the way they climb.
	for(var/obj/structure/storey/stairs/S in storey_pieces_on(from_turf, storey))
		if(S.from_storey == storey && S.dir == dir)
			return S.storey
	// Down: onto the stairs from their top landing, against the way they climb.
	for(var/obj/structure/storey/stairs/S in storey_pieces_on(to_turf, storey))
		if(S.storey == storey && S.dir == REVERSE_DIR(dir))
			return S.from_storey
	return storey

/// TRUE when thing on the tile counts for a mover going to storey: things on that storey, and ways between storeys that end there.
/proc/storey_shares(atom/movable/thing, storey)
	if(thing.storey == storey)
		return TRUE
	if(istype(thing, /obj/structure/storey/stairs))
		var/obj/structure/storey/stairs/S = thing
		return S.from_storey == storey
	if(istype(thing, /obj/structure/storey/ladder))
		var/obj/structure/storey/ladder/L = thing
		return L.from_storey == storey
	return FALSE

/atom/movable/var/tmp/storey_pending = null

/// Called by turf/Entered: the mover took the stairs it was stepping on.
/atom/movable/proc/storey_arrived()
	if(isnull(storey_pending))
		return
	var/target = storey_pending
	storey_pending = null
	if(target != storey)
		set_storey(target)

/// TRUE when a ladder's target end on T cannot be stepped onto.
/proc/storey_ladder_blocked(turf/T, target_storey)
	if(!isturf(T))
		return TRUE
	if(!target_storey)
		return T.density
	if(storey_wall_at(T, target_storey))
		return TRUE
	if(STOREY_IS_ROCK(target_storey) && !storey_dug(T, target_storey))
		return TRUE
	return FALSE

/obj/structure/storey/ladder/attack_hand(mob/living/user, list/modifiers)
	. = ..()
	if(. || !istype(user))
		return
	var/target
	if(user.storey == from_storey)
		target = storey
	else if(user.storey == storey)
		target = from_storey
	else
		return
	if(storey_ladder_blocked(loc, target))
		to_chat(user, span_warning("A wall blocks [src]."))
		return TRUE
	if(user.ridden_horse())
		to_chat(user, span_warning("[user.buckled] can't climb [src]."))
		return TRUE
	user.visible_message(span_notice("[user] climbs [target > user.storey ? "up" : "down"] [src]."), span_notice("You climb [target > user.storey ? "up" : "down"] [src]."))
	user.limb_work_as("climb")
	if(!do_after(user, 2 SECONDS, src))
		return TRUE
	if(QDELETED(src) || QDELETED(user) || !user.Adjacent(src))
		return TRUE
	if(user.storey != (target == storey ? from_storey : storey))
		return TRUE
	if(storey_ladder_blocked(loc, target))
		to_chat(user, span_warning("A wall blocks [src]."))
		return TRUE
	user.set_storey(target)
	return TRUE

/obj/structure/storey/ladder/examine(mob/user)
	. = ..()
	. += span_notice("It joins [storey_name(from_storey)] and [storey_name(storey)].")

/obj/structure/storey/stairs/examine(mob/user)
	. = ..()
	. += span_notice("They climb from [storey_name(from_storey)] to [storey_name(storey)].")
