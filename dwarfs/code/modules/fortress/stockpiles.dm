// Stockpiles (Fortress Mode), after Dwarf Fortress. The leader or the manager marks
// out a stockpile: a named rectangle of floor, up to STOCKPILE_MAX_SIDE a side, for
// one kind of goods (trade_categories()) or anything. The floor shows a tint of the
// stockpile's colour. Stockpiles do not move goods themselves; they let the fortress
// count what it has and send dwarves to tidy up:
//
// - Stocks, in the Fortress window, shows what lies in each stockpile, kind by kind,
//   counting stacks by amount and what is in crates and bags on its tiles. New ones are
//   marked out on the window's Plan (plan_page.dm).
// - Post hauling orders puts one job board order per stockpile whose kind of goods
//   lies about outside every stockpile, at least STOCKPILE_HAUL_MIN of them.
//
// A stockpile of kind FORTRESS_PASTURE is a pasture for animals (husbandry.dm); of kind
// FORTRESS_TAVERN or FORTRESS_TEMPLE, a location (locations.dm); of kind FORTRESS_BEDROOM,
// FORTRESS_OFFICE or FORTRESS_TOMB, a room of one dwarf's (rooms.dm); of kind FORTRESS_BARRACKS,
// where squads train (training.dm); of kind FORTRESS_GUILDHALL, where dwarves learn crafts
// (guilds.dm); of kind FORTRESS_LIBRARY, where they read and study (libraries.dm); of kind FORTRESS_MUSEUM,
// where they look at statues and artifacts (museums.dm). These zones hold no goods.
//
// Stockpiles are saved with the fortress and drawn again when it loads. On a storey
// map a stockpile lies on one storey (the marker's), and only counts goods there.

#define STOCKPILE_HAUL_MIN 5
/// How long the Stocks page keeps what it counted.
#define STOCKPILE_COUNT_KEPT (10 SECONDS)

/datum/stockpile
	var/name
	/// A kind of goods from trade_categories(), or STOCKPILE_ANYTHING.
	var/kind = STOCKPILE_ANYTHING
	var/x1
	var/y1
	var/x2
	var/y2
	var/z
	var/storey = 0
	var/list/obj/effect/stockpile_tile/tiles = list()

/datum/stockpile/Destroy()
	QDEL_LIST(tiles)
	return ..()

/datum/stockpile/proc/turfs()
	return block(locate(x1, y1, z), locate(x2, y2, z))

/datum/stockpile/proc/contains(turf/T, on_storey = 0)
	return T && T.z == z && on_storey == storey && T.x >= x1 && T.x <= x2 && T.y >= y1 && T.y <= y2

/datum/stockpile/proc/takes(obj/item/I)
	return kind == STOCKPILE_ANYTHING || trade_category(I) == kind

/datum/stockpile/proc/tint()
	var/static/list/colors = list("metal bars" = "#c0c0c0", "weapons" = "#c04040", "ranged weapons and ammo" = "#a04040", "shields" = "#c08040", "clothing and armour" = "#a060c0", "medical" = "#f06060",
		"food" = "#60c040", FORTRESS_PASTURE = "#40a0a0", FORTRESS_TAVERN = "#e08040", FORTRESS_TEMPLE = "#8080ff", FORTRESS_BEDROOM = "#6080c0", FORTRESS_OFFICE = "#c0a060", FORTRESS_TOMB = "#808090", FORTRESS_BARRACKS = "#906040", FORTRESS_GUILDHALL = "#b0a050", FORTRESS_LIBRARY = "#a07090", FORTRESS_MUSEUM = "#70a0a8", "statues and trophies" = "#b8a878", "drink" = "#4080c0", "tools" = "#e0c040", "gems" = "#40d0e0", "cloth and leather" = "#c09070", "stone and wood" = "#a07850")
	return colors[kind] || "#ffffff"

/// Draws the stockpile's floor tint.
/datum/stockpile/proc/draw()
	QDEL_LIST(tiles)
	for(var/turf/T as anything in turfs())
		var/obj/effect/stockpile_tile/tile = storey_new(/obj/effect/stockpile_tile, T, storey)
		tile.color = tint()
		tile.name = stockpile_is_zone(kind) ? "[name] [kind]" : "[name] stockpile"
		tiles += tile

