/// Autonomous Dwarf Fortress architect, DF trade specialization, cross-storey wagon unloading,
/// blueprint building (including walls/floors), log-to-plank sawing, rock-to-brick chiseling,
/// empty wagon breakdown, underground muddy farm plot laying, crop weeding, damp-stone safety,
/// and room smoothing/engraving.
/datum/unit_test/dwarf_fort_builder
	var/list/made = list()
	var/datum/fortress_state/old_fort
	var/list/saved_wagons
	var/old_ai_work

/datum/unit_test/dwarf_fort_builder/Run()
	old_fort = GLOB.fortress
	var/datum/embark_site/site = embark_site()
	old_ai_work = site.ai_work
	site.ai_work = TRUE
	saved_wagons = GLOB.embark_wagons.Copy()
	GLOB.embark_wagons.Cut()

	var/datum/fortress_state/fort = new
	GLOB.fortress = fort

	var/turf/base = locate(max(12, run_loc_floor_bottom_left.x), max(12, run_loc_floor_bottom_left.y), run_loc_floor_bottom_left.z)
	for(var/turf/T as anything in RANGE_TURFS(22, base))
		for(var/atom/movable/AM as anything in T.contents.Copy())
			if(!istype(AM, /obj/effect/landmark))
				qdel(AM)
	var/obj/structure/embark_wagon/wagon = allocate(/obj/structure/embark_wagon, base)
	made += wagon

	// Seed a dummy storey piece so storey_map() is active during the unit test.
	var/obj/structure/storey/dug/seed_piece = allocate(/obj/structure/storey/dug, locate(3, 3, base.z), -2)
	made += seed_piece
	TEST_ASSERT(storey_map(), "storey_map() is active for fort builder test")

	// Spawn a Miner, Woodcutter, Mason, and Farmer in GLOB.dwarf_list.
	var/mob/living/carbon/human/miner = make_worker("Urist Miner", "Miner", list("mining" = SKILL_LEVEL_COMPETENT), locate(base.x + 1, base.y, base.z))
	var/mob/living/carbon/human/logger = make_worker("Urist Logger", "Woodcutter", list("logging" = SKILL_LEVEL_ADEQUATE, "carpentry" = SKILL_LEVEL_ADEQUATE), locate(base.x + 2, base.y, base.z))
	var/mob/living/carbon/human/mason = make_worker("Urist Mason", "Mason", list("masonry" = SKILL_LEVEL_ADEQUATE, "construction" = SKILL_LEVEL_ADEQUATE), locate(base.x + 1, base.y + 1, base.z))
	var/mob/living/carbon/human/farmer = make_worker("Urist Farmer", "Farmer", list("farming" = SKILL_LEVEL_ADEQUATE), locate(base.x + 2, base.y + 1, base.z))

	// 1. Adopting an existing player-dug entrance staircase (0 -> -1) near the wagon.
	var/turf/stair_spot = locate(base.x + 5, base.y, base.z)
	var/obj/structure/storey/dug/stair_foot = allocate(/obj/structure/storey/dug, stair_spot, -1)
	made += stair_foot
	var/obj/structure/storey/stairs/stairs = allocate(/obj/structure/storey/stairs, stair_spot, 0, -1)
	stairs.setDir(WEST)
	made += stairs

	// Damp-stone hazard check: put underground water at (stair_spot.x + 3, stair_spot.y - 5) and verify adjacent rock is refused.
	var/turf/wet_turf = locate(stair_spot.x + 3, stair_spot.y - 8, stair_spot.z)
	var/obj/structure/storey/dug/wet_cell = storey_place_cell(wet_turf, -1, "~", "e")
	made += wet_cell
	TEST_ASSERT(!fort.fort_tile_safe_to_dig(locate(wet_turf.x - 1, wet_turf.y - 1, wet_turf.z), -1), "damp-stone check refuses rock diagonally adjacent to underground water")

	// Run check_fort_plan(): adopts player stairs and marks Phase 1 designations on storey -1.
	fort.check_fort_plan()
	TEST_ASSERT_EQUAL(fort.fort_stair_turf, stair_spot, "fort planner adopts nearby player-dug entrance staircase")
	TEST_ASSERT_EQUAL(fort.fort_landing_dir, WEST, "fort planner preserves staircase top-landing direction")
	TEST_ASSERT_EQUAL(fort.fort_stage, 1, "fort planner enters stage 1")
	TEST_ASSERT(length(fort.designations) > 10, "fort planner marks Phase 1 underground rock designations on storey -1")

	// 2. DF trade specialization: Miner prioritizes rock digging even when a tree designation exists, while Woodcutter takes the tree.
	var/turf/tree_spot = locate(base.x - 2, base.y + 2, base.z)
	var/obj/structure/plant/tree/towercap/tree = allocate(/obj/structure/plant/tree/towercap, tree_spot)
	made += tree
	fort.designate(tree_spot, 0, DESIGNATE_CHOP)

	var/datum/ai_controller/dwarf/miner_ctrl = miner.ai_controller
	var/datum/ai_controller/dwarf/logger_ctrl = logger.ai_controller
	var/datum/ai_controller/dwarf/mason_ctrl = mason.ai_controller
	var/datum/ai_controller/dwarf/farmer_ctrl = farmer.ai_controller

	plan(miner_ctrl)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/dig) in miner_ctrl.current_behaviors, "Miner prioritizes underground rock designation over tree chopping")
	TEST_ASSERT_EQUAL(miner_ctrl.blackboard["dwarf_target_storey"], -1, "Miner targets rock storey -1")
	miner_ctrl.CancelActions()

	plan(logger_ctrl)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/chop) in logger_ctrl.current_behaviors, "Woodcutter prioritizes tree-felling designation")
	logger_ctrl.CancelActions()
	fort.undesignate(designation_key(tree_spot, 0))
	qdel(tree)

	// 3. Simulate Miners completing Phase 1 & Phase 2 excavation and verify segregated stockpiles + core workshop blueprints.
	excavate_marked(fort)
	fort.check_fort_plan()
	TEST_ASSERT(fort.stockpile_named("Larder")?.kind == "food", "Phase 1 creates dedicated underground food stockpile")
	TEST_ASSERT(fort.stockpile_named("Cellar")?.kind == "drink", "Phase 1 creates dedicated underground drink stockpile")
	TEST_ASSERT(fort.stockpile_named("Timber and Stone")?.kind == "stone and wood", "Phase 1 segregates stone and wood from general stockpiles")
	TEST_ASSERT(fort.stockpile_named("Storehouse")?.kind == STOCKPILE_ANYTHING, "Phase 1 creates underground general storehouse")
	TEST_ASSERT(fort.fort_stage >= 2, "fort planner advances to stage 2 after Phase 1 chambers are dug")

	excavate_marked(fort)
	fort.check_fort_plan()
	TEST_ASSERT(fort.fort_count_planned_or_built(/obj/structure/crafter/carpenter_table, /obj/structure/blueprint/large/carpenters_table, base.z) >= 1, "Phase 2 places carpenter's table blueprint")
	TEST_ASSERT(fort.fort_count_planned_or_built(/obj/structure/crafter/workbench, /obj/structure/blueprint/large/workbench, base.z) >= 1, "Phase 2 places workbench blueprint")

	// 4. Cross-storey wagon unloading from storey -1: dwarf underground still sees loaded wagon crate on storey 0!
	var/obj/structure/closet/crate/wooden/wcrate = allocate(/obj/structure/closet/crate/wooden, locate(base.x, base.y + 2, base.z))
	wcrate.name = "wagon crate"
	made += wcrate
	var/obj/item/growable/plump_helmet/shroom1 = new(wcrate)
	var/obj/item/growable/plump_helmet/shroom2 = new(wcrate)
	made += shroom1
	made += shroom2
	var/datum/stockpile/larder = fort.stockpile_named("Larder")
	TEST_ASSERT(istype(larder), "Larder exists on storey -1")
	var/turf/larder_turf = larder.turfs()[1]
	farmer.forceMove(larder_turf)
	farmer.set_storey(-1)
	TEST_ASSERT(dwarf_ai_haul_goods(farmer, farmer_ctrl), "dwarf on storey -1 detects remaining supplies in surface wagon crate on storey 0")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/haul_pick) in farmer_ctrl.current_behaviors, "queues cross-storey haul_pick back up to surface wagon crate")
	farmer_ctrl.CancelActions()
	qdel(shroom1)
	qdel(shroom2)
	for(var/obj/item/leftover in wcrate.contents.Copy())
		qdel(leftover)

	// 5. Raw material supply chain: sawing logs into planks, chiseling rough stone into bricks, and breaking up empty embark wagon.
	logger.forceMove(locate(base.x + 1, base.y, base.z))
	logger.set_storey(0)
	var/obj/item/log/pine_log = allocate(/obj/item/log, locate(base.x + 2, base.y, base.z))
	made += pine_log
	TEST_ASSERT(dwarf_ai_saw_planks(logger, logger_ctrl), "Woodcutter queues sawing log into planks when plank stock is low")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fort_saw_log) in logger_ctrl.current_behaviors, "fort_saw_log behavior queued")
	logger_ctrl.CancelActions()
	qdel(pine_log)

	// With wcrate now empty and stockpiles active, Woodcutter queues breaking down the empty embark wagon for logs.
	TEST_ASSERT(dwarf_ai_break_empty_wagon(logger, logger_ctrl), "Woodcutter queues breaking up empty embark wagon once crates are unloaded")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fort_break_wagon) in logger_ctrl.current_behaviors, "fort_break_wagon behavior queued")
	logger_ctrl.CancelActions()

	// Mason chisels rough mined rock into stone bricks on storey -1.
	mason.forceMove(larder_turf)
	mason.set_storey(-1)
	var/obj/item/stack/ore/stone/stone/rough_rock = storey_new(/obj/item/stack/ore/stone/stone, larder_turf, -1)
	made += rough_rock
	TEST_ASSERT(dwarf_ai_chisel_bricks(mason, mason_ctrl), "Mason queues chiseling rough rock into stone brick")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fort_chisel_rock) in mason_ctrl.current_behaviors, "fort_chisel_rock behavior queued")
	mason_ctrl.CancelActions()
	qdel(rough_rock)

	// 6. Cross-storey blueprint discovery & wall/floor blueprint material support.
	var/turf/wall_spot = fort.fort_rel_turf(3, 1)
	var/obj/structure/blueprint/wall/wall_bp = storey_new(/obj/structure/blueprint/wall, wall_spot, -1)
	made += wall_bp
	var/obj/item/stack/sheet/stone/bricks = allocate(/obj/item/stack/sheet/stone, locate(base.x + 1, base.y + 1, base.z), 4)
	made += bricks
	mason.forceMove(locate(base.x + 1, base.y + 1, base.z))
	mason.set_storey(0)
	mason.put_in_hands(bricks)
	// Clear prior blueprints temporarily so wall_bp is selected deterministically.
	for(var/obj/structure/blueprint/other_bp as anything in GLOB.fortress_blueprints.Copy())
		if(other_bp != wall_bp)
			qdel(other_bp)
	TEST_ASSERT(dwarf_ai_build_blueprint(mason, mason_ctrl), "surface Mason finds underground wall blueprint across storeys")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/blueprint_add) in mason_ctrl.current_behaviors, "Mason queues adding carried bricks to wall blueprint")
	mason.forceMove(get_step(wall_spot, WEST) || wall_spot)
	mason.set_storey(-1)
	var/datum/ai_behavior/dwarf_need/blueprint_add/badd = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/blueprint_add)
	TEST_ASSERT(badd.use(mason, mason_ctrl, wall_bp), "wall blueprint accepts stone bricks from AI Mason")
	TEST_ASSERT(wall_bp.can_build(mason), "wall blueprint has all 4 required bricks")
	mason_ctrl.CancelActions()
	qdel(wall_bp)

	// 7. Underground muddy farm plot laying from dirt stack + crop weeding with hoe.
	var/list/fspots = fort.fort_farm_spots()
	TEST_ASSERT(length(fspots) >= 4, "Phase 2 dug chamber provides underground farm plot spots")
	var/turf/fspot = fspots[1]
	farmer.drop_all_held_items()
	var/obj/item/hoe/hoe = allocate(/obj/item/hoe, base)
	made += hoe
	var/obj/item/stack/dirt/mud = storey_new(/obj/item/stack/dirt, fspot, -1)
	mud.amount = 5
	made += mud
	farmer.forceMove(fspot)
	farmer.set_storey(-1)
	farmer.put_in_hands(mud)
	TEST_ASSERT(dwarf_ai_lay_farm_plots(farmer, farmer_ctrl), "Farmer with 5 dirt queues laying underground muddy farm plot")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fort_lay_plot) in farmer_ctrl.current_behaviors, "fort_lay_plot behavior queued")
	farmer_ctrl.CancelActions()

	var/obj/structure/farm_plot/muddy/mplot = storey_new(/obj/structure/farm_plot/muddy, fspot, -1)
	made += mplot
	var/obj/structure/plant/garden/crop/plump_helmet/crop = storey_new(/obj/structure/plant/garden/crop/plump_helmet, fspot, -1)
	made += crop
	mplot.take_plant(crop)
	crop.harvestable = FALSE
	crop.dead = FALSE
	mplot.weeded = FALSE
	farmer.drop_all_held_items()
	farmer.put_in_hands(hoe)
	farmer.forceMove(locate(base.x + 2, base.y + 1, base.z))
	farmer.set_storey(0)
	TEST_ASSERT(dwarf_ai_farm(farmer, farmer_ctrl), "surface Farmer detects unweeded underground farm plot across storeys")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/farm_weed) in farmer_ctrl.current_behaviors, "Farmer queues weeding growing underground crop with hoe")
	farmer_ctrl.CancelActions()

	// 8. Phase 3 bedrooms, tavern & temple + Mason floor smoothing and save/load round-trip.
	excavate_marked(fort)
	fort.check_fort_plan()
	excavate_marked(fort)
	fort.check_fort_plan()
	TEST_ASSERT(fort.fort_stage >= 3, "fort planner advances to stage 3 (tavern, temple, and bedrooms)")
	var/has_tavern = FALSE
	var/has_temple = FALSE
	var/bedroom_count = 0
	for(var/datum/stockpile/S as anything in fort.stockpiles)
		if(S.kind == FORTRESS_TAVERN)
			has_tavern = TRUE
		else if(S.kind == FORTRESS_TEMPLE)
			has_temple = TRUE
		else if(S.kind == FORTRESS_BEDROOM)
			bedroom_count++
	TEST_ASSERT(has_tavern, "Phase 3 marks underground tavern hall")
	TEST_ASSERT(has_temple, "Phase 3 marks underground temple shrine")
	TEST_ASSERT(bedroom_count >= 4, "Phase 3 carves and zones private bedrooms for population")

	// Clear pending stone blueprints so Mason proceeds to floor smoothing in the tavern/rooms.
	for(var/obj/structure/blueprint/pending as anything in GLOB.fortress_blueprints.Copy())
		qdel(pending)
	mason.drop_all_held_items()
	var/obj/item/chisel/chisel = allocate(/obj/item/chisel, larder_turf)
	chisel.set_storey(-1)
	made += chisel
	mason.forceMove(larder_turf)
	mason.set_storey(-1)
	mason.put_in_hands(chisel)
	TEST_ASSERT(dwarf_ai_smooth_or_engrave(mason, mason_ctrl), "Mason queues smoothing rough cave rock floor in underground rooms")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fort_masonry_floor) in mason_ctrl.current_behaviors, "fort_masonry_floor behavior queued")
	mason_ctrl.CancelActions()

	// Save & load record preserves auto_fort, fort_stage, fort_stair_turf, and axes.
	fort.auto_fort = FALSE
	var/list/saved_rec = list()
	fort.fort_plan_save_record(saved_rec)
	var/datum/fortress_state/restored = new
	restored.fort_plan_load_record(saved_rec)
	TEST_ASSERT(!restored.auto_fort, "auto_fort pause state persists across save/load")
	TEST_ASSERT_EQUAL(restored.fort_stair_turf, stair_spot, "fort_stair_turf persists across save/load")
	TEST_ASSERT_EQUAL(restored.fort_axis_dir, fort.fort_axis_dir, "fort_axis_dir persists across save/load")
	TEST_ASSERT_EQUAL(restored.fort_stage, fort.fort_stage, "fort_stage persists across save/load")
	qdel(restored)

