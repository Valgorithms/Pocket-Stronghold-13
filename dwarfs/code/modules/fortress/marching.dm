// Players who march along with a squad (missions.dm).
//
// Nobody sends a player's dwarf away. When the commander sends a squad out, the players in it
// who are there are asked, and only who says yes goes, from the same spot as the others.
//
// On the march the dwarf itself is out of the fortress, but it is still that dwarf: it is kept in
// an /obj/effect/abstract/march at the map edge, sees and hears nothing of the fortress, and the
// window "March" shows what happens and asks what to do (mission_steps.dm). In the mission it is
// a soldier like any other, with the same chances to be wounded, taken or killed. Its record
// carries its owner, and march_body() finds the dwarf by it.
//
// Nobody is stuck on a march:
// - Whoever leaves the game marches on, answers nothing and does what the others do.
// - A save keeps marchers as records only. After a load the squad marches on, and a player who
//   comes back gets their dwarf back where it is (march_waiting()).
// - On the way there anybody may turn back.
// - A captive may try to slip away every few minutes, likelier each time, and may give the
//   dwarf up and play another.

/// How long the squad waits for a player to say whether they come.
#define MARCH_ASK_TIME (60 SECONDS)
/// Minutes between two attempts of a captive to slip away.
#define MARCH_SLIP_MINUTES 3
/// Wounds a captive takes at most from being caught.
#define MARCH_CAPTIVE_WOUNDS 75
#define MARCHING_TRAIT "marching"

/datum/fortress_mission
	/// Member key to what a player answered: "asked", "yes" or "no".
	var/list/willing = list()

/mob/living/carbon/human
	/// What keeps this dwarf while they are away with a squad, or a captive after it.
	var/obj/effect/abstract/march/marching

// ---- the dwarf on the march ----------------------------------------------------------------

/// Whoever is away sees nothing of the fortress.
/atom/movable/screen/fullscreen/march
	icon = 'icons/hud/screen_gen.dmi'
	screen_loc = "WEST,SOUTH to EAST,NORTH"
	icon_state = "flash"
	color = "#000000"
	layer = BLIND_LAYER
	show_when_dead = TRUE

/obj/effect/abstract/march
	name = "march"
	invisibility = INVISIBILITY_ABSTRACT
	var/mob/living/carbon/human/marcher
	/// The mission they are on, or null for a captive.
	var/datum/fortress_mission/mission
	/// A captive's entry in /datum/fortress_state/var/captives.
	var/list/captive
	var/datum/action/march/window_button

/obj/effect/abstract/march/Initialize(mapload, mob/living/carbon/human/H, datum/fortress_mission/M)
	. = ..()
	marcher = H
	mission = M
	H.marching = src
	H.stop_pulling()
	H.forceMove(src)
	H.set_storey(0)
	H.notransform = TRUE
	QDEL_NULL(H.ai_controller)
	ADD_TRAIT(H, TRAIT_MUTE, MARCHING_TRAIT)
	ADD_TRAIT(H, TRAIT_DEAF, MARCHING_TRAIT)
	H.overlay_fullscreen("marching", /atom/movable/screen/fullscreen/march)
	window_button = new
	window_button.Grant(H)
	RegisterSignal(H, COMSIG_MOB_LOGIN, PROC_REF(on_login))

/obj/effect/abstract/march/Destroy()
	marcher?.forceMove(get_turf(src))
	return ..()

/obj/effect/abstract/march/Exited(atom/movable/gone, direction)
	. = ..()
	if(gone == marcher)
		let_go()

