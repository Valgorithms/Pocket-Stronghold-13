// Needs and focus, after Dwarf Fortress's personality needs.
//
// A dwarf has a small set of needs, each with a weight of 1, 2, 5 or 10 set by
// its personality facets. A satisfied need sits at NEED_VALUE_MAX (400). Unmet
// needs fall towards a negative floor (NEED_DISTRACTED_THRESHOLD); the heavier
// the weight, the faster they fall. Satisfying a need refreshes it to 400.
//
// Focus is the ratio of met need value over unmet need value, 100% being
// neutral. Focus is independent of mood: a dwarf can be happy and unfocused.
// It shifts the dwarf's effective skill by up to 50% either way, which is what
// changes the quality of what it makes (get_effective_skill_level,
// item_quality.dm). Low focus also brings its own bad thought.
//
// Needs drive personal work: a dwarf with an unmet need goes to satisfy it
// (praying, tavern company, a drink, a meal, a craft) before ordinary work.
// A high-priority need (praying) is not dropped for a fortress order; a
// low-priority one is (dwarf_ai_needs, dwarf_ai.dm).
//
// Needs are kept by fortress key and saved with the dwarf in fortress_save.dm.

/// A kind of need, with its facet weight and the label for its status.
/datum/personality_need
	var/id
	/// The personality facet that sets this need's weight (0-100), or null for a fixed weight.
	var/facet
	/// Weight used when the facet is missing (NEED_WEIGHT_*).
	var/default_weight = NEED_WEIGHT_1
	/// TRUE when the need is high priority: personal work for it is never cancelled for a fortress order.
	var/high_priority = FALSE
	/// What it reads as when satisfied, and when unmet.
	var/met_word = "unfettered"
	var/unmet_word = "unfocused"

/// Every need a dwarf can have, by id.
/proc/personality_needs()
	var/static/list/datum/personality_need/needs
	if(isnull(needs))
		needs = list()
		var/list/specs = list(
			list(NEED_PRAY, null, NEED_WEIGHT_5, TRUE, "communing with a deity", "unable to pray"),
			list(NEED_SOCIAL, FACET_GREGARIOUSNESS, NEED_WEIGHT_1, FALSE, "spending time with others", "away from others"),
			list(NEED_DRINK, FACET_IMMODERATION, NEED_WEIGHT_2, FALSE, "drinking", "kept from alcohol"),
			list(NEED_CRAFT, FACET_ART_INCLINED, NEED_WEIGHT_2, FALSE, "practicing a craft", "unable to practice a craft"),
			list(NEED_LEARN, FACET_CURIOUS, NEED_WEIGHT_1, FALSE, "learning something", "not learning anything"),
			list(NEED_MARTIAL, FACET_VIOLENT, NEED_WEIGHT_2, FALSE, "practicing a martial art", "unable to practice a martial art"),
			list(NEED_EAT_WELL, FACET_IMMODERATION, NEED_WEIGHT_2, FALSE, "eating a good meal", "a lack of decent meals"),
			list(NEED_CREATE, FACET_ART_INCLINED, NEED_WEIGHT_1, FALSE, "doing something creative", "doing nothing creative"),
			list(NEED_TAKE_IT_EASY, FACET_ACTIVITY_LEVEL, NEED_WEIGHT_1, FALSE, "taking it easy", "unable to take it easy"))
		for(var/list/spec in specs)
			var/datum/personality_need/N = new
			N.id = spec[1]
			N.facet = spec[2]
			N.default_weight = spec[3]
			N.high_priority = spec[4]
			N.met_word = spec[5]
			N.unmet_word = spec[6]
			needs[N.id] = N
	return needs

/// The need definition for id, or null.
/proc/personality_need(id)
	RETURN_TYPE(/datum/personality_need)
	var/list/datum/personality_need/needs = personality_needs()
	return needs[id]

/// The weight a dwarf's facets give a need: a facet score 0-100 maps to 1, 2, 5 or 10.
/mob/living/carbon/human/proc/need_weight(id)
	var/datum/personality_need/N = personality_need(id)
	if(!N)
		return NEED_WEIGHT_1
	if(!N.facet)
		return N.default_weight
	var/score = get_personality_facet(N.facet)
	if(isnull(score))
		return N.default_weight
	switch(score)
		if(0 to FACET_THRESHOLD_LOW_MAX)
			return NEED_WEIGHT_1
		if(FACET_THRESHOLD_NEUTRAL_MIN to FACET_THRESHOLD_NEUTRAL_MAX)
			return NEED_WEIGHT_2
		if(FACET_THRESHOLD_NEUTRAL_MAX + 1 to FACET_THRESHOLD_VERY_HIGH_MAX)
			return NEED_WEIGHT_5
		if(FACET_THRESHOLD_VERY_HIGH_MAX + 1 to PERSONALITY_FACET_MAX)
			return NEED_WEIGHT_10
	return NEED_WEIGHT_2

