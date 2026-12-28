/// Clothes that wear out: how they wear, mending, tearing up, what dwarves think of it, saving.
/datum/unit_test/fortress_clothes
	var/turf/base
	var/mob/living/carbon/human/dwarf

/datum/unit_test/fortress_clothes/Destroy()
	SSfortress.can_fire = TRUE
	if(dwarf)
		dwarf.unequip_everything()
		QDEL_NULL(dwarf)
	return ..()

/// So the test needn't wait long. Thoughts and healing set it back.
/datum/unit_test/fortress_clothes/proc/hurry()
	dwarf.cached_multiplicative_actions_slowdown = 0.05

/datum/unit_test/fortress_clothes/Run()
	SSfortress.can_fire = FALSE
	base = run_loc_floor_bottom_left
	dwarf = embark_make_dwarf(list("name" = "Urist Threadbare", "profession" = "Miner"), base)
	fortress_wake_dwarf(dwarf)
	dwarf.drop_all_held_items()
	test_wearing()
	test_blows()
	test_thoughts()
	test_mending()
	test_tearing()
	test_saving()

/datum/unit_test/fortress_clothes/proc/test_wearing()
	var/obj/item/clothing/tunic = dwarf.w_uniform
	var/obj/item/clothing/boots = dwarf.shoes
	TEST_ASSERT(istype(tunic, /obj/item/clothing/under/tunic) && istype(boots, /obj/item/clothing/shoes), "the dwarf comes in a tunic and boots")
	TEST_ASSERT(!tunic.wear_stage() && !findtext(tunic.get_examine_name(dwarf), "("), "which are new")
	var/new_value = fortress_item_value(tunic)
	// Two seasons of ordinary life do not even show.
	for(var/i in 1 to 60 / CLOTHES_CHECK_MINUTES)
		dwarf.wear_clothes(CLOTHES_CHECK_MINUTES)
	TEST_ASSERT(tunic.wear > 5 && !tunic.wear_stage(), "half a year hardly shows ([tunic.wear])")
	// The hardest life there is: five seasons must pass before the first replacement.
	tunic.wear = 0
	for(var/i in 1 to 150 / CLOTHES_CHECK_MINUTES)
		dwarf.rough_work = 99
		dwarf.note_rough_work(/datum/skill/mining)
		for(var/shower in 1 to 10)
			dwarf.soak_clothes()
		dwarf.wear_clothes(CLOTHES_CHECK_MINUTES)
	TEST_ASSERT(tunic.wear > 40 && tunic.wear < CLOTHES_REPLACE_AT + 10, "a hard life wears faster, but lasts several seasons ([tunic.wear])")
	dwarf.note_rough_work(/datum/skill/writing)
	TEST_ASSERT(!dwarf.rough_work, "writing is not rough work")
	dwarf.adjust_experience(/datum/skill/mining, 1)
	TEST_ASSERT(dwarf.rough_work, "mining is")
	dwarf.rough_work = 0

	tunic.wear = CLOTHES_TATTERED_AT
	tunic.update_appearance()
	TEST_ASSERT_EQUAL(tunic.wear_stage(), CLOTHES_TATTERED, "three quarters worn is tattered")
	TEST_ASSERT(findtext(tunic.get_examine_name(dwarf), "(tattered)"), "its name says so")
	var/list/look = tunic.examine(dwarf)
	TEST_ASSERT(findtext(look.Join(), "to mend it"), "and a closer look says what can be done")
	TEST_ASSERT_EQUAL(fortress_item_value(tunic), new_value / 4, "it has lost most of its value")
	TEST_ASSERT(length(tunic.update_overlays()), "it has a mark")
	tunic.wear = 1000
	dwarf.wear_clothes(5)
	TEST_ASSERT_EQUAL(dwarf.w_uniform, tunic, "rags are not taken off")
	tunic.wear = 0
	tunic.update_appearance()

	var/obj/item/clothing/fine = allocate(/obj/item/clothing/under/tunic, base)
	fine.grade = 6
	fine.add_wear(10)
	TEST_ASSERT(fine.wear > 4 && fine.wear < 6, "the finest work lasts twice as long")
	var/obj/item/clothing/leather = allocate(/obj/item/clothing/suit/leather_vest, base)
	leather.add_wear(10)
	TEST_ASSERT(leather.wear > 6.9 && leather.wear < 7.1, "leather lasts longer than cloth")
	var/obj/item/clothing/metal = allocate(/obj/item/clothing/under/chainmail, base)
	metal.add_wear(50)
	TEST_ASSERT(!metal.wear, "metal does not wear")
	var/obj/item/clothing/artifact = allocate(/obj/item/clothing/under/tunic, base)
	artifact.never_wears = TRUE
	artifact.add_wear(50)
	TEST_ASSERT(!artifact.wear, "nor do artifacts")

