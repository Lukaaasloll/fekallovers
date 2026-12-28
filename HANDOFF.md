POLLENIX + SSB - HANDOFF (stav k 15.12.2026 22:20)
====================================================
(Cesky: tohle je predavaci popis projektu pro dalsiho AI asistenta, napr. Codex. Posli mu cely soubor.)

Owner: Lukas (Czech, answer in Czech; code, menus, commit messages and repo stay in English).
Repo: https://github.com/Lukaaasloll/fekallovers (branch main, push after every finished change).
Do NOT rewrite git history (the "noreply" contributor stays).


1. WHAT IT IS
-------------
Astra = Roblox script hub, main game Bee Swarm Simulator (BSS, PlaceId 1537690962). Runs in the Synapse Z
executor on the owner's Windows PC. Loader: hub.lua -> loader.lua -> modules (each module = function(req) -> table).
SSB = the owner's Discord bot + desktop app (ssb/ folder), shows/controls every account running Astra.

Key modules:
  core.lua (+ core_guard / core_workers / core_planters / core_memorymatch / core_quests .lua) - farm loop,
      convert, quests, dispensers, planters, Memory Match
  movement.lua  - travel. "Tween" = fly, "Walk" = PathfindingService walk (+ Rose jump, Red Cannon, glider).
                  Flights are STRAIGHT LINES, rocks/hills don't matter (owner, 15 Dec 22:18 - don't add terrain
                  bends or up/across/down). The ONLY exception, like Macroware: a line through the Werewolf /
                  Cave Monster tunnel (box x -150..-25, y 40..118, z -215..-85; spawners WerewolfCave
                  -128,76,-146 and CaveMonster1/2 -58,76,-185/-110) goes first to the front of Mountain Top
                  (20,186,-165), then straight on (Pine Tree / Cactus / Pumpkin <-> Pineapple / Stump / Mountain).
                  Verified by calculation; still watch a real flight on a Tween account. Always on, no switch.
                  M.rec() keeps the last 40 trip lines; problems are written to
                  Pollenix_bridge/move_issues<_account>.txt
  combat.lua    - bosses and mobs (always flies). mine(m): a monster is ours if its Target ObjectValue is us;
                  untargeted ones must match OUR spawner (its MonsterLevel, our MonsterTimes cooldown) - other
                  players (HONZE2222, the main) share the server. On-foot fights (King Beetle, Commando, Mondo)
                  write a black box to Pollenix_bridge/fight_<boss><_account>.txt when they end.
  progression.lua - Auto Progression: best unlocked field for the hive colour, quest givers per bee stage,
                  bosses switched on when median bee level >= the boss spawner's MonsterLevel (King Beetle 7),
                  nectar planters once a reusable planter is owned
  advance.lua   - hive/amulets: Royal Jelly on extra Basic bees, gifted rolling only after the Petal Wand,
                  Treats > 20 to the lowest bee, Supreme Star Amulet, Moon Amulet, boss amulet offers
  route.lua + routes/*.json - gear routes (Blue/Red/White Hive). Purchases short of items get "parked" while
                  Item Goals collects. Basic Sprinkler now right after 20 bees.
  itemgoals.lua, amulet.lua, hive.lua (cellInfo falls back to stats.Honeycomb), sessionstats.lua (heartbeat
                  + stats log), webhook.lua, ui.lua (menu; hidden menu = status pill in Roblox's top bar right after its
                  menu/chat/mic buttons - edge read from CoreGui.TopBarApp, 220 px fallback, draggable, position
                  saved in flags pillX/pillY; animated: grows from a circle, cells glow while farming, breathing dot,
                  text fades in, honey counts up), config.lua
  bridge.lua    - file bridge (see 3.)


2. ACCOUNTS
-----------
Main: AbsoluteLucky (UserId 271936084). Current test alt: JustLukas_cz12.
Earlier Auto Progression observations below refer to the former alt gprim3.
Settings per account: workspace\Astra_acct_<name>.json. getgenv().AstraAcctTag = "" for main,
"_<name>" for others; stats/heartbeat files are tagged the same way (heartbeat.json = main,
heartbeat_JustLukas_cz12.json = alt). Every heartbeat has "name".
Club membership was confirmed for gprim3 only (needed for Treat/Honey/Berry/Coconut dispensers).


3. HOW TO WORK ON THE PC (bridge)
---------------------------------
Folder: C:\Users\imluk\AppData\Local\Synapse Z\workspace\Pollenix_bridge
- Any .lua dropped there runs inside the game (bridge.lua polls it every 1 s, deletes it, logs start/finish
  or ERROR to log.txt). Jobs write their results to files there (writefile("Pollenix_bridge/x.txt", ...)).
- bridge_alive.txt = "<time>  <player>" every 10 s. last_words_<name>.txt = last disconnect message.
- Target the account subfolder (AbsoluteLucky or JustLukas_cz12) and check LocalPlayer.Name in the job.
  Jobs in the shared folder run on whichever client picks them up first.
- Useful in jobs: getgenv().Astra (core), getgenv().AstraMods.<module> (hive, route, progression,
  advance, movement, combat, config, state, actions...), require(game.ReplicatedStorage.ClientStatCache):Get()
- Reload a pushed commit (exact version, raw main is cached ~5 min):
    getgenv().AstraBase = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/<40-char sha>/"
    loadstring(game:HttpGet(getgenv().AstraBase .. "hub.lua"))()
- Never leave one-shot jobs (teleports etc.) in the folder.
- SSB commands to one account without the bridge: write ssb_cmd_<name>.json = {"id","cmd","arg"};
  answer in ssb_res_<id>.json (cmds: status, farm, stats).
Start scripts by hand (no autoexec - do NOT touch the Synapse autoexec folder):
    loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/bridge.lua"))()
    loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/hub.lua"))()

Static checks used before every push (Lua 5.1 parser luaparse via node, Luau += and continue rewritten):
    sed 's/\([A-Za-z_.]*\) *\([-+*/]\)= */\1 = \1 \2 /g; s/; continue end/ end/' file.lua > /tmp/x && node check.js /tmp/x
