// Scripted dwarf AI (no AI/LLM): dwarves nobody is playing look after themselves.
//
// A dwarf the AI runs decides, in this order:
// 1. danger: run from a hostile creature it can see on its storey, striking back when
//    caught (a squad member on orders fights it instead, dwarf_military.dm);
// 2. hurt: lie in a free hospital bed until mostly healed;
// 3. thirst: drink from open water or a drink lying nearby;
// 4. hunger: eat food lying nearby (rotten food is left alone);
// 5. squad duty: put on the uniform, then go to the squad's station (dwarf_military.dm);
// 6. work: moods, mandates and workshop orders, digging and felling, farming,
//    hauling and tidying (dwarf_hauling.dm, dwarf_workshops.dm, dwarf_labour.dm,
//    dwarf_farming.dm), with a high-priority personal need (praying) ahead of it;
//    a low-priority personal need (needs.dm) before going out on a whim;
// 7. otherwise go out: pray in a temple, sit in a tavern (dwarf_social.dm), or potter
//    about. A dwarf that has worked too long without going out goes before work.
//
// Who the AI runs (dwarf_ai_allowed):
// - an unclaimed embark or migrant dwarf, when the fortress lets unclaimed dwarves
//   work (the default; the leader turns it off in the lobby roster);
// - a player's dwarf while its player is away (logged off, or ghosted), unless the
//   player's roster entry says their dwarf rests while they are away.
// A dwarf that may not work sleeps where it stands until someone takes it. When its
// player comes back, or a new player claims it, the AI steps aside at once.

#define BB_DWARF_THREAT "dwarf_threat"
#define BB_DWARF_TARGET "dwarf_target"
#define BB_DWARF_FAILED "dwarf_failed"
#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define BB_DWARF_NEXT_THINK "dwarf_next_think"

#define DWARF_AI_SIGHT 12
#define DWARF_AI_FLEE_RANGE 7
#define DWARF_AI_HURT 0.6
/// How far a soldier on orders looks for enemies.
#define DWARF_AI_SOLDIER_SIGHT 10
#define DWARF_AI_HEALED 0.9
#define DWARF_AI_FAIL_TIME (1 MINUTES)

/// May the AI run H now? (Ignores whether a player is in it.)
/proc/dwarf_ai_allowed(mob/living/carbon/human/H)
	if(!istype(H) || H.stat == DEAD)
		return FALSE
	if(H.adventurer || H.adventure_role)
		return TRUE // under its own AI (adventure_people.dm)
	if(!(H in GLOB.dwarf_list))
		return FALSE
	var/datum/embark_site/site = embark_site()
	if(H.fortress_owner)
		return !(H.fortress_owner in site.ai_rest)
	return site.ai_work

/// TRUE when nobody plays H and the AI runs it.
/proc/dwarf_ai_running(mob/living/carbon/human/H)
	return istype(H?.ai_controller, /datum/ai_controller/dwarf) && !H.client && H.ai_controller.ai_status == AI_STATUS_ON

/// Every half minute: hands unplayed dwarves to the AI, or puts them to sleep when
/// the AI may not run them.
/datum/fortress_state/proc/check_dwarf_ai()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD || H.client || H.adventurer || ps13_discord_mob_played(H))
			continue
		if(dwarf_ai_allowed(H))
			dwarf_ai_take(H)
		else
			dwarf_ai_release(H)

