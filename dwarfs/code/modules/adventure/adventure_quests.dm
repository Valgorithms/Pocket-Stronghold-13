// Quests (Adventure Mode), after the ones Dwarf Fortress's townspeople give. The lobby
// writes the offers from what the world holds around a settlement (adventure_store.dm);
// this side keeps track of the ones the party took.
//
// A quest: list("id", "kind", "text", "x", "y", "place", "target", "home_x", "home_y",
// "home", "coin", "renown", "state").
// - slay: kill the named megabeast in its lair.
// - clear: kill every foe of a dark fortress, a cave or a tower.
// - recover: find a family's heirloom in a ruin and bring it back.
// - letter: carry a letter to somebody in another settlement, who pays for it.
// - steal, rescue, escort: see adventure_errands.dm. "person" is who the last two are about, as list("name",
//   "race", "gender"), and an escort is paid for where it ends, so its "home" is there.
// state goes from "open" to "done" (go back and tell them) to "paid".

/datum/adventure_state/proc/quest_here(list/quest)
	return quest["x"] == place["x"] && quest["y"] == place["y"]

/datum/adventure_state/proc/quest_home_here(list/quest)
	return quest["home_x"] == place["x"] && quest["home_y"] == place["y"]

/datum/adventure_state/proc/quest_by_id(id)
	RETURN_TYPE(/list)
	for(var/list/quest in quests)
		if(quest["id"] == id)
			return quest
	return null

/// On arrival: puts out what open quests look for here, and drops those somebody
/// else saw to first.
/datum/adventure_state/proc/settle_quests()
	for(var/list/quest in quests.Copy())
		if(quest["state"] != "open" || !quest_here(quest))
			continue
		switch(quest["kind"])
			if("recover")
				if(!quest["placed"])
					quest["placed"] = TRUE
					bury_keepsake(make_heirloom(quest))
			if("steal")
				if(!quest["placed"])
					quest["placed"] = TRUE
					hide_loot(quest)
			if("slay", "clear")
				if(length(foes))
					continue
				quests -= list(quest)
				story("[place["name"]] lies quiet. Somebody got here before the party.")

/// The party takes an offered quest. Returns TRUE when it did.
/datum/adventure_state/proc/accept_quest(id)
	if(quest_by_id(id))
		return FALSE
	for(var/list/offer in offers)
		if(offer["id"] != id)
			continue
		var/mob/living/carbon/human/traveller = offer["kind"] == "escort" ? errand_body(id) : null
		if(offer["kind"] == "escort" && !traveller)
			return FALSE
		var/list/quest = offer.Copy()
		quest["state"] = "open"
		quests += list(quest)
		if(traveller)
			take_charge(traveller, quest)
		story("The party took on a quest: [quest["text"]]")
		return TRUE
	return FALSE

/// The deed is done; the reward waits at the giver's.
/datum/adventure_state/proc/finish_quest(list/quest)
	if(quest["state"] != "open")
		return FALSE
	quest["state"] = "done"
	story("Quest done: [quest["text"]] [quest_home_here(quest) ? "The leader here pays for it." : "Go back to [quest["home"]] for the reward."]")
	return TRUE

/// The giver pays for a quest that is done.
/datum/adventure_state/proc/pay_quest(list/quest)
	if(quest["state"] != "done" || !quest_home_here(quest))
		return FALSE
	if(quest["kind"] in list("recover", "steal"))
		var/obj/item/adventure_heirloom/heirloom = carried_heirloom(quest["id"])
		if(!heirloom)
			return FALSE
		qdel(heirloom)
	pay(quest)
	return TRUE

/datum/adventure_state/proc/pay(list/quest)
	quest["state"] = "paid"
	coin += quest["coin"]
	renown += quest["renown"]
	story("[quest["home"]] paid the party [quest["coin"]] coins for a deed well done.")

/// Hands over every letter meant for this place. Returns how many.
/datum/adventure_state/proc/deliver_letters()
	. = 0
	for(var/list/quest in quests)
		if(quest["kind"] == "letter" && quest["state"] == "open" && quest_here(quest))
			pay(quest)
			.++

/// A megabeast died here (megabeasts.dm).
/datum/adventure_state/proc/beast_died(beast)
	deeds += "[beast] was slain in [place["name"]]."
	for(var/list/quest in quests)
		if(quest["kind"] == "slay" && quest["target"] == beast)
			finish_quest(quest)

// ---- heirlooms -------------------------------------------------------------------

/obj/item/adventure_heirloom
	name = "heirloom"
	desc = "Old, and dear to somebody."
	icon = 'dwarfs/icons/items/clothing.dmi'
	icon_state = "king_crown"
	w_class = WEIGHT_CLASS_SMALL
	/// The id of the quest it belongs to.
	var/quest_id

/datum/adventure_state/proc/make_heirloom(list/quest)
	var/obj/item/adventure_heirloom/heirloom = new
	heirloom.belongs_to(quest)
	return heirloom

/obj/item/adventure_heirloom/proc/belongs_to(list/quest)
	name = quest["target"]
	desc = "It belongs to a family in [quest["home"]]."
	quest_id = quest["id"]

/obj/item/adventure_heirloom/equipped(mob/user, slot, initial = FALSE)
	. = ..()
	var/list/quest = GLOB.adventure?.quest_by_id(quest_id)
	if(quest)
		GLOB.adventure.finish_quest(quest)

/// The heirloom of a quest somebody in the party carries, or null.
/datum/adventure_state/proc/carried_heirloom(id)
	for(var/mob/living/carbon/human/H as anything in living_members())
		for(var/obj/item/adventure_heirloom/heirloom in H.GetAllContents())
			if(heirloom.quest_id == id)
				return heirloom
	return null
