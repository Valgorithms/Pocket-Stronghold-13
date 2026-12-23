/// A camp in Adventure Mode: seats that look at the fire, companions who use them, and
/// somebody new who walks up to it.
/datum/unit_test/adventure_camp

/datum/unit_test/adventure_camp/Run()
	var/list/seen = list()
	for(var/seed in list(3, 4711, 99999, 3))
		var/datum/place_plan/camp/plan = new(new /datum/adventure_dice(seed, 12, 30, "camp"), 18)
		plan.lay()
		TEST_ASSERT(length(plan.spots["fire seat"]) >= 3, "camp [seed] has seats")
		TEST_ASSERT(length(plan.spots["camp bed"]) >= 3, "camp [seed] has beds")
		for(var/list/seat as anything in plan.spots["fire seat"])
			TEST_ASSERT_EQUAL(seat[3], plan.toward(seat[1], seat[2], 0, 0), "a seat of camp [seed] looks at the fire")
		TEST_ASSERT(plan_leads_to(plan, plan.spots["arrival"][1][1], plan.spots["arrival"][1][2]), "camp [seed] lies by the road")
		var/drawn = md5(json_encode(plan.kept()))
		if(seed == 3 && length(seen))
			TEST_ASSERT(seen[drawn], "one camp keeps its shape")
		else
			TEST_ASSERT(!seen[drawn], "camp [seed] has a shape of its own")
		seen[drawn] = TRUE

	var/datum/adventure_state/A = adventure_level("wilds")
	A.build()
	A.note_arrival()
	A.camp_day = new(A)
	TEST_ASSERT_EQUAL(A.camp_day.part, TOWN_EVENING, "the party camps in the evening")
	var/mob/living/carbon/human/boss = allocate(/mob/living/carbon/human)
	boss.forceMove(A.at(1, 1))
	for(var/n in 1 to 2)
		var/mob/living/carbon/human/H = new(A.at(1, 1))
		A.add_companion(H)
		H.ai_controller.set_ai_status(AI_STATUS_OFF) // the test says when they think
	var/sitting = 0
	var/watching = 0
	for(var/mob/living/carbon/human/H as anything in A.companions)
		for(var/attempt in 1 to 2)
			A.camp_life(H, H.ai_controller, boss)
			var/turf/goal = H.ai_controller.current_movement_target
			H.ai_controller.CancelActions()
			if(goal)
				H.forceMove(goal)
			A.camp_life(H, H.ai_controller, boss)
		if(istype(H.buckled, /obj/structure/chair/log))
			sitting++
			TEST_ASSERT_EQUAL(H.dir, get_dir(H, A.centre) & (abs(H.x - A.centre.x) > abs(H.y - A.centre.y) ? (EAST|WEST) : (NORTH|SOUTH)), "whoever sits looks at the fire")
		else
			var/list/post = A.plan_spot("camp watch")
			watching += H.loc == A.at(post[1], post[2])
	TEST_ASSERT_EQUAL(sitting, 1, "one companion sits by the fire")
	TEST_ASSERT_EQUAL(watching, 1, "and the other watches the road")
	boss.forceMove(A.at(12, 12))
	TEST_ASSERT(!A.camp_life(A.companions[1], null, boss), "until their leader walks off")

	var/obj/structure/campfire/fire = locate() in A.centre
	TEST_ASSERT(fire?.burning && fire.pot, "a pot hangs over the fire")
	boss.forceMove(A.at(1, 0))
	var/before = fire.pot.reagents.total_volume
	var/obj/item/reagent_containers/glass/cup/cup = new(boss.loc)
	cup.reagents.add_reagent(/datum/reagent/water, 10)
	fire.attackby(cup, boss)
	TEST_ASSERT(fire.burning && fire.pot.reagents.total_volume > before, "water goes into the pot and not on the fire")
	fire.pot.reagents.remove_all(fire.pot.reagents.total_volume - 15)
	var/turf/larder
	for(var/turf/T in range(1, A.centre))
		if(locate(/obj/item/growable/onion) in T)
			larder = T
	TEST_ASSERT(larder, "vegetables lie beside it")
	for(var/obj/item/growable/vegetable in larder)
		vegetable.forceMove(fire.pot)
	fire.cook_pot()
	TEST_ASSERT(locate(/obj/item/transfer_food/pot/veggie_stew) in fire.loc, "which make a stew")

/datum/unit_test/adventure_camp/Destroy()
	adventure_level_done()
	return ..()
