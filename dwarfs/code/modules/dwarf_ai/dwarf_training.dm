// Dwarf AI: soldiers whose squad is ordered to train (fortress/training.dm has the rules, the
// same for players). In the barracks a soldier
// - with a bow or crossbow shoots at an archery target, and picks its arrows up again;
// - otherwise spars with another soldier of the squad, once it knows its weapon a little;
// - or practises on a training dummy;
// - or, with neither to be had, drills its blows alone.
// It still eats, drinks, sleeps and sees to its needs, and fights any enemy that shows up.

/// The level at which a soldier would rather spar than strike a dummy.
#define DWARF_SPAR_LEVEL SKILL_LEVEL_ADEQUATE
/// How long two AI soldiers spar before they look for other partners.
#define DWARF_BOUT_TIME (2 MINUTES)
/// How far from an archery target a soldier stands.
#define DWARF_ARCHERY_NEAR 2
#define DWARF_ARCHERY_FAR 7
#define DWARF_AMMO_REACH 2

/// Chooses how H trains with squad S. Returns TRUE when it is busy with it.
/proc/dwarf_ai_train(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/squad/S)
	var/datum/stockpile/barracks = S.barracks()
	if(!barracks)
		return FALSE
	if(!barracks.contains(get_turf(H), storey_of(H)))
		H.stop_sparring()
		return dwarf_ai_go_onto(H, controller, barracks.open_spots(), barracks.storey)

	var/mob/living/carbon/human/opponent = H.spar_opponent()
	if(opponent && istype(opponent.ai_controller, /datum/ai_controller/dwarf) && world.time >= H.spar_until)
		H.stop_sparring()
		opponent = null
	if(opponent && !controller.has_failed(opponent))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/spar, opponent)
		return TRUE

	var/obj/item/gun/bow = dwarf_ai_ranged_weapon(H)
	if(bow && dwarf_ai_practise_archery(H, controller, barracks, bow))
		return TRUE

	var/obj/item/weapon = dwarf_ai_weapon(H)
	var/obj/structure/training/dummy/dummy
	for(var/obj/structure/training/dummy/D as anything in barracks.training_things(/obj/structure/training/dummy))
		if(D.free_for(H) && !controller.has_failed(D) && (!dummy || get_dist(H, D) < get_dist(H, dummy)))
			dummy = D
	if(!dummy || H.get_skill_level(fighting_skill(weapon) || /datum/skill/melee/martial) >= DWARF_SPAR_LEVEL)
		opponent = dwarf_ai_find_opponent(H, controller, S)
		if(opponent && H.start_sparring(opponent))
			H.spar_until = opponent.spar_until = world.time + DWARF_BOUT_TIME
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/spar, opponent)
			return TRUE
	if(dummy)
		dummy.take(H)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/strike_dummy, dummy)
		return TRUE
	if(weapon && !dwarf_ai_wield(H, weapon))
		weapon = null
	H.drill(weapon)
	return TRUE

/// Sends H to stand on one of the tiles, on storey. Returns TRUE when it is on its way.
/proc/dwarf_ai_go_onto(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, list/tiles, storey)
	for(var/turf/T as anything in shuffle(tiles))
		if(T.z != H.z || controller.has_failed(T) || T.is_blocked_turf(FALSE, H, storey = storey))
			continue
		controller.blackboard["dwarf_target_storey"] = storey
		controller.queue_behavior(/datum/ai_behavior/dwarf_march/onto, T)
		return TRUE
	return FALSE

/// Another AI soldier of S in the same barracks who is free to spar with H, or null.
/proc/dwarf_ai_find_opponent(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/squad/S)
	RETURN_TYPE(/mob/living/carbon/human)
	if(!H.can_spar())
		return null
	var/list/free = list()
	for(var/mob/living/carbon/human/other as anything in H.barracks_here().dwarves_inside())
		if(other == H || !istype(other.ai_controller, /datum/ai_controller/dwarf) || GLOB.fortress.squad_of(other) != S)
			continue
		if(other.can_spar() && !other.spar_opponent() && !dwarf_ai_ranged_weapon(other) && !controller.has_failed(other))
			free += other
	return length(free) ? pick(free) : null

