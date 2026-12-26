// What every place of Adventure Mode is planned and built with.
//
// A place is planned on squared paper first (/datum/place_plan): only numbers, counted from
// the middle of the place, all rolled on the place's own dice. Then a /datum/place_builder
// makes turfs and things of it. What the people and creatures of the place need to know
// afterwards is noted in the plan as spots, and the plan is saved with the place:
// - "reach": half the width of the paper. "entry": the direction the party comes from.
// - "spots": name = list of list(x, y, direction to face, and what somebody does there).
// - "roof": the squares that lie under rock, y = list(first x, last x, ...).
//
// Caves, lairs and camps are drawn with blob() and tunnel(), counted deep into the place
// and to the side, so that the same drawing can lie any way round. Whatever stands in the
// way goes where fits() says nobody is cut off by it.

/// Light that comes down from outside where a cave opens.
#define DAYLIGHT_COLOUR "#dfe8f5"

/datum/place_plan
	var/datum/adventure_dice/dice
	/// Half the width of the paper.
	var/reach
	/// What each square of the paper is taken by, row by row.
	var/list/marks
	/// The side the party comes in from.
	var/entry
	/// name = list(list(x, y, direction)).
	var/list/spots = list()
	/// "y" = list(first x, last x, ...) of the squares under a roof of rock.
	var/list/roof

/datum/place_plan/New(datum/adventure_dice/_dice, _reach)
	dice = _dice
	reach = _reach
	marks = new /list((reach * 2 + 1) ** 2)
	entry = dice.choose(GLOB.cardinals)

/datum/place_plan/proc/mark_at(x, y)
	if(abs(x) > reach || abs(y) > reach)
		return null
	return marks[(y + reach) * (reach * 2 + 1) + x + reach + 1]

/datum/place_plan/proc/set_mark(x, y, mark)
	if(abs(x) <= reach && abs(y) <= reach)
		marks[(y + reach) * (reach * 2 + 1) + x + reach + 1] = mark

/// Marks x, y unless something is there already.
/datum/place_plan/proc/draw(x, y, mark)
	if(!mark_at(x, y))
		set_mark(x, y, mark)

/// Remembers that name happens at x, y. act: what whoever waits there does meanwhile
/// (adventure_foes.dm).
/datum/place_plan/proc/note(name, x, y, direction = SOUTH, act)
	if(!spots[name])
		spots[name] = list()
	spots[name] += list(act ? list(x, y, direction, act) : list(x, y, direction))

/// The plan as it is saved.
/datum/place_plan/proc/kept()
	. = list("reach" = reach, "entry" = entry, "spots" = spots)
	if(length(roof))
		.["roof"] = roof

// ---- the way it lies -----------------------------------------------------------------

/// Where deep, side lies: so far in from the middle, away from the way in, and to one side.
/datum/place_plan/proc/x_of(deep, side)
	switch(entry)
		if(NORTH)
			return side
		if(SOUTH)
			return -side
		if(EAST)
			return -deep
	return deep

/datum/place_plan/proc/y_of(deep, side)
	switch(entry)
		if(NORTH)
			return -deep
		if(SOUTH)
			return deep
		if(EAST)
			return side
	return -side

/// How deep in x, y lies.
/datum/place_plan/proc/deep_of(x, y)
	switch(entry)
		if(NORTH)
			return -y
		if(SOUTH)
			return y
		if(EAST)
			return -x
	return x

/// The way somebody at x, y looks to see x2, y2.
/datum/place_plan/proc/toward(x, y, x2, y2)
	if(abs(x2 - x) > abs(y2 - y))
		return x2 > x ? EAST : WEST
	return y2 > y ? NORTH : SOUTH

// ---- drawing -------------------------------------------------------------------------

