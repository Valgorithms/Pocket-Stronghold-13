/// Discord into the game (bot_bridge.dm + core discord_bridge/discord_link):
/// record files are read and cleared through discord_bridge(), context adds region
/// fields, Discord link helpers validate codes/endpoints/approved.txt, ban lengths are
/// read the way the bot writes them, and a Discord ban refuses the player until lifted.
/datum/unit_test/discord_bridge

/datum/unit_test/discord_bridge/Run()
	TEST_ASSERT(istype(core_hooks(), /datum/core_hooks/ps13), "core_hooks() uses PS13 subtype from global init")
	TEST_ASSERT(istype(discord_bridge(), /datum/discord_bridge/ps13), "discord_bridge() uses PS13 subtype")
	TEST_ASSERT(istype(discord_bans(), /datum/discord_ban_store/ps13), "discord_bans() uses PS13 subtype")
	TEST_ASSERT_EQUAL(GLOB.discord_bans, discord_bans(), "GLOB.discord_bans shares the discord_bans() singleton")
	TEST_ASSERT(istype(discord_voice(), /datum/discord_voice/ps13), "discord_voice() uses PS13 subtype")
	TEST_ASSERT(istype(host_countdown(), /datum/host_countdown/ps13), "host_countdown() uses PS13 subtype")

	var/datum/discord_bridge/ps13/bridge = new
	bridge.record_dir = "data/test_"
	var/records = "data/test_discord2ooc.txt"
	fdel(records)
	text2file("Val:::hello there\nbroken line\nTwo:::second", records)
	var/list/taken = bridge.read_records("ooc", 2)
	TEST_ASSERT_EQUAL(length(taken), 2, "both whole records are read and the broken line is skipped")
	TEST_ASSERT_EQUAL(taken[1][1], "Val", "the sender is the first field")
	TEST_ASSERT_EQUAL(taken[1][2], "hello there", "the message is the second field")
	TEST_ASSERT(!fexists(records), "the file is cleared once read")
	TEST_ASSERT_EQUAL(bot_bridge_clean("  <b>hi</b>  ", 100), "&lt;b&gt;hi&lt;/b&gt;", "Discord text is escaped")

	var/list/ctx = bridge.context(list("message" = "hi"), "oocmessage")
	TEST_ASSERT_EQUAL(ctx["region"], fortress_role(), "bridge context tags the Fortress Mode region")
	TEST_ASSERT(bridge.valid_method("oocmessage"), "valid method name accepted")
	TEST_ASSERT(!bridge.valid_method("Bad Method!"), "invalid method name rejected")
	TEST_ASSERT(bridge.configure("http://127.0.0.1:55555/webhook/fortress", "secret&key"), "bridge accepts address and key")
	var/query = bridge.query_for("oocmessage", ctx)
	TEST_ASSERT(findtext(query, "key=secret%26key") && findtext(query, "method=oocmessage"), "query encodes key and method")
	qdel(bridge)

	// Ensure bot_bridge_ensure_handlers() registers all six record types.
	bot_bridge_ensure_handlers()
	for(var/name in list("ooc", "admin", "dm", "ban", "unban", "ticket"))
		TEST_ASSERT(name in discord_bridge().handlers, "handler registered for [name]")

	// Discord link helper checks and SQL/approved.txt loading.
	var/datum/discord_link/linker = discord_link()
	TEST_ASSERT_EQUAL(linker.clean_code("abcd-efgh"), "ABCDEFGH", "link code is normalized")
	TEST_ASSERT(isnull(linker.clean_code("ABCD-EFG0")), "code rejects invalid alphabet characters")
	TEST_ASSERT_EQUAL(linker.endpoint_for("http://127.0.0.1:55555/webhook/"), "http://127.0.0.1:55555/webhook/discord_verify", "loopback verify endpoint accepted")
	TEST_ASSERT(isnull(linker.endpoint_for("http://bot.example.com/webhook/")), "non-loopback plain http verify endpoint refused")
	var/approved_file = "data/test_approved.txt"
	var/list/old_links = linker.links
	fdel(approved_file)
	TEST_ASSERT_EQUAL(discord_link_load_approved(approved_file), 0, "missing approved.txt loads zero links")
	text2file("Alice_One=123456789012345678\nbad line\nBob=987654321098765432\n", approved_file)
	TEST_ASSERT_EQUAL(discord_link_load_approved(approved_file), 2, "approved.txt loads valid ckey = id pairs")
	TEST_ASSERT_EQUAL(linker.linked_id("aliceone"), "123456789012345678", "approved link lookup normalizes ckey")
	TEST_ASSERT_EQUAL(linker.linked_id("bob"), "987654321098765432", "second approved link lookup succeeds")
	fdel(approved_file)
	linker.links = old_links

	TEST_ASSERT_EQUAL(discord_ban_minutes("1 hour"), 60, "an hour")
	TEST_ASSERT_EQUAL(discord_ban_minutes("3 Days"), 4320, "days, any case")
	TEST_ASSERT_EQUAL(discord_ban_minutes("2 weeks"), 20160, "weeks")
	TEST_ASSERT_EQUAL(discord_ban_minutes("999 years"), 0, "the bot's permanent")
	TEST_ASSERT_EQUAL(discord_ban_minutes("permanent"), 0, "permanent")
	TEST_ASSERT(isnull(discord_ban_minutes("soon")), "an unreadable length sets no ban")
	TEST_ASSERT(isnull(discord_ban_minutes("-2 days")), "a negative length sets no ban")

	var/datum/discord_ban_store/ps13/bans = new
	bans.path = "data/test_discord_bans.json"
	fdel(bans.path)
	TEST_ASSERT(bans.add("Some_Key", "1 day", "griefing", "Val"), "a ban is set")
	TEST_ASSERT(islist(bans.refusal("somekey")), "the banned player is refused")
	TEST_ASSERT(isnull(bans.refusal("someoneelse")), "others are not")
	var/datum/discord_ban_store/ps13/reloaded = new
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
