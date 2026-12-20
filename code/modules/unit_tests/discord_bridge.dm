/// Discord into the game (bot_bridge.dm): the bot's record files are read and cleared,
/// ban lengths are read the way the bot writes them, and a Discord ban refuses the
/// player until it is lifted.
/datum/unit_test/discord_bridge

/datum/unit_test/discord_bridge/Run()
	var/records = "data/test_discord2ooc.txt"
	fdel(records)
	text2file("Val:::hello there\nbroken line\nTwo:::second", records)
	var/list/taken = bot_bridge_take(records, 2)
	TEST_ASSERT_EQUAL(length(taken), 2, "both whole records are read and the broken line is skipped")
	TEST_ASSERT_EQUAL(taken[1][1], "Val", "the sender is the first field")
	TEST_ASSERT_EQUAL(taken[1][2], "hello there", "the message is the second field")
	TEST_ASSERT(!fexists(records), "the file is cleared once read")
	TEST_ASSERT_EQUAL(bot_bridge_clean("  <b>hi</b>  ", 100), "&lt;b&gt;hi&lt;/b&gt;", "Discord text is escaped")

	TEST_ASSERT_EQUAL(discord_ban_minutes("1 hour"), 60, "an hour")
	TEST_ASSERT_EQUAL(discord_ban_minutes("3 Days"), 4320, "days, any case")
	TEST_ASSERT_EQUAL(discord_ban_minutes("2 weeks"), 20160, "weeks")
	TEST_ASSERT_EQUAL(discord_ban_minutes("999 years"), 0, "the bot's permanent")
	TEST_ASSERT_EQUAL(discord_ban_minutes("permanent"), 0, "permanent")
	TEST_ASSERT(isnull(discord_ban_minutes("soon")), "an unreadable length sets no ban")
	TEST_ASSERT(isnull(discord_ban_minutes("-2 days")), "a negative length sets no ban")

	var/datum/discord_bans/bans = new
	bans.path = "data/test_discord_bans.json"
	fdel(bans.path)
	TEST_ASSERT(bans.add("Some_Key", "1 day", "griefing", "Val"), "a ban is set")
	TEST_ASSERT(islist(bans.refusal("somekey")), "the banned player is refused")
	TEST_ASSERT(isnull(bans.refusal("someoneelse")), "others are not")
	var/datum/discord_bans/reloaded = new
	reloaded.path = bans.path
	TEST_ASSERT(islist(reloaded.refusal("somekey")), "the ban is kept on disk")
	TEST_ASSERT(!bans.add("other", "soon", "x", "Val"), "an unreadable length is refused")
	bans.bans["expired"] = list("admin" = "Val", "reason" = "x", "duration" = "1 minute", "set" = "", "until" = discord_ban_now() - 1)
	TEST_ASSERT(isnull(bans.refusal("expired")), "a ban that ran out lets the player in")
	TEST_ASSERT(bans.remove("somekey", "Val"), "a ban is lifted")
	TEST_ASSERT(isnull(bans.refusal("somekey")), "a lifted ban lets the player in")
	fdel(bans.path)

	// Ticket closes from Discord: bad records are refused and nothing is closed without an open ticket.
	TEST_ASSERT(!bot_bridge_ticket_close("Mod", "nobody_here", "resolved", "1-2-3"), "no open ticket, nothing closed")
	TEST_ASSERT(!bot_bridge_ticket_close("Mod", "somekey", "explode", "1-2-3"), "an unknown outcome is refused")
	TEST_ASSERT(!bot_bridge_ticket_close("", "somekey", "closed", "1-2-3"), "a closer is needed")
	var/datum/admin_help/ticket = new /datum/admin_help("help", null, FALSE)
	TEST_ASSERT(QDELETED(ticket), "a ticket without a player is not made")
	var/datum/admin_help/plain = allocate(/datum/admin_help/discord_id_probe)
	plain.id = 7
	var/discord_id = plain.discord_id()
	TEST_ASSERT(findtext(discord_id, "[world.port]-") == 1, "the Discord ticket ID starts with the world's port")
	TEST_ASSERT(copytext(discord_id, -2) == "-7", "and ends with the ticket number")
	TEST_ASSERT(!findtext(discord_id, " ") && !findtext(discord_id, "."), "IDs carry only letters, digits and dashes")

/// A ticket made without New's checks, to read discord_id().
/datum/admin_help/discord_id_probe/New()
	return
