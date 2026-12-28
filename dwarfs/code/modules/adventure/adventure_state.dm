// A running adventure (the slot side of Adventure Mode).
//
// An adventure is a fortress slot whose site carries an "adventure" block
// (adventure_store.dm writes it): the place the party has come to, the party itself,
// their quests and purse. GLOB.adventure keeps it while the world runs.
//
// - At round start the place is built (adventure_places.dm) and the party stands at its
//   edge: a saved body where it was last seen if the world only slept, or all of them
//   together at the edge of a new place.
// - The party, its companions and animals (adventure_animals.dm), quests and purse are saved in
//   adventure.json beside the world save, never with the place's own dwarves.
// - Party members nobody plays, and hired companions, follow and fight under the
//   scripted companion AI (adventure_people.dm).
// - The leader ends the visit from the Adventure Log: the world saves, everyone goes
//   back to the lobby, and the leader picks the next place on the world map.
// - A dead adventurer is dead. Its player may make another in the lobby, who joins at
//   the next place. When nobody is left the adventure is over.
//
// The fortress's own systems (wealth, migrants, caravans, raids, moods, nobles) stay
// off in an adventure; tick() runs the few a traveller needs.

/// How far a party member may be from the leader when the party sets out.
#define ADVENTURE_GATHER_RANGE 12
/// Foes this near stop a party from setting out.
#define ADVENTURE_FOE_RANGE 14
#define ADVENTURE_LEAVE_WARNING (10 SECONDS)
#define ADVENTURE_SAVE "data/world_save/current/adventure.json"

/// The running adventure, or null in a fortress.
GLOBAL_DATUM(adventure, /datum/adventure_state)

/datum/embark_site
	/// The adventure this slot runs, as the lobby wrote it, or null for a fortress.
	var/list/adventure

/datum/fortress_state
	/// What the party has made of this place: list("built", "met", "cleared", "foes" = kind
	/// to number left, "fallen" = where the others lie, "residents" = list, "centre" =
	/// list(x, y), "plan" = where everything is (adventure_ground.dm), "clock" = the hour).
	/// Saved with the place.
	var/list/adventure_place

/datum/adventure_state
	/// Rises with every place the party goes to, so a save of another place is never mixed up.
	var/visit = 0
	/// The place: list("kind", "name", "race", "civ", "beast", "beast_kind", "text", ...).
	var/list/place = list()
	/// The leader's ckey.
	var/leader
	/// ckey = saved body record, or list("sheet" = sheet) for one who has not set foot here yet.
	var/list/party = list()
	/// ckey = body, for everyone who stands in this world.
	var/list/bodies = list()
	/// Bodies of hired companions.
	var/list/companions = list()
	var/list/quests = list()
	/// Quests people here have to give.
	var/list/offers = list()
	/// What people here tell of the lands around.
	var/list/rumours = list()
	var/coin = 0
	var/renown = 0
	/// Set while the world saves for the road: the lobby opens the travel map.
	var/leaving = FALSE
	/// Nobody is left.
	var/over = FALSE
	/// People of the party who died or settled down here: list("key", "name", "race", "gender", "trade", "how").
	var/list/lost = list()
	/// Lines for the world's history told in this place.
	var/list/deeds = list()
	/// Living foes of this place, and the bodies of the others.
	var/list/foes = list()
	var/list/fallen = list()
	/// Where the party came in.
	var/turf/arrival
	/// The middle of the place.
	var/turf/centre

/// Checks an "adventure" block. Returns null, or what is wrong.
/proc/adventure_check(list/data)
	if(!islist(data))
		return "must be an object"
	if(!isnum(data["visit"]) || !islist(data["place"]) || !istext(data["place"]["kind"]))
		return "needs a visit and a place"
	for(var/key in list("party", "companions", "quests", "offers", "rumours"))
		if(!islist(data[key]))
			return "[key] must be a list"
	for(var/key in data["party"])
		if(!istext(key) || ckey(key) != key || !islist(data["party"][key]))
			return "party entries must be ckeys with a character"
	return null

