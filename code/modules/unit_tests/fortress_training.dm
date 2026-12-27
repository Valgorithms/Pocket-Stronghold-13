/// Training: a barracks is marked out and saved; dummies, targets and bouts teach without
/// hurting anybody; AI soldiers ordered to train use them; squads patrol a route and hunt an enemy.
/datum/unit_test/fortress_training
	var/list/made = list()
	var/list/old_squads
	var/list/old_stockpiles
	var/old_title

/datum/unit_test/fortress_training/proc/soldier(name, turf/T)
	var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = name, "profession" = "Miner"), T)
	made += H
	dwarf_ai_take(H) // wakes it
	H.set_nutrition(NUTRITION_LEVEL_FULL)
	H.hydration = HYDRATION_LEVEL_NORMAL
	H.awake_minutes = 0
	H.drop_all_held_items()
	H.known_skills = list()
	return H

/datum/unit_test/fortress_training/proc/plan(mob/living/carbon/human/H)
	var/datum/ai_controller/dwarf/controller = H.ai_controller
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	controller.failed_planning_cooldown = 0 // the live AI sets it when it finds nothing to do
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.blackboard["dwarf_social_at"] = world.time
	// While the test sleeps, the AI subsystem may find nothing to plan and put planning off.
	COOLDOWN_RESET(controller, failed_planning_cooldown)
	controller.SelectBehaviors(1)
	return controller

