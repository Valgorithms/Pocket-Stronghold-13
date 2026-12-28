// Quests that are about people and quiet feet (Adventure Mode): stealing a thing from a guarded place,
// freeing a captive and seeing a traveller to another settlement. The lobby writes them as it does the
// others (adventure_world.dm); adventure_quests.dm keeps track of them.
//
// - steal: the thing lies in a chest beside the lord of a goblin fortress or a tower, or on the heap of a
//   den. Nobody has to die for it. When no foe there went after the party, it is worth half as much again
//   (paid_for_quiet()).
// - rescue: somebody from the giver's settlement sits on a chain in a goblin fortress. Freed, they come
//   along, and they have to get home alive.
// - escort: a traveller waits in the giver's tavern, and pays in the settlement they want to go to. On the
//   way there the party is stopped by an ambush once or twice (adventure_store.dm, adventure_travel()).
//
// Whoever the party looks after is a charge. They walk with it like a companion and camp with it, but they
// don't count as one, and in a fight they get behind the others. They are saved with the companions. When a
// charge dies the quest is lost. At the end of the way they stay as one of the people of the place.

/// What the renown of a party suffers when somebody in its care dies.
#define CHARGE_LOST_RENOWN 2
/// What a theft nobody noticed is worth, as a multiple of what was promised.
#define QUIET_BONUS 1.5
/// How near to the lord's own spot the chest is that holds what is to be stolen.
#define LOOT_REACH 9

/datum/adventure_state
	/// Bodies of those the party looks after.
	var/list/charges = list()

/mob/living/carbon/human
	/// The id of the quest that is about this person, while the party looks after them.
	var/adventure_charge

// ---- on arrival -----------------------------------------------------------------------------

/// Before the people of a place are put in it: travellers with an errand sit in the tavern, and whoever is
/// to be freed is on a chain.
/datum/adventure_state/proc/place_errands()
	var/list/residents = GLOB.fortress.adventure_place["residents"]
	for(var/list/resident in residents.Copy())
		if(resident["role"] == "traveller" && !traveller_waits(resident))
			residents -= list(resident)
	for(var/list/offer in offers)
		if(offer["kind"] != "escort" || quest_by_id(offer["id"]) || errand_person(offer["id"]))
			continue
		var/list/resident = list("name" = offer["person"]["name"], "race" = offer["person"]["race"], "gender" = offer["person"]["gender"], "role" = "traveller", "quest" = offer["id"])
		town?.take_in(resident)
		residents += list(resident)
	for(var/list/quest in quests)
		if(quest["kind"] != "rescue" || quest["state"] != "open" || quest["placed"] || !quest_here(quest))
			continue
		quest["placed"] = TRUE
		var/chains = max(length(GLOB.fortress.adventure_place["plan"]?["spots"]?["captive"]), 1)
		var/list/taken = list()
		for(var/list/resident in residents.Copy())
			if(resident["role"] != "captive" || resident["dead"])
				continue
			if(length(taken) >= chains - 1)
				residents -= list(resident)
			else
				taken += resident["chain"]
		var/chain = 1
		while(chain in taken)
			chain++
		residents += list(list("name" = quest["person"]["name"], "race" = quest["person"]["race"], "gender" = quest["person"]["gender"], "role" = "captive", "chain" = chain, "quest" = quest["id"]))

/// TRUE while the errand of a traveller who lives here is still offered.
/datum/adventure_state/proc/traveller_waits(list/resident)
	if(resident["dead"] || quest_by_id(resident["quest"]))
		return FALSE
	for(var/list/offer in offers)
		if(offer["id"] == resident["quest"] && offer["person"]["name"] == resident["name"])
			return TRUE
	return FALSE

/// The living resident quest id is about, or null.
/datum/adventure_state/proc/errand_person(id)
	RETURN_TYPE(/list)
	for(var/list/resident in GLOB.fortress.adventure_place?["residents"])
		if(resident["quest"] == id && !resident["dead"])
			return resident
	return null

/// Their body, or null.
/datum/adventure_state/proc/errand_body(id)
	RETURN_TYPE(/mob/living/carbon/human)
	for(var/mob/living/carbon/human/H in GLOB.carbon_list)
		if(H.stat != DEAD && H.adventure_role?["quest"] == id)
			return H
	return null

/// Puts what quest wants stolen where the lord of this place keeps it.
/datum/adventure_state/proc/hide_loot(list/quest)
	var/obj/item/adventure_heirloom/stolen/loot = new(centre)
	loot.belongs_to(quest)
	loot.take_look()
	var/list/heap = plan_spot("den heap")
	var/list/seat = heap || plan_spot("foe goblin leader") || plan_spot("foe necromancer")
	var/turf/T = seat ? at(seat[1], seat[2]) : centre
	if(heap)
		loot.forceMove(get_step(T, heap[3]))
		return loot
	var/obj/structure/closet/crate/best
	for(var/obj/structure/closet/crate/crate in range(LOOT_REACH, T))
		if(!crate.opened && !istype(crate, /obj/structure/closet/crate/sarcophagus) && (!best || get_dist(crate, T) < get_dist(best, T)))
			best = crate
	loot.forceMove(best || T)
	return loot

// ---- stealing -------------------------------------------------------------------------------

/obj/item/adventure_heirloom/stolen
	name = "stolen thing"
	icon = 'dwarfs/icons/items/crafts.dmi'
	icon_state = "ring"
	materials = /datum/material/gold

