// The fishing rod, and fishing with it: in the window that shows the pond from the side (tgui _Angling), or by
// sitting and waiting, which is what dwarves without a player do.
//
// The window plays the part that needs quick hands, and the game keeps the fish. It says which fish there are, lets
// one be hooked only while the line is out, and gives it up only after as long as its strength takes at the least. Nobody
// gets more out of a pond than lives in it (fishing_spots.dm).

/// How long somebody who sits and waits needs for one try, before their skill.
#define FISHING_WAIT_TIME (18 SECONDS)
/// The chance in percent that a try ends with a fish: for the worst fisher, and more for each level above it.
#define FISHING_WAIT_CHANCE 40
#define FISHING_WAIT_CHANCE_LEVEL 5
/// How long a line is out at least before a fish can be on it.
#define FISHING_SINK_TIME (0.8 SECONDS)
/// The shortest fight with the weakest fish, and what is added for the strongest.
#define FISHING_FIGHT_TIME (1.2 SECONDS)
#define FISHING_FIGHT_TIME_STRONG (2 SECONDS)

/obj/item/fishing_rod
	name = "fishing rod"
	desc = "A stick with a line and a hook. Use it on open water, in a pond or in a cave."
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "fishing_rod"
	inhand_icon_state = "fishing_rod"
	lefthand_file = 'dwarfs/icons/mob/inhand/fishing_left.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/fishing_right.dmi'
	slot_flags = ITEM_SLOT_BACK | ITEM_SLOT_SUITSTORE
	w_class = WEIGHT_CLASS_BULKY
	force = 3
	throwforce = 3
	atck_type = BLUNT
	attack_verb_continuous = list("whips", "pokes")
	attack_verb_simple = list("whip", "poke")
	materials = /datum/material/wood/pine/treated
	/// The fishing going on with it.
	var/tmp/datum/angling/angling

/obj/item/fishing_rod/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/fishing_rod/get_fuel()
	return 10

/obj/item/fishing_rod/Destroy()
	QDEL_NULL(angling)
	return ..()

/obj/item/fishing_rod/dropped(mob/user, silent = FALSE)
	. = ..()
	QDEL_NULL(angling)

/datum/crafter_recipe/carpenter_recipe/fishing_rod
	name = "fishing rod"
	reqs = list(/obj/item/stick = 2, /obj/item/stack/sheet/string = 1)
	result = /obj/item/fishing_rod

/// user fishes in the water at T on storey. Returns FALSE when that can't be done.
/obj/item/fishing_rod/proc/fish(mob/living/carbon/human/user, turf/T, storey)
	if(!ishuman(user) || !fishable(T, storey))
		return FALSE
	if(!angling || angling.water != T || angling.storey != storey || !angling.goes_on(user))
		QDEL_NULL(angling)
		angling = new(user, src, T, storey)
	user.face_atom(T)
	angling.ui_interact(user)
	return TRUE

/// Fishing with one rod in one place, for as long as the fisher stands there.
/datum/angling
	var/mob/living/carbon/human/fisher
	var/obj/item/fishing_rod/rod
	var/turf/water
	var/storey = 0
	/// Where the fisher stands.
	var/turf/stand
	/// When the line went out, or null while it is in.
	var/line_out
	/// The number of the fish on the hook, and since when.
	var/hooked
	var/hooked_at = 0
	/// Sitting and waiting for a bite, with nobody at the window.
	var/waiting = FALSE
	/// What came of it last, for the window: list("number", "text", "picture" = the fish's name or null).
	var/list/news
	var/news_count = 0

/datum/angling/New(mob/living/carbon/human/fisher, obj/item/fishing_rod/rod, turf/water, storey)
	src.fisher = fisher
	src.rod = rod
	src.water = water
	src.storey = storey
	stand = get_turf(fisher)

/datum/angling/Destroy()
	SStgui.close_uis(src)
	if(rod?.angling == src)
		rod.angling = null
	fisher = null
	rod = null
	water = null
	stand = null
	return ..()

