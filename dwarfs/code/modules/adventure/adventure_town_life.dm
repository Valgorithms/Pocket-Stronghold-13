// The day in a settlement (Adventure Mode): what time it is, what light falls on it, where
// everybody belongs, and who stands round the well when there is news.
//
// A day takes TOWN_DAY minutes of play: work until the evening, the tavern in the evening,
// home at night. The light on the surface follows it. The hour is kept with the place, so a
// town that was asleep when the world was saved is asleep when it comes back; a party that
// comes on a later visit arrives in the morning.
//
// Whoever speaks at the well, a player or one of the town's own, is heard: people nearby
// leave their work, come and stand round them, and go back once it is quiet again.
//
// What each of them does is in adventure_town_work.dm.

/// Minutes in a day, when the evening begins, and when the night does.
#define TOWN_DAY 20
#define TOWN_DUSK 11
#define TOWN_BEDTIME 16
/// Seconds between two looks at the clock.
#define TOWN_BEAT 5
/// How near the well somebody stands to be heard, and from how far people come.
#define TOWN_WELL_RANGE 4
#define TOWN_HEARING 16
/// How long people wait for the next word.
#define TOWN_PATIENCE (12 SECONDS)
/// Nobody needs to see work done with no player this near.
#define TOWN_WATCH_RANGE 24

/datum/adventure_state
	/// The day of the settlement the party is in, or null anywhere else.
	var/datum/town_life/town

/datum/town_life
	var/datum/adventure_state/state
	/// The plan's spots: name = list(list(x, y, direction)), counted from the well.
	var/list/spots
	/// Minutes since the day began.
	var/minute = 1
	/// Days since the party came.
	var/day = 0
	var/part = TOWN_WORK
	var/next_beat = 0
	var/list/area/sky = list()
	var/light_now
	/// Whoever speaks at the well, where they stood, and when people lose interest.
	var/datum/weakref/speaker
	var/turf/heard_at
	var/heard_until = 0
	/// Where each listener stands: turf = body.
	var/list/ring = list()
	/// Nobody talks over anybody.
	var/next_line = 0
	/// The day the leader last told the news.
	var/news_day = -1
	/// Work goes on with nobody near to see it, for tests.
	var/always_watched = FALSE

/datum/town_life/New(datum/adventure_state/_state, list/plan)
	state = _state
	spots = plan["spots"]
	for(var/area/A in GLOB.sortedAreas)
		if(A.type == /area/surface || A.type == /area/fortress/surface)
			sky += A
	var/list/kept = GLOB.fortress.adventure_place["clock"]
	if(islist(kept) && kept["visit"] == state.visit)
		minute = kept["minute"]
	set_part()
	shine()
	START_PROCESSING(SSprocessing, src)

/datum/town_life/Destroy()
	STOP_PROCESSING(SSprocessing, src)
	state = null
	speaker = null
	heard_at = null
	ring = null
	return ..()

/datum/town_life/process(delta_time)
	if(world.time < next_beat)
		return
	next_beat = world.time + TOWN_BEAT SECONDS
	if(!GLOB.fortress.anyone_playing())
		return
	minute += TOWN_BEAT / 60
	if(minute >= TOWN_DAY)
		minute -= TOWN_DAY
		day++
	set_part()
	shine()

/// Works out what part of the day it is, and keeps the hour with the place.
/datum/town_life/proc/set_part()
	var/before = part
	part = minute >= TOWN_BEDTIME ? TOWN_NIGHT : (minute >= TOWN_DUSK ? TOWN_EVENING : TOWN_WORK)
	GLOB.fortress.adventure_place["clock"] = list("visit" = state.visit, "minute" = minute)
	if(before == TOWN_NIGHT && part == TOWN_WORK)
		INVOKE_ASYNC(src, PROC_REF(morning))

/// Moves the clock to minute, for tests and for whoever needs an evening now.
/datum/town_life/proc/set_minute(new_minute)
	minute = new_minute
	set_part()
	shine()

/// The light at this hour: list(colour, strength), between the hours named here.
/datum/town_life/proc/light_at(when)
	var/static/list/hours = list(
		list(0, "#c9b6d6", 170), list(1, "#ffffff", 255), list(TOWN_DUSK - 1, "#ffffff", 255), list(TOWN_DUSK + 1, "#f0b27a", 200),
		list(TOWN_DUSK + 3, "#9c86b8", 140), list(TOWN_BEDTIME, "#5d74b0", 90), list(TOWN_DAY - 1, "#5d74b0", 90), list(TOWN_DAY, "#c9b6d6", 170))
	for(var/i in 2 to length(hours))
		var/list/later = hours[i]
		if(when > later[1])
			continue
		var/list/sooner = hours[i - 1]
		var/share = (when - sooner[1]) / (later[1] - sooner[1])
		return list(BlendRGB(sooner[2], later[2], share), round(sooner[3] + (later[3] - sooner[3]) * share))
	return list("#ffffff", 255)

