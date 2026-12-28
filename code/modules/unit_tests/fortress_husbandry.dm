/// Animal husbandry: pastures keep and feed animals, tame animals follow a dwarf,
/// fertile eggs hatch only on the ground.
/datum/unit_test/fortress_husbandry

/datum/unit_test/fortress_husbandry/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/old_piles = fort.stockpiles
	fort.stockpiles = list()
	var/turf/base = run_loc_floor_bottom_left

	var/result = fort.add_stockpile("Meadow", FORTRESS_PASTURE, base.x, base.y, base.z, 2, 2)
	TEST_ASSERT(istype(result, /datum/stockpile), "A pasture is marked out")
	var/datum/stockpile/meadow = result
	TEST_ASSERT_EQUAL(meadow.kind, FORTRESS_PASTURE, "It keeps the pasture kind")
	TEST_ASSERT_EQUAL(fort.pasture_named("Meadow"), meadow, "The pasture is found by name")

	var/mob/living/carbon/human/herder = allocate(/mob/living/carbon/human, base)
	herder.set_species(/datum/species/dwarf)
	var/mob/living/simple_animal/goat/goat = allocate(/mob/living/simple_animal/goat, base)
	var/mob/living/simple_animal/chicken/hen = allocate(/mob/living/simple_animal/chicken, base)
	TEST_ASSERT(husbandry_keeps(goat), "A goat can be kept")
	TEST_ASSERT(fort.pasture_animals_near(herder, meadow) >= 2, "The animals near the herder go to the pasture")
	TEST_ASSERT_EQUAL(goat.pasture_name, "Meadow", "The goat is in the pasture")
	TEST_ASSERT_EQUAL(fort.pasture_animal_counts(meadow)[goat.name], 1, "The pasture counts its goat")
	TEST_ASSERT(findtext(json_encode(fort.zones_ui_data()), "Meadow"), "The Stocks page names the pasture")

	animal_graze(goat)
	TEST_ASSERT(goat.fed, "A grazing goat is fed")
	var/food = hen.food
	animal_graze(hen)
	TEST_ASSERT(hen.food > food, "A grazing hen eats")

	fort.check_animals()
	TEST_ASSERT_EQUAL(goat.pasture_name, "Meadow", "An animal inside its pasture stays kept")
	fort.remove_stockpile(meadow)
	fort.check_animals()
	TEST_ASSERT(!hen.pasture_name, "An animal whose pasture is gone roams")

	fort.pasture_animals_near(herder, null)
	TEST_ASSERT(!goat.pasture_name, "Let roam clears the pasture")

	// A companion comes along at once, and its own wandering does not end the walk.
	GLOB.dwarf_list |= herder
	goat.follow_key = fortress_member_key(herder)
	goat.forceMove(locate(base.x + 4, base.y, base.z))
	fort.animal_follow(goat)
	var/until = world.time + 10 SECONDS
	UNTIL(get_dist(goat, herder) <= 2 || world.time > until)
	TEST_ASSERT(get_dist(goat, herder) <= 2, "A companion walks to its dwarf")
	animal_stop_following(goat)
	TEST_ASSERT(!goat.follow_key && !goat.stop_automated_movement, "Told to stay, it wanders again")
	GLOB.dwarf_list -= herder

	var/obj/item/food/egg/fertile/egg = allocate(/obj/item/food/egg/fertile, base)
	herder.put_in_hands(egg)
	egg.hatch()
	TEST_ASSERT(!QDELETED(egg), "A carried egg does not hatch")
	herder.dropItemToGround(egg)
	var/mob/living/chick = egg.hatch()
	TEST_ASSERT(istype(chick, /mob/living/simple_animal/chicken/baby), "An egg on the ground hatches a chick")
	TEST_ASSERT_EQUAL(get_turf(chick), get_turf(herder), "The chick is where the egg lay")
	qdel(chick)

	fort.stockpiles = old_piles
