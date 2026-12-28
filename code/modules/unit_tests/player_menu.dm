/// The Character and Settings window: every page can be shown, a player can only set what the
/// page offers, and keys, skills and looks keep to their limits.
/datum/unit_test/player_menu/Run()
	var/mob/living/carbon/human/player = allocate(/mob/living/carbon/human)
	var/datum/preferences/prefs = new(null)
	var/datum/player_menu/window = new(prefs)

	var/list/pages = player_menu_pages()
	for(var/id in list("looks", "trade", "screen", "talk", "sound", "keys", "ghost", "admin"))
		var/datum/player_menu_page/page = pages[id]
		TEST_ASSERT(page, "there is a page [id]")
		TEST_ASSERT(json_encode(page.page_static_data(window, player)), "[id] can be sent")
		TEST_ASSERT(length(page.page_data(window, player)), "[id] has something to show")
	TEST_ASSERT(!window.may_see(player, "admin"), "the admin page is for admins")

	check_looks(window, pages["looks"], player, prefs)
	check_trade(window, pages["trade"], player, prefs)
	check_settings(window, pages["sound"], player, prefs)
	check_keys(window, pages["keys"], player, prefs)
	qdel(window)
	qdel(prefs)

/datum/unit_test/player_menu/proc/check_looks(datum/player_menu/window, datum/player_menu_page/page, mob/player, datum/preferences/prefs)
	TEST_ASSERT(length(window.show_picture()) > 100, "there is a picture of the dwarf")
	var/before = window.picture
	prefs.hair_color = "111"
	page.page_act(window, player, "hair", list("colour" = "#ffeedd"))
	TEST_ASSERT_EQUAL(prefs.hair_color, "fed", "a hair colour is kept as the save file has it")
	page.page_act(window, player, "hair", list("style" = "Afro (Large)"))
	TEST_ASSERT_EQUAL(prefs.hairstyle, "Afro (Large)", "a hairstyle can be picked")
	TEST_ASSERT(window.show_picture() != before, "and the picture follows")
	TEST_ASSERT(!page.page_act(window, player, "hair", list("style" = "Nonsense")), "a made-up hairstyle is refused")
	TEST_ASSERT(!page.page_act(window, player, "hair", list("colour" = "red; x")), "a made-up colour is refused")
	TEST_ASSERT(!page.page_act(window, player, "tone", list("id" = "#ffffff")), "a made-up skin tone is refused")
	page.page_act(window, player, "beard", list("as_hair" = TRUE))
	TEST_ASSERT_EQUAL(prefs.facial_hair_color, prefs.hair_color, "the beard can take the hair's colour")
	page.page_act(window, player, "age", list("age" = 900))
	TEST_ASSERT_EQUAL(prefs.age, AGE_MAX, "nobody is older than the oldest")
	var/old_name = prefs.real_name
	page.page_act(window, player, "name", list("name" = "7"))
	TEST_ASSERT_EQUAL(prefs.real_name, old_name, "a name that can't be is refused")
	page.page_act(window, player, "name", list("name" = "Urist Copperbeard"))
	TEST_ASSERT_EQUAL(prefs.real_name, "Urist Copperbeard", "a good name is taken")
	TEST_ASSERT(!page.page_act(window, player, "slot", list("slot" = 2)), "a player without a save file has one place")

	var/datum/asset/spritesheet_batched/dwarf_heads/heads = get_asset_datum(/datum/asset/spritesheet_batched/dwarf_heads)
	for(var/list/styles in list(GLOB.hairstyles_list, GLOB.facial_hairstyles_list))
		for(var/style_name in styles)
			TEST_ASSERT(heads.picture(styles[style_name]), "[style_name] has a picture")

/datum/unit_test/player_menu/proc/check_trade(datum/player_menu/window, datum/player_menu_page/page, mob/player, datum/preferences/prefs)
	TEST_ASSERT_EQUAL(trade_kit(/datum/outfit/dwarf/miner), "Pickaxe and shovel", "what a miner brings along")
	TEST_ASSERT(page.page_act(window, player, "trade", list("name" = "Farmer")), "a trade can be picked")
	TEST_ASSERT_EQUAL(prefs.loadout, /datum/outfit/dwarf/farmer, "and is kept")
	TEST_ASSERT(!page.page_act(window, player, "trade", list("name" = "Axedwarf")), "a new player can't start as a fighter")

	prefs.skills = list()
	prefs.skill_points = 3
	prefs.skill_points_per_skill = 2
	for(var/bad in list("/obj/item/pickaxe", "/datum/skill/melee", null))
		TEST_ASSERT(!page.page_act(window, player, "skill", list("id" = bad, "more" = TRUE)), "[bad || "nothing"] is no skill to start with")
	for(var/i in 1 to 3)
		page.page_act(window, player, "skill", list("id" = "/datum/skill/mining", "more" = TRUE))
	TEST_ASSERT_EQUAL(prefs.skills[/datum/skill/mining], 2, "a skill stops at the highest level it can start with")
	TEST_ASSERT_EQUAL(prefs.skill_points, 1, "and only what was used is paid")
	page.page_act(window, player, "skill", list("id" = "/datum/skill/mining", "more" = FALSE))
	TEST_ASSERT_EQUAL(prefs.skill_points, 2, "a point comes back")

