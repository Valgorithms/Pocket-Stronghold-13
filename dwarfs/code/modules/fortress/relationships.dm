// Relationships (Fortress Mode), after Dwarf Fortress.
//
// Two dwarves grow a bond by talking to each other (fortress_chat()): the AI
// chats when socialising in a tavern, and a player can use Talk (IC tab) on an
// adjacent dwarf. Standing near someone without talking does nothing. A chat is
// worth twice as much in a tavern, and chats between dwarves from the same
// migrant wave (fortress_wave) count more: the strongest bonds are inside one
// wave. Past each threshold the bond is a stronger relationship: acquaintance,
// friend, close friend, kindred spirit.
//
// Two dwarves from different personalities clash into a grudge when one is above
// 60 and the other below 40 on a facet marked grudge-forming as DF specifies
// (personality.dm has_grudge_mismatch). A grudge is the opposite of friendship:
// talking to a grudge gives a bad thought instead of a bond, and the two will
// not grow close while the grudge lasts.
//
// - Friends nearby give a good thought.
// - When a dwarf dies, everyone who was their friend or more, or their spouse,
//   grieves, and a grudge gives a smaller bad thought. A dwarf whose companion
//   animal dies grieves too.
// - Kindred spirits can marry (Relationships, IC tab): the other must say yes.
//
// Bonds and grudges are kept by real name (dwarves keep their names through
// saves) and saved with the fortress.

#define RELATIONSHIP_RANGE 3
/// Dwarves chat when this close, on the same storey.
#define CHAT_RANGE 1
#define BOND_ACQUAINTANCE 10

/mob/living/carbon/human
	/// The wave a dwarf arrived in ("embark", or a migrant wave id): talking to a
	/// dwarf of the same wave grows a stronger bond.
	var/fortress_wave
#define BOND_FRIEND 40
#define BOND_CLOSE_FRIEND 100
#define BOND_KINDRED 200
#define BOND_MAX 400

/datum/fortress_state
	/// "name|name" (sorted) to bond strength.
	var/list/bonds = list()
	/// "name|name" (sorted) where the pair have a grudge.
	var/list/grudges = list()
	/// name to spouse's name, both ways.
	var/list/spouses = list()
	var/relationships_registered = FALSE

/proc/bond_key(name_a, name_b)
	return sorttext(name_a, name_b) > 0 ? "[name_a]|[name_b]" : "[name_b]|[name_a]"

/datum/fortress_state/proc/bond_between(name_a, name_b)
	return bonds[bond_key(name_a, name_b)] || 0

/datum/fortress_state/proc/add_bond(name_a, name_b, amount)
	if(!name_a || !name_b || name_a == name_b)
		return
	var/key = bond_key(name_a, name_b)
	bonds[key] = clamp((bonds[key] || 0) + amount, 0, BOND_MAX)

/// TRUE when the two have a grudge.
/datum/fortress_state/proc/has_grudge(name_a, name_b)
	return !!grudges[bond_key(name_a, name_b)]

/// Adds a grudge between two dwarves. Returns TRUE when it is new.
/datum/fortress_state/proc/add_grudge(name_a, name_b)
	if(!name_a || !name_b || name_a == name_b)
		return FALSE
	var/key = bond_key(name_a, name_b)
	if(grudges[key])
		return FALSE
	grudges[key] = TRUE
	return TRUE

/// The relationship's name, or null for strangers. A grudge comes before any friendship.
/datum/fortress_state/proc/relationship_words(name_a, name_b)
	if(spouses[name_a] == name_b)
		return "spouse"
	if(has_grudge(name_a, name_b))
		return "grudge"
	var/bond = bond_between(name_a, name_b)
	if(bond >= BOND_KINDRED)
		return "kindred spirit"
	if(bond >= BOND_CLOSE_FRIEND)
		return "close friend"
	if(bond >= BOND_FRIEND)
		return "friend"
	if(bond >= BOND_ACQUAINTANCE)
		return "acquaintance"
	return null

/// TRUE when L is a living, awake dwarf of the fortress.
/proc/relationship_dwarf(mob/living/carbon/human/H)
	return istype(H) && H.stat == CONSCIOUS && H.real_name && (H in GLOB.dwarf_list)

