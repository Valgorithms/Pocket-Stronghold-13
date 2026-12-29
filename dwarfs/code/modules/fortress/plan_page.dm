// The Plan page of the Fortress window: a map of the ground around the dwarf, on the storey
// they stand on, to mark out work on by dragging a box: rock to dig, channels, trees to fell, stockpiles,
// rooms and other zones, and burrows.
//
// The map shows only what the fortress has seen. /datum/fortress_state/var/plan_seen remembers
// every tile a living dwarf has had in sight (check_plan_sight(), every half minute, and whoever
// has the map open), and every other tile looks alike, so a cave nobody has found stays hidden.
// It is not saved: the dwarves see their halls again as they walk through them.
//
// The box comes from the player's window, so everything about it is checked again here.

/// How many tiles the map shows each way from the dwarf.
#define PLAN_HALF_WIDTH 15
#define PLAN_HALF_HEIGHT 11
#define PLAN_WIDTH (PLAN_HALF_WIDTH * 2 + 1)
#define PLAN_HEIGHT (PLAN_HALF_HEIGHT * 2 + 1)
/// How long the ground on the map is kept while the dwarf stands still.
#define PLAN_KEPT (3 SECONDS)
/// How far a dwarf sees for the half-minute look around.
#define PLAN_SIGHT 7

// What a tile looks like on the map. The window draws each its own way (_Fortress/Plan.tsx).
#define PLAN_TILE_UNSEEN "?"
#define PLAN_TILE_ROCK "#"
#define PLAN_TILE_WALL "W"
#define PLAN_TILE_FLOOR "."
#define PLAN_TILE_SOIL ","
#define PLAN_TILE_AIR "_"
#define PLAN_TILE_CHANNEL "u"
#define PLAN_TILE_WATER "~"
#define PLAN_TILE_LAVA "!"
#define PLAN_TILE_TREE "T"
#define PLAN_TILE_STAIRS "<"
#define PLAN_TILE_DOOR "+"
#define PLAN_TILE_THING "o"

/datum/fortress_state
	/// "z,storey" = alist(turf = TRUE) of every tile a dwarf of the fortress has seen there.
	var/tmp/list/plan_seen = list()

/// The tiles someone on T on storey has in sight, dark or not, as alist(turf = TRUE).
/proc/plan_sight(turf/T, storey, rx, ry)
	if(storey)
		return storey_seen_turfs(T, storey, rx, ry)
	. = alist()
	for(var/turf/seen in dview("[rx * 2 + 1]x[ry * 2 + 1]", T))
		.[seen] = TRUE

/// Remembers what someone on T on storey has in sight. Returns all the fortress has seen of that storey.
/datum/fortress_state/proc/plan_look(turf/T, storey, rx, ry)
	var/key = "[T.z],[storey]"
	var/list/seen = plan_seen[key]
	if(!seen)
		seen = plan_seen[key] = alist()
	for(var/turf/tile as anything in plan_sight(T, storey, rx, ry))
		seen[tile] = TRUE
	return seen

/// Every half minute: what each living dwarf has in sight goes on the fortress's map.
/datum/fortress_state/proc/check_plan_sight()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		var/turf/T = get_turf(H)
		if(T && H.stat == CONSCIOUS)
			plan_look(T, storey_of(H), PLAN_SIGHT, PLAN_SIGHT)
		CHECK_TICK

