// The people of a settlement and the party's companions (Adventure Mode). All of them
// are run by scripts, on the dwarf AI's own movement, fighting and needs (dwarf_ai.dm),
// so they eat, drink, walk, open doors and swing weapons by the rules players do.
//
// A settlement's people are made once and kept with the place: name, looks, job and bed.
// The dead stay dead. Everybody works at their own trade by day, drinks or dances in the
// tavern in the evening and sleeps at home (adventure_town_work.dm). Click one with an
// empty hand on help intent, or use Talk To, to open the talk window (adventure_ui.dm).
//
// Roles: the leader gives quests; the trader, the grocer and in a large place the outfitter
// buy and sell; guards fight what threatens the place; a wanderer may join the party. The
// smith, baker, innkeeper, performer, gardener, woodcutter, herder and water carrier keep
// the place going. Elves have a bowyer and a weaver and no smith (adventure_town_elves.dm).

#define BB_DWARF_THREAT "dwarf_threat"
#define BB_DWARF_TARGET "dwarf_target"
#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define BB_DWARF_NEXT_THINK "dwarf_next_think"

/// Hired companions a party may have.
#define ADVENTURE_COMPANIONS 2
#define ADVENTURE_FOLLOW_RANGE 3
#define ADVENTURE_HOME_RANGE 5
#define ADVENTURE_SIGHT 10

/mob/living/carbon/human
	/// One of a settlement's people: list("name", "race", "gender", "role", "look", "dead"), and
	/// where they sleep and sit: "bed", "table", "seat", "stall", "watch" (adventure_town_life.dm).
	var/list/adventure_role
	/// A companion told to wait stays where it is.
	var/adventure_waiting = FALSE

/// The people a settlement of this size has, by role.
/datum/adventure_state/proc/settlement_roles()
	. = list("leader", "trader", "grocer", "smith", "baker", "innkeeper", "performer", "gardener", "woodcutter", "herder", "carrier", "guard", "guard", "wanderer")
	if(is_elven())
		. -= "smith"
		. += list("bowyer", "weaver")
	if(place["large"])
		. += list("guard", "outfitter", "wanderer", "villager", "villager", "villager")

/// A role as it is said here.
/datum/adventure_state/proc/role_name(role)
	switch(role)
		if("performer")
			return "bard"
		if("carrier")
			return "water carrier"
		if("woodcutter")
			if(is_elven())
				return "wood gatherer"
		if("leader")
			switch(place["race"])
				if("dwarf")
					return "expedition leader"
				if("elf")
					return "druid"
			return "mayor"
	return role

/// Names the people of a new settlement.
/datum/adventure_state/proc/make_residents()
	. = list()
	if(place["kind"] == "dark fortress")
		return make_captives()
	if(place["kind"] != "settlement")
		return
	var/race = (place["race"] in list("dwarf", "elf")) ? place["race"] : "human"
	for(var/role in settlement_roles())
		. += list(list("name" = "", "race" = race, "gender" = pick(MALE, FEMALE), "role" = role))

/// Where a resident is when the party comes in.
/datum/adventure_state/proc/resident_spot(list/resident)
	var/turf/T = town?.turf_at(town.start_spot(resident))
	if(T)
		return T
	// A place built before towns had plans.
	switch(resident["role"])
		if("leader")
			T = at(0, 13)
		if("trader")
			T = at(3, 2)
		if("guard")
			T = at(pick(-4, 4), pick(-5, 5))
		if("captive")
			T = captive_spot(resident)
			if(T)
				return T
		if("wanderer", "retired adventurer", "traveller")
			T = captive_spot(resident) || at(rand(-2, 2), -10)
		else
			T = at(pick(-15, 15), pick(-11, 0, 11))
	if(!T || T.is_blocked_turf(storey = 0))
		for(var/turf/near in range(2, T || centre))
			if(isopenturf(near) && !near.is_blocked_turf(storey = 0))
				return near
	return T || centre

