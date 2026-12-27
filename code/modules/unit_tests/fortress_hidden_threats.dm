/// Hidden threats: thieves, snatchers and ambushes keep out of sight until a dwarf that is awake
/// spots them, and do what they came for; a werebeast's bite curses, and the cursed turn
/// and turn back; a vampire drinks from the sleeping, is caught at it and confesses; and it all saves.
/datum/unit_test/fortress_hidden_threats
	var/list/made = list()
	var/list/saved_vars = list()
	var/chronicle_len

/datum/unit_test/fortress_hidden_threats/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/name in list("kobold_thefts", "captives", "next_werebeast", "moon_is_full", "moon_warned", "caravan_minutes", "justice_cases", "next_case_id", "stockpiles", "siege", "last_reports", "title"))
		saved_vars[name] = fort.vars[name]
	chronicle_len = length(fort.chronicle)
	SSfortress.can_fire = FALSE // It would hand the dwarves here to the AI, and they would walk off.
	fort.kobold_thefts = 0
	fort.captives = list()
	fort.justice_cases = list()
	fort.stockpiles = list()
	fort.siege = null
	test_skulking()
	test_thief()
	test_ambush()
	test_snatcher()
	test_werebeast()
	test_vampire()
	test_saving()

/datum/unit_test/fortress_hidden_threats/Destroy()
	for(var/datum/thing in made)
		if(!QDELETED(thing))
			qdel(thing)
	for(var/mob/living/simple_animal/hostile/werebeast/B as anything in GLOB.werebeasts)
		qdel(B)
	SSfortress.can_fire = TRUE
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)
	return ..()

/datum/unit_test/fortress_hidden_threats/proc/spot(x, y)
	var/turf/base = run_loc_floor_bottom_left
	return locate(base.x + x, base.y + y, base.z)

/// A dwarf of the fortress without a will of its own.
/datum/unit_test/fortress_hidden_threats/proc/dwarf(name, x, y, asleep = FALSE)
	var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = name, "profession" = "Miner"), spot(x, y))
	made += H
	QDEL_NULL(H.ai_controller)
	fortress_wake_dwarf(H)
	if(asleep)
		H.fall_asleep(10 MINUTES)
	return H

/datum/unit_test/fortress_hidden_threats/proc/skulker(type, x, y)
	var/mob/living/M = allocate(type, spot(x, y))
	M.picks_locks = TRUE
	var/mob/living/simple_animal/beast = M
	if(istype(beast))
		beast.wander = FALSE // or now and then it strolls away from the door whose lock it picks
	return M

/datum/unit_test/fortress_hidden_threats/proc/test_skulking()
	var/mob/living/carbon/human/sleeper = dwarf("Urist Asleep", 1, 0, TRUE)
	var/mob/living/K = skulker(/mob/living/simple_animal/hostile/retaliate/kobold/thief, 0, 0)
	var/datum/component/skulking/hiding = K.AddComponent(/datum/component/skulking, spot(4, 4))
	STOP_PROCESSING(SSprocessing, hiding)
	TEST_ASSERT_EQUAL(K.invisibility, SKULK_INVISIBILITY, "a skulker is out of sight")
	TEST_ASSERT(!skulker_seen_by(K), "a sleeping dwarf sees nobody")
	TEST_ASSERT(!length(dwarf_witnesses(spot(0, 0), 0)), "nor witnesses anything")
	var/list/threats = dwarf_ai_threats()
	TEST_ASSERT(!(K in threats), "nobody fights what they have not seen")
	var/mob/living/carbon/human/guard = dwarf("Urist Awake", 0, 1)
	TEST_ASSERT_EQUAL(skulker_seen_by(K), guard, "a dwarf that is awake beside it does")
	TEST_ASSERT(guard in dwarf_witnesses(spot(0, 0), 0), "and is a witness")
	TEST_ASSERT(!length(dwarf_witnesses(spot(0, 0), 0, list(guard))), "but not to its own deeds")
	hiding.process(1)
	TEST_ASSERT_EQUAL(K.skulking, SKULK_SEEN, "spotted, it is in the open")
	TEST_ASSERT(K.invisibility < SKULK_INVISIBILITY, "and seen")
	TEST_ASSERT(hiding.leaving, "and it runs")
	qdel(hiding)
	TEST_ASSERT_EQUAL(K.skulking, 0, "it is an ordinary kobold afterwards")
	qdel(K)
	qdel(sleeper)
	qdel(guard)

