// A ruin (Adventure Mode): what is left of a settlement that a horde sacked. The buildings
// are the ones of a town (adventure_town.dm), a hall and a few more round an old well, and
// then years go over them: stretches of wall come down but the corners and doorways stand,
// rubble lies where the wall was, furniture breaks in the room it belonged to, and what
// grows outside comes in through the holes.
//
// What people once kept lies under the rubble: clear it away to find it. Whoever is there
// now is rolled with the rest (ruin_dwellers()): the dead who stand where they fell, kobolds
// digging for scraps, goblins round a fire, or nobody.

/// How far a ruin reaches from its well at most.
#define RUIN_REACH 19
/// Coins the things under its rubble are worth, more or less.
#define RUIN_GOODS 120

/datum/place_plan/town/ruin/lay()
	lay_square(3, 4)
	entry_bend = lay_road(entry, reach)
	lay_road(dice.choose(GLOB.cardinals - entry), reach - dice.between(1, 6))
	var/ex = x_of(-1, 0)
	var/ey = y_of(-1, 0)
	var/hand = dice.choose(list(-1, 1))
	var/px = x_of(0, hand)
	var/py = y_of(0, hand)
	if(dice.chance(50))
		place("hall", 9, dice.between(9, 10), 4, -ex * 10, -ey * 10)
	else
		place("hall", 11, 8, 5, -ex * 9, -ey * 9)
	if(!length(lots))
		place("hall", 9, 8, 4, -ex * 8, -ey * 8, 4)
	// Two or three more, never the same ones.
	var/list/others = dice.mixed(list("tavern", "smithy", "bakery", "guardhouse", "house"))
	var/list/sides = list(list(px * 10, py * 10), list(-px * 10, -py * 10), list(ex * 11 - px * 7, ey * 11 - py * 7))
	for(var/i in 1 to dice.between(2, 3))
		var/near_x = sides[i][1]
		var/near_y = sides[i][2]
		switch(others[i])
			if("tavern")
				place("tavern", 10, 9, 4, near_x, near_y, 3)
			if("smithy")
				place("smithy", 8, 6, 2, near_x, near_y, 3, GLOB.cardinals - NORTH)
			if("bakery")
				place("bakery", 8, 6, 2, near_x, near_y, 3, GLOB.cardinals - NORTH)
			if("guardhouse")
				place("guardhouse", 7, 6, 3, near_x, near_y, 3)
			else
				place_house("house", near_x, near_y)
	wear_roads()

/// Who lives in this ruin now: a kind of foe, or null.
/datum/adventure_state/proc/ruin_dwellers()
	var/datum/adventure_dice/dice = place_dice("dwellers")
	return dice.choose(list("skeleton", "skeleton", "kobold", "goblin", null))

/datum/adventure_state/proc/build_ruin()
	var/datum/place_plan/town/ruin/plan = new(place_dice("ruin"), clamp(room_round() - 5, 12, RUIN_REACH))
	plan.lay()
	var/datum/adventure_town/ruin/ruin = new(src, plan)
	ruin.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()
	return plan.reach

/datum/adventure_town/ruin
	/// The horde set fire to it.
	var/burned = FALSE
	/// What walls and furniture break into.
	var/rubble
	var/rubble_material
	/// The small heaps of rubble that lie inside.
	var/list/obj/structure/debris/heaps = list()
	/// Where a wall came down: the turfs of each gap, by lot.
	var/list/gaps = list()

/datum/adventure_town/ruin/New(datum/adventure_state/_state, datum/place_plan/town/_plan)
	. = ..()
	burned = dice.chance(40)
	var/stone = wall == /turf/closed/wall/stone
	rubble = stone ? /obj/structure/debris/brick : /obj/structure/debris/wood
	rubble_material = stone ? /datum/material/stone : /datum/material/wood/pine/treated

/datum/adventure_town/ruin/build()
	level()
	var/list/throne
	for(var/datum/town_lot/lot as anything in town.lots)
		switch(splittext(lot.kind, " ")[1])
			if("hall")
				build_hall(lot)
				throne = plan.spots["head"][1]
			if("tavern")
				build_tavern(lot)
			if("smithy")
				build_smithy(lot)
			if("bakery")
				build_bakery(lot)
			if("guardhouse")
				build_guardhouse(lot)
			else
				build_house(lot)
		CHECK_TICK
	// Nobody lives, works or sleeps here any more.
	plan.spots = list()
	for(var/datum/town_lot/lot as anything in town.lots)
		age(lot)
		CHECK_TICK
	overgrow()
	way_in()
	if(throne)
		hide_keepsake(throne)
	bury_goods()
	move_in(state.ruin_dwellers())
	plant_ground(2)

