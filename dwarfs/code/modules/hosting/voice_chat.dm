// Launcher voice chat, game side. Ported from Civ13 (code/modules/voice/voice_chat.dm,
// Civ13 docs/launcher-voice-plan.md); CivilizationBot's VoiceLobbies.php is the other end.
//
// The launcher joins with byond://host:port?civ13_voice=<key>. The key is a random
// per-connection secret that only that launcher and this world know. The game, not the
// player, decides who hears whom:
// - Voice identity is the BYOND key, so no Discord login is needed. Every roster POST
//   (WEBHOOK_ADDRESS/voice_roster) lists ckey and voice key. CivilizationBot gives each
//   ckey a Discord provisional account (or the player's linked account), hands the
//   launcher its token over HTTPS when it shows the voice key, and answers with the
//   Discord user ID of every ckey.
// - The bot keeps one Discord voice lobby per world, with members set from that roster.
//   Every Pocket Stronghold world posts to the same bot server, so the roster names the
//   world ("world"): the lobby and each fortress slot get their own call.
// - A player hears only voice players their dwarf can see on the same storey, louder
//   when closer. The launcher reads that list with the civ13_voice_state topic and sets
//   each participant's volume.
// - Talk is an ordinary held keybinding (Game Preferences > Keybindings, default V).
//   The launcher reads "talk" from the answer, so the voice app never watches the keyboard.
// There is no team call yet: fortresses have no factions that need a private channel.
// Volume is presentation, not confidentiality: a modified client can still play the
// whole call. Players can always mute anyone themselves.

#define VOICE_KEY_MIN_LENGTH 32
#define VOICE_KEY_MAX_LENGTH 64
#define VOICE_RANGE 10
/// Deciseconds the in-sight list is reused.
#define VOICE_STATE_CACHE (5)
/// Deciseconds between answered polls per voice key.
#define VOICE_POLL_INTERVAL (1)
#define VOICE_ROSTER_INTERVAL (5 SECONDS)
/// Shorter than CivilizationBot's 45-second lease.
#define VOICE_ROSTER_KEEPALIVE (20 SECONDS)
/// Keep serving empty rosters a while so the bot empties the call before voice stops.
#define VOICE_EMPTY_LINGER (60 SECONDS)

GLOBAL_DATUM_INIT(voice_chat, /datum/voice_chat, new)

/// The launcher's voice secret, never logged.
/client/var/tmp/voice_key = null

/// The bot's public voice token address the launcher fetches its Discord token from.
/datum/config_entry/string/voice_token_url
	protection = CONFIG_ENTRY_LOCKED

/// The voice key from a join link's topic, or null. Anything malformed is ignored.
/proc/voice_key_from_topic(topic)
	if(!istext(topic) || !length(topic) || length(topic) > 2048)
		return null
	var/list/params = params2list(topic)
	var/key = params["civ13_voice"]
	if(!istext(key) || length(key) < VOICE_KEY_MIN_LENGTH || length(key) > VOICE_KEY_MAX_LENGTH)
		return null
	var/static/regex/urlsafe = regex(@"^[A-Za-z0-9_-]+$")
	if(!urlsafe.Find(key))
		return null
	return key

/// What the launcher sends when it polls: sha1 of a label and its key, so the key itself
/// never crosses the network after the join.
/proc/voice_poll_id(key)
	return sha1("civ13-voice-state:[key]")

/// 0-100: how loud a speaker this many tiles away sounds.
/proc/voice_volume_at(distance)
	if(!isnum(distance) || distance < 0 || distance > VOICE_RANGE)
		return 0
	if(distance <= 2)
		return 100
	if(distance <= 5)
		return 75
	if(distance <= 8)
		return 50
	return 30

/// A body that can talk: a conscious human.
/proc/voice_can_speak(mob/M)
	return ishuman(M) && M.stat == CONSCIOUS

/// A body that can hear: any living human, even knocked out.
/proc/voice_can_hear(mob/M)
	return ishuman(M) && M.stat != DEAD

/// A Discord user ID (snowflake), as text.
/proc/voice_discord_id(id)
	var/static/regex/snowflake = regex(@"^[0-9]{17,20}$")
	return istext(id) && snowflake.Find(id)

