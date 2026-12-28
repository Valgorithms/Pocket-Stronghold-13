// Mechanisms: triggers tied by cord to doors, gates and traps.
//
// A trigger (a lever or a pressure plate) is tied with string to up to four
// targets on the same level within seven tiles: a door, a fence gate, a
// stone-fall trap, a drawbridge (drawbridge.dm, where a lever thrown
// lowers the bridge and thrown back raises it), a portcullis or floodgate
// (heavy_gates.dm), upright spikes (weapon_traps.dm) or a gear assembly (power/axles.dm). Working the trigger pulls every cord tied to it.
//
// A lever holds its position: thrown, it opens its doors and gates and drops
// its traps; thrown back, it shuts them. A stone-fall trap needs no cord: it drops
// by itself on the first intruder under it (springs_trap()). A pressure plate gives one pull each
// time something other than a dwarf of the fortress, or a small animal, steps
// on it: each door or gate turns the other way and each trap drops.
//
// Nothing ticks. A cord is kept on its trigger as an offset to the tile it is
// tied to, and the target on that tile is found again on each pull, so a cord
// tied to something that has since gone simply does nothing.

#define MECHANISM_LINK_RANGE 7
#define MECHANISM_MAX_LINKS 4
#define MECHANISM_TIE_TIME (2 SECONDS)
#define MECHANISM_PULL_GAP (2 SECONDS)
#define STONE_FALL_DAMAGE 25
#define STONE_FALL_RESET_TIME (4 SECONDS)

/obj/structure
	/// TRUE when a cord tied to this works it, through cord_pulled().
	var/works_by_cord = FALSE

/// A cord tied to this was pulled. state TRUE opens or springs it, FALSE shuts it, null turns it the other way. Returns TRUE if it moved.
/obj/structure/proc/cord_pulled(state)
	return FALSE

/// TRUE when a cord pull can work A.
/proc/mechanism_actuatable(atom/A)
	var/obj/structure/S = A
	if(istype(S) && S.works_by_cord)
		return TRUE
	return istype(A, /obj/structure/mineral_door) || istype(A, /obj/structure/gate) || istype(A, /obj/structure/stone_fall_trap) || (istype(A, /obj/structure/drawbridge) && !istype(A, /obj/structure/drawbridge/landing))

/// The first thing on T on storey that a cord can work, or null.
/proc/mechanism_actuator_on(turf/T, storey = 0)
	if(!T)
		return null
	for(var/atom/movable/A in T)
		if(QDELETED(A) || !mechanism_actuatable(A))
			continue
		if(A.storey == storey)
			return A
	return null

/// Plain words for where T lies from origin, such as "3 north, 2 west".
/proc/mechanism_offset_words(atom/origin, turf/T)
	var/list/parts = list()
	var/dy = T.y - origin.y
	var/dx = T.x - origin.x
	if(dy)
		parts += "[abs(dy)] [dy > 0 ? "north" : "south"]"
	if(dx)
		parts += "[abs(dx)] [dx > 0 ? "east" : "west"]"
	return parts.len ? jointext(parts, ", ") : "here"

/// Turns one actuator. state TRUE opens or drops, FALSE shuts, null turns it the other way. Returns TRUE if it moved.
/proc/mechanism_actuate(atom/A, state)
	if(istype(A, /obj/structure/mineral_door))
		var/obj/structure/mineral_door/D = A
		if(D.isSwitchingStates || !D.anchored)
			return FALSE
		var/want_open = isnull(state) ? !D.door_opened : state
		if(want_open == D.door_opened)
			return FALSE
		if(want_open)
			INVOKE_ASYNC(D, TYPE_PROC_REF(/obj/structure/mineral_door, Open))
		else
			INVOKE_ASYNC(D, TYPE_PROC_REF(/obj/structure/mineral_door, Close))
		return TRUE
	if(istype(A, /obj/structure/gate))
		var/obj/structure/gate/G = A
		var/want_open = isnull(state) ? !G.open : state
		if(want_open == G.open)
			return FALSE
		return G.toggle_open()
	if(istype(A, /obj/structure/drawbridge))
		var/obj/structure/drawbridge/B = A
		return B.work(state)
	if(istype(A, /obj/structure/stone_fall_trap))
		if(state == FALSE)
			return FALSE // a lever thrown back does not drop a trap
		var/obj/structure/stone_fall_trap/S = A
		return S.release()
	var/obj/structure/other = A
	if(istype(other) && other.works_by_cord)
		return other.cord_pulled(state)
	return FALSE

// ---- who sets off a trap -----------------------------------------------------------

