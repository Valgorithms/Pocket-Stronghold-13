// What the fortress does about clothes that wear out (tailoring/clothes_wear.dm).
//
// Every few minutes of play it wears down what its dwarves have on, and whoever goes about in tatters or with nothing on
// thinks badly of it. When clothes are worn through, or missing, and there is a tailor's table, it keeps an order for tunics
// and one for boots on the board. Their amounts follow how many dwarves need them, less the good ones in store.
// The leader or manager can turn that off on the Orders page. Children's clothes are kept whole for them (children.dm).

/// Every tailor's table.
GLOBAL_LIST_EMPTY(tailor_tables)

/obj/structure/crafter/tailor_table/Initialize(mapload)
	. = ..()
	GLOB.tailor_tables += src

/obj/structure/crafter/tailor_table/Destroy()
	GLOB.tailor_tables -= src
	return ..()

/datum/fortress_state
	/// Whether the fortress orders clothes for whoever needs them, and its tailors mend old ones.
	var/keep_clothed = TRUE
	/// caravan_minutes when everybody's clothes were last looked at.
	var/clothes_checked = 0
	/// How many dwarves need something to wear, and something on their feet.
	var/need_tunics = 0
	var/need_boots = 0

/// Every half minute (SSfortress).
/datum/fortress_state/proc/check_clothes()
	var/minutes = caravan_minutes - clothes_checked
	if(minutes >= 0 && minutes < CLOTHES_CHECK_MINUTES)
		return
	clothes_checked = caravan_minutes
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list.Copy())
		if(!wears_own_clothes(H) || HAS_TRAIT_FROM(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT))
			continue
		H.wear_clothes(CLOTHES_CHECK_MINUTES)
		H.clothes_thoughts()
		CHECK_TICK
	check_clothes_orders()

/datum/fortress_state/proc/wears_own_clothes(mob/living/carbon/human/H)
	return istype(H) && !QDELETED(H) && H.stat != DEAD && !H.is_child()

// ---- what they think of it -------------------------------------------------------------------

/mob/living/carbon/human
	/// What it last thought of what it has on, and of what is on its feet: a mood event, or null when all is well.
	var/tmp/clothes_complaint
	var/tmp/feet_complaint

/// Whether something could be worn in slot.
/mob/living/carbon/human/proc/can_dress(slot)
	if(slot == ITEM_SLOT_FEET && num_legs < 1)
		return FALSE
	return !(slot in dna?.species?.no_equip)

/// Whether it has nothing on but what hangs from it. A suit that covers it to the thighs will do.
/mob/living/carbon/human/proc/wears_nothing()
	return !w_uniform && !(wear_suit?.body_parts_covered & GROIN) && can_dress(ITEM_SLOT_ICLOTHING)

/// Whether what it has on keeps the cold out badly.
/mob/living/proc/thinly_dressed()
	return FALSE

/mob/living/carbon/human/thinly_dressed()
	if(wears_nothing())
		return TRUE
	var/obj/item/clothing/worn = w_uniform
	return istype(worn) && !wear_suit && worn.wear_stage() >= CLOTHES_TATTERED

/// Has it think about what it wears.
/mob/living/carbon/human/proc/clothes_thoughts()
	if(GLOB.adventure || !(src in GLOB.dwarf_list) || !GLOB.fortress.wears_own_clothes(src))
		return
	var/thought
	var/obj/item/clothing/worn = w_uniform
	if(wears_nothing())
		thought = /datum/mood_event/no_clothes
	else if(istype(worn) && worn.wear_stage() == CLOTHES_RAGS)
		thought = /datum/mood_event/clothes_in_rags
	else if(istype(worn) && worn.wear_stage() == CLOTHES_TATTERED)
		thought = /datum/mood_event/clothes_in_tatters
	if(!thought && clothes_complaint && istype(worn) && !worn.wear_stage())
		SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, "clothes", /datum/mood_event/fresh_clothes)
	else
		note_clothes("clothes", thought, clothes_complaint)
	clothes_complaint = thought
	thought = null
	var/obj/item/clothing/footwear = shoes
	if(can_dress(ITEM_SLOT_FEET))
		if(!footwear)
			thought = /datum/mood_event/bare_feet
		else if(istype(footwear) && footwear.wear_stage() >= CLOTHES_TATTERED)
			thought = /datum/mood_event/worn_through_shoes
	note_clothes("footwear", thought, feet_complaint)
	feet_complaint = thought

/mob/living/carbon/human/proc/note_clothes(category, thought, before)
	if(thought)
		SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, category, thought)
	else if(before)
		SEND_SIGNAL(src, COMSIG_CLEAR_MOOD_EVENT, category)

/datum/mood_event/no_clothes
	description = span_warning("I have nothing to wear.\n")
	mood_change = -4
	timeout = 7 MINUTES

/datum/mood_event/clothes_in_rags
	description = span_warning("I go about in rags.\n")
	mood_change = -3
	timeout = 7 MINUTES

/datum/mood_event/clothes_in_tatters
	description = span_warning("My clothes are in tatters.\n")
	mood_change = -2
	timeout = 7 MINUTES

/datum/mood_event/bare_feet
	description = span_warning("I have nothing on my feet.\n")
	mood_change = -1
	timeout = 7 MINUTES

/datum/mood_event/worn_through_shoes
	description = span_warning("My shoes are worn through.\n")
	mood_change = -1
	timeout = 7 MINUTES

/datum/mood_event/fresh_clothes
	description = span_nicegreen("I have good clothes on again.\n")
	mood_change = 2
	timeout = 10 MINUTES

