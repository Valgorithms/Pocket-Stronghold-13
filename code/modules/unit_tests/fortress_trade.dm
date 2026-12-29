/// The home caravan trades at the depot: fair deals go through, values show by
/// appraisal, only the broker trades while there is one, and a caravan at the
/// depot survives a save.
/datum/unit_test/fortress_trade/Run()
	TEST_ASSERT_EQUAL(appraised_value_text(123, SKILL_LEVEL_NONE), "maybe 100", "A poor appraiser should guess to the nearest 50")
	TEST_ASSERT_EQUAL(appraised_value_text(123, SKILL_LEVEL_COMPETENT), "about 120", "A fair appraiser should see values to the nearest 10")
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
	// An unplayed dwarf an earlier test left would speak for the fortress.
	var/list/old_dwarves = GLOB.dwarf_list
	GLOB.dwarf_list = list()
	caravan = fort.caravan_arrive(list("copper" = 1))
	GLOB.dwarf_list = old_dwarves
	if(!fort.leader_alive())
		TEST_ASSERT(!caravan.liaison, "With no leader the liaison should go home")
		TEST_ASSERT_EQUAL(fort.home_relations, relations - 2, "A liaison sent home unhappy should lower relations")
	TEST_ASSERT(islist(fort.short_supplies()), "Short supplies should be a list")

	QDEL_NULL(fort.caravan)
	qdel(depot)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)

/// Other civilizations: the world lists trade partners, their caravans come once the
/// fortress is worth the trip, elves refuse wood, nobody takes back goods seized from
/// them, and a big loss means war.
/datum/unit_test/fortress_foreign_trade/Run()
	var/datum/world_params/params = new
	params.set_size(33)
	var/datum/fortress_world/world_made
	for(var/seed in 4242 to 4249)
		var/datum/fortress_world/candidate = new
		if(!candidate.generate(params, seed))
			world_made = candidate
			break
	TEST_ASSERT(world_made, "A world should be made")
	var/list/home = world_made.home_for(16, 16)
	var/list/partners = world_made.trade_partners(16, 16, home["name"], 64)
	TEST_ASSERT(length(partners) > 0, "A world should have trade partners in reach")
	for(var/list/entry in partners)
		TEST_ASSERT(entry["civ"] != home["name"], "The home civilization should not be a foreign trade partner")
		TEST_ASSERT(entry["race"] in list("dwarf", "human", "elf"), "Only peaceful races should trade")
	TEST_ASSERT(isnull(traders_check(partners)), "The world's trade partners should pass the site check")
	TEST_ASSERT(traders_check(list(list("civ" = 5))), "A bad trade partner should be refused")

	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("civ_relations", "civ_losses", "civ_wars", "foreign_next", "messengers", "called_caravans", "caravan_minutes", "created_wealth", "exported_wealth", "merchant_profit", "trade_enabled", "caravans_traded"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)
	fort.civ_relations = list()
	fort.civ_losses = list()
	fort.civ_wars = list()
	fort.foreign_next = list()
	fort.called_caravans = list()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/middle = locate(base.x + 2, base.y + 2, base.z)
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, middle)
	var/mob/living/carbon/human/trader = allocate(/mob/living/carbon/human, base)
	trader.set_species(/datum/species/dwarf)
	var/list/elves = list("civ" = "The Test Groves", "race" = "elf", "nearest" = "Leafhome", "distance" = 4)

	fort.created_wealth = 0
	fort.exported_wealth = 0
	TEST_ASSERT(fort.foreign_refusal(elves), "A poor fortress should not be worth the elves' trip")
	TEST_ASSERT(isnull(fort.foreign_refusal(elves, TRUE)), "A messenger's call should bring them anyway")
	fort.caravan_minutes = race_season_offset("elf")
	fort.check_foreign_caravans(list(elves))
	TEST_ASSERT(isnull(fort.caravan), "The elves should stay home while the fortress is poor")
	fort.created_wealth = 100000
	fort.caravan_minutes = CARAVAN_YEAR_MINUTES + race_season_offset("elf")
	fort.check_foreign_caravans(list(elves))
	var/datum/caravan/caravan = fort.caravan
	TEST_ASSERT(caravan && !caravan.home && caravan.race == "elf", "The elves' caravan should come in its season once the fortress is worth it")
	for(var/id in caravan.stock)
		TEST_ASSERT(id in race_goods("elf"), "Elves should only sell goods elves make")

	var/obj/item/stack/sheet/planks/wood = allocate(/obj/item/stack/sheet/planks, locate(middle.x + 1, middle.y, middle.z))
	TEST_ASSERT(race_refuses("elf", wood), "Elves should refuse wood")
	caravan.stock = list("plump_helmet" = 3)
	caravan.wanted["plump_helmet"] = 1
	caravan.offered[REF(wood)] = WEAKREF(wood)
	TEST_ASSERT(!fort.make_trade(trader), "Offering wood to elves should end the trade")
	TEST_ASSERT(isnull(fort.caravan), "Offended elves should leave at once")
	TEST_ASSERT_EQUAL(fort.civ_relation("The Test Groves"), 25, "Offending the elves should cost relations")

	caravan = fort.caravan_arrive(list("plump_helmet" = 3), from = elves)
	var/obj/item/ingot/loot = allocate(/obj/item/ingot, locate(middle.x - 1, middle.y, middle.z))
	loot.grade = 6
	loot.stolen_goods = TRUE
	loot.foreign_goods = "The Test Groves"
	caravan.wanted["plump_helmet"] = 1
	caravan.offered[REF(loot)] = WEAKREF(loot)
	TEST_ASSERT(!fort.make_trade(trader), "Merchants should not take back goods seized from them")
	TEST_ASSERT(fort.caravan == caravan, "Recognising their stolen goods should not drive them off")
	caravan.offered.Cut()

	fort.civ_losses["The Test Groves"] = 499
	caravan.wanted["plump_helmet"] = 1
	TEST_ASSERT(fort.seize_goods(trader), "A foreign caravan can be robbed")
	TEST_ASSERT("The Test Groves" in fort.civ_wars, "A big loss should mean war")
	TEST_ASSERT(fort.foreign_refusal(elves, TRUE), "A civilization at war should not trade, even when called")

	var/list/record = fort.foreign_save_record(list())
	fort.civ_wars = list()
	fort.foreign_load_record(json_decode(json_encode(record)))
	TEST_ASSERT("The Test Groves" in fort.civ_wars, "Wars should survive a save")
	TEST_ASSERT(fort.civ_losses["The Test Groves"] >= 500, "Losses should survive a save")

	for(var/obj/item/I in middle)
		qdel(I)
	QDEL_NULL(fort.caravan)
	qdel(depot)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)

