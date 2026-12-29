// Embark preparation (Fortress Mode).
//
// Before a party leaves the lobby, its leader prepares the first wagon: the
// seven dwarves who go (each one's profession and extra skills) and the
// supplies it carries, all paid from one budget of embark points. Play Now
// takes a ready, balanced plan. Plans can be kept as named templates per
// player (data/embark_templates/<ckey>.json) and loaded for later embarks.
//
// The plan is stored in the fortress record ("embark") and reaches the slot in
// cfg/fortress.json. On the fortress's first start the wagon and the seven
// dwarves arrive at the map edge. A player who joins takes one of them, and the dwarf AI
// runs the others, unless the fortress lets them sleep (ai_work, dwarf_ai.dm).
//
// Plan JSON:
// {
//   "dwarves": [ {"name": "", "profession": "Miner", "skills": {"mining": 4}} x7 ],
//   "supplies": {"pickaxe": 1, "plump_helmet": 30},
//   "budget": 1000            the world's embark points
// }
// A blank name gets a random dwarf name on arrival. Skill levels run from
// SKILL_LEVEL_NONE (1) to EMBARK_MAX_SKILL.

/// Profession name = the outfit the dwarf arrives in.
/proc/embark_professions()
	var/static/list/professions = list(
		"Miner" = /datum/outfit/dwarf/miner,
		"Woodcutter" = /datum/outfit/dwarf/logger,
		"Mason" = /datum/outfit/dwarf/mason,
		"Farmer" = /datum/outfit/dwarf/farmer,
		"Hunter" = /datum/outfit/dwarf/hunter,
		"Cook" = /datum/outfit/dwarf/chef,
		"Blacksmith" = /datum/outfit/dwarf/blacksmith,
		"Builder" = /datum/outfit/dwarf/builder,
		"Swordsdwarf" = /datum/outfit/dwarf/swordsdwarf,
		"Speardwarf" = /datum/outfit/dwarf/speardwarf,
		"Axedwarf" = /datum/outfit/dwarf/axedwarf,
		"Hammerdwarf" = /datum/outfit/dwarf/hammerdwarf,
		"Shielddwarf" = /datum/outfit/dwarf/shielddwarf)
	return professions

/// The embark profession that goes with a loadout outfit, if any.
/proc/embark_profession_of(outfit)
	if(!outfit)
		return null
	var/list/professions = embark_professions()
	for(var/name in professions)
		if(professions[name] == outfit)
			return name

/// Skill id = list(name, skill type).
/proc/embark_skills()
	var/static/list/skills = list(
		"mining" = list("Mining", /datum/skill/mining),
		"logging" = list("Woodcutting", /datum/skill/logging),
		"carpentry" = list("Carpentry", /datum/skill/carpentry),
		"masonry" = list("Masonry", /datum/skill/masonry),
		"construction" = list("Building", /datum/skill/construction),
		"farming" = list("Farming", /datum/skill/farming),
		"fishing" = list("Fishing", /datum/skill/fishing),
		"hunting" = list("Hunting", /datum/skill/hunting),
		"cooking" = list("Cooking", /datum/skill/cooking),
		"butchering" = list("Butchering", /datum/skill/butchering),
		"skinning" = list("Skinning", /datum/skill/skinning),
		"tailoring" = list("Tailoring", /datum/skill/tailoring),
		"smithing" = list("Smithing", /datum/skill/smithing),
		"pottery" = list("Pottery", /datum/skill/pottery),
		"bone_carving" = list("Bone carving", /datum/skill/bone_carving),
		"gem_setting" = list("Gem setting", /datum/skill/gem_setting),
		"writing" = list("Writing", /datum/skill/writing),
		"climbing" = list("Climbing", /datum/skill/climbing),
		"swimming" = list("Swimming", /datum/skill/swimming),
		"ambush" = list("Ambushing", /datum/skill/ambush),
		"riding" = list("Riding", /datum/skill/riding),
		"axe" = list("Axe", /datum/skill/melee/axe),
		"sword" = list("Sword", /datum/skill/melee/sword),
		"spear" = list("Spear", /datum/skill/melee/spear),
		"hammer" = list("Hammer", /datum/skill/melee/hammer),
		"shield" = list("Shield", /datum/skill/melee/shield),
		"bow" = list("Bow", /datum/skill/ranged/bow),
		"crossbow" = list("Crossbow", /datum/skill/ranged/crossbow),
		"bow" = list("Bow", /datum/skill/ranged/bow),
		"siege_engines" = list("Siege engines", /datum/skill/siege_engines),
		"appraisal" = list("Appraisal", /datum/skill/appraisal),
		"medicine" = list("Medicine", /datum/skill/medicine))
	return skills

/// Embark points for one skill at level (SKILL_LEVEL_NONE costs nothing).
/proc/embark_skill_cost(level)
	var/static/list/costs = list(0, 10, 25, 45, 70)
	return costs[clamp(level, SKILL_LEVEL_NONE, EMBARK_MAX_SKILL)]

