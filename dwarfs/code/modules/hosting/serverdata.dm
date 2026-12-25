// serverdata.txt: the status record the Discord bot (Civilizationbot) reads, in the
// same order as Civ13's (code/world.dm get_packaged_server_status_data), so the bot
// shows a Fortress Mode lobby and its fortress slots the way it shows Civ13 worlds.
//
// The bot reads the file passively: a world is up while the realtime field keeps
// moving. Fields, separated by ";":
//   <b>Server Status</b>: Online, <b>Address</b>, <b>Map</b> (the lobby, the fortress's
//   name or the round's map), <b>Gamemode</b>, <b>Players</b>, realtime, world.address,
//   round_timer (hh:mm since the round began), map, epoch, season (a fortress's date),
//   ckey_list (ckeys joined with &), allow_vote_restart, then the Pocket Stronghold
//   fields: game=ps13, fortress_role, and in the lobby fortresses_running and
//   fortresses_queued.
//
// Written every 10 seconds, and on every host lifecycle request: an empty lobby sleeps
// (world.sleep_offline) but the host service asks it for its fortresses every pass, so
// its record keeps moving while it is up.

#define SERVERDATA_FILE "serverdata.txt"

SUBSYSTEM_DEF(serverdata)
	name = "Server Data"
	wait = 10 SECONDS
	flags = SS_NO_INIT | SS_BACKGROUND | SS_KEEP_TIMING
	runlevels = RUNLEVEL_LOBBY | RUNLEVEL_SETUP | RUNLEVEL_GAME | RUNLEVEL_POSTGAME

/datum/controller/subsystem/serverdata/fire(resumed)
	write_serverdata()

/// What the bot shows as the map: the lobby, the fortress, or the round's map.
/proc/serverdata_title()
	if(fortress_lobby())
		return "Fortress lobby"
	if(fortress_slot_world())
		return embark_site().fortress_name || "Fortress"
	return SSmapping.config?.map_name || "Pocket Stronghold"

/// "hh:mm" since the round began, or "00:00" before it has.
/proc/serverdata_round_timer()
	if(!SSticker.HasRoundStarted())
		return "00:00"
	var/minutes = round(max(world.time - SSticker.round_start_time, 0) / (1 MINUTES))
	var/hours = round(minutes / 60)
	minutes -= hours * 60
	return "[hours < 10 ? "0" : ""][hours]:[minutes < 10 ? "0" : ""][minutes]"

/// The record, without a trailing newline.
/proc/serverdata_text()
	var/list/ckeys = list()
	for(var/client/C as anything in GLOB.clients)
		if(C.ckey)
			ckeys += C.ckey
	var/title = serverdata_title()
	// Fields can't hold ";" (the separator) or a newline.
	title = replacetext(replacetext(title, ";", ","), "\n", " ")
	var/role = fortress_role()
	// A fortress shows its calendar date; the lobby and a round have none.
	var/season = (role == "fort" && SSticker.HasRoundStarted()) ? GLOB.fortress.date_text() : "-"
	var/list/fields = list(
		"<b>Server Status</b>: Online",
		"<b>Address</b>: byond://[world.internet_address]:[world.port]",
		"<b>Map</b>: [title]",
		"<b>Gamemode</b>: Fortress Mode",
		"<b>Players</b>: [length(ckeys)]",
		"realtime=[num2text(world.realtime, 20)]",
		"world.address=[world.address]",
		"round_timer=[serverdata_round_timer()]",
		"map=[title]",
		"epoch=Fortress Mode",
		"season=[season]",
		"ckey_list=[jointext(ckeys, "&")]",
		"allow_vote_restart=0",
		"game=ps13",
		"fortress_role=[role]")
	if(fortress_lobby())
		var/datum/fortress_store/store = GLOB.fortress_store
		fields += "fortresses_running=[store ? store.running_count() : 0]"
		fields += "fortresses_queued=[store ? length(store.queue()) : 0]"
	return jointext(fields, ";") + ";"

/// Rewrites serverdata.txt. A slot or lobby that can't write it keeps running.
/proc/write_serverdata()
	rustg_file_write(serverdata_text(), SERVERDATA_FILE)

#undef SERVERDATA_FILE
