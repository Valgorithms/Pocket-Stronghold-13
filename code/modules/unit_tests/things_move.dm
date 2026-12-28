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
	has_states('dwarfs/icons/structures/drawbridge.dmi', list("lowered", "landing", "lowered_under", "landing_under", "folded"))
	has_states('dwarfs/icons/structures/drawbridge_raised.dmi', list("raised"))
	has_states('dwarfs/icons/structures/drawbridge_faces.dmi', list("lowered", "landing", "lowered_under", "landing_under", "edge"))
	has_states('dwarfs/icons/effects/motion.dmi', list("leaves_apple", "leaves_pine", "leaves_towercap", "fall_dust", "fire_breath"))
	has_states('dwarfs/icons/effects/handed.dmi', list("purse", "letter"))
	has_states('dwarfs/icons/effects/pouring.dmi', list("pour", "pour_grain", "slosh", "slosh_grain"))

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

/// The caravan's wagon rolls behind its goats and is gone when it has left, and goods that are seen on
/// their way end up looking as they did.
/datum/unit_test/wagon_rolls

/datum/unit_test/wagon_rolls/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/obj/item/ingot/bar = allocate(/obj/item/ingot, base)
	bar.pixel_x = 3
	var/shown = bar.alpha
	bar.come_from(32, 8, 2, 4, 1, 0.5)
	TEST_ASSERT_EQUAL(bar.pixel_x, 3, "Goods on their way should come to lie where they were put")
	TEST_ASSERT_EQUAL(bar.alpha, shown, "Goods on their way should come into sight")
	TEST_ASSERT_EQUAL(bar.transform.a, 1, "And lie there as large as they are")
	bar.go_to(get_step(base, EAST))
	TEST_ASSERT(locate(/obj/effect/temp_visual/carried_off) in base, "Goods given away should be seen going")

	var/turf/start = locate(base.x + 2, base.y + 2, base.z)
	var/obj/structure/caravan_wagon/wagon = allocate(/obj/structure/caravan_wagon, start)
	TEST_ASSERT_EQUAL(length(wagon.road(start, WEST)), 2, "The road should end at the wall")
	wagon.harness(WEST)
	TEST_ASSERT_EQUAL(length(wagon.goats), 2, "Two goats should pull the wagon")
	TEST_ASSERT(wagon.roll_on(WEST), "The wagon should roll over free ground")
	var/obj/effect/draft_goat/goat = wagon.goats[1]
	TEST_ASSERT_EQUAL(wagon.x, base.x + 1, "The wagon should be a tile on")
	TEST_ASSERT_EQUAL(goat.x, base.x, "The goats should go ahead of it")
	wagon.setDir(EAST)
	wagon.leave()
	TEST_ASSERT(!wagon.density, "A wagon on its way off should be in nobody's way")
	sleep(10)
	TEST_ASSERT(QDELETED(wagon) && QDELETED(goat), "The wagon and its goats should be gone when it has left")

/// Coins and goods are seen passing between two people, a bucket is seen running out, and a field shows that it was
/// harvested until it is sown again.
/datum/unit_test/goods_change_hands

