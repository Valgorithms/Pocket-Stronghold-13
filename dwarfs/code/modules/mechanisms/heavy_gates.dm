// Portcullises and floodgates.
//
// Portcullis: a grating of timber and iron in a gateway, raised and dropped by a cord
// (mechanisms.dm). Segments side by side move as one, up to PORTCULLIS_MAX_SPAN of them. Dropped,
// it holds walkers back and lets sight and shots through, so archers can stand behind it. It
// falls hard on whoever stands under it.
//
// Floodgate, after Dwarf Fortress's: a piece of channel that a cord opens and shuts. Shut it holds
// water and magma back from either side; open they run through it (liquids/liquid_flow.dm).
//
// Art: tools/sprites/create_defences.py.

#define PORTCULLIS_MAX_SPAN 9
#define PORTCULLIS_CRUSH 30

/obj/structure/portcullis
	name = "portcullis"
	desc = "A grating of heavy timber shod with iron, hung over a gateway. A lever or pressure plate tied to it with string raises and drops it; segments side by side move together. Sight and shots pass through it."
	icon = 'dwarfs/icons/structures/portcullis.dmi'
	icon_state = "shut"
	anchored = TRUE
	density = FALSE
	layer = ABOVE_MOB_LAYER
	max_integrity = 500
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron)
	works_by_cord = TRUE
	var/raised = TRUE

/obj/structure/portcullis/build_material_icon(_file, state)
	return apply_palettes(..(), materials[PART_PLANKS])

/obj/structure/portcullis/Initialize(mapload)
	. = ..()
	fit_in()

/obj/structure/portcullis/Destroy()
	var/turf/here = loc
	var/own_storey = storey
	. = ..()
	for(var/dir in GLOB.cardinals)
		var/obj/structure/portcullis/beside = storey_locate_at(/obj/structure/portcullis, get_step(here, dir), own_storey)
		beside?.update_appearance()

/obj/structure/portcullis/set_storey(new_storey)
	. = ..()
	fit_in()

/// Redraws this segment and those beside it.
/obj/structure/portcullis/proc/fit_in()
	update_appearance()
	for(var/dir in GLOB.cardinals)
		var/obj/structure/portcullis/next = beside(dir)
		next?.update_appearance()

/// The segment on the next tile, or null.
/obj/structure/portcullis/proc/beside(dir)
	RETURN_TYPE(/obj/structure/portcullis)
	return isturf(loc) ? storey_locate_at(/obj/structure/portcullis, get_step(src, dir), storey) : null

/// What the picture ends in: the place in a row that runs west to east (w, c, e) or north to south (n, m, s).
/obj/structure/portcullis/proc/place()
	var/west = !!beside(WEST)
	var/east = !!beside(EAST)
	if(west || east)
		return west && east ? "_c" : east ? "_w" : "_e"
	var/north = !!beside(NORTH)
	var/south = !!beside(SOUTH)
	if(north || south)
		return north && south ? "_m" : south ? "_n" : "_s"
	// Alone in a gateway through a wall that runs north and south.
	if(walled(NORTH) && walled(SOUTH) && !walled(WEST) && !walled(EAST))
		return "_m"
	return ""

/obj/structure/portcullis/proc/walled(dir)
	var/turf/T = isturf(loc) ? get_step(src, dir) : null
	return T && !storey_walkable(T, storey)

/obj/structure/portcullis/update_icon_state()
	. = ..()
	icon_state = "[raised ? "open" : "shut"][place()]"

/obj/structure/portcullis/examine(mob/user)
	. = ..()
	. += span_notice("It is [raised ? "raised" : "down"].")

/obj/structure/portcullis/attack_hand(mob/living/user)
	. = ..()
	if(.)
		return
	to_chat(user, span_notice("It is too heavy to lift by hand. Tie a cord to it from a lever or a pressure plate."))
	return TRUE

/// Every segment that moves with this one.
/obj/structure/portcullis/proc/span()
	. = list(src)
	for(var/i = 1, i <= length(.) && length(.) < PORTCULLIS_MAX_SPAN, i++)
		var/obj/structure/portcullis/here = .[i]
		for(var/dir in GLOB.cardinals)
			var/obj/structure/portcullis/next = here.beside(dir)
			if(next && next.raised == raised && !(next in .) && length(.) < PORTCULLIS_MAX_SPAN)
				. += next

/obj/structure/portcullis/cord_pulled(state)
	var/want_raised = isnull(state) ? !raised : state
	if(want_raised == raised)
		return FALSE
	for(var/obj/structure/portcullis/segment as anything in span())
		segment.set_raised(want_raised)
	playsound(src, raised ? 'sound/effects/stonelock.ogg' : 'sound/effects/bang.ogg', 60, TRUE)
	visible_message(span_warning("[src] [raised ? "rattles up on its chains" : "drops with a crash"]."))
	return TRUE

