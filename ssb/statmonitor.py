"""Pollenix StatMonitor - a Natro-StatMonitor-style dashboard image from Pollenix's stats log.

Pollenix (sessionstats.lua) appends one line every 10 s to Pollenix_bridge/stats_log.csv:
    t,honey,pollen,capacity,state,comforting,motivating,satisfying,refreshing,invigorating,kills,buffs,activity
Activity contains ten one-second state codes. Legacy logs only have the final state.
and writes Pollenix_bridge/stats_extra.json (planters, session start, rejoins, player).

render(bridge_dir, hours=1) -> PNG bytes (or None when there is no data yet).
"""
from __future__ import annotations

import io
import json
import time
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

BG, PANEL, GRID, TEXT, SUB = (17, 17, 19), (30, 30, 34), (48, 48, 54), (235, 235, 235), (150, 150, 158)
HONEY, GREEN, BLUE, GREY, RED = (214, 170, 52), (120, 200, 90), (70, 130, 200), (120, 120, 128), (220, 80, 80)
NECTAR_COL = {"COM": (100, 140, 190), "MOT": (150, 110, 190), "SAT": (190, 160, 190), "REF": (110, 190, 120), "INV": (200, 90, 90)}
NECTARS = ["COM", "MOT", "SAT", "REF", "INV"]
ACTIVITIES = {"G": ("Gather", GREEN), "C": ("Convert", HONEY), "T": ("Travel", BLUE),
              "B": ("Combat", RED), "O": ("Other", GREY)}


# key in the log, label, max stacks (None = scale to what was seen), always show, colour
BUFF_ROWS = [
    ("Haste", "Haste", 10, True, (233, 233, 233)),
    ("Focus", "Focus", 10, True, (90, 200, 120)),
    ("BombCombo", "Bomb Combo", 10, True, (160, 160, 170)),
    ("BalloonAura", "Balloon Aura", None, True, (80, 160, 255)),
    ("Inspire", "Inspire", None, True, (255, 120, 200)),
    ("Melody", "Melody", 1, True, (190, 150, 255)),
    ("Precision", "Precision", 10, False, (130, 200, 255)),
    ("BabyLove", "Baby Love", 1, False, (255, 170, 200)),
    ("FieldBoost", "Field Boost", 10, True, (255, 200, 80)),
    ("BlueBoost", "Blue Boost", 10, False, (70, 120, 255)),
    ("RedBoost", "Red Boost", 10, False, (240, 80, 80)),
    ("WhiteBoost", "White Boost", 10, False, (220, 220, 220)),
    ("SuperSmoothie", "Super Smoothie", 1, False, (120, 230, 200)),
    ("Stinger", "Stinger", 1, False, (250, 110, 60)),
    ("PopStarAura", "Pop Star", 1, False, (120, 180, 255)),
    ("ScorchingStarAura", "Scorching Star", 1, False, (255, 120, 60)),
    ("GummyStarAura", "Gummy Star", 1, False, (120, 255, 160)),
    ("GuidingStarAura", "Guiding Star", 1, False, (255, 240, 120)),
]


def _font(size: int, bold: bool = False):
    for name in (("arialbd.ttf" if bold else "arial.ttf"), ("segoeuib.ttf" if bold else "segoeui.ttf"),
                 ("DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf")):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def short(n: float) -> str:
    n = float(n or 0)
    for div, u in ((1e15, "Qa"), (1e12, "T"), (1e9, "B"), (1e6, "M"), (1e3, "K")):
        if abs(n) >= div:
            return f"{n / div:.3f} {u}" if abs(n) / div < 10 else f"{n / div:.2f} {u}"
    return f"{n:.0f}"


def dur(s: float) -> str:
    s = int(max(0, s))
    return f"{s // 3600:02d}:{s % 3600 // 60:02d}:{s % 60:02d}"


