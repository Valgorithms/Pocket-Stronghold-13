// Rain and snow on the surface, after Dwarf Fortress.
//
// It is dry for a while and then it may rain for a few minutes, by play time, so nothing falls while
// nobody plays. How often depends on the season and on the rainfall of the embark site. Where winter
// brings frost (calendar.dm) it snows in winter instead.
//
// Rain falls on what is out under the sky: on the surface or a storey over it, with no floor
// above. There it
// - washes away blood and other spills, and cleans the blood off people;
// - waters tilled fields;
// - puts out fires (fire.dm) and burning people, and keeps fire from spreading;
// - gives whoever is out in it a small unhappy thought.
// Snow puts out fires and gives the thought too. Over evil land foul rain comes as well, whatever the season
// (evil_lands.dm).
//
// How it looks and sounds is in weather_view.dm.

/// Every spill on the ground: /obj/effect/decal/cleanable -> TRUE.
GLOBAL_LIST_EMPTY(spills)
/// Every tilled field: /turf/open/floor/tilled -> TRUE.
GLOBAL_LIST_EMPTY(tilled_fields)

/// Minutes of play it stays dry at least and at most before it may rain again.
#define DRY_LEAST 5
#define DRY_MOST 10
/// Minutes of play that rain lasts.
#define WET_LEAST 3
#define WET_MOST 6
/// How likely it rains after a dry spell where rainfall is middling, in percent, spring to winter.
#define WET_CHANCES list(55, 30, 60, 60)
/// The rainfall (0 to 100) that WET_CHANCES are for, and of a site whose rainfall isn't known.
#define MIDDLING_RAINFALL 50
/// How likely a round of rain washes away a spill, in percent.
#define WASH_CHANCE 20
/// Water that a tilled field takes from a round of rain.
#define RAIN_WATER 6
/// What a round of rain takes from the flames on somebody who burns.
#define RAIN_DOUSE 4

/datum/fortress_state
	/// TRUE while it rains or snows.
	var/wet_weather = FALSE
	/// TRUE while what falls is the foul rain of evil land.
	var/foul_weather = FALSE
	/// caravan_minutes when the weather may change, or null before the first look at the sky.
	var/weather_until

/// What falls from the sky now: FALLING_RAIN, FALLING_SNOW, FALLING_FOUL or null.
/datum/fortress_state/proc/falling()
	if(!wet_weather)
		return null
	if(foul_weather)
		return FALLING_FOUL
	return surface_is_frozen() ? FALLING_SNOW : FALLING_RAIN

/// How likely it rains after a dry spell in this season here, in percent.
/datum/fortress_state/proc/wet_chance()
	var/list/chances = WET_CHANCES
	var/rainfall = embark_site().rainfall
	return min(chances[calendar_season()] * (isnull(rainfall) ? MIDDLING_RAINFALL : rainfall) / MIDDLING_RAINFALL, 90)

/// Every half minute (SSfortress): changes the weather when its time is up.
/datum/fortress_state/proc/check_weather()
	if(isnull(weather_until))
		weather_until = caravan_minutes + rand(DRY_LEAST, DRY_MOST)
		return
	if(caravan_minutes < weather_until)
		return
	var/foul = !wet_weather && prob(foul_chance())
	set_weather(foul || (!wet_weather && prob(wet_chance())), foul = foul)

/// Lets it rain (or snow, in a cold winter) from now on, or stops it, for minutes of play. foul: it is foul rain.
/datum/fortress_state/proc/set_weather(wet, minutes, foul = FALSE)
	var/before = falling()
	var/before_text = falling_text()
	wet_weather = !!wet
	foul_weather = wet_weather && foul && !!embark_site().foul_rain()
	weather_until = caravan_minutes + (minutes || (wet ? rand(WET_LEAST, WET_MOST) : rand(DRY_LEAST, DRY_MOST)))
	var/after = falling()
	if(before == after)
		return
	var/text
	if(after)
		text = "It starts to [falling_text()]."
	else
		text = before == FALLING_FOUL ? "It stops raining [embark_site().foul_rain()?.name]." : "The [before_text] stops."
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(!QDELETED(H) && H.stat == CONSCIOUS && is_on_surface(H))
			to_chat(H, after == FALLING_FOUL ? span_warning(text) : span_notice(text))

