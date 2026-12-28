// Vampires (Fortress Mode), after Dwarf Fortress's.
//
// One of a band of migrants may be a vampire. Nobody is told. It works like everybody else,
// but it never eats, drinks or sleeps. When it is thirsty for blood it goes to somebody who
// is asleep with nobody awake in sight, and drinks. Played and unplayed dwarves are bitten
// alike. One visit leaves a dwarf pale and weak for a while; one to somebody who has lost blood already
// kills them. Only a dwarf nobody plays is ever a vampire, and no player can take one over.
//
// How it is found out: it is seen at it, which opens a case against it; its victims have two
// small marks on the neck; and it may confess when it is questioned (justice.dm). What to
// do with it then is up to the fortress.

/// Minutes of play between two drinks, and before the first.
#define VAMPIRE_THIRST 20
/// How far it goes for one, in tiles and storeys.
#define VAMPIRE_RANGE 40
#define VAMPIRE_STOREYS 2
#define VAMPIRE_DRINK_TIME (6 SECONDS)
/// The blood it takes. More would suffocate a dwarf before it has made new blood.
#define VAMPIRE_DRINK 90
/// Somebody with less blood than this dies of it.
#define VAMPIRE_FATAL BLOOD_VOLUME_SAFE
/// This long overdue it takes somebody who is weak still.
#define VAMPIRE_DESPERATE 15
#define FANG_MARKS_TIME (20 MINUTES)
/// The fortress has to be this old and have this many dwarves.
#define VAMPIRE_LEAST_AGE (60 MINUTES)
#define VAMPIRE_LEAST_DWARVES 10
/// How likely a band of migrants brings one, while there is none.
#define VAMPIRE_CHANCE 15

/mob/living/carbon/human
	var/vampire = FALSE
	/// caravan_minutes when it is thirsty next.
	var/vampire_next = 0
	/// Who it drank from.
	var/list/vampire_victims
	/// world.time until which a vampire's bite shows on this dwarf.
	var/fang_marks_until = 0
	var/fang_marks_felt = FALSE

/// A vampire from now on, thirsty at caravan_minutes thirsty_at.
/mob/living/carbon/human/proc/make_vampire(thirsty_at)
	vampire = TRUE
	vampire_next = isnum(thirsty_at) ? thirsty_at : GLOB.fortress.caravan_minutes + VAMPIRE_THIRST
	ADD_TRAIT(src, TRAIT_NOHUNGER, VAMPIRE_TRAIT)
	ADD_TRAIT(src, TRAIT_SLEEPIMMUNE, VAMPIRE_TRAIT)
	SEND_SIGNAL(src, COMSIG_CLEAR_MOOD_EVENT, "tired")

/datum/fortress_state/proc/has_vampire()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.vampire && H.stat != DEAD)
			return TRUE
	return FALSE

/// A band of migrants has come: one of them may be a vampire.
/datum/fortress_state/proc/maybe_hide_vampire(list/migrants)
	if(length(migrants) < 2 || fortress_age() < VAMPIRE_LEAST_AGE || population() < VAMPIRE_LEAST_DWARVES || !embark_site().ai_work || has_vampire() || !prob(VAMPIRE_CHANCE))
		return
	var/mob/living/carbon/human/H = pick(migrants)
	H.make_vampire()
	log_game("[H.real_name] came as a vampire.")

// ---- drinking ----------------------------------------------------------------------------------

/// TRUE when V could drink from H now: it sleeps, and nobody awake would see.
/proc/vampire_wants(mob/living/carbon/human/V, mob/living/carbon/human/H)
	if(QDELETED(H) || H == V || H.vampire || H.is_child() || H.stat != UNCONSCIOUS || !H.asleep_since || H.snatched || !isturf(H.loc) || H.z != V.z)
		return FALSE
	if(H.blood_volume < VAMPIRE_FATAL && GLOB.fortress.caravan_minutes < V.vampire_next + VAMPIRE_DESPERATE)
		return FALSE
	return !length(dwarf_witnesses(H.loc, storey_of(H), list(V)))

/// Sends a thirsty vampire to somebody asleep. TRUE when it is on its way.
/proc/dwarf_ai_vampire(mob/living/carbon/human/V, datum/ai_controller/dwarf/controller)
	if(GLOB.fortress.caravan_minutes < V.vampire_next)
		return FALSE
	var/mob/living/carbon/human/victim
	var/best = INFINITY
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.z != V.z || get_dist(V, H) > VAMPIRE_RANGE || abs(storey_of(V) - storey_of(H)) > VAMPIRE_STOREYS)
			continue
		if(controller.has_failed(H) || !vampire_wants(V, H))
			continue
		var/score = get_dist(V, H) + (H.blood_volume < VAMPIRE_FATAL ? 1000 : 0)
		if(score < best)
			best = score
			victim = H
	if(!victim)
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/drink_blood, victim)
	return TRUE