/datum/unit_test/fortress_clothes/proc/test_blows()
	var/obj/item/clothing/tunic = dwarf.w_uniform
	var/obj/item/clothing/boots = dwarf.shoes
	tunic.wear = 0
	boots.wear = 0
	dwarf.apply_damage(10, BRUTE, BODY_ZONE_CHEST)
	TEST_ASSERT(tunic.wear > 0 && !boots.wear, "a blow wears what it lands on")
	var/after = tunic.wear
	var/obj/item/clothing/plate = allocate(/obj/item/clothing/suit/light_plate, base)
	dwarf.equip_to_slot_if_possible(plate, ITEM_SLOT_OCLOTHING, disable_warning = TRUE, bypass_equip_delay_self = TRUE)
	TEST_ASSERT_EQUAL(dwarf.wear_suit, plate, "it puts on a chest plate")
	dwarf.apply_damage(10, BRUTE, BODY_ZONE_CHEST)
	TEST_ASSERT(tunic.wear == after && !plate.wear, "armour takes the blow for what is under it")
	dwarf.dropItemToGround(plate, invdrop = FALSE)
	dwarf.apply_damage(10, TOX)
	TEST_ASSERT_EQUAL(tunic.wear, after, "poison leaves clothes alone")
	dwarf.revive(TRUE, TRUE)

/datum/unit_test/fortress_clothes/proc/thought(category)
	var/datum/component/mood/mood = dwarf.GetComponent(/datum/component/mood)
	var/datum/mood_event/event = mood?.mood_events[category]
	return event?.type

/datum/unit_test/fortress_clothes/proc/test_thoughts()
	var/obj/item/clothing/tunic = dwarf.w_uniform
	var/obj/item/clothing/boots = dwarf.shoes
	tunic.wear = 0
	boots.wear = 0
	dwarf.clothes_thoughts()
	TEST_ASSERT(!thought("clothes") && !thought("footwear"), "good clothes are nothing to think about")
	TEST_ASSERT(!dwarf.thinly_dressed(), "and warm enough")
	tunic.wear = CLOTHES_TATTERED_AT - 0.1
	tunic.add_wear(1)
	TEST_ASSERT_EQUAL(thought("clothes"), /datum/mood_event/clothes_in_tatters, "tatters upset it as soon as they show")
	TEST_ASSERT(dwarf.thinly_dressed(), "and let the cold in")
	tunic.wear = CLOTHES_RAGS_AT
	boots.wear = CLOTHES_TATTERED_AT
	dwarf.clothes_thoughts()
	TEST_ASSERT_EQUAL(thought("clothes"), /datum/mood_event/clothes_in_rags, "rags more")
	TEST_ASSERT_EQUAL(thought("footwear"), /datum/mood_event/worn_through_shoes, "worn boots a little")
	dwarf.dropItemToGround(tunic, invdrop = FALSE)
	dwarf.dropItemToGround(boots)
	dwarf.clothes_thoughts()
	TEST_ASSERT_EQUAL(thought("clothes"), /datum/mood_event/no_clothes, "nothing at all most")
	TEST_ASSERT_EQUAL(thought("footwear"), /datum/mood_event/bare_feet, "and bare feet")
	tunic.wear = 0
	boots.wear = 0
	dwarf.equip_to_slot_if_possible(tunic, ITEM_SLOT_ICLOTHING, disable_warning = TRUE, bypass_equip_delay_self = TRUE)
	dwarf.equip_to_slot_if_possible(boots, ITEM_SLOT_FEET, disable_warning = TRUE, bypass_equip_delay_self = TRUE)
	TEST_ASSERT_EQUAL(thought("clothes"), /datum/mood_event/fresh_clothes, "it is glad of good clothes at once")
	TEST_ASSERT(!thought("footwear"), "and has nothing to say of its feet")

