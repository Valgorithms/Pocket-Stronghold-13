// Dwarf AI: hunting. The orders are in fortress/hunting.dm, how game behaves in wildlife/prey.dm.
//
// A dwarf with the labor FORTRESS_LABOR_HUNT goes out when the fortress wants meat or hides (or whenever it may, if so
// ordered): by day and in dry weather on the surface, or into the caverns the fortress has seen when what lives there is
// to be hunted. It takes a bow or a crossbow with something to shoot, or else a spear or a blade. Then it
// - walks from place to place, looks for game and reads the tracks it comes across;
// - walks up slowly, shoots from as far as it dares, or strikes, and goes after what it wounded;
// - picks up its arrows, drags the body home and leaves it by the food, where any hunter with something sharp butchers it.
// It turns back when it is hurt, when night or rain comes, when the fortress is attacked, and after a while without luck.
// It runs from danger like anybody else; from bears, spiders and crabs too, unless they are to be hunted.
//
// The trip is a datum on the dwarf (hunting_trip). SSwildlife brings game about for hunters who look for it, so they
// find some with no player near.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"

/// How long a trip lasts, and how long a hunter stays at home after it. One who was made a hunter goes out again sooner.
#define HUNT_TRIP_TIME (7 MINUTES)
#define HUNT_REST (4 MINUTES)
#define HUNT_REST_HUNTER (1 MINUTES)
/// How long somebody who found nothing to hunt with, or nowhere to go, waits before it looks again.
#define HUNT_WAIT (1 MINUTES)
/// The share of health one goes out with, and turns back at.
#define HUNT_FIT 0.8
#define HUNT_HURT 0.65
/// Minutes of daylight one wants to have left when setting out.
#define HUNT_DAYLIGHT 2
/// How far from home the first place is, how far the next ones are apart, and how far from home at most.
#define HUNT_OUT_NEAR 14
#define HUNT_OUT_FAR 26
#define HUNT_NEXT_NEAR 7
#define HUNT_NEXT_FAR 13
#define HUNT_LEASH 34
/// How far a hunter sees game, tracks, its spent arrows and carcasses at home.
#define HUNT_SIGHT 14
#define HUNT_TRACK_SIGHT 8
#define HUNT_ARROW_SIGHT 9
#define HUNT_HOME_SIGHT 16
/// From here on it walks instead of running.
#define HUNT_CREEP 12
/// How near it shoots at game that hasn't noticed, and at game that has.
#define HUNT_SHOT_CALM 5
#define HUNT_SHOT_WARY 8
/// How long it goes after one animal.
#define HUNT_STALK_TIME (90 SECONDS)
/// How many arrows it wants along.
#define HUNT_ARROWS 6
/// How near home it lets go of the body.
#define HUNT_DROP_RANGE 2
/// How often walks may fail, or the body may get stuck, before it gives up.
#define HUNT_SNAGS 4

/mob/living/carbon/human
	/// The hunt this dwarf is on, when nobody plays it.
	var/tmp/datum/hunting_trip/hunting_trip
	/// When it may go out again.
	var/tmp/next_hunt = 0

/datum/hunting_trip
	/// Where it brings what it kills.
	var/turf/home
	var/home_storey = 0
	/// Where it is going to look.
	var/turf/ground
	var/ground_storey = 0
	/// The storey it is walking to now.
	var/walk_storey = 0
	var/ends_at = 0
	/// On the way home, with or without a body.
	var/homeward = FALSE
	var/datum/weakref/prey
	var/datum/weakref/body
	/// When it stops going after this prey.
	var/stalk_until = 0
	/// It can't shoot from afar here, and has to go close.
	var/go_close = FALSE
	var/snags = 0
	var/next_look = 0
	/// Tracks it read already.
	var/list/read = list()

/datum/hunting_trip/Destroy()
	home = null
	ground = null
	return ..()

/// TRUE while it looks for game, so that there is some to find (wildlife.dm).
/datum/hunting_trip/proc/seeking()
	return !homeward && !body

/// Lets the prey and the body go, and turns back.
/datum/hunting_trip/proc/give_up(mob/living/carbon/human/H)
	var/atom/movable/carcass = body?.resolve()
	if(carcass && H.pulling == carcass)
		H.stop_pulling()
	body = null
	prey = null
	homeward = TRUE
	H.go_softly(FALSE)