/// The marcher is out of here, home or by an admin's hand.
/obj/effect/abstract/march/proc/let_go()
	var/mob/living/carbon/human/H = marcher
	// Taken from the march by something else than its end, they are nobody's soldier or captive.
	for(var/list/soldier as anything in mission?.party)
		if(soldier["record"]["uid"] == H.fortress_uid)
			mission.party -= list(soldier)
	if(captive)
		GLOB.fortress.captives -= list(captive)
	marcher = null
	mission = null
	captive = null
	H.marching = null
	QDEL_NULL(window_button)
	UnregisterSignal(H, COMSIG_MOB_LOGIN)
	H.notransform = FALSE
	REMOVE_TRAIT(H, TRAIT_MUTE, MARCHING_TRAIT)
	REMOVE_TRAIT(H, TRAIT_DEAF, MARCHING_TRAIT)
	H.clear_fullscreen("marching")
	SStgui.update_uis(GLOB.march_panel)
	if(!QDELETED(src))
		for(var/atom/movable/thing in contents)
			if(QDELETED(H))
				qdel(thing)
			else
				thing.forceMove(get_turf(src))
		qdel(src)

/obj/effect/abstract/march/proc/on_login()
	SIGNAL_HANDLER
	addtimer(CALLBACK(src, PROC_REF(open_window)), 2 SECONDS)

/// Never holds the caller up: opening a window waits for the player's client.
/obj/effect/abstract/march/proc/open_window()
	set waitfor = FALSE
	if(marcher)
		GLOB.march_panel.ui_interact(marcher)

/// This dwarf leaves with M.
/mob/living/carbon/human/proc/march_out(datum/fortress_mission/M)
	var/obj/effect/abstract/march/host = new(get_turf(src), src, M)
	host.open_window()
	return host

/// This dwarf comes home to T with the wounds of record.
/mob/living/carbon/human/proc/march_home(list/record, turf/T, keeps_held)
	var/obj/effect/abstract/march/host = marching
	host.mission = null
	host.captive = null
	forceMove(T)
	set_storey(0)
	if(stat == DEAD)
		return src
	if(!keeps_held)
		for(var/obj/item/I in held_items)
			qdel(I)
	var/wounds = record["brute"] - getBruteLoss()
	if(wounds > 0)
		take_overall_damage(wounds)
	to_chat(src, span_boldnotice("You are home again."))
	return src

/// The dwarf of record if it is on the march, dead or alive.
/proc/march_body(list/record)
	RETURN_TYPE(/mob/living/carbon/human)
	if(!islist(record) || !record["uid"])
		return null
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.marching && H.fortress_uid == record["uid"])
			return H
	return null

/// TRUE while somebody plays H.
/proc/march_present(mob/living/carbon/human/H)
	return !!(H.client || ps13_discord_mob_played(H))

/// TRUE when any of soldiers is a player who can answer.
/proc/march_any(list/soldiers)
	for(var/list/soldier as anything in soldiers)
		var/mob/living/carbon/human/body = march_body(soldier["record"])
		if(body && body.stat == CONSCIOUS && march_present(body))
			return TRUE
	return FALSE

/// TRUE when anybody marched along with M, here or not.
/proc/march_followed(datum/fortress_mission/M)
	for(var/list/soldier as anything in M.party)
		if(march_body(soldier["record"]))
			return TRUE
	return FALSE

/// The level of soldier in skill.
/proc/march_skill(list/soldier, skill)
	var/mob/living/carbon/human/body = march_body(soldier["record"])
	return body ? body.get_skill_level(skill) : SKILL_LEVEL_NONE

/// Tells the marchers of M line, and opens their window when they are asked something.
/datum/fortress_state/proc/march_show(datum/fortress_mission/M, line)
	for(var/list/soldier as anything in M.party)
		var/mob/living/carbon/human/body = march_body(soldier["record"])
		if(!body)
			continue
		to_chat(body, span_notice(line))
		if(M.ask && (soldier["record"]["uid"] in M.ask["who"]))
			body.marching.open_window()
	SStgui.update_uis(GLOB.march_panel)

// ---- asking the players --------------------------------------------------------------------

/// Why H can't march along, or null. Only somebody who is there can say yes.
/proc/march_refusal(mob/living/carbon/human/H)
	if(!ishuman(H) || H.stat != CONSCIOUS || !march_present(H) || H.is_child())
		return "not here"
	if(H.beast_form || H.snatched || H.marching || !isturf(H.loc))
		return "not free to go"
	if(H.health < H.maxHealth * 0.6)
		return "wounded"
	return null

