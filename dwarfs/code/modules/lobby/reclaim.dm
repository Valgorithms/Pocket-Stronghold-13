// Fallen fortresses, their chronicles and reclaiming them (audit rows "Reclaiming
// fallen forts" and "Legends and chronicle"), after Dwarf Fortress's reclaim mode
// and legends.
//
// In the fortress (slot):
// - Once a fortress has embarked and every dwarf in it is dead, it has fallen. The
//   chronicle says so and the flag is saved with the fortress.
// - The lobby counts reclaims in the site ("reclaim"). A fallen fortress that starts
//   with a higher count than it has seen is reclaimed: it stands again, and a new
//   wagon of seven dwarves arrives at the map edge, among the ruins and the dead of
//   the old fortress (whose ghosts may well rise).
//
// In the lobby:
// - The Fortress board marks fallen fortresses and lets anyone read a fortress's
//   chronicle from its last save.
// - Any player (or party leader) may reclaim a fallen fortress. They become its
//   owner, their party its members, and it is queued like a new embark with the
//   Play Now wagon.

/datum/fortress_state
	/// Every dwarf of the fortress died after it embarked.
	var/fallen = FALSE
	/// The site's reclaim count this fortress has already seen.
	var/reclaims = 0

/datum/embark_site
	/// How many times the lobby has had this fortress reclaimed.
	var/reclaim = 0

/// Every half minute: a fortress with no living dwarf left has fallen.
/datum/fortress_state/proc/check_fallen()
	if(fallen || !embarked || dwarves_away())
		return
	var/dead = 0
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD)
			return
		dead++
	if(!dead)
		return
	fallen = TRUE
	var/datum/embark_site/site = embark_site()
	add_chronicle("[site.fortress_name || "The fortress"] has fallen. Its halls lie silent.")
	log_game("Fortress fell: every dwarf is dead.")

/// Round start: a fallen fortress the lobby had reclaimed stands again, and the next
/// wagon may arrive.
/proc/fortress_reclaim_check()
	var/datum/embark_site/site = embark_site()
	var/datum/fortress_state/fort = GLOB.fortress
	if(!site.from_file || !fort.fallen || site.reclaim <= fort.reclaims)
		return FALSE
	fort.reclaims = site.reclaim
	fort.fallen = FALSE
	fort.embarked = FALSE
	fort.add_chronicle("[site.owner || "A new band of dwarves"] set out to reclaim [site.fortress_name || "the fortress"].")
	return TRUE

// ---- lobby -------------------------------------------------------------------

/// What the lobby knows of a fortress from its last save: list("fallen", "chronicle").
/datum/fortress_store/proc/saved_state(datum/fortress_record/record)
	var/list/data = read_json("[root][record.id]/save/fortress.json")
	if(!islist(data))
		return list("fallen" = FALSE, "chronicle" = list())
	var/list/chronicle = list()
	for(var/list/entry in data["chronicle"])
		if(islist(entry))
			chronicle += list(list("time" = "[entry["time"]]", "text" = "[entry["text"]]"))
	return list("fallen" = !!data["fallen"], "chronicle" = chronicle)

/// TRUE when the fortress has fallen and nobody has set out to reclaim it since.
/datum/fortress_store/proc/is_fallen(datum/fortress_record/record)
	if(record.adventure)
		return FALSE
	var/list/state = saved_state(record)
	if(!state["fallen"])
		return FALSE
	var/reclaim = isnum(record.site["reclaim"]) ? record.site["reclaim"] : 0
	var/list/data = read_json("[root][record.id]/save/fortress.json")
	var/seen = (islist(data) && isnum(data["reclaims"])) ? data["reclaims"] : 0
	return reclaim <= seen

