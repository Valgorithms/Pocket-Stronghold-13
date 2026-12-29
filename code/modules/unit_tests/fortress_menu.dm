/// The Fortress Menu in the lobby: every page can be opened and sent to a window, a party
/// packs its wagon and sets out from it, and nobody gets more done through it than their
/// place in a fortress allows, whatever their window sends.
/datum/unit_test/fortress_menu
	var/root = "data/test_fortress_menu/"
	var/mob/old_usr
	var/old_role
	var/datum/fortress_store/old_store
	var/datum/fortress_world/old_world
	var/datum/fortress_world/made

/datum/unit_test/fortress_menu/Run()
	old_usr = usr
	old_role = CONFIG_GET(string/fortress_role)
	old_store = GLOB.fortress_store
	old_world = GLOB.fortress_world
	fdel(root)
	CONFIG_SET(string/fortress_role, "lobby")
	var/datum/fortress_store/store = new
	store.root = root
	store.load()
	GLOB.fortress_store = store
	made = small_world()
	TEST_ASSERT(made, "a small world is made")
	GLOB.fortress_world = made
	var/mob/dead/new_player/discord/leader = player("d:111111111111111111")
	var/mob/dead/new_player/discord/guest = player("d:222222222222222222")
	run_pages(leader)
	run_wagon(store, leader)
	run_rights(store, leader, guest)
	run_adventure(store, guest)
	run_quick_start(store, player("d:333333333333333333"))

/datum/unit_test/fortress_menu/Destroy()
	usr = old_usr
	CONFIG_SET(string/fortress_role, old_role)
	GLOB.fortress_store = old_store
	GLOB.fortress_world = old_world
	QDEL_NULL(made)
	fdel(root)
	return ..()

/datum/unit_test/fortress_menu/proc/small_world()
	var/datum/world_params/params = new
	params.set_size(33)
	for(var/seed in 4242 to 4249)
		var/datum/fortress_world/candidate = new
		if(!candidate.generate(params, seed))
			return candidate
		qdel(candidate)

/datum/unit_test/fortress_menu/proc/player(key)
	var/mob/dead/new_player/discord/player = allocate(/mob/dead/new_player/discord)
	player.discord_id = copytext(key, 3)
	player.fortress_menu = new(player)
	return player

/// Clicks action in user's menu, as their client would.
/datum/unit_test/fortress_menu/proc/click(mob/dead/new_player/user, page, action, list/params = list())
	user.fortress_menu.show_page(user, page)
	var/datum/tgui/ui = new(user, user.fortress_menu, "_FortressMenu")
	ui.process_status()
	usr = user
	. = user.fortress_menu.ui_act(action, params, ui, user.fortress_menu.ui_state(user))
	usr = old_usr
	qdel(ui)

/// Everything the menu sends for the page it shows.
/datum/unit_test/fortress_menu/proc/sent(mob/dead/new_player/user)
	return json_decode(json_encode(user.fortress_menu.ui_static_data(user) + user.fortress_menu.ui_data(user)))

/datum/unit_test/fortress_menu/proc/run_pages(mob/dead/new_player/leader)
	for(var/id in list("start", "fortresses", "world", "adventure"))
		TEST_ASSERT(click(leader, "start", "hub_page", list("page" = id)), "[id] can be opened")
		var/list/data = sent(leader)
		TEST_ASSERT(islist(data), "[id] can be sent to a window")
		TEST_ASSERT_EQUAL(data["hub"]["page"], id, "the menu says it shows [id]")
	for(var/id in list("embark", "hosting", "no such page", 3))
		TEST_ASSERT(!click(leader, "start", "hub_page", list("page" = id)), "[id] is not open to a player without a wagon or the host's rights")
	TEST_ASSERT(!click(leader, "hosting", "limit", list("value" = 9)), "nor can they change what the server runs")
	TEST_ASSERT_EQUAL(GLOB.fortress_store.max_running, 1, "which stays as it was")

