// A megabeast's lair (Adventure Mode): a great cave of bare rock, wide open to the day,
// with pillars and boulders to stand behind. At the far end the beast sleeps on its hoard,
// where some light falls through the roof. What it brought home and burned lies along the
// walls: carts, arms and armour, and the furniture of dwarves.
//
// How the beast sleeps, looks up and rises is in megabeasts.dm.

/// Half the width of a lair at most, and of the least it can be made in.
#define LAIR_REACH 19
#define LAIR_LEAST 12
/// Coins the hoard is worth, more or less.
#define LAIR_HOARD 1000

/datum/place_plan/lair
	/// The middle of the great cave.
	var/hall_x
	var/hall_y
	var/hall_r
	/// How deep in the way in opens into it, on the side it lies.
	var/mouth
	var/mouth_side
	var/hoard_x
	var/hoard_y

/datum/place_plan/lair/proc/lay()
	var/size = reach / LAIR_REACH
	// The way in: open ground, then a wide mouth.
	hall_r = dice.between(9, 10) * size
	var/deep = reach - hall_r - 4
	var/side = dice.between(-2, 2)
	mouth = round(deep - hall_r * 0.85, 1)
	mouth_side = round(side + dice.between(-3, 3) * size, 1)
	hall_x = x_of(deep, side)
	hall_y = y_of(deep, side)
	var/road_side = mouth_side + dice.between(-2, 2)
	tunnel(x_of(-reach, road_side), y_of(-reach, road_side), x_of(mouth - 2, mouth_side), y_of(mouth - 2, mouth_side), SITE_GROUND, 4, 15)
	tunnel(x_of(mouth - 2, mouth_side), y_of(mouth - 2, mouth_side), hall_x, hall_y, SITE_FLOOR, 5, 10)
	blob(hall_x, hall_y, hall_r, SITE_FLOOR, 0.22)
	// Smaller caves run into the great one.
	for(var/hand in dice.chance(65) ? list(-1, 1) : list(dice.choose(list(-1, 1))))
		var/r = dice.between(4, 5) * size
		var/out = min(hall_r * 0.85, reach - 3 - r - abs(side))
		var/there = deep + dice.between(-4, 5) * size
		blob(x_of(there, side + hand * out), y_of(there, side + hand * out), r, SITE_FLOOR)
	wrap()
	// The hoard lies as far in as it goes.
	hoard_x = round(x_of(deep + hall_r * 0.5, side + dice.between(-3, 3) * size), 1)
	hoard_y = round(y_of(deep + hall_r * 0.5, side + dice.between(-3, 3) * size), 1)
	blob(hoard_x, hoard_y, 2.6, SITE_HELD, 0.1)
	note("foe beast", hoard_x, hoard_y, entry)
	note("daylight", hoard_x, hoard_y)
	note("daylight", x_of(mouth, mouth_side), y_of(mouth, mouth_side))
	raise_pillars(size)
	cover(mouth)
	note("arrival", x_of(-reach - 3, road_side), y_of(-reach - 3, road_side), turn(entry, 180))

/// Pillars of rock that hold the roof up: never against a wall, and none between the way in
/// and the hoard, so the beast can be seen from there.
/datum/place_plan/lair/proc/raise_pillars(size)
	var/list/ground = floor_near(hall_x, hall_y, hall_r - 1.5, 2)
	var/list/pillars = list()
	for(var/list/square as anything in dice.mixed(ground))
		if(length(pillars) >= round(dice.between(5, 7) * size, 1))
			break
		var/x = square[1]
		var/y = square[2]
		if(length(rock_beside(x, y)) || max(abs(x - hoard_x), abs(y - hoard_y)) < 5)
			continue
		if(off_line(x, y, x_of(mouth, mouth_side), y_of(mouth, mouth_side), hoard_x, hoard_y) < 3)
			continue
		var/crowded = FALSE
		for(var/list/other as anything in pillars)
			crowded ||= max(abs(x - other[1]), abs(y - other[2])) < 4
		if(crowded || !fits(x, y))
			continue
		pillars += list(square)
		set_mark(x, y, SITE_ROCK)
		for(var/n in 1 to dice.between(0, 2))
			x += dice.choose(list(-1, 0, 1))
			y += x == square[1] ? 1 : 0
			if(fits(x, y))
				set_mark(x, y, SITE_ROCK)

/// How far x, y is from the line between two other places.
/datum/place_plan/proc/off_line(x, y, x1, y1, x2, y2)
	var/way_x = x2 - x1
	var/way_y = y2 - y1
	var/part = clamp(((x - x1) * way_x + (y - y1) * way_y) / max(way_x * way_x + way_y * way_y, 1), 0, 1)
	var/dx = x1 + way_x * part - x
	var/dy = y1 + way_y * part - y
	return sqrt(dx * dx + dy * dy)

