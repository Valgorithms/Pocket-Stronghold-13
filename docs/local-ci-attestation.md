# Local CI attestation and Ready gate

Pocket Stronghold 13 mirrors Civ13's offline CI suite, base-trusted local
attestation, and Ready gate architecture. With no valid local attestation,
hosted CI runs as usual.

## Offline suites (`scripts/offline_ci.py`)

`tools/ci/offline_suites.json` maps every `pull_request` workflow job to either
an offline suite or `hosted_only` with a reason (`tests/local_ci/test_offline_ci.py`
enforces full coverage).

```bash
py -3 scripts/offline_ci.py list       # suites and selecting paths (Linux: python3 ...)
py -3 scripts/offline_ci.py coverage   # verify every pull_request job is listed
py -3 scripts/offline_ci.py run        # run suites selected by the branch diff
```

| Suite | Workflow job(s) | What it checks |
| --- | --- | --- |
| `linters` | `ci_suite.yml:run_linters` | `check_filedirs.sh`, `check_changelogs.sh`, `check_grep.sh`, `check_misc.sh`, `dmi.test`, `mapmerge2.dmm_test`, `test_rigmesh_build_sync.py`, `test_gait.py`, `json_verifier.py`, `check_storey_lookups.py`, optional `dreamchecker` |
| `tgui` | `ci_suite.yml:run_tgui` | `tools/build/build --ci lint tgui-test` |
| `dm-compile` | `ci_suite.yml:compile_all_maps`, `test_windows` | Pinned BYOND compile (`dependencies.sh`) |
| `storeys` | (local only) | `tools/build/build --ci storeys` |
| `pages` | `pages.yml:build` | `tools/pages/check.py`, `tools/pages/build.py`, `tools/pages/check.py --built` |
| `local-ci` | `ci_suite.yml:local_ci_tests` | `tests/local_ci/` unit tests |

`run_all_tests` (MySQL + DreamDaemon integration tests and storey build),
`pages.yml:publish`, `changes`, `local-attestation-*`, and `ready-gate.yml:ready`
remain hosted.

A suite or command whose tool is missing on the local machine is recorded as
`skipped` or `partial` and does not fail the offline run; hosted CI still runs
it. `offline_ci.py run` writes `.ci/offline/receipt.json` and
`.ci/offline/summary.md` containing an `<!-- offline-ci-report v1 -->` JSON block
bound to the exact `head` and `tree`.

## Local attestation (`scripts/local_ci.py`)

Trusted maintainers listed in `tools/ci/local_attesters.json` (read strictly
from the PR **base** commit, never the PR head) can run the full offline suite
and attest the pass for an exact commit:

```bash
py -3 scripts/local_ci.py run --all --push     # Linux: python3 scripts/local_ci.py run --all --push
py -3 scripts/local_ci.py attest               # republish an existing receipt
```

`run` requires a clean tree, runs the suites from `tools/ci/offline_suites.json`,
writes `.ci/local/receipt.json` and `.ci/local/summary.md`, and publishes a
commit comment plus a `local-ci/attested` commit status whose description holds
the receipt SHA-256.

When a diff touches CI-control paths (`.github/`, `scripts/local_ci.py`,
`scripts/offline_ci.py`, `tools/ci/`), `run --all` marks the receipt
`hosted_required`: it still publishes `.ci/local/summary.md` for the Ready gate,
and hosted CI runs every job.

## Hosted gates

- `.github/workflows/local-attestation.yml`: reusable `workflow_call` gate that
  checks out `scripts/local_ci.py` and `tools/ci/local_attesters.json` from the
  PR base commit and runs `verify-suite`. Always fails open (`skip=false`) if
  anything is missing, partial, untrusted, or mismatches `head`/`tree`.
- `.github/workflows/ready-gate.yml`: runs on non-draft PRs and checks for either
  a trusted `local-ci/attested` receipt (`run --all`) or an exact-head
  `<!-- offline-ci-report v1 -->` block in the PR body or comments. When missing,
  it emits a `::warning::` annotation and step summary instead of failing CI red
  (`--require` remains available for opt-in strict CLI checks). On a base branch
  that does not yet have `scripts/local_ci.py`, it emits a notice and passes.
- Pushes to `master` and `dev` always run full hosted CI unconditionally.
