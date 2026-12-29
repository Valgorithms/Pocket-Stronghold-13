// Fortress positions, after Dwarf Fortress's nobles and administrators.
//
// Positions may be held by players or by unplayed (AI) dwarves appointed by the
// fortress's leader, and any player dwarf can take over an office held by an AI dwarf.
// - Broker (from the start): appointed by the fortress's leader. Trades with
//   caravans at the trade depot; while someone holds it, nobody else may.
// - Manager (from hamlet): appointed by the fortress's leader. Posts job board
//   orders and checks them off.
// - Militia commander (from the start): appointed by the fortress's leader.
//   Raises and orders squads (squads.dm).
// - Sheriff (from hamlet): appointed by the fortress's leader. Judges crimes
//   (justice.dm).
// - Scholar (from hamlet): appointed by the fortress's leader. Studies questions in the
//   library and writes down the answers (libraries.dm).
// - Mayor (from village): elected by the living dwarves, and re-elected every
//   hour or when the mayor dies. The mayor leads the fortress in place of the
//   expedition leader: appoints the manager, messages every dwarf and issues
//   mandates.
// - Mandates: the mayor demands a number of one kind of crafted item within a
//   time limit. Items made count toward it. A mandate met or broken goes into
//   the chronicle.

/// How long a mayor election lasts.
#define MAYOR_ELECTION_TIME (3 MINUTES)
/// How long a mayor serves before the next election.
#define MAYOR_TERM (60 MINUTES)
/// How long to wait before trying again after an election nobody voted in.
#define MAYOR_RETRY_TIME (10 MINUTES)
/// How long the fortress has to meet a mandate.
#define MANDATE_TIME (20 MINUTES)
/// Most mandates in force at once.
#define MANDATE_MAX_ACTIVE 3

/datum/fortress_position
	/// One of the FORTRESS_POSITION_* defines.
	var/id
	var/datum/weakref/holder
	var/holder_key
	var/holder_name
	/// Actions the holder gets while in office.
	var/list/datum/action/actions = list()

/datum/fortress_position/proc/holder_mob()
	var/mob/living/M = holder?.resolve()
	return (M && M.stat != DEAD) ? M : null

/datum/mayor_election
	var/ends_at
	/// Voter key to candidate key.
	var/list/votes = list()
	/// Candidate key to weakref.
	var/list/candidates = list()
	var/list/datum/action/vote_actions = list()

/datum/fortress_mandate
	var/item_name
	var/item_path
	var/needed
	var/made = 0
	var/issuer_name
	var/deadline

/datum/fortress_state
	/// Position id to /datum/fortress_position.
	var/list/positions = list()
	var/datum/mayor_election/election
	/// When the next mayor election may start.
	var/next_election_time = 0
	/// Mandates in force.
	var/list/datum/fortress_mandate/mandates = list()

/// Which title each position needs.
/datum/fortress_state/proc/position_titles()
	return list(FORTRESS_POSITION_BROKER = FORTRESS_TITLE_OUTPOST, FORTRESS_POSITION_COMMANDER = FORTRESS_TITLE_OUTPOST, FORTRESS_POSITION_MANAGER = FORTRESS_TITLE_HAMLET, FORTRESS_POSITION_SHERIFF = FORTRESS_TITLE_HAMLET, FORTRESS_POSITION_DOCTOR = FORTRESS_TITLE_HAMLET, FORTRESS_POSITION_SCHOLAR = FORTRESS_TITLE_HAMLET, FORTRESS_POSITION_MAYOR = FORTRESS_TITLE_VILLAGE)

/datum/fortress_state/proc/position_holder(id)
	var/datum/fortress_position/P = positions[id]
	return P?.holder_mob()

/datum/fortress_state/proc/holds_position(mob/M, id)
	var/datum/fortress_position/P = positions[id]
	return P && P.holder_key == fortress_member_key(M) && P.holder_mob()