/// Two dwarves talk: the pair grow a bond, twice as much in a tavern and half
/// again for the same migrant wave, or fall into a grudge if their personalities
/// clash. max_dist lets a tavern's company chat across the room. Returns the
/// bond added (0 on a grudge or when they cannot talk).
/datum/fortress_state/proc/fortress_chat(mob/living/carbon/human/A, mob/living/carbon/human/B, max_dist = CHAT_RANGE)
	if(A == B || !relationship_dwarf(A) || !relationship_dwarf(B))
		return 0
	if(A.z != B.z || get_dist(A, B) > max_dist || !same_storey(A, B))
		return 0
	if(has_grudge(A.real_name, B.real_name))
		// Talking to someone you hold a grudge against only sours the mood.
		SEND_SIGNAL(A, COMSIG_ADD_MOOD_EVENT, "grudge_talk", /datum/mood_event/grudge_talk, null, null, B.real_name)
		SEND_SIGNAL(B, COMSIG_ADD_MOOD_EVENT, "grudge_talk", /datum/mood_event/grudge_talk, null, null, A.real_name)
		return 0
	// A personality clash on a grudge-forming facet (>60 vs <40) forms a grudge.
	var/datum/personality_profile/pa = A.ensure_personality()
	var/datum/personality_profile/pb = B.ensure_personality()
	var/list/clashes = pa.get_grudge_facets(pb)
	if(length(clashes))
		if(add_grudge(A.real_name, B.real_name))
			SEND_SIGNAL(A, COMSIG_ADD_MOOD_EVENT, "new_grudge", /datum/mood_event/new_grudge, null, null, B.real_name)
			SEND_SIGNAL(B, COMSIG_ADD_MOOD_EVENT, "new_grudge", /datum/mood_event/new_grudge, null, null, A.real_name)
			add_chronicle("[A.real_name] and [B.real_name] fell out.")
		return 0
	var/amount = 1
	if(A.fortress_wave && A.fortress_wave == B.fortress_wave)
		amount = 2
	var/datum/stockpile/tavern = location_at(get_turf(A), storey_of(A), FORTRESS_TAVERN)
	if(tavern && tavern.contains(get_turf(B), storey_of(B)))
		amount *= 2
	add_bond(A.real_name, B.real_name, amount)
	SEND_SIGNAL(A, COMSIG_ADD_MOOD_EVENT, "chatted", /datum/mood_event/chatted, null, null, B.real_name)
	SEND_SIGNAL(B, COMSIG_ADD_MOOD_EVENT, "chatted", /datum/mood_event/chatted, null, null, A.real_name)
	return amount

/// Every half minute: friends nearby cheer each other, and dwarves socialising in a
/// tavern chat with the others there (which grows bonds or forms grudges).
/datum/fortress_state/proc/check_relationships()
	if(!relationships_registered)
		relationships_registered = TRUE
		listen_for_deaths()
	var/list/dwarves = list()
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(relationship_dwarf(H))
			dwarves += H
	for(var/i in 1 to length(dwarves))
		var/mob/living/carbon/human/A = dwarves[i]
		for(var/j in i + 1 to length(dwarves))
			var/mob/living/carbon/human/B = dwarves[j]
			if(A.z != B.z || get_dist(A, B) > RELATIONSHIP_RANGE || !same_storey(A, B))
				continue
			if(spouses[A.real_name] == B.real_name || (bond_between(A.real_name, B.real_name) >= BOND_FRIEND && !has_grudge(A.real_name, B.real_name)))
				SEND_SIGNAL(A, COMSIG_ADD_MOOD_EVENT, "friends_near", /datum/mood_event/friends_near)
				SEND_SIGNAL(B, COMSIG_ADD_MOOD_EVENT, "friends_near", /datum/mood_event/friends_near)
		CHECK_TICK
	// Company in a tavern talks: the socialising pairs there chat.
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind != FORTRESS_TAVERN || !S.tavern_furnished())
			continue
		var/list/inside = S.dwarves_inside()
		if(length(inside) < 2)
			continue
		for(var/i in 1 to length(inside))
			var/mob/living/carbon/human/A = inside[i]
			for(var/j in i + 1 to length(inside))
				fortress_chat(A, inside[j], RELATIONSHIP_RANGE)
		CHECK_TICK

/// One listener for every death in the world: a datum keeps one handler per signal, so
/// justice and grief share it (two registrations replaced each other, and murders went unreported).
/datum/fortress_state/var/deaths_registered = FALSE

/datum/fortress_state/proc/listen_for_deaths()
	if(deaths_registered)
		return
	deaths_registered = TRUE
	RegisterSignal(SSdcs, COMSIG_GLOB_MOB_DEATH, PROC_REF(on_fortress_death))

/datum/fortress_state/proc/on_fortress_death(datum/source, mob/living/dead, gibbed)
	SIGNAL_HANDLER
	if(justice_registered)
		on_mob_death(source, dead, gibbed)
	if(relationships_registered)
		on_death_grief(source, dead, gibbed)

