// The craftsdwarf's table (structures/stonecutter_table.dm): figurines, rings, amulets and totems of bone, stone and
// wood, and bolts with bone heads. Butchering leaves the bones.

/datum/material/bone
	name = "bone"
	value = 2
	palettes = list("bone")
	color = "#d8c8a4"
	hardness = 1
	force_mod = 0.6
	armorpen_sharp_mod = 0.5
	armorpen_pierce_mod = 0.5
	armorpen_blunt_mod = 0.5

/datum/skill/bone_carving
	name = "Bone carving"
	title = "Bone carver"
	desc = "Carve bone into bolts and trinkets. A better carver works faster and makes finer things."
	modifiers = list(
		SKILL_SPEED_MODIFIER = list(1.5, 1.4, 1.3, 1.2, 1.1, 1, 0.9, 0.8, 0.7, 0.6, 0.5)
		)

/obj/item/stack/sheet/bone
	name = "bone"
	desc = "Clean bone. It can be carved at a craftsdwarf's table."
	singular_name = "bone"
	icon = 'dwarfs/icons/items/crafts.dmi'
	icon_state = "bone"
	w_class = WEIGHT_CLASS_SMALL
	merge_type = /obj/item/stack/sheet/bone
	part_name = PART_HEAD
	materials = /datum/material/bone

/obj/structure/blueprint/craftsdwarf_table
	name = "craftsdwarf's table"
	target_structure = /obj/structure/crafter/stonecutter_table
	reqs = list(PART_PLANKS = 6, PART_INGOT = 1)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 100

/// Small finery: nobody wears it, but merchants pay for it and it takes a gem.
/obj/item/trinket
	name = "trinket"
	icon = 'dwarfs/icons/items/crafts.dmi'
	w_class = WEIGHT_CLASS_TINY
	materials = /datum/material/bone
	craft_value = 6

/obj/item/trinket/build_material_icon(_file, state)
	return apply_palettes(..(), body_material())

/// What the thing itself is made of, not the string it hangs on.
/obj/item/trinket/proc/body_material()
	if(!islist(materials))
		return materials
	for(var/part in materials)
		if(part != PART_STRING)
			return materials[part]

/obj/item/trinket/ring
	name = "ring"
	desc = "A plain band for a finger."
	icon_state = "ring"

/obj/item/trinket/amulet
	name = "amulet"
	desc = "A carved charm on a string."
	icon_state = "amulet"
	craft_value = 8

/obj/item/trinket/totem
	name = "totem"
	desc = "A carved skull."
	icon_state = "totem"
	craft_value = 8

/obj/item/trinket/figurine
	name = "figurine"
	desc = "A small carved figure."
	icon_state = "figurine_1"
	craft_value = 8
	/// What it shows, if its maker had something in mind.
	var/subject

/obj/item/trinket/figurine/clay
	desc = "A small figure of fired clay."
	materials = /datum/material/clay

/obj/item/trinket/figurine/crafted_out_of(list/parts, mob/user)
	. = ..()
	subject = pick(GLOB.fortress.engraving_subjects())
	icon_state = "figurine_[rand(1, 4)]"

/obj/item/trinket/figurine/craft_notes()
	. = ..()
	if(subject)
		. += "It was made in memory of this: [html_encode(subject)]"

/datum/crafter_recipe/craft_recipe
	crafting_time = 10 SECONDS

/datum/crafter_recipe/craft_recipe/bone_ring
	name = "bone ring"
	reqs = list(/obj/item/stack/sheet/bone = 1)
	result = /obj/item/trinket/ring
	affecting_skill = /datum/skill/bone_carving

/datum/crafter_recipe/craft_recipe/bone_amulet
	name = "bone amulet"
	reqs = list(/obj/item/stack/sheet/bone = 1, /obj/item/stack/sheet/string = 1)
	result = /obj/item/trinket/amulet
	affecting_skill = /datum/skill/bone_carving

/datum/crafter_recipe/craft_recipe/bone_figurine
	name = "bone figurine"
	reqs = list(/obj/item/stack/sheet/bone = 2)
	result = /obj/item/trinket/figurine
	affecting_skill = /datum/skill/bone_carving

/datum/crafter_recipe/craft_recipe/bone_totem
	name = "bone totem"
	reqs = list(/obj/item/stack/sheet/bone = 3)
	result = /obj/item/trinket/totem
	affecting_skill = /datum/skill/bone_carving

/datum/crafter_recipe/craft_recipe/bone_bolt
	name = "bone bolts"
	reqs = list(/obj/item/stick = 1, /obj/item/stack/sheet/bone = 1)
	result = /obj/item/ammo_casing/caseless/crossbow_arrow
	result_amount = 5
	affecting_skill = /datum/skill/bone_carving

/datum/crafter_recipe/craft_recipe/stone_ring
	name = "stone ring"
	reqs = list(/obj/item/stack/sheet/stone = 1)
	result = /obj/item/trinket/ring
	affecting_skill = /datum/skill/masonry

/datum/crafter_recipe/craft_recipe/stone_amulet
	name = "stone amulet"
	reqs = list(/obj/item/stack/sheet/stone = 1, /obj/item/stack/sheet/string = 1)
	result = /obj/item/trinket/amulet
	affecting_skill = /datum/skill/masonry

/datum/crafter_recipe/craft_recipe/stone_figurine
	name = "stone figurine"
	reqs = list(/obj/item/stack/sheet/stone = 2)
	result = /obj/item/trinket/figurine
	affecting_skill = /datum/skill/masonry

/datum/crafter_recipe/craft_recipe/wooden_figurine
	name = "wooden figurine"
	reqs = list(/obj/item/stack/sheet/planks = 1)
	result = /obj/item/trinket/figurine
	affecting_skill = /datum/skill/carpentry
