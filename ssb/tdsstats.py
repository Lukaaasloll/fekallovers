"""TDS numbers for the Hub: reads tds_<Name>.json (written by tds_stats.lua in the game) and keeps a small
history per account so the Hub can show hourly earnings, wins/losses and match lengths.

The game script restarts on every lobby <-> match teleport, so everything that spans more than one match
(earned per hour, results, average match length) lives here, in tds_hist_<Name>.json next to it.
"""
from __future__ import annotations

import json
import time
from pathlib import Path

TDS_UNIVERSE = 1176784616
TDS_LOBBY = 3260590327
FRESH_S = 60            # a game file older than this is "not running"
KEEP_S = 26 * 3600      # history kept
SAMPLE_EVERY = 60       # one history point per minute
COUNTERS = ("coins", "gems", "triumphs", "loses", "level", "xp", "ornaments")


def _num(x):
    return x if isinstance(x, (int, float)) and not isinstance(x, bool) else None


def read_game(bridge: Path, name: str) -> dict | None:
    try:
        p = Path(bridge) / f"tds_{name}.json"
        d = json.loads(p.read_text(encoding="utf-8"))
        if not isinstance(d, dict) or str(d.get("player", "")).casefold() != name.casefold():
            return None
        d["_age"] = max(0.0, time.time() - p.stat().st_mtime)
        return d
    except (OSError, ValueError):
        return None


def read_orn(bridge: Path, name: str) -> dict | None:
    """orn_<Name>.json from the ornament collector (tds_ornaments.lua v16+)."""
    try:
        p = Path(bridge) / f"orn_{name}.json"
        d = json.loads(p.read_text(encoding="utf-8"))
        if not isinstance(d, dict) or str(d.get("player", "")).casefold() != name.casefold():
            return None
        d["_age"] = max(0.0, time.time() - p.stat().st_mtime)
        return d
    except (OSError, ValueError):
        return None


def merge_orn(game: dict | None, orn: dict | None, name: str) -> dict | None:
    """Put the collector's ornament total into the game snapshot (or make a small one when only the collector runs)."""
    if not orn or orn.get("_age", 1e9) > FRESH_S or _num(orn.get("total")) is None:
        return game
    if game and game.get("_age", 1e9) <= FRESH_S:
        game = dict(game)
    else:
        game = {"player": name, "_age": orn["_age"], "_ornOnly": True, "where": None, "job": orn.get("job")}
    game["ornaments"] = orn["total"]
    if _num(orn.get("startTotal")) is not None:
        game["ornamentsMatch"] = orn["total"] - orn["startTotal"]
    return game