// ---- time ------------------------------------------------------------------------

/// The turfs lot stands on, and with inside only those within its walls.
/datum/adventure_town/ruin/proc/turfs_of(datum/town_lot/lot, inside = FALSE)
	. = list()
	var/edge = inside ? 1 : 0
	for(var/b in edge to lot.d - 1 - edge)
		for(var/a in edge to lot.w - 1 - edge)
			. += state.at(lot.x_of(a, b), lot.y_of(a, b))

/// The way the wall on T runs: NORTH or EAST, or 0 at a corner, beside a door and where two
/// walls meet. Those stand.
/datum/adventure_town/ruin/proc/wall_runs(turf/T)
	if(!istype(T, wall))
		return 0
	var/upright = istype(get_step(T, NORTH), wall) + istype(get_step(T, SOUTH), wall)
	var/across = istype(get_step(T, EAST), wall) + istype(get_step(T, WEST), wall)
	if(upright == 2 && !across)
		return NORTH
	if(across == 2 && !upright)
		return EAST
	return 0

/// Everything on lot falls to pieces.
/datum/adventure_town/ruin/proc/age(datum/town_lot/lot)
	var/list/ground = turfs_of(lot)
	var/list/fallen = list()
	for(var/n in 1 to clamp(round(length(ground) / 22), 2, 4))
		for(var/turf/T as anything in dice.mixed(ground))
			var/runs = wall_runs(T)
			if(!runs)
				continue
			// The next gap leaves a piece of wall standing in between.
			var/near = FALSE
			for(var/turf/gone as anything in fallen)
				near ||= get_dist(gone, T) <= 3
			if(near)
				continue
			var/list/gap = list(T)
			var/length = dice.between(2, 4)
			for(var/direction in dice.mixed(list(runs, turn(runs, 180))))
				var/turf/next = get_step(T, direction)
				while(length(gap) < length && wall_runs(next) == runs)
					gap += next
					next = get_step(next, direction)
			fallen += gap
			gaps += list(list(lot, gap, runs))
			break
	break_things(lot, fallen)
	for(var/list/gap in gaps)
		if(gap[1] == lot)
			bring_down(lot, gap[2], gap[3])

/// The wall on the turfs of gap, which runs that way, comes down inwards and outwards.
/datum/adventure_town/ruin/proc/bring_down(datum/town_lot/lot, list/gap, runs)
	for(var/turf/T as anything in gap)
		T = T.ScrapeAway()
		// At the ragged end a piece too big to step over may still stand up.
		var/large = length(gap) > 2 && T == gap[length(gap)] && dice.chance(50)
		if(large || dice.chance(85))
			lay_rubble(T, large)
		for(var/direction in list(turn(runs, 90), turn(runs, -90)))
			var/turf/beside = get_step(T, direction)
			if(dice.chance(45) && isopenturf(beside) && !beside.is_blocked_turf(storey = 0) && !storey_locate_at(/obj/structure, beside))
				var/obj/structure/debris/heap = lay_rubble(beside)
				if(beside in turfs_of(lot, TRUE))
					heaps += heap
	// Grass comes in through the hole, in one patch.
	var/list/ground = turfs_of(lot)
	var/r = 1.2 + dice.unit() * 1.4
	for(var/turf/T as anything in gap)
		for(var/turf/open/floor/inside in range(2, T))
			if(!(inside in ground) || istype(inside, /turf/open/floor/dirt/grass) || (inside.x - T.x) ** 2 + (inside.y - T.y) ** 2 > r * r)
				continue
			inside.ChangeTurf(/turf/open/floor/dirt/grass)
			if(!storey_locate_at(/obj/structure, inside) && dice.chance(25))
				plant_wild(inside)

/datum/adventure_town/ruin/proc/lay_rubble(turf/T, large = FALSE)
	var/path = large ? (rubble == /obj/structure/debris/brick ? /obj/structure/debris/brick/large : /obj/structure/debris/wood/large) : rubble
	var/obj/structure/debris/heap = new path(T)
	heap.apply_material(rubble_material)
	if(!large)
		heap.pixel_x = dice.between(-4, 4)
		heap.pixel_y = dice.between(-4, 4)
	if(burned && rubble == /obj/structure/debris/wood)
		heap.color = "#5a5049"
	return heap

