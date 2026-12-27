/// Things that work, burn or flow are drawn moving: every state the game plays exists, water and
/// magma show their part of a sheet, and a felled tree leaves its logs at once.
/datum/unit_test/things_move

/datum/unit_test/things_move/proc/has_states(file, list/states)
	var/list/there = icon_states(file)
	for(var/state in states)
		TEST_ASSERT(state in there, "[file] has no [state]")

/datum/unit_test/things_move/Run()
	has_states('dwarfs/icons/structures/gates.dmi', list("wooden_gate_opening", "wooden_gate_closing", "wooden_gate_l_opening", "stone_gate_opening", "stone_gate_closing", "stone_gate_l_opening"))
	has_states('dwarfs/icons/structures/mechanisms.dmi', list("lever_throwing", "lever_returning", "pressure_plate_press", "rock_drop_falling", "rock_drop_hauling"))
	has_states('dwarfs/icons/structures/crate.dmi', list("wooden_opening", "wooden_closing"))
	has_states('dwarfs/icons/structures/drawbridge.dmi', list("lowered", "raised", "raising", "lowering"))
	has_states('dwarfs/icons/effects/motion.dmi', list("leaves_apple", "leaves_pine", "leaves_towercap", "fall_dust"))

	var/turf/base = run_loc_floor_bottom_left
	var/turf/spot = locate(base.x + 2, base.y + 2, base.z)
	var/old_type = spot.type
	for(var/kind in list(/turf/open/water, /turf/open/lava))
		var/turf/pool = spot.ChangeTurf(kind)
		pool.set_smoothed_icon_state(255)
		TEST_ASSERT_EQUAL(pool.icon_state, "[pool.base_icon_state]-255-[pool.x % 4]-[pool.y % 4]", "[kind] in the open should show its part of the sheet")
		TEST_ASSERT(pool.icon_state in icon_states(pool.icon), "[pool.icon_state] should be drawn")
		pool.set_smoothed_icon_state(NORTH)
		TEST_ASSERT_EQUAL(pool.icon_state, "[pool.base_icon_state]-[NORTH]", "[kind] at a bank should show its shape")
	spot = spot.ChangeTurf(old_type)

	var/mob/living/carbon/human/feller = allocate(/mob/living/carbon/human, locate(spot.x - 1, spot.y, spot.z))
	var/obj/structure/plant/tree/pine/tree = allocate(/obj/structure/plant/tree/pine, spot)
	tree.set_growthstage(7)
	tree.shudder(4 SECONDS)
	tree.stand_still()
	var/list/given = tree.chop_tree(spot)
	var/large = 0
	for(var/obj/item/log/large/L in given)
		large++
	TEST_ASSERT_EQUAL(large, tree.large_log_amount[7], "A felled tree should give its logs at once")
	tree.show_fall(feller, given)
	var/obj/effect/temp_visual/falling_tree/picture = locate() in spot
	TEST_ASSERT(!isnull(picture), "A felled tree should be seen going over")
	TEST_ASSERT_EQUAL(picture.icon_state, tree.icon_state, "The falling tree should look like the one that was felled")
	for(var/obj/L as anything in given)
		TEST_ASSERT_EQUAL(L.alpha, 255, "Logs should be in sight once the tree is down")
		qdel(L)
	qdel(picture)
