// The people of a settlement and the party's companions (Adventure Mode). All of them
// are run by scripts, on the dwarf AI's own movement, fighting and needs (dwarf_ai.dm),
// so they eat, drink, walk, open doors and swing weapons by the rules players do.
//
// A settlement's people are made once, kept by name with the place, and stand about
// their own part of it. The dead stay dead. Click one with an empty hand on help
// intent, or use Talk To, to open the talk window (adventure_ui.dm).
//
// Roles: the leader gives quests, the trader buys and sells, guards fight what
// threatens the place, a wanderer may join the party.

#define BB_DWARF_THREAT "dwarf_threat"
#define BB_DWARF_TARGET "dwarf_target"
#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define BB_DWARF_NEXT_THINK "dwarf_next_think"

/// Hired companions a party may have.
#define ADVENTURE_COMPANIONS 2
/// Below this share of health a companion or guard runs.
#define ADVENTURE_HURT 0.35
#define ADVENTURE_FOLLOW_RANGE 3
#define ADVENTURE_HOME_RANGE 5
#define ADVENTURE_SIGHT 10

/mob/living/carbon/human
	/// One of a settlement's people: list("name", "race", "gender", "role", "dead").
	var/list/adventure_role
	/// A companion told to wait stays where it is.
	var/adventure_waiting = FALSE

/// The people a settlement of this size has, by role.
/datum/adventure_state/proc/settlement_roles()
	. = list("leader", "trader", "guard", "guard", "wanderer", "villager", "villager")
	if(place["large"])
		. += list("guard", "wanderer", "villager", "villager")

/// A role as it is said here.
/datum/adventure_state/proc/role_name(role)
	if(role != "leader")
		return role
	switch(place["race"])
		if("dwarf")
			return "expedition leader"
		if("elf")
			return "druid"
	return "mayor"

/// Names the people of a new settlement.
/datum/adventure_state/proc/make_residents()
	. = list()
	if(place["kind"] != "settlement")
		return
	var/race = place["race"] == "dwarf" ? "dwarf" : "human" // elves have no body of their own yet
	for(var/role in settlement_roles())
		. += list(list("name" = "", "race" = race, "gender" = pick(MALE, FEMALE), "role" = role))

/// Where a resident lives.
/datum/adventure_state/proc/resident_spot(role)
	var/turf/T
	switch(role)
		if("leader")
			T = at(0, 13)
		if("trader")
			T = at(3, 2)
		if("guard")
			T = at(pick(-4, 4), pick(-5, 5))
		if("wanderer", "retired adventurer")
			T = at(rand(-2, 2), -10)
		else
			T = at(pick(-15, 15), pick(-11, 0, 11))
	if(!T || T.is_blocked_turf(storey = 0))
		for(var/turf/near in range(2, T || centre))
			if(isopenturf(near) && !near.is_blocked_turf(storey = 0))
				return near
	return T || centre

/datum/adventure_state/proc/resident_outfit(role)
	switch(role)
		if("guard")
			return /datum/outfit/dwarf/speardwarf
		if("wanderer")
			return pick(/datum/outfit/dwarf/swordsdwarf, /datum/outfit/dwarf/axedwarf, /datum/outfit/dwarf/hammerdwarf)
	return /datum/outfit/dwarf

/datum/adventure_state/proc/resident_skills(role)
	switch(role)
		if("guard")
			return list("spear" = SKILL_LEVEL_COMPETENT)
		if("wanderer")
			return list("sword" = SKILL_LEVEL_ADEQUATE, "axe" = SKILL_LEVEL_ADEQUATE, "hammer" = SKILL_LEVEL_ADEQUATE, "medicine" = SKILL_LEVEL_NOVICE)
	return null

/// Puts a resident in the world.
/datum/adventure_state/proc/spawn_resident(list/resident, turf/T)
	T ||= resident_spot(resident["role"])
	var/role = resident["role"]
	var/mob/living/carbon/human/H = adventure_make_person(T, resident["race"], resident["gender"], resident["name"], resident_outfit(role), resident_skills(role))
	resident["name"] = H.real_name
	// One of the place's people, not of a fortress.
	GLOB.dwarf_list -= H
	H.adventure_role = resident
	RegisterSignal(H, COMSIG_LIVING_DEATH, PROC_REF(on_resident_death))
	adventure_ai_take(H, role == "guard" ? /datum/ai_controller/dwarf/townsfolk/guard : /datum/ai_controller/dwarf/townsfolk)
	return H

/// Somebody who came to live here: kept with the place, once.
/datum/adventure_state/proc/add_resident(list/resident, turf/T)
	var/list/state = GLOB.fortress.adventure_place
	if(!islist(state))
		return null
	for(var/list/known in state["residents"])
		if(known["name"] == resident["name"])
			return null
	state["residents"] += list(resident)
	return spawn_resident(resident, T)

/datum/adventure_state/proc/on_resident_death(mob/living/carbon/human/H)
	SIGNAL_HANDLER
	H.adventure_role?["dead"] = TRUE

/// H, one of the place's people, joins the party. Returns null, or why not.
/datum/adventure_state/proc/hire(mob/living/carbon/human/H)
	if(H.adventure_role?["role"] != "wanderer" || H.stat != CONSCIOUS)
		return "They have no wish to travel."
	if(length(companions) >= ADVENTURE_COMPANIONS)
		return "Your party has company enough."
	var/price = hire_price()
	if(coin < price)
		return "They ask [price] coins, and the purse holds [coin]."
	coin -= price
	var/list/residents = GLOB.fortress.adventure_place["residents"]
	residents -= list(H.adventure_role)
	UnregisterSignal(H, COMSIG_LIVING_DEATH)
	add_companion(H)
	story("[H.real_name] joined the party in [place["name"]].")
	return null