/// What stood in the rooms of lot: food rotted and tools were carried off, light things lie
/// where they were knocked over, and what was near a wall that fell is broken.
/datum/adventure_town/ruin/proc/break_things(datum/town_lot/lot, list/turf/fallen)
	for(var/turf/T as anything in turfs_of(lot) + turfs_before(lot))
		var/crushed = FALSE
		for(var/turf/gone as anything in fallen)
			crushed ||= get_dist(gone, T) <= 2
		for(var/obj/thing in storey_contents(T, T))
			if(istype(thing, /obj/item))
				if(!istype(thing, /obj/item/reagent_containers/glass/cup) && !istype(thing, /obj/item/reagent_containers/glass/cooking_pot) || !dice.chance(35))
					qdel(thing)
				else
					thing.reagents.clear_reagents()
					thing.pixel_x = dice.between(-10, 10)
					thing.pixel_y = dice.between(-10, 10)
			else if(istype(thing, /obj/structure/sconce))
				var/obj/structure/sconce/sconce = thing
				if(!isclosedturf(get_step(T, turn(sconce.dir, 180))) || (get_step(T, turn(sconce.dir, 180)) in fallen) || dice.chance(50))
					qdel(sconce)
				else
					QDEL_NULL(sconce.torch)
					sconce.update_appearance()
			else if(istype(thing, /obj/structure))
				break_thing(thing, crushed)

/// The ground in front of lot, where signs and benches stand.
/datum/adventure_town/ruin/proc/turfs_before(datum/town_lot/lot)
	. = list()
	for(var/a in 0 to lot.w - 1)
		. += state.at(lot.x_of(a, -1), lot.y_of(a, -1))

/datum/adventure_town/ruin/proc/break_thing(obj/structure/thing, crushed)
	if(istype(thing, /obj/structure/forge) || istype(thing, /obj/structure/oven) || istype(thing, /obj/structure/anvil) || istype(thing, /obj/structure/chair/stone/throne))
		var/obj/structure/forge/forge = thing
		if(istype(forge))
			forge.fuel = 0
		var/obj/structure/oven/oven = thing
		if(istype(oven))
			oven.fuel = 0
		return // too heavy to break or carry off
	if(istype(thing, /obj/structure/barrel))
		thing.reagents.clear_reagents()
		thing.update_appearance()
	var/turf/T = thing.loc
	// Doors were beaten in, and most fences lie on the ground.
	if(istype(thing, /obj/structure/mineral_door) || dice.chance(crushed ? 75 : (istype(thing, /obj/structure/fence) ? 65 : 25)))
		var/wooden = !findtext("[thing.type]", "stone")
		qdel(thing)
		var/obj/structure/debris/remains = wooden ? new /obj/structure/debris/wood(T) : new /obj/structure/debris/brick(T)
		remains.apply_material(wooden ? /datum/material/wood/pine/treated : /datum/material/stone)
		if(burned && wooden)
			remains.color = "#5a5049"
		return
	if(istype(thing, /obj/structure/fence))
		return
	if(istype(thing, /obj/structure/chair) || istype(thing, /obj/structure/barrel) || istype(thing, /obj/structure/sign))
		if(dice.chance(60))
			thing.topple(dice.choose(list(-90, 90)) + dice.between(-20, 20))
	if(burned && !findtext("[thing.type]", "stone") && !istype(thing, /obj/structure/sign) && dice.chance(60))
		thing.char_through()

/// Grass takes the streets back, a patch at a time, and shoots come up between the houses.
/datum/adventure_town/ruin/proc/overgrow()
	state.put(/obj/structure/well, 0, 0)
	var/list/street = list()
	for(var/y in -plan.reach to plan.reach)
		for(var/x in -plan.reach to plan.reach)
			if(plan.mark_at(x, y) in list(TOWN_ROAD, TOWN_SQUARE, TOWN_PATH))
				street += list(list(x, y))
	for(var/n in 1 to round(length(street) / 14))
		var/list/middle = dice.choose(street)
		var/r = 1 + dice.unit() * 1.8
		for(var/turf/open/floor/T in range(2, state.at(middle[1], middle[2])))
			var/dx = T.x - state.centre.x
			var/dy = T.y - state.centre.y
			if(!(plan.mark_at(dx, dy) in list(TOWN_ROAD, TOWN_SQUARE, TOWN_PATH)) || sqrt((dx - middle[1]) ** 2 + (dy - middle[2]) ** 2) > r)
				continue
			T.ChangeTurf(/turf/open/floor/dirt/grass)
			if(dice.chance(12) && !storey_locate_at(/obj/structure, T))
				plant_wild(T)
	for(var/list/gap in gaps)
		// A young tree has taken root in one hole or another.
		var/turf/T = dice.choose(gap[2])
		if(dice.chance(25) && !T.is_blocked_turf(storey = 0) && length(gap[2]) > 2)
			for(var/obj/structure/debris/heap in storey_contents(T, T))
				qdel(heap)
			plant_tree(T, 2)

