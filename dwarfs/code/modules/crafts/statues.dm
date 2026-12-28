// Statues, after Dwarf Fortress. A mason carves one from stone at the craftsdwarf's table, a smith
// casts one in metal at the workbench. What it shows comes from the fortress's own story
// (fortress/statue_subjects.dm): a player who makes one picks it.
//
// A statue is carried in both arms. It is set up on the tile in front of whoever holds it, or where a blueprint
// for one was marked out; a builder's hammer takes it down again. What it gives a room and those
// who pass by is in showpieces.dm. Art: tools/sprites/create_statues.py.

#define STATUE_SET_UP_TIME (5 SECONDS)
/// What a statue is worth beyond its stone or metal.
#define STATUE_VALUE 40
#define STATUE_BEAUTY 30

/// What makes a statue this one: the same on the thing carried and the one that stands.
/proc/copy_statue(obj/from, obj/copy)
	copy.desc = "[initial(copy.desc)][replacetext(from.desc, initial(from.desc), "")]" // an artifact's tells of its maker
	for(var/name in list("name", "subject_title", "subject_text", "subject_who", "figure", "maker", "grade"))
		copy.vars[name] = from.vars[name]
	if(from.materials)
		copy.apply_material(from.materials)

/// What a look at a statue tells of the picture and who made it.
/proc/statue_notes(subject_text, maker)
	. = list()
	if(subject_text)
		. += "It shows [html_encode(subject_text)]."
	if(maker)
		. += "It was made by [html_encode(maker)]."

// ---- the one that is carried ------------------------------------------------

/obj/item/statue
	name = "statue"
	desc = "It is heavy. Use it in your hand to set it up on the tile in front of you."
	icon = 'dwarfs/icons/items/statues.dmi'
	icon_state = "founder_1"
	inhand_icon_state = "statue"
	lefthand_file = 'dwarfs/icons/mob/inhand/statues_left.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/statues_right.dmi'
	w_class = WEIGHT_CLASS_BULKY
	force = 8
	throw_range = 1
	materials = /datum/material/stone
	craft_value = STATUE_VALUE
	/// See fortress/statue_subjects.dm.
	var/subject_title
	var/subject_text
	/// The name of the dwarf it shows.
	var/subject_who
	var/figure = "founder_1"
	var/maker

/obj/item/statue/stone
	name = "stone statue"

/obj/item/statue/metal
	name = "metal statue"
	materials = /datum/material/iron

/obj/item/statue/Initialize(mapload)
	. = ..()
	if(!subject_text)
		show_subject(GLOB.fortress.any_statue_subject())

/obj/item/statue/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/statue/update_icon_state()
	icon_state = figure
	return ..()

/// Makes it a statue of subject, one of statue_subjects(). It keeps a name of its own.
/obj/item/statue/proc/show_subject(list/subject)
	var/own_name = !!findtext(name, ", [initial(name)]") // an artifact's (fortress/moods.dm)
	subject_title = subject["title"]
	subject_text = subject["text"]
	subject_who = subject["who"]
	figure = subject["figure"]
	if(!own_name)
		apply_grade_name()
	update_appearance(UPDATE_ICON_STATE)

/obj/item/statue/apply_grade_name()
	var/symbol = obj_flags & USES_GRADES ? grade_symbol(grade) : ""
	name = "[symbol]statue of [subject_title][symbol]"

/obj/item/statue/crafted_out_of(list/parts, mob/user)
	. = ..()
	maker = user?.real_name
	var/obj/part = length(parts) ? parts[1] : null
	var/obj/structure/crafter/bench = part?.loc
	var/list/subject = istype(bench) ? bench.selected_recipe?.statue_subject : null
	if(subject)
		show_subject(subject)
	if(grade >= 5)
		GLOB.fortress.add_chronicle("[maker || "Someone"] made a [engraving_quality(grade)] statue of [subject_title].")

/obj/item/statue/craft_notes()
	return ..() + statue_notes(subject_text, maker)

/// The tile before user, when a statue can stand there, or null.
/obj/item/statue/proc/room_before(mob/living/user)
	var/turf/T = get_step(user, user.dir)
	return statue_has_room(T, storey_of(user), user) ? T : null

/// TRUE when a statue can stand on storey of T.
/proc/statue_has_room(turf/T, storey, atom/movable/but)
	return T && storey_floor_at(T, storey) && storey_walkable(T, storey) && !T.is_blocked_turf(FALSE, but, storey = storey)

/obj/item/statue/attack_self(mob/living/user)
	. = ..()
	if(.)
		return
	var/turf/T = room_before(user)
	if(!T)
		to_chat(user, span_warning("There is no room for [src] in front of you."))
		return TRUE
	set_up(user, T)
	return TRUE

/// user sets it up on T, beside them. Returns the statue that stands there, or null.
/obj/item/statue/proc/set_up(mob/living/user, turf/T)
	var/storey = storey_of(user)
	to_chat(user, span_notice("You start setting up [src]..."))
	user.face_atom(T)
	user.limb_work_as("put low")
	if(!do_after(user, STATUE_SET_UP_TIME, T) || QDELETED(src) || QDELETED(user) || user.stat != CONSCIOUS || !user.is_holding(src))
		return null
	if(storey_of(user) != storey || get_dist(user, T) > 1 || !statue_has_room(T, storey, user))
		to_chat(user, span_warning("There is no room for [src] there any more."))
		return null
	if(!user.temporarilyRemoveItemFromInventory(src))
		return null
	. = stand_on(T, storey)
	user.visible_message(span_notice("[user] sets up [.]."), span_notice("You set up [.]."))

