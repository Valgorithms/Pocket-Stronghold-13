// Pocket Stronghold 13 async Discord Play API.
//
// Wires the shared core's /datum/agent_api (core/modules/agent/agent_api.dm) to
// PS13's Fortress Mode data and Civilizationbot PR #208's exact wire contract:
//   - discord_view            chunked 15x15 storey-aware appearance dump (ViewPictures.php)
//   - fortress_summary        live summary matching FortressPlay::normalizeSummary()
//   - fortress_orders_list    job board listing for a fortress member
//   - fortress_orders_post    creates a job board order for an authorized player
//   - fortress_orders_cancel  cancels an order for its author/leader/manager/admin
//
// Also provides ps13_send_player_notice() for POST /webhook/fortress/player_notice
// with X-Webhook-Key, matching Civilizationbot's Notices::validate().

#define PS13_AGENT_CONTROL_CONFIG "config/agent-control.txt"
#define PS13_AGENT_CONTROL_RELOAD_INTERVAL (10 SECONDS)
#define PS13_DISCORD_VIEW_MAX_RADIUS 7
#define PS13_DISCORD_VIEW_PART_CHARS 24000
#define PS13_DISCORD_VIEW_MAX_BYTES 4000000
#define PS13_DISCORD_VIEW_MAX_PARTS 200
#define PS13_DISCORD_VIEW_MAX_RUNTIME_ICONS 48
#define PS13_DISCORD_VIEW_MAX_ICON_BYTES 120000
#define PS13_NOTICE_MAX_TEXT 300
#define PS13_ORDER_TITLE_MAX 120
#define PS13_ORDER_KIND_MAX 40
#define PS13_ORDER_CONDITION_MAX 200

/// Loads loopback-only agent API settings from path (if present) without logging secrets.
/proc/ps13_configure_agent_api(path = PS13_AGENT_CONTROL_CONFIG)
	var/datum/agent_api/ps13/api = agent_api()
	var/ok = api.load_config_file(path)
	if(istype(api))
		api.last_config_reload = world.time
		api.last_config_raw = fexists(path) ? file2text(path) : null
	return ok

/// Throttled config check so live token provisioning in config/agent-control.txt works without restart.
/proc/ps13_refresh_agent_api_config(path = PS13_AGENT_CONTROL_CONFIG, force = FALSE)
	var/datum/agent_api/ps13/api = agent_api()
	if(!istype(api))
		return FALSE
	var/unconfigured = !length(api.agents)
	if(!force && !unconfigured && (world.time - api.last_config_reload) < PS13_AGENT_CONTROL_RELOAD_INTERVAL)
		return FALSE
	api.last_config_reload = world.time
	if(!fexists(path))
		return FALSE
	var/raw = file2text(path)
	if(!istext(raw) || raw == api.last_config_raw)
		return FALSE
	api.last_config_raw = raw
	return api.configure(raw)

/// Allowed PS13 player notice kinds (subset of Civilizationbot Notices::KINDS).
/proc/ps13_player_notice_kinds()
	return list("died", "hurt", "siege", "megabeast", "caravan", "order_filled", "restart")

/// Normalizes text to a single plain line capped at limit characters.
/proc/ps13_notice_plain_text(text, limit = PS13_NOTICE_MAX_TEXT)
	return discord_notice_plain_text(text, limit)

/// Builds and validates a player_notice JSON payload, or returns null when invalid.
/proc/ps13_build_player_notice_payload(account_key, kind, text, land = null)
	var/datum/embark_site/site = embark_site()
	var/resolved_land = istext(land) && length(land) ? land : site?.fortress_name
	var/list/payload = discord_player_notice_payload(account_key, kind, text, resolved_land, null, ps13_player_notice_kinds())
	if(!islist(payload))
		return null
	if(length(payload["land"]))
		payload["region_name"] = payload["land"]
	return payload

/// Returns the bot's /player_notice endpoint for webhook_address (stripping trailing slashes).
/proc/ps13_player_notice_url(base_address)
	if(!istext(base_address) || !length(base_address))
		return null
	var/trimmed = base_address
	while(length(trimmed) && copytext(trimmed, -1) == "/")
		trimmed = copytext(trimmed, 1, -1)
	if(!length(trimmed))
		return null
	return "[trimmed]/player_notice"

