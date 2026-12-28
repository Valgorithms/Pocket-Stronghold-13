/// The part of a 32x32 dwarf that a picture of a hairstyle or beard shows: left, bottom, right, top.
#define HEAD_LEFT 5
#define HEAD_BOTTOM 9
#define HEAD_RIGHT 28
#define HEAD_TOP 32

/// Every hairstyle and beard on a dwarf's head, for the Looks page to pick from. The picture of the
/// style with the icon state hair_afro is named hair_afro.
/datum/asset/spritesheet_batched/dwarf_heads
	name = "dwarf_heads"
	ignore_dir_errors = TRUE

/datum/asset/spritesheet_batched/dwarf_heads/create_spritesheets()
	insert_icon("bare", head())
	for(var/list/styles in list(GLOB.hairstyles_list, GLOB.facial_hairstyles_list))
		for(var/style_name in styles)
			var/datum/sprite_accessory/style = styles[style_name]
			if(style)
				insert_icon(style.icon_state, head(style))

/// A head with a hairstyle or beard, or a bare one.
/datum/asset/spritesheet_batched/dwarf_heads/proc/head(datum/sprite_accessory/style)
	var/datum/universal_icon/head = uni_icon('icons/mob/human_parts_greyscale.dmi', "dwarf_head", SOUTH)
	head.blend_color("#e8b59b", ICON_MULTIPLY)
	if(style)
		var/datum/universal_icon/hair = uni_icon(style.icon, style.icon_state, SOUTH)
		hair.blend_color("#a86a34", ICON_MULTIPLY)
		head.blend_icon(hair, ICON_OVERLAY)
	head.crop(HEAD_LEFT, HEAD_BOTTOM, HEAD_RIGHT, HEAD_TOP)
	return head

/// The CSS classes of a style's picture. A style without an icon is a bare head.
/datum/asset/spritesheet_batched/dwarf_heads/proc/picture(datum/sprite_accessory/style)
	return icon_class_name(style ? style.icon_state : "bare")

#undef HEAD_LEFT
#undef HEAD_BOTTOM
#undef HEAD_RIGHT
#undef HEAD_TOP
