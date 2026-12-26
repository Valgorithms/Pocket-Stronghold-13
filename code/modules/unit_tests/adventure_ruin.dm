/// A ruin in Adventure Mode: what is left of a hall and a few houses, with things under the
/// rubble and the dead standing where they fell.
/datum/unit_test/adventure_ruin

/datum/unit_test/adventure_ruin/Run()
	var/list/seen = list()
	for(var/seed in list(3, 4711, 99999, 3))
		var/datum/place_plan/town/ruin/plan = new(new /datum/adventure_dice(seed, 12, 30, "ruin"), 19)
		plan.lay()
		var/list/words = list(plan.entry)
		for(var/datum/town_lot/lot as anything in plan.lots)
			words += "[lot.kind] [lot.left],[lot.low] [lot.facing] [lot.w]x[lot.d]"
		var/drawn = words.Join("; ")
		TEST_ASSERT(length(plan.lots) >= 3, "ruin [seed] had a hall and more: [drawn]")
		if(seed == 3 && length(seen))
			TEST_ASSERT(seen[drawn], "one ruin keeps its shape")
		else
			TEST_ASSERT(!seen[drawn], "ruin [seed] has a shape of its own")
		seen[drawn] = TRUE

	var/datum/adventure_state/A = adventure_level("ruin")
	A.place["race"] = "dwarf"
	// Any seed the dead moved in with.
	for(var/x in 1 to 60)
		A.place["x"] = x
		if(A.ruin_dwellers() == "skeleton")
			break
	var/reach = A.build()
	var/standing = 0
	var/buried = 0
	for(var/turf/T in range(reach, A.centre))
		if(istype(T, /turf/closed/wall/stone))
			standing++
		for(var/obj/structure/debris/heap in T)
			for(var/obj/item/thing in heap)
				buried += adventure_item_price(thing)
	TEST_ASSERT(standing > 25, "walls still stand")
	TEST_ASSERT(buried > 60, "things worth [buried] lie under the rubble")
	var/list/quest = list("id" = "crown", "kind" = "recover", "state" = "open", "x" = A.place["x"], "y" = A.place["y"], "target" = "old coronet", "home" = "Marshham")
	A.quests = list(quest)
	A.settle_quests()
	var/list/spot = A.plan_spot("keepsake")
	var/turf/T = A.at(spot[1], spot[2])
	var/obj/structure/debris/heap = locate() in T
	TEST_ASSERT(locate(/obj/item/adventure_heirloom) in heap, "a lost crown lies under the rubble by the seat in the hall")
	var/obj/structure/chair/stone/throne/seat = locate() in range(1, T)
	TEST_ASSERT(seat, "where it was kept")
	var/list/record = json_decode(json_encode(SSworld_save.save_atom(heap)))
	qdel(heap)
	heap = SSworld_save.load_atom(record, T)
	TEST_ASSERT(locate(/obj/item/adventure_heirloom) in heap, "and is still there after a save")
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	H.forceMove(T)
	heap.clear_away(H)
	TEST_ASSERT(locate(/obj/item/adventure_heirloom) in T, "until somebody clears it away")

	GLOB.fortress.adventure_place["foes"] = list("skeleton" = 2)
	H.moveToNullspace()
	A.spawn_foes()
	var/mob/living/simple_animal/hostile/undead/dead = A.foes[1]
	var/mob/living/simple_animal/hostile/undead/other = A.foes[2]
	for(var/mob/living/simple_animal/hostile/undead/bones as anything in A.foes)
		bones.toggle_ai(AI_OFF) // the test says when they look round
		bones.vision_range = 9
	TEST_ASSERT(dead.waiting && istype(get_area(dead), /area), "they stand where they fell")
	var/list/facing = A.plan_spot("foe skeleton")
	TEST_ASSERT_EQUAL(dead.loc, A.at(facing[1], facing[2]), "one in the doorway of the hall")
	var/turf/far = dead.loc
	for(var/i in 1 to 7)
		var/turf/next = get_step(far, dead.dir)
		if(isopenturf(next))
			far = next
	H.forceMove(far)
	if(get_dist(H, dead) > dead.post_sight)
		TEST_ASSERT(!(H in dead.ListTargets()), "far off nobody is noticed")
	H.forceMove(get_step(dead, dead.dir))
	TEST_ASSERT(H in dead.ListTargets(), "near by they are")
	dead.GiveTarget(H)
	dead.Aggro()
	TEST_ASSERT(!dead.waiting, "it comes for them")
	if(get_dist(dead, other) <= 9)
		TEST_ASSERT(!other.waiting, "and the others wake")
	H.moveToNullspace()
	dead.LoseTarget()
	dead.handle_automated_movement()
	TEST_ASSERT(dead.waiting, "with nobody left it stands still again")

/datum/unit_test/adventure_ruin/Destroy()
	adventure_level_done()
	return ..()
