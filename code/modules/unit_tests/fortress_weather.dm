/// The outdoors: the light follows the fortress's day, rain falls on what has no floor over it and washes,
/// waters and douses, snow falls in a cold winter, the seasons show on trees and grass, and the weather saves.
/datum/unit_test/fortress_weather
	var/list/saved = list()
	var/area/old_area
	var/list/turf/ground = list()

/datum/unit_test/fortress_weather/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/name in list("caravan_minutes", "applied_season", "wet_weather", "weather_until"))
		saved[name] = fort.vars[name]
	saved["surface_z"] = GLOB.surface_z
	saved["sky"] = GLOB.outdoors.sky_areas()
	var/turf/base = run_loc_floor_bottom_left
	GLOB.surface_z = base.z
	old_area = base.loc
	GLOB.outdoors.sky = list(old_area)
	test_daylight(fort)
	test_weather(fort)
	test_rain(fort, base)
	test_seasons(fort, base)
	test_page(fort, base)

/datum/unit_test/fortress_weather/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/name in list("caravan_minutes", "applied_season", "wet_weather", "weather_until"))
		fort.vars[name] = saved[name]
	GLOB.outdoors.shine("#ffffff", 255)
	old_area.set_base_lighting(initial(old_area.base_lighting_color), initial(old_area.base_lighting_alpha))
	GLOB.outdoors.sky = saved["sky"]
	GLOB.surface_z = saved["surface_z"]
	for(var/turf/T as anything in ground)
		T.ChangeTurf(ground[T])
	return ..()

/datum/unit_test/fortress_weather/proc/make_ground(turf/T, path)
	ground[T] ||= T.type
	return T.ChangeTurf(path)

/datum/unit_test/fortress_weather/proc/hour(minute)
	var/datum/fortress_state/fort = GLOB.fortress
	fort.caravan_minutes = minute
	GLOB.outdoors.pass_time(fort, 0)
	GLOB.outdoors.follow_the_hour(fort)
	return GLOB.outdoors.brightness()

/datum/unit_test/fortress_weather/proc/test_daylight(datum/fortress_state/fort)
	fort.wet_weather = FALSE
	TEST_ASSERT(hour(0) > 0.4, "A fortress sets out in the first light, not in the dark")
	TEST_ASSERT(hour(5) == 1, "The middle of the day is bright")
	TEST_ASSERT(GLOB.outdoors.sun_is_up(), "The sun is up by day")
	TEST_ASSERT_EQUAL(fort.outdoors_text(), "day", "It should be day, and dry")
	var/moonlit = hour(FORTRESS_NIGHTFALL + 2)
	var/night = hour(FORTRESS_DAY + FORTRESS_NIGHTFALL + 2)
	TEST_ASSERT(moonlit < 0.5 && night < moonlit, "The night is dark, and less so under the full moon: [night], [moonlit]")
	TEST_ASSERT(night > 0.15, "But never pitch black: [night]")
	TEST_ASSERT(!GLOB.outdoors.sun_is_up(), "The sun is down at night")
	TEST_ASSERT_EQUAL(fort.outdoors_text(), "night", "It should be night")
	TEST_ASSERT_EQUAL(old_area.base_lighting_alpha, GLOB.outdoors.strength, "The surface should have that light")
	// No step of the light is a jump.
	var/before = hour(0)
	for(var/step in 1 to FORTRESS_DAY * 15)
		var/now = hour(step / 15)
		TEST_ASSERT(abs(now - before) < 0.08, "The light jumps at minute [step / 15]: [before] to [now]")
		before = now
	hour(5)
	fort.wet_weather = TRUE
	GLOB.outdoors.follow_the_hour(fort)
	TEST_ASSERT(GLOB.outdoors.brightness() < 0.9, "Rain dims the day")
	fort.wet_weather = FALSE
	hour(5)

