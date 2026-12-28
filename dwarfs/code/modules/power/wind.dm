// Wind. It is still, light or fresh, and changes by one step every few minutes of play. How fresh it blows
// depends on the embark site: open, hilly country has more wind than woods, and rain and snow come with wind.
//
// Only windmills care for it (windmill.dm).

/// Minutes of play until it may change.
#define WIND_LEAST 4
#define WIND_MOST 8
/// How likely it freshens, in percent, where hills and woods are middling, or not known.
#define WIND_MIDDLING 50
/// How much more likely while it rains or snows.
#define WIND_WET 25

/datum/fortress_state
	/// WIND_STILL, WIND_LIGHT or WIND_FRESH.
	var/wind = WIND_LIGHT
	/// caravan_minutes when it may change, or null before the first look.
	var/wind_until

/// How likely it freshens here now, in percent.
/datum/fortress_state/proc/wind_chance()
	var/datum/embark_site/site = embark_site()
	var/hills = isnum(site.relief) ? site.relief : 50
	var/woods = isnum(site.trees) ? site.trees : 50
	return clamp(WIND_MIDDLING + (hills - 50) / 2 - (woods - 50) / 4 + (wet_weather ? WIND_WET : 0), 10, 95)

/// Every half minute (SSfortress).
/datum/fortress_state/proc/check_wind()
	if(isnull(wind_until))
		wind_until = caravan_minutes + rand(WIND_LEAST, WIND_MOST)
	else if(caravan_minutes >= wind_until)
		var/chance = wind_chance()
		var/goal = prob(chance) ? WIND_FRESH : prob(chance + 30) ? WIND_LIGHT : WIND_STILL
		set_wind(wind + SIGN(goal - wind))
	// Walls go up and trees come down beside windmills, and lakes are dug into.
	windmills_look()
	SSmillworks.water_stirred = TRUE

/proc/windmills_look()
	for(var/obj/structure/millwork/windmill/mill as anything in GLOB.windmills)
		mill.power_look()

/// Has the wind blow like this from now on, for minutes of play.
/datum/fortress_state/proc/set_wind(new_wind, minutes)
	var/before = wind
	wind = clamp(new_wind, WIND_STILL, WIND_FRESH)
	wind_until = caravan_minutes + (minutes || rand(WIND_LEAST, WIND_MOST))
	if(wind == before)
		return
	windmills_look()
	if(!length(GLOB.windmills))
		return
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(!QDELETED(H) && H.stat == CONSCIOUS && is_on_surface(H))
			to_chat(H, span_notice("The wind [wind > before ? "picks up" : wind ? "eases" : "drops"]."))

/datum/fortress_state/proc/wind_save_record(list/record)
	record["wind"] = list("wind" = wind, "until" = wind_until)
	return record

/datum/fortress_state/proc/wind_load_record(list/record)
	var/list/saved = islist(record["wind"]) ? record["wind"] : list()
	wind = isnum(saved["wind"]) ? clamp(round(saved["wind"]), WIND_STILL, WIND_FRESH) : WIND_LIGHT
	wind_until = null
	if(isnum(saved["until"]))
		wind_until = saved["until"]
	windmills_look()

#undef WIND_LEAST
#undef WIND_MOST
#undef WIND_MIDDLING
#undef WIND_WET