Luau limit: max 200 locals in one function (ui.lua main chunk is at ~104).


4. RULES (from the owner - keep them)
-------------------------------------
- Never spend Star Treats or Robux. Tickets are opt-in only (16 Dec): Item Goals > Spend Tickets.
  "Buy items with Tickets" covers missing Magic Beans, Stingers and Gumdrops. Blender speed-up is separate.
  Both default off and share Keep Tickets (0-5000, default 500). Use tests/tickets.luau to check purchases without spending.
- No PvP cheats, no key-system or chat-filter bypass, no anti-cheat work (AoTR), never auto-answer AoTR's
  "still playing" check. No code from cracked/leaked hubs, no devirtualizing paid scripts.
- Don't read E:\discord bot\settings.txt (bot token). Don't touch the Synapse autoexec folder.
- Game design decisions: mixed hive until mid game; Royal Jelly gifted-rolling only after the Petal Wand
  (Spirit Bear petal quests); extra Basic bees DO get Royal Jelly; gifted bees not forced early; alt uses Walk;
  badges claimed automatically; in a mob field: jump and keep distance from live mobs, then collect their tokens.
- In-game reconnect into a PRIVATE server is impossible (TeleportToPlaceInstance fails); only the SSB
  watchdog can rejoin (opens the private link in Chrome).


5. STATE OF THE ALT (gprim3) at 22:59
-------------------------------------
Blue Hive step 26/70, 20/25 bees, median level 6, Walk. Basic Sprinkler and Honey Dipper equipped.
Propeller Hat is parked for materials. Item Goals prioritizes fruit over incidental Moon Charms.
Repeated deaths on Cactus Field coincided with a live Vicious Bee. Core.farmField skips affected fields
until the bee has been absent for eight seconds. Verify the next natural encounter after the simulated test.
All 5 group dispensers used remotely (they work from anywhere; Glue Dispenser locked).
Treat shop price climbs per Treat ever bought (100, 200, ... 1,200 now): feed quests buy max 5% honey / 15 min.
JumpPower 55 on the alt = 7.9 studs: the Rose platform jump (needs 13) is skipped automatically.


6. OPEN TASKS
-------------
- Watch King Beetle switch on (20 bees + median level 7) and the first fight on the alt (fight on foot behind it).
- Early Walk conversions from Sunflower and Pine Tree held 0.76 and 0.31 studs from the pad centre
  until empty. The previous Pumpkin run drifted to 9.32 studs. Check the next natural full-bag run.
- Pine Tree mantises stalled 43-44 studs away. Walking closer and then jumping in place worked on both
  (Polar Bear quest 1/8 -> 3/8). Verify the automatic approach after the next respawn.
- Planters: enable only when owned. Check the actual item price. Plastic listed honey, Magic Beans and
  Soft Wax on the alt. Never spend Tickets, Star Treats or Robux, including as recipe ingredients.
- Later route steps on the alt: Spirit Petal -> Petal Wand -> Royal Jelly gifted rolling, Star Amulets, Moon Amulet.
- With the owner: "Roll for 500B (SSA)" at the Supreme generator on the main (prompt not captured yet).
- TODO.md in the repo has the full history and notes.


