// Families (Fortress Mode), after Dwarf Fortress: marriages, births, and who is whose kin.
//
// - Two kindred spirits nobody plays marry of their own accord. A player proposes on the People
//   page (relationships.dm).
// - A married woman and man, both dwarves, may have a child. Those nobody plays do so by
//   themselves. A dwarf that belongs to a player only does once its player has said that they
//   hope for a child, on the People page.
// - She expects for a season, then carries the baby for another. After that it runs about as
//   a child (children.dm).
// - Parents, children, brothers and sisters are kin: they never marry, and grieve for each other.
//
// Times are minutes of play (caravan_minutes). Kin are kept by real name, like bonds, and
// saved with the fortress.

/// How long a woman expects, and how long she carries the baby.
#define EXPECTING_MINUTES (CARAVAN_YEAR_MINUTES / 4)
#define BABY_MINUTES (CARAVAN_YEAR_MINUTES / 4)
/// The least time between two births of one mother.
#define BIRTH_REST_MINUTES CARAVAN_YEAR_MINUTES
/// The chance each half minute that a couple who may have a child expect one.
#define CONCEIVE_CHANCE 4
/// The chance each half minute that two kindred spirits side by side marry.
#define WEDDING_CHANCE 15
#define WEDDING_RANGE 3
/// The chance that a band of migrants brings a couple with a child.
#define MIGRANT_FAMILY_CHANCE 35
/// One child for so many grown dwarves, and never fewer than CHILDREN_LEAST or more than CHILDREN_MOST.
#define ADULTS_PER_CHILD 3
#define CHILDREN_LEAST 2
#define CHILDREN_MOST 12
/// How well a child knows its parents, and brothers and sisters each other, from the start.
#define BOND_PARENT 120
#define BOND_SIBLING 60

/datum/fortress_state
	/// Name = list("mother", "father", "gender") of everybody whose parents are known.
	var/list/families = list()
	/// Expecting mother's name = list("father", "due").
	var/list/expecting = list()
	/// Babies in arms: list(list("name", "gender", "born", "mother", "father", "carrier", "look")).
	var/list/babies = list()
	/// Mother's name = when she last gave birth.
	var/list/last_births = list()
	/// Names of the players' dwarves that hope for a child.
	var/list/child_hopes = list()

// ---- kin --------------------------------------------------------------------

/// Notes whose child name is.
/datum/fortress_state/proc/note_parents(name, gender, mother, father)
	families[name] = list("mother" = mother, "father" = father, "gender" = gender)
	for(var/parent in list(mother, father))
		add_bond(name, parent, BOND_PARENT)
	for(var/sibling in siblings_of(name))
		add_bond(name, sibling, BOND_SIBLING)

/datum/fortress_state/proc/parents_of(name)
	. = list()
	var/list/family = families[name]
	if(family)
		for(var/parent in list(family["mother"], family["father"]))
			if(parent)
				. += parent

/datum/fortress_state/proc/children_of(name)
	. = list()
	for(var/child in families)
		if(name in parents_of(child))
			. += child

/datum/fortress_state/proc/siblings_of(name)
	. = list()
	for(var/parent in parents_of(name))
		. |= children_of(parent)
	. -= name

/// What kin other is to name: "mother", "son", "sister"... or null.
/datum/fortress_state/proc/kin_words(name, other)
	var/list/family = families[name]
	if(family && other)
		if(family["mother"] == other)
			return "mother"
		if(family["father"] == other)
			return "father"
	var/list/other_family = families[other]
	if(!other_family)
		return null
	var/female = other_family["gender"] == FEMALE
	if(name in parents_of(other))
		return female ? "daughter" : "son"
	if(family && length(parents_of(name) & parents_of(other)))
		return female ? "sister" : "brother"
	return null

// ---- weddings ---------------------------------------------------------------

/// TRUE for a dwarf that is nobody's: no player is in it or left it here.
/mob/living/carbon/human/proc/lives_own_life()
	return !client && !fortress_owner && !ps13_discord_mob_played(src)

/// Two kindred spirits nobody plays, side by side, may marry. At most one wedding at a time.
/datum/fortress_state/proc/check_weddings()
	var/list/single = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.lives_own_life() && !H.is_child() && !spouses[H.real_name] && relationship_dwarf(H))
			single += H
	for(var/i in 1 to length(single))
		var/mob/living/carbon/human/A = single[i]
		for(var/j in i + 1 to length(single))
			var/mob/living/carbon/human/B = single[j]
			if(A.z != B.z || get_dist(A, B) > WEDDING_RANGE || !same_storey(A, B) || can_marry(A, B) != TRUE || !prob(WEDDING_CHANCE))
				continue
			hold_wedding(A, B)
			return TRUE
	return FALSE

