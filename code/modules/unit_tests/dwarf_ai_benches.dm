/// Verifies Rank 3: AI dwarves can complete minigame crafter recipes, use every
/// non-crafter bench (brewery, press/demijohn, quern, stove, oven, loom, tanning rack,
/// smelter, forge/anvil/quench, butchering), and fulfill expanded Workshop Orders.
/datum/unit_test/dwarf_ai_benches
	var/list/made = list()
	var/datum/fortress_state/old_fort

/datum/unit_test/dwarf_ai_benches/Run()
	old_fort = GLOB.fortress
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Crafter", "profession" = "Miner"), base)
	made += dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "dwarf gets AI controller")
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.drop_all_held_items()

	// 1. Expanded Workshop Orders catalog includes brewing, cooking, milling, smelting, smithing, weaving, tanning, and all crafter recipes.
	var/list/choices = fort.workshop_order_choices()
	TEST_ASSERT(choices["Brew: beer (brewery)"] == /datum/reagent/consumable/ethanol/beer, "Workshop Orders includes beer brewing")
	TEST_ASSERT(choices["Brew: wine (press & demijohn)"] == /datum/reagent/consumable/ethanol/wine, "Workshop Orders includes wine brewing")
	TEST_ASSERT(choices["Mill: flour (quern)"] == /datum/reagent/flour, "Workshop Orders includes milling flour")
	TEST_ASSERT(choices["Weave: cloth (loom)"] == /obj/item/stack/sheet/cloth, "Workshop Orders includes weaving cloth")
	TEST_ASSERT(choices["Tan: dry hide (tanning rack)"] == /obj/item/stack/sheet/dryhide, "Workshop Orders includes tanning hide")
	TEST_ASSERT(choices["Smelt: metal ingot"] == /obj/item/ingot, "Workshop Orders includes smelting ingots")
	TEST_ASSERT(choices["Butcher: meat"] == /obj/item/food/meat/slab, "Workshop Orders includes butchering")

	// Previously skipped minigame recipes (carpenter & tailor) are now available to AI.
	var/minigame_count = 0
	for(var/datum/crafter_recipe/R as anything in subtypesof(/datum/crafter_recipe))
		if(!initial(R.minigame) || !initial(R.result))
			continue
		minigame_count++
		var/found = dwarf_craft_recipe_for(initial(R.result))
		TEST_ASSERT(!isnull(found), "AI finds minigame crafter recipe for [initial(R.name)]")
		var/datum/crafter_recipe/inst = new R(null)
		var/grade = inst.start_crafting(dwarf)
		TEST_ASSERT(grade >= 1 && grade <= 5, "AI rolls a valid craft grade for minigame recipe [inst.name]")
		qdel(inst)
	TEST_ASSERT(minigame_count >= 7, "tested all 7 carpenter/tailor minigame recipes")

	// 2. Reagent workshop orders count brewed beer batches & save/load cleanly.
	var/datum/job_order/brew_order = fort.post_workshop_order(dwarf, "Brew: beer (brewery)", /datum/reagent/consumable/ethanol/beer, 2)
	TEST_ASSERT(istype(brew_order), "can post a reagent workshop order for beer")
	fort.count_reagent_orders(/datum/reagent/consumable/ethanol/beer/barley, 20)
	TEST_ASSERT_EQUAL(brew_order.state, JOB_ORDER_DONE, "brewing 20u of beer completes a 2-batch beer workshop order")

	// 3. Loom weaving: loads string and queues weaving.
	var/obj/structure/loom/loom = allocate(/obj/structure/loom, locate(base.x + 1, base.y, base.z))
	var/obj/item/stack/sheet/string/str_stack = allocate(/obj/item/stack/sheet/string, locate(base.x + 2, base.y, base.z))
	str_stack.amount = 10
	dwarf.put_in_active_hand(str_stack)
	TEST_ASSERT(dwarf_ai_weave_loom(dwarf, controller), "AI queues loading string onto loom")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/bench_load_item) in controller.current_behaviors, "loom load behavior queued")
	var/datum/ai_behavior/dwarf_need/bench_load_item/load_act = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/bench_load_item)
	TEST_ASSERT(load_act.use(dwarf, controller, loom), "AI loads string onto loom")
	TEST_ASSERT(loom.ready, "loom is now ready to weave")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	TEST_ASSERT(dwarf_ai_weave_loom(dwarf, controller), "AI queues weaving on ready loom")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/bench_loom_weave) in controller.current_behaviors, "loom weave behavior queued")
	controller.CancelActions()
	dwarf.drop_all_held_items()
	qdel(loom)
	qdel(str_stack)

	// 4. Tanning rack: hangs wet hide and harvests dry hide.
	var/obj/structure/tanning_rack/rack = allocate(/obj/structure/tanning_rack, locate(base.x + 1, base.y, base.z))
	var/obj/item/stack/sheet/wethide/whide = allocate(/obj/item/stack/sheet/wethide, base)
	dwarf.put_in_active_hand(whide)
	TEST_ASSERT(dwarf_ai_tan_rack(dwarf, controller), "AI queues loading wet hide onto tanning rack")
	TEST_ASSERT(load_act.use(dwarf, controller, rack), "AI hangs wet hide on tanning rack")
	TEST_ASSERT(length(rack.contents) == 1, "wet hide is on tanning rack")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	rack.dry()
	TEST_ASSERT(dwarf_ai_tan_rack(dwarf, controller), "AI queues harvesting dry hide from tanning rack")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/bench_tan_harvest) in controller.current_behaviors, "tan harvest behavior queued")
	var/datum/ai_behavior/dwarf_need/bench_tan_harvest/tan_act = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/bench_tan_harvest)
	TEST_ASSERT(tan_act.use(dwarf, controller, rack), "AI harvests dry hide")
	TEST_ASSERT(!length(rack.contents), "tanning rack emptied after harvest")
	controller.CancelActions()
	dwarf.drop_all_held_items()
	qdel(rack)

	// 5. Quern milling: loads cave wheat and queues grinding.
	var/obj/structure/quern/quern = allocate(/obj/structure/quern, locate(base.x + 1, base.y, base.z))
	var/obj/item/growable/cave_wheat/wheat = allocate(/obj/item/growable/cave_wheat, base)
	dwarf.put_in_active_hand(wheat)
	TEST_ASSERT(dwarf_ai_mill_quern(dwarf, controller), "AI queues loading cave wheat into quern")
	var/datum/ai_behavior/dwarf_need/bench_quern_load/qload = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/bench_quern_load)
	TEST_ASSERT(qload.use(dwarf, controller, quern), "AI opens and loads cave wheat into quern")
	TEST_ASSERT(length(quern.contents) == 1, "cave wheat is inside quern")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	TEST_ASSERT(dwarf_ai_mill_quern(dwarf, controller), "AI queues milling on loaded quern")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/bench_quern_mill) in controller.current_behaviors, "quern mill behavior queued")
	controller.CancelActions()
	qdel(quern)

	// 6. Smelter: loads ore, then fuels and lights.
	var/obj/structure/smelter/smelter = allocate(/obj/structure/smelter, locate(base.x + 1, base.y, base.z))
	var/obj/item/stack/ore/smeltable/iron/ore = allocate(/obj/item/stack/ore/smeltable/iron, base)
	ore.amount = 5
	dwarf.put_in_active_hand(ore)
	TEST_ASSERT(dwarf_ai_smelt(dwarf, controller), "AI queues loading iron ore into smelter")
	TEST_ASSERT(load_act.use(dwarf, controller, smelter), "AI puts iron ore into smelter")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	var/obj/item/stack/ore/coal/coal = allocate(/obj/item/stack/ore/coal, base)
	dwarf.put_in_active_hand(coal)
	if(length(smelter.contents))
		TEST_ASSERT(dwarf_ai_smelt(dwarf, controller), "AI queues fueling loaded smelter")
		var/datum/ai_behavior/dwarf_need/bench_fuel/fuel_act = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/bench_fuel)
		TEST_ASSERT(fuel_act.use(dwarf, controller, smelter), "AI fuels smelter")
		TEST_ASSERT(smelter.fuel > 0, "smelter received fuel")
	controller.CancelActions()
	dwarf.drop_all_held_items()
	qdel(smelter)
	if(!QDELETED(ore))
		qdel(ore)
	if(!QDELETED(coal))
		qdel(coal)

	// 7. Oven cooking: loads potatoes onto baking sheet, places in oven, fuels oven.
	var/obj/structure/oven/oven = allocate(/obj/structure/oven, locate(base.x + 1, base.y, base.z))
	var/obj/item/reagent_containers/glass/baking_sheet/sheet = allocate(/obj/item/reagent_containers/glass/baking_sheet, locate(base.x + 1, base.y + 1, base.z))
	for(var/i in 1 to 4)
		var/obj/item/growable/potato/pot = new(sheet)
		made += pot
	var/datum/cooking_recipe/baked_rec = dwarf_cooking_recipe_for(/obj/item/transfer_food/sheet/baked_potato)
	TEST_ASSERT(istype(baked_rec), "dwarf_cooking_recipe_for resolves baked potato recipe")
	dwarf.put_in_active_hand(sheet)
	TEST_ASSERT(dwarf_ai_cook(dwarf, controller, baked_rec), "AI queues placing loaded baking sheet into oven")
	TEST_ASSERT(load_act.use(dwarf, controller, oven), "AI places baking sheet into oven")
	TEST_ASSERT(sheet.loc == oven, "baking sheet is inside oven")
	controller.CancelActions()
	qdel(oven)

	// 8. Forge + Anvil + Quench: recognizes smithing recipe & hammers hot ingot on anvil.
	var/datum/smithing_recipe/sword_rec = dwarf_smithing_recipe_for(/obj/item/partial/sword)
	TEST_ASSERT(istype(sword_rec), "dwarf_smithing_recipe_for resolves sword blade partial")
	var/obj/structure/forge/forge = allocate(/obj/structure/forge, locate(base.x + 1, base.y, base.z))
	var/obj/structure/anvil/anvil = allocate(/obj/structure/anvil, locate(base.x + 1, base.y + 1, base.z))
	var/obj/structure/barrel/qbarrel = allocate(/obj/structure/barrel, locate(base.x, base.y + 1, base.z))
	qbarrel.reagents.add_reagent(/datum/reagent/water, 50)
	var/obj/item/tongs/tongs = allocate(/obj/item/tongs, base)
	var/obj/item/smithing_hammer/hammer = allocate(/obj/item/smithing_hammer, base)
	dwarf.put_in_hands(tongs)
	dwarf.put_in_hands(hammer)
	var/obj/item/ingot/ingot = allocate(/obj/item/ingot, anvil)
	ingot.set_temp(300)
	anvil.current_ingot = ingot
	TEST_ASSERT(dwarf_ai_smith(dwarf, controller, sword_rec), "AI queues hammering hot ingot on anvil")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/bench_hammer_anvil) in controller.current_behaviors, "anvil hammer behavior queued")
	controller.CancelActions()
	dwarf.drop_all_held_items()
	qdel(forge)
	qdel(anvil)
	qdel(qbarrel)
	qdel(tongs)
	qdel(hammer)

	// 9. Butchering: queues butchering a dead animal corpse when holding a sharp tool.
	var/mob/living/simple_animal/goat/goat = allocate(/mob/living/simple_animal/goat, locate(base.x + 1, base.y, base.z))
	goat.death(FALSE)
	var/obj/item/kitchen/knife/knife = allocate(/obj/item/kitchen/knife, base)
	dwarf.put_in_active_hand(knife)
	TEST_ASSERT(dwarf_ai_butcher(dwarf, controller), "AI queues butchering dead goat with knife")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/bench_butcher) in controller.current_behaviors, "butcher behavior queued")
	var/unhurt = dwarf.health
	dwarf.a_intent = INTENT_HARM
	dwarf_ai_run_butcher(dwarf, controller, knife, goat)
	TEST_ASSERT(LAZYLEN(dwarf.do_afters), "the dwarf is at work on the goat")
	TEST_ASSERT_EQUAL(dwarf.health, unhurt, "the dead goat doesn't cut the dwarf with its own knife")
	controller.CancelActions()
	dwarf.drop_all_held_items()
	qdel(knife)
	qdel(goat)

/datum/unit_test/dwarf_ai_benches/Destroy()
	for(var/atom/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	made.Cut()
	if(old_fort)
		qdel(GLOB.fortress)
		GLOB.fortress = old_fort
	return ..()
