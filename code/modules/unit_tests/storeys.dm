/// Storey core: piece index, walking a storey, stairs between storeys, reach across storeys.
/datum/unit_test/storey_core

/datum/unit_test/storey_core/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(A && B && C, "test floor too small")
	var/before = GLOB.storey_pieces_count

	// A tunnel two cells long on rock storey -1, and undug rock on C.
	var/obj/structure/storey/dug/dA = allocate(/obj/structure/storey/dug, A, -1)
	var/obj/structure/storey/dug/dB = allocate(/obj/structure/storey/dug, B, -1)
	TEST_ASSERT_EQUAL(GLOB.storey_pieces_count, before + 2, "pieces are counted")
	TEST_ASSERT(storey_piece_at(A, -1, /obj/structure/storey/dug) == dA, "piece is indexed under its storey")
	TEST_ASSERT(!storey_piece_at(A, 0), "nothing indexed on the surface")
	TEST_ASSERT(storey_dug(A, -1) && !storey_dug(C, -1), "dug and undug rock")
	TEST_ASSERT(storey_walkable(B, -1) && !storey_walkable(C, -1), "only dug rock is walkable")
	TEST_ASSERT(storey_open_above(A, -1) == FALSE, "the surface roofs storey -1")

	var/mob/living/carbon/human/miner = allocate(/mob/living/carbon/human, A)
	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, B)
	miner.set_storey(-1)
	TEST_ASSERT_EQUAL(storey_of(miner), -1, "set_storey")
	// The surface walker on B does not block the miner below it.
	TEST_ASSERT(miner.Move(B, EAST), "walked the tunnel under someone on the surface")
	TEST_ASSERT_EQUAL(miner.loc, B, "miner moved")
	TEST_ASSERT(!miner.Move(C, EAST), "undug rock blocks")
	TEST_ASSERT_EQUAL(miner.loc, B, "miner stayed")

	// Reach: the walker above is out of reach; the turf itself is not.
	TEST_ASSERT(storey_out_of_reach(miner, walker), "other storey out of reach")
	TEST_ASSERT(!within_reach(miner, walker), "within_reach refuses other storeys")
	TEST_ASSERT(!walker.Adjacent(miner), "Adjacent refuses other storeys")
	walker.set_storey(-1)
	TEST_ASSERT(walker.Adjacent(miner) && same_storey(walker, miner), "same storey is adjacent")
	TEST_ASSERT(storey_locate(/mob/living/carbon/human, B, miner) != null, "storey_locate finds the same storey")
	walker.set_storey(0)
	TEST_ASSERT(!storey_locate_at(/mob/living/carbon/human, B, 0) || storey_locate_at(/mob/living/carbon/human, B, 0) == walker, "storey_locate_at keeps to its storey")
	TEST_ASSERT(!(walker in storey_contents(B, miner)), "storey_contents keeps to the asker's storey")

	// A wall on storey -1 blocks that storey only.
	var/obj/structure/storey/wall/W = allocate(/obj/structure/storey/wall, A, -1)
	TEST_ASSERT(!storey_walkable(A, -1), "storey wall blocks")
	TEST_ASSERT(!miner.Move(A, WEST), "miner bumps the storey wall")
	walker.forceMove(B)
	TEST_ASSERT(walker.Move(A, WEST), "the surface walks over the storey wall")
	qdel(W)

	// Stairs on B climbing east from -1 to the surface: up off them east, down onto them west.
	var/obj/structure/storey/stairs/S = allocate(/obj/structure/storey/stairs, B, 0, -1)
	S.setDir(EAST)
	TEST_ASSERT(storey_floor_at(B, -1), "stairs are a floor at their foot")
	TEST_ASSERT_EQUAL(storey_step_target(miner, B, C), 0, "east off the stairs climbs to their top")
	TEST_ASSERT(miner.Move(C, EAST), "climbed the stairs")
	TEST_ASSERT_EQUAL(miner.storey, 0, "on the surface after climbing")
	TEST_ASSERT(miner.Move(B, WEST), "stepped back onto the stairs")
	TEST_ASSERT_EQUAL(miner.storey, -1, "back at their foot")
	TEST_ASSERT(storey_connected(S, miner), "stairs join both ends")

	qdel(dA)
	qdel(dB)
	qdel(S)
	TEST_ASSERT_EQUAL(GLOB.storey_pieces_count, before, "pieces leave the count")
	TEST_ASSERT(!A.storey_pieces && !B.storey_pieces, "index emptied")

/// Storey sight: hidden from the surface, what a viewer off it sees, and its own lights.
/datum/unit_test/storey_sight

/datum/unit_test/storey_sight/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	var/turf/D = get_step(A, NORTH)
	var/turf/E = get_step(D, NORTH)
	TEST_ASSERT(A && B && C && D && E, "test floor too small")

	// A tunnel A-B-C on storey -1; D and E stay undug rock.
	allocate(/obj/structure/storey/dug, A, -1)
	allocate(/obj/structure/storey/dug, B, -1)
	allocate(/obj/structure/storey/dug, C, -1)

	var/mob/living/carbon/human/miner = allocate(/mob/living/carbon/human, A)
	var/base = miner.invisibility
	miner.set_storey(-1)
	TEST_ASSERT_EQUAL(miner.invisibility, STOREY_INVISIBILITY, "off the surface is hidden from it")
	TEST_ASSERT(miner.see_invisible >= STOREY_INVISIBILITY, "off the surface sees its storey")

	// Things picked up leave their storey; put down they join the holder's.
	var/obj/item/rock = allocate(/obj/item/stack/ore/stone, A)
	rock.set_storey(-1)
	TEST_ASSERT_EQUAL(rock.invisibility, STOREY_INVISIBILITY, "items off the surface are hidden")
	rock.forceMove(miner)
	TEST_ASSERT_EQUAL(rock.storey, 0, "held things leave their storey")
	TEST_ASSERT(rock.invisibility != STOREY_INVISIBILITY, "held things are not storey-hidden")
	TEST_ASSERT_EQUAL(storey_of(rock), -1, "held things are on the holder's storey")
	rock.forceMove(A)
	TEST_ASSERT_EQUAL(rock.storey, -1, "put down on the holder's storey")

	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, B)
	TEST_ASSERT(storey_hidden_from(walker, -1), "the surface is blanked for the storey below")
	TEST_ASSERT(!storey_hidden_from(rock, -1), "own storey is shown")
	var/obj/structure/storey/stairs/S = allocate(/obj/structure/storey/stairs, B, 0, -1)
	TEST_ASSERT(!storey_hidden_from(S, -1) && !storey_hidden_from(S, 0), "stairs show at both ends")
	// Whoever is on the stairs stands on their lower storey, and is seen from both ends as well.
	TEST_ASSERT(miner.Move(B, get_dir(miner, B)), "stepped onto the foot of the stairs")
	TEST_ASSERT_EQUAL(miner.storey, -1, "the foot of the stairs is on the lower storey")
	TEST_ASSERT(!storey_hidden_from(miner, 0) && !storey_hidden_from(miner, -1), "somebody on the stairs shows at both ends")
	TEST_ASSERT_EQUAL(miner.invisibility, base, "somebody on stairs from the surface is seen from it")
	TEST_ASSERT(miner.Move(A, get_dir(miner, A)), "stepped off the foot of the stairs")
	TEST_ASSERT_EQUAL(miner.invisibility, STOREY_INVISIBILITY, "off the stairs the storey below is hidden from the surface again")
	TEST_ASSERT(storey_hidden_from(miner, 0), "off the stairs the storey below is hidden from the one above")
	qdel(S)

	// What the miner sees from A, with a light of range 2 on C.
	var/list/tiles = storey_view_tiles(A, -1, 2, 2, list(list(C, 2, 1)))
	var/list/at_c = tiles[C]
	var/list/at_d = tiles[D]
	var/list/at_e = tiles[E]
	TEST_ASSERT(at_c && at_d && at_e, "tiles in view are described")
	TEST_ASSERT(at_c[1] != "h" && at_c[1] != "r", "the tunnel is in sight")
	TEST_ASSERT_EQUAL(at_c[2], 0, "the light lights its own tile")
	TEST_ASSERT_EQUAL(at_d[1], "r", "the rock face beside the tunnel shows")
	TEST_ASSERT_EQUAL(at_e[1], "h", "rock behind rock is out of sight")
	var/list/dark_tiles = storey_view_tiles(A, -1, 2, 2, list())
	var/list/dark_c = dark_tiles[C]
	TEST_ASSERT_EQUAL(dark_c[2], 255, "no light, no sight")

	// A thing on a tile out of sight is not drawn, whatever its storey.
	TEST_ASSERT(storey_hidden_from(rock, -1, -1, FALSE), "out of sight is blanked")
	TEST_ASSERT(miner.sight & SEE_SELF, "off the surface a mob always sees itself")

	miner.set_storey(0)
	TEST_ASSERT_EQUAL(miner.invisibility, base, "back on the surface is seen again")

/// The sight rule of storeys against what BYOND's own view() showed on the same map.
/datum/unit_test/storey_view_rule

