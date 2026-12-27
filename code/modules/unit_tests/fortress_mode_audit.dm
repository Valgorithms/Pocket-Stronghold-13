/// Regression tests for Fortress Mode lobby, persistence, economy, threats, justice,
/// world map, and colony audit fixes.

/datum/unit_test/fortress_mode_lobby_audit
	var/root = "data/test_fortress_mode_audit/"
	var/old_role
	var/datum/embark_site/old_site
	var/datum/fortress_store/old_store
	var/token_path = "config/fortress-link-token.txt"
	var/old_token
	var/had_token = FALSE
	var/relay_token_path = "cfg/relay-token.txt"
	var/old_relay_token
	var/had_relay_token = FALSE
	var/old_relay_addr
	var/old_relay_ctrl

/datum/unit_test/fortress_mode_lobby_audit/Run()
	// 1. Account key normalization & Discord d:<id> support end-to-end.
	var/discord_owner = "d:123456789012345678"
	var/discord_member = "d:234567890123456789"
	var/discord_banned = "d:345678901234567890"
	TEST_ASSERT_EQUAL(normalize_fortress_account_key("  [discord_owner]  "), discord_owner, "Discord account key is preserved verbatim")
	TEST_ASSERT_EQUAL(normalize_fortress_account_key(" Urist McTest "), "uristmctest", "BYOND key is canonicalized to ckey")
	TEST_ASSERT(isnull(normalize_fortress_account_key("   ")), "blank key returns null")

	fdel(root)
	var/datum/fortress_store/store = new
	store.root = root
	store.load()
	var/datum/fortress_record/rec = store.create("Discordhold", discord_owner, list(discord_member), list("seed" = 11223, "relief" = 40, "river" = "none"), TRUE)
	TEST_ASSERT(istype(rec), "Discord account can found a fortress")
	TEST_ASSERT(isnull(store.invite(rec, discord_banned, discord_owner)), "Discord account can be invited without ckey mangling")
	TEST_ASSERT(discord_banned in rec.whitelist, "Discord invite preserves d:<id>")
	TEST_ASSERT(isnull(store.ban(rec, discord_banned)), "Discord account can be banned without ckey mangling")
	TEST_ASSERT(rec.is_banned(discord_banned), "Discord ban preserves d:<id>")
	TEST_ASSERT(store.set_dwarf_works(rec, discord_member, FALSE), "Discord member can toggle ai_rest")
	TEST_ASSERT(discord_member in rec.ai_rest, "Discord ai_rest preserves d:<id>")

	// Reload from disk and verify embark_site.load() accepts slot_config() with d:<id> keys.
	var/datum/fortress_store/reloaded = new
	reloaded.root = root
	reloaded.load()
	var/datum/fortress_record/loaded = reloaded.get(rec.id)
	TEST_ASSERT(istype(loaded), "fortress with Discord account keys reloads cleanly")
	TEST_ASSERT_EQUAL(loaded.owner, discord_owner, "Discord owner survives reload")
	TEST_ASSERT(loaded.is_banned(discord_banned), "Discord ban survives reload")
	TEST_ASSERT(discord_member in loaded.ai_rest, "Discord ai_rest survives reload")
	TEST_ASSERT(loaded.last_seen(discord_owner) > 0, "Discord activity survives reload")

	var/datum/embark_site/slot_site = new
	var/load_err = slot_site.load(json_decode(json_encode(loaded.slot_config())))
	TEST_ASSERT(isnull(load_err), "embark_site accepts slot_config with Discord account keys (got: [load_err])")
	TEST_ASSERT_EQUAL(slot_site.owner, discord_owner, "slot site keeps Discord owner")
	TEST_ASSERT(discord_member in slot_site.roster, "slot site keeps Discord roster member")
	TEST_ASSERT(discord_banned in slot_site.banned, "slot site keeps Discord ban")
	TEST_ASSERT(discord_member in slot_site.ai_rest, "slot site keeps Discord ai_rest")

	// 2. fortress_apply_link accepts d:<id> keys and propagates owner handover so ex-owner can be removed/banned.
	old_role = fortress_role()
	old_site = GLOB.embark_site
	if(fexists(token_path))
		had_token = TRUE
		old_token = file2text(token_path)
	var/test_token = "0123456789abcdef0123456789abcdef"
	fdel(token_path)
	text2file(test_token, token_path)
	CONFIG_SET(string/fortress_role, "fort")
	GLOB.embark_site = slot_site

	var/link_res = fortress_apply_link(list(
		"token" = test_token,
		"id" = loaded.id,
		"owner" = discord_member,
		"roster" = json_encode(list(discord_member)),
		"banned" = json_encode(list(discord_owner)),
		"public" = "0",
		"ai_work" = "1",
		"ai_rest" = json_encode(list(discord_member)),
	), "127.0.0.1:4000")
	TEST_ASSERT_EQUAL(link_res, "ok", "fortress_apply_link accepts Discord keys and owner update")
	TEST_ASSERT_EQUAL(slot_site.owner, discord_member, "fortress_apply_link updates site.owner on leadership handover")
	TEST_ASSERT(!(discord_owner in slot_site.roster), "ex-owner is no longer forced into site.roster after handover")
	TEST_ASSERT(discord_owner in slot_site.banned, "ex-owner can be banned on running slot")
	TEST_ASSERT(!fortress_admitted(discord_owner), "banned ex-owner is not admitted")
	TEST_ASSERT(fortress_admitted(discord_member), "new Discord owner is admitted")

	// 3. Reclaiming a fallen fortress clears old bans, whitelist, leader_only, ai_rest, activity.
	loaded.leader_only = TRUE
	loaded.whitelist |= "oldfriend"
	loaded.state = FORTRESS_STATE_PARKED
	text2file(json_encode(list("fallen" = TRUE, "reclaims" = 0, "chronicle" = list())), "[root][loaded.id]/save/fortress.json")
	TEST_ASSERT(reloaded.is_fallen(loaded), "fortress is marked fallen")
	reloaded.reclaim(loaded, discord_banned, list("freshally"))
	TEST_ASSERT_EQUAL(loaded.owner, discord_banned, "previously banned player can reclaim a fallen fortress")
	TEST_ASSERT(loaded.is_member(discord_banned) && loaded.is_member("freshally"), "reclaimer and ally are members")
	TEST_ASSERT(!loaded.is_banned(discord_banned), "reclaim clears old bans")
	TEST_ASSERT(loaded.admits(discord_banned), "reclaimer is admitted to their reclaimed fortress")
	TEST_ASSERT(!length(loaded.whitelist), "reclaim clears old whitelist")
	TEST_ASSERT(!length(loaded.ai_rest), "reclaim clears old ai_rest")
	TEST_ASSERT(!loaded.leader_only, "reclaim resets leader_only")
	TEST_ASSERT(loaded.last_seen(discord_banned) > 0, "reclaim notes new owner seen")

	// 4. Clientless browser/Discord Activity new_player can join a running fortress without !client blocking or runtimes.
	fdel(token_path)
	old_store = GLOB.fortress_store
	GLOB.fortress_store = reloaded
	loaded.state = FORTRESS_STATE_RUNNING
	loaded.slot = 2002
	loaded.open_to_all = TRUE
	var/mob/dead/new_player/browser_np = allocate(/mob/dead/new_player)
	browser_np.ckey = "browserplayer"
	browser_np.fortress_join(loaded)
	TEST_ASSERT("browserplayer" in loaded.members, "clientless new_player with valid ckey joins running fortress without runtime")
	GLOB.fortress_store = old_store
	old_store = null

	// 5. Fortress relay routing configuration & helper validation.
	old_relay_addr = CONFIG_GET(string/fortress_relay_address)
	old_relay_ctrl = CONFIG_GET(string/fortress_relay_control)
	if(fexists(relay_token_path))
		had_relay_token = TRUE
		old_relay_token = file2text(relay_token_path)
	fdel(relay_token_path)
	TEST_ASSERT(!fortress_relay_on(), "relay is off without token and config")
	TEST_ASSERT(fortress_relay_hex("0123456789abcdef0123456789abcdef"), "32-char lowercase hex token validates")
	TEST_ASSERT(!fortress_relay_hex("short"), "short token rejected")
	TEST_ASSERT(!fortress_relay_hex("0123456789ABCDEF0123456789ABCDEF"), "uppercase hex rejected")
	TEST_ASSERT_EQUAL(fortress_relay_route_ip("192.168.1.5", "203.0.113.10"), "203.0.113.10", "LAN private IP maps to internet_address")
	TEST_ASSERT_EQUAL(fortress_relay_route_ip("127.0.0.1", "203.0.113.10"), "127.0.0.1", "loopback stays loopback for relay sticky lookup")
	TEST_ASSERT_EQUAL(fortress_relay_route_ip("198.51.100.4", "203.0.113.10"), "198.51.100.4", "public IP stays unchanged")
	text2file("0123456789abcdef0123456789abcdef\n", relay_token_path)
	CONFIG_SET(string/fortress_relay_address, "play.valzargaming.com:1717")
	CONFIG_SET(string/fortress_relay_control, "203.0.113.5:1718")
	TEST_ASSERT(!fortress_relay_on(), "non-loopback relay control port is rejected")
	CONFIG_SET(string/fortress_relay_control, "127.0.0.1:1718")
	TEST_ASSERT(fortress_relay_on(), "valid loopback control + relay address + hex token enables relay")

