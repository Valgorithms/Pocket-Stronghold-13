/// PS13 Browser / Discord Activity full-stack unit tests:
/// verifies /datum/discord_activity/ps13 registration, scope gating & rate limits,
/// icons/ + dwarfs/icons/ appearance table, Fortress Lobby (the Fortress Menu with its
/// parties, world map and chronicle, queued/running elsewhere handoffs),
/// Fortress Slot (private gate, absent fallback, transfer:1 claim/wake/spawn,
/// Dwarf AI protection, lifecycle/serverdata player counts, shutdown transfer),
/// multi-storey rendering (surface vs rock storey ground/darkness/visibility),
/// gameplay inputs, virtual TGUI (_Fortress), modal prompts, chat, sounds,
/// and multi-species moving limbs.
/datum/unit_test/discord_activity

/datum/unit_test/discord_activity/proc/call_api(datum/agent_api/ps13/api, agent_name, token, action, list/args = null)
	var/list/input = list(
		"agent_control" = "1",
		"agent" = agent_name,
		"token" = token,
		"action" = action,
	)
	if(islist(args))
		input["args"] = json_encode(args)
	var/raw = api.handle(input, "127.0.0.1:4000")
	return json_decode(raw)

/// Calls discord_watch and reassembles multi-part (>24KB) frames into a single decoded frame.
/datum/unit_test/discord_activity/proc/watch_frame(datum/agent_api/ps13/api, token, list/args)
	var/list/first = call_api(api, "web", token, "discord_watch", args)
	if(!first["ok"])
		return first
	var/list/res = first["result"]
	if(res["same"])
		return list("ok" = TRUE, "watch" = res["watch"], "same" = TRUE, "frame" = null)
	var/full_text = res["text"]
	var/parts = res["parts"] || 1
	var/watch_id = res["watch"]
	var/frame_id = res["frame"]
	for(var/p in 2 to parts)
		var/list/nxt = call_api(api, "web", token, "discord_watch", list(
			"discord" = args["discord"],
			"watch" = watch_id,
			"frame" = frame_id,
			"part" = p,
		))
		if(!nxt["ok"])
			return nxt
		full_text += nxt["result"]["text"]
	return list("ok" = TRUE, "watch" = watch_id, "parts" = parts, "frame" = json_decode(full_text))

/datum/unit_test/discord_activity/Run()
	var/datum/discord_activity/ps13/DA = discord_activity()
	TEST_ASSERT(istype(DA), "discord_activity() returns /datum/discord_activity/ps13")

	// 1. Agent API registration, scope enforcement, and watch/play rate limits.
	var/datum/agent_api/ps13/api = new
	var/watch_tok = "ps13watchplaytoken0123456789abcdefgh"
	var/bridge_tok = "ps13bridgeonlytok0123456789abcdefghi"
	TEST_ASSERT(api.configure("agent web [watch_tok] discord_watch,discord_play\nagent bot [bridge_tok] discord_bridge\n"), "discord_watch/discord_play agent config loads")
	var/datum/agent_identity/web_id = api.agents["web"]
	TEST_ASSERT_EQUAL(api.rate_limit_for(web_id), 500, "discord_watch/play agents get 500 rpm rate limit")
	var/list/no_watch = call_api(api, "bot", bridge_tok, "discord_watch", list("discord" = "111111111111111111"))
	TEST_ASSERT_EQUAL(no_watch["error"], "forbidden", "discord_bridge-only agent cannot call discord_watch")
	var/list/no_play = call_api(api, "bot", bridge_tok, "discord_play", list("discord" = "111111111111111111", "watch" = 1, "op" = "start"))
	TEST_ASSERT_EQUAL(no_play["error"], "forbidden", "discord_bridge-only agent cannot call discord_play")

	// 2. Appearance table accepts both icons/ and dwarfs/icons/ as source paths.
	var/datum/discord_appearance_table/ps13/tab = DA.new_appearance_table()
	TEST_ASSERT(istype(tab), "new_appearance_table() returns /datum/discord_appearance_table/ps13")
	var/i_base = tab.icon_index('icons/effects/alphacolors.dmi')
	var/i_dwarf = tab.icon_index('dwarfs/icons/effects/limb_masks_dwarf.dmi')
	TEST_ASSERT(i_base && tab.icon_rows[i_base]["source"] == "icons/effects/alphacolors.dmi", "icons/ path emitted as source")
	TEST_ASSERT(i_dwarf && tab.icon_rows[i_dwarf]["source"] == "dwarfs/icons/effects/limb_masks_dwarf.dmi", "dwarfs/icons/ path emitted as source")
	TEST_ASSERT_EQUAL(tab.runtime_icons, 0, "standard icons/ and dwarfs/icons/ do not trigger base64 export")
	qdel(tab)

	// Save global state so lobby & fortress slot tests clean up cleanly even on failure.
	var/old_role = CONFIG_GET(string/fortress_role)
	var/datum/embark_site/old_site = GLOB.embark_site
	var/datum/fortress_state/old_fort = GLOB.fortress
	var/datum/fortress_store/old_store = GLOB.fortress_store
	var/datum/fortress_world/old_world = GLOB.fortress_world
	var/list/old_watches = DA.watches ? DA.watches.Copy() : list()
	var/list/old_returned = DA.returned_to_lobby ? DA.returned_to_lobby.Copy() : list()
	var/list/old_pending = DA.pending_transfers ? DA.pending_transfers.Copy() : list()
	var/old_limbs_until = DA.limbs_watched_until
	DA.watches = list()
	DA.returned_to_lobby = list()
	DA.pending_transfers = list()

	var/fail_msg = null
	try
		fail_msg = check_lobby_flow(DA, api, watch_tok)
		for(var/did in DA.watches.Copy())
			var/datum/discord_watch/LW = DA.watches[did]
			if(LW)
				DA.on_watch_reaped(LW)
			DA.watches -= did
		if(!fail_msg)
			fail_msg = check_fortress_flow(DA, api, watch_tok)
			for(var/did in DA.watches.Copy())
				var/datum/discord_watch/FW = DA.watches[did]
				if(FW)
					DA.on_watch_reaped(FW)
				DA.watches -= did
		if(!fail_msg)
			fail_msg = check_storey_tgui_limbs(DA, api, watch_tok)
	catch(var/exception/E)
		fail_msg = "Exception: [E]"

	// Clean up any remaining test watches and restore globals.
	for(var/did in DA.watches.Copy())
		var/datum/discord_watch/W = DA.watches[did]
		if(W)
			DA.on_watch_reaped(W)
		DA.watches -= did
	DA.watches = old_watches
	DA.returned_to_lobby = old_returned
	DA.pending_transfers = old_pending
	DA.limbs_watched_until = old_limbs_until
	CONFIG_SET(string/fortress_role, old_role)
	GLOB.embark_site = old_site
	GLOB.fortress = old_fort
	GLOB.fortress_store = old_store
	GLOB.fortress_world = old_world
	qdel(api)

	if(fail_msg)
		return Fail(fail_msg)

