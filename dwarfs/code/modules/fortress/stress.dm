// Stress, after Dwarf Fortress's.
//
// A dwarf's thoughts are its mood events, and its stress is the long-term
// side of mood (the mood component's sanity, turned upside down). Bad
// thoughts build stress and good ones wear it down. Stress already slows work
// through the mood component; here it also lowers the quality of what a dwarf
// makes, and at its worst brings a breakdown: a few minutes of shaking hands,
// with its cause shown among the dwarf's thoughts. Stress never takes control
// of the dwarf away from the player.
//
// Meaningful work brings it down: finishing a job board order, meeting a
// mandate, making an artifact. So do the existing room, beauty and food
// thoughts.

/// How long a breakdown lasts.
#define STRESS_BREAKDOWN_TIME (3 MINUTES)
/// Between the bouts of shivering in a breakdown.
#define STRESS_SHIVER_INTERVAL (2.5 SECONDS)
/// The shortest time between two breakdowns of the same dwarf.
#define STRESS_BREAKDOWN_COOLDOWN (15 MINUTES)

/datum/fortress_state
	/// Dwarf key to the time their breakdown ends.
	var/list/breakdown_until = list()
	/// Dwarf key to the time they may next break down.
	var/list/next_breakdown = list()
	/// Dwarf key to current breakdown kind (melancholy / tantrum / berserk).
	var/list/breakdown_kind = list()
	/// Dwarf key to how many breakdowns they have suffered.
	var/list/breakdown_count = list()
	/// Dwarf key to TRUE if the current breakdown already opened an assault case.
	var/list/breakdown_reported = list()

/// A dwarf's stress from 0 (calm) to 100 (breaking).
/proc/dwarf_stress(mob/living/L)
	var/datum/component/mood/mood = L?.GetComponent(/datum/component/mood)
	if(!mood)
		return 0
	return clamp(round((SANITY_GREAT - mood.sanity) / (SANITY_GREAT - SANITY_INSANE) * 100), 0, 100)

/// A word for a stress level, for the player.
/proc/stress_words(stress)
	switch(stress)
		if(0 to 19)
			return "calm"
		if(20 to 39)
			return "a little strained"
		if(40 to 59)
			return "stressed"
		if(60 to 79)
			return "very stressed"
		else
			return "close to breaking"

/// TRUE while a dwarf is in a breakdown.
/datum/fortress_state/proc/in_breakdown(mob/living/L)
	if(!L)
		return FALSE
	return world.time < (breakdown_until[fortress_member_key(L)] || 0)

/// The active breakdown state for L (melancholy, tantrum, berserk), or null.
/datum/fortress_state/proc/get_breakdown_kind(mob/living/L)
	if(!in_breakdown(L))
		return null
	return breakdown_kind[fortress_member_key(L)] || STRESS_BREAKDOWN_MELANCHOLY

/// Clears active breakdown state for a fortress member key.
/datum/fortress_state/proc/clear_breakdown(key)
	if(!key)
		return
	breakdown_until -= key
	breakdown_kind -= key
	breakdown_reported -= key

/datum/fortress_state/proc/on_breakdown_qdel(datum/source)
	SIGNAL_HANDLER
	if(ismob(source))
		var/key = fortress_member_key(source)
		clear_breakdown(key)
		next_breakdown -= key
		breakdown_count -= key

/// How many grades stress takes off what a dwarf makes.
/datum/fortress_state/proc/stress_grade_penalty(mob/living/L)
	if(!L)
		return 0
	. = 0
	if(dwarf_stress(L) >= 60)
		.++
	if(in_breakdown(L))
		.++

/// Starts a breakdown. The cause is the dwarf's worst thought.
/// Players always get melancholy (never taking control away); AI dwarves escalate
/// through melancholy -> tantrum -> berserk based on stress and prior breakdowns.
/datum/fortress_state/proc/start_breakdown(mob/living/carbon/human/H, forced_kind = null)
	if(!H || QDELETED(H) || H.stat == DEAD || H.is_child())
		return FALSE
	var/key = fortress_member_key(H)
	if(in_breakdown(H) || world.time < (next_breakdown[key] || 0))
		return FALSE
	var/cause = "everything"
	var/datum/component/mood/mood = H.GetComponent(/datum/component/mood)
	if(mood)
		var/worst = 0
		for(var/category in mood.mood_events)
			var/datum/mood_event/event = mood.mood_events[category]
			if(event.mood_change < worst)
				worst = event.mood_change
				var/static/regex/tags = regex("<\[^>]*>", "g")
				cause = trim(replacetext(replacetext(event.description, tags, ""), "\n", ""))
	var/prior = breakdown_count[key] || 0
	var/kind = STRESS_BREAKDOWN_MELANCHOLY
	if(forced_kind in list(STRESS_BREAKDOWN_MELANCHOLY, STRESS_BREAKDOWN_TANTRUM, STRESS_BREAKDOWN_BERSERK))
		kind = forced_kind
	else if(!H.client)
		var/stress = dwarf_stress(H)
		if(stress >= 95 || prior >= 2)
			kind = STRESS_BREAKDOWN_BERSERK
		else if(stress >= 85 || prior >= 1)
			kind = STRESS_BREAKDOWN_TANTRUM
	breakdown_until[key] = world.time + STRESS_BREAKDOWN_TIME
	next_breakdown[key] = world.time + STRESS_BREAKDOWN_COOLDOWN
	breakdown_kind[key] = kind
	breakdown_count[key] = prior + 1
	breakdown_reported -= key
	RegisterSignal(H, COMSIG_PARENT_QDELETING, PROC_REF(on_breakdown_qdel), override = TRUE)
	SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "stress_breakdown", /datum/mood_event/stress_breakdown, null, null, cause)
	to_chat(H, span_userdanger("It is all too much. Your hands shake and nothing you make comes out right. ([cause])"))
	switch(kind)
		if(STRESS_BREAKDOWN_TANTRUM)
			add_chronicle("[H.real_name] threw a tantrum under stress.")
		if(STRESS_BREAKDOWN_BERSERK)
			add_chronicle("[H.real_name] went berserk under stress!")
		else
			add_chronicle("[H.real_name] broke down under stress.")
	shiver(H)
	return TRUE

