// The World Designer (tgui "_WorldDesigner"): where the lobby's host designs the next
// world, as in Dwarf Fortress's world generation screens (world_params.dm). The Basic
// page has DF's basic choices, the Advanced page every setting, and presets can be kept,
// loaded, or pasted from DF's world_gen.txt.
//
// Make World makes a whole world from the settings and shows it. Nothing changes for the
// players until the host presses Use This World: the world before it is archived, new
// embarks go to the new one, and fortresses already founded keep their own site.

/mob/dead/new_player/proc/world_designer()
	if(!fortress_lobby() || !check_rights_for(client, R_SERVER))
		return
	var/datum/world_designer/designer = new(src)
	designer.ui_interact(src)

/datum/world_designer
	var/mob/dead/new_player/viewer
	var/datum/world_params/params
	/// The world last made here, not in play yet.
	var/datum/fortress_world/made
	/// Why seeds were rejected in the last run, and other word for the host.
	var/list/report = list()
	/// Names of the host's own presets.
	var/list/saved
	/// This window's run is under way.
	var/working = FALSE
	/// The settings as world_gen.txt, once asked for.
	var/exported

/datum/world_designer/New(mob/dead/new_player/viewer)
	src.viewer = viewer
	params = new
	saved = assoc_to_keys(world_saved_presets())
	var/datum/fortress_world/current = fortress_world()
	if(current?.params_used)
		params.from_list(current.params_used)

/datum/world_designer/Destroy()
	viewer = null
	params = null
	made = null
	return ..()

/datum/world_designer/ui_state(mob/user)
	return GLOB.always_state

/datum/world_designer/ui_status(mob/user, datum/ui_state/state)
	return user == viewer && isnewplayer(user) && check_rights_for(user.client, R_SERVER) ? UI_INTERACTIVE : UI_CLOSE

/datum/world_designer/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(user, src, "_WorldDesigner", "World Designer")
		ui.open()

/datum/world_designer/ui_close(mob/user)
	qdel(src)

/datum/world_designer/ui_static_data(mob/user)
	var/list/settings = list()
	var/list/specs = world_param_specs()
	for(var/id in specs)
		var/list/spec = specs[id]
		settings += list(list("id" = id, "group" = spec[1], "label" = spec[2], "min" = spec[3], "max" = spec[4],
			"help" = spec[8], "choices" = length(spec) >= 9 ? spec[9] : null))
	return list(
		"settings" = settings,
		"builtin" = assoc_to_keys(world_builtin_presets()),
		"map" = made ? made.map_data() : null)

/datum/world_designer/ui_data(mob/user)
	var/datum/fortress_world/current = fortress_world()
	var/datum/fortress_world/in_making = GLOB.fortress_world_in_making
	return list(
		"title" = params.title,
		"name" = params.custom_name,
		"values" = params.values,
		"refusal" = params.refusal(),
		"levels" = params.basic_levels(),
		"presets" = saved,
		"report" = report,
		"working" = working ? TRUE : FALSE,
		"busy" = GLOB.fortress_world_generating ? TRUE : FALSE,
		"stage" = in_making ? "Seed [in_making.seed]: [in_making.stage]" : null,
		"exported" = exported,
		"current" = current ? "[current.name], [current.width]x[current.height], seed [current.seed]" : null,
		"made" = made ? list("name" = made.name, "seed" = made.seed, "width" = made.width, "height" = made.height,
			"civs" = length(made.civs), "sites" = length(made.sites), "years" = made.history_years) : null)

/datum/world_designer/ui_act(action, list/params_in)
	. = ..()
	if(.)
		return
	if(!check_rights_for(viewer?.client, R_SERVER))
		return FALSE
	switch(action)
		if("set")
			var/value = text2num("[params_in["value"]]")
			return isnum(value) && params.set_value(params_in["id"], value)
		if("basic")
			var/level = text2num("[params_in["level"]]")
			if(!isnum(level))
				return FALSE
			if(params_in["what"] != "size")
				return params.set_basic(params_in["what"], level)
			if(!(level in list(17, 33, 65, 129, 257)))
				return FALSE
			params.set_size(level)
			return TRUE
		if("name")
			var/typed = trim("[params_in["name"]]")
			var/name = fortress_clean_name(typed)
			if(length(typed) && !name)
				to_chat(viewer, span_warning("A world's name has 2 to 32 letters, digits, spaces, ' and -."))
				return FALSE
			params.custom_name = name
			return TRUE
		if("load")
			var/datum/world_params/loaded = world_preset(params_in["preset"])
			if(!loaded)
				return FALSE
			params = loaded
			exported = null
			return TRUE
		if("save")
			var/error = world_preset_save("[params_in["preset"]]", params)
			report = list(error || "Preset [params.title] kept.")
			saved = assoc_to_keys(world_saved_presets())
			return TRUE
		if("delete")
			if(!world_preset_delete(params_in["preset"]))
				return FALSE
			saved = assoc_to_keys(world_saved_presets())
			return TRUE
		if("paste")
			var/datum/world_params/pasted = new
			var/list/skipped = list()
			var/error = pasted.from_world_gen_txt(params_in["text"], skipped)
			if(error)
				report = list("Nothing was taken from the text: [error].")
				return TRUE
			params = pasted
			exported = null
			report = list("Loaded [pasted.title] from the pasted text.")
			if(length(skipped))
				report += "Skipped, as they change nothing here: [jointext(skipped, ", ")]."
			return TRUE
		if("export")
			exported = params.to_world_gen_txt()
			return TRUE
		if("make")
			if(GLOB.fortress_world_generating)
				return FALSE
			INVOKE_ASYNC(src, PROC_REF(make_world))
			return TRUE
		if("use")
			if(!made || GLOB.fortress_world_generating)
				return FALSE
			INVOKE_ASYNC(src, PROC_REF(use_world), made)
			return TRUE
	return FALSE

/datum/world_designer/proc/make_world()
	GLOB.fortress_world_generating = TRUE
	working = TRUE
	made = null
	var/list/found = list()
	var/datum/world_params/settings = params.copy()
	var/datum/fortress_world/result
	try
		result = fortress_world_make(settings, found)
	catch(var/exception/problem)
		GLOB.fortress_world_in_making = null
		found += "The generator stopped with an error: [problem.name]."
		stack_trace("World Designer: [problem.name] ([problem.file]:[problem.line])")
	GLOB.fortress_world_generating = FALSE
	if(QDELETED(src))
		return
	working = FALSE
	made = result
	report = found
	if(!result && length(found) > 1)
		report += "No seed made a world. Loosen what the last lines name and try again."
	update_static_data(viewer)
	SStgui.update_uis(src)

/datum/world_designer/proc/use_world(datum/fortress_world/chosen)
	if(tgui_alert(viewer, "Put [chosen.name] in play? New embarks go there. Fortresses already founded keep their sites.", "World Designer", list("Use it", "Cancel")) != "Use it")
		return
	if(QDELETED(src) || QDELETED(viewer) || !check_rights_for(viewer.client, R_SERVER) || made != chosen || GLOB.fortress_world_generating)
		return
	fortress_world_archive()
	if(!fortress_world_install(chosen))
		to_chat(viewer, span_warning("The world could not be saved, so the old one stays."))
		return
	made = null
	report = list("[chosen.name] is in play.")
	log_admin("[key_name(viewer)] put the world [chosen.name] in play ([chosen.width]x[chosen.height], seed [chosen.seed]).")
	message_admins("[key_name_admin(viewer)] put the world [html_encode(chosen.name)] in play ([chosen.width]x[chosen.height]).")
	update_static_data(viewer)
	SStgui.update_uis(src)
