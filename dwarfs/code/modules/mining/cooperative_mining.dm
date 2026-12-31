/// Active cooperative mining sessions keyed by site/action string -> /datum/coop_mining_session.
GLOBAL_LIST_EMPTY(coop_mining_sessions)

/// One miner actively swinging a tool inside a cooperative mining session.
/datum/coop_mining_worker
	var/mob/miner
	var/atom/miner_loc
	var/obj/item/tool
	var/datum/progressbar/progbar
	var/solo_delay = 1
	var/contributed = 0
	var/last_time = 0

/datum/coop_mining_worker/Destroy()
	miner = null
	miner_loc = null
	tool = null
	progbar = null
	return ..()

/// Shared progress pool for two or more miners working the same rock, stair, channel, or floor phase.
/datum/coop_mining_session
	var/site_key
	var/progress = 0
	var/completed = FALSE
	var/list/active_workers = list()

/datum/coop_mining_session/Destroy()
	active_workers.Cut()
	return ..()

/// Updates every active participant's overhead progress bar to the shared 0..100 completion step.
/datum/coop_mining_session/proc/sync_progressbars()
	var/bar_step = completed ? 100 : clamp(round(progress * 100, 1), 0, 99)
	for(var/datum/coop_mining_worker/W as anything in active_workers)
		if(!QDELETED(W.progbar))
			W.progbar.update(bar_step)

/// Snapshots the active crew on completion, keeping work shares normalized to 1.0 and picking the best yield miner.
/datum/coop_mining_session/proc/build_crew(datum/coop_mining_worker/finisher_worker)
	var/datum/coop_mining_crew/crew = new
	crew.finisher = finisher_worker.miner
	crew.best_miner = finisher_worker.miner
	var/best_score = coop_mining_yield_score(finisher_worker.miner)
	var/list/valid_workers = list()
	var/total_contributed = 0
	for(var/datum/coop_mining_worker/W as anything in active_workers)
		if(W != finisher_worker)
			if(QDELETED(W.miner) || W.miner.loc != W.miner_loc || W.miner.get_active_held_item() != W.tool || HAS_TRAIT(W.miner, TRAIT_INCAPACITATED))
				continue
		valid_workers += W
		total_contributed += max(W.contributed, 0)
	for(var/datum/coop_mining_worker/W as anything in valid_workers)
		var/share = total_contributed > 0 ? (max(W.contributed, 0) / total_contributed) : (W == finisher_worker ? 1 : 0)
		crew.miners += W.miner
		crew.shares += share
		crew.tool_types += W.tool?.type
		var/score = coop_mining_yield_score(W.miner)
		if(score > best_score)
			best_score = score
			crew.best_miner = W.miner
	return crew

/// Returned only to the single finishing coroutine that should commit the mining result.
/datum/coop_mining_crew
	var/mob/finisher
	var/mob/best_miner
	var/list/miners = list()
	var/list/shares = list()
	var/list/tool_types = list()

/datum/coop_mining_crew/Destroy()
	finisher = null
	best_miner = null
	miners.Cut()
	shares.Cut()
	tool_types.Cut()
	return ..()

/// Distributes skill experience across active contributors proportional to their work share.
/datum/coop_mining_crew/proc/award_experience(skill_path, total_exp)
	if(total_exp <= 0)
		return
	for(var/i in 1 to length(miners))
		var/mob/M = miners[i]
		var/share = shares[i]
		if(ishuman(M) && !QDELETED(M) && share > 0)
			M.adjust_experience(skill_path, total_exp * share)

/// Sends a completion message to active assisting miners (excluding the finisher, who receives the caller's message).
/datum/coop_mining_crew/proc/notify_helpers(message)
	if(!message)
		return
	for(var/mob/M as anything in miners)
		if(M != finisher && !QDELETED(M))
			to_chat(M, message)

/// Records blackbox tool usage for every active miner in the crew.
/datum/coop_mining_crew/proc/record_tool_feedback(feedback_key = "pick_used_mining")
	for(var/tool_type in tool_types)
		if(tool_type)
			SSblackbox.record_feedback("tally", feedback_key, 1, tool_type)

/// Builds a canonical key tying cooperative miners to a specific tile, storey, and excavation phase/mode.
/proc/coop_mining_site_key(turf/T, storey, action)
	if(!isturf(T) || !action)
		return null
	return "[T.x],[T.y],[T.z]:[storey]:[action]"

