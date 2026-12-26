/// Fights in Adventure Mode: everybody takes on somebody of their own from a tile of their
/// own, and the others cover a companion who is badly hurt.
/datum/unit_test/adventure_fight

/datum/unit_test/adventure_fight/proc/companion(datum/adventure_state/A, dx, dy)
	var/mob/living/carbon/human/H = adventure_make_person(A.at(dx, dy), "dwarf", MALE, "Companion [dx]", /datum/outfit/dwarf/swordsdwarf)
	A.add_companion(H)
	H.ai_controller.set_ai_status(AI_STATUS_OFF) // the test says when they act
	return H

/datum/unit_test/adventure_fight/Run()
	var/datum/adventure_state/A = adventure_level("ruin")
	var/list/ours = list()
	var/list/dead = list()
	for(var/n in -1 to 1)
		ours += companion(A, n, -3)
		var/mob/living/simple_animal/hostile/undead/foe = A.spawn_foe("skeleton", A.at(n * 2, 3))
		A.give_post(foe, SOUTH)
		foe.toggle_ai(AI_OFF)
		dead += foe

	var/mob/living/simple_animal/hostile/undead/still = dead[1]
	still.FindTarget(list(), TRUE)
	TEST_ASSERT(isnull(still.target) && still.waiting, "with nobody in sight the dead stand still")
	var/list/chosen = list()
	for(var/mob/living/fighter as anything in ours)
		chosen |= A.pick_foe(fighter, dead)
	TEST_ASSERT_EQUAL(length(chosen), 3, "three companions pick a foe each")
	chosen = list()
	for(var/mob/living/fighter as anything in dead)
		chosen |= A.pick_foe(fighter, ours)
	TEST_ASSERT_EQUAL(length(chosen), 3, "and the dead do so too")

	// All of them against one.
	A.engaged = list()
	var/mob/living/one = dead[2]
	var/list/sides = list()
	for(var/mob/living/fighter as anything in ours)
		var/datum/adventure_duel/duel = A.take_side(fighter, one)
		TEST_ASSERT(duel.side, "there is room beside a foe in the open")
		TEST_ASSERT_EQUAL(get_dist(duel.side, one), 1, "and that is where they strike from")
		TEST_ASSERT(!(duel.side in sides), "everybody from a tile of their own")
		var/turf/last = fighter.loc
		for(var/turf/tile as anything in duel.way)
			TEST_ASSERT_EQUAL(get_dist(last, tile), 1, "the way there has no gaps")
			last = tile
		TEST_ASSERT_EQUAL(last, duel.side, "and ends there")
		TEST_ASSERT_EQUAL(A.take_side(fighter, one).side, duel.side, "they don't change their mind on the way")
		sides += duel.side
	// Room for one only: the next waits behind them.
	for(var/turf/T in range(6, one))
		if(T.x != one.x)
			T.ChangeTurf(/turf/closed/wall/stone)
	A.engaged = list()
	var/mob/living/carbon/human/first = ours[2]
	first.forceMove(A.at(0, 2))
	TEST_ASSERT_EQUAL(A.take_side(first, one).side, first.loc, "whoever is there already stays")
	var/mob/living/carbon/human/second = ours[1]
	second.forceMove(A.at(0, 0))
	TEST_ASSERT_EQUAL(A.take_side(second, one).side, A.at(0, 1), "in a narrow way the next waits behind them")
	var/mob/living/other = dead[3]
	other.forceMove(A.at(0, -2))
	TEST_ASSERT_EQUAL(A.pick_foe(second, list(one, other)), other, "and goes for somebody they can get at instead")
	for(var/turf/T in range(6, one))
		T.ChangeTurf(/turf/open/floor/dirt/grass)

	// The one on the left is badly hurt, with one of the dead after them.
	A.engaged = list()
	var/mob/living/carbon/human/hurt = ours[1]
	hurt.forceMove(A.at(-1, 0))
	first.forceMove(A.at(0, 0))
	var/mob/living/carbon/human/third = ours[3]
	third.forceMove(A.at(2, 0))
	for(var/blow in 1 to 40)
		if(!adventure_badly_hurt(hurt))
			hurt.adjustBruteLoss(5)
	TEST_ASSERT(adventure_badly_hurt(hurt), "a companion with a third of their health left is badly hurt")
	var/mob/living/simple_animal/hostile/undead/hunter = dead[1]
	A.pick_foe(hunter, list(hurt))
	TEST_ASSERT_EQUAL(A.pick_foe(third, dead), hunter, "the others go for whoever is after them, though another is nearer")
	var/datum/ai_controller/dwarf/controller = hurt.ai_controller
	TEST_ASSERT(A.fall_back(hurt, controller, hunter), "and they fall back")
	var/turf/rear = controller.current_movement_target
	TEST_ASSERT(isturf(rear) && get_dist(rear, hunter) > get_dist(first, hunter), "behind the others")
	controller.CancelActions()
	A.companions = list(hurt)
	TEST_ASSERT(!A.fall_back(hurt, controller, hunter), "with nobody left there is nobody to get behind")
	A.companions = ours.Copy()

	// One of the dead comes at somebody by itself.
	hunter.GiveTarget(third)
	hunter.toggle_ai(AI_ON)
	hunter.come_at()
	var/give_up = world.time + 10 SECONDS
	UNTIL(get_dist(hunter, third) <= 1 || world.time > give_up)
	TEST_ASSERT(get_dist(hunter, third) <= 1, "a foe walks up to whom it fights")

	// The dead are gone as soon as they fall, also in the middle of a blow.
	A.engage(third, hunter)
	qdel(hunter)
	TEST_ASSERT(!A.duels()[third], "nobody fights a foe that is gone")
	A.close_in(controller, hunter)

/datum/unit_test/adventure_fight/Destroy()
	adventure_level_done()
	return ..()
