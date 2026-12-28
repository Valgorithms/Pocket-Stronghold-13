// Medicine (Fortress Mode), after Dwarf Fortress's health care. Beds, tending and bandages are
// in hospital.dm; what unplayed dwarves do with all this is in dwarf_ai/dwarf_medicine.dm.
// docs/porting/df-medicine.md says what was taken over and what was not.
//
// - A hard blunt blow or a fall can break an arm or a leg. It is useless until it has knit,
//   which takes BONE_KNIT_TIME left alone, a quarter of that in a splint, and less again when
//   the bone was set or the patient is tended in a hospital bed.
// - A crutch in a hand lets somebody with one good leg walk nearly as fast as with two.
// - An open wound is dirty until it is washed with soap or closes. A dirty one can become
//   infected, and an infection costs blood until it is washed, cut out, or the wound closes.
// - Surgery is done with a knife on somebody lying on a surgery table, or less well on another
//   table or in a hospital bed: setting a bone, cutting out an infection, and fitting a wooden
//   arm or leg where one is missing.

/// A splinted bone knits this many times as fast.
#define SPLINT_KNITTING 4
#define BONE_SET_KNITTING 1.5
#define TENDED_KNITTING 2
/// The least damage of one blow that breaks a bone.
#define BONE_BREAK_DAMAGE 10
/// A blow of a blade opens a wound from this much damage on, any other from more.
#define OPEN_WOUND_SHARP 5
#define OPEN_WOUND_BLUNT 12
/// A limb with less damage than this has no open wound left.
#define WOUND_CLOSED 5
/// Chance each second that a dirty wound becomes infected.
#define INFECTION_CHANCE 0.1
/// How much an infection grows each second, and how much it goes down once it is washed or the wound has closed.
#define INFECTION_GROWTH 0.11
#define INFECTION_HEALING 0.17
#define INFECTION_TENDED 0.1
/// Blood that the worst infection costs each second.
#define INFECTION_BLOOD 0.4
/// How long washing an infected wound helps.
#define INFECTION_WASHED_TIME (10 MINUTES)
#define SPLINT_DELAY (4 SECONDS)
#define WASH_DELAY (3 SECONDS)
#define SURGERY_DELAY (8 SECONDS)
#define SURGERY_BOTCHED_DAMAGE 6
/// Slowdown of walking on one leg with a crutch (3 without), and of each wooden leg.
#define CRUTCH_SLOWDOWN 0.8
#define WOODEN_LEG_SLOWDOWN 0.4
#define WOODEN_LIMB_REPAIR 25

GLOBAL_LIST_EMPTY(surgery_tables)

// ---- what is wrong with a limb ---------------------------------------------------

/obj/item/bodypart
	/// Seconds of knitting a broken bone still needs, or 0.
	var/broken = 0
	var/splinted = FALSE
	/// TRUE once surgery put a broken bone right.
	var/bone_set = FALSE
	/// TRUE while it has a wound that was not washed.
	var/open_wound = FALSE
	/// TRUE when a bandage covers the open wound.
	var/covered = FALSE
	/// How bad its infection is, up to INFECTION_MAX, or 0.
	var/infection = 0
	/// world.time until which washing helps against the infection.
	var/washed_until = 0
	/// The item this limb is when it comes off, for a wooden one.
	var/wooden_item

/mob/living/carbon/human
	/// TRUE while some limb is broken, dirty or infected.
	var/injured = FALSE
	/// Who is treating this person now, and until when that counts.
	var/tmp/datum/weakref/carer
	var/tmp/carer_until = 0

/// TRUE for an arm or a leg of flesh and bone.
/obj/item/bodypart/proc/can_break()
	return is_organic_limb() && (body_zone in list(BODY_ZONE_L_ARM, BODY_ZONE_R_ARM, BODY_ZONE_L_LEG, BODY_ZONE_R_LEG))

/// What a blow of brute damage does besides that damage.
/obj/item/bodypart/proc/injure(brute, attack_type)
	var/mob/living/carbon/human/H = owner
	if(!istype(H) || !is_organic_limb() || H.stat == DEAD || HAS_TRAIT(H, TRAIT_NEVER_WOUNDED))
		return
	if(!HAS_TRAIT(H, TRAIT_NOBLEED) && !(NOBLOOD in H.dna?.species?.species_traits))
		if(brute >= ((attack_type == SHARP || attack_type == PIERCE) ? OPEN_WOUND_SHARP : OPEN_WOUND_BLUNT))
			open_wound = TRUE
			covered = FALSE
			H.injured = TRUE
	if(attack_type == BLUNT && brute >= BONE_BREAK_DAMAGE && prob(get_damage() / max_damage * 40 + brute - BONE_BREAK_DAMAGE))
		break_bone()

/// Breaks the bone of this arm or leg. Returns TRUE when it did.
/obj/item/bodypart/proc/break_bone()
	var/mob/living/carbon/human/H = owner
	if(!istype(H) || broken || !can_break())
		return FALSE
	broken = BONE_KNIT_TIME
	splinted = FALSE
	bone_set = FALSE
	H.injured = TRUE
	H.visible_message(span_danger("[H]'s [name] breaks!"), span_userdanger("Your [name] breaks!"))
	playsound(H, 'sound/effects/wounds/crack2.ogg', 60, TRUE)
	ADD_TRAIT(src, TRAIT_PARALYSIS, BROKEN_BONE_TRAIT)
	return TRUE

