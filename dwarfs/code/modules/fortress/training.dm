// Training (Fortress Mode), after Dwarf Fortress's barracks.
//
// A barracks is a stockpile zone of kind FORTRESS_BARRACKS, marked out on the Fortress window's Plan page
// and saved with them. A squad ordered to train goes there (squads.dm). There are four ways to
// practise, and players and AI dwarves (dwarf_training.dm) use the same ones:
//
// - Spar (Character tab) with somebody else in the barracks. The blows are pulled and hurt nobody, and
//   both learn: up to Expert, or up to the partner's own level if that is higher.
// - Strike a training dummy with a weapon or a fist: up to Competent.
// - Shoot at an archery target from two or more tiles away: up to Expert.
// - Drill the blows in the air, which AI soldiers do when there is nothing better: up to Adequate.
//
// However fast somebody strikes, practice counts once every TRAINING_BEAT, so a real fight still
// teaches far more. Practice keeps a skill from rusting (skill_rust.dm) even past those levels.

#define TRAINING_BEAT (3 SECONDS)
#define TRAINING_XP_SPAR 3
#define TRAINING_XP_DUMMY 2
#define TRAINING_XP_TARGET 4
#define TRAINING_XP_DRILL 1
/// How often somebody is told that practice has nothing left to teach them.
#define TRAINING_NOTE_COOLDOWN (2 MINUTES)
/// Below this share of health nobody spars.
#define SPAR_HEALTH 0.7
/// Shots from nearer than this teach nothing.
#define ARCHERY_MIN_RANGE 2

/mob/living/carbon/human
	/// world.time from which practice counts again.
	var/next_practice = 0
	var/next_practice_note = 0
	/// Weakref of who this person spars with. Both name each other.
	var/datum/weakref/spar_partner
	/// world.time at which a bout between two AI dwarves ends.
	var/spar_until = 0

/// The fighting skill that blows with weapon train, or with the fists when it is null. Null for a tool.
/proc/fighting_skill(obj/item/weapon)
	if(!weapon)
		return /datum/skill/melee/martial
	return ispath(weapon.melee_skill, /datum/skill/melee) ? weapon.melee_skill : null

/// Gains amount of experience in skill, while it is below level cap. Returns TRUE when it taught something.
/mob/living/carbon/human/proc/practise(skill, amount, cap)
	if(!skill || world.time < next_practice)
		return FALSE
	next_practice = world.time + TRAINING_BEAT
	var/datum/skill/S = get_skill(skill)
	if(S.level >= cap)
		S.unused_counter = 0
		if(world.time >= next_practice_note)
			next_practice_note = world.time + TRAINING_NOTE_COOLDOWN
			to_chat(src, span_notice("This keeps your [S.name] fresh, but you know too much to learn more from it."))
		return FALSE
	adjust_experience(skill, amount)
	return TRUE

/// Goes through the blows of weapon, or of the fists, alone.
/mob/living/carbon/human/proc/drill(obj/item/weapon)
	limb_act(weapon ? weapon.limb_blow() : "jab", prob(50) && !weapon)
	return practise(fighting_skill(weapon), TRAINING_XP_DRILL, SKILL_LEVEL_ADEQUATE)

// ---- sparring ------------------------------------------------------------------

/// The barracks this person stands in, or null.
/mob/living/carbon/human/proc/barracks_here()
	RETURN_TYPE(/datum/stockpile)
	return GLOB.fortress?.location_at(get_turf(src), storey_of(src), FORTRESS_BARRACKS)

/mob/living/carbon/human/proc/can_spar()
	return stat == CONSCIOUS && !buckled && health >= maxHealth * SPAR_HEALTH && !!barracks_here()