/// Sends a player_notice webhook asynchronously via POST JSON + X-Webhook-Key when enabled.
/proc/ps13_send_player_notice(account_key, kind, text, land = null)
	set waitfor = FALSE
	if(!webhook_enabled())
		return FALSE
	var/list/payload = ps13_build_player_notice_payload(account_key, kind, text, land)
	if(!islist(payload))
		return FALSE
	var/address = CONFIG_GET(string/webhook_address)
	var/key = CONFIG_GET(string/webhook_key)
	var/url = ps13_player_notice_url(address)
	if(!url || !istext(key) || !length(key))
		return FALSE
	var/list/headers = list(
		"X-Webhook-Key" = key,
		"Content-Type" = "application/json",
	)
	return !isnull(core_hooks().http_post(url, json_encode(payload), headers))

/// Sends a fortress-wide player_notice to every unique member/owner/dwarf-owner account key.
/proc/ps13_notify_fortress_members(kind, text)
	if(!webhook_enabled())
		return 0
	var/list/recipients = list()
	var/datum/embark_site/site = embark_site()
	if(site?.owner)
		recipients |= site.owner
	if(islist(site?.roster))
		for(var/entry in site.roster)
			recipients |= entry
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H))
			continue
		var/owner = H.ckey || H.fortress_owner
		if(owner)
			recipients |= owner
	var/sent = 0
	for(var/account_key in recipients)
		if(ps13_build_player_notice_payload(account_key, kind, text))
			ps13_send_player_notice(account_key, kind, text, site?.fortress_name)
			sent++
	return sent

// ---------------------------------------------------------------------------
// PS13 agent_api subtype and auth helpers

/datum/agent_api/ps13
	var/tmp/list/discord_views = null
	var/tmp/discord_view_id = 0
	var/tmp/last_config_reload = 0
	var/tmp/last_config_raw = null

/datum/agent_api/ps13/extra_scopes()
	return list("discord_bridge", "discord_watch", "discord_play")

/datum/agent_api/ps13/rate_limit_for(datum/agent_identity/A)
	if(A && (A.has_scope("discord_watch") || A.has_scope("discord_play") || A.has_scope("observe")))
		return 500
	return ..()

/datum/agent_api/ps13/away_mob(key)
	var/resolved = discord_link_resolve_ckey(key)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H))
			continue
		if(H.ckey == key || H.fortress_owner == key || (resolved && (H.ckey == resolved || H.fortress_owner == resolved)))
			return H
	return ..()

/datum/agent_api/ps13/status_extra(list/out)
	var/datum/embark_site/site = embark_site()
	out["fortress_role"] = fortress_role()
	out["assets"] = ps13_asset_telemetry()
	if(site?.fortress_id)
		out["fortress_id"] = site.fortress_id
	if(site?.fortress_name)
		out["fortress_name"] = site.fortress_name

/datum/agent_api/ps13/protected_var(target, name)
	if(name in list("discord_views", "fortress_link_token", "last_config_raw", "watches"))
		return TRUE
	return ..()

/// Validates a player key from an agent request (^[a-z0-9]{1,32}$ or d:<DiscordID>).
/proc/ps13_agent_require_ckey(list/req)
	var/raw = req["ckey"]
	if(!istext(raw) || !length(raw))
		agent_fail("invalid_args", "ckey is required")
	var/static/regex/ckey_pat = regex(@"^[a-z0-9]{1,32}$")
	if(!ckey_pat.Find(raw) && !is_discord_account_key(raw))
		agent_fail("invalid_args", "ckey must be a lowercase BYOND key or d:<DiscordID>")
	return raw

/// Returns the account key list that represents this player (handles d:<DiscordID> -> linked ckey).
/proc/ps13_agent_account_keys(account_key)
	var/list/keys = list(account_key)
	var/resolved = discord_link_resolve_ckey(account_key)
	if(resolved && !(resolved in keys))
		keys += resolved
	if(!is_discord_account_key(account_key))
		var/discord_id = discord_link()?.linked_id(account_key)
		if(discord_id)
			var/dkey = "d:[discord_id]"
			if(!(dkey in keys))
				keys += dkey
	return keys

