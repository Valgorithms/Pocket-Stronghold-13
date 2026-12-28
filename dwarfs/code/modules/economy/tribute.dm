// Tribute by demand (NPC economy step E5), after Dwarf Fortress's tribute caravans.
//
// The fortress's leader can demand tribute from a foreign trade partner in the trade
// depot's Partners tab, once a year for each. The civilization weighs the fortress's
// strength (fortress_strength(): armed dwarves, double for uniformed soldiers, and
// the fortress's title) against its
// own (tribute_needed(): its population, and how far away it is):
// - Stronger: it agrees. Every year after, in its season, it sends its caravan's goods
//   to the trade depot as tribute instead of trading, whatever the fortress is worth.
//   Each tribute costs TRIBUTE_YEARLY_COST of relations, so a tributary grows bitter
//   and in the end breaks off ties (war), which ends the tribute. The leader can
//   release it, which gives back TRIBUTE_RELEASE_GIFT of relations.
// - Weaker: it refuses and is insulted, costing TRIBUTE_REFUSED_COST of relations.
//
// From the depot the demand goes with a messenger. A squad can carry it instead (missions.dm), and
// then its soldiers at the gates count.

#define TRIBUTE_PER_ARMED 10
#define TRIBUTE_PER_TITLE 10
#define TRIBUTE_BASE 20
#define TRIBUTE_PER_REGION 2
#define TRIBUTE_DEFAULT_POPULATION 200
#define TRIBUTE_AGREED_COST 10
#define TRIBUTE_YEARLY_COST 5
#define TRIBUTE_REFUSED_COST 30
#define TRIBUTE_RELEASE_GIFT 10

/datum/fortress_state
	/// Civilizations that pay the fortress tribute.
	var/list/civ_tribute = list()
	/// Civilization name to the caravan_minutes when tribute was last demanded of it.
	var/list/tribute_demands = list()

/// A dwarf holding or wearing a melee or ranged weapon.
/proc/dwarf_is_armed(mob/living/carbon/human/H)
	for(var/obj/item/I in H.held_items)
		if(trade_category(I) == "weapons" || istype(I, /obj/item/gun/bow) || istype(I, /obj/item/gun/crossbow))
			return TRUE
	for(var/obj/item/I in H.get_equipped_items(TRUE))
		if(trade_category(I) == "weapons" || istype(I, /obj/item/gun/bow) || istype(I, /obj/item/gun/crossbow))
			return TRUE
	return FALSE

/// How strong the fortress looks to a civilization weighing a tribute demand.
/datum/fortress_state/proc/fortress_strength()
	. = title * TRIBUTE_PER_TITLE
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD && dwarf_is_armed(H))
			. += TRIBUTE_PER_ARMED
			// A soldier in full uniform counts double (squads.dm).
			if(is_ready_soldier(H))
				. += TRIBUTE_PER_ARMED

/// The strength a trade partner gives in to.
/datum/fortress_state/proc/tribute_needed(list/trader)
	var/population = isnum(trader["population"]) ? trader["population"] : TRIBUTE_DEFAULT_POPULATION
	return TRIBUTE_BASE + round(population / 10) + TRIBUTE_PER_REGION * trader["distance"]

/// Why tribute cannot be demanded of a trade partner now, or null.
/datum/fortress_state/proc/tribute_refusal(list/trader)
	var/civ = trader["civ"]
	if(civ in civ_tribute)
		return "already pays tribute"
	if(civ in civ_wars)
		return "at war with the fortress"
	if(isnum(tribute_demands[civ]) && caravan_minutes < tribute_demands[civ] + CARAVAN_YEAR_MINUTES)
		return "was asked for tribute this year"
	return null

/// The leader demands tribute of a trade partner.
/// trader is the partner's entry from the site's "traders" (tests pass their own).
/datum/fortress_state/proc/demand_tribute(mob/user, civ, list/trader = fortress_trader(civ))
	if(!trader || trader["civ"] != civ || !user || !is_leader(user))
		return FALSE
	var/refusal = tribute_refusal(trader)
	if(refusal)
		to_chat(user, span_warning("[civ] [refusal]."))
		return FALSE
	answer_tribute(trader, user.real_name, fortress_strength())
	log_game("Tribute demand by [key_name(user)] of [civ]: [(civ in civ_tribute) ? "agreed" : "refused"].")
	return TRUE

