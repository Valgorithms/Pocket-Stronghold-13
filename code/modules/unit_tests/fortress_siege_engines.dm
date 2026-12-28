/// What an army brings against a fortress that is shut: planks, earth, the battering ram and the field catapult, their crews,
/// and what is left of it all.
/datum/unit_test/siege_engines
	/// The walled ground these tests play on: larger than the usual one, on the same level, in the corner nobody reserves.
	var/static/ground_wide = 26
	var/static/ground_high = 9
	var/ground_was
	var/datum/fortress_siege/siege
	var/list/old_dwarves

/datum/unit_test/siege_engines/New()
	..()
	SSfortress.can_fire = FALSE // or it hands the test's dwarves to the AI
	SSliquids.can_fire = FALSE
	old_dwarves = GLOB.dwarf_list
	GLOB.dwarf_list = list()
	QDEL_NULL(GLOB.fortress.siege)
	ground_was = spot(0, 0).type
	for(var/x in 0 to ground_wide - 1)
		for(var/y in 0 to ground_high - 1)
			var/edge = !x || !y || x == ground_wide - 1 || y == ground_high - 1
			spot(x, y).ChangeTurf(edge ? /turf/closed/mineral/stone : /turf/open/floor/rock)

/datum/unit_test/siege_engines/Destroy()
	siege = null
	QDEL_NULL(GLOB.fortress.siege)
	for(var/obj/effect/liquid/L as anything in SSliquids.all_liquids())
		qdel(L)
	for(var/x in 0 to ground_wide - 1)
		for(var/y in 0 to ground_high - 1)
			var/turf/T = spot(x, y)
			for(var/atom/movable/AM in T)
				qdel(AM)
			T.ChangeTurf(ground_was)
	GLOB.dwarf_list = old_dwarves
	SSfortress.can_fire = TRUE
	SSliquids.can_fire = TRUE
	return ..()

/datum/unit_test/siege_engines/proc/spot(x, y)
	RETURN_TYPE(/turf)
	return locate(2 + x, 2 + y, run_loc_floor_bottom_left.z)

/datum/unit_test/siege_engines/proc/dwarf(name, turf/T)
	var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = name, "profession" = "Miner"), T)
	allocated += H
	dwarf_ai_take(H) // wakes it
	H.ai_controller.set_ai_status(AI_STATUS_OFF) // the test says what it does
	H.drop_all_held_items()
	GLOB.dwarf_list |= H
	return H

/// A goblin of the army, for bring_train().
/datum/unit_test/siege_engines/proc/goblin(turf/T)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, T)
	H.set_species(/datum/species/goblin)
	H.equipOutfit(/datum/outfit/goblin_raid_warrior)
	H.ai_controller = new /datum/ai_controller/goblin(H)
	return H

/// Starts a siege of one goblin at x, y, with train.
/datum/unit_test/siege_engines/proc/besiege(list/train, x = 3, y = 4)
	var/list/spots = list()
	for(var/turf/T in range(1, spot(x, y)))
		if(!T.density)
			spots += T
	siege = GLOB.fortress.start_siege("The Vile Hordes", "goblin", list(goblin(spot(x, y))), TRUE)
	return siege.bring_train(train, spots, CALLBACK(src, PROC_REF(goblin)))

/// Fills a column with turfs of type.
/datum/unit_test/siege_engines/proc/column(x, type)
	for(var/y in 1 to ground_high - 2)
		spot(x, y).ChangeTurf(type)

/// The first plank bridge in a column.
/datum/unit_test/siege_engines/proc/bridge_in(x)
	RETURN_TYPE(/obj/structure/plank_bridge)
	for(var/y in 1 to ground_high - 2)
		var/obj/structure/plank_bridge/bridge = locate() in spot(x, y)
		if(bridge)
			return bridge