/// A site is picked, the wagon packed and the fortress founded.
/datum/unit_test/fortress_menu/proc/run_wagon(datum/fortress_store/store, mob/dead/new_player/leader)
	var/datum/fortress_menu/menu = leader.fortress_menu
	menu.show_page(leader, "world")
	sent(leader)
	UNTIL(menu.map.selected_x)
	TEST_ASSERT(!made.embark_refusal(menu.map.selected_x, menu.map.selected_y), "the map opens on a place where a fortress can stand")
	TEST_ASSERT(click(leader, "world", "find", list("wants" = list("river", "nonsense", 7))), "a site is looked for")
	var/list/data = sent(leader)
	if(!length(data["found"]))
		click(leader, "world", "find", list("wants" = list()))
		data = sent(leader)
	TEST_ASSERT(length(data["found"]), "and found")
	TEST_ASSERT(istext(data["found"][1]["text"]), "with a few words on what is there")
	TEST_ASSERT(!("nonsense" in data["wants"]) && !(7 in data["wants"]), "only what the page offers is looked for")
	TEST_ASSERT(!click(leader, "world", "select", list("x" = 4000, "y" = -2)), "a place off the map can't be picked")
	TEST_ASSERT(!isnull(data["selected"]), "the first site found is picked")

	click(leader, "world", "pack", list("name" = "<b>bad</b>", "public" = TRUE))
	TEST_ASSERT(!menu.prep, "a wagon needs a proper name")
	click(leader, "world", "pack", list("name" = "Menuhold", "public" = FALSE))
	TEST_ASSERT(menu.prep, "the wagon is packed")
	TEST_ASSERT(menu.prep.open_to_all, "it is public while the host allows no private ones")
	TEST_ASSERT_EQUAL(menu.page, "embark", "and the menu shows it")
	data = sent(leader)
	TEST_ASSERT_EQUAL(data["hub"]["packing"], "Menuhold", "its page is in the menu")
	TEST_ASSERT_EQUAL(length(data["dwarves"]), 7, "seven dwarves set out")

	var/datum/embark_plan/plan = menu.prep.plan
	for(var/bad in list(0, 8, 1.5, "x", null))
		TEST_ASSERT(!click(leader, "embark", "rename", list("dwarf" = bad, "name" = "Urist")), "there is no dwarf number [bad]")
	click(leader, "embark", "rename", list("dwarf" = 3, "name" = "Urist Menu"))
	TEST_ASSERT_EQUAL(plan.dwarves[3]["name"], "Urist Menu", "the third dwarf is named")
	TEST_ASSERT(!click(leader, "embark", "profession", list("dwarf" = 3, "profession" = "King")), "there is no such profession")
	TEST_ASSERT(!click(leader, "embark", "supply", list("id" = 1, "count" = 5)), "a supply is asked for by its id")
	var/supply = embark_supplies()[1]
	click(leader, "embark", "supply", list("id" = supply, "count" = 1000000))
	TEST_ASSERT(plan.points_left() >= 0, "the wagon can't hold more than its points")
	click(leader, "embark", "supply", list("id" = supply, "count" = -5))
	TEST_ASSERT(!plan.supplies[supply], "nor less than nothing")
	for(var/skill in embark_skills())
		click(leader, "embark", "skill", list("dwarf" = 1, "skill" = skill, "level" = 99))
	TEST_ASSERT(plan.points_left() >= 0, "nor can its dwarves know more than the points pay for")

	click(leader, "embark", "embark")
	var/datum/fortress_record/record
	for(var/id in store.records)
		record = store.records[id]
	TEST_ASSERT_EQUAL(record?.name, "Menuhold", "the fortress is founded")
	TEST_ASSERT(leader.account_key() in record.waiting, "and its founder waits for it")
	TEST_ASSERT(!menu.prep, "the wagon has left")
	data = sent(leader)
	TEST_ASSERT_EQUAL(data["hub"]["waiting"][1]["name"], "Menuhold", "the menu says what is waited for")
	TEST_ASSERT_EQUAL(data["fortresses"][1]["action"], "waiting", "and so does the fortress's line")
	click(leader, "start", "stop_waiting", list("id" = record.id))
	TEST_ASSERT(!length(record.waiting), "waiting can be given up")

/// One press founds a fortress with the balanced wagon.
/datum/unit_test/fortress_menu/proc/run_quick_start(datum/fortress_store/store, mob/dead/new_player/newcomer)
	var/me = newcomer.account_key()
	TEST_ASSERT(click(newcomer, "start", "quick_start"), "a newcomer starts at once")
	var/list/owned = store.owned_by(me)
	TEST_ASSERT_EQUAL(length(owned), 1, "which founds one fortress")
	var/datum/fortress_record/record = owned[1]
	TEST_ASSERT(me in record.waiting, "its founder waits for it")
	TEST_ASSERT_EQUAL(length(record.embark["dwarves"]), 7, "seven dwarves are on the way")
	TEST_ASSERT(record.embark["supplies"]["builder_hammer"], "with a packed wagon")
	TEST_ASSERT(record.is_public(), "and anybody may join")
	var/i = made.tile(record.tile[1], record.tile[2])
	TEST_ASSERT(made.evil[i] < EVIL_LAND, "it isn't on evil land")
	var/list/data = sent(newcomer)
	TEST_ASSERT_EQUAL(length(data["hub"]["waiting"]), 1, "the menu says what they wait for")
	TEST_ASSERT(isnull(data["hub"]["note"]), "and says it once")