/// A dwarf or a companion animal died: those close to them grieve.
/datum/fortress_state/proc/on_death_grief(datum/source, mob/living/dead, gibbed)
	SIGNAL_HANDLER
	if(istype(dead, /mob/living/simple_animal))
		var/mob/living/simple_animal/pet = dead
		if(!pet.follow_key)
			return
		for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
			if(H.stat != DEAD && fortress_member_key(H) == pet.follow_key)
				SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "grief_pet", /datum/mood_event/grief/pet, null, null, pet.name)
		return
	if(!(dead in GLOB.dwarf_list) || !dead.real_name)
		return
	grieve_for(dead.real_name)

/// Those close to the dwarf called name grieve.
/datum/fortress_state/proc/grieve_for(name)
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.real_name == name || H.stat == DEAD)
			continue
		var/words = relationship_words(H.real_name, name)
		var/event_type
		switch(words)
			if("spouse")
				event_type = /datum/mood_event/grief/spouse
			if("kindred spirit", "close friend")
				event_type = /datum/mood_event/grief/close
			if("friend")
				event_type = /datum/mood_event/grief
			if("grudge")
				event_type = /datum/mood_event/grief/grudge
		if(event_type)
			SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "grief_[name]", event_type, null, null, name, words)

/// Marries two dwarves. Returns TRUE, or a reason they cannot.
/datum/fortress_state/proc/can_marry(mob/living/carbon/human/A, mob/living/carbon/human/B)
	if(!relationship_dwarf(A) || !relationship_dwarf(B) || A == B)
		return "Only two living dwarves can marry."
	if(spouses[A.real_name] || spouses[B.real_name])
		return "One of you is married already."
	if(bond_between(A.real_name, B.real_name) < BOND_KINDRED)
		return "You do not know each other well enough yet."
	return TRUE

/datum/fortress_state/proc/marry(mob/living/carbon/human/A, mob/living/carbon/human/B)
	spouses[A.real_name] = B.real_name
	spouses[B.real_name] = A.real_name
	add_chronicle("[A.real_name] and [B.real_name] were married.")
	for(var/mob/living/carbon/human/H as anything in list(A, B))
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "married", /datum/mood_event/married)

/// user's relationships, as HTML.
/datum/fortress_state/proc/relationships_report(mob/living/carbon/human/user)
	var/list/lines = list()
	var/list/others = list()
	for(var/key in bonds)
		var/list/pair = splittext(key, "|")
		if(length(pair) == 2 && (user.real_name in pair))
			others += pair[1] == user.real_name ? pair[2] : pair[1]
	for(var/key in grudges)
		var/list/pair = splittext(key, "|")
		if(length(pair) == 2 && (user.real_name in pair) && !((pair[1] == user.real_name ? pair[2] : pair[1]) in others))
			others += pair[1] == user.real_name ? pair[2] : pair[1]
	if(spouses[user.real_name] && !(spouses[user.real_name] in others))
		others += spouses[user.real_name]
	for(var/name in others)
		var/words = relationship_words(user.real_name, name)
		if(words)
			lines += "<p><b>[html_encode(name)]</b>: [words]</p>"
	if(!length(lines))
		return "<p>You have not got to know anyone yet. Talk to the others, at work or in a tavern.</p>"
	return jointext(lines, "")

/datum/fortress_state/proc/relationships_save_record(list/record)
	record["bonds"] = bonds.Copy()
	record["grudges"] = grudges.Copy()
	record["spouses"] = spouses.Copy()

/datum/fortress_state/proc/relationships_load_record(list/record)
	bonds = list()
	grudges = list()
	spouses = list()
	if(islist(record["bonds"]))
		for(var/key in record["bonds"])
			if(istext(key) && isnum(record["bonds"][key]))
				bonds[key] = clamp(record["bonds"][key], 0, BOND_MAX)
	if(islist(record["grudges"]))
		for(var/key in record["grudges"])
			if(istext(key) && record["grudges"][key])
				grudges[key] = TRUE
	if(islist(record["spouses"]))
		for(var/name in record["spouses"])
			if(istext(name) && istext(record["spouses"][name]))
				spouses[name] = record["spouses"][name]