/// The bot's public token address, or null when it is not a plain http(s) URL.
/proc/voice_token_url()
	return voice_token_url_valid(config ? CONFIG_GET(string/voice_token_url) : null)

/proc/voice_token_url_valid(url)
	if(!istext(url) || length(url) > 512)
		return null
	var/static/regex/web = regex(@"^https?:/{2}[^\s/?#@]+(/[^\s?#]*)?$", "i")
	return web.Find(url) ? url : null

/// Where to POST the roster: WEBHOOK_ADDRESS + "/voice_roster", only when that address is
/// loopback or https (the request carries the webhook key). Null otherwise.
/proc/voice_roster_endpoint(address)
	if(!istext(address) || length(address) > 512)
		return null
	var/static/regex/safe = regex(@"^(https:/{2}[^\s/?#@]+|http:/{2}(127\.0\.0\.1|localhost|\[::1\])(:[0-9]{1,5})?)(/[^\s?#]*)?$", "i")
	if(!safe.Find(address))
		return null
	while(copytext(address, -1) == "/")
		address = copytext(address, 1, -1)
	return "[address]/voice_roster"

/// The name this world's call has at the bot: its role and port, unique on one host.
/proc/voice_world_name()
	return "[fortress_role()]-[world.port]"

/datum/voice_chat
	/// voice key -> client
	var/list/clients_by_key = list()
	/// voice key -> list("at" = world.time, "gen", "hear")
	var/list/answers = list()
	/// voice key -> world.time of the next answered poll
	var/list/poll_next = list()
	/// voice key -> list("gen", "mob", "alive")
	var/list/generations = list()
	/// ckey -> Discord user ID, from the bot's roster answer
	var/list/ids = list()
	/// voice_poll_id(key) -> voice key
	var/list/poll_ids = list()
	/// voice key -> TRUE while its player holds the talk key
	var/list/talking = list()
	/// JSON of the last roster POSTed
	var/last_roster = null
	var/last_roster_at = -100000
	var/datum/http_request/roster_request = null
	var/roster_timer = null
	/// First confirmed empty delivery in this idle period.
	var/empty_ack_at = null
	/// The in-flight roster was empty and no client has attached since.
	var/sent_empty = FALSE

/// Links voice key to client C unless another client already holds that key.
/datum/voice_chat/proc/attach(client/C, key)
	if(!C || !key)
		return
	if(clients_by_key[key] && clients_by_key[key] != C)
		return // a duplicate key keeps its first owner; the second launcher gets nothing
	empty_ack_at = null
	sent_empty = FALSE
	C.voice_key = key
	clients_by_key[key] = C
	poll_ids[voice_poll_id(key)] = key
	if(!roster_timer)
		roster_timer = addtimer(CALLBACK(src, PROC_REF(roster_tick)), VOICE_ROSTER_INTERVAL, TIMER_LOOP | TIMER_STOPPABLE)

/// Unlinks client C from voice chat and clears its stored voice state.
/datum/voice_chat/proc/detach(client/C)
	if(!C || !C.voice_key)
		return
	forget(C.voice_key, C)
	C.voice_key = null

/datum/voice_chat/proc/forget(key, client/owner)
	if(!owner || clients_by_key[key] == owner)
		clients_by_key -= key
		poll_ids -= voice_poll_id(key)
	answers -= key
	generations -= key
	poll_next -= key
	talking -= key

/// A client that may use voice: it joined with a voice key and has a stable BYOND key
/// (guest keys change every connect).
/datum/voice_chat/proc/eligible(client/C)
	return C && C.voice_key && clients_by_key[C.voice_key] == C && !is_guest_key(C.key)

/// The Discord user ID a voice client is heard as, or null until the bot has answered.
/datum/voice_chat/proc/voice_id(client/C)
	if(!eligible(C))
		return null
	var/id = ids[C.ckey]
	return voice_discord_id(id) ? id : null

/// The Discord user ID a body is heard as: its player's, when that player uses voice.
/datum/voice_chat/proc/speaker_id(mob/M)
	return M?.client ? voice_id(M.client) : null

