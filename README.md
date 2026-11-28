# fekallovers — BSS Macro

Vlastní Bee Swarm Simulator macro (rekonstrukce chování, vlastní kód).

## Spuštění v executoru
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/loader.lua"))()
```
Otevře se menu (Fluent). Left Ctrl menu skryje/zobrazí.
Z konzole jde i `BSS.start()`, `BSS.stop()`, `BSS.testMove()`.

## Struktura
- `loader.lua` — natáhne a nabootuje moduly (edituj moduly → projeví se všem při dalším spuštění)
- `map.lua` — souřadnice polí, converterů, spawnerů mobů
- `movement.lua` — tween/walk/hop (~45 studs/s), noclip jen během tweenu
- `actions.lua` — remotes (sběr, convert, equip, dispensery, kódy, questy)
- `state.lua` — čtení stavu (pollen/kapacita → bag-full)
- `config.lua` — nastavení (pole, convert %, rychlost…)
- `core.lua` — hlavní farm loop
- `ui.lua` — menu

## Stav vrstev
- [x] L0 mapa, L1 pohyb, L2 bag-full, L3 autofarm + convert, menu
- [ ] L4 autokill, auto-convert balloon, Robo Bear Challenge