/// Dwarf key to (need id to current need value).
/datum/fortress_state
	var/list/dwarf_needs = list()

/// A fortress key's need value for id, or the starting value when it has none yet.
/datum/fortress_state/proc/get_need(mob/living/carbon/human/H, id)
	var/key = fortress_member_key(H)
	var/list/values = dwarf_needs[key]
	var/value = values ? values[id] : null
	if(isnull(value))
		return NEED_VALUE_MAX
	return value

/// Sets a fortress key's need value for id, clamped to the floor and NEED_VALUE_MAX.
/datum/fortress_state/proc/set_need(mob/living/carbon/human/H, id, value)
	var/key = fortress_member_key(H)
	if(!key)
		return
	if(!islist(dwarf_needs[key]))
		dwarf_needs[key] = list()
	dwarf_needs[key][id] = clamp(value, NEED_DISTRACTED_THRESHOLD, NEED_VALUE_MAX)

/// Satisfies a need: refreshes it to NEED_VALUE_MAX, whatever it was.
/datum/fortress_state/proc/satisfy_need(mob/living/carbon/human/H, id)
	if(!H || H.stat == DEAD)
		return FALSE
	var/old = get_need(H, id)
	set_need(H, id, NEED_VALUE_MAX)
	if(old < NEED_VALUE_MAX / 2)
		// A first satisfying thought once the need had got low, as DF gives a good
		// thought and a little relief when a need is met.
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "need_satisfied_[id]", /datum/mood_event/need_satisfied)
	return TRUE

/// How far one need has drifted, 0 when satisfied down to NEED_DISTRACTED_THRESHOLD.
/// Weight 1 needs take NEED_WEIGHT_1_DRAIN_MINUTES to fall to the floor; heavier
/// weights fall proportionally faster (DF: weight 2 ~1 year, 5 ~6 months, 10 ~3 months).
/datum/fortress_state/proc/need_drain_per_minute(mob/living/carbon/human/H, id)
	var/weight = H ? H.need_weight(id) : NEED_WEIGHT_1
	var/span = NEED_WEIGHT_1_DRAIN_MINUTES / max(weight, 1)
	var/drop = NEED_VALUE_MAX - NEED_DISTRACTED_THRESHOLD
	return drop / max(span, 1)

/// Every half minute (SSfortress): unmet needs drift down for every living dwarf.
/datum/fortress_state/proc/check_needs()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || H.stat == DEAD || H.is_child() || HAS_TRAIT_FROM(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT))
			continue
		for(var/id in personality_needs())
			var/value = get_need(H, id)
			if(value > NEED_DISTRACTED_THRESHOLD)
				set_need(H, id, value - need_drain_per_minute(H, id) * NEED_TICK_MINUTES)

/// The ratio of met over unmet need value, 100 being neutral. With nothing
/// unmet yet the ratio has no denominator and the dwarf is neutral; once an
/// unmet need exists a small shortfall reads as Very focused (140%).
/datum/fortress_state/proc/need_focus(mob/living/carbon/human/H)
	if(!H)
		return FOCUS_NEUTRAL
	var/met = 0
	var/unmet = 0
	for(var/id in personality_needs())
		var/value = get_need(H, id)
		if(value >= 0)
			met += value
		else
			unmet += -value
	if(unmet <= 0)
		return FOCUS_NEUTRAL
	return clamp(round(met / unmet * FOCUS_NEUTRAL), 0, FOCUS_VERY_FOCUSED)

/// DF's word for a focus percentage.
/proc/focus_words(focus)
	switch(focus)
		if(FOCUS_VERY_FOCUSED to INFINITY)
			return "very focused"
		if(FOCUS_QUITE_FOCUSED to FOCUS_VERY_FOCUSED - 1)
			return "quite focused"
		if(FOCUS_FOCUSED to FOCUS_QUITE_FOCUSED - 1)
			return "focused"
		if(FOCUS_NEUTRAL to FOCUS_FOCUSED - 1)
			return "untroubled"
		if(FOCUS_DISTRACTED to FOCUS_NEUTRAL - 1)
			return "distracted"
	return "badly distracted"