/// Marries A and B where they stand, for all to see.
/datum/fortress_state/proc/hold_wedding(mob/living/carbon/human/A, mob/living/carbon/human/B)
	marry(A, B)
	A.visible_message(span_notice("[A] and [B] are married!"))
	if(!A.client && !A.buckled)
		A.face_atom(B)
	if(!B.client && !B.buckled)
		B.face_atom(A)
	A.limb_aside("hug")
	B.limb_aside("hug")
	tell_dwarves(span_notice("[A.real_name] and [B.real_name] have married."))

// ---- births -----------------------------------------------------------------

/// Living children and babies, and those on their way.
/datum/fortress_state/proc/count_children()
	. = length(babies) + length(expecting)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && H.is_child())
			.++

/datum/fortress_state/proc/children_cap()
	var/adults = 0
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && !H.is_child())
			adults++
	return clamp(round(adults / ADULTS_PER_CHILD), CHILDREN_LEAST, CHILDREN_MOST)

/// The living dwarf called name, or null.
/datum/fortress_state/proc/dwarf_named(name)
	RETURN_TYPE(/mob/living/carbon/human)
	if(!name)
		return null
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && H.real_name == name)
			return H

/// TRUE when H would have a child: by itself when it is nobody's, else when its player said so.
/datum/fortress_state/proc/hopes_for_child(mob/living/carbon/human/H)
	return H.lives_own_life() || !!child_hopes[H.real_name]

/// The mother of a couple that could have a child together, or null. A and B are married.
/proc/couple_mother(mob/living/carbon/human/A, mob/living/carbon/human/B)
	RETURN_TYPE(/mob/living/carbon/human)
	for(var/mob/living/carbon/human/H in list(A, B))
		if(H.stat == DEAD || H.is_child() || !isdwarf(H) || H.vampire || H.adventurer)
			return null
	if(!A || !B)
		return null
	if(A.gender == FEMALE && B.gender == MALE)
		return A
	if(A.gender == MALE && B.gender == FEMALE)
		return B
	return null

/// Couples who may have a child now, as mother = father.
/datum/fortress_state/proc/hopeful_couples()
	. = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.gender != FEMALE || H.stat == DEAD || !spouses[H.real_name] || expecting[H.real_name])
			continue
		if(!isnull(last_births[H.real_name]) && caravan_minutes < last_births[H.real_name] + BIRTH_REST_MINUTES)
			continue
		var/mob/living/carbon/human/father = dwarf_named(spouses[H.real_name])
		if(father && couple_mother(H, father) == H && hopes_for_child(H) && hopes_for_child(father))
			.[H] = father

/datum/fortress_state/proc/expect_child(mob/living/carbon/human/mother, mob/living/carbon/human/father)
	expecting[mother.real_name] = list("father" = father.real_name, "due" = caravan_minutes + EXPECTING_MINUTES)
	for(var/mob/living/carbon/human/H as anything in list(mother, father))
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "expecting", /datum/mood_event/expecting_child)
		to_chat(H, span_boldnotice((H == mother ? "You are expecting a child!" : "[mother.real_name] is expecting a child!")))

/// mother gives birth. Returns the baby's record.
/datum/fortress_state/proc/give_birth(mob/living/carbon/human/mother, father_name)
	expecting -= mother.real_name
	last_births[mother.real_name] = caravan_minutes
	var/mob/living/carbon/human/father = dwarf_named(father_name)
	var/list/baby = new_baby(mother, father)
	baby["father"] = father_name
	baby["born"] = caravan_minutes
	baby["carrier"] = mother.real_name
	babies += list(baby)
	note_parents(baby["name"], baby["gender"], mother.real_name, father_name)
	mother.update_baby_sling()
	var/word = baby["gender"] == FEMALE ? "daughter" : "son"
	var/text = "[mother.real_name] gave birth to a [word], [baby["name"]]."
	add_chronicle(text)
	tell_dwarves(span_boldnotice(text))
	mother.visible_message(span_notice("[mother] holds a newborn baby."))
	for(var/mob/living/carbon/human/H in list(mother, father))
		SEND_SIGNAL(H, COMSIG_CLEAR_MOOD_EVENT, "expecting")
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "child_born", /datum/mood_event/child_born, null, null, word)
	return baby

/// A child of the two, who may be null, by name, gender and looks.
/proc/new_baby(mob/living/carbon/human/mother, mob/living/carbon/human/father)
	var/gender = pick(MALE, FEMALE)
	var/datum/species/dwarf/species = new
	var/list/baby = list("name" = species.random_name(gender, TRUE), "gender" = gender, "mother" = mother?.real_name, "father" = father?.real_name)
	qdel(species)
	var/mob/living/carbon/human/hair_from = pick(mother || father, father || mother)
	var/mob/living/carbon/human/eyes_from = pick(mother || father, father || mother)
	var/mob/living/carbon/human/skin_from = pick(mother || father, father || mother)
	baby["look"] = list("hair_color" = hair_from.hair_color, "eye_color" = eyes_from.eye_color, "skin_tone" = skin_from.skin_tone)
	return baby

