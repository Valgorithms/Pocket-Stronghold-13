// The Prepare for the Journey window (tgui "_EmbarkPrep") in the Fortress Mode lobby.
// The party leader names the seven dwarves, picks each one's profession and
// skills, fills the wagon with supplies within the embark points, keeps or loads
// templates, then embarks. Play Now fills the balanced plan.

/datum/embark_prep_view
	var/mob/dead/new_player/viewer
	var/datum/fortress_world/world_shown
	var/tile_x
	var/tile_y
	var/fortress_name
	var/open_to_all
	var/datum/embark_plan/plan
	/// Set once the fortress is founded, so a second click does nothing.
	var/done = FALSE

/datum/embark_prep_view/New(mob/dead/new_player/viewer, datum/fortress_world/world_shown, tile_x, tile_y, fortress_name, public)
	src.viewer = viewer
	src.world_shown = world_shown
	src.tile_x = tile_x
	src.tile_y = tile_y
	src.fortress_name = fortress_name
	src.open_to_all = public
	plan = new
	plan.budget = world_shown.embark_points()
	plan.play_now()

/datum/embark_prep_view/ui_state(mob/user)
	return GLOB.always_state

/datum/embark_prep_view/ui_status(mob/user, datum/ui_state/state)
	return user == viewer && isnewplayer(user) ? UI_INTERACTIVE : UI_CLOSE

/datum/embark_prep_view/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(user, src, "_EmbarkPrep", "Prepare for the journey to [fortress_name]")
		ui.open()

/datum/embark_prep_view/ui_close(mob/user)
	qdel(src)

/datum/embark_prep_view/Destroy()
	viewer = null
	world_shown = null
	plan = null
	return ..()

/datum/embark_prep_view/ui_static_data(mob/user)
	var/list/skill_data = list()
	var/list/skills = embark_skills()
	for(var/id in skills)
		skill_data += list(list("id" = id, "name" = skills[id][1]))
	var/list/costs = list()
	for(var/level in SKILL_LEVEL_NONE to EMBARK_MAX_SKILL)
		costs += embark_skill_cost(level)
	var/list/supply_data = list()
	var/list/supplies = embark_supplies()
	for(var/id in supplies)
		var/list/entry = supplies[id]
		supply_data += list(list("id" = id, "name" = entry[1], "category" = entry[2], "cost" = entry[3]))
	return list(
		"points" = plan.budget,
		"dwarf_count" = EMBARK_DWARVES,
		"max_skill" = EMBARK_MAX_SKILL,
		"max_supply" = EMBARK_SUPPLY_LIMIT,
		"skill_levels" = list("None", "Novice", "Adequate", "Competent", "Proficient"),
		"skill_costs" = costs,
		"professions" = assoc_to_keys(embark_professions()),
		"skills" = skill_data,
		"supplies" = supply_data)

/datum/embark_prep_view/ui_data(mob/user)
	var/list/dwarf_data = list()
	for(var/list/dwarf in plan.dwarves)
		dwarf_data += list(list("name" = dwarf["name"], "profession" = dwarf["profession"], "skills" = dwarf["skills"]))
	return list(
		"fortress" = fortress_name,
		"site" = world_shown.describe(tile_x, tile_y),
		"dwarves" = dwarf_data,
		"wagon" = plan.supplies,
		"skill_points" = plan.skill_points(),
		"supply_points" = plan.supply_points(),
		"left" = plan.points_left(),
		"templates" = assoc_to_keys(embark_templates(viewer?.ckey)),
		"done" = done)

/// The dwarf a params["dwarf"] index (1-based) names, or null.
/datum/embark_prep_view/proc/dwarf_at(list/params)
	var/index = text2num("[params["dwarf"]]")
	if(!isnum(index) || index != round(index) || index < 1 || index > length(plan.dwarves))
		return null
	return plan.dwarves[index]

/datum/embark_prep_view/ui_act(action, list/params)
	. = ..()
	if(. || done)
		return
	switch(action)
		if("profession")
			var/list/dwarf = dwarf_at(params)
			if(!dwarf || !(params["profession"] in embark_professions()))
				return FALSE
			dwarf["profession"] = params["profession"]
			return TRUE
		if("rename")
			var/list/dwarf = dwarf_at(params)
			if(!dwarf)
				return FALSE
			var/name = fortress_clean_name("[params["name"]]")
			if(!name && length(trim("[params["name"]]")))
				to_chat(viewer, span_warning("A dwarf's name has 2 to 32 letters, digits, spaces, ' and -."))
				return FALSE
			dwarf["name"] = name || ""
			return TRUE
		if("skill")
			var/list/dwarf = dwarf_at(params)
			var/id = params["skill"]
			var/level = text2num("[params["level"]]")
			if(!dwarf || !(id in embark_skills()) || !isnum(level))
				return FALSE
			level = clamp(round(level), SKILL_LEVEL_NONE, EMBARK_MAX_SKILL)
			var/list/skills = dwarf["skills"]
			var/old_level = skills[id] || SKILL_LEVEL_NONE
			if(plan.points_left() - embark_skill_cost(level) + embark_skill_cost(old_level) < 0)
				to_chat(viewer, span_warning("Not enough embark points."))
				return FALSE
			if(level == SKILL_LEVEL_NONE)
				skills -= id
			else
				skills[id] = level
			return TRUE
		if("supply")
			var/id = params["id"]
			var/list/entry = embark_supplies()[id]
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
		if("play_now")
			plan.play_now()
			INVOKE_ASYNC(src, PROC_REF(embark))
			return TRUE
		if("reset")
			plan.play_now()
			return TRUE
		if("load_template")
			var/list/templates = embark_templates(viewer.ckey)
			var/list/data = templates[params["name"]]
			var/datum/embark_plan/loaded = new
			var/error = loaded.from_list(data, plan.budget)
			if(error)
				to_chat(viewer, span_warning("That template can't be used: [error]."))
				return FALSE
			plan = loaded
			return TRUE
		if("save_template")
			INVOKE_ASYNC(src, PROC_REF(save_template))
			return TRUE
		if("delete_template")
			embark_delete_template(viewer.ckey, params["name"])
			return TRUE
		if("embark")
			INVOKE_ASYNC(src, PROC_REF(embark))
			return TRUE
	return FALSE

/datum/embark_prep_view/proc/save_template()
	var/name = tgui_input_text(viewer, "Name the template (2 to 32 letters, digits, spaces, ' and -).", "Keep template", fortress_name, 32, encode = FALSE)
	if(!name || QDELETED(src) || QDELETED(viewer))
		return
	var/error = embark_save_template(viewer.ckey, name, plan)
	if(error)
		to_chat(viewer, span_warning(error))
	else
		to_chat(viewer, span_notice("Template [html_encode(fortress_clean_name(name))] kept."))
	SStgui.update_uis(src)

/datum/embark_prep_view/proc/embark()
	if(done || QDELETED(viewer))
		return
	if(viewer.fortress_found(world_shown, tile_x, tile_y, fortress_name, open_to_all, plan))
		done = TRUE
		SStgui.close_uis(src)
