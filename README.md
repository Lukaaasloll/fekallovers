# KittySense ♡ — Bee Swarm Simulator Macro

Your own Bee Swarm Simulator macro — behavior reconstructed and rebuilt from scratch in clean code (no copied obfuscated source).

## Run it (in your executor)
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/loader.lua"))()
```
The **KittySense** menu opens. Press the key **right of L** (`ů` on a Czech layout / Semicolon on US) to hide or show it.
From the console you can also use `KittySense.start()`, `KittySense.stop()`, `KittySense.testMove()`.

## Structure
- `loader.lua` — fetches and boots the modules (edit a module → it updates for everyone on next run)
- `map.lua` — field, converter and mob-spawner coordinates
- `movement.lua` — tween/walk/hop (~45 studs/s), noclip only during a tween
- `actions.lua` — server remotes (collect, convert, equip, dispensers, codes, quests, memory match)
- `state.lua` — live state (pollen / capacity → bag-full, hive position, making-honey check)
- `config.lua` — settings (field, convert %, speed, convert mode…)
- `core.lua` — main farm loop (field roam + token collect + convert + sprinkler)
- `combat.lua` — auto-kill monsters / bosses
- `ui.lua` — the KittySense menu (aesthetic two-panel UI)

## Layer status
- [x] Map, movement, bag-full detection, auto farm + convert, aesthetic menu, combat scaffold
- [ ] Planter nectar strategy, auto blender, stickers, amulets, royal jelly / feed, server hop, webhook, Robo Bear Challenge

## Notes
- Features that aren't wired yet are visible in the menu as toggles (stored in `config.flags`) so the layout is complete; we wire them layer by layer.
- Gaps vs. the reference menu that we don't have data for yet get captured and improved as we go.
