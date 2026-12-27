/// Wave 3 unit tests: cross-storey AI pathing (stairs & ladders), AI hospital rescue
/// & tending, squad ranged combat, burrows & civilian alerts, live visitor intrigue,
/// AI stress breakdowns (melancholy/tantrum/berserk), and TGUI ui_act() auth/safety.

/datum/unit_test/fortress_cross_storey_ai
	var/list/made = list()

/datum/unit_test/fortress_cross_storey_ai/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	var/turf/D = get_step(C, EAST)
	TEST_ASSERT(A && B && C && D, "test floor too small")

	// Dug floor A-B-C on storey -1; stairs on B climbing east to storey 0 (C).
	allocate(/obj/structure/storey/dug, A, -1)
	allocate(/obj/structure/storey/dug, B, -1)
	allocate(/obj/structure/storey/dug, C, -1)
	var/obj/structure/storey/stairs/stairs = allocate(/obj/structure/storey/stairs, B, 0, -1)
	stairs.setDir(EAST)

	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Climber", "profession" = "Miner"), A)
	made += dwarf
	dwarf.set_storey(-1)
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "dwarf is run by AI")

	// Path up the stairs from A (-1) to C (0).
	var/list/up_path = dwarf_ai_path(dwarf, C, 0, 0)
	TEST_ASSERT(islist(up_path) && length(up_path) == 2, "cross-storey stairs path up has 2 steps")
	// Step along it and verify actual storey transition.
	for(var/step_entry in up_path)
		if(islist(step_entry))
			dwarf.set_storey(step_entry[2])
		else
			var/turf/next_turf = step_entry
			dwarf.Move(next_turf, get_dir(dwarf, next_turf))
	TEST_ASSERT_EQUAL(get_turf(dwarf), C, "dwarf arrived at top landing turf")
	TEST_ASSERT_EQUAL(storey_of(dwarf), 0, "dwarf transitioned to storey 0 via stairs")

	// Path back down the stairs from C (0) to A (-1).
	var/list/down_path = dwarf_ai_path(dwarf, A, 0, -1)
	TEST_ASSERT(islist(down_path) && length(down_path) == 2, "cross-storey stairs path down has 2 steps")
	for(var/step_entry in down_path)
		var/turf/next_turf = step_entry
		dwarf.Move(next_turf, get_dir(dwarf, next_turf))
	TEST_ASSERT_EQUAL(get_turf(dwarf), A, "dwarf returned to bottom turf")
	TEST_ASSERT_EQUAL(storey_of(dwarf), -1, "dwarf transitioned back to storey -1 via stairs")

	// Ladder on D joining storey -1 and storey 0.
	allocate(/obj/structure/storey/dug, D, -1)
	allocate(/obj/structure/storey/ladder, D, 0, -1)
	dwarf.forceMove(D)
	dwarf.set_storey(-1)
	var/list/ladder_up = dwarf_ai_path(dwarf, D, 0, 0)
	TEST_ASSERT(islist(ladder_up) && length(ladder_up) == 1 && islist(ladder_up[1]), "ladder path up emits ladder step")
	controller.movement_path = ladder_up.Copy()
	dwarf.set_storey(ladder_up[1][2])
	TEST_ASSERT_EQUAL(storey_of(dwarf), 0, "dwarf climbed ladder to storey 0")
	var/list/ladder_down = dwarf_ai_path(dwarf, D, 0, -1)
	TEST_ASSERT(islist(ladder_down) && length(ladder_down) == 1 && islist(ladder_down[1]), "ladder path down emits ladder step")

	// Ensure no stale target storey leaks.
	controller.CancelActions()
	TEST_ASSERT(isnull(controller.blackboard["dwarf_target_storey"]), "dwarf_target_storey cleared on cancel")

/datum/unit_test/fortress_cross_storey_ai/Destroy()
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()

/datum/unit_test/fortress_ai_hospital_and_ranged
	var/list/made = list()

