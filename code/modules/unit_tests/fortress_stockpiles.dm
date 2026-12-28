/// Stockpiles: marked out without overlap, they count what lies in them (stacks by
/// amount, crates too), are saved, and send hauling orders for goods lying about.
/datum/unit_test/fortress_stockpiles

/datum/unit_test/fortress_stockpiles/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/old_piles = fort.stockpiles
	var/list/old_orders = fort.orders
	fort.stockpiles = list()
	fort.orders = list()
	var/turf/base = run_loc_floor_bottom_left

	var/result = fort.add_stockpile("Bars", "metal bars", base.x, base.y, base.z, 2, 2)
	TEST_ASSERT(istype(result, /datum/stockpile), "A stockpile is marked out")
	var/datum/stockpile/bars = result
	TEST_ASSERT_EQUAL(length(bars.tiles), 4, "Its floor is tinted")
	TEST_ASSERT(istext(fort.add_stockpile("Overlap", "food", base.x + 1, base.y + 1, base.z, 2, 2)), "Stockpiles may not overlap")
	TEST_ASSERT_EQUAL(fort.stockpile_at(locate(base.x + 1, base.y + 1, base.z)), bars, "The stockpile is found by its tiles")

	allocate(/obj/item/ingot, base)
	allocate(/obj/item/ingot, locate(base.x + 1, base.y, base.z))
	var/obj/item/stack/sheet/planks/planks = allocate(/obj/item/stack/sheet/planks, locate(base.x, base.y + 1, base.z))
	planks.amount = 7
	var/list/counts = bars.count()
	TEST_ASSERT_EQUAL(counts["metal bars"], 2, "Bars on the stockpile are counted")
	TEST_ASSERT_EQUAL(counts["stone and wood"], 7, "A stack counts by its amount")
	TEST_ASSERT(findtext(json_encode(fort.zones_ui_data()), "\"kind\":\"metal bars\",\"count\":2"), "The Stocks page counts what lies in the stockpile")

	// Storeys: a stockpile in the rock below the same tiles is another stockpile.
	var/below = fort.add_stockpile("Cellar", "food", base.x, base.y, base.z, 2, 2, -1)
	TEST_ASSERT(istype(below, /datum/stockpile), "A stockpile on another storey does not overlap")
	var/datum/stockpile/cellar = below
	TEST_ASSERT_EQUAL(fort.stockpile_at(base, -1), cellar, "The stockpile is found by its storey")
	var/obj/item/ingot/deep = allocate(/obj/item/ingot, base)
	deep.storey = -1
	TEST_ASSERT_EQUAL(bars.count()["metal bars"], 2, "A bar on another storey is not in the surface stockpile")
	TEST_ASSERT_EQUAL(cellar.count()["metal bars"], 1, "It is in the stockpile of its storey")
	fort.remove_stockpile(cellar)
	qdel(deep)

	var/list/record = list()
	fort.stockpiles_save_record(record)
	var/datum/fortress_state/loaded = new
	loaded.stockpiles_load_record(json_decode(json_encode(record)))
	TEST_ASSERT_EQUAL(length(loaded.stockpiles), 1, "Stockpiles are saved")
	var/datum/stockpile/copy = loaded.stockpiles[1]
	TEST_ASSERT(copy.name == "Bars" && copy.kind == "metal bars" && copy.x2 == bars.x2 && copy.storey == 0, "A saved stockpile keeps its name, kind, size and storey")
	qdel(loaded)

	var/mob/living/carbon/human/manager = allocate(/mob/living/carbon/human, base)
	manager.set_species(/datum/species/dwarf)
	var/posted = fort.post_hauling_orders(manager, list("metal bars" = 9, "food" = 3))
	TEST_ASSERT_EQUAL(posted, 1, "Loose bars get one hauling order")
	var/datum/job_order/order = fort.orders[fort.orders[1]]
	TEST_ASSERT(findtext(order.text, "Haul 9 metal bars to the Bars stockpile"), "The order says what to haul where")
	TEST_ASSERT_EQUAL(fort.post_hauling_orders(manager, list("metal bars" = 2)), 0, "A few loose goods need no order")

	fort.remove_stockpile(bars)
	TEST_ASSERT(!fort.stockpile_at(base), "A removed stockpile is gone")
	fort.stockpiles = old_piles
	fort.orders = old_orders