/datum/unit_test/discord_activity/proc/check_lobby_flow(datum/discord_activity/ps13/DA, datum/agent_api/ps13/api, token)
	CONFIG_SET(string/fortress_role, "lobby")
	var/datum/fortress_store/test_store = new
	test_store.root = "data/unit_test_browser_lobby_[rand(10000, 99999)]/"
	test_store.max_running = 2
	test_store.records = list()
	GLOB.fortress_store = test_store

	var/datum/world_params/wparams = new
	wparams.set_size(33)
	var/datum/fortress_world/test_world = null
	for(var/seed in 4242 to 4249)
		var/datum/fortress_world/cand = new
		if(!cand.generate(wparams, seed))
			test_world = cand
			break
		qdel(cand)
	qdel(wparams)
	if(!test_world)
		qdel(test_store)
		return "could not generate test fortress world"
	GLOB.fortress_world = test_world

	var/datum/fortress_record/rec = new
	rec.store = test_store
	rec.id = "deadbeef"
	rec.name = "BrowserHold"
	rec.owner = "ownerckey"
	rec.members = list("ownerckey")
	rec.open_to_all = TRUE
	rec.state = FORTRESS_STATE_QUEUED
	rec.slot = 0
	test_store.records[rec.id] = rec

	. = run_lobby_flow(DA, api, token, rec)
	qdel(rec)
	qdel(test_store)
	qdel(test_world)

/// Clicks action in the browser player's virtual tgui window, as the page sends it.
/datum/unit_test/discord_activity/proc/click_window(datum/agent_api/ps13/api, token, datum/discord_watch/W, wid, action, list/params = list())
	return call_api(api, "web", token, "discord_play", list(
		"discord" = W.discord_id,
		"watch" = W.id,
		"op" = "input",
		"inputs" = list(list(
			"do" = "link",
			"window" = wid,
			"href" = "byond://?tgui=1&window_id=[wid]&type=act/[action]&payload=[url_encode(json_encode(params))]",
		)),
	))

/// What a browser player meets in the lobby. Returns what went wrong, or null.
/datum/unit_test/discord_activity/proc/run_lobby_flow(datum/discord_activity/ps13/DA, datum/agent_api/ps13/api, token, datum/fortress_record/rec)
	var/did = "222222222222222222"
	var/key = "d:[did]"
	var/list/w1 = watch_frame(api, token, list("discord" = did))
	if(!w1["ok"])
		return "lobby discord_watch failed: [json_encode(w1)]"
	var/watch_id = w1["watch"]
	if(!w1["frame"]["playing"])
		return "lobby watch should auto-start playing=1"
	var/datum/discord_watch/ps13/W = DA.watches[did]
	var/mob/dead/new_player/discord/player = W?.target_mob()
	if(!istype(W) || W.account_key != key || !istype(player))
		return "lobby watch should bind /mob/dead/new_player/discord with d:<id> account_key"

	// Behind the menu is the lobby screen: the title picture and the Play board, inside the page's view.
	var/list/screen = w1["frame"]["screen"]
	var/datum/hud/new_player/lobby_hud = player.hud_used
	var/atom/movable/screen/lobby/title/title = istype(lobby_hud) ? locate() in lobby_hud.static_inventory : null
	var/atom/movable/screen/lobby/button/play/play = istype(lobby_hud) ? locate() in lobby_hud.static_inventory : null
	if(!title || !play || length(screen) != 2)
		return "lobby watch should show the title picture and the Play board (got [json_encode(screen)])"

	// The Fortress Menu opens by itself, in a window the page can show.
	var/wid
	for(var/id in W.modern_uis)
		var/datum/tgui/tui = W.modern_uis[id]
		if(tui?.interface == "_FortressMenu")
			wid = id
	if(!wid || !(wid in w1["frame"]["play"]?["pages"]))
		return "lobby watch should open the Fortress Menu"
	var/datum/fortress_menu/menu = player.fortress_menu
	var/list/page = W.pages[wid]
	var/list/iface = json_decode(page[7])["payload"]["config"]["interface"]
	if(!islist(iface) || iface["name"] != "_FortressMenu" || iface["layout"] != "default")
		return "virtual TGUI config.interface must be PS13 object {name, layout}"
	if(!findtext(page[5], "location.hostname === ''") && !findtext(page[5], "react-root"))
		return "virtual TGUI shell must be present"

	// Closed, a click on the Play board opens it again.
	var/datum/tgui/first_menu = W.modern_uis[wid]
	first_menu.close(can_be_suspended = FALSE)
	if(SStgui.get_open_ui(player, menu))
		return "the Fortress Menu should close"
	call_api(api, "web", token, "discord_play", list("discord" = did, "watch" = watch_id, "op" = "input", "inputs" = list(list("do" = "click", "id" = W.register_thing(play)))))
	if(!SStgui.get_open_ui(player, menu))
		return "a click on the Play board should open the Fortress Menu"
	wid = null
	for(var/id in W.modern_uis)
		var/datum/tgui/tui = W.modern_uis[id]
		if(tui?.interface == "_FortressMenu")
			wid = id

	// Inviting somebody makes a party; it can be left again.
	var/friend_did = "444444444444444444"
	var/friend_key = "d:[friend_did]"
	if(!watch_frame(api, token, list("discord" = friend_did))["ok"])
		return "a second player should get into the lobby"
	var/list/invited = click_window(api, token, W, wid, "party_invite", list("key" = friend_key))
	var/datum/fortress_party/party = fortress_party_of(key)
	if(!invited["ok"] || !party?.invite_open(friend_key))
		return "party_invite should make a party with an invite ([json_encode(invited)])"
	click_window(api, token, W, wid, "party_leave")
	if(fortress_party_of(key))
		return "party_leave should leave the party"

	// The world map, and a fortress's own page with its chronicle.
	click_window(api, token, W, wid, "hub_page", list("page" = "world"))
	if(menu.page != "world" || !islist(menu.ui_static_data(player)["map"]))
		return "the World page should open with the map"
	click_window(api, token, W, wid, "open", list("id" = rec.id))
	var/list/shown = menu.ui_data(player)["fortress"]
	if(menu.page != "fortresses" || shown?["id"] != rec.id || !islist(shown["chronicle"]) || shown["roster"])
		return "a fortress's own page should open with its chronicle, and its roster only for its members"
	click_window(api, token, W, wid, "hub_page", list("page" = "hosting"))
	if(menu.page == "hosting")
		return "only the host may open Hosting"

	// Go to a queued fortress -> marks waiting_fortress_id; when slot starts, next watch poll returns elsewhere:"2002".
	click_window(api, token, W, wid, "go", list("id" = rec.id))
	if(W.waiting_fortress_id != rec.id)
		return "going to a queued fortress should set waiting_fortress_id"
	rec.state = FORTRESS_STATE_RUNNING
	rec.slot = 2002
	var/list/redirect = call_api(api, "web", token, "discord_watch", list("discord" = did, "watch" = watch_id))
	if(redirect["ok"] || redirect["error"] != "elsewhere" || redirect["detail"] != "2002")
		return "running fortress handoff should fail with elsewhere 2002 (got [json_encode(redirect)])"

	// Waking retry regression: fresh lobby watch without transfer re-emits elsewhere 2002.
	var/list/retry_redirect = call_api(api, "web", token, "discord_watch", list("discord" = did))
	if(retry_redirect["ok"] || retry_redirect["error"] != "elsewhere" || retry_redirect["detail"] != "2002")
		return "waking retry on lobby should preserve pending transfer elsewhere 2002 (got [json_encode(retry_redirect)])"

	// Return to Lobby (transfer: 1 on lobby) clears pending_transfers and opens Lobby cleanly.
	var/list/back_to_lobby = watch_frame(api, token, list("discord" = did, "transfer" = 1))
	if(!back_to_lobby["ok"] || !back_to_lobby["frame"]?["playing"])
		return "transfer:1 back to lobby should clear pending transfer and enter lobby (got [json_encode(back_to_lobby)])"
	return null

