// The places an adventure visits (Adventure Mode), built once when the party first
// comes and saved with the place after that. The land is the world tile's own (the
// same generator and seed as a fortress founded there); the buildings go on level
// ground near the middle of the map.
//
// By what stands on the tile:
// - town, hamlet, hillocks, mountain hall, forest retreat: a hall, a tavern and houses
//   along the roads from a square with a well, and the people who live there
//   (adventure_town_plan.dm, adventure_town.dm, adventure_people.dm).
// - dark fortress (goblins), cave (kobolds), tower (the undead), lair (a megabeast):
//   the foes at home and what they have hoarded.
// - ruin: what is left of a settlement, and what moved in after.
// - wilds: a camp beside the road (adventure_camp.dm), or an ambush on it (adventure_road.dm).
// - fortress: a copy of a player's fortress as it was last saved. Nothing is built.

/// Half the width of the ground levelled for a settlement.
#define ADVENTURE_GROUND 19
/// How near somebody comes to those in ambush before they jump out.
#define AMBUSH_SIGHT 3

/// Finds the middle of the map's ground, builds what is not built, and brings in the
/// people and foes who are left.
/datum/adventure_state/proc/arrive()
	var/datum/fortress_state/fort = GLOB.fortress
	centre = find_centre()
	if(place["kind"] == "fortress")
		centre = fortress_heart() || centre
		arrival = fortress_approach(centre)
		keep_house()
		fort.check_dwarf_ai() // everybody is up and at work when the party comes
		return
	if(!islist(fort.adventure_place))
		fort.adventure_place = list("foes" = list(), "residents" = list())
	var/list/state = fort.adventure_place
	// What was built changes how level the land looks, so the middle is kept.
	if(islist(state["centre"]))
		centre = locate(state["centre"][1], state["centre"][2], GLOB.surface_z)
	else if(!state["built"])
		state["centre"] = list(centre.x, centre.y)
	arrival = at(0, place["kind"] == "wilds" ? -6 : -ADVENTURE_GROUND - 3)
	var/fresh = !state["built"]
	if(fresh)
		state["built"] = TRUE
		if(place["kind"] != "settlement")
			// The map has two cats for the dwarves who settle on it, and nobody settles here.
			for(var/mob/living/simple_animal/pet/cat/cat in GLOB.mob_list)
				qdel(cat)
		var/reach = build()
		note_arrival()
		if(!plan_spot("arrival"))
			// Dry ground from where the party comes in to the place itself.
			clear_ground(arrival, 2)
			for(var/dy in arrival.y - centre.y to -reach - 1)
				for(var/dx in -2 to 2)
					clear_tile(at(dx, dy))
		state["residents"] = make_residents()
	note_arrival()
	close_roof()
	if(place["kind"] == "settlement" && islist(state["plan"]))
		town = new(src, state["plan"])
		if(fresh)
			town.settle(state["residents"])
			town.stock_stalls(state["residents"])
		else
			town.price_goods()
			town.fill_up()
	else if(plan_spot("campfire"))
		camp_day = new(src)
	for(var/list/resident in state["residents"])
		if(!resident["dead"])
			spawn_resident(resident)
	for(var/list/resident in place["residents"])
		add_resident(resident)
	spawn_foes()
	settle_quests()

/// The place's own spot called name, as its plan has it: list(x, y, direction), or null.
/datum/adventure_state/proc/plan_spot(name)
	var/list/found = GLOB.fortress.adventure_place["plan"]?["spots"]?[name]
	return length(found) ? found[1] : null

/// The plan says where the road comes in.
/datum/adventure_state/proc/note_arrival()
	var/list/spot = plan_spot("arrival")
	if(spot)
		arrival = locate(clamp(centre.x + spot[1], 4, world.maxx - 3), clamp(centre.y + spot[2], 4, world.maxy - 3), centre.z)

/// The busiest spot of a visited fortress: the thing its dwarves built or brought with the
/// most others, and the most dwarves, round it. Null when nothing of theirs is left.
/datum/adventure_state/proc/fortress_heart()
	var/list/made = list()
	for(var/obj/structure/S in world)
		if(S.z == GLOB.surface_z && S.materials && isturf(S.loc) && !istype(S, /obj/structure/storey) && !istype(S, /obj/structure/plant))
			made += S
	var/list/theirs = made.Copy()
	for(var/mob/living/carbon/human/dwarf as anything in GLOB.dwarf_list)
		if(dwarf.stat != DEAD && dwarf.z == GLOB.surface_z)
			theirs += dwarf
	var/most = 0
	for(var/i in 1 to min(length(made), 60))
		var/obj/structure/S = length(made) > 60 ? pick(made) : made[i]
		var/near = 0
		for(var/atom/movable/other as anything in theirs)
			if(get_dist(S, other) <= 10)
				near++
		CHECK_TICK
		if(near > most)
			most = near
			. = get_turf(S)

