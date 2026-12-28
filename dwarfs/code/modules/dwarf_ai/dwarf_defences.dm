// Dwarf AI: the fortress's defences (mechanisms/).
//
// - A siege engine with orders to be kept loaded gets its bolt or stone. One ordered to fire at
//   enemies has one dwarf beside it while the fortress is under attack, who looses it when an enemy
//   comes into its arc and loads it again. An enemy that gets near drives the dwarf off, like
//   any other civilian.
// - Traps that went off are set again, and jammed ones cleared, once no attack is on. Planks that attackers
//   laid over the water are taken up.
//
// Who may do this is the labor FORTRESS_LABOR_DEFENCE of the work details.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
/// How far a dwarf goes to work an engine, and to set a trap.
#define DWARF_ENGINE_REACH 35
#define DWARF_TRAP_REACH 18

/// TRUE while attackers are on their way or here.
/proc/fortress_under_attack()
	return GLOB.fortress?.siege && !GLOB.fortress.siege.retreat_at

/// The nearest thing of type in GLOB.fortress_defences that H can go and work, or null.
/proc/dwarf_ai_defence_near(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, reach, datum/callback/wanted)
	RETURN_TYPE(/obj/structure)
	var/best = INFINITY
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/obj/structure/S as anything in GLOB.fortress_defences)
		if(S.z != H.z || !isturf(S.loc) || !same_storey(H, S) || controller.has_failed(S))
			continue
		var/distance = get_dist(H, S)
		if(distance > reach || distance >= best || !wanted.Invoke(S, H) || !fort.burrow_allows_tile(H, S.loc, storey_of(S)))
			continue
		best = distance
		. = S

/proc/dwarf_ai_wants_engine(obj/structure/siege_engine/engine, mob/living/carbon/human/H)
	if(!istype(engine) || engine.orders == SIEGE_ORDER_IDLE || !engine.free_for(H))
		return FALSE
	return !engine.loaded() || (engine.orders == SIEGE_ORDER_FIRE && (fortress_under_attack() || engine.find_target(TRUE)))

/// Sends H to a siege engine that wants it. Returns TRUE when it is busy there.
/proc/dwarf_ai_siege_engines(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!length(GLOB.fortress_defences) || !can_work_labor(H, FORTRESS_LABOR_DEFENCE))
		return FALSE
	var/obj/structure/siege_engine/engine = dwarf_ai_defence_near(H, controller, DWARF_ENGINE_REACH, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_wants_engine)))
	if(!engine)
		return FALSE
	if(!engine.loaded())
		var/obj/item/ammo = dwarf_ai_siege_ammo(H, engine)
		if(!ammo)
			ammo = dwarf_ai_find_siege_ammo(H, controller, engine)
			if(!ammo)
				return FALSE
			engine.take(H)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, ammo)
			return TRUE
	engine.take(H)
	// Loaded, nothing to shoot at yet and already beside it: wait there.
	if(engine.loaded() && H.Adjacent(engine) && !engine.find_target(TRUE))
		H.face_atom(engine)
		return TRUE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/work_engine, engine)
	return TRUE

/// Ammunition for engine in H's hands, or null.
/proc/dwarf_ai_siege_ammo(mob/living/carbon/human/H, obj/structure/siege_engine/engine)
	RETURN_TYPE(/obj/item)
	for(var/obj/item/I in H.held_items)
		if(engine.takes(I))
			return I

/// The ammunition nearest to H in sight, loose or in a crate, or null.
/proc/dwarf_ai_find_siege_ammo(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/siege_engine/engine)
	RETURN_TYPE(/obj/item)
	var/best = INFINITY
	for(var/atom/movable/AM as anything in view(DWARF_TRAP_REACH, H))
		if(!same_storey(H, AM) || get_dist(H, AM) >= best)
			continue
		if(isitem(AM))
			if(engine.takes(AM) && dwarf_ai_item_accessible(H, controller, AM))
				best = get_dist(H, AM)
				. = AM
		else if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			for(var/obj/item/inner in AM.contents)
				if(engine.takes(inner) && !controller.has_failed(inner))
					best = get_dist(H, AM)
					. = inner
					break

/proc/dwarf_ai_wants_trap(obj/structure/S, mob/living/carbon/human/H)
	var/obj/structure/stone_fall_trap/stones = S
	if(istype(stones))
		return !stones.loaded
	var/obj/structure/cage_trap/cage = S
	if(istype(cage))
		return !cage.loaded && !cage.captive
	var/obj/structure/plank_bridge/planks = S
	if(istype(planks))
		return planks.enemy_laid && !storey_locate_at(/mob/living, planks.loc, planks.storey)
	var/obj/structure/weapon_trap/weapons = S
	return istype(weapons) && weapons.jammed

/// Sends H to set a trap that went off. Returns TRUE when it is on its way.
/proc/dwarf_ai_traps(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!length(GLOB.fortress_defences) || GLOB.fortress?.siege || !can_work_labor(H, FORTRESS_LABOR_DEFENCE))
		return FALSE
	var/obj/structure/trap = dwarf_ai_defence_near(H, controller, DWARF_TRAP_REACH, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_wants_trap)))
	if(!trap)
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/set_trap, trap)
	return TRUE

// ---- behaviors ------------------------------------------------------------------------

/datum/ai_behavior/dwarf_need/work_engine/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/siege_engine/engine)
	return same_storey(H, engine) && engine.free_for(H)

/datum/ai_behavior/dwarf_need/work_engine/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/siege_engine/engine)
	engine.take(H)
	if(engine.loaded())
		var/mob/living/target = engine.orders == SIEGE_ORDER_FIRE ? engine.find_target(TRUE) : null
		if(target)
			engine.loose(H, get_turf(target))
			controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 2 SECONDS
		return TRUE
	var/obj/item/ammo = dwarf_ai_siege_ammo(H, engine)
	if(!ammo)
		return FALSE
	H.face_atom(engine)
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 20 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_load_engine), H, controller, engine, ammo)
	return TRUE

/// Loads engine, then lets the planner go on.
/proc/dwarf_ai_load_engine(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/siege_engine/engine, obj/item/ammo)
	engine.load(H, ammo)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_behavior/dwarf_need/set_trap/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/trap)
	return same_storey(H, trap) && dwarf_ai_wants_trap(trap, H)

/datum/ai_behavior/dwarf_need/set_trap/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/trap)
	H.face_atom(trap)
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 10 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_set_trap), H, controller, trap)
	return TRUE

/// Sets trap the way a player's empty hand would, then lets the planner go on.
/proc/dwarf_ai_set_trap(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/trap)
	H.a_intent = INTENT_HELP
	trap.attack_hand(H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

#undef BB_DWARF_BUSY_UNTIL
#undef DWARF_ENGINE_REACH
#undef DWARF_TRAP_REACH