7. SSB (Discord bot + SSB.exe)
------------------------------
Source: ssb/ (bot.py = discord.py bot, statmonitor.py = StatMonitor PNG, ssb_app.py = WebView2 window
(ui.html: loading screen, Accounts cards, live StatMonitor every 10 s, Settings, Log; mini.html: small
always-on-top card shown on minimize / "Mini" button / tray) with tray icon and self-update, ssb_tk.py = plain
Tk fallback). pywebview js_api: keep non-method attributes private (_name) - a Window object on the API broke
every call once. document.hidden is unreliable in WebView2 (use Api.visible()).
Build: GitHub Actions .github/workflows/ssb.yml on every push to ssb/** -> PyInstaller onefile on
windows-latest -> release "ssb-latest" (SSB.exe). The app's Update button downloads it as SSB_update.exe and
swaps it in on restart (build id = commit sha in the release notes).
On the PC: E:\discord bot\ = SSB.exe + settings.txt (token, owner id - never read it) + notify.json (config:
watchdog, private link, accounts {name: watch, chrome_profile, link}).
Discord: /astra accounts | account | status/farm/stats/rejoin/report with account: ...
Watchdog: all accounts silent -> restart Roblox + rejoin; one account silent -> alert, and rejoin it via its own
Chrome profile if set.


8. PRIORITIES FOR THE NEXT ASSISTANT (in this order)
----------------------------------------------------
1) In-game checks (15 Dec, 22:29 update):
   - King Beetle on the alt once it has 20 bees and median bee level 7 (progression status says what's missing);
     first fight: fights on foot behind it, loot pickup, amulet offer handling (advance.lua bossOffers).
   - gprim3 reached Blue Hive step 24. Verified Basic Sprinkler equipped and placed on Pumpkin and Sunflower.
   - Quest stayed on Pumpkin after combat and switched to Sunflower after the Pumpkin tasks. Nearest-field
     selection passed an isolated test using live field positions. See section 6 for conversion follow-up.
   - Top-bar pill position and pulse verified. Click and drag passed simulated input only.
   - Pine Tree -> Pineapple now clears the Sticker Printer ledge in a live map calculation. Still verify
     an actual flight on the Tween account. Leave gprim3 on Walk.
2) Stability:
   - move_issues_<account>.txt: any "trip storm" / "walk cancelled" -> find who restarts trips (seen once:
     a new trip every 0.5 s at the Rose wall, cause not found).
   - Executor detach / disconnect: last_words_<name>.txt. SSB now checks every heartbeat before an automatic
     global restart. Run python -m unittest -v test_watchdog from ssb/ for isolated tests. Still verify
     per-account rejoin via Chrome with 2+ live accounts.
3) Progression from mid to end game (each step: test on the alt when it gets there):
   - 25 bees: Bucko quests (blue) / Riley (red), Commando Chick; 35 bees: Spirit Bear petals -> Petal Wand,
     Tunnel Bear, then Royal Jelly gifted rolling; Star Amulets Bronze..Supreme by gifted types (Supreme =
     40 types + 10B), Moon Amulet, Coconut Crab (40 bees / lvl 11), Stump Snail after the Supreme.
   - Ant Challenge quests are skipped (pass not bought); planters only when owned (Ticket items are never bought).
   - Recheck the 45 Blue Hive purchase prices and ingredient sources when the route changes. Nectar vials
     require manual use of the Nectar Condenser. The hint is not an automated collection step.
4) Efficiency on the alt: measure Travel separately from Combat in new StatMonitor logs. The earlier
   ~17% was Other, including fights, and some travel to the hive counted as Convert.
   ideas: do quest pollen in the best field when the quest allows any field, fewer far trips, boosters/dispensers
   already used remotely.
5) Main account with the owner: "Roll for 500B (SSA)" at the Supreme generator (prompt not captured yet).
6) SSB.exe: test the Update button, mini window, per-account rejoin; keep pywebview API attributes private.
Always: Czech replies, no premium currency, push + reload after each change, static checks before push.

- Home header: Start + "Stop all" button (= Stop Everything; turns red and reads "Resume" while stopped). The old "Idle" label and the Stop Everything row on Home are gone. Feature switches (Auto Planters etc.) still run on their own without Start; Stop all is the way to make the script do nothing.
- Home: the "Session details" block (Last error, Kills this session) moved into the folded Diagnostics panel.
- King Beetle on foot (combat.lua kite): keeps rr+18..rr+30 (it dashes ~32 studs at 156 studs/s and hits for 40). Going "behind" a boss now orbits round it 35 degrees at a time just outside its reach instead of walking straight through (both alt deaths 16.12 19:53 / 20:00 were that).

## Astra redesign (16.12 evening)
- Visible brand is now **Astra** (full name AstraMacro; on screen only "Astra" + the VM mark). Internal names stay Astra (getgenv().Astra, AstraSID, ScreenGui "Astra", config keys, files, repo).
- `astra.lua`: colours, `V.asset(name)` (downloads assets/astra/*.png|jpg from the repo into workspace/Astra_assets/astra1/ and shows them with getcustomasset; nil -> frame fallbacks), `V.mark()` (VM in 4 layers ml/mr/v/spark), `V.glow()`.
- `intro.lua`: "Shooting stars" loading in a menu-sized window (1060x686, NOT full screen - user asked). Real progress from loader STEPS (warm messages, user asked for "od srdicka" texts), Ready only on success, error text + Close on failure, Skip intro leaves a small status chip (load continues). One RenderStepped, fixed star pool, 3 pooled meteors, everything destroyed at the end / on re-inject.
- `ui.lua` shell: 1060x686 window, nav 198 (Overview; AUTOMATION Auto Farm/Progression/Quests/Hive/Combat; MANAGE Inventory/Tools; Settings + profile at the bottom; anonymous name respected), header search (Ctrl+K, Enter, Up/Down, Esc; indexes pages, groups, sections, settings), minimise or close -> a round 44 px VM button next to Roblox's mic (dot = farming; click opens, drag moves, spot saved in pillX/pillY); the ů/; key toggles open <-> button. Narrow screens: burger + overlay nav.
- Old tabs live on as groups: TAB_TARGET/GROUP_TITLE in ui.lua (Planters/Blender/Stickers/Items -> Inventory, Teleports/Miscellaneous/Server Hop + Diagnostics (folded, bottom) -> Tools, Amulets -> Hive, Webhook/Config -> Settings).
- Overview: hero (illustration, state FARMING/TRAVELLING/FIGHTING/CONVERTING/BUSY/PAUSED/STOPPED, field + reason from Core.targetReason, Pause/Resume farm = Core.toggle, Stop all), metrics (honey, honey/hour from gains over 10 min, backpack; sparklines from 10 s samples), route card (parses Route.status), item goal card (`Goals.requirements` - new read-only helper in itemgoals.lua), quick controls; below: Session stats, Boss timers.
- Toasts bottom right (`toast(title, body, kind)`, also exported as ui.toast): Windy Favor (read from ClientStatCache WindShrine.WindyFavor), Check What's Missing ("Missing 1 Oil"...), codes, debug info, session reset.
- Theme: only Astra (the theme picker was removed on request; Cfg.flags.theme is forced to "Astra").

- King Beetle: at <45 % HP it now leaves the fight (skip 100 s, boss HP is kept) and heals while farming, instead of walking away on foot (got pinned at the lair wall, 16.12 20:32).
- Dropdowns with more than 10 values (Item Goals item list...) open with a 'Type to search...' box; Enter picks the first match; spaces ignored ("tropical drink" finds TropicalDrink).

## Astra Hub (the SSB app, 16.12 evening)
- Visible name of SSB.exe is now **Astra Hub** (window title, tray "Open Astra Hub", exe icon ssb/astra.ico, intro). Technical names unchanged: ssb/, SSB.exe, release tag ssb-latest, settings.txt, notify.json, bot commands.
- ssb/ui.html: intro (canvas shooting stars, VM assembles; progress = real start-up: page -> accounts read -> Discord connecting -> online; no token -> straight to Settings; Skip only hides the picture), nav Accounts / Watchdog / Settings, bot card (live name + avatar, Start/Stop, Restart). Accounts: banner "Honey across online accounts" (sum of numeric honey of ONLINE accounts only, dash if none), filters All/Online/Offline + search, 3/2/1-column cards (portrait, state incl. Disconnected, honey, farm switch (off-line disabled), watchdog chip, Status (opens page), Rejoin (confirm by name), ... menu), Recent activity -> View log (Esc / Accounts back). Account page: Overview (honey, earned 1 h -> chart, bees (dash - not in the data), session status from the game's status lines asked once on open, connection: heartbeat, watchdog, Chrome profile, server type), StatMonitor (interactive SVG chart from statmonitor.summary(), 1/3/6/12/24 h, refresh, Save PNG = the old PNG, 10 s refresh only while visible, late answers for another account/window are dropped), Activity (log lines naming the account, filters, Clear view), Settings (watchdog, Chrome profile, own link + remove, hide). Alt+Left/Right = previous/next account (keeps tab + hours). Global "Restart Roblox for all" only in the ... menu and Watchdog page, with its own confirm. Hidden accounts can be restored in Settings.
- ssb/mini.html: 300x210, VM + Astra Hub, bot avatar/name/state, account rows (portrait, Farming/Idle/Offline, honey); click a row = open that account's page in the big window (Api.open_account -> window.hubOpenAccount).
- ssb_app.py: Identity (bot display name + display_avatar URL from ssb.bot.user, re-fetched via bot.fetch_user about once a minute off the UI thread; keeps last known on failure; a different bot id resets), RobloxAvatars (thumbnails.roblox.com batched by user id, 1 h cache, initials when offline), Api.state adds honeyN/userId/ageS/botName/botAvatar/botId/hasToken/hidden, new account_detail / account_status / stat_data / avatars / unhide / open_account; with_art() inlines astra_sky.svg + astra_mark.svg (bundled with --add-data) as data URLs.
- statmonitor.summary(): the numbers behind render() for the chart (same window, _earnings, _times).
- Tests: ssb/test_hub.py (identity swap/rename/missing/other id, avatars cache/offline, 0/1/3 accounts + long name + unknown honey, disconnected vs farm, single Rejoin, chart answer keyed by account/window, summary maths). python -m unittest discover -v in ssb/ = 27 OK.
- Bridge: one per account (getgenv key AstraBridge_<name>); jobs in Pollenix_bridge/<AccountName>/ run only in that account, root jobs in whichever bridge takes them first; log lines carry [name]; the loader starts the bridge in any account where enabled.txt exists and none runs (the alt never had one).
- Astra Hub Activity: real per-account events (online / offline / disconnected, farm on / off) recorded from the heartbeats every 5 s into events_hub.json next to the exe (Activity class), merged with log lines naming the account. Fixed: #view carried data-tab / data-acc attributes, so every click on the account page matched [data-tab] - filters, hours, Edit, All events did nothing.

## 16.12 late evening
- The app exe is now **AstraHub.exe** (PyInstaller --name AstraHub). The ssb-latest release ships AstraHub.exe AND an identical SSB.exe, so old copies still find their update. check_update prefers the astrahub.exe asset. Downloads go to AstraHub_next_<t>.exe. At start, waiting updates (AstraHub_next*/SSB_next*/SSB_update.exe) that are not newer than the running exe are DELETED (no downgrades). A copy running under any other name (SSB.exe, a *_next_* file) moves itself to AstraHub.exe. Autostart file is AstraHub.cmd (the old SSB.cmd is removed when settings are saved). Tk fallback strings say Astra Hub. E:\discord bot now has AstraHub.exe (build 4074080).
- Sliders: the number is a TextBox - click, type, Enter (clamped to min..max, rounded).
- Mini VM button: no +4 offset (the user's screenshot showed it 4 px below Roblox's buttons). Saved spots reset once via pillV=3.
- Combat loot (grabLoot dropsOnly): after a mob field / boss body kill only item tokens (tokens.lua T.items) that exist within 3 s of the start are picked up. Bee ability tokens kept the character running round the field for the whole 40-60 s. Mob-field loot is capped at 20 s.
- Walk follower: the nearest waypoint is chosen by flat distance plus a penalty when it is more than 7 studs above/below us. The two blue ramps up to Pineapple Patch (Map.Ground.Wedge x199-212 going +z, then x212-249 going -z, jump between them at z~40) overlap, so from the lower ramp the upper ramp's waypoints were "nearest" and we walked into its side wall (move_issues: stuck at 211,31,15 aiming at 216,48,17).
- Walk follower hops (short tween) onto a JUMP waypoint that is more than 2.5 studs up within 5 studs, and onto a climb (next point more than 4 up within 3 flat studs, i.e. ladders), once per waypoint. Verified 21:52: the Pineapple ramp gap was crossed in 1 s ("hop the climb ... 10.5 up"). The physics jump took off too early at WalkSpeed 60.
- A fresh plan may start up to 26 studs away for the first 4 s (the pathfinder snaps the start; at x47 z164 both re-plans gave up at once).
- Farm clearMobs (a field mob during the pattern) walks to ~10 studs from the mob, jumping, and gives up after 25 s (then 60 s without waiting). It used to stand wherever it was for up to 60 s (main stood in the Pineapple corner behind the big pineapple).
- Reloads now go to BOTH account folders (Pollenix_bridge/AbsoluteLucky and /gprim3); the alt's bridge runs since 21:47.

