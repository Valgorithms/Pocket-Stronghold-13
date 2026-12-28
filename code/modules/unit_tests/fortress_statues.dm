/// Statues, pedestals, display cases, trophies and museums (crafts/statues.dm, crafts/displays.dm,
/// fortress/trophies.dm, fortress/museums.dm).
/datum/unit_test/fortress_statues
	var/turf/base
	var/datum/fortress_state/fort
	var/list/kept = list()
	var/list/made = list()

/datum/unit_test/fortress_statues/Run()
	base = run_loc_floor_bottom_left
	fort = GLOB.fortress
	SSfortress.can_fire = FALSE // or it puts those nobody plays to sleep
	for(var/name in list("stockpiles", "artifacts", "notable_kills", "slain_beasts", "memorials", "chronicle", "created_wealth", "bonds", "petitions", "petition_rests", "visitors", "home_relations", "home", "engravings", "orders", "kobold_thefts"))
		kept[name] = fort.vars[name]
		if(islist(kept[name]))
			fort.vars[name] = list()
	fort.home = null
	check()

/datum/unit_test/fortress_statues/proc/check()
	return

/datum/unit_test/fortress_statues/Destroy()
	for(var/datum/thing in made)
		if(!QDELETED(thing))
			qdel(thing)
	for(var/obj/structure/showpiece/S as anything in GLOB.showpieces.Copy())
		qdel(S)
	for(var/obj/item/I in range(7, base))
		if(istype(I, /obj/item/statue) || istype(I, /obj/item/trophy))
			qdel(I)
	for(var/datum/stockpile/S as anything in fort.stockpiles)
		qdel(S)
	for(var/name in kept)
		fort.vars[name] = kept[name]
	SSfortress.can_fire = TRUE
	return ..()

/datum/unit_test/fortress_statues/proc/spot(x, y)
	return locate(base.x + x, base.y + y, base.z)

/// A dwarf of the fortress that does nothing of its own accord.
/datum/unit_test/fortress_statues/proc/dwarf(name, x, y, runs_itself = FALSE)
	var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = name, "profession" = "Miner"), spot(x, y))
	made += H
	if(runs_itself)
		dwarf_ai_take(H)
	else
		QDEL_NULL(H.ai_controller)
	fortress_wake_dwarf(H)
	H.set_nutrition(NUTRITION_LEVEL_FULL)
	H.hydration = HYDRATION_LEVEL_NORMAL
	return H

/datum/unit_test/fortress_statues/proc/plan(datum/ai_controller/dwarf/controller)
	controller.CancelActions()
	controller.blackboard["dwarf_next_think"] = 0
	controller.blackboard["dwarf_busy_until"] = 0
	controller.SelectBehaviors(1)

/// The admiration H feels now, or null.
/datum/unit_test/fortress_statues/proc/admiration(mob/living/carbon/human/H)
	RETURN_TYPE(/datum/mood_event)
	var/datum/component/mood/mood = H.GetComponent(/datum/component/mood)
	return mood?.mood_events["admired"]

/datum/unit_test/fortress_statues/proc/saved_and_loaded(atom/thing, turf/where)
	return SSworld_save.load_atom(json_decode(json_encode(SSworld_save.save_atom(thing))), where)

/// What statues can show, and how one is made, set up, saved and taken down.
/datum/unit_test/fortress_statues/subjects_and_making