/// TRUE when M is an unplayed / AI-run (or asleep unclaimed) dwarf.
/proc/fortress_position_is_npc(mob/living/M)
	if(!istype(M, /mob/living/carbon/human) || M.client || ps13_discord_mob_played(M))
		return FALSE
	var/mob/living/carbon/human/H = M
	return istype(H.ai_controller, /datum/ai_controller/dwarf) || HAS_TRAIT_FROM(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)

/// TRUE when position id is currently held by an unplayed / AI-run dwarf.
/datum/fortress_state/proc/position_held_by_npc(id)
	var/mob/living/holder = position_holder(id)
	return holder && fortress_position_is_npc(holder)

/// Who leads the fortress: a living mayor, or else the expedition leader.
/// While an unplayed dwarf holds mayor, the expedition leader keeps leadership rights.
/datum/fortress_state/proc/is_leader(mob/M)
	var/mob/living/mayor = position_holder(FORTRESS_POSITION_MAYOR)
	if(mayor)
		if(holds_position(M, FORTRESS_POSITION_MAYOR))
			return TRUE
		return fortress_position_is_npc(mayor) && is_expedition_leader(M)
	return is_expedition_leader(M) || is_acting_leader(M)

/// TRUE for the unplayed dwarf who speaks for the others while nobody leads the fortress
/// (dwarf_ai/overseer/overseer_trade.dm). It takes no right from players: leader_alive() stays FALSE.
/datum/fortress_state/proc/is_acting_leader(mob/M)
	return M && overseer?.acting_leader && overseer.acting_leader.resolve() == M && fortress_position_is_npc(M) && !leader_alive()

/// TRUE when the fortress has a living leader.
/datum/fortress_state/proc/leader_alive()
	return position_holder(FORTRESS_POSITION_MAYOR) || expedition_leader_alive()

/// Gives a position to a dwarf, or empties it when M is null. Quiet skips the
/// chronicle line and the message, for a position restored from the save.
/datum/fortress_state/proc/set_position(id, mob/living/M, quiet = FALSE)
	var/datum/fortress_position/P = positions[id]
	if(!P)
		P = new
		P.id = id
		positions[id] = P
	var/mob/living/old = P.holder?.resolve()
	if(old)
		for(var/datum/action/A as anything in P.actions)
			A.Remove(old)
	QDEL_LIST(P.actions)
	P.holder = null
	P.holder_key = null
	P.holder_name = null
	if(old)
		var/still_holds = FALSE
		for(var/other_id in positions)
			if(holds_position(old, other_id))
				still_holds = TRUE
				break
		if(!still_holds)
			UnregisterSignal(old, COMSIG_PARENT_EXAMINE)
	if(!M)
		return
	if(id == FORTRESS_POSITION_MAYOR)
		var/datum/fortress_position/manager = positions[FORTRESS_POSITION_MANAGER]
		if(manager?.holder_key == fortress_member_key(M))
			set_position(FORTRESS_POSITION_MANAGER, null)
		var/datum/fortress_position/broker = positions[FORTRESS_POSITION_BROKER]
		if(broker?.holder_key == fortress_member_key(M))
			set_position(FORTRESS_POSITION_BROKER, null)
		var/datum/fortress_position/sheriff = positions[FORTRESS_POSITION_SHERIFF]
		if(sheriff?.holder_key == fortress_member_key(M))
			set_position(FORTRESS_POSITION_SHERIFF, null)
	P.holder = WEAKREF(M)
	P.holder_key = fortress_member_key(M)
	P.holder_name = M.real_name
	RegisterSignal(M, COMSIG_PARENT_EXAMINE, PROC_REF(on_holder_examine), override = TRUE)
	if(id == FORTRESS_POSITION_MAYOR)
		P.actions += new /datum/action/send_message_to_dwarves
		P.actions += new /datum/action/fortress_appoint
		P.actions += new /datum/action/fortress_mandate
	for(var/datum/action/A as anything in P.actions)
		A.Grant(M)
	if(quiet)
		return
	add_chronicle("[M.real_name] became the fortress's [id].")
	to_chat(M, span_boldnotice("You are now the fortress's [id]. [position_duties(id)]"))

