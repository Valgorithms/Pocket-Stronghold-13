// Portcullises and floodgates.
//
// Portcullis: a grating of timber and iron in a gateway, raised and dropped by a cord
// (mechanisms.dm). Segments side by side move as one, up to PORTCULLIS_MAX_SPAN of them. Dropped,
// it holds walkers back and lets sight and shots through, so archers can stand behind it. It
// falls hard on whoever stands under it.
//
// Floodgate, after Dwarf Fortress's: water here stands still, so the gate does the flowing. Built
// between open water and ground that was dug up with a shovel or a pickaxe, it lets the water into
// that channel when a cord opens it, tile by tile as far as the digging goes without a break, up to
// FLOODGATE_REACH tiles, and draws it off again when shut. A full channel keeps out whoever
// won't swim, attackers and dwarves alike, and waters the fields beside it. Water is only on the surface.
//
// Art: tools/sprites/create_defences.py.

#define PORTCULLIS_MAX_SPAN 9
#define PORTCULLIS_CRUSH 30
#define FLOODGATE_REACH 80
/// Between one ring of tiles and the next.
#define FLOODGATE_PACE (0.4 SECONDS)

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

// ---- the channel --------------------------------------------------------------------

/// TRUE for ground that was dug up and holds water once it is let in.
/turf/proc/is_dug_up()
	return FALSE

/// Digs the ground up without giving anything.
/turf/proc/set_dug_up()
	return

/turf/open/floor/dirt/is_dug_up()
	return digged_up

/turf/open/floor/dirt/set_dug_up()
	digged_up = TRUE
	icon_state = "soil_dug"

/turf/open/floor/rock/is_dug_up()
	return digged_up

/turf/open/floor/rock/set_dug_up()
	digged_up = TRUE
	icon_state = "stone_dug"

/turf/open/floor/sand/is_dug_up()
	return digged_up

/turf/open/floor/sand/set_dug_up()
	digged_up = TRUE
	icon_state = "sand_dug"

/obj/structure/floodgate
	name = "floodgate"
	desc = "A sluice of heavy boards. Tied with string to a lever or pressure plate, it lets water from beside it into a channel of dug up ground, and draws it off again."
	icon = 'dwarfs/icons/structures/floodgate.dmi'
	icon_state = "floodgate"
	anchored = TRUE
	density = TRUE
	max_integrity = 300
	materials = /datum/material/wood/pine/treated
	works_by_cord = TRUE
	var/open = FALSE
	/// Tiles it has let water into, as offsets "dx,dy", nearest first.
	var/list/channel = list()
	/// Counts the times it was worked, so that a flood under way ends when it is shut.
	var/tmp/worked = 0

/obj/structure/floodgate/build_material_icon(_file, state)
	return apply_palettes(..(), islist(materials) ? materials[PART_PLANKS] : materials)

/obj/structure/floodgate/update_icon_state()
	. = ..()
	icon_state = open ? "floodgate_open" : "floodgate"

/obj/structure/floodgate/examine(mob/user)
	. = ..()
	. += span_notice("It is [open ? "open" : "shut"].")
	if(!source())
		. += span_notice("There is no water beside it.")
	else if(!length(channel) && !length(next_ring(list(get_turf(src)))))
		. += span_notice("There is no channel beside it. Dig up the ground there with a shovel or a pickaxe.")

/// The open water it draws from, or null.
/obj/structure/floodgate/proc/source()
	if(storey_of(src) || !isturf(loc))
		return null
	for(var/dir in GLOB.cardinals)
		var/turf/open/water/W = get_step(src, dir)
		if(istype(W) && !("[W.x - x],[W.y - y]" in channel))
			return W
	return null

/obj/structure/floodgate/cord_pulled(state)
	var/want_open = isnull(state) ? !open : state
	if(want_open == open)
		return FALSE
	open = want_open
	set_density(!open)
	update_appearance()
	show_flick(open ? "floodgate_rising" : "floodgate_falling", src)
	playsound(src, 'sound/effects/stonelock.ogg', 40, TRUE)
	worked++
	if(open)
		INVOKE_ASYNC(src, PROC_REF(flood), worked)
	else
		INVOKE_ASYNC(src, PROC_REF(drain), worked)
	return TRUE

/obj/structure/floodgate/world_save_extra()
	. = ..()
	if(length(channel))
		. = list("channel" = channel)

/obj/structure/floodgate/world_save_extra_loaded(list/extra)
	. = ..()
	for(var/entry in extra["channel"])
		if(istext(entry))
			channel |= entry
	// Saved while the water ran off: go on, once the rest of the world is back.
	if(!open && length(channel))
		addtimer(CALLBACK(src, PROC_REF(drain), worked), 5 SECONDS)

/// The dug up tiles beside those given.
/obj/structure/floodgate/proc/next_ring(list/tiles)
	. = list()
	for(var/turf/T as anything in tiles)
		for(var/dir in GLOB.cardinals)
			var/turf/next = get_step(T, dir)
			if(next?.is_dug_up() && !next.is_blocked_turf(TRUE, storey = 0))
				. |= next

/// Lets the water in. Sleeps between rings.
/obj/structure/floodgate/proc/flood(turn)
	var/turf/open/water/from = source()
	if(!from || from.frozen)
		visible_message(span_notice(from ? "The water behind [src] is frozen." : "No water comes through [src]."))
		return
	playsound(src, 'sound/effects/slosh.ogg', 60, TRUE)
	var/list/ring = list(get_turf(src))
	while(length(channel) < FLOODGATE_REACH)
		ring = next_ring(ring)
		if(!length(ring))
			return
		var/list/wet = list()
		for(var/turf/T as anything in ring)
			if(length(channel) >= FLOODGATE_REACH)
				break
			channel += "[T.x - x],[T.y - y]"
			wet += T.PlaceOnTop(/turf/open/water)
		for(var/turf/T as anything in wet)
			for(var/turf/open/floor/tilled/field in range(1, T))
				field.waterlevel = field.watermax
				field.update_appearance()
		ring = wet
		sleep(FLOODGATE_PACE)
		if(QDELETED(src) || worked != turn)
			return

/// Draws the water off, from the far end. Sleeps on the way.
/obj/structure/floodgate/proc/drain(turn)
	while(length(channel))
		for(var/i in 1 to min(4, length(channel)))
			var/list/xy = splittext(channel[length(channel)], ",")
			channel.len--
			var/turf/T = locate(x + text2num(xy[1]), y + text2num(xy[2]), z)
			if(istype(T, /turf/open/water))
				T = T.ScrapeAway()
				T.set_dug_up()
		sleep(FLOODGATE_PACE)
		if(QDELETED(src) || worked != turn)
			return

/obj/structure/blueprint/floodgate
	name = "floodgate"
	desc = "A sluice that a lever opens, to flood a channel dug from open water. Build it beside the water."
	target_structure = /obj/structure/floodgate
	reqs = list(/obj/item/stack/sheet/planks=5, /obj/item/ingot=1, /obj/item/stack/sheet/string=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 80

#undef PORTCULLIS_MAX_SPAN
#undef PORTCULLIS_CRUSH
#undef FLOODGATE_REACH
#undef FLOODGATE_PACE