/datum/unit_test/fortress_statues/subjects_and_making/check()
	var/list/gods = fort.home_gods()
	TEST_ASSERT_EQUAL(length(gods), 4, "The home has four gods")
	var/list/names = list()
	for(var/list/god as anything in gods)
		names |= god["name"]
	TEST_ASSERT_EQUAL(length(names), 4, "each with a name of its own")
	TEST_ASSERT_EQUAL(json_encode(fort.home_gods()), json_encode(gods), "and always the same")

	var/mob/living/carbon/human/mason = dwarf("Urist Founder", 0, 0)
	mason.fortress_wave = "embark"
	fort.notable_kills = list("Uroth the Forgotten Beast" = list("kind" = "spider", "by" = "Urist Founder"), "Zinul the Forgotten Beast" = list("kind" = "blob", "by" = "Urist Founder"))
	fort.slain_beasts = list("Urthog" = "Doren")
	fort.memorials = list("Lost Dwarf")
	fort.artifacts = list("Oddomathel, crown, by Rith")
	fort.chronicle = list(list("time" = "Year 1, early Spring", "text" = "The goblin siege was broken."), list("time" = "Year 1, late Spring", "text" = "Urist came home."))
	var/list/by_kind = list()
	var/list/pictures = icon_states('dwarfs/icons/structures/statues.dmi')
	var/list/small = icon_states('dwarfs/icons/items/statues.dmi')
	for(var/list/subject as anything in fort.statue_subjects())
		LAZYADDASSOCLIST(by_kind, subject["kind"], subject)
		TEST_ASSERT(subject["title"] && subject["text"], "Every subject has a title and says what it is")
		TEST_ASSERT((subject["figure"] in pictures) && (subject["figure"] in small), "The figure [subject["figure"]] is drawn, standing and carried")
	TEST_ASSERT_EQUAL(length(by_kind["battle"]), 1, "A siege that was broken is a subject, other news are not")
	TEST_ASSERT_EQUAL(by_kind["battle"][1]["title"], "the goblin siege", "named after who came")
	TEST_ASSERT_EQUAL(length(by_kind["beast"]), 3, "Every beast that was killed is one")
	TEST_ASSERT_EQUAL(by_kind["artifact"][1]["title"], "Oddomathel", "and an artifact")
	TEST_ASSERT_EQUAL(by_kind["dead"][1]["who"], "Lost Dwarf", "and the dead")
	TEST_ASSERT(by_kind["founder"] || by_kind["leader"], "and a founder")
	for(var/kind in list("dragon", "hydra", "roc", "bronze colossus", "titan", "spider", "brute"))
		TEST_ASSERT(statue_beast_figure(kind) in pictures, "A [kind] has a figure")

	// A mason makes one at the table: it shows something, is worth something and has a maker.
	var/obj/structure/crafter/stonecutter_table/table = allocate(/obj/structure/crafter/stonecutter_table, spot(1, 0))
	table.set_recipe(/datum/crafter_recipe/craft_recipe/stone_statue)
	new /obj/item/stack/sheet/stone(table, 6)
	table.check_ready()
	TEST_ASSERT(table.ready, "Six stones make a statue")
	table.selected_recipe.crafting_time = 1
	var/wealth = fort.created_wealth
	table.assemble(mason)
	var/obj/item/statue/stone/carved = locate() in spot(1, 0)
	TEST_ASSERT(carved, "The mason carves a statue")
	TEST_ASSERT_EQUAL(carved.maker, mason.real_name, "and is its maker")
	TEST_ASSERT(carved.subject_text && carved.figure == carved.icon_state, "It shows something")
	TEST_ASSERT(fort.created_wealth >= wealth + 40, "and is wealth: [fort.created_wealth - wealth]")
	TEST_ASSERT(ispath(carved.materials, /datum/material/stone), "It is of stone")

	// One whose maker chose.
	carved.show_subject(by_kind["dead"][1])
	TEST_ASSERT(findtext(carved.name, "statue of Lost Dwarf"), "A statue is named after what it shows: [carved.name]")
	carved.update_stats(5)
	TEST_ASSERT_EQUAL(carved.name, "☼statue of Lost Dwarf☼", "with the marks of its quality")
	table.set_recipe(/datum/crafter_recipe/craft_recipe/stone_statue)
	var/obj/item/stack/sheet/stone/left = new(table, 6)
	table.selected_recipe.statue_subject = by_kind["battle"][1]
	var/obj/item/statue/stone/chosen = allocate(/obj/item/statue/stone, spot(0, 3))
	chosen.crafted_out_of(list(left), mason)
	TEST_ASSERT_EQUAL(chosen.figure, "battle", "The maker's choice is what it shows")
	qdel(left)
	qdel(chosen)

	// Set up by hand.
	mason.put_in_hands(carved)
	mason.setDir(NORTH)
	wealth = fort.created_wealth
	TEST_ASSERT(carved.room_before(mason), "There is room to the north")
	mason.setDir(EAST)
	TEST_ASSERT(!carved.room_before(mason), "but none on the table")
	var/obj/structure/showpiece/statue/standing = carved.stand_on(spot(0, 1), 0)
	TEST_ASSERT(QDELETED(carved), "What was carried stands now")
	TEST_ASSERT(standing.density && standing.anchored, "and is in the way")
	TEST_ASSERT_EQUAL(standing.name, "☼statue of Lost Dwarf☼", "It is the same statue")
	TEST_ASSERT_EQUAL(standing.grade, 5, "as well made as before")
	TEST_ASSERT_EQUAL(standing.icon_state, "fallen", "with the same figure")
	TEST_ASSERT_EQUAL(fort.created_wealth, wealth, "and no new wealth")
	TEST_ASSERT(findtext(jointext(standing.examine(mason), " "), "in memory of Lost Dwarf"), "A look at it tells what it shows")
	var/area/A = get_area(standing)
	var/beauty = A.totalbeauty

	// Saved as it stands, and taken down.
	var/obj/structure/showpiece/statue/loaded = saved_and_loaded(standing, spot(0, 2))
	TEST_ASSERT(istype(loaded), "A statue is saved")
	for(var/name in list("name", "figure", "icon_state", "subject_text", "subject_who", "maker", "grade", "materials"))
		TEST_ASSERT_EQUAL(loaded.vars[name], standing.vars[name], "with its [name]")
	TEST_ASSERT_EQUAL(A.totalbeauty, beauty + 150, "and makes its room lovelier again")
	qdel(loaded)
	TEST_ASSERT_EQUAL(A.totalbeauty, beauty, "until it is gone")
	var/obj/item/statue/lying = standing.take_down()
	TEST_ASSERT(istype(lying, /obj/item/statue/stone) && lying.figure == "fallen" && lying.grade == 5, "Taken down it is the same statue to carry")
	TEST_ASSERT(QDELETED(standing), "and stands no more")
	TEST_ASSERT_EQUAL(lying.desc, initial(lying.desc), "with the words for one to carry")

	// A mood can make one: it keeps its own name.
	lying.name = "Kadolonol, stone statue"
	lying.desc = "[lying.desc] This is an artifact."
	lying.show_subject(by_kind["god"][1])
	TEST_ASSERT_EQUAL(lying.name, "Kadolonol, stone statue", "An artifact keeps its name")
	standing = lying.stand_on(spot(0, 1), 0)
	TEST_ASSERT(findtext(standing.desc, "This is an artifact.") && !findtext(standing.desc, "in your hand"), "and what is told of it")

	// Metal, at the workbench.
	var/obj/item/statue/metal/cast = allocate(/obj/item/statue/metal, spot(0, 3))
	cast.apply_material(/datum/material/gold)
	standing = cast.stand_on(spot(0, 2), 0)
	TEST_ASSERT_EQUAL(standing.materials, /datum/material/gold, "A cast statue keeps its metal")
	TEST_ASSERT(istype(standing.take_down(), /obj/item/statue/metal), "and is a metal one again when it is taken down")

	// None is made twice while others wait.
	for(var/list/subject as anything in fort.statue_subjects())
		var/obj/item/statue/stone/S = allocate(/obj/item/statue/stone, spot(0, 3))
		if(subject["title"] == "Oddomathel")
			qdel(S)
			continue
		S.show_subject(subject)
		S.stand_on(spot(0, 3), 0)
	for(var/i in 1 to 5)
		TEST_ASSERT_EQUAL(fort.any_statue_subject()["title"], "Oddomathel", "A sculptor nobody asks takes what has no statue yet")

	var/list/record = list()
	fort.statues_save_record(record)
	record = json_decode(json_encode(record))
	fort.statues_load_record(record)
	TEST_ASSERT_EQUAL(fort.notable_kills["Uroth the Forgotten Beast"]["kind"], "spider", "What was killed is saved")

