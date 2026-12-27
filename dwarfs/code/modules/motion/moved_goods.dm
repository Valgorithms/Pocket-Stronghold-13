// Goods that change hands or places are seen on their way there. The thing itself is where it
// belongs at once, as before; only its picture travels.

/// Shows this thing coming from dx, dy pixels off to where it lies, over an arc arch pixels high,
/// after wait. Until then it is out of sight.
/atom/movable/proc/come_from(dx, dy, time = 4, arch = 8, wait = 0)
	if(!isturf(loc) || (!dx && !dy && !arch))
		return
	var/x = pixel_x
	var/y = pixel_y
	var/shown = alpha
	alpha = 0
	pixel_x = x + dx
	pixel_y = y + dy
	animate(src, alpha = 0, time = wait)
	animate(alpha = shown, time = 0)
	animate(pixel_x = x + dx / 2, pixel_y = y + dy / 2 + arch, time = time / 2)
	animate(pixel_x = x, pixel_y = y, time = time / 2)

/// A picture of something on its way to where it is stowed.
/obj/effect/temp_visual/carried_off
	name = "goods"
	randomdir = FALSE
	duration = 1.5 SECONDS

/// Shows this thing going to target and stowed there. Call it before the thing is taken away.
/atom/movable/proc/go_to(atom/target, time = 5, wait = 0)
	var/turf/here = get_turf(src)
	var/turf/there = get_turf(target)
	if(!isturf(loc) || !there || here.z != there.z || here == there)
		return
	var/obj/effect/temp_visual/carried_off/picture = storey_new(/obj/effect/temp_visual/carried_off, here, storey_of(src))
	if(!picture)
		return
	picture.appearance = appearance
	picture.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	picture.layer = ABOVE_MOB_LAYER
	var/dx = (there.x - here.x) * world.icon_size
	var/dy = (there.y - here.y) * world.icon_size
	var/x = picture.pixel_x
	var/y = picture.pixel_y
	animate(picture, pixel_x = x, time = wait)
	animate(pixel_x = x + dx / 2, pixel_y = y + dy / 2 + 10, time = time / 2)
	animate(pixel_x = x + dx, pixel_y = y + dy + 6, time = time / 2)
	animate(alpha = 0, time = 2)
