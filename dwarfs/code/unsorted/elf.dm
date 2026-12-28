/*
 * Elves: taller and slimmer than humans, with pointed ears and no beard. They live in the woods, work
 * wood and cloth, and carry no metal (adventure_town_elves.dm, siege.dm).
 *
 * All pictures of them are cut from the humans' by tools/sprites/create_elves.py: the body, what they wear
 * ("tunic_red_elf"), wounds and wooden limbs. Hats, hair and what they hold or hang on themselves are drawn
 * for dwarves and only moved up here.
 */

/// How much higher than a dwarf's an elf's head and hands are, in pixels.
#define ELF_HIGHER 5

/datum/species/elf
	name = "Elf"
	id = "elf"
	offset_features = list(
		OFFSET_HAIR = list(0, ELF_HIGHER), OFFSET_HEAD = list(0, ELF_HIGHER), OFFSET_HANDS = list(0, ELF_HIGHER), OFFSET_BACK = list(0, ELF_HIGHER),
		OFFSET_BELT = list(0, ELF_HIGHER), OFFSET_S_STORE = list(0, ELF_HIGHER), OFFSET_FACE = list(0, 2)) // the face is drawn for humans
	species_traits = list(EYECOLOR, HAIR, LIPS, HAS_FLESH, HAS_BONE, NO_UNDERWEAR)
	mutant_bodyparts = list("wings" = "None")
	use_skintones = 1
	damage_overlay_type = "elf"
	disliked_food = GROSS | RAW | CLOTH
	liked_food = FRUIT | VEGETABLES
	changesource_flags = MIRROR_BADMIN | WABBAJACK | MIRROR_MAGIC | MIRROR_PRIDE | ERT_SPAWN | RACE_SWAP | SLIME_EXTRACT
	personality_value_biases = list(
		VALUE_NATURE = list(PERSONALITY_VALUE_MIN, ELF_NATURE_MEDIAN, PERSONALITY_VALUE_MAX),
	)

/datum/species/elf/random_name(gender, unique, lastname)
	var/first = GLOB.language_adjectives[pick(GLOB.language_adjectives)]["Elvish"]
	var/last = GLOB.language_nouns[pick(GLOB.language_nouns)]["Elvish"]
	return "[capitalize(first)] [capitalize(last)]"

// ---- ears -------------------------------------------------------------------------

/// Whether this hides the ears of whoever wears it on their head.
/obj/item/proc/covers_ears()
	return TRUE

/obj/item/clothing/head/crown/covers_ears()
	return FALSE

/// The ears lie over the hair and go with it, so they show with every style and move with the head.
/datum/species/elf/handle_hair(mob/living/carbon/human/H, forced_colour)
	. = ..()
	if(!ears_show(H))
		return
	var/list/hair = H.overlays_standing[HAIR_LAYER]
	var/list/standing = hair ? hair.Copy() : list()
	H.remove_overlay(HAIR_LAYER)
	var/mutable_appearance/ears = mutable_appearance('icons/mob/human_face.dmi', "elf_ears", -HAIR_LAYER)
	ears.color = "#[skintone2hex(H.skin_tone)]"
	standing += ears
	H.overlays_standing[HAIR_LAYER] = standing
	H.apply_overlay(HAIR_LAYER)

/datum/species/elf/proc/ears_show(mob/living/carbon/human/H)
	if(!H.get_bodypart(BODY_ZONE_HEAD) || HAS_TRAIT(H, TRAIT_HUSK) || HAS_TRAIT(H, TRAIT_INVISIBLE_MAN))
		return FALSE
	if(H.head?.covers_ears())
		return FALSE
	for(var/obj/item/I in list(H.wear_mask, H.w_uniform))
		if(I.flags_inv & (HIDEHAIR|HIDEEARS))
			return FALSE
	return TRUE

// ---- looks ------------------------------------------------------------------------

/// Puts right what randomize_human() and random_hairstyle() gave H that nobody of this people has.
/datum/species/proc/suit_looks(mob/living/carbon/human/H)
	return

/// Long hair, mostly fair, and no beards.
/datum/species/elf/suit_looks(mob/living/carbon/human/H)
	var/static/list/skins = list("caucasian1" = 5, "caucasian2" = 4, "asian1" = 3, "caucasian3" = 2, "latino" = 2, "mediterranean" = 1, "arab" = 1, "indian" = 1, "african1" = 1)
	var/static/list/hair = list("db8" = 5, "ca6" = 4, "eda" = 2, "ddc" = 3, "b95" = 3, "a84" = 2, "a42" = 2, "753" = 2, "532" = 2, "321" = 1, "111" = 1)
	var/static/list/eyes = list("384" = 4, "5a6" = 3, "47a" = 3, "69b" = 2, "862" = 2, "a72" = 1, "556" = 1)
	H.skin_tone = pickweight(skins)
	H.hair_color = pickweight(hair)
	H.facial_hair_color = H.hair_color
	H.eye_color = pickweight(eyes)
	H.hairstyle = pick(elf_hairstyles(H.gender))
	H.facial_hairstyle = "Shaved"

/// The hair an elf has unless their player wants another.
/proc/elf_hairstyles(gender)
	var/static/list/anybody = list(
		"Long Hair 3", "Long Fringe", "Long Side Part", "Long Over Eye", "Very Long Hair 2", "Very Long with Fringe", "Shoulder-length Hair",
		"Flow Hair", "One Shoulder", "Over Eye", "Curtains", "Kusanagi Hair", "Half-shaved", "Sidecut", "Ponytail 6", "Ponytail (Country)",
		"Ponytail (Short)", "Topknot")
	var/static/list/women = list(
		"Braid (High)", "Braid (Floorlength)", "Hime Cut", "Hime Updo", "Ponytail (High)", "Ponytail (Fringe)", "Ponytail (Side)", "Bun Head 3",
		"Twintails", "Very Long Over Eye", "Bob Hair 4")
	return gender == FEMALE ? anybody + women : anybody

#undef ELF_HIGHER
