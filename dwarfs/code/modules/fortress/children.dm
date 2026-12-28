// Children (Fortress Mode), after Dwarf Fortress: small dwarves who play, help a little, and grow up.
//
// - A child is a dwarf of the fortress that nobody can play or wake. It runs under the dwarf AI
//   with days of its own (dwarf_ai/dwarf_children.dm).
// - It takes no part in what is for grown dwarves: squads, positions, votes, moods and trials.
//   Raiders and beasts leave it alone. A goblin snatcher is after children first (snatchers.dm).
// - It stays dressed, and it drinks no ale.
// - After two years it comes of age, takes up a trade of its parents and can be played.

/// From birth until it comes of age, the time in its mother's arms included.
#define CHILD_MINUTES (CARAVAN_YEAR_MINUTES * 2.25)
/// How big it is when it starts to walk, and in its second year.
#define CHILD_SIZE_SMALL 0.7
#define CHILD_SIZE_BIG 0.85
/// The years a child counts in that time.
#define CHILD_YEARS 18
#define KIN_NEAR_RANGE 3

/mob/living/carbon/human
	/// When this child was born (caravan_minutes), or null for a grown person.
	var/child_born
	var/tmp/child_size = 1

/mob/living/carbon/human/proc/is_child()
	return !isnull(child_born)

/datum/outfit/dwarf/child
	name = "Dwarf Child"
	belt = null
	belt_materials = null

/// Makes the child in record (new_baby(), with "born") at T. Returns it.
/proc/make_fortress_child(turf/T, storey, list/record)
	RETURN_TYPE(/mob/living/carbon/human)
	var/mob/living/carbon/human/H = new(T)
	if(!isdwarf(H))
		H.set_species(/datum/species/dwarf, icon_update = FALSE)
	randomize_human(H)
	if(storey)
		H.set_storey(storey)
	H.gender = record["gender"]
	H.body_type = H.gender
	H.real_name = record["name"]
	H.name = H.real_name
	H.dna.real_name = H.real_name
	H.hairstyle = random_hairstyle(H.gender)
	var/list/look = record["look"]
	for(var/name in list("hair_color", "eye_color", "skin_tone"))
		if(look?[name])
			H.vars[name] = look[name]
	H.facial_hair_color = H.hair_color
	H.equipOutfit(/datum/outfit/dwarf/child)
	H.become_child(record["born"])
	H.update_body()
	H.update_hair()
	H.update_body_parts()
	dwarf_ai_take(H)
	return H

/// Makes this dwarf a child born at that minute. Its clothes have to be on already.
/mob/living/carbon/human/proc/become_child(born)
	child_born = born
	fortress_profession = null
	facial_hairstyle = "Shaved"
	ADD_TRAIT(src, TRAIT_PACIFISM, CHILD_TRAIT)
	child_keep_dressed()
	child_update_age()
	update_hair()

/// A child is never without its clothes: they can't be taken off it, and it gets new ones when they are gone.
/mob/living/carbon/human/proc/child_keep_dressed()
	if(!w_uniform)
		equip_to_slot_if_possible(new /obj/item/clothing/under/tunic/random(src), ITEM_SLOT_ICLOTHING, TRUE, TRUE, TRUE, TRUE, TRUE)
	if(w_uniform)
		ADD_TRAIT(w_uniform, TRAIT_NODROP, CHILD_TRAIT)

/// How far this child is on its way to coming of age, from 0 to 1.
/mob/living/carbon/human/proc/childhood()
	return clamp((GLOB.fortress.caravan_minutes - child_born) / CHILD_MINUTES, 0, 1)

/mob/living/carbon/human/proc/child_update_age()
	var/grown = childhood()
	age = clamp(round(grown * CHILD_YEARS), 1, CHILD_YEARS - 1)
	set_child_size(grown < 0.5 ? CHILD_SIZE_SMALL : CHILD_SIZE_BIG)

/// Draws this person at size, with the feet where they were.
/mob/living/carbon/human/proc/set_child_size(size)
	if(child_size == size)
		return
	child_size = size
	var/matrix/M = matrix()
	if(size != 1)
		M.Scale(size)
		M.Translate(0, -world.icon_size / 2 * (1 - size))
	if(lying_angle)
		M.Turn(lying_angle)
	transform = M

