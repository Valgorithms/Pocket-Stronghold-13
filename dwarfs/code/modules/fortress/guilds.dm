// Guilds and guildhalls (Fortress Mode), after Dwarf Fortress.
//
// - A grown dwarf belongs to the craft it knows best (craft_of()). Once GUILD_MEMBERS of one
//   craft live in a fortress of some size they found a guild. It goes when its last member does.
// - A guild asks for a guildhall on the Petitions page (petitions.dm). A yes has to be kept
//   within a year.
// - A guildhall is a zone (stockpiles.dm) for one craft, or for all of them. What lies and
//   stands in it makes it a meeting place, a guildhall or a grand guildhall.
// - Demonstrate (Character tab) in a guildhall shows a craft to everybody in it. Whoever knows less of
//   it than the one who shows it learns, children too, and more in a richer hall. No guild is
//   needed for that.
//
// Dwarves nobody plays do the same on their own (dwarf_ai/dwarf_learning.dm).

/// The members a guild starts with, and the dwarves a fortress needs before it has any.
#define GUILD_MEMBERS 3
#define GUILD_DWARVES 8
/// The chance each half minute that dwarves who could found a guild do.
#define GUILD_CHANCE 10
/// What a hall is worth from which it is a grand one.
#define GUILDHALL_GRAND_VALUE 2500
/// How long a demonstration takes, and how long before the same dwarf gives or learns from another.
#define LESSON_TIME (25 SECONDS)
#define LESSON_REST (5 MINUTES)
/// The level from which somebody has something to show.
#define LESSON_LEVEL SKILL_LEVEL_ADEQUATE
/// What a demonstration teaches, for each rank of the hall.
#define LESSON_EXPERIENCE 20

/mob/living/carbon/human
	/// When this dwarf may show its craft again, and learn from another.
	var/tmp/next_demonstration = 0
	var/tmp/next_lesson = 0

/datum/stockpile
	/// For a guildhall: the craft it is for (guild_crafts()), or null for every craft.
	var/craft
	/// Until when somebody is showing a craft here.
	var/tmp/lesson_until = 0
	/// Until when dwarves are gathering here to learn.
	var/tmp/gathering_until = 0

/datum/fortress_state
	/// Craft = list("name" = name, "founded" = date).
	var/list/guilds = list()

/// The crafts that have guilds: "who" its people are, "emblem" what a guild is named for, "skills" = skill and how the work looks.
/proc/guild_crafts()
	var/static/list/crafts = list(
		"mining" = list("who" = "miners", "emblem" = "Picks", "skills" = list(/datum/skill/mining = "mine")),
		"stonework" = list("who" = "masons", "emblem" = "Chisels", "skills" = list(/datum/skill/masonry = "chisel", /datum/skill/construction = "hammer", /datum/skill/pottery = "tinker")),
		"woodwork" = list("who" = "woodworkers", "emblem" = "Axes", "skills" = list(/datum/skill/carpentry = "saw", /datum/skill/logging = "chop")),
		"metalwork" = list("who" = "smiths", "emblem" = "Hammers", "skills" = list(/datum/skill/smithing = "hammer")),
		"fine crafts" = list("who" = "craftsdwarves", "emblem" = "Needles", "skills" = list(/datum/skill/bone_carving = "chisel", /datum/skill/gem_setting = "tinker", /datum/skill/tailoring = "sew", /datum/skill/skinning = "slice")),
		"food" = list("who" = "farmers and cooks", "emblem" = "Sheaves", "skills" = list(/datum/skill/farming = "till", /datum/skill/cooking = "stir", /datum/skill/butchering = "butcher", /datum/skill/fishing = "fish", /datum/skill/hunting = "butcher")),
		"healing" = list("who" = "healers", "emblem" = "Bandages", "skills" = list(/datum/skill/medicine = "treat")),
		"engineering" = list("who" = "engineers", "emblem" = "Winches", "skills" = list(/datum/skill/siege_engines = "crank")),
	)
	return crafts

