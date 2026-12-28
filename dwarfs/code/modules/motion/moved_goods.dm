// Goods that change hands or places are seen on their way there. The thing itself is where it
// belongs at once, as before; only its picture travels.

/// Coins and letters, drawn as small as they are.
#define HANDED_ICON 'dwarfs/icons/effects/handed.dmi'

/// Shows this thing coming from dx, dy pixels off to where it lies, over an arc arch pixels high,
/// after wait. Until then it is out of sight. It sets out at size and lands as large as it is.
/atom/movable/proc/come_from(dx, dy, time = 4, arch = 8, wait = 0, size = 1)
	if(!isturf(loc) || (!dx && !dy && !arch))
		return
	var/x = pixel_x
	var/y = pixel_y
	var/shown = alpha
	var/matrix/lying = matrix(transform)
	alpha = 0
	pixel_x = x + dx
	pixel_y = y + dy
	if(size != 1)
		transform = matrix(lying).Scale(size)
	animate(src, alpha = 0, time = wait)
	animate(alpha = shown, time = 0)
	animate(pixel_x = x + dx / 2, pixel_y = y + dy / 2 + arch, time = time / 2)
	animate(pixel_x = x, pixel_y = y, transform = lying, time = time / 2)

/// A picture of something on its way to where it is stowed.
/obj/effect/temp_visual/carried_off
	name = "goods"
	randomdir = FALSE
	duration = 1.5 SECONDS

/// Shows this thing going to target and stowed there. Call it before the thing is taken away.
/atom/movable/proc/go_to(atom/target, time = 5, wait = 0)
	if(isturf(loc))
		show_passed(src, src, target, time, wait)

/// Shows a picture of look, a thing or an appearance, going from one thing to another after wait. Things are drawn
/// GOODS_CARRIED_SIZE large on the way, as they are in a hand.
/proc/show_passed(look, atom/from, atom/target, time = 5, wait = 0)
	var/turf/here = get_turf(from)
	var/turf/there = get_turf(target)
	if(!look || !here || !there || here.z != there.z || here == there)
		return
	var/obj/effect/temp_visual/carried_off/picture = storey_new(/obj/effect/temp_visual/carried_off, here, storey_of(from))
	var/hidden = picture.invisibility // the look brings its own, and off the surface the storey hides the picture
	picture.appearance = look
	picture.invisibility = hidden
	picture.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	picture.plane = GAME_PLANE
	picture.layer = ABOVE_MOB_LAYER
	var/dx = (there.x - here.x) * world.icon_size
	var/dy = (there.y - here.y) * world.icon_size
	var/x = picture.pixel_x
	var/y = picture.pixel_y
	var/matrix/carried = matrix(picture.transform)
	if(picture.icon != HANDED_ICON)
		carried.Scale(GOODS_CARRIED_SIZE)
		if(ismob(from))
			picture.transform = carried
	// Out of sight until it sets off.
	if(wait)
		var/shown = picture.alpha
		picture.alpha = 0
		animate(picture, alpha = 0, time = wait)
		animate(alpha = shown, time = 0)
		animate(pixel_x = x + dx / 2, pixel_y = y + dy / 2 + 10, transform = carried, time = time / 2)
	else
		animate(picture, pixel_x = x + dx / 2, pixel_y = y + dy / 2 + 10, transform = carried, time = time / 2)
	animate(pixel_x = x + dx, pixel_y = y + dy + 6, time = time / 2)
	animate(alpha = 0, time = 2)
	return picture

/// Coins and letters are no things of their own, but they are seen when they change hands.
/// Art: tools/sprites/create_handed.py.
/proc/handed_look(name)
	return mutable_appearance(HANDED_ICON, name)

/// Shows this person and other holding out a hand to each other: given goes over to other, and got, if anything, comes
/// back. Both are things or appearances. Call it before given is taken away.
/mob/living/carbon/human/proc/limb_trade(mob/living/other, given, got)
	if(!other || other == src)
		return FALSE
	limb_greet(other, "give", TRUE)
	show_passed(given, src, other, 5, 2)
	show_passed(got, other, src, 5, given ? 6 : 2)
	return TRUE

#undef HANDED_ICON