/// The players in S who could march along.
/datum/fortress_state/proc/mission_volunteers(datum/squad/S)
	. = list()
	for(var/key in S.members)
		var/mob/living/carbon/human/H = dwarf_by_key(key)
		if(H && !march_refusal(H))
			. += H

/datum/fortress_state/proc/march_ask_squad(datum/fortress_mission/M, datum/squad/S)
	for(var/mob/living/carbon/human/H as anything in mission_volunteers(S))
		M.willing[fortress_member_key(H)] = "asked"
		march_prompt(M, H)

/// Asks H at once. They can still answer on the Squads page while the squad gathers.
/datum/fortress_state/proc/march_prompt(datum/fortress_mission/M, mob/living/carbon/human/H)
	set waitfor = FALSE
	var/minutes = 2 * mission_minutes(M.site) + MISSION_STAY
	to_chat(H, span_boldnotice("You may march along. Say so on the Squads page and come to the map edge."))
	var/answer = tgui_alert(H, "[M.squad_name] sets out for [M.site["name"]] [mission_purpose(M.kind)] and will be away for about [minutes] minutes. You may march along. You can be wounded, taken captive or killed, like everybody who goes.", "March along?", list("March along", "Stay home"), MARCH_ASK_TIME)
	if(answer && M.willing[fortress_member_key(H)] == "asked")
		march_decide(M, H, answer == "March along")

/// H says whether they come. Returns TRUE when they could.
/datum/fortress_state/proc/march_decide(datum/fortress_mission/M, mob/living/carbon/human/H, going)
	if(!M || missions[M.id] != M || M.state != MISSION_GATHERING || march_refusal(H) || !march_in_squads(M, H))
		return FALSE
	M.willing[fortress_member_key(H)] = going ? "yes" : "no"
	to_chat(H, span_notice((going ? "You will march along. Come to the map edge, where the squad gathers." : "You stay with the fortress.")))
	update_order_alert(H, squad_of(H))
	return TRUE

/datum/fortress_state/proc/march_in_squads(datum/fortress_mission/M, mob/living/H)
	return squad_of(H) in mission_squads(M)

/// TRUE while H is on the way to the spot where M gathers, to march along.
/datum/fortress_state/proc/march_is_coming(mob/living/H)
	var/datum/fortress_mission/M = mission_of(squad_of(H))
	return M?.state == MISSION_GATHERING && M.willing[fortress_member_key(H)] == "yes"

/// The players who march along with M and can.
/datum/fortress_state/proc/march_along(datum/fortress_mission/M)
	RETURN_TYPE(/list)
	. = list()
	for(var/key in M.willing)
		var/mob/living/carbon/human/H = M.willing[key] == "yes" ? dwarf_by_key(key) : null
		if(H && !H.buckled && !march_refusal(H) && march_in_squads(M, H))
			. += H

/datum/fortress_state/proc/march_goes(datum/fortress_mission/M, mob/living/carbon/human/H)
	return M.willing[fortress_member_key(H)] == "yes"

/// TRUE while the squad waits for a player to say whether they come.
/datum/fortress_state/proc/march_undecided(datum/fortress_mission/M)
	if(world.time >= M.since + MARCH_ASK_TIME)
		return FALSE
	for(var/key in M.willing)
		if(M.willing[key] != "asked")
			continue
		var/mob/living/carbon/human/H = dwarf_by_key(key)
		if(H && !march_refusal(H) && march_in_squads(M, H))
			return TRUE
	return FALSE

/// What user answered M, "asked" when nothing yet, or null when it is none of their business.
/datum/fortress_state/proc/march_answer_of(datum/fortress_mission/M, mob/user)
	if(M.state != MISSION_GATHERING || !march_in_squads(M, user) || march_refusal(user))
		return null
	return M.willing[fortress_member_key(user)] || "asked"

