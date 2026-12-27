// Work orders: Dwarf Fortress's rules for orders that keep a fortress running.
//
// The job board (job_board.dm) is where an order lives and who may post or claim
// it. This file is what makes an order more than a one-off chore:
//
// - A condition says how much of a kind of goods the fortress holds. An order
//   runs only while every one of its conditions holds (logical AND): a dwarf
//   only takes the order up while they hold, and the board shows whether they do.
// - A repeat order restarts once it is done, and the restart is checked daily,
//   monthly, seasonally or yearly. An order restarted this way keeps its poster
//   and loses its claimant, so it can be done again by anyone.
//
// A fortress keeps at most WORK_ORDER_MAX_REPEATING repeat orders and an order
// keeps at most WORK_ORDER_MAX_CONDITIONS conditions, so a loop cannot grow the
// board without bound.
//
// Readings are counts of goods, using the same rules as the stocks report
// (stockpiles.dm): a stack counts by its amount, and what is inside a crate or a
// bag on a stockpile tile counts too.

/// How much of a kind of goods the fortress holds at least, at most, exactly, and so on.
/datum/work_condition
	/// Where to count: WORK_CHECK_STOCKPILE (the stockpiles) or WORK_CHECK_ANYWHERE (loose goods).
	var/check = WORK_CHECK_STOCKPILE
	/// A kind of goods from trade_categories().
	var/kind = "food"
	/// WORK_COMP_AT_LEAST and the other equalities.
	var/comparison = WORK_COMP_AT_LEAST
	var/amount = 10

/datum/work_condition/proc/to_list()
	return list("check" = check, "kind" = kind, "comparison" = comparison, "amount" = amount)

/datum/work_condition/proc/from_list(list/data)
	if(!islist(data))
		return FALSE
	check = (data["check"] in list(WORK_CHECK_STOCKPILE, WORK_CHECK_ANYWHERE)) ? data["check"] : WORK_CHECK_STOCKPILE
	kind = istext(data["kind"]) && (data["kind"] in trade_categories()) ? data["kind"] : null
	comparison = (data["comparison"] in list(WORK_COMP_AT_LEAST, WORK_COMP_AT_MOST, WORK_COMP_GREATER, WORK_COMP_LESS, WORK_COMP_EXACTLY, WORK_COMP_NOT)) ? data["comparison"] : WORK_COMP_AT_LEAST
	amount = isnum(data["amount"]) ? clamp(round(data["amount"]), 0, WORK_CONDITION_MAX_AMOUNT) : 1
	return !isnull(kind)

/// "at least 10 food in the stockpiles".
/datum/work_condition/proc/describe()
	var/where = check == WORK_CHECK_ANYWHERE ? "loose in the fortress" : "in the stockpiles"
	return "[work_comparison_text(comparison)] [amount] [kind] [where]"

/// TRUE when what the fortress holds satisfies this condition.
/datum/work_condition/proc/met()
	if(isnull(kind))
		return TRUE
	var/need_loose = (check == WORK_CHECK_ANYWHERE)
	var/list/have = GLOB.fortress?.work_goods_counts(need_loose)
	if(!islist(have))
		return FALSE
	var/value = have[need_loose ? WORK_COUNTS_LOOSE : WORK_COUNTS_STOCKPILE]?[kind] || 0
	return work_comparison_holds(comparison, value, amount)

/// "at least", "at most" and the rest, as DF names them.
/proc/work_comparison_text(comparison)
	switch(comparison)
		if(WORK_COMP_AT_MOST)
			return "at most"
		if(WORK_COMP_GREATER)
			return "more than"
		if(WORK_COMP_LESS)
			return "less than"
		if(WORK_COMP_EXACTLY)
			return "exactly"
		if(WORK_COMP_NOT)
			return "not exactly"
	return "at least"

/// TRUE when value stands in the given relation to amount.
/proc/work_comparison_holds(comparison, value, amount)
	switch(comparison)
		if(WORK_COMP_AT_MOST)
			return value <= amount
		if(WORK_COMP_GREATER)
			return value > amount
		if(WORK_COMP_LESS)
			return value < amount
		if(WORK_COMP_EXACTLY)
			return value == amount
		if(WORK_COMP_NOT)
			return value != amount
	return value >= amount

/// A lasting identity for the period frequency is currently in, such as "27" for
/// day 27, "1-3" for month 3 of year 1, "1-4" for season 4 of year 1 or "1" for
/// year 1. Only the unit that frequency counts changes it: nothing finer, so a
/// monthly order does not restart every day of its month. An order restarted in
/// one period is not restarted again in it, however often it is checked.
/proc/work_period_id(frequency)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort)
		return null
	switch(frequency)
		if(WORK_FREQUENCY_DAILY)
			return "[fort.fortress_day()]"
		if(WORK_FREQUENCY_MONTHLY)
			return "[fort.calendar_year()]-[fort.fortress_month()]"
		if(WORK_FREQUENCY_SEASONALLY)
			return "[fort.calendar_year()]-[fort.calendar_season()]"
		if(WORK_FREQUENCY_YEARLY)
			return "[fort.calendar_year()]"
	return null