/// Comes of age: it is as big as the others, has a trade, and can be played.
/mob/living/carbon/human/proc/come_of_age()
	var/datum/fortress_state/fort = GLOB.fortress
	child_born = null
	age = CHILD_YEARS
	set_child_size(1)
	REMOVE_TRAIT(src, TRAIT_PACIFISM, CHILD_TRAIT)
	if(w_uniform)
		REMOVE_TRAIT(w_uniform, TRAIT_NODROP, CHILD_TRAIT)
	if(gender == MALE)
		facial_hairstyle = random_facial_hairstyle(gender)
	update_hair()
	var/list/trades = list()
	for(var/name in fort.parents_of(real_name))
		var/mob/living/carbon/human/parent = fort.dwarf_named(name)
		if(!parent)
			continue
		SEND_SIGNAL(parent, COMSIG_ADD_MOOD_EVENT, "child_grown", /datum/mood_event/child_grown, null, null, real_name)
		if(parent.fortress_profession in home_migrant_professions())
			trades += parent.fortress_profession
	if(!length(trades))
		trades = assoc_to_keys(home_migrant_professions())
	fortress_profession = pick(trades)
	var/skill_type = embark_skills()[home_migrant_professions()[fortress_profession]][2]
	if(get_skill_level(skill_type) < SKILL_LEVEL_NOVICE)
		set_experience(skill_type, SKILL_EXP_LIST[SKILL_LEVEL_NOVICE], TRUE)
	SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, "child_grown", /datum/mood_event/came_of_age)
	var/text = "[real_name] has come of age, and is a [lowertext(fortress_profession)] now."
	fort.add_chronicle(text)
	tell_dwarves(span_boldnotice(text))
	if(!dwarf_ai_allowed(src))
		dwarf_ai_release(src)

/// Every half minute: children grow, and cheer their parents by being near.
/datum/fortress_state/proc/check_children()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(!H.is_child() || H.stat == DEAD)
			continue
		if(H.childhood() >= 1 && H.stat == CONSCIOUS && isturf(H.loc))
			H.come_of_age()
			continue
		H.child_keep_dressed()
		H.child_update_age()
		if(H.stat != CONSCIOUS)
			continue
		for(var/name in parents_of(H.real_name))
			var/mob/living/carbon/human/parent = dwarf_named(name)
			if(parent && parent.stat == CONSCIOUS && parent.z == H.z && get_dist(parent, H) <= KIN_NEAR_RANGE && same_storey(parent, H))
				SEND_SIGNAL(parent, COMSIG_ADD_MOOD_EVENT, "family_near", /datum/mood_event/family_near, null, null, H.real_name)
				SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "family_near", /datum/mood_event/family_near, null, null, name)

/// TRUE for whoever raiders and beasts let be: a child, unless they have reason of their own.
/proc/spared_as_child(mob/living/M)
	var/mob/living/carbon/human/H = M
	return istype(H) && H.is_child()

/// TRUE when a child won't drink from thing: there is ale in it, or something as strong.
/proc/child_refuses_drink(atom/thing)
	return thing?.reagents && dwarf_ai_drink_quality(thing.reagents) >= 2

/datum/mood_event/family_near
	mood_change = 2
	timeout = 5 MINUTES

/datum/mood_event/family_near/add_effects(name)
	description = span_nicegreen("I was with [name || "my family"].\n")

/datum/mood_event/child_grown
	mood_change = 4
	timeout = 30 MINUTES

/datum/mood_event/child_grown/add_effects(name)
	description = span_nicegreen("[name || "My child"] has come of age.\n")

/datum/mood_event/came_of_age
	description = span_nicegreen("I am grown up now.\n")
	mood_change = 4
	timeout = 30 MINUTES

/datum/mood_event/child_played
	description = span_nicegreen("I played.\n")
	mood_change = 3
	timeout = 10 MINUTES

/datum/mood_event/child_played/add_effects(name)
	if(name)
		description = span_nicegreen("I played with [name].\n")

#undef CHILD_MINUTES
#undef CHILD_SIZE_SMALL
#undef CHILD_SIZE_BIG
#undef CHILD_YEARS
#undef KIN_NEAR_RANGE