/datum/unit_test/fortress_hidden_threats/proc/test_thief()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/sleeper = dwarf("Urist Asleep", 4, 4, TRUE)
	var/mob/living/simple_animal/hostile/retaliate/kobold/thief/K = skulker(/mob/living/simple_animal/hostile/retaliate/kobold/thief, 0, 0)
	var/obj/item/ingot/gold = allocate(/obj/item/ingot, spot(0, 1))
	gold.apply_material(/datum/material/gold)
	TEST_ASSERT(thief_wants(K, gold), "gold beside a dwarf is worth stealing")
	var/datum/component/skulking/thief/hiding = K.AddComponent(/datum/component/skulking/thief, spot(2, 0))
	STOP_PROCESSING(SSprocessing, hiding)
	hiding.prize = gold
	hiding.act()
	TEST_ASSERT_EQUAL(K.load, gold, "the thief picks it up")
	TEST_ASSERT(hiding.leaving, "and makes off with it")
	K.drop_load()
	TEST_ASSERT(isturf(gold.loc) && !K.load, "it can drop it")
	K.take_load(gold)
	hiding.gone()
	TEST_ASSERT(QDELETED(K) && QDELETED(gold), "at the edge both are gone")
	TEST_ASSERT_EQUAL(fort.kobold_thefts, 1, "and the theft is counted")

	K = skulker(/mob/living/simple_animal/hostile/retaliate/kobold/thief, 0, 0)
	var/obj/item/ingot/more = allocate(/obj/item/ingot, spot(0, 1))
	K.AddComponent(/datum/component/skulking/thief, spot(2, 0))
	K.take_load(more)
	K.death()
	TEST_ASSERT(isturf(more.loc), "a thief that is killed drops what it has")
	TEST_ASSERT(!K.GetComponent(/datum/component/skulking), "and hides no more")
	qdel(K)

	// Locks hold it up, and no more.
	var/obj/structure/mineral_door/door = allocate(/obj/structure/mineral_door/material, spot(1, 2))
	var/datum/component/lock/lock = door.GetComponent(/datum/component/lock) || door.AddComponent(/datum/component/lock)
	lock.locked = TRUE
	K = skulker(/mob/living/simple_animal/hostile/retaliate/kobold/thief, 0, 2)
	TEST_ASSERT(siege_step_cost(K, spot(1, 2), 0) > 0, "a thief has a way through a locked door")
	skulker_pick_lock(K, spot(1, 2), 0)
	TEST_ASSERT(!lock.locked, "it picks the lock")
	qdel(K)
	qdel(door)
	qdel(sleeper)

/datum/unit_test/fortress_hidden_threats/proc/test_ambush()
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/ambush/band = send_ambush("goblin", spot(2, 2), 3)
	var/list/goblins = band.members.Copy()
	made += goblins
	TEST_ASSERT_EQUAL(length(goblins), 3, "three goblins lie in ambush")
	for(var/mob/living/M as anything in goblins)
		TEST_ASSERT_EQUAL(M.skulking, SKULK_HIDDEN, "all of them hidden")
		TEST_ASSERT(!M.ai_controller, "none of them fights yet")
	TEST_ASSERT(!fort.siege, "nobody knows of them")
	var/mob/living/carbon/human/seer = dwarf("Urist Seer", 0, 0)
	band.spring(seer)
	for(var/mob/living/M as anything in goblins)
		TEST_ASSERT_EQUAL(M.skulking, 0, "spotting one brings out all")
		TEST_ASSERT(istype(M.ai_controller, /datum/ai_controller/goblin), "and all fight")
	TEST_ASSERT(fort.siege, "it is a raid from then on")
	fort.siege = null
	for(var/mob/M as anything in goblins)
		qdel(M)
	qdel(seer)

/datum/unit_test/fortress_hidden_threats/proc/test_snatcher()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/sleeper = dwarf("Urist Snatched", 1, 1, TRUE)
	var/mob/living/carbon/human/species/goblin/M = send_snatcher(spot(4, 4))
	made += M
	var/datum/component/skulking/snatcher/hiding = M.GetComponent(/datum/component/skulking/snatcher)
	STOP_PROCESSING(SSprocessing, hiding)
	qdel(M.GetComponent(/datum/component/siege_march))
	var/obj/item/snatch_sack/sack = hiding.sack
	TEST_ASSERT(sack && sack.loc == M, "a snatcher holds a sack")
	TEST_ASSERT(snatcher_wants(M, sleeper), "it wants a dwarf nobody plays that is asleep")
	sleeper.fortress_owner = "somebody"
	TEST_ASSERT(!snatcher_wants(M, sleeper), "never one that is a player's")
	sleeper.fortress_owner = null
	M.forceMove(spot(1, 0))
	hiding.act()
	TEST_ASSERT_EQUAL(sleeper.loc, sack, "it puts the dwarf in the sack")
	TEST_ASSERT_EQUAL(sleeper.snatched, sack, "where the dwarf is held")
	TEST_ASSERT(hiding.leaving, "and it leaves")
	TEST_ASSERT_EQUAL(sack.icon_state, "sack_full", "the sack is full")
	M.dropItemToGround(sack, TRUE)
	stoplag(2)
	TEST_ASSERT(isturf(sleeper.loc) && !sleeper.snatched, "dropping the sack lets the dwarf out")
	TEST_ASSERT(!HAS_TRAIT(sleeper, TRAIT_KNOCKEDOUT) && !sleeper.IsSleeping(), "and awake")

	sleeper.fall_asleep(10 MINUTES)
	M.put_in_l_hand(sack)
	sack.put_in(sleeper)
	hiding.gone()
	TEST_ASSERT(QDELETED(sleeper) && QDELETED(M), "at the edge they are gone")
	TEST_ASSERT_EQUAL(length(fort.captives), 1, "the fortress remembers its captive")
	var/list/entry = fort.captives[1]
	TEST_ASSERT_EQUAL(entry["name"], "Urist Snatched", "by name")
	var/list/copy = json_decode(json_encode(entry))
	fort.captives = list(copy)
	if(hidden_arrival())
		var/mob/living/carbon/human/back = fort.captive_returns(copy)
		made += back
		TEST_ASSERT(back && back.real_name == "Urist Snatched", "a captive comes home")
		TEST_ASSERT(!length(fort.captives), "and is held no more")
		qdel(back)

