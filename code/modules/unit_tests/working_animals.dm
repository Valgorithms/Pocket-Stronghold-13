/// Working animals: what cattle, pigs and dogs are kept for, and how they breed and are saved.
/datum/unit_test/working_animals
	var/list/made = list()
	var/list/old_piles

/datum/unit_test/working_animals/proc/spot(x, y)
	RETURN_TYPE(/turf)
	var/turf/base = run_loc_floor_bottom_left
	return locate(base.x + x, base.y + y, base.z)

/// An animal of the fortress that stays where the test puts it.
/datum/unit_test/working_animals/proc/animal(path, x, y)
	var/mob/living/simple_animal/A = allocate(path, spot(x, y))
	A.tame = TRUE
	A.wander = FALSE
	return A

/datum/unit_test/working_animals/proc/dwarf(x, y)
	var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = "Urist Herder", "profession" = "Farmer"), spot(x, y))
	made += H
	QDEL_NULL(H.ai_controller)
	fortress_wake_dwarf(H)
	H.get_up(TRUE)
	H.drop_all_held_items()
	H.set_level(/datum/skill/farming, SKILL_LEVEL_LEGEND, TRUE) // the work goes quickly
	return H

/// A as a save brings it back, at the same place.
/datum/unit_test/working_animals/proc/loaded(mob/living/simple_animal/A)
	var/mob/living/simple_animal/again = SSworld_save.load_atom(json_decode(json_encode(SSworld_save.save_atom(A))), get_turf(A))
	made += again
	return again

/datum/unit_test/working_animals/Run()
	SSfortress.can_fire = FALSE // it would hand the dwarves here to the AI
	old_piles = GLOB.fortress.stockpiles
	GLOB.fortress.stockpiles = list()
	test_pictures()
	test_cattle()
	test_pigs()
	test_growing()

/datum/unit_test/working_animals/Destroy()
	for(var/datum/thing in made)
		if(!QDELETED(thing))
			qdel(thing)
	GLOB.fortress.stockpiles = old_piles
	SSfortress.can_fire = TRUE
	return ..()

/// Every animal of every coat has a picture for all it does.
/datum/unit_test/working_animals/proc/test_pictures()
	for(var/path in typesof(/mob/living/simple_animal/livestock) - /mob/living/simple_animal/livestock + typesof(/mob/living/simple_animal/hostile/dog))
		for(var/sex in list(FEMALE, MALE))
			var/mob/living/simple_animal/A = new path(spot(0, 0), sex)
			var/datum/livestock/kind = livestock_kind(A.livestock)
			TEST_ASSERT_EQUAL(A.gender, sex, "[path] is the sex it was made")
			for(var/coat in kind.coats)
				A.coat = coat
				A.livestock_look()
				var/list/states = list(A.icon_living, "[A.icon_living]_run", A.icon_dead)
				if(istype(A, /mob/living/simple_animal/livestock/horse) && !A.young)
					states += list("[A.icon_living]_front", "[A.icon_living]_run_front")
				for(var/state in states)
					TEST_ASSERT(icon_exists(A.icon, state), "[path] has a picture called [state]")
			qdel(A)

