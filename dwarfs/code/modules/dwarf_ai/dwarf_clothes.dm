// Dwarf AI: clothes that wear out (tailoring/clothes_wear.dm).
//
// A dwarf that nobody plays changes into something better from the fortress's stores once what it wears is threadbare, and
// tears up what is past mending. A dwarf whose player is away is never undressed. Both patch what they have on when there is
// thread about and nothing better to wear. Tailors mend old clothes from the stores at their table, and tear up rags there.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define BB_CLOTHES_NEXT "dwarf_clothes_next"
#define BB_TAILOR_NEXT "dwarf_tailor_next"
/// How long a dwarf that found nothing to do waits before it looks again.
#define DWARF_CLOTHES_REST (1 MINUTES)
/// How far a dwarf goes for clothes, and a tailor for something to mend.
#define DWARF_CLOTHES_RANGE 40
#define DWARF_TAILOR_RANGE 15
/// How much less worn something must be to be worth changing into.
#define DWARF_CLOTHES_BETTER 25

/proc/dwarf_clothes_slots()
	return list(ITEM_SLOT_ICLOTHING, ITEM_SLOT_FEET, ITEM_SLOT_OCLOTHING, ITEM_SLOT_GLOVES, ITEM_SLOT_HEAD)

/// Whether I mends C. For dwarf_ai_find_wanted().
/proc/dwarf_ai_mends(obj/item/I, obj/item/clothing/C)
	return C.mends_with(I)

/// Whether C is worth mending at a table.
/proc/dwarf_ai_worth_mending(mob/living/carbon/human/H, obj/item/clothing/C)
	return C.wears_out() && C.wear_stage() >= CLOTHES_THREADBARE && !C.mending_refusal(H)

/// Has H see to its own clothes. Returns TRUE when it queued something.
/proc/dwarf_ai_clothes(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(GLOB.adventure || world.time < controller.blackboard[BB_CLOTHES_NEXT] || !GLOB.fortress.wears_own_clothes(H))
		return FALSE
	if(!H.ckey && !H.fortress_owner)
		for(var/slot in dwarf_clothes_slots())
			var/obj/item/clothing/better = dwarf_ai_better_clothes(H, controller, slot)
			if(better)
				controller.blackboard["dwarf_clothes_slot"] = slot
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/change_clothes, better)
				return TRUE
	for(var/slot in dwarf_clothes_slots())
		var/obj/item/clothing/worn = H.get_item_by_slot(slot)
		if(!istype(worn) || controller.has_failed(worn) || !dwarf_ai_worth_mending(H, worn))
			continue
		var/obj/item/material = dwarf_ai_find_wanted(H, controller, /obj/item/stack/sheet, GLOBAL_PROC_REF(dwarf_ai_mends), worn)
		if(!material)
			continue
		if((material in H.held_items) || dwarf_ai_is_stowed(H, material))
			controller.blackboard["dwarf_bench_item"] = WEAKREF(material)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/mend_worn, worn)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, material)
		return TRUE
	controller.blackboard[BB_CLOTHES_NEXT] = world.time + DWARF_CLOTHES_REST
	return FALSE

/// The best thing in the stores for H to change into in slot, or null.
/proc/dwarf_ai_better_clothes(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, slot)
	RETURN_TYPE(/obj/item/clothing)
	var/obj/item/clothing/worn = H.get_item_by_slot(slot)
	if(worn)
		if(!istype(worn) || !worn.wears_out() || worn.wear < CLOTHES_THREADBARE_AT || HAS_TRAIT(worn, TRAIT_NODROP))
			return null
	else if(!(slot in list(ITEM_SLOT_ICLOTHING, ITEM_SLOT_FEET)))
		return null
	if(!H.can_dress(slot))
		return null
	var/datum/fortress_state/fort = GLOB.fortress
	// A soldier keeps to the squad's uniform, and armour is only changed for the same.
	var/kind = worn && !(slot in list(ITEM_SLOT_ICLOTHING, ITEM_SLOT_FEET)) ? worn.type : null
	var/datum/squad/squad = fort.squad_of(H)
	for(var/path in squad?.uniform)
		if(istype(worn, path))
			kind = path
	var/limit = worn ? worn.wear - DWARF_CLOTHES_BETTER : CLOTHES_TATTERED_AT - 1
	var/best = INFINITY
	for(var/obj/item/clothing/C as anything in GLOB.clothes_that_wear)
		if(!(C.slot_flags & slot) || C.wear > limit || C.never_wears || (kind && !istype(C, kind)) || isnull(C.loc) || ismob(C.loc))
			continue
		var/turf/T = get_turf(C)
		if(T?.z != H.z || controller.has_failed(C) || !fort.stored_clothing(C))
			continue
		var/distance = get_dist(H, T)
		if(distance > DWARF_CLOTHES_RANGE || distance + C.wear >= best || !fort.burrow_allows_tile(H, T, storey_of(C)))
			continue
		if(istype(C.loc, /obj/structure/closet/crate) && !dwarf_ai_crate_usable(H, controller, C.loc))
			continue
		best = distance + C.wear
		. = C

