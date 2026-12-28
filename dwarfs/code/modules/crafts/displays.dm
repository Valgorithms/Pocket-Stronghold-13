// Pedestals and display cases, after Dwarf Fortress. Each shows one thing: an artifact, a trophy
// (fortress/trophies.dm), a weapon, a crown, a book. What is on show can be seen from afar.
//
// Click one with a thing to put it there. An empty hand takes it out, or tells the dwarves what they
// are to put there by themselves (dwarf_ai/dwarf_showpieces.dm).
//
// A pedestal is open to everybody. A case takes a lock like a door does (code/datums/components/locks.dm):
// while it is locked nobody puts anything in or takes anything out, but for a kobold thief,
// who picks the lock first (fortress/thieves.dm).

/// What dwarves put on show by themselves.
#define SHOW_TREASURES "treasures"
#define SHOW_TROPHIES "trophies"
#define SHOW_FINERY "finery"
#define SHOW_ARMS "arms"
#define SHOW_BOOKS "books"
#define SHOW_BY_HAND "by hand"
/// The work a weapon or a jewel has to be of before dwarves think of putting it on show.
#define SHOW_LEAST_GRADE 4
/// How much of its own size a thing on show is drawn at, and the widest it may get.
#define SHOW_SCALE 0.8
#define SHOW_WIDTH 24
/// How long a thief is busy with the lock of a case.
#define CASE_LOCK_TIME (8 SECONDS)

/// What dwarves can be told to put on show: key = list("name", "icon").
/proc/display_wishes()
	var/static/list/wishes = list(
		SHOW_TREASURES = list("name" = "artifacts and trophies", "icon" = "gem"),
		SHOW_TROPHIES = list("name" = "trophies", "icon" = "dragon"),
		SHOW_FINERY = list("name" = "crowns, jewellery and figurines", "icon" = "crown"),
		SHOW_ARMS = list("name" = "fine weapons, shields and armour", "icon" = "shield"),
		SHOW_BOOKS = list("name" = "books", "icon" = "book"),
		SHOW_BY_HAND = list("name" = "nothing", "icon" = "hand"),
	)
	return wishes

/obj/structure/showpiece/display
	icon = 'dwarfs/icons/structures/displays.dmi'
	use_act = "put"
	/// What dwarves put here by themselves, one of display_wishes().
	var/wish = SHOW_TREASURES
	/// How high its shelf is, in pixels.
	var/shelf_height = 20
	/// The part (materials.dm) that gives it its colour.
	var/body_part = PART_STONE

/// The front of a case is an overlay of the same stuff.
/obj/structure/showpiece/display/apply_material(list/_materials)
	. = ..()
	update_appearance(UPDATE_OVERLAYS)

/obj/structure/showpiece/display/build_material_icon(_file, state)
	return apply_palettes(..(), islist(materials) ? materials[body_part] : materials)

/obj/structure/showpiece/display/Destroy()
	var/turf/drop = get_turf(src)
	var/obj/item/I = on_show()
	if(I && drop)
		I.forceMove(drop)
		I.set_storey(storey_of(src))
	return ..()

/// The thing on show, or null.
/obj/structure/showpiece/display/proc/on_show()
	RETURN_TYPE(/obj/item)
	return locate(/obj/item) in contents

/obj/structure/showpiece/display/sight()
	return on_show() || src

/obj/structure/showpiece/display/sight_grade()
	var/obj/item/I = on_show()
	return I ? clamp(I.grade || 1, 1, 6) : 0

/obj/structure/showpiece/display/beauty_value()
	var/obj/item/I = on_show()
	if(!I)
		return 0
	return sight_grade() * 20 + (is_fortress_artifact(I) ? 60 : 0)

/// A thing on show counts for twice what it is worth lying about, an artifact for five times.
/obj/structure/showpiece/display/shown_value()
	var/obj/item/I = on_show()
	return I ? fortress_item_value(I) * (is_fortress_artifact(I) ? 5 : 2) : 0

/// TRUE when nobody can put anything in or take anything out.
/obj/structure/showpiece/display/proc/is_locked()
	return FALSE

/obj/structure/showpiece/display/Entered(atom/movable/arrived, atom/old_loc, list/atom/old_locs)
	. = ..()
	what_is_shown_changed()