/datum/unit_test/working_animals/proc/test_cattle()
	var/mob/living/simple_animal/livestock/cattle/cow = animal(/mob/living/simple_animal/livestock/cattle/cow, 1, 1)
	var/mob/living/simple_animal/livestock/cattle/bull = animal(/mob/living/simple_animal/livestock/cattle/bull, 2, 1)
	var/mob/living/carbon/human/herder = dwarf(1, 2)
	var/obj/item/reagent_containers/glass/bucket/bucket = allocate(/obj/item/reagent_containers/glass/bucket, spot(1, 2))
	herder.put_in_active_hand(bucket)
	TEST_ASSERT(!cow.milk_into(herder, bucket), "a cow without milk gives none")
	cow.milk = TRUE
	TEST_ASSERT(cow.milk_into(herder, bucket), "a cow with milk does")
	TEST_ASSERT(bucket.reagents.get_reagent_amount(/datum/reagent/consumable/milk) >= cow.milk_least, "and it is in the bucket")
	TEST_ASSERT(!cow.milk, "she needs time for more")
	bull.milk = TRUE
	TEST_ASSERT(!bull.milk_into(herder, bucket), "nobody milks a bull")

	// Breeding, in a pasture.
	var/datum/stockpile/meadow = GLOB.fortress.add_stockpile("Meadow", FORTRESS_PASTURE, spot(0, 0).x, spot(0, 0).y, spot(0, 0).z, 4, 4)
	TEST_ASSERT_EQUAL(GLOB.fortress.pasture_animals_near(herder, meadow), 2, "cattle go to a pasture")
	TEST_ASSERT(!cow.livestock_court(), "a hungry cow has no calf")
	animal_graze(cow)
	TEST_ASSERT(cow.fed, "a grazing cow is fed")
	cow.next_scan_time = 0
	TEST_ASSERT(cow.livestock_court(), "a fed one with a bull near does")
	var/mob/living/simple_animal/livestock/cattle/again = loaded(cow)
	TEST_ASSERT(again.expecting && again.coat == cow.coat && again.pasture_name == "Meadow" && again.tame, "a save remembers her calf, coat and pasture")
	TEST_ASSERT_EQUAL(again.icon_state, cow.icon_living, "and how she looks")
	qdel(again)
	cow.expecting = 1
	cow.livestock_life(2)
	var/mob/living/simple_animal/livestock/cattle/calf/calf = locate() in cow.loc
	TEST_ASSERT(calf, "the calf is born")
	made += calf
	TEST_ASSERT(calf.tame && calf.pasture_name == "Meadow", "into the fortress and her pasture")
	TEST_ASSERT(calf.coat in list(cow.coat, bull.coat), "with a coat of its parents")
	qdel(calf)

	cow.death()
	TEST_ASSERT_EQUAL(cow.icon_state, cow.icon_dead, "a dead cow looks dead")
	TEST_ASSERT(length(cow.butcher_results) && ispath(cow.hide_type, /obj/item/stack/sheet/animalhide), "and is worth butchering")
	GLOB.fortress.remove_stockpile(meadow)
	qdel(cow)
	qdel(bull)

/datum/unit_test/working_animals/proc/test_pigs()
	var/mob/living/simple_animal/livestock/pig/sow = animal(/mob/living/simple_animal/livestock/pig/sow, 1, 1)
	var/datum/stockpile/sty = GLOB.fortress.add_stockpile("Sty", FORTRESS_PASTURE, spot(0, 0).x, spot(0, 0).y, spot(0, 0).z, 3, 3)
	sow.pasture_name = "Sty"
	animal_graze(sow)
	TEST_ASSERT(!sow.fed, "a pig doesn't graze")
	var/obj/item/food/meat/slab/scrap = allocate(/obj/item/food/meat/slab, spot(2, 2))
	scrap.rotten = TRUE
	TEST_ASSERT(animal_scraps(sow, sty), "a pig finds what lies in its sty")
	TEST_ASSERT(QDELETED(scrap) && sow.fed, "and eats it, gone off or not")
	GLOB.fortress.remove_stockpile(sty)
	qdel(sow)

/datum/unit_test/working_animals/proc/test_growing()
	var/mob/living/simple_animal/livestock/horse/foal/foal = animal(/mob/living/simple_animal/livestock/horse/foal, 1, 1)
	var/coat = foal.coat
	var/sex = foal.gender
	foal.livestock_life(2)
	var/mob/living/simple_animal/livestock/horse/foal/again = loaded(foal)
	TEST_ASSERT(again.young && again.growth == foal.growth, "a save remembers how far a foal has grown")
	qdel(again)
	foal.livestock_life(10000)
	var/mob/living/simple_animal/livestock/horse/grown = locate() in spot(1, 1)
	made += grown
	TEST_ASSERT(QDELETED(foal) && grown && !grown.young, "a foal grows into a horse")
	TEST_ASSERT(grown.coat == coat && grown.gender == sex && grown.tame, "the same one")
	qdel(grown)

