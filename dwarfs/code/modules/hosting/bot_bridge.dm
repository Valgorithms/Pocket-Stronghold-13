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
	GLOB.discord_bans.register_ban_records(bridge)
	bridge.on_record("ticket", null, GLOBAL_PROC_REF(bot_bridge_ticket_close), 4)

/// Loads SQL/approved.txt (ckey = discord_id per line) into discord_link(), when present.
/proc/discord_link_load_approved(path = DISCORD_APPROVED_FILE)
	return discord_link().load_approved_file(path, FALSE, FALSE)

/// TRUE when key is either a canonical BYOND ckey or a verified "d:<DiscordID>" account key.
/proc/is_valid_fortress_account_key(key)
	if(!istext(key) || !length(key))
		return FALSE
	return ckey(key) == key || is_discord_account_key(key)

/// Canonicalizes a BYOND ckey or preserves a valid "d:<DiscordID>" account key. Returns null when invalid.
/proc/normalize_fortress_account_key(key)
	if(!istext(key))
		return null
	var/trimmed = trim(key)
	if(!length(trimmed))
		return null
	if(is_discord_account_key(trimmed))
		return trimmed
	var/normalized = ckey(trimmed)
	return length(normalized) ? normalized : null

/// Resolves a "d:<DiscordID>" account key back to its linked BYOND ckey, or returns normalized key.
/proc/discord_link_resolve_ckey(account_key)
	return discord_link().resolve_account_ckey(account_key)

/// Player verb: links this BYOND account to a Discord account using a single-use code from the bot.
/client/verb/verify_discord()
	set name = "Verify Discord"
	set category = "OOC"
	set desc = "Link this BYOND account to your Discord account with a code from /civ verify."
	var/datum/discord_link/linker = discord_link()
	if(!linker.enabled() && config)
		linker.configure(CONFIG_GET(string/webhook_address), CONFIG_GET(string/webhook_key))
	if(is_guest_account(key))
		to_chat(src, span_warning("Guest accounts cannot be linked. Sign in to BYOND first."))
		return
	if(linker.linked_id(ckey))
		to_chat(src, span_notice("This BYOND account is already linked to Discord."))
		return
	var/code = tgui_input_text(src, "In Discord, run /civ verify and click Get in-game code. The bot sends you a private code like ABCD-EFGH. Type it here. Never type a code someone else gave you: it would link your BYOND account to their Discord.", "Verify Discord", max_length = 64, encode = FALSE)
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
	var/ooc_line = span_ooc(span_prefix("DISCORD:</span> <EM>[sender]:</EM> <span class='message linkify'>[message]"))
	for(var/client/C as anything in GLOB.clients)
		if(C.prefs && !(C.prefs.chat_toggles & CHAT_OOC))
			continue
		to_chat(C, ooc_line)
	ps13_discord_capture_chat(world, ooc_line)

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

GLOBAL_DATUM_INIT(discord_bans, /datum/discord_ban_store/ps13, ps13_init_discord_bans())

/proc/ps13_init_discord_bans()
	discord_ban_store_type = /datum/discord_ban_store/ps13
	return discord_bans()

/// PS13 wrapper over core/modules/discord/discord_bans.dm preserving DisplayTimeText,
/// admin logging/alerts, and live client kick behavior.
/datum/discord_ban_store/ps13
	path = DISCORD_BANS_FILE
	appeal_text = "Appeal on the Civ 13/14 Discord."

/datum/discord_ban_store/ps13/log_error(message)
	log_world(message)

/datum/discord_ban_store/ps13/format_remaining(minutes)
	return DisplayTimeText(minutes MINUTES)

/datum/discord_ban_store/ps13/on_invalid_duration(key, duration, admin)
	message_admins("[admin] banned [key] from Discord for \"[html_encode(duration)]\", which is not a length this server reads. The ban was not set.")

/datum/discord_ban_store/ps13/on_ban(key, duration, reason, admin, list/entry)
	var/length_text = entry["until"] ? "for [html_encode(duration)]" : "permanently"
	log_admin_private("DISCORD BAN: [admin] banned [key] [length_text]: [reason]")
	message_admins("[admin] banned [key] [length_text] from Discord: [reason]")
	var/client/C = GLOB.directory[key]
	if(C)
		to_chat(C, span_boldannounce("You have been banned [length_text] by [admin]: [reason]"))
		qdel(C)

/datum/discord_ban_store/ps13/on_unban(key, admin)
	log_admin_private("DISCORD UNBAN: [admin] lifted the ban on [key]")
	message_admins("[admin] lifted the Discord ban on [key].")

#undef DISCORD_BANS_FILE
#undef DISCORD_APPROVED_FILE
#undef BOT_BRIDGE_NAME_LEN
#undef BOT_BRIDGE_TEXT_LEN