/// Makes this dwarf a woman or a man, beard and all.
/mob/living/carbon/human/proc/become_gender(new_gender)
	if(gender == new_gender)
		return
	gender = new_gender
	body_type = new_gender
	hairstyle = random_hairstyle(gender)
	facial_hairstyle = random_facial_hairstyle(gender)
	update_body()
	update_hair()
	update_body_parts()

/// Two dwarves who come here are married, and have a child with them that appears at T. Returns the child.
/datum/fortress_state/proc/settle_family(mob/living/carbon/human/mother, mob/living/carbon/human/father, turf/T)
	spouses[mother.real_name] = father.real_name
	spouses[father.real_name] = mother.real_name
	add_bond(mother.real_name, father.real_name, INFINITY)
	var/list/record = new_baby(mother, father)
	record["born"] = caravan_minutes - rand(BABY_MINUTES + 10, CARAVAN_YEAR_MINUTES * 1.5)
	var/mob/living/carbon/human/child = make_fortress_child(T, 0, record)
	child.fortress_wave = mother.fortress_wave
	note_parents(child.real_name, child.gender, mother.real_name, father.real_name)
	return child

/// One of a band of migrants may have come with a wife or husband and a child. Returns the child, or null.
/datum/fortress_state/proc/maybe_settle_family(list/migrants, turf/T)
	if(length(migrants) < 3 || !prob(MIGRANT_FAMILY_CHANCE) || count_children() >= children_cap())
		return null
	var/mob/living/carbon/human/mother
	var/mob/living/carbon/human/father
	for(var/mob/living/carbon/human/H as anything in migrants)
		if(H.vampire)
			continue
		if(H.gender == FEMALE)
			mother ||= H
		else
			father ||= H
	return mother && father ? settle_family(mother, father, T) : null

// ---- babies in arms ---------------------------------------------------------

/// The baby H carries, or null.
/datum/fortress_state/proc/baby_of(mob/living/carbon/human/H)
	RETURN_TYPE(/list)
	for(var/list/baby as anything in babies)
		if(baby["carrier"] == H.real_name)
			return baby

/// TRUE when H is here and well enough to hold a baby.
/proc/can_hold_baby(mob/living/carbon/human/H)
	return H && H.stat != DEAD && isturf(get_turf(H)) && !H.is_child() && !H.beast_form && !H.snatched && !H.vampire

/// Who takes the baby when nobody has it: a parent, else grown kin, else whoever is nearest to at.
/datum/fortress_state/proc/baby_keeper(list/baby, atom/at)
	RETURN_TYPE(/mob/living/carbon/human)
	for(var/name in list(baby["mother"], baby["father"]) + siblings_of(baby["name"]))
		var/mob/living/carbon/human/H = dwarf_named(name)
		if(can_hold_baby(H) && !baby_of(H))
			return H
	var/best = INFINITY
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		// Nobody hands a player a baby that isn't theirs, unless there is no other.
		if(!can_hold_baby(H) || baby_of(H))
			continue
		var/distance = (at ? get_dist(at, H) : 0) + (H.lives_own_life() ? 0 : 1000)
		if(distance < best)
			best = distance
			. = H

/// Sees that every baby is held by somebody, and that those old enough start to walk.
/datum/fortress_state/proc/check_babies()
	for(var/list/baby as anything in babies.Copy())
		var/mob/living/carbon/human/carrier = dwarf_named(baby["carrier"])
		if(!can_hold_baby(carrier))
			carrier = baby_keeper(baby, carrier)
			baby["carrier"] = carrier?.real_name
			if(!carrier)
				continue
			carrier.visible_message(span_notice("[carrier] takes [baby["name"]], the baby, in [carrier.p_their()] arms."), span_boldnotice("You take [baby["name"]], the baby, in your arms."))
		if(caravan_minutes >= baby["born"] + BABY_MINUTES)
			baby_walks(baby, carrier)
	for(var/mob/living/carbon/human/H as anything in GLOB.human_list) // the dead among them
		H.update_baby_sling()

/// The baby gets down from its carrier's arms, a child from now on. Returns it.
/datum/fortress_state/proc/baby_walks(list/baby, mob/living/carbon/human/carrier)
	babies -= list(baby)
	carrier.update_baby_sling()
	var/mob/living/carbon/human/child = make_fortress_child(get_turf(carrier), storey_of(carrier), baby)
	child.visible_message(span_notice("[child] takes [child.p_their()] first steps."))
	add_chronicle("[child.real_name] took [child.p_their()] first steps.")
	return child

