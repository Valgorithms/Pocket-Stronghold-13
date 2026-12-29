/// The overseer of a fortress nobody leads (dwarfs/code/modules/dwarf_ai/overseer): who speaks for it, who gets which
/// work, when its squads go out to a beast, and what its dwarves leave alone.
/datum/unit_test/fortress_overseer
	var/datum/fortress_state/old_fort
	var/list/made = list()
	var/list/old_dwarves

/datum/unit_test/fortress_overseer/Run()
	old_dwarves = GLOB.dwarf_list
	GLOB.dwarf_list = list() // its own are all it counts
	old_fort = GLOB.fortress
	SSfortress.can_fire = FALSE
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort
	fort.title = FORTRESS_TITLE_VILLAGE
	var/turf/base = run_loc_floor_bottom_left
	var/datum/overseer/overseer = fort.overseer
	TEST_ASSERT(overseer?.enabled, "a new fortress has an overseer at work")
	overseer.x0 = base.x
	overseer.y0 = base.y
	overseer.z0 = base.z
	overseer.stocks = list("planks" = 0, "logs" = 5, "bricks" = 100, "rocks" = 0, "food" = 100, "drink" = 100)
	for(var/i in 1 to 6)
		var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = "Urist Hand[i]", "profession" = "Miner"), locate(base.x + i % 3, base.y + 1 + i % 2, base.z))
		made += H
		fortress_wake_dwarf(H)
		dwarf_ai_take(H)
		H.drop_all_held_items()
		H.set_nutrition(NUTRITION_LEVEL_FULL)
		H.hydration = HYDRATION_LEVEL_NORMAL
	for(var/obj/item/I in range(3, base))
		qdel(I)

	// One of them speaks for the fortress, without the rights that come with being its leader.
	var/mob/living/carbon/human/leader = overseer.leader()
	TEST_ASSERT(leader, "somebody speaks for a fortress nobody leads")
	TEST_ASSERT(fort.is_leader(leader), "and may do what a leader does")
	TEST_ASSERT(!fort.leader_alive(), "but players still find the place of the leader free")
	overseer.do_business()
	TEST_ASSERT(overseer.commander(), "there is somebody to command the squads")

	// The axe splits logs while planks are short.
	var/mob/living/carbon/human/woodcutter = made[4]
	var/obj/item/axe/axe = allocate(/obj/item/axe, get_turf(woodcutter))
	woodcutter.put_in_hands(axe)
	overseer.assign_duties()
	TEST_ASSERT_EQUAL(woodcutter.ai_controller.blackboard["dwarf_first_work"], "make", "who holds the axe makes planks while there are none")

	// The one who knows farming farms, and leaves the hammer to others.
	var/mob/living/carbon/human/farmer = made[5]
	farmer.adjust_experience(/datum/skill/farming, 5000)
	var/obj/item/builder_hammer/hammer = allocate(/obj/item/builder_hammer, get_turf(farmer))
	farmer.put_in_hands(hammer)
	var/datum/overseer_room/farm = new
	farm.plan = "farm"
	farm.stage = OVERSEER_DONE
	overseer.rooms += farm
	allocate(/obj/structure/blueprint/bed, base)
	overseer.assign_duties()
	TEST_ASSERT_EQUAL(farmer.ai_controller.blackboard["dwarf_first_work"], "farm", "the best farmer farms, hammer or not")
	TEST_ASSERT(!overseer.open_blueprints() || !(hammer in farmer.held_items), "and puts the hammer down for a builder")
	overseer.rooms -= farm

	// Whoever has the only pick for harder rock digs it.
	var/mob/living/carbon/human/digger = made[3]
	var/obj/item/pickaxe/pick = allocate(/obj/item/pickaxe, get_turf(digger))
	pick.hardness = 4
	digger.put_in_hands(pick)
	digger.ai_controller.blackboard["dwarf_first_work"] = "build"
	TEST_ASSERT(!overseer.deep_digger(made), "nobody is set to dig while no hard rock is marked")
	var/key = designation_key(base, -2)
	var/list/kept_generators = SSmapping.storey_generators.Copy() // a key left behind would make this a storey map for the tests after it
	var/datum/map_generator/rock = new(base.z)
	rock.hardness_level = 2
	SSmapping.storey_generators[STOREY_KEY(-2)] = rock
	fort.designations[key] = DESIGNATE_DIG
	overseer.assign_duties()
	TEST_ASSERT_EQUAL(digger.ai_controller.blackboard["dwarf_first_work"], "dig", "who has the hard pick digs, though they were building")
	var/obj/item/tongs/tongs = allocate(/obj/item/tongs, get_turf(digger))
	digger.drop_all_held_items()
	digger.put_in_hands(tongs)
	digger.put_in_hands(pick)
	overseer.own_orders[/obj/item/battleaxe] = "no such order"
	overseer.assign_duties()
	TEST_ASSERT(!(pick in digger.held_items), "a smith lays the hard pick down for others while there is something to forge")
	overseer.own_orders -= /obj/item/battleaxe
	qdel(tongs)
	fort.designations -= key
	SSmapping.storey_generators = kept_generators
	qdel(rock)
	digger.ai_controller.blackboard["dwarf_first_work"] = null
	qdel(pick)

	// Squads: half the hands, raised for a player's call without a barracks. A great beast an earlier test left would call up more.
	for(var/mob/living/simple_animal/hostile/cave_dragon/megabeast/left in GLOB.mob_living_list)
		qdel(left)
	overseer.rally_until = world.time + 1 MINUTES
	overseer.rally_at = list(base.x, base.y, base.z, 0)
	overseer.muster()
	var/list/soldiers = overseer.soldiers()
	TEST_ASSERT_EQUAL(length(soldiers), 3, "half of six dwarves are soldiers")
	overseer.rally_until = 0

	// Too few with arms: they guard the stairs. Armed and together they go out, once it is near.
	var/turf/lair = locate(base.x + 4, base.y + 4, base.z)
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon, lair)
	beast.toggle_ai(AI_OFF)
	TEST_ASSERT_EQUAL(overseer.enemy_here(), beast, "the overseer sees the beast")
	TEST_ASSERT(!overseer.goes_out(beast), "unarmed soldiers stay where they are")
	for(var/mob/living/carbon/human/H as anything in soldiers)
		H.drop_all_held_items()
		H.put_in_hands(allocate(/obj/item/battleaxe, get_turf(H)))
	TEST_ASSERT(overseer.goes_out(beast), "armed ones go out together")
	overseer.give_orders(overseer.commander())
	TEST_ASSERT(overseer.striking, "the squads are out")
	TEST_ASSERT(overseer.alarm, "and the alarm is on")
	var/datum/squad/S = fort.squad_of(soldiers[1])
	TEST_ASSERT(S.order == SQUAD_ORDER_KILL || S.order == SQUAD_ORDER_ARMS, "the squad has orders")
	var/mob/living/carbon/human/fighter = soldiers[1]
	S.order = SQUAD_ORDER_KILL
	S.order_spot = list(lair.x, lair.y, lair.z)
	fighter.adjustBruteLoss(fighter.maxHealth * 0.5)
	TEST_ASSERT(dwarf_ai_on_duty(fighter), "a wounded soldier sees a kill through")
	S.order = SQUAD_ORDER_ARMS
	TEST_ASSERT(!dwarf_ai_on_duty(fighter), "but leaves a post to be nursed")

	// Who doesn't fight goes below and stays there.
	var/mob/living/carbon/human/civilian
	for(var/mob/living/carbon/human/H as anything in made)
		if(!fort.squad_of(H))
			civilian = H
	var/turf/here = get_turf(civilian)
	TEST_ASSERT(dwarf_ai_stays_in(civilian, here, -1, here, 0), "nobody but soldiers goes up during an alarm")
	TEST_ASSERT(!dwarf_ai_stays_in(civilian, here, -1, here, -1), "below they go where they like")
	fighter.fully_heal()
	TEST_ASSERT(!dwarf_ai_stays_in(fighter, here, -1, here, 0), "soldiers go up")
	qdel(beast)
	overseer.watch_fight()
	TEST_ASSERT(!overseer.alarm, "the alarm ends with the beast")
	TEST_ASSERT(!dwarf_ai_stays_in(civilian, here, -1, here, 0), "and everybody goes out again")

	check_den(overseer, base)

	// A plant three dwarves could not get at is left alone by the fourth.
	var/obj/structure/plant/garden/crop/plump_helmet/plant = allocate(/obj/structure/plant/garden/crop/plump_helmet, lair)
	for(var/i in 1 to 3)
		var/mob/living/carbon/human/H = made[i]
		var/datum/ai_controller/dwarf/controller = H.ai_controller
		controller.note_failed(plant)
	var/mob/living/carbon/human/fourth = made[5]
	var/datum/ai_controller/dwarf/last = fourth.ai_controller
	TEST_ASSERT(last.has_failed(plant), "nobody walks to a plant that three could not reach")

	// Stairs are cut into the rock of the level below, which may be too hard for the pick that dug this one.
	TEST_ASSERT_EQUAL(designation_rock_storey(DESIGNATE_STAIRS, -1), -2, "stairs go into the next level")
	TEST_ASSERT_EQUAL(designation_rock_storey(DESIGNATE_DIG, -1), -1, "digging stays on its own")

