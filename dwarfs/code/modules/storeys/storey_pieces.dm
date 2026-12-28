/*
 * Storey pieces: what a storey map holds instead of extra z-levels.
 *
 * The authored Fortress maps stay in z-levels. tools/build (storeys target) folds them with
 * byond-devtools' ps13 profile into one level: storey 0 is the surface tile itself, storeys
 * 1, 2, ... are over it and rock storeys -1, -2, ... are under it. Undug rock is no object at
 * all; a dug cell, a floor or a wall is one of these pieces on the surface tile, carrying its
 * storey. Everything else that stood on another level carries its storey the same way.
 *
 * Each turf keeps its pieces in storey_pieces (storey key -> pieces), made only on turfs
 * that have any, so a tile's storeys are looked up without walking its contents.
 */

/// Storey vars (/atom/movable/var/storey, /turf/var/tmp/list/storey_pieces) are declared in
/// core/core/modules/storeys/storey_index.dm; tmp storey_pieces is rebuilt on load from pieces.

/obj/structure/storey
	name = "storey"
	anchored = TRUE
	density = FALSE
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	invisibility = INVISIBILITY_ABSTRACT
	/// FALSE for a piece that does not give its storey a floor to stand on.
	var/floor = TRUE
	/// Cached storey_joined_state() result for walls and non-joining pieces.
	var/tmp/joined_state_cache
	/// icon_state at the time joined_state_cache was computed.
	var/tmp/joined_state_base

/// new /obj/structure/storey/x(turf, storey, from_storey): pieces made in play name their storey (and a way's foot).
/obj/structure/storey/Initialize(mapload, new_storey, new_from_storey)
	if(!isnull(new_storey))
		storey = new_storey
	if(!isnull(new_from_storey) && (istype(src, /obj/structure/storey/stairs) || istype(src, /obj/structure/storey/ladder)))
		vars["from_storey"] = new_from_storey
	. = ..()
	storey_index_add()

/obj/structure/storey/Destroy()
	var/turf/T = loc
	lose_engraving()
	storey_index_remove()
	// What stood on this floor falls (storey_build.dm).
	if(floor && isturf(T))
		storey_fall_all(T, storey)
	if(isturf(T) && (length(GLOB.loose_liquids) || istype(src, /obj/structure/storey/wall)))
		liquid_ground_changed(T, storey)
	return ..()

/obj/structure/storey/Moved(atom/old_loc, movement_dir, forced = FALSE, list/old_locs)
	if(isturf(old_loc))
		storey_index_remove(old_loc)
	. = ..()
	storey_index_add()

/// Files this piece under its storey on its turf.
/obj/structure/storey/proc/storey_index_add()
	if(global.storey_index_add(src, loc, storey))
		GLOB.storey_pieces_count++
		if(length(GLOB.loose_liquids))
			liquid_ground_changed(loc, storey)
		storey_sight_changed(loc, storey)
		if(istype(src, /obj/structure/storey/wall) && isturf(loc))
			storey_invalidate_joined_around(loc, storey)

/// Takes this piece off the index of T (its turf by default).
/obj/structure/storey/proc/storey_index_remove(turf/T = loc)
	if(global.storey_index_remove(src, T, storey))
		GLOB.storey_pieces_count--
		storey_sight_changed(T, storey)
		if(istype(src, /obj/structure/storey/wall) && isturf(T))
			storey_invalidate_joined_around(T, storey)

/// Invalidates cached storey_joined_state() on wall pieces around T on storey.
/proc/storey_invalidate_joined_around(turf/T, storey)
	for(var/obj/structure/storey/wall/W in storey_pieces_on(T, storey))
		W.joined_state_cache = null
	for(var/dir in GLOB.alldirs)
		var/turf/beside = get_step(T, dir)
		if(!beside?.storey_pieces)
			continue
		for(var/obj/structure/storey/wall/W in storey_pieces_on(beside, storey))
			W.joined_state_cache = null

/// The grade of the engraving on this piece, or 0 (engraving.dm). The fortress record puts it back after a load.
/obj/structure/storey/var/tmp/engraved = 0

/// The engraving on this piece goes with it.
/obj/structure/storey/proc/lose_engraving()
	if(!engraved)
		return
	engraved = 0
	if(isturf(loc))
		GLOB.fortress.lose_engraving(loc, storey)

// Ground and wall pieces start in bare rock: one that nothing gives a look (the landing of built
// stairs, the ground under a folded wall) would otherwise draw the /obj/structure stand-in, a grey
// table with a smiling face. Pieces saved without a look come back in this one too.