/// What T on storey looks like on the map.
/proc/plan_tile(turf/T, storey)
	var/ground
	switch(liquid_at(T, storey) && liquid_covers(T, storey, 2))
		if(LIQUID_WATER)
			return PLAN_TILE_WATER
		if(LIQUID_MAGMA)
			return PLAN_TILE_LAVA
	if(!storey)
		if(designation_rock_at(T, 0))
			return PLAN_TILE_ROCK
		if(isclosedturf(T))
			return PLAN_TILE_WALL
		if(isopenspace(T) && !storey_floor_thing(T, 0))
			ground = PLAN_TILE_AIR
		else if(istype(T, /turf/open/water))
			return PLAN_TILE_WATER
		else if(istype(T, /turf/open/lava))
			return PLAN_TILE_LAVA
		else
			ground = istype(T, /turf/open/floor/dirt) ? PLAN_TILE_SOIL : PLAN_TILE_FLOOR
	else
		if(designation_rock_at(T, storey))
			return PLAN_TILE_ROCK
		var/obj/structure/storey/wall/wall = storey_wall_at(T, storey)
		if(wall)
			return wall.natural ? PLAN_TILE_ROCK : PLAN_TILE_WALL
		var/obj/structure/storey/dug/cell = storey_piece_at(T, storey, /obj/structure/storey/dug)
		if(cell?.fluid)
			return cell.fluid == "water" ? PLAN_TILE_WATER : PLAN_TILE_LAVA
		ground = storey_floor_at(T, storey) ? PLAN_TILE_FLOOR : PLAN_TILE_AIR
	if(storey_piece_at(T, storey, /obj/structure/storey/stairs) || storey_piece_at(T, storey, /obj/structure/storey/ladder))
		return PLAN_TILE_STAIRS
	. = ground == PLAN_TILE_AIR || !liquid_channel(T, storey) ? ground : PLAN_TILE_CHANNEL
	for(var/obj/structure/thing in T) // any storey: the next line keeps to one
		if(istype(thing, /obj/structure/storey) || storey_of(thing) != storey)
			continue
		if(istype(thing, /obj/structure/plant/tree))
			return PLAN_TILE_TREE
		if(istype(thing, /obj/structure/stairs) || istype(thing, /obj/structure/ladder))
			return PLAN_TILE_STAIRS
		if(istype(thing, /obj/structure/mineral_door))
			return PLAN_TILE_DOOR
		if(thing.density)
			. = PLAN_TILE_THING

/// What a plan_tile() is for somebody on foot, as page_ground() of the browser page says it: "." ground, "#" in the way, "+" a door, "<" a way to another storey, or null for open air.
/proc/plan_tile_walk(tile)
	switch(tile)
		if(PLAN_TILE_AIR)
			return null
		if(PLAN_TILE_FLOOR, PLAN_TILE_SOIL, PLAN_TILE_CHANNEL)
			return "."
		if(PLAN_TILE_DOOR)
			return "+"
		if(PLAN_TILE_STAIRS)
			return "<"
	return "#"

/datum/fortress_page/plan
	id = "plan"

/datum/fortress_page/plan/page_static_data(datum/fortress_window/window, mob/living/user)
	return list("zone_kinds" = list(
		list("name" = "Stockpiles", "kinds" = list(STOCKPILE_ANYTHING) + trade_category_names()),
		list("name" = "Places", "kinds" = list(FORTRESS_PASTURE, FORTRESS_TAVERN, FORTRESS_TEMPLE, FORTRESS_BARRACKS, FORTRESS_GUILDHALL, FORTRESS_LIBRARY, FORTRESS_MUSEUM)),
		list("name" = "Rooms", "kinds" = list(FORTRESS_BEDROOM, FORTRESS_OFFICE, FORTRESS_TOMB)),
	))

