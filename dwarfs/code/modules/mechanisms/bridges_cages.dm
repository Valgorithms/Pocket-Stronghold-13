// Drawbridges and cage traps, after Dwarf Fortress.
//
// Drawbridge: a timber span, built lowered, that a lever or pressure plate raises
// into a wall and lowers again (mechanisms.dm). Segments side by side move as one
// bridge, up to DRAWBRIDGE_MAX_SPAN of them, so one cord works the whole span.
// A lowered bridge can be walked on, even over open air: build a lattice there
// first and the bridge takes its place. Raised, it blocks the way and the sight,
// and throws whatever stood on it aside.
//
// Cage trap: a set cage that snaps shut on the first creature to step in that is
// neither a dwarf of the fortress nor its guest or tame animal. Megabeasts and forgotten beasts are too big for it.
// The captive stays inside until a dwarf releases it, or tames it if it is an
// animal. An empty sprung cage is set again with an empty hand.
//
// Art: the cage is drawn by tools/sprites/create_cage.py, the bridge by create_workings.py.

#define DRAWBRIDGE_MAX_SPAN 12
#define DRAWBRIDGE_FLING_RANGE 3
#define CAGE_RESET_TIME (3 SECONDS)
#define CAGE_TAME_TIME (10 SECONDS)
/// How long the gate takes to fall: the frames of "front_closing" in cage.dmi.
#define CAGE_SNAP_TIME 3
/// How far the cage's floor lies above the bottom of the tile, in pixels.
#define CAGE_FLOOR_HEIGHT 3
/// Captives with a picture wider than a tile are drawn this wide, crouched to fit behind the bars.
#define CAGE_CAPTIVE_WIDTH 40

/obj/structure/drawbridge
	name = "drawbridge"
	desc = "A span of heavy timber on chains. A lever or pressure plate tied to it with string raises it into a wall and lowers it again; segments side by side move together."
	icon = 'dwarfs/icons/structures/drawbridge.dmi'
	icon_state = "lowered"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = LOW_OBJ_LAYER
	obj_flags = CAN_BE_HIT | BLOCK_Z_IN_UP | BLOCK_Z_OUT_DOWN
	flags_cavein = CAVEIN_IGNORE
	materials = /datum/material/wood/pine/treated
	// A lowered bridge is a floor of its storey on a storey map (dwarfs/code/modules/storeys/storey_build.dm).
	storey_floor = TRUE
	var/raised = FALSE

/obj/structure/drawbridge/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/drawbridge/Initialize(mapload)
	. = ..()
	storey_floor_sync()
	// The bridge takes the place of the lattice it was built on.
	for(var/obj/structure/lattice/L in loc)
		if(same_storey(src, L))
			qdel(L)

/obj/structure/drawbridge/Destroy()
	storey_floor = FALSE
	storey_floor_sync()
	return ..()

/obj/structure/drawbridge/update_icon_state()
	. = ..()
	icon_state = raised ? "raised" : "lowered"

/obj/structure/drawbridge/examine(mob/user)
	. = ..()
	. += span_notice("It is [raised ? "raised" : "lowered"].")

/// Every segment of this bridge: this one and the lowered or raised segments joined to it side by side.
/obj/structure/drawbridge/proc/span()
	. = list(src)
	var/list/queue = list(src)
	while(length(queue) && length(.) < DRAWBRIDGE_MAX_SPAN)
		var/obj/structure/drawbridge/here = queue[1]
		queue.Cut(1, 2)
		for(var/dir in GLOB.cardinals)
			var/turf/T = get_step(here, dir)
			for(var/obj/structure/drawbridge/next in T)
				if(next.raised == raised && same_storey(src, next) && !(next in .) && length(.) < DRAWBRIDGE_MAX_SPAN)
					. += next
					queue += next

/// Raises or lowers the whole span. state TRUE lowers, FALSE raises, null turns it. Returns TRUE if it moved.
/obj/structure/drawbridge/proc/work(state)
	var/want_raised = isnull(state) ? !raised : !state
	if(want_raised == raised)
		return FALSE
	for(var/obj/structure/drawbridge/segment as anything in span())
		segment.set_raised(want_raised)
	playsound(src, 'sound/effects/break_stone.ogg', 50, TRUE)
	visible_message(span_warning("[src] [want_raised ? "swings up with a rattle of chains" : "crashes down"]!"))
	return TRUE

/obj/structure/drawbridge/proc/set_raised(new_raised)
	raised = new_raised
	set_density(raised)
	set_opacity(raised)
	layer = raised ? ABOVE_MOB_LAYER : LOW_OBJ_LAYER
	update_appearance()
	show_flick(raised ? "raising" : "lowering", src)
	storey_floor = !raised
	storey_floor_sync()
	if(raised)
		obj_flags &= ~(BLOCK_Z_IN_UP | BLOCK_Z_OUT_DOWN)
		fling_off()
	else
		obj_flags |= BLOCK_Z_IN_UP | BLOCK_Z_OUT_DOWN