/datum/unit_test/goods_change_hands/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/next = get_step(base, EAST)
	var/mob/living/carbon/human/buyer = allocate(/mob/living/carbon/human, base)
	var/mob/living/carbon/human/seller = allocate(/mob/living/carbon/human, next)
	var/obj/item/ingot/bar = allocate(/obj/item/ingot, next)
	TEST_ASSERT(buyer.limb_trade(seller, handed_look("purse"), bar), "Two people trade")
	var/obj/effect/temp_visual/carried_off/purse = locate() in base
	TEST_ASSERT_EQUAL(purse?.icon_state, "purse", "The purse should go from the buyer")
	TEST_ASSERT_EQUAL(purse.alpha, 0, "And be out of sight once it is there")
	TEST_ASSERT_EQUAL(purse.transform.a, 1, "A purse is drawn small already")
	var/obj/effect/temp_visual/carried_off/ware = locate() in next
	TEST_ASSERT_EQUAL(ware?.icon_state, bar.icon_state, "What is bought should come from the seller")
	TEST_ASSERT_EQUAL(ware.plane, GAME_PLANE, "In the world, also when it was in a hand")
	TEST_ASSERT(ware.transform.a < 1, "And be no larger than it is in a hand")
	TEST_ASSERT(!buyer.limb_trade(buyer, bar), "Nobody trades with themselves")
	bar.set_storey(-1)
	var/obj/effect/temp_visual/carried_off/below = show_passed(handed_look("purse"), bar, buyer)
	TEST_ASSERT_EQUAL(below?.invisibility, STOREY_INVISIBILITY, "What changes hands under the surface isn't seen from it")

	// Water into a pot, grain into the brewery.
	var/obj/item/reagent_containers/glass/bucket/bucket = allocate(/obj/item/reagent_containers/glass/bucket, base)
	var/obj/item/reagent_containers/glass/cooking_pot/pot = allocate(/obj/item/reagent_containers/glass/cooking_pot, next)
	TEST_ASSERT(isnull(pot.show_pouring(bucket, buyer)), "Nothing should run out of an empty bucket")
	bucket.reagents.add_reagent(/datum/reagent/water, 10)
	var/obj/effect/temp_visual/pouring/stream = pot.show_pouring(bucket, buyer)
	TEST_ASSERT_EQUAL(stream?.icon_state, "pour", "Water should run into a pot")
	TEST_ASSERT_EQUAL(stream.dir, WEST, "From the side of whoever pours it")
	TEST_ASSERT_EQUAL(stream.loc, next, "On the tile of the pot")
	bucket.reagents.clear_reagents()
	bucket.reagents.add_reagent(/datum/reagent/grain/barley, 10)
	var/obj/structure/brewery/l/brewery = allocate(/obj/structure/brewery/l, next)
	stream = brewery.show_pouring(bucket, buyer)
	TEST_ASSERT_EQUAL(stream?.icon_state, "slosh_grain", "Grain should go up over the rim of the brewery")
	TEST_ASSERT(isnull(brewery.show_pouring(bucket, allocate(/mob/living/carbon/human, locate(base.x + 4, base.y, base.z)))), "Nobody pours from afar")

	// A cut field, and a bush picked bare.
	for(var/path in subtypesof(/obj/structure/plant/garden/crop) + /obj/structure/plant/garden/perennial/sweet_pod)
		var/obj/structure/plant/garden/plant = allocate(path, base)
		TEST_ASSERT(plant.cut_state(), "[path] should have a picture for when it is cut")
		qdel(plant)
	var/obj/structure/farm_plot/soil/plot = allocate(/obj/structure/farm_plot/soil, base)
	var/obj/structure/plant/garden/crop/barley/crop = allocate(/obj/structure/plant/garden/crop/barley, base)
	crop.leave_stubble()
	var/obj/effect/temp_visual/cut_plant/stubble = locate() in base
	TEST_ASSERT_EQUAL(stubble?.icon_state, "barley-cut", "Barley should leave its stubble")
	plot.take_plant(crop)
	TEST_ASSERT(QDELETED(stubble), "Sowing should clear the stubble")
	var/obj/structure/plant/garden/perennial/sweet_pod/bush = allocate(/obj/structure/plant/garden/perennial/sweet_pod, next)
	bush.growthstage = bush.growthstages
	bush.stand_picked()
	bush.update_appearance()
	TEST_ASSERT_EQUAL(bush.icon_state, "sweet_pod-cut", "A bush should stand picked bare")
	bush.sprout_again()
	TEST_ASSERT_EQUAL(bush.icon_state, "sweet_pod-[bush.growthstages]", "And grow its leaves again")

/// A smith steps up to the anvil, whichever side of it they stand on.
/datum/unit_test/smith_steps_up

