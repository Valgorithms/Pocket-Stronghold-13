# Pocket Stronghold 13 - Agent guide

Pocket Stronghold 13 is a /tg/station-based BYOND game, downstream of
Dwarf Fortress 13. Sources enter through `tgstation.dme`.

## Toolchain pins

`dependencies.sh` is the only place that names tool versions: BYOND
(`BYOND_MAJOR`.`BYOND_MINOR`), rust-g, DFLib, Bun, Node, SpacemanDMM and the
byond-devtools commit that builds the storey maps, plus the SHA-256 of each BYOND
zip, `librust_g.so` and `libdflib.so` CI downloads. CI and the build scripts read
it, so a version change is one edit there: update the matching hash with it, or
the download step fails.

## Shared core and moving limbs

`core/` is the shared core (the valzargaming/civ13-core repository) as a submodule: fill it with
`git submodule update --init`, and again after a pull that moves it. `tgstation.dme` includes only the parts
in use. Change core code in civ13-core, then move the submodule here; never edit it in place. The core asks the
game through `/datum/core_hooks/ps13`.

People walk, work and fight on limbs cut from the picture they already have, with Civ13's movements
(`core/docs/limbs.md`). The game's side is `dwarfs/code/modules/limbs/`:

- Timed work through `do_after()`, `do_mob()` or `do_after_mob()` shows by itself, by the tool in hand. For work without
  a telling tool set `limb_work` on the thing worked on, or call `user.limb_work_as("weave")` just before the wait.
- One movement: `user.limb_act("pull lever")`. The names are in `core/core/modules/limbs/limb_moves*.dm`.
- Touching a thing with a bare hand shows its `touch_act`, using something on it its `use_act` (`limb_uses.dm`). AI code
  that calls `attack_hand()` or `attackby()` itself calls `limb_touch()` or `limb_use()` first.
- What people do by the way (talking, dressing, reaching into a bag, standing about) is in `limb_habits.dm`. Use
  `limb_aside("nod")` for a movement that must not interrupt work or a fight.
- Whoever stands about breathes (`limb_stands_about()`), from one small movement to the next, and is see-through behind their
  limbs all the while. Ask `limbs_own_alpha(thing)`, never `alpha`, whether somebody can be seen.
- Sitting, lounging or lying on bare ground: `person.rest_on_ground("legs out")` and `person.rise_from_ground()`. The ways are
  `limb_floor_ways()`; work outside `works_on_ground()` (`limb_floor.dm`) makes them get up.
- Work nothing waits for, such as prayer: `limb_work_for("pray", 4 SECONDS)`. Dances, tales and music:
  `limbs_perform("dance jig", time)` and `limbs_play(lute, "strings", 45, time)`. A new seat overrides `limb_seat()`.
- A new weapon strikes by its `atck_type`; override `limb_blow()` for another blow. Set `limb_shape` when it has a
  head across its handle, a barrel or an edge. Set `limb_head_low` when it is carried head down and turns the wrong way round at work.
- A new people needs masks from `tools/sprites/create_limb_masks.py`, and `limb_masks` and `limb_joints_type` on its species.
- Creatures (`limb_creatures.dm`): one on two legs is cut like a person, with masks from `tools/sprites/create_creature_masks.py` and
  `limb_masks` on its type. Any other has a movement state in its icon for walking, and `<state>_attack`, `<state>_idle` and
  `<state>_look` where it has them, drawn by `tools/sprites/create_creature_gaits.py`, or by `create_megabeasts.py` for the big beasts.
  The 2.5D view turned to a diagonal shows its nearest side, unless its icon has `<state>_slant`, `_slant_walk`, `_slant_attack` and `_slant_idle`
  (`dwarfs/code/modules/free_view/creature_slants.dm`; `ALL_ROUND` in `create_megabeasts.py` draws them).
  A picture wider than its tile is centred with `base_pixel_x` and `base_pixel_y`, and the turned views keep it over its tile by them.
  The dragon, the bronze colossus and the horned forgotten beast move by a skeleton: change their gait, joint limits and timing in `dragon_gait.py`,
  `gait.py` and `brute_gait.py` in `tools/sprites/beasts/`, and run `python3 tools/sprites/test_gait.py`. What they share is in `bones.py` and in `figure.py`, where every part is a solid and depth decides what hides what.

In the 2.5D view fences and gates are solid and join their neighbours (`dwarfs/code/modules/free_view/fences.dm`). A new kind sets `faces`
and gets its sides from `tools/sprites/create_fence_faces.py`.

Things that move of themselves live in `dwarfs/code/modules/motion/`, their art in `tools/sprites/`:

- The thing itself changes at once and only its picture travels: `thing.come_from(dx, dy)`, `thing.go_to(target)`,
  `raise_dust(T, storey, "dig_dust")`, `give_off_smoke(kind, amount)`. Two people who trade: `user.limb_trade(other, given, got)`,
  with `handed_look("purse")` for coins. Something tipped out: `target.show_pouring(bucket, user)` before it is empty.
