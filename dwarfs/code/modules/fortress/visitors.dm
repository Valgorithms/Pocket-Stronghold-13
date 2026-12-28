// Tavern visitors (dwarf AI plan, phase 6), after Dwarf Fortress's visitors.
//
// Once the fortress has a furnished tavern (a tavern zone with a table, locations.dm),
// a performer or traveller from the home civilization or a trade partner at peace
// comes every VISITOR_INTERVAL minutes of play, unless the fortress is under attack.
// The visitor turns up in the tavern, performs there every half minute while any
// dwarf is in to watch, which cheers them, and leaves after VISITOR_STAY, or asks to stay
// for good (petitions.dm).
//
// A library with a few books brings scholars as well, who study there (libraries.dm). A museum with an
// artifact or a trophy on show brings sightseers (museums.dm).
//
// Visitors are not fortress dwarves: they never work, are not saved and leave when
// their stay is over.

/// Minutes of play between visitors.
#define VISITOR_INTERVAL 20
#define VISITOR_STAY (10 MINUTES)
/// Most visitors in the fortress at once.
#define VISITOR_MAX 2
/// The chance that the next one is a scholar, where both the tavern and the library draw visitors.
#define VISITOR_SCHOLAR_CHANCE 40
/// The chance that the next one is a sightseer, where there is a museum besides.
#define VISITOR_SIGHTSEER_CHANCE 35
/// How long a performance can be watched.
#define VISITOR_SHOW_TIME (12 SECONDS)
/// Minimum living dwarves before a visitor may spin a villainous plot.
#define VISITOR_INTRIGUE_MIN_POP 6
/// Minimum created wealth before a visitor may spin a villainous plot.
#define VISITOR_INTRIGUE_MIN_WEALTH 1000
/// Play minutes (caravan_minutes) between automatic intrigue triggers.
#define VISITOR_INTRIGUE_COOLDOWN 30
/// Percent chance per eligible performance for a visitor to trigger a plot.
#define VISITOR_INTRIGUE_CHANCE 20
/// Cap on simultaneous active plots started by visitors.
#define VISITOR_INTRIGUE_MAX_PLOTS 5

/mob/living/carbon/human
	/// For a tavern visitor: list("civ", "race", "kind", "leaves_at").
	var/list/visitor_info

/datum/fortress_state
	/// Play minutes (caravan_minutes) when the next visitor may come.
	var/next_visitor = VISITOR_INTERVAL
	/// Play minutes (caravan_minutes) when the next visitor plot may start.
	var/next_intrigue = 0
	/// Visitors in the fortress now.
	var/list/visitors = list()

/// The kinds of visitor, with what they do when they perform.
/proc/visitor_kinds()
	var/static/list/kinds = list(
		"poet" = "recites a poem about distant mountains",
		"bard" = "plays a lively tune on a lute",
		"dancer" = "dances a whirling dance between the tables",
		"storyteller" = "tells the tale of a great battle",
	)
	return kinds

/// Where visitors may come from: the home civilization and trade partners at peace,
/// as list("civ", "race") entries.
/datum/fortress_state/proc/visitor_sources()
	. = list()
	if(home && !home["at_war"])
		. += list(list("civ" = home["name"], "race" = "dwarf"))
	for(var/list/trader in fortress_traders())
		if(istext(trader["civ"]) && !(trader["civ"] in civ_wars))
			. += list(list("civ" = trader["civ"], "race" = trader["race"] || "human"))
	if(!length(.) && !home)
		. += list(list("civ" = caravan_civ_name(), "race" = "dwarf"))

/// The first furnished tavern, or null.
/datum/fortress_state/proc/fortress_tavern()
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind == FORTRESS_TAVERN && S.tavern_furnished())
			return S
	return null

