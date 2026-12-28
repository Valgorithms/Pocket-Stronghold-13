// Day and night on the surface.
//
// A day is FORTRESS_DAY minutes of play, so a season is two days. It is light for most of it and
// night for the last FORTRESS_DAY - FORTRESS_NIGHTFALL minutes. A fortress sets out at dawn. The
// full moon (werebeasts.dm) is the first night of a season, and that night is brighter.
//
// The hour is the fortress's play time (calendar.dm), so it stands still while nobody plays. The
// light changes in small steps over a minute or more. Rain and snow dim it a little.
//
// Places in Adventure Mode keep an hour of their own (adventure_day.dm), but a visited fortress
// goes by its calendar. Only the surface and the storeys over it have a sky; caves are dark
// all day. Nobody is sick of the sun at night (cave_adaptation.dm).

GLOBAL_DATUM_INIT(outdoors, /datum/outdoors, new)

/// How often the outdoors is looked after.
#define OUTDOORS_BEAT (2 SECONDS)
/// Every how many beats the light changes.
#define LIGHT_BEATS 2
/// Every how many beats rain does something to what lies outside.
#define RAIN_BEATS 5
/// The light under rain and snow, of what it is under a clear sky.
#define RAIN_LIGHT 0.88
/// How much of the light the worst evil land takes away.
#define EVIL_DULL 0.12
/// What moonlight adds to the strength of the light at night.
#define FULL_MOON_LIGHT 45

SUBSYSTEM_DEF(outdoors)
	name = "Outdoors"
	wait = OUTDOORS_BEAT
	flags = SS_NO_INIT | SS_BACKGROUND | SS_KEEP_TIMING
	runlevels = RUNLEVEL_GAME
	var/beats = 0

/datum/controller/subsystem/outdoors/fire(resumed)
	if(!GLOB.surface_z || fortress_lobby())
		return
	beats++
	var/datum/fortress_state/fort = GLOB.fortress
	GLOB.outdoors.pass_time(fort, wait)
	if(!(beats % LIGHT_BEATS))
		GLOB.outdoors.follow_the_hour(fort)
	if(!(beats % RAIN_BEATS))
		fort.rain_down()
	fort.drift_fog()
	for(var/client/C as anything in GLOB.clients)
		C.show_weather()
		CHECK_TICK
	ps13_discord_weather_sound()

/// The sky over the surface: what light it gives now.
/datum/outdoors
	/// The areas that lie under the sky.
	var/list/area/sky
	/// The place in Adventure Mode that keeps the hour, if one does.
	var/datum/place_day/keeper
	/// The light as it is: its colour, its strength from 0 to 255, and both in one text.
	var/colour = "#ffffff"
	var/strength = 255
	var/light_key = "#ffffff255"
	/// The calendar's play time as last seen, and the part of a minute since. The calendar moves by half minutes.
	var/minute_seen = 0
	var/minute_since = 0

/datum/outdoors/proc/sky_areas()
	if(!sky)
		sky = list()
		for(var/area/A in GLOB.sortedAreas)
			if(A.type == /area/surface || A.type == /area/fortress/surface)
				sky += A
	return sky

/// Counts the time between two steps of the calendar.
/datum/outdoors/proc/pass_time(datum/fortress_state/fort, time)
	if(fort.caravan_minutes != minute_seen)
		minute_seen = fort.caravan_minutes
		minute_since = 0
	else if(fort.anyone_playing())
		minute_since = min(minute_since + time / (1 MINUTES), 0.5)

/// Minutes into the fortress's day.
/datum/outdoors/proc/hour()
	var/minute = minute_seen + minute_since
	return minute - round(minute / FORTRESS_DAY) * FORTRESS_DAY

