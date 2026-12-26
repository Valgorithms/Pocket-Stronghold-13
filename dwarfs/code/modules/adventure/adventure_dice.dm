// Dice of a place's own, for the lie of its streets, caves and walls (Adventure Mode).
//
// The land of a world tile comes back the same from its seed, and so does what stands on
// it: everything about how a place is laid out is rolled here and never with prob() or
// pick(), so two towns differ and one town is always itself. The generator is Wichmann
// and Hill's: its products stay under 2^24, where BYOND's numbers are still whole.

/datum/adventure_dice
	var/first
	var/second
	var/third

/// Dice for the thing called what, at x, y of the world grown from seed.
/datum/adventure_dice/New(seed, x = 0, y = 0, what = "")
	var/mix = 0
	for(var/i in 1 to length(what))
		mix = (mix * 31 + text2ascii(what, i)) % 30000
	seed = abs(round(seed))
	first = 1 + ((seed % 30268) * 211 + x * 1009 + mix) % 30268
	second = 1 + ((seed % 30306) * 97 + y * 1013) % 30306
	third = 1 + ((seed % 9973) * 641 + x * 997 + y * 619 + mix) % 30322
	// Seeds that lie side by side start alike.
	for(var/i in 1 to 12)
		unit()

/// The next number from 0 up to, not including, 1.
/datum/adventure_dice/proc/unit()
	first = (171 * first) % 30269
	second = (172 * second) % 30307
	third = (170 * third) % 30323
	. = first / 30269 + second / 30307 + third / 30323
	return . - round(.)

/// A whole number from low to high.
/datum/adventure_dice/proc/between(low, high)
	return low + round(unit() * (high - low + 1))

/datum/adventure_dice/proc/chance(percent)
	return unit() * 100 < percent

/datum/adventure_dice/proc/choose(list/things)
	return length(things) ? things[between(1, length(things))] : null

/// A copy of things in another order.
/datum/adventure_dice/proc/mixed(list/things)
	RETURN_TYPE(/list)
	. = things.Copy()
	for(var/i in length(.) to 2 step -1)
		var/other = between(1, i)
		var/kept = .[i]
		.[i] = .[other]
		.[other] = kept

/// The dice for what of the place an adventure is in. The same on every visit.
/datum/adventure_state/proc/place_dice(what)
	return new /datum/adventure_dice(world_seed(), isnum(place["x"]) ? place["x"] : centre.x, isnum(place["y"]) ? place["y"] : centre.y, "[place["kind"]] [what]")
