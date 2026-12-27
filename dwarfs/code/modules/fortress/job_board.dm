// The job board, standing in for Dwarf Fortress's work orders and labor screen.
//
// The fortress's leader (the mayor, or else the expedition leader) and its
// manager post orders ("10 iron bars", "smooth the dining hall"). Any dwarf
// can claim one and mark it done, and the poster, leader or manager checks it
// off. Finished orders go into the fortress chronicle with the name of whoever
// did them. When the fortress has no living leader, any dwarf may post. Orders live on GLOB.fortress, so every board shows the same list.

/// Longest order text.
#define JOB_ORDER_MAX_LENGTH 120

GLOBAL_LIST_EMPTY(job_boards)

/datum/job_order
	var/id
	var/text
	var/state = JOB_ORDER_OPEN
	var/poster_key
	var/poster_name
	var/claimant_key
	var/claimant_name
	/// The claimant's mob, while they live. Not saved; the key is.
	var/datum/weakref/claimant_ref
	/// null for a free-text order, or a typed kind such as JOB_ORDER_KIND_HAUL.
	var/kind
	/// For a hauling order: the name of the stockpile to haul to.
	var/stockpile_name
	/// For a workshop order: the item path to make, how many, and how many are made.
	var/make_path
	var/amount = 0
	var/made = 0
	/// WORK_FREQUENCY_ONE_TIME, or how often a done order restarts (work_orders.dm).
	var/frequency = WORK_FREQUENCY_ONE_TIME
	/// The period the order last restarted in, so a repeat restarts once a period.
	var/last_period
	/// What must hold for the order to run: all of them, or none set.
	var/list/datum/work_condition/conditions = list()
	/// Optional free-text condition note submitted via Discord Play.
	var/condition_note

/// A stable key for a fortress member: their ckey, the ckey of the player
/// who owns the dwarf while they are away, or for a dwarf nobody has claimed an id
/// saved with it (so squads keep AI-run dwarves across saves).
/proc/fortress_member_key(mob/M)
	if(!M)
		return null
	if(M.ckey || M.fortress_owner)
		return M.ckey || M.fortress_owner
	return fortress_identity_key(M)

/// A stable per-dwarf identity seed that does not change when an unclaimed dwarf
/// is later claimed by a player, and survives saves via fortress_uid.
/proc/fortress_identity_key(mob/M)
	if(!M)
		return null
	if(!M.fortress_uid)
		if(M.ckey || M.fortress_owner)
			M.fortress_uid = M.ckey || M.fortress_owner
		else
			M.fortress_uid = "dwarf-[num2hex(rand(0, 65535), 4)][num2hex(rand(0, 65535), 4)][num2hex(rand(0, 65535), 4)]"
	return M.fortress_uid

/// TRUE for whoever leads the expedition.
/proc/is_expedition_leader(mob/M)
	return M?.mind?.has_antag_datum(/datum/antagonist/expedition_leader)

/// TRUE when a living dwarf leads the expedition.
/proc/expedition_leader_alive()
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD && is_expedition_leader(H))
			return TRUE
	return FALSE

/datum/fortress_state/proc/can_post_orders(mob/user)
	if(is_leader(user) || holds_position(user, FORTRESS_POSITION_MANAGER) || check_rights_for(user.client, R_ADMIN))
		return TRUE
	return !leader_alive()

/// TRUE if the user may check an order off or take it down.
/datum/fortress_state/proc/can_manage_order(mob/user, datum/job_order/order)
	return order.poster_key == fortress_member_key(user) || is_leader(user) || holds_position(user, FORTRESS_POSITION_MANAGER) || check_rights_for(user.client, R_ADMIN)

/datum/fortress_state/proc/open_order_count()
	. = 0
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		if(order.state != JOB_ORDER_DONE)
			.++

/// Posts a new order. Returns the order, or null if it can't be posted.
/datum/fortress_state/proc/post_order(mob/user, text)
	text = trim(strip_html_simple(text, JOB_ORDER_MAX_LENGTH))
	if(!length(text) || !can_post_orders(user) || open_order_count() >= JOB_BOARD_MAX_OPEN)
		return null
	var/datum/job_order/order = new
	order.id = "[next_order_id++]"
	order.text = text
	order.poster_key = fortress_member_key(user)
	order.poster_name = user.real_name
	order.last_period = work_period_id(order.frequency)
	orders[order.id] = order
	return order

/datum/fortress_state/proc/claim_order(mob/user, datum/job_order/order)
	if(order.state != JOB_ORDER_OPEN)
		return FALSE
	order.state = JOB_ORDER_CLAIMED
	order.claimant_key = fortress_member_key(user)
	order.claimant_name = user.real_name
	order.claimant_ref = WEAKREF(user)
	return TRUE

/datum/fortress_state/proc/unclaim_order(mob/user, datum/job_order/order)
	if(order.state != JOB_ORDER_CLAIMED || (order.claimant_key != fortress_member_key(user) && !can_manage_order(user, order)))
		return FALSE
	order.state = JOB_ORDER_OPEN
	order.claimant_key = null
	order.claimant_name = null
	order.claimant_ref = null
	return TRUE

