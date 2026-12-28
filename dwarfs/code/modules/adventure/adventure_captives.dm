// People the goblins took on the road (Adventure Mode). They sit chained in the cell of a
// goblin fortress and call to whoever of the party comes near. Click the chain, or whoever is
// on it, to break it open. Whoever is freed comes along without pay if the party has room,
// or finds the way home alone once the party leaves.

/// How near somebody of the party comes before a captive speaks up.
#define CAPTIVE_SIGHT 6
/// How long it takes to break a chain open.
#define CHAIN_TIME (5 SECONDS)

/datum/outfit/captive
	name = "Captive"
	uniform = /obj/item/clothing/under/tunic/random

/// One or two people, whoever was on the road.
/datum/adventure_state/proc/make_captives()
	. = list()
	var/datum/adventure_dice/dice = place_dice("captives")
	for(var/n in 1 to dice.between(1, 2))
		. += list(list("name" = "", "race" = dice.choose(list("human", "dwarf", "elf")), "gender" = dice.choose(list(MALE, FEMALE)), "role" = "captive", "chain" = n))

/// The tile somebody is chained on.
/datum/adventure_state/proc/captive_spot(list/resident)
	RETURN_TYPE(/turf)
	var/list/spots = GLOB.fortress.adventure_place["plan"]?["spots"]?["captive"]
	if(!length(spots))
		return null
	var/list/spot = spots[min(resident["chain"], length(spots))]
	return at(spot[1], spot[2])

/// Chains H up where they were brought in.
/datum/adventure_state/proc/chain_up(mob/living/carbon/human/H)
	H.faction |= "goblin" // nobody here lays a hand on what they mean to sell
	var/obj/structure/restraint/chain = storey_locate_at(/obj/structure/restraint, H.loc)
	chain?.buckle_mob(H, TRUE)
	H.setDir(open_side(H.loc))

/mob/living/carbon/human/proc/is_adventure_captive()
	return adventure_role?["role"] == "captive"

/// user breaks the chain H is on. TRUE when H is free.
/datum/adventure_state/proc/free_captive(mob/living/carbon/human/H, mob/living/user, obj/structure/restraint/chain)
	if(user == H)
		to_chat(user, span_warning("The chain won't give."))
		return FALSE
	user.visible_message(span_notice("[user] works at the chain on [H]."), span_notice("You work at the chain on [H]..."))
	user.face_atom(H)
	user.limb_work_as("pry")
	if(!do_after(user, CHAIN_TIME, chain) || QDELETED(H) || QDELETED(user) || QDELETED(chain) || H.buckled != chain || !H.is_adventure_captive())
		return FALSE
	chain.unbuckle_mob(H, TRUE)
	playsound(chain, 'sound/effects/break_stone.ogg', 40, TRUE)
	H.faction -= "goblin"
	renown++
	var/list/quest = quest_by_id(H.adventure_role["quest"])
	if(quest)
		take_charge(H, quest)
		story("[user.real_name] freed [H.real_name] from the chains of [place["name"]]. They come with the party.", TRUE)
		if(H.stat == CONSCIOUS)
			H.face_atom(user)
			H.say(pick("[quest["home"]] sent you? Then take me home.", "I can walk. Get me out of here."))
		return TRUE
	H.adventure_role["role"] = "wanderer"
	H.adventure_role["freed"] = TRUE
	story("[user.real_name] freed [H.real_name] from the chains of [place["name"]].", TRUE)
	if(H.stat == CONSCIOUS)
		H.face_atom(user)
		H.say(pick("I had stopped counting the days. Thank you.", "Thank you. Is it over? Are they dead?", "Give me something to hit them with and I'll come with you."))
	return TRUE

/// The party goes: whoever it freed and did not take along goes home.
/datum/adventure_state/proc/send_captives_home()
	var/list/residents = GLOB.fortress.adventure_place?["residents"]
	for(var/list/resident in residents?.Copy())
		if(resident["freed"] && !resident["dead"])
			residents -= list(resident)

/// Waits on its chain, and does what it can to be heard.
/datum/ai_planning_subtree/captive/SelectBehaviors(datum/ai_controller/dwarf/townsfolk/captive/controller, delta_time)
	var/mob/living/carbon/human/H = controller.pawn
	if(H.stat != CONSCIOUS)
		return SUBTREE_RETURN_FINISH_PLANNING
	if(!H.is_adventure_captive())
		return // free: lives like anybody else
	if(world.time < controller.next_plea)
		return SUBTREE_RETURN_FINISH_PLANNING
	controller.next_plea = world.time + rand(9, 16) SECONDS
	for(var/mob/living/carbon/human/member as anything in GLOB.adventure?.living_members())
		if(get_dist(H, member) > CAPTIVE_SIGHT || !same_storey(H, member) || !can_see(H, member, CAPTIVE_SIGHT))
			continue
		H.face_atom(member)
		if(controller.pleas++ % 2)
			H.limb_act(pick("beckon", "wave"))
		else
			H.say(pick("Over here! Get this chain off me!", "Quietly. There are more of them in the hall.", "You're not one of them, are you? Help me!", "They mean to sell us. Please, the chain!"))
		return SUBTREE_RETURN_FINISH_PLANNING
	H.limb_act(pick("shiver", "look down", "scratch", "look round"))
	return SUBTREE_RETURN_FINISH_PLANNING

/datum/ai_controller/dwarf/townsfolk/captive
	planning_subtrees = list(/datum/ai_planning_subtree/captive, /datum/ai_planning_subtree/adventurer)
	var/next_plea = 0
	var/pleas = 0

#undef CAPTIVE_SIGHT
#undef CHAIN_TIME
