// Clothes that wear out, after Dwarf Fortress's wear.
//
// Cloth and leather clothing has wear from 0 to 100: new, worn, threadbare, tattered, then rags. Every few minutes of play
// the fortress wears down what its dwarves have on (fortress/clothes_needs.dm), more after rough work or rain. Blows wear
// down what they land on. Finer work lasts longer, and leather longer than cloth. Metal and artifacts never wear.
//
// Thread, cloth or scraps mend cloth, and leather mends leather too: by hand, or better beside a tailor's table. Each
// mending leaves the piece a little weaker for good. Rags can only be torn up for what is left in them.
// Nothing is ever taken off anybody because it has worn out.

#define CLOTHES_BLOW_WEAR 1.5
#define CLOTHES_LEATHER_RATE 0.7
#define CLOTHES_GRADE_RATE 0.2
#define CLOTHES_MEND_BY_HAND 25
#define CLOTHES_MEND_AT_TABLE 40
#define CLOTHES_MEND_PER_LEVEL 3
/// Wear that each mending leaves behind for good.
#define CLOTHES_MEND_SCAR 15
/// A mending that would win back less than this is not worth the thread.
#define CLOTHES_MEND_WORTH 5
#define CLOTHES_ROUGH_CAP 20
#define CLOTHES_RAIN_CAP 6

/// Every piece of clothing that can wear out.
GLOBAL_LIST_EMPTY(clothes_that_wear)

/obj/item/clothing
	/// What it is made of, "cloth" or "leather", when it wears out. Null for what never does.
	var/wears_as
	/// How worn it is, from 0 to 100.
	var/wear = 0
	/// How many times it has been mended.
	var/mended = 0
	/// How many scraps, or pieces of leather, are left in it once it is torn up.
	var/scraps = 1
	/// TRUE for an artifact.
	var/never_wears = FALSE
	/// Whether somebody is mending it or tearing it up.
	var/tmp/in_work = FALSE

/obj/item/clothing/under/tunic
	wears_as = "cloth"
	scraps = 3

/obj/item/clothing/under/smith
	wears_as = "cloth"
	scraps = 2

/obj/item/clothing/under/loincloth
	wears_as = "cloth"

/obj/item/clothing/shoes/boots
	wears_as = "cloth"

/obj/item/clothing/shoes/leather_boots
	wears_as = "leather"

/obj/item/clothing/gloves/leather
	wears_as = "leather"

/obj/item/clothing/suit/leather_vest
	wears_as = "leather"
	scraps = 2

/obj/item/clothing/head/leather_helmet
	wears_as = "leather"

// ---- how worn it is ------------------------------------------------------------------------

/obj/item/clothing/proc/wears_out()
	return wears_as && !never_wears

/obj/item/clothing/proc/wear_stage()
	if(wear >= CLOTHES_RAGS_AT)
		return CLOTHES_RAGS
	if(wear >= CLOTHES_TATTERED_AT)
		return CLOTHES_TATTERED
	if(wear >= CLOTHES_THREADBARE_AT)
		return CLOTHES_THREADBARE
	return wear >= CLOTHES_WORN_AT ? CLOTHES_WORN : CLOTHES_NEW

/// "threadbare" and so on, or null for a new piece.
/obj/item/clothing/proc/wear_word()
	var/static/list/words = list("worn", "threadbare", "tattered", "in rags")
	var/stage = wear_stage()
	return stage ? words[stage] : null

/// The share of its value that is left.
/obj/item/clothing/proc/wear_share()
	var/static/list/shares = list(1, 0.75, 0.5, 0.25, 0.1)
	return shares[wear_stage() + 1]

/// Whoever has it on, or null.
/obj/item/clothing/proc/wearer()
	RETURN_TYPE(/mob/living/carbon/human)
	var/mob/living/carbon/human/H = loc
	return istype(H) && (H.limb_worn_slot(src) & slot_flags) ? H : null

/// Wears it by amount, less for finer work and leather. Tells whoever has it on when it looks worse for it.
/obj/item/clothing/proc/add_wear(amount)
	if(amount <= 0 || !wears_out() || wear >= CLOTHES_RAGS_AT)
		return
	amount /= 1 + CLOTHES_GRADE_RATE * (max(grade || 1, 1) - 1)
	if(wears_as == "leather")
		amount *= CLOTHES_LEATHER_RATE
	var/before = wear_stage()
	wear = min(wear + amount, CLOTHES_RAGS_AT)
	var/stage = wear_stage()
	if(stage == before)
		return
	update_appearance()
	var/mob/living/carbon/human/H = wearer()
	if(!H)
		return
	if(stage >= CLOTHES_THREADBARE)
		to_chat(H, span_warning("Your [name] [gender == PLURAL || istype(src, /obj/item/clothing/shoes) || istype(src, /obj/item/clothing/gloves) ? "are" : "is"] [wear_word()] now."))
	H.clothes_thoughts()