/datum/unit_test/fortress_ai_hospital_and_ranged/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/doctor = embark_make_dwarf(list("name" = "Urist Medic", "profession" = "Miner"), base)
	var/mob/living/carbon/human/patient = embark_make_dwarf(list("name" = "Urist Down", "profession" = "Miner"), get_step(base, EAST))
	made += doctor
	made += patient
	dwarf_ai_take(doctor)
	var/datum/ai_controller/dwarf/doc_ctrl = doctor.ai_controller
	doctor.set_nutrition(NUTRITION_LEVEL_FULL)
	doctor.hydration = HYDRATION_LEVEL_NORMAL
	doctor.drop_all_held_items()

	var/obj/item/stack/bandage/bandages = allocate(/obj/item/stack/bandage, doctor)
	bandages.amount = 2
	doctor.put_in_hands(bandages)

	var/obj/structure/bed/hospital/bed = allocate(/obj/structure/bed/hospital, locate(base.x + 2, base.y, base.z))
	var/obj/item/bodypart/arm = patient.get_bodypart(BODY_ZONE_L_ARM)
	arm.receive_damage(40)
	arm.generic_bleedstacks = 4
	patient.set_stat(UNCONSCIOUS)

	TEST_ASSERT_EQUAL(dwarf_ai_find_downed_patient(doctor, doc_ctrl), patient, "doctor locates downed patient")
	TEST_ASSERT(dwarf_ai_rescue_or_tend(doctor, doc_ctrl), "doctor queues rescue")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/rescue_pick) in doc_ctrl.current_behaviors, "rescue_pick queued")

	var/datum/ai_behavior/dwarf_need/rescue_pick/pick_bh = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/rescue_pick)
	TEST_ASSERT(pick_bh.use(doctor, doc_ctrl, patient), "doctor picks up downed patient")
	var/datum/ai_behavior/dwarf_need/rescue_drop/drop_bh = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/rescue_drop)
	TEST_ASSERT(drop_bh.use(doctor, doc_ctrl, bed), "doctor places patient in hospital bed and tends")
	TEST_ASSERT_EQUAL(bed.patient(), patient, "patient is now buckled in hospital bed")
	TEST_ASSERT(world.time < bed.tended_until, "patient is tended after rescue")
	TEST_ASSERT_EQUAL(bandages.amount, 1, "one bandage consumed during tending")
	TEST_ASSERT(!arm.get_bleed_rate(), "bandaging stopped bleeding")
	doc_ctrl.CancelActions()

	// Squad ranged combat: bow + arrow engages hostile at distance 3, not at distance 1.
	var/mob/living/carbon/human/archer = embark_make_dwarf(list("name" = "Urist Archer", "profession" = "Miner"), base)
	fortress_wake_dwarf(archer)
	archer.set_stat(CONSCIOUS)
	made += archer
	GLOB.dwarf_list -= archer // or its own mind may take over while it draws, and run from the trolls
	archer.drop_all_held_items()
	var/obj/item/gun/bow/bow = allocate(/obj/item/gun/bow, archer)
	TEST_ASSERT(archer.put_in_active_hand(bow), "archer holds bow in active hand")
	var/obj/item/ammo_casing/caseless/bow_arrow/arrow = allocate(/obj/item/ammo_casing/caseless/bow_arrow, archer)
	TEST_ASSERT(archer.put_in_inactive_hand(arrow), "archer holds arrow in inactive hand")

	var/mob/living/simple_animal/hostile/troll/far_troll = allocate(/mob/living/simple_animal/hostile/troll, locate(base.x + 3, base.y, base.z))
	far_troll.toggle_ai(AI_OFF)
	var/mob/living/simple_animal/hostile/troll/near_troll = allocate(/mob/living/simple_animal/hostile/troll, locate(base.x + 1, base.y, base.z))
	near_troll.toggle_ai(AI_OFF)
	TEST_ASSERT_EQUAL(dwarf_ai_ranged_weapon(archer), bow, "bow detected as ranged weapon")
	TEST_ASSERT_EQUAL(far_troll.stat, CONSCIOUS, "far_troll is conscious")
	TEST_ASSERT(same_storey(archer, far_troll), "archer and far_troll share storey")
	TEST_ASSERT_EQUAL(get_dist(archer, far_troll), 3, "far_troll is at distance 3")
	TEST_ASSERT_EQUAL(dwarf_ai_ammo_for(archer, bow), arrow, "ammo found for bow")
	TEST_ASSERT(storey_line_clear(get_turf(archer), get_turf(far_troll), storey_of(archer), list()), "line of sight to far_troll is clear")
	TEST_ASSERT(dwarf_ai_can_fire_ranged(archer, far_troll, bow), "archer can fire at distance 3")
	TEST_ASSERT(!dwarf_ai_can_fire_ranged(archer, near_troll, bow), "archer does not fire point-blank")
	archer.next_move = 0
	TEST_ASSERT(dwarf_ai_fire_ranged(archer, far_troll, bow) && !bow.chambered, "archer begins to draw, which takes a while")
	TEST_ASSERT(dwarf_ai_fire_ranged(archer, far_troll, bow) && LAZYACCESS(archer.do_afters, bow) == 1, "and draws only once")
	for(var/i in 1 to 100)
		if(bow.chambered)
			break
		sleep(1)
	TEST_ASSERT_EQUAL(bow.chambered, arrow, "the arrow lies on the bow")
	archer.next_move = 0
	TEST_ASSERT(dwarf_ai_fire_ranged(archer, far_troll, bow), "archer fires arrow at hostile target")
	qdel(far_troll)
	qdel(near_troll)