/obj/item/bodypart/proc/bone_healed()
	broken = 0
	splinted = FALSE
	bone_set = FALSE
	REMOVE_TRAIT(src, TRAIT_PARALYSIS, BROKEN_BONE_TRAIT)

/// Sound again: no broken bone, no dirt, no infection.
/obj/item/bodypart/proc/clear_injuries()
	bone_healed()
	open_wound = FALSE
	covered = FALSE
	infection = 0
	washed_until = 0

/// Knits, heals and festers for delta_time seconds. Returns TRUE while something is left.
/obj/item/bodypart/proc/injury_life(delta_time)
	var/mob/living/carbon/human/H = owner
	var/obj/structure/bed/hospital/bed = H.buckled
	var/tended = istype(bed) && world.time < bed.tended_until
	if(broken)
		var/speed = splinted ? SPLINT_KNITTING : 1
		if(bone_set)
			speed *= BONE_SET_KNITTING
		if(tended)
			speed *= TENDED_KNITTING
		broken = max(broken - delta_time * speed, 0)
		if(!broken)
			bone_healed()
			to_chat(H, span_notice("Your [name] has knit. You can use it again."))
	if(infection)
		var/change = INFECTION_GROWTH
		if(brute_dam < WOUND_CLOSED || world.time < washed_until)
			change = -INFECTION_HEALING
		if(tended)
			change -= INFECTION_TENDED
		infection = clamp(infection + change * delta_time, 0, INFECTION_MAX)
		if(infection)
			// Only a grave infection takes more blood than somebody can spare.
			if(infection >= INFECTION_GRAVE || H.blood_volume > BLOOD_VOLUME_SAFE)
				H.blood_volume = max(H.blood_volume - INFECTION_BLOOD * infection / INFECTION_MAX * delta_time, 0)
			if(DT_PROB(0.5, delta_time))
				to_chat(H, span_warning("Your [name] [infection >= INFECTION_GRAVE ? "burns and stinks. You feel feverish" : "is hot and throbs"]."))
		else
			to_chat(H, span_notice("The infection in your [name] is gone."))
	if(open_wound)
		if(brute_dam < WOUND_CLOSED)
			open_wound = FALSE
			covered = FALSE
		else if(!infection && DT_PROB(INFECTION_CHANCE * (covered ? 0.5 : 1), delta_time))
			infection = 1
			to_chat(H, span_warning("The wound in your [name] looks red and sore."))
	return broken || infection || open_wound

/mob/living/carbon/proc/injury_life(delta_time)
	return

/mob/living/carbon/human/injury_life(delta_time)
	if(!injured)
		return
	var/left = FALSE
	for(var/obj/item/bodypart/BP as anything in bodyparts)
		if(BP.injury_life(delta_time))
			left = TRUE
	injured = left

/mob/living/carbon/human/proc/clear_injuries()
	for(var/obj/item/bodypart/BP as anything in bodyparts)
		BP.clear_injuries()
	injured = FALSE

/// A fall of levels storeys can break a leg.
/mob/living/proc/fall_injury(levels)
	return

/mob/living/carbon/human/fall_injury(levels)
	if(!prob(25 * levels))
		return
	var/obj/item/bodypart/leg = get_bodypart(pick(BODY_ZONE_L_LEG, BODY_ZONE_R_LEG))
	leg?.break_bone()

/// What is wrong with this limb besides its damage, as a list of words.
/obj/item/bodypart/proc/injury_words()
	. = list()
	if(broken)
		. += "broken[bone_set ? ", set" : ""][splinted ? " and splinted" : ""], [max(round(broken / BONE_KNIT_TIME * 100), 1)]% left to knit"
	if(infection)
		. += infection >= INFECTION_GRAVE ? "gravely infected" : infection >= INFECTION_DEEP ? "badly infected" : "infected"
	else if(open_wound)
		. += "not washed"

/// Lines about arms and legs for whoever looks at this person.
/mob/living/carbon/human/proc/injury_examine()
	. = ""
	for(var/obj/item/bodypart/BP as anything in bodyparts)
		if(BP.wooden_item)
			. += "[p_their(TRUE)] [parse_zone(BP.body_zone)] is made of wood[BP.bodypart_disabled ? " and has split" : ""].\n"
		if(BP.broken)
			. += "<B>[p_their(TRUE)] [BP.name] is broken[BP.splinted ? " and in a splint" : ""].</B>\n"
		if(BP.infection >= INFECTION_DEEP)
			. += "<B>[p_their(TRUE)] [BP.name] is swollen and infected.</B>\n"

/// The arms and legs this person lacks.
/mob/living/carbon/human/proc/lost_limbs()
	return get_missing_limbs() & list(BODY_ZONE_L_ARM, BODY_ZONE_R_ARM, BODY_ZONE_L_LEG, BODY_ZONE_R_LEG)