/// What comes with whom, and when.
/datum/unit_test/siege_engines/Run()
	var/list/train = siege_train(FORTRESS_TITLE_HAMLET, CALENDAR_SUMMER, "goblin")
	TEST_ASSERT(!train["ram"] && !train["catapults"] && !train["carriers"], "a hamlet is not worth the trouble")
	train = siege_train(FORTRESS_TITLE_VILLAGE, CALENDAR_SUMMER, "human")
	TEST_ASSERT(train["carriers"] && !train["ram"], "an army at a village has planks")
	train = siege_train(FORTRESS_TITLE_TOWN, CALENDAR_SPRING, "goblin")
	TEST_ASSERT(train["carriers"] && train["ram"] && !train["catapults"], "at a town it has a ram too")
	train = siege_train(FORTRESS_TITLE_TOWN, CALENDAR_AUTUMN, "dwarven")
	TEST_ASSERT(train["catapults"], "and dwarves a catapult")
	train = siege_train(FORTRESS_TITLE_CITY, CALENDAR_SPRING, "goblin")
	TEST_ASSERT(!train["catapults"], "no catapult comes over the wet roads of spring")
	train = siege_train(FORTRESS_TITLE_METROPOLIS, CALENDAR_SUMMER, "goblin")
	TEST_ASSERT_EQUAL(train["catapults"], 2, "two come to a metropolis in summer")
	train = siege_train(FORTRESS_TITLE_METROPOLIS, CALENDAR_SUMMER, "elven")
	TEST_ASSERT(!train["ram"] && !train["catapults"] && !train["carriers"], "elves bring none of it")

/// Planks are laid from the edge, carry whoever walks on them, hold one another up, and come up again.
/datum/unit_test/siege_engines/planks/Run()
	for(var/x in 5 to 12)
		column(x, /turf/open/water)
	var/mob/living/carbon/human/urist = dwarf("Urist", spot(4, 4))
	var/obj/item/stack/bridge_planks/planks = allocate(/obj/item/stack/bridge_planks, spot(4, 4), 6)
	urist.put_in_active_hand(planks)
	TEST_ASSERT(planks_refused(spot(3, 4), 0), "nobody lays planks on dry ground")
	TEST_ASSERT(planks_refused(spot(6, 4), 0), "nor over water with nothing to rest them on")
	var/obj/structure/plank_bridge/first = lay_planks(spot(5, 4), 0, planks, urist)
	TEST_ASSERT(first, "they go over the water at the edge")
	TEST_ASSERT_EQUAL(planks.amount, 5, "and are used up")
	TEST_ASSERT_EQUAL(first.dir, EAST, "the boards run the way they lead")
	TEST_ASSERT(siege_step_cost(urist, spot(5, 4), 0) == 1, "one can walk there now")
	TEST_ASSERT(!siege_step_cost(urist, spot(5, 5), 0), "and not beside it")
	urist.forceMove(spot(5, 5))
	TEST_ASSERT(urist.has_movespeed_modifier(/datum/movespeed_modifier/turf_slowdown), "water slows")
	var/slow = urist.cached_multiplicative_slowdown
	urist.forceMove(spot(5, 4))
	TEST_ASSERT(urist.cached_multiplicative_slowdown < slow, "planks don't")
	var/obj/structure/plank_bridge/second = lay_planks(spot(6, 4), 0, planks, urist)
	TEST_ASSERT(second, "the next go on from there")
	TEST_ASSERT(planks_held(spot(10, 4), 0) == FALSE, "not without the ones between")
	for(var/x in 7 to 10)
		allocate(/obj/structure/plank_bridge, spot(x, 4))
	TEST_ASSERT(planks_held(spot(10, 4), 0), "six tiles is as far as they reach")
	for(var/y in 1 to 7) // nothing to rest on from the other side
		spot(13, y).ChangeTurf(/turf/open/water)
	TEST_ASSERT(!planks_held(spot(11, 4), 0), "seven is too far")
	TEST_ASSERT(!first.take_up(urist), "nobody takes up what they stand on")
	urist.forceMove(spot(4, 4))
	urist.drop_all_held_items()
	TEST_ASSERT(second.take_up(urist), "whoever stands beside them takes them up")
	TEST_ASSERT(locate(/obj/item/stack/bridge_planks) in urist.held_items, "and has them")
	sleep(1 SECONDS)
	TEST_ASSERT(!(locate(/obj/structure/plank_bridge) in spot(7, 4)), "what rested on them goes down")
	TEST_ASSERT(!QDELETED(first), "what rests on the bank stays")
	first.world_save_loaded()
	TEST_ASSERT(storey_floor_thing(first.loc, 0), "and still carries after a load")
	// Fire.
	var/obj/item/flashlight/fueled/torch/torch = allocate(/obj/item/flashlight/fueled/torch, urist.loc)
	urist.drop_all_held_items()
	urist.put_in_active_hand(torch)
	torch.attack_self(urist)
	urist.a_intent = INTENT_HELP
	TEST_ASSERT(!first.set_alight(torch, urist), "nobody burns a bridge by accident")
	urist.a_intent = INTENT_HARM
	TEST_ASSERT(first.set_alight(torch, urist), "they do on purpose")
	TEST_ASSERT(first.resistance_flags & ON_FIRE, "it burns")

