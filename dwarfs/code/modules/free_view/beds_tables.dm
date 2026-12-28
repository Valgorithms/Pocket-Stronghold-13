// Beds, chairs and tables in the tilted (2.5D) view, and whoever and whatever is on them.

/// How high over the floor somebody lies in a bed, and things lie on a table.
#define BED_UP 9
#define TABLE_UP 9
/// How high somebody on a chair is.
#define CHAIR_UP 6
/// How deep a bed is, from one long side to the other, and how high its ends are (create_tilt_things.py).
#define BED_DEEP 20
#define BED_HEAD_UP 21
#define BED_FOOT_UP 17
/// Where the insides of its ends are, from the middle of the tile.
#define BED_HEAD_IN 13
#define BED_FOOT_IN -14
/// How far towards the bed's head somebody lies in it, so that their head is on the pillow.
#define BED_BODY_AT 3
/// How many rows nearer an end of the bed counts that stands before whoever lies in it.
#define BED_END_ROWS 0.45

/// The bed M lies in, or null. Bedding on the ground is none.
/datum/free_view/ps13/proc/bed_of(mob/M)
	var/obj/structure/bed/bed = M.buckled
	return istype(bed) && !istype(bed, /obj/structure/bed/bedding) ? bed : null

/datum/free_view/ps13/fv_solid_on_seat(atom/A)
	var/mob/living/L = A
	if(!istype(L) || !L.buckled)
		return 0
	if(bed_of(L))
		return BED_UP
	return istype(L.buckled, /obj/structure/chair) && !istype(L.buckled, /obj/structure/chair/log) ? CHAIR_UP : 0

/datum/free_view/ps13/fv_solid_on_table(atom/A)
	return isitem(A) && isturf(A.loc) && storey_locate(/obj/structure/table, A.loc, A) ? TABLE_UP : 0

/// Lays whoever is in a bed along it, on the mattress: a picture that stands up, as those of people do, would lean on the bed's side.
/datum/free_view/ps13/run_picture(atom/A, list/pic, list/angles, each, list/sets)
	var/mob/living/L = A
	if(run_later || owner.view_squash == 1 || !istype(L) || L.body_position != LYING_DOWN || !bed_of(L))
		return ..()
	var/image/I = pic[FREE_PIC_IMAGE]
	I.pixel_w = 0
	I.pixel_z = 0
	var/list/place = flat_place(BED_BODY_AT, 0)
	var/up = lift_of(L) - TILT_FOOT + 1
	var/list/lying = list()
	for(var/angle in angles)
		lying += L.transform * tilt_face_matrix(place, angle, owner.view_squash, up, 0)
	run_shown(I, lying, angles, each)

/// The pieces of a bed, whose head is in the east: see fv_solid_extra_pieces().
/datum/free_view/ps13/proc/bed_pieces(obj/structure/bed/bed, seen, lift, storey)
	var/static/faces = 'dwarfs/icons/structures/bed_faces.dmi'
	. = list(solid_piece(bed, faces, "top", null, flat_place(0, 0), lift + BED_UP, 0, storey, 0, 0, TRUE))
	for(var/way in list(NORTH, SOUTH))
		if(seen & way)
			var/out = way == NORTH ? 1 : -1
			. += list(solid_piece(bed, faces, "side", null, upright_place(0, out * BED_DEEP / 2, 1, 0), lift - 1, 32, storey, 0.01))
	var/head = seen & EAST ? BED_END_ROWS : -BED_END_ROWS
	. += list(solid_piece(bed, faces, "head_rim", null, flat_place(0, 0), lift + BED_HEAD_UP, 0, storey, 0.02, head))
	. += list(solid_piece(bed, faces, seen & EAST ? "head" : "head_in", null, upright_place(seen & EAST ? 16 : BED_HEAD_IN, 0, 0, 1), lift - 1, 32, storey, 0.01, head))
	var/foot = seen & WEST ? BED_END_ROWS : -BED_END_ROWS
	. += list(solid_piece(bed, faces, "foot_rim", null, flat_place(0, 0), lift + BED_FOOT_UP, 0, storey, 0.02, foot))
	. += list(solid_piece(bed, faces, seen & WEST ? "foot" : "foot_in", null, upright_place(seen & WEST ? -16 : BED_FOOT_IN, 0, 0, 1), lift - 1, 32, storey, 0.01, foot))

#undef BED_UP
#undef TABLE_UP
#undef CHAIR_UP
#undef BED_DEEP
#undef BED_HEAD_UP
#undef BED_FOOT_UP
#undef BED_HEAD_IN
#undef BED_FOOT_IN
#undef BED_BODY_AT
#undef BED_END_ROWS
