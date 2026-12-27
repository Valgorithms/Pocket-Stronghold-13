/// The smaller windows of the world: what they show, and that they take only what the game allows.
/datum/unit_test/window_data

/datum/unit_test/window_data/Run()
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	dwarf.set_species(/datum/species/dwarf)
	usr = dwarf // whoever clicks in a window
	depot(dwarf)
	altar(dwarf)
	board(dwarf)
	book(dwarf)
	gestures(dwarf)
	skills(dwarf)
	stall(dwarf)
	votes(dwarf)

/// Equal goods share one line, their pictures go out once, and a line offers as many as asked.
/datum/unit_test/window_data/proc/depot(mob/living/carbon/human/dwarf)
	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/middle = get_step(run_loc_floor_bottom_left, NORTHEAST)
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, middle)
	var/datum/caravan/caravan = fort.caravan_arrive(list("copper" = 2))
	TEST_ASSERT(caravan, "a caravan comes to the depot")
	for(var/i in 1 to 3)
		allocate(/obj/item/ingot, middle)
	var/obj/item/ingot/fine = allocate(/obj/item/ingot, middle)
	fine.grade = 6

	var/list/data = depot.ui_data(dwarf)
	TEST_ASSERT_EQUAL(length(data["ours"]), 2, "three plain ingots and a fine one are two lines")
	var/list/plain
	for(var/list/line as anything in data["ours"])
		if(line["have"] == 3)
			plain = line
	TEST_ASSERT(plain, "the plain ingots are counted")
	TEST_ASSERT(length(depot.ui_static_data(dwarf)["pictures"][plain["picture"]]) > 60, "their picture is there")
	TEST_ASSERT(length(depot.ui_static_data(dwarf)["pictures"][data["theirs"][1]["picture"]]) > 60, "and that of the caravan's copper")

	var/datum/tgui/ui = new(dwarf, depot, "_TradeDepot")
	depot.ui_act("offer_goods", list("id" = plain["id"], "count" = 2), ui)
	TEST_ASSERT_EQUAL(length(caravan.offered), 2, "two of them are offered")
	TEST_ASSERT(!caravan.offered[REF(fine)], "the fine one is not")
	depot.ui_act("offer_goods", list("id" = plain["id"], "count" = 1), ui)
	TEST_ASSERT_EQUAL(length(caravan.offered), 1, "one is taken back")
	depot.ui_act("offer_goods", list("id" = "nothing", "count" = 5), ui)
	depot.ui_act("offer_goods", list("id" = plain["id"], "count" = "many"), ui)
	TEST_ASSERT_EQUAL(length(caravan.offered), 1, "nonsense offers nothing")
	depot.ui_act("offer_goods", list("id" = plain["id"], "count" = 0), ui)
	TEST_ASSERT(!length(caravan.offered), "all are taken back")
	qdel(ui)
	QDEL_NULL(fort.caravan)
	qdel(depot)

/datum/unit_test/window_data/proc/altar(mob/living/carbon/human/dwarf)
	var/obj/structure/dwarf_altar/altar = allocate(/obj/structure/dwarf_altar, get_step(run_loc_floor_bottom_left, EAST))
	var/list/data = altar.ui_static_data(dwarf)
	TEST_ASSERT_EQUAL(length(data["rituals"]), length(altar.available_rituals), "every ritual is shown")
	for(var/list/rite as anything in data["rituals"])
		TEST_ASSERT(length(rite["desc"]) && istext(rite["path"]), "[rite["name"]] says what it does")
	for(var/list/gift as anything in data["offerings"])
		TEST_ASSERT(gift["favor"] > 0 && length(gift["picture"]) > 60, "[gift["name"]] has its worth and a picture")
	var/datum/tgui/ui = new(dwarf, altar, "_DwarfAltar")
	altar.ui_act("perform_rite", list("path" = "/datum/ritual/summon_seeds"), ui)
	TEST_ASSERT(!altar.busy, "no ritual without favor")
	altar.resources = 1000
	altar.ui_act("perform_rite", list("path" = "/obj/item/pickaxe"), ui)
	TEST_ASSERT(!altar.busy && altar.resources == 1000, "only a ritual can be held")
	qdel(ui)

