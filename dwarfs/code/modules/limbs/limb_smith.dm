/*
 * A smith's blow: "forge". The smith stands up close to the anvil on the next tile and brings the hammer
 * down on what lies on its face. From behind the anvil only the far edge of the face can be reached in
 * sight, since the anvil stands before the hammer there.
 */

/datum/core_hooks/ps13/limb_act_moves(act)
	if(act != "forge")
		return ..()
	var/list/up = limb_point(limb_pose(ra = 160, re = 14, la = 30, rl = 14, rk = -18, ll = -12, lk = -8, lean = 2, head = 3, x = 13, y = 2), 112)
	var/list/down = limb_point(limb_pose(ra = 118, re = -6, la = -20, rl = 26, rk = -30, ll = -14, lk = -14, lean = 16, head = -6, x = 17, y = 3), 0)
	var/list/up_f = limb_point(limb_pose(ra = 150, re = 8, la = 16, lean = -3, nod = -0.5, x = 6, y = -8), 165)
	var/list/down_f = limb_point(limb_pose(ra = 8, re = -24, la = 24, lean = 2, nod = 2, x = 8, y = -12), 0)
	var/list/up_n = limb_point(limb_pose(ra = 148, re = 22, la = 16, lean = 3, x = 3, y = 17), 24)
	var/list/down_n = limb_point(limb_pose(ra = 172, re = -10, la = 24, lean = 4, x = 4, y = 23), 0)
	return list(list(2, "out", up, up_f, up_n), list(0.8, "in", down, down_f, down_n), list(4, "line", down, down_f, down_n))

/// How long after the start of a smith's blow the hammer lands.
#define FORGE_BLOW_LANDS 3

/// Shows user's hammer coming down on the anvil, with embers off the ingot when the blow lands well.
/obj/structure/anvil/proc/show_blow(mob/user, landed)
	var/left = !!(user.active_hand_index % 2)
	var/turf/here = get_turf(src)
	if(here && user.loc != here && user.Adjacent(src) && !user.buckled)
		user.setDir(get_cardinal_dir(user, here))
	// Only from right beside it does the hammer reach the face.
	user.limb_act(get_dist(user, src) == 1 && (get_dir(user, src) in GLOB.cardinals) ? "forge" : "chop", left)
	if(landed)
		addtimer(CALLBACK(src, PROC_REF(spark)), FORGE_BLOW_LANDS)

/obj/structure/anvil/proc/spark()
	storey_new(/obj/effect/temp_visual/anvil_sparks, get_turf(src), storey_of(src))

#undef FORGE_BLOW_LANDS