/datum/unit_test/fortress_clothes/proc/test_mending()
	var/obj/item/clothing/tunic = dwarf.w_uniform
	tunic.wear = 60
	tunic.mended = 0
	dwarf.set_experience(/datum/skill/tailoring, 0, TRUE)
	var/obj/item/stack/sheet/string/thread = allocate(/obj/item/stack/sheet/string, base, 5)
	dwarf.put_in_hands(thread)
	hurry()
	tunic.attackby(thread, dwarf)
	TEST_ASSERT_EQUAL(tunic.wear, 35, "thread mends what it has on part of the way")
	TEST_ASSERT_EQUAL(thread.amount, 4, "one piece of it is used")
	TEST_ASSERT_EQUAL(tunic.mended, 1, "the mending is remembered")
	// Again and again, until it is past it.
	for(var/i in 1 to 6)
		tunic.wear = 60
		hurry()
		tunic.attackby(thread, dwarf)
	TEST_ASSERT_EQUAL(tunic.mended, 3, "it can't be mended for ever")
	TEST_ASSERT(thread.amount == 2 && tunic.mending_refusal(dwarf), "and no thread is wasted on it")

	var/obj/structure/crafter/tailor_table/table = allocate(/obj/structure/crafter/tailor_table, locate(base.x + 1, base.y, base.z))
	var/obj/item/clothing/old = allocate(/obj/item/clothing/under/tunic, base)
	old.wear = 60
	dwarf.put_in_hands(old)
	TEST_ASSERT(old in dwarf.held_items, "it holds the old tunic")
	hurry()
	table.attackby(old, dwarf)
	TEST_ASSERT_EQUAL(old.wear, 20, "a tailor's table does better, with thread from the other hand")
	TEST_ASSERT(!table.selected_recipe && !length(table.contents), "and nothing is left on it")
	old.wear = CLOTHES_RAGS_AT
	hurry()
	old.attackby(thread, dwarf)
	TEST_ASSERT_EQUAL(old.wear, CLOTHES_RAGS_AT, "rags can't be mended")
	old.wear = 0
	hurry()
	old.attackby(thread, dwarf)
	TEST_ASSERT_EQUAL(thread.amount, 1, "a new tunic takes no thread")
	var/obj/item/clothing/vest = allocate(/obj/item/clothing/suit/leather_vest, base)
	var/obj/item/stack/sheet/leather/leather = allocate(/obj/item/stack/sheet/leather, base, 1)
	TEST_ASSERT(vest.mends_with(leather) && vest.mends_with(thread) && !old.mends_with(leather), "leather mends leather only")
	var/obj/item/clothing/plate = allocate(/obj/item/clothing/suit/light_plate, base)
	TEST_ASSERT(!plate.mends_with(thread), "metal is not sewn")
	dwarf.drop_all_held_items()
	qdel(table)

/datum/unit_test/fortress_clothes/proc/test_tearing()
	var/obj/item/clothing/old = allocate(/obj/item/clothing/under/tunic, base)
	dwarf.put_in_hands(old)
	old.wear = CLOTHES_THREADBARE_AT
	hurry()
	old.attack_self(dwarf)
	TEST_ASSERT(!QDELETED(old), "a threadbare tunic is not torn up")
	old.wear = CLOTHES_RAGS_AT
	hurry()
	old.attack_self(dwarf)
	TEST_ASSERT(QDELETED(old), "rags are")
	var/obj/item/stack/sheet/scraps/scraps = locate() in dwarf.held_items
	TEST_ASSERT_EQUAL(scraps?.amount, 3, "a tunic leaves three scraps in hand")
	TEST_ASSERT_EQUAL(trade_category(scraps), "cloth and leather", "they are stored with the cloth")
	dwarf.drop_all_held_items()
	var/obj/item/clothing/boots = allocate(/obj/item/clothing/shoes/leather_boots, base)
	boots.wear = CLOTHES_RAGS_AT
	dwarf.put_in_hands(boots)
	hurry()
	boots.attack_self(dwarf)
	TEST_ASSERT(QDELETED(boots) && (locate(/obj/item/stack/sheet/leather) in dwarf.held_items), "leather boots leave leather")
	dwarf.drop_all_held_items()

	var/obj/structure/crafter/tailor_table/table = allocate(/obj/structure/crafter/tailor_table, locate(base.x + 1, base.y, base.z))
	TEST_ASSERT(table.set_recipe(/datum/crafter_recipe/tailor_recipe/bandages/scraps), "bandages can be made out of scraps")
	dwarf.put_in_hands(scraps)
	for(var/i in 1 to 2)
		table.attackby(scraps, dwarf)
	hurry()
	table.assemble(dwarf)
	var/obj/item/stack/bandage/bandage = locate() in table.loc
	TEST_ASSERT(bandage, "and are")
	allocated += bandage
	dwarf.drop_all_held_items()
	TEST_ASSERT(!("bandages out of scraps" in GLOB.fortress.mandate_choices()), "nobody demands them out of scraps")
	qdel(table)