/// Draws a patch with an uneven edge, r from the middle at most.
/datum/place_plan/proc/blob(middle_x, middle_y, r, mark, rough = 0.3)
	var/list/edge = list()
	for(var/i in 1 to 10)
		edge += r * (1 - dice.unit() * rough)
	edge += edge[1]
	for(var/y in round(middle_y - r) to round(middle_y + r) + 1)
		for(var/x in round(middle_x - r) to round(middle_x + r) + 1)
			var/dx = x - middle_x
			var/dy = y - middle_y
			var/out = sqrt(dx * dx + dy * dy)
			if(out > 0.5)
				var/at = SIMPLIFY_DEGREES(arctan(dx, dy)) / 36
				var/n = min(round(at), 9)
				if(out > edge[n + 1] + (edge[n + 2] - edge[n + 1]) * (at - n))
					continue
			set_mark(x, y, mark)

/// Draws a winding way from x, y to x2, y2, wide squares across. Every step is to a
/// neighbouring square, so it can be walked from end to end.
/datum/place_plan/proc/tunnel(x, y, x2, y2, mark, wide = 2, winding = 25)
	x = round(x, 1)
	y = round(y, 1)
	x2 = round(x2, 1)
	y2 = round(y2, 1)
	for(var/step in 1 to (abs(x2 - x) + abs(y2 - y)) * 4 + 1)
		for(var/dy in 0 to wide - 1)
			for(var/dx in 0 to wide - 1)
				// A broad one has no corners.
				if(wide > 3 && (dx == 0 || dx == wide - 1) && (dy == 0 || dy == wide - 1))
					continue
				set_mark(x + dx - round((wide - 1) / 2), y + dy - round((wide - 1) / 2), mark)
		var/far_x = x2 - x
		var/far_y = y2 - y
		if(!far_x && !far_y)
			return
		if(dice.chance(winding) && max(abs(far_x), abs(far_y)) > 3)
			if(abs(far_x) > abs(far_y))
				y += dice.choose(list(-1, 1))
			else
				x += dice.choose(list(-1, 1))
		else if(dice.chance(100 * abs(far_x) / (abs(far_x) + abs(far_y))))
			x += SIGN(far_x)
		else
			y += SIGN(far_y)

/// Closes rock round everything dug so far, two squares thick, with humps here and there.
/datum/place_plan/proc/wrap()
	var/list/rock = list()
	var/list/edge = list()
	for(var/y in -reach to reach)
		for(var/x in -reach to reach)
			if(mark_at(x, y))
				continue
			var/near = 9
			for(var/dy in -3 to 3)
				for(var/dx in -3 to 3)
					if(mark_at(x + dx, y + dy) == SITE_FLOOR)
						near = min(near, max(abs(dx), abs(dy)))
			if(near < 3)
				rock += list(list(x, y))
			else if(near == 3)
				edge["[x],[y]"] = list(x, y)
		CHECK_TICK
	for(var/key in edge)
		if(!dice.chance(18))
			continue
		var/list/square = edge[key]
		for(var/dy in -1 to 1)
			for(var/dx in -1 to 1)
				var/list/next = edge["[square[1] + dx],[square[2] + dy]"]
				if(next)
					rock += list(next)
	for(var/list/square as anything in rock)
		set_mark(square[1], square[2], SITE_ROCK)
	fill_pockets()

/// Grass shut in on all sides by the rock is rock as well.
/datum/place_plan/proc/fill_pockets()
	var/list/outside = list()
	var/list/queue = list()
	for(var/i in -reach to reach)
		queue += list(list(i, -reach), list(i, reach), list(-reach, i), list(reach, i))
	var/index = 1
	while(index <= length(queue))
		var/list/here = queue[index++]
		var/x = here[1]
		var/y = here[2]
		if(max(abs(x), abs(y)) > reach || mark_at(x, y) || outside["[x],[y]"])
			continue
		outside["[x],[y]"] = TRUE
		queue += list(list(x + 1, y), list(x - 1, y), list(x, y + 1), list(x, y - 1))
	for(var/y in -reach to reach)
		for(var/x in -reach to reach)
			if(!mark_at(x, y) && !outside["[x],[y]"])
				set_mark(x, y, SITE_ROCK)

