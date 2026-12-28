// Strange moods, after Dwarf Fortress's.
//
// Now and then a player's dwarf is struck by a mood: fey, secretive or
// possessed. It is a personal quest. The dwarf claims a workshop of the kind
// the mood wants, brings the materials it demands, and makes an artifact: a
// named masterwork, worth ten times its normal value, recorded in the
// chronicle. Fey and secretive moods also give a big jump in the workshop's
// skill. A dwarf who runs out of time is left melancholic for the rest of the
// round; the player always keeps control.
//
// Player dwarves and dwarves the AI runs get moods (the AI works its mood like a
// player would, dwarf_workshops.dm), each dwarf at most one artifact a round, and
// only one mood at a time in the fortress.

/// How long a dwarf has to finish a mood.
#define STRANGE_MOOD_TIME (20 MINUTES)
/// How long making the artifact takes once everything is gathered.
#define STRANGE_MOOD_WORK (30 SECONDS)
/// Experience a fey or secretive mood gives in the workshop's skill.
#define STRANGE_MOOD_SKILL_EXP 1500

/datum/strange_mood
	var/datum/weakref/dwarf
	var/dwarf_key
	var/dwarf_name
	/// "fey", "secretive" or "possessed".
	var/kind
	/// The workshop type the mood wants.
	var/workshop_type
	var/workshop_name
	var/datum/weakref/workshop
	/// Item path to amount still needed.
	var/list/demands = list()
	/// Materials of the items brought, for the artifact.
	var/list/materials
	var/deadline
	var/working = FALSE

/datum/fortress_state
	var/datum/strange_mood/mood
	/// Keys of dwarves who have made an artifact this round.
	var/list/artifact_makers = list()
	/// Names of the artifacts made, for the chronicle and round-end report.
	var/list/artifacts = list()

/// Workshops a mood can want: type to list(name, skill, demands).
/datum/fortress_state/proc/mood_workshops()
	return list(
		/obj/structure/crafter/workbench = list("workbench", /datum/skill/smithing, list(/obj/item/ingot = 2, /obj/item/stack/sheet/mineral/gem = 1, /obj/item/stack/sheet/leather = 1)),
		/obj/structure/crafter/carpenter_table = list("carpenter's table", /datum/skill/carpentry, list(/obj/item/stack/sheet/planks = 3, /obj/item/ingot = 1, /obj/item/stack/sheet/mineral/gem = 1)),
		/obj/structure/crafter/tailor_table = list("tailor's table", /datum/skill/tailoring, list(/obj/item/stack/sheet/cloth = 4, /obj/item/stack/sheet/leather = 1, /obj/item/stack/sheet/mineral/gem = 1)),
		/obj/structure/crafter/stonecutter_table = list("craftsdwarf's table", /datum/skill/bone_carving, list(/obj/item/stack/sheet/bone = 3, /obj/item/stack/sheet/string = 1, /obj/item/stack/sheet/mineral/gem = 1)),
	)

/// Dwarves alive needed before moods strike, scaled like the title ladder.
/datum/fortress_state/proc/mood_min_population()
	return max(round(5 * title_scale()), 1)

/// Player dwarves who can be struck by a mood.
/datum/fortress_state/proc/mood_candidates()
	. = list()
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat == DEAD || H.is_child() || H.marching || !(H.client || dwarf_ai_running(H)) || artifact_makers[fortress_member_key(H)])
			continue
		. += H

/// Strikes a dwarf with a mood. Returns the mood, or null.
/datum/fortress_state/proc/start_mood(mob/living/carbon/human/H, kind)
	if(mood || !H)
		return null
	var/list/workshops = mood_workshops()
	// The mood wants the workshop of the dwarf's best crafting skill.
	var/best_type
	var/best_level = -1
	for(var/type in workshops)
		var/list/info = workshops[type]
		var/level = H.get_skill_level(info[2]) + rand(0, 1)
		if(level > best_level)
			best_level = level
			best_type = type
	var/list/info = workshops[best_type]
	mood = new
	mood.dwarf = WEAKREF(H)
	mood.dwarf_key = fortress_member_key(H)
	mood.dwarf_name = H.real_name
	mood.kind = kind || pick(70; "fey", 20; "secretive", 10; "possessed")
	mood.workshop_type = best_type
	mood.workshop_name = info[1]
	var/list/demands = info[3]
	mood.demands = demands.Copy()
	mood.deadline = world.time + STRANGE_MOOD_TIME
	var/datum/action/strange_mood/A = new
	A.Grant(H)
	to_chat(H, span_boldnotice("[mood_strike_text(mood.kind)] Claim a [mood.workshop_name] and bring it what the mood demands within [DisplayTimeText(STRANGE_MOOD_TIME)]. Use Strange mood to see the list."))
	for(var/mob/M in GLOB.dwarf_list)
		if(M != H)
			to_chat(M, span_notice("[H.real_name] has been taken by a [mood.kind] mood."))
	return mood

