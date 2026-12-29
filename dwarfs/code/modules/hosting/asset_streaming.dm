// Shared-core asset streaming adapter for Pocket Stronghold 13.
//
// Wires core/core/modules/assets/ into /datum/core_hooks/ps13, config entries,
// fortress/adventure ruleset state, area and storey depth transitions, and client lifecycle.
// Compiled .dmi and .ogg/.wav literals stay compiled; never replace them with fcopy_rsc().

SUBSYSTEM_DEF(asset_prefetch)
	name = "Asset Prefetch"
	wait = 0.5 SECONDS
	priority = FIRE_PRIORITY_ASSETS
	flags = SS_NO_INIT | SS_BACKGROUND

/datum/controller/subsystem/asset_prefetch/fire(resumed = FALSE)
	if(!asset_streamer_instance || !length(asset_streamer_instance.queued_clients))
		return
	asset_streamer_instance.process_queue()

// ---- Core hooks ----

/datum/core_hooks/ps13/asset_cdn_base_url()
	if(!config)
		return null
	var/url = CONFIG_GET(string/asset_cdn_base_url)
	if(!istext(url) || !length(url))
		url = CONFIG_GET(string/asset_stream_cdn_url)
	if(!istext(url) || !length(url))
		return null
	if(lowertext(url) == "off")
		return ""
	return url

/datum/core_hooks/ps13/asset_manifest_path()
	if(!config)
		return null
	var/path = CONFIG_GET(string/asset_manifest_path)
	if(!istext(path) || !length(path))
		path = CONFIG_GET(string/asset_stream_manifest)
	return (istext(path) && length(path)) ? path : null

/datum/core_hooks/ps13/asset_preload_policy()
	if(config)
		var/configured = CONFIG_GET(number/asset_preload_policy)
		if(!isnum(configured) || configured < ASSET_PRELOAD_NONE || configured > ASSET_PRELOAD_ALL)
			configured = CONFIG_GET(number/asset_stream_preload_policy)
		if(isnum(configured) && configured >= ASSET_PRELOAD_NONE && configured <= ASSET_PRELOAD_ALL)
			return configured
	return asset_preload_policy_normalize(PRELOAD_RSC)

/datum/core_hooks/ps13/asset_ui_mode(client/C, group_id)
	if(config)
		var/mode = CONFIG_GET(string/asset_ui_mode)
		if(!istext(mode) || !length(mode))
			mode = CONFIG_GET(string/asset_stream_ui_mode)
		if(istext(mode) && length(mode))
			return mode
	return ASSET_UI_MODE_AUTO

/datum/core_hooks/ps13/asset_client_context(client/C)
	var/list/ctx = list()
	ctx[ASSET_CTX_REGION] = config ? fortress_role() : "round"
	if(GLOB.adventure)
		ctx[ASSET_CTX_RULESET] = "adventure"
	else if(fortress_lobby())
		ctx[ASSET_CTX_RULESET] = "lobby"
	else
		ctx[ASSET_CTX_RULESET] = "fortress"
	if(istype(C) && C.mob)
		var/zone_id = ps13_asset_zone_for_mob(C.mob)
		if(zone_id)
			ctx[ASSET_CTX_ZONE] = zone_id
	return ctx

/datum/core_hooks/ps13/asset_pack_ids_for_context(client/C, list/context)
	return asset_manifest().match_packs(context)

/datum/core_hooks/ps13/asset_files_for_pack(pack_id)
	switch(pack_id)
		if("starter")
			return list(
				'dwarfs/icons/turf/floors.dmi',
				'dwarfs/icons/turf/walls_stone.dmi',
				'dwarfs/icons/turf/walls_wooden.dmi',
				'dwarfs/icons/effects/fortress.dmi',
				'dwarfs/icons/items/storage.dmi',
				'dwarfs/icons/structures/sign.dmi',
				'icons/hud/screen_dwarf.dmi',
				'dwarfs/sounds/tools/anvil/anvil_hit.ogg',
				'dwarfs/sounds/tools/hammer/hammer_hit.ogg',
			)
		if("surface")
			return list(
				'dwarfs/icons/turf/grass.dmi',
				'dwarfs/icons/turf/water.dmi',
				'dwarfs/icons/mob/animals.dmi',
				'dwarfs/sounds/tools/axe/axe_chop.ogg',
				'dwarfs/sounds/tools/hoe/hoe_dig.ogg',
			)
		if("caverns")
			return list(
				'dwarfs/icons/turf/walls_cavern.dmi',
				'dwarfs/icons/effects/rockfall.dmi',
				'dwarfs/icons/mob/hostile.dmi',
				'dwarfs/sounds/effects/collapse.ogg',
				'dwarfs/sounds/structures/web_hit.ogg',
			)
		if("deep_caverns")
			return list(
				'dwarfs/icons/turf/lava.dmi',
				'dwarfs/icons/mob/megabeasts.dmi',
				'dwarfs/icons/effects/magiceffects.dmi',
				'dwarfs/sounds/mobs/troll/troll_death.ogg',
				'dwarfs/sounds/effects/ignite.ogg',
			)
		if("adventure")
			return list(
				'dwarfs/icons/turf/grass.dmi',
				'dwarfs/icons/mob/hostile.dmi',
				'dwarfs/icons/ui/minigame/bg.dmi',
				'dwarfs/sounds/weapons/shield/shield_parry.ogg',
				'dwarfs/sounds/tools/bow/shot.wav',
			)
	return null

