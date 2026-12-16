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

	miner.set_storey(0)
	TEST_ASSERT_EQUAL(miner.invisibility, base, "back on the surface is seen again")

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

	for(var/obj/structure/storey/P as anything in made)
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
	qdel(D)