/// Dogs: whom they bite, what they smell, how they are trained, and that they come along and stand guard.
/datum/unit_test/working_animals/dogs/Run()
	SSfortress.can_fire = FALSE
	old_piles = GLOB.fortress.stockpiles
	var/mob/living/simple_animal/hostile/dog/dog = animal(/mob/living/simple_animal/hostile/dog/female, 1, 1)
	dog.toggle_ai(AI_OFF)
	var/mob/living/carbon/human/owner = dwarf(1, 2)
	GLOB.dwarf_list |= owner

	var/mob/living/carbon/human/species/goblin/raider = allocate(/mob/living/carbon/human/species/goblin, spot(3, 1))
	raider.ai_controller = new /datum/ai_controller/goblin(raider)
	raider.ai_controller.set_ai_status(AI_STATUS_OFF)
	TEST_ASSERT(!dog.CanAttack(owner) && !dog.CanAttack(raider), "an untrained dog leaves people alone")
	dog.bear_grudge(raider)
	TEST_ASSERT(dog.CanAttack(raider), "until an enemy hurts it")
	dog.bear_grudge(owner)
	TEST_ASSERT(!dog.CanAttack(owner), "but it never bites its own people")
	dog.LoseTarget()
	dog.grudges = null
	dog.follow_key = fortress_member_key(owner)
	dog.husbandry_life()
	TEST_ASSERT(!dog.CanAttack(raider), "an enemy some way off is none of its business")
	raider.forceMove(spot(2, 2))
	dog.husbandry_life()
	TEST_ASSERT(dog.CanAttack(raider), "one beside its owner is")
	raider.forceMove(spot(3, 1))
	animal_stop_following(dog)
	dog.LoseTarget()
	dog.grudges = null

	TEST_ASSERT(istext(dog.training_refusal(dwarf(4, 4))), "a dog is trained from beside it")
	var/obj/item/food/meat/slab/bite = allocate(/obj/item/food/meat/slab, spot(1, 2))
	owner.put_in_active_hand(bite)
	dog.attackby(bite, owner)
	TEST_ASSERT(QDELETED(bite) && dog.fed, "it eats meat from the hand")
	TEST_ASSERT(dog.train_for_war(owner), "a dog can be trained")
	TEST_ASSERT(dog.war_trained && dog.maxHealth == 100 && dog.name == "war dog" && icon_exists(dog.icon, dog.icon_state), "to be a war dog")
	TEST_ASSERT(dog.CanAttack(raider) && !dog.CanAttack(owner), "which goes for every enemy")
	dog.adjustBruteLoss(30)
	var/mob/living/simple_animal/hostile/dog/again = loaded(dog)
	TEST_ASSERT(again.war_trained && again.maxHealth == 100 && again.health == dog.health && again.melee_damage_upper == dog.melee_damage_upper, "a save remembers its training and its wounds")
	TEST_ASSERT_EQUAL(again.icon_state, dog.icon_state, "and its coat of leather")
	qdel(again)
	qdel(raider)

	// Its nose.
	var/mob/living/simple_animal/goat/goat = animal(/mob/living/simple_animal/goat/f, 0, 0)
	TEST_ASSERT(dog.notices_hidden(3) == 100 && dog.notices_hidden(8) > goat.notices_hidden(8), "a dog smells a thief farther off than a goat does")

	// Following and standing guard.
	dog.follow_key = fortress_member_key(owner)
	dog.forceMove(spot(4, 1))
	owner.forceMove(spot(0, 1))
	GLOB.fortress.animal_follow(dog)
	var/until = world.time + 8 SECONDS
	UNTIL(get_dist(dog, owner) <= 2 || world.time > until)
	TEST_ASSERT(get_dist(dog, owner) <= 2, "it comes along")
	owner.forceMove(spot(3, 3))
	TEST_ASSERT(animal_set_guard(dog, owner) && !dog.follow_key, "it can be told to guard a spot")
	owner.forceMove(spot(0, 0))
	until = world.time + 8 SECONDS
	UNTIL(dog.loc == spot(3, 3) || world.time > until)
	TEST_ASSERT_EQUAL(dog.loc, spot(3, 3), "and goes there")
	again = loaded(dog)
	TEST_ASSERT_EQUAL(animal_guard_place(again)[1], spot(3, 3), "a save remembers the spot")
	qdel(again)
	animal_stop_following(dog)
	TEST_ASSERT(!dog.guard_spot, "until it is told to stop")
	GLOB.dwarf_list -= owner

