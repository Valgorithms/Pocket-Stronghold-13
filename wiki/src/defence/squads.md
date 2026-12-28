# Squads

How to raise squads, give them orders, train them and send them out on missions.

The **Squads** page of the [Fortress window](../fortress/fortress-window.md) shows the fortress's squads and your orders.

The **militia commander** (appointed by the leader; the leader commands while nobody holds it) raises squads: one per title rank, up to ten dwarves each. The commander names a squad, picks its members and captain, and sets its **uniform** from what the commander is wearing.

## Orders

The commander or a squad's captain gives orders:

- **Station**: hold the spot where the one giving the order stands.
- **Call to arms**: every member drops what they are doing and comes to that spot.
- **Train**: practise in the nearest [barracks](#training) until stood down.
- **Patrol**: walk a route round and round. Stand on each spot and press **Add this spot**, two to eight times, then press **Patrol**. The squad gathers at each spot before it goes on, but waits at most 15 seconds for stragglers.
- **Kill**: pick an enemy you can see. The squad hunts it down, wherever it goes, and the order ends when the enemy is down.

Members get an arrow on screen pointing at the spot or the enemy until the order is cleared, and the Squads page shows how far away it is.

AI dwarves in a squad follow orders like players: they pick up loose uniform pieces and a weapon, travel across storeys via stairs and ladders to reach their station, hold it, and fight any enemy they see instead of running. A badly hurt soldier still retreats to a hospital bed.

- **Ranged soldiers**: an AI soldier carrying a bow or crossbow with matching arrows or bolts (in hand, pockets or a quiver) loads, wields and fires at conscious enemies on the same storey within 8 tiles (at least 2 tiles away) with clear line of sight before closing to melee. Loading takes them as long as it takes you, and they stand still for it, so give them time and distance.
- **Civilian alerts**: squad soldiers stay on duty when a [Civilian Alert](../fortress/burrows-alerts.md) calls non-squad civilians into a shelter burrow.

## Training

The leader or the manager marks out a **barracks** on the [Plan](../fortress/fortress-window.md#the-plan), like any other zone. The builder's hammer makes what goes in it, under Decoration: a **training dummy** from 3 planks and 1 cloth, and an **archery target** from 2 planks and 2 cloth.

| Practice | How | Teaches up to |
| --- | --- | --- |
| Sparring | Stand in a barracks, use **Spar** (Character tab) and pick somebody else there, then strike each other | Expert, or your partner's level if that is higher |
| Archery target | Shoot it from at least two tiles away, then pick your arrows up again | Expert |
| Training dummy | Strike it with your weapon, or on harm intent with your fists | Competent |

- Blows in a bout hurt neither of you. A blow you turn aside teaches you too. The bout ends when either of you leaves the barracks, is hurt or uses **Spar** again. Another player is asked first.
- Practice counts once every three seconds, however fast you strike. A real fight teaches much faster.
- Practice keeps a weapon skill from rusting, even when it has nothing more to teach you.
- Dummies and targets work anywhere, but bouts need a barracks.

AI dwarves in a squad ordered to train do the same. Beginners start at a dummy and spar once they are Adequate with their weapon, or sooner when no dummy is free. Archers shoot at a target and fetch their arrows. A soldier with nothing to practise on goes through the blows alone, up to Adequate. They still eat, sleep, pray and visit the tavern, but do no other work until you stand the squad down. You can spar with one of them while its squad trains.

Beds in a barracks are left to the squads: AI dwarves outside them sleep elsewhere.

## Missions

The militia commander can send squads to a site on the world map. Pick one squad or several and what they should do under **Send squads out** on the Squads page. Squads sent together gather, march and fight as one.

| Mission | What the squad does | Where |
| --- | --- | --- |
| Raid | Creeps in and carries off goods | Anywhere |
| Attack | Fights those who come out to meet it and takes more goods. A beaten site leaves the fortress alone until it has recovered | Anywhere |
| Conquer | Beats the whole garrison and [holds the site](#holding-a-site) | Anywhere |
| Burn it down | Beats the whole garrison, takes what it can carry and leaves a ruin | Anywhere |
| Free captives | Creeps in and brings home dwarves who are held there | Where dwarves are held |
| Recover treasure | Creeps in for what [thieves](threats.md#kobold-thieves) stole, or for the site's own treasure | Kobold caves, goblin sites and towers |
| Demand tribute | Stands before the gates and demands goods | Goblins and civilizations |
| Join the garrison | Stays at a site the fortress holds | Sites you hold |

**Who goes.** Dwarves nobody plays, and players who say yes when they are [asked](#marching-along). Holders of a position, the badly wounded and anybody asleep stay home.

**The way.** The soldiers gather at the nearest way off the map, so choose a moment when no attack is on. The journey takes at least three minutes each way, longer for sites further off. Until they are back they do no work and guard nothing. Their rooms are kept for them. Stand the squad down before it has left to call it off.

**Being seen.** Raids, rescues and thefts go unseen or not. Few soldiers with the **Ambushing** skill have the best chance, and they learn it on missions. A squad that is seen has to beat the watch, about a quarter of the guards. If it loses, it flees with nothing.

**The fight.** Weapons, skill, armour and wounds decide it. The window says how the watch, those who come out and the whole garrison compare with your people. To conquer or burn a site the squad fights twice: first those who come out, then the rest inside. Whoever falls may die, be taken captive or be carried home by the others. Kobolds and the dead take no captives. The bodies of the dead come home only if the squad won. Everybody who comes back brings their wounds along, so have beds and [healers](../dwarf/health.md) ready.

**Peace and war.** Attacking a civilization at peace with you means war. So may a raid that is seen, and it always costs their goodwill.

**Tribute.** Goblins who give in hand over goods once and keep the peace for a year. A civilization answers as it does [at the depot](../trade/caravans.md#tribute).

The last five reports stay in the window. A fortress with every dwarf away has not fallen, and squads on their way are saved with it.

## Marching along

If the commander sends out a squad you belong to, you are asked whether you want to march along. Answer in the box or on the Squads page while the squad gathers, and come to the map edge with the others. Without your yes you stay home.

The **March** window shows what happens. If you close it, the button at the top of the screen opens it again.

- **On the road** you choose whether to rest, practise with your weapon or scout. Rest heals your wounds a little, practice teaches you your weapon, and scouting teaches you Ambushing. Something may happen on the way that you can deal with. On the way there you can turn back alone.
- **At the site** you decide at each step what you do: scout ahead or bring up the rear, stand in front or keep back, tend the fallen or look for goods, press on or turn back. The window says what each choice does.
- You have 40 seconds to answer. After that you do what the others do.
- You can be wounded, taken captive or killed like every other soldier.

If you disconnect or the server restarts, your dwarf marches on with the squad, and you have it back when you return.

**Captive.** A squad can free you. You can also try to **slip away** every three minutes. The chance is better with Ambushing and grows with each try, but if they catch you they beat you. You can also give the dwarf up and come back to the fortress as another.

## Holding a site

The soldiers who stay behind after a conquest are its **garrison**, and one of them is its **administrator**. Set how many stay before you send the squad. They leave their squad and no longer count as people of the fortress. Players always come home.

The Squads page lists the sites you hold, with their garrison and the mood of the people there. The commander decides:

| Choice | What happens |
| --- | --- |
| Goods | Once a year goods arrive at the trade depot, or at the map edge if there is none |
| Workers | Once a year one or two people come to live in the fortress. Kobolds and the dead send none |
| Nothing | The people calm down |
| Call home | One soldier leaves the garrison and walks home |
| Give it up | Everybody comes home, and the old owners have the site again |

**Revolt.** A site just taken is uneasy. Sending goods or workers makes the people angrier, and so does a garrison smaller than the window says it takes. A bigger one calms them. Restless people may rise against the garrison.

**The old owners** may march to take the site back. Word comes about 25 minutes before they are there, time enough to send a squad to join the garrison.

A garrison that is beaten loses the site, and whoever can walks home. Some may be dead or captive.

A site you hold or burned down sends no more attackers. The [world map](../getting-started/worlds.md#legends) shows it to every fortress of the lobby.

## Strength

A member wearing the full uniform with a weapon in hand counts double toward the fortress's strength when a civilization weighs a [tribute demand](../trade/caravans.md#tribute).
