// What the people of a settlement do all day (Adventure Mode).
//
// Everybody has a job and does it with the things a player would use for it: the smith heats
// an ingot in the forge, hammers it out on the anvil and quenches it in the barrel; the baker
// mixes flour and water, bakes the dough and carries the loaves to the grocer's stall; water
// is drawn from the well and poured in the barrels; trunks are split into logs and logs into
// planks, which go to the fires. A job is a round of steps, each a spot of the plan to stand
// on and an act to do there. An act that can't be done ends the round, and the next one
// begins from whatever the world looks like then, so a round broken off by a fight, by news
// at the well or by a save is simply taken up again.
//
// - Work: the job, as far as the light lasts (adventure_town_life.dm keeps the hours).
// - Evening: the leader sups in the hall, the others drink in the tavern, where the bard
//   plays and the innkeeper pours. The guards walk on.
// - Night: everybody lies in their own bed but the guard on watch.
//
// Nobody works while no player is near enough to see it. Danger comes before all of it: see
// the planner in adventure_people.dm.

/// A step: where, what, and what with. target is a thing or creature to go up to instead.
#define TOWN_STEP(spot, act, arg...) list(list(spot, act, ##arg))
#define TOWN_STEP_AT(target, act, arg...) list(list(target, act, ##arg))
/// How long somebody nobody looks at waits between two looks round.
#define TOWN_UNSEEN_WAIT 15
/// Goods on one table a stall holds at most.
#define TOWN_WARES 6

/mob/living/carbon/human
	/// Players who have this person's talk window open.
	var/adventure_talkers = 0

/obj/item
	/// The name of whoever of the town laid this down and will take it up again.
	var/adventure_owner

/datum/ai_controller/dwarf/townsfolk
	max_target_distance = 90
	/// What is left of this round of work: list(spot or thing, act, argument).
	var/list/steps
	/// The part of the day the steps are for.
	var/doing
	/// Rounds of work done, for taking turns between jobs.
	var/round_number = 0
	/// What they came to work with: never put on a table or given away.
	var/list/tools = list()
	/// The types of what they had in their hands, for fetching another.
	var/list/outfit_hands = list()
	/// Where they last could not lay their tools down, not to try there for ever.
	var/turf/put_by_at
	/// Drinks had this evening.
	var/cups = 0

/datum/ai_controller/dwarf/townsfolk/TryPossessPawn(atom/new_pawn)
	. = ..()
	var/mob/living/carbon/human/H = new_pawn
	if(istype(H))
		tools = H.held_items.Copy() + H.get_equipped_items()
		list_clear_nulls(tools)
		for(var/obj/item/I in H.held_items)
			outfit_hands += I.type
	round_number = rand(0, 5)

/datum/ai_controller/dwarf/townsfolk/UnpossessPawn(destroy)
	steps = null
	tools = null
	return ..()

// ---- the round ------------------------------------------------------------------------

/// Takes H's day one step further. Called by the planner when nothing threatens.
/datum/ai_controller/dwarf/townsfolk/proc/live(mob/living/carbon/human/H, datum/town_life/town)
	if(H.adventure_talkers) // somebody is talking to them
		return
	if(doing != town.part)
		doing = town.part
		steps = null
		cups = 0
		put_by_at = null
		blackboard["dwarf_shuts_doors"] = town.part == TOWN_NIGHT
		if(carried(H))
			steps = TOWN_STEP_AT(H, PROC_REF(act_put_down))
	if(town.calls(H))
		listen(H, town)
		return
	if(!length(steps))
		steps = next_steps(H, town)
		round_number++
		if(!length(steps))
			blackboard["dwarf_next_think"] = world.time + 4 SECONDS
			return
	var/list/step = steps[1]
	var/turf/T
	var/list/spot = step[1]
	if(islist(spot))
		T = town.turf_at(spot)
	else
		var/atom/target = step[1]
		if(QDELETED(target) || !isturf(get_turf(target)))
			steps = null
			return
		if(get_dist(H, target) > 1)
			go(H, target, /datum/ai_behavior/town_walk/up_to)
			return
		T = H.loc
	if(!T)
		steps.Cut(1, 2)
		return
	if(H.loc != T)
		for(var/mob/living/other in storey_contents(T, T))
			if(other.buckled) // the seat is taken
				steps = null
				blackboard["dwarf_next_think"] = world.time + 3 SECONDS
				return
		go(H, T, /datum/ai_behavior/town_walk)
		return
	steps.Cut(1, 2)
	if(islist(spot) && !H.buckled)
		H.setDir(spot[3])
	if(!step[2])
		return
	blackboard["dwarf_busy_until"] = world.time + 3 MINUTES
	INVOKE_ASYNC(src, PROC_REF(do_step), H, town, step)

/datum/ai_controller/dwarf/townsfolk/proc/go(mob/living/carbon/human/H, atom/target, behaviour)
	if(has_failed(target))
		steps = null
		blackboard["dwarf_next_think"] = world.time + 3 SECONDS
		return
	stand_up(H)
	// A long way goes by the well: the path search only looks so far.
	var/turf/well = GLOB.adventure?.centre
	if(get_dist(H, target) > 34 && well && get_dist(H, well) > 6)
		target = get_step(well, SOUTH)
		behaviour = /datum/ai_behavior/town_walk/up_to
		if(has_failed(target))
			steps = null
			return
	queue_behavior(behaviour, target)

/datum/ai_controller/dwarf/townsfolk/proc/do_step(mob/living/carbon/human/H, datum/town_life/town, list/step)
	var/done
	if(town.watched(H) || town.always_watched || step[2] == PROC_REF(act_sleep))
		done = call(src, step[2])(H, town, length(step) > 2 ? step[3] : null)
	else
		steps = null
		done = rest(H, town, TOWN_UNSEEN_WAIT)
	if(QDELETED(src))
		return
	if(!done)
		steps = null
	blackboard["dwarf_busy_until"] = 0

/datum/ai_controller/dwarf/townsfolk/proc/stand_up(mob/living/carbon/human/H)
	if(H.buckled)
		H.buckled.unbuckle_mob(H)

/// TRUE when what H is doing at where should stop.
/datum/ai_controller/dwarf/townsfolk/proc/disturbed(mob/living/carbon/human/H, datum/town_life/town, turf/where)
	return QDELETED(src) || QDELETED(H) || QDELETED(town) || pawn != H || H.stat != CONSCIOUS || H.loc != where || doing != town.part || town.calls(H) || blackboard["dwarf_threat"]

/// H stays where they are for seconds, longer while somebody talks to them. FALSE when
/// something took them away.
/datum/ai_controller/dwarf/townsfolk/proc/rest(mob/living/carbon/human/H, datum/town_life/town, seconds)
	var/turf/where = H.loc
	var/until = world.time + seconds SECONDS
	while(world.time < until)
		// Whoever sat down with nobody near is shown sitting to whoever comes.
		if(H.buckled && !H.limb_rig)
			H.limbs_sit()
		sleep(1 SECONDS)
		if(disturbed(H, town, where))
			return FALSE
		if(H.adventure_talkers)
			until = max(until, world.time + 3 SECONDS)
	return TRUE

/// H works at target for seconds. kind is what it looks like (limb_jobs.dm).
/datum/ai_controller/dwarf/townsfolk/proc/toil(mob/living/carbon/human/H, atom/target, seconds, kind)
	H.face_atom(target)
	H.limb_work_as(kind)
	return do_after(H, seconds SECONDS, target)

/// Goes to stand round whoever speaks at the well, and takes it in.
/datum/ai_controller/dwarf/townsfolk/proc/listen(mob/living/carbon/human/H, datum/town_life/town)
	steps = null
	var/turf/T = town.ring_spot(H)
	if(!T || has_failed(T))
		blackboard["dwarf_next_think"] = world.time + 2 SECONDS
		return
	if(H.loc != T)
		go(H, T, /datum/ai_behavior/town_walk)
		return
	stand_up(H)
	var/mob/living/speaker = town.speaker?.resolve()
	if(!speaker)
		return
	H.face_atom(speaker)
	// A word in the pauses, now and then.
	if(prob(12) && town.heard_until - world.time < 9 SECONDS)
		town.line(H, pick("No!", "Is that true?", "Go on.", "When was this?", "And then?", "Let them finish.", "I knew it.", "Who else was there?"), 7 SECONDS)

/// Walks to a spot itself.
/datum/ai_behavior/town_walk
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM
	required_distance = 0
	action_cooldown = 0.5 SECONDS

/// Walks up to a thing.
/datum/ai_behavior/town_walk/up_to
	required_distance = 1

/datum/ai_behavior/town_walk/setup(datum/ai_controller/controller, atom/target)
	. = ..()
	if(QDELETED(target))
		return FALSE
	controller.current_movement_target = target

/datum/ai_behavior/town_walk/perform(delta_time, datum/ai_controller/dwarf/townsfolk/controller, atom/target)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	if(QDELETED(target) || get_dist(H, target) <= required_distance)
		finish_action(controller, TRUE)
		return
	if(isturf(target) && !required_distance)
		for(var/mob/living/other in target)
			if(other.buckled) // somebody was quicker: live() looks for another seat
				finish_action(controller, TRUE)
				return
	// Danger, news or somebody who wants a word: stop and think again.
	var/datum/town_life/town = GLOB.adventure?.town
	if(H.adventure_talkers || controller.look_out(H) || (town && (controller.doing != town.part || (town.calls(H) && !(target in town.ring)))))
		finish_action(controller, TRUE)

