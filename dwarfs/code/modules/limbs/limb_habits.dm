/*
 * Moving limbs, part six: what people do by the way.
 *
 * Talking, pointing, getting dressed, taking things out of a bag, handing things over, and standing about. None of
 * these take the arms away from work or a fight: limb_aside() plays them only for somebody who does nothing else.
 *
 * The movements are the shared core's: core/core/modules/limbs/limb_moves_everyday.dm and limb_moves_furniture.dm.
 */

/// Somebody who has stood still for this long starts to look about.
#define LIMB_IDLE_AFTER (4 SECONDS)
/// The chance of that each time they breathe, in percent.
#define LIMB_IDLE_CHANCE 35

/// When this person last took a step, sat down or got up.
/mob/living/carbon/human/var/tmp/limb_stepped_at = 0

/// TRUE while the limbs of this person have nothing to do.
/mob/living/carbon/human/proc/limbs_at_rest()
	var/obj/effect/limb_rig/person/R = limb_rig
	return !istype(R) || (!R.acting && (R.mode == LIMBS_IDLE || R.mode == LIMBS_SITTING))

/// Plays a movement if the limbs have nothing else to do.
/mob/proc/limb_aside(name, left = FALSE)
	return FALSE

/mob/living/carbon/human/limb_aside(name, left = limb_free_left())
	return name && limbs_at_rest() && limb_act(name, left)

/// TRUE when a gesture is better made with the left hand: the right one is full and the left one is not.
/mob/living/carbon/human/proc/limb_free_left()
	return !!limb_held("r") && !limb_held("l")

// ---- Talking and pointing ----

/// Moves the hands of whoever says message, now and then.
/mob/proc/limb_speak(message, whispered = FALSE)
	return FALSE

/mob/living/carbon/human/limb_speak(message, whispered = FALSE)
	if(whispered)
		return limb_aside("whisper")
	if(copytext_char(message, -1) == "!")
		return prob(60) && limb_aside("shout")
	return prob(50) && limb_aside("talk")

/// Two people talk: this one turns to the other and speaks, and the other nods. A player who is spoken to is not turned.
/mob/living/carbon/human/proc/limbs_chat(mob/living/carbon/human/other)
	if(!istype(other) || !limbs_seen())
		return
	for(var/mob/living/carbon/human/H in list(src, other))
		var/mob/living/carbon/human/partner = H == src ? other : src
		if(H.stat != CONSCIOUS || !H.limbs_at_rest())
			continue
		if((H == src || !H.client) && !H.buckled && !H.ground_rest && get_turf(partner) != H.loc)
			H.face_atom(partner)
		H.limb_aside(H == src ? "talk" : "nod")

/// Points at A, ahead or out to the side it is on.
/mob/proc/limb_point_at(atom/A)
	return FALSE

/mob/living/carbon/human/limb_point_at(atom/A)
	var/turf/T = get_turf(A)
	if(!T || T == loc)
		return limb_aside("point")
	var/way = limb_facing(dir)
	var/to_it = get_dir(src, T)
	if((to_it & way) || (way & (EAST|WEST)))
		return limb_aside("point")
	// Whoever faces south has the west on their right.
	return limb_aside("point out", !!(to_it & (way == SOUTH ? EAST : WEST)))

// ---- Clothes, belts and bags ----

/// The movement of putting something where slots says, or of taking it from there.
/proc/limb_dress_act(slots)
	if(slots & ITEM_SLOT_HEAD)
		return "hat"
	if(slots & (ITEM_SLOT_MASK|ITEM_SLOT_EYES|ITEM_SLOT_EARS|ITEM_SLOT_NECK))
		return "mask"
	if(slots & ITEM_SLOT_FEET)
		return "shoes"
	if(slots & ITEM_SLOT_GLOVES)
		return "gloves"
	if(slots & (ITEM_SLOT_OCLOTHING|ITEM_SLOT_ICLOTHING))
		return "pull on"
	if(slots & ITEM_SLOT_BACK)
		return "draw back"
	if(slots & (ITEM_SLOT_BELT|ITEM_SLOT_LPOCKET|ITEM_SLOT_RPOCKET|ITEM_SLOT_SUITSTORE))
		return "draw hip"
	return null

/// The slot I is worn or carried in, or 0 when it is in a hand or not on this person.
/mob/living/carbon/human/proc/limb_worn_slot(obj/item/I)
	if(I?.loc != src)
		return 0
	var/static/list/slots = list(ITEM_SLOT_BELT, ITEM_SLOT_BACK, ITEM_SLOT_LPOCKET, ITEM_SLOT_RPOCKET, ITEM_SLOT_SUITSTORE, ITEM_SLOT_HEAD, ITEM_SLOT_NECK,
		ITEM_SLOT_MASK, ITEM_SLOT_EYES, ITEM_SLOT_EARS, ITEM_SLOT_FEET, ITEM_SLOT_GLOVES, ITEM_SLOT_OCLOTHING, ITEM_SLOT_ICLOTHING)
	for(var/slot in slots)
		if(get_item_by_slot(slot) == I)
			return slot
	return 0

/// Shows this person putting something on, or taking it off or out.
/mob/proc/limb_dressed(slot)
	return FALSE

/mob/living/carbon/human/limb_dressed(slot)
	// Somebody else's hands do it when they are being stripped.
	if(usr && usr != src)
		return FALSE
	return limb_aside(limb_dress_act(slot))

/// Shows a hand going to bag, worn or not, with something put in or taken out.
/mob/proc/limb_reach_into(atom/bag)
	return FALSE

