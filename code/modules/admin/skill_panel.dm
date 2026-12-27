/datum/skill_panel
	var/mob/target
	var/client/holder //client of whoever is using this datum

/datum/skill_panel/New(user, mob/target_user)//H can either be a client or a mob due to byondcode(tm)
	target = target_user
	if (istype(user,/client))
		var/client/userClient = user
		holder = userClient //if its a client, assign it to holder
	else
		var/mob/userMob = user
		holder = userMob.client //if its a mob, assign the mob's client to holder

/datum/skill_panel/Destroy()
	target = null
	holder = null
	return ..()

/datum/skill_panel/ui_state(mob/user)
	return GLOB.admin_state

/datum/skill_panel/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_SkillPanel")
		ui.open()

/datum/skill_panel/ui_data(mob/user) //Sends info about the skills to UI
	. = list()
	.["skills"] = list()
	if(!target || QDELETED(target))
		.["playername"] = ""
		return
	.["playername"] = "[target.name]"
	for(var/skill_type in target.known_skills)
		var/datum/skill/S = target.known_skills[skill_type]
		if(QDELETED(S))
			continue
		var/lvl_num = S.level
		var/lvl_name = uppertext(S.name)
		var/exp = S.experience
		var/xp_prog_to_level = target.exp_needed_to_level_up(skill_type)
		var/xp_req_to_level = 0
		if(xp_prog_to_level && lvl_num < length(SKILL_EXP_LIST))//is it even possible to level up?
			xp_req_to_level = SKILL_EXP_LIST[lvl_num + 1] - SKILL_EXP_LIST[lvl_num]
		var/exp_percent = exp / SKILL_EXP_LIST[SKILL_LEVEL_LEGEND]
		.["skills"] += list(list("playername" = "[target.name]", "path" = skill_type, "name" = S.name, "desc" = S.desc, "lvlnum" = lvl_num, "lvl" = lvl_name, "exp" = exp, "exp_prog" = xp_req_to_level - xp_prog_to_level, "exp_req" = xp_req_to_level, "exp_percent" = exp_percent, "max_exp" = SKILL_EXP_LIST[length(SKILL_EXP_LIST)]))

/datum/skill_panel/ui_act(action, params)
	. = ..()
	if(.)
		return
	if(!target || QDELETED(target))
		return FALSE
	switch(action)
		if("add_skill")
			var/list/missing_skills = list()
			for(var/skill_type in subtypesof(/datum/skill))
				if(target.get_skill(skill_type))
					continue
				var/datum/skill/S = skill_type
				missing_skills[initial(S.name)] = S
			var/selected_skill = input("Plase select the skill you want to add") as null|anything in missing_skills
			if(!selected_skill || !(selected_skill in missing_skills) || QDELETED(src) || QDELETED(target))
				return FALSE
			selected_skill = missing_skills[selected_skill]
			target.adjust_experience(selected_skill, 0)
			return TRUE
		if("remove_skill")
			var/skill = istext(params["skill"]) ? text2path(params["skill"]) : null
			if(!ispath(skill, /datum/skill))
				return FALSE
			var/datum/skill/S = target.get_skill(skill)
			target.known_skills -= skill
			// you can spam delete button to cause bad del runtimes before the panel updates
			if(!QDELETED(S))
				qdel(S)
			return TRUE
		if("adj_exp")
			var/skill = istext(params["skill"]) ? text2path(params["skill"]) : null
			if(!ispath(skill, /datum/skill))
				return FALSE
			var/number = input("Please insert the amount of experience you'd like to add/subtract:") as num|null
			if(!isnull(number) && number && !QDELETED(src) && !QDELETED(target))
				target.adjust_experience(skill, number)
				return TRUE
			return FALSE
		if("set_exp")
			var/skill = istext(params["skill"]) ? text2path(params["skill"]) : null
			if(!ispath(skill, /datum/skill))
				return FALSE
			var/number = input("Please insert the number you want to set the player's exp to:") as num|null
			if(!isnull(number) && number >= 0 && !QDELETED(src) && !QDELETED(target))
				target.set_experience(skill, number)
				return TRUE
			return FALSE
		if("set_lvl")
			var/skill = istext(params["skill"]) ? text2path(params["skill"]) : null
			if(!ispath(skill, /datum/skill))
				return FALSE
			var/max_skill = length(SKILL_EXP_LIST)
			var/number = input("Please insert a whole number between 1 (NONE) and [max_skill] (LEGENDARY) corresponding to the level you'd like to set the player to.") as num|null
			if(!isnull(number) && number > 0 && number <= max_skill && !QDELETED(src) && !QDELETED(target))
				target.set_level(skill, round(number))
				return TRUE
			return FALSE
	return FALSE
