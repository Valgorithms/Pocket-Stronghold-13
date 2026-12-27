// serverdata.txt: the status record the Discord bot (Civilizationbot) reads, in the
// same order as Civ13's (code/world.dm get_packaged_server_status_data), so the bot
// shows a Fortress Mode lobby and its fortress slots the way it shows Civ13 worlds.
//
// Backed by core/core/modules/host/serverdata.dm (/datum/serverdata_writer).
// Written every 10 seconds, and on every host lifecycle request: an empty lobby sleeps
// (world.sleep_offline) but the host service asks it for its fortresses every pass, so
// its record keeps moving while it is up.

SUBSYSTEM_DEF(serverdata)
	name = "Server Data"
	wait = 10 SECONDS
	flags = SS_NO_INIT | SS_BACKGROUND | SS_KEEP_TIMING
	runlevels = RUNLEVEL_LOBBY | RUNLEVEL_SETUP | RUNLEVEL_GAME | RUNLEVEL_POSTGAME

/datum/controller/subsystem/serverdata/fire(resumed)
	write_serverdata()

/datum/serverdata_writer/ps13

/// What the bot shows as the map: the lobby, the fortress, or the round's map.
/datum/serverdata_writer/ps13/server_title()
	if(fortress_lobby())
		return "Fortress lobby"
	if(fortress_slot_world())
		return embark_site().fortress_name || "Fortress"
	return SSmapping.config?.map_name || "Pocket Stronghold"

/datum/serverdata_writer/ps13/gamemode()
	return "Fortress Mode"

/datum/serverdata_writer/ps13/epoch()
	return "Fortress Mode"

/datum/serverdata_writer/ps13/season()
	var/role = fortress_role()
	return (role == "fort" && SSticker.HasRoundStarted()) ? GLOB.fortress.date_text() : "-"

/datum/serverdata_writer/ps13/elapsed_ds()
	return SSticker.HasRoundStarted() ? max(world.time - SSticker.round_start_time, 0) : 0

/datum/serverdata_writer/ps13/ckey_list()
	var/list/ckeys = list()
	for(var/client/C as anything in GLOB.clients)
		if(C.ckey)
			ckeys |= C.ckey
	for(var/key in ps13_discord_player_keys())
		ckeys |= key
	return ckeys

/datum/serverdata_writer/ps13/extra_fields(list/fields)
	var/role = fortress_role()
	fields += "game=ps13"
	fields += "fortress_role=[role]"
	if(fortress_lobby())
		var/datum/fortress_store/store = GLOB.fortress_store
		fields += "fortresses_running=[store ? store.running_count() : 0]"
		fields += "fortresses_queued=[store ? length(store.queue()) : 0]"

/// The record, without a trailing newline.
/proc/serverdata_text()
	return serverdata_writer().build()

/// Rewrites serverdata.txt. A slot or lobby that can't write it keeps running.
/proc/write_serverdata()
	return serverdata_writer().write()
