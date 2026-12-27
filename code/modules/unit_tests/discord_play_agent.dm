/// PS13 Async Discord Play API (discord_play_agent.dm + core agent_api.dm):
/// verifies world/Topic routing & privacy, special_cmd removal, auth/loopback/scope
/// enforcement, swift=1 padding, discord_view chunking & storey filtering,
/// fortress_summary exact keys, fortress_orders_* authorization & round-trips,
/// player_notice payload validation, and d:<DiscordID> fortress_store compatibility.
/datum/unit_test/discord_play_agent

/datum/unit_test/discord_play_agent/proc/call_api(datum/agent_api/ps13/api, agent_name, token, action, list/args = null, addr = "127.0.0.1:4000", swift = null)
	var/list/input = list(
		"agent_control" = "1",
		"agent" = agent_name,
		"token" = token,
		"action" = action,
	)
	if(islist(args))
		input["args"] = json_encode(args)
	if(!isnull(swift))
		input["swift"] = swift
	var/raw = api.handle(input, addr)
	return list("raw" = raw, "data" = json_decode(raw))

/datum/unit_test/discord_play_agent/Run()
	// 1. world/Topic handler invariants: agent_control is private, special_cmd removed.
	var/list/handlers = TopicHandlers()
	TEST_ASSERT("agent_control" in handlers, "agent_control world/Topic handler is registered")
	var/datum/world_topic/ac_type = handlers["agent_control"]
	TEST_ASSERT(initial(ac_type.private), "agent_control handler is marked private so tokens are never logged")
	TEST_ASSERT(!("special_cmd" in handlers), "legacy arbitrary-proc special_cmd handler is removed")

	// 2. agent_api subtype, auth, loopback, scope refusal, and swift=1 padding.
	TEST_ASSERT(istype(agent_api(), /datum/agent_api/ps13), "agent_api() uses PS13 subtype")
	var/datum/agent_api/ps13/api = new
	var/token = "ps13discordplaytoken0123456789abcdef"
	var/bad_scope_token = "ps13observetoken0123456789abcdefghij"
	var/disc_token = "ps13discovertoken0123456789abcdefghi"
	TEST_ASSERT(api.configure("agent discordbot [token] discord_bridge\nagent reader [bad_scope_token] observe\nagent tester [disc_token] observe,discord_bridge\n"), "valid agent-control config loads")

	var/list/non_loopback = call_api(api, "discordbot", token, "fortress_summary", list(), "192.0.2.10:5000")
	TEST_ASSERT_EQUAL(non_loopback["data"]["error"], "address_not_allowed", "non-loopback callers are refused")

	var/list/bad_tok = call_api(api, "discordbot", "wrongwrongwrongwrongwrongwrong000000", "fortress_summary", list(), "127.0.0.1:4000")
	TEST_ASSERT_EQUAL(bad_tok["data"]["error"], "unauthorized", "wrong token is refused")

	var/list/no_scope = call_api(api, "reader", bad_scope_token, "fortress_summary", list())
	TEST_ASSERT_EQUAL(no_scope["data"]["error"], "forbidden", "missing discord_bridge scope is refused")

	var/list/disc = call_api(api, "tester", disc_token, "discover", list())
	TEST_ASSERT(disc["data"]["ok"], "discover succeeds for tester with observe scope")
	for(var/act in list("discord_view", "fortress_summary", "fortress_orders_list", "fortress_orders_post", "fortress_orders_cancel"))
		TEST_ASSERT(disc["data"]["result"]["actions"][act]["allowed"], "action [act] is registered and allowed")
	TEST_ASSERT("discord_watch" in disc["data"]["result"]["actions"], "discord_watch is registered in agent_api discover")
	TEST_ASSERT("discord_play" in disc["data"]["result"]["actions"], "discord_play is registered in agent_api discover")
	TEST_ASSERT(!disc["data"]["result"]["actions"]["discord_watch"]["allowed"], "discord_watch is not allowed without discord_watch scope")
	TEST_ASSERT(!disc["data"]["result"]["actions"]["discord_play"]["allowed"], "discord_play is not allowed without discord_play scope")

	var/list/swift_res = call_api(api, "discordbot", token, "fortress_summary", list(), "127.0.0.1:4000", "1")
	TEST_ASSERT(length(swift_res["raw"]) >= 4200, "swift=1 pads short reply to >= 4200 bytes")
	TEST_ASSERT(swift_res["data"]["ok"], "swift=1 padded reply remains valid JSON")
	var/list/plain_res = call_api(api, "discordbot", token, "fortress_summary", list(), "127.0.0.1:4000", "0")
	TEST_ASSERT(length(plain_res["raw"]) < 4200, "swift=0 leaves reply unpadded")

	// 3. fortress_summary exact keys & types.
	var/list/summary = swift_res["data"]["result"]
	for(var/key in list("name", "id", "title", "season", "year", "population", "players", "wealth", "stockpiles", "squads", "threats", "chronicle_recent"))
		TEST_ASSERT(key in summary, "fortress_summary includes key [key]")
	TEST_ASSERT(istext(summary["name"]) && istext(summary["title"]) && istext(summary["season"]), "fortress_summary text fields are strings")
	TEST_ASSERT(isnum(summary["year"]) && isnum(summary["population"]) && isnum(summary["players"]) && isnum(summary["wealth"]), "fortress_summary numeric fields are numbers")
	TEST_ASSERT(islist(summary["stockpiles"]) && islist(summary["squads"]) && islist(summary["threats"]) && islist(summary["chronicle_recent"]), "fortress_summary collection fields are lists")

	// 4. fortress_orders_list / post / cancel (authorized + unauthorized refusal).
	var/datum/embark_site/old_site = GLOB.embark_site
	var/datum/embark_site/test_site = new
	test_site.fortress_id = "deadbeef"
	test_site.fortress_name = "TestHold"
	test_site.owner = "ownerkey"
	test_site.roster = list("ownerkey", "memberkey")
	test_site.open_to_all = FALSE
	GLOB.embark_site = test_site
	var/old_role = CONFIG_GET(string/fortress_role)
	CONFIG_SET(string/fortress_role, "fort")

	var/datum/fortress_state/old_fort = GLOB.fortress
	var/datum/fortress_state/test_fort = new
	GLOB.fortress = test_fort

	var/mob/living/carbon/human/dwarf = null
	var/fail_msg = null
	try
		fail_msg = check_fortress_actions(api, token, test_site, test_fort)
	catch(var/exception/E)
		fail_msg = "Exception: [E]"
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.real_name == "Urist Viewtest")
			dwarf = H
			break
	if(dwarf)
		GLOB.dwarf_list -= dwarf
	GLOB.embark_site = old_site
	GLOB.fortress = old_fort
	CONFIG_SET(string/fortress_role, old_role)
	qdel(test_site)
	qdel(test_fort)
	qdel(api)
	if(fail_msg)
		return Fail(fail_msg)

	// 6. player_notice payload formatting & invalid kind rejection.
	for(var/kind in list("died", "hurt", "siege", "megabeast", "caravan", "order_filled", "restart"))
		var/list/payload = ps13_build_player_notice_payload("uristtest", kind, "<b>Alert</b>\nnow", "Boatmurdered")
		TEST_ASSERT(islist(payload), "notice kind [kind] produces valid payload")
		TEST_ASSERT_EQUAL(payload["ckey"], "uristtest", "notice payload preserves ckey")
		TEST_ASSERT_EQUAL(payload["kind"], kind, "notice payload preserves kind")
		TEST_ASSERT_EQUAL(payload["text"], "Alert now", "notice payload strips HTML and newlines")
		TEST_ASSERT_EQUAL(payload["land"], "Boatmurdered", "notice payload includes land")
	TEST_ASSERT(islist(ps13_build_player_notice_payload("d:123456789012345678", "siege", "Goblins!")), "notice payload accepts d:<DiscordID>")
	TEST_ASSERT(isnull(ps13_build_player_notice_payload("uristtest", "unknown_kind", "Nope")), "invalid notice kind rejected")
	TEST_ASSERT(isnull(ps13_build_player_notice_payload("BAD KEY!", "siege", "Nope")), "invalid ckey rejected")
	TEST_ASSERT(isnull(ps13_build_player_notice_payload("uristtest", "siege", "   ")), "empty notice text rejected")
	TEST_ASSERT_EQUAL(ps13_player_notice_url("http://127.0.0.1:55555/webhook/fortress///"), "http://127.0.0.1:55555/webhook/fortress/player_notice", "player_notice URL strips trailing slashes")

	// 7. d:<DiscordID> account-key helpers & fortress_store compatibility.
	TEST_ASSERT(is_discord_account_key("d:123456789012345678"), "valid 18-digit Discord account key accepted")
	TEST_ASSERT(!is_discord_account_key("d:012345678901234567"), "leading-zero Discord ID rejected")
	TEST_ASSERT(!is_discord_account_key("d:12345"), "short Discord ID rejected")
	TEST_ASSERT(!is_discord_account_key("uristtest"), "plain ckey is not a Discord account key")
	TEST_ASSERT(is_valid_fortress_account_key("uristtest") && is_valid_fortress_account_key("d:123456789012345678"), "valid ckey and d:<DiscordID> accepted")
	TEST_ASSERT(!is_valid_fortress_account_key("Bad Key!"), "invalid key rejected")

	var/datum/discord_link/linker = discord_link()
	var/list/old_links = linker.links
	linker.set_links(list("linkeduser" = "123456789012345678"))
	TEST_ASSERT_EQUAL(discord_link_resolve_ckey("d:123456789012345678"), "linkeduser", "d:<DiscordID> resolves to linked ckey")
	TEST_ASSERT_EQUAL(discord_link_resolve_ckey("d:999999999999999999"), "d:999999999999999999", "unlinked d:<DiscordID> stays intact")
	linker.links = old_links

	var/datum/fortress_record/rec = new
	var/rec_err = rec.from_list(list(
		"id" = "a1b2c3d4",
		"name" = "DiscordHold",
		"owner" = "d:123456789012345678",
		"members" = list("d:123456789012345678", "uristtest"),
		"whitelist" = list("d:987654321098765432"),
		"requests" = list("d:555555555555555555" = "2026-12-25 12:00"),
		"public" = FALSE,
		"site" = list(),
		"state" = FORTRESS_STATE_QUEUED,
	))
	TEST_ASSERT(isnull(rec_err), "fortress_record.from_list accepts d:<DiscordID> owner/members/whitelist/requests ([rec_err])")
	TEST_ASSERT(rec.is_member("d:123456789012345678") && rec.is_member("uristtest"), "fortress_record preserves both d:<DiscordID> and ckey membership")
	qdel(rec)

