// Dwarves and the fortress's own state in the world save.
//
// A dwarf is saved whoever owns it, so a member who logs off keeps their
// dwarf: name, looks, skills, health, hunger, thirst, place and everything
// worn or held. Worn and held items use the same codec as items lying in the
// cells (save_atom), so a pick in a hand and a pick on a floor save alike.
// Dead dwarves come back as corpses where they fell.
//
// A restored dwarf sleeps until its owner joins again; the owner then wakes
// up in it instead of getting a new character. Dwarves nobody plays never
// act on their own.
//
// GLOB.fortress is saved beside them: wealth, title, chronicle, artifacts,
// job board orders, who holds which position, and mandates with the time
// they had left. Strange moods and mayor elections are not saved; a mood in
// progress simply ends with the round.
//
// Captives, vampires and the cursed are saved as well (hidden_threats.dm), and squads away
// on missions with what they carry (missions.dm).
//
// Files, in the save folder: dwarves.json and fortress.json.

/mob
	/// The ckey of the player this character belongs to, kept while they are away.
	var/fortress_owner
	/// Set while a returning player is put back in their saved dwarf, so the
	/// spawn code leaves the dwarf where it is.
	var/fortress_keep_place = FALSE
	/// Stable per-dwarf identity seed (fortress_identity_key), saved for all dwarves.
	var/fortress_uid

/// Worn slots in the order a dwarf is dressed, so pockets and belts find
/// their uniform first.
/proc/fortress_dress_order()
	return list(ITEM_SLOT_ICLOTHING, ITEM_SLOT_OCLOTHING, ITEM_SLOT_BACK, ITEM_SLOT_BELT, ITEM_SLOT_FEET, ITEM_SLOT_GLOVES, ITEM_SLOT_HEAD, ITEM_SLOT_MASK, ITEM_SLOT_NECK, ITEM_SLOT_EYES, ITEM_SLOT_EARS, ITEM_SLOT_SUITSTORE, ITEM_SLOT_LPOCKET, ITEM_SLOT_RPOCKET)

/// Looks copied to and from a saved dwarf.
/proc/fortress_dwarf_look_vars()
	return list("real_name", "gender", "body_type", "age", "skin_tone", "eye_color", "hair_color", "hairstyle", "facial_hair_color", "facial_hairstyle")

// ---- dwarves ----------------------------------------------------------------

/// TRUE when H is stored as a fortress dwarf.
/datum/controller/subsystem/world_save/proc/keep_dwarf(mob/living/carbon/human/H)
	if(QDELETED(H) || H.marching)
		return FALSE // whoever marches with a squad is saved with it (marching.dm)
	// A living adventurer is saved with the party (adventure_state.dm); a dead one
	// stays where they fell.
	if(H.adventurer ? H.stat != DEAD : !isdwarf(H) && !H.fortress_citizen)
		return FALSE
	var/turf/T = get_turf(H)
	return T && (T.z in saved_levels())

