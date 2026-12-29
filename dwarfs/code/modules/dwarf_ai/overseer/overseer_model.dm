// Ada's advice (Fortress Mode): every few minutes the overseer asks a language model what the fortress
// should do next, as Ada does for herself in Civ13. The host names the model in cfg (ADA_MODEL_URL).
//
// The model only picks: one room out of those the fortress has a use for, and one kind of work to lean
// on. Everything it says is checked, and the scripts do the work. Without a model, when it doesn't answer
// in time or answers nonsense, the overseer goes by its own order of wants, so nobody ever waits for it.
//
// One question at a time and minutes apart, since fortresses and Civ13's Ada share one machine. After a
// failure it waits longer. tests/ada_eval grades the model on these very prompts: they are made by pure
// procs from a list of facts, and a unit test keeps tests/ada_eval/prompts.json in step.

/// Address of the Ollama server, blank for none: http://host:port.
/datum/config_entry/string/ada_model_url
	protection = CONFIG_ENTRY_HIDDEN | CONFIG_ENTRY_LOCKED

/// The model's name there.
/datum/config_entry/string/ada_model
	config_entry_value = "civ13-help-qwen3-8b"
	protection = CONFIG_ENTRY_LOCKED

/// Token the server asks for, if any.
/datum/config_entry/string/ada_model_token
	protection = CONFIG_ENTRY_HIDDEN | CONFIG_ENTRY_LOCKED

/// Between two looks at the fortress.
/// Fewer meals than this for each dwarf is hunger.
#define ADA_HUNGRY 4
/// Fewer planks and bricks than this are none to speak of.
#define ADA_BARE_STORES 10
/// So many rooms begun are too many.
#define ADA_MANY_BEGUN 4
#define ADA_EVERY (3 MINUTES)
/// After a question that got no answer, longer each time up to the last.
#define ADA_BACK_OFF (5 MINUTES)
#define ADA_BACK_OFF_MOST (30 MINUTES)
/// How long an answer may take, and one to somebody who waits for it.
#define ADA_TIMEOUT (90 SECONDS)
/// The same as Civ13's Ada and Player Help ask for: another size would load the model anew each time.
#define ADA_CONTEXT 16384
#define ADA_KEEP_ALIVE "30m"

/datum/overseer
	/// TRUE while a question is out.
	var/tmp/asking = FALSE
	/// When the next look is due.
	var/tmp/next_look = 0
	/// Failed questions in a row.
	var/tmp/failures = 0
	/// What Ada last decided, for her next look and the Labour page.
	var/last_advice = ""
	/// Why.
	var/tmp/last_reason = ""

/proc/ada_model_ready()
	return length(CONFIG_GET(string/ada_model_url)) && length(CONFIG_GET(string/ada_model))

/// Every round: asks for advice when it is time. Doesn't wait for it.
/datum/overseer/proc/consider()
	if(asking || world.time < next_look || !ada_model_ready())
		return FALSE
	INVOKE_ASYNC(src, PROC_REF(take_advice))
	return TRUE

/datum/overseer/proc/take_advice()
	var/list/facts = gather_facts()
	if(!length(facts["options"]))
		return
	next_look = world.time + ADA_EVERY
	var/list/reply = ask_model(ada_plan_messages(facts), ada_plan_format(facts), ADA_TIMEOUT)
	if(reply)
		follow_advice(reply)

/// What to do with an answer. Returns TRUE when it changed anything.
/datum/overseer/proc/follow_advice(list/reply)
	var/list/done = list()
	var/room = reply["room"]
	// The fortress went on meanwhile: only what it still has a use for counts.
	if(istext(room) && (room in wanted_plans()))
		asked_for = room
		done += "build [overseer_plans()[room]["name"]]"
	var/duty = reply["focus"]
	if(istext(duty) && set_focus(duty))
		done += "put more hands to [overseer_duties()[duty][3]]"
	if(!length(done))
		return FALSE
	last_reason = ada_clean_line(reply["why"])
	last_advice = "[english_list(done)]"
	return TRUE

