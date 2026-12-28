// Libraries and scholars (Fortress Mode), after Dwarf Fortress.
//
// - A library is a zone (stockpiles.dm) with a bookcase and at least one book in it. Reading
//   there gives a good thought, and dwarves who want to learn go there.
// - The leader appoints a scholar (nobles.dm). Ponder (Character tab) in the library brings the
//   question the fortress studies nearer to its answer, and faster while another scholar
//   ponders there too, since they talk it over.
// - An answer goes into the chronicle. A scholar can then write it down in a blank quire as a
//   treatise (crafts/books.dm), which teaches more than an ordinary manual, and teaches even
//   those who know their craft well.
// - Scholars of other places visit a library with LIBRARY_VISIT_BOOKS books, study there, and
//   may ask to stay (visitors.dm, petitions.dm).
//
// A scholar nobody plays studies, writes and shelves by itself (dwarf_ai/dwarf_learning.dm).

/// The books that bring scholars from elsewhere.
#define LIBRARY_VISIT_BOOKS 3
/// How long one bout of pondering takes, and the rest after it.
#define PONDER_TIME (20 SECONDS)
#define PONDER_REST (2 MINUTES)
/// How long after pondering a scholar is still there to talk to.
#define PONDER_TALK (3 MINUTES)
/// The bouts an answer takes.
#define STUDY_NEEDED 20
/// The level a treatise teaches up to, and how much more than a manual.
#define TREATISE_LEVEL SKILL_LEVEL_MASTER
#define TREATISE_DEPTH 3

/mob/living/carbon/human
	/// When this scholar may ponder again.
	var/tmp/next_ponder = 0
	/// When it last did.
	var/tmp/last_pondered = 0

/datum/fortress_state
	/// The question studied now, one of study_topics().
	var/studying
	/// How far each question is: topic = bouts.
	var/list/studies = list()
	/// Answered: topic = list("by", "date").
	var/list/discoveries = list()
	/// Answers no treatise was written of yet.
	var/list/unwritten = list()

/// What scholars study: "ask" the question, "found" the answer, "book" its treatise, "skill" what that teaches.
/proc/study_topics()
	var/static/list/topics = list(
		"arches" = list("ask" = "why an arch stands", "found" = "an arch stands because each of its stones pushes the next one into its place", "book" = "On Arches", "skill" = /datum/skill/construction),
		"ore veins" = list("ask" = "how ore lies in the rock", "found" = "ore follows the cracks that hot water once ran through", "book" = "On the Course of Veins", "skill" = /datum/skill/mining),
		"stone grain" = list("ask" = "why stone splits straight", "found" = "stone splits along the beds it was laid down in", "book" = "On the Grain of Stone", "skill" = /datum/skill/masonry),
		"tempering" = list("ask" = "why quenched steel is hard", "found" = "steel is as hard as its cooling was quick, and tough once it is warmed again", "book" = "On Heat and Steel", "skill" = /datum/skill/smithing),
		"timber" = list("ask" = "why planks warp", "found" = "a plank bends away from the heart of its tree as it dries", "book" = "On the Drying of Timber", "skill" = /datum/skill/carpentry),
		"wounds" = list("ask" = "why some wounds fester", "found" = "a wound that is washed clean heals sooner than one that is only bound", "book" = "On the Cleaning of Wounds", "skill" = /datum/skill/medicine),
		"soil" = list("ask" = "why fields tire", "found" = "a field that rests, or bears another crop, gives more the year after", "book" = "On Tired Fields", "skill" = /datum/skill/farming),
		"ferments" = list("ask" = "why bread rises", "found" = "the froth of brewing is alive, and bread rises as it feeds", "book" = "On Froth and Dough", "skill" = /datum/skill/cooking),
		"levers" = list("ask" = "how a small weight lifts a great one", "found" = "a weight counts for more the further it is from the pivot", "book" = "On Levers and Counterweights", "skill" = /datum/skill/siege_engines),
		"glazes" = list("ask" = "why glaze runs", "found" = "ash makes sand melt sooner, so less of it keeps a glaze from running", "book" = "On Ash and Glaze", "skill" = /datum/skill/pottery),
		"crystals" = list("ask" = "why gems have faces", "found" = "a gem grows in layers and parts cleanly between them", "book" = "On the Faces of Gems", "skill" = /datum/skill/gem_setting),
		"fish runs" = list("ask" = "where fish go in the cold", "found" = "fish go deep when it is cold and rise to feed when the water warms", "book" = "On the Ways of Fish", "skill" = /datum/skill/fishing),
		"game paths" = list("ask" = "why game keeps to its paths", "found" = "animals go where they went before, since the ground is easy there and leads to water", "book" = "On Paths and Tracks", "skill" = /datum/skill/hunting),
	)
	return topics

