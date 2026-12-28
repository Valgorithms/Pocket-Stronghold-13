/// The fortress calendar: play time gives the date and season, winter freezes surface
/// water and the surface soil, spring thaws them.
/datum/unit_test/fortress_calendar/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/saved_minutes = fort.caravan_minutes
	var/saved_applied = fort.applied_season
	var/saved_surface = GLOB.surface_z
	var/chronicle_len = length(fort.chronicle)

	fort.caravan_minutes = 0
	TEST_ASSERT_EQUAL(fort.date_text(), "Year 1, early spring", "A new fortress should start in early spring of year 1")
	fort.caravan_minutes = CARAVAN_YEAR_MINUTES / 2 + 1
	TEST_ASSERT_EQUAL(fort.calendar_season(), CALENDAR_AUTUMN, "Half a year in should be autumn")
	fort.caravan_minutes = CARAVAN_YEAR_MINUTES * 2 - 1
	TEST_ASSERT_EQUAL(fort.date_text(), "Year 2, late winter", "The last minute of a year should be late winter")
	TEST_ASSERT(fort.is_winter(), "Late winter is winter")
	fort.caravan_minutes = CARAVAN_YEAR_MINUTES * 2
	TEST_ASSERT_EQUAL(fort.date_text(), "Year 3, early spring", "A new year should start in spring")

	var/turf/base = run_loc_floor_bottom_left
	var/turf/pond_spot = locate(base.x + 1, base.y + 1, base.z)
	var/old_type = pond_spot.type
	var/turf/open/water/pond = pond_spot.ChangeTurf(/turf/open/water)
	TEST_ASSERT(istype(pond), "The test pond should be water")
	pond.set_frozen(TRUE)
	TEST_ASSERT_EQUAL(pond.name, "ice", "Frozen water should be ice")
	TEST_ASSERT_EQUAL(pond.slowdown, 0, "Ice should not slow walkers")
	TEST_ASSERT_EQUAL(findtext(pond.icon_state, "ice-"), 1, "Ice should have a picture of its own")
	TEST_ASSERT(pond.icon_state in icon_states(pond.icon), "[pond.icon_state] should be drawn")
	pond.set_smoothed_icon_state(NORTH)
	TEST_ASSERT_EQUAL(findtext(pond.icon_state, "ice-"), 1, "Ice should stay ice when the water beside it changes")
	pond.set_frozen(FALSE)
	TEST_ASSERT_EQUAL(pond.slowdown, initial(pond.slowdown), "Thawed water should slow walkers again")
	TEST_ASSERT_EQUAL(pond.icon_state, "water-[NORTH]", "Thawed water should take the shape it has now")
	pond.ChangeTurf(old_type)

	GLOB.surface_z = base.z
	var/turf/field = locate(base.x + 2, base.y + 2, base.z)
	fort.caravan_minutes = CARAVAN_YEAR_MINUTES - 1
	TEST_ASSERT(winter_holds(field), "Winter should hold the surface level")
	var/obj/structure/farm_plot/plot = allocate(/obj/structure/farm_plot, field)
	var/mob/living/carbon/human/farmer = allocate(/mob/living/carbon/human, field)
	var/obj/item/growable/seeds/seed = allocate(/obj/item/growable/seeds/plump_helmet, field)
	farmer.put_in_hands(seed)
	plot.attackby(seed, farmer)
	TEST_ASSERT(isnull(plot.myplant), "Frozen surface soil should not take seeds")
	GLOB.surface_z = base.z + 1
	TEST_ASSERT(!winter_holds(field), "Winter should not reach below the surface")

	fort.applied_season = null
	fort.check_season()
	TEST_ASSERT_EQUAL(fort.applied_season, CALENDAR_WINTER, "The first season check should apply the saved season")
	TEST_ASSERT_EQUAL(length(fort.chronicle), chronicle_len, "The first season check should be quiet")
	GLOB.surface_z = base.z
	pond = pond_spot.ChangeTurf(/turf/open/water)
	TEST_ASSERT(pond.frozen, "Water made in winter should be ice")
	var/turf/meadow_spot = locate(base.x + 3, base.y + 3, base.z)
	var/old_meadow = meadow_spot.type
	var/turf/open/floor/dirt/grass/meadow = meadow_spot.ChangeTurf(/turf/open/floor/dirt/grass)
	TEST_ASSERT_EQUAL(findtext(meadow.icon_state, "snow-"), 1, "Grass in winter should lie under snow")
	meadow.smoothing_flags = NONE // or it is shaped anew by what lies beside it while the seasons change
	meadow.set_smoothed_icon_state(255)
	TEST_ASSERT(meadow.icon_state in icon_states(meadow.icon), "[meadow.icon_state] should be drawn")
	fort.caravan_minutes = CARAVAN_YEAR_MINUTES
	fort.check_season()
	TEST_ASSERT(!pond.frozen, "Water made in winter should thaw in spring")
	TEST_ASSERT_EQUAL(meadow.icon_state, "grass-255", "The snow should melt in spring")
	meadow.ChangeTurf(old_meadow)
	pond.ChangeTurf(old_type)
	GLOB.surface_z = base.z + 1
	TEST_ASSERT_EQUAL(fort.applied_season, CALENDAR_SPRING, "Spring should follow winter")
	TEST_ASSERT_EQUAL(length(fort.chronicle), chronicle_len + 1, "A new season should go in the chronicle")
	TEST_ASSERT(findtext(fort.chronicle[length(fort.chronicle)]["time"], "Year 2"), "Chronicle entries should carry the fortress date")

	if(plot.myplant)
		qdel(plot.myplant)
	fort.caravan_minutes = saved_minutes
	fort.applied_season = saved_applied
	GLOB.surface_z = saved_surface
	fort.chronicle.Cut(chronicle_len + 1)
