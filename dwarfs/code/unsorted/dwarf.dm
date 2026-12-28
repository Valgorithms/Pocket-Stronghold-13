/datum/species/dwarf
	name = "Dwarf"
	id = "dwarf"
	species_traits = list(EYECOLOR, HAIR, FACEHAIR, LIPS, NO_UNDERWEAR, TRAIT_ALCOHOL_TOLERANCE)
	mutant_bodyparts = list("mcolor" = "FFF", "wings" = "None")
	use_skintones = 1
	sexes = FALSE
	changesource_flags = MIRROR_BADMIN | WABBAJACK | MIRROR_MAGIC | MIRROR_PRIDE | ERT_SPAWN | RACE_SWAP | SLIME_EXTRACT
	mutantlungs = /obj/item/organ/lungs/dwarven
	mutanttongue = /obj/item/organ/tongue/dwarven
	mutantliver = /obj/item/organ/liver/dwarven
	mutanteyes = /obj/item/organ/eyes/dwarf
	species_language_holder = /datum/language_holder/dwarf
	cave_adapts = TRUE
	personality_facet_biases = list(
		FACET_GREED = list(PERSONALITY_FACET_MIN, DWARF_GREED_MEDIAN, PERSONALITY_FACET_MAX),
	)
	personality_value_biases = list(
		VALUE_CRAFTSMANSHIP = list(PERSONALITY_VALUE_MIN, DWARF_CRAFTSMANSHIP_MEDIAN, PERSONALITY_VALUE_MAX),
	)

/datum/species/dwarf/check_roundstart_eligible()
	return TRUE

/datum/species/dwarf/on_species_gain(mob/living/carbon/human/C, datum/species/old_species, pref_load)
	GLOB.dwarf_list += C
	RegisterSignal(C, COMSIG_PARENT_EXAMINE, PROC_REF(on_dwarf_examine))
	RegisterSignal(C, COMSIG_LIVING_DEATH, PROC_REF(on_dwarf_death))
	RegisterSignal(C, COMSIG_MOB_APPLY_DAMAGE, PROC_REF(on_dwarf_damaged))
	. = ..()

/datum/species/dwarf/on_species_loss(mob/living/carbon/human/C, datum/species/new_species, pref_load)
	GLOB.dwarf_list -= C
	C.cave_adaptation = 0
	UnregisterSignal(C, list(COMSIG_PARENT_EXAMINE, COMSIG_LIVING_DEATH, COMSIG_MOB_APPLY_DAMAGE))
	. = ..()

/datum/species/dwarf/on_species_destroy(mob/living/carbon/human/C)
	GLOB.dwarf_list -= C
	UnregisterSignal(C, list(COMSIG_PARENT_EXAMINE, COMSIG_LIVING_DEATH, COMSIG_MOB_APPLY_DAMAGE))
	. = ..()

/// Notifies an offline dwarf owner via Discord when their dwarf dies while they are away.
/datum/species/dwarf/proc/on_dwarf_death(mob/living/carbon/human/source, gibbed)
	SIGNAL_HANDLER
	if(!source || source.client || !source.fortress_owner)
		return
	ps13_send_player_notice(source.fortress_owner, "died", "[source.real_name] died while you were away.")

/// Notifies an offline dwarf owner via Discord when their dwarf takes significant damage while away.
/datum/species/dwarf/proc/on_dwarf_damaged(mob/living/carbon/human/source, damage, damagetype)
	SIGNAL_HANDLER
	if(!source || source.client || !source.fortress_owner || !isnum(damage) || damage < 10)
		return
	if(TIMER_COOLDOWN_CHECK(source, COOLDOWN_DISCORD_HURT_NOTICE))
		return
	TIMER_COOLDOWN_START(source, COOLDOWN_DISCORD_HURT_NOTICE, 2 MINUTES)
	ps13_send_player_notice(source.fortress_owner, "hurt", "[source.real_name] was hurt while you were away.")