/datum/town_life/proc/shine()
	var/list/light = light_at(minute)
	if(light_now == light[1] + "[light[2]]")
		return
	light_now = light[1] + "[light[2]]"
	for(var/area/A as anything in sky)
		A.set_base_lighting(light[1], light[2])

// ---- where things are ---------------------------------------------------------------

/// The spot called name, the nth of them, or null.
/datum/town_life/proc/spot(name, n = 1)
	var/list/found = spots[name]
	return length(found) >= n ? found[n] : null

/datum/town_life/proc/count(name)
	return length(spots[name])

/// One of the spots called name that nobody but H stands or sits on, or null.
/datum/town_life/proc/any(name, mob/living/H)
	var/list/free = list()
	for(var/list/spot as anything in spots[name])
		var/turf/T = turf_at(spot)
		var/mob/living/body = storey_locate_at(/mob/living, T)
		if(T && (!body || body == H))
			free += list(spot)
	return length(free) ? pick(free) : null

/// The tile somebody stands on at spot.
/datum/town_life/proc/turf_at(list/spot)
	return spot && state.at(spot[1], spot[2])

/// The tile somebody at spot has in front of them.
/datum/town_life/proc/front_of(list/spot)
	return spot && get_step(turf_at(spot), spot[3])

/// The spot for standing at T.
/datum/town_life/proc/spot_on(turf/T, direction = SOUTH)
	return list(T.x - state.centre.x, T.y - state.centre.y, direction)

/// A free tile beside thing to work on it from, as a spot that faces it.
/datum/town_life/proc/spot_beside(atom/thing, mob/living/L)
	var/turf/there = get_turf(thing)
	var/least = INFINITY
	for(var/direction in GLOB.cardinals)
		var/turf/T = get_step(there, direction)
		if(!isopenturf(T) || T.is_blocked_turf(TRUE, L, storey = 0) || storey_locate_at(/obj/structure/fence, T) || storey_locate_at(/obj/structure/gate, T))
			continue
		var/away = get_dist(T, L)
		if(away < least)
			least = away
			. = spot_on(T, turn(direction, 180))

/// Tables and piles: everything loose on the tiles called name.
/datum/town_life/proc/goods_on(name)
	. = list()
	for(var/list/spot as anything in spots[name])
		for(var/obj/item/I in turf_at(spot))
			if(!I.adventure_owner)
				. += I

/// TRUE when a player is near enough to H to see what H does.
/datum/town_life/proc/watched(mob/living/H)
	for(var/mob/M as anything in GLOB.player_list)
		if(M.z == H.z && get_dist(M, H) <= TOWN_WATCH_RANGE)
			return TRUE
	return FALSE

// ---- who belongs where --------------------------------------------------------------

/// Gives each of residents a bed, and a seat for the evening. Kept with them, so they go
/// home to the same house after a save.
/datum/town_life/proc/settle(list/residents)
	var/homes = 0
	var/guests = 0
	var/guards = 0
	var/seats = 0
	var/stalls = 0
	for(var/list/resident as anything in residents)
		switch(resident["role"])
			if("leader")
				resident["bed"] = spot("mayor bed")
				resident["table"] = spot("home seat")
				resident["seat"] = spot("head")
			if("guard")
				guards++
				resident["bed"] = spot("guard bed", guards)
				resident["watch"] = guards
				resident["seat"] = spot("guard seat", guards)
			if("innkeeper", "performer", "wanderer")
				guests++
				resident["bed"] = spot("guest bed", guests)
			else
				homes++
				resident["bed"] = spot("house bed", homes)
				resident["table"] = spot("home seat", homes + 2)
		if(resident["role"] in list("trader", "grocer", "outfitter"))
			stalls++
			resident["stall"] = stalls
		if(!resident["seat"] && resident["role"] != "innkeeper" && resident["role"] != "performer")
			// The wanderer takes the seat at the first table; the others fill up the room.
			if(resident["role"] == "wanderer")
				var/list/table_seat = spot("tavern seat", 4 + guests % 2)
				resident["seat"] = table_seat || spot("tavern seat")
				continue
			seats++
			if(seats == 4)
				seats += 2 // the wanderers' table
			resident["seat"] = spot("tavern seat", seats) || spot("hall seat", seats - count("tavern seat"))

	// More people than the houses hold: they have a room at the tavern.
	for(var/list/resident as anything in residents)
		if(!resident["bed"])
			guests++
			resident["bed"] = spot("guest bed", guests)