/// Open ground at the edge of sight from heart, where visitors come in.
/datum/adventure_state/proc/fortress_approach(turf/heart)
	var/list/spots = list()
	for(var/turf/T in orange(16, heart))
		if(get_dist(T, heart) >= 12 && isopenturf(T) && !istype(T, /turf/open/water) && !islava(T) && !isopenspace(T) && !T.is_blocked_turf(storey = 0))
			spots += T
	if(length(spots))
		return pick(spots)
	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	return get_turf(landmark) || heart

/// Level, dry ground near the embark site to build on.
/datum/adventure_state/proc/find_centre()
	var/z = GLOB.surface_z
	var/mid_x = round(world.maxx / 2)
	var/mid_y = round(world.maxy / 2)
	var/turf/best
	var/least = INFINITY
	var/margin = ADVENTURE_GROUND + 14
	for(var/dy in list(0, -14, 14, -28, 28))
		for(var/dx in list(0, -14, 14, -28, 28))
			var/x = clamp(mid_x + dx, min(margin, mid_x), max(world.maxx - margin, mid_x))
			var/y = clamp(mid_y + dy, min(margin, mid_y), max(world.maxy - margin, mid_y))
			var/cost = (abs(dx) + abs(dy)) / 14
			for(var/sy in -ADVENTURE_GROUND to ADVENTURE_GROUND step 3)
				for(var/sx in -ADVENTURE_GROUND to ADVENTURE_GROUND step 3)
					var/turf/T = locate(x + sx, y + sy, z)
					if(!T || isclosedturf(T))
						cost += 3
					else if(istype(T, /turf/open/water) || istype(T, /turf/open/lava) || isopenspace(T))
						cost += 1
			if(cost < least)
				least = cost
				best = locate(x, y, z)
	return best

/// How far the land goes from the middle of the place at least.
/datum/adventure_state/proc/room_round()
	return min(centre.x, centre.y, world.maxx - centre.x, world.maxy - centre.y)

// ---- building ------------------------------------------------------------------

/// Makes level ground of range r round middle, with nothing on it.
/datum/adventure_state/proc/clear_ground(turf/middle, r)
	for(var/turf/T in range(r, middle))
		clear_tile(T)

/datum/adventure_state/proc/clear_tile(turf/T)
	RETURN_TYPE(/turf)
	if(istype(T, /turf/closed/indestructible))
		return T
	for(var/obj/O in T)
		if(istype(O, /obj/structure/storey))
			// Caves below stay; a hill's own storeys go with the hill.
			var/obj/structure/storey/piece = O
			if(piece.storey > 0)
				qdel(piece)
		else if(istype(O, /obj/structure) || istype(O, /obj/item))
			qdel(O)
	if(isclosedturf(T) || istype(T, /turf/open/water) || istype(T, /turf/open/lava) || isopenspace(T))
		T = T.ChangeTurf(/turf/open/floor/dirt/grass)
	return T

/// The tile dx, dy from the middle of the place.
/datum/adventure_state/proc/at(dx, dy)
	RETURN_TYPE(/turf)
	return locate(centre.x + dx, centre.y + dy, centre.z)

/// How this place builds: list(wall, floor, door materials, table, chair).
/datum/adventure_state/proc/style()
	if(place["race"] in list("dwarf", "goblin", "necromancer"))
		return list(/turf/closed/wall/stone, /turf/open/floor/tiles, list(PART_STONE = /datum/material/stone, PART_INGOT = /datum/material/iron), /obj/structure/table/stone, /obj/structure/chair/stone)
	return list(/turf/closed/wall/wooden, /turf/open/floor/wooden, list(PART_PLANKS = /datum/material/wood/pine/treated, PART_INGOT = /datum/material/iron), /obj/structure/table/wood, /obj/structure/chair/wood)