class Tracker:
    def __init__(self, bridge: Path):
        self.bridge = Path(bridge)
        self._hist: dict[str, dict] = {}
        self._saved: dict[str, float] = {}

    # ---------------------------------------------------------------- storage
    def _path(self, name: str) -> Path:
        return self.bridge / f"tds_hist_{name}.json"

    def _load(self, name: str) -> dict:
        key = name.casefold()
        h = self._hist.get(key)
        if h is None:
            try:
                h = json.loads(self._path(name).read_text(encoding="utf-8"))
                if not isinstance(h, dict):
                    raise ValueError
            except (OSError, ValueError):
                h = {}
            h.setdefault("samples", [])
            h.setdefault("matches", [])
            self._hist[key] = h
        return h

    def _save(self, name: str, h: dict) -> None:
        try:
            self._path(name).write_text(json.dumps(h, separators=(",", ":")), encoding="utf-8")
        except OSError:
            pass

    # ---------------------------------------------------------------- update
    def update(self, name: str, game: dict | None, now: float | None = None) -> None:
        """Add the newest game snapshot (call every few seconds)."""
        if not game or game.get("_age", 0) > FRESH_S:
            return
        now = now or time.time()
        h = self._load(name)
        changed = False
        sample = {"t": now}
        for k in COUNTERS:
            if _num(game.get(k)) is not None:
                sample[k] = game[k]
        s = h["samples"]
        if len(sample) > 1 and (not s or now - s[-1]["t"] >= SAMPLE_EVERY
                                or any(sample.get(k) != s[-1].get(k) for k in ("triumphs", "loses"))):
            s.append(sample)
            changed = "now"
        # matches: one entry per match server (job), from the first to the last snapshot seen there
        m = game.get("match")
        if game.get("where") == "match" and isinstance(m, dict) and game.get("job"):
            matches = h["matches"]
            cur = matches[-1] if matches and matches[-1].get("job") == game["job"] else None
            if cur is None:
                cur = {"job": game["job"], "start": now, "end": now, "tr0": game.get("triumphs"),
                       "lo0": game.get("loses")}
                matches.append(cur)
                changed = "now"
            cur.update(end=now, mode=m.get("mode"), difficulty=m.get("difficulty"), map=m.get("map"),
                       wave=max(_num(m.get("wave")) or 0, _num(m.get("shownWave")) or 0, cur.get("wave") or 0),
                       maxWave=m.get("maxWave") or cur.get("maxWave"))
            tr, lo = _num(game.get("triumphs")), _num(game.get("loses"))
            if cur.get("result") is None:
                if tr is not None and _num(cur.get("tr0")) is not None and tr > cur["tr0"]:
                    cur["result"] = "win"
                elif lo is not None and _num(cur.get("lo0")) is not None and lo > cur["lo0"]:
                    cur["result"] = "loss"
                elif m.get("over"):
                    cur["result"] = "win" if m.get("triumph") else "loss"
                if cur.get("result"):
                    changed = "now"
            changed = changed or True
        # trim
        cut = now - KEEP_S
        if s and s[0]["t"] < cut:
            h["samples"] = [x for x in s if x["t"] >= cut]
            changed = changed or True
        if len(h["matches"]) > 200:
            h["matches"] = h["matches"][-200:]
        # write at once for new points / matches / results, otherwise at most every 30 s
        key = name.casefold()
        if changed == "now" or (changed and now - self._saved.get(key, 0) >= 30):
            self._saved[key] = now
            self._save(name, h)

    # ---------------------------------------------------------------- numbers
    @staticmethod
    def _earned(samples: list[dict], key: str, since: float) -> tuple[float, float]:
        """(sum of increases of key after `since`, seconds covered). Spending is ignored."""
        pts = [x for x in samples if key in x]
        pairs = [(a, b) for a, b in zip(pts, pts[1:]) if b["t"] >= since]
        if not pairs:
            return 0.0, 0.0
        gain = float(sum(max(0, b[key] - a[key]) for a, b in pairs))
        return gain, pts[-1]["t"] - max(since, pairs[0][0]["t"])

    def summary(self, name: str, game: dict | None, now: float | None = None) -> dict | None:
        now = now or time.time()
        h = self._load(name)
        running = bool(game) and game.get("_age", 1e9) <= FRESH_S
        if not running and not h["samples"]:
            return None
        last = h["samples"][-1] if h["samples"] else {}
        g = game if running else {}
        out = {"running": running and not g.get("_ornOnly"), "where": g.get("where") if running else None,
               "collector": running and _num(g.get("ornaments")) is not None}
        for k in COUNTERS:
            out[k] = g.get(k) if _num(g.get(k)) is not None else last.get(k)
        out["xpNeed"] = g.get("xpNeed")
        out["items"] = g.get("items") or {}
        out["nights"] = g.get("nights") or {}
        # per hour: last 60 min, or the shorter time we have (at least 5 min) scaled to an hour
        out["ornamentsMatch"] = g.get("ornamentsMatch")
        for k in ("coins", "gems", "ornaments"):
            gain, span = self._earned(h["samples"], k, now - 3600)
            out[k + "H"] = round(gain * 3600 / span) if span >= 300 else None
            out[k + "Day"] = round(self._earned(h["samples"], k, now - 86400)[0])
        # wins / losses from the game's own lifetime counters
        def delta(key, since):
            pts = [x for x in h["samples"] if key in x and x["t"] >= since]
            older = [x for x in h["samples"] if key in x and x["t"] < since]
            base = older[-1] if older else (pts[0] if pts else None)
            return max(0, (pts[-1][key] - base[key])) if pts and base else 0
        out["winsH"], out["lossesH"] = delta("triumphs", now - 3600), delta("loses", now - 3600)
        out["winsDay"], out["lossesDay"] = delta("triumphs", now - 86400), delta("loses", now - 86400)
        played = out["winsDay"] + out["lossesDay"]
        out["winRate"] = round(100 * out["winsDay"] / played) if played else None
        done = [m for m in h["matches"] if m.get("result") and m["end"] - m["start"] >= 30]
        recent = [m for m in done if m["end"] >= now - 86400]
        out["avgMatchS"] = round(sum(m["end"] - m["start"] for m in recent) / len(recent)) if recent else None
        out["lastMatches"] = [{"result": m["result"], "mode": m.get("difficulty") or m.get("mode"), "map": m.get("map"),
                               "wave": m.get("wave"), "maxWave": m.get("maxWave"),
                               "lengthS": round(m["end"] - m["start"]), "end": m["end"]} for m in done[-8:]][::-1]
        if running and g.get("where") == "match" and isinstance(g.get("match"), dict):
            m = g["match"]
            cur = h["matches"][-1] if h["matches"] and h["matches"][-1].get("job") == g.get("job") else {}
            out["match"] = {"mode": m.get("mode"), "difficulty": m.get("difficulty"), "map": m.get("map"),
                            "wave": max(_num(m.get("wave")) or 0, _num(m.get("shownWave")) or 0) or None,
                            "maxWave": m.get("maxWave"), "hp": m.get("hp"), "hpMax": m.get("hpMax"),
                            "cash": m.get("cash"), "timescale": m.get("timescale"), "over": bool(m.get("over")),
                            "elapsedS": round(now - cur["start"]) if cur.get("start") else None}
        return out
