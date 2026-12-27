// The anvil's window: first the things the ingot can become, then the hammer work. A mark runs along a
// bar, and a blow lands well while the mark is over one of the two bright fields.

#define ANVIL_BLOW_COOLDOWN (0.3 SECONDS)

/// Everything that can be forged, as the window shows it.
/proc/anvil_recipes()
	RETURN_TYPE(/list)
	var/static/list/recipes
	if(recipes)
		return recipes
	recipes = list()
	// What each part is for, by the recipes of the workbench.
	var/list/uses = list()
	for(var/path in subtypesof(/datum/crafter_recipe/workbench_recipe))
		var/datum/crafter_recipe/recipe = new path
		for(var/part in recipe.reqs)
			if(ispath(part, /obj/item/partial))
				uses[part] += list(recipe.name)
		qdel(recipe)
	for(var/path in SSmaterials.smithing_recipes_type)
		var/datum/smithing_recipe/recipe = SSmaterials.smithing_recipes_type[path]
		if(!recipe.result)
			continue
		var/obj/item/made = recipe.result
		var/list/used_for = uses[made]
		recipes += list(list(
			"id" = "[path]",
			"name" = ispath(made, /obj/item/partial) ? initial(made.name) : recipe.name,
			"group" = recipe.cat,
			"text" = length(used_for) ? "A part. Put it together at a workbench for \a [english_list(used_for, and_text = " or ")]." : null,
			"picture" = thing_picture(made),
			"makes" = recipe.min_resulting == recipe.max_resulting ? "[recipe.max_resulting]" : "[recipe.min_resulting] to [recipe.max_resulting]",
		))
	return recipes

/// Whether a thing can be made of this ingot's metal.
/obj/item/ingot/proc/can_become(datum/smithing_recipe/thing)
	if(thing.whitelisted_materials && !(materials in thing.whitelisted_materials))
		return FALSE
	return !(thing.blacklisted_materials && (materials in thing.blacklisted_materials))

/// Why user can't work the ingot on this anvil now, or null.
/obj/structure/anvil/proc/why_not(mob/user)
	var/obj/item/hammer = user.is_holding_tool(TOOL_SMITHING_HAMMER)
	if(!hammer)
		return "Take a smithing hammer in your hand."
	if(current_ingot.heattemp <= 0)
		return "The ingot is cold. Heat it in a forge again."
	if(current_ingot.hardness > hardness + 1)
		return "This anvil is too soft for the metal."
	if(current_ingot.hardness > hammer.hardness + 1)
		return "Your hammer is too soft for the metal."

/obj/structure/anvil/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && current_ingot)
		ui = new(user, src, "_Anvil", capitalize(name))
		ui.open()

/obj/structure/anvil/ui_static_data(mob/user)
	return list("recipes" = anvil_recipes())

/obj/structure/anvil/ui_data(mob/user)
	if(!current_ingot)
		return list()
	var/list/data = list(
		"metal" = get_material_name(current_ingot.materials),
		"heat" = current_ingot.heattemp,
		"hottest" = MAX_INGOT_TEMP,
		"why_not" = why_not(user),
	)
	var/datum/smithing_recipe/thing = current_ingot.recipe
	if(!thing)
		var/list/fitting = list()
		for(var/path in SSmaterials.smithing_recipes_type)
			if(current_ingot.can_become(SSmaterials.smithing_recipes_type[path]))
				fitting += "[path]"
		data["fitting"] = fitting
		return data
	var/obj/item/hammer = user.is_holding_tool(TOOL_SMITHING_HAMMER)
	data["thing"] = "[thing.type]"
	data["picture"] = thing_picture(thing.result, current_ingot.materials)
	data["blows"] = current_ingot.progress_current
	data["needed"] = current_ingot.progress_need + 1
	data["grade"] = current_ingot.grade
	data["misses_left"] = current_ingot.durability
	// The bar is 300 wide: how fast the mark runs in a second, and how wide a field is.
	data["speed"] = (1 + current_ingot.grade) * 60
	data["field"] = clamp(20 + user.get_skill_modifier(/datum/skill/smithing, SKILL_SMITHING_MODIFIER) + (hammer ? hammer.grade * 3 : 0), 10, 90)
	return data

/obj/structure/anvil/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	var/mob/user = ui.user
	if(!current_ingot || !ishuman(user) || !within_reach(user, src, 1) || why_not(user))
		return FALSE
	switch(action)
		if("choose")
			var/path = istext(params["id"]) ? text2path(params["id"]) : null
			var/datum/smithing_recipe/thing = path && SSmaterials.smithing_recipes_type[path]
			if(!thing || current_ingot.recipe || !current_ingot.can_become(thing))
				return FALSE
			current_ingot.recipe = thing
			playsound(src, 'dwarfs/sounds/tools/anvil/anvil_hit.ogg', 70, TRUE)
			to_chat(user, span_notice("You begin to forge..."))
			return TRUE
		if("blow")
			if(!current_ingot.recipe || current_ingot.progress_current > current_ingot.progress_need || world.time < next_blow)
				return FALSE
			next_blow = world.time + ANVIL_BLOW_COOLDOWN
			var/obj/item/hammer = user.is_holding_tool(TOOL_SMITHING_HAMMER)
			if(params["well"])
				hit(user, hammer)
			else
				miss(user, hammer)
			return TRUE
		if("go_on")
			if(!current_ingot.recipe || current_ingot.progress_current <= current_ingot.progress_need)
				return FALSE
			work_finer(user)
			return TRUE
	return FALSE

/// Starts another round of blows on a finished piece, for a better grade.
/obj/structure/anvil/proc/work_finer(mob/user)
	current_ingot.progress_current = 0
	current_ingot.grade++
	current_ingot.progress_need = round(current_ingot.progress_need * 1.1)
	show_blow(user, TRUE)
	playsound(src, 'dwarfs/sounds/tools/anvil/anvil_hit.ogg', 70, TRUE)
	to_chat(user, span_notice("You begin to upgrade \the [current_ingot]."))

#undef ANVIL_BLOW_COOLDOWN