/obj/structure/showpiece/display/Exited(atom/movable/gone, direction)
	. = ..()
	what_is_shown_changed()

/obj/structure/showpiece/display/proc/what_is_shown_changed()
	if(QDELETED(src))
		return
	refresh_beauty()
	update_appearance(UPDATE_OVERLAYS)

// ---- how it looks -----------------------------------------------------------

/// The lowest row of icon state's picture that has anything in it, counted from the bottom, 0 being the first.
/proc/lowest_drawn_row(icon/file, state)
	var/icon/picture = icon(file, state, SOUTH, 1)
	for(var/y in 1 to picture.Height())
		for(var/x in 1 to picture.Width())
			if(picture.GetPixel(x, y))
				return y - 1
	return 0

/// I as it is seen on the shelf: a little smaller, and resting on it.
/obj/structure/showpiece/display/proc/shown_picture(obj/item/I)
	var/static/list/rows = alist()
	var/key = "[I.type] [I.icon_state]"
	if(isnull(rows[key]))
		rows[key] = lowest_drawn_row(I.icon, I.icon_state)
	var/icon/size = icon(I.icon)
	var/scale = min(SHOW_SCALE, SHOW_WIDTH / size.Width())
	var/mutable_appearance/picture = new(I)
	picture.plane = FLOAT_PLANE
	picture.layer = FLOAT_LAYER
	picture.invisibility = 0
	picture.appearance_flags = RESET_COLOR | KEEP_TOGETHER
	picture.transform = matrix().Scale(scale)
	picture.pixel_x = 0
	picture.pixel_y = 0 // it would count as farther back, and be drawn behind the case
	picture.pixel_w = round((world.icon_size - size.Width()) / 2)
	// Scaled about its middle: bring its lowest row down to the shelf.
	picture.pixel_z = round(shelf_height - size.Height() * (1 - scale) / 2 - rows[key] * scale)
	return picture

/obj/structure/showpiece/display/update_overlays()
	. = ..()
	var/obj/item/I = on_show()
	if(I)
		. += shown_picture(I)

/obj/structure/showpiece/display/examine(mob/user)
	. = ..()
	var/obj/item/I = on_show()
	if(!I)
		. += span_notice("It is empty.")
		return
	. += span_notice("[capitalize("\the [I]")] is on show here[is_fortress_artifact(I) ? ". It is an artifact" : ""].")
	if(I.obj_flags & USES_GRADES)
		. += "\The [I] is [get_grade_name(I.grade)]."
	for(var/note in I.craft_notes())
		. += note

// ---- putting in and taking out ----------------------------------------------

/// TRUE for a thing that can be shown here. Tells user why not.
/obj/structure/showpiece/display/proc/can_show(obj/item/I, mob/user)
	if(I.item_flags & (ABSTRACT | DROPDEL) || I.anchored)
		return FALSE
	if(I.w_class > WEIGHT_CLASS_BULKY || istype(I, /obj/item/statue))
		if(user)
			to_chat(user, span_warning("[I] is too big for [src]."))
		return FALSE
	return TRUE

/obj/structure/showpiece/display/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	if(is_locked())
		to_chat(user, span_warning("[src] is locked."))
		return TRUE
	var/obj/item/shown = on_show()
	if(shown)
		to_chat(user, span_warning("[shown] is on show here already."))
		return TRUE
	if(!can_show(I, user))
		return TRUE
	if(I.loc == user && !user.temporarilyRemoveItemFromInventory(I))
		return TRUE
	I.forceMove(src)
	playsound(src, 'sound/items/deconstruct.ogg', 25, TRUE)
	user.visible_message(span_notice("[user] puts [I] on show in [src]."), span_notice("You put [I] on show in [src]."))
	return TRUE

/obj/structure/showpiece/display/attack_hand(mob/living/user, list/modifiers)
	. = ..()
	if(. || user.a_intent == INTENT_HARM)
		return
	if(is_locked())
		to_chat(user, span_warning("[src] is locked."))
		return TRUE
	INVOKE_ASYNC(src, PROC_REF(ask_what_to_do), user)
	return TRUE

