/// The Fortress lobby's game-mode vote reads the host's game switch entry and asks the host to switch.
/datum/unit_test/game_switch

/datum/unit_test/game_switch/Run()
	var/old_role = fortress_role()
	var/had_status = fexists("data/host_status.json")
	var/old_status = had_status ? file2text("data/host_status.json") : null
	TEST_ASSERT(isnull(game_switch_choices()), "a round-mode world never offers the vote")
	CONFIG_SET(string/fortress_role, "lobby")
	var/now = round(world.realtime / 600)
	var/list/entry = list("to_game" = "civ13", "to_group" = "tdm", "planned" = FALSE, "started" = FALSE)
	fdel("data/host_status.json")
	text2file(json_encode(list("at_minute" = now, "game_switch" = entry)), "data/host_status.json")
	var/list/choices = game_switch_choices()
	TEST_ASSERT_EQUAL(length(choices), 2, "the other game and staying")
	TEST_ASSERT_EQUAL(choices[1], "Team Deathmatch", "the host's other game comes first")
	TEST_ASSERT(isnull(game_switch_block()), "the lobby may start the vote")

	fdel("data/host_status.json")
	text2file(json_encode(list("at_minute" = now - 30, "game_switch" = entry)), "data/host_status.json")
	TEST_ASSERT(isnull(game_switch_entry()), "an old host status is not trusted")

	entry["planned"] = TRUE
	fdel("data/host_status.json")
	text2file(json_encode(list("at_minute" = now, "game_switch" = entry)), "data/host_status.json")
	TEST_ASSERT(isnull(game_switch_choices()), "no second vote while a switch is planned")
	TEST_ASSERT(findtext(game_switch_block(), "already switching to Team Deathmatch"), "the block says why")

	fdel("data/host_request.json")
	game_switch_vote_won("Keep Fortress Mode")
	TEST_ASSERT(!fexists("data/host_request.json"), "staying asks the host nothing")
	game_switch_vote_won("Team Deathmatch")
	var/list/request = json_decode(file2text("data/host_request.json"))
	TEST_ASSERT_EQUAL(request["action"], "switch-game", "the vote asks the host to switch")

	fdel("data/host_request.json")
	fdel("data/host_status.json")
	if(had_status)
		text2file(old_status, "data/host_status.json")
	CONFIG_SET(string/fortress_role, old_role)
