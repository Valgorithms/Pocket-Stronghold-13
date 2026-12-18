GLOBAL_LIST_INIT(skill_types, subtypesof(/datum/skill))

/datum/skill
	var/name = "Skilling"
	var/title = "Skiller"
	var/desc = "Somebody forgot to set description of this skill."
	///Dictionary of modifier type - list of modifiers (indexed by level). 11 entries in each list for all 11 skill levels.
	var/modifiers = list(SKILL_SPEED_MODIFIER = list(1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1)) //Dictionary of modifier type - list of modifiers (indexed by level). 11 entries in each list for all 11 skill levels.
	///List associating different messages that appear on level up with different levels
	var/list/levelUpMessages = list()
	///Current skill level
	var/level = 1
	///Current skill experience
	var/experience = 0
	///Owner mob
	var/mob/owner
	///Whether it can be chosen in prefs. TRUE by default.
	var/obtainable_in_prefs = TRUE
	///Whether this skill counts in round-end report
	var/admin_spawned = FALSE
	///Days this skill has gone unused since it was last exercised (skill_rust.dm).
	var/unused_counter = 0
	///Rust counter; fills after SKILL_RUST_UNUSED_CAP unused days and then adds a rust layer (skill_rust.dm).
	var/rust_counter = 0
	///Demotion counter; fills after every rust layer and eventually loses a level (skill_rust.dm).
	var/demotion_counter = 0
	///How many rust layers the skill has, up to SKILL_RUST_MAX_LAYERS.
	var/rust_layers = 0

	// Adding these here since it has to be possible to have a skill that is affecting mutually exclusive things
	// etc. melee and ranged at the same time, which is not possible with skill/melee/... and skill/ranged/...
	//TODO: find a better way of doing it. Best case scenario would be an alist with each var being a define, probably

	var/exp_per_parry = 0
	var/exp_per_attack = 0
	var/weapon_parry_modifier = 0
	var/weapon_parry_level = 0
	var/hand_parry_modifier = 0
	var/hand_parry_level = 0
	var/projectile_parry_modifier = 0
	var/projectile_parry_level = 0
	var/exp_per_shot = 0
	var/exp_per_ranged_hit = 0

/datum/skill/proc/get_skill_modifier(modifier, level)
	return modifiers[modifier][level] //Levels range from 1 (None) to 11 (Legendary)
/**
 * new: sets up some lists.
 *
 *Can't happen in the datum's definition because these lists are not constant expressions
 */
/datum/skill/New(mob/new_owner)
	. = ..()
	owner = new_owner
	levelUpMessages = list(
		span_green("What the hell is [name]? Tell an admin if you see this message."), //This first index shouldn't ever really be used
		span_green("I'm starting to figure out what [name] is!"),
		span_green("I'm getting a little better at [name]!"),
		span_green("I'm starting to understand some details of [name]!"),
		span_green("I'm getting better at [name]! I realise that there is a lot more to learn about [name]!"),
		span_green("I'm getting much better at [name]!"),
		span_green("I fell like i've reached a new level of understanding of [name]! I can be considered an expert [title]!"),
		span_green("I feel like I've become even more proficient at [name]!"),
		span_green("After lots of practice, I've begun to truly understand the intricacies and surprising depth behind [name]. I now consider myself a master [title]."),
		span_green("With immense effort I feel like I've reachen a new enlightment in [name]! I now consider myself a grand master [title]."),
		span_green("Through incredible determination and effort, I've reached the peak of my [name] abiltities. I'm finally able to consider myself a legendary [title]!")
	)

/datum/skill/Destroy(force, ...)
	owner = null
	. = ..()

/**
 * level_gained: Gives skill levelup messages to the user
 *
 * Only fires if the xp gain isn't silent, so only really useful for messages.
 * Arguments:
 * * mind - The mind that you'll want to send messages
 * * new_level - The newly gained level. Can check the actual level to give different messages at different levels, see defines in skills.dm
 * * old_level - Similar to the above, but the level you had before levelling up.
 */
/datum/skill/proc/level_gained(mob/user, new_level, old_level, silent=FALSE)//just for announcements (doesn't go off if the xp gain is silent)
	if(!silent)
		SEND_SIGNAL(user, COMSIG_ADD_MOOD_EVENT, name, /datum/mood_event/skill_levelup)
		to_chat(user, levelUpMessages[new_level]) //new_level will be a value from 1 to 11, so we get appropriate message from the 11-element levelUpMessages list
/**
 * level_lost: See level_gained, same idea but fires on skill level-down
 */
/datum/skill/proc/level_lost(mob/user, new_level, old_level)
	return

/**
 * try_skill_reward: Checks to see if a user is eligable for a tangible reward for reaching a certain skill level
 *
 * Currently gives the user a special cloak when they reach a legendary level at any given skill
 * Arguments:
 * * mind - The mind that you'll want to send messages and rewards to
 * * new_level - The current level of the user. Used to check if it meets the requirements for a reward
 */
/datum/skill/proc/try_skill_reward(mob/user, new_level)
	return

/// The rusty label, if any: "rusty" at half the skill level in rust layers, "very rusty" at three quarters for level 4 and up.
/datum/skill/proc/rust_label()
	if(rust_layers <= 0 || level <= SKILL_LEVEL_NONE)
		return null
	if(level >= SKILL_LEVEL_COMPETENT && rust_layers * 4 >= level * 3)
		return "very rusty"
	if(rust_layers * 2 >= level)
		return "rusty"
	return null

/// One day without using this skill: advances the unused, rust and demotion counters.
/datum/skill/proc/decay_one_day()
	if(!owner || QDELETED(owner) || owner.stat == DEAD || experience <= 0)
		return
	unused_counter++
	if(unused_counter < SKILL_RUST_UNUSED_CAP)
		return
	unused_counter = 0
	rust_counter++
	if(rust_counter < SKILL_RUST_RUST_CAP)
		return
	rust_counter = 0
	if(rust_layers < SKILL_RUST_MAX_LAYERS)
		rust_layers++
	demotion_counter++
	if(demotion_counter < SKILL_RUST_DEMOTION_CAP)
		return
	demotion_counter = 0
	demote_one_level()

/// Loses one skill level for good: the skill sits one point below the old level's threshold.
/datum/skill/proc/demote_one_level()
	var/old_level = level
	if(old_level <= SKILL_LEVEL_NONE)
		experience = 0
		rust_layers = 0
		return
	experience = max(SKILL_EXP_LIST[old_level] - 1, 0)
	if(owner)
		level = owner.update_skill_level(type)
	else
		level = max(old_level - 1, SKILL_LEVEL_NONE)
	if(level < old_level)
		level_lost(owner, level, old_level)
