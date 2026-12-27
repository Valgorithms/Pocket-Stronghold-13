// Pocket Stronghold 13 Discord Activity / Browser Play integration.
//
// Built on core/core/modules/discord/discord_activity.dm (/datum/discord_activity/ps13,
// /datum/discord_watch/ps13, and /datum/discord_appearance_table/ps13).
//
// Supports:
// - Fortress Mode Lobby (PS13_LOBBY): clientless /mob/dead/new_player/discord, HTML Fortress
//   Lobby dashboard, party creation/invites/kicks/leadership, World Map (_WorldMap), Embark
//   Prep (_EmbarkPrep), Fortress Roster (_FortressRoster), Chronicles, Reclaim, and automatic
//   elsewhere handoff to fortress slots when a fortress is running or wakes.
// - Fortress Mode Slots (PS13_FORT) & standalone rounds: joining via transfer:1 / new:1 or
//   reconnecting to an existing living dwarf, full storey-aware rendering (surface + rock/sky
//   storeys with ground pieces and darkness overlays), clientless HUD & storage, virtual TGUI
//   (_FortressOverview, _JobBoard, _TradeDepot, _Squads, _Justice, _WorkDetails, etc.), modal
//   prompts (tgui_alert / tgui_input_*), classic /datum/browser windows, chat/say/emote/OOC/LOOC,
//   sounds & area ambience, multi-species moving limbs, and Return to Lobby elsewhere handoff.

#define PS13_DISCORD_LOBBY_WINDOW "ps13_fortress_lobby"
#define PS13_DISCORD_LIMBS_WINDOW 50
#define PS13_DISCORD_TRANSFER_TTL (30 SECONDS)
#define PS13_DISCORD_DARK_LAYER 100
#define PS13_DISCORD_LIMB_MASKS(kind) ("dwarfs/icons/effects/limb_masks_" + kind + ".dmi")

/mob/living
	/// Discord user ID that claimed or spawned this mob via browser play (when unlinked or direct).
	var/discord_owner_id = null

// ---------------------------------------------------------------------------
// Appearance table allowing both upstream icons/ and PS13 dwarfs/icons/

/datum/discord_appearance_table/ps13

/datum/discord_appearance_table/ps13/icon_index(icon_ref)
	if(!icon_ref)
		return null
	var/named = isfile(icon_ref) && length("[icon_ref]")
	var/key = named ? "file:[icon_ref]" : "ref:[REF(icon_ref)]"
	if(key in icon_map)
		return icon_map[key]
	var/path_text = named ? replacetext("[icon_ref]", "\\", "/") : ""
	var/is_standard = named && (findtext(path_text, "icons/") == 1 || findtext(path_text, "dwarfs/icons/") == 1)
	var/list/row
	if(is_standard)
		row = list("source" = path_text)
	else
		var/b64 = (runtime_icons < max_runtime_icons) ? icon_bytes(icon_ref) : null
		if(b64)
			runtime_icons++
			row = list("source" = null, "base64" = b64)
		else
			skipped_icons++
			row = list("source" = null)
	icon_rows += list(row)
	var/icon_id = icon_rows.len
	icon_map[key] = icon_id
	return icon_id

// ---------------------------------------------------------------------------
// Moving limbs tracking hooks on PS13's /obj/effect/limb_rig/person/dweller

/obj/effect/limb_rig/person/dweller
	/// Piece name -> list(serial, world.time, ...). Kept only while a browser watcher is active.
	var/tmp/list/page_moves = null
	var/tmp/page_serial = 0
	var/tmp/page_looked = 0

/obj/effect/limb_rig/person/dweller/proc/page_note()
	var/datum/discord_activity/ps13/DA = discord_activity()
	if(by || !istype(DA) || world.time >= DA.limbs_watched_until)
		page_moves = null
		page_serial = 0
		return 0
	LAZYINITLIST(page_moves)
	page_serial = ++DA.limb_serial
	return page_serial

/obj/effect/limb_rig/person/dweller/proc/page_look()
	page_looked = page_note()

/obj/effect/limb_rig/person/dweller/put_on(datum/limb_state/state, list/over_hands, new_hem)
	..()
	page_look()

/obj/effect/limb_rig/person/dweller/note_holds(sync = TRUE, notify = TRUE)
	..()
	page_look()

/obj/effect/limb_rig/person/dweller/on_track_played(part, list/track, time, kind)
	if(page_note())
		page_moves[part] = list(page_serial, world.time, track, time, kind)

/obj/effect/limb_rig/person/dweller/on_piece_placed(part, matrix/at)
	if(page_note())
		page_moves[part] = list(page_serial, world.time, at)

/obj/effect/limb_rig/person/dweller/on_piece_looped(part, list/tracks, joint, phase, time)
	if(page_note())
		page_moves[part] = list(page_serial, world.time, tracks, time, joint, phase)

/obj/effect/limb_rig/person/dweller/proc/page_begin()
	page_look()
	if(!page_serial)
		return
	for(var/part in struck)
		if(struck[part])
			page_moves[part] = list(page_serial, world.time, struck[part])
	if(mode == LIMBS_GAIT && gait && loop_running)
		gait_loop(gait_phase(), gait_round, arms_busy())

/// Rounds a matrix's six components for wire serialization.
/proc/ps13_limb_numbers(matrix/M)
	return list(round(M.a, 0.001), round(M.b, 0.001), round(M.c, 0.01), round(M.d, 0.001), round(M.e, 0.001), round(M.f, 0.01))

/// Maps a rig's mask_icon file to its mask_sets key: "goblin" for limb_masks_goblin.dmi.
/proc/ps13_limb_mask_set_key(mask_icon)
	var/static/list/kept = list()
	. = kept[mask_icon]
	if(!.)
		var/static/regex/kind = regex(@"limb_masks_(\w+)\.dmi$")
		. = kept[mask_icon] = kind.Find("[mask_icon]") ? kind.group[1] : "dwarf"

// ---------------------------------------------------------------------------
// Per-watcher PS13 session state

/datum/discord_watch/ps13
	max_line_len = 4096
	/// Linked BYOND ckey when linked, otherwise "d:<DiscordID>".
	var/account_key = null
	/// Destination port or region id to hand off to on the next watch poll via fail("elsewhere", ...).
	var/transfer_to = null
	/// Fortress record ID this lobby watcher is waiting to start/wake.
	var/waiting_fortress_id = null
	/// REF of the dead body whose player was asked what to do next, so that they are asked once.
	var/asked_about = null
	/// Last rendered storey; forces a full redraw when changing storeys.
	var/last_storey = 0
	/// Cached appearance IDs for off-surface storey ground keys.
	var/list/storey_ground_apps = null
	/// Cached appearance IDs for off-surface darkness alpha values.
	var/list/storey_dark_apps = null
	/// Lobby HTML dashboard Topic() handler datum.
	var/datum/ps13_discord_lobby_window/lobby_window = null
	/// Moving limbs wire caches.
	var/list/limb_tracks = null
	var/list/limb_held = null
	var/list/limb_rows = null
	var/list/limbs_told = null
	/// The sets of masks this page has, by their keys.
	var/list/limb_masks_sent = null

/datum/discord_watch/ps13/start_over()
	..()
	cells = alist()
	mob_tiles = alist()
	names_told = alist()
	turf_names_told = alist()
	atom_to_id = alist()
	storey_ground_apps = alist()
	storey_dark_apps = alist()
	last_storey = 0
	limbs_over()
	limb_masks_sent = list()

/datum/discord_watch/ps13/hear_file(sound/S, default_falloff = SOUND_RANGE)
	return ..(S, default_falloff)

/datum/discord_watch/ps13/proc/hear_area(area/A)
	last_area = A
	if(!A)
		return
	if(!next_ambience)
		next_ambience = world.time + rand(A.min_ambience_cooldown || 30 SECONDS, A.max_ambience_cooldown || 90 SECONDS)

/datum/discord_watch/ps13/proc/limbs_over()
	limb_tracks = alist()
	limb_held = list()
	limb_rows = list()
	limbs_told = alist()

/datum/discord_watch/ps13/proc/limb_track(what, joint = null)
	var/key = "[REF(what)][joint]"
	. = limb_tracks[key]
	if(.)
		return
	var/list/row = list()
	if(joint)
		for(var/list/at in what)
			row += list(ps13_limb_numbers(at[joint]))
	else if(islist(what))
		for(var/list/stretch in what)
			row += list(ps13_limb_numbers(stretch[1]) + round(stretch[2], 0.001))
	else
		row += list(ps13_limb_numbers(what))
	limb_held += list(what)
	limb_rows += list(row)
	. = limb_held.len
	limb_tracks[key] = .

/datum/discord_watch/ps13/proc/limb_news(list/rigs)
	. = list()
	for(var/id in limbs_told.Copy())
		if(!rigs[id])
			limbs_told -= id
			.[id] = 0
	for(var/id in rigs)
		var/obj/effect/limb_rig/person/dweller/R = rigs[id]
		if(!istype(R))
			continue
		if(!R.page_serial)
			R.page_begin()
		var/since = limbs_told[id] || 0
		if(since == R.page_serial)
			continue
		limbs_told[id] = R.page_serial
		.[id] = limb_row(R, since)

/datum/discord_watch/ps13/proc/limb_row(obj/effect/limb_rig/person/dweller/R, since)
	. = list(
		"spot" = list(R.pose["x"] || 0, R.pose["y"] || 0, R.pose["hop"] || 0),
		"layer" = R.layer,
	)
	var/list/moves = list()
	for(var/part in R.page_moves)
		var/list/move = R.page_moves[part]
		if(move[1] <= since)
			continue
		var/list/row = list(part, world.time - move[2])
		switch(move.len)
			if(3)
				row += list(limb_track(move[3]), 0, "line")
			if(5)
				row += list(limb_track(move[3]), move[4], move[5])
			if(6)
				row += list(limb_track(move[3], move[5]), move[4], "loop", move[6])
		moves += list(row)
	.["moves"] = moves
	if(since && R.page_looked <= since)
		return
	.["facing"] = R.facing
	.["masks"] = ps13_limb_mask_set_key(R.mask_icon)
	.["fill"] = R.joints.fill_shift
	if(R.outfit)
		.["look"] = list(
			dump.app_index(R.outfit.look, R.outfit.look),
			R.outfit.bare ? dump.app_index(R.outfit.bare, R.outfit.bare) : 0,
			R.hem,
			R.wide ? 1 : 0,
		)
	else if(R.source)
		.["look"] = list(
			dump.app_index(R.source, R.source.appearance),
			R.bare_source ? dump.app_index(R.bare_source, R.bare_source.appearance) : 0,
			R.hem,
			R.wide ? 1 : 0,
		)
	var/list/pieces = list()
	for(var/part in R.pieces)
		var/obj/effect/limb_piece/P = R.pieces[part]
		if(!P)
			continue
		var/list/row = list(part, round((P.layer - R.base_layer) * 10000, 0.1), P.color)
		if(!P.mask && part != "gear")
			if(!P.alpha || (!P.icon && !length(P.overlays)))
				continue
			var/mutable_appearance/own = new
			own.icon = P.icon
			own.icon_state = P.icon_state
			own.overlays = P.overlays
			var/shown = own.appearance
			row += list(dump.app_index(shown, shown), P.dir)
		pieces += list(row)
	.["pieces"] = pieces

// ---------------------------------------------------------------------------
// Clientless Fortress Lobby actor and Lobby TGUI / Dashboard support

/mob/dead/new_player/discord
	var/discord_id = null
	var/discord_account_key = null

/// How an account is named to players. One known only by its Discord id is told apart by the id's last digits.
/proc/shown_account(key)
	if(!istext(key) || copytext(key, 1, 3) != "d:")
		return key
	return "Discord player [copytext(key, -4)]"

/// Asks user to pick one of the account keys by the names they are shown under. Returns the key.
/proc/pick_account(mob/user, message, title, list/keys)
	var/list/by_name = list()
	for(var/key in sort_list(keys))
		var/shown = shown_account(key)
		var/name = shown
		for(var/copy = 2, by_name[name], copy++) // two ids can end in the same digits
			name = "[shown] ([copy])"
		by_name[name] = key
	var/picked = tgui_input_list(user, message, title, by_name)
	return picked && by_name[picked]

/mob/dead/new_player/discord/proc/account_key()
	return discord_account_key || ckey || (discord_id ? "d:[discord_id]" : null)

/mob/dead/new_player/discord/proc/discord_watch()
	var/datum/discord_watch/ps13/W = ps13_discord_watch_for_mob(src)
	return istype(W) ? W : null

/mob/dead/new_player/discord/fortress_world_map()
	var/datum/fortress_world/fw = fortress_world()
	if(!fw)
		fortress_world_ensure()
		to_chat(src, span_warning("The world is still being made. Try again in a moment."))
		return
	var/datum/world_map_view/discord/view = new(src, fw)
	view.ui_interact(src)

/mob/dead/new_player/discord/fortress_roster(id)
	var/datum/ps13_discord_roster_view/view = new(src)
	view.selected = id
	view.ui_interact(src)

/mob/dead/new_player/discord/fortress_menu()
	if(!fortress_lobby())
		return
	var/key = account_key()
	var/datum/fortress_party/party = fortress_party_of(key)
	var/list/options = list("Fortress lobby", "World map", "Fortress board")
	if(!party)
		options += "Create a party"
		options += "Embark alone"
	else
		if(party.leader == key)
			options += "Embark with the party"
			options += "Invite a player"
			if(length(party.members) > 1)
				options += "Remove a player from the party"
				options += "Hand over the lead"
		options += "Leave the party"
	options += "Fortress roster"
	var/title = party ? "Fortress - party of [length(party.members)], led by [shown_account(party.leader)]" : "Fortress"
	var/choice = tgui_input_list(src, "What would you like to do?", title, options)
	if(!choice || QDELETED(src))
		return
	switch(choice)
		if("Fortress lobby")
			var/datum/discord_activity/ps13/DA = discord_activity()
			var/datum/discord_watch/ps13/W = discord_watch()
			if(istype(DA) && W)
				DA.open_lobby_window(W)
		if("World map")
			fortress_world_map()
		if("Fortress board")
			fortress_board()
		if("Create a party")
			if(!fortress_party_of(key))
				new /datum/fortress_party(key)
				to_chat(src, span_notice("You lead a new party. Invite players from the Fortress Lobby or Fortress Menu."))
				ps13_discord_refresh_lobby_window(src)
		if("Embark alone", "Embark with the party")
			fortress_embark()
		if("Invite a player")
			fortress_invite()
		if("Remove a player from the party")
			fortress_party_kick()
		if("Hand over the lead")
			fortress_party_lead()
		if("Leave the party")
			party = fortress_party_of(key)
			if(party)
				party.remove(key)
				ps13_discord_party_tell(party, "[shown_account(key)] left the party.")
				to_chat(src, span_notice("You left the party."))
				ps13_discord_refresh_lobby_window(src)
		if("Fortress roster")
			fortress_roster()

/mob/dead/new_player/discord/fortress_invite()
	var/key = account_key()
	var/datum/fortress_party/party = fortress_party_of(key)
	if(!party || party.leader != key)
		return
	if(length(party.members) >= 7)
		to_chat(src, span_warning("A party has at most 7 players, one for each dwarf of the first wagon."))
		return
	var/list/candidates = list()
	for(var/mob/dead/new_player/player as anything in GLOB.new_player_list)
		if(player == src)
			continue
		var/pkey = ps13_discord_account_key_for(player)
		if(!pkey || (!player.client && !ps13_discord_watch_for_mob(player)))
			continue
		if(!fortress_party_of(pkey))
			candidates |= pkey
	if(!length(candidates))
		to_chat(src, span_notice("Everyone in the lobby is already in a party."))
		return
	var/target_key = pick_account(src, "Invite whom?", "Invite a player", candidates)
	if(!target_key || QDELETED(party) || party.leader != key || fortress_party_of(target_key))
		return
	party.invites[target_key] = world.time + (10 MINUTES)
	to_chat(src, span_notice("You invited [shown_account(target_key)]."))
	var/client/C = GLOB.directory[target_key]
	if(C && isnewplayer(C.mob))
		var/mob/dead/new_player/invitee = C.mob
		invitee.fortress_invite_notice(party)
		return
	var/mob/dead/new_player/discord/browser_invitee = ps13_discord_lobby_mob_for_key(target_key)
	if(browser_invitee)
		browser_invitee.fortress_invite_notice(party)

/mob/dead/new_player/discord/fortress_invite_notice(datum/fortress_party/party)
	set waitfor = FALSE
	var/key = account_key()
	var/answer = tgui_alert(src, "[shown_account(party.leader)] invites you to their party.", "Party invite", list("Accept", "Decline"), 10 MINUTES)
	if(QDELETED(src) || QDELETED(party) || !party.invite_open(key))
		return
	party.invites -= key
	if(answer != "Accept")
		ps13_discord_party_tell(party, "[shown_account(key)] declined the invite.")
		return
	if(fortress_party_of(key))
		to_chat(src, span_warning("You are already in a party."))
		return
	if(length(party.members) >= 7)
		to_chat(src, span_warning("That party is full."))
		return
	party.members += key
	ps13_discord_party_tell(party, "[shown_account(key)] joined the party.")
	ps13_discord_refresh_lobby_window(src)

