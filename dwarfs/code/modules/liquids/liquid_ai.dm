// Loose water and magma for dwarves nobody plays: where they won't walk, how they get out of a flood, and
// the water they drink.

/// How many tiles somebody caught in a flood looks through for a dry one.
#define LIQUID_FLEE_REACH 150
/// The same in the middle of a lake.
#define LIQUID_SWIM_REACH 700

/// TRUE when nobody would step on T on storey for no reason: deep water, or magma of any kind.
/proc/liquid_shunned(turf/T, storey)
	var/lake = liquid_source_at(T, storey)
	if(lake)
		return lake == LIQUID_MAGMA || deep_water(T, storey)
	if(!length(GLOB.loose_liquids))
		return FALSE
	var/obj/effect/liquid/L = liquid_at(T, storey)
	return L && !L.is_frozen() && (L.depth >= LIQUID_DEEP || L.kind == LIQUID_MAGMA) && !liquid_bridged(T, storey)

/// Sends H out of deep water or magma. Returns TRUE when it is on its way.
/proc/dwarf_ai_leave_liquid(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(H.swim_told > 1) // too tired to follow anybody across
		H.may_swim = FALSE
	if(!isturf(H.loc) || H.buckled || H.may_swim || !liquid_shunned(H.loc, storey_of(H)))
		return FALSE
	var/list/spot = dwarf_ai_dry_spot(H)
	if(!spot)
		return FALSE
	if(H.resting)
		H.set_resting(FALSE, TRUE)
	controller.blackboard["dwarf_target_storey"] = spot[2]
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/leave_liquid, spot[1])
	return TRUE

/// The nearest tile H can walk to that is not wet, as list(turf, storey), or null.
/proc/dwarf_ai_dry_spot(mob/living/carbon/human/H)
	var/list/tiles = list(H.loc)
	var/list/storeys = list(storey_of(H))
	var/list/seen = alist()
	seen["[storeys[1]]"] = alist(H.loc = TRUE)
	var/reach = liquid_source_at(H.loc, storeys[1]) ? LIQUID_SWIM_REACH : LIQUID_FLEE_REACH
	for(var/i = 1, i <= length(tiles) && i <= reach, i++)
		var/turf/here = tiles[i]
		var/at = storeys[i]
		if(i > 1 && !liquid_covers(here, at, 2))
			return list(here, at)
		for(var/dir in GLOB.cardinals)
			var/turf/next = get_step(here, dir)
			if(!next)
				continue
			var/next_storey = GLOB.storey_pieces_count ? storey_step_from(at, here, next) : at
			var/key = "[next_storey]"
			if(seen[key]?[next] || !dwarf_ai_can_step(H, here, next, at, next_storey))
				continue
			if(!seen[key])
				seen[key] = alist()
			seen[key][next] = TRUE
			tiles += next
			storeys += next_storey

/datum/ai_behavior/dwarf_need/leave_liquid
	required_distance = 0

/datum/ai_behavior/dwarf_need/leave_liquid/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	return !liquid_shunned(H.loc, storey_of(H))

/// The nearest loose water within reach that H can drink, closer than nearer_than, or null.
/proc/dwarf_ai_loose_water(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, reach, nearer_than = INFINITY)
	RETURN_TYPE(/obj/effect/liquid)
	var/storey = storey_of(H)
	var/best = min(reach + 1, nearer_than)
	for(var/turf/T in GLOB.loose_liquids)
		var/distance = get_dist(H, T)
		if(T.z != H.z || distance >= best)
			continue
		var/obj/effect/liquid/L = liquid_at(T, storey)
		if(!L || L.kind != LIQUID_WATER || L.depth < 2 || L.is_frozen() || controller.has_failed(L))
			continue
		best = distance
		. = L

#undef LIQUID_FLEE_REACH
#undef LIQUID_SWIM_REACH
