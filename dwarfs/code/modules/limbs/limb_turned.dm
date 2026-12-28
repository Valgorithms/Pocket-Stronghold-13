// Moving limbs in a turned or tilted view (core/core/modules/free_view/).
//
// Such a view draws everybody near it through pictures of its own. While they stand still the picture is of the
// person. Limbs hang on their person and are see-through proof, so they would be drawn a second time, flat on the
// ground: they are drawn to a hidden picture of their own instead, which the view stands upright.

/datum/core_hooks/ps13/limb_view_watched(atom/movable/V)
	if(!V?.render_target)
		return FALSE
	var/mob/who
	if(istype(V, /obj/effect/limb_between))
		var/obj/effect/limb_between/B = V
		who = B.main?.owner
	else if(istype(V, /obj/effect/limb_rig))
		var/obj/effect/limb_rig/R = V
		who = R.owner
	if(!who)
		return FALSE
	for(var/client/C as anything in GLOB.clients)
		if(C.free_view?.person_sources[who] == V.render_target)
			return TRUE
	return FALSE

/// Draws this mob's limbs to a hidden picture of their own while turned views show the mob, and on the mob again after.
/mob/proc/limbs_to_picture()
	var/obj/effect/limb_rig/R = limb_rig
	if(!R)
		return
	if(creature_depth_hidden)
		creature_depth_loose = FALSE // the rig gives the grouping back when it goes (give_back())
	else
		// Kept in one piece with their own picture, which is see-through now, the limbs would not be seen either.
		appearance_flags &= ~KEEP_TOGETHER
	R.to_picture(creature_depth_hidden)
	if(creature_depth_hidden)
		limbs_release_body()
	else if(!R.hung)
		R.hang(TRUE)
		R.catch_up()
	creature_depth_retarget()

/// Cut-up limbs need nothing of the mob's own hidden picture: lets go of it.
/mob/proc/limbs_release_body()
	if(!creature_depth_hidden || !limb_rig?.cut_up || !(limb_rig.render_target || limb_rig.direct_vis))
		return
	render_target = null
	appearance_flags &= ~KEEP_TOGETHER

/// Takes the mob's own hidden picture up again.
/mob/proc/limbs_restore_body()
	if(!creature_depth_hidden || render_target)
		return
	render_target = "*creature-[REF(src)]"
	appearance_flags |= KEEP_TOGETHER

/obj/effect/limb_rig/person/dweller/on_cut_state_changed(is_cut)
	if(by || !owner)
		return
	if(is_cut)
		owner.limbs_release_body()
	else
		owner.limbs_restore_body()

// Somebody who looks from between two quarters may have to be shown another picture of this person now.
/mob/living/limbs_view_changed()
	creature_depth_retarget()

/// TRUE when the view may draw this person's limbs as they are, without a hidden picture: nothing bends or colours the whole of them.
/mob/proc/limbs_can_direct()
	if(!limb_rig || buckled || color || limb_rig.kept_alpha != 255)
		return FALSE
	var/matrix/M = transform
	return !M || (M.a == 1 && !M.b && !M.c && !M.d && M.e == 1 && !M.f)

/datum/free_view/ps13/fv_can_direct(mob/M)
	return M && M.limbs_can_direct() && ..()

// The hidden picture of a person is drawn lying or small already, like they are: turned or scaled once more, it
// would show them upside down or far too small.
/datum/free_view/ps13/fv_stood_person(mob/M)
	return null

// Whoever lies on the ground is one picture, turned as a whole.
/datum/free_view/ps13/fv_person_between_view(mob/M, bearing, q, who, direct = FALSE)
	var/mob/living/L = M
	if(istype(L) && L.body_position == LYING_DOWN)
		return null
	var/mob/living/simple_animal/creature = M
	if(istype(creature) && !creature.limb_masks)
		return creature.slant_for(map_turn_fold(bearing_now() - q)) // creature_slants.dm
	return ..()
