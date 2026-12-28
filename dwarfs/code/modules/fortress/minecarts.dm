// Minecarts (Fortress Mode), after Dwarf Fortress.
//
// - Track (/obj/structure/minecart_track) is laid tile by tile from a blueprint. Each
//   piece joins the track beside it on the same storey and shows straight, bend or junction.
// - A minecart (/obj/structure/minecart) holds up to MINECART_CAPACITY items: click it
//   with an item to load it, with an empty hand to take the last one out.
// - Alt-click it from behind to push it: it rolls along the track away from you,
//   following bends, until the track ends, something blocks it, or it reaches a stop.
// - A track stop (a track piece with stop set, from its own blueprint) halts carts; a
//   dumping stop tips the load out on the tile past it, in the direction of travel.
//
// Sprites: rails and cart from Civ13's trains.dmi; bends and junctions are drawn from the
// rails by tools/sprites/create_track_joins.py, the cart from the side, rolling and tipping by
// tools/sprites/create_rolling.py.

#define MINECART_CAPACITY 30
#define MINECART_STEP_DELAY 2
#define MINECART_MAX_STEPS 200

/obj/structure/minecart_track
	name = "minecart track"
	desc = "Iron rails on wooden sleepers. Push a minecart along them."
	icon = 'dwarfs/icons/structures/minecart.dmi'
	icon_state = "rails"
	anchored = TRUE
	density = FALSE
	layer = LOW_OBJ_LAYER
	materials = /datum/material/iron
	/// 0 = plain track, 1 = stop, 2 = dumping stop.
	var/stop = 0

/obj/structure/minecart_track/Initialize(mapload)
	. = ..()
	update_track()
	for(var/direction in GLOB.cardinals)
		var/obj/structure/minecart_track/next = track_at(get_step(src, direction), storey)
		next?.update_track()

/obj/structure/minecart_track/Destroy()
	var/turf/T = loc
	. = ..()
	for(var/direction in GLOB.cardinals)
		var/obj/structure/minecart_track/next = track_at(get_step(T, direction), storey)
		if(next && !QDELETED(next))
			next.update_track()

/obj/structure/minecart_track/examine(mob/user)
	. = ..()
	if(stop == 1)
		. += span_notice("It is a track stop: carts halt here.")
	else if(stop == 2)
		. += span_notice("It is a dumping stop: carts halt here and tip their load out ahead.")

/// The track on T (on storey), or null.
/proc/track_at(turf/T, storey = 0)
	if(!T)
		return null
	for(var/obj/structure/minecart_track/track in T)
		if(track.storey == storey && !QDELETED(track))
			return track
	return null

/// Directions in which this track joins other track.
/obj/structure/minecart_track/proc/connections()
	. = list()
	for(var/direction in GLOB.cardinals)
		if(track_at(get_step(src, direction), storey))
			. += direction

/obj/structure/minecart_track/proc/update_track()
	var/list/dirs = connections()
	var/has_n = (NORTH in dirs)
	var/has_s = (SOUTH in dirs)
	var/has_e = (EAST in dirs)
	var/has_w = (WEST in dirs)
	icon_state = "rails"
	dir = NORTH
	if(length(dirs) == 4)
		icon_state = "cross"
	else if(length(dirs) == 3)
		// A straight run, with a branch to the side across from the one that has no track.
		icon_state = "tee_[!has_n ? "s" : (!has_s ? "n" : (!has_e ? "w" : "e"))]"
	else if(length(dirs) == 2 && (has_n || has_s) && (has_e || has_w))
		icon_state = "corner_[has_n ? "n" : "s"][has_e ? "e" : "w"]"
	else if((has_e || has_w) && !has_n && !has_s)
		dir = EAST
	color = stop == 2 ? "#ff9060" : (stop == 1 ? "#ffd060" : null)

/obj/structure/minecart_track/stop
	name = "track stop"
	stop = 1

/obj/structure/minecart_track/stop/dump
	name = "dumping stop"
	stop = 2

/obj/structure/minecart
	name = "minecart"
	desc = "A wheeled iron tub for hauling ore and goods along a track."
	icon = 'dwarfs/icons/structures/minecart.dmi'
	icon_state = "minecart"
	density = TRUE
	anchored = FALSE
	materials = /datum/material/iron
	var/rolling = FALSE

/// It stands along the track it is put on.
/obj/structure/minecart/Initialize(mapload)
	. = ..()
	var/obj/structure/minecart_track/track = track_at(get_turf(src), storey_of(src))
	if(track?.dir == EAST)
		setDir(EAST)

/obj/structure/minecart/examine(mob/user)
	. = ..()
	. += span_notice("It holds [length(contents)] of [MINECART_CAPACITY] things. Alt-click to push it along the track.")

/obj/structure/minecart/update_icon_state()
	icon_state = length(contents) ? "minecart_full" : "minecart"
	return ..()

