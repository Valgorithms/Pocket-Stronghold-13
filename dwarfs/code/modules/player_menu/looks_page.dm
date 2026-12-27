// The Looks page: which of the player's characters this is, their name, and how they look, with a
// picture that follows every change.

/// The mannequin that is dressed up for the picture.
#define DUMMY_HUMAN_SLOT_PLAYER_MENU "player_menu"

/// The colours a tunic can have, as they look.
/proc/tunic_colours()
	RETURN_TYPE(/list)
	var/static/list/colours = list(
		"brown" = "#7a5230",
		"red" = "#a83232",
		"yellow" = "#c9a93c",
		"green" = "#4f8a3c",
		"aqua" = "#3f9c97",
		"blue" = "#3d5fa8",
		"purple" = "#7a4b9c",
		"white" = "#d9d6cf",
		"gray" = "#85837e",
		"black" = "#3a3836",
	)
	return colours

/datum/player_menu
	/// The picture shown, and the looks it was made of.
	var/picture
	var/picture_of

/// The player's dwarf as they are now, seen from the side the picture is turned to.
/datum/player_menu/proc/show_picture()
	var/looks = prefs.looks_key() + "[turned]"
	if(looks == picture_of)
		return picture
	var/mob/living/carbon/human/dummy/busy = GLOB.human_dummy_list[DUMMY_HUMAN_SLOT_PLAYER_MENU]
	if(istype(busy) && busy.in_use)
		return picture // somebody else's is being made: the next update makes this one
	var/mob/living/carbon/human/dummy/mannequin = generate_or_wait_for_human_dummy(DUMMY_HUMAN_SLOT_PLAYER_MENU)
	prefs.copy_to(mannequin, TRUE, TRUE, TRUE)
	COMPILE_OVERLAYS(mannequin)
	picture = icon2base64(getFlatIcon(mannequin, turned))
	picture_of = looks
	unset_busy_human_dummy(DUMMY_HUMAN_SLOT_PLAYER_MENU)
	return picture

/// Everything the picture of this character depends on, as text.
/datum/preferences/proc/looks_key()
	return list2params(list(
		"[pref_species.type]", gender, body_type, skin_tone, eye_color, "[loadout]", tunic_color,
		hairstyle, hair_color, hair_grad_style, hair_grad_color,
		facial_hairstyle, facial_hair_color, facial_grad_style, facial_grad_color))

/// The names of the characters kept in the save file, by slot. An empty slot has none.
/datum/preferences/proc/slot_names()
	. = list()
	var/savefile/save = path && fexists(path) ? new /savefile(path) : null
	for(var/slot in 1 to max_slots)
		var/slot_name
		if(slot == default_slot)
			slot_name = real_name
		else if(save)
			save.cd = "/character[slot]"
			save["real_name"] >> slot_name
		. += istext(slot_name) ? slot_name : ""

/// The hairstyles this character can have.
/datum/preferences/proc/hair_choices()
	RETURN_TYPE(/list)
	switch(gender)
		if(MALE)
			return GLOB.hairstyles_male_list
		if(FEMALE)
			return GLOB.hairstyles_female_list
	return GLOB.hairstyles_list

/datum/preferences/proc/beard_choices()
	RETURN_TYPE(/list)
	switch(gender)
		if(MALE)
			return GLOB.facial_hairstyles_male_list
		if(FEMALE)
			return GLOB.facial_hairstyles_female_list
	return GLOB.facial_hairstyles_list

/// New hair, beard, skin, eyes and tunic by chance. The name, the trade and the skills stay.
/datum/preferences/proc/random_looks()
	hairstyle = pick(hair_choices())
	facial_hairstyle = pick(beard_choices())
	hair_color = random_natural_hair_color()
	facial_hair_color = hair_color
	hair_grad_style = "None"
	facial_grad_style = "None"
	eye_color = random_eye_color()
	skin_tone = random_skin_tone()
	tunic_color = pick(tunic_colours())

/datum/player_menu_page/looks
	id = "looks"

