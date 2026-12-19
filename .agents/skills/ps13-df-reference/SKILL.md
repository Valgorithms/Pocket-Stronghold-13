---
name: ps13-df-reference
description: Look up Dwarf Fortress behavior for Pocket Stronghold 13 design and porting work - the DF wiki MediaWiki API one page at a time, DFHack as a second reference, where PS13's porting notes live, and what not to copy. Use when designing or checking a mechanic against Dwarf Fortress.
---

# Dwarf Fortress as the reference

## Reading the DF wiki

The wiki's web pages block automated readers and dumps are not allowed. Read
one page at a time through its MediaWiki API:

```
https://dwarffortresswiki.org/api.php?action=parse&page=<Title>&prop=wikitext&format=json&formatversion=2
```

Replace spaces in the title with `_`. Pages without a prefix describe the
current game (for example `Strange_mood`); `DF2014:` pages describe the older
0.47 release. Follow `#REDIRECT` lines to the target page. Follow links by reading the next
page the same way. If a request returns 403, retry once with a plain
`User-Agent` header (a generic client name, no personal details).

## DFHack

[DFHack](https://github.com/DFHack/dfhack) is a second reference for data
layouts and labor logic (`df-structures`, `autolabor`, `labormanager`). Read it
to understand how DF works; do not port its code.

## Where PS13 keeps the results

`docs/porting/` holds one design note per DF system (needs, personality,
work orders, work details, justice, syndromes, cave adaptation, skill rust and
quality, bonds and grudges) and `df-gameplay-roadmap.md`. Update the matching
note when a design changes, and cite the DF wiki pages you used.

## Rules

- Rebuild mechanics in DM from the described behavior; never copy DF's text,
  art or data files.
- PS13 has a full NPC economy (traders, caravans, prices), unlike Civ13.
- Storey rules in AGENTS.md apply to every new mechanic on the storey map.
