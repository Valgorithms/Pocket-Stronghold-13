/// Open windows are known to the one who has them open, so that they can be closed, updated and moved to another body.
/datum/unit_test/tgui_user_uis

/datum/unit_test/tgui_user_uis/Run()
	var/mob/living/carbon/human/user = allocate(/mob/living/carbon/human)
	var/mob/living/carbon/human/other = allocate(/mob/living/carbon/human)
	var/obj/item/thing = allocate(/obj/item)
	var/datum/tgui/ui = new(user, thing, "UnitTest")
	allocated += ui
	SStgui.on_open(ui)
	TEST_ASSERT(ui in user.tgui_open_uis, "an open window is on its user's list")
	SStgui.on_transfer(user, other)
	TEST_ASSERT(ui.user == other && (ui in other.tgui_open_uis) && !length(user.tgui_open_uis), "it moves to another body")
	SStgui.on_close(ui)
	TEST_ASSERT(!length(other.tgui_open_uis) && !length(thing.open_uis), "a closed window is on no list")
	SStgui.on_open(ui)
	TEST_ASSERT_EQUAL(SStgui.close_user_uis(other), 1, "all windows of a user close together")
	TEST_ASSERT(ui.closing, "and this one was among them")
	other.tgui_open_uis -= ui // it never had a window on a screen, which is what takes it off the lists
	SStgui.all_uis -= ui