/// Every half minute: visitors perform or leave, and a new one may come.
/datum/fortress_state/proc/check_visitors()
	for(var/mob/living/carbon/human/H as anything in visitors.Copy())
		if(QDELETED(H) || H.stat == DEAD)
			visitors -= H
		else if(visitor_waits_for_answer(H)) // petitions.dm
			visitor_perform(H)
		else if(world.time >= H.visitor_info["leaves_at"] && !visitor_asks_to_stay(H))
			visitor_leave(H)
		else
			visitor_perform(H)
	if(siege || length(visitors) >= VISITOR_MAX || caravan_minutes < next_visitor || !anyone_playing())
		return
	var/datum/stockpile/tavern = fortress_tavern()
	var/datum/stockpile/library = library_worth_a_visit()
	var/datum/stockpile/museum = museum_worth_a_visit()
	var/list/sources = visitor_sources()
	if((!tavern && !library && !museum) || !length(sources))
		return
	next_visitor = caravan_minutes + VISITOR_INTERVAL
	if(museum && ((!tavern && !library) || prob(VISITOR_SIGHTSEER_CHANCE)))
		visitor_arrive(pick(sources), museum, "sightseer")
	else if(library && (!tavern || prob(VISITOR_SCHOLAR_CHANCE)))
		visitor_arrive(pick(sources), library, "scholar")
	else
		visitor_arrive(pick(sources), tavern)

/// A visitor from source (list("civ", "race")) turns up in tavern, or in a library or museum. Returns the visitor.
/datum/fortress_state/proc/visitor_arrive(list/source, datum/stockpile/tavern, kind)
	var/list/spots = list()
	for(var/turf/T as anything in tavern.turfs())
		if(storey_floor_at(T, tavern.storey) && !T.is_blocked_turf(TRUE, storey = tavern.storey))
			spots += T
	var/turf/spot = length(spots) ? pick(spots) : tavern.turfs()[1]
	var/mob/living/carbon/human/H = new(spot)
	if(tavern.storey)
		H.set_storey(tavern.storey)
	adventure_set_race(H, source["race"])
	// A guest, not one of the fortress's dwarves.
	GLOB.dwarf_list -= H
	randomize_human(H)
	H.real_name = H.dna.species.random_name(H.gender, TRUE)
	H.name = H.real_name
	H.dna.real_name = H.real_name
	H.equipOutfit(/datum/outfit/dwarf)
	H.update_body()
	H.update_hair()
	H.update_body_parts()
	kind = kind || pick(visitor_kinds())
	H.visitor_info = list("civ" = source["civ"], "race" = source["race"], "kind" = kind, "leaves_at" = world.time + VISITOR_STAY)
	if(kind == "bard")
		H.put_in_hands(new /obj/item/lute(H))
	visitors += H
	var/text = "[H.real_name], a travelling [kind] from [source["civ"]], has come to [tavern.name]."
	add_chronicle(text)
	tell_dwarves(span_notice(text))
	return H

/// H performs for the dwarves in the tavern it stands in, or mingles and shares travel news. A scholar ponders in its library, a sightseer looks round the museum.
/datum/fortress_state/proc/visitor_perform(mob/living/carbon/human/H, kind = H.visitor_info?["kind"])
	if(H.stat != CONSCIOUS)
		return FALSE
	if(kind == "scholar")
		return !!ponder(H)
	if(kind == "sightseer")
		return sightsee(H)
	var/datum/stockpile/tavern = location_at(get_turf(H), storey_of(H), FORTRESS_TAVERN)
	if(!tavern)
		return FALSE
	var/list/audience = tavern.dwarves_inside() - H
	if(!length(audience))
		visitor_mingle(H, tavern, FALSE)
		return FALSE
	if(kind == "dancer" && H.buckled)
		H.buckled.unbuckle_mob(H)
	if(kind == "bard" && !(locate(/obj/item/lute) in H.held_items)) // Put down somewhere, for work.
		kind = "storyteller"
	H.visible_message(span_notice("[H] [visitor_kinds()[kind]]."))
	visitor_show(H, kind)
	for(var/mob/living/carbon/human/D as anything in audience)
		SEND_SIGNAL(D, COMSIG_ADD_MOOD_EVENT, "tavern_performance", /datum/mood_event/tavern_performance, null, null, kind, tavern.name)
		if(!D.client && D.stat == CONSCIOUS)
			D.face_atom(H)
			D.limb_aside(pick("cheer", "nod"))
	if(prob(30))
		visitor_mingle(H, tavern, TRUE)
	if(H.visitor_info)
		maybe_trigger_visitor_intrigue(H, tavern)
	return TRUE

