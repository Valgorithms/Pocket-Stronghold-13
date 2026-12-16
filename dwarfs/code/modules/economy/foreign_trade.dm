// Other civilizations' caravans (NPC economy step E4, first part), after Dwarf
// Fortress's elven and human caravans.
//
// The lobby lists the peaceful civilizations within reach of a fortress on the world
// map in the slot's cfg/fortress.json as "traders" (world_gen.dm trade_partners()):
//
// "traders": [{"civ": "The Silver Groves", "race": "elf", "nearest": "Leafhome",
//              "distance": 7}, ...]   nearest first
//
// In the fortress:
// - Each comes once a year of play in its race's season (elves in spring, humans in
//   summer, other dwarves in winter), but only once the fortress is worth the trip:
//   its created and exported wealth must reach FOREIGN_WORTH_BASE plus
//   FOREIGN_WORTH_PER_REGION for every region away. A caravan already at the depot
//   makes the next one wait FOREIGN_WAIT.
// - A messenger sent from the trade depot's Partners tab brings that civilization's
//   caravan out of season, worth or not, once a year each; it takes two minutes of
//   play per region each way.
// - Races have taboos (race_refuses()): elves will not touch wood or animal goods.
//   Offering one sends the caravan away offended and costs FOREIGN_TABOO_COST of
//   relations. Every race refuses goods seized from it.
// - Seizing from a foreign caravan is a loss to its civilization. Losses of
//   FOREIGN_WAR_LOSS or more, or relations falling to nothing, mean war: that
//   civilization sends no more caravans.
// - Relations with each civilization start at 50 and move as with the home one.

#define FOREIGN_WORTH_BASE 1500
#define FOREIGN_WORTH_PER_REGION 250
#define FOREIGN_WAIT 10
#define FOREIGN_TABOO_COST 25
#define FOREIGN_WAR_LOSS 500
#define FOREIGN_KINDS 7

/datum/fortress_state
	/// Civilization name to relations, 0 to 100, for other civilizations.
	var/list/civ_relations = list()
	/// Civilization name to the worth of goods seized from it.
	var/list/civ_losses = list()
	/// Civilizations at war with the fortress.
	var/list/civ_wars = list()
	/// Civilization name to the caravan_minutes of its next caravan.
	var/list/foreign_next = list()
	/// Civilization name to the caravan_minutes when its last messenger was sent.
	var/list/messengers = list()
	/// Civilizations a messenger has called, whose next caravan comes worth or not.
	var/list/called_caravans = list()

/// Checks a "traders" list. Returns null, or what is wrong.
/proc/traders_check(list/data)
	if(!islist(data))
		return "must be a list"
	if(length(data) > 10)
		return "at most 10 trade partners"
	for(var/list/entry in data)
		if(!islist(entry))
			return "every trade partner must be an object"
		if(!istext(entry["civ"]) || !length(entry["civ"]) || length(entry["civ"]) > 64)
			return "civ must be text"
		if(!istext(entry["race"]) || length(entry["race"]) > 32)
			return "race must be text"
		if(!isnum(entry["distance"]) || entry["distance"] < 0)
			return "distance must be a number"
		if(!isnull(entry["population"]) && (!isnum(entry["population"]) || entry["population"] < 0))
			return "population must be a number"
	return null

/// The site's trade partners, or an empty list outside Fortress Mode.
/proc/fortress_traders()
	var/datum/embark_site/site = embark_site()
	return (site.from_file && islist(site.traders)) ? site.traders : list()

/proc/fortress_trader(civ)
	for(var/list/entry in fortress_traders())
		if(entry["civ"] == civ)
			return entry
	return null

/// A race's name for many of them.
/proc/race_plural(race)
	switch(race)
		if("dwarf")
			return "dwarves"
		if("elf")
			return "elves"
	return "[race]s"

/// When in the year (of CARAVAN_YEAR_MINUTES) a race's caravan comes.
/proc/race_season_offset(race)
	switch(race)
		if("elf")
			return 10
		if("human")
			return 40
	return 100

/proc/race_season_name(race)
	switch(race)
		if("elf")
			return "spring"
		if("human")
			return "summer"
	return "winter"

/// TRUE when merchants of race will not touch I.
/proc/race_refuses(race, obj/item/I)
	switch(race)
		if("elf")
			if(istype(I, /obj/item/log) || istype(I, /obj/item/stack/sheet/planks) || istype(I, /obj/item/food) || istype(I, /obj/item/cheese))
				return TRUE
			var/list/parts = islist(I.materials) ? I.materials : list(I.materials)
			for(var/part in parts)
				var/path = islist(I.materials) ? I.materials[part] : part
				if(ispath(path, /datum/material/wood))
					return TRUE
	return FALSE