/datum/player_menu_page/looks/page_static_data(datum/player_menu/window, mob/user)
	var/list/tones = list()
	for(var/tone in GLOB.skin_tones)
		tones += list(list("id" = tone, "colour" = "#[skintone2hex(tone)]"))
	var/list/colours = tunic_colours()
	var/list/tunics = list()
	for(var/colour in colours)
		tunics += list(list("id" = colour, "colour" = colours[colour]))
	var/list/peoples = list()
	for(var/id in GLOB.roundstart_races)
		var/datum/species/people = GLOB.species_list[id]
		if(people)
			peoples += list(list("id" = id, "name" = initial(people.name)))
	return list(
		"tones" = tones,
		"tunics" = tunics,
		"peoples" = peoples,
		"youngest" = AGE_MIN,
		"oldest" = AGE_MAX,
		"longest_name" = MAX_NAME_LEN,
		"hair_styles" = style_data(GLOB.hairstyles_list),
		"beard_styles" = style_data(GLOB.facial_hairstyles_list),
		"hair_patterns" = assoc_to_keys(GLOB.hair_gradients_list),
		"beard_patterns" = assoc_to_keys(GLOB.facial_hair_gradients_list),
	)

/// Each style's name and the picture of it in /datum/asset/spritesheet_batched/dwarf_heads.
/datum/player_menu_page/looks/proc/style_data(list/styles)
	var/datum/asset/spritesheet_batched/dwarf_heads/heads = get_asset_datum(/datum/asset/spritesheet_batched/dwarf_heads)
	. = list()
	for(var/style_name in styles)
		. += list(list("name" = style_name, "picture" = heads.picture(styles[style_name])))

/datum/player_menu_page/looks/page_data(datum/player_menu/window, mob/user)
	var/datum/preferences/prefs = window.prefs
	var/list/slots = window.kept_data("slots", 1 MINUTES) || window.keep_data("slots", prefs.slot_names())
	var/list/traits = prefs.pref_species.species_traits
	return list(
		"picture" = window.show_picture(),
		"slots" = slots,
		"slot" = prefs.default_slot,
		"banned" = is_banned_from(user.ckey, "Appearance"),
		"real_name" = prefs.real_name,
		"new_name" = !!prefs.randomise[RANDOM_NAME],
		"people" = prefs.pref_species.id,
		"gender" = prefs.gender,
		"body" = prefs.pref_species.sexes && !(prefs.gender in list(MALE, FEMALE)) ? prefs.body_type : null,
		"age" = prefs.age,
		"tone" = prefs.pref_species.use_skintones ? prefs.skin_tone : null,
		"eyes" = (EYECOLOR in traits) && !(NOEYESPRITES in traits) ? "#[prefs.eye_color]" : null,
		"tunic" = prefs.tunic_color,
		"hair" = !(HAIR in traits) ? null : list(
			"style" = prefs.hairstyle,
			"colour" = "#[prefs.hair_color]",
			"pattern" = prefs.hair_grad_style,
			"second" = "#[prefs.hair_grad_color]",
		),
		"beard" = !(FACEHAIR in traits) ? null : list(
			"style" = prefs.facial_hairstyle,
			"colour" = "#[prefs.facial_hair_color]",
			"pattern" = prefs.facial_grad_style,
			"second" = "#[prefs.facial_grad_color]",
		),
	)

