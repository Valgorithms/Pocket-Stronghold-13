/// In the tilted view fences and gates are built of sides that turn with the map, each of them drawn, and things wider
/// than a tile stay on their tile.
/datum/unit_test/free_view_fences

/datum/unit_test/free_view_fences/Run()
	var/datum/free_view/ps13/V = core_hooks().free_view_new_view(null)
	var/turf/start = run_loc_floor_bottom_left
	var/turf/middle = locate(start.x + 1, start.y + 1, start.z)
	for(var/kind in list(/obj/structure/fence/wooden, /obj/structure/fence/stone))
		// A crossing with an arm to every side.
		var/obj/structure/fence/hub = allocate(kind, middle)
		for(var/way in GLOB.cardinals)
			allocate(kind, get_step(middle, way))
		for(var/obj/structure/fence/fence in range(1, middle)) // any storey: made here
			fence.smooth_icon()
		TEST_ASSERT_EQUAL(hub.smoothing_junction, NORTH|SOUTH|EAST|WEST, "[kind]: joins its neighbours")
		TEST_ASSERT_EQUAL(V.fv_solid_shape(hub), V.fv_solid_shape(allocate(/obj/structure/gate/wooden, start)), "[kind]: fences and gates have a shape of their own")
		TEST_ASSERT(hub.fence_beyond(SOUTH) && hub.fence_beyond(NORTH), "[kind]: knows the fences north and south of it")
		var/crossing_key = V.fv_solid_extra_key(hub, V.fv_solid_shape(hub))
		for(var/obj/structure/fence/fence in range(1, middle)) // any storey: made here
			check_pieces(V, fence)
		check_sides(V, hub)
		// A gate only reaches to the tile's edge, so the fence draws its own end there.
		var/turf/south = get_step(middle, SOUTH)
		qdel(locate(/obj/structure/fence) in south) // any storey: made here
		var/obj/structure/gate/gate = allocate(kind == /obj/structure/fence/stone ? /obj/structure/gate/stone : /obj/structure/gate/wooden, south)
		hub.smooth_icon()
		TEST_ASSERT((hub.smoothing_junction & SOUTH) && !hub.fence_beyond(SOUTH), "[kind]: a gate is no fence")
		TEST_ASSERT_NOTEQUAL(V.fv_solid_extra_key(hub, V.fv_solid_shape(hub)), crossing_key, "[kind]: is drawn anew when a gate takes a fence's place")
		check_pieces(V, hub)
		for(var/dir in list(SOUTH, EAST))
			gate.setDir(dir)
			check_pieces(V, gate)
			gate.toggle_open()
			check_pieces(V, gate)
			var/hidden = 0
			for(var/list/piece as anything in V.solid_pieces(gate, V.fv_solid_shape(gate), SOUTH|EAST))
				var/image/side = piece[1]
				if(side.loc == gate.lower_gate)
					hidden += side.override && !piece[8]
			TEST_ASSERT_EQUAL(hidden, 1, "[gate.type]: the flat picture of an open gate's lower leaf is hidden")
			gate.toggle_open()
		// A lantern stands on the post.
		var/bare = length(V.solid_pieces(hub, V.fv_solid_shape(hub), SOUTH|EAST))
		new /obj/item/flashlight/fueled/lantern/lit(hub)
		TEST_ASSERT_EQUAL(length(V.solid_pieces(hub, V.fv_solid_shape(hub), SOUTH|EAST)), bare + 1, "[kind]: a lantern on it is drawn")
		check_pieces(V, hub)
		for(var/obj/structure/thing in range(1, middle)) // any storey: made here
			if(istype(thing, /obj/structure/fence) || istype(thing, /obj/structure/gate))
				qdel(thing)

	// What only centres a wide picture on its tile goes along the screen; what moves somebody about their tile does not.
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon, middle)
	var/list/centred = V.fv_mob_centred(beast)
	TEST_ASSERT(length(centred) == 2 && centred[1] == beast.base_pixel_x && centred[1] < -32, "a dragon hangs over both sides of its tile")
	beast.pixel_x += 5
	centred = V.fv_mob_centred(beast)
	TEST_ASSERT_EQUAL(centred[1], beast.base_pixel_x, "and a step aside is none of that")
	TEST_ASSERT(isnull(V.fv_mob_centred(allocate(/mob/living/carbon/human, start))), "people are as wide as their tile")
	var/image/look = image(null, beast)
	look.pixel_w = centred[1]
	var/list/hung = V.creature_middle(look)
	TEST_ASSERT(length(hung) == 2 && abs(hung[1]) <= 1 && hung[2] > 0, "the middle of a dragon's picture is over the middle of its tile")
	look.pixel_w = 0
	TEST_ASSERT(isnull(V.creature_middle(look)), "and a picture that isn't moved is taken as it is")
	// Wherever the map is turned, the middle of the picture stays as far from the tile on the screen as in the flat view.
	for(var/off in list(-45, -20, 0, 30, 45))
		for(var/right in list(0, 10))
			var/matrix/upright = free_view_upright(off, hung[2], null, 0.625, 0, right)
			var/matrix/ground = free_view_ground_matrix(off, 0.625)
			var/x = right + upright.c
			var/y = hung[2] + upright.f
			TEST_ASSERT(abs(ground.a * x + ground.b * y - right) < 0.01 && abs(ground.d * x + ground.e * y - hung[2]) < 0.01, "a wide creature stays on its tile when the map is turned by [off]")
	qdel(V)

