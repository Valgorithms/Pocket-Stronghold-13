/// The roster after embark: invites, bans that hold even on public fortresses,
/// handing over the lead, "only while the leader is online", the lead passing on
/// after the leader is away, and all of it surviving a reload and reaching the slot.
/datum/unit_test/fortress_roster
	var/root = "data/test_roster/"

/datum/unit_test/fortress_roster/Run()
	fdel(root)
	var/datum/fortress_store/store = new
	store.root = root
	store.load()
	var/datum/fortress_record/record = store.create("Rosterhold", "ownerkey", list("friendkey"), list("seed" = 4321), TRUE)
	TEST_ASSERT(istype(record), "a fortress is founded")
	TEST_ASSERT(record.last_seen("ownerkey"), "the founder is seen")

	TEST_ASSERT(isnull(store.invite(record, "Guest Key", "ownerkey")), "the leader invites a player")
	TEST_ASSERT("guestkey" in record.whitelist, "an invite puts the ckey on the list")
	TEST_ASSERT(store.invite(record, "guestkey", "ownerkey"), "inviting twice is refused")

	TEST_ASSERT(store.ban(record, "ownerkey"), "the leader can't be banned")
	TEST_ASSERT(isnull(store.ban(record, "guestkey")), "a player is banned")
	TEST_ASSERT(!record.admits("guestkey"), "a banned player can't join a public fortress")
	TEST_ASSERT(!("guestkey" in record.whitelist), "a ban takes the player off the list")
	TEST_ASSERT(store.request_access(record, "guestkey"), "a banned player can't ask to join")
	TEST_ASSERT(store.invite(record, "guestkey", "ownerkey"), "a banned player can't be invited")
	var/list/config = record.slot_config()
	TEST_ASSERT("guestkey" in config["banned"], "the slot is told about the ban")
	var/datum/embark_site/site = new
	TEST_ASSERT(isnull(site.load(json_decode(json_encode(config)))), "the slot reads a roster with bans")
	TEST_ASSERT("guestkey" in site.banned, "the slot keeps the ban")

	TEST_ASSERT(!store.hand_over(record, "strangerkey"), "the lead only goes to a member")
	TEST_ASSERT(store.hand_over(record, "friendkey"), "the leader hands over the lead")
	TEST_ASSERT(record.owner == "friendkey" && record.is_member("ownerkey"), "the old leader stays a member")
	store.hand_over(record, "ownerkey")

	store.set_leader_only(record, TRUE)
	TEST_ASSERT(record.wake_refusal("friendkey"), "with the leader offline, a member can't wake it")
	TEST_ASSERT(isnull(record.wake_refusal("ownerkey")), "the leader can always wake it")

	var/datum/fortress_store/again = new
	again.root = root
	again.load()
	var/datum/fortress_record/reloaded = again.get(record.id)
	TEST_ASSERT(reloaded?.is_banned("guestkey"), "bans survive a reload")
	TEST_ASSERT(reloaded.leader_only, "the online-only rule survives a reload")
	TEST_ASSERT(reloaded.last_seen("ownerkey"), "activity survives a reload")

	reloaded.activity["ownerkey"] = list("last" = fortress_today() - 20, "visits" = 9)
	reloaded.note_seen("friendkey", TRUE)
	TEST_ASSERT_EQUAL(again.check_leaders(), 1, "a leader away too long loses the lead")
	TEST_ASSERT_EQUAL(reloaded.owner, "friendkey", "the lead goes to the member seen recently")
	TEST_ASSERT_EQUAL(again.check_leaders(), 0, "the new leader keeps it")

/datum/unit_test/fortress_roster/Destroy()
	fdel(root)
	return ..()
