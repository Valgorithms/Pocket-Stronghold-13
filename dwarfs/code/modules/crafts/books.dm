// Bookmaking: at a scribe's desk string or dry hide becomes a quire of blank sheets. Somebody writes in it, and at the
// desk again it is bound in leather into a codex. A codex can be read, copied and kept in a bookcase.
//
// A writer tells an event of the fortress, or what they know of a skill. Such a manual teaches whoever knows less than
// its writer did, once. Scholars write treatises, which teach more (fortress/libraries.dm).

#define WRITE_TIME (20 SECONDS)
#define READ_TIME (15 SECONDS)
#define BOOKCASE_BOOKS 10
/// What a manual of the lowest grade teaches, and each grade above it.
#define MANUAL_EXPERIENCE 40
#define MANUAL_EXPERIENCE_GRADE 15
/// A skill has to be known this well to write about it.
#define MANUAL_LEVEL SKILL_LEVEL_COMPETENT

/datum/skill/writing
	name = "Writing"
	title = "Writer"
	desc = "Write in quires and bind them. A better writer works faster, and more is learned from their manuals."
	modifiers = list(
		SKILL_SPEED_MODIFIER = list(1.5, 1.4, 1.3, 1.2, 1.1, 1, 0.9, 0.8, 0.7, 0.6, 0.5)
		)

/obj/structure/crafter/scribe_desk
	name = "scribe's desk"
	desc = "A desk with ink and a quill, for making quires and binding books."
	icon = 'dwarfs/icons/structures/crafts.dmi'
	icon_state = "scribe_desk"
	density = TRUE
	used_recipe_type = /datum/crafter_recipe/scribe_recipe
	craft_sound = 'dwarfs/sounds/structures/crafters/mason.ogg'
	limb_work = "sew"

/obj/structure/blueprint/scribe_desk
	name = "scribe's desk"
	target_structure = /obj/structure/crafter/scribe_desk
	reqs = list(PART_PLANKS = 8)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 90

/datum/crafter_recipe/scribe_recipe
	affecting_skill = /datum/skill/writing
	crafting_time = 10 SECONDS

/datum/crafter_recipe/scribe_recipe/paper_quire
	name = "paper quire"
	reqs = list(/obj/item/stack/sheet/string = 3)
	result = /obj/item/quire

/datum/crafter_recipe/scribe_recipe/parchment_quire
	name = "parchment quire"
	reqs = list(/obj/item/stack/sheet/dryhide = 1)
	result = /obj/item/quire/parchment

/datum/crafter_recipe/scribe_recipe/codex
	name = "codex"
	reqs = list(/obj/item/written_quire = 1, /obj/item/stack/sheet/leather = 1, /obj/item/stack/sheet/string = 1)
	result = /obj/item/codex

// ---- what is written -----------------------------------------------------------------------

/// Everything that can be read. A blank quire has no title.
/obj/item/writing
	icon = 'dwarfs/icons/items/crafts.dmi'
	w_class = WEIGHT_CLASS_SMALL
	/// What it is called, or null while it is blank.
	var/title
	/// Who wrote it.
	var/author
	/// The event it tells of, if any.
	var/told
	/// The skill it teaches, if any, and how well its writer knew it.
	var/manual_skill
	var/manual_level = 0
	/// How many times as much as a manual it teaches.
	var/depth = 1
	/// The keys of those who learned from it already, each between bars.
	var/learned_by = "|"

/obj/item/writing/get_fuel()
	return 10

/// Takes over what stands in other.
/obj/item/writing/proc/copy_words(obj/item/writing/other)
	title = other.title
	author = other.author
	told = other.told
	manual_skill = other.manual_skill
	manual_level = other.manual_level
	depth = other.depth

/obj/item/writing/craft_notes()
	. = ..()
	if(title)
		. += "It is \"[html_encode(title)]\" by [html_encode(author)]."

