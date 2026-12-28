/*
 * Moving limbs, part one: what the shared core has to know of the people here to draw them in pieces.
 *
 * core/core/modules/limbs shows somebody through masks as separate arms, legs, trunk and head, and moves only
 * those pieces, so every outfit walks, works and fights without a new icon frame (core/docs/limbs.md).
 * It asks the game through /datum/core_hooks: which masks, where the joints are, what is worn and held.
 *
 * The masks are cut from the naked bodies by tools/sprites/create_limb_masks.py. A new people needs a line there
 * and a /datum/limb_joints here. Creatures on two legs are in limb_creatures.dm.
 */

/// How a person moves on limbs of this kind: the masks that cut them and where they bend. Species without one stay whole.
/datum/species/var/limb_masks = null
/datum/species/var/limb_joints_type = /datum/limb_joints

/datum/species/dwarf
	limb_masks = 'dwarfs/icons/effects/limb_masks_dwarf.dmi'
	limb_joints_type = /datum/limb_joints/dwarf

/datum/species/goblin
	limb_masks = 'dwarfs/icons/effects/limb_masks_goblin.dmi'
	limb_joints_type = /datum/limb_joints/goblin

/datum/species/human
	limb_masks = 'dwarfs/icons/effects/limb_masks_human.dmi'

/datum/species/elf
	limb_masks = 'dwarfs/icons/effects/limb_masks_elf.dmi'
	limb_joints_type = /datum/limb_joints/elf

// Read off the naked bodies: a row counted from the top of the picture is at 15.5 minus that row here.
/datum/limb_joints/dwarf
	crown_y = 10
	neck_y = 3
	shoulder_y = 1
	elbow_y = -3.5
	waist_y = -6.5
	hip_y = -8.5
	hand_y = -8.5
	fist_y = -7
	knee_y = -12
	shoulder_out = 6
	elbow_out = 7.5
	hip_out = 3
	shoulder_back = 3.5
	fill_shift = 5
	hem_from = 26
	long_hem = 29
	wide_row = 24
	hand_columns = list(8, 24)

/datum/limb_joints/goblin
	crown_y = 8.5
	neck_y = 3
	shoulder_y = 1
	elbow_y = -3.5
	waist_y = -5.5
	hip_y = -7.5
	hand_y = -7.5
	fist_y = -6
	knee_y = -11.5
	shoulder_out = 6.5
	elbow_out = 7
	hip_out = 3
	shoulder_back = 3
	fill_shift = 4
	hem_from = 26
	long_hem = 29
	wide_row = 23
	hand_columns = list(8, 24)

// A human with two pixels more leg, and slimmer.
/datum/limb_joints/elf
	crown_y = 16
	neck_y = 8.5
	shoulder_y = 5.5
	elbow_y = 1.5
	waist_y = -2
	hip_y = -3
	hand_y = -5
	fist_y = -2
	knee_y = -9
	shoulder_out = 5
	elbow_out = 5.5
	hip_out = 2
	hem_from = 21
	wide_row = 19
	hand_columns = list(10, 22)

// The pieces have pictures of their own, or none, and block no glow.
/obj/effect/limb_rig/blocks_emissive = FALSE
/obj/effect/limb_rig/icon = null
/obj/effect/limb_piece/blocks_emissive = FALSE
/obj/effect/limb_piece/icon = null
/obj/effect/limb_source/blocks_emissive = FALSE
/obj/effect/limb_source/icon = null
/obj/effect/limb_body/blocks_emissive = FALSE
/obj/effect/limb_body/icon = null
/obj/effect/limb_shadow/blocks_emissive = FALSE

// ---- What the core asks ----

/datum/core_hooks/ps13

/datum/core_hooks/ps13/limb_mask_icon(mob/living/carbon/human/H)
	var/mob/living/simple_animal/beast = H
	if(istype(beast))
		return beast.limb_masks
	return istype(H) ? H.dna?.species?.limb_masks : null

/datum/core_hooks/ps13/limb_joints(mob/living/carbon/human/H)
	/// Kind of joints = the one copy of it everybody of that kind shares.
	var/static/list/kept = list()
	var/mob/living/simple_animal/beast = H // a turned view asks about those without limbs as well
	var/kind = istype(beast) ? beast.limb_masks && beast.limb_joints_type : (istype(H) ? H.dna?.species?.limb_joints_type : null)
	if(!kind)
		return null
	if(!kept[kind])
		kept[kind] = new kind
	return kept[kind]

