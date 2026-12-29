// Unplayed dwarves feed those who can't feed themselves.
//
// - Somebody in a hospital bed, on a surgery table, in chains, knocked out or without a leg to
//   stand on is brought food and drink as soon as they are hungry or thirsty. Everybody else is
//   when they are starving or parched, because until then they look for it themselves.
// - A dwarf has to see them for it, but the whole fortress knows who lies in its hospital beds
//   and who sits in its chains.
// - Drink goes to them in whatever holds some, or in a bucket, cup or the like that is filled on
//   the way. Children get no alcohol.
// - One dwarf at a time looks after each of them, and they wait for the one that is on its way.
//   Players are fed too, and only have to stand still for it.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define BB_DWARF_FOR_CHILD "dwarf_for_child"
#define AID_FOOD "food"
#define AID_DRINK "drink"
#define AID_SIGHT 18
/// How far off somebody in a hospital bed or in chains is still looked after.
#define AID_KNOWN_SIGHT 32
/// How long somebody is left to the dwarf that set out to feed them, unless it goes on with it.
#define AID_CLAIM (30 SECONDS)
/// Within this many tiles of whoever brings them something, an unplayed dwarf waits for it.
#define AID_WAIT_RANGE 12
/// How long a dwarf that found nothing to bring doesn't look for it again.
#define AID_BARE_TIME (20 SECONDS)
#define AID_MOUTHFUL_TIME (2 SECONDS)
#define AID_MOUTHFULS 12
/// How much of a drink goes down at once.
#define AID_GULP 5
/// How much is drawn from a barrel for somebody.
#define AID_DRAUGHT 40
#define AID_WATER_RANGE 30

/mob/living/carbon/human
	/// The dwarf that is bringing this one food or drink, and until when it is left to them.
	var/tmp/datum/weakref/feeder
	var/tmp/feeder_until = 0

/datum/mood_event/was_fed
	mood_change = 3
	timeout = 10 MINUTES

/datum/mood_event/was_fed/add_effects(name)
	description = span_nicegreen("[name || "Somebody"] fed me when I couldn't help myself.\n")

/// TRUE when M can't go and get food or drink.
/proc/dwarf_ai_cannot_feed_self(mob/living/carbon/human/M)
	if(M.stat != CONSCIOUS || !M.usable_legs)
		return TRUE
	if(istype(M.buckled, /obj/structure/bed/hospital) || istype(M.buckled, /obj/structure/restraint))
		return TRUE
	return M.resting && !!storey_locate(/obj/structure/table/optable, M.loc, M)

/// What M has to be brought, most urgent first, as a list of AID_DRINK and AID_FOOD. begun: somebody
/// is feeding M already, and goes on until M can get about again.
/proc/dwarf_ai_aid_needs(mob/living/carbon/human/M, begun = FALSE)
	. = list()
	if(HAS_TRAIT(M, TRAIT_NOHUNGER))
		return
	var/helpless = begun || dwarf_ai_cannot_feed_self(M)
	if(M.hydration < (helpless ? HYDRATION_LEVEL_THIRSTY : HYDRATION_LEVEL_DEHYDRATED))
		. += AID_DRINK
	// What is in the stomach counts, or somebody just fed would be fed again.
	if(M.get_fullness() < (helpless ? NUTRITION_LEVEL_HUNGRY : NUTRITION_LEVEL_STARVING))
		. += AID_FOOD

/// TRUE when H could go and feed M, whether or not M needs it.
/proc/dwarf_ai_may_feed(mob/living/carbon/human/H, mob/living/carbon/human/M)
	if(QDELETED(M) || M == H || M.stat == DEAD || !isturf(M.loc) || M.z != H.z || M.beast_form || M.snatched || M.marching)
		return FALSE
	if(M.asleep_since) // It wakes by itself, and eats then.
		return FALSE
	if(M.feeder_until > world.time && !IS_WEAKREF_OF(H, M.feeder))
		return FALSE
	if(M.carer_until > world.time || M.is_mouth_covered()) // A doctor is at work on them.
		return FALSE
	if(GLOB.fortress?.get_breakdown_kind(M) == STRESS_BREAKDOWN_BERSERK)
		return FALSE
	return !GLOB.fortress || GLOB.fortress.burrow_allows_tile(H, M.loc, storey_of(M))

