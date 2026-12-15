# Pollenix — work plan (Bee Swarm Simulator first)

Owner of this list: Claude (autonomous run, 2026-12-10 03:02 Prague). The user is away; the PC, Roblox and the
file bridge are available. Work top to bottom, push to `main` after each finished item, keep the menu/repo English.

## How to work without the user
- Bridge: write `.lua` jobs into `workspace/Pollenix_bridge/` (device_commit_files); results go to files there
  (`log.txt` shows started/finished/ERROR, `status.txt` shows the server). Jobs write their own output files.
- Load exact versions: `getgenv().PollenixBase = ".../fekallovers/<sha>/"` before loading, raw `main` is cached ~5 min.
- After a teleport `boot.lua` restarts the bridge (if `Pollenix_bridge/enabled.txt` exists) and the hub.
- If the bridge is dead: full control → F1 in Roblox → "Execute from clipboard" with
  `loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/boot.lua"))()`.
- Never leave one-shot jobs (teleports!) lying in `Pollenix_bridge/` — they run on the next bridge start.
- Prefer bridge jobs + logs over screenshots; screenshots only to confirm UI.

## 0. Health check (first)
- [x] `status.txt` / `log.txt`: bridge alive, which server (Bee Swarm, PlaceId 1537690962).
- [x] Pollenix loaded: `getgenv().Pollenix` (or the global the loader sets) exists, menu exists, no errors in a job
      that requires each module (`loader.lua` list) and reports load errors.
- [x] Auto Farm runs: pollen rises, converts at the hive (log pollen/capacity/honey every 10 s for 5 min).

