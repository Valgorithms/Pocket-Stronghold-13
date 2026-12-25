// Discord into the game: CivilizationBot (the Civ 13/14 Discord bot) talks to Pocket
// Stronghold worlds the way it talks to Civ13's. It appends one record per line to
// files in this world's SQL/ folder, fields separated by ":::", and the world reads
// and clears them every few seconds:
//
//   SQL/discord2ooc.txt    sender:::message           Discord OOC, shown to everyone
//   SQL/discord2admin.txt  sender:::message           Discord admin chat, shown to admins
//   SQL/discord2dm.txt     sender:::ckey:::message    a staff PM to one player
//   SQL/discord2ban.txt    admin:::ckey:::duration:::reason   a ban ("1 hour", "3 days", "999 years")
//   SQL/discord2unban.txt  admin:::ckey               lifts a Discord ban
//   SQL/discord2ticket.txt closer:::ckey:::how:::id   a staff button closed the player's ticket
//                                                      (how: resolved, closed or rejected; id: discord_id())
//
// While Fortress Mode runs, the bot writes chat to the lobby and every fortress slot,
// and bans to every Fortress Mode world (awake or not, so a sleeping slot reads them
// when it starts). Bans are kept in data/discord_bans.json and checked in
// world/IsBanned (IsBanned.dm), so they work without the database.
//
// The other direction (game to Discord) is webhook.dm.

#define BOT_BRIDGE_OOC "SQL/discord2ooc.txt"
#define BOT_BRIDGE_ADMIN "SQL/discord2admin.txt"
#define BOT_BRIDGE_DM "SQL/discord2dm.txt"
#define BOT_BRIDGE_BAN "SQL/discord2ban.txt"
#define BOT_BRIDGE_UNBAN "SQL/discord2unban.txt"
#define BOT_BRIDGE_TICKET "SQL/discord2ticket.txt"
#define DISCORD_BANS_FILE "data/discord_bans.json"
/// Minutes from 2000 (BYOND's realtime start) to 2020, so ban times stay small enough
/// for BYOND's numbers to hold to the minute.
#define DISCORD_BAN_EPOCH 10519200
/// The longest sender name and message taken from Discord.
#define BOT_BRIDGE_NAME_LEN 45
#define BOT_BRIDGE_TEXT_LEN 1024

SUBSYSTEM_DEF(bot_bridge)
	name = "Discord Bridge"
	wait = 2 SECONDS
	flags = SS_NO_INIT | SS_BACKGROUND | SS_KEEP_TIMING
	runlevels = RUNLEVEL_LOBBY | RUNLEVEL_SETUP | RUNLEVEL_GAME | RUNLEVEL_POSTGAME

/datum/controller/subsystem/bot_bridge/fire(resumed)
	for(var/list/fields as anything in bot_bridge_take(BOT_BRIDGE_OOC, 2))
		bot_bridge_ooc(fields[1], fields[2])
	for(var/list/fields as anything in bot_bridge_take(BOT_BRIDGE_ADMIN, 2))
		bot_bridge_asay(fields[1], fields[2])
	for(var/list/fields as anything in bot_bridge_take(BOT_BRIDGE_DM, 3))
		bot_bridge_pm(fields[1], fields[2], fields[3])
	for(var/list/fields as anything in bot_bridge_take(BOT_BRIDGE_BAN, 4))
		GLOB.discord_bans.add(fields[2], fields[3], fields[4], fields[1])
	for(var/list/fields as anything in bot_bridge_take(BOT_BRIDGE_UNBAN, 2))
		GLOB.discord_bans.remove(fields[2], fields[1])
	for(var/list/fields as anything in bot_bridge_take(BOT_BRIDGE_TICKET, 4))
		bot_bridge_ticket_close(fields[1], fields[2], fields[3], fields[4])

/// Reads and clears one of the bot's files. Returns its records with the given number
/// of fields; other lines are skipped.
/proc/bot_bridge_take(path, field_count)
	. = list()
	if(!fexists(path))
		return
	var/text = file2text(path)
	fdel(path)
	for(var/line in splittext(text, "\n"))
		var/list/fields = splittext(trim(line), ":::")
		if(length(fields) == field_count)
			. += list(fields)

/// Untrusted Discord text, cut to length and escaped for chat. Empty when nothing is left.
/proc/bot_bridge_clean(text, limit)
	return trim(html_encode(copytext_char(trim(text), 1, limit + 1)))

