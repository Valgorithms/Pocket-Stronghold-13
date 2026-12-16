/// One player leads at most fortresses_per_owner fortresses: founding another,
/// being handed the lead and inheriting it from an away leader are all refused at
/// the limit, and a fallen fortress nobody has reclaimed doesn't count.
/datum/unit_test/fortress_lead_limit
	var/root = "data/test_lead_limit/"
	var/old_limit

/datum/unit_test/fortress_lead_limit/Run()
	fdel(root)
	old_limit = CONFIG_GET(number/fortresses_per_owner)
	CONFIG_SET(number/fortresses_per_owner, 1)
	var/datum/fortress_store/store = new
	store.root = root
	store.load()

	var/datum/fortress_record/first = store.create("First Hold", "ownerkey", list(), list("seed" = 1201), TRUE)
	TEST_ASSERT(istype(first), "a player founds their first fortress")
	TEST_ASSERT(store.at_lead_limit("ownerkey"), "one fortress is the limit")
	TEST_ASSERT(istext(store.create("Second Hold", "ownerkey", list(), list("seed" = 1202), TRUE)), "a second fortress is refused")
	TEST_ASSERT_EQUAL(length(store.owned_by("ownerkey")), 1, "the refused fortress is not made")
	TEST_ASSERT(isnull(store.lead_refusal("otherkey")), "another player may still found one")

	var/datum/fortress_record/other = store.create("Other Hold", "otherkey", list("ownerkey"), list("seed" = 1203), TRUE)
	TEST_ASSERT(istype(other), "a player at the limit may still be a member elsewhere")
	TEST_ASSERT(!store.hand_over(other, "ownerkey"), "the lead is not handed to a player at the limit")
	TEST_ASSERT_EQUAL(other.owner, "otherkey", "the leader keeps it")

	other.activity["otherkey"] = list("last" = fortress_today() - 20, "visits" = 9)
	other.note_seen("ownerkey", TRUE)
	store.check_leaders()
	TEST_ASSERT_EQUAL(other.owner, "otherkey", "an away leader's fortress does not pass to a player at the limit")

	text2file(json_encode(list("fallen" = TRUE, "reclaims" = 0)), "[root][first.id]/save/fortress.json")
	TEST_ASSERT(!store.at_lead_limit("ownerkey"), "a fallen fortress doesn't count")
	var/datum/fortress_record/again = store.create("Second Hold", "ownerkey", list(), list("seed" = 1202), TRUE)
	TEST_ASSERT(istype(again), "after a fall the player may found again")

	CONFIG_SET(number/fortresses_per_owner, 2)
	TEST_ASSERT(isnull(store.lead_refusal("otherkey")), "the limit comes from the config")

/datum/unit_test/fortress_lead_limit/Destroy()
	if(!isnull(old_limit))
		CONFIG_SET(number/fortresses_per_owner, old_limit)
	fdel(root)
	return ..()