// ---- on the way ----------------------------------------------------------------------------

/// Every half minute: a marcher who died or is gone counts as the squad would count them.
/datum/fortress_state/proc/march_check(datum/fortress_mission/M)
	for(var/list/soldier as anything in M.party)
		var/mob/living/carbon/human/body = march_body(soldier["record"])
		if(body?.stat == DEAD)
			soldier["dead"] = TRUE

/// Every half minute on the road: wounds heal a little, and marchers do what they chose. About
/// halfway they meet with something.
/datum/fortress_state/proc/march_on_the_way(datum/fortress_mission/M)
	for(var/list/soldier as anything in M.party)
		if(soldier["dead"])
			continue
		switch(soldier["doing"])
			if("practise")
				mission_learn_one(soldier, soldier["skill"], 12)
			if("scout")
				mission_learn_one(soldier, /datum/skill/ambush, 12)
			else
				soldier["hurt"] = max(soldier["hurt"] - 1, 0)
	if(!M.met && !M.ask && M.due - caravan_minutes <= mission_minutes(M.site) / 2 && march_any(M.party))
		march_meets(M, pick("river", "tracks", "traveller"))
	SStgui.update_uis(GLOB.march_panel)

/// Something crosses the way of the marchers of M.
/datum/fortress_state/proc/march_meets(datum/fortress_mission/M, event)
	M.met = event
	switch(event)
		if("river")
			mission_ask(M, "A swollen river lies across the way.", mission_choice("wade", "Look for a way through", "Everybody gets on a minute sooner if you find one. You may be hurt.") + mission_choice("round", "Go round by the ford", "It is the safe way."), mission_able(M.party))
		if("tracks")
			mission_ask(M, "Fresh tracks leave the road. Somebody camps nearby.", mission_choice("follow", "Follow them", "You may find goods, or a fight. Ambushing helps.") + mission_choice("leave", "Leave them be", "The squad marches on."), mission_able(M.party))
		if("traveller")
			mission_ask(M, "A traveller sits by the road with a hurt leg.", mission_choice("help", "Bind the wound", "You practise medicine, and people remember it.") + mission_choice("pass", "March past", "The squad marches on."), mission_able(M.party))

/// What came of it for those who did something about it.
/datum/fortress_state/proc/march_met_over(datum/fortress_mission/M)
	var/found_way = FALSE
	for(var/list/soldier as anything in M.party)
		switch(mission_take_choice(soldier))
			if("wade")
				if(prob(40))
					march_wound(soldier, rand(8, 18))
					march_tell(M, "The river threw [soldier["name"]] against the rocks.")
				else if(!found_way)
					found_way = TRUE
					M.due--
					march_tell(M, "[soldier["name"]] found a place where the river can be crossed.")
			if("follow")
				if(prob(min(35 + 7 * march_skill(soldier, /datum/skill/ambush), 85)))
					var/id = pick(mission_goods_of(M.site["race"]))
					M.supplies[id] += 2
					march_tell(M, "[soldier["name"]] crept up to the camp and came away with goods.")
				else
					march_wound(soldier, rand(10, 22))
					march_tell(M, "[soldier["name"]] was seen, and had to fight a way back to the road.")
			if("help")
				mission_learn_one(soldier, /datum/skill/medicine, 60)
				M.supplies["bandages"]++
				march_tell(M, "[soldier["name"]] bound the leg, and was given what the traveller could spare.")
	SStgui.update_uis(GLOB.march_panel)

/// Wounds soldier, who stays on their feet.
/proc/march_wound(list/soldier, wounds)
	soldier["hurt"] = min(soldier["hurt"] + wounds, max(MISSION_FALLS_AT - 1, soldier["hurt"]))

