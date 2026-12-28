# Porting Dwarf Fortress weather

Rain, snow, day and night, and seasons that show. Sources, read through the wiki's API: `Weather`, `Calendar`.

## What PS13 had

A calendar of play time with four seasons, ice on the water and snow on the grass in a cold winter
(`fortress/calendar.dm`), and full daylight at every hour. Places in Adventure Mode had a day of their own
(`adventure/adventure_day.dm`).

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| Rain and snow by climate and season | A dry spell, then a chance of rain by season and the site's rainfall (`fortress/weather.dm`) |
| Snow falls instead of rain in the cold | In winter, where winter freezes the water |
| Rain washes blood and other spills away | The same, and the blood off people |
| Dwarves in the rain or snow get a small unhappy thought | The same for everybody, played or not |
| Trees blossom, turn and lose their leaves | Apple trees do; pines carry snow (`tools/sprites/create_seasons.py`) |
| The full moon has fixed dates | The first night of each season |

## What it changes

- Dwarf Fortress shows no nights in a fortress. Here a day is 15 minutes of play, 4 of them night.
- Rain waters tilled fields and puts out fires.
- The sun makes nobody sick at night.

## What it leaves out

- Rain that fills pools.
- Fog on land that is not evil. The fogs and rains of evil land are in [df-evil-lands.md](df-evil-lands.md).
- Freezing to death, and heat.
- Working hours by the time of day. Dwarves sleep when they are tired, as before.
