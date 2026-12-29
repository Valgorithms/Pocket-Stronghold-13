// The rooms the overseer knows how to build, when a fortress wants them, and how it furnishes them.
//
// Every room is five by five with its door in the middle of the front wall, and the middle column
// is kept clear so that everybody gets by. Places in a room are counted from its back corner:
// "dx" along the corridor and "dy" away from the back wall, each from 0 to 4.

/// How long a blueprint may lie there for want of something before the room is called done without it, in rounds.
#define OVERSEER_GIVE_UP 80
/// Blueprints that lie about at once.
#define OVERSEER_BLUEPRINTS 10
/// Of those, in one room, so that six beds do not keep the first workbench waiting.
#define OVERSEER_ROOM_BLUEPRINTS 3

/// Id = list("name", "why" (for the coordinator), "things" = list(list(blueprint, dx, dy, dir)), "zones" = list(list(kind, dx1, dy1, dx2, dy2)), "plots" = list(list(dx, dy))).
/proc/overseer_plans()
	var/static/list/plans
	if(plans)
		return plans
	plans = list(
		"larder" = list("name" = "a larder", "why" = "keeps food and drink where everybody finds them",
			"zones" = list(list("food", 0, 0, 4, 2), list("drink", 0, 3, 1, 4), list("medical", 3, 3, 4, 4)),
			"things" = list(list(/obj/structure/blueprint/barrel, 0, 4, SOUTH), list(/obj/structure/blueprint/barrel, 1, 4, SOUTH))),
		"stores" = list("name" = "a store room", "why" = "keeps wood, stone, metal and tools near the workshops",
			"zones" = list(list("stone and wood", 0, 0, 4, 2), list("metal bars", 0, 3, 1, 4), list("tools", 3, 3, 4, 4))),
		"wardrobe" = list("name" = "a wardrobe and armoury", "why" = "only stores cloth, clothes, armour and weapons, and makes none",
			"zones" = list(list("clothing and armour", 0, 0, 4, 1), list("cloth and leather", 0, 2, 1, 4), list("weapons", 3, 2, 4, 3), list("shields", 3, 4, 4, 4))),
		"dormitory" = list("name" = "a dormitory", "why" = "six beds, so that nobody sleeps on the ground",
			"things" = list(
				list(/obj/structure/blueprint/bed, 0, 0, SOUTH), list(/obj/structure/blueprint/bed, 4, 0, SOUTH),
				list(/obj/structure/blueprint/bed, 0, 2, SOUTH), list(/obj/structure/blueprint/bed, 4, 2, SOUTH),
				list(/obj/structure/blueprint/bed, 0, 4, SOUTH), list(/obj/structure/blueprint/bed, 4, 4, SOUTH))),
		"workshop" = list("name" = "a carpenter's workshop", "why" = "makes tools, handles, containers and furniture",
			"things" = list(
				list(/obj/structure/blueprint/large/workbench, 3, 0, SOUTH),
				list(/obj/structure/blueprint/large/carpenters_table, 0, 0, SOUTH))),
		"smithy" = list("name" = "a smithy", "why" = "smelts ore into bars and forges tools, weapons and armour",
			"things" = list(
				list(/obj/structure/blueprint/smelter, 0, 0, SOUTH), list(/obj/structure/blueprint/forge, 4, 0, SOUTH),
				list(/obj/structure/blueprint/barrel, 4, 4, SOUTH), list(/obj/structure/blueprint/anvil, 4, 2, SOUTH))),
		"farm" = list("name" = "a farm", "why" = "grows plump helmets and cave wheat all year",
			"things" = list(list(/obj/structure/blueprint/composter, 1, 4, SOUTH)),
			"plots" = list(list(0, 0), list(1, 0), list(3, 0), list(4, 0), list(0, 2), list(1, 2), list(3, 2), list(4, 2), list(0, 4), list(4, 4))),
		"kitchen" = list("name" = "a kitchen and brewery", "why" = "cooks meals and brews beer",
			"things" = list(
				list(/obj/structure/blueprint/stove, 0, 0, SOUTH), list(/obj/structure/blueprint/barrel, 0, 4, SOUTH),
				list(/obj/structure/blueprint/quern, 1, 0, SOUTH), list(/obj/structure/blueprint/oven, 0, 2, SOUTH),
				list(/obj/structure/blueprint/large/brewery, 3, 0, SOUTH), list(/obj/structure/blueprint/press, 4, 4, SOUTH))),
		"hall" = list("name" = "a dining hall", "why" = "a tavern where dwarves eat, drink and make friends",
			"zones" = list(list(FORTRESS_TAVERN, 0, 0, 4, 4)),
			"things" = list(
				list(/obj/structure/blueprint/stone_table, 0, 1, SOUTH), list(/obj/structure/blueprint/stone_chair, 1, 1, WEST),
				list(/obj/structure/blueprint/stone_table, 4, 1, SOUTH), list(/obj/structure/blueprint/stone_chair, 3, 1, EAST),
				list(/obj/structure/blueprint/stone_table, 0, 3, SOUTH), list(/obj/structure/blueprint/stone_chair, 1, 3, WEST),
				list(/obj/structure/blueprint/stone_table, 4, 3, SOUTH), list(/obj/structure/blueprint/stone_chair, 3, 3, EAST))),
		"temple" = list("name" = "a temple", "why" = "dwarves need to pray",
			"zones" = list(list(FORTRESS_TEMPLE, 0, 0, 4, 4)),
			"things" = list(list(/obj/structure/blueprint/stone_chair, 0, 3, NORTH), list(/obj/structure/blueprint/stone_chair, 4, 3, NORTH))),
		"crafts" = list("name" = "a craft workshop", "why" = "makes trinkets and pottery to sell to the caravans",
			"things" = list(
				list(/obj/structure/blueprint/craftsdwarf_table, 0, 0, SOUTH), list(/obj/structure/blueprint/kiln, 4, 0, SOUTH))),
		"tailor" = list("name" = "a tailor's workshop", "why" = "sews clothes, weaves cloth and tans hides",
			"things" = list(
				list(/obj/structure/blueprint/dryer, 4, 4, SOUTH), list(/obj/structure/blueprint/loom, 0, 0, SOUTH),
				list(/obj/structure/blueprint/tailor_table, 4, 0, SOUTH))),
		"barracks" = list("name" = "a barracks", "why" = "where squads train for war",
			"zones" = list(list(FORTRESS_BARRACKS, 0, 0, 4, 4)),
			"things" = list(
				list(/obj/structure/blueprint/bed, 0, 4, SOUTH), list(/obj/structure/blueprint/bed, 4, 4, SOUTH),
				list(/obj/structure/blueprint/training_dummy, 0, 1, SOUTH), list(/obj/structure/blueprint/training_dummy, 4, 1, SOUTH))),
		"hospital" = list("name" = "a hospital", "why" = "where the wounded are nursed",
			"things" = list(
				list(/obj/structure/blueprint/hospital_bed, 0, 0, SOUTH), list(/obj/structure/blueprint/hospital_bed, 4, 0, SOUTH),
				list(/obj/structure/blueprint/surgery_table, 4, 3, SOUTH))),
		"bedroom" = list("name" = "a bedroom", "why" = "a room of its own makes a dwarf wake happy",
			"zones" = list(list(FORTRESS_BEDROOM, 0, 0, 4, 4)),
			"things" = list(list(/obj/structure/blueprint/bed, 0, 0, SOUTH), list(/obj/structure/blueprint/stone_table, 4, 0, SOUTH), list(/obj/structure/blueprint/stone_chair, 3, 0, EAST))),
		"tomb" = list("name" = "a tomb", "why" = "the dead must rest in peace, or their ghosts will not",
			"zones" = list(list(FORTRESS_TOMB, 0, 0, 1, 4), list(FORTRESS_TOMB, 3, 0, 4, 4)),
			"things" = list(list(/obj/structure/blueprint/sarcophagus, 0, 1, SOUTH), list(/obj/structure/blueprint/sarcophagus, 4, 1, SOUTH))),
		"library" = list("name" = "a library", "why" = "where dwarves read, study and write books",
			"zones" = list(list(FORTRESS_LIBRARY, 0, 0, 4, 4)),
			"things" = list(
				list(/obj/structure/blueprint/bookcase, 0, 0, SOUTH), list(/obj/structure/blueprint/bookcase, 1, 0, SOUTH),
				list(/obj/structure/blueprint/scribe_desk, 4, 0, SOUTH), list(/obj/structure/blueprint/stone_table, 0, 3, SOUTH), list(/obj/structure/blueprint/stone_chair, 1, 3, WEST))),
	)
	return plans

