---
name: ps13-pr-preflight
description: Pre-push checks for Pocket Stronghold 13 - compiling on the pinned BYOND (Windows and Linux cloud), the linters and DreamChecker, running the unit tests locally, building the storey maps, the PR template and changelog block. Use before the first push of any PS13 change and whenever CI goes red.
---

# Pocket Stronghold 13 preflight

## 1. Compile

- First fill the shared core: `git submodule update --init` (a missing file under `core/` means this was skipped).
- Windows: `BUILD.cmd`, or `tools/build/build.bat dm` (add `-Werror`, as the
  Windows CI job does).
- Linux: `tools/build/build dm`. A cloud session can install the pinned BYOND
  first: `bash tools/ci/install_byond.sh && source "$HOME/BYOND/byond/bin/byondsetup"`
  (it reads `dependencies.sh` and checks the zip's SHA-256).
- The result must be 0 errors and 0 warnings. Delete build outputs before
  committing; they are gitignored.

## 2. Lint

Run what touches your change (all of them for wide edits):

```bash
bash tools/ci/check_filedirs.sh tgstation.dme   # new files are in the .dme
bash tools/ci/check_grep.sh                     # banned patterns (incl. clean dwarfs/ checks), storey maps match authored maps
bash tools/ci/check_misc.sh
bash tools/ci/check_changelogs.sh
tools/build/build --ci lint tgui-test            # only for tgui changes
```

`check_grep.sh` covers `dwarfs/**/*.dm` for unmanaged global vars, `var/` in
proc arguments, `centcomm`/`nanotransen` misspellings and `.proc/`. Legacy space
and mixed indentation in `dwarfs/` (`stats.dm`, `crown.dm`, `ores.dm`,
`goblin.dm`) is still excluded so existing files do not churn; keep new code
tab-indented.

Windows worktree & cache gotchas:
- Avoid dot-segment folders (such as `.worktrees`) for worktrees touching TGUI:
  Jest (`tgui-test`) reports `No tests found` inside dotdirs.
- Clear stale `tools/build/.cache` after `tools/build/build storeys` before
  running `dmi.test` or `scripts/offline_ci.py run`.
- Use `GLOBAL_VAR_INIT(...)` instead of bare `var/global/...` in `dwarfs/` to
  pass `check_grep.sh`.

For DM changes, also check:
- `ui_act()` / `Topic()` allowlist type paths and decals, derive costs
  server-side (reject negative values), enforce king/admin/judge authorization,
  bounds-check indices, guard null `client`/`usr`, throttle XP-granting
  `Topic()` actions, and sanitize player text (`strip_html_simple` /
  `html_encode`) and CSS colors (hex regex).
- Check `S.use()` return values, avoid `for(var/x in locate(...) in contents)`,
  use `qdel` instead of `contents.Cut()` / `LAZYCLEARLIST(contents)`, and
  revalidate state after every `do_after()`, `use_tool()`, `input()`,
  `tgui_alert()` or `tgui_input_list()`.

DreamChecker: `bash tools/ci/install_spaceman_dmm.sh dreamchecker`, then
`~/dreamchecker` from the repository root (config `SpacemanDMM.toml`). New
warnings in files you touched must be fixed.

DM unit-test & DreamChecker pitfalls:
- Statically type weakref vars (`var/datum/weakref/ref`).
- Ensure `civ13-core` singleton accessor procs declare `SpacemanDMM_return_type`
  (checked by DreamChecker; no-op at compile time).
- `buckle_mob()` returns `null` on success; verify buckling via
  `bed.patient() != patient` (or `TEST_ASSERT_EQUAL(bed.patient(), patient, ...)`).
- Pass an interactive `/datum/tgui` instance (with `process_status()`) when
  testing `ui_act()`.
- Use `<[^>]*>` tag stripping (`ps13_notice_plain_text()`) instead of
  `strip_html_simple` when preserving `<` comparisons in plain text.
- Call `temporarilyRemoveItemFromInventory(item, force = TRUE)` before loading
  held ammo into AI ranged weapons.

## 3. Unit tests

Every new mechanic adds a `/datum/unit_test` in `code/modules/unit_tests/`,
included from `_unit_tests.dm` (see the README there). Locally on Linux:

```bash
rm -f tgstation.dmb tgstation.rsc   # the dm step skips when these look up to date, whatever the defines
tools/build/build --ci dm -DCIBUILDING proc-index   # -D must follow 'dm'
bash tools/ci/run_server.sh
```

`run_server.sh` needs rust-g and dflib (`tools/ci/install_rust_g.sh`,
`tools/ci/install_dflib.sh`); delete a stale `ci_test/` folder first. CI also
loads the MySQL schema from `SQL/`, so say in the PR if you ran without it.
Report the pass count.

## 4. Storey maps

After any change to `_maps/map_files/Fortress/*.dmm`, the storey converter or
storey code, run `tools/build/build storeys`. It rebuilds on its own when those
files or the byond-devtools pin in `dependencies.sh` change. When you try another
converter through the `BYOND_DEVTOOLS_VERSION` environment variable, first run
`rm -f _maps/map_files/Fortress/*.storeys.dmm`, or the old output is kept. Never
commit `*.storeys.dmm`.

## 5. Opt-in Rigmesh build sync

Normal local builds do not require Rigmesh. When delegating builds, syncing
confined artifacts, or editing Rigmesh helper/config/docs, see
[`docs/rigmesh-integration.md`](../../../docs/rigmesh-integration.md) and the
disabled template [`config/rigmesh.example.json`](../../../config/rigmesh.example.json)
(`"enabled": false`; never commit tokens, real addresses, hostnames, or local
state paths).

- Helper: `tools/build/rigmesh_build_sync.py` speaks RM01 strictly over literal
  loopback `127.0.0.1` (`rigmesh.ipc.v1` `ipc.json` + 64-hex `ipc-token`; no DNS,
  refuses symlinks, path traversal, and duplicate JSON keys in configs,
  artifacts, RM01 reply headers, and reply payloads; preserves Windows drive
  roots when stripping trailing separators).
- Top-level flags go **before** the subcommand: `--state-dir` (or
  `RIGMESH_STATE_DIR`), `--timeout`, and `--dry-run`.
- Subcommands: `status`, `delegate` (`--target`, optional `--project`,
  `--peer-id`, `--commit`), and `sync plan|push|pull` (`--root`, repeatable
  `--path` for `.dmb`/`.rsc`/`.dmm`/`.json`, optional
  `--expected-manifest-sha256`, `--max-artifact-bytes`).
- Exit codes: `0` success (or `--dry-run` passed), `2` offline/unconfigured/unreachable,
  `3` validation or security refusal, `4` protocol error or remote refusal.
- Offline checks when touching the helper, example config, or docs:

```bash
python3 -m unittest tools/build/test_rigmesh_build_sync.py -v
python3 ./tools/json_verifier.py config/rigmesh.example.json
```

  The unit test uses a simulated loopback `127.0.0.1` mock RM01 server; treat
  live Rigmesh node execution as untested until run on target machines.

## 6. Offline suite and Ready gate

Before marking a PR ready for review, run the offline suites selected by your
branch diff and include `.ci/offline/summary.md` (with its exact-head
`<!-- offline-ci-report v1 -->` block) in the PR body or a comment:

```bash
py -3 scripts/offline_ci.py list        # Linux: python3 scripts/offline_ci.py list
py -3 scripts/offline_ci.py run         # Linux: python3 scripts/offline_ci.py run
```

`.ci/offline/summary.md` is bound to the exact commit `HEAD` and tree SHA;
re-run `py -3 scripts/offline_ci.py run` and refresh the PR body or comment
after every push. The `linters` suite also runs:

```bash
py -3 -B core/tools/storeys/check_storey_lookups.py check --dme tgstation.dme --baseline tools/ci/storey_lookups_baseline.json
```

Trusted maintainers listed in `tools/ci/local_attesters.json` can instead run:

```bash
py -3 scripts/local_ci.py run --all --push   # Linux: python3 scripts/local_ci.py run --all --push
```

See [`docs/local-ci-attestation.md`](../../../docs/local-ci-attestation.md).

## 7. Pull request

Fill `.github/PULL_REQUEST_TEMPLATE.md`: About, Why it's good for the game,
and the `:cl:` changelog block with only the lines that apply (delete the
rest; drop the block for changes players will not notice). Put the commands
you ran and their results under a Verification heading.

## Red CI

Read the failed job's log first. Download failures (BYOND mirror, package
mirrors, 403s from a package host) are infrastructure: say so and re-run
once. Real compile, lint or test failures block.
