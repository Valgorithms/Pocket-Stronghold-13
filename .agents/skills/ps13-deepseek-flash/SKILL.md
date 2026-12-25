---
name: ps13-deepseek-flash
description: Start here when you are DeepSeek V4.1 Flash (for example in Freebuff) working on Pocket Stronghold 13 - which tasks to take or hand back, a separate worktree, how to load the other skills, the checks and the PR handoff. Use at the start of every PS13 task run on that model.
---

# Working on Pocket Stronghold 13 as DeepSeek V4.1 Flash

The maintainer uses DeepSeek V4.1 Flash for small, well-defined jobs; Claude
reviews and merges its pull requests. [AGENTS.md](../../../AGENTS.md) still
applies in full.

## Take it or hand it back

Take: questions about the code, a bug fix in one or two files with a known
cause, typos and player text, a unit test for existing behavior, running the
checks and reporting them.

Hand back, changing nothing, when the job needs: a new mechanic or system,
storey engine changes, maps, art, sprites or UI layout, database schema,
`dependencies.sh` pins, live servers, or merging. Say in two or three
sentences what was asked, what you found (file and line) and why you stopped.

## Work in your own worktree

Never edit, switch branches or pull in the maintainer's checkout
(`D:\GitHub\Pocket-Stronghold-13`). From Git Bash:

```bash
cd /d/GitHub/Pocket-Stronghold-13
git fetch origin master
git worktree add -b deepseek/<short-topic> ../.worktrees/ps13-<short-topic> origin/master
```

Open that worktree as the project so `AGENTS.md` and `.agents/skills` load.

## Load the other skills

Your client may run a skill only as `/name`. Open and read in full
[ps13-pr-preflight](../ps13-pr-preflight/SKILL.md) before pushing, and
[ps13-storey-code](../ps13-storey-code/SKILL.md) for anything that finds,
moves or places things on the map, and
[ps13-site-and-wiki](../ps13-site-and-wiki/SKILL.md) for any change players
will notice: it updates the wiki and roadmap in the same PR.

## Rules that are easy to miss

- This is /tg/station code: find each proc, var, define and type path with
  `git grep -n` before using it, and copy how nearby code does the same thing.
- Keep tab indentation; a wrong indent changes DM code's meaning.
- Use the storey helpers, never plain turf checks, on the storey map; filter
  `range()`, `orange()`, `view()`, `oview()` and `viewers()` with
  `same_storey()` or `within_reach()`, and use `storey_locate()` /
  `storey_walkable()` instead of bare `locate() in T` or `T.density`.
- Never trust client `params`/`href_list` for prices, type paths, list indices,
  decals, colors or permissions; never leak `contents` with `contents.Cut()` /
  `LAZYCLEARLIST(contents)`; always check `S.use()` return values and
  revalidate state after `do_after()`, `use_tool()`, `input()`, `tgui_alert()`
  and `tgui_input_list()`.
- Never claim a check passed that you did not run; paste the last lines of its
  output into the PR. Use `py -3`, never bare `python`, on Windows.

## Hand off

Commit with a plain message ending in `Assisted-by: DeepSeek V4.1 Flash`,
push your `deepseek/<short-topic>` branch and open a PR whose body starts with
`Written with DeepSeek V4.1 Flash; needs review before merge.` Say which wiki
page and roadmap goal the PR updated, or list them under "Follow-ups". Never merge,
approve or close a PR. Remove the worktree when done:
`git -C /d/GitHub/Pocket-Stronghold-13 worktree remove ../.worktrees/ps13-<short-topic>`.