/// The plans the fortress has a use for now, id = how badly. There is always something to build.
/datum/overseer/proc/wanted_plans()
	. = list()
	var/datum/fortress_state/fort = GLOB.fortress
	var/pop = max(fort.population(), 1)
	// Id = list(how many the fortress wants, how much the first one matters).
	var/list/wants = list(
		"stores" = list(1 + round(pop / 15), 100),
		"dormitory" = list(CEILING(pop / 6, 1), 95),
		"workshop" = list(1 + round(pop / 20), 94),
		"larder" = list(1 + round(pop / 12), 92),
		"smithy" = list(1 + round(pop / 25), 90),
		"farm" = list(CEILING(pop / 6, 1), 98),
		"hall" = list(1 + round(pop / 16), 72),
		"kitchen" = list(1 + round(pop / 20), 80),
		"temple" = list(1 + round(pop / 40), 60),
		"crafts" = list(1 + round(pop / 25), 96),
		"tailor" = list(1 + round(pop / 25), 55),
		"wardrobe" = list(1 + round(pop / 20), 52),
		"barracks" = list(pop >= 10 ? 1 + round(pop / 20) : 0, 56),
		"hospital" = list(1 + round(pop / 30), 48),
		"tomb" = list(1 + round(pop / 20), 40),
		"library" = list(pop >= 12 ? 1 : 0, 35),
		"bedroom" = list(pop, 30))
	if(stocks["food"] < pop * 4)
		wants["farm"][2] = 97
	for(var/id in wants)
		var/list/want = wants[id]
		var/have = count_rooms(id)
		if(have < want[1])
			.[id] = want[2] - 6 * have
	if(!length(.))
		.["bedroom"] = 10