/datum/unit_test/discord_activity/proc/check_fortress_flow(datum/discord_activity/ps13/DA, datum/agent_api/ps13/api, token)
	CONFIG_SET(string/fortress_role, "fort")
	var/datum/embark_site/test_site = new
	test_site.fortress_id = "cafe1234"
	test_site.fortress_name = "Copperdeep"
	test_site.owner = "ownerckey"
	test_site.roster = list("ownerckey", "d:333333333333333333")
	test_site.open_to_all = FALSE
	test_site.lobby_port = 2001
	GLOB.embark_site = test_site

	var/datum/fortress_state/test_fort = new
	GLOB.fortress = test_fort

	// Outsider refused on private fortress slot.
	var/list/denied = call_api(api, "web", token, "discord_watch", list("discord" = "999999999999999999", "transfer" = 1))
	if(denied["ok"] || denied["error"] != "refused")
		qdel(test_site)
		qdel(test_fort)
		return "private fortress slot must refuse non-member (got [json_encode(denied)])"

	// Member without transfer/new and no living dwarf gets absent (so proxy falls through to lobby).
	var/did = "333333333333333333"
	var/list/absent = call_api(api, "web", token, "discord_watch", list("discord" = did))
	if(absent["ok"] || absent["error"] != "absent")
		qdel(test_site)
		qdel(test_fort)
		return "fortress slot without transfer/new and no dwarf should return absent (got [json_encode(absent)])"

	// Create an unclaimed sleeping embark dwarf so transfer:1 claims, wakes, and rekeys it.
	var/turf/T = run_loc_floor_bottom_left
	var/mob/living/carbon/human/embark_dwarf = allocate(/mob/living/carbon/human, T)
	embark_dwarf.set_species(/datum/species/dwarf)
	embark_dwarf.fortress_profession = "Miner"
	embark_dwarf.real_name = "Urist Browser"
	embark_dwarf.name = "Urist Browser"
	fortress_put_to_sleep(embark_dwarf)
	var/old_member_key = fortress_member_key(embark_dwarf)
	test_fort.work_overrides[old_member_key] = list("mine" = TRUE)

	var/list/entered = watch_frame(api, token, list("discord" = did, "transfer" = 1))
	if(!entered["ok"])
		qdel(test_site)
		qdel(test_fort)
		return "fortress slot transfer:1 should claim dwarf and succeed (got [json_encode(entered)])"
	var/watch_id = entered["watch"]
	var/list/frame = entered["frame"]
	if(!frame["playing"])
		qdel(test_site)
		qdel(test_fort)
		return "transfer:1 should start playing=1 immediately"
	if(embark_dwarf.fortress_owner != "d:[did]" || HAS_TRAIT(embark_dwarf, TRAIT_KNOCKEDOUT))
		qdel(test_site)
		qdel(test_fort)
		return "transfer:1 should assign fortress_owner and wake dwarf"
	if(!islist(test_fort.work_overrides["d:[did]"]) || (old_member_key in test_fort.work_overrides))
		qdel(test_site)
		qdel(test_fort)
		return "claiming an unclaimed dwarf must rekey fortress records via rekey_fortress_member()"

	// Dwarf AI must NOT hijack or sleep an actively played browser dwarf.
	if(fortress_dwarf_free(embark_dwarf) || dwarf_ai_take(embark_dwarf))
		qdel(test_site)
		qdel(test_fort)
		return "Dwarf AI must not take or consider free an actively browser-played dwarf"
	test_fort.check_dwarf_ai()
	if(embark_dwarf.ai_controller || HAS_TRAIT(embark_dwarf, TRAIT_KNOCKEDOUT))
		qdel(test_site)
		qdel(test_fort)
		return "check_dwarf_ai() must leave active browser dwarf awake and player-controlled"

	// Status snapshot includes PS13 world/fortress/storey/thirst/hunger/blood/stamina fields.
	var/list/status = frame["play"]?["status"]
	for(var/k in list("world", "storey", "storey_name", "fortress", "profession", "thirst", "hunger", "blood", "stamina"))
		if(!(k in status))
			qdel(test_site)
			qdel(test_fort)
			return "play.status missing expected key [k]"
	if(status["fortress"] != "Copperdeep")
		qdel(test_site)
		qdel(test_fort)
		return "play.status.fortress mismatch (got [status["fortress"]])"

	// Lifecycle client count & lobby_stop_occupied count browser players (prevents premature parking).
	// The 1 more is the host's own request, which the core counts and this game must not.
	var/list/lc_state = list("clients" = length(GLOB.clients) + 1)
	var/datum/host_lifecycle/ps13/LC = host_lifecycle()
	LC.status_extra(lc_state)
	if(lc_state["clients"] != length(GLOB.clients) + ps13_discord_playing_count() || lc_state["browser_clients"] < 1 || !LC.lobby_stop_occupied(TRUE))
		qdel(test_site)
		qdel(test_fort)
		return "host_lifecycle must count active browser players in clients and lobby_stop_occupied"
	if(!("d:[did]" in ps13_discord_player_keys()))
		qdel(test_site)
		qdel(test_fort)
		return "ps13_discord_player_keys() must include active browser player"

	// A page left in a hidden tab loses its view after a while. Its player isn't here then, and plays on once the page asks again.
	var/datum/discord_watch/left = DA.watches[did]
	left.last_seen = world.time - DA.idle_timeout - 1
	var/gone = ps13_discord_playing_count()
	var/list/lost = call_api(api, "web", token, "discord_watch", list("discord" = did, "watch" = watch_id))
	var/list/again = watch_frame(api, token, list("discord" = did))
	if(gone || lost["error"] != "watch_gone" || !again["frame"]?["playing"] || ps13_discord_playing_count() != 1 || HAS_TRAIT(embark_dwarf, TRAIT_KNOCKEDOUT))
		qdel(test_site)
		qdel(test_fort)
		return "a page that comes back should play on (counted [gone] while away, got [json_encode(lost)], playing [again["frame"]?["playing"]])"
	watch_id = again["watch"]

	// Say, press, chat capture & sound capture work cleanly.
	to_chat(embark_dwarf, span_notice("Strike the earth!"))
	playsound(T, 'sound/effects/rustle1.ogg', 50, FALSE)
	var/list/inp = call_api(api, "web", token, "discord_play", list(
		"discord" = did,
		"watch" = watch_id,
		"op" = "input",
		"inputs" = list(
			list("do" = "press", "key" = "harm"),
			list("do" = "say", "text" = "Rock and stone"),
		),
	))
	if(!inp["ok"] || embark_dwarf.a_intent != INTENT_HARM)
		qdel(test_site)
		qdel(test_fort)
		return "press harm and say should apply cleanly"
	var/datum/discord_watch/ps13/W = DA.watches[did]
	var/saw_chat = FALSE
	for(var/list/line in W.lines)
		if(findtext(line[2], "Strike the earth!"))
			saw_chat = TRUE
			break
	if(!saw_chat)
		qdel(test_site)
		qdel(test_fort)
		return "to_chat must be captured into browser watch lines"
	if(!length(W.heard))
		qdel(test_site)
		qdel(test_fort)
		return "playsound must be captured into browser watch heard sounds"

	var/trouble = check_walk_to(DA, W, embark_dwarf, T) || check_side_tabs(DA, W, embark_dwarf) || check_place(DA, W, embark_dwarf, T) || check_rest(DA, W, embark_dwarf) || check_trade(DA, W, embark_dwarf, T) || check_seat_speech_death(DA, W, embark_dwarf, T)
	if(trouble)
		qdel(test_site)
		qdel(test_fort)
		return trouble

	// Shutdown / transfer_all redirects active browser watchers back to lobby port.
	ps13_discord_transfer_all("2001", "Shutting down")
	var/list/back = call_api(api, "web", token, "discord_watch", list("discord" = did, "watch" = watch_id))
	if(back["ok"] || back["error"] != "elsewhere" || back["detail"] != "2001")
		qdel(test_site)
		qdel(test_fort)
		return "ps13_discord_transfer_all should emit elsewhere 2001 (got [json_encode(back)])"

	qdel(embark_dwarf) // its body would show its limbs to the next watcher
	qdel(test_site)
	qdel(test_fort)
	return null