def load(bridge: Path, tag: str = ""):
    """tag: "" = the main account, "_<name>" = another account (stats_log_<name>.csv / stats_extra_<name>.json)."""
    rows = []
    p = bridge / f"stats_log{tag}.csv"
    if not p.exists():
        return rows, {}
    for line in p.read_text(encoding="utf-8", errors="replace").splitlines():
        f = line.split(",")
        if len(f) < 11 or not f[0].isdigit():
            continue
        try:
            buffs = None if len(f) <= 11 else {}
            if len(f) > 11 and f[11].strip():
                for part in f[11].strip().split("|"):
                    k, _, v = part.partition("=")
                    try:
                        buffs[k] = float(v)
                    except ValueError:
                        pass
            state = f[4] if f[4] in ACTIVITIES else "O"
            samples = f[12].strip() if len(f) > 12 else ""
            if len(samples) != 10 or any(s not in ACTIVITIES for s in samples):
                samples = state * 10
            rows.append({"t": int(f[0]), "honey": float(f[1]), "pollen": float(f[2]), "cap": float(f[3]) or 1,
                         "state": state, "nec": [float(x) for x in f[5:10]], "kills": int(float(f[10])),
                         "buffs": buffs, "activity": samples})
        except ValueError:
            continue
    extra = {}
    try:
        extra = json.loads((bridge / f"stats_extra{tag}.json").read_text(encoding="utf-8"))
    except Exception:
        pass
    return rows, extra