/datum/ai_behavior/dwarf_need/change_clothes/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/clothing/C)
	return istype(C) && !H.ckey && !H.fortress_owner && dwarf_ai_item_accessible(H, controller, C) && !C.in_work

/datum/ai_behavior/dwarf_need/change_clothes/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/clothing/C)
	if(!dwarf_ai_take_item(H, C, controller))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_change_clothes), H, controller, C, controller.blackboard["dwarf_clothes_slot"])
	return TRUE

/proc/dwarf_ai_run_change_clothes(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/clothing/C, slot)
	if(do_after(H, 2 SECONDS, C) && !QDELETED(H) && !QDELETED(C) && (C in H.held_items) && !dwarf_ai_change_into(H, C, slot) && !QDELETED(controller))
		controller.note_failed(C)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// Puts C, in H's hands, on in place of what H wears in slot. What hangs from the old piece stays on H. TRUE when it worked.
/proc/dwarf_ai_change_into(mob/living/carbon/human/H, obj/item/clothing/C, slot)
	if(H.ckey || H.fortress_owner || !(C.slot_flags & slot)) // Its player may have come back.
		return FALSE
	var/obj/item/clothing/old = H.get_item_by_slot(slot)
	if(old && !H.dropItemToGround(old, silent = TRUE, invdrop = FALSE))
		return FALSE
	old?.set_storey(storey_of(H))
	if(!H.equip_to_slot_if_possible(C, slot, disable_warning = TRUE, bypass_equip_delay_self = TRUE))
		if(old)
			H.equip_to_slot_if_possible(old, slot, disable_warning = TRUE, bypass_equip_delay_self = TRUE)
		return FALSE
	H.visible_message(span_notice("[H] changes into [C]."))
	if(istype(old) && old.can_tear_up() && old.mending_refusal(H) && dwarf_ai_take_item(H, old, H.ai_controller))
		dwarf_ai_tear_up(H, old)
	return TRUE

/// Has H tear up C, in its hands, and lay down what is left.
/proc/dwarf_ai_tear_up(mob/living/carbon/human/H, obj/item/clothing/C)
	var/list/before = H.held_items.Copy()
	. = C.tear_up(H)
	for(var/obj/item/stack/sheet/left in H.held_items)
		if(!(left in before) && H.dropItemToGround(left))
			left.set_storey(storey_of(H))

/// Work on something H wears or holds: it needn't walk anywhere.
/datum/ai_behavior/dwarf_need/mend_worn
	behavior_flags = NONE

/datum/ai_behavior/dwarf_need/mend_worn/perform(delta_time, datum/ai_controller/dwarf/controller, obj/item/clothing/C)
	var/mob/living/carbon/human/H = controller.pawn
	var/obj/item/stack/material = dwarf_bench_take_bb_item(H, controller)
	if(!istype(material) || !istype(C) || C.loc != H)
		finish_action(controller, FALSE)
		return
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_mend_worn), H, controller, C, material)
	finish_action(controller, TRUE)

/proc/dwarf_ai_run_mend_worn(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/clothing/C, obj/item/stack/material)
	var/done = C.mend(H, material)
	if(!QDELETED(H) && !QDELETED(material) && (material in H.held_items) && H.dropItemToGround(material))
		material.set_storey(storey_of(H))
	if(!QDELETED(controller))
		if(!done)
			controller.note_failed(C)
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_behavior/dwarf_need/tear_up_clothes
	behavior_flags = NONE