/// The claimant says the order is done; it waits for the poster's check.
/datum/fortress_state/proc/finish_order(mob/user, datum/job_order/order)
	if(order.state != JOB_ORDER_CLAIMED || order.claimant_key != fortress_member_key(user))
		return FALSE
	order.state = JOB_ORDER_CHECK
	return TRUE

/// The poster or leader checks the order off, or sends it back.
/datum/fortress_state/proc/confirm_order(mob/user, datum/job_order/order, accepted = TRUE)
	if(order.state != JOB_ORDER_CHECK || !can_manage_order(user, order))
		return FALSE
	if(!accepted)
		order.state = JOB_ORDER_CLAIMED
		return TRUE
	complete_order(order)
	return TRUE

/// Marks an order done: the chronicle notes it and the dwarf who did it feels better.
/// Typed orders the dwarf AI finishes are done this way without waiting for a check,
/// as the work speaks for itself.
/datum/fortress_state/proc/complete_order(datum/job_order/order)
	order.state = JOB_ORDER_DONE
	// A repeat order waits a full period from when it was finished, not from when
	// it was last posted or set, so finishing late does not reopen it at once.
	if(order.frequency != WORK_FREQUENCY_ONE_TIME)
		order.last_period = work_period_id(order.frequency)
	add_chronicle("[order.claimant_name] finished the order \"[order.text]\".")
	if(order.poster_key)
		ps13_send_player_notice(order.poster_key, "order_filled", "[order.claimant_name || "Someone"] finished your order \"[order.text]\".")
	on_order_done(order)
	for(var/obj/structure/job_board/board in GLOB.job_boards)
		board.update_appearance()

/// Called when an order is checked off: the dwarf who did it feels better for it.
/datum/fortress_state/proc/on_order_done(datum/job_order/order)
	var/mob/living/claimant = order.claimant_ref?.resolve() || dwarf_by_key(order.claimant_key)
	give_relief(claimant, "finished_order", /datum/mood_event/finished_order)

/datum/fortress_state/proc/cancel_order(mob/user, datum/job_order/order)
	if(order.state == JOB_ORDER_DONE || !can_manage_order(user, order))
		return FALSE
	orders -= order.id
	return TRUE

/obj/structure/job_board
	name = "job board"
	desc = "A board for the fortress's work orders. Claim one, do it, and it will be checked off."
	icon = 'dwarfs/icons/structures/job_board.dmi'
	icon_state = "nboard00"
	anchored = TRUE
	density = TRUE
	materials = /datum/material/wood/pine/treated

/obj/structure/job_board/Initialize(mapload)
	. = ..()
	GLOB.job_boards += src
	update_appearance()

/obj/structure/job_board/Destroy()
	GLOB.job_boards -= src
	return ..()

/obj/structure/job_board/update_icon_state()
	. = ..()
	icon_state = "nboard0[min(GLOB.fortress.open_order_count(), 5)]"

/obj/structure/job_board/attack_hand(mob/user)
	. = ..()
	if(.)
		return
	ui_interact(user)

/obj/structure/job_board/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_JobBoard", name)
		ui.open()
		ui.set_autoupdate(TRUE)