/// World rumor line a tavern visitor shares from their homeland or nearby lands.
/datum/fortress_state/proc/visitor_rumor_text(mob/living/carbon/human/H)
	var/origin = H.visitor_info?["civ"] || "distant lands"
	if(length(civ_wars))
		var/foe = pick(civ_wars)
		return "[H] remarks on the fighting with [foe] along the roads from [origin]."
	var/list/gob = fortress_nearest_neighbour("goblin")
	if(gob && istext(gob["name"]))
		return "[H] warns travelers to keep watch near [gob["name"]]."
	if(length(artifacts))
		return "[H] asks to hear the story behind [pick(artifacts)]."
	return "[H] shares road news from [origin] over the tables."

/// Seats or strolls the visitor within tavern and optionally shares a travel rumor.
/datum/fortress_state/proc/visitor_mingle(mob/living/carbon/human/H, datum/stockpile/tavern, speak = FALSE)
	var/s = storey_of(H)
	if(speak)
		H.visible_message(span_notice(visitor_rumor_text(H)))
	if(!H.buckled && H.visitor_info?["kind"] != "dancer")
		var/obj/structure/chair/chair = dwarf_ai_free_chair_at(get_turf(H), s)
		if(chair)
			chair.buckle_mob(H, check_loc = FALSE)
			return
	if(!H.buckled)
		for(var/direction in shuffle(GLOB.cardinals))
			var/turf/T = get_step(H, direction)
			if(T && tavern.contains(T, s) && storey_floor_at(T, s) && !T.is_blocked_turf(TRUE, H, storey = s))
				H.Move(T, direction)
				var/obj/structure/chair/chair = H.visitor_info?["kind"] != "dancer" ? dwarf_ai_free_chair_at(T, s) : null
				if(chair)
					chair.buckle_mob(H, check_loc = FALSE)
				break

/// Occasionally turns a visiting performer into a scheming villain who tries to
/// corrupt a local dwarf under an alias, feeding the justice & interrogation system.
/datum/fortress_state/proc/maybe_trigger_visitor_intrigue(mob/living/carbon/human/visitor, datum/stockpile/tavern = null, force = FALSE)
	if(!visitor || QDELETED(visitor) || visitor.stat == DEAD)
		return null
	if(length(justice_plots) >= VISITOR_INTRIGUE_MAX_PLOTS)
		return null
	if(!force)
		if(population() < VISITOR_INTRIGUE_MIN_POP || created_wealth < VISITOR_INTRIGUE_MIN_WEALTH)
			return null
		if(caravan_minutes < next_intrigue || !prob(VISITOR_INTRIGUE_CHANCE))
			return null
	var/list/candidates = list()
	if(tavern)
		for(var/mob/living/carbon/human/D as anything in tavern.dwarves_inside())
			if(D != visitor && D.stat != DEAD && !D.is_child() && (D in GLOB.dwarf_list))
				candidates += D
	if(!length(candidates))
		for(var/mob/living/carbon/human/D as anything in GLOB.dwarf_list)
			if(D != visitor && D.stat != DEAD && !D.is_child())
				candidates += D
	if(!length(candidates))
		return null
	var/mob/living/carbon/human/target = pick(candidates)
	var/kind = visitor.visitor_info?["kind"] || "stranger"
	var/static/list/plot_goals = list(
		"steal the fortress's vault ledger",
		"sabotage the trade depot negotiations",
		"smuggle weapons out of the armory",
		"stir dissent against the noble court",
	)
	var/static/list/alias_prefixes = list("The Masked", "The Whispering", "The Hooded", "The Shadow")
	var/alias = "[pick(alias_prefixes)] [capitalize(kind)]"
	var/plot_name = "[alias]'s Plot"
	var/datum/justice_plot/P = found_plot(plot_name, pick(plot_goals))
	if(!P)
		return null
	plot_add_member(P, visitor, alias)
	var/corrupted = corrupt_resident(P, visitor, target)
	if(!corrupted && !force)
		justice_plots -= P
		if(justice_aliases[alias] == fortress_member_key(visitor))
			justice_aliases -= alias
		qdel(P)
		next_intrigue = caravan_minutes + VISITOR_INTRIGUE_COOLDOWN
		return null
	next_intrigue = caravan_minutes + VISITOR_INTRIGUE_COOLDOWN
	return P