/// The world economy: seasons make, use and trade goods, prices follow stock, a
/// fortress's trade flows into the buying civilization's stock once, and caravans
/// trade at the world's prices.
/datum/unit_test/world_economy/Run()
	var/datum/world_params/params = new
	params.set_size(33)
	var/datum/fortress_world/world_made
	for(var/seed in 4242 to 4249)
		var/datum/fortress_world/candidate = new
		if(!candidate.generate(params, seed))
			world_made = candidate
			break
	TEST_ASSERT(world_made, "A world should be made")
	for(var/n in 1 to 4)
		world_made.run_season()
	TEST_ASSERT_EQUAL(world_made.economy_season, 4, "Four seasons should have run")
	for(var/list/civ in world_made.civs)
		var/list/prices = world_made.civ_prices(civ)
		for(var/kind in trade_categories())
			TEST_ASSERT(prices[kind] >= 0.5 && prices[kind] <= 2, "Prices should stay between 0.5 and 2")
	var/list/dwarves = world_made.civ_of_race("dwarf")
	var/list/stock = world_made.stock_of(dwarves)
	stock["metal bars"] = 10
	var/dear = world_made.civ_prices(dwarves)["metal bars"]
	TEST_ASSERT_EQUAL(world_made.absorb_fortress_trade("abcd1234", list("trade" = list("[dwarves["name"]]" = list("metal bars" = list(1000, 0))))), 100, "Goods a fortress sold should enter the buyer's stock")
	TEST_ASSERT_EQUAL(stock["metal bars"], 110, "1000 worth of bars should be 100 units")
	TEST_ASSERT(world_made.civ_prices(dwarves)["metal bars"] <= dear, "More stock should not raise the price")
	TEST_ASSERT_EQUAL(world_made.absorb_fortress_trade("abcd1234", list("trade" = list("[dwarves["name"]]" = list("metal bars" = list(1000, 0))))), 0, "The same trade should only be taken in once")
	world_made.absorb_fortress_trade("abcd1234", list("trade" = list("[dwarves["name"]]" = list("metal bars" = list(1500, 200)))))
	TEST_ASSERT_EQUAL(stock["metal bars"], 140, "Only what is new should be taken in, less what was bought")
	var/list/prices_for = world_made.prices_for(list(dwarves["name"], "Nobody"))
	TEST_ASSERT(islist(prices_for[dwarves["name"]]) && isnull(prices_for["Nobody"]), "Prices should be given for known civilizations only")
	TEST_ASSERT(isnull(prices_check(prices_for)), "The world's prices should pass the site check")
	TEST_ASSERT(prices_check(list("X" = list("food" = 99))), "Bad prices should be refused")
	var/datum/fortress_world/reloaded = new
	TEST_ASSERT(isnull(reloaded.from_list(json_decode(json_encode(world_made.to_list())))), "The world should reload")
	TEST_ASSERT_EQUAL(reloaded.economy_season, 4, "The economy should survive a save")
	TEST_ASSERT_EQUAL(reloaded.stock_of(reloaded.civ_of_race("dwarf"))["metal bars"], 140, "Stocks should survive a save")

	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_trade = fort.civ_trade
	fort.civ_trade = list()
	fort.price_override = list("The Test Halls" = list("metal bars" = 2))
	var/turf/middle = locate(run_loc_floor_bottom_left.x + 2, run_loc_floor_bottom_left.y + 2, run_loc_floor_bottom_left.z)
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, middle)
	var/datum/caravan/caravan = fort.caravan_arrive(list("iron" = 2), quiet = TRUE)
	caravan.civ_name = "The Test Halls"
	var/obj/item/ingot/iron = allocate(/obj/item/ingot)
	TEST_ASSERT_EQUAL(fort.trade_value_of(iron), fortress_item_value(iron) * 2, "Scarce goods should fetch the civilization's higher price")
	TEST_ASSERT_EQUAL(fort.caravan_price("iron"), caravan_good_value("iron") * 2, "The caravan should ask its civilization's price")
	fort.record_deal(list(iron), list("iron" = 1))
	var/list/totals = fort.civ_trade["The Test Halls"]["metal bars"]
	TEST_ASSERT(totals[1] > 0 && totals[2] > 0, "Both sides of a deal should be recorded for the lobby")
	var/datum/fortress_state/loaded = new
	loaded.load_relations_record(json_decode(json_encode(fort.relations_record())))
	TEST_ASSERT_EQUAL(loaded.civ_trade["The Test Halls"]["metal bars"][1], totals[1], "The trade record should survive a save")
	QDEL_NULL(fort.caravan)
	qdel(depot)
	fort.price_override = null
	fort.civ_trade = saved_trade

