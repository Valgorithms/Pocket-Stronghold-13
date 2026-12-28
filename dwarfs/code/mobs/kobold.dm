/mob/living/simple_animal/hostile/retaliate/kobold
	name = "kobold"
	desc = "Small creature that steals your shit."
	icon = 'dwarfs/icons/mob/hostile.dmi'
	icon_state = "kobold"
	health = 30
	maxHealth = 30
	/// What it carries, seen over its hands.
	var/obj/item/load

/mob/living/simple_animal/hostile/retaliate/kobold/Initialize()
	. = ..()
	icon_state = pick("kobold", "kobold2")
	icon_dead = icon_state + "_dead"
	if(icon_state == "kobold2")
		limb_masks = 'dwarfs/icons/effects/limb_masks_kobold2.dmi'
		limb_joints_type = /datum/limb_joints/kobold/snout

/mob/living/simple_animal/hostile/retaliate/kobold/Destroy()
	drop_load()
	return ..()

/mob/living/simple_animal/hostile/retaliate/kobold/death(gibbed)
	drop_load()
	return ..()

/mob/living/simple_animal/hostile/retaliate/kobold/proc/take_load(obj/item/thing)
	if(!thing || load)
		return
	face_atom(thing)
	load = thing
	thing.forceMove(src)
	thing.pixel_x = thing.base_pixel_x
	thing.pixel_y = thing.base_pixel_y - 7
	thing.transform = matrix().Scale(0.5)
	vis_contents += thing

/// Puts down what it carries, here or there. Returns it.
/mob/living/simple_animal/hostile/retaliate/kobold/proc/drop_load(turf/there)
	if(!load)
		return
	. = load
	vis_contents -= load
	if(!QDELETED(load))
		load.transform = null
		load.forceMove(there || drop_location())
	load = null

/mob/living/simple_animal/hostile/retaliate/kobold/Exited(atom/movable/gone, direction)
	. = ..()
	if(gone == load)
		vis_contents -= gone
		load = null
