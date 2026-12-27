/// Launcher voice chat (core discord_voice + PS13 subtype): join keys, age gate,
/// poll answers, roster bodies with world name, and the bot's ID replies.
/datum/unit_test/voice_chat

/datum/unit_test/voice_chat/Run()
	var/datum/discord_voice/ps13/voice = new
	var/key = "abcdefghijklmnopqrstuvwxyz012345_-AB"
	TEST_ASSERT_EQUAL(voice.key_from_topic("civ13_voice=[key]"), key, "a well formed join key is taken")
	TEST_ASSERT(isnull(voice.key_from_topic("civ13_voice=short")), "a short key is ignored")
	TEST_ASSERT(isnull(voice.key_from_topic("civ13_voice=[copytext(key, 1, 31)]!!")), "unsafe characters are ignored")
	TEST_ASSERT(isnull(voice.key_from_topic(null)), "no topic, no key")

	TEST_ASSERT(voice.age_from_topic("civ13_voice=[key]&civ13_age=1"), "civ13_age=1 confirms minimum age")
	TEST_ASSERT(!voice.age_from_topic("civ13_voice=[key]"), "missing civ13_age does not confirm minimum age")
	TEST_ASSERT(!voice.age_from_topic("civ13_voice=[key]&civ13_age=true"), "only exact value 1 confirms minimum age")
	TEST_ASSERT(!voice.age_from_topic(null), "no topic does not confirm minimum age")

	TEST_ASSERT_EQUAL(voice.volume_at(0), 100, "close speakers are loudest")
	TEST_ASSERT_EQUAL(voice.volume_at(9), 30, "far speakers are quiet")
	TEST_ASSERT_EQUAL(voice.volume_at(11), 0, "out of range is silent")

	TEST_ASSERT(voice.configure("http://127.0.0.1:55555/webhook/fortress", "secret", "https://bot.example.com/voice_token"), "loopback bot address configures voice")
	TEST_ASSERT_EQUAL(voice.roster_url, "http://127.0.0.1:55555/webhook/fortress/voice_roster", "loopback bot address")
	TEST_ASSERT(voice.configure("https://bot.example.com/webhook/fortress/", "secret"), "https bot address configures voice")
	TEST_ASSERT_EQUAL(voice.roster_url, "https://bot.example.com/webhook/fortress/voice_roster", "https bot address")
	TEST_ASSERT(!voice.configure("http://bot.example.com/webhook/fortress", "secret"), "plain http off this machine carries no key")
	TEST_ASSERT(!voice.configure("http://127.0.0.1:55555/webhook?x=1", "secret"), "addresses with a query are refused")

	TEST_ASSERT_EQUAL(voice.valid_token_url("https://bot.example.com/voice_token"), "https://bot.example.com/voice_token", "https token address")
	TEST_ASSERT(isnull(voice.valid_token_url("javascript:alert(1)")), "other schemes are refused")

	TEST_ASSERT_EQUAL(voice.handle_topic(list("civ13_voice_state" = "nothex")), "", "malformed polls get nothing")
	TEST_ASSERT_EQUAL(voice.handle_topic(list("civ13_voice_state" = voice.poll_id(key))), "{\"v\":1,\"gen\":0,\"ready\":-1}", "unknown keys are told they are not attached")

	TEST_ASSERT(!voice.take_ids("{broken"), "broken JSON is refused")
	TEST_ASSERT(voice.take_ids(json_encode(list("ids" = list("someone" = "123456789012345678", "Bad Ckey" = "123456789012345678", "other" = "12")))), "the bot's answer is read")
	TEST_ASSERT_EQUAL(voice.ids["someone"], "123456789012345678", "a valid ID is kept")
	TEST_ASSERT_EQUAL(length(voice.ids), 1, "bad ckeys and IDs are dropped")

	TEST_ASSERT_EQUAL(voice.roster_world(), voice_world_name(), "roster_world() returns voice_world_name()")
	TEST_ASSERT(voice.enable_voice_controls, "PS13 enables voice controls")
	TEST_ASSERT(voice.enable_voice_matrix, "PS13 enables pairwise voice matrix")
	var/list/body = json_decode(voice.roster_body())
	TEST_ASSERT_EQUAL(body["v"], 1, "roster version")
	TEST_ASSERT_EQUAL(body["world"], voice_world_name(), "the roster names this world")
	TEST_ASSERT_EQUAL(length(body["members"]), 0, "no voice players, empty roster")
	TEST_ASSERT(islist(body["matrix"]), "roster includes voice matrix")

	var/datum/world_topic/civ13_voice_state/topic = new
	TEST_ASSERT(topic.private, "voice state world topic is marked private")
	TEST_ASSERT(!topic.log, "voice state world topic is never logged")
	qdel(topic)

	// Mute/deaf speech & hearing gates.
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(A && B && C, "test floor too small")
	var/mob/living/carbon/human/speaker = allocate(/mob/living/carbon/human, A)
	var/mob/living/carbon/human/listener = allocate(/mob/living/carbon/human, C)
	TEST_ASSERT(voice.can_speak(speaker), "conscious human can speak")
	TEST_ASSERT(voice.can_hear(listener), "living human can hear")
	ADD_TRAIT(speaker, TRAIT_MUTE, "voice_test")
	TEST_ASSERT(!voice.can_speak(speaker), "muted human cannot speak over voice")
	REMOVE_TRAIT(speaker, TRAIT_MUTE, "voice_test")
	ADD_TRAIT(listener, TRAIT_DEAF, "voice_test")
	TEST_ASSERT(!voice.can_hear(listener), "deaf human cannot hear over voice")
	REMOVE_TRAIT(listener, TRAIT_DEAF, "voice_test")

	// Undug rock on a rock storey completely blocks voice; a single dug+built storey wall muffles it.
	allocate(/obj/structure/storey/dug, A, -1)
	allocate(/obj/structure/storey/dug, C, -1)
	speaker.set_storey(-1)
	listener.set_storey(-1)
	TEST_ASSERT(!storey_dug(B, -1), "middle rock tile starts undug")
	TEST_ASSERT_EQUAL(voice.wall_muffle(listener, speaker), 0, "undug rock on rock storey blocks voice")
	allocate(/obj/structure/storey/dug, B, -1)
	allocate(/obj/structure/storey/wall, B, -1)
	TEST_ASSERT_EQUAL(voice.wall_muffle(listener, speaker), 65, "single built storey wall muffles voice")

	// Held talk key auto-expires when timestamp is in the past.
	var/datum/fake_client = new
	LAZYSET(voice.held_talk, REF(fake_client), world.time + (10 SECONDS))
	TEST_ASSERT(voice.holding(fake_client, "talk"), "active held talk key reads TRUE")
	LAZYSET(voice.held_talk, REF(fake_client), world.time - 1)
	TEST_ASSERT(!voice.holding(fake_client, "talk"), "expired held talk key auto-clears")
	TEST_ASSERT(!LAZYACCESS(voice.held_talk, REF(fake_client)), "expired entry is removed from held_talk")
	qdel(fake_client)

	TEST_ASSERT(voice.roster_due("a", 0), "a new roster is due")
	voice.last_roster = "a"
	voice.last_roster_at = 0
	TEST_ASSERT(!voice.roster_due("a", 10), "an unchanged roster waits")
	TEST_ASSERT(voice.roster_due("a", 20 SECONDS), "an unchanged roster is refreshed before the lease ends")
	qdel(voice)
