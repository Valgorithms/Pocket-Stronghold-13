// Where the fish are. After Dwarf Fortress, every stretch of water holds only so many, and what is fished out comes back
// with the next season.
//
// The water is parted into squares of FISHING_SPOT_SIZE tiles on each storey. A spot is made when somebody first
// fishes there and forgotten with the season, so nothing swims about where nobody looks. Everyone at a spot
// sees the same fish. How many are left is saved with the fortress.

#define FISHING_SPOT_SIZE 12
/// The most fish a spot can hold, and the water tiles one fish needs.
#define FISHING_SPOT_MOST 12
#define FISHING_WATER_PER_FISH 3
/// How many of them can be seen at a time.
#define FISHING_SEEN 5
/// The weight from which a catch is worth writing down as the fortress's biggest.
#define FISH_RECORD_FROM 3
/// The chance in percent that something lies on the bottom, once a season.
#define FISHING_SUNKEN_CHANCE 20

/datum/fishing_spot
	/// Cave water, or else water under the sky.
	var/cave = FALSE
	/// How many fish are left until the season changes, those in sight included.
	var/left = 0
	/// The fish in sight: number = list("kind" = /datum/fish_kind, "kilos").
	var/list/seen = list()
	var/static/next_fish = 1
	/// Something lies on the bottom that a hook could bring up.
	var/sunken = FALSE

/datum/fishing_spot/New(cave, left, sunken)
	src.cave = cave
	src.left = left
	src.sunken = sunken
	fill()

/// Lets fish swim into sight while there are any left.
/datum/fishing_spot/proc/fill()
	while(length(seen) < min(left, FISHING_SEEN))
		var/datum/fish_kind/kind = pick_fish_kind(cave)
		seen["[next_fish++]"] = list("kind" = kind, "kilos" = kind.new_weight())

/// Takes a fish out of the water. Returns it as list("kind", "kilos"), or null when it is gone already.
/datum/fishing_spot/proc/take(number)
	var/list/fish = seen[number]
	if(!fish)
		return
	seen -= number
	left--
	fill()
	return fish

/datum/fortress_state
	/// "z:storey:x:y" = /datum/fishing_spot, for this season.
	var/list/fishing_spots = list()
	/// The season they are for, counted from the fortress's first.
	var/fishing_season
	/// The biggest fish anybody caught here: list("name" of the dwarf, "fish", "kilos").
	var/list/biggest_fish

/// TRUE when there is open water to fish in at T on storey.
/proc/fishable(turf/T, storey)
	if(!T)
		return FALSE
	if(STOREY_IS_ROCK(storey))
		var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
		return D?.fluid == "water"
	var/turf/open/water/W = T
	return !storey && istype(W) && !W.frozen

/// The fishing spot at T on storey, made if nobody fished there this season, or null without water.
/datum/fortress_state/proc/fishing_spot_at(turf/T, storey)
	RETURN_TYPE(/datum/fishing_spot)
	if(!fishable(T, storey))
		return
	var/season = (calendar_year() - 1) * 4 + calendar_season()
	if(fishing_season != season)
		fishing_season = season
		fishing_spots = list()
	var/column = round((T.x - 1) / FISHING_SPOT_SIZE)
	var/row = round((T.y - 1) / FISHING_SPOT_SIZE)
	var/key = "[T.z]:[storey]:[column]:[row]"
	if(!fishing_spots[key])
		var/water = 0
		for(var/turf/other as anything in block(locate(column * FISHING_SPOT_SIZE + 1, row * FISHING_SPOT_SIZE + 1, T.z), locate(min((column + 1) * FISHING_SPOT_SIZE, world.maxx), min((row + 1) * FISHING_SPOT_SIZE, world.maxy), T.z)))
			if(fishable(other, storey))
				water++
		var/most = clamp(round(water / FISHING_WATER_PER_FISH), 1, FISHING_SPOT_MOST)
		var/cave = STOREY_IS_ROCK(storey) || is_underground(T)
		fishing_spots[key] = new /datum/fishing_spot(cave, most, prob(FISHING_SUNKEN_CHANCE))
	return fishing_spots[key]

/// Notes a catch that beats all before it.
/datum/fortress_state/proc/note_catch(mob/user, obj/item/food/fish/fish)
	if(fish.kilos < FISH_RECORD_FROM || fish.kilos <= biggest_fish?["kilos"])
		return FALSE
	biggest_fish = list("name" = user.real_name, "fish" = fish.name, "kilos" = fish.kilos)
	var/text = "[user.real_name] caught \a [fish.name] of [fish.kilos] kg, the biggest fish the fortress has seen."
	add_chronicle(text)
	tell_dwarves(span_notice(text))
	return TRUE

/datum/fortress_state/proc/fishing_save_record(list/record)
	var/list/left = list()
	for(var/key in fishing_spots)
		var/datum/fishing_spot/spot = fishing_spots[key]
		left[key] = list(spot.left, spot.cave, spot.sunken)
	record["fishing"] = list("season" = fishing_season, "left" = left, "biggest" = biggest_fish)
	return record

/datum/fortress_state/proc/fishing_load_record(list/record)
	fishing_spots = list()
	fishing_season = null
	biggest_fish = null
	var/list/saved = record["fishing"]
	if(!islist(saved))
		return
	if(isnum(saved["season"]))
		fishing_season = saved["season"]
	var/list/left = saved["left"]
	for(var/key in left)
		var/list/entry = left[key]
		if(islist(entry) && length(entry) == 3 && isnum(entry[1]))
			fishing_spots[key] = new /datum/fishing_spot(!!entry[2], clamp(entry[1], 0, FISHING_SPOT_MOST), !!entry[3])
	var/list/biggest = saved["biggest"]
	if(islist(biggest) && istext(biggest["name"]) && istext(biggest["fish"]) && isnum(biggest["kilos"]))
		biggest_fish = biggest

#undef FISH_RECORD_FROM
#undef FISHING_SPOT_SIZE
#undef FISHING_SPOT_MOST
#undef FISHING_WATER_PER_FISH
#undef FISHING_SEEN
#undef FISHING_SUNKEN_CHANCE
