// Where everything in a settlement goes (Adventure Mode). Only numbers here, no turfs: a
// town is planned on squared paper, and adventure_town.dm builds what the plan says.
//
// The paper is square, with 0, 0 at the well in the middle of the town's square. First the
// square and the roads are drawn, one of them the way the party comes in; then every
// building takes the lot that suits it best of those left along a road: the hall across the
// square from the way in, the tavern to one side of it, the smithy and the bakery on the
// main street among the houses, the guards by the gate, and the gardens, the animals and
// the wood yard further out. All of it is rolled on the town's own dice, so no two towns
// have the same streets and one town always keeps its own.
//
// The plan (list, saved with the place):
// - "reach": half the width of the paper. "entry": the direction the party comes from.
// - "spots": name = list of list(x, y, direction to face): where people sit, stand, work
//   and sleep, all counted from the well. adventure_work.dm is what goes on at them.

/// How far a town reaches from its well at most.
#define TOWN_REACH 26

/// The ground one building or yard stands on. Everything inside it is counted from its own
/// front left corner: a goes along the front, b goes in from it.
/datum/town_lot
	var/kind
	/// Along the front, and in from it.
	var/w
	var/d
	/// The direction the front looks.
	var/facing
	/// Counted from the other end of the front.
	var/flip = FALSE
	/// The lower left corner on the plan.
	var/left
	var/low
	/// How far along the front the door is.
	var/door

/datum/town_lot/proc/x_of(a, b)
	if(flip)
		a = w - 1 - a
	switch(facing)
		if(EAST)
			return left + d - 1 - b
		if(WEST)
			return left + b
	return left + a

/datum/town_lot/proc/y_of(a, b)
	if(flip)
		a = w - 1 - a
	switch(facing)
		if(NORTH)
			return low + d - 1 - b
		if(SOUTH)
			return low + b
	return low + a

/// The direction side is in, seen from inside the lot: "out" of the front, "in" to the back,
/// "less" and "more" along it.
/datum/town_lot/proc/way(side)
	switch(side)
		if("out")
			return facing
		if("in")
			return turn(facing, 180)
	var/more = (facing & (NORTH|SOUTH)) ? EAST : NORTH
	if(flip)
		more = turn(more, 180)
	return side == "more" ? more : turn(more, 180)

/datum/town_plan
	var/datum/adventure_dice/dice
	/// Half the width of the paper.
	var/reach
	/// What each square of the paper is taken by, row by row.
	var/list/marks
	/// The marks added up, for telling at once whether a stretch of ground is free.
	var/list/sums
	var/entry
	var/list/datum/town_lot/lots = list()
	/// Where the road leaves the paper, counted along the entry side.
	var/entry_bend = 0
	/// How far the square goes from the well each way.
	var/square_x
	var/square_y
	/// Market stalls: list(x, y, direction the seller looks, along x or not).
	var/list/stalls = list()
	/// name = list(list(x, y, direction)).
	var/list/spots = list()

/datum/town_plan/New(datum/adventure_dice/_dice, _reach = TOWN_REACH)
	dice = _dice
	reach = _reach
	marks = new /list((reach * 2 + 1) ** 2)
	entry = dice.choose(GLOB.cardinals)

/datum/town_plan/proc/mark_at(x, y)
	if(abs(x) > reach || abs(y) > reach)
		return null
	return marks[(y + reach) * (reach * 2 + 1) + x + reach + 1]

/datum/town_plan/proc/set_mark(x, y, mark)
	if(abs(x) <= reach && abs(y) <= reach)
		marks[(y + reach) * (reach * 2 + 1) + x + reach + 1] = mark

/// Marks x, y unless something is there already.
/datum/town_plan/proc/draw(x, y, mark)
	if(!mark_at(x, y))
		set_mark(x, y, mark)

/// Remembers that name happens at x, y.
/datum/town_plan/proc/note(name, x, y, direction = SOUTH)
	if(!spots[name])
		spots[name] = list()
	spots[name] += list(list(x, y, direction))

