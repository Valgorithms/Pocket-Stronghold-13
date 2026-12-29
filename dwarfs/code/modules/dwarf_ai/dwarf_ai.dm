// Scripted dwarf AI (no AI/LLM): dwarves nobody is playing look after themselves.
//
// A dwarf the AI runs decides, in this order:
// 1. danger: run from a hostile creature it can see on its storey, striking back when
//    caught (a squad member on orders fights it instead, dwarf_military.dm);
// 2. hurt: lie in a free hospital bed until mostly healed (broken bones, infections and
//    surgery are in dwarf_medicine.dm, right before work);
// 3. thirst: drink from open water or a drink lying nearby;
// 4. hunger: eat food lying nearby (rotten food is left alone);
// 5. squad duty: put on the uniform, then go where the squad is ordered (dwarf_military.dm).
//    Whoever is free after that helps the hurt and feeds the starving (dwarf_feeding.dm).
//    Training (dwarf_training.dm) waits for sleep, company and prayer, but not for work;
// 6. work: moods, mandates and workshop orders, digging and felling, farming,
//    hauling and tidying (dwarf_hauling.dm, dwarf_workshops.dm, dwarf_labour.dm,
//    dwarf_farming.dm), hunting (dwarf_hunting.dm), with a high-priority personal need (praying) ahead of it;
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

#define DWARF_AI_SIGHT 18
#define DWARF_AI_FLEE_RANGE 7
#define DWARF_AI_HURT 0.6
/// How far a soldier on orders looks for enemies.
#define DWARF_AI_SOLDIER_SIGHT 10
#define DWARF_AI_HEALED 0.9
#define DWARF_AI_FAIL_TIME (1 MINUTES)
#define DWARF_AI_FIRE_SIGHT 14
#define DWARF_AI_HUB_RANGE 8
/// Of the same crop on one tile a dwarf that looks for supplies considers no more than this.
#define DWARF_AI_HEAP_LOOK 5

/// May the AI run H now? (Ignores whether a player is in it.)
/proc/dwarf_ai_allowed(mob/living/carbon/human/H)
	if(!istype(H) || H.stat == DEAD)
		return FALSE
	if(H.is_child())
		return TRUE // nobody can take it, so it lives its own life (dwarf_children.dm)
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
	return istype(H?.ai_controller, /datum/ai_controller/dwarf) && !H.client && !ps13_discord_mob_played(H) && H.ai_controller.ai_status == AI_STATUS_ON

/// Every half minute: hands unplayed dwarves to the AI, or puts them to sleep when
/// the AI may not run them.
/datum/fortress_state/proc/check_dwarf_ai()
	discord_activity()?.reap_idle_watches() // whose page was closed: nothing else looks while nobody else is on the page
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD || H.client || H.adventurer || H.beast_form || H.snatched || H.marching || ps13_discord_mob_played(H))
			continue
		if(dwarf_ai_allowed(H))
			dwarf_ai_take(H)
		else
			dwarf_ai_release(H)

/// Hands an unplayed dwarf to the AI, waking it if it was asleep.
/proc/dwarf_ai_take(mob/living/carbon/human/H)
	if(H.client || H.stat == DEAD || H.marching || ps13_discord_mob_played(H))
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
	if(H.client || H.stat == DEAD || H.is_child() || ps13_discord_mob_played(H))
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
	RegisterSignal(new_pawn, COMSIG_LIVING_IGNITED, PROC_REF(caught_fire))
	update_movespeed(new_pawn)
	return ..()

/datum/ai_controller/dwarf/UnpossessPawn(destroy)
	UnregisterSignal(pawn, list(COMSIG_MOB_MOVESPEED_UPDATED, COMSIG_LIVING_IGNITED))
	blackboard["dwarf_rescue_patient"] = null
	dwarf_haul_release(pawn, src)
	return ..()

/// A player is in the body: the AI lets go of its work.
/datum/ai_controller/dwarf/on_sentience_gained()
	var/mob/living/carbon/human/sleeper = pawn
	if(istype(sleeper) && sleeper.asleep_since)
		sleeper.SetSleeping(0)
	blackboard["dwarf_rescue_patient"] = null
	dwarf_haul_release(pawn, src)
	return ..()

/datum/ai_controller/dwarf/able_to_run()
	. = ..()
	var/mob/living/L = pawn
	if(!. || L.stat == DEAD || ps13_discord_mob_played(L))
		return FALSE

/datum/ai_controller/dwarf/in_engagement_range(atom/target, required_distance)
	if(!pawn || !target)
		return FALSE
	var/turf/there = get_turf(target)
	return there && storey_of(pawn) == dwarf_ai_target_storey(src, target) && dwarf_ai_beside(get_turf(pawn), there, storey_of(pawn), required_distance)

/datum/ai_controller/dwarf/proc/update_movespeed(mob/living/L)
	SIGNAL_HANDLER
	movement_delay = max(0.3 SECONDS, L.cached_multiplicative_slowdown + 0.2 SECONDS)

/datum/ai_controller/dwarf/proc/caught_fire(datum/source)
	SIGNAL_HANDLER
	addtimer(CALLBACK(src, PROC_REF(put_self_out)), 1 SECONDS, TIMER_UNIQUE)

/// Whoever burns gets out of the flames and rolls on the floor, once no enemy is at their throat.
/datum/ai_controller/dwarf/proc/put_self_out()
	var/mob/living/carbon/human/H = pawn
	if(!istype(H) || !H.on_fire || H.stat != CONSCIOUS || !dwarf_ai_running(H))
		return
	addtimer(CALLBACK(src, PROC_REF(put_self_out)), 1 SECONDS, TIMER_UNIQUE)
	// A soldier in armour fights on: rolling takes six seconds, and the others would stand alone.
	var/fights = dwarf_ai_on_duty(H) && H.health > H.maxHealth * 0.5
	if(H.incapacitated() || !isturf(H.loc) || length(dwarf_ai_threats(H, fights ? DWARF_AI_SOLDIER_SIGHT : 2)))
		return
	CancelActions()
	blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 2 SECONDS
	if(fortress_fire_at(H.loc, storey_of(H)))
		for(var/direction in shuffle(GLOB.cardinals))
			var/turf/side = get_step(H, direction)
			if(side && !fortress_fire_at(side, storey_of(H)) && dwarf_ai_can_step(H, H.loc, side, storey_of(H)))
				H.Move(side, direction)
				return
	INVOKE_ASYNC(H, TYPE_PROC_REF(/mob/living, resist_fire))

