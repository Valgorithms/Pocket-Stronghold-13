// An ambush on a forest road (Adventure Mode). The road winds through the trees, and halfway
// along it a broken wagon stands across the way with its goods spilled round it. One of those
// who stopped it waits behind the wagon and the others among the trees beside it, until
// somebody comes close or looks into the wagon (adventure_foes.dm).
//
// Its spots: "wagon", and "foe goblin" or "foe zombie" for each of the ambushers.

/// How far the road is drawn either way from the wagon.
#define ROAD_REACH 26
/// Coins what is left on the wagon is worth, more or less.
#define WAGON_GOODS 60

/datum/place_plan/road
	/// Where the wagon stands.
	var/wagon_x
	var/wagon_y

/datum/place_plan/road/proc/lay()
	var/from_side = dice.between(-5, 5)
	var/to_side = dice.between(-9, 9)
	var/bend = dice.between(-4, 4)
	// It bends once before the wagon and once after.
	tunnel(x_of(-reach, from_side), y_of(-reach, from_side), x_of(round(-reach / 3), bend), y_of(round(-reach / 3), bend), SITE_GROUND, 3, 25)
	tunnel(x_of(round(-reach / 3), bend), y_of(round(-reach / 3), bend), x_of(2, 0), y_of(2, 0), SITE_GROUND, 3, 25)
	tunnel(x_of(2, 0), y_of(2, 0), x_of(reach, to_side), y_of(reach, to_side), SITE_GROUND, 3, 25)
	wagon_x = x_of(1, 0)
	wagon_y = y_of(1, 0)
	note("wagon", wagon_x, wagon_y, entry)
	// The road came from somewhere: the party is on it already.
	var/list/start
	for(var/side in -reach to reach)
		if(mark_at(x_of(5 - reach, side), y_of(5 - reach, side)) == SITE_GROUND)
			start = list(x_of(5 - reach, side), y_of(5 - reach, side))
			if(mark_at(x_of(5 - reach, side + 2), y_of(5 - reach, side + 2)) != SITE_GROUND)
				break
	note("arrival", start[1], start[2], turn(entry, 180))

/// How far x, y is from the road, or 4 when it is no nearer.
/datum/place_plan/road/proc/off_road(x, y)
	for(var/r in 0 to 3)
		for(var/dy in -r to r)
			for(var/dx in -r to r)
				if(max(abs(dx), abs(dy)) == r && mark_at(x + dx, y + dy) == SITE_GROUND)
					return r
	return 4

/datum/adventure_state/proc/build_road()
	var/datum/place_plan/road/plan = new(place_dice("road"), clamp(room_round() - 2, 12, ROAD_REACH))
	plan.lay()
	var/datum/place_builder/road/road = new(src, plan)
	road.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()
	return plan.reach

/datum/place_builder/road
	var/datum/place_plan/road/road

/datum/place_builder/road/New(datum/adventure_state/_state, datum/place_plan/road/_plan)
	. = ..()
	road = _plan

/datum/place_builder/road/proc/build()
	lay_ground()
	put_wagon()
	hide_ambush(state.place["ambush"] == "undead" ? "zombie" : "goblin", 3)
	plant_woods()

/// The wagon, slewed across the road, and what fell off it.
/datum/place_builder/road/proc/put_wagon()
	var/x = road.wagon_x
	var/y = road.wagon_y
	plan.set_mark(x, y, SITE_BLOCKED)
	var/obj/structure/embark_wagon/broken/wagon = state.put(/obj/structure/embark_wagon/broken, x, y)
	wagon.topple(dice.choose(list(-1, 1)) * dice.between(12, 22))
	var/worth = WAGON_GOODS
	var/list/goods = adventure_goods()
	for(var/id in dice.mixed(goods))
		if(worth <= 0)
			break
		var/price = adventure_good_price(id)
		if(price > worth * 1.2 || price < 4)
			continue
		adventure_make_good(id, wagon)
		worth -= price
	var/list/spilled = list(/obj/structure/barrel, /obj/item/reagent_containers/glass/sack, /obj/item/growable/turnip, /obj/item/growable/turnip, /obj/item/growable/carrot, /obj/item/growable/barley, /obj/item/log, /obj/item/stack/sheet/cloth)
	if(dice.chance(60))
		spilled += /obj/structure/barrel
	if(state.place["ambush"] == "undead")
		spilled += /obj/structure/old_bones
	for(var/path in spilled)
		var/list/square = beside_wagon()
		if(!square)
			return
		if(!ispath(path, /obj/structure/barrel))
			drop(path, square[1], square[2], 0, 12)
			continue
		plan.set_mark(square[1], square[2], SITE_BLOCKED)
		var/obj/structure/barrel/barrel = drop(path, square[1], square[2], dice.choose(list(-95, 85, 100)), 4)
		barrel.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer, dice.between(20, 80))
		barrel.update_appearance()
	for(var/n in 1 to 3) // a wheel and boards
		var/list/square = beside_wagon()
		if(square)
			var/obj/structure/debris/wood/boards = drop(/obj/structure/debris/wood, square[1], square[2])
			boards.apply_material(/datum/material/wood/pine/treated)

