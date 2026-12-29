/*
 * Leaving a character and coming back to it, on the browser page (page_recap(), page_risk() and the Rest tab of the core's
 * /datum/discord_activity).
 *
 * A person keeps a short note of how they were when their player left. When somebody plays them from the page again, the story
 * opens with what is different now: what the chronicle tells, and what they can tell from their own body and things.
 */

/// A shorter time away is not worth telling.
#define REST_SHORT_AWAY (2 MINUTES)
/// How many of the chronicle's new lines are told, the latest ones.
#define REST_CHRONICLE_TOLD 4
/// How many missing things are told by name.
#define REST_GONE_NAMED 5
/// How close a foe makes a spot unsafe.
#define REST_FOE_RANGE 7

/// How this person was when their player last left, or null. Plain values only: it is saved with them (save_dwarf()).
/mob/living/carbon/human/var/list/left_as

/mob/living/carbon/human/Logout()
	. = ..()
	if(!QDELETED(src) && stat != DEAD && fortress_owner && !fortress_lobby())
		note_leaving()

/// Notes how this person is as their player leaves.
/mob/living/carbon/human/proc/note_leaving()
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || stat == DEAD)
		left_as = null
		return
	left_as = list("at" = world.realtime, "chronicle" = length(fort.chronicle), "season" = season_name(fort.calendar_season()), "health" = round(health),
		"nutrition" = round(nutrition), "hydration" = round(hydration), "things" = leaving_things(), "skills" = leaving_skills())

/// The names of what is worn and in hand.
/mob/living/carbon/human/proc/leaving_things()
	. = list()
	for(var/obj/item/I in get_equipped_items(TRUE) + held_items)
		. += "[I.name]"

/// How far each skill is, by its name.
/mob/living/carbon/human/proc/leaving_skills()
	. = list()
	for(var/skill_type in known_skills)
		var/datum/skill/S = known_skills[skill_type]
		.[S.name] = S.level

/// A time in the words people use for one that they didn't measure.
/proc/rest_time_words(time)
	var/minutes = round(time / (1 MINUTES))
	if(minutes < 55)
		return "about [minutes] minutes"
	var/hours = round(minutes / 60, 1)
	if(hours < 24)
		return hours <= 1 ? "about an hour" : "about [hours] hours"
	var/days = round(hours / 24, 1)
	return days <= 1 ? "about a day" : "about [days] days"

/datum/discord_activity/ps13/page_recap(datum/discord_watch/W, mob/M)
	var/mob/living/carbon/human/H = M
	var/datum/fortress_state/fort = GLOB.fortress
	if(!istype(H) || H.stat == DEAD || !fort)
		return null
	var/list/was = H.left_as
	H.left_as = null
	if(!islist(was) || !isnum(was["at"]) || world.realtime - was["at"] < REST_SHORT_AWAY)
		return null
	. = list("You were away for [rest_time_words(world.realtime - was["at"])].[rest_works(H) ? "" : " You slept."]")
	var/season = season_name(fort.calendar_season())
	if(was["season"] != season)
		. += "It is [season] now."
	var/start = was["chronicle"]
	var/told = isnum(start) ? length(fort.chronicle) - start : 0
	if(told > REST_CHRONICLE_TOLD)
		. += "Much happened here. The Chronicle has [told] new lines, and these are the last:"
	for(var/i in max(length(fort.chronicle) - REST_CHRONICLE_TOLD, start) + 1 to length(fort.chronicle))
		var/list/entry = fort.chronicle[i]
		. += "[entry["text"]]"
	var/list/knew = was["skills"]
	var/list/knows = H.leaving_skills()
	var/list/better = list()
	for(var/name in knows)
		if(knows[name] > (knew?[name] || 0))
			better += "[name]"
	if(length(better))
		. += "You got better at [english_list(better)]."
	if(H.health <= was["health"] - 10)
		. += was["health"] < H.maxHealth * 0.9 ? "You are hurt worse than when you left." : "You are hurt, and you weren't when you left."
	else if(H.health >= was["health"] + 10)
		. += "Your wounds feel better."
	if(H.nutrition < NUTRITION_LEVEL_STARVING)
		. += "You are starving."
	else if(H.nutrition < NUTRITION_LEVEL_HUNGRY && was["nutrition"] >= NUTRITION_LEVEL_HUNGRY)
		. += "You are hungry."
	if(H.hydration < HYDRATION_LEVEL_DEHYDRATED)
		. += "You are parched."
	else if(H.hydration < HYDRATION_LEVEL_THIRSTY && was["hydration"] >= HYDRATION_LEVEL_THIRSTY)
		. += "You are thirsty."
	if(H.awake_minutes && H.sleep_words() != "rested")
		. += "You are [H.sleep_words()]."
	var/list/gone = was["things"]
	gone = islist(gone) ? gone.Copy() : list()
	for(var/name in H.leaving_things())
		gone -= name // one of a name at a time
	if(length(gone))
		var/list/named = gone.Copy(1, min(length(gone), REST_GONE_NAMED) + 1)
		if(length(gone) > REST_GONE_NAMED)
			named += "[length(gone) - REST_GONE_NAMED] more"
		. += "Not on you any more: [english_list(named)]."

