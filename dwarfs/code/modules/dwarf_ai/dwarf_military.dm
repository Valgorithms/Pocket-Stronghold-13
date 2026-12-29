// Dwarf AI, phase 5: the military. An AI-run dwarf in a squad follows its orders
// the way a player in the squad would (squads.dm):
// - With the squad on station or called to arms, it fights any enemy it sees instead
//   of running, with the best weapon it carries, or its fists. A badly hurt soldier
//   runs and seeks a hospital bed like anyone else.
// - Before it goes, it picks up loose pieces of the squad's uniform and a weapon it
//   can see, and puts them on.
// - Then it walks to the order's spot and stands there until the order is cleared,
//   leaving only to fight, eat or drink. On patrol the spot moves on (squads.dm).
// - Ordered to kill, it follows the enemy wherever it goes and fights it before any other.
// - Sent on a mission, it goes to the map edge and leaves with the others (missions.dm).
// - Ordered to train, it practises in the barracks (dwarf_training.dm).
// With no order the squad's dwarves go about their usual work.

#define BB_DWARF_TARGET "dwarf_target"
/// How close to the order's spot a soldier stands.
#define DWARF_STATION_RANGE 1
/// How far a soldier looks for loose uniform pieces and weapons.
#define DWARF_GEAR_SIGHT 12
/// How often somebody in a squad looks for gear off duty.
#define DWARF_DRESS_LOOK (20 SECONDS)
/// How far a soldier who lost their weapon in a fight goes to pick one up.
#define DWARF_REARM_RANGE 6
/// How far off another dwarf still counts as standing by, and how hard fists and the lightest club hit.
#define DWARF_HELP_RANGE 8
/// The health from which a beast of the caves is too much for one dwarf.
#define DWARF_BIG_BEAST 150
#define DWARF_FIST_FORCE 4
#define DWARF_CLUB_FORCE 8
/// Somebody called to arms with nothing to strike with takes a heavy tool too.
#define DWARF_WANTS_CLUB 2
/// How many blows of everybody together a beast may take, for them to go for it.
#define DWARF_BLOWS 9
/// Somebody this hungry or thirsty runs no more.
#define DWARF_DESPERATE 60
/// How far an enemy may get before a soldier stops chasing it.
#define DWARF_CHASE_RANGE 14
/// How long a soldier leaves an enemy alone that they could not get at.
#define DWARF_FIGHT_RETRY (2 SECONDS)
/// Below this share of health a soldier leaves the fight.
#define DWARF_SOLDIER_HURT 0.6
/// The same with orders to kill: they see it through longer.
#define DWARF_SOLDIER_SPENT 0.2
/// Maximum range at which a ranged squad soldier fires before closing to melee.
#define DWARF_RANGED_RANGE 8

/// H's squad when it has an order and H is fit to follow it, else null.
/proc/dwarf_ai_on_duty(mob/living/carbon/human/H)
	RETURN_TYPE(/datum/squad)
	var/datum/squad/S = GLOB.fortress?.squad_of(H)
	if(!S || S.order == SQUAD_ORDER_NONE || !S.order_turf())
		return null
	var/least = S.order == SQUAD_ORDER_KILL ? DWARF_SOLDIER_SPENT : DWARF_SOLDIER_HURT
	if(S.order == SQUAD_ORDER_KILL)
		var/mob/living/prey = S.kill_target?.resolve()
		if(prey && prey.health <= SQUAD_LAST_BLOWS)
			least = SQUAD_LAST_HEALTH
	if(H.health < H.maxHealth * least)
		return null
	if(S.order == SQUAD_ORDER_MISSION && GLOB.fortress.mission_stays_home(H))
		return null
	return S

/// TRUE when H, called to arms at a place on another storey or further off, should go there and not at threat, a great beast.
/proc/dwarf_ai_gathers_first(mob/living/carbon/human/H, mob/living/threat, datum/squad/S)
	if(S?.order != SQUAD_ORDER_ARMS || get_dist(H, threat) <= 1)
		return FALSE
	// The overseer's squads go for a troll in the rooms together too. Lesser vermin each of them deals with.
	if(!istype(threat, /mob/living/simple_animal/hostile/cave_dragon/megabeast) && !((S.id in GLOB.fortress?.overseer?.own_squads) && istype(threat, /mob/living/simple_animal/hostile) && threat.maxHealth >= DWARF_BIG_BEAST))
		return FALSE
	return storey_of(H) != S.order_storey || get_dist(H, S.order_turf()) > DWARF_HELP_RANGE