/// Hands an unplayed dwarf to the AI, waking it if it was asleep.
/proc/dwarf_ai_take(mob/living/carbon/human/H)
	if(H.client || H.stat == DEAD || ps13_discord_mob_played(H))
		return FALSE
	if(HAS_TRAIT_FROM(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT))
		REMOVE_TRAIT(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	if(!istype(H.ai_controller, /datum/ai_controller/dwarf))
		new /datum/ai_controller/dwarf(H)
	else
		H.ai_controller.set_ai_status(AI_STATUS_ON)
	return TRUE

/// Takes the AI off an unplayed dwarf. One nobody is logged into falls asleep until
/// someone takes it; a player's dwarf that is only waiting for them to reconnect
/// stands still instead, so they come back awake.
/proc/dwarf_ai_release(mob/living/carbon/human/H)
	if(istype(H.ai_controller, /datum/ai_controller/dwarf))
		QDEL_NULL(H.ai_controller)
	if(!H.client && !H.key && !ps13_discord_mob_played(H) && H.stat != DEAD && !HAS_TRAIT_FROM(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT))
		if(H.buckled)
			H.buckled.unbuckle_mob(H)
		fortress_put_to_sleep(H)

/// A dwarf nobody plays that a player may take: asleep, or run by the AI.
/proc/fortress_dwarf_free(mob/living/carbon/human/H)
	if(H.client || H.stat == DEAD || ps13_discord_mob_played(H))
		return FALSE
	return HAS_TRAIT_FROM(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT) || istype(H.ai_controller, /datum/ai_controller/dwarf)

// ---- the controller ---------------------------------------------------------------

/datum/ai_controller/dwarf
	planning_subtrees = list(/datum/ai_planning_subtree/dwarf_needs)
	ai_movement = /datum/ai_movement/dwarf
	max_target_distance = 40
	movement_delay = 0.4 SECONDS
	blackboard = list(
		BB_DWARF_THREAT = null,
		BB_DWARF_TARGET = null,
		BB_DWARF_FAILED = null,
		BB_DWARF_BUSY_UNTIL = 0,
		BB_DWARF_NEXT_THINK = 0,
	)

/datum/ai_controller/dwarf/TryPossessPawn(atom/new_pawn)
	if(!ishuman(new_pawn))
		return AI_CONTROLLER_INCOMPATIBLE
	blackboard[BB_DWARF_FAILED] = list()
	// Counts as just back from an outing, so a dwarf the AI takes over starts with work.
	blackboard["dwarf_social_at"] = world.time
	RegisterSignal(new_pawn, COMSIG_MOB_MOVESPEED_UPDATED, PROC_REF(update_movespeed))
	update_movespeed(new_pawn)
	return ..()

/datum/ai_controller/dwarf/UnpossessPawn(destroy)
	UnregisterSignal(pawn, COMSIG_MOB_MOVESPEED_UPDATED)
	blackboard["dwarf_rescue_patient"] = null
	dwarf_haul_release(pawn, src)
	return ..()

/// A player is in the body: the AI lets go of its work.
/datum/ai_controller/dwarf/on_sentience_gained()
	blackboard["dwarf_rescue_patient"] = null
	dwarf_haul_release(pawn, src)
	return ..()

/datum/ai_controller/dwarf/able_to_run()
	. = ..()
	var/mob/living/L = pawn
	if(!. || L.stat == DEAD)
		return FALSE

/datum/ai_controller/dwarf/proc/update_movespeed(mob/living/L)
	SIGNAL_HANDLER
	movement_delay = max(0.3 SECONDS, L.cached_multiplicative_slowdown + 0.2 SECONDS)

/// The player left: the AI carries on for them only when allowed to.
/datum/ai_controller/dwarf/on_sentience_lost()
	if(dwarf_ai_allowed(pawn))
		return ..()
	UnregisterSignal(pawn, COMSIG_MOB_LOGOUT)
	RegisterSignal(pawn, COMSIG_MOB_LOGIN, PROC_REF(on_sentience_gained))

/// Remembers target as out of reach for a while.
/datum/ai_controller/dwarf/proc/note_failed(atom/target)
	if(!target)
		return
	var/list/failed = blackboard[BB_DWARF_FAILED]
	failed[WEAKREF(target)] = world.time + DWARF_AI_FAIL_TIME

/datum/ai_controller/dwarf/proc/has_failed(atom/target)
	var/list/failed = blackboard[BB_DWARF_FAILED]
	var/datum/weakref/ref = WEAKREF(target)
	if(!(ref in failed))
		return FALSE
	if(world.time < failed[ref])
		return TRUE
	failed -= ref
	return FALSE

// ---- choosing what to do -------------------------------------------------------------

/datum/ai_planning_subtree/dwarf_needs/SelectBehaviors(datum/ai_controller/dwarf/controller, delta_time)
	var/mob/living/carbon/human/H = controller.pawn
	if(H.stat != CONSCIOUS || H.incapacitated(ignore_restraints = TRUE))
		return SUBTREE_RETURN_FINISH_PLANNING
	if(world.time < controller.blackboard[BB_DWARF_BUSY_UNTIL])
		return SUBTREE_RETURN_FINISH_PLANNING

	// A soldier on orders fights what it sees; everyone else runs.
	var/datum/squad/duty = dwarf_ai_on_duty(H)
	var/mob/living/threat = dwarf_ai_threat(H, duty ? DWARF_AI_SOLDIER_SIGHT : DWARF_AI_FLEE_RANGE)
	if(threat && duty)
		if(!controller.has_failed(threat))
			controller.queue_behavior(/datum/ai_behavior/dwarf_fight, threat)
			return SUBTREE_RETURN_FINISH_PLANNING
	else if(threat)
		controller.blackboard[BB_DWARF_THREAT] = threat
		controller.queue_behavior(/datum/ai_behavior/dwarf_flee)
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_resting(H))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(world.time < controller.blackboard[BB_DWARF_NEXT_THINK])
		return SUBTREE_RETURN_FINISH_PLANNING
	controller.blackboard[BB_DWARF_NEXT_THINK] = world.time + 2 SECONDS

	if(GLOB.fortress?.in_breakdown(H))
		var/kind = GLOB.fortress.get_breakdown_kind(H)
		if(kind == STRESS_BREAKDOWN_TANTRUM || kind == STRESS_BREAKDOWN_BERSERK)
			return SUBTREE_RETURN_FINISH_PLANNING
		if(prob(15))
			dwarf_ai_wander(H)
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_basic_needs(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(duty && dwarf_ai_duty(H, controller, duty))
		return SUBTREE_RETURN_FINISH_PLANNING

	// Civilian alert / burrow restriction pulls non-squad civilians into their safe burrow.
	var/datum/burrow/shelter = !duty ? GLOB.fortress?.active_burrow_for(H) : null
	if(shelter && !shelter.contains(get_turf(H), storey_of(H)))
		var/turf/safe_spot = dwarf_ai_burrow_spot(H, shelter)
		if(safe_spot && !controller.has_failed(safe_spot))
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/retreat_burrow, safe_spot)
			return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_rescue_or_tend(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	// What a dwarf may be given is settled by the fortress's work details
	// (work_details.dm). A dwarf that may not go out still works, and the other
	// way round: a rung it may not have is skipped, not waited on.
	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_social(H, controller, overdue_only = TRUE))
		return SUBTREE_RETURN_FINISH_PLANNING

	// A high-priority personal need (praying, needs.dm) is not dropped for a
	// fortress order; a low-priority one waits until there is no work to do.
	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_personal_need(H, controller, urgent_only = TRUE))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_work(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_personal_need(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_social(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(prob(30))
		dwarf_ai_wander(H)
	return SUBTREE_RETURN_FINISH_PLANNING

/// TRUE while H lies in a hospital bed and still needs it; gets it up once healed.
/proc/dwarf_ai_resting(mob/living/carbon/human/H)
	var/obj/structure/bed/hospital/bed = H.buckled
	if(!istype(bed))
		return FALSE
	if(H.health < H.maxHealth * DWARF_AI_HEALED)
		return TRUE
	bed.unbuckle_mob(H)
	return FALSE

/// Rest, drink and food, whatever else H does. TRUE when it went to see to one.
/proc/dwarf_ai_basic_needs(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(H.health < H.maxHealth * DWARF_AI_HURT)
		var/obj/structure/bed/hospital/bed = dwarf_ai_find_hospital_bed(H, controller, TRUE)
		if(!bed)
			bed = dwarf_ai_find(H, controller, /obj/structure/bed/hospital)
		if(bed)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/rest, bed)
			return TRUE
	if(H.hydration < HYDRATION_LEVEL_THIRSTY)
		var/atom/drink = dwarf_ai_find_drink(H, controller)
		if(drink)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/drink, drink)
			return TRUE
	if(H.nutrition < NUTRITION_LEVEL_HUNGRY)
		var/obj/item/food = dwarf_ai_find(H, controller, /obj/item/food)
		if(food)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/eat, food)
			return TRUE
	return FALSE

/// A hostile creature H can see on its storey within range, closest first, or null.
/proc/dwarf_ai_threat(mob/living/carbon/human/H, range = DWARF_AI_FLEE_RANGE)
	var/best_dist = INFINITY
	for(var/mob/living/M as anything in dwarf_ai_threats(H, range))
		var/dist = get_dist(H, M)
		if(dist < best_dist)
			best_dist = dist
			. = M

/// Everything H sees within range that threatens it.
/proc/dwarf_ai_threats(mob/living/carbon/human/H, range = DWARF_AI_FLEE_RANGE)
	. = list()
	for(var/mob/living/M in oview(range, H))
		if(M.stat != CONSCIOUS || M.lurking || !same_storey(H, M))
			continue
		// Goblins and their war bands are people too, and share the "neutral" faction
		// every person starts with, so what counts is whose side they fight for.
		var/datum/ai_controller/goblin/raider = M.ai_controller
		if(istype(raider))
			if(raider.ally_faction in H.faction)
				continue
		else if(!istype(M, /mob/living/simple_animal/hostile) || H.faction_check_mob(M))
			continue
		. += M

/// TRUE when H may use thing for a need.
/proc/dwarf_ai_usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/movable/thing)
	if(QDELETED(thing) || !isturf(thing.loc) || !same_storey(H, thing) || controller.has_failed(thing))
		return FALSE
	if(istype(thing, /obj/item/food))
		var/obj/item/food/F = thing
		return !F.rotten && F.GetComponent(/datum/component/edible)
	if(istype(thing, /obj/structure/bed/hospital))
		var/obj/structure/bed/hospital/bed = thing
		return !length(bed.buckled_mobs)
	if(istype(thing, /obj/item/reagent_containers))
		var/obj/item/reagent_containers/container = thing
		return container.reagents?.total_volume > 0 && container.is_drainable()
	return TRUE