/// The limb user points at when it passes check, else the first of H's that does.
/proc/limb_to_treat(mob/living/user, mob/living/carbon/human/H, datum/callback/check)
	var/obj/item/bodypart/chosen = H.get_bodypart(check_zone(user.zone_selected))
	if(chosen && check.Invoke(chosen))
		return chosen
	for(var/obj/item/bodypart/BP as anything in H.bodyparts)
		if(check.Invoke(BP))
			return BP
	return null

/proc/limb_needs_splint(obj/item/bodypart/BP)
	return BP.broken && !BP.splinted

/proc/limb_needs_washing(obj/item/bodypart/BP)
	return BP.open_wound || (BP.infection && world.time >= BP.washed_until)

/// TRUE when user can still treat limb BP of H after a wait.
/proc/still_treating(mob/living/user, mob/living/carbon/human/H, obj/item/bodypart/BP)
	return !QDELETED(user) && user.stat == CONSCIOUS && !QDELETED(H) && H.stat != DEAD && !QDELETED(BP) && BP.owner == H && user.Adjacent(H) && same_storey(user, H)

// ---- saving ------------------------------------------------------------------------

/// The state of H's limbs for the save: zone to a record. Null when they are all whole.
/proc/save_limbs(mob/living/carbon/human/H)
	. = list()
	for(var/zone in H.lost_limbs())
		.[zone] = list("lost" = TRUE)
	for(var/obj/item/bodypart/BP as anything in H.bodyparts)
		var/list/record = list()
		if(BP.wooden_item)
			record["wooden"] = TRUE
			if(BP.brute_dam || BP.burn_dam)
				record["damage"] = round(BP.brute_dam + BP.burn_dam, 0.1)
		if(BP.broken)
			record["broken"] = round(BP.broken)
			record["splinted"] = BP.splinted
			record["set"] = BP.bone_set
		if(BP.infection)
			record["infection"] = round(BP.infection, 0.1)
		if(BP.open_wound)
			record["dirty"] = TRUE
			record["covered"] = BP.covered
		if(length(record))
			.[BP.body_zone] = record
	return length(.) ? . : null

/// Puts what save_limbs() wrote back on H.
/proc/load_limbs(mob/living/carbon/human/H, list/limbs)
	if(!islist(limbs))
		return
	for(var/zone in limbs)
		var/list/record = limbs[zone]
		var/obj/item/bodypart/BP = H.get_bodypart(zone)
		if(!islist(record) || !BP)
			continue
		if((record["lost"] || record["wooden"]) && BP.can_break())
			BP.drop_limb(TRUE)
			qdel(BP)
			if(!record["wooden"])
				continue
			BP = fit_wooden_limb(H, zone)
			if(BP && isnum(record["damage"]))
				BP.receive_damage(clamp(record["damage"], 0, BP.max_damage), wound_bonus = CANT_WOUND)
			continue
		if(isnum(record["broken"]) && record["broken"] > 0 && BP.can_break())
			BP.broken = min(record["broken"], BONE_KNIT_TIME)
			BP.splinted = !!record["splinted"]
			BP.bone_set = !!record["set"]
			ADD_TRAIT(BP, TRAIT_PARALYSIS, BROKEN_BONE_TRAIT)
		if(isnum(record["infection"]))
			BP.infection = clamp(record["infection"], 0, INFECTION_MAX)
		BP.open_wound = !!record["dirty"]
		BP.covered = !!record["covered"]
		if(BP.broken || BP.infection || BP.open_wound)
			H.injured = TRUE
	H.update_limb_slowdown()

// ---- splints -----------------------------------------------------------------------

/obj/item/stack/splint
	name = "splints"
	desc = "Sticks and strips of cloth. Bind a broken arm or leg to them and it knits four times as fast."
	singular_name = "splint"
	icon = 'dwarfs/icons/items/medicine.dmi'
	icon_state = "splint"
	inhand_icon_state = "splint"
	lefthand_file = 'dwarfs/icons/mob/inhand/medicine_left.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/medicine_right.dmi'
	w_class = WEIGHT_CLASS_SMALL
	max_amount = 5
	novariants = TRUE

/obj/item/stack/splint/attack(mob/living/M, mob/living/user, params)
	if(!ishuman(M) || user.a_intent == INTENT_HARM)
		return ..()
	var/mob/living/carbon/human/H = M
	var/obj/item/bodypart/BP = limb_to_treat(user, H, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(limb_needs_splint)))
	if(!BP)
		to_chat(user, span_notice("[H == user ? "You have" : "[H] has"] no broken arm or leg to splint."))
		return TRUE
	splint(user, H, BP)
	return TRUE