/// A save keeps whether the bridge was raised, not that a raised bridge blocks the sight.
/obj/structure/drawbridge/world_save_loaded()
	. = ..()
	set_opacity(raised)
	storey_floor_sync()

/// Throws whatever stood on the bridge to an open side.
/obj/structure/drawbridge/proc/fling_off()
	if(!loc)
		return
	var/own_storey = storey_of(src)
	var/list/sides = list()
	var/list/fallback_sides = list()
	for(var/dir in GLOB.cardinals)
		var/turf/T = get_step(src, dir)
		if(T && storey_walkable(T, own_storey) && !T.is_blocked_turf(TRUE, storey = own_storey))
			if(!storey_locate_at(/obj/structure/drawbridge, T, own_storey))
				sides += dir
			else
				fallback_sides += dir
	var/list/escape_dirs = length(sides) ? sides : fallback_sides
	for(var/atom/movable/AM as anything in loc.contents.Copy())
		if(QDELETED(AM) || AM == src || AM.anchored || (!isliving(AM) && !isitem(AM)) || !same_storey(AM, src))
			continue
		if(!length(escape_dirs))
			if(isliving(AM))
				var/mob/living/L = AM
				L.Knockdown(2 SECONDS)
				to_chat(L, span_userdanger("The bridge rears up beneath you!"))
			continue
		var/dir = pick(escape_dirs)
		var/turf/target = get_ranged_target_turf(src, dir, DRAWBRIDGE_FLING_RANGE)
		var/turf/first = get_step(src, dir)
		if(first)
			AM.forceMove(first)
		if(isliving(AM))
			var/mob/living/L = AM
			L.Knockdown(2 SECONDS)
			to_chat(L, span_userdanger("The bridge rears up and throws you off!"))
		AM.throw_at(target, DRAWBRIDGE_FLING_RANGE - 1, 2)

/obj/structure/drawbridge/CanAllowThrough(atom/movable/mover, border_dir)
	. = ..()
	if(!raised)
		return TRUE

/obj/structure/blueprint/drawbridge
	name = "drawbridge"
	desc = "A timber span that a lever raises into a wall. Build a lattice first to span open air."
	target_structure = /obj/structure/drawbridge
	reqs = list(/obj/item/stack/sheet/planks=4, /obj/item/ingot=1, /obj/item/stack/sheet/string=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 70

// ---- cage traps -----------------------------------------------------------------

/obj/structure/cage_trap
	name = "cage trap"
	desc = "A cage of timber and iron bars on a hair trigger. It snaps shut on the first creature that steps in, unless that is a dwarf of the fortress."
	icon = 'dwarfs/icons/structures/cage.dmi'
	icon_state = "cage"
	anchored = TRUE
	density = FALSE
	// Its floor and back lie behind whoever is inside; the front is an overlay over them.
	layer = LOW_OBJ_LAYER
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron)
	var/loaded = TRUE
	/// TRUE while the gate falls
	var/tmp/snapping = FALSE
	var/mob/living/captive
	/// Whoever set it off and is still on their way in
	var/tmp/mob/living/walking_in

/obj/structure/cage_trap/build_material_icon(_file, state)
	// Cages from older saves know only their wood.
	return apply_palettes(..(), islist(materials) ? list(materials[PART_PLANKS], materials[PART_INGOT]) : list(materials, /datum/material/iron))

/obj/structure/cage_trap/apply_material(list/_materials)
	. = ..()
	update_appearance()

/obj/structure/cage_trap/Initialize(mapload)
	. = ..()
	GLOB.fortress_defences += src
	var/static/list/loc_connections = list(
		COMSIG_ATOM_ENTERED = PROC_REF(on_entered),
	)
	AddElement(/datum/element/connect_loc, loc_connections)

/obj/structure/cage_trap/Destroy()
	GLOB.fortress_defences -= src
	release()
	return ..()

/obj/structure/cage_trap/update_icon_state()
	. = ..()
	icon_state = "back"

/obj/structure/cage_trap/update_overlays()
	. = ..()
	if(captive)
		dir = captive.dir // the picture of whoever is inside turns with the cage, which looks the same from all sides
		. += captive_picture()
	var/front = loaded ? "front_open" : (snapping ? "front_closing" : "front_shut")
	. += mutable_appearance(get_material_icon(initial(icon)), front, ABOVE_MOB_LAYER)