/// Kind of goods to how many lie in the stockpile.
/datum/stockpile/proc/count()
	. = list()
	for(var/turf/T as anything in turfs())
		for(var/obj/item/I in T)
			if(storey_of(I) != storey)
				continue
			stockpile_count_item(I, .)
			for(var/obj/item/inner in I.contents)
				stockpile_count_item(inner, .)
		for(var/obj/structure/S in T)
			if(storey_of(S) != storey)
				continue
			for(var/obj/item/inner in S.contents)
				stockpile_count_item(inner, .)

/datum/stockpile/proc/to_list()
	. = list("name" = name, "kind" = kind, "x1" = x1, "y1" = y1, "x2" = x2, "y2" = y2, "z" = z, "storey" = storey)
	if(owner_name)
		.["owner_key"] = owner_key
		.["owner_name"] = owner_name
		.["occupied"] = occupied
	if(craft)
		.["craft"] = craft

/datum/stockpile/proc/from_list(list/data)
	if(!islist(data) || !istext(data["name"]))
		return FALSE
	for(var/key in list("x1", "y1", "x2", "y2", "z"))
		if(!isnum(data[key]))
			return FALSE
	name = data["name"]
	kind = stockpile_kind(data["kind"])
	x1 = data["x1"]
	y1 = data["y1"]
	x2 = data["x2"]
	y2 = data["y2"]
	z = data["z"]
	storey = STOREY_VALID(data["storey"]) ? data["storey"] : 0
	if(stockpile_is_room(kind) && istext(data["owner_name"]))
		owner_name = data["owner_name"]
		owner_key = istext(data["owner_key"]) ? data["owner_key"] : null
		occupied = !!data["occupied"]
	if(kind == FORTRESS_GUILDHALL && istext(data["craft"]) && guild_crafts()[data["craft"]])
		craft = data["craft"]
	return x2 >= x1 && y2 >= y1 && x2 - x1 < STOCKPILE_MAX_SIDE && y2 - y1 < STOCKPILE_MAX_SIDE && z >= 1 && z <= world.maxz

/// kind if a stockpile may be of it, else STOCKPILE_ANYTHING.
/proc/stockpile_kind(kind)
	return (stockpile_is_zone(kind) || (kind in trade_categories())) ? kind : STOCKPILE_ANYTHING

/// TRUE for the kinds of stockpile that hold no goods: pastures, places and rooms.
/proc/stockpile_is_zone(kind)
	return kind == FORTRESS_PASTURE || kind == FORTRESS_TAVERN || kind == FORTRESS_TEMPLE || kind == FORTRESS_BARRACKS || kind == FORTRESS_GUILDHALL || kind == FORTRESS_LIBRARY || kind == FORTRESS_MUSEUM || stockpile_is_room(kind)

/// Adds I to a kind-to-count list, stacks by amount.
/proc/stockpile_count_item(obj/item/I, list/counts)
	var/kind = trade_category(I) || "other"
	var/amount = 1
	if(isstack(I))
		var/obj/item/stack/S = I
		amount = S.amount
	counts[kind] = (counts[kind] || 0) + amount

/obj/effect/stockpile_tile
	name = "stockpile"
	icon = 'icons/effects/alphacolors.dmi'
	icon_state = "white"
	alpha = 40
	layer = LOW_OBJ_LAYER - 0.01
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	anchored = TRUE

/datum/fortress_state
	var/list/datum/stockpile/stockpiles = list()
	var/stockpiles_drawn = FALSE

/datum/fortress_state/proc/can_manage_stockpiles(mob/user)
	return is_leader(user) || holds_position(user, FORTRESS_POSITION_MANAGER) || check_rights_for(user.client, R_ADMIN) || !leader_alive()

/// The stockpile called name, or null.
/datum/fortress_state/proc/stockpile_named(name)
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.name == name)
			return S
	return null

/// The stockpile on T (on storey), or null.
/datum/fortress_state/proc/stockpile_at(turf/T, storey = 0)
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.contains(T, storey))
			return S
	return null

