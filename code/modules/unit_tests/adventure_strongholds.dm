/// A necromancer's tower and a goblin fortress in Adventure Mode: every place its own shape,
/// everything in it within reach, and those who live there at what they do.
/datum/unit_test/adventure_strongholds
	/// Set for a look at the plans in the log.
	var/show = FALSE

/datum/unit_test/adventure_strongholds/proc/plan_of(kind, seed, reach)
	var/datum/adventure_dice/dice = new(seed, 12, 30, kind)
	if(kind == "tower")
		var/datum/place_plan/stronghold/tower/tower = new(dice, reach)
		tower.lay()
		return tower
	var/datum/place_plan/stronghold/goblins/goblins = new(dice, reach)
	goblins.lay()
	return goblins

/// The plan as text, a letter to a square, from the north down.
/datum/unit_test/adventure_strongholds/proc/drawn(datum/place_plan/plan)
	var/list/rows = list()
	for(var/y = plan.reach, y >= -plan.reach, y--)
		var/row = ""
		for(var/x in -plan.reach to plan.reach)
			switch(plan.mark_at(x, y))
				if(SITE_WALL)
					row += "#"
				if(SITE_ROCK)
					row += "%"
				if(SITE_GROUND)
					row += ","
				if(SITE_FLOOR)
					row += "."
				if(SITE_HELD)
					row += "+"
				else
					row += " "
		rows += row
	return rows.Join("\n")

/// Every turf somebody who came in on foot gets to. Doors and people don't count.
/datum/unit_test/adventure_strongholds/proc/walkable(turf/start, r)
	. = list()
	.[start] = TRUE
	var/list/queue = list(start)
	var/index = 1
	while(index <= length(queue))
		var/turf/here = queue[index++]
		for(var/direction in GLOB.cardinals)
			var/turf/next = get_step(here, direction)
			if(!next || .[next] || isclosedturf(next) || get_dist(next, start) > r)
				continue
			var/shut = FALSE
			for(var/obj/thing in next)
				shut ||= thing.density
			if(shut)
				continue
			.[next] = TRUE
			queue += next

/datum/unit_test/adventure_strongholds/proc/build_place(kind, x)
	var/datum/adventure_state/A = adventure_level(kind)
	A.place["x"] = x
	A.place["race"] = kind == "tower" ? "necromancer" : "goblin"
	A.place["lord"] = "Orrin Vale"
	A.place["lord_race"] = "human"
	var/reach = A.build()
	A.note_arrival()
	var/list/state = GLOB.fortress.adventure_place
	var/list/reached = walkable(A.arrival, reach * 3)
	for(var/name in state["plan"]["spots"])
		if(name == "daylight")
			continue
		for(var/list/spot in state["plan"]["spots"][name])
			var/turf/T = A.at(spot[1], spot[2])
			if(storey_locate_at(/obj/structure/closet/crate/sarcophagus, T))
				T = get_step(T, spot[3])
			TEST_ASSERT(reached[T], "[kind] [x]: somebody can get to \"[name]\" at [spot[1]], [spot[2]]")
	for(var/obj/structure/closet/crate/crate in range(reach, A.centre))
		var/beside = FALSE
		for(var/turf/T in orange(1, crate))
			beside ||= reached[T] && T.Adjacent(crate)
		TEST_ASSERT(beside, "[kind] [x]: somebody can open [crate] at [crate.x - A.centre.x], [crate.y - A.centre.y]")
	for(var/obj/structure/chair/seat in range(reach, A.centre))
		var/turf/ahead = get_step(seat, seat.dir)
		TEST_ASSERT(!isclosedturf(ahead), "[kind] [x]: nobody sits with their face to a wall")
	return A

/datum/unit_test/adventure_strongholds/Run()
	for(var/kind in list("tower", "dark fortress"))
		var/list/seen = list()
		for(var/seed in list(3, 4711, 99999, 815, 3))
			var/shape = drawn(plan_of(kind, seed, kind == "tower" ? 17 : 20))
			if(show)
				log_world("PLAN [kind] [seed]\n[shape]")
			if(seed == 3 && length(seen))
				TEST_ASSERT(seen[shape], "one [kind] keeps its shape")
			else
				TEST_ASSERT(!seen[shape], "[kind] [seed] has a shape of its own")
			seen[shape] = TRUE
		plan_of(kind, 12, 14 + (kind != "tower") * 2) // the least room there is

	for(var/x in list(21, 22, 23))
		build_place("tower", x)
		adventure_level_done()
		build_place("dark fortress", x)
		adventure_level_done()
	tower_life()
	goblin_life()