/datum/unit_test/window_data/proc/board(mob/living/carbon/human/dwarf)
	var/obj/structure/sign/sign = allocate(/obj/structure/sign, run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(length(sign.ui_static_data(dwarf)["decals"]), length(sign.sign_decals) - 1, "every picture but none is shown")
	TEST_ASSERT(!sign.carve(dwarf, "Beer", "mug", "none", "#ffffff"), "nobody carves without a chisel")
	TEST_ASSERT_EQUAL(sign.sign_text, "", "the sign stays empty")
	var/obj/item/chisel/chisel = allocate(/obj/item/chisel, run_loc_floor_bottom_left)
	dwarf.put_in_active_hand(chisel)
	TEST_ASSERT(sign.carve(dwarf, "Beer", "mug", "dragon", "red"), "with a chisel it is carved")
	TEST_ASSERT_EQUAL(sign.sign_text, "Beer", "the words are on it")
	TEST_ASSERT(sign.add_decal_1 == "mug" && sign.add_decal_2 == "none", "only pictures it knows are on it")
	TEST_ASSERT_EQUAL(sign.text_color, initial(sign.text_color), "only a real colour is taken")
	qdel(chisel)

/datum/unit_test/window_data/proc/book(mob/living/carbon/human/dwarf)
	var/obj/item/damaz/book = allocate(/obj/item/damaz, dwarf)
	var/old_king = GLOB.king
	var/entries = length(GLOB.damaz_entries)
	var/datum/tgui/ui = new(dwarf, book, "_Damaz")
	GLOB.king = null
	book.ui_act("add_entry", list("text" = "They drank my beer."), ui)
	TEST_ASSERT_EQUAL(length(GLOB.damaz_entries), entries, "only the king writes")
	GLOB.king = dwarf
	book.ui_act("add_entry", list("text" = "  "), ui)
	book.ui_act("add_entry", list("text" = list("a")), ui)
	TEST_ASSERT_EQUAL(length(GLOB.damaz_entries), entries, "an empty grudge is none")
	book.ui_act("add_entry", list("text" = "They drank <b>my</b> beer."), ui)
	TEST_ASSERT_EQUAL(length(GLOB.damaz_entries), entries + 1, "the king's grudge is written down")
	TEST_ASSERT(!findtext(GLOB.damaz_entries[entries + 1]["content"], "<"), "without tags")
	book.ui_act("remove_entry", list("entry" = entries), ui)
	TEST_ASSERT_EQUAL(length(GLOB.damaz_entries), entries + 1, "nobody but an admin strikes it out")
	GLOB.damaz_entries.Cut(entries + 1)
	GLOB.king = old_king
	qdel(ui)

/datum/unit_test/window_data/proc/gestures(mob/living/carbon/human/dwarf)
	var/atom/movable/screen/emote_button/button = new
	var/list/seen = list()
	for(var/list/gesture as anything in button.ui_data(dwarf)["emotes"])
		TEST_ASSERT(!seen[gesture["name"]], "two gestures are called [gesture["name"]]")
		TEST_ASSERT(!findtext(gesture["name"], "_"), "[gesture["name"]] is a plain name")
		seen[gesture["name"]] = TRUE
	TEST_ASSERT(seen["Wave"] && seen["Sit back"], "waving and sitting are among them")
	qdel(button)

/datum/unit_test/window_data/proc/skills(mob/living/carbon/human/dwarf)
	var/datum/skill_panel/panel = new(dwarf, dwarf)
	var/datum/tgui/ui = new(dwarf, panel, "_SkillPanel")
	ui.status = UI_INTERACTIVE
	var/all = length(subtypesof(/datum/skill))
	var/list/data = panel.ui_data(dwarf)
	TEST_ASSERT_EQUAL(length(data["skills"]) + length(data["unknown"]), all, "every skill is known or can be taught")
	panel.ui_act("add_skill", list("skill" = "/datum/skill/mining"), ui, GLOB.always_state)
	panel.ui_act("set_lvl", list("skill" = "/datum/skill/mining", "number" = 4), ui, GLOB.always_state)
	TEST_ASSERT_EQUAL(dwarf.get_skill_level(/datum/skill/mining), 4, "a level is set")
	panel.ui_act("set_lvl", list("skill" = "/datum/skill/mining", "number" = 400), ui, GLOB.always_state)
	TEST_ASSERT_EQUAL(dwarf.get_skill_level(/datum/skill/mining), 4, "but none that doesn't exist")
	qdel(ui)
	qdel(panel)

/datum/unit_test/window_data/proc/stall(mob/living/carbon/human/dwarf)
	var/mob/living/carbon/human/seller = allocate(/mob/living/carbon/human, get_step(run_loc_floor_bottom_left, EAST))
	seller.adventure_role = list("role" = "outfitter")
	var/datum/adventure_talk/talk = new(dwarf, seller)
	var/list/goods = talk.ui_static_data(dwarf)["goods"]
	TEST_ASSERT(length(goods), "an outfitter has something to sell")
	for(var/list/good as anything in goods)
		TEST_ASSERT(good["category"] in talk.sells(), "[good["name"]] is something they sell")
		TEST_ASSERT(length(good["picture"]) > 60, "[good["name"]] has a picture")
	seller.adventure_role = list("role" = "guard")
	TEST_ASSERT(!length(talk.ui_static_data(dwarf)["goods"]), "a guard sells nothing")
	seller.adventure_role = null
	qdel(talk)

/datum/unit_test/window_data/proc/votes(mob/living/carbon/human/dwarf)
	TEST_ASSERT(!SSvote.mode, "no vote runs yet")
	TEST_ASSERT(!SSvote.initiate_vote("custom", "somebody", "More beer?", list("Yes")), "one answer is no choice")
	TEST_ASSERT(!SSvote.initiate_vote("custom", "somebody", list(), "Yes"), "a vote has a question and a list of answers")
	var/started = SSvote.started_time
	SSvote.started_time = 0
	TEST_ASSERT(SSvote.initiate_vote("custom", "somebody", "More <b>beer</b>?", list("yes", "yes", " ", "no")), "a question with two answers is a vote")
	TEST_ASSERT_EQUAL(length(SSvote.choices), 2, "equal and empty answers are left out")
	TEST_ASSERT(!findtext(SSvote.question, "<"), "the question has no tags")
	SSvote.reset()
	SSvote.started_time = started

/// A question with pictures: the window knows only the numbers of the answers, and takes no number that isn't there.
/datum/unit_test/pick_window/Run()
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human)
	usr = dwarf
	var/datum/pick_window/window = new("Cords", "Which one?", list(
		pick_line(dwarf, "the door", "2 north.", thing_picture(/obj/item/chisel)),
		pick_line("second", "the gate", icon = "link")))
	var/datum/tgui/ui = new(dwarf, window, "_Pick")
	ui.status = UI_INTERACTIVE
	var/list/shown = window.ui_static_data(dwarf)["lines"]
	TEST_ASSERT_EQUAL(length(shown), 2, "both answers are shown")
	TEST_ASSERT(shown[1]["picture"] && !("answer" in shown[1]), "a picture is sent, and what the answer stands for is not")
	for(var/wrong in list(0, 3, 1.5, "x", null))
		TEST_ASSERT(!window.ui_act("pick", list("number" = wrong), ui) && !window.done, "[wrong] is no answer")
	TEST_ASSERT(window.ui_act("pick", list("number" = 1), ui), "the first answer can be picked")
	TEST_ASSERT(window.done && window.answer == dwarf, "and is what comes back")
	TEST_ASSERT(!window.ui_act("pick", list("number" = 2), ui), "one answer is enough")
	qdel(window)
	TEST_ASSERT(isnull(pick_one(dwarf, "Cords", "Which one?", list(pick_line(1, "one")))), "somebody nobody plays is not asked")

