// A camp beside the road (Adventure Mode): where the party stops in the wilds. The road goes
// by at the edge of a clearing, and in the middle of it a pot hangs over a fire with logs to
// sit on round it, bedding a little further off under the trees, and wood stacked near by.
// It is dusk when the party comes in, and night soon after.
//
// Its spots: "campfire", "fire seat", "camp bed", "camp wood", "camp watch": where one of the
// party keeps an eye on the road.

/// How far the road is drawn either way from the fire.
#define CAMP_REACH 22
/// Somebody within this range of the fire is in the camp.
#define CAMP_RANGE 6
/// How long the companions of a party keep the same place in it.
#define CAMP_SHIFT (4 MINUTES)

/datum/place_plan/camp
	/// The side of the fire the road goes by on: 1 or -1.
	var/hand

/datum/place_plan/camp/proc/lay()
	hand = dice.choose(list(-1, 1))
	var/near = dice.between(6, 7)
	var/from_side = hand * dice.between(3, 10)
	var/to_side = hand * dice.between(3, 12)
	blob(0, 0, 6, SITE_CLEARING, 0.25)
	tunnel(x_of(-reach, from_side), y_of(-reach, from_side), x_of(0, hand * near), y_of(0, hand * near), SITE_GROUND, 2, 25)
	tunnel(x_of(0, hand * near), y_of(0, hand * near), x_of(reach, to_side), y_of(reach, to_side), SITE_GROUND, 2, 25)
	// Feet have worn the grass away round the fire and on the way to it.
	tunnel(x_of(dice.between(-2, 1), hand * near), y_of(0, hand * near), 0, 0, SITE_GROUND, 1, 20)
	blob(0, 0, 2.4, SITE_GROUND, 0.35)
	set_mark(0, 0, SITE_BLOCKED)
	note("campfire", 0, 0)
	lay_seats()
	lay_beds()
	var/list/wood = clear_square(3, 4.5, -hand * 0.2, 70)
	if(wood)
		note("camp wood", wood[1], wood[2])
	// By the road, looking the way the party came.
	for(var/deep in -4 to 0)
		var/list/post = road_square(deep)
		if(post)
			note("camp watch", post[1], post[2], entry)
			break
	for(var/deep in -10 to 0)
		var/list/start = road_square(deep)
		if(start)
			note("arrival", start[1], start[2], turn(entry, 180))
			break

/// A square of the road so deep in, or null.
/datum/place_plan/camp/proc/road_square(deep)
	for(var/side in 3 to 14)
		if(mark_at(x_of(deep, hand * side), y_of(deep, hand * side)) == SITE_GROUND)
			return list(x_of(deep, hand * side), y_of(deep, hand * side))

/// Three or four logs round the fire, open towards the road.
/datum/place_plan/camp/proc/lay_seats()
	var/list/seats = list()
	var/amount = dice.between(3, 4)
	for(var/list/square as anything in dice.mixed(list(list(2, 0), list(-2, 0), list(0, 2), list(0, -2), list(2, 1), list(-2, -1), list(-1, 2), list(1, -2))))
		var/x = square[1]
		var/y = square[2]
		if(length(seats) >= amount)
			break
		if((x == x_of(0, 2 * hand) && x) || (y == y_of(0, 2 * hand) && y))
			continue
		var/crowded = FALSE
		for(var/list/other as anything in seats)
			crowded ||= max(abs(other[1] - x), abs(other[2] - y)) < 2
		if(crowded)
			continue
		seats += list(square)
		set_mark(x, y, SITE_HELD)
		note("fire seat", x, y, toward(x, y, 0, 0))

/// A square of the clearing between least and most from the fire, within so many degrees of
/// where side is: 1 towards the road, -1 away from it. Taken once it is given out.
/datum/place_plan/camp/proc/clear_square(least, most, side, spread)
	var/list/found = list()
	var/middle = arctan(x_of(0, side), y_of(0, side))
	for(var/y in -6 to 6)
		for(var/x in -6 to 6)
			var/out = sqrt(x * x + y * y)
			if(out < least || out > most || !(mark_at(x, y) in list(SITE_CLEARING, SITE_GROUND)))
				continue
			var/off = abs(SIMPLIFY_DEGREES(arctan(x, y) - middle))
			if(min(off, 360 - off) <= spread)
				found += list(list(x, y))
	var/list/square = dice.choose(found)
	if(square)
		set_mark(square[1], square[2], SITE_HELD)
	return square