/datum/player_menu_page/looks/page_act(datum/player_menu/window, mob/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	var/datum/preferences/prefs = window.prefs
	switch(action)
		if("turn")
			window.turned = turn(window.turned, params["right"] ? 90 : -90)
			return TRUE
		if("slot")
			var/slot = params["slot"]
			if(!isnum(slot) || !prefs.path || slot == prefs.default_slot || !(slot in 1 to prefs.max_slots))
				return FALSE
			prefs.save_character()
			if(!prefs.load_character(slot)) // an empty one
				prefs.random_character()
				prefs.random_looks()
				prefs.real_name = prefs.pref_species.random_name(prefs.gender, TRUE)
				prefs.save_character()
			prefs.save_soon()
			return TRUE
		if("name")
			var/new_name = reject_bad_name(params["name"])
			if(!new_name)
				window.tell(user, "A name has 2 to [MAX_NAME_LEN] letters. It can also have spaces, dots, ' and -.", FALSE, TRUE)
				return TRUE
			prefs.real_name = new_name
		if("random_name")
			prefs.real_name = prefs.pref_species.random_name(prefs.gender, TRUE)
		if("new_name")
			if(prefs.randomise[RANDOM_NAME])
				prefs.randomise -= RANDOM_NAME
			else
				prefs.randomise[RANDOM_NAME] = TRUE
		if("random_looks")
			prefs.random_looks()
		if("people")
			var/people = params["id"]
			if(!(people in GLOB.roundstart_races) || people == prefs.pref_species.id)
				return FALSE
			var/new_species = GLOB.species_list[people]
			prefs.pref_species = new new_species
		if("gender")
			if(!(params["id"] in list(MALE, FEMALE, PLURAL)))
				return FALSE
			prefs.gender = params["id"]
			if(prefs.gender != PLURAL)
				prefs.body_type = prefs.gender
			if(!(prefs.hairstyle in prefs.hair_choices()))
				prefs.hairstyle = pick(prefs.hair_choices())
			if(!(prefs.facial_hairstyle in prefs.beard_choices()))
				prefs.facial_hairstyle = pick(prefs.beard_choices())
		if("body")
			if(!(params["id"] in list(MALE, FEMALE)))
				return FALSE
			prefs.body_type = params["id"]
		if("age")
			if(!isnum(params["age"]))
				return FALSE
			prefs.age = clamp(round(params["age"]), AGE_MIN, AGE_MAX)
		if("tone")
			if(!(params["id"] in GLOB.skin_tones))
				return FALSE
			prefs.skin_tone = params["id"]
		if("tunic")
			if(!(params["id"] in tunic_colours()))
				return FALSE
			prefs.tunic_color = params["id"]
		if("eyes")
			var/colour = short_colour(params["colour"])
			if(!colour)
				return FALSE
			prefs.eye_color = colour
		if("hair")
			if(!hair_act(prefs, params))
				return FALSE
		if("beard")
			if(!beard_act(prefs, params))
				return FALSE
		else
			return FALSE
	prefs.save_soon()
	return TRUE

/// A colour from the client, as the save file has it: "a63". Null when it is none.
/datum/player_menu_page/looks/proc/short_colour(colour)
	if(!istext(colour) || !findtext(colour, GLOB.is_color))
		return null
	return sanitize_hexcolor(colour)

/datum/player_menu_page/looks/proc/hair_act(datum/preferences/prefs, list/params)
	if(params["style"])
		if(!(params["style"] in prefs.hair_choices()))
			return FALSE
		prefs.hairstyle = params["style"]
		return TRUE
	if(params["pattern"])
		if(!(params["pattern"] in GLOB.hair_gradients_list))
			return FALSE
		prefs.hair_grad_style = params["pattern"]
		return TRUE
	var/colour = short_colour(params["colour"] || params["second"])
	if(!colour)
		return FALSE
	if(params["colour"])
		prefs.hair_color = colour
	else
		prefs.hair_grad_color = colour
	return TRUE

/datum/player_menu_page/looks/proc/beard_act(datum/preferences/prefs, list/params)
	if(params["style"])
		if(!(params["style"] in prefs.beard_choices()))
			return FALSE
		prefs.facial_hairstyle = params["style"]
		return TRUE
	if(params["pattern"])
		if(!(params["pattern"] in GLOB.facial_hair_gradients_list))
			return FALSE
		prefs.facial_grad_style = params["pattern"]
		return TRUE
	if(params["as_hair"])
		prefs.facial_hair_color = prefs.hair_color
		return TRUE
	var/colour = short_colour(params["colour"] || params["second"])
	if(!colour)
		return FALSE
	if(params["colour"])
		prefs.facial_hair_color = colour
	else
		prefs.facial_grad_color = colour
	return TRUE

#undef DUMMY_HUMAN_SLOT_PLAYER_MENU
