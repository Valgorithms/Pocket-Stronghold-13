// Pictures of the things people can make, for the windows where they pick one.

/// What a part or a floor without a material of its own is usually made of. Its art is red until a material
/// gives it a colour.
/proc/usual_material(kind)
	if(ispath(kind, /turf/open/floor/wooden))
		return /datum/material/wood/pine/treated
	if(ispath(kind, /obj/item/weapon_hilt) || ispath(kind, /obj/item/stick) || ispath(kind, /obj/item/partial/compass_frame))
		return /datum/material/wood/towercap
	if(ispath(kind, /obj/item/partial))
		return /datum/material/iron

/// A small picture of a kind of thing as base64, drawn the first time somebody asks. It is shown in its usual
/// material unless another is given, or a list of them for a thing of several parts.
/proc/thing_picture(atom/kind, material)
	var/static/list/pictures = list()
	var/key = "[kind] [islist(material) ? json_encode(material) : material]"
	if(!isnull(pictures[key]))
		return pictures[key]
	var/icon/drawn
	if(ispath(kind, /turf) || ispath(kind, /mob))
		// Making one would put it into the world, or bring it to life.
		drawn = create_material_icon(kind, initial(kind.icon), initial(kind.icon_state), material || usual_material(kind) || initial(kind.materials))
	else
		var/atom/thing = new kind
		material ||= usual_material(kind)
		if(material)
			thing.apply_material(material)
		drawn = thing.get_material_icon(initial(thing.icon), initial(thing.icon_state))
		qdel(thing)
	pictures[key] = icon2base64(icon(drawn, dir = SOUTH, frame = 1, moving = FALSE)) || ""
	return pictures[key]

/// What a recipe takes, as the windows show it. needed = type path = how many.
/proc/needs_data(list/needed)
	. = list()
	for(var/atom/kind as anything in needed)
		. += list(list(
			"id" = "[kind]",
			"name" = initial(kind.name),
			"amount" = needed[kind],
			"picture" = thing_picture(kind),
		))
