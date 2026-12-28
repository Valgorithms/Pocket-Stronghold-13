// Museums and statue gardens (Fortress Mode), after Dwarf Fortress's.
//
// A museum is a zone (stockpiles.dm) with statues, pedestals or display cases in it (crafts/showpieces.dm).
// - Dwarves with nothing to do go there to look (dwarf_ai/dwarf_showpieces.dm), which rests them.
//   They set up statues that lie about in the fortress there.
// - Sightseers from the home civilization and from trade partners at peace come to see its artifacts and
//   trophies (visitors.dm). They walk from piece to piece, and think better of the fortress for it.

/// How much better the home civilization or a trade partner thinks of the fortress after a visit.
#define SIGHTSEER_GOODWILL 2
/// How many pieces a sightseer has to see before that, where there are so many.
#define SIGHTSEER_PIECES 3

/// The showpieces that stand on S.
/datum/stockpile/proc/showpieces()
	. = list()
	for(var/obj/structure/showpiece/piece as anything in GLOB.showpieces)
		if(contains(get_turf(piece), storey_of(piece)))
			. += piece

/// The showpieces on S with something to see.
/datum/stockpile/proc/sights()
	. = list()
	for(var/obj/structure/showpiece/piece as anything in showpieces())
		if(piece.sight_grade())
			. += piece

/// How many artifacts and trophies are to be seen on S.
/datum/stockpile/proc/treasures_shown()
	. = 0
	for(var/obj/structure/showpiece/piece as anything in showpieces())
		var/obj/thing = piece.sight()
		if(istype(thing, /obj/item/trophy) || is_fortress_artifact(thing))
			.++

/datum/stockpile/proc/museum_words()
	var/statues = 0
	var/things = 0
	for(var/obj/structure/showpiece/piece as anything in sights())
		if(istype(piece, /obj/structure/showpiece/statue))
			statues++
		else
			things++
	if(!statues && !things)
		return "museum, nothing on show yet"
	var/worth = round(location_value())
	if(!things)
		return "statue garden, [statues] statue\s, worth [worth]"
	var/treasures = treasures_shown()
	return "museum, [things] thing\s on show[statues ? " and [statues] statue\s" : ""][treasures ? ", [treasures] of them artifacts or trophies" : ""], worth [worth]"

/// The museum people from elsewhere would travel to see, or null.
/datum/fortress_state/proc/museum_worth_a_visit()
	RETURN_TYPE(/datum/stockpile)
	var/most = 0
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind != FORTRESS_MUSEUM)
			continue
		var/treasures = S.treasures_shown()
		if(treasures > most)
			most = treasures
			. = S

// ---- sightseers -------------------------------------------------------------

/// Sightseer H goes on to the next piece and looks at it. Returns TRUE when there was one.
/datum/fortress_state/proc/sightsee(mob/living/carbon/human/H)
	var/datum/stockpile/museum = location_at(get_turf(H), storey_of(H), FORTRESS_MUSEUM)
	if(!museum || H.stat != CONSCIOUS)
		return FALSE
	var/list/seen = H.visitor_info["seen"]
	if(!seen)
		seen = H.visitor_info["seen"] = list()
	var/list/sights = museum.sights()
	var/list/unseen = list()
	for(var/obj/structure/showpiece/piece as anything in sights)
		if(!(REF(piece) in seen))
			unseen += piece
	if(!length(sights))
		return FALSE
	var/obj/structure/showpiece/next = pick(length(unseen) ? unseen : sights)
	seen |= REF(next)
	if(length(seen) == min(SIGHTSEER_PIECES, length(sights)) && !H.visitor_info["pleased"])
		H.visitor_info["pleased"] = TRUE
		sightseer_pleased(H)
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(sightseer_look), H, next)
	return TRUE

/// H's people hear that the fortress is worth a visit.
/datum/fortress_state/proc/sightseer_pleased(mob/living/carbon/human/H)
	var/civ = H.visitor_info["civ"]
	if(home?["name"] == civ)
		home_relations = clamp(home_relations + SIGHTSEER_GOODWILL, 0, 100)
	else
		change_civ_relations(civ, SIGHTSEER_GOODWILL)

/// H walks up to piece, step by step, and looks at it. Sleeps.
/proc/sightseer_look(mob/living/carbon/human/H, obj/structure/showpiece/piece)
	var/storey = storey_of(H)
	for(var/turf/T in dwarf_ai_path(H, piece, 1)) // no ladders: a museum lies on one storey
		if(QDELETED(H) || QDELETED(piece) || H.stat != CONSCIOUS || H.buckled || storey_of(H) != storey || !H.Move(T, get_dir(H, T), DELAY_TO_GLIDE_SIZE(5)))
			return
		sleep(5)
	if(QDELETED(H) || QDELETED(piece) || !within_reach(H, piece))
		return
	H.face_atom(piece)
	H.limb_act(pick("peer", "lean in", "nod"))
	H.visible_message(span_notice("[H] looks at [piece.sight()] for a while."))

#undef SIGHTSEER_GOODWILL
#undef SIGHTSEER_PIECES