/// Supply id = list(name, category, cost, path, materials, stack amount or 0, grade).
/proc/embark_supplies()
	var/static/list/supplies
	if(!supplies)
		var/list/copper_tool = list(PART_HANDLE = /datum/material/wood/pine/treated, PART_HEAD = /datum/material/copper)
		supplies = list(
			"pickaxe" = list("Pickaxe", "Tools", 20, /obj/item/pickaxe, copper_tool, 0, 1),
			"axe" = list("Axe", "Tools", 20, /obj/item/axe, copper_tool, 0, 1),
			"shovel" = list("Shovel", "Tools", 15, /obj/item/shovel, copper_tool, 0, 1),
			"chisel" = list("Chisel", "Tools", 15, /obj/item/chisel, copper_tool, 0, 1),
			"builder_hammer" = list("Builder's hammer", "Tools", 15, /obj/item/builder_hammer, copper_tool, 0, 1),
			"smithing_hammer" = list("Smithing hammer", "Tools", 15, /obj/item/smithing_hammer, copper_tool, 0, 1),
			"tongs" = list("Tongs", "Tools", 10, /obj/item/tongs, /datum/material/copper, 0, 1),
			"hoe" = list("Hoe", "Tools", 15, /obj/item/hoe, copper_tool, 0, 1),
			"knife" = list("Kitchen knife", "Tools", 10, /obj/item/kitchen/knife, copper_tool, 0, 1),
			"fishing_rod" = list("Fishing rod", "Tools", 8, /obj/item/fishing_rod, /datum/material/wood/pine/treated, 0, 0),
			"bow" = list("Bow", "Tools", 20, /obj/item/gun/bow, list(PART_PLANKS = /datum/material/wood/treated, PART_STRING = /datum/material/cloth/pig_tail_cotton), 0, 1),
			"arrows" = list("Quiver of arrows", "Tools", 20, /obj/item/storage/quiver/arrows/full/copper, null, 0, 0),
			"shears" = list("Shears", "Tools", 10, /obj/item/shears, /datum/material/copper, 0, 1),
			"log" = list("Pine log", "Materials", 3, /obj/item/log, /datum/material/wood/pine, 0, 0),
			"planks" = list("Planks (10)", "Materials", 10, /obj/item/stack/sheet/planks, null, 10, 0),
			"bricks" = list("Stone bricks (10)", "Materials", 5, /obj/item/stack/sheet/stone, null, 10, 0),
			"copper" = list("Copper ingot", "Materials", 8, /obj/item/ingot, /datum/material/copper, 0, 0),
			"iron" = list("Iron ingot", "Materials", 15, /obj/item/ingot, /datum/material/iron, 0, 0),
			"flux" = list("Flux (5)", "Materials", 5, /obj/item/stack/sheet/flux, null, 5, 0),
			"clay" = list("Clay (5)", "Materials", 5, /obj/item/stack/sheet/clay, null, 5, 0),
			"wool" = list("Wool (5)", "Materials", 8, /obj/item/stack/sheet/wool, null, 5, 0),
			"bandages" = list("Bandages (5)", "Medicine", 5, /obj/item/stack/bandage, null, 5, 0),
			"splints" = list("Splints (2)", "Medicine", 5, /obj/item/stack/splint, null, 2, 0),
			"crutch" = list("Crutch", "Medicine", 4, /obj/item/crutch, /datum/material/wood/pine/treated, 0, 0),
			"soap" = list("Soap", "Medicine", 8, /obj/item/soap/tallow, null, 0, 0),
			"plump_helmet" = list("Plump helmet", "Food and drink", 2, /obj/item/growable/plump_helmet, null, 0, 0),
			"turnip" = list("Turnip", "Food and drink", 2, /obj/item/growable/turnip, null, 0, 0),
			"potato" = list("Potato", "Food and drink", 2, /obj/item/growable/potato, null, 0, 0),
			"carrot" = list("Carrot", "Food and drink", 2, /obj/item/growable/carrot, null, 0, 0),
			"sausage" = list("Sausage", "Food and drink", 3, /obj/item/food/sausage, null, 0, 0),
			"beer" = list("Flask of beer", "Food and drink", 5, /obj/item/reagent_containers/glass/flask, null, 0, 0),
			"seeds_plump_helmet" = list("Plump helmet spawn", "Seeds", 1, /obj/item/growable/seeds/plump_helmet, null, 0, 0),
			"seeds_cave_wheat" = list("Cave wheat seeds", "Seeds", 1, /obj/item/growable/seeds/cave_wheat, null, 0, 0),
			"seeds_barley" = list("Barley seeds", "Seeds", 1, /obj/item/growable/seeds/barley, null, 0, 0),
			"seeds_turnip" = list("Turnip seeds", "Seeds", 1, /obj/item/growable/seeds/turnip, null, 0, 0),
			"seeds_carrot" = list("Carrot seeds", "Seeds", 1, /obj/item/growable/seeds/carrot, null, 0, 0),
			"seeds_pig_tail" = list("Pig tail seeds", "Seeds", 1, /obj/item/growable/seeds/pig_tail, null, 0, 0),
			"seeds_sweet_pod" = list("Sweet pod seeds", "Seeds", 1, /obj/item/growable/seeds/sweet_pod, null, 0, 0),
			"seeds_cotton" = list("Cotton seeds", "Seeds", 1, /obj/item/growable/seeds/cotton, null, 0, 0),
			"seeds_dimple_cup" = list("Dimple cup spawn (blue dye)", "Seeds", 1, /obj/item/growable/seeds/dimple_cup, null, 0, 0),
			"seeds_hide_root" = list("Hide root seeds (red dye)", "Seeds", 1, /obj/item/growable/seeds/hide_root, null, 0, 0),
			"seeds_blade_weed" = list("Blade weed seeds (green dye)", "Seeds", 1, /obj/item/growable/seeds/blade_weed, null, 0, 0),
			"seeds_sliver_barb" = list("Sliver barb seeds (black dye)", "Seeds", 1, /obj/item/growable/seeds/sliver_barb, null, 0, 0))
	return supplies

