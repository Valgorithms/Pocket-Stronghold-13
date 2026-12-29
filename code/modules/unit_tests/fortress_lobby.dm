/// The Fortress Mode lobby's store: records survive a reload, private fortresses
/// need the host's allow-private, join requests and removals change the list,
/// the queue is first come first served, and the host's slot reports and the
/// slot's roster link are checked.
/datum/unit_test/fortress_lobby
	var/root = "data/test_fortresses/"

/datum/unit_test/fortress_lobby/Run()
	fdel(root)
	var/datum/fortress_store/store = new
	store.root = root
	store.load()
	TEST_ASSERT_EQUAL(store.max_running, 1, "one running fortress by default")
	TEST_ASSERT(!store.allow_private, "private fortresses are off by default")

	var/list/site = list("seed" = 88213, "relief" = 35, "trees" = 70, "river" = "river", "lakes" = TRUE)
	var/datum/fortress_record/first = store.create("Riverhold", "ownerkey", list("friendkey"), site, FALSE)
	TEST_ASSERT(istype(first), "a fortress is founded")
	TEST_ASSERT(first.open_to_all, "a fortress is public while the host does not allow private ones")
	TEST_ASSERT(first.is_member("friendkey") && first.is_member("ownerkey"), "the party are members")
	TEST_ASSERT(first.admits("strangerkey"), "anyone may join a public fortress")

	store.set_allow_private(TRUE)
	store.set_public(first, FALSE)
	TEST_ASSERT(!first.admits("strangerkey"), "a private fortress turns strangers away")
	TEST_ASSERT(isnull(store.request_access(first, "strangerkey")), "a stranger may ask to join")
	TEST_ASSERT(!isnull(store.request_access(first, "strangerkey")), "asking twice is refused")
	TEST_ASSERT(store.answer_request(first, "strangerkey", TRUE), "the owner approves")
	TEST_ASSERT(first.admits("strangerkey") && !("strangerkey" in first.requests), "approval puts them on the whitelist")
	TEST_ASSERT(!store.remove_player(first, "ownerkey"), "the owner can't be removed")
	TEST_ASSERT(store.remove_player(first, "strangerkey"), "a player can be removed")
	TEST_ASSERT(!first.admits("strangerkey"), "a removed player is turned away again")
	store.set_allow_private(FALSE)
	TEST_ASSERT(first.admits("strangerkey"), "turning private off opens every fortress")
	TEST_ASSERT(!first.open_to_all, "but the owner's choice stays on disk")
	store.set_allow_private(TRUE)

	var/datum/fortress_record/second = store.create("Second Hold", "otherkey", list(), list("seed" = 70531, "relief" = 95, "river" = "none"), TRUE)
	var/list/queue = store.queue()
	TEST_ASSERT_EQUAL(queue[1], first, "the queue is first come first served")
	TEST_ASSERT_EQUAL(store.queue_place(second), 2, "the later fortress waits second")
	first.store = store
	second.store = store
	TEST_ASSERT_EQUAL(first.state_text(), "about to start", "with room on the server nobody is told to wait for it")
	TEST_ASSERT_EQUAL(second.state_text(), "waiting for room on the server (2 in line)", "past the limit they are")

	TEST_ASSERT_EQUAL(store.slot_report(first.id, FORTRESS_STATE_RUNNING, null), "bad_port", "running needs a port")
	TEST_ASSERT_EQUAL(store.slot_report("zzzzzzzz", FORTRESS_STATE_RUNNING, 4100), "unknown_fortress", "an unknown fortress is refused")
	TEST_ASSERT(isnull(store.slot_report(first.id, FORTRESS_STATE_RUNNING, 4100)), "the host reports a running slot")
	TEST_ASSERT_EQUAL(store.running_count(), 1, "one fortress runs")
	TEST_ASSERT_EQUAL(store.queue()[1], second, "a running fortress leaves the queue")
	TEST_ASSERT_EQUAL(second.state_text(), "waiting for room on the server (1 in line)", "a running fortress takes the room")
	TEST_ASSERT(isnull(store.slot_report(first.id, FORTRESS_STATE_PARKED, null)), "the host parks it")
	TEST_ASSERT(!first.slot, "a parked fortress has no slot")
	TEST_ASSERT(store.wake(first), "a parked fortress is queued again")
	TEST_ASSERT_EQUAL(store.queue()[2], first, "waking puts it at the back of the line")

	var/datum/embark_site/check = new
	TEST_ASSERT(isnull(check.load(first.slot_config())), "the slot's config is a valid embark site")
	TEST_ASSERT_EQUAL(check.fortress_id, first.id, "the slot knows its fortress")
	TEST_ASSERT(check.owner in check.roster, "the owner is on the roster")

	var/datum/fortress_store/reloaded = new
	reloaded.root = root
	reloaded.load()
	TEST_ASSERT_EQUAL(length(reloaded.records), 2, "both fortresses load again")
	var/datum/fortress_record/again = reloaded.get(first.id)
	TEST_ASSERT_EQUAL(again.name, "Riverhold", "the name is kept")
	TEST_ASSERT(!again.open_to_all, "privacy is kept")
	TEST_ASSERT(reloaded.allow_private, "the host's allow-private is kept")
	TEST_ASSERT_EQUAL(again.state, FORTRESS_STATE_QUEUED, "the state is kept")

	TEST_ASSERT(isnull(fortress_clean_name("<b>bad</b>")), "markup is not a fortress name")
	TEST_ASSERT_EQUAL(fortress_clean_name(" Iron Hall "), "Iron Hall", "a plain name is kept")
	TEST_ASSERT_EQUAL(fortress_apply_link(list("token" = "x", "id" = first.id, "roster" = "\[\]", "public" = "1"), "203.0.113.5:1"), "unauthorized_or_disabled", "the roster link is refused from elsewhere")
	TEST_ASSERT(fortress_admitted("anykey"), "round mode lets everyone in")

/datum/unit_test/fortress_lobby/Destroy()
	fdel(root)
	return ..()
