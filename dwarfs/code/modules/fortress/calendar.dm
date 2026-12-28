// The fortress calendar and seasons (audit row "Calendar and seasons"), after Dwarf
// Fortress's year of four seasons.
//
// The fortress's date is its play time (caravan_minutes, saved with the fortress): a
// year is CARAVAN_YEAR_MINUTES of play, four seasons of a quarter each, every season
// early, mid and late. The fortress embarks at the start of spring in year 1.
//
// Seasons change the surface only; underground stays the same all year:
// - Winter freezes the water on the surface level. Ice can be walked on at full
//   speed but not drunk from or filled from. Spring thaws it. Where the embark site is
//   hot (temperature CALENDAR_WARM_SITE or more) winter never freezes anything.
// - Snow lies on the grass all winter there, and in autumn the grass is dry and yellow. These are
//   pictures only. Apple trees blossom in spring, turn in autumn and are bare in winter (tree.dm).
// - Plants on the surface stop growing in winter, and seeds cannot be planted in
//   frozen surface soil. Underground farms grow all year.
// - Goblins do not set out on raids in winter.
// - Caravans already come in their race's season (foreign_trade.dm).
//
// Day and night are in daylight.dm, rain and snow in weather.dm.
//
// The date shows in the Status tab, and chronicle entries are dated with it.

/datum/fortress_state
	/// The season whose effects are applied to the world, or null before the first check.
	var/applied_season

/proc/season_name(season)
	var/static/list/names = list("spring", "summer", "autumn", "winter")
	return names[clamp(season, 1, 4)]

/// Minutes into the current year.
/datum/fortress_state/proc/minute_of_year()
	return caravan_minutes % CARAVAN_YEAR_MINUTES

/// Elapsed play age of this fortress in deciseconds.
/// Uses saved play time (caravan_minutes) so resumed Fortress Mode saves keep their
/// age across restarts, falling back to round elapsed time before the first tick.
/datum/fortress_state/proc/fortress_age()
	var/saved_age = caravan_minutes * 1 MINUTES
	if(saved_age > 0)
		return saved_age
	return SSticker?.round_start_time ? max(world.time - SSticker.round_start_time, 0) : 0

/// The current year, from 1.
/datum/fortress_state/proc/calendar_year()
	return round(caravan_minutes / CARAVAN_YEAR_MINUTES) + 1

/// The current season, CALENDAR_SPRING to CALENDAR_WINTER.
/datum/fortress_state/proc/calendar_season()
	return clamp(round(minute_of_year() / (CARAVAN_YEAR_MINUTES / 4)) + 1, CALENDAR_SPRING, CALENDAR_WINTER)

/// Early, mid or late in the season.
/datum/fortress_state/proc/season_part()
	var/quarter = CARAVAN_YEAR_MINUTES / 4
	var/into = minute_of_year() - (calendar_season() - 1) * quarter
	var/static/list/parts = list("early", "mid", "late")
	return parts[clamp(round(into / (quarter / 3)) + 1, 1, 3)]

/// "Year 2, late autumn".
/datum/fortress_state/proc/date_text()
	return "Year [calendar_year()], [season_part()] [season_name(calendar_season())]"

/datum/fortress_state/proc/is_winter()
	return calendar_season() == CALENDAR_WINTER

/// TRUE when winter brings frost to this fortress's site.
/proc/winter_freezes()
	var/warmth = embark_site().temperature
	return isnull(warmth) || warmth < CALENDAR_WARM_SITE

/// TRUE when A is on or above the surface level (out in daylight and weather: not
/// in a rock storey on a storey map, and at or above GLOB.surface_z on a z-level map).
/proc/is_on_surface(atom/A)
	var/turf/T = get_turf(A)
	if(!T || !GLOB.surface_z)
		return FALSE
	if(storey_map())
		return T.z == GLOB.surface_z && !STOREY_IS_ROCK(storey_of(A))
	return T.z >= GLOB.surface_z

/// TRUE when A is underground (in a rock storey on a storey map, or below GLOB.surface_z
/// on a z-level map).
/proc/is_underground(atom/A)
	var/turf/T = get_turf(A)
	if(!T || !GLOB.surface_z)
		return FALSE
	if(storey_map())
		return T.z == GLOB.surface_z && STOREY_IS_ROCK(storey_of(A))
	return T.z < GLOB.surface_z

/// TRUE when winter holds the surface level: T is on or above it.
/// A: a turf, or a thing (on a storey map a thing's storey counts: rock storeys are
/// under the surface, storeys over it are out in the weather).
/proc/winter_holds(atom/A)
	if(!GLOB.fortress.is_winter() || !winter_freezes())
		return FALSE
	return is_on_surface(A)

/// Every half minute (SSfortress): applies a new season to the world. The first check
/// after a round starts applies the saved season quietly.
/datum/fortress_state/proc/check_season()
	var/season = calendar_season()
	if(season == applied_season)
		return
	var/quiet = isnull(applied_season)
	applied_season = season
	dress_surface()
	if(quiet)
		return
	var/text
	switch(season)
		if(CALENDAR_SPRING)
			text = winter_freezes() ? "Spring has come. The ice on the surface thaws and the fields can be sown again." : "Spring has come."
		if(CALENDAR_SUMMER)
			text = "Summer has come."
		if(CALENDAR_AUTUMN)
			text = winter_freezes() ? "Autumn has come. Winter will freeze the surface in [CARAVAN_YEAR_MINUTES / 4] minutes of play." : "Autumn has come."
		if(CALENDAR_WINTER)
			text = winter_freezes() ? "Winter has come. The water on the surface freezes and nothing grows there until spring." : "Winter has come. It is too warm here for frost."
	add_chronicle(text)
	tell_dwarves(span_boldnotice(text))