/datum/fortress_page/plan/page_data(datum/fortress_window/window, mob/living/carbon/human/user)
	var/turf/here = get_turf(user)
	if(!here)
		return list("plan" = null)
	var/datum/fortress_state/fort = GLOB.fortress
	var/storey = storey_of(user)
	// Near the edge of the world the map stops there and the dwarf stands off its middle.
	var/width = min(PLAN_WIDTH, world.maxx)
	var/height = min(PLAN_HEIGHT, world.maxy)
	var/x1 = clamp(here.x - PLAN_HALF_WIDTH, 1, world.maxx - width + 1)
	var/y1 = clamp(here.y - PLAN_HALF_HEIGHT, 1, world.maxy - height + 1)
	var/key = "plan [here.x],[here.y],[here.z],[storey]"
	var/list/ground = window.kept_data(key, PLAN_KEPT)
	if(!ground)
		window.kept = list() // the ground around where the dwarf stood before
		ground = window.keep_data(key, plan_ground(fort, here, storey, x1, y1, width, height))
	var/x2 = x1 + width - 1
	var/y2 = y1 + height - 1
	var/list/marks = list()
	for(var/mark in fort.designations)
		var/list/spot = fort.designation_spot_cached(mark)
		var/turf/T = spot?[1]
		if(T && T.z == here.z && spot[2] == storey && T.x >= x1 && T.x <= x2 && T.y >= y1 && T.y <= y2)
			marks += list(list(T.x, T.y, fort.designations[mark]))
	var/list/zones = list()
	for(var/datum/stockpile/S as anything in fort.stockpiles)
		if(S.z == here.z && S.storey == storey && S.x2 >= x1 && S.x1 <= x2 && S.y2 >= y1 && S.y1 <= y2)
			zones += list(list("name" = S.name, "kind" = S.kind, "color" = S.tint(), "box" = list(S.x1, S.y1, S.x2, S.y2)))
	var/list/burrows = list()
	for(var/id in fort.burrows)
		var/datum/burrow/B = fort.burrows[id]
		if(B.z == here.z && B.storey == storey && B.x2 >= x1 && B.x1 <= x2 && B.y2 >= y1 && B.y1 <= y2)
			burrows += list(list("name" = B.name, "color" = B.color, "box" = list(B.x1, B.y1, B.x2, B.y2)))
	return list("plan" = list(
		"x" = x1,
		"y" = y1,
		"z" = here.z,
		"storey" = storey,
		"storey_name" = storey_map() ? storey_name(storey) : null,
		"width" = width,
		"height" = height,
		"tiles" = ground,
		"marks" = marks,
		"zones" = zones,
		"burrows" = burrows,
		"people" = plan_people(user, here, storey, x1, y1, x2, y2),
		"marked" = length(fort.designations),
		"max_marks" = DESIGNATE_MAX,
		"max_box" = DESIGNATE_MAX_SIDE,
		"max_zone" = STOCKPILE_MAX_SIDE,
		"max_burrow" = BURROW_MAX_SIDE,
		"can" = !!fort.can_designate(user),
	))

/// The ground of the map, a row of tiles a line, the northernmost first.
/datum/fortress_page/plan/proc/plan_ground(datum/fortress_state/fort, turf/here, storey, x1, y1, width, height)
	var/list/seen = fort.plan_look(here, storey, PLAN_HALF_WIDTH, PLAN_HALF_HEIGHT)
	. = list()
	for(var/y in y1 + height - 1 to y1 step -1)
		var/list/row = list()
		for(var/x in x1 to x1 + width - 1)
			var/turf/T = locate(x, y, here.z)
			row += seen[T] ? plan_tile(T, storey) : PLAN_TILE_UNSEEN
		. += row.Join()

/// Who stands on the map: the fortress's dwarves, and the enemies user sees, as list(x, y, what).
/datum/fortress_page/plan/proc/plan_people(mob/living/carbon/human/user, turf/here, storey, x1, y1, x2, y2)
	. = list()
	for(var/mob/living/enemy as anything in dwarf_ai_threats(user, PLAN_HALF_WIDTH))
		var/turf/T = get_turf(enemy)
		if(T.y >= y1 && T.y <= y2)
			. += list(list(T.x, T.y, "enemy"))
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		var/turf/T = get_turf(H)
		if(H.stat == DEAD || !T || H == user || T.z != here.z || storey_of(H) != storey)
			continue
		if(T.x >= x1 && T.x <= x2 && T.y >= y1 && T.y <= y2)
			. += list(list(T.x, T.y, "dwarf"))
	. += list(list(here.x, here.y, "you"))