/// What falls in a word or two: "rain", "snow", "rain blood" or null.
/datum/fortress_state/proc/falling_text()
	. = falling()
	if(. == FALLING_FOUL)
		return "rain [embark_site().foul_rain()?.name]"

/// TRUE when A is out where rain falls on it: under the sky, with no floor on a storey over it.
/// storey is the storey to ask for; without it, that of A.
/proc/falls_on(atom/A, storey)
	var/turf/T = get_turf(A)
	if(!T || !GLOB.surface_z || T.roofed || !(T.loc in GLOB.outdoors.sky_areas()))
		return FALSE
	if(!storey_map())
		if(T.z < GLOB.surface_z)
			return FALSE
		var/turf/above = SSmapping.get_turf_above(T)
		return !above || isopenspace(above)
	if(T.z != GLOB.surface_z)
		return FALSE
	if(isnull(storey))
		storey = storey_of(A)
	if(STOREY_IS_ROCK(storey))
		return FALSE
	for(var/key in T.storey_pieces)
		var/over = text2num(key)
		if(over > storey && storey_floor_at(T, over))
			return FALSE
	return TRUE

/// One round of rain or snow on everything that lies, stands or grows outside.
/datum/fortress_state/proc/rain_down()
	var/kind = falling()
	if(!kind)
		return
	if(kind == FALLING_FOUL)
		foul_rain_down()
		return
	if(kind == FALLING_RAIN)
		for(var/obj/effect/decal/cleanable/spill as anything in GLOB.spills)
			if(!QDELETED(spill) && prob(WASH_CHANCE) && falls_on(spill))
				qdel(spill)
			CHECK_TICK
		for(var/turf/open/floor/tilled/field as anything in GLOB.tilled_fields)
			if(istype(field) && field.waterlevel < field.watermax && falls_on(field))
				field.waterlevel = min(field.waterlevel + RAIN_WATER, field.watermax)
				field.update_appearance()
			CHECK_TICK
	for(var/mob/living/L as anything in GLOB.alive_mob_list)
		if(!istype(L) || QDELETED(L) || !(L.on_fire || ishuman(L)) || !isturf(L.loc) || !falls_on(L))
			continue
		if(L.on_fire)
			L.adjust_fire_stacks(-RAIN_DOUSE)
		if(!ishuman(L))
			continue
		if(kind == FALLING_RAIN)
			L.wash(CLEAN_TYPE_BLOOD)
			L.soak_clothes()
			SEND_SIGNAL(L, COMSIG_ADD_MOOD_EVENT, "weather", /datum/mood_event/caught_in_rain)
		else
			SEND_SIGNAL(L, COMSIG_ADD_MOOD_EVENT, "weather", L.thinly_dressed() ? /datum/mood_event/caught_in_snow/thinly_dressed : /datum/mood_event/caught_in_snow)
		CHECK_TICK

/datum/mood_event/caught_in_rain
	description = span_warning("I was caught in the rain.\n")
	mood_change = -1
	timeout = 4 MINUTES

/datum/mood_event/caught_in_snow
	description = span_warning("I was caught in a snowfall.\n")
	mood_change = -1
	timeout = 4 MINUTES

/datum/fortress_state/proc/weather_save_record(list/record)
	record["weather"] = list("wet" = wet_weather, "until" = weather_until, "foul" = foul_weather, "fog" = length(fog_banks) ? caravan_minutes + 1 : fog_due)
	return record

/datum/fortress_state/proc/weather_load_record(list/record)
	wet_weather = FALSE
	foul_weather = FALSE
	weather_until = null
	fog_due = null
	QDEL_LIST(fog_banks)
	fog_banks = list()
	var/list/saved = record["weather"]
	if(!islist(saved))
		return
	wet_weather = !!saved["wet"]
	foul_weather = wet_weather && !!saved["foul"] && !!embark_site().foul_rain()
	if(isnum(saved["until"]))
		weather_until = saved["until"]
	if(isnum(saved["fog"]))
		fog_due = saved["fog"]

#undef DRY_LEAST
#undef DRY_MOST
#undef WET_LEAST
#undef WET_MOST
#undef WET_CHANCES
#undef MIDDLING_RAINFALL
#undef WASH_CHANCE
#undef RAIN_WATER
#undef RAIN_DOUSE
