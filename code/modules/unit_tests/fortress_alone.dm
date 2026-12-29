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
	check_threats(base)
	check_bargain(fort, overseer, base)
	check_corner(base)
	check_metal(overseer, base)
	check_harvest(base)
	check_gathering(fort, base)
	check_water(overseer, base)

/// One whose picks are too soft for the rock below: that of the test room is soft.
/datum/overseer/hard_rock/wants_iron()
	return TRUE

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
	TEST_ASSERT(dwarf_farm_seed_rank(wheat) < dwarf_farm_seed_rank(helmet), "a little grain is sown for torches")
	var/grain_kept = GLOB.growables_kept[/obj/item/growable/cave_wheat]
	GLOB.growables_kept[/obj/item/growable/cave_wheat] = 10
	TEST_ASSERT(dwarf_farm_seed_rank(helmet) < dwarf_farm_seed_rank(wheat), "and no grain while there is no kitchen")
	var/datum/overseer_room/kitchen = new
	kitchen.plan = "kitchen"
	kitchen.stage = OVERSEER_DONE
	overseer.rooms += kitchen
	TEST_ASSERT(dwarf_farm_seed_rank(wheat) < dwarf_farm_seed_rank(helmet), "with a kitchen and full stores grain comes first")
	overseer.rooms -= kitchen
	GLOB.growables_kept[/obj/item/growable/cave_wheat] = grain_kept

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
	TEST_ASSERT(!dwarf_ai_stands_together(H, troll), "a hungry dwarf with bare hands runs")
	H.set_nutrition(0)
	TEST_ASSERT(dwarf_ai_stands_together(H, troll), "one who has nothing left to lose does not")
	H.set_nutrition(10)
	var/obj/item/pickaxe/pick = allocate(/obj/item/pickaxe, get_turf(H))
	H.equip_to_slot_or_del(pick, ITEM_SLOT_BELT)
	if(!QDELETED(pick))
		TEST_ASSERT_EQUAL(dwarf_ai_club(H), pick, "a pick on the belt will do for a club")
		TEST_ASSERT(dwarf_ai_stands_together(H, troll), "so a hungry miner runs no more")
		qdel(pick)
	H.put_in_hands(allocate(/obj/item/battleaxe, get_turf(H)))
	TEST_ASSERT(dwarf_ai_stands_together(H, troll), "one with an axe runs no more")
	H.set_nutrition(NUTRITION_LEVEL_FULL)
	qdel(beast)
	qdel(troll)
	for(var/obj/item/battleaxe/axe in range(5, base))
		qdel(axe)

/// They mind what can get at them, and strike with more than what they happen to hold.
/datum/unit_test/fortress_alone/proc/check_threats(turf/base)
	var/mob/living/carbon/human/H = made[1]
	var/turf/home = H.loc
	var/list/line = list()
	for(var/i in 0 to 3)
		var/turf/T = locate(base.x + i, base.y + 4, base.z)
		line += T
		if(i != 2)
			allocate(/obj/structure/storey/dug, T, -1)
	H.forceMove(line[1])
	H.set_storey(-1)
	var/mob/living/simple_animal/hostile/troll/troll = allocate(/mob/living/simple_animal/hostile/troll, line[4])
	troll.toggle_ai(AI_OFF)
	troll.set_storey(-1)
	TEST_ASSERT(!(troll in dwarf_ai_threats(H)), "a troll behind solid rock frightens nobody")
	TEST_ASSERT(!length(troll.FindTarget(list(H), TRUE)) && troll.target != H, "and doesn't notice them either")
	allocate(/obj/structure/storey/dug, line[3], -1)
	TEST_ASSERT(troll in dwarf_ai_threats(H), "one down the tunnel does")
	qdel(troll)
	var/mob/living/simple_animal/hostile/retaliate/caverncrab/crab = allocate(/mob/living/simple_animal/hostile/retaliate/caverncrab, line[2])
	crab.toggle_ai(AI_OFF)
	crab.set_storey(-1)
	TEST_ASSERT(!(crab in dwarf_ai_threats(H)), "a crab at peace is no threat")
	crab.enemies |= WEAKREF(H)
	TEST_ASSERT(crab in dwarf_ai_threats(H), "an angry one is")
	H.put_in_hands(allocate(/obj/item/growable/seeds/plump_helmet, line[1]))
	var/health = crab.health
	for(var/i in 1 to 20)
		if(crab.health < health)
			break
		H.next_move = 0
		dwarf_ai_strike(H, crab)
		sleep(1)
	TEST_ASSERT(crab.health < health, "fists hurt it more than a handful of seeds")
	qdel(crab)
	H.drop_all_held_items()
	H.set_storey(0)
	H.forceMove(home)

