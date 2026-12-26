/// Dwarf AI, phase 3 farming: an AI dwarf fetches seeds that fit an empty plot and
/// sows it, harvests a ripe crop, and clears a dead one.
/datum/unit_test/fortress_dwarf_farming
	var/list/made = list()

/datum/unit_test/fortress_dwarf_farming/Run()
	if(GLOB.fortress.is_winter())
		return // sowing waits for spring on the surface
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Farmer", "profession" = "Farmer"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "the dwarf is run by the AI")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	for(var/obj/item/growable/seeds/carried in dwarf.GetAllContents())
		qdel(carried)

	var/obj/structure/farm_plot/muddy/plot = allocate(/obj/structure/farm_plot/muddy, locate(base.x + 1, base.y + 1, base.z))
	var/obj/item/growable/seeds/barley/wrong = allocate(/obj/item/growable/seeds/barley, locate(base.x + 1, base.y, base.z))
	TEST_ASSERT(!dwarf_farm_seeds_fit(wrong, plot), "surface seeds don't fit a muddy plot")
	var/obj/item/growable/seeds/plump_helmet/seeds = allocate(/obj/item/growable/seeds/plump_helmet, locate(base.x + 2, base.y, base.z))

	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fetch_tool) in controller.current_behaviors, "the farmer fetches seeds for the empty plot")
	TEST_ASSERT_EQUAL(controller.current_movement_target, seeds, "it fetches the seeds that fit")
	var/datum/ai_behavior/dwarf_need/fetch_tool/fetch = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/fetch_tool)
	TEST_ASSERT(fetch.use(dwarf, controller, seeds), "it picks the seeds up")
	controller.CancelActions()

	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/farm_sow) in controller.current_behaviors, "it goes to sow the plot")
	var/datum/ai_behavior/dwarf_need/farm_sow/sow = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/farm_sow)
	TEST_ASSERT(sow.use(dwarf, controller, plot), "it sows the plot")
	controller.CancelActions()
	var/obj/structure/plant/crop = plot.myplant
	TEST_ASSERT(crop, "a crop grows in the plot")

	crop.harvestable = TRUE
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/farm_harvest) in controller.current_behaviors, "it goes to harvest the ripe crop")
	TEST_ASSERT_EQUAL(controller.current_movement_target, crop, "it harvests the crop in the plot")
	controller.CancelActions()

	crop.harvestable = FALSE
	crop.dead = TRUE
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/farm_clear) in controller.current_behaviors, "it goes to clear the dead crop")
	var/datum/ai_behavior/dwarf_need/farm_clear/clear = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/farm_clear)
	TEST_ASSERT(clear.use(dwarf, controller, plot), "it clears the plot")
	controller.CancelActions()

	// A crop that comes back with a save finds the plot it grew in.
	var/obj/structure/plant/saved = allocate(/obj/structure/plant/garden/crop/plump_helmet, plot.loc)
	saved.find_plot()
	TEST_ASSERT_EQUAL(plot.myplant, saved, "the plot has its saved crop again")
	qdel(saved)
	qdel(plot)
	seeds = allocate(/obj/item/growable/seeds/carrot, locate(base.x + 2, base.y, base.z))
	var/turf/ground = locate(base.x + 1, base.y + 1, base.z)
	var/old_ground = ground.type
	var/turf/open/floor/tilled/field = ground.ChangeTurf(/turf/open/floor/tilled)
	TEST_ASSERT(!dwarf_farm_seeds_fit(seeds, field), "a dry field takes no seeds from the AI")
	field.waterlevel = field.watermax
	TEST_ASSERT_EQUAL(dwarf_farm_seeds_fit(seeds, field), !!SSmapping.level_trait(field.z, ZTRAIT_ABOVE_GROUND), "a wet surface field takes surface seeds")
	field.ChangeTurf(old_ground)

	// Dirt on a floor below ground makes a muddy plot there.
	var/turf/cave = locate(base.x + 3, base.y + 3, base.z)
	made += storey_place_cell(cave, -1)
	var/obj/item/stack/dirt/dirt = allocate(/obj/item/stack/dirt, cave, 5)
	dwarf.forceMove(cave)
	dwarf.set_storey(-1)
	TEST_ASSERT(storey_lay_plot(cave, -1, dirt, dwarf), "5 dirt lay a plot in a cave")
	var/obj/structure/farm_plot/muddy/cave_plot = storey_locate_at(/obj/structure/farm_plot, cave, -1)
	TEST_ASSERT(istype(cave_plot), "a cave plot is muddy")
	made += cave_plot
	var/obj/item/growable/seeds/plump_helmet/spores = allocate(/obj/item/growable/seeds/plump_helmet, cave)
	dwarf.put_in_hands(spores)
	cave_plot.attackby(spores, dwarf)
	TEST_ASSERT_EQUAL(cave_plot.myplant?.storey, -1, "the crop grows on the plot's storey")
	dwarf.set_storey(0)

/datum/unit_test/fortress_dwarf_farming/proc/plan(datum/ai_controller/dwarf/controller)
	// The test cancels each behavior by hand, which marks its target as out of reach.
	controller.blackboard["dwarf_failed"] = list()
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/datum/unit_test/fortress_dwarf_farming/Destroy()
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()

/// Weeding a bed makes what grows in it ripen sooner, for a while.
/datum/unit_test/farm_plot_weeding

/datum/unit_test/farm_plot_weeding/Run()
	var/obj/structure/farm_plot/soil/plot = allocate(/obj/structure/farm_plot/soil, run_loc_floor_bottom_left)
	var/obj/structure/plant/garden/crop/turnip/crop = new(plot.loc)
	plot.take_plant(crop)
	allocated += crop
	TEST_ASSERT(isnull(crop.growth_modifiers?["weeded"]), "weeds slow a new crop")
	plot.weed()
	TEST_ASSERT(plot.weeded, "the bed is weeded")
	TEST_ASSERT(crop.growth_modifiers["weeded"] < 1, "and the crop grows faster")
	plot.weeds_grow()
	TEST_ASSERT(!plot.weeded && isnull(crop.growth_modifiers["weeded"]), "until the weeds are back")