/// The election on the Nobles page.
/datum/unit_test/nobles_page_vote/Run()
	var/datum/fortress_state/before = GLOB.fortress
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort
	var/list/list_before = GLOB.dwarf_list
	var/mob/living/carbon/human/alice = allocate(/mob/living/carbon/human)
	var/mob/living/carbon/human/bob = allocate(/mob/living/carbon/human)
	GLOB.dwarf_list = list(alice, bob)
	usr = alice
	var/datum/fortress_overview_panel/panel = GLOB.fortress_overview_panel
	var/datum/tgui/ui = new(alice, panel, "_Fortress")
	ui.status = UI_INTERACTIVE
	TEST_ASSERT(isnull(panel.ui_data(alice)["election"]), "no election runs yet")
	fort.start_election()
	var/list/shown = panel.ui_data(alice)["election"]
	TEST_ASSERT_EQUAL(length(shown["candidates"]), 2, "every dwarf stands")
	TEST_ASSERT(!panel.ui_act("vote", list("key" = "nobody"), ui), "a vote needs a candidate")
	TEST_ASSERT(panel.ui_act("vote", list("key" = fortress_member_key(bob)), ui), "a vote counts")
	TEST_ASSERT_EQUAL(panel.ui_data(alice)["election"]["mine"], fortress_member_key(bob), "and is shown as yours")
	GLOB.dwarf_list = list_before
	GLOB.fortress = before
	qdel(fort)

