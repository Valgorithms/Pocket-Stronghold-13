// The Embark page of the Fortress Menu, there from the moment a site is chosen on the World
// page until the wagon leaves. The party leader names the seven dwarves, picks each one's
// profession and skills, fills the wagon with supplies within the embark points, keeps or
// loads templates, then sets out. The plan starts as the balanced one. Start a fortress now on
// the Start page does all of it at once (quick_start()).

/// The wagon being packed for one site.
/datum/embark_prep
	var/datum/fortress_world/world_shown
	var/tile_x
	var/tile_y
	var/fortress_name
	var/open_to_all
	var/datum/embark_plan/plan

/datum/embark_prep/New(datum/fortress_world/world_shown, tile_x, tile_y, fortress_name, public)
	src.world_shown = world_shown
	src.tile_x = tile_x
	src.tile_y = tile_y
	src.fortress_name = fortress_name
	open_to_all = public
	plan = new
	plan.budget = world_shown.embark_points()
	plan.play_now()

/datum/embark_prep/Destroy()
	world_shown = null
	plan = null
	return ..()

/// The skills somebody can start with and what their levels cost, for the Embark and Adventure pages.
/proc/embark_skill_data()
	var/list/skill_data = list()
	var/list/skills = embark_skills()
	for(var/id in skills)
		skill_data += list(list("id" = id, "name" = skills[id][1]))
	var/list/costs = list()
	for(var/level in SKILL_LEVEL_NONE to EMBARK_MAX_SKILL)
		costs += embark_skill_cost(level)
	return list(
		"skills" = skill_data,
		"skill_levels" = list("None", "Novice", "Adequate", "Competent", "Proficient"),
		"skill_costs" = costs,
	)

/datum/fortress_menu_page/embark
	id = "embark"

/datum/fortress_menu_page/embark/page_static_data(datum/fortress_menu/window, mob/user)
	var/list/supply_data = list()
	var/list/supplies = embark_catalogue()
	for(var/id in supplies)
		var/list/entry = supplies[id]
		supply_data += list(list("id" = id, "name" = entry[1], "category" = entry[2], "cost" = entry[3]))
	return embark_skill_data() + list(
		"points" = window.prep?.plan.budget,
		"max_supply" = EMBARK_SUPPLY_LIMIT,
		"professions" = assoc_to_keys(embark_professions()),
		"supplies" = supply_data,
	)

/datum/fortress_menu_page/embark/page_data(datum/fortress_menu/window, mob/user)
	var/datum/embark_prep/prep = window.prep
	var/datum/embark_plan/plan = prep.plan
	var/list/dwarf_data = list()
	for(var/list/dwarf in plan.dwarves)
		dwarf_data += list(list("name" = dwarf["name"], "profession" = dwarf["profession"], "skills" = dwarf["skills"]))
	return list(
		"fortress" = prep.fortress_name,
		"public" = prep.open_to_all,
		"site" = prep.world_shown.describe(prep.tile_x, prep.tile_y),
		"dwarves" = dwarf_data,
		"wagon" = plan.supplies,
		"skill_points" = plan.skill_points(),
		"supply_points" = plan.supply_points(),
		"left" = plan.points_left(),
		"templates" = assoc_to_keys(embark_templates(window.me())),
	)

/// The dwarf a params["dwarf"] index (1-based) names, or null.
/datum/embark_prep/proc/dwarf_at(list/params)
	var/index = text2num("[params["dwarf"]]")
	if(!isnum(index) || index != round(index) || index < 1 || index > length(plan.dwarves))
		return null
	return plan.dwarves[index]

/// Sets one of a list of skills to params["level"] when points cover it. Returns null, or why not.
/proc/embark_set_skill(list/skills, id, level, points_left)
	level = text2num("[level]")
	if(!(id in embark_skills()) || !isnum(level))
		return "There is no such skill."
	level = clamp(round(level), SKILL_LEVEL_NONE, EMBARK_MAX_SKILL)
	if(points_left - embark_skill_cost(level) + embark_skill_cost(skills[id] || SKILL_LEVEL_NONE) < 0)
		return "Not enough points left for that."
	if(level == SKILL_LEVEL_NONE)
		skills -= id
	else
		skills[id] = level
	return null

/datum/fortress_menu_page/embark/page_act(datum/fortress_menu/window, mob/dead/new_player/user, action, list/params)
	var/datum/embark_prep/prep = window.prep
	if(!prep)
		return FALSE
	var/datum/embark_plan/plan = prep.plan
	var/key = window.me()
	switch(action)
		if("profession")
			var/list/dwarf = prep.dwarf_at(params)
			if(!dwarf || !(params["profession"] in embark_professions()))
				return FALSE
			dwarf["profession"] = params["profession"]
			return TRUE
		if("rename")
			var/list/dwarf = prep.dwarf_at(params)
			if(!dwarf)
				return FALSE
			var/name = fortress_clean_name("[params["name"]]")
			if(!name && length(trim("[params["name"]]")))
				return window.report(user, FORTRESS_NAME_RULE)
			dwarf["name"] = name || ""
			return TRUE
		if("skill")
			var/list/dwarf = prep.dwarf_at(params)
			if(!dwarf)
				return FALSE
			return window.report(user, embark_set_skill(dwarf["skills"], params["skill"], params["level"], plan.points_left()))
		if("supply")
			var/id = params["id"]
			var/list/entry = istext(id) ? embark_catalogue()[id] : null
			var/count = text2num("[params["count"]]")
			if(!entry || !isnum(count))
				return FALSE
			count = clamp(round(count), 0, EMBARK_SUPPLY_LIMIT)
			var/old_count = plan.supplies[id] || 0
			if(count > old_count && plan.points_left() < (count - old_count) * entry[3])
				count = old_count + max(round(plan.points_left() / entry[3]), 0)
			if(count)
				plan.supplies[id] = count
			else
				plan.supplies -= id
			return TRUE
		if("reset")
			plan.play_now()
			return TRUE
		if("load_template")
			var/list/templates = embark_templates(key)
			var/datum/embark_plan/loaded = new
			var/error = loaded.from_list(templates["[params["name"]]"], plan.budget)
			if(error)
				return window.report(user, "That template can't be used: [error].")
			prep.plan = loaded
			return TRUE
		if("save_template")
			var/error = embark_save_template(key, "[params["name"]]", plan)
			return window.report(user, error, "Template kept.")
		if("delete_template")
			return window.report(user, embark_delete_template(key, "[params["name"]]"))
		if("another_site")
			window.prep = null
			return window.show_page(user, "world")
		if("embark")
			var/error = user.fortress_found(prep.world_shown, prep.tile_x, prep.tile_y, prep.fortress_name, prep.open_to_all, plan)
			if(error)
				return window.report(user, error)
			window.prep = null
			return window.show_page(user, "start")
	return window.fortress_act(user, action, params)