/// user splints limb BP of H. Returns TRUE when done.
/obj/item/stack/splint/proc/splint(mob/living/user, mob/living/carbon/human/H, obj/item/bodypart/BP)
	var/whose = H == user ? user.p_their() : "[H]'s"
	user.visible_message(span_notice("[user] starts splinting [whose] [BP.name]."), span_notice("You start splinting [H == user ? "your" : whose] [BP.name]."))
	user.limb_work_as("treat")
	var/delay = SPLINT_DELAY * user.get_skill_modifier(/datum/skill/medicine, SKILL_SPEED_MODIFIER) * (H == user ? 1.5 : 1)
	if(!do_after(user, delay, H) || QDELETED(src) || !still_treating(user, H, BP) || !limb_needs_splint(BP) || !use(1))
		return FALSE
	BP.splinted = TRUE
	user.adjust_experience(/datum/skill/medicine, rand(4, 8))
	user.visible_message(span_notice("[user] splints [whose] [BP.name]."), span_notice("You splint [H == user ? "your" : whose] [BP.name]."))
	return TRUE

/// Without a carpenter's table: a stick and two bandages make one splint.
/obj/item/stick/proc/make_splint(obj/item/stack/bandage/bandages, mob/living/user)
	if(length(contents))
		to_chat(user, span_warning("Something is stuck on [src]."))
		return
	if(bandages.amount < 2)
		to_chat(user, span_warning("A splint takes two bandages."))
		return
	user.limb_work_as("tinker")
	if(!do_after(user, 3 SECONDS, src) || QDELETED(src) || QDELETED(user) || QDELETED(bandages) || length(contents) || !user.is_holding(bandages) || !user.Adjacent(src) || !same_storey(user, src) || !bandages.use(2))
		return
	var/obj/item/stack/splint/made = storey_new(/obj/item/stack/splint, get_turf(user), storey_of(user))
	to_chat(user, span_notice("You wrap [src] into a splint."))
	qdel(src)
	user.put_in_hands(made)

// ---- crutches ----------------------------------------------------------------------

/obj/item/crutch
	name = "crutch"
	desc = "A stick with a padded bar to lean on. Held in a hand it lets somebody with one good leg walk."
	icon = 'dwarfs/icons/items/medicine.dmi'
	icon_state = "crutch"
	inhand_icon_state = "crutch"
	lefthand_file = 'dwarfs/icons/mob/inhand/medicine_left.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/medicine_right.dmi'
	force = 8
	throwforce = 5
	atck_type = BLUNT
	w_class = WEIGHT_CLASS_BULKY
	attack_verb_continuous = list("whacks", "clubs")
	attack_verb_simple = list("whack", "club")
	materials = /datum/material/wood/pine/treated

/obj/item/crutch/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/crutch/get_fuel()
	return 10

/obj/item/crutch/equipped(mob/user, slot, initial = FALSE)
	. = ..()
	if(isliving(user))
		var/mob/living/L = user
		L.update_limb_slowdown()

/obj/item/crutch/dropped(mob/user, silent = FALSE)
	. = ..()
	if(isliving(user) && !QDELETED(user))
		var/mob/living/L = user
		L.update_limb_slowdown()

/// The slowdown of walking on too few legs.
/mob/living/proc/limb_slowdown()
	. = 0
	if(usable_legs < default_num_legs)
		. = (default_num_legs - usable_legs) * 3
		if(!usable_legs && usable_hands < default_num_hands)
			. += (default_num_hands - usable_hands) * 3

/mob/living/carbon/human/limb_slowdown()
	. = ..()
	if(usable_legs == 1 && default_num_legs == 2 && is_holding_item_of_type(/obj/item/crutch))
		. = CRUTCH_SLOWDOWN
	for(var/zone in list(BODY_ZONE_L_LEG, BODY_ZONE_R_LEG))
		var/obj/item/bodypart/leg = get_bodypart(zone)
		if(leg?.wooden_item && !leg.bodypart_disabled)
			. += WOODEN_LEG_SLOWDOWN

/mob/living/proc/update_limb_slowdown()
	var/slowdown = (movement_type & (FLYING | FLOATING)) ? 0 : limb_slowdown()
	if(slowdown)
		add_or_update_variable_movespeed_modifier(/datum/movespeed_modifier/limbless, multiplicative_slowdown = slowdown)
	else
		remove_movespeed_modifier(/datum/movespeed_modifier/limbless)

// ---- ash and soap ------------------------------------------------------------------

/obj/item/stack/sheet/ash
	name = "ash"
	desc = "What a wood fire leaves. Worked with tallow at a workbench it makes soap."
	singular_name = "handful of ash"
	icon = 'dwarfs/icons/items/components.dmi'
	icon_state = "fertilizer"
	w_class = WEIGHT_CLASS_SMALL
	merge_type = /obj/item/stack/sheet/ash
	novariants = TRUE

/obj/structure
	/// How much wood this has burned since it last gave a handful of ash.
	var/burned_wood = 0