/// user reads it, standing at the thing it lies on if any. Returns TRUE when they got to its end.
/obj/item/writing/proc/read_through(mob/living/user, atom/lying_on)
	if(!title || DOING_INTERACTION_WITH_TARGET(user, src))
		return FALSE
	to_chat(user, span_notice("You start reading \"[html_encode(title)]\"."))
	user.limb_work_as("read")
	if(!do_after(user, READ_TIME, lying_on || src) || QDELETED(src) || QDELETED(user))
		return FALSE
	if(told)
		to_chat(user, span_notice("It tells of this: [html_encode(told)]"))
	GLOB.fortress.satisfy_need(user, NEED_LEARN)
	var/datum/stockpile/library = GLOB.fortress.location_at(get_turf(user), storey_of(user), FORTRESS_LIBRARY)
	if(library)
		SEND_SIGNAL(user, COMSIG_ADD_MOOD_EVENT, "read_in_library", /datum/mood_event/read_in_library, null, null, library.name)
	teach(user)
	return TRUE

/// What user learns from it. Returns TRUE when they learned something.
/obj/item/writing/proc/teach(mob/living/user)
	if(!ispath(manual_skill, /datum/skill))
		return FALSE
	var/datum/skill/skill = manual_skill
	var/key = "|[fortress_member_key(user)]|"
	if(findtext(learned_by, key))
		to_chat(user, span_notice("You know all that is in it."))
		return FALSE
	if(user.get_skill_level(manual_skill) >= manual_level)
		to_chat(user, span_notice("You know more of [lowertext(initial(skill.name))] than its writer did."))
		return FALSE
	learned_by += copytext(key, 2)
	user.adjust_experience(manual_skill, depth * (MANUAL_EXPERIENCE + MANUAL_EXPERIENCE_GRADE * (max(grade, 1) - 1)))
	to_chat(user, span_notice("You learn something about [lowertext(initial(skill.name))]."))
	return TRUE

/obj/item/quire
	parent_type = /obj/item/writing
	name = "quire"
	desc = "Folded paper sheets, all blank. Use it in your hand to write in it, or use it on a book to copy that."
	icon_state = "quire"

/obj/item/quire/parchment
	desc = "Folded parchment sheets, all blank. Use it in your hand to write in it, or use it on a book to copy that."

/obj/item/written_quire
	parent_type = /obj/item/writing
	name = "written quire"
	desc = "Folded sheets full of writing. A scribe's desk binds them into a codex."
	icon_state = "quire_written"
	craft_value = 5

/obj/item/written_quire/attack_self(mob/user, modifiers)
	read_through(user)

/obj/item/quire/attack_self(mob/user, modifiers)
	var/list/lines = list()
	for(var/list/work as anything in writing_subjects(user))
		lines += list(pick_line(work, work["title"], work["told"] || "Teaches whoever knows less of it than you.", icon = work["skill"] ? "book" : "scroll"))
	var/list/work = pick_one(user, "Write", "What will you write?", lines)
	if(!work || QDELETED(src) || QDELETED(user) || user.incapacitated() || !user.is_holding(src))
		return
	write(user, work)

/obj/item/quire/afterattack(atom/target, mob/user, proximity_flag, click_parameters)
	. = ..()
	if(!proximity_flag || !istype(target, /obj/item/writing))
		return
	var/obj/item/writing/other = target
	if(other.title)
		write(user, null, other)

/// What user could write about: list(title, told, skill, level) each, and for a treatise its depth and topic.
/proc/writing_subjects(mob/living/user)
	. = GLOB.fortress.treatise_subjects(user)
	var/place = embark_site().fortress_name || "the fortress"
	for(var/event in GLOB.fortress.engraving_subjects())
		var/about_place = event == "the fortress itself"
		. += list(list("title" = about_place ? "A description of [place]" : "From the history of [place]", "told" = about_place ? "The halls and people of [place]." : event))
	for(var/path in user.known_skills)
		var/level = user.get_skill_level(path)
		if(level < MANUAL_LEVEL || path == /datum/skill/writing)
			continue
		var/datum/skill/skill = path
		. += list(list("title" = "A manual of [lowertext(initial(skill.name))]", "skill" = path, "level" = level))