/datum/unit_test/fortress_hidden_threats/proc/test_werebeast()
	var/datum/fortress_state/fort = GLOB.fortress
	fort.caravan_minutes = 5
	TEST_ASSERT(!fort.full_moon(), "the moon is not full early in a season")
	var/mob/living/carbon/human/H = dwarf("Urist Bitten", 2, 2)
	var/mob/living/carbon/human/other = dwarf("Urist Whole", 4, 0)
	TEST_ASSERT(H.curse_of_the_beast(/datum/material/silver), "a bite curses")
	TEST_ASSERT(!H.curse_of_the_beast(/datum/material/iron), "only once")
	TEST_ASSERT(length(hidden_threat_marks(H)), "and the bite shows")
	fort.moon_is_full = FALSE
	fort.next_werebeast = INFINITY
	fort.check_werebeasts(TRUE)
	TEST_ASSERT(!H.beast_form, "nobody turns before the moon is full")
	H.take_overall_damage(30)
	fort.caravan_minutes = 15
	TEST_ASSERT(fort.full_moon(), "later it is full")
	fort.check_werebeasts(TRUE)
	var/mob/living/simple_animal/hostile/werebeast/B = H.beast_form
	TEST_ASSERT(istype(B) && H.loc == B, "the cursed dwarf turns")
	TEST_ASSERT(!other.beast_form, "and no other")
	TEST_ASSERT_EQUAL(H.getBruteLoss(), 0, "turning heals")
	fort.check_werebeasts(TRUE)
	TEST_ASSERT_EQUAL(H.beast_form, B, "it turns once")

	// Metals.
	var/obj/item/dagger/knife = allocate(/obj/item/dagger, spot(0, 0))
	knife.materials = list(PART_HANDLE = /datum/material/wood/towercap/treated, PART_HEAD = /datum/material/iron)
	knife.force = 20
	knife.melee_skill = null
	B.attacked_by(knife, other)
	var/iron = B.maxHealth - B.health
	B.health = B.maxHealth
	B.bruteloss = 0
	B.updatehealth()
	knife.materials[PART_HEAD] = /datum/material/silver
	B.attacked_by(knife, other)
	TEST_ASSERT(iron > 0 && B.maxHealth - B.health >= iron * 4, "its own metal harms it far more than others: [iron] and [B.maxHealth - B.health]")
	TEST_ASSERT_EQUAL(knife.force, 20, "the weapon is as before")

	fort.check_werebeasts(FALSE)
	TEST_ASSERT(QDELETED(B) && !H.beast_form && isturf(H.loc), "when the moon wanes, or everybody has left, it is a dwarf again")
	TEST_ASSERT(!H.notransform && !(H.status_flags & GODMODE), "with nothing left of it")
	TEST_ASSERT(H.werebeast, "but the curse")

	// Killed as a beast.
	B = H.turn_into_beast()
	B.death()
	TEST_ASSERT_EQUAL(H.stat, DEAD, "whoever kills the beast kills the dwarf")
	TEST_ASSERT(isturf(H.loc), "whose body lies there")
	qdel(H)

	// The stranger.
	if(hidden_arrival())
		TEST_ASSERT(isturf(werebeast_arrival()), "it finds a place to come from")
	B = fort.send_werebeast(spot(3, 3))
	made += B
	var/mob/living/carbon/human/stranger = B.person
	made += stranger
	TEST_ASSERT(stranger && stranger.loc == B, "a stranger comes as a beast")
	B.turn_back()
	TEST_ASSERT(isturf(stranger.loc) && stranger.GetComponent(/datum/component/runaway), "and runs when it is one again")
	qdel(stranger)
	qdel(other)

