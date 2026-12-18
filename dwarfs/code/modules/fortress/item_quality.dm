// Item quality, after Dwarf Fortress's item quality points roll.
//
// A crafter's skill gives a roll of quality points: rand(0..10) plus two
// rolls of rand(0..(level * 5) / 2), where level is the effective skill level
// after status penalties and focus. Status penalties hit the roll again, then
// the crafter's own item and material preferences each add a flat 10 points.
// Points map to grades 1-6, with masterwork (grade 6) capped at one chance
// in three. Attributes and luck are not ported (PS13 has no attribute
// system); focus is in needs.dm and stress keeps its own grade penalty in
// stress.dm.

/// The fraction of a skill level left after the dwarf's status ailments.
/mob/proc/skill_status_multiplier()
	return 1

/// Dwarf Fortress's skill penalties from hunger, thirst, blindness, stuns,
/// dizziness, drowsiness and exhaustion, compounded multiplicatively.
/mob/living/carbon/human/skill_status_multiplier()
	. = 1
	if(nutrition <= NUTRITION_LEVEL_STARVING)
		. *= SKILL_PENALTY_HALF // Starving
	if(hydration <= HYDRATION_LEVEL_DEHYDRATED)
		. *= SKILL_PENALTY_HALF // Dehydrated
	if(is_blind())
		. *= SKILL_PENALTY_QUARTER // Blind
	if(IsStun())
		. *= SKILL_PENALTY_HALF // Stunned
	if(dizziness > 0)
		. *= SKILL_PENALTY_HALF // Dizzy
	if(IsSleeping() || drowsyness >= SKILL_PENALTY_DROWSY_THRESHOLD)
		. *= SKILL_PENALTY_HALF // Very drowsy
	if(staminaloss >= maxHealth * SKILL_PENALTY_STAMINA_EXHAUSTED_RATIO)
		. *= SKILL_PENALTY_THREE_QUARTERS * SKILL_PENALTY_THREE_QUARTERS * SKILL_PENALTY_THREE_QUARTERS // Exhausted
	else if(staminaloss >= maxHealth * SKILL_PENALTY_STAMINA_OVEREXERTED_RATIO)
		. *= SKILL_PENALTY_THREE_QUARTERS * SKILL_PENALTY_THREE_QUARTERS // Over-exerted
	else if(staminaloss >= maxHealth * SKILL_PENALTY_STAMINA_TIRED_RATIO)
		. *= SKILL_PENALTY_THREE_QUARTERS // Tired

/// The skill level a dwarf actually works at, after status penalties and focus.
/mob/proc/get_effective_skill_level(skill)
	var/datum/skill/S = get_skill(skill)
	if(!S)
		return 0
	return max(S.level * skill_status_multiplier() * focus_skill_multiplier_for(src), 0)

/// Focus's effect on effective skill: 1 for non-humans; for a dwarf, up to +50%
/// very focused and down to -50% badly distracted (needs.dm).
/proc/focus_skill_multiplier_for(mob/living/M)
	if(!istype(M, /mob/living/carbon/human))
		return 1
	return GLOB.fortress.focus_skill_multiplier(M)

// ---- preferences -----------------------------------------------------------------------

/mob/living/carbon/human
	/// Item types this dwarf likes (item_quality.dm). Generated from its key on first use.
	var/list/dwarf_liked_items
	/// Material types this dwarf likes (item_quality.dm). Generated from its key on first use.
	var/list/dwarf_liked_materials

/// A deterministic set of prefs for key: list(list(item types), list(material types)).
/// One item type, one metal, one stone or wood, and one cloth or leather.
/proc/dwarf_preferences_for(key)
	var/static/list/liked_items = list(
		/obj/item/axe, /obj/item/battleaxe, /obj/item/chisel, /obj/item/club, /obj/item/compass, /obj/item/dagger,
		/obj/item/flail, /obj/item/flashlight/fueled/lantern, /obj/item/food/intestines/stitched_casing,
		/obj/item/gun/bow, /obj/item/gun/crossbow, /obj/item/halberd, /obj/item/hoe, /obj/item/kitchen/rollingpin,
		/obj/item/partial/compass_frame, /obj/item/pickaxe, /obj/item/shield, /obj/item/shovel,
		/obj/item/smithing_hammer, /obj/item/spear, /obj/item/sword, /obj/item/tongs, /obj/item/warhammer, /obj/item/zwei,
		/obj/item/clothing/gloves/leather, /obj/item/clothing/gloves/plate_gloves, /obj/item/clothing/head/crown,
		/obj/item/clothing/head/heavy_plate, /obj/item/clothing/head/leather_helmet, /obj/item/clothing/head/light_plate,
		/obj/item/clothing/shoes/boots, /obj/item/clothing/shoes/leather_boots, /obj/item/clothing/shoes/plate_boots,
		/obj/item/clothing/suit/heavy_plate, /obj/item/clothing/suit/leather_vest, /obj/item/clothing/suit/light_plate,
		/obj/item/clothing/under/chainmail, /obj/item/clothing/under/tunic,
		/obj/item/reagent_containers/glass/bucket, /obj/item/reagent_containers/glass/cup/wooden,
		/obj/item/reagent_containers/glass/plate/bowl, /obj/item/reagent_containers/glass/plate/flat,
		/obj/item/reagent_containers/glass/plate/regular, /obj/item/reagent_containers/glass/rag,
		/obj/item/reagent_containers/glass/sack, /obj/item/reagent_containers/glass/waterskin,
		/obj/item/storage/quiver/arrows, /obj/item/storage/quiver/bolts, /obj/item/storage/satchel,
		/obj/item/storage/seed_bag, /obj/item/storage/soil)
	var/static/list/liked_metals = list(
		/datum/material/iron, /datum/material/steel, /datum/material/silver, /datum/material/lead,
		/datum/material/platinum, /datum/material/tin, /datum/material/aluminum, /datum/material/adamantine,
		/datum/material/bronze, /datum/material/copper, /datum/material/gold, /datum/material/pig_iron)
	var/static/list/liked_stone_wood = list(
		/datum/material/stone, /datum/material/sandstone, /datum/material/wood/pine,
		/datum/material/wood/apple, /datum/material/wood/towercap)
	var/static/list/liked_cloth_leather = list(
		/datum/material/cloth, /datum/material/cloth/silk, /datum/material/cloth/cotton, /datum/material/leather)
	var/hash = md5("[key]")
	var/list/items = list(liked_items[1 + (hex2num(copytext(hash, 1, 5)) % liked_items.len)])
	var/list/materials = list(
		liked_metals[1 + (hex2num(copytext(hash, 5, 9)) % liked_metals.len)],
		liked_stone_wood[1 + (hex2num(copytext(hash, 9, 13)) % liked_stone_wood.len)],
		liked_cloth_leather[1 + (hex2num(copytext(hash, 13, 17)) % liked_cloth_leather.len)])
	return list(items, materials)