/datum/adventure_state/proc/resident_outfit(role)
	if(is_elven() && role != "captive" && role != "retired adventurer")
		return elf_outfit(role)
	switch(role)
		if("guard")
			return /datum/outfit/dwarf/speardwarf
		if("wanderer")
			return pick(/datum/outfit/dwarf/swordsdwarf, /datum/outfit/dwarf/axedwarf, /datum/outfit/dwarf/hammerdwarf)
		if("smith")
			return /datum/outfit/dwarf/blacksmith/town
		if("gardener")
			return /datum/outfit/dwarf/farmer/town
		if("woodcutter")
			return /datum/outfit/dwarf/logger
		if("herder")
			return /datum/outfit/dwarf/herder
		if("performer")
			return /datum/outfit/dwarf/bard
		if("captive")
			return /datum/outfit/captive
		if("traveller")
			return /datum/outfit/dwarf/traveller
	return /datum/outfit/dwarf

/// Both hands free for the hammer and the tongs, which hangs on the belt in between.
/datum/outfit/dwarf/blacksmith/town
	name = "Town smith"
	belt = null
	belt_materials = null

/datum/outfit/dwarf/farmer/town
	name = "Town gardener"
	head = null
	head_materials = null

/datum/outfit/dwarf/herder
	name = "Herder"
	l_hand = /obj/item/reagent_containers/glass/bucket

/datum/outfit/dwarf/traveller
	name = "Traveller"
	back = /obj/item/storage/satchel

/datum/outfit/dwarf/bard
	name = "Bard"
	l_hand = /obj/item/lute

/datum/adventure_state/proc/resident_skills(role)
	if(is_elven())
		switch(role)
			if("guard")
				return list("spear" = SKILL_LEVEL_ADEQUATE, "bow" = SKILL_LEVEL_COMPETENT)
			if("wanderer")
				return list("spear" = SKILL_LEVEL_ADEQUATE, "bow" = SKILL_LEVEL_ADEQUATE, "medicine" = SKILL_LEVEL_NOVICE)
			if("bowyer")
				return list("carpentry" = SKILL_LEVEL_COMPETENT)
			if("weaver")
				return list("tailoring" = SKILL_LEVEL_COMPETENT)
	switch(role)
		if("guard")
			return list("spear" = SKILL_LEVEL_COMPETENT)
		if("wanderer")
			return list("sword" = SKILL_LEVEL_ADEQUATE, "axe" = SKILL_LEVEL_ADEQUATE, "hammer" = SKILL_LEVEL_ADEQUATE, "medicine" = SKILL_LEVEL_NOVICE)
		if("smith")
			return list("smithing" = SKILL_LEVEL_COMPETENT)
		if("baker", "innkeeper")
			return list("cooking" = SKILL_LEVEL_COMPETENT)
		if("gardener", "herder")
			return list("farming" = SKILL_LEVEL_COMPETENT)
		if("woodcutter")
			return list("logging" = SKILL_LEVEL_COMPETENT)
	return null

/// What a person looks like, for coming back the same: kept with a resident.
/proc/adventure_look(mob/living/carbon/human/H)
	return list("skin" = H.skin_tone, "hair" = H.hairstyle, "beard" = H.facial_hairstyle, "hair_colour" = H.hair_color, "eyes" = H.eye_color, "tunic" = H.w_uniform?.icon_state)

/proc/adventure_wear_look(mob/living/carbon/human/H, list/look)
	H.skin_tone = look["skin"]
	H.hairstyle = look["hair"]
	H.facial_hairstyle = look["beard"]
	H.hair_color = look["hair_colour"]
	H.facial_hair_color = look["hair_colour"]
	H.eye_color = look["eyes"]
	var/obj/item/clothing/under/tunic/tunic = H.w_uniform
	if(istype(tunic) && findtext(look["tunic"], "tunic_") == 1)
		tunic.name = initial(tunic.name)
		tunic.select_color(copytext(look["tunic"], 7))
		H.update_inv_w_uniform()
	H.update_body()
	H.update_hair()
	H.update_body_parts()

