/// One dwarf the AI runs makes the fortress's first iron pick of a bar, planks and grain, with nothing burning anywhere:
/// it cuts sticks, binds and lights a torch, forges the head and puts the pick together.
/datum/unit_test/fortress_first_pick
	var/datum/fortress_state/old_fort
	var/mob/living/carbon/human/dwarf

/datum/unit_test/fortress_first_pick/Run()
	old_fort = GLOB.fortress
	SSfortress.can_fire = FALSE
	GLOB.fortress = new /datum/fortress_state
	var/turf/base = run_loc_floor_bottom_left
	for(var/obj/item/I in range(5, base))
		qdel(I)
	dwarf = embark_make_dwarf(list("name" = "Urist Smith", "profession" = "Blacksmith"), base)
	fortress_wake_dwarf(dwarf)
	dwarf_ai_take(dwarf)
	dwarf.drop_all_held_items()
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.adjust_experience(/datum/skill/smithing, 5000)
	dwarf.adjust_experience(/datum/skill/carpentry, 5000)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	controller.set_ai_status(AI_STATUS_OFF)

	allocate(/obj/structure/forge, locate(base.x + 2, base.y, base.z))
	allocate(/obj/structure/anvil, locate(base.x + 2, base.y + 2, base.z))
	allocate(/obj/structure/crafter/workbench, locate(base.x + 4, base.y, base.z))
	allocate(/obj/structure/crafter/carpenter_table, locate(base.x + 4, base.y + 3, base.z))
	var/obj/structure/barrel/barrel = allocate(/obj/structure/barrel, locate(base.x, base.y + 2, base.z))
	barrel.reagents.add_reagent(/datum/reagent/water, 50)
	var/turf/pile = locate(base.x + 1, base.y + 1, base.z)
	TEST_ASSERT(!dwarf_ai_lacks_tongs(dwarf, controller, /obj/item/pickaxe), "a blacksmith comes with tongs")
	for(var/obj/item/tongs/tongs in dwarf.GetAllContents() + range(10, base))
		qdel(tongs)
	TEST_ASSERT(dwarf_ai_lacks_tongs(dwarf, controller, /obj/item/pickaxe), "without tongs a pick is left to who has some")
	TEST_ASSERT(!dwarf_ai_lacks_tongs(dwarf, controller, /obj/item/statue/stone), "a statue isn't")
	for(var/path in list(/obj/item/tongs, /obj/item/smithing_hammer, /obj/item/growable/cave_wheat, /obj/item/growable/cave_wheat, /obj/item/log, /obj/item/log))
		allocate(path, pile)
	var/obj/item/stack/sheet/planks/planks = allocate(/obj/item/stack/sheet/planks, pile)
	planks.amount = 5
	var/obj/item/ingot/bar = allocate(/obj/item/ingot, pile)
	var/hardness = dwarf_ai_bar_hardness(bar)

	TEST_ASSERT(!dwarf_ai_lacks_tongs(dwarf, controller, /obj/item/pickaxe), "with tongs at hand anybody makes one")
	var/datum/job = new /datum/fortress_mandate
	var/list/done = list()
	var/obj/item/pickaxe/pick
	for(var/i in 1 to 80)
		pick = locate(/obj/item/pickaxe) in range(5, base)
		pick ||= locate(/obj/item/pickaxe) in dwarf
		if(pick)
			break
		controller.blackboard["dwarf_failed"] = list()
		if(!dwarf_ai_make(dwarf, controller, /obj/item/pickaxe, job))
			done += "nothing to do with [json_encode(dwarf.held_items)]"
			break
		for(var/datum/ai_behavior/behavior as anything in controller.current_behaviors)
			var/atom/target = controller.blackboard["dwarf_target"]
			var/turf/beside = get_turf(target)
			if(get_dist(dwarf, beside) > 1)
				for(var/turf/T in orange(1, beside))
					if(!T.is_blocked_turf(TRUE))
						dwarf.forceMove(T)
						break
			done += "[copytext("[behavior.type]", length("/datum/ai_behavior/dwarf_need/") + 1)] [target]"
			controller.set_ai_status(AI_STATUS_ON) // who the AI doesn't run gets the players' little game at the bench
			behavior.perform(1, controller, target)
			controller.set_ai_status(AI_STATUS_OFF)
			break
		for(var/wait in 1 to 600)
			if(controller.blackboard["dwarf_busy_until"] <= world.time)
				break
			sleep(1)
	TEST_ASSERT(pick, "no pick was made: [done.Join(", ")]")
	TEST_ASSERT(pick.hardness >= hardness, "the pick is as hard as the bar's metal ([hardness]), not [pick.hardness]")
	TEST_ASSERT(findtext(done.Join(", "), "bench_light_torch"), "the forge was lit with a torch of its own making: [done.Join(", ")]")
	qdel(job)
	for(var/obj/item/I in range(5, base))
		qdel(I)
	check_far_tools(base, controller)

/// Tongs out of sight are fetched, and those of a dead smith are taken off the body.
/datum/unit_test/fortress_first_pick/proc/check_far_tools(turf/base, datum/ai_controller/dwarf/controller)
	for(var/obj/item/tongs/worn in dwarf.GetAllContents())
		qdel(worn)
	dwarf.forceMove(base)
	var/datum/overseer/overseer = GLOB.fortress.overseer || new /datum/overseer
	GLOB.fortress.overseer = overseer
	overseer.smith_tools = list()
	var/obj/item/tongs/tongs = allocate(/obj/item/tongs, locate(base.x + 1, base.y + 1, base.z))
	tongs.invisibility = INVISIBILITY_ABSTRACT // as good as behind a wall
	TEST_ASSERT(!dwarf_ai_smith_tool(dwarf, controller, /obj/item/tongs), "tongs nobody sees or knows of aren't found")
	overseer.smith_tools = list(WEAKREF(tongs))
	TEST_ASSERT_EQUAL(dwarf_ai_smith_tool(dwarf, controller, /obj/item/tongs), tongs, "tongs known to lie in another room are")

	var/mob/living/carbon/human/dead = embark_make_dwarf(list("name" = "Urist Late", "profession" = "Blacksmith"), locate(base.x + 1, base.y, base.z))
	dead.death()
	TEST_ASSERT(locate(/obj/item/tongs) in dwarf_ai_left_on(dead), "a dead smith still has the tongs")
	TEST_ASSERT(dwarf_ai_tools_of_dead(dwarf, controller), "somebody goes to take them")
	controller.CancelActions()
	dwarf_ai_strip_tools(dwarf, controller, dead)
	TEST_ASSERT(!length(dwarf_ai_left_on(dead)), "nothing useful stays on the body")
	TEST_ASSERT(locate(/obj/item/tongs) in dead.loc, "the tongs lie beside it")
	qdel(dead)
	for(var/obj/item/I in range(5, base))
		qdel(I)

/datum/unit_test/fortress_first_pick/Destroy()
	SSfortress.can_fire = TRUE
	QDEL_NULL(dwarf)
	if(old_fort)
		qdel(GLOB.fortress)
		GLOB.fortress = old_fort
	return ..()
