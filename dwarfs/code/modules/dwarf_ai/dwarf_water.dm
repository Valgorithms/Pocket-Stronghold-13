// Dwarf AI, hauling: water for the winter. When the water on the surface freezes nobody can drink from it, so the
// dwarves keep the barrels in the overseer's larders full (and the smith's): with a bucket, a flask or whatever else they have.

/// A barrel with more room than this gets more water.
#define WATER_BARREL_ROOM 40
/// A vessel is worth the way with so much in it.
#define WATER_WORTH_IT 20
/// Who takes a barrel on keeps the others off it for this long.
#define WATER_CLAIM (90 SECONDS)
/// How long a dwarf that found nothing to do here waits before it looks again.
#define WATER_LOOK (20 SECONDS)
/// How far from the stairs they fetch water, and how often the overseer looks where the nearest is.
#define WATER_RANGE 40
#define WATER_SEARCH (2 MINUTES)

/datum/overseer
	/// The water nearest the stairs that isn't frozen, or null, and when to look again.
	var/tmp/turf/open/water/water_near
	var/tmp/next_water_look = 0

/// The barrels for water in the overseer's rooms: those in the larders to drink from, and the smith's to cool hot iron in.
/datum/overseer/proc/water_barrels(list/plans = list("larder", "smithy"))
	. = list()
	for(var/datum/overseer_room/room as anything in rooms)
		if(!(room.plan in plans) || room.stage == OVERSEER_DIGGING)
			continue
		for(var/list/thing in overseer_plans()[room.plan]["things"])
			var/obj/structure/barrel/barrel = storey_locate_at(/obj/structure/barrel, room_spot(room, thing[2], thing[3]), room.storey)
			if(barrel)
				. += barrel

/// Those of them with hardly a drop in.
/datum/overseer/proc/dry_barrels(list/plans)
	. = list()
	for(var/obj/structure/barrel/B as anything in water_barrels(plans))
		if(B.reagents.total_volume < WATER_WORTH_IT)
			. += B

/// The water they fetch from, or null when there is none, or it is frozen.
/datum/overseer/proc/open_water()
	RETURN_TYPE(/turf/open/water)
	if(istype(water_near) && !water_near.frozen)
		return water_near
	if(world.time < next_water_look)
		return null
	next_water_look = world.time + WATER_SEARCH
	water_near = null
	var/turf/centre = locate(x0, y0, z0)
	var/best = INFINITY
	for(var/turf/open/water/W in RANGE_TURFS(WATER_RANGE, centre))
		var/dist = get_dist(W, centre)
		if(dist < best && !W.frozen)
			best = dist
			water_near = W
	return water_near

/// TRUE when nothing but water is in R.
/proc/dwarf_ai_only_water(datum/reagents/R)
	for(var/datum/reagent/reagent as anything in R?.reagent_list)
		if(!istype(reagent, /datum/reagent/water))
			return FALSE
	return TRUE

/// Fetches water for a barrel that has room. Returns TRUE when it queued something for H.
/proc/dwarf_ai_lay_in_water(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/overseer/overseer = GLOB.fortress?.overseer
	if(!overseer?.enabled || isnull(overseer.x0) || world.time < controller.blackboard["dwarf_next_water"])
		return FALSE
	controller.blackboard["dwarf_next_water"] = world.time + WATER_LOOK
	var/obj/structure/barrel/barrel
	// Without a drop in the smith's no tool is ever finished: that one comes first.
	var/list/smiths = overseer.dry_barrels(list("smithy"))
	for(var/obj/structure/barrel/B as anything in smiths | overseer.water_barrels())
		if(B.reagents.maximum_volume - B.reagents.total_volume >= WATER_BARREL_ROOM && dwarf_ai_only_water(B.reagents) && dwarf_ai_compost_near(H, controller, B))
			barrel = B
			break
	if(!barrel)
		return FALSE
	var/obj/item/reagent_containers/glass/full
	var/obj/item/reagent_containers/glass/vessel
	for(var/obj/item/reagent_containers/glass/C in H.held_items + dwarf_ai_stowed_items(H))
		if(!dwarf_ai_water_vessel(C) || controller.has_failed(C))
			continue
		if(C.reagents.total_volume >= WATER_WORTH_IT)
			full = C
		else
			vessel = C
	var/atom/water = overseer.open_water()
	// In winter the smith gets some of what there is to drink.
	if(!water && (barrel in smiths))
		for(var/obj/structure/barrel/B as anything in overseer.water_barrels(list("larder")))
			if(B.reagents.total_volume >= WATER_BARREL_ROOM * 2 && dwarf_ai_only_water(B.reagents) && !controller.has_failed(B))
				water = B
				break
	// A bucket holds more than one scoop: whoever stands at the water fills it up.
	if(full && isturf(water) && !storey_of(H) && get_dist(H, water) <= 1 && full.reagents.maximum_volume - full.reagents.total_volume >= WATER_WORTH_IT && !controller.has_failed(water))
		vessel = full
		full = null
	if(full)
		controller.blackboard["dwarf_next_water"] = 0
		controller.blackboard["dwarf_bench_item"] = WEAKREF(full)
		GLOB.fortress.claim_work(H, barrel, WATER_CLAIM)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_pour_in, barrel)
		return TRUE
	if(!water || controller.has_failed(water) || get_dist(H, water) > DWARF_AI_PATH_RANGE)
		return FALSE
	if(!vessel)
		var/best = INFINITY
		for(var/obj/item/reagent_containers/glass/C in dwarf_ai_supply_candidates(H))
			if(!dwarf_ai_water_vessel(C) || C.reagents.total_volume >= WATER_WORTH_IT || !dwarf_ai_item_accessible(H, controller, C, TRUE))
				continue
			// The bigger one is worth a longer way.
			var/dist = dwarf_ai_storey_dist(H, C) - C.reagents.maximum_volume / 5
			if(dist < best)
				best = dist
				vessel = C
		if(!vessel)
			return FALSE
		controller.blackboard["dwarf_next_water"] = 0
		GLOB.fortress.claim_work(H, barrel, WATER_CLAIM)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, vessel)
		return TRUE
	controller.blackboard["dwarf_next_water"] = 0
	controller.blackboard["dwarf_bench_item"] = WEAKREF(vessel)
	GLOB.fortress.claim_work(H, barrel, WATER_CLAIM)
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_fill_water, water)
	return TRUE

/// TRUE for something water can be carried in, with nothing else in it.
/proc/dwarf_ai_water_vessel(obj/item/reagent_containers/glass/C)
	if(istype(C, /obj/item/reagent_containers/glass/sack) || !C.reagents || C.reagents.maximum_volume < WATER_BARREL_ROOM)
		return FALSE
	return dwarf_ai_only_water(C.reagents) && C.is_drainable()

#undef WATER_BARREL_ROOM
#undef WATER_WORTH_IT
#undef WATER_CLAIM
#undef WATER_LOOK
#undef WATER_RANGE
#undef WATER_SEARCH