/// user fills the quire with work, one of writing_subjects(), or a copy of other. Returns the written quire, or null.
/obj/item/quire/proc/write(mob/living/user, list/work, obj/item/writing/other)
	if(DOING_INTERACTION_WITH_TARGET(user, src))
		return null
	to_chat(user, span_notice((other ? "You start copying \"[html_encode(other.title)]\"." : "You start writing.")))
	user.limb_work_as("write")
	if(!do_after(user, WRITE_TIME * user.get_skill_modifier(/datum/skill/writing, SKILL_SPEED_MODIFIER), src) || QDELETED(src) || QDELETED(user) || !user.is_holding(src))
		return null
	if(other && (QDELETED(other) || !same_storey(user, other) || get_dist(user, other) > 1))
		return null
	var/obj/item/written_quire/done = new(get_turf(user))
	if(other)
		done.copy_words(other)
	else
		done.title = work["title"]
		done.author = user.real_name
		done.told = work["told"]
		done.manual_skill = work["skill"]
		done.manual_level = work["level"] || 0
		done.depth = work["depth"] || 1
		GLOB.fortress.unwritten -= work["topic"]
	done.grade = roll_item_quality(user, /datum/skill/writing, done)
	done.update_stats(done.grade)
	user.adjust_experience(/datum/skill/writing, 10 * done.grade)
	GLOB.fortress.satisfy_need(user, NEED_CREATE)
	record_created_wealth(done)
	to_chat(user, span_notice("You finish \"[html_encode(done.title)]\"."))
	user.temporarilyRemoveItemFromInventory(src)
	hand_over(done, user)
	qdel(src)
	return done

/obj/item/codex
	parent_type = /obj/item/writing
	name = "codex"
	desc = "Sheets bound in leather."
	icon_state = "codex_1"
	craft_value = 10

/obj/item/codex/crafted_out_of(list/parts, mob/user)
	. = ..()
	var/obj/item/writing/quire = locate(/obj/item/written_quire) in parts
	if(quire)
		copy_words(quire)
	icon_state = "codex_[rand(1, 4)]"
	// What it is made of is its binding, not the thread.
	apply_material(/datum/material/leather)

/obj/item/codex/attack_self(mob/user, modifiers)
	read_through(user)

// ---- the bookcase ---------------------------------------------------------------------------

/obj/structure/bookcase
	name = "bookcase"
	desc = "Shelves for books and written quires."
	icon = 'dwarfs/icons/structures/crafts.dmi'
	icon_state = "bookcase_0"
	density = TRUE
	anchored = TRUE

/obj/structure/bookcase/update_icon_state()
	. = ..()
	icon_state = "bookcase_[CEILING(min(length(contents), BOOKCASE_BOOKS) * 5 / BOOKCASE_BOOKS, 1)]"

/obj/structure/bookcase/examine(mob/user)
	. = ..()
	for(var/obj/item/writing/book in contents)
		. += "<br>\"[html_encode(book.title)]\" by [html_encode(book.author)]"

/obj/structure/bookcase/Destroy()
	for(var/obj/item/writing/book in contents)
		book.forceMove(drop_location())
		if(storey_of(src))
			book.set_storey(storey_of(src))
	return ..()

/obj/structure/bookcase/attackby(obj/item/I, mob/user, params)
	if(!istype(I, /obj/item/codex) && !istype(I, /obj/item/written_quire))
		return ..()
	shelve(I, user)
	return TRUE

/obj/structure/bookcase/proc/is_full()
	return length(contents) >= BOOKCASE_BOOKS

/// Puts book on the shelf. Returns TRUE when it stands there.
/obj/structure/bookcase/proc/shelve(obj/item/writing/book, mob/user)
	if(is_full())
		to_chat(user, span_warning("[src] is full."))
		return FALSE
	if(book.loc == user && !user.temporarilyRemoveItemFromInventory(book))
		return FALSE
	book.forceMove(src)
	update_appearance()
	return TRUE

/obj/structure/bookcase/attack_hand(mob/user)
	var/list/lines = list()
	for(var/obj/item/writing/book in contents)
		lines += list(pick_line(book, book.title, "By [book.author]", icon = "book"))
	if(!length(lines))
		to_chat(user, span_notice("[src] is empty."))
		return
	var/obj/item/writing/book = pick_one(user, "Bookcase", "Which book will you take?", lines)
	if(!book || QDELETED(src) || QDELETED(book) || QDELETED(user) || user.incapacitated() || book.loc != src || !user.Adjacent(src) || !same_storey(user, src))
		return
	book.forceMove(get_turf(src))
	hand_over(book, user)
	update_appearance()

/obj/structure/blueprint/bookcase
	name = "bookcase"
	target_structure = /obj/structure/bookcase
	reqs = list(PART_PLANKS = 6)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 60

#undef WRITE_TIME
#undef READ_TIME
#undef BOOKCASE_BOOKS
#undef MANUAL_EXPERIENCE
#undef MANUAL_EXPERIENCE_GRADE
#undef MANUAL_LEVEL