/// What farm hands do in a pasture: milk, feed what doesn't graze, and train dogs when asked.
/datum/unit_test/working_animals/farm_hands/Run()
	SSfortress.can_fire = FALSE
	old_piles = GLOB.fortress.stockpiles
	GLOB.fortress.stockpiles = list()
	var/mob/living/carbon/human/hand = dwarf(0, 0)
	dwarf_ai_take(hand)
	var/datum/ai_controller/dwarf/controller = hand.ai_controller
	controller.set_ai_status(AI_STATUS_OFF)
	TEST_ASSERT(!dwarf_ai_husbandry(hand, controller), "with no animals there is nothing to do")

	var/mob/living/simple_animal/livestock/cattle/cow = animal(/mob/living/simple_animal/livestock/cattle/cow, 1, 0)
	cow.milk = TRUE
	var/obj/item/reagent_containers/glass/bucket/bucket = allocate(/obj/item/reagent_containers/glass/bucket, spot(0, 1))
	TEST_ASSERT(!dwarf_ai_husbandry(hand, controller), "a cow in no pasture is nobody's work")
	cow.pasture_name = "Meadow"
	TEST_ASSERT(dwarf_ai_husbandry(hand, controller) && (locate(/datum/ai_behavior/dwarf_need/fetch_tool) in controller.current_behaviors), "to milk one, a bucket is fetched")
	controller.CancelActions()
	hand.put_in_active_hand(bucket)
	TEST_ASSERT(dwarf_ai_husbandry(hand, controller) && (locate(/datum/ai_behavior/dwarf_need/milk) in controller.current_behaviors), "then the cow is milked")
	controller.CancelActions()
	dwarf_ai_run_milk(hand, controller, cow, bucket)
	var/milk = bucket.reagents.get_reagent_amount(/datum/reagent/consumable/milk)
	TEST_ASSERT(milk && !cow.milk && !hand.pulling, "into the bucket")
	var/obj/structure/barrel/barrel = allocate(/obj/structure/barrel, spot(1, 1))
	TEST_ASSERT(!dwarf_ai_husbandry(hand, controller), "an empty barrel is left for the brewer")
	barrel.reagents.add_reagent(/datum/reagent/consumable/milk, 10)
	TEST_ASSERT(dwarf_ai_husbandry(hand, controller) && (locate(/datum/ai_behavior/dwarf_need/pour_milk) in controller.current_behaviors), "one with milk takes the rest")
	controller.CancelActions()
	var/datum/ai_behavior/dwarf_need/pour_milk/pour = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/pour_milk)
	TEST_ASSERT(pour.use(hand, controller, barrel) && !bucket.reagents.total_volume, "the bucket is emptied")
	TEST_ASSERT_EQUAL(barrel.reagents.get_reagent_amount(/datum/reagent/consumable/milk), 10 + milk, "into the barrel")
	qdel(cow)
	hand.drop_all_held_items()

	var/mob/living/simple_animal/livestock/pig/sow = animal(/mob/living/simple_animal/livestock/pig/sow, 1, 0)
	sow.pasture_name = "Sty"
	var/obj/item/food/meat/slab/meat = allocate(/obj/item/food/meat/slab, spot(0, 0))
	TEST_ASSERT(!dwarf_ai_husbandry(hand, controller), "good food is no pig's")
	meat.rotten = TRUE
	hand.put_in_active_hand(meat)
	TEST_ASSERT(dwarf_ai_husbandry(hand, controller) && (locate(/datum/ai_behavior/dwarf_need/feed_animal) in controller.current_behaviors), "what went bad is")
	controller.CancelActions()
	var/datum/ai_behavior/dwarf_need/feed_animal/feed = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/feed_animal)
	TEST_ASSERT(feed.use(hand, controller, sow) && sow.fed && QDELETED(meat), "and the sow eats it")
	qdel(sow)

	var/mob/living/simple_animal/pet/cat/cat = allocate(/mob/living/simple_animal/pet/cat, spot(1, 0))
	cat.wander = FALSE
	TEST_ASSERT(!dwarf_ai_husbandry(hand, controller), "without food there is nothing for a cat")
	meat = allocate(/obj/item/food/meat/slab, spot(0, 0))
	TEST_ASSERT(!dwarf_ai_husbandry(hand, controller), "the last fresh meat is no cat's")
	meat.rotten = TRUE
	TEST_ASSERT(dwarf_ai_husbandry(hand, controller) && (locate(/datum/ai_behavior/dwarf_need/fetch_tool) in controller.current_behaviors), "a cat in no pasture gets what went bad")
	controller.CancelActions()
	hand.put_in_active_hand(meat)
	TEST_ASSERT(dwarf_ai_husbandry(hand, controller) && (locate(/datum/ai_behavior/dwarf_need/feed_animal) in controller.current_behaviors), "it is brought to the cat")
	controller.CancelActions()
	TEST_ASSERT(feed.use(hand, controller, cat) && cat.fed && QDELETED(meat), "and the cat eats it")
	meat = allocate(/obj/item/food/meat/slab, spot(0, 0))
	meat.rotten = TRUE
	TEST_ASSERT(!dwarf_ai_husbandry(hand, controller), "a fed cat gets no more")
	qdel(meat)
	qdel(cat)
	cat = allocate(/mob/living/simple_animal/pet/cat/kitten, spot(1, 0))
	TEST_ASSERT(!dwarf_ai_wants_feeding(cat), "a kitten needs nothing")
	qdel(cat)

	var/mob/living/simple_animal/hostile/dog/dog = animal(/mob/living/simple_animal/hostile/dog/male, 1, 0)
	dog.toggle_ai(AI_OFF)
	TEST_ASSERT(!dwarf_ai_husbandry(hand, controller), "nobody trains a dog unasked")
	dog.train_asked = TRUE
	TEST_ASSERT(dwarf_ai_husbandry(hand, controller) && (locate(/datum/ai_behavior/dwarf_need/train_dog) in controller.current_behaviors), "when asked, they do")
	controller.CancelActions()
	dwarf_ai_run_training(hand, controller, dog)
	TEST_ASSERT(dog.war_trained && !dog.train_asked, "until it is a war dog")