/// How often the order's conditions are checked: always, or once a period.
/proc/work_period_changed(datum/job_order/order)
	if(order.frequency == WORK_FREQUENCY_ONE_TIME)
		return FALSE
	var/period = work_period_id(order.frequency)
	return !isnull(period) && period != order.last_period

/// A storable list of an order's conditions.
/proc/work_condition_records(datum/job_order/order)
	var/list/records = list()
	for(var/datum/work_condition/C as anything in order.conditions)
		records += list(C.to_list())
	return records

// ---- the fortress -------------------------------------------------------------------

/datum/fortress_state
	/// Counts of goods by kind, as of the last work order tick.
	var/tmp/list/work_counts
	/// Bumped when the work order tick drops the counts, so a scan that began
	/// before the drop cannot publish its reading into the new tick.
	var/tmp/work_counts_generation = 0

/// Game days since the fortress embarked, from 0. One year has SKILL_RUST_DAYS_PER_YEAR (336) days (28 per month).
/datum/fortress_state/proc/fortress_day()
	return round(caravan_minutes * SKILL_RUST_DAYS_PER_YEAR / CARAVAN_YEAR_MINUTES)

/// The game month of the year, from 1.
/datum/fortress_state/proc/fortress_month()
	return clamp(round((minute_of_year() / CARAVAN_YEAR_MINUTES) * 12) + 1, 1, 12)

/// How many of each kind of goods the stockpiles hold, and how many lie loose.
/// Returns WORK_COUNTS_STOCKPILE and WORK_COUNTS_LOOSE, each kind to a count.
///
/// One reading serves every question asked about it, the way a fortress's stocks
/// page is one snapshot: the reading is dropped when the work order tick next runs
/// (SSfortress, every half minute), so a busy board does not rescan the warren
/// once per condition per viewer.
/datum/fortress_state/proc/work_goods_counts(need_loose = TRUE)
	if(islist(work_counts))
		if(!need_loose || !isnull(work_counts[WORK_COUNTS_LOOSE]))
			return work_counts
		var/loose_gen = work_counts_generation
		var/list/loose_reading = loose_goods()
		if(work_counts_generation == loose_gen && islist(work_counts) && isnull(work_counts[WORK_COUNTS_LOOSE]))
			work_counts[WORK_COUNTS_LOOSE] = loose_reading
		return islist(work_counts) && !isnull(work_counts[WORK_COUNTS_LOOSE]) ? work_counts : list(WORK_COUNTS_STOCKPILE = work_counts?[WORK_COUNTS_STOCKPILE], WORK_COUNTS_LOOSE = loose_reading)
	var/generation = work_counts_generation
	var/list/in_piles = list()
	for(var/datum/stockpile/S as anything in stockpiles)
		if(stockpile_is_zone(S.kind))
			continue
		var/list/counts = S.count()
		for(var/kind in counts)
			in_piles[kind] = (in_piles[kind] || 0) + counts[kind]
	// Counting loose goods yields (CHECK_TICK), so a second reader may finish
	// first and the tick may drop the counts while this scan runs. The first
	// reading published in a tick is the one every question gets; a scan that
	// began before the tick dropped the counts is answered but not published.
	var/list/reading = list(WORK_COUNTS_STOCKPILE = in_piles, WORK_COUNTS_LOOSE = need_loose ? loose_goods() : null)
	if(work_counts_generation != generation)
		return islist(work_counts) ? work_counts : reading
	if(!islist(work_counts))
		work_counts = reading
	else if(need_loose && isnull(work_counts[WORK_COUNTS_LOOSE]))
		work_counts[WORK_COUNTS_LOOSE] = reading[WORK_COUNTS_LOOSE]
	return work_counts

/// How many repeat orders the fortress keeps. A finished one is kept too, since
/// it comes round again, so it holds its place against the cap.
/datum/fortress_state/proc/repeating_order_count()
	. = 0
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		if(order.frequency != WORK_FREQUENCY_ONE_TIME)
			.++

/// TRUE when every condition of the order holds now. An order with no conditions always holds.
/proc/order_conditions_met(datum/job_order/order)
	for(var/datum/work_condition/C as anything in order.conditions)
		if(!C.met())
			return FALSE
	return TRUE

/// "at least 30 food in the stockpiles; restart daily".
/proc/order_rule_text(datum/job_order/order)
	var/list/parts = list()
	for(var/datum/work_condition/C as anything in order.conditions)
		parts += C.describe()
	parts += order.frequency == WORK_FREQUENCY_ONE_TIME ? "once" : "restart [work_frequency_text(order.frequency)]"
	return jointext(parts, "; ")

/// "daily", "monthly", "seasonally" or "yearly".
/proc/work_frequency_text(frequency)
	switch(frequency)
		if(WORK_FREQUENCY_MONTHLY)
			return "monthly"
		if(WORK_FREQUENCY_SEASONALLY)
			return "seasonally"
		if(WORK_FREQUENCY_YEARLY)
			return "yearly"
	return "daily"