/datum/fortress_state/proc/civ_relation(civ)
	return isnum(civ_relations[civ]) ? civ_relations[civ] : 50

/// Changes relations with the civilization of the caravan at the depot.
/datum/fortress_state/proc/caravan_relations_change(amount)
	if(!caravan)
		return
	if(caravan.home)
		home_relations = clamp(home_relations + amount, 0, 100)
		return
	change_civ_relations(caravan.civ_name, amount)

/datum/fortress_state/proc/change_civ_relations(civ, amount)
	civ_relations[civ] = clamp(civ_relation(civ) + amount, 0, 100)
	if(civ_relations[civ] <= 0)
		declare_war(civ)

/datum/fortress_state/proc/declare_war(civ)
	if(civ in civ_wars)
		return
	civ_wars += civ
	civ_tribute -= civ
	var/text = "[civ] has broken off all ties with the fortress. Its caravans will not come again."
	add_chronicle(text)
	tell_dwarves(span_userdanger(text))

/// The relations a caravan's civilization has with the fortress.
/datum/fortress_state/proc/caravan_relations()
	if(!caravan || caravan.home)
		return home_relations
	return civ_relation(caravan.civ_name)

/// What a trade partner's caravan must see before it makes the trip.
/datum/fortress_state/proc/foreign_worth_needed(list/trader)
	return FOREIGN_WORTH_BASE + FOREIGN_WORTH_PER_REGION * trader["distance"]

/// Why a trade partner's caravan does not come yet, or null when it may.
/datum/fortress_state/proc/foreign_refusal(list/trader, called = FALSE)
	var/civ = trader["civ"]
	if(civ in civ_wars)
		return "at war with the fortress"
	if(civ_relation(civ) < 20)
		return "too angry to trade"
	if(!called && created_wealth + exported_wealth < foreign_worth_needed(trader))
		return "waiting until the fortress is worth the trip ([foreign_worth_needed(trader)] wealth)"
	return null

/// Every half minute while no caravan is at the depot: sends any trade partner whose
/// time has come.
/datum/fortress_state/proc/check_foreign_caravans(list/traders = fortress_traders())
	for(var/list/trader in traders)
		var/civ = trader["civ"]
		if(isnull(foreign_next[civ]))
			foreign_next[civ] = race_season_offset(trader["race"])
		if(caravan_minutes < foreign_next[civ])
			continue
		if(civ in civ_tribute)
			called_caravans -= civ
			foreign_next[civ] = caravan_minutes - (caravan_minutes % CARAVAN_YEAR_MINUTES) + CARAVAN_YEAR_MINUTES + race_season_offset(trader["race"])
			deliver_tribute(trader)
			continue
		if(caravan)
			foreign_next[civ] = caravan_minutes + FOREIGN_WAIT
			continue
		var/called = (civ in called_caravans)
		called_caravans -= civ
		foreign_next[civ] = caravan_minutes - (caravan_minutes % CARAVAN_YEAR_MINUTES) + CARAVAN_YEAR_MINUTES + race_season_offset(trader["race"])
		if(foreign_refusal(trader, called))
			continue
		caravan_arrive(from = trader)

/// What a foreign caravan carries: goods its race makes.
/datum/fortress_state/proc/foreign_stock(list/trader)
	. = list()
	var/list/goods = race_goods(trader["race"])
	var/most = clamp(2 + round(civ_relation(trader["civ"]) / 25), 2, 6)
	for(var/id in shuffle(goods.Copy()))
		if(length(.) >= FOREIGN_KINDS)
			break
		.[id] = rand(1, most)

/// Supply ids (embark_supplies()) a race's caravans sell.
/proc/race_goods(race)
	var/list/all = embark_supplies()
	. = list()
	for(var/id in all)
		var/list/entry = all[id]
		var/category = entry[2]
		switch(race)
			if("elf")
				if(category == "Food and drink" || category == "Seeds")
					. += id
			if("human")
				if(category != "Seeds" || id == "seeds_cotton")
					. += id
			else
				. += id

