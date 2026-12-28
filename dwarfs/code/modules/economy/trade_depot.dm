// The trade depot, after Dwarf Fortress's trade depot (NPC economy step E1).
//
// One depot per fortress. Caravans park beside it (caravan.dm). Goods to sell are
// hauled onto the depot's tile or the eight tiles around it, loose or in crates.
// The trade window lists them beside the caravan's goods; values show as well as
// the trader's appraisal allows:
// - up to novice: a guess to the nearest 50, "maybe 50"
// - adequate and competent: to the nearest 10, "about 50"
// - proficient and better: exact
//
// The deal's colour shows how it stands for the merchants: red refuses, yellow is
// barely enough, green is a good deal. The rules are in trading.dm.

GLOBAL_LIST_EMPTY(trade_depots)

/// A value as a trader with this appraisal level sees it.
/proc/appraised_value_text(value, level)
	value = round(value)
	if(value <= 0)
		return "0"
	if(level >= SKILL_LEVEL_PROFICIENT)
		return "[value]"
	if(level >= SKILL_LEVEL_ADEQUATE)
		return "about [max(round(value, 10), 10)]"
	return "maybe [max(round(value, 50), 50)]"

/// How the merchants feel about a deal when they want margin profit: "bad"
/// (refused), "average" (barely enough) or "good".
/proc/trade_mood(given, taken, margin = 0)
	if(taken <= 0)
		return given > 0 ? "good" : null
	var/profit = (given - taken) / taken
	if(profit < margin && profit < 0.5)
		return "bad"
	if(profit < margin + 0.1)
		return "average"
	return "good"

/// The merchants' mood as words.
/proc/caravan_mood_words(mood)
	switch(mood)
		if(-INFINITY to -3)
			return "angry"
		if(-2 to -1)
			return "annoyed"
		if(0 to 2)
			return "calm"
		if(3 to 6)
			return "pleased"
	return "delighted"

/obj/structure/trade_depot
	name = "trade depot"
	desc = "Where caravans park and trade. Put goods to sell on the depot or the tiles around it, loose or in crates."
	icon = 'dwarfs/icons/structures/trade.dmi'
	icon_state = "depot"
	pixel_x = -16
	base_pixel_x = -16
	anchored = TRUE
	density = TRUE
	materials = /datum/material/wood/pine/treated
	/// Pictures of the goods the window has shown, by picture_key(). They go out once, not with every update.
	var/tmp/list/pictures = list()

/obj/structure/trade_depot/Initialize(mapload)
	. = ..()
	GLOB.trade_depots += src

/obj/structure/trade_depot/Destroy()
	GLOB.trade_depots -= src
	return ..()

/obj/structure/trade_depot/examine(mob/user)
	. = ..()
	. += "<br>[GLOB.fortress.caravan_words()]"

/obj/structure/trade_depot/attack_hand(mob/user)
	. = ..()
	if(.)
		return
	ui_interact(user)

/obj/structure/trade_depot/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_TradeDepot", name)
		ui.open()
		ui.set_autoupdate(TRUE)

/obj/structure/trade_depot/ui_static_data(mob/user)
	return list("pictures" = pictures)

/// The name a good's picture goes by in the window. A new one is drawn, and sent to everybody who looks.
/obj/structure/trade_depot/proc/picture_key(kind, material)
	var/key = "[kind] [islist(material) ? json_encode(material) : material]"
	if(isnull(pictures[key]))
		addtimer(CALLBACK(src, TYPE_PROC_REF(/datum, update_static_data_for_all_viewers)), 1, TIMER_UNIQUE)
		pictures[key] = thing_picture(kind, material)
	return key

/// What stands beside a good's name in the window, or null.
/proc/trade_note(obj/item/good)
	return good.stolen_goods ? "stolen" : (good.foreign_goods ? "from [good.foreign_goods]" : null)

/// Goods with the same key are one line in the window: the same thing, worth the same to somebody with this appraisal level.
/obj/structure/trade_depot/proc/good_key(obj/item/good, level)
	var/obj/item/stack/pile = good
	return md5("[good.type] [good.name] [istype(pile) ? pile.amount : 1] [appraised_value_text(GLOB.fortress.trade_value_of(good), level)] [trade_note(good)] [good.icon_state]")

/// Offers count of the goods with this key, and takes the rest back.
/obj/structure/trade_depot/proc/offer_goods(datum/caravan/C, key, count, level)
	if(!isnum(count))
		return FALSE
	for(var/obj/item/I as anything in GLOB.fortress.depot_goods())
		if(good_key(I, level) != key)
			continue
		. = TRUE
		if(count >= 1)
			C.offered[REF(I)] = WEAKREF(I)
			count--
		else
			C.offered -= REF(I)