/// The captive as seen between the bars.
/obj/structure/cage_trap/proc/captive_picture()
	var/mutable_appearance/picture = new(captive)
	picture.layer = MOB_LAYER
	picture.plane = FLOAT_PLANE
	picture.invisibility = 0
	picture.pixel_y += CAGE_FLOOR_HEIGHT
	var/icon/size = icon(captive.icon)
	if(size.Width() > world.icon_size)
		var/scale = CAGE_CAPTIVE_WIDTH / size.Width()
		var/matrix/fitted = matrix(captive.transform)
		picture.transform = fitted.Scale(scale)
		// Scaling is about the middle: bring the feet back down to the floor.
		picture.pixel_y -= round(size.Height() * (1 - scale) / 2)
	return picture

/// The captive turned, died or changed its looks. Told before the change shows, so draw it a moment later.
/obj/structure/cage_trap/proc/on_captive_changed(datum/source)
	SIGNAL_HANDLER
	addtimer(CALLBACK(src, TYPE_PROC_REF(/atom, update_appearance), UPDATE_OVERLAYS), 1, TIMER_UNIQUE)

/obj/structure/cage_trap/proc/stop_snapping()
	snapping = FALSE
	update_appearance(UPDATE_OVERLAYS)

/// However the captive left, the cage is empty now.
/obj/structure/cage_trap/Exited(atom/movable/gone, direction)
	. = ..()
	if(gone != captive)
		return
	UnregisterSignal(captive, list(COMSIG_ATOM_DIR_CHANGE, COMSIG_ATOM_UPDATED_ICON, COMSIG_LIVING_DEATH))
	captive = null
	set_density(FALSE)
	update_appearance()

/obj/structure/cage_trap/examine(mob/user)
	. = ..()
	if(captive)
		. += span_notice("[captive] is caught inside.")
	else
		. += span_notice(loaded ? "It is set." : "It is sprung and empty.")

/// TRUE when the cage can catch L.
/obj/structure/cage_trap/proc/catches(mob/living/L)
	if(!istype(L) || L.stat == DEAD || trap_spares(L))
		return FALSE
	if(istype(L, /mob/living/simple_animal/hostile/cave_dragon))
		return FALSE // megabeasts and forgotten beasts break any cage
	return TRUE

/obj/structure/cage_trap/proc/on_entered(datum/source, atom/movable/arrived, atom/old_loc, list/atom/old_locs)
	SIGNAL_HANDLER
	// Still on its way down the stairs: look again once it has arrived on its storey.
	if(!isnull(arrived.storey_pending))
		addtimer(CALLBACK(src, PROC_REF(on_entered), source, arrived), 1)
		return
	if(arrived.loc != loc)
		return
	if(!loaded || captive || walking_in || !storey_shares(arrived, storey) || !catches(arrived))
		return
	// It falls once they are seen inside, and they can't turn back until then.
	walking_in = arrived
	RegisterSignal(arrived, COMSIG_MOVABLE_PRE_MOVE, PROC_REF(hold))
	var/on_the_way = isturf(old_loc) ? world.icon_size / max(arrived.glide_size, 1) * world.tick_lag : 0
	addtimer(CALLBACK(src, PROC_REF(shut_on), arrived), clamp(on_the_way, world.tick_lag, 2 SECONDS))

/obj/structure/cage_trap/proc/hold(datum/source)
	SIGNAL_HANDLER
	return COMPONENT_MOVABLE_BLOCK_PRE_MOVE

/// L has arrived in the middle of the cage.
/obj/structure/cage_trap/proc/shut_on(mob/living/L)
	UnregisterSignal(L, COMSIG_MOVABLE_PRE_MOVE)
	walking_in = null
	catch_mob(L)

/// Shuts the cage on L.
/obj/structure/cage_trap/proc/catch_mob(mob/living/L)
	if(!loaded || captive || QDELETED(L) || L.loc != loc || !storey_shares(L, storey) || !catches(L))
		return FALSE
	shut_in(L)
	snapping = TRUE
	addtimer(CALLBACK(src, PROC_REF(stop_snapping)), CAGE_SNAP_TIME)
	update_appearance()
	playsound(src, 'sound/effects/bang.ogg', 50, TRUE)
	visible_message(span_danger("[src] snaps shut on [L]!"))
	to_chat(L, span_userdanger("Bars slam shut around you!"))
	return TRUE

/// Puts L behind the bars.
/obj/structure/cage_trap/proc/shut_in(mob/living/L)
	loaded = FALSE
	captive = L
	L.forceMove(src)
	if(L.limb_rig)
		qdel(L.limb_rig) // it hides the body, which is what shows between the bars
	RegisterSignal(L, list(COMSIG_ATOM_DIR_CHANGE, COMSIG_ATOM_UPDATED_ICON, COMSIG_LIVING_DEATH), PROC_REF(on_captive_changed))
	set_density(TRUE)