/// Every side of A that some view shows has a picture, and the first hides the flat one.
/datum/unit_test/free_view_fences/proc/check_pieces(datum/free_view/ps13/V, obj/structure/A)
	var/static/list/drawn = icon_states('dwarfs/icons/structures/fence_faces.dmi') + icon_states('dwarfs/icons/structures/fence_decoration.dmi')
	for(var/seen in list(SOUTH, NORTH, EAST, WEST, SOUTH|EAST, SOUTH|WEST, NORTH|EAST, NORTH|WEST))
		var/list/pieces = V.solid_pieces(A, V.fv_solid_shape(A), seen)
		TEST_ASSERT(length(pieces) >= 2, "[A.type] ([A.icon_state]) is drawn from side [seen]")
		var/image/first = pieces[1][1]
		TEST_ASSERT(first.override && first.loc == A, "[A.type] ([A.icon_state]): its flat picture is hidden from side [seen]")
		for(var/list/piece as anything in pieces)
			var/image/side = piece[1]
			if(side.loc != A)
				continue
			TEST_ASSERT(side.icon_state in drawn, "[A.type] ([A.icon_state]): there is a picture \"[side.icon_state]\"")
			TEST_ASSERT(side.pixel_w == -A.pixel_w && side.pixel_z == -A.pixel_z, "[A.type]: its sides are placed on the ground, not where the flat picture is")

/// The long sides of A run along the map: one from west to east, seen from the south or north, and one from south to north.
/datum/unit_test/free_view_fences/proc/check_sides(datum/free_view/ps13/V, obj/structure/fence/A)
	var/list/from_south = V.solid_pieces(A, V.fv_solid_shape(A), SOUTH)
	var/list/from_north = V.solid_pieces(A, V.fv_solid_shape(A), NORTH)
	var/list/from_east = V.solid_pieces(A, V.fv_solid_shape(A), EAST)
	TEST_ASSERT_EQUAL(long_side(from_south, "[A.faces]-front-12"), "1,0", "[A.type]: runs from west to east")
	TEST_ASSERT_EQUAL(long_side(from_north, "[A.faces]-front-12"), "-1,0", "[A.type]: and is seen from behind from the north")
	TEST_ASSERT_EQUAL(long_side(from_east, "[A.faces]-front-12"), "0,1", "[A.type]: its southern arm runs from south to north")

/// Which way the first side with picture state among pieces runs over the map, or null.
/datum/unit_test/free_view_fences/proc/long_side(list/pieces, state)
	for(var/list/piece as anything in pieces)
		var/image/side = piece[1]
		if(side.icon_state == state)
			return "[piece[10][3]],[piece[10][4]]"
	return null
