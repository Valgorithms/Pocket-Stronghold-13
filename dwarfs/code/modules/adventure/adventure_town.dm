// Builds a settlement from its plan (adventure_town_plan.dm), inside and out (Adventure Mode).
//
// Dwarves build in stone, humans and elves in wood. Floors are packed dirt or rough stone,
// indoors and out. What stands in a building is what its people work, eat and sleep with, so
// every seat looks at its table and every bench has its back to a wall, and each spot
// somebody uses is noted in the plan for adventure_work.dm.
//
// Goods lying on a stall, or on the smith's and the baker's tables, are for sale: taking one
// pays for it out of the party's purse (see /datum/element/adventure_ware).

/datum/adventure_state/proc/build_settlement()
	var/homes = 0
	for(var/role in settlement_roles())
		if(!(role in list("guard", "innkeeper", "performer", "wanderer")))
			homes++
	var/datum/adventure_dice/dice = place_dice("plan")
	var/half = min(centre.x, centre.y, world.maxx - centre.x, world.maxy - centre.y)
	var/datum/town_plan/plan = new(dice, clamp(half - 5, 12, 26))
	plan.lay(homes, place["large"] ? 3 : 2)
	var/datum/adventure_town/town = new(src, plan)
	town.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()
	return plan.reach

/datum/adventure_town
	var/datum/adventure_state/state
	var/datum/town_plan/plan
	var/datum/adventure_dice/dice
	/// What walls, floors, tables and chairs are here.
	var/wall
	var/floor
	var/list/door_materials
	var/table
	var/chair
	var/fence
	var/gate
	/// The road, and the square.
	var/road = /turf/open/floor/dirt
	var/paving = /turf/open/floor/dirt

/datum/adventure_town/New(datum/adventure_state/_state, datum/town_plan/_plan)
	state = _state
	plan = _plan
	dice = plan.dice
	var/list/look = state.style()
	wall = look[1]
	door_materials = look[3]
	table = look[4]
	chair = look[5]
	var/stone = wall == /turf/closed/wall/stone
	floor = stone ? /turf/open/floor/rock : /turf/open/floor/dirt
	fence = stone ? /obj/structure/fence/stone : /obj/structure/fence/wooden
	gate = stone ? /obj/structure/gate/stone : /obj/structure/gate/wooden
	if(stone || dice.chance(40))
		paving = /turf/open/floor/rock

/datum/adventure_town/proc/build()
	level()
	for(var/datum/town_lot/lot as anything in plan.lots)
		switch(splittext(lot.kind, " ")[1])
			if("hall")
				build_hall(lot)
			if("tavern")
				build_tavern(lot)
			if("smithy")
				build_smithy(lot)
			if("bakery")
				build_bakery(lot)
			if("guardhouse")
				build_guardhouse(lot)
			if("garden")
				build_garden(lot)
			if("pen")
				build_pen(lot)
			if("yard")
				build_yard(lot)
			else
				build_house(lot)
		CHECK_TICK
	build_gate()
	build_square()
	plant_ground()

// ---- ground ---------------------------------------------------------------------

/// Levels the ground the town stands on and lays its roads. What grows further off stays.
/datum/adventure_town/proc/level()
	var/reach = plan.reach
	for(var/y in -reach to reach)
		for(var/x in -reach to reach)
			var/turf/T = state.at(x, y)
			if(!T)
				continue
			var/mark = plan.mark_at(x, y)
			if(mark || near_mark(x, y) || isclosedturf(T) || istype(T, /turf/open/water) || istype(T, /turf/open/lava) || isopenspace(T))
				T = state.clear_tile(T)
			switch(mark)
				if(TOWN_ROAD, TOWN_PATH)
					T.ChangeTurf(road)
				if(TOWN_SQUARE)
					T.ChangeTurf(paving, /turf/open/floor/dirt)
			// A tree's crown hangs over the tiles behind and beside it.
			var/obj/structure/plant/tree/tree = locate() in T
			if(tree && !crown_fits(x, y))
				qdel(tree)
		CHECK_TICK