/// A walled room with its lower left corner at x, y and a door in the middle of the
/// side door_dir. decay is the share of walls and floor time has taken.
/datum/adventure_state/proc/build_room(x, y, w, h, door_dir, decay = 0)
	var/list/look = style()
	var/door_x = x + round((w - 1) / 2)
	var/door_y = y + round((h - 1) / 2)
	switch(door_dir)
		if(NORTH)
			door_y = y + h - 1
		if(SOUTH)
			door_y = y
		if(EAST)
			door_x = x + w - 1
		if(WEST)
			door_x = x
	for(var/dy in y to y + h - 1)
		for(var/dx in x to x + w - 1)
			var/turf/T = clear_tile(at(dx, dy))
			var/is_wall = dx == x || dy == y || dx == x + w - 1 || dy == y + h - 1
			var/is_door = dx == door_x && dy == door_y
			if(prob(decay))
				if(is_wall && prob(50))
					var/obj/structure/debris/brick/rubble = new(T)
					rubble.apply_material(/datum/material/stone)
				continue
			// The floor runs under the walls, so a broken wall leaves floor, and dug up floor leaves dirt.
			T = T.ChangeTurf(look[2], /turf/open/floor/dirt)
			if(is_wall && !is_door)
				T.PlaceOnTop(look[1])
				continue
			if(is_door && !decay)
				var/obj/structure/mineral_door/material/door = new(T)
				door.apply_material(look[3])

/// A thing at dx, dy.
/datum/adventure_state/proc/put(path, dx, dy, direction)
	var/turf/T = at(dx, dy)
	var/atom/movable/A = new path(T)
	if(direction)
		A.setDir(direction)
	return A

/// A table with a chair either side, and food on it.
/datum/adventure_state/proc/put_table(dx, dy)
	var/list/look = style()
	put(look[4], dx, dy)
	put(look[5], dx - 1, dy, EAST)
	put(look[5], dx + 1, dy, WEST)
	for(var/n in 1 to 2)
		put(pick(/obj/item/food/sausage, /obj/item/growable/carrot, /obj/item/growable/turnip), dx, dy)

/datum/adventure_state/proc/put_light(dx, dy)
	return put(/obj/item/flashlight/fueled/torch/lit, dx, dy)

/// A crate of loot worth about worth coins, better the more there is.
/datum/adventure_state/proc/put_treasure(dx, dy, worth)
	if(place["emptied"]) // the party that cleared it took it
		return
	var/obj/structure/closet/crate/wooden/crate = put(/obj/structure/closet/crate/wooden, dx, dy)
	crate.name = "old chest"
	crate.desc = "Somebody put this here and never came back for it."
	var/list/goods = adventure_goods()
	var/list/kinds = list()
	for(var/id in goods)
		if(goods[id][2] != "Food and drink")
			kinds += id
	for(var/n in 1 to 12)
		if(worth <= 0)
			break
		var/id = pick(kinds)
		var/price = adventure_good_price(id)
		if(price > worth && n > 3)
			continue
		adventure_make_good(id, crate)
		worth -= price
	return crate

/// Builds the place. Returns how far from the middle its ground was levelled.
/datum/adventure_state/proc/build()
	switch(place["kind"])
		if("settlement")
			. = build_settlement()
		if("dark fortress")
			. = build_dark_fortress()
		if("cave")
			. = build_cave()
		if("tower")
			. = build_tower()
		if("lair")
			. = build_lair()
		if("ruin")
			. = build_ruin()
		else
			. = place["ambush"] ? build_road() : build_camp()

/datum/adventure_state/proc/build_dark_fortress()
	. = 16
	clear_ground(centre, .)
	build_room(-14, -14, 29, 29, SOUTH)
	// The gate stands open; the yard is bare ground.
	var/turf/gate = at(0, -14)
	for(var/obj/structure/mineral_door/door in gate)
		qdel(door)
	for(var/dy in -13 to 13)
		for(var/dx in -13 to 13)
			var/turf/T = at(dx, dy)
			T.ChangeTurf(/turf/open/floor/dirt)
	build_room(-5, 4, 11, 8, SOUTH)
	put(/obj/structure/chair/stone/throne, 0, 10, SOUTH)
	put_treasure(-4, 10, 220)
	put_treasure(4, 10, 160)
	build_room(-12, -6, 7, 7, EAST)
	build_room(6, -6, 7, 7, WEST)
	for(var/spot in list(list(-2, -12), list(2, -12), list(-4, 5), list(4, 5), list(-11, -5), list(11, -5)))
		put_light(spot[1], spot[2])

/datum/adventure_state/proc/build_tower()
	. = 12
	clear_ground(centre, .)
	build_room(-8, -8, 17, 17, SOUTH)
	build_room(-4, 0, 9, 7, SOUTH)
	put(/obj/structure/table/stone, 0, 4)
	put_treasure(-3, 5, 260)
	put_treasure(3, 5, 180)
	for(var/spot in list(list(-7, -7), list(7, -7), list(-7, 7), list(7, 7), list(0, 5)))
		put_light(spot[1], spot[2])