/datum/unit_test/fortress_training/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	old_squads = fort.squads
	old_stockpiles = fort.stockpiles
	old_title = fort.title
	fort.squads = list()
	fort.stockpiles = list()
	fort.title = FORTRESS_TITLE_OUTPOST
	var/turf/base = run_loc_floor_bottom_left
	var/storey = storey_of(base)

	// The barracks.
	var/datum/stockpile/barracks = fort.add_stockpile("Drill yard", FORTRESS_BARRACKS, base.x, base.y, base.z, 5, 5)
	TEST_ASSERT(istype(barracks), "a barracks can be marked out")
	TEST_ASSERT_EQUAL(barracks.kind, FORTRESS_BARRACKS, "it keeps its kind")
	var/datum/stockpile/copy = new
	TEST_ASSERT(copy.from_list(json_decode(json_encode(barracks.to_list()))) && copy.kind == FORTRESS_BARRACKS, "a barracks survives a save")
	qdel(copy)

	var/mob/living/carbon/human/captain = soldier("Urist Captain", base)
	var/mob/living/carbon/human/recruit = soldier("Urist Recruit", locate(base.x + 1, base.y, base.z))
	fort.set_position(FORTRESS_POSITION_COMMANDER, captain, TRUE)
	var/datum/squad/squad = fort.create_squad(captain, "Learners")
	fort.add_squad_member(captain, squad, captain)
	fort.add_squad_member(captain, squad, recruit)

	// A dummy teaches the weapon in hand, up to Competent, however fast it is struck.
	var/obj/structure/training/dummy/dummy = allocate(/obj/structure/training/dummy, locate(base.x, base.y + 1, base.z))
	var/obj/item/sword/blade = allocate(/obj/item/sword)
	captain.put_in_active_hand(blade)
	var/skill = blade.melee_skill
	blade.attack_obj(dummy, captain)
	var/learned = captain.get_skill_exp(skill)
	TEST_ASSERT(learned > 0, "a blow at the dummy teaches")
	TEST_ASSERT_EQUAL(dummy.obj_integrity, dummy.max_integrity, "a weapon doesn't wear the dummy down")
	blade.attack_obj(dummy, captain)
	TEST_ASSERT_EQUAL(captain.get_skill_exp(skill), learned, "striking faster doesn't teach faster")
	captain.set_level(skill, SKILL_LEVEL_COMPETENT, TRUE)
	var/datum/skill/known = captain.get_skill(skill)
	known.unused_counter = 3
	learned = captain.get_skill_exp(skill)
	captain.next_practice = 0
	blade.attack_obj(dummy, captain)
	TEST_ASSERT_EQUAL(captain.get_skill_exp(skill), learned, "a dummy teaches no more than Competent")
	TEST_ASSERT_EQUAL(known.unused_counter, 0, "practice still keeps the skill fresh")
	var/obj/item/pickaxe/pick = allocate(/obj/item/pickaxe)
	TEST_ASSERT_EQUAL(fighting_skill(pick), null, "a pick trains no fighting skill")

	// A bout: blows land and hurt nobody, and teach past a dummy's limit.
	TEST_ASSERT(captain.start_sparring(recruit), "two dwarves in the barracks can spar")
	TEST_ASSERT_EQUAL(recruit.spar_opponent(), captain, "both are in the bout")
	for(var/i in 1 to 40)
		captain.next_practice = 0
		captain.next_move = 0
		blade.attack(recruit, captain)
		captain.a_intent = INTENT_HARM
	TEST_ASSERT_EQUAL(recruit.health, recruit.maxHealth, "forty sparring blows hurt nobody")
	TEST_ASSERT(captain.get_skill_exp(skill) > learned, "a bout teaches past Competent")
	recruit.a_intent = INTENT_HARM
	recruit.next_practice = 0
	for(var/i in 1 to 30)
		recruit.next_practice = 0
		recruit.dna.species.harm(recruit, captain)
	TEST_ASSERT_EQUAL(captain.health, captain.maxHealth, "fists hurt nobody in a bout either")
	TEST_ASSERT(recruit.get_skill_exp(/datum/skill/melee/martial) > 0, "fists learn too")
	// Leaving the barracks ends it, and the blow under way is still held back.
	recruit.forceMove(locate(base.x + 5, base.y, base.z))
	blade.attack(recruit, captain)
	TEST_ASSERT_EQUAL(recruit.health, recruit.maxHealth, "the blow that ends the bout is held back")
	TEST_ASSERT(!captain.spar_partner && !recruit.spar_partner, "leaving the barracks ends the bout")
	TEST_ASSERT(!spar_exchange(captain, recruit, blade), "the next blow would be a real one")
	recruit.forceMove(locate(base.x + 1, base.y, base.z))

	// The order to train.
	TEST_ASSERT(fort.order_squad(captain, squad, SQUAD_ORDER_TRAIN), "the commander orders the squad to train")
	TEST_ASSERT_EQUAL(squad.barracks(), barracks, "it trains in the barracks")
	recruit.known_skills = list()
	var/datum/ai_controller/dwarf/controller = plan(recruit)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/strike_dummy) in controller.current_behaviors, "a beginner goes to the dummy")
	recruit.next_move = 0
	recruit.next_practice = 0
	recruit.forceMove(locate(base.x + 1, base.y + 1, base.z))
	var/datum/ai_behavior/dwarf_need/strike_dummy/strike = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/strike_dummy)
	TEST_ASSERT(strike.use(recruit, controller, dummy), "it strikes the dummy")
	TEST_ASSERT(recruit.get_skill_exp(/datum/skill/melee/martial) > 0, "and learns from it")
	recruit.set_level(/datum/skill/melee/martial, SKILL_LEVEL_ADEQUATE, TRUE)
	controller = plan(recruit)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/spar) in controller.current_behaviors, "with some skill it looks for a bout")
	TEST_ASSERT_EQUAL(recruit.spar_opponent(), captain, "with its comrade")
	squad.order = SQUAD_ORDER_STATION
	plan(recruit)
	TEST_ASSERT(!recruit.spar_partner && !captain.spar_partner, "another order ends the bout")
	squad.order = SQUAD_ORDER_TRAIN
	recruit.forceMove(locate(base.x + 5, base.y, base.z))
	controller = plan(recruit)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_march/onto) in controller.current_behaviors, "a soldier outside goes to the barracks")
	TEST_ASSERT(barracks.contains(controller.current_movement_target, storey), "onto one of its tiles")
	controller.CancelActions()

	// Archery.
	var/obj/structure/training/archery_target/target = allocate(/obj/structure/training/archery_target, locate(base.x + 4, base.y + 4, base.z))
	var/obj/item/gun/bow/bow = allocate(/obj/item/gun/bow)
	recruit.drop_all_held_items()
	recruit.put_in_active_hand(bow)
	recruit.forceMove(locate(base.x + 4, base.y + 1, base.z))
	recruit.next_practice = 0
	allocate(/obj/item/ammo_casing/caseless/bow_arrow, locate(base.x + 3, base.y + 4, base.z))
	controller = plan(recruit)
	var/obj/item/ammo_casing/arrow = controller.current_movement_target
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/take_ammo) in controller.current_behaviors, "an archer without arrows fetches one")
	var/datum/ai_behavior/dwarf_need/take_ammo/fetch = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/take_ammo)
	recruit.put_in_hands(allocate(/obj/item/ingot))
	TEST_ASSERT(istype(arrow) && fetch.use(recruit, controller, arrow), "it picks the arrow up, though both hands were full")
	TEST_ASSERT(recruit.is_holding(bow) && recruit.is_holding(arrow), "and keeps the bow")
	recruit.next_move = 0
	plan(recruit)
	TEST_ASSERT(LAZYACCESS(recruit.do_afters, bow), "it draws the bow")
	for(var/i in 1 to 100)
		if(bow.chambered)
			break
		sleep(1)
	recruit.next_move = 0
	recruit.next_practice = 0
	plan(recruit)
	for(var/i in 1 to 30)
		if(recruit.get_skill_exp(bow.ranged_skill) > 2)
			break
		sleep(1)
	TEST_ASSERT(recruit.get_skill_exp(bow.ranged_skill) > 2, "it shoots, and the hit teaches it more than the shot")
	TEST_ASSERT_EQUAL(target.obj_integrity, target.max_integrity, "arrows don't wear the target down")
	TEST_ASSERT(locate(/obj/item/ammo_casing/caseless/bow_arrow) in range(1, target), "the arrow lies by the target")
	recruit.drop_all_held_items()
	qdel(bow)

	// No barracks, no training.
	fort.remove_stockpile(barracks)
	fort.tick_order(squad)
	TEST_ASSERT_EQUAL(squad.order, SQUAD_ORDER_NONE, "without its barracks the squad stops training")
	TEST_ASSERT(!fort.order_squad(captain, squad, SQUAD_ORDER_TRAIN), "and can't be ordered to")

	// Patrol.
	TEST_ASSERT(!fort.order_squad(captain, squad, SQUAD_ORDER_PATROL), "a patrol needs a route")
	captain.forceMove(base)
	fort.add_patrol_spot(captain, squad)
	captain.forceMove(locate(base.x + 4, base.y, base.z))
	fort.add_patrol_spot(captain, squad)
	TEST_ASSERT(fort.order_squad(captain, squad, SQUAD_ORDER_PATROL), "with two spots the squad can patrol")
	TEST_ASSERT_EQUAL(squad.order_turf(), base, "it starts at the first")
	captain.forceMove(locate(base.x + 1, base.y, base.z))
	recruit.forceMove(locate(base.x + 5, base.y, base.z))
	fort.tick_order(squad)
	TEST_ASSERT_EQUAL(squad.order_turf(), base, "it waits for the others")
	recruit.forceMove(base)
	fort.tick_order(squad)
	TEST_ASSERT_EQUAL(squad.order_turf(), locate(base.x + 4, base.y, base.z), "and goes on once they are there")
	var/list/record = json_decode(json_encode(fort.squads_save_record(list())))
	fort.squads_load_record(record)
	squad = fort.squads[squad.id]
	TEST_ASSERT_EQUAL(length(squad.patrol), 2, "the route survives a save")
	TEST_ASSERT_EQUAL(squad.order, SQUAD_ORDER_PATROL, "and so does the order")

	// Kill.
	var/mob/living/simple_animal/hostile/troll/troll = allocate(/mob/living/simple_animal/hostile/troll, locate(base.x + 2, base.y + 1, base.z))
	troll.AIStatus = AI_OFF
	TEST_ASSERT(troll in fort.squad_targets(captain), "the commander sees the troll")
	TEST_ASSERT(!fort.order_squad(captain, squad, SQUAD_ORDER_KILL, recruit), "a dwarf of the fortress can't be marked")
	TEST_ASSERT(fort.order_squad(captain, squad, SQUAD_ORDER_KILL, troll), "the troll can")
	controller = plan(recruit)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_fight) in controller.current_behaviors, "the soldier attacks")
	TEST_ASSERT_EQUAL(controller.current_movement_target, troll, "the marked troll")
	controller.CancelActions()
	troll.death()
	fort.tick_order(squad)
	TEST_ASSERT_EQUAL(squad.order, SQUAD_ORDER_NONE, "the order ends with the troll")

/datum/unit_test/fortress_training/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	if(old_squads)
		fort.set_position(FORTRESS_POSITION_COMMANDER, null)
		fort.squads = old_squads
		QDEL_LIST(fort.stockpiles)
		fort.stockpiles = old_stockpiles
		fort.title = old_title
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