/// The enemy H's squad is ordered to kill, when H is near enough to go for it, else null.
/proc/dwarf_ai_quarry(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/squad/S)
	RETURN_TYPE(/mob/living)
	if(S?.order != SQUAD_ORDER_KILL)
		return null
	var/mob/living/target = S.kill_target?.resolve()
	if(!target || target.stat != CONSCIOUS || target.z != H.z || !dwarf_ai_storey_near(H, target) || get_dist(H, target) > DWARF_CHASE_RANGE || controller.has_failed(target))
		return null
	return target

/// The weapon H would fight with: one in hand, else one worn or carried, or null.
/proc/dwarf_ai_weapon(mob/living/carbon/human/H)
	var/best_force = 0
	for(var/obj/item/I in H.held_items)
		if(trade_category(I) == "weapons" && I.force > best_force)
			best_force = I.force
			. = I
	if(.)
		return
	for(var/obj/item/I in H.get_equipped_items(TRUE))
		if(trade_category(I) == "weapons" && I.force > best_force)
			best_force = I.force
			. = I

/// What H could strike with when it comes to it: a weapon, else the heaviest thing in hand or on the belt, such as a pick, or null.
/proc/dwarf_ai_club(mob/living/carbon/human/H)
	RETURN_TYPE(/obj/item)
	. = dwarf_ai_weapon(H)
	if(.)
		return
	var/best = DWARF_CLUB_FORCE
	for(var/obj/item/I in H.held_items + H.get_equipped_items(TRUE) + dwarf_ai_stowed_items(H))
		if(I.force >= best)
			best = I.force
			. = I

/// How much H takes off a beast's health in a fight at others' side, about: more with something heavy at hand.
/proc/dwarf_ai_strength(mob/living/carbon/human/H)
	var/obj/item/club = dwarf_ai_club(H)
	return (club ? club.force : DWARF_FIST_FORCE) * DWARF_BLOWS

/// TRUE when H and the others at hand can take on beast together, or hunger and thirst leave H, with something heavy at hand, no choice. Nobody
/// goes for a megabeast like that, or for people under arms.
/proc/dwarf_ai_stands_together(mob/living/carbon/human/H, mob/living/simple_animal/hostile/beast)
	if(!istype(beast) || istype(beast, /mob/living/simple_animal/hostile/cave_dragon/megabeast) || H.is_child() || H.health < H.maxHealth * DWARF_SOLDIER_HURT)
		return FALSE
	if((H.nutrition < DWARF_DESPERATE || H.hydration < DWARF_DESPERATE) && dwarf_ai_club(H))
		return TRUE
	if(H.nutrition <= 0 || H.hydration <= 0) // better fists than to wait for the end
		return TRUE
	var/strength = 0
	for(var/mob/living/carbon/human/other as anything in GLOB.dwarf_list)
		if(other.stat != CONSCIOUS || other.z != beast.z || get_dist(other, beast) > DWARF_HELP_RANGE || !same_storey(other, beast) || other.is_child() || other.health < other.maxHealth * DWARF_SOLDIER_HURT)
			continue
		strength += dwarf_ai_strength(other)
	return strength >= beast.health

/// A weapon lying near H, who has none in this fight, or null.
/proc/dwarf_ai_dropped_weapon(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/obj/item)
	if(dwarf_ai_weapon(H))
		return null
	var/best_dist = INFINITY
	for(var/obj/item/I in oview(DWARF_REARM_RANGE, H))
		if(I.anchored || !isturf(I.loc) || I.for_merchants || !same_storey(H, I) || trade_category(I) != "weapons" || controller.has_failed(I))
			continue
		if(get_dist(H, I) < best_dist)
			best_dist = get_dist(H, I)
			. = I

