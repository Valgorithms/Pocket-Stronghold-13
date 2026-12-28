// Plank bridges: long boards nailed to battens, laid over water, a channel or a hole for as long as they are needed.
//
// Anybody lays them by hand from the edge outwards, one tile at a time, and takes them up again. They
// reach PLANKS_REACH tiles from solid ground or a lowered drawbridge. Each piece hangs on the one before it: when that burns or breaks, what
// has nothing left to rest on goes down, and whoever stands there with it.
//
// An army that comes to a moat lays its own (fortress/siege_train.dm). Dwarves nobody plays take those up
// once the attack is over (dwarf_ai/dwarf_defences.dm).
//
// Art: tools/sprites/create_defences.py.

/// How far from solid ground planks reach, in tiles.
#define PLANKS_REACH 6
#define PLANKS_LAY_TIME (3 SECONDS)
#define PLANKS_TAKE_TIME (2 SECONDS)
/// How long somebody holds a flame to a thing of wood until it burns.
#define ALIGHT_TIME (3 SECONDS)

/obj/item/stack/bridge_planks
	name = "bridge planks"
	desc = "Long boards on battens, tied up to be carried. Laid over water, a channel or a hole they make a way across."
	singular_name = "length of bridge planks"
	icon = 'dwarfs/icons/structures/plank_bridge.dmi'
	icon_state = "bundle"
	inhand_icon_state = "planks"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	w_class = WEIGHT_CLASS_BULKY
	full_w_class = WEIGHT_CLASS_BULKY
	max_amount = 6
	merge_type = /obj/item/stack/bridge_planks
	materials = /datum/material/wood/pine/treated

/obj/item/stack/bridge_planks/update_weight()
	return // one length is as long as six

/obj/item/stack/bridge_planks/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/stack/bridge_planks/get_fuel()
	return 10 * amount

/obj/item/stack/bridge_planks/pre_attack(atom/A, mob/living/user, params)
	var/turf/T = get_turf(A)
	if(istype(user) && planks_wanted(T, storey_of(user)) && !storey_floor_thing(T, storey_of(user)))
		lay_planks(T, storey_of(user), src, user)
		return TRUE
	return ..()

/datum/crafter_recipe/carpenter_recipe/bridge_planks
	name = "bridge planks"
	result = /obj/item/stack/bridge_planks
	reqs = list(/obj/item/stack/sheet/planks=3)
	result_amount = 2

/// TRUE for a tile that planks can lead over: water, a channel or a hole.
/proc/planks_wanted(turf/T, storey)
	if(!T || bridge_walled(T, storey) || liquid_source_at(T, storey) == LIQUID_MAGMA || liquid_at(T, storey)?.kind == LIQUID_MAGMA)
		return FALSE
	if(liquid_source_at(T, storey) || liquid_channel(T, storey))
		return TRUE
	if(!storey)
		return isopenspace(T)
	return storey_open_below(T, storey) && !storey_piece_at(T, storey, /obj/structure/storey/stairs) && !storey_piece_at(T, storey, /obj/structure/storey/ladder)

/// TRUE for a tile that the end of a plank can rest on.
/proc/planks_bank(turf/T, storey)
	if(!T || bridge_walled(T, storey) || !storey_floor_at(T, storey))
		return FALSE
	if(storey_floor_thing(T, storey))
		return !!storey_locate_at(/obj/structure/drawbridge, T, storey)
	return !planks_wanted(T, storey) && liquid_source_at(T, storey) != LIQUID_MAGMA

/// TRUE when planks on T on storey rest on something: solid ground no further off than they reach, across other planks.
/proc/planks_held(turf/T, storey)
	var/list/seen = list(T)
	var/list/edge = list(T)
	for(var/far in 1 to PLANKS_REACH)
		var/list/next = list()
		for(var/turf/here as anything in edge)
			for(var/dir in GLOB.cardinals)
				var/turf/beside = get_step(here, dir)
				if(!beside || (beside in seen))
					continue
				if(planks_bank(beside, storey))
					return TRUE
				seen += beside
				if(storey_locate_at(/obj/structure/plank_bridge, beside, storey))
					next += beside
		if(!length(next))
			return FALSE
		edge = next
	return FALSE