/datum/unit_test/storey_view_rule/Run()
	// A 9 by 9 map seen from its middle, top row first, as view(4) drew it on BYOND 516.1690:
	// W a wall in sight, w a wall out of sight, . open ground in sight, x open ground out of sight.
	var/list/rows = list(
		"xWWWW.W..",
		"wW..W....",
		"xWW.W....",
		"xxW...Wxx",
		"wW....Wxx",
		".......Wx",
		"W....W...",
		"W...Wx...",
		"WW.Wxx...",
	)
	var/w = 9
	var/h = 9
	var/list/opaque = new /list(w * h)
	for(var/x in 1 to w)
		for(var/y in 1 to h)
			var/mark = copytext(rows[h - y + 1], x, x + 1)
			opaque[(x - 1) * h + y] = (mark == "W" || mark == "w")
	var/list/seen = storey_view_rule(opaque, w, h, 5, 5)
	for(var/x in 1 to w)
		for(var/y in 1 to h)
			var/mark = copytext(rows[h - y + 1], x, x + 1)
			var/expected = (mark == "W" || mark == "." ) ? TRUE : FALSE
			TEST_ASSERT_EQUAL(seen[(x - 1) * h + y] ? TRUE : FALSE, expected, "tile [x],[y] ([mark]) is [expected ? "in" : "out of"] sight as on a z-level")

/// Storeys seen as z-levels were: open air shows the storey under it, walls hide what is behind them, stairs look like stairs.
/datum/unit_test/storey_look_down

/datum/unit_test/storey_look_down/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	var/turf/D = get_step(A, NORTH)
	var/turf/E = get_step(D, NORTH)
	TEST_ASSERT(A && B && C && D && E, "test floor too small")

	// A hilltop two storeys up on A, a lower one beside it on B, open air over the surface on C,
	// and a wall on D with open air behind it on E.
	var/obj/structure/storey/floor/top = allocate(/obj/structure/storey/floor, A, 2)
	var/obj/structure/storey/floor/lower = allocate(/obj/structure/storey/floor, B, 1)
	allocate(/obj/structure/storey/wall, D, 2)
	TEST_ASSERT_EQUAL(storey_look_down(B, 2), 1, "open air shows the storey under it")
	TEST_ASSERT_EQUAL(storey_look_down(C, 2), 0, "with no storey under it, the surface")

	var/list/tiles = storey_view_tiles(A, 2, 2, 2, list())
	var/list/at_a = tiles[A]
	var/list/at_b = tiles[B]
	var/list/at_c = tiles[C]
	var/list/at_d = tiles[D]
	var/list/at_e = tiles[E]
	TEST_ASSERT(at_a && at_b && at_c && at_d && at_e, "tiles in view are described")
	TEST_ASSERT(at_a[4] == 2 && (top in at_a[3]) && at_a[2] == 0, "the viewer's own floor is drawn, undimmed")
	TEST_ASSERT(at_b[4] == 1 && (lower in at_b[3]), "the lower hilltop is drawn under open air")
	TEST_ASSERT(at_b[2] > 0 && at_b[2] < 255, "what is under open air is dimmed, not hidden")
	TEST_ASSERT(at_c[1] == "o" && at_c[4] == 0, "over bare surface the surface itself shows")
	TEST_ASSERT(at_d[1] != "h", "a wall beside the viewer is in sight")
	TEST_ASSERT(at_e[1] == "h" && isnull(at_e[4]), "open air behind a wall is out of sight")

	// Who shows on those tiles to a viewer on storey 2.
	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, C)
	var/mob/living/carbon/human/climber = allocate(/mob/living/carbon/human, B)
	climber.set_storey(1)
	TEST_ASSERT(!storey_hidden_from(walker, 2, at_c[4]), "someone on the surface shows under open air")
	TEST_ASSERT(!storey_hidden_from(climber, 2, at_b[4]), "someone on the lower hilltop shows under open air")
	TEST_ASSERT(storey_hidden_from(walker, 2, 2), "the surface under the viewer's own floor stays hidden")
	TEST_ASSERT(storey_hidden_from(climber, 2, 0), "a storey that does not show there stays hidden")
	climber.set_storey(0)

	// The ground is drawn under what stands on it; the bare surface is left as it is.
	var/image/drawn = storey_ground_image(A, FALSE)
	var/image/left = storey_ground_image(C, TRUE)
	TEST_ASSERT(drawn.override && drawn.plane == FLOOR_PLANE, "storey ground takes the surface turf's place, on the floor plane")
	TEST_ASSERT(!left.override, "the surface under open air is not drawn over")

	// Stairs between two storeys off the surface look like stairs, not like a bare structure.
	var/obj/structure/plain = /obj/structure
	var/obj/structure/storey/stairs/S = allocate(/obj/structure/storey/stairs, B, 2, 1)
	TEST_ASSERT(S.icon && S.icon != initial(plain.icon), "stairs have their own look")
	TEST_ASSERT_EQUAL(S.icon_state, "stairs", "stairs use the stairs sprite")
	TEST_ASSERT(S.invisibility == STOREY_INVISIBILITY && S.invisibility > SEE_INVISIBLE_LIVING, "stairs off the surface show to people off the surface only")
	S.icon = initial(plain.icon)
	S.storey_loaded()
	TEST_ASSERT(S.icon && S.icon != initial(plain.icon), "stairs saved without a look get theirs back")
	var/obj/structure/storey/stairs/up = allocate(/obj/structure/storey/stairs, C, 1, 0)
	up.invisibility = INVISIBILITY_ABSTRACT
	up.storey_loaded()
	TEST_ASSERT_EQUAL(up.invisibility, 0, "stairs from the surface are seen from it after a load")

/// Doors and drawbridges on a storey: what blocks sight there blocks that storey and not the
/// surface tile it shares, and a lowered drawbridge is ground to the eye as it is to the feet.
/datum/unit_test/storey_sight_blockers

/datum/unit_test/storey_sight_blockers/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(A && B && C, "test floor too small")

	// A tunnel A-B-C on storey -1, with a door on B and a light on C.
	allocate(/obj/structure/storey/dug, A, -1)
	allocate(/obj/structure/storey/dug, B, -1)
	allocate(/obj/structure/storey/dug, C, -1)
	var/list/lights = list(list(C, 2, 1))
	var/list/open_tiles = storey_view_tiles(A, -1, 2, 2, lights)
	var/list/open_a = open_tiles[A]
	var/list/open_c = open_tiles[C]
	TEST_ASSERT(open_c[1] != "h", "the tunnel's end is in sight down an open tunnel")

	var/obj/structure/mineral_door/door = allocate(/obj/structure/mineral_door, B)
	TEST_ASSERT(door.opacity && !door.storey_opaque, "a closed door on the surface blocks the surface tile")
	door.set_storey(-1)
	TEST_ASSERT(!door.opacity, "a closed door off the surface does not block the surface tile over it")
	TEST_ASSERT(door.storey_opaque, "a closed door off the surface blocks sight on its storey")
	TEST_ASSERT(!storey_see_through(B, -1), "sight on the door's storey stops at the closed door")
	TEST_ASSERT(storey_see_through(B, -2) == FALSE && !storey_dug(B, -2), "undug rock still blocks")
	var/list/shut_tiles = storey_view_tiles(A, -1, 2, 2, lights)
	var/list/shut_a = shut_tiles[A]
	var/list/shut_b = shut_tiles[B]
	var/list/shut_c = shut_tiles[C]
	TEST_ASSERT(shut_b[1] != "h", "the closed door's own tile is in sight")
	TEST_ASSERT_EQUAL(shut_c[1], "h", "what is behind a closed door is out of sight")
	TEST_ASSERT(shut_a[2] > open_a[2], "a light behind a closed door does not shine through it")

	door.set_opacity(FALSE) // as when it opens
	TEST_ASSERT(!door.opacity && !door.storey_opaque, "an open door blocks nothing")
	TEST_ASSERT(storey_see_through(B, -1), "sight passes an open door")
	door.set_opacity(TRUE) // as when it closes
	TEST_ASSERT(!door.opacity && door.storey_opaque, "a door closed off the surface blocks its storey only")
	door.set_storey(0)
	TEST_ASSERT(door.opacity && !door.storey_opaque, "back on the surface it blocks the surface tile again")
	TEST_ASSERT(storey_see_through(B, -1), "a door on the surface does not block the storey under it")
	qdel(door)

	// A hilltop on A one storey up, and a lowered drawbridge over the open air on B beside it.
	allocate(/obj/structure/storey/floor, A, 1)
	var/obj/structure/drawbridge/bridge = allocate(/obj/structure/drawbridge, B)
	bridge.set_storey(1)
	TEST_ASSERT(storey_floor_at(B, 1), "a lowered drawbridge is a floor of its storey")
	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, C)
	var/mob/living/carbon/human/crosser = allocate(/mob/living/carbon/human, C)
	crosser.set_storey(1)

	// From its own storey.
	var/list/tiles = storey_view_tiles(A, 1, 2, 2, list())
	var/list/at_b = tiles[B]
	var/list/at_c = tiles[C]
	TEST_ASSERT_EQUAL(at_b[4], 1, "a lowered drawbridge is ground of the viewer's own storey")
	TEST_ASSERT_EQUAL(at_b[2], 0, "a lowered drawbridge is not dimmed like open air")
	TEST_ASSERT_EQUAL(at_b[1], "o", "the surface under the bridge is still the ground drawn there")
	TEST_ASSERT(at_c[4] == 0 && at_c[2] > 0, "open air beside the bridge still shows the surface, dimmed")
	TEST_ASSERT(!storey_hidden_from(bridge, 1, at_b[4]) && !storey_hidden_from(crosser, 1, at_b[4]), "the bridge and who crosses it show")
	TEST_ASSERT(storey_hidden_from(walker, 1, at_b[4]), "who walks under the bridge does not show on top of it")
	TEST_ASSERT(!storey_hidden_from(walker, 1, at_c[4]), "who walks under open air still shows")

	// From the storey over it.
	TEST_ASSERT_EQUAL(storey_look_down(B, 2), 1, "from above, the look stops at a lowered drawbridge")
	TEST_ASSERT_EQUAL(storey_look_down(B, 2, TRUE), 0, "the ground drawn under the bridge is the surface")
	var/list/from_above = storey_view_tiles(A, 2, 2, 2, list())
	var/list/above_b = from_above[B]
	TEST_ASSERT(above_b[4] == 1 && above_b[1] == "o" && above_b[2] > 0, "from above the bridge's storey shows over the surface, dimmed")
	TEST_ASSERT(!storey_hidden_from(bridge, 2, above_b[4]) && !storey_hidden_from(crosser, 2, above_b[4]), "the bridge and who crosses it show from above")
	TEST_ASSERT(storey_hidden_from(walker, 2, above_b[4]), "who walks under the bridge is hidden from above")

	// Raised, it is a wall to the eye on its storey, and no floor.
	bridge.set_raised(TRUE)
	TEST_ASSERT(!bridge.opacity && bridge.storey_opaque, "a raised drawbridge off the surface blocks its storey only")
	TEST_ASSERT(!storey_see_through(B, 1), "sight on its storey stops at a raised drawbridge")
	TEST_ASSERT(storey_see_through(B, 2), "the storey over it is not blocked")
	TEST_ASSERT_EQUAL(storey_look_down(B, 2), 0, "a raised drawbridge is no ground")
	bridge.set_raised(FALSE)
	TEST_ASSERT(!bridge.storey_opaque && storey_see_through(B, 1), "lowered again, sight passes over it")