/// The player left: the AI carries on for them only when allowed to.
/datum/ai_controller/dwarf/on_sentience_lost()
	if(dwarf_ai_allowed(pawn))
		return ..()
	UnregisterSignal(pawn, COMSIG_MOB_LOGOUT)
	RegisterSignal(pawn, COMSIG_MOB_LOGIN, PROC_REF(on_sentience_gained))

/// Remembers target as out of reach for a while.
/datum/ai_controller/dwarf/proc/note_failed(atom/target, time = DWARF_AI_FAIL_TIME)
	if(!target)
		return
	var/list/failed = blackboard[BB_DWARF_FAILED]
	failed[WEAKREF(target)] = world.time + time
	if(istype(target, /obj/structure/plant))
		var/obj/structure/plant/plant = target
		plant.out_of_reach()

/datum/ai_controller/dwarf/proc/has_failed(atom/target)
	var/list/failed = blackboard[BB_DWARF_FAILED]
	var/datum/weakref/ref = WEAKREF(target)
	if(!(ref in failed))
		var/obj/structure/plant/plant = target
		return istype(plant) && world.time < plant.unreached_until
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

	if(dwarf_ai_leave_liquid(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	// A soldier on orders fights what it sees; everyone else runs.
	var/datum/squad/duty = dwarf_ai_on_duty(H)
	var/mob/living/threat = dwarf_ai_quarry(H, controller, duty) || dwarf_ai_threat(H, duty ? DWARF_AI_SOLDIER_SIGHT : DWARF_AI_FLEE_RANGE)
	var/training = duty?.order == SQUAD_ORDER_TRAIN
	if(H.spar_partner && (threat || !training))
		H.stop_sparring()
	// Called to arms against a great beast, they gather first: one by one it would eat them.
	if(threat && dwarf_ai_gathers_first(H, threat, duty) && dwarf_ai_duty(H, controller, duty))
		return SUBTREE_RETURN_FINISH_PLANNING
	if(threat && duty)
		if(istype(H.buckled, /obj/structure/chair))
			H.buckled.unbuckle_mob(H)
		if(!controller.has_failed(threat) || (same_storey(H, threat) && get_dist(H, threat) <= 1))
			// Whoever was knocked down or rolled the flames out picks the weapon up again.
			var/obj/item/dropped = dwarf_ai_dropped_weapon(H, controller)
			if(dropped)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_gear, dropped)
				return SUBTREE_RETURN_FINISH_PLANNING
			controller.queue_behavior(/datum/ai_behavior/dwarf_fight, threat)
			return SUBTREE_RETURN_FINISH_PLANNING
	else if(threat && dwarf_ai_faces_game(H, controller, threat)) // fierce game it was told to hunt (dwarf_hunting.dm)
		return SUBTREE_RETURN_FINISH_PLANNING
	else if(threat && (!controller.has_failed(threat) || (same_storey(H, threat) && get_dist(H, threat) <= 1)) && dwarf_ai_stands_together(H, threat)) // a wild beast in the tunnels (dwarf_military.dm)
		controller.queue_behavior(/datum/ai_behavior/dwarf_fight/together, threat)
		return SUBTREE_RETURN_FINISH_PLANNING
	else if(threat)
		H.hunting_trip?.give_up(H)
		if(H.resting) // It was lying on a surgery table.
			H.set_resting(FALSE, TRUE)
		controller.blackboard[BB_DWARF_THREAT] = threat
		controller.queue_behavior(/datum/ai_behavior/dwarf_flee)
		return SUBTREE_RETURN_FINISH_PLANNING

	if(!duty && (dwarf_ai_shelter(H, controller) || dwarf_ai_go_below(H, controller)))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_resting(H))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(istype(H.buckled, /obj/structure/chair) && world.time >= controller.blackboard["dwarf_tavern_until"])
		H.buckled.unbuckle_mob(H)

	if(world.time < controller.blackboard[BB_DWARF_NEXT_THINK])
		return SUBTREE_RETURN_FINISH_PLANNING
	controller.blackboard[BB_DWARF_NEXT_THINK] = world.time + 2 SECONDS

	if(dwarf_ai_waits_for_food(H)) // Somebody is bringing it food or drink (dwarf_feeding.dm).
		return SUBTREE_RETURN_FINISH_PLANNING

	if(GLOB.fortress?.in_breakdown(H))
		var/kind = GLOB.fortress.get_breakdown_kind(H)
		if(kind == STRESS_BREAKDOWN_TANTRUM || kind == STRESS_BREAKDOWN_BERSERK)
			return SUBTREE_RETURN_FINISH_PLANNING
		if(prob(15))
			dwarf_ai_wander(H)
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_basic_needs(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(duty && !training && dwarf_ai_duty(H, controller, duty))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(!duty && dwarf_ai_dress_for_squad(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	// Civilian alert / burrow restriction pulls non-squad civilians into their safe burrow.
	var/datum/burrow/shelter = !duty ? GLOB.fortress?.active_burrow_for(H) : null
	if(shelter && !shelter.contains(get_turf(H), storey_of(H)))
		var/turf/safe_spot = dwarf_ai_burrow_spot(H, shelter)
		if(safe_spot && !controller.has_failed(safe_spot))
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/retreat_burrow, safe_spot)
			return SUBTREE_RETURN_FINISH_PLANNING

	if(H.is_child())
		dwarf_ai_child(H, controller)
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_rescue_or_tend(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_medicine(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_extinguish_fire(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_feed_others(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(!duty && (dwarf_ai_wash(H, controller) || dwarf_ai_tools_of_dead(H, controller) || dwarf_ai_bury(H, controller)))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(!duty && dwarf_ai_siege_engines(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(H.vampire && dwarf_ai_vampire(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if((!duty || training) && dwarf_ai_sleep(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	// Whoever is out hunting sees that through before anything at home (dwarf_hunting.dm).
	if(H.hunting_trip && dwarf_ai_on_hunt(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(!duty && dwarf_ai_clothes(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	// What a dwarf may be given is settled by the fortress's work details
	// (work_details.dm). A dwarf that may not go out still works, and the other
	// way round: a rung it may not have is skipped, not waited on.
	if(dwarf_ai_in_hall(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_social(H, controller, overdue_only = TRUE))
		return SUBTREE_RETURN_FINISH_PLANNING

	// A high-priority personal need (praying, needs.dm) is not dropped for a
	// fortress order; a low-priority one waits until there is no work to do.
	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_personal_need(H, controller, urgent_only = TRUE))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(training && dwarf_ai_duty(H, controller, duty))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_scholar(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(can_work_labor(H, FORTRESS_LABOR_TIDY) && dwarf_ai_showpieces(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(dwarf_ai_work(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_personal_need(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_go_to_hall(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_visit_museum(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(can_work_labor(H, FORTRESS_LABOR_SOCIALISE) && dwarf_ai_social(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING

	if(prob(30))
		dwarf_ai_wander(H)
	return SUBTREE_RETURN_FINISH_PLANNING

/// TRUE while H lies in a hospital bed or on a surgery table and still needs it; gets it up once healed.
/proc/dwarf_ai_resting(mob/living/carbon/human/H)
	var/obj/structure/bed/hospital/bed = H.buckled
	if(!istype(bed))
		return dwarf_ai_on_surgery_table(H)
	if(H.health < H.maxHealth * DWARF_AI_HEALED || dwarf_ai_awaiting_care(H))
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
		if(dwarf_ai_go_home_for(H, controller, "drink"))
			return TRUE
	if(H.nutrition < NUTRITION_LEVEL_HUNGRY)
		var/obj/item/food = dwarf_ai_find_food(H, controller)
		if(food)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/eat, food)
			return TRUE
		// Nothing loose or crated in sight: forage a ripe wild plant nearby.
		var/obj/structure/plant/wild = dwarf_ai_find_wild_food(H, controller)
		if(wild)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/farm_harvest, wild)
			return TRUE
		if(dwarf_ai_go_home_for(H, controller, "food"))
			return TRUE
	return FALSE

/// The atom H should walk adjacent to in order to reach target (its crate or carrier if held/stowed).
/proc/dwarf_ai_move_target(atom/target)
	if(!istype(target))
		return target
	if(istype(target.loc, /obj/structure/closet/crate))
		return target.loc
	if(ismob(target.loc))
		return target.loc
	if(isitem(target.loc) && ismob(target.loc.loc))
		return target.loc.loc
	return target

/// TRUE when A and B sit on the same or a connected storey within max_delta.
/proc/dwarf_ai_storey_near(atom/A, atom/B, max_delta = DWARF_AI_MAX_STOREY_DELTA)
	if(!A || !B)
		return FALSE
	if(!GLOB.storey_pieces_count)
		return storey_of(A) == storey_of(B)
	return abs(storey_of(A) - storey_of(B)) <= max_delta

/// Effective search distance weighting each storey climb/descent as 8 horizontal tiles.
/proc/dwarf_ai_storey_dist(atom/A, atom/B)
	return get_dist(A, B) + abs(storey_of(A) - storey_of(B)) * 8

/// Movable supply candidates from fortress stockpiles/zones (including behind closed doors) and
/// nearby connected storeys within sight_range, respecting H's active burrow. Of a heap of the same
/// crop or seeds on one tile only the first few are among them.
/proc/dwarf_ai_supply_candidates(mob/living/carbon/human/H, sight_range = DWARF_AI_SIGHT)
	. = list()
	if(!H || !isturf(H.loc))
		return
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/burrow/burrow = fort?.active_burrow_for(H)
	var/list/seen = alist()
	var/list/heaps = alist()
	if(fort)
		for(var/datum/stockpile/S as anything in fort.stockpiles)
			if(S.z != H.z || (GLOB.storey_pieces_count && abs(S.storey - storey_of(H)) > DWARF_AI_MAX_STOREY_DELTA))
				continue
			for(var/turf/T as anything in S.turfs())
				if(get_dist(H, T) > DWARF_AI_PATH_RANGE || (burrow && !burrow.contains(T, S.storey)))
					continue
				for(var/atom/movable/AM as anything in storey_contents_at(T, S.storey))
					if(QDELETED(AM) || istype(AM, /obj/structure/storey) || seen[AM])
						continue
					if(istype(AM, /obj/item/growable) && dwarf_ai_enough_of_heap(heaps, AM))
						continue
					seen[AM] = TRUE
					. += AM
	for(var/atom/movable/AM in range(sight_range, H))
		if(QDELETED(AM) || istype(AM, /obj/structure/storey) || seen[AM])
			continue
		if(istype(AM, /obj/item/growable) && dwarf_ai_enough_of_heap(heaps, AM))
			continue
		if(!dwarf_ai_storey_near(H, AM))
			continue
		var/turf/T = get_turf(AM)
		if(!T || (burrow && !burrow.contains(T, storey_of(AM))))
			continue
		seen[AM] = TRUE
		. += AM

/// Counts crop into heaps, and returns TRUE when enough fresh ones like it on its tile and storey are there already.
/proc/dwarf_ai_enough_of_heap(list/heaps, obj/item/growable/crop)
	if(!isturf(crop.loc))
		return FALSE
	var/list/here = heaps[crop.loc]
	if(!here)
		here = heaps[crop.loc] = alist()
	var/kind = "[crop.type] [crop.storey] [crop.rotten]"
	return ++here[kind] > DWARF_AI_HEAP_LOOK

/// TRUE when crate C is an unlocked crate on H's storey (or a connected storey when allow_connected) that H may draw supplies from.
/proc/dwarf_ai_crate_usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/closet/crate/C, allow_connected = FALSE)
	if(QDELETED(C) || !isturf(C.loc) || C.locked)
		return FALSE
	if(allow_connected ? !dwarf_ai_storey_near(H, C) : !same_storey(H, C))
		return FALSE
	if(controller?.has_failed(C))
		return FALSE
	if(allow_connected && GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, C.loc, storey_of(C)))
		return FALSE
	return C.opened || C.can_open(H)

/// TRUE when item is either loose on a turf or inside an accessible crate on H's storey (or connected storey when allow_connected).
/proc/dwarf_ai_item_accessible(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I, allow_connected = FALSE)
	if(QDELETED(I) || !istype(I) || I.anchored || controller?.has_failed(I))
		return FALSE
	if(isturf(I.loc))
		if(allow_connected && GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, I.loc, storey_of(I)))
			return FALSE
		return allow_connected ? dwarf_ai_storey_near(H, I) : same_storey(H, I)
	if(istype(I.loc, /obj/structure/closet/crate))
		return dwarf_ai_crate_usable(H, controller, I.loc, allow_connected)
	return FALSE

/// Frees one hand on H without losing keep_item or a currently hauled item.
/// Prefers an empty hand, then stowing an unneeded item into worn storage, then dropping safely.
/proc/dwarf_ai_free_hand(mob/living/carbon/human/H, obj/item/keep_item = null, datum/ai_controller/dwarf/controller = null)
	if(!H)
		return FALSE
	var/obj/item/haul_item = controller?.blackboard["dwarf_haul_item"]
	var/two_handed_blocking = FALSE
	for(var/obj/item/held in H.held_items)
		if(!QDELETED(held) && HAS_TRAIT(held, TRAIT_WIELDED))
			two_handed_blocking = TRUE
			break
	if(!two_handed_blocking && length(H.get_empty_held_indexes()))
		return TRUE
	// First try stowing an unneeded held item into worn storage (backpack/belt/pockets).
	for(var/obj/item/held in H.held_items)
		if(QDELETED(held) || held == keep_item || held == haul_item || dwarf_ai_leans_on(H, held))
			continue
		if(H.equip_to_appropriate_slot(held))
			return TRUE
		for(var/slot in list(ITEM_SLOT_BELT, ITEM_SLOT_BACK))
			var/obj/item/container = H.get_item_by_slot(slot)
			if(!container)
				continue
			if(SEND_SIGNAL(container, COMSIG_CONTAINS_STORAGE) && SEND_SIGNAL(container, COMSIG_TRY_STORAGE_INSERT, held, H, TRUE, FALSE))
				return TRUE
	// Fallback: safely drop the least critical unneeded item to H's turf and storey.
	for(var/leaned_on in list(FALSE, TRUE)) // The crutch it walks on goes last.
		for(var/obj/item/held in H.held_items)
			if(QDELETED(held) || held == keep_item || held == haul_item || dwarf_ai_leans_on(H, held) != leaned_on)
				continue
			if(H.dropItemToGround(held))
				held.set_storey(storey_of(H))
				return TRUE
	return FALSE

/// Returns items stored inside H's belt or back storage containers (never worn clothes/armor).
/proc/dwarf_ai_stowed_items(mob/living/carbon/human/H)
	. = list()
	if(!H)
		return
	for(var/slot in list(ITEM_SLOT_BELT, ITEM_SLOT_BACK))
		var/obj/item/container = H.get_item_by_slot(slot)
		if(!container || !SEND_SIGNAL(container, COMSIG_CONTAINS_STORAGE))
			continue
		for(var/obj/item/inner in container.contents)
			. += inner
	for(var/slot in list(ITEM_SLOT_BELT, ITEM_SLOT_BACK, ITEM_SLOT_SUITSTORE, ITEM_SLOT_LPOCKET, ITEM_SLOT_RPOCKET))
		var/obj/item/worn = H.get_item_by_slot(slot)
		if(dwarf_ai_is_stowed(H, worn))
			. += worn

/// TRUE when I is stowed inside H's belt or back storage container, or stuck in H's belt or a pocket itself, as tongs and hammers are.
/proc/dwarf_ai_is_stowed(mob/living/carbon/human/H, obj/item/I)
	if(!H || QDELETED(I) || !istype(I))
		return FALSE
	if(I.loc == H)
		if(isclothing(I) || SEND_SIGNAL(I, COMSIG_CONTAINS_STORAGE))
			return FALSE
		for(var/slot in list(ITEM_SLOT_BELT, ITEM_SLOT_BACK, ITEM_SLOT_SUITSTORE, ITEM_SLOT_LPOCKET, ITEM_SLOT_RPOCKET))
			if(H.get_item_by_slot(slot) == I)
				return TRUE
		return FALSE
	for(var/slot in list(ITEM_SLOT_BELT, ITEM_SLOT_BACK))
		var/obj/item/container = H.get_item_by_slot(slot)
		if(container && I.loc == container && SEND_SIGNAL(container, COMSIG_CONTAINS_STORAGE))
			return TRUE
	return FALSE

/// Withdraws a stowed item from H's belt or back storage container into H's hands.
/proc/dwarf_ai_withdraw_stowed(mob/living/carbon/human/H, obj/item/I, datum/ai_controller/dwarf/controller = null)
	if(QDELETED(H) || QDELETED(I) || !dwarf_ai_is_stowed(H, I))
		return FALSE
	if(!dwarf_ai_free_hand(H, I, controller))
		return FALSE
	if(I.loc == H)
		return dwarf_ai_wield(H, I)
	var/obj/item/container = I.loc
	var/turf/drop = get_turf(H)
	if(!drop)
		return FALSE
	if(!SEND_SIGNAL(container, COMSIG_TRY_STORAGE_TAKE, I, drop))
		var/datum/component/storage/STR = container.GetComponent(/datum/component/storage)
		if(STR)
			STR.remove_from_storage(I, drop)
	if(QDELETED(I) || I.loc == container)
		return FALSE
	I.set_storey(storey_of(H))
	return H.put_in_hands(I)

/// Picks up item from a turf, unlocked crate, or worn belt/back storage into H's hands, freeing a hand if both are full.
/proc/dwarf_ai_take_item(mob/living/carbon/human/H, obj/item/I, datum/ai_controller/dwarf/controller = null)
	if(QDELETED(H) || QDELETED(I) || !istype(I))
		return FALSE
	if(I in H.held_items)
		return TRUE
	if(dwarf_ai_is_stowed(H, I))
		return dwarf_ai_withdraw_stowed(H, I, controller)
	if(I.loc == H)
		return dwarf_ai_wield(H, I)
	if(istype(I.loc, /obj/structure/closet/crate))
		var/obj/structure/closet/crate/C = I.loc
		if(!dwarf_ai_crate_usable(H, controller, C))
			return FALSE
		if(!C.opened && !C.open(H))
			return FALSE
		if(QDELETED(I) || QDELETED(H))
			return FALSE
		if(!dwarf_ai_free_hand(H, I, controller))
			return FALSE
		if(I.loc == C)
			I.forceMove(get_turf(C))
			I.set_storey(storey_of(C))
		return H.put_in_hands(I)
	if(!isturf(I.loc) || !same_storey(H, I))
		return FALSE
	if(!dwarf_ai_free_hand(H, I, controller))
		return FALSE
	return H.put_in_hands(I)

/// The closest usable fortress fire (same storey preferred, connected storeys fallback) to extinguish, or null.
/proc/dwarf_ai_extinguish_fire(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!length(GLOB.fortress_fires) || H.health < H.maxHealth * 0.5)
		return FALSE
	var/obj/effect/fortress_fire/best_same
	var/best_same_dist = INFINITY
	var/obj/effect/fortress_fire/best_conn
	var/best_conn_score = INFINITY
	for(var/obj/effect/fortress_fire/F as anything in GLOB.fortress_fires)
		if(QDELETED(F) || !isturf(F.loc) || F.z != H.z || !dwarf_ai_storey_near(H, F) || controller.has_failed(F))
			continue
		var/dist = get_dist(H, F)
		if(dist > DWARF_AI_FIRE_SIGHT)
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, F.loc, storey_of(F)))
			continue
		if(same_storey(H, F))
			if(dist < best_same_dist)
				best_same_dist = dist
				best_same = F
		else if(!best_same)
			var/score = dwarf_ai_storey_dist(H, F)
			if(score < best_conn_score)
				best_conn_score = score
				best_conn = F
	var/obj/effect/fortress_fire/best = best_same || best_conn
	if(!best)
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/extinguish_fire, best)
	return TRUE

/// Returns the fortress's main gathering center (embark wagon, trade depot, or null) on H's z and storey.
/proc/dwarf_ai_hub(mob/living/carbon/human/H)
	if(!H)
		return null
	var/my_storey = storey_of(H)
	var/best
	var/best_dist = INFINITY
	for(var/obj/structure/embark_wagon/wagon as anything in GLOB.embark_wagons)
		if(QDELETED(wagon) || !isturf(wagon.loc) || wagon.z != H.z || !same_storey(H, wagon))
			continue
		var/dist = get_dist(H, wagon)
		if(dist < best_dist)
			best_dist = dist
			best = wagon
	if(best)
		return best
	for(var/obj/structure/trade_depot/depot as anything in GLOB.trade_depots)
		if(QDELETED(depot) || !isturf(depot.loc) || depot.z != H.z || !same_storey(H, depot))
			continue
		var/dist = get_dist(H, depot)
		if(dist < best_dist)
			best_dist = dist
			best = depot
	if(best)
		return best
	if(my_storey == 0)
		for(var/datum/stockpile/S as anything in GLOB.fortress?.stockpiles)
			if(S.z == H.z && S.storey == my_storey && (S.kind == FORTRESS_TAVERN || S.kind == FORTRESS_TEMPLE))
				return locate(round((S.x1 + S.x2) / 2), round((S.y1 + S.y2) / 2), S.z)
	return null

/// A hostile creature H can see on its storey within range, closest first, or null.
/proc/dwarf_ai_threat(mob/living/carbon/human/H, range = DWARF_AI_FLEE_RANGE)
	var/best_dist = INFINITY
	var/shoots = GLOB.fortress?.siege && dwarf_ai_ranged_weapon(H)
	for(var/mob/living/M as anything in dwarf_ai_threats(H, range))
		var/dist = get_dist(H, M)
		// Archers go for the crews of siege engines, unless somebody is right before them.
		if(shoots && dist > 2 && M.siege_crew && !M.siege_crew.free)
			dist = 2.5
		if(dist < best_dist)
			best_dist = dist
			. = M

/// Everything H sees within range that threatens it.
/proc/dwarf_ai_threats(mob/living/carbon/human/H, range = DWARF_AI_FLEE_RANGE)
	. = list()
	var/storey = storey_of(H)
	var/list/clear = list()
	for(var/mob/living/M in oview(range, H))
		if(M.stat != CONSCIOUS || M.lurking || M.skulking == SKULK_HIDDEN || !same_storey(H, M) || sneak_holds_back(H, M))
			continue
		if(M.skulking) // A thief or a snatcher that was seen.
			. += M
			continue
		// Goblins and their war bands are people too, and share the "neutral" faction
		// every person starts with, so what counts is whose side they fight for.
		var/datum/ai_controller/goblin/raider = M.ai_controller
		if(istype(raider))
			if(raider.ally_faction in H.faction)
				continue
		else if(!istype(M, /mob/living/simple_animal/hostile) || H.faction_check_mob(M))
			continue
		// A crab or bat that nobody has harmed does nothing.
		var/mob/living/simple_animal/hostile/retaliate/peaceful = M
		if(istype(peaceful) && !length(peaceful.enemies))
			continue
		// oview() looks through the rock of the lower levels.
		if(STOREY_IS_ROCK(storey) && !storey_line_clear(get_turf(H), get_turf(M), storey, clear))
			continue
		. += M

/// TRUE when thing is a fresh edible item (cooked food, meat, or edible crop).
/proc/dwarf_ai_is_edible(atom/movable/thing)
	if(!isitem(thing) || istype(thing, /obj/item/food/badrecipe))
		return FALSE
	var/obj/item/I = thing
	if(I.rotten)
		return FALSE
	return !!I.GetComponent(/datum/component/edible)

/// Returns 2 when R holds potable alcohol, 1 for water/juice/milk, or 0 if empty or unsafe.
/proc/dwarf_ai_drink_quality(datum/reagents/R)
	if(!R || R.total_volume <= 0)
		return 0
	var/best = 0
	for(var/datum/reagent/reagent as anything in R.reagent_list)
		if(istype(reagent, /datum/reagent/consumable/ethanol))
			best = max(best, 2)
		else if(istype(reagent, /datum/reagent/water) || istype(reagent, /datum/reagent/consumable/juice) || istype(reagent, /datum/reagent/consumable/milk))
			best = max(best, 1)
		else if(!istype(reagent, /datum/reagent/consumable/nutriment) && !istype(reagent, /datum/reagent/consumable/sugar))
			return 0
	return best

/// TRUE when thing is a portable vessel a dwarf can drink from (drinks, flasks, waterskins, cups, flagons).
/proc/dwarf_ai_is_drink_vessel(atom/movable/thing)
	if(!istype(thing, /obj/item/reagent_containers))
		return FALSE
	if(istype(thing, /obj/item/reagent_containers/glass/sack) || istype(thing, /obj/item/reagent_containers/glass/pan) || istype(thing, /obj/item/reagent_containers/glass/cake_pan) || istype(thing, /obj/item/reagent_containers/glass/baking_sheet) || istype(thing, /obj/item/reagent_containers/glass/plate))
		return FALSE
	var/obj/item/reagent_containers/container = thing
	return container.is_drainable() && dwarf_ai_drink_quality(container.reagents) > 0

/// TRUE when H may use thing for a need (held, stowed, loose on a turf, or inside an accessible crate on a reachable storey).
/proc/dwarf_ai_usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/movable/thing)
	if(QDELETED(thing) || controller.has_failed(thing) || ((H.is_child() || controller.blackboard["dwarf_for_child"]) && child_refuses_drink(thing)))
		return FALSE
	if(isitem(thing))
		if(!(thing in H.held_items) && !dwarf_ai_is_stowed(H, thing) && !dwarf_ai_item_accessible(H, controller, thing, TRUE))
			return FALSE
	else if(!isturf(thing.loc) || !dwarf_ai_storey_near(H, thing))
		return FALSE
	if(istype(thing, /obj/item/food) || istype(thing, /obj/item/growable))
		return dwarf_ai_is_edible(thing)
	if(istype(thing, /obj/structure/bed/hospital))
		var/obj/structure/bed/hospital/bed = thing
		return !length(bed.buckled_mobs)
	if(istype(thing, /obj/item/reagent_containers))
		return dwarf_ai_is_drink_vessel(thing)
	if(istype(thing, /obj/structure/barrel))
		var/obj/structure/barrel/barrel = thing
		return dwarf_ai_drink_quality(barrel.reagents) > 0
	if(isitem(thing) && thing.GetComponent(/datum/component/edible))
		return dwarf_ai_is_edible(thing)
	return TRUE

/// The closest usable thing of type H can see (same storey first, then connected supply areas), or null.
/proc/dwarf_ai_find(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, type)
	var/best_dist = INFINITY
	for(var/atom/movable/thing in oview(DWARF_AI_SIGHT, H))
		if(!same_storey(H, thing))
			continue
		if(istype(thing, type) && dwarf_ai_usable(H, controller, thing))
			var/dist = get_dist(H, thing)
			if(dist < best_dist)
				best_dist = dist
				. = thing
			continue
		if(istype(thing, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, thing))
			var/dist = get_dist(H, thing)
			if(dist >= best_dist)
				continue
			for(var/atom/movable/inner in thing.contents)
				if(istype(inner, type) && dwarf_ai_usable(H, controller, inner))
					best_dist = dist
					. = inner
					break
	if(.)
		return
	best_dist = INFINITY
	for(var/atom/movable/thing as anything in dwarf_ai_supply_candidates(H, DWARF_AI_SIGHT))
		var/dist = dwarf_ai_storey_dist(H, thing)
		if(dist >= best_dist)
			continue
		if(istype(thing, type) && dwarf_ai_usable(H, controller, thing))
			best_dist = dist
			. = thing
			continue
		if(istype(thing, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, thing, TRUE))
			for(var/atom/movable/inner in thing.contents)
				if(istype(inner, type) && dwarf_ai_usable(H, controller, inner))
					best_dist = dist
					. = inner
					break

/// TRUE for food rather than an ingredient: nobody bites into a raw fish while there is something else.
/proc/dwarf_ai_is_meal(obj/item/I)
	return istype(I, /obj/item/food) && !istype(I, /obj/item/food/fish) && !istype(I, /obj/item/food/slice/meat/fish)

/// The best fresh edible item H carries, sees on its storey, or finds in a stockpile or unlocked crate across connected storeys.
/// Prefers prepared food over raw crops, breaking ties by closest storey-weighted distance.
/proc/dwarf_ai_find_food(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/item/best_cooked
	var/best_cooked_dist = INFINITY
	var/obj/item/best_raw
	var/best_raw_dist = INFINITY
	for(var/obj/item/I in H.held_items)
		if(!dwarf_ai_usable(H, controller, I) || !dwarf_ai_is_edible(I))
			continue
		if(dwarf_ai_is_meal(I))
			return I
		if(!best_raw)
			best_raw = I
			best_raw_dist = 0
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(!dwarf_ai_usable(H, controller, I) || !dwarf_ai_is_edible(I))
			continue
		if(dwarf_ai_is_meal(I))
			return I
		if(!best_raw)
			best_raw = I
			best_raw_dist = 0
	for(var/atom/movable/thing in oview(DWARF_AI_SIGHT, H))
		if(!same_storey(H, thing))
			continue
		var/dist = get_dist(H, thing)
		if(isitem(thing) && dwarf_ai_is_edible(thing) && dwarf_ai_usable(H, controller, thing))
			if(dwarf_ai_is_meal(thing))
				if(dist < best_cooked_dist)
					best_cooked_dist = dist
					best_cooked = thing
			else if(dist < best_raw_dist)
				best_raw_dist = dist
				best_raw = thing
			continue
		if(istype(thing, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, thing))
			if(dist >= best_cooked_dist && dist >= best_raw_dist)
				continue
			for(var/atom/movable/inner in thing.contents)
				if(!isitem(inner) || !dwarf_ai_is_edible(inner) || !dwarf_ai_usable(H, controller, inner))
					continue
				if(dwarf_ai_is_meal(inner))
					if(dist < best_cooked_dist)
						best_cooked_dist = dist
						best_cooked = inner
				else if(dist < best_raw_dist)
					best_raw_dist = dist
					best_raw = inner
	if(best_cooked || best_raw)
		return best_cooked || best_raw
	for(var/atom/movable/thing as anything in dwarf_ai_supply_candidates(H, DWARF_AI_SIGHT))
		var/dist = dwarf_ai_storey_dist(H, thing)
		if(isitem(thing) && dwarf_ai_is_edible(thing) && dwarf_ai_usable(H, controller, thing))
			if(dwarf_ai_is_meal(thing))
				if(dist < best_cooked_dist)
					best_cooked_dist = dist
					best_cooked = thing
			else if(dist < best_raw_dist)
				best_raw_dist = dist
				best_raw = thing
			continue
		if(istype(thing, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, thing, TRUE))
			if(dist >= best_cooked_dist && dist >= best_raw_dist)
				continue
			for(var/atom/movable/inner in thing.contents)
				if(!isitem(inner) || !dwarf_ai_is_edible(inner) || !dwarf_ai_usable(H, controller, inner))
					continue
				if(dwarf_ai_is_meal(inner))
					if(dist < best_cooked_dist)
						best_cooked_dist = dist
						best_cooked = inner
				else if(dist < best_raw_dist)
					best_raw_dist = dist
					best_raw = inner
	return best_cooked || best_raw

/// The best drink source H can reach (alcohol preferred over water): held/stowed vessels,
/// loose/crated vessels (drinks, flasks, waterskins, cups, flagons), barrels, or open water across connected storeys.
/proc/dwarf_ai_find_drink(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/atom/best_booze
	var/best_booze_dist = INFINITY
	var/atom/best_plain
	var/best_plain_dist = INFINITY

	for(var/obj/item/I in H.held_items)
		if(!dwarf_ai_usable(H, controller, I) || !dwarf_ai_is_drink_vessel(I))
			continue
		var/obj/item/reagent_containers/C = I
		if(dwarf_ai_drink_quality(C.reagents) >= 2)
			return I
		if(!best_plain)
			best_plain = I
			best_plain_dist = 0
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(!dwarf_ai_usable(H, controller, I) || !dwarf_ai_is_drink_vessel(I))
			continue
		var/obj/item/reagent_containers/C = I
		if(dwarf_ai_drink_quality(C.reagents) >= 2)
			return I
		if(!best_plain)
			best_plain = I
			best_plain_dist = 0

	for(var/atom/movable/thing in oview(DWARF_AI_SIGHT, H))
		if(!same_storey(H, thing))
			continue
		var/dist = get_dist(H, thing)
		if(dwarf_ai_is_drink_vessel(thing) && dwarf_ai_usable(H, controller, thing))
			var/obj/item/reagent_containers/C = thing
			if(dwarf_ai_drink_quality(C.reagents) >= 2)
				if(dist < best_booze_dist)
					best_booze_dist = dist
					best_booze = thing
			else if(dist < best_plain_dist)
				best_plain_dist = dist
				best_plain = thing
			continue
		if(istype(thing, /obj/structure/barrel) && dwarf_ai_usable(H, controller, thing))
			var/obj/structure/barrel/B = thing
			if(dwarf_ai_drink_quality(B.reagents) >= 2)
				if(dist < best_booze_dist)
					best_booze_dist = dist
					best_booze = thing
			else if(dist < best_plain_dist)
				best_plain_dist = dist
				best_plain = thing
			continue
		if(istype(thing, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, thing))
			if(dist >= best_booze_dist && dist >= best_plain_dist)
				continue
			for(var/atom/movable/inner in thing.contents)
				if(!dwarf_ai_is_drink_vessel(inner) || !dwarf_ai_usable(H, controller, inner))
					continue
				var/obj/item/reagent_containers/C = inner
				if(dwarf_ai_drink_quality(C.reagents) >= 2)
					if(dist < best_booze_dist)
						best_booze_dist = dist
						best_booze = inner
				else if(dist < best_plain_dist)
					best_plain_dist = dist
					best_plain = inner

	if(best_booze)
		return best_booze

	var/my_storey = storey_of(H)
	if(!GLOB.storey_pieces_count || my_storey == 0)
		for(var/turf/open/water/W in view(DWARF_AI_SIGHT, H))
			if(W.frozen || controller.has_failed(W) || !same_storey(H, W))
				continue
			var/dist = get_dist(H, W)
			if(dist < best_plain_dist)
				best_plain_dist = dist
				best_plain = W
	else if(STOREY_IS_ROCK(my_storey) && world.time >= controller.blackboard["dwarf_cave_water_shut"])
		var/obj/structure/storey/dug/pool
		var/pool_dist = best_plain_dist
		for(var/turf/T as anything in RANGE_TURFS(DWARF_AI_SIGHT, H))
			var/obj/structure/storey/dug/D = storey_piece_at(T, my_storey, /obj/structure/storey/dug)
			if(!D || D.fluid != "water" || controller.has_failed(D))
				continue
			var/dist = get_dist(H, T)
			if(dist < pool_dist)
				pool_dist = dist
				pool = D
		// Most caves with water have rock between them and the fortress: one look for a way is enough for all of it.
		if(pool && isnull(dwarf_ai_path(H, pool, 1, my_storey)))
			controller.blackboard["dwarf_cave_water_shut"] = world.time + DWARF_AI_FAIL_TIME * 5
		else if(pool)
			best_plain_dist = pool_dist
			best_plain = pool
	if(length(GLOB.loose_liquids))
		best_plain = dwarf_ai_loose_water(H, controller, DWARF_AI_SIGHT, best_plain_dist) || best_plain
	if(best_plain)
		return best_plain

	for(var/atom/movable/thing as anything in dwarf_ai_supply_candidates(H, DWARF_AI_SIGHT))
		var/dist = dwarf_ai_storey_dist(H, thing)
		if(dwarf_ai_is_drink_vessel(thing) && dwarf_ai_usable(H, controller, thing))
			var/obj/item/reagent_containers/C = thing
			if(dwarf_ai_drink_quality(C.reagents) >= 2)
				if(dist < best_booze_dist)
					best_booze_dist = dist
					best_booze = thing
			else if(dist < best_plain_dist)
				best_plain_dist = dist
				best_plain = thing
			continue
		if(istype(thing, /obj/structure/barrel) && dwarf_ai_usable(H, controller, thing))
			var/obj/structure/barrel/B = thing
			if(dwarf_ai_drink_quality(B.reagents) >= 2)
				if(dist < best_booze_dist)
					best_booze_dist = dist
					best_booze = thing
			else if(dist < best_plain_dist)
				best_plain_dist = dist
				best_plain = thing
			continue
		if(istype(thing, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, thing, TRUE))
			if(dist >= best_booze_dist && dist >= best_plain_dist)
				continue
			for(var/atom/movable/inner in thing.contents)
				if(!dwarf_ai_is_drink_vessel(inner) || !dwarf_ai_usable(H, controller, inner))
					continue
				var/obj/item/reagent_containers/C = inner
				if(dwarf_ai_drink_quality(C.reagents) >= 2)
					if(dist < best_booze_dist)
						best_booze_dist = dist
						best_booze = inner
				else if(dist < best_plain_dist)
					best_plain_dist = dist
					best_plain = inner
	if(best_booze || best_plain)
		return best_booze || best_plain
	if(GLOB.storey_pieces_count && my_storey != 0 && abs(my_storey) <= DWARF_AI_MAX_STOREY_DELTA)
		for(var/turf/open/water/W in range(DWARF_AI_SIGHT, H))
			if(W.frozen || controller.has_failed(W))
				continue
			if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, W, 0))
				continue
			var/dist = get_dist(H, W) + abs(my_storey) * 8
			if(dist < best_plain_dist)
				best_plain_dist = dist
				best_plain = W
	return best_plain

/// One step in a random direction (biased toward the embark hub when drifted far) onto ground the dwarf can stand on.
/proc/dwarf_ai_wander(mob/living/carbon/human/H)
	if(H.buckled || H.pulledby || !isturf(H.loc))
		return
	var/direction = pick(GLOB.cardinals)
	var/atom/hub = dwarf_ai_hub(H)
	if(hub && get_dist(H, hub) > DWARF_AI_HUB_RANGE && prob(70))
		direction = get_dir(H, hub)
	var/turf/T = get_step(H, direction)
	var/my_storey = storey_of(H)
	if(!storey_walkable(T, my_storey) || T.is_blocked_turf(TRUE, storey = my_storey))
		return
	if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, T, my_storey))
		return
	if(!my_storey && (istype(T, /turf/open/water) || istype(T, /turf/open/openspace)))
		return
	var/obj/structure/storey/dug/D = my_storey < 0 ? storey_piece_at(T, my_storey, /obj/structure/storey/dug) : null
	if(D?.fluid || liquid_covers(T, my_storey, 1))
		return
	for(var/mob/living/worker in T) // any storey: checked here
		if(LAZYLEN(worker.do_afters) && same_storey(H, worker))
			return // changing places with them would break off their work
	H.Move(T, direction, DELAY_TO_GLIDE_SIZE(0.5 SECONDS))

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
	H.set_glide_size(DELAY_TO_GLIDE_SIZE(action_cooldown))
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
	controller.current_movement_target = dwarf_ai_move_target(target)
	controller.blackboard[BB_DWARF_TARGET] = target

/datum/ai_behavior/dwarf_need/perform(delta_time, datum/ai_controller/dwarf/controller, atom/target)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	var/atom/reach = dwarf_ai_move_target(target)
	if(QDELETED(target) || !usable(H, controller, target) || storey_of(H) != dwarf_ai_target_storey(controller, reach) || !H.Adjacent(reach))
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

/datum/ai_behavior/dwarf_need/eat/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/food)
	if(!dwarf_ai_is_edible(food) || !dwarf_ai_take_item(H, food, controller))
		return FALSE
	H.a_intent = INTENT_HELP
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
	if(istype(target, /obj/effect/liquid))
		var/obj/effect/liquid/L = target
		if(L.kind != LIQUID_WATER || L.is_frozen() || !same_storey(H, L))
			return FALSE
		playsound(H, 'sound/items/drink.ogg', rand(10, 50), TRUE)
		H.adjust_hydration(rand(50, 90), /datum/reagent/water)
		H.limb_touch(L)
		H.visible_message(span_notice("[H] drinks from [L]."))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 3 SECONDS
		return TRUE
	if(istype(target, /obj/structure/barrel))
		var/obj/structure/barrel/B = target
		if(!same_storey(H, B) || dwarf_ai_drink_quality(B.reagents) <= 0)
			return FALSE
		if(!B.open)
			B.open = TRUE
			B.reagents.flags = OPENCONTAINER
			B.update_appearance()
		var/trans = B.reagents.trans_to(H, 15, transfered_by = H, methods = INGEST)
		if(trans <= 0)
			return FALSE
		B.update_appearance()
		playsound(H, 'sound/items/drink.ogg', rand(10, 50), TRUE)
		H.limb_touch(B)
		H.visible_message(span_notice("[H] drinks from [B]."))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 3 SECONDS
		return TRUE
	var/obj/item/reagent_containers/drink = target
	if(!dwarf_ai_is_drink_vessel(drink) || !dwarf_ai_take_item(H, drink, controller))
		return FALSE
	H.a_intent = INTENT_HELP
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 5 SECONDS
	INVOKE_ASYNC(drink, TYPE_PROC_REF(/obj/item, melee_attack_chain), H, H)
	return TRUE

/datum/ai_behavior/dwarf_need/extinguish_fire/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/effect/fortress_fire/F)
	return !QDELETED(F) && isturf(F.loc) && dwarf_ai_storey_near(H, F)

/datum/ai_behavior/dwarf_need/extinguish_fire/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/effect/fortress_fire/F)
	if(QDELETED(F) || !isturf(F.loc) || !same_storey(H, F))
		return FALSE
	var/turf/T = F.loc
	var/own_storey = storey_of(F)
	H.face_atom(F)
	H.limb_touch(F)
	if(!put_out_fortress_fire(T, own_storey))
		return FALSE
	H.visible_message(span_notice("[H] beats out the flames on [T]."))
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 2 SECONDS
	return TRUE

/datum/ai_behavior/dwarf_need/rest/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bed/hospital/bed)
	if(length(bed.buckled_mobs) || !same_storey(H, bed))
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
#undef DWARF_AI_FIRE_SIGHT
#undef DWARF_AI_HUB_RANGE