/datum/unit_test/fortress_hidden_threats/proc/test_vampire()
	var/datum/fortress_state/fort = GLOB.fortress
	fort.caravan_minutes = 100
	var/mob/living/carbon/human/V = dwarf("Urist Pale", 0, 0)
	var/mob/living/carbon/human/victim = dwarf("Urist Victim", 1, 0, TRUE)
	V.make_vampire(100)
	TEST_ASSERT(fort.has_vampire(), "there is a vampire")
	TEST_ASSERT(!V.needs_sleep() && HAS_TRAIT(V, TRAIT_NOHUNGER), "it neither sleeps nor eats")
	TEST_ASSERT(vampire_wants(V, victim), "it wants somebody asleep and alone")
	var/mob/living/carbon/human/witness = dwarf("Urist Witness", 3, 0)
	TEST_ASSERT(!vampire_wants(V, witness), "not somebody awake")
	TEST_ASSERT(!vampire_wants(V, victim), "nor with somebody looking on")
	witness.SetSleeping(10 MINUTES)
	var/blood = victim.blood_volume
	TEST_ASSERT(V.drink_blood(victim), "it drinks")
	TEST_ASSERT(victim.blood_volume < blood && victim.stat != DEAD, "and leaves its victim weak")
	TEST_ASSERT(V.vampire_next > fort.caravan_minutes, "it is not thirsty for a while")
	TEST_ASSERT(length(hidden_threat_marks(victim)), "the marks show")
	TEST_ASSERT(!length(fort.justice_cases), "nobody knows")
	TEST_ASSERT(!vampire_wants(V, victim), "it leaves the weak alone")

	// Caught.
	witness.SetSleeping(0)
	victim.blood_volume = BLOOD_VOLUME_NORMAL
	V.drink_blood(victim)
	TEST_ASSERT_EQUAL(length(fort.justice_cases), 1, "seen at it, there is a case")
	var/datum/justice_case/C = fort.justice_cases[fort.justice_cases[1]]
	TEST_ASSERT(C.crime == "assault" && C.suspects[fortress_member_key(V)], "against the vampire")

	// A death nobody saw, and a confession.
	fort.justice_cases = list()
	witness.SetSleeping(10 MINUTES)
	victim.blood_volume = 300
	V.drink_blood(victim)
	TEST_ASSERT_EQUAL(victim.stat, DEAD, "drained twice, a dwarf dies")
	TEST_ASSERT_EQUAL(length(fort.justice_cases), 1, "which is one murder: [length(fort.justice_cases)]")
	C = fort.justice_cases[fort.justice_cases[1]]
	TEST_ASSERT(C.crime == "murder" && !length(C.suspects), "without a suspect")
	var/text = fort.vampire_confession(V, null)
	TEST_ASSERT(findtext(text, "vampire") && C.suspects[fortress_member_key(V)], "until the vampire talks")

	// The bite is felt on waking.
	var/mob/living/carbon/human/bitten = dwarf("Urist Sore", 2, 3)
	bitten.fang_marks_until = world.time + 1 MINUTES
	bitten.on_natural_wake()
	TEST_ASSERT(bitten.fang_marks_felt, "whoever was bitten notices on waking")
	made += V
	qdel(witness)
	qdel(bitten)

/datum/unit_test/fortress_hidden_threats/proc/test_saving()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/H = dwarf("Urist Saved", 1, 3)
	H.make_vampire(77)
	H.werebeast = /datum/material/copper
	H.werebeast_since = 12
	var/list/record = json_decode(json_encode(SSworld_save.save_dwarf(H)))
	var/mob/living/carbon/human/copy = SSworld_save.load_dwarf(record)
	made += copy
	TEST_ASSERT(copy.vampire && copy.vampire_next == 77, "a vampire is one after loading")
	TEST_ASSERT(copy.werebeast == /datum/material/copper && copy.werebeast_since == 12, "so is the cursed")
	fort.kobold_thefts = 3
	fort.next_werebeast = 200
	fort.captives = list(list("name" = "Urist Away", "since" = 5, "record" = record))
	var/list/saved = list()
	fort.hidden_threats_save_record(saved)
	fort.kobold_thefts = 0
	fort.next_werebeast = 0
	fort.captives = list()
	fort.hidden_threats_load_record(json_decode(json_encode(saved)))
	TEST_ASSERT(fort.kobold_thefts == 3 && fort.next_werebeast == 200, "counts are saved")
	TEST_ASSERT(length(fort.captives) == 1 && fort.captives[1]["name"] == "Urist Away", "and captives")
	fort.hidden_threats_load_record(list("hidden_threats" = "broken"))