/datum/fortress_state/proc/position_duties(id)
	switch(id)
		if(FORTRESS_POSITION_MANAGER)
			return "Post work orders on the job board and check them off when they are done."
		if(FORTRESS_POSITION_MAYOR)
			return "You lead the fortress: appoint its manager, sheriff, broker, chief medical dwarf and scholar, speak to every dwarf and issue mandates."
		if(FORTRESS_POSITION_COMMANDER)
			return "Raise squads in Squads (Fortress tab): pick their members, captains and uniforms, and give them orders."
		if(FORTRESS_POSITION_SHERIFF)
			return "Judge the fortress's cases in Justice (Fortress tab): convict a suspect or dismiss the case, and see that convicts serve their time in chains."
		if(FORTRESS_POSITION_DOCTOR)
			return "Run the hospital: put the hurt in hospital beds and tend them. You tend as if two levels better, and patients you tend feel looked after."
		if(FORTRESS_POSITION_SCHOLAR)
			return "Ponder (Character tab) in the library to answer the question the fortress studies, then write the answer in a blank quire. Its treatise teaches more than a manual."
		if(FORTRESS_POSITION_BROKER)
			return "Trade with caravans at the trade depot. The better your appraisal, the better you know what goods are worth."
	return ""

/datum/fortress_state/proc/on_holder_examine(mob/living/source, mob/user, list/examine_list)
	SIGNAL_HANDLER
	var/list/held = list()
	for(var/id in positions)
		if(holds_position(source, id))
			held += id
	if(held.len)
		examine_list += span_notice("[source.p_they(TRUE)] [source.p_are()] the fortress's [english_list(held)].")

// ---- appointing --------------------------------------------------------------

/// Positions the leader may appoint now.
/datum/fortress_state/proc/appointable_positions()
	. = list()
	var/list/needs = position_titles()
	for(var/id in needs)
		if(id != FORTRESS_POSITION_MAYOR && title >= needs[id])
			. += id

/// Appoints target (any living dwarf, player or AI, or null to vacate) to position id.
/datum/fortress_state/proc/appoint_position(mob/living/user, id, mob/living/target)
	if(!user || user.stat != CONSCIOUS || !is_leader(user))
		return FALSE
	if(!(id in appointable_positions()))
		return FALSE
	if(target)
		if(QDELETED(target) || target.stat == DEAD || spared_as_child(target) || !(target in GLOB.dwarf_list))
			return FALSE
	set_position(id, target)
	return TRUE

/// TRUE when a conscious player dwarf may take over an unlocked position held by an AI dwarf.
/datum/fortress_state/proc/can_take_over_position(mob/living/user, id)
	if(!ishuman(user) || user.stat != CONSCIOUS || !(user in GLOB.dwarf_list))
		return FALSE
	if(fortress_position_is_npc(user))
		return FALSE
	var/list/needs = position_titles()
	if(!(id in needs) || title < needs[id])
		return FALSE
	if(holds_position(user, id))
		return FALSE
	return !!position_held_by_npc(id)

/// Transfers an AI-held position to the player dwarf user.
/datum/fortress_state/proc/take_over_position(mob/living/user, id)
	if(!can_take_over_position(user, id))
		return FALSE
	set_position(id, user)
	return TRUE

/datum/action/fortress_appoint
	name = "Appoint fortress positions"
	button_icon_state = "message"

/datum/action/fortress_appoint/Trigger()
	. = ..()
	if(!.)
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort.is_leader(owner))
		return FALSE
	return open_fortress_window(owner, "nobles")

