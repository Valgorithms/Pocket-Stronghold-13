/// The Fortress window: it shows one page at a time with what that page needs, the Plan page
/// marks out work where the player drew it and nowhere else, and nobody without the right to
/// gets anything done through it, whatever their window sends.
/datum/unit_test/fortress_window
	var/mob/old_usr
	var/turf/old_rock
	var/old_rock_type

/datum/unit_test/fortress_window/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/old_piles = fort.stockpiles
	var/list/old_orders = fort.orders
	var/list/old_burrows = fort.burrows
	old_usr = usr
	fort.stockpiles = list()
	fort.orders = list()
	fort.burrows = list()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/leader = dwarf_called("Urist Window", "window-leader", base)
	var/mob/living/carbon/human/guest = dwarf_called("Bomrek Window", "window-guest", locate(base.x + 1, base.y, base.z))
	fort.set_position(FORTRESS_POSITION_MAYOR, leader, TRUE)
	run_pages(fort, leader)
	run_plan(fort, leader, guest, base)
	run_stocks(fort, leader, guest)
	run_orders(fort, leader, guest)
	run_people(fort, leader, guest)
	fort.set_position(FORTRESS_POSITION_MAYOR, null)
	for(var/datum/stockpile/S as anything in fort.stockpiles.Copy())
		fort.remove_stockpile(S)
	fort.stockpiles = old_piles
	fort.orders = old_orders
	fort.burrows = old_burrows

/datum/unit_test/fortress_window/Destroy()
	usr = old_usr
	if(old_rock)
		old_rock.ChangeTurf(old_rock_type)
	return ..()

/datum/unit_test/fortress_window/proc/dwarf_called(name, key, turf/T)
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, T)
	dwarf.set_species(/datum/species/dwarf)
	dwarf.real_name = name
	dwarf.name = name
	dwarf.fortress_owner = key
	GLOB.dwarf_list |= dwarf
	return dwarf

/// Clicks action in user's window, as their client would.
/datum/unit_test/fortress_window/proc/click(mob/living/carbon/human/user, page, action, list/params = list())
	if(!user.fortress_window)
		user.fortress_window = new
	user.fortress_window.show_page(user, page)
	var/datum/tgui/ui = new(user, user.fortress_window, "_Fortress")
	ui.process_status()
	usr = user
	. = user.fortress_window.ui_act(action, params, ui, user.fortress_window.ui_state(user))
	usr = old_usr
	qdel(ui)

/datum/unit_test/fortress_window/proc/run_pages(datum/fortress_state/fort, mob/living/carbon/human/leader)
	var/static/list/ids = list("overview", "people", "nobles", "petitions", "learning", "chronicle", "home", "orders", "plan", "stocks", "labour", "animals", "squads", "burrows", "justice")
	TEST_ASSERT_EQUAL(length(fortress_pages()), length(ids), "every page of the menu has its page datum, and the other way round")
	for(var/id in ids)
		TEST_ASSERT(click(leader, "overview", "hub_page", list("page" = id)), "[id] can be opened")
		var/list/static_data = leader.fortress_window.ui_static_data(leader)
		var/list/data = leader.fortress_window.ui_data(leader)
		TEST_ASSERT_EQUAL(data["hub"]["page"], id, "the window says it shows [id]")
		TEST_ASSERT(islist(json_decode(json_encode(data + static_data))), "[id] can be sent to a window")
	TEST_ASSERT(!click(leader, "overview", "hub_page", list("page" = "no such page")), "a page that does not exist is refused")
	TEST_ASSERT(!click(leader, "overview", "hub_page", list("page" = 3)), "and so is a number")
	TEST_ASSERT_EQUAL(leader.fortress_window.page, "overview", "the window stays where it was")
	TEST_ASSERT(!click(leader, "stocks", "plan_box", list("tool" = "burrow")), "a page does nothing that belongs to another")

/// A box as the Plan page sends it.
/datum/unit_test/fortress_window/proc/box(tool, turf/start, turf/end, list/more)
	return list("tool" = tool, "x1" = start.x, "y1" = start.y, "x2" = end.x, "y2" = end.y, "z" = start.z, "storey" = 0) + more