/// Bedding on the side away from the road, each with room round it.
/datum/place_plan/camp/proc/lay_beds()
	for(var/n in 1 to 12)
		if(length(spots["camp bed"]) >= 4)
			return
		var/list/square = clear_square(3.2, 5.6, -hand, 85)
		if(!square)
			return
		var/crowded = FALSE
		for(var/list/other as anything in spots["camp bed"])
			crowded ||= max(abs(other[1] - square[1]), abs(other[2] - square[2])) < 2
		if(crowded)
			set_mark(square[1], square[2], SITE_CLEARING)
			continue
		note("camp bed", square[1], square[2], toward(square[1], square[2], 0, 0))

/datum/adventure_state/proc/build_camp()
	var/datum/place_plan/camp/plan = new(place_dice("camp"), clamp(room_round() - 2, 12, CAMP_REACH))
	plan.lay()
	var/datum/place_builder/camp/camp = new(src, plan)
	camp.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()
	return plan.reach

/datum/place_builder/camp

/datum/place_builder/camp/proc/build()
	lay_ground(/turf/open/floor/dirt/grass)
	state.at(0, 0).ChangeTurf(/turf/open/floor/dirt)
	var/obj/structure/campfire/lit/fire = state.put(/obj/structure/campfire/lit, 0, 0)
	var/obj/item/reagent_containers/glass/cooking_pot/pot = new(fire)
	pot.reagents.add_reagent(/datum/reagent/water, 15)
	fire.hang(pot)
	for(var/list/seat as anything in plan.spots["fire seat"])
		var/obj/structure/chair/log/log = state.put(/obj/structure/chair/log, seat[1], seat[2], seat[3])
		log.update_appearance()
	var/list/hides = list(/obj/item/stack/sheet/animalhide/goat, /obj/item/stack/sheet/animalhide/goat/blue, /obj/item/stack/sheet/animalhide/bear)
	var/list/beds = plan.spots["camp bed"]
	for(var/i in 1 to length(beds))
		var/obj/structure/bed/bedding/bed = state.put(/obj/structure/bed/bedding, beds[i][1], beds[i][2])
		bed.make_of(dice.choose(hides))
	for(var/list/wood as anything in plan.spots["camp wood"])
		for(var/n in 1 to dice.between(4, 6))
			drop(/obj/item/log, wood[1], wood[2], 0, 6)
	// A vegetable stew to put into the pot, in reach of the fire.
	for(var/list/square as anything in dice.mixed(list(list(1, 1), list(-1, 1), list(1, -1), list(-1, -1))))
		if(plan.mark_at(square[1], square[2]) != SITE_GROUND)
			continue
		for(var/path in list(/obj/item/growable/onion, /obj/item/growable/carrot, /obj/item/growable/carrot, /obj/item/growable/turnip))
			drop(path, square[1], square[2], 0, 9)
		break
	plant_woods()

// ---- the evening ----------------------------------------------------------------------

/datum/adventure_state
	/// The hour at a camp, or null anywhere else.
	var/datum/place_day/camp/camp_day
	/// The hour where nobody of the party's own kind lives.
	var/datum/place_day/hours

/// A party camps when the day is over.
/datum/place_day/camp
	minute = TOWN_DUSK + 1

/// What H, who comes along with the party, does while boss is in the camp: one of the
/// companions keeps an eye on the road and the others sit by the fire, and they take turns.
/// Returns TRUE when there is a camp to be in.
/datum/adventure_state/proc/camp_life(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/boss)
	var/list/hearth = plan_spot("campfire")
	if(!hearth || get_dist(boss, at(hearth[1], hearth[2])) > CAMP_RANGE || H.z != centre.z || storey_of(H))
		return FALSE
	var/list/plan = GLOB.fortress.adventure_place["plan"]["spots"]
	var/turn = companions.Find(H) + round(world.time / CAMP_SHIFT)
	if((H in companions) && length(companions) > 1 && !(turn % 2) && length(plan["camp watch"]))
		var/list/post = plan["camp watch"][1]
		H.buckled?.unbuckle_mob(H)
		if(H.loc == at(post[1], post[2]))
			H.setDir(post[3])
		else
			controller.queue_behavior(/datum/ai_behavior/adventure_take_place, at(post[1], post[2]))
		return TRUE
	if(istype(H.buckled, /obj/structure/chair/log))
		return TRUE
	for(var/list/spot as anything in plan["fire seat"])
		var/turf/T = at(spot[1], spot[2])
		var/obj/structure/chair/log/seat = storey_locate_at(/obj/structure/chair/log, T)
		if(!seat || seat.has_buckled_mobs() || seat.tilt || controller.has_failed(T))
			continue
		if(H.loc == T)
			seat.buckle_mob(H)
			H.setDir(seat.dir)
			return TRUE
		var/mob/living/other = storey_locate_at(/mob/living, T)
		if(other && other != H)
			continue
		controller.queue_behavior(/datum/ai_behavior/adventure_take_place, T)
		return TRUE
	return FALSE