/// What an audience sees of a performance: a bard's notes, a dancer's turns, or a speaker's words.
/datum/fortress_state/proc/visitor_show(mob/living/carbon/human/H, kind)
	if(!H.buckled)
		H.setDir(SOUTH)
	switch(kind)
		if("dancer")
			if(!H.limbs_perform("dance [pick("jig", "heel tap", "hornpipe", "highland", "polka")]", VISITOR_SHOW_TIME))
				H.spin(VISITOR_SHOW_TIME, 3)
			return
		if("bard")
			var/obj/item/lute/lute = locate() in H.held_items
			if(lute)
				H.limbs_play(lute, "strings", 45, VISITOR_SHOW_TIME)
		else
			H.limbs_perform(list("talk", "talk", "hold out", "talk", "point out", "talk"), VISITOR_SHOW_TIME)
	var/mutable_appearance/show
	if(kind == "bard")
		show = mutable_appearance('dwarfs/icons/effects/fortress.dmi', "notes", ABOVE_MOB_LAYER)
		show.pixel_z = 14
	else
		show = mutable_appearance('icons/mob/talk.dmi', "default0", ABOVE_MOB_LAYER)
	show.appearance_flags = RESET_COLOR | RESET_TRANSFORM | KEEP_APART
	H.add_overlay(show)
	addtimer(CALLBACK(H, TYPE_PROC_REF(/atom, cut_overlay), show), VISITOR_SHOW_TIME)

/// What a travelling bard plays.
/obj/item/lute
	name = "lute"
	desc = "A round-backed lute, worn smooth by travel."
	icon = 'dwarfs/icons/items/misc_items.dmi'
	icon_state = "lute"
	inhand_icon_state = "lute"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	force = 5
	w_class = WEIGHT_CLASS_BULKY

/// The visitor's stay is over: it sets off home.
/datum/fortress_state/proc/visitor_leave(mob/living/carbon/human/H)
	visitors -= H
	if(H.buckled)
		H.buckled.unbuckle_mob(H)
	H.visible_message(span_notice("[H] waves goodbye and sets off for [H.visitor_info["civ"]]."))
	for(var/obj/item/I in H.get_equipped_items(TRUE) + H.held_items)
		qdel(I)
	qdel(H)

/datum/fortress_state/proc/visitors_save_record(list/record)
	record["next_visitor"] = next_visitor
	record["next_intrigue"] = next_intrigue

/datum/fortress_state/proc/visitors_load_record(list/record)
	if(isnum(record["next_visitor"]))
		next_visitor = record["next_visitor"]
	if(isnum(record["next_intrigue"]))
		next_intrigue = max(record["next_intrigue"], 0)

/datum/mood_event/tavern_performance
	mood_change = 3
	timeout = 10 MINUTES

/datum/mood_event/tavern_performance/add_effects(kind, name)
	description = span_nicegreen("A visiting [kind] performed in the [name].\n")

#undef VISITOR_INTERVAL
#undef VISITOR_STAY
#undef VISITOR_MAX
#undef VISITOR_SCHOLAR_CHANCE
#undef VISITOR_SIGHTSEER_CHANCE
#undef VISITOR_SHOW_TIME
#undef VISITOR_INTRIGUE_MIN_POP
#undef VISITOR_INTRIGUE_MIN_WEALTH
#undef VISITOR_INTRIGUE_COOLDOWN
#undef VISITOR_INTRIGUE_CHANCE
#undef VISITOR_INTRIGUE_MAX_PLOTS