/// A troll that settles in a room is driven out by several of them together, with picks if need be and without any barracks.
/datum/unit_test/fortress_overseer/proc/check_den(datum/overseer/overseer, turf/base)
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/id in overseer.own_squads.Copy())
		fort.disband_squad(overseer.commander(), fort.squads[id])
	overseer.own_squads.Cut()
	TEST_ASSERT(!length(overseer.soldiers()), "nobody is under arms")
	overseer.muster()
	TEST_ASSERT(!length(overseer.soldiers()), "and without a barracks nobody is called up in peace")
	var/datum/overseer_room/room = new
	room.plan = "hall"
	room.storey = -1
	overseer.rooms += room
	var/list/box = overseer.slot_box(room.slot)
	var/turf/den = overseer.spot(box[1], box[3])
	allocate(/obj/structure/storey/dug, den, -1)
	var/mob/living/simple_animal/hostile/troll/troll = allocate(/mob/living/simple_animal/hostile/troll, den)
	troll.toggle_ai(AI_OFF)
	troll.set_storey(-1)
	TEST_ASSERT_EQUAL(overseer.enemy_here(), troll, "the overseer minds a troll in a room")
	overseer.muster()
	var/list/soldiers = overseer.soldiers()
	TEST_ASSERT(length(soldiers) >= 3, "it calls up [length(soldiers)] against the troll")
	TEST_ASSERT(!overseer.alarm, "the others go on with their work")
	for(var/mob/living/carbon/human/H as anything in soldiers)
		H.drop_all_held_items()
		H.put_in_hands(allocate(/obj/item/pickaxe, get_turf(H)))
	TEST_ASSERT(overseer.goes_out(troll), "picks will do against it")
	var/datum/squad/S = fort.squad_of(soldiers[1])
	S.order = SQUAD_ORDER_ARMS
	S.order_spot = list(base.x, base.y, base.z)
	S.order_storey = 1 // away from where they stand
	var/mob/living/carbon/human/guard = soldiers[1]
	if(get_dist(guard, troll) <= 1)
		guard.forceMove(overseer.spot(box[1] + 3, box[3]))
	TEST_ASSERT(dwarf_ai_gathers_first(guard, troll, S), "nobody goes for it alone")
	qdel(troll)
	overseer.muster()
	TEST_ASSERT_EQUAL(S.order, SQUAD_ORDER_NONE, "with the troll gone they go back to work")
	overseer.rooms -= room

