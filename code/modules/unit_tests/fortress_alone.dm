/// How dwarves nobody plays get by (dwarfs/code/modules/dwarf_ai): what they sow, eat, compost and buy, how they
/// stand together against a beast, and where their rooms go.
/datum/unit_test/fortress_alone
	var/datum/fortress_state/old_fort
	var/list/made = list()

/datum/unit_test/fortress_alone/Run()
	old_fort = GLOB.fortress
	SSfortress.can_fire = FALSE
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort
	var/turf/base = run_loc_floor_bottom_left
	var/datum/overseer/overseer = fort.overseer
	overseer.x0 = base.x
	overseer.y0 = base.y
	overseer.z0 = base.z
	for(var/i in 1 to 4)
		var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = "Urist Lone[i]", "profession" = "Miner"), locate(base.x + i, base.y + 2, base.z))
		made += H
		fortress_wake_dwarf(H)
		dwarf_ai_take(H)
		H.drop_all_held_items()
		H.set_nutrition(NUTRITION_LEVEL_FULL)
		H.hydration = HYDRATION_LEVEL_NORMAL
	for(var/obj/item/I in range(5, base))
		qdel(I)

	check_rooms(overseer)
	check_seeds(overseer, base)
	check_together(base)
	check_bargain(fort, overseer, base)

/// Two corridors of rooms, one on each side of the stairs, that never overlap.
/datum/unit_test/fortress_alone/proc/check_rooms(datum/overseer/overseer)
	var/list/used = list()
	for(var/slot in 0 to OVERSEER_SLOTS - 1)
		var/list/box = overseer.slot_box(slot)
		TEST_ASSERT_EQUAL(box[2] - box[1], 4, "room [slot] is five wide")
		for(var/dx in box[1] to box[2])
			for(var/dy in box[3] to box[4])
				TEST_ASSERT(!used["[dx] [dy]"], "room [slot] is in the way of room [used["[dx] [dy]"]]")
				TEST_ASSERT(abs(dx) > 1, "room [slot] leaves the stairs alone")
				used["[dx] [dy]"] = slot
	var/list/order = overseer.slots_by_distance()
	TEST_ASSERT_EQUAL(length(order), OVERSEER_SLOTS, "every room has its turn")
	TEST_ASSERT_EQUAL(order[1], "0", "the nearest comes first")
	TEST_ASSERT(order.Find("12") < order.Find("10"), "near rooms behind the stairs come before far ones")

/datum/unit_test/fortress_alone/proc/check_seeds(datum/overseer/overseer, turf/base)
	var/obj/item/growable/seeds/helmet = allocate(/obj/item/growable/seeds/plump_helmet, base)
	var/obj/item/growable/seeds/wheat = allocate(/obj/item/growable/seeds/cave_wheat, base)
	overseer.stocks = list("food" = 0)
	TEST_ASSERT(dwarf_farm_seed_rank(helmet) < dwarf_farm_seed_rank(wheat), "hungry dwarves sow what they can eat")
	overseer.stocks = list("food" = 500)
	TEST_ASSERT(dwarf_farm_seed_rank(helmet) < dwarf_farm_seed_rank(wheat), "and no grain while there is no kitchen")
	var/datum/overseer_room/kitchen = new
	kitchen.plan = "kitchen"
	kitchen.stage = OVERSEER_DONE
	overseer.rooms += kitchen
	TEST_ASSERT(dwarf_farm_seed_rank(wheat) < dwarf_farm_seed_rank(helmet), "with a kitchen and full stores grain comes first")
	overseer.rooms -= kitchen

	var/obj/structure/plant/garden/crop/plump_helmet/food = allocate(/obj/structure/plant/garden/crop/plump_helmet, base)
	TEST_ASSERT(dwarf_farm_feeds(food), "plump helmets feed somebody")
	var/obj/item/growable/plump_helmet/good = allocate(/obj/item/growable/plump_helmet, base)
	TEST_ASSERT(!dwarf_ai_compost_fit(good), "good food is no compost")
	good.rotten = TRUE
	TEST_ASSERT(dwarf_ai_compost_fit(good), "rotten food is")
	qdel(food)