/// The multiplier focus gives effective skill: up to +50% very focused, down to
/// -50% badly distracted, 1.0 at neutral. Non-dwarves have no needs.
/datum/fortress_state/proc/focus_skill_multiplier(mob/living/carbon/human/H)
	if(!H || !isdwarf(H))
		return 1
	var/focus = need_focus(H)
	return clamp(1 + (focus - FOCUS_NEUTRAL) / FOCUS_NEUTRAL * FOCUS_SKILL_SWING, 1 - FOCUS_SKILL_SWING, 1 + FOCUS_SKILL_SWING)

/// The focus word for a dwarf.
/datum/fortress_state/proc/need_focus_word(mob/living/carbon/human/H)
	return focus_words(need_focus(H))

/// A need's status word, by its value.
/proc/need_value_word(value)
	if(value >= 300)
		return "Unfettered"
	if(value >= 200)
		return "Level-headed"
	if(value >= 100)
		return "Untroubled"
	if(value >= -999)
		return "Not distracted"
	if(value >= -9999)
		return "Unfocused"
	if(value >= -99999)
		return "Distracted"
	return "Badly distracted"

/// A dwarf's needs and focus, as readable lines for the status tab.
/datum/fortress_state/proc/needs_status_lines(mob/living/carbon/human/H)
	var/list/lines = list()
	if(!GLOB.adventure)
		lines += "Sleep: [H.sleep_words()]"
	lines += "Focus: [need_focus(H)]% ([focus_words(need_focus(H))])"
	for(var/id in personality_needs())
		var/datum/personality_need/N = personality_need(id)
		var/value = get_need(H, id)
		lines += "  [N.met_word]: [need_value_word(value)] (weight [H.need_weight(id)])"
	return lines

/// Needs that are not yet satisfied, lowest value first (most urgent).
/datum/fortress_state/proc/unmet_needs(mob/living/carbon/human/H)
	var/list/datum/personality_need/result = list()
	for(var/id in personality_needs())
		if(get_need(H, id) < 100)
			result += personality_need(id)
	return result

/// The highest-priority unmet need for H (a need that personal work may not be
/// cancelled for), or null.
/datum/fortress_state/proc/urgent_need(mob/living/carbon/human/H)
	RETURN_TYPE(/datum/personality_need)
	var/best
	var/best_value = 100
	for(var/id in personality_needs())
		var/datum/personality_need/N = personality_need(id)
		if(!N.high_priority)
			continue
		var/value = get_need(H, id)
		if(value < best_value)
			best_value = value
			best = N
	return best

/// Saves the dwarf needs map with the fortress.
/datum/fortress_state/proc/needs_save_record(list/record)
	var/list/saved = list()
	for(var/key in dwarf_needs)
		var/list/values = dwarf_needs[key]
		if(!islist(values))
			continue
		var/list/copy = list()
		for(var/id in values)
			if(isnum(values[id]))
				copy[id] = values[id]
		if(length(copy))
			saved[key] = copy
	record["dwarf_needs"] = saved
	return record

/datum/fortress_state/proc/needs_load_record(list/record)
	dwarf_needs = list()
	var/list/saved = record["dwarf_needs"]
	if(!islist(saved))
		return
	for(var/key in saved)
		var/list/values = saved[key]
		if(!islist(values))
			continue
		var/list/copy = list()
		for(var/id in values)
			if(isnum(values[id]))
				copy[id] = clamp(values[id], NEED_DISTRACTED_THRESHOLD, NEED_VALUE_MAX)
		dwarf_needs[key] = copy

/datum/mood_event/need_satisfied
	description = span_nicegreen("I did something for myself.\n")
	mood_change = 1
	timeout = 10 MINUTES

/// A dwarf gained a skill rank (skills.dm): learning and martial practice needs are met.
/mob/proc/on_skill_rank_gained(skill)
	return

/mob/living/carbon/human/on_skill_rank_gained(skill)
	if(!isdwarf(src) || stat == DEAD)
		return
	var/datum/fortress_state/fort = GLOB.fortress
	fort.satisfy_need(src, NEED_LEARN)
	if(ispath(skill, /datum/skill/melee) || ispath(skill, /datum/skill/ranged))
		fort.satisfy_need(src, NEED_MARTIAL)

// ---- personal work (dwarf AI) ---------------------------------------------------------

