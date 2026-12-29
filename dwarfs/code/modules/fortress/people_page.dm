// The People page of the Fortress window: every dwarf of the fortress, what they are doing,
// how they are, and what they are to whoever is looking.

/// What H is doing, in a word or two for the player, or null when nobody can tell.
/mob/living/carbon/human/proc/doing_words()
	if(stat == DEAD)
		return "dead"
	if(HAS_TRAIT_FROM(src, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT))
		return "waiting for someone to play them"
	if(stat != CONSCIOUS)
		return "out cold"
	if(IsSleeping())
		return "asleep"
	if(GLOB.fortress.in_breakdown(src))
		return "not themselves"
	if(!dwarf_ai_running(src))
		return null
	if(child_playing())
		return "playing"
	for(var/datum/ai_behavior/behaviour as anything in ai_controller.current_behaviors)
		var/words = dwarf_behaviour_words(behaviour.type)
		if(words)
			return words
	return is_child() ? "running about" : "looking for work"

/// What a dwarf the AI runs is doing while it follows a behaviour of type, or null.
/proc/dwarf_behaviour_words(type)
	if(ispath(type, /datum/ai_behavior/dwarf_fight))
		return "fighting"
	if(ispath(type, /datum/ai_behavior/dwarf_flee))
		return "running from danger"
	if(ispath(type, /datum/ai_behavior/dwarf_march/homeward))
		return "looking for food or drink"
	if(ispath(type, /datum/ai_behavior/dwarf_march))
		return "on squad duty"
	if(!ispath(type, /datum/ai_behavior/dwarf_need))
		return null
	// The first word of the need's name says what kind of work it is: haul_pick, haul_drop...
	var/static/list/words = list(
		"dig" = "digging",
		"chop" = "felling trees",
		"haul" = "hauling",
		"hub" = "hauling",
		"farm" = "farming",
		"craft" = "making something",
		"bench" = "at a workshop",
		"blueprint" = "building",
		"eat" = "eating",
		"drink" = "drinking",
		"sleep" = "going to bed",
		"rest" = "resting",
		"visit" = "keeping company",
		"tend" = "tending the wounded",
		"rescue" = "carrying the wounded",
		"spar" = "sparring",
		"strike" = "training",
		"fetch" = "fetching a tool",
		"take" = "putting on gear",
		"mood" = "in a strange mood",
		"extinguish" = "putting out a fire",
		"retreat" = "heading for the burrow",
		"play" = "off to play",
		"follow" = "running after a parent",
	)
	var/list/path = splittext("[type]", "/")
	return words[splittext(path[length(path)], "_")[1]]

/// How hurt H is, in a word for the player.
/mob/living/carbon/human/proc/health_words()
	if(stat != CONSCIOUS && health <= crit_threshold)
		return "dying"
	switch(health / maxHealth)
		if(0.95 to INFINITY)
			return "well"
		if(0.7 to 0.95)
			return "scratched"
		if(0.35 to 0.7)
			return "wounded"
	return "badly wounded"

/// Every living dwarf as the People page shows them to user.
/datum/fortress_state/proc/people_ui_data(mob/living/carbon/human/user)
	. = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD)
			continue
		var/list/jobs = list()
		if(is_leader(H))
			jobs += "leader"
		for(var/id in position_titles())
			if(holds_position(H, id))
				jobs += id
		var/datum/squad/squad = squad_of(H)
		var/beside = H != user && H.z == user.z && same_storey(H, user)
		. += list(list(
			"key" = fortress_member_key(H),
			"name" = H.real_name,
			"you" = H == user,
			"played" = !fortress_position_is_npc(H),
			"profession" = H.is_child() ? "Child" : (H.fortress_profession || "Dwarf"),
			"family" = family_notes(H),
			"jobs" = jobs,
			"squad" = squad?.name,
			"doing" = H.doing_words(),
			"health" = H.health_words(),
			"mood" = stress_words(dwarf_stress(H)),
			"tired" = H.sleep_words(),
			"where" = H == user ? null : squad_direction_text(user, get_turf(H), storey_of(H)),
			"bond" = H == user ? null : relationship_words(user.real_name, H.real_name),
			"can_talk" = beside && get_dist(H, user) <= 1 && relationship_dwarf(H) && user.stat == CONSCIOUS,
			"can_propose" = beside && user.can_propose_to(H),
		))

/// Those user knows who are not among the living dwarves: list(name, bond).
/datum/fortress_state/proc/others_known_ui_data(mob/living/carbon/human/user, list/people)
	. = list()
	var/list/seen = list()
	for(var/list/entry as anything in people)
		seen[entry["name"]] = TRUE
	var/list/names = list()
	for(var/baby_name in children_of(user.real_name))
		names[baby_name] = TRUE
	for(var/key in bonds + grudges)
		var/list/pair = splittext(key, "|")
		if(length(pair) == 2 && (user.real_name in pair))
			names[pair[1] == user.real_name ? pair[2] : pair[1]] = TRUE
	if(spouses[user.real_name])
		names[spouses[user.real_name]] = TRUE
	for(var/name in names)
		var/words = seen[name] ? null : relationship_words(user.real_name, name)
		if(words)
			. += list(list("name" = name, "bond" = words))

/datum/fortress_page/people
	id = "people"

/datum/fortress_page/people/page_data(datum/fortress_window/window, mob/living/carbon/human/user)
	var/list/people = GLOB.fortress.people_ui_data(user)
	return list("people" = people, "others" = GLOB.fortress.others_known_ui_data(user, people),
		"married" = !!GLOB.fortress.spouses[user.real_name], "hopes" = !!GLOB.fortress.child_hopes[user.real_name])

/datum/fortress_page/people/page_act(datum/fortress_window/window, mob/living/carbon/human/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	if(action == "hope")
		if(GLOB.fortress.child_hopes[user.real_name])
			GLOB.fortress.child_hopes -= user.real_name
		else if(GLOB.fortress.spouses[user.real_name])
			GLOB.fortress.child_hopes[user.real_name] = TRUE
		return TRUE
	var/mob/living/carbon/human/other = istext(params["key"]) ? GLOB.fortress.dwarf_by_key(params["key"]) : null
	if(!other || other == user)
		return FALSE
	switch(action)
		if("talk")
			if(!user.talk_with(other))
				return FALSE
			window.tell(user, "You talk with [other.real_name].", quiet = TRUE)
			return TRUE
		if("propose")
			if(!user.can_propose_to(other))
				return FALSE
			user.propose_to(other)
			window.tell(user, "You ask [other.real_name] to marry you.", quiet = TRUE)
			return TRUE
	return FALSE

/mob/living/carbon/human/verb/fortress_relationships()
	set name = "Relationships"
	set category = "Fortress"
	set desc = "See who lives in the fortress, what they are doing and what they are to you, and talk to a dwarf beside you."
	open_fortress_window(src, "people")