/datum/unit_test/fortress_alone/proc/check_bargain(datum/fortress_state/fort, datum/overseer/overseer, turf/base)
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, base)
	overseer.stocks = list("food" = 500, "planks" = 500, "cloth" = 500, "bars" = 0)
	TEST_ASSERT(overseer.shopping_list()[1] != "copper", "a fortress without a tool buys that first")
	for(var/path in overseer.tools_wanted())
		allocate(path, get_turf(made[3]))
	var/datum/overseer/hard_rock/deep = new
	deep.stocks = overseer.stocks
	deep.x0 = base.x
	deep.y0 = base.y
	deep.z0 = base.z
	TEST_ASSERT_EQUAL(deep.shopping_list()[1], "iron", "then iron, or it never gets below the first level")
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

/// Nobody reaches round the corner of two walls, so nobody stops there either.
/datum/unit_test/fortress_alone/proc/check_corner(turf/base)
	var/turf/here = locate(base.x + 1, base.y + 1, base.z)
	var/turf/there = locate(base.x + 2, base.y + 2, base.z)
	TEST_ASSERT(dwarf_ai_beside(here, there, 0, 1), "in the open a thing across the corner is at hand")
	var/turf/first = locate(here.x, there.y, base.z)
	var/turf/second = locate(there.x, here.y, base.z)
	var/first_type = first.type
	var/second_type = second.type
	first = first.ChangeTurf(/turf/closed/mineral/stone)
	TEST_ASSERT(dwarf_ai_beside(here, there, 0, 1), "with one wall too")
	second = second.ChangeTurf(/turf/closed/mineral/stone)
	TEST_ASSERT(!dwarf_ai_beside(here, there, 0, 1), "but not between two")
	TEST_ASSERT(dwarf_ai_beside(here, there, 0, 2), "who only needs to be near is near")
	first = first.ChangeTurf(first_type)
	second = second.ChangeTurf(second_type)
	check_crates(here, first, second, there)

/// Crates all round: nobody reaches over their corner, and whoever they shut in climbs over one.
/datum/unit_test/fortress_alone/proc/check_crates(turf/here, turf/first, turf/second, turf/there)
	var/mob/living/carbon/human/H = made[1]
	H.forceMove(here)
	var/list/crates = list()
	for(var/direction in GLOB.cardinals)
		var/turf/T = get_step(here, direction)
		if(!dwarf_ai_can_step(H, here, T, 0))
			continue
		crates[allocate(/obj/structure/closet/crate/wooden, T)] = T
	TEST_ASSERT(!dwarf_ai_beside(here, there, 0, 1), "nobody reaches over a corner of crates")
	var/list/spots = list(here, there)
	embark_leave_pockets(spots)
	TEST_ASSERT(!(here in spots), "no newcomer is put down between crates")
	TEST_ASSERT(there in spots, "but in the open")
	TEST_ASSERT(dwarf_ai_climb_out(H), "one who is shut in climbs over a crate")
	var/until = world.time + 20 SECONDS
	while(H.loc == here && world.time < until)
		sleep(1)
		dwarf_ai_climb_out(H) // a climb that something breaks off is tried again, as in play
	TEST_ASSERT(H.loc != here && (locate(/obj/structure/closet/crate) in H.loc), "and stands on it soon after")
	for(var/obj/crate as anything in crates)
		qdel(crate)
	H.forceMove(here)
	TEST_ASSERT(!dwarf_ai_climb_out(H), "who can walk away does")

