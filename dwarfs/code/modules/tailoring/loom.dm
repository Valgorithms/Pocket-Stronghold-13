/obj/structure/loom
	name = "loom"
	desc = "Nobody ever told anyone that weaving is easy. Neither fun."
	icon = 'dwarfs/icons/structures/workshops.dmi'
	icon_state = "loom"
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron)
	density = TRUE
	anchored = TRUE
	var/working = FALSE
	var/ready = FALSE
	/// Material of the string loaded on the loom.
	var/cloth_material

/obj/structure/loom/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_PLANKS], materials[PART_INGOT]))

/// Whoever was weaving when the world was saved has stopped.
/obj/structure/loom/world_save_loaded()
	. = ..()
	working = FALSE
	update_appearance()

/obj/structure/loom/update_icon_state()
	. = ..()
	if(working)
		icon_state = "loom_working"
	else
		icon_state = "loom"

/obj/structure/loom/update_overlays()
	. = ..()
	if(working)
		var/mutable_appearance/M = mutable_appearance(icon, "loom_working_overlay")
		. += M
	else if(ready)
		var/mutable_appearance/M = mutable_appearance(icon, "loom_ready_overlay")
		. += M

/obj/structure/loom/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/stack/sheet/string))
		if(ready)
			to_chat(user, span_warning("[src] is already set up!"))
			return
		var/obj/item/stack/S = I
		var/string_mat = S.materials
		if(!S.use(5))
			to_chat(user, span_warning("Not enough strings!"))
			return
		cloth_material = string_mat
		ready = TRUE
		to_chat(user, span_notice("You set up [src]."))
		update_appearance()
	else
		. = ..()

/obj/structure/loom/attack_hand(mob/user)
	if(!ready)
		to_chat(user, span_warning("[src] is not ready."))
		return
	if(working)
		to_chat(user, span_warning("Somebody is already working at [src]!"))
		return
	working = TRUE
	update_appearance()
	to_chat(user, span_notice("You start working at [src]..."))
	user.limb_work_as("weave")
	if(do_after(user, 15 SECONDS, src) && !QDELETED(src) && ready)
		if(!QDELETED(user))
			to_chat(user, span_notice("You finish working at [src]."))
			user.adjust_experience(/datum/skill/tailoring, rand(4, 8))
		ready = FALSE
		var/mat = cloth_material
		cloth_material = null
		var/obj/item/stack/sheet/cloth/C = new /obj/item/stack/sheet/cloth(get_turf(src), 4, FALSE)
		if(storey_of(src))
			C.set_storey(storey_of(src))
		if(mat)
			C.apply_material(mat)
		record_created_wealth(C)
		for(var/obj/item/stack/other in C.loc)
			if(other == C || !same_storey(other, C))
				continue
			if(C.can_merge(other))
				C.merge_without_del(other)
				if(C.is_zero_amount(delete_if_zero = FALSE))
					qdel(C)
					break
	if(!QDELETED(src))
		working = FALSE
		update_appearance()