// ---- mayor elections ---------------------------------------------------------

/datum/fortress_state/proc/needs_election()
	if(election || title < FORTRESS_TITLE_VILLAGE || world.time < next_election_time)
		return FALSE
	return TRUE

/// Empties the positions of dwarves who have died, and lets an AI manager confirm
/// finished job-board orders. A dead mayor calls an election.
/datum/fortress_state/proc/check_positions()
	for(var/id in positions)
		var/datum/fortress_position/P = positions[id]
		if(P.holder_key && !P.holder_mob())
			add_chronicle("[P.holder_name] is no longer the fortress's [id].")
			set_position(id, null)
			if(id == FORTRESS_POSITION_MAYOR)
				next_election_time = world.time
	// An AI manager confirms finished orders waiting for a check-off.
	var/mob/living/manager = position_holder(FORTRESS_POSITION_MANAGER)
	if(manager && fortress_position_is_npc(manager))
		for(var/oid in orders)
			var/datum/job_order/order = orders[oid]
			if(order.state == JOB_ORDER_CHECK)
				confirm_order(manager, order)

/datum/fortress_state/proc/start_election()
	election = new
	election.ends_at = world.time + MAYOR_ELECTION_TIME
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat == DEAD || H.is_child())
			continue
		election.candidates[fortress_member_key(H)] = WEAKREF(H)
		if(H.client || ps13_discord_mob_played(H))
			var/datum/action/fortress_vote/A = new
			A.Grant(H)
			election.vote_actions += A
			to_chat(H, span_boldnotice("The fortress is electing a mayor. Use Vote for mayor within [DisplayTimeText(MAYOR_ELECTION_TIME)]."))

/// Records a vote. Each voter has one vote and may change it.
/datum/fortress_state/proc/cast_vote(mob/voter, mob/candidate)
	if(!election || !voter || voter.stat == DEAD || !candidate || QDELETED(candidate) || candidate.stat == DEAD)
		return FALSE
	var/candidate_key = fortress_member_key(candidate)
	if(!election.candidates[candidate_key])
		return FALSE
	election.votes[fortress_member_key(voter)] = candidate_key
	return TRUE

/// Dwarves without a player vote for the player's dwarf they like best, falling back to
/// an AI friend when no player candidate has a bond.
/datum/fortress_state/proc/cast_ai_votes()
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != CONSCIOUS || H.client || H.is_child() || !istype(H.ai_controller, /datum/ai_controller/dwarf) || election.votes[fortress_member_key(H)])
			continue
		var/mob/living/fav_player
		var/most_player = 0
		var/mob/living/fav_npc
		var/most_npc = 0
		for(var/candidate_key in election.candidates)
			var/datum/weakref/ref = election.candidates[candidate_key]
			var/mob/living/M = ref?.resolve()
			if(!M || M.stat == DEAD || M == H || has_grudge(H.real_name, M.real_name))
				continue
			var/bond = bond_between(H.real_name, M.real_name)
			if(bond <= 0)
				continue
			if(!fortress_position_is_npc(M))
				if(bond > most_player)
					most_player = bond
					fav_player = M
			else if(bond > most_npc)
				most_npc = bond
				fav_npc = M
		var/mob/living/favourite = fav_player || fav_npc
		if(favourite)
			cast_vote(H, favourite)

