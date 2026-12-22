/// Dwarf AI, phase 1: unclaimed dwarves wake and look after themselves, players can
/// still claim them, danger comes before hunger, rotten food is left alone, and the
/// fortress setting and a member's "sleeps while away" choice put dwarves to sleep.
/datum/unit_test/fortress_dwarf_ai
	var/list/made = list()
	var/old_ai_work
	var/list/old_ai_rest

/datum/unit_test/fortress_dwarf_ai/Run()
	var/datum/embark_site/site = embark_site()
	old_ai_work = site.ai_work
	old_ai_rest = site.ai_rest.Copy()
	site.ai_work = TRUE
	site.ai_rest = list()

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Idle", "profession" = "Miner"), base)
	made += dwarf
	TEST_ASSERT(HAS_TRAIT(dwarf, TRAIT_KNOCKEDOUT), "an embark dwarf starts asleep")

	GLOB.fortress.check_dwarf_ai()
	TEST_ASSERT(istype(dwarf.ai_controller, /datum/ai_controller/dwarf), "an unclaimed dwarf is handed to the AI")
	TEST_ASSERT(!HAS_TRAIT_FROM(dwarf, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT), "the AI wakes it")
	TEST_ASSERT(dwarf_ai_running(dwarf), "the AI runs it")
	TEST_ASSERT_EQUAL(fortress_unclaimed_dwarf("Miner"), dwarf, "a working unclaimed dwarf can still be claimed")

	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	var/turf/beside = locate(base.x + 1, base.y, base.z)

	// Hungry, with rotten and fresh food in sight: it goes for the fresh food.
	dwarf.set_nutrition(NUTRITION_LEVEL_STARVING)
	var/obj/item/food/meat/rotten = allocate(/obj/item/food/meat, beside)
	rotten.rotten = TRUE
	TEST_ASSERT(!dwarf_ai_usable(dwarf, controller, rotten), "rotten food is left alone")
	var/obj/item/food/meat/fresh = allocate(/obj/item/food/meat, locate(base.x + 2, base.y, base.z))
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/eat) in controller.current_behaviors, "a hungry dwarf goes to eat")
	TEST_ASSERT_EQUAL(controller.current_movement_target, fresh, "it picks the fresh food")

	// A troll in sight comes first.
	controller.CancelActions()
	var/mob/living/simple_animal/hostile/troll/troll = allocate(/mob/living/simple_animal/hostile/troll, locate(base.x + 1, base.y + 1, base.z))
	troll.AIStatus = AI_OFF
	TEST_ASSERT_EQUAL(dwarf_ai_threat(dwarf), troll, "the troll is seen as a threat")
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_flee) in controller.current_behaviors, "the dwarf runs before it eats")
	// Caught by it, the dwarf hits back between steps.
	var/obj/item/pickaxe/pick = allocate(/obj/item/pickaxe)
	dwarf.put_in_active_hand(pick)
	dwarf.next_move = 0
	controller.blackboard["dwarf_threat"] = troll
	var/datum/ai_behavior/dwarf_flee/flee = locate() in controller.current_behaviors
	flee.perform(1, controller)
	TEST_ASSERT(dwarf.next_move > world.time, "a dwarf that is caught strikes back")
	controller.CancelActions()
	qdel(troll)

	// A bear led too far from where it took offence lets its prey go, until it is hurt.
	var/mob/living/simple_animal/hostile/bear/bear = allocate(/mob/living/simple_animal/hostile/bear, beside)
	bear.AIStatus = AI_OFF
	TEST_ASSERT(bear.CanAttack(dwarf), "a bear may attack a dwarf")
	bear.GiveTarget(dwarf)
	bear.chase_start = locate(base.x + 20, base.y, base.z)
	bear.Life(2, 1)
	TEST_ASSERT(!bear.target && !bear.CanAttack(dwarf), "a bear led too far gives up")
	bear.adjustHealth(1)
	TEST_ASSERT(bear.CanAttack(dwarf), "a hurt bear fights again")
	qdel(bear)

	// A player's dwarf whose player chose "sleeps while away".
	dwarf.fortress_owner = "dwarfaitestkey"
	TEST_ASSERT(dwarf_ai_allowed(dwarf), "a player's dwarf works while they are away by default")
	site.ai_rest = list("dwarfaitestkey")
	TEST_ASSERT(!dwarf_ai_allowed(dwarf), "a player who chose rest keeps their dwarf from working")
	dwarf.fortress_owner = null
	site.ai_rest = list()

	// The fortress lets unclaimed dwarves sleep.
	site.ai_work = FALSE
	GLOB.fortress.check_dwarf_ai()
	TEST_ASSERT(isnull(dwarf.ai_controller), "the AI lets go when unclaimed dwarves may not work")
	TEST_ASSERT(HAS_TRAIT_FROM(dwarf, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT), "the dwarf goes back to sleep")
	TEST_ASSERT_EQUAL(fortress_unclaimed_dwarf("Miner"), dwarf, "a sleeping dwarf can still be claimed")

	// The site reads both settings from fortress.json.
	var/datum/embark_site/read = new
	TEST_ASSERT(isnull(read.load(list("ai_work" = FALSE, "ai_rest" = list("somekey")))), "the site file takes the AI settings")
	TEST_ASSERT(!read.ai_work && ("somekey" in read.ai_rest), "the site keeps them")
	TEST_ASSERT(read.load(list("ai_rest" = list("Not A Ckey"))), "bad ckeys are refused")

/datum/unit_test/fortress_dwarf_ai/proc/plan(datum/ai_controller/dwarf/controller)
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/datum/unit_test/fortress_dwarf_ai/Destroy()
	var/datum/embark_site/site = embark_site()
	if(!isnull(old_ai_work))
		site.ai_work = old_ai_work
		site.ai_rest = old_ai_rest
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