/// Who this person is sparring with, or null. Ends a bout that can't go on.
/mob/living/carbon/human/proc/spar_opponent()
	RETURN_TYPE(/mob/living/carbon/human)
	if(!spar_partner)
		return null
	var/mob/living/carbon/human/other = spar_partner.resolve()
	if(!other || other.spar_partner?.resolve() != src || !can_spar() || !other.can_spar() || barracks_here() != other.barracks_here())
		stop_sparring()
		return null
	return other

/mob/living/carbon/human/proc/start_sparring(mob/living/carbon/human/other)
	if(!istype(other) || other == src || !can_spar() || !other.can_spar() || barracks_here() != other.barracks_here())
		return FALSE
	stop_sparring()
	other.stop_sparring()
	spar_partner = WEAKREF(other)
	other.spar_partner = WEAKREF(src)
	to_chat(src, span_notice("You spar with [other]. Your blows won't hurt each other until one of you leaves the barracks or uses Spar again."))
	to_chat(other, span_notice("You spar with [src]. Your blows won't hurt each other until one of you leaves the barracks or uses Spar again."))
	return TRUE

/mob/living/carbon/human/proc/stop_sparring()
	var/mob/living/carbon/human/other = spar_partner?.resolve()
	if(!spar_partner)
		return
	spar_partner = null
	to_chat(src, span_notice("Your bout[other ? " with [other]" : ""] is over."))
	if(other?.spar_partner?.resolve() == src)
		other.spar_partner = null
		to_chat(other, span_notice("Your bout with [src] is over."))

/// A blow of attacker's at the person they spar with: it hurts nobody. weapon is null for a fist.
/// Returns FALSE when the two aren't sparring, so that the blow is a real one.
/proc/spar_exchange(mob/living/carbon/human/attacker, mob/living/carbon/human/defender, obj/item/weapon)
	if(!istype(attacker) || !istype(defender) || attacker == defender || attacker.spar_partner?.resolve() != defender)
		return FALSE
	// The bout ended since the last blow: this one is still held back.
	if(attacker.spar_opponent() != defender)
		return TRUE
	var/skill = fighting_skill(weapon)
	if(prob(skill ? attacker.get_skill_modifier(skill, SKILL_MISS_MODIFIER) : 30))
		attacker.do_attack_animation(defender, no_effect = TRUE)
		playsound(defender, weapon?.misssound || attacker.dna.species.miss_sound, 25, TRUE, -1)
		return TRUE
	attacker.do_attack_animation(defender, no_effect = TRUE)
	if(defender.check_shields(attacker, weapon || attacker, used_case = weapon ? PARRY_CASE_WEAPON : PARRY_CASE_HAND))
		to_chat(attacker, span_notice("[defender] turns your blow aside."))
		to_chat(defender, span_notice("You turn [attacker]'s blow aside."))
		return TRUE
	defender.do_damaged_animation(attacker)
	playsound(defender, 'sound/weapons/tap.ogg', 40, TRUE, -1)
	to_chat(attacker, span_notice("You touch [defender] with [weapon || "your fist"]."))
	to_chat(defender, span_notice("[attacker] touches you with [weapon || "a fist"]."))
	attacker.practise_sparring(skill, defender)
	return TRUE

/// Learns from a blow landed on or parried from other in a bout.
/mob/living/carbon/human/proc/practise_sparring(skill, mob/living/carbon/human/other)
	if(!skill)
		return FALSE
	return practise(skill, TRAINING_XP_SPAR, max(SKILL_LEVEL_EXPERT, other.get_skill_level(skill)))

/// Whether this dwarf, played by nobody, works instead of training with its squad.
/mob/living/carbon/human/proc/too_busy_to_spar()
	return istype(ai_controller, /datum/ai_controller/dwarf) && dwarf_ai_on_duty(src)?.order != SQUAD_ORDER_TRAIN

