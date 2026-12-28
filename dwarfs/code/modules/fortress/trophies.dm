// Trophies: the head, horn, fang or shell of a great beast that was killed here, cut from its body with
// a blade. A trophy is worth a good deal, and dwarves put it on show by themselves where
// a pedestal or display case waits for one (crafts/displays.dm). Its killer goes into the
// chronicle with it, and the kill is a subject for statues (statue_subjects.dm).

#define TROPHY_TIME (8 SECONDS)

/// What is cut from a beast of kind: list("name", "state", "color").
/proc/trophy_of(kind)
	var/static/list/trophies = list(
		"dragon" = list("name" = "head", "state" = "head_dragon", "color" = "#ff8060"),
		"cave dragon" = list("name" = "head", "state" = "head_dragon"),
		"hydra" = list("name" = "head", "state" = "head_hydra"),
		"roc" = list("name" = "head", "state" = "head_roc"),
		"bronze colossus" = list("name" = "head", "state" = "head_colossus"),
		"spider" = list("name" = "fang", "state" = "fang_spider"),
		"brute" = list("name" = "horn", "state" = "horn_brute"),
		"blob" = list("name" = "shell", "state" = "shell_blob"),
	)
	return trophies[kind]

/obj/item/trophy
	name = "trophy"
	desc = "It wants a pedestal or a display case."
	icon = 'dwarfs/icons/items/statues.dmi'
	icon_state = "head_dragon"
	inhand_icon_state = "head_dragon"
	lefthand_file = 'dwarfs/icons/mob/inhand/statues_left.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/statues_right.dmi'
	w_class = WEIGHT_CLASS_BULKY
	throw_range = 2
	craft_value = 60
	/// The beast it is from, and who killed that.
	var/beast
	var/killer

/obj/item/trophy/craft_notes()
	. = ..()
	if(killer)
		. += "[html_encode(beast)] was killed by [html_encode(killer)]."

/// Makes this the trophy of a beast of kind.
/obj/item/trophy/proc/set_beast(kind, beast_name, killer_name)
	var/list/look = trophy_of(kind)
	if(!look)
		return
	beast = beast_name
	killer = killer_name
	name = "[look["name"]] of [beast_name]"
	icon_state = look["state"]
	inhand_icon_state = look["state"]
	if(look["color"])
		add_atom_colour(look["color"], FIXED_COLOUR_PRIORITY)

/mob/living/simple_animal/hostile/cave_dragon
	/// TRUE once its trophy was cut off.
	var/trophy_taken = FALSE

/// What kind of beast it is, for its trophy and its statues.
/mob/living/simple_animal/hostile/cave_dragon/proc/beast_kind()
	return "cave dragon"

/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast_kind()
	return kind

/mob/living/simple_animal/hostile/cave_dragon/forgotten/beast_kind()
	return body_plan

/// Who killed it, where that is known.
/mob/living/simple_animal/hostile/cave_dragon/proc/beast_killer()
	return null

/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast_killer()
	return slayer

/mob/living/simple_animal/hostile/cave_dragon/forgotten/beast_killer()
	return lastattacker

/mob/living/simple_animal/hostile/cave_dragon/forgotten/death(gibbed)
	. = ..()
	GLOB.fortress.forgotten_beast_killed(src)

/// A forgotten beast is dead: the chronicle tells who killed it.
/datum/fortress_state/proc/forgotten_beast_killed(mob/living/simple_animal/hostile/cave_dragon/forgotten/beast)
	var/killer = beast.beast_killer()
	if(note_kill(beast.real_name, beast.body_plan, killer))
		add_chronicle("[beast.real_name] was slain[killer ? " by [killer]" : ""].")

/mob/living/simple_animal/hostile/cave_dragon/examine(mob/user)
	. = ..()
	if(stat == DEAD && !trophy_taken)
		. += span_notice("Its [trophy_of(beast_kind())["name"]] would make a trophy. Use a sharp blade on it.")

/mob/living/simple_animal/hostile/cave_dragon/attackby(obj/item/I, mob/living/user, params)
	if(stat != DEAD || trophy_taken || !I.get_sharpness())
		return ..()
	take_trophy(I, user)
	return TRUE

/// user cuts its trophy off with I. Returns it, or null.
/mob/living/simple_animal/hostile/cave_dragon/proc/take_trophy(obj/item/I, mob/living/user)
	var/list/look = trophy_of(beast_kind())
	to_chat(user, span_notice("You start cutting off [src]'s [look["name"]]..."))
	playsound(src, 'sound/effects/butcher.ogg', 50, TRUE, -1)
	user.limb_work_as("butcher")
	if(!do_after(user, TROPHY_TIME * user.get_skill_modifier(/datum/skill/butchering, SKILL_SPEED_MODIFIER), src))
		return null
	if(QDELETED(src) || QDELETED(user) || QDELETED(I) || stat != DEAD || trophy_taken || user.stat != CONSCIOUS || !user.is_holding(I) || !same_storey(user, src))
		return null
	. = cut_trophy()
	user.adjust_experience(/datum/skill/butchering, 25)
	user.visible_message(span_notice("[user] cuts off [src]'s [look["name"]]."), span_notice("You cut off [src]'s [look["name"]]."))

/// Leaves its trophy beside it. Returns that.
/mob/living/simple_animal/hostile/cave_dragon/proc/cut_trophy()
	trophy_taken = TRUE
	var/obj/item/trophy/T = new(drop_location())
	if(storey_of(src))
		T.set_storey(storey_of(src))
	T.set_beast(beast_kind(), real_name == initial(name) ? "a [real_name]" : real_name, beast_killer())
	T.grade = 5 // it is not a dwarf's work, but as dear as fine work
	record_created_wealth(T)
	return T

#undef TROPHY_TIME
