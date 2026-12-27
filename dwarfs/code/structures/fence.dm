/obj/structure/fence
	name = "fence"
	desc = "This is a fence."
	icon_state = "fence-0"
	base_icon_state = "fence"
	smoothing_flags = SMOOTH_BITMASK_SIMPLE
	smoothing_groups = list(SMOOTH_GROUP_FENCE)
	canSmoothWith = list(SMOOTH_GROUP_FENCE)
	anchored = TRUE
	// we want the fences to visually be aligned to north side of the turf
	pixel_z = 7

/obj/structure/fence/Initialize()
	. = ..()

	var/static/list/loc_connections = list(
		COMSIG_ATOM_EXIT = PROC_REF(on_exit),
	)

	AddElement(/datum/element/connect_loc, loc_connections)

/obj/structure/fence/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/// TRUE when the fence is in the way of somebody going in direction: off its tile, or onto it.
/obj/structure/fence/proc/bars(direction, leaving)
	if(leaving)
		return ((smoothing_junction & SOUTH) && (direction & WEST)) || (direction & NORTH)
	return ((smoothing_junction & SOUTH) && (direction & (EAST|WEST))) || (direction & SOUTH)

/obj/structure/fence/proc/on_exit(datum/source, atom/movable/leaving, direction)
	SIGNAL_HANDLER
	if(!same_storey(src, leaving))
		return

	if(bars(direction, TRUE))
		return COMPONENT_ATOM_BLOCK_EXIT

	leaving.Bump(src)

/obj/structure/fence/CanPass(atom/movable/mover, border_dir)
	. = ..()
	if(!.)
		return .
	return !bars(get_dir(mover, src), FALSE)

/obj/structure/fence/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/flashlight/fueled/lantern))
		if(length(contents))
			return ..()
		if(I.loc == user && !user.temporarilyRemoveItemFromInventory(I))
			return
		to_chat(user, span_notice("You place [I] on \the [src]."))
		I.forceMove(src)
		update_appearance(UPDATE_OVERLAYS)
	else
		. = ..()

/obj/structure/fence/attack_hand(mob/user)
	if(length(contents))
		var/obj/item/I = contents[1]
		user.put_in_hands(I)
		update_appearance(UPDATE_OVERLAYS)

/obj/structure/fence/update_overlays()
	. = ..()
	if(length(contents))
		var/obj/item/flashlight/F = contents[1]
		var/icon/I = F.build_material_icon('dwarfs/icons/structures/fence_decoration.dmi', "[src::base_icon_state]_lamp[F.on ? "_on" : ""]")
		. += I

/obj/structure/fence/wooden
	name = "wooden fence"
	icon = 'dwarfs/icons/structures/wooden_fence.dmi'
	icon_state = "wood_fence-0"
	base_icon_state = "wood_fence"
	max_integrity = 100
	materials = /datum/material/wood/treated

/obj/structure/fence/stone
	name = "stone fence"
	icon = 'dwarfs/icons/structures/stone_fence.dmi'
	icon_state = "stone_fence-0"
	base_icon_state = "stone_fence"
	max_integrity = 150
	materials = /datum/material/stone

/obj/structure/gate
	name = "fence gate"
	desc = "A way to move in and out of a fenced area."
	icon = 'dwarfs/icons/structures/gates.dmi'
	icon_state = "gate"
	pixel_w = -16
	pixel_z = -12
	anchored = TRUE
	smoothing_groups = list(SMOOTH_GROUP_FENCE)
	var/open = FALSE
	var/obj/effect/gate_leaf/lower_gate
	var/soundOpen
	var/soundClose

/obj/structure/gate/Initialize()
	. = ..()

	var/static/list/loc_connections = list(
		COMSIG_ATOM_EXIT = PROC_REF(on_exit),
	)

	AddElement(/datum/element/connect_loc, loc_connections)

	lower_gate = new
	lower_gate.gate = src
	lower_gate.icon_state = "[src::icon_state]_l_open"

/obj/structure/gate/Destroy()
	if(lower_gate)
		vis_contents -= lower_gate
		lower_gate.gate = null
		QDEL_NULL(lower_gate)
	return ..()

