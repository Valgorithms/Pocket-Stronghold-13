// The overseer (Fortress Mode): plans and grows the fortress while its dwarves have nobody to
// tell them what to build.
//
// Dwarf Fortress has a player for this. Here every dwarf the AI runs does what is marked out,
// and the overseer marks it out, by the same means as a player: designations, zones, blueprints
// and orders. It never makes, moves or digs anything itself.
//
// - overseer_site.dm: where the fortress goes, and its layout: stairs down from near the
//   wagon, and on each level a corridor with rooms on both sides.
// - overseer_rooms.dm: the rooms it knows, and when the fortress wants one.
// - overseer_duties.dm: which dwarves look for which work first.
// - overseer_score.dm: how well the fortress does.
// - overseer_model.dm: Ada, a language model that says what comes next.
// - overseer_talk.dm: talking with the dwarves.
// - overseer_work.dm: what dwarves do for it that nobody marks out: planks, bricks, farm plots.
// - overseer_orders.dm: what the workshops are to make.
// - overseer_trade.dm: caravans, the liaison, messengers, petitions and who holds which office.
// - overseer_traps.dm: weapon traps at the stairs.
// - overseer_war.dm: squads, their arms and training, and the fight against what comes for the fortress.
//
// Every half minute it looks after the rooms begun, and when hands are free it begins the
// room that is wanted most. It keeps out of rock and rooms that players use.
// The leader turns it off and on again on the Labour page of the Fortress window.

/// How many rooms may be dug at once, and how many wait for their furniture, before another is begun.
#define OVERSEER_DIG_AT_ONCE 2
#define OVERSEER_FURNISH_AT_ONCE 4
/// A room that has waited this many of the overseer's rounds for its furniture no longer holds up the next.
#define OVERSEER_PATIENCE 24
/// It has trees felled when there are fewer planks than this about, a log counting for four.
#define OVERSEER_WOOD 90
/// How far from the stairs trees are felled.
#define OVERSEER_WOODS 38
/// Before the smithy stands, with no more bars of the anvil's metal than this none is spared for other rooms: an anvil takes five.
#define OVERSEER_SMITHY_BARS 6
/// After so many looks a blueprint whose wood or stone has run out is begun anew with another.
#define OVERSEER_SHORT_ROUNDS 4

/datum/fortress_state
	/// Plans the fortress for the dwarves the AI runs.
	var/datum/overseer/overseer = new

/datum/overseer
	/// FALSE when the leader wants to plan alone.
	var/enabled = TRUE
	/// The stairs down on the surface: x, y, z, and which way the corridors run from them (1 east, -1 west). Null until a place is found.
	var/x0
	var/y0
	var/z0
	var/way = 1
	/// Every room begun, in order.
	var/list/datum/overseer_room/rooms = list()
	/// The deepest level it has begun on, 0 for none.
	var/deepest = 0
	/// Rounds until it looks for a place again after finding none.
	var/tmp/look_again = 0
	var/tmp/looked = 0
	/// The id of the plan somebody asked for next (the coordinator, or a player through Ada), or null.
	var/asked_for
	/// TRUE when a player asked for it: then it is built whether the fortress needs it or not.
	var/asked_firmly = FALSE
	/// Hardness of the hardest pick on the site: it tells how deep the fortress can go.
	var/tmp/pick_hardness = 1
	/// The bar it keeps for a better pick, as a weak reference, or null.
	var/tmp/datum/weakref/kept_ingot
	/// Wood or stone = how many planks or bricks of it lie about.
	var/tmp/list/sheets_of = list()
	/// How many picks bite harder rock than a common one does.
	var/tmp/hard_picks = 0
	/// TRUE while there is a bar for another such pick.
	var/tmp/hard_bar = FALSE
	/// Weak references to the tongs and smithing hammers that lie about.
	var/tmp/list/smith_tools = list()
	/// TRUE while a bar is in somebody's tongs or on an anvil, or a forged part lies about.
	var/tmp/forging = FALSE
	/// TRUE while one of those is to be a harder pick than there is.
	var/tmp/better_pick_begun = FALSE
	/// Metal = how many bars of it lie about, without the kept one. What is built of several takes them all of one metal.
	var/tmp/list/bars_of = list()
	/// What the last look at the stocks found, by name.
	var/tmp/list/stocks = list()