// ---- foes ----------------------------------------------------------------------

/mob/living
	/// A foe of the place an adventure visits. Counted there, not saved as an animal.
	var/adventure_foe

/// The foes a place starts with: kind = number.
/datum/adventure_state/proc/starting_foes()
	if(place["emptied"])
		return list()
	switch(place["kind"])
		if("dark fortress")
			return list("goblin" = 7, "goblin leader" = 1, "troll" = 1)
		if("cave")
			return list("kobold" = 7)
		if("tower")
			return list("skeleton" = 5, "zombie" = 4)
		if("lair")
			return place["slain"] ? list() : list("beast" = 1)
		if("ruin")
			var/dwellers = ruin_dwellers()
			return dwellers ? list("[dwellers]" = dwellers == "kobold" ? 4 : 3) : list()
		if("wilds")
			return place["ambush"] == "goblin" ? list("goblin" = 3) : (place["ambush"] == "undead" ? list("zombie" = 3) : list())
	return list()

/// Brings in the foes that are left.
/datum/adventure_state/proc/spawn_foes()
	var/list/state = GLOB.fortress.adventure_place
	if(!state["met"])
		state["met"] = TRUE
		state["foes"] = starting_foes()
	var/list/left = state["foes"]
	var/list/spots = foe_spots()
	for(var/kind in left)
		var/list/own = state["plan"]?["spots"]?["foe [kind]"]
		for(var/n in 1 to left[kind])
			if(n > length(own))
				var/turf/T = pick(spots)
				give_post(spawn_foe(kind, T), open_side(T))
				continue
			give_post(spawn_foe(kind, at(own[n][1], own[n][2])), own[n][3])
	if(left["kobold"] && state["plan"]?["spots"]?["den fire"])
		den = new(src, state["plan"])
		for(var/mob/living/simple_animal/hostile/retaliate/kobold/lair/kobold in foes)
			den.move_in(kobold)
	for(var/list/record in state["fallen"])
		lay_fallen(record)
	// Goblins of one band answer each other's calls.
	for(var/mob/living/foe as anything in foes)
		var/datum/ai_controller/goblin/controller = foe.ai_controller
		if(istype(controller))
			for(var/mob/living/other as anything in foes - foe)
				controller.add_teammate(other)

/// A way to look from T with open ground ahead.
/datum/adventure_state/proc/open_side(turf/T)
	var/list/sides = list()
	for(var/direction in GLOB.cardinals)
		if(!isclosedturf(get_step(T, direction)))
			sides += direction
	return safepick(sides) || SOUTH

/// foe waits where it is and looks that way until somebody comes (adventure_foes.dm).
/datum/adventure_state/proc/give_post(mob/living/foe, direction)
	foe.setDir(direction)
	var/mob/living/simple_animal/hostile/undead/dead = foe
	if(istype(dead))
		dead.stand_at(dead.loc, direction)
		if(place["ambush"])
			dead.lurk(TRUE)
			dead.post_sight = AMBUSH_SIGHT
	else if(istype(foe.ai_controller, /datum/ai_controller/goblin))
		QDEL_NULL(foe.ai_controller)
		var/datum/ai_controller/goblin/home/controller = new(foe)
		foe.ai_controller = controller
		controller.stand_at(foe.loc, direction, place["ambush"] ? AMBUSH_SIGHT : 0)
	else if(istype(foe, /mob/living/simple_animal/hostile/troll))
		var/mob/living/simple_animal/hostile/troll/troll = foe
		troll.wander = FALSE

/// Open ground inside the place, away from where the party comes in.
/datum/adventure_state/proc/foe_spots()
	. = list()
	var/reach = place["kind"] == "wilds" ? 12 : 9
	for(var/turf/T in range(reach, centre))
		if(!isopenturf(T) || istype(T, /turf/open/water) || T.is_blocked_turf(storey = 0) || get_dist(T, arrival) < 9)
			continue
		. += T
	if(!length(.))
		. += centre