/// How many rooms begun earlier still wait for their furniture, for a blueprint in one of the overseer's rooms.
/datum/overseer/proc/rooms_before(obj/structure/blueprint/bp)
	. = 0
	if(isnull(x0))
		return
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.stage != OVERSEER_FURNISHING)
			continue
		var/turf/one = room_spot(room, 0, 0)
		var/turf/two = room_spot(room, 4, 4)
		if(room.storey == storey_of(bp) && bp.x >= min(one.x, two.x) && bp.x <= max(one.x, two.x) && bp.y >= min(one.y, two.y) && bp.y <= max(one.y, two.y))
			return
		.++
	return 0

/// Marks out the zones of a dug room and lays its blueprints, and calls it done when all of it stands.
/datum/overseer/proc/furnish_room(datum/overseer_room/room)
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/plan = overseer_plans()[room.plan]
	if(room.rounds <= 1)
		for(var/list/zone in plan["zones"])
			var/turf/one = room_spot(room, zone[2], zone[3])
			var/turf/two = room_spot(room, zone[4], zone[5])
			if(fort.stockpile_at(one, room.storey))
				continue
			var/west = min(one.x, two.x)
			var/south = min(one.y, two.y)
			fort.add_stockpile(fort.free_zone_name(zone[1]), zone[1], west, south, z0, abs(one.x - two.x) + 1, abs(one.y - two.y) + 1, room.storey)
	var/waiting = 0
	var/number = 0
	var/laid = 0
	for(var/list/thing in plan["things"])
		number++
		if(number in room.built)
			continue
		var/obj/structure/blueprint/sort = thing[1]
		var/turf/T = room_spot(room, thing[2], thing[3])
		if(initial(sort.x_size) > 1 && way == -1)
			T = locate(T.x - 1, T.y, T.z)
		if(storey_locate_at(initial(sort.target_structure), T, room.storey))
			room.built += number
			continue
		waiting++
		if(storey_locate_at(/obj/structure/blueprint, T, room.storey))
			laid++
			continue
		if(room.rounds > OVERSEER_GIVE_UP)
			room.built += number
			continue
		if(laid < OVERSEER_ROOM_BLUEPRINTS && open_blueprints() < OVERSEER_BLUEPRINTS)
			laid++
			lay_blueprint(sort, T, room.storey, room_dir(room, thing[4]))
	if(!waiting && !length(plot_spots(room)))
		room.stage = OVERSEER_DONE
		room.rounds = 0
		fort.add_chronicle("The dwarves finished [plan["name"]].")

