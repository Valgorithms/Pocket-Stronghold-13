/// Minecarts: track joins and bends, a pushed cart rolls along it to a stop, and a
/// dumping stop tips the load out ahead.
/datum/unit_test/fortress_minecarts

/datum/unit_test/fortress_minecarts/Run()
	var/turf/base = run_loc_floor_bottom_left
	// An L: three tiles east, then two north, ending in a dumping stop.
	var/list/track = list()
	for(var/dx in 0 to 2)
		track += allocate(/obj/structure/minecart_track, locate(base.x + dx, base.y, base.z))
	track += allocate(/obj/structure/minecart_track, locate(base.x + 2, base.y + 1, base.z))
	var/obj/structure/minecart_track/stop/dump/dump_stop = allocate(/obj/structure/minecart_track/stop/dump, locate(base.x + 2, base.y + 2, base.z))
	var/obj/structure/minecart_track/bend = track[3]
	TEST_ASSERT_EQUAL(bend.icon_state, "corner_nw", "The bend shows a corner")
	var/obj/structure/minecart_track/straight = track[2]
	TEST_ASSERT_EQUAL(straight.dir, EAST, "East-west track lies east-west")

	var/obj/structure/minecart/cart = allocate(/obj/structure/minecart, base)
	var/obj/item/ingot/bar = allocate(/obj/item/ingot, cart)
	TEST_ASSERT_EQUAL(length(cart.contents), 1, "The cart is loaded")
	var/steps = cart.roll_along(EAST, 0)
	TEST_ASSERT_EQUAL(steps, 4, "The cart rolls along the track and round the bend")
	TEST_ASSERT_EQUAL(get_turf(cart), get_turf(dump_stop), "It halts at the stop")
	TEST_ASSERT_EQUAL(bar.loc, locate(base.x + 2, base.y + 3, base.z), "The dumping stop tips the load out ahead")
	TEST_ASSERT(!length(cart.contents), "The cart is empty")

	TEST_ASSERT_EQUAL(cart.roll_along(SOUTH, 0), 4, "Pushed back, it rolls all the way to the end")
	TEST_ASSERT_EQUAL(get_turf(cart), base, "It stops where the track ends")
	qdel(bar)

	// A branch off the middle of the run, then one on its other side.
	var/obj/structure/minecart_track/middle = track[4]
	allocate(/obj/structure/minecart_track, locate(base.x + 3, base.y + 1, base.z))
	TEST_ASSERT_EQUAL(middle.icon_state, "tee_e", "A run with a branch to the east shows a junction")
	allocate(/obj/structure/minecart_track, locate(base.x + 1, base.y + 1, base.z))
	TEST_ASSERT_EQUAL(middle.icon_state, "cross", "Two runs that meet show a crossing")
	var/list/drawn = icon_states(middle.icon)
	for(var/picture in list("tee_n", "tee_s", "tee_e", "tee_w", "cross", "corner_ne", "corner_nw", "corner_se", "corner_sw"))
		TEST_ASSERT(picture in drawn, "The track picture [picture] is drawn")
