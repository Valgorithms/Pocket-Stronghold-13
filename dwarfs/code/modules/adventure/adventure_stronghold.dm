// What towers and goblin fortresses are planned and built with (Adventure Mode): walls round
// uneven ground, rooms, and roofs over them.
//
// Everything here is counted deep into the place and to the side of the way in, as in caves
// (adventure_ground.dm), so that the same rooms can lie any way round.

/datum/place_plan/stronghold
	/// "x,y" of every square that lies under a roof.
	var/list/indoors = list()

// ---- drawing -------------------------------------------------------------------------

/datum/place_plan/stronghold/proc/look(deep, side)
	return mark_at(x_of(deep, side), y_of(deep, side))

/datum/place_plan/stronghold/proc/mark(deep, side, mark)
	set_mark(x_of(deep, side), y_of(deep, side), mark)

/// The direction "in", "out", "more" (to the side that is counted up) or "less" is in.
/datum/place_plan/stronghold/proc/way(name)
	switch(name)
		if("in")
			return turn(entry, 180)
		if("out")
			return entry
	var/more = entry & (NORTH|EAST) ? (entry == NORTH ? EAST : NORTH) : (entry == SOUTH ? WEST : SOUTH)
	return name == "more" ? more : turn(more, 180)

/// The way to the side hand counts to: 1 up, -1 down.
/datum/place_plan/stronghold/proc/way_to(hand)
	return way(hand > 0 ? "more" : "less")

/// note(), counted deep and to the side.
/datum/place_plan/stronghold/proc/note_in(name, deep, side, direction = entry, act)
	note(name, x_of(deep, side), y_of(deep, side), direction, act)
	if(look(deep, side) == SITE_FLOOR)
		mark(deep, side, SITE_HELD)

/// A walled room from one corner to the other, under a roof. What was there before goes.
/datum/place_plan/stronghold/proc/draw_room(deep1, side1, deep2, side2)
	for(var/deep in min(deep1, deep2) to max(deep1, deep2))
		for(var/side in min(side1, side2) to max(side1, side2))
			var/edge = deep == deep1 || deep == deep2 || side == side1 || side == side2
			mark(deep, side, edge ? SITE_WALL : SITE_FLOOR)
			indoors["[x_of(deep, side)],[y_of(deep, side)]"] = TRUE

/// An opening in a wall. Nothing is put in it, or right before and behind it.
/datum/place_plan/stronghold/proc/draw_doorway(deep, side)
	mark(deep, side, SITE_HELD)
	for(var/list/step in list(list(0, 1), list(0, -1), list(1, 0), list(-1, 0)))
		if(look(deep + step[1], side + step[2]) == SITE_FLOOR)
			mark(deep + step[1], side + step[2], SITE_HELD)

/// Closes the roof over every room drawn so far.
/datum/place_plan/stronghold/proc/roof_over()
	roof = list()
	for(var/y in -reach to reach)
		var/list/row = list()
		for(var/x in -reach to reach)
			if(!indoors["[x],[y]"])
				continue
			if(length(row) && row[length(row)] == x - 1)
				row[length(row)] = x
			else
				row += list(x, x)
		if(length(row))
			roof["[y]"] = row

/// Squares of mark from one corner to the other, as list(x, y).
/datum/place_plan/stronghold/proc/squares(deep1, side1, deep2, side2, mark = SITE_FLOOR)
	. = list()
	for(var/deep in min(deep1, deep2) to max(deep1, deep2))
		for(var/side in min(side1, side2) to max(side1, side2))
			if(look(deep, side) == mark)
				. += list(list(x_of(deep, side), y_of(deep, side)))

// ---- building ------------------------------------------------------------------------

/datum/place_builder/stronghold
	var/datum/place_plan/stronghold/hold

/datum/place_builder/stronghold/New(datum/adventure_state/_state, datum/place_plan/stronghold/_plan)
	. = ..()
	hold = _plan

/// Raises every wall drawn.
/datum/place_builder/stronghold/proc/raise_walls()
	for(var/y in -plan.reach to plan.reach)
		for(var/x in -plan.reach to plan.reach)
			if(plan.mark_at(x, y) != SITE_WALL)
				continue
			// The floor runs under the walls, so a broken wall leaves floor and not a hole.
			var/turf/T = state.at(x, y)
			T = T.ChangeTurf(/turf/open/floor/rock, /turf/open/floor/dirt)
			T.PlaceOnTop(/turf/closed/wall/stone)
		CHECK_TICK

/// Makes path at deep, side. What stands in the way takes its square.
/datum/place_builder/stronghold/proc/put(path, deep, side, direction)
	var/atom/movable/thing = state.put(path, hold.x_of(deep, side), hold.y_of(deep, side), direction)
	if(thing.density)
		hold.mark(deep, side, SITE_BLOCKED)
	return thing

/// drop(), counted deep and to the side.
/datum/place_builder/stronghold/proc/drop_in(path, deep, side, angle = 0, spread = 8)
	return drop(path, hold.x_of(deep, side), hold.y_of(deep, side), angle, spread)

/// A torch on the wall that lies that way from deep, side. Nobody lights them any more where
/// the party cleared the place.
/datum/place_builder/stronghold/proc/put_torch(deep, side, direction)
	var/path = state.place["emptied"] ? /obj/structure/sconce : /obj/structure/sconce/lit
	return new path(state.at(hold.x_of(deep, side), hold.y_of(deep, side)), turn(direction, 180))

/datum/place_builder/stronghold/proc/put_candle(deep, side, spread = 6)
	var/obj/item/flashlight/fueled/candle/candle = drop_in(/obj/item/flashlight/fueled/candle, deep, side, 0, spread)
	if(!state.place["emptied"])
		candle.toggle_on(null, TRUE)
	return candle

/// Something lifeless on a free square of squares. Returns the square, or null.
/datum/place_builder/stronghold/proc/strew(path, list/squares, angle = 0)
	for(var/list/square as anything in dice.mixed(squares))
		if(storey_locate_at(/obj, state.at(square[1], square[2])))
			continue
		drop(path, square[1], square[2], angle)
		return square

/obj/structure/adventure
	icon = 'dwarfs/icons/structures/strongholds.dmi'
	anchored = TRUE
	density = TRUE
	max_integrity = 200

/// What goblins do with the heads of those who came before.
/obj/structure/adventure/skull_stake
	name = "skull on a stake"
	desc = "A warning, and an old one: the bone has gone grey."
	icon_state = "skull_stake"
	density = FALSE
	max_integrity = 40
