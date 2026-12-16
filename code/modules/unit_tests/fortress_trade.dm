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

/// The trade window's rules: margins by appraisal, counteroffers, annoyance at a
/// repeated offer, gifts, seizing and the wagon's weight.
/datum/unit_test/fortress_trade_rules/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("exported_wealth", "trade_enabled", "caravans_traded", "merchant_profit", "home_relations", "gift_credit"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)
	var/turf/base = run_loc_floor_bottom_left
	var/turf/middle = locate(base.x + 2, base.y + 2, base.z)
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, middle)
	var/datum/caravan/caravan = fort.caravan_arrive(list("copper" = 3))
	var/mob/living/carbon/human/trader = allocate(/mob/living/carbon/human, base)
	trader.set_species(/datum/species/dwarf)

	TEST_ASSERT(!fort.deal_acceptable(110, 100, trader), "An unskilled trader should need more than 10% profit")
	TEST_ASSERT(fort.deal_acceptable(150, 100, trader), "50% profit should always be taken")
	trader.set_experience(/datum/skill/appraisal, SKILL_EXP_LEGEND, TRUE)
	TEST_ASSERT(fort.deal_acceptable(110, 100, trader), "A legendary appraiser should get by with 10% profit")

	var/obj/item/ingot/iron = allocate(/obj/item/ingot, locate(middle.x + 1, middle.y, middle.z))
	iron.grade = 6
	caravan.wanted["copper"] = 1
	TEST_ASSERT(!fort.make_trade(trader), "Taking without giving should be refused")
	TEST_ASSERT(caravan.counter[REF(iron)], "The merchants should counter by asking for the iron at the depot")
	var/mood = caravan.mood
	TEST_ASSERT(!fort.make_trade(trader), "The same refused deal should be refused again")
	TEST_ASSERT_EQUAL(caravan.mood, mood - 1, "Repeating a refused offer straight away should annoy the merchants")
	TEST_ASSERT(fort.accept_counteroffer(trader), "Accepting the counteroffer should make the trade")
	TEST_ASSERT(QDELETED(iron), "The countered goods should leave with the caravan")
	TEST_ASSERT_EQUAL(caravan.stock["copper"], 2, "One copper ingot should have been bought")
	var/obj/item/ingot/bought = locate(/obj/item/ingot) in middle
	TEST_ASSERT(bought?.foreign_goods, "Bought goods should be marked as the caravan's")

	caravan.offered[REF(bought)] = WEAKREF(bought)
	TEST_ASSERT(!fort.give_gift(trader), "Goods bought from a caravan should not be gifted")
	caravan.offered.Cut()
	var/obj/item/ingot/gift = allocate(/obj/item/ingot, locate(middle.x - 1, middle.y, middle.z))
	var/relations = fort.home_relations
	caravan.offered[REF(gift)] = WEAKREF(gift)
	TEST_ASSERT(fort.give_gift(trader), "The fortress's own goods should be gifted")
	TEST_ASSERT(fort.home_relations > relations, "A gift should raise relations")
	TEST_ASSERT(fort.gift_credit > 0, "A gift should count toward next year's caravan")

	var/obj/item/ingot/heavy = allocate(/obj/item/ingot, locate(middle.x, middle.y + 1, middle.z))
	heavy.grade = 6
	caravan.capacity = caravan.load()
	caravan.offered[REF(heavy)] = WEAKREF(heavy)
	TEST_ASSERT(!fort.give_gift(trader), "A full wagon should not take more goods")
	caravan.capacity = CARAVAN_CAPACITY
	caravan.offered.Cut()

	caravan.wanted["copper"] = 1
	TEST_ASSERT(!fort.seize_goods(trader), "The home caravan should not be robbed")
	caravan.home = FALSE
	TEST_ASSERT(fort.seize_goods(trader), "A foreign caravan can be robbed")
	TEST_ASSERT(isnull(fort.caravan), "Robbed merchants should leave at once")
	var/found_stolen = FALSE
	for(var/obj/item/ingot/I in middle)
		if(I.stolen_goods)
			found_stolen = TRUE
		qdel(I)
	TEST_ASSERT(found_stolen, "Seized goods should be marked stolen")

	QDEL_NULL(fort.caravan)
	qdel(depot)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)