/datum/adventure_town/proc/near_mark(x, y)
	for(var/dy in -1 to 1)
		for(var/dx in -1 to 1)
			if(plan.mark_at(x + dx, y + dy))
				return TRUE
	return FALSE

/// TRUE when a tree at x, y covers nothing of the town.
/datum/adventure_town/proc/crown_fits(x, y)
	for(var/dy in -1 to 3)
		for(var/dx in -1 to 1)
			if(plan.mark_at(x + dx, y + dy))
				return FALSE
	return TRUE

/// Fills the ground nothing uses: a few flowers and bushes near the houses, trees and wild
/// growth more and more the further out.
/datum/adventure_town/proc/plant_ground()
	var/reach = plan.reach
	for(var/y in -reach to reach)
		for(var/x in -reach to reach)
			if(plan.mark_at(x, y))
				continue
			var/turf/T = state.at(x, y)
			if(!istype(T, /turf/open/floor/dirt/grass) || (locate(/obj/structure) in T))
				continue
			var/out = sqrt(x * x + y * y) / reach
			if(crown_fits(x, y) && dice.chance(out * out * 9))
				var/obj/structure/plant/tree/tree = new /obj/structure/plant/tree/pine(T)
				tree.set_growthstage(dice.between(3, 7))
				tree.update_appearance(UPDATE_ICON)
			else if(dice.chance(1 + out * 7))
				if(dice.chance(65) || !length(SSplants.surface_plants))
					new /obj/structure/plant/decor/flower(T)
				else
					var/path = dice.choose(SSplants.surface_plants)
					var/obj/structure/plant/wild = new path(T)
					wild.lifespan = INFINITY
					wild.growthstage = dice.between(1, wild.growthstages)
					wild.update_appearance(UPDATE_ICON)
		CHECK_TICK

// ---- putting things down ----------------------------------------------------------

/// Makes path at a, b of lot, looking the way side is.
/datum/adventure_town/proc/put(datum/town_lot/lot, path, a, b, side)
	return state.put(path, lot.x_of(a, b), lot.y_of(a, b), side && lot.way(side))

/// Tables stand from a, b on, each looking for its neighbours to join up with.
/datum/adventure_town/proc/put_tables(datum/town_lot/lot, a1, b1, a2 = a1, b2 = b1)
	for(var/b in b1 to b2)
		for(var/a in a1 to a2)
			put(lot, table, a, b)

/// A seat, noted as name for whoever sits there.
/datum/adventure_town/proc/put_seat(datum/town_lot/lot, name, a, b, side, path = chair)
	. = put(lot, path, a, b, side)
	plan.note_in(lot, name, a, b, side)

/// A torch on the wall that lies on side of a, b.
/datum/adventure_town/proc/put_torch(datum/town_lot/lot, a, b, side)
	var/turf/T = state.at(lot.x_of(a, b), lot.y_of(a, b))
	return new /obj/structure/sconce/lit(T, turn(lot.way(side), 180))

/// A bed, noted for whoever sleeps there.
/datum/adventure_town/proc/put_bed(datum/town_lot/lot, name, a, b)
	. = put(lot, /obj/structure/bed, a, b)
	plan.note_in(lot, name, a, b)

/// A sign that says what goes on behind it.
/datum/adventure_town/proc/put_sign(datum/town_lot/lot, a, b, text, picture)
	return write_sign(put(lot, /obj/structure/sign, a, b), text, picture)

/datum/adventure_town/proc/write_sign(obj/structure/sign/sign, text, picture)
	sign.apply_material(wall == /turf/closed/wall/stone ? /datum/material/stone : /datum/material/wood/pine/treated)
	sign.anchored = TRUE
	sign.add_decal_1 = picture
	sign.add_decal_1 = picture
	sign.write(text, picture, null, sign.text_color)
	return sign