/datum/unit_test/fortress_clothes/proc/test_saving()
	var/obj/item/clothing/old = allocate(/obj/item/clothing/under/tunic, base)
	old.wear = 62.5
	old.mended = 2
	var/obj/item/clothing/back = SSworld_save.load_atom(json_decode(json_encode(SSworld_save.save_atom(old))), base)
	allocated += back
	TEST_ASSERT(back.wear == 62.5 && back.mended == 2 && length(back.update_overlays()), "wear and mendings are saved")
	var/datum/fortress_state/fort = new
	fort.keep_clothed = FALSE
	fort.clothes_checked = 40
	var/datum/fortress_state/loaded = new
	loaded.clothes_load_record(json_decode(json_encode(fort.clothes_save_record(list()))))
	TEST_ASSERT(!loaded.keep_clothed && loaded.clothes_checked == 40, "so is what the leader chose")
	loaded.caravan_minutes = 300
	loaded.clothes_load_record(list())
	TEST_ASSERT(loaded.keep_clothed && loaded.clothes_checked == 300, "a save from before clothes wore out starts now")

/// The fortress's own orders for clothes, and what the dwarves it runs do about worn ones.
/datum/unit_test/fortress_clothes_work
	var/turf/base
	var/mob/living/carbon/human/dwarf
	var/datum/ai_controller/dwarf/controller
	var/list/old_orders
	var/list/old_stockpiles

/datum/unit_test/fortress_clothes_work/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	SSfortress.can_fire = TRUE
	fort.keep_clothed = TRUE
	if(!isnull(old_orders))
		fort.orders = old_orders
		fort.stockpiles = old_stockpiles
	if(dwarf)
		dwarf.unequip_everything()
		QDEL_NULL(dwarf)
	controller = null
	return ..()

/datum/unit_test/fortress_clothes_work/proc/plan()
	controller.CancelActions()
	controller.behavior_cooldowns = list()
	controller.failed_planning_cooldown = 0
	controller.blackboard["dwarf_failed"] = list()
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.blackboard["dwarf_clothes_next"] = 0
	controller.blackboard["dwarf_tailor_next"] = 0
	controller.SelectBehaviors(1)

/// Does behaviour to target as if the dwarf had walked there, and waits until it is done.
/datum/unit_test/fortress_clothes_work/proc/act(behaviour, atom/target)
	TEST_ASSERT(locate(behaviour) in controller.current_behaviors, "the dwarf goes about [behaviour]")
	var/datum/ai_behavior/dwarf_need/work = GET_AI_BEHAVIOR(behaviour)
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	if(work.behavior_flags & AI_BEHAVIOR_REQUIRE_MOVEMENT)
		TEST_ASSERT(work.usable(dwarf, controller, target) && work.use(dwarf, controller, target), "[behaviour] works")
	else
		work.perform(1, controller, target)
	for(var/i in 1 to 50)
		if(!controller.blackboard["dwarf_busy_until"])
			break
		sleep(1)

/datum/unit_test/fortress_clothes_work/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	SSfortress.can_fire = FALSE
	old_orders = fort.orders
	old_stockpiles = fort.stockpiles
	fort.orders = list()
	fort.stockpiles = list()
	base = run_loc_floor_bottom_left
	dwarf = embark_make_dwarf(list("name" = "Urist Needle", "profession" = "Miner"), base)
	dwarf_ai_take(dwarf)
	fortress_wake_dwarf(dwarf)
	controller = dwarf.ai_controller
	dwarf.cached_multiplicative_actions_slowdown = 0.05
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	dwarf.drop_all_held_items()
	test_orders(fort)
	test_changing(fort)
	test_patching()
	test_tailor(fort)

/datum/unit_test/fortress_clothes_work/proc/clothes_order(path)
	for(var/id in GLOB.fortress.orders)
		var/datum/job_order/order = GLOB.fortress.orders[id]
		if(order.standing && order.make_path == path && order.state != JOB_ORDER_DONE)
			return order

