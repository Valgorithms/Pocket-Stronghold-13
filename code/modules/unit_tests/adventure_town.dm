/// Towns of Adventure Mode: how they are laid out, that people really do their work in them,
/// and what players can do there.

/datum/unit_test
	/// The level adventure_level() uses.
	var/adventure_z

/// The adventure of a place of this kind on a level of grass of its own, for tests that
/// build one. adventure_level_done() ends it.
/datum/unit_test/proc/adventure_level(kind)
	var/static/z
	if(!z)
		SSmapping.add_new_zlevel("adventure tests", list())
		z = world.maxz
	var/area/surface/sky = locate() in GLOB.sortedAreas
	sky ||= new
	adventure_z = z
	for(var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		sky.contents += T
		T.ChangeTurf(/turf/open/floor/dirt/grass)
	var/datum/adventure_state/A = new
	A.place = list("kind" = kind, "name" = "Testham", "x" = 7, "y" = 9)
	A.party = list("somebody" = list("name" = "Somebody"))
	A.centre = locate(round(world.maxx / 2), round(world.maxy / 2), z)
	A.arrival = A.centre
	GLOB.adventure = A
	GLOB.fortress.adventure_place = list("built" = TRUE, "met" = TRUE, "foes" = list(), "residents" = list())
	return A

/datum/unit_test/proc/adventure_level_done()
	var/datum/adventure_state/A = GLOB.adventure
	if(!A)
		return
	QDEL_NULL(A.town)
	QDEL_NULL(A.den)
	QDEL_NULL(A.camp_day)
	for(var/mob/living/L as anything in A.foes + A.fallen + A.companions + A.charges)
		if(!QDELETED(L))
			QDEL_NULL(L.ai_controller)
			qdel(L)
	GLOB.adventure = null
	GLOB.fortress.adventure_place = null
	// A test's own clearing up only covers the level tests run on.
	for(var/turf/T in block(locate(1, 1, adventure_z), locate(world.maxx, world.maxy, adventure_z)))
		for(var/atom/movable/thing in T)
			qdel(thing)

/// The same dice give the same town and other dice another one, with room for all the work and
/// a bed for everybody.
/datum/unit_test/adventure_town_plan

/datum/unit_test/adventure_town_plan/proc/plan_of(seed)
	var/datum/place_plan/town/plan = new(new /datum/adventure_dice(seed, 12, 30, "plan"), 26)
	plan.lay(13, 3)
	return plan

/datum/unit_test/adventure_town_plan/proc/drawing(datum/place_plan/town/plan)
	var/list/words = list(plan.entry)
	for(var/datum/town_lot/lot as anything in plan.lots)
		words += "[lot.kind] [lot.left],[lot.low] [lot.facing] [lot.w]x[lot.d]"
	return words.Join("; ")

/datum/unit_test/adventure_town_plan/Run()
	var/list/seen = list()
	var/list/ways_in = list()
	for(var/seed in list(3, 4711, 99999))
		var/datum/place_plan/town/plan = plan_of(seed)
		var/drawn = drawing(plan)
		TEST_ASSERT(!seen[drawn], "town [seed] has streets of its own")
		seen[drawn] = TRUE
		ways_in["[plan.entry]"] = TRUE
		var/list/kinds = list()
		for(var/datum/town_lot/lot as anything in plan.lots)
			kinds[splittext(lot.kind, " ")[1]]++
			for(var/datum/town_lot/other as anything in plan.lots)
				if(other != lot && other.kind == lot.kind && other.left == lot.left && other.low == lot.low)
					Fail("two lots of town [seed] share their ground")
		for(var/kind in list("hall", "tavern", "smithy", "bakery", "guardhouse", "mayor", "garden", "pen", "yard"))
			TEST_ASSERT(kinds[kind], "town [seed] has a [kind]")
		TEST_ASSERT(kinds["house"] >= 5, "town [seed] has houses for its people, not [kinds["house"]]")
		TEST_ASSERT_EQUAL(length(plan.stalls), 3, "stalls in the market of town [seed]")
	TEST_ASSERT(length(ways_in) > 1, "the road comes in from different sides")
	TEST_ASSERT_EQUAL(drawing(plan_of(4711)), drawing(plan_of(4711)), "one town keeps its streets")

/// A door is turned with its wall, so that nobody walks through the open leaves.
/datum/unit_test/adventure_town_doors

/datum/unit_test/adventure_town_doors/Run()
	var/datum/adventure_state/A = adventure_level("settlement")
	var/datum/adventure_town/town = new(A, new /datum/place_plan/town(new /datum/adventure_dice(7), 16))
	var/n = 0
	for(var/facing in GLOB.cardinals)
		for(var/flip in 0 to 1)
			var/datum/town_lot/lot = new
			lot.w = 5
			lot.d = 5
			lot.facing = facing
			lot.flip = flip
			lot.left = (n % 4) * 8 - 14
			lot.low = round(n / 4) * 8 - 8
			n++
			town.put_room(lot, 0, 0, 5, 5, list(list(2, 0), list(2, 4), list(0, 2), list(4, 2)))
			for(var/spot in list(list(2, 0), list(2, 4), list(0, 2), list(4, 2)))
				var/turf/T = A.at(lot.x_of(spot[1], spot[2]), lot.y_of(spot[1], spot[2]))
				var/obj/structure/mineral_door/door = locate() in T
				TEST_ASSERT(door, "a room facing [dir2text(facing)] has a door at [spot[1]], [spot[2]]")
				TEST_ASSERT(isclosedturf(get_step(T, turn(door.dir, 90))) && isclosedturf(get_step(T, turn(door.dir, -90))), "the door at [spot[1]], [spot[2]] of a room facing [dir2text(facing)] stands in line with its wall, not turned [dir2text(door.dir)]")

/datum/unit_test/adventure_town_doors/Destroy()
	adventure_level_done()
	return ..()

/// People do their work with the real things: a smithy and a bakery turn out goods, people
/// listen at the well, goods are paid for, and a hired sword takes up their weapon.
/datum/unit_test/adventure_town_life
	var/datum/adventure_state/A

/// The roads and just the buildings the test looks at.
/datum/unit_test/adventure_town_life/proc/build_corner()
	A = adventure_level("settlement")
	A.place["race"] = "human"
	A.place["peaceful"] = TRUE
	A.coin = 500
	var/datum/place_plan/town/plan = new(new /datum/adventure_dice(7), 16)
	plan.lay_square()
	plan.lay_roads()
	plan.lay_stalls(1)
	TEST_ASSERT(plan.place("smithy", 8, 6, 2, -8, 8, 3, GLOB.cardinals - NORTH), "room for a smithy")
	TEST_ASSERT(plan.place("bakery", 8, 6, 2, 8, 8, 3, GLOB.cardinals - NORTH), "room for a bakery")
	TEST_ASSERT(plan.place("tavern", 10, 9, 4, 0, -9, 4), "room for a tavern")
	var/datum/adventure_town/town = new(A, plan)
	town.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()

/datum/unit_test/adventure_town_life/proc/person(role)
	for(var/mob/living/carbon/human/H in GLOB.human_list)
		if(H.adventure_role?["role"] == role)
			return H

/datum/unit_test/adventure_town_life/Run()
	build_corner()
	var/list/residents = list()
	for(var/role in list("smith", "baker", "grocer", "wanderer", "carrier"))
		residents += list(list("name" = "", "race" = "human", "gender" = "male", "role" = role))
	GLOB.fortress.adventure_place["residents"] = residents
	A.town = new(A, GLOB.fortress.adventure_place["plan"])
	var/datum/town_life/town = A.town
	town.always_watched = TRUE
	town.settle(residents)
	town.stock_stalls(residents)
	for(var/list/resident as anything in residents)
		A.spawn_resident(resident)
	var/mob/living/carbon/human/wanderer = person("wanderer")
	var/weapon = dwarf_ai_weapon(wanderer)
	TEST_ASSERT(weapon, "the wanderer has a weapon")
	var/obj/structure/forge/forge = locate() in range(20, A.centre)
	forge.working = FALSE // gone out overnight
	forge.fuel = 0
	var/list/forged = town.goods_on("smith table")
	var/list/baked = town.goods_on("bread table")

	// Work. Everybody's own steps, so this waits for the slowest of them.
	var/new_goods = 0
	var/new_bread = 0
	var/until = world.time + 150 SECONDS
	while(world.time < until && !(new_goods && new_bread))
		sleep(1 SECONDS)
		new_goods = length(town.goods_on("smith table") - forged)
		new_bread = length(town.goods_on("bread table") - baked)
	TEST_ASSERT(new_goods, "the smith laid something newly made on the table")
	TEST_ASSERT(new_bread, "the baker baked bread")
	TEST_ASSERT(forge.working, "the smith lit the forge again")
	for(var/obj/structure/sconce/sconce in range(5, forge))
		TEST_ASSERT(sconce.torch?.on, "with a torch that hangs on the wall again")

	// Goods on a stall are paid for.
	var/list/wares = town.goods_on("stall 1")
	TEST_ASSERT(length(wares), "the grocer has set out goods")
	var/obj/item/ware = wares[1]
	var/mob/living/carbon/human/buyer = allocate(/mob/living/carbon/human)
	buyer.forceMove(get_step(ware, NORTH))
	var/before = A.coin
	var/price = adventure_item_price(ware)
	ware.attack_hand(buyer)
	TEST_ASSERT(ware in buyer.held_items, "the buyer has it in hand")
	TEST_ASSERT_EQUAL(A.coin, before - price, "and it was paid for")
	buyer.dropItemToGround(ware)
	ware.attack_hand(buyer)
	TEST_ASSERT_EQUAL(A.coin, before - price, "once")
	A.coin = 0
	var/obj/item/other = length(wares) > 1 ? wares[2] : null
	if(other)
		other.attack_hand(buyer)
		TEST_ASSERT(!(other in buyer.held_items), "nothing goes for an empty purse")

	// The wanderer sits with the weapon on the table until somebody hires them.
	until = world.time + 60 SECONDS
	while(world.time < until && !(wanderer.buckled && !dwarf_ai_weapon(wanderer)))
		sleep(1 SECONDS)
	TEST_ASSERT(wanderer.buckled && !dwarf_ai_weapon(wanderer), "the wanderer sits, the weapon laid down")
	A.coin = 500
	TEST_ASSERT(isnull(A.hire(wanderer)), "and joins for coins")
	until = world.time + 15 SECONDS
	while(world.time < until && (wanderer.buckled || dwarf_ai_weapon(wanderer) != weapon))
		sleep(1 SECONDS)
	TEST_ASSERT(!wanderer.buckled, "then gets up")
	TEST_ASSERT_EQUAL(dwarf_ai_weapon(wanderer), weapon, "with the weapon in hand")

	// News at the well: the others leave their work, and go back to it afterwards.
	buyer.forceMove(get_step(get_step(A.centre, WEST), WEST))
	var/listening = 0
	until = world.time + 60 SECONDS
	while(world.time < until && listening < 2)
		town.hear(buyer)
		sleep(1 SECONDS)
		listening = 0
		for(var/mob/living/carbon/human/H in range(3, buyer))
			if(H.adventure_role)
				listening++
	TEST_ASSERT(listening >= 2, "people come to hear the news, not [listening]")
	until = world.time + 60 SECONDS
	while(world.time < until && listening)
		sleep(1 SECONDS)
		listening = 0
		for(var/mob/living/carbon/human/H in range(3, buyer))
			if(H.adventure_role && H.adventure_role["role"] != "carrier") // whose work is at the well
				listening++
	TEST_ASSERT(!listening, "and go back to work")

/datum/unit_test/adventure_town_life/Destroy()
	for(var/mob/living/carbon/human/H in GLOB.human_list)
		if(H.adventure_role)
			QDEL_NULL(H.ai_controller)
			qdel(H)
	adventure_level_done()
	return ..()