/// A bed and a seat for somebody who came to live here later: whichever is free.
/datum/town_life/proc/take_in(list/resident)
	var/list/taken = list()
	for(var/list/other as anything in GLOB.fortress.adventure_place["residents"])
		if(other == resident || other["dead"])
			continue
		for(var/name in list("bed", "seat"))
			var/list/spot = other[name]
			if(spot)
				taken["[spot[1]],[spot[2]]"] = TRUE
	var/list/wanted = list("bed" = list("house bed", "guest bed", "guard bed"), "seat" = list("tavern bench", "tavern seat", "hall seat"))
	for(var/name in wanted)
		if(resident[name])
			continue
		for(var/kind in wanted[name])
			for(var/list/spot as anything in spots[kind])
				if(!resident[name] && !taken["[spot[1]],[spot[2]]"])
					resident[name] = spot

/// Where somebody is when the party comes in: at work in the morning.
/datum/town_life/proc/start_spot(list/resident)
	switch(part)
		if(TOWN_NIGHT)
			return resident["bed"] || resident["seat"]
		if(TOWN_EVENING)
			return resident["seat"] || resident["bed"]
	switch(resident["role"])
		if("leader")
			return spot("head")
		if("trader", "grocer", "outfitter")
			return spot("stall", resident["stall"])
		if("smith")
			return spot("anvil")
		if("baker")
			return spot("dough")
		if("innkeeper")
			return spot("bar")
		if("performer")
			return any("bench") || spot("stage")
		if("gardener")
			return spot("garden")
		if("woodcutter")
			return spot("chopping")
		if("herder")
			return spot("pen")
		if("carrier")
			return spot("well")
		if("guard")
			return resident["watch"] % 2 ? spot("gate") : spot("hall door")
		if("wanderer")
			return resident["seat"]
	return resident["table"] || resident["bed"]

// ---- news at the well ---------------------------------------------------------------

/// H says something. At the well, by day or in the evening, people come to hear it.
/datum/town_life/proc/hear(mob/living/carbon/human/H)
	var/turf/well = state.centre
	if(part == TOWN_NIGHT || H.z != well.z || get_dist(H, well) > TOWN_WELL_RANGE || storey_of(H))
		return FALSE
	var/mob/living/carbon/human/now = speaker?.resolve()
	if(world.time < heard_until && now && now != H && get_dist(now, well) <= TOWN_WELL_RANGE)
		return FALSE // one at a time
	if(now != H || world.time >= heard_until)
		speaker = WEAKREF(H)
		heard_at = get_turf(H)
		ring = list()
	heard_until = world.time + TOWN_PATIENCE
	return TRUE

/// TRUE when H should come and listen. Somebody keeps the gate whatever happens.
/datum/town_life/proc/calls(mob/living/carbon/human/H)
	if(world.time >= heard_until || part == TOWN_NIGHT)
		return FALSE
	if(speaker?.resolve() == H || get_dist(H, heard_at) > TOWN_HEARING)
		return FALSE
	var/list/resident = H.adventure_role
	return !(resident["role"] == "guard" && resident["watch"] == 1) && resident["role"] != "innkeeper"

/// A free tile round the speaker for H, nearest first, two or three steps off. Whoever has
/// one keeps it.
/datum/town_life/proc/ring_spot(mob/living/carbon/human/H)
	for(var/turf/T as anything in ring)
		if(ring[T] == H)
			return T
	var/least = INFINITY
	for(var/turf/T in range(3, heard_at))
		var/off = get_dist(T, heard_at)
		if(off < 2 || ring[T] || !isopenturf(T) || T.is_blocked_turf(TRUE, H, storey = 0) || storey_locate_at(/obj/structure/chair, T))
			continue
		var/cost = get_dist(T, H) + off * 2
		if(cost < least)
			least = cost
			. = T
	if(.)
		ring[.] = H

/// H says text, if nobody has just spoken.
/datum/town_life/proc/line(mob/living/carbon/human/H, text, quiet_for = 8 SECONDS)
	if(world.time < next_line || !text || H.stat != CONSCIOUS)
		return FALSE
	next_line = world.time + quiet_for
	INVOKE_ASYNC(H, TYPE_PROC_REF(/atom/movable, say), text)
	H.limb_act(speaker?.resolve() == H ? pick("talk", "point out", "hold out") : "talk")
	return TRUE