/// Fuel I goes into this fire. Each log's worth of wood leaves a handful of ash beside it.
/obj/structure/proc/leave_ash(obj/item/I)
	if(!istype(I, /obj/item/log) && !istype(I, /obj/item/stack/sheet/planks) && !istype(I, /obj/item/stack/sheet/bark) && !istype(I, /obj/item/stick))
		return
	burned_wood += I.get_fuel()
	var/amount = round(burned_wood / 50)
	var/turf/T = get_turf(src)
	if(amount < 1 || !T)
		return
	burned_wood -= amount * 50
	for(var/obj/item/stack/sheet/ash/heap in storey_contents(T, src))
		if(heap.amount + amount <= heap.max_amount)
			heap.add(amount)
			return
	var/obj/item/stack/sheet/ash/heap = storey_new(/obj/item/stack/sheet/ash, T, storey_of(src))
	if(amount > 1)
		heap.add(amount - 1)
	heap.pixel_y = -10

/obj/item/soap/tallow
	name = "soap"
	desc = "A bar of tallow and ash. A wound washed with it stays clean, and it scrubs floors."
	icon = 'dwarfs/icons/items/medicine.dmi'
	icon_state = "soap_1"
	uses = 20

/obj/item/soap/tallow/ComponentInitialize()
	. = ..()
	qdel(GetComponent(/datum/component/slippery)) // Nobody slips on the hospital's soap.

/obj/item/soap/tallow/examine(mob/user)
	. = ..()
	. += span_notice("It is good for [uses] more washings.")

/obj/item/soap/tallow/update_icon_state()
	icon_state = "soap_[clamp(5 - CEILING(uses / 5, 1), 1, 4)]" // soap_4 is the last sliver.
	return ..()

/obj/item/soap/tallow/decreaseUses(mob/user)
	. = ..()
	if(!QDELETED(src))
		update_appearance()

/obj/item/soap/tallow/attack(mob/living/M, mob/living/user, params)
	if(!ishuman(M) || user.a_intent == INTENT_HARM)
		return ..()
	var/mob/living/carbon/human/H = M
	var/obj/item/bodypart/BP = limb_to_treat(user, H, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(limb_needs_washing)))
	if(!BP)
		return ..() // Washes the person.
	wash_wound(user, H, BP)
	return TRUE

/// user washes the wound in limb BP of H. Returns TRUE when done.
/obj/item/soap/tallow/proc/wash_wound(mob/living/user, mob/living/carbon/human/H, obj/item/bodypart/BP)
	var/whose = H == user ? user.p_their() : "[H]'s"
	user.visible_message(span_notice("[user] starts washing the wound in [whose] [BP.name]."), span_notice("You start washing the wound in [H == user ? "your" : whose] [BP.name]."))
	user.limb_work_as("treat")
	var/delay = WASH_DELAY * user.get_skill_modifier(/datum/skill/medicine, SKILL_SPEED_MODIFIER)
	if(!do_after(user, delay, H) || QDELETED(src) || !still_treating(user, H, BP) || !limb_needs_washing(BP))
		return FALSE
	wash_limb(BP)
	decreaseUses(user)
	user.adjust_experience(/datum/skill/medicine, rand(2, 5))
	user.visible_message(span_notice("[user] washes the wound in [whose] [BP.name]."), span_notice("You wash the wound in [H == user ? "your" : whose] [BP.name]."))
	return TRUE

/proc/wash_limb(obj/item/bodypart/BP)
	BP.open_wound = FALSE
	BP.covered = FALSE
	if(BP.infection)
		BP.washed_until = world.time + INFECTION_WASHED_TIME

// ---- wooden limbs ------------------------------------------------------------------

/obj/item/wooden_limb
	name = "wooden limb"
	icon = 'dwarfs/icons/items/medicine.dmi'
	w_class = WEIGHT_CLASS_NORMAL
	force = 5
	/// Zone to the body part this becomes there.
	var/list/fits = list()

/obj/item/wooden_limb/arm
	name = "wooden arm"
	desc = "An arm of wood and leather with a hook for a hand. It is fitted on a surgery table."
	icon_state = "wooden_arm"
	fits = list(BODY_ZONE_L_ARM = /obj/item/bodypart/l_arm/wooden, BODY_ZONE_R_ARM = /obj/item/bodypart/r_arm/wooden)

/obj/item/wooden_limb/leg
	name = "wooden leg"
	desc = "A peg with a leather cup for the stump. It is fitted on a surgery table."
	icon_state = "wooden_leg"
	fits = list(BODY_ZONE_L_LEG = /obj/item/bodypart/l_leg/wooden, BODY_ZONE_R_LEG = /obj/item/bodypart/r_leg/wooden)

/obj/item/wooden_limb/get_fuel()
	return 10

// Wood feels nothing, so its damage doesn't count against its owner, but split wood is no use.
/obj/item/bodypart/l_arm/wooden
	name = "wooden left arm"
	icon = 'dwarfs/icons/mob/wooden_limbs.dmi'
	icon_state = "human_l_arm"
	status = BODYPART_ROBOTIC
	body_damage_coeff = 0
	biomass = 0
	wooden_item = /obj/item/wooden_limb/arm

/obj/item/bodypart/r_arm/wooden
	name = "wooden right arm"
	icon = 'dwarfs/icons/mob/wooden_limbs.dmi'
	icon_state = "human_r_arm"
	status = BODYPART_ROBOTIC
	body_damage_coeff = 0
	biomass = 0
	wooden_item = /obj/item/wooden_limb/arm