/datum/unit_test/fortress_alone/proc/check_together(turf/base)
	var/mob/living/carbon/human/H = made[1]
	var/mob/living/simple_animal/hostile/troll/troll = allocate(/mob/living/simple_animal/hostile/troll, locate(base.x + 2, base.y + 3, base.z))
	troll.toggle_ai(AI_OFF)
	TEST_ASSERT(!dwarf_ai_stands_together(H, troll), "bare hands are no match for a troll")
	for(var/mob/living/carbon/human/other as anything in made)
		other.put_in_hands(allocate(/obj/item/battleaxe, get_turf(other)))
	TEST_ASSERT(dwarf_ai_stands_together(H, troll), "four with axes are")
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon, locate(base.x + 3, base.y + 3, base.z))
	beast.toggle_ai(AI_OFF)
	TEST_ASSERT(!dwarf_ai_stands_together(H, beast), "nobody runs at a great beast like that")
	var/datum/ai_controller/dwarf/controller = H.ai_controller
	TEST_ASSERT(isnull(dwarf_ai_dropped_weapon(H, controller)), "who holds an axe looks for no other")
	for(var/mob/living/carbon/human/other as anything in made)
		other.drop_all_held_items()
	TEST_ASSERT(istype(dwarf_ai_dropped_weapon(H, controller), /obj/item/battleaxe), "who dropped it picks it up")
	H.set_nutrition(10)
	TEST_ASSERT(!dwarf_ai_stands_together(H, troll), "a starving dwarf with bare hands runs")
	H.put_in_hands(allocate(/obj/item/battleaxe, get_turf(H)))
	TEST_ASSERT(dwarf_ai_stands_together(H, troll), "one with an axe runs no more")
	H.set_nutrition(NUTRITION_LEVEL_FULL)
	qdel(beast)
	qdel(troll)
	for(var/obj/item/battleaxe/axe in range(5, base))
		qdel(axe)

/datum/unit_test/fortress_alone/proc/check_bargain(datum/fortress_state/fort, datum/overseer/overseer, turf/base)
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, base)
	overseer.stocks = list("food" = 500, "planks" = 500, "cloth" = 500, "bars" = 0)
	TEST_ASSERT(overseer.shopping_list()[1] != "copper", "a fortress without a tool buys that first")
	for(var/path in overseer.tools_wanted())
		allocate(path, get_turf(made[3]))
	TEST_ASSERT_EQUAL(overseer.shopping_list()[1], "copper", "then metal")
	var/mob/living/carbon/human/trader = made[2]
	trader.forceMove(locate(base.x + 1, base.y, base.z))
	TEST_ASSERT(fort.caravan_arrive(list("beer" = 1), quiet = TRUE), "the caravan comes")
	fort.positions.Cut()
	overseer.leader()
	var/obj/item/statue/stone/statue = allocate(/obj/item/statue/stone, get_turf(depot))
	statue.for_merchants = TRUE
	TEST_ASSERT(statue in overseer.wares_at_depot(), "the statue lies ready to be sold")
	fort.caravan.stock = list("beer" = 1)
	TEST_ASSERT(!overseer.deal(trader), "a statue is not given for a flask of beer")
	fort.caravan.stock = list("beer" = 1, "copper" = 12)
	TEST_ASSERT(overseer.deal(trader), "but for bars it is")
	TEST_ASSERT(fort.caravan.stock["copper"] < 12, "and they get them")
	QDEL_NULL(fort.caravan)
	for(var/obj/item/I in range(5, base))
		qdel(I)

/datum/unit_test/fortress_alone/Destroy()
	for(var/mob/living/carbon/human/H as anything in made)
		qdel(H)
	made.Cut()
	if(old_fort)
		GLOB.fortress = old_fort
	SSfortress.can_fire = TRUE
	return ..()
