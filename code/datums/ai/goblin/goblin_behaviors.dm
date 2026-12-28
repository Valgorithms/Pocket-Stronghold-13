/datum/ai_behavior/battle_screech/goblin
	screeches = list("roar", "screech")

/datum/ai_behavior/goblin_attack_mob
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM

/datum/ai_behavior/goblin_attack_mob/perform(delta_time, datum/ai_controller/controller, ...)
	. = ..()

	var/mob/living/target = controller.blackboard[BB_GOBLIN_ATTACK_TARGET]
	var/mob/living/carbon/owner = controller.pawn

	if(IS_DEAD_OR_INCAP(owner))
		finish_action(controller, FALSE)
		return

	if(!target || target.stat >= HARD_CRIT)
		finish_action(controller, TRUE)
		return
	controller.current_movement_target = target
	attack(controller, delta_time, target)

/datum/ai_behavior/goblin_attack_mob/proc/attack(datum/ai_controller/controller, delta_time, mob/living/target)
	var/mob/living/carbon/human/owner = controller.pawn

	if(owner.next_move > world.time)
		return

	if(goblin_try_ranged_attack(owner, target))
		return

	var/obj/item/W = owner.get_active_held_item()
	//occasionally re-check cause who knows if we somehow get a weapon
	if((controller.blackboard[BB_HAS_WEAPONS] || prob(20)) || !W)
		var/list/possible_items = list(owner.l_store, owner.r_store, owner.s_store, owner.back) + owner.held_items
		var/best_dps = 0

		//use the best item available
		for(var/obj/item/I in possible_items)
			if(!I)
				continue
			var/dps = (I.force / max(I.melee_cd, 1)) * 10
			if(dps > best_dps)
				best_dps = dps
				W = I

		if(W && !owner.is_holding(W))
			if(!LAZYLEN(owner.get_empty_held_indexes()))
				owner.drop_all_held_items()
			else if(owner.get_active_held_item()) // or it drops what it takes up
				owner.swap_hand(owner.get_inactive_hand_index())

			W.attack_hand(owner)

			if(HAS_TRAIT(W, TRAIT_CAN_WIELD) && !HAS_TRAIT(W, TRAIT_WIELDED))
				owner.activate_hand(owner.active_hand_index)

		else if(W && owner.is_holding(W))
			if(owner.get_active_held_item() != W)
				owner.swap_hand(owner.get_inactive_hand_index())

			if(HAS_TRAIT(W, TRAIT_CAN_WIELD) && !HAS_TRAIT(W, TRAIT_WIELDED))
				owner.activate_hand(owner.active_hand_index)

		if(!W)
			controller.blackboard[BB_HAS_WEAPONS] = FALSE

	owner.changeNext_move(W ? W.melee_cd : CLICK_CD_MELEE)
	owner.face_atom(target)
	owner.a_intent = INTENT_HARM

	if(owner.CanReach(target, W))
		if(W)
			W.melee_attack_chain(owner, target)
		else
			owner.UnarmedAttack(target, null)

/// Fires a carried bow or crossbow at target when at range 2..8 with a clear line of fire on the same storey.
/proc/goblin_try_ranged_attack(mob/living/carbon/human/owner, mob/living/target)
	if(!istype(owner) || owner.stat != CONSCIOUS || !target || QDELETED(target) || !same_storey(owner, target))
		return FALSE
	var/dist = get_dist(owner, target)
	if(dist < 2 || dist > 8)
		return FALSE
	var/obj/item/gun/G
	for(var/obj/item/gun/held in owner.held_items)
		if(istype(held, /obj/item/gun/bow) || istype(held, /obj/item/gun/crossbow))
			G = held
			break
	if(!G)
		for(var/obj/item/gun/worn in owner.get_equipped_items(TRUE))
			if(istype(worn, /obj/item/gun/bow) || istype(worn, /obj/item/gun/crossbow))
				G = worn
				break
	if(!G)
		return FALSE
	var/wanted_caliber = istype(G, /obj/item/gun/bow) ? CALIBER_ARROW : CALIBER_CROSSBOW
	var/obj/item/ammo_casing/ammo
	if(!G.chambered)
		for(var/obj/item/ammo_casing/AC in owner.GetAllContents())
			if(AC.caliber == wanted_caliber)
				ammo = AC
				break
		if(!ammo)
			return FALSE
	var/turf/from_t = get_turf(owner)
	var/turf/to_t = get_turf(target)
	if(!from_t || !to_t || from_t.z != to_t.z || !storey_line_clear(from_t, to_t, storey_of(owner), list()))
		return FALSE
	if(!(G in owner.held_items))
		if(G.loc == owner && !owner.temporarilyRemoveItemFromInventory(G, force = TRUE))
			return FALSE
		if(!owner.put_in_active_hand(G))
			return FALSE
	else if(owner.get_active_held_item() != G)
		owner.swap_hand()
	if(!G.chambered && ammo)
		if(ammo in owner.held_items)
			owner.temporarilyRemoveItemFromInventory(ammo, force = TRUE)
		ammo.forceMove(G)
		G.chambered = ammo
		G.update_appearance()
	var/datum/component/two_handed/two_handed = G.GetComponent(/datum/component/two_handed)
	if(two_handed && !HAS_TRAIT(G, TRAIT_WIELDED) && !owner.get_inactive_held_item())
		G.attack_self(owner)
	if(!G.chambered || !G.can_shoot())
		return FALSE
	owner.face_atom(target)
	owner.a_intent = INTENT_HARM
	owner.changeNext_move(CLICK_CD_RANGE)
	INVOKE_ASYNC(G, TYPE_PROC_REF(/obj/item/gun, fire_gun), target, owner, FALSE)
	return TRUE

/// Marching itself is /datum/component/siege_march, which knows the ways between storeys.
/datum/ai_behavior/move_to_fortress

/datum/ai_behavior/move_to_fortress/perform(delta_time, datum/ai_controller/controller, ...)
	. = ..()
	var/mob/living/owner = controller.pawn
	if(!controller.blackboard[BB_FOLLOW_TARGET] && !owner.GetComponent(/datum/component/siege_march))
		owner.AddComponent(/datum/component/siege_march)
	finish_action(controller, TRUE)

/datum/ai_behavior/goblin_wander
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM

/datum/ai_behavior/goblin_wander/perform(delta_time, datum/ai_controller/controller, ...)
	. = ..()
	if(prob(50))
		return
	var/mob/living/carbon/owner = controller.pawn
	var/dir = pick(GLOB.alldirs)
	owner.Move(get_step(owner, dir), dir)
	finish_action(controller, TRUE)
