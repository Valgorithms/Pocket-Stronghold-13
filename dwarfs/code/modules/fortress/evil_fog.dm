// Fog over evil land (evil_lands.dm), after Dwarf Fortress's harmful clouds.
//
// Every so often a bank of fog comes over the surface. It drifts one way, a tile every two seconds, past
// where people are out, and is gone when it is well past them. It is made of puffs that keep their places in
// the bank. A puff lies on the storey that is open to the sky at its tile, so fog passes over roofs and
// never goes indoors or under the ground. Whoever is out within a tile of a puff is in the fog, people,
// beasts and raiders alike; the dead don't mind it.
//
// Fog stands still while nobody plays. A bank is not saved: after a load another one comes soon instead.

/// Minutes of play from one bank to the next in the mildest evil land, at least and at most.
#define FOG_REST_LEAST 14
#define FOG_REST_MOST 24
/// The same before the first bank a place in Adventure Mode sees.
#define FOG_FIRST_LEAST 2
#define FOG_FIRST_MOST 8
/// How long a bank takes from one tile to the next: a beat of SSoutdoors.
#define FOG_STEP (2 SECONDS)
/// How far from the people it makes for a bank comes up, and how far past them it goes.
#define FOG_START 34
#define FOG_PAST 30
/// How many puffs there are in a bank, and how far they lie from its middle at most.
#define FOG_PUFFS 18
#define FOG_WIDE 6
/// How solid a puff is, of 255, and how much of that it gains or loses in a step.
#define FOG_ALPHA 200
#define FOG_FADE 40
/// From this alpha on a puff does something.
#define FOG_THICK 100
/// How near to the middle of a bank it is wise to stay indoors.
#define FOG_SHUN 15

/datum/fortress_state
	/// The fog that drifts over the surface now.
	var/list/datum/fog_bank/fog_banks = list()
	/// caravan_minutes when the next bank comes, or null.
	var/fog_due

// ---- the kinds ------------------------------------------------------------------------------------

/// Every kind of fog: id -> /datum/evil_fog.
/proc/evil_fogs()
	var/static/list/kinds
	if(!kinds)
		kinds = list()
		for(var/path in subtypesof(/datum/evil_fog))
			var/datum/evil_fog/kind = new path
			kinds[kind.id] = kind
	return kinds

/datum/evil_fog
	var/id
	/// What it is called: "a bank of [name]".
	var/name
	var/colour
	/// What the world map says of it.
	var/on_the_map
	/// What somebody feels who comes into it.
	var/felt

/// What two seconds in it do to L. strength: how evil the land is, from 0 to 1. beats: how long L has been in it.
/datum/evil_fog/proc/touches(mob/living/L, strength, beats)
	return

/datum/evil_fog/choking
	id = "choking"
	name = "brown fog"
	colour = "#a39272"
	on_the_map = "Brown fog drifts over it and chokes whoever breathes it."
	felt = "The brown fog burns in your throat. Get indoors!"

/datum/evil_fog/choking/touches(mob/living/L, strength, beats)
	L.adjustToxLoss(1 + 2 * strength)
	if(!ishuman(L))
		return
	if(prob(25))
		L.emote("cough")
	L.apply_syndrome(/datum/syndrome/fog_cough, SYNDROME_ROUTE_INHALED)

/datum/evil_fog/numbing
	id = "numbing"
	name = "pale fog"
	colour = "#c3ccd2"
	on_the_map = "Pale fog drifts over it and puts whoever breathes it to sleep."
	felt = "The pale fog makes your limbs heavy. Get indoors!"

/datum/evil_fog/numbing/touches(mob/living/L, strength, beats)
	L.adjustStaminaLoss(8 + 6 * strength)
	if(beats >= 6 - round(3 * strength))
		if(!L.IsSleeping())
			L.visible_message(span_warning("[L] sinks down asleep."))
		L.Sleeping(20 SECONDS)
	// Whoever sleeps in it grows cold.
	if(L.IsSleeping())
		L.adjustOxyLoss(1 + strength)

/datum/evil_fog/withering
	id = "withering"
	name = "dark fog"
	colour = "#5b6455"
	on_the_map = "Dark fog drifts over it and withers living flesh. Whoever dies in it gets up again at once."
	felt = "The dark fog withers your skin. Get indoors!"

/datum/evil_fog/withering/touches(mob/living/L, strength, beats)
	L.take_overall_damage(1 + 2 * strength, 0)

/datum/syndrome/fog_cough
	name = "Fog cough"
	identifier = "FOGCOUGH"
	transmission_routes = SYNDROME_ROUTE_INHALED
	stages = list(/datum/syndrome_stage/fog_cough)

/datum/syndrome_stage/fog_cough
	effect_type = /datum/syndrome_effect/fog_cough
	duration = 2 MINUTES

