/*
 * Storey pieces: what a storey map holds instead of extra z-levels.
 *
 * The authored Fortress maps stay in z-levels. tools/build (storeys target) folds them with
 * byond-devtools' ps13 profile into one level: storey 0 is the surface tile itself, storeys
 * 1, 2, ... are over it and rock storeys -1, -2, ... are under it. Undug rock is no object at
 * all; a dug cell, a floor or a wall is one of these pieces on the surface tile, carrying its
 * storey. Everything else that stood on another level carries its storey the same way.
 *
<<<<<<< HEAD
 * Each turf keeps its pieces in storey_pieces (storey key -> pieces), made only on turfs
 * that have any, so a tile's storeys are looked up without walking its contents.
=======
 * For now the pieces only hold that data: nothing loads a storey map yet. Drawing a storey,
 * walking it, digging and building on it come with the storey core.
>>>>>>> origin/master
 */

/// Storey this thing is on: 0 is the surface, positive over it, negative rock storeys under it.
/atom/movable/var/storey = 0

<<<<<<< HEAD
/// Pieces on this turf by storey: STOREY_KEY(storey) -> list of /obj/structure/storey. Null when there are none.
/turf/var/list/storey_pieces

=======
>>>>>>> origin/master
/obj/structure/storey
	name = "storey"
	anchored = TRUE
	density = FALSE
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	invisibility = INVISIBILITY_ABSTRACT
<<<<<<< HEAD
	/// FALSE for a piece that does not give its storey a floor to stand on.
	var/floor = TRUE

/// new /obj/structure/storey/x(turf, storey, from_storey): pieces made in play name their storey (and a way's foot).
/obj/structure/storey/Initialize(mapload, new_storey, new_from_storey)
	if(!isnull(new_storey))
		storey = new_storey
	if(!isnull(new_from_storey) && (istype(src, /obj/structure/storey/stairs) || istype(src, /obj/structure/storey/ladder)))
		vars["from_storey"] = new_from_storey
	. = ..()
	storey_index_add()

/obj/structure/storey/Destroy()
	storey_index_remove()
	return ..()

/obj/structure/storey/Moved(atom/old_loc, movement_dir, forced = FALSE, list/old_locs)
	if(isturf(old_loc))
		storey_index_remove(old_loc)
	. = ..()
	storey_index_add()

/// Files this piece under its storey on its turf.
/obj/structure/storey/proc/storey_index_add()
	var/turf/T = loc
	if(!isturf(T))
		return
	LAZYINITLIST(T.storey_pieces)
	LAZYADDASSOCLIST(T.storey_pieces, STOREY_KEY(storey), src)
	GLOB.storey_pieces_count++

/// Takes this piece off the index of T (its turf by default).
/obj/structure/storey/proc/storey_index_remove(turf/T = loc)
	if(!isturf(T) || !T.storey_pieces)
		return
	var/key = STOREY_KEY(storey)
	var/list/here = T.storey_pieces[key]
	if(!here || !(src in here))
		return
	here -= src
	if(!length(here))
		T.storey_pieces -= key
	if(!length(T.storey_pieces))
		T.storey_pieces = null
	GLOB.storey_pieces_count--
=======
>>>>>>> origin/master

/// A cell dug out of the rock under the surface, with the floor of the turf it was folded from.
/obj/structure/storey/dug
	name = "dug cell"
	/// Open air under the surface: a dug cell with no floor.
	var/open = FALSE

<<<<<<< HEAD
/obj/structure/storey/dug/Initialize(mapload, new_storey, new_from_storey)
	if(open)
		floor = FALSE
	return ..()

=======
>>>>>>> origin/master
/// A floor over the surface.
/obj/structure/storey/floor
	name = "floor"

<<<<<<< HEAD
/// A wall on a dug cell or a floor. It blocks its own storey only.
/obj/structure/storey/wall
	name = "wall"
	density = TRUE
	opacity = FALSE
	floor = FALSE
	/// Rock that stood over the surface (a mountain), not a built wall.
	var/natural = FALSE

/// Stairs from one storey to the next one up, climbing the way they face. storey is the top, from_storey the foot.
=======
/// A wall on a dug cell or a floor.
/obj/structure/storey/wall
	name = "wall"
	/// Rock that stood over the surface (a mountain), not a built wall.
	var/natural = FALSE

/// Stairs from one storey to the next one up, climbing the way they face.
>>>>>>> origin/master
/obj/structure/storey/stairs
	name = "stairs"
	/// Storey of the foot of the stairs; storey is the storey they climb to.
	var/from_storey = 0

<<<<<<< HEAD
/// A ladder from one storey to the next one up. storey is the top, from_storey the foot.
/obj/structure/storey/ladder
	name = "ladder"
	floor = FALSE
	/// Storey of the foot of the ladder; storey is the storey it reaches.
	var/from_storey = 0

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
	var/key = STOREY_KEY(other)
	if(add)
		LAZYINITLIST(T.storey_pieces)
		LAZYADDASSOCLIST(T.storey_pieces, key, src)
		return
	if(!T.storey_pieces)
		return
	var/list/here = T.storey_pieces[key]
	if(!here)
		return
	here -= src
	if(!length(here))
		T.storey_pieces -= key
	if(!length(T.storey_pieces))
		T.storey_pieces = null

/// How many storey pieces exist; storey checks are skipped while it is 0.
GLOBAL_VAR_INIT(storey_pieces_count, 0)
=======
/// A ladder from one storey to the next one up.
/obj/structure/storey/ladder
	name = "ladder"
	/// Storey of the foot of the ladder; storey is the storey it reaches.
	var/from_storey = 0
>>>>>>> origin/master