/// TRUE when L is known to the fortress, so no trap goes off under it: its dwarves, their guests and tame animals.
/proc/trap_spares(mob/living/L)
	// An army of another mountainhome is made of dwarves too.
	if(GLOB.fortress?.siege && (WEAKREF(L) in GLOB.fortress.siege.attackers))
		return FALSE
	if((L in GLOB.dwarf_list))
		return TRUE
	var/mob/living/carbon/human/H = L
	if(istype(H) && (H.visitor_info || H.adventurer))
		return TRUE
	var/mob/living/simple_animal/A = L
	return istype(A) && (A.tame || A.pasture_name || A.follow_key)

/// TRUE when L sets off a trap in the floor by stepping on it.
/proc/springs_trap(mob/living/L)
	if(!istype(L) || L.stat == DEAD || L.mob_size < MOB_SIZE_HUMAN || (L.movement_type & (FLYING|FLOATING)))
		return FALSE
	return !trap_spares(L)

/// Has this call stepped_on() for every living thing that comes onto its tile and storey.
/obj/structure/proc/watch_for_steps()
	var/static/list/loc_connections = list(
		COMSIG_ATOM_ENTERED = PROC_REF(something_entered),
	)
	AddElement(/datum/element/connect_loc, loc_connections)

/obj/structure/proc/something_entered(datum/source, atom/movable/arrived, atom/old_loc, list/atom/old_locs)
	SIGNAL_HANDLER
	// Still on its way down the stairs: look again once it has arrived on its storey.
	if(!isnull(arrived.storey_pending))
		addtimer(CALLBACK(src, PROC_REF(something_entered), source, arrived), 1)
		return
	if(arrived.loc == loc && isliving(arrived) && storey_shares(arrived, storey))
		stepped_on(arrived)

/// L came onto this thing's tile. Called from a signal, so it must not sleep.
/obj/structure/proc/stepped_on(mob/living/L)
	return

/obj/structure/mechanism
	name = "mechanism"
	icon = 'dwarfs/icons/structures/mechanisms.dmi'
	anchored = TRUE
	density = FALSE
	materials = /datum/material/stone
	/// Tiles its cords are tied to, as offsets "dx,dy"
	var/list/links = list()
	var/next_pull = 0

/obj/structure/mechanism/examine(mob/user)
	. = ..()
	var/list/names = list()
	for(var/turf/T as anything in link_turfs())
		var/atom/A = mechanism_actuator_on(T, storey)
		names += "[A ? A.name : "nothing"] ([mechanism_offset_words(src, T)])"
	if(names.len)
		. += "<br>Cords run from it to: [english_list(names)]."
	else
		. += "<br>No cords are tied to it. Use string on it to tie one to a door, gate, trap, drawbridge or gear assembly within [MECHANISM_LINK_RANGE] tiles."

/// The tiles this trigger's cords are tied to.
/obj/structure/mechanism/proc/link_turfs()
	. = list()
	var/turf/here = get_turf(src)
	if(!here)
		return
	for(var/entry in links)
		var/list/xy = splittext(entry, ",")
		if(xy.len != 2)
			continue
		var/turf/T = locate(here.x + text2num(xy[1]), here.y + text2num(xy[2]), here.z)
		if(T)
			. += T

/obj/structure/mechanism/world_save_extra()
	. = ..()
	if(length(links))
		. = list("links" = links)

/obj/structure/mechanism/world_save_extra_loaded(list/extra)
	. = ..()
	for(var/entry in extra["links"])
		if(istext(entry) && length(links) < MECHANISM_MAX_LINKS)
			links |= entry

/// Things within reach that a new cord could be tied to.
/obj/structure/mechanism/proc/reachable_actuators()
	. = list()
	for(var/turf/T in range(MECHANISM_LINK_RANGE, src))
		var/atom/A = mechanism_actuator_on(T, storey)
		if(A)
			. += A

/// Pulls every cord. state as mechanism_actuate(). Returns how many targets moved.
/obj/structure/mechanism/proc/pull(state)
	next_pull = world.time + MECHANISM_PULL_GAP
	playsound(src, 'sound/effects/stonelock.ogg', 40, TRUE)
	. = 0
	for(var/turf/T as anything in link_turfs())
		var/atom/A = mechanism_actuator_on(T, storey)
		if(A && mechanism_actuate(A, state))
			.++

/obj/structure/mechanism/attackby(obj/item/I, mob/living/user, params)
	if(istype(I, /obj/item/stack/sheet/string) && user.a_intent != INTENT_HARM)
		tie_cord(I, user)
		return
	return ..()