/// A ram wears walls down, breaks doors and hurts whoever is before it. Walls are mended.
/datum/unit_test/siege_engines/ram/Run()
	var/turf/closed/wall/stone/wall = spot(6, 4).ChangeTurf(/turf/closed/wall/stone)
	var/obj/structure/battering_ram/ram = allocate(/obj/structure/battering_ram, spot(5, 4))
	ram.setDir(EAST)
	var/mob/living/carbon/human/urist = dwarf("Urist", spot(4, 4))
	TEST_ASSERT(ram.swing(urist), "somebody swings the ram")
	TEST_ASSERT(!ram.swing(urist), "it has to swing back first")
	sleep(1 SECONDS)
	var/alone = wall.battered
	TEST_ASSERT(alone > 0, "the wall suffers")
	var/mob/living/carbon/human/rigoth = dwarf("Rigoth", spot(5, 5))
	sleep(3 SECONDS)
	ram.swing(urist)
	sleep(1 SECONDS)
	TEST_ASSERT(wall.battered > alone * 2, "with two it strikes harder")
	TEST_ASSERT(LAZYLEN(wall.dent_decals) || wall.battered < wall.strength() / 8, "it shows")
	wall.battered = wall.strength() / 2
	var/obj/item/stack/sheet/stone/bricks = allocate(/obj/item/stack/sheet/stone, rigoth.loc)
	rigoth.put_in_active_hand(bricks)
	rigoth.forceMove(spot(6, 5))
	TEST_ASSERT(wall.mend(bricks, rigoth), "somebody mends it")
	TEST_ASSERT(wall.battered < wall.strength() / 2, "it is stronger again")
	wall.batter(wall.strength())
	TEST_ASSERT(!spot(6, 4).density, "worn out, it falls")
	var/obj/structure/mineral_door/material/door = allocate(/obj/structure/mineral_door/material, spot(6, 4))
	for(var/n in 1 to 6)
		ram.strikes(60, urist)
	TEST_ASSERT(QDELETED(door), "a door does not last")
	var/mob/living/carbon/human/goblin = goblin(spot(6, 4))
	goblin.ai_controller.set_ai_status(AI_STATUS_OFF)
	ram.strikes(60, urist)
	TEST_ASSERT(goblin.getBruteLoss() > 0, "nor does whoever stands there")
	ram.take_damage(1000)
	TEST_ASSERT(QDELETED(ram), "it can be wrecked")
	TEST_ASSERT(locate(/obj/item/ingot) in spot(5, 4), "which leaves its iron")

