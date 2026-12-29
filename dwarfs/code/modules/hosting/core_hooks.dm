// Pocket Stronghold 13's hooks and global registration for the shared core (core/, valzargaming/civ13-core).
// Registered at global initialization so core singletons queried before /world/New() receive PS13's subtypes.
// The five moving-limb hook overrides remain in dwarfs/code/modules/limbs/limb_bodies.dm.

GLOBAL_VAR_INIT(ps13_core_hooks_set, ps13_core_hooks_choose())

/proc/ps13_core_hooks_choose()
	core_hook_type = /datum/core_hooks/ps13
	discord_bridge_type = /datum/discord_bridge/ps13
	discord_ban_store_type = /datum/discord_ban_store/ps13
	discord_voice_type = /datum/discord_voice/ps13
	host_countdown_type = /datum/host_countdown/ps13
	host_lifecycle_type = /datum/host_lifecycle/ps13
	region_directory_type = /datum/region_directory/ps13
	serverdata_writer_type = /datum/serverdata_writer/ps13
	agent_api_type = /datum/agent_api/ps13
	discord_activity_type = /datum/discord_activity/ps13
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

/datum/core_hooks/ps13/http_get(url, list/headers)
	return http_request(RUSTG_HTTP_METHOD_GET, url, "", headers)

/datum/core_hooks/ps13/http_post(url, body, list/headers)
	return http_request(RUSTG_HTTP_METHOD_POST, url, body, headers)

/datum/core_hooks/ps13/http_request(method, url, body = "", list/headers = null)
	return core_http_client().request(method, url, body, headers)

/datum/core_hooks/ps13/limb_tracks_watched()
	return ps13_discord_limbs_watched()

// ---- Volumetric rolling mist / fog (core/modules/env_sim/fog_view.dm) ----

/datum/core_hooks/ps13/fog_view_icon()
	return 'core/core/icons/weather_fog.dmi'

/datum/core_hooks/ps13/fog_view_plane()
	return FULLSCREEN_PLANE

/datum/core_hooks/ps13/fog_view_density_at(mob/M)
	if(!isliving(M))
		return 0
	var/turf/T = get_turf(M)
	if(!T)
		return 0
	var/area/A = get_area(T)
	if(!A)
		return 0
	if(SSweather)
		var/datum/weather/W = SSweather.get_weather(T.z, A)
		if(W && (W.stage == MAIN_STAGE || W.stage == STARTUP_STAGE))
			return W.stage == MAIN_STAGE ? 0.85 : 0.45
	return 0

/datum/core_hooks/ps13/fog_view_tint(mob/M)
	return "#6c748c"

/datum/core_hooks/ps13/fog_view_light_beam(mob/M)
	if(!isliving(M) || !M.light_range)
		return null
	return list(
		"dir" = M.dir,
		"power" = clamp(M.light_range / 5, 0.5, 1.3),
		"range" = clamp(M.light_range + 1, 3, 10),
		"color" = M.light_color || "#ffdfb4",
		"directional" = FALSE,
	)
