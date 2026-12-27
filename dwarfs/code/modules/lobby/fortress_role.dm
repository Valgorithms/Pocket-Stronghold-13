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

/// Public host:port of the parent group's routing relay (e.g. play.valzargaming.com:1717),
/// when lobby and fortress slot ports are not port-forwarded directly.
/datum/config_entry/string/fortress_relay_address
	protection = CONFIG_ENTRY_LOCKED

/// Loopback control host:port of the routing relay (127.0.0.1:<port>).
/datum/config_entry/string/fortress_relay_control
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

/// Baseline total dwarf headcount (players + autonomous AI companions) at round start on FORTRESS_ROLE round servers.
/datum/config_entry/number/round_ai_dwarf_target
	config_entry_value = 6
	integer = TRUE
	min_val = 0
	max_val = 20

/proc/fortress_role()
	return CONFIG_GET(string/fortress_role) || "round"

/proc/fortress_round_world()
	return fortress_role() == "round"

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

/proc/fortress_relay_hex(value)
	if(!istext(value) || length(value) < 32 || length(value) > 128)
		return FALSE
	for(var/i in 1 to length(value))
		var/c = text2ascii(value, i)
		if(!((c >= 48 && c <= 57) || (c >= 97 && c <= 102)))
			return FALSE
	return TRUE

/proc/fortress_relay_ip_private(value)
	if(!istext(value))
		return FALSE
	var/list/parts = splittext(value, ".")
	if(length(parts) != 4)
		return FALSE
	var/a = text2num(parts[1])
	var/b = text2num(parts[2])
	if(!isnum(a) || !isnum(b))
		return FALSE
	return a == 10 || a == 127 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168) || (a == 100 && b >= 64 && b <= 127)

/proc/fortress_relay_route_ip(public, internet)
	if(fortress_relay_ip_private(public) && public != "127.0.0.1" && istext(internet) && length(internet) && !fortress_relay_ip_private(internet))
		return internet
	return public

/proc/fortress_relay_token()
	if(!fexists("cfg/relay-token.txt"))
		return null
	var/token = trim(file2text("cfg/relay-token.txt"))
	return fortress_relay_hex(token) ? token : null

/proc/fortress_relay_on()
	var/addr = CONFIG_GET(string/fortress_relay_address)
	var/ctrl = CONFIG_GET(string/fortress_relay_control)
	if(!istext(addr) || !length(addr) || !istext(ctrl) || copytext(ctrl, 1, 11) != "127.0.0.1:")
		return FALSE
	return !!fortress_relay_token()

/proc/fortress_relay_ask(query)
	var/ctrl = CONFIG_GET(string/fortress_relay_control)
	var/token = fortress_relay_token()
	if(!istext(ctrl) || copytext(ctrl, 1, 11) != "127.0.0.1:" || !token)
		return null
	var/body = core_hooks().http_get("http://[ctrl]/?[query]&token=[token]")
	if(!istext(body) || !length(body))
		return null
	var/list/decoded = null
	try
		decoded = json_decode(body)
	catch
		return null
	return islist(decoded) ? decoded : null

/// Sends a desktop client to another Fortress Mode port on this host, writing a relay route
/// first when a routing relay is configured so unforwarded slot/lobby ports stay reachable.
/proc/fortress_send_player(client/C, port)
	if(!C || !isnum(port) || port != round(port) || port < 1 || port > 65535)
		return FALSE
	if(!fortress_relay_on())
		C << link(fortress_server_link(port))
		return TRUE
	var/list/existing = fortress_relay_ask("lookup=1&ckey=[url_encode(C.ckey)]")
	if(!C)
		return FALSE
	var/is_loopback = !C.address || C.address == "127.0.0.1" || C.address == "::1"
	if(is_loopback && !(islist(existing) && existing["ok"]))
		C << link("byond://127.0.0.1:[port]")
		return TRUE
	var/route_ip = (islist(existing) && existing["ok"] && istext(existing["ip"])) ? existing["ip"] : fortress_relay_route_ip(C.address || "127.0.0.1", world.internet_address)
	var/route_q = "route=1&ip=[url_encode(route_ip)]&ckey=[url_encode(C.ckey)]&port=[port]"
	var/list/reply = fortress_relay_ask(route_q)
	if(islist(reply) && !reply["ok"] && C)
		var/list/taught = fortress_relay_ask("add_port=1&port=[port]")
		if(islist(taught) && taught["ok"] && C)
			reply = fortress_relay_ask(route_q)
	if(!C)
		return FALSE
	if(!islist(reply) || !reply["ok"])
		to_chat(C, span_warning("Could not route you through the relay right now. Try again in a moment."))
		return FALSE
	C << link("byond://[CONFIG_GET(string/fortress_relay_address)]")
	return TRUE

/proc/fortress_send_player_async(client/C, port)
	set waitfor = FALSE
	fortress_send_player(C, port)