/datum/ai_behavior/dwarf_need/drink_blood/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/victim)
	return same_storey(H, victim) && vampire_wants(H, victim)

/datum/ai_behavior/dwarf_need/drink_blood/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/victim)
	controller.blackboard["dwarf_busy_until"] = world.time + VAMPIRE_DRINK_TIME + 2 SECONDS
	INVOKE_ASYNC(H, TYPE_PROC_REF(/mob/living/carbon/human, drink_blood), victim)
	return TRUE

/// Bends over victim and drinks, unless it is disturbed. Returns TRUE when it did.
/mob/living/carbon/human/proc/drink_blood(mob/living/carbon/human/victim)
	face_atom(victim)
	limb_work_as("treat")
	if(!do_after(src, VAMPIRE_DRINK_TIME, victim) || QDELETED(src) || stat || QDELETED(victim) || victim.stat != UNCONSCIOUS || !Adjacent(victim) || !same_storey(src, victim))
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	vampire_next = fort.caravan_minutes + VAMPIRE_THIRST
	LAZYOR(vampire_victims, victim.real_name)
	var/fatal = victim.blood_volume < VAMPIRE_FATAL
	victim.blood_volume = fatal ? 0 : victim.blood_volume - VAMPIRE_DRINK
	victim.fang_marks_until = world.time + FANG_MARKS_TIME
	victim.fang_marks_felt = FALSE
	log_game("The vampire [real_name] drank from [key_name(victim)][fatal ? ", who died of it" : ""].")
	var/list/witnesses = dwarf_witnesses(victim.loc, storey_of(victim), list(src))
	if(fatal)
		victim.lastattacker = null // No murderer is named unless somebody saw it.
		victim.death()
		var/text = "[victim.real_name] was found dead, without a drop of blood."
		fort.add_chronicle(text)
		tell_dwarves(span_userdanger(text))
	if(fatal || length(witnesses))
		fort.report_vampire(src, victim, fatal, witnesses)
	return TRUE

/// Opens a case over victim. V is only a suspect when somebody saw it.
/datum/fortress_state/proc/report_vampire(mob/living/carbon/human/V, mob/living/carbon/human/victim, fatal, list/witnesses)
	var/list/names = list()
	for(var/mob/living/carbon/human/H as anything in witnesses)
		names += H.real_name
	var/list/suspects = list()
	if(length(names))
		suspects[fortress_member_key(V)] = V.real_name
		var/text = "[names[1]] saw [V.real_name] drink [victim.real_name]'s blood. [V.real_name] is a vampire!"
		add_chronicle(text)
		tell_dwarves(span_userdanger(text))
	return open_case(fatal ? "murder" : "assault", victim.real_name, suspects, names, fatal ? "[victim.real_name] was found drained of blood, with two small marks on the neck." : "Somebody drank [victim.real_name]'s blood.")

/// What a vampire says when it talks. It becomes a suspect in the open case it is about.
/datum/fortress_state/proc/vampire_confession(mob/living/carbon/human/V, datum/justice_case/C)
	var/key = fortress_member_key(V)
	for(var/id in justice_cases)
		var/datum/justice_case/other = justice_cases[id]
		if(!other.closed && (other.victim in V.vampire_victims))
			other.suspects[key] = V.real_name
	if(C && !C.closed)
		C.suspects[key] = V.real_name
	add_chronicle("[V.real_name] confessed to being a vampire.")
	return "[V.real_name] confesses to being a vampire[length(V.vampire_victims) ? ", and to drinking the blood of [english_list(V.vampire_victims)]" : ""]."

/// The dwarf wakes and feels what was done to it.
/mob/living/carbon/human/proc/wake_from_bite()
	fang_marks_felt = TRUE
	visible_message(span_warning("[src] wakes pale and weak, with two small marks on the neck."), span_userdanger("You wake pale and weak. There are two small marks on your neck."))
	SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, "bitten", /datum/mood_event/vampire_bite)

/datum/mood_event/vampire_bite
	description = span_boldwarning("Something drank my blood while I slept.\n")
	mood_change = -5
	timeout = 15 MINUTES

#undef VAMPIRE_THIRST
#undef VAMPIRE_RANGE
#undef VAMPIRE_STOREYS
#undef VAMPIRE_DRINK_TIME
#undef VAMPIRE_DRINK
#undef VAMPIRE_FATAL
#undef VAMPIRE_DESPERATE
#undef FANG_MARKS_TIME
#undef VAMPIRE_LEAST_AGE
#undef VAMPIRE_LEAST_DWARVES
#undef VAMPIRE_CHANCE
