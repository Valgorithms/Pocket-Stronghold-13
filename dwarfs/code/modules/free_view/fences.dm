// Fences and fence gates in the tilted (2.5D) view: posts, what is between them, and the leaves of gates, each a side
// that turns with the map. A flat picture for each tile would face the viewer, and no two of them would meet on a turned view.
// Art: tools/sprites/create_fence_faces.py.

/// How far north of the middle of its tile a fence runs, as in the flat view: whoever stands on the tile is south of it.
#define FENCE_AT 8
/// How far the sides of a fence are from its middle.
#define FENCE_OUT 3
/// How far the leaves of an open gate are from the middle of the gateway.
#define GATE_HINGE 13
/// How high the upper sides of posts and of a stone wall are.
#define FENCE_WOOD_UP 19
#define FENCE_STONE_UP 20
#define FENCE_WALL_UP 15
/// How many rows nearer, or farther, a fence counts than what is on its tile.
#define FENCE_ROWS 0.45
/// The ways a stretch of fence goes on, in the names of its pictures.
#define GOES_RIGHT 4
#define GOES_LEFT 8

/obj/structure/fence
	/// Which pictures of fence_faces.dmi it is built of in the tilted view.
	var/faces = "wood"

/obj/structure/fence/stone
	faces = "stone"

/obj/structure/gate
	/// Which pictures of fence_faces.dmi it is built of in the tilted view.
	var/faces = "wood"

/obj/structure/gate/stone
	faces = "stone"

/// TRUE when a fence stands north or south of this one, as way says: the northern one of the two then draws all that is
/// between their posts, for that lies on its own tile. A gate only reaches to the tile's edge.
/obj/structure/fence/proc/fence_beyond(way)
	return (smoothing_junction & way) && !!storey_locate(/obj/structure/fence, get_step(src, way), src)

/// A side of a fence that runs from east to west through x, y. ways: how it goes on, seen from the south. Null when nobody looks at it.
/datum/free_view/ps13/proc/fence_side_ew(atom/A, icon/faces, kind, x, y, ways, seen, lift, storey, part, rows)
	if(!(seen & (NORTH|SOUTH)))
		return null
	if(seen & SOUTH)
		return solid_piece(A, faces, "[kind]-front-[ways]", null, upright_place(x, y - FENCE_OUT, 1, 0), lift, 32, storey, part, rows)
	return solid_piece(A, faces, "[kind]-front-[fence_turned(ways)]", null, upright_place(x, y + FENCE_OUT, -1, 0), lift, 32, storey, part, rows)

/// A side of a fence that runs from south to north through x, y. ways: how it goes on, seen from the east.
/datum/free_view/ps13/proc/fence_side_ns(atom/A, icon/faces, kind, x, y, ways, seen, lift, storey, part, rows)
	if(!(seen & (EAST|WEST)))
		return null
	if(seen & EAST)
		return solid_piece(A, faces, "[kind]-front-[ways]", null, upright_place(x + FENCE_OUT, y, 0, 1), lift, 32, storey, part, rows)
	return solid_piece(A, faces, "[kind]-front-[fence_turned(ways)]", null, upright_place(x - FENCE_OUT, y, 0, -1), lift, 32, storey, part, rows)

/// The same ways seen from behind.
/datum/free_view/ps13/proc/fence_turned(ways)
	return (ways & GOES_RIGHT ? GOES_LEFT : 0) | (ways & GOES_LEFT ? GOES_RIGHT : 0)

