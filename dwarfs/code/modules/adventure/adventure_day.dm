// The hour of a place (Adventure Mode). A day takes about twenty minutes, and the light on
// the surface follows it, in every place but a visited fortress, which has its own days (daylight.dm). A settlement's people live by
// it (/datum/town_life), and a camp begins in the evening. The hour is kept with the place, so a
// save comes back at the same time of day.

/// Seconds between two looks at the clock.
#define DAY_BEAT 5

/datum/place_day
	var/datum/adventure_state/state
	/// Minutes since the day began.
	var/minute = 1
	/// Days since the party came.
	var/day = 0
	var/part = TOWN_WORK
	var/next_beat = 0

/datum/place_day/New(datum/adventure_state/_state)
	state = _state
	GLOB.outdoors.keeper = src
	var/list/kept = GLOB.fortress.adventure_place["clock"]
	if(islist(kept) && kept["visit"] == state.visit)
		minute = kept["minute"]
	set_part()
	shine()
	START_PROCESSING(SSprocessing, src)

/datum/place_day/Destroy()
	STOP_PROCESSING(SSprocessing, src)
	if(GLOB.outdoors.keeper == src)
		GLOB.outdoors.keeper = null
	state = null
	return ..()

/datum/place_day/process(delta_time)
	if(world.time < next_beat)
		return
	next_beat = world.time + DAY_BEAT SECONDS
	if(!GLOB.fortress.anyone_playing())
		return
	minute += DAY_BEAT / 60
	if(minute >= TOWN_DAY)
		minute -= TOWN_DAY
		day++
	set_part()
	shine()

/// Works out what part of the day it is, and keeps the hour with the place.
/datum/place_day/proc/set_part()
	part = minute >= TOWN_BEDTIME ? TOWN_NIGHT : (minute >= TOWN_DUSK ? TOWN_EVENING : TOWN_WORK)
	GLOB.fortress.adventure_place["clock"] = list("visit" = state.visit, "minute" = minute)

/// Moves the clock to minute, for tests and for whoever needs an evening now.
/datum/place_day/proc/set_minute(new_minute)
	minute = new_minute
	set_part()
	shine()

/// The light at this hour: list(colour, strength), between the hours named here.
/datum/place_day/proc/light_at(when)
	var/static/list/hours = list(
		list(0, "#c9b6d6", 170), list(1, "#ffffff", 255), list(TOWN_DUSK - 1, "#ffffff", 255), list(TOWN_DUSK + 1, "#f0b27a", 200),
		list(TOWN_DUSK + 3, "#9c86b8", 140), list(TOWN_BEDTIME, "#5d74b0", 90), list(TOWN_DAY - 1, "#5d74b0", 90), list(TOWN_DAY, "#c9b6d6", 170))
	return light_between(hours, when)

/datum/place_day/proc/shine()
	var/list/light = light_at(minute)
	GLOB.outdoors.shine(light[1], light[2])

#undef DAY_BEAT
