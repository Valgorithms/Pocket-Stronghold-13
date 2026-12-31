//include unit test files in this module in this ifdef
//Keep this sorted alphabetically

#if defined(UNIT_TESTS) || defined(SPACEMAN_DMM)

/// Asserts that a condition is true
/// If the condition is not true, fails the test
#define TEST_ASSERT(assertion, reason) if (!(assertion)) { return Fail("Assertion failed: [reason || "No reason"]") }

/// Asserts that the two parameters passed are equal, fails otherwise
/// Optionally allows an additional message in the case of a failure
#define TEST_ASSERT_EQUAL(a, b, message) do { \
	var/lhs = ##a; \
	var/rhs = ##b; \
	if (lhs != rhs) { \
		return Fail("Expected [isnull(lhs) ? "null" : lhs] to be equal to [isnull(rhs) ? "null" : rhs].[message ? " [message]" : ""]"); \
	} \
} while (FALSE)

/// Asserts that the two parameters passed are not equal, fails otherwise
/// Optionally allows an additional message in the case of a failure
#define TEST_ASSERT_NOTEQUAL(a, b, message) do { \
	var/lhs = ##a; \
	var/rhs = ##b; \
	if (lhs == rhs) { \
		return Fail("Expected [isnull(lhs) ? "null" : lhs] to not be equal to [isnull(rhs) ? "null" : rhs].[message ? " [message]" : ""]"); \
	} \
} while (FALSE)

/// *Only* run the test provided within the parentheses
/// This is useful for debugging when you want to reduce noise, but should never be pushed
/// Intended to be used in the manner of `TEST_FOCUS(/datum/unit_test/math)`
#define TEST_FOCUS(test_path) ##test_path { focus = TRUE; }

/// Constants indicating unit test completion status
#define UNIT_TEST_PASSED 0
#define UNIT_TEST_FAILED 1
#define UNIT_TEST_SKIPPED 2

#define TEST_DEFAULT 1
#define TEST_DEL_WORLD INFINITY

/// A trait source when adding traits through unit tests
#define TRAIT_SOURCE_UNIT_TESTS "unit_tests"