/proc/skill_words(skill_type)
	var/datum/skill/skill = skill_type
	return lowertext(initial(skill.name))

// ---- who belongs to which ---------------------------------------------------

/// The craft H knows best, or null while it knows none.
/proc/craft_of(mob/living/carbon/human/H)
	if(H.is_child())
		return null
	var/most = 0
	for(var/craft in guild_crafts())
		for(var/skill_type in guild_crafts()[craft]["skills"])
			var/datum/skill/known = H.known_skills[skill_type]
			if(known && known.experience > most && H.get_skill_level(skill_type) >= SKILL_LEVEL_NOVICE)
				most = known.experience
				. = craft

/// The living dwarves of craft.
/datum/fortress_state/proc/craft_members(craft)
	. = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && craft_of(H) == craft)
			. += H

/// The name of H's guild, or null.
/datum/fortress_state/proc/guild_name_of(mob/living/carbon/human/H)
	if(!length(guilds))
		return null
	var/list/guild = guilds[craft_of(H)]
	return guild?["name"]

/// The dwarves of craft found a guild. Returns its name.
/datum/fortress_state/proc/found_guild(craft)
	var/static/list/marks = list("Copper", "Silver", "Oaken", "Granite", "Amber", "Iron", "Garnet", "Marble", "Bronze", "Jet")
	var/name = "the [pick(marks)] [guild_crafts()[craft]["emblem"]]"
	guilds[craft] = list("name" = name, "founded" = date_text())
	var/text = "The fortress's [guild_crafts()[craft]["who"]] founded a guild, [name]."
	add_chronicle(text)
	tell_dwarves(span_boldnotice(text))
	return name

/// Every half minute: guilds are founded, end, and ask for halls.
/datum/fortress_state/proc/check_guilds()
	if(anyone_playing())
		update_guilds()

/datum/fortress_state/proc/update_guilds()
	var/big_enough = population() >= GUILD_DWARVES
	if(!length(guilds) && !big_enough)
		return
	var/list/counts = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		var/own = H.stat != DEAD && craft_of(H)
		if(own)
			counts[own]++
	for(var/craft in guild_crafts())
		var/count = counts[craft]
		if(!guilds[craft])
			if(big_enough && count >= GUILD_MEMBERS && !siege && prob(GUILD_CHANCE))
				found_guild(craft)
				return
			continue
		if(!count)
			end_guild(craft)
		else if(!siege && !guildhall_for(craft) && guild_may_ask(craft)) // petitions.dm
			add_petition(FORTRESS_GUILDHALL, guilds[craft]["name"], craft = craft)

/// The last member of the guild of craft is gone.
/datum/fortress_state/proc/end_guild(craft)
	add_chronicle("[capitalize(guilds[craft]["name"])], a guild, lost its last member.")
	guilds -= craft
	forget_guild_petitions(craft)

// ---- guildhalls -------------------------------------------------------------

/// The hall that serves craft and is worth enough, or null.
/datum/fortress_state/proc/guildhall_for(craft)
	RETURN_TYPE(/datum/stockpile)
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind == FORTRESS_GUILDHALL && S.serves_craft(craft) && guildhall_rank(S.location_value()) >= 2)
			return S

/datum/stockpile/proc/serves_craft(which)
	return kind == FORTRESS_GUILDHALL && which && (!craft || craft == which)

/// 1 for a meeting place, 2 for a guildhall, 3 for a grand guildhall.
/proc/guildhall_rank(value)
	if(value >= GUILDHALL_GRAND_VALUE)
		return 3
	return value >= GUILDHALL_VALUE ? 2 : 1

/proc/guildhall_rank_name(rank)
	return list("meeting place", "guildhall", "grand guildhall")[clamp(rank, 1, 3)]

/// Gives hall S to craft, or to every craft. TRUE when it could.
/datum/fortress_state/proc/set_hall_craft(datum/stockpile/S, craft)
	if(S?.kind != FORTRESS_GUILDHALL || (craft && !guild_crafts()[craft]))
		return FALSE
	S.craft = craft || null
	return TRUE