/// Blueprints for statues, on the ground and on a storey, built by dwarves nobody plays.
/datum/unit_test/fortress_statues/building

/datum/unit_test/fortress_statues/building/check()
	var/mob/living/carbon/human/builder = dwarf("Urist Builder", 0, 0, TRUE)
	var/datum/ai_controller/dwarf/controller = builder.ai_controller
	builder.put_in_hands(new /obj/item/builder_hammer(builder))
	var/obj/structure/blueprint/statue/marked = allocate(/obj/structure/blueprint/statue, spot(1, 1))
	marked.update_appearance()
	var/obj/item/statue/stone/S = allocate(/obj/item/statue/stone, spot(0, 1))
	S.update_stats(3)
	var/named = S.name
	TEST_ASSERT(dwarf_ai_build_blueprint(builder, controller), "A dwarf sees to a place marked out for a statue")
	TEST_ASSERT_EQUAL(controller.current_movement_target, S, "and fetches one")
	controller.CancelActions()
	controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES // as it is while it builds, or it walks off
	builder.put_in_hands(S)
	marked.attackby(S, builder)
	TEST_ASSERT_EQUAL(S.loc, marked, "It brings the statue there")
	marked.build_time = 1
	marked.attackby(builder.is_holding_tool(TOOL_BUILDER_HAMMER), builder)
	var/obj/structure/showpiece/statue/standing = locate() in spot(1, 1)
	TEST_ASSERT(standing, "and sets it up")
	TEST_ASSERT_EQUAL(standing.name, named, "The one it brought, that is")
	TEST_ASSERT(QDELETED(marked) && QDELETED(S), "and nothing is left of the plan")

	var/turf/above = spot(3, 3)
	new /obj/structure/storey/floor(above, 1)
	var/obj/item/statue/stone/up = storey_new(/obj/item/statue/stone, above, 1)
	TEST_ASSERT(statue_has_room(above, 1), "A statue can stand upstairs")
	TEST_ASSERT(!statue_has_room(spot(4, 3), 1), "but not on air")
	standing = up.stand_on(above, 1)
	TEST_ASSERT_EQUAL(storey_of(standing), 1, "It stands on its storey")
	TEST_ASSERT(statue_has_room(above, 0), "and is in nobody's way below")
	var/obj/item/lying = standing.take_down()
	TEST_ASSERT_EQUAL(storey_of(lying), 1, "Taken down, it lies there")
	for(var/obj/structure/storey/piece in above)
		qdel(piece)