/// Rock storeys: digging undug rock out of a storey, its ore, and stairs dug up and down.
/datum/unit_test/storey_rock

/datum/unit_test/storey_rock/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	var/turf/D = get_step(C, EAST)
	TEST_ASSERT(A && B && C && D, "test floor too small")
	var/list/saved = SSmapping.storey_generators.Copy()
	var/datum/map_generator/G = new /datum/map_generator(A.z)
	G.storey = -1
	SSmapping.storey_generators[STOREY_KEY(-1)] = G
	LAZYSET(G.buried_ore, "[B.x],[B.y]", list(/obj/item/stack/ore/coal, 3))

	var/mob/living/carbon/human/miner = allocate(/mob/living/carbon/human, A)
	storey_place_cell(A, -1)
	miner.set_storey(-1)

	// A pick that is not a pick does nothing to the rock.
	var/obj/item/rock = allocate(/obj/item/stack/ore/stone, A)
	TEST_ASSERT(storey_cell_attackby(B, -1, rock, miner, FALSE), "storey cells take the click off the surface")
	TEST_ASSERT(!storey_dug(B, -1), "only a pick digs")

	TEST_ASSERT(storey_dig_rock(B, -1, null), "dug the rock out")
	TEST_ASSERT(storey_dug(B, -1) && storey_walkable(B, -1), "a dug cell is walkable")
	var/obj/item/stack/ore/coal/coal = storey_locate_at(/obj/item/stack/ore/coal, B, -1)
	TEST_ASSERT(coal, "its ore dropped on its storey")
	TEST_ASSERT_EQUAL(coal.invisibility, STOREY_INVISIBILITY, "dropped ore is hidden from the surface")
	TEST_ASSERT(!LAZYACCESS(G.buried_ore, "[B.x],[B.y]"), "ore is taken once")

	// A mountain over the tunnels is no wall in them: what lies diagonally is within reach there, and not on the surface.
	var/turf/N = get_step(A, NORTH)
	var/turf/corner = get_step(B, NORTH)
	storey_dig_rock(N, -1, null)
	storey_dig_rock(corner, -1, null)
	var/obj/item/far = allocate(/obj/item/stack/ore/stone, corner)
	far.set_storey(-1)
	var/was = list(B.density, N.density)
	B.density = TRUE
	N.density = TRUE
	var/below = miner.Adjacent(far)
	miner.set_storey(0)
	far.set_storey(0)
	var/above = miner.Adjacent(far)
	B.density = was[1]
	N.density = was[2]
	miner.set_storey(-1)
	TEST_ASSERT(below, "something round a corner of the tunnels is within reach under a mountain")
	TEST_ASSERT(!above, "but nothing is through the rock of the surface")

	// Stairs down from A towards the miner on B; stairs up out of C climbing east onto the surface at D.
	miner.forceMove(B)
	var/obj/structure/storey/stairs/down = storey_dig_stairs_down(A, -1, miner)
	TEST_ASSERT(down && down.from_storey == -2 && down.storey == -1, "stairs down join -1 and -2")
	TEST_ASSERT(storey_dug(A, -2), "the cell below is dug out")
	TEST_ASSERT(!storey_floor_at(A, -1), "the stairwell is open on the storey above")
	var/obj/structure/storey/stairs/up = storey_dig_stairs_up(C, -1, miner)
	TEST_ASSERT(up && up.from_storey == -1 && up.storey == 0, "stairs up join -1 and the surface")
	TEST_ASSERT(storey_dug(C, -1) && up.dir == EAST, "stairs up climb away from the digger")

	var/obj/structure/storey/dug/lava = storey_place_cell(D, -1, "!")
	TEST_ASSERT(!storey_walkable(D, -1), "lava cannot be walked")
	qdel(lava)

	for(var/turf/T as anything in list(A, B, C, D))
		for(var/obj/structure/storey/P in T)
			qdel(P)
		for(var/obj/item/stack/ore/O in T)
			qdel(O)
	SSmapping.storey_generators = saved
	qdel(G)

/// Makes type at T as if this mob made it (for storey_made_by).
/mob/proc/storey_test_make(type, turf/T)
	return new type(T)

/// Building and falling on storeys: things made off the surface, floors, walls, stairs, falls, murder holes.
/datum/unit_test/storey_build

/datum/unit_test/storey_build/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(A && B && C, "test floor too small")
	var/list/made = list()
	made += storey_place_cell(A, -1)
	made += storey_place_cell(B, -1)

	var/mob/living/carbon/human/miner = allocate(/mob/living/carbon/human, A)
	miner.set_storey(-1)
	var/obj/item/stack/ore/stone/rock = miner.storey_test_make(/obj/item/stack/ore/stone, B)
	TEST_ASSERT_EQUAL(rock.storey, -1, "things made beside someone off the surface join their storey")
	qdel(rock)

	// A wall built on storey -1 is a piece there, not a surface wall; the surface stays clear.
	var/obj/structure/storey/wall/W = storey_build_turf(B, -1, /turf/closed/wall/stone)
	TEST_ASSERT(W && storey_wall_at(B, -1), "wall built on the storey")
	TEST_ASSERT(!B.density, "surface turf untouched")
	TEST_ASSERT(B.is_blocked_turf(storey = -1) && !B.is_blocked_turf(), "only the storey is blocked")
	qdel(W)
	// A tile floor laid on storey -1 changes the dug cell's look.
	var/obj/structure/storey/dug/floor = storey_build_turf(A, -1, /turf/open/floor/tiles)
	TEST_ASSERT(floor && floor.icon_state == initial(/turf/open/floor/tiles::icon_state), "floor laid in the built look")

	// Stairs from the surface to storey 1 lay their landing floor.
	var/obj/structure/storey/stairs/S = storey_build_stairs(B, 0, EAST)
	TEST_ASSERT(S && S.storey == 1 && S.from_storey == 0, "stairs to storey 1")
	TEST_ASSERT(storey_floor_at(C, 1), "landing floor laid over the surface")
	TEST_ASSERT_EQUAL(S.invisibility, 0, "stairs from the surface are seen from it")
	made += S
	made += storey_piece_at(C, 1, /obj/structure/storey/floor)

	// Someone on storey 1 whose floor goes falls to the surface.
	var/mob/living/carbon/human/roofer = allocate(/mob/living/carbon/human, C)
	roofer.set_storey(1)
	qdel(storey_piece_at(C, 1, /obj/structure/storey/floor))
	TEST_ASSERT_EQUAL(roofer.storey, 0, "fell to the surface")

	// A murder hole on the surface over the cell on storey -1.
	TEST_ASSERT_EQUAL(murder_hole_drop_turf(A, 0), A, "murder holes drop to the storey under them")
	TEST_ASSERT(!murder_hole_drop_turf(C, 0), "nothing open under undug rock")

	// Water poured through a hole upstairs comes down on the surface under it, not on the storey of the hole or of whoever pours.
	var/obj/structure/murder_hole/hole = storey_new(/obj/structure/murder_hole, C, 1)
	made += hole
	roofer.set_storey(1)
	var/obj/item/reagent_containers/glass/bucket/bucket = allocate(/obj/item/reagent_containers/glass/bucket, C)
	bucket.reagents.add_reagent(/datum/reagent/water, 50)
	hole.pour(bucket, roofer, C)
	var/obj/effect/temp_visual/pouring/stream = locate() in C
	TEST_ASSERT_EQUAL(stream?.storey, 0, "poured water falls on the storey under the hole")
	made += stream

	for(var/atom/movable/P as anything in made)
		if(!QDELETED(P))
			qdel(P)