/// TRUE when H goes on by themselves while their player is away.
/proc/rest_works(mob/living/carbon/human/H)
	return dwarf_ai_allowed(H)

/datum/discord_activity/ps13/page_risk(datum/discord_watch/W, mob/M)
	var/mob/living/carbon/human/H = M
	if(!istype(H) || H.stat == DEAD || fortress_lobby())
		return null
	if(H.on_fire)
		return "You are on fire."
	if(H.is_bleeding())
		return "You are bleeding."
	if(H.nutrition < NUTRITION_LEVEL_STARVING)
		return "You are starving."
	if(H.hydration < HYDRATION_LEVEL_DEHYDRATED)
		return "You are close to dying of thirst."
	var/mob/living/foe = dwarf_ai_threat(H, REST_FOE_RANGE)
	return foe ? "There is \a [foe] close by." : null

/// What leaving now means for H.
/datum/discord_activity/ps13/proc/page_rest_meaning(mob/living/carbon/human/H)
	if(GLOB.adventure)
		return "When you leave, [H.real_name] stays with the party and goes on without you."
	if(rest_works(H))
		return "When you leave, [H.real_name] goes on living here: they work, eat and sleep by themselves, and can be hurt like anybody else. You take over again when you come back."
	return "When you leave, [H.real_name] falls asleep on the spot until you come back, and can still be hurt."

/datum/discord_activity/ps13/proc/page_rest(datum/discord_watch/W, mob/living/carbon/human/H)
	. = list(list("kind" = "text", "text" = page_rest_meaning(H)))
	if(!GLOB.adventure && H.needs_sleep())
		var/datum/stockpile/room = GLOB.fortress.room_of(H, FORTRESS_BEDROOM)
		var/turf/bed = get_turf(room?.room_piece())
		var/turf/here = get_turf(H)
		var/obj/structure/bed/lying = locate() in storey_contents(here, H)
		. += list(list("kind" = "facts", "title" = "Sleep", "rows" = list(
			list("You are", capitalize(H.sleep_words())),
			list("Your bedroom", room ? capitalize("[room.room_rank_name()], [storey_name(room.storey)]") : "You have none yet"),
		)))
		if(!room)
			. += list(list("kind" = "note", "text" = "Sleep in a bedroom that belongs to nobody, and it is yours."))
		else if(bed && bed.z == here.z && (bed != here || room.storey != storey_of(H)) && !H.IsSleeping())
			. += list(list("kind" = "go", "text" = "Go to bed", "to" = list("name" = "your bed", "x" = bed.x, "y" = bed.y, "storey" = room.storey)))
		if(H.IsSleeping())
			. += list(list("kind" = "note", "text" = "You are asleep, for a minute at most."))
		else if(H.sleep_words() != "rested" || lying)
			. += list(list("kind" = "act", "text" = lying ? "Sleep here" : "Sleep on the ground", "part" = "sleep", "value" = 1))
	. += list(list("kind" = "leave", "text" = "Leave now"))
	if(length(W.recap))
		. += list(list("kind" = "title", "text" = "While you were away"))
		for(var/line in W.recap)
			. += list(list("kind" = "text", "text" = line))

#undef REST_SHORT_AWAY
#undef REST_CHRONICLE_TOLD
#undef REST_GONE_NAMED
#undef REST_FOE_RANGE