/mob/living/carbon/human/limb_reach_into(atom/bag)
	if(!bag || bag.loc == src)
		var/slot = limb_worn_slot(bag)
		// One hand goes into the bag that the other holds.
		return slot || !bag ? limb_dressed(slot) : limb_aside("work search")
	return isturf(bag.loc) && limb_act_at(bag, storey_locate(/obj/structure/table, bag.loc, bag) ? "reach" : "put low")

/// Shows somebody setting down what they hold.
/mob/proc/limb_set_down()
	return FALSE

/mob/living/carbon/human/limb_set_down()
	return limb_aside(isturf(loc) && storey_locate(/obj/structure/table, loc, src) ? "put" : "put low", limb_left())

/// Hands something to other, who reaches for it.
/mob/proc/limb_hand_over(mob/living/other)
	return FALSE

/mob/living/carbon/human/limb_hand_over(mob/living/other)
	if(!other || other == src)
		return FALSE
	return limb_act_at(other, "give")

// ---- Animals ----

/// Shows a hand held out to an animal, to stroke it or to feed it.
/mob/living/simple_animal/limb_touch_act()
	return stat == DEAD ? "pick up" : "reach"

/mob/living/simple_animal/limb_use_act(obj/item/I)
	return istype(I, /obj/item/growable) || istype(I, /obj/item/food) || istype(I, /obj/item/storage) ? "hold out" : null

// ---- Lids and doors ----

/// Opens or shuts the lid or the door of A.
/mob/proc/limb_lid(atom/A, name = "lift lid")
	return FALSE

/mob/living/carbon/human/limb_lid(atom/A, name = "lift lid")
	return limb_act_at(A, name)

/// TRUE for what turns in a lock.
/proc/limb_is_key(obj/item/I)
	return istype(I, /obj/item/key) || istype(I, /obj/item/keyring) || istype(I, /obj/item/lock)

/obj/structure/mineral_door/limb_use_act(obj/item/I)
	return limb_is_key(I) ? "turn knob" : ..()

/obj/structure/gate/limb_use_act(obj/item/I)
	return limb_is_key(I) ? "turn knob" : ..()

/obj/structure/closet/limb_use_act(obj/item/I)
	return limb_is_key(I) ? "turn knob" : ..()

// ---- Fires ----

/obj/structure/campfire/use_act = "put low"
/obj/effect/fortress_fire/touch_act = "beat"

/obj/structure/campfire/limb_touch_act()
	if(pot)
		return "put low"
	return burning ? "warm hands" : null

// A pot is hung over the fire with whatever is in it.
/obj/structure/campfire/limb_use_act(obj/item/I)
	if(!pot && (istype(I, /obj/item/reagent_containers/glass/cooking_pot) || istype(I, /obj/item/reagent_containers/glass/pan)))
		return use_act
	return ..()

// ---- Other things ----

/obj/structure/murder_hole/use_act = "put low"
/obj/structure/fence/use_act = "put"

/obj/structure/fence/limb_use_act(obj/item/I)
	return istype(I, /obj/item/flashlight/fueled/lantern) ? ..() : null

/obj/structure/fence/limb_touch_act()
	return length(contents) ? "take down" : null

/obj/structure/storey/dug/limb_touch_act()
	return fluid == "water" ? "cup hands" : null

/obj/item/mop/limb_tool_work = "sweep"
/obj/item/reagent_containers/glass/rag/limb_tool_work = "scrub"

/obj/structure/crafter/carpenter_table/limb_work = "saw"
/obj/structure/crafter/stonecutter_table/limb_work = "chisel"
/obj/structure/crafter/tailor_table/limb_work = "sew"
/obj/structure/crafter/workbench/limb_work = "hammer"

// ---- Standing about ----

/// TRUE while this person stands about where somebody can see it, and so is seen to breathe.
/mob/living/carbon/human/proc/limb_stands_about()
	return body_position != LYING_DOWN && !buckled && !pulledby && !throwing && !ground_rest && !wading && limbs_own_alpha(src) == 255 && limbs_can() && limbs_seen()

/// Has whoever stands about breathe, with a small movement now and then. Called from Life().
/mob/living/carbon/human/proc/limbs_live()
	if(!limb_idle() && !limb_rig && limb_stands_about())
		limbs_breathe()

/// Shows somebody with nothing to do as they stand there: a look round, a scratch, the weight moved over.
/mob/living/carbon/human/proc/limb_idle()
	if(!limb_stepped_at) // they have only just come into the world
		limb_stepped_at = world.time
	if(stat != CONSCIOUS || world.time < limb_stepped_at + LIMB_IDLE_AFTER || a_intent == INTENT_HARM || pulledby || pulling || sneak || wading || !prob(LIMB_IDLE_CHANCE))
		return FALSE
	if(!limbs_at_rest() || body_position == LYING_DOWN || !limbs_can() || !limbs_seen())
		return FALSE
	var/turf/ahead = get_step(src, limb_facing(dir))
	var/obj/structure/campfire/fire = ahead && storey_locate(/obj/structure/campfire, ahead, src)
	var/name = pick(limb_idle_moves(limb_rig?.low, limb_rig?.breathing))
	if(fire?.burning)
		name = "warm hands"
	else if(GLOB.fortress?.location_at(get_turf(src), storey_of(src), FORTRESS_TAVERN))
		name = pick("talk", "laugh", "nod", "chuckle", "look round", "shrug")
	if(!limb_aside(name))
		return FALSE
	var/obj/effect/limb_rig/person/rig = limb_rig
	rig.act_idle = TRUE // it ends as soon as they walk off
	return TRUE

#undef LIMB_IDLE_AFTER
#undef LIMB_IDLE_CHANCE