/// The liaison comes with the caravan, names the civilization's wants, and the
/// leader's signed agreement fills and prices next year's caravan.
/datum/unit_test/fortress_liaison/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("home", "requests", "last_caravan_profit", "reported_wealth", "home_relations", "exported_wealth", "merchant_profit", "trade_enabled", "caravans_traded", "gift_credit"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)
	fort.home = list("name" = "The Test Halls", "population" = 300, "settlements" = 3, "nearest" = "Testhill", "distance" = 4)
	fort.requests = list()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/middle = locate(base.x + 2, base.y + 2, base.z)
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, middle)
	var/mob/living/carbon/human/leader = allocate(/mob/living/carbon/human, base)
	leader.set_species(/datum/species/dwarf)
	var/mob/living/carbon/human/other = allocate(/mob/living/carbon/human, base)
	other.set_species(/datum/species/dwarf)
	fort.set_position(FORTRESS_POSITION_MAYOR, leader, TRUE)

	var/datum/caravan/caravan = fort.caravan_arrive(list("copper" = 2))
	TEST_ASSERT(caravan.liaison, "The liaison should come with the home caravan while the fortress has a leader")
	TEST_ASSERT_EQUAL(length(caravan.wants), 3, "The liaison should name three kinds of wanted goods")
	TEST_ASSERT_EQUAL(fort.reported_wealth, fort.created_wealth + fort.exported_wealth, "The liaison should report the wealth home")

	caravan.wants = list("metal bars")
	var/obj/item/ingot/iron = allocate(/obj/item/ingot, locate(middle.x + 1, middle.y, middle.z))
	TEST_ASSERT_EQUAL(fort.trade_value_of(iron), fortress_item_value(iron) * 1.5, "Wanted goods should be worth half again to the merchants")

	TEST_ASSERT(!fort.set_draft_request(other, "iron", 2), "Only the leader should make the agreement")
	TEST_ASSERT(fort.set_draft_request(leader, "iron", 2), "The leader should mark what the fortress wants")
	TEST_ASSERT(fort.sign_agreement(leader), "The leader should sign the agreement")
	TEST_ASSERT_EQUAL(fort.requests["iron"], 2, "The signed agreement should be in force")
	TEST_ASSERT(!fort.set_draft_request(leader, "iron", 3), "A signed agreement should not change")
	caravan.profit = 600
	fort.caravan_leave("The test caravan left.")
	TEST_ASSERT_EQUAL(fort.last_caravan_profit, 600, "The merchants' profit should be remembered")
	TEST_ASSERT_EQUAL(fort.requests["iron"], 2, "A signed agreement should outlast the caravan")

	var/list/stock = fort.caravan_stock()
	TEST_ASSERT(stock["iron"] >= 5, "Next year's caravan should bring what was asked for")
	caravan = fort.caravan_arrive(list("iron" = 6))
	TEST_ASSERT(abs(fort.caravan_price("iron") - caravan_good_value("iron") * 1.2) < 0.01, "Goods asked for should cost 10% more for each level")
	fort.caravan_leave("The test caravan left.")
	TEST_ASSERT_EQUAL(length(fort.requests), 0, "A caravan leaving with nothing signed should leave no agreement")

	var/list/record = fort.liaison_save_record(list("requests" = list()))
	record["requests"] = list("iron" = 2, "nonsense" = 3)
	fort.liaison_load_record(record)
	TEST_ASSERT_EQUAL(fort.requests["iron"], 2, "The agreement should survive a save")
	TEST_ASSERT(isnull(fort.requests["nonsense"]), "Unknown goods should be dropped from a saved agreement")

	fort.set_position(FORTRESS_POSITION_MAYOR, null)
	var/relations = fort.home_relations
	caravan = fort.caravan_arrive(list("copper" = 1))
	if(!fort.leader_alive())
		TEST_ASSERT(!caravan.liaison, "With no leader the liaison should go home")
		TEST_ASSERT_EQUAL(fort.home_relations, relations - 2, "A liaison sent home unhappy should lower relations")
	TEST_ASSERT(islist(fort.short_supplies()), "Short supplies should be a list")

	QDEL_NULL(fort.caravan)
	qdel(depot)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)
