/// Food decay: raw food rots on the floor, keeps longer in a crate, cooked food keeps
/// longer than raw, seeds never rot, and eating rotten food upsets a dwarf.
/datum/unit_test/fortress_food_decay

/datum/unit_test/fortress_food_decay/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/saved_surface = GLOB.surface_z
	GLOB.surface_z = base.z + 1 // keep winter's frost off the test floor

	var/obj/item/food/meat/meat = allocate(/obj/item/food/meat, base)
	TEST_ASSERT(meat in GLOB.perishable_food, "Raw meat can rot")
	var/obj/item/food/dish/dish = allocate(/obj/item/food/dish, base)
	TEST_ASSERT(dish.freshness > meat.freshness, "Cooked food keeps longer than raw")
	var/obj/item/growable/seeds/seeds = allocate(/obj/item/growable/seeds, base)
	TEST_ASSERT(isnull(seeds.freshness), "Seeds never rot")

	var/obj/structure/closet/crate/crate = allocate(/obj/structure/closet/crate, base)
	var/obj/item/food/meat/stored = allocate(/obj/item/food/meat, base)
	stored.forceMove(crate)
	TEST_ASSERT(stored.spoil_rate() < meat.spoil_rate(), "Food in a crate rots slower")

	var/fresh = meat.freshness
	meat.age_food(fresh - 1)
	TEST_ASSERT(!meat.rotten, "Food is fine until its time is up")
	stored.age_food(fresh - 1)
	TEST_ASSERT(stored.freshness > 1, "The same time takes less off stored food")
	TEST_ASSERT(meat.age_food(2), "Food rots when its time is up")
	TEST_ASSERT(meat.rotten && findtext(meat.name, "rotten"), "Rotten food looks it")
	TEST_ASSERT(!(meat in GLOB.perishable_food), "Rotten food stops ageing")

	var/mob/living/carbon/human/eater = allocate(/mob/living/carbon/human, base)
	eater.set_species(/datum/species/dwarf)
	SEND_SIGNAL(meat, COMSIG_FOOD_EATEN, eater, eater, 1, 1)
	var/datum/component/mood/mood = eater.GetComponent(/datum/component/mood)
	TEST_ASSERT(!mood || mood.mood_events["ate_rotten"], "Eating rotten food upsets a dwarf")

	GLOB.surface_z = saved_surface
