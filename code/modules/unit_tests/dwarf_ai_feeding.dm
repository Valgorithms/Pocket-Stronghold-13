/// An unplayed dwarf that sees another one starving or parched brings it food or drink, and looks
/// after whoever lies in a hospital bed as soon as they are hungry.
/datum/unit_test/dwarf_ai_feeding
	var/list/made = list()
	var/datum/fortress_state/old_fort
	var/turf/watered
	var/watered_type

/datum/unit_test/dwarf_ai_feeding/proc/spot(x, y)
	return locate(run_loc_floor_bottom_left.x + x, run_loc_floor_bottom_left.y + y, run_loc_floor_bottom_left.z)

/datum/unit_test/dwarf_ai_feeding/proc/make_dwarf(name, x, y)
	var/turf/T = spot(x, y)
	var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = name, "profession" = "Cook"), T)
	made += H
	dwarf_ai_take(H)
	H.ai_controller.set_ai_status(AI_STATUS_OFF)
	H.drop_all_held_items()
	for(var/obj/item/I in T)
		qdel(I) // what it came with
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		qdel(I)
	H.cached_multiplicative_actions_slowdown = 0.1
	content(H)
	return H

/datum/unit_test/dwarf_ai_feeding/proc/content(mob/living/carbon/human/H)
	H.set_nutrition(NUTRITION_LEVEL_FULL)
	H.set_hydration(HYDRATION_LEVEL_HYDRATED)
	var/obj/item/organ/stomach/belly = H.getorganslot(ORGAN_SLOT_STOMACH)
	belly.reagents.clear_reagents()
	H.feeder_until = 0

/// Has H choose again, and returns TRUE when it chose behavior on target.
/datum/unit_test/dwarf_ai_feeding/proc/chooses(mob/living/carbon/human/H, behavior, atom/target)
	var/datum/ai_controller/dwarf/controller = H.ai_controller
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	controller.blackboard["dwarf_feed_next"] = 0
	. = dwarf_ai_feed_others(H, controller) && (locate(behavior) in controller.current_behaviors) && controller.blackboard["dwarf_target"] == target

