// Stockpiles (Fortress Mode), after Dwarf Fortress. The leader or the manager marks
// out a stockpile: a named rectangle of floor, up to STOCKPILE_MAX_SIDE a side, for
// one kind of goods (trade_categories()) or anything. The floor shows a tint of the
// stockpile's colour. Stockpiles do not move goods themselves; they let the fortress
// count what it has and send dwarves to tidy up:
//
// - Stockpiles (IC tab) shows what lies in each stockpile, kind by kind, counting
//   stacks by amount and what is in crates and bags on its tiles.
// - Post hauling orders puts one job board order per stockpile whose kind of goods
//   lies about outside every stockpile, at least STOCKPILE_HAUL_MIN of them.
//
// A stockpile of kind FORTRESS_PASTURE is a pasture for animals (husbandry.dm); of kind
// FORTRESS_TAVERN or FORTRESS_TEMPLE, a location (locations.dm); of kind FORTRESS_BEDROOM,
// FORTRESS_OFFICE or FORTRESS_TOMB, a room of one dwarf's (rooms.dm); of kind FORTRESS_BARRACKS,
// where squads train (training.dm). These zones hold no goods.
//
// Stockpiles are saved with the fortress and drawn again when it loads. On a storey
// map a stockpile lies on one storey (the marker's), and only counts goods there.

#define STOCKPILE_MAX_SIDE 10
#define STOCKPILE_MAX_COUNT 20
#define STOCKPILE_HAUL_MIN 5
#define STOCKPILE_ANYTHING "anything"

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
		"food" = "#60c040", FORTRESS_PASTURE = "#40a0a0", FORTRESS_TAVERN = "#e08040", FORTRESS_TEMPLE = "#8080ff", FORTRESS_BEDROOM = "#6080c0", FORTRESS_OFFICE = "#c0a060", FORTRESS_TOMB = "#808090", FORTRESS_BARRACKS = "#906040", "drink" = "#4080c0", "tools" = "#e0c040", "gems" = "#40d0e0", "cloth and leather" = "#c09070", "stone and wood" = "#a07850")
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
	return x2 >= x1 && y2 >= y1 && x2 - x1 < STOCKPILE_MAX_SIDE && y2 - y1 < STOCKPILE_MAX_SIDE && z >= 1 && z <= world.maxz

/// kind if a stockpile may be of it, else STOCKPILE_ANYTHING.
/proc/stockpile_kind(kind)
	return (stockpile_is_zone(kind) || (kind in trade_categories())) ? kind : STOCKPILE_ANYTHING

/// TRUE for the kinds of stockpile that hold no goods: pastures, taverns, temples, barracks and rooms.
/proc/stockpile_is_zone(kind)
	return kind == FORTRESS_PASTURE || kind == FORTRESS_TAVERN || kind == FORTRESS_TEMPLE || kind == FORTRESS_BARRACKS || stockpile_is_room(kind)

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

/// The stocks report, as HTML.
/datum/fortress_state/proc/stocks_report()
	var/list/lines = list("<h2>Stockpiles</h2>")
	if(!length(stockpiles))
		lines += "<p>The fortress has no stockpiles yet.</p>"
	var/list/totals = list()
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind == FORTRESS_TAVERN || S.kind == FORTRESS_TEMPLE || S.kind == FORTRESS_BARRACKS || stockpile_is_room(S.kind))
			lines += "<p><b>[html_encode(S.name)]</b> ([stockpile_is_room(S.kind) ? S.room_words() : location_words(S)], [S.x2 - S.x1 + 1]x[S.y2 - S.y1 + 1] at [S.x1], [S.y1][S.storey ? ", [storey_name(S.storey)]" : ""])</p>"
			continue
		var/list/counts = S.kind == FORTRESS_PASTURE ? pasture_animal_counts(S) : S.count()
		var/list/parts = list()
		for(var/kind in counts)
			parts += "[counts[kind]] [kind]"
			if(S.kind != FORTRESS_PASTURE)
				totals[kind] = (totals[kind] || 0) + counts[kind]
		lines += "<p><b>[html_encode(S.name)]</b> ([S.kind], [S.x2 - S.x1 + 1]x[S.y2 - S.y1 + 1] at [S.x1], [S.y1][S.storey ? ", [storey_name(S.storey)]" : ""]): [length(parts) ? english_list(parts) : "empty"]</p>"
	if(length(totals))
		var/list/parts = list()
		for(var/kind in totals)
			parts += "[totals[kind]] [kind]"
		lines += "<p><b>In all stockpiles:</b> [english_list(parts)]</p>"
	return jointext(lines, "")