/// Lets user tie a new cord from this trigger, or cut one, using string S.
/obj/structure/mechanism/proc/tie_cord(obj/item/stack/sheet/string/S, mob/living/user)
	var/turf/here = get_turf(src)
	var/list/choices = list()
	/// Turfs whose cord is cut when picked. On the others a new one is tied.
	var/list/cuts = list()
	for(var/turf/T as anything in link_turfs())
		var/atom/A = mechanism_actuator_on(T, storey)
		choices += list(pick_line(T, "Cut the cord to [A ? "the [A.name]" : "nothing"]", "[capitalize(mechanism_offset_words(src, T))].",
			A && thing_picture(A.type, A.materials), "cut"))
		cuts += T
	if(links.len < MECHANISM_MAX_LINKS)
		var/list/seen_turfs = list()
		for(var/atom/movable/A as anything in reachable_actuators())
			var/turf/T = get_turf(A)
			if(!T || seen_turfs[T])
				continue
			if("[T.x - here.x],[T.y - here.y]" in links)
				continue
			seen_turfs[T] = TRUE
			choices += list(pick_line(T, "Tie a cord to the [A.name]", "[capitalize(mechanism_offset_words(src, T))].", thing_picture(A.type, A.materials), "link"))
	if(!choices.len)
		to_chat(user, span_warning("There is no door, gate, trap, drawbridge or gear assembly within [MECHANISM_LINK_RANGE] tiles of [src]."))
		return
	var/turf/target = pick_one(user, "Cords", "Which cord do you tie or cut?", choices)
	if(!target || QDELETED(src) || QDELETED(user) || QDELETED(S) || !user.Adjacent(src) || !same_storey(user, src))
		return
	var/entry = "[target.x - here.x],[target.y - here.y]"
	if(target in cuts)
		if(!(entry in links))
			to_chat(user, span_warning("That cord on [src] is already gone."))
			return
		links -= entry
		var/turf/drop = get_turf(user)
		if(drop)
			var/obj/item/stack/sheet/string/coil = new(drop, 1)
			if(storey_of(user))
				coil.set_storey(storey_of(user))
		user.visible_message(span_notice("[user] cuts a cord from [src]."), span_notice("You cut the cord and coil it up."))
		return
	if(links.len >= MECHANISM_MAX_LINKS)
		to_chat(user, span_warning("[src] already has [MECHANISM_MAX_LINKS] cords tied to it."))
		return
	user.visible_message(span_notice("[user] starts running a cord from [src]."), span_notice("You start running a cord from [src]."))
	user.limb_work_as("tinker")
	if(!do_after(user, MECHANISM_TIE_TIME, src) || QDELETED(src) || QDELETED(user) || QDELETED(S) || !same_storey(user, src) || (S.loc != user && !user.Adjacent(S)))
		return
	if((entry in links) || links.len >= MECHANISM_MAX_LINKS)
		to_chat(user, span_warning("The cords on [src] changed while you worked. No string was used."))
		return
	if(!S.use(1))
		return
	links += entry
	var/atom/A = mechanism_actuator_on(target, storey)
	to_chat(user, span_notice("You tie the cord from [src] to [A ? A.name : "the spot"] ([mechanism_offset_words(src, target)])."))

/obj/structure/mechanism/lever
	name = "lever"
	desc = "A lever in a stone socket. Tie cords from it with string; throw it to open, raise or drop what they are tied to, and throw it back to shut them."
	icon_state = "lever"
	var/thrown = FALSE

/obj/structure/mechanism/lever/update_icon_state()
	. = ..()
	icon_state = thrown ? "lever_pulled" : "lever"

/obj/structure/mechanism/lever/attack_hand(mob/living/user)
	. = ..()
	if(.)
		return
	if(world.time < next_pull)
		return TRUE
	thrown = !thrown
	update_appearance()
	show_flick(thrown ? "lever_throwing" : "lever_returning", src)
	user.visible_message(span_notice("[user] throws [src] [thrown ? "over" : "back"]."), span_notice("You throw [src] [thrown ? "over" : "back"]."))
	pull(thrown)
	return TRUE

/obj/structure/mechanism/pressure_plate
	name = "pressure plate"
	desc = "A flat stone set flush into the floor on a pivot. Tie cords from it with string; anything but a dwarf of the fortress or a small animal stepping on it gives every cord one pull."
	icon_state = "pressure_plate"
	layer = LOW_OBJ_LAYER

/obj/structure/mechanism/pressure_plate/Initialize(mapload)
	. = ..()
	var/static/list/loc_connections = list(
		COMSIG_ATOM_ENTERED = PROC_REF(on_entered),
	)
	AddElement(/datum/element/connect_loc, loc_connections)

/// TRUE when AM is heavy enough, and not one of the fortress's dwarves, to set the plate off.
/obj/structure/mechanism/pressure_plate/proc/presses(atom/movable/AM)
	if(!isliving(AM))
		return FALSE
	var/mob/living/L = AM
	if(L.stat == DEAD || L.mob_size < MOB_SIZE_HUMAN)
		return FALSE
	return !(L in GLOB.dwarf_list)