/// Animals that can walk beside the first wagon, listed like embark_supplies(). They are no goods: caravans bring a few
/// of their own accord (economy/animal_trade.dm), and a herder in a town sells others.
/proc/embark_animals()
	var/static/list/animals = list(
		"nanny_goat" = list("Nanny goat", "Animals", 35, /mob/living/simple_animal/goat/f),
		"billy_goat" = list("Billy goat", "Animals", 25, /mob/living/simple_animal/goat/m),
		"ewe" = list("Ewe", "Animals", 40, /mob/living/simple_animal/sheep/f),
		"ram" = list("Ram", "Animals", 30, /mob/living/simple_animal/sheep/m),
		"hen" = list("Hen", "Animals", 10, /mob/living/simple_animal/chicken/hen),
		"rooster" = list("Rooster", "Animals", 8, /mob/living/simple_animal/chicken/rooster),
		"cat" = list("Cat", "Animals", 10, /mob/living/simple_animal/pet/cat),
		"dog_female" = list("Dog, female", "Animals", 16, /mob/living/simple_animal/hostile/dog/female),
		"dog_male" = list("Dog, male", "Animals", 14, /mob/living/simple_animal/hostile/dog/male),
		"war_dog" = list("War dog", "Animals", 45, /mob/living/simple_animal/hostile/dog/war),
		"cow" = list("Cow", "Animals", 60, /mob/living/simple_animal/livestock/cattle/cow),
		"bull" = list("Bull", "Animals", 45, /mob/living/simple_animal/livestock/cattle/bull),
		"sow" = list("Sow", "Animals", 30, /mob/living/simple_animal/livestock/pig/sow),
		"boar" = list("Boar", "Animals", 25, /mob/living/simple_animal/livestock/pig/boar),
		"mare" = list("Mare", "Animals", 90, /mob/living/simple_animal/livestock/horse/mare),
		"stallion" = list("Stallion", "Animals", 80, /mob/living/simple_animal/livestock/horse/stallion))
	return animals

/// All that an embark plan can take along.
/proc/embark_catalogue()
	var/static/list/catalogue
	if(!catalogue)
		catalogue = embark_supplies() + embark_animals()
	return catalogue

/// Puts one animal of kind id at T, belonging to the fortress. Returns it.
/proc/embark_make_animal(id, turf/T)
	var/list/entry = embark_animals()[id]
	if(!entry)
		return null
	var/path = entry[4]
	var/mob/living/simple_animal/animal = new path(T)
	animal.tame = TRUE
	return animal

/// Makes one unit of supply id at loc. Returns the item.
/proc/embark_make_supply(id, atom/loc)
	var/list/entry = embark_supplies()[id]
	if(!entry)
		return null
	var/path = entry[4]
	var/obj/item/I = entry[6] ? new path(loc, entry[6]) : new path(loc)
	if(entry[5])
		I.apply_material(entry[5])
	if(entry[7])
		I.update_stats(entry[7])
	if(id == "beer")
		I.reagents?.add_reagent(/datum/reagent/consumable/ethanol/beer, I.reagents.maximum_volume)
	return I

/datum/embark_plan
	/// One list(name, profession, skills) per dwarf.
	var/list/dwarves = list()
	/// Supply id = count.
	var/list/supplies = list()
	/// What the wagon may cost: the world's embark points (world_params.dm).
	var/budget = EMBARK_POINTS