/// Storeys and the world: saved pieces come back on their storey, hearing and shots keep to a storey.
/datum/unit_test/storey_world

/datum/unit_test/storey_world/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(A && B && C, "test floor too small")

	// A dug cell saved and loaded again.
	var/obj/structure/storey/dug/cell = storey_place_cell(A, -2, "d")
	var/list/record = SSworld_save.save_atom(cell)
	TEST_ASSERT(SSworld_save.saveable(cell), "storey pieces are saved")
	var/look = "[cell.icon]"
	qdel(cell)
	var/obj/structure/storey/dug/back = SSworld_save.load_atom(record, A)
	TEST_ASSERT(back && back.storey == -2, "loaded on its storey")
	TEST_ASSERT(storey_piece_at(A, -2, /obj/structure/storey/dug) == back, "loaded piece is indexed under its storey")
	TEST_ASSERT(!storey_pieces_on(A, 0), "nothing indexed on the surface")
	TEST_ASSERT_EQUAL("[back.icon]", look, "its look came back")

	// Hearing: off the surface only the same storey, through open ground.
	storey_place_cell(B, -2)
	var/mob/living/carbon/human/speaker = allocate(/mob/living/carbon/human, A)
	var/mob/living/carbon/human/near = allocate(/mob/living/carbon/human, B)
	var/mob/living/carbon/human/above = allocate(/mob/living/carbon/human, B)
	speaker.set_storey(-2)
	near.set_storey(-2)
	var/list/heard = get_hearers_in_view(7, speaker)
	TEST_ASSERT(near in heard, "the same storey hears")
	TEST_ASSERT(!(above in heard), "the surface does not hear the storey below")

	// Shots keep to their storey.
	var/obj/projectile/shot = allocate(/obj/projectile, A)
	shot.set_storey(-2)
	TEST_ASSERT(storey_projectile_misses(shot, above), "a shot below misses the surface")
	TEST_ASSERT(!storey_projectile_misses(shot, near), "a shot hits its own storey")
	TEST_ASSERT(storey_projectile_misses(shot, C), "a shot off the surface never hits the surface turf")

	for(var/turf/T as anything in list(A, B))
		for(var/obj/structure/storey/P in T)
			qdel(P)

/// Storeys over the surface: hills as floors and natural walls, and digging down from the surface.
/datum/unit_test/storey_surface

/datum/unit_test/storey_surface/Run()
	var/turf/open/floor/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(istype(A) && B && C, "test floor too small")

	storey_place_sky_cell(B, 1, TRUE, TRUE)
	storey_place_sky_cell(C, 1, FALSE, FALSE)
	TEST_ASSERT(!storey_walkable(B, 1), "hill rock blocks its storey")
	TEST_ASSERT(storey_walkable(C, 1), "a hilltop is walked on")
	TEST_ASSERT(storey_sky_grass(C, 1), "grass hilltops grow trees")
	TEST_ASSERT(!B.is_blocked_turf(), "the hill over the surface leaves the surface free")

	// Digging down from the surface opens stairs into rock storey -1.
	var/mob/living/carbon/human/digger = allocate(/mob/living/carbon/human, B)
	A.digdown(digger)
	var/obj/structure/storey/stairs/S = storey_piece_at(A, 0, /obj/structure/storey/stairs)
	TEST_ASSERT(S && S.from_storey == -1, "stairs down from the surface")
	TEST_ASSERT(storey_dug(A, -1), "the cell under the surface is dug out")
	TEST_ASSERT(istype(A, /turf/open/floor), "the surface turf stays")

	for(var/turf/T as anything in list(A, B, C))
		for(var/obj/structure/storey/P in T)
			qdel(P)

/// Wildlife on storeys: each storey has its own animals and counts its own players.
/datum/unit_test/storey_wildlife

/datum/unit_test/storey_wildlife/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	TEST_ASSERT(A && B, "test floor too small")
	var/list/saved_gens = SSmapping.storey_generators.Copy()
	var/list/saved_kinds = SSwildlife.kinds_by_z.Copy()
	var/datum/map_generator/caves/upper/G = new(A.z)
	G.storey = -1
	SSmapping.storey_generators[STOREY_KEY(-1)] = G
	SSwildlife.kinds_by_z = list() // an earlier test may have asked for this storey before it had a generator

	var/found_troll = FALSE
	for(var/datum/wildlife_kind/K as anything in SSwildlife.kinds_for(A.z, -1))
		if(ispath(K.path, /mob/living/simple_animal/hostile/troll))
			found_troll = TRUE
	TEST_ASSERT(found_troll, "a rock storey gets its cave generator's animals")

	var/list/visitors = list(list(A, -1))
	TEST_ASSERT(SSwildlife.player_near(B, 5, visitors, -1), "a player counts on their own storey")
	TEST_ASSERT(!SSwildlife.player_near(B, 5, visitors, 0), "a player below does not count on the surface")
	TEST_ASSERT(!SSwildlife.site_ok(B, -1), "undug rock is no place for an animal")

	SSmapping.storey_generators = saved_gens
	SSwildlife.kinds_by_z = saved_kinds
	qdel(G)

/// Cave-ins on rock storeys: rock nearby holds the ceiling up.
/datum/unit_test/storey_cave_in

/datum/unit_test/storey_cave_in/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/obj/structure/storey/dug/D = storey_place_cell(A, -1)
	TEST_ASSERT(!storey_cave_in_unsupported(A, -1), "undug rock beside the cell holds it up")
	TEST_ASSERT(storey_cave_in_unsupported(A, -1, 0), "a cell with nothing around it is unsupported")
	storey_cave_in(A, -1)
	TEST_ASSERT(!QDELETED(D) && storey_dug(A, -1), "a supported cell does not cave in")
	var/obj/item/stick/caught = allocate(/obj/item/stick, A)
	caught.set_storey(-1)
	storey_cave_in_land(list(A), -1)
	TEST_ASSERT(QDELETED(D) && !storey_dug(A, -1), "rock that lands fills the cell")
	for(var/obj/effect/temp_visual/effect as anything in list(/obj/effect/temp_visual/rockfall, /obj/effect/temp_visual/dust_trickle))
		TEST_ASSERT(initial(effect.icon_state) in icon_states(initial(effect.icon)), "[effect] has no picture")

/// A torch carried below ground lights its own storey, and only that one.
/datum/unit_test/storey_carried_light

/datum/unit_test/storey_carried_light/Run()
	var/turf/A = run_loc_floor_bottom_left
	allocate(/obj/structure/storey/dug, A, -1)
	var/mob/living/carbon/human/miner = allocate(/mob/living/carbon/human, A)
	miner.set_storey(-1)
	var/obj/item/flashlight/fueled/torch/torch = allocate(/obj/item/flashlight/fueled/torch, A)
	TEST_ASSERT(miner.put_in_hands(torch), "the torch is in hand")
	var/dark = length(storey_lights_near(A, -1, 5))
	torch.attack_self(miner)
	TEST_ASSERT(torch.on, "the torch burns")
	var/list/lights = storey_lights_near(A, -1, 5)
	TEST_ASSERT_EQUAL(length(lights), dark + 1, "the torch lights the miner's storey")
	TEST_ASSERT_EQUAL(length(storey_lights_near(A, -2, 5)), 0, "and not the one under it")
	var/list/tiles = storey_view_tiles(A, -1, 2, 2, lights)
	TEST_ASSERT(tiles[A][2] < 60, "the miner's tile is bright")
	torch.toggle_on(miner, FALSE)
	TEST_ASSERT(!torch.on, "the torch goes out")
	TEST_ASSERT_EQUAL(length(storey_lights_near(A, -1, 5)), dark, "a torch put out lights nothing")

/// Light below ground blends from tile to tile: tiles beside each other agree on the corners they share.
/datum/unit_test/storey_blended_light