/// TRUE while winter's frost lies on the surface, so new water there is ice at once.
/proc/surface_is_frozen()
	return GLOB.fortress?.applied_season == CALENDAR_WINTER && winter_freezes()

/// How the grass of the surface looks now: "snow", "autumn", or "grass" itself. Where winter brings
/// no frost it stays green all year. In evil land it is "blight" until snow covers it.
/proc/surface_look()
	if(embark_site().evil_strength() && !surface_is_frozen())
		return "blight"
	if(!winter_freezes())
		return "grass"
	switch(GLOB.fortress?.applied_season)
		if(CALENDAR_AUTUMN)
			return "autumn"
		if(CALENDAR_WINTER)
			return "snow"
	return "grass"

/// The season the trees of the surface show. Where winter brings no frost they never turn.
/proc/tree_season()
	var/season = GLOB.fortress?.applied_season
	if(!season || (season >= CALENDAR_AUTUMN && !winter_freezes()))
		return "summer"
	return season_name(season)

/// Dresses the surface for the season that applies, hilltops included: ice on the water, the look of
/// the grass, and the leaves of the trees. Every turf is looked up anew: water is dug and filled in,
/// and grass burns, between seasons.
/proc/dress_surface()
	if(!GLOB.surface_z)
		return
	var/frozen = surface_is_frozen()
	var/look = surface_look()
	for(var/turf/T as anything in block(locate(1, 1, GLOB.surface_z), locate(world.maxx, world.maxy, GLOB.surface_z)))
		if(istype(T, /turf/open/water))
			var/turf/open/water/W = T
			W.set_frozen(frozen)
		else if(istype(T, /turf/open/floor/dirt/grass))
			var/turf/open/floor/dirt/grass/G = T
			G.set_look(look)
		for(var/storey in T.storey_pieces)
			if(text2num(storey) <= 0)
				continue
			for(var/obj/structure/storey/floor/F in T.storey_pieces[storey])
				if(F.is_grassy())
					F.icon_state = "[look]-0"
		for(var/obj/structure/plant/tree/tree in T) // any storey: those of caves keep their look
			tree.update_appearance(UPDATE_ICON_STATE)
		CHECK_TICK
	SSliquids.season_changed()

/// TRUE when this floor is grass, in whatever season: the top of a hill.
/obj/structure/storey/floor/proc/is_grassy()
	var/turf/open/floor/dirt/grass/grass = /turf/open/floor/dirt/grass
	return icon == initial(grass.icon) && (icon_state in list("grass-0", "autumn-0", "snow-0", "blight-0"))

// The pictures of ice and snow are drawn by tools/sprites/create_winter.py, those of autumn by create_seasons.py.
/// The ice is a sheet this many tiles wide and high: a tile shows the part it stands on.
#define ICE_SHEET 8
/// How many pictures of open snow there are besides the plain one.
#define SNOW_PICTURES 24

/turf/open/water
	/// Iced over: walkable at full speed, cannot be drunk from or filled from.
	var/frozen = FALSE

/turf/open/water/proc/set_frozen(new_frozen)
	if(frozen == new_frozen)
		return
	frozen = new_frozen
	if(frozen)
		name = "ice"
		desc = "Frozen water. It will thaw in spring."
		slowdown = 0
	else
		name = initial(name)
		desc = initial(desc)
		slowdown = initial(slowdown)
	show_water()
	update_appearance(UPDATE_OVERLAYS)

/// The number of the water's shape, by the water beside it.
/turf/open/water/proc/water_shape()
	return isnull(smoothing_junction) ? 255 : smoothing_junction

/// Shows water or ice. The banks are overlays (update_overlays()).
/turf/open/water/proc/show_water()
	color = initial(color) // saves from before ice had its own picture hold a tint
	icon_state = frozen ? "ice-[x % ICE_SHEET]-[y % ICE_SHEET]" : liquid_state(base_icon_state, src, water_shape())

/// Gives the grass the look of a season (surface_look()).
/turf/open/floor/dirt/grass/proc/set_look(look)
	if(base_icon_state == look)
		return
	base_icon_state = look
	switch(look)
		if("snow")
			name = "snowy grass"
			desc = "Snow lies over the grass. It will melt in spring."
		if("autumn")
			name = "dry grass"
			desc = "It has gone yellow with the autumn."
		if("blight")
			name = "withered grass"
			desc = "It is grey and brittle."
		else
			name = initial(name)
			desc = initial(desc)
	set_smoothed_icon_state(smoothing_junction || NONE)

/turf/open/floor/dirt/grass/set_smoothed_icon_state(new_junction)
	. = ..()
	if(icon_state != "snow-255")
		return
	// Scattered by place, so no pattern shows and a tile looks the same every time.
	var/number = (x * x * 7 + y * y * 11 + x * y * 13 + x * 5 + y * 3) % 61
	if(number < SNOW_PICTURES)
		icon_state = "snow-255-[number]"

#undef ICE_SHEET
#undef SNOW_PICTURES