## Fireflies and Item Goals (16 Dec)
- Auto Farm > Catch Fireflies flies directly to NPCBees.Firefly at night, even in Walk mode.
  Item Goals also requests it while short of Moon Charms (including nested recipes), without changing
  the saved switch. Look at Item Goals for the missing amount. Stay in the landing field
  between swarms, prioritise Moon Charms and switch fields on the next landing. Resume at dawn.
- Optional purchases use tickets.lua. Buy items with Tickets checks Magic Beans, Stingers and Gumdrops
  in that order. The reserve slider and Blender cap also accept keyboard input. Earlier separate item
  switches do not enable the combined option.
- mobspacing.lua keeps field jumps away from nearby mobs in Auto Farm and Mob Kill. It considers
  other mobs and the field edges. Test with luau tests/fireflies.luau tests/moon_goals.luau tests/tickets.luau tests/mobspacing.luau.

## Auto Dig and drops during normal farming
- dig.lua sends the existing collect action once per dig and plays the character's ToolSlashAnim
  through its Animator. No mouse input, menu hit testing or input hooks. Collection also works
  while the character rig is loading. Test with luau tests/dig.luau.
- mobloot.lua records new collectibles during the Auto Farm mob wait, even for quest fields with
  Mob Kill switched off. Tokens have no source tag. Only chase item icons seen near a kill within
  its drop window. Keep separate positions and times for multiple mobs. Test with luau tests/mobloot.luau.