/// Reads the lobby's block, then what a save of this very visit adds to it.
/datum/adventure_state/proc/load(list/data, owner, list/saved)
	leader = owner
	place = data["place"]
	offers = data["offers"]
	rumours = data["rumours"]
	visit = data["visit"]
	if(islist(saved) && saved["visit"] == visit)
		lost = islist(saved["lost"]) ? saved["lost"] : list()
		deeds = islist(saved["deeds"]) ? saved["deeds"] : list()
		// Somebody who joined the party since the save still comes along.
		var/list/newcomers = list()
		for(var/key in data["party"])
			if(!saved["party"][key])
				newcomers[key] = data["party"][key]
		for(var/list/entry in lost)
			newcomers -= entry["key"]
		data = saved
		for(var/key in newcomers)
			data["party"][key] = newcomers[key]
	for(var/name in list("party", "quests"))
		if(islist(data[name]))
			vars[name] = data[name]
	companions = list()
	animal_records = islist(data["animals"]) ? data["animals"] : list()
	coin = isnum(data["coin"]) ? data["coin"] : 0
	renown = isnum(data["renown"]) ? data["renown"] : 0
	return data["companions"]

/// What adventure.json keeps.
/datum/adventure_state/proc/save_data()
	var/list/party_data = list()
	for(var/key in party)
		var/mob/living/carbon/human/H = bodies[key]
		party_data[key] = H ? SSworld_save.save_dwarf(H) : party[key]
	var/list/companion_data = list()
	for(var/mob/living/carbon/human/H as anything in companions)
		if(!QDELETED(H) && H.stat != DEAD)
			companion_data += list(SSworld_save.save_dwarf(H))
	for(var/mob/living/carbon/human/H as anything in charges)
		if(!QDELETED(H) && H.stat != DEAD)
			var/list/record = SSworld_save.save_dwarf(H)
			record["charge"] = H.adventure_charge
			companion_data += list(record)
	return list(
		"visit" = visit,
		"stamp" = md5("[world.realtime]-[world.time]-[rand(1, 1000000)]"),
		"party" = party_data,
		"companions" = companion_data,
		"animals" = save_animals(),
		"quests" = quests,
		"coin" = coin,
		"renown" = renown,
		"minutes" = GLOB.fortress.caravan_minutes,
		"leaving" = leaving,
		"over" = over,
		"lost" = lost,
		"deeds" = deeds,
		"cleared" = is_cleared() ? TRUE : FALSE)

/// Round start in an adventure's slot, in place of a fortress's wagon.
/proc/adventure_started()
	var/datum/embark_site/site = embark_site()
	var/datum/adventure_state/A = new
	var/list/saved
	if(CONFIG_GET(flag/persistent_world) && fexists(ADVENTURE_SAVE))
		saved = json_decode(file2text(ADVENTURE_SAVE))
		if(!islist(saved) || saved["visit"] != site.adventure["visit"])
			saved = null
	var/list/companion_records = A.load(site.adventure, site.owner, saved)
	GLOB.adventure = A
	GLOB.fortress.embarked = TRUE // no wagon, and nothing to reclaim
	if(!saved && isnum(site.adventure["minutes"]))
		GLOB.fortress.caravan_minutes = max(GLOB.fortress.caravan_minutes, site.adventure["minutes"])
	A.arrive()
	for(var/key in A.party)
		A.place_member(key, !!saved)
	for(var/list/record in companion_records)
		A.place_companion(record, !!saved)
	A.settle_charges()
	A.place_animals(!!saved)
	if(!saved)
		A.stock_pen()
	A.size_beast()
	if(!saved)
		A.story("The party comes to [A.place["text"]].")
	log_world("Adventure: visit [A.visit], [A.place["kind"]] [A.place["name"]], [length(A.party)] in the party.")