/datum/unit_test/storey_blended_light/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/list/row = list(A)
	for(var/i in 1 to 4)
		row += get_step(row[i], EAST)
		TEST_ASSERT(row[i + 1], "test floor too small")
	for(var/turf/T as anything in row)
		allocate(/obj/structure/storey/dug, T, -1)
	var/list/light = storey_light_map(A, -1, 2)
	for(var/i in 1 to 3)
		var/list/here = light[row[i]]
		var/list/next = light[row[i + 1]]
		TEST_ASSERT(here && next, "the light reaches tile [i + 1], if only at its corners")
		TEST_ASSERT(here[2] == next[1] && here[4] == next[3], "tiles [i] and [i + 1] have the same light where they meet")
		TEST_ASSERT(here[2] < here[1] || i == 1, "the light falls off over tile [i]")
	var/list/last = light[row[4]]
	TEST_ASSERT(last[1] > 0 && !last[2], "the light fades out over the first tile past its reach")
	TEST_ASSERT(!light[row[5]], "and is gone behind it")

	allocate(/obj/structure/storey/wall, row[2], -1)
	light = storey_light_map(A, -1, 2)
	var/list/wall = light[row[2]]
	TEST_ASSERT(wall[1] > 0 && wall[2] > 0, "a wall is lit from edge to edge")
	TEST_ASSERT(!light[row[3]], "no light leaks past a wall")

	var/image/D = image(null, A)
	storey_draw_dark(D, list(40, 40, 40, 40))
	TEST_ASSERT(D.alpha == 40 && !islist(D.color), "even darkness is one flat shade")
	storey_draw_dark(D, list(40, 80, 40, 80))
	TEST_ASSERT(islist(D.color), "uneven darkness is blended")

/// A beast is larger than its tile. Under the viewer's storey it is drawn beneath the floors of that storey.
/datum/unit_test/storey_large_things_below

/datum/unit_test/storey_large_things_below/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(A && B && C, "test floor too small")

	// A hall A-B-C on storey -2 under a floor on A and an opening on B and C.
	for(var/turf/T as anything in list(A, B, C))
		allocate(/obj/structure/storey/dug, T, -2)
		var/obj/structure/storey/dug/over = allocate(/obj/structure/storey/dug, T, -1)
		if(T != A)
			over.open = TRUE
			over.floor = FALSE
	var/mob/living/simple_animal/hostile/cave_dragon/forgotten/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/forgotten, B)
	beast.set_storey(-2)
	var/mob/living/carbon/human/below = allocate(/mob/living/carbon/human, B)
	below.set_storey(-2)
	TEST_ASSERT(storey_outgrows_tile(beast) && !storey_outgrows_tile(below), "a beast is larger than its tile, a person is not")
	TEST_ASSERT(A in storey_picture_turfs(beast), "the beast's picture reaches over the tile beside it")

	var/datum/storey_view/V = new(null)
	allocated += V
	V.see = STOREY_INVISIBILITY
	V.lowers = TRUE
	V.draw(storey_view_tiles(A, -1, 2, 2, list()), -1)
	var/image/picture = V.lowered[beast]
	var/image/floor = V.ground[A]
	var/image/pit = V.ground[B]
	TEST_ASSERT(picture?.override && !V.blanks[beast], "the beast is drawn, by a picture of its own")
	TEST_ASSERT(picture.plane < floor.plane, "the floor beside the opening covers the beast")
	TEST_ASSERT(picture.plane > pit.plane, "the ground under the opening does not")
	TEST_ASSERT(!V.lowered[below] && !V.blanks[below], "a person down there shows as they are")

	// Beside the opening, under the floor, part of it still shows through the opening.
	beast.forceMove(A)
	V.draw(storey_view_tiles(A, -1, 2, 2, list()), -1)
	TEST_ASSERT(V.lowered[beast] && !V.blanks[beast], "a beast that reaches under the opening from beside it shows there")
	below.forceMove(A)
	V.draw(storey_view_tiles(A, -1, 2, 2, list()), -1)
	TEST_ASSERT(V.blanks[below], "a person under the floor does not show")

	beast.set_storey(-1)
	V.draw(storey_view_tiles(A, -1, 2, 2, list()), -1)
	TEST_ASSERT(!V.lowered[beast] && !V.blanks[beast], "on the viewer's own storey the beast is drawn as it is")

/// Who changes storey in view shows or hides at once, and a light lights its new place, without a full refresh.
/datum/unit_test/storey_view_follows

/datum/unit_test/storey_view_follows/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	var/turf/D = get_step(C, EAST)
	TEST_ASSERT(A && B && C && D, "test floor too small")
	for(var/turf/T as anything in list(A, B, C, D))
		allocate(/obj/structure/storey/dug, T, -1)
		allocate(/obj/structure/storey/dug, T, -2)
	var/mob/living/carbon/human/viewer = allocate(/mob/living/carbon/human, A)
	viewer.set_storey(-2)
	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, C)
	walker.set_storey(-1)

	var/datum/storey_view/V = new(null)
	allocated += V
	V.see = STOREY_INVISIBILITY
	V.eye = viewer
	V.draw(storey_view_tiles(A, -2, 4, 4, storey_lights_near(A, -2, 4)), -2)
	SSstorey_views.views["unit test"] = V // no client is needed until the subsystem fires
	var/hidden_before = !!V.blanks[walker]
	walker.set_storey(-2)
	var/shown_after = !V.blanks[walker]
	walker.set_storey(-1)
	var/hidden_after = !!V.blanks[walker]
	walker.set_storey(-2)
	V.stale = 0
	var/obj/item/flashlight/fueled/torch/torch = allocate(/obj/item/flashlight/fueled/torch, C)
	walker.put_in_hands(torch)
	torch.attack_self(walker)
	var/lit_stale = V.stale
	V.relight()
	var/list/at_d = V.tiles[D]
	var/dark_at_first = at_d[2]
	walker.forceMove(D)
	var/moved_stale = V.stale
	V.relight()
	var/dark_when_near = at_d[2]
	var/obj/structure/storey/wall/wall = allocate(/obj/structure/storey/wall, C, -2)
	var/wall_stale = V.stale
	var/list/light = storey_light_map(D, -2, 5)
	var/past_wall = !!light[B]
	qdel(wall)
	light = storey_light_map(D, -2, 5)
	var/past_nothing = !!light[B]
	SSstorey_views.views -= "unit test"
	// With nobody looking, too: players in a browser are lit by the same maps.
	var/obj/structure/mineral_door/door = allocate(/obj/structure/mineral_door, C)
	door.set_storey(-2)
	light = storey_light_map(D, -2, 5)
	var/past_door = !!light[B]
	qdel(door)
	light = storey_light_map(D, -2, 5)
	var/past_no_door = !!light[B]
	wall = allocate(/obj/structure/storey/wall, C, -2)
	light = storey_light_map(D, -2, 5)
	var/past_new_wall = !!light[B]

	TEST_ASSERT(hidden_before, "a person on the storey above is hidden")
	TEST_ASSERT(shown_after, "coming down, they show at once")
	TEST_ASSERT(hidden_after, "going up, they are gone at once")
	TEST_ASSERT(lit_stale && moved_stale, "a torch lit or carried on has the view drawn again")
	TEST_ASSERT(dark_when_near < dark_at_first, "the light moves with who carries it")
	TEST_ASSERT(wall_stale > moved_stale, "a wall that goes up has all of the view drawn again")
	TEST_ASSERT(!past_wall && past_nothing, "a light stops at a wall, and shines on when it is gone")
	TEST_ASSERT(!past_door && past_no_door, "a light shines on where a shut door is taken away")
	TEST_ASSERT(!past_new_wall, "and stops at a new wall when nobody looks")

/// Stands in for a client whose view is tilted.
/datum/storey_test_client
	var/view = "19x15"
	var/view_squash = 0.625
	var/list/images = list()
	var/atom/eye
	var/mob/mob
	var/dir = NORTH
	var/datum/free_view/ps13/free_view

/// In a tilted view under the surface the lowest storey in sight lies on the map's ground, and the others over it.
/datum/unit_test/storey_view_tilted

