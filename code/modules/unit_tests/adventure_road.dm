/// An ambush on the road in Adventure Mode: a broken wagon in the way, and goblins who hide
/// until somebody comes close or looks into it.
/datum/unit_test/adventure_road

/datum/unit_test/adventure_road/Run()
	var/list/seen = list()
	for(var/seed in list(3, 4711, 99999, 3))
		var/datum/place_plan/road/plan = new(new /datum/adventure_dice(seed, 12, 30, "road"), 20)
		plan.lay()
		TEST_ASSERT(plan_leads_to(plan, plan.wagon_x, plan.wagon_y), "road [seed] leads to its wagon")
		var/drawn = md5(json_encode(plan.marks))
		if(seed == 3 && length(seen))
			TEST_ASSERT(seen[drawn], "one road keeps its bends")
		else
			TEST_ASSERT(!seen[drawn], "road [seed] has bends of its own")
		seen[drawn] = TRUE

	var/datum/adventure_state/A = adventure_level("wilds")
	A.place["ambush"] = "goblin"
	A.build()
	A.note_arrival()
	var/obj/structure/embark_wagon/broken/wagon = locate() in range(3, A.centre)
	TEST_ASSERT(wagon, "a broken wagon stands on the road")
	TEST_ASSERT(locate(/obj/item) in wagon, "with something left in it")
	GLOB.fortress.adventure_place["foes"] = list("goblin" = 3)
	A.spawn_foes()
	for(var/mob/living/goblin as anything in A.foes)
		goblin.ai_controller.set_ai_status(AI_STATUS_OFF) // the test says when they act
		TEST_ASSERT(goblin.lurking && goblin.layer < OBJ_LAYER, "the goblins hide")
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	H.forceMove(get_step(wagon, A.plan_spot("wagon")[3]))
	TEST_ASSERT(!dwarf_ai_threat(H, 12), "so that a companion doesn't see them")
	A.spring_ambush(H)
	for(var/mob/living/goblin as anything in A.foes)
		TEST_ASSERT(!goblin.lurking, "until somebody looks into the wagon, and all of them jump out")
	TEST_ASSERT(dwarf_ai_threat(H, 12), "for everybody to see")
	wagon.unload(H.loc)
	TEST_ASSERT(!(locate(/obj/item) in wagon), "the goods can be taken out of the wagon")

	var/mob/living/carbon/human/dead = A.foes[1]
	var/obj/item/worn = dead.w_uniform
	TEST_ASSERT(worn, "a goblin wears something")
	dead.death()
	A.note_foes()
	var/list/record = json_decode(json_encode(GLOB.fortress.adventure_place["fallen"]))
	TEST_ASSERT_EQUAL(length(record), 1, "the body is kept with the place")
	A.lay_fallen(record[1])
	var/mob/living/carbon/human/body = A.fallen[2]
	TEST_ASSERT(body.stat == DEAD && body.loc == dead.loc, "and lies there when the party comes back")
	TEST_ASSERT_EQUAL(body.w_uniform?.type, worn.type, "in the clothes it had on")

/datum/unit_test/adventure_road/Destroy()
	adventure_level_done()
	return ..()