/// TRUE when user is already working in the cooperative mining session for site_key (prevents self-stacking and bump spam).
/proc/coop_mining_user_busy(mob/user, site_key)
	if(!user || !site_key)
		return TRUE
	if((LAZYACCESS(user.do_afters, site_key) || 0) >= 1)
		user.limb_work_as(null)
		return TRUE
	var/datum/coop_mining_session/session = GLOB.coop_mining_sessions[site_key]
	if(session && !session.completed)
		for(var/datum/coop_mining_worker/W as anything in session.active_workers)
			if(W.miner == user)
				user.limb_work_as(null)
				return TRUE
	return FALSE

/// Mining ore-yield modifier score used to prevent novice helpers from degrading a skilled miner's ore roll.
/proc/coop_mining_yield_score(mob/M)
	if(!M)
		return -INFINITY
	return M.get_skill_modifier(/datum/skill/mining, SKILL_AMOUNT_MIN_MODIFIER) + M.get_skill_modifier(/datum/skill/mining, SKILL_AMOUNT_MAX_MODIFIER)

/// Per-tick callback check for digging undug rock on a rock storey.
/proc/coop_check_storey_undug(turf/T, storey, mob/user)
	return !QDELETED(user) && isturf(T) && user.storey == storey && user.Adjacent(T) && !storey_dug(T, storey)

/// Per-tick callback check for carving upward stairs out of undug rock on a rock storey.
/proc/coop_check_storey_stairs_up(turf/T, storey, up_dir, mob/user)
	if(QDELETED(user) || !isturf(T) || user.storey != storey || !user.Adjacent(T) || storey_dug(T, storey))
		return FALSE
	var/above = storey + 1
	var/turf/landing = get_step(T, up_dir)
	if(!STOREY_VALID(above) || !landing)
		return FALSE
	if(storey_piece_at(T, storey, /obj/structure/storey/stairs) || storey_piece_at(T, above, /obj/structure/storey/stairs))
		return FALSE
	if(STOREY_IS_ROCK(above))
		var/obj/structure/storey/dug/above_dug = storey_piece_at(landing, above, /obj/structure/storey/dug)
		if(storey_wall_at(landing, above) || above_dug?.fluid)
			return FALSE
	else if(!storey_walkable(landing, above))
		return FALSE
	return TRUE

/// Per-tick callback check for digging stairs downward from a dug rock-storey floor.
/proc/coop_check_storey_stairs_down(turf/T, storey, mob/user)
	if(QDELETED(user) || !isturf(T) || user.storey != storey || !user.Adjacent(T) || !storey_dug(T, storey))
		return FALSE
	var/below = storey - 1
	if(!STOREY_VALID(below) || storey_wall_at(T, storey) || storey_piece_at(T, storey, /obj/structure/storey/stairs) || !storey_floor_at(T, storey))
		return FALSE
	if(storey_wall_at(T, below) || storey_piece_at(T, below, /obj/structure/storey/stairs))
		return FALSE
	var/obj/structure/storey/dug/below_dug = storey_piece_at(T, below, /obj/structure/storey/dug)
	var/obj/structure/storey/dug/here_dug = storey_piece_at(T, storey, /obj/structure/storey/dug)
	return !below_dug?.fluid && !here_dug?.fluid

/// Per-tick callback check for cutting a natural hill-rock wall above the surface.
/proc/coop_check_hill_rock(turf/T, storey, obj/structure/storey/wall/W, mob/user)
	return !QDELETED(W) && W.natural && !QDELETED(user) && isturf(T) && user.storey == storey && user.Adjacent(T)

/// Per-tick callback check for cutting a liquid channel in a rock-storey cave floor.
/proc/coop_check_storey_channel(turf/T, storey, mob/user)
	return !QDELETED(user) && isturf(T) && user.storey == storey && user.Adjacent(T) && channel_room(T, storey)

/// Per-tick callback check verifying an out-of-view target turf (such as z-level ceiling mining from stairs) has not changed type.
/proc/coop_check_turf_type(turf/T, expected_type)
	return !QDELETED(T) && istype(T, expected_type)