/// Counts the votes and seats the winner. A tie is settled by lot.
/datum/fortress_state/proc/finish_election()
	if(!election)
		return null
	cast_ai_votes()
	var/list/tally = list()
	for(var/voter in election.votes)
		var/candidate_key = election.votes[voter]
		tally[candidate_key] = (tally[candidate_key] || 0) + 1
	var/best = 0
	var/list/leaders = list()
	for(var/candidate_key in tally)
		var/datum/weakref/ref = election.candidates[candidate_key]
		var/mob/living/M = ref?.resolve()
		if(!M || M.stat == DEAD)
			continue
		if(tally[candidate_key] > best)
			best = tally[candidate_key]
			leaders = list(M)
		else if(tally[candidate_key] == best)
			leaders += M
	QDEL_LIST(election.vote_actions)
	QDEL_NULL(election)
	if(!leaders.len)
		next_election_time = world.time + MAYOR_RETRY_TIME
		return null
	var/mob/living/winner = pick(leaders)
	set_position(FORTRESS_POSITION_MAYOR, winner)
	next_election_time = world.time + MAYOR_TERM
	for(var/mob/M in GLOB.dwarf_list)
		to_chat(M, span_boldnotice("[winner.real_name] has been elected mayor with [best] vote[best == 1 ? "" : "s"]."))
	return winner

/datum/action/fortress_vote
	name = "Vote for mayor"
	button_icon_state = "message"

/datum/action/fortress_vote/Trigger()
	. = ..()
	if(!.)
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort.election)
		return FALSE
	return open_fortress_window(owner, "nobles")

/// The election as the Nobles page shows it to user, or null.
/datum/fortress_state/proc/election_data(mob/user)
	if(!election)
		return null
	var/list/candidates = list()
	for(var/key in election.candidates)
		var/datum/weakref/ref = election.candidates[key]
		var/mob/living/M = ref?.resolve()
		if(M && M.stat != DEAD)
			candidates += list(list("key" = key, "name" = M.real_name, "is_npc" = fortress_position_is_npc(M)))
	return list("candidates" = candidates, "mine" = election.votes[fortress_member_key(user)],
		"time_left" = DisplayTimeText(max(election.ends_at - world.time, 0), 1))

// ---- mandates ----------------------------------------------------------------

/// Crafted things a mandate can ask for: name to result path.
/datum/fortress_state/proc/mandate_choices()
	var/static/list/choices
	if(!choices)
		choices = list()
		for(var/datum/crafter_recipe/R as anything in subtypesof(/datum/crafter_recipe))
			var/result = initial(R.result)
			var/recipe_name = initial(R.name)
			if(result && recipe_name && !choices[recipe_name] && !initial(R.out_of_scraps))
				choices[recipe_name] = result
		sortTim(choices, GLOBAL_PROC_REF(cmp_text_asc))
	return choices

/datum/fortress_state/proc/issue_mandate(mob/issuer, item_name, item_path, needed)
	if(mandates.len >= MANDATE_MAX_ACTIVE || !item_path || !isnum(needed) || needed < 1)
		return null
	needed = clamp(round(needed), 1, 10)
	var/datum/fortress_mandate/mandate = new
	mandate.item_name = item_name
	mandate.item_path = item_path
	mandate.needed = needed
	mandate.issuer_name = issuer.real_name
	mandate.deadline = world.time + MANDATE_TIME
	mandates += mandate
	var/text = "[issuer.real_name] has issued a mandate: make [needed] [item_name] within [DisplayTimeText(MANDATE_TIME)]."
	for(var/mob/M in GLOB.dwarf_list)
		to_chat(M, span_boldnotice(text))
	return mandate

/// Counts a newly made item toward any mandate that asks for it.
/datum/fortress_state/proc/on_item_made(obj/O)
	note_first_step_atom(O)
	overseer?.note_made(O)
	count_workshop_orders(O)
	for(var/datum/fortress_mandate/mandate as anything in mandates)
		if(!istype(O, mandate.item_path))
			continue
		var/amount = 1
		if(isstack(O))
			var/obj/item/stack/S = O
			amount = S.amount
		mandate.made += amount
		if(mandate.made >= mandate.needed)
			mandates -= mandate
			add_chronicle("The mandate for [mandate.needed] [mandate.item_name] from [mandate.issuer_name] was met.")
			for(var/mob/M in GLOB.dwarf_list)
				to_chat(M, span_notice("The mandate for [mandate.needed] [mandate.item_name] has been met."))
			on_mandate_met(mandate)
		return