/// Executes one breakdown action for an AI dwarf (tantrum/berserk assaults & justice cases).
/datum/fortress_state/proc/breakdown_act(mob/living/carbon/human/H)
	if(!H || QDELETED(H) || H.stat != CONSCIOUS || H.client || !in_breakdown(H))
		return FALSE
	var/key = fortress_member_key(H)
	var/kind = get_breakdown_kind(H)
	if(kind != STRESS_BREAKDOWN_TANTRUM && kind != STRESS_BREAKDOWN_BERSERK)
		return FALSE
	var/mob/living/carbon/human/victim
	var/best_dist = INFINITY
	var/search_range = (kind == STRESS_BREAKDOWN_BERSERK) ? 5 : 1
	var/turf/from_turf = get_turf(H)
	var/my_storey = storey_of(H)
	for(var/mob/living/carbon/human/other in orange(search_range, H))
		if(other == H || other.stat == DEAD || !(other in GLOB.dwarf_list) || !same_storey(H, other))
			continue
		var/turf/other_turf = get_turf(other)
		if(!from_turf || !other_turf || !storey_line_clear(from_turf, other_turf, my_storey, list()))
			continue
		var/dist = get_dist(H, other)
		if(dist < best_dist)
			best_dist = dist
			victim = other
	if(!victim)
		return FALSE
	if(best_dist > 1 && kind == STRESS_BREAKDOWN_BERSERK)
		step_towards(H, victim)
		return TRUE
	if(best_dist <= 1)
		dwarf_ai_strike(H, victim)
		if(!breakdown_reported[key])
			breakdown_reported[key] = TRUE
			var/list/suspects = list()
			suspects[key] = H.real_name
			open_case("assault", victim.real_name, suspects, list(victim.real_name), "[H.real_name] assaulted [victim.real_name] during a [kind].")
		return TRUE
	return FALSE

/// A dwarf in a breakdown weeps, trembles, throws a tantrum, or lashes out until it is over.
/datum/fortress_state/proc/shiver(mob/living/L)
	if(QDELETED(L) || L.stat == DEAD)
		if(L)
			clear_breakdown(fortress_member_key(L))
		return
	if(!in_breakdown(L))
		clear_breakdown(fortress_member_key(L))
		return
	var/mob/living/carbon/human/H = L
	if(istype(H) && !H.client && H.stat == CONSCIOUS)
		var/kind = get_breakdown_kind(H)
		if(kind == STRESS_BREAKDOWN_TANTRUM || kind == STRESS_BREAKDOWN_BERSERK)
			breakdown_act(H)
	if(L.stat == CONSCIOUS && !L.limb_act(pick("scream", "cry", "tremble")))
		animate(L, pixel_x = 2, time = 1, loop = 6, flags = ANIMATION_RELATIVE|ANIMATION_PARALLEL)
		animate(pixel_x = -2, time = 1, flags = ANIMATION_RELATIVE)
	addtimer(CALLBACK(src, PROC_REF(shiver), L), STRESS_SHIVER_INTERVAL)

/// Breaks down any living dwarf (player or AI) whose stress has peaked, and cleans up stale entries.
/datum/fortress_state/proc/check_stress()
	for(var/key in breakdown_until.Copy())
		if(world.time >= breakdown_until[key])
			clear_breakdown(key)
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat == DEAD)
			clear_breakdown(fortress_member_key(H))
			continue
		if(dwarf_stress(H) >= 80)
			start_breakdown(H)

/// Gives a dwarf a good thought for meaningful work.
/datum/fortress_state/proc/give_relief(mob/living/L, category, event_type)
	if(L && L.stat != DEAD)
		SEND_SIGNAL(L, COMSIG_ADD_MOOD_EVENT, category, event_type)

/// Gives every living dwarf a good thought.
/datum/fortress_state/proc/give_fortress_relief(category, event_type, mob/except)
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H != except)
			give_relief(H, category, event_type)

/// Finds a living dwarf by fortress key.
/datum/fortress_state/proc/dwarf_by_key(key)
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD && fortress_member_key(H) == key)
			return H

/datum/mood_event/stress_breakdown
	mood_change = -4
	timeout = STRESS_BREAKDOWN_TIME

/datum/mood_event/stress_breakdown/add_effects(cause)
	description = span_boldwarning("I broke down. [cause]\n")

/datum/mood_event/finished_order
	description = span_nicegreen("I did good work for the fortress.\n")
	mood_change = 4
	timeout = 10 MINUTES

/datum/mood_event/mandate_met
	description = span_nicegreen("We met the mandate.\n")
	mood_change = 3
	timeout = 10 MINUTES

/datum/mood_event/mandate_broken
	description = span_warning("My mandate was ignored.\n")
	mood_change = -3
	timeout = 10 MINUTES

/datum/mood_event/made_artifact
	description = span_nicegreen("I made an artifact! It will be remembered.\n")
	mood_change = 10
	timeout = 30 MINUTES

/datum/mood_event/fortress_artifact
	description = span_nicegreen("An artifact was made in our fortress.\n")
	mood_change = 2
	timeout = 10 MINUTES

#undef STRESS_BREAKDOWN_TIME
#undef STRESS_SHIVER_INTERVAL
#undef STRESS_BREAKDOWN_COOLDOWN