class Canvas:
    def __init__(self, w, h):
        self.im = Image.new("RGB", (w, h), BG)
        self.d = ImageDraw.Draw(self.im, "RGBA")
        self.f_title, self.f, self.f_small, self.f_big = _font(15, True), _font(14), _font(11), _font(16, True)

    def panel(self, box, title=None):
        self.d.rounded_rectangle(box, 8, fill=PANEL)
        if title:
            x0, y0, x1, _ = box
            self.d.text(((x0 + x1) / 2, y0 + 12), title, font=self.f_title, fill=TEXT, anchor="mm")

    def chart(self, box, t0, t1, series, ymax=None, ymin=0.0, ylabel=lambda v: short(v), fill=True, ticks=4):
        """series: list of (points [(t, v)], color, colors_by_state or None)"""
        x0, y0, x1, y1 = box
        d = self.d
        allv = [p[1] for pts, _, _ in series for p in pts]
        if ymax is None:
            ymax = max(allv) if allv else 1
        ymax = ymax if ymax > ymin else ymin + 1
        for i in range(ticks + 1):                          # grid + y labels
            y = y1 - (y1 - y0) * i / ticks
            d.line((x0, y, x1, y), fill=GRID)
            d.text((x0 - 6, y), ylabel(ymin + (ymax - ymin) * i / ticks), font=self.f_small, fill=SUB, anchor="rm")
        span = max(1, t1 - t0)
        step = 600 if span <= 2 * 3600 else 3600 * max(1, int(span / 3600 / 6))
        tt = (t0 // step + 1) * step
        while tt <= t1:                                      # x grid + time labels
            x = x0 + (x1 - x0) * (tt - t0) / span
            d.line((x, y0, x, y1), fill=GRID)
            d.text((x, y1 + 10), datetime.fromtimestamp(tt).strftime("%H:%M"), font=self.f_small, fill=SUB, anchor="mm")
            tt += step

        def xy(t, v):
            return (x0 + (x1 - x0) * (t - t0) / span, y1 - (y1 - y0) * (min(max(v, ymin), ymax) - ymin) / (ymax - ymin))

        for pts, color, state_cols in series:
            if len(pts) < 2:
                continue
            if fill:
                for (ta, va, *sa), (tb, vb, *_) in zip(pts, pts[1:]):
                    col = state_cols.get(sa[0], color) if (state_cols and sa) else color
                    a, b = xy(ta, va), xy(tb, vb)
                    d.polygon([a, b, (b[0], y1), (a[0], y1)], fill=col + (150,))
            d.line([xy(p[0], p[1]) for p in pts], fill=color, width=2)

    def pie(self, center, r, parts):
        cx, cy = center
        total = sum(v for v, _ in parts) or 1
        a = -90.0
        for v, col in parts:
            if v <= 0:
                continue
            sweep = 360.0 * v / total
            self.d.pieslice((cx - r, cy - r, cx + r, cy + r), a, a + sweep, fill=col)
            a += sweep

    def ring(self, center, r, pct, col, label):
        cx, cy = center
        self.d.arc((cx - r, cy - r, cx + r, cy + r), 0, 360, fill=GRID, width=6)
        if pct > 0:
            self.d.arc((cx - r, cy - r, cx + r, cy + r), -90, -90 + 360 * min(pct, 100) / 100, fill=col, width=6)
        self.d.text((cx, cy), f"{pct:.0f}%", font=self.f_small, fill=TEXT, anchor="mm")
        self.d.text((cx, cy + r + 12), label, font=self.f_small, fill=SUB, anchor="mm")

    def kv(self, x, y, rows, w=230):
        for k, v, col in rows:
            self.d.text((x + w * 0.55, y), k, font=self.f, fill=SUB, anchor="rm")
            self.d.text((x + w * 0.6, y), v, font=self.f, fill=col or TEXT, anchor="lm")
            y += 20
        return y


def _times(rows, start):
    """Count recorded seconds only. Don't fill disconnects or count overlapping log intervals twice."""
    seconds = dict.fromkeys(ACTIVITIES, 0)
    previous = start
    for r in rows:
        elapsed = r["t"] - previous
        if elapsed <= 0:
            continue
        for state in r["activity"][-elapsed:]:
            seconds[state] += 1
        previous = r["t"]
    return seconds


def _earnings(rows):
    """Estimate gross gains from balance snapshots, excluding visible spending."""
    total = 0.0
    points = [(rows[0]["t"], total)]
    for a, b in zip(rows, rows[1:]):
        total += max(0.0, b["honey"] - a["honey"])
        points.append((b["t"], total))
    return points


def _activity_panel(cv, x, y, seconds):
    cv.pie((x + 70, y + 49), 40, [(seconds[k], col) for k, (_, col) in ACTIVITIES.items()])
    total = sum(seconds.values()) or 1
    for i, (key, (name, col)) in enumerate(ACTIVITIES.items()):
        yy = y + 11 + i * 18
        value = seconds[key]
        cv.d.rectangle((x + 136, yy - 5, x + 146, yy + 5), fill=col)
        cv.d.text((x + 155, yy), name, font=cv.f_small, fill=TEXT, anchor="lm")
        cv.d.text((x + 300, yy), dur(value), font=cv.f_small, fill=TEXT, anchor="rm")
        cv.d.text((x + 374, yy), f"{100 * value / total:.1f}%", font=cv.f_small, fill=TEXT, anchor="rm")


def dashboard(rows, win, extra, start, end):
    """Reduce long histories to at most 360 buckets, preserving spikes and gaps."""
    width = max(10, (end - start + 359) // 360)
    buckets = {}
    previous = None
    for r in win:
        index = max(0, (r["t"] - start - 1) // width)
        bucket = buckets.setdefault(index, [0, 0, {}])
        if previous and 0 < (dt := r["t"] - previous["t"]) <= 30:
            bucket[0] = max(bucket[0], (r["honey"] - previous["honey"]) / dt)
        bucket[1] = max(bucket[1], 100 * r["pollen"] / r["cap"])
        for key, value in (r["buffs"] or {}).items():
            bucket[2][key] = max(value, bucket[2].get(key, 0))
        previous = r
    indices = sorted(buckets)
    buff_samples = [r["buffs"] for r in win if r["buffs"] is not None]
    buffs = []
    for key, label, maximum, always, _ in BUFF_ROWS:
        values = [b.get(key, 0) for b in buff_samples]
        if not values or (not always and not any(values)):
            continue
        buffs.append({"label": label, "max": max(maximum or 1, max(values)),
                      "uptime": 100 * sum(v > 0 for v in values) / len(values),
                      "current": values[-1], "values": [buckets[i][2].get(key, 0) for i in indices]})
    session = [r for r in rows if r["t"] >= int(extra.get("start") or rows[0]["t"])] or [rows[-1]]
    seconds = _times(session, session[0]["t"])
    series = _earnings(session)
    stride = max(1, (len(series) + 179) // 180)
    return {
        "width": width, "times": [min(end, start + (i + 1) * width) for i in indices],
        "rates": [buckets[i][0] for i in indices], "bags": [buckets[i][1] for i in indices],
        "buffs": buffs, "nectars": win[-1]["nec"], "planters": extra.get("planters") or [],
        "session": {"earned": series[-1][1], "seconds": session[-1]["t"] - session[0]["t"],
                    "points": series[:-1:stride] + [series[-1]],
                    "activity": {ACTIVITIES[k][0]: v for k, v in seconds.items()},
                    "kills": session[-1]["kills"]},
    }


def summary(bridge_dir, hours: float = 1.0, tag: str = "", max_points: int = 240, *, expanded=False) -> dict | None:
    """The numbers behind render(), for the app's interactive chart (same window, same earnings and time maths).

    None when there is no data yet. points = [[t, cumulative honey earned], ...] (gains only - a purchase is not
    a loss of income), activity = recorded seconds per state (offline time is not counted)."""
    rows, extra = load(Path(bridge_dir), tag)
    if len(rows) < 3:
        return None
    t1 = rows[-1]["t"]
    t0 = t1 - int(float(hours) * 3600)
    win = [r for r in rows if r["t"] >= t0]
    if len(win) < 2:
        return None
    pts = _earnings(win)
    if len(pts) > max_points:                       # keep the shape, drop points evenly, always keep the last
        step = len(pts) / max_points
        pts = [pts[int(i * step)] for i in range(max_points - 1)] + [pts[-1]]
    earned = pts[-1][1]
    span_h = max(1e-6, (win[-1]["t"] - win[0]["t"]) / 3600)
    secs = _times(win, t0)
    last = win[-1]
    return {
        "t0": t0, "t1": t1, "hours": float(hours), "earned": earned, "hourly": earned / span_h,
        "points": [[int(t), float(v)] for t, v in pts],
        "activity": {ACTIVITIES[k][0]: int(v) for k, v in secs.items()},
        "honey": last["honey"], "pollen": last["pollen"], "capacity": last["cap"], "state": last["state"],
        "player": extra.get("player"), "rejoins": extra.get("rejoins", 0),
        **({"dashboard": dashboard(rows, win, extra, t0, t1)} if expanded else {}),
    }


def render(bridge_dir, hours: float = 1.0, tag: str = "") -> bytes | None:
    bridge = Path(bridge_dir)
    rows, extra = load(bridge, tag)
    if len(rows) < 6:
        return None
    t1 = rows[-1]["t"]
    t0 = t1 - int(hours * 3600)
    win = [r for r in rows if r["t"] >= t0]
    if len(win) < 3:
        return None
    sess_start = int(extra.get("start") or rows[0]["t"])
    sess = [r for r in rows if r["t"] >= sess_start] or rows

    W, H = 1500, 1040
    cv = Canvas(W, H)
    d = cv.d
    LX0, LX1, RX0, RX1 = 16, 1060, 1076, W - 16

    # ---- HONEY/SEC (coloured by what the macro was doing) ----
    cv.panel((LX0, 16, LX1, 300), "HONEY/SEC")
    hps = []
    for a, b in zip(win, win[1:]):
        dt = max(1, b["t"] - a["t"])
        hps.append((b["t"], max(0.0, (b["honey"] - a["honey"]) / dt), b["state"]))
    state_cols = {k: col for k, (_, col) in ACTIVITIES.items()}
    cv.chart((LX0 + 70, 46, LX1 - 20, 272), t0, t1, [(hps, HONEY, state_cols)])

    # ---- BACKPACK ----
    cv.panel((LX0, 316, LX1, 470), "BACKPACK")
    bp = [(r["t"], 100.0 * r["pollen"] / r["cap"], r["state"]) for r in win]
    cv.chart((LX0 + 70, 346, LX1 - 20, 448), t0, t1, [(bp, GREEN, None)], ymax=100, ylabel=lambda v: f"{v:.0f}%", ticks=2)

    # ---- BUFF UPTIME (like Natro): one strip per buff, bar height = stacks, uptime % + average stacks ----
    cv.panel((LX0, 486, LX1, H - 16), "BUFF UPTIME")
    bwin = [r for r in win if r["buffs"] is not None]      # lines written before buff logging existed don't count
    have_any = {k for r in bwin for k in r["buffs"]}
    rows_b = [b for b in BUFF_ROWS if b[0] in have_any or b[3]]
    top, bottom = 516, H - 30
    rh = (bottom - top) / max(1, len(rows_b))
    sx0, sx1 = LX0 + 150, LX1 - 170
    span = max(1, t1 - t0)
    for i, (key, label, mx, _always, col) in enumerate(rows_b):
        y0 = top + i * rh
        yc = y0 + rh / 2
        d.text((LX0 + 14, yc), label, font=cv.f_small, fill=TEXT, anchor="lm")
        d.rectangle((sx0, y0 + 3, sx1, y0 + rh - 3), fill=(32, 34, 44))
        vals = [r["buffs"].get(key, 0) for r in bwin]
        m = mx or max(vals + [1])
        on = 0
        for r, nxt in zip(bwin, bwin[1:] + [None]):
            v = r["buffs"].get(key, 0)
            if v <= 0:
                continue
            on += 1
            xa = sx0 + (sx1 - sx0) * (r["t"] - t0) / span
            xb = sx0 + (sx1 - sx0) * (((nxt or r)["t"] if nxt else r["t"] + 10) - t0) / span
            h = (rh - 8) * min(1.0, v / m)
            d.rectangle((xa, y0 + rh - 4 - h, max(xa + 1, xb), y0 + rh - 4), fill=col)
        up = 100.0 * on / max(1, len(bwin))
        act = [v for v in vals if v > 0]
        avg = sum(act) / len(act) if act else 0
        d.text((sx1 + 12, yc), f"{up:.0f}%" + (f"   avg x{avg:.1f}" if (mx or 1) > 1 and act else ""), font=cv.f_small,
               fill=GREEN if up >= 80 else (HONEY if up >= 30 else SUB), anchor="lm")

    # ---- LAST HOUR ----
    cv.panel((RX0, 16, RX1, 330), "LAST HOUR" if hours == 1 else f"LAST {hours:g} H")
    earned = _earnings(win)[-1][1]
    span_h = max(1e-6, (win[-1]["t"] - win[0]["t"]) / 3600)
    y = cv.kv(RX0 + 10, 46, [("Est. Honey Earned", short(earned), HONEY), ("Est. Hourly Average", short(earned / span_h), None)], RX1 - RX0 - 20)
    _activity_panel(cv, RX0, y, _times(win, t0))
    cv.chart((RX0 + 60, y + 108, RX1 - 14, 304), t0, t1, [([(r["t"], r["honey"], r["state"]) for r in win], HONEY, state_cols)],
             ymin=min(r["honey"] for r in win), ymax=max(r["honey"] for r in win) or 1, ticks=3)

    # ---- SESSION ----
    cv.panel((RX0, 346, RX1, 640), "SESSION")
    gains = _earnings(sess)
    y = cv.kv(RX0 + 10, 376, [("Current Honey", short(sess[-1]["honey"]), HONEY),
                              ("Est. Session Earnings", short(gains[-1][1]), None),
                              ("Session Time", dur(sess[-1]["t"] - sess[0]["t"]), None)], RX1 - RX0 - 20)
    _activity_panel(cv, RX0, y, _times(sess, sess[0]["t"]))
    cv.chart((RX0 + 60, y + 105, RX1 - 14, 614), sess[0]["t"], sess[-1]["t"],
             [(gains, BLUE, None)], ticks=3)

    # ---- NECTARS now ----
    cv.panel((RX0, 656, RX1, 770), "NECTARS")
    cur = win[-1]["nec"]
    step = (RX1 - RX0) / 5
    for i, n in enumerate(NECTARS):
        cv.ring((RX0 + step * (i + 0.5), 712), 22, cur[i], NECTAR_COL[n], n)

    # ---- PLANTERS ----
    cv.panel((RX0, 786, RX1, 880), "PLANTERS")
    pls = extra.get("planters") or []
    if not pls:
        d.text(((RX0 + RX1) / 2, 840), "none", font=cv.f, fill=SUB, anchor="mm")
    for i, p in enumerate(pls[:3]):
        x = RX0 + (RX1 - RX0) * (i + 0.5) / 3
        d.text((x, 826), str(p.get("type", "?")), font=cv.f_small, fill=TEXT, anchor="mm")
        d.text((x, 844), str(p.get("field", "")), font=cv.f_small, fill=SUB, anchor="mm")
        gr = float(p.get("growth") or 0)
        d.text((x, 862), "Ready" if gr >= 1 else f"{gr * 100:.0f}%", font=cv.f_small, fill=GREEN if gr >= 1 else TEXT, anchor="mm")

    # ---- STATS ----
    cv.panel((RX0, 896, RX1, H - 16), "STATS")
    kills = sess[-1]["kills"] - sess[0]["kills"]
    y = cv.kv(RX0 + 10, 926, [("Boss / Mob Kills", str(max(0, kills)), None),
                              ("Rejoins", str(extra.get("rejoins", 0)), None),
                              ("Player", str(extra.get("player", "?")), None)], RX1 - RX0 - 20)
    d.text(((RX0 + RX1) / 2, H - 30), "Pollenix StatMonitor  •  " + datetime.fromtimestamp(t0).strftime("%H:%M")
           + " - " + datetime.fromtimestamp(t1).strftime("%H:%M  %d.%m.%Y"), font=cv.f_small, fill=HONEY, anchor="mm")

    out = io.BytesIO()
    cv.im.save(out, "PNG")
    return out.getvalue()


if __name__ == "__main__":       # quick look with fake data: python statmonitor.py <dir>
    import random
    import sys
    p = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    now = int(time.time())
    honey, pollen, lines = 600e9, 0.0, []
    state = "G"
    for i in range(3 * 360):
        t = now - (3 * 360 - i) * 10
        if state == "G":
            pollen += random.uniform(2e5, 5e5)
            honey += random.uniform(0, 2e6)
            if pollen > 55e6 * 0.95:
                state = "C"
        elif state == "C":
            moved = min(pollen, 6e6)
            pollen -= moved
            honey += moved * 18
            if pollen <= 0:
                state = "O"
        else:
            state = "G"
        nec = [max(0, 80 - i * 0.02), 60, 40, 30 + (i % 300) / 10, 5]
        bf = "|".join(x for x in [f"Haste={1 + i % 10}", "Focus=10" if i % 50 < 35 else "", "BombCombo=%d" % (i % 11) if i % 11 else "",
                                      "BalloonAura=1" if i % 120 < 90 else "", "Melody=1" if i % 40 < 10 else "", "FieldBoost=%d" % (1 + i % 3) if i % 200 < 60 else ""] if x)
        lines.append(",".join(str(x) for x in [t, int(honey), int(pollen), int(55e6), state, *[f"{v:.0f}" for v in nec], i // 300, bf]))
    (p / "stats_log.csv").write_text("\n".join(lines))
    (p / "stats_extra.json").write_text(json.dumps({"start": now - 3 * 3600, "rejoins": 1, "player": "AbsoluteLucky",
                                                    "planters": [{"type": "Blue Clay", "field": "Pine Tree Forest", "growth": 0.62},
                                                                 {"type": "Tacky", "field": "Coconut Field", "growth": 1.0}]}))
    png = render(p, 1)
    (p / "statmonitor_test.png").write_bytes(png)
    print("ok", len(png))
