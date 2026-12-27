/mob/living/simple_animal/hostile/retaliate/kobold
	name = "kobold"
	desc = "Small creature that steals your shit."
	icon = 'dwarfs/icons/mob/hostile.dmi'
	icon_state = "kobold"
	health = 30
	maxHealth = 30

/mob/living/simple_animal/hostile/retaliate/kobold/Initialize()
	. = ..()
	icon_state = pick("kobold", "kobold2")
	icon_dead = icon_state + "_dead"
	if(icon_state == "kobold2")
		limb_masks = 'dwarfs/icons/effects/limb_masks_kobold2.dmi'
		limb_joints_type = /datum/limb_joints/kobold/snout
