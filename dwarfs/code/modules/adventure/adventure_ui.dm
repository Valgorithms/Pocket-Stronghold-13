// The windows of a running adventure: talking to somebody (tgui "_AdventureTalk") and
// the party's log (tgui "_AdventureLog"), with the verbs and the click that open them.

/// How near you stand to talk and trade.
#define ADVENTURE_TALK_RANGE 3

/// A click with an empty hand on help intent. TRUE when it opened the talk window.
/mob/living/carbon/human/proc/adventure_talk_click(mob/living/carbon/human/user)
	if(!GLOB.adventure || !istype(user) || user == src || user.a_intent != INTENT_HELP || stat != CONSCIOUS)
		return FALSE
	if(!same_storey(user, src) || get_dist(user, src) > ADVENTURE_TALK_RANGE)
		return FALSE
	if(!adventure_role && !adventure_charge && !(src in GLOB.adventure.companions))
		return FALSE
	var/obj/structure/restraint/chain = buckled
	if(is_adventure_captive() && istype(chain))
		INVOKE_ASYNC(GLOB.adventure, TYPE_PROC_REF(/datum/adventure_state, free_captive), src, user, chain)
		return TRUE
	var/datum/adventure_talk/talk = new(user, src)
	talk.ui_interact(user)
	return TRUE

/mob/living/carbon/human/verb/adventure_talk_to(mob/living/carbon/human/H as mob in view(3))
	set name = "Talk To"
	set category = "IC"
	if(!istype(H) || !same_storey(src, H) || !H.adventure_talk_click(src))
		to_chat(src, span_notice("[H == src ? "You mutter to yourself" : "They have nothing to say"]."))

/mob/living/carbon/human/verb/adventure_log_verb()
	set name = "Adventure Log"
	set category = "IC"
	if(!GLOB.adventure)
		to_chat(src, span_notice("You are not on an adventure. Begin one from the Fortress Menu in the lobby."))
		return
	var/datum/adventure_log/log = new(src)
	log.ui_interact(src)

// ---- talking ---------------------------------------------------------------------

/datum/adventure_talk
	var/mob/living/carbon/human/user
	var/mob/living/carbon/human/other

/datum/adventure_talk/New(mob/living/carbon/human/user, mob/living/carbon/human/other)
	src.user = user
	src.other = other
	other.adventure_talkers++ // whoever is talked to stays where they are
	other.face_atom(user)

/datum/adventure_talk/Destroy()
	if(!QDELETED(other))
		other.adventure_talkers--
	user = null
	other = null
	return ..()

/datum/adventure_talk/ui_close(mob/user)
	qdel(src)

/datum/adventure_talk/ui_state(mob/user)
	return GLOB.conscious_state

/datum/adventure_talk/ui_status(mob/M, datum/ui_state/state)
	if(M != user || QDELETED(other) || other.stat != CONSCIOUS || !GLOB.adventure)
		return UI_CLOSE
	if(get_dist(user, other) > ADVENTURE_TALK_RANGE || user.z != other.z || !same_storey(user, other))
		return UI_CLOSE
	return ..()