/// The army finds out what is in its way, in order, and whether it can do something about it.
/datum/unit_test/siege_engines/breach/Run()
	var/mob/living/carbon/human/urist = dwarf("Urist", spot(20, 4))
	urist.set_resting(FALSE, TRUE)
	column(12, /turf/open/water)
	column(13, /turf/open/water)
	column(16, /turf/closed/wall/stone)
	besiege(list())
	var/mob/living/scout = siege.living()[1]
	siege.look_for_way(scout)
	TEST_ASSERT(siege.hopeless, "without the means there is no way")
	TEST_ASSERT(!siege_breaching(scout), "and nobody waits for one")
	var/list/crew = siege.bring_train(list("ram" = 1, "carriers" = 1), list(spot(4, 3), spot(4, 5), spot(5, 4)), CALLBACK(src, PROC_REF(goblin)))
	TEST_ASSERT_EQUAL(length(crew), 7, "a ram takes four and the planks three")
	TEST_ASSERT_EQUAL(siege.start_count, 8, "who count as attackers")
	for(var/datum/siege_crew/one as anything in siege.crews)
		STOP_PROCESSING(SSprocessing, one) // the test looks
	siege.look_again()
	siege.look_for_way(scout)
	TEST_ASSERT(!siege.hopeless, "with ram and planks there is a way")
	TEST_ASSERT_EQUAL(length(siege.obstacles), 3, "over two tiles of water and through a wall")
	var/list/first = siege.obstacle(scout)
	var/turf/ahead = first[OBSTACLE_TURF]
	TEST_ASSERT_EQUAL(ahead.x, spot(12, 4).x, "the water comes first")
	TEST_ASSERT(!siege_obstacle_stands(first), "it is for the planks")
	TEST_ASSERT(siege_breaching(scout), "the others wait")
	TEST_ASSERT(!siege_go_around(scout), "and don't go around the map")
	allocate(/obj/structure/plank_bridge, first[OBSTACLE_TURF])
	var/turf/next = get_step(first[OBSTACLE_TURF], EAST)
	first = siege.obstacle(scout)
	TEST_ASSERT_EQUAL(first[OBSTACLE_TURF], next, "then the next tile")
	allocate(/obj/structure/plank_bridge, next)
	first = siege.obstacle(scout)
	TEST_ASSERT(siege_obstacle_stands(first), "then the wall is for the ram")
	var/turf/T = first[OBSTACLE_TURF]
	T.ChangeTurf(/turf/open/floor/rock)
	TEST_ASSERT(!siege.obstacle(scout), "then the way is open")
	// A moat too wide for planks.
	for(var/x in 6 to 14)
		column(x, /turf/open/water)
	for(var/obj/structure/plank_bridge/bridge in range(12, next))
		qdel(bridge)
	siege.look_again()
	siege.look_for_way(scout)
	TEST_ASSERT(siege.hopeless, "nine tiles of water are too many for them")

