# Worlds and the World Designer

How the world every fortress stands in is made, what its history tells, and how a host designs a new one.

## The world

All fortresses of a lobby share one world. It has mountains, seas, rivers and volcanoes, up to five kinds of peoples with their towns and halls, necromancer towers and the lairs of named beasts. Open the **World** page of the [Fortress Menu](lobby.md) to see it; the layer buttons show its biomes, elevation, rainfall, temperature, savagery, evil and civilizations.

## Legends

A world is lived in before you arrive. Peoples found settlements and sack each other's, beasts raid towns and heroes slay them, and scholars raise towers. The **Legends** tab beside the map lists these events by year, and a tile's panel tells what happened near it.

Dark squares are **ruins**: settlements that were razed and never rebuilt. A slain beast's lair is grey. Light blue squares are sites a fortress [conquered and holds](../defence/squads.md#holding-a-site). Sites that squads burn down become ruins too.

## What the land changes for a fortress

- A **volcano** tile has an open crater with lava on the surface, so you can work with magma from the first day.
- The world's settings decide how many caverns lie under you, how open and wet they are, whether there is a magma sea, and how much ore the rock holds.
- On **evil** land the rain and the fog do harm and the dead get up again (see [Evil Lands](../defence/evil-lands.md)).
- On hot land the water doesn't freeze in winter and crops keep growing (see [Seasons and Food](../fortress/seasons-food.md)).
- The world sets how many embark points a party may spend (see [Embarking](embark.md)).

## The World Designer

Hosts open it from the **Hosting** page of the Fortress Menu.

| Page | What it does |
| --- | --- |
| Simple | World size, years of history, civilizations, sites, beasts, savagery and minerals, each with a few levels |
| Every setting | The range and variance of each kind of land, poles, seas, peaks, volcanoes, rivers, caverns, minerals, peoples and threats |
| Presets | Ten built-in worlds, a region and an island in each size, and any you keep yourself |
| world_gen.txt | Paste a parameter set from Dwarf Fortress, or write yours out in the same form |

Sizes run from Pocket (17x17 tiles) to Large (257x257). A width and height of any number between can be set on the **Every setting** page, which also has a search line.

**Make a world** makes one from the settings and shows its map and legends. A seed that breaks one of your settings, such as too few volcanoes, is rejected and the next one is tried; the window lists why. Nothing changes for players yet.

**Use this world** puts it in play. New embarks go there. Fortresses founded in an earlier world keep their own land and can still be played.

A seed with the same settings always makes the same world, so a seed and a preset are enough to share one.