/datum/fortress_state/proc/mood_strike_text(kind)
	switch(kind)
		if("secretive")
			return "You withdraw from all interaction. You must make something, and nobody may know what."
		if("possessed")
			return "You have been possessed by unknown forces!"
	return "You are taken by a fey mood!"

/// The checklist, for the player.
/datum/fortress_state/proc/mood_status_text()
	var/list/lines = list("Your [mood.kind] mood wants a [mood.workshop_name].")
	lines += mood.workshop?.resolve() ? "You have claimed one." : "Stand beside one and use Strange mood to claim it."
	for(var/path in mood.demands)
		var/obj/item/I = path
		if(mood.demands[path] > 0)
			lines += "- [mood.demands[path]] more [initial(I.name)]"
	if(mood_demands_met())
		lines += "Everything is gathered. Use Strange mood at the workshop to begin."
	lines += "[DisplayTimeText(max(mood.deadline - world.time, 0), 1)] left."
	return lines.Join("<br>")

/datum/fortress_state/proc/mood_demands_met()
	for(var/path in mood.demands)
		if(mood.demands[path] > 0)
			return FALSE
	return TRUE

/// Claims a workshop for the mood.
/datum/fortress_state/proc/claim_mood_workshop(mob/user, obj/structure/crafter/workshop)
	if(!mood || mood.dwarf_key != fortress_member_key(user) || !istype(workshop, mood.workshop_type))
		return FALSE
	mood.workshop = WEAKREF(workshop)
	return TRUE

/// Takes a demanded item into the mood's workshop. Returns TRUE if it was wanted.
/datum/fortress_state/proc/give_mood_item(obj/item/I)
	if(QDELETED(I) || I.anchored)
		return FALSE
	for(var/path in mood.demands)
		var/still = mood.demands[path]
		if(still <= 0 || !istype(I, path))
			continue
		if(I.materials && !mood.materials)
			mood.materials = I.materials
		if(isstack(I))
			var/obj/item/stack/S = I
			var/used = min(S.amount, still)
			if(used <= 0 || !S.use(used))
				continue
			mood.demands[path] = still - used
		else
			mood.demands[path] = still - 1
			qdel(I)
		return TRUE
	return FALSE

/// Makes the artifact. Returns it.
/datum/fortress_state/proc/make_artifact()
	var/obj/structure/crafter/workshop = mood.workshop?.resolve()
	var/mob/living/carbon/human/H = mood.dwarf?.resolve()
	if(!workshop || !H)
		return null
	var/list/results = list()
	for(var/datum/crafter_recipe/R as anything in subtypesof(workshop.used_recipe_type))
		var/result = initial(R.result)
		if(ispath(result, /obj/item))
			results += result
	if(!results.len)
		return null
	var/result = pick(results)
	var/obj/item/artifact = new result(workshop.drop_location())
	if(storey_of(workshop))
		artifact.set_storey(storey_of(workshop))
	// Things made of one material take the first material brought; things made
	// of named parts keep their own.
	if(mood.materials && !islist(mood.materials) && !islist(artifact.materials))
		artifact.apply_material(mood.materials)
	artifact.grade = 6
	artifact.update_stats(6)
	var/obj/item/clothing/garment = artifact
	if(istype(garment))
		garment.never_wears = TRUE
	var/artifact_name = artifact_name()
	var/kind_name = initial(artifact.name)
	artifact.name = "[artifact_name], [kind_name]"
	artifact.desc = "[artifact.desc] This is an artifact made by [mood.dwarf_name] in a [mood.kind] mood."
	add_created_wealth(fortress_item_value(artifact) * 10)
	var/list/workshops = mood_workshops()
	var/list/info = workshops[mood.workshop_type]
	if(mood.kind != "possessed")
		H.adjust_experience(info[2], STRANGE_MOOD_SKILL_EXP)
	artifact_makers[mood.dwarf_key] = TRUE
	give_relief(H, "made_artifact", /datum/mood_event/made_artifact)
	give_fortress_relief("fortress_artifact", /datum/mood_event/fortress_artifact, H)
	artifacts += "[artifact_name], [kind_name], by [mood.dwarf_name]"
	add_chronicle("[mood.dwarf_name], in a [mood.kind] mood, made the artifact [artifact_name], [kind_name].")
	for(var/mob/M in GLOB.dwarf_list)
		to_chat(M, span_boldnotice("[mood.dwarf_name] has made the artifact [artifact_name], [kind_name]!"))
	end_mood(H)
	return artifact