/datum/fortress_page/plan/page_act(datum/fortress_window/window, mob/living/carbon/human/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	if(action != "plan_box")
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/here = get_turf(user)
	if(!here || !fort.can_designate(user))
		return FALSE
	for(var/key in list("x1", "y1", "x2", "y2"))
		if(!isnum(params[key]))
			return FALSE
	var/storey = storey_of(user)
	if(params["z"] != here.z || params["storey"] != storey)
		window.tell(user, "You are on another level now. Draw it again.", FALSE)
		return TRUE
	var/x1 = clamp(round(min(params["x1"], params["x2"])), 1, world.maxx)
	var/y1 = clamp(round(min(params["y1"], params["y2"])), 1, world.maxy)
	var/x2 = clamp(round(max(params["x1"], params["x2"])), 1, world.maxx)
	var/y2 = clamp(round(max(params["y1"], params["y2"])), 1, world.maxy)
	// The dwarf may have walked on a little since the map was drawn, but not off it.
	if(x1 < here.x - PLAN_WIDTH || x2 > here.x + PLAN_WIDTH || y1 < here.y - PLAN_HEIGHT || y2 > here.y + PLAN_HEIGHT)
		return FALSE
	switch(params["tool"])
		if("dig", "channel", "chop", "clear")
			x2 = min(x2, x1 + DESIGNATE_MAX_SIDE - 1)
			y2 = min(y2, y1 + DESIGNATE_MAX_SIDE - 1)
			mark_box(window, user, params["tool"], x1, y1, x2, y2, here.z, storey)
			return TRUE
		if("zone")
			var/kind = istext(params["kind"]) ? stockpile_kind(params["kind"]) : STOCKPILE_ANYTHING
			var/name = istext(params["name"]) && length(trim(params["name"])) ? params["name"] : fort.free_zone_name(kind)
			var/result = fort.add_stockpile(name, kind, x1, y1, here.z, x2 - x1 + 1, y2 - y1 + 1, storey)
			if(istext(result))
				window.tell(user, result, FALSE)
				return TRUE
			var/datum/stockpile/S = result
			window.tell(user, stockpile_is_zone(S.kind) ? "You mark out the [S.name]." : "You mark out the [S.name] stockpile.")
			return TRUE
		if("burrow")
			var/name = istext(params["name"]) && length(trim(params["name"])) ? params["name"] : "Burrow [length(fort.burrows) + 1]"
			var/datum/burrow/B = fort.create_burrow(user, name, x1, y1, x2, y2, here.z, storey, "", istext(params["color"]) ? params["color"] : null, TRUE)
			if(B)
				window.tell(user, "You mark out the [B.name] burrow.")
			else
				window.tell(user, "The burrow could not be marked out.", FALSE)
			return TRUE
	return FALSE

/datum/fortress_page/plan/proc/mark_box(datum/fortress_window/window, mob/living/carbon/human/user, tool, x1, y1, x2, y2, z, storey)
	var/datum/fortress_state/fort = GLOB.fortress
	if(tool == "clear")
		var/cleared = fort.undesignate_box(x1, y1, x2, y2, z, storey)
		window.tell(user, cleared ? "You clear [cleared] mark\s." : "There are no marks there.", !!cleared)
		return
	var/marked = fort.designate_box(x1, y1, x2, y2, z, storey, tool == "dig" ? DESIGNATE_DIG : tool == "channel" ? DESIGNATE_CHANNEL : DESIGNATE_CHOP)
	if(length(fort.designations) >= DESIGNATE_MAX)
		window.tell(user, "You mark [marked] tile\s. The fortress can't keep track of more than [DESIGNATE_MAX] marks.", FALSE)
	else if(tool == "dig")
		window.tell(user, marked ? "You mark [marked] tile\s of rock for digging." : "There is no rock there to mark.", !!marked)
	else if(tool == "channel")
		window.tell(user, marked ? "You mark [marked] tile\s for a channel." : "No channel can be dug there.", !!marked)
	else
		window.tell(user, marked ? "You mark [marked] tree\s for felling." : "There are no trees there to mark.", !!marked)

/// A name for a new zone of kind that no zone has yet: "Food", then "Food 2".
/datum/fortress_state/proc/free_zone_name(kind)
	. = capitalize(kind)
	for(var/n = 2, stockpile_named(.), n++)
		. = "[capitalize(kind)] [n]"

/mob/living/carbon/human/verb/fortress_designate()
	set name = "Designate"
	set category = "Fortress"
	set desc = "Mark out rock to dig, channels, trees to fell, stockpiles, rooms and burrows on a map."
	open_fortress_window(src, "plan")

#undef PLAN_HALF_WIDTH
#undef PLAN_HALF_HEIGHT
#undef PLAN_WIDTH
#undef PLAN_HEIGHT
#undef PLAN_KEPT
#undef PLAN_SIGHT
#undef PLAN_TILE_UNSEEN
#undef PLAN_TILE_ROCK
#undef PLAN_TILE_WALL
#undef PLAN_TILE_FLOOR
#undef PLAN_TILE_SOIL
#undef PLAN_TILE_AIR
#undef PLAN_TILE_CHANNEL
#undef PLAN_TILE_WATER
#undef PLAN_TILE_LAVA
#undef PLAN_TILE_TREE
#undef PLAN_TILE_STAIRS
#undef PLAN_TILE_DOOR
#undef PLAN_TILE_THING