/obj/item/bodypart/l_leg/wooden
	name = "wooden left leg"
	icon = 'dwarfs/icons/mob/wooden_limbs.dmi'
	icon_state = "human_l_leg"
	status = BODYPART_ROBOTIC
	body_damage_coeff = 0
	biomass = 0
	wooden_item = /obj/item/wooden_limb/leg

/obj/item/bodypart/r_leg/wooden
	name = "wooden right leg"
	icon = 'dwarfs/icons/mob/wooden_limbs.dmi'
	icon_state = "human_r_leg"
	status = BODYPART_ROBOTIC
	body_damage_coeff = 0
	biomass = 0
	wooden_item = /obj/item/wooden_limb/leg

/// The picture of a wooden limb on its owner.
/obj/item/bodypart/proc/wooden_limb_icon(dropped)
	var/people = (species_id in list("dwarf", "elf")) ? species_id : "human"
	return list(image('dwarfs/icons/mob/wooden_limbs.dmi', "[people]_[body_zone]", -BODYPARTS_LAYER, dropped ? SOUTH : 0))

/// Gives H the wooden limb that goes at zone. Returns it, or null when it has a limb there.
/proc/fit_wooden_limb(mob/living/carbon/human/H, zone)
	RETURN_TYPE(/obj/item/bodypart)
	if(H.get_bodypart(zone))
		return null
	for(var/obj/item/wooden_limb/kind as anything in subtypesof(/obj/item/wooden_limb))
		kind = new kind
		var/part_type = kind.fits[zone]
		qdel(kind)
		if(!part_type)
			continue
		var/obj/item/bodypart/BP = new part_type
		if(!BP.attach_limb(H, TRUE))
			qdel(BP)
			return null
		H.update_limb_slowdown()
		return BP
	return null

/// The wooden limb of H most in need of mending, or null.
/proc/split_wooden_limb(mob/living/carbon/human/H)
	RETURN_TYPE(/obj/item/bodypart)
	var/worst = 1
	for(var/obj/item/bodypart/BP as anything in H.bodyparts)
		if(BP.wooden_item && BP.get_damage() >= worst)
			worst = BP.get_damage()
			. = BP

/obj/item/stack/sheet/planks/attack(mob/living/M, mob/living/user, params)
	if(!ishuman(M) || user.a_intent == INTENT_HARM)
		return ..()
	var/mob/living/carbon/human/H = M
	var/obj/item/bodypart/BP = split_wooden_limb(H)
	if(!BP)
		return ..()
	mend_wooden_limb(user, H, BP)
	return TRUE