/datum/syndrome_effect/fog_cough/on_tick(mob/living/target, datum/active_syndrome/active, delta_time)
	target.adjustStaminaLoss(1.5 * delta_time)
	if(target.stat == CONSCIOUS && DT_PROB(4, delta_time))
		target.emote("cough")

/datum/syndrome_effect/fog_cough/on_end(mob/living/target, datum/active_syndrome/active)
	to_chat(target, span_notice("You can breathe freely again."))

/datum/mood_event/fog
	description = span_warning("I was caught in the fog.\n")
	mood_change = -4
	timeout = 5 MINUTES

// ---- when it comes --------------------------------------------------------------------------------

/// Every half minute: sends a bank when it is time.
/datum/fortress_state/proc/check_fog()
	var/strength = embark_site().evil_strength()
	if(!strength || !GLOB.surface_z)
		return
	if(isnull(fog_due))
		rest_from_fog(GLOB.adventure)
		return
	if(caravan_minutes < fog_due || length(fog_banks) || !anyone_playing())
		return
	send_fog()

/// Sets when the next bank comes.
/datum/fortress_state/proc/rest_from_fog(soon)
	fog_due = caravan_minutes + (soon ? rand(FOG_FIRST_LEAST, FOG_FIRST_MOST) : rand(FOG_REST_LEAST, FOG_REST_MOST) / (0.65 + embark_site().evil_strength()))

/// Somebody out on the surface, or else anywhere on the ground there.
/datum/fortress_state/proc/fog_goal()
	var/list/out = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && isturf(H.loc) && is_on_surface(H) && !evil_weather_spares(H))
			out += H.loc
	if(length(out))
		return pick(out)
	return locate(rand(round(world.maxx / 4), round(world.maxx * 3 / 4)), rand(round(world.maxy / 4), round(world.maxy * 3 / 4)), GLOB.surface_z)

/// Sends a bank of the fog of this land past goal. Returns it.
/datum/fortress_state/proc/send_fog(turf/goal, way)
	RETURN_TYPE(/datum/fog_bank)
	var/datum/evil_fog/kind = embark_site().fog_kind()
	goal ||= fog_goal()
	if(!kind || !goal)
		return null
	way ||= pick(GLOB.cardinals)
	var/turf/start = goal
	for(var/i in 1 to FOG_START)
		start = get_step(start, turn(way, 180)) || start
	var/datum/fog_bank/bank = new(kind, start, way, get_dist(start, goal) + FOG_PAST)
	fog_banks += bank
	rest_from_fog()
	tell_dwarves(span_userdanger("A bank of [kind.name] drifts in from the [dir2text(turn(way, 180))]. Stay indoors until it has passed."))
	return bank

/// Moves the fog on by a tile. Called every beat of SSoutdoors.
/datum/fortress_state/proc/drift_fog()
	if(!length(fog_banks) || !anyone_playing())
		return
	for(var/datum/fog_bank/bank as anything in fog_banks.Copy())
		bank.drift()

/// TRUE where the weather of evil land falls or fog comes near, on storey of T: nobody should be out there now.
/proc/evil_weather_at(turf/T, storey = 0)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort || (!fort.foul_weather && !length(fort.fog_banks)))
		return FALSE
	if(!T || T.z != GLOB.surface_z)
		return FALSE
	var/bad = fort.foul_weather
	if(!bad)
		for(var/datum/fog_bank/bank as anything in fort.fog_banks)
			if(bank.middle && get_dist(bank.middle, T) <= FOG_SHUN)
				bad = TRUE
				break
	return bad && falls_on(T, storey)

// ---- a bank -----------------------------------------------------------------------------------------

/datum/fog_bank
	var/datum/evil_fog/kind
	var/turf/middle
	var/way
	/// How many tiles it still has to go.
	var/left
	var/list/obj/effect/evil_fog/puffs = list()
	/// Whoever is in it -> how many beats so far.
	var/list/caught = list()

/datum/fog_bank/New(datum/evil_fog/kind, turf/start, way, left)
	src.kind = kind
	src.way = way
	src.left = left
	middle = start
	for(var/i in 1 to FOG_PUFFS)
		// Spread evenly from the middle out, each a little off its place, so that no pattern shows.
		var/angle = i * 137.5 + rand(-20, 20)
		var/out = FOG_WIDE * sqrt((i - 0.5) / FOG_PUFFS)
		puffs += new /obj/effect/evil_fog(start, src, round(cos(angle) * out, 1), round(sin(angle) * out * 0.8, 1))

/datum/fog_bank/Destroy(force)
	QDEL_LIST(puffs)
	caught = null
	middle = null
	GLOB.fortress?.fog_banks -= src
	return ..()

