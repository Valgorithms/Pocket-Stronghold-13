// Webhooks to CivilizationBot, the Civ 13/14 Discord bot. The bot takes the same
// requests from Civ13: GET [WEBHOOK_ADDRESS]?key=[WEBHOOK_KEY]&method=<method>&data=<json>.
// The host points every Pocket Stronghold world (the Fortress Mode lobby and each
// fortress slot) at the bot's Fortress Mode server, http://127.0.0.1:<bot port>/webhook/fortress,
// so chat, staff lines and the fortresses' stories reach the Civ13 Discord.
//
// Requests leave the game loop: they queue here and go out one at a time through
// rust_g's asynchronous HTTP, so the game never waits on the bot (world.Export would
// stall the server until the bot answers).
//
// The other direction (Discord chat, staff PMs and bans into the game) is bot_bridge.dm.

GLOBAL_VAR_INIT(webhook_can_fire, 0)

/datum/discord_bridge/ps13/context(list/data, method)
	return webhook_add_region(data)

/proc/webhook_send_roundstatus(status, extraData)
	var/list/query = list("status" = status)

	if(extraData)
		query.Add(extraData)

	webhook_send("roundstatus", query)

/proc/webhook_send_runtime(message) //when server logging gets fucked up, discord bot saves the day
	var/list/query = list("message" = message)
	webhook_send("runtimemessage", query)

/// Admin chat. The bot shows the message as it comes, so it carries the sender.
/proc/webhook_send_asay(ckey, message)
	var/list/query = list("ckey" = ckey, "message" = "[ckey]: [message]", "kind" = "asay", "from_staff" = TRUE, "staff_online" = webhook_staff_online())
	webhook_send("asaymessage", query)

/proc/webhook_send_ooc(ckey, message)
	var/list/query = list("ckey" = ckey(ckey), "message" = message)
	webhook_send("oocmessage", query)

/proc/webhook_send_lobby(ckey, message)
	var/list/query = list("ckey" = ckey(ckey), "message" = message)
	webhook_send("lobbymessage", query)

/proc/webhook_send_me(ckey, message)
	var/list/query = list("ckey" = ckey(ckey), "message" = message)
	webhook_send("memessage", query)

/// A new ticket or an admin PM. from_staff is TRUE when an admin wrote it; urgent asks
/// the bot to ping the Discord admins (an urgent ticket).
/proc/webhook_send_ahelp(ckey, message, from_staff = FALSE, urgent = FALSE)
	var/list/query = list("ckey" = ckey, "message" = "[ckey]: [message]", "kind" = "ahelp", "from_staff" = from_staff ? TRUE : FALSE, "staff_online" = webhook_staff_online())
	webhook_send(urgent ? "urgentasaymessage" : "ahelpmessage", query)

/**
 * An admin help ticket event for the bot's private Discord ticket threads (CivilizationBot
 * Tickets.php): open, reopen, message, resolved, closed or rejected. One thread per ticket;
 * staff replies there come back as Discord PMs, and closes as SQL/discord2ticket.txt.
 */
/proc/webhook_send_ticket(event, datum/admin_help/ticket, author = "", message = "", from_staff = FALSE)
	if(!ticket || !ticket.initiator_ckey)
		return
	var/list/query = list(
		"event" = event,
		"id" = ticket.discord_id(),
		"kind" = "ahelp",
		"ckey" = ticket.initiator_ckey,
		"key" = ticket.initiator?.key || ticket.initiator_ckey,
		"author" = "[author]",
		"from_staff" = from_staff ? TRUE : FALSE,
		"message" = "[message]",
		"staff_online" = webhook_staff_online(),
	)
	webhook_send("ticket", query)

/proc/webhook_send_garbage(ckey, message)
	var/list/query = list("ckey" = ckey, "message" = message)
	webhook_send("garbage", query)

/proc/webhook_send_token(ckey, token)
	var/list/query = list("ckey" = ckey, "token" = token)
	webhook_send("token", query)

/// A dwarf is ready at an altar (altar.dm): the bot invites Discord to come and take it.
/proc/webhook_send_respawn_notice(ckey, message)
	var/list/query = list("ckey" = ckey(ckey), "message" = message)
	webhook_send("respawn_notice", query)

/proc/webhook_send_login(ckey, ip = "", cid = "")
	var/list/query = list("ckey" = ckey(ckey), "ip" = ip, "cid" = cid)
	webhook_send("login", query)

/proc/webhook_send_logout(ckey)
	var/list/query = list("ckey" = ckey(ckey))
	webhook_send("logout", query)

/proc/webhook_send_status_update(event, data)
	var/list/query = list("event" = event, "data" = data)
	webhook_send("status_update", query)

/**
 * A fortress event for Discord.
 *
 * event is one of:
 * - "chronicle": a line of a running fortress's chronicle (fortress_state.dm add_chronicle),
 *   with "date", the fortress's calendar date;
 * - "founded", "woke", "slept", "queued": the lobby's fortress store (fortress_store.dm).
 *
 * "fortress" and "fortress_id" name the fortress. The bot gathers a fortress's chronicle
 * lines for a short while and posts them together.
 */
/proc/webhook_send_fortress_event(event, fortress_name, fortress_id, text, date)
	var/list/query = list("event" = event, "fortress" = copytext(fortress_name || "", 1, 81), "fortress_id" = fortress_id || "")
	if(text)
		query["text"] = copytext(text, 1, 401)
	if(date)
		query["date"] = copytext(date, 1, 81)
	webhook_send("fortress_event", query)

/// Online admins who can answer a ticket, so the bot only pings when nobody can.
/proc/webhook_staff_online()
	. = 0
	for(var/client/C as anything in GLOB.admins)
		if(C.holder && check_rights_for(C, R_ADMIN))
			.++

/// Names this world for the bot, as Civ13's regions do: "region" is the Fortress Mode
/// role (lobby, fort or round) and "region_name" the fortress or lobby. Returns query.
/proc/webhook_add_region(list/query)
	if(!islist(query))
		return query
	query["region"] = fortress_role()
	if(fortress_lobby())
		query["region_name"] = "Fortress lobby"
	else if(fortress_slot_world() && embark_site().fortress_name)
		query["region_name"] = copytext(embark_site().fortress_name, 1, 81)
	return query

/// TRUE when this world posts to the bot.
/proc/webhook_enabled()
	return GLOB.webhook_can_fire && CONFIG_GET(string/webhook_address) && CONFIG_GET(string/webhook_key) ? TRUE : FALSE

/proc/webhook_send(method, data)
	if(!webhook_enabled())
		return
	var/datum/discord_bridge/bridge = discord_bridge()
	var/address = CONFIG_GET(string/webhook_address)
	var/key = CONFIG_GET(string/webhook_key)
	if(bridge.address != address || bridge.key != key)
		bridge.configure(address, key)
	bridge.send(method, data)
