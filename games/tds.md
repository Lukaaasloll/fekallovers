# Vesper for Tower Defense Simulator

Pick a card in **Overview** to preview a loadout, then press **Start solo farm**.
This applies the loadout, queue, voting, skip, opening, learning and rematch settings.
Vesper does not buy towers, select paid modifiers or spend tickets.
**Stop farm** switches off the strategy, lobby automation, wave skips and rematches.
Use the semicolon key to hide or restore the window.

## Strategies (one click)

Press **Start solo farm** on Coins or Gems. Vesper picks the first strategy for that goal whose towers
you all own, equips exactly those towers, sets the queue, difficulty and wave skipping, joins, votes the
strategy's maps first and plays its steps (place / upgrade, in order, each when its wave and the money
allow). A strategy whose towers you don't own stays in the list and is skipped. With none playable the
goal's adaptive preset below runs.

| Goal | Strategy (source) | Towers | Queue / map | Ends |
| --- | --- | --- | --- | --- |
| Gems (first) | Ace Pilot gem grind - VexelVee, youtube.com/watch?v=5cZPpRpjkFA (20.12.2026, ~1.1k gems/h, 2.2k with timescale) | Pyromancer, Ace Pilot, Military Base | Hardcore, Outskirts Commune, skip every wave | dies around wave 23 by design |
| Gems (without Ace Pilot / Military Base) | solo farm gems strategy - Biaroslav, youtube.com/watch?v=WHhUpuE7qg8 (Nov 2026, ~2.3k gems/h reported) | Farm, Boomerang, Crook Boss, Minigunner | Hardcore, Wretched Front, skip every wave | plays until the base falls |
| Coins (first) | CARNAGE Fallen - doc 11LQ0D96qKSdHw1R9BVLJcWIcSN-5ptCPjZWNcsKdxuU via CrazRex (6.12.2026, ~6.45k coins/h) | Assassin, Accelerator, Crook Boss, DJ Booth, Commander | Survival Fallen, Simplicity, skip all but 35-37 | plays to the end; Assassins on Strongest, DJ green / purple 16+19 / red 30+, chained Call To Arms, Drop the Beat |
| Coins (without Accelerator) | ASSASSIN Frost Melter - @Lpea42, doc from the same video | Assassin, DJ Booth, Crook Boss, Commander, Turret | Survival Frost, Simplicity, skip only wave 11 | plays to the end; Assassins on Strongest, DJ purple 16 / red 28+, Call To Arms + APC |

A one-map strategy leaves the intermission and queues again when its map isn't among the four offered.
Biaroslav's positions are his placement map fitted onto the path's last two U turns (perspective fit on 6
path corners, under a stud of error). Frost Melter's positions are not calibrated yet (needs a match on Simplicity).

While a strategy runs nothing else decides: no selling, no boss moves, no abilities, no planner
take-over; after its last step it spends nothing more. Towers go on the planner's best spot (or next
to the step's anchor) the first time; the positions of the run that got furthest are saved per
strategy and map and reused, so a map always gets the same setup. The Coins steps follow the
guides' rules; the guides publish no wave-by-wave list.
Strategies live in `games/tds_plans.lua` (`P.strats`).

## Smart loadout

Starting a preset in the lobby checks the current player's inventory and tower bar.
The first role is the opener. Each later role gets its preferred tower or an owned
replacement, up to the available slots (five if the game omits the limit). Active
Golden perks break ties between replacements. Vesper leaves perks and skins alone.
Overview shows the chosen towers, with **G.** for a detected active Golden perk.

Vesper keeps spare towers until a slot is needed. It checks each change against
the equipped list before queuing. If an equip fails and the slot is still empty,
it tries to put the displaced tower back. If a check fails, review the inventory
and press **Start solo farm** again. Stopping leaves completed changes in place.
For Event, wait for **Ready** and enter manually. Starting during a match uses
the current towers until the next lobby. Custom and recorded strategies keep
their own loadouts.

## Solo routes

| Goal | Starting point | Notes |
| --- | --- | --- |
| Coins | Easy, Dead Ahead, Militant | The [community route](https://www.reddit.com/r/TowerDefenseSimulator/comments/1w2zp2w/tds_solo_coins/) is a starting point for the first vote. Previously won maps with a better measured rate take priority. Set any modifiers in game. |
| Gems | Hardcore, Scout, Pyromancer and Engineer | [This wave 22 run](https://tds.wiki/f/701784) reports 69 gems in about five minutes at normal speed. Vesper keeps defending and can replay rewarding losses as well as wins. |
| Event | Krampus Frosthold | Choose the difficulty manually. The [December update](https://tds.wiki/w/V2.24.0) and [solo loadout report](https://tds.wiki/f/703238) informed this preset. The report uses Golden Crook Boss and Golden Pyromancer. The preset also accepts their regular versions. |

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

## Imported strategies

Strategies shared in the "TDS:" script format (TDS:Loadout / Mode / GameInfo / Place / Upgrade / SetOption /
Sell / VoteSkip, "-- [ Wave N ] --" comments) can be saved as text files in
workspace/Pollenix_tds/strats/<name>.txt. They are read as data (never run), keep every recorded spot exactly,
and go before the built-in strategies when you own all their towers (Hardcore = Gems, anything else = Coins).
Modifiers from TDS:GameInfo are not selected in the lobby yet, and a map that is not in the queue's rotation
makes the farm requeue until it is offered.