/// The talk key, from the keybinding below.
/datum/voice_chat/proc/set_talking(client/C, held)
	if(!C?.voice_key || clients_by_key[C.voice_key] != C)
		return
	if(held)
		talking[C.voice_key] = TRUE
	else
		talking -= C.voice_key

/// Reads the bot's roster answer: {"ids": {ckey: Discord user ID}}. Anything malformed
/// leaves the known IDs alone. Returns TRUE when the body was valid.
/datum/voice_chat/proc/take_ids(body)
	if(!istext(body) || length(body) > 262144)
		return FALSE
	var/list/answer
	try
		answer = json_decode(body)
	catch
		return FALSE
	if(!islist(answer) || !islist(answer["ids"]))
		return FALSE
	var/list/fresh = list()
	var/list/given = answer["ids"]
	for(var/ckey_value in given)
		var/id = given[ckey_value]
		if(istext(ckey_value) && ckey(ckey_value) == ckey_value && voice_discord_id(id))
			fresh[ckey_value] = id
	ids = fresh
	answers.Cut()
	return TRUE

/// Grows whenever a client's body changes or dies, so the launcher drops volumes that
/// belonged to the old body at once.
/datum/voice_chat/proc/generation(client/C)
	var/list/entry = generations[C.voice_key]
	var/mob/M = C.mob
	var/alive = voice_can_hear(M)
	if(!entry)
		entry = list("gen" = 1, "mob" = M, "alive" = alive)
		generations[C.voice_key] = entry
	else if(entry["mob"] != M || entry["alive"] != alive)
		entry["gen"] = entry["gen"] + 1
		entry["mob"] = M
		entry["alive"] = alive
	return entry["gen"]

/// Discord ID -> volume for every voice player this body can see on its own storey.
/// Dead, observing and lobby players hear nobody.
/datum/voice_chat/proc/audible(mob/listener)
	. = list()
	if(!voice_can_hear(listener) || !isturf(listener.loc))
		return
	for(var/mob/living/carbon/human/H in hearers(VOICE_RANGE, listener))
		if(H == listener || !voice_can_speak(H) || !same_storey(listener, H))
			continue
		var/id = speaker_id(H)
		if(!id)
			continue
		var/volume = voice_volume_at(get_dist(listener, H))
		if(volume > .[id])
			.[id] = volume

/// The answer for one voice key, as JSON text. Unknown keys get an answer that says the
/// launcher is not attached.
/datum/voice_chat/proc/state(key)
	var/client/C = clients_by_key[key]
	var/id = voice_id(C)
	if(!id)
		var/list/waiting = list("v" = 1, "gen" = 0, "ready" = eligible(C) ? 0 : -1)
		if(eligible(C) && voice_token_url())
			waiting["token_url"] = voice_token_url()
		return json_encode(waiting)
	// Who is in sight is the costly part; reuse it briefly. Key state never waits.
	var/list/cached = answers[key]
	if(!cached || world.time < cached["at"] || world.time >= cached["at"] + VOICE_STATE_CACHE)
		cached = list("at" = world.time, "gen" = generation(C), "hear" = audible(C.mob))
		answers[key] = cached
	var/speak = voice_can_speak(C.mob)
	var/list/answer = list("v" = 1, "gen" = cached["gen"], "me" = id, "hear" = cached["hear"], "speak" = speak ? 1 : 0)
	answer["talk"] = speak && talking[key] ? 1 : 0
	var/token_url = voice_token_url()
	if(token_url)
		answer["token_url"] = token_url
	return json_encode(answer)

/// Answers a voice state poll. A launcher asks about ten times a second so push-to-talk
/// follows the key closely; faster polls for one voice key get nothing back.
/datum/voice_chat/proc/handle_topic(list/input)
	var/poll_id = input["civ13_voice_state"]
	var/static/regex/hex40 = regex(@"^[0-9a-f]{40}$")
	if(!istext(poll_id) || !hex40.Find(poll_id))
		return ""
	var/key = poll_ids[poll_id]
	if(!key)
		return "{\"v\":1,\"gen\":0,\"ready\":-1}"
	var/next = poll_next[key]
	if(isnum(next) && world.time < next && world.time >= next - VOICE_POLL_INTERVAL)
		return ""
	poll_next[key] = world.time + VOICE_POLL_INTERVAL
	return state(key)

