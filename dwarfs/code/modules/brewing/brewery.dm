/obj/structure/brewery
	name = "brewery"
	desc = "A highly sophisticated machine that produces precious liquids."
	anchored = 1
	density = 1
	layer = ABOVE_MOB_LAYER
	icon = 'dwarfs/icons/structures/32x64.dmi'
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron, PART_STONE=/datum/material/stone)
	light_range = 2
	light_color = "#BB661E"

/obj/structure/brewery/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_PLANKS], materials[PART_INGOT], materials[PART_STONE]))

/obj/structure/brewery/spawner
	icon = 'dwarfs/icons/structures/64x64.dmi'
	icon_state = "brewery"

/obj/structure/brewery/spawner/Initialize(mapload, new_storey)
	if(!isnull(new_storey))
		storey = new_storey
	. = ..()
	var/own_storey = storey_of(src)
	var/turf/T = locate(x+1, y, z)
	if(!storey_walkable(T, own_storey) || !storey_floor_at(T, own_storey))
		return INITIALIZE_HINT_QDEL
	var/obj/structure/brewery/l/L = storey_new(/obj/structure/brewery/l, get_turf(src), own_storey)
	var/obj/structure/brewery/r/R = storey_new(/obj/structure/brewery/r, T, own_storey)
	L.apply_material(materials)
	R.apply_material(materials)
	L.right = R
	R.left = L
	return INITIALIZE_HINT_QDEL

/obj/structure/brewery/l
	icon_state = "brewery_l_closed_empty"
	var/obj/structure/brewery/right
	var/open = FALSE
	var/fuel = 0
	var/working = FALSE
	var/temp = 500

/obj/structure/brewery/l/Destroy()
	. = ..()
	STOP_PROCESSING(SSprocessing, src)
	if(right && !QDELETED(right))
		QDEL_NULL(right)

/obj/structure/brewery/l/Initialize()
	. = ..()
	create_reagents(1000, REFILLABLE | DRAINABLE)
	if(working)
		START_PROCESSING(SSprocessing, src)
	set_light_on(working)
	update_light()

/obj/structure/brewery/l/world_save_loaded()
	. = ..()
	if(working)
		START_PROCESSING(SSprocessing, src)
	set_light_on(working)
	update_light()
	if(!right)
		var/obj/structure/brewery/r/other = storey_locate_at(/obj/structure/brewery/r, get_step(src, EAST), storey)
		if(other && !other.left)
			right = other
			other.left = src

/obj/structure/brewery/l/apply_material(list/_materials)
	. = ..()
	if(right && right.materials != materials)
		right.apply_material(materials)

/obj/structure/brewery/l/examine(mob/user)
	. = ..()
	. += "<hr>"
	. += span_notice("Alt-click to toggle open.")

/obj/structure/brewery/l/AltClick(mob/user)
	if(!CanReach(user))
		return
	if(working)
		to_chat(user, span_warning("Cannot open [src] while it's working."))
		return
	open = !open
	user.limb_lid(src, "open door")
	update_appearance()
	to_chat(user, span_notice("You [open?"open":"close"] [src]."))
	playsound(src, 'dwarfs/sounds/structures/toggle_open.ogg', 50, TRUE)

/obj/structure/brewery/l/attackby(obj/item/I, mob/user, params)
	if(I.get_fuel())
		if(!open)
			to_chat(user, span_warning("[src] has to be opened first!"))
			return
		fuel += I.get_fuel()
		leave_ash(I)
		user.visible_message(span_notice("[user] throws [I] into [src]."), span_notice("You throw [I] into [src]."))
		qdel(I)
		update_appearance()
	else if(I.get_temperature())
		if(!fuel)
			to_chat(user, span_warning("[src] has no fuel."))
			return TRUE
		if(open)
			to_chat(user, span_warning("[src] has to be closed first."))
			return TRUE
		if(working)
			to_chat(user, span_warning("[src] is already lit."))
			return TRUE
		working = TRUE
		START_PROCESSING(SSprocessing, src)
		set_light_on(TRUE)
		update_light()
		update_appearance()
		to_chat(user, span_notice("You light up [src]."))
		playsound(src, 'dwarfs/sounds/effects/ignite.ogg', 50, TRUE)
	else if(working && I.is_drainable())
		if(!I.reagents.remove_reagent(/datum/reagent/water, rand(8, 15)))
			to_chat(user, span_warning("\The [I] does not contain enough water to extinguish [src]."))
			return
		to_chat(user, span_notice("You extinguish \the [src]."))
		playsound(src, 'dwarfs/sounds/effects/extinguish.ogg', 60, TRUE)
		working = FALSE
		STOP_PROCESSING(SSprocessing, src)
		set_light_on(FALSE)
		update_light()
		update_appearance()
	else
		return ..()