/// What is left of the gate, and where the party comes in.
/datum/adventure_town/ruin/proc/way_in()
	var/far = plan.reach - 2
	for(var/side in list(-1, 1))
		var/x = x_across(-far, side * 2)
		var/y = y_across(-far, side * 2)
		if(plan.mark_at(x, y))
			continue
		plan.set_mark(x, y, TOWN_LOT)
		var/turf/T = state.clear_tile(state.at(x, y))
		T = T.ChangeTurf(floor, /turf/open/floor/dirt)
		if(dice.chance(60))
			T.PlaceOnTop(wall)
		else
			lay_rubble(T)
	plan.note("arrival", x_across(-plan.reach - 3, 0), y_across(-plan.reach - 3, 0), turn(plan.entry, 180))

/// deep in from the middle, across from the middle of the road where it leaves the paper.
/datum/adventure_town/ruin/proc/x_across(deep, across)
	return (plan.entry & (NORTH|SOUTH)) ? town.entry_bend + across : plan.x_of(deep, 0)

/datum/adventure_town/ruin/proc/y_across(deep, across)
	return (plan.entry & (NORTH|SOUTH)) ? plan.y_of(deep, 0) : town.entry_bend + across

// ---- what lies under it ------------------------------------------------------------

/// Free ground within r of T that somebody can stand on, in no order.
/datum/adventure_town/ruin/proc/free_near(turf/T, r = 1, list/turf/among)
	. = list()
	for(var/turf/open/near in range(r, T))
		if(near != T && (!among || (near in among)) && !near.is_blocked_turf(storey = 0) && !istype(near, /turf/open/water))
			. += near
	return dice.mixed(.)

/// The family's best things were kept by the seat at the head of the hall, and part of the
/// wall came down on them.
/datum/adventure_town/ruin/proc/hide_keepsake(list/throne)
	var/turf/seat = state.at(throne[1], throne[2])
	var/obj/structure/debris/heap
	for(var/turf/T as anything in free_near(seat))
		for(var/obj/structure/S in storey_contents(T, T))
			qdel(S)
		heap = lay_rubble(T)
		break
	if(heap)
		plan.note("keepsake", heap.x - state.centre.x, heap.y - state.centre.y)

/// Things of worth under the rubble in the rooms.
/datum/adventure_town/ruin/proc/bury_goods()
	var/list/open_heaps = list()
	for(var/obj/structure/debris/heap as anything in heaps)
		if(!QDELETED(heap) && !heap.density)
			open_heaps += heap
	if(!length(open_heaps))
		return
	var/worth = RUIN_GOODS
	var/list/goods = adventure_goods()
	for(var/id in dice.mixed(goods))
		if(worth <= 0)
			return
		var/price = adventure_good_price(id)
		if(goods[id][2] == "Food and drink" || price > worth * 1.2)
			continue
		var/obj/structure/debris/heap = dice.choose(open_heaps)
		adventure_make_good(id, heap)
		worth -= price

/// Puts thing where the plan says a keepsake lies: under the rubble there, or under a fresh
/// heap when somebody cleared it away before.
/datum/adventure_state/proc/bury_keepsake(obj/item/thing)
	var/list/spot = plan_spot("keepsake")
	var/turf/T = spot ? at(spot[1], spot[2]) : at(0, 9)
	var/obj/structure/debris/heap = storey_locate_at(/obj/structure/debris, T)
	if(!heap)
		var/stone = style()[1] == /turf/closed/wall/stone
		heap = stone ? new /obj/structure/debris/brick(T) : new /obj/structure/debris/wood(T)
		heap.apply_material(stone ? /datum/material/stone : /datum/material/wood/pine/treated)
	thing.forceMove(heap)

// ---- who moved in ------------------------------------------------------------------

/// Notes name at T, looking at what.
/datum/adventure_town/ruin/proc/note_at(name, turf/T, direction = SOUTH)
	plan.note(name, T.x - state.centre.x, T.y - state.centre.y, direction)

/datum/adventure_town/ruin/proc/way_to(turf/from, turf/what)
	return plan.toward(from.x, from.y, what.x, what.y)

/// The turf just inside or outside the doorway of lot.
/datum/adventure_town/ruin/proc/doorway(datum/town_lot/lot, b = 0)
	if(findtext(lot.kind, "yard"))
		b += lot.d > 7 ? 3 : 2
	return state.at(lot.x_of(lot.door, b), lot.y_of(lot.door, b))

