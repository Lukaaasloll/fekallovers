# Astra Hub

The hub loads the Astra macro for Bee Swarm Simulator. Other games load nothing.

## Run it (in your executor)
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/hub.lua"))()
```
Press the key **right of L** (`ů` on a Czech layout / Semicolon on US) to hide or show the menu.

To unload the current Astra or older Pollenix session before loading an update:
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/unload.lua"))()
```
This invalidates the session, cancels pending startup, stops the exposed farm/combat/travel workers and bridge, and removes the menu, splash and remembered-card annotations. Saved settings and executor auto-exec/teleport queues remain intact. Very old builds can leave callbacks or cosmetic changes without a cleanup handle; rejoin once if those persist. Auto-exec or a queued teleport loader can load the hub again in a new session.

### Astra update

The menu, splash screen, desktop hub and release assets now use Astra and a hollow four-point ribbon star. Existing account settings, preset files, browser profiles and bridge data remain compatible. Older `Pollenix*` console names remain aliases for the new `Astra*` names.

The Astra visual refresh preserves the existing 896 x 570 menu, 183-pixel sidebar, tab order, cards and controls. Its charcoal glass panels, thin lavender rim, hollow white/lilac ribbon star and subtle white particles follow the visual treatment observed in the supplied Astra showcase. The opening and selection transitions are cosmetic. Native background twinkles pause when hidden or when Save CPU is enabled. On injection, the loading screen darkens the full game background and reveals the selected star above a bright Astra name. They pulse gently together while the real loading status appears below. Cached loads retain a two-second reveal; Skip removes the dim immediately. Only successful completion reaches 100%, and completion, Close or reload removes the overlay.