/// Waits until the page's walk is over.
/datum/unit_test/discord_activity/proc/walk_out(datum/discord_watch/ps13/W)
	var/give_up = world.time + 15 SECONDS
	while(W.walking && world.time < give_up)
		sleep(world.tick_lag)

/// Walking to a clicked place, round what is in the way, and the doors a player on the page opens.
/datum/unit_test/discord_activity/proc/check_walk_to(datum/discord_activity/ps13/DA, datum/discord_watch/ps13/W, mob/living/carbon/human/dwarf, turf/T)
	var/turf/far = locate(T.x + 3, T.y, T.z)
	dwarf.a_intent = INTENT_HELP
	dwarf.forceMove(T)
	if(!DA.offers_walk_to(W, dwarf, far) || DA.offers_walk_to(W, dwarf, dwarf))
		return "the menu should offer to walk to a tile, and not to oneself"
	var/obj/structure/closet/crate/crate = allocate(/obj/structure/closet/crate, locate(T.x + 1, T.y, T.z))
	DA.apply_play_input(W, dwarf, list("do" = "click", "button" = "left", "x" = far.x, "y" = far.y))
	if(!W.walk_routed || !length(W.route))
		return "a plain click on far ground should start a walk"
	walk_out(W)
	if(dwarf.loc != far || W.route || W.walk_routed)
		return "the walk should go round a crate and end at the clicked tile (ended at [dwarf.x - T.x],[dwarf.y - T.y] of 3,0)"
	qdel(crate)

	DA.apply_play_input(W, dwarf, list("do" = "walkto", "x" = T.x, "y" = T.y))
	W.steer(NORTH, DA)
	if(W.walk_routed || W.route)
		return "a held walking key should take over from a walk to a clicked tile"
	W.steer(0, DA)
	walk_out(W)

	dwarf.forceMove(T)
	DA.apply_play_input(W, dwarf, list("do" = "walk", "dir" = EAST, "steps" = 2))
	if(!DA.is_occupied(W, dwarf))
		return "a typed walk should be something the page can wait for"
	walk_out(W)
	if(dwarf.x != T.x + 2 || dwarf.y != T.y || DA.is_occupied(W, dwarf))
		return "a typed walk should end after its steps (ended at [dwarf.x - T.x],[dwarf.y - T.y] of 2,0)"
	W.steer(WEST, DA, 2)
	dwarf.adjustBruteLoss(5)
	walk_out(W)
	if(dwarf.x == T.x)
		return "a typed walk should end when the dwarf gets hurt"
	dwarf.adjustBruteLoss(-5)

	dwarf.forceMove(T)
	dwarf.a_intent = INTENT_HARM
	if(DA.click_walks(W, dwarf, far))
		return "a click to fight should not walk"
	dwarf.a_intent = INTENT_HELP
	if(DA.click_walks(W, dwarf, locate(T.x + 1, T.y, T.z)))
		return "a click on ground in reach should stay a click"

	var/obj/structure/mineral_door/door = allocate(/obj/structure/mineral_door, locate(T.x + 1, T.y, T.z))
	INVOKE_ASYNC(door, TYPE_PROC_REF(/obj/structure/mineral_door, TryToSwitchState), dwarf)
	if(!door.isSwitchingStates)
		return "a player on the page should open doors by walking into them"
	qdel(door)
	return null

