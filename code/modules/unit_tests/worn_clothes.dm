/// Each people wears clothes drawn for its own build, and women the same ones as men.
/datum/unit_test/worn_clothes

/datum/unit_test/worn_clothes/Run()
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	var/obj/item/clothing/under/tunic/tunic = allocate(/obj/item/clothing/under/tunic)
	H.equip_to_slot_or_del(tunic, ITEM_SLOT_ICLOTHING)
	for(var/people in list(/datum/species/dwarf, /datum/species/human, /datum/species/elf, /datum/species/goblin))
		H.set_species(people)
		if(H.w_uniform != tunic)
			H.equip_to_slot_or_del(tunic, ITEM_SLOT_ICLOTHING)
		for(var/build in list(MALE, FEMALE))
			H.body_type = build
			H.update_inv_w_uniform()
			var/mutable_appearance/worn = H.overlays_standing[UNIFORM_LAYER]
			var/expected = tunic.worn_icon_state + (people == /datum/species/dwarf ? "" : "_[H.dna.species.id]")
			TEST_ASSERT_EQUAL(worn?.icon_state, expected, "a [build] [H.dna.species.id] in a tunic")
			TEST_ASSERT(icon_exists(tunic.worn_icon, expected), "[expected] is drawn")