/// Why no planks can be laid on T on storey, or null.
/proc/planks_refused(turf/T, storey)
	if(!planks_wanted(T, storey))
		return "Planks are laid over water, a channel or a hole."
	if(storey_floor_thing(T, storey))
		return "There is a way across there already."
	for(var/obj/O in T) // any storey: checked here
		if(O.density && O.storey == storey)
			return "[O] is in the way."
	if(!planks_held(T, storey))
		return "They need something to rest on. Begin at the edge, and go no further than [PLANKS_REACH] tiles from solid ground."

/// Somebody lays one length of planks over T on storey. Sleeps. Returns the bridge, or null.
/proc/lay_planks(turf/T, storey, obj/item/stack/bridge_planks/planks, mob/living/user)
	RETURN_TYPE(/obj/structure/plank_bridge)
	var/refused = planks_refused(T, storey)
	if(refused)
		to_chat(user, span_warning(refused))
		return null
	to_chat(user, span_notice("You start laying planks..."))
	user.face_atom(T)
	user.limb_work_as("lift")
	if(!do_after(user, PLANKS_LAY_TIME, T) || QDELETED(planks) || QDELETED(user) || storey_of(user) != storey || !user.is_holding(planks) || planks_refused(T, storey))
		return null
	var/wood = planks.materials
	if(!planks.use(1))
		return null
	var/obj/structure/plank_bridge/bridge = storey_new(/obj/structure/plank_bridge, T, storey)
	bridge.apply_material(wood)
	bridge.setDir(get_dir(user, T) & (NORTH|SOUTH) ? NORTH : EAST)
	playsound(T, 'dwarfs/sounds/structures/gates/wooden_close.ogg', 60, TRUE)
	user.visible_message(span_notice("[user] lays planks across."), span_notice("You lay planks across."))
	return bridge

/obj/structure/plank_bridge
	name = "plank bridge"
	desc = "Boards laid across for as long as they are needed. They can be taken up again, and they burn."
	icon = 'dwarfs/icons/structures/plank_bridge.dmi'
	icon_state = "planks"
	anchored = TRUE
	density = FALSE
	layer = LOW_OBJ_LAYER
	obj_flags = CAN_BE_HIT | BLOCK_Z_IN_UP | BLOCK_Z_OUT_DOWN
	flags_cavein = CAVEIN_IGNORE
	max_integrity = 80
	materials = /datum/material/wood/pine/treated
	storey_floor = TRUE
	/// TRUE for one that attackers laid.
	var/enemy_laid = FALSE

/obj/structure/plank_bridge/Initialize(mapload)
	. = ..()
	storey_floor_sync()
	// Whatever it was made on, the storey is set only after this.
	addtimer(CALLBACK(src, PROC_REF(settle)), 1)

/obj/structure/plank_bridge/Destroy()
	GLOB.fortress_defences -= src
	var/turf/T = loc
	storey_floor = FALSE
	storey_floor_sync()
	. = ..()
	if(!isturf(T))
		return
	// Without it whoever stood here is in the water, or falls.
	for(var/atom/movable/AM as anything in T.contents.Copy()) // any storey: checked here
		if(QDELETED(AM) || AM.storey != storey || AM.anchored || (!isliving(AM) && !isitem(AM)))
			continue
		if(storey)
			storey_fall_check(AM)
		else if(isopenspace(T))
			T.zFall(AM)
		if(isliving(AM) && AM.loc == T)
			var/mob/living/L = AM
			L.update_turf_movespeed(T)
	for(var/dir in GLOB.cardinals)
		var/obj/structure/plank_bridge/next = storey_locate_at(/obj/structure/plank_bridge, get_step(T, dir), storey)
		if(next)
			addtimer(CALLBACK(next, PROC_REF(check_held)), 2, TIMER_UNIQUE)