/mob/living/carbon/human/verb/fortress_relationships()
	set name = "Relationships"
	set category = "IC"
	set desc = "See who you know in the fortress, propose marriage to a kindred spirit, or talk to a dwarf beside you."
	var/datum/fortress_state/fort = GLOB.fortress
	var/choice = tgui_input_list(src, "Relationships", "Relationships", list("See my relationships", "Propose marriage", "Talk to someone"))
	if(!choice || QDELETED(src))
		return
	switch(choice)
		if("See my relationships")
			var/datum/browser/popup = new(src, "fortress_relationships", "Relationships", 400, 400)
			popup.set_content(fort.relationships_report(src))
			popup.open()
		if("Talk to someone")
			var/list/choices = list()
			for(var/mob/living/carbon/human/H in range(CHAT_RANGE, src))
				if(H != src && relationship_dwarf(H) && same_storey(src, H))
					choices[H.real_name] = H
			if(!length(choices))
				to_chat(src, span_warning("There is nobody beside you to talk to."))
				return
			var/name = tgui_input_list(src, "To whom?", "Talk", choices)
			var/mob/living/carbon/human/other = choices[name]
			if(QDELETED(src) || QDELETED(other) || stat != CONSCIOUS || other.stat != CONSCIOUS || z != other.z || get_dist(src, other) > CHAT_RANGE || !same_storey(src, other))
				return
			to_chat(src, span_notice("You talk with [other]."))
			visible_message(span_notice("[src] talks with [other]."), ignored_mobs = src)
			fort.fortress_chat(src, other)
			limbs_chat(other)
		if("Propose marriage")
			var/list/choices = list()
			for(var/mob/living/carbon/human/H in range(RELATIONSHIP_RANGE, src))
				if(H != src && H.client && same_storey(src, H) && fort.can_marry(src, H) == TRUE)
					choices[H.real_name] = H
			if(!length(choices))
				to_chat(src, span_warning("No kindred spirit who could marry you is near."))
				return
			var/name = tgui_input_list(src, "To whom?", "Propose marriage", choices)
			var/mob/living/carbon/human/other = choices[name]
			if(QDELETED(src) || QDELETED(other) || stat != CONSCIOUS || other.stat != CONSCIOUS || z != other.z || get_dist(src, other) > RELATIONSHIP_RANGE || !same_storey(src, other))
				return
			to_chat(src, span_notice("You ask [other] to marry you."))
			if(tgui_alert(other, "[real_name] asks you to marry [p_them()].", "Proposal", list("Yes", "No")) != "Yes")
				if(!QDELETED(src) && !QDELETED(other))
					to_chat(src, span_warning("[other] says no."))
				return
			if(QDELETED(src) || QDELETED(other) || stat != CONSCIOUS || other.stat != CONSCIOUS || z != other.z || get_dist(src, other) > RELATIONSHIP_RANGE || !same_storey(src, other))
				return
			var/result = fort.can_marry(src, other)
			if(istext(result))
				to_chat(src, span_warning(result))
				return
			fort.marry(src, other)
			visible_message(span_notice("[src] and [other] are married!"))

/datum/mood_event/friends_near
	description = span_nicegreen("I was with my friends.\n")
	mood_change = 1
	timeout = 5 MINUTES

/datum/mood_event/married
	description = span_nicegreen("I got married!\n")
	mood_change = 6
	timeout = 30 MINUTES

/datum/mood_event/grief
	mood_change = -3
	timeout = 20 MINUTES

/datum/mood_event/grief/add_effects(name, words)
	description = span_warning("My [words || "friend"] [name] is dead.\n")

/datum/mood_event/grief/close
	mood_change = -5

/datum/mood_event/grief/spouse
	mood_change = -8
	timeout = 40 MINUTES

/datum/mood_event/grief/grudge
	mood_change = -2
	description = span_notice("Even my grudgee is dead.\n")

/datum/mood_event/grief/grudge/add_effects(name, words)
	description = span_notice("Even my grudge, [name], is dead.\n")

/datum/mood_event/grief/pet
	mood_change = -2

/datum/mood_event/grief/pet/add_effects(name)
	description = span_warning("My [name] died.\n")

/datum/mood_event/chatted
	mood_change = 1
	timeout = 5 MINUTES

/datum/mood_event/chatted/add_effects(name)
	description = span_nicegreen("I had a good talk with [name].\n")

/datum/mood_event/new_grudge
	mood_change = -3
	timeout = 20 MINUTES

/datum/mood_event/new_grudge/add_effects(name)
	description = span_warning("I cannot stand [name]. We had words.\n")

/datum/mood_event/grudge_talk
	mood_change = -2
	timeout = 5 MINUTES

/datum/mood_event/grudge_talk/add_effects(name)
	description = span_warning("I had to talk to [name], whom I cannot stand.\n")

#undef RELATIONSHIP_RANGE
#undef CHAT_RANGE
#undef BOND_ACQUAINTANCE
#undef BOND_FRIEND
#undef BOND_CLOSE_FRIEND
#undef BOND_KINDRED
#undef BOND_MAX