/// The half of an open gate that hangs in front of whoever walks through it.
/obj/effect/gate_leaf
	vis_flags = VIS_INHERIT_DIR|VIS_INHERIT_ICON|VIS_INHERIT_PLANE|VIS_INHERIT_ID
	layer = ABOVE_MOB_LAYER
	var/obj/structure/gate/gate

/// How it looks by itself, for the browser page, which doesn't draw what hangs on a thing.
/obj/effect/gate_leaf/proc/alone(state = icon_state)
	var/image/look = new(gate)
	look.icon_state = state
	look.layer = layer
	look.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	return look

/// TRUE when the gate is in the way of somebody going in direction: off its tile, or onto
/// it. An open one still can't be walked through sideways.
/obj/structure/gate/proc/bars(direction, leaving)
	if(dir & (EAST|WEST))
		if(direction & (NORTH|SOUTH))
			return open || !leaving || (direction & NORTH)
		return !open && !leaving
	return !open && (direction & (leaving ? NORTH : SOUTH))

/obj/structure/gate/proc/on_exit(datum/source, atom/movable/leaving, direction)
	SIGNAL_HANDLER
	if(!same_storey(src, leaving))
		return

	if(open)
		if((dir & (EAST|WEST)) && (direction & (NORTH|SOUTH)))
			return COMPONENT_ATOM_BLOCK_EXIT
		leaving.Bump(src)
		return

	if(direction & NORTH)
		return COMPONENT_ATOM_BLOCK_EXIT

	leaving.Bump(src)

/obj/structure/gate/CanPass(atom/movable/mover, border_dir)
	. = ..()
	if(!.)
		return .

	if((dir & (EAST|WEST)) && (border_dir & (NORTH|SOUTH)))
		return FALSE

	if(open)
		return TRUE

	var/direction = get_dir(mover, src)
	if((dir & (EAST|WEST)) && (direction & (EAST|WEST)))
		return FALSE
	else if((dir & (NORTH|SOUTH)) && (direction & SOUTH))
		return FALSE

	return TRUE


/// Returns TRUE if successfull. FALSE otherwise
/obj/structure/gate/proc/toggle_open()
	// block closing for west/east facing gates
	var/turf/T = get_turf(src)
	if(open && (dir & (WEST|EAST)) && T?.is_blocked_turf(FALSE, storey = storey))
		return FALSE
	open = !open
	icon_state = "[src::icon_state][open ? "_open" : ""]"
	show_flick("[src::icon_state][open ? "_opening" : "_closing"]", src)
	playsound(src, open ? soundOpen : soundClose, 60, TRUE)
	if(open)
		vis_contents += lower_gate
		show_flick("[src::icon_state]_l_opening", lower_gate)
		storey_hung_changed(src)
	else
		vis_contents -= lower_gate
	return TRUE

/// A save keeps that the gate stood open, not its lower half, which is drawn apart from it.
/obj/structure/gate/world_save_loaded()
	. = ..()
	if(open)
		vis_contents |= lower_gate
		storey_hung_changed(src)

/obj/structure/gate/attack_hand(mob/user)
	. = ..()
	if(!toggle_open())
		to_chat(user, span_warning("Cannot [open ? "close" : "open"] \the [src]."))
		return
	to_chat(user, span_notice("You [open ? "open" : "close"] \the [src]."))

/obj/structure/gate/wooden
	name = "wooden fence gate"
	icon_state = "wooden_gate"
	materials = /datum/material/wood/treated
	soundOpen = 'dwarfs/sounds/structures/gates/wooden_open.ogg'
	soundClose = 'dwarfs/sounds/structures/gates/wooden_close.ogg'

/obj/structure/gate/wooden/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/gate/stone
	name = "stone fence gate"
	icon_state = "stone_gate"
	materials = list(PART_STONE=/datum/material/stone, PART_INGOT=/datum/material/iron)
	soundOpen = 'dwarfs/sounds/structures/gates/metal_open.ogg'
	soundClose = 'dwarfs/sounds/structures/gates/metal_close.ogg'

/obj/structure/gate/stone/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_STONE], materials[PART_INGOT]))