/// Makes a stockpile from corner (x, y, z), width by height. Returns it, or why not.
/datum/fortress_state/proc/add_stockpile(name, kind, x, y, z, width, height, storey = 0)
	if(!zone_fits(stockpile_kind(kind), STOCKPILE_MAX_COUNT))
		return "The fortress has as many stockpiles as it can keep track of."
	width = clamp(round(width), 1, STOCKPILE_MAX_SIDE)
	height = clamp(round(height), 1, STOCKPILE_MAX_SIDE)
	var/datum/stockpile/S = new
	S.name = trim(strip_html_simple(name, 32)) || "Stockpile [length(stockpiles) + 1]"
	S.kind = stockpile_kind(kind)
	S.x1 = x
	S.y1 = y
	S.x2 = min(x + width - 1, world.maxx)
	S.y2 = min(y + height - 1, world.maxy)
	S.z = z
	S.storey = STOREY_VALID(storey) ? storey : 0
	for(var/datum/stockpile/other as anything in stockpiles)
		if(other.z == z && other.storey == S.storey && other.x1 <= S.x2 && S.x1 <= other.x2 && other.y1 <= S.y2 && S.y1 <= other.y2)
			qdel(S)
			return "That overlaps the [other.name] stockpile."
	stockpiles += S
	if(S.kind == FORTRESS_GUILDHALL)
		set_up_guildhall(S)
	S.draw()
	return S

/datum/fortress_state/proc/remove_stockpile(datum/stockpile/S)
	stockpiles -= S
	qdel(S)

/// Draws saved stockpiles once the map is up.
/datum/fortress_state/proc/check_stockpiles()
	if(stockpiles_drawn)
		return
	stockpiles_drawn = TRUE
	for(var/datum/stockpile/S as anything in stockpiles)
		S.draw()

/datum/fortress_state/proc/stockpiles_save_record(list/record)
	var/list/saved = list()
	for(var/datum/stockpile/S as anything in stockpiles)
		saved += list(S.to_list())
	record["stockpiles"] = saved

/datum/fortress_state/proc/stockpiles_load_record(list/record)
	QDEL_LIST(stockpiles)
	stockpiles_drawn = FALSE
	var/list/saved = record["stockpiles"]
	if(!islist(saved))
		return
	for(var/list/data in saved)
		var/datum/stockpile/S = new
		if(S.from_list(data) && zone_fits(S.kind, STOCKPILE_MAX_COUNT))
			stockpiles += S
		else
			qdel(S)

/// Kind of goods to how many lie loose on the fortress's levels, outside every stockpile.
/datum/fortress_state/proc/loose_goods()
	. = list()
	var/low = GLOB.bottom_cave_z || 1
	var/high = GLOB.surface_z || world.maxz
	if(storey_map() && GLOB.surface_z) // every storey shares the surface level
		low = GLOB.surface_z
		high = GLOB.surface_z
	var/min_z = min(low, high)
	var/max_z = max(low, high)
	for(var/obj/item/I as anything in GLOB.world_items)
		if(QDELETED(I) || !isturf(I.loc) || I.anchored || I.z < min_z || I.z > max_z || stockpile_at(I.loc, storey_of(I)))
			continue
		var/kind = trade_category(I)
		if(kind)
			stockpile_count_item(I, .)
		CHECK_TICK

/// Posts hauling orders for goods lying outside the stockpiles. Returns how many were posted.
/datum/fortress_state/proc/post_hauling_orders(mob/user, list/loose)
	. = 0
	if(!loose)
		loose = loose_goods()
	for(var/datum/stockpile/S as anything in stockpiles)
		if(stockpile_is_zone(S.kind))
			continue
		var/amount = 0
		if(S.kind == STOCKPILE_ANYTHING)
			for(var/kind in loose)
				amount += loose[kind]
		else
			amount = loose[S.kind] || 0
		if(amount < STOCKPILE_HAUL_MIN)
			continue
		var/what = S.kind == STOCKPILE_ANYTHING ? "goods" : S.kind
		var/datum/job_order/order = post_order(user, "Haul [amount] [what] to the [S.name] stockpile ([S.x1], [S.y1][S.storey ? ", [storey_name(S.storey)]" : ""]).")
		if(order)
			order.kind = JOB_ORDER_KIND_HAUL
			order.stockpile_name = S.name
			.++
		if(S.kind == STOCKPILE_ANYTHING)
			loose = list()
		else
			loose -= S.kind