/mob/dead/new_player/discord/fortress_party_kick()
	var/key = account_key()
	var/datum/fortress_party/party = fortress_party_of(key)
	if(!party || party.leader != key)
		return
	var/target_key = pick_account(src, "Remove whom from the party?", "Party", party.members - key)
	if(!target_key || QDELETED(party) || party.leader != key || !(target_key in party.members))
		return
	party.remove(target_key)
	ps13_discord_party_tell(party, "[shown_account(target_key)] was removed from the party.")
	ps13_discord_tell_lobby_key(target_key, span_notice("[shown_account(key)] removed you from the party."))
	ps13_discord_refresh_lobby_window(src)

/mob/dead/new_player/discord/fortress_party_lead()
	var/key = account_key()
	var/datum/fortress_party/party = fortress_party_of(key)
	if(!party || party.leader != key)
		return
	var/target_key = pick_account(src, "Who should lead?", "Party", party.members - key)
	if(!target_key || QDELETED(party) || party.leader != key || !(target_key in party.members))
		return
	party.leader = target_key
	ps13_discord_party_tell(party, "[shown_account(target_key)] now leads the party.")
	ps13_discord_refresh_lobby_window(src)

/mob/dead/new_player/discord/fortress_embark()
	var/key = account_key()
	var/datum/fortress_party/party = fortress_party_of(key)
	if(party && party.leader != key)
		to_chat(src, span_warning("Only the party leader can embark."))
		return
	var/lead_refusal = GLOB.fortress_store.lead_refusal(key)
	if(lead_refusal)
		to_chat(src, span_warning(lead_refusal))
		return
	var/datum/fortress_world/fw = fortress_world()
	if(!fw)
		fortress_world_ensure()
		to_chat(src, span_warning("The world is still being made. Try again in a moment."))
		return
	var/list/wants_labels = list(
		"A river" = "river",
		"Woods" = "wooded",
		"Mountains to dig into" = "mountain",
		"Calm and benign" = "calm",
		"Warm" = "warm",
		"Far from goblins and towers" = "far_from_enemies",
	)
	var/list/wants = list()
	while(length(wants) < length(wants_labels))
		var/list/left = list("Show me sites")
		for(var/label in wants_labels)
			if(!(wants_labels[label] in wants))
				left += label
		var/want = tgui_input_list(src, length(wants) ? "Looking for: [jointext(wants, ", ")]. Anything else?" : "What should the site have?", "Find a site in [fw.name]", left)
		if(!want || QDELETED(src))
			return
		if(want == "Show me sites")
			break
		wants += wants_labels[want]
	var/list/occupied = GLOB.fortress_store.occupied(fw)
	var/list/found = fw.find_sites(wants, occupied)
	if(!length(found))
		to_chat(src, span_warning("No free site in [fw.name] has all of that. Ask for less."))
		return
	var/list/labels = list()
	for(var/i in found)
		var/sx = (i - 1) % fw.width + 1
		var/sy = round((i - 1) / fw.width) + 1
		labels["([sx], [sy]) [fw.describe(sx, sy)]"] = i
	var/label = tgui_input_list(src, "Where will you strike the earth?", "Embark", labels)
	if(!label || QDELETED(src))
		return
	var/picked = labels[label]
	fortress_embark_at((picked - 1) % fw.width + 1, round((picked - 1) / fw.width) + 1)

/mob/dead/new_player/discord/fortress_embark_at(tile_x, tile_y)
	var/key = account_key()
	var/datum/fortress_party/party = fortress_party_of(key)
	if(party && party.leader != key)
		to_chat(src, span_warning("Only the party leader can embark."))
		return
	var/lead_refusal = GLOB.fortress_store.lead_refusal(key)
	if(lead_refusal)
		to_chat(src, span_warning(lead_refusal))
		return
	var/datum/fortress_world/fw = fortress_world()
	if(!fw)
		return
	var/first_refusal = fw.embark_refusal(tile_x, tile_y, GLOB.fortress_store.occupied(fw))
	if(first_refusal)
		to_chat(src, span_warning(first_refusal))
		return
	var/raw_name = tgui_input_text(src, "Name the fortress (2 to 32 letters, digits, spaces, ' and -).", "Embark", fw.site_name(), 32, encode = FALSE)
	if(isnull(raw_name) || QDELETED(src))
		return
	var/fname = fortress_clean_name(raw_name)
	if(!fname)
		to_chat(src, span_warning("That name can't be used."))
		return
	var/public = TRUE
	if(GLOB.fortress_store.allow_private)
		var/vis = tgui_alert(src, "Who may join [fname]?", "Embark", list("Anyone", "Only players I approve"))
		if(!vis || QDELETED(src))
			return
		public = vis != "Only players I approve"
	var/datum/embark_prep_view/discord/prep = new(src, fw, tile_x, tile_y, fname, public)
	prep.ui_interact(src)

/mob/dead/new_player/discord/fortress_found(datum/fortress_world/fw, tile_x, tile_y, fname, public, datum/embark_plan/plan)
	var/key = account_key()
	var/datum/fortress_party/party = fortress_party_of(key)
	if(party && party.leader != key)
		to_chat(src, span_warning("Only the party leader can embark."))
		return FALSE
	var/list/members = party ? party.members.Copy() : list(key)
	if(fw != fortress_world())
		to_chat(src, span_warning("The world changed while you were choosing. Pick your site again."))
		return FALSE
	var/refusal = fw.embark_refusal(tile_x, tile_y, GLOB.fortress_store.occupied(fw))
	if(refusal)
		to_chat(src, span_warning(refusal))
		return FALSE
	var/plan_error = plan.from_list(plan.to_list(), fw.embark_points())
	if(plan_error)
		to_chat(src, span_warning("The wagon can't leave: [plan_error]."))
		return FALSE
	var/list/site = fw.tile_site(tile_x, tile_y)
	var/list/home = fw.home_for(tile_x, tile_y)
	if(home)
		site["home"] = home
	site["neighbours"] = fw.hostile_neighbours(tile_x, tile_y)
	site["traders"] = fw.trade_partners(tile_x, tile_y, home ? home["name"] : null)
	var/result = GLOB.fortress_store.create(fname, key, members, site, public, list(tile_x, tile_y), fw.seed, plan.to_list(), fw.stamp)
	if(istext(result))
		to_chat(src, span_warning(result))
		return FALSE
	var/datum/fortress_record/record = result
	record.waiting |= members
	for(var/mkey in members)
		ps13_discord_mark_waiting(mkey, record.id)
	var/message = "[shown_account(key)] embarked for [html_encode(fname)]. It is [record.state_text()]; you'll be sent there when it starts."
	if(party)
		ps13_discord_party_tell(party, message)
		qdel(party)
	else
		to_chat(src, span_notice(message))
	ps13_discord_refresh_lobby_window(src)
	return TRUE

/mob/dead/new_player/discord/fortress_board()
	var/key = account_key()
	var/datum/fortress_store/store = GLOB.fortress_store
	store.load()
	var/list/labels = list()
	for(var/id in store.records)
		var/datum/fortress_record/record = store.records[id]
		var/access = record.is_member(key) ? "yours" : (record.admits(key) ? "open" : "private")
		if(record.adventure)
			labels["[record.name] - [record.owner]'s adventure, [length(record.adventure["party"])] in the party, [access], [record.on_the_road() ? "on the road" : "in [record.adventure["place"]["name"]], [record.state_text()]"]"] = id
			continue
		if(store.is_fallen(record))
			labels["[record.name] - fallen, [record.owner]'s fortress"] = id
			continue
		labels["[record.name] - [record.owner], [length(record.members)] dwarves, [access], [record.state_text()]"] = id
	if(!length(labels))
		to_chat(src, span_notice("No fortress has been founded yet. Embark to found the first."))
		return
	var/label = tgui_input_list(src, "Running: [store.running_count()] of [store.max_running].", "Fortress board", sort_list(labels))
	if(!label || QDELETED(src))
		return
	var/datum/fortress_record/record = store.get(labels[label])
	if(!record)
		return
	var/list/actions = list("Read the chronicle")
	if(store.is_fallen(record))
		actions.Insert(1, "Reclaim it")
	else
		actions.Insert(1, record.admits(key) ? "Join" : "Ask to join")
	var/action = tgui_input_list(src, "[record.name]", "Fortress board", actions)
	if(!action || QDELETED(src))
		return
	if(action == "Read the chronicle")
		fortress_read_chronicle(record)
		return
	if(action == "Reclaim it")
		fortress_reclaim(record)
		return
	if(!record.admits(key))
		if(tgui_alert(src, "[record.name] is private. Ask [record.owner] to let you in?", "Request access", list("Ask", "Cancel")) != "Ask")
			return
		var/error = store.request_access(record, key)
		if(error)
			to_chat(src, span_warning(error))
			return
		to_chat(src, span_notice("You asked to join [html_encode(record.name)]. You'll hear back when [shown_account(record.owner)] answers."))
		ps13_discord_notify_request(record, key)
		return
	fortress_join(record)

/mob/dead/new_player/discord/fortress_join(datum/fortress_record/record)
	var/key = account_key()
	var/datum/fortress_store/store = GLOB.fortress_store
	var/datum/discord_watch/ps13/W = discord_watch()
	if(!record || record.deleted)
		to_chat(src, span_warning("That fortress no longer exists."))
		return
	if(store.is_fallen(record))
		to_chat(src, span_warning("[html_encode(record.name)] has fallen. Reclaim it to settle its ruins."))
		return
	if(!record.admits(key))
		to_chat(src, span_warning("You can't join [html_encode(record.name)]."))
		return
	if(record.stopping())
		to_chat(src, span_warning("[html_encode(record.name)] is shutting down. Try again once it is asleep."))
		return
	if(record.state == FORTRESS_STATE_RUNNING && record.update_down)
		to_chat(src, span_warning("[html_encode(record.name)] is restarting for an update. Try again in a minute or two."))
		return
	if(record.state == FORTRESS_STATE_PARKED)
		var/refusal = record.wake_refusal(key)
		if(refusal)
			to_chat(src, span_warning(html_encode(refusal)))
			return
	if(record.adventure)
		var/adventure_refusal = store.adventure_join(record, key)
		if(adventure_refusal)
			to_chat(src, span_warning(html_encode(adventure_refusal)))
			return
	record.members |= key
	record.note_seen(key, TRUE)
	store.save(record)
	store.push_roster(record)
	switch(record.state)
		if(FORTRESS_STATE_RUNNING)
			if(record.slot && W)
				to_chat(src, span_boldnotice("Sending you to [html_encode(record.name)]."))
				W.waiting_fortress_id = null
				W.transfer_to = "[record.slot]"
				W.busy = TRUE
				return
		if(FORTRESS_STATE_PARKED)
			store.wake(record)
	record.waiting |= key
	if(W)
		W.waiting_fortress_id = record.id
	to_chat(src, span_notice("[html_encode(record.name)] is [record.state_text()]. You'll be sent there automatically when it starts."))
	ps13_discord_refresh_lobby_window(src)

/mob/dead/new_player/discord/fortress_reclaim(datum/fortress_record/record)
	var/key = account_key()
	var/datum/fortress_store/store = GLOB.fortress_store
	if(!record || record.deleted)
		return FALSE
	var/datum/fortress_party/party = fortress_party_of(key)
	if(party && party.leader != key)
		to_chat(src, span_warning("Only the party leader can set out to reclaim a fortress."))
		return FALSE
	if(!store.is_fallen(record))
		to_chat(src, span_warning("[html_encode(record.name)] has not fallen."))
		return FALSE
	if(record.state == FORTRESS_STATE_RUNNING || record.state == FORTRESS_STATE_LOADING)
		to_chat(src, span_warning("[html_encode(record.name)] is still running. Try again once it has been put away."))
		return FALSE
	var/refusal = store.lead_refusal(key)
	if(refusal)
		to_chat(src, span_warning(refusal))
		return FALSE
	if(tgui_alert(src, "Set out to reclaim [record.name]? Your party becomes its new dwarves, among the ruins and the dead of the old fortress.", "Reclaim", list("Reclaim", "Cancel")) != "Reclaim")
		return FALSE
	if(QDELETED(src) || !record || record.deleted || !store.is_fallen(record))
		return FALSE
	if(record.state == FORTRESS_STATE_RUNNING || record.state == FORTRESS_STATE_LOADING)
		to_chat(src, span_warning("[html_encode(record.name)] is still running. Try again once it has been put away."))
		return FALSE
	party = fortress_party_of(key)
	if(party && party.leader != key)
		to_chat(src, span_warning("Only the party leader can set out to reclaim a fortress."))
		return FALSE
	refusal = store.lead_refusal(key)
	if(refusal)
		to_chat(src, span_warning(refusal))
		return FALSE
	var/list/members = party ? party.members.Copy() : list(key)
	store.reclaim(record, key, members)
	var/message = "[shown_account(key)] set out to reclaim [html_encode(record.name)]. It is [record.state_text()]; you'll be sent there when it starts."
	record.waiting |= members
	for(var/mkey in members)
		ps13_discord_mark_waiting(mkey, record.id)
	if(party)
		ps13_discord_party_tell(party, message)
		qdel(party)
	else
		to_chat(src, span_notice(message))
	ps13_discord_refresh_lobby_window(src)
	return TRUE

/mob/dead/new_player/discord/fortress_request_notice(datum/fortress_record/record, key)
	set waitfor = FALSE
	var/my_key = account_key()
	var/answer = tgui_alert(src, "[shown_account(key)] asks to join [record.name].", "Join request", list("Approve", "Reject", "Later"), 5 MINUTES)
	if(QDELETED(src) || !record || record.deleted || record.owner != my_key || !(key in record.requests))
		return
	if(answer == "Approve" || answer == "Reject")
		var/approve = answer == "Approve"
		GLOB.fortress_store.answer_request(record, key, approve)
		to_chat(src, span_notice("[approve ? "Approved" : "Rejected"] [shown_account(key)] for [html_encode(record.name)]."))
		ps13_discord_tell_lobby_key(key, span_notice("[shown_account(my_key)] [approve ? "approved" : "rejected"] your request to join [html_encode(record.name)]."))
		ps13_discord_refresh_lobby_window(src)

// --- Lobby TGUI subtypes for clientless Discord players ---

/datum/world_map_view/discord

/datum/world_map_view/discord/ui_data(mob/user)
	. = ..()
	var/key = ps13_discord_account_key_for(user)
	var/datum/fortress_party/party = fortress_party_of(key)
	.["can_embark"] = !party || party.leader == key

/datum/embark_prep_view/discord

/datum/embark_prep_view/discord/ui_data(mob/user)
	. = ..()
	.["templates"] = assoc_to_keys(embark_templates(ps13_discord_account_key_for(viewer)))

/datum/embark_prep_view/discord/ui_act(action, list/params)
	var/key = ps13_discord_account_key_for(viewer)
	if(action == "load_template")
		var/list/templates = embark_templates(key)
		var/list/data = templates[params["name"]]
		var/datum/embark_plan/loaded = new
		var/error = loaded.from_list(data, plan.budget)
		if(error)
			to_chat(viewer, span_warning("That template can't be used: [error]."))
			return FALSE
		plan = loaded
		return TRUE
	if(action == "delete_template")
		embark_delete_template(key, params["name"])
		return TRUE
	return ..()

/datum/embark_prep_view/discord/save_template()
	var/key = ps13_discord_account_key_for(viewer)
	var/name = tgui_input_text(viewer, "Name the template (2 to 32 letters, digits, spaces, ' and -).", "Keep template", fortress_name, 32, encode = FALSE)
	if(!name || QDELETED(src) || QDELETED(viewer))
		return
	var/error = embark_save_template(key, name, plan)
	if(error)
		to_chat(viewer, span_warning(error))
	else
		to_chat(viewer, span_notice("Template [html_encode(fortress_clean_name(name))] kept."))
	SStgui.update_uis(src)

/datum/ps13_discord_roster_view
	var/mob/dead/new_player/viewer
	var/selected

/datum/ps13_discord_roster_view/New(mob/dead/new_player/viewer)
	src.viewer = viewer

/datum/ps13_discord_roster_view/ui_state(mob/user)
	return GLOB.always_state

/datum/ps13_discord_roster_view/ui_status(mob/user, datum/ui_state/state)
	return user == viewer && isnewplayer(user) ? UI_INTERACTIVE : UI_CLOSE

/datum/ps13_discord_roster_view/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(user, src, "_FortressRoster", "Fortress Roster")
		ui.open()

/datum/ps13_discord_roster_view/ui_close(mob/user)
	qdel(src)

/datum/ps13_discord_roster_view/Destroy()
	viewer = null
	return ..()