/// Sets an order's frequency, recording the period it starts in.
/datum/fortress_state/proc/set_order_frequency(mob/user, datum/job_order/order, frequency)
	if(!can_manage_order(user, order) || order.state == JOB_ORDER_DONE)
		return FALSE
	if(!(frequency in list(WORK_FREQUENCY_ONE_TIME, WORK_FREQUENCY_DAILY, WORK_FREQUENCY_MONTHLY, WORK_FREQUENCY_SEASONALLY, WORK_FREQUENCY_YEARLY)))
		return FALSE
	if(frequency != WORK_FREQUENCY_ONE_TIME && order.frequency == WORK_FREQUENCY_ONE_TIME && repeating_order_count() >= WORK_ORDER_MAX_REPEATING)
		return FALSE
	order.frequency = frequency
	order.last_period = work_period_id(frequency)
	return TRUE

/// Replaces an order's conditions with the ones given.
/datum/fortress_state/proc/set_order_conditions(mob/user, datum/job_order/order, list/datum/work_condition/conditions)
	if(!can_manage_order(user, order) || order.state == JOB_ORDER_DONE || length(conditions) > WORK_ORDER_MAX_CONDITIONS)
		return FALSE
	order.conditions = conditions.Copy()
	return TRUE

/// Adds a condition to an order. The caller checks who may edit it.
/datum/fortress_state/proc/add_order_condition(datum/job_order/order, check, kind, comparison, amount)
	if(!order || order.state == JOB_ORDER_DONE || length(order.conditions) >= WORK_ORDER_MAX_CONDITIONS)
		return FALSE
	var/datum/work_condition/C = new
	if(!C.from_list(list("check" = check, "kind" = kind, "comparison" = comparison, "amount" = amount)))
		qdel(C)
		return FALSE
	order.conditions += C
	return TRUE

/// Removes the order's condition at index. The caller checks who may edit it.
/datum/fortress_state/proc/remove_order_condition(datum/job_order/order, index)
	if(!order || order.state == JOB_ORDER_DONE)
		return FALSE
	if(!isnum(index))
		index = text2num("[index]")
	if(!isnum(index) || index != round(index) || index < 1 || index > length(order.conditions))
		return FALSE
	var/datum/work_condition/C = order.conditions[index]
	order.conditions.Cut(index, index + 1)
	if(istype(C))
		qdel(C)
	return TRUE

/// Runs on every work order tick: drops the goods reading and reopens repeat
/// orders whose period has come round again. Called from SSfortress.
/datum/fortress_state/proc/tick_work_orders()
	work_counts_generation++
	work_counts = null
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		if(order.state != JOB_ORDER_DONE || order.frequency == WORK_FREQUENCY_ONE_TIME)
			continue
		if(!work_period_changed(order))
			continue
		// A full board holds the order back until a place frees up, so reopening
		// never lifts the board over its cap of open orders.
		if(open_order_count() >= JOB_BOARD_MAX_OPEN)
			continue
		restart_order(order)

/// Reopens a repeat order for another round: its progress is cleared, it goes
/// back to open, and it keeps the poster who wrote it.
/datum/fortress_state/proc/restart_order(datum/job_order/order)
	order.state = JOB_ORDER_OPEN
	order.made = 0
	order.claimant_key = null
	order.claimant_name = null
	order.claimant_ref = null
	order.last_period = work_period_id(order.frequency)
	for(var/obj/structure/job_board/board in GLOB.job_boards)
		board.update_appearance()

// ---- the board ----------------------------------------------------------------------

/// Text for the job board's order list.
/proc/order_ui_data(datum/job_order/order, datum/fortress_state/fort, mob/user)
	var/key = fortress_member_key(user)
	var/manager = fort.can_manage_order(user, order)
	var/list/condition_data = list()
	var/all_met = TRUE
	for(var/datum/work_condition/C as anything in order.conditions)
		var/is_met = C.met()
		if(!is_met)
			all_met = FALSE
		condition_data += list(list("text" = C.describe(), "met" = is_met))
	return list(
		"id" = order.id,
		"text" = order.text,
		"state" = order.state,
		"poster" = order.poster_name,
		"claimant" = order.claimant_name,
		"kind" = order.kind,
		"amount" = order.amount,
		"made" = order.made,
		"frequency" = order.frequency,
		"frequencyText" = work_frequency_text(order.frequency),
		"conditions" = condition_data,
		"conditionsMet" = all_met,
		"rule" = length(order.conditions) || order.frequency != WORK_FREQUENCY_ONE_TIME ? order_rule_text(order) : null,
		"canClaim" = order.state == JOB_ORDER_OPEN,
		"canUnclaim" = order.state == JOB_ORDER_CLAIMED && (order.claimant_key == key || manager),
		"canFinish" = order.state == JOB_ORDER_CLAIMED && order.claimant_key == key,
		"canConfirm" = order.state == JOB_ORDER_CHECK && manager,
		"canCancel" = order.state != JOB_ORDER_DONE && manager,
		"canEdit" = order.state != JOB_ORDER_DONE && manager,
	)