/// Sends a messenger to a trade partner: its caravan comes as soon as the messenger
/// has been there and back. Once a year each.
/datum/fortress_state/proc/send_messenger(mob/user, civ)
	var/list/trader = fortress_trader(civ)
	if(!trader || !user || !is_leader(user))
		return FALSE
	if(isnum(messengers[civ]) && caravan_minutes < messengers[civ] + CARAVAN_YEAR_MINUTES)
		to_chat(user, span_warning("A messenger already went to [civ] this year."))
		return FALSE
	var/refusal = foreign_refusal(trader, TRUE)
	if(refusal)
		to_chat(user, span_warning("[civ] is [refusal]."))
		return FALSE
	messengers[civ] = caravan_minutes
	called_caravans |= civ
	foreign_next[civ] = caravan_minutes + trader["distance"] * 4
	var/text = "[user.real_name] sent a messenger to [civ] asking for a caravan."
	add_chronicle(text)
	tell_dwarves(span_notice("[text] It should come in about [trader["distance"] * 4] minutes of play."))
	return TRUE

/// What the depot's Partners tab shows.
/datum/fortress_state/proc/partners_data(mob/user)
	. = list()
	var/leader = user && is_leader(user)
	for(var/list/trader in fortress_traders())
		var/civ = trader["civ"]
		var/refusal = (civ in civ_tribute) ? null : foreign_refusal(trader)
		var/next = isnum(foreign_next[civ]) ? foreign_next[civ] : race_season_offset(trader["race"])
		. += list(list(
			"civ" = civ,
			"race" = trader["race"],
			"nearest" = trader["nearest"],
			"distance" = trader["distance"],
			"season" = race_season_name(trader["race"]),
			"relations" = civ_relation(civ),
			"status" = refusal ? capitalize(refusal) : "Next [(civ in civ_tribute) ? "tribute" : "caravan"] in about [max(round(next - caravan_minutes), 0)] minutes of play",
			"can_message" = leader && !(civ in civ_tribute) && !(isnum(messengers[civ]) && caravan_minutes < messengers[civ] + CARAVAN_YEAR_MINUTES) && !foreign_refusal(trader, TRUE)) + tribute_data(trader, leader))

/// Goods offered to a caravan that it will not take: taboo or seized from it.
/// Returns null, or list(item, TRUE if taboo).
/datum/fortress_state/proc/refused_goods(list/giving)
	if(!caravan)
		return null
	for(var/obj/item/I as anything in giving)
		if(I.stolen_goods && I.foreign_goods == caravan.civ_name)
			return list(I, FALSE)
		if(race_refuses(caravan.race, I))
			return list(I, TRUE)
	return null

/// Handles refused goods in a deal. Returns TRUE if the deal must stop.
/datum/fortress_state/proc/check_refused_goods(mob/user, list/giving)
	var/list/refused = refused_goods(giving)
	if(!refused)
		return FALSE
	var/obj/item/I = refused[1]
	if(!refused[2])
		to_chat(user, span_warning("The merchants recognise [I] as goods stolen from them and will not take it back."))
		return TRUE
	var/civ = caravan.civ_name
	var/text = "The merchants of [civ] were offended by the offer of [I.name] and left at once."
	change_civ_relations(civ, -FOREIGN_TABOO_COST)
	caravan_leave(text)
	return TRUE

/// Records goods seized from a foreign caravan as its civilization's loss.
/datum/fortress_state/proc/record_caravan_loss(civ, value)
	civ_losses[civ] = (civ_losses[civ] || 0) + value
	change_civ_relations(civ, -round(value / 20))
	if(civ_losses[civ] >= FOREIGN_WAR_LOSS)
		declare_war(civ)

/datum/fortress_state/proc/foreign_save_record(list/record)
	record["civ_relations"] = civ_relations.Copy()
	record["civ_losses"] = civ_losses.Copy()
	record["civ_wars"] = civ_wars.Copy()
	record["foreign_next"] = foreign_next.Copy()
	record["messengers"] = messengers.Copy()
	record["called_caravans"] = called_caravans.Copy()
	tribute_save_record(record)
	return record

/datum/fortress_state/proc/foreign_load_record(list/record)
	for(var/name in list("civ_relations", "civ_losses", "foreign_next", "messengers"))
		var/list/saved = record[name]
		var/list/clean = list()
		if(islist(saved))
			for(var/civ in saved)
				if(istext(civ) && isnum(saved[civ]))
					clean[civ] = saved[civ]
		vars[name] = clean
	for(var/name in list("civ_wars", "called_caravans"))
		var/list/clean = list()
		var/list/saved = record[name]
		if(islist(saved))
			for(var/civ in saved)
				if(istext(civ))
					clean += civ
		vars[name] = clean
	tribute_load_record(record)

#undef FOREIGN_WORTH_BASE
#undef FOREIGN_WORTH_PER_REGION
#undef FOREIGN_WAIT
#undef FOREIGN_TABOO_COST
#undef FOREIGN_WAR_LOSS
#undef FOREIGN_KINDS