/// Shows a fortress's chronicle.
/mob/dead/new_player/proc/fortress_read_chronicle(datum/fortress_record/record)
	var/list/state = GLOB.fortress_store.saved_state(record)
	var/list/chronicle = state["chronicle"]
	var/list/lines = list("<h2>[html_encode(record.name)]</h2>")
	if(state["fallen"])
		lines += "<p><i>This fortress has fallen.</i></p>"
	if(!length(chronicle))
		lines += "<p>Nothing has been written yet.</p>"
	for(var/list/entry in chronicle)
		lines += "<p><b>[html_encode(entry["time"])]:</b> [html_encode(entry["text"])]</p>"
	var/datum/browser/popup = new(src, "fortress_chronicle", "Chronicle of [html_encode(record.name)]", 480, 560)
	popup.set_content(jointext(lines, ""))
	popup.open()

/// The party (or a lone player) sets out to reclaim a fallen fortress.
/mob/dead/new_player/proc/fortress_reclaim(datum/fortress_record/record)
	var/datum/fortress_store/store = GLOB.fortress_store
	if(!record || record.deleted)
		return FALSE
	var/datum/fortress_party/party = fortress_party_of(ckey)
	if(party && party.leader != ckey)
		to_chat(src, span_warning("Only the party leader can set out to reclaim a fortress."))
		return FALSE
	if(!store.is_fallen(record))
		to_chat(src, span_warning("[html_encode(record.name)] has not fallen."))
		return FALSE
	if(record.state == FORTRESS_STATE_RUNNING || record.state == FORTRESS_STATE_LOADING)
		to_chat(src, span_warning("[html_encode(record.name)] is still running. Try again once it has been put away."))
		return FALSE
	var/refusal = store.lead_refusal(ckey)
	if(refusal)
		to_chat(src, span_warning(refusal))
		return FALSE
	if(tgui_alert(src, "Set out to reclaim [record.name]? Your party becomes its new dwarves, among the ruins and the dead of the old fortress.", "Reclaim", list("Reclaim", "Cancel")) != "Reclaim")
		return FALSE
	if(QDELETED(src) || !ckey || record.deleted || !store.is_fallen(record))
		return FALSE
	if(record.state == FORTRESS_STATE_RUNNING || record.state == FORTRESS_STATE_LOADING)
		to_chat(src, span_warning("[html_encode(record.name)] is still running. Try again once it has been put away."))
		return FALSE
	party = fortress_party_of(ckey)
	if(party && party.leader != ckey)
		to_chat(src, span_warning("Only the party leader can set out to reclaim a fortress."))
		return FALSE
	refusal = store.lead_refusal(ckey)
	if(refusal)
		to_chat(src, span_warning(refusal))
		return FALSE
	store.reclaim(record, ckey, party ? party.members.Copy() : list(ckey))
	var/message = "[ckey] set out to reclaim [html_encode(record.name)]. It is [record.state_text()]; you'll be sent there when it starts."
	if(party)
		party.tell(message)
		for(var/key in party.members)
			record.waiting |= key
		qdel(party)
	else
		to_chat(src, span_notice(message))
		record.waiting |= ckey
	return TRUE

/// Hands a fallen fortress to new dwarves and queues it.
/datum/fortress_store/proc/reclaim(datum/fortress_record/record, new_owner, list/new_members)
	var/reclaim = isnum(record.site["reclaim"]) ? record.site["reclaim"] : 0
	var/list/data = read_json("[root][record.id]/save/fortress.json")
	var/seen = (islist(data) && isnum(data["reclaims"])) ? data["reclaims"] : 0
	record.site["reclaim"] = max(reclaim, seen) + 1
	record.owner = new_owner
	record.members = uniqueList(list(new_owner) + (islist(new_members) ? new_members : list()))
	record.whitelist = list()
	record.requests = list()
	record.banned = list()
	record.ai_rest = list()
	record.activity = list()
	record.leader_only = FALSE
	record.note_seen(new_owner)
	var/datum/embark_plan/plan = new
	plan.play_now()
	record.embark = plan.to_list()
	if(record.state == FORTRESS_STATE_PARKED)
		wake(record)
	else
		save(record)
	log_game("[new_owner] set out to reclaim fortress [record.id] ([record.name]).")