- **Auto Farm > Priorities:** enable a custom activity order (including Duped Tokens), then select activities and use Add / Earlier / Later / Remove. Their individual Gathering switches still control whether they run. Missing activities follow the custom entries in their normal order. Ant Challenge and Robo Bear keep their existing collection behavior.
- **Priority Tokens:** choose and order recognized tokens for nearby in-field detours. The menu shows the actual catalog size; it does not claim support for 126 tokens. With custom priorities disabled, the original rare-item priorities apply.
- **Settings > Movement > Tween At Player Speed:** uses the current Humanoid WalkSpeed for each travel segment, including haste changes between segments. Long trips keep that speed. An immobile character cancels the trip.
- **Tools > Console:** local Info / Warnings / Errors filters, the latest 100 messages, and Clear.
- **Tools > Diagnostics > Show Live Tracker:** session honey, honey per hour, bag percentage, FPS and ping; stays visible when the menu is hidden.
- Travel now restores collision settings after completion, cancellation, errors and respawn.
- **Straight tween travel:** the former Fly High setting and height detour have been removed. Tween trips go straight to their destination. Between Pineapple / Stump / Memory Match and Pine Tree / Pumpkin / Cactus / Mega Memory Match, travel first reaches Mountain Top Field, then tweens straight to the destination. These are two straight segments; precise combat flights keep their own route, and the Sticker Hub portal guard remains active.
- **Movement ownership:** a combat trip can take over background travel; background jobs and other combat workers cannot interrupt an active combat trip. A failed 35-bee walking approach tries a safe sidestep before replanning. Three recent failures at the same destination start a 15-second retry cooldown, increasing to a maximum of 60 seconds; another destination or a changed approach can proceed.
- **Home > Boss activity:** shows observed boss HP, estimated remaining time after measurable damage, and why farming is waiting. Unknown health stays unavailable. Healing or changing bosses resets the estimate. A route recovery card shows the cooldown and a Retry route button.
- **Reload cleanup:** disconnects the previous idle, reconnect and performance callbacks, restores temporary visual changes, and stops pending reconnect attempts on unload or replacement.
- **Walk navigation:** follows bends before turning, checks body clearance before skipping waypoints, and gives the pathfinder a wider character radius. Continuous movement along a segment counts as progress even at low speed. Recovery can try the opposite safe sidestep; retries stay bounded, and an old route stops on cancellation or respawn. Detours are judged by movement along the route rather than straight-line distance to the destination.
- **Coconut / Pepper travel:** Walk uses the 35-bee entrance and short ledge transitions instead of a straight tail through the Coconut wall. It walks off the shop decoration when starting below the entrance and waits for landing before replanning. The outside-to-Coconut route, Coconut-to-Pepper climb and Pepper-to-Coconut descent were checked in a live session on one account.
- **Boss before farming:** Auto Farm prioritizes a live, owned boss in its requested field before the regular pattern, even with that boss's standalone toggle off. This covers Coconut Crab, Mondo Chick, Stump Snail and in-field Vicious / Windy / Stick Bug. Saved combat switches stay unchanged. Pauses, conversion, active challenges and existing death / too-strong recovery breaks retain control; another player's private boss is ignored.
- **Auto Windy:** waits for Windy to settle in a field, travels to a ground position beside her, then walks around her with spacing, warning-disk and field-edge checks. It waits during airborne field changes instead of flying above her. Low-health movement stays on the ground; transfers between the 10- and 15-bee plateaus retain the Mountain Top stop.
- **Windy / Vicious field boundaries:** fight destinations and emergency retreats stay six studs inside the field edges. Vicious's boxed-in escape searches for a safe point within its field; it stops rather than picking an unsafe outside destination. Both fights recover after knockbacks or falls; Windy holds the last field while waiting for her next settled field.
- **Battle tokens during Windy / Vicious:** walks over nearby tokens during the fight, prioritizing Token Link, Rage, Focus, Melody and other combat buffs. Pickups stay inside the field and check the whole walking route for warning disks, spikes, obstacles and boss spacing. Low-health retreats take priority, and stalled token attempts time out. Windy's emergency routes now apply the same boss-spacing checks as its normal movement.
- **Progression > Hive > Hive Combos:** reads the live combo catalog and previews arrangements of bees you already own, including gifted, level and mutation requirements. The arrange button consumes only owned Slot-Swappers within the displayed budget. Locked slots and existing active combos are protected by default. Each swap is validated and confirmed before continuing; stale hives and unconfirmed responses stop the run without retrying a potentially spent item. Missing bees or mutations are reported rather than rerolled.
- **Quest marking:** colours the selected card in the game's existing quest tab only while the player is physically inside that objective's field. It checks the live field bounds and standing height, so a planned destination, travel above the field or a missing / respawned character does not trigger the colour or automatic tracking checkbox. Leaving restores the original colours and removes only Astra's own automatic check; re-entering can restore them. Previously checked quests and manual unchecks remain under the player's control across field changes. Completed rows keep the game's green completion animation, and progress bars keep their actual fill sizes. No custom floating quest window, badge, priority pinning or quest reordering. Astra's Quests page still shows the planner's name, giver, objective, progress, field and farm / travel / combat / pause state, including Beesmas objectives when regular Auto Quests is off.
- **Bridge startup:** the usual `hub.lua` loadstring starts the account's bridge after successful loading, including on fresh installs. Reload pauses the previous bridge. Set `getgenv().AstraBridgeEnabled = false` before loading to disable it for that session.
- **Speed Hack and tokens:** token approaches temporarily limit boosted walking to 16, brake at the token, and wait briefly for its pickup animation instead of abandoning the approach four studs early. The speed enforcer honors these limits and restores your configured speed afterward; switching Speed Hack off restores the latest native gear / haste speed. Windy uses a 28 walking cap with 16 near battle tokens; Vicious uses 16 during the fight.
- **Windy departure / knockbacks:** horizontal and vertical movement revoke her settled-field state, and a destination must remain stable for 1.25 seconds before a transfer starts. An upward knockback waits for a natural landing rather than starting a recovery flight. While Windy is airborne between fields, the character waits in its current field.
- **Quests > Do anomaly quest objectives:** with Auto Farm running, remaining anomaly tasks can use an already active Bamboo Shoots / Sunflower Beams / Rosebud Brambles game or press a ready native rune with an existing matching Hive Combo. Sleeping, unavailable and unmatched runes show their native blocked reason while ordinary farming continues. The worker gathers beside unfinished shoots / brambles, jumps between reachable solid shoot platforms through the native jump system, follows white Sunflower circles and rejects paths through red circles. It prioritizes Tenacious Brambles when requested, collects nearby ground drops, and stops on lost ownership, respawn, disabled farming, missing targets or stalled progress. It does not change rune shapes, buy or consume Rune Shards, or rearrange bees. The minigames' live movement remains unverified where rune cooldowns prevent starting them; offline scene / lifecycle checks cover the controllers.
- **Passive loading:** automation workers and menu input stay paused until modules have loaded and the splash has fully closed. Skip only hides the animation. Failed loads and superseded injections do not release queued work.
- **Tools > Auto Memory Match > Remember Revealed Cards:** on by default. After you or the auto-solver turns a card over, a click-through “Seen” thumbnail remembers its face when it closes. Cards that have not actually appeared face-up remain hidden, even if their images are readable in the client. The helper works with Auto Memory Match off and while automation is stopped. Turning it off, closing the board or starting a new round clears the annotations.