/// The balanced plan Play Now takes. Every blueprint needs a builder's hammer, the bench and
/// anvil that make one included, so the wagon brings the first.
/datum/embark_plan/proc/play_now()
	dwarves = list(
		list("name" = "", "profession" = "Miner", "skills" = list("mining" = SKILL_LEVEL_COMPETENT)),
		list("name" = "", "profession" = "Miner", "skills" = list("mining" = SKILL_LEVEL_ADEQUATE, "masonry" = SKILL_LEVEL_NOVICE)),
		list("name" = "", "profession" = "Woodcutter", "skills" = list("logging" = SKILL_LEVEL_ADEQUATE, "carpentry" = SKILL_LEVEL_NOVICE)),
		list("name" = "", "profession" = "Mason", "skills" = list("masonry" = SKILL_LEVEL_ADEQUATE, "construction" = SKILL_LEVEL_NOVICE)),
		list("name" = "", "profession" = "Farmer", "skills" = list("farming" = SKILL_LEVEL_ADEQUATE, "butchering" = SKILL_LEVEL_NOVICE)),
		list("name" = "", "profession" = "Cook", "skills" = list("cooking" = SKILL_LEVEL_ADEQUATE)),
		list("name" = "", "profession" = "Blacksmith", "skills" = list("smithing" = SKILL_LEVEL_ADEQUATE)))
	supplies = list(
		"pickaxe" = 1, "axe" = 1, "builder_hammer" = 1, "log" = 10, "planks" = 3, "bricks" = 2,
		"copper" = 5, "iron" = 2, "flux" = 2,
		"plump_helmet" = 30, "turnip" = 20, "sausage" = 20, "beer" = 20,
		"seeds_plump_helmet" = 10, "seeds_cave_wheat" = 10, "seeds_barley" = 5,
		"seeds_turnip" = 5, "seeds_carrot" = 5, "seeds_pig_tail" = 5, "seeds_cotton" = 5)
	trim_to_budget()
	return src

/// Leaves things behind until the plan fits its budget: supplies first, most of what
/// there is most of, then skills.
/datum/embark_plan/proc/trim_to_budget()
	while(points_left() < 0 && length(supplies))
		var/most
		for(var/id in supplies)
			if(!most || supplies[id] > supplies[most])
				most = id
		supplies[most] = round(supplies[most] / 2)
		if(!supplies[most])
			supplies -= most
	if(points_left() < 0)
		for(var/list/dwarf in dwarves)
			dwarf["skills"] = list()

/datum/embark_plan/proc/skill_points()
	. = 0
	for(var/list/dwarf in dwarves)
		var/list/skills = dwarf["skills"]
		for(var/id in skills)
			. += embark_skill_cost(skills[id])

/datum/embark_plan/proc/supply_points()
	. = 0
	var/list/catalogue = embark_catalogue()
	for(var/id in supplies)
		var/list/entry = catalogue[id]
		if(entry)
			. += entry[3] * supplies[id]

/datum/embark_plan/proc/points_left()
	return budget - skill_points() - supply_points()

/// Supply items the wagon carries.
/datum/embark_plan/proc/supply_count()
	. = 0
	for(var/id in supplies)
		. += supplies[id]

/datum/embark_plan/proc/to_list()
	var/list/dwarf_data = list()
	for(var/list/dwarf in dwarves)
		var/list/skills = dwarf["skills"]
		dwarf_data += list(list("name" = dwarf["name"], "profession" = dwarf["profession"], "skills" = skills.Copy()))
	return list("dwarves" = dwarf_data, "supplies" = supplies.Copy(), "budget" = budget)

/// Fills the plan from decoded JSON. Returns null, or what is wrong. The budget is the
/// one the plan was made with, unless points gives another (a template kept for some
/// other world).
/datum/embark_plan/proc/from_list(list/data, points)
	if(!islist(data) || !islist(data["dwarves"]) || !islist(data["supplies"]))
		return "a plan needs dwarves and supplies"
	if(length(data["dwarves"]) != EMBARK_DWARVES)
		return "a wagon carries exactly [EMBARK_DWARVES] dwarves"
	var/list/professions = embark_professions()
	var/list/known_skills = embark_skills()
	var/list/new_dwarves = list()
	for(var/list/dwarf in data["dwarves"])
		if(!islist(dwarf))
			return "every dwarf must be an object"
		if(!(dwarf["profession"] in professions))
			return "unknown profession [dwarf["profession"]]"
		var/name = istext(dwarf["name"]) ? fortress_clean_name(dwarf["name"]) : ""
		var/list/skills = list()
		if(!isnull(dwarf["skills"]) && !islist(dwarf["skills"]))
			return "skills must be an object"
		for(var/id in dwarf["skills"])
			if(!(id in known_skills))
				return "unknown skill [id]"
			var/level = dwarf["skills"][id]
			if(!isnum(level) || level != round(level) || level < SKILL_LEVEL_NONE || level > EMBARK_MAX_SKILL)
				return "skill levels run from [SKILL_LEVEL_NONE] to [EMBARK_MAX_SKILL]"
			if(level > SKILL_LEVEL_NONE)
				skills[id] = level
		new_dwarves += list(list("name" = name || "", "profession" = dwarf["profession"], "skills" = skills))
	var/list/catalogue = embark_catalogue()
	var/list/new_supplies = list()
	for(var/id in data["supplies"])
		if(!(id in catalogue))
			return "unknown supply [id]"
		var/count = data["supplies"][id]
		if(!isnum(count) || count != round(count) || count < 0 || count > EMBARK_SUPPLY_LIMIT)
			return "supply counts run from 0 to [EMBARK_SUPPLY_LIMIT]"
		if(count)
			new_supplies[id] = count
	dwarves = new_dwarves
	supplies = new_supplies
	budget = isnum(points) ? points : (isnum(data["budget"]) ? clamp(data["budget"], 0, 10000) : EMBARK_POINTS)
	if(points_left() < 0)
		return "the plan costs [budget - points_left()] of [budget] embark points"
	return null