/// A storable record of dwarf H.
/datum/controller/subsystem/world_save/proc/save_dwarf(mob/living/carbon/human/H)
	var/turf/T = get_turf(H)
	var/list/record = list(
		"owner" = H.ckey || H.fortress_owner,
		"x" = T.x,
		"y" = T.y,
		"z" = T.z,
		"storey" = storey_of(H),
		"dead" = H.stat == DEAD,
		"brute" = round(H.getBruteLoss(), 0.1),
		"burn" = round(H.getFireLoss(), 0.1),
		"nutrition" = round(H.nutrition, 0.1),
		"hydration" = round(H.hydration, 0.1))
	if(!isdwarf(H))
		record["species"] = adventure_race_of(H) // an adventurer, a companion or a citizen
	if(H.fortress_profession)
		record["profession"] = H.fortress_profession
	if(H.fortress_wave)
		record["wave"] = H.fortress_wave
	if(H.is_child())
		record["child"] = H.child_born
	if(H.performs)
		record["performs"] = H.performs
	if(H.fortress_citizen)
		record["citizen"] = TRUE
	record["uid"] = fortress_identity_key(H)
	if(H.left_as)
		record["left_as"] = H.left_as
	if(H.awake_minutes > 0)
		record["awake"] = round(H.awake_minutes, 0.1)
	if(H.cave_adaptation > 0)
		record["cave_adaptation"] = round(H.cave_adaptation, 0.1)
	var/list/look = list()
	for(var/name in fortress_dwarf_look_vars())
		look[name] = H.vars[name]
	record["look"] = look
	var/list/skills = list()
	for(var/skill_type in H.known_skills)
		var/datum/skill/S = H.known_skills[skill_type]
		if(S && (S.experience > 0 || S.rust_layers > 0))
			skills["[skill_type]"] = list("experience" = S.experience, "unused" = S.unused_counter, "rust" = S.rust_counter, "demotion" = S.demotion_counter, "layers" = S.rust_layers)
	if(length(skills))
		record["skills"] = skills
	var/list/worn = list()
	for(var/slot in fortress_dress_order())
		var/obj/item/I = H.get_item_by_slot(slot)
		if(I && saveable(I))
			var/list/item = save_atom(I)
			item["slot"] = slot
			worn += list(item)
	for(var/i in 1 to length(H.held_items))
		var/obj/item/I = H.held_items[i]
		if(I && saveable(I))
			var/list/item = save_atom(I)
			item["hand"] = i
			worn += list(item)
	if(length(worn))
		record["items"] = worn
	if(H.vampire)
		record["vampire"] = H.vampire_next
	if(H.werebeast)
		record["werebeast"] = list("metal" = "[H.werebeast]", "since" = H.werebeast_since)
	var/list/limbs = save_limbs(H)
	if(limbs)
		record["limbs"] = limbs
	if(H.stat != DEAD)
		save_ailments(H, record)
	else
		save_resting_place(H, record)
	return record

/// Adds to record what is wrong with the living H inside: poison, want of breath, lost blood and hurt organs.
/datum/controller/subsystem/world_save/proc/save_ailments(mob/living/carbon/human/H, list/record)
	if(H.getToxLoss() > 0)
		record["tox"] = round(H.getToxLoss(), 0.1)
	if(H.getOxyLoss() > 0)
		record["oxy"] = round(H.getOxyLoss(), 0.1)
	if(H.blood_volume < BLOOD_VOLUME_NORMAL)
		record["blood"] = round(H.blood_volume, 0.1)
	var/list/organs = list()
	for(var/obj/item/organ/O as anything in H.internal_organs)
		if(O.damage > 0 && O.slot)
			organs[O.slot] = round(O.damage, 0.1)
	if(length(organs))
		record["organs"] = organs

/// Puts what save_ailments() wrote back on H.
/datum/controller/subsystem/world_save/proc/load_ailments(mob/living/carbon/human/H, list/record)
	var/list/organs = record["organs"]
	for(var/slot in organs)
		var/obj/item/organ/O = H.getorganslot(slot)
		if(O && isnum(organs[slot]))
			O.setOrganDamage(clamp(organs[slot], 0, O.maxHealth))
	if(isnum(record["blood"]))
		H.blood_volume = clamp(record["blood"], 0, BLOOD_VOLUME_NORMAL)
	if(isnum(record["tox"]))
		H.setToxLoss(max(record["tox"], 0))
	if(isnum(record["oxy"]))
		H.setOxyLoss(max(record["oxy"], 0))