/// Tells the party something worth remembering, in the Story tab.
/datum/adventure_state/proc/story(text, deed = FALSE)
	GLOB.fortress.add_chronicle(text)
	if(deed)
		deeds += text
	for(var/key in bodies)
		var/mob/living/carbon/human/H = bodies[key]
		if(H?.client)
			to_chat(H, span_boldnotice(text), type = MESSAGE_TYPE_STORY)

// ---- the party -----------------------------------------------------------------

/// A free spot on the ground near where the party came in.
/datum/adventure_state/proc/arrival_spot()
	var/list/spots = list()
	for(var/turf/T in range(3, arrival))
		if(isopenturf(T) && !istype(T, /turf/open/water) && !T.is_blocked_turf(storey = 0))
			spots += T
	return length(spots) ? pick(spots) : arrival

/// Puts a party member in the world: the saved body, or a new one from the sheet.
/// keep_place leaves a saved body where it was.
/datum/adventure_state/proc/place_member(key, keep_place = FALSE)
	var/list/record = party[key]
	var/mob/living/carbon/human/H
	if(islist(record["sheet"]))
		H = adventurer_make_body(record["sheet"], key, arrival_spot())
	else
		H = load_body(record, keep_place)
	if(!H)
		return null
	H.fortress_owner = key
	bodies[key] = H
	adventure_teach_tongues(H)
	RegisterSignal(H, COMSIG_LIVING_DEATH, PROC_REF(on_member_death))
	RegisterSignal(H, COMSIG_MOB_SAY, PROC_REF(on_member_say))
	return H

/// What a traveller has to tell is heard at a town's well.
/datum/adventure_state/proc/on_member_say(mob/living/carbon/human/H, list/speech_args)
	SIGNAL_HANDLER
	if(town && length(splittext(speech_args[SPEECH_MESSAGE], " ")) >= 3)
		town.hear(H)

/datum/adventure_state/proc/load_body(list/record, keep_place)
	if(!keep_place)
		var/turf/spot = arrival_spot()
		record["x"] = spot.x
		record["y"] = spot.y
		record["z"] = spot.z
		record["storey"] = 0
	var/mob/living/carbon/human/H = SSworld_save.load_dwarf(record)
	if(!H)
		return null
	H.adventurer = TRUE
	GLOB.dwarf_list |= H
	return H

/datum/adventure_state/proc/place_companion(list/record, keep_place = FALSE)
	var/mob/living/carbon/human/H = load_body(record, keep_place)
	if(H && record["charge"])
		add_charge(H, record["charge"])
	else if(H)
		add_companion(H)
	return H

/// H, a body in this world, follows the party from now on.
/datum/adventure_state/proc/add_companion(mob/living/carbon/human/H)
	H.adventurer = TRUE
	H.adventure_role = null
	adventure_teach_tongues(H)
	GLOB.dwarf_list -= H
	companions |= H
	RegisterSignal(H, COMSIG_LIVING_DEATH, PROC_REF(on_companion_death), override = TRUE)
	adventure_ai_take(H, /datum/ai_controller/dwarf/companion)

/// A player who joined the party while it was already here (the lobby says so).
/datum/adventure_state/proc/welcome(key, list/record)
	if(party[key] || !islist(record))
		return FALSE
	for(var/list/entry in lost)
		if(entry["key"] == key)
			return FALSE
	party[key] = record
	var/mob/living/carbon/human/H = place_member(key)
	if(!H)
		return FALSE
	// Until the player is in, they walk up to the party by themselves.
	if(!H.client)
		adventure_ai_take(H, /datum/ai_controller/dwarf/companion)
	story("[H.real_name] comes up the road and joins the party.")
	return TRUE

/// Why key can't enter this adventure now, or null.
/datum/adventure_state/proc/join_refusal(key)
	var/mob/living/carbon/human/H = bodies[key]
	if(H && H.stat != DEAD)
		return null
	for(var/list/entry in lost)
		if(entry["key"] == key)
			return entry["how"] == "retired" ? "[entry["name"]] has settled down here. Make a new adventurer in the lobby to go on." : "[entry["name"]] is dead. Make a new adventurer in the lobby; they join the party at the next place."
	return "You have no adventurer in this party."