/// A dwarvish-sounding artifact name.
/datum/fortress_state/proc/artifact_name()
	var/static/list/first = list("Oddom", "Kogan", "Ral", "Zuglar", "Bomrek", "Ushat", "Mafol", "Tobul", "Erith", "Sodel", "Lorbam", "Dastot", "Ingiz", "Kadol", "Nish")
	var/static/list/second = list("stukos", "ikud", "athel", "dumat", "onol", "rigoth", "ezum", "ulthar", "avuz", "imesh", "gatin", "orob")
	return "[pick(first)][pick(second)]"

/// Fails the mood once its time runs out.
/datum/fortress_state/proc/check_mood()
	if(!mood || mood.working)
		return
	var/mob/living/carbon/human/H = mood.dwarf?.resolve()
	if(!H || H.stat == DEAD)
		end_mood(H)
		return
	if(world.time < mood.deadline)
		return
	add_chronicle("[mood.dwarf_name] failed to finish a [mood.kind] mood.")
	to_chat(H, span_userdanger("The mood leaves you. You could not make what it demanded, and a deep melancholy settles over you."))
	SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "strange_mood_failed", /datum/mood_event/strange_mood_failed)
	artifact_makers[mood.dwarf_key] = TRUE
	end_mood(H)

/datum/fortress_state/proc/end_mood(mob/living/carbon/human/H)
	if(H)
		for(var/datum/action/strange_mood/A in H.actions)
			qdel(A)
	var/obj/structure/crafter/workshop = mood?.workshop?.resolve()
	if(workshop && !QDELETED(workshop))
		workshop.busy = FALSE
	QDEL_NULL(mood)

/datum/mood_event/strange_mood_failed
	description = span_boldwarning("I could not make what my mood demanded.\n")
	mood_change = -8

/datum/action/strange_mood
	name = "Strange mood"
	button_icon_state = "message"

/datum/action/strange_mood/Trigger()
	. = ..()
	if(!.)
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/strange_mood/mood = fort.mood
	if(!mood || mood.dwarf_key != fortress_member_key(owner) || mood.working)
		return FALSE
	var/obj/structure/crafter/workshop = mood.workshop?.resolve()
	if(!workshop)
		for(var/obj/structure/crafter/C in range(1, owner))
			if(!same_storey(owner, C) || C.busy)
				continue
			if(fort.claim_mood_workshop(owner, C))
				to_chat(owner, span_notice("You claim [C]. Nobody else may use it until you are done."))
				C.busy = TRUE
				break
		to_chat(owner, span_notice(fort.mood_status_text()))
		return TRUE
	if(!within_reach(owner, workshop, 1))
		to_chat(owner, span_notice(fort.mood_status_text()))
		return TRUE
	// Take what is wanted from the dwarf's hands and the floor around the workshop.
	var/took = FALSE
	var/list/sources = owner.held_items.Copy()
	for(var/obj/item/I in range(1, workshop))
		if(same_storey(workshop, I))
			sources += I
	for(var/obj/item/I in sources)
		if(fort.give_mood_item(I))
			took = TRUE
	if(took)
		to_chat(owner, span_notice("You set what the mood wants into [workshop]."))
	if(!fort.mood_demands_met())
		to_chat(owner, span_notice(fort.mood_status_text()))
		return TRUE
	mood.working = TRUE
	to_chat(owner, span_notice("You begin to work, possessed by the vision of what you must make..."))
	owner.limb_work_as(workshop.limb_work || "hammer")
	var/success = do_after(owner, STRANGE_MOOD_WORK, workshop)
	mood = fort.mood
	if(!mood)
		return TRUE
	mood.working = FALSE
	if(success && !QDELETED(owner) && owner.stat == CONSCIOUS && !QDELETED(workshop) && mood.dwarf_key == fortress_member_key(owner) && within_reach(owner, workshop, 1))
		workshop.busy = FALSE
		fort.make_artifact()
	return TRUE

#undef STRANGE_MOOD_TIME
#undef STRANGE_MOOD_WORK
#undef STRANGE_MOOD_SKILL_EXP

/datum/round_event_control/strange_mood
	name = "Strange Mood"
	typepath = /datum/round_event/strange_mood
	weight = 10
	max_occurrences = INFINITY
	earliest_start = 30 MINUTES
	min_players = 1

/datum/round_event_control/strange_mood/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	return !fort.mood && fort.population() >= fort.mood_min_population() && length(fort.mood_candidates())

/datum/round_event/strange_mood
	announceChance = 0

/datum/round_event/strange_mood/start()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/candidates = fort.mood_candidates()
	if(candidates.len)
		fort.start_mood(pick(candidates))
