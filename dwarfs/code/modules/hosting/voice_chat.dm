// Launcher voice chat, game side. Backed by core/core/modules/discord/discord_voice.dm;
// CivilizationBot's VoiceLobbies.php is the other end.
//
// PS13 keeps only its game-specific hooks here:
// - Talk keybinding (Game Preferences > Keybindings, default V).
// - Per-world call name (voice_world_name()) so the lobby and each fortress slot get their own call.
// - Minimum-age confirmation (civ13_age=1 on the join link), handled by core's age_from_topic().
// - Consciousness/life checks for who can speak and hear.

/// The bot's public voice token address the launcher fetches its Discord token from.
/datum/config_entry/string/voice_token_url
	protection = CONFIG_ENTRY_LOCKED

/// The name this world's call has at the bot: its role and port, unique on one host.
/proc/voice_world_name()
	return "[config ? fortress_role() : "round"]-[world.port]"

/datum/discord_voice/ps13
	/// REF(client) -> TRUE while the client holds the talk key.
	var/tmp/list/held_talk = null

/datum/discord_voice/ps13/can_speak(mob/M)
	return ishuman(M) && M.stat == CONSCIOUS

/datum/discord_voice/ps13/can_hear(mob/M)
	return ishuman(M) && M.stat != DEAD

/datum/discord_voice/ps13/holding(client/C, action)
	return C && action == "talk" && held_talk && held_talk[REF(C)] ? TRUE : FALSE

/datum/discord_voice/ps13/roster_world()
	return voice_world_name()

/datum/discord_voice/ps13/attach(client/C, key, age_confirmed = FALSE)
	if(!C || !key)
		return FALSE
	if(clients_by_key && clients_by_key[key] && clients_by_key[key] != C)
		return FALSE
	// core's attach() omits TIMER_STOPPABLE, which tgstation requires for deltimer().
	if(!roster_timer)
		roster_timer = addtimer(CALLBACK(src, PROC_REF(roster_tick)), roster_interval, TIMER_LOOP | TIMER_STOPPABLE)
	return ..()

/datum/discord_voice/ps13/detach(client/C)
	if(C)
		LAZYREMOVE(held_talk, REF(C))
	return ..()

/datum/discord_voice/ps13/forget(key)
	var/client/C = clients_by_key ? clients_by_key[key] : null
	if(C)
		LAZYREMOVE(held_talk, REF(C))
	return ..()

/datum/discord_voice/ps13/post(body)
	if(!webhook_enabled())
		return null
	return ..()

/datum/discord_voice/ps13/roster_tick()
	if(webhook_enabled())
		var/address = CONFIG_GET(string/webhook_address)
		var/key = CONFIG_GET(string/webhook_key)
		var/token = CONFIG_GET(string/voice_token_url)
		if(!roster_url || roster_key != key || (!isnull(token) && token_url != valid_token_url(token)))
			configure(address, key, token)
	return ..()

/// Updates the held talk-key state for client C.
/datum/discord_voice/ps13/proc/set_talking(client/C, held)
	if(!C || !key_of(C))
		return
	if(held)
		LAZYSET(held_talk, REF(C), TRUE)
	else
		LAZYREMOVE(held_talk, REF(C))

/// The launcher's poll; never logged, since it comes about ten times a second.
/datum/world_topic/civ13_voice_state
	keyword = "civ13_voice_state"
	log = FALSE

/datum/world_topic/civ13_voice_state/Run(list/input)
	return discord_voice().handle_topic(input)

/datum/keybinding/client/communication/voice_talk
	hotkey_keys = list("V")
	name = "voice_talk"
	full_name = "Voice Chat Talk"
	description = "Hold to talk to nearby players in the launcher's voice chat."
	keybind_signal = COMSIG_KB_CLIENT_VOICETALK_DOWN

/datum/keybinding/client/communication/voice_talk/down(client/user)
	. = ..()
	if(.)
		return
	var/datum/discord_voice/ps13/voice = discord_voice()
	if(istype(voice))
		voice.set_talking(user, TRUE)
	return TRUE

/datum/keybinding/client/communication/voice_talk/up(client/user)
	var/datum/discord_voice/ps13/voice = discord_voice()
	if(istype(voice))
		voice.set_talking(user, FALSE)
	return TRUE