// ---- mornings -----------------------------------------------------------------------

/// What the night did: everybody ate and slept, people used up water, torches burned down,
/// and the carts from the villages round about brought what the workshops need.
/datum/town_life/proc/morning()
	for(var/list/resident as anything in GLOB.fortress.adventure_place["residents"])
		resident -= "told"
	for(var/mob/living/carbon/human/H in GLOB.human_list)
		if(H.adventure_role && H.stat != DEAD && !H.client)
			H.set_nutrition(NUTRITION_LEVEL_FED)
			H.set_hydration(HYDRATION_LEVEL_HYDRATED)
	fill_up()
	for(var/turf/T in range(26, state.centre))
		if(storey_of(T))
			continue
		var/loose = 0
		for(var/atom/movable/A in storey_contents(T, T))
			if(istype(A, /obj/structure/barrel))
				A.reagents.remove_all(A.reagents.total_volume * 0.3)
				A.update_appearance()
			else if(istype(A, /obj/structure/sconce))
				var/obj/structure/sconce/sconce = A
				if(sconce.torch && !sconce.torch.on)
					QDEL_NULL(sconce.torch)
					sconce.torch = new /obj/item/flashlight/fueled/torch/lit(sconce)
					sconce.update_appearance()
			else if(istype(A, /obj/item/growable/seeds) || istype(A, /obj/item/stack/sheet/bark) || istype(A, /obj/item/food) || istype(A, /obj/item/growable))
				// Swept up before it grows into a heap.
				var/obj/item/food/food = A
				if(++loose > 6 || (istype(food) && food.rotten))
					qdel(A)
		CHECK_TICK

/// Brings the workshops' piles up to what a day's work takes.
/datum/town_life/proc/fill_up()
	for(var/name in list("forge fuel", "oven fuel", "planks"))
		var/turf/T = front_of(spot(name))
		if(!T)
			continue
		var/obj/item/stack/sheet/planks/pile = storey_locate_at(/obj/item/stack/sheet/planks, T)
		if(!pile)
			pile = new(T, 1)
			pile.apply_material(/datum/material/wood/pine/treated)
		if(pile.amount < 20)
			pile.amount = 20
			pile.update_appearance()
	var/turf/ingots = front_of(spot("ingots"))
	if(ingots)
		var/there = 0
		for(var/obj/item/ingot/ingot in storey_contents(ingots, ingots))
			there++
		for(var/i in there + 1 to 5)
			var/obj/item/ingot/ingot = new(ingots)
			ingot.apply_material(pick(/datum/material/iron, /datum/material/iron, /datum/material/copper))
	var/turf/flour = front_of(spot("flour"))
	if(flour)
		var/obj/item/reagent_containers/glass/sack/sack = storey_locate_at(/obj/item/reagent_containers/glass/sack, flour)
		sack ||= new(flour)
		sack.reagents.add_reagent(/datum/reagent/flour/barley, 80)
		sack.update_appearance()
	var/turf/dough = front_of(spot("dough"))
	if(dough)
		for(var/path in list(/obj/item/reagent_containers/glass/baking_sheet, /obj/item/reagent_containers/glass/cooking_pot))
			if(!(locate(path) in range(4, dough)))
				new path(dough)
	var/turf/yard = front_of(spot("trunks"))
	if(yard && !(locate(/obj/item/log) in range(2, yard)))
		for(var/i in 1 to 2)
			new /obj/item/log/large(yard)
	for(var/list/spot as anything in list(spot("smith table"), spot("smith table", 2)))
		var/turf/T = turf_at(spot)
		if(T && !storey_locate_at(/obj/item, T))
			lay_out(adventure_make_good(pick("iron_sword", "iron_axe", "iron_spear", "iron_helmet"), T))

/// The day's goods on every stall, as they lie when the party first walks in.
/datum/town_life/proc/stock_stalls(list/residents)
	fill_up()
	for(var/list/resident as anything in residents)
		if(!resident["stall"])
			continue
		for(var/i in 1 to 5)
			var/turf/T = free_ware_spot("stall [resident["stall"]]")
			if(T)
				lay_out(adventure_make_good(pick(stall_goods(resident["role"])), T))
	for(var/i in 1 to 3)
		var/turf/T = free_ware_spot("bread table")
		if(T)
			lay_out(new /obj/item/food/dish/bread(T))