/// The closest usable thing of type H can see, or null.
/proc/dwarf_ai_find(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, type)
	var/best_dist = INFINITY
	for(var/atom/movable/thing in oview(DWARF_AI_SIGHT, H))
		if(!istype(thing, type) || !dwarf_ai_usable(H, controller, thing))
			continue
		var/dist = get_dist(H, thing)
		if(dist < best_dist)
			best_dist = dist
			. = thing

/// The closest water H can drink from, or a drink lying nearby.
/proc/dwarf_ai_find_drink(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/best_dist = INFINITY
	var/my_storey = storey_of(H)
	if(!GLOB.storey_pieces_count || my_storey == 0)
		for(var/turf/open/water/W in view(DWARF_AI_SIGHT, H))
			if(W.frozen || controller.has_failed(W) || !same_storey(H, W))
				continue
			var/dist = get_dist(H, W)
			if(dist < best_dist)
				best_dist = dist
				. = W
	else if(STOREY_IS_ROCK(my_storey))
		for(var/turf/T as anything in RANGE_TURFS(DWARF_AI_SIGHT, H))
			var/obj/structure/storey/dug/D = storey_piece_at(T, my_storey, /obj/structure/storey/dug)
			if(!D || D.fluid != "water" || controller.has_failed(D))
				continue
			var/dist = get_dist(H, T)
			if(dist < best_dist)
				best_dist = dist
				. = D
	var/atom/movable/drink = dwarf_ai_find(H, controller, /obj/item/reagent_containers/food/drinks)
	if(drink && get_dist(H, drink) < best_dist)
		return drink

/// One step in a random direction onto ground the dwarf can stand on.
/proc/dwarf_ai_wander(mob/living/carbon/human/H)
	if(H.buckled || H.pulledby || !isturf(H.loc))
		return
	var/direction = pick(GLOB.cardinals)
	var/turf/T = get_step(H, direction)
	var/my_storey = storey_of(H)
	if(!storey_walkable(T, my_storey) || T.is_blocked_turf(TRUE, storey = my_storey))
		return
	if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, T, my_storey))
		return
	if(!my_storey && (istype(T, /turf/open/water) || istype(T, /turf/open/openspace)))
		return
	var/obj/structure/storey/dug/D = my_storey < 0 ? storey_piece_at(T, my_storey, /obj/structure/storey/dug) : null
	if(D?.fluid == "water" || D?.fluid == "lava")
		return
	H.Move(T, direction)