/obj/item/clothing/proc/wear_mark()
	var/static/list/marks = list("worn", "threadbare", "tattered", "rags")
	return mutable_appearance('dwarfs/icons/items/worn_clothes.dmi', marks[wear_stage()], appearance_flags = RESET_COLOR)

/// What a closer look shows of its mendings, and what can be done with it. Its name says how worn it is.
/obj/item/clothing/proc/wear_words()
	. = list()
	if(!wears_as)
		return
	if(mended)
		. += span_notice("It has been mended [mended == 1 ? "once" : "[mended] times"].")
	if(mending_leaves(CLOTHES_MEND_AT_TABLE) <= wear - CLOTHES_MEND_WORTH && wear_stage() < CLOTHES_RAGS)
		. += span_notice("Use thread, cloth[wears_as == "leather" ? ", scraps or leather" : " or scraps"] on it to mend it. It mends better beside a tailor's table.")
	if(can_tear_up())
		. += span_notice("Use it in hand to tear it up for [wears_as == "leather" ? "leather" : "scraps"].")

/// Blows, burns and arrows wear down the outermost piece over the part they land on.
/mob/living/carbon/human/proc/wear_clothes_by_blow(zone, damage)
	if(damage < 1 || is_child())
		return
	var/covers = NONE
	for(var/flag in zone2body_parts_covered(zone))
		covers |= flag
	for(var/obj/item/clothing/C in list(wear_suit, head, gloves, shoes, w_uniform))
		if(C.body_parts_covered & covers)
			C.add_wear(CLOTHES_BLOW_WEAR * clamp(damage / 10, 0.5, 2))
			return

/mob/living/carbon/human
	/// How much rough work it has done since its clothes were last looked at.
	var/tmp/rough_work = 0
	/// How often it stood in the rain since then.
	var/tmp/rained_on = 0

/// Notes that work of this kind was done.
/mob/proc/note_rough_work(skill)
	return

/mob/living/carbon/human/note_rough_work(skill)
	var/static/list/rough = list(
		/datum/skill/mining = TRUE, /datum/skill/logging = TRUE, /datum/skill/masonry = TRUE, /datum/skill/carpentry = TRUE,
		/datum/skill/construction = TRUE, /datum/skill/smithing = TRUE, /datum/skill/farming = TRUE, /datum/skill/butchering = TRUE,
		/datum/skill/skinning = TRUE, /datum/skill/climbing = TRUE, /datum/skill/siege_engines = TRUE, /datum/skill/pottery = TRUE)
	if(rough[skill])
		rough_work = min(rough_work + 1, CLOTHES_ROUGH_CAP)

/mob/living/proc/soak_clothes()
	return

/mob/living/carbon/human/soak_clothes()
	rained_on = min(rained_on + 1, CLOTHES_RAIN_CAP)

/// How fast H wears out its clothes, 1 being an ordinary life. Everybody is a little different, so a fortress's clothes
/// don't all fail in the same season.
/mob/living/carbon/human/proc/clothes_wear_rate()
	var/habit = hex2num(copytext(md5(fortress_identity_key(src)), 1, 3)) / 255
	return (0.85 + 0.3 * habit) * (1 + 0.5 * rough_work / CLOTHES_ROUGH_CAP + 0.5 * rained_on / CLOTHES_RAIN_CAP)

/// Wears down all it has on by minutes of play.
/mob/living/carbon/human/proc/wear_clothes(minutes)
	var/amount = 100 * minutes / CLOTHES_LIFE_MINUTES * clothes_wear_rate()
	rough_work = 0
	rained_on = 0
	for(var/obj/item/clothing/C in list(w_uniform, wear_suit, head, gloves, shoes))
		C.add_wear(amount)

// ---- mending -------------------------------------------------------------------------------

/// Whether I is something to mend this with.
/obj/item/clothing/proc/mends_with(obj/item/I)
	if(!wears_as)
		return FALSE
	if(istype(I, /obj/item/stack/sheet/string) || istype(I, /obj/item/stack/sheet/cloth) || istype(I, /obj/item/stack/sheet/scraps))
		return TRUE
	return wears_as == "leather" && istype(I, /obj/item/stack/sheet/leather)

/// The wear left after a mending that wins back gain.
/obj/item/clothing/proc/mending_leaves(gain)
	return max(wear - gain, CLOTHES_MEND_SCAR * (mended + 1))

