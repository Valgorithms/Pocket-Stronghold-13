// Taverns and temples (Fortress Mode), after Dwarf Fortress's locations. Guildhalls are in
// guilds.dm, libraries in libraries.dm, museums in museums.dm.
//
// A location is a stockpile zone of kind FORTRESS_TAVERN or FORTRESS_TEMPLE, marked out
// on the Plan page of the Fortress window like any stockpile and saved with them.
//
// - Tavern: dwarves who spend time in a furnished tavern (a table in it) with at least
//   one other dwarf get a good thought every half minute they are there together.
// - Temple: Pray (Character tab) inside a temple gives a good thought, once every
//   TEMPLE_PRAYER_COOLDOWN. A richer temple gives a better one: under TEMPLE_VALUE it is
//   a shrine, from TEMPLE_COMPLEX_VALUE a temple complex. Value is what lies and stands
//   in it (fortress_item_value) plus its engravings.

#define TEMPLE_COMPLEX_VALUE 2500
#define TEMPLE_PRAYER_COOLDOWN (10 MINUTES)
#define LOCATION_ENGRAVING_VALUE 50

/mob/living/carbon/human
	var/last_prayed = 0

/// What a location's things and engravings are worth.
/datum/stockpile/proc/location_value()
	. = 0
	for(var/turf/T as anything in turfs())
		for(var/obj/O in T)
			if(storey_of(O) != storey || istype(O, /obj/effect))
				continue
			. += fortress_item_value(O) + O.shown_value()
		var/list/engraving = GLOB.fortress.engravings[engraving_key(T, storey)]
		if(islist(engraving))
			. += (engraving["grade"] || 1) * LOCATION_ENGRAVING_VALUE

/// 1 for a shrine, 2 for a temple, 3 for a temple complex.
/proc/temple_rank(value)
	if(value >= TEMPLE_COMPLEX_VALUE)
		return 3
	if(value >= TEMPLE_VALUE)
		return 2
	return 1

/proc/temple_rank_name(rank)
	return list("shrine", "temple", "temple complex")[clamp(rank, 1, 3)]

/// TRUE when the tavern has a table to sit at.
/datum/stockpile/proc/tavern_furnished()
	for(var/turf/T as anything in turfs())
		for(var/obj/structure/table/table in T)
			if(storey_of(table) == storey)
				return TRUE
	return FALSE

/// Living, awake dwarves in the location.
/datum/stockpile/proc/dwarves_inside()
	. = list()
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat == CONSCIOUS && contains(get_turf(H), storey_of(H)))
			. += H

/// The location's line for the stocks report.
/datum/fortress_state/proc/location_words(datum/stockpile/S)
	if(S.kind == FORTRESS_BARRACKS)
		return S.barracks_words()
	if(S.kind == FORTRESS_GUILDHALL)
		return S.guildhall_words()
	if(S.kind == FORTRESS_LIBRARY)
		return S.library_words()
	if(S.kind == FORTRESS_MUSEUM)
		return S.museum_words()
	var/value = round(S.location_value())
	var/here = length(S.dwarves_inside())
	if(S.kind == FORTRESS_TEMPLE)
		return "[temple_rank_name(temple_rank(value))], worth [value], [here] praying"
	return "tavern, worth [value], [S.tavern_furnished() ? "[here] inside" : "no table yet"]"

/// The location of kind on T (on storey), or null.
/datum/fortress_state/proc/location_at(turf/T, storey, kind)
	var/datum/stockpile/S = stockpile_at(T, storey)
	return S?.kind == kind ? S : null

/// Every half minute: dwarves in company in a furnished tavern have a good time.
/datum/fortress_state/proc/check_locations()
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind != FORTRESS_TAVERN || !S.tavern_furnished())
			continue
		var/list/inside = S.dwarves_inside()
		if(length(inside) < 2)
			continue
		for(var/mob/living/carbon/human/H as anything in inside)
			SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "tavern", /datum/mood_event/tavern_company, null, null, S.name)
			GLOB.fortress.satisfy_need(H, NEED_SOCIAL)
			GLOB.fortress.satisfy_need(H, NEED_TAKE_IT_EASY)

/// TRUE when H may pray again.
/datum/fortress_state/proc/prayer_ready(mob/living/carbon/human/H)
	return !H.last_prayed || world.time >= H.last_prayed + TEMPLE_PRAYER_COOLDOWN

/// user prays in the temple they stand in. Returns the rank of the temple, or a reason they cannot.
/datum/fortress_state/proc/pray(mob/living/carbon/human/user)
	var/datum/stockpile/S = location_at(get_turf(user), storey_of(user), FORTRESS_TEMPLE)
	if(!S)
		return "There is no temple here. Mark one out in Stockpiles."
	if(!prayer_ready(user))
		return "You prayed a short while ago."
	user.last_prayed = world.time
	var/rank = temple_rank(S.location_value())
	var/list/events = list(/datum/mood_event/prayed, /datum/mood_event/prayed/temple, /datum/mood_event/prayed/complex)
	SEND_SIGNAL(user, COMSIG_ADD_MOOD_EVENT, "prayed", events[rank], null, null, S.name)
	var/datum/fortress_state/fort = GLOB.fortress
	fort.satisfy_need(user, NEED_PRAY)
	return rank

/mob/living/carbon/human/verb/fortress_pray()
	set name = "Pray"
	set category = "IC"
	set desc = "Pray or meditate in a temple."
	if(stat != CONSCIOUS)
		return
	var/result = GLOB.fortress.pray(src)
	if(istext(result))
		to_chat(src, span_warning(result))
		return
	limb_work_for("pray", 4 SECONDS)
	visible_message(span_notice("[src] bows [p_their()] head in prayer."), span_notice("You pray in the [temple_rank_name(result)] and feel at peace."))

/datum/mood_event/tavern_company
	mood_change = 2
	timeout = 5 MINUTES

/datum/mood_event/tavern_company/add_effects(name)
	description = span_nicegreen("I spent time with friends in the [name].\n")

/datum/mood_event/prayed
	mood_change = 2
	timeout = 20 MINUTES

/datum/mood_event/prayed/add_effects(name)
	description = span_nicegreen("I prayed at the [name].\n")

/datum/mood_event/prayed/temple
	mood_change = 4

/datum/mood_event/prayed/complex
	mood_change = 6

#undef TEMPLE_COMPLEX_VALUE
#undef TEMPLE_PRAYER_COOLDOWN
#undef LOCATION_ENGRAVING_VALUE