/datum/ai_behavior/town_walk/finish_action(datum/ai_controller/dwarf/townsfolk/controller, succeeded)
	if(!succeeded)
		controller.note_failed(controller.current_movement_target)
	return ..()

// ---- what comes next ----------------------------------------------------------------------

/// This round's steps for H.
/datum/ai_controller/dwarf/townsfolk/proc/next_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/list/resident = H.adventure_role
	var/role = resident["role"]
	var/list/tidy = tool_steps(H, town)
	if(tidy)
		return tidy
	if(!length(steps) && role != "grocer" && role != "baker" && role != "gardener" && carried(H, /obj/item/food))
		return TOWN_STEP_AT(H, PROC_REF(act_eat_up)) // a meal somebody called them away from
	if(role == "guard" && (town.part == TOWN_WORK || resident["watch"] == (town.part == TOWN_NIGHT ? 1 : 2)))
		return guard_steps(H, town)
	if(town.part == TOWN_NIGHT)
		if(resident["bed"])
			return TOWN_STEP(resident["bed"], PROC_REF(act_sleep))
		return resident["seat"] ? TOWN_STEP(resident["seat"], PROC_REF(act_sit), 60) : null
	if(town.part == TOWN_EVENING)
		return evening_steps(H, town)
	switch(role)
		if("leader")
			return leader_steps(H, town)
		if("trader", "grocer", "outfitter")
			return TOWN_STEP(town.spot("stall", resident["stall"]), PROC_REF(act_sell), "stall [resident["stall"]]")
		if("smith")
			return smith_steps(H, town)
		if("bowyer")
			return bowyer_steps(H, town)
		if("weaver")
			return weaver_steps(H, town)
		if("baker")
			return baker_steps(H, town)
		if("innkeeper")
			return innkeeper_steps(H, town)
		if("performer")
			return performer_steps(H, town)
		if("gardener")
			return gardener_steps(H, town)
		if("woodcutter")
			return woodcutter_steps(H, town)
		if("herder")
			return herder_steps(H, town)
		if("carrier")
			return carrier_steps(H, town)
		if("wanderer", "traveller")
			return wanderer_steps(H, town)
		if("retired adventurer")
			return TOWN_STEP(town.spot("tavern bench") || town.any("bench", H), PROC_REF(act_sit), 60)
	return villager_steps(H, town)

/// Tools are for work: whoever stops lays them down where they will find them in the
/// morning, and takes them up again before anything else. Null when there is nothing to do.
/datum/ai_controller/dwarf/townsfolk/proc/tool_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/role = H.adventure_role["role"]
	if(role == "guard" || role == "wanderer")
		return null
	if(town.part != (role == "performer" ? TOWN_EVENING : TOWN_WORK) && town.part != TOWN_WORK)
		if(!sling_tools(H))
			var/list/where = (role == "smith" || role == "bowyer") ? town.spot("smith goods") : (H.adventure_role["table"] || town.spot("guest table"))
			if(where && town.turf_at(where) != put_by_at)
				return TOWN_STEP(where, PROC_REF(act_put_by))
		return null
	for(var/i in 1 to length(tools))
		var/obj/item/tool = tools[i]
		if(QDELETED(tool) || tool.loc == H)
			continue
		if(tool.adventure_owner == H.real_name && isturf(tool.loc) && !has_failed(tool))
			return TOWN_STEP_AT(tool, PROC_REF(act_take_up), tool)
		// Somebody made off with it: there is another in the chest at home.
		if(!isturf(tool.loc) && length(H.get_empty_held_indexes()) && (tool.type in outfit_hands))
			tools[i] = new tool.type(H.loc)
			H.put_in_hands(tools[i])
	return null

/// Hangs the tools in H's hands on the belt or the back. FALSE when some have to be laid
/// down somewhere instead.
/datum/ai_controller/dwarf/townsfolk/proc/sling_tools(mob/living/carbon/human/H)
	. = TRUE
	for(var/obj/item/I in H.held_items)
		if(!(I in tools))
			continue
		var/slung = FALSE
		for(var/slot in list(ITEM_SLOT_BELT, ITEM_SLOT_BACK, ITEM_SLOT_SUITSTORE))
			if((I.slot_flags & slot) && H.equip_to_slot_if_possible(I, slot, disable_warning = TRUE, bypass_equip_delay_self = TRUE))
				slung = TRUE
				break
		if(!slung)
			. = FALSE

/datum/ai_controller/dwarf/townsfolk/proc/act_put_by(mob/living/carbon/human/H, datum/town_life/town)
	var/turf/T = get_step(H, H.dir)
	put_by_at = H.loc
	for(var/obj/item/I in H.held_items)
		if(!(I in tools))
			continue
		if(!lay(H, I, T))
			return FALSE
		put_by_at = null
		I.adventure_owner = H.real_name
		I.AddElement(/datum/element/adventure_kept)
	return rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_take_up(mob/living/carbon/human/H, datum/town_life/town, obj/item/tool)
	if(QDELETED(tool) || !isturf(tool.loc) || get_dist(H, tool) > 1)
		return FALSE
	H.face_atom(tool)
	tool.RemoveElement(/datum/element/adventure_kept)
	tool.adventure_owner = null
	return take(H, tool) && rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/evening_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/list/resident = H.adventure_role
	switch(resident["role"])
		if("innkeeper")
			return innkeeper_steps(H, town)
		if("performer")
			return TOWN_STEP(town.spot("stage"), PROC_REF(act_perform), 20)
		if("wanderer", "traveller")
			return wanderer_steps(H, town)
		if("leader")
			return TOWN_STEP(resident["seat"], PROC_REF(act_sup), 40)
		if("trader", "grocer", "outfitter")
			// The goods go home before their keeper goes out.
			var/table = "stall [resident["stall"]]"
			if(length(town.goods_on(table)))
				return TOWN_STEP(town.spot("stall", resident["stall"]), PROC_REF(act_pack_up), table)
	var/list/seat = resident["seat"]
	if(!seat)
		return TOWN_STEP(town.any("bench", H), PROC_REF(act_sit), 60)
	var/in_tavern = FALSE
	for(var/list/spot as anything in town.spots["tavern seat"])
		in_tavern ||= spot[1] == seat[1] && spot[2] == seat[2]
	if(!in_tavern)
		return TOWN_STEP(seat, PROC_REF(act_sup), 40)
	// A few drinks each, fetched from the bar when there is room at it. In between some get up
	// and dance.
	if(cups < 3 && prob(70))
		var/list/bar = town.any("bar front", H)
		if(bar)
			return TOWN_STEP(bar, PROC_REF(act_take_cup)) + TOWN_STEP(seat, PROC_REF(act_drink), 4) + TOWN_STEP(bar, PROC_REF(act_return_cup))
	if(prob(25) && town.any("dance", H))
		return TOWN_STEP(town.any("dance", H), PROC_REF(act_dance)) + TOWN_STEP(seat, PROC_REF(act_sit), 30)
	return TOWN_STEP(seat, PROC_REF(act_sit), 40)

// ---- acts anybody does --------------------------------------------------------------------

/datum/ai_controller/dwarf/townsfolk/proc/act_wait(mob/living/carbon/human/H, datum/town_life/town, seconds)
	if(H.adventure_role?["role"] in list("smith", "baker"))
		town.greet_customer(H)
	return rest(H, town, seconds)

/// Sits down on the chair they stand at.
/datum/ai_controller/dwarf/townsfolk/proc/take_seat(mob/living/carbon/human/H)
	var/obj/structure/chair/chair = storey_locate(/obj/structure/chair, H.loc, H)
	if(!chair || H.buckled == chair)
		return !!chair
	if(!length(chair.buckled_mobs))
		chair.buckle_mob(H, check_loc = FALSE)
	return H.buckled == chair

/datum/ai_controller/dwarf/townsfolk/proc/act_sit(mob/living/carbon/human/H, datum/town_life/town, seconds)
	take_seat(H)
	small_talk(H, town)
	return rest(H, town, seconds + rand(0, 10))