/mob/living/carbon/human/verb/fortress_spar()
	set name = "Spar"
	set category = "IC"
	set desc = "Practise fighting with somebody in the same barracks, without hurting each other."
	if(stat != CONSCIOUS)
		return
	if(spar_opponent())
		stop_sparring()
		return
	var/datum/stockpile/barracks = barracks_here()
	if(!barracks)
		to_chat(src, span_warning("Stand in a barracks. The leader or the manager marks one out in Stockpiles."))
		return
	if(!can_spar())
		to_chat(src, span_warning("You are in no state to spar."))
		return
	var/list/partners = list()
	for(var/mob/living/carbon/human/H as anything in barracks.dwarves_inside())
		if(H != src && H.can_spar() && !H.spar_opponent())
			partners += list(pick_line(H, H.real_name, H.too_busy_to_spar() ? "Has other things to do until its squad trains." : null, icon = "user"))
	if(!length(partners))
		to_chat(src, span_warning("Nobody here is free to spar with you."))
		return
	var/mob/living/carbon/human/other = pick_one(src, "Spar", "With whom do you spar?", partners)
	if(QDELETED(src) || QDELETED(other))
		return
	if(other.too_busy_to_spar())
		to_chat(src, span_warning("[other] has other things to do. Its squad would have to be ordered to train."))
		return
	if(!istype(other.ai_controller, /datum/ai_controller/dwarf) && tgui_alert(other, "[real_name] wants to spar with you. Neither of you will be hurt.", "Spar", list("Spar", "No"), 20 SECONDS) != "Spar")
		to_chat(src, span_warning("[other] doesn't want to spar now."))
		return
	if(QDELETED(src) || QDELETED(other))
		return
	if(other.spar_opponent() || !start_sparring(other))
		to_chat(src, span_warning("You can't spar with [other] now."))

// ---- the furniture ---------------------------------------------------------------

/// Things one dwarf at a time practises on.
/obj/structure/training
	icon = 'dwarfs/icons/structures/training.dmi'
	density = TRUE
	anchored = TRUE
	max_integrity = 150
	/// Weakref of the AI dwarf that practises here, and until when it is taken.
	var/datum/weakref/trainee
	var/taken_until = 0

/// TRUE when no other AI dwarf is practising here.
/obj/structure/training/proc/free_for(mob/living/carbon/human/H)
	return world.time >= taken_until || trainee?.resolve() == H

/obj/structure/training/proc/take(mob/living/carbon/human/H)
	trainee = WEAKREF(H)
	taken_until = world.time + 10 SECONDS

/// Shakes from a blow.
/obj/structure/training/proc/shake()
	animate(src, pixel_w = pick(-2, 2), time = 0.1 SECONDS)
	animate(pixel_w = 0, time = 0.2 SECONDS)

/obj/structure/training/dummy
	name = "training dummy"
	desc = "A straw figure on a post to practise blows on."
	icon_state = "dummy"

/obj/structure/training/dummy/examine(mob/user)
	. = ..()
	. += "<br>Striking it with a weapon or a fist teaches that skill up to [SSskills.level_names[SKILL_LEVEL_COMPETENT]]."

// Weapons don't wear it down. A pick, a hammer or another tool still breaks it up.
/obj/structure/training/dummy/attacked_by(obj/item/I, mob/living/user)
	var/skill = fighting_skill(I)
	if(!skill || !ishuman(user))
		return ..()
	struck(user, skill)

/obj/structure/training/dummy/attack_hand(mob/living/carbon/human/user, list/modifiers)
	if(!istype(user) || user.a_intent != INTENT_HARM)
		return ..()
	user.changeNext_move(CLICK_CD_MELEE)
	user.do_attack_animation(src, no_effect = TRUE)
	struck(user, /datum/skill/melee/martial)
	return TRUE

/obj/structure/training/dummy/proc/struck(mob/living/carbon/human/user, skill)
	playsound(src, 'sound/weapons/tap.ogg', 40, TRUE, -1)
	shake()
	return user.practise(skill, TRAINING_XP_DUMMY, SKILL_LEVEL_COMPETENT)

