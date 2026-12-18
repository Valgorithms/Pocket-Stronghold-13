// Skill rust, after Dwarf Fortress's SKILL_RATE token.
//
// Every skill keeps an unused counter, a rust counter, a demotion counter and
// up to six rust layers. Once per fortress day (a 336th of a DF year, scaled
// to CARAVAN_YEAR_MINUTES) each skill's unused counter goes up by one. At
// SKILL_RUST_UNUSED_CAP it resets and the rust counter goes up; at
// SKILL_RUST_RUST_CAP the rust counter resets, a rust layer is added and the
// demotion counter goes up; at SKILL_RUST_DEMOTION_CAP the demotion counter
// resets and the skill loses one level for good. Using a skill resets its
// unused counter and wears off its rust (adjust_experience in mob/skills.dm).
//
// Rusty (half the level in layers) and very rusty (three quarters, for level
// 4 and up) are shown on the skill list; level loss is not announced, as in
// Dwarf Fortress.

#define SKILL_RUST_DAY_MINUTES (CARAVAN_YEAR_MINUTES / (SKILL_RUST_DAYS_PER_YEAR * 1.0))

/datum/fortress_state
	/// The last fortress day whose rust pass ran.
	var/skill_rust_day = 0

/// The current fortress day count, from 0.
/datum/fortress_state/proc/skill_rust_day_now()
	return floor(caravan_minutes / SKILL_RUST_DAY_MINUTES)

/// Advances every active living dwarf's skills by count days of disuse.
/// Offline parked dwarves (FORTRESS_ASLEEP_TRAIT) are skipped, matching cave adaptation.
/datum/fortress_state/proc/advance_skill_rust(count = 1)
	count = max(round(count), 0)
	for(var/i in 1 to count)
		for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
			if(QDELETED(H) || H.stat == DEAD || HAS_TRAIT_FROM(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT))
				continue
			for(var/skill_type in H.known_skills)
				var/datum/skill/S = H.known_skills[skill_type]
				S?.decay_one_day()

/// Every half minute (SSfortress): one rust pass for each fortress day that has passed.
/datum/fortress_state/proc/check_skill_rust()
	var/day = skill_rust_day_now()
	if(day <= skill_rust_day)
		return
	var/missed = day - skill_rust_day
	skill_rust_day = day
	advance_skill_rust(missed)

/datum/fortress_state/proc/skill_rust_save_record(list/record)
	record["skill_rust_day"] = skill_rust_day
	return record

/datum/fortress_state/proc/skill_rust_load_record(list/record)
	if(isnum(record["skill_rust_day"]))
		skill_rust_day = record["skill_rust_day"]
	else
		skill_rust_day = skill_rust_day_now()

#undef SKILL_RUST_DAY_MINUTES