/datum/unit_test/fortress_weather/proc/test_weather(datum/fortress_state/fort)
	fort.applied_season = CALENDAR_SPRING
	fort.caravan_minutes = 1
	fort.weather_until = null
	fort.check_weather()
	TEST_ASSERT(!fort.falling() && fort.weather_until > 1, "A fortress begins with dry weather")
	fort.set_weather(TRUE, 4)
	TEST_ASSERT_EQUAL(fort.falling(), FALLING_RAIN, "It rains in spring")
	var/datum/fortress_state/other = new
	other.weather_load_record(json_decode(json_encode(fort.weather_save_record(list()))))
	TEST_ASSERT(other.wet_weather && other.weather_until == 5, "The weather should save")
	other.weather_load_record(list())
	TEST_ASSERT(!other.wet_weather && isnull(other.weather_until), "A save from before the weather has none")
	fort.caravan_minutes = 5
	fort.check_weather()
	TEST_ASSERT(!fort.falling() && fort.weather_until > 5, "The rain should end when its time is up")
	fort.applied_season = CALENDAR_WINTER
	fort.set_weather(TRUE, 4)
	TEST_ASSERT_EQUAL(fort.falling(), winter_freezes() ? FALLING_SNOW : FALLING_RAIN, "It snows where winter freezes")
	var/datum/embark_site/site = embark_site()
	var/rainfall = site.rainfall
	site.rainfall = 0
	TEST_ASSERT_EQUAL(fort.wet_chance(), 0, "It never rains in a desert")
	site.rainfall = 100
	TEST_ASSERT(fort.wet_chance() > 60, "It often does where rainfall is high")
	site.rainfall = rainfall

/datum/unit_test/fortress_weather/proc/test_rain(datum/fortress_state/fort, turf/base)
	fort.applied_season = CALENDAR_SPRING
	fort.set_weather(TRUE, 4)
	var/turf/open_air = locate(base.x + 1, base.y + 1, base.z)
	var/turf/indoors = locate(base.x + 3, base.y + 1, base.z)
	indoors.roofed = TRUE
	TEST_ASSERT(falls_on(open_air), "Rain falls on open ground")
	TEST_ASSERT(!falls_on(indoors), "But not under a roof")
	if(storey_map())
		var/obj/structure/storey/floor/upstairs = storey_new(/obj/structure/storey/floor, open_air, 1)
		TEST_ASSERT(!falls_on(open_air), "Nor under the floor of a storey")
		TEST_ASSERT(falls_on(open_air, 1), "It does fall on that floor")
		TEST_ASSERT(!falls_on(open_air, -1), "And never in a cave")
		qdel(upstairs)

	var/turf/open/floor/tilled/field = make_ground(locate(base.x + 2, base.y + 3, base.z), /turf/open/floor/tilled)
	field.waterlevel = 0
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, open_air)
	var/obj/effect/decal/cleanable/blood/out = new(open_air)
	var/obj/effect/decal/cleanable/blood/inside = new(indoors)
	H.adjust_fire_stacks(3)
	H.IgniteMob()
	for(var/i in 1 to 60)
		fort.rain_down()
	TEST_ASSERT(QDELETED(out), "Rain should wash blood away")
	TEST_ASSERT(!QDELETED(inside), "But not under a roof")
	TEST_ASSERT(!H.on_fire, "Rain should put out who burns")
	TEST_ASSERT_EQUAL(field.waterlevel, field.watermax, "Rain should water a field")
	var/datum/component/mood/mood = H.GetComponent(/datum/component/mood)
	if(mood)
		TEST_ASSERT(mood.mood_events["weather"], "Whoever is out in the rain should mind it")
	qdel(inside)
	indoors.roofed = FALSE

	var/turf/open/floor/dirt/grass/tinder = make_ground(locate(base.x + 4, base.y + 4, base.z), /turf/open/floor/dirt/grass)
	var/obj/effect/fortress_fire/fire = start_fortress_fire(tinder)
	TEST_ASSERT(fire, "Grass should burn")
	for(var/i in 1 to 60)
		if(QDELETED(fire) || !fire.burn_tile())
			break
	TEST_ASSERT(QDELETED(fire), "Rain should put a fire out")
	for(var/obj/effect/fortress_fire/left as anything in GLOB.fortress_fires.Copy())
		if(left.z == base.z)
			qdel(left)
	fort.set_weather(FALSE)