/datum/unit_test/smith_steps_up/Run()
	var/list/east = limb_act_moves("forge", EAST, FALSE)
	var/list/west = limb_act_moves("forge", WEST, FALSE)
	TEST_ASSERT(length(east) && length(west), "A smith's blow should be a movement")
	var/list/one = east[2][3]
	var/list/other = west[2][3]
	TEST_ASSERT(one["x"] > 0, "A smith facing east should lean in to the east")
	TEST_ASSERT_EQUAL(other["x"], -one["x"], "A smith facing west should lean in to the west")

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/smith = allocate(/mob/living/carbon/human/species/dwarf, base)
	var/obj/structure/anvil/anvil = allocate(/obj/structure/anvil, get_step(base, EAST))
	anvil.current_ingot = allocate(/obj/item/ingot, anvil)
	anvil.miss(smith)
	sleep(4) // the hammer has to come down first
	TEST_ASSERT(!(locate(/obj/effect/temp_visual/anvil_sparks) in get_turf(anvil)), "A bad blow should throw no embers")
	anvil.hit(smith)
	TEST_ASSERT_EQUAL(smith.dir, EAST, "A smith should face the anvil")
	sleep(4)
	TEST_ASSERT(locate(/obj/effect/temp_visual/anvil_sparks) in get_turf(anvil), "Embers should fly off a good blow")

/// What is walked through gives way, fires smoke, and dust flies where rock breaks.
/datum/unit_test/things_give_way

/obj/structure/unit_test_reed
	icon = 'dwarfs/icons/farming/decoration.dmi'
	icon_state = "flower1"
	anchored = TRUE
	gives_way = TRUE
	var/bent = 0

/obj/structure/unit_test_reed/brushed(mob/living/by)
	bent++

/datum/unit_test/things_give_way/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/next = get_step(base, EAST)
	has_dust("build_dust")
	has_dust("dig_dust")
	storey_dig_rock(base, -1)
	var/obj/effect/temp_visual/motion/puff/puff = locate() in base
	TEST_ASSERT(puff && puff.storey == -1, "Rock that breaks should raise dust on its own storey")

	var/obj/structure/unit_test_reed/reed = allocate(/obj/structure/unit_test_reed, next)
	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human/species/dwarf, base)
	walker.forceMove(next)
	TEST_ASSERT_EQUAL(reed.bent, 1, "A reed should bend for whoever walks through it")
	walker.forceMove(base)
	TEST_ASSERT_EQUAL(reed.bent, 1, "Leaving it shouldn't bend it")
	reed.set_storey(1)
	walker.forceMove(next)
	TEST_ASSERT_EQUAL(reed.bent, 1, "Somebody a storey below shouldn't touch it")
	reed.set_storey(0)
	walker.forceMove(base)
	walker.movement_type |= FLYING
	walker.forceMove(next)
	TEST_ASSERT_EQUAL(reed.bent, 1, "Somebody flying over it shouldn't touch it")
	var/obj/structure/spider/stickyweb/web = allocate(/obj/structure/spider/stickyweb, base)
	var/obj/structure/plant/decor/flower/flower = allocate(/obj/structure/plant/decor/flower, base)
	TEST_ASSERT(web.gives_way && flower.gives_way, "Webs and flowers should give way")

	var/obj/structure/campfire/fire = allocate(/obj/structure/campfire, base)
	TEST_ASSERT(!fire.particles, "A fire that never burned shouldn't smoke")
	fire.fuel = 10
	fire.set_burning(TRUE)
	TEST_ASSERT(fire.particles?.spawning > 0, "A burning fire should smoke")
	fire.set_burning(FALSE)
	TEST_ASSERT_EQUAL(fire.particles.spawning, 0, "A fire that is out should stop smoking")
	var/obj/structure/stove/stove = allocate(/obj/structure/stove, base)
	stove.working = TRUE
	stove.update_appearance()
	TEST_ASSERT(stove.particles?.spawning > 0, "A lit stove should smoke")

/datum/unit_test/things_give_way/proc/has_dust(state)
	TEST_ASSERT(state in icon_states('dwarfs/icons/effects/motion.dmi'), "motion.dmi has no [state]")