// ---- behaviors ------------------------------------------------------------------------

/datum/ai_behavior/dwarf_flee
	action_cooldown = 0.4 SECONDS

/datum/ai_behavior/dwarf_flee/perform(delta_time, datum/ai_controller/dwarf/controller)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	var/mob/living/threat = controller.blackboard[BB_DWARF_THREAT]
	if(QDELETED(threat) || threat.stat != CONSCIOUS || get_dist(H, threat) > DWARF_AI_FLEE_RANGE + 1 || H.stat != CONSCIOUS)
		finish_action(controller, TRUE)
		return
	if(H.buckled)
		H.buckled.unbuckle_mob(H)
	// Caught: strike back with whatever is in hand between steps.
	if(get_dist(H, threat) <= 1 && same_storey(H, threat))
		dwarf_ai_strike(H, threat)
	if(!step_away(H, threat, DWARF_AI_FLEE_RANGE + 2))
		// Cornered: try any open side.
		for(var/direction in shuffle(GLOB.alldirs))
			if(get_dist(get_step(H, direction), threat) >= get_dist(H, threat) && step(H, direction))
				break

/datum/ai_behavior/dwarf_flee/finish_action(datum/ai_controller/controller, succeeded)
	controller.blackboard[BB_DWARF_THREAT] = null
	var/mob/living/carbon/human/H = controller.pawn
	if(istype(H))
		H.a_intent = INTENT_HELP
	return ..()