/// Lies in bed until morning.
/datum/ai_controller/dwarf/townsfolk/proc/act_sleep(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/structure/bed/bed = storey_locate(/obj/structure/bed, H.loc, H)
	if(bed && H.buckled != bed && !length(bed.buckled_mobs))
		bed.buckle_mob(H, check_loc = FALSE)
	return rest(H, town, 60)

/// Something H holds that is not one of their own tools.
/datum/ai_controller/dwarf/townsfolk/proc/carried(mob/living/carbon/human/H, type = /obj/item)
	for(var/obj/item/I in H.held_items)
		if(istype(I, type) && !(I in tools))
			return I

/// Puts by whatever is in the way of taking something up: tools go on the belt or the back.
/datum/ai_controller/dwarf/townsfolk/proc/free_hand(mob/living/carbon/human/H)
	if(length(H.get_empty_held_indexes()))
		return TRUE
	sling_tools(H)
	if(length(H.get_empty_held_indexes()))
		return TRUE
	var/obj/item/other = carried(H)
	return other && H.dropItemToGround(other)

/datum/ai_controller/dwarf/townsfolk/proc/take(mob/living/carbon/human/H, obj/item/I)
	if(QDELETED(I) || !free_hand(H))
		return FALSE
	if(isturf(I.loc))
		H.limb_touch(I)
	return H.put_in_hands(I)

/// The day has moved on: what they carried for the work they did stays here, and a cup on
/// the table they drank at.
/datum/ai_controller/dwarf/townsfolk/proc/act_put_down(mob/living/carbon/human/H, datum/town_life/town)
	var/turf/table = get_step(H, H.dir)
	if(!storey_locate_at(/obj/structure/table, table))
		table = H.loc
	for(var/obj/item/I in H.held_items)
		if(!(I in tools))
			lay(H, I, table)
	return TRUE

/// Lays what H carries down at T.
/datum/ai_controller/dwarf/townsfolk/proc/lay(mob/living/carbon/human/H, obj/item/I, turf/T)
	if(!I || !T || !H.transferItemToLoc(I, T))
		return FALSE
	H.limb_act_at(T, storey_locate_at(/obj/structure/table, T) ? "put" : "put low")
	I.pixel_x = I.base_pixel_x + rand(-5, 5)
	I.pixel_y = I.base_pixel_y + rand(-2, 6)
	return TRUE

/// Puts what H carries on show on the table called name. What has lain there longest is
/// put away when it is full.
/datum/ai_controller/dwarf/townsfolk/proc/act_show(mob/living/carbon/human/H, datum/town_life/town, name)
	var/obj/item/I = carried(H)
	if(!I)
		return TRUE
	var/list/there = town.goods_on(name)
	var/turf/T = town.free_ware_spot(name)
	if(length(there) >= TOWN_WARES || !T)
		var/obj/item/oldest = there[1]
		T = get_turf(oldest)
		qdel(oldest)
	if(!lay(H, I, T))
		return FALSE
	I.AddElement(/datum/element/adventure_ware)
	if(carried(H))
		return act_show(H, town, name)
	return rest(H, town, 2)

/// A word to whoever is near, now and then.
/datum/ai_controller/dwarf/townsfolk/proc/small_talk(mob/living/carbon/human/H, datum/town_life/town, chance = 30)
	if(QDELETED(town) || !prob(chance))
		return FALSE
	var/role = H.adventure_role["role"]
	return town.line(H, pick((town.state.is_elven() && elf_town_lines(role, town.part)) || town_lines(role, town.part)), 15 SECONDS)

/// What people say over their work, by their job.
/proc/town_lines(role, part)
	var/static/list/evening = list("Good beer tonight.", "Play that one again!", "My back says it's going to rain.", "Whose round is it?", "I'm for my bed soon.", "Did you hear what they asked for a goat last market?",
		"There were lights on the hill again.", "Sit down, there's room.", "I'll finish the roof tomorrow. I said so yesterday, too.")
	if(part == TOWN_EVENING && !(role in list("guard", "innkeeper", "performer", "wanderer", "traveller")))
		return evening
	switch(role)
		if("leader")
			return list("The road needs mending before winter.", "Who is next?", "I want the count of the grain by evening.", "Tell the guards I want to see them.")
		if("trader")
			return list("Blades and axes! Try the edge yourself.", "I bought this one off a caravan guard.", "Look all you like.", "Good iron, honest price.")
		if("grocer")
			return list("Bread, baked this morning!", "Carrots, pulled today!", "Sausage for the road?", "Mind the flies.")
		if("outfitter")
			return list("Boots! Your feet will thank you.", "Leather that turns a knife.", "A torch burns longer than you'd think.", "Bandages. Better to have them.")
		if("smith")
			return list("Stand back, that's hot.", "Hold still, you.", "More heat.", "That'll do.")
		if("baker")
			return list("Another batch.", "Mind the oven.", "The flour's coarse this week.")
		if("innkeeper")
			return list("What'll it be?", "Wipe your feet.", "There's a bed free, if you need one.", "One at a time!")
		if("performer")
			return list("This one is about a fisher and the moon.", "Any requests?", "You'll know the words to this.")
		if("gardener")
			return list("Slugs. Always slugs.", "Another week and these are ready.", "Keep off the beds, please.")
		if("woodcutter")
			return list("Mind the splinters.", "This one's all knots.", "They burn it faster than I can split it.")
		if("herder")
			return list("Easy, girl.", "Shut that gate!", "Two eggs. Lazy birds.")
		if("carrier")
			return list("Watch your feet, it's full.", "One more trip.", "Heavy as ever.")
		if("guard")
			return list("All quiet.", "Move along.", "I see you.", "Nothing on the road.")
		if("wanderer")
			return list("I've slept in worse.", "You look like you're going somewhere.", "Sharp enough. It always is.")
		if("traveller")
			return list("Is it far, would you say?", "They told me to wait for company.", "My feet are not made for this.")
		if("retired adventurer")
			return list("I saw a dragon once. From very far away.", "These days I only fight the stairs.", "The road was longer when I was young.")
	return list("Morning.", "Have you seen my hen?", "They say the harvest will be good.", "I must see to the roof.", "How's your mother?")

// ---- the leader -------------------------------------------------------------------------

/// Receives people at the head of the hall's table. Once a day they tell the news at the
/// well, and now and then they look in on the smith and the market.
/datum/ai_controller/dwarf/townsfolk/proc/leader_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/list/seat = H.adventure_role["seat"]
	if(town.news_day != town.day && town.minute > 4)
		return TOWN_STEP(town.spot("speaker"), PROC_REF(act_tell_news)) + TOWN_STEP(seat, PROC_REF(act_sit), 60)
	if(round_number % 4 == 3)
		var/list/visit = town.any("customer", H)
		if(visit)
			return TOWN_STEP(visit, PROC_REF(act_look_at_goods)) + TOWN_STEP(seat, PROC_REF(act_sit), 60)
	return TOWN_STEP(seat, PROC_REF(act_sit), 60)

/// Stands at the well and tells what is new, a line at a time, while people gather.
/datum/ai_controller/dwarf/townsfolk/proc/act_tell_news(mob/living/carbon/human/H, datum/town_life/town)
	town.news_day = town.day
	var/list/news = list(pick("Come here, everybody! There is news.", "Listen, all of you!", "A word, please! Gather round."))
	var/list/heard = town.state.rumours
	if(length(heard))
		news += pick(heard)
	else
		news += pick("The carters say the road is clear as far as the river.", "The harvest was counted. There is enough for the winter.", "A caravan is expected within the week.")
	news += pick("Keep your doors shut at night until we know more.", "If you see anything strange on the road, tell the guards.", "That is all I know. Ask me if you want to help.")
	news += pick("That was all. Back to it.", "Thank you. Off you go.")
	for(var/i in 1 to length(news))
		town.hear(H)
		town.next_line = 0
		town.line(H, news[i], 6 SECONDS)
		// People need time to come over before the first word of it.
		if(!rest(H, town, i == 1 ? 9 : 7))
			return FALSE
	town.heard_until = world.time
	return TRUE

/datum/ai_controller/dwarf/townsfolk/proc/act_look_at_goods(mob/living/carbon/human/H, datum/town_life/town)
	town.line(H, pick("Is this new?", "How is trade?", "What do you ask for this?", "Send some of that to the hall."))
	return rest(H, town, 8)

/// Eats what lies on the table in front of them.
/datum/ai_controller/dwarf/townsfolk/proc/act_sup(mob/living/carbon/human/H, datum/town_life/town, seconds)
	take_seat(H)
	var/turf/table = get_step(H, H.dir)
	var/obj/item/food/food = storey_locate_at(/obj/item/food, table)
	if(food && !food.rotten && H.nutrition < NUTRITION_LEVEL_FULL && take(H, food))
		if(!rest(H, town, 3))
			return FALSE
		food.melee_attack_chain(H, H)
		if(!rest(H, town, 5))
			return FALSE
		if(!QDELETED(food) && food.loc == H)
			lay(H, food, table)
	small_talk(H, town)
	return rest(H, town, seconds)

/datum/ai_controller/dwarf/townsfolk/proc/act_eat_up(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/food/food = carried(H, /obj/item/food)
	for(var/i in 1 to 6)
		if(QDELETED(food) || food.loc != H || H.nutrition >= NUTRITION_LEVEL_FULL)
			break
		food.melee_attack_chain(H, H)
		if(!rest(H, town, 3))
			return FALSE
	if(!QDELETED(food) && food.loc == H)
		H.dropItemToGround(food)
	return TRUE

// ---- selling ------------------------------------------------------------------------------

/// Minds the stall: sets out what is missing, straightens the rest, calls out.
/datum/ai_controller/dwarf/townsfolk/proc/act_sell(mob/living/carbon/human/H, datum/town_life/town, table)
	town.greet_customer(H)
	var/turf/T = length(town.goods_on(table)) < 5 && town.free_ware_spot(table)
	if(T)
		var/obj/item/I = adventure_make_good(pick(town.stall_goods(H.adventure_role["role"])), H.loc)
		if(!take(H, I) || !rest(H, town, 2) || !lay(H, I, T))
			return FALSE
		I.AddElement(/datum/element/adventure_ware)
		return rest(H, town, 1)
	switch(round_number % 3)
		if(0)
			var/list/goods = town.goods_on(table)
			if(length(goods))
				var/obj/item/I = pick(goods)
				H.face_atom(I)
				if(!do_after(H, 3 SECONDS, I))
					return FALSE
				I.pixel_x = I.base_pixel_x + rand(-5, 5)
				var/list/spot = town.spot("stall", H.adventure_role["stall"])
				H.setDir(spot[3])
		if(1)
			small_talk(H, town, 80)
	return rest(H, town, rand(8, 15))

/// Puts the goods away for the night, one after the other.
/datum/ai_controller/dwarf/townsfolk/proc/act_pack_up(mob/living/carbon/human/H, datum/town_life/town, table)
	for(var/obj/item/I as anything in town.goods_on(table))
		H.face_atom(I)
		if(!rest(H, town, 1.5) || QDELETED(I) || !isturf(I.loc))
			return FALSE
		if(take(H, I))
			qdel(I)
	return TRUE

// ---- the smith ----------------------------------------------------------------------------

/datum/ai_controller/dwarf/townsfolk/proc/smith_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/structure/forge/forge = locate() in town.front_of(town.spot("forge"))
	var/obj/structure/anvil/anvil = locate() in town.front_of(town.spot("anvil"))
	var/obj/item/tongs/tongs = locate() in tools
	if(!forge || !anvil || !tongs)
		return null
	. = list()
	. += fire_steps(H, town.spot("forge fuel"), forge, forge.fuel < 80, forge.working)
	if(anvil.current_ingot) // gone cold, or left there
		. += TOWN_STEP(town.spot("anvil"), PROC_REF(act_lift), anvil)
	else if(!length(tongs.contents))
		. += TOWN_STEP(town.spot("ingots"), PROC_REF(act_take_ingot))
	. += TOWN_STEP(town.spot("forge"), PROC_REF(act_heat), forge)
	. += TOWN_STEP(town.spot("anvil"), PROC_REF(act_hammer), anvil)
	. += TOWN_STEP(town.spot("quench"), PROC_REF(act_quench))
	. += TOWN_STEP(town.spot("smith goods"), PROC_REF(act_show), "smith table")
	. += TOWN_STEP(town.spot("smith goods"), PROC_REF(act_wait), 10)

/// Feeds a fire that is low, and lights one that went out with a torch off the wall.
/datum/ai_controller/dwarf/townsfolk/proc/fire_steps(mob/living/carbon/human/H, list/where, obj/structure/fire, low, burning)
	. = list()
	if(low)
		. += TOWN_STEP(where, PROC_REF(act_stoke), fire)
	var/obj/item/torch = carried(H, /obj/item/flashlight/fueled/torch) // from a round that was broken off
	if(burning && !torch)
		return
	for(var/obj/structure/sconce/sconce in view(7, fire))
		if(torch ? sconce.torch : !sconce.torch?.on)
			continue
		if(!torch)
			. += TOWN_STEP_AT(sconce, PROC_REF(act_take_torch), sconce)
		if(!burning)
			. += TOWN_STEP(where, PROC_REF(act_light), fire)
		. += TOWN_STEP_AT(sconce, PROC_REF(act_hang_torch), sconce)
		return

/datum/ai_controller/dwarf/townsfolk/proc/act_take_torch(mob/living/carbon/human/H, datum/town_life/town, obj/structure/sconce/sconce)
	if(!sconce.torch || !free_hand(H))
		return FALSE
	H.face_atom(sconce)
	var/obj/item/torch = sconce.torch
	if(H.get_active_held_item())
		H.swap_hand()
	H.limb_touch(sconce)
	sconce.attack_hand(H)
	return (torch in H.held_items) && rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_hang_torch(mob/living/carbon/human/H, datum/town_life/town, obj/structure/sconce/sconce)
	var/obj/item/torch = carried(H, /obj/item/flashlight/fueled/torch)
	if(!torch)
		return FALSE
	H.face_atom(sconce)
	if(!sconce.torch)
		H.limb_use(sconce, torch)
		sconce.attackby(torch, H)
	return rest(H, town, 1)

/// Feeds a fire from the pile of wood in front of H.
/datum/ai_controller/dwarf/townsfolk/proc/act_stoke(mob/living/carbon/human/H, datum/town_life/town, obj/structure/fire)
	var/obj/item/stack/sheet/planks/pile = storey_locate_at(/obj/item/stack/sheet/planks, get_step(H, H.dir))
	if(!pile || !free_hand(H))
		return FALSE
	var/obj/item/stack/some = pile.split_stack(H, min(pile.amount, 8))
	if(!some || !rest(H, town, 1))
		return FALSE
	H.limb_use(fire, some)
	fire.attackby(some, H)
	H.face_atom(fire)
	return rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_light(mob/living/carbon/human/H, datum/town_life/town, obj/structure/fire)
	var/obj/item/torch = carried(H, /obj/item/flashlight/fueled/torch)
	if(!torch)
		return FALSE
	H.face_atom(fire)
	if(!rest(H, town, 1))
		return FALSE
	H.limb_use(fire, torch)
	fire.attackby(torch, H)
	return rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_take_ingot(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/tongs/tongs = locate() in tools
	var/obj/item/ingot/ingot = storey_locate_at(/obj/item/ingot, get_step(H, H.dir))
	if(!ingot)
		for(var/obj/item/ingot/near in range(1, H))
			ingot = near
	if(!ingot || !dwarf_ai_wield(H, tongs))
		return FALSE
	H.limb_touch(ingot)
	ingot.attackby(tongs, H)
	return rest(H, town, 1) && length(tongs.contents)

/// Takes a cold ingot back off the anvil.
/datum/ai_controller/dwarf/townsfolk/proc/act_lift(mob/living/carbon/human/H, datum/town_life/town, obj/structure/anvil/anvil)
	var/obj/item/tongs/tongs = locate() in tools
	if(!anvil.current_ingot || !dwarf_ai_wield(H, tongs))
		return FALSE
	H.limb_use(anvil, tongs)
	anvil.attackby(tongs, H)
	return rest(H, town, 1) && length(tongs.contents)

/datum/ai_controller/dwarf/townsfolk/proc/act_heat(mob/living/carbon/human/H, datum/town_life/town, obj/structure/forge/forge)
	var/obj/item/tongs/tongs = locate() in tools
	if(!length(tongs.contents) || !dwarf_ai_wield(H, tongs))
		return FALSE
	forge.attackby(tongs, H)
	var/obj/item/ingot/ingot = locate() in tongs
	return ingot?.heattemp > 0

/// Lays the hot ingot on the anvil, picks what to make of it and hammers it out.
/datum/ai_controller/dwarf/townsfolk/proc/act_hammer(mob/living/carbon/human/H, datum/town_life/town, obj/structure/anvil/anvil)
	var/obj/item/tongs/tongs = locate() in tools
	var/obj/item/smithing_hammer/hammer = locate() in tools
	if(!hammer || !dwarf_ai_wield(H, tongs))
		return FALSE
	H.limb_use(anvil, tongs)
	anvil.attackby(tongs, H)
	var/obj/item/ingot/ingot = anvil.current_ingot
	if(!ingot || !dwarf_ai_wield(H, hammer))
		return FALSE
	ingot.recipe ||= SSmaterials.smithing_recipes_type[pick(/datum/smithing_recipe/pot, /datum/smithing_recipe/baking_sheet, /datum/smithing_recipe/metal_cup,
		/datum/smithing_recipe/light_plate_helmet, /datum/smithing_recipe/plate_gloves, /datum/smithing_recipe/plate_boots, /datum/smithing_recipe/tongs, /datum/smithing_recipe/torch_fixture)]
	while(ingot.progress_current <= ingot.progress_need)
		if(!rest(H, town, 1) || anvil.current_ingot != ingot || ingot.heattemp <= 0)
			return FALSE
		H.face_atom(anvil)
		anvil.hit(H, hammer)
	small_talk(H, town, 15)
	if(!rest(H, town, 1) || !dwarf_ai_wield(H, tongs))
		return FALSE
	H.limb_use(anvil, tongs)
	anvil.attackby(tongs, H)
	return length(tongs.contents)

/// Cools the finished work in the barrel and takes it up.
/datum/ai_controller/dwarf/townsfolk/proc/act_quench(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/tongs/tongs = locate() in tools
	var/obj/structure/barrel/barrel = storey_locate_at(/obj/structure/barrel, get_step(H, H.dir))
	if(!barrel || !dwarf_ai_wield(H, tongs))
		return FALSE
	if(barrel.reagents.total_volume < 20)
		return FALSE // the carrier is on the way
	var/turf/T = barrel.loc
	var/list/before = T.contents.Copy()
	H.limb_use(barrel, tongs)
	barrel.attackby(tongs, H)
	if(!rest(H, town, 1))
		return FALSE
	var/list/made = T.contents - before
	for(var/obj/item/I in made)
		if(carried(H)) // a few of a kind: one to show, the others are packed away
			qdel(I)
		else
			take(H, I)
	return !!carried(H)

// ---- the baker ----------------------------------------------------------------------------

/datum/ai_controller/dwarf/townsfolk/proc/baker_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/structure/oven/oven = locate() in town.front_of(town.spot("oven"))
	if(!oven)
		return null
	. = list()
	. += fire_steps(H, town.spot("oven fuel"), oven, oven.fuel < 60, oven.working)
	if(length(town.goods_on("bread table")) >= 4)
		// Enough on the shelf: two loaves go to the grocer's stall.
		var/stall = 0
		for(var/list/resident as anything in GLOB.fortress.adventure_place["residents"])
			if(resident["role"] == "grocer" && !resident["dead"])
				stall = resident["stall"]
		if(stall)
			. += TOWN_STEP(town.spot("bread"), PROC_REF(act_take_goods), "bread table")
			. += TOWN_STEP(town.spot("customer", stall), PROC_REF(act_show), "stall [stall]")
			return
	// A round broken off left the loaves in the oven, or the sheet wherever it was put down.
	var/turf/table = town.front_of(town.spot("dough"))
	if(length(oven.contents) || storey_locate(/obj/item/transfer_food/sheet, oven.loc, oven))
		return TOWN_STEP(town.spot("oven"), PROC_REF(act_bake), oven) + TOWN_STEP(town.spot("bread"), PROC_REF(act_show), "bread table") + TOWN_STEP(town.spot("oven"), PROC_REF(act_take_sheet)) + TOWN_STEP(town.spot("dough"), PROC_REF(act_put_back_sheet))
	for(var/obj/item/food/dish/bread/loaf in range(5, table)) // more came out of the oven than two hands hold
		if(isturf(loaf.loc) && !(locate(/obj/structure/table) in loaf.loc) && !has_failed(loaf))
			return TOWN_STEP_AT(loaf, PROC_REF(act_gather)) + TOWN_STEP(town.spot("bread"), PROC_REF(act_show), "bread table")
	if(!storey_locate_at(/obj/item/reagent_containers/glass/baking_sheet, table))
		for(var/obj/item/reagent_containers/glass/baking_sheet/sheet in range(5, table))
			if(isturf(sheet.loc))
				return TOWN_STEP_AT(sheet, PROC_REF(act_take_sheet)) + TOWN_STEP(town.spot("dough"), PROC_REF(act_put_back_sheet))
	. += TOWN_STEP(town.spot("bakery water"), PROC_REF(act_fetch_water))
	. += TOWN_STEP(town.spot("flour"), PROC_REF(act_take_flour))
	. += TOWN_STEP(town.spot("dough"), PROC_REF(act_knead))
	. += TOWN_STEP(town.spot("oven"), PROC_REF(act_bake), oven)
	. += TOWN_STEP(town.spot("bread"), PROC_REF(act_show), "bread table")
	. += TOWN_STEP(town.spot("oven"), PROC_REF(act_take_sheet))
	. += TOWN_STEP(town.spot("dough"), PROC_REF(act_put_back_sheet))
	. += TOWN_STEP(town.spot("bread"), PROC_REF(act_wait), 10)

/// The first thing of this type within reach of H, on a table or the floor.
/datum/ai_controller/dwarf/townsfolk/proc/within_reach(mob/living/carbon/human/H, type)
	for(var/obj/item/I in H.held_items)
		if(istype(I, type))
			return I
	for(var/turf/T in range(1, H))
		var/obj/item/found = storey_locate_at(type, T)
		if(found)
			return found

/// Fills the pot with water from the barrel and puts it back on the table.
/datum/ai_controller/dwarf/townsfolk/proc/act_fetch_water(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/reagent_containers/glass/cooking_pot/pot = within_reach(H, /obj/item/reagent_containers/glass/cooking_pot)
	var/obj/structure/barrel/barrel = locate() in range(1, H)
	if(!pot || !barrel)
		return FALSE
	var/turf/table = isturf(pot.loc) ? pot.loc : town.front_of(town.spot("dough"))
	var/missing = 20 - pot.reagents.get_reagent_amount(/datum/reagent/water)
	if(missing > 0)
		if(!take(H, pot))
			return FALSE
		H.face_atom(barrel)
		if(!do_after(H, 2 SECONDS, barrel))
			return FALSE
		pot.amount_per_transfer_from_this = missing
		pot.attack_obj(barrel, H, "right=1")
		return lay(H, pot, table) && pot.reagents.get_reagent_amount(/datum/reagent/water) >= 20
	return TRUE

/datum/ai_controller/dwarf/townsfolk/proc/act_take_flour(mob/living/carbon/human/H, datum/town_life/town)
	for(var/obj/item/reagent_containers/glass/sack/sack in range(1, H))
		if(sack.reagents.get_reagent_amount(/datum/reagent/flour/barley) >= 40)
			return take(H, sack) && rest(H, town, 1)
	return FALSE

/// Pours the flour in with the water, kneads what comes of it and lays it on the sheet.
/datum/ai_controller/dwarf/townsfolk/proc/act_knead(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/reagent_containers/glass/cooking_pot/pot = within_reach(H, /obj/item/reagent_containers/glass/cooking_pot)
	var/obj/item/reagent_containers/glass/baking_sheet/sheet = within_reach(H, /obj/item/reagent_containers/glass/baking_sheet)
	var/obj/item/reagent_containers/glass/sack/sack = carried(H, /obj/item/reagent_containers/glass/sack)
	if(!pot || !sheet || !sack)
		return FALSE
	// A lump of dough for every measure of flour.
	sack.amount_per_transfer_from_this = 20
	H.face_atom(pot)
	for(var/i in 1 to 2)
		H.limb_act_at(pot, "tip in")
		sack.attack_obj(pot, H)
		sack.update_appearance()
		if(!rest(H, town, 1))
			return FALSE
	lay(H, sack, town.front_of(town.spot("flour")))
	var/list/dough = list()
	for(var/turf/T in range(1, H))
		for(var/obj/item/food/dough/lump in storey_contents(T, T))
			dough += lump
	if(!length(dough) || !toil(H, dough[1], 5, "press"))
		return FALSE
	for(var/obj/item/food/dough/lump as anything in dough)
		if(length(sheet.contents) < 2)
			lump.forceMove(sheet)
	sheet.update_appearance()
	return take(H, sheet) && length(sheet.contents)

/// Bakes what is on the sheet, waits for it and takes the loaves out.
/datum/ai_controller/dwarf/townsfolk/proc/act_bake(mob/living/carbon/human/H, datum/town_life/town, obj/structure/oven/oven)
	var/obj/item/reagent_containers/glass/baking_sheet/sheet = carried(H, /obj/item/reagent_containers/glass/baking_sheet)
	if(sheet)
		if(!oven.working || length(oven.contents))
			return FALSE
		H.limb_use(oven, sheet)
		oven.attackby(sheet, H)
	var/obj/item/transfer_food/sheet/loaves
	for(var/i in 1 to 16)
		if(!rest(H, town, 1))
			return FALSE
		loaves = storey_locate(/obj/item/transfer_food/sheet, oven.loc, oven)
		if(loaves)
			break
	if(!loaves || !take(H, loaves))
		return FALSE
	loaves.attack_self(H)
	small_talk(H, town)
	// The loaves lie at their feet. The hot sheet joins them for now.
	var/obj/item/reagent_containers/glass/baking_sheet/empty = carried(H, /obj/item/reagent_containers/glass/baking_sheet)
	if(empty)
		H.dropItemToGround(empty)
	for(var/obj/item/food/dish/bread/loaf in storey_contents(H.loc, H))
		if(length(H.get_empty_held_indexes()))
			H.put_in_hands(loaf)
	return !!carried(H, /obj/item/food/dish/bread)

/datum/ai_controller/dwarf/townsfolk/proc/act_take_sheet(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/reagent_containers/glass/baking_sheet/sheet = within_reach(H, /obj/item/reagent_containers/glass/baking_sheet)
	return sheet && take(H, sheet) && rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_put_back_sheet(mob/living/carbon/human/H, datum/town_life/town)
	return lay(H, carried(H, /obj/item/reagent_containers/glass/baking_sheet), town.front_of(town.spot("dough")))

/// Takes two things off the table called name.
/datum/ai_controller/dwarf/townsfolk/proc/act_take_goods(mob/living/carbon/human/H, datum/town_life/town, name)
	for(var/obj/item/I as anything in town.goods_on(name))
		if(length(H.get_empty_held_indexes()))
			H.put_in_hands(I)
	return !!carried(H) && rest(H, town, 1)

// ---- the tavern ---------------------------------------------------------------------------

/datum/ai_controller/dwarf/townsfolk/proc/innkeeper_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/turf/bar = town.front_of(town.spot("bar"))
	for(var/turf/T in range(1, bar))
		for(var/obj/item/reagent_containers/glass/cup/cup in storey_contents(T, T))
			if(!cup.reagents.total_volume)
				return TOWN_STEP(town.spot("bar"), PROC_REF(act_take_empty)) + TOWN_STEP(town.spot("tap"), PROC_REF(act_draw_beer)) + TOWN_STEP(town.spot("bar"), PROC_REF(act_put_on_bar))
	return TOWN_STEP(town.spot("bar"), PROC_REF(act_wipe_bar))

/datum/ai_controller/dwarf/townsfolk/proc/act_take_empty(mob/living/carbon/human/H, datum/town_life/town)
	for(var/turf/T in range(1, H))
		for(var/obj/item/reagent_containers/glass/cup/cup in storey_contents(T, T))
			if(!cup.reagents.total_volume)
				return take(H, cup) && rest(H, town, 1)
	return FALSE

/datum/ai_controller/dwarf/townsfolk/proc/act_draw_beer(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/reagent_containers/glass/cup/cup = carried(H, /obj/item/reagent_containers/glass/cup)
	var/obj/structure/barrel/barrel = storey_locate_at(/obj/structure/barrel, get_step(H, H.dir))
	if(!cup || !barrel)
		return FALSE
	if(barrel.reagents.total_volume < 50) // a fresh cask is opened
		barrel.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer, 250)
	if(!do_after(H, 3 SECONDS, barrel))
		return FALSE
	cup.amount_per_transfer_from_this = 15
	cup.attack_obj(barrel, H, "right=1")
	return cup.reagents.total_volume > 0

/datum/ai_controller/dwarf/townsfolk/proc/act_put_on_bar(mob/living/carbon/human/H, datum/town_life/town)
	return lay(H, carried(H, /obj/item/reagent_containers/glass/cup), get_step(H, pick(H.dir, turn(H.dir, 45), turn(H.dir, -45)))) && rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_wipe_bar(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/structure/table/bar = storey_locate_at(/obj/structure/table, get_step(H, H.dir))
	small_talk(H, town)
	if(bar && !toil(H, bar, 3, "scrub"))
		return FALSE
	return rest(H, town, rand(5, 12))

/// Takes a full cup off the bar, or waits for one.
/datum/ai_controller/dwarf/townsfolk/proc/act_take_cup(mob/living/carbon/human/H, datum/town_life/town)
	for(var/i in 1 to 10)
		for(var/turf/T in range(1, H))
			for(var/obj/item/reagent_containers/glass/cup/cup in storey_contents(T, T))
				if(cup.reagents.total_volume)
					cups++
					return take(H, cup) && rest(H, town, 1)
		if(!rest(H, town, 3))
			return FALSE
	return FALSE

/// Sits down with the cup and empties it, a gulp at a time.
/datum/ai_controller/dwarf/townsfolk/proc/act_drink(mob/living/carbon/human/H, datum/town_life/town, gulps)
	take_seat(H)
	for(var/i in 1 to gulps)
		if(!rest(H, town, rand(8, 16)))
			return FALSE
		small_talk(H, town, 20)
		if(!sip(H))
			break
	return TRUE

/// One gulp from the cup in hand. FALSE when there is none left.
/datum/ai_controller/dwarf/townsfolk/proc/sip(mob/living/carbon/human/H)
	var/obj/item/reagent_containers/glass/cup/cup = carried(H, /obj/item/reagent_containers/glass/cup)
	if(!cup?.reagents.total_volume)
		return FALSE
	cup.melee_attack_chain(H, H)
	return TRUE

/datum/ai_controller/dwarf/townsfolk/proc/act_return_cup(mob/living/carbon/human/H, datum/town_life/town)
	lay(H, carried(H, /obj/item/reagent_containers/glass/cup), get_step(H, H.dir))
	return rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_dance(mob/living/carbon/human/H, datum/town_life/town)
	GLOB.fortress.visitor_show(H, "dancer")
	return rest(H, town, 12)

/datum/ai_controller/dwarf/townsfolk/proc/performer_steps(mob/living/carbon/human/H, datum/town_life/town)
	// In the market while people shop, in the tavern to learn a new tune.
	if(round_number % 3 && town.count("bench"))
		return TOWN_STEP(town.spot("bench"), PROC_REF(act_perform), 40)
	return TOWN_STEP(town.spot("stage"), PROC_REF(act_perform), 40)

/// Plays the lute, sitting if there is a seat.
/datum/ai_controller/dwarf/townsfolk/proc/act_perform(mob/living/carbon/human/H, datum/town_life/town, seconds)
	take_seat(H)
	var/obj/item/lute/lute = locate() in tools
	if(lute)
		dwarf_ai_wield(H, lute)
	small_talk(H, town)
	for(var/i in 1 to seconds / 10)
		GLOB.fortress.visitor_show(H, "bard")
		if(!rest(H, town, 10))
			return FALSE
	return TRUE

/// Sits in the tavern with a cup, the weapon in reach on the table.
/datum/ai_controller/dwarf/townsfolk/proc/wanderer_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/list/seat = H.adventure_role["seat"]
	if(!carried(H, /obj/item/reagent_containers/glass/cup) && town.count("bar front") && round_number % 3 == 0)
		return TOWN_STEP(town.any("bar front", H), PROC_REF(act_take_cup)) + TOWN_STEP(seat, PROC_REF(act_sit_armed), 40)
	return TOWN_STEP(seat, PROC_REF(act_sit_armed), 40)

/datum/ai_controller/dwarf/townsfolk/proc/act_sit_armed(mob/living/carbon/human/H, datum/town_life/town, seconds)
	take_seat(H)
	var/turf/table = get_step(H, H.dir)
	var/obj/item/weapon = dwarf_ai_weapon(H)
	if(weapon && storey_locate_at(/obj/structure/table, table) && lay(H, weapon, table))
		weapon.adventure_owner = H.real_name
		weapon.AddElement(/datum/element/adventure_kept)
	small_talk(H, town)
	for(var/i in 1 to 3)
		if(!rest(H, town, seconds / 3))
			return FALSE
		sip(H)
	return TRUE

/// Somebody's own, lying where they can reach it. Nobody takes it under the eyes of the town.
/datum/element/adventure_kept
	element_flags = ELEMENT_DETACH

/datum/element/adventure_kept/Attach(datum/target)
	. = ..()
	if(!isitem(target))
		return ELEMENT_INCOMPATIBLE
	RegisterSignal(target, COMSIG_ATOM_ATTACK_HAND, PROC_REF(on_hand), override = TRUE)

/datum/element/adventure_kept/Detach(datum/source)
	. = ..()
	UnregisterSignal(source, COMSIG_ATOM_ATTACK_HAND)

/datum/element/adventure_kept/proc/on_hand(obj/item/source, mob/living/user)
	SIGNAL_HANDLER
	if(!source.adventure_owner)
		return
	for(var/mob/living/carbon/human/H in view(5, source))
		if(H == user || H.stat != CONSCIOUS || !H.adventure_role)
			continue
		if(H.real_name == source.adventure_owner)
			to_chat(user, span_warning("[H] lays a hand on [source]. \"That's mine.\""))
		else
			to_chat(user, span_warning("[H] shakes their head at you. [source] is [source.adventure_owner]'s."))
		return COMPONENT_CANCEL_ATTACK_CHAIN

/// H has been hired: empties the cup, takes the weapon off the table and gets up.
/datum/adventure_state/proc/rise_and_follow(mob/living/carbon/human/H)
	var/turf/table = get_step(H, H.dir)
	var/obj/item/reagent_containers/glass/cup/cup = locate() in H.held_items
	if(cup)
		if(cup.reagents.total_volume)
			cup.melee_attack_chain(H, H)
			sleep(1 SECONDS)
		if(!QDELETED(H) && !QDELETED(cup) && cup.loc == H)
			H.transferItemToLoc(cup, table)
		sleep(1 SECONDS)
	if(QDELETED(H))
		return
	var/obj/item/weapon
	for(var/obj/item/I in storey_contents(table, table))
		if(I.adventure_owner == H.real_name)
			weapon = I
	if(weapon && !dwarf_ai_weapon(H))
		weapon.RemoveElement(/datum/element/adventure_kept)
		weapon.adventure_owner = null
		H.put_in_hands(weapon)
		sleep(1 SECONDS)
	if(QDELETED(H))
		return
	if(H.buckled)
		H.buckled.unbuckle_mob(H)
	var/datum/ai_controller/dwarf/controller = H.ai_controller
	if(istype(controller))
		controller.blackboard["dwarf_busy_until"] = 0

// ---- fields, wood and water -----------------------------------------------------------------

/// Harvests and sows by the farming AI's rules (dwarf_farming.dm), weeds in between and
/// carries what is ripe to the grocer.
/datum/ai_controller/dwarf/townsfolk/proc/gardener_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/list/garden = town.spot("garden")
	var/turf/middle = town.turf_at(garden)
	if(!middle)
		return villager_steps(H, town)
	if(get_dist(H, middle) > 9)
		return TOWN_STEP(garden, PROC_REF(act_wait), 1)
	if(dwarf_ai_farm(H, src))
		return null
	if(round_number % 3 == 0)
		for(var/obj/item/growable/crop in range(7, middle))
			if(!istype(crop, /obj/item/growable/seeds) && isturf(crop.loc) && !(locate(/obj/structure/table) in crop.loc))
				var/stall = 0
				for(var/list/resident as anything in GLOB.fortress.adventure_place["residents"])
					if(resident["role"] == "grocer")
						stall = resident["stall"]
				if(stall)
					return TOWN_STEP_AT(crop, PROC_REF(act_gather)) + TOWN_STEP(town.spot("customer", stall), PROC_REF(act_show), "stall [stall]")
	var/list/plots = list()
	for(var/obj/structure/farm_plot/plot in range(9, middle))
		if(plot.myplant && !plot.weeded)
			plots += plot
	if(length(plots))
		var/obj/structure/farm_plot/plot = pick(plots)
		var/list/beside = town.spot_beside(plot, H)
		if(beside)
			return TOWN_STEP(beside, PROC_REF(act_weed), plot)
	return TOWN_STEP(garden, PROC_REF(act_wait), 12)

/datum/ai_controller/dwarf/townsfolk/proc/act_weed(mob/living/carbon/human/H, datum/town_life/town, obj/structure/farm_plot/plot)
	var/obj/item/hoe/hoe = locate() in tools
	if(QDELETED(plot) || !hoe || !dwarf_ai_wield(H, hoe))
		return FALSE
	H.face_atom(plot)
	plot.attackby(hoe, H)
	small_talk(H, town, 15)
	return rest(H, town, 2)

/// Picks up what lies here, two armfuls at most.
/datum/ai_controller/dwarf/townsfolk/proc/act_gather(mob/living/carbon/human/H, datum/town_life/town)
	free_hand(H)
	for(var/turf/T in range(1, H))
		for(var/obj/item/I in storey_contents(T, T))
			if((istype(I, /obj/item/growable) && !istype(I, /obj/item/growable/seeds)) || istype(I, /obj/item/food/egg) || (istype(I, /obj/item/food/dish/bread) && !storey_locate_at(/obj/structure/table, T)))
				if(length(H.get_empty_held_indexes()))
					H.limb_touch(I)
					H.put_in_hands(I)
	return !!carried(H) && rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/woodcutter_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/turf/block = town.turf_at(town.spot("chopping"))
	if(!block)
		return villager_steps(H, town)
	if(get_dist(H, block) > 6 && !carried(H))
		return TOWN_STEP(town.spot("chopping"), PROC_REF(act_wait), 1)
	var/obj/item/stack/sheet/planks/pile = locate() in town.front_of(town.spot("planks"))
	if(pile?.amount >= 25 && round_number % 4 == 0)
		// The fires get theirs, and the bowyer.
		var/fire = pick(town.spot("bow wood") ? "bow wood" : "forge fuel", "oven fuel")
		if(town.spot(fire))
			return TOWN_STEP(town.spot("planks"), PROC_REF(act_take_planks), 15) + TOWN_STEP(town.spot(fire), PROC_REF(act_stack_planks))
	var/obj/item/log/log
	var/obj/item/log/large/trunk
	for(var/obj/item/log/found in range(5, block))
		if(!isturf(found.loc))
			continue
		if(istype(found, /obj/item/log/large))
			trunk = found
		else
			log = found
	if(log)
		return TOWN_STEP_AT(log, PROC_REF(act_take_log)) + TOWN_STEP(town.spot("chopping"), PROC_REF(act_split)) + TOWN_STEP(town.spot("planks"), PROC_REF(act_stack_planks)) + TOWN_STEP(town.spot("planks"), PROC_REF(act_wait), 8)
	if(trunk)
		var/list/beside = town.spot_beside(trunk, H)
		if(beside)
			return TOWN_STEP(beside, PROC_REF(act_split_trunk), trunk)
	if(town.state.is_elven()) // they fell no trees
		return TOWN_STEP(town.spot("chopping"), PROC_REF(act_wait), 15)
	// None left: out among the trees.
	var/obj/structure/plant/tree/nearest
	for(var/obj/structure/plant/tree/tree in range(18, block))
		if(tree.growthstage >= 5 && !has_failed(tree) && (!nearest || get_dist(tree, H) < get_dist(nearest, H)))
			nearest = tree
	if(nearest)
		return TOWN_STEP_AT(nearest, PROC_REF(act_fell), nearest) + TOWN_STEP_AT(nearest.loc, PROC_REF(act_take_log)) + TOWN_STEP(town.spot("logs"), PROC_REF(act_drop))
	return TOWN_STEP(town.spot("chopping"), PROC_REF(act_wait), 15)

/// Takes a log in both arms. The axe goes on the back.
/datum/ai_controller/dwarf/townsfolk/proc/act_take_log(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/log/log
	for(var/obj/item/log/found in range(1, H))
		if(!log || istype(log, /obj/item/log/large))
			log = found
	var/obj/item/axe = dwarf_ai_tool(H, TOOL_AXE)
	if(axe && (axe in H.held_items))
		H.equip_to_slot_if_possible(axe, ITEM_SLOT_BACK, disable_warning = TRUE, bypass_equip_delay_self = TRUE)
	if(!log || !H.put_in_hands(log))
		return FALSE
	return rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_drop(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/I = carried(H)
	return I && H.transferItemToLoc(I, get_step(H, H.dir)) && rest(H, town, 1)

/// Stands the log up in front of them, splits it and picks up the planks.
/datum/ai_controller/dwarf/townsfolk/proc/act_split(mob/living/carbon/human/H, datum/town_life/town)
	var/turf/block = get_step(H, H.dir)
	var/obj/item/log/log = carried(H, /obj/item/log)
	if(!log || !H.transferItemToLoc(log, block))
		return FALSE
	var/obj/item/axe = dwarf_ai_tool(H, TOOL_AXE)
	if(!axe || !dwarf_ai_wield(H, axe))
		return FALSE
	log.attackby(axe, H)
	if(!QDELETED(log))
		return FALSE
	small_talk(H, town, 15)
	var/obj/item/stack/sheet/planks/planks = storey_locate_at(/obj/item/stack/sheet/planks, block)
	return planks && take(H, planks)

/datum/ai_controller/dwarf/townsfolk/proc/act_split_trunk(mob/living/carbon/human/H, datum/town_life/town, obj/item/log/large/trunk)
	var/obj/item/axe = dwarf_ai_tool(H, TOOL_AXE)
	if(QDELETED(trunk) || !axe || !dwarf_ai_wield(H, axe))
		return FALSE
	H.face_atom(trunk)
	trunk.attackby(axe, H)
	return QDELETED(trunk)

/datum/ai_controller/dwarf/townsfolk/proc/act_fell(mob/living/carbon/human/H, datum/town_life/town, obj/structure/plant/tree/tree)
	var/obj/item/axe = dwarf_ai_tool(H, TOOL_AXE)
	var/turf/where = H.loc
	if(!axe || !dwarf_ai_wield(H, axe))
		return FALSE
	for(var/i in 1 to 6)
		if(QDELETED(tree))
			return TRUE
		H.face_atom(tree)
		tree.try_chop(axe, H)
		if(disturbed(H, town, where))
			return FALSE
	return QDELETED(tree)

/datum/ai_controller/dwarf/townsfolk/proc/act_take_planks(mob/living/carbon/human/H, datum/town_life/town, amount)
	var/obj/item/stack/sheet/planks/pile = storey_locate_at(/obj/item/stack/sheet/planks, get_step(H, H.dir))
	if(!pile || !free_hand(H))
		return FALSE
	return pile.split_stack(H, min(pile.amount, amount)) && rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_stack_planks(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/stack/sheet/planks/planks = carried(H, /obj/item/stack/sheet/planks)
	var/turf/T = get_step(H, H.dir)
	if(!planks)
		return FALSE
	var/obj/item/stack/sheet/planks/pile = storey_locate_at(/obj/item/stack/sheet/planks, T)
	if(pile && pile.amount < pile.max_amount && planks.can_merge(pile))
		planks.merge(pile)
	if(!QDELETED(planks) && planks.loc == H)
		H.transferItemToLoc(planks, T)
	return rest(H, town, 1)

/// Draws water at the well and pours it in whichever barrel is the emptiest.
/datum/ai_controller/dwarf/townsfolk/proc/carrier_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/list/emptiest
	var/least = 0.95
	for(var/list/spot as anything in town.spots["barrel"])
		var/obj/structure/barrel/barrel = locate() in town.front_of(spot)
		var/turf/T = town.turf_at(spot)
		if(!barrel || !T || has_failed(T))
			continue
		var/share = barrel.reagents.total_volume / barrel.reagents.maximum_volume
		if(share < least)
			least = share
			emptiest = spot
	. = list()
	var/obj/item/reagent_containers/glass/bucket/bucket = carried(H, /obj/item/reagent_containers/glass/bucket)
	if(!emptiest)
		if(bucket)
			. += TOWN_STEP(town.spot("well"), PROC_REF(act_hang_bucket))
		var/list/seat = town.any("bench", H) || H.adventure_role["table"]
		return . + TOWN_STEP(seat, PROC_REF(act_sit), 25)
	if(!bucket?.reagents.total_volume)
		. += TOWN_STEP(town.spot("well"), PROC_REF(act_draw_water))
	. += TOWN_STEP(emptiest, PROC_REF(act_pour_water))
	. += TOWN_STEP(town.spot("well"), PROC_REF(act_hang_bucket))
	. += TOWN_STEP(town.spot("well"), PROC_REF(act_wait), 5)

/datum/ai_controller/dwarf/townsfolk/proc/act_draw_water(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/structure/well/well = storey_locate_at(/obj/structure/well, get_step(H, H.dir))
	if(!well || !act_hang_bucket(H, town))
		return FALSE
	var/obj/item/reagent_containers/glass/bucket/bucket = locate() in well
	if(!bucket || !free_hand(H))
		return FALSE
	if(bucket.reagents.total_volume < bucket.volume)
		well.attack_hand(H)
	if(QDELETED(bucket) || bucket.reagents.total_volume < bucket.volume || H.incapacitated())
		return FALSE
	if(H.get_active_held_item())
		H.swap_hand()
	well.attack_hand(H)
	return bucket.loc == H

/// Puts the bucket back on its rope.
/datum/ai_controller/dwarf/townsfolk/proc/act_hang_bucket(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/structure/well/well = storey_locate_at(/obj/structure/well, get_step(H, H.dir))
	var/obj/item/reagent_containers/glass/bucket/bucket = carried(H, /obj/item/reagent_containers/glass/bucket)
	if(!well)
		return FALSE
	if(bucket)
		H.limb_use(well, bucket)
		well.attackby(bucket, H)
		if(bucket.loc == H) // somebody else's hangs there
			H.dropItemToGround(bucket)
	return TRUE

/datum/ai_controller/dwarf/townsfolk/proc/act_pour_water(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/reagent_containers/glass/bucket/bucket = carried(H, /obj/item/reagent_containers/glass/bucket)
	var/obj/structure/barrel/barrel = storey_locate_at(/obj/structure/barrel, get_step(H, H.dir))
	if(!bucket || !barrel || !do_after(H, 2 SECONDS, barrel))
		return FALSE
	bucket.amount_per_transfer_from_this = bucket.volume
	bucket.attack_obj(barrel, H)
	small_talk(H, town, 20)
	return TRUE

/// Goes in to the animals, milks and gathers eggs, and takes them where they are wanted.
/datum/ai_controller/dwarf/townsfolk/proc/herder_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/turf/pen = town.turf_at(town.spot("pen"))
	if(!pen)
		return villager_steps(H, town)
	var/obj/item/reagent_containers/glass/bucket/bucket = locate() in tools
	if(bucket?.reagents.total_volume >= 40 && town.spot("milk"))
		return TOWN_STEP(town.spot("milk"), PROC_REF(act_pour_milk)) + TOWN_STEP(town.spot("pen"), PROC_REF(act_wait), 1)
	if(get_dist(H, pen) > 7)
		return TOWN_STEP(town.spot("pen"), PROC_REF(act_wait), 1)
	var/list/animals = list()
	for(var/mob/living/simple_animal/animal in range(8, pen))
		if(animal.stat != CONSCIOUS || animal.party_animal || !animal.tame)
			continue
		animals += animal
		if(animal.milk_most && animal.milk && animal.gender == FEMALE && !animal.young && !has_failed(animal))
			return TOWN_STEP_AT(animal, PROC_REF(act_milk), animal)
	var/obj/item/food/egg/egg = locate() in range(5, pen)
	if(egg && !has_failed(egg) && round_number % 2)
		for(var/list/resident as anything in GLOB.fortress.adventure_place["residents"])
			if(resident["role"] == "grocer" && !resident["dead"])
				return TOWN_STEP_AT(egg, PROC_REF(act_gather)) + TOWN_STEP(town.spot("customer", resident["stall"]), PROC_REF(act_show), "stall [resident["stall"]]")
	// Feed is scattered while the flock is small enough to feed.
	if(round_number % 3 == 0 && length(animals) < 12)
		return TOWN_STEP(town.spot("feed"), PROC_REF(act_take_grain)) + (length(animals) ? TOWN_STEP_AT(pick(animals), PROC_REF(act_feed)) : list())
	if(length(animals))
		var/mob/living/simple_animal/animal = pick(animals)
		return TOWN_STEP_AT(animal, PROC_REF(act_stroke), animal)
	return TOWN_STEP(town.spot("pen"), PROC_REF(act_wait), 15)

/datum/ai_controller/dwarf/townsfolk/proc/act_milk(mob/living/carbon/human/H, datum/town_life/town, mob/living/simple_animal/goat)
	var/obj/item/reagent_containers/glass/bucket/bucket = locate() in tools
	if(!bucket || QDELETED(goat) || !goat.Adjacent(H) || !dwarf_ai_wield(H, bucket))
		return FALSE
	H.face_atom(goat)
	small_talk(H, town)
	// Held by the collar, or it walks off in the middle.
	H.start_pulling(goat)
	goat.attackby(bucket, H)
	H.stop_pulling()
	return !goat.milk

/datum/ai_controller/dwarf/townsfolk/proc/act_pour_milk(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/reagent_containers/glass/bucket/bucket = locate() in tools
	var/obj/structure/barrel/barrel = storey_locate_at(/obj/structure/barrel, get_step(H, H.dir))
	if(!bucket || !barrel || !dwarf_ai_wield(H, bucket) || !do_after(H, 2 SECONDS, barrel))
		return FALSE
	bucket.amount_per_transfer_from_this = bucket.volume
	bucket.attack_obj(barrel, H)
	if(bucket.reagents.total_volume) // the barrel is full, so it goes to whoever is thirsty
		bucket.reagents.clear_reagents()
		bucket.update_appearance()
	return TRUE

/datum/ai_controller/dwarf/townsfolk/proc/act_take_grain(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/growable/barley/grain = locate() in range(1, H)
	if(!grain)
		if(town.minute > 3)
			return FALSE
		grain = new(H.loc) // the day's feed, brought over in the morning
	return take(H, grain) && rest(H, town, 1)

/datum/ai_controller/dwarf/townsfolk/proc/act_feed(mob/living/carbon/human/H, datum/town_life/town)
	var/obj/item/growable/barley/grain = carried(H, /obj/item/growable/barley)
	for(var/mob/living/simple_animal/animal in range(1, H))
		if(!grain || !dwarf_ai_wield(H, grain))
			return FALSE
		H.face_atom(animal)
		H.limb_act_at(animal, "hold out")
		animal.attackby(grain, H)
		if(QDELETED(grain))
			return rest(H, town, 3)
	return FALSE

/// Looks an animal over.
/datum/ai_controller/dwarf/townsfolk/proc/act_stroke(mob/living/carbon/human/H, datum/town_life/town, mob/living/simple_animal/animal)
	if(QDELETED(animal))
		return FALSE
	H.face_atom(animal)
	H.a_intent = INTENT_HELP
	if(animal.Adjacent(H))
		H.limb_act_at(animal, "reach")
		animal.attack_hand(H)
	small_talk(H, town, 20)
	return rest(H, town, rand(5, 10))

// ---- guards and the others --------------------------------------------------------------------

/// The same round every time: the gate, one side of the square, the hall, the other side and
/// back. Two on it walk it from opposite ends.
/datum/ai_controller/dwarf/townsfolk/proc/guard_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/watch = H.adventure_role["watch"]
	var/spots = town.count("round")
	if(!spots)
		return null
	if(watch == 3 && town.part == TOWN_WORK) // the third keeps the gate
		return TOWN_STEP(town.spot("gate", 2) || town.spot("gate"), PROC_REF(act_watch), 30)
	. = list()
	for(var/i in 1 to spots)
		var/at = watch % 2 ? i : (i + round(spots / 2) - 1) % spots + 1
		. += TOWN_STEP(town.spot("round", at), PROC_REF(act_watch), 6)

/datum/ai_controller/dwarf/townsfolk/proc/act_watch(mob/living/carbon/human/H, datum/town_life/town, seconds)
	// A lantern after dark.
	var/obj/item/flashlight/fueled/lantern/lantern = locate() in H.get_equipped_items()
	if(lantern?.fuel && lantern.on != (town.part != TOWN_WORK))
		lantern.attack_self(H)
	small_talk(H, town, 12)
	return rest(H, town, seconds + rand(0, 4))

/// Shops, eats at home, sits with the neighbours.
/datum/ai_controller/dwarf/townsfolk/proc/villager_steps(mob/living/carbon/human/H, datum/town_life/town)
	var/list/resident = H.adventure_role
	var/list/table = resident["table"]
	switch(round_number % 3)
		if(0)
			for(var/list/other as anything in GLOB.fortress.adventure_place["residents"])
				if(other["role"] != "grocer" || other["dead"] || !(locate(/obj/item/food) in town.goods_on("stall [other["stall"]]")))
					continue
				. = TOWN_STEP(town.spot("customer", other["stall"]), PROC_REF(act_buy), "stall [other["stall"]]")
				if(table)
					. += TOWN_STEP(table, PROC_REF(act_eat_at_home), 20)
				return
		if(1)
			var/list/porch = town.any("porch", H)
			if(porch)
				return TOWN_STEP(porch, PROC_REF(act_sit), 30)
	return TOWN_STEP(town.any("bench", H) || table || resident["bed"], PROC_REF(act_sit), 30)

/datum/ai_controller/dwarf/townsfolk/proc/act_buy(mob/living/carbon/human/H, datum/town_life/town, name)
	town.line(H, pick("Is that fresh?", "One of those, please.", "What's good today?", "The same as yesterday."))
	if(!rest(H, town, 4))
		return FALSE
	for(var/obj/item/food/food in town.goods_on(name))
		if(get_dist(H, food) <= 1 && take(H, food))
			return rest(H, town, 1)
	return FALSE

/datum/ai_controller/dwarf/townsfolk/proc/act_eat_at_home(mob/living/carbon/human/H, datum/town_life/town, seconds)
	take_seat(H)
	var/obj/item/food/food = carried(H, /obj/item/food)
	if(food && H.nutrition < NUTRITION_LEVEL_FULL)
		if(!rest(H, town, 2))
			return FALSE
		food.melee_attack_chain(H, H)
	if(!QDELETED(food) && food?.loc == H)
		lay(H, food, get_step(H, H.dir))
	return rest(H, town, seconds)

#undef TOWN_STEP
#undef TOWN_STEP_AT
#undef TOWN_UNSEEN_WAIT
#undef TOWN_WARES