/obj/structure/brewery/l/update_icon_state()
	. = ..()
	give_off_smoke(/particles/smoke/campfire/brewery, working ? 0.25 : 0)
	if(working)
		icon_state = "brewery_l_working"
	else if(open)
		if(fuel)
			icon_state = "brewery_l_open_fueled"
		else
			icon_state = "brewery_l_open_empty"
	else
		if(fuel)
			icon_state = "brewery_l_closed_fueled"
		else
			icon_state = "brewery_l_closed_empty"


/obj/structure/brewery/l/process(delta_time)
	if(!working)
		return PROCESS_KILL
	if(prob(20))
		playsound(src, 'dwarfs/sounds/effects/fire_cracking_short.ogg', 100, TRUE)
	fuel = max(fuel - 1, 0)
	if(!fuel)
		working = FALSE
		set_light_on(FALSE)
		update_light()
		update_appearance()
		return PROCESS_KILL
	reagents.expose_temperature(temp)
	var/datum/reagent/young = reagents.has_reagent_subtype(/datum/reagent/consumable/ethanol/young)
	if(young && right?.reagents)
		right.reagents.add_reagent(young.type, young.volume)
		reagents.remove_reagent(young.type, young.volume)

/obj/structure/brewery/r
	icon_state = "brewery_r_empty"
	var/obj/structure/brewery/left
	var/busy = FALSE

/obj/structure/brewery/r/Initialize()
	. = ..()
	create_reagents(1000)
	START_PROCESSING(SSprocessing, src)

/obj/structure/brewery/r/Destroy()
	. = ..()
	STOP_PROCESSING(SSprocessing, src)
	if(left && !QDELETED(left))
		QDEL_NULL(left)

/// The two halves come back one after the other, and the later one finds the first.
/obj/structure/brewery/r/world_save_loaded()
	. = ..()
	if(!left)
		var/obj/structure/brewery/l/other = storey_locate_at(/obj/structure/brewery/l, get_step(src, WEST), storey)
		if(other && !other.right)
			left = other
			other.right = src

/obj/structure/brewery/r/apply_material(list/_materials)
	. = ..()
	if(left && left.materials != materials)
		left.apply_material(materials)

/obj/structure/brewery/r/update_icon_state()
	. = ..()
	if(contents.len)
		icon_state = "brewery_r_container"
	else
		icon_state = initial(icon_state)

/obj/structure/brewery/r/process(delta_time)
	if(!contents.len)
		return
	var/datum/reagent/beer = reagents.has_reagent_subtype(/datum/reagent/consumable/ethanol/beer)
	if(beer && beer.volume > 0)
		var/obj/container = contents[1]
		if(container?.reagents)
			var/transferred = min(beer.volume, max(container.reagents.maximum_volume - container.reagents.total_volume, 0))
			if(transferred > 0)
				container.reagents.add_reagent(beer.type, transferred)
				reagents.remove_reagent(beer.type, transferred)
				if(GLOB.fortress)
					GLOB.fortress.add_created_wealth(transferred * 0.5)
					GLOB.fortress.count_reagent_orders(beer.type, transferred)

/obj/structure/brewery/r/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/liftable))
		var/obj/item/liftable/L = I
		if(!istype(L.parent, /obj/structure/barrel) || QDELETED(L.parent))
			return
		if(contents.len)
			to_chat(user, span_warning("There is already a barrel here."))
			return TRUE
		user.dropItemToGround(I)
		L.parent.forceMove(src)
		update_appearance()
	else
		return ..()

/obj/structure/brewery/r/attack_hand(mob/user)
	if(!contents.len)
		to_chat(user, span_warning("There is no barrel here. Pick one up and put it here to catch the drink."))
		return
	if(busy)
		to_chat(user, span_warning("Somebody else is picking it up."))
		return
	var/datum/component/liftable/C = contents[1].GetComponent(/datum/component/liftable)
	if(C)
		C.dragged(contents[1], user, user, forced=TRUE)
	update_appearance()