/// The place in words: a zone, the ways on from it, and walking to one of them.
/datum/unit_test/discord_activity/proc/check_place(datum/discord_activity/ps13/DA, datum/discord_watch/ps13/W, mob/living/carbon/human/dwarf, turf/T)
	dwarf.forceMove(T)
	dwarf.a_intent = INTENT_HELP
	var/obj/structure/mineral_door/door = allocate(/obj/structure/mineral_door, locate(T.x + 2, T.y, T.z))
	var/datum/stockpile/hall = GLOB.fortress.add_stockpile("Test Taproom", FORTRESS_TAVERN, T.x, T.y, T.z, 1, 1)
	if(!istype(hall))
		return "the test tavern could not be made: [hall]"
	W.near = alist()
	W.near[door] = 1
	var/list/place = DA.page_place(W, dwarf)
	if(place?["name"] != "Test Taproom" || !findtext(place["text"], "tavern"))
		return "a dwarf in a tavern should be told so (told [json_encode(place)])"
	var/list/ways = place["ways"]
	if(length(ways) != 1 || !findtext(ways[1][2], "to the east"))
		return "the door in sight should be the one way on (told [json_encode(ways)])"
	if(DA.page_way(W, dwarf, "no such way"))
		return "a way that is not there should lead nowhere"
	dwarf.forceMove(door.loc)
	if(DA.page_place(W, dwarf) != FALSE)
		return "a doorway should be part of neither room beside it"
	qdel(door)

	var/turf/off = locate(T.x + 3, T.y, T.z)
	dwarf.forceMove(off)
	GLOB.fortress.plan_look(off, 0, 7, 7)
	place = DA.page_place(W, dwarf)
	ways = place["ways"]
	if(place["name"] == "Test Taproom" || length(ways) != 1 || !findtext(ways[1][2], "3 paces west"))
		return "a zone near by on seen ground should be a way on (told [json_encode(place)])"
	if(!DA.page_way(W, dwarf, ways[1][1]))
		return "choosing a way should start the walk"
	walk_out(W)
	if(dwarf.loc != T)
		return "the walk should end in the tavern (ended at [dwarf.x - T.x],[dwarf.y - T.y])"

	var/obj/structure/closet/crate/crate = allocate(/obj/structure/closet/crate, locate(T.x + 1, T.y, T.z))
	var/list/told = list()
	W.ground_due = 0
	DA.add_ground_news(W, dwarf, told)
	var/list/ground = told["ground"]
	if(!length(ground?["id"]) || !findtext(ground["seen"], "[T.x],[T.y].") || !findtext(ground["seen"], "[T.x + 1],[T.y]#"))
		return "the map should hear of the ground in sight and of what stands in the way (told [json_encode(told)])"
	qdel(crate)
	told = list()
	W.ground_due = 0
	DA.add_ground_news(W, dwarf, told)
	if(told["ground"]?["seen"] != "[T.x + 1],[T.y].")
		return "the map should hear of what changed, and no more (told [json_encode(told)])"
	DA.apply_play_input(W, dwarf, list("do" = "walkto", "x" = off.x, "y" = off.y, "storey" = 0))
	walk_out(W)
	if(dwarf.loc != off)
		return "a walk over the map should end where it was sent (ended at [dwarf.x - T.x],[dwarf.y - T.y] of 3,0)"
	W.near = null
	GLOB.fortress.remove_stockpile(hall)
	return null

/// The page with side tabs: what the tabs show, and that a choice on one is checked before it is done.
/datum/unit_test/discord_activity/proc/check_side_tabs(datum/discord_activity/ps13/DA, datum/discord_watch/ps13/W, mob/living/carbon/human/dwarf)
	DA.page_input(W, dwarf, list("do" = "panel", "panel" = "bag"))
	var/list/state = list()
	if(!DA.add_page_news(W, dwarf, state) || !length(state["frame"]?["tabs"]) || !length(state["panel"]?["blocks"]))
		return "an open tab should be told with the frame (got [json_encode(state)])"
	for(var/list/tab as anything in state["frame"]["tabs"])
		if(!length(DA.page_panel(W, dwarf, tab["id"])))
			return "the tab [tab["name"]] should show something"

	DA.page_input(W, dwarf, list("do" = "set", "part" = "aim", "value" = BODY_ZONE_L_LEG))
	DA.page_input(W, dwarf, list("do" = "set", "part" = "intent", "value" = INTENT_GRAB))
	if(dwarf.zone_selected != BODY_ZONE_L_LEG || dwarf.a_intent != INTENT_GRAB)
		return "the fight tab should set the aim and the intent"
	if(DA.page_input(W, dwarf, list("do" = "set", "part" = "aim", "value" = "tail")) || DA.page_input(W, dwarf, list("do" = "set", "part" = "intent", "value" = "kill")) || DA.page_input(W, dwarf, list("do" = "set", "part" = "wear", "value" = "somewhere")))
		return "a choice the page doesn't offer should be refused"
	DA.page_input(W, dwarf, list("do" = "set", "part" = "intent", "value" = INTENT_HELP))

	var/obj/item/clothing/shoes/leather_boots/shoes = new(dwarf)
	dwarf.dropItemToGround(dwarf.shoes)
	dwarf.drop_all_held_items()
	dwarf.equip_to_slot_if_possible(shoes, ITEM_SLOT_FEET)
	DA.page_input(W, dwarf, list("do" = "set", "part" = "wear", "value" = ITEM_SLOT_FEET))
	if(dwarf.shoes || !(shoes in dwarf.held_items))
		return "a click on worn boots should take them in hand"
	DA.page_input(W, dwarf, list("do" = "set", "part" = "wear", "value" = ITEM_SLOT_FEET))
	if(dwarf.shoes != shoes)
		return "and a click on their empty place should put them on"
	var/list/free = DA.page_bag(W, dwarf)[1]["free"]
	if(length(free) != 2)
		return "the bag tab should name both empty hands (got [json_encode(free)])"
	DA.apply_play_input(W, dwarf, list("do" = "drag", "id" = W.menu_id(shoes), "to" = free[2]))
	if(dwarf.shoes || dwarf.held_items[2] != shoes || length(DA.page_bag(W, dwarf)[1]["free"]) != 1)
		return "a drag of worn boots onto an empty hand should take them into it"
	DA.page_input(W, dwarf, list("do" = "set", "part" = "wear", "value" = ITEM_SLOT_FEET))

	// A click on a worn thing uses what is in hand on it, and its menu and Shift reach it too.
	var/obj/item/storage/satchel/satchel = new(dwarf)
	dwarf.dropItemToGround(dwarf.back)
	dwarf.equip_to_slot_if_possible(satchel, ITEM_SLOT_BACK)
	var/obj/item/kitchen/knife/tucked = new(dwarf)
	dwarf.put_in_active_hand(tucked)
	var/hands = 0
	var/on_back
	for(var/list/row as anything in DA.page_worn(W, dwarf))
		if(row[1] == ITEM_SLOT_BACK)
			on_back = row[5]?[1]
		hands += row[7]
	if(on_back != W.menu_id(satchel))
		return "the slot of a worn satchel should name it for clicks (got [on_back])"
	if(hands != 3)
		return "the worn tab should tell the hands from the slots, and which one is in use"
	var/list/menu = DA.build_menu_things(W, dwarf, list("id" = W.menu_id(satchel)))
	if(!length(menu) || menu[1]["id"] != W.menu_id(satchel) || !menu[1]["commands"]["examinate"])
		return "a worn satchel should have a menu (got [json_encode(menu)])"
	dwarf.next_click = 0
	dwarf.next_move = 0
	DA.apply_play_input(W, dwarf, list("do" = "click", "id" = W.menu_id(satchel), "button" = "left"))
	if(tucked.loc != satchel)
		return "a click on a worn satchel with a knife in hand should put the knife in"
	dwarf.next_click = 0
	var/lines = W.serial
	DA.apply_play_input(W, dwarf, list("do" = "click", "id" = W.menu_id(satchel), "button" = "left", "shift" = 1))
	if(W.serial == lines || dwarf.back != satchel)
		return "Shift+click on a worn satchel should examine it"
	qdel(satchel)
	qdel(shoes)

	var/obj/item/kitchen/knife/knife = new(dwarf)
	dwarf.put_in_active_hand(knife)
	var/list/carried = DA.page_carried(W, dwarf)
	if(carried["hands"][1] != W.menu_id(knife) || carried["hands"][2] || carried["things"][1][3] != "hand")
		return "what is carried should start with the active hand (got [json_encode(carried)])"
	qdel(knife)

	for(var/list/group as anything in DA.page_dances(W, dwarf)["groups"])
		for(var/dance in group[3])
			if(!length(DA.page_dances(W, dwarf, dance)?["steps"]))
				return "the dance [dance] should have steps for its preview"
	if(DA.page_dances(W, dwarf, "no such dance"))
		return "an unknown dance has no preview"
	DA.page_input(W, dwarf, list("do" = "panel", "panel" = null))
	return null