/datum/unit_test/fortress_ai_hospital_and_ranged/Destroy()
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()

/datum/unit_test/fortress_burrows_and_alerts
	var/list/made = list()
	var/list/old_burrows
	var/old_alert_active
	var/old_alert_burrow
	var/list/old_squads
	var/list/old_positions

/datum/unit_test/fortress_burrows_and_alerts/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	old_burrows = fort.burrows
	old_alert_active = fort.civilian_alert_active
	old_alert_burrow = fort.active_alert_burrow
	old_squads = fort.squads
	old_positions = fort.positions
	fort.burrows = list()
	fort.civilian_alert_active = FALSE
	fort.active_alert_burrow = null
	fort.squads = list()
	fort.positions = list()

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/mayor = embark_make_dwarf(list("name" = "Urist Mayor", "profession" = "Miner"), base)
	var/mob/living/carbon/human/civ = embark_make_dwarf(list("name" = "Urist Civ", "profession" = "Miner"), locate(base.x + 6, base.y, base.z))
	var/mob/living/carbon/human/soldier = embark_make_dwarf(list("name" = "Urist Soldier", "profession" = "Miner"), locate(base.x + 6, base.y + 1, base.z))
	made += mayor
	made += civ
	made += soldier
	fort.set_position(FORTRESS_POSITION_MAYOR, mayor, TRUE)
	dwarf_ai_take(civ)
	dwarf_ai_take(soldier)

	// Unauthorized dwarf cannot create burrows or sound alerts.
	TEST_ASSERT(isnull(fort.create_burrow(civ, "Sneaky", base.x, base.y, base.x + 2, base.y + 2, base.z, 0)), "non-manager cannot create burrow")
	// Authorized mayor creates a burrow with HTML sanitized & invalid color rejected.
	var/datum/burrow/shelter = fort.create_burrow(mayor, "<b>Safe Hall</b>", base.x, base.y, base.x + 2, base.y + 2, base.z, 0, "<i>Refuge</i>", "javascript:bad", TRUE)
	TEST_ASSERT(shelter, "mayor creates burrow")
	TEST_ASSERT(!findtext(shelter.name, "<b>"), "burrow name HTML sanitized")
	TEST_ASSERT(!findtext(shelter.description, "<i>"), "burrow description HTML sanitized")
	TEST_ASSERT_EQUAL(shelter.color, "#5ea3e8", "invalid burrow color falls back to safe hex")

	// Put soldier into a squad.
	var/datum/squad/squad = fort.create_squad(mayor, "Gate Watch")
	TEST_ASSERT(squad, "squad created")
	fort.add_squad_member(mayor, squad, soldier)

	// Sound civilian alert: civilian is restricted to shelter; squad soldier is spared.
	TEST_ASSERT(!fort.set_civilian_alert(civ, TRUE, shelter.id), "non-manager cannot sound alert")
	TEST_ASSERT(fort.set_civilian_alert(mayor, TRUE, shelter.id), "mayor sounds civilian alert")
	TEST_ASSERT_EQUAL(fort.active_burrow_for(civ), shelter, "civilian AI is restricted to alert burrow")
	TEST_ASSERT(isnull(fort.active_burrow_for(soldier)), "squad soldier is spared from civilian alert")
	TEST_ASSERT(!fort.burrow_allows_tile(civ, locate(base.x + 6, base.y, base.z), 0), "civilian barred from tile outside burrow")
	TEST_ASSERT(fort.burrow_allows_tile(soldier, locate(base.x + 6, base.y, base.z), 0), "soldier free outside burrow")

	// Save/load JSON round-trip.
	var/list/record = list()
	fort.burrows_save_record(record)
	record["burrows"] = json_decode(json_encode(record["burrows"]))
	var/datum/fortress_state/loaded = new
	loaded.burrows_load_record(record)
	TEST_ASSERT_EQUAL(length(loaded.burrows), 1, "burrow survived save/load round-trip")
	TEST_ASSERT(loaded.civilian_alert_active, "civilian alert state survived round-trip")
	TEST_ASSERT_EQUAL(loaded.active_alert_burrow, shelter.id, "alert burrow id survived round-trip")
	qdel(loaded)

	// Delete clears alert cleanly.
	TEST_ASSERT(!fort.delete_burrow(civ, shelter.id), "non-manager cannot delete burrow")
	TEST_ASSERT(fort.delete_burrow(mayor, shelter.id), "mayor deletes burrow")
	TEST_ASSERT(!fort.civilian_alert_active && isnull(fort.active_alert_burrow), "deleting alert burrow lifts alert")