/// A loose or crated piece of S's uniform H lacks, or a weapon if H has none, lying in sight on
/// H's storey or in a connected supply area, or null.
/proc/dwarf_ai_loose_gear(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/squad/S)
	var/list/missing = GLOB.fortress.missing_uniform(H, S)
	var/want_weapon = !dwarf_ai_weapon(H)
	if(want_weapon && S.order != SQUAD_ORDER_TRAIN && dwarf_ai_on_duty(H) && !dwarf_ai_club(H))
		want_weapon = DWARF_WANTS_CLUB
	if(!length(missing) && !want_weapon)
		return null
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_GEAR_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(I.anchored || !isturf(I.loc) || controller.has_failed(I) || !dwarf_ai_gear_matches(I, want_weapon, missing))
				continue
			var/dist = get_dist(H, I)
			if(dist < best_dist)
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			var/dist = get_dist(H, AM)
			if(dist >= best_dist)
				continue
			for(var/obj/item/inner in AM.contents)
				if(!inner.anchored && !controller.has_failed(inner) && dwarf_ai_gear_matches(inner, want_weapon, missing))
					best_dist = dist
					. = inner
					break
	if(.)
		return
	best_dist = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_GEAR_SIGHT))
		var/dist = dwarf_ai_storey_dist(H, AM)
		if(dist >= best_dist)
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(!I.anchored && isturf(I.loc) && !controller.has_failed(I) && dwarf_ai_gear_matches(I, want_weapon, missing))
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			for(var/obj/item/inner in AM.contents)
				if(!inner.anchored && !controller.has_failed(inner) && dwarf_ai_gear_matches(inner, want_weapon, missing))
					best_dist = dist
					. = inner
					break

/proc/dwarf_ai_gear_matches(obj/item/I, want_weapon, list/missing)
	if(want_weapon && trade_category(I) == "weapons")
		return TRUE
	if(want_weapon == DWARF_WANTS_CLUB && I.force >= DWARF_CLUB_FORCE)
		return TRUE
	for(var/path in missing)
		if(istype(I, path))
			return TRUE
	return FALSE

/// The ranged weapon H carries (held first, then worn), or null.
/proc/dwarf_ai_ranged_weapon(mob/living/carbon/human/H)
	for(var/obj/item/gun/G in H.held_items)
		if(istype(G, /obj/item/gun/bow) || istype(G, /obj/item/gun/crossbow))
			return G
	for(var/obj/item/gun/G in H.get_equipped_items(TRUE))
		if(istype(G, /obj/item/gun/bow) || istype(G, /obj/item/gun/crossbow))
			return G
	return null

/// Finds an ammo casing matching gun's caliber in H's hands or inventory (incl. quivers).
/proc/dwarf_ai_ammo_for(mob/living/carbon/human/H, obj/item/gun/G)
	var/wanted_caliber
	if(istype(G, /obj/item/gun/bow))
		wanted_caliber = CALIBER_ARROW
	else if(istype(G, /obj/item/gun/crossbow))
		wanted_caliber = CALIBER_CROSSBOW
	if(!wanted_caliber)
		return null
	for(var/obj/item/ammo_casing/AC in H.held_items)
		if(AC.caliber == wanted_caliber)
			return AC
	for(var/obj/item/ammo_casing/AC in H.GetAllContents())
		if(AC.caliber == wanted_caliber)
			return AC
	return null

/// TRUE when H can fire ranged weapon G at target, an enemy or an archery target, right now.
/proc/dwarf_ai_can_fire_ranged(mob/living/carbon/human/H, atom/target, obj/item/gun/G)
	if(!H || H.stat != CONSCIOUS || !target || QDELETED(target) || !istype(G))
		return FALSE
	var/mob/living/enemy = target
	if(istype(enemy) && enemy.stat != CONSCIOUS)
		return FALSE
	if(!same_storey(H, target))
		return FALSE
	var/dist = get_dist(H, target)
	if(dist < 2 || dist > DWARF_RANGED_RANGE)
		return FALSE
	if(!G.chambered && !dwarf_ai_ammo_for(H, G))
		return FALSE
	var/turf/from_t = get_turf(H)
	var/turf/to_t = get_turf(target)
	if(!from_t || !to_t || from_t.z != to_t.z)
		return FALSE
	if(!storey_line_clear(from_t, to_t, storey_of(H), list()))
		return FALSE
	return TRUE