/// The end of the trip, wherever H is.
/datum/hunting_trip/proc/finish(mob/living/carbon/human/H)
	give_up(H)
	H.hunting_trip = null
	H.next_hunt = world.time + (labor_given_by_name(H, FORTRESS_LABOR_HUNT) ? HUNT_REST_HUNTER : HUNT_REST)
	qdel(src)

/// Walks softly, or goes back to running.
/mob/living/carbon/human/proc/go_softly(softly)
	var/way = softly ? MOVE_INTENT_WALK : MOVE_INTENT_RUN
	if(m_intent == way)
		return
	m_intent = way
	update_move_intent_slowdown()

// ---- what to hunt with ---------------------------------------------------------------------

/// How many arrows or bolts for G H carries.
/proc/dwarf_ai_ammo_count(mob/living/carbon/human/H, obj/item/gun/G)
	var/caliber = istype(G, /obj/item/gun/bow) ? CALIBER_ARROW : CALIBER_CROSSBOW
	. = 0
	for(var/obj/item/ammo_casing/arrow in H.GetAllContents())
		if(arrow.caliber == caliber)
			.++

/// The nearest arrow or bolt for G in sight that H can pick up, or null.
/proc/dwarf_ai_loose_ammo(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/gun/G, range)
	RETURN_TYPE(/obj/item/ammo_casing)
	var/caliber = istype(G, /obj/item/gun/bow) ? CALIBER_ARROW : CALIBER_CROSSBOW
	var/best = INFINITY
	for(var/obj/item/ammo_casing/arrow in range(range, H))
		var/distance = get_dist(H, arrow)
		if(distance < best && arrow.caliber == caliber && isturf(arrow.loc) && dwarf_ai_item_accessible(H, controller, arrow) && GLOB.fortress.burrow_allows_tile(H, arrow.loc, storey_of(H)))
			best = distance
			. = arrow

/// The bow or crossbow H carries, when there is something to shoot with it, or null.
/proc/dwarf_ai_loaded_bow(mob/living/carbon/human/H)
	RETURN_TYPE(/obj/item/gun)
	var/obj/item/gun/G = dwarf_ai_ranged_weapon(H)
	return G && (G.chambered || dwarf_ai_ammo_for(H, G)) ? G : null

/// The spear or blade H carries, or null.
/proc/dwarf_ai_hunting_blade(mob/living/carbon/human/H)
	RETURN_TYPE(/obj/item)
	. = dwarf_ai_weapon(H)
	if(!.)
		for(var/obj/item/kitchen/knife/knife in H.held_items)
			return knife
		for(var/obj/item/kitchen/knife/knife in dwarf_ai_stowed_items(H))
			return knife

/// What H would go hunting with: carried, or lying in sight. null when there is nothing.
/proc/dwarf_ai_hunting_weapon(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/obj/item)
	var/obj/item/gun/bow = dwarf_ai_ranged_weapon(H)
	if(!bow)
		bow = dwarf_craft_find_part(H, controller, /obj/item/gun/bow) || dwarf_craft_find_part(H, controller, /obj/item/gun/crossbow)
	if(bow && (bow.chambered || dwarf_ai_ammo_for(H, bow) || dwarf_ai_loose_ammo(H, controller, bow, HUNT_HOME_SIGHT) || dwarf_ai_loose_quiver(H, controller, bow)))
		return bow
	. = dwarf_ai_hunting_blade(H)
	if(.)
		return
	for(var/path in list(/obj/item/spear, /obj/item/sword, /obj/item/dagger, /obj/item/kitchen/knife))
		. = dwarf_craft_find_part(H, controller, path)
		if(.)
			return

/// A quiver with something in it for G, lying in sight, when H wears none. null otherwise.
/proc/dwarf_ai_loose_quiver(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/gun/G)
	RETURN_TYPE(/obj/item/storage/quiver)
	for(var/obj/item/storage/quiver/worn in H.get_equipped_items(TRUE))
		return null
	var/obj/item/storage/quiver/quiver = dwarf_craft_find_part(H, controller, istype(G, /obj/item/gun/bow) ? /obj/item/storage/quiver/arrows : /obj/item/storage/quiver/bolts)
	return length(quiver?.contents) ? quiver : null

// ---- where to hunt -------------------------------------------------------------------------

/// TRUE when a hunter may walk to T, on storey, to look for game.
/proc/dwarf_ai_hunting_place(mob/living/carbon/human/H, turf/T, storey)
	if(!game_ground(T, storey) || !GLOB.fortress.burrow_allows_tile(H, T, storey))
		return FALSE
	if(!storey)
		return istype(T.loc, /area/surface)
	if(!istype(T.loc, /area/cavesgen) && !istype(T.loc, /area/surface))
		return FALSE
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	return D && !D.fluid