/// One entry per eligible voice player in this world: ckey and the launcher's voice key
/// (so the bot can hand that launcher its token).
/datum/voice_chat/proc/roster()
	var/list/members = list()
	for(var/key in clients_by_key)
		var/client/C = clients_by_key[key]
		if(!eligible(C))
			continue
		members += list(list("ckey" = C.ckey, "key" = key, "team" = ""))
	return members

/// The roster body: the bot keys its call by this world's name.
/datum/voice_chat/proc/roster_body()
	return json_encode(list("v" = 1, "world" = voice_world_name(), "members" = roster()))

/// Send changes at the next roster tick and refresh stable rosters before the bot's
/// lease expires. A failed request clears last_roster for a retry.
/datum/voice_chat/proc/roster_due(body, now)
	return body != last_roster || now < last_roster_at || now >= last_roster_at + VOICE_ROSTER_KEEPALIVE

/// Counts from the first acknowledged empty roster; done once a later one, sent after the
/// linger, was acknowledged too.
/datum/voice_chat/proc/empty_delivery_done(sent_at, received_at)
	if(isnull(empty_ack_at) || sent_at < empty_ack_at || received_at < sent_at)
		empty_ack_at = received_at
		return FALSE
	return sent_at >= empty_ack_at + VOICE_EMPTY_LINGER

/// Handles the roster reply. Returns TRUE when an empty roster was delivered and voice can stop.
/datum/voice_chat/proc/accept_roster_reply(datum/http_response/response, now)
	if(!response || response.errored || response.status_code != 200 || !take_ids(response.body))
		last_roster = null // retry on the next tick
		return FALSE
	return sent_empty && !length(clients_by_key) && empty_delivery_done(last_roster_at, now)

/// Drops stale voice clients and sends the roster when it is due; one request at a time.
/datum/voice_chat/proc/roster_tick()
	for(var/key in clients_by_key.Copy())
		var/client/C = clients_by_key[key]
		if(!C || C.voice_key != key)
			forget(key)
	if(roster_request)
		if(!roster_request.is_complete())
			return
		var/datum/http_response/response = roster_request.into_response()
		roster_request = null
		if(accept_roster_reply(response, world.time) && roster_timer)
			deltimer(roster_timer)
			roster_timer = null
			empty_ack_at = null
			return
	if(!webhook_enabled())
		return
	var/url = voice_roster_endpoint(CONFIG_GET(string/webhook_address))
	if(!url)
		return
	var/body = roster_body()
	if(!roster_due(body, world.time))
		return
	var/datum/http_request/request = new
	request.prepare(RUSTG_HTTP_METHOD_POST, url, body, list("Content-Type" = "application/json", "X-Webhook-Key" = CONFIG_GET(string/webhook_key)))
	request.begin_async()
	roster_request = request
	last_roster = body
	last_roster_at = world.time
	sent_empty = !length(clients_by_key)

/// The launcher's poll; never logged, since it comes about ten times a second.
/datum/world_topic/civ13_voice_state
	keyword = "civ13_voice_state"
	log = FALSE

/datum/world_topic/civ13_voice_state/Run(list/input)
	return GLOB.voice_chat.handle_topic(input)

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
	GLOB.voice_chat.set_talking(user, TRUE)
	return TRUE

/datum/keybinding/client/communication/voice_talk/up(client/user)
	GLOB.voice_chat.set_talking(user, FALSE)
	return TRUE

#undef VOICE_KEY_MIN_LENGTH
#undef VOICE_KEY_MAX_LENGTH
#undef VOICE_RANGE
#undef VOICE_STATE_CACHE
#undef VOICE_POLL_INTERVAL
#undef VOICE_ROSTER_INTERVAL
#undef VOICE_ROSTER_KEEPALIVE
#undef VOICE_EMPTY_LINGER