/// Shoots at an archery target in the barracks, or fetches the arrows. Returns TRUE when busy with it.
/proc/dwarf_ai_practise_archery(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/stockpile/barracks, obj/item/gun/bow)
	var/loaded = bow.chambered || dwarf_ai_ammo_for(H, bow)
	for(var/obj/structure/training/archery_target/target as anything in barracks.training_things(/obj/structure/training/archery_target))
		if(!target.free_for(H) || controller.has_failed(target))
			continue
		if(!loaded)
			var/obj/item/ammo_casing/arrow = dwarf_ai_spent_ammo(H, controller, target, bow)
			if(!arrow)
				continue
			target.take(H)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_ammo, arrow)
			return TRUE
		if(dwarf_ai_archery_spot(H, get_turf(H), barracks.storey, target))
			target.take(H)
			dwarf_ai_fire_ranged(H, target, bow)
			H.a_intent = INTENT_HELP
			return TRUE
		var/list/spots = list()
		for(var/turf/T as anything in barracks.open_spots())
			if(dwarf_ai_archery_spot(H, T, barracks.storey, target))
				spots += T
		if(dwarf_ai_go_onto(H, controller, spots, barracks.storey))
			target.take(H)
			return TRUE
	return FALSE

/// TRUE when H could shoot at target from T, on storey, without hitting anybody on the way.
/proc/dwarf_ai_archery_spot(mob/living/carbon/human/H, turf/T, storey, obj/structure/training/archery_target/target)
	var/turf/end = get_turf(target)
	var/dist = get_dist(T, end)
	if(dist < DWARF_ARCHERY_NEAR || dist > DWARF_ARCHERY_FAR || !storey_line_clear(T, end, storey, list()))
		return FALSE
	for(var/turf/between as anything in get_line(T, end))
		if(between == T || between == end)
			continue
		if(between.is_blocked_turf(TRUE, storey = storey))
			return FALSE
		for(var/mob/living/L in between) // any storey: checked below
			if(L != H && storey_of(L) == storey)
				return FALSE
	return TRUE

/// A loose arrow or bolt for bow lying at target, or null.
/proc/dwarf_ai_spent_ammo(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/training/archery_target/target, obj/item/gun/bow)
	RETURN_TYPE(/obj/item/ammo_casing)
	var/caliber = istype(bow, /obj/item/gun/bow) ? CALIBER_ARROW : CALIBER_CROSSBOW
	for(var/obj/item/ammo_casing/arrow in range(DWARF_AMMO_REACH, target))
		if(arrow.caliber == caliber && isturf(arrow.loc) && same_storey(H, arrow) && !controller.has_failed(arrow))
			return arrow

// ---- behaviors ------------------------------------------------------------------------

/// Walks onto the very tile.
/datum/ai_behavior/dwarf_march/onto
	required_distance = 0

/// One blow at the opponent of a bout.
/datum/ai_behavior/dwarf_need/spar/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/opponent)
	return H.spar_opponent() == opponent

/datum/ai_behavior/dwarf_need/spar/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/opponent)
	var/obj/item/weapon = dwarf_ai_weapon(H)
	if(weapon && !dwarf_ai_wield(H, weapon))
		weapon = null
	H.face_atom(opponent)
	if(H.next_move <= world.time)
		H.changeNext_move(weapon ? weapon.melee_cd : CLICK_CD_MELEE)
		spar_exchange(H, opponent, weapon)
	return TRUE

/// One blow at a training dummy.
/datum/ai_behavior/dwarf_need/strike_dummy/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/training/dummy/dummy)
	var/obj/item/weapon = dwarf_ai_weapon(H)
	if(weapon && !dwarf_ai_wield(H, weapon))
		weapon = null
	H.face_atom(dummy)
	if(H.next_move <= world.time)
		H.changeNext_move(weapon ? weapon.melee_cd : CLICK_CD_MELEE)
		H.do_attack_animation(dummy, no_effect = TRUE)
		dummy.struck(H, fighting_skill(weapon))
	return TRUE

/// Picks a spent arrow up: onto the string, into a quiver, or else in the hand.
/datum/ai_behavior/dwarf_need/take_ammo/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/ammo_casing/arrow)
	H.limb_touch(arrow)
	for(var/obj/item/storage/quiver/quiver in H.get_equipped_items(TRUE))
		if(SEND_SIGNAL(quiver, COMSIG_TRY_STORAGE_INSERT, arrow, H, TRUE, FALSE))
			return TRUE
	var/obj/item/gun/bow = dwarf_ai_ranged_weapon(H)
	if(bow && HAS_TRAIT(bow, TRAIT_WIELDED))
		bow.attack_self(H) // one hand lets go of the bow
	if(bow)
		dwarf_ai_free_hand(H, bow, controller)
	return H.put_in_hands(arrow)

#undef DWARF_SPAR_LEVEL
#undef DWARF_BOUT_TIME
#undef DWARF_ARCHERY_NEAR
#undef DWARF_ARCHERY_FAR
#undef DWARF_AMMO_REACH