#define BB_NEED_WORK_AT "dwarf_need_work_at"

/// How far a dwarf looks for a good meal (the AI's usual sight).
#define NEEDS_AI_SIGHT 12

/// How long a dwarf waits before trying another unsatisfied personal need, so a
/// need with nowhere to be met does not keep it from working.
#define DWARF_NEED_WORK_REST (30 SECONDS)

/// Chooses personal work for an unmet need of H. With urgent_only, only a
/// high-priority need (praying) that a fortress order may not cancel. Returns
/// TRUE when H is busy with personal work.
/proc/dwarf_ai_personal_need(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, urgent_only = FALSE)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/personality_need/best
	var/best_value = 100
	for(var/id in personality_needs())
		var/datum/personality_need/N = personality_need(id)
		if(urgent_only && !N.high_priority)
			continue
		var/value = fort.get_need(H, id)
		if(value < best_value)
			best_value = value
			best = N
	if(!best)
		return FALSE
	var/last = controller.blackboard[BB_NEED_WORK_AT] || 0
	if(world.time < last + DWARF_NEED_WORK_REST)
		return FALSE
	controller.blackboard[BB_NEED_WORK_AT] = world.time
	return dwarf_ai_meet_need(H, controller, best.id)

/// Tries to satisfy need id for H: queues a behavior and returns TRUE when it
/// found somewhere to go. Needs met by the dwarf's own work (crafting,
/// martial practice, a good meal, a drink it finds itself) return FALSE here.
/proc/dwarf_ai_meet_need(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, id)
	var/datum/fortress_state/fort = GLOB.fortress
	if(H.vampire && (id == NEED_DRINK || id == NEED_EAT_WELL))
		return FALSE
	switch(id)
		if(NEED_PRAY)
			if(!fort.prayer_ready(H))
				return FALSE
			return dwarf_ai_go_to_place(H, controller, FORTRESS_TEMPLE)
		if(NEED_SOCIAL, NEED_TAKE_IT_EASY)
			if(world.time < controller.blackboard["dwarf_tavern_until"])
				return fort.location_at(get_turf(H), storey_of(H), FORTRESS_TAVERN) ? TRUE : FALSE
			return dwarf_ai_go_to_place(H, controller, FORTRESS_TAVERN) || (id == NEED_TAKE_IT_EASY && dwarf_ai_visit_museum(H, controller))
		if(NEED_LEARN)
			if(dwarf_ai_read(H, controller))
				return TRUE
			// Nothing to read in sight: the library has books. The next look finds them there.
			if(!fort.fortress_library() || fort.library_here(H) || !dwarf_ai_go_to_place(H, controller, FORTRESS_LIBRARY))
				return FALSE
			controller.blackboard[BB_NEED_WORK_AT] = 0
			return TRUE
		if(NEED_DRINK)
			var/atom/drink = dwarf_ai_find_drink(H, controller)
			if(drink)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/drink, drink)
				return TRUE
			return FALSE
		if(NEED_EAT_WELL)
			var/obj/item/food = dwarf_ai_find_good_meal(H, controller)
			if(food)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/eat, food)
				return TRUE
			return FALSE
	return FALSE

/// Queues a visit to a location of kind for a personal need.
/proc/dwarf_ai_go_to_place(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, kind)
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/datum/stockpile/S as anything in fort.stockpiles)
		if(S.kind != kind)
			continue
		if(kind == FORTRESS_TAVERN && !S.tavern_furnished())
			continue
		var/turf/spot = dwarf_ai_spot_in(H, controller, S)
		if(spot)
			controller.blackboard["dwarf_social_kind"] = kind
			controller.blackboard["dwarf_target_storey"] = S.storey
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/visit, spot)
			return TRUE
	return FALSE

/// The closest good meal H can see (a dish with an ate_meal mood), or null.
/proc/dwarf_ai_find_good_meal(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/best_dist = INFINITY
	for(var/obj/item/food/F in oview(NEEDS_AI_SIGHT, H))
		if(!dwarf_ai_usable(H, controller, F))
			continue
		if(!(F.mood_event_type in list(/datum/mood_event/ate_meal, /datum/mood_event/ate_meal/decent, /datum/mood_event/ate_meal/luxurious)))
			continue
		var/dist = get_dist(H, F)
		if(dist < best_dist)
			best_dist = dist
			. = F

#undef BB_NEED_WORK_AT
#undef NEEDS_AI_SIGHT
#undef DWARF_NEED_WORK_REST