/obj/structure/trade_depot/ui_data(mob/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/caravan/C = fort.caravan
	var/level = fort.effective_appraisal_level(user)
	var/list/data = list()
	data["caravan"] = C ? C.civ_name : null
	data["status"] = fort.caravan_words()
	data["appraisal"] = SSskills.level_names[level]
	var/mob/broker = fort.position_holder(FORTRESS_POSITION_BROKER)
	data["broker"] = broker ? broker.real_name : null
	data["can_trade"] = !!(C && fort.may_trade(user))
	data["partners"] = fort.partners_data(user)
	if(!C)
		return data
	data["leaves_in"] = DisplayTimeText(max(C.leaves_at - world.time, 0), 1)
	data["home"] = C.home
	data["merchant_mood"] = caravan_mood_words(C.mood)
	data["relations"] = fort.caravan_relations()
	data["race"] = race_plural(C.race)
	var/list/ours = list()
	var/list/lines = list()
	var/list/counter_names = list()
	for(var/obj/item/I as anything in fort.depot_goods())
		var/ref = REF(I)
		var/key = good_key(I, level)
		var/list/line = lines[key]
		if(!line)
			var/category = trade_category(I)
			var/obj/item/stack/pile = I
			line = list("id" = key, "name" = I.name, "pieces" = istype(pile) ? pile.amount : 1,
				"value" = appraised_value_text(fort.trade_value_of(I), level), "weight" = trade_weight(I),
				"have" = 0, "offered" = 0, "note" = trade_note(I), "wanted" = !!(category && (category in C.wants)),
				"picture" = picture_key(I.type, I.materials))
			lines[key] = line
			ours += list(line)
		line["have"]++
		if(C.offered[ref])
			line["offered"]++
		if(C.counter[ref])
			counter_names += "\a [I]"
	data["ours"] = ours
	data["counter"] = length(counter_names) ? english_list(counter_names) : null
	var/list/theirs = list()
	var/list/supplies = embark_supplies()
	var/list/sold = embark_catalogue()
	for(var/id in C.stock)
		var/list/good = sold[id]
		var/material = length(good) >= 5 ? good[5] : null // animals have none
		var/head = islist(material) ? material[PART_HEAD] : material
		theirs += list(list("id" = id, "name" = good[1], "metal" = good[2] == "Tools" ? get_material_name(head) : null, "have" = C.stock[id], "wanted" = C.wanted[id] || 0, "value" = appraised_value_text(fort.caravan_price(id), level), "weight" = caravan_good_weight(id), "requested" = C.requests[id] || 0,
			"picture" = picture_key(good[4], material)))
	data["theirs"] = theirs
	var/list/values = fort.deal_values()
	data["given"] = appraised_value_text(values[1], level)
	data["taken"] = appraised_value_text(values[2], level)
	data["mood"] = trade_mood(values[1], values[2], fort.trade_margin(user))
	data["load"] = C.load() - values[4] + values[3]
	data["capacity"] = C.capacity
	data["wants"] = C.wants
	data["liaison"] = C.liaison
	if(C.liaison)
		data["signed"] = C.signed
		data["can_agree"] = !!fort.may_agree(user)
		data["news"] = fort.liaison_news()
		var/list/draft = list()
		for(var/id in supplies)
			draft += list(list("id" = id, "name" = supplies[id][1], "category" = supplies[id][2], "level" = C.draft[id] || 0))
		data["draft"] = draft
	return data

/obj/structure/trade_depot/ui_act(action, params)
	. = ..()
	if(.)
		return
	var/mob/user = usr
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/caravan/C = fort.caravan
	if(action == "messenger")
		return fort.send_messenger(user, "[params["civ"]]")
	if(action == "tribute")
		return fort.demand_tribute(user, "[params["civ"]]")
	if(action == "release_tribute")
		return fort.release_tribute(user, "[params["civ"]]")
	if(!C)
		return FALSE
	switch(action)
		if("request")
			var/raw_level = text2num("[params["level"]]")
			if(!isnum(raw_level))
				return FALSE
			return fort.set_draft_request(user, "[params["id"]]", raw_level)
		if("sign")
			return fort.sign_agreement(user)
	if(!fort.may_trade(user))
		return FALSE
	if(action != "accept_counter")
		C.counter.Cut()
	switch(action)
		if("offer_goods")
			return offer_goods(C, "[params["id"]]", text2num("[params["count"]]"), fort.effective_appraisal_level(user))
		if("offer")
			var/ref = "[params["ref"]]"
			if(C.offered[ref])
				C.offered -= ref
				return TRUE
			for(var/obj/item/I as anything in fort.depot_goods())
				if(REF(I) == ref)
					C.offered[ref] = WEAKREF(I)
					return TRUE
		if("want")
			var/id = "[params["id"]]"
			if(!C.stock[id])
				return FALSE
			var/raw_count = text2num("[params["count"]]")
			if(!isnum(raw_count))
				return FALSE
			var/count = clamp(round(raw_count), 0, C.stock[id])
			if(count)
				C.wanted[id] = count
			else
				C.wanted -= id
			return TRUE
		if("clear")
			C.offered.Cut()
			C.wanted.Cut()
			return TRUE
		if("trade")
			fort.make_trade(user)
			return TRUE
		if("accept_counter")
			fort.accept_counteroffer(user)
			return TRUE
		if("reject_counter")
			return TRUE
		if("gift")
			return fort.give_gift(user)
		if("seize")
			return fort.seize_goods(user)
	return FALSE

/obj/structure/blueprint/trade_depot
	name = "trade depot blueprint"
	desc = "Where caravans park and trade. A fortress needs only one."
	target_structure = /obj/structure/trade_depot
	reqs = list(/obj/item/stack/sheet/planks=10, /obj/item/stack/sheet/stone=10)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 120

/obj/structure/blueprint/trade_depot/can_build(mob/user)
	. = ..()
	if(. && fortress_trade_depot())
		to_chat(user, span_warning("The fortress already has a trade depot."))
		return FALSE