/// Every stockpile, zone and room as the Fortress window shows it to user.
/datum/fortress_state/proc/zones_ui_data(mob/user)
	. = list()
	for(var/datum/stockpile/S as anything in stockpiles)
		var/room = stockpile_is_room(S.kind)
		var/list/holds = list()
		var/words
		if(S.kind == FORTRESS_PASTURE)
			holds = pasture_animal_counts(S)
		else if(stockpile_is_zone(S.kind))
			words = room ? S.room_words() : location_words(S)
		else
			holds = S.count()
		var/list/counts = list()
		for(var/kind in holds)
			counts += list(list("kind" = kind, "count" = holds[kind]))
		. += list(list(
			"id" = REF(S),
			"name" = S.name,
			"kind" = S.kind,
			"goods" = !stockpile_is_zone(S.kind),
			"room" = room,
			"color" = S.tint(),
			"width" = S.x2 - S.x1 + 1,
			"height" = S.y2 - S.y1 + 1,
			"where" = user ? squad_direction_text(user, locate(round((S.x1 + S.x2) / 2), round((S.y1 + S.y2) / 2), S.z), S.storey) : null,
			"holds" = counts,
			"words" = words,
			"owner" = S.owner_name,
			"occupied" = !!S.occupied,
			"craft" = S.craft,
		))

/// The living dwarves as list(key, name), for picking one in a window.
/datum/fortress_state/proc/dwarves_ui_data()
	. = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD)
			. += list(list("key" = fortress_member_key(H), "name" = H.real_name))

/datum/fortress_page/stocks
	id = "stocks"

/datum/fortress_page/stocks/page_data(datum/fortress_window/window, mob/living/user)
	var/datum/fortress_state/fort = GLOB.fortress
	return list(
		"zones" = window.kept_data("zones", STOCKPILE_COUNT_KEPT) || window.keep_data("zones", fort.zones_ui_data(user)),
		"dwarves" = fort.dwarves_ui_data(),
		"max_zones" = STOCKPILE_MAX_COUNT,
		"zone_count" = fort.count_zones(FALSE),
	)

/datum/fortress_page/stocks/page_static_data(datum/fortress_window/window, mob/living/user)
	var/list/crafts = list()
	for(var/craft in guild_crafts())
		crafts += list(list("key" = craft, "name" = "The [guild_crafts()[craft]["who"]]"))
	return list("crafts" = crafts)

/datum/fortress_page/stocks/page_act(datum/fortress_window/window, mob/living/carbon/human/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort.can_manage_stockpiles(user))
		return FALSE
	if(action == "haul")
		INVOKE_ASYNC(src, PROC_REF(post_hauling), window, user)
		return TRUE
	var/datum/stockpile/S = istext(params["id"]) ? (locate(params["id"]) in fort.stockpiles) : null
	if(!S)
		return FALSE
	switch(action)
		if("remove_zone")
			if(S.occupied)
				window.tell(user, "[S.owner_name] rests in the [S.name].", FALSE)
				return FALSE
			window.tell(user, "The [S.name] is no more.")
			fort.remove_stockpile(S)
			return TRUE
		if("hall_craft")
			if(!fort.set_hall_craft(S, params["craft"]))
				return FALSE
			window.tell(user, "The [S.name] is for [S.craft ? "the [guild_crafts()[S.craft]["who"]]" : "every craft"] now.")
			return TRUE
		if("assign_room")
			if(!stockpile_is_room(S.kind) || S.occupied)
				return FALSE
			var/mob/living/carbon/human/owner
			if(params["key"])
				owner = fort.dwarf_by_key(params["key"])
				if(!owner)
					return FALSE
			if(!fort.assign_room(S, owner))
				window.tell(user, "The [S.name] can't be given to them now.", FALSE)
				return FALSE
			window.tell(user, "The [S.name] now belongs to [S.owner_name || "nobody"].")
			return TRUE
	return FALSE

/// Looks over everything that lies about, which can take a moment, and posts the hauling orders for it.
/datum/fortress_page/stocks/proc/post_hauling(datum/fortress_window/window, mob/living/carbon/human/user)
	var/posted = GLOB.fortress.post_hauling_orders(user)
	if(QDELETED(window) || QDELETED(user))
		return
	if(posted)
		window.tell(user, "You post [posted] hauling order\s on the job board.")
	else
		window.tell(user, "Nothing needs hauling, or the job board is full.", FALSE)

/mob/living/carbon/human/verb/fortress_stockpiles()
	set name = "Stockpiles"
	set category = "Fortress"
	set desc = "See what the fortress has in its stockpiles, who owns which room, and post hauling orders."
	open_fortress_window(src, "stocks")

#undef STOCKPILE_HAUL_MIN
#undef STOCKPILE_COUNT_KEPT