/// TRUE when one can hunt on this storey at all now: something lives there that is to be hunted, and out of doors
/// it is day and dry.
/proc/dwarf_ai_hunting_hours(z, storey, spare = 0)
	if(!length(GLOB.fortress.game_on(z, storey)))
		return FALSE
	if(storey)
		return TRUE
	return !GLOB.fortress.falling() && GLOB.outdoors.sun_is_up() && GLOB.outdoors.hour() < FORTRESS_NIGHTFALL - spare

/// A place to look for game between near and far tiles from middle and within the leash of home, as list(turf, storey),
/// or null.
/proc/dwarf_ai_hunting_spot(mob/living/carbon/human/H, turf/middle, near, far, turf/home)
	var/own = storey_of(H)
	var/list/storeys = list()
	if(dwarf_ai_hunting_hours(H.z, 0, HUNT_DAYLIGHT))
		storeys += 0
	// Below, only where the fortress has been, and no further up or down than one walks.
	if(own <= 0 && storey_map())
		for(var/s in own - 2 to min(own + 2, -1))
			if(STOREY_VALID(s) && length(GLOB.fortress.plan_seen["[H.z],[s]"]) && dwarf_ai_hunting_hours(H.z, s))
				storeys += s
	if(!length(storeys))
		return null
	for(var/i in 1 to 24)
		var/storey = pick(storeys)
		var/angle = rand(0, 359)
		var/distance = rand(near, far)
		var/turf/T = locate(round(middle.x + distance * cos(angle), 1), round(middle.y + distance * sin(angle), 1), H.z)
		if(!T || get_dist(T, home) > HUNT_LEASH || !dwarf_ai_hunting_place(H, T, storey))
			continue
		if(storey && !GLOB.fortress.plan_seen["[H.z],[storey]"]?[T])
			continue
		return list(T, storey)
	return null

/// Where H brings its game: by the food stockpile, the wagon or the depot on its storey, or else where it is now.
/proc/dwarf_ai_game_place(mob/living/carbon/human/H)
	RETURN_TYPE(/turf)
	var/storey = storey_of(H)
	var/best = HUNT_OUT_FAR
	for(var/datum/stockpile/S as anything in GLOB.fortress.stockpiles)
		if(S.kind != "food" || S.z != H.z || S.storey != storey)
			continue
		for(var/turf/T as anything in S.turfs())
			var/distance = get_dist(H, T)
			if(distance < best && storey_walkable(T, storey) && !T.is_blocked_turf(TRUE, storey = storey))
				best = distance
				. = T
	if(.)
		return
	var/atom/hub = dwarf_ai_hub(H)
	return hub && get_dist(H, hub) < HUNT_OUT_FAR ? get_turf(hub) : get_turf(H)

// ---- going out -----------------------------------------------------------------------------

/// TRUE when nothing at home keeps H from hunting.
/proc/dwarf_ai_free_to_hunt(mob/living/carbon/human/H)
	var/datum/fortress_state/fort = GLOB.fortress
	return fort && !fort.siege && !fort.civilian_alert_active && can_work_labor(H, FORTRESS_LABOR_HUNT) && !dwarf_ai_on_duty(H)

/// Sends H hunting when the fortress wants game. Returns TRUE when it queued something.
/proc/dwarf_ai_go_hunting(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(H.hunting_trip || world.time < H.next_hunt || !dwarf_ai_free_to_hunt(H) || H.health < H.maxHealth * HUNT_FIT)
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort.wants_game() || length(fort.hunters_out()) >= fort.hunters_most)
		return FALSE
	var/turf/home = dwarf_ai_game_place(H)
	var/list/spot = home && dwarf_ai_hunting_spot(H, home, HUNT_OUT_NEAR, HUNT_OUT_FAR, home)
	var/obj/item/weapon = spot && dwarf_ai_hunting_weapon(H, controller)
	if(!weapon)
		H.next_hunt = world.time + HUNT_WAIT
		return FALSE
	if(weapon.loc != H && !dwarf_ai_is_stowed(H, weapon))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, weapon)
		return TRUE
	var/obj/item/gun/bow = weapon
	if(istype(bow) && dwarf_ai_ammo_count(H, bow) < HUNT_ARROWS)
		var/obj/item/storage/quiver/quiver = dwarf_ai_loose_quiver(H, controller, bow)
		if(quiver)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_quiver, quiver)
			return TRUE
		var/obj/item/ammo_casing/arrow = dwarf_ai_loose_ammo(H, controller, bow, HUNT_HOME_SIGHT)
		if(arrow)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_ammo, arrow)
			return TRUE
	var/datum/hunting_trip/trip = new
	trip.home = home
	trip.home_storey = storey_of(H)
	trip.ground = spot[1]
	trip.ground_storey = spot[2]
	trip.ends_at = world.time + HUNT_TRIP_TIME
	H.hunting_trip = trip
	fort.hunters |= WEAKREF(H)
	return dwarf_ai_on_hunt(H, controller)