/// Asks the model. Returns its answer as a list, or null. Sleeps.
/datum/overseer/proc/ask_model(list/messages, format, timeout)
	if(asking || !ada_model_ready())
		return null
	asking = TRUE
	. = null
	try
		. = ada_request(messages, format, timeout)
	catch(var/exception/error)
		log_world("Ada: the question failed: [error]")
	asking = FALSE
	if(islist(.))
		failures = 0
		return
	. = null
	failures++
	next_look = world.time + min(ADA_BACK_OFF * failures, ADA_BACK_OFF_MOST)

/proc/ada_request(list/messages, list/format, timeout)
	var/url = CONFIG_GET(string/ada_model_url)
	while(length(url) && copytext(url, -1) == "/")
		url = copytext(url, 1, -1)
	var/list/headers = list("Content-Type" = "application/json", "User-Agent" = "pocket-stronghold")
	var/token = CONFIG_GET(string/ada_model_token)
	if(length(token))
		headers["Authorization"] = "Bearer [token]"
	var/text = core_http_client().request("POST", "[url]/api/chat", ada_request_body(messages, format), headers, timeout, "ada")
	return ada_read_reply(text)

/// What is sent to the server, as text.
/proc/ada_request_body(list/messages, list/format)
	return ada_json(list(
		"model" = CONFIG_GET(string/ada_model),
		"stream" = json_bool(FALSE),
		"think" = json_bool(FALSE),
		"keep_alive" = ADA_KEEP_ALIVE,
		"format" = format,
		"messages" = messages,
		"options" = list("temperature" = 0.3, "num_ctx" = ADA_CONTEXT, "num_predict" = 200)))

/// The list inside an answer of the server's, or null.
/proc/ada_read_reply(text)
	if(!istext(text) || !length(text))
		return null
	var/list/outer = safe_json_decode(text)
	var/list/message = islist(outer) ? outer["message"] : null
	var/content = islist(message) ? message["content"] : null
	if(!istext(content))
		return null
	var/list/inner = safe_json_decode(content)
	return islist(inner) ? inner : null

/// DM has no booleans, and Ollama takes 0 for none: they go in as marks and come out right.
/proc/json_bool(value)
	return value ? "<true>" : "<false>"

/proc/ada_json(list/data)
	return replacetext(replacetext(json_encode(data), "\"<true>\"", "true"), "\"<false>\"", "false")

/// A line of the model's, safe to show: one line, short, without markup.
/proc/ada_clean_line(line, longest = 200)
	if(!istext(line))
		return ""
	line = replacetext(replacetext(line, "\n", " "), "\t", " ")
	return html_encode(trim(copytext_char(line, 1, longest + 1)))

// ---- what she is told ----------------------------------------------------------------------

/// The state of the fortress in the few facts that decide what comes next.
/datum/overseer/proc/gather_facts()
	var/datum/fortress_state/fort = GLOB.fortress
	take_stock()
	var/heads = max(fort.population(), 1)
	var/list/sides = score_sides()
	var/list/standing = list()
	var/list/begun = list()
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.stage == OVERSEER_DONE)
			standing[room.plan]++
		else
			begun[room.plan]++
	var/list/options = list()
	var/list/wanted = wanted_plans()
	sortTim(wanted, GLOBAL_PROC_REF(cmp_numeric_dsc), TRUE)
	for(var/id in wanted)
		options += id
	return list(
		"name" = embark_site().fortress_name || "the fortress",
		"title" = fort.title_name(),
		"date" = fort.date_text(),
		"dwarves" = heads,
		"score" = fortress_score_of(sides),
		"sides" = sides,
		"stocks" = stocks.Copy(),
		"beds" = beds(),
		"standing" = standing,
		"begun" = begun,
		"troubles" = fortress_troubles(),
		"options" = options,
		"last" = last_advice)