/// The few bars of the first year go into the workshop and the smithy.
/datum/unit_test/fortress_alone/proc/check_metal(datum/overseer/overseer, turf/base)
	overseer.rooms = list()
	overseer.kept_ingot = null
	var/obj/item/ingot/bar = allocate(/obj/item/ingot, base)
	var/obj/item/ingot/soft = allocate(/obj/item/ingot, base)
	soft.apply_material(/datum/material/copper)
	TEST_ASSERT(dwarf_ai_bar_hardness(bar) > dwarf_ai_bar_hardness(soft), "an iron bar makes a harder pick than a copper one")
	qdel(soft)
	var/obj/item/tongs/tongs = allocate(/obj/item/tongs, base)
	bar.forceMove(tongs)
	overseer.take_stock()
	TEST_ASSERT(overseer.forging && overseer.better_pick_begun, "the pick stays wanted while its bar is in the tongs")
	bar.forceMove(base)
	qdel(tongs)
	overseer.take_stock()
	TEST_ASSERT(!overseer.better_pick_begun, "a bar on the floor is no pick begun")
	for(var/plan in list("smithy", "kitchen"))
		var/datum/overseer_room/room = new
		room.plan = plan
		room.slot = length(overseer.rooms)
		room.storey = 0
		overseer.rooms += room
	var/list/in_smithy = overseer.slot_box(0)
	var/list/in_kitchen = overseer.slot_box(1)
	var/obj/structure/blueprint/anvil/anvil = allocate(/obj/structure/blueprint/anvil, overseer.spot(in_smithy[1], in_smithy[3]))
	var/turf/kitchen_spot = overseer.spot(in_kitchen[1], in_kitchen[3]) || base
	var/metal = bar.materials
	overseer.bars_of = list()
	overseer.bars_of[metal] = 3
	TEST_ASSERT(!overseer.keeps_ingot(bar, anvil), "the anvil gets its bars")
	TEST_ASSERT(!dwarf_ai_matches_blueprint_req(bar, anvil, /obj/item/ingot), "but not before there are five of one metal")
	overseer.bars_of[metal] = 5
	TEST_ASSERT(dwarf_ai_matches_blueprint_req(bar, anvil, /obj/item/ingot), "five of one metal begin the anvil")
	var/obj/structure/blueprint/barrel/barrel = allocate(/obj/structure/blueprint/barrel, overseer.spot(in_smithy[1], in_smithy[3]))
	TEST_ASSERT(overseer.keeps_ingot(bar, barrel), "the smithy's barrel waits for its anvil")
	qdel(barrel)
	anvil.req_materials[/obj/item/ingot] = metal
	if(overseer.room_at(anvil))
		TEST_ASSERT_EQUAL(overseer.metals_awaited()[metal], 5, "a begun anvil waits for its own metal")
	anvil.req_materials = list()
	overseer.kept_ingot = WEAKREF(bar)
	TEST_ASSERT(overseer.keeps_ingot(bar, anvil), "the bar for the better pick goes into nothing else")
	overseer.kept_ingot = null
	var/obj/structure/blueprint/oven/oven = allocate(/obj/structure/blueprint/oven, kitchen_spot)
	if(overseer.room_at(oven))
		TEST_ASSERT(overseer.keeps_ingot(bar, oven), "the oven waits for the smithy")
		overseer.bars_of[metal] = 20
		TEST_ASSERT(!overseer.keeps_ingot(bar, oven), "unless there are plenty")
		var/obj/item/stack/sheet/planks/planks = allocate(/obj/item/stack/sheet/planks, base)
		overseer.stocks["planks"] = 5
		TEST_ASSERT(!overseer.keeps_planks(planks, oven), "planks are for all while no workshop waits for them")
		var/datum/overseer_room/workshop = new
		workshop.plan = "workshop"
		workshop.slot = 2
		workshop.storey = 0
		workshop.stage = OVERSEER_FURNISHING
		overseer.rooms += workshop
		TEST_ASSERT(overseer.keeps_planks(planks, oven), "the workshop gets the last planks")
		overseer.stocks["planks"] = 100
		TEST_ASSERT(!overseer.keeps_planks(planks, oven), "but not all of many")
		check_wood(overseer, oven, planks)
	overseer.stocks["bars"] = 3
	var/datum/overseer_room/smithy = overseer.rooms[1]
	smithy.stage = OVERSEER_DONE
	TEST_ASSERT(!overseer.keeps_ingot(bar, oven), "with a smithy the kitchen gets them")
	overseer.rooms = list()

