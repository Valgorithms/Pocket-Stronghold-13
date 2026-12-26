// A kobold den (Adventure Mode): a cave with a narrow way in. The fire burns in the first
// chamber, bedding lies in a side cave, and what they stole is heaped in the chamber at the
// back. How it all lies is rolled on the cave's own dice. What the kobolds do in it is in
// adventure_den_life.dm.
//
// Its spots:
// - "den guard": inside the way in, and "den lookout": where the guards step out to look round.
// - "den fire", "den bed": where they eat and sleep.
// - "den heap": beside the heaps, facing them: first what is not sorted yet, then arms, then
//   the rest.
// - "den larder": beside the meat.

/// Half the width of a den at most, and of the least it can be made in.
#define DEN_REACH 17
#define DEN_LEAST 12
/// Coins the stolen goods are worth, more or less.
#define DEN_LOOT 180

/datum/place_plan/den
	var/hall_x
	var/hall_y
	var/hall_r
	var/back_x
	var/back_y
	var/back_r
	/// The side cave.
	var/nook_x
	var/nook_y
	var/nook_r
	/// How deep in the way in begins, and on what side.
	var/mouth
	var/mouth_side

/datum/place_plan/den/proc/lay()
	var/size = reach / DEN_REACH
	hall_r = 4.2 + dice.unit() * 1.3
	back_r = 2.8 + dice.unit() * 1.2
	nook_r = 2.3 + dice.unit() * 0.8
	var/hall_deep = -1 * size + dice.between(-1, 1)
	var/hall_side = dice.between(-2, 2)
	hall_x = x_of(hall_deep, hall_side)
	hall_y = y_of(hall_deep, hall_side)
	// The back chamber lies off to one side as a rule, the side cave to the other.
	var/hand = dice.choose(list(-1, 1))
	var/back_deep = reach - 3.5 - back_r
	var/back_side = hall_side + hand * dice.between(0, 5) * size
	back_x = x_of(back_deep, back_side)
	back_y = y_of(back_deep, back_side)
	var/nook_deep = hall_deep + dice.between(-2, 4) * size
	var/nook_side = hall_side - hand * (hall_r + nook_r + dice.between(2, 3) * size)
	nook_side = clamp(nook_side, nook_r + 3.5 - reach, reach - nook_r - 3.5)
	nook_x = x_of(nook_deep, nook_side)
	nook_y = y_of(nook_deep, nook_side)
	mouth = round(max(hall_deep - hall_r - dice.between(5, 7) * size, 4 - reach), 1)
	mouth_side = round(hall_side + dice.between(-5, 5) * size, 1)
	var/road_side = round(mouth_side + dice.between(-2, 2), 1)
	tunnel(x_of(-reach, road_side), y_of(-reach, road_side), x_of(mouth, mouth_side), y_of(mouth, mouth_side), SITE_GROUND, 2, 20)
	tunnel(x_of(mouth, mouth_side), y_of(mouth, mouth_side), hall_x, hall_y, SITE_FLOOR, 2, 40)
	tunnel(hall_x, hall_y, back_x, back_y, SITE_FLOOR, 2, 35)
	tunnel(hall_x, hall_y, nook_x, nook_y, SITE_FLOOR, dice.chance(50) ? 1 : 2, 30)
	if(dice.chance(40)) // a second way round
		tunnel(nook_x, nook_y, back_x, back_y, SITE_FLOOR, 1, 30)
	blob(hall_x, hall_y, hall_r, SITE_FLOOR, 0.35)
	blob(back_x, back_y, back_r, SITE_FLOOR, 0.35)
	blob(nook_x, nook_y, nook_r, SITE_FLOOR, 0.3)
	wrap()
	cover(mouth + 2)
	note("daylight", x_of(mouth, mouth_side), y_of(mouth, mouth_side))
	note("arrival", x_of(-reach - 3, road_side), y_of(-reach - 3, road_side), turn(entry, 180))
	note_guards()

/// The guards stand where the way in opens into the hall, and step out from there to look.
/datum/place_plan/den/proc/note_guards()
	var/list/way_in = list()
	for(var/y in -reach to reach)
		for(var/x in -reach to reach)
			if(mark_at(x, y) == SITE_FLOOR && deep_of(x, y) < mouth + 4)
				way_in += list(list(x, y))
	var/list/out = way_in[1]
	for(var/list/square as anything in way_in)
		if(deep_of(square[1], square[2]) < deep_of(out[1], out[2]))
			out = square
	for(var/i in 1 to 2)
		var/list/post = take(length(way_in) > 4 ? way_in - list(out) : way_in)
		if(post)
			note("den guard", post[1], post[2], entry)
			note("den lookout", out[1], out[2], entry)

