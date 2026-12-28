// Pigs: meat and more tallow than anything of their size. They don't graze. They eat scraps, any food at all, gone off or
// not: out of the hand, or off the ground of their pasture (fortress/husbandry.dm). A fed sow bears a whole litter.

/datum/livestock/pig
	coats = list("pink", "dark")
	names = list("sow", "boar", "piglet")
	looks = list("sow", "boar", "piglet")
	little = /mob/living/simple_animal/livestock/pig/piglet
	adult = /mob/living/simple_animal/livestock/pig
	least_born = 2
	most_born = 4
	carries = 600
	grows = 480

/mob/living/simple_animal/livestock/pig
	name = "sow"
	desc = "It eats what nobody else will, and grows fat on it."
	icon = 'dwarfs/icons/mob/working_animals.dmi'
	icon_state = "sow_pink"
	icon_living = "sow_pink"
	icon_dead = "sow_pink_dead"
	pixel_x = 0
	base_pixel_x = 0
	mob_size = MOB_SIZE_HUMAN
	livestock = /datum/livestock/pig
	maxHealth = 60
	health = 60
	speak_chance = 2
	emote_see = list("grunts.", "roots about.")
	butcher_results = list(/obj/item/food/meat/slab = list(3, 5), /obj/item/stack/sheet/tallow = list(4, 7), /obj/item/stack/sheet/bone = list(2, 3))
	hide_type = /obj/item/stack/sheet/animalhide/pig

/mob/living/simple_animal/livestock/pig/livestock_eats(obj/item/I)
	return istype(I, /obj/item/food) || ..()

/mob/living/simple_animal/livestock/pig/sow
	gender = FEMALE

/mob/living/simple_animal/livestock/pig/boar
	name = "boar"
	icon_state = "boar_pink"
	icon_living = "boar_pink"
	icon_dead = "boar_pink_dead"
	gender = MALE

/mob/living/simple_animal/livestock/pig/piglet
	name = "piglet"
	desc = "Small, quick and always hungry."
	icon_state = "piglet_pink"
	icon_living = "piglet_pink"
	icon_dead = "piglet_pink_dead"
	young = TRUE
	mob_size = MOB_SIZE_SMALL
	maxHealth = 20
	health = 20
	butcher_results = list(/obj/item/food/meat/slab = list(1, 1), /obj/item/stack/sheet/tallow = list(0, 2), /obj/item/stack/sheet/bone = list(0, 1))

/obj/item/stack/sheet/animalhide/pig
	name = "pigskin"
	desc = "The skin of a pig, with some bristles on it."
	singular_name = "pigskin piece"
	icon = 'dwarfs/icons/items/animal_gear.dmi'
	icon_state = "hide_pig"
	leather_amount = 4
	damaged_type = /obj/item/stack/sheet/animalhide/pig/damaged

/obj/item/stack/sheet/animalhide/pig/damaged
	name = "torn pigskin"
	leather_amount = 2
	singular_name = "torn pigskin piece"
