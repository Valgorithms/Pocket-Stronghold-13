/// The home caravan trades at the depot: fair deals go through, values show by
/// appraisal, only the broker trades while there is one, and a caravan at the
/// depot survives a save.
/datum/unit_test/fortress_trade/Run()
	TEST_ASSERT_EQUAL(appraised_value_text(123, SKILL_LEVEL_NONE), "~100?", "A poor appraiser should guess to the nearest 50")
	TEST_ASSERT_EQUAL(appraised_value_text(123, SKILL_LEVEL_COMPETENT), "~120", "A fair appraiser should see values to the nearest 10")
	TEST_ASSERT_EQUAL(appraised_value_text(123, SKILL_LEVEL_PROFICIENT), "123", "A good appraiser should see exact values")
	TEST_ASSERT_EQUAL(trade_mood(9, 10), "bad", "Giving less than taken should be refused")
	TEST_ASSERT_EQUAL(trade_mood(10, 10), "average", "An even trade should be barely fair")
	TEST_ASSERT_EQUAL(trade_mood(20, 10), "good", "Giving much more should please the merchants")

	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("exported_wealth", "trade_enabled", "caravans_traded", "merchant_profit"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)

	var/turf/base = run_loc_floor_bottom_left
	var/turf/middle = locate(base.x + 2, base.y + 2, base.z)
	TEST_ASSERT(isnull(fort.caravan_arrive(list("copper" = 2))), "A caravan should turn back with no depot")
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, middle)
	var/datum/caravan/caravan = fort.caravan_arrive(list("copper" = 2))
	TEST_ASSERT(!isnull(caravan), "A caravan should arrive at the depot")
	TEST_ASSERT(!isnull(caravan.wagon?.resolve()), "The caravan should park a wagon")

	var/mob/living/carbon/human/trader = allocate(/mob/living/carbon/human, base)
	trader.set_species(/datum/species/dwarf)
	var/obj/item/ingot/iron = allocate(/obj/item/ingot, locate(middle.x + 1, middle.y, middle.z))
	iron.grade = 6
	var/obj/item/ingot/far = allocate(/obj/item/ingot, locate(middle.x + 2, middle.y, middle.z))
	var/list/goods = fort.depot_goods()
	TEST_ASSERT(iron in goods, "Goods beside the depot should be for sale")
	TEST_ASSERT(!(far in goods), "Goods two tiles away should not be for sale")

	caravan.wanted["copper"] = 1
	TEST_ASSERT(!fort.make_trade(trader), "Taking without giving should be refused")
	TEST_ASSERT_EQUAL(caravan.stock["copper"], 2, "A refused trade should take nothing")
	caravan.wanted["copper"] = 1
	caravan.offered[REF(iron)] = WEAKREF(iron)
	var/copper_value = caravan_good_value("copper")
	TEST_ASSERT(copper_value > 0 && copper_value <= 120, "A copper ingot should be worth something, and less than a top iron ingot")
	TEST_ASSERT(fort.make_trade(trader), "A fair trade should go through")
	TEST_ASSERT(QDELETED(iron), "Goods given should leave with the caravan")
	TEST_ASSERT_EQUAL(caravan.stock["copper"], 1, "One copper ingot should have been bought")
	TEST_ASSERT(!isnull(locate(/obj/item/ingot) in middle), "Bought goods should be left at the depot")
	TEST_ASSERT_EQUAL(fort.exported_wealth, saved_vars["exported_wealth"] + 120, "Goods given should count as exported wealth")
	TEST_ASSERT(fort.trade_enabled, "Trading should open the fortress to trade")

	var/mob/living/carbon/human/broker = allocate(/mob/living/carbon/human, base)
	broker.set_species(/datum/species/dwarf)
	fort.set_position(FORTRESS_POSITION_BROKER, broker, TRUE)
	TEST_ASSERT(fort.may_trade(broker), "The broker should trade")
	TEST_ASSERT(!fort.may_trade(trader), "Nobody else should trade while there is a broker")
	fort.set_position(FORTRESS_POSITION_BROKER, null)

	var/list/record = fort.caravan_save_record(list())
	QDEL_NULL(fort.caravan)
	fort.caravan_load_record(record)
	TEST_ASSERT(!isnull(fort.caravan), "A caravan at the depot should come back from the save")
	TEST_ASSERT_EQUAL(fort.caravan.stock["copper"], 1, "The caravan should keep its goods through a save")
	TEST_ASSERT(fort.caravan.traded, "The caravan should remember it traded")

	QDEL_NULL(fort.caravan)
	qdel(depot)
	for(var/obj/item/ingot/bought in middle)
		qdel(bought)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)
