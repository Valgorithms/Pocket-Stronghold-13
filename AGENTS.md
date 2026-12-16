# Pocket Stronghold 13 - Agent guide

Pocket Stronghold 13 is a /tg/station-based BYOND game, downstream of
Dwarf Fortress 13. Sources enter through `tgstation.dme`.

## Toolchain pins

`dependencies.sh` is the only place that names tool versions: BYOND
(`BYOND_MAJOR`.`BYOND_MINOR`), rust-g, DFLib, Bun, Node, SpacemanDMM and the
byond-devtools commit that builds the storey maps. CI and
the build scripts read it, so a version change is one edit there.

## Storey maps

`_maps/map_files/Fortress/*.dmm` are authored in z-levels (caves under the surface, sky over
it). `tools/build/build storeys` (part of the default build) folds each into a one-level
`*.storeys.dmm` with byond-devtools' `storeys --profile ps13`: cave levels become rock storeys
(undug rock is no object), sky levels storeys over the surface. The output is gitignored and
`tools/deploy.sh` ships it with `_maps`. Never commit or hand-edit it; change the authored map.
Pieces are `/obj/structure/storey/*` (`dwarfs/code/modules/storeys/`).

## CI

`.github/workflows/ci_suite.yml` runs on every pull request (any base branch),
on pushes to `master` and `dev`, and by hand from the Actions tab. A new push to
a pull request cancels that pull request's older run. Its jobs:

| Job | What it checks |
| --- | --- |
| Run Linters | file paths in the .dme, changelogs, map greps, tgui lint and tests, DMI and map-merge tests, DreamChecker (`SpacemanDMM.toml`) |
| Compile Maps | `-DALL_MAPS` compile on the pinned BYOND |
| Integration Tests | compiles with `-DCIBUILDING`, boots `_maps/df_small.json` with a MySQL schema and runs every `/datum/unit_test`, then builds the storey maps (`tools/build/build storeys`) |
| Windows Build | `tools/build/build -Werror` on Windows |

Third-party actions are pinned to full commit SHAs with the version in a
comment. Bump the SHA and the comment together.

## Before pushing

- Compile: `tools/build/build dm` (or `BUILD.cmd` on Windows). Zero errors and
  zero warnings; the Windows job builds with `-Werror`.
- A new mechanic gets a `/datum/unit_test` in `code/modules/unit_tests/`,
  included from `_unit_tests.dm`, so Integration Tests runs it.
- Lint with DreamChecker when you touch DM code.
- Report the commands you ran and their results in the PR.