/// TRUE when account_key holds an admin rank with R_ADMIN or R_MOD.
/proc/ps13_agent_is_admin(account_key)
	for(var/key in ps13_agent_account_keys(account_key))
		if(is_discord_account_key(key))
			continue
		var/datum/admins/D = GLOB.admin_datums[key]
		if(D && D.check_for_rights(R_ADMIN))
			return TRUE
	return FALSE

/// TRUE when account_key is allowed to access this fortress via Discord.
/proc/ps13_agent_is_member(account_key)
	var/datum/embark_site/site = embark_site()
	if(!site)
		return TRUE
	var/list/keys = ps13_agent_account_keys(account_key)
	if(islist(site.banned))
		for(var/k in keys)
			if(k in site.banned)
				return FALSE
	if(ps13_agent_is_admin(account_key))
		return TRUE
	if(site.open_to_all || !fortress_slot_world())
		return TRUE
	if(site.owner && (site.owner in keys))
		return TRUE
	if(islist(site.roster))
		for(var/k in keys)
			if(k in site.roster)
				return TRUE
	return FALSE

/// Returns the living dwarf belonging to account_key, or null.
/proc/ps13_agent_dwarf_for(account_key)
	var/list/keys = ps13_agent_account_keys(account_key)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || H.stat == DEAD)
			continue
		if((H.ckey && (H.ckey in keys)) || (H.fortress_owner && (H.fortress_owner in keys)))
			return H
	return null

/// TRUE when account_key may post work orders from Discord.
/proc/ps13_agent_can_post_order(account_key)
	if(!ps13_agent_is_member(account_key))
		return FALSE
	if(ps13_agent_is_admin(account_key))
		return TRUE
	var/datum/embark_site/site = embark_site()
	var/list/keys = ps13_agent_account_keys(account_key)
	if(site?.owner && (site.owner in keys))
		return TRUE
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort)
		return FALSE
	var/mob/living/carbon/human/D = ps13_agent_dwarf_for(account_key)
	if(D && (fort.is_leader(D) || fort.holds_position(D, FORTRESS_POSITION_MANAGER)))
		return TRUE
	if(!fort.leader_alive())
		return TRUE
	// Check stored position holder keys even when the leader/manager is away or offline.
	for(var/pos_id in list(FORTRESS_POSITION_MAYOR, FORTRESS_POSITION_MANAGER))
		var/datum/fortress_position/P = fort.positions[pos_id]
		if(P && P.holder_key && (P.holder_key in keys) && P.holder_mob())
			return TRUE
	return FALSE

/// TRUE when account_key may cancel an existing order from Discord.
/proc/ps13_agent_can_manage_order(account_key, datum/job_order/order)
	if(!order || !ps13_agent_is_member(account_key))
		return FALSE
	if(ps13_agent_is_admin(account_key))
		return TRUE
	var/list/keys = ps13_agent_account_keys(account_key)
	if(order.poster_key && (order.poster_key in keys))
		return TRUE
	var/datum/embark_site/site = embark_site()
	if(site?.owner && (site.owner in keys))
		return TRUE
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort)
		return FALSE
	var/mob/living/carbon/human/D = ps13_agent_dwarf_for(account_key)
	if(D && (fort.is_leader(D) || fort.holds_position(D, FORTRESS_POSITION_MANAGER)))
		return TRUE
	for(var/pos_id in list(FORTRESS_POSITION_MAYOR, FORTRESS_POSITION_MANAGER))
		var/datum/fortress_position/P = fort.positions[pos_id]
		if(P && P.holder_key && (P.holder_key in keys) && P.holder_mob())
			return TRUE
	return FALSE

/// Maps a PS13 job order state to Civilizationbot's lowercase status string.
/proc/ps13_order_status_text(state)
	switch(state)
		if(JOB_ORDER_CLAIMED)
			return "claimed"
		if(JOB_ORDER_CHECK)
			return "check"
		if(JOB_ORDER_DONE)
			return "done"
	return "open"