/// Water to drink, quench and cook with.
/datum/adventure_town/proc/put_barrel(datum/town_lot/lot, a, b, reagent = /datum/reagent/water)
	var/obj/structure/barrel/barrel = put(lot, /obj/structure/barrel, a, b)
	barrel.reagents.add_reagent(reagent, barrel.reagents.maximum_volume)
	barrel.update_appearance()
	return barrel

/datum/adventure_town/proc/put_stack(datum/town_lot/lot, path, a, b, amount, material)
	var/obj/item/stack/stack = put(lot, path, a, b)
	if(material)
		stack.apply_material(material)
	stack.amount = min(amount, stack.max_amount)
	stack.update_appearance()
	return stack

/// Walls round w by d from a, b, a floor inside and a door at each of doors.
/datum/adventure_town/proc/put_room(datum/town_lot/lot, a1, b1, w, d, list/doors)
	for(var/b in b1 to b1 + d - 1)
		for(var/a in a1 to a1 + w - 1)
			var/turf/T = state.at(lot.x_of(a, b), lot.y_of(a, b))
			if(isclosedturf(T))
				continue // a wall two rooms share
			var/is_door = FALSE
			for(var/list/spot as anything in doors)
				is_door ||= spot[1] == a && spot[2] == b
			// The floor runs under the walls, so a broken wall leaves floor and not a hole.
			T = T.ChangeTurf(floor, /turf/open/floor/dirt)
			if(is_door)
				put_door(T)
			else if(a == a1 || b == b1 || a == a1 + w - 1 || b == b1 + d - 1)
				T.PlaceOnTop(wall)

/datum/adventure_town/proc/put_door(turf/T)
	if(locate(/obj/structure/mineral_door) in T)
		return // a door two rooms share
	var/obj/structure/mineral_door/material/door = new(T)
	door.apply_material(door_materials)

/// A fence round lot from b1 back, open or gated at its door.
/datum/adventure_town/proc/put_fence(datum/town_lot/lot, w, d, gated)
	for(var/b in 0 to d - 1)
		for(var/a in 0 to w - 1)
			if(a && b && a < w - 1 && b < d - 1)
				continue
			if(!b && a == lot.door)
				if(gated)
					put(lot, gate, a, b, "out")
				continue
			put(lot, fence, a, b)

// ---- the square and the gate --------------------------------------------------------

/datum/adventure_town/proc/build_square()
	var/obj/structure/well/well = state.put(/obj/structure/well, 0, 0)
	new /obj/item/reagent_containers/glass/bucket(well)
	well.update_appearance()
	// Stone round the well, where a dirt square would be all mud.
	for(var/dy in -1 to 1)
		for(var/dx in -1 to 1)
			var/turf/T = state.at(dx, dy)
			T.ChangeTurf(/turf/open/floor/rock, /turf/open/floor/dirt)
	plan.note("well", 0, -1, NORTH)
	plan.note("speaker", dice.choose(list(-2, 2)), 0, SOUTH)
	for(var/i in 1 to length(plan.stalls))
		var/list/stall = plan.stalls[i]
		for(var/along in -1 to 1)
			var/x = stall[1] + (stall[4] ? along : 0)
			var/y = stall[2] + (stall[4] ? 0 : along)
			state.put(table, x, y)
			plan.note("stall [i]", x, y, stall[3])
	for(var/list/seat as anything in plan.spots["bench"])
		state.put(chair, seat[1], seat[2], seat[3])
	// What the guards walk: from the gate past one side of the well to the hall and back past
	// the other.
	var/list/gate_spots = plan.spots["gate"]
	var/list/hall_spots = plan.spots["hall door"]
	if(length(gate_spots) && length(hall_spots))
		var/across_x = (plan.entry & (NORTH|SOUTH)) ? 3 : 0
		var/across_y = across_x ? 0 : 3
		plan.spots["round"] = list(gate_spots[1], list(across_x, across_y, plan.entry), hall_spots[1], list(-across_x, -across_y, turn(plan.entry, 180)))
	// A lamp in each quarter of the square, by the road.
	for(var/list/corner in list(list(2, plan.square_y), list(-2, -plan.square_y), list(plan.square_x, -2), list(-plan.square_x, 2)))
		put_lamp(corner[1], corner[2])