/// The notes: what is written comes back as it was, and only the note that the window showed is crossed out.
/datum/unit_test/notes_window/Run()
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human)
	dwarf.mind_initialize()
	usr = dwarf
	var/datum/mind/mind = dwarf.mind
	mind.wipe_memory()
	mind.store_memory("Your favorite drink is <b>ale</b>.")
	var/datum/notes_window/window = new(mind)
	var/datum/tgui/ui = new(dwarf, window, "_Notes")
	ui.status = UI_INTERACTIVE
	var/note = "Gold & <i>gems</i>\nbehind the stairs"
	TEST_ASSERT(window.ui_act("add", list("text" = "  [note] "), ui), "a note can be written")
	for(var/wrong in list("", "  ", 5, null))
		dwarf.memory_throttle_time = 0
		TEST_ASSERT(!window.ui_act("add", list("text" = wrong), ui), "[isnull(wrong) ? "null" : "'[wrong]'"] is no note")
	TEST_ASSERT(!findtext(mind.memory, "<i>"), "tags in a note are kept as text")
	var/list/shown = window.ui_data(dwarf)["notes"]
	TEST_ASSERT_EQUAL(length(shown), 2, "both notes are shown")
	TEST_ASSERT_EQUAL(shown[1], "Your favorite drink is ale.", "a told note is shown without its tags")
	TEST_ASSERT_EQUAL(shown[2], note, "a written note is shown as it was written")
	TEST_ASSERT(!window.ui_act("forget", list("number" = 1, "text" = note), ui), "a note that has moved is not crossed out")
	TEST_ASSERT(window.ui_act("forget", list("number" = 1, "text" = shown[1]), ui), "a note can be crossed out")
	TEST_ASSERT_EQUAL(mind.notes().Join("|"), note, "and the other one stays")
	TEST_ASSERT_EQUAL(window.ui_status(allocate(/mob/living/carbon/human), GLOB.always_state), UI_CLOSE, "nobody reads somebody else's notes")
	qdel(ui)
	qdel(window)
	usr = null
