// Who does what first. Left alone every dwarf takes the first work there is, which is digging,
// so a fortress would starve beside its half-laid farm. The overseer gives some of them a duty:
// work of one kind they look for before any other. Labors set by players still decide who may.

/// How long the fortress leans on one kind of work after somebody asked for it.
#define OVERSEER_FOCUS_TIME (12 MINUTES)

/datum/overseer
	/// The kind of work asked for lately (one of overseer_duties()), or null, and until when it counts.
	var/tmp/focus
	var/tmp/focus_until = 0

/// Duty = list(the labor it takes, the professions it suits, what it is called).
/proc/overseer_duties()
	var/static/list/duties = list(
		"farm" = list(FORTRESS_LABOR_FARM, list("Farmer", "Cook"), "growing food"),
		"build" = list(FORTRESS_LABOR_WORKSHOP, list("Blacksmith", "Woodcutter", "Mason"), "building and furnishing"),
		"make" = list(FORTRESS_LABOR_WORKSHOP, list("Mason", "Woodcutter", "Blacksmith"), "the workshops"),
		"haul" = list(FORTRESS_LABOR_TIDY, list("Cook", "Farmer"), "carrying goods to the stores"),
		"dig" = list(FORTRESS_LABOR_MINE, list("Miner"), "digging"))
	return duties

/// Leans on work of this kind for a while. Returns TRUE when there is such work.
/datum/overseer/proc/set_focus(duty)
	if(!(duty in overseer_duties()))
		return FALSE
	focus = duty
	focus_until = world.time + OVERSEER_FOCUS_TIME
	assign_duties()
	return TRUE

/// How many hands each kind of work should have before the rest, of so many.
/datum/overseer/proc/hands_wanted(hands)
	. = list("farm" = 0, "make" = 0, "build" = 0, "haul" = 0)
	if(count_rooms("farm"))
		.["farm"] = 1 + round(hands / 10)
		if(stocks["food"] < hands * 6)
			.["farm"]++
		for(var/datum/overseer_room/room as anything in rooms)
			if(room.plan == "farm" && room.stage == OVERSEER_FURNISHING)
				.["farm"]++
				break
	if(length(own_orders) || short_of("planks") || short_of("bricks"))
		.["make"] = 1 + round(hands / 5)
	if(open_blueprints())
		.["build"] = 1 + round(hands / 5)
	if(length(GLOB.fortress.stockpiles))
		.["haul"] = round(hands / 8)
	if(focus && world.time < focus_until)
		.[focus] += 1 + round(hands / 4)

/// TRUE while one of its orders is for something of metal.
/datum/overseer/proc/forging_wanted()
	for(var/path in own_orders)
		if(!ispath(path, /obj/item/statue) && !ispath(path, /obj/item/ingot))
			return TRUE
	return FALSE

/// The best farmer among those, or null when nobody is better at it than the rest.
/datum/overseer/proc/best_grower(list/people)
	RETURN_TYPE(/mob/living/carbon/human)
	var/best = 0
	for(var/mob/living/carbon/human/H as anything in people)
		if(!can_work_labor(H, FORTRESS_LABOR_FARM))
			continue
		var/rank = H.get_skill_level(/datum/skill/farming) * 2 + (H.ai_controller.blackboard["dwarf_first_work"] == "farm")
		if(rank > best)
			best = rank
			. = H

/// H lays tool down for somebody who has the time to use it.
/datum/overseer/proc/leave_tool(mob/living/carbon/human/H, obj/item/tool)
	if(!tool)
		return
	if(dwarf_ai_is_stowed(H, tool))
		dwarf_ai_withdraw_stowed(H, tool, H.ai_controller)
	if(tool in H.held_items)
		H.dropItemToGround(tool)

/// TRUE for who carries the tongs.
/proc/dwarf_ai_has_tongs(mob/living/carbon/human/H)
	return (locate(/obj/item/tongs) in H.held_items) || (locate(/obj/item/tongs) in dwarf_ai_stowed_items(H))

/// The one of people with the hardest pick, while rock is marked that a common pick doesn't bite, or null.
/datum/overseer/proc/deep_digger(list/people)
	RETURN_TYPE(/mob/living/carbon/human)
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/hard = list()
	for(var/key in fort.designations)
		var/kind = fort.designations[key]
		var/list/spot = kind == DESIGNATE_CHOP ? null : fort.designation_spot_cached(key)
		var/storey = spot ? designation_rock_storey(kind, spot[2]) : 0
		if(spot && !dwarf_ai_pick_bites(1, storey))
			hard |= storey
	var/hardest = 0
	for(var/mob/living/carbon/human/H as anything in people)
		var/obj/item/pick = dwarf_ai_tool(H, TOOL_PICKAXE)
		if(!pick || pick.hardness <= hardest || !can_work_labor(H, FORTRESS_LABOR_MINE))
			continue
		for(var/storey in hard)
			if(dwarf_ai_pick_bites(pick.hardness, storey))
				hardest = pick.hardness
				. = H
				break