/// What the leader, a guest and nobody may do with a fortress.
/datum/unit_test/fortress_menu/proc/run_rights(datum/fortress_store/store, mob/dead/new_player/leader, mob/dead/new_player/guest)
	var/datum/fortress_record/record = store.owned_by(leader.account_key())[1]
	var/me = leader.account_key()
	var/other = guest.account_key()
	TEST_ASSERT(click(guest, "start", "open", list("id" = record.id)), "anybody can read about a fortress")
	var/list/data = sent(guest)
	TEST_ASSERT_EQUAL(data["fortress"]["name"], "Menuhold", "its page opens")
	TEST_ASSERT(isnull(data["fortress"]["roster"]), "without its list of players")
	for(var/action in list("leader_only", "ai_work", "public", "ban", "lead", "remove", "invite", "approve"))
		TEST_ASSERT(!click(guest, "fortresses", action, list("id" = record.id, "key" = other, "value" = TRUE)), "a guest can't use [action]")
	for(var/action in list("shut_down", "update", "delete"))
		TEST_ASSERT(!click(leader, "fortresses", action, list("id" = record.id)), "nor the leader [action]")
	TEST_ASSERT(!record.deleted && record.owner == me, "nothing came of it")
	TEST_ASSERT(!click(guest, "fortresses", "go", list("id" = 1)), "a fortress is asked for by its id")

	store.set_allow_private(TRUE)
	TEST_ASSERT(click(leader, "fortresses", "public", list("id" = record.id, "value" = FALSE)), "the leader closes the fortress")
	TEST_ASSERT(click(guest, "fortresses", "ask", list("id" = record.id)), "so the guest asks to join")
	data = sent(guest)
	TEST_ASSERT_EQUAL(data["fortress"]["action"], "asked", "which their page says")
	TEST_ASSERT(!click(guest, "start", "request_answer", list("id" = record.id, "key" = other, "accept" = TRUE)), "they can't let themselves in")
	leader.fortress_menu.show_page(leader, "start")
	leader.fortress_menu.tell(leader, "Somebody asks to join Menuhold.")
	data = sent(leader)
	TEST_ASSERT_EQUAL(data["hub"]["note"]["text"], "Somebody asks to join Menuhold.", "the leader is told of it")
	TEST_ASSERT_EQUAL(data["requests"][1]["key"], other, "the leader's first page shows who asks")
	TEST_ASSERT_EQUAL(data["hub"]["badges"]["start"]["count"], 1, "and the menu counts them")
	TEST_ASSERT(click(leader, "start", "request_answer", list("id" = record.id, "key" = other, "accept" = TRUE)), "the leader lets them in")
	TEST_ASSERT(record.admits(other), "and they may join")
	data = sent(leader)
	TEST_ASSERT(isnull(data["hub"]["note"]), "and the line about it goes once it is answered")
	click(leader, "start", "open", list("id" = record.id))
	data = sent(leader)
	TEST_ASSERT(data["fortress"]["roster"]["manage"], "the leader sees the list of players and may change it")
	TEST_ASSERT(!data["fortress"]["roster"]["admin"], "but has no admin's buttons")
	click(leader, "fortresses", "leave", list("id" = record.id))
	TEST_ASSERT(record.is_member(me), "a leader can't just leave")
	store.set_allow_private(FALSE)

/// The adventurer and the start of an adventure.
/datum/unit_test/fortress_menu/proc/run_adventure(datum/fortress_store/store, mob/dead/new_player/guest)
	var/datum/adventurer_draft/draft = guest.fortress_menu.adventurer()
	click(guest, "adventure", "adventurer", list("part" = "race", "value" = "dragon"))
	TEST_ASSERT(draft.sheet["race"] != "dragon", "no dragon takes the road")
	for(var/skill in embark_skills())
		click(guest, "adventure", "adventurer", list("part" = "skill", "skill" = skill, "value" = 99))
	TEST_ASSERT(adventurer_points_left(draft.sheet) >= 0, "an adventurer knows no more than their background pays for")
	var/list/data = sent(guest)
	TEST_ASSERT(islist(data["journey"]) && isnull(data["journey"]["travelling"]), "the map is there to begin on")
	TEST_ASSERT(!click(guest, "adventure", "travel"), "nobody is on the road yet")
	TEST_ASSERT(!click(guest, "adventure", "begin", list("name" = "The Long Road")), "an adventure begins at a place")
	var/list/start
	for(var/list/site in made.sites)
		if(made.is_peaceful_settlement(site))
			start = site
			break
	if(!start)
		return
	var/i = start["tile"]
	TEST_ASSERT(click(guest, "adventure", "select", list("x" = (i - 1) % made.width + 1, "y" = round((i - 1) / made.width) + 1)), "a settlement is picked")
	click(guest, "adventure", "begin", list("name" = "The Long Road"))
	var/datum/fortress_record/adventure = store.adventure_of(guest.account_key())
	TEST_ASSERT(adventure, "it begins in a settlement")
	data = sent(guest)
	TEST_ASSERT_EQUAL(data["adventures"][1]["name"], "The Long Road", "and the page shows it")
	TEST_ASSERT(click(guest, "adventure", "end", list("id" = adventure.id)), "its leader ends it")
	TEST_ASSERT(adventure.deleted, "and it is gone")