// ---- PS13 helpers ----

/// TRUE when opt-in shared-core asset streaming is configured or a manifest is loaded.
/proc/ps13_asset_streaming_active()
	if(asset_manifest_instance?.loaded)
		return TRUE
	if(!config)
		return FALSE
	var/manifest_path = core_hooks().asset_manifest_path()
	if(istext(manifest_path) && length(manifest_path))
		return TRUE
	var/cdn_url = core_hooks().asset_cdn_base_url()
	if(istext(cdn_url) && length(cdn_url))
		return TRUE
	var/policy = CONFIG_GET(number/asset_preload_policy)
	if(!isnum(policy) || policy < ASSET_PRELOAD_NONE || policy > ASSET_PRELOAD_ALL)
		policy = CONFIG_GET(number/asset_stream_preload_policy)
	if(isnum(policy) && policy >= ASSET_PRELOAD_NONE && policy <= ASSET_PRELOAD_ALL)
		return TRUE
	return FALSE

/// Maps a PS13 area and storey depth to a coarse asset-streaming zone id.
/proc/ps13_asset_zone_for_area_and_storey(area/A, storey = 0)
	var/depth = isnum(storey) ? storey : 0
	if(depth <= -3)
		return "deep_caverns"
	if(depth < 0)
		return "caverns"
	if(!A)
		return "fortress"
	var/path_text = ispath(A) ? "[A]" : "[A.type]"
	if(findtext(path_text, "/area/fortress/den"))
		return "caverns"
	if(findtext(path_text, "/area/cavesgen"))
		return "caverns"
	if(findtext(path_text, "/area/surface") || findtext(path_text, "/area/fortress/surface"))
		return "surface"
	return "fortress"

/// Resolves the streaming zone id for mob M using its current area and storey.
/proc/ps13_asset_zone_for_mob(mob/M)
	if(!istype(M))
		return null
	return ps13_asset_zone_for_area_and_storey(get_area(M), storey_of(M))

/// Reloads the configured asset manifest on config load when ASSET_MANIFEST_PATH is set.
/proc/ps13_asset_reload_manifest()
	if(!config)
		return FALSE
	var/path = core_hooks().asset_manifest_path()
	if(!istext(path) || !length(path))
		return FALSE
	var/datum/asset_manifest/M = asset_manifest()
	M.reset()
	return M.load_file(path)

/// Synchronizes client.preload_rsc and predictive prefetches for C when streaming is active.
/proc/ps13_asset_sync_client(client/C, list/extra_context = null)
	if(!istype(C) || !ps13_asset_streaming_active())
		return null
	return asset_streamer().sync_client(C, extra_context)

/// Notifies the asset streamer when a player-controlled mob changes area or storey depth.
/proc/ps13_asset_on_zone_transition(mob/M, area/A = null, storey = null)
	if(!istype(M) || !M.client || !ps13_asset_streaming_active())
		return null
	var/area/target_area = A || get_area(M)
	var/target_storey = isnum(storey) ? storey : storey_of(M)
	var/zone_id = ps13_asset_zone_for_area_and_storey(target_area, target_storey)
	if(!zone_id)
		return null
	var/datum/asset_client_state/S = asset_streamer().state_for(M.client, FALSE)
	if(S && islist(S.context) && S.context[ASSET_CTX_ZONE] == zone_id)
		return null
	return asset_streamer().on_zone_change(M.client, zone_id)

/// Cleans up per-client streaming and UI browse_rsc state on disconnect.
/proc/ps13_asset_on_disconnect(client/C)
	if(!C)
		return
	if(asset_streamer_instance)
		asset_streamer_instance.clear_client(C)
	else if(asset_ui_instance)
		asset_ui_instance.clear_client(C)

/// Returns operator telemetry for asset streaming and UI offload without eagerly allocating singletons.
/proc/ps13_asset_telemetry()
	var/list/stream_stats = asset_streamer_instance ? asset_streamer_instance.stats() : list(
		"clients" = 0,
		"queued_clients" = 0,
		"pending" = 0,
		"total_sent" = 0,
		"total_dedup_skipped" = 0,
		"total_dropped" = 0,
		"total_preload_switches" = 0,
	)
	var/list/ui_stats = list(
		"browse_sent_count" = asset_ui_instance ? asset_ui_instance.browse_sent_count : 0,
		"browse_dedup_count" = asset_ui_instance ? asset_ui_instance.browse_dedup_count : 0,
		"webroot_resolved_count" = asset_ui_instance ? asset_ui_instance.webroot_resolved_count : 0,
		"default_mode" = asset_ui_instance ? asset_ui_instance.default_mode : ASSET_UI_MODE_AUTO,
	)
	return list(
		"active" = ps13_asset_streaming_active(),
		"manifest_loaded" = asset_manifest_instance ? (asset_manifest_instance.loaded ? TRUE : FALSE) : FALSE,
		"streamer" = stream_stats,
		"ui" = ui_stats,
	)