/// The mission H marches with and their soldier in it, as list(mission, soldier), or null.
/datum/fortress_state/proc/march_of(mob/living/carbon/human/H)
	RETURN_TYPE(/list)
	var/datum/fortress_mission/M = H?.marching?.mission
	for(var/list/soldier as anything in M?.party)
		if(soldier["record"]["uid"] == H.fortress_uid)
			return list(M, soldier)
	return null

/// H leaves the squad on the way there and goes home alone.
/datum/fortress_state/proc/march_turn_back(mob/living/carbon/human/H)
	var/list/found = march_of(H)
	if(!found)
		return FALSE
	var/datum/fortress_mission/M = found[1]
	if(M.state != MISSION_OUTBOUND)
		return FALSE
	var/list/soldier = found[2]
	M.party -= list(soldier)
	if(M.ask)
		M.ask["who"] -= H.fortress_uid
	var/datum/fortress_mission/alone = new
	alone.id = "[next_mission_id++]"
	alone.squad_name = M.squad_name
	alone.kind = M.kind
	alone.site = M.site
	alone.edge = M.edge
	alone.state = MISSION_INBOUND
	alone.met = "alone"
	alone.due = caravan_minutes + clamp(mission_minutes(M.site) + MISSION_STAY - (M.due - caravan_minutes), 0.5, mission_minutes(M.site))
	alone.party = list(soldier)
	alone.report = list("[H.real_name] turned back on the way.")
	missions[alone.id] = alone
	H.marching.mission = alone
	if(!length(M.party))
		missions -= M.id
	else if(M.ask && !length(M.ask["who"]))
		mission_ask_over(M, M.ask["number"])
	march_tell(M, "[H.real_name] turned back.")
	march_tell(alone, "You turned back and walk home alone.")
	return TRUE

// ---- dying and captivity -------------------------------------------------------------------

/// The marcher soldier is dead. Left behind, nothing of them comes home. Returns FALSE when it was
/// nobody who marched along.
/datum/fortress_state/proc/march_dies(list/soldier, left_behind = FALSE)
	var/mob/living/carbon/human/body = march_body(soldier["record"])
	if(!body)
		return FALSE
	if(body.stat != DEAD)
		to_chat(body, span_userdanger("You are dead."))
		body.death()
	if(left_behind)
		body.ghostize(FALSE)
		qdel(body)
	return TRUE

/// The marcher soldier is a captive now, as entry.
/datum/fortress_state/proc/march_captured(list/soldier, list/entry)
	var/mob/living/carbon/human/body = march_body(soldier["record"])
	if(!body)
		return
	entry["tried"] = caravan_minutes
	body.marching.mission = null
	body.marching.captive = entry
	to_chat(body, span_userdanger("You are held captive in [entry["site"]]."))
	body.marching.open_window()

/// The squad of M has freed entry, and they walk home together.
/datum/fortress_state/proc/march_freed(datum/fortress_mission/M, list/entry)
	var/mob/living/carbon/human/body = march_body(entry["record"])
	if(!body)
		return
	body.marching.captive = null
	body.marching.mission = M
	to_chat(body, span_boldnotice("[M.squad_name] has come for you. You are on the way home."))
	SStgui.update_uis(GLOB.march_panel)

/// The chance, in percent, that H gets away from captivity when they try now.
/proc/march_slip_chance(mob/living/carbon/human/H, list/entry)
	return min(15 + 5 * (H.get_skill_level(/datum/skill/ambush) - 1) + 15 * entry["tries"], 90)

/// Minutes until H may try again.
/datum/fortress_state/proc/march_slip_wait(list/entry)
	return max(entry["tried"] + MARCH_SLIP_MINUTES - caravan_minutes, 0)

/// The captive H tries to slip away.
/datum/fortress_state/proc/march_slip(mob/living/carbon/human/H)
	var/list/entry = H?.marching?.captive
	if(!entry || H.stat != CONSCIOUS || march_slip_wait(entry) > 0)
		return FALSE
	if(prob(march_slip_chance(H, entry)))
		return !!captive_returns(entry)
	entry["tries"]++
	entry["tried"] = caravan_minutes
	var/list/record = entry["record"]
	record["brute"] = max(record["brute"], min(max(record["brute"], H.getBruteLoss()) + rand(5, 12), MARCH_CAPTIVE_WOUNDS))
	to_chat(H, span_warning("They caught you and beat you. You know their rounds better now."))
	return TRUE

