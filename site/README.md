# Website and wiki

Pocket Stronghold 13's public website and player wiki are built from this
repository and served by GitHub Pages from the `gh-pages` branch:

- Website: https://valgorithms.github.io/Pocket-Stronghold-13/
- Roadmap: https://valgorithms.github.io/Pocket-Stronghold-13/roadmap.html
- Wiki: https://valgorithms.github.io/Pocket-Stronghold-13/wiki/

Never edit `gh-pages` by hand. `.github/workflows/pages.yml` rebuilds it from
`master` whenever `site/`, `wiki/`, `tools/pages/` or `dependencies.sh` change,
and checks every pull request that touches them.

## Where things live

| Path | What |
| --- | --- |
| `site/pages/*.html` | Website pages. Each starts with a `---` block giving `title`, `description` and `nav` (the menu entry it highlights). |
| `site/layout.html` | The page frame (header, menu, footer) every page is placed in. |
| `site/site.json` | Site title, Pages base URL, GitHub and Discord links, menu entries. |
| `site/roadmap.json` | The roadmap; `site/pages/roadmap.html` renders it where it says `{{roadmap}}`. |
| `site/assets/` | CSS and images, copied as they are. |
| `wiki/book.toml`, `wiki/theme/` | mdBook settings and the wiki's extra CSS. |
| `wiki/src/` | Wiki pages in Markdown. Every page is listed in `wiki/src/SUMMARY.md`. |
| `tools/pages/build.py` | Builds `_pages/` (gitignored). Downloads the mdBook pinned in `dependencies.sh` into `.pages-tools/`. |
| `tools/pages/check.py` | Checks the roadmap, the wiki's page list, em dashes and, with `--built`, every link and every Discord preview in `_pages/`. |
| `tools/pages/previews.py`, `tools/pages/check_preview.py` | Discord link previews (below) and their validator, the same as civ13-wiki's. |
| `wiki/theme/head.hbs` | Puts the preview marker in every wiki page's head; keep it. |

## Build and check

```
python3 tools/pages/build.py            # Windows: py -3 tools/pages/build.py
python3 tools/pages/check.py --built
python3 tools/pages/build.py --serve    # preview on http://localhost:8013/
```

## When to update

- **Wiki**: a merged change players will notice (a new mechanic, verb, window,
  recipe or rule, or a changed one) updates the matching page under `wiki/src/`,
  or adds one and lists it in `SUMMARY.md`. Describe the game as it plays now.
- **Roadmap**: a merged pull request that builds part of a roadmap goal is added
  to that goal's `evidence` in `site/roadmap.json` (`state` `merged`), and the
  goal's `status` moves to `in_progress` or `completed`. A new large goal gets a
  new entry. `wiki` names the guide page (`folder/page.html`) when there is one.
- **Website**: change `site/pages/` only for what the home page says about the
  game, links or new sections.

## Roadmap entries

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

`status` is `planned`, `in_progress` or `completed` (shown as "Built"); a
completed goal needs at least one merged pull request. `state` is `merged`,
`open`, `draft` or `closed`.

## Discord link previews

Like civ13-wiki, every page carries a canonical link, Open Graph and Twitter
tags and an inline Discord component embed (`<script id="discord:component-embed"
type="application/json">`), so a link posted in Discord unfolds into a card: the
page title, its summary, the pickaxe image and buttons to the page and the
Discord. `build.py` makes them; nothing is written by hand:

- A website page's card uses its header `title` and `description`.
- A wiki page's card uses its title and its **first paragraph**, so open every
  wiki page with a plain sentence that says what the page covers (not a table,
  list or image).
- The payload stays within Discord's limits (3,000 bytes, URLs up to 512), which
  `check.py --built` enforces with `check_preview.py`. It does not prove how the
  Discord client draws the card.

## Publishing

GitHub Pages must be set to **Deploy from a branch**, branch `gh-pages`, folder
`/ (root)` (repository Settings > Pages). The workflow only pushes the branch.
