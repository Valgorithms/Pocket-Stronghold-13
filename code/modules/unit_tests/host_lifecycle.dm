/// The host's lifecycle Topic: refused without the token or from elsewhere, answers
/// status and players, and checks a save_shutdown request before taking it.
/datum/unit_test/host_lifecycle

/datum/unit_test/host_lifecycle/Run()
	var/datum/host_lifecycle/life = new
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
	TEST_ASSERT_EQUAL(reply["persistence_mode"], CONFIG_GET(flag/persistent_world) ? 1 : 0, "status says whether the world saves")
	TEST_ASSERT_EQUAL(reply["revision"], "abcdefabcdefabcdefabcdefabcdefabcdefabcd", "status gives the revision")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "status", "extra" = "1"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "malformed_request", "an extra field is refused")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "players"), "127.0.0.1:5000"))
	TEST_ASSERT(islist(reply["players"]), "players lists who is online")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "save_shutdown", "session" = "wrong", "operation" = token), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "invalid_session_or_operation", "a request for another boot is refused")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "save_shutdown", "session" = life.boot_session(), "operation" = token, "warn" = "9999"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["error"], "malformed_request", "a warning over an hour is refused")
	TEST_ASSERT(!life.busy, "a refused request leaves the world running")
	reply = json_decode(life.handle(list("nomads_lifecycle" = "1", "token" = token, "action" = "planned_notice", "seconds" = "120"), "127.0.0.1:5000"))
	TEST_ASSERT_EQUAL(reply["notice"], "started", "a planned restart notice starts")
	TEST_ASSERT_EQUAL(reply["shutdown_in"], 120, "status counts down to it")

/datum/unit_test/host_lifecycle/Destroy()
	fdel("config/lifecycle-token.txt")
	fdel("config/lifecycle-revision.txt")
	return ..()