/datum/unit_test/discord_play_agent/proc/check_fortress_actions(datum/agent_api/ps13/api, token, datum/embark_site/test_site, datum/fortress_state/test_fort)
	var/list/outsider_list = call_api(api, "discordbot", token, "fortress_orders_list", list("ckey" = "outsider"))
	if(outsider_list["data"]["error"] != "refused")
		return "non-member cannot list private fortress orders"

	var/list/bad_ckey = call_api(api, "discordbot", token, "fortress_orders_list", list("ckey" = "BAD KEY!"))
	if(bad_ckey["data"]["error"] != "invalid_args")
		return "malformed ckey is rejected"

	var/list/posted = call_api(api, "discordbot", token, "fortress_orders_post", list(
		"ckey" = "ownerkey",
		"title" = "<b>Smelt iron</b>",
		"kind" = "smelt",
		"repeat" = TRUE,
		"condition" = "iron bars < 20",
	))
	if(!posted["data"]["ok"])
		return "owner can post a work order via Discord"
	var/order_id = posted["data"]["result"]["id"]
	var/list/order_row = posted["data"]["result"]["order"]
	for(var/key in list("id", "title", "kind", "status", "repeat", "condition", "author", "assigned"))
		if(!(key in order_row))
			return "order row includes key [key]"
	if(order_row["title"] != "Smelt iron")
		return "order title strips HTML tags (got '[order_row["title"]]')"
	if(order_row["kind"] != "smelt")
		return "order kind is preserved"
	if(order_row["status"] != "open")
		return "new order status is open"
	if(!order_row["repeat"])
		return "repeat flag is preserved"
	if(order_row["condition"] != "iron bars < 20")
		return "condition note round-trips (got '[order_row["condition"]]')"

	var/list/listed = call_api(api, "discordbot", token, "fortress_orders_list", list("ckey" = "memberkey"))
	if(!listed["data"]["ok"] || length(listed["data"]["result"]["orders"]) != 1)
		return "member can list posted order"

	var/list/unauth_cancel = call_api(api, "discordbot", token, "fortress_orders_cancel", list("ckey" = "memberkey", "id" = order_id))
	if(unauth_cancel["data"]["error"] != "refused")
		return "non-author member cannot cancel owner's order"

	var/list/cancelled = call_api(api, "discordbot", token, "fortress_orders_cancel", list("ckey" = "ownerkey", "id" = order_id))
	if(!cancelled["data"]["ok"] || !cancelled["data"]["result"]["cancelled"])
		return "owner can cancel order"
	if(cancelled["data"]["result"]["id"] != order_id)
		return "cancelled response echoes order id"

	var/list/missing_cancel = call_api(api, "discordbot", token, "fortress_orders_cancel", list("ckey" = "ownerkey", "id" = order_id))
	if(missing_cancel["data"]["error"] != "not_found")
		return "cancelling already-removed order returns not_found"

	// 5. discord_view chunking, radius clamping, and storey filtering.
	var/turf/T = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, T)
	dwarf.fortress_owner = "ownerkey"
	dwarf.real_name = "Urist Viewtest"
	dwarf.name = "Urist Viewtest"
	GLOB.dwarf_list += dwarf
	var/obj/item/ingot/surface_item = allocate(/obj/item/ingot, T)
	var/obj/item/ingot/deep_item = allocate(/obj/item/ingot, T)
	deep_item.set_storey(-1)

	var/list/dump = ps13_discord_view_dump(dwarf, 99)
	if(dump["profile"] != "ps13" || dump["hud"] != 0 || dump["storey"] != 0)
		return "view dump tags ps13 profile, hud=0, and center storey=0"
	var/list/reg = dump["region"]
	if((reg[3] - reg[1]) > 14 || (reg[4] - reg[2]) > 14)
		return "radius is clamped to <= 7 (max 15x15)"
	var/dump_text = json_encode(dump)
	if(!findtext(dump_text, "[surface_item.type]"))
		return "same-storey item is present in dump"
	var/surface_cell_count = 0
	for(var/list/cell in dump["cells"])
		if(cell[1] == T.x && cell[2] == T.y)
			surface_cell_count = length(cell[5])
	var/list/deep_dump = ps13_discord_view_dump(deep_item, 1)
	var/deep_cell_count = 0
	for(var/list/cell in deep_dump["cells"])
		if(cell[1] == T.x && cell[2] == T.y)
			deep_cell_count = length(cell[5])
	if(surface_cell_count < 2)
		return "surface view includes dwarf and surface item (got [surface_cell_count])"
	if(deep_cell_count != 1)
		return "rock-storey view hides surface dwarf and surface item (got [deep_cell_count])"

	var/list/view1 = call_api(api, "discordbot", token, "discord_view", list("ckey" = "ownerkey", "center" = "dwarf", "radius" = 2))
	if(!view1["data"]["ok"])
		return "discord_view part 1 succeeds"
	var/list/v1 = view1["data"]["result"]
	if(v1["part"] != 1 || !isnum(v1["view"]) || !isnum(v1["parts"]) || v1["parts"] < 1 || !istext(v1["text"]) || !length(v1["text"]))
		return "discord_view part 1 matches ViewPictures schema"
	if(v1["name"] != "Urist Viewtest")
		return "discord_view part 1 includes subject name"
	var/list/stale = call_api(api, "discordbot", token, "discord_view", list("ckey" = "ownerkey", "part" = 2, "view" = 99999))
	if(stale["data"]["error"] != "view_gone")
		return "wrong view id fails with view_gone"

	var/list/outsider_view = call_api(api, "discordbot", token, "discord_view", list("ckey" = "outsider", "center" = "dwarf"))
	if(outsider_view["data"]["error"] != "refused")
		return "non-member cannot request discord_view"
	return null
