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

#define DISCORD_BANS_FILE "data/discord_bans.json"
#define DISCORD_APPROVED_FILE "SQL/approved.txt"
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
	bot_bridge_ensure_handlers()
	discord_bridge().poll()

/// Registers PS13's Discord-to-world record handlers on the shared discord_bridge() singleton.
/proc/bot_bridge_ensure_handlers()
	var/datum/discord_bridge/bridge = discord_bridge()
	if(length(bridge.handlers))
		return
	bridge.on_record("ooc", null, GLOBAL_PROC_REF(bot_bridge_ooc), 2)
	bridge.on_record("admin", null, GLOBAL_PROC_REF(bot_bridge_asay), 2)
	bridge.on_record("dm", null, GLOBAL_PROC_REF(bot_bridge_pm), 3)
	bridge.on_record("ban", null, GLOBAL_PROC_REF(bot_bridge_ban), 4)
	bridge.on_record("unban", null, GLOBAL_PROC_REF(bot_bridge_unban), 2)
	bridge.on_record("ticket", null, GLOBAL_PROC_REF(bot_bridge_ticket_close), 4)

/proc/bot_bridge_ban(admin, target, duration, reason)
	GLOB.discord_bans.add(target, duration, reason, admin)

/proc/bot_bridge_unban(admin, target)
	GLOB.discord_bans.remove(target, admin)

/// Loads SQL/approved.txt (ckey = discord_id per line) into discord_link(), when present.
/proc/discord_link_load_approved(path = DISCORD_APPROVED_FILE)
	if(!istext(path) || !fexists(path))
		return 0
	var/text = file2text(path)
	if(!istext(text))
		return 0
	var/list/pairs = list()
	for(var/line in splittext(replacetext(text, ascii2text(13), ""), "\n"))
		var/separator = findtext(line, "=")
		if(!separator)
			continue
		var/account = ckey(copytext(line, 1, separator))
		var/discord_id = trim(copytext(line, separator + 1))
		if(length(account) && length(discord_id))
			pairs[account] = discord_id
	return discord_link().set_links(pairs)

/// TRUE when key is a Discord-only account identifier ("d:<17-20 digit snowflake>").
/proc/is_discord_account_key(key)
	if(!istext(key))
		return FALSE
	var/static/regex/pattern = regex(@"^d:[1-9][0-9]{16,19}$")
	return pattern.Find(key) ? TRUE : FALSE

/// TRUE when key is either a canonical BYOND ckey or a verified "d:<DiscordID>" account key.
/proc/is_valid_fortress_account_key(key)
	if(!istext(key) || !length(key))
		return FALSE
	return ckey(key) == key || is_discord_account_key(key)

/// Resolves a "d:<DiscordID>" account key back to its linked BYOND ckey, or returns normalized key.
/proc/discord_link_resolve_ckey(account_key)
	if(!istext(account_key) || !length(account_key))
		return null
	if(is_discord_account_key(account_key))
		var/discord_id = copytext(account_key, 3)
		var/list/links = discord_link()?.links
		if(islist(links))
			for(var/account in links)
				if("[links[account]]" == discord_id)
					return account
		return account_key
	var/normalized = ckey(account_key)
	return length(normalized) ? normalized : null

/// Player verb: links this BYOND account to a Discord account using a single-use code from the bot.
/client/verb/verify_discord()
	set name = "Verify Discord"
	set category = "OOC"
	set desc = "Link this BYOND account to your Discord account with a code from /approveme."
	var/datum/discord_link/linker = discord_link()
	if(!linker.enabled() && config)
		linker.configure(CONFIG_GET(string/webhook_address), CONFIG_GET(string/webhook_key))
	if(is_guest_account(key))
		to_chat(src, span_warning("Guest accounts cannot be linked. Sign in to BYOND first."))
		return
	if(linker.linked_id(ckey))
		to_chat(src, span_notice("This BYOND account is already linked to Discord."))
		return
	var/code = input(src, "In Discord, run /approveme and leave the ckey empty. The bot sends you a private code like ABCD-EFGH. Type it here.\n\nNever type a code someone else gave you: it would link your BYOND account to their Discord.", "Verify Discord") as text|null
	if(!code || QDELETED(src))
		return
	var/player_ckey = ckey
	to_chat(src, span_notice("Checking your code with the Discord bot..."))
	var/list/answer = linker.verify(player_ckey, code)
	if(!src || QDELETED(src))
		return
	log_admin("[player_ckey] used Verify Discord: [answer["ok"] ? "linked" : "refused"].")
	to_chat(src, answer["ok"] ? span_notice(html_encode(answer["message"])) : span_warning(html_encode(answer["message"])))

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

#undef DISCORD_BANS_FILE
#undef DISCORD_APPROVED_FILE
#undef DISCORD_BAN_EPOCH
#undef BOT_BRIDGE_NAME_LEN
#undef BOT_BRIDGE_TEXT_LEN
