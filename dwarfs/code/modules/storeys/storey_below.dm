/*
 * Large things on a storey under the viewer's.
 *
 * Where the viewer's storey is open, the storey under it shows through with what stands on it.
 * People and small things stay inside their own tile, but the picture of a beast or a tree reaches
 * over the tiles around it, and the game plane would draw it over the floor beside the opening and
 * over the people on it. So for everybody who looks down on such a thing:
 *
 * - the ground of the storeys below goes on STOREY_BELOW_GROUND_PLANE,
 * - the thing itself is replaced by the same picture on STOREY_BELOW_THING_PLANE, over that ground,
 * - and the viewer's own floors stay on FLOOR_PLANE, over both.
 *
 * A picture put on a thing this way follows its place, direction, colour and transform by itself.
 * Its icon, state and overlays are copied again when the storey view refreshes.
 */

/// TRUE when C looks straight down on the map. A turned or tilted view draws creatures by its own rules.
/proc/storey_lowers_things(client/C)
	return C && !C.free_view && C.dir == NORTH

/// The width and height of the pictures in an icon file, read once per file.
/proc/storey_icon_size(file)
	var/static/list/sizes = alist()
	var/key = "[file]"
	if(!key)
		return list(world.icon_size, world.icon_size)
	if(!sizes[key])
		var/icon/I = icon(file)
		sizes[key] = list(I.Width(), I.Height())
	return sizes[key]

/// TRUE when the picture of thing is larger than a tile.
/proc/storey_outgrows_tile(atom/movable/thing)
	if(!thing.icon || istype(thing, /obj/structure/storey) || istype(thing, /obj/effect/limb_rig))
		return FALSE
	var/list/size = storey_icon_size(thing.icon)
	return size[1] > world.icon_size || size[2] > world.icon_size

/// The turfs the picture of thing lies on.
/proc/storey_picture_turfs(atom/movable/thing)
	. = list()
	var/turf/T = get_turf(thing)
	if(!T)
		return
	var/list/size = storey_icon_size(thing.icon)
	var/left = thing.pixel_x + thing.pixel_w
	var/bottom = thing.pixel_y + thing.pixel_z
	var/x0 = max(1, T.x + FLOOR(left / world.icon_size, 1))
	var/y0 = max(1, T.y + FLOOR(bottom / world.icon_size, 1))
	var/x1 = min(world.maxx, T.x + FLOOR((left + size[1] - 1) / world.icon_size, 1))
	var/y1 = min(world.maxy, T.y + FLOOR((bottom + size[2] - 1) / world.icon_size, 1))
	if(x0 > x1 || y0 > y1)
		return
	return block(locate(x0, y0, T.z), locate(x1, y1, T.z))

/// TRUE when thing stands under a floor of storey s but part of its picture, on the turfs under,
/// is beneath an opening that shows its storey. Not when a storey between the two shows there as
/// well: that one's ground is on the same plane as its own and would not cover it.
/proc/storey_peeks_out(atom/movable/thing, s, list/tiles, list/under)
	if(storey_of(thing) >= s)
		return FALSE
	. = FALSE
	for(var/turf/T as anything in under)
		var/list/info = tiles[T]
		if(!info || isnull(info[4]) || info[4] == s)
			continue
		if(!storey_shares(thing, info[4]))
			return FALSE
		. = TRUE

/// Puts the pictures of the things in low under this view's floors, and takes back those of the others.
/datum/storey_view/proc/lower_things(list/low, list/add, list/remove)
	for(var/atom/movable/AM as anything in lowered)
		if(!low[AM] || QDELETED(AM))
			remove += lowered[AM]
			lowered -= AM
			lowered_looks -= AM
	for(var/atom/movable/AM as anything in low)
		var/image/I = lowered[AM]
		if(!I)
			I = image(null, AM)
			I.override = TRUE
			I.plane = STOREY_BELOW_THING_PLANE
			lowered[AM] = I
			add += I
		if(lowered_looks[AM] == AM.appearance)
			continue
		lowered_looks[AM] = AM.appearance
		I.icon = AM.icon
		I.icon_state = AM.icon_state
		I.layer = AM.layer
		I.overlays = AM.overlays
		I.underlays = AM.underlays
