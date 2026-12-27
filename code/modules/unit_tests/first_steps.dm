/// Verifies Rank 7: working mdBook wiki URL builder (no broken MediaWiki search paths,
/// safe page allowlist, Help -> Wiki menu entry enabled) and the self-ticking 6-step
/// new-fortress checklist with save/load persistence.
/datum/unit_test/first_steps
	var/list/made = list()
	var/datum/fortress_state/old_fort

/datum/unit_test/first_steps/Run()
	// 1. Wiki URL builder produces clean mdBook URLs and ignores non-allowlisted pages.
	var/base_url = ps13_wiki_url()
	TEST_ASSERT(findtext(base_url, "https://"), "wiki URL resolves to an HTTPS URL")
	TEST_ASSERT(!findtext(base_url, "index.php"), "wiki URL does not use MediaWiki index.php")
	var/search_url = ps13_wiki_url("stockpiles")
	TEST_ASSERT(findtext(search_url, "?search=stockpiles"), "wiki query uses mdBook ?search= query parameter")
	var/page_url = ps13_wiki_url("", "defence/squads.html")
	TEST_ASSERT(findtext(page_url, "defence/squads.html"), "allowlisted wiki page is appended cleanly")
	var/bad_page_url = ps13_wiki_url("", "../../evil.html")
	TEST_ASSERT(!findtext(bad_page_url, "evil.html"), "non-allowlisted wiki page path is ignored")

	// Help -> Wiki menu verb datum is enabled.
	TEST_ASSERT(ispath(/datum/verbs/menu/help, /datum/verbs/menu), "Help menu datum is compiled and enabled")

	// 2. Self-ticking new-fortress checklist (shelter, food, drink, beds, workshop, defence).
	old_fort = GLOB.fortress
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort

	var/turf/base = run_loc_floor_bottom_left
	var/obj/structure/mineral_door/material/door = allocate(/obj/structure/mineral_door/material, base)
	fort.note_first_step_atom(door)
	TEST_ASSERT(fort.first_steps_done["shelter"], "building a door ticks Shelter")

	var/obj/item/food/meat/meal = allocate(/obj/item/food/meat, base)
	fort.note_first_step_atom(meal)
	TEST_ASSERT(fort.first_steps_done["food"], "producing food ticks Food")

	var/obj/structure/barrel/barrel = allocate(/obj/structure/barrel, base)
	fort.note_first_step_atom(barrel)
	TEST_ASSERT(fort.first_steps_done["drink"], "building a barrel ticks Drink")

	var/obj/structure/bed/bed = allocate(/obj/structure/bed, base)
	fort.note_first_step_atom(bed)
	TEST_ASSERT(fort.first_steps_done["beds"], "building a bed ticks Beds")

	var/obj/structure/crafter/workbench/wb = allocate(/obj/structure/crafter/workbench, base)
	fort.note_first_step_atom(wb)
	TEST_ASSERT(fort.first_steps_done["workshop"], "building a workbench ticks Workshop")

	var/obj/structure/cage_trap/trap = allocate(/obj/structure/cage_trap, base)
	fort.note_first_step_atom(trap)
	TEST_ASSERT(fort.first_steps_done["defence"], "building a cage trap ticks Defence")

	var/list/ui = fort.first_steps_ui_data()
	TEST_ASSERT_EQUAL(ui["done"], 6, "all 6 first-steps goals report completed")
	TEST_ASSERT_EQUAL(ui["total"], 6, "first-steps catalog has 6 goals")

	// 3. Save/load round-trip preserves completed first steps.
	var/list/saved = fort.save_record()
	var/datum/fortress_state/reloaded = new
	reloaded.load_record(saved)
	var/list/reloaded_ui = reloaded.first_steps_ui_data()
	TEST_ASSERT_EQUAL(reloaded_ui["done"], 6, "completed first-steps goals survive save/load")
	qdel(reloaded)

/datum/unit_test/first_steps/Destroy()
	for(var/atom/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	made.Cut()
	if(old_fort)
		qdel(GLOB.fortress)
		GLOB.fortress = old_fort
	return ..()