- A new crop needs a `<species>-cut` state (`tools/sprites/create_cut_plants.py`) for its stubble.
- A structure with `gives_way` gets `brushed(mob)` when somebody walks through it on its storey.
- Play an icon state once with `show_flick(state, thing)`, not `flick()`: the browser page shows it too. The page also shows
  animated states, movement states and particles, but nothing that `animate()` moves.
- Things that work for hours (hides, demijohns, lit lanterns) loop in their own icon states, drawn by
  `tools/sprites/create_slow_things.py`. Such work stops with its timers when a world is saved: start it again in `world_save_loaded()`.
- Keep it slow and soft: nothing flashes, and light changes by a shade or two.
- Whoever walks glides until their next step, or they dart, stop or jump. A loop that takes steps gives `Move()` its own wait
  as `DELAY_TO_GLIDE_SIZE(wait)`. A creature goes with `set_off_to(goal, near, lag)` and `stop_walking()`, not `walk_to()` and
  `walk()`, or takes one step with `step_nearer()`. Lags are tenths of a second. Push things aside with `shoved_to(T)`.
  `Entered()` comes when a step begins: whatever takes a walker off the map waits for the step to end, as the cage trap does.

## Storey maps

`_maps/map_files/Fortress/*.dmm` are authored in z-levels (caves under the surface, sky over
it). `tools/build/build storeys` (part of the default build) folds each into a one-level
`*.storeys.dmm` with byond-devtools' `storeys --profile ps13`: cave levels become rock storeys
(undug rock is no object), sky levels storeys over the surface. The output is gitignored and
`tools/deploy.sh` ships it with `_maps`. Never commit or hand-edit it; change the authored map.

`_maps/df_storeys.json` loads that map with one level: its `"Rock Storeys"` and `"Sky Storeys"`
traits run the cave and sky generators in storey mode (`/datum/map_generator/var/storey`).
Storey code lives in `dwarfs/code/modules/storeys/` (one file per concern: core, movement,
pieces, sight, rock, build, surface, world). Rules for new code on a storey map:

- A tile is (x, y, z, storey). Ask `storey_of(thing)` (held things take the holder's), and
  use `storey_walkable`, `storey_floor_at`, `storey_locate_at`, `same_storey` and
  `is_blocked_turf(storey = s)` instead of plain turf checks.
- Make things off the surface with `storey_new(type, T, storey)` or `set_storey()`; things made
  in play beside someone off the surface join their storey on their own (`storey_made_by`).
- Pieces are `/obj/structure/storey/*`; atoms made during generation initialize later without
  their creation arguments, so set `storey` directly when `INITIALIZED_1` is not set yet, and
  never read the piece index while generating.
- Change what a thing blocks of the sight with `set_opacity()`, never by writing `opacity`: off
  the surface it is kept in `storey_opaque`, so a closed door blocks its own storey and not the
  surface tile it shares. Read both (`opacity || storey_opaque`) when either may apply.
- Never fall back to another storey when a same-storey lookup misses (no `. ||= A`). Filter
  `range()`, `orange()`, `view()`, `oview()` and `viewers()` with `same_storey()` or
  `within_reach()`, and set the storey on multi-tile spawns and depot/tribute/craft drops.
- When filling a rock-storey cell during a cave-in, skip `/obj/structure/storey/stairs` and
  `/obj/structure/storey/ladder`, exclude `storey_open_below()` from escape tiles, and clear
  `P.floor = FALSE` before `qdel(P)` so `Destroy()` does not drop survivors across storeys.

## Input, UI and state safety

- Never trust client-supplied prices, type paths, list indices, decals, colors or permissions in
  `ui_act()` or `Topic()`. Allowlist paths and decals, derive costs server-side and reject
  negative values, enforce king/admin/judge authorization server-side, bounds-check indices,
  guard null `client`/`usr`, throttle XP-granting `Topic()` actions, and sanitize player text
  (`strip_html_simple` / `html_encode`) and CSS colors (hex regex).
- Revalidate targets, adjacency, storey, walls, fluid, held items and `QDELETED()` after every
  `do_after()`, `use_tool()`, `input()`, `tgui_alert()` or `tgui_input_list()`. Deduct favor or
  award XP only after the action and revalidation succeed.
- Check `S.use()` return values, iterate `contents` directly instead of
  `for(var/x in locate(...) in contents)`, and destroy consumed items with `qdel` instead of
  `contents.Cut()` or `LAZYCLEARLIST(contents)`.
- In `dwarfs/code/modules/limbs/`: guard null `owner`, `attacker`, `dna?.species`, `gun`, `A` and
  `I`, and clear both `limb_work_named` and `limb_work_named_other` on consume, early return or
  stale tick.

## CI

`.github/workflows/ci_suite.yml` runs on every pull request (any base branch),
on pushes to `master` and `dev`, and by hand from the Actions tab. A new push to
a pull request cancels that pull request's older run. Its jobs are path-filtered
by `changes` on pull requests (so docs/site/pages-only PRs skip heavy
BYOND/MySQL/Windows/TGUI jobs) and gated by `.github/workflows/local-attestation.yml`
when a trusted maintainer attests a complete local pass; pushes to `master`/`dev`
always run full hosted CI:

| Job | What it checks |
| --- | --- |
| Select Changes | Classifies changed paths (`code`, `tgui`, `local_ci`) on PRs |
| Local CI Tests | `tests/local_ci/` unit tests and workflow coverage check |
| Run Linters | file paths in the .dme, changelogs, map greps, DMI and map-merge tests, rigmesh sync test, JSON verifier, storey lookup baseline check, DreamChecker (`SpacemanDMM.toml`) |
| TGUI Lint and Tests | `tools/build/build --ci lint tgui-test` (only when `tgui/**`, `tools/build/**`, `dependencies.sh`, or `ci_suite.yml` changes) |
| Compile Maps | `-DALL_MAPS` compile on the pinned BYOND |
| Integration Tests | compiles with `-DCIBUILDING`, boots `_maps/df_small.json` with a MySQL schema and runs every `/datum/unit_test`, then builds the storey maps (`tools/build/build storeys`) |
| Windows Build | `tools/build/build -Werror` on Windows |

`.github/workflows/pages.yml` (Website and Wiki) builds and checks `site/` and `wiki/`
on pull requests that touch them (gated by `local-attestation.yml`) and publishes
`master` to the `gh-pages` branch.

`.github/workflows/ready-gate.yml` (Ready gate) checks non-draft PRs for either a
trusted `local-ci/attested` receipt from `scripts/local_ci.py run --all` or an
exact-head `<!-- offline-ci-report v1 -->` summary from `scripts/offline_ci.py run`
in the PR body or comments. See [`docs/local-ci-attestation.md`](docs/local-ci-attestation.md).

Third-party actions are pinned to full commit SHAs with the version in a
comment. Bump the SHA and the comment together.

## Website, roadmap and wiki

The public website, roadmap and player wiki live in `site/` and `wiki/` and publish to
https://valgorithms.github.io/Pocket-Stronghold-13/ (see `site/README.md`). Whenever a PR
changes player-visible fortress/adventure mechanics, TGUIs, burrows/alerts,
squads/justice/health/stress, 2.5D tilted view, Discord/browser play, or verbs, update the
matching `wiki/src/` pages and `wiki/src/SUMMARY.md` in the same PR (see
[`ps13-wiki-maintenance`](.agents/skills/ps13-wiki-maintenance/SKILL.md)). A change that
builds part of a roadmap goal also updates `site/roadmap.json` in the same PR. Check with
`python3 tools/pages/build.py` and `python3 tools/pages/check.py --built`.

## Before pushing

- Run the offline suite: `py -3 scripts/offline_ci.py run` (Linux: `python3 scripts/offline_ci.py run`)
  and paste `.ci/offline/summary.md` into the PR body, or run
  `py -3 scripts/local_ci.py run --all --push` if you are in `tools/ci/local_attesters.json`.
- Compile: `tools/build/build dm` (or `BUILD.cmd` on Windows). Zero errors and
  zero warnings; the Windows job builds with `-Werror`.
- A new mechanic gets a `/datum/unit_test` in `code/modules/unit_tests/`,
  included from `_unit_tests.dm`, so Integration Tests runs it.
- Lint with DreamChecker when you touch DM code.
- Report the commands you ran and their results in the PR.

## Skills

Procedures live in `.agents/skills/<name>/SKILL.md`. Open the file by its
link when its trigger matches; some clients only run a skill as `/name`.

| Skill | Use when |
| --- | --- |
| [`ps13-deepseek-flash`](.agents/skills/ps13-deepseek-flash/SKILL.md) | You are DeepSeek V4.1 Flash (for example in Freebuff): read it at the start of every task |
| [`ps13-pr-preflight`](.agents/skills/ps13-pr-preflight/SKILL.md) | Before the first push of any change, and whenever CI goes red |
| [`ps13-storey-code`](.agents/skills/ps13-storey-code/SKILL.md) | Code that finds, moves, places, sees or hits things on the storey map |
| [`ps13-df-reference`](.agents/skills/ps13-df-reference/SKILL.md) | Designing or checking a mechanic against Dwarf Fortress |
| [`ps13-site-and-wiki`](.agents/skills/ps13-site-and-wiki/SKILL.md) | A change players will notice or that builds a roadmap goal, and any edit under `site/` or `wiki/`: wiki page, roadmap entry, checks |
| [`ps13-wiki-maintenance`](.agents/skills/ps13-wiki-maintenance/SKILL.md) | Any PR changing player-visible fortress/adventure mechanics, TGUIs, burrows/alerts, squads/justice/health/stress, 2.5D tilted view, Discord/browser play, or verbs: keep `wiki/src/` and `SUMMARY.md` synchronized with the live game |