/// TRUE when H has to turn back.
/proc/dwarf_ai_hunt_over(mob/living/carbon/human/H, datum/hunting_trip/trip)
	if(world.time >= trip.ends_at || trip.snags > HUNT_SNAGS || H.health < H.maxHealth * HUNT_HURT || !dwarf_ai_free_to_hunt(H) || GLOB.fortress.hunting_mode == HUNT_NEVER)
		return TRUE
	var/turf/T = get_turf(H)
	return !T || T.z != trip.home.z || get_dist(T, trip.home) > HUNT_LEASH + HUNT_SIGHT || !dwarf_ai_hunting_hours(trip.ground.z, trip.ground_storey)

/// The next thing H does on its hunt. Returns TRUE when it is busy with it, FALSE when the hunt is over.
/proc/dwarf_ai_on_hunt(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/hunting_trip/trip = H.hunting_trip
	if(!trip.homeward && dwarf_ai_hunt_over(H, trip))
		trip.homeward = TRUE
		trip.prey = null
	var/mob/living/simple_animal/prey = trip.prey?.resolve()
	if(prey?.stat == DEAD)
		trip.prey = null
		if(prey.wild_born && (length(prey.butcher_results) || prey.hide_type) && isturf(prey.loc) && !prey.pulledby)
			trip.body = WEAKREF(prey)
			trip.snags = 0
	// Its arrows first, while it knows where they are.
	var/obj/item/gun/bow = dwarf_ai_ranged_weapon(H)
	if(bow && !trip.prey && !H.pulling && !trip.homeward)
		var/obj/item/ammo_casing/arrow = dwarf_ai_loose_ammo(H, controller, bow, HUNT_ARROW_SIGHT)
		if(arrow)
			H.go_softly(FALSE)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_ammo, arrow)
			return TRUE
	if(trip.body)
		return dwarf_ai_bring_game(H, controller, trip)
	if(trip.homeward)
		H.go_softly(FALSE)
		if((storey_of(H) == trip.home_storey && get_dist(H, trip.home) <= HUNT_DROP_RANGE) || trip.snags > HUNT_SNAGS * 2 || !dwarf_ai_hunt_walk(H, controller, trip, trip.home, trip.home_storey))
			trip.finish(H)
			return FALSE
		return TRUE
	if(prey && dwarf_ai_stalks(H, controller, trip, prey))
		return TRUE
	prey = dwarf_ai_find_game(H, controller)
	if(prey)
		trip.prey = WEAKREF(prey)
		trip.stalk_until = world.time + HUNT_STALK_TIME
		trip.go_close = FALSE
		return dwarf_ai_stalks(H, controller, trip, prey)
	trip.prey = null
	if(!dwarf_ai_loaded_bow(H) && !dwarf_ai_hunting_blade(H))
		trip.homeward = TRUE // it shot or lost all it had
		return TRUE
	H.go_softly(FALSE)
	var/obj/effect/animal_track/track = dwarf_ai_find_track(H, controller, trip)
	if(track)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/read_track, track)
		return TRUE
	if(storey_of(H) == trip.ground_storey && get_dist(H, trip.ground) <= HUNT_DROP_RANGE)
		var/list/spot = dwarf_ai_hunting_spot(H, get_turf(H), HUNT_NEXT_NEAR, HUNT_NEXT_FAR, trip.home)
		if(!spot)
			trip.snags++
			return TRUE
		trip.ground = spot[1]
		trip.ground_storey = spot[2]
	if(!dwarf_ai_hunt_walk(H, controller, trip, trip.ground, trip.ground_storey))
		trip.snags++
		var/list/spot = dwarf_ai_hunting_spot(H, get_turf(H), HUNT_NEXT_NEAR, HUNT_NEXT_FAR, trip.home)
		if(spot)
			trip.ground = spot[1]
			trip.ground_storey = spot[2]
	return TRUE

