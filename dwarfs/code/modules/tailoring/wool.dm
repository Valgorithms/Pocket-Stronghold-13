// Shears, and wool from the sheep's back (mobs/sheep.dm) to string for the loom.

/// How long spinning one fleece takes, before the spinner's skill.
#define WOOL_SPIN_TIME (3 SECONDS)
/// Strings from one fleece.
#define WOOL_STRINGS 2

/obj/item/shears
	name = "shears"
	desc = "Two blades on a spring. They cut the wool off a sheep."
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "shears"
	inhand_icon_state = "shears"
	lefthand_file = 'dwarfs/icons/mob/inhand/fishing_left.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/fishing_right.dmi'
	hitsound = 'sound/weapons/bladeslice.ogg'
	item_flags = parent_type::item_flags | ITEM_SMELTABLE
	slot_flags = ITEM_SLOT_BELT
	w_class = WEIGHT_CLASS_SMALL
	force = 5
	throwforce = 5
	atck_type = SHARP
	materials = /datum/material/copper

/obj/item/shears/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/shears/apply_grade(grade_override)
	..()
	toolspeed = max(1.3 - 0.13 * grade, 0.5)

/obj/item/stack/sheet/wool
	name = "wool"
	desc = "A sheep's fleece. Use it in your hand to spin it into string."
	singular_name = "bundle of wool"
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "wool"
	w_class = WEIGHT_CLASS_NORMAL
	merge_type = /obj/item/stack/sheet/wool

/obj/item/stack/sheet/wool/get_fuel()
	return amount * 2

/obj/item/stack/sheet/wool/attack_self(mob/user, modifiers)
	spin(user)

/// user spins all of it into string, one fleece after another. Returns how many fleeces were spun.
/obj/item/stack/sheet/wool/proc/spin(mob/user)
	. = 0
	if(DOING_INTERACTION_WITH_TARGET(user, src))
		return
	to_chat(user, span_notice("You start spinning the wool..."))
	while(!QDELETED(src) && user.is_holding(src))
		user.limb_work_as("spin thread")
		if(!do_after(user, WOOL_SPIN_TIME * user.get_skill_modifier(/datum/skill/tailoring, SKILL_SPEED_MODIFIER), src))
			break
		if(QDELETED(src) || QDELETED(user) || !user.is_holding(src) || !use(1))
			break
		.++
		var/obj/item/stack/sheet/string/string = new(get_turf(user), WOOL_STRINGS, FALSE)
		if(storey_of(user))
			string.set_storey(storey_of(user))
		string.apply_material(/datum/material/cloth/wool)
		user.adjust_experience(/datum/skill/tailoring, 2)
		// Onto the ball that lies there already.
		for(var/obj/item/stack/sheet/string/ball in string.loc)
			if(ball != string && same_storey(ball, string) && string.can_merge(ball))
				string.merge(ball)
				break
	if(.)
		to_chat(user, span_notice("You spin the wool into [. * WOOL_STRINGS] strings."))

/datum/smithing_recipe/shears
	name = "shears"
	result = /obj/item/shears
	cat = SMITHING_RECIPE_TOOLS

#undef WOOL_SPIN_TIME
#undef WOOL_STRINGS