/obj/structure/job_board/ui_data(mob/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/data = list()
	var/list/order_data = list()
	for(var/id in fort.orders)
		var/datum/job_order/order = fort.orders[id]
		order_data += list(order_ui_data(order, fort, user))
	data["orders"] = order_data
	data["can_post"] = fort.can_post_orders(user) && fort.open_order_count() < JOB_BOARD_MAX_OPEN
	data["max_length"] = JOB_ORDER_MAX_LENGTH
	data["title"] = fort.title_name()
	data["population"] = fort.population()
	data["wealth"] = round(fort.created_wealth)
	data["chronicle"] = fort.chronicle
	data["kinds"] = trade_categories()
	data["comparisons"] = list(WORK_COMP_AT_LEAST, WORK_COMP_AT_MOST, WORK_COMP_GREATER, WORK_COMP_LESS, WORK_COMP_EXACTLY, WORK_COMP_NOT)
	data["frequencies"] = list(WORK_FREQUENCY_ONE_TIME, WORK_FREQUENCY_DAILY, WORK_FREQUENCY_MONTHLY, WORK_FREQUENCY_SEASONALLY, WORK_FREQUENCY_YEARLY)
	data["maxConditions"] = WORK_ORDER_MAX_CONDITIONS
	data["repeatingOrders"] = fort.repeating_order_count()
	data["maxRepeatingOrders"] = WORK_ORDER_MAX_REPEATING
	return data

/obj/structure/job_board/ui_act(action, params)
	. = ..()
	if(.)
		return
	var/mob/user = usr
	var/datum/fortress_state/fort = GLOB.fortress
	if(action == "post")
		. = !!fort.post_order(user, params["text"])
	else
		var/datum/job_order/order = fort.orders["[params["id"]]"]
		if(!order)
			return FALSE
		switch(action)
			if("claim")
				. = fort.claim_order(user, order)
			if("unclaim")
				. = fort.unclaim_order(user, order)
			if("finish")
				. = fort.finish_order(user, order)
			if("confirm")
				. = fort.confirm_order(user, order, TRUE)
			if("reject")
				. = fort.confirm_order(user, order, FALSE)
			if("cancel")
				. = fort.cancel_order(user, order)
			// Work order rules: who edits them is settled here, so the rules
			// themselves stay callable from tests and the AI alike.
			if("frequency")
				if(!fort.can_manage_order(user, order))
					return FALSE
				. = fort.set_order_frequency(user, order, params["frequency"])
			if("add_condition")
				if(!fort.can_manage_order(user, order))
					return FALSE
				. = fort.add_order_condition(order, params["check"], params["kind"], params["comparison"], params["amount"])
			if("remove_condition")
				if(!fort.can_manage_order(user, order))
					return FALSE
				. = fort.remove_order_condition(order, params["index"])
	if(.)
		for(var/obj/structure/job_board/board in GLOB.job_boards)
			board.update_appearance()

/// Editor verb: turn the chosen order into a repeat order, or back into a one-off,
/// and set the conditions it runs under. The board's own panel shows the same rules.
/mob/living/carbon/human/verb/fortress_work_order_rules()
	set name = "Work Order Rules"
	set category = "IC"
	set desc = "Make a job board order repeat, and set what it waits for."
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/choices = list()
	for(var/id in fort.orders)
		var/datum/job_order/order = fort.orders[id]
		if(order.state == JOB_ORDER_DONE || !fort.can_manage_order(src, order))
			continue
		choices["[order.text] ([order_rule_text(order)])"] = order
	if(!choices.len)
		to_chat(src, span_warning("No order on the board is yours to change."))
		return
	var/datum/job_order/order = choices[tgui_input_list(src, "Which order?", "Work order rules", choices)]
	if(!order || QDELETED(src) || stat != CONSCIOUS || fort.orders[order.id] != order || order.state == JOB_ORDER_DONE || !fort.can_manage_order(src, order))
		return
	var/frequency = tgui_input_list(src, "How often does it come round again?", "Work order rules", list(WORK_FREQUENCY_ONE_TIME, WORK_FREQUENCY_DAILY, WORK_FREQUENCY_MONTHLY, WORK_FREQUENCY_SEASONALLY, WORK_FREQUENCY_YEARLY))
	if(!frequency || QDELETED(src) || stat != CONSCIOUS || fort.orders[order.id] != order || order.state == JOB_ORDER_DONE)
		return
	if(!fort.set_order_frequency(src, order, frequency))
		to_chat(src, span_warning("The fortress already keeps [WORK_ORDER_MAX_REPEATING] repeat orders."))
		return
	while(length(order.conditions) < WORK_ORDER_MAX_CONDITIONS)
		if(tgui_alert(src, "Add a condition the order waits for? It reads: [order_rule_text(order)].", "Work order rules", list("Add a condition", "Done")) != "Add a condition")
			break
		if(QDELETED(src) || stat != CONSCIOUS || fort.orders[order.id] != order || order.state == JOB_ORDER_DONE)
			return
		var/check = tgui_input_list(src, "Where does it count the goods?", "Work order rules", list(WORK_CHECK_STOCKPILE, WORK_CHECK_ANYWHERE))
		if(!check || QDELETED(src) || stat != CONSCIOUS)
			break
		var/kind = tgui_input_list(src, "What kind of goods?", "Work order rules", trade_categories())
		if(!kind || QDELETED(src) || stat != CONSCIOUS)
			break
		var/comparison = tgui_input_list(src, "How many?", "Work order rules", list(WORK_COMP_AT_LEAST, WORK_COMP_AT_MOST, WORK_COMP_GREATER, WORK_COMP_LESS, WORK_COMP_EXACTLY, WORK_COMP_NOT))
		if(!comparison || QDELETED(src) || stat != CONSCIOUS)
			break
		var/amount = tgui_input_number(src, "How many [kind]?", "Work order rules", 10, WORK_CONDITION_MAX_AMOUNT, 0)
		if(isnull(amount) || QDELETED(src) || stat != CONSCIOUS || fort.orders[order.id] != order || order.state == JOB_ORDER_DONE)
			break
		if(!fort.can_manage_order(src, order) || !fort.add_order_condition(order, check, kind, comparison, amount))
			to_chat(src, span_warning("That condition could not be added."))
			break
	if(QDELETED(src))
		return
	to_chat(src, span_notice("The order now reads: [order_rule_text(order)]."))
	for(var/obj/structure/job_board/board in GLOB.job_boards)
		board.update_appearance()

/obj/structure/blueprint/job_board
	name = "job board"
	desc = "A board for posting the fortress's work orders."
	target_structure = /obj/structure/job_board
	reqs = list(/obj/item/stack/sheet/planks=2)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 20

#undef JOB_ORDER_MAX_LENGTH