/// What is wrong right now, in plain words.
/datum/overseer/proc/fortress_troubles()
	. = list()
	var/datum/fortress_state/fort = GLOB.fortress
	var/wounded = 0
	var/unhappy = 0
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD)
			continue
		if(H.health < H.maxHealth * 0.6)
			wounded++
		if(dwarf_stress(H) >= 60)
			unhappy++
	if(fortress_under_attack())
		. += "The fortress is under attack."
	if(wounded)
		. += "[wounded] wounded."
	if(unhappy)
		. += "[unhappy] very unhappy."
	if(length(fort.fortress_ghosts))
		. += "[length(fort.fortress_ghosts)] dead not laid to rest: their ghosts walk."
	var/list/beast = fortress_megabeast()
	if(beast && fort.title >= FORTRESS_TITLE_HAMLET)
		. += "[beast["beast"]], a megabeast, lives near and will come one day."

/proc/ada_system_text()
	return "You are Ada. You advise the dwarves of a small fortress in a game after Dwarf Fortress. They do all the work themselves; you decide what comes first.\n\
Reply with one JSON object and nothing else:\n\
{\"why\": \"the reason, one short sentence\", \"room\": \"one id from ROOMS, or none\", \"focus\": \"farm, build, make, haul, dig or none\"}\n\
room: the room to begin next. Only an id listed under ROOMS counts. none lets the dwarves finish what is begun first.\n\
focus: the work more hands go to for a while. farm grows food, build puts up furniture, make has the workshops turn wood, stone and metal into planks, bricks, tools, arms and wares to sell, haul carries goods to the stores, dig hollows out rooms.\n\
How to choose:\n\
- What FIRST says goes before everything else.\n\
- Otherwise trouble has its room: wounded want a hospital, ghosts a tomb, unhappy dwarves a hall or a temple, a megabeast or an attack a barracks. A room that is begun already is not begun again.\n\
- With no trouble, begin a room that helps the lowest side of the SCORE. Choose none only when no room listed helps it; then focus on the work that does.\n"

/// What cannot wait, as list(what is wrong, the room to begin or "none", the work to lean on), or null. It goes by numbers, which a script
/// reads better than a model: she only gets to put it into words.
/proc/ada_first(list/facts)
	var/heads = max(facts["dwarves"], 1)
	var/list/stocks = facts["stocks"]
	var/list/options = facts["options"]
	var/list/begun = facts["begun"]
	if(stocks["food"] < heads * ADA_HUNGRY)
		return list("The dwarves go hungry.", ("farm" in options) ? "farm" : "none", "farm")
	if(stocks["drink"] < heads && ("kitchen" in options))
		return list("The drink runs out, and nothing brews.", "kitchen", "build")
	var/waiting = 0
	for(var/id in begun)
		waiting += begun[id]
	if(waiting >= ADA_MANY_BEGUN)
		return list("[waiting] rooms are begun and wait to be finished.", "none", stocks["planks"] + stocks["bricks"] < ADA_BARE_STORES ? "make" : "build")
	if(facts["beds"] < heads && ("dormitory" in options) && !begun["dormitory"])
		return list("[heads - facts["beds"]] dwarves have no bed.", "dormitory", "build")
	return null

/// The rooms on offer that answer what is wrong now: all of them when nothing is, or nothing on offer does. She chooses among these.
/proc/ada_sound_rooms(list/facts)
	var/static/list/answers = list("wounded" = list("hospital"), "ghosts" = list("tomb"), "attack" = list("barracks"), "megabeast" = list("barracks", "smithy"), "unhappy" = list("hall", "temple"))
	var/list/options = facts["options"]
	var/list/sound = list()
	for(var/trouble in facts["troubles"])
		for(var/word in answers)
			if(findtext(trouble, word))
				sound |= answers[word] & options
	return length(sound) ? sound : options + "none"

