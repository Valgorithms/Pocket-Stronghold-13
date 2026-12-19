---
name: ps13-site-and-wiki
description: Update the Pocket Stronghold 13 player wiki, roadmap and website (site/, wiki/, published to gh-pages) when a change is player-facing or builds part of a roadmap goal - which file to edit, the roadmap entry format, and the build and check commands. Use for every PS13 change players will notice, every PR that builds a roadmap goal, and any edit under site/ or wiki/.
---

# PS13 website, roadmap and wiki

The website, roadmap and wiki are built from this repository and published by
`.github/workflows/pages.yml` ("Website and Wiki") to the `gh-pages` branch:
https://valgorithms.github.io/Pocket-Stronghold-13/ (roadmap `/roadmap.html`,
wiki `/wiki/`). [site/README.md](../../../site/README.md) is the full how-to;
read it before a larger edit.

## When a PR must update them

These updates go in the same PR as the change, not later:

- **Wiki**: anything players will notice (a new or changed mechanic, verb,
  window, recipe or rule) updates the matching page under `wiki/src/`. A new
  page is also listed in `wiki/src/SUMMARY.md`, or the check fails. Describe the
  game as it plays now, with no "coming soon" or version notes.
- **Roadmap**: a PR that builds part of a goal in `site/roadmap.json` adds
  itself to that goal's `evidence` and moves `status` to `in_progress` or
  `completed`. A new large goal gets a new entry.
- **Website**: edit `site/pages/*.html` only when the home page's description
  of the game, its links or its sections change.
- Internal changes (refactors, CI, tools, agent skills) need none of these. Say
  "No wiki or roadmap change: not player-facing" in the PR.

If a PR could not do one of them, list it under a "Follow-ups" heading in the
PR body so the merger does it.

## Discord previews

Every page carries a Discord component embed and Open Graph tags, built the
same way as civ13-wiki's (see "Discord link previews" in site/README.md).
`build.py` generates them, so never write them by hand, and keep
`wiki/theme/head.hbs` (its marker is where they go). What you control:

- A wiki page's card is its title and **first paragraph**: start every page
  under `wiki/src/` with one plain sentence saying what it covers.
- A website page's card is its header `title` and `description`.
- `check.py --built` fails on a missing or invalid preview; fix the page, don't
  skip the check.

## Never

- Never edit or push the `gh-pages` branch; the workflow rebuilds it from
  `master`.
- Never commit `_pages/` or `.pages-tools/` (both gitignored).
- No em dashes (use "-"), no credentials, hostnames or private server details.

## Where things live

| Path | What |
| --- | --- |
| `wiki/src/*.md`, `wiki/src/SUMMARY.md` | Wiki pages (mdBook, `wiki/book.toml`) and their page list |
| `site/roadmap.json` | Roadmap goals (schema_version 1) |
| `site/pages/*.html` | Website pages; each starts with a `---` block with `title`, `description`, `nav` |
| `site/layout.html`, `site/site.json`, `site/assets/` | Page frame, site settings and menu, CSS and images |
| `tools/pages/build.py`, `tools/pages/check.py` | Build and check |

## Roadmap entry

```json
{
  "id": "storeys",
  "title": "Storeys instead of z-levels",
  "summary": "One or two sentences for players.",
  "status": "completed",
  "wiki": "fortress/storeys.html",
  "evidence": [
    {"repository": "Valgorithms/Pocket-Stronghold-13", "number": 77, "label": "Storey core", "state": "merged"}
  ]
}
```

`status` is `planned`, `in_progress` or `completed` (a completed goal needs at
least one `merged` PR). `state` is `merged`, `open`, `draft` or `closed`. Add
your own PR as `open` and the merger flips it to `merged`, or add it after the
merge. `wiki` is optional and names the built page (`folder/page.html`).

## Build and check

```bash
python3 tools/pages/build.py            # Windows: py -3 tools/pages/build.py
python3 tools/pages/check.py --built    # roadmap schema, SUMMARY coverage, em dashes, every link and Discord preview
python3 tools/pages/build.py --serve    # preview on http://localhost:8013/
```

`build.py` downloads the mdBook pinned (with its SHA-256) in `dependencies.sh`;
`--site-only` skips the wiki. Report both commands and their results in the PR.
