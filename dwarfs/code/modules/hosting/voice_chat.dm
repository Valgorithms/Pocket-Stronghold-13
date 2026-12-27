// Launcher voice chat, game side. Backed by core/core/modules/discord/discord_voice.dm;
// CivilizationBot's VoiceLobbies.php is the other end.
//
// PS13 keeps only its game-specific hooks here:
// - Talk keybinding (Character and Settings > Keys, V unless changed).
// - Per-world call name (voice_world_name()) so the lobby and each fortress slot get their own call.
// - Minimum-age confirmation (civ13_age=1 on the join link), handled by core's age_from_topic().
// - Consciousness/life checks for who can speak and hear.

/// Maximum duration (deciseconds) a held talk key stays active without a key-up event.
#define PS13_VOICE_HOLD_TIMEOUT (120 SECONDS)

/// The bot's public voice token address the launcher fetches its Discord token from.
/datum/config_entry/string/voice_token_url
	protection = CONFIG_ENTRY_LOCKED

/// The name this world's call has at the bot: its role and port, unique on one host.
/proc/voice_world_name()
	return "[config ? fortress_role() : "round"]-[world.port]"

/datum/discord_voice/ps13
	enable_voice_controls = TRUE
	enable_voice_matrix = TRUE
	/// REF(client) -> world.time expiry while the client holds the talk key.
	var/tmp/list/held_talk = null

/datum/discord_voice/ps13/can_speak(mob/M)
	if(!ishuman(M) || M.stat != CONSCIOUS)
		return FALSE
	var/mob/living/L = M
	if(L.IsUnconscious() || L.IsSleeping() || L.is_muzzled() || HAS_TRAIT(L, TRAIT_MUTE))
		return FALSE
	return TRUE

/datum/discord_voice/ps13/can_hear(mob/M)
	if(!ishuman(M) || M.stat == DEAD)
		return FALSE
	if(HAS_TRAIT(M, TRAIT_DEAF))
		return FALSE
	return TRUE

/datum/discord_voice/ps13/can_hear_storey(mob/listener, mob/speaker)
	return same_storey(listener, speaker)

/datum/discord_voice/ps13/wall_muffle(mob/listener, mob/speaker)
	var/turf/TL = get_turf(listener)
	var/turf/TS = get_turf(speaker)
	if(!TL || !TS || TL.z != TS.z)
		return 0
	var/s = storey_of(listener)
	if(s != storey_of(speaker))
		return 0
	var/opaque_walls = 0
	for(var/turf/T in get_line(TL, TS))
		if(T == TL || T == TS)
			continue
		if(s)
			if(STOREY_IS_ROCK(s) && !storey_dug(T, s))
				return 0
			if(!storey_see_through(T, s))
				opaque_walls++
				if(opaque_walls > 1)
					return 0
		else
			if(istype(T, /turf/closed/mineral))
				return 0
			var/blocked = T.opacity ? TRUE : FALSE
			if(!blocked)
				for(var/atom/movable/AM in T) // any storey: surface (storey 0) opacity check only
					if(!AM.storey && AM.opacity)
						blocked = TRUE
						break
			if(blocked)
				opaque_walls++
				if(opaque_walls > 1)
					return 0
	return DISCORD_VOICE_WALL_MUFFLE

#ifdef CORE_HAS_DISCORD_VOICE_V2
/datum/discord_voice/ps13/hearers_for(mob/listener, scan_range)
	var/turf/T = voice_turf(listener)
	if(!T)
		return list()
	var/s = storey_of(listener)
	if(s)
		return storey_hearers(scan_range, T, s)
	return hearers(scan_range, T)
#else
/// Uses storey_hearers() off the surface so 2.5D rock walls and storey walls properly
/// occlude voice instead of using surface turf opacity.
/datum/discord_voice/ps13/audible_detailed(mob/listener)
	var/list/hear_map = list()
	var/list/muffle_map = list()
	var/turf/T = listener ? get_turf(listener) : null
	if(!can_hear(listener) || !T)
		return list("hear" = hear_map, "muffle" = muffle_map)
	var/scan_range = (enable_voice_controls || length(modes_by_key)) ? max(range, shout_range) : range
	var/s = storey_of(listener)
	var/list/candidates = s ? storey_hearers(scan_range, T, s) : hearers(scan_range, T)
	for(var/mob/M in candidates) // any storey: filtered by can_hear_storey below
		if(M == listener || !can_hear_storey(listener, M) || !can_speak(M))
			continue
		var/id = speaker_id(M)
		if(!id)
			continue
		var/speaker_range = mob_speak_range(M)
		var/dist = get_dist(T, get_turf(M))
		if(dist > speaker_range)
			continue
		var/volume = volume_at(dist, speaker_range)
		if(volume > hear_map[id])
			hear_map[id] = volume
	if(occluded_range > 0)
		for(var/mob/M in orange(occluded_range, T)) // any storey: filtered by can_hear_storey below
			if(M == listener || !can_hear_storey(listener, M) || !can_speak(M))
				continue
			var/id = speaker_id(M)
			if(!id || hear_map[id])
				continue
			var/speaker_range = mob_speak_range(M)
			var/dist = get_dist(T, get_turf(M))
			if(dist > speaker_range)
				continue
			var/muffle = wall_muffle(listener, M)
			if(!isnum(muffle) || muffle <= 0)
				continue
			var/base_vol = volume_at(dist, speaker_range)
			var/muffled_vol = max(15, round(base_vol * 0.45))
			hear_map[id] = muffled_vol
			muffle_map[id] = muffle
	return list("hear" = hear_map, "muffle" = muffle_map)
#endif

/datum/discord_voice/ps13/holding(client/C, action)
	if(!C || action != "talk" || !held_talk)
		return FALSE
	var/ref = REF(C)
	var/until = held_talk[ref]
	if(!isnum(until))
		return FALSE
	if(until <= world.time)
		LAZYREMOVE(held_talk, ref)
		return FALSE
	return TRUE

/datum/discord_voice/ps13/roster_world()
	return voice_world_name()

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

/// Updates the held talk-key state for client C. Auto-expires after PS13_VOICE_HOLD_TIMEOUT
/// so a lost key-up (focus loss / alt-tab) never leaves push-to-talk stuck open.
/datum/discord_voice/ps13/proc/set_talking(client/C, held)
	if(!C || !key_of(C))
		return
	if(held)
		LAZYSET(held_talk, REF(C), world.time + PS13_VOICE_HOLD_TIMEOUT)
	else
		LAZYREMOVE(held_talk, REF(C))

/// The launcher's poll; never logged, since it comes about ten times a second.
/datum/world_topic/civ13_voice_state
	keyword = "civ13_voice_state"
	log = FALSE
	private = TRUE

/datum/world_topic/civ13_voice_state/Run(list/input)
	return discord_voice().handle_topic(input)

/datum/keybinding/client/communication/voice_talk
	hotkey_keys = list("V")
	name = "voice_talk"
	full_name = "Talk by voice, while held"
	description = "In the launcher's voice chat, to players near you."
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
