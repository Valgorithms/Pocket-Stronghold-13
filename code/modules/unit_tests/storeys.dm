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