/// The same, counted inside lot. side is the way somebody there looks.
/datum/town_plan/proc/note_in(datum/town_lot/lot, name, a, b, side = "out")
	note(name, lot.x_of(a, b), lot.y_of(a, b), lot.way(side))

// ---- roads ----------------------------------------------------------------------

/datum/town_plan/proc/lay_square()
	square_x = dice.between(5, 7)
	square_y = dice.between(5, 7)
	for(var/y in -square_y to square_y)
		for(var/x in -square_x to square_x)
			// Between a circle and a box, with a worn edge.
			var/out = (abs(x) / square_x) ** 3 + (abs(y) / square_y) ** 3
			if(out <= 0.95 + dice.unit() * 0.35)
				set_mark(x, y, TOWN_SQUARE)

/// A road three wide from the square, length long, that bends now and then.
/datum/town_plan/proc/lay_road(direction, length)
	var/side = 0
	var/bend = dice.between(8, 11)
	var/step_x = direction == EAST ? 1 : (direction == WEST ? -1 : 0)
	var/step_y = direction == NORTH ? 1 : (direction == SOUTH ? -1 : 0)
	for(var/far in 2 to length)
		if(far == bend && far < length - 5)
			side = clamp(side + dice.choose(list(-1, 1)), -3, 3)
			bend += dice.between(3, 6)
		for(var/across in side - 1 to side + 1)
			draw(step_x * far + step_y * across, step_y * far + step_x * across, TOWN_ROAD)
	return side

/datum/town_plan/proc/lay_roads()
	entry_bend = lay_road(entry, reach)
	var/list/others = dice.mixed(GLOB.cardinals - entry)
	// One road goes on to somewhere else; the last ends among the fields.
	lay_road(others[1], reach)
	lay_road(others[2], reach - dice.between(3, 7))
	lay_road(others[3], reach - dice.between(6, 10))

/// The square's four corners, one market stall to a corner.
/datum/town_plan/proc/lay_stalls(amount)
	var/list/corners = dice.mixed(list(list(-1, -1), list(1, -1), list(-1, 1), list(1, 1)))
	for(var/list/corner as anything in corners)
		var/sx = corner[1]
		var/sy = corner[2]
		if(length(stalls) >= amount)
			// The corner that is left has seats for whoever comes to sit by the well.
			for(var/list/seat in list(list(sx * 4, sy * 3), list(sx * 3, sy * 4)))
				draw(seat[1], seat[2], TOWN_SQUARE)
				note("bench", seat[1], seat[2], abs(seat[1]) > abs(seat[2]) ? (sx > 0 ? WEST : EAST) : (sy > 0 ? SOUTH : NORTH))
			continue
		var/lengthways = dice.chance(50)
		// The seller stands behind three tables and looks at the well.
		for(var/along in 3 to 5)
			for(var/deep in 4 to 6)
				var/x = lengthways ? sx * along : sx * deep
				var/y = lengthways ? sy * deep : sy * along
				set_mark(x, y, TOWN_SQUARE)
		var/facing = lengthways ? (sy > 0 ? SOUTH : NORTH) : (sx > 0 ? WEST : EAST)
		stalls += list(list(sx * 4, sy * 4, facing, lengthways))
		note("stall", lengthways ? sx * 4 : sx * 5, lengthways ? sy * 5 : sy * 4, facing)
		note("customer", lengthways ? sx * 4 : sx * 3, lengthways ? sy * 3 : sy * 4, turn(facing, 180))

// ---- lots -----------------------------------------------------------------------

/// Adds the marks up, so taken() needs four looks for any stretch of ground.
/datum/town_plan/proc/count_marks()
	var/size = reach * 2 + 1
	sums = new /list((size + 1) ** 2)
	for(var/i in 1 to size + 1)
		sums[i] = 0
	for(var/row in 1 to size)
		var/line = 0
		sums[row * (size + 1) + 1] = 0
		for(var/column in 1 to size)
			if(marks[(row - 1) * size + column])
				line++
			sums[row * (size + 1) + column + 1] = sums[(row - 1) * (size + 1) + column + 1] + line