/datum/unit_test/storey_view_tilted/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST) // open, down to the storey under it
	var/turf/far = locate(B.x, B.y + 3, B.z) // the ground seen through B
	var/turf/rock = locate(A.x + 2, A.y, A.z)
	TEST_ASSERT(A && B && far && rock, "test floor too small")
	allocate(/obj/structure/storey/dug, A, -1)
	var/obj/structure/storey/dug/hole = allocate(/obj/structure/storey/dug, B, -1)
	hole.open = TRUE
	hole.floor = FALSE
	for(var/turf/T as anything in list(A, B, far))
		allocate(/obj/structure/storey/dug, T, -2)
	var/obj/structure/storey/stairs/flight = allocate(/obj/structure/storey/stairs, B, -1, -2)
	TEST_ASSERT_EQUAL(flight.invisibility, STOREY_INVISIBILITY, "stairs between two storeys under the surface show there")
	var/obj/structure/storey/ladder/ladder = allocate(/obj/structure/storey/ladder, far, -1, -2)
	TEST_ASSERT_EQUAL(ladder.invisibility, STOREY_INVISIBILITY, "and so do ladders")
	qdel(flight) // the hole alone
	qdel(ladder)
	var/mob/living/carbon/human/viewer = allocate(/mob/living/carbon/human, A)
	viewer.set_storey(-1)
	var/mob/living/carbon/human/seen = allocate(/mob/living/carbon/human, far)
	seen.set_storey(-2)
	var/mob/living/carbon/human/covered = allocate(/mob/living/carbon/human, A)
	covered.set_storey(-2)
	var/mob/living/carbon/human/behind = allocate(/mob/living/carbon/human, B)
	behind.set_storey(-2)
	var/mob/living/simple_animal/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/forgotten, B)
	beast.toggle_ai(AI_OFF)
	beast.set_storey(-2)

	var/datum/storey_test_client/C = new
	allocated += C
	C.eye = viewer
	C.mob = viewer
	var/datum/free_view/ps13/view = core_hooks().free_view_new_view(null)
	allocated += view
	C.free_view = view
	var/datum/storey_view/V = new(null)
	allocated += V
	V.owner = C
	V.eye = viewer
	V.see = STOREY_INVISIBILITY
	view.owner = C
	SSstorey_views.views[C] = V
	V.draw(storey_view_tiles(A, -1, 5, 5, list()), -1)

	var/list/faults = list()
	if(!V.tilted || V.base != -2 || V.open[B] != -2)
		faults += "the storey under the hole is not the ground (tilted [V.tilted], base [V.base], open [V.open[B]])"
	if(V.flat?[far]?[1] == "h" || V.flat?[A]?[1] != "h")
		faults += "the ground does not show where the line of sight through the hole meets it, and only there"
	if(!V.tilt_shows(seen) || V.tilt_shows(covered))
		faults += "somebody down there does not show by the line of sight"
	if(V.blanks[beast] || !V.blanks[behind] || view.fv_swung_nearer(beast) >= 0 || view.fv_swung_nearer(seen))
		faults += "a beast right under the hole is hidden, a person there is not, or a floor does not cover its head"
	if(V.blanks[seen] || !V.blanks[covered])
		faults += "the person seen through the hole is hidden, or the one under the floor is not"
	if(view.fv_storey_of(viewer) != 1 || view.fv_storey_of(seen) != 0)
		faults += "storeys are not counted from the ground of the view"
	var/list/parts = view.fv_tile_parts(A)
	if(!istype(parts[3]["1"], /obj/structure/storey/dug))
		faults += "the viewer's floor is not raised"
	if(!view.floor_edge || !view.floor_ends(A, parts) || !view.fv_open_air(B, 1) || view.fv_open_air(A, 1) || view.fv_open_air(rock, 1))
		faults += "the floor has no edge beside the hole, or has one where there is none"
	parts = view.fv_tile_parts(B)
	if(parts[3]["1"])
		faults += "there is a floor over the hole"
	parts = view.fv_tile_parts(rock)
	if(!istype(parts[1]["1"], /obj/effect/storey_rock))
		faults += "undug rock beside a dug cell is no wall"

	C.view_squash = 1
	V.draw(storey_view_tiles(A, -1, 5, 5, list()), -1)
	if(V.tilted || V.flat || view.under_ground() || view.fv_storey_of(viewer) != -1)
		faults += "the view stays tilted when it is not"
	SSstorey_views.views -= C
	V.owner = null
	view.owner = null
	TEST_ASSERT(!length(faults), jointext(faults, "; "))

/// Whoever goes down from the surface sees its ground fade over them: in its own light, raised by a storey, and only what they saw.
/datum/unit_test/storey_surface_fades

/datum/unit_test/storey_surface_fades/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	TEST_ASSERT(A && B, "test floor too small")
	for(var/turf/T as anything in list(A, B))
		allocate(/obj/structure/storey/dug, T, -1)
	var/mob/living/carbon/human/viewer = allocate(/mob/living/carbon/human, A)
	var/datum/storey_test_client/C = new
	allocated += C
	C.eye = viewer
	C.mob = viewer
	var/datum/free_view/ps13/view = core_hooks().free_view_new_view(null)
	allocated += view
	C.free_view = view
	view.owner = C
	view.centre = A
	viewer.set_storey(-1)
	var/datum/storey_view/V = new(null)
	allocated += V
	V.owner = C
	V.eye = viewer
	V.see = STOREY_INVISIBILITY
	SSstorey_views.views[C] = V
	V.draw(storey_view_tiles(A, -1, 5, 5, list()), -1)

	var/list/faults = list()
	view.surface_leaves(A)
	var/list/there = list()
	for(var/image/I as anything in view.leaving)
		var/list/piece = view.leaving[I]
		there[I.loc] = piece
		if(!(I in C.images) || !view.fades_out(I))
			faults += "the ground at [I.loc?.x],[I.loc?.y] is not on its way out"
	if(!there[A] || !there[B])
		faults += "the ground is gone at once"
	else if(there[A][3] != 64 || there[A][6] != 1)
		faults += "the ground is not a storey up ([there[A][3]], [there[A][6]])"
	if(!V.tiles || length(there) > length(V.tiles))
		faults += "more ground fades than there is in view"
	view.leaving = list()
	var/obj/structure/storey/stairs/way_down = allocate(/obj/structure/storey/stairs, B, 0, -1)
	view.surface_leaves(A)
	var/list/covered = list()
	for(var/image/I as anything in view.leaving)
		covered[I.loc] = TRUE
	if(!covered[A] || covered[B])
		faults += "grass fades over the hole of the stairs they came down"
	qdel(way_down)
	view.leaving = list()
	view.surface_leaves(locate(A.x + 5, A.y, A.z))
	if(length(view.leaving))
		faults += "the ground of another place fades"
	SSstorey_views.views -= C
	C.free_view = null
	view.owner = null
	V.owner = null
	TEST_ASSERT(!length(faults), jointext(faults, "; "))

/// Seen from the surface in a tilted view, a way down is a hole in the ground with the steps in it, under the ground beside it.
/datum/unit_test/storey_way_down_hole

/datum/unit_test/storey_way_down_hole/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/up_at = locate(A.x + 3, A.y, A.z)
	TEST_ASSERT(A && B && up_at, "test floor too small")
	var/obj/structure/plant/decor/flower/flower = allocate(/obj/structure/plant/decor/flower, A)
	var/mob/living/carbon/human/digger = allocate(/mob/living/carbon/human, B)
	var/obj/structure/storey/stairs/S = storey_dig_stairs_down(A, 0, digger)
	TEST_ASSERT(S, "dug stairs down from the surface")
	allocated += S
	TEST_ASSERT(QDELETED(flower), "a flower grows on where the stairs were dug")
	TEST_ASSERT_EQUAL(storey_way_down(A), S, "the way down at the tile")
	TEST_ASSERT(isnull(storey_way_down(B)), "there is no way down beside it")

	var/datum/free_view/ps13/view = core_hooks().free_view_new_view(null)
	allocated += view
	var/seen = SOUTH|EAST
	var/list/pieces = view.solid_pieces(S, TILT_SHAPE_CLIMB, seen)
	var/list/faults = list()
	var/holes = 0
	for(var/list/piece as anything in pieces)
		var/image/I = piece[1]
		if(I.loc == A && I.override)
			holes++
			if(I.icon || length(I.underlays) != length(A.underlays))
				faults += "the hole keeps the ground's picture, or loses its light"
			continue
		if(I.loc == A ? !I.mouse_opacity : I.mouse_opacity)
			faults += "a click in the hole is not one on its tile"
		if(I.plane != STOREY_BELOW_THING_PLANE && I.plane != STOREY_BELOW_GROUND_PLANE)
			faults += "a piece is drawn over the ground"
		if(piece[3] + piece[4] > 0)
			faults += "a piece reaches [piece[3] + piece[4]] pixels over the ground"
		if(piece[7])
			faults += "a piece is lit twice"
	if(holes != 1)
		faults += "[holes] holes in the ground"

	// Two ways down beside each other are one shaft, with no wall between them.
	var/walls_before = length(pieces)
	var/obj/structure/storey/stairs/beside = allocate(/obj/structure/storey/stairs, get_step(A, NORTH), 0, -1)
	var/key = view.fv_solid_extra_key(S, TILT_SHAPE_CLIMB)
	if(length(view.solid_pieces(S, TILT_SHAPE_CLIMB, seen)) >= walls_before)
		faults += "a wall stands between two shafts that join"
	qdel(beside)
	if(view.fv_solid_extra_key(S, TILT_SHAPE_CLIMB) == key)
		faults += "the shaft is not drawn again when its neighbour goes"

	// Stairs that climb from the ground stand on it.
	var/obj/structure/storey/stairs/climbs = allocate(/obj/structure/storey/stairs, up_at, 1, 0)
	var/list/standing = view.solid_pieces(climbs, TILT_SHAPE_CLIMB, seen)
	for(var/list/piece as anything in standing)
		var/image/I = piece[1]
		if(I.plane != FREE_VIEW_TILT_PLANE || I.loc != climbs)
			faults += "stairs up from the ground are sunk in it"
			break
	var/list/again = view.solid_pieces(S, TILT_SHAPE_CLIMB, seen)
	var/image/lit = again[length(again)][1]
	lit.underlays += image('icons/effects/effects.dmi', "nothing")
	var/light = length(lit.underlays)
	view.solid_keep(pieces, again)
	var/image/kept = again[length(again)][1]
	if(kept != pieces[length(pieces)][1] || length(kept.underlays) != light)
		faults += "a hole that is still there is drawn anew, or doesn't get its new light"

	// From under the ground the same stairs stand on their foot, with new pictures.
	var/datum/storey_test_client/C = new
	allocated += C
	C.eye = digger
	C.mob = digger
	view.owner = C
	var/datum/storey_view/V = new(null)
	allocated += V
	V.tilted = TRUE
	V.storey = -1
	V.base = -1
	V.tiles = alist()
	SSstorey_views.views[C] = V
	var/list/from_below = view.solid_pieces(S, TILT_SHAPE_CLIMB, seen)
	var/image/first = from_below[1][1]
	if(first.plane != FREE_VIEW_TILT_PLANE || view.leads_down(S))
		faults += "the stairs are sunk for somebody at their foot"
	if(length(view.solid_keep(pieces, from_below)))
		faults += "pictures from under the ground are kept over it"
	SSstorey_views.views -= C
	view.owner = null
	TEST_ASSERT(!length(faults), jointext(faults, "; "))

