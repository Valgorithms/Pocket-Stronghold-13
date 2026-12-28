// Murder holes: an opening in a floor over a gateway or hall below.
//
// People stand on the rim, but anything dropped through it lands on the tile
// under it and hits whoever is there, and a container emptied through it
// splashes them. The tile under the hole shows through it.
//
// "Under it" is murder_hole_drop_turf(): the same x and y one level down.
// When the fortress moves to storeys, only that proc and the view change: the
// hole will drop to the storey under it on its own tile, as Civ13's does.

#define MURDER_HOLE_POUR 30

/// The tile things dropped or poured through a murder hole at T on storey land on, or null.
/// On a storey map that is T itself, one storey down (murder_hole_drop_storey()).
/proc/murder_hole_drop_turf(turf/T, storey = 0)
	if(!T)
		return null
	if(storey_map())
		return storey_walkable(T, storey - 1) ? T : null
	var/turf/below = SSmapping.get_turf_below(T)
	if(!below || isclosedturf(below))
		return null
	return below

/obj/structure/murder_hole
	name = "murder hole"
	desc = "An opening in the floor over the level below. Drop stones or anything heavy through it, or empty a container through it, onto whoever stands underneath."
	icon = 'dwarfs/icons/structures/fortification.dmi'
	icon_state = "murder_hole_rim"
	anchored = TRUE
	density = FALSE
	layer = LOW_OBJ_LAYER
	materials = /datum/material/stone
	/// Draws the tile below inside the rim
	var/obj/effect/abstract/murder_hole_view/view

/obj/effect/abstract/murder_hole_view
	vis_flags = VIS_INHERIT_PLANE | VIS_INHERIT_ID | VIS_UNDERLAY
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT

/obj/structure/murder_hole/Initialize(mapload)
	. = ..()
	show_below()

/obj/structure/murder_hole/Destroy()
	if(view)
		vis_contents -= view
		QDEL_NULL(view)
	return ..()

/// Shows the tile under the hole inside its rim.
/obj/structure/murder_hole/proc/show_below()
	var/turf/below = murder_hole_drop_turf(get_turf(src), storey)
	if(!below || view || storey_map())
		return
	view = new
	view.vis_contents += below
	vis_contents += view

/obj/structure/murder_hole/examine(mob/user)
	. = ..()
	var/turf/below = murder_hole_drop_turf(get_turf(src), storey)
	if(!below)
		. += "<br>There is nothing open under it."
	else
		var/list/names = list()
		for(var/mob/living/L as anything in murder_hole_victims(below))
			names += L.name
		. += "<br>[names.len ? "Below it you see [english_list(names)]." : "Nobody stands below it."]"

/obj/structure/murder_hole/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	var/turf/below = murder_hole_drop_turf(get_turf(src), storey)
	if(!below)
		to_chat(user, span_warning("There is nothing open under [src]."))
		return
	if(I.is_drainable() && I.reagents?.total_volume)
		pour(I, user, below)
		return
	if(I.tool_behaviour == TOOL_BUILDER_HAMMER)
		return ..()
	drop(I, user, below)

/// Empties up to MURDER_HOLE_POUR units of I's contents onto below and everyone there.
/// The living under this hole on below: on a storey map only those on the storey under it.
/obj/structure/murder_hole/proc/murder_hole_victims(turf/below)
	. = list()
	for(var/mob/living/L in below)
		if(!storey_map() || L.storey == storey - 1)
			. += L

/obj/structure/murder_hole/proc/pour(obj/item/I, mob/living/user, turf/below)
	var/amount = min(I.reagents.total_volume, MURDER_HOLE_POUR)
	var/fraction = amount / I.reagents.total_volume
	user.visible_message(span_warning("[user] pours [I] through [src]!"), span_warning("You pour [I] through [src]."))
	for(var/mob/living/L as anything in murder_hole_victims(below))
		I.reagents.expose(L, TOUCH, fraction)
		to_chat(L, span_userdanger("Something pours down on you from above!"))
	var/obj/effect/temp_visual/pouring/stream = storey_new(/obj/effect/temp_visual/pouring, below, storey_map() ? storey - 1 : 0)
	stream.icon_state = "fall"
	stream.color = mix_color_from_reagents(I.reagents.reagent_list)
	I.reagents.expose(below, TOUCH, fraction)
	I.reagents.remove_any(amount)
	playsound(below, 'sound/effects/slosh.ogg', 50, TRUE)

/// Drops I through the hole onto below, hitting whoever stands there.
/obj/structure/murder_hole/proc/drop(obj/item/I, mob/living/user, turf/below)
	if(!user.transferItemToLoc(I, below))
		return
	if(storey_map())
		I.set_storey(storey - 1)
	I.come_from(0, 48, 3, 0)
	user.visible_message(span_warning("[user] drops [I] through [src]!"), span_warning("You drop [I] through [src]."))
	var/damage = I.throwforce + I.w_class * 3
	for(var/mob/living/L as anything in murder_hole_victims(below))
		if(L.stat == DEAD)
			continue
		L.apply_damage(damage, BRUTE, BODY_ZONE_HEAD, L.run_armor_check(BODY_ZONE_HEAD, BLUNT))
		if(I.w_class >= WEIGHT_CLASS_BULKY)
			L.Knockdown(2 SECONDS)
		to_chat(L, span_userdanger("[I] falls on you from above!"))
		break // it hits one of them
	playsound(below, 'sound/effects/break_stone.ogg', 50, TRUE)

/obj/structure/blueprint/murder_hole
	name = "murder hole"
	desc = "An opening in the floor to drop and pour things on the level below. Build it over an open tile."
	target_structure = /obj/structure/murder_hole
	reqs = list(/obj/item/stack/sheet/stone=3)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 60

/obj/structure/blueprint/murder_hole/can_build(mob/user)
	. = ..()
	if(. && !murder_hole_drop_turf(get_turf(src), storey))
		to_chat(user, span_warning("[src] must be over an open tile on the level below."))
		return FALSE

#undef MURDER_HOLE_POUR