/datum/unit_test/fortress_burrows_and_alerts/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	fort.burrows = old_burrows
	fort.civilian_alert_active = old_alert_active
	fort.active_alert_burrow = old_alert_burrow
	fort.squads = old_squads
	fort.positions = old_positions
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()

/datum/unit_test/fortress_intrigue_stress_and_tgui
	var/list/made = list()
	var/list/old_positions
	var/list/old_details
	var/list/old_overrides
	var/list/old_burrows
	var/list/old_plots
	var/list/old_aliases
	var/list/old_cases

/datum/unit_test/fortress_intrigue_stress_and_tgui/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	old_positions = fort.positions
	old_details = fort.work_details
	old_overrides = fort.work_overrides
	old_burrows = fort.burrows
	old_plots = fort.justice_plots
	old_aliases = fort.justice_aliases
	old_cases = fort.justice_cases
	fort.positions = list()
	fort.work_details = list()
	fort.work_overrides = list()
	fort.burrows = list()
	fort.justice_plots = list()
	fort.justice_aliases = list()
	fort.justice_cases = list()

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/mayor = embark_make_dwarf(list("name" = "Urist Leader", "profession" = "Miner"), base)
	var/mob/living/carbon/human/guest = embark_make_dwarf(list("name" = "Urist Worker", "profession" = "Miner"), get_step(base, EAST))
	fortress_wake_dwarf(mayor)
	fortress_wake_dwarf(guest)
	mayor.set_stat(CONSCIOUS)
	guest.set_stat(CONSCIOUS)
	made += mayor
	made += guest
	fort.set_position(FORTRESS_POSITION_MAYOR, mayor, TRUE)

	// 1. Live visitor intrigue creates a plot with alias.
	var/mob/living/carbon/human/visitor = allocate(/mob/living/carbon/human, base)
	made += visitor
	visitor.set_species(/datum/species/dwarf)
	GLOB.dwarf_list -= visitor
	visitor.visitor_info = list("civ" = "Test Civ", "race" = "dwarf", "kind" = "bard", "leaves_at" = world.time + 10 MINUTES)
	var/datum/justice_plot/plot = fort.maybe_trigger_visitor_intrigue(visitor, null, TRUE)
	TEST_ASSERT(plot && length(fort.justice_plots) == 1, "visitor intrigue founded a plot")
	TEST_ASSERT(length(fort.justice_aliases) >= 1, "visitor received a pseudonym alias")

	// 2. AI stress breakdowns: melancholy, tantrum & berserk assault opens justice case.
	var/datum/fortress_state/sfort = new
	var/mob/living/carbon/human/stressed = allocate(/mob/living/carbon/human, base)
	made += stressed
	stressed.set_species(/datum/species/dwarf)
	var/mob/living/carbon/human/bystander = allocate(/mob/living/carbon/human, get_step(base, EAST))
	made += bystander
	bystander.set_species(/datum/species/dwarf)
	TEST_ASSERT(sfort.start_breakdown(stressed, STRESS_BREAKDOWN_TANTRUM), "AI dwarf enters tantrum")
	TEST_ASSERT_EQUAL(sfort.get_breakdown_kind(stressed), STRESS_BREAKDOWN_TANTRUM, "breakdown state recorded")
	TEST_ASSERT(sfort.breakdown_act(stressed), "tantrum strikes nearby dwarf")
	TEST_ASSERT_EQUAL(sfort.open_case_count(), 1, "tantrum assault opened a justice case")
	// Repeating breakdown_act does not spam duplicate cases.
	sfort.breakdown_act(stressed)
	TEST_ASSERT_EQUAL(sfort.open_case_count(), 1, "same tantrum does not spam duplicate cases")
	sfort.clear_breakdown(fortress_member_key(stressed))
	sfort.next_breakdown = list()
	TEST_ASSERT(sfort.start_breakdown(stressed, STRESS_BREAKDOWN_BERSERK), "AI dwarf enters berserk")
	TEST_ASSERT_EQUAL(sfort.get_breakdown_kind(stressed), STRESS_BREAKDOWN_BERSERK, "berserk state recorded")
	qdel(sfort)

	// 3. TGUI ui_act() auth and input sanitization tests.
	var/old_usr = usr
	var/datum/tgui/wd_guest_ui = new(guest, GLOB.work_details_panel, "_WorkDetails")
	wd_guest_ui.process_status()
	var/datum/tgui/ov_guest_ui = new(guest, GLOB.fortress_overview_panel, "_FortressOverview")
	ov_guest_ui.process_status()
	var/datum/tgui/wd_mayor_ui = new(mayor, GLOB.work_details_panel, "_WorkDetails")
	wd_mayor_ui.process_status()
	var/datum/tgui/ov_mayor_ui = new(mayor, GLOB.fortress_overview_panel, "_FortressOverview")
	ov_mayor_ui.process_status()

	// Unauthorized user rejected on Work Details & Fortress Overview panels.
	usr = guest
	TEST_ASSERT(!GLOB.work_details_panel.ui_act("create", list("name" = "Hackers", "labor" = FORTRESS_LABOR_MINE, "mode" = WORK_DETAIL_ONLY), wd_guest_ui, GLOB.work_details_panel.ui_state(guest)), "unauthorized user rejected from creating work detail")
	TEST_ASSERT(!GLOB.fortress_overview_panel.ui_act("create_burrow", list("name" = "Hack", "x1" = base.x, "y1" = base.y, "x2" = base.x + 1, "y2" = base.y + 1, "z" = base.z, "storey" = 0), ov_guest_ui, GLOB.fortress_overview_panel.ui_state(guest)), "unauthorized user rejected from creating burrow")

	// Authorized mayor succeeds and invalid/HTML inputs are sanitized or rejected.
	usr = mayor
	TEST_ASSERT(!GLOB.work_details_panel.ui_act("create", list("name" = "   ", "labor" = FORTRESS_LABOR_MINE, "mode" = WORK_DETAIL_ONLY), wd_mayor_ui, GLOB.work_details_panel.ui_state(mayor)), "blank work detail name rejected")
	TEST_ASSERT(GLOB.work_details_panel.ui_act("create", list("name" = "<script>Miners</script>", "labor" = FORTRESS_LABOR_MINE, "mode" = WORK_DETAIL_ONLY), wd_mayor_ui, GLOB.work_details_panel.ui_state(mayor)), "authorized manager creates detail")
	TEST_ASSERT_EQUAL(length(fort.work_details), 1, "one named detail created")
	var/created_name
	for(var/dname in fort.work_details)
		created_name = dname
	TEST_ASSERT(!findtext(created_name, "<script>"), "detail name HTML stripped")
	TEST_ASSERT(!GLOB.work_details_panel.ui_act("toggle_labor", list("name" = created_name, "labor" = "invalid_labor"), wd_mayor_ui, GLOB.work_details_panel.ui_state(mayor)), "unknown labor rejected")
	TEST_ASSERT(GLOB.work_details_panel.ui_act("set_mode", list("name" = created_name, "mode" = WORK_DETAIL_NOBODY), wd_mayor_ui, GLOB.work_details_panel.ui_state(mayor)), "authorized mode update succeeds")
	TEST_ASSERT(!GLOB.work_details_panel.ui_act("set_override", list("key" = fortress_member_key(guest), "labor" = FORTRESS_LABOR_MINE, "value" = "bogus"), wd_mayor_ui, GLOB.work_details_panel.ui_state(mayor)), "invalid override value rejected")
	TEST_ASSERT(GLOB.work_details_panel.ui_act("set_override", list("key" = fortress_member_key(guest), "labor" = FORTRESS_LABOR_MINE, "value" = "deny"), wd_mayor_ui, GLOB.work_details_panel.ui_state(mayor)), "valid override succeeds")
	TEST_ASSERT(GLOB.work_details_panel.ui_act("remove", list("name" = created_name), wd_mayor_ui, GLOB.work_details_panel.ui_state(mayor)), "authorized remove succeeds")

	TEST_ASSERT(GLOB.fortress_overview_panel.ui_act("create_burrow", list("name" = "<b>Keep</b>", "x1" = base.x, "y1" = base.y, "x2" = base.x + 2, "y2" = base.y + 2, "z" = base.z, "storey" = 0, "color" = "red"), ov_mayor_ui, GLOB.fortress_overview_panel.ui_state(mayor)), "authorized burrow creation succeeds")
	TEST_ASSERT_EQUAL(length(fort.burrows), 1, "burrow added via overview panel")
	var/bid
	for(var/id in fort.burrows)
		bid = id
	var/datum/burrow/created_burrow = fort.burrows[bid]
	TEST_ASSERT(!findtext(created_burrow.name, "<b>"), "overview burrow name sanitized")
	TEST_ASSERT_EQUAL(created_burrow.color, "#5ea3e8", "overview invalid color sanitized")
	TEST_ASSERT(GLOB.fortress_overview_panel.ui_act("set_alert", list("active" = TRUE, "id" = bid), ov_mayor_ui, GLOB.fortress_overview_panel.ui_state(mayor)), "authorized alert activation succeeds")
	TEST_ASSERT(fort.civilian_alert_active, "civilian alert now active")
	TEST_ASSERT(GLOB.fortress_overview_panel.ui_act("deactivate_alert", list(), ov_mayor_ui, GLOB.fortress_overview_panel.ui_state(mayor)), "authorized alert deactivation succeeds")
	TEST_ASSERT(!fort.civilian_alert_active, "civilian alert lifted")
	usr = guest
	TEST_ASSERT(!GLOB.fortress_overview_panel.ui_act("delete_burrow", list("id" = bid), ov_guest_ui, GLOB.fortress_overview_panel.ui_state(guest)), "unauthorized delete_burrow rejected")
	usr = mayor
	TEST_ASSERT(GLOB.fortress_overview_panel.ui_act("delete_burrow", list("id" = bid), ov_mayor_ui, GLOB.fortress_overview_panel.ui_state(mayor)), "authorized delete_burrow succeeds")
	qdel(wd_guest_ui)
	qdel(ov_guest_ui)
	qdel(wd_mayor_ui)
	qdel(ov_mayor_ui)
	usr = old_usr