/// Loads ranged weapon G the way a player's click would, which takes H as long. Returns TRUE when H is at it. Call it
/// again until G is loaded: a step would break it off, so H stands still for a moment after each call.
/proc/dwarf_ai_load_ranged(mob/living/carbon/human/H, obj/item/gun/G)
	if(LAZYACCESS(H.do_afters, G))
		var/datum/ai_controller/controller = H.ai_controller
		if(controller)
			COOLDOWN_START(controller, movement_cooldown, 1 SECONDS)
		return TRUE
	var/obj/item/ammo_casing/AC = dwarf_ai_ammo_for(H, G)
	if(!AC)
		return FALSE
	if(HAS_TRAIT(G, TRAIT_WIELDED))
		G.attack_self(H)
	if(!(AC in H.held_items) && !H.put_in_inactive_hand(AC))
		if(!dwarf_ai_free_hand(H, G, H.ai_controller) || !H.put_in_inactive_hand(AC))
			return FALSE
	INVOKE_ASYNC(G, TYPE_PROC_REF(/atom, attackby), AC, H)
	return LAZYACCESS(H.do_afters, G) ? dwarf_ai_load_ranged(H, G) : FALSE

/// Loads if needed, wields, and fires ranged weapon G at target. Returns TRUE when H is busy with that.
/proc/dwarf_ai_fire_ranged(mob/living/carbon/human/H, atom/target, obj/item/gun/G)
	if(H.next_move > world.time || !dwarf_ai_can_fire_ranged(H, target, G))
		return FALSE
	if(!dwarf_ai_wield(H, G))
		return FALSE
	if(!G.chambered)
		H.face_atom(target)
		return dwarf_ai_load_ranged(H, G)
	var/datum/component/two_handed/two_handed = G.GetComponent(/datum/component/two_handed)
	if(two_handed && !HAS_TRAIT(G, TRAIT_WIELDED))
		if(!H.get_inactive_held_item())
			G.attack_self(H)
	if(QDELETED(G) || QDELETED(target) || !same_storey(H, target) || !G.chambered || !G.can_shoot())
		return FALSE
	H.face_atom(target)
	H.a_intent = INTENT_HARM
	H.changeNext_move(CLICK_CD_RANGE)
	INVOKE_ASYNC(G, TYPE_PROC_REF(/obj/item/gun, fire_gun), target, H, FALSE)
	return TRUE

/// Chooses squad duty for H: gear first, then the order's spot. Returns TRUE when H
/// is busy with it, including standing at its post.
/proc/dwarf_ai_duty(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/squad/S)
	var/obj/item/gear = dwarf_ai_loose_gear(H, controller, S)
	if(gear)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_gear, gear)
		return TRUE
	if(S.order == SQUAD_ORDER_TRAIN)
		return dwarf_ai_train(H, controller, S)
	var/turf/spot = S.order_turf()
	if(!spot || spot.z != H.z)
		return FALSE
	if(storey_of(H) == S.order_storey && get_dist(H, spot) <= DWARF_STATION_RANGE)
		return TRUE
	if(controller.has_failed(spot))
		return FALSE
	if(get_dist(H, spot) > DWARF_AI_PATH_RANGE * 0.75) // too far for one walk
		return dwarf_ai_head_for(H, controller, spot, S.order_storey)
	controller.blackboard["dwarf_target_storey"] = S.order_storey
	controller.queue_behavior(/datum/ai_behavior/dwarf_march, spot)
	return TRUE

/// Whoever is in a squad wears its uniform and carries a weapon off duty too, so that a call to arms finds them ready.
/// Returns TRUE when H went for a piece of it.
/proc/dwarf_ai_dress_for_squad(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/squad/S = GLOB.fortress?.squad_of(H)
	if(!S || world.time < controller.blackboard["dwarf_next_dress"])
		return FALSE
	var/obj/item/gear = dwarf_ai_loose_gear(H, controller, S)
	if(!gear)
		controller.blackboard["dwarf_next_dress"] = world.time + DWARF_DRESS_LOOK
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_gear, gear)
	return TRUE