/datum/adventure_state/proc/on_member_death(mob/living/carbon/human/H)
	SIGNAL_HANDLER
	var/key = H.fortress_owner
	if(!party[key])
		return
	UnregisterSignal(H, COMSIG_LIVING_DEATH)
	lose_member(key, H, "died")
	INVOKE_ASYNC(src, PROC_REF(story), "[H.real_name] died at [place["name"]].", TRUE)

/datum/adventure_state/proc/on_companion_death(mob/living/carbon/human/H)
	SIGNAL_HANDLER
	companions -= H
	GLOB.dwarf_list |= H // the body is saved where it fell
	INVOKE_ASYNC(src, PROC_REF(story), "[H.real_name] died fighting for the party at [place["name"]].")

/datum/adventure_state/proc/lose_member(key, mob/living/carbon/human/H, how)
	lost += list(list("key" = key, "name" = H.real_name, "race" = adventure_race_of(H), "gender" = H.gender, "trade" = H.fortress_profession, "how" = how))
	party -= key
	bodies -= key

/// Living members of the party.
/datum/adventure_state/proc/living_members()
	. = list()
	for(var/key in bodies)
		var/mob/living/carbon/human/H = bodies[key]
		if(!QDELETED(H) && H.stat != DEAD)
			. += H

/// Every half minute, in place of the fortress's own checks (SSfortress).
/datum/adventure_state/proc/tick()
	var/datum/fortress_state/fort = GLOB.fortress
	var/playing = fort.anyone_playing()
	if(playing)
		fort.caravan_minutes += 0.5
	fort.check_skill_rust()
	fort.check_needs()
	fort.check_season()
	fort.check_weather()
	fort.check_evil_land()
	fort.check_cave_adaptation()
	fort.check_food_decay()
	if(place["kind"] == "fortress")
		keep_house()
	fort.check_dwarf_ai()
	if(playing)
		for(var/mob/living/carbon/human/H as anything in living_members())
			if(!H.client && !adventure_ai_running(H))
				adventure_ai_take(H, /datum/ai_controller/dwarf/companion)
	check_cleared()
	// Nobody is left: the last save tells the lobby, and the world stops.
	if(over)
		leave_world("The adventure is over")
	else if(!length(party))
		over = TRUE
		story("The adventure ends at [place["name"]].", TRUE)

/// What a visited fortress needs besides: its dwarves go on with their orders, meet in the
/// tavern and mind their animals while guests are there. Sieges, caravans, elections and
/// the like wait for its own players.
/datum/adventure_state/proc/keep_house()
	var/datum/fortress_state/fort = GLOB.fortress
	fort.check_engravings()
	fort.tick_work_orders()
	fort.check_animals()
	fort.check_locations()
	fort.check_relationships()

// ---- setting out ---------------------------------------------------------------

/// The one who may decide for the party: the leader, or anybody while the leader has
/// no living adventurer here.
/datum/adventure_state/proc/may_lead(mob/living/carbon/human/H)
	var/key = H?.ckey
	if(!key || !party[key])
		return FALSE
	return key == leader || !party[leader]

/// Why the party can't set out now, or null.
/datum/adventure_state/proc/set_out_refusal(mob/living/carbon/human/H)
	if(leaving || over)
		return "The party is already on its way."
	if(!may_lead(H))
		return "Only the leader decides when the party sets out."
	if(H.stat != CONSCIOUS)
		return "You are in no state to travel."
	if(!is_on_surface(H))
		return "Climb back to the surface first."
	for(var/mob/living/carbon/human/member as anything in living_members())
		if(!member.client)
			continue // the AI brings the others along
		if(get_dist(member, H) > ADVENTURE_GATHER_RANGE || member.z != H.z || !same_storey(member, H))
			return "[member.real_name] is too far away. Gather the party first."
		var/mob/living/foe = dwarf_ai_threat(member, ADVENTURE_FOE_RANGE)
		if(foe)
			return "Not with [foe] about."
	return null