/obj/structure/minecart/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	if(length(contents) >= MINECART_CAPACITY)
		to_chat(user, span_warning("[src] is full."))
		return TRUE
	if(!user.transferItemToLoc(I, src))
		return TRUE
	update_appearance()
	to_chat(user, span_notice("You load [I] into [src]."))
	return TRUE

/obj/structure/minecart/attack_hand(mob/living/user, list/modifiers)
	. = ..()
	if(. || !length(contents))
		return
	var/obj/item/I = contents[length(contents)]
	I.forceMove(get_turf(src))
	if(!user.put_in_hands(I) && storey_of(src))
		I.set_storey(storey_of(src))
	update_appearance()
	return TRUE

/obj/structure/minecart/AltClick(mob/user)
	. = ..()
	if(!isliving(user) || !user.Adjacent(src) || !same_storey(user, src) || user.incapacitated())
		return
	var/direction = get_dir(user, src)
	if(!(direction in GLOB.cardinals))
		to_chat(user, span_warning("Stand straight behind [src] to push it."))
		return
	if(!track_at(get_turf(src), storey_of(src)))
		to_chat(user, span_warning("[src] is not on a track."))
		return
	user.visible_message(span_notice("[user] pushes [src]."), span_notice("You push [src]."))
	if(!user.buckled)
		user.setDir(direction)
	user.limb_act("shove")
	INVOKE_ASYNC(src, PROC_REF(roll_along), direction)

/// The direction to roll on from track in direction, or null when the cart must stop.
/obj/structure/minecart/proc/next_direction(obj/structure/minecart_track/track, direction)
	var/list/dirs = track.connections()
	if(direction in dirs)
		return direction
	var/list/turns = dirs - REVERSE_DIR(direction)
	return length(turns) == 1 ? turns[1] : null

/// Rolls along the track starting in direction. Returns how many tiles it went.
/obj/structure/minecart/proc/roll_along(direction, delay = MINECART_STEP_DELAY)
	if(rolling)
		return 0
	rolling = TRUE
	. = 0
	if(delay)
		set_glide_size(DELAY_TO_GLIDE_SIZE(delay))
	var/storey = storey_of(src)
	while(. < MINECART_MAX_STEPS && !QDELETED(src) && isturf(loc))
		var/obj/structure/minecart_track/here = track_at(get_turf(src), storey)
		if(!here)
			break
		if(. && here.stop)
			if(here.stop == 2)
				dump(direction)
			break
		direction = next_direction(here, direction)
		if(!direction)
			break
		var/turf/next = get_step(src, direction)
		if(!track_at(next, storey) || !Move(next, direction))
			break
		.++
		if(delay)
			sleep(delay)
	rolling = FALSE

/// Tips the load out on the tile past the cart in direction.
/obj/structure/minecart/proc/dump(direction)
	var/own_storey = storey_of(src)
	var/turf/T = get_step(src, direction)
	if(!T || (own_storey ? !storey_walkable(T, own_storey) : isclosedturf(T)))
		T = get_turf(src)
	setDir(direction)
	var/dx = (x - T.x) * world.icon_size
	var/dy = (y - T.y) * world.icon_size
	for(var/obj/item/I in contents.Copy())
		I.forceMove(T)
		if(own_storey)
			I.set_storey(own_storey)
		// It slides out over the rim as the tub goes over.
		I.come_from(dx * 0.6, dy * 0.6 + 6, rand(3, 5), 3, rand(2, 5))
	update_appearance()
	show_flick("minecart_tipping", src)
	visible_message(span_notice("[src] tips its load out."))

/obj/structure/blueprint/minecart_track
	name = "minecart track"
	desc = "A tile of track for minecarts."
	target_structure = /obj/structure/minecart_track
	reqs = list(/obj/item/ingot=1, /obj/item/stack/sheet/planks=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 20

/obj/structure/blueprint/minecart_track_stop
	name = "track stop"
	desc = "Track where minecarts halt."
	target_structure = /obj/structure/minecart_track/stop
	reqs = list(/obj/item/ingot=1, /obj/item/stack/sheet/planks=2)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 30

/obj/structure/blueprint/minecart_dump_stop
	name = "dumping stop"
	desc = "Track where minecarts halt and tip their load out ahead."
	target_structure = /obj/structure/minecart_track/stop/dump
	reqs = list(/obj/item/ingot=1, /obj/item/stack/sheet/planks=2)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 30

/obj/structure/blueprint/minecart
	name = "minecart"
	desc = "A wheeled iron tub for the track."
	target_structure = /obj/structure/minecart
	reqs = list(/obj/item/ingot=3, /obj/item/stack/sheet/planks=2)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 40

#undef MINECART_CAPACITY
#undef MINECART_STEP_DELAY
#undef MINECART_MAX_STEPS