/// Puts on a uniform piece, or takes a weapon in hand. Returns TRUE when it worked.
/proc/dwarf_ai_put_on(mob/living/carbon/human/H, obj/item/I)
	if(trade_category(I) == "weapons")
		if(dwarf_ai_on_duty(H))
			return H.put_in_hands(I)
		// Off duty it hangs on the armour, on the back or on the belt, out of the way of work.
		for(var/slot in list(ITEM_SLOT_SUITSTORE, ITEM_SLOT_BACK, ITEM_SLOT_BELT))
			if((I.slot_flags & slot) && !H.get_item_by_slot(slot) && H.equip_to_slot_if_possible(I, slot, disable_warning = TRUE, bypass_equip_delay_self = TRUE))
				return TRUE
		return FALSE
	var/datum/squad/S = GLOB.fortress.squad_of(H)
	var/list/uniform = S?.uniform
	// Called to arms with bare hands, a pick or an axe will do. What it was carrying goes down for it.
	if(I.force >= DWARF_CLUB_FORCE && dwarf_ai_on_duty(H) && !dwarf_ai_club(H) && !is_type_in_list(I, uniform))
		for(var/obj/item/stack/load in H.held_items)
			H.dropItemToGround(load)
		return H.put_in_hands(I)
	for(var/slot in fortress_dress_order())
		if(!(I.slot_flags & slot))
			continue
		var/obj/item/worn = H.get_item_by_slot(slot)
		if(worn)
			var/keep = FALSE
			for(var/path in uniform)
				if(istype(worn, path))
					keep = TRUE
					break
			if(keep || !H.dropItemToGround(worn))
				continue
		if(H.equip_to_slot_if_possible(I, slot, disable_warning = TRUE, bypass_equip_delay_self = TRUE))
			return TRUE
	return FALSE

/// One blow at target, the way a player's click would land it, with weapon or the best H carries.
/proc/dwarf_ai_strike(mob/living/carbon/human/H, mob/living/target, obj/item/weapon)
	if(H.next_move > world.time)
		return FALSE
	// The best weapon carried; else what is heavy enough (a pick hits too); else fists.
	weapon ||= dwarf_ai_weapon(H)
	if(weapon && !dwarf_ai_wield(H, weapon))
		weapon = null
	if(!weapon)
		weapon = dwarf_ai_club(H)
		if(weapon && ((dwarf_ai_is_stowed(H, weapon) && !dwarf_ai_withdraw_stowed(H, weapon, H.ai_controller)) || !dwarf_ai_wield(H, weapon)))
			weapon = null
	H.face_atom(target)
	H.a_intent = INTENT_HARM
	H.changeNext_move(weapon ? weapon.melee_cd : CLICK_CD_MELEE)
	if(!H.CanReach(target, weapon))
		return FALSE
	if(weapon)
		INVOKE_ASYNC(weapon, TYPE_PROC_REF(/obj/item, melee_attack_chain), H, target)
	else
		INVOKE_ASYNC(H, TYPE_PROC_REF(/mob, UnarmedAttack), target, TRUE)
	return TRUE

// ---- behaviors ------------------------------------------------------------------------

/datum/ai_behavior/dwarf_need/take_gear/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I)
	return dwarf_ai_item_accessible(H, controller, I, TRUE)

/datum/ai_behavior/dwarf_need/take_gear/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I)
	if(istype(I.loc, /obj/structure/closet/crate))
		var/obj/structure/closet/crate/C = I.loc
		if(!dwarf_ai_crate_usable(H, controller, C) || (!C.opened && !C.open(H)))
			return FALSE
		if(QDELETED(I) || QDELETED(H))
			return FALSE
		if(I.loc == C)
			I.forceMove(get_turf(C))
			I.set_storey(storey_of(C))
	else if(!same_storey(H, I))
		return FALSE
	if(dwarf_ai_put_on(H, I))
		return TRUE
	if(I.loc == H)
		H.dropItemToGround(I)
	return FALSE

/// Walks to the squad's spot.
/datum/ai_behavior/dwarf_march
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT
	required_distance = DWARF_STATION_RANGE
	action_cooldown = 1 SECONDS

/datum/ai_behavior/dwarf_march/setup(datum/ai_controller/controller, turf/spot)
	. = ..()
	if(!spot)
		return FALSE
	controller.current_movement_target = spot
	controller.blackboard[BB_DWARF_TARGET] = spot

