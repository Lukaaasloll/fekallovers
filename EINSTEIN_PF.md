# Einstein PF v2.2

Standalone Phantom Forces script: `einstein_pf.lua`. This is separate from the Bee Swarm hub.

## Starting the update

Unload the previous script and rejoin before running this version. Old movement changes and hooks can survive if the previous version did not restore them.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/einstein_pf.lua"))()
```

RightShift shows or hides the menu. Escape and the × button hide it. Dismissal works even when Roblox marks the key as processed; the menu will not reopen while you are typing in another text box. Opening frees and shows the cursor; hiding or unloading restores its previous lock and visibility. Configs → unload disconnects this version's events, stops its render callbacks, restores its hooks, and restores camera, movement, and viewmodel settings.

## Menu and team filtering

The menu uses a charcoal sidebar, rounded cards, muted pink switches and sliders, independently scrolling columns, and search within the current page. Presets and loaded configs refresh their displayed controls. It scales down to fit the viewport.

Visuals → team check is enabled by default. Player ownership from the game's replication interface takes priority, followed by Roblox character ownership and matching team-name or team-color folders. Clothing colors are no longer used. Unknown or ambiguous teams remain unmarked while team checking is on.

Movement changes are off by default, including after loading a config. Enabling aspect ratio never enables movement or viewmodel offsets. Movement uses Humanoid properties rather than translating a character every frame. This movement control requires a standard local Humanoid; Phantom Forces custom movement may ignore it.

## Aspect ratio

Viewmodel → Aspect ratio offers 4:3, 5:4, 16:10, and 21:9 presets.

- Stretch view uses `Camera.ViewStretch` when the running client supports it. Presets update immediately as the viewport changes.
- Otherwise the script displays letterbox or pillarbox bars and reports the fallback in the card. Bars mask the viewport; they do not change the renderer's resolution.
- FOV locking is optional and pauses while the right mouse button is held. Aspect changes restore on disable, camera replacement, and unload.

This changes the camera view, not the operating system's display resolution. No memory address or engine-flag change is required. See the [Roblox camera reference](https://create.roblox.com/docs/reference/engine/classes/Camera#ViewStretch).

## Prediction guide

Aim → Prediction guide draws a lead marker, flight time, and an optional curved bullet-path preview. Aim at the marker to compensate for target movement and bullet drop. This guide does not redirect shots or enable the separate aiming features.

Automatic values come from the equipped weapon's `getWeaponStat("bulletspeed")`, its barrel when available, and the game's projectile acceleration. The adapter accepts current `getActiveWeaponController` and older `getController` interfaces and refreshes the equipped weapon's stats while enabled. Directional projectile acceleration is included when available.

The status names the weapon and data source. If game acceleration is unavailable, it explicitly reports a world-gravity fallback. If weapon access is unavailable, enable manual values and enter the actual speed in studs/second and gravity in studs/second squared. Manual defaults are editable examples, not verified values for a particular weapon.

Prediction assumes constant target velocity and constant projectile acceleration. It does not model network delay, target direction changes, spread, or penetration. The preview ends at the first detected obstruction. No intercept is displayed beyond the selected maximum flight time.

The supplied [PhantomWare loader](https://raw.githubusercontent.com/nikoladhima/PhantomWare/main/Loader.luau) was read as an API reference; it is not downloaded or executed by this script. Game interfaces may be inaccessible from a particular executor context; the status reports missing weapon data rather than claiming successful detection.

## Offline validation

Install the [Luau CLI](https://github.com/luau-lang/luau/releases), then run from the repository root:

```powershell
$env:LUAU_BIN = 'C:\path\to\luau.exe'
python -m unittest discover -s tests -p test_einstein_pf.py -v
luau-compile --null einstein_pf.lua tests/einstein_pf_mocks.luau
git diff --check
```

The tests execute the complete script against offline substitutes for Roblox services. Queued background tasks are not run. Checks cover initialization and unload, team changes and missing metadata, highlight cleanup, arrow cleanup, ballistic intercepts, equipped-weapon changes, prediction display toggles, aspect restoration and fallback, movement restoration, viewmodel safety, sliders, tabs, search, and config serialization.

They do not validate actual Roblox rendering, executor implementations, live game modules, or every legacy feature. No live Phantom Forces session was used for this update, so 100% compatibility is not established.
