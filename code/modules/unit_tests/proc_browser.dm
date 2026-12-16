/// The admin proc browser: a target's procs come from its type chain, nearest type
/// first, with arguments and descriptions from the index; global procs and an admin's
/// verbs are listed too, and the index tools/build writes loads when it is there.
/datum/unit_test/proc_browser

/datum/unit_test/proc_browser/Run()
	var/list/chain = proc_browser_type_chain(/datum/fortress_store)
	TEST_ASSERT_EQUAL(chain[1], /datum/fortress_store, "the chain starts at the type itself")
	TEST_ASSERT_EQUAL(chain[length(chain)], /datum, "the chain ends at /datum")
	TEST_ASSERT_EQUAL(proc_browser_proc_name(/datum/fortress_store/proc/lead_refusal), "lead_refusal", "a proc path gives its name")

	var/list/real_index = GLOB.proc_browser_index
	GLOB.proc_browser_index = list(
		"/datum:Destroy" = list("force", "Base clean-up."),
		"/datum/fortress_store:lead_refusal" = list("key", "Why not."),
		":fortress_clean_name" = list("text", "A fortress name."))

	var/datum/fortress_store/store = new
	var/list/rows = proc_browser_target_rows(store)
	var/list/by_name = list()
	for(var/list/row in rows)
		by_name[row["n"]] = row
	var/list/own = by_name["lead_refusal"]
	TEST_ASSERT(own, "the target's own procs are listed")
	TEST_ASSERT_EQUAL(own["t"], "/datum/fortress_store", "a proc is grouped under the type that declares it")
	TEST_ASSERT_EQUAL(own["a"], "key", "the index gives the arguments")
	TEST_ASSERT(findtext(own["h"], "proc_browser_call=[REF(store)]"), "the row calls the proc on this target")
	var/list/inherited = by_name["Destroy"]
	TEST_ASSERT_EQUAL(inherited?["x"], "Base clean-up.", "inherited procs are listed with their description")
	TEST_ASSERT(by_name["at_lead_limit"] && isnull(by_name["at_lead_limit"]["a"]), "a proc missing from the index is still listed")

	var/found_global = FALSE
	for(var/list/row in proc_browser_global_rows())
		if(row["n"] == "fortress_clean_name")
			found_global = row["a"] == "text"
			break
	TEST_ASSERT(found_global, "global procs are listed with their arguments")

	GLOB.proc_browser_index = null
	if(fexists("strings/proc_index.json"))
		var/list/entry = proc_browser_index()["/datum/fortress_store:lead_refusal"]
		TEST_ASSERT_EQUAL(entry?[1], "key", "the built index has documented procs")
	GLOB.proc_browser_index = real_index