/// Lights the surface by the calendar, unless a place keeps its own hour.
/datum/outdoors/proc/follow_the_hour(datum/fortress_state/fort)
	if(keeper)
		keeper.shine() // the weather may have changed
		return
	var/static/list/hours = list(
		list(0, "#c9b6d6", 190), list(1, "#ffffff", 255), list(FORTRESS_NIGHTFALL - 1.75, "#ffffff", 255), list(FORTRESS_NIGHTFALL - 0.75, "#f0b27a", 215),
		list(FORTRESS_NIGHTFALL, "#9c86b8", 170), list(FORTRESS_NIGHTFALL + 0.75, "#6f84bd", 145), list(FORTRESS_DAY - 0.75, "#6f84bd", 145), list(FORTRESS_DAY, "#c9b6d6", 190))
	var/when = hour()
	var/list/light = light_between(hours, when)
	var/bright = light[2]
	if(when > FORTRESS_NIGHTFALL && fort.full_moon())
		// The moon rises and sets as slowly as the light goes.
		bright += FULL_MOON_LIGHT * clamp(min(when - FORTRESS_NIGHTFALL, FORTRESS_DAY - when) / 0.75, 0, 1)
	shine(light[1], bright)

/// Lights the surface. Rain and snow dim it, and over evil land the light is always dull.
/datum/outdoors/proc/shine(new_colour, new_strength)
	var/evil = embark_site().evil_strength()
	if(evil)
		new_colour = BlendRGB(new_colour, "#a3a08f", 0.15 + 0.2 * evil)
		new_strength *= 1 - EVIL_DULL * evil
	if(GLOB.fortress.falling())
		new_colour = BlendRGB(new_colour, "#a9b4c2", 0.4)
		new_strength *= RAIN_LIGHT
	new_strength = round(new_strength)
	if(new_colour == colour && new_strength == strength)
		return FALSE
	colour = new_colour
	strength = new_strength
	light_key = "[colour][strength]"
	for(var/area/A as anything in sky_areas())
		A.set_base_lighting(colour, strength)
	return TRUE

/// TRUE from dawn until nightfall.
/datum/outdoors/proc/sun_is_up()
	if(keeper)
		return keeper.minute < TOWN_BEDTIME
	return hour() < FORTRESS_NIGHTFALL

/// "morning", "day", "evening" or "night".
/datum/outdoors/proc/hour_name()
	if(keeper)
		return keeper.minute < 2 ? "morning" : (keeper.minute < TOWN_DUSK ? "day" : (keeper.minute < TOWN_BEDTIME ? "evening" : "night"))
	var/when = hour()
	return when < 2 ? "morning" : (when < FORTRESS_NIGHTFALL - 1.5 ? "day" : (when < FORTRESS_NIGHTFALL ? "evening" : "night"))

/// How bright the sky makes the ground, from 0 to 1.
/datum/outdoors/proc/brightness()
	var/list/parts = rgb2num(colour)
	return strength / 255 * (parts[1] + parts[2] + parts[3]) / 765

/// The light at when: list(colour, strength). hours is a list of list(minute, colour, strength), in order.
/proc/light_between(list/hours, when)
	for(var/i in 2 to length(hours))
		var/list/later = hours[i]
		if(when > later[1])
			continue
		var/list/sooner = hours[i - 1]
		var/share = (when - sooner[1]) / (later[1] - sooner[1])
		return list(BlendRGB(sooner[2], later[2], share), round(sooner[3] + (later[3] - sooner[3]) * share))
	return list("#ffffff", 255)

/// "night, raining": what it is like outside.
/datum/fortress_state/proc/outdoors_text()
	. = GLOB.outdoors.hour_name()
	switch(falling())
		if(FALLING_RAIN)
			. += ", raining"
		if(FALLING_SNOW)
			. += ", snowing"
		if(FALLING_FOUL)
			. += ", raining [embark_site().foul_rain()?.name]"

#undef OUTDOORS_BEAT
#undef LIGHT_BEATS
#undef RAIN_BEATS
#undef RAIN_LIGHT
#undef EVIL_DULL
#undef FULL_MOON_LIGHT