/// A new hall is for the guild that was promised one first.
/datum/fortress_state/proc/set_up_guildhall(datum/stockpile/S)
	for(var/list/promise as anything in promises)
		var/craft = promise["craft"]
		if(!craft)
			continue
		var/has_one = FALSE
		for(var/datum/stockpile/other as anything in stockpiles)
			if(other != S && other.serves_craft(craft))
				has_one = TRUE
		if(!has_one)
			S.craft = craft
			return

/datum/stockpile/proc/guildhall_words()
	var/value = round(location_value())
	var/here = length(dwarves_inside())
	return "[guildhall_rank_name(guildhall_rank(value))] for [craft ? "the [guild_crafts()[craft]["who"]]" : "every craft"], worth [value], [here] inside"

// ---- demonstrations ---------------------------------------------------------

/// The skills of this hall that H knows well enough to show, the best known first.
/datum/stockpile/proc/skills_to_show(mob/living/carbon/human/H)
	. = list()
	if(kind != FORTRESS_GUILDHALL || H.is_child())
		return
	for(var/which in guild_crafts())
		if(!serves_craft(which))
			continue
		for(var/skill_type in guild_crafts()[which]["skills"])
			var/level = H.get_skill_level(skill_type)
			if(level < LESSON_LEVEL)
				continue
			if(length(.) && level > H.get_skill_level(.[1]))
				. = list(skill_type) + .
			else
				. += skill_type

/// TRUE when pupil could learn of skill_type from teacher now.
/proc/can_learn_from(mob/living/carbon/human/pupil, mob/living/carbon/human/teacher, skill_type)
	return pupil != teacher && pupil.stat == CONSCIOUS && world.time >= pupil.next_lesson && pupil.get_skill_level(skill_type) < teacher.get_skill_level(skill_type)

/// Who in the hall would learn from teacher showing skill_type.
/datum/stockpile/proc/pupils_for(mob/living/carbon/human/teacher, skill_type)
	. = list()
	for(var/mob/living/carbon/human/H as anything in dwarves_inside())
		if(can_learn_from(H, teacher, skill_type))
			. += H

/// The hall H stands in, or null.
/proc/guildhall_here(mob/living/carbon/human/H)
	RETURN_TYPE(/datum/stockpile)
	return GLOB.fortress?.location_at(get_turf(H), storey_of(H), FORTRESS_GUILDHALL)

/// Why H can't show anything here now, or null.
/mob/living/carbon/human/proc/demonstration_trouble()
	var/datum/stockpile/hall = guildhall_here(src)
	if(!hall)
		return "Stand in a guildhall. The leader or the manager marks one out on the Plan page of the Fortress window."
	if(world.time < next_demonstration)
		return "You showed your craft a short while ago. Rest first."
	if(world.time < hall.lesson_until)
		return "Somebody else is showing their craft here."
	if(!length(hall.skills_to_show(src)))
		return "You don't know [hall.craft ? "this hall's craft" : "any craft"] well enough to show it."

/// Shows skill_type to everybody in the hall. Returns how many learned something, or null when it was broken off.
/mob/living/carbon/human/proc/demonstrate(skill_type)
	var/datum/stockpile/hall = guildhall_here(src)
	if(demonstration_trouble() || !(skill_type in hall.skills_to_show(src)))
		return null
	var/work
	for(var/which in guild_crafts())
		work ||= guild_crafts()[which]["skills"][skill_type]
	hall.lesson_until = world.time + LESSON_TIME
	hall.gathering_until = max(hall.gathering_until, hall.lesson_until)
	next_demonstration = world.time + LESSON_REST
	visible_message(span_notice("[src] starts to show how [skill_words(skill_type)] is done."), span_notice("You start to show how [skill_words(skill_type)] is done."))
	limb_work_as(work)
	if(!do_after(src, LESSON_TIME, src))
		if(!QDELETED(hall))
			hall.lesson_until = 0
		next_demonstration = 0
		return null
	return finish_demonstration(hall, skill_type)