/// TRUE when anything from x1, y1 to x2, y2 is taken.
/datum/town_plan/proc/taken(x1, y1, x2, y2)
	var/size = reach * 2 + 2
	var/left = x1 + reach
	var/right = x2 + reach + 1
	var/low = (y1 + reach) * size
	var/high = (y2 + reach + 1) * size
	return sums[high + right + 1] - sums[high + left + 1] - sums[low + right + 1] + sums[low + left + 1]

/// The best free lot of w along a road and d deep with its door at door, close to near_x,
/// near_y. The path from the door to the road is walk tiles at most. Null when there is no
/// room left.
/datum/town_plan/proc/place(kind, w, d, door, near_x, near_y, walk = 2, list/facings)
	count_marks()
	var/flip = dice.chance(50)
	var/front = flip ? w - 1 - door : door
	var/best = INFINITY
	var/datum/town_lot/found
	for(var/facing in facings || GLOB.cardinals)
		var/upright = facing & (NORTH|SOUTH)
		var/width = upright ? w : d
		var/height = upright ? d : w
		var/out_x = facing == EAST ? 1 : (facing == WEST ? -1 : 0)
		var/out_y = facing == NORTH ? 1 : (facing == SOUTH ? -1 : 0)
		for(var/low in 1 - reach to reach - height)
			for(var/left in 1 - reach to reach - width)
				// Ground of its own all round.
				if(taken(left - 1, low - 1, left + width, low + height))
					continue
				var/x = upright ? left + front : (facing == EAST ? left + width - 1 : left)
				var/y = upright ? (facing == NORTH ? low + height - 1 : low) : low + front
				var/steps = 0
				for(var/i in 1 to walk + 1)
					x += out_x
					y += out_y
					var/mark = mark_at(x, y)
					if(mark && mark != TOWN_LOT)
						steps = i
						break
					if(mark)
						break
				if(!steps)
					continue
				var/away_x = left + (width - 1) / 2 - near_x
				var/away_y = low + (height - 1) / 2 - near_y
				var/score = sqrt(away_x * away_x + away_y * away_y) + steps + dice.unit() * 3
				if(score >= best)
					continue
				best = score
				found ||= new /datum/town_lot
				found.facing = facing
				found.left = left
				found.low = low
		CHECK_TICK
	if(!found)
		return null
	found.kind = kind
	found.w = w
	found.d = d
	found.door = door
	found.flip = flip
	for(var/b in 0 to d - 1)
		for(var/a in 0 to w - 1)
			set_mark(found.x_of(a, b), found.y_of(a, b), TOWN_LOT)
	for(var/b in 1 to walk + 1)
		if(mark_at(found.x_of(door, -b), found.y_of(door, -b)))
			break
		set_mark(found.x_of(door, -b), found.y_of(door, -b), TOWN_PATH)
	lots += found
	return found