/// Sends H to T, on storey, with its eyes open. FALSE when it found no way there lately.
/proc/dwarf_ai_hunt_walk(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/hunting_trip/trip, turf/T, storey)
	if(controller.has_failed(T))
		return FALSE
	trip.walk_storey = storey
	controller.blackboard["dwarf_target_storey"] = storey
	controller.queue_behavior(/datum/ai_behavior/dwarf_march/hunt, T)
	return TRUE

// ---- finding game --------------------------------------------------------------------------

/// TRUE when H sees A from where it stands.
/proc/dwarf_ai_sees_game(mob/living/carbon/human/H, mob/living/A, range = HUNT_SIGHT)
	return isturf(H.loc) && isturf(A.loc) && A.z == H.z && same_storey(H, A) && get_dist(H, A) <= range && storey_line_clear(H.loc, A.loc, storey_of(H), list())

/// The nearest game H sees, or null.
/proc/dwarf_ai_find_game(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/mob/living/simple_animal)
	var/best = INFINITY
	for(var/mob/living/simple_animal/A as anything in SSwildlife.wild)
		if(A.z != H.z)
			continue
		var/distance = get_dist(H, A)
		if(distance > HUNT_SIGHT || distance >= best || !GLOB.fortress.is_game(A) || controller.has_failed(A) || !dwarf_ai_sees_game(H, A))
			continue
		// The others leave it to whoever is after it already.
		var/taken = FALSE
		for(var/mob/living/carbon/human/other as anything in GLOB.fortress.hunters_out())
			if(other != H && other.hunting_trip.prey?.resolve() == A && !hunt_kinds()[hunt_kind_of(A)]["fierce"])
				taken = TRUE
				break
		if(!taken)
			best = distance
			. = A

/// The freshest tracks of game near H that it hasn't read, or null.
/proc/dwarf_ai_find_track(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/hunting_trip/trip)
	RETURN_TYPE(/obj/effect/animal_track)
	for(var/i in length(SSwildlife.tracks) to 1 step -1)
		var/obj/effect/animal_track/T = SSwildlife.tracks[i]
		if(T.z != H.z || get_dist(H, T) > HUNT_TRACK_SIGHT || !same_storey(H, T) || !T.hunt_kind || (T.hunt_kind in GLOB.fortress.hunting_spared))
			continue
		if(controller.has_failed(T) || (T.maker in trip.read) || !dwarf_ai_hunting_place(H, T.loc, storey_of(T)))
			continue
		return T

/// Reads a track and goes where it points: near the animal when H is good at it, or just the way it went.
/datum/ai_behavior/dwarf_need/read_track/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/effect/animal_track/track)
	return H.hunting_trip && same_storey(H, track)

/datum/ai_behavior/dwarf_need/read_track/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/effect/animal_track/track)
	var/datum/hunting_trip/trip = H.hunting_trip
	var/storey = storey_of(track)
	H.face_atom(track)
	H.limb_touch(track)
	track.learn(H)
	trip.read |= track.maker // the rest of its trail tells no more
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1.5 SECONDS
	var/mob/living/simple_animal/A = track.maker?.resolve()
	var/turf/way = get_ranged_target_turf(track, track.dir, HUNT_NEXT_NEAR)
	if(A && A.stat != DEAD && A.z == track.z && same_storey(A, track) && prob(25 + 7 * H.get_skill_level(/datum/skill/hunting)))
		way = get_turf(A)
	for(var/turf/T as anything in list(way) + RANGE_TURFS(2, way))
		if(get_dist(T, trip.home) <= HUNT_LEASH && dwarf_ai_hunting_place(H, T, storey) && !controller.has_failed(T))
			trip.ground = T
			trip.ground_storey = storey
			break
	return TRUE

/// Walks to a place, and stops when there is something to see on the way.
/datum/ai_behavior/dwarf_march/hunt
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM
	required_distance = HUNT_DROP_RANGE
	action_cooldown = 1 SECONDS

