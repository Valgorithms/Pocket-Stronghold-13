/*
 * Building and falling on storeys.
 *
 * - Things made in play beside someone off the surface start on that storey (storey_made_by,
 *   from Initialize): a workshop finished by a dwarf in the caves, a log chopped there.
 * - A builder's hammer off the surface lays its blueprint on the builder's storey. Floors and
 *   walls built there become storey pieces in the built turf's look instead of changing the
 *   surface turf; stairs become storey stairs to the storey above, with a landing floor over
 *   the surface.
 * - Something left on a storey with nothing to stand on falls to the first storey under it
 *   that has a floor (storey_fall_check), hurting people by the storeys fallen.
 */

/// TRUE for a thing walked on as a floor of its storey (a lowered drawbridge). See storey_floor_thing().
/atom/movable/var/storey_floor = FALSE

/// Brute damage per storey fallen.
#define STOREY_FALL_DAMAGE 8

/// TRUE when this world uses storeys (it has storey pieces or rock storey generators).
/proc/storey_map()
	return GLOB.storey_pieces_count || length(SSmapping.storey_generators)

/// The storey of whoever made this thing beside it, from the procs that made it, or 0.
/atom/movable/proc/storey_made_by()
	var/turf/here = loc
	if(!isturf(here) || storey)
		return 0
	var/had_opacity = opacity
	var/callee/frame = caller
	for(var/i in 1 to 12)
		if(!frame)
			break
		var/atom/movable/maker = frame.src
		if(ismovable(maker) && maker != src)
			var/s = storey_index_made_by(src, maker, here)
			if(s)
				storey = 0
				storey_opaque = FALSE
				opacity = had_opacity
				return s
		frame = frame.caller
	if(ismob(usr) && usr != src)
		var/mob/M = usr
		var/s = storey_index_made_by(src, M, here)
		if(s)
			storey = 0
			storey_opaque = FALSE
			opacity = had_opacity
			return s
	return 0

/// Things made off the surface in play join their maker's storey. Called from /atom/movable/Initialize.
/atom/movable/proc/storey_join_maker()
	if(storey || istype(src, /obj/structure/storey) || !isturf(loc))
		return
	var/s = storey_made_by()
	if(s)
		set_storey(s)

/// Builds turf type on storey at T as storey pieces: a wall piece for a closed turf, the floor look for an open one.
/// Returns the piece built, or null when the storey cannot take it there.
/proc/storey_build_turf(turf/T, storey, built_type, list/built_materials)
	var/turf/shown = built_type
	if(ispath(built_type, /turf/closed))
		if(!storey_floor_at(T, storey) || storey_wall_at(T, storey))
			return null
		var/obj/structure/storey/wall/W = new(T, storey)
		W.icon = initial(shown.icon)
		W.icon_state = initial(shown.icon_state)
		W.name = initial(shown.name)
		if(built_materials)
			W.materials = built_materials
		return W
	var/obj/structure/storey/P = STOREY_IS_ROCK(storey) ? storey_piece_at(T, storey, /obj/structure/storey/dug) : storey_piece_at(T, storey, /obj/structure/storey/floor)
	if(!P)
		if(STOREY_IS_ROCK(storey) || !storey_floor_supported(T, storey))
			return null
		P = new /obj/structure/storey/floor(T, storey)
	var/obj/structure/storey/dug/D = P
	if(istype(D) && (D.open || D.fluid))
		return null
	P.engraved = 0
	GLOB.fortress.lose_engraving(T, storey) // also one a save has yet to put back
	P.icon = initial(shown.icon)
	P.icon_state = initial(shown.icon_state)
	P.name = initial(shown.name)
	if(built_materials)
		P.materials = built_materials
	return P

/// TRUE when a floor may be laid on T on a storey over the surface: something holds it (a floor or the stairs top beside it, or a wall under it).
/proc/storey_floor_supported(turf/T, storey)
	if(storey <= 0)
		return FALSE
	if(storey - 1 > 0 ? storey_wall_at(T, storey - 1) : (storey - 1 == 0 && T.density))
		return TRUE
	for(var/dir in GLOB.cardinals)
		var/turf/N = get_step(T, dir)
		if(N && (storey_floor_at(N, storey) || storey_piece_at(N, storey, /obj/structure/storey/stairs)))
			return TRUE
	return FALSE