## Results so far (03:00-03:45)
- Coconut Crab: its attack is an r=22 warning disk aimed at you (height doesn't help); now dodged, killed, loot swept.
- Tunnel Bear: one hit kills (1000 attack); now kited on the tunnel floor, killed with no damage.
- Commando Chick: cornered the player once; now escapes corners and heals in the air, killed.
- King Beetle / Stump Snail: not off cooldown / not tested.
- Farm: 4 min in Pine Tree Forest, honey +320M, converts fine.
- Quests: crashed on seasonal quests (task description is a function) - fixed, now reads the current task.
- Loops: farm / combat / background loops now restart after an error; Home shows the last error.
- Stickers: hidden-sticker pickup works. Sticker Stack only by donating (deletes the sticker) or tickets: not automated.

## 1. Test + fix what was built on 12-04 but never verified in game
- [x] Bosses (`combat.lua`): which bosses are off cooldown (read the game's timers), fly into the spawner Territory,
      kill, then walk over every token around the death spot. Log each phase; fix stuck states / wrong territory.
- [ ] Memory Match (`memory.lua`): flies to the toy pad, starts with a real E press, solves with mouse clicks,
      remembers flipped faces, hides the menu while solving. Needs full control (real input) — if full control is not
      approved during the autonomous run, leave it for the user and note it.
- [ ] Robo Bear (`robobear.lua`) with Auto Farm off: only if a challenge pass is available; otherwise skip.
- [ ] Planters / Blender / Wind Shrine / quests: one pass each, check logs for errors.

## 2. New: stickers layer
- [x] Find the sticker system in the game (decompile with `universal_decompile.lua` if needed: sticker book,
      sticker stack, hive stickers; remotes for placing/stacking/claiming).
- [x] Features: auto-collect sticker drops, auto put stickers on the stack / hive if that is a free action,
      menu toggles, never spend premium currency.

## 3. Quality
- [x] Error resilience: every loop in `core.lua` wrapped so one error never stops the farm (like TDS loops).
- [x] Status line in the menu shows the current action + last error.
- [x] README: status list matches reality.

## 4. Report
- [x] Short summary for the user in Czech: what works (tested), what was fixed, what is left and why.

## Left for the user / later
- Memory Match: needs real mouse input (full control) - not tested without the user.
- Robo Bear, King Beetle, Stump Snail: not tested (no pass / on cooldown).
- Planters / Blender / Wind Shrine: Blender and Shrine spend items, not run without the user.

## Later (other games in the hub)
- TDS: watch a few auto matches (learning files in `Pollenix_tds/learn/`, boss moves, abilities, webhook).
- SPTS: never tested in game.

## Removed from the menu (no code behind them yet) - candidates to build
Farm Mythic Meteor Showers, Farm Leaves, Farm Boosted Fields (+ field pick),
Auto Triangulate, Farm Fireflies, Farm Badges (+ level / priority), Maintain 100x Blessing,
Face Balloons During Tidal Surge, Farm Totems, Auto Maintain 4X, Auto Badge Claim,
Maintain Cool Breeze When Converting, Avoid Mobs When Entering Fields, Send Graph Webhook,
Hide Task Display, Quest Priority, Dapper Minimum Potential, Field Dice target field,
Sticker Stack methods other than Tickets, Discard Duplicate Stickers, Ignored Stickers.

## Findings for the event features (2026-12-10)
- Leaves and Fireflies are tokens in the game's quests ("Collect Tokens", Tag Leaves / Fireflies); Fireflies only
  at night (move in packs, drop Moon Charms). Token decal ids still unknown - need one seen in workspace.Collectibles.
- Mythic Meteors: ReplicatedStorage.LocalFX.MythicMeteor drops a "Meteor" clone after a delay with a radius;
  "Catch Mythic Meteors" = be inside it when it lands (like coconuts). Likely a coloured warning disk -
  combat.lua already hooks ParticleTools.MakeWarningDisk (hostile = no colour); friendly ones could be caught.
- Badges are awarded by the game (BadgeEvent is server -> client only): no claim needed.

## Auto Progression - next steps
- Hatch owned eggs into empty hive slots / buy Basic Eggs (needs the hatch remote captured; can't test on a full hive).
- Gear upgrades from shops when affordable (needs shop item list + prices).
- Quest tasks the farm can't do (e.g. "Defeat Fire Ants" needs the Ant Challenge) should be skipped when picking the quest field.

## Next (asked for, 2026-12-14)
- [ ] Routes to real endtier (Blue / Red / White Hive): the 67 steps end at the colour's gear. Still missing:
      * "Amulet" step: Star Amulets Bronze -> Silver -> Gold -> Diamond -> Supreme (Supreme needs 40 gifted types),
        Moon Amulet; roll stats for the hive colour (Auto Star Amulet already does the rolling, the route must start it)
      * "Hive" step: level bees by feeding, Royal Jelly rolls for gifted / new gifted types (for the Supreme) and for
        the colour's bees; honey and farmed materials only, never Tickets / Robux
      Test it on the alt (gprim3) as it gets there.
      Done 14.12.: advance.lua (Royal Jelly -> gifted once the Petal Wand is owned, Treats, Star Amulet tiers, Moon Amulet).
      Blue hive guide (user's link, docs 1NmaLoy...): SSA Blue Pollen > Convert Rate > Bee Ability Rate > Pollen >=
      Crit, never without Blue Pollen + Convert Rate (done in amulet.lua); Ant: Crit Chance, Crit Power, Blue Pollen,
      Pollen, +3 Movespeed; King Beetle: Convert Rate + Blue Flower pollen; Moon: Bond from Treats until Lv20, then
      Honey Per Pollen; Shell: 4-5% Pollen; Stick Bug Gold (Blue Pollen) by Lv14, Diamond Lv16; Cog Gold (Blue Pollen +
      Bubble Pollen) by Lv16, Diamond Lv18; nectar Comforting >= Motivating >= Satisfying > Refreshing (done);
      Hydroponic / Heat-Treated / Petal planters early; don't level the hive until 50 slots and placeholders replaced.
      Done 14.12.: amulet offers from bosses / challenges are taken when it's a new kind or a higher tier (advance.lua).
      Done 14.12.: bosses switched on by hive strength (progression BOSS_STAGES), colour conversion after the Supreme.
      Done 14.12.: same-tier offers by the guide's stats (advance.lua WANT); route parks purchases while Item Goals
      collects their materials.
      Still open:
      after the Supreme: convert to one colour (Royal Jelly on bees of the other colours) and roll for Pop Star /
      Scorching Star / Gummy Star; Star Eggs kept until a gifted common, rare, epic and legendary.
- [ ] Amulets: "Roll for 500B (SSA)" - client code has no 500B option (searched all 942 scripts, toys have only the
      10B CostAmount): it must be in the prompt you get standing at the Supreme generator. Look at it with the user.
      Was: - the guaranteed double-passive Supreme Star Amulet roll. Capture how the game
      offers it (generator option / remote args), then let Auto Star Amulet use it. Was removed from the menu
      because it only stopped the roll with "not captured yet"; the user wants it back, working.
- [x] Memory Match "gets stuck": the 01:48 game ran fine (30 s, back to the farm). Each turn costs a chance, also a
      match; clicks before the game booked the turn were ignored and repeated. Now waits for the turn, logs every
      attempt, and a board that did not open without charging honey is retried in 2 min (was 10).

## Evening session plan (written 2026-12-15 08:20, continue when the user's PC is on)
Done 15.12. evening: bot.py watchdog deployed (newest heartbeat of any account); walk exits + trip storms logged to
move_issues<account>.txt; planters + hive-colour nectars switched on by Auto Progression once a reusable planter is
owned (only unlocked fields); Treats bought one at a time for Feed quests (100 honey, price climbs per purchase,
stops over 1,000); Royal Jelly on extra Basic bees (verified: 4 Basics -> Stubborn / Brave / Rad / Hasty); bosses
gated by the median bee level; hive cell info falls back to stats.Honeycomb when the model is streamed out.
15-min health check: no errors.
Later 15.12.: dispensers locked by the Bee Swarm Simulator Club group (user joined the alt -> all 5 used); Rose jump
skipped when JumpPower is too low; quest field sticky / nearest; Basic Sprinkler right after 20 bees in the routes;
bosses gated by their spawner MonsterLevel (King Beetle 7). SSB bot moved to ssb/ + SSB.exe (window, tray, accounts,
per-account watchdog with Chrome profiles), built by .github/workflows/ssb.yml as release ssb-latest.
Open: verify King Beetle once 20 bees + bee level 7; SSB.exe first run on the PC (old start.bat bot must be closed).
Alt gprim3 at 07:24: Blue Hive route step 21/70, 17/20 bees, avg bee level 5.2, 73K honey, field Pine Tree Forest,
no errors. Start: user runs hub + bridge on the alt only (main without the bridge), then `rwatch.lua` + a state job.

1. [ ] Why everything stopped at 07:24:16: Roblox kept running, but the bridge, hub heartbeat and UI all died at the
       same second with no "bridge stopped" and no error in log.txt -> the executor lost the client (Synapse detach /
       crash), not a script error. Done (08:20): the bridge writes `last_words_<name>.txt` + a log line on a
       disconnect message, and `bridge_alive.txt` now carries the player name. Check after the next stop.
2. [ ] SSB watchdog vs. the alt (likely cause of 1.): it read only the main's `heartbeat.json` (stale since 00:35,
       the main runs no Pollenix) and its rejoin kills EVERY Roblox (`taskkill /IM RobloxPlayerBeta.exe`) and opens
       the private link in Chrome. A bot restart resets its 6-try limit -> a few minutes later it kills the running
       alt. Roblox was "not running" at 07:26 and back at 07:27 without Pollenix: fits. Ask the user whether Discord
       got a "Watchdog: restarting Roblox" DM around 07:24.
       Fixed locally (`/mnt/user-data/outputs/bot/bot.py`, deploy to `E:\discord bot\bot.py` + restart the bot):
       the watchdog takes the NEWEST heartbeat of any account (`heartbeat*.json`), acts only when none answers.
3. [ ] Bosses by hive strength: King Beetle at 20 bees / avg level 6 - check it switches on and the alt wins
       (fight on foot behind it). If avg level is the blocker: feed Treats / berries to raise it (advance.lua feeds
       only > 20 Treats now), lower KB to level 5 if the alt can kill it.
4. [ ] NPC story quests: dump active quests + tasks (`qnow.lua` is ready in outputs) for Black / Brown / Mother /
       Panda / Science / Spirit Bear; make sure no quest waits forever on a task the alt can't do yet (Ant
       Challenge, locked fields, bosses not on) - skip / park it like route purchases.
5. [ ] Fields: as bees grow (10 / 15 / 20 / 25 / 35 zones) move to the best open field for the hive colour; check the
       Bamboo / Pine Tree / Stump switch is on time; faster token pickup in the field box.
6. [ ] Route 21 -> 30: Basic Eggs up to 20 bees, then gear (Backpack / Canister / tools) - watch for parked items
       that never get collected (Item Goals sources) and for purchases the route cannot afford for hours.
7. [ ] Later steps as the alt gets there: Spirit Petal -> Petal Wand -> Royal Jelly to gifted, Star Amulets,
       Moon Amulet, boss amulet offers.
8. [ ] With the user: "Roll for 500B (SSA)" at the Supreme generator on the main (see Amulets above).