/// Whoever climbs a stair in a tilted view sees the floors of the new storey fade in over the storey they came from.
/datum/unit_test/storey_climb_fades

/datum/unit_test/storey_climb_fades/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/far = locate(A.x + 4, A.y, A.z)
	TEST_ASSERT(A && B && far, "test floor too small")
	var/obj/structure/storey/dug/upper = allocate(/obj/structure/storey/dug, A, -1)
	var/obj/structure/storey/dug/hole = allocate(/obj/structure/storey/dug, B, -1)
	hole.open = TRUE
	hole.floor = FALSE
	for(var/turf/T as anything in list(A, B, far))
		allocate(/obj/structure/storey/dug, T, -2)
	allocate(/obj/structure/storey/stairs, B, -1, -2)
	var/mob/living/carbon/human/viewer = allocate(/mob/living/carbon/human, A)
	viewer.set_storey(-2)
	var/mob/living/carbon/human/friend = allocate(/mob/living/carbon/human, A)
	friend.set_storey(-2)

	var/datum/storey_test_client/C = new
	allocated += C
	C.eye = viewer
	C.mob = viewer
	var/datum/free_view/ps13/view = core_hooks().free_view_new_view(null)
	allocated += view
	C.free_view = view
	view.owner = C
	view.centre = A
	var/datum/storey_view/V = new(null)
	allocated += V
	V.owner = C
	V.eye = viewer
	V.see = STOREY_INVISIBILITY
	SSstorey_views.views[C] = V
	V.draw(storey_view_tiles(A, -2, 5, 5, list()), -2)

	var/list/faults = list()
	V.ahead_from = alist()
	if(!(upper in V.floors_above()))
		faults += "the floor at the top of the stairs is not sent ahead"
	if(V.left || view.fv_climbed())
		faults += "a storey was left before anybody climbed"

	viewer.set_storey(-1)
	V.draw(storey_view_tiles(A, -1, 5, 5, list()), -1)
	var/image/under = V.ground[A]
	if(!view.fv_climbed() || V.flat?[A]?[1] == "h" || !V.fading[A] || under?.alpha)
		faults += "the ground under the new floor is not fading out (climbed [view.fv_climbed()], [V.flat?[A]?[1]], alpha [under?.alpha])"
	if(!V.tilt_shows(friend))
		faults += "what stands on it went at once"
	V.climb_over()
	if(!V.left)
		faults += "the storey under the floors went before they were there"
	V.left_until = world.time
	V.climb_over()
	if(V.left || !V.stale)
		faults += "the storey under the floors stays"
	V.draw(storey_view_tiles(A, -1, 5, 5, list()), -1)
	under = V.ground[A]
	if(V.flat?[A]?[1] != "h" || V.fading[A] || under?.alpha != 255)
		faults += "the ground out of sight is not as it was (alpha [under?.alpha])"

	// Whoever comes to a higher storey from another place sees it at once.
	V.draw(storey_view_tiles(A, -2, 5, 5, list()), -2)
	view.centre = far
	V.draw(storey_view_tiles(A, -1, 5, 5, list()), -1)
	if(V.left || view.fv_climbed())
		faults += "a jump counts as a climb"

	// The light lies over the floor's picture, so that a picture still on its way to the client leaves no white floor.
	var/list/layers = tilt_floor_layers(list('icons/effects/alphacolors.dmi', "#884422"), "#808080")
	var/mutable_appearance/light = layers[1]
	var/mutable_appearance/picture = layers[2]
	if(light.blend_mode != BLEND_MULTIPLY || picture.blend_mode == BLEND_MULTIPLY || picture.layer >= light.layer)
		faults += "a floor's picture is laid over its light"

	SSstorey_views.views -= C
	V.owner = null
	view.owner = null
	TEST_ASSERT(!length(faults), jointext(faults, "; "))

/// Whoever goes down stairs stays in the sight of a tilted view from their top until they are off them, whatever shows of the floor below.
/datum/unit_test/storey_stairs_seen

/datum/unit_test/storey_stairs_seen/Run()
	var/turf/A = run_loc_floor_bottom_left // the foot of the stairs, under the viewer's floor
	var/turf/B = get_step(A, EAST)
	var/turf/top = get_step(B, EAST)
	var/turf/by = get_step(A, NORTH)
	for(var/turf/T as anything in list(A, B, top, by))
		allocate(/obj/structure/storey/dug, T, -2)
		var/obj/structure/storey/dug/floor = allocate(/obj/structure/storey/dug, T, -1)
		if(T == B)
			floor.open = TRUE
			floor.floor = FALSE
	var/obj/structure/storey/stairs/S = allocate(/obj/structure/storey/stairs, B, -1, -2)
	S.setDir(EAST)
	var/mob/living/carbon/human/viewer = allocate(/mob/living/carbon/human, by)
	viewer.set_storey(-1)
	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, top)
	walker.set_storey(-1)
	walker.set_glide_size(8)

	var/datum/storey_test_client/C = new
	allocated += C
	C.eye = viewer
	C.mob = viewer
	var/datum/free_view/ps13/view = core_hooks().free_view_new_view(null)
	allocated += view
	C.free_view = view
	view.owner = C
	var/datum/storey_view/V = new(null)
	allocated += V
	V.owner = C
	V.eye = viewer
	V.see = STOREY_INVISIBILITY
	SSstorey_views.views[C] = V
	var/list/views = free_view_straights
	free_view_straights = list()

	var/list/faults = list()
	for(var/bearing in list(0, 45, 135, 180, 225, 315))
		view.turn_to = bearing
		walker.forceMove(top)
		walker.set_storey(-1)
		V.draw(storey_view_tiles(by, -1, 5, 5, list()), -1)
		if(V.blanks[walker])
			faults += "[bearing]: hidden at the top"
		walker.Move(B, WEST)
		if(walker.storey != -2 || V.blanks[walker])
			faults += "[bearing]: hidden on the stairs"
		V.draw(storey_view_tiles(by, -1, 5, 5, list()), -1)
		if(V.blanks[walker])
			faults += "[bearing]: hidden on the stairs when the view is drawn again"
		walker.Move(A, WEST)
		if(V.blanks[walker])
			faults += "[bearing]: hidden before they are off the stairs"
		walker.storey_step.started -= walker.storey_step.time
		walker.storey_off_seen()
		if(!V.blanks[walker] != V.tilt_shows(walker))
			faults += "[bearing]: seen through the floor, or not seen through the hole, at the foot"
	free_view_straights = views
	SSstorey_views.views -= C
	C.free_view = null
	view.owner = null
	V.owner = null
	TEST_ASSERT(!length(faults), jointext(faults, "; "))

/// Seen from the surface in a tilted view, the ground covers whoever goes down through it from the feet up.
/datum/unit_test/storey_sinking