// ---- the library ------------------------------------------------------------

/// The bookcases on S.
/datum/stockpile/proc/bookcases()
	. = list()
	for(var/turf/T as anything in turfs())
		for(var/obj/structure/bookcase/shelf in T) // any storey: the next line keeps to one
			if(storey_of(shelf) == storey)
				. += shelf

/// How many books its bookcases hold.
/datum/stockpile/proc/shelved_books()
	. = 0
	for(var/obj/structure/bookcase/shelf as anything in bookcases())
		. += length(shelf.contents)

/datum/stockpile/proc/library_words()
	var/list/shelves = bookcases()
	if(!length(shelves))
		return "library, no bookcase yet"
	var/books = shelved_books()
	return "library, [books || "no"] book\s, [length(dwarves_inside())] inside"

/// The library with the most books, if any has one.
/datum/fortress_state/proc/fortress_library()
	RETURN_TYPE(/datum/stockpile)
	var/most = 0
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind != FORTRESS_LIBRARY)
			continue
		var/books = S.shelved_books()
		if(books > most)
			most = books
			. = S

/// The library with books that H is in, or null.
/datum/fortress_state/proc/library_here(mob/living/carbon/human/H)
	RETURN_TYPE(/datum/stockpile)
	var/datum/stockpile/S = location_at(get_turf(H), storey_of(H), FORTRESS_LIBRARY)
	return S?.shelved_books() ? S : null

/// The library scholars from elsewhere would travel to, or null.
/datum/fortress_state/proc/library_worth_a_visit()
	RETURN_TYPE(/datum/stockpile)
	var/datum/stockpile/S = fortress_library()
	return S?.shelved_books() >= LIBRARY_VISIT_BOOKS ? S : null

// ---- studying ---------------------------------------------------------------

/// TRUE for the fortress's scholar, scholars who settled here and those who visit.
/datum/fortress_state/proc/is_scholar(mob/living/carbon/human/H)
	return H.performs == "scholar" || H.visitor_info?["kind"] == "scholar" || !!holds_position(H, FORTRESS_POSITION_SCHOLAR)

/// The question studied now, a new one if the last is answered. Null once all are.
/datum/fortress_state/proc/study_topic()
	if(studying && !discoveries[studying])
		return studying
	studying = null
	var/list/open = study_topics() - discoveries
	if(length(open))
		studying = pick(open)
	return studying

/// Another scholar who ponders in library S as well, or null.
/datum/fortress_state/proc/fellow_scholar(mob/living/carbon/human/H, datum/stockpile/S)
	RETURN_TYPE(/mob/living/carbon/human)
	for(var/mob/living/carbon/human/other as anything in GLOB.dwarf_list | visitors)
		if(other != H && other.stat == CONSCIOUS && other.last_pondered && world.time < other.last_pondered + PONDER_TALK && is_scholar(other) && S.contains(get_turf(other), storey_of(other)))
			return other