/datum/unit_test/fortress_clothes_work/proc/test_orders(datum/fortress_state/fort)
	var/obj/item/clothing/tunic = dwarf.w_uniform
	var/tunics = /obj/item/clothing/under/tunic
	fort.check_clothes_orders()
	TEST_ASSERT(!length(fort.orders), "nothing is ordered while all is well")
	tunic.wear = CLOTHES_REPLACE_AT
	fort.check_clothes_orders()
	TEST_ASSERT(!length(fort.orders) && fort.need_tunics == 1, "nor without a tailor's table")
	var/obj/structure/crafter/tailor_table/table = allocate(/obj/structure/crafter/tailor_table, locate(base.x + 1, base.y + 1, base.z))
	fort.check_clothes_orders()
	var/datum/job_order/order = clothes_order(tunics)
	TEST_ASSERT(order && order.amount == 1 && length(fort.orders) == 1, "one tunic is ordered for the one who needs it")
	fort.check_clothes_orders()
	TEST_ASSERT_EQUAL(clothes_order(tunics), order, "and only once")
	plan()
	TEST_ASSERT(order.state != JOB_ORDER_CLAIMED || controller.blackboard["dwarf_make_order"] == order, "a tailor takes it")

	var/obj/item/clothing/spare = allocate(/obj/item/clothing/under/tunic, base)
	fort.check_clothes_orders()
	TEST_ASSERT(!clothes_order(tunics), "it comes down once there is a good one in store")
	qdel(spare)
	fort.check_clothes_orders()
	order = clothes_order(tunics)
	order.made = 1
	order.standing = TRUE
	var/list/record = fort.save_record()
	var/found = FALSE
	for(var/list/entry in record["orders"])
		if(entry["standing"] && entry["make_path"] == "[tunics]")
			found = TRUE
	TEST_ASSERT(found, "the order is saved as the fortress's own")
	TEST_ASSERT(fort.set_keep_clothed(dwarf, FALSE) || !fort.can_post_orders(dwarf), "whoever may post orders can stop it")
	fort.keep_clothed = FALSE
	fort.check_clothes_orders()
	TEST_ASSERT(!clothes_order(tunics), "then nothing is ordered")
	fort.keep_clothed = TRUE
	tunic.wear = 0
	fort.check_clothes_orders()
	qdel(table)

/datum/unit_test/fortress_clothes_work/proc/test_changing(datum/fortress_state/fort)
	var/obj/item/clothing/tunic = dwarf.w_uniform
	var/obj/item/pen = allocate(/obj/item/chisel, base)
	dwarf.equip_to_slot_if_possible(pen, ITEM_SLOT_LPOCKET, disable_warning = TRUE)
	var/obj/item/belt = dwarf.belt
	var/obj/item/pocketed = dwarf.l_store
	tunic.wear = CLOTHES_RAGS_AT
	var/obj/item/clothing/spare = allocate(/obj/item/clothing/under/tunic, locate(base.x + 2, base.y, base.z))
	spare.wear = 10
	dwarf.fortress_owner = "somebody"
	TEST_ASSERT(!dwarf_ai_clothes(dwarf, controller), "a dwarf whose player is away is not undressed")
	dwarf.fortress_owner = null
	TEST_ASSERT_EQUAL(dwarf_ai_better_clothes(dwarf, controller, ITEM_SLOT_ICLOTHING), spare, "it finds the good tunic")
	spare.set_storey(2)
	TEST_ASSERT_EQUAL(dwarf_ai_better_clothes(dwarf, controller, ITEM_SLOT_ICLOTHING), spare, "on another storey too")
	spare.set_storey(0)
	spare.wear = 90
	TEST_ASSERT(!dwarf_ai_better_clothes(dwarf, controller, ITEM_SLOT_ICLOTHING), "but does not change into something as bad")
	spare.wear = 10
	plan()
	act(/datum/ai_behavior/dwarf_need/change_clothes, spare)
	TEST_ASSERT_EQUAL(dwarf.w_uniform, spare, "it changes")
	TEST_ASSERT(dwarf.belt == belt && dwarf.l_store == pocketed, "and keeps its belt and pockets")
	TEST_ASSERT(QDELETED(tunic), "the rags are torn up")
	var/obj/item/stack/sheet/scraps/scraps = locate() in dwarf.loc
	TEST_ASSERT_EQUAL(scraps?.amount, 3, "into scraps")
	allocated += scraps

	// Below the ground everything stays on its storey.
	dwarf.set_storey(2)
	var/obj/item/clothing/other = allocate(/obj/item/clothing/under/tunic, base)
	other.set_storey(2)
	spare.wear = 60
	dwarf.put_in_hands(other)
	TEST_ASSERT(dwarf_ai_change_into(dwarf, other, ITEM_SLOT_ICLOTHING), "it changes on another storey")
	TEST_ASSERT(isturf(spare.loc) && storey_of(spare) == 2, "and the old tunic lies there")
	dwarf.set_storey(0)
	qdel(spare)
	QDEL_NULL(scraps)

	// A room is private.
	var/obj/item/clothing/kept = allocate(/obj/item/clothing/under/tunic, base)
	TEST_ASSERT(fort.stored_clothing(kept), "what lies about is in store while there are no stockpiles")
	fort.add_stockpile("Clothes", "clothing and armour", base.x + 3, base.y, base.z, 1, 1)
	TEST_ASSERT(!fort.stored_clothing(kept), "but not once there are")
	kept.forceMove(locate(base.x + 3, base.y, base.z))
	TEST_ASSERT(fort.stored_clothing(kept), "except in one")
	for(var/datum/stockpile/S as anything in fort.stockpiles)
		qdel(S)
	fort.stockpiles = list()
	qdel(kept)