/// The player of the captive H gives them up. The dwarf stays a captive, and is nobody's now.
/datum/fortress_state/proc/march_give_up(mob/living/carbon/human/H)
	var/list/entry = H?.marching?.captive
	if(!entry)
		return FALSE
	march_refresh_captive(entry)
	var/old_key = fortress_member_key(H)
	H.fortress_owner = null
	H.discord_owner_id = null
	H.marching.captive = null
	H.ghostize(FALSE)
	H.fortress_uid = null
	var/list/record = entry["record"]
	record["owner"] = null
	record["uid"] = fortress_identity_key(H)
	rekey_fortress_member(old_key, record["uid"])
	log_game("[old_key] gave up [H.real_name], a captive in [entry["site"]].")
	qdel(H)
	return TRUE

// ---- saving, and coming back ---------------------------------------------------------------

/// Writes the marchers of M down as they are.
/datum/fortress_state/proc/march_refresh(datum/fortress_mission/M)
	for(var/list/soldier as anything in M.party)
		var/mob/living/carbon/human/body = march_body(soldier["record"])
		if(body)
			soldier["record"] = SSworld_save.save_dwarf(body)
	for(var/list/entry as anything in M.freed)
		march_refresh_captive(entry)

/datum/fortress_state/proc/march_refresh_captive(list/entry)
	var/mob/living/carbon/human/body = march_body(entry["record"])
	if(!body)
		return
	var/wounds = entry["record"]["brute"]
	entry["record"] = SSworld_save.save_dwarf(body)
	entry["record"]["brute"] = max(entry["record"]["brute"], wounds)

/// The dwarf of ckey that is on the march and nobody plays: the one here, or one made anew from
/// its record after a load. Null when there is none.
/proc/march_waiting(ckey)
	RETURN_TYPE(/mob/living/carbon/human)
	if(!ckey || GLOB.adventure)
		return null // a visited fortress's own dwarves are nobody's to take
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.marching && H.fortress_owner == ckey && !H.key && H.stat != DEAD && !ps13_discord_mob_played(H))
			return H
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/id in fort.missions)
		var/datum/fortress_mission/M = fort.missions[id]
		for(var/list/soldier as anything in M.party)
			if(!soldier["dead"] && soldier["record"]["owner"] == ckey && !march_body(soldier["record"]))
				return march_rebuild(mission_dwarf(soldier), M)
		for(var/list/entry as anything in M.freed)
			if(entry["record"]["owner"] == ckey && !march_body(entry["record"]))
				return march_rebuild(entry["record"], M)
	for(var/list/entry as anything in fort.captives)
		if(entry["record"]["owner"] == ckey && !march_body(entry["record"]))
			return march_rebuild(entry["record"], null, entry)
	return null

/// The ckeys whose dwarves are away with a squad or captives.
/datum/fortress_state/proc/march_owners()
	. = list()
	for(var/id in missions)
		var/datum/fortress_mission/M = missions[id]
		for(var/list/entry as anything in M.party + M.freed)
			if(!entry["dead"] && entry["record"]["owner"])
				. |= entry["record"]["owner"]
	for(var/list/entry as anything in captives)
		if(entry["record"]["owner"])
			. |= entry["record"]["owner"]

/proc/march_rebuild(list/record, datum/fortress_mission/M, list/captive)
	RETURN_TYPE(/mob/living/carbon/human)
	var/turf/T = M ? locate(M.edge[1], M.edge[2], M.edge[3]) : null
	T ||= hidden_arrival()
	if(!T)
		return null
	record["x"] = T.x
	record["y"] = T.y
	record["z"] = T.z
	record["storey"] = 0
	var/mob/living/carbon/human/H = SSworld_save.load_dwarf(record)
	if(!H)
		return null
	record["uid"] = fortress_identity_key(H)
	var/obj/effect/abstract/march/host = new(T, H, M)
	host.captive = captive
	return H