/// The pieces of a fence: see fv_solid_extra_pieces().
/datum/free_view/ps13/proc/fence_pieces(obj/structure/fence/fence, seen, lift, storey)
	. = list()
	var/icon/faces = fence.get_material_icon('dwarfs/icons/structures/fence_faces.dmi')
	var/kind = fence.faces
	var/up = lift + (kind == "stone" ? FENCE_STONE_UP : FENCE_WOOD_UP)
	var/joined = fence.smoothing_junction
	var/rows = (seen & (NORTH|SOUTH)) == NORTH ? FENCE_ROWS : -FENCE_ROWS
	var/across = (joined & EAST ? GOES_RIGHT : 0) | (joined & WEST ? GOES_LEFT : 0)
	var/along = (joined & NORTH) && !fence.fence_beyond(NORTH) ? GOES_RIGHT : 0
	var/whole = fence.fence_beyond(SOUTH)
	if((joined & SOUTH) && !whole)
		along |= GOES_LEFT
	// From behind to before: the sides that look along the fence, the wall's upper side, the fence's long side, the ends of the posts.
	. += list(solid_piece(fence, faces, "[kind]-caps-[across]", null, flat_place(0, FENCE_AT), up, 0, storey, 0.03, rows, TRUE))
	. += list(fence_side_ns(fence, faces, kind, 0, FENCE_AT, along, seen, lift, storey, 0, rows))
	// The half posts on the tile's edges have a side that looks back to the middle.
	if((joined & WEST) && (seen & EAST))
		. += list(fence_side_ns(fence, faces, kind, -16, FENCE_AT, 0, EAST, lift, storey, 0, rows))
	else if((joined & EAST) && (seen & WEST) && !(seen & EAST))
		. += list(fence_side_ns(fence, faces, kind, 16, FENCE_AT, 0, WEST, lift, storey, 0, rows))
	. += list(fence_side_ew(fence, faces, kind, 0, FENCE_AT, across, seen, lift, storey, 0.02, rows))
	if(kind == "stone")
		if(across)
			. += list(solid_piece(fence, faces, "stone-top-[across]", null, flat_place(0, FENCE_AT), lift + FENCE_WALL_UP, 0, storey, 0.01, rows))
		if(along)
			. += list(solid_piece(fence, faces, "stone-topns-[along]", null, flat_place(0, FENCE_AT), lift + FENCE_WALL_UP, 0, storey, 0.01, rows))
	for(var/way in list(NORTH, SOUTH))
		if(along & (way == NORTH ? GOES_RIGHT : GOES_LEFT))
			. += fence_post(fence, faces, kind, 0, FENCE_AT + (way == NORTH ? 16 : -16), seen, lift, up, storey, rows)
	if(whole)
		// Whoever stands on the tile stands before this, whichever side it is seen from.
		. += list(fence_side_ns(fence, faces, kind, 0, FENCE_AT - 16, GOES_LEFT|GOES_RIGHT, seen, lift, storey, 0.05, -FENCE_ROWS))
		. += list(fence_side_ew(fence, faces, kind, 0, FENCE_AT - 16, 0, seen, lift, storey, 0.04, -FENCE_ROWS))
		. += list(solid_piece(fence, faces, "[kind]-caps-0", null, flat_place(0, FENCE_AT - 16), up, 0, storey, 0.06, -FENCE_ROWS))
		if(kind == "stone")
			. += list(solid_piece(fence, faces, "stone-topns-[GOES_LEFT|GOES_RIGHT]", null, flat_place(0, FENCE_AT - 16), lift + FENCE_WALL_UP, 0, storey, 0.045, -FENCE_ROWS))
	if(length(fence.contents))
		var/obj/item/flashlight/lamp = fence.contents[1]
		var/icon/lamps = lamp.get_material_icon('dwarfs/icons/structures/fence_decoration.dmi')
		var/state = "[fence.base_icon_state]_lamp[lamp.on ? "_on" : ""]"
		var/foot = up - (kind == "stone" ? 24 : 22) // the row its picture starts in
		// It is round, so one picture of it is enough, which faces whoever looks from between two sides as well.
		var/out_x = seen & EAST ? 1 : seen & WEST ? -1 : 0
		var/out_y = seen & SOUTH ? -1 : seen & NORTH ? 1 : 0
		if(out_x && out_y)
			out_x *= 0.707
			out_y *= 0.707
		. += list(solid_piece(fence, lamps, state, null, upright_place(out_x * 2, FENCE_AT + out_y * 2, -out_y, out_x), foot, 32, storey, 0.07, rows))
	fence_put_straight(fence, .)

/// A post by itself at x, y.
/datum/free_view/ps13/proc/fence_post(atom/A, icon/faces, kind, x, y, seen, lift, up, storey, rows, over = FALSE)
	. = list(solid_piece(A, faces, "[kind]-caps-0", null, flat_place(x, y), up, 0, storey, 0.03, rows, over))
	. += list(fence_side_ns(A, faces, kind, x, y, 0, seen, lift, storey, 0, rows))
	. += list(fence_side_ew(A, faces, kind, x, y, 0, seen, lift, storey, 0, rows))