/// Walks to a place of one's own.
/datum/ai_behavior/adventure_take_place
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM
	required_distance = 0
	action_cooldown = 0.5 SECONDS

/datum/ai_behavior/adventure_take_place/setup(datum/ai_controller/controller, turf/target)
	. = ..()
	controller.current_movement_target = target

/datum/ai_behavior/adventure_take_place/perform(delta_time, datum/ai_controller/dwarf/controller, turf/target)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	var/mob/living/other = storey_locate_at(/mob/living, target)
	if(H.loc == target || (other && other != H) || dwarf_ai_threat(H, 10))
		finish_action(controller, TRUE)

// ---- what stands in a camp ---------------------------------------------------------------

/// A trunk to sit on.
/obj/structure/chair/log
	name = "log seat"
	desc = "A trunk pulled up to the fire. It is dry on one side."
	icon = 'dwarfs/icons/items/components.dmi'
	icon_state = "log_large"
	materials = /datum/material/wood/pine
	max_integrity = 100
	resistance_flags = FLAMMABLE
	buildstacktype = null
	item_chair = null

/obj/structure/chair/log/Initialize()
	. = ..()
	if(!tilt) // it lies across the way somebody on it looks
		transform = turn(matrix(), 90)

/obj/structure/chair/log/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/// From behind it hides the legs of somebody on it, and nothing more: it has no back.
/obj/structure/chair/log/handle_layer()
	. = ..()
	pixel_y = base_pixel_y - (dir == NORTH && !tilt ? 9 : 0)

/obj/structure/chair/log/GetArmrest()
	return mutable_appearance()

/obj/structure/chair/log/examine(mob/user)
	. = ..()
	. += span_notice("An axe would make firewood of it.")

/obj/structure/chair/log/attackby(obj/item/I, mob/user, params)
	if(I.tool_behaviour != TOOL_AXE || user.a_intent == INTENT_HARM)
		return ..()
	to_chat(user, span_notice("You start cutting [src] up..."))
	if(I.use_tool(src, user, 5 SECONDS, volume = 50, used_skill = /datum/skill/logging) && !QDELETED(src) && !QDELETED(user))
		var/own_storey = storey_of(src)
		for(var/n in 1 to 3)
			storey_new(/obj/item/log, loc, own_storey)
		qdel(src)
	return TRUE

/// Hides spread out to sleep on.
/obj/structure/bed/bedding
	name = "bedding"
	desc = "Hides spread out on the ground, to sleep on."
	icon = 'dwarfs/icons/items/components.dmi'
	icon_state = "hide_goat_brown"
	layer = BELOW_OBJ_LAYER
	max_integrity = 40
	bolts = FALSE
	/// The hide it is made of.
	var/hide = /obj/item/stack/sheet/animalhide/goat

/obj/structure/bed/bedding/proc/make_of(path)
	var/obj/item/stack/sheet/animalhide/kind = path
	hide = path
	icon_state = initial(kind.icon_state)

/obj/structure/bed/bedding/examine(mob/user)
	. = ..()
	. += span_notice("Alt-click to roll it up.")

/obj/structure/bed/bedding/AltClick(mob/user)
	if(!isliving(user) || !user.canUseTopic(src, BE_CLOSE, NO_DEXTERITY, FALSE, TRUE) || has_buckled_mobs())
		return
	user.visible_message(span_notice("[user] rolls up [src]."), span_notice("You roll up [src]."))
	user.limb_lid(src, "pick up")
	user.put_in_hands(new hide(drop_location()))
	qdel(src)

#undef CAMP_REACH
#undef CAMP_RANGE
#undef CAMP_SHIFT
