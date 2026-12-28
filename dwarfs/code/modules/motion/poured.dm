// What is tipped out of a bucket or a sack is seen running into the thing it goes to.
//
// Art: tools/sprites/create_handed.py.

/obj/effect/temp_visual/pouring
	name = "pouring"
	icon = 'dwarfs/icons/effects/pouring.dmi'
	icon_state = "pour"
	pixel_x = -32
	pixel_y = -32
	randomdir = FALSE
	duration = 1.4 SECONDS

/// The picture of something poured into this: "pour", or "slosh" for a rim as high as two people.
/atom/proc/pouring_look()
	return "pour"

/obj/structure/brewery/pouring_look()
	return "slosh"

/// Shows what is in from, a bucket or a sack user holds, run out into this. Call it before from is empty.
/atom/proc/show_pouring(obj/item/from, mob/user)
	var/turf/T = get_turf(src)
	if(!from?.reagents?.total_volume || !user || !T || (src != T && loc != T) || get_dist(user, T) > 1)
		return
	var/obj/effect/temp_visual/pouring/stream = storey_new(/obj/effect/temp_visual/pouring, T, src == T ? storey_of(user) : storey_of(src))
	var/dry = from.reagents.has_reagent_subtype(/datum/reagent/grain) || from.reagents.has_reagent_subtype(/datum/reagent/flour) || main_dye(from.reagents)
	stream.icon_state = "[pouring_look()][dry ? "_grain" : ""]"
	stream.color = mix_color_from_reagents(from.reagents.reagent_list)
	// It comes from the side user stands on.
	stream.setDir(user.loc == T ? SOUTH : get_cardinal_dir(T, user))
	if((stream.dir & (NORTH|SOUTH)) && from != user.get_item_for_held_index(LEFT_HANDS))
		stream.transform = matrix(-1, 0, 0, 0, 1, 0) // out of the other hand
	if(src != T)
		stream.pixel_x += pixel_x
		stream.pixel_y += pixel_y
	return stream