// ---- building ------------------------------------------------------------------------

/datum/adventure_state/proc/build_cave()
	var/datum/place_plan/den/plan = new(place_dice("den"), clamp(room_round() - 5, DEN_LEAST, DEN_REACH))
	plan.lay()
	var/datum/place_builder/den/den = new(src, plan)
	den.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()
	return plan.reach

/datum/place_builder/den
	var/datum/place_plan/den/den

/datum/place_builder/den/New(datum/adventure_state/_state, datum/place_plan/den/_plan)
	. = ..()
	den = _plan

/datum/place_builder/den/proc/build()
	lay_ground()
	put_fire()
	put_beds()
	put_heaps()
	put_larder()
	put_bones()
	plant_ground()
	// Everybody begins at their first job, in the order /datum/den_life gives them out.
	for(var/list/job as anything in den_jobs())
		var/list/spots = plan.spots[job[3]]
		if(length(spots) >= job[2])
			var/list/spot = spots[job[2]]
			plan.note("foe kobold", spot[1], spot[2], spot[3])

/// Takes a free square next to x, y to stand on, noted as name.
/datum/place_builder/den/proc/stand_at(name, x, y)
	var/list/square = plan.take(plan.floor_near(x, y, 1))
	if(!square)
		return FALSE
	plan.note(name, square[1], square[2], plan.toward(square[1], square[2], x, y))
	return TRUE

/// The fire in the hall, with what is left of the last meal round it.
/datum/place_builder/den/proc/put_fire()
	for(var/list/square as anything in dice.mixed(plan.floor_near(den.hall_x, den.hall_y, 2.5)))
		if(length(plan.floor_near(square[1], square[2], 1)) < 5 || !plan.fits(square[1], square[2]))
			continue
		plan.set_mark(square[1], square[2], SITE_BLOCKED)
		var/obj/structure/campfire/fire = state.put(state.place["emptied"] ? /obj/structure/campfire : /obj/structure/campfire/lit, square[1], square[2])
		plan.note("fire", square[1], square[2])
		for(var/n in 1 to 3)
			stand_at("den fire", square[1], square[2])
		var/list/pile = plan.take(plan.floor_near(square[1], square[2], 3, 1.5))
		if(pile)
			plan.note("den wood", pile[1], pile[2])
			for(var/n in 1 to 3)
				drop(/obj/item/log, pile[1], pile[2])
		return fire

/// Hides to sleep on, by the wall of the side cave.
/datum/place_builder/den/proc/put_beds()
	var/list/hides = list(/obj/item/stack/sheet/animalhide/goat, /obj/item/stack/sheet/animalhide/goat/blue, /obj/item/stack/sheet/animalhide/bear)
	for(var/n in 1 to 4)
		var/list/square = plan.take(plan.floor_near(den.nook_x, den.nook_y, den.nook_r + 1), FALSE, TRUE) || plan.take(plan.floor_near(den.nook_x, den.nook_y, den.nook_r + 2))
		if(!square)
			return
		var/list/walls = plan.rock_beside(square[1], square[2])
		plan.note("den bed", square[1], square[2], length(walls) ? turn(walls[1], 180) : SOUTH)
		for(var/i in 1 to 2)
			var/path = dice.choose(hides)
			drop(path, square[1], square[2], 0, 4)
		if(n == 1 && !state.place["emptied"])
			var/obj/item/flashlight/fueled/candle/candle = drop(/obj/item/flashlight/fueled/candle, square[1], square[2], 0, 10)
			candle.toggle_on(null, TRUE)

