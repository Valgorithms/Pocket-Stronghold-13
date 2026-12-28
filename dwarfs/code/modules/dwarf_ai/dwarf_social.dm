// Dwarf AI, phase 6: social life. A dwarf the AI runs goes out when it has nothing
// to do, and even leaves its work once it has gone too long without:
// - it prays in a temple whenever it may pray again (locations.dm), then
// - it spends a while in a furnished tavern, where the company cheers it and the
//   others it meets there grow closer to it twice as fast (relationships.dm).
// Visiting performers and travellers in taverns are in fortress/visitors.dm.

#define BB_DWARF_SOCIAL_AT "dwarf_social_at"
#define BB_DWARF_SOCIAL_KIND "dwarf_social_kind"
#define BB_DWARF_TAVERN_UNTIL "dwarf_tavern_until"
/// A working dwarf drops its work to go out after this long without.
#define DWARF_SOCIAL_OVERDUE (30 MINUTES)
/// An idle dwarf goes out at most this often.
#define DWARF_SOCIAL_REST (5 MINUTES)
/// How long a dwarf stays in the tavern.
#define DWARF_TAVERN_STAY (3 MINUTES)

/// A free tile inside location S that H can walk to on its own storey, or null.
/proc/dwarf_ai_spot_in(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/stockpile/S)
	if(S.z != H.z)
		return null
	var/list/spots = list()
	for(var/turf/T as anything in S.turfs())
		if(get_dist(H, T) > 40 || controller.has_failed(T))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, T, S.storey))
			continue
		if(!storey_floor_at(T, S.storey) || T.is_blocked_turf(TRUE, H, storey = S.storey))
			continue
		spots += T
	return length(spots) ? pick(spots) : null

/// Chooses an outing for H. With overdue_only, only when it has gone too long
/// without one. Returns TRUE when H is busy with one, including sitting in a tavern.
/proc/dwarf_ai_social(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, overdue_only = FALSE)
	var/datum/fortress_state/fort = GLOB.fortress
	if(world.time < controller.blackboard[BB_DWARF_TAVERN_UNTIL])
		if(fort.location_at(get_turf(H), storey_of(H), FORTRESS_TAVERN))
			return TRUE
		controller.blackboard[BB_DWARF_TAVERN_UNTIL] = 0
	var/last = controller.blackboard[BB_DWARF_SOCIAL_AT] || 0
	if(world.time < last + (overdue_only ? DWARF_SOCIAL_OVERDUE : DWARF_SOCIAL_REST))
		return FALSE
	// Whether or not there is anywhere to go, look again only after a rest.
	controller.blackboard[BB_DWARF_SOCIAL_AT] = world.time
	var/turf/spot
	if(fort.prayer_ready(H))
		for(var/datum/stockpile/S as anything in fort.stockpiles)
			if(S.kind == FORTRESS_TEMPLE)
				spot = dwarf_ai_spot_in(H, controller, S)
				if(spot)
					controller.blackboard[BB_DWARF_SOCIAL_KIND] = FORTRESS_TEMPLE
					controller.blackboard["dwarf_target_storey"] = S.storey
					controller.queue_behavior(/datum/ai_behavior/dwarf_need/visit, spot)
					return TRUE
	for(var/datum/stockpile/S as anything in fort.stockpiles)
		if(S.kind == FORTRESS_TAVERN && S.tavern_furnished())
			spot = dwarf_ai_spot_in(H, controller, S)
			if(spot)
				controller.blackboard[BB_DWARF_SOCIAL_KIND] = FORTRESS_TAVERN
				controller.blackboard["dwarf_target_storey"] = S.storey
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/visit, spot)
				return TRUE
	// Nowhere to go: an idle dwarf chats with a neighbour on the same tile or next to it.
	for(var/mob/living/carbon/human/other in range(1, H))
		if(other != H && relationship_dwarf(other) && same_storey(H, other))
			if(fort.fortress_chat(H, other))
				H.visible_message(span_notice("[H] talks with [other]."), ignored_mobs = list(H, other))
				H.limbs_chat(other)
			break
	return FALSE

/// Walks onto a tile of a temple or tavern, then prays or settles in.
/datum/ai_behavior/dwarf_need/visit
	required_distance = 0

/datum/ai_behavior/dwarf_need/visit/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/datum/fortress_state/fort = GLOB.fortress
	if(controller.blackboard[BB_DWARF_SOCIAL_KIND] == FORTRESS_TEMPLE)
		var/result = fort.pray(H)
		if(istext(result))
			return FALSE
		H.visible_message(span_notice("[H] bows [H.p_their()] head in prayer."))
		H.limb_work_for("pray", 4 SECONDS)
		return TRUE
	if(controller.blackboard[BB_DWARF_SOCIAL_KIND] == FORTRESS_LIBRARY)
		return !!fort.library_here(H)
	if(!fort.location_at(T, storey_of(H), FORTRESS_TAVERN))
		return FALSE
	controller.blackboard[BB_DWARF_TAVERN_UNTIL] = world.time + DWARF_TAVERN_STAY
	return TRUE

#undef BB_DWARF_SOCIAL_AT
#undef BB_DWARF_SOCIAL_KIND
#undef BB_DWARF_TAVERN_UNTIL
#undef DWARF_SOCIAL_OVERDUE
#undef DWARF_SOCIAL_REST
#undef DWARF_TAVERN_STAY