/// Puts a resident in the world.
/datum/adventure_state/proc/spawn_resident(list/resident, turf/T)
	T ||= resident_spot(resident)
	var/role = resident["role"]
	var/mob/living/carbon/human/H = adventure_make_person(T, resident["race"], resident["gender"], resident["name"], resident_outfit(role), resident_skills(role))
	resident["name"] = H.real_name
	if(islist(resident["look"]))
		adventure_wear_look(H, resident["look"])
	else
		resident["look"] = adventure_look(H)
	adventure_teach_tongues(H)
	// One of the place's people, not of a fortress.
	GLOB.dwarf_list -= H
	H.adventure_role = resident
	RegisterSignal(H, COMSIG_LIVING_DEATH, PROC_REF(on_resident_death))
	switch(role)
		if("guard")
			adventure_ai_take(H, /datum/ai_controller/dwarf/townsfolk/guard)
		if("captive")
			chain_up(H)
			adventure_ai_take(H, /datum/ai_controller/dwarf/townsfolk/captive)
		else
			adventure_ai_take(H, /datum/ai_controller/dwarf/townsfolk)
	return H

/// People who travel, and people who trade with them, get by in each other's language.
/proc/adventure_teach_tongues(mob/living/carbon/human/H)
	H.grant_language(/datum/language/common)
	H.grant_language(/datum/language/dwarven)

/// Somebody who came to live here: kept with the place, once.
/datum/adventure_state/proc/add_resident(list/resident, turf/T)
	var/list/state = GLOB.fortress.adventure_place
	if(!islist(state))
		return null
	for(var/list/known in state["residents"])
		if(known["name"] == resident["name"])
			return null
	town?.take_in(resident)
	state["residents"] += list(resident)
	return spawn_resident(resident, T)

/datum/adventure_state/proc/on_resident_death(mob/living/carbon/human/H)
	SIGNAL_HANDLER
	H.adventure_role?["dead"] = TRUE
	var/list/quest = quest_by_id(H.adventure_role?["quest"])
	if(quest)
		INVOKE_ASYNC(src, PROC_REF(lose_quest), quest, H.real_name)

/// H, one of the place's people, joins the party. Returns null, or why not.
/datum/adventure_state/proc/hire(mob/living/carbon/human/H)
	if(H.adventure_role?["role"] != "wanderer" || H.stat != CONSCIOUS)
		return "They have no wish to travel."
	if(length(companions) >= ADVENTURE_COMPANIONS)
		return "Your party has company enough."
	var/price = hire_price(H)
	if(coin < price)
		return "They ask [price] coins, and the purse holds [coin]."
	coin -= price
	var/list/residents = GLOB.fortress.adventure_place["residents"]
	residents -= list(H.adventure_role)
	UnregisterSignal(H, COMSIG_LIVING_DEATH)
	add_companion(H)
	if(town)
		H.ai_controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 10 SECONDS
		INVOKE_ASYNC(src, PROC_REF(rise_and_follow), H)
	story("[H.real_name] joined the party in [place["name"]].")
	return null

/// People come along for less with a party they have heard of, and for nothing with one that
/// freed them.
/datum/adventure_state/proc/hire_price(mob/living/carbon/human/H)
	if(H?.adventure_role?["freed"])
		return 0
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
	/// Where it lives, in a place without a plan.
	var/turf/home
	/// When to look round for danger again.
	var/next_look = 0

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

/// What threatens H, looked for every second or two while nothing does.
/datum/ai_controller/dwarf/townsfolk/proc/look_out(mob/living/carbon/human/H)
	if(world.time < next_look)
		return null
	. = fights && GLOB.adventure ? GLOB.adventure.threat_to(H, ADVENTURE_SIGHT, src) : dwarf_ai_threat(H, ADVENTURE_SIGHT)
	next_look = . ? 0 : world.time + 1.5 SECONDS