/// The pieces of a gate. It has a post on either edge of its tile, and opens to the north or, across a fence that runs north, to the west.
/datum/free_view/ps13/proc/gate_pieces(obj/structure/gate/gate, seen, lift, storey)
	. = list()
	var/icon/faces = gate.get_material_icon('dwarfs/icons/structures/fence_faces.dmi')
	var/kind = gate.faces
	var/up = lift + (kind == "stone" ? FENCE_STONE_UP : FENCE_WOOD_UP)
	var/rows = (seen & (NORTH|SOUTH)) == NORTH ? FENCE_ROWS : -FENCE_ROWS
	if(gate.dir & (EAST|WEST))
		// Whoever goes through it walks between its posts.
		. += fence_post(gate, faces, kind, 0, FENCE_AT + 16, seen, lift, up, storey, rows, TRUE)
		. += fence_post(gate, faces, kind, 0, FENCE_AT - 16, seen, lift, up, storey, -FENCE_ROWS)
		if(!gate.open)
			if(seen & (EAST|WEST))
				. += list(solid_piece(gate, faces, "[kind]-leaves", null, seen & EAST ? upright_place(FENCE_OUT, FENCE_AT, 0, 1) : upright_place(-FENCE_OUT, FENCE_AT, 0, -1), lift, 32, storey, 0.02, -FENCE_ROWS))
		else if(seen & (NORTH|SOUTH))
			for(var/side in list(1, -1))
				. += list(solid_piece(gate, faces, "[kind]-leaf_[seen & SOUTH ? "r" : "l"]", null, upright_place(-16, FENCE_AT + side * GATE_HINGE, seen & SOUTH ? 1 : -1, 0), lift, 32, storey, 0.02, side == 1 ? rows : -FENCE_ROWS))
	else
		. += fence_post(gate, faces, kind, -16, FENCE_AT, seen, lift, up, storey, rows, TRUE)
		. += fence_post(gate, faces, kind, 16, FENCE_AT, seen, lift, up, storey, rows)
		if(!gate.open)
			if(seen & (NORTH|SOUTH))
				. += list(solid_piece(gate, faces, "[kind]-leaves", null, seen & SOUTH ? upright_place(0, FENCE_AT - FENCE_OUT, 1, 0) : upright_place(0, FENCE_AT + FENCE_OUT, -1, 0), lift, 32, storey, 0.02, rows))
		else if(seen & (EAST|WEST))
			for(var/side in list(1, -1))
				. += list(solid_piece(gate, faces, "[kind]-leaf_[seen & EAST ? "l" : "r"]", null, upright_place(side * GATE_HINGE, FENCE_AT + 16, 0, seen & EAST ? 1 : -1), lift, 32, storey, rows > 0 ? 0.04 : -0.01, rows))
	fence_put_straight(gate, .)
	if(gate.lower_gate in gate.vis_contents)
		// What hangs on a thing is drawn whatever stands in the thing's own place.
		var/image/nothing = image(null, gate.lower_gate)
		nothing.override = TRUE
		. += list(list(nothing, "", 0, 0, 0, storey, null, null, null, null))

/// Takes the sides that nobody looks at out of pieces, and takes back how far the flat picture of A is moved on the screen: every piece has its place on the ground.
/datum/free_view/ps13/proc/fence_put_straight(atom/A, list/pieces)
	list_clear_nulls(pieces)
	for(var/list/piece as anything in pieces)
		var/image/free_view_picture/side = piece[1]
		side.pixel_w = -A.pixel_w
		side.pixel_z = -A.pixel_z
		side.plain_pos = !side.pixel_w && !side.pixel_z

#undef FENCE_AT
#undef FENCE_OUT
#undef GATE_HINGE
#undef FENCE_WOOD_UP
#undef FENCE_STONE_UP
#undef FENCE_WALL_UP
#undef FENCE_ROWS
#undef GOES_RIGHT
#undef GOES_LEFT