/// The dead wait and lie under their lids, and the necromancer calls them.
/datum/unit_test/adventure_strongholds/proc/tower_life()
	var/datum/adventure_state/A = build_place("tower", 7)
	GLOB.fortress.adventure_place["foes"] = list("skeleton" = 4, "zombie" = 3, "necromancer" = 1)
	A.spawn_foes()
	var/mob/living/carbon/human/lord
	var/list/lying = list()
	for(var/mob/living/foe as anything in A.foes)
		if(foe.adventure_foe == "necromancer")
			lord = foe
			continue
		var/mob/living/simple_animal/hostile/undead/dead = foe
		TEST_ASSERT(dead.waiting, "[dead] waits")
		if(dead.tomb)
			lying += dead
		dead.toggle_ai(AI_OFF) // the test says what they do
	TEST_ASSERT_EQUAL(length(lying), 2, "two lie under their lids")
	TEST_ASSERT_EQUAL(lord.real_name, "Orrin Vale", "the one from the world's history")
	var/datum/ai_controller/goblin/home/necromancer/controller = lord.ai_controller
	TEST_ASSERT(istype(controller), "with work to do")
	controller.set_ai_status(AI_STATUS_OFF)
	TEST_ASSERT(length(controller.round) >= 3, "in several rooms")
	var/turf/first = controller.post
	controller.next_station = 0
	controller.keep_post()
	TEST_ASSERT(controller.post != first, "one after the other")

	var/mob/living/simple_animal/hostile/undead/sleeper = lying[1]
	var/obj/structure/closet/crate/sarcophagus/tomb/tomb = sleeper.tomb
	TEST_ASSERT_EQUAL(sleeper.loc, tomb, "out of sight")
	tomb.open(null, TRUE)
	TEST_ASSERT(isturf(sleeper.loc) && !sleeper.tomb && !sleeper.waiting, "until somebody opens it")

	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	H.forceMove(get_step(lord, turn(lord.dir, 180)))
	TEST_ASSERT(controller.choose_foe(), "the necromancer sees who comes in")
	controller.defend(lord)
	TEST_ASSERT(controller.called, "and calls the dead")
	for(var/mob/living/simple_animal/hostile/undead/dead in A.foes)
		if(get_dist(get_turf(dead), H) <= 9)
			TEST_ASSERT(!dead.waiting, "[dead] heard it")
	H.moveToNullspace()

	var/obj/item/magicstaff/necromant/staff = locate() in lord.held_items
	TEST_ASSERT(staff, "with the staff at hand")
	var/before = length(A.foes)
	var/mob/living/simple_animal/hostile/undead/raised = new(get_turf(lord))
	raised.masterstaff = staff
	staff.controlled += raised
	A.dead_raised(lord, raised)
	TEST_ASSERT_EQUAL(length(A.foes), before + 1, "what it raises is one more foe here")
	lord.death()
	TEST_ASSERT(QDELETED(staff), "the staff breaks with its owner")
	TEST_ASSERT(QDELETED(raised) || raised.stat == DEAD, "and what it raised falls apart")
	adventure_level_done()

/// Goblins at what they do, and somebody on a chain.
/datum/unit_test/adventure_strongholds/proc/goblin_life()
	var/datum/adventure_state/A = build_place("dark fortress", 7)
	GLOB.fortress.adventure_place["residents"] = A.make_residents()
	GLOB.fortress.adventure_place["foes"] = A.starting_foes()
	A.spawn_foes()
	var/seated = 0
	var/walks = FALSE
	for(var/mob/living/foe as anything in A.foes)
		var/datum/ai_controller/goblin/home/controller = foe.ai_controller
		if(!istype(controller))
			continue
		controller.set_ai_status(AI_STATUS_OFF)
		controller.keep_post()
		if(istype(foe.buckled, /obj/structure/chair))
			seated++
		walks ||= length(controller.round) > 1
	TEST_ASSERT(seated >= 3, "the chief and those by the fire sit, [seated] in all")
	TEST_ASSERT(walks, "one of them is on patrol")

	var/list/resident = GLOB.fortress.adventure_place["residents"][1]
	var/mob/living/carbon/human/captive = A.spawn_resident(resident)
	allocated += captive
	QDEL_NULL(captive.ai_controller)
	var/obj/structure/restraint/chain = captive.buckled
	TEST_ASSERT(istype(chain), "somebody sits on a chain")
	var/datum/ai_controller/goblin/home/guard
	for(var/mob/living/foe as anything in A.foes)
		guard ||= foe.ai_controller
	TEST_ASSERT(guard.ally_faction in captive.faction, "whom no goblin fights")
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	H.forceMove(get_step(captive, captive.dir))
	A.renown = 0
	TEST_ASSERT(!A.free_captive(captive, captive, chain), "nobody gets off it alone")
	TEST_ASSERT(A.free_captive(captive, H, chain), "somebody else breaks it open")
	TEST_ASSERT(!captive.buckled && !(guard.ally_faction in captive.faction), "and they are free")
	TEST_ASSERT_EQUAL(A.renown, 1, "which people hear about")
	TEST_ASSERT_EQUAL(A.hire_price(captive), 0, "they come along for nothing")
	A.send_captives_home()
	TEST_ASSERT(!(resident in GLOB.fortress.adventure_place["residents"]), "or go home when the party leaves")

/datum/unit_test/adventure_strongholds/Destroy()
	adventure_level_done()
	return ..()