/// Leaving a dwarf and coming back: the note taken, what is told of it once, danger, and that a save keeps it.
/datum/unit_test/discord_activity/proc/check_rest(datum/discord_activity/ps13/DA, datum/discord_watch/ps13/W, mob/living/carbon/human/dwarf)
	var/datum/fortress_state/fort = GLOB.fortress
	dwarf.note_leaving()
	if(!islist(dwarf.left_as) || length(DA.page_recap(W, dwarf)))
		return "somebody who comes straight back should be told nothing"
	dwarf.note_leaving()
	if(json_encode(SSworld_save.save_dwarf(dwarf)["left_as"]) != json_encode(dwarf.left_as))
		return "a save should keep how the dwarf was left"
	dwarf.left_as["at"] = world.realtime - 3 HOURS
	dwarf.left_as["season"] = "no season"
	dwarf.left_as["things"] += "lost ring"
	for(var/i in 1 to 6)
		fort.add_chronicle("Test event [i].")
	var/list/told = DA.page_recap(W, dwarf)
	var/words = jointext(told, " ")
	if(!findtext(words, "about 3 hours") || !findtext(words, "It is [season_name(fort.calendar_season())] now.") || !findtext(words, "Not on you any more: lost ring."))
		return "the story should open with what changed (got [json_encode(told)])"
	if(!findtext(words, "Test event 6.") || findtext(words, "Test event 2.") || !findtext(words, "6 new lines"))
		return "the latest lines of the chronicle should be told, and how many there are (got [json_encode(told)])"
	if(dwarf.left_as || DA.page_recap(W, dwarf))
		return "what happened should be told once"
	if(DA.page_risk(W, dwarf))
		return "a safe dwarf should be let go at once (got [DA.page_risk(W, dwarf)])"
	var/fed = dwarf.nutrition
	dwarf.nutrition = 1
	if(!DA.page_risk(W, dwarf))
		return "a starving dwarf's player should be warned before they leave"
	dwarf.nutrition = fed
	DA.page_input(W, dwarf, list("do" = "set", "part" = "sleep", "value" = 1))
	if(!dwarf.IsSleeping())
		return "the Rest tab should put the dwarf to sleep"
	dwarf.SetSleeping(0)
	return null

/// Trading with another player: both sides are shown, and all of it changes hands or nothing.
/datum/unit_test/discord_activity/proc/check_trade(datum/discord_activity/ps13/DA, datum/discord_watch/ps13/W, mob/living/carbon/human/dwarf, turf/T)
	var/datum/core_hooks/hooks = core_hooks()
	var/mob/living/carbon/human/other = allocate(/mob/living/carbon/human, get_step(dwarf, EAST))
	if(!hooks.trade_refusal(dwarf, other))
		return "nobody should trade with somebody no player is in"
	dwarf.drop_all_held_items()
	var/obj/item/storage/satchel/bag = allocate(/obj/item/storage/satchel, T)
	var/obj/item/pickaxe/pick = allocate(/obj/item/pickaxe, T)
	var/obj/item/stack/sheet/planks/planks = allocate(/obj/item/stack/sheet/planks, T, 4)
	var/obj/item/kitchen/knife/knife = allocate(/obj/item/kitchen/knife, T)
	dwarf.put_in_hands(pick)
	other.equip_to_slot_or_del(bag, ITEM_SLOT_BACK)
	SEND_SIGNAL(bag, COMSIG_TRY_STORAGE_INSERT, planks, null, TRUE, TRUE)
	SEND_SIGNAL(bag, COMSIG_TRY_STORAGE_INSERT, knife, null, TRUE, TRUE)
	var/list/goods = hooks.trade_goods(other)
	if(!(planks in goods) || !(knife in goods) || (bag in goods))
		return "what is in a worn bag can be traded, and the bag only once it is taken off (got [json_encode(goods)])"
	if(hooks.trade_name(planks) != "4 [planks.name]")
		return "a trade should say how many there are (got [hooks.trade_name(planks)])"
	if(!hooks.trade_take(other, planks) || planks.loc || !hooks.trade_take(dwarf, pick) || pick.loc)
		return "a trade should take things from a bag and from a hand"
	hooks.trade_give(dwarf, planks)
	hooks.trade_give(other, pick)
	if(!(planks in dwarf.held_items) || !(pick in other.held_items) || (planks.item_flags & IN_STORAGE))
		return "a trade should put things into the hands (planks in [planks.loc], pick in [pick.loc])"
	other.put_in_hands(knife)
	if(!hooks.trade_take(dwarf, planks))
		return "the planks should be free to trade again"
	hooks.trade_give(other, planks)
	if(planks.loc != bag)
		return "with both hands full a trade should fill the bag (planks in [planks.loc])"
	if(length(DA.page_item(W, planks)) != 5)
		return "the page should be told of a thing in a trade"
	qdel(other) // its body would show its limbs to the next watcher
	return null

