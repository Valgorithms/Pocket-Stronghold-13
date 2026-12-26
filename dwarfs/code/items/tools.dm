/*****************Pickaxes & Drills & Shovels****************/
/obj/item/pickaxe
	name = "pickaxe"
	desc = "Strike the earth!"
	icon = 'dwarfs/icons/items/tools.dmi'
	icon_state = "pickaxe"
	item_flags = parent_type::item_flags | ITEM_SMELTABLE
	slot_flags = ITEM_SLOT_BACK | ITEM_SLOT_SUITSTORE
	force = 15
	atck_type = PIERCE
	throwforce = 10
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	w_class = WEIGHT_CLASS_BULKY
	tool_behaviour = TOOL_PICKAXE
	toolspeed = 1.5
	usesound = list('sound/effects/picaxe1.ogg', 'sound/effects/picaxe2.ogg', 'sound/effects/picaxe3.ogg')
	attack_verb_continuous = list("hits", "pierces", "slashes", "attacks")
	attack_verb_simple = list("hit", "pierce", "slash", "attacks")
	grade_parts = list(/obj/item/stick=1,/obj/item/partial/pickaxe=1)
	materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/copper)
	melee_skill = /datum/skill/mining

/obj/item/pickaxe/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_HANDLE], materials[PART_HEAD]))

/obj/item/pickaxe/suicide_act(mob/living/user)
	user.visible_message(span_suicide("[user] begins digging into [user.p_their()] chest! It looks like [user.p_theyre()] trying to commit suicide!"))
	if(use_tool(user, user, 30, volume=50))
		return BRUTELOSS
	user.visible_message(span_suicide("[user] couldn't do it!"))
	return SHAME

/obj/item/shovel
	name = "shovel"
	desc = "Shovel made for excavating soils."
	icon = 'dwarfs/icons/items/tools.dmi'
	icon_state = "shovel"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	slot_flags = ITEM_SLOT_BACK | ITEM_SLOT_SUITSTORE
	item_flags = parent_type::item_flags | ITEM_SMELTABLE
	force = 8
	tool_behaviour = TOOL_SHOVEL
	toolspeed = 1
	usesound = 'sound/effects/shovel_dig.ogg'
	throwforce = 4
	inhand_icon_state = "shovel"
	w_class = WEIGHT_CLASS_BULKY
	attack_verb_continuous = list("smashes", "hits", "attacks")
	attack_verb_simple = list("smash", "hit", "attack")
	atck_type = SHARP
	grade_parts = list(/obj/item/stick=1,/obj/item/partial/shovel=1)
	materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/copper)

/obj/item/shovel/Initialize()
	. = ..()
	AddComponent(/datum/component/butchering, 150) //it's sharp, so it works, but barely.

/obj/item/shovel/suicide_act(mob/living/user)
	user.visible_message(span_suicide("[user] begins digging their own grave! It looks like [user.p_theyre()] trying to commit suicide!"))
	if(use_tool(user, user, 30, volume=50))
		return BRUTELOSS
	user.visible_message(span_suicide("[user] couldn't do it!"))
	return SHAME

/obj/item/shovel/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_HANDLE], materials[PART_HEAD]))

/obj/item/axe
	name = "axe"
	desc = "A common tool for chopping down trees."
	icon = 'dwarfs/icons/items/tools.dmi'
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	icon_state = "axe"
	tool_behaviour = TOOL_AXE
	item_flags = parent_type::item_flags | ITEM_SMELTABLE
	force = 10
	throwforce = 5
	atck_type = SHARP
	w_class = WEIGHT_CLASS_BULKY
	slot_flags = ITEM_SLOT_BACK | ITEM_SLOT_SUITSTORE
	hitsound = 'sound/weapons/bladeslice.ogg'
	usesound = 'dwarfs/sounds/tools/axe/axe_chop.ogg'
	grade_parts = list(/obj/item/stick=1,/obj/item/partial/axe=1)
	materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/copper)
	melee_skill = /datum/skill/logging

/obj/item/axe/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_HANDLE], materials[PART_HEAD]))

/obj/item/smithing_hammer
	name = "smithing hammer"
	desc = "Used for forging."
	icon = 'dwarfs/icons/items/tools.dmi'
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	icon_state = "smithing_hammer"
	tool_behaviour = TOOL_SMITHING_HAMMER
	item_flags = parent_type::item_flags | ITEM_SMELTABLE
	w_class = WEIGHT_CLASS_NORMAL
	slot_flags = ITEM_SLOT_BELT
	force = 20
	throwforce = 25
	throw_range = 4
	atck_type = BLUNT
	grade_parts = list(/obj/item/stick=1,/obj/item/partial/smithing_hammer=1)
	materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/copper)
	melee_skill = /datum/skill/smithing

/obj/item/smithing_hammer/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_HANDLE], materials[PART_HEAD]))

