/// The lobby screen hangs the right boards for its world, every board has its pictures, and
/// the styles of the buttons around the game view have the same states.
/datum/unit_test/lobby_screen/Run()
	var/list/states = icon_states('dwarfs/icons/ui/lobby.dmi')
	for(var/look in list("play", "not_ready", "ready", "migrate", "watch", "character", "settings", "wiki", "vote"))
		for(var/ending in list("", "_highlighted", "_disabled"))
			TEST_ASSERT("[look][ending]" in states, "lobby.dmi has [look][ending]")

	var/mob/dead/new_player/player = allocate(/mob/dead/new_player)
	var/datum/hud/new_player/round_hud = new(player)
	var/atom/movable/screen/lobby/button/enter/enter = locate() in round_hud.static_inventory
	TEST_ASSERT(enter, "a round's lobby has the Ready board")
	TEST_ASSERT(!(locate(/atom/movable/screen/lobby/button/play) in round_hud.static_inventory), "and no Play board")
	enter.round_put_off()
	TEST_ASSERT_EQUAL(enter.icon_state, "not_ready", "the board of a player who is not ready")
	player.hud_used = round_hud
	enter.board_click(player)
	enter.update_appearance(UPDATE_ICON)
	TEST_ASSERT_EQUAL(player.ready, PLAYER_READY_TO_PLAY, "a click makes the player ready")
	TEST_ASSERT_EQUAL(enter.icon_state, "ready", "and the board says so")
	enter.board_click(player)
	TEST_ASSERT_EQUAL(player.ready, PLAYER_NOT_READY, "a second click takes it back")
	enter.round_starts()
	TEST_ASSERT_EQUAL(enter.icon_state, "migrate", "once a round starts it is the way in")
	TEST_ASSERT(findtext(round_hud.notice.maptext, "Players: "), "the notice board of a running round counts its players: [round_hud.notice.maptext]")

	var/old_role = CONFIG_GET(string/fortress_role)
	CONFIG_SET(string/fortress_role, "lobby")
	var/datum/hud/new_player/lobby_hud = new(player)
	CONFIG_SET(string/fortress_role, old_role)
	TEST_ASSERT(locate(/atom/movable/screen/lobby/button/play) in lobby_hud.static_inventory, "Fortress Mode's lobby has the Play board")
	TEST_ASSERT(!(locate(/atom/movable/screen/lobby/button/enter) in lobby_hud.static_inventory), "and no Ready board")
	qdel(lobby_hud)

	TEST_ASSERT_EQUAL(SSlobby_notice.starts_in(12 MINUTES), "In 12 minutes", "far off, in minutes")
	TEST_ASSERT_EQUAL(SSlobby_notice.starts_in(43 SECONDS), "In 45 seconds", "nearly there, in steps of five seconds")
	TEST_ASSERT_EQUAL(SSlobby_notice.starts_in(-1), "Start is on hold", "held")
	TEST_ASSERT_EQUAL(SSlobby_notice.trade_name(/datum/outfit/dwarf/miner), "Miner", "the trade of an outfit")

	var/list/needed = icon_states(GLOB.available_ui_styles["Midnight"])
	var/list/dwarven = icon_states(GLOB.available_ui_styles[GLOB.available_ui_styles[1]])
	TEST_ASSERT_EQUAL(length(needed - dwarven), 0, "states missing in the first style: [english_list(needed - dwarven)]")
