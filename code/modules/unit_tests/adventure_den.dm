/// A kobold den in Adventure Mode: each has a shape of its own, the kobolds have jobs in it, and
/// one that sees an intruder calls the others.
/datum/unit_test/adventure_den

/datum/unit_test/adventure_den/Run()
	var/list/seen = list()
	for(var/seed in list(3, 4711, 99999, 3))
		var/datum/place_plan/den/plan = new(new /datum/adventure_dice(seed, 12, 30, "den"), 16)
		plan.lay()
		for(var/list/end in list(list(plan.hall_x, plan.hall_y), list(plan.back_x, plan.back_y), list(plan.nook_x, plan.nook_y)))
			TEST_ASSERT(plan_leads_to(plan, end[1], end[2]), "one can walk into every chamber of den [seed]")
		TEST_ASSERT(plan.spots["den guard"], "somebody guards the way in of den [seed]")
		var/drawn = md5(json_encode(plan.kept()))
		if(seed == 3 && length(seen))
			TEST_ASSERT(seen[drawn], "one den keeps its shape")
		else
			TEST_ASSERT(!seen[drawn], "den [seed] has a shape of its own")
		seen[drawn] = TRUE

	var/datum/adventure_state/A = adventure_level("cave")
	A.build()
	A.note_arrival()
	A.close_roof()
	GLOB.fortress.adventure_place["foes"] = list("kobold" = 4)
	A.spawn_foes()
	TEST_ASSERT_EQUAL(length(A.foes), 4, "kobolds in the den")
	var/list/mob/living/simple_animal/hostile/retaliate/kobold/lair/kobolds = A.den.dwellers
	for(var/mob/living/simple_animal/hostile/retaliate/kobold/lair/K as anything in kobolds)
		K.toggle_ai(AI_OFF) // the test says when they act
		K.move_to_delay = 0
	var/mob/living/simple_animal/hostile/retaliate/kobold/lair/guard = kobolds[1]
	var/mob/living/simple_animal/hostile/retaliate/kobold/lair/eater = kobolds[2]
	var/mob/living/simple_animal/hostile/retaliate/kobold/lair/sleeper = kobolds[3]
	var/mob/living/simple_animal/hostile/retaliate/kobold/lair/sorter = kobolds[4]
	guard.den_next = world.time + 1 HOURS
	A.den.live(guard)
	TEST_ASSERT_EQUAL(guard.loc, A.den.turf_at(A.den.spot("den guard")), "one stands at the way in")
	A.den.live(sleeper)
	TEST_ASSERT(sleeper.dozing, "one sleeps on its hides")
	TEST_ASSERT(locate(/obj/item/stack/sheet/animalhide) in sleeper.loc, "which lie under it")

	var/list/first = A.den.spot("den heap")
	var/turf/new_heap = A.den.front_of(first)
	for(var/obj/item/thing in new_heap)
		qdel(thing)
	var/obj/item/dagger/dagger = new(new_heap)
	var/until = world.time + 20 SECONDS
	while(world.time < until && !(isturf(dagger.loc) && dagger.loc != new_heap))
		sorter.den_next = 0
		A.den.live(sorter)
		sleep(1)
	TEST_ASSERT_EQUAL(dagger.loc, A.den.front_of(A.den.spot("den heap", 2)), "one carries a stolen dagger to the arms")

	until = world.time + 20 SECONDS
	while(world.time < until && !istype(eater.load, /obj/item/food))
		A.den.live(eater)
		sleep(1)
	TEST_ASSERT(istype(eater.load, /obj/item/food), "one takes meat from the larder")
	until = world.time + 20 SECONDS
	while(world.time < until && eater.load)
		eater.den_next = 0
		A.den.live(eater)
		sleep(1)
	TEST_ASSERT(!eater.load && (locate(/obj/structure/campfire) in range(1, eater)), "and eats it by the fire")

	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	H.forceMove(get_step(guard, SOUTH))
	guard.GiveTarget(H)
	guard.Aggro()
	TEST_ASSERT(!sleeper.dozing, "a shriek wakes the sleeper")
	TEST_ASSERT(A.den.alarm_at == H.loc && (WEAKREF(H) in sorter.enemies), "and tells the others who to look for")
	A.den.started = world.time - 4 MINUTES
	TEST_ASSERT_EQUAL(A.den.job_of(guard)[1], "eat", "with the next shift they swap jobs, so that the guard eats")

/datum/unit_test/adventure_den/Destroy()
	adventure_level_done()
	return ..()
