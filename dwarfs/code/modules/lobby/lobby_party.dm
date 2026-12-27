// Who is in the Fortress Mode lobby, and the parties they form.
//
// A player is known by an account key: their ckey, or "d:<Discord id>" for somebody who plays
// in the browser and has no BYOND account linked. They have no client, so ask lobby_players()
// and tell_account() instead of GLOB.directory.

#define FORTRESS_INVITE_TIMEOUT (10 MINUTES)
#define FORTRESS_PARTY_LIMIT 7

GLOBAL_LIST_EMPTY(fortress_parties)

/// The account this lobby player plays as.
/mob/dead/new_player/proc/account_key()
	return ckey

/// Everybody in the lobby now, by account key.
/proc/lobby_players()
	RETURN_TYPE(/list)
	. = list()
	for(var/mob/dead/new_player/player as anything in GLOB.new_player_list)
		var/key = player.account_key()
		if(key && (player.client || ps13_discord_watch_for_mob(player)))
			.[key] = player

/// Sends html to the chat of the player with this account, wherever in this world they are.
/proc/tell_account(key, html, type)
	var/client/C = GLOB.directory[key]
	if(C)
		to_chat(C, html, type = type)
		return
	var/mob/dead/new_player/player = lobby_players()[key]
	if(player)
		to_chat(player, html, type = type)

/datum/fortress_party
	var/leader
	var/list/members = list()
	/// ckey = world.time the invite runs out
	var/list/invites = list()

/datum/fortress_party/New(leader_key)
	leader = leader_key
	members = list(leader_key)
	GLOB.fortress_parties += src

/datum/fortress_party/Destroy()
	GLOB.fortress_parties -= src
	return ..()

/datum/fortress_party/proc/tell(message)
	for(var/key in members)
		tell_account(key, span_notice(message))

/datum/fortress_party/proc/remove(key)
	members -= key
	if(!length(members))
		qdel(src)
		return
	if(leader == key)
		leader = members[1]
		tell("[shown_account(leader)] now leads the party.")

/datum/fortress_party/proc/invite_open(key)
	return invites[key] && invites[key] > world.time

/// The party key is in, or null.
/proc/fortress_party_of(key)
	RETURN_TYPE(/datum/fortress_party)
	for(var/datum/fortress_party/party as anything in GLOB.fortress_parties)
		if(key in party.members)
			return party
	return null

/// TRUE when key has company. Somebody alone who only sent invites is still free to join others.
/proc/fortress_in_company(key)
	return length(fortress_party_of(key)?.members) > 1

// Each of these does what a player asked for in the Fortress Menu. They return null, or why not.

/// Invites the lobby player key, and starts a party for it when there is none yet.
/mob/dead/new_player/proc/party_invite(key)
	var/me = account_key()
	var/mob/dead/new_player/invitee = lobby_players()[key]
	if(!invitee || key == me)
		return "That player is not in the lobby."
	if(fortress_in_company(key))
		return "[shown_account(key)] is already in a party."
	var/datum/fortress_party/party = fortress_party_of(me) || new /datum/fortress_party(me)
	if(party.leader != me)
		return "Only the party's leader invites players."
	if(length(party.members) >= FORTRESS_PARTY_LIMIT)
		return "A party has at most [FORTRESS_PARTY_LIMIT] players, one for each dwarf of the first wagon."
	if(party.invite_open(key))
		return "[shown_account(key)] is already invited."
	party.invites[key] = world.time + FORTRESS_INVITE_TIMEOUT
	invitee.fortress_menu_notice("start", "[shown_account(me)] invites you to their party.")
	return null

/// Takes back an invite.
/mob/dead/new_player/proc/party_uninvite(key)
	var/datum/fortress_party/party = fortress_party_of(account_key())
	if(!party || party.leader != account_key() || !party.invites[key])
		return "There is no such invite."
	party.invites -= key
	return null

/// Accepts or declines the invite of the party led by leader.
/mob/dead/new_player/proc/party_answer(leader, accept)
	var/me = account_key()
	var/datum/fortress_party/party = fortress_party_of(leader)
	if(!party || party.leader != leader || !party.invite_open(me))
		return "That invite is no longer open."
	if(!accept)
		party.invites -= me
		party.tell("[shown_account(me)] declined the invite.")
		return null
	if(fortress_in_company(me))
		return "You are already in a party."
	if(length(party.members) >= FORTRESS_PARTY_LIMIT)
		return "That party is full."
	fortress_party_of(me)?.remove(me)
	party.invites -= me
	party.members += me
	party.tell("[shown_account(me)] joined the party.")
	return null

/mob/dead/new_player/proc/party_remove(key)
	var/me = account_key()
	var/datum/fortress_party/party = fortress_party_of(me)
	if(!party || party.leader != me || key == me || !(key in party.members))
		return "Only the party's leader removes players."
	party.remove(key)
	party.tell("[shown_account(key)] was removed from the party.")
	tell_account(key, span_notice("[shown_account(me)] removed you from the party."))
	return null

/mob/dead/new_player/proc/party_hand_over(key)
	var/me = account_key()
	var/datum/fortress_party/party = fortress_party_of(me)
	if(!party || party.leader != me || key == me || !(key in party.members))
		return "Only the party's leader hands over the lead."
	party.leader = key
	party.tell("[shown_account(key)] now leads the party.")
	return null

/mob/dead/new_player/proc/party_leave()
	var/me = account_key()
	var/datum/fortress_party/party = fortress_party_of(me)
	if(!party)
		return "You are in no party."
	party.remove(me)
	if(!QDELETED(party))
		party.tell("[shown_account(me)] left the party.")
	return null

/// What the Fortress Menu shows of key's party, or null for somebody without company or invites.
/proc/fortress_party_data(key)
	var/datum/fortress_party/party = fortress_party_of(key)
	if(!party)
		return null
	var/list/members = list()
	for(var/member in party.members)
		members += list(list("key" = member, "name" = shown_account(member), "leader" = member == party.leader, "you" = member == key))
	var/list/invited = list()
	for(var/invitee in party.invites)
		if(party.invite_open(invitee))
			invited += list(list("key" = invitee, "name" = shown_account(invitee)))
	if(length(members) < 2 && !length(invited))
		return null
	return list("leads" = party.leader == key, "members" = members, "invited" = invited, "limit" = FORTRESS_PARTY_LIMIT)

#undef FORTRESS_INVITE_TIMEOUT
#undef FORTRESS_PARTY_LIMIT
