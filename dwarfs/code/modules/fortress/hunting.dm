// The fortress's hunting: when hunters go out, for what, and how many at once. It is ordered on the Labour page
// of the Fortress window, where the labor FORTRESS_LABOR_HUNT also says who may. What a hunter does out there is
// in dwarf_ai/dwarf_hunting.dm, how game behaves in wildlife/prey.dm.
//
// Game is a wild animal that SSwildlife owns. Tame animals, those in a pasture, those that follow somebody and
// those somebody holds never are. Bears, giant spiders and cavern crabs are left alone unless the leader says so,
// and trolls always.

/// With fewer hides and pieces of leather than this, a fortress with a tanning rack wants more.
#define HUNT_HIDES 4
/// With this many carcasses lying at home nobody goes out for more.
#define HUNT_CARCASSES 3

/datum/fortress_state
	/// HUNT_NEVER, HUNT_SHORT or HUNT_ALWAYS.
	var/hunting_mode = HUNT_SHORT
	/// Ids of hunt_kinds() that nobody hunts.
	var/list/hunting_spared = list("bear", "spider", "crab")
	/// How many hunters go out at once.
	var/hunters_most = 2
	/// What the fortress was short of when it was last looked at: "meat", "hides" or null.
	var/tmp/hunting_lacks
	/// Weak references to the dwarves out hunting, and to the carcasses hunters brought home.
	var/tmp/list/hunters = list()
	var/tmp/list/game_home = list()

/// The kinds of game, by id: "name" for the page, "path", and "fierce" for those that fight back.
/proc/hunt_kinds()
	var/static/list/kinds = list(
		"fowl" = list("name" = "chickens", "path" = /mob/living/simple_animal/chicken, "fierce" = FALSE),
		"goat" = list("name" = "goats", "path" = /mob/living/simple_animal/goat, "fierce" = FALSE),
		"sheep" = list("name" = "sheep", "path" = /mob/living/simple_animal/sheep, "fierce" = FALSE),
		"bear" = list("name" = "bears", "path" = /mob/living/simple_animal/hostile/bear, "fierce" = TRUE),
		"spider" = list("name" = "giant spiders", "path" = /mob/living/simple_animal/hostile/giant_spider, "fierce" = TRUE),
		"crab" = list("name" = "cavern crabs", "path" = /mob/living/simple_animal/hostile/retaliate/caverncrab, "fierce" = TRUE))
	return kinds

/// The id in hunt_kinds() that an animal, or a type of animal, belongs to, or null.
/proc/hunt_kind_of(animal)
	var/path = ispath(animal) ? animal : animal:type
	var/static/list/known = alist()
	var/id = known[path]
	if(isnull(id))
		id = FALSE
		var/list/kinds = hunt_kinds()
		for(var/kind in kinds)
			if(ispath(path, kinds[kind]["path"]))
				id = kind
				break
		known[path] = id
	return id || null

/// TRUE when the fortress's hunters may go for A.
/datum/fortress_state/proc/is_game(mob/living/simple_animal/A)
	if(QDELETED(A) || !istype(A) || A.stat == DEAD || !A.wild_born || !(A in SSwildlife.wild) || SSwildlife.claimed(A))
		return FALSE
	var/kind = hunt_kind_of(A)
	return kind && !(kind in hunting_spared)

/// The kinds that may be hunted on storey: by what lives there.
/datum/fortress_state/proc/game_on(z, storey)
	. = list()
	for(var/datum/wildlife_kind/K as anything in SSwildlife.kinds_for(z, storey))
		var/kind = hunt_kind_of(K.path)
		if(kind && !(kind in hunting_spared))
			. |= kind

/// TRUE when more game is wanted at home now.
/datum/fortress_state/proc/wants_game()
	if(hunting_mode == HUNT_NEVER || length(carcasses_home()) >= HUNT_CARCASSES)
		return FALSE
	return hunting_mode == HUNT_ALWAYS || !!hunting_lacks

/// The dwarves nobody plays who are out hunting.
/datum/fortress_state/proc/hunters_out()
	. = list()
	for(var/datum/weakref/ref as anything in hunters)
		var/mob/living/carbon/human/H = ref.resolve()
		if(!QDELETED(H) && H.stat != DEAD && H.hunting_trip)
			. += H