/datum/ai_planning_subtree/adventurer/SelectBehaviors(datum/ai_controller/dwarf/controller, delta_time)
	var/mob/living/carbon/human/H = controller.pawn
	if(H.stat != CONSCIOUS || H.incapacitated(ignore_restraints = TRUE))
		return SUBTREE_RETURN_FINISH_PLANNING
	var/datum/ai_controller/dwarf/townsfolk/townsfolk = controller
	var/resident = istype(townsfolk)
	if(dwarf_ai_leave_liquid(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING
	var/mob/living/carbon/human/boss = resident || H.adventure_waiting ? null : GLOB.adventure?.leader_for(H)
	if(!resident)
		sneak_along(H, boss)
		if(H.may_swim && !boss?.in_deep_water() && !H.in_deep_water())
			H.may_swim = FALSE
	var/busy = world.time < controller.blackboard[BB_DWARF_BUSY_UNTIL]
	if(busy && !resident)
		return SUBTREE_RETURN_FINISH_PLANNING
	var/hurt = adventure_badly_hurt(H)
	if(!hurt)
		controller.blackboard["adventure_hurt"] = FALSE
	var/mob/living/threat
	if(resident)
		threat = townsfolk.look_out(H)
	else
		threat = hurt || !GLOB.adventure ? dwarf_ai_threat(H, ADVENTURE_SIGHT) : GLOB.adventure.threat_to(H, ADVENTURE_SIGHT, controller)
	// Whom the party looks after stays out of it.
	var/charge = !!H.adventure_charge
	if(threat)
		var/fights = (!resident || townsfolk.fights) && !charge && !hurt && !controller.has_failed(threat)
		if(fights || get_dist(H, threat) <= 6)
			H.buckled?.unbuckle_mob(H)
			controller.blackboard[BB_DWARF_THREAT] = threat // whatever was going on stops
		if(fights)
			controller.queue_behavior(/datum/ai_behavior/dwarf_fight/adventurer, threat)
			return SUBTREE_RETURN_FINISH_PLANNING
		if((hurt || charge) && !resident && GLOB.adventure?.fall_back(H, controller, threat))
			return SUBTREE_RETURN_FINISH_PLANNING
		if(get_dist(H, threat) <= 6)
			controller.queue_behavior(/datum/ai_behavior/dwarf_flee)
			return SUBTREE_RETURN_FINISH_PLANNING
	else if(resident)
		controller.blackboard[BB_DWARF_THREAT] = null
	if(busy || world.time < controller.blackboard[BB_DWARF_NEXT_THINK])
		return SUBTREE_RETURN_FINISH_PLANNING
	controller.blackboard[BB_DWARF_NEXT_THINK] = world.time + 1 SECONDS
	if(adventure_takes_shelter(H, controller, resident))
		return SUBTREE_RETURN_FINISH_PLANNING
	var/datum/town_life/town = GLOB.adventure?.town
	if(resident && town && H.adventure_role)
		if(!H.buckled && town.part != TOWN_NIGHT && !length(townsfolk.steps) && dwarf_ai_basic_needs(H, controller))
			return SUBTREE_RETURN_FINISH_PLANNING
		controller.blackboard[BB_DWARF_NEXT_THINK] = 0
		townsfolk.live(H, town)
		return SUBTREE_RETURN_FINISH_PLANNING
	if(dwarf_ai_basic_needs(H, controller))
		return SUBTREE_RETURN_FINISH_PLANNING
	if(resident)
		if(get_dist(H, townsfolk.home) > ADVENTURE_HOME_RANGE && !controller.has_failed(townsfolk.home))
			controller.queue_behavior(/datum/ai_behavior/dwarf_march, townsfolk.home)
		return SUBTREE_RETURN_FINISH_PLANNING
	if(boss && GLOB.adventure.ride_along(H, controller, boss))
		return SUBTREE_RETURN_FINISH_PLANNING
	if(boss && !H.ridden_horse() && GLOB.adventure.camp_life(H, controller, boss))
		return SUBTREE_RETURN_FINISH_PLANNING
	if(boss && get_dist(H, boss) > ADVENTURE_FOLLOW_RANGE && same_storey(H, boss) && H.z == boss.z)
		if(!H.ridden_horse())
			H.buckled?.unbuckle_mob(H)
		controller.queue_behavior(/datum/ai_behavior/adventure_follow, boss)
	return SUBTREE_RETURN_FINISH_PLANNING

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

/// There is no way on foot: they swim, if they are up to it (swimming.dm).
/datum/ai_behavior/adventure_follow/finish_action(datum/ai_controller/dwarf/controller, succeeded)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	if(!succeeded && istype(H) && H.dares_to_swim())
		H.may_swim = TRUE

#undef BB_DWARF_THREAT
#undef BB_DWARF_TARGET
#undef BB_DWARF_BUSY_UNTIL
#undef BB_DWARF_NEXT_THINK
#undef ADVENTURE_COMPANIONS
#undef ADVENTURE_FOLLOW_RANGE
#undef ADVENTURE_HOME_RANGE
#undef ADVENTURE_SIGHT