/// Tribute by demand: a strong enough fortress makes a trade partner pay tribute,
/// which arrives at the depot in its season; a weak one only insults it.
/datum/unit_test/fortress_tribute/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("civ_relations", "civ_wars", "civ_tribute", "tribute_demands", "foreign_next", "called_caravans", "caravan_minutes", "title", "civ_trade"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)
	fort.civ_relations = list()
	fort.civ_wars = list()
	fort.civ_tribute = list()
	fort.tribute_demands = list()
	fort.foreign_next = list()
	fort.called_caravans = list()
	fort.civ_trade = list()
	fort.caravan_minutes = 0
	fort.title = FORTRESS_TITLE_OUTPOST
	var/turf/base = run_loc_floor_bottom_left
	var/turf/middle = locate(base.x + 2, base.y + 2, base.z)
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, middle)
	var/mob/living/carbon/human/boss = allocate(/mob/living/carbon/human, base)
	boss.set_species(/datum/species/dwarf)
	fort.set_position(FORTRESS_POSITION_MAYOR, boss, TRUE)
	TEST_ASSERT(fort.is_leader(boss), "The test dwarf should lead the fortress")
	var/list/humans = list("civ" = "The Test Kingdom", "race" = "human", "nearest" = "Testford", "distance" = 2, "population" = 400)
	var/list/elves = list("civ" = "The Test Groves", "race" = "elf", "nearest" = "Leafhome", "distance" = 2, "population" = 80)
	TEST_ASSERT(isnull(traders_check(list(humans, elves))), "Trade partners with a population should pass the site check")
	TEST_ASSERT(traders_check(list(list("civ" = "x", "race" = "elf", "distance" = 1, "population" = "many"))), "A bad population should be refused")

	var/unarmed = fort.fortress_strength()
	var/obj/item/sword/blade = allocate(/obj/item/sword)
	boss.put_in_hands(blade)
	TEST_ASSERT(dwarf_is_armed(boss), "A dwarf holding a sword is armed")
	TEST_ASSERT(fort.fortress_strength() > unarmed, "An armed dwarf should make the fortress stronger")
	TEST_ASSERT(fort.tribute_needed(humans) > fort.tribute_needed(elves), "A bigger civilization should need a stronger fortress")

	TEST_ASSERT(fort.demand_tribute(boss, "The Test Kingdom", humans), "The leader can demand tribute")
	TEST_ASSERT(!("The Test Kingdom" in fort.civ_tribute), "A big kingdom should refuse a weak fortress")
	TEST_ASSERT_EQUAL(fort.civ_relation("The Test Kingdom"), 20, "A refused demand should insult them")
	TEST_ASSERT(!fort.demand_tribute(boss, "The Test Kingdom", humans), "Tribute can only be demanded once a year")

	fort.title = FORTRESS_TITLE_METROPOLIS
	TEST_ASSERT(fort.fortress_strength() >= fort.tribute_needed(elves), "A metropolis should be strong enough for a small civilization")
	TEST_ASSERT(fort.demand_tribute(boss, "The Test Groves", elves), "The leader can demand tribute of the elves")
	TEST_ASSERT("The Test Groves" in fort.civ_tribute, "The elves should give in to a strong fortress")
	TEST_ASSERT_EQUAL(fort.civ_relation("The Test Groves"), 40, "Giving in should cost relations")

	var/list/row = fort.partners_data(boss)
	TEST_ASSERT(islist(row), "Partners data should be a list")

	var/goods_before = 0
	for(var/obj/item/I in middle)
		goods_before++
	fort.caravan_minutes = race_season_offset("elf")
	fort.check_foreign_caravans(list(elves))
	TEST_ASSERT(isnull(fort.caravan), "A tributary should not set up as a trading caravan")
	var/goods_after = 0
	for(var/obj/item/I in middle)
		goods_after++
		TEST_ASSERT_EQUAL(I.foreign_goods, "The Test Groves", "Tribute goods should be marked as the elves' goods")
	TEST_ASSERT(goods_after > goods_before, "Tribute should leave goods at the depot")
	TEST_ASSERT_EQUAL(fort.civ_relation("The Test Groves"), 35, "Each tribute should cost relations")
	TEST_ASSERT(islist(fort.civ_trade["The Test Groves"]), "Tribute should be recorded for the world economy")

	var/list/record = fort.foreign_save_record(list())
	fort.civ_tribute = list()
	fort.tribute_demands = list()
	fort.foreign_load_record(json_decode(json_encode(record)))
	TEST_ASSERT("The Test Groves" in fort.civ_tribute, "Tribute should survive a save")
	TEST_ASSERT(isnum(fort.tribute_demands["The Test Kingdom"]), "Demands should survive a save")

	TEST_ASSERT(fort.release_tribute(boss, "The Test Groves"), "The leader can release a tributary")
	TEST_ASSERT(!("The Test Groves" in fort.civ_tribute), "A released civilization should stop paying")
	fort.civ_tribute |= "The Test Groves"
	fort.declare_war("The Test Groves")
	TEST_ASSERT(!("The Test Groves" in fort.civ_tribute), "War should end tribute")

	fort.set_position(FORTRESS_POSITION_MAYOR, null)
	for(var/obj/item/I in middle)
		qdel(I)
	qdel(depot)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)