/// TRUE while user can go on fishing here.
/datum/angling/proc/goes_on(mob/user)
	return !QDELETED(src) && !QDELETED(rod) && user == fisher && !QDELETED(fisher) && fisher.stat == CONSCIOUS && !fisher.incapacitated() && fisher.is_holding(rod) && fisher.loc == stand && fisher.Adjacent(water) && storey_of(fisher) == storey && fishable(water, storey)

/datum/angling/proc/spot()
	RETURN_TYPE(/datum/fishing_spot)
	return GLOB.fortress?.fishing_spot_at(water, storey)

/datum/angling/proc/tell(text, picture)
	news = list("number" = ++news_count, "text" = text, "picture" = picture)
	to_chat(fisher, span_notice(text))

/// The hook goes into the water.
/datum/angling/proc/cast_line()
	if(line_out || hooked || waiting)
		return FALSE
	line_out = world.time
	fisher.face_atom(water)
	fisher.limb_work_for("fish", 30 SECONDS)
	playsound(water, 'sound/effects/slosh.ogg', 20, TRUE)
	return TRUE

/// The line comes back with nothing on it.
/datum/angling/proc/line_in()
	line_out = null
	hooked = null

/// The fish of this number is on the hook.
/datum/angling/proc/hook(number)
	if(!line_out || hooked || world.time < line_out + FISHING_SINK_TIME || !spot()?.seen[number])
		return FALSE
	hooked = number
	hooked_at = world.time
	fisher.limb_work_for("fish", 30 SECONDS)
	playsound(water, 'sound/effects/bubbles.ogg', 25, TRUE)
	return TRUE

/// How long the fight with a fish takes at the least.
/datum/angling/proc/shortest_fight(list/fish)
	var/datum/fish_kind/kind = fish["kind"]
	return FISHING_FIGHT_TIME + FISHING_FIGHT_TIME_STRONG * kind.strength

/// The fish on the hook comes ashore. Returns it, or null.
/datum/angling/proc/land()
	RETURN_TYPE(/obj/item/food/fish)
	var/list/fish = hooked && spot()?.seen[hooked]
	if(hooked && !fish)
		tell("Somebody else landed that fish first.")
		line_in()
		return
	if(!fish || world.time < hooked_at + shortest_fight(fish))
		return
	spot().take(hooked)
	line_in()
	return bring_ashore(fish)

/// Makes the fish an item beside the fisher.
/datum/angling/proc/bring_ashore(list/fish)
	RETURN_TYPE(/obj/item/food/fish)
	var/datum/fish_kind/kind = fish["kind"]
	var/obj/item/food/fish/caught = storey_new(kind.item, stand, storey)
	caught.kilos = fish["kilos"]
	playsound(water, 'sound/effects/slosh.ogg', 35, TRUE)
	tell("You caught \a [caught.name] of [caught.kilos] kg.", caught.icon_state)
	fisher.visible_message(span_notice("[fisher] lands \a [caught.name]."), ignored_mobs = fisher)
	fisher.adjust_experience(/datum/skill/fishing, round(8 + kind.strength * 14 + min(caught.kilos, 10)))
	record_created_wealth(caught)
	GLOB.fortress?.count_workshop_orders(caught)
	GLOB.fortress?.note_catch(fisher, caught)
	return caught

/// What lies on the bottom comes up on the hook. Returns it, or null.
/datum/angling/proc/raise_sunken()
	var/datum/fishing_spot/spot = spot()
	if(!line_out || hooked || !spot?.sunken || world.time < line_out + FISHING_SINK_TIME * 2)
		return
	spot.sunken = FALSE
	line_in()
	var/static/list/finds = list(
		/obj/item/clothing/shoes/boots = 30,
		/obj/item/reagent_containers/glass/cup/metal = 25,
		/obj/item/stack/ore/gem/ruby = 8,
		/obj/item/stack/ore/gem/sapphire = 8,
		/obj/item/kitchen/knife = 15,
		/obj/item/restraints/handcuffs = 10)
	var/obj/item/find = storey_new(pickweight(finds), stand, storey)
	playsound(water, 'sound/effects/slosh.ogg', 35, TRUE)
	tell("Your hook brings up \a [find] from the bottom.")
	fisher.adjust_experience(/datum/skill/fishing, 10)
	return find