/datum/adventure_state/proc/spawn_foe(kind, turf/T)
	var/mob/living/foe
	switch(kind)
		if("goblin", "goblin leader")
			var/mob/living/carbon/human/species/goblin/goblin = new(T)
			goblin.equipOutfit(kind == "goblin" ? /datum/outfit/goblin_raid_warrior : /datum/outfit/goblin_raid_leader/middle)
			goblin.a_intent = INTENT_HARM
			goblin.ai_controller = new /datum/ai_controller/goblin(goblin)
			// At home already: it guards the place instead of marching to a fortress.
			goblin.ai_controller.blackboard[BB_GOBLIN_DESTINATION_REACHED] = TRUE
			foe = goblin
		if("kobold")
			foe = new /mob/living/simple_animal/hostile/retaliate/kobold/lair(T)
		if("skeleton")
			foe = new /mob/living/simple_animal/hostile/undead(T)
		if("zombie")
			foe = new /mob/living/simple_animal/hostile/undead/zombie(T)
		if("troll")
			foe = new /mob/living/simple_animal/hostile/troll(T)
			foe.faction = list("goblin")
		if("beast")
			var/path = megabeast_path(place["beast_kind"])
			var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast = new path(T)
			beast.set_beast(place["beast"])
			if(plan_spot("foe beast"))
				beast.settle_in(T)
			foe = beast
	if(!foe)
		return null
	foe.adventure_foe = kind
	foes += foe
	return foe

/// A megabeast is made for a whole fortress to wear down. At home in its lair it meets
/// the party with strength to match: more for every player and companion.
/datum/adventure_state/proc/size_beast()
	var/fighters = max(length(party) + length(companions), 1)
	for(var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast in foes)
		beast.maxHealth = min(initial(beast.maxHealth), 100 + fighters * 100)
		beast.health = beast.maxHealth
		var/share = min(0.25 + fighters * 0.08, 1)
		beast.melee_damage_lower = round(initial(beast.melee_damage_lower) * share)
		beast.melee_damage_upper = round(initial(beast.melee_damage_upper) * share)

/// Writes how many foes are left into the place, for its save, and where the others lie.
/datum/adventure_state/proc/note_foes()
	var/list/left = list()
	for(var/mob/living/foe as anything in foes.Copy())
		if(QDELETED(foe) || foe.stat == DEAD)
			foes -= foe
			if(!QDELETED(foe))
				fallen += foe
			continue
		left[foe.adventure_foe]++
	var/list/state = GLOB.fortress.adventure_place
	if(islist(state))
		state["foes"] = left
		var/list/lying = list()
		for(var/mob/living/body as anything in fallen)
			if(QDELETED(body) || body.stat != DEAD || !isturf(body.loc) || body.z != centre.z)
				continue
			var/mob/living/simple_animal/animal = body
			lying += list(list(body.adventure_foe, body.x - centre.x, body.y - centre.y, istype(animal) ? animal.icon_dead : worn_by(body)))
		state["fallen"] = lying
	return left

/// A foe that was killed here before still lies where it fell.
/datum/adventure_state/proc/lay_fallen(list/record)
	var/mob/living/body = spawn_foe(record[1], at(record[2], record[3]))
	if(!body)
		return
	foes -= body
	fallen += body
	var/mob/living/simple_animal/animal = body
	if(istype(animal))
		animal.icon_dead = record[4]
	else
		wear_again(body, record[4])
	body.death()

/// What a dead goblin still wears, as saved things by slot.
/datum/adventure_state/proc/worn_by(mob/living/carbon/human/body)
	. = list()
	if(!istype(body))
		return
	for(var/slot in fortress_dress_order())
		var/obj/item/thing = body.get_item_by_slot(slot)
		if(thing && SSworld_save.saveable(thing))
			. += list(list(slot, SSworld_save.save_atom(thing)))

/// Dresses body in what it wore when the party left, and nothing else.
/datum/adventure_state/proc/wear_again(mob/living/carbon/human/body, list/worn)
	if(!istype(body))
		return
	for(var/obj/item/thing in body.get_equipped_items(TRUE) + body.held_items)
		qdel(thing)
	for(var/list/entry in worn)
		var/obj/item/thing = SSworld_save.load_atom(entry[2], body.loc)
		if(istype(thing))
			body.equip_to_slot_if_possible(thing, entry[1], disable_warning = TRUE, bypass_equip_delay_self = TRUE, initial = TRUE)

/// TRUE when the place had foes and none are left.
/datum/adventure_state/proc/is_cleared()
	return !!GLOB.fortress.adventure_place?["cleared"]

/datum/adventure_state/proc/check_cleared()
	var/list/state = GLOB.fortress.adventure_place
	if(!islist(state) || state["cleared"] || !length(state["foes"]))
		return FALSE
	if(length(note_foes()))
		return FALSE
	state["cleared"] = TRUE
	if(!(place["kind"] in list("wilds", "lair")))
		story("The party cleared [place["name"]] of its foes.", TRUE)
	for(var/list/quest in quests)
		if(quest["kind"] == "clear" && quest_here(quest))
			finish_quest(quest)
	return TRUE

#undef ADVENTURE_GROUND
#undef AMBUSH_SIGHT