/datum/overseer/proc/assign_duties()
	var/list/free = list()
	var/list/kept = list()
	var/hands = 0
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD || H.is_child() || !dwarf_ai_running(H))
			continue
		hands++
		free += H
	var/list/wanted = hands_wanted(hands)
	var/list/duties = overseer_duties()
	// Somebody always digs and does what comes along.
	var/most = max(hands - 2, round(hands / 2))
	// Whoever knows most of farming farms: clumsy hands lose the seeds.
	var/mob/living/carbon/human/grower = wanted["farm"] && most > 0 ? best_grower(free) : null
	if(grower)
		grower.ai_controller.blackboard["dwarf_first_work"] = "farm"
		kept["farm"]++
		most--
		free -= grower
		if(length(free) && wanted["build"])
			leave_tool(grower, dwarf_ai_tool(grower, TOOL_BUILDER_HAMMER))
	// Whoever has a pick that goes into the deeper rock digs there, whatever else they could do.
	for(var/i in 1 to hard_picks_wanted())
		var/mob/living/carbon/human/digger = most > 0 ? deep_digger(free) : null
		if(!digger)
			break
		// The smith who made it leaves it to somebody else and goes on forging.
		if(length(free) > 2 && forging_wanted() && dwarf_ai_has_tongs(digger))
			leave_tool(digger, dwarf_ai_tool(digger, TOOL_PICKAXE))
			break
		digger.ai_controller.blackboard["dwarf_first_work"] = "dig"
		most--
		free -= digger
		if(length(free) && wanted["build"])
			leave_tool(digger, dwarf_ai_tool(digger, TOOL_BUILDER_HAMMER))
	// Only who has the builder's hammer can put things together, so they build while there is anything to.
	for(var/mob/living/carbon/human/H as anything in free.Copy())
		if(kept["build"] < wanted["build"] && most > 0 && dwarf_ai_tool(H, TOOL_BUILDER_HAMMER) && can_work_labor(H, duties["build"][1]))
			H.ai_controller.blackboard["dwarf_first_work"] = "build"
			kept["build"]++
			most--
			free -= H
	// Nobody else can forge anything while one of them has the tongs.
	if(forging_wanted())
		for(var/mob/living/carbon/human/H as anything in free.Copy())
			if(most <= 0 || !can_work_labor(H, duties["make"][1]) || !dwarf_ai_has_tongs(H))
				continue
			H.ai_controller.blackboard["dwarf_first_work"] = "make"
			kept["make"]++
			most--
			free -= H
			break
	// The same goes for who has the axe while planks are short, and the chisel while bricks are.
	for(var/what in list("planks", "bricks"))
		if(!short_of(what))
			continue
		for(var/mob/living/carbon/human/H as anything in free.Copy())
			if(kept["make"] >= wanted["make"] || most <= 0 || !dwarf_ai_tool(H, what == "planks" ? TOOL_AXE : TOOL_CHISEL) || !can_work_labor(H, duties["make"][1]))
				continue
			H.ai_controller.blackboard["dwarf_first_work"] = "make"
			kept["make"]++
			most--
			free -= H
			break
	// Whoever has a duty keeps it while it is wanted, so that nobody runs to and fro between two.
	for(var/mob/living/carbon/human/H as anything in free.Copy())
		var/duty = H.ai_controller.blackboard["dwarf_first_work"]
		if(duty && kept[duty] < wanted[duty] && can_work_labor(H, duties[duty][1]) && most > 0)
			kept[duty]++
			most--
			free -= H
		else
			H.ai_controller.blackboard["dwarf_first_work"] = null
	for(var/duty in wanted)
		var/list/suited = duties[duty][2]
		while(kept[duty] < wanted[duty] && most > 0)
			// The profession that suits it best comes first, a miner last.
			var/mob/living/carbon/human/best
			var/best_rank = INFINITY
			for(var/mob/living/carbon/human/H as anything in free)
				if(!can_work_labor(H, duties[duty][1]))
					continue
				var/rank = suited.Find(H.fortress_profession) || (H.fortress_profession == "Miner" ? 100 : 50)
				if(rank < best_rank)
					best_rank = rank
					best = H
			if(!best)
				break
			best.ai_controller.blackboard["dwarf_first_work"] = duty
			kept[duty]++
			most--
			free -= best
	free_orders()

/// TRUE for who has other work first than the overseer's orders.
/proc/dwarf_ai_too_busy_for(mob/living/carbon/human/H, datum/job_order/order)
	var/duty = H.ai_controller?.blackboard["dwarf_first_work"]
	return duty && duty != "make" && order.poster_name == "the fortress" && !order.standing && GLOB.fortress.overseer?.enabled

/// Orders of its own that somebody took up who has other work now go back on the board.
/datum/overseer/proc/free_orders()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/path in own_orders)
		var/datum/job_order/order = fort.orders[own_orders[path]]
		var/mob/living/carbon/human/H = order?.state == JOB_ORDER_CLAIMED && fort.dwarf_by_key(order.claimant_key)
		if(H && dwarf_ai_running(H) && dwarf_ai_too_busy_for(H, order))
			fort.unclaim_order(H, order)


/// Looks for work of the kind H was given. Returns TRUE when it queued something.
/proc/dwarf_ai_first_work(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/duty = controller.blackboard["dwarf_first_work"]
	if(!duty || !GLOB.fortress?.overseer?.enabled || !can_work_labor(H, overseer_duties()[duty][1]))
		return FALSE
	switch(duty)
		if("farm")
			return dwarf_ai_farm(H, controller) || dwarf_ai_compost(H, controller) || dwarf_ai_lay_plots(H, controller, GLOB.fortress.overseer)
		if("make") // The workshops' orders themselves come from dwarf_ai_craft().
			return dwarf_ai_go_to_workshop(H, controller) || dwarf_ai_stock_up(H, controller)
		if("build")
			return dwarf_ai_build_blueprint(H, controller)
		if("haul")
			return dwarf_ai_haul_goods(H, controller)
		if("dig")
			return dwarf_ai_labour(H, controller) || (length(GLOB.fortress.designations) && dwarf_ai_by_the_stairs(H, controller))
	return FALSE

#undef OVERSEER_FOCUS_TIME