/// Riding: who may mount what, how fast it goes, where the rider sits, how they fall, and what a horse carries.
/datum/unit_test/working_animals/riding/Run()
	SSfortress.can_fire = FALSE
	old_piles = GLOB.fortress.stockpiles
	var/mob/living/simple_animal/livestock/horse/horse = animal(/mob/living/simple_animal/livestock/horse/mare, 1, 1)
	var/mob/living/carbon/human/rider = dwarf(0, 1)
	GLOB.dwarf_list -= rider
	rider.limbs_watched = TRUE
	rider.limbs_watched_at = world.time + 1 HOURS
	horse.tame = FALSE
	TEST_ASSERT(istext(horse.mount_refusal(rider)), "a wild horse is not ridden")
	horse.tame = TRUE
	var/mob/living/simple_animal/livestock/horse/foal/foal = animal(/mob/living/simple_animal/livestock/horse/foal, 0, 2)
	TEST_ASSERT(istext(foal.mount_refusal(rider)), "nor is a foal")
	qdel(foal)
	TEST_ASSERT(isnull(horse.mount_refusal(rider)), "a tame one is: [horse.mount_refusal(rider)]")
	TEST_ASSERT(horse.mount(rider), "after a moment")
	TEST_ASSERT(rider.buckled == horse && rider.loc == horse.loc, "the rider is on it")
	var/mob/living/carbon/human/other = dwarf(2, 1)
	TEST_ASSERT(istext(horse.mount_refusal(other)), "there is room for one")
	horse.attack_hand(other)
	TEST_ASSERT_EQUAL(rider.buckled, horse, "nobody else lifts them off")

	// The seat.
	for(var/way in GLOB.cardinals)
		horse.setDir(way)
		TEST_ASSERT_EQUAL(rider.dir, way, "the rider looks where the horse does")
		TEST_ASSERT(rider.pixel_y > 15, "from up on its back")
		TEST_ASSERT_EQUAL(horse.pixel_x, -16, "and the horse stays in the middle of its tile")
		TEST_ASSERT(horse.layer < rider.layer, "under them")
		var/obj/effect/limb_rig/person/rig = rider.limb_rig
		TEST_ASSERT(istype(rig) && rig.mode == LIMBS_SITTING && rig.seated(), "They sit on it")

	// Going.
	rider.m_intent = MOVE_INTENT_RUN
	horse.relaymove(rider, EAST)
	TEST_ASSERT(horse.loc == spot(2, 1) || horse.loc == spot(1, 1), "it goes where it is steered, or is held up")
	qdel(other)
	rider.set_level(/datum/skill/riding, 5, TRUE) // no green rider, who may lose their seat
	var/datum/skill/riding/skill = rider.get_skill(/datum/skill/riding)
	var/before = skill.experience
	for(var/pace in list(MOVE_INTENT_RUN, MOVE_INTENT_WALK))
		rider.m_intent = pace
		sleep(1 SECONDS)
		horse.forceMove(spot(0, 1))
		rider.forceMove(spot(0, 1))
		horse.mount(rider, TRUE)
		var/started = world.time
		while(horse.x < spot(3, 1).x && world.time < started + 5 SECONDS)
			horse.relaymove(rider, EAST)
			if(horse.x < spot(3, 1).x)
				sleep(world.tick_lag)
		var/wait = (world.time - started) / 2 // from the first of the three steps to the last
		TEST_ASSERT(rider.buckled == horse && rider.loc == horse.loc && horse.loc == spot(3, 1), "the rider comes along")
		TEST_ASSERT_EQUAL(horse.icon_state, pace == MOVE_INTENT_WALK ? horse.icon_living : "[horse.icon_living]_run", "at the pace it shows")
		TEST_ASSERT_EQUAL(horse.glide_size, rider.glide_size, "both glide alike")
		TEST_ASSERT_EQUAL(horse.glide_size, DELAY_TO_GLIDE_SIZE(wait), "for as long as a step takes")
		if(pace == MOVE_INTENT_RUN)
			TEST_ASSERT(wait < 2, "a gallop is faster than running on foot ([wait]), which is RUN_DELAY 2 in config/game_options.txt")
	TEST_ASSERT(skill.experience > before, "and riding is learned by riding")

	// Fighting.
	TEST_ASSERT(rider.mounted_force() > 1, "a blow from the saddle is harder")
	var/plain = rider.mounted_force()
	horse.charge = 5
	horse.charged_at = world.time
	TEST_ASSERT(rider.mounted_force() > plain, "one at the end of a gallop harder still")
	TEST_ASSERT_EQUAL(horse.charge, 0, "once")

	// Down again.
	horse.forceMove(spot(2, 2))
	TEST_ASSERT(!rider.buckled, "a horse that is taken elsewhere leaves its rider")
	rider.forceMove(spot(2, 2))
	horse.mount(rider, TRUE)
	TEST_ASSERT(horse.dismount(rider) && !rider.buckled && get_dist(rider, horse) == 1, "they get down beside it")
	TEST_ASSERT(!rider.pixel_y && !rider.pixel_x, "back on the ground")
	TEST_ASSERT_EQUAL(rider.mounted_force(), 1, "where they fight as ever")
	horse.mount(rider, TRUE)
	TEST_ASSERT(horse.throw_rider(rider) && !rider.buckled && rider.body_position == LYING_DOWN && rider.getBruteLoss(), "a thrown rider lies there, bruised")
	rider.SetKnockdown(0)
	rider.get_up(TRUE)
	horse.mount(rider, TRUE)
	TEST_ASSERT_EQUAL(rider.buckled, horse, "they can mount again")
	rider.Knockdown(5 SECONDS)
	TEST_ASSERT(!rider.buckled, "whoever is knocked over falls off")
	rider.SetKnockdown(0)
	rider.get_up(TRUE)

	// What it carries.
	rider.forceMove(get_step(horse, WEST) || horse.loc)
	var/obj/item/horse_saddle/saddle = allocate(/obj/item/horse_saddle, rider.loc)
	rider.put_in_active_hand(saddle)
	TEST_ASSERT(horse.put_on(saddle, rider) && horse.saddle == saddle && saddle.loc == horse, "a saddle goes on its back")
	var/obj/item/storage/pack_bags/bags = allocate(/obj/item/storage/pack_bags, rider.loc)
	TEST_ASSERT(istext(horse.gear_refusal()), "and nothing goes on top of it")
	TEST_ASSERT(horse.unload() && isturf(saddle.loc), "it comes off again")
	rider.drop_all_held_items()
	var/obj/item/log/log = new(bags)
	rider.put_in_active_hand(bags)
	TEST_ASSERT(horse.put_on(bags, rider) && horse.packs == bags, "so do pack bags")
	TEST_ASSERT(istext(horse.mount_refusal(rider)), "a loaded horse is led")
	var/mob/living/simple_animal/livestock/horse/again = loaded(horse)
	TEST_ASSERT(again.packs && (locate(/obj/item/log) in again.packs), "a save keeps the load")
	qdel(again)
	horse.death()
	TEST_ASSERT(isturf(bags.loc) && log.loc == bags, "a dead horse drops it")

