/datum/unit_test/timer_sanity/Run()
	if(SStimer.bucket_count < 0)
		Fail("SStimer is going into negative bucket count from something")

/// A looping timer whose own callback deletes what it is for ends with it.
/datum/unit_test/timer_loop_ends

/datum/timer_loop_ends
	var/called = 0

/datum/timer_loop_ends/proc/last_call()
	called++
	qdel(src)

/datum/unit_test/timer_loop_ends/Run()
	var/datum/timer_loop_ends/looped = new
	var/id = addtimer(CALLBACK(looped, TYPE_PROC_REF(/datum/timer_loop_ends, last_call)), 1, TIMER_LOOP | TIMER_STOPPABLE)
	var/until = world.time + 2 SECONDS
	UNTIL(looped.called || world.time > until)
	sleep(3)
	TEST_ASSERT_EQUAL(looped.called, 1, "The timer called something deleted")
	TEST_ASSERT(!SStimer.timer_id_dict[id], "The timer is still there")
