// Things that stand in a fortress to be looked at: statues (statues.dm), pedestals and display cases
// (displays.dm). Dwarf Fortress names behind them: docs/porting/df-statues-displays.md.
//
// Each makes its room lovelier and is worth something to it (fortress/locations.dm). Whoever comes by admires
// it: a good thought that is stronger for better work, for an artifact, for what the dwarf loves, and
// for the statue of a friend. Dwarves the AI walks stop for a moment (dwarf_ai/dwarf_showpieces.dm).

/// How near a dwarf has to come to notice one.
#define SHOWPIECE_SIGHT 2
/// How long before the same dwarf admires something again.
#define SHOWPIECE_AGAIN (5 MINUTES)
/// The bond (fortress/relationships.dm) from which a statue is one of a friend.
#define SHOWPIECE_BOND 40

GLOBAL_LIST_EMPTY(showpieces)

/mob/living/carbon/human
	/// When this dwarf has eyes for the next showpiece.
	var/tmp/next_admire = 0

/obj/structure/showpiece
	density = TRUE
	anchored = TRUE
	max_integrity = 300
	touch_act = "touch"
	/// The beauty it gives its room now.
	var/tmp/beauty_given = 0

/obj/structure/showpiece/Initialize(mapload)
	. = ..()
	GLOB.showpieces += src

/obj/structure/showpiece/Destroy()
	GLOB.showpieces -= src
	return ..()

/obj/structure/showpiece/world_save_loaded()
	. = ..()
	refresh_beauty()

/// How well made what can be seen here is, 1 to 6, or 0 when there is nothing to see.
/obj/structure/showpiece/proc/sight_grade()
	return 0

/// The thing that dwarves come to see here.
/obj/structure/showpiece/proc/sight()
	return src

/// The name of the dwarf shown here, if it is one.
/obj/structure/showpiece/proc/sight_of()
	return null

/// What it adds to the beauty of its room.
/obj/structure/showpiece/proc/beauty_value()
	return 0

/// Call it whenever beauty_value() may have changed.
/obj/structure/showpiece/proc/refresh_beauty()
	var/now = beauty_value()
	if(now == beauty_given)
		return
	if(beauty_given)
		RemoveElement(/datum/element/beauty, beauty_given)
	beauty_given = now
	if(now)
		AddElement(/datum/element/beauty, now)

/// What a thing on show adds to the worth of its room, on top of what it is made of.
/obj/proc/shown_value()
	return 0

/// TRUE for one of the fortress's artifacts (fortress/moods.dm, fortress/missions.dm).
/proc/is_fortress_artifact(obj/thing)
	var/start = "[thing.name],"
	for(var/told in GLOB.fortress.artifacts)
		if(findtext(told, start) == 1)
			return TRUE
	return FALSE

/// How strong a good thought H has here, 0 when there is nothing to see.
/obj/structure/showpiece/proc/delight(mob/living/carbon/human/H)
	var/work = sight_grade()
	if(!work)
		return 0
	. = round(work / 2) + 1
	var/obj/thing = sight()
	if(is_fortress_artifact(thing))
		. += 2
	if(dwarf_likes_item(H, thing) || dwarf_likes_material(H, thing))
		. += 2
	var/who = sight_of()
	if(who == H.real_name)
		. += 2
	else if(who && GLOB.fortress.bond_between(H.real_name, who) >= SHOWPIECE_BOND)
		. += 1

/// H looks at it and thinks well of it. Returns TRUE when it did, FALSE when there is nothing to see or it has seen enough for now.
/obj/structure/showpiece/proc/admired_by(mob/living/carbon/human/H)
	if(world.time < H.next_admire || H.stat != CONSCIOUS || H.is_blind())
		return FALSE
	var/strength = delight(H)
	if(!strength)
		return FALSE
	H.next_admire = world.time + SHOWPIECE_AGAIN
	var/who = sight_of()
	var/friend = who && who != H.real_name && GLOB.fortress.bond_between(H.real_name, who) >= SHOWPIECE_BOND
	SEND_SIGNAL(H, COMSIG_CLEAR_MOOD_EVENT, "admired") // the last one may have been weaker
	SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "admired", /datum/mood_event/admired, strength, null, "[sight()]", who == H.real_name, friend && who)
	if(GLOB.fortress.location_at(get_turf(src), storey_of(src), FORTRESS_MUSEUM))
		GLOB.fortress.satisfy_need(H, NEED_TAKE_IT_EASY)
	return TRUE

/// The first showpiece worth a look near H, or null.
/proc/showpiece_near(mob/living/carbon/human/H, range = SHOWPIECE_SIGHT)
	RETURN_TYPE(/obj/structure/showpiece)
	for(var/obj/structure/showpiece/S in oview(range, H))
		if(same_storey(H, S) && S.sight_grade())
			return S

/// Every half minute: whoever stands by a showpiece admires it.
/datum/fortress_state/proc/check_showpieces()
	if(!length(GLOB.showpieces))
		return
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != CONSCIOUS || world.time < H.next_admire || !isturf(H.loc))
			continue
		var/obj/structure/showpiece/S = showpiece_near(H)
		if(S?.admired_by(H) && H.client)
			to_chat(H, span_notice("You admire [S.sight()]."))

/datum/mood_event/admired
	mood_change = 2
	timeout = 12 MINUTES

/datum/mood_event/admired/add_effects(what, of_me, friend)
	var/text = "I admired [what]."
	if(of_me)
		text = "There is a statue of me in the fortress!"
	else if(friend)
		text = "I stopped at the statue of my friend [friend]."
	description = span_nicegreen("[text]\n")

#undef SHOWPIECE_SIGHT
#undef SHOWPIECE_AGAIN
#undef SHOWPIECE_BOND