/obj/structure/mechanism/pressure_plate/proc/on_entered(datum/source, atom/movable/arrived, atom/old_loc, list/atom/old_locs)
	SIGNAL_HANDLER
	// Still on its way down the stairs: look again once it has arrived on its storey.
	if(!isnull(arrived.storey_pending))
		addtimer(CALLBACK(src, PROC_REF(on_entered), source, arrived), 1)
		return
	if(arrived.loc != loc)
		return
	if(world.time < next_pull || !storey_shares(arrived, storey) || !presses(arrived))
		return
	show_flick("pressure_plate_press", src)
	pull(null)

/obj/structure/stone_fall_trap
	name = "stone-fall trap"
	desc = "A net of heavy stones hung from a timber frame. It falls on the first intruder who walks under it, or when a cord from a lever or pressure plate is pulled. Hang it up again with an empty hand."
	icon = 'dwarfs/icons/structures/mechanisms.dmi'
	icon_state = "rock_drop"
	anchored = TRUE
	density = FALSE
	layer = ABOVE_MOB_LAYER
	materials = /datum/material/stone
	var/loaded = TRUE

/obj/structure/stone_fall_trap/Initialize(mapload)
	. = ..()
	watch_for_steps()
	GLOB.fortress_defences += src

/obj/structure/stone_fall_trap/Destroy()
	GLOB.fortress_defences -= src
	return ..()

/obj/structure/stone_fall_trap/stepped_on(mob/living/L)
	if(loaded && springs_trap(L))
		INVOKE_ASYNC(src, PROC_REF(release))

/obj/structure/stone_fall_trap/update_icon_state()
	. = ..()
	icon_state = loaded ? "rock_drop" : "rock_drop_empty"

/// Drops the stones on whoever stands below. Returns FALSE if it is not loaded.
/obj/structure/stone_fall_trap/proc/release()
	if(!loaded)
		return FALSE
	loaded = FALSE
	update_appearance()
	show_flick("rock_drop_falling", src)
	playsound(src, 'sound/effects/break_stone.ogg', 70, TRUE)
	visible_message(span_danger("Stones crash down from [src]!"))
	for(var/mob/living/L in get_turf(src))
		if(L.stat == DEAD || !same_storey(src, L))
			continue
		var/zone = pick(BODY_ZONE_HEAD, BODY_ZONE_CHEST, BODY_ZONE_L_ARM, BODY_ZONE_R_ARM)
		L.apply_damage(STONE_FALL_DAMAGE, BRUTE, zone, L.run_armor_check(zone, BLUNT))
		L.Knockdown(2 SECONDS)
		to_chat(L, span_userdanger("Stones crash down on you!"))
	return TRUE

/obj/structure/stone_fall_trap/attack_hand(mob/living/user)
	. = ..()
	if(.)
		return
	if(loaded)
		to_chat(user, span_notice("[src] is hung and ready."))
		return TRUE
	user.visible_message(span_notice("[user] starts hauling the stones back up into [src]."), span_notice("You start hauling the stones back up."))
	user.limb_work_as("haul")
	show_flick("rock_drop_hauling", src)
	if(!do_after(user, STONE_FALL_RESET_TIME, src) || QDELETED(src) || QDELETED(user) || !same_storey(user, src) || loaded)
		if(!QDELETED(src) && !loaded)
			show_flick("rock_drop_empty", src) // the stones slip back down
		return TRUE
	loaded = TRUE
	update_appearance()
	to_chat(user, span_notice("You hang the stones up again."))
	return TRUE

/obj/structure/blueprint/lever
	name = "lever"
	desc = "A lever that works doors, gates and traps through cords of string."
	target_structure = /obj/structure/mechanism/lever
	reqs = list(/obj/item/stack/sheet/stone=2, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 60

/obj/structure/blueprint/pressure_plate
	name = "pressure plate"
	desc = "A floor plate that pulls its cords when an intruder steps on it."
	target_structure = /obj/structure/mechanism/pressure_plate
	reqs = list(/obj/item/stack/sheet/stone=3, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 70

/obj/structure/blueprint/stone_fall_trap
	name = "stone-fall trap"
	desc = "A hanging net of stones that falls on the first intruder under it."
	target_structure = /obj/structure/stone_fall_trap
	reqs = list(/obj/item/stack/sheet/stone=6, /obj/item/stack/sheet/planks=3, /obj/item/stack/sheet/string=2)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 80

#undef MECHANISM_LINK_RANGE
#undef MECHANISM_MAX_LINKS
#undef MECHANISM_TIE_TIME
#undef MECHANISM_PULL_GAP
#undef STONE_FALL_DAMAGE
#undef STONE_FALL_RESET_TIME
