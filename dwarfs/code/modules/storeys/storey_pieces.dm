/*
 * Storey pieces: what a storey map holds instead of extra z-levels.
 *
 * The authored Fortress maps stay in z-levels. tools/build (storeys target) folds them with
 * byond-devtools' ps13 profile into one level: storey 0 is the surface tile itself, storeys
 * 1, 2, ... are over it and rock storeys -1, -2, ... are under it. Undug rock is no object at
 * all; a dug cell, a floor or a wall is one of these pieces on the surface tile, carrying its
 * storey. Everything else that stood on another level carries its storey the same way.
 *
 * For now the pieces only hold that data: nothing loads a storey map yet. Drawing a storey,
 * walking it, digging and building on it come with the storey core.
 */

/// Storey this thing is on: 0 is the surface, positive over it, negative rock storeys under it.
/atom/movable/var/storey = 0

/obj/structure/storey
	name = "storey"
	anchored = TRUE
	density = FALSE
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	invisibility = INVISIBILITY_ABSTRACT

/// A cell dug out of the rock under the surface, with the floor of the turf it was folded from.
/obj/structure/storey/dug
	name = "dug cell"
	/// Open air under the surface: a dug cell with no floor.
	var/open = FALSE

/// A floor over the surface.
/obj/structure/storey/floor
	name = "floor"

/// A wall on a dug cell or a floor.
/obj/structure/storey/wall
	name = "wall"
	/// Rock that stood over the surface (a mountain), not a built wall.
	var/natural = FALSE

/// Stairs from one storey to the next one up, climbing the way they face.
/obj/structure/storey/stairs
	name = "stairs"
	/// Storey of the foot of the stairs; storey is the storey they climb to.
	var/from_storey = 0

/// A ladder from one storey to the next one up.
/obj/structure/storey/ladder
	name = "ladder"
	/// Storey of the foot of the ladder; storey is the storey it reaches.
	var/from_storey = 0