/// People come along for less with a party they have heard of.
/datum/adventure_state/proc/hire_price()
	return max(60 - renown * 2, 10)

// ---- the AI ----------------------------------------------------------------------

/// Hands H to an AI of this type, waking it if it was asleep.
/proc/adventure_ai_take(mob/living/carbon/human/H, controller_type)
	if(H.client || H.stat == DEAD)
		return FALSE
	REMOVE_TRAIT(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	if(istype(H.ai_controller, controller_type))
		H.ai_controller.set_ai_status(AI_STATUS_ON)
		return TRUE
	if(H.ai_controller)
		QDEL_NULL(H.ai_controller)
	new controller_type(H)
	return TRUE

/proc/adventure_ai_running(mob/living/carbon/human/H)
	return istype(H.ai_controller, /datum/ai_controller/dwarf/companion) && H.ai_controller.ai_status == AI_STATUS_ON

/datum/ai_controller/dwarf/companion
	planning_subtrees = list(/datum/ai_planning_subtree/adventurer)

/datum/ai_controller/dwarf/townsfolk
	planning_subtrees = list(/datum/ai_planning_subtree/adventurer)
	/// Stands and fights instead of running.
	var/fights = FALSE
	/// Where it lives.
	var/turf/home

/datum/ai_controller/dwarf/townsfolk/guard
	fights = TRUE

/datum/ai_controller/dwarf/townsfolk/TryPossessPawn(atom/new_pawn)
	. = ..()
	home = get_turf(new_pawn)

/// The player H follows: the leader if they are here, else the nearest party member
/// somebody plays.
/datum/adventure_state/proc/leader_for(mob/living/carbon/human/H)
	var/mob/living/carbon/human/boss = bodies[leader]
	if(boss?.client && boss.stat != DEAD && boss != H)
		return boss
	var/closest = INFINITY
	for(var/mob/living/carbon/human/member as anything in living_members())
		if(member == H || !member.client)
			continue
		var/distance = get_dist(member, H)
		if(distance < closest)
			closest = distance
			. = member

/datum/ai_planning_subtree/adventurer/SelectBehaviors(datum/ai_controller/dwarf/controller, delta_time)
	var/mob/living/carbon/human/H = controller.pawn
	if(H.stat != CONSCIOUS || H.incapacitated(ignore_restraints = TRUE) || world.time < controller.blackboard[BB_DWARF_BUSY_UNTIL])
		return SUBTREE_RETURN_FINISH_PLANNING
	var/datum/ai_controller/dwarf/townsfolk/townsfolk = controller
	var/resident = istype(townsfolk)
	var/mob/living/threat = dwarf_ai_threat(H, ADVENTURE_SIGHT)
	if(threat)
		var/fights = (!resident || townsfolk.fights) && H.health > H.maxHealth * ADVENTURE_HURT && !controller.has_failed(threat)
		if(fights)
			controller.queue_behavior(/datum/ai_behavior/dwarf_fight/adventurer, threat)
			return SUBTREE_RETURN_FINISH_PLANNING
		if(get_dist(H, threat) <= 6)
			controller.blackboard[BB_DWARF_THREAT] = threat
			controller.queue_behavior(/datum/ai_behavior/dwarf_flee)
			return SUBTREE_RETURN_FINISH_PLANNING
	if(world.time < controller.blackboard[BB_DWARF_NEXT_THINK])
		return SUBTREE_RETURN_FINISH_PLANNING
	controller.blackboard[BB_DWARF_NEXT_THINK] = world.time + 1 SECONDS
	if(dwarf_ai_basic_needs(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING
	if(resident)
		if(get_dist(H, townsfolk.home) > ADVENTURE_HOME_RANGE && !controller.has_failed(townsfolk.home))
			controller.queue_behavior(/datum/ai_behavior/dwarf_march, townsfolk.home)
		else if(prob(15))
			dwarf_ai_wander(H)
		return SUBTREE_RETURN_FINISH_PLANNING
	var/mob/living/carbon/human/boss = H.adventure_waiting ? null : GLOB.adventure?.leader_for(H)
	if(boss && get_dist(H, boss) > ADVENTURE_FOLLOW_RANGE && same_storey(H, boss) && H.z == boss.z)
		controller.queue_behavior(/datum/ai_behavior/adventure_follow, boss)
	return SUBTREE_RETURN_FINISH_PLANNING

/// Fights without a squad's orders.
/datum/ai_behavior/dwarf_fight/adventurer/may_fight(mob/living/carbon/human/H)
	return H.health > H.maxHealth * ADVENTURE_HURT

/// Walks to the party's leader.
/datum/ai_behavior/adventure_follow
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM
	required_distance = 2
	action_cooldown = 0.5 SECONDS

/datum/ai_behavior/adventure_follow/setup(datum/ai_controller/controller, atom/target)
	. = ..()
	if(QDELETED(target))
		return FALSE
	controller.current_movement_target = target

/datum/ai_behavior/adventure_follow/perform(delta_time, datum/ai_controller/dwarf/controller, mob/living/target)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	if(QDELETED(target) || get_dist(H, target) <= required_distance || !same_storey(H, target))
		finish_action(controller, TRUE)
	else if(dwarf_ai_threat(H, ADVENTURE_SIGHT))
		finish_action(controller, TRUE) // a fight comes first

#undef BB_DWARF_THREAT
#undef BB_DWARF_TARGET
#undef BB_DWARF_BUSY_UNTIL
#undef BB_DWARF_NEXT_THINK
#undef ADVENTURE_COMPANIONS
#undef ADVENTURE_HURT
#undef ADVENTURE_FOLLOW_RANGE
#undef ADVENTURE_HOME_RANGE
#undef ADVENTURE_SIGHT