/// A square of the road next to the wagon, or near it.
/datum/place_builder/road/proc/beside_wagon()
	var/list/near = list()
	for(var/dy in -2 to 2)
		for(var/dx in -2 to 3)
			if(plan.mark_at(road.wagon_x + dx, road.wagon_y + dy) == SITE_GROUND)
				near += list(list(road.wagon_x + dx, road.wagon_y + dy))
	return dice.choose(near)

/// One behind the wagon, the others behind trees on both sides of the road.
/datum/place_builder/road/proc/hide_ambush(kind, amount)
	var/list/behind
	for(var/list/square as anything in list(list(3, 0), list(3, 1), list(3, -1), list(2, 0)))
		var/x = plan.x_of(square[1], square[2])
		var/y = plan.y_of(square[1], square[2])
		if(plan.mark_at(x, y) == SITE_GROUND)
			behind = list(x, y)
			break
	if(behind)
		plan.note("foe [kind]", behind[1], behind[2], plan.toward(behind[1], behind[2], road.wagon_x, road.wagon_y))
	var/hand = dice.choose(list(-1, 1))
	for(var/n in 1 to amount - 1)
		var/list/squares = list()
		for(var/deep in -3 to 3)
			for(var/side in 3 to 7)
				var/x = plan.x_of(deep, side * hand)
				var/y = plan.y_of(deep, side * hand)
				if(road.off_road(x, y) in list(2, 3))
					squares += list(list(x, y))
		for(var/list/square as anything in dice.mixed(squares))
			var/x = square[1]
			var/y = square[2]
			if(plan.mark_at(x, y) || plan.mark_at(x, y - 1))
				continue
			state.clear_tile(state.at(x, y))
			var/turf/trunk = state.clear_tile(state.at(x, y - 1))
			plan.set_mark(x, y, SITE_HELD)
			plan.set_mark(x, y - 1, SITE_BLOCKED)
			plant_tree(trunk, dice.between(6, 7))
			plan.note("foe [kind]", x, y, plan.toward(x, y, road.wagon_x, road.wagon_y))
			break
		hand = -hand

/// The forest: bushes and grass at the edge of the road, trees behind them.
/datum/place_builder/road/proc/plant_woods()
	for(var/y in -plan.reach to plan.reach)
		for(var/x in -plan.reach to plan.reach)
			if(plan.mark_at(x, y))
				continue
			var/turf/T = state.at(x, y)
			if(!istype(T, /turf/open/floor/dirt/grass) || (locate(/obj/structure) in T))
				continue
			var/off = road.off_road(x, y)
			if(off > 1 && crown_fits(x, y) && dice.chance(off * 5))
				plant_tree(T, dice.between(3, 7))
			else if(dice.chance(off > 2 ? 6 : 12))
				plant_wild(T)
		CHECK_TICK

// ---- the wagon ----------------------------------------------------------------------

/// A wagon that will never roll again.
/obj/structure/embark_wagon/broken
	name = "broken wagon"
	desc = "One wheel is off, and its load lies about it."
	logs = 3

/obj/structure/embark_wagon/broken/attack_hand(mob/user)
	. = ..()
	if(. || !isliving(user))
		return
	if(!(locate(/obj/item) in src))
		to_chat(user, span_notice("There is nothing left in it."))
		return
	to_chat(user, span_notice("You look into [src]..."))
	GLOB.adventure?.spring_ambush(user)
	if(!do_after(user, 3 SECONDS, src))
		return
	user.visible_message(span_notice("[user] pulls the last goods out of [src]."), span_notice("You pull the last goods out of [src]."))
	unload(user.drop_location())

/obj/structure/embark_wagon/broken/proc/unload(turf/T)
	for(var/obj/item/thing in src)
		thing.forceMove(T)

/obj/structure/embark_wagon/broken/break_up(obj/item/I, mob/living/user)
	unload(drop_location())
	return ..()

/// Somebody has their head in the wagon: now.
/datum/adventure_state/proc/spring_ambush(mob/living/somebody)
	for(var/mob/living/foe as anything in foes)
		if(!foe.lurking || foe.stat == DEAD)
			continue
		var/datum/ai_controller/goblin/home/controller = foe.ai_controller
		if(istype(controller))
			controller.jump_out()
			return
		var/mob/living/simple_animal/hostile/undead/dead = foe
		if(istype(dead))
			dead.come_to(get_turf(somebody))

#undef ROAD_REACH
#undef WAGON_GOODS