/obj/structure/portcullis/proc/set_raised(new_raised)
	raised = new_raised
	set_density(!raised)
	update_appearance()
	show_flick("[raised ? "rising" : "falling"][place()]", src)
	if(raised)
		return
	for(var/mob/living/L in loc) // any storey: checked below
		if(L.stat == DEAD || !same_storey(src, L))
			continue
		var/zone = pick(BODY_ZONE_HEAD, BODY_ZONE_CHEST, BODY_ZONE_L_ARM, BODY_ZONE_R_ARM)
		L.visible_message(span_danger("[src] comes down on [L]!"), span_userdanger("[src] comes down on you!"))
		L.apply_damage(PORTCULLIS_CRUSH, BRUTE, zone, L.run_armor_check(zone, BLUNT, silent = TRUE))
		L.Knockdown(3 SECONDS)

/obj/structure/portcullis/CanAllowThrough(atom/movable/mover, border_dir)
	. = ..()
	if(isprojectile(mover))
		return TRUE

/obj/structure/blueprint/portcullis
	name = "portcullis"
	desc = "A heavy grating that a lever raises and drops in a gateway. Archers can shoot through it."
	target_structure = /obj/structure/portcullis
	reqs = list(/obj/item/stack/sheet/planks=3, /obj/item/ingot=2, /obj/item/stack/sheet/string=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 80

// ---- the floodgate -------------------------------------------------------------------

/obj/structure/floodgate
	name = "floodgate"
	desc = "A sluice of heavy boards. Tied with string to a lever or pressure plate, it opens and shuts. Shut, no water or magma gets past it."
	icon = 'dwarfs/icons/structures/floodgate.dmi'
	icon_state = "floodgate"
	anchored = TRUE
	density = TRUE
	max_integrity = 300
	materials = /datum/material/wood/pine/treated
	works_by_cord = TRUE
	var/open = FALSE
	/// From saves of when the gate itself filled the channel: the tiles of lake it made, as offsets "dx,dy".
	var/tmp/list/old_channel

/obj/structure/floodgate/Initialize(mapload)
	. = ..()
	liquid_ground_changed(loc, storey)

/obj/structure/floodgate/Destroy()
	var/turf/here = loc
	. = ..()
	liquid_ground_changed(here, storey)

/obj/structure/floodgate/holds_back_liquid()
	return !open

/obj/structure/floodgate/build_material_icon(_file, state)
	return apply_palettes(..(), islist(materials) ? materials[PART_PLANKS] : materials)

/obj/structure/floodgate/update_icon_state()
	. = ..()
	icon_state = open ? "floodgate_open" : "floodgate"

/obj/structure/floodgate/examine(mob/user)
	. = ..()
	. += span_notice("It is [open ? "open" : "shut"].")
	var/wet = FALSE
	var/low = FALSE
	for(var/dir in GLOB.cardinals)
		var/turf/T = get_step(src, dir)
		wet ||= !!liquid_covers(T, storey, 1)
		low ||= liquid_open(T, storey) && !liquid_source_at(T, storey) && !!liquid_ground(T, storey)
	if(!wet)
		. += span_notice("Nothing stands behind it. Build it beside water, or lead a channel to it.")
	else if(!low)
		. += span_notice("There is no channel beside it. Dig one with a pickaxe, or a shovel in soil.")

/obj/structure/floodgate/cord_pulled(state)
	var/want_open = isnull(state) ? !open : state
	if(want_open == open)
		return FALSE
	open = want_open
	set_density(!open)
	update_appearance()
	show_flick(open ? "floodgate_rising" : "floodgate_falling", src)
	playsound(src, 'sound/effects/stonelock.ogg', 40, TRUE)
	if(open)
		for(var/dir in GLOB.cardinals)
			if(liquid_covers(get_step(src, dir), storey))
				playsound(src, 'sound/effects/slosh.ogg', 60, TRUE)
				break
	liquid_ground_changed(loc, storey)
	return TRUE

/obj/structure/floodgate/world_save_extra_loaded(list/extra)
	. = ..()
	old_channel = extra["channel"]
	if(length(old_channel)) // once the rest of the world is back
		addtimer(CALLBACK(src, PROC_REF(free_old_channel)), 5 SECONDS)

/// Turns the tiles of lake that a gate made in older saves back into a channel, with loose water in it.
/obj/structure/floodgate/proc/free_old_channel()
	var/list/wet = list()
	for(var/entry in old_channel)
		var/list/xy = istext(entry) ? splittext(entry, ",") : null
		var/turf/T = length(xy) == 2 ? locate(x + text2num(xy[1]), y + text2num(xy[2]), z) : null
		if(istype(T, /turf/open/water))
			T = T.ScrapeAway()
			T.set_dug_up()
			wet += T
	old_channel = null
	for(var/turf/T as anything in wet)
		liquid_give(T, 0, LIQUID_WATER, LIQUID_FULL)
	liquid_ground_changed(loc, storey)

/obj/structure/blueprint/floodgate
	name = "floodgate"
	desc = "A sluice that a lever opens and shuts. It holds back water or magma in a channel."
	target_structure = /obj/structure/floodgate
	reqs = list(/obj/item/stack/sheet/planks=5, /obj/item/ingot=1, /obj/item/stack/sheet/string=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 80

#undef PORTCULLIS_MAX_SPAN
#undef PORTCULLIS_CRUSH