/// TRUE when H knows how M is: it sees them, or they lie in the hospital or sit in chains.
/proc/dwarf_ai_knows_of(mob/living/carbon/human/H, mob/living/carbon/human/M)
	var/distance = get_dist(H, M)
	if(istype(M.buckled, /obj/structure/bed/hospital) || istype(M.buckled, /obj/structure/restraint))
		return distance <= AID_KNOWN_SIGHT && dwarf_ai_storey_near(H, M)
	return distance <= AID_SIGHT && same_storey(H, M) && storey_line_clear(H.loc, M.loc, storey_of(H), list())

/// TRUE while M should stay where it is, because somebody near is bringing it something.
/proc/dwarf_ai_waits_for_food(mob/living/carbon/human/M)
	if(M.feeder_until <= world.time)
		return FALSE
	var/mob/living/carbon/human/H = M.feeder?.resolve()
	return H && H.stat == CONSCIOUS && same_storey(H, M) && get_dist(H, M) <= AID_WAIT_RANGE

/// Has H look after somebody who is starving or parched. TRUE when it went to do something about it.
/proc/dwarf_ai_feed_others(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(world.time < controller.blackboard["dwarf_feed_next"] || !isturf(H.loc))
		return FALSE
	var/list/hungry = list()
	for(var/mob/living/carbon/human/M as anything in GLOB.dwarf_list)
		if(!dwarf_ai_may_feed(H, M) || controller.has_failed(M))
			continue
		var/begun = M.feeder_until > world.time // by H, or it may not feed M
		if(!begun && dwarf_ai_running(M) && M.ai_controller.blackboard[BB_DWARF_BUSY_UNTIL] > world.time)
			continue // eating, most likely
		if(length(dwarf_ai_aid_needs(M, begun)) && dwarf_ai_knows_of(H, M))
			hungry[M] = begun ? -1 : get_dist(H, M)
	if(!length(hungry))
		return FALSE
	sortTim(hungry, GLOBAL_PROC_REF(cmp_numeric_asc), associative = TRUE)
	for(var/mob/living/carbon/human/M as anything in hungry)
		for(var/need in dwarf_ai_aid_needs(M, hungry[M] < 0))
			if(need == AID_DRINK ? dwarf_ai_bring_drink(H, controller, M) : dwarf_ai_bring_food(H, controller, M))
				M.feeder = WEAKREF(H)
				M.feeder_until = world.time + AID_CLAIM
				return TRUE
	controller.blackboard["dwarf_feed_next"] = world.time + AID_BARE_TIME
	return FALSE

/proc/dwarf_ai_bring_food(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/M)
	return dwarf_ai_with_tool(H, controller, dwarf_ai_find_food(H, controller), /datum/ai_behavior/dwarf_need/feed_other, M)

/// H fetches a drink for M, or something to carry one in and then the drink, or goes to give it.
/proc/dwarf_ai_bring_drink(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/M)
	var/child = M.is_child()
	var/obj/item/cup = dwarf_ai_carried_drink(H, child)
	if(cup)
		return dwarf_ai_with_tool(H, controller, cup, /datum/ai_behavior/dwarf_need/feed_other, M)
	controller.blackboard[BB_DWARF_FOR_CHILD] = child
	var/atom/drink = dwarf_ai_find_drink(H, controller)
	var/obj/item/vessel
	if(!isitem(drink))
		drink ||= dwarf_ai_known_water(H, controller)
		vessel = drink && dwarf_ai_find_vessel(H, controller)
		if(!vessel) // Nothing to carry it in, but maybe there is some in a cup further off.
			drink = dwarf_ai_find(H, controller, /obj/item/reagent_containers)
	controller.blackboard[BB_DWARF_FOR_CHILD] = FALSE
	if(!drink)
		return FALSE
	if(!vessel)
		return dwarf_ai_with_tool(H, controller, drink, /datum/ai_behavior/dwarf_need/feed_other, M)
	return dwarf_ai_with_tool(H, controller, vessel, /datum/ai_behavior/dwarf_need/fill_vessel, drink)

/// A drink that H has on them and M may have, or null.
/proc/dwarf_ai_carried_drink(mob/living/carbon/human/H, child)
	RETURN_TYPE(/obj/item)
	for(var/obj/item/I as anything in H.held_items + dwarf_ai_stowed_items(H))
		if(I && dwarf_ai_is_drink_vessel(I) && !(child && child_refuses_drink(I)))
			return I

/// TRUE for something empty that a drink can be carried in.
/proc/dwarf_ai_is_empty_vessel(obj/item/I)
	var/static/list/kinds = typecacheof(list(
		/obj/item/reagent_containers/glass/bucket,
		/obj/item/reagent_containers/glass/cup,
		/obj/item/reagent_containers/glass/flagon,
		/obj/item/reagent_containers/glass/flask,
		/obj/item/reagent_containers/glass/jug,
		/obj/item/reagent_containers/glass/waterskin))
	return I && is_type_in_typecache(I, kinds) && I.is_refillable() && !I.reagents.total_volume

/// The nearest empty vessel, on H or within reach, or null.
/proc/dwarf_ai_find_vessel(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/obj/item)
	for(var/obj/item/I as anything in H.held_items + dwarf_ai_stowed_items(H))
		if(dwarf_ai_is_empty_vessel(I))
			return I
	var/best = INFINITY
	for(var/atom/movable/thing as anything in dwarf_ai_supply_candidates(H, AID_SIGHT))
		var/distance = dwarf_ai_storey_dist(H, thing)
		if(distance >= best)
			continue
		for(var/obj/item/I in istype(thing, /obj/structure/closet/crate) ? thing.contents : list(thing))
			if(dwarf_ai_is_empty_vessel(I) && dwarf_ai_item_accessible(H, controller, I, TRUE))
				best = distance
				. = I
				break

/// Open water near the fortress's home place that H doesn't see from here, or null.
/proc/dwarf_ai_known_water(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/turf)
	var/atom/home = GLOB.fortress && dwarf_ai_home(H)
	if(!home)
		return null
	for(var/turf/open/water/W in GLOB.fortress.water_near(get_turf(home)))
		if(!W.frozen && get_dist(H, W) <= AID_WATER_RANGE && dwarf_ai_storey_near(H, W) && !controller.has_failed(W) && GLOB.fortress.burrow_allows_tile(H, W, 0))
			return W

// ---- filling something ----

/datum/ai_behavior/dwarf_need/fill_vessel/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/source)
	var/obj/item/vessel
	for(var/obj/item/I as anything in H.held_items + dwarf_ai_stowed_items(H))
		if(dwarf_ai_is_empty_vessel(I))
			vessel = I
			break
	if(!vessel || !same_storey(H, source) || !dwarf_ai_wield(H, vessel))
		return FALSE
	H.a_intent = INTENT_HELP
	H.face_atom(source)
	H.limb_use(source, vessel)
	var/obj/structure/barrel/barrel = source
	if(istype(barrel))
		if(dwarf_ai_drink_quality(barrel.reagents) <= 0)
			return FALSE
		if(!barrel.open)
			barrel.open = TRUE
			barrel.reagents.flags = OPENCONTAINER
		barrel.reagents.trans_to(vessel, AID_DRAUGHT, transfered_by = H)
		barrel.update_appearance()
	else
		source.attackby(vessel, H)
	vessel.update_appearance()
	if(!vessel.reagents.total_volume)
		return FALSE
	H.visible_message(span_notice("[H] fills [vessel]."))
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 2 SECONDS
	return TRUE