See [BSS_FEATURE_REVIEW.md](BSS_FEATURE_REVIEW.md) for the comparison with the supplied feature list and remaining gaps. Offline regression checks cover the broader update; the Coconut and Pepper walking routes also have the live checks described above.

Options (set before running):
```lua
getgenv().AstraBase = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/<commit>/"  -- exact commit, skips GitHub's 5-min cache
```

## Supported game
| Game | id | Script |
|---|---|---|
| Bee Swarm Simulator | `bss` | `loader.lua` — the full Astra macro |

## Game scan (any game)
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/universal_scan.lua"))()
```
Dumps game info, every remote, ProximityPrompts / ClickDetectors / touch parts, NPCs and mobs, your player data,
workspace class counts and the trees of all main services. Saved to `workspace/Pollenix_dumps/` and copied to the clipboard.
Settings: `getgenv().UDUMP = { maxDepth = 6, maxChildren = 40, maxLines = 80000, clipboard = true }`.

## Remote spy (any game)
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/universal_capture.lua"))()
```
Records every FireServer / InvokeServer the game makes (plus server -> client events), deduplicated with call counts
and the calling script. Live log in `workspace/Pollenix_dumps/capture_<PlaceId>.txt`.
Console: `PXCAP.mark("text")`, `PXCAP.summary()`, `PXCAP.clear()`, `PXCAP.pause()`, `PXCAP.resume()`, `PXCAP.stop()`.