/datum/unit_test/player_menu/proc/check_settings(datum/player_menu/window, datum/player_menu_page/page, mob/player, datum/preferences/prefs)
	var/list/settings = player_settings()
	var/list/shown = list()
	var/list/table = player_settings_table()
	for(var/page_id in table)
		for(var/group in table[page_id])
			for(var/id in table[page_id][group])
				TEST_ASSERT(settings[id], "there is a setting [id]")
				shown += id
	for(var/id in settings)
		var/datum/player_setting/setting = settings[id]
		TEST_ASSERT(setting.name && setting.kind, "[id] has a name and a kind")
		TEST_ASSERT(id in shown, "[id] stands on a page")
		if(setting.field)
			TEST_ASSERT(setting.field in prefs.vars, "[id] is kept in a var there is")
		if(setting.kind != "choice")
			continue
		var/datum/player_setting/choice/choice = setting
		var/list/values = list()
		for(var/list/option in choice.options(prefs))
			values += "[option[1]]"
		TEST_ASSERT("[choice.value(prefs)]" in values, "[id] offers the value it has at first")

	prefs.toggles |= SOUND_LOBBY
	TEST_ASSERT(page.page_act(window, player, "set", list("setting" = "lobby_music", "value" = FALSE)), "a setting can be changed")
	TEST_ASSERT(!(prefs.toggles & SOUND_LOBBY), "the lobby's music is off")
	TEST_ASSERT(!page.page_act(window, player, "set", list("setting" = "pixel_size", "value" = "2")), "a setting of another page is refused")
	TEST_ASSERT(!page.page_act(window, player, "set", list("setting" = "help_sound", "value" = FALSE)), "and one for admins")
	page.page_act(window, player, "set", list("setting" = "voices_volume", "value" = 4000))
	TEST_ASSERT_EQUAL(prefs.chatter_volume, 100, "a number keeps to its limits")

	var/datum/player_setting/names = settings["names"]
	for(var/place in list("line", "off", "bottom", "top"))
		names.change(prefs, place)
		TEST_ASSERT_EQUAL(names.value(prefs), place, "where names stand")
	TEST_ASSERT(!names.change(prefs, "nowhere"), "a choice that isn't offered is refused")
	prefs.toggles &= ~DISABLE_DEATHRATTLE
	var/datum/player_setting/deaths = settings["deaths"]
	TEST_ASSERT_EQUAL(deaths.value(prefs), TRUE, "a bit that stands for off")
	deaths.change(prefs, FALSE)
	TEST_ASSERT(prefs.toggles & DISABLE_DEATHRATTLE, "is set to turn the news of deaths off")

/datum/unit_test/player_menu/proc/check_keys(datum/player_menu/window, datum/player_menu_page/keys/page, mob/player, datum/preferences/prefs)
	TEST_ASSERT_EQUAL(page.pressed_key(list("key" = "ArrowUp", "ctrl" = TRUE)), "CtrlNorth", "an arrow with Ctrl")
	TEST_ASSERT_EQUAL(page.pressed_key(list("key" = "q", "shift" = TRUE, "alt" = TRUE)), "AltShiftQ", "a letter with Alt and Shift")
	TEST_ASSERT_EQUAL(page.pressed_key(list("key" = "7", "numpad" = TRUE)), "Numpad7", "a digit of the number pad")
	TEST_ASSERT_EQUAL(page.pressed_key(list("key" = "Shift")), "Shift", "Shift by itself")
	TEST_ASSERT_EQUAL(page.pressed_key(list("key" = " ")), "Space", "the space bar")
	TEST_ASSERT_EQUAL(page.pressed_key(list("key" = ";")), ";", "a sign")
	for(var/bad in list("<b>", "a b", "Unbound but longer", "", null))
		TEST_ASSERT(!page.pressed_key(list("key" = bad)), "[bad] is no key")

	prefs.key_bindings = list("Q" = list("drop_item"))
	var/action = GLOB.keybindings_by_name[1]
	TEST_ASSERT(!page.page_act(window, player, "bind", list("id" = "nonsense", "key" = "K")), "an action there isn't gets no key")
	page.page_act(window, player, "bind", list("id" = action, "key" = "k"))
	TEST_ASSERT(action in prefs.key_bindings["K"], "an action gets a key")
	page.page_act(window, player, "bind", list("id" = action, "key" = "l", "instead_of" = "K"))
	TEST_ASSERT(!prefs.key_bindings["K"] && (action in prefs.key_bindings["L"]), "a new key takes the old one's place")
	for(var/key in list("m", "n", "o"))
		page.page_act(window, player, "bind", list("id" = action, "key" = key))
	TEST_ASSERT(!prefs.key_bindings["O"], "an action has [MAX_KEYS_PER_KEYBIND] keys at most")
	for(var/key in list("L", "M", "N"))
		page.page_act(window, player, "unbind", list("id" = action, "key" = key))
	TEST_ASSERT(action in prefs.key_bindings["Unbound"], "an action that lost its last key counts as one the player left without")
	TEST_ASSERT_EQUAL(length(prefs.key_bindings), 2, "and empty keys are gone")