/// A cell dug out of the rock under the surface, with the floor of the turf it was folded from.
/obj/structure/storey/dug
	name = "dug cell"
	icon = /turf/open/floor/rock::icon
	icon_state = /turf/open/floor/rock::icon_state
	/// Open air under the surface: a dug cell with no floor.
	var/open = FALSE
	/// "water" or "lava" when the cell holds them (from the cave generator); lava cannot be walked.
	var/fluid

/obj/structure/storey/dug/Initialize(mapload, new_storey, new_from_storey)
	if(open)
		floor = FALSE
	return ..()

/// A floor over the surface.
/obj/structure/storey/floor
	name = "floor"
	icon = /turf/open/floor/rock::icon
	icon_state = /turf/open/floor/rock::icon_state

/// A wall on a dug cell or a floor. It blocks its own storey only.
/obj/structure/storey/wall
	name = "wall"
	icon = /turf/closed/rock_dormant::icon
	icon_state = /turf/closed/rock_dormant::icon_state
	density = TRUE
	opacity = FALSE
	floor = FALSE
	/// Rock that stood over the surface (a mountain), not a built wall.
	var/natural = FALSE

/// Stairs from one storey to the next one up, climbing the way they face. storey is the top, from_storey the foot.
/obj/structure/storey/stairs
	name = "stairs"
	// The look of the stairs that joined z-levels (/obj/structure/stairs), in stone.
	icon = 'dwarfs/icons/structures/stone_stairs.dmi'
	icon_state = "stairs"
	materials = /datum/material/stone
	/// Storey of the foot of the stairs; storey is the storey they climb to.
	var/from_storey = 0

/// A ladder from one storey to the next one up. storey is the top, from_storey the foot.
/obj/structure/storey/ladder
	name = "ladder"
	floor = FALSE
	/// Storey of the foot of the ladder; storey is the storey it reaches.
	var/from_storey = 0

/obj/structure/storey/stairs/Initialize(mapload, new_storey, new_from_storey)
	. = ..()
	storey_way_look()
	// Nothing goes on growing on the steps, or over the hole they go down in.
	for(var/obj/structure/plant/P in loc) // any storey: the two that the stairs join
		if(!P.density && (P.storey == storey || P.storey == from_storey))
			qdel(P)

/obj/structure/storey/ladder/Initialize(mapload, new_storey, new_from_storey)
	. = ..()
	storey_way_show(from_storey)

/obj/structure/storey/ladder/storey_loaded()
	storey_way_show(from_storey)

/obj/structure/storey/stairs/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/// Called on a piece that a saved world has just put back, with its saved vars set.
/obj/structure/storey/proc/storey_loaded()
	return

/obj/structure/storey/stairs/storey_loaded()
	storey_way_look()

/// Gives these stairs their look: stone stairs in their material's colours.
/obj/structure/storey/stairs/proc/storey_way_look()
	var/obj/structure/plain = /obj/structure
	if(!icon || icon == initial(plain.icon))
		// No look of their own (stairs saved before they had one): the type's.
		icon = initial(icon)
		icon_state = initial(icon_state)
	if(icon == initial(icon) && materials && length(SSmaterials.materials))
		apply_material(materials)
	storey_way_show(from_storey)

/// Lets a way between storeys be seen like any thing: from the surface when an end of it is there, and from its own
/// storeys in any case. A storey view draws it on the ground as well, but a tilted one stands it up (storey_tilt.dm).
/obj/structure/storey/proc/storey_way_show(from_storey)
	layer = LOW_OBJ_LAYER
	storey_base_invisibility = null
	invisibility = storey && from_storey ? STOREY_INVISIBILITY : 0

/obj/structure/storey/stairs/storey_index_add()
	. = ..()
	storey_index_also(from_storey, TRUE)

/obj/structure/storey/stairs/storey_index_remove(turf/T = loc)
	storey_index_also(from_storey, FALSE, T)
	return ..()

/obj/structure/storey/ladder/storey_index_add()
	. = ..()
	storey_index_also(from_storey, TRUE)

/obj/structure/storey/ladder/storey_index_remove(turf/T = loc)
	storey_index_also(from_storey, FALSE, T)
	return ..()

/// Ways between storeys are filed under both their ends.
/obj/structure/storey/proc/storey_index_also(other, add, turf/T = loc)
	if(!isturf(T) || other == storey)
		return
	if(add)
		global.storey_index_add(src, T, other)
	else
		global.storey_index_remove(src, T, other)

/// How many storey pieces exist; storey checks are skipped while it is 0.
GLOBAL_VAR_INIT(storey_pieces_count, 0)
