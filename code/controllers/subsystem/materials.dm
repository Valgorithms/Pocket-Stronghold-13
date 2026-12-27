SUBSYSTEM_DEF(materials)
	name = "Materials"
	flags = SS_NO_FIRE
	init_order = INIT_ORDER_MATERIALS

	var/list/palettes = list()
	/// Pre-extracted 9-color lists per palette state so apply_palette avoids repeated GetPixel() calls.
	var/list/palette_colors = alist()
	var/list/materials = list()
	// typelist for different item parts
	var/list/parts = list()
	var/list/alloy_recipes = list()
	var/list/smithing_recipes = list()
	var/list/smithing_recipes_type = list()
	var/list/material_icons = alist()

/datum/controller/subsystem/materials/Initialize(start_timeofday)
	var/icon/P = icon('dwarfs/icons/palettes.dmi')
	var/list/states = P.IconStates()
	for(var/state in states)
		var/icon/pal_icon = icon('dwarfs/icons/palettes.dmi', state)
		palettes[state] = pal_icon
		var/list/colors = new /list(9)
		for(var/x in 1 to 9)
			colors[x] = pal_icon.GetPixel(x, 1)
		palette_colors[state] = colors

	for(var/material_type in subtypesof(/datum/material))
		var/datum/material/M = new material_type
		materials[material_type] = M

	for(var/recipe_type in subtypesof(/datum/alloy_recipe))
		var/datum/alloy_recipe/alloy_recipe = new recipe_type
		alloy_recipes += alloy_recipe

	for(var/recipe_type in subtypesof(/datum/smithing_recipe))
		var/datum/smithing_recipe/recipe = new recipe_type
		if(!(recipe.cat in smithing_recipes))
			smithing_recipes[recipe.cat] = list()
		smithing_recipes[recipe.cat] += recipe
		smithing_recipes_type[recipe.type] = recipe

	return ..()

/datum/controller/subsystem/materials/proc/get_part(part_type)
	var/obj/part = parts[part_type]
	if(part)
		return part
	parts[part_type] = new part_type()
	return parts[part_type]