/// A step on, and what the fog does on the way. The bank goes once it has thinned out at the end.
/datum/fog_bank/proc/drift()
	left--
	var/turf/next = get_step(middle, way)
	if(left > 0 && next)
		middle = next
	else
		left = min(left, 0)
	var/seen = FALSE
	for(var/obj/effect/evil_fog/puff as anything in puffs)
		if(puff.drift(way, left <= 0 || !next))
			seen = TRUE
	if(left <= 0 && !seen)
		tell_dwarves(span_notice("The [kind.name] has gone."))
		qdel(src)
		return
	reach_out()

/// Does to everybody in the fog what it does.
/datum/fog_bank/proc/reach_out()
	var/strength = embark_site().evil_strength()
	var/list/still = list()
	for(var/mob/living/L as anything in GLOB.mob_living_list)
		if(QDELETED(L) || L.z != middle.z || !isturf(L.loc) || get_dist(L, middle) > FOG_WIDE + 2 || !holds(L))
			continue
		if(L.stat == DEAD)
			if(istype(kind, /datum/evil_fog/withering))
				L.rise_from_death()
			continue
		if(evil_weather_spares(L))
			continue
		still[L] = caught[L] + 1
		if(!caught[L])
			to_chat(L, span_userdanger(kind.felt))
			SEND_SIGNAL(L, COMSIG_ADD_MOOD_EVENT, "fog", /datum/mood_event/fog)
		kind.touches(L, strength, still[L])
	caught = still

/// TRUE when thing is in the fog: out under the sky, with a puff beside it.
/datum/fog_bank/proc/holds(atom/movable/thing)
	var/storey = storey_of(thing)
	for(var/obj/effect/evil_fog/puff as anything in puffs)
		if(puff.alpha >= FOG_THICK && puff.storey == storey && get_dist(puff, thing) <= 1)
			return falls_on(thing, storey)
	return FALSE

/// The storey somebody would stand on under the open sky at T, or null where none can.
/proc/open_ground_storey(turf/T)
	if(!T)
		return null
	. = isclosedturf(T) ? null : 0
	if(!storey_map())
		return
	for(var/key in T.storey_pieces)
		var/storey = text2num(key)
		if(storey > . && storey_floor_at(T, storey))
			. = storey

/// One puff of a bank. The pictures are drawn by tools/sprites/create_evil.py.
/obj/effect/evil_fog
	name = "fog"
	icon = 'dwarfs/icons/effects/evil_fog.dmi'
	icon_state = "puff1"
	pixel_x = -64
	pixel_y = -64
	alpha = 0
	anchored = TRUE
	layer = ABOVE_ALL_MOB_LAYER
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	world_save_tracked = FALSE
	var/datum/fog_bank/bank
	/// Its place in the bank, from the middle.
	var/across = 0
	var/up = 0

/obj/effect/evil_fog/Initialize(mapload, datum/fog_bank/bank, across, up)
	. = ..()
	if(!bank)
		return INITIALIZE_HINT_QDEL
	src.bank = bank
	src.across = across
	src.up = up
	name = bank.kind.name
	color = bank.kind.colour
	icon_state = "puff[rand(1, 4)]"
	pixel_x += rand(-10, 10)
	pixel_y += rand(-10, 10)
	var/turf/T = place()
	if(T)
		forceMove(T)
	settle()

/obj/effect/evil_fog/Destroy(force)
	bank = null
	return ..()

/// The tile it belongs on now, or null past the edge of the map.
/obj/effect/evil_fog/proc/place()
	var/turf/middle = bank.middle
	return locate(middle.x + across, middle.y + up, middle.z)

/// Lies down on the storey that is open to the sky here. Returns FALSE where there is none.
/obj/effect/evil_fog/proc/settle()
	var/ground = open_ground_storey(loc)
	if(isnull(ground))
		return FALSE
	if(storey != ground)
		if(alpha)
			return FALSE // it thins out first, so nobody sees it jump
		set_storey(ground)
	return falls_on(src, ground)

/// Goes along with the bank. ending: it thins out for good. Returns TRUE while there is something of it to see.
/obj/effect/evil_fog/proc/drift(way, ending)
	var/turf/T = place()
	if(T && T != loc)
		if(get_dist(T, loc) <= 1)
			var/on = storey
			shoved_to(T, FOG_STEP)
			set_storey(on)
		else
			alpha = 0
			forceMove(T)
	var/shown = T && settle() && !ending
	var/wanted = clamp(alpha + (shown ? FOG_FADE : -FOG_FADE), 0, FOG_ALPHA)
	if(wanted != alpha)
		animate(src, alpha = wanted, time = FOG_STEP)
	return wanted > 0

/obj/effect/evil_fog/ex_act(severity, target)
	return

#undef FOG_REST_LEAST
#undef FOG_REST_MOST
#undef FOG_FIRST_LEAST
#undef FOG_FIRST_MOST
#undef FOG_STEP
#undef FOG_START
#undef FOG_PAST
#undef FOG_PUFFS
#undef FOG_WIDE
#undef FOG_ALPHA
#undef FOG_FADE
#undef FOG_THICK
#undef FOG_SHUN
