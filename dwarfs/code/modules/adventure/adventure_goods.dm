// What traders sell to adventurers, and what lies in old chests. Tools, food and
// materials come from the embark supplies; arms and armour are listed here. Prices
// are in coins, from the fortress's own wealth values (wealth.dm), so a finer metal
// or grade costs more. The party shares one purse.

/// Coins a trader asks for one point of fortress wealth, and the least for anything.
#define ADVENTURE_COIN_VALUE 2
#define ADVENTURE_LEAST_PRICE 4
/// Coins a trader pays for one point of fortress wealth.
#define ADVENTURE_SELL_SHARE 0.5

/// Good id = list(name, category, path, materials, grade), or list(name, category) for
/// an embark supply.
/proc/adventure_goods()
	var/static/list/goods
	if(!goods)
		var/list/copper = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/copper)
		var/list/iron = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/iron)
		var/list/steel = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/steel)
		var/list/wood = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/wood/pine/treated)
		goods = list(
			"copper_dagger" = list("Copper dagger", "Weapons", /obj/item/dagger, copper, 1),
			"copper_sword" = list("Copper sword", "Weapons", /obj/item/sword, copper, 1),
			"copper_spear" = list("Copper spear", "Weapons", /obj/item/spear, copper, 1),
			"iron_sword" = list("Iron sword", "Weapons", /obj/item/sword, iron, 2),
			"iron_spear" = list("Iron spear", "Weapons", /obj/item/spear, iron, 2),
			"iron_axe" = list("Iron battleaxe", "Weapons", /obj/item/battleaxe, iron, 2),
			"iron_hammer" = list("Iron warhammer", "Weapons", /obj/item/warhammer, iron, 2),
			"steel_sword" = list("Steel sword", "Weapons", /obj/item/sword, steel, 3),
			"steel_hammer" = list("Steel warhammer", "Weapons", /obj/item/warhammer, steel, 3),
			"shield" = list("Large shield", "Armour", /obj/item/shield/large, list(PART_PLANKS = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/iron), 2),
			"leather_vest" = list("Leather vest", "Armour", /obj/item/clothing/suit/leather_vest, null, 1),
			"leather_helmet" = list("Leather helmet", "Armour", /obj/item/clothing/head/leather_helmet, null, 1),
			"leather_boots" = list("Leather boots", "Armour", /obj/item/clothing/shoes/leather_boots, null, 1),
			"iron_plate" = list("Iron light plate", "Armour", /obj/item/clothing/suit/light_plate, /datum/material/iron, 2),
			"iron_helmet" = list("Iron light helmet", "Armour", /obj/item/clothing/head/light_plate, /datum/material/iron, 2),
			"steel_plate" = list("Steel heavy plate", "Armour", /obj/item/clothing/suit/heavy_plate, /datum/material/steel, 3),
			"bow" = list("Bow", "Weapons", /obj/item/gun/bow, list(PART_PLANKS = /datum/material/wood/pine/treated, PART_STRING = /datum/material/cloth/cotton), 2),
			"arrows" = list("Quiver of wooden arrows", "Weapons", /obj/item/storage/quiver/arrows/full/wooden, null, 0),
			"wooden_spear" = list("Wooden spear", "Weapons", /obj/item/spear, wood, 2),
			"wooden_shield" = list("Wooden shield", "Armour", /obj/item/shield, list(PART_PLANKS = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/wood/pine/treated), 2),
			"tunic" = list("Tunic", "Supplies", /obj/item/clothing/under/tunic/random, null, 1),
			"cloth" = list("Cloth (5)", "Materials", /obj/item/stack/sheet/cloth, /datum/material/cloth/cotton, 0),
			"bandages" = list("Bandages (5)", "Supplies", /obj/item/stack/bandage, null, 0),
			"torch" = list("Torch", "Supplies", /obj/item/flashlight/fueled/torch, null, 0),
			"satchel" = list("Satchel", "Supplies", /obj/item/storage/satchel, null, 0),
			"saddle" = list("Saddle", "Supplies", /obj/item/horse_saddle, null, 0),
			"pack_bags" = list("Pack bags", "Supplies", /obj/item/storage/pack_bags, null, 0))
		for(var/id in list("pickaxe", "axe", "knife", "iron", "sausage", "carrot", "potato", "beer", "splints", "crutch", "soap"))
			var/list/supply = embark_supplies()[id]
			goods[id] = list(supply[1], supply[2] == "Medicine" ? "Supplies" : supply[2])
	return goods

/// Makes one unit of good id at loc. Returns the item.
/proc/adventure_make_good(id, atom/loc)
	var/list/entry = adventure_goods()[id]
	if(!entry)
		return null
	if(length(entry) < 3)
		return embark_make_supply(id, loc)
	var/path = entry[3]
	var/obj/item/I = ispath(path, /obj/item/stack) ? new path(loc, 5) : new path(loc)
	if(entry[4])
		I.apply_material(entry[4])
	if(entry[5])
		I.update_stats(entry[5])
	return I

/// What a trader asks for good id.
/proc/adventure_good_price(id)
	var/static/list/prices = list()
	if(isnull(prices[id]))
		var/obj/item/I = adventure_make_good(id, null)
		prices[id] = I ? adventure_item_price(I) : 0
		qdel(I)
	return prices[id]

/// What a seller asks for this very thing.
/proc/adventure_item_price(obj/item/I)
	return max(round(fortress_item_value(I) * ADVENTURE_COIN_VALUE), ADVENTURE_LEAST_PRICE)

/// What a trader gives for I: nothing for what nobody would buy.
/proc/adventure_sell_price(obj/item/I)
	if(!istype(I) || (I.item_flags & ABSTRACT) || istype(I, /obj/item/adventure_heirloom) || length(I.contents))
		return 0
	return round(fortress_item_value(I) * ADVENTURE_SELL_SHARE)

#undef ADVENTURE_COIN_VALUE
#undef ADVENTURE_LEAST_PRICE
#undef ADVENTURE_SELL_SHARE
