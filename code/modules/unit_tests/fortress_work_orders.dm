/// Work orders: DF's rules for orders that keep a fortress running. A condition
/// counts a kind of goods in the stockpiles or lying loose, every condition must
/// hold, and a repeat order reopens once its period comes round again while
/// keeping the poster who wrote it.
/datum/unit_test/fortress_work_orders
	var/list/made = list()
	var/list/datum/stockpile/piles = list()
	var/datum/stockpile/pile
	var/datum/job_order/order
	var/saved_minutes = 0
	// What the fortress had before the test, put back in Destroy() so a failed
	// assertion still leaves the fortress as every test after this one expects.
	var/list/old_piles
	var/list/old_orders
	var/saved_surface
	var/saved_cave

/datum/unit_test/fortress_work_orders/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	old_piles = fort.stockpiles
	old_orders = fort.orders
	fort.stockpiles = list()
	fort.orders = list()
	saved_minutes = fort.caravan_minutes
	var/turf/base = run_loc_floor_bottom_left

	// A food stockpile holding two loaves, and one loaf lying outside it.
	var/result = fort.add_stockpile("Test larder", "food", base.x + 2, base.y + 2, base.z, 2, 2)
	TEST_ASSERT(istype(result, /datum/stockpile), "a food stockpile is marked out: [result]")
	pile = result
	piles += pile
	var/turf/pile_turf = locate(base.x + 2, base.y + 2, base.z)
	allocate(/obj/item/food/meat, pile_turf)
	allocate(/obj/item/food/meat, locate(base.x + 3, base.y + 2, base.z))
	var/obj/item/food/meat/loose = allocate(/obj/item/food/meat, locate(base.x + 1, base.y, base.z))

	// The test map may put the floor at world.maxz, which is above the fortress's
	// surface level; a loose count only looks at the fortress's own levels, so sit
	// at the surface level while counting. Everything below is put back.
	saved_surface = GLOB.surface_z
	saved_cave = GLOB.bottom_cave_z
	GLOB.surface_z = base.z
	GLOB.bottom_cave_z = base.z

	var/list/counts = fort.work_goods_counts()
	TEST_ASSERT_EQUAL(counts[WORK_COUNTS_STOCKPILE]["food"], 2, "two loaves lie in the stockpile")
	TEST_ASSERT_EQUAL(counts[WORK_COUNTS_LOOSE]["food"], 1, "one loaf lies outside every stockpile")
	// One reading serves the board until the next work order tick.
	allocate(/obj/item/food/meat, pile_turf)
	TEST_ASSERT_EQUAL(fort.work_goods_counts()[WORK_COUNTS_STOCKPILE]["food"], 2, "the reading is kept until the work order tick")
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(fort.work_goods_counts()[WORK_COUNTS_STOCKPILE]["food"], 3, "the work order tick takes a fresh reading")

	// Equalities compare the way DF's work order conditions do.
	TEST_ASSERT(work_comparison_holds(WORK_COMP_AT_LEAST, 2, 2), "at least 2 holds for 2")
	TEST_ASSERT(work_comparison_holds(WORK_COMP_AT_LEAST, 3, 2), "at least 2 holds for 3")
	TEST_ASSERT(!work_comparison_holds(WORK_COMP_AT_LEAST, 1, 2), "at least 2 fails for 1")
	TEST_ASSERT(work_comparison_holds(WORK_COMP_AT_MOST, 2, 2), "at most 2 holds for 2")
	TEST_ASSERT(!work_comparison_holds(WORK_COMP_AT_MOST, 3, 2), "at most 2 fails for 3")
	TEST_ASSERT(work_comparison_holds(WORK_COMP_GREATER, 3, 2), "more than 2 holds for 3")
	TEST_ASSERT(!work_comparison_holds(WORK_COMP_GREATER, 2, 2), "more than 2 fails for 2")
	TEST_ASSERT(work_comparison_holds(WORK_COMP_LESS, 1, 2), "less than 2 holds for 1")
	TEST_ASSERT(work_comparison_holds(WORK_COMP_EXACTLY, 2, 2), "exactly 2 holds for 2")
	TEST_ASSERT(work_comparison_holds(WORK_COMP_NOT, 1, 2), "not exactly 2 holds for 1")
	TEST_ASSERT(!work_comparison_holds(WORK_COMP_NOT, 2, 2), "not exactly 2 fails for 2")

	// A condition is read against the stockpiles or against the loose goods, so
	// the same condition can be true in one reading and false in the other.
	var/datum/work_condition/check = work_condition(WORK_CHECK_STOCKPILE, "food", WORK_COMP_AT_LEAST, 3)
	TEST_ASSERT(check.met(), "at least 3 food in the stockpiles holds")
	TEST_ASSERT_EQUAL(check.describe(), "at least 3 food in the stockpiles", "the condition says what it asks for")
	qdel(check)
	var/datum/work_condition/loose_check = work_condition(WORK_CHECK_ANYWHERE, "food", WORK_COMP_AT_LEAST, 2)
	TEST_ASSERT(!loose_check.met(), "at least 2 food loose does not hold with one loaf out")
	var/datum/work_condition/pile_check = work_condition(WORK_CHECK_STOCKPILE, "food", WORK_COMP_LESS, 2)
	TEST_ASSERT(!pile_check.met(), "less than 2 food in the stockpiles does not hold with 3 there")
	qdel(loose_check)
	qdel(pile_check)

	// Every condition must hold.
	var/mob/living/carbon/human/poster = allocate(/mob/living/carbon/human, base)
	made += poster
	poster.set_species(/datum/species/dwarf)
	order = fort.post_order(poster, "Keep the larder stocked.")
	TEST_ASSERT(order, "an order is posted")
	TEST_ASSERT(order_conditions_met(order), "an order with no conditions always holds")
	fort.add_order_condition(order, WORK_CHECK_STOCKPILE, "food", WORK_COMP_AT_LEAST, 4)
	TEST_ASSERT_EQUAL(length(order.conditions), 1, "the condition is added")
	TEST_ASSERT(!order_conditions_met(order), "at least 4 food fails with 3 in the stockpile")
	fort.add_order_condition(order, WORK_CHECK_ANYWHERE, "food", WORK_COMP_AT_LEAST, 1)
	TEST_ASSERT(!order_conditions_met(order), "one failing condition fails the order")
	fort.remove_order_condition(order, 1)
	TEST_ASSERT(order_conditions_met(order), "with the failing condition removed the order holds again")
	TEST_ASSERT_EQUAL(length(order.conditions), 1, "removing a condition removes one")

	// An order keeps at most WORK_ORDER_MAX_CONDITIONS conditions.
	for(var/i in 1 to WORK_ORDER_MAX_CONDITIONS)
		fort.add_order_condition(order, WORK_CHECK_STOCKPILE, "food", WORK_COMP_AT_LEAST, 1)
	TEST_ASSERT(!fort.add_order_condition(order, WORK_CHECK_STOCKPILE, "food", WORK_COMP_AT_LEAST, 1), "an order takes no more conditions than the cap")
	order.conditions = list()
	fort.add_order_condition(order, WORK_CHECK_ANYWHERE, "food", WORK_COMP_AT_LEAST, 1)

	// A one-time order never comes round again.
	fort.set_order_frequency(poster, order, WORK_FREQUENCY_ONE_TIME)
	complete(fort, poster, order)
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "the one-time order is done")
	var/day_minutes = CARAVAN_YEAR_MINUTES / (SKILL_RUST_DAYS_PER_YEAR * 1.0)
	fort.caravan_minutes = saved_minutes + 2 * day_minutes
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "a one-time order does not reopen a day later")

	// A daily order reopens once a game day has passed, not before. Start from the
	// beginning of a game day, so the arithmetic does not depend on what time the
	// fortress happens to keep when the tests run.
	var/day_start = fort.fortress_day() * CARAVAN_YEAR_MINUTES / SKILL_RUST_DAYS_PER_YEAR
	fort.caravan_minutes = day_start
	order = fort.post_order(poster, "Keep the larder stocked, daily.")
	fort.add_order_condition(order, WORK_CHECK_ANYWHERE, "food", WORK_COMP_AT_LEAST, 1)
	TEST_ASSERT(fort.set_order_frequency(poster, order, WORK_FREQUENCY_DAILY), "the order is made a daily repeat order")
	complete(fort, poster, order)
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "the daily order is done for now")
	fort.caravan_minutes = day_start + day_minutes * 0.25
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "a daily order does not reopen in the same day")
	fort.caravan_minutes = day_start + day_minutes * 0.9
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "it waits until the day has turned")
	fort.caravan_minutes = (fort.fortress_day() + 1) * CARAVAN_YEAR_MINUTES / SKILL_RUST_DAYS_PER_YEAR + 0.01
	TEST_ASSERT(work_period_changed(order), "the next day is a new period for a daily order")
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_OPEN, "a day later the daily order reopens")
	TEST_ASSERT(order.claimant_key == null, "a restarted order has no claimant")
	TEST_ASSERT(order.poster_key == fortress_member_key(poster), "a restarted order keeps the poster who wrote it")
	TEST_ASSERT_EQUAL(order.made, 0, "a restarted order starts its count again")
	TEST_ASSERT(!work_period_changed(order), "a restarted order does not restart twice in one period")
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_OPEN, "it stays open until that day's work is done")

	// A period turns only with the unit its frequency counts. A daily order turns
	// many times inside one month, a seasonal order stays in its period from one
	// day or month to the next, and a yearly one from one season to the next.
	fort.caravan_minutes = 0
	var/day0 = work_period_id(WORK_FREQUENCY_DAILY)
	var/month1 = work_period_id(WORK_FREQUENCY_MONTHLY)
	fort.caravan_minutes = 2
	TEST_ASSERT(work_period_id(WORK_FREQUENCY_DAILY) != day0, "the daily period turns inside the first month")
	TEST_ASSERT_EQUAL(work_period_id(WORK_FREQUENCY_MONTHLY), month1, "the monthly period holds while days pass inside month 1")
	fort.caravan_minutes = 20
	TEST_ASSERT_EQUAL(work_period_id(WORK_FREQUENCY_DAILY), "56", "20 minutes is day 56")
	var/seasonal_id = work_period_id(WORK_FREQUENCY_SEASONALLY)
	var/yearly_id = work_period_id(WORK_FREQUENCY_YEARLY)
	TEST_ASSERT_EQUAL(work_period_id(WORK_FREQUENCY_MONTHLY), "1-3", "the monthly period names the year and the month")
	TEST_ASSERT_EQUAL(seasonal_id, "1-1", "the seasonal period names the year and the season")
	TEST_ASSERT_EQUAL(yearly_id, "1", "the yearly period names the year")
	fort.caravan_minutes = 10
	TEST_ASSERT(work_period_id(WORK_FREQUENCY_DAILY) != "56", "the day has turned")
	TEST_ASSERT_EQUAL(work_period_id(WORK_FREQUENCY_MONTHLY), "1-2", "the month has turned with the day")
	TEST_ASSERT_EQUAL(work_period_id(WORK_FREQUENCY_SEASONALLY), seasonal_id, "a seasonal order holds its period from one day to the next")
	TEST_ASSERT_EQUAL(work_period_id(WORK_FREQUENCY_YEARLY), yearly_id, "a yearly order holds its period from one day to the next")
	fort.caravan_minutes = 35
	TEST_ASSERT(work_period_id(WORK_FREQUENCY_SEASONALLY) != seasonal_id, "a seasonal order gets a new period when the season turns")
	TEST_ASSERT_EQUAL(work_period_id(WORK_FREQUENCY_YEARLY), yearly_id, "a yearly order keeps its period as the season turns")
	fort.caravan_minutes = 140
	TEST_ASSERT(work_period_id(WORK_FREQUENCY_YEARLY) != yearly_id, "a yearly order gets a new period when the year turns")

	// A repeat order finished late waits a full period from the finish, not from
	// when it was posted, so it is not reopened at once.
	fort.caravan_minutes = 20
	var/datum/job_order/late = fort.post_order(poster, "Finished late.")
	TEST_ASSERT(fort.set_order_frequency(poster, late, WORK_FREQUENCY_DAILY), "the late order is a daily repeat order")
	fort.caravan_minutes = 50
	complete(fort, poster, late)
	TEST_ASSERT_EQUAL(late.state, JOB_ORDER_DONE, "the late order is done")
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(late.state, JOB_ORDER_DONE, "an order finished in a later period does not reopen in that same period")
	fort.caravan_minutes = 60
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(late.state, JOB_ORDER_OPEN, "it reopens when the next period comes round")

	// A finished repeat order still holds its place: the fortress keeps its cap.
	var/list/kept = fort.orders
	fort.orders = list()
	for(var/i in 1 to WORK_ORDER_MAX_REPEATING)
		var/datum/job_order/repeat = fort.post_order(poster, "Repeat [i].")
		fort.set_order_frequency(poster, repeat, WORK_FREQUENCY_MONTHLY)
	var/datum/job_order/extra = fort.post_order(poster, "One too many.")
	TEST_ASSERT(!fort.set_order_frequency(poster, extra, WORK_FREQUENCY_MONTHLY), "the fortress keeps no more repeat orders than the cap")
	TEST_ASSERT(fort.set_order_frequency(poster, extra, WORK_FREQUENCY_ONE_TIME), "a one-time order is still allowed at the cap")
	for(var/id in fort.orders)
		var/datum/job_order/repeat = fort.orders[id]
		if(repeat != extra)
			fort.claim_order(poster, repeat)
			fort.complete_order(repeat)
	TEST_ASSERT_EQUAL(fort.repeating_order_count(), WORK_ORDER_MAX_REPEATING, "finished repeat orders still count against the cap")
	TEST_ASSERT(!fort.set_order_frequency(poster, extra, WORK_FREQUENCY_MONTHLY), "a finished repeat order keeps its place at the cap")

	// A full board holds a repeat order back until a place frees up.
	fort.orders = list()
	fort.caravan_minutes = 20
	var/datum/job_order/waiting = fort.post_order(poster, "Waits for a board place.")
	fort.set_order_frequency(poster, waiting, WORK_FREQUENCY_DAILY)
	complete(fort, poster, waiting)
	fort.caravan_minutes = 30
	for(var/i in 1 to JOB_BOARD_MAX_OPEN)
		fort.post_order(poster, "Open [i].")
	TEST_ASSERT_EQUAL(fort.open_order_count(), JOB_BOARD_MAX_OPEN, "the board is full of open orders")
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(waiting.state, JOB_ORDER_DONE, "a full board holds a repeat order back")
	var/datum/job_order/open_order
	for(var/id in fort.orders)
		var/datum/job_order/candidate = fort.orders[id]
		if(candidate.state != JOB_ORDER_DONE)
			open_order = candidate
			break
	TEST_ASSERT(open_order, "an open order is on the board to cancel")
	TEST_ASSERT(fort.cancel_order(poster, open_order), "the open order is cancelled")
	fort.tick_work_orders()
	TEST_ASSERT_EQUAL(waiting.state, JOB_ORDER_OPEN, "with a place free the repeat order reopens")
	fort.orders = kept

	// The rules survive a save and load round trip.
	var/list/record = fort.save_record()
	record["orders"] = json_decode(json_encode(record["orders"]))
	var/datum/fortress_state/loaded = new
	loaded.load_record(record)
	var/datum/job_order/copy
	for(var/id in loaded.orders)
		var/datum/job_order/candidate = loaded.orders[id]
		if(candidate.text == order.text)
			copy = candidate
	TEST_ASSERT(copy, "the saved order is loaded again")
	if(copy)
		TEST_ASSERT_EQUAL(copy.frequency, WORK_FREQUENCY_DAILY, "a saved order keeps its frequency")
		TEST_ASSERT_EQUAL(length(copy.conditions), 1, "a saved order keeps its conditions")
		TEST_ASSERT(copy.conditions[1].kind == "food" && copy.conditions[1].amount == 1, "a saved condition keeps its kind and amount")
		TEST_ASSERT_EQUAL(copy.last_period, order.last_period, "a saved order keeps the period it restarted in")
	qdel(loaded)

	order = null
	if(loose)
		qdel(loose)

/// A condition the test can build without touching the fortress.
/datum/unit_test/fortress_work_orders/proc/work_condition(check, kind, comparison, amount)
	var/datum/work_condition/C = new
	C.from_list(list("check" = check, "kind" = kind, "comparison" = comparison, "amount" = amount))
	return C

/// Finishes an order the way a dwarf would: claimed, then checked off.
/datum/unit_test/fortress_work_orders/proc/complete(datum/fortress_state/fort, mob/living/carbon/human/who, datum/job_order/done)
	fort.claim_order(who, done)
	fort.finish_order(who, done)
	fort.confirm_order(who, done, TRUE)

// Put the fortress back the way it was found, whether Run() finished or an
// assertion returned early, so no later test sees this one's books.
/datum/unit_test/fortress_work_orders/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/datum/stockpile/S as anything in piles)
		fort.remove_stockpile(S)
	if(islist(old_piles))
		fort.stockpiles = old_piles
	if(islist(old_orders))
		fort.orders = old_orders
	fort.caravan_minutes = saved_minutes
	fort.work_counts = null
	if(saved_surface)
		GLOB.surface_z = saved_surface
	if(saved_cave)
		GLOB.bottom_cave_z = saved_cave
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