/// The tailor's table user stands at, or null.
/proc/tailor_table_near(mob/user)
	RETURN_TYPE(/obj/structure/crafter/tailor_table)
	for(var/obj/structure/crafter/tailor_table/table in range(1, user))
		if(same_storey(user, table))
			return table

/// How much wear user wins back where it stands.
/proc/mending_skill(mob/user)
	return (tailor_table_near(user) ? CLOTHES_MEND_AT_TABLE : CLOTHES_MEND_BY_HAND) + CLOTHES_MEND_PER_LEVEL * max(user.get_skill_level(/datum/skill/tailoring) - 1, 0)

/// Why user can't mend it, or null.
/obj/item/clothing/proc/mending_refusal(mob/user)
	if(in_work)
		return "Somebody is already at work on [src]."
	if(wear_stage() == CLOTHES_RAGS)
		return "[capitalize(name)] can't be mended any more."
	if(!wear_stage())
		return "[capitalize(name)] needs no mending."
	if(mending_leaves(mending_skill(user)) > wear - CLOTHES_MEND_WORTH)
		return "[capitalize(name)] has been mended so often that another patch won't help."

/// TRUE while user can still reach this and the material it mends it with.
/obj/item/clothing/proc/mending_goes_on(mob/user, obj/item/stack/material, atom/place, atom/material_place)
	return !QDELETED(src) && !QDELETED(material) && loc == place && material.loc == material_place && within_reach(user, src, 1) && within_reach(user, material, 1)

/// Has user mend it with one piece of material. TRUE when it was mended.
/obj/item/clothing/proc/mend(mob/living/user, obj/item/stack/material)
	if(!istype(user) || !istype(material) || !mends_with(material) || user.incapacitated())
		return FALSE
	var/refusal = mending_refusal(user)
	if(refusal)
		to_chat(user, span_warning(refusal))
		return FALSE
	var/atom/place = loc
	var/atom/material_place = material.loc
	if(!mending_goes_on(user, material, place, material_place))
		return FALSE
	in_work = TRUE
	user.visible_message(span_notice("[user] starts mending [src]."), span_notice("You start mending [src]..."))
	user.limb_work_as("sew")
	var/time = (tailor_table_near(user) ? 6 SECONDS : 10 SECONDS) * user.get_skill_modifier(/datum/skill/tailoring, SKILL_SPEED_MODIFIER)
	var/done = do_after(user, time, src, extra_checks = CALLBACK(src, PROC_REF(mending_goes_on), user, material, place, material_place))
	if(QDELETED(src))
		return FALSE
	in_work = FALSE
	if(!done || QDELETED(user) || !mending_goes_on(user, material, place, material_place) || mending_refusal(user) || !material.use(1))
		return FALSE
	wear = mending_leaves(mending_skill(user))
	mended++
	update_appearance()
	user.adjust_experience(/datum/skill/tailoring, 8)
	to_chat(user, span_notice("You mend [src]."))
	wearer()?.clothes_thoughts()
	return TRUE

/// Something to mend I with that user has in hand, on its belt or back, or beside it, or null.
/proc/mending_material_near(mob/living/user, obj/item/clothing/I)
	RETURN_TYPE(/obj/item/stack)
	var/list/near = user.held_items.Copy()
	if(ishuman(user))
		near += dwarf_ai_stowed_items(user)
	for(var/obj/item/stack/S in range(1, user))
		if(isturf(S.loc) && same_storey(user, S))
			near += S
	for(var/kind in list(/obj/item/stack/sheet/scraps, /obj/item/stack/sheet/string, /obj/item/stack/sheet/cloth, /obj/item/stack/sheet/leather))
		for(var/obj/item/stack/S in near)
			if(istype(S, kind) && I.mends_with(S))
				return S

/// A worn piece is laid on the table to be mended, unless the table waits for it.
/obj/structure/crafter/tailor_table/attackby(obj/item/I, mob/user, params)
	var/obj/item/clothing/C = I
	if(user.a_intent == INTENT_HARM || !istype(C) || !C.wears_as || (selected_recipe && is_item_required(C)))
		return ..()
	var/refusal = C.mending_refusal(user)
	var/obj/item/stack/material = refusal ? null : mending_material_near(user, C)
	if(!material)
		to_chat(user, span_warning(refusal || "You need thread, cloth or scraps at hand to mend [C]."))
		return TRUE
	// Out of a bag and onto the floor beside it.
	if(istype(material.loc, /obj/item) && !SEND_SIGNAL(material.loc, COMSIG_TRY_STORAGE_TAKE, material, get_turf(user)))
		return TRUE
	if(isturf(material.loc) && !same_storey(user, material))
		material.set_storey(storey_of(user))
	C.mend(user, material)
	return TRUE