/// Puts the statue on storey of T in place of this. Returns it.
/obj/item/statue/proc/stand_on(turf/T, storey)
	var/obj/structure/showpiece/statue/S = new(T)
	if(storey)
		S.set_storey(storey)
	copy_statue(src, S)
	S.refresh_beauty()
	S.update_appearance()
	S.come_from(0, 5, 2, 0)
	playsound(T, 'sound/effects/stonelock.ogg', 40, TRUE)
	qdel(src)
	return S

// ---- the one that stands ----------------------------------------------------

/obj/structure/showpiece/statue
	name = "statue"
	desc = "It stands on a low plinth."
	icon = 'dwarfs/icons/structures/statues.dmi'
	icon_state = "founder_1"
	base_pixel_x = -8
	pixel_x = -8
	materials = /datum/material/stone
	var/subject_title
	var/subject_text
	var/subject_who
	var/figure = "founder_1"
	var/maker

/obj/structure/showpiece/statue/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/showpiece/statue/update_icon_state()
	icon_state = figure
	return ..()

/obj/structure/showpiece/statue/craft_notes()
	return ..() + "\The [src] is [get_grade_name(sight_grade())]." + statue_notes(subject_text, maker)

/obj/structure/showpiece/statue/sight_grade()
	return clamp(grade || 1, 1, 6)

/obj/structure/showpiece/statue/sight_of()
	return subject_who

/obj/structure/showpiece/statue/beauty_value()
	return sight_grade() * STATUE_BEAUTY

/obj/structure/showpiece/statue/shown_value()
	return STATUE_VALUE * grade_worth(grade)

/obj/structure/showpiece/statue/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM || I.tool_behaviour != TOOL_BUILDER_HAMMER)
		return ..()
	to_chat(user, span_notice("You start taking [src] down..."))
	if(!I.use_tool(src, user, STATUE_SET_UP_TIME, volume = 50, used_skill = /datum/skill/construction) || QDELETED(src) || QDELETED(user) || !same_storey(user, src) || !user.Adjacent(src))
		return TRUE
	user.visible_message(span_notice("[user] takes down [src]."), span_notice("You take down [src]."))
	take_down()
	return TRUE

/// Leaves the statue lying here, to be carried off. Returns it.
/obj/structure/showpiece/statue/proc/take_down()
	var/path = ispath(materials, /datum/material/stone) || ispath(materials, /datum/material/sandstone) ? /obj/item/statue/stone : /obj/item/statue/metal
	var/obj/item/statue/S = new path(drop_location())
	if(storey_of(src))
		S.set_storey(storey_of(src))
	copy_statue(src, S)
	S.update_stats(grade)
	S.update_appearance()
	qdel(src)
	return S

// ---- making one -------------------------------------------------------------

/datum/crafter_recipe
	/// What the statue made now will show, as its maker chose.
	var/tmp/list/statue_subject

/// Asks a player what the statue shall show. Closing the window leaves it to chance.
/proc/pick_statue_subject(mob/user)
	var/static/list/icons = list("place" = "monument", "leader" = "crown", "founder" = "person-digging", "god" = "hands-praying", "beast" = "dragon", "battle" = "shield", "artifact" = "gem", "dead" = "cross")
	var/list/subjects = GLOB.fortress.statue_subjects()
	var/list/lines = list()
	for(var/i in 1 to length(subjects))
		var/list/subject = subjects[i]
		lines += list(pick_line("[i]", capitalize(subject["title"]), capitalize(subject["text"]), null, icons[subject["kind"]]))
	var/answer = text2num(pick_one(user, "Statue", "What will the statue show?", lines))
	return answer ? subjects[answer] : null

/datum/crafter_recipe/craft_recipe/stone_statue
	name = "stone statue"
	reqs = list(/obj/item/stack/sheet/stone = 6)
	result = /obj/item/statue/stone
	affecting_skill = /datum/skill/masonry
	crafting_time = 30 SECONDS
	exp_gain = 25

/datum/crafter_recipe/craft_recipe/stone_statue/start_crafting(mob/user)
	. = ..()
	statue_subject = pick_statue_subject(user)

/datum/crafter_recipe/workbench_recipe/metal_statue
	name = "metal statue"
	reqs = list(/obj/item/ingot = 3)
	result = /obj/item/statue/metal
	affecting_skill = /datum/skill/smithing
	crafting_time = 30 SECONDS
	exp_gain = 25

/datum/crafter_recipe/workbench_recipe/metal_statue/start_crafting(mob/user)
	. = ..()
	statue_subject = pick_statue_subject(user)

// ---- marking out a place for one --------------------------------------------

/obj/structure/blueprint/statue
	name = "statue"
	desc = "A place for a statue. Any finished statue will do."
	target_structure = /obj/structure/showpiece/statue
	reqs = list(/obj/item/statue = 1)
	cat = BLUEPRINT_CAT_DECORATION
	build_time = STATUE_SET_UP_TIME
	build_exp = 20

/obj/structure/blueprint/statue/get_req(obj/O)
	return istype(O, /obj/item/statue) ? /obj/item/statue : ..()

/obj/structure/blueprint/statue/structure_overlay()
	var/mutable_appearance/M = ..()
	M.pixel_x = -8
	return M

/// The statue that was brought stands here now. It is not counted among what was made a second time.
/obj/structure/blueprint/statue/spawn_structure(turf/spawn_turf, list/_materials)
	var/obj/item/statue/brought = locate() in src
	if(!brought)
		return FALSE
	brought.stand_on(spawn_turf, storey)
	return TRUE

#undef STATUE_SET_UP_TIME
#undef STATUE_VALUE
#undef STATUE_BEAUTY
