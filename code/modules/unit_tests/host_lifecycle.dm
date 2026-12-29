/// The host's lifecycle Topic: refused without the token or from elsewhere, answers
/// status and players, and checks a save_shutdown request before taking it.
/datum/unit_test/host_lifecycle

/datum/unit_test/host_lifecycle/Run()
	var/datum/host_lifecycle/ps13/life = new
	var/token = "0123456789abcdef0123456789abcdef"
	var/had_token = fexists("config/lifecycle-token.txt")
	var/had_revision = fexists("config/lifecycle-revision.txt")
	TEST_ASSERT(!had_token && !had_revision, "the test world has no lifecycle files of its own")
	var/list/reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "status"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "unauthorized_or_disabled", "disabled without a token")
	text2file(token, "config/lifecycle-token.txt")
	text2file("abcdefabcdefabcdefabcdefabcdefabcdefabcd", "config/lifecycle-revision.txt")

	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "status"), "203.0.113.5:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "unauthorized_or_disabled", "refused from another machine")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = "f" + copytext(token, 2), "action" = "status"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "unauthorized_or_disabled", "refused with the wrong token")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "status"), "127.0.0.1:5000"))
	TEST_ASSERT(reply["ok"], "status answers")
	TEST_ASSERT_EQUAL(reply["game"], "ps13", "status names the game")
	TEST_ASSERT_EQUAL(reply["gamestate"], SSticker.current_state, "status gives the round's state")
	var/round_state = SSticker.current_state
	SSticker.current_state = GAME_STATE_FINISHED
	var/ready_after_round = life.world_ready()
	SSticker.current_state = GAME_STATE_SETTING_UP
	var/ready_before_round = life.world_ready()
	SSticker.current_state = round_state
	TEST_ASSERT(ready_after_round, "the host can still save and stop a world whose round has ended")
	TEST_ASSERT(!ready_before_round, "a world that is still setting up is not ready")
	TEST_ASSERT_EQUAL(reply["persistence_mode"], CONFIG_GET(flag/persistent_world) ? 1 : 0, "status says whether the world saves")
	TEST_ASSERT_EQUAL(reply["revision"], "abcdefabcdefabcdefabcdefabcdefabcdefabcd", "status gives the revision")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "status", "extra" = "1"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "malformed_request", "an extra field is refused")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "players"), "127.0.0.1:5000"))
	TEST_ASSERT(islist(reply["players"]), "players lists who is online")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "save_shutdown", "session" = "wrong", "operation" = token), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "invalid_session_or_operation", "a request for another boot is refused")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "save_shutdown", "session" = life.boot_session(), "operation" = token, "warn" = "9999"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "refused:warn", "a warning over an hour is refused")
	TEST_ASSERT(!life.busy, "a refused request leaves the world running")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "planned_notice", "seconds" = "120"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["notice"], "started", "a planned restart notice starts")
	TEST_ASSERT_EQUAL(reply["shutdown_in"], 120, "status counts down to it")
	TEST_ASSERT(host_countdown().remaining() >= 119, "host_countdown tracks the planned notice")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "cancel_notice"), "127.0.0.1:5000"))
	TEST_ASSERT(reply["ok"], "a planned notice can be cancelled")
	TEST_ASSERT(isnull(host_countdown().remaining()) && isnull(reply["shutdown_in"]), "cancelling clears countdown and shutdown_in")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "cancel_notice"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "refused:nothing_to_cancel", "cancelling with no active notice is refused")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "fortresses"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "not_a_lobby", "only a Fortress Mode lobby keeps a fortress store")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "fortress_slot", "id" = "a1b2c3d4", "state" = "running", "port" = "4100", "extra" = "1"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "malformed_request", "fortress_slot takes no extra fields")

	var/datum/region_directory/ps13/rd = new
	var/list/rd_cfg = list(
		"group" = "fortress",
		"region" = "lobby",
		"regions" = list(
			list("id" = "lobby", "name" = "Fortress Lobby", "kind" = "PS13_LOBBY", "address" = "127.0.0.1:2001"),
			list("id" = "fort1", "name" = "Fortress 1", "kind" = "PS13_FORT", "address" = "127.0.0.1:2002"),
			list("id" = "round1", "name" = "Classic", "kind" = "PS13_ROUND", "address" = "127.0.0.1:1981"),
		),
	)
	TEST_ASSERT(rd.configure(rd_cfg), "PS13 region_directory accepts PS13_LOBBY, PS13_FORT and PS13_ROUND")
	TEST_ASSERT_EQUAL(rd.group, "fortress", "PS13 region_directory group")
	TEST_ASSERT_EQUAL(rd.region, "lobby", "PS13 region_directory region")
	var/datum/region_directory/old_rd = region_directory_instance
	region_directory_instance = rd
	var/list/topic_reply = region_directory_topic(list("peers" = "1"))
	region_directory_instance = old_rd
	TEST_ASSERT_EQUAL(topic_reply["group"], "fortress", "region_directory_topic reports group")
	TEST_ASSERT_EQUAL(topic_reply["region"], "lobby", "region_directory_topic reports region")
	TEST_ASSERT(islist(topic_reply["peers"]) && ("fort1" in topic_reply["peers"]), "region_directory_topic reports peers")

/datum/unit_test/host_lifecycle/Destroy()
	host_countdown().clear()
	fdel("config/lifecycle-token.txt")
	fdel("config/lifecycle-revision.txt")
	return ..()