/// Lets a player take out what is on show, or say what dwarves put here.
/obj/structure/showpiece/display/proc/ask_what_to_do(mob/living/user)
	var/list/wishes = display_wishes()
	var/list/lines = list()
	var/obj/item/shown = on_show()
	if(shown)
		lines += list(pick_line("take", "Take [shown] out", null, null, "hand"))
	for(var/key in wishes)
		lines += list(pick_line(key, "Dwarves put [wishes[key]["name"]] here", key == wish ? "This is so now." : null, null, wishes[key]["icon"]))
	var/answer = pick_one(user, capitalize(name), "What do you want to do?", lines)
	if(!answer || QDELETED(src) || QDELETED(user) || user.stat != CONSCIOUS || !user.Adjacent(src) || !same_storey(user, src) || is_locked())
		return
	if(answer != "take")
		wish = answer
		to_chat(user, span_notice("Dwarves will put [wishes[wish]["name"]] here."))
	else if(shown && shown == on_show())
		take_out(user)

/// user takes what is on show into their hands.
/obj/structure/showpiece/display/proc/take_out(mob/living/user)
	var/obj/item/I = on_show()
	if(!I)
		return FALSE
	I.forceMove(get_turf(user))
	hand_over(I, user)
	user.visible_message(span_notice("[user] takes [I] out of [src]."), span_notice("You take [I] out of [src]."))
	return TRUE

/// TRUE when dwarves are to put I here by themselves.
/obj/structure/showpiece/display/proc/wishes_for(obj/item/I)
	switch(wish)
		if(SHOW_TREASURES)
			return istype(I, /obj/item/trophy) || !istype(I, /obj/item/statue) && is_fortress_artifact(I)
		if(SHOW_TROPHIES)
			return istype(I, /obj/item/trophy)
		if(SHOW_FINERY)
			return istype(I, /obj/item/clothing/head/crown) || istype(I, /obj/item/trinket) && I.grade >= SHOW_LEAST_GRADE
		if(SHOW_ARMS)
			return I.grade >= SHOW_LEAST_GRADE && (trade_category(I) in list("weapons", "ranged weapons and ammo", "shields", "clothing and armour")) && !istype(I, /obj/item/ammo_casing)
		if(SHOW_BOOKS)
			var/obj/item/writing/book = I
			return istype(book) && !!book.title
	return FALSE

// ---- the kinds of them ------------------------------------------------------

/obj/structure/showpiece/display/pedestal
	name = "pedestal"
	desc = "A stone stand for one thing worth looking at."
	icon_state = "pedestal"
	materials = /datum/material/stone

/obj/structure/showpiece/display/case
	name = "wooden display case"
	desc = "A cabinet with a glass front. A lock keeps thieves out for a while."
	icon_state = "case_wood"
	max_integrity = 200
	materials = list(PART_PLANKS = /datum/material/wood/pine/treated)
	shelf_height = 17
	body_part = PART_PLANKS

/obj/structure/showpiece/display/case/glass
	name = "glass display case"
	desc = "Four panes in a metal frame. A lock keeps thieves out for a while."
	icon_state = "case_glass"
	max_integrity = 100
	materials = list(PART_INGOT = /datum/material/iron)
	shelf_height = 13
	body_part = PART_INGOT

/obj/structure/showpiece/display/case/update_overlays()
	. = ..()
	. += mutable_appearance(get_material_icon(initial(icon)), "[icon_state]_front")
	if(GetComponent(/datum/component/lock))
		var/static/icon/iron
		if(!iron) // not before there are materials
			iron = apply_palettes(icon('dwarfs/icons/structures/displays.dmi'), /datum/material/iron)
		. += mutable_appearance(iron, "[icon_state]_lock")

/obj/structure/showpiece/display/case/is_locked()
	var/datum/component/lock/lock = GetComponent(/datum/component/lock)
	return !!lock?.locked

/// Fits a lock that the keys for lock_id turn.
/obj/structure/showpiece/display/case/proc/fit_lock(lock_id, locked = FALSE)
	var/datum/component/lock/lock = AddComponent(/datum/component/lock, lock_id)
	if(lock && locked)
		lock.locked = TRUE
	update_appearance(UPDATE_OVERLAYS)