/obj/structure/training/archery_target
	name = "archery target"
	desc = "A round of packed straw to shoot at."
	icon_state = "target"

/obj/structure/training/archery_target/examine(mob/user)
	. = ..()
	. += "<br>Hitting it from [ARCHERY_MIN_RANGE] or more tiles away teaches archery up to [SSskills.level_names[SKILL_LEVEL_EXPERT]]. The arrows can be picked up again."

/obj/structure/training/archery_target/bullet_act(obj/projectile/P)
	var/mob/living/carbon/human/shooter = P.firer
	var/obj/item/gun/G = P.fired_from
	if(istype(shooter) && istype(G) && G.ranged_skill && get_dist(P.starting || shooter, src) >= ARCHERY_MIN_RANGE)
		shooter.practise(G.ranged_skill, TRAINING_XP_TARGET, SKILL_LEVEL_EXPERT)
	P.damage = 0 // the straw takes it
	shake()
	return ..()

/obj/structure/blueprint/training_dummy
	name = "training dummy"
	desc = "A straw figure on a post to practise blows on."
	target_structure = /obj/structure/training/dummy
	reqs = list(/obj/item/stack/sheet/planks=3, /obj/item/stack/sheet/cloth=1)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 40

/obj/structure/blueprint/archery_target
	name = "archery target"
	desc = "A round of packed straw to shoot at."
	target_structure = /obj/structure/training/archery_target
	reqs = list(/obj/item/stack/sheet/planks=2, /obj/item/stack/sheet/cloth=2)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 40

// ---- the barracks ----------------------------------------------------------------

/// The barracks nearest to M, the one M stands in first, or null.
/datum/fortress_state/proc/nearest_barracks(mob/M)
	RETURN_TYPE(/datum/stockpile)
	var/turf/here = get_turf(M)
	var/best = INFINITY
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind != FORTRESS_BARRACKS || !here || S.z != here.z || !S.open_spot())
			continue
		var/score = S.contains(here, storey_of(M)) ? -1 : get_dist(here, S.open_spot()) + 10 * abs(S.storey - storey_of(M))
		if(score < best)
			best = score
			. = S

/// The tile nearest to the middle of the zone that somebody can stand on, or null.
/datum/stockpile/proc/open_spot()
	RETURN_TYPE(/turf)
	var/turf/middle = locate(round((x1 + x2) / 2), round((y1 + y2) / 2), z)
	var/best = INFINITY
	for(var/turf/T as anything in open_spots())
		var/dist = get_dist(T, middle)
		if(dist < best)
			best = dist
			. = T

/// The zone's tiles somebody can stand on.
/datum/stockpile/proc/open_spots()
	. = list()
	for(var/turf/T as anything in turfs())
		if(storey_walkable(T, storey) && !T.is_blocked_turf(TRUE, storey = storey))
			. += T

/// The things of type to practise on in the zone.
/datum/stockpile/proc/training_things(type)
	. = list()
	for(var/turf/T as anything in turfs())
		for(var/obj/structure/training/thing in T) // any storey: checked below
			if(istype(thing, type) && storey_of(thing) == storey)
				. += thing

/// The barracks' line for the stocks report.
/datum/stockpile/proc/barracks_words()
	var/dummies = length(training_things(/obj/structure/training/dummy))
	var/targets = length(training_things(/obj/structure/training/archery_target))
	return "barracks, [dummies] training dumm[dummies == 1 ? "y" : "ies"], [targets] archery target\s, [length(dwarves_inside())] inside"

#undef TRAINING_BEAT
#undef TRAINING_XP_SPAR
#undef TRAINING_XP_DUMMY
#undef TRAINING_XP_TARGET
#undef TRAINING_XP_DRILL
#undef TRAINING_NOTE_COOLDOWN
#undef SPAR_HEALTH
#undef ARCHERY_MIN_RANGE