// ---- templates ----------------------------------------------------------------

/proc/embark_template_path(ckey)
	return "[EMBARK_TEMPLATE_FOLDER][ckey(ckey)].json"

/// Template name = plan list, for ckey.
/proc/embark_templates(ckey)
	var/path = embark_template_path(ckey)
	if(!fexists(path))
		return list()
	var/list/data
	try
		data = json_decode(file2text(path))
	catch
		return list()
	return islist(data) ? data : list()

/// Keeps plan as template name for ckey. Returns null, or what is wrong.
/proc/embark_save_template(ckey, name, datum/embark_plan/plan)
	name = fortress_clean_name(name)
	if(!name)
		return "That name can't be used."
	var/list/templates = embark_templates(ckey)
	if(!(name in templates) && length(templates) >= EMBARK_TEMPLATE_LIMIT)
		return "You can keep at most [EMBARK_TEMPLATE_LIMIT] templates. Delete one first."
	templates[name] = plan.to_list()
	return embark_write_templates(ckey, templates)

/proc/embark_delete_template(ckey, name)
	var/list/templates = embark_templates(ckey)
	templates -= name
	return embark_write_templates(ckey, templates)

/proc/embark_write_templates(ckey, list/templates)
	var/path = embark_template_path(ckey)
	if(fexists(path) && (!fdel(path) || fexists(path)))
		return "Could not replace the saved embark templates."
	if(length(templates) && !text2file(json_encode(templates), path))
		return "Could not save the embark templates."
	return null

// ---- arrival in the fortress ------------------------------------------------

/datum/fortress_state
	/// The first wagon has arrived (saved), so it never arrives twice.
	var/embarked = FALSE

/mob
	/// The profession an embark dwarf arrived with, so a claim can match it.
	var/fortress_profession

/// The open tiles within reach of arrival where dwarves and crates may stand: dry ones if there are any.
/proc/fortress_arrival_spots(turf/arrival, reach = 3)
	. = list()
	var/list/wet = list()
	for(var/turf/T in range(reach, arrival))
		if(isclosedturf(T) || T.is_blocked_turf())
			continue
		if(istype(T, /turf/open/water))
			wet += T
		else
			. += T
	if(!length(.))
		return length(wet) ? wet : list(arrival)

/// Takes a random tile out of spots, so no two arrivals get the same one. Once they are all
/// taken it looks for open tiles further out.
/proc/fortress_take_spot(list/spots, turf/arrival)
	if(!length(spots))
		spots += fortress_arrival_spots(arrival, 6)
	return pick_n_take(spots)

/// The plan of the wagon that comes to site, or null when none does. A lobby's fortress always
/// gets one: the balanced wagon, when its own plan did not reach this world or can't be read.
/proc/fortress_arrival_plan(datum/embark_site/site, lobby_fortress = fortress_slot_world())
	RETURN_TYPE(/datum/embark_plan)
	if(!site.from_file || (!islist(site.embark) && !lobby_fortress))
		return null
	var/datum/embark_plan/plan = new
	var/error = islist(site.embark) ? plan.from_list(site.embark) : "fortress.json has no embark plan"
	if(!error)
		return plan
	log_world("ERROR: Embark: [error].[lobby_fortress ? " The balanced wagon comes instead." : ""]")
	return lobby_fortress ? plan.play_now() : null

/// Brings the first wagon and its seven sleeping dwarves to the map edge when
/// a fortress with an embark plan starts for the first time.
/proc/fortress_embark_arrive()
	var/datum/embark_site/site = embark_site()
	if(GLOB.fortress.embarked)
		return
	var/datum/embark_plan/plan = fortress_arrival_plan(site)
	if(!plan)
		return
	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	var/turf/arrival = get_turf(landmark)
	if(!arrival)
		log_world("Embark: no map edge to arrive at; the wagon did not come.")
		return
	GLOB.fortress.embarked = TRUE
	var/list/spots = fortress_arrival_spots(arrival)
	embark_unload_wagon(plan, arrival, spots)
	for(var/list/dwarf in plan.dwarves)
		embark_make_dwarf(dwarf, fortress_take_spot(spots, arrival))
	GLOB.fortress.add_chronicle("Seven dwarves arrived by wagon to [GLOB.fortress.reclaims ? "reclaim" : "found"] [site.fortress_name || "the fortress"].")
	log_world("Embark: wagon arrived at [arrival.x],[arrival.y],[arrival.z] with [plan.supply_count()] supplies.")

