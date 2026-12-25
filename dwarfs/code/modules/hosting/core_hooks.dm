// Pocket Stronghold 13's hooks and global registration for the shared core (core/, valzargaming/civ13-core).
// Registered at global initialization so core singletons queried before /world/New() receive PS13's subtypes.
// The five moving-limb hook overrides remain in dwarfs/code/modules/limbs/limb_bodies.dm.

#define CORE_HOOK_HTTP_TIMEOUT (10 SECONDS)
#define CORE_HOOK_HTTP_MAX_ABANDONED 16

GLOBAL_VAR_INIT(ps13_core_hooks_set, ps13_core_hooks_choose())

/proc/ps13_core_hooks_choose()
	core_hook_type = /datum/core_hooks/ps13
	discord_bridge_type = /datum/discord_bridge/ps13
	discord_voice_type = /datum/discord_voice/ps13
	host_countdown_type = /datum/host_countdown/ps13
	agent_api_type = /datum/agent_api/ps13
	return TRUE

/// Configures the core Discord services from the loaded server config and approved-links list.
/proc/ps13_configure_discord_services()
	var/address = config ? CONFIG_GET(string/webhook_address) : null
	var/key = config ? CONFIG_GET(string/webhook_key) : null
	var/token_url = config ? CONFIG_GET(string/voice_token_url) : null
	discord_bridge().configure(address, key)
	discord_link().configure(address, key)
	discord_voice().configure(address, key, token_url)
	bot_bridge_ensure_handlers()
	discord_link_load_approved()
	ps13_configure_agent_api()

/datum/core_hooks/ps13
	/// Timed-out async rust_g requests still draining, bounded so a dead bot cannot leak unbounded handles.
	var/tmp/list/abandoned_http = null
	var/tmp/abandoned_http_capped = FALSE

/datum/core_hooks/ps13/world_id()
	return "[config ? fortress_role() : "round"]-[world.port]"

/datum/core_hooks/ps13/log_core(message)
	log_world("[message]")

/datum/core_hooks/ps13/tell(target, message)
	to_chat(target, message)

/datum/core_hooks/ps13/caught_error(exception/E, where)
	if(istype(E))
		world.Error(E)
	else
		log_core("[where] failed: [E]")

/datum/core_hooks/ps13/alert_staff(message)
	log_core(message)
	message_admins(html_encode("[message]"))

/datum/core_hooks/ps13/save_in_progress()
	return SSworld_save?.saving ? TRUE : FALSE

/datum/core_hooks/ps13/proc/prune_abandoned_http()
	if(!length(abandoned_http))
		abandoned_http_capped = FALSE
		return
	for(var/datum/http_request/req as anything in abandoned_http.Copy())
		if(!req || req.is_complete())
			abandoned_http -= req
	UNSETEMPTY(abandoned_http)
	if(length(abandoned_http) < CORE_HOOK_HTTP_MAX_ABANDONED)
		abandoned_http_capped = FALSE

/datum/core_hooks/ps13/http_get(url, list/headers)
	return http_request(RUSTG_HTTP_METHOD_GET, url, "", headers)

/datum/core_hooks/ps13/http_post(url, body, list/headers)
	return http_request(RUSTG_HTTP_METHOD_POST, url, body, headers)

/datum/core_hooks/ps13/http_request(method, url, body = "", list/headers = null)
	if(!istext(method) || !istext(url) || !length(url))
		return null
	var/http_method = lowertext(method)
	if(!(http_method in list(
		RUSTG_HTTP_METHOD_GET,
		RUSTG_HTTP_METHOD_POST,
		RUSTG_HTTP_METHOD_PUT,
		RUSTG_HTTP_METHOD_DELETE,
		RUSTG_HTTP_METHOD_PATCH,
		RUSTG_HTTP_METHOD_HEAD,
	)))
		return null
	prune_abandoned_http()
	if(length(abandoned_http) >= CORE_HOOK_HTTP_MAX_ABANDONED)
		if(!abandoned_http_capped)
			abandoned_http_capped = TRUE
			log_core("Core HTTP: [length(abandoned_http)] timed-out requests are still pending; dropping new requests until they finish.")
		return null
	var/datum/http_request/request = new
	request.prepare(http_method, url, istext(body) ? body : "", headers)
	request.begin_async()
	if(!request.in_progress)
		return null
	var/give_up = world.time + CORE_HOOK_HTTP_TIMEOUT
	while(!request.is_complete())
		if(world.time >= give_up)
			LAZYADD(abandoned_http, request)
			return null
		sleep(1)
	var/datum/http_response/response = request.into_response()
	if(!response || response.errored || !isnum(response.status_code) || response.status_code < 200 || response.status_code >= 300)
		return null
	return response.body

#undef CORE_HOOK_HTTP_TIMEOUT
#undef CORE_HOOK_HTTP_MAX_ABANDONED