/datum/unit_test/fortress_mode_lobby_audit/Destroy()
	if(old_store)
		GLOB.fortress_store = old_store
	if(!isnull(old_role))
		CONFIG_SET(string/fortress_role, old_role)
	if(!isnull(old_relay_addr))
		CONFIG_SET(string/fortress_relay_address, old_relay_addr)
	if(!isnull(old_relay_ctrl))
		CONFIG_SET(string/fortress_relay_control, old_relay_ctrl)
	fdel(relay_token_path)
	if(had_relay_token)
		text2file(old_relay_token, relay_token_path)
	if(old_site)
		GLOB.embark_site = old_site
	fdel(token_path)
	if(had_token)
		text2file(old_token, token_path)
	fdel(root)
	return ..()


/datum/unit_test/fortress_mode_economy_and_save_audit
	var/list/made = list()
	var/list/saved_fort_vars = list()
	var/old_chronicle_len = 0
	var/old_breach_turf
	var/old_breach_storey = 0
	var/bad_meta_dir = "data/test_bad_meta/"

/datum/unit_test/fortress_mode_economy_and_save_audit/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/name in list("exported_wealth", "trade_enabled", "caravans_traded", "merchant_profit", "home_relations", "gift_credit", "civ_relations", "civ_losses", "civ_wars"))
		saved_fort_vars[name] = fort.vars[name]
	old_chronicle_len = length(fort.chronicle)
	old_breach_turf = GLOB.deep_breach_turf
	old_breach_storey = GLOB.deep_breach_storey

	var/turf/base = run_loc_floor_bottom_left
	var/turf/middle = locate(base.x + 2, base.y + 2, base.z)

	// 1. Caravan wagon is not world_save_tracked, and repeated caravan_arrive cleans up old wagon.
	var/obj/structure/trade_depot/depot = allocate(/obj/structure/trade_depot, middle)
	var/datum/caravan/first = fort.caravan_arrive(list("copper" = 2), quiet = TRUE)
	var/obj/structure/caravan_wagon/first_wagon = first.wagon?.resolve()
	TEST_ASSERT(istype(first_wagon), "caravan spawned a wagon")
	TEST_ASSERT(!SSworld_save.saveable(first_wagon), "caravan wagon must not be saved by world_save")
	var/datum/caravan/second = fort.caravan_arrive(list("copper" = 2), quiet = TRUE)
	var/obj/structure/caravan_wagon/second_wagon = second?.wagon?.resolve()
	TEST_ASSERT(QDELETED(first_wagon), "a second caravan_arrive cleans up the previous wagon")
	TEST_ASSERT(second && istype(second_wagon) && !QDELETED(second_wagon), "the new caravan has its own wagon")

	// 2. Elven counteroffer skips taboo wood and stolen-from-self goods.
	var/list/elves = list("civ" = "The Audit Groves", "race" = "elf", "nearest" = "Oakrest", "distance" = 3)
	var/datum/caravan/elf_caravan = fort.caravan_arrive(list("plump_helmet" = 2), quiet = TRUE, from = elves)
	var/mob/living/carbon/human/trader = allocate(/mob/living/carbon/human, base)
	trader.set_species(/datum/species/dwarf)
	var/obj/item/stack/sheet/planks/taboo_wood = allocate(/obj/item/stack/sheet/planks, locate(middle.x + 1, middle.y, middle.z))
	taboo_wood.amount = 10
	var/obj/item/ingot/stolen_bar = allocate(/obj/item/ingot, locate(middle.x - 1, middle.y, middle.z))
	stolen_bar.grade = 6
	stolen_bar.stolen_goods = TRUE
	stolen_bar.foreign_goods = "The Audit Groves"
	elf_caravan.wanted["plump_helmet"] = 1
	var/list/counter_only_bad = fort.counteroffer(trader, list())
	TEST_ASSERT_EQUAL(length(counter_only_bad), 0, "elven counteroffer ignores taboo wood and stolen-from-self goods")
	var/obj/item/ingot/clean_bar = allocate(/obj/item/ingot, locate(middle.x, middle.y + 1, middle.z))
	clean_bar.grade = 6
	var/list/counter_ok = fort.counteroffer(trader, list())
	TEST_ASSERT(clean_bar in counter_ok, "elven counteroffer selects acceptable goods")
	TEST_ASSERT(!(taboo_wood in counter_ok) && !(stolen_bar in counter_ok), "elven counteroffer never adds refused items")

	// 3. Foreign gift does not add home gift_credit; dwarf_is_armed counts bows & crossbows; non-numeric request rejected.
	var/credit_before = fort.gift_credit
	elf_caravan.offered[REF(clean_bar)] = WEAKREF(clean_bar)
	TEST_ASSERT(fort.give_gift(trader), "foreign gift succeeds")
	TEST_ASSERT_EQUAL(fort.gift_credit, credit_before, "foreign gift must not add home caravan gift_credit")
	TEST_ASSERT(!fort.set_draft_request(trader, "iron", null), "non-numeric draft request level rejected")

	var/mob/living/carbon/human/marksman = allocate(/mob/living/carbon/human, base)
	marksman.set_species(/datum/species/dwarf)
	TEST_ASSERT(!dwarf_is_armed(marksman), "unarmed dwarf is not armed")
	var/obj/item/gun/crossbow/xbow = allocate(/obj/item/gun/crossbow, marksman)
	marksman.put_in_hands(xbow)
	TEST_ASSERT(dwarf_is_armed(marksman), "crossbow marksdwarf counts as armed for tribute strength")

	QDEL_NULL(fort.caravan)
	qdel(depot)

	// 4. Dwarf save preserves fortress_wave & keeps unequipped items on H.storey; deep_breach persists on GLOB.fortress; corrupt meta JSON returns null.
	var/turf/rock_spot = locate(base.x + 3, base.y + 3, base.z)
	allocate(/obj/structure/storey/dug, rock_spot, -1)
	var/mob/living/carbon/human/saved_dwarf = allocate(/mob/living/carbon/human/species/dwarf, rock_spot)
	saved_dwarf.set_storey(-1)
	saved_dwarf.fortress_owner = "wavesavekey"
	saved_dwarf.fortress_wave = "wave-42"
	var/list/d_rec = json_decode(json_encode(SSworld_save.save_dwarf(saved_dwarf)))
	// Inject an extra item whose slot will fail to equip, so it stays on the turf at H.storey.
	d_rec["items"] = list(list("t" = "/obj/item/ingot", "slot" = ITEM_SLOT_EYES))
	qdel(saved_dwarf)
	var/mob/living/carbon/human/restored = SSworld_save.load_dwarf(d_rec)
	TEST_ASSERT(restored, "underground dwarf restored")
	made += restored
	TEST_ASSERT_EQUAL(restored.fortress_wave, "wave-42", "fortress_wave persists across dwarf save/load")
	var/obj/item/ingot/dropped_bar = storey_locate_at(/obj/item/ingot, rock_spot, -1)
	TEST_ASSERT(istype(dropped_bar), "unequipped item from load_dwarf stays on dwarf's storey (-1)")
	if(dropped_bar)
		qdel(dropped_bar)

	GLOB.deep_breach_turf = rock_spot
	GLOB.deep_breach_storey = -1
	var/list/f_rec = json_decode(json_encode(fort.save_record()))
	GLOB.deep_breach_turf = null
	GLOB.deep_breach_storey = 0
	fort.load_record(f_rec)
	TEST_ASSERT_EQUAL(GLOB.deep_breach_turf, rock_spot, "deep_breach_turf persists across fortress save/load")
	TEST_ASSERT_EQUAL(GLOB.deep_breach_storey, -1, "deep_breach_storey persists across fortress save/load")

	fdel(bad_meta_dir)
	text2file("ok", "[bad_meta_dir]complete.txt")
	text2file("{not valid json", "[bad_meta_dir]meta.json")
	TEST_ASSERT(isnull(world_save_read_meta(bad_meta_dir)), "corrupt meta.json returns null cleanly without throwing")