/// Walks to a target, then uses it once.
/datum/ai_behavior/dwarf_need
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT
	required_distance = 1
	action_cooldown = 1 SECONDS

/datum/ai_behavior/dwarf_need/setup(datum/ai_controller/controller, atom/target)
	. = ..()
	if(QDELETED(target))
		return FALSE
	controller.current_movement_target = target
	controller.blackboard[BB_DWARF_TARGET] = target

/datum/ai_behavior/dwarf_need/perform(delta_time, datum/ai_controller/dwarf/controller, atom/target)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	if(QDELETED(target) || !usable(H, controller, target) || !H.Adjacent(target))
		finish_action(controller, FALSE)
		return
	finish_action(controller, use(H, controller, target))

/// TRUE while target is still worth walking to.
/datum/ai_behavior/dwarf_need/proc/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/target)
	return !ismovable(target) || dwarf_ai_usable(H, controller, target)

/// Uses target. Returns TRUE when it worked.
/datum/ai_behavior/dwarf_need/proc/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/target)
	return FALSE

/datum/ai_behavior/dwarf_need/finish_action(datum/ai_controller/dwarf/controller, succeeded)
	var/atom/target = controller.blackboard[BB_DWARF_TARGET]
	controller.blackboard[BB_DWARF_TARGET] = null
	if(!succeeded && istype(controller))
		controller.note_failed(target)
	return ..()

/datum/ai_behavior/dwarf_need/eat/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/food/food)
	if(!H.put_in_hands(food))
		return FALSE
	// Eating takes a few seconds (do_mob), so it runs on its own and the planner waits.
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 8 SECONDS
	INVOKE_ASYNC(food, TYPE_PROC_REF(/obj/item, melee_attack_chain), H, H)
	return TRUE

/datum/ai_behavior/dwarf_need/drink/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/target)
	if(istype(target, /turf/open/water))
		var/turf/open/water/W = target
		if(W.frozen || !same_storey(H, W))
			return FALSE
		playsound(H, 'sound/items/drink.ogg', rand(10, 50), TRUE)
		H.adjust_hydration(rand(50, 90), /datum/reagent/water)
		H.limb_touch(W)
		H.visible_message(span_notice("[H] drinks from [W]."))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 3 SECONDS
		return TRUE
	if(istype(target, /obj/structure/storey/dug))
		var/obj/structure/storey/dug/D = target
		if(D.fluid != "water" || !same_storey(H, D))
			return FALSE
		playsound(H, 'sound/items/drink.ogg', rand(10, 50), TRUE)
		H.adjust_hydration(rand(50, 90), /datum/reagent/water)
		H.limb_touch(D)
		H.visible_message(span_notice("[H] drinks from the underground water."))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 3 SECONDS
		return TRUE
	var/obj/item/reagent_containers/drink = target
	if(!H.put_in_hands(drink))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 5 SECONDS
	INVOKE_ASYNC(drink, TYPE_PROC_REF(/obj/item, melee_attack_chain), H, H)
	return TRUE

/datum/ai_behavior/dwarf_need/rest/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bed/hospital/bed)
	if(length(bed.buckled_mobs))
		return FALSE
	bed.buckle_mob(H, check_loc = FALSE)
	return H.buckled == bed

#undef BB_DWARF_THREAT
#undef BB_DWARF_TARGET
#undef BB_DWARF_FAILED
#undef BB_DWARF_BUSY_UNTIL
#undef BB_DWARF_NEXT_THINK
#undef DWARF_AI_SIGHT
#undef DWARF_AI_FLEE_RANGE
#undef DWARF_AI_HURT
#undef DWARF_AI_SOLDIER_SIGHT
#undef DWARF_AI_HEALED
#undef DWARF_AI_FAIL_TIME