/datum/ai_behavior/dwarf_march/hunt/perform(delta_time, datum/ai_controller/dwarf/controller, turf/spot)
	controller.behavior_cooldowns[src] = world.time + action_cooldown
	var/mob/living/carbon/human/H = controller.pawn
	var/datum/hunting_trip/trip = H.hunting_trip
	if(!trip)
		finish_action(controller, TRUE)
		return
	if(get_dist(H, spot) <= required_distance && storey_of(H) == trip.walk_storey)
		finish_action(controller, TRUE)
		return
	if(dwarf_ai_threat(H))
		finish_action(controller, TRUE)
		return
	var/mob/living/carcass = trip.body?.resolve()
	if(carcass && H.pulling != carcass)
		finish_action(controller, TRUE)
		return
	if(!trip.homeward && !carcass && (dwarf_ai_hunt_over(H, trip) || dwarf_ai_find_game(H, controller) || dwarf_ai_find_track(H, controller, trip)))
		finish_action(controller, TRUE)

/datum/ai_behavior/dwarf_march/hunt/finish_action(datum/ai_controller/dwarf/controller, succeeded)
	var/mob/living/carbon/human/H = controller.pawn
	if(!succeeded && istype(H) && H.hunting_trip)
		H.hunting_trip.snags++
	return ..()

// ---- the kill ------------------------------------------------------------------------------

/// Sends H after prey. Returns TRUE when it is after it.
/proc/dwarf_ai_stalks(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/hunting_trip/trip, mob/living/simple_animal/prey)
	if(world.time >= trip.stalk_until)
		controller.note_failed(prey)
		return FALSE
	if(!GLOB.fortress.is_game(prey) || controller.has_failed(prey) || prey.z != H.z || !same_storey(H, prey) || get_dist(H, prey) > HUNT_SIGHT + 4)
		return FALSE
	if(hunt_kinds()[hunt_kind_of(prey)]["fierce"])
		H.go_softly(FALSE)
		controller.queue_behavior(/datum/ai_behavior/dwarf_fight/hunt, prey)
	else if(dwarf_ai_loaded_bow(H) && !trip.go_close)
		controller.queue_behavior(/datum/ai_behavior/dwarf_stalk/shoot, prey)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_stalk, prey)
	return TRUE

/// TRUE when nobody stands between H and prey, and nobody is close behind it.
/proc/dwarf_ai_clear_shot(mob/living/carbon/human/H, mob/living/prey)
	var/storey = storey_of(H)
	var/turf/behind = get_ranged_target_turf(prey, get_dir(H, prey), 2)
	for(var/turf/T as anything in get_line(H.loc, prey.loc) | get_line(prey.loc, behind))
		for(var/mob/living/L in T) // any storey: checked here
			if(L != H && L != prey && L.stat != DEAD && storey_of(L) == storey && !(L in SSwildlife.wild))
				return FALSE
	return TRUE

/// Walks up to game and strikes it, and goes after it when it runs.
/datum/ai_behavior/dwarf_stalk
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM
	required_distance = 1
	action_cooldown = 0.3 SECONDS

/// With a bow it needn't come so near.
/datum/ai_behavior/dwarf_stalk/shoot
	required_distance = HUNT_SHOT_CALM

/datum/ai_behavior/dwarf_stalk/setup(datum/ai_controller/controller, mob/living/prey)
	. = ..()
	if(QDELETED(prey))
		return FALSE
	controller.current_movement_target = prey
	controller.blackboard["dwarf_target"] = prey

/datum/ai_behavior/dwarf_stalk/perform(delta_time, datum/ai_controller/dwarf/controller, mob/living/simple_animal/prey)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	var/datum/hunting_trip/trip = H.hunting_trip
	if(QDELETED(prey) || prey.stat == DEAD || !trip)
		finish_action(controller, TRUE)
		return
	if(world.time >= trip.next_look)
		trip.next_look = world.time + 1 SECONDS
		if(dwarf_ai_threat(H) || dwarf_ai_hunt_over(H, trip) || !GLOB.fortress.is_game(prey))
			finish_action(controller, TRUE)
			return
	var/distance = get_dist(H, prey)
	if(world.time >= trip.stalk_until || !same_storey(H, prey) || prey.z != H.z || distance > HUNT_SIGHT + 4)
		finish_action(controller, FALSE)
		return
	var/noticed = prey.wild_sense?.bolting() || prey.health < prey.maxHealth
	H.go_softly(distance <= HUNT_CREEP && !noticed)
	var/obj/item/gun/bow = dwarf_ai_loaded_bow(H)
	if(bow && !trip.go_close && distance > 1)
		// It nocks an arrow while the game is still far off.
		if(!bow.chambered)
			if(distance <= HUNT_SIGHT && dwarf_ai_wield(H, bow))
				dwarf_ai_load_ranged(H, bow)
			return
		if(distance <= (noticed || prey.wild_sense?.alarm ? HUNT_SHOT_WARY : HUNT_SHOT_CALM) && dwarf_ai_clear_shot(H, prey))
			if(dwarf_ai_fire_ranged(H, prey, bow))
				H.a_intent = INTENT_HELP
				return
		if(distance <= HUNT_SHOT_CALM && (!dwarf_ai_clear_shot(H, prey) || !dwarf_ai_sees_game(H, prey)))
			trip.go_close = TRUE // something is in the way
			finish_action(controller, TRUE)
		return
	if(istype(src, /datum/ai_behavior/dwarf_stalk/shoot) && distance > 1)
		finish_action(controller, TRUE) // out of arrows
		return
	var/obj/item/blade = dwarf_ai_hunting_blade(H)
	if(distance <= max(1, blade?.reach) && dwarf_ai_strike(H, prey, blade))
		H.a_intent = INTENT_HELP