/datum/unit_test/fortress_mode_economy_and_save_audit/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	QDEL_NULL(fort.caravan)
	for(var/name in saved_fort_vars)
		fort.vars[name] = saved_fort_vars[name]
	fort.chronicle.Cut(old_chronicle_len + 1)
	GLOB.deep_breach_turf = old_breach_turf
	GLOB.deep_breach_storey = old_breach_storey
	fdel(bad_meta_dir)
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()


/datum/unit_test/fortress_mode_colony_audit
	var/list/made = list()
	var/list/saved_fort_vars = list()
	var/old_chronicle_len = 0

/datum/unit_test/fortress_mode_colony_audit/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/name in list("title", "squads", "next_squad_id", "burrows", "next_burrow_id", "active_alert_burrow", "civilian_alert_active", "work_details", "work_overrides", "dwarf_needs", "justice_cases", "next_case_id", "sentences", "convict_names", "justice_guards", "justice_statements", "justice_leads", "justice_plots", "justice_aliases", "orders", "next_order_id", "positions", "breakdown_until", "next_breakdown", "breakdown_kind", "breakdown_count", "breakdown_reported", "siege"))
		saved_fort_vars[name] = fort.vars[name]
	old_chronicle_len = length(fort.chronicle)
	fort.title = FORTRESS_TITLE_TOWN
	fort.squads = list()
	fort.burrows = list()
	fort.active_alert_burrow = null
	fort.civilian_alert_active = FALSE
	fort.work_details = list()
	fort.work_overrides = list()
	fort.dwarf_needs = list()
	fort.justice_cases = list()
	fort.sentences = list()
	fort.convict_names = list()
	fort.justice_guards = list()
	fort.justice_statements = list()
	fort.justice_leads = list()
	fort.justice_plots = list()
	fort.justice_aliases = list()
	fort.orders = list()
	fort.positions = list()
	fort.breakdown_until = list()
	fort.next_breakdown = list()
	fort.breakdown_kind = list()
	fort.breakdown_count = list()
	fort.breakdown_reported = list()
	QDEL_NULL(fort.siege)

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/leader = allocate(/mob/living/carbon/human, base)
	leader.set_species(/datum/species/dwarf)
	leader.real_name = "Audit Leader"
	leader.fortress_owner = "auditleader"
	fort.set_position(FORTRESS_POSITION_MAYOR, leader, TRUE)

	var/mob/living/carbon/human/unclaimed = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	unclaimed.set_species(/datum/species/dwarf)
	unclaimed.real_name = "Audit Unclaimed"
	var/old_key = fortress_member_key(unclaimed)

	// 1. rekey_fortress_member migrates squad, burrow, work detail/override, needs, guard, sentence, order, breakdown, companion.
	var/datum/squad/sq = fort.create_squad(leader, "Iron Watch")
	fort.add_squad_member(leader, sq, unclaimed)
	var/datum/burrow/burrow = fort.create_burrow(leader, "Keep", base.x, base.y, base.x + 2, base.y + 2, base.z, 0)
	fort.assign_burrow(leader, burrow.id, unclaimed, TRUE)
	var/datum/work_detail/detail = fort.add_work_detail("Miners", list(FORTRESS_LABOR_MINE), WORK_DETAIL_ONLY)
	fort.toggle_work_detail_member(detail, unclaimed)
	fort.set_work_override(unclaimed, FORTRESS_LABOR_FARM, FALSE)
	fort.set_need(unclaimed, NEED_PRAY, -200)
	fort.set_guard(leader, unclaimed, TRUE)
	var/datum/justice_case/jcase = fort.open_case("theft", "vault", list("[old_key]" = unclaimed.real_name), list(leader.real_name), "took gems")
	fort.convict(leader, jcase.id, old_key)
	var/datum/job_order/order = fort.post_order(leader, "Smooth walls")
	fort.claim_order(unclaimed, order)
	fort.start_breakdown(unclaimed, STRESS_BREAKDOWN_MELANCHOLY)
	var/mob/living/simple_animal/goat/pet = allocate(/mob/living/simple_animal/goat, base)
	pet.follow_key = old_key

	unclaimed.fortress_owner = "claimedplayer"
	fort.rekey_fortress_member(old_key, "claimedplayer")
	TEST_ASSERT_EQUAL(fort.squad_of(unclaimed), sq, "squad membership survives claiming")
	TEST_ASSERT("claimedplayer" in burrow.members, "burrow assignment survives claiming")
	TEST_ASSERT("claimedplayer" in detail.members, "work detail membership survives claiming")
	TEST_ASSERT_EQUAL(fort.work_overrides["claimedplayer"][FORTRESS_LABOR_FARM], FALSE, "work override survives claiming")
	TEST_ASSERT_EQUAL(fort.get_need(unclaimed, NEED_PRAY), -200, "needs survive claiming")
	TEST_ASSERT(fort.is_guard(unclaimed), "fortress guard role survives claiming")
	TEST_ASSERT(fort.sentence_left(unclaimed) > 0, "convict sentence survives claiming")
	TEST_ASSERT_EQUAL(order.claimant_key, "claimedplayer", "job order claimant survives claiming")
	TEST_ASSERT(fort.in_breakdown(unclaimed), "breakdown state survives claiming")
	TEST_ASSERT_EQUAL(pet.follow_key, "claimedplayer", "companion follow_key survives claiming")

	// 2. work_details_load_record uses QDEL_LIST_ASSOC_VAL (old datum deleted cleanly).
	var/list/wd_rec = list()
	fort.work_details_save_record(wd_rec)
	var/datum/work_detail/old_detail_ref = detail
	fort.work_details_load_record(json_decode(json_encode(wd_rec)))
	TEST_ASSERT(QDELETED(old_detail_ref), "work_details_load_record destroys previous work_detail datums")
	TEST_ASSERT(istype(fort.work_detail_named("Miners"), /datum/work_detail), "named work detail reloads")

	// 3. Dead guard can be removed via set_guard and remove_guard_by_key; AI rescue skips chained convicts.
	var/obj/structure/restraint/chain = allocate(/obj/structure/restraint, locate(base.x + 2, base.y, base.z))
	unclaimed.forceMove(get_turf(chain))
	chain.buckle_mob(unclaimed, force = TRUE)
	unclaimed.set_stat(UNCONSCIOUS)
	var/datum/ai_behavior/dwarf_need/rescue_pick/pick_bh = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/rescue_pick)
	TEST_ASSERT(!pick_bh.usable(leader, null, unclaimed), "AI rescue must not unbuckle a convict serving a sentence")
	chain.unbuckle_mob(unclaimed, TRUE)

	var/mob/living/carbon/human/dead_guard = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y + 1, base.z))
	dead_guard.set_species(/datum/species/dwarf)
	dead_guard.real_name = "Fallen Guard"
	dead_guard.fortress_owner = "fallenguardkey"
	TEST_ASSERT(fort.set_guard(leader, dead_guard, TRUE), "living dwarf joins fortress guard")
	dead_guard.death()
	TEST_ASSERT(fort.set_guard(leader, dead_guard, FALSE), "dead guard can be removed via set_guard")
	fort.justice_guards["ghostguardkey"] = "Missing Guard"
	TEST_ASSERT(fort.remove_guard_by_key(leader, "ghostguardkey"), "missing/gibbed guard can be removed by key")

	// 4. Justice UI interrogate cooldown blocks rapid spam.
	var/mob/living/carbon/human/suspect = allocate(/mob/living/carbon/human, locate(base.x + 2, base.y + 1, base.z))
	suspect.set_species(/datum/species/dwarf)
	suspect.real_name = "Spam Suspect"
	suspect.fortress_owner = "spamsuspect"
	var/datum/personality_profile/pl = leader.ensure_personality()
	pl.facets[FACET_CONFIDENCE] = 100
	pl.facets[FACET_GREGARIOUSNESS] = 100
	var/datum/personality_profile/ps = suspect.ensure_personality()
	ps.facets[FACET_CONFIDENCE] = 0
	ps.facets[FACET_GREGARIOUSNESS] = 0
	var/datum/justice_case/open_c = fort.open_case("theft", "vault", list("spamsuspect" = suspect.real_name), list(leader.real_name), "test")
	var/old_usr = usr
	usr = leader
	GLOB.justice_panel.last_interrogations.Cut()
	var/datum/tgui/jui = new(leader, GLOB.justice_panel, "_Fortress")
	jui.process_status()
	TEST_ASSERT(GLOB.justice_panel.ui_act("interrogate", list("target" = suspect.real_name, "id" = open_c.id), jui, GLOB.justice_panel.ui_state(leader)), "first UI interrogation succeeds")
	TEST_ASSERT(!GLOB.justice_panel.ui_act("interrogate", list("target" = suspect.real_name, "id" = open_c.id), jui, GLOB.justice_panel.ui_state(leader)), "immediate repeat UI interrogation is throttled by cooldown")
	qdel(jui)
	usr = old_usr

	// 5. Failed non-forced visitor intrigue cleans up plot & alias instead of leaking empty plots.
	var/mob/living/carbon/human/visitor = allocate(/mob/living/carbon/human, base)
	visitor.set_species(/datum/species/dwarf)
	GLOB.dwarf_list -= visitor
	visitor.visitor_info = list("civ" = "Test Civ", "race" = "dwarf", "kind" = "bard", "leaves_at" = world.time + 10 MINUTES)
	var/datum/personality_profile/pv = visitor.ensure_personality()
	pv.facets[FACET_CONFIDENCE] = 0
	pv.facets[FACET_GREGARIOUSNESS] = 0
	var/datum/stockpile/tavern = new
	tavern.name = "Audit Tavern"
	tavern.kind = FORTRESS_TAVERN
	tavern.x1 = base.x
	tavern.y1 = base.y
	tavern.x2 = base.x
	tavern.y2 = base.y
	tavern.z = base.z
	var/plots_before = length(fort.justice_plots)
	var/aliases_before = length(fort.justice_aliases)
	var/old_wealth = fort.created_wealth
	fort.created_wealth = 5000
	var/list/filler_dwarves = list()
	while(fort.population() < 6)
		var/mob/living/carbon/human/fd = allocate(/mob/living/carbon/human, locate(base.x + 5, base.y + 5, base.z))
		fd.set_species(/datum/species/dwarf)
		filler_dwarves += fd
	for(var/try_i in 1 to 30)
		fort.next_intrigue = 0
		var/datum/justice_plot/attempt = fort.maybe_trigger_visitor_intrigue(visitor, tavern, FALSE)
		TEST_ASSERT(isnull(attempt), "failed corruption must not return a leaked plot")
	TEST_ASSERT_EQUAL(length(fort.justice_plots), plots_before, "failed non-forced visitor intrigue leaves no empty plots")
	TEST_ASSERT_EQUAL(length(fort.justice_aliases), aliases_before, "failed non-forced visitor intrigue leaves no dangling aliases")
	for(var/mob/living/M as anything in filler_dwarves)
		qdel(M)
	fort.created_wealth = old_wealth
	qdel(tavern)

	// 6. Goblin raid min_players == 1 & siege lock; necromancer siege & dwarven war siege start GLOB.fortress.siege; siege_retreat clears hostile animal target.
	var/datum/round_event_control/goblin_raid/gctrl = new
	TEST_ASSERT_EQUAL(gctrl.min_players, 1, "goblin_raid allows 1-7 player Fortress Mode parties")
	gctrl.earliest_start = -INFINITY
	gctrl.min_players = 0
	var/list/dwarf_army = spawn_war_siege(list("civ" = "The Rival Hold", "race" = "dwarf", "distance" = 3), 2)
	if(length(dwarf_army))
		TEST_ASSERT(isdwarf(dwarf_army[1]), "dwarven war siege spawns dwarven soldiers")
		TEST_ASSERT_EQUAL(fort.siege?.race, "dwarven", "dwarven war siege records race as dwarven")
		TEST_ASSERT(!gctrl.canSpawnEvent(1), "goblin_raid does not spawn while another siege is active")
		for(var/mob/living/M as anything in dwarf_army)
			qdel(M)
	QDEL_NULL(fort.siege)
	qdel(gctrl)

	if(length(GLOB.start_landmarks_map_edge))
		var/datum/round_event_control/necromancer_siege/nctrl = new
		nctrl.alert_observers = FALSE
		var/datum/round_event/necromancer_siege/necro = new(FALSE)
		necro.control = nctrl
		necro.count = 2
		necro.start()
		TEST_ASSERT(fort.siege && fort.siege.race == "undead" && fort.siege.siege, "necromancer_siege registers active undead siege")
		for(var/mob/living/L as anything in fort.siege.living())
			qdel(L)
		QDEL_NULL(fort.siege)
		necro.kill()
		qdel(necro)
		qdel(nctrl)

	// 6b. give_mood_item ignores anchored items.
	var/datum/fortress_state/mfort = new
	mfort.start_mood(leader, "fey")
	var/obj/item/ingot/anchored_bar = allocate(/obj/item/ingot, base)
	anchored_bar.anchored = TRUE
	TEST_ASSERT(!mfort.give_mood_item(anchored_bar), "strange mood ignores anchored items")
	mfort.end_mood(leader)
	qdel(mfort)

	var/mob/living/simple_animal/hostile/troll/siege/rtroll = allocate(/mob/living/simple_animal/hostile/troll/siege, base)
	rtroll.GiveTarget(leader)
	fort.start_siege("Goblins", "goblin", list(rtroll), TRUE)
	fort.siege_retreat(list(rtroll))
	TEST_ASSERT(isnull(rtroll.target), "siege_retreat clears hostile animal target so it can retreat")
	QDEL_NULL(fort.siege)

	// 7. Underground rock-storey fire under closed surface wall, underground pasture grazing isolation, squad storey direction, work order done-guard, grudge grief text.
	var/turf/wall_t = locate(base.x + 4, base.y + 4, base.z)
	var/old_wall_type = wall_t.type
	wall_t.ChangeTurf(/turf/closed/wall/stone)
	var/obj/structure/storey/dug/dug_under = allocate(/obj/structure/storey/dug, wall_t, -1)
	var/obj/item/log/under_log = storey_new(/obj/item/log, wall_t, -1)
	TEST_ASSERT(fortress_fire_fuel(wall_t, -1), "fire fuel works on dug rock storey beneath a closed surface wall")
	qdel(under_log)
	qdel(dug_under)
	wall_t.ChangeTurf(old_wall_type)

	var/turf/grass_t = locate(base.x + 4, base.y + 3, base.z)
	var/old_grass_type = grass_t.type
	grass_t.ChangeTurf(/turf/open/floor/dirt/grass)
	var/obj/structure/storey/dug/pasture_dug = allocate(/obj/structure/storey/dug, grass_t, -1)
	var/datum/stockpile/ug_pasture = fort.add_stockpile("Cave Pen", FORTRESS_PASTURE, grass_t.x, grass_t.y, grass_t.z, 1, 1, -1)
	var/mob/living/simple_animal/goat/ug_goat = allocate(/mob/living/simple_animal/goat, grass_t)
	ug_goat.set_storey(-1)
	ug_goat.pasture_name = ug_pasture.name
	ug_goat.fed = FALSE
	ug_goat.last_grazed = 0
	fort.animal_pasture(ug_goat)
	TEST_ASSERT(!ug_goat.fed, "underground rock-storey goat must not graze on surface grass above it")
	fort.remove_stockpile(ug_pasture)
	qdel(pasture_dug)
	grass_t.ChangeTurf(old_grass_type)

	TEST_ASSERT(findtext(squad_direction_text(leader, base, -2), "2 storeys down"), "squad_direction_text reports storey differences on same z-level")

	var/datum/job_order/done_order = fort.post_order(leader, "Finished task")
	done_order.state = JOB_ORDER_DONE
	TEST_ASSERT(!fort.add_order_condition(done_order, WORK_CHECK_STOCKPILE, "food", WORK_COMP_AT_LEAST, 5), "cannot add conditions to a done order")
	var/datum/job_order/open_order = fort.post_order(leader, "Open task")
	TEST_ASSERT(fort.add_order_condition(open_order, WORK_CHECK_STOCKPILE, "food", WORK_COMP_AT_LEAST, 5), "condition added to open order")
	var/datum/work_condition/cond = open_order.conditions[1]
	TEST_ASSERT(!fort.remove_order_condition(open_order, 1.5), "non-integer condition index rejected")
	TEST_ASSERT(fort.remove_order_condition(open_order, 1), "valid condition index removed")
	TEST_ASSERT(QDELETED(cond), "removed work_condition datum is qdel'd")

	var/datum/mood_event/grief/grudge/ge = new
	ge.add_effects("Urist Rival", "grudge")
	TEST_ASSERT(findtext(ge.description, "Even my grudge"), "grief/grudge preserves its own grudge description")
	qdel(ge)

	// 8. World lair slain invalidates enemy_distance cache & World Map tile_panel uses home_for(x, y).
	var/datum/fortress_world/w = new
	w.width = 4
	w.height = 4
	w.elevation = list(50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50)
	w.rainfall = w.elevation.Copy()
	w.temperature = w.elevation.Copy()
	w.drainage = w.elevation.Copy()
	w.volcanism = w.elevation.Copy()
	w.savagery = w.elevation.Copy()
	w.evil = list(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
	w.trees = w.evil.Copy()
	w.biome = list("grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland", "grassland")
	w.river = w.evil.Copy()
	w.lake = list(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE)
	w.civs = list(
		list("id" = 1, "race" = "dwarf", "name" = "West Clan", "capital" = 1, "population" = 100, "at_war" = FALSE),
		list("id" = 2, "race" = "dwarf", "name" = "East Clan", "capital" = 16, "population" = 100, "at_war" = FALSE),
	)
	w.sites = list(
		list("type" = "mountain hall", "name" = "Westhall", "civ" = 1, "tile" = 1),
		list("type" = "mountain hall", "name" = "Easthall", "civ" = 2, "tile" = 16),
		list("type" = "lair", "name" = "Ash Cave", "civ" = null, "tile" = 4, "beast" = "Urthog", "kind" = "dragon", "slain" = FALSE),
	)
	w.site_at = list("1" = 1, "16" = 2, "4" = 3)
	var/list/dists = w.enemy_distances()
	TEST_ASSERT(islist(dists) && !isnull(w.enemy_distance), "enemy_distance cache populated")
	TEST_ASSERT_EQUAL(w.absorb_fortress_slain(list("slain" = list("Urthog")), "Testfort"), 1, "slain megabeast absorbed")
	TEST_ASSERT(isnull(w.enemy_distance), "absorbing slain megabeast invalidates enemy_distance cache")
	var/datum/world_map_view/map_view = new(null, w)
	var/list/east_panel = map_view.tile_panel(4, 3, list())
	TEST_ASSERT_EQUAL(east_panel["home"], "East Clan", "World Map tile_panel shows nearest dwarf civ (home_for), not first civ")
	qdel(map_view)
	qdel(w)

/datum/unit_test/fortress_mode_colony_audit/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	fort.set_position(FORTRESS_POSITION_MAYOR, null)
	QDEL_NULL(fort.siege)
	for(var/name in saved_fort_vars)
		fort.vars[name] = saved_fort_vars[name]
	fort.chronicle.Cut(old_chronicle_len + 1)
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()