/// Sitting down, plain characters in speech, and what a player can still do once their dwarf is dead.
/datum/unit_test/discord_activity/proc/check_seat_speech_death(datum/discord_activity/ps13/DA, datum/discord_watch/ps13/W, mob/living/carbon/human/dwarf, turf/T)
	var/obj/structure/chair/stone/seat = allocate(/obj/structure/chair/stone, get_turf(dwarf))
	DA.apply_play_input(W, dwarf, list("do" = "press", "key" = "buckle"))
	if(dwarf.buckled != seat)
		return "the sit key should seat the dwarf on the chair under them"
	if(!DA.can_walk(W, dwarf, EAST))
		return "walking keys should reach what a dwarf sits in"
	DA.apply_play_input(W, dwarf, list("do" = "press", "key" = "buckle"))
	if(dwarf.buckled)
		return "the sit key should let a seated dwarf get up"

	W.next_speech = 0
	W.lines = list()
	DA.apply_play_input(W, dwarf, list("do" = "say", "text" = "Ore < gold & gems"))
	var/heard = FALSE
	for(var/list/line in W.lines)
		if(findtext(line[2], "Ore &lt; gold &amp; gems"))
			heard = TRUE
		if(findtext(line[2], "&amp;lt;") || findtext(line[2], "&amp;amp;"))
			return "speech should be made safe once, not twice (got [line[2]])"
	if(!heard)
		return "a player should hear their own words as typed (got [json_encode(W.lines)])"

	if(!("prone" in DA.offered_presses(W, dwarf)) || ("craft" in DA.offered_presses(W, dwarf)))
		return "the page should be told which buttons this game has a use for"
	if(shown_account("d:123456789012345678") != "Discord player 5678" || shown_account("urist") != "urist")
		return "players should not see each other's Discord ids"
	if(window_name("_BuilderHammer") != "Builder Hammer")
		return "a window without a title should be named in plain words (got [window_name("_BuilderHammer")])"

	dwarf.death()
	if(DA.command_refusal(W, dwarf, list("verb" = "discord_who")) || DA.command_refusal(W, dwarf, list("verb" = "fortress_return_lobby")))
		return "a dead player should still reach the lobby and the player list"
	if(!istext(DA.command_refusal(W, dwarf, list("verb" = "fortress_overview"))))
		return "a dead player should be told why a command is refused"
	W.told = 5
	if(!DA.play_another(W, dwarf))
		return "a dead player should be able to go on as another dwarf"
	var/mob/living/carbon/human/next = W.target_mob()
	. = check_next_dwarf(DA, W, dwarf, next)
	if(next != dwarf)
		qdel(next)
	W.set_target(dwarf)

/datum/unit_test/discord_activity/proc/check_next_dwarf(datum/discord_activity/ps13/DA, datum/discord_watch/ps13/W, mob/living/carbon/human/dwarf, mob/living/carbon/human/next)
	if(!istype(next) || next == dwarf || next.stat == DEAD || next.fortress_owner != W.account_key)
		return "going on as another dwarf should move the player to a living dwarf of theirs"
	if(W.told != 5)
		return "a new dwarf should not repeat the chat"
	if(DA.play_another(W, next))
		return "a living player should not be able to swap dwarves"
	return null