/// A post with a lantern on it.
/datum/adventure_town/proc/put_lamp(x, y)
	var/turf/T = state.at(x, y)
	if(!isopenturf(T) || T.is_blocked_turf(storey = 0) || (locate(/obj/structure) in T))
		return
	var/obj/structure/fence/post = new fence(T)
	post.name = "lamp post"
	post.desc = "A post with a lantern on it."
	new /obj/item/flashlight/fueled/lantern/lit(post)
	post.update_appearance()
	return post

/// The way in: a post and a stretch of fence either side of the road, lit at night.
/datum/adventure_town/proc/build_gate()
	var/step_x = plan.entry == EAST ? 1 : (plan.entry == WEST ? -1 : 0)
	var/step_y = plan.entry == NORTH ? 1 : (plan.entry == SOUTH ? -1 : 0)
	var/far = plan.reach - 2
	for(var/side in list(-1, 1))
		for(var/i in 2 to dice.between(5, 7))
			var/across = plan.entry_bend + side * i
			var/x = step_x * far + step_y * across
			var/y = step_y * far + step_x * across
			if(plan.mark_at(x, y))
				break
			plan.set_mark(x, y, TOWN_LOT)
			var/turf/T = state.clear_tile(state.at(x, y))
			if(i > 3)
				new fence(T)
				continue
			T.ChangeTurf(floor, /turf/open/floor/dirt)
			T.PlaceOnTop(wall)
			if(i == 2) // its torch hangs on the side people come in from
				var/turf/before = state.clear_tile(state.at(x - step_x, y - step_y))
				if(isopenturf(before))
					new /obj/structure/sconce/lit(before, turn(plan.entry, 180))
		// The guards stand just inside, at the edge of the road.
		var/across = plan.entry_bend + side
		plan.note("gate", step_x * (far - 1) + step_y * across, step_y * (far - 1) + step_x * across, plan.entry)
	plan.note("arrival", step_x * (plan.reach + 3) + step_y * plan.entry_bend, step_y * (plan.reach + 3) + step_x * plan.entry_bend, turn(plan.entry, 180))
	for(var/more in 1 to 5)
		for(var/across in plan.entry_bend - 1 to plan.entry_bend + 1)
			var/turf/T = state.at(step_x * (plan.reach + more) + step_y * across, step_y * (plan.reach + more) + step_x * across)
			if(T)
				state.clear_tile(T).ChangeTurf(road)

// ---- buildings ----------------------------------------------------------------------