/// Spawns baseline autonomous AI embark dwarves (and an embark wagon with starter supplies if
/// none is on the map) on single-round servers (FORTRESS_ROLE round) when fewer players started
/// than round_ai_dwarf_target. Latejoiners and observer ghosts can claim any unclaimed dwarf.
/proc/fortress_round_crew_arrive(force = FALSE, target_override = null)
	. = list()
	var/datum/embark_site/site = embark_site()
	if(!fortress_round_world() || site.from_file || GLOB.fortress.embarked || GLOB.adventure)
		return
	#ifdef CIBUILDING
	if(!force)
		return
	#endif
	var/target = isnum(target_override) ? round(target_override) : CONFIG_GET(number/round_ai_dwarf_target)
	if(target <= 0)
		return
	var/turf/arrival
	var/living_count = 0
	var/list/covered_professions = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || H.stat == DEAD)
			continue
		living_count++
		if(!arrival && isturf(H.loc))
			arrival = H.loc
		var/prof = H.fortress_profession || embark_profession_of(H.client?.prefs?.loadout)
		if(prof)
			covered_professions[prof] = TRUE
	if(!arrival && length(GLOB.dwarf_starts))
		arrival = get_turf(pick(GLOB.dwarf_starts))
	if(!arrival && length(GLOB.start_landmarks_map_edge))
		arrival = get_turf(pick(GLOB.start_landmarks_map_edge))
	if(!arrival)
		return
	GLOB.fortress.embarked = TRUE
	var/datum/embark_plan/plan = new
	plan.play_now()
	var/list/spots = fortress_arrival_spots(arrival)
	if(!length(GLOB.embark_wagons))
		embark_unload_wagon(plan, arrival, spots)
	var/needed = max(0, target - living_count)
	if(needed <= 0)
		return
	var/list/ordered_entries = list()
	var/list/deferred_entries = list()
	var/needs_builder = !(locate(/obj/item/builder_hammer) in GLOB.world_items) && !covered_professions["Builder"]
	if(needs_builder)
		ordered_entries += list(list("name" = "", "profession" = "Builder", "skills" = list("construction" = SKILL_LEVEL_ADEQUATE, "carpentry" = SKILL_LEVEL_NOVICE)))
		covered_professions["Builder"] = TRUE
	for(var/list/entry as anything in plan.dwarves)
		var/prof = entry["profession"]
		if(!covered_professions[prof])
			ordered_entries += list(entry)
			covered_professions[prof] = TRUE
		else
			deferred_entries += list(entry)
	ordered_entries += deferred_entries
	if(!length(ordered_entries))
		return
	for(var/i in 1 to needed)
		var/list/chosen_entry = ordered_entries[((i - 1) % length(ordered_entries)) + 1]
		var/mob/living/carbon/human/companion = embark_make_dwarf(chosen_entry, fortress_take_spot(spots, arrival))
		if(dwarf_ai_allowed(companion))
			dwarf_ai_take(companion)
		. += companion
	var/spawned = length(.)
	if(spawned)
		GLOB.fortress.add_chronicle("[spawned] companion [spawned == 1 ? "dwarf" : "dwarves"] arrived to help establish the stronghold.")
		log_world("Round embark: spawned [spawned] autonomous companion dwarves at [arrival.x],[arrival.y],[arrival.z].")

/// Packs the plan's supplies into wagon crates around the arrival point, one crate to a tile.
/// Returns the wagon placed here, or null. Animals stand beside them. The tiles all of these take are removed
/// from spots, so no dwarf is left standing on top of them.
/proc/embark_unload_wagon(datum/embark_plan/plan, turf/arrival, list/spots)
	var/obj/structure/embark_wagon/wagon = embark_place_wagon(arrival)
	if(wagon)
		// Its own tile, not just the arrival one: a fallback put it on another.
		spots -= get_turf(wagon)
	var/obj/structure/closet/crate/wooden/crate
	var/packed = 0
	for(var/id in plan.supplies)
		for(var/n in 1 to plan.supplies[id])
			if(embark_animals()[id])
				embark_make_animal(id, fortress_take_spot(spots, arrival))
				continue
			if(!crate || packed >= 40)
				crate = new(fortress_take_spot(spots, arrival))
				crate.name = "wagon crate"
				crate.desc = "Supplies brought by the first wagon."
				packed = 0
			embark_make_supply(id, crate)
			packed++
	embark_leave_pockets(spots)
	return wagon

