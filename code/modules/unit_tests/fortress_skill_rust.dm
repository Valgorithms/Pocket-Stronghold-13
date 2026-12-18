/// Skill rust: counters advance once per fortress day, a layer takes 16 rust
/// ticks, a demotion takes 16 layers and leaves the skill one point below the
/// old level's threshold, and using a skill wears rust off as Dwarf Fortress's
/// SKILL_RATE does.
/datum/unit_test/skill_rust/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/saved_day = fort.skill_rust_day
	var/saved_minutes = fort.caravan_minutes
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, base)
	dwarf.set_species(/datum/species/dwarf)
	dwarf.set_experience(/datum/skill/mining, SKILL_EXP_COMPETENT, TRUE)
	var/datum/skill/mining = dwarf.get_skill(/datum/skill/mining)
	TEST_ASSERT_EQUAL(mining.level, SKILL_LEVEL_COMPETENT, "a skill at its threshold is that level")

	fort.advance_skill_rust(SKILL_RUST_UNUSED_CAP)
	TEST_ASSERT_EQUAL(mining.unused_counter, 0, "the unused counter resets at its cap")
	TEST_ASSERT_EQUAL(mining.rust_counter, 1, "filling the unused counter advances the rust counter")

	mining.unused_counter = 0
	mining.rust_counter = SKILL_RUST_RUST_CAP - 1
	fort.advance_skill_rust(SKILL_RUST_UNUSED_CAP)
	TEST_ASSERT_EQUAL(mining.rust_layers, 1, "a full rust counter adds a rust layer")
	TEST_ASSERT_EQUAL(mining.demotion_counter, 1, "a rust layer advances the demotion counter")

	mining.rust_layers = 2
	TEST_ASSERT_EQUAL(mining.rust_label(), "rusty", "level 4 with two rust layers is rusty")
	mining.rust_layers = 3
	TEST_ASSERT_EQUAL(mining.rust_label(), "very rusty", "level 4 with three rust layers is very rusty")

	mining.rust_layers = 0
	mining.unused_counter = 0
	mining.rust_counter = SKILL_RUST_RUST_CAP - 1
	mining.demotion_counter = SKILL_RUST_DEMOTION_CAP - 1
	fort.advance_skill_rust(SKILL_RUST_UNUSED_CAP)
	TEST_ASSERT_EQUAL(mining.level, SKILL_LEVEL_ADEQUATE, "a full demotion counter loses one skill level")
	TEST_ASSERT_EQUAL(mining.experience, SKILL_EXP_LIST[SKILL_LEVEL_COMPETENT] - 1, "the lost level sits one point below the old threshold")
	TEST_ASSERT_EQUAL(mining.demotion_counter, 0, "the demotion counter resets")
	TEST_ASSERT_EQUAL(mining.rust_counter, 0, "the rust counter resets")

	// Demotion stops at the skill floor.
	dwarf.set_experience(/datum/skill/mining, 50, TRUE)
	mining.unused_counter = 0
	mining.rust_counter = SKILL_RUST_RUST_CAP - 1
	mining.demotion_counter = SKILL_RUST_DEMOTION_CAP - 1
	fort.advance_skill_rust(SKILL_RUST_UNUSED_CAP)
	TEST_ASSERT_EQUAL(mining.level, SKILL_LEVEL_NONE, "demotion cannot go below the lowest skill level")
	TEST_ASSERT_EQUAL(mining.experience, 0, "the floor skill loses its experience")

	// Rust layers cap at six, while demotions keep coming.
	dwarf.set_experience(/datum/skill/mining, SKILL_EXP_COMPETENT, TRUE)
	for(var/i in 1 to 10)
		mining.unused_counter = 0
		mining.rust_counter = SKILL_RUST_RUST_CAP - 1
		mining.demotion_counter = 0
		fort.advance_skill_rust(SKILL_RUST_UNUSED_CAP)
	TEST_ASSERT_EQUAL(mining.rust_layers, SKILL_RUST_MAX_LAYERS, "rust layers stop at six")

	// Using a skill: the wiki's worked example (6 layers, 30 experience).
	dwarf.set_experience(/datum/skill/mining, 100, TRUE)
	mining.unused_counter = 4
	mining.rust_counter = 5
	mining.demotion_counter = 5
	mining.rust_layers = 6
	dwarf.adjust_experience(/datum/skill/mining, 30, TRUE)
	TEST_ASSERT_EQUAL(mining.experience, 114, "six rust layers cost 16 of 30 experience")
	TEST_ASSERT_EQUAL(mining.rust_layers, 4, "two rust layers wear off from 30 experience")
	TEST_ASSERT_EQUAL(mining.unused_counter, 0, "using the skill resets the unused counter")
	TEST_ASSERT_EQUAL(mining.rust_counter, 4, "using the skill decrements the rust counter")
	TEST_ASSERT_EQUAL(mining.demotion_counter, 4, "using the skill decrements the demotion counter")

	// One layer is worked away without losing experience.
	dwarf.set_experience(/datum/skill/mining, 100, TRUE)
	mining.unused_counter = 0
	mining.rust_layers = 1
	dwarf.adjust_experience(/datum/skill/mining, 30, TRUE)
	TEST_ASSERT_EQUAL(mining.experience, 130, "one rust layer is worked away without losing experience")
	TEST_ASSERT_EQUAL(mining.rust_layers, 0, "the single rust layer is gone")

	// The daily timer: one pass per fortress day, and not twice on the same day.
	dwarf.set_experience(/datum/skill/mining, SKILL_EXP_COMPETENT, TRUE)
	mining.unused_counter = 0
	mining.rust_counter = 0
	mining.rust_layers = 0
	mining.demotion_counter = 0
	fort.skill_rust_day = 0
	fort.caravan_minutes = 0
	TEST_ASSERT_EQUAL(fort.skill_rust_day_now(), 0, "a new fortress starts on day 0")
	fort.caravan_minutes = CARAVAN_YEAR_MINUTES / (SKILL_RUST_DAYS_PER_YEAR * 1.0)
	fort.check_skill_rust()
	TEST_ASSERT_EQUAL(mining.unused_counter, 1, "one fortress day advances the unused counter")
	var/day = fort.skill_rust_day
	fort.check_skill_rust()
	TEST_ASSERT_EQUAL(mining.unused_counter, 1, "the same day does not advance the counter again")
	TEST_ASSERT_EQUAL(fort.skill_rust_day, day, "the rust pass remembers its day")

	// Offline parked dwarves (FORTRESS_ASLEEP_TRAIT) are skipped, matching cave adaptation.
	ADD_TRAIT(dwarf, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	fort.advance_skill_rust(SKILL_RUST_UNUSED_CAP)
	TEST_ASSERT_EQUAL(mining.unused_counter, 1, "an offline parked dwarf does not accumulate skill rust")
	REMOVE_TRAIT(dwarf, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)

	fort.skill_rust_day = saved_day
	fort.caravan_minutes = saved_minutes

/// Skill rust state survives the fortress save, and old saves with numeric skill values load.
/datum/unit_test/skill_rust_save/Run()
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human/species/dwarf)
	dwarf.real_name = "Urist Rustsave"
	dwarf.fortress_owner = "rustowner"
	dwarf.set_experience(/datum/skill/mining, 900, TRUE)
	var/datum/skill/mining = dwarf.get_skill(/datum/skill/mining)
	mining.rust_layers = 3
	mining.unused_counter = 2
	mining.rust_counter = 5
	mining.demotion_counter = 7
	var/list/record = json_decode(json_encode(SSworld_save.save_dwarf(dwarf)))
	qdel(dwarf)
	var/mob/living/carbon/human/back = SSworld_save.load_dwarf(record)
	TEST_ASSERT(back, "the dwarf is restored")
	allocated += back
	var/datum/skill/restored = back.get_skill(/datum/skill/mining)
	TEST_ASSERT_EQUAL(restored.experience, 900, "the skill experience is restored")
	TEST_ASSERT_EQUAL(restored.rust_layers, 3, "the rust layers are restored")
	TEST_ASSERT_EQUAL(restored.unused_counter, 2, "the unused counter is restored")
	TEST_ASSERT_EQUAL(restored.rust_counter, 5, "the rust counter is restored")
	TEST_ASSERT_EQUAL(restored.demotion_counter, 7, "the demotion counter is restored")

	var/list/old_record = record.Copy()
	old_record["skills"] = list("[/datum/skill/mining]" = 900)
	var/mob/living/carbon/human/old = SSworld_save.load_dwarf(old_record)
	TEST_ASSERT(old, "an old save loads")
	allocated += old
	var/datum/skill/old_mining = old.get_skill(/datum/skill/mining)
	TEST_ASSERT_EQUAL(old_mining.experience, 900, "an old numeric skill value still loads")
	TEST_ASSERT_EQUAL(old_mining.rust_layers, 0, "an old save starts unrusted")

