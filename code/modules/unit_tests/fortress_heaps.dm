/// Crops don't pile up without end: dwarves the AI runs stop picking at CROP_PLENTY, harvests stop at the limits,
/// rotten crops fall to dust, a dwarf looks at a few of a heap only, and old heaps don't come back from a save.
/datum/unit_test/fortress_heaps
	var/list/made = list()
	var/list/old_items
	var/list/old_kept

/datum/unit_test/fortress_heaps/Run()
	var/pod = /obj/item/growable/sweet_pod
	var/seed = /obj/item/growable/seeds/sweet_pod
	var/turf/base = run_loc_floor_bottom_left
	var/turf/spot = locate(base.x + 2, base.y + 2, base.z)
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Heaper", "profession" = "Farmer"), base)
	made += dwarf
	fortress_wake_dwarf(dwarf)
	// They would have the dwarf do something else in the middle of its work.
	SSfortress.can_fire = FALSE
	SSai_controllers.can_fire = FALSE
	dwarf_ai_take(dwarf)
	dwarf.set_body_position(STANDING_UP)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	old_kept = GLOB.growables_kept
	GLOB.growables_kept = alist()

	// Counting.
	var/obj/item/growable/sweet_pod/one = new(spot)
	TEST_ASSERT_EQUAL(GLOB.growables_kept[pod], 1, "a new pod counts")
	qdel(one)
	TEST_ASSERT_EQUAL(GLOB.growables_kept[pod], 0, "a pod that is gone doesn't")

	// Picking.
	var/obj/structure/farm_plot/muddy/plot = allocate(/obj/structure/farm_plot/muddy, locate(base.x + 1, base.y + 1, base.z))
	var/obj/structure/plant/garden/perennial/sweet_pod/plant = new(plot.loc)
	plot.take_plant(plant)
	plant.growthstage = plant.growthstages
	plant.harvestable = TRUE
	TEST_ASSERT(dwarf_ai_farm(dwarf, controller), "a farmer picks a ripe crop")
	controller.CancelActions()
	GLOB.growables_kept[pod] = CROP_PLENTY
	TEST_ASSERT(!dwarf_ai_farm(dwarf, controller), "a farmer leaves the crop while there is plenty of it")
	GLOB.growables_kept[pod] = CROP_LIMIT - 1
	GLOB.growables_kept[seed] = SEED_LIMIT
	dwarf.adjust_experience(/datum/skill/farming, SKILL_EXP_LEGEND, TRUE) // quick, and a rich harvest
	TEST_ASSERT(plant.harvest(dwarf), "somebody else may still harvest")
	TEST_ASSERT(GLOB.growables_kept[pod] == CROP_LIMIT, "a harvest stops at the limit of a crop")
	TEST_ASSERT_EQUAL(GLOB.growables_kept[seed], SEED_LIMIT, "a harvest stops at the limit of its seeds")
	for(var/obj/item/growable/left in base)
		qdel(left)

	// Too many things of all kinds: no more is made.
	var/obj/structure/plant/tree/tree = allocate(/obj/structure/plant/tree/towercap, locate(base.x + 2, base.y, base.z))
	allocate(/obj/item/axe, locate(base.x + 1, base.y, base.z))
	TEST_ASSERT(GLOB.fortress.designate(get_turf(tree), 0, "chop"), "a tree is marked for felling")
	old_items = GLOB.world_items
	var/list/many = alist()
	for(var/i in 1 to FORTRESS_ITEM_LIMIT)
		many[i] = TRUE
	GLOB.world_items = many
	dwarf_ai_work(dwarf, controller)
	TEST_ASSERT(!length(controller.current_behaviors), "with too many things about nobody gathers more")
	GLOB.world_items = old_items
	old_items = null
	TEST_ASSERT(dwarf_ai_work(dwarf, controller), "with fewer the work goes on")
	controller.CancelActions()

	// Looking.
	GLOB.growables_kept = alist()
	for(var/i in 1 to 60)
		made += new pod(spot)
		made += new seed(spot)
	var/looked = 0
	for(var/obj/item/growable/found in dwarf_ai_supply_candidates(dwarf))
		looked++
	TEST_ASSERT(looked > 0 && looked <= 20, "of a heap of 120 a dwarf considers a few ([looked])")

	// Rotting.
	var/datum/fortress_state/fort = GLOB.fortress
	one = new(spot)
	one.rot()
	TEST_ASSERT_EQUAL(GLOB.growables_kept[pod], 60, "a rotten pod is no use to anybody")
	fort.last_food_age = world.time - (CROP_CRUMBLES - 10) MINUTES
	fort.check_food_decay()
	TEST_ASSERT(!QDELETED(one), "a rotten pod lies there for a while")
	fort.last_food_age = world.time - 11 MINUTES
	fort.check_food_decay()
	TEST_ASSERT(QDELETED(one), "then it falls to dust")

	// Loading.
	GLOB.growables_kept = alist()
	TEST_ASSERT_EQUAL(come_back(spot, pod, 120), CROP_HEAP, "a heap comes back from a save as a small one")
	TEST_ASSERT_EQUAL(come_back(spot, pod, 40, rotten = TRUE), CROP_HEAP_FEW, "a rotten one smaller still")
	TEST_ASSERT_EQUAL(come_back(spot, /obj/item/stick, 60), 60, "a heap of anything else comes back whole")
	GLOB.growables_kept[seed] = SEED_LIMIT
	TEST_ASSERT_EQUAL(come_back(spot, seed, 40), CROP_HEAP_FEW, "with plenty of seeds only a few of a heap come back")
	TEST_ASSERT_EQUAL(come_back(spot, seed, CROP_HEAP_FEW), CROP_HEAP_FEW, "what lies about in small numbers always does")

/// How many of count things of kind come back on T from a save.
/datum/unit_test/fortress_heaps/proc/come_back(turf/T, kind, count, rotten = FALSE)
	var/list/contents = list()
	for(var/i in 1 to count)
		contents += list(list("t" = "[kind]", "v" = rotten ? list("rotten" = TRUE) : list()))
	SSworld_save.load_cell(T, list("turf" = list("t" = "[T.type]"), "contents" = contents))
	. = 0
	for(var/obj/item/thing in T)
		if(thing.type == kind && !QDELETED(thing))
			.++
			qdel(thing)

/datum/unit_test/fortress_heaps/Destroy()
	SSfortress.can_fire = TRUE
	SSai_controllers.can_fire = TRUE
	if(old_items)
		GLOB.world_items = old_items
	for(var/key in GLOB.fortress.designations.Copy())
		GLOB.fortress.undesignate(key)
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	if(old_kept)
		GLOB.growables_kept = old_kept
	return ..()