/// What pedestals and cases take, show, lock away and are worth, and that all of it is saved.
/datum/unit_test/fortress_statues/displays

/datum/unit_test/fortress_statues/displays/check()
	var/mob/living/carbon/human/keeper = dwarf("Urist Keeper", 0, 0)
	keeper.a_intent = INTENT_HELP
	fort.artifacts = list("Oddomathel, crown, by Rith")
	var/obj/structure/showpiece/display/pedestal/pedestal = allocate(/obj/structure/showpiece/display/pedestal, spot(1, 0))
	var/obj/structure/showpiece/display/case/case = allocate(/obj/structure/showpiece/display/case, spot(0, 1))
	var/area/A = get_area(pedestal)
	var/beauty = A.totalbeauty
	var/bare = length(pedestal.update_overlays())
	TEST_ASSERT_EQUAL(pedestal.sight_grade(), 0, "There is nothing to see on an empty pedestal")
	TEST_ASSERT(case.managed_overlays, "An empty case has its front from the start")
	var/obj/item/clothing/head/crown/crown = allocate(/obj/item/clothing/head/crown, spot(0, 0))
	crown.name = "Oddomathel, crown"
	crown.grade = 6
	TEST_ASSERT(is_fortress_artifact(crown), "The crown is an artifact")
	keeper.put_in_hands(crown)
	pedestal.attackby(crown, keeper)
	TEST_ASSERT_EQUAL(pedestal.on_show(), crown, "It goes on the pedestal")
	TEST_ASSERT_EQUAL(length(pedestal.update_overlays()), bare + 1, "and is seen there")
	var/mutable_appearance/crown_seen = pedestal.shown_picture(crown)
	TEST_ASSERT(!crown_seen.pixel_y && crown_seen.pixel_z > 0, "before what stands behind it: pixel_y would put it farther back")
	TEST_ASSERT_EQUAL(A.totalbeauty, beauty + 180, "It makes the room lovelier")
	TEST_ASSERT_EQUAL(pedestal.shown_value(), fortress_item_value(crown) * 5, "and richer")
	var/obj/item/dagger/dagger = allocate(/obj/item/dagger, spot(0, 0))
	keeper.put_in_hands(dagger)
	pedestal.attackby(dagger, keeper)
	TEST_ASSERT_EQUAL(dagger.loc, keeper, "One thing at a time")
	keeper.dropItemToGround(dagger)
	TEST_ASSERT(pedestal.take_out(keeper), "It is taken out again")
	TEST_ASSERT(crown in keeper.held_items, "into the hands")
	TEST_ASSERT_EQUAL(A.totalbeauty, beauty, "and the room is as it was")
	TEST_ASSERT_EQUAL(length(pedestal.update_overlays()), bare, "with nothing to see")

	// A lock.
	case.attackby(crown, keeper)
	TEST_ASSERT_EQUAL(case.on_show(), crown, "A case takes it as well")
	var/obj/item/lock/lock = allocate(/obj/item/lock, spot(0, 0))
	var/obj/item/key/key = allocate(/obj/item/key, spot(0, 0))
	var/obj/item/key/wrong = allocate(/obj/item/key, spot(0, 0))
	key.key_id = lock.lock_id
	var/lock_id = lock.lock_id
	case.attackby(lock, keeper)
	TEST_ASSERT(QDELETED(lock) && !case.is_locked(), "A lock fits a case, open at first")
	case.attackby(wrong, keeper)
	TEST_ASSERT(!case.is_locked(), "The wrong key does nothing")
	case.attackby(key, keeper)
	TEST_ASSERT(case.is_locked(), "The right one locks it")
	case.attack_hand(keeper)
	TEST_ASSERT_EQUAL(case.on_show(), crown, "Locked, it lets nothing out")

	// Saved with what is in it and its lock.
	case.wish = "books"
	var/obj/structure/showpiece/display/case/loaded = saved_and_loaded(case, spot(2, 2))
	TEST_ASSERT(istype(loaded?.on_show(), /obj/item/clothing/head/crown), "A case is saved with what it shows")
	TEST_ASSERT_EQUAL(loaded.on_show().name, "Oddomathel, crown", "name and all")
	TEST_ASSERT(loaded.is_locked(), "still locked")
	var/datum/component/lock/kept_lock = loaded.GetComponent(/datum/component/lock)
	TEST_ASSERT_EQUAL(kept_lock.lock_id, lock_id, "for the same key")
	TEST_ASSERT_EQUAL(loaded.wish, "books", "with what dwarves put there")
	TEST_ASSERT_EQUAL(loaded.beauty_given, 180, "and lovely at once")
	qdel(loaded)
	for(var/obj/item/clothing/head/crown/copy in spot(2, 2))
		qdel(copy)

	case.attackby(key, keeper)
	TEST_ASSERT(!case.is_locked(), "The key opens it")
	qdel(case)
	TEST_ASSERT_EQUAL(crown.loc, spot(0, 1), "What a broken case held lies there")

	// Every kind has its pictures, and what it shows rests on its shelf.
	var/list/pictures = icon_states('dwarfs/icons/structures/displays.dmi')
	for(var/type in subtypesof(/obj/structure/showpiece/display))
		var/obj/structure/showpiece/display/D = allocate(type, spot(3, 3))
		var/list/needed = list(D.icon_state)
		if(istype(D, /obj/structure/showpiece/display/case))
			needed += list("[D.icon_state]_front", "[D.icon_state]_lock", "[D.icon_state]_plan")
		for(var/state in needed)
			TEST_ASSERT(state in pictures, "The picture [state] is missing")
		var/mutable_appearance/seen = D.shown_picture(dagger)
		TEST_ASSERT(seen.pixel_z > -10 && seen.pixel_z < 25, "A dagger on a [D] is at [seen.pixel_z]")
		qdel(D)

	// Storeys: what falls out stays on its own.
	var/obj/structure/showpiece/display/pedestal/up = storey_new(/obj/structure/showpiece/display/pedestal, spot(4, 1), 1)
	var/obj/item/dagger/shown = new(up)
	qdel(up)
	TEST_ASSERT_EQUAL(storey_of(shown), 1, "What stood upstairs lies upstairs")
	qdel(shown)

