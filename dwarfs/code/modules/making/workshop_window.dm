// The window of a workbench, a carpenter's table or a tailor's table: every recipe with its picture, what
// the chosen one takes, and what lies on the table for it already.

/// The recipes of a kind of workshop, as its window shows them.
/proc/workshop_recipes(recipe_type)
	RETURN_TYPE(/list)
	var/static/list/known = list()
	if(known[recipe_type])
		return known[recipe_type]
	var/list/recipes = list()
	for(var/path in subtypesof(recipe_type))
		var/datum/crafter_recipe/recipe = new path
		if(recipe.result)
			var/obj/made = recipe.result
			recipes += list(list(
				"id" = "[path]",
				"name" = recipe.name,
				"text" = initial(made.desc),
				"picture" = thing_picture(recipe.result),
				"makes" = recipe.result_amount,
				"needs" = needs_data(recipe.reqs),
			))
		qdel(recipe)
	known[recipe_type] = recipes
	return recipes

/obj/structure/crafter/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_Workshop", capitalize(name))
		ui.open()

/obj/structure/crafter/ui_static_data(mob/user)
	return list("recipes" = workshop_recipes(used_recipe_type))

/obj/structure/crafter/ui_data(mob/user)
	var/list/have = list()
	for(var/kind in selected_recipe?.reqs)
		have["[kind]"] = type_amount(kind)
	return list(
		"chosen" = selected_recipe ? "[selected_recipe.type]" : null,
		"have" = have,
		"begun" = !!length(contents),
		"ready" = ready,
		"busy" = busy,
	)

/obj/structure/crafter/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	var/mob/user = ui.user
	if(busy || !same_storey(user, src))
		return FALSE
	switch(action)
		if("choose")
			var/recipe_type = istext(params["id"]) ? text2path(params["id"]) : null
			if(!ispath(recipe_type, used_recipe_type) || recipe_type == selected_recipe?.type)
				return FALSE
			var/datum/crafter_recipe/recipe = recipe_type
			return initial(recipe.result) && set_recipe(recipe_type)
		if("take_back")
			return take_back()
		if("assemble")
			INVOKE_ASYNC(src, PROC_REF(assemble), user)
			return TRUE
	return FALSE

/// Gives back everything that lies on the table.
/obj/structure/crafter/proc/take_back()
	if(busy || !length(contents))
		return FALSE
	for(var/atom/movable/thing as anything in contents.Copy())
		thing.forceMove(drop_location())
		if(storey_of(src))
			thing.set_storey(storey_of(src))
	ready = FALSE
	update_appearance()
	return TRUE