/datum/unit_test/discord_activity/proc/check_storey_tgui_limbs(datum/discord_activity/ps13/DA, datum/agent_api/ps13/api, token)
	CONFIG_SET(string/fortress_role, "round")
	var/datum/fortress_state/test_fort = new
	GLOB.fortress = test_fort

	var/turf/T = run_loc_floor_bottom_left
	var/turf/step_east = get_step(T, EAST)
	// Create real dug rock-storey cells so GLOB.storey_pieces_count > 0 exercises full storey sight & reach.
	allocate(/obj/structure/storey/dug, T, -1)
	if(step_east)
		allocate(/obj/structure/storey/dug, step_east, -1)
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, T)
	dwarf.set_species(/datum/species/dwarf)
	dwarf.real_name = "Urist Deep"
	dwarf.name = "Urist Deep"
	dwarf.fortress_owner = "d:444444444444444444"
	dwarf.discord_owner_id = "444444444444444444"

	var/obj/item/ingot/surf_ingot = allocate(/obj/item/ingot, T)
	surf_ingot.name = "Surface Ingot"
	var/obj/item/ingot/deep_ingot = allocate(/obj/item/ingot, T)
	deep_ingot.name = "Cavern Ingot"
	deep_ingot.set_storey(-1)

	var/did = "444444444444444444"
	var/list/w_surf = watch_frame(api, token, list("discord" = did, "new" = 1))
	if(!w_surf["ok"])
		qdel(test_fort)
		return "round watch failed: [json_encode(w_surf)]"
	var/watch_id = w_surf["watch"]
	var/list/f_surf = w_surf["frame"]
	if(f_surf["storey"] != 0)
		qdel(test_fort)
		return "surface watch frame should report storey=0"
	var/surf_names = json_encode(f_surf["names"])
	if(!findtext(surf_names, "Surface Ingot") || findtext(surf_names, "Cavern Ingot"))
		qdel(test_fort)
		return "surface frame must include Surface Ingot and hide Cavern Ingot (got [surf_names])"

	// What plays once, the half of an open gate that hangs in front, and smoke.
	var/obj/structure/gate/wooden/gate = allocate(/obj/structure/gate/wooden, T)
	allocate(/obj/structure/campfire/lit, T)
	gate.toggle_open()
	var/list/w_move = watch_frame(api, token, list("discord" = did, "watch" = watch_id))
	var/list/f_move = w_move["frame"]
	var/list/looks = list()
	for(var/list/look in f_move && f_move["appearances"])
		looks += look["icon_state"]
	if(length(f_move?["flicks"]) != 2 || !("wooden_gate_opening" in looks) || !("wooden_gate_l_opening" in looks) || !("wooden_gate_l_open" in looks))
		qdel(test_fort)
		return "an opening gate and its lower half should play on the page (got [json_encode(f_move?["flicks"])] of [json_encode(looks)])"
	if(length(f_move["giving_off"]) != 1 || length(f_move["particles"]) != 1)
		qdel(test_fort)
		return "a lit campfire should smoke on the page (got [json_encode(f_move["giving_off"])])"

	// Move dwarf to rock storey -1 and step 1 tile east to verify storey redraw + scrolled-out gone eviction.
	if(step_east)
		dwarf.forceMove(step_east)
	dwarf.set_storey(-1)
	var/list/w_deep = watch_frame(api, token, list("discord" = did, "watch" = watch_id))
	if(!w_deep["ok"])
		qdel(test_fort)
		return "rock-storey watch failed: [json_encode(w_deep)]"
	var/list/f_deep = w_deep["frame"]
	if(f_deep["storey"] != -1)
		qdel(test_fort)
		return "rock-storey frame must report storey=-1 (got [f_deep["storey"]])"
	if(step_east && (!islist(f_deep["gone"]) || !length(f_deep["gone"])))
		qdel(test_fort)
		return "stepping + changing storey must evict scrolled-out tiles in gone"
	var/deep_names = json_encode(f_deep["names"])
	if(!findtext(deep_names, "Cavern Ingot"))
		qdel(test_fort)
		return "rock-storey frame must include Cavern Ingot (got [deep_names])"
	// Cross-storey interaction & limb visibility isolation.
	var/mob/living/carbon/human/surface_mob = allocate(/mob/living/carbon/human, T)
	surface_mob.set_species(/datum/species/dwarf)
	if(ps13_discord_mob_seen(surface_mob, 14))
		qdel(test_fort)
		return "ps13_discord_mob_seen must return FALSE for a mob on a different storey"
	var/datum/discord_watch/ps13/DW = DA.watches[did]
	if(DA.handle_verb(DW, dwarf, list("verb" = "interact", "id" = DW.menu_id(surface_mob))))
		qdel(test_fort)
		return "cross-storey interact verb must be refused"
	if(step_east)
		dwarf.forceMove(T)

	// Open _Fortress virtual TGUI and close it cleanly.
	dwarf.set_storey(0)
	var/list/v_ov = call_api(api, "web", token, "discord_play", list(
		"discord" = did,
		"watch" = watch_id,
		"op" = "input",
		"inputs" = list(list("do" = "verb", "own" = 1, "verb" = "fortress_overview")),
	))
	var/datum/discord_watch/ps13/W = DA.watches[did]
	var/ov_wid = null
	for(var/wid in W.modern_uis)
		var/datum/tgui/tui = W.modern_uis[wid]
		if(tui?.interface == "_Fortress")
			ov_wid = wid
			break
	if(!v_ov["ok"] || !ov_wid)
		qdel(test_fort)
		return "fortress_overview verb should open virtual _Fortress TGUI"
	call_api(api, "web", token, "discord_play", list(
		"discord" = did,
		"watch" = watch_id,
		"op" = "input",
		"inputs" = list(list("do" = "close", "window" = ov_wid)),
	))
	if(ov_wid in W.modern_uis)
		qdel(test_fort)
		return "closing virtual TGUI should detach it from W.modern_uis"

	// Moving limbs: limbs_seen() returns TRUE for browser-only watchers and rig isn't blocked at alpha=0.
	if(!dwarf.limbs_seen())
		qdel(test_fort)
		return "limbs_seen() must return TRUE when a browser watcher is in range even with GLOB.clients empty"
	var/obj/effect/limb_rig/rig = dwarf.limbs()
	if(!istype(rig, /obj/effect/limb_rig/person/dweller))
		qdel(test_fort)
		return "dwarf.limbs() should create /obj/effect/limb_rig/person/dweller"
	if(DA.is_blocked_atom(dwarf, SEE_INVISIBLE_LIVING, null))
		qdel(rig)
		qdel(test_fort)
		return "is_blocked_atom() must NOT hide a mob with an active limb_rig even when alpha == 0"
	rig.place_piece(rig.pieces["torso"], "torso", matrix())
	var/list/w_limb = watch_frame(api, token, list("discord" = did, "watch" = watch_id))
	if(!w_limb["ok"])
		qdel(rig)
		qdel(test_fort)
		return "watch frame with active limb_rig failed"
	var/list/f_limb = w_limb["frame"]
	if(!islist(f_limb["limbs"]) || !islist(f_limb["tracks"]) || !length(f_limb["tracks"]) || f_limb["limb_masks"] != "dwarfs/icons/effects/limb_masks_dwarf.dmi" || !islist(f_limb["mask_sets"]))
		qdel(rig)
		qdel(test_fort)
		return "frame with active limb_rig must emit limbs, tracks, limb_masks, and mask_sets (got tracks=[json_encode(f_limb["tracks"])])"
	qdel(rig)

	// The HUD a browser player gets has the mood button, which every change of mood draws on.
	var/datum/component/mood/mood = dwarf.GetComponent(/datum/component/mood)
	if(!dwarf.hud_used || (mood && !(mood.screen_obj in dwarf.hud_used.infodisplay)))
		qdel(test_fort)
		return "a browser player's HUD should have the mood button"

	// Modal prompt (tgui_alert) submits and returns chosen button.
	var/prompt_result = null
	var/list/prompt_holder = list("done" = FALSE, "choice" = null)
	INVOKE_ASYNC(src, PROC_REF(_run_alert_prompt), dwarf, prompt_holder)
	sleep(1)
	var/ask_key = length(W.asks) ? W.asks[1] : null
	if(!ask_key)
		qdel(test_fort)
		return "tgui_alert on clientless browser mob should queue an entry in W.asks"
	call_api(api, "web", token, "discord_play", list(
		"discord" = did,
		"watch" = watch_id,
		"op" = "input",
		"inputs" = list(list("do" = "answer", "ask" = ask_key, "value" = 2)),
	))
	var/waited = 0
	while(!prompt_holder["done"] && waited < 20)
		sleep(1)
		waited++
	prompt_result = prompt_holder["choice"]
	if(prompt_result != "Two")
		qdel(test_fort)
		return "tgui_alert should return second button 'Two' (got '[prompt_result]')"

	qdel(test_fort)
	return null

/datum/unit_test/discord_activity/proc/_run_alert_prompt(mob/user, list/holder)
	holder["choice"] = tgui_alert(user, "Pick one", "Test Prompt", list("One", "Two"))
	holder["done"] = TRUE
