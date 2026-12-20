/// Approved music catalogue: Civ13's format, origin checks and late-join timing.
/datum/unit_test/approved_music

/datum/unit_test/approved_music/Run()
	for(var/origin in list("https://civ13.github.io", "https://radio.example.io", "https://media.example.com"))
		TEST_ASSERT(approved_music_valid_origin(origin), "origin accepted: [origin]")
	for(var/origin in list("http://civ13.github.io", "https://127.0.0.1", "https://audio.internal", "https://media.example.com:443", "https://media.example.com/x", "https://user@media.example.com", "https://Media.example.com", "https://io"))
		TEST_ASSERT(!approved_music_valid_origin(origin), "origin rejected: [origin]")

	var/datum/approved_music/music = new
	var/list/catalogue = list("origin" = "https://civ13.github.io", "tracks" = list(
		"calibration-01" = list("title" = "Calibration tone", "seconds" = 181, "rights" = "CC0"),
		"player-calibration-01" = list("title" = "Player scale", "seconds" = 121, "rights" = "CC0", "jukebox_owner" = "someone", "approval" = "review-1")))
	TEST_ASSERT(music.load_catalogue(json_encode(catalogue)), "Civ13 catalogue loads")
	TEST_ASSERT_EQUAL(length(music.shared_tracks()), 1, "a player's own track is not shared")
	TEST_ASSERT(!music.start("player-calibration-01"), "admins cannot broadcast a player's own track")
	TEST_ASSERT_EQUAL(music.tracks["calibration-01"]["duration"], 1810, "duration kept in deciseconds")
	TEST_ASSERT(!music.start("https://evil.example.com/x.mp3"), "unknown IDs never play")
	TEST_ASSERT(music.start("calibration-01"), "approved ID starts")
	TEST_ASSERT_EQUAL(music.playing["url"], "https://civ13.github.io/civ13-radio/calibration-01.mp3", "URL built from origin and ID")
	music.playing["start"] = world.time - 50
	TEST_ASSERT_EQUAL(music.elapsed(), 5, "late joiners start five seconds in")
	music.stop(FALSE)
	TEST_ASSERT(!music.playing && !music.resync_timer, "stop clears the track and its timer")

	TEST_ASSERT_EQUAL(length(music.box_tracks("someone")), 2, "the owner may play their own track on a music box")
	TEST_ASSERT_EQUAL(length(music.box_tracks("another")), 1, "others get only shared tracks")
	var/mob/living/carbon/human/other = allocate(/mob/living/carbon/human)
	var/obj/item/music_box/box = allocate(/obj/item/music_box)
	TEST_ASSERT(!music.start_box(box, other, "player-calibration-01"), "others cannot play a player's own track")
	TEST_ASSERT(music.start_box(box, other, "calibration-01"), "a shared track plays on a music box")
	TEST_ASSERT(music.boxes[box] && music.box_timer, "the box plays and its timer runs")
	music.stop_box(box)
	TEST_ASSERT(!length(music.boxes) && !music.box_timer, "stopping the last box stops its timer")

	catalogue["tracks"]["bad id!"] = list("title" = "x", "seconds" = 10, "rights" = "CC0")
	TEST_ASSERT(!music.load_catalogue(json_encode(catalogue)), "invalid IDs reject the whole catalogue")
	TEST_ASSERT(!music.load_catalogue("{broken"), "broken JSON rejected")