// ---- feeding somebody ----

/datum/ai_behavior/dwarf_need/feed_other/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/M)
	return dwarf_ai_may_feed(H, M) && length(dwarf_ai_aid_needs(M, TRUE))

/datum/ai_behavior/dwarf_need/feed_other/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/M)
	if(!same_storey(H, M))
		return FALSE
	for(var/need in dwarf_ai_aid_needs(M, TRUE))
		var/obj/item/thing
		if(need == AID_DRINK)
			thing = dwarf_ai_carried_drink(H, M.is_child())
		else
			for(var/obj/item/I as anything in H.held_items + dwarf_ai_stowed_items(H))
				if(I && dwarf_ai_is_edible(I) && (!thing || dwarf_ai_is_meal(I)))
					thing = I
		if(!thing || !dwarf_ai_wield(H, thing))
			continue
		var/time = AID_MOUTHFUL_TIME * AID_MOUTHFULS + 5 SECONDS
		M.feeder = WEAKREF(H)
		M.feeder_until = world.time + time
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + time
		if(dwarf_ai_running(M)) // It stops what it was going to do.
			M.ai_controller.CancelActions()
		INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_feeding), H, controller, M, thing, need)
		return TRUE
	return FALSE

/// H gives M mouthfuls of thing until M has had enough or it is gone. Lets the planner go on after.
/// Returns how many went down.
/proc/dwarf_ai_run_feeding(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/M, obj/item/thing, need)
	. = 0
	H.a_intent = INTENT_HELP
	H.face_atom(M)
	H.visible_message(span_notice("[H] [need == AID_DRINK ? "holds [thing] to [M]'s lips" : "feeds [M] [thing]"]."), ignored_mobs = M)
	to_chat(M, span_notice("[H] [need == AID_DRINK ? "holds [thing] to your lips" : "feeds you [thing]"]."))
	while(. < AID_MOUTHFULS)
		if(!do_mob(H, M, AID_MOUTHFUL_TIME, progress = FALSE))
			break
		if(H.stat != CONSCIOUS || dwarf_ai_threat(H))
			break
		if(QDELETED(thing) || !(thing in H.held_items) || M.stat == DEAD || !H.Adjacent(M) || !same_storey(H, M) || M.is_mouth_covered())
			break
		if(!(need == AID_DRINK ? dwarf_ai_give_gulp(H, M, thing) : dwarf_ai_give_bite(H, M, thing)))
			break
		.++
		if(need == AID_DRINK ? M.hydration >= HYDRATION_LEVEL_NORMAL : M.get_fullness() >= NUTRITION_LEVEL_FED)
			break
	if(!QDELETED(M))
		if(.)
			SEND_SIGNAL(M, COMSIG_ADD_MOOD_EVENT, "was_fed", /datum/mood_event/was_fed, null, null, H.real_name)
			M.feeder_until = world.time + 5 SECONDS // It may go on with the other need.
		else
			M.feeder_until = 0
	if(!QDELETED(controller))
		if(!. && !QDELETED(M))
			controller.note_failed(M)
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/proc/dwarf_ai_give_gulp(mob/living/carbon/human/H, mob/living/carbon/human/M, obj/item/reagent_containers/cup)
	if(dwarf_ai_drink_quality(cup.reagents) <= 0 || !cup.reagents.trans_to(M, AID_GULP, transfered_by = H, methods = INGEST))
		return FALSE
	cup.update_appearance()
	playsound(M, 'sound/items/drink.ogg', rand(10, 50), TRUE)
	return TRUE

/proc/dwarf_ai_give_bite(mob/living/carbon/human/H, mob/living/carbon/human/M, obj/item/food)
	var/datum/component/edible/edible = food.GetComponent(/datum/component/edible)
	return edible && !food.rotten && food.reagents?.total_volume && edible.TakeBite(M, H)

#undef BB_DWARF_BUSY_UNTIL
#undef BB_DWARF_FOR_CHILD
#undef AID_FOOD
#undef AID_DRINK
#undef AID_SIGHT
#undef AID_KNOWN_SIGHT
#undef AID_CLAIM
#undef AID_WAIT_RANGE
#undef AID_BARE_TIME
#undef AID_MOUTHFUL_TIME
#undef AID_MOUTHFULS
#undef AID_GULP
#undef AID_DRAUGHT
#undef AID_WATER_RANGE