/// Takes the tiles out of spots that crates, the wagon and rock shut in, unless there are no others.
/proc/embark_leave_pockets(list/spots)
	var/list/shut_in = list()
	for(var/turf/T as anything in spots)
		if(length(dwarf_ai_pocket(null, T, 0)) <= DWARF_POCKET)
			shut_in += T
	if(length(shut_in) < length(spots))
		spots -= shut_in

// ---- the embark wagon --------------------------------------------------------
//
// The wagon the first seven dwarves ride in, after Dwarf Fortress. It is a
// starting structure, not a vehicle: it never moves, cannot be driven, and
// holds nothing itself. Its crates lie around it, and it breaks down into
// logs, which is the whole point of it once the supplies are out.

/// The wagon itself, put down at the arrival point unless something is there.
/proc/embark_place_wagon(turf/arrival)
	if(!arrival)
		return null
	if(locate(/obj/structure/embark_wagon) in range(3, arrival))
		return null
	var/turf/T = arrival
	if(!isclosedturf(T) && !T.is_blocked_turf())
		return new /obj/structure/embark_wagon(T)
	// The arrival tile is taken (a landmark on a wall, say): take the nearest
	// open tile of the same storey rather than lose the wagon entirely.
	for(var/turf/near in range(3, arrival))
		if(!isclosedturf(near) && !near.is_blocked_turf())
			return new /obj/structure/embark_wagon(near)
	return null

GLOBAL_LIST_EMPTY(embark_wagons)

/obj/structure/embark_wagon
	name = "wagon"
	desc = "The wagon the first dwarves rode in. Its crates lie around it, and it can be broken up for logs."
	icon = 'dwarfs/icons/structures/trade.dmi'
	icon_state = "wagon"
	pixel_x = -16
	base_pixel_x = -16
	anchored = TRUE
	density = TRUE
	max_integrity = 200
	materials = /datum/material/wood/treated
	/// Logs a dwarf gets for breaking it up.
	var/logs = 6

/obj/structure/embark_wagon/Initialize(mapload)
	. = ..()
	GLOB.embark_wagons += src

/obj/structure/embark_wagon/Destroy()
	GLOB.embark_wagons -= src
	return ..()

/obj/structure/embark_wagon/examine(mob/user)
	. = ..()
	. += span_notice("Break it up with an axe for [logs] log\s.")

/obj/structure/embark_wagon/attackby(obj/item/I, mob/living/user, params)
	if(!user || !I || user.a_intent == INTENT_HARM || I.tool_behaviour != TOOL_AXE)
		return ..()
	return break_up(I, user)

/// Has user break the wagon into logs. Returns TRUE.
/obj/structure/embark_wagon/proc/break_up(obj/item/I, mob/living/user)
	to_chat(user, span_notice("You start breaking up [src]..."))
	if(!I.use_tool(src, user, 4 SECONDS, volume = 50, used_skill = /datum/skill/logging) || QDELETED(src) || QDELETED(user))
		return TRUE
	var/turf/T = get_turf(src)
	if(!T)
		return TRUE
	var/wagon_storey = storey_of(src)
	for(var/n in 1 to logs)
		var/obj/item/log/L = new(T)
		if(wagon_storey)
			L.set_storey(wagon_storey)
		if(materials)
			L.apply_material(materials)
	user.adjust_experience(/datum/skill/logging, 8)
	visible_message(span_notice("[src] comes apart into logs."))
	qdel(src)
	return TRUE

/// Makes one sleeping embark dwarf from a plan entry.
/proc/embark_make_dwarf(list/dwarf, turf/T)
	var/mob/living/carbon/human/H = new(T)
	if(!isdwarf(H))
		H.set_species(/datum/species/dwarf, icon_update = FALSE)
	randomize_human(H)
	if(dwarf["name"])
		H.real_name = dwarf["name"]
	else
		H.real_name = H.dna.species.random_name(H.gender, TRUE)
	H.name = H.real_name
	H.dna.real_name = H.real_name
	H.fortress_profession = dwarf["profession"]
	H.fortress_wave = dwarf["wave"] || "embark"
	fortress_put_to_sleep(H)
	var/list/known_skills = embark_skills()
	var/list/skills = dwarf["skills"]
	for(var/id in skills)
		var/skill_type = known_skills[id][2]
		H.set_experience(skill_type, SKILL_EXP_LIST[skills[id]], TRUE)
	var/outfit = embark_professions()[dwarf["profession"]]
	if(outfit)
		H.equipOutfit(outfit)
	H.update_body()
	H.update_hair()
	H.update_body_parts()
	return H