/// The hall: one long table with seats down both sides and the leader's place at its head.
/datum/adventure_town/proc/build_hall(datum/town_lot/lot)
	put_room(lot, 0, 0, lot.w, lot.d, list(list(lot.door, 0)))
	var/back = lot.d - 2
	if(lot.w < lot.d)
		// The table runs from the door to the far wall.
		var/mid = lot.door
		put_tables(lot, mid, 3, mid, back - 1)
		put_seat(lot, "head", mid, back, "out", /obj/structure/chair/stone/throne)
		for(var/b in 3 to back - 1)
			put_seat(lot, "hall seat", mid - 1, b, "more")
			put_seat(lot, "hall seat", mid + 1, b, "less")
		for(var/b in list(3, back - 1))
			put_torch(lot, 1, b, "less")
			put_torch(lot, lot.w - 2, b, "more")
	else
		// The table runs across the room.
		put_tables(lot, 3, 4, lot.w - 3, 4)
		put_seat(lot, "head", 2, 4, "more", /obj/structure/chair/stone/throne)
		for(var/a in 3 to lot.w - 3)
			put_seat(lot, "hall seat", a, 5, "out")
			put_seat(lot, "hall seat", a, 3, "in")
		for(var/a in list(3, lot.w - 4))
			put_torch(lot, a, back, "in")
			put_torch(lot, a, 1, "out")
	put_barrel(lot, 1, back, /datum/reagent/consumable/ethanol/beer)
	var/obj/structure/barrel/milk = put_barrel(lot, lot.w - 2, back, /datum/reagent/consumable/milk)
	milk.reagents.remove_all(200)
	plan.note_in(lot, "milk", lot.w - 2, back - 1, "in")
	put_sign(lot, lot.door + 2, -1, "[state.place["name"]]: the [state.role_name("leader")]'s hall", "circle")
	// A guard's place beside the door, and the one the other guard turns round at.
	plan.note_in(lot, "hall door", lot.door - 1, -1)
	plan.note_in(lot, "hall door", lot.door + 1, -1)
	plan.note_in(lot, "hall front", lot.door, -2, "in")
	for(var/list/seat as anything in plan.spots["hall seat"])
		if(dice.chance(40))
			var/turf/T = get_step(state.at(seat[1], seat[2]), seat[3])
			var/path = dice.choose(list(/obj/item/growable/carrot, /obj/item/food/sausage, /obj/item/reagent_containers/glass/cup/wooden, /obj/item/growable/turnip))
			new path(T)

/// The tavern: a bar with barrels behind it, tables, a corner for whoever plays, and beds for
/// guests in a room of their own.
/datum/adventure_town/proc/build_tavern(datum/town_lot/lot)
	var/wing = lot.w > 10
	var/bar = lot.d - 3
	put_room(lot, 0, 0, 10, lot.d, list(list(lot.door, 0), wing ? list(9, 3) : list(-1, -1)))
	if(wing)
		put_room(lot, 9, 0, lot.w - 9, lot.d, list(list(9, 3)))
		for(var/b in 1 to lot.d - 2 step 2)
			put_bed(lot, "guest bed", lot.w - 2, b)
		put_tables(lot, 10, lot.d - 2)
		plan.note_in(lot, "guest table", 10, lot.d - 3, "in")
		put_torch(lot, 11, lot.d - 2, "in")
	// Behind the bar.
	put_tables(lot, 1, bar, 6, bar)
	put_barrel(lot, 1, bar + 1, /datum/reagent/consumable/ethanol/beer)
	put_barrel(lot, 2, bar + 1, /datum/reagent/consumable/ethanol/beer)
	put_barrel(lot, 8, bar + 1)
	plan.note_in(lot, "barrel", 8, bar, "in")
	plan.note_in(lot, "bar", 4, bar + 1)
	plan.note_in(lot, "tap", 3, bar + 1, "less")
	for(var/a in 3 to 5)
		plan.note_in(lot, "bar front", a, bar - 1, "in")
	plan.note_in(lot, "dance", 4, 3, "out")
	plan.note_in(lot, "dance", 8, 3, "less")
	for(var/i in 0 to 8)
		var/obj/item/reagent_containers/glass/cup/cup = put(lot, dice.chance(70) ? /obj/item/reagent_containers/glass/cup/wooden : /obj/item/reagent_containers/glass/cup/metal, 3 + i % 3, bar)
		if(i < 3)
			cup.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer, 15)
	for(var/a in list(1, 2, 6))
		put_seat(lot, "tavern seat", a, bar - 1, "in")
	// Three tables, and the player's corner where a fourth would be.
	var/list/corners = dice.mixed(list(list(2, 2), list(6, 2), list(2, 4), list(6, 4)))
	if(bar <= 5)
		corners = dice.mixed(list(list(2, 2), list(6, 2)))
	for(var/i in 1 to length(corners))
		var/a = corners[i][1]
		var/b = corners[i][2]
		if(i == length(corners))
			plan.note_in(lot, "stage", a, b, a < 4 ? "more" : "less")
			continue
		put_tables(lot, a, b)
		put_seat(lot, "tavern seat", a - 1, b, "more")
		put_seat(lot, "tavern seat", a + 1, b, "less")
	put_torch(lot, 1, 1, "out")
	put_torch(lot, 8, 1, "out")
	put_torch(lot, 5, bar + 1, "in")
	// Benches outside, backs to the wall.
	for(var/a in list(1, 7))
		put_seat(lot, "tavern bench", a, -1, "out")
	put_sign(lot, lot.door + 1, -1, dice.choose(list("The Dry Boot", "The Second Barrel", "The Old Well", "The Lame Goat", "The Warm Corner", "The Last Lantern", "The Bent Nail")), "mug")