/// The whole army at work: over the moat, through the wall, and in.
/datum/unit_test/siege_engines/storm/Run()
	var/mob/living/carbon/human/urist = dwarf("Urist", spot(19, 4))
	urist.set_resting(FALSE, TRUE)
	column(10, /turf/open/water)
	column(11, /turf/open/water)
	column(14, /turf/closed/wall/wooden)
	for(var/y in 1 to 7)
		var/turf/closed/wall/wall = spot(14, y)
		wall.battered = wall.strength() * 0.8 // or the ram takes its time
	var/list/crew = besiege(list("ram" = 1, "carriers" = 1))
	var/obj/structure/battering_ram/ram = locate() in range(2, spot(3, 4))
	TEST_ASSERT(ram, "the ram came")
	var/until = world.time + 100 SECONDS
	var/laid = FALSE
	var/fell = FALSE
	var/wades = 0
	var/most = 0
	while(world.time < until && !fell)
		sleep(1 SECONDS)
		for(var/mob/living/L as anything in siege.living())
			wades += istype(L.loc, /turf/open/water) && !siege_footing(L.loc)
		var/datum/siege_crew/engine/pushing = ram.siege_crew
		most = max(most, length(pushing.hands()))
		laid ||= !!bridge_in(11)
		for(var/y in 1 to 7)
			fell ||= !spot(14, y).density
	TEST_ASSERT(laid, "the carriers bridge the moat")
	TEST_ASSERT(fell, "the ram brings the wall down (it is at [ram.x - spot(0, 0).x],[ram.y - spot(0, 0).y])")
	TEST_ASSERT(ram.x > spot(11, 1).x, "it crossed on the planks")
	TEST_ASSERT(!wades, "and nobody waded")
	TEST_ASSERT(most >= 2, "its crew work it together") // some may still queue for the planks
	var/obj/structure/plank_bridge/bridge = bridge_in(11)
	TEST_ASSERT(bridge?.enemy_laid, "which are known for the enemy's")
	until = world.time + 25 SECONDS
	UNTIL(urist.getBruteLoss() > 0 || urist.stat || world.time > until)
	TEST_ASSERT(urist.getBruteLoss() > 0 || urist.stat, "and the army comes in")
	// The crew falls: the ram is anybody's.
	for(var/mob/living/L as anything in crew)
		L.death()
	for(var/mob/living/L as anything in siege.living())
		L.death()
	for(var/mob/living/L in bridge.loc)
		L.forceMove(spot(3, 4)) // nobody takes up planks with a body on them
	sleep(3 SECONDS)
	TEST_ASSERT(!length(siege.crews), "with nobody left there are no crews")
	TEST_ASSERT(!ram.siege_crew, "the ram is there for the taking")
	GLOB.fortress.check_siege()
	TEST_ASSERT(!GLOB.fortress.siege, "the siege is broken")
	var/list/last = GLOB.fortress.chronicle[length(GLOB.fortress.chronicle)]
	TEST_ASSERT(findtext(last["text"], "battering ram"), "the chronicle tells what they left")
	TEST_ASSERT(dwarf_ai_wants_trap(bridge, urist), "dwarves take up the planks once it is over")


/// Earth fills a channel that is full of water, where there is no need for planks.
/datum/unit_test/siege_engines/earth/Run()
	var/mob/living/carbon/human/urist = dwarf("Urist", spot(16, 4))
	urist.set_resting(FALSE, TRUE)
	column(8, /turf/open/floor/dirt)
	for(var/y in 1 to 7)
		spot(8, y).set_dug_up()
		liquid_give(spot(8, y), 0, LIQUID_WATER, LIQUID_FULL)
	TEST_ASSERT(liquid_shunned(spot(8, 4), 0), "the channel is deep")
	besiege(list("carriers" = 1))
	var/until = world.time + 40 SECONDS
	var/filled = FALSE
	while(world.time < until && !filled)
		sleep(1 SECONDS)
		for(var/y in 1 to 7)
			filled ||= !spot(8, y).is_dug_up()
	TEST_ASSERT(filled, "they fill it in")
	TEST_ASSERT(!bridge_in(8), "and keep their planks")