/// Who else is in the fortress that nobody plays, for a player who has just taken H. Null when there is nobody.
/proc/fortress_companions_text(mob/living/carbon/human/H)
	var/list/trades = list()
	for(var/mob/living/carbon/human/other as anything in GLOB.dwarf_list)
		if(other == H || QDELETED(other) || other.fortress_owner || !other.fortress_profession || !fortress_dwarf_free(other))
			continue
		trades += "a [lowertext(other.fortress_profession)]"
	var/count = length(trades)
	if(!count)
		return null
	if(count > EMBARK_DWARVES)
		trades = null
	var/who = "[count] more [count == 1 ? "dwarf" : "dwarves"] here [count == 1 ? "has" : "have"] no player[trades ? ": [english_list(trades)]" : ""]."
	if(embark_site().ai_work)
		return "[who] They work on their own. Open Fortress in the Fortress tab to say what you want done."
	return "[who] They sleep until a player takes them. The leader can have them work instead, on the fortress's page in the lobby."

/proc/fortress_tell_companions(mob/living/carbon/human/H)
	if(QDELETED(H))
		return
	var/text = fortress_companions_text(H)
	if(text)
		to_chat(H, span_notice(text))

/// Transfers observer ghost into an unclaimed embark or migrant dwarf H, releasing AI control.
/proc/observer_claim_dwarf(mob/dead/observer/ghost, mob/living/carbon/human/H)
	if(QDELETED(ghost) || !istype(ghost) || QDELETED(H) || !istype(H) || H.stat == DEAD)
		return FALSE
	var/ckey_to_use = ghost.ckey || ckey(ghost.key)
	if(!ckey_to_use || GLOB.adventure)
		return FALSE
	if(H.fortress_owner || H.key || !H.fortress_profession || !fortress_dwarf_free(H))
		return FALSE
	if(length(H.fortress_reserved) && world.time < H.fortress_reserved_until && !(ckey_to_use in H.fortress_reserved))
		return FALSE
	for(var/mob/living/carbon/human/existing as anything in GLOB.dwarf_list)
		if(!QDELETED(existing) && existing.stat != DEAD && (existing.fortress_owner == ckey_to_use || existing.ckey == ckey_to_use))
			return FALSE
	var/was_asleep = HAS_TRAIT_FROM(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	var/old_key = fortress_member_key(H)
	H.fortress_owner = ckey_to_use
	GLOB.fortress?.rekey_fortress_member(old_key, ckey_to_use)
	H.fortress_reserved = null
	fortress_wake_dwarf(H)
	if(istype(H.ai_controller, /datum/ai_controller/dwarf))
		var/datum/ai_controller/dwarf/ctrl = H.ai_controller
		ctrl.on_sentience_gained()
		ctrl.set_ai_status(AI_STATUS_OFF)
	if(!H.mind)
		H.mind_initialize()
	H.mind.assigned_role = "Dwarf"
	SSticker.minds |= H.mind
	GLOB.joined_player_list |= ckey_to_use
	if(ghost.key)
		H.key = ghost.key
	H.client?.init_verbs()
	to_chat(H, span_notice("You are [H.real_name], a [lowertext(H.fortress_profession)] of the fortress.[was_asleep ? " You wake at the map edge." : " You take over where [H.p_they()] stood."]"))
	fortress_tell_companions(H)
	if(!QDELETED(ghost))
		qdel(ghost)
	return TRUE

/mob/dead/observer/verb/join_unclaimed_dwarf()
	set name = "Join Unclaimed Dwarf"
	set category = "Ghost"
	set desc = "Step into an unclaimed embark or migrant dwarf."
	if(!client || !SSticker?.HasRoundStarted() || GLOB.adventure)
		to_chat(src, span_warning("There is no active fortress to join right now."))
		return
	if(!fortress_admitted(ckey, client) || is_banned_from(ckey, "Dwarf"))
		to_chat(src, span_warning("You are not permitted to take a dwarf in this fortress."))
		return
	for(var/mob/living/carbon/human/existing as anything in GLOB.dwarf_list)
		if(!QDELETED(existing) && existing.stat != DEAD && (existing.fortress_owner == ckey || existing.ckey == ckey))
			to_chat(src, span_warning("You already have a living dwarf ([existing.real_name]) in this fortress."))
			return
	var/list/choices = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.fortress_owner || H.key || !H.fortress_profession || !fortress_dwarf_free(H))
			continue
		if(length(H.fortress_reserved) && world.time < H.fortress_reserved_until && !(ckey in H.fortress_reserved))
			continue
		var/label = "[H.real_name] ([H.fortress_profession])"
		if(choices[label])
			label = "[label] #[length(choices) + 1]"
		choices[label] = H
	if(!length(choices))
		to_chat(src, span_warning("Every living dwarf in the fortress is already claimed."))
		return
	var/picked = tgui_input_list(src, "Choose an unclaimed dwarf to play:", "Join Unclaimed Dwarf", choices)
	if(!picked || QDELETED(src) || !client || !fortress_admitted(ckey, client) || is_banned_from(ckey, "Dwarf"))
		return
	var/mob/living/carbon/human/chosen = choices[picked]
	if(!observer_claim_dwarf(src, chosen))
		to_chat(src, span_warning("That dwarf is no longer free to take."))