## Client-code dump (any game)
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/universal_decompile.lua"))()
```
Decompiles the game's LocalScripts / ModuleScripts into `workspace/Pollenix_dumps/src_<PlaceId>/`, with `_index.txt`
(all scripts) and `_remotes.txt` (every line that fires a remote, grouped by script).

## Inject watcher (any game)
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/inject_watch.lua"))()
```
Run it first, then inject another script and use its features. Logs what that script does: remotes it fires
(separate from the game's own), URLs it calls, simulated input, property writes (speed, CFrame, gravity...),
Humanoid / tween calls with travel speed, menus it creates with their feature names, new globals and a
movement summary. Log: `workspace/Pollenix_dumps/watch_<PlaceId>.txt`. Console: `WATCH.mark("text")`, `WATCH.summary()`, `WATCH.stop()`.

Bee Swarm-specific dumps: `scan.lua` (game data for the macro) and `dump.lua` (`KSDUMP.gui()`, `KSDUMP.find("text")`).

## Bee Swarm Simulator — Astra macro
Behavior reconstructed and rebuilt from scratch in clean code (no copied obfuscated source).
Can also be started directly:
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/loader.lua"))()
```
From the console: `Astra.start()`, `Astra.stop()`.

### Modules
- `loader.lua` — fetches and boots the modules
- `map.lua` — field, converter and mob-spawner coordinates
- `movement.lua` — tween/walk/hop, noclip only during a tween
- `actions.lua` — server remotes (collect, convert, equip, dispensers, codes, quests, memory match)
- `state.lua` — live state (pollen / capacity, hive position, making-honey check)
- `config.lua` — settings
- `core.lua` — main farm loop (field patterns, tokens, convert, sprinklers, field boosts)
- `core_guard.lua` — anti-AFK, void/stuck watchdog, performance, anonymous name, auto-reconnect, auto-claim hive
- `core_workers.lua` — toggled workers: dig, items, dispensers & boosters, stickers, balloon, rares, dice, blender
- `core_planters.lua` — nectar planter cycle and planter collection
- `core_memorymatch.lua` — Memory Match
- `core_quests.lua` — quests and quest tasks (incl. goo)
- `sessionstats.lua` — session stats, heartbeat for the SSB watchdog, farm resume after a rejoin
- `patterns.lua` — farm patterns
- `combat.lua` — monsters and bosses (dodges boss warning disks, kites on foot, Tunnel Bear kiting, field-wide loot sweep)
- `stickers.lua` — picks up free hidden stickers around the map
- `progression.lua` — Auto Progression (best field, staged quests)
- `robobear.lua` — Robo Bear Challenge
- `hive.lua`, `amulet.lua`, `memory.lua`, `events.lua`, `tokens.lua`, `serverhop.lua`, `webhook.lua`
- `ui.lua` — the Astra menu

### Status
Tested in game (2026-12-10):
- [x] Coconut Crab — dodges its coconut disks, killed with no deaths, sweeps the field for its scattered loot
- [x] Tunnel Bear — kited along the tunnel floor, killed in ~15 s with no damage
- [x] Commando Chick (lvl 14) — on foot, escapes corners, floats up to heal below 45 % health, killed
- [x] King Beetle — killed in ~12 s on foot
- [x] Mondo Chick — fought on foot in front of it, killed; loot swept over the whole field (FieldScatter)
- [x] Stump Snail — spawns, Astra farms Stump Field while it lives (30M HP: hours; its HP is saved)
- [x] Robo Bear — rounds fly straight to the task's field; rewards claimed via the end screen (claim fix not re-tested yet)
- [x] Combat: smooth gliding (no teleports), death guard, kill stats on Home, webhook "Send on boss kill"
- [x] Auto Planters — nectar cycle: reads nectar levels from the buff tiles, plants ticked nectars under Min % by Priority with the best planter you own for that nectar (verified: Red Clay in Mushroom Field for Motivating); never plants Ticket / Sticker / Paper / Festive planters unless you allow them
- [x] Memory Match — waits for each tile to turn and for the game to book each turn; flip-and-remember (verified on Extreme and on a normal board 2026-12-14); failed starts are logged and retried with a back-off
- [x] Auto Star Amulet — keeps rolling until a real match; Any passive / Beat current / Max Rolls
- [x] Farm pauses cleanly (Memory Match, fights, pickups) - no convert trips mid-minigame
- [x] Patterns: Pineshift Redux (Pine Tree Forest default)
- [x] Auto Progression — best unlocked field for your hive colour (Pine Tree for blue, Pepper red, Coconut white), quest givers + tasks by stage up to Spirit Bear (Spirit Petals) at 35 bees; buys nothing (verified on a 50-bee blue hive)
- [x] Farm Boosted Fields — active field boosts from the buff tiles, most stacks of your hive colour (verified: went to the x3 field)
- [x] Hive colour from the bees in the hive (Settings > Hive Colour to override)
- [x] Settings auto-save; menu settings show their stored value; 25 settings with no code removed (see TODO)
- [x] Blender queue multi-select (nothing ticked = nothing blended; only orders you can pay for); Wind Shrine donation verified
- [x] Hidden stickers — 3 picked up (Seeker stickers need the Sticker-Seeker collector and are skipped)
- [x] Loader / menu load cleanly; Home shows what Astra is doing and the last error
- [x] Farm (Pine Tree Forest, converts), quest task reading (seasonal quests fixed)
- [x] Farm, combat and background loops restart after an error

Built, not re-tested this round: hive tools (Royal Jelly / feed / mutations), webhook sending (no URL set).

Not done on purpose: the Sticker Stack (it only activates by donating a sticker, which deletes it, or by paying tickets).
