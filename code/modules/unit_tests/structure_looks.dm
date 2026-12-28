/// Nothing players meet draws the /obj/structure stand-in picture, a grey table with a smiling face.
/datum/unit_test/structure_looks

/datum/unit_test/structure_looks/Run()
	var/obj/structure/plain = /obj/structure
	var/stand_in = initial(plain.icon)

	// Bases that are never placed themselves, and ladders, which have no sprite and which nothing places.
	var/list/without_look = list(
		/obj/structure,
		/obj/structure/crafter,
		/obj/structure/fence,
		/obj/structure/musician,
		/obj/structure/showpiece,
		/obj/structure/storey,
		/obj/structure/storey/ladder,
	) + typesof(/obj/structure/ladder)
	for(var/obj/structure/type as anything in typesof(/obj/structure) - without_look)
		TEST_ASSERT(initial(type.icon) != stand_in, "[type] has a look of its own")

	// The landing laid at the top of stairs built up from the surface.
	var/turf/foot = run_loc_floor_bottom_left
	var/turf/top = get_step(foot, EAST)
	var/obj/structure/storey/stairs/S = storey_build_stairs(foot, 0, EAST)
	var/obj/structure/storey/floor/landing = storey_piece_at(top, 1, /obj/structure/storey/floor)
	TEST_ASSERT(S && landing, "stairs built with a landing")
	TEST_ASSERT_EQUAL(landing.icon, /turf/open/floor/rock::icon, "the landing is drawn from the floor sheet")
	TEST_ASSERT_EQUAL(landing.icon_state, /turf/open/floor/rock::icon_state, "the landing is bare rock")

	// One saved without a look, as landings were, comes back with it.
	var/list/record = SSworld_save.save_atom(landing)
	qdel(landing)
	landing = SSworld_save.load_atom(record, top)
	TEST_ASSERT(landing.icon != stand_in, "a loaded landing is not drawn as the stand-in")
	qdel(landing)
	qdel(S)