## Combat flights
- Selected bosses use Move.flyDirect with exact root positions and linear motion, even on Walk accounts.
  Ordinary farm travel still uses its own routing. Coconut Crab alone gets a waypoint on the outer Wind
  Shrine stage, on the Spirit Bear side, before the high approach over Coconut Field. Stay inside the
  territory ceiling. Re-entering from inside the field does not repeat the shrine trip.
- Tunnel Bear follows a high line inside TunnelBearTunnel (root Y=25, ceiling Y=28.4 to 29.3).
  Add horizontal separation when the vertical distance alone is insufficient. Test with luau tests/bossflight.luau.

## 22.12 Bee Swarm Tasks page
- Bee Swarm menu: new Tasks page (task manager) + running tasks under the minimised button (Cfg.flags.miniTasks). Not tested in game yet.
- 23.12: Astra is Bee Swarm only now. Removed Tower Defense Simulator, Super Power Training Simulator, Attack on Titan Revolution and the universal menu (games/*.lua, games/lib_ui.lua); the hub loads nothing in other games. Kept: the universal dev tools (universal_scan/capture/decompile, inject_watch) used for BSS research, and ssb/ (Astra Hub). Earlier note: Tower Defense Simulator support removed at the user's request (games/tds*.lua, tests, hub entry, boot.lua guard). Old code is in git history before this commit.

## 24.12 Astra Hub: Roblox reader watchdog (ssb/robloxwatch.py)
- The Hub watches every Roblox window itself, Astra not needed: account = userid from the game's log
  (%LOCALAPPDATA%\Roblox\logs, "Report game_join_loadtime ... userid:"), log file per process via psutil open_files
  (fallback: launch time in the file name), "not responding" = IsHungAppWindow, "lost connection" = log disconnect line
  with no join after it.
- One account frozen 90 s / disconnected 60 s / closed while other Roblox windows run 30 s -> taskkill that PID and open
  the private server link in that account's Chrome profile (rejoin_account). Fresh Roblox gets 4 min to load,
  10 min between rejoins, 3 tries then gives up (reset once it runs fine). After a rejoin the new Roblox must log in as
  that account (log userid); another account = "wrong_account" DM, no more rejoins for it. All windows closed at once = closed by
  the user, no rejoin. Needs: watchdog on, private link saved, Chrome profile per account.
- While the reader runs, the heartbeat watchdogs (watchdog_loop / account_watch_loop) stand down (manual trigger file stays).
- Tests: python -m unittest test_robloxwatch test_watchdog test_hub (in ssb/).
- 24.12: after Launch / rejoin through a dedicated Astra profile, the Hub closes that profile's Chrome (WM_CLOSE, then
  terminate after 10 s) once the account's NEW Roblox (started after the launch) is in game. Own Chrome profiles are
  never touched. Login keeps its window. Test: test_chromeclose.py.
- 25.12: reader also rejoins an account whose game log shows "not enough memory" (Lua out of memory after hours in one
  instance; seen on user 3100200970 in TDS after 3-7 h). PC-wide memory pressure is gone since the page file went to 16-32 GB.

## 25.12 TDS Christmas ornament collector (tds_ornaments.lua + tds_load.lua; removed 25.12 evening, RESTORED 26.12 at the user's request)
- Server sends RemoteEvent ("ItemPickup","Spawn", id, pos, replicator, landPos, ...), then ("ItemPickup","Pickup", id) when the
  character stands next to it, then "Despawn". No client->server call: the character must walk there.
- Script walks (raycast straight line, else PathfindingService; jumps / sidesteps when stuck), chains drops, walks back home
  after 6 s idle. Status line shows real ornaments gained this match (Christmas Incident counter) and total. Re-queues itself
  on teleport (waits for LocalPlayer). Log: workspace/Astra_ornaments_log.txt. v9 test: 16/16 drops picked, +206 in 2.5 min.
- Workspace.Camera "Ornament" MeshParts are only the pickup animation (spawn at the player when collected).

## 26.12 Hub-started Chrome could not start Roblox (ssb/cleanlaunch.py)
- Symptom: Join opened Chrome, site showed "Roblox is now loading", Chrome logged "Launched external handler for
  'roblox-player:'", but Roblox exited before writing a log. Same link from Chrome/Opera started by hand worked,
  and Win+R roblox-player: worked. (Earlier the same night a third-party anticheat also blocked every Roblox start.)
- Cause: Chrome started by the Hub inherits the Hub's process: packaged-app environment (_MEI/_PYI/WEBVIEW2 keys,
  PATH with the _MEI temp dir), the Hub's job object, and admin rights if the Hub runs elevated; Roblox inherits it.
- Fix: cleanlaunch.launch() starts Chrome with the user's fresh environment (CreateEnvironmentBlock, fallback filtered
  os.environ), breaks away from the job when allowed, and when the Hub is elevated uses Explorer's token
  (CreateProcessWithTokenW). Used by open_roblox() and the legacy rejoin(). Tests: test_cleanlaunch.py.
- A Chrome window already open for a Astra profile keeps the old environment: close those once after updating.

## 26.12 Hub follows the game: TDS look + TDS numbers (tds_stats.lua, ssb/tdsstats.py)
- User asked: Hub recognises the game per account; BSS keeps the old look, TDS gets its own look and numbers
  (coins, gems, current match, wins/losses, event + level, hourly earnings). Theme follows the OPENED account; other
  games keep the normal look (user: "Jen BSS a TDS").
- Game: reader marks ROBLOX_STATE[...]["tds"] (universe 1176784616 / lobby place 3260590327). ssb_app.game_info()
  -> per account "gameKey" ("tds" | "bss" | "") + "tds" summary in state() and account_detail(); LAST_GAME keeps the
  last known game for offline accounts.
- In-game: tds_stats.lua (read-only) writes Pollenix_bridge/tds_<Name>.json every 5 s: coins, gems, level, xp,
  xpNeed (rewards GUI), triumphs/loses (lifetime counters on the player), other numeric player values + attributes
  (tickets, event currency), Nights attrs (Christmas2026 = nights), match: State.Mode/Difficulty/Map/Wave/Health/
  Timer, GUI "wave x / y", Cash, workspace.Triumph, game-over screen. Re-queues itself with queue_on_teleport.
  Loader: loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/tds_stats.lua"))()
  TDS data found with workspace/Astra_tds_scan.lua (match scan 26.12 03:46).
- Hub: tdsstats.Tracker keeps tds_hist_<Name>.json (26 h of 1-min samples + last 200 matches keyed by match JobId).
  Hourly = sum of increases in the last 60 min (spending ignored; >= 5 min of data). Wins/losses = deltas of
  Triumphs/Loses. Match result = counter delta, else game-over screen + workspace.Triumph.
- UI: [data-theme=tds] (gunmetal + hazard orange) on the account page of a TDS account; TDS cards on the grid
  (coins/gems per hour, wave or lobby); TDS tabs = Overview/Activity/Settings; hero line "N in TDS · +X coins / h".
  Without the script the TDS page shows the loader line with a Copy button.

## 26.12 Hub account named differently from its Roblox user (KryStof = krystof_29)
- Symptom: KryStof card said "Awaiting first connection" while it was in game; the reader keyed it as "krystof_29"
  (lookup_username of the log's userid), so card, watchdog and rejoin did not reach the Hub account "KryStof".
- Fix: bot.link_launched_accounts(): when the Hub launched an account's Chrome (CHROME_OPENED) and exactly one new
  Roblox user that matches no Hub account starts after it, that user is linked: cfg accounts[name].user_id and
  .roblox_name (saved). watched_names maps user_id / roblox_name -> Hub name. game_info reads tds_<roblox_name>.json.
- Needs one Launch/Rejoin of that account from the updated Hub to learn the link.

## 26.12 Ornaments in the Hub (tds_ornaments.lua v16 -> orn_<Name>.json)
- Collector writes Pollenix_bridge/orn_<Name>.json (total from the "Christmas Incident" counter, startTotal, got,
  missed, job, t) on every status change and every 15 s. tdsstats.read_orn/merge_orn put "ornaments" into the TDS
  snapshot (or a small "_ornOnly" one when tds_stats.lua is not running); Tracker counts ornaments like coins:
  ornamentsH / ornamentsDay / ornamentsMatch. Card row "Ornaments +x/h total", 4th number on the TDS page, hero
  "+x ornaments / h". KryStof linked: user_id 354659043, roblox_name krystof_29 (checked in notify.json).

## 26.12 Beesmas 2026 (beesmas.lua, core_quests.lua, hive.lua/advance.lua) - tested on AbsoluteLucky
- Beesmas reached the main game 25.12. Scanned live: Snowflake = normal token (Collectibles "C", FrontDecal
  6087969886) falling into fields, 4-8 on the map at once. Machines = workspace.Toys[name] with QuestName (the
  "<NPC>Xmas26" quest that unlocks it), Cooldown/CooldownReal, Platform; last use = stats.ToyTimes[name]. Gift Boxes
  need stats.Eggs.Xmas2026Tracker >= N ("Help N Characters Decorate") and open once. Inventory: Eggs.Snowflake,
  Eggs.GingerbreadBear (start at 0 this year; old ones are AgedGingerbreadBear).
- Quests: doBeesmas() (own 30 s loop, flag beesmasquests, default on) takes every "...Xmas26" quest with a future
  Before Deadline and the Bee Bear 2026 chain (BeeBear26_1, _2, _3: NPC "Bee Bear 2026"), hands in what
  CanComplete says is done. doStory still skips event quests (old seasons stay in Active). questWantedName lets the
  farm work on their tasks. Verified: all 15 Xmas26 quests became active.
- Farm loop diversion after fireflies: Beesmas.next(canDivert, safeField) / Beesmas.step. Snowflakes (flag
  snowflakes, default on): ONLY in the field being farmed (Beesmas.home = Core.farmField() result) and only while
  standing in it - never a trip for one (owner 26.12; whole-map chasing gave +4 in 2 min and no honey, a 160-stud
  radius walked field to field). Machines (flag beesmasToys): Gingerbread House (tried every 15 min, it bakes by
  play time), Stockings, Beesmas Feast, Samovar, Onett's Lid Art, Honeyday Candles, Snow Machine - go to the
  Platform, ToyEvent, sweep tokens within 45 studs for 12 s. Not used on purpose: Snowbear (boss), Gummy Beacon /
  Robo Party Cake / Festive Nymphs (start events), Galentines Shrine. Gift Boxes flag beesmasBoxes.
  Use order: ToyEvent from where we stand first, walk to the Platform only if that didn't register; the
  Gingerbread House is never walked to (play-time cooldown, HONZE2222 got stuck under its platform every 15 min).
  Tokens are swept only after Feast / Samovar / Lid Art / Candles / Stockings.
  UI: Field Events > Beesmas (4 toggles + status line); Tasks card has a Beesmas row; the card is draggable
  (tasksX/tasksY, right-click resets).
- Quest fields: with Auto Quest OFF the Beesmas quests alone steer the farm field (questWantedName returns only
  Beesmas there; the task loop runs when beesmasquests is on). Auto Quest on = as before plus Beesmas.
  "Use a Royal Jelly" tasks are NOT automated (it would reroll a bee) - left for the owner.
  Field choice = easiest first (owner 26.12): QuestPlan.cost(desc, task, progress) = what's left (pollen/goo/honey
  as is, a token/petal/monster = 50,000), QuestPlan.choose prefers the field whose smallest task is smallest (after
  the preferred Bee Bear 2026 / Quest NPC tasks; count/current/distance only break ties). Tasks farming can't finish
  never pick a field (UNFARMABLE in core_quests: hive combo, anomalies, lobs, deliver, catalog, stickers, challenge
  "complete N quests"...) - easiest-first otherwise chose "Discover the Goo Unit Hive Combo" and a Robo Bear task.
  Quest-driven switches (on while a task needs them, off after, via questOn): Vicious Bee -> vicious, Wild Windy
  Bee -> windy, Fireflies -> fireflies, Puffshrooms -> puffshrooms (and "Pop N Puffshrooms in <field>" picks the
  field). "Collect N Pollen with the <collector>" equips that collector if owned (Core.questTool), the previous one
  goes back when no such task is left. Auto Quest OFF + Beesmas Quests on: Collect Pollen / Defeat Monsters / Farm
  Blooms / Collect Goo count as on for the (Beesmas-only) task list (qt() in core_quests; HONZE2222 had them all
  off). Rogue Vicious Bee (combat.visitVicious, 27.12): it waits dormant under
  workspace.Particles.WTs.WaitingThorn (seen in Pepper Patch, paused "Vicious Bee (Lvl 12)" model right above) and
  wakes only when a player steps on the thorn. With Auto Vicious on (also switched on by "Defeat N Vicious Bees"),
  the combat loop goes to the thorn (walks on Walk accounts), stands on it up to 8 s until the bee targets us, then
  fights it. Level = the paused model's, else the field's max (Clover 3 ... Pepper 12) vs Min/Max Level; skips a
  field the hive can't enter. It also spawned in daytime, so no night-only field steering. Not done: cannons x25, sticker hand-ins, Jelly Bean sharing, Star Jelly
  donation, Rocket Launcher damage, anomalies, combos, lobs.
- Combat travel (27.12, owner): on a Walk account the trip TO a boss spawner (generic bosses, Mondo) and to a mob
  field walks (Move.walkFor = tweenTo past the combat blocker; the walk uses the Red Cannon / glider for far or high
  places), then the last studs the exact way (flyBoss/flyTo). In-fight moves, Crab, Tunnel Bear, Commando and loot
  pickup still fly. Tween accounts unchanged.
- Royal Jelly works only at your own hive now: Hive.nearHive() guards the Bee Selector roll and advance.rollJelly
  (which now also runs every 5 s while at the hive, i.e. during converts).
- Hidden Gingerbread pickups: not found as objects in workspace (maybe already taken on the main). Anomalies and
  runes (Bamboo Shoots, Sunflower Beams, Rose Bud Brambles; Rune* / *AnomalyEvent remotes) are NOT done yet.
- Test: luau tests/beesmas.luau

- 27.12 19:40 Vicious Bee: fought ON FOOT (`viciousFight`): runs a circle in its field, skips points within 9 studs of a fresh `Particles.Thorn` spike or a warning disk, leaves under 25 % HP (15 min skip), tooStrong still applies. Hovering over it did 0 damage (bees only hit what attacks you). `visitVicious` now walks to the floor 10 studs before the WaitingThorn (`floorAt` ignores Particles), drops all flight (`releaseFlight`) and walks across the thorn - before, it flew over it and never woke it.
- 27.12 20:55 Coconut Crab: once landed on the platform, `crabTokens` walks to tokens at platform height within 30 studs, inside the field box and off warning disks (toggle "Collect tokens on the crab platform", flag crabTokens, default on). Before, it stood still at the centre until the kill.
## Movement cleanup follow-up

- Tween noclip now saves each body part's original CanCollide value and restores it on arrival, failure, Stop, or a character change. Parts added while flying are included; originally non-colliding parts stay non-colliding.
- Each flight owns a separate noclip lease. Stop clears the old leases and advances the travel generation, so a late completion cannot release a replacement flight's collision state or resume after Stop/Resume.
- Switching noclip off mid-flight restores collision on the next Stepped event and still releases the frame connection when travel finishes. Flights reject completion against a replaced character.
- Offline checks: `luau tests/tweencleanup.luau tests/walkwaypoint.luau tests/walkstairs.luau tests/bossflight.luau`. This follow-up has not been tested in a live game.

## Astra update

- Public branding and Lua globals now use Astra; the menu, intro, desktop UI and native release use the new hollow ribbon star. `vesper.lua` delegates to `astra.lua`; old console names remain aliases. Persistent bridge/dump/main-account paths keep their old names so the desktop hub and executor still share existing data.
- Config migrates each account's saved settings to Astra_acct_<name>.json once; existing Astra settings win. Legacy presets, dedicated Chrome profiles, startup entries and updater asset names remain compatible.
- Added opt-in ordered farm activities and token priorities, current-player-speed tween segments, a bounded local console and an optional session/bag/FPS/ping tracker. Custom activity ordering does not replace Ant/Robo collection behavior.
- Reference loader inspection stopped at an inaccessible astragum.com target; no reference code was executed. No competitor telemetry or new reporting endpoint was added.
- The supplied feature list is audited in BSS_FEATURE_REVIEW.md. Sparkling-flower quests, anomaly/rune automation and full seasonal parity remain incomplete. Offline regression coverage does not establish current live-game compatibility.

## Astra visual refresh: existing layout retained

- Window/sidebar dimensions, tab order, card arrangement and control names remain unchanged. The update changes colors, decorative artwork, visual transitions and loading-screen presentation.
- The supplied video was inspected in the browser. The observed Astra treatment is charcoal glass panels, a thin lavender border, a hollow four-point ribbon star and small white particles. This treatment replaces the earlier unshipped cosmic interpretation.
- The logo was refined from the video reference using built-in image generation and is recreated artwork, not the original source asset. A single transparent PNG avoids seams; the layered intro API stays compatible. Desktop PNG, SVG wrapper and ICO use the same mark. Native GUI/tray fallbacks remain simple hollow outlines.
- Native background stars replace the old texture sheet. Only six stars animate; hidden windows and Save CPU pause them, and GUI destruction releases them.
- Loading dims the full viewport and reveals the selected star above a bright centered Astra name. Both share a slow 1.15-second reversing opacity pulse. Cached loads retain a two-second reveal; longer loads only add the normal exit fade. Descriptive module labels, Skip, failed-load Close, monotonic progress and successful-only 100% remain supported. Skip hides the dim immediately, and every repeating tween stops on exit, error or reload.
- Cache is Astra_assets/astra5. The first generated ribbon-star variant is the user-selected logo. Focused offline checks: tests/astra.luau and tests/intro.luau. Browser-rendered previews use sample values and are not captures of a live Roblox session.

## Passive startup and Memory Match hints

- The owner recording showed movement at 40–75% loading. Module constructors previously spawned saved automation immediately. The loader now gives nonvisual modules a local task facade backed by startup.lua, holding spawn/defer/delay work until initialization succeeds and the splash has fully closed. It does not replace the global scheduler or affect other scripts.
- The main GUI stays disabled during loading, service input handlers reject loading/stale sessions, SSB requests are held, and the optional bridge starts after readiness. Skip cannot release workers early. Initialization/reveal failures cancel queued work; reinjection cancels the previous queue and stops its Memory Match annotations.
- The intro completion callback follows GUI destruction. Offline integration covers success, Skip, partial module failure, absent intro, supersession during loading/before reveal, and reveal failure.
- Memory Match has independent observed-card hints, enabled with Tools > Auto Memory Match > Remember Revealed Cards. A face is stored only when it is visibly face-up, then rendered as a click-through thumbnail on the closed card. This supports manual play and auto-solving without using input simulation, modifying the game card, or exposing unturned cards.
- memory_hints.lua isolates state per board/tile and resets when a new round replenishes chances. Disabling the helper, closing a board or reloading removes annotations. The passive helper remains available during Stop Everything. Board icons preserve image atlas coordinates and tint.
- Focused checks: tests/startup.luau, tests/intro.luau, tests/memory_hints.luau, tests/memory_overlay.luau and tests/test_loader.py. The new behavior has offline coverage; it has not been re-tested in the live game.