/// The carcasses hunters brought home that nobody butchered yet.
/datum/fortress_state/proc/carcasses_home()
	. = list()
	for(var/datum/weakref/ref as anything in game_home)
		var/mob/living/simple_animal/A = ref.resolve()
		if(!QDELETED(A) && A.stat == DEAD && isturf(A.loc))
			. += A

/// Every half minute: what the fortress is short of, and who is still out.
/datum/fortress_state/proc/check_hunting()
	var/list/out = list()
	for(var/mob/living/carbon/human/H as anything in hunters_out())
		out += WEAKREF(H)
	hunters = out
	var/list/carcasses = list()
	for(var/mob/living/simple_animal/A as anything in carcasses_home())
		carcasses += WEAKREF(A)
	game_home = carcasses
	hunting_lacks = hunting_mode == HUNT_SHORT ? what_game_is_for() : null

/// "meat" with fewer pieces of fresh meat than dwarves, "hides" with few of them and a rack to tan them on, or null.
/datum/fortress_state/proc/what_game_is_for()
	var/meat = 0
	for(var/obj/item/food/F in GLOB.perishable_food)
		if(!F.rotten && (istype(F, /obj/item/food/meat) || istype(F, /obj/item/food/slice/meat) || istype(F, /obj/item/food/sausage)))
			meat++
	if(meat < population())
		return "meat"
	var/hides = 0
	for(var/obj/item/stack/sheet/S in GLOB.world_items)
		if(istype(S, /obj/item/stack/sheet/animalhide) || istype(S, /obj/item/stack/sheet/leather) || istype(S, /obj/item/stack/sheet/dryhide) || istype(S, /obj/item/stack/sheet/wethide))
			hides += S.amount
			if(hides >= HUNT_HIDES)
				return null
	return length(GLOB.tanning_racks) ? "hides" : null

// ---- orders ------------------------------------------------------------------------------

/datum/fortress_state/proc/set_hunting_mode(mode)
	if(!(mode in list(HUNT_NEVER, HUNT_SHORT, HUNT_ALWAYS)))
		return FALSE
	hunting_mode = mode
	hunting_lacks = mode == HUNT_SHORT ? what_game_is_for() : null
	return TRUE

/datum/fortress_state/proc/toggle_hunting_spared(kind)
	if(!istext(kind) || !hunt_kinds()[kind])
		return FALSE
	hunting_spared ^= kind
	return TRUE

/datum/fortress_state/proc/set_hunters_most(most)
	if(!isnum(most))
		return FALSE
	hunters_most = clamp(round(most), 1, HUNTERS_MOST)
	return TRUE

/// What the Labour page shows of it.
/datum/fortress_state/proc/hunting_data()
	var/list/kind_list = list()
	var/list/kinds = hunt_kinds()
	for(var/id in kinds)
		kind_list += list(list("id" = id, "name" = capitalize(kinds[id]["name"]), "fierce" = kinds[id]["fierce"], "hunted" = !(id in hunting_spared)))
	var/list/out = list()
	for(var/mob/living/carbon/human/H as anything in hunters_out())
		out += H.real_name
	return list("mode" = hunting_mode, "kinds" = kind_list, "most" = hunters_most, "limit" = HUNTERS_MOST, "out" = out, "lacks" = hunting_lacks)

/datum/fortress_state/proc/hunting_save_record(list/record)
	record["hunting"] = list("mode" = hunting_mode, "spared" = hunting_spared.Copy(), "most" = hunters_most)

/datum/fortress_state/proc/hunting_load_record(list/record)
	var/list/saved = record["hunting"]
	if(!islist(saved))
		return // saved before there were hunters
	if(saved["mode"] in list(HUNT_NEVER, HUNT_SHORT, HUNT_ALWAYS))
		hunting_mode = saved["mode"]
	if(islist(saved["spared"]))
		hunting_spared = list()
		for(var/kind in saved["spared"])
			if(istext(kind) && hunt_kinds()[kind])
				hunting_spared |= kind
	set_hunters_most(saved["most"])

#undef HUNT_HIDES
#undef HUNT_CARCASSES
