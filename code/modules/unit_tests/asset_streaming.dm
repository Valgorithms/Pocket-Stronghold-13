// Unit tests for Pocket Stronghold 13 shared-core asset streaming integration.

/datum/unit_test/asset_streaming

/datum/unit_test/asset_streaming/Run()
	TEST_ASSERT_EQUAL(ps13_asset_zone_for_area_and_storey(/area/surface, 0), "surface", "surface area at storey 0 maps to surface")
	TEST_ASSERT_EQUAL(ps13_asset_zone_for_area_and_storey(/area/fortress/surface, 0), "surface", "fortress surface area maps to surface")
	TEST_ASSERT_EQUAL(ps13_asset_zone_for_area_and_storey(/area/cavesgen, 0), "caverns", "cavesgen area maps to caverns")
	TEST_ASSERT_EQUAL(ps13_asset_zone_for_area_and_storey(/area/fortress, -1), "caverns", "shallow underground storey maps to caverns")
	TEST_ASSERT_EQUAL(ps13_asset_zone_for_area_and_storey(/area/fortress, -3), "deep_caverns", "deep underground storey maps to deep_caverns")
	TEST_ASSERT_EQUAL(ps13_asset_zone_for_area_and_storey(/area/fortress, 0), "fortress", "fortress area at storey 0 maps to fortress")

	var/datum/asset_manifest/AM = asset_manifest()
	AM.reset()
	var/sample_manifest = json_encode(list(
		"schema" = ASSET_MANIFEST_SCHEMA,
		"base_url" = "https://cdn.example.invalid/ps13",
		"starter_pack" = "starter",
		"packs" = list(
			"starter" = list(
				"file" = "packs/starter_11223344.zip",
				"priority" = 100,
				"keep_time" = -1,
			),
			"surface" = list(
				"file" = "packs/surface_55667788.zip",
				"priority" = 80,
				"keep_time" = 600,
				"selectors" = list("zones" = list("surface", "fortress")),
			),
			"deep_caverns" = list(
				"file" = "packs/deep_caverns_99aabbcc.zip",
				"priority" = 85,
				"keep_time" = 600,
				"selectors" = list("zones" = list("deep_caverns")),
			),
		),
		"ui_groups" = list(
			"tgui" = list(
				"version" = "deadbeef",
				"files" = list("tgui.html" = "ui/tgui/tgui.deadbeef.html"),
			),
		),
	))
	TEST_ASSERT(AM.load_json(sample_manifest), "asset_manifest loads valid PS13 manifest")
	TEST_ASSERT_EQUAL(AM.starter_pack_url(), "https://cdn.example.invalid/ps13/packs/starter_11223344.zip", "starter_pack_url resolves content-hashed zip")
	TEST_ASSERT(!AM.load_json("{\"schema\":1,\"packs\":{\"bad\":{\"file\":\"../escape.zip\"}}}"), "asset_manifest rejects path traversal atomically")
	TEST_ASSERT(AM.loaded, "failed reload preserves previous valid manifest")

	var/datum/ps13_ut_asset_client/MC = new
	var/datum/ps13_ut_asset_ui/UI = new
	UI.register_files("tgui", list("tgui.html" = 'tgui/public/tgui.html'), "deadbeef")
	TEST_ASSERT_EQUAL(UI.delivery_mode(MC, "tgui"), ASSET_UI_MODE_WEBROOT, "asset_ui selects webroot when manifest CDN is active")
	TEST_ASSERT_EQUAL(UI.url_for(MC, "tgui", "tgui.html"), "https://cdn.example.invalid/ps13/ui/tgui/tgui.deadbeef.html", "asset_ui resolves webroot URL")
	TEST_ASSERT_EQUAL(UI.ensure_group(MC, "tgui"), 0, "webroot mode emits 0 browse_rsc transfers")

	var/datum/ps13_ut_asset_streamer/ST = new
	ST.per_tick_client = 2
	ST.min_interval_ds = 0
	var/list/sync1 = ST.sync_client(MC, list(ASSET_CTX_ZONE = "surface"))
	TEST_ASSERT_EQUAL(sync1["preload_rsc"], "https://cdn.example.invalid/ps13/packs/starter_11223344.zip", "initial sync applies starter pack URL")
	TEST_ASSERT(sync1["queued"] > 0, "initial sync queues starter and surface compiled resource prefetches")
	var/sent1 = ST.process_queue()
	TEST_ASSERT_EQUAL(sent1, 2, "process_queue enforces per_tick_client throttle")
	var/list/sync2 = ST.on_zone_change(MC, "deep_caverns")
	TEST_ASSERT_EQUAL(sync2["preload_rsc"], "https://cdn.example.invalid/ps13/packs/deep_caverns_99aabbcc.zip", "zone change switches preload_rsc to deep_caverns pack URL")
	ST.clear_client(MC)
	TEST_ASSERT(isnull(ST.state_for(MC, FALSE)), "clear_client releases per-client state")

	var/prev_cdn = CONFIG_GET(string/asset_cdn_base_url)
	var/prev_manifest = CONFIG_GET(string/asset_manifest_path)
	CONFIG_SET(string/asset_cdn_base_url, "https://cdn.example.invalid/ps13")
	CONFIG_SET(string/asset_manifest_path, "data/assets/manifest.json")
	TEST_ASSERT_EQUAL(core_hooks().asset_cdn_base_url(), "https://cdn.example.invalid/ps13", "ASSET_CDN_BASE_URL drives core_hooks().asset_cdn_base_url()")
	TEST_ASSERT_EQUAL(core_hooks().asset_manifest_path(), "data/assets/manifest.json", "ASSET_MANIFEST_PATH drives core_hooks().asset_manifest_path()")
	TEST_ASSERT(ps13_asset_streaming_active(), "ps13_asset_streaming_active() detects ASSET_CDN_BASE_URL / ASSET_MANIFEST_PATH")
	CONFIG_SET(string/asset_cdn_base_url, prev_cdn)
	CONFIG_SET(string/asset_manifest_path, prev_manifest)

	AM.reset()
	qdel(ST)
	qdel(UI)
	qdel(MC)

/datum/ps13_ut_asset_client
	var/last_preload_rsc = null
	var/list/loaded_resources = list()
	var/list/browsed = list()

/datum/ps13_ut_asset_ui
	parent_type = /datum/asset_ui_registry

/datum/ps13_ut_asset_ui/send_browse_rsc(C, file_ref, filename)
	var/datum/ps13_ut_asset_client/MC = C
	if(!istype(MC))
		return FALSE
	MC.browsed += filename
	return TRUE

/datum/ps13_ut_asset_streamer
	parent_type = /datum/asset_streamer

/datum/ps13_ut_asset_streamer/apply_preload_rsc(C, value)
	var/datum/ps13_ut_asset_client/MC = C
	if(!istype(MC))
		return FALSE
	MC.last_preload_rsc = value
	return TRUE

/datum/ps13_ut_asset_streamer/send_load_resource(C, file_ref, keep_time = ASSET_PREFETCH_DEFAULT_KEEP)
	var/datum/ps13_ut_asset_client/MC = C
	if(!istype(MC) || !file_ref)
		return FALSE
	MC.loaded_resources += "[file_ref]"
	return TRUE
