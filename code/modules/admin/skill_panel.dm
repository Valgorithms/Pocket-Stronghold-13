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
		ui = new(user, src, "_SkillPanel", "Skills")
		ui.open()

/datum/skill_panel/ui_static_data(mob/user)
	return list("levels" = SSskills.level_names)

/datum/skill_panel/ui_data(mob/user)
	var/list/skills = list()
	var/list/data = list("playername" = QDELETED(target) ? "" : "[target.name]", "skills" = skills, "unknown" = list())
	if(QDELETED(target))
		return data
	for(var/skill_type in target.known_skills)
		var/datum/skill/S = target.known_skills[skill_type]
		if(QDELETED(S))
			continue
		var/still_needed = target.exp_needed_to_level_up(skill_type)
		var/step = 0
		if(still_needed && S.level < length(SKILL_EXP_LIST))
			step = SKILL_EXP_LIST[S.level + 1] - SKILL_EXP_LIST[S.level]
		skills += list(list("path" = "[skill_type]", "name" = S.name, "desc" = S.desc, "level" = S.level,
			"exp" = S.experience, "gained" = step - still_needed, "step" = step))
	for(var/datum/skill/skill_type as anything in subtypesof(/datum/skill))
		if(!target.known_skills[skill_type])
			data["unknown"] += list(list("path" = "[skill_type]", "name" = initial(skill_type.name)))
	return data

/datum/skill_panel/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	var/skill = istext(params["skill"]) ? text2path(params["skill"]) : null
	if(QDELETED(target) || !ispath(skill, /datum/skill) || skill == /datum/skill)
		return FALSE
	var/number = text2num("[params["number"]]")
	switch(action)
		if("add_skill")
			target.adjust_experience(skill, 0)
			return TRUE
		if("remove_skill")
			var/datum/skill/S = target.get_skill(skill)
			target.known_skills -= skill
			// you can spam delete button to cause bad del runtimes before the panel updates
			if(!QDELETED(S))
				qdel(S)
			return TRUE
		if("set_exp")
			if(!isnum(number) || number < 0)
				return FALSE
			target.set_experience(skill, round(number))
			return TRUE
		if("set_lvl")
			if(!isnum(number) || number < 1 || number > length(SKILL_EXP_LIST))
				return FALSE
			target.set_level(skill, round(number))
			return TRUE
	return FALSE