/proc/bot_bridge_ooc(sender, message)
	sender = bot_bridge_clean(sender, BOT_BRIDGE_NAME_LEN)
	message = bot_bridge_clean(message, BOT_BRIDGE_TEXT_LEN)
	if(!sender || !message)
		return
	if(!GLOB.ooc_allowed)
		return
	log_ooc("DISCORD: [sender]: [message]")
	for(var/client/C as anything in GLOB.clients)
		if(C.prefs && !(C.prefs.chat_toggles & CHAT_OOC))
			continue
		to_chat(C, span_ooc(span_prefix("DISCORD:</span> <EM>[sender]:</EM> <span class='message linkify'>[message]")))

/proc/bot_bridge_asay(sender, message)
	sender = bot_bridge_clean(sender, BOT_BRIDGE_NAME_LEN)
	message = bot_bridge_clean(message, BOT_BRIDGE_TEXT_LEN)
	if(!sender || !message)
		return
	log_admin_private("DISCORD ASAY: [sender]: [message]")
	to_chat(GLOB.admins,
		type = MESSAGE_TYPE_ADMINCHAT,
		html = "<span class='adminsay'><span class='prefix'>DISCORD ADMIN:</span> <EM>[sender]</EM>: <span class='message linkify'>[message]</span></span>",
		confidential = TRUE)

/// A staff PM from Discord, through the external PM every tgstation server has (TgsPm).
/// The player answers by clicking the name, and the answer goes back to Discord.
/proc/bot_bridge_pm(sender, target, message)
	sender = bot_bridge_clean(sender, BOT_BRIDGE_NAME_LEN)
	target = ckey(target)
	if(!sender || !target || !GLOB.directory[target])
		return
	TgsPm(target, copytext_char(message, 1, BOT_BRIDGE_TEXT_LEN + 1), sender)

/// A ticket closed from its Discord thread. Not sent back to Discord, which already shows it.
/// Only the ticket the button belongs to closes: a stale button never closes a newer ticket.
/// Returns TRUE when an open ticket was closed.
/proc/bot_bridge_ticket_close(closer, target, how, ticket_id)
	closer = bot_bridge_clean(closer, BOT_BRIDGE_NAME_LEN)
	target = ckey(target)
	if(!closer || !target || !(how in list("resolved", "closed", "rejected")))
		return FALSE
	var/datum/admin_help/ticket = GLOB.ahelp_tickets.CKey2ActiveTicket(target)
	if(!ticket || ticket.discord_id() != trim("[ticket_id]"))
		return FALSE
	var/by = "[closer] (Discord)"
	ticket.closing_from_discord = TRUE
	switch(how)
		if("resolved")
			ticket.Resolve(by, silent = TRUE)
		if("rejected")
			if(ticket.initiator)
				ticket.initiator.giveadminhelpverb()
				to_chat(ticket.initiator, span_red("<b>Ticket rejected.</b> Try again, calmly and clearly, naming anyone you are reporting."), confidential = TRUE)
			ticket.AddInteraction("Rejected by [by].")
			ticket.Close(by, silent = TRUE)
		else
			if(ticket.initiator)
				to_chat(ticket.initiator, span_notice("Your ticket was closed by [by]."), confidential = TRUE)
			ticket.Close(by, silent = TRUE)
	ticket.closing_from_discord = FALSE
	var/msg = "Ticket #[ticket.id] [how] by [by]."
	message_admins(msg)
	log_admin_private(msg)
	return TRUE

GLOBAL_DATUM_INIT(discord_bans, /datum/discord_bans, new)

/// Bans set from Discord, by ckey.
/datum/discord_bans
	/// Where the bans are kept.
	var/path = DISCORD_BANS_FILE
	var/loaded = FALSE
	/// ckey = list("admin", "reason", "duration", "set", "until"); until is minutes since
	/// 2020 (DISCORD_BAN_EPOCH), 0 for a permanent ban.
	var/list/bans = list()

/proc/discord_ban_now()
	return round(world.realtime / 600) - DISCORD_BAN_EPOCH

/// A ban length in minutes, 0 for permanent, or null when the text can't be read.
/// Takes "<number> <unit>" (minutes, hours, days, weeks, months, years) or "perm...".
/proc/discord_ban_minutes(duration)
	duration = lowertext(trim("[duration]"))
	if(findtext(duration, "perm") == 1)
		return 0
	var/list/parts = splittext(duration, " ")
	if(length(parts) != 2)
		return null
	var/amount = text2num(parts[1])
	if(!isnum(amount) || amount <= 0)
		return null
	var/unit = parts[2]
	if(copytext(unit, -1) == "s")
		unit = copytext(unit, 1, -1)
	var/minutes
	switch(unit)
		if("minute", "min")
			minutes = amount
		if("hour", "hr")
			minutes = amount * 60
		if("day")
			minutes = amount * 1440
		if("week")
			minutes = amount * 10080
		if("month")
			minutes = amount * 43200
		if("year")
			if(amount >= 100)
				return 0 // "999 years" is how the bot spells permanent
			minutes = amount * 525600
		else
			return null
	return max(round(minutes), 1)

