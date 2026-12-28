/// A blueprint looks at its place again when it is finished: a wall, a forge or a brewery never goes up
/// around somebody or a crate, on the surface or off it, and keeps its materials until there is room.
/datum/unit_test/blueprint_room

/datum/unit_test/blueprint_room/proc/hammer_it(obj/structure/blueprint/plan, obj/item/hammer, mob/living/carbon/human/builder)
	plan.build_time = 0
	plan.attackby(hammer, builder)
	return QDELETED(plan)

/datum/unit_test/blueprint_room/proc/wall_plan(turf/T, storey, mob/living/carbon/human/builder)
	var/obj/structure/blueprint/wall/plan = allocate(/obj/structure/blueprint/wall, T)
	plan.set_storey(storey)
	var/obj/item/stack/sheet/stone/stone = allocate(/obj/item/stack/sheet/stone, builder.loc, 4)
	plan.add_material(builder, stone)
	TEST_ASSERT(plan.can_build(builder), "the wall has its stone")
	return plan

/datum/unit_test/blueprint_room/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/spot = locate(base.x + 1, base.y + 1, base.z)
	var/turf/away = locate(base.x + 4, base.y + 4, base.z)
	var/floor_type = spot.type
	var/mob/living/carbon/human/builder = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	var/mob/living/carbon/human/bystander = allocate(/mob/living/carbon/human, away)
	var/obj/structure/closet/crate/wooden/crate = allocate(/obj/structure/closet/crate/wooden, away)
	var/obj/item/builder_hammer/hammer = allocate(/obj/item/builder_hammer, builder.loc)
	builder.put_in_hands(hammer)

	var/list/made = list(storey_place_cell(spot, -1), storey_place_cell(builder.loc, -1), storey_place_cell(away, -1))
	for(var/storey in list(0, -1))
		builder.set_storey(storey)
		bystander.set_storey(storey)
		crate.set_storey(storey)
		var/obj/structure/blueprint/wall/plan = wall_plan(spot, storey, builder)
		var/stone = plan.get_amount(plan.contents[1].type)

		TEST_ASSERT(!plan.in_the_way(), "the place is free (storey [storey])")
		bystander.forceMove(spot)
		TEST_ASSERT_EQUAL(plan.in_the_way(), bystander, "somebody standing there is in the way (storey [storey])")
		TEST_ASSERT(!hammer_it(plan, hammer, builder), "no wall around somebody standing there (storey [storey])")
		bystander.set_resting(TRUE, TRUE)
		bystander.set_density(FALSE)
		TEST_ASSERT_EQUAL(plan.in_the_way(), bystander, "somebody lying there is in the way (storey [storey])")
		TEST_ASSERT(!hammer_it(plan, hammer, builder), "no wall around somebody lying there (storey [storey])")
		bystander.set_resting(FALSE, TRUE)
		bystander.set_density(TRUE)
		bystander.forceMove(away)

		crate.forceMove(spot)
		TEST_ASSERT_EQUAL(plan.in_the_way(), crate, "a crate is in the way (storey [storey])")
		TEST_ASSERT(!hammer_it(plan, hammer, builder), "no wall around a crate (storey [storey])")
		TEST_ASSERT_EQUAL(plan.get_amount(plan.contents[1].type), stone, "the blueprint keeps its materials")
		// What stands on another storey of the tile is not in the way.
		crate.set_storey(storey ? 0 : -1)
		TEST_ASSERT(hammer_it(plan, hammer, builder), "the wall goes up once there is room (storey [storey])")
		TEST_ASSERT(storey ? !!storey_wall_at(spot, storey) : spot.density, "a wall stands there (storey [storey])")
		crate.forceMove(away)
		if(storey)
			qdel(storey_wall_at(spot, storey))
		else
			TEST_ASSERT(storey_floor_at(spot, -1), "the cave under a new surface wall is still there")
			spot = spot.ChangeTurf(floor_type)
			TEST_ASSERT(storey_floor_at(spot, -1), "and still there once the wall is gone")

	builder.set_storey(0)
	bystander.set_storey(0)
	crate.set_storey(0)

	// Both tiles of a wide thing count, and somebody who walks in while the hammer falls.
	var/obj/structure/blueprint/large/brewery/wide = allocate(/obj/structure/blueprint/large/brewery, spot)
	wide.reqs = list()
	crate.forceMove(get_step(spot, EAST))
	TEST_ASSERT_EQUAL(wide.in_the_way(), crate, "a crate on the second tile is in the way")
	crate.forceMove(away)
	wide.build_time = 1 SECONDS
	addtimer(CALLBACK(bystander, TYPE_PROC_REF(/atom/movable, forceMove), spot), 0.3 SECONDS)
	wide.attackby(hammer, builder)
	TEST_ASSERT_EQUAL(bystander.loc, spot, "somebody walked in")
	TEST_ASSERT(!QDELETED(wide) && !(locate(/obj/structure/brewery) in spot), "no brewery on top of them")
	bystander.forceMove(away)
	qdel(wide)

	// People may stand where a floor or a chair goes, and a dwarf the AI runs steps off its own place.
	bystander.forceMove(spot)
	var/obj/structure/blueprint/wood_chair/chair = allocate(/obj/structure/blueprint/wood_chair, spot)
	TEST_ASSERT(!chair.in_the_way(), "a chair can be built where somebody stands")
	var/obj/structure/blueprint/floor/tiles/tiles = allocate(/obj/structure/blueprint/floor/tiles, spot)
	TEST_ASSERT(!tiles.in_the_way(), "a floor can be laid under somebody")
	qdel(chair)
	qdel(tiles)
	bystander.forceMove(away)
	builder.forceMove(spot)
	var/obj/structure/blueprint/wall/own = wall_plan(spot, 0, builder)
	TEST_ASSERT(!hammer_it(own, hammer, builder), "nobody walls themselves in")
	TEST_ASSERT(dwarf_ai_step_off(builder, own), "there is room beside it")
	TEST_ASSERT(builder.loc != spot && get_dist(builder, spot) == 1, "the builder stands beside the place")
	TEST_ASSERT(hammer_it(own, hammer, builder), "the wall goes up")

	for(var/obj/structure/storey/P as anything in made)
		if(!QDELETED(P))
			qdel(P)
