// Adventurers (Adventure Mode), after Dwarf Fortress's adventurer mode.
//
// A player makes an adventurer in the lobby: a name, a people (dwarf, human, elf or goblin), a
// background, a trade that sets the outfit, and skills paid from the background's
// points. The sheet is kept in data/adventurers/<ckey>.json and used for every
// adventure the player joins until they change it.
//
// Sheet JSON:
// {"name": "", "race": "dwarf", "gender": "female", "background": "hero",
//  "profession": "Swordsdwarf", "skills": {"sword": 4}}
// A blank name gets a random one of the adventurer's people.
//
// Once an adventurer has set foot in the world the adventure keeps the whole body
// instead (save_dwarf() in fortress_save.dm): wounds, skills, clothes and pack.

#define ADVENTURER_FOLDER "data/adventurers/"

/mob/living/carbon/human
	/// Belongs to an adventure's party: saved with the party, never with the place.
	var/adventurer = FALSE

/// Background id = list(name, skill points, what it means).
/proc/adventurer_backgrounds()
	var/static/list/backgrounds = list(
		"peasant" = list("Peasant", 60, "Little training. The hardest start."),
		"hero" = list("Hero", 140, "Some years of training behind them."),
		"demigod" = list("Demigod", 240, "Trained by the best, and known for it."))
	return backgrounds

/proc/adventurer_races()
	return list("dwarf", "human", "elf", "goblin")

/// The peoples a new adventurer can be of: no elves or goblins in a world made without them.
/proc/adventurer_races_here()
	. = adventurer_races()
	var/list/values = fortress_world()?.params_used?["values"]
	if(!islist(values))
		return
	for(var/race in list("elf", "goblin"))
		if(!isnull(values["race_[race]"]) && !values["race_[race]"])
			. -= race

/// What a player who made no adventurer goes as.
/proc/adventurer_default_sheet()
	return list("name" = "", "race" = "dwarf", "gender" = pick("male", "female"), "background" = "hero",
		"profession" = "Axedwarf", "skills" = list("axe" = SKILL_LEVEL_COMPETENT, "shield" = SKILL_LEVEL_ADEQUATE, "medicine" = SKILL_LEVEL_NOVICE, "climbing" = SKILL_LEVEL_NOVICE))

/// A trade as it reads for race: a human who fights with a sword is no swordsdwarf.
/proc/adventurer_trade_name(profession, race)
	return race == "dwarf" ? profession : replacetext(replacetext(profession, "sdwarf", "sman"), "dwarf", "man")

/// Points a sheet's skills cost.
/proc/adventurer_skill_points(list/sheet)
	. = 0
	var/list/skills = sheet["skills"]
	for(var/id in skills)
		. += embark_skill_cost(skills[id])

/proc/adventurer_points_left(list/sheet)
	return adventurer_backgrounds()[sheet["background"]][2] - adventurer_skill_points(sheet)

/// Checks and cleans a sheet from decoded JSON. Returns the clean sheet, or text
/// saying what is wrong.
/proc/adventurer_check_sheet(list/data)
	if(!islist(data))
		return "not a character"
	var/list/sheet = list("name" = "", "skills" = list())
	if(istext(data["name"]) && length(data["name"]))
		sheet["name"] = fortress_clean_name(data["name"])
		if(!sheet["name"])
			return "a name has 2 to 32 letters, digits, spaces, ' and -"
	if(!(data["race"] in adventurer_races()))
		return "unknown people"
	if(!(data["gender"] in list("male", "female")))
		return "unknown gender"
	if(!(data["background"] in adventurer_backgrounds()))
		return "unknown background"
	if(!(data["profession"] in embark_professions()))
		return "unknown trade"
	for(var/key in list("race", "gender", "background", "profession"))
		sheet[key] = data[key]
	var/list/skills = data["skills"]
	if(!isnull(skills) && !islist(skills))
		return "skills must be an object"
	for(var/id in skills)
		var/level = skills[id]
		if(!(id in embark_skills()))
			return "unknown skill [id]"
		if(!isnum(level) || level != round(level) || level < SKILL_LEVEL_NONE || level > EMBARK_MAX_SKILL)
			return "skill levels run from [SKILL_LEVEL_NONE] to [EMBARK_MAX_SKILL]"
		if(level > SKILL_LEVEL_NONE)
			sheet["skills"][id] = level
	if(adventurer_points_left(sheet) < 0)
		return "the skills cost more than a [sheet["background"]] has"
	return sheet

/// The sheet ckey made, or a plain one.
/proc/adventurer_sheet(ckey)
	var/path = "[ADVENTURER_FOLDER][ckey(ckey)].json"
	if(fexists(path))
		var/list/sheet = adventurer_check_sheet(json_decode(file2text(path)))
		if(islist(sheet))
			return sheet
	return adventurer_default_sheet()

/// Keeps a checked sheet for ckey.
/proc/adventurer_save_sheet(ckey, list/sheet)
	return rustg_file_write(json_encode(sheet), "[ADVENTURER_FOLDER][ckey(ckey)].json")