/// The sides of the score a room helps.
/proc/ada_room_helps(id)
	var/static/list/helps = list("stores" = "craft", "larder" = "home", "dormitory" = "home", "hall" = "home", "temple" = "home", "hospital" = "home",
		"tomb" = "home", "bedroom" = "home", "library" = "home", "workshop" = "craft", "farm" = "craft and living", "kitchen" = "craft and living", "smithy" = "craft and defence",
		"crafts" = "craft and wealth", "tailor" = "craft and wealth", "barracks" = "defence", "wardrobe" = "defence")
	return helps[id]

/// The question about these facts.
/proc/ada_plan_messages(list/facts)
	return list(
		list("role" = "system", "content" = ada_system_text()),
		list("role" = "user", "content" = ada_state_text(facts, TRUE) + "\nWhat comes next?"))

/// The facts as text.
/proc/ada_state_text(list/facts, plan = FALSE)
	var/list/lines = list()
	var/heads = max(facts["dwarves"], 1)
	var/list/stocks = facts["stocks"]
	lines += "FORTRESS: [facts["name"]], a dwarven [facts["title"]] of [facts["dwarves"]] dwarves. [facts["date"]]."
	var/list/sides = facts["sides"]
	var/list/parts = list()
	for(var/side in sides)
		parts += "[side] [sides[side]]"
	lines += "SCORE: [facts["score"]] of 100. [parts.Join(", ")]. Lowest: [fortress_weakest_side(sides)]."
	lines += "FOOD: [stocks["food"]] meals, [round(stocks["food"] / heads, 0.1)] for each dwarf. DRINK: [stocks["drink"]]. BEDS: [facts["beds"]] for [facts["dwarves"]] dwarves."
	lines += "STORES: [stocks["planks"]] planks, [stocks["logs"]] logs, [stocks["rocks"]] rocks, [stocks["bricks"]] bricks, [stocks["bars"]] metal bars, [stocks["ore"]] ore, [stocks["cloth"]] cloth."
	lines += "FINISHED: [ada_count_text(facts["standing"])]."
	lines += "BUILDING NOW: [ada_count_text(facts["begun"])]."
	var/list/troubles = facts["troubles"]
	lines += "TROUBLE: [length(troubles) ? troubles.Join(" ") : "none."]"
	if(length(facts["last"]))
		lines += "YOU LAST SAID: [facts["last"]]."
	if(!plan)
		return lines.Join("\n")
	lines += "ROOMS:"
	var/list/plans = overseer_plans()
	for(var/id in ada_sound_rooms(facts) & facts["options"])
		lines += "- [id]: [plans[id]["name"]], [plans[id]["why"]] (helps [ada_room_helps(id)])"
	var/list/first = ada_first(facts)
	if(first)
		lines += "FIRST: [first[1]] Room [first[2]], focus [first[3]]."
	return lines.Join("\n")

/proc/ada_count_text(list/counts)
	if(!length(counts))
		return "nothing"
	var/list/parts = list()
	for(var/id in counts)
		parts += counts[id] > 1 ? "[id] x[counts[id]]" : id
	return parts.Join(", ")

/// The shape the server holds the answer to.
/proc/ada_plan_format(list/facts)
	var/list/first = ada_first(facts)
	return list("type" = "object", "required" = list("why", "room", "focus"), "properties" = list(
		"why" = list("type" = "string"),
		"room" = list("enum" = first ? list(first[2]) : ada_sound_rooms(facts)),
		"focus" = list("enum" = first ? list(first[3]) : list("farm", "build", "make", "haul", "dig", "none"))))

#undef ADA_EVERY
#undef ADA_BACK_OFF
#undef ADA_BACK_OFF_MOST
#undef ADA_TIMEOUT
#undef ADA_CONTEXT
#undef ADA_KEEP_ALIVE
#undef ADA_HUNGRY
#undef ADA_MANY_BEGUN
#undef ADA_BARE_STORES