/// A blueprint takes one kind of wood. One begun with a kind that has run out gives it back.
/datum/unit_test/fortress_alone/proc/check_wood(datum/overseer/overseer, obj/structure/blueprint/beside, obj/item/stack/sheet/planks/pine)
	var/obj/structure/blueprint/bed/bed = allocate(/obj/structure/blueprint/bed, beside.loc)
	var/wanted = bed.get_req_amount(/obj/item/stack/sheet/planks)
	overseer.stocks["planks"] = 100
	overseer.sheets_of = list()
	overseer.sheets_of[pine.materials] = wanted - 1
	TEST_ASSERT(!dwarf_ai_matches_blueprint_req(pine, bed, /obj/item/stack/sheet/planks), "a bed isn't begun with a wood too scarce for all of it")
	overseer.sheets_of[pine.materials] = wanted
	TEST_ASSERT(dwarf_ai_matches_blueprint_req(pine, bed, /obj/item/stack/sheet/planks), "with enough of that wood it is")
	var/obj/item/stack/sheet/planks/begun = new(bed)
	begun.apply_material(/datum/material/wood/towercap)
	bed.req_materials[/obj/item/stack/sheet/planks] = begun.materials
	for(var/i in 1 to 10)
		overseer.change_kinds()
	TEST_ASSERT(begun.loc != bed && !length(bed.req_materials), "a bed begun with a wood that ran out starts anew")
	qdel(begun)
	qdel(bed)

/// Those who know nothing of farming leave rare crops to a farmer.
/datum/unit_test/fortress_alone/proc/check_harvest(turf/base)
	var/mob/living/carbon/human/clumsy = made[1]
	var/mob/living/carbon/human/farmer = made[2]
	var/obj/structure/plant/garden/crop/plump_helmet/crop = allocate(/obj/structure/plant/garden/crop/plump_helmet, base)
	farmer.adjust_experience(/datum/skill/farming, 5000)
	if(clumsy.get_skill_modifier(/datum/skill/farming, SKILL_AMOUNT_MIN_MODIFIER) >= 0)
		return
	TEST_ASSERT(dwarf_farm_leaves_to_farmer(clumsy, crop), "the clumsy one waits for the farmer")
	TEST_ASSERT(!dwarf_farm_leaves_to_farmer(farmer, crop), "the farmer harvests")
	crop.age = crop.lifespan + 1
	TEST_ASSERT(!dwarf_farm_leaves_to_farmer(clumsy, crop), "nobody waits until it withers")

/// Called to arms against a great beast, soldiers gather before they fight.
/datum/unit_test/fortress_alone/proc/check_gathering(datum/fortress_state/fort, turf/base)
	var/mob/living/carbon/human/H = made[1]
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon, locate(H.x + 2, H.y, H.z))
	beast.toggle_ai(AI_OFF)
	var/datum/squad/S = new
	S.order = SQUAD_ORDER_ARMS
	S.order_spot = list(H.x, H.y, H.z)
	S.order_storey = storey_of(H) - 1
	TEST_ASSERT(dwarf_ai_gathers_first(H, beast, S), "they go below first")
	S.order_storey = storey_of(H)
	TEST_ASSERT(!dwarf_ai_gathers_first(H, beast, S), "at their place they fight")
	S.order_storey--
	beast.forceMove(locate(H.x + 1, H.y, H.z))
	TEST_ASSERT(!dwarf_ai_gathers_first(H, beast, S), "and so they do when it stands right before them")
	S.order = SQUAD_ORDER_KILL
	TEST_ASSERT(!dwarf_ai_gathers_first(H, beast, S), "told to kill, nobody waits")
	qdel(beast)