/datum/core_hooks/ps13/limb_rig_type(mob/M)
	return isanimal(M) ? /obj/effect/limb_rig/person/dweller/creature : /obj/effect/limb_rig/person/dweller

/datum/core_hooks/ps13/limb_gaits()
	return limb_way_sizes() + limb_creature_gaits() + limb_engine_gaits()

/datum/core_hooks/ps13/limb_steps()
	return limb_creature_steps() + limb_engine_steps()

/// People are drawn with overlays alone: the bodyparts, the clothes over them, and in HANDS_LAYER what they hold.
/datum/core_hooks/ps13/limb_state(mob/living/carbon/human/H)
	var/mob/living/simple_animal/beast = H
	if(istype(beast))
		return beast.limb_look()
	if(!istype(H))
		return null
	var/datum/limb_state/state = new
	state.body = 'dwarfs/icons/effects/limb_blank.dmi'
	state.worn = list()
	state.head = list()
	state.hanging = list()
	state.r_held = list()
	state.l_held = list()
	state.strapped = list()
	// The higher its number, the lower a layer lies.
	for(var/layer in TOTAL_LAYERS to 1 step -1)
		var/drawn = H.overlays_standing[layer]
		if(!drawn || layer == HANDS_LAYER)
			continue
		switch(layer)
			if(HAIR_LAYER, HEAD_LAYER, FACEMASK_LAYER, GLASSES_LAYER, EARS_LAYER, TYPING_LAYER)
				state.head += drawn
			else
				state.worn += drawn
				if(layer == SUIT_STORE_LAYER || (layer == BELT_LAYER && !istype(H.belt, /obj/item/storage/belt)))
					state.hanging += drawn
	var/list/robes = H.limb_robes()
	if(robes.len)
		state.skirts = robes
	// One picture for each full hand, in the order of the hands (update_inv_hands).
	var/list/pictures = H.overlays_standing[HANDS_LAYER]
	var/shown = 0
	for(var/i in 1 to length(H.held_items))
		var/obj/item/I = H.held_items[i]
		if(!I)
			continue
		shown++
		if(shown > length(pictures))
			break
		var/right = !(i % 2)
		if(right)
			state.r_held += limb_held_lifted(pictures[shown])
		else
			state.l_held += limb_held_lifted(pictures[shown])
		if(istype(I, /obj/item/shield))
			state.strapped += right ? "r" : "l"
	return state

// A tall people's hands are higher up than the pictures of held things are drawn for (OFFSET_HANDS). A pixel offset stays
// upright while the hand turns, so on moving limbs the transform does the lifting.

/// Returns the picture of a held thing with its transform lifting it instead of its offset.
/proc/limb_held_lifted(mutable_appearance/picture)
	if(!picture.pixel_z)
		return picture
	var/mutable_appearance/lifted = new(picture)
	var/matrix/higher = matrix(picture.transform)
	higher.Translate(0, picture.pixel_z)
	lifted.transform = higher
	lifted.pixel_z = 0
	return lifted

/// The core looks for the handle by pixel_y: gives it the lifted pictures to read with their height there. They are not shown.
/obj/effect/limb_rig/person/dweller/proc/read_lifted()
	for(var/s in held_images)
		var/mutable_appearance/shown = held_images[s]
		var/matrix/higher = shown?.transform
		if(!higher?.f)
			continue
		var/mutable_appearance/read = new(shown)
		read.transform = null
		read.pixel_y += higher.f
		held_images[s] = read

/// The pictures of what this person wears that may hang down over the legs: the core reads from them how far it does.
/mob/living/carbon/human/proc/limb_robes()
	. = list()
	for(var/layer in list(UNIFORM_LAYER, SUIT_LAYER))
		if(overlays_standing[layer])
			. += overlays_standing[layer]

// ---- Keeping up with what is worn ----

/mob/living/carbon/human/apply_overlay(cache_index)
	. = ..()
	limbs_dress_soon()

/mob/living/carbon/human/remove_overlay(cache_index)
	. = ..()
	limbs_dress_soon()

/// Draws the moving limbs afresh once whatever is changing about this person's looks is done.
/mob/living/carbon/human/proc/limbs_dress_soon()
	if(limb_rig)
		addtimer(CALLBACK(src, TYPE_PROC_REF(/mob, limbs_dress)), 0, TIMER_UNIQUE)