/obj/item/adventure_heirloom/stolen/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/// Looks like what it is called: "silver ring of ...".
/obj/item/adventure_heirloom/stolen/proc/take_look()
	for(var/thing in list("ring", "amulet", "figurine"))
		if(findtext(name, thing))
			icon_state = thing == "figurine" ? "figurine_2" : thing
	apply_material(findtext(name, "silver") ? /datum/material/silver : (findtext(name, "bronze") ? /datum/material/bronze : /datum/material/gold))

/// A foe here goes for somebody of the party.
/datum/adventure_state/proc/note_alarm()
	var/list/state = GLOB.fortress.adventure_place
	if(islist(state))
		state["alarmed"] = visit

/// The party leaves: what it stole without anybody noticing is worth more.
/datum/adventure_state/proc/paid_for_quiet()
	if(GLOB.fortress.adventure_place?["alarmed"] == visit)
		return
	for(var/list/quest in quests)
		if(quest["kind"] != "steal" || quest["state"] != "done" || quest["quiet"] || !quest_here(quest))
			continue
		quest["quiet"] = TRUE
		quest["coin"] = round(quest["coin"] * QUIET_BONUS)
		quest["renown"]++
		story("Nobody in [place["name"]] knows who took the [quest["target"]]. That will be worth more to [quest["home"]].")

// ---- charges --------------------------------------------------------------------------------

/// The party looks after H, who quest is about, from now on.
/datum/adventure_state/proc/take_charge(mob/living/carbon/human/H, list/quest)
	var/list/residents = GLOB.fortress.adventure_place?["residents"]
	residents?.Remove(list(H.adventure_role))
	UnregisterSignal(H, COMSIG_LIVING_DEATH)
	H.buckled?.unbuckle_mob(H, TRUE)
	quest["under_way"] = TRUE
	add_charge(H, quest["id"])

/// H, a body in this world, is in the party's care.
/datum/adventure_state/proc/add_charge(mob/living/carbon/human/H, id)
	H.adventurer = TRUE
	H.adventure_role = null
	H.adventure_charge = id
	adventure_teach_tongues(H)
	GLOB.dwarf_list -= H
	charges |= H
	RegisterSignal(H, COMSIG_LIVING_DEATH, PROC_REF(on_charge_death), override = TRUE)
	adventure_ai_take(H, /datum/ai_controller/dwarf/companion)

/datum/adventure_state/proc/on_charge_death(mob/living/carbon/human/H)
	SIGNAL_HANDLER
	charges -= H
	GLOB.dwarf_list |= H // the body is saved where it fell
	var/list/quest = quest_by_id(H.adventure_charge)
	H.adventure_charge = null
	INVOKE_ASYNC(src, PROC_REF(lose_quest), quest, H.real_name)

/// The one quest was about is dead.
/datum/adventure_state/proc/lose_quest(list/quest, name)
	if(!quest || quest["state"] != "open")
		return
	quests -= list(quest)
	renown = max(renown - CHARGE_LOST_RENOWN, 0)
	story("[name] died at [place["name"]], and with them the quest: [quest["text"]]")

/// The party has come to a place: charges who are where they wanted to go stay there.
/datum/adventure_state/proc/settle_charges()
	for(var/mob/living/carbon/human/H as anything in charges.Copy())
		var/list/quest = quest_by_id(H.adventure_charge)
		if(!quest)
			if(is_settlement())
				settle_in(H) // nobody waits for them any more
			continue
		if(!quest_home_here(quest))
			continue
		settle_in(H)
		finish_quest(quest)
		H.say(quest["kind"] == "rescue" ? pick("Home. I didn't think I would see it again.", "That's my door. Thank you, all of you.") : pick("That's the place. Thank you.", "We're here, and in one piece. Thank you."))

/// H gives up the road and becomes one of the people here.
/datum/adventure_state/proc/settle_in(mob/living/carbon/human/H)
	charges -= H
	H.adventure_charge = null
	H.adventurer = FALSE
	H.stop_sneaking()
	var/list/resident = list("name" = H.real_name, "race" = adventure_race_of(H), "gender" = H.gender, "role" = "villager", "look" = adventure_look(H))
	town?.take_in(resident)
	GLOB.fortress.adventure_place["residents"] += list(resident)
	H.adventure_role = resident
	RegisterSignal(H, COMSIG_LIVING_DEATH, PROC_REF(on_resident_death), override = TRUE)
	adventure_ai_take(H, /datum/ai_controller/dwarf/townsfolk)

// ---- in the windows ---------------------------------------------------------------------------

/// A line about how a quest stands, or null.
/datum/adventure_state/proc/quest_note(list/quest)
	if(quest["state"] == "done" || quest["state"] == "paid")
		return null
	switch(quest["kind"])
		if("steal")
			return "It is worth half as much again if nobody there notices you."
		if("rescue")
			if(quest["under_way"])
				return "[quest["target"]] is free and comes with you."
		if("escort")
			return quest["under_way"] ? "[quest["target"]] travels with you." : "[quest["target"]] waits in the tavern."
	return null

/// FALSE for an offer nobody can take up any more.
/datum/adventure_state/proc/offer_stands(list/offer)
	return offer["kind"] != "escort" || !!errand_person(offer["id"])

#undef CHARGE_LOST_RENOWN
#undef QUIET_BONUS
#undef LOOT_REACH