/// Breaks the mandates whose time has run out.
/datum/fortress_state/proc/check_mandates()
	for(var/datum/fortress_mandate/mandate as anything in mandates)
		if(world.time < mandate.deadline)
			continue
		mandates -= mandate
		add_chronicle("The mandate for [mandate.needed] [mandate.item_name] from [mandate.issuer_name] was broken, with [mandate.made] made.")
		for(var/mob/M in GLOB.dwarf_list)
			to_chat(M, span_warning("The mandate for [mandate.needed] [mandate.item_name] was not met in time."))
		on_mandate_broken(mandate)

/// Called when a mandate is met: every dwarf feels better for it.
/datum/fortress_state/proc/on_mandate_met(datum/fortress_mandate/mandate)
	give_fortress_relief("mandate_met", /datum/mood_event/mandate_met)

/// Called when a mandate is broken: reports a noble disobedience case and upsets the mayor.
/datum/fortress_state/proc/on_mandate_broken(datum/fortress_mandate/mandate)
	if(!mandate)
		return
	var/mob/living/mayor = position_holder(FORTRESS_POSITION_MAYOR)
	var/issuer = mandate.issuer_name || mayor?.real_name || "the noble"
	var/details = "Mandate broken: [mandate.made] of [mandate.needed] [mandate.item_name] from [issuer] made in time."
	open_case("disobeying a noble", issuer, null, list(issuer), details)
	if(mayor)
		SEND_SIGNAL(mayor, COMSIG_ADD_MOOD_EVENT, "mandate_broken", /datum/mood_event/mandate_broken)

/datum/action/fortress_mandate
	name = "Issue a mandate"
	button_icon_state = "message"

/datum/action/fortress_mandate/Trigger()
	. = ..()
	if(!.)
		return FALSE
	return !!GLOB.fortress.ask_mandate(owner)

/// Asks the mayor what the fortress must make, and how many of it.
/datum/fortress_state/proc/ask_mandate(mob/mayor)
	if(!holds_position(mayor, FORTRESS_POSITION_MAYOR))
		return null
	if(mandates.len >= MANDATE_MAX_ACTIVE)
		to_chat(mayor, span_warning("There are already [MANDATE_MAX_ACTIVE] mandates in force."))
		return null
	var/list/choices = mandate_choices()
	var/list/lines = list()
	for(var/name in choices)
		lines += list(pick_line(name, name, picture = thing_picture(choices[name])))
	var/item_name = pick_one(mayor, "Mandate", "What must the fortress make?", lines)
	if(!item_name || QDELETED(mayor) || mayor.stat != CONSCIOUS || !holds_position(mayor, FORTRESS_POSITION_MAYOR))
		return null
	var/needed = tgui_input_number(mayor, "How many?", "Mandate", 3, 10, 1)
	if(!needed || QDELETED(mayor) || mayor.stat != CONSCIOUS || !holds_position(mayor, FORTRESS_POSITION_MAYOR))
		return null
	return issue_mandate(mayor, item_name, choices[item_name], needed)

/// Lines about positions and mandates, for the Appraise action.
/datum/fortress_state/proc/positions_words()
	var/list/parts = list()
	for(var/id in positions)
		var/datum/fortress_position/P = positions[id]
		if(P.holder_mob())
			parts += "[P.holder_name] is the [id]."
	for(var/datum/fortress_mandate/mandate as anything in mandates)
		parts += "Mandate: [mandate.made] of [mandate.needed] [mandate.item_name], [DisplayTimeText(max(mandate.deadline - world.time, 0), 1)] left."
	return parts.Join(" ")

#undef MAYOR_ELECTION_TIME
#undef MAYOR_TERM
#undef MAYOR_RETRY_TIME
#undef MANDATE_TIME
#undef MANDATE_MAX_ACTIVE