/// The smithy: a roof on three walls, its front open to the street.
/datum/adventure_town/proc/build_smithy(datum/town_lot/lot)
	for(var/b in 0 to lot.d - 1)
		for(var/a in 0 to lot.w - 1)
			var/turf/T = state.at(lot.x_of(a, b), lot.y_of(a, b))
			T = T.ChangeTurf(/turf/open/floor/rock, /turf/open/floor/dirt)
			if(!a || a == lot.w - 1 || b == lot.d - 1)
				T.PlaceOnTop(wall)
	var/obj/structure/forge/forge = put(lot, /obj/structure/forge, 1, 4)
	forge.fuel = 200
	put_stack(lot, /obj/item/stack/sheet/planks, 2, 4, 40, /datum/material/wood/pine/treated)
	put(lot, /obj/structure/anvil, 3, 2)
	put_barrel(lot, 4, 4)
	put_tables(lot, 6, 3, 6, 4)
	for(var/i in 1 to 6)
		var/obj/item/ingot/ingot = put(lot, /obj/item/ingot, 6, 4)
		ingot.apply_material(dice.choose(list(/datum/material/iron, /datum/material/iron, /datum/material/copper)))
	put_tables(lot, 5, 0, 6, 0)
	plan.note_in(lot, "forge", 1, 3, "in")
	plan.note_in(lot, "forge fuel", 2, 3, "in")
	plan.note_in(lot, "anvil", 3, 3, "out")
	plan.note_in(lot, "quench", 4, 3, "in")
	plan.note_in(lot, "ingots", 5, 3, "more")
	plan.note_in(lot, "smith goods", 5, 1, "out")
	plan.note_in(lot, "smith table", 5, 0)
	plan.note_in(lot, "smith table", 6, 0)
	plan.note_in(lot, "customer", 5, -1, "in")
	put_torch(lot, 3, 4, "in")
	put_sign(lot, 0, -1, "Smith", "anvil")

/// The bakery: oven, a table to knead at, flour and water, and a table of bread by the door.
/datum/adventure_town/proc/build_bakery(datum/town_lot/lot)
	put_room(lot, 0, 0, lot.w, lot.d, list(list(lot.door, 0)))
	var/obj/structure/oven/oven = put(lot, /obj/structure/oven, 2, 4)
	oven.fuel = 200
	put_stack(lot, /obj/item/stack/sheet/planks, 1, 4, 40, /datum/material/wood/pine/treated)
	put_tables(lot, 4, 4, 5, 4)
	put(lot, /obj/item/reagent_containers/glass/baking_sheet, 4, 4)
	put(lot, /obj/item/reagent_containers/glass/cooking_pot, 5, 4)
	put_barrel(lot, 6, 4)
	for(var/i in 1 to 2)
		var/obj/item/reagent_containers/glass/sack/sack = put(lot, /obj/item/reagent_containers/glass/sack, 6, 3)
		sack.reagents.add_reagent(/datum/reagent/flour/barley, 80)
		sack.update_appearance()
	put_tables(lot, 5, 1, 6, 1)
	plan.note_in(lot, "oven", 2, 3, "in")
	plan.note_in(lot, "oven fuel", 1, 3, "in")
	plan.note_in(lot, "dough", 4, 3, "in")
	plan.note_in(lot, "flour", 5, 3, "more")
	plan.note_in(lot, "bakery water", 5, 3, "in")
	plan.note_in(lot, "bread", 4, 1, "more")
	plan.note_in(lot, "bread table", 5, 1)
	plan.note_in(lot, "bread table", 6, 1)
	plan.note_in(lot, "barrel", 6, 3, "in")
	put_torch(lot, 3, 4, "in")
	put_torch(lot, 1, 1, "out")
	put_sign(lot, lot.door + 1, -1, "Bread", "cauldron")

