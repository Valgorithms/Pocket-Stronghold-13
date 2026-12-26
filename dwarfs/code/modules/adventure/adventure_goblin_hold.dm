// A goblin fortress (Adventure Mode): a wall with a gate between two towers round a yard of
// trodden dirt. At the back stands the chief's hall, with a long table and a throne. Hides lie
// round the walls of the sleeping house, a troll sits in a pen, and somebody hammers at a
// forge. In a cell behind the gate the goblins keep people they took on the road
// (adventure_captives.dm).
//
// Goblins at the gate look out, others eat by the fire, one walks up and down the yard. They
// see no further than a few steps past what they do, so a careful party meets some of them
// at a time.
//
// Its spots:
// - "foe goblin", "foe goblin leader", "foe troll": where they wait, and what they do.
// - "round sentry": where the one on patrol goes.
// - "captive": where somebody is chained.

#define HOLD_REACH 20
#define HOLD_LEAST 16

/datum/place_plan/stronghold/goblins
	/// Half the depth and half the width of what the wall goes round.
	var/half_deep
	var/half_wide
	/// Half the width of the hall, and how deep its front lies.
	var/hall
	var/hall_front
	/// The side the sleeping house is on: 1 or -1. The cell and the pen are on the other.
	var/hand

/datum/place_plan/stronghold/goblins/proc/lay()
	half_deep = min(dice.between(13, 14), reach - 5)
	half_wide = min(dice.between(14, 15), reach - 3)
	hall = dice.between(5, 6)
	hall_front = half_deep - 8
	hand = dice.choose(list(-1, 1))
	var/road_side = dice.between(-3, 3)
	lay_ring()
	tunnel(x_of(-reach, road_side), y_of(-reach, road_side), x_of(-half_deep - 1, 0), y_of(-half_deep - 1, 0), SITE_GROUND, 3, 20)
	// The gate stands open, between two towers of solid stone.
	for(var/on in list(-1, 1))
		for(var/deep in -half_deep - 1 to 1 - half_deep)
			for(var/side in 2 to 4)
				mark(deep, side * on, SITE_WALL)
	for(var/side in -1 to 1)
		mark(-half_deep, side, SITE_HELD)
		mark(-half_deep - 1, side, SITE_HELD)
	draw_room(hall_front, -hall, half_deep + 1, hall)
	for(var/side in -1 to 1)
		draw_doorway(hall_front, side)
	draw_room(-2, hand * (half_wide - 6), 5, hand * (half_wide + 1))
	draw_doorway(dice.between(0, 1), hand * (half_wide - 6))
	draw_room(-7, -hand * (half_wide - 5), -2, -hand * (half_wide + 1))
	draw_doorway(-4, -hand * (half_wide - 5))
	roof_over()
	note("arrival", x_of(-reach - 3, road_side), y_of(-reach - 3, road_side), turn(entry, 180))

/// TRUE inside the wall, or on it. Its corners are round.
/datum/place_plan/stronghold/goblins/proc/in_ring(deep, side)
	return (abs(deep) / (half_deep + 0.3)) ** 4 + (abs(side) / (half_wide + 0.3)) ** 4 <= 1

/datum/place_plan/stronghold/goblins/proc/lay_ring()
	for(var/deep in -half_deep to half_deep)
		for(var/side in -half_wide to half_wide)
			if(!in_ring(deep, side))
				continue
			var/edge = FALSE
			for(var/dy in -1 to 1)
				for(var/dx in -1 to 1)
					edge ||= !in_ring(deep + dy, side + dx)
			mark(deep, side, edge ? SITE_WALL : SITE_GROUND)

// ---- building ------------------------------------------------------------------------

/datum/adventure_state/proc/build_dark_fortress()
	var/datum/place_plan/stronghold/goblins/plan = new(place_dice("hold"), clamp(room_round() - 5, HOLD_LEAST, HOLD_REACH))
	plan.lay()
	var/datum/place_builder/stronghold/goblins/builder = new(src, plan)
	builder.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()
	return plan.reach

/datum/place_builder/stronghold/goblins
	var/datum/place_plan/stronghold/goblins/goblins

/datum/place_builder/stronghold/goblins/New(datum/adventure_state/_state, datum/place_plan/stronghold/goblins/_plan)
	. = ..()
	goblins = _plan

/datum/place_builder/stronghold/goblins/proc/build()
	lay_ground()
	raise_walls()
	put_gate()
	put_fire()
	put_forge()
	put_loot_cart()
	put_hall()
	put_sleeping_house()
	put_cell()
	put_pen()
	litter()
	plant_ground(1.5)