/// One room of the overseer's, begun or done.
/datum/overseer_room
	/// Which of overseer_plans() it follows.
	var/plan
	/// Its level, and which of the level's rooms it is: 0 is the first north of the corridor, 1 the first south, 2 the second north.
	var/storey
	var/slot
	/// OVERSEER_DIGGING, OVERSEER_FURNISHING or OVERSEER_DONE.
	var/stage = OVERSEER_DIGGING
	/// Rounds it has been at this stage.
	var/rounds = 0
	/// The things of its plan somebody took away or that could never be built are not put back: their numbers.
	var/list/built = list()

/// Every half minute, from the fortress's own round.
/datum/fortress_state/proc/check_overseer()
	clear_claims()
	overseer?.tick()

/// TRUE when there is anybody to work for it.
/datum/overseer/proc/has_hands()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == CONSCIOUS && dwarf_ai_running(H) && !H.is_child())
			return TRUE
	return FALSE

/datum/overseer/proc/tick()
	if(!enabled || GLOB.adventure || !GLOB.storey_pieces_count || !has_hands())
		return
	var/datum/fortress_state/fort = GLOB.fortress
	if(fort.fallen)
		return
	if(isnull(x0))
		if(look_again > 0)
			look_again--
			return
		// Soon again at first: the wagon may still be on its way.
		look_again = min(++looked, 10)
		if(!find_site())
			return
	take_stock()
	fell_trees()
	var/digging = 0
	var/furnishing = 0
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.stage == OVERSEER_DONE)
			continue
		room.rounds++
		if(room.stage == OVERSEER_DIGGING)
			dig_room(room)
		if(room.stage == OVERSEER_FURNISHING)
			furnish_room(room)
		if(room.stage == OVERSEER_DIGGING)
			digging++
		else if(room.stage == OVERSEER_FURNISHING && room.rounds < OVERSEER_PATIENCE)
			furnishing++
		CHECK_TICK
	change_kinds()
	surface_works()
	build_traps()
	if(digging < OVERSEER_DIG_AT_ONCE && furnishing < OVERSEER_FURNISH_AT_ONCE && dwarf_tool_about(TOOL_PICKAXE))
		begin_next()
	keep_orders()
	assign_duties()
	improve()
	do_business()
	muster()
	consider()

/// Begins the room that is wanted most, or the one asked for. Returns it, or null.
/datum/overseer/proc/begin_next()
	var/id = asked_for
	var/firmly = asked_firmly
	asked_for = null
	asked_firmly = FALSE
	var/list/wanted = wanted_plans()
	if(!id || (!firmly && !(id in wanted)))
		id = wanted[1]
		for(var/other in wanted)
			if(wanted[other] > wanted[id])
				id = other
	return begin_room(id)

/// Begins a room of plan id in the first place free for it.
/datum/overseer/proc/begin_room(id)
	// The smith's work is put together at the workbench.
	var/datum/overseer_room/near
	if(id == "smithy")
		for(var/datum/overseer_room/other as anything in rooms)
			if(other.plan == "workshop")
				near = other
				break
	var/list/place = free_slot(near)
	if(!place || !overseer_plans()[id])
		return null
	var/datum/overseer_room/room = new
	room.plan = id
	room.storey = place[1]
	room.slot = place[2]
	rooms += room
	deepest = min(deepest, room.storey)
	tell_dwarves(span_notice("The dwarves begin [overseer_plans()[id]["name"]]."))
	dig_room(room)
	return room