/// Why H can't ponder now, or null.
/datum/fortress_state/proc/ponder_trouble(mob/living/carbon/human/H)
	if(!is_scholar(H))
		return "Only a scholar ponders the fortress's questions. The leader appoints one on the Nobles page."
	if(!library_here(H))
		return "Stand in a library with a book in its bookcase."
	if(world.time < H.next_ponder)
		return "Your head needs a rest first."
	if(!study_topic())
		return "Every question you know of is answered."

/// H ponders, right now. Returns what came of it, or null.
/datum/fortress_state/proc/ponder(mob/living/carbon/human/H)
	if(ponder_trouble(H))
		return null
	var/topic = study_topic()
	var/ask = study_topics()[topic]["ask"]
	H.next_ponder = world.time + PONDER_REST
	H.last_pondered = world.time
	satisfy_need(H, NEED_LEARN)
	var/mob/living/carbon/human/fellow = fellow_scholar(H, library_here(H))
	if(fellow)
		satisfy_need(H, NEED_SOCIAL)
		if(H.visitor_info || fellow.visitor_info)
			H.limb_aside("talk")
		else
			H.limbs_chat(fellow)
		H.visible_message(span_notice("[H] and [fellow] talk over [ask]."))
	else
		H.visible_message(span_notice("[H] ponders [ask]."), span_notice("You ponder [ask]."))
	studies[topic] += fellow ? 2 : 1
	if(studies[topic] < STUDY_NEEDED)
		return ask
	return answer_question(topic, H, fellow)

/// The question is answered.
/datum/fortress_state/proc/answer_question(topic, mob/living/carbon/human/H, mob/living/carbon/human/fellow)
	var/list/study = study_topics()[topic]
	studies -= topic
	discoveries[topic] = list("by" = H.real_name, "date" = date_text())
	unwritten |= topic
	var/text = "[H.real_name][fellow ? " and [fellow.real_name]" : ""] found out [study["ask"]]: [study["found"]]."
	add_chronicle(text)
	tell_dwarves(span_boldnotice(text))
	for(var/mob/living/carbon/human/scholar in list(H, fellow))
		SEND_SIGNAL(scholar, COMSIG_ADD_MOOD_EVENT, "discovery", /datum/mood_event/discovery)
	study_topic()
	return text

/// The treatises H could write, as writing_subjects() lists them.
/datum/fortress_state/proc/treatise_subjects(mob/living/carbon/human/H)
	. = list()
	if(!istype(H) || !is_scholar(H))
		return
	for(var/topic in discoveries)
		var/list/study = study_topics()[topic]
		. += list(list("title" = study["book"], "told" = "[capitalize(study["found"])].", "skill" = study["skill"], "level" = TREATISE_LEVEL, "depth" = TREATISE_DEPTH, "topic" = topic))

/mob/living/carbon/human/verb/fortress_ponder()
	set name = "Ponder"
	set category = "IC"
	set desc = "As a scholar in a library, study the question the fortress works on."
	if(stat != CONSCIOUS)
		return
	var/datum/fortress_state/fort = GLOB.fortress
	var/trouble = fort.ponder_trouble(src)
	if(trouble)
		to_chat(src, span_warning(trouble))
		return
	to_chat(src, span_notice("You start to ponder [study_topics()[fort.study_topic()]["ask"]]."))
	study_quietly()

/// Reads up on the question for a while, then ponders it. Returns what came of it, or null.
/mob/living/carbon/human/proc/study_quietly()
	if(DOING_INTERACTION_WITH_TARGET(src, src))
		return null
	limb_work_as("read")
	if(!do_after(src, PONDER_TIME, src))
		return null
	return GLOB.fortress.ponder(src)

// ---- saving -----------------------------------------------------------------

/datum/fortress_state/proc/libraries_save_record(list/record)
	record["studies"] = list("now" = studying, "progress" = studies, "answers" = discoveries, "unwritten" = unwritten)