/// user mends the wooden limb BP of H with a plank. Returns TRUE when done.
/obj/item/stack/sheet/planks/proc/mend_wooden_limb(mob/living/user, mob/living/carbon/human/H, obj/item/bodypart/BP)
	user.limb_work_as("tinker")
	if(!do_after(user, 5 SECONDS * user.get_skill_modifier(/datum/skill/carpentry, SKILL_SPEED_MODIFIER), H) || QDELETED(src) || !still_treating(user, H, BP) || !use(1))
		return FALSE
	BP.heal_damage(WOODEN_LIMB_REPAIR, WOODEN_LIMB_REPAIR)
	BP.update_disabled()
	H.update_limb_slowdown()
	H.update_damage_overlays()
	user.visible_message(span_notice("[user] mends [H]'s [BP.name]."), span_notice("You mend [H == user ? "your" : "[H]'s"] [BP.name]."))
	return TRUE

// ---- surgery -----------------------------------------------------------------------

/obj/structure/table/optable/wooden
	desc = "A table under a clean sheet. Lay somebody on it and work on them with a knife."
	icon = 'dwarfs/icons/structures/surgery_table.dmi'
	icon_state = "surgery_table"
	can_buckle = FALSE
	buildstack = /obj/item/stack/sheet/planks
	buildstackamount = 3
	materials = list(PART_PLANKS = /datum/material/wood/pine/treated)

/obj/structure/table/optable/wooden/build_material_icon(_file, state)
	return apply_palettes(..(), islist(materials) ? list(materials[PART_PLANKS]) : materials)

/obj/structure/table/optable/wooden/Initialize(mapload, _buildstack)
	. = ..()
	GLOB.surgery_tables += src

/obj/structure/table/optable/wooden/Destroy()
	GLOB.surgery_tables -= src
	return ..()

/obj/structure/table/optable/wooden/deconstruction_hints(mob/user)
	return ""

/// Who lies on the table, or null.
/obj/structure/table/optable/wooden/proc/lying_patient()
	RETURN_TYPE(/mob/living/carbon/human)
	for(var/mob/living/carbon/human/H in storey_contents(loc, src))
		if(H.body_position == LYING_DOWN)
			return H
	return null

/obj/structure/blueprint/surgery_table
	name = "surgery table"
	desc = "A table where bones are set, infections cut out and wooden limbs fitted."
	target_structure = /obj/structure/table/optable/wooden
	reqs = list(/obj/item/stack/sheet/planks = 6, /obj/item/stack/sheet/cloth = 2)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 90

/// How badly the place H lies in suits surgery: 0 on a surgery table, 1 on another table or in a
/// hospital bed, or null where nobody can be operated on.
/proc/surgery_mess(mob/living/carbon/human/H)
	if(!isturf(H.loc) || H.body_position != LYING_DOWN)
		return null
	if(storey_locate(/obj/structure/table/optable, H.loc, H))
		return 0
	if(istype(H.buckled, /obj/structure/bed/hospital) || storey_locate(/obj/structure/table, H.loc, H))
		return 1
	return null

/// Chance in percent that surgeon's cut goes well.
/proc/surgery_chance(mob/living/surgeon, mess)
	return clamp(55 + 9 * (medicine_level(surgeon) - SKILL_LEVEL_NONE) - 20 * mess, 15, 98)

/// The surgery H needs, as a list of list(kind, zone, what it is called).
/proc/surgery_needed(mob/living/carbon/human/H)
	. = list()
	for(var/obj/item/bodypart/BP as anything in H.bodyparts)
		if(BP.infection >= INFECTION_DEEP)
			. += list(list(SURGERY_CLEAN, BP.body_zone, "Cut the infection out of the [BP.name]"))
		if(BP.broken && !BP.bone_set)
			. += list(list(SURGERY_SET, BP.body_zone, "Set the broken bone in the [BP.name]"))
	for(var/zone in H.lost_limbs())
		. += list(list(SURGERY_FIT, zone, "Fit a wooden [parse_zone(zone)]"))

/// A wooden limb for zone that user holds or that lies within reach, or null.
/proc/wooden_limb_near(mob/living/user, zone)
	RETURN_TYPE(/obj/item/wooden_limb)
	for(var/obj/item/wooden_limb/limb in user.held_items)
		if(limb.fits[zone])
			return limb
	for(var/obj/item/wooden_limb/limb in range(1, user))
		if(limb.fits[zone] && isturf(limb.loc) && user.Adjacent(limb) && same_storey(user, limb))
			return limb
	return null

/// Soap that user carries or that lies within reach, or null.
/proc/soap_near(mob/living/user)
	RETURN_TYPE(/obj/item/soap/tallow)
	for(var/obj/item/soap/tallow/soap in user.GetAllContents())
		return soap
	for(var/obj/item/soap/tallow/soap in range(1, user))
		if(isturf(soap.loc) && user.Adjacent(soap) && same_storey(user, soap))
			return soap
	return null

/// user takes knife to M. Returns TRUE when that was surgery, or was meant to be.
/proc/start_surgery(mob/living/user, mob/living/M, obj/item/knife)
	if(user.a_intent != INTENT_HELP || !ishuman(M) || M == user || M.stat == DEAD || !same_storey(user, M))
		return FALSE
	var/mob/living/carbon/human/H = M
	if(isnull(surgery_mess(H)))
		return FALSE
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(choose_surgery), user, H, knife)
	return TRUE

/proc/choose_surgery(mob/living/user, mob/living/carbon/human/H, obj/item/knife)
	var/list/choices = list()
	for(var/list/need in surgery_needed(H))
		var/picture
		if(need[1] == SURGERY_FIT)
			picture = thing_picture((need[2] in list(BODY_ZONE_L_ARM, BODY_ZONE_R_ARM)) ? /obj/item/wooden_limb/arm : /obj/item/wooden_limb/leg)
		choices += list(pick_line(need, need[3], picture = picture, icon = need[1] == SURGERY_SET ? "bone" : "cut"))
	if(!length(choices))
		to_chat(user, span_notice("[H] needs no surgery."))
		return
	var/mess = surgery_mess(H)
	var/list/need = pick_one(user, "Surgery", "[H] lies [mess ? "on a poor place for surgery" : "on the surgery table"]. Each cut has a [surgery_chance(user, mess)]% chance to go well.", choices)
	if(!need || !can_operate(user, H, knife))
		return
	operate(user, H, knife, need[1], need[2])

/proc/can_operate(mob/living/user, mob/living/carbon/human/H, obj/item/knife)
	return !QDELETED(user) && user.stat == CONSCIOUS && !QDELETED(H) && H.stat != DEAD && !QDELETED(knife) && user.is_holding(knife) && user.Adjacent(H) && same_storey(user, H) && !isnull(surgery_mess(H))

/// user does surgery of kind at zone of H with knife. Returns TRUE when it went well.
/proc/operate(mob/living/user, mob/living/carbon/human/H, obj/item/knife, kind, zone)
	if(kind == SURGERY_FIT && !wooden_limb_near(user, zone))
		to_chat(user, span_warning("You need a wooden [(zone in list(BODY_ZONE_L_ARM, BODY_ZONE_R_ARM)) ? "arm" : "leg"] in a hand or beside you."))
		return FALSE
	if(H.carer_until > world.time && !IS_WEAKREF_OF(user, H.carer))
		to_chat(user, span_warning("Somebody is treating [H] already."))
		return FALSE
	var/delay = SURGERY_DELAY * user.get_skill_modifier(/datum/skill/medicine, SKILL_SPEED_MODIFIER)
	H.carer = WEAKREF(user)
	H.carer_until = world.time + delay + 1 SECONDS
	var/what = kind == SURGERY_FIT ? "stump" : parse_zone(zone)
	user.visible_message(span_notice("[user] starts operating on [H]'s [what]."), span_notice("You start operating on [H]'s [what]."))
	user.limb_work_as("treat")
	. = do_after(user, delay, H)
	if(!QDELETED(H))
		H.carer_until = 0
	if(!. || !can_operate(user, H, knife))
		return FALSE
	var/still = FALSE
	for(var/list/need in surgery_needed(H))
		if(need[1] == kind && need[2] == zone)
			still = TRUE
	var/obj/item/wooden_limb/limb = kind == SURGERY_FIT ? wooden_limb_near(user, zone) : null
	if(!still || (kind == SURGERY_FIT && !limb))
		return FALSE
	var/obj/item/bodypart/BP = H.get_bodypart(zone) || H.get_bodypart(BODY_ZONE_CHEST)
	if(H.stat == CONSCIOUS && prob(40))
		INVOKE_ASYNC(H, TYPE_PROC_REF(/mob, emote), "agony")
	user.adjust_experience(/datum/skill/medicine, rand(8, 14))
	if(!prob(surgery_chance(user, surgery_mess(H))))
		BP.receive_damage(SURGERY_BOTCHED_DAMAGE, wound_bonus = CANT_WOUND)
		cut_open(BP, 6, null, user)
		H.update_damage_overlays()
		user.visible_message(span_warning("[user]'s knife slips in [H]'s [what]!"), span_warning("Your knife slips in [H]'s [what]!"))
		return FALSE
	switch(kind)
		if(SURGERY_SET)
			BP.bone_set = TRUE
		if(SURGERY_CLEAN)
			BP.infection = 0
		if(SURGERY_FIT)
			if(!fit_wooden_limb(H, zone))
				return FALSE
			qdel(limb)
	cut_open(BP, 2, soap_near(user), user)
	user.visible_message(span_notice("[user] finishes the surgery on [H]'s [what]."), span_notice("You finish the surgery on [H]'s [what]."))
	return TRUE

/// The cut in limb BP bleeds, and is dirty unless there is soap to wash it with.
/proc/cut_open(obj/item/bodypart/BP, bleeding, obj/item/soap/tallow/soap, mob/living/surgeon)
	if(!BP.is_organic_limb())
		return
	BP.generic_bleedstacks += bleeding
	if(soap)
		wash_limb(BP)
		soap.decreaseUses(surgeon)
	else if(BP.brute_dam >= WOUND_CLOSED)
		BP.open_wound = TRUE
		BP.covered = FALSE
		var/mob/living/carbon/human/H = BP.owner
		H.injured = TRUE

/obj/item/kitchen/knife/attack(mob/living/M, mob/living/user, params)
	return start_surgery(user, M, src) || ..()

/obj/item/dagger/attack(mob/living/M, mob/living/user, params)
	return start_surgery(user, M, src) || ..()

// ---- recipes -----------------------------------------------------------------------

/datum/crafter_recipe/carpenter_recipe/splint
	name = "splint"
	reqs = list(/obj/item/stick = 2, /obj/item/stack/sheet/cloth = 1)
	result = /obj/item/stack/splint
	result_amount = 2

/datum/crafter_recipe/carpenter_recipe/crutch
	name = "crutch"
	reqs = list(/obj/item/stick = 2, /obj/item/stack/sheet/cloth = 1)
	result = /obj/item/crutch

/datum/crafter_recipe/carpenter_recipe/wooden_leg
	name = "wooden leg"
	reqs = list(/obj/item/stick = 1, /obj/item/stack/sheet/leather = 1)
	result = /obj/item/wooden_limb/leg

/datum/crafter_recipe/carpenter_recipe/wooden_arm
	name = "wooden arm"
	reqs = list(/obj/item/stack/sheet/planks = 1, /obj/item/stack/sheet/leather = 1)
	result = /obj/item/wooden_limb/arm

/datum/crafter_recipe/workbench_recipe/soap
	name = "soap"
	reqs = list(/obj/item/stack/sheet/tallow = 1, /obj/item/stack/sheet/ash = 1)
	result = /obj/item/soap/tallow

#undef SPLINT_KNITTING
#undef BONE_SET_KNITTING
#undef TENDED_KNITTING
#undef BONE_BREAK_DAMAGE
#undef OPEN_WOUND_SHARP
#undef OPEN_WOUND_BLUNT
#undef WOUND_CLOSED
#undef INFECTION_CHANCE
#undef INFECTION_GROWTH
#undef INFECTION_HEALING
#undef INFECTION_TENDED
#undef INFECTION_BLOOD
#undef INFECTION_WASHED_TIME
#undef SPLINT_DELAY
#undef WASH_DELAY
#undef SURGERY_DELAY
#undef SURGERY_BOTCHED_DAMAGE
#undef CRUTCH_SLOWDOWN
#undef WOODEN_LEG_SLOWDOWN
#undef WOODEN_LIMB_REPAIR