/datum/unit_test/dwarf_fort_builder/proc/make_worker(dname, prof, list/skills, turf/T)
	var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = dname, "profession" = prof, "skills" = skills), T)
	made += H
	GLOB.dwarf_list |= H
	dwarf_ai_take(H)
	H.set_body_position(STANDING_UP)
	H.set_nutrition(NUTRITION_LEVEL_FULL)
	H.hydration = HYDRATION_LEVEL_NORMAL
	return H

/datum/unit_test/dwarf_fort_builder/proc/excavate_marked(datum/fortress_state/fort)
	for(var/key in fort.designations.Copy())
		var/list/spot = fort.designation_spot_cached(key)
		if(spot && fort.designations[key] == DESIGNATE_DIG && STOREY_IS_ROCK(spot[2]))
			var/turf/T = spot[1]
			if(!storey_dug(T, spot[2]))
				made += storey_place_cell(T, spot[2], ".", "e")
			fort.undesignate(key)

/datum/unit_test/dwarf_fort_builder/proc/plan(datum/ai_controller/dwarf/controller)
	controller.blackboard["dwarf_failed"] = list()
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/datum/unit_test/dwarf_fort_builder/Destroy()
	var/datum/embark_site/site = embark_site()
	if(!isnull(old_ai_work))
		site.ai_work = old_ai_work
	if(saved_wagons)
		GLOB.embark_wagons = saved_wagons
	for(var/obj/structure/blueprint/bp as anything in GLOB.fortress_blueprints.Copy())
		if(!QDELETED(bp))
			qdel(bp)
	if(old_fort)
		var/datum/fortress_state/temp = GLOB.fortress
		GLOB.fortress = old_fort
		if(temp && temp != old_fort)
			for(var/datum/stockpile/S as anything in temp.stockpiles.Copy())
				temp.remove_stockpile(S)
			for(var/key in temp.designations.Copy())
				temp.undesignate(key)
			qdel(temp)
	for(var/atom/movable/A as anything in made)
		if(ismob(A))
			GLOB.dwarf_list -= A
		if(!QDELETED(A))
			qdel(A)
	return ..()