/// The barrels in the larder are filled from open water, but not once it is frozen.
/datum/unit_test/fortress_alone/proc/check_water(datum/overseer/overseer, turf/base)
	var/mob/living/carbon/human/H = made[3]
	var/datum/ai_controller/dwarf/controller = H.ai_controller
	var/datum/overseer_room/larder = new
	larder.plan = "larder"
	larder.stage = OVERSEER_FURNISHING
	larder.storey = 0
	overseer.rooms = list(larder)
	var/list/thing = overseer_plans()["larder"]["things"][1]
	var/obj/structure/barrel/barrel = allocate(/obj/structure/barrel, overseer.room_spot(larder, thing[2], thing[3]))
	TEST_ASSERT(barrel in overseer.water_barrels(), "the larder's barrel is for water")
	var/turf/shore = locate(base.x + 1, base.y, base.z)
	var/old_type = shore.type
	var/turf/open/water/water = shore.ChangeTurf(/turf/open/water)
	H.drop_all_held_items()
	var/obj/item/reagent_containers/glass/bucket/bucket = allocate(/obj/item/reagent_containers/glass/bucket, get_turf(H))
	H.put_in_hands(bucket)
	overseer.next_water_look = 0
	controller.blackboard["dwarf_next_water"] = 0
	TEST_ASSERT(dwarf_ai_lay_in_water(H, controller), "an empty barrel is work")
	TEST_ASSERT(controller.current_movement_target == water || (locate(/datum/ai_behavior/dwarf_need/bench_fill_water) in controller.current_behaviors), "the bucket is filled first")
	controller.CancelActions()
	bucket.reagents.add_reagent(/datum/reagent/water, 100)
	controller.blackboard["dwarf_next_water"] = 0
	TEST_ASSERT(dwarf_ai_lay_in_water(H, controller), "a full bucket is carried to the barrel")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/bench_pour_in) in controller.current_behaviors, "and emptied into it")
	controller.CancelActions()
	bucket.reagents.clear_reagents()
	water.frozen = TRUE
	controller.blackboard["dwarf_next_water"] = 0
	TEST_ASSERT(!dwarf_ai_lay_in_water(H, controller), "nobody fetches ice")
	var/datum/overseer_room/smithy = new
	smithy.plan = "smithy"
	smithy.stage = OVERSEER_FURNISHING
	smithy.storey = 0
	overseer.rooms += smithy
	thing = overseer_plans()["smithy"]["things"][3]
	var/obj/structure/barrel/smiths = allocate(/obj/structure/barrel, overseer.room_spot(smithy, thing[2], thing[3]))
	TEST_ASSERT(smiths in overseer.dry_barrels(list("smithy")), "the smith's barrel is dry")
	barrel.reagents.add_reagent(/datum/reagent/water, 200)
	controller.note_failed(barrel, 0) // the errands above were called off
	controller.blackboard["dwarf_next_water"] = 0
	TEST_ASSERT(dwarf_ai_lay_in_water(H, controller), "in winter the smith gets water from the larder")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/bench_fill_water) in controller.current_behaviors, "the bucket is filled at its barrel")
	controller.CancelActions()
	qdel(smiths)
	overseer.rooms -= smithy
	barrel.reagents.clear_reagents()
	water.frozen = FALSE
	overseer.next_water_look = 0
	barrel.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer, 50)
	controller.blackboard["dwarf_next_water"] = 0
	TEST_ASSERT(!dwarf_ai_lay_in_water(H, controller), "nobody waters the beer")
	H.drop_all_held_items()
	water.ChangeTurf(old_type)
	overseer.water_near = null
	overseer.rooms = list()

/datum/unit_test/fortress_alone/Destroy()
	for(var/mob/living/carbon/human/H as anything in made)
		qdel(H)
	made.Cut()
	if(old_fort)
		GLOB.fortress = old_fort
	SSfortress.can_fire = TRUE
	return ..()