/// Three heaps in the back chamber: what they brought in last, arms, and all the rest.
/datum/place_builder/den/proc/put_heaps()
	var/list/middles = list()
	for(var/n in 1 to 3)
		for(var/list/square as anything in dice.mixed(plan.floor_near(den.back_x, den.back_y, den.back_r + 0.5)))
			var/crowded = plan.mark_at(square[1], square[2]) != SITE_FLOOR || !length(plan.floor_near(square[1], square[2], 1, 1))
			for(var/list/other as anything in middles)
				crowded ||= squares_apart(square, other) < 2
			if(crowded)
				continue
			middles += list(square)
			plan.set_mark(square[1], square[2], SITE_HELD)
			stand_at("den heap", square[1], square[2])
			break
	if(state.place["emptied"] || !length(middles)) // the party that cleared it took it
		return
	// Somebody's lantern still burns among it.
	var/list/lit = middles[length(middles)]
	lie_on_heap(new /obj/item/flashlight/fueled/lantern/lit(state.at(lit[1], lit[2])))
	var/worth = DEN_LOOT
	for(var/id in dice.mixed(list("copper_dagger", "copper_sword", "copper_spear", "iron_sword", "iron_axe", "shield", "leather_vest", "leather_boots", "iron_helmet")))
		if(worth < DEN_LOOT * 0.6)
			break
		worth -= adventure_good_price(id)
		var/list/at = middles[dice.chance(40) ? 1 : min(2, length(middles))]
		lie_on_heap(adventure_make_good(id, state.at(at[1], at[2])))
	for(var/path in dice.mixed(den_loot()))
		if(worth <= 0)
			return
		var/list/at = middles[dice.chance(50) ? 1 : length(middles)]
		var/obj/item/thing = new path(state.at(at[1], at[2]))
		lie_on_heap(thing)
		worth -= adventure_item_price(thing)

/datum/place_builder/den/proc/squares_apart(list/square, list/other)
	return max(abs(square[1] - other[1]), abs(square[2] - other[2]))

/// Things on one tile, but not on one another.
/proc/lie_on_heap(obj/item/thing)
	thing.pixel_x = thing.base_pixel_x + rand(-12, 12)
	thing.pixel_y = thing.base_pixel_y + rand(-10, 10)

/// What kobolds carry off from farms and wagons.
/proc/den_loot()
	var/static/list/loot = list(
		/obj/item/reagent_containers/glass/bucket, /obj/item/flashlight/fueled/lantern, /obj/item/reagent_containers/glass/cup/metal,
		/obj/item/reagent_containers/glass/cup/metal, /obj/item/reagent_containers/glass/cup/wooden, /obj/item/storage/satchel,
		/obj/item/stack/sheet/cloth, /obj/item/stack/sheet/leather, /obj/item/hoe, /obj/item/smithing_hammer, /obj/item/kitchen/knife,
		/obj/item/reagent_containers/glass/sack, /obj/item/reagent_containers/glass/sack, /obj/item/lute, /obj/item/clothing/shoes/boots,
		/obj/item/shovel, /obj/item/flashlight/fueled/candle, /obj/item/clothing/gloves/leather, /obj/item/stack/sheet/cloth, /obj/item/axe,
		/obj/item/stack/ore/smeltable/silver, /obj/item/stack/ore/gem/sapphire)
	return loot

/// Meat, on the way to the back.
/datum/place_builder/den/proc/put_larder()
	var/list/square
	for(var/n in 1 to 5)
		square = plan.take(plan.floor_near(den.hall_x, den.hall_y, den.hall_r + 1, 2), FALSE, n < 4)
		if(square && stand_at("den larder", square[1], square[2]))
			break
		square = null
	if(!square || state.place["emptied"])
		return
	for(var/n in 1 to 4)
		drop(dice.choose(list(/obj/item/food/meat/slab, /obj/item/food/meat/slab/chicken, /obj/item/food/sausage)), square[1], square[2])

/// Bones in the corners, and gravel that came off the roof.
/datum/place_builder/den/proc/put_bones()
	for(var/n in 1 to dice.between(4, 6))
		var/list/square = plan.take(plan.floor_near(den.hall_x, den.hall_y, plan.reach, 2), FALSE, dice.chance(70) ? TRUE : null)
		if(square)
			drop(/obj/structure/old_bones, square[1], square[2], dice.between(0, 359))
	for(var/n in 1 to dice.between(3, 5))
		var/list/square = plan.take(plan.floor_near(0, 0, plan.reach, 0))
		if(square)
			var/obj/structure/debris/rock/gravel = drop(/obj/structure/debris/rock, square[1], square[2])
			gravel.apply_material(/datum/material/stone)

#undef DEN_REACH
#undef DEN_LEAST
#undef DEN_LOOT
