// The cookbook: every dish a dwarf cooks well enough to know, what goes into it and how it is made.

GLOBAL_DATUM_INIT(cookbook, /datum/cookbook, new)

/datum/cookbook
	/// Every dish, as the window shows it, with the cooking skill it takes to know it.
	var/list/dishes

/mob/living/carbon/human/verb/recipes()
	set name = "Cooking Recipes"
	set category = "IC"
	set desc = "The dishes your dwarf knows how to make"
	GLOB.cookbook.ui_interact(src)

/// What a dish is made in, by the start of its recipe's path.
/datum/cookbook/proc/made_in(datum/cooking_recipe/recipe)
	var/static/list/places = list(
		/datum/cooking_recipe/oven = "Oven",
		/datum/cooking_recipe/pot = "Pot",
		/datum/cooking_recipe/pan = "Pan",
		/datum/cooking_recipe/bowl = "Bowl",
		/datum/cooking_recipe/stick = "Skewer",
		/datum/cooking_recipe/sausage = "Sausage",
	)
	for(var/path in places)
		if(istype(recipe, path))
			return places[path]
	return "Other"

/datum/cookbook/proc/dishes()
	RETURN_TYPE(/list)
	if(dishes)
		return dishes
	dishes = list()
	var/list/names = list()
	for(var/path in GLOB.cooking_recipes)
		var/datum/cooking_recipe/recipe = GLOB.cooking_recipes[path]
		if(!recipe.result || !recipe.visible_in_list)
			continue
		var/list/needs = needs_data(recipe.req_items)
		for(var/datum/reagent/liquid as anything in recipe.req_reagents)
			needs += list(list(
				"id" = "[liquid]",
				"name" = initial(liquid.name),
				"amount" = recipe.req_reagents[liquid],
				"liquid" = TRUE,
			))
		// "bread in baking sheet" is bread. The window says what it is made in.
		var/name = splittext(initial(recipe.result.name), " in ")[1]
		if(names[name])
			name += ", another way"
		names[name] = TRUE
		dishes += list(list(
			"id" = "[path]",
			"name" = name,
			"text" = recipe.cooking_text,
			"group" = made_in(recipe),
			"picture" = thing_picture(recipe.result),
			"needs" = needs,
			"skill" = recipe.req_lvl,
		))
	return dishes

/datum/cookbook/ui_state(mob/user)
	return GLOB.always_state

/datum/cookbook/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_Cookbook", "Cooking Recipes")
		ui.open()

/datum/cookbook/ui_static_data(mob/user)
	var/level = user.get_skill_level(/datum/skill/cooking)
	var/list/known = list()
	for(var/list/dish as anything in dishes())
		if(dish["skill"] <= level)
			known += list(dish)
	return list("dishes" = known, "unknown" = length(dishes()) - length(known))
