// Cattle: the most meat, tallow and leather of any animal a fortress keeps, and more milk than a goat gives. They graze in
// their pasture and are milked with a bucket. What they share with other livestock is in livestock.dm.

/datum/livestock/cattle
	coats = list("red", "dun")
	names = list("cow", "bull", "calf")
	looks = list("cow", "bull", "calf")
	little = /mob/living/simple_animal/livestock/cattle/calf
	adult = /mob/living/simple_animal/livestock/cattle
	carries = 1200
	grows = 720

/mob/living/simple_animal/livestock/cattle
	name = "cow"
	desc = "A heavy, shaggy beast bred in the hills. It gives milk, meat and a great hide."
	icon_state = "cow_red"
	icon_living = "cow_red"
	icon_dead = "cow_red_dead"
	livestock = /datum/livestock/cattle
	maxHealth = 120
	health = 120
	milk_least = 25
	milk_most = 50
	butcher_results = list(/obj/item/food/meat/slab = list(6, 8), /obj/item/stack/sheet/tallow = list(3, 6), /obj/item/stack/sheet/bone = list(4, 6))
	hide_type = /obj/item/stack/sheet/animalhide/cattle

/mob/living/simple_animal/livestock/cattle/cow
	gender = FEMALE

/mob/living/simple_animal/livestock/cattle/bull
	name = "bull"
	icon_state = "bull_red"
	icon_living = "bull_red"
	icon_dead = "bull_red_dead"
	gender = MALE

/mob/living/simple_animal/livestock/cattle/calf
	name = "calf"
	desc = "A young of the herd, still unsteady on its legs."
	icon_state = "calf_red"
	icon_living = "calf_red"
	icon_dead = "calf_red_dead"
	young = TRUE
	maxHealth = 40
	health = 40
	butcher_results = list(/obj/item/food/meat/slab = list(1, 3), /obj/item/stack/sheet/tallow = list(0, 1), /obj/item/stack/sheet/bone = list(1, 2))

/obj/item/stack/sheet/animalhide/cattle
	name = "cowhide"
	desc = "A great thick hide. It makes a lot of leather."
	singular_name = "cowhide piece"
	icon = 'dwarfs/icons/items/animal_gear.dmi'
	icon_state = "hide_cattle"
	leather_amount = 9
	damaged_type = /obj/item/stack/sheet/animalhide/cattle/damaged

/obj/item/stack/sheet/animalhide/cattle/damaged
	name = "torn cowhide"
	leather_amount = 4
	singular_name = "torn cowhide piece"