/datum/unit_test/storey_sinking/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/top = get_step(B, EAST)
	allocate(/obj/structure/storey/dug, A, -1)
	allocate(/obj/structure/storey/dug, B, -1)
	var/obj/structure/storey/stairs/S = allocate(/obj/structure/storey/stairs, B, 0, -1)
	S.setDir(EAST)
	var/list/rows = storey_hole_rows(0, 0.625, NONE)
	TEST_ASSERT(!rows[64] && rows[65] && rows[96] && !rows[97], "a hole is as wide as a tile")
	TEST_ASSERT(rows[80][1] == 71 && rows[80][2] == 90, "and as high as the ground looks from the side ([json_encode(rows[80])])")
	rows = storey_hole_rows(0, 0.625, EAST)
	TEST_ASSERT(!rows[64] && rows[97] && rows[128], "two shafts that join are one hole")
	rows = storey_hole_rows(45, 0.625, NONE)
	TEST_ASSERT(rows[80][1] < 68 && rows[80][2] > 93 && rows[60][1] > rows[70][1], "a turned one stands on its corner")

	var/mob/living/carbon/human/viewer = allocate(/mob/living/carbon/human, get_step(top, NORTH))
	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, top)
	walker.set_glide_size(8)
	var/datum/storey_test_client/C = new
	allocated += C
	C.eye = viewer
	C.mob = viewer
	var/datum/free_view/ps13/view = core_hooks().free_view_new_view(null)
	allocated += view
	C.free_view = view
	view.owner = C
	var/list/views = free_view_straights
	free_view_straights = list()

	var/list/faults = list()
	var/image/I = image(null, walker)
	view.sink_picture(I, walker)
	if(length(I.filters))
		faults += "somebody on the ground is masked"
	walker.Move(B, WEST)
	var/datum/storey_step/down = walker.storey_step_now()
	var/list/run = view.sink_picture(I, walker)
	if(length(I.filters) != 1 || !(I.appearance_flags & KEEP_TOGETHER) || length(run) != 3)
		faults += "the mask is not on somebody who goes down, or doesn't move with them"
	if(view.sink_picture(I, walker))
		faults += "a mask that is on its way starts again"
	for(var/bearing in list(0, 45, 90, 135, 180, 225, 315))
		// Up to the edge of the hole nothing is cut off: the mask lies under the feet, wherever they are.
		var/list/hole = storey_hole_rows(bearing, 0.625, NONE)
		for(var/part in list(0, 0.25, 0.5))
			var/list/place = view.sink_place(walker, down, B, down.time * part, "cover", bearing, 0.625, NONE)
			for(var/column in 71 to 90)
				var/at = column - place[1]
				var/list/row = at >= 1 && at <= 160 ? hole[round(at)] : null
				if((row ? row[1] - 1 : 80) - 80 + place[2] > -14)
					faults += "[bearing]: feet are cut off at [part] of the first step"
					break
	var/list/ends = view.sink_place(walker, down, B, down.time, "cover", 45, 0.625, NONE)
	down.started -= down.time
	var/list/stands = view.sink_place(walker, null, B, 0, "cover", 45, 0.625, NONE)
	if(abs(ends[1] - stands[1]) > 0.1 || abs(ends[2] - stands[2]) > 0.1 || abs(stands[2] - (TILT_STOREY / 2 - TILT_FOOT)) > 0.1)
		faults += "the mask ends at [json_encode(ends)] and lies at [json_encode(stands)] on somebody who stands on the stairs"
	if(view.sink_picture(I, walker) || length(I.filters) != 1)
		faults += "somebody who stands on the stairs is not masked"
	walker.Move(A, WEST)
	var/datum/storey_step/off = walker.storey_step_now()
	var/list/goes_on = view.sink_place(walker, off, B, 0, "hole", 45, 0.625, NONE)
	if(abs(goes_on[1] - stands[1]) > 0.1 || abs(goes_on[2] - stands[2]) > 0.1)
		faults += "the last step begins at [json_encode(goes_on)], not where the one before ended"
	if(length(view.sink_picture(I, walker)) != 3 || view.shaft_of(walker) != B)
		faults += "somebody who comes off the stairs is not masked by their hole"
	off.started -= off.time
	view.sink_picture(I, walker)
	if(length(I.filters) || (I.appearance_flags & KEEP_TOGETHER))
		faults += "the mask stays when they are down"

	// Seen from below there is no ceiling: they fade in on the way down, and out on the way up.
	if(view.rise_fades(walker, down))
		faults += "somebody who goes down fades for a view from over the ground"
	viewer.set_storey(-1)
	if(view.rise_fades(walker, down) != 1 || view.rise_fades(walker, off))
		faults += "somebody who comes down doesn't fade in for a view from below, on the first step only"
	down.started = world.time
	if(view.rise_alpha(down, 1) || view.rise_alpha(down, -1) != 255)
		faults += "a fade doesn't begin at the first moment"
	down.started = world.time - down.time * 0.75
	if(view.rise_alpha(down, 1) != 255 || abs(view.rise_alpha(down, -1) - 127.5) > 1)
		faults += "a fade is not over halfway on the way in, or not under way on the way out"
	walker.Move(B, EAST)
	walker.Move(top, EAST)
	var/datum/storey_step/up = walker.storey_step_now()
	if(walker.storey || view.rise_fades(walker, up) != -1)
		faults += "somebody who goes up doesn't fade out for a view from below"
	if(view.fv_climb_order_ends(up, -1, 0, 0)[1] >= view.fv_climb_order_ends(up, 0, 0, 0)[1])
		faults += "somebody who comes up behind the stairs is drawn before them"
	free_view_straights = views
	C.free_view = null
	view.owner = null
	TEST_ASSERT(!length(faults), jointext(faults, "; "))

/// Tilted views draw a step from one tile to the next as long as it takes, and the way up or down stairs with it.
/datum/unit_test/storey_steps

/datum/unit_test/storey_steps/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	allocate(/obj/structure/storey/dug, A, -1)
	allocate(/obj/structure/storey/dug, B, -1)
	var/obj/structure/storey/stairs/S = allocate(/obj/structure/storey/stairs, B, 0, -1)
	S.setDir(EAST)
	TEST_ASSERT_EQUAL(storey_stand_height(B, -1), -TILT_STOREY / 2, "half a storey up in the middle of the stairs")
	TEST_ASSERT_EQUAL(storey_stand_height(B, -1, EAST), 0, "a whole one at their top")
	TEST_ASSERT_EQUAL(storey_stand_height(B, -1, WEST), -TILT_STOREY, "none at their foot")

	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, A)
	var/obj/structure/closet/crate/crate = allocate(/obj/structure/closet/crate, A)
	walker.set_storey(-1)
	crate.set_storey(-1)
	crate.set_density(FALSE)
	TEST_ASSERT(walker.Move(B, EAST), "stepped onto the stairs")
	TEST_ASSERT(!walker.storey_step && !walker.straight_slide, "nothing is noted while nobody's view is tilted")
	TEST_ASSERT(walker.Move(A, WEST), "stepped off them")

	var/list/views = free_view_straights
	free_view_straights = list()
	walker.set_glide_size(8)
	walker.Move(B, EAST)
	var/datum/storey_step/up = walker.storey_step_now()
	crate.Move(B, EAST)
	var/datum/storey_step/crate_up = crate.storey_step_now()
	walker.Move(C, EAST)
	var/datum/storey_step/top = walker.storey_step_now()
	walker.Move(B, WEST)
	var/datum/storey_step/down = walker.storey_step_now()
	walker.Move(A, WEST)
	var/datum/storey_step/off = walker.storey_step_now()
	var/seen_off = storey_coming_off(walker, 0) && walker.invisibility < STOREY_INVISIBILITY
	off.started -= off.time
	walker.storey_off_seen()
	var/seen_below = storey_coming_off(walker, 0) || walker.invisibility < STOREY_INVISIBILITY
	off.started += off.time
	allocate(/obj/structure/storey/dug, get_step(A, NORTH), -1)
	walker.Move(get_step(A, NORTH), NORTH)
	var/list/slide = walker.straight_slide
	var/left = walker.storey_step
	// Put on the next tile, as a camera or somebody who is pushed is, it glides as well.
	walker.forceMove(A)
	var/list/put = walker.straight_slide
	walker.forceMove(B)
	walker.forceMove(C)
	walker.set_storey(0)
	var/datum/storey_step/put_up = walker.storey_step_now()
	walker.forceMove(locate(A.x + 4, A.y, A.z))
	var/away = walker.straight_slide || walker.storey_step
	free_view_straights = views

	TEST_ASSERT(up && top && down && off, "every step on the stairs is noted")
	TEST_ASSERT_EQUAL(up.time, 4 * world.tick_lag, "a step takes as long as its glide")
	TEST_ASSERT_EQUAL(up.east, -world.icon_size, "it begins a tile to the west")
	TEST_ASSERT_EQUAL(up.height_left(), -TILT_STOREY / 2, "and as high as the ground")
	TEST_ASSERT_EQUAL(up.height_left(up.time / 2), -TILT_STOREY / 2, "level as far as the stairs")
	TEST_ASSERT_EQUAL(up.height_left(up.time), 0, "and ends where the body stands")
	TEST_ASSERT_EQUAL(top.height_left(), -TILT_STOREY / 2, "from the middle of the stairs to their top")
	TEST_ASSERT_EQUAL(top.height_left(top.time / 2), 0, "which ends at the edge of the floor")
	TEST_ASSERT_EQUAL(down.height_left(), TILT_STOREY / 2, "and down again")
	TEST_ASSERT_EQUAL(down.to_storey, -1, "to the storey of their foot")
	TEST_ASSERT_EQUAL(off.height_left(off.time / 2), 0, "level from there on")
	TEST_ASSERT(!up.off && top.off == S && !down.off && off.off == S, "a step off the stairs knows them")
	TEST_ASSERT(seen_off, "whoever comes off the stairs at their foot is still seen from the surface")
	TEST_ASSERT(!seen_below, "until they are all the way down")
	TEST_ASSERT(crate_up && crate_up.first == up.first && crate_up.bend == up.bend, "a crate goes up as a person does")
	TEST_ASSERT(!left, "a step on level ground is no climb")
	TEST_ASSERT(put && put[1] == 0 && put[2] == world.icon_size, "whoever is put on the next tile slides there")
	TEST_ASSERT(put_up?.from_storey == -1 && put_up.to_storey == 0 && put_up.east == -world.icon_size && put_up.height_left() == -TILT_STOREY / 2, "and goes up or down when they come to another storey with it")
	TEST_ASSERT(!away, "but nobody slides over a longer way")
	TEST_ASSERT(slide && slide[1] == 0 && slide[2] == -world.icon_size, "it slides over the ground")