/// The dwarf's item and material preferences, generated once from its stable identity key.
/mob/living/carbon/human/proc/ensure_dwarf_preferences()
	if(!islist(dwarf_liked_items) || !islist(dwarf_liked_materials))
		var/list/prefs = dwarf_preferences_for(fortress_identity_key(src))
		dwarf_liked_items = prefs[1]
		dwarf_liked_materials = prefs[2]
	return list(dwarf_liked_items, dwarf_liked_materials)

/// TRUE when H likes the item type of I.
/proc/dwarf_likes_item(mob/living/H, obj/item/I)
	if(!ishuman(H) || !I)
		return FALSE
	var/mob/living/carbon/human/human = H
	var/list/prefs = human.ensure_dwarf_preferences()
	for(var/item_type in prefs[1])
		if(ispath(I.type, item_type))
			return TRUE
	return FALSE

/// Every material path used by O, including flat, associative and nested part material lists.
/proc/obj_material_types(materials)
	. = list()
	if(isnull(materials))
		return
	if(islist(materials))
		for(var/entry in materials)
			if(islist(entry))
				. |= obj_material_types(entry)
				continue
			if(ispath(entry, /datum/material))
				. |= entry
			if(isnum(entry))
				continue
			var/value = materials[entry]
			if(islist(value))
				. |= obj_material_types(value)
			else if(ispath(value, /datum/material))
				. |= value
	else if(ispath(materials, /datum/material))
		. |= materials

/// TRUE when H likes any material O is made of.
/proc/dwarf_likes_material(mob/living/H, obj/O)
	if(!ishuman(H) || !O)
		return FALSE
	var/mob/living/carbon/human/human = H
	var/list/prefs = human.ensure_dwarf_preferences()
	var/list/used = obj_material_types(O.materials)
	for(var/preferred in prefs[2])
		for(var/material_type in used)
			if(ispath(material_type, preferred))
				return TRUE
	return FALSE

/// Quality points from the dwarf's preferences: +10 for a liked item, +10 for a liked material.
/proc/dwarf_quality_preference_points(mob/living/H, obj/item/O)
	. = 0
	if(!ishuman(H) || !O)
		return
	if(dwarf_likes_item(H, O))
		. += QUALITY_PREFERENCE_POINTS
	if(dwarf_likes_material(H, O))
		. += QUALITY_PREFERENCE_POINTS

// ---- the roll --------------------------------------------------------------------------

/// Turns quality points into a grade 1-6, with masterwork capped at one chance in three.
/proc/quality_grade_from_points(points)
	if(points <= QUALITY_GRADE_1_MAX_POINTS)
		return 1
	if(points <= QUALITY_GRADE_2_MAX_POINTS)
		return 2
	if(points <= QUALITY_GRADE_3_MAX_POINTS)
		return 3
	if(points <= QUALITY_GRADE_4_MAX_POINTS)
		return 4
	if(points <= QUALITY_GRADE_5_MAX_POINTS)
		return 5
	if(rand(1, QUALITY_MASTERWORK_CHANCE) == 1)
		return 6
	return 5

/// The quality points for a craft by user with skill_type, making result with its materials.
/// raw_level overrides the dwarf's skill level, before status penalties, for tests and scripts.
/proc/quality_points_for(mob/living/user, datum/skill/skill_type, obj/item/result, raw_level = null)
	var/level = raw_level
	if(isnull(level))
		var/datum/skill/S = user ? user.get_skill(skill_type) : null
		level = S ? S.level : 0
	var/status = user ? user.skill_status_multiplier() : 1
	level *= status * focus_skill_multiplier_for(user)
	var/level_range = floor(max(level, 0) * QUALITY_POINTS_PER_SKILL_LEVEL / 2)
	var/points = rand(0, QUALITY_POINTS_BASE_RANGE) + rand(0, level_range) + rand(0, level_range)
	points = round(points * status)
	if(user && result)
		points += dwarf_quality_preference_points(user, result)
	return points

/// Rolls a crafted item's quality grade, after Dwarf Fortress's item quality rules.
/proc/roll_item_quality(mob/living/user, datum/skill/skill_type, obj/item/result, raw_level = null)
	return quality_grade_from_points(quality_points_for(user, skill_type, result, raw_level))