/datum/ps13_discord_roster_view/proc/is_admin()
	var/key = ps13_discord_account_key_for(viewer)
	return key && ps13_agent_is_admin(key)

/datum/ps13_discord_roster_view/proc/can_see(datum/fortress_record/record)
	var/key = ps13_discord_account_key_for(viewer)
	return is_admin() || record.is_member(key) || (key in record.whitelist)

/datum/ps13_discord_roster_view/proc/can_manage(datum/fortress_record/record)
	var/key = ps13_discord_account_key_for(viewer)
	return is_admin() || record.owner == key

/datum/ps13_discord_roster_view/proc/selected_record()
	RETURN_TYPE(/datum/fortress_record)
	var/datum/fortress_record/record = GLOB.fortress_store.get(selected)
	return record && can_see(record) ? record : null

/datum/ps13_discord_roster_view/ui_data(mob/user)
	var/key = ps13_discord_account_key_for(viewer)
	var/datum/fortress_store/store = GLOB.fortress_store
	store.load()
	var/list/fortresses = list()
	for(var/id in store.records)
		var/datum/fortress_record/record = store.records[id]
		if(!can_see(record))
			continue
		fortresses += list(list(
			"id" = id,
			"name" = record.name,
			"owner" = record.owner,
			"state" = record.state_text(),
			"requests" = length(record.requests),
			"yours" = record.owner == key,
		))
	var/list/data = list(
		"fortresses" = fortresses,
		"admin" = is_admin(),
		"allow_private" = store.allow_private,
		"away_days" = 14,
		"me" = key,
	)
	var/datum/fortress_record/record = selected_record()
	if(!record)
		return data
	var/today = fortress_today()
	var/list/members = list()
	for(var/mkey in uniqueList(list(record.owner) + record.members))
		var/seen = record.last_seen(mkey)
		var/online = !!GLOB.directory[mkey] || !!ps13_discord_lobby_mob_for_key(mkey)
		members += list(list(
			"key" = mkey,
			"leader" = mkey == record.owner,
			"online" = online,
			"days" = seen ? today - seen : null,
			"visits" = record.visits(mkey),
			"works" = !(mkey in record.ai_rest),
		))
	var/list/requests = list()
	for(var/rkey in record.requests)
		requests += list(list("key" = rkey, "when" = record.requests[rkey]))
	var/list/bans = list()
	for(var/bkey in record.banned)
		bans += list(list("key" = bkey, "when" = record.banned[bkey]))
	data["fortress"] = list(
		"id" = record.id,
		"name" = record.name,
		"owner" = record.owner,
		"state" = record.state_text(),
		"status" = record.state,
		"stopping" = record.stopping(),
		"updating" = record.updating(),
		"public" = record.is_public(),
		"open_to_all" = record.open_to_all,
		"leader_only" = record.leader_only,
		"ai_work" = record.ai_work,
		"members" = members,
		"whitelist" = record.whitelist - record.members - record.owner,
		"requests" = requests,
		"banned" = bans,
		"can_manage" = can_manage(record),
		"can_join" = record.admits(key),
		"wake_refusal" = record.state == FORTRESS_STATE_PARKED ? record.wake_refusal(key) : null,
	)
	return data

/datum/ps13_discord_roster_view/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	var/datum/fortress_store/store = GLOB.fortress_store
	var/my_key = ps13_discord_account_key_for(viewer)
	if(action == "select")
		selected = params["id"]
		return TRUE
	var/datum/fortress_record/record = selected_record()
	if(!record)
		return FALSE
	var/key = normalize_fortress_account_key("[params["key"]]")
	switch(action)
		if("join")
			INVOKE_ASYNC(viewer, TYPE_PROC_REF(/mob/dead/new_player, fortress_join), record)
			return TRUE
		if("leave")
			if(my_key == record.owner)
				to_chat(viewer, span_warning("Hand over the lead before you leave [html_encode(record.name)]."))
				return FALSE
			if(store.remove_player(record, my_key))
				to_chat(viewer, span_notice("You left [html_encode(record.name)]."))
			return TRUE
		if("dwarf_works")
			if(key != my_key && !can_manage(record))
				return FALSE
			return store.set_dwarf_works(record, key, params["value"] ? TRUE : FALSE)
	if(!can_manage(record))
		return FALSE
	switch(action)
		if("invite")
			INVOKE_ASYNC(src, PROC_REF(invite_prompt), record)
			return TRUE
		if("approve", "reject")
			if(!store.answer_request(record, key, action == "approve"))
				return FALSE
			ps13_discord_tell_lobby_key(key, span_notice("[my_key] [action == "approve" ? "approved" : "rejected"] your request to join [html_encode(record.name)]."))
			return TRUE
		if("remove")
			return store.remove_player(record, key)
		if("ban")
			var/error = store.ban(record, key)
			if(error)
				to_chat(viewer, span_warning(html_encode(error)))
				return FALSE
			return TRUE
		if("unban")
			return store.unban(record, key)
		if("lead")
			if(store.at_lead_limit(key))
				to_chat(viewer, span_warning("[shown_account(key)] already leads as many fortresses as one player may."))
				return FALSE
			if(!store.hand_over(record, key))
				return FALSE
			ps13_discord_tell_lobby_key(key, span_boldnotice("You now lead [html_encode(record.name)]."))
			return TRUE
		if("public")
			store.set_public(record, params["value"] ? TRUE : FALSE)
			return TRUE
		if("leader_only")
			store.set_leader_only(record, params["value"] ? TRUE : FALSE)
			return TRUE
		if("ai_work")
			store.set_ai_work(record, params["value"] ? TRUE : FALSE)
			return TRUE
	return FALSE

/datum/ps13_discord_roster_view/proc/invite_prompt(datum/fortress_record/record)
	var/my_key = ps13_discord_account_key_for(viewer)
	var/raw = tgui_input_text(viewer, "Invite whom to [record.name]? Type their ckey or d:<DiscordID>.", "Invite a player", "", 32, encode = FALSE)
	if(!raw || QDELETED(src) || QDELETED(viewer) || !can_manage(record))
		return
	var/key = normalize_fortress_account_key(raw)
	if(!key)
		to_chat(viewer, span_warning("That account key is not valid."))
		return
	var/error = GLOB.fortress_store.invite(record, key, my_key)
	if(error)
		to_chat(viewer, span_warning(html_encode(error)))
	else
		to_chat(viewer, span_notice("Invited [shown_account(key)] to [html_encode(record.name)]."))
	SStgui.update_uis(src)

// --- HTML Fortress Lobby Dashboard Window ---

/datum/ps13_discord_lobby_window
	var/datum/weakref/watch_ref = null

/datum/ps13_discord_lobby_window/New(datum/discord_watch/ps13/W)
	..()
	watch_ref = WEAKREF(W)

/datum/ps13_discord_lobby_window/Topic(href, list/href_list)
	var/datum/discord_watch/ps13/W = watch_ref?.resolve()
	var/datum/discord_activity/ps13/DA = discord_activity()
	if(!W || !istype(DA))
		return FALSE
	var/mob/M = W.target_mob()
	if(!M || QDELETED(M) || usr != M || M.client)
		return FALSE
	return DA.handle_lobby_topic(W, href_list)

// ---------------------------------------------------------------------------
// PS13 Discord Activity Coordinator

/datum/discord_activity/ps13
	/// world.time until which limb tracks are actively recorded for browser frames.
	var/tmp/limbs_watched_until = 0
	/// Monotonic serial for moving-limb track updates.
	var/tmp/limb_serial = 0
	/// Discord IDs that explicitly chose "Return to Lobby" on a fortress slot (discord_id -> TRUE).
	var/tmp/list/returned_to_lobby = null
	/// Short-lived lobby->slot transfers so waking retries re-emit elsewhere (discord_id -> list(dest, expires_at)).
	var/tmp/list/pending_transfers = null
	/// Scratch image reused for off-surface storey ground serialization.
	var/tmp/image/scratch_ground = null

/datum/discord_activity/ps13/New()
	..()
	blocked_planes = list(
		BLACKNESS_PLANE,
		EMISSIVE_PLANE,
		LIGHTING_PLANE,
		O_LIGHTING_VISUAL_PLANE,
	)
	LAZYINITLIST(watches)
	LAZYINITLIST(returned_to_lobby)
	LAZYINITLIST(pending_transfers)

/datum/discord_activity/ps13/new_appearance_table()
	var/datum/discord_appearance_table/ps13/T = new
	if(islist(blocked_planes))
		T.blocked_planes = blocked_planes.Copy()
	return T

/datum/discord_activity/ps13/new_watch()
	var/datum/discord_watch/ps13/W = new
	W.dump = new_appearance_table()
	return W

// --- Account Resolution, Admission & Bans ---

/datum/discord_activity/ps13/resolve_discord_ckey(discord_id)
	if(!istext(discord_id) || !length(discord_id))
		return null
	var/datum/discord_link/linker = discord_link()
	if(linker && !length(linker.links))
		discord_link_load_approved()
	return ..()

/datum/discord_activity/ps13/proc/resolve_account_key(discord_id)
	var/linked = resolve_discord_ckey(discord_id)
	return linked || "d:[discord_id]"

/datum/discord_activity/ps13/proc/check_discord_ban(discord_id, linked_ckey)
	if(!GLOB.discord_bans)
		return null
	if(linked_ckey)
		var/list/ref = GLOB.discord_bans.refusal(linked_ckey)
		if(islist(ref))
			return trim(ref["desc"] || "You are banned.")
	var/dkey = "d:[discord_id]"
	var/list/dref = GLOB.discord_bans.refusal(dkey)
	if(islist(dref))
		return trim(dref["desc"] || "You are banned.")
	return null

/datum/discord_activity/ps13/proc/is_admitted(account_key, linked_ckey = null)
	if(!fortress_slot_world())
		return TRUE
	if(linked_ckey && ps13_agent_is_admin(linked_ckey))
		return TRUE
	if(account_key && ps13_agent_is_admin(account_key))
		return TRUE
	return ps13_agent_is_member(account_key)

/datum/discord_activity/ps13/check_watch_access(datum/A, discord_id, list/req, datum/discord_watch/W)
	var/linked = resolve_discord_ckey(discord_id)
	var/ban_reason = check_discord_ban(discord_id, linked)
	if(ban_reason)
		return ban_reason
	if(fortress_slot_world())
		var/acc = linked || "d:[discord_id]"
		if(!is_admitted(acc, linked))
			var/datum/embark_site/site = embark_site()
			var/fname = site?.fortress_name || "this fortress"
			if(W && site?.lobby_port)
				var/datum/discord_watch/ps13/PW = W
				if(istype(PW))
					PW.transfer_to = "[site.lobby_port]"
					return null
			return "You are not on [fname]'s list. Ask [site?.owner || "its owner"] to let you in from the fortress lobby."
	return null

/datum/discord_activity/ps13/check_play_access(datum/A, datum/discord_watch/W, mob/M, list/req)
	var/linked = resolve_discord_ckey(W.discord_id)
	var/ban_reason = check_discord_ban(W.discord_id, linked)
	if(ban_reason)
		return ban_reason
	if(fortress_slot_world())
		var/datum/discord_watch/ps13/PW = W
		var/acc = (istype(PW) && PW.account_key) ? PW.account_key : resolve_account_key(W.discord_id)
		if(!is_admitted(acc, linked))
			return "You are no longer on this fortress's list."
	return null

// --- Mob Lookup, Dwarf Spawning & Watch Lifecycle ---

/datum/discord_activity/ps13/proc/find_client_mob(target_ckey)
	if(!target_ckey)
		return null
	for(var/client/C as anything in GLOB.clients)
		if(C.ckey == target_ckey && C.mob && !QDELETED(C.mob))
			return C.mob
	return null

/datum/discord_activity/ps13/proc/find_dwarf_for(discord_id, account_key)
	var/list/keys = ps13_agent_account_keys(account_key)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || H.stat == DEAD)
			continue
		if((H.ckey && (H.ckey in keys)) || (H.fortress_owner && (H.fortress_owner in keys)) || (H.discord_owner_id && H.discord_owner_id == discord_id))
			return H
	return null

/datum/discord_activity/ps13/proc/find_lobby_actor(discord_id)
	for(var/mob/dead/new_player/discord/P in GLOB.new_player_list)
		if(!QDELETED(P) && P.discord_id == discord_id)
			return P
	return null

/datum/discord_activity/ps13/proc/find_fortress_spawn_turf()
	for(var/obj/structure/embark_wagon/wagon as anything in GLOB.embark_wagons)
		if(!QDELETED(wagon))
			var/turf/WT = get_turf(wagon)
			if(WT && !WT.density)
				return WT
	if(length(GLOB.start_landmarks_map_edge))
		var/turf/LT = get_turf(pick(GLOB.start_landmarks_map_edge))
		if(LT)
			return LT
	var/obj/structure/trade_depot/depot = fortress_trade_depot()
	if(depot && get_turf(depot))
		return get_turf(depot)
	if(length(GLOB.newplayer_start))
		var/turf/NT = get_turf(pick(GLOB.newplayer_start))
		if(NT)
			return NT
	var/z = clamp(GLOB.surface_z || 1, 1, world.maxz)
	return locate(max(1, round(world.maxx / 2)), max(1, round(world.maxy / 2)), z)