// ---- the window ----------------------------------------------------------------------------

/datum/action/march
	name = "The march"
	button_icon_state = "message"

/datum/action/march/Trigger()
	. = ..()
	if(.)
		GLOB.march_panel.ui_interact(owner)

GLOBAL_DATUM_INIT(march_panel, /datum/march_panel, new)

/datum/march_panel

/datum/march_panel/ui_state(mob/user)
	return GLOB.always_state

/datum/march_panel/ui_status(mob/living/carbon/human/user, datum/ui_state/state)
	if(!istype(user) || !user.marching || user.stat == DEAD)
		return UI_CLOSE
	return UI_INTERACTIVE

/datum/march_panel/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_March", "The march")
		ui.open()

/datum/march_panel/ui_data(mob/living/carbon/human/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/entry = user.marching?.captive
	if(entry)
		var/chance = march_slip_chance(user, entry)
		return list(
			"site" = entry["site"],
			"captive" = list(
				"minutes" = round(fort.caravan_minutes - entry["since"]),
				"wait" = CEILING(fort.march_slip_wait(entry), 1),
				"chance" = chance,
				"wounds" = round(max(entry["record"]["brute"], user.getBruteLoss()) * 100 / MISSION_FALLS_AT)))
	var/datum/fortress_mission/M = user.marching?.mission
	if(!M)
		return list()
	var/list/party = list()
	var/list/mine
	for(var/list/soldier as anything in M.party)
		if(soldier["record"]["uid"] == user.fortress_uid)
			mine = soldier
		party += list(list("name" = soldier["name"], "you" = soldier == mine, "wounds" = min(round(soldier["hurt"] * 100 / MISSION_FALLS_AT), 100), "down" = !!soldier["fallen"], "dead" = !!soldier["dead"], "ran" = !!soldier["ran"]))
	var/goods = 0
	for(var/id in M.supplies)
		goods += M.supplies[id]
	var/list/ask
	if(M.ask && (user.fortress_uid in M.ask["who"]))
		ask = list("text" = M.ask["text"], "choices" = M.ask["choices"], "seconds" = max(round((M.ask["until"] - world.time) / 10), 0))
	return list(
		"site" = M.site["name"],
		"purpose" = mission_purpose(M.kind),
		"state" = M.state,
		"minutes" = fort.mission_minutes_left(M),
		"arrives" = M.state == MISSION_OUTBOUND ? max(CEILING(M.due - fort.caravan_minutes, 1), 1) : null,
		"party" = party,
		"goods" = goods + length(M.goods) + (M.treasure ? 1 : 0),
		"story" = M.story,
		"doing" = mine?["doing"] || "rest",
		"ask" = ask,
		"waiting" = !!M.ask && !ask)

/datum/march_panel/ui_act(action, params)
	. = ..()
	if(.)
		return
	var/mob/living/carbon/human/user = usr
	var/datum/fortress_state/fort = GLOB.fortress
	switch(action)
		if("slip")
			return fort.march_slip(user)
		if("give_up")
			return fort.march_give_up(user)
		if("turn_back")
			return fort.march_turn_back(user)
	var/list/found = fort.march_of(user)
	if(!found)
		return FALSE
	var/list/soldier = found[2]
	switch(action)
		if("answer")
			return fort.mission_answer(found[1], soldier, "[params["choice"]]")
		if("doing")
			if(!(params["doing"] in list("rest", "practise", "scout")))
				return FALSE
			soldier["doing"] = params["doing"]
			return TRUE

#undef MARCH_ASK_TIME
#undef MARCH_SLIP_MINUTES
#undef MARCH_CAPTIVE_WOUNDS
#undef MARCHING_TRAIT
