# Editing the Wiki

This wiki is part of the game's repository, in the `wiki/` folder of [Valgorithms/Pocket-Stronghold-13](https://github.com/Valgorithms/Pocket-Stronghold-13). Every page has an edit button that opens it on GitHub.

- Pages are Markdown files under `wiki/src/`. A new page must be listed in `wiki/src/SUMMARY.md`.
- Describe the game as it plays now, in plain words. Use "-" rather than long dashes.
- Build and check locally from the repository root:

```
python3 tools/pages/build.py --serve
python3 tools/pages/check.py --built
```

On Windows use `py -3` instead of `python3`. The site is rebuilt and published automatically when a change reaches `master`.