/// "a dwarven axedwarf", for lists.
/proc/adventurer_sheet_text(list/sheet)
	return "[sheet["name"] || "A nameless [sheet["race"]]"], [sheet["race"]] [lowertext(adventurer_trade_name(sheet["profession"], sheet["race"]))]"

// ---- bodies --------------------------------------------------------------------

/// Sets a fresh body's people. Only dwarves belong on the list of the fortress's
/// dwarves by birth, so everyone else is added or left off by the caller.
/proc/adventure_set_race(mob/living/carbon/human/H, race)
	if(race == "dwarf")
		if(!isdwarf(H))
			H.set_species(/datum/species/dwarf, icon_update = FALSE)
	else if(race == "goblin")
		if(!isgoblin(H))
			H.set_species(/datum/species/goblin, icon_update = FALSE)
		adventure_raise_goblin(H)
	else if(race == "elf")
		if(!iself(H))
			H.set_species(/datum/species/elf, icon_update = FALSE)
	else if(!ishumanbasic(H))
		H.set_species(/datum/species/human, icon_update = FALSE)

/// H grew up among dwarves or humans: other goblins are no friends of theirs, and they speak
/// what is spoken in the towns.
/proc/adventure_raise_goblin(mob/living/carbon/human/H)
	H.faction -= "goblin"
	var/obj/item/organ/tongue/tongue = H.getorganslot(ORGAN_SLOT_TONGUE)
	if(tongue)
		tongue.languages_possible = typecacheof(list(/datum/language/common, /datum/language/dwarven))
	H.remove_language(/datum/language/goblin)
	adventure_teach_tongues(H)

/// What people H is of, as a sheet, a resident or a save names it.
/proc/adventure_race_of(mob/living/carbon/human/H)
	if(isdwarf(H))
		return "dwarf"
	if(iself(H))
		return "elf"
	return isgoblin(H) ? "goblin" : "human"

/proc/adventure_random_name(race, mob/living/carbon/human/H)
	if(race == "dwarf" || race == "elf" || race == "goblin")
		return H.dna.species.random_name(H.gender, TRUE)
	return "[pick(H.gender == FEMALE ? GLOB.first_names_female : GLOB.first_names_male)] [pick(GLOB.last_names)]"

/// The same for somebody who has no body yet.
/proc/adventure_name_for(race, gender)
	if(race != "dwarf" && race != "elf")
		return "[pick(gender == FEMALE ? GLOB.first_names_female : GLOB.first_names_male)] [pick(GLOB.last_names)]"
	var/species = race == "elf" ? /datum/species/elf : /datum/species/dwarf
	var/datum/species/people = new species
	. = people.random_name(gender, TRUE)
	qdel(people)

/// Makes a person of race at T with a name, clothes and, for list(id = level), skills.
/// With asleep it sleeps, still holding what the outfit puts in its hands.
/proc/adventure_make_person(turf/T, race, gender, name, outfit, list/skills, asleep = FALSE)
	var/mob/living/carbon/human/H = new(T)
	if(asleep)
		fortress_put_to_sleep(H) // before anything goes in its hands: falling asleep drops what is held
	adventure_set_race(H, race)
	randomize_human(H)
	if(gender)
		H.gender = gender
		H.body_type = gender
		H.hairstyle = random_hairstyle(gender)
		H.facial_hairstyle = random_facial_hairstyle(gender)
		H.dna.species.suit_looks(H)
	H.real_name = name || adventure_random_name(race, H)
	H.name = H.real_name
	H.dna.real_name = H.real_name
	var/list/known_skills = embark_skills()
	for(var/id in skills)
		H.set_experience(known_skills[id][2], SKILL_EXP_LIST[skills[id]], TRUE)
	if(outfit)
		H.equipOutfit(outfit)
	H.update_body()
	H.update_hair()
	H.update_body_parts()
	return H

/// A new adventurer from a sheet, asleep at T until the player who owns it comes.
/proc/adventurer_make_body(list/sheet, ckey, turf/T)
	var/mob/living/carbon/human/H = adventure_make_person(T, sheet["race"], sheet["gender"], sheet["name"], embark_professions()[sheet["profession"]], sheet["skills"], TRUE)
	H.adventurer = TRUE
	H.fortress_owner = ckey
	H.fortress_profession = adventurer_trade_name(sheet["profession"], sheet["race"])
	GLOB.dwarf_list |= H
	var/obj/item/storage/satchel/pack = new(T)
	new /obj/item/stack/bandage(pack, 5)
	for(var/n in 1 to 3)
		new /obj/item/food/sausage(pack)
	embark_make_supply("beer", pack)
	if(!H.equip_to_slot_if_possible(pack, ITEM_SLOT_BACK, disable_warning = TRUE, bypass_equip_delay_self = TRUE, initial = TRUE))
		H.put_in_hands(pack)
	return H

#undef ADVENTURER_FOLDER