/// Counts what lies about on the fortress's levels, for deciding what is wanted.
/datum/overseer/proc/take_stock()
	stocks = list("planks" = 0, "logs" = 0, "bricks" = 0, "rocks" = 0, "bars" = 0, "ore" = 0, "food" = 0, "drink" = 0, "cloth" = 0)
	wares = list()
	bars_of = list()
	sheets_of = list()
	smith_tools = list()
	hard_picks = 0
	forging = FALSE
	better_pick_begun = FALSE
	var/hardest = 0
	var/obj/item/ingot/best_bar
	var/checked = 0
	for(var/obj/item/I as anything in GLOB.world_items)
		if(!(++checked % 500))
			CHECK_TICK
		if(QDELETED(I))
			continue
		if(I.for_merchants)
			wares += WEAKREF(I)
		if(I.tool_behaviour == TOOL_PICKAXE)
			var/turf/site = get_turf(I)
			if(site?.z == z0)
				hardest = max(hardest, I.hardness)
				hard_picks += dwarf_ai_pick_bites(I.hardness, -2)
		var/atom/place = I.loc
		if(isturf(place) && place.z == z0 && (istype(I, /obj/item/tongs) || istype(I, /obj/item/smithing_hammer)))
			smith_tools += WEAKREF(I)
			continue
		// What the smith is at.
		if((istype(I, /obj/item/ingot) && (istype(place, /obj/item/tongs) || istype(place, /obj/structure/anvil))) || istype(I, /obj/item/partial))
			var/turf/site = get_turf(I)
			if(site?.z != z0)
				continue
			forging = TRUE
			var/obj/item/ingot/bar = I
			if(istype(I, /obj/item/partial/pickaxe) || (istype(bar) && (!bar.recipe || istype(bar.recipe, /datum/smithing_recipe/pickaxe))))
				var/datum/material/metal = get_material(I.materials)
				better_pick_begun ||= metal?.hardness > pick_hardness
			continue
		// The bar to keep may be on its way to the store.
		if(istype(I, /obj/item/ingot) && ismob(place) && place.z == z0 && (!best_bar || dwarf_ai_bar_hardness(I) > dwarf_ai_bar_hardness(best_bar)))
			best_bar = I
			continue
		if(!isturf(place) && !istype(place, /obj/structure/closet/crate))
			continue
		if(place.z != z0 || abs(place.x - x0) > DWARF_AI_PATH_RANGE || abs(place.y - y0) > DWARF_AI_PATH_RANGE)
			continue
		if(istype(I, /obj/item/stack))
			var/obj/item/stack/S = I
			if(istype(S, /obj/item/stack/sheet/planks))
				stocks["planks"] += S.amount
				if(S.materials)
					sheets_of[S.materials] += S.amount
			else if(istype(S, /obj/item/stack/sheet/stone))
				stocks["bricks"] += S.amount
				if(S.materials)
					sheets_of[S.materials] += S.amount
			else if(istype(S, /obj/item/stack/ore/stone))
				stocks["rocks"] += S.amount
			else if(istype(S, /obj/item/stack/ore/smeltable) && !istype(S, /obj/item/stack/ore/smeltable/sand))
				stocks["ore"] += S.amount
			else if(istype(S, /obj/item/stack/sheet/cloth))
				stocks["cloth"] += S.amount
		else if(istype(I, /obj/item/log/large))
			stocks["logs"] += 3
		else if(istype(I, /obj/item/log))
			stocks["logs"]++
		else if(istype(I, /obj/item/ingot))
			stocks["bars"]++
			bars_of[I.materials]++
			if(!best_bar || dwarf_ai_bar_hardness(I) > dwarf_ai_bar_hardness(best_bar))
				best_bar = I
		else if(istype(I, /obj/item/reagent_containers))
			if(dwarf_ai_is_drink_vessel(I))
				stocks["drink"]++
		else if((istype(I, /obj/item/food) || istype(I, /obj/item/growable)) && !istype(I, /obj/item/growable/seeds) && dwarf_ai_is_edible(I))
			stocks["food"]++
	pick_hardness = max(hardest, 1)
	kept_ingot = null
	hard_bar = best_bar && dwarf_ai_pick_bites(dwarf_ai_bar_hardness(best_bar), -2)
	if(best_bar && dwarf_ai_bar_hardness(best_bar) > pick_hardness && !dwarf_ai_pick_bites(pick_hardness, -OVERSEER_LEVELS))
		kept_ingot = WEAKREF(best_bar)
		if(!ismob(best_bar.loc))
			bars_of[best_bar.materials]--

/// How many picks for the harder rock it wants: one until there is some to dig, then more as the fortress grows.
/datum/overseer/proc/hard_picks_wanted()
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.storey < -1)
			return 1 + round(GLOB.fortress.population() / 8)
	return 1

/// The metal its anvil is begun with, else the one there is most of.
/datum/overseer/proc/smithy_metal()
	for(var/obj/structure/blueprint/anvil/anvil in GLOB.fortress_blueprints)
		if(anvil.req_materials[/obj/item/ingot] && room_at(anvil))
			return anvil.req_materials[/obj/item/ingot]
	var/most = 0
	for(var/metal in bars_of)
		if(bars_of[metal] > most)
			most = bars_of[metal]
			. = metal

/// The metals its half-filled blueprints wait for: metal = how many bars.
/datum/overseer/proc/metals_awaited()
	. = list()
	for(var/obj/structure/blueprint/bp as anything in GLOB.fortress_blueprints)
		var/metal = bp.req_materials[/obj/item/ingot]
		var/lacking = metal && room_at(bp) ? bp.get_req_amount(/obj/item/ingot) - bp.get_amount(/obj/item/ingot) : 0
		if(lacking > 0)
			.[metal] += lacking