/datum/discord_bans/proc/load()
	if(loaded)
		return
	loaded = TRUE
	if(!fexists(path))
		return
	var/list/data = safe_json_decode(file2text(path))
	if(!islist(data))
		log_world("ERROR: [path] is not valid JSON; Discord bans were not loaded.")
		return
	for(var/key in data)
		if(istext(key) && ckey(key) == key && islist(data[key]))
			bans[key] = data[key]

/datum/discord_bans/proc/save()
	// text2file appends; avoid corrupting existing bans JSON if removal failed.
	if(fexists(path) && (!fdel(path) || fexists(path)))
		log_world("ERROR: could not replace [path]; Discord bans were not written.")
		return FALSE
	if(!text2file(json_encode(bans), path))
		log_world("ERROR: could not write [path]; Discord bans may be stale.")
		return FALSE
	return TRUE

/// Sets a ban from Discord, removes the player if they are here, and tells the admins.
/datum/discord_bans/proc/add(key, duration, reason, admin)
	load()
	key = ckey(key)
	admin = bot_bridge_clean(admin, BOT_BRIDGE_NAME_LEN) || "Discord"
	reason = bot_bridge_clean(reason, BOT_BRIDGE_TEXT_LEN) || "No reason given"
	if(!key)
		return FALSE
	var/minutes = discord_ban_minutes(duration)
	if(isnull(minutes))
		message_admins("[admin] banned [key] from Discord for \"[html_encode(duration)]\", which is not a length this server reads. The ban was not set.")
		return FALSE
	bans[key] = list(
		"admin" = admin,
		"reason" = reason,
		"duration" = minutes ? html_encode(duration) : "permanent",
		"set" = time2text(world.realtime, "YYYY-MM-DD hh:mm"),
		"until" = minutes ? discord_ban_now() + minutes : 0)
	save()
	var/length_text = minutes ? "for [html_encode(duration)]" : "permanently"
	log_admin_private("DISCORD BAN: [admin] banned [key] [length_text]: [reason]")
	message_admins("[admin] banned [key] [length_text] from Discord: [reason]")
	var/client/C = GLOB.directory[key]
	if(C)
		to_chat(C, span_boldannounce("You have been banned [length_text] by [admin]: [reason]"))
		qdel(C)
	return TRUE

/datum/discord_bans/proc/remove(key, admin)
	load()
	key = ckey(key)
	if(!key || !bans[key])
		return FALSE
	bans -= key
	save()
	admin = bot_bridge_clean(admin, BOT_BRIDGE_NAME_LEN) || "Discord"
	log_admin_private("DISCORD UNBAN: [admin] lifted the ban on [key]")
	message_admins("[admin] lifted the Discord ban on [key].")
	return TRUE

/// The ban on key, or null. A ban that ran out is dropped.
/datum/discord_bans/proc/active(key)
	load()
	var/list/ban = bans[key]
	if(!islist(ban))
		return null
	if(isnum(ban["until"]) && ban["until"] > 0 && ban["until"] <= discord_ban_now())
		bans -= key
		save()
		return null
	return ban

/// What world/IsBanned returns for a Discord ban on key, or null.
/datum/discord_bans/proc/refusal(key)
	var/list/ban = active(key)
	if(!ban)
		return null
	var/until = ban["until"] ? " It ends in about [DisplayTimeText((ban["until"] - discord_ban_now()) MINUTES)]." : " It is permanent."
	return list("reason" = "banned", "desc" = "\nReason: You were banned by [ban["admin"]] on [ban["set"]]: [ban["reason"]].[until] Appeal on the Civ 13/14 Discord.")

#undef BOT_BRIDGE_OOC
#undef BOT_BRIDGE_ADMIN
#undef BOT_BRIDGE_DM
#undef BOT_BRIDGE_BAN
#undef BOT_BRIDGE_UNBAN
#undef BOT_BRIDGE_TICKET
#undef DISCORD_BANS_FILE
#undef DISCORD_BAN_EPOCH
#undef BOT_BRIDGE_NAME_LEN
#undef BOT_BRIDGE_TEXT_LEN
