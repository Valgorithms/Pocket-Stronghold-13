---
name: ps13-wiki-maintenance
description: Keep the Pocket Stronghold 13 player wiki (wiki/src/ and wiki/src/SUMMARY.md) synchronized with the live game whenever a PR changes player-visible fortress or adventure mechanics, TGUIs, burrows/alerts, squads/justice/health/stress, 2.5D tilted view, Discord/browser play, or verbs.
---

# PS13 wiki maintenance

The live player wiki lives in `wiki/` (mdBook, `wiki/book.toml`) and publishes
from `master` via `.github/workflows/pages.yml` to
`https://valgorithms.github.io/Pocket-Stronghold-13/wiki/`. Keep `wiki/src/`
synchronized with the live game in the same PR as every player-facing change.
For `site/roadmap.json` or website HTML edits, also see
[`ps13-site-and-wiki`](../ps13-site-and-wiki/SKILL.md).

## Trigger: when to update `wiki/`

Update the relevant `wiki/src/` page(s) and `wiki/src/SUMMARY.md` **in the same
PR** whenever a change affects any player-visible behavior, including:

- Fortress or adventure mode mechanics, embark flow, worlds, seasons, food,
  stockpiles, taverns, temples, storeys, mechanisms, minecarts, or animals
- TGUIs, HUD panels, windows, menus, or player verbs
- Burrows, alerts, fortress overview, job board, work orders, work details, or
  dwarf AI controls
- Squads, raids, sieges, megabeasts, justice, health/healing, skills/quality,
  needs/focus, stress/moods, relationships, or caravans/trade
- 2.5D tilted view, camera controls, Discord play, or browser play

Internal-only changes (refactors, CI, build tools, agent skills) do not require
a wiki edit; state in the PR that no player-facing wiki update is needed.

## Where each topic lives

| Game area | `wiki/src/` page |
| --- | --- |
| Start, lobby, worlds, embark, adventure | `getting-started/how-to-play.md`, `lobby.md`, `worlds.md`, `embark.md`, `adventure.md` |
| 2.5D tilted view, camera, Discord/browser play | `getting-started/camera-and-discord.md` |
| Titles, wealth, migrants, positions, mayor | `fortress/titles-wealth.md`, `positions.md` |
| The Fortress window and its Plan | `fortress/fortress-window.md` |
| Burrows, alerts | `fortress/burrows-alerts.md` |
| Job board, work orders, work details, dwarf AI | `fortress/job-board.md`, `work-details.md` |
| Stockpiles, taverns, temples, seasons, food | `fortress/stockpiles.md`, `seasons-food.md` |
| Storeys, mechanisms, minecarts, animals | `fortress/storeys.md`, `mechanisms.md`, `animals.md` |
| Skills, quality, needs, focus, stress, moods | `dwarf/skills-quality.md`, `needs-focus.md`, `stress-moods.md` |
| Relationships, health, healing | `dwarf/relationships.md`, `health.md` |
| Squads, raids, sieges, beasts, justice, trade | `defence/squads.md`, `threats.md`, `justice.md`, `trade/caravans.md` |

Every new `.md` page under `wiki/src/` must be linked in `wiki/src/SUMMARY.md`
(`tools/pages/check.py` fails on unlisted or missing pages).

## Grounding and style rules

- **Verify against live code and PRs**: Check actual DM/TGUI source files and
  merged PRs before writing or updating wiki text. Never guess verb names,
  button labels, hotkeys, thresholds, or mechanics.
- **Describe the live game**: Write in plain present tense for how the game
  plays now. Do not add "coming soon", future plans, or changelog/version notes.
- **Preserve the first `<p>` for Discord link previews**: `tools/pages/build.py`
  generates Open Graph tags and Discord component embeds from each page's title
  and first paragraph. Start every `wiki/src/*.md` page with a single concise,
  plain-text opening paragraph right after the `#` heading. Keep
  `wiki/theme/head.hbs` intact and never hand-write preview metadata.
- **Strict no-em-dash rule**: Never use em dashes (`U+2014`); write `-`
  instead. `tools/pages/check.py` fails on any em dash under `site/` or
  `wiki/src/`.
- **Zero-external-preprocessor mdBook**: `wiki/book.toml` uses plain mdBook
  (`create-missing = false`, `smart-punctuation = false`) with no external
  preprocessors. Stick to standard Markdown supported directly by mdBook.
- **Clean boundaries**: Never edit or push `gh-pages`, never commit `_pages/`
  or `.pages-tools/` (both gitignored), and never include credentials,
  hostnames, or private server details.

## Local verification

Run from the repository root (on Linux/macOS replace `py -3` with `python3`):

```bash
py -3 tools/pages/check.py
py -3 tools/pages/build.py
py -3 tools/pages/check.py --built
py -3 scripts/offline_ci.py run --allow-sparse
```

- `tools/pages/check.py` validates `site/roadmap.json`, `wiki/src/SUMMARY.md`
  coverage, and the no-em-dash rule on sources.
- `tools/pages/build.py` builds `_pages/` (downloading the pinned mdBook from
  `dependencies.sh` if needed) and injects Discord link previews.
- `tools/pages/check.py --built` checks every relative link, image, and Discord
  preview in `_pages/`.
- `scripts/offline_ci.py run --allow-sparse` runs the offline CI suite for your
  commit and writes `.ci/offline/summary.md` (with the exact-head
  `<!-- offline-ci-report v1 -->` block for the PR body or comment). Re-run it
  after every push so the report matches `HEAD`.
