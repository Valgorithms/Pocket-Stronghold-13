/datum/cooking_recipe/oven/sheet/baked_fish
	req_items = list(/obj/item/food/fish = 2)
	result = /obj/item/transfer_food/sheet/baked_fish
	req_lvl = 2
	cooking_text = "Place everything on the baking sheet and bake it in the oven."
	exp_gain = 18

/datum/cooking_recipe/stick/fish_skewer
	req_items = list(/obj/item/food/slice/meat/fish = 2)
	result = /obj/item/food/dish/fish_skewer
	req_lvl = 1
	cooking_text = "Insert all of it onto a stick and apply some fire."
	exp_gain = 12

/datum/cooking_recipe/pot/fish_soup
	req_items = list(/obj/item/food/slice/meat/fish = 3, /obj/item/growable/turnip = 2)
	req_reagents = list(/datum/reagent/water = 20)
	result = /obj/item/transfer_food/pot/fish_soup
	req_lvl = 3
	cooking_text = "Put everything in a pot and cook on the stove."
	exp_gain = 26