/datum/mood_event/caught_in_snow/thinly_dressed
	description = span_warning("I froze in the snow in what little I have on.\n")
	mood_change = -3

// ---- who needs clothes, and the orders for them -----------------------------------------------

/// Whether H needs something new in slot: it has nothing there, or something worn nearly through.
/datum/fortress_state/proc/needs_clothes(mob/living/carbon/human/H, slot)
	if(!wears_own_clothes(H) || !H.can_dress(slot))
		return FALSE
	var/obj/item/clothing/worn = H.get_item_by_slot(slot)
	if(!worn)
		return TRUE
	return istype(worn) && worn.wears_out() && worn.wear >= CLOTHES_REPLACE_AT

/// Whether C lies in the fortress's stores: in a stockpile, beside a tailor's table, or anywhere loose while it keeps no
/// stockpiles. What lies by a trade depot, in a room or behind a lock is not for the taking.
/datum/fortress_state/proc/stored_clothing(obj/item/clothing/C)
	if(QDELETED(C) || C.anchored || C.in_work)
		return FALSE
	var/obj/structure/closet/crate/box = C.loc
	if(istype(box) && box.locked)
		return FALSE
	var/turf/T = istype(box) ? box.loc : C.loc
	if(!isturf(T))
		return FALSE
	var/storey = storey_of(C)
	for(var/obj/structure/trade_depot/depot as anything in GLOB.trade_depots)
		if(depot.z == T.z && same_storey(depot, C) && get_dist(depot, T) <= 1)
			return FALSE
	var/datum/stockpile/here = stockpile_at(T, storey)
	if(here)
		return !stockpile_is_zone(here.kind)
	for(var/obj/structure/crafter/tailor_table/table as anything in GLOB.tailor_tables)
		if(table.z == T.z && same_storey(table, C) && get_dist(table, T) <= 3)
			return TRUE
	for(var/datum/stockpile/S as anything in stockpiles)
		if(!stockpile_is_zone(S.kind))
			return FALSE
	return TRUE

/// How many good pieces for slot lie in store.
/datum/fortress_state/proc/spare_clothes(slot)
	. = 0
	for(var/obj/item/clothing/C as anything in GLOB.clothes_that_wear)
		if((C.slot_flags & slot) && C.wear < CLOTHES_THREADBARE_AT && stored_clothing(C))
			.++

/// Counts who needs clothes and keeps the orders for them in step.
/datum/fortress_state/proc/check_clothes_orders()
	need_tunics = 0
	need_boots = 0
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(needs_clothes(H, ITEM_SLOT_ICLOTHING))
			need_tunics++
		if(needs_clothes(H, ITEM_SLOT_FEET))
			need_boots++
	var/can_make = keep_clothed && length(GLOB.tailor_tables)
	keep_clothes_order(/obj/item/clothing/under/tunic, "tunic", can_make && need_tunics ? need_tunics - spare_clothes(ITEM_SLOT_ICLOTHING) : 0)
	keep_clothes_order(/obj/item/clothing/shoes/boots, "pair of boots", can_make && need_boots ? need_boots - spare_clothes(ITEM_SLOT_FEET) : 0)
	for(var/obj/structure/job_board/board in GLOB.job_boards)
		board.update_appearance()

/// Posts, changes or takes down the fortress's own order for path, so that need more of them get made.
/datum/fortress_state/proc/keep_clothes_order(path, item_name, need)
	var/datum/job_order/order
	for(var/id in orders.Copy())
		var/datum/job_order/other = orders[id]
		if(!other.standing || other.make_path != path)
			continue
		if(other.state != JOB_ORDER_DONE)
			order = other
		else if(need > 0) // Only the last one done stays on the board.
			orders -= id
	if(need <= 0)
		if(order)
			orders -= order.id
		return
	if(!order)
		if(open_order_count() >= JOB_BOARD_MAX_OPEN)
			return
		order = new
		order.id = "[next_order_id++]"
		order.poster_name = "the fortress"
		order.last_period = work_period_id(order.frequency)
		order.kind = JOB_ORDER_KIND_MAKE
		order.make_path = path
		order.standing = TRUE
		orders[order.id] = order
	order.amount = min(order.made + need, WORKSHOP_ORDER_MAX_AMOUNT)
	var/plural = item_name == "tunic" ? "tunics" : "pairs of boots"
	order.text = "Make [order.amount] [order.amount == 1 ? item_name : plural] for those who need them."

/// Turns the orders for clothes and the mending on or off, for whoever may post orders. TRUE when it did.
/datum/fortress_state/proc/set_keep_clothed(mob/user, on)
	if(!can_post_orders(user))
		return FALSE
	keep_clothed = !!on
	check_clothes_orders()
	return TRUE

/datum/fortress_state/proc/clothes_ui_data(mob/user)
	return list("keep" = !!keep_clothed, "can_set" = !!can_post_orders(user), "tunics" = need_tunics, "boots" = need_boots, "table" = !!length(GLOB.tailor_tables))

/datum/fortress_state/proc/clothes_save_record(list/record)
	record["clothes"] = list("keep" = keep_clothed, "checked" = clothes_checked)
	return record

/datum/fortress_state/proc/clothes_load_record(list/record)
	var/list/saved = record["clothes"]
	// A save from before clothes wore out starts counting now.
	keep_clothed = islist(saved) ? !!saved["keep"] : TRUE
	clothes_checked = islist(saved) && isnum(saved["checked"]) ? saved["checked"] : caravan_minutes
