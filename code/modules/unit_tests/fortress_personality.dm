/// Dwarf Fortress personality facets (0-100, 7 levels, 50 tokens) and values
/// (-50..+50, 7 levels, 33 tokens): bounds, level tables, species biases,
/// facet-value conflicts, and deterministic ckey-seeded generation across saves.
/datum/unit_test/fortress_personality/Run()
	var/list/facets = personality_facet_registry()
	var/list/values = personality_value_registry()
	TEST_ASSERT_EQUAL(length(facets), PERSONALITY_FACET_COUNT, "All 50 DF personality facets should be registered")
	TEST_ASSERT_EQUAL(length(values), PERSONALITY_VALUE_COUNT, "All 33 DF personality values should be registered")
	TEST_ASSERT(FACET_PERSEVERANCE in facets, "PERSEVERANCE should exist as a facet")
	TEST_ASSERT(VALUE_PERSEVERANCE in values, "PERSEVERANCE should also exist separately as a value")

	// Facet 7-level table and Neutral (40-60) no-report rule.
	TEST_ASSERT_EQUAL(personality_facet_level(0), FACET_LEVEL_LOWEST, "0 is Lowest")
	TEST_ASSERT_EQUAL(personality_facet_level(9), FACET_LEVEL_LOWEST, "9 is Lowest")
	TEST_ASSERT_EQUAL(personality_facet_level(10), FACET_LEVEL_VERY_LOW, "10 is Very Low")
	TEST_ASSERT_EQUAL(personality_facet_level(24), FACET_LEVEL_VERY_LOW, "24 is Very Low")
	TEST_ASSERT_EQUAL(personality_facet_level(25), FACET_LEVEL_LOW, "25 is Low")
	TEST_ASSERT_EQUAL(personality_facet_level(39), FACET_LEVEL_LOW, "39 is Low")
	TEST_ASSERT_EQUAL(personality_facet_level(40), FACET_LEVEL_NEUTRAL, "40 is Neutral")
	TEST_ASSERT_EQUAL(personality_facet_level(50), FACET_LEVEL_NEUTRAL, "50 is Neutral")
	TEST_ASSERT_EQUAL(personality_facet_level(60), FACET_LEVEL_NEUTRAL, "60 is Neutral")
	TEST_ASSERT_EQUAL(personality_facet_level(61), FACET_LEVEL_HIGH, "61 is High")
	TEST_ASSERT_EQUAL(personality_facet_level(75), FACET_LEVEL_HIGH, "75 is High")
	TEST_ASSERT_EQUAL(personality_facet_level(76), FACET_LEVEL_VERY_HIGH, "76 is Very High")
	TEST_ASSERT_EQUAL(personality_facet_level(90), FACET_LEVEL_VERY_HIGH, "90 is Very High")
	TEST_ASSERT_EQUAL(personality_facet_level(91), FACET_LEVEL_HIGHEST, "91 is Highest")
	TEST_ASSERT_EQUAL(personality_facet_level(100), FACET_LEVEL_HIGHEST, "100 is Highest")

	TEST_ASSERT(isnull(personality_facet_report(FACET_GREED, 40)), "40-60 Neutral gives no facet report (40)")
	TEST_ASSERT(isnull(personality_facet_report(FACET_GREED, 50)), "40-60 Neutral gives no facet report (50)")
	TEST_ASSERT(isnull(personality_facet_report(FACET_GREED, 60)), "40-60 Neutral gives no facet report (60)")
	TEST_ASSERT(istext(personality_facet_report(FACET_GREED, 95)), "Highest greed gives a report")
	TEST_ASSERT(istext(personality_facet_report(FACET_GREED, 5)), "Lowest greed gives a report")

	// Value 7-level table and Neutral (-10..+10) no-report rule.
	TEST_ASSERT_EQUAL(personality_value_level(-50), VALUE_LEVEL_ABHORRENCE, "-50 is Abhorrence")
	TEST_ASSERT_EQUAL(personality_value_level(-41), VALUE_LEVEL_ABHORRENCE, "-41 is Abhorrence")
	TEST_ASSERT_EQUAL(personality_value_level(-40), VALUE_LEVEL_VERY_NEGATIVE, "-40 is Very negative")
	TEST_ASSERT_EQUAL(personality_value_level(-26), VALUE_LEVEL_VERY_NEGATIVE, "-26 is Very negative")
	TEST_ASSERT_EQUAL(personality_value_level(-25), VALUE_LEVEL_NEGATIVE, "-25 is Negative")
	TEST_ASSERT_EQUAL(personality_value_level(-11), VALUE_LEVEL_NEGATIVE, "-11 is Negative")
	TEST_ASSERT_EQUAL(personality_value_level(-10), VALUE_LEVEL_NEUTRAL, "-10 is Neutral")
	TEST_ASSERT_EQUAL(personality_value_level(0), VALUE_LEVEL_NEUTRAL, "0 is Neutral")
	TEST_ASSERT_EQUAL(personality_value_level(10), VALUE_LEVEL_NEUTRAL, "+10 is Neutral")
	TEST_ASSERT_EQUAL(personality_value_level(11), VALUE_LEVEL_POSITIVE, "+11 is Positive")
	TEST_ASSERT_EQUAL(personality_value_level(25), VALUE_LEVEL_POSITIVE, "+25 is Positive")
	TEST_ASSERT_EQUAL(personality_value_level(26), VALUE_LEVEL_VERY_POSITIVE, "+26 is Very positive")
	TEST_ASSERT_EQUAL(personality_value_level(40), VALUE_LEVEL_VERY_POSITIVE, "+40 is Very positive")
	TEST_ASSERT_EQUAL(personality_value_level(41), VALUE_LEVEL_ABSOLUTISM, "+41 is Absolutism")
	TEST_ASSERT_EQUAL(personality_value_level(50), VALUE_LEVEL_ABSOLUTISM, "+50 is Absolutism")

	TEST_ASSERT(isnull(personality_value_report(VALUE_ROMANCE, -10)), "-10..+10 Neutral gives no value report (-10)")
	TEST_ASSERT(isnull(personality_value_report(VALUE_ROMANCE, 0)), "-10..+10 Neutral gives no value report (0)")
	TEST_ASSERT(isnull(personality_value_report(VALUE_ROMANCE, 10)), "-10..+10 Neutral gives no value report (+10)")
	TEST_ASSERT(istext(personality_value_report(VALUE_ROMANCE, 45)), "Absolutism romance gives a report")
	TEST_ASSERT(istext(personality_value_report(VALUE_ROMANCE, -45)), "Abhorrence romance gives a report")

	// Species datum biases: dwarf GREED median 55, goblin ALTRUISM median 25 cap 50, human defaults 0/50/100.
	var/datum/personality_facet/dwarf_greed = species_personality_facet(/datum/species/dwarf, FACET_GREED)
	TEST_ASSERT_EQUAL(dwarf_greed.min_value, PERSONALITY_FACET_MIN, "Dwarf greed min is 0")
	TEST_ASSERT_EQUAL(dwarf_greed.median_value, DWARF_GREED_MEDIAN, "Dwarf greed median is 55")
	TEST_ASSERT_EQUAL(dwarf_greed.max_value, PERSONALITY_FACET_MAX, "Dwarf greed max is 100")

	var/datum/personality_facet/goblin_altruism = species_personality_facet(/datum/species/goblin, FACET_ALTRUISM)
	TEST_ASSERT_EQUAL(goblin_altruism.min_value, PERSONALITY_FACET_MIN, "Goblin altruism min is 0")
	TEST_ASSERT_EQUAL(goblin_altruism.median_value, GOBLIN_ALTRUISM_MEDIAN, "Goblin altruism median is 25")
	TEST_ASSERT_EQUAL(goblin_altruism.max_value, GOBLIN_ALTRUISM_MAX, "Goblin altruism cap is 50")

	var/datum/personality_facet/human_greed = species_personality_facet(/datum/species/human, FACET_GREED)
	TEST_ASSERT_EQUAL(human_greed.median_value, PERSONALITY_FACET_MEDIAN, "Human greed median defaults to 50")

	// Bounds and statistical bias verification across 80 deterministic keys.
	var/dwarf_greed_sum = 0
	var/human_greed_sum = 0
	var/goblin_altruism_sum = 0
	var/human_altruism_sum = 0
	var/dwarf_craft_sum = 0
	var/human_craft_sum = 0
	var/goblin_fairness_sum = 0
	var/human_fairness_sum = 0
	for(var/i in 1 to 80)
		var/key = "personality-sample-[i]"
		var/datum/personality_profile/d_prof = generate_personality(key, /datum/species/dwarf)
		var/datum/personality_profile/g_prof = generate_personality(key, /datum/species/goblin)
		var/datum/personality_profile/h_prof = generate_personality(key, /datum/species/human)
		TEST_ASSERT_EQUAL(length(d_prof.facets), PERSONALITY_FACET_COUNT, "Generated profile has all 50 facets")
		TEST_ASSERT_EQUAL(length(d_prof.values), PERSONALITY_VALUE_COUNT, "Generated profile has all 33 values")
		for(var/token in d_prof.facets)
			var/fval = d_prof.facets[token]
			TEST_ASSERT(fval >= PERSONALITY_FACET_MIN && fval <= PERSONALITY_FACET_MAX, "Facet [token] stays in 0-100")
		for(var/token in d_prof.values)
			var/vval = d_prof.values[token]
			TEST_ASSERT(vval >= PERSONALITY_VALUE_MIN && vval <= PERSONALITY_VALUE_MAX, "Value [token] stays in -50..+50")
		var/g_alt = g_prof.get_facet(FACET_ALTRUISM)
		TEST_ASSERT(g_alt >= PERSONALITY_FACET_MIN && g_alt <= GOBLIN_ALTRUISM_MAX, "Goblin altruism never exceeds cap of 50")
		dwarf_greed_sum += d_prof.get_facet(FACET_GREED)
		human_greed_sum += h_prof.get_facet(FACET_GREED)
		goblin_altruism_sum += g_alt
		human_altruism_sum += h_prof.get_facet(FACET_ALTRUISM)
		dwarf_craft_sum += d_prof.get_value(VALUE_CRAFTSMANSHIP)
		human_craft_sum += h_prof.get_value(VALUE_CRAFTSMANSHIP)
		goblin_fairness_sum += g_prof.get_value(VALUE_FAIRNESS)
		human_fairness_sum += h_prof.get_value(VALUE_FAIRNESS)

	TEST_ASSERT(dwarf_greed_sum > human_greed_sum, "Dwarves average higher greed than humans")
	TEST_ASSERT(goblin_altruism_sum < human_altruism_sum, "Goblins average lower altruism than humans")
	TEST_ASSERT(dwarf_craft_sum > human_craft_sum, "Dwarves value craftsmanship more than humans")
	TEST_ASSERT(goblin_fairness_sum < human_fairness_sum, "Goblins value fairness less than humans")

	// Facet-value conflicts (separate models that clash as documented on the DF wiki).
	var/datum/personality_profile/conflict_prof = generate_personality("conflict-test", /datum/species/dwarf)
	for(var/token in conflict_prof.facets)
		conflict_prof.facets[token] = PERSONALITY_FACET_MEDIAN
	for(var/token in conflict_prof.values)
		conflict_prof.values[token] = PERSONALITY_VALUE_MEDIAN
	TEST_ASSERT_EQUAL(length(conflict_prof.get_conflicts()), 0, "All-neutral profile has no conflicts")

	// Opposite-polarity conflict: low LOVE_PROPENSITY + high ROMANCE.
	conflict_prof.facets[FACET_LOVE_PROPENSITY] = 5
	conflict_prof.values[VALUE_ROMANCE] = 45
	TEST_ASSERT(conflict_prof.has_conflict(FACET_LOVE_PROPENSITY, VALUE_ROMANCE), "Low LOVE_PROPENSITY conflicts with high ROMANCE")

	conflict_prof.facets[FACET_LOVE_PROPENSITY] = 85
	TEST_ASSERT(!conflict_prof.has_conflict(FACET_LOVE_PROPENSITY, VALUE_ROMANCE), "High LOVE_PROPENSITY aligns with high ROMANCE")

	// Same-polarity conflict: high IMMODERATION + high SELF_CONTROL.
	conflict_prof.facets[FACET_IMMODERATION] = 85
	conflict_prof.values[VALUE_SELF_CONTROL] = 35
	TEST_ASSERT(conflict_prof.has_conflict(FACET_IMMODERATION, VALUE_SELF_CONTROL), "High IMMODERATION conflicts with high SELF_CONTROL")

	// Multi-conflict facet: DUTIFULNESS clashes with positive INDEPENDENCE when high, and with positive LAW when low.
	conflict_prof.facets[FACET_DUTIFULNESS] = 85
	conflict_prof.values[VALUE_INDEPENDENCE] = 35
	conflict_prof.values[VALUE_LAW] = 35
	TEST_ASSERT(conflict_prof.has_conflict(FACET_DUTIFULNESS, VALUE_INDEPENDENCE), "High DUTIFULNESS conflicts with positive INDEPENDENCE")
	TEST_ASSERT(!conflict_prof.has_conflict(FACET_DUTIFULNESS, VALUE_LAW), "High DUTIFULNESS aligns with positive LAW")
	TEST_ASSERT_EQUAL(length(conflict_prof.get_conflicts()), 2, "get_conflicts lists every active facet-value conflict")

	// Grudge mismatch helper (>60 vs <40 on grudge-forming facets only).
	var/datum/personality_profile/other_prof = generate_personality("grudge-other", /datum/species/dwarf)
	conflict_prof.facets[FACET_VIOLENT] = 80
	other_prof.facets[FACET_VIOLENT] = 20
	TEST_ASSERT(conflict_prof.has_grudge_mismatch(other_prof, FACET_VIOLENT), "Grudge-forming VIOLENT >60 vs <40 clashes")
	conflict_prof.facets[FACET_GREED] = 95
	other_prof.facets[FACET_GREED] = 5
	TEST_ASSERT(!conflict_prof.has_grudge_mismatch(other_prof, FACET_GREED), "Non-grudge facet GREED does not form grudges")

	// summary_traits() ranks non-neutral facets by distance from the species median, not hard-coded 50.
	var/datum/personality_profile/rank_prof = generate_personality("rank-test", /datum/species/dwarf)
	for(var/token in rank_prof.facets)
		rank_prof.facets[token] = PERSONALITY_FACET_MEDIAN
	rank_prof.facets[FACET_GREED] = 65 // +10 from dwarf median 55 (would be +15 from 50)
	rank_prof.facets[FACET_BRAVERY] = 63 // +13 from median 50
	var/list/ranked = rank_prof.summary_traits(2)
	TEST_ASSERT_EQUAL(length(ranked), 2, "summary_traits returns up to limit non-neutral traits")
	TEST_ASSERT_EQUAL(ranked[1], "fearless", "summary_traits ranks by distance from species median")
	TEST_ASSERT_EQUAL(ranked[2], "greedy", "species-biased greed sits behind a further-from-median trait")

	// Deterministic generation from the same key (twice, and across fortress save/load).
	var/datum/personality_profile/first = generate_personality("uristmcbeard", /datum/species/dwarf)
	var/datum/personality_profile/second = generate_personality("uristmcbeard", /datum/species/dwarf)
	for(var/token in first.facets)
		TEST_ASSERT_EQUAL(first.facets[token], second.facets[token], "Same key generates identical facet [token] twice")
	for(var/token in first.values)
		TEST_ASSERT_EQUAL(first.values[token], second.values[token], "Same key generates identical value [token] twice")

	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human/species/dwarf)
	dwarf.real_name = "Urist Personality"
	dwarf.fortress_owner = "uristmcbeard"
	var/datum/personality_profile/before_save = dwarf.ensure_personality()
	TEST_ASSERT_EQUAL(dwarf.get_personality_facet(FACET_GREED), first.get_facet(FACET_GREED), "Dwarf mob facets match ckey seed")
	TEST_ASSERT_EQUAL(dwarf.get_personality_facet_level(FACET_GREED), first.get_facet_level(FACET_GREED), "Dwarf mob facet level helper matches")
	TEST_ASSERT_EQUAL(dwarf.get_personality_value(VALUE_CRAFTSMANSHIP), first.get_value(VALUE_CRAFTSMANSHIP), "Dwarf mob value helper matches")

	var/list/record = json_decode(json_encode(SSworld_save.save_dwarf(dwarf)))
	qdel(dwarf)
	var/mob/living/carbon/human/reloaded = SSworld_save.load_dwarf(record)
	TEST_ASSERT(reloaded, "Saved dwarf reloads cleanly")
	allocated += reloaded
	var/datum/personality_profile/after_save = reloaded.ensure_personality()
	for(var/token in before_save.facets)
		TEST_ASSERT_EQUAL(before_save.facets[token], after_save.facets[token], "Facet [token] survives fortress save")
	for(var/token in before_save.values)
		TEST_ASSERT_EQUAL(before_save.values[token], after_save.values[token], "Value [token] survives fortress save")

	// Claiming an unclaimed dwarf keeps its personality and crafting preferences stable, including across saves.
	var/mob/living/carbon/human/unclaimed = allocate(/mob/living/carbon/human/species/dwarf)
	unclaimed.real_name = "Urist Unclaimed"
	var/datum/personality_profile/pre_claim = unclaimed.ensure_personality()
	var/list/pre_prefs = unclaimed.ensure_dwarf_preferences()
	var/list/pre_items = pre_prefs[1]
	var/list/pre_mats = pre_prefs[2]
	var/stable_uid = unclaimed.fortress_uid
	TEST_ASSERT(istext(stable_uid), "Unclaimed dwarf receives a stable fortress_uid")
	unclaimed.fortress_owner = "lateclaimer"
	TEST_ASSERT_EQUAL(fortress_member_key(unclaimed), "lateclaimer", "fortress_member_key still reflects ownership")
	TEST_ASSERT_EQUAL(fortress_identity_key(unclaimed), stable_uid, "fortress_identity_key stays stable after claim")
	var/datum/personality_profile/post_claim = unclaimed.ensure_personality()
	for(var/token in pre_claim.facets)
		TEST_ASSERT_EQUAL(pre_claim.facets[token], post_claim.facets[token], "Facet [token] stays unchanged when claimed")
	for(var/token in pre_claim.values)
		TEST_ASSERT_EQUAL(pre_claim.values[token], post_claim.values[token], "Value [token] stays unchanged when claimed")
	var/list/claimed_record = json_decode(json_encode(SSworld_save.save_dwarf(unclaimed)))
	TEST_ASSERT_EQUAL(claimed_record["uid"], stable_uid, "save_dwarf saves uid even for owned dwarves")
	qdel(unclaimed)
	var/mob/living/carbon/human/claimed_back = SSworld_save.load_dwarf(claimed_record)
	TEST_ASSERT(claimed_back, "Claimed dwarf reloads cleanly")
	allocated += claimed_back
	var/datum/personality_profile/claimed_reloaded = claimed_back.ensure_personality()
	for(var/token in pre_claim.facets)
		TEST_ASSERT_EQUAL(pre_claim.facets[token], claimed_reloaded.facets[token], "Claimed dwarf facet [token] survives save")
	var/list/reloaded_prefs = claimed_back.ensure_dwarf_preferences()
	var/list/reloaded_items = reloaded_prefs[1]
	var/list/reloaded_mats = reloaded_prefs[2]
	TEST_ASSERT_EQUAL(reloaded_items[1], pre_items[1], "Claimed dwarf item preference survives claim and save")
	for(var/i in 1 to length(pre_mats))
		TEST_ASSERT_EQUAL(reloaded_mats[i], pre_mats[i], "Claimed dwarf material preference survives claim and save")