/datum/ai_behavior/dwarf_stalk/finish_action(datum/ai_controller/dwarf/controller, succeeded)
	var/mob/living/carbon/human/H = controller.pawn
	var/atom/prey = controller.blackboard["dwarf_target"]
	controller.blackboard["dwarf_target"] = null
	if(istype(H))
		H.a_intent = INTENT_HELP
		H.go_softly(FALSE)
	if(!succeeded && istype(controller))
		controller.note_failed(prey)
	return ..()

/datum/ai_behavior/dwarf_fight/hunt
	retry = 30 SECONDS // game that got away is left for other game

/// Fierce game it fights like a soldier would: it shoots, and strikes what comes near.
/datum/ai_behavior/dwarf_fight/hunt/may_fight(mob/living/carbon/human/H)
	return H.hunting_trip && H.health >= H.maxHealth * HUNT_HURT

/// Has a hunter face the fierce game it was told to hunt instead of running from it. TRUE when it does.
/proc/dwarf_ai_faces_game(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/threat)
	var/datum/hunting_trip/trip = H.hunting_trip
	if(!trip || trip.homeward || H.health < H.maxHealth * HUNT_HURT || controller.has_failed(threat) || !GLOB.fortress.is_game(threat) || (!dwarf_ai_loaded_bow(H) && !dwarf_ai_weapon(H)))
		return FALSE
	trip.prey = WEAKREF(threat)
	trip.stalk_until = max(trip.stalk_until, world.time + HUNT_STALK_TIME)
	controller.queue_behavior(/datum/ai_behavior/dwarf_fight/hunt, threat)
	return TRUE

// ---- the way home --------------------------------------------------------------------------

/// Brings the body home and leaves it there. Returns TRUE while it is at it.
/proc/dwarf_ai_bring_game(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/hunting_trip/trip)
	var/mob/living/simple_animal/body = trip.body.resolve()
	H.go_softly(FALSE)
	if(QDELETED(body) || body.stat != DEAD || !isturf(body.loc) || (body.pulledby && body.pulledby != H) || controller.has_failed(body) || trip.snags > HUNT_SNAGS)
		trip.give_up(H) // somebody else took it, or it can't be moved
		return TRUE
	trip.homeward = TRUE
	if(H.pulling != body)
		if(H.mobility_flags & MOBILITY_PULL) // else it lies on the ground itself, and waits
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/seize_game, body)
		return TRUE
	if(storey_of(H) == trip.home_storey && get_dist(H, trip.home) <= HUNT_DROP_RANGE)
		H.stop_pulling()
		GLOB.fortress.game_home |= WEAKREF(body)
		H.visible_message(span_notice("[H] brings home [body]."))
		trip.finish(H)
		return FALSE
	if(!dwarf_ai_hunt_walk(H, controller, trip, trip.home, trip.home_storey))
		trip.give_up(H)
	return TRUE

/// Takes hold of the body.
/datum/ai_behavior/dwarf_need/seize_game/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/body)
	return body.stat == DEAD && isturf(body.loc) && same_storey(H, body) && !body.pulledby

/datum/ai_behavior/dwarf_need/seize_game/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/body)
	H.start_pulling(body, supress_message = TRUE)
	return H.pulling == body

/// Puts on a quiver.
/datum/ai_behavior/dwarf_need/take_quiver/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/quiver)
	return dwarf_ai_item_accessible(H, controller, quiver)

