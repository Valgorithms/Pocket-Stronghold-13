/// A megabeast's lair in Adventure Mode: a cave that differs from one world tile to the next,
/// with its beast asleep on the hoard until somebody comes in.
/datum/unit_test/adventure_lair

/// TRUE when the open squares of plan lead from the edge of the paper to x, y.
/datum/unit_test/proc/plan_leads_to(datum/place_plan/plan, x, y)
	var/list/seen = list("[round(x)],[round(y)]" = TRUE)
	var/list/queue = list(list(round(x), round(y)))
	var/index = 1
	while(index <= length(queue))
		var/list/here = queue[index++]
		for(var/list/way in list(list(0, 1), list(0, -1), list(1, 0), list(-1, 0)))
			var/there_x = here[1] + way[1]
			var/there_y = here[2] + way[2]
			if(max(abs(there_x), abs(there_y)) > plan.reach)
				return TRUE
			if(seen["[there_x],[there_y]"] || !plan.open(there_x, there_y))
				continue
			seen["[there_x],[there_y]"] = TRUE
			queue += list(list(there_x, there_y))
	return FALSE

/datum/unit_test/adventure_lair/Run()
	var/list/seen = list()
	for(var/seed in list(3, 4711, 99999, 3))
		var/datum/place_plan/lair/plan = new(new /datum/adventure_dice(seed, 12, 30, "lair"), 19)
		plan.lay()
		TEST_ASSERT(plan_leads_to(plan, plan.hoard_x, plan.hoard_y), "one can walk from outside to the hoard of lair [seed]")
		var/drawn = md5(json_encode(plan.kept()))
		if(seed == 3 && length(seen))
			TEST_ASSERT(seen[drawn], "one lair keeps its shape")
		else
			TEST_ASSERT(!seen[drawn], "lair [seed] has a shape of its own")
		seen[drawn] = TRUE

	var/datum/adventure_state/A = adventure_level("lair")
	A.place["beast"] = "Urthog"
	A.place["beast_kind"] = "dragon"
	A.build()
	A.note_arrival()
	A.close_roof()
	GLOB.fortress.adventure_place["foes"] = list("beast" = 1)
	A.spawn_foes()
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast = A.foes[1]
	beast.toggle_ai(AI_OFF) // the test says when it looks round
	var/hoard = 0
	for(var/obj/item/I in range(3, beast))
		hoard += adventure_item_price(I)
	TEST_ASSERT(hoard > 500, "it lies on a hoard, worth [hoard]")
	TEST_ASSERT(istype(get_area(beast), /area/fortress/den), "in the dark")

	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	var/turf/far
	for(var/turf/open/T in dview(14, beast.loc))
		if(get_dist(T, beast) >= 8 && !T.is_blocked_turf() && T.get_lumcount() <= 0.2)
			far = T
			break
	TEST_ASSERT(far, "there is a dark spot in its sight")
	H.forceMove(far)
	TEST_ASSERT(!beast.notice(), "nobody is noticed far off in the dark")
	H.put_in_hands(new /obj/item/flashlight/fueled/torch/lit(far))
	var/until = world.time + 5 SECONDS
	while(world.time < until && far.get_lumcount() <= 0.2)
		sleep(1)
	TEST_ASSERT_EQUAL(beast.notice(), H, "but with a torch they are")
	beast.AIStatus = AI_ON
	beast.handle_automated_action()
	TEST_ASSERT(beast.rest && !beast.target, "it lifts its head and watches")
	H.forceMove(get_step(beast, turn(beast.dir, 180)))
	beast.handle_automated_action()
	TEST_ASSERT(!beast.rest, "and gets up when they come close")
	TEST_ASSERT_EQUAL(beast.target, H, "to attack them")
	H.moveToNullspace()
	beast.LoseTarget()
	beast.forceMove(beast.hoard)
	beast.handle_automated_action()
	TEST_ASSERT(beast.rest, "with nobody left it lies down again")
	for(var/kind in list("dragon", "hydra", "roc", "bronze colossus", "titan"))
		var/mob/living/simple_animal/hostile/path = megabeast_path(kind)
		TEST_ASSERT("[initial(path.icon_state)]_asleep" in icon_states(initial(path.icon)), "there is a picture of a [kind] asleep")
	GLOB.fortress.slain_beasts -= "Urthog"
	beast.death()
	A.note_foes()
	TEST_ASSERT_EQUAL(length(GLOB.fortress.adventure_place["fallen"]), 1, "its body is kept with the place")
	A.lay_fallen(json_decode(json_encode(GLOB.fortress.adventure_place["fallen"][1])))
	var/mob/living/body = A.fallen[2]
	TEST_ASSERT(body.stat == DEAD && body.loc == beast.loc, "and lies there when the party comes back")

/datum/unit_test/adventure_lair/Destroy()
	GLOB.fortress.slain_beasts -= "Urthog"
	adventure_level_done()
	return ..()

/// A campfire takes wood, is lit and goes out, and comes back burning from a save.
/datum/unit_test/campfire

/datum/unit_test/campfire/Run()
	var/obj/structure/campfire/fire = allocate(/obj/structure/campfire)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	var/obj/item/flashlight/fueled/torch/lit/torch = allocate(/obj/item/flashlight/fueled/torch/lit)
	fire.attackby(torch, H)
	TEST_ASSERT(!fire.burning, "there is no wood to light")
	fire.attackby(new /obj/item/log(H.loc), H)
	fire.attackby(torch, H)
	TEST_ASSERT(fire.burning && fire.light_on, "a log in it burns")
	var/turf/T = fire.loc
	var/list/record = json_decode(json_encode(SSworld_save.save_atom(fire)))
	qdel(fire)
	fire = SSworld_save.load_atom(record, T)
	allocated += fire
	TEST_ASSERT(fire.burning && fire.light_on && fire.fuel > 0, "and burns on after a save")
	var/obj/item/reagent_containers/glass/bucket/bucket = allocate(/obj/item/reagent_containers/glass/bucket)
	bucket.reagents.add_reagent(/datum/reagent/water, 50)
	fire.attackby(bucket, H)
	TEST_ASSERT(!fire.burning && !fire.light_on, "until somebody pours water on it")
	var/obj/structure/chair/wood/chair = allocate(/obj/structure/chair/wood)
	chair.topple(90)
	chair.char_through()
	record = json_decode(json_encode(SSworld_save.save_atom(chair)))
	qdel(chair)
	chair = SSworld_save.load_atom(record, T)
	allocated += chair
	TEST_ASSERT(chair.tilt == 90 && chair.color, "a burned chair still lies on its side")