/// It lies on its storey now: whoever is here stands on it, and is not in the water any more.
/obj/structure/plank_bridge/proc/settle()
	if(!isturf(loc))
		return
	storey_floor_sync()
	if(enemy_laid)
		GLOB.fortress_defences |= src
	for(var/mob/living/L in loc) // any storey: checked here
		if(L.storey == storey)
			L.update_turf_movespeed(loc)

/obj/structure/plank_bridge/world_save_loaded()
	. = ..()
	settle()

/obj/structure/plank_bridge/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/// Breaks away when nothing holds it any more.
/obj/structure/plank_bridge/proc/check_held()
	if(QDELETED(src) || !isturf(loc) || planks_held(loc, storey))
		return
	visible_message(span_warning("[src] tips and breaks away!"))
	playsound(src, 'sound/effects/creak1.ogg', 60, TRUE)
	qdel(src)

/obj/structure/plank_bridge/HandleTurfChange(turf/T)
	. = ..()
	// Filled in or built over.
	if(!storey && !planks_wanted(T, 0))
		deconstruct(TRUE)

/obj/structure/plank_bridge/deconstruct(disassembled = TRUE)
	if(disassembled && isturf(loc))
		give_back(null)
	return ..()

/// Smashed or burned, it goes down with the water and leaves no debris.
/obj/structure/plank_bridge/obj_destruction(damage_flag)
	qdel(src)

/// Leaves the planks to user, or on the ground here.
/obj/structure/plank_bridge/proc/give_back(mob/living/user)
	var/obj/item/stack/bridge_planks/planks = new(get_turf(user || src), 1, FALSE)
	planks.set_storey(storey)
	planks.apply_material(materials)
	user?.put_in_hands(planks)

/obj/structure/plank_bridge/attack_hand(mob/living/user, list/modifiers)
	. = ..()
	if(.)
		return
	take_up(user)
	return TRUE

/// Somebody takes the planks up again. Sleeps. Returns TRUE when they have them.
/obj/structure/plank_bridge/proc/take_up(mob/living/user)
	if(!free_to_take(user))
		return FALSE
	to_chat(user, span_notice("You start taking up the planks..."))
	user.limb_work_as("lift")
	if(!do_after(user, PLANKS_TAKE_TIME, src) || QDELETED(src) || QDELETED(user) || !same_storey(user, src) || !free_to_take(user))
		return FALSE
	user.visible_message(span_notice("[user] takes up the planks."), span_notice("You take up the planks."))
	give_back(user)
	qdel(src)
	return TRUE

/// FALSE while somebody stands on it.
/obj/structure/plank_bridge/proc/free_to_take(mob/living/user)
	for(var/mob/living/L in loc) // any storey: checked here
		if(L.storey == storey)
			to_chat(user, span_warning((L == user ? "You are standing on it." : "[L] is standing on it.")))
			return FALSE
	return TRUE

/obj/structure/plank_bridge/attackby(obj/item/I, mob/living/user, params)
	if(set_alight(I, user))
		return TRUE
	// More planks go on over the water beyond, not here.
	return ..()

/// Somebody who means harm holds I, which burns, to this until it catches. Sleeps. Returns FALSE when that isn't what they are doing.
/obj/structure/proc/set_alight(obj/item/I, mob/living/user)
	if(!istype(user) || user.a_intent != INTENT_HARM || !I.get_temperature() || !fortress_flammable(src))
		return FALSE
	if(resistance_flags & ON_FIRE)
		to_chat(user, span_warning("[src] is burning already."))
		return TRUE
	user.visible_message(span_danger("[user] holds [I] to [src]!"), span_danger("You hold [I] to [src]..."))
	if(!do_after(user, ALIGHT_TIME, src) || QDELETED(src) || QDELETED(user) || QDELETED(I) || !I.get_temperature() || !user.is_holding(I) || !same_storey(user, src) || (resistance_flags & ON_FIRE))
		return TRUE
	resistance_flags |= FLAMMABLE
	fire_act(1000, 100)
	visible_message(span_danger("[src] catches fire!"))
	log_combat(user, src, "set fire to")
	return TRUE

#undef PLANKS_REACH
#undef PLANKS_LAY_TIME
#undef PLANKS_TAKE_TIME
#undef ALIGHT_TIME
