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
| `tools/pages/check.py` | Checks the roadmap, the wiki's page list, em dashes and, with `--built`, every link in `_pages/`. |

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

## Publishing

GitHub Pages must be set to **Deploy from a branch**, branch `gh-pages`, folder
`/ (root)` (repository Settings > Pages). The workflow only pushes the branch.