/// Where the guards sleep, close to the gate.
/datum/adventure_town/proc/build_guardhouse(datum/town_lot/lot)
	put_room(lot, 0, 0, lot.w, lot.d, list(list(lot.door, 0)))
	for(var/a in list(1, 3, 5))
		put_bed(lot, "guard bed", a, lot.d - 2)
	put_tables(lot, 5, 1)
	put_seat(lot, "guard seat", 4, 1, "more")
	put_seat(lot, "guard seat", 5, 2, "out")
	put_torch(lot, 2, lot.d - 2, "in")
	put_barrel(lot, 1, 1)
	plan.note_in(lot, "barrel", 1, 2, "out")
	put_sign(lot, lot.door + 1, -1, "Guards", "sword")

/// Somebody's home: beds along the back wall, a table, and often a small yard in front.
/datum/adventure_town/proc/build_house(datum/town_lot/lot)
	var/yard = findtext(lot.kind, "yard") ? (lot.d > 7 ? 3 : 2) : 0
	var/mayor = findtext(lot.kind, "mayor")
	var/number = 1 + length(plan.spots["home"])
	put_room(lot, 0, yard, lot.w, lot.d - yard, list(list(lot.door, yard)))
	var/back = lot.d - 2
	var/far = lot.door < lot.w / 2 ? lot.w - 2 : 1
	put_bed(lot, mayor ? "mayor bed" : "house bed", 1, back)
	if(!mayor)
		put_bed(lot, "house bed", lot.w - 2, back)
	put_tables(lot, far, yard + 1)
	put_seat(lot, "home seat", far == 1 ? 2 : far - 1, yard + 1, far == 1 ? "less" : "more")
	put_seat(lot, "home seat", far, yard + 2, "out")
	put_torch(lot, round(lot.w / 2), back, "in")
	plan.note_in(lot, "home", lot.door, yard + 1, "in")
	put(lot, /obj/item/reagent_containers/glass/cup/wooden, far, yard + 1)
	if(!yard)
		return
	for(var/b in 0 to yard - 1)
		for(var/a in 0 to lot.w - 1)
			var/on_edge = !b || !a || a == lot.w - 1
			if(a == lot.door)
				var/turf/T = state.at(lot.x_of(a, b), lot.y_of(a, b))
				T.ChangeTurf(road)
			else if(on_edge)
				put(lot, fence, a, b)
	// A bench by the door, and in the other corner something the household needs.
	var/near = far == 1 ? lot.door + 1 : lot.door - 1
	if(near > 0 && near < lot.w - 1)
		put_seat(lot, "porch", near, yard - 1, "out")
	switch((number + dice.between(0, 1)) % 3)
		if(0)
			for(var/i in 1 to dice.between(2, 4))
				put(lot, /obj/item/log, far, yard - 1)
		if(1)
			put_barrel(lot, far, yard - 1)
			plan.note_in(lot, "barrel", lot.door, yard - 1, far == 1 ? "less" : "more")
		if(2)
			put_crop(lot, dice.choose(list(/obj/structure/plant/garden/crop/turnip, /obj/structure/plant/garden/crop/carrot)), far, yard - 1)

/datum/adventure_town/proc/put_crop(datum/town_lot/lot, path, a, b)
	var/obj/structure/farm_plot/soil/plot = put(lot, /obj/structure/farm_plot/soil, a, b)
	var/obj/structure/plant/crop = new path(plot.loc)
	crop.growthstage = dice.between(1, crop.growthstages)
	plot.take_plant(crop)
	return plot