#include "ada_prompts.dm"
#include "adventure_camp.dm"
#include "adventure_den.dm"
#include "adventure_errands.dm"
#include "adventure_fight.dm"
#include "adventure_lair.dm"
#include "adventure_mode.dm"
#include "adventure_npc_life.dm"
#include "adventure_road.dm"
#include "adventure_ruin.dm"
#include "adventure_sneaking.dm"
#include "adventure_strongholds.dm"
#include "adventure_town.dm"
#include "adventure_visit.dm"
#include "anchored_mobs.dm"
#include "approved_music.dm"
#include "asset_streaming.dm"
#include "bespoke_id.dm"
#include "blueprint_room.dm"
#include "binary_insert.dm"
#include "bloody_footprints.dm"
#include "combat.dm"
#include "component_tests.dm"
#include "connect_loc.dm"
#include "cooperative_mining.dm"
// #include "create_and_destroy.dm"
// Disabled due to being very inconsistent with random atoms getting false positives(?) Likely due to some kind of race conditions
#include "discord_activity.dm"
#include "discord_bridge.dm"
#include "discord_play_agent.dm"
#include "dwarf_ai_benches.dm"
#include "dwarf_ai_cross_storey.dm"
#include "dwarf_ai_gates.dm"
#include "dwarf_ai_feeding.dm"
#include "dwarf_ai_homeward.dm"
#include "dwarf_ai_smart.dm"
#include "elves.dm"
#include "events_and_sustenance.dm"
#include "embark_site.dm"
#include "embark_plan.dm"
#include "fortress_admin.dm"
#include "fortress_alone.dm"
#include "fortress_audit_fixes.dm"
#include "fortress_calendar.dm"
#include "fortress_cave_adaptation.dm"
#include "first_steps.dm"
#include "fortress_children.dm"
#include "fortress_clothes.dm"
#include "fortress_guilds.dm"
#include "fortress_liquids.dm"
#include "fortress_crafts.dm"
#include "fortress_defences.dm"
#include "fortress_dwarf_ai.dm"
#include "fortress_dwarf_farming.dm"
#include "fortress_dwarf_hauling.dm"
#include "fortress_dwarf_labour.dm"
#include "fortress_dwarf_military.dm"
#include "fortress_dwarf_social.dm"
#include "fortress_dwarf_workshops.dm"
#include "fortress_engraving.dm"
#include "fortress_evil_lands.dm"
#include "fortress_fire.dm"
#include "fortress_first_pick.dm"
#include "fortress_fishing.dm"
#include "fortress_hunting.dm"
#include "fortress_food_decay.dm"
#include "fortress_heaps.dm"
#include "fortress_hospital.dm"
#include "fortress_husbandry.dm"
#include "fortress_ghosts.dm"
#include "fortress_hidden_threats.dm"
#include "fortress_justice.dm"
#include "fortress_justice_interrogation.dm"
#include "fortress_lead_limit.dm"
#include "fortress_limbs.dm"
#include "fortress_locations.dm"
#include "fortress_lobby.dm"
#include "fortress_medicine.dm"
#include "fortress_megabeasts.dm"
#include "fortress_menu.dm"
#include "fortress_minecarts.dm"
#include "fortress_missions.dm"
#include "fortress_conquest.dm"
#include "fortress_mode_audit.dm"
#include "fortress_needs.dm"
#include "fortress_neighbours.dm"
#include "fortress_overseer.dm"
#include "fortress_perf_compaction.dm"
#include "fortress_personality.dm"
#include "fortress_power.dm"
#include "fortress_reclaim.dm"
#include "fortress_relationships.dm"
#include "fortress_roster.dm"
#include "fortress_save.dm"
#include "fortress_siege.dm"
#include "fortress_siege_engines.dm"
#include "fortress_skill_rust.dm"
#include "fortress_sleep.dm"
#include "fortress_squads.dm"
#include "fortress_statues.dm"
#include "fortress_stockpiles.dm"
#include "fortress_syndromes.dm"
#include "fortress_trade.dm"
#include "fortress_training.dm"
#include "fortress_wave3.dm"
#include "fortress_weather.dm"
#include "fortress_window.dm"
#include "fortress_work_details.dm"
#include "fortress_work_orders.dm"
#include "fortress_world.dm"
#include "fortress_world_params.dm"
#include "free_view_core.dm"
#include "free_view_fences.dm"
#include "game_switch.dm"
#include "gameplay_audit.dm"
#include "home_civ.dm"
#include "game_mode_choice.dm"
#include "host_lifecycle.dm"
#include "lobby_screen.dm"
#include "making_windows.dm"
#include "emoting.dm"
#include "fortress_mechanics.dm"
#include "fortress_swimming.dm"
#include "keybinding_init.dm"
#include "outfit_sanity.dm"
#include "player_menu.dm"
#include "proc_browser.dm"
#include "projectiles.dm"
#include "reagent_id_typos.dm"
#include "reagent_mod_procs.dm"
#include "reagent_recipe_collisions.dm"
#include "resist.dm"
#include "round_ai_dwarves.dm"
#include "say.dm"
#include "cooking.dm"
#include "grades.dm"
#include "serverdata.dm"
#include "serving_tray.dm"
#include "siunit.dm"
#include "newcomer_basics.dm"
#include "npc_positions.dm"
#include "spawn_humans.dm"
#include "spawn_mobs.dm"
#include "species_whitelists.dm"
#include "stomach.dm"
#include "storeys.dm"
#include "structure_looks.dm"
#include "window_data.dm"
#include "world_save_fires.dm"
#include "world_save_icons.dm"
#include "world_save_kept.dm"
#include "world_save_openings.dm"
#include "working_animals.dm"
#include "worn_clothes.dm"
#include "strippable.dm"
#include "subsystem_init.dm"
#include "surgeries.dm"
#include "taverns_sieges_wildlife.dm"
#include "tgui_user_uis.dm"
#include "things_move.dm"
#include "timer_sanity.dm"
#include "unit_test.dm"
#include "voice_chat.dm"

#ifdef REFERENCE_TRACKING //Don't try and parse this file if ref tracking isn't turned on. IE: don't parse ref tracking please mr linter
#include "find_reference_sanity.dm"
#endif

#undef TEST_ASSERT
#undef TEST_ASSERT_EQUAL
#undef TEST_ASSERT_NOTEQUAL
//#undef TEST_FOCUS - This define is used by vscode unit test extension to pick specific unit tests to run and appended later so needs to be used out of scope here
#endif