/datum/adventure_talk/ui_interact(mob/M, datum/tgui/ui)
	ui = SStgui.try_update_ui(M, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(M, src, "_AdventureTalk", other.real_name)
		ui.open()

/datum/adventure_talk/proc/role()
	return other.adventure_role?["role"]

/// What the one talked to sells: categories of goods, or null. The trader sells whatever
/// nobody else in the place does.
/datum/adventure_talk/proc/sells()
	switch(role())
		if("grocer")
			return list("Food and drink")
		if("outfitter")
			return list("Armour", "Supplies")
		if("herder")
			return list("Animals")
		if("trader")
			. = list("Weapons", "Armour", "Supplies", "Tools", "Food and drink", "Materials")
			for(var/list/resident in GLOB.fortress.adventure_place["residents"])
				if(resident["dead"])
					continue
				if(resident["role"] == "grocer")
					. -= "Food and drink"
				if(resident["role"] == "outfitter")
					. -= list("Armour", "Supplies")

/// What they say first.
/datum/adventure_talk/proc/greeting()
	var/datum/adventure_state/A = GLOB.adventure
	if(role() && A.town?.part == TOWN_NIGHT && istype(other.buckled, /obj/structure/bed))
		return "What? It's the middle of the night."
	if(other.adventure_charge)
		return other.adventure_waiting ? "Don't be long, please." : "Is it far still?"
	if(!role())
		return other.adventure_waiting ? "I'll be right here." : "Lead on."
	switch(role())
		if("leader")
			return A.renown >= 10 ? "Word of your deeds came ahead of you. Welcome to [A.place["name"]]." : "Welcome to [A.place["name"]]. We could use a strong arm."
		if("trader")
			return "Have a look. I buy, too."
		if("grocer")
			return "Hungry? There's bread, if the baker is up."
		if("outfitter")
			return "Going far? Not in those boots, I hope."
		if("smith")
			return "Mind the sparks. What's on the table is for sale."
		if("bowyer")
			return "Mind the shavings. What's on the table is for sale."
		if("weaver")
			return "Feel that. Not a knot in it."
		if("baker")
			return "Take a loaf, it's still warm. Leave the coins."
		if("innkeeper")
			return "Sit where you like. The beer is on the bar."
		if("performer")
			return "I know forty songs. Six of them are good."
		if("gardener")
			return "Watch where you step, those are coming up."
		if("woodcutter")
			if(A.is_elven())
				return "We take what the wind brings down. There is always enough."
			return "If you see a straight pine out there, tell me where."
		if("herder")
			return "Need a horse, or a dog? Look in the pen, and shut the gate behind you."
		if("carrier")
			return "Thirsty? Everything you drink here, I carried."
		if("guard")
			return "Keep your weapons sheathed inside [A.place["name"]]."
		if("wanderer")
			if(other.adventure_role["freed"])
				return "You got me out of there. Say the word and I'll come with you."
			return "I have seen enough of this place. Going anywhere?"
		if("traveller")
			return "I have a long way to go, and I would rather not walk it alone."
		if("retired adventurer")
			return "I walked the roads once, like you."
	return "Good day, traveller."

/// What they sell doesn't change while you talk, so it goes out once, with its pictures.
/datum/adventure_talk/ui_static_data(mob/M)
	var/list/shelves = sells()
	var/list/goods = adventure_goods()
	var/list/good_data = list()
	for(var/id in goods)
		var/list/good = goods[id]
		if(!(good[2] in shelves) || (GLOB.adventure && !GLOB.adventure.sold_here(id)))
			continue
		var/list/supply = length(good) < 3 ? embark_supplies()[id] : null
		good_data += list(list("id" = id, "name" = good[1], "category" = good[2], "price" = adventure_good_price(id),
			"picture" = supply ? thing_picture(supply[4], supply[5]) : thing_picture(good[3], good[4])))
	if("Animals" in shelves)
		for(var/id in adventure_animals())
			var/list/kind = adventure_animals()[id]
			good_data += list(list("id" = id, "name" = kind[1], "category" = "Animals", "price" = kind[3], "picture" = thing_picture(kind[2])))
	return list("goods" = good_data)

/datum/adventure_talk/ui_data(mob/M)
	var/datum/adventure_state/A = GLOB.adventure
	var/list/data = list(
		"name" = other.real_name,
		"role" = role() ? A.role_name(role()) : (other.adventure_charge ? "in your care" : "companion"),
		"greeting" = greeting(),
		"coin" = A.coin,
		"rumours" = role() ? A.rumours : list(),
		"quests" = list(),
		"companion" = !role(),
		"waiting" = other.adventure_waiting ? TRUE : FALSE,
		"hire" = role() == "wanderer" ? A.hire_price(other) : null)
	if(role() == "leader")
		var/list/quest_data = list()
		for(var/list/quest in A.quests)
			if(A.quest_home_here(quest) && quest["state"] != "paid")
				quest_data += list(list("id" = quest["id"], "text" = quest["text"], "state" = quest["state"], "coin" = quest["coin"], "note" = A.quest_note(quest),
					"missing" = (quest["kind"] in list("recover", "steal")) && quest["state"] == "done" && !A.carried_heirloom(quest["id"])))
		for(var/list/quest in A.offers)
			if(!A.quest_by_id(quest["id"]) && A.offer_stands(quest))
				quest_data += list(list("id" = quest["id"], "text" = quest["text"], "state" = "offered", "coin" = quest["coin"], "note" = A.quest_note(quest), "missing" = FALSE))
		data["quests"] = quest_data
		var/letters = 0
		for(var/list/quest in A.quests)
			if(quest["kind"] == "letter" && quest["state"] == "open" && A.quest_here(quest))
				letters++
		data["letters"] = letters
	if(role() == "traveller")
		for(var/list/quest in A.offers)
			if(quest["id"] == other.adventure_role["quest"])
				data["quests"] = list(list("id" = quest["id"], "text" = quest["text"], "state" = "offered", "coin" = quest["coin"], "note" = null, "missing" = FALSE))
	if(sells())
		var/obj/item/held = user.get_active_held_item()
		data["held"] = held ? held.name : null
		data["held_price"] = adventure_sell_price(held)
	return data

/datum/adventure_talk/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	var/datum/adventure_state/A = GLOB.adventure
	switch(action)
		if("accept")
			if(role() != "leader" && (role() != "traveller" || params["id"] != other.adventure_role["quest"]))
				return FALSE
			return A.accept_quest(params["id"])
		if("report")
			var/list/quest = A.quest_by_id(params["id"])
			if(role() != "leader" || !quest)
				return FALSE
			var/obj/item/brought = (quest["kind"] in list("recover", "steal")) ? A.carried_heirloom(quest["id"]) : null
			var/brought_look = brought?.appearance
			if(!A.pay_quest(quest))
				return FALSE
			user.limb_trade(other, brought_look, handed_look("purse"))
			return TRUE
		if("letters")
			if(role() != "leader" || !A.deliver_letters())
				return FALSE
			user.limb_trade(other, handed_look("letter"), handed_look("purse"))
			return TRUE
		if("buy")
			var/id = params["id"]
			if("Animals" in sells())
				return A.buy_animal(user, other, id)
			if(!(id in adventure_goods()) || !(adventure_goods()[id][2] in sells()) || !A.sold_here(id))
				return FALSE
			var/price = adventure_good_price(id)
			if(A.coin < price)
				to_chat(user, span_warning("The party's purse holds only [A.coin] coins."))
				return FALSE
			A.coin -= price
			var/obj/item/I = shown_good(id) || adventure_make_good(id, get_turf(user))
			I.RemoveElement(/datum/element/adventure_ware)
			user.limb_trade(other, handed_look("purse"), I)
			if(!user.put_in_hands(I))
				var/turf/drop = user.drop_location()
				if(drop)
					I.forceMove(drop)
					if(storey_of(user))
						I.set_storey(storey_of(user))
			to_chat(user, span_notice("You buy [I] for [price] coins."))
			return TRUE
		if("sell")
			var/obj/item/held = user.get_active_held_item()
			var/price = adventure_sell_price(held)
			if(!sells() || !price || !user.temporarilyRemoveItemFromInventory(held))
				return FALSE
			A.coin += price
			user.limb_trade(other, held, handed_look("purse"))
			to_chat(user, span_notice("You sell [held] for [price] coins."))
			qdel(held)
			return TRUE
		if("hire")
			var/price = A.hire_price(other)
			var/refusal = A.hire(other)
			if(refusal)
				to_chat(user, span_warning(refusal))
			else if(price)
				user.limb_trade(other, handed_look("purse"))
			return TRUE
		if("wait")
			if(role())
				return FALSE
			other.adventure_waiting = !other.adventure_waiting
			return TRUE
	return FALSE

/// Good id as it lies on the seller's stall within reach of them, or null: they take that one
/// down first.
/datum/adventure_talk/proc/shown_good(id)
	var/stall = other.adventure_role?["stall"]
	var/list/entry = adventure_goods()[id]
	if(!stall || !GLOB.adventure.town || length(entry) < 3)
		return null
	for(var/obj/item/I as anything in GLOB.adventure.town.goods_on("stall [stall]"))
		if(I.type != entry[3] || !other.Adjacent(I) || adventure_item_price(I) != adventure_good_price(id))
			continue
		other.face_atom(I)
		I.go_to(other, 3)
		other.visible_message(span_notice("[other] takes [I] off the stall."))
		return I

// ---- the log -----------------------------------------------------------------------

/datum/adventure_log
	var/mob/living/carbon/human/user

/datum/adventure_log/New(mob/living/carbon/human/user)
	src.user = user

/datum/adventure_log/Destroy()
	user = null
	return ..()

/datum/adventure_log/ui_close(mob/user)
	qdel(src)

/datum/adventure_log/ui_state(mob/user)
	return GLOB.always_state

/datum/adventure_log/ui_status(mob/M, datum/ui_state/state)
	return M == user && GLOB.adventure ? UI_INTERACTIVE : UI_CLOSE

/datum/adventure_log/ui_interact(mob/M, datum/tgui/ui)
	ui = SStgui.try_update_ui(M, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(M, src, "_AdventureLog", "Adventure Log")
		ui.open()

/datum/adventure_log/ui_data(mob/M)
	var/datum/adventure_state/A = GLOB.adventure
	var/list/members = list()
	for(var/mob/living/carbon/human/H as anything in (A.living_members() + A.companions + A.charges))
		var/companion = H.adventure_charge || (H in A.companions)
		members += list(list("name" = H.real_name, "trade" = H.adventure_charge ? "in your care" : companion ? "companion" : H.fortress_profession, "player" = companion ? null : H.fortress_owner,
			"health" = clamp(round(H.health / H.maxHealth * 100), 0, 100), "played" = !!H.client || ps13_discord_mob_played(H)))
	var/list/animals = list()
	for(var/mob/living/simple_animal/animal as anything in A.party_animals())
		animals += list(list("name" = animal.name, "owner" = animal_followed_name(animal), "health" = clamp(round(animal.health / animal.maxHealth * 100), 0, 100)))
	var/list/quest_data = list()
	for(var/list/quest in A.quests)
		if(quest["state"] != "paid")
			quest_data += list(list("id" = quest["id"], "text" = quest["text"], "state" = quest["state"], "place" = quest["place"], "x" = quest["x"], "y" = quest["y"], "home" = quest["home"], "coin" = quest["coin"], "note" = A.quest_note(quest)))
	return list(
		"place" = A.place["name"],
		"about" = A.place["text"],
		"date" = "[GLOB.fortress.date_text()] - [GLOB.fortress.outdoors_text()]",
		"coin" = A.coin,
		"renown" = A.renown,
		"members" = members,
		"animals" = animals,
		"foes" = A.is_settlement() ? 0 : length(A.note_foes()) && counterlist_sum(A.note_foes()),
		"quests" = quest_data,
		"may_lead" = A.may_lead(user),
		"set_out_refusal" = A.set_out_refusal(user),
		"can_retire" = A.is_settlement() && !!A.party[user.ckey] && !A.leaving)

/datum/adventure_log/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	switch(action)
		if("set_out")
			return GLOB.adventure.set_out(user)
		if("retire")
			INVOKE_ASYNC(src, PROC_REF(retire_prompt))
			return TRUE
	return FALSE

/datum/adventure_log/proc/retire_prompt()
	var/mob/living/carbon/human/H = user
	if(!GLOB.adventure?.is_settlement() || GLOB.adventure.leaving)
		return
	if(tgui_alert(H, "Settle down in [GLOB.adventure.place["name"]] for good? [H.real_name] stays here and you leave the party.", "Retire", list("Settle down", "Cancel")) != "Settle down")
		return
	if(!QDELETED(H) && H.client && GLOB.adventure?.is_settlement() && !GLOB.adventure.leaving && GLOB.adventure.bodies[H.ckey] == H)
		GLOB.adventure.retire(H)

#undef ADVENTURE_TALK_RANGE