/// Who thinks what of a showpiece, and what it is worth to its room.
/datum/unit_test/fortress_statues/admiring

/datum/unit_test/fortress_statues/admiring/check()
	var/mob/living/carbon/human/viewer = dwarf("Urist Viewer", 0, 0)
	viewer.AddComponent(/datum/component/mood)
	viewer.dwarf_liked_items = list(/obj/item/shovel)
	viewer.dwarf_liked_materials = list(/datum/material/cloth)
	var/obj/item/statue/stone/S = allocate(/obj/item/statue/stone, spot(1, 0))
	S.show_subject(list("kind" = "dead", "title" = "Doren", "text" = "a warrior", "figure" = "fallen", "who" = "Doren"))
	S.update_stats(1)
	var/obj/structure/showpiece/statue/statue = S.stand_on(spot(1, 0), 0)
	TEST_ASSERT_EQUAL(statue.delight(viewer), 1, "A crude statue is a small pleasure")
	statue.grade = 6
	TEST_ASSERT_EQUAL(statue.delight(viewer), 4, "a legendary one a great one")
	viewer.dwarf_liked_materials = list(/datum/material/stone)
	TEST_ASSERT_EQUAL(statue.delight(viewer), 6, "greater still for who loves stone")
	statue.subject_who = viewer.real_name
	TEST_ASSERT_EQUAL(statue.delight(viewer), 8, "and one of themselves the greatest")

	statue.subject_who = null
	fort.check_showpieces()
	var/datum/mood_event/thought = admiration(viewer)
	TEST_ASSERT(thought, "Who stands by a statue admires it")
	TEST_ASSERT_EQUAL(thought.mood_change, 6, "as much as they like it")
	TEST_ASSERT(!statue.admired_by(viewer), "but not again at once")
	viewer.next_admire = 0
	statue.grade = 2
	TEST_ASSERT(statue.admired_by(viewer), "Later it does")
	TEST_ASSERT_EQUAL(admiration(viewer).mood_change, 4, "and the thought is the new one")
	var/mob/living/carbon/human/upstairs = dwarf("Rith Above", 2, 0)
	var/obj/structure/storey/floor/floor = new(spot(2, 0), 1)
	upstairs.set_storey(1)
	TEST_ASSERT(!showpiece_near(upstairs), "Nobody sees it from another storey")
	upstairs.set_storey(0)
	qdel(floor)
	TEST_ASSERT_EQUAL(showpiece_near(upstairs), statue, "but from their own")
	viewer.next_admire = 0
	var/obj/structure/showpiece/display/pedestal/empty = allocate(/obj/structure/showpiece/display/pedestal, spot(0, 1))
	TEST_ASSERT(!empty.admired_by(viewer), "Nobody admires an empty pedestal")

	// A dwarf that walks by stops.
	var/mob/living/carbon/human/walker = dwarf("Doren Walker", 0, 2, TRUE)
	walker.AddComponent(/datum/component/mood)
	dwarf_ai_pass_showpiece(walker.ai_controller)
	TEST_ASSERT(!walker.next_admire, "Too far off to stop for")
	walker.forceMove(spot(2, 1))
	dwarf_ai_pass_showpiece(walker.ai_controller)
	TEST_ASSERT(admiration(walker), "Who walks past stops and admires it")
	TEST_ASSERT(!COOLDOWN_FINISHED(walker.ai_controller, movement_cooldown), "and stands for a moment")

	// Worth.
	var/datum/stockpile/temple = fort.add_stockpile("Test Temple", FORTRESS_TEMPLE, base.x, base.y, base.z, 2, 1)
	var/with_statue = temple.location_value()
	TEST_ASSERT(with_statue >= 80, "A statue counts for the room it stands in: [with_statue]")
	statue.grade = 5
	TEST_ASSERT(temple.location_value() > with_statue, "a finer one for more")