/datum/fortress_state/proc/libraries_load_record(list/record)
	studying = null
	studies = list()
	discoveries = list()
	unwritten = list()
	var/list/saved = record["studies"]
	if(!islist(saved))
		return
	var/list/topics = study_topics()
	for(var/topic in saved["answers"])
		var/list/answer = saved["answers"][topic]
		if(topics[topic] && islist(answer))
			discoveries[topic] = list("by" = "[answer["by"]]", "date" = "[answer["date"]]")
	for(var/topic in saved["progress"])
		if(topics[topic] && isnum(saved["progress"][topic]))
			studies[topic] = saved["progress"][topic]
	for(var/topic in saved["unwritten"])
		if(discoveries[topic])
			unwritten |= topic
	if(istext(saved["now"]) && topics[saved["now"]])
		studying = saved["now"]

// ---- the page in the Fortress window ----------------------------------------

/datum/fortress_page/learning
	id = "learning"

/datum/fortress_page/learning/page_data(datum/fortress_window/window, mob/living/carbon/human/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/guild_lines = list()
	for(var/craft in fort.guilds)
		var/list/names = list()
		for(var/mob/living/carbon/human/H as anything in fort.craft_members(craft))
			names += H.real_name
		var/datum/stockpile/hall = fort.guildhall_for(craft)
		var/list/promise = fort.promise_of(FORTRESS_GUILDHALL, craft)
		var/asked = !!fort.petition_of(FORTRESS_GUILDHALL, craft)
		guild_lines += list(list(
			"craft" = craft,
			"name" = capitalize(fort.guilds[craft]["name"]),
			"who" = guild_crafts()[craft]["who"],
			"founded" = fort.guilds[craft]["founded"],
			"members" = names,
			"mine" = craft_of(user) == craft,
			"hall" = hall ? "They meet in the [hall.name]." : (promise ? "They were promised a guildhall." : (asked ? "They ask for a guildhall." : "They have no guildhall.")),
		))
	var/list/libraries = list()
	for(var/datum/stockpile/S as anything in fort.stockpiles)
		if(S.kind == FORTRESS_LIBRARY)
			libraries += list(list("name" = S.name, "words" = S.library_words()))
	var/list/answers = list()
	for(var/topic in fort.discoveries)
		var/list/study = study_topics()[topic]
		var/list/answer = fort.discoveries[topic]
		answers += list(list("text" = "[capitalize(study["found"])].", "by" = answer["by"], "date" = answer["date"], "book" = study["book"], "written" = !(topic in fort.unwritten)))
	var/mob/living/scholar = fort.position_holder(FORTRESS_POSITION_SCHOLAR)
	var/topic = fort.study_topic()
	return list(
		"guilds" = guild_lines,
		"libraries" = libraries,
		"question" = topic ? "[capitalize(study_topics()[topic]["ask"])]" : null,
		"progress" = topic ? (fort.studies[topic] || 0) : 0,
		"needed" = STUDY_NEEDED,
		"answers" = answers,
		"scholar" = scholar?.real_name,
	)

/mob/living/carbon/human/verb/fortress_learning()
	set name = "Guilds and Library"
	set category = "Fortress"
	set desc = "See the fortress's guilds, what its library holds and what its scholars study."
	open_fortress_window(src, "learning")

/datum/mood_event/discovery
	description = span_nicegreen("I found the answer to a question I had long studied!\n")
	mood_change = 6
	timeout = 30 MINUTES

/datum/mood_event/read_in_library
	mood_change = 3
	timeout = 10 MINUTES

/datum/mood_event/read_in_library/add_effects(name)
	description = span_nicegreen("I read in peace in the [name || "library"].\n")

#undef LIBRARY_VISIT_BOOKS
#undef PONDER_TIME
#undef PONDER_REST
#undef PONDER_TALK
#undef STUDY_NEEDED
#undef TREATISE_LEVEL
#undef TREATISE_DEPTH