/// Everything dug and the rock next to it lies in the dark, but for what is less than
/// mouth deep: the daylight reaches in there.
/datum/place_plan/proc/cover(mouth)
	roof = list()
	for(var/y in -reach to reach)
		var/list/row = list()
		for(var/x in -reach to reach)
			if(deep_of(x, y) < mouth || !inside(x, y))
				continue
			if(length(row) && row[length(row)] == x - 1)
				row[length(row)] = x
			else
				row += list(x, x)
		if(length(row))
			roof["[y]"] = row

/// TRUE for a square that was dug, or the rock next to one.
/datum/place_plan/proc/inside(x, y)
	var/mark = mark_at(x, y)
	if(mark && mark != SITE_ROCK)
		return mark != SITE_GROUND
	if(!mark)
		return FALSE
	for(var/dy in -1 to 1)
		for(var/dx in -1 to 1)
			var/other = mark_at(x + dx, y + dy)
			if(other && other != SITE_ROCK && other != SITE_GROUND)
				return TRUE
	return FALSE

/// How far x, y is from the nearest mark, or from anything drawn at all: 4 when it is no nearer.
/datum/place_plan/proc/far_from(x, y, mark)
	for(var/r in 0 to 3)
		for(var/dy in -r to r)
			for(var/dx in -r to r)
				if(max(abs(dx), abs(dy)) != r)
					continue
				var/there = mark_at(x + dx, y + dy)
				if(mark ? there == mark : there)
					return r
	return 4

// ---- where things fit ----------------------------------------------------------------

/// TRUE when somebody can walk over x, y.
/datum/place_plan/proc/open(x, y)
	return mark_at(x, y) in list(SITE_FLOOR, SITE_GROUND, SITE_HELD)

/// TRUE when something in the way at x, y cuts nobody off: what is open round it hangs
/// together without it, and nobody needs the square.
/datum/place_plan/proc/fits(x, y)
	if(mark_at(x, y) != SITE_FLOOR)
		return FALSE
	var/static/list/ring = list(list(0, 1), list(1, 1), list(1, 0), list(1, -1), list(0, -1), list(-1, -1), list(-1, 0), list(-1, 1))
	var/list/free = list()
	for(var/list/step as anything in ring)
		free += open(x + step[1], y + step[2]) ? 1 : 0
	var/ways = 0
	for(var/i in 1 to 8)
		if(free[i] || !free[i % 8 + 1])
			continue
		// A stretch of open ground begins at i + 1. It counts when it touches x, y.
		var/at = i % 8 + 1
		while(free[at])
			if(at % 2)
				ways++
				break
			at = at % 8 + 1
	return ways <= 1

/// Open floor within r of x, y that nothing needs, in no order. deep: no nearer the way in.
/datum/place_plan/proc/floor_near(x, y, r, least = 0, deep = -INFINITY)
	. = list()
	for(var/there_y in round(y - r) to round(y + r) + 1)
		for(var/there_x in round(x - r) to round(x + r) + 1)
			if(mark_at(there_x, there_y) != SITE_FLOOR || deep_of(there_x, there_y) < deep)
				continue
			var/out = sqrt((there_x - x) ** 2 + (there_y - y) ** 2)
			if(out <= r && out >= least)
				. += list(list(there_x, there_y))

/// The sides of x, y that rock or a wall stands on.
/datum/place_plan/proc/rock_beside(x, y)
	. = list()
	for(var/direction in GLOB.cardinals)
		var/dx = direction == EAST ? 1 : (direction == WEST ? -1 : 0)
		var/dy = direction == NORTH ? 1 : (direction == SOUTH ? -1 : 0)
		if(mark_at(x + dx, y + dy) in list(SITE_ROCK, SITE_WALL))
			. += direction