/// trader weighs a demand made by whoever is called demander against strength. Returns TRUE when it gives in.
/datum/fortress_state/proc/answer_tribute(list/trader, demander, strength)
	var/civ = trader["civ"]
	tribute_demands[civ] = caravan_minutes
	var/text
	if(strength >= tribute_needed(trader))
		civ_tribute |= civ
		change_civ_relations(civ, -TRIBUTE_AGREED_COST)
		text = "[civ] gave in to [demander]'s demand and will send tribute every year."
		add_chronicle(text)
		tell_dwarves(span_boldnotice(text))
	else
		change_civ_relations(civ, -TRIBUTE_REFUSED_COST)
		text = "[civ] laughed at [demander]'s demand for tribute and was insulted."
		add_chronicle(text)
		tell_dwarves(span_warning(text))
	return (civ in civ_tribute)

/// The leader releases a tributary.
/datum/fortress_state/proc/release_tribute(mob/user, civ)
	if(!user || !is_leader(user) || !(civ in civ_tribute))
		return FALSE
	civ_tribute -= civ
	change_civ_relations(civ, TRIBUTE_RELEASE_GIFT)
	var/text = "[user.real_name] released [civ] from paying tribute."
	add_chronicle(text)
	tell_dwarves(span_notice(text))
	return TRUE

/// A tributary's yearly tribute: its caravan's goods, left at the trade depot.
/// Returns the worth delivered.
/datum/fortress_state/proc/deliver_tribute(list/trader)
	var/civ = trader["civ"]
	var/obj/structure/trade_depot/D = fortress_trade_depot()
	if(!D)
		var/missing = "Tribute from [civ] came, found no trade depot and turned back."
		add_chronicle(missing)
		tell_dwarves(span_warning(missing))
		return 0
	var/turf/drop = get_turf(D)
	var/drop_storey = storey_of(D)
	var/list/stock = foreign_stock(trader)
	var/worth = 0
	var/count = 0
	for(var/id in stock)
		var/value = caravan_good_value(id) * civ_price(civ, supply_trade_category(id))
		for(var/n in 1 to stock[id])
			var/obj/item/good = embark_make_supply(id, drop)
			if(!good)
				continue
			if(drop_storey)
				good.set_storey(drop_storey)
			good.foreign_goods = civ
			worth += value
			count++
		record_civ_trade(civ, supply_trade_category(id), 0, value * stock[id])
	worth = round(worth)
	change_civ_relations(civ, -TRIBUTE_YEARLY_COST)
	var/text = "[civ] delivered its tribute of [count] goods, worth [worth], to the trade depot."
	add_chronicle(text)
	tell_dwarves(span_boldnotice(text))
	return worth

/// What the Partners tab adds for a trade partner about tribute.
/datum/fortress_state/proc/tribute_data(list/trader, leader)
	var/civ = trader["civ"]
	var/paying = (civ in civ_tribute)
	return list(
		"tribute" = paying,
		"strength" = fortress_strength(),
		"tribute_needed" = tribute_needed(trader),
		"can_demand" = leader && !tribute_refusal(trader),
		"can_release" = leader && paying)

/datum/fortress_state/proc/tribute_save_record(list/record)
	record["civ_tribute"] = civ_tribute.Copy()
	record["tribute_demands"] = tribute_demands.Copy()
	return record

/datum/fortress_state/proc/tribute_load_record(list/record)
	var/list/clean = list()
	var/list/saved = record["civ_tribute"]
	if(islist(saved))
		for(var/civ in saved)
			if(istext(civ))
				clean += civ
	civ_tribute = clean
	var/list/demands = list()
	saved = record["tribute_demands"]
	if(islist(saved))
		for(var/civ in saved)
			if(istext(civ) && isnum(saved[civ]))
				demands[civ] = saved[civ]
	tribute_demands = demands

#undef TRIBUTE_PER_ARMED
#undef TRIBUTE_PER_TITLE
#undef TRIBUTE_BASE
#undef TRIBUTE_PER_REGION
#undef TRIBUTE_DEFAULT_POPULATION
#undef TRIBUTE_AGREED_COST
#undef TRIBUTE_YEARLY_COST
#undef TRIBUTE_REFUSED_COST
#undef TRIBUTE_RELEASE_GIFT