/datum/adventure_state/proc/set_out(mob/living/carbon/human/H)
	var/refusal = set_out_refusal(H)
	if(refusal)
		to_chat(H, span_warning(refusal))
		return FALSE
	leaving = TRUE
	if(leave_world("[H.real_name] leads the party back to the road") != "ok")
		leaving = FALSE
		to_chat(H, span_warning("The world is saving. Try again in a moment."))
		return FALSE
	paid_for_quiet()
	return TRUE

/// Saves the world, sends everyone to the lobby and stops. Returns lobby_stop()'s answer.
/datum/adventure_state/proc/leave_world(why)
	return GLOB.host_lifecycle.lobby_stop(FALSE, "[why]. You go back to the lobby in [DisplayTimeText(ADVENTURE_LEAVE_WARNING)].", ADVENTURE_LEAVE_WARNING, "adventure")

/// The stop was called off, so the party is still here.
/datum/adventure_state/proc/stay()
	leaving = FALSE

// ---- settling down ---------------------------------------------------------------

/// Settlements at peace are the only places to buy, talk and settle down in.
/datum/adventure_state/proc/is_settlement()
	return !!place["peaceful"]

/// H's player ends their adventurer's travels here: the adventurer stays as one of
/// the people of the place, for whoever comes by later.
/datum/adventure_state/proc/retire(mob/living/carbon/human/H)
	var/key = H.fortress_owner
	if(!party[key] || H.stat != CONSCIOUS || !is_settlement() || leaving || over)
		return FALSE
	UnregisterSignal(H, COMSIG_LIVING_DEATH)
	lose_member(key, H, "retired")
	story("[H.real_name] gave up the road and settled down in [place["name"]].", TRUE)
	var/list/resident = list("name" = H.real_name, "race" = adventure_race_of(H), "gender" = H.gender, "role" = "retired adventurer")
	var/turf/T = get_turf(H)
	var/client/C = H.client
	var/mob/dead/observer/ghost = H.ghostize(FALSE)
	qdel(H)
	add_resident(resident, T)
	if(C && ghost)
		fortress_send_to_lobby(C, "[resident["name"]] lives on in [place["name"]]. You go back to the lobby.")
	return TRUE

// ---- hooks into the slot -----------------------------------------------------------

/// Puts an arriving player straight in their adventurer: there is no migrant to choose.
/mob/dead/new_player/proc/adventure_enter()
	set waitfor = FALSE
	if(!GLOB.adventure || GLOB.adventure.join_refusal(ckey))
		return
	sleep(1 SECONDS) // The client finishes logging in first.
	if(!QDELETED(src) && client && !spawning && SSticker?.IsRoundInProgress())
		AttemptLateSpawn()

/mob/dead/new_player/proc/adventure_join_refused()
	var/refusal = GLOB.adventure?.join_refusal(ckey)
	if(!refusal)
		return FALSE
	to_chat(src, span_warning(refusal))
	return TRUE

/datum/fortress_state/proc/adventure_save_record(list/record)
	if(!islist(adventure_place))
		return
	GLOB.adventure?.note_foes()
	if(GLOB.adventure?.leaving)
		GLOB.adventure.send_captives_home()
	record["adventure_place"] = adventure_place

/datum/fortress_state/proc/adventure_load_record(list/record)
	if(islist(record["adventure_place"]))
		adventure_place = record["adventure_place"]

/datum/controller/subsystem/world_save/proc/save_adventure(folder)
	if(GLOB.adventure)
		text2file(json_encode(GLOB.adventure.save_data()), "[folder]adventure.json")

#undef ADVENTURE_GATHER_RANGE
#undef ADVENTURE_FOE_RANGE
#undef ADVENTURE_LEAVE_WARNING
#undef ADVENTURE_SAVE