/// Quality points: the grade brackets, the 1/3 masterwork cap, preferences (+10
/// each) and status penalties on effective skill and on the roll itself.
/datum/unit_test/item_quality/Run()
	TEST_ASSERT_EQUAL(quality_grade_from_points(0), 1, "0 points is base quality")
	TEST_ASSERT_EQUAL(quality_grade_from_points(21), 1, "21 points is still base quality")
	TEST_ASSERT_EQUAL(quality_grade_from_points(22), 2, "22 points is well-crafted")
	TEST_ASSERT_EQUAL(quality_grade_from_points(29), 2, "29 points is well-crafted")
	TEST_ASSERT_EQUAL(quality_grade_from_points(30), 3, "30 points is fine")
	TEST_ASSERT_EQUAL(quality_grade_from_points(34), 3, "34 points is fine")
	TEST_ASSERT_EQUAL(quality_grade_from_points(35), 4, "35 points is superior")
	TEST_ASSERT_EQUAL(quality_grade_from_points(44), 4, "44 points is superior")
	TEST_ASSERT_EQUAL(quality_grade_from_points(45), 5, "45 points is exceptional")
	TEST_ASSERT_EQUAL(quality_grade_from_points(54), 5, "54 points is exceptional")

	rand_seed(1337)
	var/list/seen = list()
	for(var/i in 1 to 200)
		var/grade = quality_grade_from_points(55)
		seen |= grade
		if(grade != 5 && grade != 6)
			return Fail("55+ points should only give exceptional or masterwork, got [grade]")
	TEST_ASSERT((5 in seen) && (6 in seen), "both exceptional and masterwork come up at 55+ points")

	rand_seed(4242)
	var/masterworks = 0
	var/trials = 3000
	for(var/i in 1 to trials)
		if(quality_grade_from_points(100) == 6)
			masterworks++
	TEST_ASSERT(masterworks > trials * 0.30 && masterworks < trials * 0.36, "masterwork is capped at one chance in three ([masterworks]/[trials])")

	// The same key gives the same preferences.
	var/list/first = dwarf_preferences_for("urist")
	var/list/second = dwarf_preferences_for("urist")
	var/list/first_items = first[1]
	var/list/first_materials = first[2]
	var/list/second_items = second[1]
	var/list/second_materials = second[2]
	TEST_ASSERT_EQUAL(length(first_items), 1, "a dwarf likes one item type")
	TEST_ASSERT_EQUAL(length(first_materials), 3, "a dwarf likes three materials")
	TEST_ASSERT_EQUAL(first_items[1], second_items[1], "the same key picks the same item")
	for(var/i in 1 to 3)
		TEST_ASSERT_EQUAL(first_materials[i], second_materials[i], "the same key picks the same materials")

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/crafter = allocate(/mob/living/carbon/human, base)
	crafter.set_species(/datum/species/dwarf)
	crafter.set_experience(/datum/skill/tailoring, SKILL_EXP_LEGEND, TRUE)
	crafter.nutrition = NUTRITION_LEVEL_FULL
	crafter.hydration = HYDRATION_LEVEL_HYDRATED
	crafter.staminaloss = 0
	crafter.dizziness = 0
	crafter.drowsyness = 0
	TEST_ASSERT_EQUAL(crafter.skill_status_multiplier(), 1, "a hale dwarf has no skill penalty")
	TEST_ASSERT_EQUAL(crafter.get_effective_skill_level(/datum/skill/tailoring), SKILL_LEVEL_LEGEND, "a hale dwarf works at their full level")
	crafter.hydration = HYDRATION_LEVEL_DEHYDRATED
	TEST_ASSERT_EQUAL(crafter.skill_status_multiplier(), 0.5, "dehydration halves skills")
	crafter.nutrition = NUTRITION_LEVEL_STARVING
	TEST_ASSERT_EQUAL(crafter.skill_status_multiplier(), 0.25, "starving and dehydrated compound")
	TEST_ASSERT_EQUAL(crafter.get_effective_skill_level(/datum/skill/tailoring), SKILL_LEVEL_LEGEND * 0.25, "status penalties lower the effective skill")
	crafter.nutrition = NUTRITION_LEVEL_FULL
	crafter.hydration = HYDRATION_LEVEL_HYDRATED
	ADD_TRAIT(crafter, TRAIT_BLIND, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT_EQUAL(crafter.skill_status_multiplier(), 0.25, "blindness leaves a quarter of the skill")
	REMOVE_TRAIT(crafter, TRAIT_BLIND, TRAIT_SOURCE_UNIT_TESTS)

	// Preferences add 10 points for a liked item and 10 for a liked material.
	var/obj/item/clothing/shoes/leather_boots/boots = allocate(/obj/item/clothing/shoes/leather_boots, base)
	boots.materials = /datum/material/leather
	crafter.dwarf_liked_items = list(/obj/item/clothing/shoes/leather_boots)
	crafter.dwarf_liked_materials = list(/datum/material/leather)
	TEST_ASSERT_EQUAL(dwarf_quality_preference_points(crafter, boots), 20, "a liked item of a liked material is two preferences")
	crafter.dwarf_liked_items = list(/obj/item/sword)
	TEST_ASSERT_EQUAL(dwarf_quality_preference_points(crafter, boots), 10, "only the material matches")
	crafter.dwarf_liked_items = list()
	crafter.dwarf_liked_materials = list(/datum/material/iron)
	TEST_ASSERT_EQUAL(dwarf_quality_preference_points(crafter, boots), 0, "unmatched item and material give nothing")
	TEST_ASSERT_EQUAL(get_material_name(/datum/material/cloth), "cloth", "base cloth material has a readable name")
	var/list/flat_mats = obj_material_types(list(/datum/material/iron, /datum/material/cloth))
	TEST_ASSERT((/datum/material/iron in flat_mats) && (/datum/material/cloth in flat_mats), "obj_material_types extracts paths from flat material lists")
	var/mob/living/simple_animal/nonhuman = allocate(/mob/living/simple_animal/hostile/troll, base)
	TEST_ASSERT_EQUAL(dwarf_quality_preference_points(nonhuman, boots), 0, "non-human living crafters safely get zero preference points")
	TEST_ASSERT(roll_item_quality(nonhuman, /datum/skill/tailoring, boots, 1) >= 1, "roll_item_quality works safely for non-human living mobs")

	// Preferences raise the roll: at level 1, 20 extra points is many grades.
	crafter.dwarf_liked_items = list(/obj/item/clothing/shoes/leather_boots)
	crafter.dwarf_liked_materials = list(/datum/material/leather)
	rand_seed(606)
	var/liked_total = 0
	for(var/i in 1 to 200)
		liked_total += quality_points_for(crafter, /datum/skill/tailoring, boots, 1)
	crafter.dwarf_liked_items = list()
	crafter.dwarf_liked_materials = list()
	rand_seed(606)
	var/plain_total = 0
	for(var/i in 1 to 200)
		plain_total += quality_points_for(crafter, /datum/skill/tailoring, boots, 1)
	TEST_ASSERT(liked_total > plain_total + 200 * 15, "liked items and materials add about 20 points to the roll")

	// A demoted, rusty crafter rolls worse than before rust took the level.
	crafter.set_experience(/datum/skill/carpentry, SKILL_EXP_LIST[SKILL_LEVEL_MASTER], TRUE)
	var/datum/skill/carpentry = crafter.get_skill(/datum/skill/carpentry)
	rand_seed(9001)
	var/before_sum = 0
	for(var/i in 1 to 200)
		before_sum += quality_points_for(crafter, /datum/skill/carpentry, null)
	carpentry.unused_counter = 0
	carpentry.rust_counter = SKILL_RUST_RUST_CAP - 1
	carpentry.demotion_counter = SKILL_RUST_DEMOTION_CAP - 1
	carpentry.rust_layers = 0
	GLOB.fortress.advance_skill_rust(SKILL_RUST_UNUSED_CAP)
	TEST_ASSERT_EQUAL(carpentry.level, SKILL_LEVEL_ACCOMPLISHED, "rust took a level off the master carpenter")
	rand_seed(9001)
	var/after_sum = 0
	for(var/i in 1 to 200)
		after_sum += quality_points_for(crafter, /datum/skill/carpentry, null)
	TEST_ASSERT(before_sum > after_sum, "a rusty, demoted crafter rolls lower quality")

	// A non-minigame workshop recipe uses the quality roll; a minigame keeps its grade.
	var/obj/structure/crafter/carpenter_table/table = allocate(/obj/structure/crafter/carpenter_table, locate(base.x + 1, base.y + 1, base.z))
	var/obj/item/reagent_containers/glass/plate/regular/plate = allocate(/obj/item/reagent_containers/glass/plate/regular, base)
	plate.materials = /datum/material/wood/pine/treated
	crafter.dwarf_liked_items = list()
	crafter.dwarf_liked_materials = list()
	var/datum/crafter_recipe/carpenter_recipe/regular_plate/recipe = new(null)
	crafter.set_experience(/datum/skill/carpentry, SKILL_EXP_LEGEND, TRUE)
	rand_seed(77)
	var/expected = roll_item_quality(crafter, /datum/skill/carpentry, plate)
	rand_seed(77)
	var/rolled = table.roll_craft_grade(crafter, recipe, plate, 1)
	TEST_ASSERT_EQUAL(rolled, max(1, expected - GLOB.fortress.stress_grade_penalty(crafter)), "a non-minigame recipe uses the quality roll")
	qdel(recipe)
	var/datum/crafter_recipe/carpenter_recipe/weapon_hilt/minigame_recipe = new(table)
	TEST_ASSERT_EQUAL(table.roll_craft_grade(crafter, minigame_recipe, plate, 5), max(1, 5 - GLOB.fortress.stress_grade_penalty(crafter)), "a minigame recipe keeps the minigame grade")
	qdel(minigame_recipe)