/// What each stall shows.
/datum/town_life/proc/stall_goods(role)
	switch(role)
		if("grocer")
			return list("sausage", "carrot", "potato", "sausage", "beer")
		if("outfitter")
			return list("leather_vest", "leather_helmet", "leather_boots", "satchel", "bandages", "torch")
	return list("iron_sword", "iron_spear", "iron_axe", "shield", "pickaxe", "axe", "copper_dagger", "bandages")

/// A tile of the table called name with room on it, or null.
/datum/town_life/proc/free_ware_spot(name)
	for(var/most in 0 to 1)
		for(var/list/spot as anything in spots[name])
			var/turf/T = turf_at(spot)
			var/there = 0
			for(var/obj/item/I in storey_contents(T, T))
				there++
			if(there <= most)
				return T

/// Puts I on show where it lies: the next to pick it up pays for it.
/datum/town_life/proc/lay_out(obj/item/I)
	if(!I)
		return
	I.pixel_x = I.base_pixel_x + rand(-5, 5)
	I.pixel_y = I.base_pixel_y + rand(-2, 6)
	I.AddElement(/datum/element/adventure_ware)
	return I

/// Goods that came back with a save are for sale again. The tools and weapons people had
/// laid down go: everybody comes back with their own.
/datum/town_life/proc/price_goods()
	for(var/turf/T in range(TOWN_WATCH_RANGE + 2, state.centre))
		for(var/obj/item/I in storey_contents(T, T))
			if(I.adventure_owner)
				qdel(I)
	var/list/tables = list("smith table", "bread table")
	for(var/i in 1 to count("stall"))
		tables += "stall [i]"
	for(var/name in tables)
		for(var/obj/item/I as anything in goods_on(name))
			I.AddElement(/datum/element/adventure_ware)

// ---- goods on show ------------------------------------------------------------------

/proc/adventure_sellers()
	var/static/list/sellers = list("trader", "grocer", "outfitter", "smith", "baker")
	return sellers

/// Something for sale: whoever picks it up pays for it out of the party's purse, as long as
/// one of the people who sell here sees it.
/datum/element/adventure_ware
	element_flags = ELEMENT_DETACH

/datum/element/adventure_ware/Attach(datum/target)
	. = ..()
	if(!isitem(target))
		return ELEMENT_INCOMPATIBLE
	RegisterSignal(target, COMSIG_ATOM_ATTACK_HAND, PROC_REF(on_hand), override = TRUE)
	RegisterSignal(target, COMSIG_ITEM_PICKUP, PROC_REF(on_pickup), override = TRUE)
	RegisterSignal(target, COMSIG_PARENT_EXAMINE, PROC_REF(on_examine), override = TRUE)

/datum/element/adventure_ware/Detach(datum/source)
	. = ..()
	UnregisterSignal(source, list(COMSIG_ATOM_ATTACK_HAND, COMSIG_ITEM_PICKUP, COMSIG_PARENT_EXAMINE))

/datum/element/adventure_ware/proc/on_hand(obj/item/source, mob/living/user)
	SIGNAL_HANDLER
	var/datum/adventure_state/A = GLOB.adventure
	if(!A || !isturf(source.loc))
		return
	var/mob/living/carbon/human/seller
	for(var/mob/living/carbon/human/H in view(7, source))
		if(H.stat == CONSCIOUS && (H.adventure_role?["role"] in adventure_sellers()))
			seller = H
			break
	if(!seller)
		to_chat(user, span_warning("[source] is for sale, and nobody is here to take your coins."))
		return COMPONENT_CANCEL_ATTACK_CHAIN
	var/price = adventure_item_price(source)
	if(A.coin < price)
		to_chat(user, span_warning("[seller] asks [price] coins for [source], and the purse holds [A.coin]."))
		return COMPONENT_CANCEL_ATTACK_CHAIN
	A.coin -= price
	to_chat(user, span_notice("You pay [seller] [price] coins for [source]."))
	INVOKE_ASYNC(seller, TYPE_PROC_REF(/mob, face_atom), user)

/datum/element/adventure_ware/proc/on_pickup(obj/item/source)
	SIGNAL_HANDLER
	source.RemoveElement(/datum/element/adventure_ware)

/datum/element/adventure_ware/proc/on_examine(obj/item/source, mob/user, list/examine_list)
	SIGNAL_HANDLER
	examine_list += span_notice("It is for sale: [adventure_item_price(source)] coins. Take it to buy it.")

#undef TOWN_DAY
#undef TOWN_DUSK
#undef TOWN_BEDTIME
#undef TOWN_BEAT
#undef TOWN_WELL_RANGE
#undef TOWN_HEARING
#undef TOWN_PATIENCE
#undef TOWN_WATCH_RANGE