/obj/item/chisel
	name = "chisel"
	desc = "Chisel, used by masons to process stone goods."
	icon = 'dwarfs/icons/items/tools.dmi'
	icon_state = "chisel"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	hitsound = 'sound/weapons/bladeslice.ogg'
	usesound = 'dwarfs/sounds/tools/chisel/chisel_hit.ogg'
	tool_behaviour = TOOL_CHISEL
	item_flags = parent_type::item_flags | ITEM_SMELTABLE
	atck_type = PIERCE
	w_class = WEIGHT_CLASS_SMALL
	force = 10
	throwforce = 12
	throw_range = 7
	grade_parts = list(/obj/item/stick=1,/obj/item/partial/chisel=1)
	materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/copper)
	melee_skill = /datum/skill/masonry
	/// Flag that controls whether we chisel big tiles frol rock floor or regular tiles
	var/chisel_bigtiles = FALSE

/obj/item/chisel/examine(mob/user)
	. = ..()
	. += "<br>It's set to chisel [chisel_bigtiles ? "big" : "regular"] tiles."

/obj/item/chisel/attack_self(mob/user, modifiers)
	chisel_bigtiles = !chisel_bigtiles
	to_chat(user, span_notice("You will now chisel [chisel_bigtiles ? "big" : "regular"] tiles."))

/obj/item/chisel/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_HANDLE], materials[PART_HEAD]))

/obj/item/tongs
	name = "tongs"
	desc = "Essential tool for smithing."
	icon = 'dwarfs/icons/items/tools.dmi'
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	inhand_icon_state = "tongs"
	worn_icon_state = "tongs"
	icon_state = "tongs_open"
	w_class = WEIGHT_CLASS_SMALL
	item_flags = parent_type::item_flags | ITEM_SMELTABLE
	slot_flags = ITEM_SLOT_BELT
	force = 4
	atck_type = BLUNT
	throwforce = 6
	throw_range = 7
	materials = /datum/material/copper

/obj/item/tongs/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/tongs/tool_use_check(mob/living/user, amount)
	return contents.len

/// What the tongs are dipped in reaches what they hold: a hot ingot is cooled in a barrel.
/obj/item/tongs/expose_reagents(list/reagents, datum/reagents/source, methods=TOUCH, volume_modifier=1, show_message=TRUE)
	if(length(contents))
		var/obj/item/held = contents[1]
		return held.expose_reagents(reagents, source, methods, volume_modifier, show_message)
	return ..()

/obj/item/tongs/update_icon_state()
	. = ..()
	if(contents.len)
		icon_state = "tongs_closed"
	else
		icon_state = "tongs_open"

/obj/item/tongs/update_overlays()
	. = ..()
	if(contents.len)
		var/obj/item/ingot/I = contents[1]
		var/mutable_appearance/Ingot = mutable_appearance(I.get_material_icon('dwarfs/icons/items/tools.dmi', "tongs_ingot"))
		Ingot.color = I.get_temperature_color()
		. += Ingot

/obj/item/tongs/worn_overlays(isinhands, icon_file)
	. = ..()
	if(contents.len)
		var/obj/item/ingot/I = contents[1]
		var/mutable_appearance/Ingot = mutable_appearance(I.get_material_icon(icon_file, "tongs_ingot"))
		Ingot.color = I.get_temperature_color()
		. += Ingot

/obj/item/tongs/update_appearance(updates)
	. = ..()
	if(ismob(loc))
		var/mob/M = loc
		M.update_inv_hands()

/obj/item/tongs/attack_self(mob/user)
	. = ..()
	if(contents.len)
		var/obj/O = contents[contents.len]
		O.forceMove(drop_location())
		update_appearance()

/obj/item/tongs/expose_reagents(list/reagents, datum/reagents/source, methods, volume_modifier, show_message)
	. = ..()
	if(LAZYLEN(contents))
		return contents[1].expose_reagents(reagents, source, methods, volume_modifier, show_message)

/obj/item/trowel
	name = "trowel"
	desc = "Used for building purposes."
	icon = 'dwarfs/icons/items/tools.dmi'
	icon_state = "trowel"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	usesound = 'dwarfs/sounds/tools/trowel/trowel_dig.ogg'
	w_class = WEIGHT_CLASS_SMALL
	force = 8
	atck_type = PIERCE
	throwforce = 12
	throw_range = 3
	materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/copper)

/obj/item/trowel/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_HANDLE], materials[PART_HEAD]))

/obj/item/hoe
	name = "hoe"
	desc = "Till the earth!"
	tool_behaviour = TOOL_HOE
	usesound = 'dwarfs/sounds/tools/hoe/hoe_dig.ogg'
	icon = 'dwarfs/icons/items/tools.dmi'
	icon_state = "hoe"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	slot_flags = ITEM_SLOT_BACK | ITEM_SLOT_SUITSTORE
	item_flags = parent_type::item_flags | ITEM_SMELTABLE
	w_class = WEIGHT_CLASS_BULKY
	atck_type = PIERCE
	force = 7
	grade_parts = list(/obj/item/stick=1,/obj/item/partial/hoe=1)
	materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/copper)
	melee_skill = /datum/skill/farming

/obj/item/hoe/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_HANDLE], materials[PART_HEAD]))