/// Formats a /datum/job_order into Civilizationbot's exact order row schema.
/proc/ps13_agent_order_row(datum/job_order/order)
	var/condition_text = ""
	if(length(order.conditions))
		var/list/parts = list()
		for(var/datum/work_condition/C as anything in order.conditions)
			parts += C.describe()
		condition_text = jointext(parts, "; ")
	else if(istext(order.condition_note) && length(order.condition_note))
		condition_text = order.condition_note
	return list(
		"id" = order.id,
		"title" = order.text || "Untitled order",
		"kind" = order.kind || "other",
		"status" = ps13_order_status_text(order.state),
		"repeat" = (order.frequency != WORK_FREQUENCY_ONE_TIME) ? TRUE : FALSE,
		"condition" = condition_text,
		"author" = order.poster_name || order.poster_key || "",
		"assigned" = order.claimant_name || order.claimant_key || "",
	)

/// Finds the fortress embark center atom (wagon, trade depot, map-edge landmark, or surface center).
/proc/ps13_embark_view_center()
	for(var/obj/structure/embark_wagon/wagon as anything in GLOB.embark_wagons)
		if(!QDELETED(wagon) && get_turf(wagon))
			return wagon
	var/obj/structure/trade_depot/depot = fortress_trade_depot()
	if(depot && get_turf(depot))
		return depot
	if(length(GLOB.start_landmarks_map_edge))
		var/turf/edge = get_turf(GLOB.start_landmarks_map_edge[1])
		if(edge)
			return edge
	var/z = GLOB.surface_z || 1
	return locate(round(world.maxx / 2), round(world.maxy / 2), clamp(z, 1, world.maxz))

/// The appearance A is seen with. Somebody whose limbs move or who breathes is see-through behind them, and a still picture has no limbs.
/proc/ps13_own_look(atom/movable/A)
	var/own_alpha = limbs_own_alpha(A)
	if(A.alpha == own_alpha)
		return A.appearance
	var/mutable_appearance/look = new(A.appearance)
	look.alpha = own_alpha
	return look.appearance

/// Builds a storey-aware appearance dump around center within radius (clamped 1..7), HUD-free.
/proc/ps13_discord_view_dump(atom/center, radius = PS13_DISCORD_VIEW_MAX_RADIUS)
	var/turf/here = get_turf(center)
	if(!here)
		agent_fail("absent", "No map tile is available for that view.")
	radius = clamp(round(radius), 1, PS13_DISCORD_VIEW_MAX_RADIUS)
	var/center_storey = storey_of(center)
	var/mob/viewer = ismob(center) ? center : null
	var/see = viewer ? viewer.see_invisible : SEE_INVISIBLE_LIVING
	if(center_storey)
		see = max(see, STOREY_INVISIBILITY)
	var/x1 = max(1, here.x - radius)
	var/y1 = max(1, here.y - radius)
	var/x2 = min(world.maxx, here.x + radius)
	var/y2 = min(world.maxy, here.y + radius)
	var/datum/discord_appearance_table/D = discord_activity().new_appearance_table()
	D.max_runtime_icons = PS13_DISCORD_VIEW_MAX_RUNTIME_ICONS
	D.max_icon_bytes = PS13_DISCORD_VIEW_MAX_ICON_BYTES
	var/list/cells = list()
	var/vis = 0
	for(var/turf/T in range(radius, here))
		if(T.z != here.z)
			continue
		var/list/movables = list()
		for(var/atom/movable/A in T) // any storey: filtered by storey_hidden_from() below
			if(A.loc != T || A.invisibility > see)
				continue
			if(storey_hidden_from(A, center_storey, center_storey, TRUE))
				continue
			var/look = ps13_own_look(A)
			movables += list(list(D.app_index(look, look), A.step_x, A.step_y, "[A.type]"))
			if(length(A.vis_contents))
				vis++
		if(length(T.vis_contents))
			vis++
		var/area/AR = T.loc
		cells += list(list(T.x, T.y, AR ? D.app_index(AR, AR.appearance) : null, D.app_index(T, T.appearance), movables, "[T.type]"))
	return list(
		"byond" = "[world.byond_version].[world.byond_build]",
		"icon_size" = world.icon_size,
		"map_format" = world.map_format,
		"maxx" = world.maxx,
		"maxy" = world.maxy,
		"maxz" = world.maxz,
		"region" = list(x1, y1, x2, y2, here.z),
		"center" = list(here.x, here.y),
		"storey" = center_storey,
		"see_invisible" = see,
		"profile" = "ps13",
		"world_time" = world.time,
		"vis_contents" = vis,
		"plane_masters" = list(),
		"appearances" = D.app_rows,
		"icons" = D.icon_rows,
		"cells" = cells,
		"skipped_icons" = D.skipped_icons,
		"screen" = list(),
		"view" = null,
		"hud" = 0,
		"provenance" = list("truthLayer" = "live-fortress-view", "storey" = center_storey),
	)

