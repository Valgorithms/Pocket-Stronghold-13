/obj/structure/gemcutter
	name = "gem cutter"
	desc = "Makes items that don't shine to do so."
	icon = 'dwarfs/icons/structures/32x48.dmi'
	icon_state = "gemcutter"
	anchored = TRUE
	density = TRUE
	layer = TABLE_LAYER
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron)
	var/busy = FALSE

/obj/structure/gemcutter/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_PLANKS], materials[PART_INGOT]))

/obj/structure/gemcutter/attackby(obj/item/I, mob/user, params)
	if(user.a_intent != INTENT_HARM)
		if(istype(I, /obj/item/stack/sheet/mineral/gem))
			load_gem(I, user)
			return TRUE
		if(I.takes_gem())
			set_gem(I, user)
			return TRUE
	if(istype(I, /obj/item/stack/ore/gem))
		if(busy)
			to_chat(user, span_notice("Currently busy."))
			return
		var/obj/item/stack/ore/gem/G = I
		if(!G.cut_type)
			return
		busy = TRUE
		icon_state = "gemcutter_on"
		user.limb_work_as("tinker")
		if(!do_after(user, 15 SECONDS, target = src))
			if(!QDELETED(src))
				busy = FALSE
				icon_state = "gemcutter"
			return
		if(QDELETED(src))
			return
		busy = FALSE
		icon_state = "gemcutter"
		if(QDELETED(user) || QDELETED(G) || (G.loc != user && !user.Adjacent(G)))
			return
		var/gem_name = G.name
		if(!G.use(1))
			return
		storey_new(G.cut_type, loc, storey_of(src))
		to_chat(user, span_notice("You process [gem_name] on \a [src]."))
	else
		..()