/// The catapult's crew finds something to throw at. When it falls, the catapult and its stones are the fortress's.
/datum/unit_test/siege_engines/catapult/Run()
	var/mob/living/carbon/human/urist = dwarf("Urist", spot(20, 4))
	urist.set_resting(FALSE, TRUE)
	column(18, /turf/closed/wall/stone)
	var/list/crew = besiege(list("catapults" = 1, "ram" = 1))
	var/obj/structure/siege_engine/catapult/field/catapult = locate() in range(2, spot(3, 4))
	TEST_ASSERT(catapult, "the catapult came")
	var/obj/structure/battering_ram/ram = locate() in range(2, spot(3, 4))
	qdel(ram) // It would be at the wall first.
	siege.obstacles = null
	for(var/mob/living/L as anything in crew)
		L.set_level(/datum/skill/siege_engines, 11, TRUE) // masters never miss
	var/stones = catapult.stock
	var/turf/closed/wall/target = spot(18, 4)
	siege.obstacles = list(list(target, 0, spot(17, 4), 0))
	siege.looked = INFINITY
	var/until = world.time + 60 SECONDS
	UNTIL(catapult.stock < stones && !catapult.loaded() || world.time > until)
	TEST_ASSERT(catapult.stock < stones && !catapult.loaded(), "it throws")
	TEST_ASSERT_EQUAL(catapult.dir, EAST, "the way the fortress lies")
	sleep(2 SECONDS)
	var/battered = 0
	for(var/until_next in 1 to 60)
		for(var/y in 1 to 7)
			var/turf/closed/wall/wall = spot(18, y)
			battered += istype(wall) ? wall.battered : 1
		if(battered)
			break
		sleep(1 SECONDS)
	TEST_ASSERT(battered, "at the wall")
	// The fortress's engine picks the crew, not the soldier who is nearer.
	var/obj/structure/siege_engine/ballista/ballista = allocate(/obj/structure/siege_engine/ballista, spot(17, 4))
	ballista.setDir(WEST)
	var/list/gunners = list()
	for(var/mob/living/L as anything in crew)
		if(istype(L.siege_crew, /datum/siege_crew/engine/catapult))
			gunners += L
	TEST_ASSERT_EQUAL(length(gunners), 2, "two work it")
	var/datum/siege_crew/engine/crew_datum = catapult.siege_crew
	STOP_PROCESSING(SSprocessing, crew_datum)
	for(var/mob/living/L as anything in siege.living())
		L.ai_controller?.set_ai_status(AI_STATUS_OFF)
		if(!(L in gunners))
			L.forceMove(spot(2, 1))
	var/mob/living/gunner = gunners[1]
	gunner.forceMove(spot(10, 4))
	var/mob/living/carbon/human/soldier = goblin(spot(13, 4))
	soldier.ai_controller.set_ai_status(AI_STATUS_OFF)
	TEST_ASSERT_EQUAL(ballista.find_target(), gunner, "a ballista shoots at the crew first")
	for(var/mob/living/L as anything in siege.living())
		L.death()
	stones = catapult.stock
	crew_datum.process(1)
	TEST_ASSERT(QDELETED(crew_datum), "dead, they are no crew")
	TEST_ASSERT(!catapult.siege_crew && !QDELETED(catapult), "the catapult stays")
	var/left = 0
	for(var/obj/item/stack/ore/stone/stone in catapult.loc)
		left++
	TEST_ASSERT(left >= stones, "with its stones beside it")
	urist.forceMove(get_step(catapult, NORTH))
	var/obj/item/stack/ore/stone/rock = locate() in catapult.loc
	urist.put_in_active_hand(rock)
	if(!catapult.loaded())
		TEST_ASSERT(catapult.load(urist, rock), "a dwarf loads it like the fortress's own")

/// Stones come down on whatever stands highest, and break walls.
/datum/unit_test/siege_engines/stones/Run()
	var/turf/closed/wall/stone/wall = spot(10, 4).ChangeTurf(/turf/closed/wall/stone)
	catapult_stone_lands(wall)
	TEST_ASSERT(wall.battered > 0, "a stone cracks the wall it hits")
	var/mob/living/carbon/human/under = dwarf("Urist", spot(6, 4))
	var/mob/living/carbon/human/above = dwarf("Rigoth", spot(6, 4))
	var/obj/structure/storey/floor/roof = allocate(/obj/structure/storey/floor, spot(6, 4), 1)
	above.set_storey(1)
	TEST_ASSERT_EQUAL(storey_top_at(spot(6, 4)), 1, "the roof is what stands highest")
	catapult_stone_lands(spot(6, 4))
	TEST_ASSERT(above.getBruteLoss() > 0, "a stone hits whoever is on the roof")
	TEST_ASSERT_EQUAL(under.getBruteLoss(), 0, "and nobody under it")
	var/obj/structure/siege_engine/catapult/field/catapult = allocate(/obj/structure/siege_engine/catapult/field, spot(16, 4))
	catapult.setDir(WEST)
	TEST_ASSERT(catapult.covers(above), "from the ground a catapult reaches the roof")
	TEST_ASSERT(!catapult.covers(under), "but not the room under it")
	above.set_storey(0)
	qdel(roof)