/datum/ai_behavior/dwarf_need/tear_up_clothes/perform(delta_time, datum/ai_controller/dwarf/controller, obj/item/clothing/C)
	var/mob/living/carbon/human/H = controller.pawn
	if(!istype(C) || !(C in H.held_items))
		finish_action(controller, FALSE)
		return
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_tear_up), H, controller, C)
	finish_action(controller, TRUE)

/proc/dwarf_ai_run_tear_up(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/clothing/C)
	var/done = dwarf_ai_tear_up(H, C)
	if(!QDELETED(controller))
		if(!done)
			controller.note_failed(C)
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

// ---- the tailor --------------------------------------------------------------------------------

/// Whether H could make what the fortress's own order asks for: there is a free tailor's table where it is.
/proc/dwarf_ai_can_tailor(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/job_order/order)
	if(!length(GLOB.tailor_tables) || order.state == JOB_ORDER_DONE)
		return FALSE
	return !!dwarf_craft_workshop(H, controller, dwarf_craft_recipe_for(order.make_path))

/// Has H mend what is worn in the fortress's stores, or tear up what is past mending. Returns TRUE when it queued something.
/proc/dwarf_ai_mend_clothes(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(GLOB.adventure || !GLOB.fortress.keep_clothed || world.time < controller.blackboard[BB_TAILOR_NEXT])
		return FALSE
	var/obj/structure/crafter/tailor_table/table = length(GLOB.tailor_tables) ? dwarf_bench_find(H, controller, /obj/structure/crafter/tailor_table) : null
	if(table)
		for(var/obj/item/clothing/C as anything in dwarf_ai_old_clothes(H, controller))
			if(dwarf_ai_see_to(H, controller, C, table))
				return TRUE
	controller.blackboard[BB_TAILOR_NEXT] = world.time + DWARF_CLOTHES_REST
	return FALSE

/// The threadbare and worse things that H holds, then those near it in the stores.
/proc/dwarf_ai_old_clothes(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	. = list()
	for(var/obj/item/clothing/C in H.held_items)
		if(C.wears_out() && C.wear_stage() >= CLOTHES_THREADBARE && !controller.has_failed(C))
			. += C
	for(var/obj/item/clothing/C as anything in GLOB.clothes_that_wear)
		if(C.wear < CLOTHES_THREADBARE_AT || !C.wears_out() || !C.loc || ismob(C.loc))
			continue
		var/turf/T = get_turf(C)
		if(T?.z != H.z || get_dist(H, T) > DWARF_TAILOR_RANGE || !same_storey(H, C) || controller.has_failed(C) || !GLOB.fortress.stored_clothing(C))
			continue
		if(GLOB.fortress.burrow_allows_tile(H, T, storey_of(C)) && dwarf_ai_item_accessible(H, controller, C))
			. += C

/// One step of H's towards mending C at table, or tearing it up. Returns TRUE when it queued something.
/proc/dwarf_ai_see_to(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/clothing/C, obj/structure/crafter/tailor_table/table)
	var/held = (C in H.held_items)
	if(!dwarf_ai_worth_mending(H, C))
		if(!C.can_tear_up() || C.in_work)
			return FALSE
		controller.queue_behavior(held ? /datum/ai_behavior/dwarf_need/tear_up_clothes : /datum/ai_behavior/dwarf_need/fetch_tool, C)
		return TRUE
	var/obj/item/material = dwarf_ai_find_wanted(H, controller, /obj/item/stack/sheet, GLOBAL_PROC_REF(dwarf_ai_mends), C)
	if(!material)
		return FALSE
	// Each is fetched with a hand kept free of the other.
	if(!(material in H.held_items) && !dwarf_ai_is_stowed(H, material))
		if(!dwarf_ai_free_hand(H, C, controller))
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, material)
		return TRUE
	if(!held)
		if(!dwarf_ai_free_hand(H, material, controller))
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, C)
		return TRUE
	return dwarf_ai_bring_to(H, controller, C, table)

#undef BB_DWARF_BUSY_UNTIL
#undef BB_CLOTHES_NEXT
#undef BB_TAILOR_NEXT
#undef DWARF_CLOTHES_REST
#undef DWARF_CLOTHES_RANGE
#undef DWARF_TAILOR_RANGE
#undef DWARF_CLOTHES_BETTER