/datum/unit_test/dwarf_ai_feeding/Run()
	SSfortress.can_fire = FALSE
	old_fort = GLOB.fortress
	GLOB.fortress = new /datum/fortress_state
	var/mob/living/carbon/human/helper = make_dwarf("Urist Kindhand", 0, 0)
	var/mob/living/carbon/human/friend = make_dwarf("Urist Hollow", 2, 0)
	var/datum/ai_controller/dwarf/controller = helper.ai_controller
	var/fetch = /datum/ai_behavior/dwarf_need/fetch_tool
	var/feed = /datum/ai_behavior/dwarf_need/feed_other
	var/fill = /datum/ai_behavior/dwarf_need/fill_vessel

	var/obj/item/food/sausage/sausage = allocate(/obj/item/food/sausage, spot(0, 2))
	TEST_ASSERT(!dwarf_ai_feed_others(helper, controller), "nobody is fed who needs nothing")
	friend.set_nutrition(NUTRITION_LEVEL_HUNGRY - 10)
	TEST_ASSERT(!chooses(helper, fetch, sausage), "somebody hungry looks for food by themselves")
	friend.set_nutrition(NUTRITION_LEVEL_STARVING - 10)
	TEST_ASSERT(chooses(helper, fetch, sausage), "for somebody starving, food is fetched")
	TEST_ASSERT(dwarf_ai_waits_for_food(friend), "who waits for it")
	var/mob/living/carbon/human/other = make_dwarf("Urist Second", 1, 2)
	TEST_ASSERT(!chooses(other, fetch, sausage), "one helper is enough")
	other.forceMove(spot(4, 4))
	helper.put_in_active_hand(sausage)
	TEST_ASSERT(chooses(helper, feed, friend), "then it is brought")
	helper.forceMove(spot(1, 0))
	var/before = friend.get_fullness()
	TEST_ASSERT(dwarf_ai_run_feeding(helper, controller, friend, sausage, "food"), "and eaten")
	TEST_ASSERT(friend.get_fullness() > before, "which fills the stomach")
	QDEL_NULL(sausage)
	helper.drop_all_held_items()
	content(friend)

	// Drink from a cup, and water in a bucket.
	friend.set_hydration(HYDRATION_LEVEL_DEHYDRATED - 10)
	TEST_ASSERT(!chooses(helper, fetch, null), "without a drink there is nothing to bring")
	var/obj/item/reagent_containers/glass/cup/wooden/cup = allocate(/obj/item/reagent_containers/glass/cup/wooden, spot(0, 2))
	cup.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer, 40)
	TEST_ASSERT(chooses(helper, fetch, cup), "a full cup is fetched")
	helper.put_in_active_hand(cup)
	TEST_ASSERT(chooses(helper, feed, friend), "and brought")
	TEST_ASSERT(dwarf_ai_run_feeding(helper, controller, friend, cup, "drink"), "and drunk")
	TEST_ASSERT(friend.hydration >= HYDRATION_LEVEL_THIRSTY, "until the worst thirst is over, but it is at [friend.hydration]")
	QDEL_NULL(cup)
	content(friend)

	friend.set_hydration(HYDRATION_LEVEL_DEHYDRATED - 10)
	watered = spot(0, 3)
	watered_type = watered.type
	watered.ChangeTurf(/turf/open/water)
	allocate(/obj/structure/embark_wagon, spot(4, 3)) // water near home is known, also in the dark
	GLOB.fortress.home_water_until = 0
	TEST_ASSERT(!chooses(helper, fill, watered), "water can't be carried in bare hands")
	var/obj/item/reagent_containers/glass/bucket/bucket = allocate(/obj/item/reagent_containers/glass/bucket, spot(0, 1))
	TEST_ASSERT(chooses(helper, fetch, bucket), "an empty bucket is fetched")
	helper.put_in_active_hand(bucket)
	helper.forceMove(spot(0, 2))
	TEST_ASSERT(chooses(helper, fill, watered), "and filled")
	var/datum/ai_behavior/dwarf_need/fill_vessel/filling = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/fill_vessel)
	TEST_ASSERT(filling.use(helper, controller, watered) && bucket.reagents.has_reagent(/datum/reagent/water), "with water")
	TEST_ASSERT(chooses(helper, feed, friend), "and brought")
	helper.forceMove(spot(1, 0))
	TEST_ASSERT(dwarf_ai_run_feeding(helper, controller, friend, bucket, "drink"), "and drunk")
	TEST_ASSERT(friend.hydration >= HYDRATION_LEVEL_THIRSTY, "water helps as well")
	content(friend)

	// Behind a wall nobody sees them, unless they lie in the hospital, where being hungry is enough.
	sausage = allocate(/obj/item/food/sausage, spot(1, 0))
	helper.drop_all_held_items()
	friend.set_nutrition(NUTRITION_LEVEL_HUNGRY - 10)
	var/obj/structure/bed/hospital/bed = allocate(/obj/structure/bed/hospital, spot(2, 0))
	bed.buckle_mob(friend, force = TRUE, check_loc = FALSE)
	TEST_ASSERT_EQUAL(bed.patient(), friend, "the friend lies in a hospital bed")
	TEST_ASSERT(chooses(helper, fetch, sausage), "a patient is fed when hungry")
	friend.feeder_until = 0
	friend.asleep_since = world.time
	TEST_ASSERT(!chooses(helper, fetch, sausage), "but not woken for it")
	friend.asleep_since = 0
	bed.unbuckle_mob(friend, TRUE)
	friend.set_nutrition(NUTRITION_LEVEL_STARVING - 10)
	var/turf/between = spot(1, 0)
	between.set_opacity(TRUE)
	helper.forceMove(spot(0, 0))
	var/unseen = !chooses(helper, fetch, sausage)
	between.set_opacity(FALSE)
	TEST_ASSERT(unseen, "nobody helps whom they can't see")
	TEST_ASSERT(chooses(helper, fetch, sausage), "until they see them")

	// A child gets no beer.
	friend.set_nutrition(NUTRITION_LEVEL_FULL)
	helper.drop_all_held_items()
	cup = allocate(/obj/item/reagent_containers/glass/cup/wooden, spot(0, 0))
	cup.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer, 40)
	helper.put_in_active_hand(cup)
	TEST_ASSERT_EQUAL(dwarf_ai_carried_drink(helper, FALSE), cup, "a grown dwarf may have the beer")
	TEST_ASSERT(!dwarf_ai_carried_drink(helper, TRUE), "a child may not")
	QDEL_NULL(cup)
	bucket.forceMove(spot(4, 0))
	bucket.reagents.clear_reagents()

	// All of it by their own will: food and water for a patient.
	content(friend)
	friend.set_nutrition(NUTRITION_LEVEL_HUNGRY - 10)
	friend.set_hydration(HYDRATION_LEVEL_THIRSTY - 10)
	bed.buckle_mob(friend, force = TRUE, check_loc = FALSE)
	friend.adjustBruteLoss(30) // or it gets up
	sausage.forceMove(spot(0, 1))
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	controller.blackboard["dwarf_feed_next"] = 0
	controller.set_ai_status(AI_STATUS_ON)
	var/give_up = world.time + 60 SECONDS
	while(world.time < give_up && (friend.hydration < HYDRATION_LEVEL_THIRSTY || friend.get_fullness() < NUTRITION_LEVEL_HUNGRY))
		sleep(5)
	controller.set_ai_status(AI_STATUS_OFF)
	controller.CancelActions()
	while(world.time < give_up && (LAZYLEN(helper.do_afters) || LAZYLEN(friend.do_afters)))
		sleep(1) // let the last mouthful end before the clean-up
	bed.unbuckle_mob(friend, TRUE)
	TEST_ASSERT(friend.hydration >= HYDRATION_LEVEL_THIRSTY, "a patient is given water, but is still at [friend.hydration]")
	TEST_ASSERT(friend.get_fullness() >= NUTRITION_LEVEL_HUNGRY, "and food, but is still at [friend.get_fullness()]")

/datum/unit_test/dwarf_ai_feeding/Destroy()
	QDEL_LIST(made)
	watered?.ChangeTurf(watered_type)
	if(old_fort)
		QDEL_NULL(GLOB.fortress)
		GLOB.fortress = old_fort
	SSfortress.can_fire = TRUE
	return ..()