/// Up and down the stairs, on horseback and following, and never on a ladder.
/datum/unit_test/working_animals/storeys/Run()
	SSfortress.can_fire = FALSE
	old_piles = GLOB.fortress.stockpiles
	for(var/x in 0 to 4)
		for(var/y in 0 to 4)
			if(x >= 2)
				made += new /obj/structure/storey/floor(spot(x, y), 1)
	made += new /obj/structure/storey/stairs(spot(1, 1), 1, 0)
	var/obj/structure/storey/stairs/stairs = made[length(made)]
	stairs.setDir(EAST)
	var/mob/living/simple_animal/livestock/horse/horse = animal(/mob/living/simple_animal/livestock/horse/stallion, 0, 1)
	var/mob/living/carbon/human/rider = dwarf(0, 1)
	horse.mount(rider, TRUE)
	rider.m_intent = MOVE_INTENT_WALK
	TEST_ASSERT_EQUAL(rider.buckled, horse, "a rider at the foot of the stairs")
	var/until = world.time + 5 SECONDS
	while(horse.x < spot(2, 1).x && world.time < until)
		horse.relaymove(rider, EAST)
		sleep(world.tick_lag)
	TEST_ASSERT_EQUAL(storey_of(horse), 1, "rides up them")
	TEST_ASSERT(storey_of(rider) == 1 && rider.loc == horse.loc && rider.buckled == horse, "both of them")
	var/obj/structure/storey/ladder/ladder = new(horse.loc, 2, 1)
	made += ladder
	ladder.attack_hand(rider)
	TEST_ASSERT_EQUAL(storey_of(rider), 1, "a horse climbs no ladder")
	horse.dismount(rider)
	TEST_ASSERT(!rider.buckled && storey_of(rider) == 1, "who gets off stays on that storey")

	// A dog comes up after its owner.
	var/mob/living/simple_animal/hostile/dog/dog = animal(/mob/living/simple_animal/hostile/dog/male, 0, 1)
	dog.toggle_ai(AI_OFF)
	GLOB.dwarf_list |= rider
	rider.forceMove(spot(4, 1))
	dog.follow_key = fortress_member_key(rider)
	until = world.time + 15 SECONDS
	while(storey_of(dog) != 1 && world.time < until)
		GLOB.fortress.animal_follow(dog)
		sleep(5)
	TEST_ASSERT_EQUAL(storey_of(dog), 1, "a dog follows up the stairs")
	GLOB.dwarf_list -= rider