/// Skulls along the road, torches on the towers, and two on guard.
/datum/place_builder/stronghold/goblins/proc/put_gate()
	var/deep = -goblins.half_deep
	for(var/on in list(-1, 1))
		put_torch(deep - 2, on * 3, hold.way("in"))
		put(/obj/structure/adventure/skull_stake, deep - 3, on * 2)
		if(plan.reach + deep > 5 && dice.chance(70))
			put(/obj/structure/adventure/skull_stake, deep - 5, on * dice.between(3, 4))
		hold.note_in("foe goblin", deep + 2, on, hold.way("out"), "look round")

/// Where they eat.
/datum/place_builder/stronghold/goblins/proc/put_fire()
	var/deep = -goblins.half_deep + 7
	var/side = goblins.hand * 4
	put(/obj/structure/campfire/lit, deep, side)
	var/list/seats = dice.mixed(list(list(0, 1, "less"), list(0, -1, "more"), list(1, 0, "out")))
	for(var/i in 1 to 3)
		var/list/seat = seats[i]
		put(/obj/structure/chair/log, deep + seat[1], side + seat[2], hold.way(seat[3]))
		if(i < 3)
			hold.note_in("foe goblin", deep + seat[1], side + seat[2], hold.way(seat[3]), "by the fire")
	for(var/n in 1 to 3)
		drop_in(/obj/item/log, deep - 1, side + goblins.hand * 2)
	for(var/n in 1 to 2)
		drop_in(/obj/item/food/meat/slab, deep - 1, side - goblins.hand)

/// A forge under the open sky, and the one who works at it.
/datum/place_builder/stronghold/goblins/proc/put_forge()
	var/deep = -goblins.half_deep + 5
	var/side = goblins.hand * (goblins.half_wide - 4)
	var/toward = hold.way_to(goblins.hand)
	var/obj/structure/forge/forge = put(/obj/structure/forge, deep, side + goblins.hand)
	forge.fuel = 200
	put(/obj/structure/anvil, deep + 2, side)
	put(/obj/structure/barrel, deep + 1, side + goblins.hand * 2)
	hold.note_in("foe goblin", deep + 2, side - goblins.hand, toward, "hammer")
	for(var/n in 1 to 3)
		var/obj/item/ingot/ingot = drop_in(/obj/item/ingot, deep, side - goblins.hand)
		ingot.apply_material(dice.choose(list(/datum/material/iron, /datum/material/copper, /datum/material/bronze)))

/// Somebody's wagon, dragged in from the road and picked clean.
/datum/place_builder/stronghold/goblins/proc/put_loot_cart()
	var/deep = dice.between(0, 1)
	var/side = goblins.hand * 4
	var/obj/structure/embark_wagon/broken/cart = put(/obj/structure/embark_wagon/broken, deep, side)
	cart.logs = 2
	cart.topple(dice.choose(list(-12, 13, 16)))
	for(var/list/step in list(list(-1, 0), list(1, 0), list(-1, 1), list(0, 1), list(1, 1)))
		var/x = hold.x_of(deep, side) + step[1]
		var/y = hold.y_of(deep, side) + step[2]
		if(plan.mark_at(x, y) == SITE_GROUND)
			plan.set_mark(x, y, SITE_HELD)

/// The hall: a fire in the middle, a table along one wall, the throne at the far end.
/datum/place_builder/stronghold/goblins/proc/put_hall()
	var/front = goblins.hall_front
	var/back = goblins.half_deep
	var/on = dice.choose(list(-1, 1))
	put(/obj/structure/chair/stone/throne, back, 0, hold.way("out"))
	hold.note_in("foe goblin leader", back, 0, hold.way("out"), "by the fire")
	for(var/side in list(-2, 2))
		put(/obj/structure/adventure/skull_stake, back, side)
	put(/obj/structure/campfire/lit, front + 4, 0)
	for(var/deep in front + 3 to front + 5)
		put(/obj/structure/table/stone, deep, on * 3)
		put(/obj/structure/chair/stone, deep, on * 4, hold.way_to(-on))
		if(dice.chance(60))
			var/path = dice.choose(list(/obj/item/food/sausage, /obj/item/reagent_containers/glass/cup/metal, /obj/item/food/meat/slab, /obj/item/reagent_containers/glass/cup/wooden))
			drop_in(path, deep, on * 3, 0, 6)
	for(var/list/chest in list(list(1 - goblins.hall, 220), list(goblins.hall - 1, 160)))
		state.put_treasure(hold.x_of(back, chest[1]), hold.y_of(back, chest[1]), chest[2])
		hold.mark(back, chest[1], SITE_BLOCKED)
	for(var/side in list(-1, 1))
		put_torch(front + 1, side * 3, hold.way("out"))
		put_torch(back - 2, side * (goblins.hall - 1), hold.way_to(side))
	put(/obj/structure/barrel, front + 2, -on * (goblins.hall - 1))
	hold.note_in("foe goblin", front + 2, -on * 2, hold.way("out"), "shift weight")

