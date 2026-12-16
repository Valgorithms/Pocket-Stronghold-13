/// Squads: the commander raises a squad, adds members, names a captain and sets a
/// uniform; the captain orders it; uniformed armed soldiers count double for tribute.
/datum/unit_test/fortress_squads/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("squads", "next_squad_id", "title"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)
	fort.squads = list()
	fort.title = FORTRESS_TITLE_OUTPOST

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/commander = allocate(/mob/living/carbon/human, base)
	commander.set_species(/datum/species/dwarf)
	var/mob/living/carbon/human/soldier = allocate(/mob/living/carbon/human, locate(base.x + 3, base.y, base.z))
	soldier.set_species(/datum/species/dwarf)
	var/mob/living/carbon/human/other = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	other.set_species(/datum/species/dwarf)
	fort.set_position(FORTRESS_POSITION_COMMANDER, commander, TRUE)
	TEST_ASSERT(fort.is_commander(commander), "The militia commander commands")
	TEST_ASSERT(!fort.is_commander(soldier), "Others do not command")

	TEST_ASSERT(isnull(fort.create_squad(soldier, "Nope")), "Only the commander raises squads")
	var/datum/squad/squad = fort.create_squad(commander, "Axe Guard")
	TEST_ASSERT(squad && squad.name == "Axe Guard", "The commander raises a named squad")
	TEST_ASSERT(isnull(fort.create_squad(commander, "Second")), "An outpost keeps one squad")

	TEST_ASSERT(fort.add_squad_member(commander, squad, soldier), "The commander adds a member")
	TEST_ASSERT(fort.squad_of(soldier) == squad, "The member belongs to the squad")
	TEST_ASSERT(!fort.add_squad_member(commander, squad, soldier), "A dwarf is in one squad at a time")
	TEST_ASSERT(!fort.order_squad(other, squad, "station"), "Outsiders cannot order the squad")
	TEST_ASSERT(fort.set_squad_captain(commander, squad, fortress_member_key(soldier)), "A member can be made captain")
	TEST_ASSERT(fort.can_order_squad(soldier, squad), "The captain orders the squad")

	TEST_ASSERT(fort.order_squad(commander, squad, "call to arms"), "The commander calls the squad to arms")
	TEST_ASSERT_EQUAL(squad.order_turf(), get_turf(commander), "The order points where the commander stands")
	TEST_ASSERT(soldier.alerts["squad_order"], "Members get an arrow to the order")
	TEST_ASSERT_EQUAL(squad_direction_text(soldier, squad.order_turf()), "3 tiles west", "The window says how far the order is")
	fort.order_squad(soldier, squad, "none")
	TEST_ASSERT(!soldier.alerts["squad_order"], "Standing down clears the arrow")

	var/obj/item/clothing/shoes/boots = allocate(/obj/item/clothing/shoes/boots)
	commander.equip_to_slot_or_del(boots, ITEM_SLOT_FEET)
	fort.set_squad_uniform(commander, squad)
	TEST_ASSERT(length(squad.uniform) >= 1, "The uniform copies what the commander wears")
	TEST_ASSERT(length(fort.missing_uniform(soldier, squad)) >= 1, "An unequipped soldier lacks the uniform")
	var/obj/item/sword/blade = allocate(/obj/item/sword)
	soldier.put_in_hands(blade)
	var/armed_only = fort.fortress_strength()
	for(var/path in squad.uniform)
		var/obj/item/piece = allocate(path)
		soldier.equip_to_appropriate_slot(piece)
	if(!length(fort.missing_uniform(soldier, squad)))
		TEST_ASSERT(fort.is_ready_soldier(soldier), "A uniformed armed member is a ready soldier")
		TEST_ASSERT(fort.fortress_strength() > armed_only, "A ready soldier counts more toward strength")

	var/list/record = fort.squads_save_record(list())
	fort.squads = list()
	fort.squads_load_record(json_decode(json_encode(record)))
	var/datum/squad/loaded = fort.squads[squad.id]
	TEST_ASSERT(loaded && loaded.name == "Axe Guard", "Squads should survive a save")
	TEST_ASSERT(fortress_member_key(soldier) in loaded.members, "Members should survive a save")
	TEST_ASSERT_EQUAL(length(loaded.uniform), length(squad.uniform), "Uniforms should survive a save")

	TEST_ASSERT(fort.disband_squad(commander, loaded), "The commander disbands a squad")
	TEST_ASSERT(isnull(fort.squad_of(soldier)), "Disbanding frees the members")

	fort.set_position(FORTRESS_POSITION_COMMANDER, null)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)