// ---------------------------------------------------------------------------
// Agent actions

/datum/agent_action/ps13_discord_view
	name = "discord_view"
	scope = "discord_bridge"
	reads_only = TRUE

/datum/agent_action/ps13_discord_view/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	var/datum/agent_api/ps13/ps13_api = api
	if(!istype(ps13_api))
		agent_fail("unsupported", "PS13 agent API is required.")
	var/account_key = ps13_agent_require_ckey(req)
	if(!ps13_agent_is_member(account_key))
		agent_fail("refused", "You are not a member of this fortress.")
	var/part = round(text2num("[req["part"]]") || 1)
	LAZYINITLIST(ps13_api.discord_views)
	var/list/held = ps13_api.discord_views[A.name]
	var/first_name = null
	if(part > 1)
		if(!held || text2num("[req["view"]]") != held[1])
			agent_fail("view_gone", "That view was replaced; start again with part 1.")
	else
		var/center_mode = istext(req["center"]) ? lowertext(trim(req["center"])) : "dwarf"
		if(!(center_mode in list("dwarf", "embark")))
			agent_fail("invalid_args", "center must be dwarf or embark")
		var/raw_radius = isnull(req["radius"]) ? PS13_DISCORD_VIEW_MAX_RADIUS : text2num("[req["radius"]]")
		if(!isnum(raw_radius))
			agent_fail("invalid_args", "radius must be a number from 1 to [PS13_DISCORD_VIEW_MAX_RADIUS]")
		var/radius = clamp(round(raw_radius), 1, PS13_DISCORD_VIEW_MAX_RADIUS)
		var/atom/target = null
		if(center_mode == "dwarf")
			target = ps13_agent_dwarf_for(account_key)
			if(!target)
				agent_fail("absent", "Your dwarf is not living in this fortress right now.")
			first_name = target.name
		else
			target = ps13_embark_view_center()
			if(!target)
				agent_fail("absent", "No embark site is available right now.")
			first_name = embark_site()?.fortress_name || "Embark site"
		var/list/dump = ps13_discord_view_dump(target, radius)
		var/text = json_encode(dump)
		if(length(text) > PS13_DISCORD_VIEW_MAX_BYTES)
			agent_fail("too_large", "That view is too large to send.")
		var/parts_check = max(1, -round(-length_char(text) / PS13_DISCORD_VIEW_PART_CHARS))
		if(parts_check > PS13_DISCORD_VIEW_MAX_PARTS)
			agent_fail("too_large", "That view has too many parts to send.")
		held = list(++ps13_api.discord_view_id, text)
		ps13_api.discord_views[A.name] = held
		ps13_api.audit_read(A, "discord_view", "[account_key] viewed [center_mode] ([first_name])")
	var/text = held[2]
	var/parts = max(1, -round(-length_char(text) / PS13_DISCORD_VIEW_PART_CHARS))
	if(part < 1 || part > parts)
		agent_fail("invalid_args", "part must be from 1 to [parts]")
	var/start = (part - 1) * PS13_DISCORD_VIEW_PART_CHARS + 1
	var/list/out = list(
		"view" = held[1],
		"part" = part,
		"parts" = parts,
		"chars" = length_char(text),
		"text" = copytext_char(text, start, start + PS13_DISCORD_VIEW_PART_CHARS),
	)
	if(!isnull(first_name))
		out["name"] = first_name
	if(part == parts)
		ps13_api.discord_views -= A.name
	return out

/datum/agent_action/ps13_fortress_summary
	name = "fortress_summary"
	scope = "discord_bridge"
	reads_only = TRUE

