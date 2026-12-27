/*
 * Moving limbs, part four: blows, parries and hits taken, each in the arm or the body that does it.
 *
 * Every attack goes through do_attack_animation() and every hit through do_damaged_animation(), so a new weapon
 * strikes a fitting blow by itself: by what its edge does (atck_type) and whether both hands are on it. A weapon
 * with a blow of its own names it in limb_strike.
 */

/// The core's movement this weapon strikes with ("smash"), or null for the common one of its edge. Both hands join in when it is wielded.
/obj/item/var/limb_strike

/obj/item/zwei/limb_strike = "great cut"
/obj/item/battleaxe/limb_strike = "cleave"
/obj/item/warhammer/limb_strike = "smash"
/obj/item/halberd/limb_strike = "hook"
/obj/item/flail/limb_strike = "flail"
/obj/item/club/limb_strike = "bash"
/obj/item/scepter/limb_strike = "rap"
/obj/item/pickaxe/limb_strike = "spike"
/obj/item/magicstaff/limb_strike = "staff"

/// Which fist jabs next.
/mob/living/carbon/human/var/tmp/limb_jab_left = FALSE

/// Plays one movement of the core's by name. Returns TRUE when it shows.
/mob/proc/limb_act(name, left = FALSE)
	return FALSE

/mob/living/carbon/human/limb_act(name, left = FALSE)
	if(body_position == LYING_DOWN || !limbs_can() || !limbs_seen())
		return FALSE
	var/obj/effect/limb_rig/person/R = limbs()
	if(!istype(R))
		return FALSE
	limbs_seat_first(R)
	return R.act(name, left)

/// The blow this strikes when it hits something.
/obj/item/proc/limb_blow()
	var/both = HAS_TRAIT(src, TRAIT_WIELDED)
	if(limb_strike)
		return both ? "[limb_strike] both" : limb_strike
	switch(atck_type)
		if(PIERCE)
			return both || reach > 1 ? "thrust both" : (limb_shape & LIMB_HELD_HAFT ? "chop" : "thrust")
		if(SHARP)
			if(limb_shape & LIMB_HELD_HAFT)
				return both ? "chop both" : "chop"
			if(w_class <= WEIGHT_CLASS_SMALL)
				return "stab"
			return both ? "slash both" : "slash"
	if(force < 5)
		return "tap"
	return both ? "chop both" : "chop"

/obj/item/shield/limb_blow()
	return "shield bash"

/obj/item/gun/limb_blow()
	return "butt"

// In one hand it is held over the shoulder, which leaves room for a shield.
/obj/item/spear/limb_blow()
	return HAS_TRAIT(src, TRAIT_WIELDED) ? "thrust both" : "overhand"

// Too light to be wielded, but a free hand always comes along.
/obj/item/magicstaff/limb_blow()
	return "[limb_strike] both"

/// Strikes at target with what is in the hand in use, or with the fists. Returns TRUE when it shows.
/mob/living/carbon/human/proc/limb_blow_at(atom/target, visual_effect_icon)
	if(!target || target == src)
		return FALSE
	rise_from_ground(TRUE)
	if(get_turf(target) != loc)
		setDir(get_cardinal_dir(src, target)) // they look at what they strike
	var/obj/item/weapon = get_active_held_item()
	if(weapon)
		var/blow = weapon.limb_blow()
		// Something in the other hand: it does not come along.
		if(findtext(blow, " both") && get_inactive_held_item() && !HAS_TRAIT(weapon, TRAIT_WIELDED))
			blow = copytext(blow, 1, -length(" both"))
		return limb_act(blow, limb_left())
	switch(visual_effect_icon)
		if(ATTACK_EFFECT_KICK)
			return limb_act("stomp")
		if(ATTACK_EFFECT_BITE)
			return limb_act("bite")
		if(ATTACK_EFFECT_DISARM)
			return limb_act("shove")
		if(ATTACK_EFFECT_BOOP)
			return limb_act("touch", limb_left())
	limb_jab_left = get_inactive_held_item() ? limb_left() : !limb_jab_left
	return limb_act("jab", limb_jab_left)

/// Brings up a shield, a weapon or a bare arm against a blow.
/mob/living/carbon/human/proc/limb_guard()
	rise_from_ground(TRUE)
	for(var/s in list("r", "l"))
		if(istype(limb_held(s), /obj/item/shield))
			return limb_act("shield up", s == "l")
	if(get_active_held_item())
		return limb_act("parry", limb_left())
	return limb_act("forearm", limb_left())

/// Takes a blow from attacker: the head snaps and the arms fly, unless this person is in the middle of a blow of their own.
/mob/living/carbon/human/proc/limb_struck(atom/attacker)
	var/obj/effect/limb_rig/person/R = limb_rig
	if(!attacker || (istype(R) && R.acting))
		return FALSE
	rise_from_ground(TRUE)
	var/way = limb_facing(dir)
	var/from = get_dir(src, attacker)
	if(way & (EAST|WEST))
		return limb_act((from & way) || !(from & (EAST|WEST)) ? "hit front" : "hit back")
	// The arm on the side the blow came from flies up. Facing south, the right hand is to the west.
	return limb_act("hit front", !!(from & (way == SOUTH ? EAST : WEST)))

// The arm strikes, so the body need not tip over. Where no limbs show it tips as before.
/mob/living/carbon/human/attack_tilt(atom/A, visual_effect_icon)
	return limb_blow_at(A, visual_effect_icon) ? 0 : ..()

/mob/living/carbon/human/do_damaged_animation(atom/attacker)
	limb_struck(attacker)
	return ..()