/// Cooperative counterpart to [/obj/item/proc/use_tool] that pools per-tick work rates across miners sharing site_key.
/// Returns a [/datum/coop_mining_crew] exclusively to the single winning finisher, and null to helpers or cancelled waits.
/obj/item/proc/use_coop_mining_tool(atom/target, mob/user, delay, site_key, amount = 0, volume = 0, datum/callback/extra_checks = null, used_skill = /datum/skill/mining, progress = TRUE)
	if(!isliving(user) || !site_key)
		return null
	var/mob/living/L = user
	if(coop_mining_user_busy(L, site_key))
		return null

	var/skill_modifier = 1
	if(used_skill)
		skill_modifier = L.get_skill_modifier(used_skill, SKILL_SPEED_MODIFIER)
	var/slowdown = L.cached_multiplicative_actions_slowdown
	if(isnull(slowdown))
		slowdown = 1
	var/solo_delay = delay * toolspeed * skill_modifier * slowdown

	if(solo_delay <= 0)
		if(!tool_start_check(L, amount))
			return null
		if(extra_checks && !extra_checks.Invoke())
			return null
		if(amount && !use(amount))
			return null
		play_tool_sound(target, volume)
		var/datum/coop_mining_session/instant_session = GLOB.coop_mining_sessions[site_key]
		if(instant_session && !instant_session.completed)
			var/datum/coop_mining_worker/instant_worker = new
			instant_worker.miner = L
			instant_worker.miner_loc = L.loc
			instant_worker.tool = src
			instant_worker.contributed = max(1 - instant_session.progress, 0.01)
			instant_session.active_workers += instant_worker
			instant_session.completed = TRUE
			instant_session.progress = 1
			GLOB.coop_mining_sessions -= site_key
			instant_session.sync_progressbars()
			var/datum/coop_mining_crew/instant_crew = instant_session.build_crew(instant_worker)
			instant_session.active_workers -= instant_worker
			qdel(instant_worker)
			return instant_crew
		var/datum/coop_mining_crew/solo_crew = new
		solo_crew.finisher = L
		solo_crew.best_miner = L
		solo_crew.miners += L
		solo_crew.shares += 1
		solo_crew.tool_types += type
		return solo_crew

	LAZYSET(L.do_afters, site_key, (LAZYACCESS(L.do_afters, site_key) || 0) + 1)
	play_tool_sound(target, volume)

	var/datum/coop_mining_session/session = GLOB.coop_mining_sessions[site_key]
	if(!session || session.completed)
		session = new
		session.site_key = site_key
		GLOB.coop_mining_sessions[site_key] = session

	var/datum/coop_mining_worker/worker = new
	worker.miner = L
	worker.miner_loc = L.loc
	worker.tool = src
	worker.solo_delay = solo_delay
	worker.last_time = world.time
	if(progress)
		worker.progbar = new(L, 100, target || L)
		if(session.progress > 0 && !QDELETED(worker.progbar))
			worker.progbar.update(clamp(round(session.progress * 100, 1), 0, 99))
	session.active_workers += worker

	var/atom/target_loc = (target && !isturf(target)) ? target.loc : null
	var/target_type = target ? target.type : null
	var/datum/callback/tool_check = CALLBACK(src, PROC_REF(tool_check_callback), L, amount, extra_checks)
	var/remaining_est = max(1, solo_delay * max(0.05, 1 - session.progress))
	var/work_shown = L.limb_work_start(target, remaining_est)

	var/datum/coop_mining_crew/won_crew = null
	while(!session.completed)
		stoplag(1)

		if(session.completed)
			if(!QDELETED(worker.progbar))
				worker.progbar.update(100)
			break

		if(
			QDELETED(L) \
			|| L.loc != worker.miner_loc \
			|| L.get_active_held_item() != src \
			|| HAS_TRAIT(L, TRAIT_INCAPACITATED) \
			|| (!QDELETED(target) && target_type != target.type) \
			|| (target && QDELETED(target)) \
			|| (tool_check && !tool_check.Invoke()) \
		)
			break

		if(
			!QDELETED(target_loc) \
			&& (QDELETED(target) || target_loc != target.loc) \
			&& (worker.miner_loc != target_loc || target_loc != L) \
		)
			break

		var/dt = world.time - worker.last_time
		worker.last_time = world.time
		if(dt > 0)
			var/delta_p = dt / worker.solo_delay
			worker.contributed += delta_p
			session.progress += delta_p

		if(session.progress >= 1 && !session.completed)
			if(amount && !use(amount))
				break
			session.completed = TRUE
			session.progress = 1
			GLOB.coop_mining_sessions -= site_key
			session.sync_progressbars()
			won_crew = session.build_crew(worker)
			break

		session.sync_progressbars()

	session.active_workers -= worker
	if(!session.completed && !length(session.active_workers))
		if(GLOB.coop_mining_sessions[site_key] == session)
			GLOB.coop_mining_sessions -= site_key

	if(!QDELETED(worker.progbar))
		if(session.completed)
			worker.progbar.update(100)
		worker.progbar.end_progress()
		worker.progbar = null

	qdel(worker)

	if(work_shown)
		L?.limb_work_stop(work_shown)

	if(!QDELETED(L))
		LAZYREMOVE(L.do_afters, site_key)

	if(won_crew && solo_delay >= MIN_TOOL_SOUND_DELAY)
		play_tool_sound(target, volume)

	return won_crew