/// Draws the whole town, for people who need a home each and this many stalls.
/datum/town_plan/proc/lay(homes, stall_count)
	lay_square()
	lay_roads()
	lay_stalls(stall_count)
	var/ex = entry == EAST ? 1 : (entry == WEST ? -1 : 0)
	var/ey = entry == NORTH ? 1 : (entry == SOUTH ? -1 : 0)
	// The other two ways, one of them the tavern's.
	var/hand = dice.choose(list(-1, 1))
	var/px = ey * hand
	var/py = ex * hand
	// The hall is long and narrow, or broad with its table across.
	if(dice.chance(50))
		place("hall", 9, dice.between(10, 12), 4, -ex * 11, -ey * 11)
	else
		var/broad = dice.choose(list(11, 13))
		place("hall", broad, 8, (broad - 1) / 2, -ex * 10, -ey * 10)
	if(!place("tavern", 15, dice.between(9, 10), 4, px * 11, py * 11))
		place("tavern", 10, 9, 4, px * 11, py * 11, 4)
	place("smithy", 8, 6, 2, ex * 11 - px * 5, ey * 11 - py * 5, 2, GLOB.cardinals - NORTH)
	place("bakery", 8, 6, 2, -px * 10 + ex * 3, -py * 10 + ey * 3, 2, GLOB.cardinals - NORTH)
	place("guardhouse", 7, 6, 3, ex * (reach - 6), ey * (reach - 6))
	var/houses = CEILING((homes - 1) / 2, 1)
	place_house("mayor", -ex * 12 + px * 8, -ey * 12 + py * 8, 1)
	// The first houses make the street from the gate; the rest stand along the other roads.
	for(var/i in 1 to houses)
		if(i == min(4, houses))
			place("garden", dice.between(7, 9), dice.between(6, 7), 3, -px * 18, -py * 18, 7) || place("garden", 7, 6, 3, -px * 18, -py * 18, 16)
			place("pen", dice.between(7, 9), dice.between(6, 7), 3, px * 19 - ex * 6, py * 19 - ey * 6, 7) || place("pen", 7, 6, 3, px * 19, py * 19, 16)
			place("yard", 7, 5, 3, -ex * 18 - px * 8, -ey * 18 - py * 8, 7) || place("yard", 7, 5, 3, 0, 0, 16)
		if(i <= 4)
			place_house("house", ex * 15 + px * (i % 2 ? 6 : -6), ey * 15 + py * (i % 2 ? 6 : -6))
		else
			var/list/road = dice.choose(list(list(px, py), list(-px, -py), list(-ex, -ey)))
			place_house("house", road[1] * 16, road[2] * 16)
	wear_roads()

/// Feet and wheels keep no straight line: the edges of the roads bulge here and are
/// overgrown there. Nothing is lost where a road is narrow.
/datum/town_plan/proc/wear_roads()
	var/list/wider = list()
	var/list/narrower = list()
	for(var/y in 1 - reach to reach - 1)
		for(var/x in 1 - reach to reach - 1)
			var/mark = mark_at(x, y)
			if(mark && mark != TOWN_ROAD)
				continue
			var/west = mark_at(x - 1, y)
			var/east = mark_at(x + 1, y)
			var/south = mark_at(x, y - 1)
			var/north = mark_at(x, y + 1)
			if(!mark)
				if((west == TOWN_ROAD || east == TOWN_ROAD || south == TOWN_ROAD || north == TOWN_ROAD) && dice.chance(14))
					wider += list(list(x, y))
			else if(dice.chance(22) && ((!west && east == TOWN_ROAD && mark_at(x + 2, y) == TOWN_ROAD) || (!east && west == TOWN_ROAD && mark_at(x - 2, y) == TOWN_ROAD) || (!south && north == TOWN_ROAD && mark_at(x, y + 2) == TOWN_ROAD) || (!north && south == TOWN_ROAD && mark_at(x, y - 2) == TOWN_ROAD)))
				narrower += list(list(x, y))
	for(var/list/spot as anything in wider)
		set_mark(spot[1], spot[2], TOWN_ROAD)
	for(var/list/spot as anything in narrower)
		set_mark(spot[1], spot[2], null)

/// A house, with a small yard in front as a rule. Smaller, or at the end of a longer path,
/// when there is no room.
/datum/town_plan/proc/place_house(kind, near_x, near_y)
	for(var/attempt in 1 to 6)
		var/w = attempt == 1 ? dice.between(6, 8) : 6
		var/yard = attempt < 3 && dice.chance(75) ? dice.between(2, 3) : 0
		var/deep = attempt == 1 ? dice.between(5, 6) : 5
		var/datum/town_lot/lot = place(yard ? "[kind] with yard" : kind, w, deep + yard, dice.between(2, w - 3), near_x, near_y, attempt * 2)
		if(lot)
			return lot

/// The plan as it is saved.
/datum/town_plan/proc/kept()
	return list("reach" = reach, "entry" = entry, "spots" = spots)

#undef TOWN_REACH