/// Everybody in the hall who can learns skill_type from src. Returns how many did, or null when src is not in it any more.
/mob/living/carbon/human/proc/finish_demonstration(datum/stockpile/hall, skill_type)
	if(QDELETED(hall) || guildhall_here(src) != hall)
		return null
	. = 0
	var/datum/fortress_state/fort = GLOB.fortress
	var/gain = LESSON_EXPERIENCE * guildhall_rank(hall.location_value())
	for(var/mob/living/carbon/human/pupil as anything in hall.pupils_for(src, skill_type))
		.++
		pupil.next_lesson = world.time + LESSON_REST
		pupil.adjust_experience(skill_type, gain)
		pupil.limb_aside("nod")
		to_chat(pupil, span_notice("You learn something of [skill_words(skill_type)] from [src]."))
		SEND_SIGNAL(pupil, COMSIG_ADD_MOOD_EVENT, "lesson", /datum/mood_event/lesson, null, null, skill_words(skill_type))
		fort.satisfy_need(pupil, NEED_LEARN)
		fort.satisfy_need(pupil, NEED_SOCIAL)
		if(relationship_dwarf(pupil) && relationship_dwarf(src))
			fort.add_bond(real_name, pupil.real_name, 1)
	fort.satisfy_need(src, NEED_CRAFT)
	if(.)
		fort.satisfy_need(src, NEED_SOCIAL)
		SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, "taught", /datum/mood_event/taught, null, null, skill_words(skill_type))
	to_chat(src, span_notice((. ? "You are done. [.] of those here learned from it." : "You are done. Nobody here could learn from it.")))

/mob/living/carbon/human/verb/fortress_demonstrate()
	set name = "Demonstrate"
	set category = "IC"
	set desc = "Show a craft you know to everybody in the guildhall, so that they learn from it."
	if(stat != CONSCIOUS)
		return
	var/trouble = demonstration_trouble()
	if(trouble)
		to_chat(src, span_warning(trouble))
		return
	var/datum/stockpile/hall = guildhall_here(src)
	var/list/lines = list()
	for(var/skill_type in hall.skills_to_show(src))
		var/pupils = length(hall.pupils_for(src, skill_type))
		lines += list(pick_line(skill_type, capitalize(skill_words(skill_type)), pupils ? "[pupils] here can learn from you." : "Nobody here can learn from you now.", icon = "graduation-cap"))
	var/skill_type = pick_one(src, "Demonstrate", "Which craft do you show?", lines)
	if(!skill_type || QDELETED(src) || stat != CONSCIOUS)
		return
	trouble = demonstration_trouble()
	if(trouble)
		to_chat(src, span_warning(trouble))
		return
	demonstrate(skill_type)

// ---- saving -----------------------------------------------------------------

/datum/fortress_state/proc/guilds_save_record(list/record)
	record["guilds"] = guilds

/datum/fortress_state/proc/guilds_load_record(list/record)
	guilds = list()
	var/list/saved = record["guilds"]
	if(!islist(saved))
		return
	for(var/craft in saved)
		var/list/guild = saved[craft]
		if(guild_crafts()[craft] && islist(guild) && istext(guild["name"]))
			guilds[craft] = list("name" = guild["name"], "founded" = "[guild["founded"]]")

/datum/mood_event/lesson
	mood_change = 2
	timeout = 10 MINUTES

/datum/mood_event/lesson/add_effects(craft)
	description = span_nicegreen("I learned something of [craft || "a craft"] in the guildhall.\n")

/datum/mood_event/taught
	mood_change = 3
	timeout = 10 MINUTES

/datum/mood_event/taught/add_effects(craft)
	description = span_nicegreen("I showed others how [craft || "my craft"] is done.\n")

#undef GUILD_MEMBERS
#undef GUILD_DWARVES
#undef GUILD_CHANCE
#undef GUILDHALL_GRAND_VALUE
#undef LESSON_TIME
#undef LESSON_REST
#undef LESSON_LEVEL
#undef LESSON_EXPERIENCE
