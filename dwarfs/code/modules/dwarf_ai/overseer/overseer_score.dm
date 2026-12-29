// How well the fortress does, as Ada's prosperity score does it for one settler in Civ13: five sides of
// its life from 0 to 100, multiplied together, so that a strong side can't make up for a weak one.
//
// - living: food and drink for everybody, health and calm;
// - home: beds, halls, temples, a hospital;
// - craft: workshops that stand;
// - wealth: what was made and traded, against what the next title asks for;
// - defence: soldiers who are armed and trained.
//
// The weakest side says what to do next. The coordinator (overseer_model.dm) reads it too.

/// What a side that is worth nothing counts as: nothing at all would hide every other gain.
#define SCORE_FLOOR 0.05
/// Meals and drinks for one dwarf that count as enough.
#define SCORE_MEALS 6
#define SCORE_DRINKS 3

/// Side = how much it counts.
/proc/fortress_score_sides()
	var/static/list/sides = list("living" = 3, "home" = 2, "craft" = 2, "wealth" = 2, "defence" = 1)
	return sides

/// The score from 0 to 100 of these sides, each 0 to 100.
/proc/fortress_score_of(list/sides)
	var/total = 0
	var/weights = 0
	var/list/counts = fortress_score_sides()
	for(var/side in counts)
		total += counts[side] * log(max(sides[side] / 100, SCORE_FLOOR))
		weights += counts[side]
	return round(100 * (2.718282 ** (total / weights)), 1)

/// The side that holds the fortress back most.
/proc/fortress_weakest_side(list/sides)
	for(var/side in fortress_score_sides())
		if(!. || sides[side] < sides[.])
			. = side

/// Every side of the fortress now, 0 to 100. take_stock() comes first.
/datum/overseer/proc/score_sides()
	var/datum/fortress_state/fort = GLOB.fortress
	var/heads = 0
	var/health = 0
	var/calm = 0
	var/armed = 0
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD || H.marching)
			continue
		heads++
		health += clamp(H.health / max(H.maxHealth, 1), 0, 1)
		calm += 1 - dwarf_stress(H) / 100
		if(fort.squad_of(H))
			armed += dwarf_ai_weapon(H) ? 1 : 0.3
	. = list("living" = 0, "home" = 0, "craft" = 0, "wealth" = 0, "defence" = 0)
	if(!heads)
		return
	var/food = min(1, stocks["food"] / (heads * SCORE_MEALS))
	var/drink = min(1, stocks["drink"] / (heads * SCORE_DRINKS))
	.["living"] = round(100 * (food * 0.4 + drink * 0.2 + health / heads * 0.2 + calm / heads * 0.2), 1)
	var/comforts = 0
	for(var/id in list("hall", "temple", "larder", "hospital", "tomb"))
		comforts += count_done(id) ? 0.2 : 0
	.["home"] = round(100 * (min(1, beds() / heads) * 0.6 + comforts * 0.4), 1)
	var/shops = 0
	var/list/kinds = list("workshop", "smithy", "kitchen", "crafts", "tailor", "farm")
	for(var/id in kinds)
		shops += count_done(id) ? 1 : 0
	.["craft"] = round(100 * shops / length(kinds), 1)
	var/list/needs = fort.title_needs()
	var/list/next = needs[min(fort.title + 1, length(needs))]
	var/scale = fort.title_scale()
	// What was earned counts too, so a new title does not look like a loss.
	var/progress = min(1, fort.created_wealth / max(next[2] * scale, 1)) * 0.7 + min(1, fort.exported_wealth / max(next[3] * scale, 1)) * 0.3
	.["wealth"] = round(min(100, 100 * (fort.title - 1 + progress) / 3), 1)
	.["defence"] = round(100 * min(1, armed / max(1, heads / 4)), 1)

/// Finished rooms of plan id.
/datum/overseer/proc/count_done(id)
	. = 0
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.plan == id && room.stage == OVERSEER_DONE)
			.++

/// Beds that stand in the fortress.
/datum/overseer/proc/beds()
	. = 0
	for(var/datum/overseer_room/room as anything in rooms)
		for(var/list/thing in overseer_plans()[room.plan]["things"])
			if(thing[1] == /obj/structure/blueprint/bed && storey_locate_at(/obj/structure/bed, room_spot(room, thing[2], thing[3]), room.storey))
				.++

/// What the Labour page shows of Ada's work.
/datum/overseer/proc/page_data()
	var/list/sides = score_sides()
	var/list/begun = list()
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.stage != OVERSEER_DONE)
			begun += overseer_plans()[room.plan]["name"]
	return list(
		"on" = !!enabled,
		"score" = fortress_score_of(sides),
		"weakest" = fortress_weakest_side(sides),
		"begun" = begun,
		"finished" = rooms_done(),
		"advice" = last_advice,
		"why" = last_reason || "")

#undef SCORE_FLOOR
#undef SCORE_MEALS
#undef SCORE_DRINKS