/// Hides along the walls, one for each of them.
/datum/place_builder/stronghold/goblins/proc/put_sleeping_house()
	var/hand = goblins.hand
	var/near = goblins.half_wide - 5
	var/far = goblins.half_wide
	for(var/side in near to far step 2)
		for(var/deep in list(-1, 4))
			if(hold.look(deep, side * hand) != SITE_FLOOR)
				continue
			for(var/i in 1 to 2)
				drop_in(dice.choose(list(/obj/item/stack/sheet/animalhide/goat, /obj/item/stack/sheet/animalhide/goat/blue, /obj/item/stack/sheet/animalhide/bear)), deep, side * hand, 0, 4)
			hold.mark(deep, side * hand, SITE_HELD)
	put_torch(dice.between(1, 2), far * hand, hold.way_to(hand))
	put(/obj/structure/barrel, 1, (far - 1) * hand)
	var/list/ground = hold.squares(-1, near * hand, 4, far * hand)
	for(var/path in list(/obj/item/club, /obj/item/reagent_containers/glass/cup/wooden, /obj/item/pickaxe, /obj/structure/old_bones))
		strew(path, ground, ispath(path, /obj/structure) ? dice.between(0, 359) : 0)

/// The cell: chains in the floor along its far wall, and somebody at its door.
/datum/place_builder/stronghold/goblins/proc/put_cell()
	var/on = -goblins.hand
	var/far = goblins.half_wide
	var/toward = hold.way_to(-on)
	for(var/deep in list(-3, -5))
		var/side = hold.look(deep, far * on) == SITE_FLOOR ? far : far - 1
		var/obj/structure/restraint/chain = put(/obj/structure/restraint, deep, side * on)
		chain.name = "chain"
		chain.desc = "It is fixed to the floor. The other end goes round somebody's ankle."
		hold.note_in("captive", deep, side * on, toward)
	put(/obj/item/reagent_containers/glass/bucket, -6, (far - 2) * on)
	strew(/obj/structure/old_bones, hold.squares(-6, (far - 4) * on, -3, far * on), dice.between(0, 359))
	put_torch(-3, (far - 3) * on, hold.way("in"))
	hold.note_in("foe goblin", -5, (goblins.half_wide - 6) * on, toward, "look round")
	// The one on patrol goes from there to the hall.
	hold.note_in("foe goblin", -goblins.half_deep + 4, on * 3, hold.way("out"), "round sentry")
	hold.note_in("round sentry", -goblins.half_deep + 4, on * 3, hold.way("out"))
	hold.note_in("round sentry", goblins.hall_front - 2, on * 3, hold.way("in"))
	hold.note_in("round sentry", goblins.hall_front - 2, -on, toward)

/// A troll among its bones. The pen was built round it, and the way out never got a gate.
/datum/place_builder/stronghold/goblins/proc/put_pen()
	var/on = -goblins.hand
	var/near = goblins.hall + 2
	var/far = goblins.half_wide - 2
	var/gap = round((near + far) / 2)
	for(var/deep in 1 to 6)
		for(var/side in near to far)
			if(hold.look(deep, side * on) != SITE_GROUND)
				continue
			var/edge = deep == 1 || deep == 6 || side == near || side == far
			if(!edge)
				continue
			if(deep == 1 && abs(side - gap) <= 1)
				hold.mark(deep, side * on, SITE_HELD)
				continue
			put(/obj/structure/fence/stone, deep, side * on)
	hold.note_in("foe troll", 4, gap * on, hold.way("out"))
	var/list/ground = hold.squares(2, (near + 1) * on, 5, (far - 1) * on, SITE_GROUND)
	for(var/path in list(/obj/structure/old_bones, /obj/structure/old_bones, /obj/item/food/meat/slab, /obj/structure/debris/rock))
		var/list/square = strew(path, ground, ispath(path, /obj/structure/old_bones) ? dice.between(0, 359) : 0)
		var/obj/structure/debris/gravel = square && storey_locate_at(/obj/structure/debris, state.at(square[1], square[2]))
		gravel?.apply_material(/datum/material/stone)

/// What nobody picks up.
/datum/place_builder/stronghold/goblins/proc/litter()
	var/list/ground = hold.squares(3 - goblins.half_deep, 2 - goblins.half_wide, goblins.hall_front - 1, goblins.half_wide - 2, SITE_GROUND)
	for(var/path in list(/obj/structure/old_bones, /obj/structure/old_bones, /obj/structure/old_bones, /obj/structure/debris/wood, /obj/structure/debris/wood, /obj/item/reagent_containers/glass/cup/wooden, /obj/item/reagent_containers/glass/sack, /obj/item/stick))
		var/list/square = strew(path, ground, ispath(path, /obj/structure/old_bones) ? dice.between(0, 359) : 0)
		var/obj/structure/debris/wood/boards = square && storey_locate_at(/obj/structure/debris/wood, state.at(square[1], square[2]))
		boards?.apply_material(/datum/material/wood/pine/treated)

#undef HOLD_REACH
#undef HOLD_LEAST
