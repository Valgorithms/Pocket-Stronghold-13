// A fortress slot (FORTRESS_ROLE fort) lets in only its roster, unless the fortress
// is public. Admins always get in. The lobby sends a new roster the moment the owner
// approves or removes someone (fortress_link below), so nobody waits for a restart:
// a player taken off the list is sent back to the lobby at once.

/// May key play in this world?
/proc/fortress_admitted(key, client/C)
	if(!fortress_slot_world())
		return TRUE
	if(C?.holder)
		return TRUE
	var/datum/embark_site/site = embark_site()
	if(key in site.banned)
		return FALSE
	return site.open_to_all || (key in site.roster)

/// Sends a client back to the lobby, or away when the lobby is unknown.
/proc/fortress_send_to_lobby(client/C, message)
	set waitfor = FALSE
	if(!C)
		return
	to_chat(C, span_boldwarning(message))
	var/port = embark_site().lobby_port
	sleep(2 SECONDS)
	if(!C)
		return
	if(port)
		fortress_send_player(C, port)
	else
		qdel(C)

/// The way back to the lobby from a fortress. add_verbs_from_config() gives it in a slot only.
/client/proc/return_to_lobby()
	set name = "Return to Lobby"
	set category = "Fortress"
	var/away = "Go back to the lobby? The fortress goes on without you."
	if(isliving(mob) && mob.stat != DEAD)
		away = "Go back to the lobby? Your dwarf rests or works while you are away, as you set in the Fortress Menu."
	if(tgui_alert(mob, away, "Return to Lobby", list("Go back", "Stay")) != "Go back")
		return
	if(QDELETED(src))
		return
	log_game("[ckey] went back to the lobby.")
	fortress_send_to_lobby(src, "You leave for the lobby.")

/// Called when a player reaches the lobby screen of a fortress slot.
/mob/dead/new_player/proc/fortress_slot_login()
	if(!fortress_slot_world() || !client)
		return
	if(fortress_admitted(ckey, client))
		adventure_enter()
		return
	var/datum/embark_site/site = embark_site()
	if(ckey in site.banned)
		fortress_send_to_lobby(client, "You are banned from [site.fortress_name ? html_encode(site.fortress_name) : "this fortress"].")
		return
	fortress_send_to_lobby(client, "[site.fortress_name ? html_encode(site.fortress_name) : "This fortress"] is private. Ask [site.owner || "its owner"] to let you in from the fortress lobby.")

/// Turns away everyone online who is no longer on the list.
/proc/fortress_check_roster()
	var/datum/embark_site/site = embark_site()
	for(var/client/C as anything in GLOB.clients)
		if(!fortress_admitted(C.ckey, C))
			fortress_send_to_lobby(C, "You are no longer on [site.fortress_name ? html_encode(site.fortress_name) : "this fortress"]'s list, so you are sent back to the lobby. Your dwarf stays behind asleep.")

/// Applies a roster pushed by the lobby. Returns "ok" or why not.
/proc/fortress_apply_link(list/input, addr)
	var/list/peer = istext(addr) ? splittext(addr, ":") : list("")
	var/token = fortress_link_token()
	if(peer[1] != "127.0.0.1" || !token || input["token"] != token || !fortress_slot_world())
		return "unauthorized_or_disabled"
	var/datum/embark_site/site = embark_site()
	if(!site.fortress_id || input["id"] != site.fortress_id)
		return "wrong_fortress"
	if(!(input["public"] in list("0", "1")) || !istext(input["roster"]))
		return "malformed_request"
	var/list/roster = json_decode(input["roster"])
	if(!islist(roster))
		return "malformed_request"
	for(var/key in roster)
		if(!is_valid_fortress_account_key(key))
			return "malformed_request"
	var/list/banned = list()
	if(istext(input["banned"]))
		banned = json_decode(input["banned"])
		if(!islist(banned))
			return "malformed_request"
		for(var/key in banned)
			if(!is_valid_fortress_account_key(key))
				return "malformed_request"
	var/new_owner = null
	if(istext(input["owner"]) && length(input["owner"]))
		if(!is_valid_fortress_account_key(input["owner"]))
			return "malformed_request"
		new_owner = input["owner"]
	var/list/ai = list()
	if(input["ai_work"] in list("0", "1"))
		ai["ai_work"] = input["ai_work"] == "1"
	if(istext(input["ai_rest"]))
		ai["ai_rest"] = json_decode(input["ai_rest"])
	if(site.load_ai(ai))
		return "malformed_request"
	if(new_owner)
		site.owner = new_owner
	site.banned = uniqueList(banned)
	site.roster = uniqueList(roster)
	if(site.owner)
		site.roster |= site.owner
	site.open_to_all = input["public"] == "1"
	if(GLOB.adventure && istext(input["party"]))
		var/list/party = json_decode(input["party"])
		if(islist(party))
			for(var/key in party)
				GLOB.adventure.welcome(key, party[key])
	fortress_check_roster()
	return "ok"

/datum/world_topic/fortress_link
	keyword = "fortress_link"
	log = FALSE

/datum/world_topic/fortress_link/Run(list/input)
	return fortress_apply_link(input, addr)
