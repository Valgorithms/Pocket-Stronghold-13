// The Trade and skills page: what the player's dwarf brings along and is good at.

/// How long somebody has to have played before they can start as a fighter, in minutes.
#define FIGHTER_PLAYTIME (10 * 60)

/// Whether this player may start with a fighter's trade.
/datum/preferences/proc/may_start_as_fighter()
	return parent && (parent.holder || parent.get_exp_living(TRUE) > FIGHTER_PLAYTIME)

/// What somebody of a trade brings along, such as "Pickaxe and shovel".
/proc/trade_kit(outfit_type)
	var/static/list/kits = list()
	if(kits[outfit_type])
		return kits[outfit_type]
	var/datum/outfit/outfit = new outfit_type
	var/list/things = list()
	for(var/obj/item/thing as anything in list(outfit.back, outfit.r_hand, outfit.l_hand, outfit.suit_store, outfit.suit, outfit.head))
		if(thing)
			things += initial(thing.name)
	qdel(outfit)
	kits[outfit_type] = capitalize(english_list(things, "nothing"))
	return kits[outfit_type]

/// The skills somebody can start with.
/proc/starting_skills()
	RETURN_TYPE(/list)
	var/static/list/skills
	if(!skills)
		skills = list()
		for(var/datum/skill/skill as anything in subtypesof(/datum/skill) - list(/datum/skill/melee, /datum/skill/ranged))
			if(initial(skill.obtainable_in_prefs))
				skills += skill
	return skills

/datum/player_menu_page/trade
	id = "trade"

/datum/player_menu_page/trade/page_static_data(datum/player_menu/window, mob/user)
	var/list/skills = list()
	for(var/datum/skill/skill as anything in starting_skills())
		skills += list(list("id" = "[skill]", "name" = initial(skill.name), "text" = initial(skill.desc)))
	return list(
		"trades" = trade_data(GLOB.crafting_loadout_choices),
		"fighters" = trade_data(GLOB.combat_loadout_choices),
		"skills" = skills,
		"levels" = SSskills.level_names,
	)

/datum/player_menu_page/trade/proc/trade_data(list/choices)
	. = list()
	for(var/trade in choices)
		. += list(list("name" = trade, "kit" = trade_kit(choices[trade])))

/datum/player_menu_page/trade/page_data(datum/player_menu/window, mob/user)
	var/datum/preferences/prefs = window.prefs
	var/trade
	for(var/list/choices in list(GLOB.crafting_loadout_choices, GLOB.combat_loadout_choices))
		for(var/name in choices)
			if(choices[name] == prefs.loadout)
				trade = name
	var/list/known = list()
	for(var/skill in prefs.skills)
		known["[skill]"] = prefs.skills[skill]
	return list(
		"picture" = window.show_picture(),
		"trade" = trade,
		"may_fight" = !!prefs.may_start_as_fighter(),
		"known" = known,
		"points" = prefs.skill_points,
		"highest" = prefs.skill_points_per_skill,
	)

/datum/player_menu_page/trade/page_act(datum/player_menu/window, mob/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	var/datum/preferences/prefs = window.prefs
	switch(action)
		if("turn")
			window.turned = turn(window.turned, params["right"] ? 90 : -90)
			return TRUE
		if("trade")
			var/outfit = GLOB.crafting_loadout_choices[params["name"]]
			if(!outfit && prefs.may_start_as_fighter())
				outfit = GLOB.combat_loadout_choices[params["name"]]
			if(!outfit)
				return FALSE
			prefs.loadout = outfit
		if("skill")
			var/skill = istext(params["id"]) ? text2path(params["id"]) : null
			if(!(skill in starting_skills()) || !change_skill(prefs, skill, params["more"]))
				return FALSE
		else
			return FALSE
	prefs.save_soon()
	return TRUE

/// Puts a point into a skill, or takes one back.
/datum/player_menu_page/trade/proc/change_skill(datum/preferences/prefs, skill, more)
	var/level = prefs.skills[skill] || 0
	if(more)
		if(prefs.skill_points <= 0 || level >= prefs.skill_points_per_skill)
			return FALSE
		prefs.skills[skill] = level + 1
		prefs.skill_points--
		return TRUE
	if(level <= 0)
		return FALSE
	prefs.skills[skill] = level - 1
	prefs.skill_points++
	return TRUE

#undef FIGHTER_PLAYTIME