/// Takes one of squares for something: list(x, y), or null. solid: it stands in the way.
/// by_wall: only squares along the rock, or with FALSE only those away from it.
/datum/place_plan/proc/take(list/squares, solid = FALSE, by_wall = null)
	for(var/list/square as anything in dice.mixed(squares))
		var/x = square[1]
		var/y = square[2]
		if(mark_at(x, y) != SITE_FLOOR || (solid && !fits(x, y)))
			continue
		if(!isnull(by_wall) && by_wall != !!length(rock_beside(x, y)))
			continue
		set_mark(x, y, solid ? SITE_BLOCKED : SITE_HELD)
		return square

// ---- building ------------------------------------------------------------------------

/datum/place_builder
	var/datum/adventure_state/state
	var/datum/place_plan/plan
	var/datum/adventure_dice/dice

/datum/place_builder/New(datum/adventure_state/_state, datum/place_plan/_plan)
	state = _state
	plan = _plan
	dice = plan.dice

/datum/place_builder/proc/near_mark(x, y)
	for(var/dy in -1 to 1)
		for(var/dx in -1 to 1)
			if(plan.mark_at(x + dx, y + dy))
				return TRUE
	return FALSE

/// TRUE when a tree at x, y covers nothing of the place.
/datum/place_builder/proc/crown_fits(x, y)
	for(var/dy in -1 to 3)
		for(var/dx in -1 to 1)
			if(plan.mark_at(x + dx, y + dy))
				return FALSE
	return TRUE

/// Lays the ground of everything drawn so far. What grows further off stays.
/datum/place_builder/proc/lay_ground(floor = /turf/open/floor/rock)
	var/reach = plan.reach
	for(var/y in -reach to reach)
		for(var/x in -reach to reach)
			var/turf/T = state.at(x, y)
			if(!T)
				continue
			var/mark = plan.mark_at(x, y)
			if(near_mark(x, y) || istype(T, /turf/open/water) || istype(T, /turf/open/lava) || isopenspace(T))
				T = state.clear_tile(T)
			switch(mark)
				if(SITE_FLOOR, SITE_HELD, SITE_BLOCKED)
					T.ChangeTurf(floor)
				if(SITE_ROCK)
					T.ChangeTurf(/turf/closed/mineral/stone)
				if(SITE_GROUND)
					T.ChangeTurf(/turf/open/floor/dirt)
			// A tree's crown hangs over the tiles behind and beside it.
			var/obj/structure/plant/tree/tree = storey_locate_at(/obj/structure/plant/tree, T)
			if(tree && !crown_fits(x, y))
				qdel(tree)
		CHECK_TICK

/// Fills the ground nothing uses: a few flowers and bushes near the houses, trees and wild
/// growth more and more the further out. wild: how many times as much of it as round a place
/// people look after.
/datum/place_builder/proc/plant_ground(wild = 1)
	var/reach = plan.reach
	for(var/y in -reach to reach)
		for(var/x in -reach to reach)
			if(plan.mark_at(x, y))
				continue
			var/turf/T = state.at(x, y)
			if(!istype(T, /turf/open/floor/dirt/grass) || storey_locate_at(/obj/structure, T))
				continue
			var/out = sqrt(x * x + y * y) / reach
			if(crown_fits(x, y) && dice.chance(out * out * 9 * wild))
				plant_tree(T, dice.between(3, 7))
			else if(dice.chance((1 + out * 7) * wild))
				plant_wild(T)
		CHECK_TICK

