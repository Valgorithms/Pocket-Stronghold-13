/// Launcher voice chat: join keys, poll answers, roster bodies and the bot's ID replies.
/datum/unit_test/voice_chat

/datum/unit_test/voice_chat/Run()
	var/key = "abcdefghijklmnopqrstuvwxyz012345_-AB"
	TEST_ASSERT_EQUAL(voice_key_from_topic("civ13_voice=[key]"), key, "a well formed join key is taken")
	TEST_ASSERT(isnull(voice_key_from_topic("civ13_voice=short")), "a short key is ignored")
	TEST_ASSERT(isnull(voice_key_from_topic("civ13_voice=[copytext(key, 1, 31)]!!")), "unsafe characters are ignored")
	TEST_ASSERT(isnull(voice_key_from_topic(null)), "no topic, no key")

	TEST_ASSERT_EQUAL(voice_volume_at(0), 100, "close speakers are loudest")
	TEST_ASSERT_EQUAL(voice_volume_at(9), 30, "far speakers are quiet")
	TEST_ASSERT_EQUAL(voice_volume_at(11), 0, "out of range is silent")

	TEST_ASSERT_EQUAL(voice_roster_endpoint("http://127.0.0.1:55555/webhook/fortress"), "http://127.0.0.1:55555/webhook/fortress/voice_roster", "loopback bot address")
	TEST_ASSERT_EQUAL(voice_roster_endpoint("https://bot.example.com/webhook/fortress/"), "https://bot.example.com/webhook/fortress/voice_roster", "https bot address")
	TEST_ASSERT(isnull(voice_roster_endpoint("http://bot.example.com/webhook/fortress")), "plain http off this machine carries no key")
	TEST_ASSERT(isnull(voice_roster_endpoint("http://127.0.0.1:55555/webhook?x=1")), "addresses with a query are refused")

	TEST_ASSERT(voice_token_url_valid("https://bot.example.com/voice_token"), "https token address")
	TEST_ASSERT(isnull(voice_token_url_valid("javascript:alert(1)")), "other schemes are refused")

	var/datum/voice_chat/voice = new
	TEST_ASSERT_EQUAL(voice.handle_topic(list("civ13_voice_state" = "nothex")), "", "malformed polls get nothing")
	TEST_ASSERT_EQUAL(voice.handle_topic(list("civ13_voice_state" = voice_poll_id(key))), "{\"v\":1,\"gen\":0,\"ready\":-1}", "unknown keys are told they are not attached")

	TEST_ASSERT(!voice.take_ids("{broken"), "broken JSON is refused")
	TEST_ASSERT(voice.take_ids(json_encode(list("ids" = list("someone" = "123456789012345678", "Bad Ckey" = "123456789012345678", "other" = "12")))), "the bot's answer is read")
	TEST_ASSERT_EQUAL(voice.ids["someone"], "123456789012345678", "a valid ID is kept")
	TEST_ASSERT_EQUAL(length(voice.ids), 1, "bad ckeys and IDs are dropped")

	var/list/body = json_decode(voice.roster_body())
	TEST_ASSERT_EQUAL(body["v"], 1, "roster version")
	TEST_ASSERT_EQUAL(body["world"], voice_world_name(), "the roster names this world")
	TEST_ASSERT_EQUAL(length(body["members"]), 0, "no voice players, empty roster")

	TEST_ASSERT(voice.roster_due("a", 0), "a new roster is due")
	voice.last_roster = "a"
	voice.last_roster_at = 0
	TEST_ASSERT(!voice.roster_due("a", 10), "an unchanged roster waits")
	TEST_ASSERT(voice.roster_due("a", 20 SECONDS), "an unchanged roster is refreshed before the lease ends")
	qdel(voice)