/// Appends dwarf-specific fortress status (family, notable personality traits and cave adaptation) on examine.
/datum/species/dwarf/proc/on_dwarf_examine(mob/living/carbon/human/source, mob/user, list/examine_list)
	SIGNAL_HANDLER
	var/list/family = GLOB.fortress.family_notes(source)
	if(length(family))
		examine_list += span_notice("[source.p_they(TRUE)] [english_list(family)].")
	var/datum/personality_profile/profile = source.ensure_personality()
	var/list/traits = profile.summary_traits()
	if(length(traits))
		examine_list += span_notice("Notable traits: [traits.Join(", ")].")
	switch(source.cave_adaptation_stage())
		if(CAVE_ADAPTATION_STAGE_IRRITATED)
			examine_list += span_warning("[source.p_they(TRUE)] [source.p_are()] pale from time underground and will be irritated by the sun.")
		if(CAVE_ADAPTATION_STAGE_NAUSEATED)
			examine_list += span_boldwarning("[source.p_they(TRUE)] [source.p_are()] deeply cave-adapted and will be nauseated by the sun.")

/datum/species/dwarf/handle_chemicals(datum/reagent/chem, mob/living/carbon/human/H)
	if(!..())
		if(istype(chem, /datum/reagent/consumable/ethanol))
			H.heal_bodypart_damage(0.5,0.5,0.5)
			return FALSE

/datum/species/dwarf/random_name(gender,unique,lastname)
	return dwarf_name()

/datum/species/dwarf/on_adjust_hydration(mob/living/carbon/human/C, change, reagent_type)
	if(!reagent_type)
		return
	if(ispath(reagent_type, /datum/reagent/consumable/ethanol))
		SEND_SIGNAL(C, COMSIG_ADD_MOOD_EVENT, "drank_booze", /datum/mood_event/drank_booze)
		GLOB.fortress.satisfy_need(C, NEED_DRINK)
	else if(ispath(reagent_type, /datum/reagent/water)) //should be done somehow else
		SEND_SIGNAL(C, COMSIG_ADD_MOOD_EVENT, "drank_no_booze", /datum/mood_event/drank_no_booze)

/obj/item/organ/eyes/dwarf
	eye_icon_state = "eyes_dwarf"

// Dwarven tongue, they only know their language.
/obj/item/organ/tongue/dwarven
	name = "nol"
	var/static/list/dwarvenLang = typecacheof(list(/datum/language/dwarven))

/obj/item/organ/tongue/dwarven/Initialize(mapload)
	. = ..()
	languages_possible = dwarvenLang

/obj/item/organ/lungs/dwarven
	name = "dwarven lungs"
	desc = "A pair of quite small lungs. They look different than normal human's ones."

/obj/item/organ/liver/dwarven
	name = "dwarven liver"
	desc = "It looks different than normal human's ones."
	alcohol_tolerance = 0

/datum/language/dwarven
	name = "Dwarfen"
	desc = "An ancient language which is still used by some individuals."
	key = "w"
	syllables = list(
		"etag", "gekur", "tol", "gudos", "geth", "udiz", "zalud", "showeh", "ver", "zilir",
		"eshobak", "samurak", "asdobak", "fosak", "shoveth", "tangak", "dogak", "ashokak", "gethak", "slisak", "mulonak",
		"wadag", "vasag", "udosag", "longudosag", "wanag", "hivag", "wilkag",
		"asdob", "nir", "nob", "mes", "vor", "fim", "gat", "zyn", "att", "nog", "zez", "eshob", "asdob",
		"og", "get", "zal", "yd", "lok", "ad", "nat", "gat", "mit", "des", "shyg", "kul", "gat", "gad", "zis",
		"deb", "koshmot", "legon", "raz", "lanzil", "gim", "gamil", "datlad", "tat", "gelut", "gakit", "tomus", "tizot", "rirnol",
		"med", "kulet", "ngalak", "kuthdeng", "cenath", "ustos", "oshnel", "nural", "nazush"
	)
	space_chance = 35
	icon_state = "dwarf"

/datum/language_holder/dwarf
	understood_languages = list(/datum/language/dwarven = list(LANGUAGE_ATOM))
	spoken_languages = list(/datum/language/dwarven = list(LANGUAGE_ATOM))