/datum/adventure_town/ruin/proc/move_in(kind)
	var/datum/town_lot/hall = town.lots[1]
	var/datum/town_lot/other = locate_last_lot()
	switch(kind)
		if("skeleton")
			// One fell in the doorway of the hall, one before the throne, one in a hole in a wall.
			var/turf/door = doorway(hall)
			note_at("foe skeleton", door, hall.facing)
			var/turf/middle = state.at(hall.x_of(round(hall.w / 2), hall.d - 3), hall.y_of(round(hall.w / 2), hall.d - 3))
			for(var/turf/T as anything in free_near(middle, 2, turfs_of(hall, TRUE)))
				note_at("foe skeleton", T, way_to(T, door))
				break
			for(var/list/gap as anything in dice.mixed(gaps))
				var/turf/T = free_gap(gap[2])
				if(gap[1] == hall || !T)
					continue
				note_at("foe skeleton", T, way_to(state.at(0, 0), T) == SOUTH ? NORTH : way_to(T, state.at(0, 0)))
				break
		if("kobold", "goblin")
			camp_in(other, kind)

/datum/adventure_town/ruin/proc/free_gap(list/gap)
	for(var/turf/T as anything in gap)
		if(!T.is_blocked_turf(storey = 0))
			return T

/// The building furthest from the hall.
/datum/adventure_town/ruin/proc/locate_last_lot()
	RETURN_TYPE(/datum/town_lot)
	return town.lots[length(town.lots)]

/// A fire in the middle of what room is left, hides by the wall, and somebody at the door.
/datum/adventure_town/ruin/proc/camp_in(datum/town_lot/lot, kind)
	var/list/room = turfs_of(lot, TRUE)
	var/turf/hearth
	var/most = 0
	for(var/turf/T as anything in room)
		if(!isopenturf(T) || T.is_blocked_turf(storey = 0))
			continue
		var/free = length(free_near(T, 1, room)) + dice.unit()
		if(free > most)
			most = free
			hearth = T
	if(!hearth)
		return
	for(var/obj/structure/S in storey_contents(hearth, hearth))
		qdel(S)
	new /obj/structure/campfire/lit(hearth)
	note_at("fire", hearth)
	var/list/taken = list(hearth)
	for(var/turf/T as anything in free_near(hearth, 1, room))
		if(length(taken) > 3)
			break
		if(T.x != hearth.x && T.y != hearth.y)
			continue
		taken += T
		note_at("den fire", T, way_to(T, hearth))
	// They broke up what was left for firewood.
	for(var/turf/T as anything in free_near(hearth, 2, room) - taken)
		taken += T
		for(var/n in 1 to 3)
			drop(/obj/item/log, T.x - state.centre.x, T.y - state.centre.y)
		note_at("den wood", T)
		break
	var/beds = 0
	for(var/turf/T as anything in dice.mixed(room) - taken)
		var/wall_side = 0
		for(var/direction in GLOB.cardinals)
			if(isclosedturf(get_step(T, direction)))
				wall_side = direction
		if(!wall_side || !isopenturf(T) || T.is_blocked_turf(storey = 0) || storey_locate_at(/obj/structure, T))
			continue
		taken += T
		note_at("den bed", T, turn(wall_side, 180))
		drop(dice.choose(list(/obj/item/stack/sheet/animalhide/goat, /obj/item/stack/sheet/animalhide/bear)), T.x - state.centre.x, T.y - state.centre.y, 0, 4)
		if(++beds >= 3)
			break
	var/turf/door = doorway(lot)
	note_at("den guard", door, lot.facing)
	note_at("den lookout", doorway(lot, -2), lot.facing)
	for(var/obj/structure/debris/heap as anything in dice.mixed(heaps))
		if(QDELETED(heap))
			continue
		var/list/beside = free_near(heap, 1)
		if(length(beside))
			note_at("den rubble", beside[1], way_to(beside[1], heap))
	if(kind == "goblin") // one on watch, the others by the fire
		for(var/list/spot in list(plan.spots["den guard"][1]) + plan.spots["den fire"])
			plan.note("foe goblin", spot[1], spot[2], spot[3])
		return
	for(var/list/job as anything in den_jobs())
		var/list/spots = plan.spots[job[3]]
		if(length(spots) >= job[2])
			var/list/spot = spots[job[2]]
			plan.note("foe kobold", spot[1], spot[2], spot[3])

#undef RUIN_REACH
#undef RUIN_GOODS