/// Dwarves nobody plays fill displays and museums, look at them and cut trophies.
/datum/unit_test/fortress_statues/unplayed

/datum/unit_test/fortress_statues/unplayed/check()
	var/mob/living/carbon/human/H = dwarf("Urist Curator", 0, 0, TRUE)
	var/datum/ai_controller/dwarf/controller = H.ai_controller
	fort.artifacts = list("Oddomathel, crown, by Rith")
	var/obj/structure/showpiece/display/pedestal/pedestal = allocate(/obj/structure/showpiece/display/pedestal, spot(2, 2))
	var/obj/item/clothing/head/crown/crown = allocate(/obj/item/clothing/head/crown, spot(1, 0))
	crown.name = "Oddomathel, crown"
	var/obj/item/dagger/own = new(H)
	own.grade = 6
	H.put_in_hands(own)
	plan(controller)
	TEST_ASSERT_EQUAL(controller.current_movement_target, crown, "It goes for the artifact that lies about")
	var/datum/ai_behavior/dwarf_need/fetch_tool/fetch = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/fetch_tool)
	TEST_ASSERT(fetch.use(H, controller, crown), "It takes it")
	plan(controller)
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/work_with) in controller.current_behaviors, "It brings it to the pedestal")
	TEST_ASSERT_EQUAL(controller.current_movement_target, pedestal, "that waits for it")
	controller.CancelActions()
	H.forceMove(spot(1, 1))
	dwarf_ai_run_work_with(H, controller, crown, pedestal)
	TEST_ASSERT_EQUAL(pedestal.on_show(), crown, "and puts it there")

	// Nobody's own weapon goes on show, and only fine ones at all.
	var/obj/structure/showpiece/display/case/case = allocate(/obj/structure/showpiece/display/case, spot(0, 2))
	case.wish = "arms"
	controller.blackboard["dwarf_show_next"] = 0
	TEST_ASSERT(!dwarf_ai_showpieces(H, controller), "It keeps its own dagger")
	var/obj/item/dagger/plain = allocate(/obj/item/dagger, spot(1, 0))
	plain.grade = 1
	TEST_ASSERT(!case.wishes_for(plain), "A plain one is not worth a case")
	plain.grade = 4
	TEST_ASSERT(case.wishes_for(plain), "A fine one is")
	controller.blackboard["dwarf_show_next"] = 0
	case.fit_lock("test", TRUE)
	TEST_ASSERT(!dwarf_ai_showpieces(H, controller), "A locked case is left alone")
	qdel(case)
	qdel(plain)

	// Statues for the museum.
	var/datum/stockpile/museum = fort.add_stockpile("Test Museum", FORTRESS_MUSEUM, base.x + 2, base.y + 2, base.z, 3, 3)
	TEST_ASSERT(istype(museum), "A museum can be marked out")
	TEST_ASSERT_EQUAL(fort.location_words(museum), "museum, 1 thing on show, 1 of them artifacts or trophies, worth [round(museum.location_value())]", "It says what it has")
	var/obj/item/statue/stone/S = allocate(/obj/item/statue/stone, spot(1, 0))
	S.stop_pulling()
	controller.blackboard["dwarf_show_next"] = 0
	TEST_ASSERT(dwarf_ai_showpieces(H, controller), "A statue that lies about is for the museum")
	TEST_ASSERT_EQUAL(controller.current_movement_target, S, "It fetches it")
	H.dropItemToGround(own)
	fetch.use(H, controller, S)
	controller.CancelActions()
	TEST_ASSERT(dwarf_ai_showpieces(H, controller), "It carries it there")
	var/turf/place = controller.current_movement_target
	TEST_ASSERT(museum.contains(place, 0) && place != spot(2, 2), "to a free place in the museum")
	controller.CancelActions()
	H.forceMove(get_step(place, SOUTH))
	controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
	dwarf_ai_run_set_up(H, controller, S, place)
	TEST_ASSERT(locate(/obj/structure/showpiece/statue) in place, "and sets it up")
	TEST_ASSERT_EQUAL(length(museum.sights()), 2, "There are two things to see now")

	// An idle dwarf goes to look.
	controller.CancelActions()
	controller.blackboard["dwarf_museum_next"] = 0
	fort.set_need(H, NEED_TAKE_IT_EASY, 0)
	TEST_ASSERT(dwarf_ai_visit_museum(H, controller), "With nothing to do it goes to the museum")
	var/datum/ai_behavior/dwarf_need/look_at_sight/look = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/look_at_sight)
	TEST_ASSERT(look.use(H, controller, pedestal), "and looks")
	TEST_ASSERT(fort.get_need(H, NEED_TAKE_IT_EASY) > 0, "That is a rest")
	controller.CancelActions()
	TEST_ASSERT(!dwarf_ai_visit_museum(H, controller), "For a while that is enough")

	// A trophy.
	var/mob/living/simple_animal/hostile/cave_dragon/forgotten/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/forgotten, get_step(H, WEST)) // near by: it is dark
	beast.set_body_plan("brute")
	beast.lastattacker = H.real_name
	TEST_ASSERT(!dwarf_ai_cut_trophy(H, controller), "A live beast keeps its horns")
	beast.death()
	TEST_ASSERT_EQUAL(fort.notable_kills[beast.real_name]["by"], H.real_name, "The fortress remembers who killed it")
	var/obj/item/kitchen/knife/knife = allocate(/obj/item/kitchen/knife, H.loc)
	H.put_in_hands(knife)
	TEST_ASSERT(dwarf_ai_cut_trophy(H, controller), "A dwarf sees to a dead one")
	controller.CancelActions()
	var/obj/item/trophy/trophy = beast.cut_trophy()
	TEST_ASSERT_EQUAL(trophy.name, "horn of [beast.real_name]", "What it cuts off is its horn")
	TEST_ASSERT_EQUAL(trophy.killer, H.real_name, "and tells who killed it")
	TEST_ASSERT(fortress_item_value(trophy) >= 300, "worth a good deal")
	TEST_ASSERT(!dwarf_ai_cut_trophy(H, controller), "Once is enough")
	TEST_ASSERT(pedestal.wishes_for(trophy), "It is something for a pedestal")
	var/list/drawn = icon_states('dwarfs/icons/items/statues.dmi')
	var/list/held = icon_states('dwarfs/icons/mob/inhand/statues_left.dmi') & icon_states('dwarfs/icons/mob/inhand/statues_right.dmi')
	TEST_ASSERT("statue" in held, "A statue is seen in the hands")
	for(var/kind in list("dragon", "cave dragon", "hydra", "roc", "bronze colossus", "titan", "spider", "brute", "blob"))
		var/state = trophy_of(kind)["state"]
		TEST_ASSERT((state in drawn) && (state in held), "The trophy of a [kind] is drawn, lying and held")