/datum/unit_test/fortress_window/proc/run_plan(datum/fortress_state/fort, mob/living/carbon/human/leader, mob/living/carbon/human/guest, turf/base)
	old_rock = locate(base.x + 2, base.y, base.z)
	old_rock_type = old_rock.type
	var/turf/rock = old_rock.ChangeTurf(/turf/closed/mineral/stone)
	var/turf/corner = locate(base.x + 2, base.y + 1, base.z)

	TEST_ASSERT(!click(guest, "plan", "plan_box", box("dig", base, corner)), "a dwarf who does not lead marks nothing")
	TEST_ASSERT(!length(fort.designations), "and nothing is marked")
	TEST_ASSERT(click(leader, "plan", "plan_box", box("dig", corner, base)), "the leader draws a box from corner to corner")
	TEST_ASSERT_EQUAL(length(fort.designations), 1, "only the rock in the box is marked")
	TEST_ASSERT_EQUAL(fort.designations[designation_key(rock, 0)], "dig", "for digging")

	var/list/plan = leader.fortress_window.ui_data(leader)["plan"]
	TEST_ASSERT_EQUAL(length(plan["tiles"]), plan["height"], "the map has a line for every row")
	var/row = plan["tiles"][plan["height"] - (rock.y - plan["y"])]
	TEST_ASSERT_EQUAL(length(row), plan["width"], "with a letter for every tile")
	TEST_ASSERT_EQUAL(copytext(row, rock.x - plan["x"] + 1, rock.x - plan["x"] + 2), "#", "the rock is where it stands")
	TEST_ASSERT(findtext(json_encode(plan["marks"]), "\[[rock.x],[rock.y],\"dig\"]"), "and its mark is on it")

	TEST_ASSERT(click(leader, "plan", "plan_box", box("clear", base, corner)), "marks can be taken off")
	TEST_ASSERT(!length(fort.designations), "and they are gone")

	var/turf/far = locate(min(base.x + 60, world.maxx), base.y, base.z)
	if(far.x > base.x + 40)
		TEST_ASSERT(!click(leader, "plan", "plan_box", box("dig", far, far)), "nothing is marked off the map")
	var/list/words = box("dig", base, corner)
	words["x1"] = "1"
	TEST_ASSERT(!click(leader, "plan", "plan_box", words), "a corner has to be a number")
	var/list/elsewhere = box("dig", base, corner)
	elsewhere["storey"] = 1
	click(leader, "plan", "plan_box", elsewhere)
	TEST_ASSERT(!length(fort.designations), "a box drawn on another storey marks nothing")

	TEST_ASSERT(click(leader, "plan", "plan_box", box("burrow", base, corner, list("name" = "<b>Keep</b>", "color" = "url(x)"))), "a burrow is marked out")
	TEST_ASSERT_EQUAL(length(fort.burrows), 1, "it is there")
	var/datum/burrow/keep = fort.burrows[fort.burrows[1]]
	TEST_ASSERT(!findtext(keep.name, "<"), "its name holds no markup")
	TEST_ASSERT(!findtext(keep.color, "url"), "and its colour is a colour")
	fort.delete_burrow(leader, keep.id)

/datum/unit_test/fortress_window/proc/run_stocks(datum/fortress_state/fort, mob/living/carbon/human/leader, mob/living/carbon/human/guest)
	var/turf/base = run_loc_floor_bottom_left
	TEST_ASSERT(click(leader, "plan", "plan_box", box("zone", base, base, list("kind" = "food", "name" = ""))), "a stockpile is marked out")
	TEST_ASSERT(fort.stockpile_named("Food"), "without a name it gets the name of its kind")
	var/turf/beside = locate(base.x + 1, base.y, base.z)
	click(leader, "plan", "plan_box", box("zone", beside, beside, list("kind" = FORTRESS_BEDROOM, "name" = "Quarters")))
	var/datum/stockpile/room = fort.stockpile_named("Quarters")
	TEST_ASSERT(room && room.kind == FORTRESS_BEDROOM, "and so is a bedroom")
	var/list/to_guest = list("id" = REF(room), "key" = fortress_member_key(guest))
	TEST_ASSERT(!click(guest, "stocks", "assign_room", to_guest), "nobody takes a room for themselves")
	TEST_ASSERT(click(leader, "stocks", "assign_room", to_guest), "the leader gives it away")
	TEST_ASSERT(room.belongs_to(guest), "and it is theirs")
	TEST_ASSERT(!click(leader, "stocks", "remove_zone", list("id" = REF(guest))), "only a stockpile or a room can be removed")
	TEST_ASSERT(!click(guest, "stocks", "remove_zone", list("id" = REF(room))), "and not by just anyone")
	TEST_ASSERT(click(leader, "stocks", "remove_zone", list("id" = REF(room))), "the leader removes the room")
	TEST_ASSERT(!fort.stockpile_named("Quarters"), "it is gone")

/datum/unit_test/fortress_window/proc/run_orders(datum/fortress_state/fort, mob/living/carbon/human/leader, mob/living/carbon/human/guest)
	var/list/choices = fort.workshop_order_choices()
	TEST_ASSERT(length(choices), "the workshops can make something")
	var/item = choices[1]
	TEST_ASSERT(!click(guest, "orders", "make", list("item" = item, "amount" = 2)), "a dwarf who does not lead orders nothing")
	TEST_ASSERT(!click(leader, "orders", "make", list("item" = "a second sun", "amount" = 2)), "what no workshop makes can't be ordered")
	TEST_ASSERT(click(leader, "orders", "make", list("item" = item, "amount" = 1000)), "the leader orders [item]")
	TEST_ASSERT_EQUAL(length(fort.orders), 1, "one order is posted")
	var/datum/job_order/order = fort.orders[fort.orders[1]]
	TEST_ASSERT(order.amount <= WORKSHOP_ORDER_MAX_AMOUNT, "for no more than a workshop takes on")

/datum/unit_test/fortress_window/proc/run_people(datum/fortress_state/fort, mob/living/carbon/human/leader, mob/living/carbon/human/guest)
	var/list/people = fort.people_ui_data(leader)
	var/list/entry
	for(var/list/person as anything in people)
		if(person["key"] == fortress_member_key(guest))
			entry = person
	TEST_ASSERT(entry, "the People page has every dwarf")
	TEST_ASSERT(entry["can_talk"], "a dwarf beside you can be talked to")
	TEST_ASSERT(!entry["can_propose"], "but not every one of them married")
	TEST_ASSERT(!click(leader, "people", "propose", list("key" = fortress_member_key(guest))), "whatever the window says")
	TEST_ASSERT(click(leader, "people", "talk", list("key" = fortress_member_key(guest))), "talking works from the window")
	TEST_ASSERT(fort.bond_between(leader.real_name, guest.real_name) > 0, "and brings them closer")
	guest.forceMove(locate(leader.x + 4, leader.y, leader.z))
	TEST_ASSERT(!click(leader, "people", "talk", list("key" = fortress_member_key(guest))), "but only beside them")
