/mob/proc/get_skill(skill_type)
	var/datum/skill/S = known_skills[skill_type]
	if(!S)
		S = new skill_type(src)
		known_skills[skill_type] = S
	return S

///Return the amount of EXP needed to go to the next level. Returns 0 if max level
/mob/proc/exp_needed_to_level_up(skill)
	var/lvl = update_skill_level(skill)
	var/datum/skill/S = get_skill(skill)
	if (lvl >= length(SKILL_EXP_LIST)) //If we're already past the last exp threshold
		return 0
	return SKILL_EXP_LIST[lvl+1] - S.experience

///Adjust experience of a specific skill
/mob/proc/adjust_experience(skill, amt, silent = FALSE, force_old_level = 0)
	var/datum/skill/S = get_skill(skill)
	var/old_level = force_old_level ? force_old_level : S.level //Get current level of the S skill
	experience_multiplier = initial(experience_multiplier)
	for(var/key in experience_multiplier_reasons)
		experience_multiplier += experience_multiplier_reasons[key]
	var/gained = amt * experience_multiplier
	if(gained > 0)
		note_rough_work(skill)
		// Using a skill clears its unused counter and wears off rust (skill_rust.dm).
		S.unused_counter = 0
		S.rust_counter = max(S.rust_counter - 1, 0)
		S.demotion_counter = max(S.demotion_counter - 1, 0)
		if(S.rust_layers > 0)
			var/lost = floor(gained / 2) + 1
			var/layers_removed = floor(lost / 10) + 1
			if(layers_removed > S.rust_layers)
				S.rust_layers = 0
				lost = 0
			else
				S.rust_layers -= layers_removed
			gained = max(gained - lost, 0)
	S.experience = max(0, S.experience + gained) //Update exp. Prevent going below 0
	S.level = update_skill_level(skill)//Check what the current skill level is based on that skill's exp
	if(!silent && S.level > old_level)
		on_skill_rank_gained(skill)
	if(silent)
		return
	if(S.level > old_level)
		for(var/i in 1 to S.level-old_level)
			S.level_gained(src, old_level+i, old_level)
	else if(S.level < old_level)
		S.level_lost(src, S.level, old_level)

///Set experience of a specific skill to a number
/mob/proc/set_experience(skill, amt, silent = FALSE)
	var/datum/skill/S = get_skill(skill)
	var/old_level = S.level
	S.experience = max(0, amt)
	adjust_experience(skill, 0, silent, old_level) //Make a call to adjust_experience to handle updating level

///Set level of a specific skill
/mob/proc/set_level(skill, newlevel, silent = FALSE)
	newlevel = clamp(newlevel, SKILL_LEVEL_NONE, SKILL_LEVEL_LEGEND)
	set_experience(skill, SKILL_EXP_LIST[newlevel], silent)

///Check what the current skill level is based on that skill's exp
/mob/proc/update_skill_level(skill)
	var/i = 0
	var/datum/skill/S = get_skill(skill)
	for (var/exp in SKILL_EXP_LIST)
		i ++
		if (S.experience >= SKILL_EXP_LIST[i])
			continue
		return i - 1 //Return level based on the last exp requirement that we were greater than
	return i //If we had greater EXP than even the last exp threshold, we return the last level

///Gets the skill's singleton and returns the result of its get_skill_modifier
/mob/proc/get_skill_modifier(skill, modifier)
	var/datum/skill/S = get_skill(skill)
	return S.get_skill_modifier(modifier, S.level)

///Gets the player's current level number from the relevant skill
/mob/proc/get_skill_level(skill)
	var/datum/skill/S = get_skill(skill)
	return S ? S.level : 1

///Gets the player's current exp from the relevant skill
/mob/proc/get_skill_exp(skill)
	var/datum/skill/S = get_skill(skill)
	return S ? S.experience : 0

/mob/proc/get_skill_level_name(skill)
	var/level = get_skill_level(skill)
	return SSskills.level_names[level]

/mob/proc/print_levels(user)
	if(!length(known_skills))
		to_chat(user, span_notice("You don't have any skills."))
		return
	var/msg = span_info("<EM>My skills</EM>")
	for(var/skill_type in known_skills)
		var/datum/skill/S = known_skills[skill_type]
		var/rust_text = S.rust_label()
		msg += span_notice("\n[S.name] - [get_skill_level_name(S.type)][rust_text ? " ([rust_text])" : ""]")
		if(S.level != 11)
			var/exp_req = SKILL_EXP_LIST[S.level+1] - SKILL_EXP_LIST[S.level]
			var/exp_prog = S.experience - SKILL_EXP_LIST[S.level]
			msg += span_blue(": [round(1-exp_prog/exp_req, 0.01)*100]% left until [SSskills.level_names[S.level+1]]")

	to_chat(user, "<div class='examine_block'>[msg]</div>")