/// Once an attack is beaten the crews leave their engines and make for the edge of the map with the rest.
/datum/unit_test/siege_engines/retreat/Run()
	var/list/crew = besiege(list("ram" = 1, "catapults" = 1))
	var/mob/living/one = crew[1]
	TEST_ASSERT(one.siege_crew?.holds(one), "a crew keeps to its work")
	var/mob/living/carbon/human/urist = dwarf("Urist", get_step(one, EAST))
	TEST_ASSERT(!one.siege_crew.holds(one), "until somebody comes at them")
	qdel(urist)
	GLOB.fortress.siege_retreat(siege.living())
	TEST_ASSERT(!length(siege.crews), "they leave their engines")
	TEST_ASSERT(!one.siege_crew, "all of them")
	TEST_ASSERT_EQUAL(length(siege.engines_left()), 2, "which stay")
	var/obj/structure/siege_engine/catapult/field/catapult = locate() in range(3, spot(3, 4))
	TEST_ASSERT_EQUAL(catapult.stock, 0, "with nothing kept back")
	catapult.stock = 3
	catapult.world_save_loaded()
	TEST_ASSERT_EQUAL(catapult.stock, 0, "nor after a load")

/// What comes back when thing is saved and loaded at T, the way a save file holds it.
/datum/unit_test/siege_engines/saving/proc/reload(atom/movable/thing, turf/T)
	var/list/record = json_decode(json_encode(SSworld_save.save_atom(thing)))
	qdel(thing)
	for(var/obj/item/fallen_out in T)
		qdel(fallen_out)
	return SSworld_save.load_atom(record, T)

/// Cracked walls, planks over water and engines without a crew come back from a save as they were.
/datum/unit_test/siege_engines/saving/Run()
	var/turf/closed/wall/stone/wall = spot(10, 4).ChangeTurf(/turf/closed/wall/stone)
	wall.batter(wall.strength() / 2)
	var/battered = wall.battered
	var/list/record = json_decode(json_encode(list("turf" = SSworld_save.save_atom_turf(wall), "contents" = list())))
	wall.ChangeTurf(/turf/open/floor/rock)
	wall = SSworld_save.load_cell(spot(10, 4), record)
	TEST_ASSERT(istype(wall) && wall.battered == battered, "a wall comes back as worn as it was")
	wall.world_save_loaded()
	TEST_ASSERT_EQUAL(LAZYLEN(wall.dent_decals), 4, "and looks it")
	column(5, /turf/open/water)
	var/obj/structure/plank_bridge/bridge = allocate(/obj/structure/plank_bridge, spot(5, 4))
	bridge.enemy_laid = TRUE
	bridge = reload(bridge, spot(5, 4))
	bridge.world_save_loaded()
	TEST_ASSERT(bridge.enemy_laid && (bridge in GLOB.fortress_defences), "the enemy's planks are still to be taken up")
	TEST_ASSERT(siege_footing(spot(5, 4)), "and carry")
	var/obj/structure/battering_ram/ram = allocate(/obj/structure/battering_ram, spot(7, 4))
	ram.setDir(WEST)
	ram = reload(ram, spot(7, 4))
	TEST_ASSERT(ram.dir == WEST && ram.density && !ram.anchored, "the ram stands where it stood")
	var/obj/structure/siege_engine/catapult/field/catapult = allocate(/obj/structure/siege_engine/catapult/field, spot(8, 6))
	catapult.stock = 3
	new /obj/item/stack/ore/stone/stone(catapult)
	catapult = reload(catapult, spot(8, 6))
	TEST_ASSERT(catapult.loaded(), "the catapult keeps the stone in it")
	catapult.world_save_loaded()
	var/left = 0
	for(var/obj/item/stack/ore/stone/stone in spot(8, 6))
		left++
	TEST_ASSERT_EQUAL(left, 3, "and those its crew had lie beside it")