// ---- building ------------------------------------------------------------------------

/datum/adventure_state/proc/build_lair()
	var/datum/place_plan/lair/plan = new(place_dice("lair"), clamp(room_round() - 5, LAIR_LEAST, LAIR_REACH))
	plan.lay()
	var/datum/place_builder/lair/lair = new(src, plan)
	lair.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()
	return plan.reach

/datum/place_builder/lair
	var/datum/place_plan/lair/lair

/datum/place_builder/lair/New(datum/adventure_state/_state, datum/place_plan/lair/_plan)
	. = ..()
	lair = _plan

/datum/place_builder/lair/proc/build()
	lay_ground()
	put_boulders()
	put_carts()
	put_furniture()
	put_arms()
	if(!state.place["emptied"]) // the party that cleared it took it
		heap_hoard()
	plant_ground()

/// Fallen rock to stand behind.
/datum/place_builder/lair/proc/put_boulders()
	for(var/n in 1 to dice.between(6, 9))
		var/list/square = plan.take(plan.floor_near(lair.hall_x, lair.hall_y, plan.reach, 0, lair.mouth + 1), TRUE)
		if(!square)
			return
		var/obj/structure/debris/rock/large/boulder = drop(/obj/structure/debris/rock/large, square[1], square[2], 0, 4)
		boulder.apply_material(/datum/material/stone)
		boulder.name = "boulder"
		boulder.desc = "It fell from the roof a long time ago. A pickaxe would break it up."
		if(dice.chance(50))
			var/list/near = plan.take(plan.floor_near(square[1], square[2], 1.5))
			if(near)
				var/obj/structure/debris/rock/gravel = drop(/obj/structure/debris/rock, near[1], near[2])
				gravel.apply_material(/datum/material/stone)

/// Carts it dragged in with whatever they carried, along the walls on the way to the hoard.
/datum/place_builder/lair/proc/put_carts()
	for(var/n in 1 to dice.between(1, 2))
		var/list/ground = plan.floor_near(lair.hall_x, lair.hall_y, plan.reach, 5, lair.mouth + 2)
		for(var/list/square as anything in dice.mixed(ground))
			var/x = square[1]
			var/y = square[2]
			// It is two tiles wide and two high.
			var/room = plan.fits(x, y)
			for(var/list/beside in list(list(-1, 0), list(1, 0), list(-1, 1), list(0, 1), list(1, 1)))
				room &&= plan.mark_at(x + beside[1], y + beside[2]) == SITE_FLOOR
			if(!room || !length(plan.floor_near(x, y, 1.5)) || max(abs(x - lair.hoard_x), abs(y - lair.hoard_y)) < 6)
				continue
			for(var/list/beside in list(list(-1, 0), list(1, 0), list(-1, 1), list(0, 1), list(1, 1)))
				plan.set_mark(x + beside[1], y + beside[2], SITE_HELD)
			plan.set_mark(x, y, SITE_BLOCKED)
			var/obj/structure/embark_wagon/broken/cart = state.put(/obj/structure/embark_wagon/broken, x, y)
			cart.logs = 1
			cart.topple(dice.choose(list(-14, 12, 18)))
			cart.char_through()
			scatter_wood(x, y, 2.5, dice.between(3, 5))
			drop(/obj/structure/old_bones, x + dice.choose(list(-1, 1)), y, dice.between(0, 359))
			var/list/beside = plan.take(plan.floor_near(x, y, 2.5))
			if(beside)
				state.put(/obj/structure/campfire/embers, beside[1], beside[2])
			break

/// Charred planks round x, y.
/datum/place_builder/lair/proc/scatter_wood(x, y, r, amount)
	for(var/n in 1 to amount)
		var/list/square = plan.take(plan.floor_near(x, y, r))
		if(!square)
			return
		var/obj/structure/debris/wood/planks = drop(/obj/structure/debris/wood, square[1], square[2], dice.between(0, 359))
		planks.apply_material(/datum/material/wood/pine/treated)
		planks.char_through()