// ---- tearing up ----------------------------------------------------------------------------

/// Clean pieces of old clothing. They mend clothes and make bandages, rags and paper.
/obj/item/stack/sheet/scraps
	name = "cloth scraps"
	desc = "Pieces of worn-out clothing. They can patch other clothes, or be made into bandages, rags or paper."
	singular_name = "cloth scrap"
	icon = 'dwarfs/icons/items/worn_clothes.dmi'
	icon_state = "scraps"
	w_class = WEIGHT_CLASS_NORMAL
	materials = /datum/material/cloth
	novariants = TRUE

/obj/item/stack/sheet/scraps/get_fuel()
	return amount

/obj/item/clothing/proc/can_tear_up()
	return wears_out() && wear_stage() >= CLOTHES_TATTERED

/obj/item/clothing/attack_self(mob/user)
	if(!can_tear_up())
		return ..()
	tear_up(user)
	return TRUE

/// Has user tear it up in its hands. TRUE when it did.
/obj/item/clothing/proc/tear_up(mob/living/user)
	if(!istype(user) || in_work || !can_tear_up() || !(src in user.held_items))
		return FALSE
	in_work = TRUE
	user.limb_work_as("sew")
	var/done = do_after(user, 3 SECONDS, src)
	if(QDELETED(src))
		return FALSE
	in_work = FALSE
	if(!done || QDELETED(user) || !can_tear_up() || !(src in user.held_items))
		return FALSE
	var/kind = wears_as == "leather" ? /obj/item/stack/sheet/leather : /obj/item/stack/sheet/scraps
	var/amount = scraps
	var/turf/T = get_turf(user)
	to_chat(user, span_notice("You tear up [src]."))
	playsound(T, 'sound/items/handling/cloth_drop.ogg', 40, TRUE)
	qdel(src)
	var/obj/item/stack/pieces = new kind(null, amount)
	if(!user.put_in_hands(pieces) && !QDELETED(pieces))
		pieces.set_storey(storey_of(user))
	return TRUE

/// Another way to make something, out of scraps. Orders and mandates ask for the thing itself.
/datum/crafter_recipe/var/out_of_scraps = FALSE

/datum/crafter_recipe/tailor_recipe/bandages/scraps
	name = "bandages out of scraps"
	reqs = list(/obj/item/stack/sheet/scraps = 2)
	out_of_scraps = TRUE

/datum/crafter_recipe/tailor_recipe/rag/scraps
	name = "rag out of scraps"
	reqs = list(/obj/item/stack/sheet/scraps = 1)
	out_of_scraps = TRUE

/datum/crafter_recipe/scribe_recipe/paper_quire/scraps
	name = "paper quire out of scraps"
	reqs = list(/obj/item/stack/sheet/scraps = 3)
	out_of_scraps = TRUE

/// The recipe that makes the same thing out of scraps, when H has enough of them in sight or a workshop is set to it already.
/proc/dwarf_ai_scraps_recipe(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, recipe)
	var/static/list/out_of_scraps = list(
		/datum/crafter_recipe/tailor_recipe/bandages = /datum/crafter_recipe/tailor_recipe/bandages/scraps,
		/datum/crafter_recipe/tailor_recipe/rag = /datum/crafter_recipe/tailor_recipe/rag/scraps,
		/datum/crafter_recipe/scribe_recipe/paper_quire = /datum/crafter_recipe/scribe_recipe/paper_quire/scraps)
	var/other = out_of_scraps[recipe]
	if(!other)
		return recipe
	for(var/obj/structure/crafter/workshop in range(15, H))
		if(workshop.selected_recipe?.type == other && same_storey(H, workshop))
			return other
	var/list/reqs = dwarf_craft_recipe_reqs(other)
	var/obj/item/stack/scraps = dwarf_craft_find_part(H, controller, /obj/item/stack/sheet/scraps)
	return scraps?.amount >= reqs[/obj/item/stack/sheet/scraps] ? other : recipe

#undef CLOTHES_BLOW_WEAR
#undef CLOTHES_LEATHER_RATE
#undef CLOTHES_GRADE_RATE
#undef CLOTHES_MEND_BY_HAND
#undef CLOTHES_MEND_AT_TABLE
#undef CLOTHES_MEND_PER_LEVEL
#undef CLOTHES_MEND_SCAR
#undef CLOTHES_MEND_WORTH
#undef CLOTHES_ROUGH_CAP
#undef CLOTHES_RAIN_CAP