/// TRUE when a bar, planks or bricks I may be the first in bp: there is enough of that metal, wood or stone for the whole of it, since it takes no other then.
/datum/overseer/proc/kind_suffices(obj/item/I, obj/structure/blueprint/bp, req)
	if(enabled && (istype(I, /obj/item/stack/sheet/planks) || istype(I, /obj/item/stack/sheet/stone)) && !(req in bp.req_materials))
		var/obj/item/stack/sheet/sheets = I
		return !I.materials || max(sheets.amount, sheets_of[I.materials]) >= bp.get_req_amount(req)
	if(!enabled || !istype(I, /obj/item/ingot) || bp.req_materials[/obj/item/ingot])
		return TRUE
	var/needed = bp.get_req_amount(/obj/item/ingot)
	return needed <= 1 || bars_of[I.materials] >= needed

/// A room's blueprint begun with a wood or stone that has run out gives it back, once there is enough of another for the whole of it.
/datum/overseer/proc/change_kinds()
	for(var/obj/structure/blueprint/bp as anything in GLOB.fortress_blueprints)
		if(!room_at(bp) && !istype(bp, /obj/structure/blueprint/trade_depot))
			continue
		var/short = FALSE
		for(var/obj/item/stack/sheet/begun in bp.contents)
			var/req = bp.get_req(begun)
			var/lacking = req ? bp.get_req_amount(req) - bp.get_amount(req) : 0
			if(lacking <= 0 || !begun.materials || sheets_of[begun.materials] >= lacking || !another_kind(begun, bp.get_req_amount(req)))
				continue
			short = TRUE
			// Somebody may be carrying the rest there.
			if(bp.rounds_short < OVERSEER_SHORT_ROUNDS)
				continue
			bp.req_materials -= req
			begun.forceMove(get_turf(bp))
			begun.set_storey(storey_of(bp))
		bp.rounds_short = short ? bp.rounds_short + 1 : 0

/// TRUE when there are count sheets like begun of one other wood or stone.
/datum/overseer/proc/another_kind(obj/item/stack/sheet/begun, count)
	var/wood = istype(begun, /obj/item/stack/sheet/planks)
	if(!wood && !istype(begun, /obj/item/stack/sheet/stone))
		return FALSE
	for(var/kind in sheets_of)
		if(kind != begun.materials && ispath(kind, /datum/material/wood) == wood && sheets_of[kind] >= count)
			return TRUE
	return FALSE

/obj/structure/blueprint
	/// How many times in a row the overseer found no more of the wood or stone it is begun with.
	var/tmp/rounds_short = 0

/// TRUE for the bar that is to become a better pick, unless somebody turned the overseer off. All the deeper levels hang on it.
/// Until the smithy stands, the bars go into it and the workshop before any other of its rooms, for which it is bp.
/datum/overseer/proc/keeps_ingot(obj/item/I, obj/structure/blueprint/bp)
	if(!enabled || !istype(I, /obj/item/ingot))
		return FALSE
	if(kept_ingot?.resolve() == I)
		return TRUE
	if(!bp || bars_of[I.materials] > OVERSEER_SMITHY_BARS || count_done("smithy") || I.materials != smithy_metal())
		return FALSE
	var/datum/overseer_room/room = room_at(bp)
	// Without goods to sell there is no more metal, and without a barrel nothing to drink in winter.
	if(room?.plan == "smithy") // its barrel waits for the anvil, which takes five
		return !istype(bp, /obj/structure/blueprint/anvil)
	return room && !(room.plan in list("workshop", "crafts")) && !(room.plan == "larder" && !length(water_barrels(list("larder"))))

/// TRUE for planks that are to go into the workshop, which stands before beds and benches take them all: without it nobody makes tools.
/datum/overseer/proc/keeps_planks(obj/item/I, obj/structure/blueprint/bp)
	if(!enabled || !istype(I, /obj/item/stack/sheet/planks) || stocks["planks"] > OVERSEER_WORKSHOP_PLANKS || count_done("workshop"))
		return FALSE
	var/datum/overseer_room/room = room_at(bp)
	if(!room || room.plan == "workshop")
		return FALSE
	for(var/datum/overseer_room/other as anything in rooms)
		if(other.plan == "workshop" && other.stage == OVERSEER_FURNISHING)
			return TRUE
	return FALSE