/datum/unit_test/fortress_overseer/Destroy()
	for(var/mob/living/carbon/human/H as anything in made)
		qdel(H)
	made.Cut()
	if(old_dwarves)
		GLOB.dwarf_list = old_dwarves
	if(old_fort)
		GLOB.fortress = old_fort
	SSfortress.can_fire = TRUE
	return ..()

/// What cannot wait is settled by numbers, and the model may only choose what is sensible then.
/datum/unit_test/ada_first/Run()
	var/list/facts = list("dwarves" = 10, "beds" = 10, "stocks" = list("food" = 100, "drink" = 50, "planks" = 30, "bricks" = 30),
		"options" = list("farm", "hall", "dormitory", "kitchen"), "begun" = list())
	TEST_ASSERT(isnull(ada_first(facts)), "nothing presses")
	facts["stocks"]["food"] = 30
	var/list/first = ada_first(facts)
	TEST_ASSERT_EQUAL(first?[2], "farm", "hunger wants a farm")
	var/list/format = ada_plan_format(facts)
	TEST_ASSERT_EQUAL(length(format["properties"]["room"]["enum"]), 1, "and leaves no other choice")
	facts["options"] = list("hall")
	first = ada_first(facts)
	TEST_ASSERT_EQUAL(first?[2], "none", "with no farm to begin")
	TEST_ASSERT_EQUAL(first?[3], "farm", "more hands go to the ones there are")
	facts["stocks"]["food"] = 100
	facts["begun"] = list("hall" = 2, "temple" = 2)
	first = ada_first(facts)
	TEST_ASSERT_EQUAL(first?[3], "build", "what is begun is finished first")
	facts["begun"] = list()
	facts["options"] = list("hall", "dormitory")
	facts["beds"] = 4
	first = ada_first(facts)
	TEST_ASSERT_EQUAL(first?[2], "dormitory", "everybody gets a bed")
	for(var/id in overseer_plans())
		TEST_ASSERT(ada_room_helps(id), "[id] helps a side of the score")