/datum/agent_action/ps13_fortress_summary/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	api.audit_read(A, "fortress_summary")
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/embark_site/site = embark_site()
	var/list/stockpile_rows = list()
	if(fort && islist(fort.stockpiles))
		for(var/datum/stockpile/S as anything in fort.stockpiles)
			if(!S)
				continue
			var/total = 0
			if(!stockpile_is_zone(S.kind))
				var/list/counts = S.count()
				for(var/kind in counts)
					total += counts[kind]
			stockpile_rows += list(list("name" = S.name || "Stockpile", "kind" = S.kind || "anything", "count" = total))
	var/list/squad_rows = list()
	if(fort && islist(fort.squads))
		for(var/sid in fort.squads)
			var/datum/squad/SQ = fort.squads[sid]
			if(!SQ)
				continue
			squad_rows += list(list("name" = SQ.name || "Squad [sid]", "count" = length(SQ.members)))
	var/list/threat_rows = list()
	if(fort?.siege)
		var/list/alive = fort.siege.living()
		if(length(alive))
			var/what = fort.siege.siege ? "siege" : "raid"
			var/who = fort.siege.civ || fort.siege.race || "hostile"
			threat_rows += list(list("name" = "[who] [what]", "count" = length(alive)))
	var/list/recent = list()
	if(fort && islist(fort.chronicle) && length(fort.chronicle))
		var/first_idx = max(1, length(fort.chronicle) - 4)
		for(var/i in first_idx to length(fort.chronicle))
			var/list/entry = fort.chronicle[i]
			if(islist(entry) && istext(entry["text"]))
				recent += list(list("date" = entry["time"] || "", "text" = entry["text"]))
			else if(istext(entry))
				recent += entry
	return list(
		"name" = site?.fortress_name || world.name || "Fortress",
		"id" = site?.fortress_id || "",
		"title" = fort ? fort.title_name() : "outpost",
		"season" = fort ? season_name(fort.calendar_season()) : "spring",
		"year" = fort ? fort.calendar_year() : 1,
		"population" = fort ? fort.population() : 0,
		"players" = length(GLOB.clients) + ps13_discord_playing_count(),
		"wealth" = fort ? round(fort.created_wealth) : 0,
		"stockpiles" = stockpile_rows,
		"squads" = squad_rows,
		"threats" = threat_rows,
		"chronicle_recent" = recent,
	)

/datum/agent_action/ps13_fortress_orders_list
	name = "fortress_orders_list"
	scope = "discord_bridge"
	reads_only = TRUE

/datum/agent_action/ps13_fortress_orders_list/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	var/account_key = ps13_agent_require_ckey(req)
	if(!ps13_agent_is_member(account_key))
		agent_fail("refused", "You are not a member of this fortress.")
	api.audit_read(A, "fortress_orders_list", account_key)
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/rows = list()
	if(fort && islist(fort.orders))
		for(var/id in fort.orders)
			var/datum/job_order/order = fort.orders[id]
			if(order)
				rows += list(ps13_agent_order_row(order))
	return list("orders" = rows)

/datum/agent_action/ps13_fortress_orders_post
	name = "fortress_orders_post"
	scope = "discord_bridge"
	reads_only = FALSE

