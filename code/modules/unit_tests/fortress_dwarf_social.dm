/// Dwarf AI, phase 6: an idle AI dwarf prays in a temple, then goes to the tavern and
/// stays a while; two dwarves there grow a bond; a dwarf that worked too long goes
/// out before work; a visitor comes to a furnished tavern, performs for the dwarves
/// there, is not a fortress dwarf, and leaves when its stay is over.
/datum/unit_test/fortress_dwarf_social
	var/list/made = list()
	var/list/old_piles
	var/list/old_bonds
	var/old_next_visitor
	var/list/old_visitors

/datum/unit_test/fortress_dwarf_social/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	SSfortress.can_fire = FALSE // its own half-minute round would have the tavern's company talk once more
	old_piles = fort.stockpiles
	old_bonds = fort.bonds
	old_next_visitor = fort.next_visitor
	old_visitors = fort.visitors
	fort.stockpiles = list()
	fort.bonds = list()
	fort.visitors = list()
	var/turf/base = run_loc_floor_bottom_left

	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Merry", "profession" = "Miner"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "the dwarf is run by the AI")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL

	// Nowhere to go: the dwarf just potters about.
	plan(controller, TRUE)
	TEST_ASSERT(!(locate(/datum/ai_behavior/dwarf_need/visit) in controller.current_behaviors), "with no temple or tavern there is no outing")

	// A temple: it goes to pray first.
	var/datum/stockpile/temple = fort.add_stockpile("Shrine of Stone", FORTRESS_TEMPLE, base.x, base.y, base.z, 3, 1)
	plan(controller, TRUE)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/visit) in controller.current_behaviors, "an idle dwarf goes to the temple")
	var/turf/spot = controller.current_movement_target
	TEST_ASSERT(temple.contains(spot, storey_of(dwarf)), "it heads into the temple")
	var/datum/ai_behavior/dwarf_need/visit/visit = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/visit)
	dwarf.forceMove(spot)
	TEST_ASSERT(visit.use(dwarf, controller, spot), "it prays")
	TEST_ASSERT(!fort.prayer_ready(dwarf), "it has prayed")
	controller.CancelActions()
	fort.remove_stockpile(temple)

	// A furnished tavern: it goes in and stays.
	var/datum/stockpile/tavern = fort.add_stockpile("Mead Hall", FORTRESS_TAVERN, base.x, base.y, base.z, 3, 3)
	allocate(/obj/structure/table, locate(base.x + 2, base.y + 2, base.z))
	plan(controller, TRUE)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/visit) in controller.current_behaviors, "an idle dwarf goes to the tavern")
	spot = controller.current_movement_target
	TEST_ASSERT(tavern.contains(spot, storey_of(dwarf)), "it heads into the tavern")
	dwarf.forceMove(spot)
	TEST_ASSERT(visit.use(dwarf, controller, spot), "it settles in")
	controller.CancelActions()
	plan(controller)
	TEST_ASSERT(!length(controller.current_behaviors), "it stays in the tavern a while")

	// A second dwarf in the tavern: talking there grows a bond, doubled in the tavern
	// and doubled again for the same migrant wave.
	var/mob/living/carbon/human/friend = embark_make_dwarf(list("name" = "Urist Friend", "profession" = "Mason"), locate(base.x + 1, base.y, base.z))
	made += friend
	fortress_wake_dwarf(friend)
	// Personalities that clash start a grudge instead, so these two are alike.
	var/datum/personality_profile/nature = friend.ensure_personality()
	nature.facets = dwarf.ensure_personality().facets.Copy()
	fort.bonds = list() // a round that was already going may have had them talk
	fort.check_relationships()
	TEST_ASSERT_EQUAL(fort.bond_between(dwarf.real_name, friend.real_name), 4, "two dwarves of one wave talking in the tavern grow a bond four times as fast")

	// Out of the tavern, after long work, it drops work to go out.
	controller.blackboard["dwarf_tavern_until"] = 0
	controller.blackboard["dwarf_social_at"] = world.time - 31 MINUTES
	TEST_ASSERT(dwarf_ai_social(dwarf, controller, overdue_only = TRUE), "a dwarf that worked too long goes out")
	controller.CancelActions()
	controller.blackboard["dwarf_social_at"] = world.time
	TEST_ASSERT(!dwarf_ai_social(dwarf, controller, overdue_only = TRUE), "a dwarf just back from an outing works")

	// A visitor comes to the tavern and performs.
	var/mob/living/carbon/human/visitor = fort.visitor_arrive(list("civ" = "The Test Hold", "race" = "dwarf"), tavern, "bard")
	TEST_ASSERT(istype(visitor), "a visitor comes")
	made += visitor
	TEST_ASSERT(locate(/obj/item/lute) in visitor.held_items, "a bard holds a lute")
	TEST_ASSERT(tavern.contains(get_turf(visitor), storey_of(visitor)), "the visitor turns up in the tavern")
	TEST_ASSERT(!(visitor in GLOB.dwarf_list), "a visitor is not a fortress dwarf")
	TEST_ASSERT(visitor in fort.visitors, "the fortress knows its visitor")
	TEST_ASSERT(fort.visitor_perform(visitor), "the visitor performs for the dwarves in the tavern")
	var/datum/component/mood/mood = dwarf.GetComponent(/datum/component/mood)
	if(mood)
		TEST_ASSERT(mood.mood_events["tavern_performance"], "the performance cheers the dwarves")
	var/mob/living/carbon/human/elf = fort.visitor_arrive(list("civ" = "The Silver Groves", "race" = "elf"), tavern, "poet")
	made += elf
	TEST_ASSERT(istype(elf) && iself(elf), "an elf visitor is an elf")
	TEST_ASSERT(!(elf in GLOB.dwarf_list), "and no dwarf of the fortress")
	visitor.visitor_info["leaves_at"] = world.time
	var/old_rest = fort.petition_rests["residency"]
	fort.petition_rests["residency"] = INFINITY // it doesn't ask to live here (fortress_petitions)
	fort.check_visitors()
	fort.petition_rests["residency"] = old_rest
	TEST_ASSERT(QDELETED(visitor), "the visitor leaves when its stay is over")
	TEST_ASSERT(!(visitor in fort.visitors), "and the fortress forgets it")

	// The visitor clock is saved.
	fort.next_visitor = 77
	var/list/record = list()
	fort.visitors_save_record(record)
	fort.next_visitor = 0
	fort.visitors_load_record(json_decode(json_encode(record)))
	TEST_ASSERT_EQUAL(fort.next_visitor, 77, "the next visitor's time survives a save")
	fort.remove_stockpile(tavern)

/datum/unit_test/fortress_dwarf_social/proc/plan(datum/ai_controller/dwarf/controller, outing_due = FALSE)
	// The test cancels each behavior by hand, which marks its target as out of reach.
	controller.blackboard["dwarf_failed"] = list()
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	if(outing_due)
		controller.blackboard["dwarf_social_at"] = world.time - 6 MINUTES
	controller.SelectBehaviors(1)

/datum/unit_test/fortress_dwarf_social/Destroy()
	SSfortress.can_fire = TRUE
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/datum/stockpile/S as anything in fort.stockpiles.Copy())
		fort.remove_stockpile(S)
	fort.stockpiles = old_piles
	fort.bonds = old_bonds
	fort.next_visitor = old_next_visitor
	fort.visitors = old_visitors
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