/mob/living/carbon/human/verb/fortress_stockpiles()
	set name = "Stockpiles"
	set category = "IC"
	set desc = "See what the fortress has in its stockpiles, mark out new ones and post hauling orders."
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/choices = list("See the stocks")
	if(fort.can_manage_stockpiles(src))
		choices += list("Mark out a stockpile here", "Remove the stockpile here", "Post hauling orders", "Assign the room here")
	var/choice = tgui_input_list(src, "Stockpiles", "Stockpiles", choices)
	if(QDELETED(src))
		return
	switch(choice)
		if("See the stocks")
			var/datum/browser/popup = new(src, "fortress_stocks", "Stocks", 500, 500)
			popup.set_content(fort.stocks_report())
			popup.open()
		if("Mark out a stockpile here")
			if(!fort.can_manage_stockpiles(src))
				return
			var/turf/T = get_turf(src)
			if(!T || fort.stockpile_at(T, storey_of(src)))
				to_chat(src, span_warning("Stand where the stockpile's south-west corner should be, outside any other stockpile."))
				return
			var/kind = tgui_input_list(src, "What goes in it?", "New stockpile", list(STOCKPILE_ANYTHING) + trade_categories() + list(FORTRESS_PASTURE, FORTRESS_TAVERN, FORTRESS_TEMPLE, FORTRESS_BARRACKS, FORTRESS_BEDROOM, FORTRESS_OFFICE, FORTRESS_TOMB))
			if(!kind || QDELETED(src) || !fort.can_manage_stockpiles(src))
				return
			var/width = tgui_input_number(src, "How wide (east from here)?", "New stockpile", 3, STOCKPILE_MAX_SIDE, 1)
			var/height = tgui_input_number(src, "How deep (north from here)?", "New stockpile", 3, STOCKPILE_MAX_SIDE, 1)
			if(!width || !height || QDELETED(src) || !fort.can_manage_stockpiles(src))
				return
			var/name = tgui_input_text(src, "Name it.", "New stockpile", capitalize(kind), 32)
			if(isnull(name) || QDELETED(src) || stat != CONSCIOUS || !fort.can_manage_stockpiles(src))
				return
			T = get_turf(src)
			if(!T)
				return
			var/result = fort.add_stockpile(name, kind, T.x, T.y, T.z, width, height, storey_of(src))
			if(istext(result))
				to_chat(src, span_warning(result))
				return
			var/datum/stockpile/S = result
			to_chat(src, span_notice("You mark out the [S.name] stockpile."))
		if("Remove the stockpile here")
			if(!fort.can_manage_stockpiles(src))
				return
			var/datum/stockpile/S = fort.stockpile_at(get_turf(src), storey_of(src))
			if(!S)
				to_chat(src, span_warning("You are not standing in a stockpile."))
				return
			to_chat(src, span_notice("The [S.name] stockpile is no more."))
			fort.remove_stockpile(S)
		if("Assign the room here")
			var/datum/stockpile/S = fort.stockpile_at(get_turf(src), storey_of(src))
			if(!fort.can_manage_stockpiles(src))
				return
			if(!S || !stockpile_is_room(S.kind))
				to_chat(src, span_warning("Stand in a bedroom, an office or a tomb."))
				return
			if(S.occupied)
				to_chat(src, span_warning("[S.owner_name] rests here."))
				return
			var/list/dwarves = list("Nobody" = null)
			for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
				if(H.stat != DEAD)
					dwarves[avoid_assoc_duplicate_keys(H.real_name, dwarves)] = H
			var/pick = tgui_input_list(src, "Whose [S.kind] is the [S.name]? Now: [S.owner_name || "nobody"].", "Assign a room", dwarves)
			if(!pick || QDELETED(src) || stat != CONSCIOUS || QDELETED(S) || !fort.can_manage_stockpiles(src))
				return
			if(fort.assign_room(S, dwarves[pick]))
				to_chat(src, span_notice("The [S.name] now belongs to [S.owner_name || "nobody"]."))
			else
				to_chat(src, span_warning("The [S.name] can't be given to them now."))
		if("Post hauling orders")
			if(!fort.can_manage_stockpiles(src))
				return
			to_chat(src, span_notice("You look over what lies about the fortress..."))
			var/posted = fort.post_hauling_orders(src)
			to_chat(src, posted ? span_notice("You post [posted] hauling order\s on the job board.") : span_notice("Nothing needs hauling, or the job board is full."))

#undef STOCKPILE_MAX_SIDE
#undef STOCKPILE_MAX_COUNT
#undef STOCKPILE_HAUL_MIN
#undef STOCKPILE_ANYTHING