/datum/unit_test/fortress_weather/proc/test_seasons(datum/fortress_state/fort, turf/base)
	if(!winter_freezes())
		return
	var/turf/open/floor/dirt/grass/meadow = make_ground(locate(base.x + 1, base.y + 4, base.z), /turf/open/floor/dirt/grass)
	var/obj/structure/plant/tree/apple/apple = allocate(/obj/structure/plant/tree/apple, meadow)
	var/obj/structure/plant/tree/pine/pine = allocate(/obj/structure/plant/tree/pine, meadow)
	apple.set_growthstage(7)
	pine.set_growthstage(7)
	var/list/looks = list(list("grass", "apple-7-spring", "pine-7"), list("grass", "apple-7", "pine-7"), list("autumn", "apple-7-autumn", "pine-7"), list("snow", "apple-7-winter", "pine-7-winter"))
	for(var/season in CALENDAR_SPRING to CALENDAR_WINTER)
		fort.applied_season = season
		dress_surface()
		var/list/look = looks[season]
		TEST_ASSERT_EQUAL(findtext(meadow.icon_state, "[look[1]]-"), 1, "Grass in [season_name(season)]: [meadow.icon_state]")
		TEST_ASSERT(meadow.icon_state in icon_states(meadow.icon), "[meadow.icon_state] should be drawn")
		TEST_ASSERT_EQUAL(apple.icon_state, look[2], "The apple tree in [season_name(season)]")
		TEST_ASSERT_EQUAL(pine.icon_state, look[3], "The pine in [season_name(season)]")
		for(var/obj/structure/plant/tree/tree as anything in list(apple, pine))
			for(var/stage in 1 to 7)
				tree.set_growthstage(stage)
				tree.update_appearance(UPDATE_ICON_STATE)
				TEST_ASSERT(tree.icon_state in icon_states(initial(tree.icon)), "[tree.icon_state] should be drawn")
	apple.harvestable = TRUE
	apple.update_appearance(UPDATE_ICON_STATE)
	TEST_ASSERT_EQUAL(apple.icon_state, "apple-ripe-winter", "A tree with apples has its winter look too")
	GLOB.surface_z = base.z + 1
	apple.update_appearance(UPDATE_ICON_STATE)
	TEST_ASSERT_EQUAL(apple.icon_state, "apple-ripe", "Under the ground there are no seasons")
	GLOB.surface_z = base.z

/// The page in a browser: night darkens the ground, less so by a lamp.
/datum/unit_test/fortress_weather/proc/test_page(datum/fortress_state/fort, turf/base)
	hour(5)
	TEST_ASSERT(isnull(outdoor_darkness(base)), "The day has no darkness")
	hour(FORTRESS_DAY + FORTRESS_NIGHTFALL + 2)
	var/list/dark = outdoor_darkness(base)
	TEST_ASSERT(length(dark) == 4 && dark[1] > 100 && dark[1] < 220, "The night should darken the ground: [json_encode(dark)]")
	var/list/lamps = list()
	lamps[base] = list(1, 1, 1, 1, 1)
	var/list/lit = outdoor_darkness(base, lamps)
	TEST_ASSERT_EQUAL(lit[1], 0, "A lamp lights it")
	var/datum/discord_activity/ps13/DA = discord_activity()
	var/datum/discord_watch/ps13/W = DA.new_watch()
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, base)
	W.target_ref = REF(H)
	var/list/shown = row_at(DA, W, base)
	TEST_ASSERT(shown.Find(DA.dark_app_index(W, W.dump, dark)), "The page should show the night")
	hour(5)
	fort.applied_season = CALENDAR_SPRING
	fort.set_weather(TRUE, 4)
	shown = row_at(DA, W, base)
	TEST_ASSERT(shown.Find(DA.weather_app_index(W, W.dump, base, FALLING_RAIN)), "And the rain")
	fort.set_weather(FALSE)
	var/before = length(shown)
	shown = row_at(DA, W, base)
	TEST_ASSERT(length(shown) < before, "And a clear day again")

/// What the page has on T: the numbers of its pictures.
/datum/unit_test/fortress_weather/proc/row_at(datum/discord_activity/ps13/DA, datum/discord_watch/ps13/W, turf/T)
	DA.build_watch_frame(W)
	var/list/row = W.cells[T]
	return row || list()
