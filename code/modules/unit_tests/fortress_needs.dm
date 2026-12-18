/// Needs and focus: weights from facets, refresh to 400, focus words and
/// percentage against the wiki's table, the skill multiplier swinging up to
/// +-50%, and needs surviving a save.
/datum/unit_test/fortress_needs
	var/mob/living/carbon/human/dwarf

/datum/unit_test/fortress_needs/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/base = run_loc_floor_bottom_left
	var/list/saved_needs = fort.dwarf_needs
	fort.dwarf_needs = list()
	dwarf = allocate(/mob/living/carbon/human, base)
	dwarf.set_species(/datum/species/dwarf)
	dwarf.fortress_owner = "needstest"
	dwarf.nutrition = NUTRITION_LEVEL_FULL
	dwarf.hydration = HYDRATION_LEVEL_HYDRATED
	dwarf.staminaloss = 0
	dwarf.dizziness = 0
	dwarf.drowsyness = 0
	TEST_ASSERT_EQUAL(dwarf.need_weight(NEED_PRAY), NEED_WEIGHT_5, "praying has a fixed middle weight")
	TEST_ASSERT(dwarf.need_weight(NEED_SOCIAL) in list(NEED_WEIGHT_1, NEED_WEIGHT_2, NEED_WEIGHT_5, NEED_WEIGHT_10), "a facet-set need's weight is one of DF's tiers")
	TEST_ASSERT(personality_need(NEED_SOCIAL)?.facet == FACET_GREGARIOUSNESS, "social need reads gregariousness")

	// A fresh dwarf is neutral and has every need satisfied.
	TEST_ASSERT_EQUAL(fort.get_need(dwarf, NEED_PRAY), NEED_VALUE_MAX, "a new need starts at 400")
	TEST_ASSERT_EQUAL(fort.need_focus(dwarf), FOCUS_NEUTRAL, "a dwarf with nothing unmet is neutral")
	TEST_ASSERT_EQUAL(fort.focus_skill_multiplier(dwarf), 1, "neutral focus does not change the skill")

	// One need falling below zero makes the ratio met over unmet.
	fort.set_need(dwarf, NEED_PRAY, -400)
	TEST_ASSERT_EQUAL(fort.need_focus(dwarf), FOCUS_VERY_FOCUSED, "a small unmet value against the rest is Very focused")
	TEST_ASSERT(fort.focus_skill_multiplier(dwarf) > 1 && fort.focus_skill_multiplier(dwarf) <= 1 + FOCUS_SKILL_SWING, "high focus boosts skill by up to 50%")

	// Push every need to the floor: badly distracted, -50% skill.
	for(var/id in personality_needs())
		fort.set_need(dwarf, id, NEED_DISTRACTED_THRESHOLD)
	TEST_ASSERT_EQUAL(fort.need_focus(dwarf), 0, "all needs there can get is zero focus")
	TEST_ASSERT_EQUAL(fort.focus_skill_multiplier(dwarf), 1 - FOCUS_SKILL_SWING, "badly distracted halves the effective skill")
	dwarf.set_experience(/datum/skill/tailoring, SKILL_EXP_LIST[SKILL_LEVEL_LEGEND], TRUE)
	TEST_ASSERT_EQUAL(dwarf.get_effective_skill_level(/datum/skill/tailoring), SKILL_LEVEL_LEGEND * (1 - FOCUS_SKILL_SWING), "focus reaches the effective skill level")

	// Satisfying a need refreshes it to 400, whatever it was.
	fort.satisfy_need(dwarf, NEED_PRAY)
	TEST_ASSERT_EQUAL(fort.get_need(dwarf, NEED_PRAY), NEED_VALUE_MAX, "satisfying refreshes the need to 400")

	// DF's focus words follow the table.
	TEST_ASSERT_EQUAL(focus_words(150), "very focused", "150% is very focused")
	TEST_ASSERT_EQUAL(focus_words(139), "quite focused", "139 is quite focused")
	TEST_ASSERT_EQUAL(focus_words(119), "focused", "119 is focused")
	TEST_ASSERT_EQUAL(focus_words(100), "untroubled", "100 is untroubled")
	TEST_ASSERT_EQUAL(focus_words(99), "distracted", "99 is distracted")
	TEST_ASSERT_EQUAL(focus_words(60), "badly distracted", "60 is badly distracted")

	// Need values read by the wiki's fulfillment descriptors.
	TEST_ASSERT_EQUAL(need_value_word(400), "Unfettered", "400 is Unfettered")
	TEST_ASSERT_EQUAL(need_value_word(250), "Level-headed", "250 is Level-headed")
	TEST_ASSERT_EQUAL(need_value_word(150), "Untroubled", "150 is Untroubled")
	TEST_ASSERT_EQUAL(need_value_word(0), "Not distracted", "0 is Not distracted")
	TEST_ASSERT_EQUAL(need_value_word(-500), "Not distracted", "-500 is still Not distracted (down to -999)")
	TEST_ASSERT_EQUAL(need_value_word(-5000), "Unfocused", "-5000 is Unfocused")
	TEST_ASSERT_EQUAL(need_value_word(-50000), "Distracted", "-50000 is Distracted")
	TEST_ASSERT_EQUAL(need_value_word(-200000), "Badly distracted", "-200000 is Badly distracted")

	// Focus changes the quality roll: a distracted crafter rolls lower.
	for(var/id in personality_needs())
		fort.set_need(dwarf, id, NEED_VALUE_MAX)
	rand_seed(1234)
	var/focused_sum = 0
	for(var/i in 1 to 200)
		focused_sum += quality_points_for(dwarf, /datum/skill/tailoring, null)
	for(var/id in personality_needs())
		fort.set_need(dwarf, id, NEED_DISTRACTED_THRESHOLD)
	rand_seed(1234)
	var/distracted_sum = 0
	for(var/i in 1 to 200)
		distracted_sum += quality_points_for(dwarf, /datum/skill/tailoring, null)
	TEST_ASSERT(focused_sum > distracted_sum, "focus changes the quality roll")

	// A high-priority need is chosen before a low-priority one, and the urgent
	// pass ignores low-priority needs entirely.
	for(var/id in personality_needs())
		fort.set_need(dwarf, id, NEED_VALUE_MAX)
	fort.set_need(dwarf, NEED_SOCIAL, NEED_DISTRACTED_THRESHOLD)
	TEST_ASSERT_EQUAL(fort.urgent_need(dwarf), null, "no high-priority need is urgent yet")
	fort.set_need(dwarf, NEED_PRAY, 0)
	TEST_ASSERT_EQUAL(fort.urgent_need(dwarf)?.id, NEED_PRAY, "the praying need is the urgent one")

	// A heavier weight drains faster.
	var/list/needs_before = fort.dwarf_needs.Copy()
	fort.dwarf_needs = list()
	dwarf.fortress_owner = "needstest_drain"
	fort.set_need(dwarf, NEED_PRAY, NEED_VALUE_MAX)
	fort.check_needs()
	var/drained = NEED_VALUE_MAX - fort.get_need(dwarf, NEED_PRAY)
	TEST_ASSERT(drained > 0, "an unmet need drifts down with time")

	// The status tab lists focus and the needs.
	var/list/status = dwarf.get_status_tab_items()
	TEST_ASSERT(findtext(status.Join("\n"), "Focus:"), "the status tab shows focus")
	TEST_ASSERT(findtext(status.Join("\n"), "communing with a deity"), "the status tab lists a need")

	// Needs survive a fortress save record.
	var/list/record = list()
	fort.needs_save_record(record)
	var/saved_value = fort.get_need(dwarf, NEED_PRAY)
	fort.dwarf_needs = list()
	fort.needs_load_record(json_decode(json_encode(record)))
	TEST_ASSERT(abs(fort.get_need(dwarf, NEED_PRAY) - saved_value) < 0.01, "a need value survives a save")
	fort.dwarf_needs = needs_before
	fort.dwarf_needs = saved_needs