/obj/structure/showpiece/display/case/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	var/datum/component/lock/lock = GetComponent(/datum/component/lock)
	if(istype(I, /obj/item/lock))
		if(lock)
			to_chat(user, span_warning("[src] has a lock already."))
			return TRUE
		var/obj/item/lock/fitted = I
		fit_lock(fitted.lock_id)
		user.visible_message(span_notice("[user] fits a lock to [src]."), span_notice("You fit [I] to [src]."))
		qdel(I)
		return TRUE
	if(istype(I, /obj/item/key))
		var/obj/item/key/key = I
		turn_key(list(key), user)
		return TRUE
	if(istype(I, /obj/item/keyring))
		var/obj/item/keyring/ring = I
		turn_key(ring.keys, user)
		return TRUE
	return ..()

/// user tries keys in the lock: the one that fits turns it.
/obj/structure/showpiece/display/case/proc/turn_key(list/keys, mob/living/user)
	var/datum/component/lock/lock = GetComponent(/datum/component/lock)
	if(!lock)
		to_chat(user, span_warning("[src] has no lock."))
		return
	for(var/obj/item/key/key as anything in keys)
		if(!lock.lock_id || key.key_id == lock.lock_id)
			SEND_SIGNAL(src, COMSIG_KEY_USE, key.key_id, user)
			return
	to_chat(user, span_warning("No key of yours fits the lock."))

/// thief works on the lock for as long as it takes. Sleeps. Returns TRUE once the case is open.
/obj/structure/showpiece/display/case/proc/be_picked(mob/living/thief)
	var/datum/component/lock/lock = GetComponent(/datum/component/lock)
	if(!lock?.locked)
		return TRUE
	playsound(src, 'sound/effects/stonelock.ogg', 25, TRUE)
	thief.face_atom(src)
	sleep(CASE_LOCK_TIME)
	if(QDELETED(src) || QDELETED(thief) || thief.stat != CONSCIOUS || !within_reach(thief, src))
		return FALSE
	if(!QDELETED(lock) && lock.locked)
		lock.toggle_lock()
		playsound(src, 'sound/effects/stonelock.ogg', 45, TRUE)
	return TRUE

/obj/structure/showpiece/display/case/obj_destruction(damage_flag)
	playsound(src, 'sound/effects/glassbr1.ogg', 60, TRUE)
	return ..()

/// The lock is not among the plain vars.
/obj/structure/showpiece/display/case/world_save_extra()
	. = ..()
	var/datum/component/lock/lock = GetComponent(/datum/component/lock)
	if(lock)
		. = (. || list()) + list("lock" = lock.lock_id, "locked" = lock.locked)

/obj/structure/showpiece/display/case/world_save_extra_loaded(list/extra)
	. = ..()
	if(istext(extra["lock"]))
		fit_lock(extra["lock"], !!extra["locked"])

// ---- building them ----------------------------------------------------------

/obj/structure/blueprint/pedestal
	name = "pedestal"
	target_structure = /obj/structure/showpiece/display/pedestal
	reqs = list(/obj/item/stack/sheet/stone = 3)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 40

/obj/structure/blueprint/display_case
	name = "wooden display case"
	target_structure = /obj/structure/showpiece/display/case
	reqs = list(PART_PLANKS = 6, /obj/item/stack/glass = 1)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 60

/obj/structure/blueprint/display_case/glass
	name = "glass display case"
	target_structure = /obj/structure/showpiece/display/case/glass
	reqs = list(/obj/item/stack/glass = 4, /obj/item/ingot = 1)

/// The picture of a case is in two layers, and a blueprint shows one.
/obj/structure/blueprint/display_case/structure_overlay()
	var/obj/structure/showpiece/display/case/kind = target_structure
	var/mutable_appearance/M = ..()
	M.icon = initial(kind.icon)
	M.icon_state = "[initial(kind.icon_state)]_plan"
	return M

#undef SHOW_TREASURES
#undef SHOW_TROPHIES
#undef SHOW_FINERY
#undef SHOW_ARMS
#undef SHOW_BOOKS
#undef SHOW_BY_HAND
#undef SHOW_LEAST_GRADE
#undef SHOW_SCALE
#undef SHOW_WIDTH
#undef CASE_LOCK_TIME