/// Builds stairs at T from storey to the one over it, climbing dir. Over the surface the landing beyond gets a floor.
/proc/storey_build_stairs(turf/T, storey, dir)
	var/above = storey + 1
	var/turf/landing = get_step(T, dir)
	if(!STOREY_VALID(above) || !landing || !storey_walkable(T, storey))
		return null
	if(storey_piece_at(T, storey, /obj/structure/storey/stairs) || storey_piece_at(T, above, /obj/structure/storey/stairs))
		return null
	if(!storey_walkable(landing, above))
		if(above <= 0 || storey_wall_at(landing, above))
			return null
		new /obj/structure/storey/floor(landing, above)
	var/obj/structure/storey/stairs/S = new(T, above, storey)
	S.setDir(dir)
	return S

/// A builder's hammer used off the surface on T: lays the selected blueprint on the builder's storey. Returns TRUE when handled.
/proc/storey_place_blueprint(turf/T, storey, obj/item/builder_hammer/hammer, mob/user)
	var/obj/structure/blueprint/chosen = hammer.selected_blueprint
	if(!chosen)
		to_chat(user, span_warning("[hammer] doesn't have a blueprint selected!"))
		return TRUE
	var/x_end = T.x + initial(chosen.x_size) - 1
	var/y_end = T.y + initial(chosen.y_size) - 1
	if(x_end > world.maxx || y_end > world.maxy)
		to_chat(user, span_warning("You have to free the space required to place the blueprint first!"))
		return TRUE
	var/target = initial(chosen.target_structure)
	var/floor_job = ispath(target, /turf/open)
	if(floor_job ? (storey_wall_at(T, storey) || (!storey_floor_at(T, storey) && !storey_floor_supported(T, storey))) : T.is_blocked_turf(storey = storey))
		to_chat(user, span_warning("You have to free the space required to place the blueprint first!"))
		return TRUE
	for(var/turf/other as anything in block(T.x, T.y, T.z, x_end, y_end, T.z))
		if(storey_locate_at(/obj/structure/blueprint, other, storey) || (other != T && other.is_blocked_turf(storey = storey)))
			to_chat(user, span_warning("You have to free the space required to place the blueprint first!"))
			return TRUE
	var/obj/structure/blueprint/placed = new chosen(T)
	placed.set_storey(storey)
	placed.dir = user.dir
	placed.update_appearance()
	return TRUE

/// Drops AM to the first storey under it with something to stand on, when its own storey has nothing under it.
/proc/storey_fall_check(atom/movable/AM)
	if(QDELETED(AM) || AM.anchored || !isturf(AM.loc) || !AM.storey || istype(AM, /obj/structure/storey))
		return FALSE
	if(!isliving(AM) && !isitem(AM))
		return FALSE
	var/turf/T = AM.loc
	var/s = AM.storey
	if(storey_floor_at(T, s) || storey_piece_at(T, s, /obj/structure/storey/ladder))
		return FALSE
	// Fall until a floor, or undug rock that holds it up.
	var/landing = s
	while(landing > STOREY_BOTTOM)
		var/next = landing - 1
		if(STOREY_IS_ROCK(next) && !storey_dug(T, next))
			break
		landing = next
		if(storey_floor_at(T, landing))
			break
	if(landing == s)
		return FALSE
	AM.set_storey(landing)
	if(isliving(AM))
		var/mob/living/L = AM
		var/fallen = s - landing
		L.visible_message(span_warning("[L] falls!"), span_userdanger("You fall [fallen > 1 ? "[fallen] storeys" : "to the storey below"]!"))
		L.apply_damage(STOREY_FALL_DAMAGE * fallen, BRUTE)
		L.fall_injury(fallen)
		L.fall_on_spikes(T)
		L.Knockdown(2 SECONDS * fallen)
		playsound(T, 'sound/effects/break_stone.ogg', 30, TRUE)
	return TRUE

/// Everything on storey of T that may have lost its floor falls.
/proc/storey_fall_all(turf/T, storey)
	for(var/atom/movable/AM as anything in T)
		if(AM.storey == storey)
			storey_fall_check(AM)

#undef STOREY_FALL_DAMAGE
