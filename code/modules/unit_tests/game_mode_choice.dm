/// A round always finds a mode to start in, whatever a vote saved, and one mode alone is
/// never put to a vote (a passed vote ends the round).
/datum/unit_test/game_mode_choice

/datum/unit_test/game_mode_choice/Run()
	var/datum/game_mode/drawn = SSticker.pick_runnable_mode(list())
	TEST_ASSERT(istype(drawn, /datum/game_mode/dwarfs), "with nothing to draw from the round starts as a fortress")
	qdel(drawn)
	var/datum/game_mode/dwarfs/only = new
	var/list/runnable = list()
	runnable[only] = 1
	TEST_ASSERT_EQUAL(SSticker.pick_runnable_mode(runnable), only, "a runnable mode is drawn")
	qdel(only)

	var/list/votable = config.votable_modes
	TEST_ASSERT(length(config.modes) > 1 || !("secret" in votable), "secret is no choice with a single mode")
	config.votable_modes = list("dwarf_fortress")
	var/started = SSvote.initiate_vote("gamemode", "unit test")
	config.votable_modes = votable
	SSvote.reset()
	TEST_ASSERT(!started, "one mode alone is not put to a vote")