/datum/discord_activity/ps13/proc/wake_for_browser(mob/living/carbon/human/H, discord_id, account_key)
	if(!istype(H) || QDELETED(H))
		return
	if(istype(H.ai_controller, /datum/ai_controller/dwarf))
		QDEL_NULL(H.ai_controller)
	REMOVE_TRAIT(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	if(H.asleep_since)
		H.SetSleeping(0)
	if(!H.fortress_owner)
		H.fortress_owner = account_key
	H.discord_owner_id = discord_id
	if(!H.mind)
		H.mind = new /datum/mind(account_key)
		H.mind.current = H
		H.mind.name = H.real_name
		H.mind.assigned_role = "Dwarf"
		SSticker?.minds |= H.mind

/datum/discord_activity/ps13/proc/claim_or_spawn_dwarf(discord_id, account_key)
	var/list/keys = ps13_agent_account_keys(account_key)
	// 1. Saved/waiting dwarf owned by any of this player's keys
	for(var/key in keys)
		var/mob/living/carbon/human/waiting = fortress_waiting_dwarf(key)
		if(waiting)
			wake_for_browser(waiting, discord_id, account_key)
			return waiting
	// 2. Unclaimed embark or migrant dwarf
	var/mob/living/carbon/human/unclaimed = fortress_unclaimed_dwarf(null, account_key)
	if(unclaimed)
		var/old_key = fortress_member_key(unclaimed)
		unclaimed.fortress_owner = account_key
		unclaimed.fortress_reserved = null
		GLOB.fortress?.rekey_fortress_member(old_key, account_key)
		wake_for_browser(unclaimed, discord_id, account_key)
		return unclaimed
	// 3. Spawn a fresh migrant dwarf at the embark site / map edge
	var/turf/T = find_fortress_spawn_turf()
	if(!T)
		return null
	var/mob/living/carbon/human/H = new(T)
	H.ckey = null
	H.fortress_owner = account_key
	H.discord_owner_id = discord_id
	H.set_species(/datum/species/dwarf)
	var/dname = dwarf_name()
	H.real_name = dname
	H.name = dname
	if(H.dna)
		H.dna.real_name = dname
		H.dna.update_dna_identity()
	H.equipOutfit(/datum/outfit/dwarf/miner)
	H.mind = new /datum/mind(account_key)
	H.mind.current = H
	H.mind.name = H.real_name
	H.mind.assigned_role = "Dwarf"
	SSticker?.minds |= H.mind
	H.update_body()
	H.update_hair()
	H.update_body_parts()
	H.update_icons()
	return H

/datum/discord_activity/ps13/resolve_watch_mob(datum/A, discord_id, list/req)
	var/linked = resolve_discord_ckey(discord_id)
	var/account_key = linked || "d:[discord_id]"
	var/want_transfer = req["transfer"] ? TRUE : FALSE
	var/want_new = req["new"] ? TRUE : FALSE

	// Fortress Mode Lobby: always provide a lobby actor (or DreamSeeker mob if already logged in).
	if(fortress_lobby())
		if(want_transfer)
			pending_transfers -= discord_id
		else if(pending_transfers && (discord_id in pending_transfers))
			var/list/pt = pending_transfers[discord_id]
			if(islist(pt) && length(pt) >= 2 && world.time <= pt[2])
				var/dest_port = pt[1]
				var/still_valid = TRUE
				var/datum/fortress_store/st = GLOB.fortress_store
				if(st && islist(st.records))
					for(var/rid in st.records)
						var/datum/fortress_record/r = st.records[rid]
						if(r && "[r.slot]" == dest_port && (r.deleted || r.stopping() || r.update_down || r.state == FORTRESS_STATE_PARKED))
							still_valid = FALSE
							break
				if(still_valid)
					fail("elsewhere", dest_port)
			pending_transfers -= discord_id
		var/mob/CM = linked ? find_client_mob(linked) : null
		if(CM)
			return CM
		var/mob/dead/new_player/discord/P = find_lobby_actor(discord_id)
		if(!P)
			P = new /mob/dead/new_player/discord()
			P.discord_id = discord_id
			P.discord_account_key = account_key
			P.real_name = account_key
			P.name = account_key
		else
			P.discord_account_key = account_key
		return P

	// Fortress Slot or standalone round:
	var/mob/CM = linked ? find_client_mob(linked) : null
	if(CM)
		return CM

	var/mob/living/carbon/human/H = find_dwarf_for(discord_id, account_key)
	if(H)
		if(returned_to_lobby[discord_id] && !want_transfer && !want_new)
			fail("absent", "You returned to the fortress lobby.")
		returned_to_lobby -= discord_id
		if(want_transfer || want_new)
			wake_for_browser(H, discord_id, account_key)
		return H

	// No active dwarf yet.
	if(fortress_slot_world() && !want_transfer && !want_new)
		fail("absent", "No active dwarf in this fortress right now.")

	returned_to_lobby -= discord_id
	H = claim_or_spawn_dwarf(discord_id, account_key)
	if(!H)
		fail("absent", "Could not place a dwarf in this fortress right now.")
	return H

/datum/discord_activity/ps13/validate_watch_target(datum/discord_watch/W, list/req)
	var/datum/discord_watch/ps13/PW = W
	if(istype(PW) && istext(PW.transfer_to) && length(PW.transfer_to))
		var/dest = PW.transfer_to
		PW.transfer_to = null
		if(fortress_lobby())
			LAZYINITLIST(pending_transfers)
			pending_transfers[PW.discord_id] = list(dest, world.time + PS13_DISCORD_TRANSFER_TTL)
		on_watch_reaped(PW)
		watches -= PW.discord_id
		fail("elsewhere", dest)
	if(fortress_lobby() && istype(PW) && PW.waiting_fortress_id)
		var/datum/fortress_record/rec = GLOB.fortress_store?.get(PW.waiting_fortress_id)
		if(!rec || rec.deleted || rec.state == FORTRESS_STATE_PARKED) // gone, or an admin took it out of the line
			PW.waiting_fortress_id = null
		else if(rec.state == FORTRESS_STATE_RUNNING && rec.slot && !rec.stopping() && !rec.update_down)
			var/slot_port = "[rec.slot]"
			PW.waiting_fortress_id = null
			LAZYINITLIST(pending_transfers)
			pending_transfers[PW.discord_id] = list(slot_port, world.time + PS13_DISCORD_TRANSFER_TTL)
			on_watch_reaped(PW)
			watches -= PW.discord_id
			fail("elsewhere", slot_port)
	var/mob/cur = W?.target_mob()
	if(!cur || QDELETED(cur))
		return FALSE
	var/linked = resolve_discord_ckey(W.discord_id)
	var/mob/client_mob = linked ? find_client_mob(linked) : null
	if(client_mob && client_mob != cur)
		return FALSE
	return TRUE

/datum/discord_activity/ps13/on_watch_created(datum/discord_watch/W, mob/M, list/req)
	var/datum/discord_watch/ps13/PW = W
	if(istype(PW))
		PW.account_key = resolve_account_key(W.discord_id)
		if(!W.ckey)
			W.ckey = resolve_discord_ckey(W.discord_id)
	if(fortress_lobby())
		if(M && !M.client)
			W.playing = TRUE
			W.busy = TRUE
			fortress_world_ensure()
			if(istype(PW) && PW.account_key)
				var/datum/fortress_store/store = GLOB.fortress_store
				store?.note_seen_everywhere(PW.account_key)
				store?.check_leaders()
				if((!req || !req["transfer"]) && store && islist(store.records) && !PW.waiting_fortress_id)
					for(var/rid in store.records)
						var/datum/fortress_record/wrec = store.records[rid]
						if(wrec && !wrec.deleted && wrec.state != FORTRESS_STATE_PARKED && (PW.account_key in wrec.waiting))
							PW.waiting_fortress_id = wrec.id
							break
			open_lobby_window(PW)
			W.push_line(span_boldnotice("Welcome to the Pocket Stronghold 13 Fortress Lobby. Pick a fortress, open the World Map, or form a party to strike the earth!"))
		return
	if(M && !M.client && req && (req["transfer"] || req["new"]))
		W.playing = TRUE
		W.busy = TRUE
		if(ishuman(M))
			wake_for_browser(M, W.discord_id, istype(PW) ? PW.account_key : resolve_account_key(W.discord_id))
		ensure_discord_hud(M)
		var/fname = embark_site()?.fortress_name || "Pocket Stronghold"
		W.push_line(span_boldnotice("Welcome to [html_encode(fname)], [html_encode(M.real_name)] ([storey_name(storey_of(M))])."))
	else if(W.playing && M && !M.client)
		ensure_discord_hud(M)

/datum/discord_activity/ps13/on_watch_reaped(datum/discord_watch/W)
	var/mob/M = W?.target_mob()
	W.walk_dir = 0
	close_all_watch_uis(W)
	if(istype(M, /mob/dead/new_player/discord) && !M.client)
		qdel(M)
		return
	if(ishuman(M) && !M.client && !QDELETED(M) && M.stat != DEAD && fortress_slot_world())
		var/mob/living/carbon/human/H = M
		if(dwarf_ai_allowed(H))
			dwarf_ai_take(H)
		else
			dwarf_ai_release(H)

/datum/discord_activity/ps13/reap_idle_watches()
	if(!watches)
		return
	for(var/did in watches.Copy())
		var/datum/discord_watch/W = watches[did]
		if(!W || !W.target_mob())
			if(W)
				on_watch_reaped(W)
			watches -= did
	..()

/datum/discord_activity/ps13/proc/close_all_watch_uis(datum/discord_watch/W)
	if(!W)
		return
	if(W.modern_uis)
		for(var/wid in W.modern_uis.Copy())
			var/datum/tgui/ui = W.modern_uis[wid]
			W.modern_uis -= wid
			if(ui && !QDELETED(ui))
				ui.close(can_be_suspended = FALSE)
	close_all_windows(W)

// --- Frame Rendering (Multi-Storey + Moving Limbs) ---

/datum/discord_activity/ps13/on_before_frame(datum/discord_watch/W, mob/M, list/req)
	limbs_watched_until = world.time + PS13_DISCORD_LIMBS_WINDOW
	var/turf/center = get_turf(M)
	if(W.playing && isliving(M) && M.stat == DEAD && !M.client)
		var/datum/discord_watch/ps13/DW = W
		if(istype(DW) && DW.asked_about != REF(M))
			DW.asked_about = REF(M)
			ask_after_death(DW, M)
	if(W.playing && center && !fortress_lobby())
		var/area/cur_area = get_area(center)
		if(cur_area && cur_area != W.last_area)
			var/datum/discord_watch/ps13/PW = W
			if(istype(PW))
				PW.hear_area(cur_area)

/datum/discord_activity/ps13/prepare_atom(atom/A)
	if(A.flags_1 & OVERLAY_QUEUED_1)
		COMPILE_OVERLAYS(A)

/datum/discord_activity/ps13/is_blocked_atom(atom/movable/AM, see, list/hidden)
	if(AM.invisibility > see)
		return TRUE
	if(AM.alpha <= 0)
		// Mobs driven by moving limbs have owner.alpha = 0 while their limb_rig renders them.
		if(!ismob(AM))
			return TRUE
		var/mob/MO = AM
		if(!MO.limb_rig)
			return TRUE
	if(blocked_planes && (AM.plane in blocked_planes))
		return TRUE
	if(hidden && hidden[AM])
		return TRUE
	return FALSE

/datum/discord_activity/ps13/flick_look(atom/movable/AM, state)
	var/obj/effect/gate_leaf/leaf = AM
	return istype(leaf) && leaf.gate ? leaf.alone(state) : ..()

/datum/discord_activity/ps13/atom_glide_ds(datum/discord_watch/W, atom/movable/AM, mob/M)
	if(AM == M && W.last_walk_delay > 0)
		return round(clamp(W.last_walk_delay, 0.5, 10), 0.1)
	if(AM.glide_size > 0 && GLOB.glide_size_multiplier > 0)
		var/ds = (32 * world.tick_lag * GLOB.glide_size_multiplier) / AM.glide_size
		return round(clamp(ds, 0.5, 10), 0.1)
	if(isliving(AM))
		var/mob/living/LM = AM
		if(LM.cached_multiplicative_slowdown > 0)
			return round(clamp(LM.cached_multiplicative_slowdown, 0.5, 10), 0.1)
	return 0

/datum/discord_activity/ps13/proc/dark_app_index(datum/discord_watch/ps13/W, datum/discord_appearance_table/D, list/corners)
	// In 16 steps, so that a carried lantern doesn't send a new picture for every shade.
	var/list/steps = list()
	for(var/corner in corners)
		steps += round(corner, 17)
	if(!steps[1] && !steps[2] && !steps[3] && !steps[4])
		return 0
	var/akey = steps.Join(" ")
	var/cached = W.storey_dark_apps[akey]
	if(cached)
		return cached
	var/image/dark_img = image(null, null)
	storey_draw_dark(dark_img, steps)
	dark_img.plane = ABOVE_GAME_PLANE
	dark_img.layer = PS13_DISCORD_DARK_LAYER
	dark_img.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	dark_img.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	var/aid = D.app_index(dark_img)
	W.storey_dark_apps[akey] = aid
	return aid

/datum/discord_activity/ps13/proc/ground_app_index(datum/discord_watch/ps13/W, datum/discord_appearance_table/D, turf/T, key, list/pieces)
	if(key == "h" || key == "v")
		return 0
	var/cached = W.storey_ground_apps[key]
	if(cached)
		return cached
	if(!scratch_ground)
		scratch_ground = image(null, null)
		scratch_ground.plane = FLOOR_PLANE
		scratch_ground.layer = TURF_LAYER
	storey_draw_ground(scratch_ground, T, key, pieces)
	var/aid = D.app_index(scratch_ground)
	W.storey_ground_apps[key] = aid
	return aid

/datum/discord_activity/ps13/build_watch_frame(datum/discord_watch/W)
	if(!W)
		return null
	if(W.needs_reset())
		W.start_over()
	var/mob/M = W.target_mob()
	if(!M)
		return null
	var/datum/discord_watch/ps13/PW = istype(W, /datum/discord_watch/ps13) ? W : null
	var/datum/discord_appearance_table/D = W.dump
	var/first = !D.sent_appearances
	if(W.busy)
		W.next_whole = 0
	var/in_lobby = fortress_lobby() && isnewplayer(M)
	var/turf/center = in_lobby ? null : get_turf(M)
	var/cx = center ? center.x : 1
	var/cy = center ? center.y : 1
	var/x1 = max(1, cx - view_radius)
	var/y1 = max(1, cy - view_radius)
	var/x2 = min(world.maxx, cx + view_radius)
	var/y2 = min(world.maxy, cy + view_radius)
	var/z = center ? center.z : 1
	var/s = center ? storey_of(M) : 0
	var/see = M.see_invisible
	if(s)
		see = max(see, STOREY_INVISIBILITY)

	var/storey_changed = FALSE
	if(PW && PW.last_storey != s)
		storey_changed = TRUE
		PW.last_storey = s
		W.whole = TRUE
		W.next_whole = 0

	if(W.names_z != z || W.turf_names_told.len > 2000)
		W.turf_names_told = alist()
		W.new_turf_names = list()
		W.names_z = z

	var/me_id = W.register_thing(M)
	var/me_id_key = "[me_id]"
	var/me_name = "[M.name]"
	if(W.names_told[me_id_key] != me_name)
		W.names_told[me_id_key] = me_name
		W.new_names[me_id_key] = me_name

	var/list/storey_tiles = null
	if(center && s && GLOB.storey_pieces_count)
		if(GLOB.storey_lazy_pending)
			storey_lazy_ensure_rect(x1, y1, x2, y2, z, s)
		storey_tiles = storey_view_tiles(center, s, view_radius, view_radius, storey_lights_near(center, s, view_radius))

	var/list/tiles = (storey_tiles || storey_changed || force_whole_scan(W, M, center)) ? null : W.lively_tiles(M, center, see, view_radius)
	W.whole = !tiles
	var/list/numbers = W.near || alist()
	var/list/next_near = W.whole ? alist() : numbers
	var/list/view_cells = alist()
	var/list/new_mob_tiles = alist()
	var/list/visible_rigs = list()
	var/list/giving = W.whole ? alist() : null

	if(center)
		var/list/scan = tiles || block(locate(x1, y1, z), locate(x2, y2, z))
		for(var/turf/T as anything in scan)
			if(!isturf(T) || T.z != z)
				continue
			var/list/sinfo = storey_tiles ? storey_tiles[T] : null
			var/tkey = "[T.x],[T.y]"
			var/tname = (sinfo && sinfo[1] == "r") ? "rock wall" : (sinfo && sinfo[1] == "h" ? "" : "[T.name]")
			if(W.turf_names_told[tkey] != tname)
				W.turf_names_told[tkey] = tname
				W.new_turf_names[tkey] = tname
			var/t_app = 0
			if(sinfo && sinfo[1] != "o" && PW)
				t_app = ground_app_index(PW, D, T, sinfo[1], sinfo[3])
			else
				prepare_atom(T)
				t_app = D.app_index(T, T.appearance)
			var/list/row = list(T.x, T.y, 0, t_app)
			var/shown_storey = sinfo ? sinfo[4] : s
			var/in_sight = !sinfo ? TRUE : (!isnull(shown_storey) || sinfo[1] != "h")
			for(var/atom/movable/AM as anything in T.contents) // any storey: filtered by storey_hidden_from() below
				if(storey_hidden_from(AM, s, isnull(shown_storey) ? s : shown_storey, in_sight))
					continue
				if(is_blocked_atom(AM, see, null))
					continue
				prepare_atom(AM)
				var/no_slide = atom_step_slide(W, AM)
				var/obj_app = D.app_index(AM, AM.appearance, no_slide)
				if(!obj_app)
					continue
				var/tid = numbers[AM] || W.register_thing(AM)
				next_near[AM] = tid
				if(tid <= W.shown_at.len)
					W.shown_at[tid] = W.frame_seq
				var/id_key = "[tid]"
				var/aname = "[AM.name]"
				if(W.names_told[id_key] != aname)
					W.names_told[id_key] = aname
					W.new_names[id_key] = aname
				if(ismob(AM))
					new_mob_tiles[T] = TRUE
					var/mob/MO = AM
					if(istype(MO.limb_rig, /obj/effect/limb_rig/person/dweller))
						visible_rigs[id_key] = MO.limb_rig
				if(giving)
					note_particles(W, AM, tid, giving)
				var/glide = atom_glide_ds(W, AM, M)
				row += list(obj_app, AM.step_x || 0, AM.step_y || 0, tid, glide)
				var/obj/structure/gate/G = AM
				if(istype(G) && G.open && G.lower_gate)
					row += list(D.app_index(G.lower_gate.alone()), 0, 0, W.register_thing(G.lower_gate), 0)
			if(sinfo && PW)
				var/dark_app = dark_app_index(PW, D, sinfo[5])
				if(dark_app)
					row += list(dark_app, 0, 0, 0, 0)
			view_cells[T] = row
	W.near = next_near
	W.mob_tiles = new_mob_tiles
	if(W.whole)
		W.next_whole = world.time + whole_interval
		W.stood = center
		W.saw = see

	var/list/planes = plane_masters(W, M)
	var/new_masters = !(planes ~= W.masters)
	W.masters = planes

	var/list/out = list(
		"region" = list(x1, y1, x2, y2, z),
		"center" = list(cx, cy),
		"storey" = s,
		"see_invisible" = see,
		"me" = me_id,
		"name" = mob_display_name(M),
		"in_game" = M.client ? 1 : 0,
		"asleep" = is_mob_asleep(M) ? 1 : 0,
		"playing" = W.playing ? 1 : 0,
	)
	var/head_json = json_encode(out)
	var/changed = first || new_masters || head_json != W.last_head
	W.last_head = head_json

	var/list/new_cells = list()
	var/list/old_cells = W.cells
	for(var/turf/T as anything in view_cells)
		if(storey_changed || !(view_cells[T] ~= old_cells[T]))
			new_cells += list(view_cells[T])
			if(W.whole && !new_mob_tiles[T])
				W.next_whole = 0
	var/list/gone = list()
	if(W.whole)
		W.cells = view_cells
		for(var/turf/T as anything in old_cells)
			if(!view_cells[T])
				gone += "[T.x],[T.y]"
	else
		for(var/turf/T as anything in view_cells)
			old_cells[T] = view_cells[T]
	if(new_cells.len || gone.len)
		changed = TRUE

	if(W.playing && !first && !W.busy && !W.whole)
		for(var/tid in W.hud_things)
			if(tid <= W.shown_at.len)
				W.shown_at[tid] = W.frame_seq
	else if(W.playing)
		W.busy = FALSE
		var/list/screen_rows = list()
		var/list/next_hud = alist()
		var/list/old_hud = W.near_hud || alist()
		W.hud_things = list()
		for(var/atom/movable/S as anything in collect_hud_objects(W, M))
			if(!S || !S.screen_loc || S.invisibility > see)
				continue
			prepare_atom(S)
			var/s_app = D.app_index(S, S.appearance)
			if(!s_app)
				continue
			var/sid = old_hud[S] || W.register_thing(S)
			next_hud[S] = sid
			if(sid <= W.shown_at.len)
				W.shown_at[sid] = W.frame_seq
			W.hud_things += sid
			screen_rows += list(list(s_app, "[S.screen_loc]", sid, "[S.name]"))
		W.near_hud = next_hud
		var/screen_json = json_encode(screen_rows)
		if(screen_json != W.last_screen)
			W.last_screen = screen_json
			changed = TRUE
			out["screen"] = screen_rows
	else
		W.last_screen = null
		W.near_hud = null
		W.busy = FALSE

	// Moving limbs delta emission
	if(PW && (length(visible_rigs) || length(PW.limbs_told)))
		var/list/lnews = PW.limb_news(visible_rigs)
		if(length(lnews))
			changed = TRUE
			out["limbs"] = lnews
			if(length(PW.limb_rows))
				out["tracks"] = PW.limb_rows
				PW.limb_rows = list()
			if(!length(PW.limb_masks_sent))
				out["limb_masks"] = PS13_DISCORD_LIMB_MASKS("dwarf") // for whoever has no set of their own
			// The page gets the masks of a kind when it first sees one of them.
			var/list/sets = list()
			for(var/id in lnews)
				var/kind = lnews[id] && lnews[id]["masks"]
				if(kind && !(kind in PW.limb_masks_sent))
					PW.limb_masks_sent += kind
					sets[kind] = PS13_DISCORD_LIMB_MASKS(kind)
			if(length(sets))
				out["mask_sets"] = sets

	var/list/news = build_play_news(W, M)
	if(news)
		changed = TRUE
		out["play"] = news
	if(W.ended && !W.playing)
		changed = TRUE
		out["ended"] = W.ended
		W.ended = null
	if(W.new_names.len)
		changed = TRUE
		out["names"] = W.new_names
		W.new_names = list()
	if(W.new_turf_names.len)
		changed = TRUE
		out["turf_names"] = W.new_turf_names
		W.new_turf_names = list()
	if(extra_frame_fields(W, M, out, new_cells))
		changed = TRUE
	if(add_movements(W, out, giving))
		changed = TRUE

	if(!changed)
		return null

	out["plane_masters"] = planes
	out["cells"] = new_cells
	out["gone"] = gone
	out["delta"] = 1
	out["flat"] = 1
	out["icon_size"] = world.icon_size
	out["map_format"] = world.map_format
	out["reset"] = first ? 1 : 0
	out["appearances"] = D.unsent_appearances()
	out["icons"] = D.unsent_icons()
	D.mark_sent()
	return json_encode(out)

// --- Mob Info, HUD, Status & Stat Lines ---

/datum/discord_activity/ps13/mob_display_name(mob/M)
	return shown_account(M.real_name || M.name)

/datum/discord_activity/ps13/is_mob_asleep(mob/M)
	return (M.stat == UNCONSCIOUS || HAS_TRAIT(M, TRAIT_KNOCKEDOUT)) ? 1 : 0

/datum/discord_activity/ps13/mob_stat_value(mob/M)
	return M.stat

/datum/discord_activity/ps13/is_mob_throwing(mob/M)
	var/mob/living/carbon/C = iscarbon(M) ? M : null
	return (C && C.throw_mode) ? 1 : 0

/datum/discord_activity/ps13/proc/ensure_discord_hud(mob/M)
	if(!M || QDELETED(M) || isnewplayer(M))
		return
	if(!M.hud_used && M.hud_type)
		M.hud_used = new M.hud_type(M)
		SEND_SIGNAL(M, COMSIG_MOB_HUD_CREATED) // the mood button and other parts of the HUD join it
	if(!M.hud_used)
		return
	M.hud_used.hud_shown = TRUE
	M.hud_used.inventory_shown = TRUE
	M.hud_used.persistent_inventory_update(M)
	M.hud_used.hidden_inventory_update(M)
	M.update_health_hud()
	M.update_inv_hands()
	M.update_pull_hud_icon()
	M.update_action_buttons(FALSE)

/datum/discord_activity/ps13/collect_hud_objects(datum/discord_watch/W, mob/M)
	. = list()
	if(!M || isnewplayer(M))
		return
	var/datum/hud/H = M.hud_used
	if(!H)
		return
	H.persistent_inventory_update(M)
	H.hidden_inventory_update(M)
	H.reorganize_alerts(M)
	M.update_action_buttons(FALSE)
	if(H.hud_shown)
		for(var/atom/movable/screen/S in H.static_inventory)
			if(S && S.screen_loc && S.invisibility <= M.see_invisible)
				. += S
		if(H.inventory_shown)
			for(var/atom/movable/screen/S in H.toggleable_inventory)
				if(S && S.screen_loc && S.invisibility <= M.see_invisible)
					. += S
		if(!H.hotkey_ui_hidden)
			for(var/atom/movable/screen/S in H.hotkeybuttons)
				if(S && S.screen_loc && S.invisibility <= M.see_invisible)
					. += S
		for(var/atom/movable/screen/S in H.infodisplay)
			if(S && S.screen_loc && S.invisibility <= M.see_invisible)
				. += S
		for(var/alert_key in M.alerts)
			var/atom/movable/screen/alert/AL = M.alerts[alert_key]
			if(AL && AL.screen_loc && AL.invisibility <= M.see_invisible)
				. |= AL
		if(!H.action_buttons_hidden)
			for(var/datum/action/A as anything in M.actions)
				if(A?.button?.screen_loc)
					. |= A.button
		if(H.hide_actions_toggle && H.hide_actions_toggle.screen_loc)
			. |= H.hide_actions_toggle
	var/mob/living/L = isliving(M) ? M : null
	if(L)
		for(var/obj/item/I in L.get_equipped_items(TRUE))
			if(I && I.screen_loc)
				. |= I
	for(var/obj/item/I in M.held_items)
		if(I && I.screen_loc)
			. |= I
	var/datum/component/storage/ST = M.active_storage
	if(ST)
		var/atom/loc_atom = ST.real_location()
		if(QDELETED(loc_atom) || (!M.Adjacent(loc_atom) && !(loc_atom in M.GetAllContents())))
			ST.hide_from(M)
		else
			if(ST.boxes)
				. |= ST.boxes
			if(ST.closer)
				. |= ST.closer
			for(var/obj/item/I in loc_atom.contents)
				if(I && I.screen_loc)
					. |= I

/datum/discord_activity/ps13/switched_on_keys(datum/discord_watch/W, mob/M)
	. = list()
	if(!M || isnewplayer(M))
		return
	if(M.a_intent)
		. += M.a_intent
	var/mob/living/L = isliving(M) ? M : null
	if(L && L.resting)
		. += "prone"
	. += (M.m_intent == MOVE_INTENT_RUN) ? "run" : "walk"
	if(M.pulling)
		. += "unpull"

/datum/discord_activity/ps13/status_snapshot(datum/discord_watch/W, mob/M)
	if(fortress_lobby() && isnewplayer(M))
		var/datum/discord_watch/ps13/PW = istype(W, /datum/discord_watch/ps13) ? W : null
		var/datum/fortress_world/fw = fortress_world()
		return list(
			"name" = shown_account((PW && PW.account_key) ? PW.account_key : M.name),
			"stat" = 0,
			"condition" = "Fortress Lobby",
			"area" = fw ? "World of [fw.name]" : "Fortress Lobby",
			"fortress" = "Fortress Lobby",
			"world" = fw ? fw.name : "Fortress Lobby",
			"storey" = 0,
			"storey_name" = "Lobby",
			"asleep" = 0,
		)
	var/turf/T = get_turf(M)
	var/area/A = T ? get_area(T) : null
	var/obj/item/active = M.get_active_held_item()
	var/obj/item/inactive = M.get_inactive_held_item()
	var/mob/living/L = isliving(M) ? M : null
	var/condition = "Conscious"
	if(M.stat == DEAD)
		condition = "Dead"
	else if(M.stat == UNCONSCIOUS || HAS_TRAIT(M, TRAIT_KNOCKEDOUT))
		condition = "Unconscious"
	else if(L && L.health <= 0)
		condition = "Critical"
	else if(L && L.health < round(L.maxHealth * 0.5))
		condition = "Injured"
	var/s = storey_of(M)
	var/list/snap = list(
		"name" = M.real_name || M.name || "",
		"health" = L ? round(L.health) : 100,
		"max_health" = L ? round(L.maxHealth) : 100,
		"stat" = M.stat,
		"condition" = condition,
		"intent" = M.a_intent || INTENT_HELP,
		"zone" = M.zone_selected || BODY_ZONE_CHEST,
		"active_hand" = active ? "[active.name]" : "",
		"inactive_hand" = inactive ? "[inactive.name]" : "",
		"active_side" = (M.active_hand_index == 1) ? "Left" : "Right",
		"area" = A ? "[A.name]" : "",
		"storey" = s,
		"storey_name" = storey_name(s),
		"fortress" = embark_site()?.fortress_name || "Pocket Stronghold",
		"world" = embark_site()?.fortress_name || "Pocket Stronghold",
		"profession" = M.fortress_profession || "Dwarf",
		"resting" = (L && L.resting) ? 1 : 0,
		"pulling" = M.pulling ? "[M.pulling.name]" : "",
		"asleep" = is_mob_asleep(M) ? 1 : 0,
		"stance" = (L && L.body_position == LYING_DOWN) ? "prone" : "stand",
		"speed" = (M.m_intent == MOVE_INTENT_RUN) ? "run" : "walk",
	)
	if(ishuman(M))
		var/mob/living/carbon/human/H = M
		snap["hunger"] = clamp(round(H.nutrition * 100 / NUTRITION_LEVEL_FULL), 0, 100)
		snap["thirst"] = clamp(round(H.hydration * 100 / HYDRATION_LEVEL_HYDRATED), 0, 100)
		snap["blood"] = clamp(round(H.blood_volume * 100 / BLOOD_VOLUME_NORMAL), 0, 100)
		snap["stamina"] = clamp(round(100 - H.getStaminaLoss()), 0, 100)
		var/datum/component/mood/MC = H.GetComponent(/datum/component/mood)
		if(MC)
			var/static/list/mood_names = list("Despairing", "Miserable", "Very Unhappy", "Unhappy", "Neutral", "Content", "Happy", "Joyful", "Ecstatic")
			snap["mood"] = mood_names[clamp(MC.mood_level, 1, length(mood_names))]
	return snap

/datum/discord_activity/ps13/stat_lines_for(datum/discord_watch/W, mob/M)
	var/list/lines = list()
	if(fortress_lobby())
		var/datum/fortress_store/store = GLOB.fortress_store
		var/datum/fortress_world/fw = fortress_world()
		if(fw)
			lines += "World: [fw.name]"
		if(store)
			lines += "Fortresses running: [store.running_count()] / [store.max_running]"
		var/datum/discord_watch/ps13/PW = istype(W, /datum/discord_watch/ps13) ? W : null
		var/key = PW?.account_key
		var/datum/fortress_party/party = key ? fortress_party_of(key) : null
		if(party)
			lines += "Party: [length(party.members)]/7 (Leader: [party.leader])"
		return lines
	var/datum/embark_site/site = embark_site()
	var/datum/fortress_state/fort = GLOB.fortress
	var/fname = site?.fortress_name || "Pocket Stronghold"
	if(fort)
		lines += "[fname] ([capitalize(fort.title_name())]) - [fort.date_text()]"
		lines += "Storey: [storey_name(storey_of(M))] | Pop: [fort.population()] | Wealth: [round(fort.created_wealth)]"
		if(fort.siege && length(fort.siege.living()))
			lines += "THREAT: [fort.siege.civ || fort.siege.race || "Hostile"] [fort.siege.siege ? "siege" : "raid"] ([length(fort.siege.living())])"
	else
		lines += "[fname] | Storey: [storey_name(storey_of(M))]"
	return lines

// --- Play Lifecycle & Controls ---

/datum/discord_activity/ps13/on_play_start(datum/A, datum/discord_watch/W, mob/M, list/req)
	var/datum/discord_watch/ps13/PW = istype(W, /datum/discord_watch/ps13) ? W : null
	if(fortress_lobby())
		open_lobby_window(PW)
		return
	if(ishuman(M))
		wake_for_browser(M, W.discord_id, PW ? PW.account_key : resolve_account_key(W.discord_id))
	ensure_discord_hud(M)
	if(PW)
		PW.hear_area(get_area(M))
	var/fname = embark_site()?.fortress_name || "Pocket Stronghold"
	W.push_line(span_notice("<b>Playing in [html_encode(fname)]</b> as [html_encode(M.real_name)] ([storey_name(storey_of(M))])."))

/datum/discord_activity/ps13/on_play_stop(datum/A, datum/discord_watch/W, mob/M, list/req)
	if(M && M.active_storage)
		M.active_storage.hide_from(M)
	close_all_watch_uis(W)
	if(ishuman(M) && !M.client && !QDELETED(M) && M.stat != DEAD && fortress_slot_world())
		var/mob/living/carbon/human/H = M
		if(dwarf_ai_allowed(H))
			dwarf_ai_take(H)
		else
			dwarf_ai_release(H)

/datum/discord_activity/ps13/build_menu_things(datum/discord_watch/W, mob/M, list/req)
	if(fortress_lobby())
		return list()
	var/list/things = list()
	var/atom/target = W.resolve_thing(text2num("[req["id"]]"))
	var/turf/T = target ? get_turf(target) : null
	var/nx = text2num("[req["x"]]")
	var/ny = text2num("[req["y"]]")
	if(!T && isnum(nx) && isnum(ny))
		var/turf/center = get_turf(M)
		if(center)
			T = locate(round(nx), round(ny), center.z)
	var/s = storey_of(M)
	var/see = s ? max(M.see_invisible, STOREY_INVISIBILITY) : M.see_invisible
	var/list/candidates = list()
	if(T && (!target || isturf(target) || isturf(target.loc)))
		if(s)
			STOREY_ENSURE(T, s)
		if(target && !isturf(target) && !storey_hidden_from(target, s, s, TRUE))
			candidates += target
		for(var/atom/movable/AM in T.contents) // any storey: filtered by storey_hidden_from() below
			if(AM == target || storey_hidden_from(AM, s, s, TRUE) || is_blocked_atom(AM, see, null))
				continue
			candidates += AM
		candidates += T
	else if(target)
		candidates += target
	if(!(M in candidates) && (!target || get_turf(M) == T))
		candidates += M
	for(var/atom/A in candidates)
		if(things.len >= 40)
			break
		if(ismovable(A))
			var/atom/movable/AM = A
			if(AM.screen_loc)
				continue
		var/list/commands = atom_menu_commands(W, M, A)
		commands += verbs_of(W, M, A)
		var/list/entry = list(
			"id" = isturf(A) ? 0 : W.menu_id(A),
			"x" = A.x,
			"y" = A.y,
			"name" = (A == M) ? "[A.name] (you)" : "[A.name]",
			"commands" = commands,
		)
		if(A == target)
			entry["here"] = 1
		if(A == M)
			entry["me"] = 1
		things += list(entry)
	return things

/datum/discord_activity/ps13/is_safe_verb(mob/M, atom/A, P)
	if(!..() || M.stat == DEAD)
		return FALSE
	var/id = discord_activity_verb_id(P)
	var/static/list/blocked = list(
		"examinate", "pointed", "say", "me", "ooc", "looc", "who", "ahelp", "adminhelp",
		"toggle_hotkey_verbs", "up", "down", "quick_equip", "mode", "resist",
		"ghost", "observe", "suicide", "reset_perspective", "fortress_menu_verb",
		"abandon_mob", "button_pressed_f12", "say_verb", "me_verb", "pray", "pray_wrapper", // the page has its own, or they need a client
		"fortress_overview", "sit_on_ground", // already among the fortress commands
	)
	if(lowertext(id) in blocked)
		return FALSE
	// What someone carries can't be picked up again, and nobody pulls themselves.
	if(id in list("verb_pickup", "move_to_top"))
		return isturf(A.loc)
	return !(id == "pulled" && A == M)

/datum/discord_activity/ps13/verbs_of(datum/discord_watch/W, mob/M, atom/A)
	. = list()
	if(!M || !A || !islist(A.verbs) || !verb_reach(M, A))
		return
	var/carried = (A == M) || (!isturf(A) && !isturf(A.loc))
	if(!carried && isitem(A))
		return
	return ..()

/datum/discord_activity/ps13/atom_menu_commands(datum/discord_watch/W, mob/M, atom/A)
	. = list("examinate" = "Examine", "pointed" = "Point To")
	if(!isturf(A))
		var/atom/movable/AM = A
		if(A != M && isturf(A.loc) && !AM.anchored && same_storey(M, A) && M.Adjacent(A))
			.["pulled"] = "Pull"
		if(A != M && within_reach(M, A, 1) && M.Adjacent(A))
			.["interact"] = "Interact / Use"

/datum/discord_activity/ps13/session_commands(datum/discord_watch/W, mob/M)
	if(fortress_lobby())
		return list(
			"Fortress Lobby" = list(
				"fortress_lobby_dash" = "Fortress Lobby Dashboard",
				"fortress_world_map" = "World Map",
				"fortress_roster" = "Fortress Roster",
				"fortress_embark" = "Quick Embark",
				"fortress_menu" = "Fortress Menu",
			),
			"Session" = list(
				"discord_who" = "Who",
				"discord_ooc" = "OOC",
				"discord_help" = "Help",
			),
		)
	var/list/fort_cmds = list(
		"fortress_overview" = "Fortress Overview",
		"fortress_emotes" = "Emotes",
		"fortress_ground" = "Sit on the Ground",
		"fortress_climb" = "Climb Nearby Ladder",
	)
	if(M.stat == DEAD)
		fort_cmds = list()
		if(can_play_another(W, M))
			fort_cmds["fortress_new_dwarf"] = "Play Another Dwarf"
	if(fortress_slot_world())
		fort_cmds["fortress_return_lobby"] = "Return to Lobby"
	return list(
		"Fortress" = fort_cmds,
		"Session" = list(
			"discord_who" = "Who",
			"discord_ooc" = "OOC",
			"discord_looc" = "LOOC",
			"discord_help" = "Help",
		),
	)

/datum/discord_activity/ps13/carried_objects(mob/M)
	. = list()
	if(!M || isnewplayer(M))
		return
	var/obj/item/ah = M.get_active_held_item()
	var/obj/item/ih = M.get_inactive_held_item()
	if(ah)
		. |= ah
	if(ih)
		. |= ih
	var/mob/living/L = isliving(M) ? M : null
	if(L)
		for(var/obj/item/I in L.get_equipped_items(TRUE))
			if(I)
				. |= I

/datum/discord_activity/ps13/can_act(datum/discord_watch/W, mob/M)
	if(!M || QDELETED(M))
		return FALSE
	if(fortress_lobby() && isnewplayer(M))
		return TRUE
	return M.stat == CONSCIOUS

/// The dead and the sleeping still reach the lobby, the chat outside the game and a new dwarf.
/datum/discord_activity/ps13/command_refusal(datum/discord_watch/W, mob/M, list/row)
	if(can_act(W, M))
		return null
	var/static/list/always = list("fortress_new_dwarf", "fortress_return_lobby", "discord_who", "discord_ooc", "discord_help")
	if(!M || QDELETED(M))
		return TRUE
	if(row["verb"] in always)
		return null
	return span_warning("You can't do that while you are [M.stat == DEAD ? "dead" : "unconscious"].")

/// What handle_press() knows. Run also stands for Sprint, and Lie for Crouch: here they are the same.
/datum/discord_activity/ps13/offered_presses(datum/discord_watch/W, mob/M)
	var/static/list/offered = list(
		"help", "disarm", "grab", "harm", "use", "swap", "drop", "throw", "equip", "run", "prone",
		"resist", "unpull", "bag", "belt", "pockets", "buckle", "attack", "face",
	)
	return offered

/// Whether the walking keys do anything. What holds someone is left to walk_step(), which frees them or drives what they sit in.
/datum/discord_activity/ps13/can_walk(datum/discord_watch/W, mob/M, d)
	if(!M || QDELETED(M) || fortress_lobby() || isnewplayer(M))
		return FALSE
	var/mob/living/L = isliving(M) ? M : null
	if(L && (L.stat != CONSCIOUS || L.notransform || (!L.buckled && !(L.mobility_flags & MOBILITY_MOVE))))
		return FALSE
	return TRUE

/datum/discord_activity/ps13/walk_step(datum/discord_watch/W, mob/M, d)
	if(fortress_lobby() || isnewplayer(M))
		return FALSE
	var/mob/living/L = isliving(M) ? M : null
	if(L)
		if(L.stat != CONSCIOUS || L.notransform)
			return FALSE
		if(L.pulledby && !(L.pulledby == L.pulling && L.pulledby.grab_state == GRAB_PASSIVE))
			if(L.incapacitated(ignore_restraints = TRUE))
				W.next_move = world.time + 1 SECONDS
				return FALSE
			if(HAS_TRAIT(L, TRAIT_RESTRAINED))
				W.next_move = world.time + 1 SECONDS
				to_chat(L, span_warning("You are unable to move! Someone is restraining you!"))
				return FALSE
			if(L.resist_grab(TRUE))
				W.next_move = world.time + 4 SECONDS
				return FALSE
		if(L.buckled)
			W.next_move = world.time + max(world.tick_lag, L.cached_multiplicative_slowdown || 1.5)
			L.buckled.relaymove(L, d)
			return TRUE
		if(!(L.mobility_flags & MOBILITY_MOVE))
			return FALSE
		if(isobj(L.loc) || ismob(L.loc))
			var/atom/O = L.loc
			W.next_move = world.time + max(world.tick_lag, L.cached_multiplicative_slowdown || 1.5)
			O.relaymove(L, d)
			return TRUE
	var/add_delay = max(world.tick_lag, M.cached_multiplicative_slowdown || 1.5)
	if(NSCOMPONENT(d) && EWCOMPONENT(d))
		add_delay *= 1.41421356
	M.set_glide_size(DELAY_TO_GLIDE_SIZE(add_delay))
	W.last_walk_delay = add_delay
	W.next_move = world.time + add_delay
	var/old_loc = M.loc
	var/moved = step(M, d)
	if(moved)
		if(M.throwing)
			M.throwing.finalize(FALSE)
		var/atom/movable/P = M.pulling
		if(P && !ismob(P) && P.density && M.loc != old_loc)
			M.setDir(turn(M.dir, 180))
		W.busy = TRUE
	return moved

/datum/discord_activity/ps13/handle_say(datum/discord_watch/W, mob/M, text)
	if(world.time < W.next_speech)
		return FALSE
	var/msg = copytext_char(trim("[text]"), 1, 256)
	if(!length(msg))
		return FALSE
	W.next_speech = world.time + 5
	if(fortress_lobby() || isnewplayer(M))
		if(!GLOB.ooc_allowed)
			W.push_line(span_warning("OOC is globally muted."))
			return TRUE
		var/sender = ps13_discord_account_key_for(M) || M.name
		to_chat(world, "<span class='ooc'><span class='prefix'>OOC:</span> <EM>[html_encode(shown_account(sender))]:</EM> <span class='message'>[sanitize(msg)]</span></span>")
		return TRUE
	if(GLOB.say_disabled)
		return FALSE
	if(M.stat != CONSCIOUS)
		W.push_line(span_warning("You can't speak while you are [M.stat == DEAD ? "dead. Everyone hears OOC" : "unconscious"]."))
		return FALSE
	M.say(msg) // makes the text safe itself
	return TRUE

/datum/discord_activity/ps13/handle_emote(datum/discord_watch/W, mob/M, text)
	if(fortress_lobby() || isnewplayer(M) || GLOB.say_disabled || M.stat != CONSCIOUS || world.time < W.next_speech)
		return FALSE
	var/msg = sanitize(copytext_char(trim("[text]"), 1, 256))
	if(!length(msg))
		return FALSE
	W.next_speech = world.time + 5
	M.emote("me", 1, msg, TRUE)
	return TRUE

/datum/discord_activity/ps13/proc/_open_slot_storage(mob/M, slot_id)
	var/obj/item/I = M.get_item_by_slot(slot_id)
	if(!I)
		return FALSE
	var/datum/component/storage/ST = I.GetComponent(/datum/component/storage)
	if(ST)
		return ST.show_to(M)
	return FALSE

/datum/discord_activity/ps13/handle_press(datum/discord_watch/W, mob/M, key)
	if(fortress_lobby() || isnewplayer(M))
		return FALSE
	var/static/list/zones = list(
		"zone8" = list(BODY_ZONE_HEAD, BODY_ZONE_PRECISE_MOUTH, BODY_ZONE_PRECISE_EYES),
		"zone5" = list(BODY_ZONE_CHEST),
		"zone2" = list(BODY_ZONE_PRECISE_GROIN),
		"zone4" = list(BODY_ZONE_R_ARM, BODY_ZONE_PRECISE_R_HAND),
		"zone6" = list(BODY_ZONE_L_ARM, BODY_ZONE_PRECISE_L_HAND),
		"zone1" = list(BODY_ZONE_R_LEG, BODY_ZONE_PRECISE_R_FOOT),
		"zone3" = list(BODY_ZONE_L_LEG, BODY_ZONE_PRECISE_L_FOOT),
	)
	var/list/parts = zones[key]
	if(parts)
		var/next_zone = parts[(parts.Find(M.zone_selected) % parts.len) + 1]
		var/atom/movable/screen/zone_sel/ZS = M.hud_used?.zone_select
		if(istype(ZS))
			ZS.set_selected_zone(next_zone, M)
		else
			M.zone_selected = next_zone
		return TRUE
	var/mob/living/L = isliving(M) ? M : null
	var/mob/living/carbon/C = iscarbon(M) ? M : null
	switch(key)
		if("help", "disarm", "grab", "harm")
			M.a_intent_change(key)
			return TRUE
		if("swap")
			M.swap_hand()
			return TRUE
		if("drop")
			if(M.stat == CONSCIOUS)
				M.dropItemToGround(M.get_active_held_item())
			return TRUE
		if("use")
			M.mode()
			return TRUE
		if("throw")
			if(C && M.stat == CONSCIOUS)
				C.toggle_throw_mode()
			return TRUE
		if("equip")
			M.quick_equip()
			return TRUE
		if("run", "sprint")
			M.toggle_move_intent(M)
			return TRUE
		if("crouch", "prone")
			if(L)
				L.set_resting(!L.resting, FALSE)
			return TRUE
		if("resist")
			if(L)
				L.resist()
			return TRUE
		if("unpull")
			M.stop_pulling()
			return TRUE
		if("bag")
			return _open_slot_storage(M, ITEM_SLOT_BACK)
		if("belt")
			return _open_slot_storage(M, ITEM_SLOT_BELT)
		if("pockets")
			return _open_slot_storage(M, ITEM_SLOT_LPOCKET) || _open_slot_storage(M, ITEM_SLOT_RPOCKET) || _open_slot_storage(M, ITEM_SLOT_ICLOTHING)
		if("buckle")
			if(L?.buckled)
				L.resist()
				return TRUE
			var/turf/T = get_turf(M)
			if(T && L)
				for(var/obj/structure/chair/CH in storey_contents(T, L))
					CH.MouseDrop_T(L, L)
					return TRUE
				W.push_line(span_notice("There is no seat here."))
			return FALSE
		if("attack")
			if(M.stat == CONSCIOUS)
				var/turf/front = get_step(M, M.dir)
				if(front)
					var/mob/living/target = locate(/mob/living) in storey_contents(front, M)
					var/atom/hit = target || front
					hit.Click(front, "mapwindow.map", "left=1;button=left;icon-x=16;icon-y=16")
					return TRUE
			return FALSE
		if("face")
			M.setDir(turn(M.dir, 90))
			return TRUE
	return FALSE

/datum/discord_activity/ps13/handle_verb(datum/discord_watch/W, mob/M, list/row)
	var/vid = row["verb"]
	var/atom/target = row["own"] ? M : W.resolve_thing(text2num("[row["id"]]"))
	var/datum/discord_watch/ps13/PW = istype(W, /datum/discord_watch/ps13) ? W : null
	switch(vid)
		if("fortress_lobby_dash")
			if(fortress_lobby() && PW)
				open_lobby_window(PW)
				return TRUE
		if("fortress_world_map")
			if(fortress_lobby() && isnewplayer(M))
				var/mob/dead/new_player/NP = M
				NP.fortress_world_map()
				return TRUE
		if("fortress_roster")
			if(fortress_lobby() && isnewplayer(M))
				var/mob/dead/new_player/NP = M
				NP.fortress_roster()
				return TRUE
		if("fortress_embark")
			if(fortress_lobby() && isnewplayer(M))
				var/mob/dead/new_player/NP = M
				INVOKE_ASYNC(NP, TYPE_PROC_REF(/mob/dead/new_player, fortress_embark))
				return TRUE
		if("fortress_menu")
			if(fortress_lobby() && isnewplayer(M))
				var/mob/dead/new_player/NP = M
				INVOKE_ASYNC(NP, TYPE_PROC_REF(/mob/dead/new_player, fortress_menu))
				return TRUE
		if("fortress_overview")
			if(!fortress_lobby() && GLOB.fortress_overview_panel)
				GLOB.fortress_overview_panel.ui_interact(M)
				return TRUE
		if("fortress_emotes")
			if(!fortress_lobby() && M.hud_used)
				for(var/atom/movable/screen/emote_button/EB in M.hud_used.infodisplay)
					EB.ui_interact(M)
					return TRUE
		if("fortress_ground")
			if(!fortress_lobby() && ishuman(M))
				_discord_ground_async(W, M)
				return TRUE
		if("fortress_climb")
			if(!fortress_lobby() && isliving(M))
				var/turf/here = get_turf(M)
				if(here)
					var/s = storey_of(M)
					for(var/turf/T in range(1, here))
						for(var/obj/structure/storey/ladder/L in T) // any storey: filtered by ladder ends below
							if(L.storey == s || L.from_storey == s)
								INVOKE_ASYNC(L, TYPE_PROC_REF(/atom, attack_hand), M)
								return TRUE
				W.push_line(span_notice("There is no ladder within reach on [storey_name(storey_of(M))]."))
				return TRUE
		if("fortress_new_dwarf")
			if(PW)
				play_another(PW, M)
				return TRUE
		if("fortress_return_lobby")
			if(fortress_slot_world() && PW)
				_return_to_lobby_async(PW, M)
				return TRUE
		if("discord_who")
			var/list/names = list()
			for(var/client/C as anything in GLOB.clients)
				names |= "<b>[html_encode(C.key)]</b>"
			for(var/key in ps13_discord_player_keys())
				names += "<b>[html_encode(shown_account(key))]</b> (browser)"
			W.push_line("<b>Current Players:</b> [length(names) ? jointext(names, ", ") : "None"] (Total: [length(names)])")
			return TRUE
		if("discord_ooc")
			if(!GLOB.ooc_allowed)
				W.push_line(span_warning("OOC is globally muted."))
				return TRUE
			_discord_ooc_async(W, M)
			return TRUE
		if("discord_looc")
			if(!GLOB.ooc_allowed)
				W.push_line(span_warning("LOOC is globally muted."))
				return TRUE
			_discord_looc_async(W, M)
			return TRUE
		if("discord_help")
			W.push_line(span_notice("<b>Controls:</b> WASD/arrows move (walk onto stairs to change storeys), left-click interacts/mines, right-click opens menu, Tab opens commands, ? shows keys, T talks."))
			return TRUE
		if("examinate", "examine")
			if(target)
				M.examinate(target)
				return TRUE
		if("pointed")
			if(target)
				M.pointed(target)
				return TRUE
		if("pulled")
			var/mob/living/L = isliving(M) ? M : null
			if(L && ismovable(target) && target != M && same_storey(M, target) && M.Adjacent(target))
				L.pulled(target)
				return TRUE
		if("interact")
			if(target && within_reach(M, target, 1) && M.Adjacent(target))
				if(!target.attack_hand(M))
					target.ui_interact(M)
				return TRUE
	return ..()

/// Whether someone whose dwarf died may go on as another here. Adventurers go back to the lobby instead.
/datum/discord_activity/ps13/proc/can_play_another(datum/discord_watch/W, mob/M)
	return W && M && !QDELETED(M) && M.stat == DEAD && !fortress_lobby() && !GLOB.adventure && !CONFIG_GET(flag/norespawn)

/// Asks once per body what a player wants to do now that it is dead.
/datum/discord_activity/ps13/proc/ask_after_death(datum/discord_watch/ps13/W, mob/M)
	set waitfor = FALSE
	var/list/choices = list("Stay here") // first, for whoever was still typing
	if(can_play_another(W, M))
		choices += "Play another dwarf"
	if(fortress_slot_world())
		choices += "Return to lobby"
	if(length(choices) < 2)
		return
	var/choice = W.answer_prompt("[M.real_name || M.name] is dead. What do you want to do? You can also choose later from the commands.", "You died", choices[1], "anything", choices, FALSE)
	if(QDELETED(M) || W.target_mob() != M || M.stat != DEAD)
		return
	switch(choice)
		if("Play another dwarf")
			play_another(W, M)
		if("Return to lobby")
			leave_for_lobby(W, M)

/// Moves the view and the controls from a dead dwarf to the next one: a waiting one, a settler nobody plays, or a new arrival.
/datum/discord_activity/ps13/proc/play_another(datum/discord_watch/ps13/W, mob/M)
	if(!can_play_another(W, M) || !W.playing || W.target_mob() != M)
		return FALSE
	var/account_key = W.account_key || resolve_account_key(W.discord_id)
	var/mob/living/carbon/human/H = claim_or_spawn_dwarf(W.discord_id, account_key)
	if(!H)
		W.push_line(span_warning("There is no place for another dwarf here right now. Try again in a moment."))
		return FALSE
	close_all_watch_uis(W)
	W.walk_dir = 0
	W.set_target(H)
	W.start_over()
	W.busy = TRUE
	wake_for_browser(H, W.discord_id, account_key)
	ensure_discord_hud(H)
	W.push_line(span_boldnotice("You are now [html_encode(H.real_name)] ([storey_name(storey_of(H))])."))
	return TRUE

/datum/discord_activity/ps13/proc/_return_to_lobby_async(datum/discord_watch/ps13/W, mob/M)
	set waitfor = FALSE
	var/away = "Go back to the lobby? The fortress goes on without you."
	if(isliving(M) && M.stat != DEAD)
		away = "Go back to the lobby? Your dwarf rests or works while you are away, as set in the roster."
	var/choice = W.answer_prompt(away, "Return to Lobby", "Stay", "anything", list("Go back", "Stay"), TRUE)
	if(choice != "Go back" || !W || QDELETED(M))
		return
	leave_for_lobby(W, M)

/datum/discord_activity/ps13/proc/leave_for_lobby(datum/discord_watch/ps13/W, mob/M)
	var/port = embark_site()?.lobby_port
	returned_to_lobby[W.discord_id] = TRUE
	if(ishuman(M) && !M.client && M.stat != DEAD)
		var/mob/living/carbon/human/H = M
		if(dwarf_ai_allowed(H))
			dwarf_ai_take(H)
		else
			dwarf_ai_release(H)
	if(port)
		W.push_line(span_boldnotice("Returning to the fortress lobby..."))
		W.transfer_to = "[port]"
		W.busy = TRUE
	else
		close_watch(W, "You left for the lobby.")

/datum/discord_activity/ps13/proc/_discord_ooc_async(datum/discord_watch/W, mob/M)
	set waitfor = FALSE
	var/msg = W.answer_prompt("What do you want to say in OOC?", "OOC", null, "text", null, TRUE)
	if(!istext(msg) || !W.playing || QDELETED(M))
		return
	msg = sanitize(trim(copytext_char(msg, 1, 513)))
	if(!length(msg))
		return
	var/sender = ps13_discord_account_key_for(M) || M.real_name || M.name
	to_chat(world, "<span class='ooc'><span class='prefix'>OOC:</span> <EM>[html_encode(shown_account(sender))]:</EM> <span class='message'>[msg]</span></span>")

/// Asks a browser player how to rest on the ground (limb_floor.dm).
/datum/discord_activity/ps13/proc/_discord_ground_async(datum/discord_watch/W, mob/living/carbon/human/H)
	set waitfor = FALSE
	var/list/choices = H.ground_rest_choices()
	if(!length(choices))
		return
	var/choice = W.answer_prompt("How do you want to rest?", "Sit on the Ground", null, "anything", choices, TRUE)
	if(!istext(choice) || !(choice in choices) || !W.playing || QDELETED(H))
		return
	H.ground_rest_chosen(choice)

/datum/discord_activity/ps13/proc/_discord_looc_async(datum/discord_watch/W, mob/M)
	set waitfor = FALSE
	var/msg = W.answer_prompt("What do you want to say in Local OOC?", "LOOC", null, "text", null, TRUE)
	if(!istext(msg) || !W.playing || QDELETED(M))
		return
	msg = sanitize(trim(copytext_char(msg, 1, 513)))
	if(!length(msg))
		return
	var/turf/T = get_turf(M)
	if(!T)
		return
	var/sender = M.real_name || M.name
	for(var/mob/HM in hearers(7, T))
		to_chat(HM, "<span class='ooc'><span class='looc'><span class='prefix'>LOOC:</span> <EM>[html_encode(shown_account(sender))]:</EM> <span class='message'>[msg]</span></span></span>")

/datum/discord_activity/ps13/handle_window_close(datum/discord_watch/W, mob/M, window_id)
	if(W.modern_uis && W.modern_uis[window_id])
		var/datum/tgui/ui = W.modern_uis[window_id]
		W.modern_uis -= window_id
		if(ui && !QDELETED(ui))
			ui.close(can_be_suspended = FALSE)
	return ..()

/datum/discord_activity/ps13/handle_tgui_message(datum/discord_watch/W, mob/M, datum/ui_obj, msg_type, list/payload, list/params)
	var/datum/tgui/ui = ui_obj
	if(!istype(ui) || QDELETED(ui))
		return FALSE
	ui.on_message(msg_type, payload, params)
	return TRUE

// --- Fortress Lobby HTML Dashboard Builder & Topic Handler ---

/datum/discord_activity/ps13/proc/build_lobby_window_html(datum/discord_watch/ps13/W)
	if(!W.lobby_window)
		W.lobby_window = new(W)
	var/src_ref = REF(W.lobby_window)
	var/key = W.account_key || resolve_account_key(W.discord_id)
	var/datum/fortress_store/store = GLOB.fortress_store
	store?.load()
	var/datum/fortress_world/fw = fortress_world()
	var/datum/fortress_party/party = fortress_party_of(key)
	var/list/member_names = list()
	for(var/member in party?.members)
		member_names += member == key ? "you" : shown_account(member)

	var/list/html = list()
	html += "<!DOCTYPE html><html><head><meta charset='utf-8'><title>Pocket Stronghold 13 - Fortress Lobby</title>"
	html += "<style>"
	html += "body{background:#12151a;color:#e6edf3;font-family:sans-serif;font-size:13px;margin:12px;}"
	html += "h2{font-size:16px;margin:0 0 6px 0;color:#e5c07b;}"
	html += "h3{font-size:13px;margin:12px 0 6px 0;color:#cbd5e1;border-bottom:1px solid #2b3440;padding-bottom:3px;}"
	html += ".bar{display:flex;flex-wrap:wrap;gap:6px;margin:8px 0 10px 0;}"
	html += ".card{background:#1a2029;border:1px solid #2b3440;border-radius:4px;padding:8px;margin-bottom:6px;}"
	html += ".banner{background:#1f2e24;border:1px solid #2ea043;border-radius:4px;padding:8px;margin-bottom:8px;color:#b7f5c4;}"
	html += ".meta{color:#9aa7b8;font-size:11px;margin-top:2px;}"
	html += ".badge{display:inline-block;padding:1px 5px;border-radius:3px;font-size:10px;margin-left:5px;}"
	html += ".b-run{background:#238636;color:#fff;}.b-wait{background:#9e6a03;color:#fff;}.b-park{background:#384454;color:#d0d7de;}.b-fall{background:#8b2635;color:#fff;}"
	html += "a.btn{display:inline-block;background:#2d3748;color:#e6edf3;text-decoration:none;padding:4px 9px;border-radius:3px;font-size:12px;margin-right:4px;margin-top:4px;border:1px solid #4a5568;}"
	html += "a.btn-go{background:#238636;border-color:#2ea043;color:#fff;font-weight:bold;}"
	html += "a.btn-gold{background:#9e6a03;border-color:#bb8009;color:#fff;font-weight:bold;}"
	html += "</style></head><body>"

	html += "<h2>Pocket Stronghold 13 &mdash; Fortress Lobby</h2>"
	html += "<div class='meta'>Signed in as <b>[html_encode(shown_account(key))]</b>"
	if(fw)
		html += " &bull; World: <b>[html_encode(fw.name)]</b>"
	if(store)
		html += " &bull; Slots running: <b>[store.running_count()] / [store.max_running]</b>"
	html += "</div>"

	if(W.waiting_fortress_id && store)
		var/datum/fortress_record/wrec = store.get(W.waiting_fortress_id)
		if(wrec && !wrec.deleted)
			html += "<div class='banner'>Waiting for <b>[html_encode(wrec.name)]</b> ([html_encode(wrec.state_text())]). You will enter automatically once its slot is ready.</div>"

	html += "<div class='bar'>"
	html += "<a class='btn btn-gold' href='byond://?src=[src_ref]&amp;act=world_map'>World Map &amp; Embark</a>"
	html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=quick_embark'>Find a Site</a>"
	html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=roster'>Fortress Roster</a>"
	html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=refresh'>Refresh</a>"
	html += "</div>"

	html += "<h3>Party</h3><div class='card'>"
	if(!party)
		html += "<div class='meta'>You are not in a party. Embark alone or gather up to 7 dwarves first.</div>"
		html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=party_create'>Create a Party</a>"
	else
		html += "<div><b>Leader:</b> [party.leader == key ? "you" : html_encode(shown_account(party.leader))] &bull; <b>Members ([length(party.members)]/7):</b> [html_encode(jointext(member_names, ", "))]</div>"
		if(party.leader == key)
			html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=party_invite'>Invite Player</a>"
			if(length(party.members) > 1)
				html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=party_kick'>Remove Member</a>"
				html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=party_lead'>Hand Over Lead</a>"
		html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=party_leave'>Leave Party</a>"
	html += "</div>"

	html += "<h3>Fortresses</h3>"
	if(!store || !length(store.records))
		html += "<div class='card'><div class='meta'>No fortresses have been founded yet. Open the World Map to strike the earth!</div></div>"
	else
		for(var/id in store.records)
			var/datum/fortress_record/rec = store.records[id]
			if(!rec || rec.deleted)
				continue
			var/fallen = store.is_fallen(rec)
			var/badge_cls = fallen ? "b-fall" : (rec.state == FORTRESS_STATE_RUNNING ? "b-run" : (rec.state == FORTRESS_STATE_PARKED ? "b-park" : "b-wait"))
			var/badge_txt = fallen ? "fallen" : rec.state_text()
			var/access = rec.is_member(key) ? "yours" : (rec.admits(key) ? "open" : "private")
			html += "<div class='card'>"
			html += "<b>[html_encode(rec.name)]</b><span class='badge [badge_cls]'>[html_encode(badge_txt)]</span>"
			html += "<div class='meta'>Leader: [rec.owner == key ? "you" : html_encode(shown_account(rec.owner))] &bull; [length(rec.members)] member[length(rec.members) == 1 ? "" : "s"] &bull; [access]</div>"
			if(fallen)
				html += "<a class='btn btn-gold' href='byond://?src=[src_ref]&amp;act=reclaim&amp;id=[url_encode(rec.id)]'>Reclaim Ruins</a>"
			else if(W.waiting_fortress_id == rec.id)
				html += "<div class='meta'>You are waiting to enter.</div>"
			else if(rec.admits(key))
				var/go_label = (rec.state == FORTRESS_STATE_RUNNING) ? "Enter Fortress" : (rec.state == FORTRESS_STATE_PARKED ? "Wake &amp; Join" : "Queue to Join")
				html += "<a class='btn btn-go' href='byond://?src=[src_ref]&amp;act=join&amp;id=[url_encode(rec.id)]'>[go_label]</a>"
			else
				html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=request&amp;id=[url_encode(rec.id)]'>Ask to Join</a>"
			html += "<a class='btn' href='byond://?src=[src_ref]&amp;act=chronicle&amp;id=[url_encode(rec.id)]'>Chronicle</a>"
			html += "</div>"

	html += "</body></html>"
	return jointext(html, "\n")

/datum/discord_activity/ps13/proc/open_lobby_window(datum/discord_watch/ps13/W)
	if(!istype(W) || !fortress_lobby())
		return FALSE
	var/html = build_lobby_window_html(W)
	if(W.open_page(PS13_DISCORD_LOBBY_WINDOW, "Fortress Lobby", 580, 560, html, FALSE, null, REF(W.lobby_window)))
		W.busy = TRUE
		return TRUE
	return FALSE

/datum/discord_activity/ps13/proc/handle_lobby_topic(datum/discord_watch/ps13/W, list/params)
	if(!W || !islist(params) || !fortress_lobby())
		return FALSE
	var/mob/dead/new_player/discord/NP = W.target_mob()
	if(!istype(NP) || QDELETED(NP))
		return FALSE
	var/key = NP.account_key()
	var/datum/fortress_store/store = GLOB.fortress_store
	switch(params["act"])
		if("refresh")
			open_lobby_window(W)
			return TRUE
		if("world_map")
			NP.fortress_world_map()
			return TRUE
		if("quick_embark")
			INVOKE_ASYNC(NP, TYPE_PROC_REF(/mob/dead/new_player, fortress_embark))
			return TRUE
		if("roster")
			NP.fortress_roster()
			return TRUE
		if("party_create")
			if(!fortress_party_of(key))
				new /datum/fortress_party(key)
				to_chat(NP, span_notice("You lead a new party."))
			open_lobby_window(W)
			return TRUE
		if("party_invite")
			INVOKE_ASYNC(NP, TYPE_PROC_REF(/mob/dead/new_player, fortress_invite))
			return TRUE
		if("party_kick")
			INVOKE_ASYNC(NP, TYPE_PROC_REF(/mob/dead/new_player, fortress_party_kick))
			return TRUE
		if("party_lead")
			INVOKE_ASYNC(NP, TYPE_PROC_REF(/mob/dead/new_player, fortress_party_lead))
			return TRUE
		if("party_leave")
			var/datum/fortress_party/party = fortress_party_of(key)
			if(party)
				party.remove(key)
				ps13_discord_party_tell(party, "[shown_account(key)] left the party.")
				to_chat(NP, span_notice("You left the party."))
			open_lobby_window(W)
			return TRUE
		if("join")
			var/datum/fortress_record/rec = store?.get(params["id"])
			if(rec)
				NP.fortress_join(rec)
			else
				open_lobby_window(W)
			return TRUE
		if("request")
			var/datum/fortress_record/rec = store?.get(params["id"])
			if(rec && !rec.deleted && !store.is_fallen(rec) && !rec.admits(key))
				var/err = store.request_access(rec, key)
				if(err)
					to_chat(NP, span_warning(err))
				else
					to_chat(NP, span_notice("You asked to join [html_encode(rec.name)]."))
					ps13_discord_notify_request(rec, key)
			open_lobby_window(W)
			return TRUE
		if("reclaim")
			var/datum/fortress_record/rec = store?.get(params["id"])
			if(rec)
				INVOKE_ASYNC(NP, TYPE_PROC_REF(/mob/dead/new_player, fortress_reclaim), rec)
			return TRUE
		if("chronicle")
			var/datum/fortress_record/rec = store?.get(params["id"])
			if(rec)
				NP.fortress_read_chronicle(rec)
			return TRUE
	return FALSE

// ---------------------------------------------------------------------------
// Global hooks called by PS13 subsystems, lifecycle, chat, sound, TGUI & AI

/// Returns the active Discord watch for a clientless mob, or null.
/proc/ps13_discord_watch_for_mob(mob/M)
	return discord_activity().watch_for_mob(M)

/// TRUE when M is actively being played (not merely watched) via browser/Discord Activity.
/proc/ps13_discord_mob_played(mob/M)
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(M)
	return W && W.playing ? TRUE : FALSE

/// Returns the canonical account key (linked ckey or d:<DiscordID>) for mob M.
/proc/ps13_discord_account_key_for(mob/M)
	if(!M)
		return null
	if(M.ckey)
		return M.ckey
	if(istype(M, /mob/dead/new_player/discord))
		var/mob/dead/new_player/discord/NP = M
		return NP.account_key()
	var/datum/discord_watch/ps13/W = ps13_discord_watch_for_mob(M)
	if(istype(W) && W.account_key)
		return W.account_key
	return M.fortress_owner

/// TRUE when at least one browser watch is active.
/proc/ps13_discord_has_watchers()
	return discord_activity().has_watchers()

/// TRUE while any browser watcher has recently polled frames (for moving-limb track recording).
/proc/ps13_discord_limbs_watched()
	var/datum/discord_activity/ps13/DA = discord_activity()
	return istype(DA) && world.time < DA.limbs_watched_until

/// TRUE when any active browser watcher is on the same z-level and within range_tiles of target.
/proc/ps13_discord_mob_seen(atom/target, range_tiles = 14)
	var/datum/discord_activity/DA = discord_activity()
	if(!DA?.watches || !DA.watches.len)
		return FALSE
	var/turf/here = get_turf(target)
	if(!here)
		return FALSE
	for(var/did in DA.watches)
		var/datum/discord_watch/W = DA.watches[did]
		if(!W)
			continue
		var/mob/M = W.target_mob()
		if(!M || QDELETED(M))
			continue
		var/turf/there = get_turf(M)
		if(there && there.z == here.z && get_dist(here, there) <= range_tiles && same_storey(target, M))
			return TRUE
	return FALSE

/// Number of clientless players currently actively playing via browser/Discord Activity.
/proc/ps13_discord_playing_count()
	var/datum/discord_activity/DA = discord_activity()
	if(!DA?.watches || !DA.watches.len)
		return 0
	var/count = 0
	for(var/did in DA.watches)
		var/datum/discord_watch/W = DA.watches[did]
		if(!W || !W.playing)
			continue
		var/mob/M = W.target_mob()
		if(M && !QDELETED(M) && !M.client)
			count++
	return count

/// Returns account keys of all actively playing clientless browser players.
/proc/ps13_discord_player_keys()
	. = list()
	var/datum/discord_activity/DA = discord_activity()
	if(!DA?.watches || !DA.watches.len)
		return
	for(var/did in DA.watches)
		var/datum/discord_watch/ps13/W = DA.watches[did]
		if(!istype(W) || !W.playing)
			continue
		var/mob/M = W.target_mob()
		if(M && !QDELETED(M) && !M.client)
			var/key = W.account_key || "d:[W.discord_id]"
			. |= key

/// Appends active browser players to host_lifecycle players_info() list.
/proc/ps13_discord_players_info(list/players)
	var/datum/discord_activity/DA = discord_activity()
	if(!DA?.watches || !DA.watches.len || !islist(players))
		return
	for(var/did in DA.watches)
		var/datum/discord_watch/ps13/W = DA.watches[did]
		if(!istype(W) || !W.playing)
			continue
		var/mob/M = W.target_mob()
		if(M && !QDELETED(M) && !M.client)
			players += list(list(
				"ckey" = W.account_key || "d:[W.discord_id]",
				"name" = M.real_name || M.name,
				"browser" = TRUE,
			))

/// Signals all active browser watchers to redirect elsewhere (e.g. back to lobby on slot shutdown).
/proc/ps13_discord_transfer_all(destination, notice = null)
	var/datum/discord_activity/DA = discord_activity()
	if(!DA?.watches || !DA.watches.len || !istext(destination) || !length(destination))
		return
	for(var/did in DA.watches)
		var/datum/discord_watch/ps13/W = DA.watches[did]
		if(!istype(W))
			continue
		if(notice)
			W.push_line(span_boldwarning(notice))
		W.transfer_to = destination
		W.busy = TRUE

/// Finds a clientless browser lobby mob matching account_key, or null.
/proc/ps13_discord_lobby_mob_for_key(account_key)
	if(!account_key)
		return null
	for(var/mob/dead/new_player/discord/P in GLOB.new_player_list)
		if(!QDELETED(P) && P.account_key() == account_key)
			return P
	return null

/// Sends a message to a lobby player whether in DreamSeeker or browser.
/proc/ps13_discord_tell_lobby_key(account_key, html)
	var/client/C = GLOB.directory[account_key]
	if(C)
		to_chat(C, html)
	var/mob/dead/new_player/discord/P = ps13_discord_lobby_mob_for_key(account_key)
	if(P)
		to_chat(P, html)

/// Broadcasts a party message to both DreamSeeker and browser party members.
/proc/ps13_discord_party_tell(datum/fortress_party/party, message)
	if(!party || QDELETED(party))
		return
	for(var/key in party.members)
		ps13_discord_tell_lobby_key(key, span_notice(message))

/// Marks any browser lobby watcher for account_key as waiting for fortress_id.
/proc/ps13_discord_mark_waiting(account_key, fortress_id)
	var/mob/dead/new_player/discord/P = ps13_discord_lobby_mob_for_key(account_key)
	var/datum/discord_watch/ps13/W = P?.discord_watch()
	if(W)
		W.waiting_fortress_id = fortress_id

/// Notifies a fortress owner (DreamSeeker or browser) about a join request.
/proc/ps13_discord_notify_request(datum/fortress_record/record, requester_key)
	var/client/owner = GLOB.directory[record.owner]
	if(owner && isnewplayer(owner.mob))
		var/mob/dead/new_player/owner_mob = owner.mob
		owner_mob.fortress_request_notice(record, requester_key)
		return
	if(owner)
		to_chat(owner, span_notice("[shown_account(requester_key)] asks to join [html_encode(record.name)]. Answer from the Fortress menu in the lobby."))
		return
	var/mob/dead/new_player/discord/browser_owner = ps13_discord_lobby_mob_for_key(record.owner)
	if(browser_owner)
		browser_owner.fortress_request_notice(record, requester_key)

/// Refreshes the open lobby dashboard window for a browser lobby mob.
/proc/ps13_discord_refresh_lobby_window(mob/M)
	var/datum/discord_watch/ps13/W = ps13_discord_watch_for_mob(M)
	var/datum/discord_activity/ps13/DA = discord_activity()
	if(istype(W) && istype(DA) && (PS13_DISCORD_LOBBY_WINDOW in W.pages))
		DA.open_lobby_window(W)

// --- Chat & Sound Global Hooks ---

/// Routes to_chat HTML lines into active Discord Activity player chat buffers.
/proc/ps13_discord_capture_chat(target, html)
	var/datum/discord_activity/DA = discord_activity()
	if(!DA?.watches || !DA.watches.len || !istext(html))
		return
	if(target == world)
		for(var/did in DA.watches)
			var/datum/discord_watch/W = DA.watches[did]
			W?.push_line(html)
		return
	if(islist(target))
		for(var/entry in target)
			if(ismob(entry))
				var/datum/discord_watch/W = ps13_discord_watch_for_mob(entry)
				W?.push_line(html)
		return
	if(ismob(target))
		var/datum/discord_watch/W = ps13_discord_watch_for_mob(target)
		W?.push_line(html)

/// Appends active browser-playing mobs within sound range to playsound's listeners list.
/proc/ps13_discord_collect_sound_listeners(list/listeners, turf/turf_source, source_z, maxdistance, ignore_walls)
	var/datum/discord_activity/DA = discord_activity()
	if(!DA?.watches || !DA.watches.len)
		return
	for(var/did in DA.watches)
		var/datum/discord_watch/W = DA.watches[did]
		if(!W || !W.playing)
			continue
		var/mob/M = W.target_mob()
		if(!M || QDELETED(M) || M.client || isnewplayer(M))
			continue
		var/turf/MT = get_turf(M)
		if(!MT || MT.z != source_z)
			continue
		if(get_dist(MT, turf_source) > maxdistance)
			continue
		if(!ignore_walls && !(M in hearers(maxdistance, turf_source)))
			continue
		listeners |= M

/// Routes global sound_to_playing_players() calls to active browser-playing mobs.
/proc/ps13_discord_sound_to_all(volume, vary, frequency, channel, pressure_affected, sound/S)
	var/datum/discord_activity/DA = discord_activity()
	if(!DA?.watches || !DA.watches.len)
		return
	for(var/did in DA.watches)
		var/datum/discord_watch/W = DA.watches[did]
		if(!W || !W.playing)
			continue
		var/mob/M = W.target_mob()
		if(!M || QDELETED(M) || M.client || isnewplayer(M))
			continue
		M.playsound_local(M, null, volume, vary, frequency, null, channel, pressure_affected, S)

/// Plays periodic area ambience stingers for active browser-only players.
/proc/ps13_discord_tick_ambience()
	var/datum/discord_activity/DA = discord_activity()
	if(!DA?.watches || !DA.watches.len)
		return
	for(var/did in DA.watches)
		var/datum/discord_watch/W = DA.watches[did]
		if(!W || !W.playing)
			continue
		var/mob/M = W.target_mob()
		if(!M || QDELETED(M) || M.client || isnewplayer(M) || M.stat == DEAD)
			continue
		if(world.time < W.next_ambience)
			continue
		var/area/cur_area = get_area(M)
		if(!cur_area)
			continue
		if(islist(cur_area.ambigensounds) && length(cur_area.ambigensounds))
			var/snd = pick(cur_area.ambigensounds)
			if(snd)
				W.hear_file(sound(snd, repeat = 0, wait = 0, volume = 25, channel = CHANNEL_AMBIGEN))
		W.next_ambience = world.time + rand(cur_area.min_ambience_cooldown || 30 SECONDS, cur_area.max_ambience_cooldown || 90 SECONDS)

// --- Virtual TGUI, Modal Prompts & Classic /datum/browser Hooks ---

/// Builds a PS13 TGUI update envelope matching PS13's tgui.dm schema (interface is {name, layout}).
/proc/_ps13_tgui_message_json(datum/discord_watch/W, datum/tgui/ui, custom_data = null, with_static = FALSE, with_data = TRUE)
	var/wid = ui.discord_window_id || ui.window_key || "[REF(ui.src_object)]-main"
	var/datum/discord_watch/ps13/PW = istype(W, /datum/discord_watch/ps13) ? W : null
	var/acc = (PW && PW.account_key) ? PW.account_key : (W.ckey || "d:[W.discord_id]")
	var/list/payload = list(
		"config" = list(
			"title" = ui.title,
			"status" = ui.status,
			"interface" = list(
				"name" = ui.interface,
				"layout" = "default",
			),
			"refreshing" = ui.refreshing,
			"window" = list(
				"key" = wid,
				"size" = ui.window_size,
				"fancy" = FALSE,
				"locked" = FALSE,
			),
			"client" = list(
				"ckey" = acc,
				"address" = "127.0.0.1",
				"computer_id" = "discord",
			),
			"user" = list(
				"name" = "[ui.user]",
				"observer" = isobserver(ui.user),
			),
		),
	)
	var/data = custom_data || (with_data && ui.src_object.ui_data(ui.user))
	if(data)
		payload["data"] = data
	if(with_static)
		var/sdata = ui.src_object.ui_static_data(ui.user)
		if(sdata)
			payload["static_data"] = sdata
	if(ui.src_object.tgui_shared_states)
		payload["shared"] = ui.src_object.tgui_shared_states
	return json_encode(list("type" = "update", "payload" = payload))

/// What the bar of a window says when the window names itself only inside: "_BuilderHammer" is "Builder Hammer".
/proc/window_name(interface)
	var/static/regex/humps = regex(@"([a-z])([A-Z])", "g")
	return trim(humps.Replace(replacetext("[interface]", "_", " "), "$1 $2"))

/// Opens a virtual TGUI window for a browser-only player (no DreamSeeker client).
/proc/ps13_discord_open_tgui(datum/tgui/ui)
	if(!ui || !ui.user || ui.discord_window_id)
		return FALSE
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(ui.user)
	if(!W)
		return FALSE
	var/wid = ui.window_key || "[REF(ui.src_object)]-main"
	ui.process_status()
	if(ui.status < UI_UPDATE)
		return FALSE
	ui.discord_window_id = wid
	ui.opened_at = world.time
	ui.initialized = TRUE
	var/html = SStgui?.basehtml || "<html><body><div id='react-root'></div></body></html>"
	html = replacetextEx(html, "\[tgui:windowId]", wid)
	html = replacetextEx(html, "\[tgui:strictMode]", "0")
	// Opaque-origin srcdoc iframes have location.hostname === "", so widen PS13's isByond guard.
	html = replacetextEx(html, "location.hostname === '127.0.0.1'", "(location.hostname === '127.0.0.1' || location.hostname === '')")
	// The icon fonts come from the page's server, which knows them by these names.
	var/assets_html = "<link rel=\"stylesheet\" href=\"font-awesome.css\">\n<link rel=\"stylesheet\" href=\"v4shim.css\">\n<link rel=\"stylesheet\" href=\"tgfont.css\">\n<link rel=\"stylesheet\" href=\"tgui.bundle.css\">\n<script>(function(){var s=document.createElement('script');s.src='tgui.bundle.js';s.async=false;document.body.appendChild(s);})();</script>\n"
	html = replacetextEx(html, "<!-- tgui:assets -->\n", assets_html)
	html = replacetextEx(html, "<!-- tgui:assets -->", assets_html)
	var/payload = _ps13_tgui_message_json(W, ui, null, TRUE, TRUE)
	var/w = islist(ui.window_size) && length(ui.window_size) >= 1 ? ui.window_size[1] : 640
	var/h = islist(ui.window_size) && length(ui.window_size) >= 2 ? ui.window_size[2] : 480
	if(!discord_activity().open_modern_window(W, wid, ui.title || window_name(ui.interface), w, h, html, payload, ui, REF(ui.src_object)))
		ui.discord_window_id = null
		return FALSE
	SStgui.on_open(ui)
	return TRUE

/// Sends an updated TGUI payload to a browser-only player's virtual window.
/proc/ps13_discord_update_tgui(datum/tgui/ui, custom_data = null, with_static = FALSE, with_data = TRUE)
	if(!ui || !ui.user || !ui.discord_window_id)
		return FALSE
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(ui.user)
	if(!W || !W.modern_uis || !(ui.discord_window_id in W.modern_uis))
		return FALSE
	var/payload = _ps13_tgui_message_json(W, ui, custom_data, with_static, with_data)
	return discord_activity().update_window_data(W, ui.discord_window_id, payload)

/// Removes a closed virtual TGUI window from a browser player's watch state.
/proc/ps13_discord_close_tgui(datum/tgui/ui)
	if(!ui || !ui.user || !ui.discord_window_id)
		return FALSE
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(ui.user)
	if(!W)
		return FALSE
	return discord_activity().close_window(W, ui.discord_window_id)

/// Routes a classic /datum/browser popup to a browser player's virtual window registry.
/proc/ps13_discord_open_browser(datum/browser/B)
	if(!B || !B.user || !B.window_id)
		return FALSE
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(B.user)
	if(!W)
		return FALSE
	var/datum/resolved = B.ref?.resolve()
	var/owner_ref = resolved ? REF(resolved) : null
	var/w = B.width || 520
	var/h = B.height || 440
	var/html = "<!DOCTYPE html><html><head><meta charset='utf-8'><title>[html_encode(B.title || B.window_id)]</title>"
	html += "<style>body{background:#14181f;color:#e6edf3;font-family:sans-serif;font-size:13px;margin:12px;}a{color:#7cc4fa;}h1,h2,h3,h4{color:#e5c07b;}</style>"
	html += "[B.head_content]</head><body>[B.title ? "<h3>[B.title]</h3>" : ""][B.content]</body></html>"
	return W.open_page(B.window_id, B.title || B.window_id, w, h, html, FALSE, null, owner_ref)

/// Closes a classic /datum/browser popup for a browser player.
/proc/ps13_discord_close_browser(datum/browser/B)
	if(!B || !B.user || !B.window_id)
		return FALSE
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(B.user)
	if(!W)
		return FALSE
	return discord_activity().close_window(W, B.window_id)

/// Modal tgui_alert replacement for clientless browser players via Discord Activity's #ask dialog.
/proc/ps13_discord_alert(mob/user, message = "", title = "Alert", list/buttons = list("Ok"))
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(user)
	if(!W || !length(buttons))
		return null
	var/choice = W.answer_prompt(message, title || "Alert", buttons[1], "anything", buttons, TRUE)
	return (choice in buttons) ? choice : null

/// Modal tgui_input_list replacement for clientless browser players.
/proc/ps13_discord_input_list(mob/user, message = "", title = "Select", list/items, default = null)
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(user)
	if(!W || !length(items))
		return null
	var/list/labels = list()
	var/list/items_map = list()
	var/list/repeat_items = list()
	var/static/regex/whitelisted_words = regex(@{"([^\u0020-\u8000]+)"})
	for(var/i in items)
		if(!i)
			continue
		var/skey = whitelisted_words.Replace("[i]", "")
		skey = avoid_assoc_duplicate_keys(skey, repeat_items)
		labels += skey
		items_map[skey] = i
	if(!length(labels))
		return null
	var/picked_label = W.answer_prompt(message, title || "Select", default || labels[1], "anything", labels, TRUE)
	if(isnull(picked_label) || !(picked_label in items_map))
		return null
	return items_map[picked_label]

/// Modal tgui_input_text replacement for clientless browser players.
/proc/ps13_discord_input_text(mob/user, message = "", title = "Text Input", default = null, max_length = INFINITY, multiline = FALSE, encode = TRUE)
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(user)
	if(!W)
		return null
	var/raw = W.answer_prompt(message, title || "Text Input", default, multiline ? "message" : "text", null, TRUE)
	if(isnull(raw))
		return null
	var/converted = encode ? html_encode("[raw]") : "[raw]"
	if(max_length && max_length != INFINITY)
		return trim(converted, PREVENT_CHARACTER_TRIM_LOSS(max_length))
	return trim(converted)

/// Modal tgui_input_number replacement for clientless browser players.
/proc/ps13_discord_input_number(mob/user, message = "", title = "Number Input", default = 0, max_value = 10000, min_value = 0, round_value = TRUE)
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(user)
	if(!W)
		return null
	var/val = W.answer_prompt(message, title || "Number Input", default, "num", null, TRUE)
	if(!isnum(val))
		return null
	if(round_value)
		val = round(val)
	return clamp(val, min_value, max_value)

#undef PS13_DISCORD_LOBBY_WINDOW
#undef PS13_DISCORD_LIMBS_WINDOW
#undef PS13_DISCORD_TRANSFER_TTL
#undef PS13_DISCORD_DARK_LAYER
#undef PS13_DISCORD_LIMB_MASKS