/datum/ai_behavior/dwarf_march/perform(delta_time, datum/ai_controller/dwarf/controller, turf/spot)
	. = ..()
	finish_action(controller, storey_of(controller.pawn) == dwarf_ai_target_storey(controller, spot) && get_dist(controller.pawn, spot) <= required_distance)

// A walk or fight the path search gave up on is not tried again for a while.
/datum/ai_behavior/dwarf_march/finish_action(datum/ai_controller/dwarf/controller, succeeded)
	var/atom/target = controller.blackboard[BB_DWARF_TARGET]
	controller.blackboard[BB_DWARF_TARGET] = null
	if(!succeeded && istype(controller))
		controller.note_failed(target)
	return ..()

/// Closes with an enemy and strikes it until it falls, flees out of reach, or the
/// soldier is too hurt to go on.
/datum/ai_behavior/dwarf_fight
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM
	required_distance = 1
	action_cooldown = 0.2 SECONDS
	/// How long an enemy that could not be got at is left alone.
	var/retry = DWARF_FIGHT_RETRY

/datum/ai_behavior/dwarf_fight/setup(datum/ai_controller/controller, mob/living/target)
	. = ..()
	if(QDELETED(target))
		return FALSE
	controller.current_movement_target = target
	controller.blackboard[BB_DWARF_TARGET] = target

/// TRUE while H should stay in the fight.
/datum/ai_behavior/dwarf_fight/proc/may_fight(mob/living/carbon/human/H)
	return !!dwarf_ai_on_duty(H)

/// FALSE while H should hold their arrows, whatever stands in the way.
/datum/ai_behavior/dwarf_fight/proc/may_shoot(mob/living/carbon/human/H, mob/living/target)
	return TRUE

/datum/ai_behavior/dwarf_fight/perform(delta_time, datum/ai_controller/dwarf/controller, mob/living/target)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	if(QDELETED(target) || target.stat != CONSCIOUS)
		finish_action(controller, TRUE)
		return
	if(!may_fight(H) || !dwarf_ai_storey_near(H, target) || get_dist(H, target) > DWARF_CHASE_RANGE)
		finish_action(controller, FALSE)
		return
	if(!same_storey(H, target))
		return
	if(get_dist(H, target) <= 1)
		dwarf_ai_strike(H, target)
		return
	var/obj/item/gun/ranged = dwarf_ai_ranged_weapon(H)
	if(ranged && may_shoot(H, target) && dwarf_ai_can_fire_ranged(H, target, ranged))
		dwarf_ai_fire_ranged(H, target, ranged)

/datum/ai_behavior/dwarf_fight/finish_action(datum/ai_controller/dwarf/controller, succeeded)
	var/mob/living/carbon/human/H = controller.pawn
	if(istype(H))
		H.a_intent = INTENT_HELP
	var/atom/target = controller.blackboard[BB_DWARF_TARGET]
	controller.blackboard[BB_DWARF_TARGET] = null
	// An enemy moves, and so do those crowding round it: a soldier who can't get at it tries again soon.
	if(!succeeded && istype(controller))
		controller.note_failed(target, retry)
	return ..()

/// Dwarves of no squad who go for a wild beast in the tunnels together.
/datum/ai_behavior/dwarf_fight/together/may_fight(mob/living/carbon/human/H)
	return dwarf_ai_stands_together(H, H.ai_controller?.blackboard[BB_DWARF_TARGET])

#undef BB_DWARF_TARGET
#undef DWARF_FIGHT_RETRY
#undef DWARF_STATION_RANGE
#undef DWARF_GEAR_SIGHT
#undef DWARF_DRESS_LOOK
#undef DWARF_CHASE_RANGE
#undef DWARF_HELP_RANGE
#undef DWARF_FIST_FORCE
#undef DWARF_CLUB_FORCE
#undef DWARF_WANTS_CLUB
#undef DWARF_BLOWS
#undef DWARF_DESPERATE
#undef DWARF_REARM_RANGE
#undef DWARF_SOLDIER_HURT
#undef DWARF_SOLDIER_SPENT
#undef DWARF_RANGED_RANGE