/datum/ai_behavior/dwarf_need/take_quiver/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/quiver)
	if(!dwarf_ai_take_item(H, quiver, controller))
		return FALSE
	return H.equip_to_slot_if_possible(quiver, ITEM_SLOT_BACK, disable_warning = TRUE, bypass_equip_delay_self = TRUE) \
		|| H.equip_to_slot_if_possible(quiver, ITEM_SLOT_BELT, disable_warning = TRUE, bypass_equip_delay_self = TRUE)

// ---- butchering ----------------------------------------------------------------------------

/// Something H can cut up a carcass with: carried, or lying in sight. null when there is nothing.
/proc/dwarf_ai_butcher_tool(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/obj/item)
	for(var/obj/item/I as anything in H.held_items + dwarf_ai_stowed_items(H) + H.get_equipped_items())
		var/datum/component/butchering/cuts = I?.GetComponent(/datum/component/butchering)
		if(cuts?.butchering_enabled && I.get_sharpness())
			return I
	return dwarf_craft_find_part(H, controller, /obj/item/kitchen/knife) || dwarf_craft_find_part(H, controller, /obj/item/dagger)

/// Sends H to skin and butcher what hunters brought home. Returns TRUE when it queued something.
/proc/dwarf_ai_dress_game(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!length(fort?.game_home) || !can_work_labor(H, FORTRESS_LABOR_HUNT))
		return FALSE
	for(var/mob/living/simple_animal/body as anything in fort.carcasses_home())
		if(body.z != H.z || get_dist(H, body) > HUNT_HOME_SIGHT || !dwarf_ai_may_dress(H, body) || controller.has_failed(body))
			continue
		var/obj/item/tool = dwarf_ai_butcher_tool(H, controller)
		if(!tool)
			return FALSE
		if(tool.loc != H && !dwarf_ai_is_stowed(H, tool))
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tool)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/dress_game, body)
		return TRUE
	return FALSE

/// TRUE when H may butcher this body, and nobody else is at it.
/proc/dwarf_ai_may_dress(mob/living/carbon/human/H, mob/living/simple_animal/body)
	if(QDELETED(body) || body.stat != DEAD || !isturf(body.loc) || body.pulledby || !same_storey(H, body) || !GLOB.fortress.burrow_allows_tile(H, body.loc, storey_of(body)))
		return FALSE
	for(var/mob/living/carbon/human/other in range(1, body))
		if(other != H && LAZYACCESS(other.do_afters, body))
			return FALSE
	return TRUE

/datum/ai_behavior/dwarf_need/dress_game/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/body)
	return dwarf_ai_may_dress(H, body)

/datum/ai_behavior/dwarf_need/dress_game/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/body)
	var/obj/item/tool = dwarf_ai_butcher_tool(H, controller)
	if(!tool || !dwarf_ai_wield(H, tool))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_dress), H, controller, body, tool)
	return TRUE

/// Skins and butchers body the way a player with the same tool would, then lets the planner go on.
/proc/dwarf_ai_run_dress(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/body, obj/item/tool)
	var/datum/component/butchering/cuts = tool.GetComponent(/datum/component/butchering)
	H.face_atom(body)
	if(!body.skinned && body.hide_type)
		cuts?.startSkin(tool, body, H)
	if(!QDELETED(body) && !QDELETED(tool) && !QDELETED(H) && H.is_holding(tool) && (body.skinned || !body.hide_type))
		cuts?.startButcher(tool, body, H)
	if(QDELETED(controller))
		return
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0
	if(!QDELETED(body))
		controller.note_failed(body)

#undef BB_DWARF_BUSY_UNTIL
#undef HUNT_TRIP_TIME
#undef HUNT_REST
#undef HUNT_REST_HUNTER
#undef HUNT_WAIT
#undef HUNT_FIT
#undef HUNT_HURT
#undef HUNT_DAYLIGHT
#undef HUNT_OUT_NEAR
#undef HUNT_OUT_FAR
#undef HUNT_NEXT_NEAR
#undef HUNT_NEXT_FAR
#undef HUNT_LEASH
#undef HUNT_SIGHT
#undef HUNT_TRACK_SIGHT
#undef HUNT_ARROW_SIGHT
#undef HUNT_HOME_SIGHT
#undef HUNT_CREEP
#undef HUNT_SHOT_CALM
#undef HUNT_SHOT_WARY
#undef HUNT_STALK_TIME
#undef HUNT_ARROWS
#undef HUNT_DROP_RANGE
#undef HUNT_SNAGS