/// What it tore out of some dwarven hall, thrown against the walls.
/datum/place_builder/lair/proc/put_furniture()
	var/list/things = dice.mixed(list(/obj/structure/chair/stone/throne, /obj/structure/table/stone, /obj/structure/chair/stone, /obj/structure/chair/stone, /obj/structure/bed, /obj/structure/barrel, /obj/structure/anvil, /obj/structure/chair/wood))
	var/list/middles = list()
	for(var/i in 1 to dice.between(5, 7))
		// Two or three lie together, where it dropped them.
		var/list/middle = length(middles) && dice.chance(60) ? dice.choose(middles) : null
		var/list/ground = middle ? plan.floor_near(middle[1], middle[2], 2.5) : plan.floor_near(lair.hall_x, lair.hall_y, plan.reach, 4, lair.mouth + 3)
		var/list/square = plan.take(ground, TRUE, middle ? null : TRUE)
		if(!square)
			continue
		middles += list(square)
		var/path = things[i]
		var/obj/structure/thing = state.put(path, square[1], square[2], dice.choose(GLOB.cardinals))
		if(path != /obj/structure/table/stone)
			thing.topple(dice.choose(list(-100, -80, 75, 95, 160)))
		thing.char_through()
		if(dice.chance(50))
			scatter_wood(square[1], square[2], 1.5, 1)

/// Arms and armour of those who came for the beast, beside their bones.
/datum/place_builder/lair/proc/put_arms()
	for(var/n in 1 to dice.between(4, 6))
		var/list/square = plan.take(plan.floor_near(lair.hall_x, lair.hall_y, plan.reach, 0, lair.mouth))
		if(!square)
			return
		drop(/obj/structure/old_bones, square[1], square[2], dice.between(0, 359))
		for(var/path in dice.mixed(list(/obj/item/clothing/suit/light_plate, /obj/item/clothing/head/light_plate, /obj/item/sword, /obj/item/spear, /obj/item/shield/large, /obj/item/battleaxe)).Copy(1, dice.between(2, 3) + 1))
			var/obj/item/thing = drop(path, square[1], square[2], 0, 10)
			thing.update_stats(1)
			thing.obj_integrity = round(thing.max_integrity * 0.4)
			thing.color = "#8b7f74"
			thing.name = "scorched [thing.name]"

/// Everything of worth it ever found, in one heap: thick in the middle, a few pieces
/// further out.
/datum/place_builder/lair/proc/heap_hoard()
	var/worth = LAIR_HOARD
	var/list/kinds = lair_treasure()
	var/list/arms = list("steel_sword", "steel_hammer", "steel_plate", "iron_axe", "iron_plate", "iron_helmet", "shield")
	for(var/id in dice.mixed(arms).Copy(1, 4))
		worth -= adventure_good_price(id)
		var/list/at = heap_square()
		var/obj/item/thing = adventure_make_good(id, state.at(at[1], at[2]))
		lie_about(thing)
	for(var/n in 1 to 90)
		if(worth <= 0)
			return
		var/list/kind = dice.choose(kinds)
		var/list/at = heap_square()
		var/path = kind[1]
		var/obj/item/thing = new path(state.at(at[1], at[2]))
		if(kind[2])
			thing.apply_material(kind[2])
		lie_about(thing)
		worth -= adventure_item_price(thing)

/datum/place_builder/lair/proc/heap_square()
	for(var/attempt in 1 to 8)
		var/angle = dice.unit() * 360
		var/out = dice.unit() ** 1.4 * 2.6
		var/x = round(lair.hoard_x + cos(angle) * out, 1)
		var/y = round(lair.hoard_y + sin(angle) * out, 1)
		if(plan.open(x, y))
			return list(x, y)
	return list(lair.hoard_x, lair.hoard_y)

/datum/place_builder/lair/proc/lie_about(obj/item/thing)
	thing.pixel_x = thing.base_pixel_x + dice.between(-14, 14)
	thing.pixel_y = thing.base_pixel_y + dice.between(-14, 14)

/// What dragons like, as list(path, material).
/proc/lair_treasure()
	var/static/list/kinds = list(
		list(/obj/item/ingot, /datum/material/gold), list(/obj/item/ingot, /datum/material/silver), list(/obj/item/ingot, /datum/material/silver),
		list(/obj/item/stack/ore/smeltable/gold, null), list(/obj/item/stack/ore/smeltable/silver, null), list(/obj/item/stack/ore/smeltable/silver, null),
		list(/obj/item/reagent_containers/glass/cup/metal, /datum/material/gold), list(/obj/item/reagent_containers/glass/cup/metal, /datum/material/silver),
		list(/obj/item/stack/sheet/mineral/gem/diamond, null), list(/obj/item/stack/sheet/mineral/gem/ruby, null), list(/obj/item/stack/sheet/mineral/gem/sapphire, null))
	return kinds

/// A wagon that will never roll again.
/obj/structure/embark_wagon/broken
	name = "broken cart"
	desc = "One wheel is off, and its load lies about it."
	logs = 3

#undef LAIR_REACH
#undef LAIR_LEAST
#undef LAIR_HOARD