/// A forest: bushes and grass at the edge of what is drawn, trees behind them.
/datum/place_builder/proc/plant_woods()
	for(var/y in -plan.reach to plan.reach)
		for(var/x in -plan.reach to plan.reach)
			if(plan.mark_at(x, y))
				continue
			var/turf/T = state.at(x, y)
			if(!istype(T, /turf/open/floor/dirt/grass) || storey_locate_at(/obj/structure, T))
				continue
			var/off = plan.far_from(x, y)
			if(off > 1 && crown_fits(x, y) && dice.chance(off * 5))
				plant_tree(T, dice.between(3, 7))
			else if(dice.chance(off > 2 ? 6 : 12))
				plant_wild(T)
		CHECK_TICK

/datum/place_builder/proc/plant_tree(turf/T, stage)
	var/obj/structure/plant/tree/tree = new /obj/structure/plant/tree/pine(T)
	tree.set_growthstage(stage)
	tree.update_appearance(UPDATE_ICON)
	return tree

/datum/place_builder/proc/plant_wild(turf/T)
	if(dice.chance(65) || !length(SSplants.surface_plants))
		return new /obj/structure/plant/decor/flower(T)
	var/path = dice.choose(SSplants.surface_plants)
	var/obj/structure/plant/wild = new path(T)
	wild.lifespan = INFINITY
	wild.growthstage = dice.between(1, wild.growthstages)
	wild.update_appearance(UPDATE_ICON)
	return wild

/// Something small at x, y, not quite in the middle of the tile. angle: how far it has
/// fallen over.
/datum/place_builder/proc/drop(path, x, y, angle = 0, spread = 8)
	var/atom/movable/thing = state.put(path, x, y)
	thing.pixel_x = thing.base_pixel_x + dice.between(-spread, spread)
	thing.pixel_y = thing.base_pixel_y + dice.between(-spread, spread)
	var/obj/structure/S = thing
	if(angle && istype(S))
		S.topple(angle)
	return thing

// ---- the roof ------------------------------------------------------------------------

/// Under the rock of a cave or the roof of a stronghold, where no daylight comes.
/area/fortress/den
	name = "dark"
	base_lighting_alpha = 0

/// Daylight that falls in where a cave opens. Not saved: arrive() lets it in again.
/obj/effect/adventure_daylight
	name = "daylight"
	anchored = TRUE
	invisibility = INVISIBILITY_ABSTRACT
	light_range = 5
	light_power = 0.8
	light_color = DAYLIGHT_COLOUR

/// Puts the squares the plan has under rock in the dark, and lets the daylight in.
/datum/adventure_state/proc/close_roof()
	var/list/plan = GLOB.fortress.adventure_place["plan"]
	var/list/rows = plan?["roof"]
	if(length(rows))
		var/area/fortress/den/den = locate() in GLOB.sortedAreas
		den ||= new
		for(var/y in rows)
			var/list/row = rows[y]
			for(var/i in 1 to length(row) step 2)
				for(var/x in row[i] to row[i + 1])
					var/turf/T = at(x, text2num(y))
					if(!T || T.loc == den)
						continue
					T.change_area(T.loc, den)
					den.contents += T
			CHECK_TICK
	for(var/list/spot as anything in plan?["spots"]?["daylight"])
		new /obj/effect/adventure_daylight(at(spot[1], spot[2]))

// ---- what lies about -----------------------------------------------------------------

/obj/structure
	/// How far it has fallen over, in degrees. Kept by a save, as its transform is not.
	var/tilt = 0

/// Lays it on its side.
/obj/structure/proc/topple(angle)
	tilt = angle
	transform = turn(matrix(), angle)

/obj/structure/world_save_loaded()
	. = ..()
	if(tilt)
		topple(tilt)

/// Leaves only the burned shape of it.
/obj/structure/proc/char_through()
	color = "#5a5049"
	name = "burned [initial(name)]"
	desc = "Fire has eaten most of it."

/// Somebody who died here long ago.
/obj/structure/old_bones
	name = "bones"
	desc = "All that is left of somebody who came this way."
	icon = 'icons/effects/blood.dmi'
	icon_state = "remains"
	anchored = TRUE
	max_integrity = 20

#undef DAYLIGHT_COLOUR