/datum/agent_action/ps13_fortress_orders_post/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	var/account_key = ps13_agent_require_ckey(req)
	if(!ps13_agent_can_post_order(account_key))
		agent_fail("refused", "You are not authorized to post orders in this fortress.")
	var/raw_title = req["title"]
	if(!istext(raw_title))
		agent_fail("invalid_args", "title is required")
	var/title = ps13_notice_plain_text(raw_title, PS13_ORDER_TITLE_MAX)
	if(!length(title))
		agent_fail("invalid_args", "title must be between 1 and [PS13_ORDER_TITLE_MAX] characters")
	var/raw_kind = isnull(req["kind"]) ? "other" : req["kind"]
	if(!istext(raw_kind))
		agent_fail("invalid_args", "kind must be text")
	var/kind = lowertext(trim(raw_kind))
	if(!length(kind))
		kind = "other"
	var/static/regex/kind_pat = regex(@"^[a-z0-9_-]{1,40}$")
	if(!kind_pat.Find(kind) || length(kind) > PS13_ORDER_KIND_MAX)
		agent_fail("invalid_args", "kind must use letters, digits, dashes, or underscores")
	var/repeat = req["repeat"] ? TRUE : FALSE
	var/condition = ""
	if(!isnull(req["condition"]))
		if(!istext(req["condition"]))
			agent_fail("invalid_args", "condition must be text")
		condition = ps13_notice_plain_text(req["condition"], PS13_ORDER_CONDITION_MAX)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort)
		agent_fail("unavailable", "No fortress is active.")
	if(fort.open_order_count() >= JOB_BOARD_MAX_OPEN)
		agent_fail("limit_reached", "The job board already has [JOB_BOARD_MAX_OPEN] open orders.")
	if(repeat && fort.repeating_order_count() >= WORK_ORDER_MAX_REPEATING)
		agent_fail("limit_reached", "The fortress already keeps [WORK_ORDER_MAX_REPEATING] repeat orders.")
	var/datum/job_order/order = new
	order.id = "[fort.next_order_id++]"
	order.text = title
	order.kind = kind
	order.poster_key = account_key
	var/mob/living/carbon/human/dwarf = ps13_agent_dwarf_for(account_key)
	order.poster_name = dwarf ? dwarf.real_name : account_key
	order.frequency = repeat ? WORK_FREQUENCY_DAILY : WORK_FREQUENCY_ONE_TIME
	order.last_period = work_period_id(order.frequency)
	order.condition_note = length(condition) ? condition : null
	fort.orders[order.id] = order
	for(var/obj/structure/job_board/board in GLOB.job_boards)
		board.update_appearance()
	api.audit(A, "fortress_orders_post", "[account_key] posted #[order.id] ([kind]): [title]", FALSE)
	return list("id" = order.id, "order" = ps13_agent_order_row(order))

/datum/agent_action/ps13_fortress_orders_cancel
	name = "fortress_orders_cancel"
	scope = "discord_bridge"
	reads_only = FALSE

/datum/agent_action/ps13_fortress_orders_cancel/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	var/account_key = ps13_agent_require_ckey(req)
	if(!ps13_agent_is_member(account_key))
		agent_fail("refused", "You are not a member of this fortress.")
	var/raw_id = req["id"]
	if(isnull(raw_id) || (!isnum(raw_id) && !istext(raw_id)))
		agent_fail("invalid_args", "id is required")
	var/order_id = "[trim("[raw_id]")]"
	var/static/regex/id_pat = regex(@"^[A-Za-z0-9_-]{1,32}$")
	if(!id_pat.Find(order_id))
		agent_fail("invalid_args", "invalid order id")
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort)
		agent_fail("unavailable", "No fortress is active.")
	var/datum/job_order/order = fort.orders[order_id]
	if(!order)
		agent_fail("not_found", "No order found with id [order_id].")
	if(order.state == JOB_ORDER_DONE)
		agent_fail("invalid_state", "Completed orders cannot be cancelled.")
	if(!ps13_agent_can_manage_order(account_key, order))
		agent_fail("refused", "You can only cancel your own orders unless you lead or manage the fortress.")
	fort.orders -= order.id
	for(var/obj/structure/job_board/board in GLOB.job_boards)
		board.update_appearance()
	api.audit(A, "fortress_orders_cancel", "[account_key] cancelled #[order_id]", FALSE)
	return list("cancelled" = TRUE, "id" = order_id)

#undef PS13_AGENT_CONTROL_CONFIG
#undef PS13_AGENT_CONTROL_RELOAD_INTERVAL
#undef PS13_DISCORD_VIEW_MAX_RADIUS
#undef PS13_DISCORD_VIEW_PART_CHARS
#undef PS13_DISCORD_VIEW_MAX_BYTES
#undef PS13_DISCORD_VIEW_MAX_PARTS
#undef PS13_DISCORD_VIEW_MAX_RUNTIME_ICONS
#undef PS13_DISCORD_VIEW_MAX_ICON_BYTES
#undef PS13_NOTICE_MAX_TEXT
#undef PS13_ORDER_TITLE_MAX
#undef PS13_ORDER_KIND_MAX
#undef PS13_ORDER_CONDITION_MAX
