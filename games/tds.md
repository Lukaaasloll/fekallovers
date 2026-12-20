# Vesper for Tower Defense Simulator

Pick a card in **Overview** to preview a loadout, then press **Start solo farm**.
This applies the queue, voting, skip, opening, learning and rematch settings. It uses
the equipped towers. It does not equip towers, select paid modifiers or buy tickets.
**Stop farm** switches off the strategy, lobby automation, wave skips and rematches.
Use the semicolon key to hide or restore the window.

## Solo routes

| Goal | Starting point | Notes |
| --- | --- | --- |
| Coins | Easy, Dead Ahead, Militant | The [community route](https://www.reddit.com/r/TowerDefenseSimulator/comments/1w2zp2w/tds_solo_coins/) is a starting point for the first vote. Previously won maps with a better measured rate take priority. Set any modifiers in game. |
| Gems | Hardcore, Scout, Pyromancer and Engineer | [This wave 22 run](https://tds.wiki/f/701784) reports 69 gems in about five minutes at normal speed. Vesper keeps defending and can replay rewarding losses as well as wins. |
| Event | Krampus Frosthold | Enter the event and choose the difficulty manually. The [December update](https://tds.wiki/w/V2.24.0) and [solo loadout report](https://tds.wiki/f/703238) informed this preset. The report uses Golden Crook Boss and Golden Pyromancer. The preset favors the corresponding equipped towers and does not change skins. |

These are adaptive presets. The planner uses its own placements and upgrades.
For example, [WikiaColors' Easy modifier run](https://www.youtube.com/watch?v=lU2MH6EfcHM)
reports about 1,100 coins in 7.5 minutes at normal speed. That extrapolates to
8,800 per hour before queue and loading time. It is a separate benchmark.

**Overview** measures net balance change since the session started, including time
between games. A dash means no value is available. Reset the session after switching
goals for a clean comparison. **Session** shows the best individual game rates
from saved runs, without queue time. Changing balances outside the match affects
the measurements.

## Placement

The planner searches ground or cliff positions in four passes with a final step of
0.01 studs. It scores positions by path coverage, keeps supports near damage towers
and records the resulting horizontal pivot alongside the build surface height.
A learned replay tries its saved position first, then a nearby legal position and
finally a new ranked location. A manual recording stops on a blocked position
to avoid changing the rest of the layout. Search step size does not guarantee
server placement accuracy.