/datum/unit_test/fortress_clothes_work/proc/test_patching()
	var/obj/item/clothing/tunic = dwarf.w_uniform
	tunic.wear = 60
	dwarf.fortress_owner = "somebody"
	var/obj/item/stack/sheet/string/thread = allocate(/obj/item/stack/sheet/string, locate(base.x + 1, base.y, base.z), 3)
	plan()
	act(/datum/ai_behavior/dwarf_need/fetch_tool, thread)
	plan()
	act(/datum/ai_behavior/dwarf_need/mend_worn, tunic)
	TEST_ASSERT(dwarf.w_uniform == tunic && tunic.wear < 40, "with nothing better about it patches what it has on ([tunic.wear])")
	TEST_ASSERT(thread.amount == 2 && isturf(thread.loc), "and lays the rest of the thread down")
	dwarf.fortress_owner = null
	qdel(thread)

/datum/unit_test/fortress_clothes_work/proc/test_tailor(datum/fortress_state/fort)
	var/obj/item/clothing/tunic = dwarf.w_uniform
	tunic.wear = 0
	var/obj/structure/crafter/tailor_table/table = allocate(/obj/structure/crafter/tailor_table, locate(base.x + 1, base.y + 1, base.z))
	var/obj/item/clothing/old = allocate(/obj/item/clothing/under/tunic, locate(base.x + 2, base.y, base.z))
	old.wear = 60
	var/obj/item/stack/sheet/string/thread = allocate(/obj/item/stack/sheet/string, locate(base.x + 1, base.y, base.z), 3)
	fort.keep_clothed = FALSE
	TEST_ASSERT(!dwarf_ai_mend_clothes(dwarf, controller), "no old clothes are mended when the leader wants none")
	fort.keep_clothed = TRUE
	plan()
	act(/datum/ai_behavior/dwarf_need/fetch_tool, thread)
	plan()
	act(/datum/ai_behavior/dwarf_need/fetch_tool, old)
	plan()
	TEST_ASSERT((thread in dwarf.held_items) && (old in dwarf.held_items), "it has both in hand")
	act(/datum/ai_behavior/dwarf_need/work_with, table)
	TEST_ASSERT(old.wear < 30 && isturf(old.loc), "it mends the old tunic at the table and lays it down ([old.wear])")
	dwarf.drop_all_held_items()
	old.wear = CLOTHES_RAGS_AT
	plan()
	act(/datum/ai_behavior/dwarf_need/fetch_tool, old)
	plan()
	act(/datum/ai_behavior/dwarf_need/tear_up_clothes, old)
	var/obj/item/stack/sheet/scraps/scraps = locate() in dwarf.loc
	TEST_ASSERT(QDELETED(old) && scraps, "it tears up rags")
	allocated += scraps
	TEST_ASSERT_EQUAL(dwarf_ai_scraps_recipe(dwarf, controller, /datum/crafter_recipe/tailor_recipe/bandages), /datum/crafter_recipe/tailor_recipe/bandages/scraps, "bandages are made out of scraps when there are some")
	scraps.amount = 1
	TEST_ASSERT_EQUAL(dwarf_ai_scraps_recipe(dwarf, controller, /datum/crafter_recipe/tailor_recipe/bandages), /datum/crafter_recipe/tailor_recipe/bandages, "and out of cloth when there are not enough")