/// The fisher sits and waits for one bite. Returns the fish, or null.
/datum/angling/proc/wait_for_bite()
	RETURN_TYPE(/obj/item/food/fish)
	if(waiting || line_out || !goes_on(fisher) || !length(spot()?.seen))
		return
	waiting = TRUE
	fisher.limb_work_as("fish")
	playsound(water, 'sound/effects/slosh.ogg', 20, TRUE)
	var/done = do_after(fisher, FISHING_WAIT_TIME * fisher.get_skill_modifier(/datum/skill/fishing, SKILL_SPEED_MODIFIER), water)
	if(QDELETED(src))
		return
	waiting = FALSE
	var/datum/fishing_spot/spot = goes_on(fisher) && spot()
	if(!done || !spot)
		return
	var/level = fisher.get_skill_level(/datum/skill/fishing)
	fisher.adjust_experience(/datum/skill/fishing, 3)
	if(!length(spot.seen) || !prob(FISHING_WAIT_CHANCE + level * FISHING_WAIT_CHANCE_LEVEL))
		tell("Nothing bit.")
		return
	// The strong ones mostly get off the hook of somebody who can't hold them.
	var/list/chances = list()
	for(var/number in spot.seen)
		var/datum/fish_kind/kind = spot.seen[number]["kind"]
		chances[number] = max(round(100 * (1 - kind.strength * (1 - level / 12))), 1)
	return bring_ashore(spot.take(pickweight(chances)))

/// Waits for one bite after another until the fisher moves, stops or the water is empty.
/datum/angling/proc/keep_waiting()
	do
		var/before = news_count
		wait_for_bite()
		if(QDELETED(src) || before == news_count)
			return
	while(length(spot()?.seen))

// ---- the window --------------------------------------------------------------------------

/datum/angling/ui_state(mob/user)
	return GLOB.always_state

/datum/angling/ui_status(mob/user, datum/ui_state/state)
	return goes_on(user) ? UI_INTERACTIVE : UI_CLOSE

/datum/angling/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(user, src, "_Angling", "Fishing")
		ui.open()

/datum/angling/ui_close(mob/user)
	// Somebody who sits and waits may do so without the window.
	if(!waiting && !QDELETED(src))
		qdel(src)

/datum/angling/ui_data(mob/user)
	var/datum/fishing_spot/spot = spot()
	var/list/fish = list()
	for(var/number in spot?.seen)
		var/list/one = spot.seen[number]
		var/datum/fish_kind/kind = one["kind"]
		fish += list(list(
			"id" = number,
			"kind" = initial(kind.item.icon_state),
			"name" = initial(kind.item.name),
			"kilos" = one["kilos"],
			"size" = clamp((one["kilos"] / 22) ** 0.35, 0.2, 1),
			"depth" = kind.depth,
			"strength" = kind.strength,
			"wary" = kind.wary,
			"fight" = shortest_fight(one) / (1 SECONDS)))
	var/list/biggest = GLOB.fortress?.biggest_fish
	return list(
		"cave" = spot?.cave,
		"fish" = fish,
		"left" = spot?.left,
		"sunken" = spot?.sunken,
		"line_out" = !!line_out,
		"hooked" = hooked,
		"waiting" = waiting,
		"skill" = (fisher.get_skill_level(/datum/skill/fishing) - 1) / 10,
		"news" = news,
		"biggest" = biggest && "[biggest["fish"]], [biggest["kilos"]] kg, by [biggest["name"]]")

/datum/angling/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(. || !goes_on(ui.user))
		return
	switch(action)
		if("cast")
			return cast_line()
		if("hook")
			return istext(params["id"]) && hook(params["id"])
		if("land")
			land()
			return TRUE
		if("sunken")
			raise_sunken()
			return TRUE
		if("line_in")
			line_in()
			return TRUE
		if("wait")
			line_in()
			INVOKE_ASYNC(src, PROC_REF(keep_waiting))
			return TRUE

#undef FISHING_WAIT_TIME
#undef FISHING_WAIT_CHANCE
#undef FISHING_WAIT_CHANCE_LEVEL
#undef FISHING_SINK_TIME
#undef FISHING_FIGHT_TIME
#undef FISHING_FIGHT_TIME_STRONG