/// The garden: a few patches, each its own crop, with room to walk between.
/datum/adventure_town/proc/build_garden(datum/town_lot/lot)
	put_fence(lot, lot.w, lot.d, FALSE)
	var/list/crops = dice.mixed(list(/obj/structure/plant/garden/crop/barley, /obj/structure/plant/garden/crop/turnip, /obj/structure/plant/garden/crop/carrot, /obj/structure/plant/garden/crop/cotton))
	var/list/taken = list()
	for(var/patch in 1 to 3)
		var/a = dice.between(1, lot.w - 2)
		var/b = dice.between(2, lot.d - 2)
		for(var/i in 1 to dice.between(3, 4))
			if(a > 0 && a < lot.w - 1 && b > 1 && b < lot.d - 1 && !taken["[a],[b]"])
				taken["[a],[b]"] = TRUE
				put_crop(lot, crops[patch], a, b)
			// The next one touches this one, whichever way the ground was good.
			if(dice.chance(50))
				a += dice.choose(list(-1, 1))
			else
				b += dice.choose(list(-1, 1))
	put_barrel(lot, lot.door > 3 ? 1 : lot.w - 2, 1)
	plan.note_in(lot, "barrel", lot.door > 3 ? 2 : lot.w - 3, 1, lot.door > 3 ? "less" : "more")
	plan.note_in(lot, "garden", lot.door, 1, "in")
	var/path = dice.choose(list(/obj/item/growable/seeds/barley, /obj/item/growable/seeds/turnip, /obj/item/growable/seeds/carrot))
	put(lot, path, lot.door > 3 ? 2 : lot.w - 3, 1)

/// The animals, behind a gate that shuts.
/datum/adventure_town/proc/build_pen(datum/town_lot/lot)
	put_fence(lot, lot.w, lot.d, TRUE)
	put_barrel(lot, 1, lot.d - 2)
	plan.note_in(lot, "barrel", 1, lot.d - 3, "in")
	plan.note_in(lot, "pen", lot.door, 1, "in")
	plan.note_in(lot, "pen gate", lot.door, -1, "in")
	for(var/i in 1 to 3)
		put(lot, /obj/item/growable/barley, lot.w - 2, lot.d - 2)
	plan.note_in(lot, "feed", lot.w - 2, lot.d - 3, "in")
	var/list/animals = list(/mob/living/simple_animal/goat, /mob/living/simple_animal/goat/f, /mob/living/simple_animal/goat/f, /mob/living/simple_animal/chicken, /mob/living/simple_animal/chicken, /mob/living/simple_animal/chicken)
	for(var/path in animals)
		var/mob/living/simple_animal/animal = put(lot, path, dice.between(2, lot.w - 3), dice.between(2, lot.d - 3))
		animal.tame = TRUE // somebody's own, so it is saved with the place

/// The wood yard: trunks at the back, a clear spot to split them on, planks in a stack.
/datum/adventure_town/proc/build_yard(datum/town_lot/lot)
	for(var/b in 0 to lot.d - 1)
		for(var/a in 0 to lot.w - 1)
			if(dice.chance(b && a && a < lot.w - 1 && b < lot.d - 1 ? 85 : 35))
				var/turf/T = state.at(lot.x_of(a, b), lot.y_of(a, b))
				T.ChangeTurf(/turf/open/floor/dirt)
	for(var/a in 1 to 3)
		put(lot, /obj/item/log/large, a, lot.d - 2)
	for(var/i in 1 to 4)
		put(lot, /obj/item/log, 1, 1)
	put_stack(lot, /obj/item/stack/sheet/planks, 5, 3, 30, /datum/material/wood/pine/treated)
	plan.note_in(lot, "trunks", 2, lot.d - 3, "in")
	plan.note_in(lot, "chopping", 3, 1)
	plan.note_in(lot, "logs", 2, 1, "less")
	plan.note_in(lot, "planks", 5, 2, "in")
	put_sign(lot, lot.w - 1, 0, "Wood", "axe")
