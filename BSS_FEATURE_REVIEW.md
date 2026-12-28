# Astra feature review

## Reference and scope

The supplied feature list is the functional comparison target. The [showcase](https://www.youtube.com/watch?v=xpshycAMsJI&t=26s) was inspected in the browser for the visual refresh: charcoal/translucent panels, lavender borders, a hollow four-point ribbon star and small white particles. The existing menu layout is intentionally retained. The logo is recreated from the visible reference; the original logo source asset was not obtained.

The supplied [ScriptBlox endpoint](https://scriptblox.com/raw/Bee-Swarm-Simulator-Astra-243406) returned only `loadstring(game:HttpGet("https://astragum.com/script.lua"))()`. Retrieving its target failed DNS resolution in this session. Neither loader was executed. This update adds original code to the existing repository; it does not integrate an uninspected remote script or add reporting to astragum.com.

The public [Atlas repository](https://github.com/Chris12089/atlasbss/tree/main/src) contains readable movement and quest modules and identifies its license as AGPL-3.0-only. No Atlas implementation was copied into this update. Its public source is incomplete for some features (the public planter module is empty and a separate private submodule is referenced).

## Supplied feature list versus this repository

“Existing” below means an implementation is present in code, not that it has been verified against the current live game. Historical testing notes in README and HANDOFF predate this update.

| Requested area | Implementation and limits |
| --- | --- |
| Astra name and star logo | Updated menu, splash, notifications, desktop hub, native icon and release naming. Refined transparent ribbon-star sprite, SVG wrapper and GUI fallback. Legacy files and console aliases retained for compatibility. |
| Field farming, patterns, Auto Dig, sprinklers, honey and balloon conversion | Existing `core.lua`, `patterns.lua`, `dig.lua`, `sprinklers.lua`, `balloon.lua`. Offline scenarios cover patterns, pickup, conversion interruption and sprinklers. Field progression and routes already exist. |
| Custom farm activity order including duplicated tokens | Added `priorities.lua` and Auto Farm > Priorities. Opt-in, with cancellation checks between activities. Existing switches and field bounds still apply. Challenge modes retain their existing collection flow. |
| Editable token priorities | Added ordered recognized-token selection. Original defaults remain when disabled. Catalog is the actual `tokens.lua` names, not an asserted 126-item catalog. |
| Sprouts, puffshrooms, meteors, bubbles, coconuts, flames | Existing handlers cover sprouts, puffshrooms, bubbles, coconuts and flame-facing behavior. A dedicated meteor-shower farming workflow is not established. These handlers were not independently live-verified in this update. |
| Walking, tween, tween at player speed | Existing walking routes plus new current-speed tween option. Collision cleanup repaired for cancellation, overlapping travel and respawn. |
| Walk speed in field and configurable wait for token | Existing movement and duplicate-token handling; no new separate field-speed override or general token-wait setting added here. |
| Quests for the listed bears and bees | Existing `core_quests.lua` and `questplan.lua`. Not every quest type is handled; unsupported anomaly, combo, delivery and other tasks are explicitly filtered. |
| Farm Sparkles and sparkle quest tasks | Missing dedicated sparkling-flower discovery and quest execution. Ordinary token Sparkles instances are not sufficient evidence of a sparkling flower. Firefly handling exists separately in `fireflies.lua`. |
| Sunflower Beams, Rosebud anomalies, runes and anomaly sprinklers | Not implemented. These are currently excluded from automated quest selection. Public listener data alone is insufficient to validate movement and completion behavior. |
| Bosses, mobs, Ant Challenge and timers | Existing combat, boss travel, mob loot and challenge modules; Home/Overview already includes boss timers. Offline scenarios cover selected bosses, hazards, target ownership and Ant Challenge lifecycle. |
| Nectar planters and custom cycles | Existing `core_planters.lua` and Planters controls. Planter placement and harvesting still need current-game testing. |
| Robo Bear Challenge and upgrades | Existing `robobear.lua`; no new live verification of upgrade purchases or later rounds. |
| Gear purchases, bee leveling, toys, Memory Match, shrine and stickers | Existing progression, hive, advance, memory and sticker modules. This update does not establish parity for every purchase or toy. |
| Beesmas quests, machines and pickups | Existing `beesmas.lua` handles selected toys, unlocks, gifts and in-field snowflakes. The complete supplied seasonal list, Snowbear/Robo Party/Gummy Beacon workflows and snowflake conversion are not all established. Event-only visibility has not been added. |
| PC and phone menu | Existing responsive menu retained and rebranded. Phone touch behavior needs device testing. |
| Home stats, current task, timers and planters | Existing Overview dashboard and Planters page retained. |
| Console categories | Added bounded local client console with Info, Warnings and Errors filters. No log uploads. |
| Passive loading | Module workers, bridge/SSB work and menu input are held until successful initialization and splash completion. Failure and stale sessions do not start automation. |
| Memory Match remembered cards | Added an independent, click-through helper for cards visibly revealed by the user or auto-solver. It does not show unturned cards. Board/tile/round changes and disabling the helper clear stale labels. |
| Live tracker: session, honey per hour, bag, FPS and ping | Added opt-in overlay at Tools > Diagnostics. Uses existing session accounting, including recorded spending, and actual client performance data. |
| Discord webhook and dashboard | Existing opt-in webhook and local desktop dashboard remain. No competitor web dashboard integration or additional third-party telemetry was added. |

## Validation and remaining work

Offline tests cover collision restoration, failed tweens, Stop/Resume, overlapping flights, respawn, current-speed travel, settings migration, ordered activities, cancellation, token scoring and console filtering. Startup integration now checks seven success/failure/Skip/supersession scenarios, and memory tests verify observed-only faces, click-through overlays and reset behavior. Existing gameplay regression scripts and desktop tests are also run for this update.

Live game validation remains required for movement, GUI interaction on PC/phone, quests, bosses, planters and event mechanics. New sparkle/anomaly workflows need observed current-game object data and successful completion traces before they can be implemented reliably. Pixel-for-pixel video appearance and complete functional feature parity remain unverified.

Run checks from the repository root with Luau CLI installed:

```powershell
$tests = Get-ChildItem tests -Filter '*.luau' | Where-Object Name -notlike '*_mocks.luau' | ForEach-Object { 'tests/' + $_.Name }
luau @tests
luau-compile --null @(Get-ChildItem -File -Filter '*.lua' | ForEach-Object Name)
python -m unittest discover -s ssb -v
python -m unittest discover -s tests -p test_loader.py -v
git diff --check
```