/// Marks trees near the stairs for felling while wood is short.
/datum/overseer/proc/fell_trees()
	var/datum/fortress_state/fort = GLOB.fortress
	var/short = OVERSEER_WOOD - stocks["planks"] - stocks["logs"] * 4
	for(var/key in fort.designations)
		if(fort.designations[key] == DESIGNATE_CHOP)
			short -= 12
	if(short <= 0)
		return
	var/turf/centre = locate(x0, y0, z0)
	var/list/trees = list()
	for(var/obj/structure/plant/tree/tree in range(OVERSEER_WOODS, centre)) // any storey: checked below
		if(!storey_of(tree) && !QDELETED(tree) && fort.may_plan_at(get_turf(tree), 0))
			trees[tree] = get_dist(centre, tree)
	sortTim(trees, GLOBAL_PROC_REF(cmp_numeric_asc), TRUE)
	for(var/obj/structure/plant/tree/tree as anything in trees)
		if(fort.designate(get_turf(tree), 0, DESIGNATE_CHOP))
			short -= 12
		if(short <= 0)
			return
	find_far_woods(OVERSEER_WOODS)

/// TRUE when a dwarf the AI runs has, or could fetch, a tool for behaviour.
/datum/overseer/proc/dwarf_tool_about(behaviour)
	for(var/obj/item/I as anything in GLOB.world_items)
		if(!QDELETED(I) && I.tool_behaviour == behaviour && I.z)
			return TRUE
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(dwarf_ai_running(H) && dwarf_ai_tool(H, behaviour))
			return TRUE
	return FALSE

/// How many rooms of plan id there are, begun ones too.
/datum/overseer/proc/count_rooms(id)
	. = 0
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.plan == id)
			.++

/// How many rooms are finished.
/datum/overseer/proc/rooms_done()
	. = 0
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.stage == OVERSEER_DONE)
			.++

/// TRUE when the overseer may mark out T on storey: no zone or burrow of the players is there.
/datum/fortress_state/proc/may_plan_at(turf/T, storey)
	return T && !stockpile_at(T, storey)

// ---- saving ------------------------------------------------------------------------------

/datum/fortress_state/proc/overseer_save_record(list/record)
	record["overseer"] = overseer.to_list()

/datum/fortress_state/proc/overseer_load_record(list/record)
	overseer.from_list(record["overseer"])

/datum/overseer/proc/to_list()
	var/list/saved = list()
	for(var/datum/overseer_room/room as anything in rooms)
		saved += list(list("plan" = room.plan, "storey" = room.storey, "slot" = room.slot, "stage" = room.stage, "built" = room.built.Copy()))
	return list("enabled" = enabled, "x" = x0, "y" = y0, "z" = z0, "way" = way, "rooms" = saved, "orders" = orders_to_list(), "squads" = own_squads.Copy())

/datum/overseer/proc/from_list(list/saved)
	rooms = list()
	deepest = 0
	x0 = null
	if(!islist(saved))
		return
	orders_from_list(saved["orders"])
	own_squads = list()
	for(var/id in saved["squads"])
		if(istext(id))
			own_squads |= id
	enabled = isnull(saved["enabled"]) || !!saved["enabled"]
	if(!isnum(saved["x"]) || !isnum(saved["y"]) || !isnum(saved["z"]) || !locate(saved["x"], saved["y"], saved["z"]))
		return
	x0 = saved["x"]
	y0 = saved["y"]
	z0 = saved["z"]
	way = saved["way"] == -1 ? -1 : 1
	var/list/plans = overseer_plans()
	for(var/list/entry in saved["rooms"])
		if(!plans[entry["plan"]] || !isnum(entry["storey"]) || !isnum(entry["slot"]) || !STOREY_VALID(entry["storey"]) || !STOREY_IS_ROCK(entry["storey"]))
			continue
		var/datum/overseer_room/room = new
		room.plan = entry["plan"]
		room.storey = entry["storey"]
		room.slot = clamp(round(entry["slot"]), 0, OVERSEER_SLOTS - 1)
		room.stage = clamp(round(text2num("[entry["stage"]]")), OVERSEER_DIGGING, OVERSEER_DONE)
		for(var/number in entry["built"])
			if(isnum(number))
				room.built |= number
		rooms += room
		deepest = min(deepest, room.storey)

#undef OVERSEER_DIG_AT_ONCE
#undef OVERSEER_FURNISH_AT_ONCE
#undef OVERSEER_PATIENCE
#undef OVERSEER_WOOD
#undef OVERSEER_WOODS
#undef OVERSEER_SMITHY_BARS
#undef OVERSEER_SHORT_ROUNDS
