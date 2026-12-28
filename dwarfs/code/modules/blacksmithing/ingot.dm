/obj/item/ingot
	name = "ingot"
	desc = "Can be forged into something."
	icon = 'dwarfs/icons/items/ingots.dmi'
	icon_state = "ingot"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	w_class = WEIGHT_CLASS_NORMAL
	force = 2
	throwforce = 5
	throw_range = 7
	materials = /datum/material/iron
	part_name = PART_INGOT
	var/datum/smithing_recipe/recipe = null
	var/durability = 6
	var/progress_current = 0
	var/progress_need = 10
	var/heattemp = 0

/obj/item/ingot/apply_material(list/_materials)
	. = ..()
	var/datum/material/M = get_material(materials)
	name = "[M.name] ingot"

/obj/item/ingot/apply_grade_name()
	var/symbol = grade_symbol(grade)
	name = "[symbol][get_material_name(materials)] ingot[symbol]"

/obj/item/ingot/world_save_extra()
	. = ..()
	if(recipe)
		. = list("recipe" = recipe.type)

/obj/item/ingot/world_save_extra_loaded(list/extra)
	. = ..()
	recipe = SSmaterials.smithing_recipes_type[text2path(extra["recipe"])]

/obj/item/ingot/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/ingot/examine(mob/user)
	. = ..()
	var/ct = ""
	switch(heattemp)
		if(200 to INFINITY)
			ct = "red-hot"
		if(100 to 199)
			ct = "very hot"
		if(1 to 99)
			ct = "hot enough"
		else
			ct = "cold"

	. += "<br>The [src] is [ct]."
	if(recipe)
		. += "<br>The [src] is being smithed into <b>[recipe.name]</b>."
		if(progress_current == progress_need + 1)
			. += "<br>The [src] is ready to be quenched."

/obj/item/ingot/Initialize()
	. = ..()
	START_PROCESSING(SSobj, src)

/obj/item/ingot/Destroy()
	STOP_PROCESSING(SSobj, src)
	recipe = null
	return ..()

/obj/item/ingot/update_icon_state()
	. = ..()
	color = get_temperature_color()

/obj/item/ingot/process(delta_time)
	if(!heattemp)
		return
	set_temp(max(heattemp-25, 0), FALSE)
	var/next_heattemp = max(heattemp-25, 0)
	animate(src, time=delta_time SECONDS, color=get_temperature_color(next_heattemp))
	if(isobj(loc))
		loc.update_appearance()

/obj/item/ingot/attackby(obj/item/I, mob/living/user, params)

	if(user.a_intent == INTENT_HARM)
		return ..()

	if(istype(I, /obj/item/tongs))
		if(I.contents.len)
			to_chat(user, span_warning("You are already holding something with [I]!"))
			return
		else
			src.forceMove(I)
			I.update_appearance()
			to_chat(user, span_notice("You grab \the [src] with \the [I]."))
			return

/obj/item/ingot/attack_hand(mob/user)
	if(heattemp && isliving(user))
		user.changeNext_move(CLICK_CD_MELEE)
		var/mob/living/L = user
		to_chat(user, span_warning("You try to pick up [src], but you burn your hand on it!"))
		if(iscarbon(L))
			var/mob/living/carbon/C = L
			var/obj/item/bodypart/affected = C.get_bodypart(user.active_hand_index == 1 ? BODY_ZONE_L_ARM : BODY_ZONE_R_ARM)
			if(affected)
				affected.receive_damage(0, rand(4, 10))
				L.update_damage_overlays()
				return TRUE
		L.apply_damage(rand(4, 10), BURN)
		return TRUE
	else
		. = ..()

/obj/item/ingot/proc/set_temp(newtemp, update=TRUE)
	heattemp = min(newtemp, MAX_INGOT_TEMP)
	if(update)
		update_appearance(UPDATE_ICON)
	if(isobj(loc))
		loc.update_appearance()
	if(heattemp && length(filters) == 0)
		filters = filter(type="bloom", size=16, threshold=rgb(150, 80, 0, 50))
	else if(!heattemp && length(filters))
		filters = null

/obj/item/ingot/proc/get_temperature_color()
	if(!heattemp)
		return null
	var/ratio = heattemp / MAX_INGOT_TEMP
	var/list/new_color = list(
		1+0.5*ratio,   0.1*ratio,   0,      0,
		0.5*ratio,   1-0.4*ratio,   0,    0,
		0.5*ratio,     0.1*ratio,   1-0.5*ratio,    0,
		0,             0,   0,    1,
		0.3*ratio,     0,         0,    0
	)
	// var/list/new_color = list(
	// 	1,   0.1*ratio,   0,      0,
	// 	0,   1-0.6*ratio,   0,    0,
	// 	0,     0.1*ratio,   1-0.7*ratio,    0,
	// 	0,             0,   0,    1,
	// 	0.7*ratio,     0.2*ratio,         0.1*ratio,    0
	// )
	return new_color
