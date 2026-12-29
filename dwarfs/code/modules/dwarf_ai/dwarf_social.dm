// Dwarf AI, phase 6: social life. A dwarf the AI runs goes out when it has nothing
// to do, and even leaves its work once it has gone too long without:
// - it prays in a temple whenever it may pray again (locations.dm), then
// - it spends a while in a furnished tavern, where the company cheers it and the
//   others it meets there grow closer to it twice as fast (relationships.dm).
// Visiting performers and travellers in taverns are in fortress/visitors.dm.

#define BB_DWARF_SOCIAL_AT "dwarf_social_at"
#define BB_DWARF_SOCIAL_KIND "dwarf_social_kind"
#define BB_DWARF_TAVERN_UNTIL "dwarf_tavern_until"
#define BB_DWARF_TAVERN_ACT_AT "dwarf_tavern_act_at"
/// A working dwarf drops its work to go out after this long without.
#define DWARF_SOCIAL_OVERDUE (30 MINUTES)
/// An idle dwarf goes out at most this often.
#define DWARF_SOCIAL_REST (5 MINUTES)
/// How long a dwarf stays in the tavern.
#define DWARF_TAVERN_STAY (3 MINUTES)
/// Pause between tavern chats, sips, or seat checks while relaxing.
#define DWARF_TAVERN_ACT_DELAY (15 SECONDS)

/// An unoccupied chair on T on storey, or null.
/proc/dwarf_ai_free_chair_at(turf/T, storey = 0)
	var/obj/structure/chair/C = storey_locate_at(/obj/structure/chair, T, storey)
	return (C && !length(C.buckled_mobs)) ? C : null

/// A free tile inside location S that H can walk to on its own storey (preferring free chairs in a tavern), or null.
/proc/dwarf_ai_spot_in(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/stockpile/S)
	if(S.z != H.z)
		return null
	var/list/seats = list()
	var/list/spots = list()
	for(var/turf/T as anything in S.turfs())
		if(get_dist(H, T) > 40 || controller.has_failed(T))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, T, S.storey))
			continue
		if(!storey_floor_at(T, S.storey) || T.is_blocked_turf(TRUE, H, storey = S.storey))
			continue
		if(S.kind == FORTRESS_TAVERN && dwarf_ai_free_chair_at(T, S.storey))
			seats += T
		spots += T
	if(length(seats))
		return pick(seats)
	return length(spots) ? pick(spots) : null

/// In-place tavern relaxation while H is staying in tavern (never queues movement behaviors).
/proc/dwarf_ai_tavern_idle(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/stockpile/tavern)
	if(world.time < controller.blackboard[BB_DWARF_TAVERN_ACT_AT])
		return
	controller.blackboard[BB_DWARF_TAVERN_ACT_AT] = world.time + DWARF_TAVERN_ACT_DELAY
	var/datum/fortress_state/fort = GLOB.fortress
	var/s = storey_of(H)
	if(!H.buckled)
		var/obj/structure/chair/here_chair = dwarf_ai_free_chair_at(get_turf(H), s)
		if(!here_chair)
			for(var/direction in shuffle(GLOB.cardinals))
				var/turf/adj = get_step(H, direction)
				if(adj && tavern.contains(adj, s) && !adj.is_blocked_turf(TRUE, H, storey = s))
					here_chair = dwarf_ai_free_chair_at(adj, s)
					if(here_chair)
						H.Move(adj, direction)
						break
		if(here_chair && get_turf(H) == get_turf(here_chair) && !length(here_chair.buckled_mobs))
			here_chair.buckle_mob(H, check_loc = FALSE)
	if(H.hydration < HYDRATION_LEVEL_NORMAL)
		for(var/obj/structure/barrel/B in range(1, H))
			if(!same_storey(H, B) || dwarf_ai_drink_quality(B.reagents) <= 0)
				continue
			if(!B.open)
				B.open = TRUE
				B.reagents.flags = OPENCONTAINER
				B.update_appearance()
			if(B.reagents.trans_to(H, 10, transfered_by = H, methods = INGEST) > 0)
				B.update_appearance()
				H.limb_touch(B)
				H.visible_message(span_notice("[H] draws a drink from [B]."))
				return
	for(var/mob/living/carbon/human/other in range(2, H))
		if(other == H || other.stat != CONSCIOUS || !same_storey(H, other))
			continue
		if(relationship_dwarf(other) && fort.fortress_chat(H, other))
			H.face_atom(other)
			H.visible_message(span_notice("[H] talks with [other] over a rest in [tavern.name]."), ignored_mobs = list(H, other))
			H.limbs_chat(other)
			return
		if(other in fort.visitors)
			H.face_atom(other)
			H.limb_aside("nod")
			return

/// Chooses an outing for H. With overdue_only, only when it has gone too long
/// without one. Returns TRUE when H is busy with one, including sitting in a tavern.
/proc/dwarf_ai_social(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, overdue_only = FALSE)
	var/datum/fortress_state/fort = GLOB.fortress
	if(world.time < controller.blackboard[BB_DWARF_TAVERN_UNTIL])
		var/datum/stockpile/in_tavern = fort.location_at(get_turf(H), storey_of(H), FORTRESS_TAVERN)
		if(in_tavern)
			dwarf_ai_tavern_idle(H, controller, in_tavern)
			return TRUE
		controller.blackboard[BB_DWARF_TAVERN_UNTIL] = 0
	if(istype(H.buckled, /obj/structure/chair))
		H.buckled.unbuckle_mob(H)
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
	var/obj/structure/chair/chair = dwarf_ai_free_chair_at(get_turf(H), storey_of(H))
	if(chair)
		chair.buckle_mob(H, check_loc = FALSE)
	controller.blackboard[BB_DWARF_TAVERN_UNTIL] = world.time + DWARF_TAVERN_STAY
	controller.blackboard[BB_DWARF_TAVERN_ACT_AT] = world.time + DWARF_TAVERN_ACT_DELAY
	return TRUE

#undef BB_DWARF_SOCIAL_AT
#undef BB_DWARF_SOCIAL_KIND
#undef BB_DWARF_TAVERN_UNTIL
#undef BB_DWARF_TAVERN_ACT_AT
#undef DWARF_SOCIAL_OVERDUE
#undef DWARF_SOCIAL_REST
#undef DWARF_TAVERN_STAY
#undef DWARF_TAVERN_ACT_DELAY