/// Merchants bring animals: bought ones are led to the depot, and those still for sale are saved with the caravan.
/datum/unit_test/working_animals/caravan/Run()
	SSfortress.can_fire = FALSE
	old_piles = GLOB.fortress.stockpiles
	var/datum/fortress_state/fort = GLOB.fortress
	var/chronicle_len = length(fort.chronicle)
	var/list/saved_vars = list()
	for(var/name in list("exported_wealth", "trade_enabled", "caravans_traded", "merchant_profit"))
		saved_vars[name] = fort.vars[name]
	for(var/race in list("dwarf", "human"))
		var/list/brought = caravan_animals(race)
		TEST_ASSERT(length(brought), "[race] merchants bring animals")
		for(var/id in brought)
			TEST_ASSERT(embark_animals()[id] && caravan_good_value(id) > 0 && !caravan_good_weight(id), "[id] has a price and walks")
	TEST_ASSERT(!length(caravan_animals("elf")), "elves bring none")

	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, spot(2, 2))
	var/datum/caravan/caravan = fort.caravan_arrive(list("mare" = 1, "sow" = 1, "copper" = 1))
	var/mob/living/carbon/human/trader = dwarf(0, 0)
	var/list/shown = depot.ui_data(trader)["theirs"]
	TEST_ASSERT_EQUAL(length(shown), 3, "the window lists them beside the goods")
	for(var/n in 1 to 3)
		var/obj/item/ingot/iron = allocate(/obj/item/ingot, spot(3, 2))
		iron.grade = 6
		caravan.offered[REF(iron)] = WEAKREF(iron)
	caravan.wanted["mare"] = 1
	TEST_ASSERT(fort.make_trade(trader), "a mare can be bought")
	var/mob/living/simple_animal/livestock/horse/mare = locate() in range(2, depot)
	TEST_ASSERT(mare?.tame && mare.gender == FEMALE, "and stands by the depot")
	made += mare
	TEST_ASSERT(!caravan.stock["mare"] && caravan.stock["sow"] == 1, "the caravan has one less")
	var/list/record = fort.caravan_save_record(list())
	QDEL_NULL(fort.caravan)
	fort.caravan_load_record(json_decode(json_encode(record)))
	TEST_ASSERT_EQUAL(fort.caravan?.stock["sow"], 1, "the rest is saved with it")
	QDEL_NULL(fort.caravan)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)

/// Animals in Adventure Mode: bought from a town's pen, taken along from place to place, and ridden by companions too.
/datum/unit_test/adventure_animals