/// Shows the baby in a sling over the clothes of whoever carries it.
/mob/living/carbon/human/proc/update_baby_sling()
	var/carries = !!GLOB.fortress?.baby_of(src)
	if(carries == !!overlays_standing[BABY_SLING_LAYER])
		return
	remove_overlay(BABY_SLING_LAYER)
	if(carries)
		overlays_standing[BABY_SLING_LAYER] = mutable_appearance('dwarfs/icons/mob/baby_sling.dmi', "sling", -BABY_SLING_LAYER)
		apply_overlay(BABY_SLING_LAYER)

// ---- every half minute ------------------------------------------------------

/datum/fortress_state/proc/check_families()
	check_babies()
	check_children()
	if(!anyone_playing())
		return
	check_weddings()
	for(var/name in expecting.Copy())
		var/mob/living/carbon/human/mother = dwarf_named(name)
		if(!mother)
			if(!is_held_or_away(name))
				expecting -= name
			continue
		if(caravan_minutes >= expecting[name]["due"] && can_hold_baby(mother) && !baby_of(mother))
			give_birth(mother, expecting[name]["father"])
	if(count_children() >= children_cap())
		return
	var/list/couples = hopeful_couples()
	for(var/mob/living/carbon/human/mother as anything in couples)
		if(prob(CONCEIVE_CHANCE))
			expect_child(mother, couples[mother])
			return

/// TRUE while the dwarf called name lives, but not here: a captive, or out with a squad.
/datum/fortress_state/proc/is_held_or_away(name)
	for(var/list/entry as anything in captives)
		if(entry["name"] == name)
			return TRUE
	for(var/id in missions)
		var/datum/fortress_mission/M = missions[id]
		for(var/list/soldier as anything in M.party)
			if(soldier["name"] == name)
				return TRUE
	return is_in_garrison(name)

/// What the People page says of H's family, beside what H is to whoever is looking.
/datum/fortress_state/proc/family_notes(mob/living/carbon/human/H)
	. = list()
	if(H.is_child())
		var/list/parents = parents_of(H.real_name)
		if(length(parents))
			. += "child of [english_list(parents)]"
	if(expecting[H.real_name])
		. += "expecting a child"
	if(!isdwarf(H))
		. += "came here as a visitor"
	var/list/baby = baby_of(H)
	if(baby)
		. += "carries [baby["name"]], a baby"

// ---- saving -----------------------------------------------------------------

/datum/fortress_state/proc/families_save_record(list/record)
	record["families"] = list("kin" = families, "expecting" = expecting, "babies" = babies, "births" = last_births, "hopes" = child_hopes)

/datum/fortress_state/proc/families_load_record(list/record)
	families = list()
	expecting = list()
	babies = list()
	last_births = list()
	child_hopes = list()
	var/list/saved = record["families"]
	if(!islist(saved))
		return
	for(var/name in saved["kin"])
		var/list/family = saved["kin"][name]
		if(islist(family))
			families[name] = list("mother" = family["mother"], "father" = family["father"], "gender" = family["gender"])
	for(var/name in saved["expecting"])
		var/list/entry = saved["expecting"][name]
		if(islist(entry) && isnum(entry["due"]))
			expecting[name] = list("father" = entry["father"], "due" = entry["due"])
	for(var/list/baby in saved["babies"])
		if(istext(baby["name"]) && isnum(baby["born"]))
			babies += list(baby)
	for(var/name in saved["births"])
		if(isnum(saved["births"][name]))
			last_births[name] = saved["births"][name]
	for(var/name in saved["hopes"])
		child_hopes[name] = TRUE

/datum/mood_event/expecting_child
	description = span_nicegreen("We are going to have a child.\n")
	mood_change = 3
	timeout = 30 MINUTES

/datum/mood_event/child_born
	mood_change = 6
	timeout = 30 MINUTES

/datum/mood_event/child_born/add_effects(word)
	description = span_nicegreen("I have a new [word || "child"].\n")

/datum/mood_event/grief/child
	mood_change = -8
	timeout = 40 MINUTES

#undef EXPECTING_MINUTES
#undef BABY_MINUTES
#undef BIRTH_REST_MINUTES
#undef CONCEIVE_CHANCE
#undef WEDDING_CHANCE
#undef WEDDING_RANGE
#undef MIGRANT_FAMILY_CHANCE
#undef ADULTS_PER_CHILD
#undef CHILDREN_LEAST
#undef CHILDREN_MOST
#undef BOND_PARENT
#undef BOND_SIBLING
