// What this world is in Fortress Mode. The host service writes FORTRESS_ROLE into
// cfg/config.txt:
//   round  (default) today's single round: lobby countdown, then everyone embarks.
//   lobby  the setup room. The countdown never ends; players form parties, look at
//          the fortress board and embark, and the host starts a fortress slot for
//          each fortress (fortress_store.dm, fortress_lobby.dm).
//   fort   a fortress slot. cfg/fortress.json names the site, the roster and whether
//          the fortress is public; only those players get in (fortress_gate.dm).

/datum/config_entry/string/fortress_role
	config_entry_value = "round"
	protection = CONFIG_ENTRY_LOCKED

/datum/config_entry/string/fortress_role/ValidateAndSet(str_val)
	str_val = lowertext(trim(str_val))
	if(!(str_val in list("round", "lobby", "fort")))
		return FALSE
	return ..(str_val)

/// Where players are sent to reach a fortress slot or the lobby; the world's own
/// public address when blank.
/datum/config_entry/string/fortress_public_address
	protection = CONFIG_ENTRY_LOCKED

/// Default for the lobby's running-fortress limit until the host changes it in game.
/datum/config_entry/number/max_running_fortresses
	config_entry_value = 1
	integer = TRUE
	min_val = 0
	max_val = 64

/// Default for whether owners may make a fortress private (whitelist only).
/datum/config_entry/flag/allow_private_fortresses

/// How many fortresses one player may lead at once (founded, reclaimed or handed over);
/// a fallen fortress nobody has reclaimed doesn't count.
/datum/config_entry/number/fortresses_per_owner
	config_entry_value = 1
	integer = TRUE
	min_val = 1
	max_val = 20

/proc/fortress_role()
	return CONFIG_GET(string/fortress_role) || "round"

/proc/fortress_lobby()
	return fortress_role() == "lobby"

/proc/fortress_slot_world()
	return fortress_role() == "fort"

/// byond:// link to a port on this host, for sending players between lobby and slots.
/proc/fortress_server_link(port)
	var/address = CONFIG_GET(string/fortress_public_address)
	if(!address)
		address = world.internet_address || world.address || "127.0.0.1"
	return "byond://[address]:[port]"