/datum/unit_test/adventure_animals/Run()
	var/datum/adventure_state/A = adventure_level("settlement")
	A.place["race"] = "human"
	A.place["peaceful"] = TRUE
	A.coin = 200
	SSfortress.can_fire = FALSE
	var/datum/place_plan/town/plan = new(new /datum/adventure_dice(7), 16)
	plan.lay_square()
	plan.lay_roads()
	TEST_ASSERT(plan.place("pen", 8, 7, 3, 0, 10, 5), "room for a pen")
	var/datum/adventure_town/town = new(A, plan)
	town.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()
	A.town = new(A, GLOB.fortress.adventure_place["plan"])
	A.stock_pen()
	var/list/horses = A.pen_animals(/mob/living/simple_animal/livestock/horse)
	TEST_ASSERT(length(horses) == 2 && length(A.pen_animals(/mob/living/simple_animal/hostile/dog)) == 1, "there are horses and a dog in the pen")
	A.stock_pen()
	TEST_ASSERT_EQUAL(length(A.pen_animals(/mob/living/simple_animal/livestock/horse)), 2, "and no more another time")
	for(var/turf/T as anything in pen_ground(A.town.turf_at(A.town.spot("pen"))))
		TEST_ASSERT(!(locate(/obj/structure/fence) in T), "the ground of the pen ends at its fence")
	var/mob/living/simple_animal/livestock/horse/theirs = horses[1]
	TEST_ASSERT(SSworld_save.keep_animal(theirs) || !(theirs.z in SSworld_save.saved_levels()), "which are saved with the town")

	var/mob/living/carbon/human/buyer = allocate(/mob/living/carbon/human, get_turf(theirs))
	buyer.fortress_owner = "somebody"
	A.bodies["somebody"] = buyer
	GLOB.dwarf_list |= buyer
	TEST_ASSERT(istext(theirs.mount_refusal(buyer)), "nobody rides the town's horses")
	var/list/keeper = list("name" = "", "race" = "human", "gender" = "female", "role" = "herder")
	GLOB.fortress.adventure_place["residents"] += list(keeper)
	var/mob/living/carbon/human/herder = A.spawn_resident(keeper, get_step(buyer, EAST) || buyer.loc)
	allocated += herder
	QDEL_NULL(herder.ai_controller)
	var/datum/adventure_talk/talk = new(buyer, herder)
	TEST_ASSERT_EQUAL(length(talk.ui_static_data(buyer)["goods"]), length(adventure_animals()), "the herder sells animals")
	var/datum/tgui/window = new(buyer, talk, "_AdventureTalk")
	window.status = UI_INTERACTIVE
	TEST_ASSERT(talk.ui_act("buy", list("id" = "horse"), window), "one can be bought")
	TEST_ASSERT_EQUAL(A.coin, 200 - adventure_animals()["horse"][3], "for its price")
	TEST_ASSERT(!talk.ui_act("buy", list("id" = "horse"), window), "but not without the coins")
	qdel(window)
	qdel(talk)
	var/list/owned = A.party_animals()
	TEST_ASSERT_EQUAL(length(owned), 1, "the party has a horse")
	var/mob/living/simple_animal/livestock/horse/horse = owned[1]
	TEST_ASSERT(horse.follow_key == "somebody" && !SSworld_save.keep_animal(horse), "which goes with them and not with the town")
	horse.carry(new /obj/item/horse_saddle(horse))

	// To the next place, and back from a save of the same one.
	var/list/saved = json_decode(json_encode(A.save_data()))
	TEST_ASSERT_EQUAL(length(saved["animals"]), 1, "the lobby takes the horse along")
	var/datum/fortress_record/record = new
	record.adventure = saved
	TEST_ASSERT(record.adventure_mounted(), "with a horse for everybody the party rides")
	saved["companions"] = list(list())
	TEST_ASSERT(!record.adventure_mounted(), "and walks when somebody has none")
	TEST_ASSERT(adventure_days(20, TRUE) < adventure_days(20), "riding takes fewer days")
	horse.adjustBruteLoss(40)
	var/list/hurt = json_decode(json_encode(SSworld_save.save_atom(horse)))
	adventure_animal_road(hurt, 1)
	TEST_ASSERT(hurt["v"]["health"] > horse.health, "a hurt horse heals on the road")
	qdel(horse)
	A.animal_records = saved["animals"]
	A.place_animals(FALSE)
	owned = A.party_animals()
	horse = owned[1]
	TEST_ASSERT(length(owned) == 1 && horse.saddle && horse.follow_key == "somebody" && get_dist(horse, A.arrival) <= 3, "it comes in with the party, saddled")
	TEST_ASSERT(!length(A.animal_records), "once")

	// A companion takes a spare horse while their leader rides.
	TEST_ASSERT(isnull(horse.mount_refusal(buyer)) || get_dist(buyer, horse) > 1, "the party's own horse can be ridden")
	horse.forceMove(A.at(1, 0)) // where the spare one comes to stand too: the ridden one is no bar to getting on it
	buyer.forceMove(horse.loc)
	TEST_ASSERT(horse.mount(buyer, TRUE), "and is")
	var/mob/living/simple_animal/livestock/horse/spare = new(A.at(1, 0))
	A.take_animal(spare, "somebody")
	var/mob/living/carbon/human/friend = adventure_make_person(A.at(0, 0), "dwarf", MALE, "Friend", /datum/outfit/dwarf/speardwarf)
	allocated += friend
	A.add_companion(friend)
	var/datum/ai_controller/dwarf/companion/controller = friend.ai_controller
	controller.set_ai_status(AI_STATUS_OFF)
	var/until = world.time + 6 SECONDS
	TEST_ASSERT(A.ride_along(friend, controller, buyer), "a companion goes for the spare one")
	UNTIL(friend.buckled || world.time > until)
	TEST_ASSERT_EQUAL(friend.buckled, spare, "and gets on it")
	horse.dismount(buyer)
	buyer.forceMove(get_step(friend, WEST))
	A.ride_along(friend, controller, buyer)
	TEST_ASSERT(!friend.buckled, "and off again when their leader does")
	GLOB.dwarf_list -= buyer

/datum/unit_test/adventure_animals/Destroy()
	for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
		if(A.party_animal)
			qdel(A)
	SSfortress.can_fire = TRUE
	adventure_level_done()
	return ..()
