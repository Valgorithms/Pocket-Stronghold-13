// Cave adaptation, after Dwarf Fortress's CAVE_ADAPT mechanic.
//
// Dwarves who spend too long underground grow adapted to the dark:
// - At 1 fortress year (CAVE_ADAPTATION_IRRITATED_MINUTES): irritated by the sun.
// - At 1.5 fortress years (CAVE_ADAPTATION_NAUSEATED_MINUTES): nauseated by the sun.
// - Capped at 2 fortress years (CAVE_ADAPTATION_MAX_MINUTES).
//
// Cave adaptation has no ill effect while underground. Only dwarves suffer from
// it, and only enduring outdoor sunlight on the surface cures it (applying the
// matching negative thought and symptoms, then resetting the timer to zero).

/datum/species
	/// TRUE when members of this species accumulate cave adaptation underground (dwarves only).
	var/cave_adapts = FALSE

/mob/living/carbon/human
	/// Fortress minutes accumulated underground without curing cave adaptation in sunlight.
	var/cave_adaptation = 0

/// TRUE when this mob's species suffers from cave adaptation.
/mob/living/carbon/human/proc/can_cave_adapt()
	if(QDELETED(src))
		return FALSE
	return !!dna?.species?.cave_adapts

/// Returns this mob's current cave adaptation stage (CAVE_ADAPTATION_STAGE_*).
/mob/living/carbon/human/proc/cave_adaptation_stage()
	if(!can_cave_adapt())
		return CAVE_ADAPTATION_STAGE_NONE
	if(cave_adaptation >= CAVE_ADAPTATION_NAUSEATED_MINUTES)
		return CAVE_ADAPTATION_STAGE_NAUSEATED
	if(cave_adaptation >= CAVE_ADAPTATION_IRRITATED_MINUTES)
		return CAVE_ADAPTATION_STAGE_IRRITATED
	return CAVE_ADAPTATION_STAGE_NONE

/// Returns a readable label for this mob's cave adaptation stage, or null if not adapted.
/mob/living/carbon/human/proc/cave_adaptation_label()
	switch(cave_adaptation_stage())
		if(CAVE_ADAPTATION_STAGE_IRRITATED)
			return "irritated by the sun"
		if(CAVE_ADAPTATION_STAGE_NAUSEATED)
			return "nauseated by the sun"
	return null

/// Applies sunlight sickness to a cave-adapted dwarf and cures their cave adaptation.
/// Returns TRUE when sickness triggered.
/mob/living/carbon/human/proc/apply_sun_sickness()
	if(!can_cave_adapt() || stat == DEAD)
		return FALSE
	var/stage = cave_adaptation_stage()
	if(stage == CAVE_ADAPTATION_STAGE_NONE)
		return FALSE
	cave_adaptation = 0
	if(stage == CAVE_ADAPTATION_STAGE_NAUSEATED)
		Dizzy(CAVE_ADAPTATION_NAUSEATED_DIZZINESS)
		adjustStaminaLoss(CAVE_ADAPTATION_NAUSEATED_STAMINA)
		SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, CAVE_ADAPTATION_MOOD_CATEGORY, /datum/mood_event/cave_adaptation_nauseated)
		to_chat(src, span_userdanger("The harsh sunlight turns your stomach!"))
		vomit(stun = TRUE)
		return TRUE
	Dizzy(CAVE_ADAPTATION_IRRITATED_DIZZINESS)
	adjustStaminaLoss(CAVE_ADAPTATION_IRRITATED_STAMINA)
	SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, CAVE_ADAPTATION_MOOD_CATEGORY, /datum/mood_event/cave_adaptation_irritated)
	to_chat(src, span_warning("The bright sunlight irritates your eyes and leaves you dizzy."))
	return TRUE

/// Advances or triggers cave adaptation for one fortress tick (minutes).
/// Underground time accumulates up to CAVE_ADAPTATION_MAX_MINUTES with no ill
/// effect; enduring the surface sun triggers sickness and cures adaptation.
/mob/living/carbon/human/proc/tick_cave_adaptation(minutes = CAVE_ADAPTATION_TICK_MINUTES)
	if(!can_cave_adapt() || stat == DEAD || HAS_TRAIT_FROM(src, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT))
		return FALSE
	if(is_underground(src))
		cave_adaptation = clamp(cave_adaptation + max(minutes, 0), 0, CAVE_ADAPTATION_MAX_MINUTES)
		return FALSE
	if(is_on_surface(src) && GLOB.outdoors.sun_is_up())
		return apply_sun_sickness()
	return FALSE

/datum/fortress_state
	/// Last caravan_minutes value processed by check_cave_adaptation().
	var/cave_adaptation_minute = 0

/// Advances or triggers cave adaptation for every living dwarf by minutes of play.
/datum/fortress_state/proc/advance_cave_adaptation(minutes = CAVE_ADAPTATION_TICK_MINUTES)
	if(minutes <= 0)
		return
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || H.stat == DEAD)
			continue
		H.tick_cave_adaptation(minutes)

/// Every half minute (SSfortress): updates cave adaptation by the fortress play
/// time elapsed since the last check (caravan_minutes). Paused time does not accumulate.
/datum/fortress_state/proc/check_cave_adaptation()
	if(caravan_minutes <= cave_adaptation_minute)
		return
	var/elapsed = caravan_minutes - cave_adaptation_minute
	cave_adaptation_minute = caravan_minutes
	advance_cave_adaptation(elapsed)

/datum/fortress_state/proc/cave_adaptation_save_record(list/record)
	record["cave_adaptation_minute"] = cave_adaptation_minute
	return record

/datum/fortress_state/proc/cave_adaptation_load_record(list/record)
	if(isnum(record["cave_adaptation_minute"]))
		cave_adaptation_minute = record["cave_adaptation_minute"]
	else
		cave_adaptation_minute = caravan_minutes

/// Negative thought applied when a mildly cave-adapted dwarf endures sunlight.
/datum/mood_event/cave_adaptation_irritated
	description = span_warning("I was irritated by the sun recently.\n")
	mood_change = CAVE_ADAPTATION_IRRITATED_MOOD
	timeout = CAVE_ADAPTATION_MOOD_TIMEOUT

/// Negative thought applied when a severely cave-adapted dwarf endures sunlight.
/datum/mood_event/cave_adaptation_nauseated
	description = span_boldwarning("I was nauseated by the sun recently.\n")
	mood_change = CAVE_ADAPTATION_NAUSEATED_MOOD
	timeout = CAVE_ADAPTATION_MOOD_TIMEOUT