/// Dwarves and adventurers are saved with their own, wherever they are.
/obj/structure/cage_trap/world_save_extra()
	. = ..()
	if(!captive)
		return
	if(ishuman(captive))
		var/mob/living/carbon/human/H = captive
		if(isdwarf(H) || H.adventurer)
			return
		var/list/record = SSworld_save.save_dwarf(H)
		record["type"] = "[H.type]"
		record["people"] = "[H.dna.species.type]"
		record["faction"] = SSworld_save.plain_faction(H)
		return list("person" = record)
	return list("captive" = SSworld_save.save_atom(captive))

/obj/structure/cage_trap/world_save_extra_loaded(list/extra)
	. = ..()
	var/mob/living/L
	if(islist(extra["person"]))
		var/list/record = extra["person"]
		var/mob/living/carbon/human/H = SSworld_save.load_dwarf(record)
		if(H)
			REMOVE_TRAIT(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
			if(length(record["faction"]))
				H.faction = record["faction"]
		L = H
	else if(islist(extra["captive"]))
		L = SSworld_save.load_atom(extra["captive"], src)
	if(istype(L))
		shut_in(L)

/// Lets the captive out beside the cage.
/obj/structure/cage_trap/proc/release()
	if(!captive)
		return FALSE
	captive.forceMove(get_turf(src)) // Exited() does the rest
	return TRUE

/obj/structure/cage_trap/relaymove(mob/living/user, direction)
	return

/obj/structure/cage_trap/container_resist_act(mob/living/user)
	to_chat(user, span_warning("The bars hold."))

/obj/structure/cage_trap/attack_hand(mob/living/user)
	. = ..()
	if(.)
		return
	if(captive)
		var/list/choices = list(pick_line("release", "Let it out", "It comes out beside the cage.", icon = "door-open"))
		if(isanimal(captive) && !captive.client)
			choices += list(pick_line("tame", "Tame it", "Then it belongs to the fortress.", icon = "hand-holding-heart"))
		var/choice = pick_one(user, "Cage trap", "What do you do with [captive]?", choices)
		if(!choice || QDELETED(src) || QDELETED(user) || !captive || !user.Adjacent(src) || !same_storey(user, src))
			return TRUE
		if(choice == "tame")
			tame(user)
		else
			user.visible_message(span_warning("[user] opens [src] and lets [captive] out!"))
			release()
		return TRUE
	if(loaded)
		to_chat(user, span_notice("[src] is set."))
		return TRUE
	user.visible_message(span_notice("[user] starts setting [src]."), span_notice("You start setting [src]."))
	user.limb_work_as("tinker")
	if(!do_after(user, CAGE_RESET_TIME, src) || QDELETED(src) || QDELETED(user) || !same_storey(user, src) || loaded || captive)
		return TRUE
	loaded = TRUE
	set_density(FALSE) // cages from older saves are shut with nobody in them
	update_appearance()
	to_chat(user, span_notice("You set [src]."))
	return TRUE

/// Tames the caged animal, then lets it out as the fortress's own.
/obj/structure/cage_trap/proc/tame(mob/living/user)
	var/mob/living/simple_animal/animal = captive
	if(!istype(animal))
		return FALSE
	user.visible_message(span_notice("[user] starts coaxing [animal] through the bars."), span_notice("You start coaxing [animal] through the bars."))
	user.limb_work_as("feed")
	if(!do_after(user, CAGE_TAME_TIME, src) || QDELETED(src) || QDELETED(user) || QDELETED(animal) || captive != animal || !same_storey(user, src))
		return FALSE
	animal.tame = TRUE
	animal.faction = user.faction.Copy()
	if(istype(animal, /mob/living/simple_animal/hostile))
		var/mob/living/simple_animal/hostile/H = animal
		H.LoseTarget()
	release()
	to_chat(user, span_notice("[animal] is tame now."))
	GLOB.fortress.add_chronicle("[user.real_name] tamed a caged [animal.name].")
	return TRUE

/obj/structure/blueprint/cage_trap
	name = "cage trap"
	desc = "A cage that snaps shut on the first intruder to step in."
	target_structure = /obj/structure/cage_trap
	reqs = list(/obj/item/stack/sheet/planks=4, /obj/item/ingot=2)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 80

#undef DRAWBRIDGE_MAX_SPAN
#undef DRAWBRIDGE_FLING_RANGE
#undef CAGE_RESET_TIME
#undef CAGE_TAME_TIME
#undef CAGE_SNAP_TIME
#undef CAGE_FLOOR_HEIGHT
#undef CAGE_CAPTIVE_WIDTH