/// A thief at a case, and visitors who come for a museum.
/datum/unit_test/fortress_statues/visitors_and_thieves

/datum/unit_test/fortress_statues/visitors_and_thieves/check()
	fort.artifacts = list("Oddomathel, crown, by Rith")
	var/mob/living/carbon/human/sleeper = dwarf("Urist Asleep", 4, 4)
	sleeper.fall_asleep(10 MINUTES)
	var/obj/structure/showpiece/display/case/case = allocate(/obj/structure/showpiece/display/case, spot(0, 1))
	var/obj/item/clothing/head/crown/crown = new(case)
	crown.name = "Oddomathel, crown"
	crown.grade = 6
	case.fit_lock("test", TRUE)
	var/mob/living/simple_animal/hostile/retaliate/kobold/thief/K = allocate(/mob/living/simple_animal/hostile/retaliate/kobold/thief, spot(0, 0))
	K.wander = FALSE
	TEST_ASSERT(thief_wants(K, crown), "What is on show is worth stealing")
	var/datum/component/skulking/thief/hiding = K.AddComponent(/datum/component/skulking/thief, spot(2, 0))
	STOP_PROCESSING(SSprocessing, hiding)
	hiding.prize = crown
	var/began = world.time
	hiding.act()
	TEST_ASSERT(world.time >= began + 8 SECONDS, "The lock holds a thief up")
	TEST_ASSERT(!case.is_locked(), "but not for ever")
	TEST_ASSERT_EQUAL(K.load, crown, "and it takes what it came for")
	TEST_ASSERT(!case.on_show(), "out of the case")
	K.drop_load()
	qdel(K)

	var/datum/stockpile/museum = fort.add_stockpile("Test Museum", FORTRESS_MUSEUM, base.x, base.y, base.z, 4, 4)
	TEST_ASSERT(!fort.museum_worth_a_visit(), "Nobody comes to see an empty case")
	crown.forceMove(case)
	TEST_ASSERT_EQUAL(fort.museum_worth_a_visit(), museum, "An artifact draws visitors")
	fort.home = list("name" = "Test Home")
	fort.home_relations = 50
	var/mob/living/carbon/human/guest = fort.visitor_arrive(list("civ" = "Test Home", "race" = "dwarf"), museum, "sightseer")
	made += guest
	TEST_ASSERT(museum.contains(get_turf(guest), storey_of(guest)), "A sightseer comes to the museum")
	TEST_ASSERT(fort.visitor_perform(guest), "and looks round")
	TEST_ASSERT_EQUAL(fort.home_relations, 52, "Its people think better of the fortress for it")
	fort.visitor_perform(guest)
	TEST_ASSERT_EQUAL(fort.home_relations, 52, "once a visit")
	for(var/i in 1 to 40)
		TEST_ASSERT(!fort.visitor_asks_to_stay(guest), "A sightseer goes home again")
	sleep(3 SECONDS)
	TEST_ASSERT(within_reach(guest, case), "It walked up to the case")
	fort.visitors -= guest