/// A plan's direction as it is in this room, which may be a mirror image.
/datum/overseer/proc/room_dir(datum/overseer_room/room, dir)
	if(way == -1 && (dir & (EAST|WEST)))
		return REVERSE_DIR(dir)
	if(room.slot % 2 && (dir & (NORTH|SOUTH)))
		return REVERSE_DIR(dir)
	return dir

/// The plots of a farm.
/datum/overseer/proc/farm_plots(datum/overseer_room/room)
	. = list()
	var/list/plan = overseer_plans()[room.plan]
	for(var/list/place in plan["plots"])
		var/obj/structure/farm_plot/plot = storey_locate_at(/obj/structure/farm_plot, room_spot(room, place[1], place[2]), room.storey)
		if(plot)
			. += plot

/// The tiles of a farm that still want a plot.
/datum/overseer/proc/plot_spots(datum/overseer_room/room)
	. = list()
	var/list/plan = overseer_plans()[room.plan]
	for(var/list/place in plan["plots"])
		var/turf/T = room_spot(room, place[1], place[2])
		if(!storey_locate_at(/obj/structure/farm_plot, T, room.storey) && !T.is_blocked_turf(TRUE, storey = room.storey))
			. += T

/// Lays a blueprint as a builder's hammer would. Returns it, or null when there is no room.
/datum/overseer/proc/lay_blueprint(kind, turf/T, storey, dir = SOUTH)
	var/obj/structure/blueprint/sort = kind
	for(var/turf/other as anything in block(T.x, T.y, T.z, T.x + initial(sort.x_size) - 1, T.y + initial(sort.y_size) - 1, T.z))
		if(!storey_floor_at(other, storey) || other.is_blocked_turf(storey = storey) || storey_locate_at(/obj/structure/blueprint, other, storey))
			return null
	var/obj/structure/blueprint/placed = new kind(T)
	placed.set_storey(storey)
	placed.dir = dir
	placed.update_appearance()
	return placed

/// Every blueprint the fortress has waiting to be built near the stairs.
/datum/overseer/proc/open_blueprints()
	. = 0
	for(var/obj/structure/blueprint/bp as anything in GLOB.fortress_blueprints)
		if(!QDELETED(bp) && isturf(bp.loc))
			.++

// ---- on the surface ------------------------------------------------------------------------

/// A trade depot near the wagon, so that caravans call, once the dwarves have a roof and stores.
/datum/overseer/proc/surface_works()
	if(fortress_trade_depot() || !rooms_done() || stocks["planks"] + stocks["logs"] * 4 < 20)
		return
	for(var/obj/structure/blueprint/trade_depot/begun in GLOB.fortress_blueprints)
		return
	var/turf/centre = locate(x0, y0, z0)
	var/turf/best
	var/best_dist = INFINITY
	for(var/turf/T as anything in RANGE_TURFS(12, centre))
		var/dist = get_dist(T, centre)
		if(dist < 4 || dist >= best_dist)
			continue
		var/clear = TRUE
		for(var/turf/near as anything in RANGE_TURFS(1, T))
			if(!istype(near, /turf/open/floor) || near.is_blocked_turf(TRUE, storey = 0) || !GLOB.fortress.may_plan_at(near, 0) || storey_piece_at(near, 0, /obj/structure/storey/stairs))
				clear = FALSE
				break
		if(clear)
			best = T
			best_dist = dist
	if(best)
		lay_blueprint(/obj/structure/blueprint/trade_depot, best, 0)

#undef OVERSEER_GIVE_UP
#undef OVERSEER_BLUEPRINTS
#undef OVERSEER_ROOM_BLUEPRINTS