/datum/unit_test/fortress_intrigue_stress_and_tgui/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	fort.positions = old_positions
	fort.work_details = old_details
	fort.work_overrides = old_overrides
	fort.burrows = old_burrows
	fort.justice_plots = old_plots
	fort.justice_aliases = old_aliases
	fort.justice_cases = old_cases
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()


/// Performance optimization regressions: binary min-heap A* detour/bounds,
/// GLOB.embark_wagons tracking, and core_profile_snapshot() safe default.
/datum/unit_test/fortress_perf_optimizations
	var/list/made = list()

/datum/unit_test/fortress_perf_optimizations/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/goal = locate(base.x + 3, base.y, base.z)
	var/turf/wall_tile = locate(base.x + 1, base.y, base.z)
	TEST_ASSERT(base && goal && wall_tile, "test floor too small")

	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Path", "profession" = "Miner"), base)
	made += dwarf
	dwarf.set_storey(0)

	// Already in range returns empty list.
	var/list/same = dwarf_ai_path(dwarf, base, 0, 0)
	TEST_ASSERT(islist(same) && !length(same), "in-range target returns empty path")

	// Direct tile blocked by wall: A* routes around in optimal 5 cardinal steps (base -> north -> east -> east -> east -> south).
	var/old_wall = wall_tile.type
	wall_tile.ChangeTurf(/turf/closed/wall/stone)
	var/list/detour = dwarf_ai_path(dwarf, goal, 0, 0)
	TEST_ASSERT(islist(detour) && length(detour) == 5, "A* routes around single wall in 5 steps (got [islist(detour) ? length(detour) : "null"])")
	TEST_ASSERT_EQUAL(detour[length(detour)], goal, "detour ends at goal")

	// min_dist = 1 stops at Chebyshev distance <= 1: (x,y+1) -> (x+1,y+1) -> (x+2,y+1) = 3 cardinal steps.
	var/list/adj = dwarf_ai_path(dwarf, goal, 1, 0)
	TEST_ASSERT(islist(adj) && length(adj) == 3 && get_dist(adj[length(adj)], goal) <= 1, "min_dist = 1 stops adjacent to goal in 3 steps (got [islist(adj) ? length(adj) : "null"])")
	wall_tile.ChangeTurf(old_wall)

	// Boxed-in unreachable target returns null.
	var/list/boxed_turfs = list()
	var/list/boxed_types = list()
	for(var/dir in GLOB.cardinals)
		var/turf/T = get_step(goal, dir)
		if(T)
			boxed_turfs += T
			boxed_types += T.type
			T.ChangeTurf(/turf/closed/wall/stone)
	TEST_ASSERT(isnull(dwarf_ai_path(dwarf, goal, 0, 0)), "boxed-in target returns null")
	for(var/i in 1 to length(boxed_turfs))
		var/turf/T = boxed_turfs[i]
		T.ChangeTurf(boxed_types[i])

	// GLOB.embark_wagons tracks wagons without locate() in world.
	var/list/saved_wagons = GLOB.embark_wagons.Copy()
	GLOB.embark_wagons.Cut()
	var/obj/structure/embark_wagon/wagon = allocate(/obj/structure/embark_wagon, base)
	TEST_ASSERT(wagon in GLOB.embark_wagons, "embark_wagon registers in GLOB.embark_wagons")
	TEST_ASSERT_EQUAL(ps13_embark_view_center(), wagon, "ps13_embark_view_center finds tracked wagon")
	qdel(wagon)
	TEST_ASSERT(!(wagon in GLOB.embark_wagons), "embark_wagon unregisters from GLOB.embark_wagons on Destroy")
	GLOB.embark_wagons = saved_wagons

	// civ13-core #100 profile snapshot helper leaves sendmaps profiling untouched by default.
	var/list/snap = core_profile_snapshot(FALSE)
	TEST_ASSERT(islist(snap) && ("procs" in snap) && isnull(snap["sendmaps"]), "core_profile_snapshot(FALSE) captures procs without sendmaps")

/datum/unit_test/fortress_perf_optimizations/Destroy()
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