/// Makes the dwarf in record, dressed and in place. Returns it, or null when
/// its place no longer exists.
/datum/controller/subsystem/world_save/proc/load_dwarf(list/record)
	var/turf/T = locate(record["x"], record["y"], record["z"])
	if(!T)
		return null
	var/path = istext(record["type"]) ? text2path(record["type"]) : null
	if(!ispath(path, /mob/living/carbon/human))
		path = /mob/living/carbon/human
	var/mob/living/carbon/human/H = new path(T)
	if(isnum(record["storey"]) && record["storey"])
		H.set_storey(record["storey"])
	var/people = istext(record["people"]) ? text2path(record["people"]) : null
	if(ispath(people, /datum/species))
		if(H.dna.species.type != people)
			H.set_species(people, icon_update = FALSE)
	else
		adventure_set_race(H, record["species"] || "dwarf")
	var/list/look = record["look"]
	for(var/name in fortress_dwarf_look_vars())
		if(!isnull(look?[name]))
			H.vars[name] = look[name]
	H.name = H.real_name
	H.dna.real_name = H.real_name
	var/obj/item/organ/eyes/eyes = H.getorgan(/obj/item/organ/eyes)
	if(eyes)
		eyes.eye_color = H.eye_color
		eyes.old_eye_color = H.eye_color
	H.fortress_owner = record["owner"]
	if(record["citizen"])
		H.fortress_citizen = TRUE
		GLOB.dwarf_list |= H
	if(record["performs"] == "scholar" || (record["performs"] in visitor_kinds()))
		H.performs = record["performs"]
	if(istext(record["profession"]))
		H.fortress_profession = record["profession"]
	if(istext(record["wave"]))
		H.fortress_wave = record["wave"]
	if(istext(record["uid"]))
		H.fortress_uid = record["uid"]
	if(islist(record["left_as"]))
		H.left_as = record["left_as"]
	// Asleep before anything goes in its hands: falling asleep drops what is held.
	if(!record["dead"])
		ADD_TRAIT(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	var/list/skills = record["skills"]
	for(var/skill in skills)
		var/skill_type = text2path(skill)
		if(!ispath(skill_type, /datum/skill))
			continue
		var/value = skills[skill]
		if(islist(value))
			H.set_experience(skill_type, isnum(value["experience"]) ? value["experience"] : 0, TRUE)
			var/datum/skill/S = H.get_skill(skill_type)
			if(S)
				S.unused_counter = max(round(isnum(value["unused"]) ? value["unused"] : 0), 0)
				S.rust_counter = max(round(isnum(value["rust"]) ? value["rust"] : 0), 0)
				S.demotion_counter = max(round(isnum(value["demotion"]) ? value["demotion"] : 0), 0)
				S.rust_layers = clamp(round(isnum(value["layers"]) ? value["layers"] : 0), 0, SKILL_RUST_MAX_LAYERS)
		else if(isnum(value))
			H.set_experience(skill_type, value, TRUE)
	for(var/list/item in record["items"])
		var/obj/item/I = load_atom(item, T)
		if(!istype(I))
			continue
		if(item["hand"])
			H.put_in_hand(I, item["hand"], TRUE)
		else
			H.equip_to_slot_if_possible(I, item["slot"], disable_warning = TRUE, bypass_equip_delay_self = TRUE, initial = TRUE)
		if(H.storey && I.loc == T)
			I.set_storey(H.storey)
	if(isnum(record["nutrition"]))
		H.set_nutrition(record["nutrition"])
	if(isnum(record["hydration"]))
		H.hydration = record["hydration"]
	if(isnum(record["awake"]))
		H.awake_minutes = max(record["awake"], 0)
	if(isnum(record["cave_adaptation"]))
		H.cave_adaptation = clamp(record["cave_adaptation"], 0, CAVE_ADAPTATION_MAX_MINUTES)
	var/brute = isnum(record["brute"]) ? max(record["brute"], 0) : 0
	var/burn = isnum(record["burn"]) ? max(record["burn"], 0) : 0
	H.take_overall_damage(brute, burn)
	load_limbs(H, record["limbs"])
	if(!record["dead"])
		load_ailments(H, record)
	if(isnum(record["vampire"]))
		H.make_vampire(record["vampire"])
	var/list/curse = record["werebeast"]
	if(islist(curse) && ispath(text2path(curse["metal"]), /datum/material))
		H.werebeast = text2path(curse["metal"])
		H.werebeast_since = isnum(curse["since"]) ? curse["since"] : 0
	if(isnum(record["child"]))
		H.become_child(record["child"])
	H.update_body()
	H.update_hair()
	H.update_body_parts()
	if(record["dead"])
		H.death()
		load_resting_place(H, record)
	return H

/// Writes every fortress dwarf to folder. Returns how many.
/datum/controller/subsystem/world_save/proc/save_dwarves(folder)
	var/list/dwarves = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(keep_dwarf(H))
			dwarves += list(save_dwarf(H))
	var/path = "[folder]dwarves.json"
	fdel(path)
	text2file(json_encode(dwarves), path)
	return length(dwarves)

/// Restores the dwarves saved in folder. Returns how many.
/datum/controller/subsystem/world_save/proc/load_dwarves(folder)
	. = 0
	if(!fexists("[folder]dwarves.json"))
		return
	var/list/dwarves
	try
		dwarves = json_decode(file2text("[folder]dwarves.json"))
	catch
		log_world("ERROR: World save: could not decode [folder]dwarves.json; skipped.")
		return
	if(!islist(dwarves))
		return
	for(var/list/record in dwarves)
		if(load_dwarf(record))
			.++
		CHECK_TICK

/// The sleeping or AI-run dwarf that belongs to ckey, if there is one, or the one that is away
/// with a squad (marching.dm).
/proc/fortress_waiting_dwarf(ckey)
	if(!ckey)
		return null
	. = march_waiting(ckey)
	if(.)
		return
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(GLOB.adventure && !H.adventurer)
			continue // a visited fortress's own dwarves are nobody's to take
		if(H.fortress_owner == ckey && !H.key && fortress_dwarf_free(H))
			return H

/// A sleeping or AI-run embark or migrant dwarf nobody has claimed yet that ckey may take:
/// the one with profession if there is one, else the first. A new migrant waits a
/// while for the roster members it is reserved for.
/proc/fortress_unclaimed_dwarf(profession, ckey)
	if(GLOB.adventure)
		return null
	var/mob/living/carbon/human/first
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(!isdwarf(H) || H.fortress_owner || H.key || H.vampire || H.beast_form || H.snatched || !H.fortress_profession || !fortress_dwarf_free(H))
			continue
		if(length(H.fortress_reserved) && world.time < H.fortress_reserved_until && !(ckey in H.fortress_reserved))
			continue
		if(H.fortress_profession == profession)
			return H
		first ||= H
	return first

/// Puts a dwarf to sleep until a player takes it. Call before anything goes
/// in its hands: falling asleep drops what is held.
/proc/fortress_put_to_sleep(mob/living/carbon/human/H)
	ADD_TRAIT(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)

/// Wakes a restored dwarf for its returning owner.
/proc/fortress_wake_dwarf(mob/living/carbon/human/H)
	REMOVE_TRAIT(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	if(H.fortress_owner)
		to_chat(H, span_notice("You wake where you left off."))

// ---- the fortress -----------------------------------------------------------

/// A storable record of the fortress's own state.
/datum/fortress_state/proc/save_record()
	var/list/record = list(
		"created_wealth" = created_wealth,
		"exported_wealth" = exported_wealth,
		"next_migrant_wealth" = next_migrant_wealth,
		"trade_enabled" = trade_enabled,
		"peak_population" = peak_population,
		"title" = title,
		"chronicle" = chronicle,
		"artifacts" = artifacts,
		"artifact_makers" = artifact_makers,
		"next_order_id" = next_order_id,
		"embarked" = embarked,
		"fallen" = fallen,
		"reclaims" = reclaims)
	home_save_record(record)
	caravan_save_record(record)
	skill_rust_save_record(record)
	cave_adaptation_save_record(record)
	needs_save_record(record)
	justice_save_record(record)
	squads_save_record(record)
	ghosts_save_record(record)
	engravings_save_record(record)
	statues_save_record(record)
	megabeast_save_record(record)
	stockpiles_save_record(record)
	burrows_save_record(record)
	work_details_save_record(record)
	hunting_save_record(record)
	relationships_save_record(record)
	families_save_record(record)
	petitions_save_record(record)
	guilds_save_record(record)
	libraries_save_record(record)
	designations_save_record(record)
	visitors_save_record(record)
	adventure_save_record(record)
	first_steps_save_record(record)
	events_save_record(record)
	hidden_threats_save_record(record)
	missions_save_record(record)
	fishing_save_record(record)
	weather_save_record(record)
	wind_save_record(record)
	clothes_save_record(record)
	overseer_save_record(record)
	var/list/order_records = list()
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		order_records += list(list("id" = order.id, "text" = order.text, "state" = order.state, "poster_key" = order.poster_key, "poster_name" = order.poster_name, "claimant_key" = order.claimant_key, "claimant_name" = order.claimant_name, "kind" = order.kind, "stockpile" = order.stockpile_name, "make_path" = order.make_path ? "[order.make_path]" : null, "amount" = order.amount, "made" = order.made, "frequency" = order.frequency, "last_period" = order.last_period, "conditions" = work_condition_records(order), "condition_note" = order.condition_note, "standing" = order.standing))
	record["orders"] = order_records
	var/list/position_records = list()
	for(var/id in positions)
		var/datum/fortress_position/P = positions[id]
		if(P.holder_key)
			position_records[id] = list("key" = P.holder_key, "name" = P.holder_name)
	record["positions"] = position_records
	var/list/mandate_records = list()
	for(var/datum/fortress_mandate/mandate as anything in mandates)
		mandate_records += list(list("item_name" = mandate.item_name, "item_path" = "[mandate.item_path]", "needed" = mandate.needed, "made" = mandate.made, "issuer_name" = mandate.issuer_name, "left" = max(mandate.deadline - world.time, 0)))
	record["mandates"] = mandate_records
	if(src == GLOB.fortress && isturf(GLOB.deep_breach_turf))
		var/turf/breach = GLOB.deep_breach_turf
		record["deep_breach"] = list("x" = breach.x, "y" = breach.y, "z" = breach.z, "storey" = GLOB.deep_breach_storey)
	return record

/// Puts back a record from save_record(). Positions go back to their holders
/// when those dwarves exist, quietly, as they were already announced.
/datum/fortress_state/proc/load_record(list/record)
	if(!islist(record))
		return
	for(var/name in list("created_wealth", "exported_wealth", "next_migrant_wealth", "peak_population", "next_order_id"))
		if(isnum(record[name]))
			vars[name] = record[name]
	trade_enabled = !!record["trade_enabled"]
	embarked = !!record["embarked"]
	fallen = !!record["fallen"]
	reclaims = isnum(record["reclaims"]) ? max(record["reclaims"], 0) : 0
	home_load_record(record)
	caravan_load_record(record)
	skill_rust_load_record(record)
	cave_adaptation_load_record(record)
	needs_load_record(record)
	justice_load_record(record)
	squads_load_record(record)
	ghosts_load_record(record)
	engravings_load_record(record)
	statues_load_record(record)
	megabeast_load_record(record)
	stockpiles_load_record(record)
	burrows_load_record(record)
	work_details_load_record(record)
	hunting_load_record(record)
	relationships_load_record(record)
	families_load_record(record)
	petitions_load_record(record)
	guilds_load_record(record)
	libraries_load_record(record)
	designations_load_record(record)
	visitors_load_record(record)
	adventure_load_record(record)
	first_steps_load_record(record)
	events_load_record(record)
	hidden_threats_load_record(record)
	missions_load_record(record)
	fishing_load_record(record)
	weather_load_record(record)
	wind_load_record(record)
	clothes_load_record(record)
	overseer_load_record(record)
	if(isnum(record["title"]))
		title = clamp(record["title"], FORTRESS_TITLE_OUTPOST, FORTRESS_TITLE_METROPOLIS)
	for(var/list/entry in record["chronicle"])
		chronicle += list(list("time" = "[entry["time"]]", "text" = "[entry["text"]]"))
	for(var/text in record["artifacts"])
		artifacts += "[text]"
	for(var/key in record["artifact_makers"])
		artifact_makers["[key]"] = TRUE
	for(var/list/entry in record["orders"])
		var/datum/job_order/order = new
		order.id = "[entry["id"]]"
		order.text = entry["text"]
		order.state = entry["state"]
		order.poster_key = entry["poster_key"]
		if(istext(entry["condition_note"]))
			order.condition_note = entry["condition_note"]
		order.poster_name = entry["poster_name"]
		order.claimant_key = entry["claimant_key"]
		order.claimant_name = entry["claimant_name"]
		if(entry["kind"] == JOB_ORDER_KIND_HAUL && istext(entry["stockpile"]))
			order.kind = JOB_ORDER_KIND_HAUL
			order.stockpile_name = entry["stockpile"]
		var/make_path = istext(entry["make_path"]) ? text2path(entry["make_path"]) : null
		if(entry["kind"] == JOB_ORDER_KIND_MAKE && orderable_path(make_path) && isnum(entry["amount"]) && isnum(entry["made"]))
			order.kind = JOB_ORDER_KIND_MAKE
			order.make_path = make_path
			order.amount = entry["amount"]
			order.made = entry["made"]
			order.standing = !!entry["standing"]
		if(entry["frequency"] in list(WORK_FREQUENCY_DAILY, WORK_FREQUENCY_MONTHLY, WORK_FREQUENCY_SEASONALLY, WORK_FREQUENCY_YEARLY))
			order.frequency = entry["frequency"]
		order.last_period = istext(entry["last_period"]) ? entry["last_period"] : work_period_id(order.frequency)
		// A save made before work order rules has no conditions to read.
		if(islist(entry["conditions"]))
			for(var/list/condition in entry["conditions"])
				var/datum/work_condition/C = new
				if(C.from_list(condition))
					order.conditions += C
				else
					qdel(C)
		orders["[order.id]"] = order
	var/list/position_records = record["positions"]
	for(var/id in position_records)
		var/list/entry = position_records[id]
		var/mob/living/holder = dwarf_by_key(entry["key"])
		if(holder)
			set_position(id, holder, TRUE)
	restore_squad_alerts()
	for(var/list/entry in record["mandates"])
		var/datum/fortress_mandate/mandate = new
		mandate.item_name = entry["item_name"]
		mandate.item_path = text2path(entry["item_path"])
		mandate.needed = entry["needed"]
		mandate.made = entry["made"]
		mandate.issuer_name = entry["issuer_name"]
		mandate.deadline = world.time + max(entry["left"], 0)
		if(mandate.item_path)
			mandates += mandate
	if(src == GLOB.fortress && islist(record["deep_breach"]))
		var/list/breach = record["deep_breach"]
		if(isnum(breach["x"]) && isnum(breach["y"]) && isnum(breach["z"]))
			var/turf/T = locate(breach["x"], breach["y"], breach["z"])
			if(T)
				GLOB.deep_breach_turf = T
				GLOB.deep_breach_storey = STOREY_VALID(breach["storey"]) ? round(breach["storey"]) : 0

/// Migrates every fortress state map when a dwarf's fortress_member_key changes
/// (e.g. a player claims an unclaimed AI-run embark or migrant dwarf).
/datum/fortress_state/proc/rekey_fortress_member(old_key, new_key)
	if(!old_key || !new_key || old_key == new_key)
		return
	rekey_squad_member(old_key, new_key)
	for(var/id in positions)
		var/datum/fortress_position/P = positions[id]
		if(P.holder_key == old_key)
			P.holder_key = new_key
	for(var/id in burrows)
		var/datum/burrow/B = burrows[id]
		if(old_key in B.members)
			var/member_name = B.members[old_key]
			B.members -= old_key
			B.members[new_key] = member_name
	for(var/name in work_details)
		var/datum/work_detail/detail = work_details[name]
		if(old_key in detail.members)
			detail.members -= old_key
			detail.members |= new_key
	if(old_key in work_overrides)
		work_overrides[new_key] = work_overrides[old_key]
		work_overrides -= old_key
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.owner_key == old_key)
			S.owner_key = new_key
	if(old_key in dwarf_needs)
		dwarf_needs[new_key] = dwarf_needs[old_key]
		dwarf_needs -= old_key
	if(old_key in justice_guards)
		justice_guards[new_key] = justice_guards[old_key]
		justice_guards -= old_key
	for(var/id in justice_cases)
		var/datum/justice_case/C = justice_cases[id]
		if(old_key in C.suspects)
			var/suspect_name = C.suspects[old_key]
			C.suspects -= old_key
			C.suspects[new_key] = suspect_name
		if(C.guard_key == old_key)
			C.guard_key = new_key
	for(var/datum/justice_statement/S as anything in justice_statements)
		if(S.speaker_key == old_key)
			S.speaker_key = new_key
	for(var/datum/justice_lead/L as anything in justice_leads)
		if(L.key == old_key)
			L.key = new_key
	for(var/datum/justice_plot/P as anything in justice_plots)
		if(old_key in P.members)
			var/plot_member = P.members[old_key]
			P.members -= old_key
			P.members[new_key] = plot_member
	for(var/alias in justice_aliases)
		if(justice_aliases[alias] == old_key)
			justice_aliases[alias] = new_key
	if(old_key in sentences)
		sentences[new_key] = (sentences[new_key] || 0) + sentences[old_key]
		sentences -= old_key
	if(old_key in convict_names)
		convict_names[new_key] = convict_names[old_key]
		convict_names -= old_key
	for(var/id in positions)
		var/datum/fortress_position/P = positions[id]
		if(P.holder_key == old_key)
			P.holder_key = new_key
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		if(order.poster_key == old_key)
			order.poster_key = new_key
		if(order.claimant_key == old_key)
			order.claimant_key = new_key
	if(old_key in artifact_makers)
		artifact_makers[new_key] = artifact_makers[old_key]
		artifact_makers -= old_key
	if(mood && mood.dwarf_key == old_key)
		mood.dwarf_key = new_key
	for(var/list/map in list(breakdown_until, next_breakdown, breakdown_kind, breakdown_count, breakdown_reported))
		if(old_key in map)
			map[new_key] = map[old_key]
			map -= old_key
	for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
		if(A.follow_key == old_key)
			A.follow_key = new_key

/datum/controller/subsystem/world_save/proc/save_fortress(folder)
	var/fortress_path = "[folder]fortress.json"
	var/relations_path = "[folder]relations.json"
	fdel(fortress_path)
	fdel(relations_path)
	text2file(json_encode(GLOB.fortress.save_record()), fortress_path)
	text2file(json_encode(GLOB.fortress.relations_record()), relations_path)
	save_adventure(folder)

/datum/controller/subsystem/world_save/proc/load_fortress(folder)
	if(fexists("[folder]fortress.json"))
		var/list/fort_data
		try
			fort_data = json_decode(file2text("[folder]fortress.json"))
		catch
			log_world("ERROR: World save: could not decode [folder]fortress.json; skipped.")
		if(islist(fort_data))
			GLOB.fortress.load_record(fort_data)
	if(fexists("[folder]relations.json"))
		var/list/rel_data
		try
			rel_data = json_decode(file2text("[folder]relations.json"))
		catch
			log_world("ERROR: World save: could not decode [folder]relations.json; skipped.")
		if(islist(rel_data))
			GLOB.fortress.load_relations_record(rel_data)

