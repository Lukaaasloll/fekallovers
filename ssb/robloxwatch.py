"""Roblox reader for the Vesper Hub watchdog: watches every Roblox window by itself, Pollenix not needed.

For each RobloxPlayerBeta process:
  * its account: the user id from the game's own log file (%LOCALAPPDATA%\\Roblox\\logs, the line
    "Report game_join_loadtime: placeid:..., userid:...")
  * "not responding": Windows marks the window hung (IsHungAppWindow)
  * "lost connection": the log has a disconnect line and no join after it
  * "out of memory": the game's scripts fail with "not enough memory" (after hours; only a restart helps)
Watch turns those snapshots into actions (rejoin one account, alerts) with grace periods and retry limits.
Nothing here prints server addresses or links.
"""
from __future__ import annotations

import calendar
import os
import re
import sys
import time
from pathlib import Path

try:
    import psutil
except ImportError:          # the Hub still runs; the reader just reports itself unavailable
    psutil = None

EXE = "robloxplayerbeta.exe"
LOG_DIR = Path(os.path.expandvars(r"%LOCALAPPDATA%\Roblox\logs"))
RE_USER = re.compile(r"userid:(\d+)", re.I)
RE_PLACE = re.compile(r"placeid:(\d+)", re.I)
RE_LOST = re.compile(r"Disconnection Notification|Disconnect reason received|\[FLog::Network\] Connection lost\b|"
                     r"Lost connection with reason")
RE_REASON = re.compile(r"[Rr]eason(?: received)?:? ?(\d+)")
RE_FILE_TIME = re.compile(r"_(\d{8}T\d{6})Z_")
RE_LINE_TIME = re.compile(r"^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)")

HUNG_AFTER = 90      # window not responding this long (s)
LOST_AFTER = 60      # lost connection and no rejoin of its own this long
GONE_AFTER = 30      # an account's Roblox closed while other Roblox windows still run
GRACE = 240          # a fresh Roblox (or one we just relaunched) gets this long to load
SPACING = 600        # between two rejoins of one account
MAX_TRIES = 3        # rejoins in a row before giving up (reset once the account runs fine)


def _line_time(line: str, fallback: float) -> float:
    m = RE_LINE_TIME.match(line)
    if not m:
        return fallback
    try:
        return float(calendar.timegm(time.strptime(m.group(1), "%Y-%m-%dT%H:%M:%S")))
    except ValueError:
        return fallback


class LogTail:
    """Reads one Roblox log file incrementally and keeps the account and connection state."""

    def __init__(self, path: Path):
        self.path = path
        self.pos = 0
        self.user: str | None = None
        self.place: str | None = None
        self.lost_at: float | None = None
        self.lost_why = ""
        self.oom_at: float | None = None      # the game's Lua ran out of memory (only a restart clears it)

    def feed(self, text: str, now: float) -> None:
        for line in text.splitlines():
            if "game_join_loadtime" in line:
                u, p = RE_USER.search(line), RE_PLACE.search(line)
                if u:
                    self.user = u.group(1)
                if p:
                    self.place = p.group(1)
                self.lost_at, self.lost_why = None, ""
            elif "! Joining game" in line or "SessionTransitionFSM] Teleported" in line or "initiateTeleport" in line:
                self.lost_at, self.lost_why = None, ""     # a teleport (lobby <-> match) is not a lost connection
            elif "not enough memory" in line and self.oom_at is None:
                self.oom_at = _line_time(line, now)
            elif RE_LOST.search(line) and self.lost_at is None:
                self.lost_at = _line_time(line, now)
                m = RE_REASON.search(line)
                self.lost_why = m.group(1) if m else ""

    def update(self, now: float | None = None) -> None:
        now = time.time() if now is None else now
        try:
            size = self.path.stat().st_size
            if size < self.pos:
                self.pos = 0
            if size == self.pos:
                return
            with open(self.path, "rb") as f:
                f.seek(self.pos)
                data = f.read(size - self.pos)
        except OSError:
            return
        cut = data.rfind(b"\n")
        if cut < 0:
            return              # wait for the line to finish
        self.pos += cut + 1
        self.feed(data[:cut].decode("utf-8", "replace"), now)


def _hung_pids() -> set[int]:
    if sys.platform != "win32":
        return set()
    import ctypes
    user32 = ctypes.windll.user32
    hung: set[int] = set()
    proc = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)

    def cb(hwnd, _):
        if user32.IsWindowVisible(hwnd) and user32.IsHungAppWindow(hwnd):
            pid = ctypes.c_ulong()
            user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
            hung.add(pid.value)
        return True

    user32.EnumWindows(proc(cb), 0)
    return hung


def _log_by_time(created: float, logs: list[Path]) -> Path | None:
    best, gap = None, 20.0
    for lp in logs:
        m = RE_FILE_TIME.search(lp.name)
        if not m:
            continue
        t = calendar.timegm(time.strptime(m.group(1), "%Y%m%dT%H%M%S"))
        if abs(t - created) < gap:
            best, gap = lp, abs(t - created)
    return best


class Reader:
    """Snapshots of the running Roblox windows."""

    def __init__(self, log_dir: Path = LOG_DIR):
        self.log_dir = log_dir
        self.tails: dict[Path, LogTail] = {}
        self.pid_log: dict[int, Path] = {}

    @property
    def available(self) -> bool:
        return psutil is not None and sys.platform == "win32"

    def _log_for(self, proc, created: float, logs: list[Path]) -> Path | None:
        try:
            for f in proc.open_files():
                name = os.path.basename(f.path).lower()
                if name.endswith(".log") and "player" in name:
                    return Path(f.path)
        except Exception:
            pass
        return _log_by_time(created, logs)

    def snapshot(self, now: float | None = None) -> list[dict] | None:
        """None when the reader can't run here; otherwise one dict per Roblox process."""
        if not self.available:
            return None
        now = time.time() if now is None else now
        procs = []
        for p in psutil.process_iter(["pid", "name", "create_time"]):
            if (p.info.get("name") or "").lower() == EXE:
                procs.append(p)
        hung = _hung_pids()
        logs = []
        if any(p.info["pid"] not in self.pid_log for p in procs):
            try:
                logs = [lp for lp in self.log_dir.glob("*Player*.log")]
            except OSError:
                logs = []
        out, alive = [], set()
        for p in procs:
            pid, created = p.info["pid"], float(p.info.get("create_time") or 0)
            alive.add(pid)
            path = self.pid_log.get(pid) or self._log_for(p, created, logs)
            tail = None
            if path:
                self.pid_log[pid] = path
                tail = self.tails.setdefault(path, LogTail(path))
                tail.update(now)
            out.append({"pid": pid, "started": created, "hung": pid in hung,
                        "user": tail.user if tail else None, "place": tail.place if tail else None,
                        "lost_at": tail.lost_at if tail else None, "lost_why": tail.lost_why if tail else "",
                        "oom_at": tail.oom_at if tail else None})
        for pid in [k for k in self.pid_log if k not in alive]:
            self.tails.pop(self.pid_log.pop(pid), None)
        return out


class Watch:
    """Per account state machine. step() returns actions:
       ("rejoin", name, pid or None, reason)  close that Roblox (pid) and join the private server again
       ("gave_up", name, reason)               MAX_TRIES rejoins did not help
       ("ok", name)                            runs fine again after a problem
       ("all_closed",)                         every Roblox closed at once (you closed them): no rejoin
       ("wrong_account", name, other)          the rejoin for name started Roblox as another account (its Chrome
                                               profile is signed in to that one): no more rejoins for name
    """

    def __init__(self):
        self.acc: dict[str, dict] = {}
        self.all_closed_noted = False
        self.known_pids: set[int] = set()
        self.pending: dict[str, float] = {}     # account -> when we rejoined it (waiting for its new Roblox)

    def _state(self, name: str) -> dict:
        return self.acc.setdefault(name, {"pid": None, "started": 0.0, "hung_since": None, "gone_since": None,
                                          "last_action": -1e9, "tries": 0, "troubled": False, "gave_up": False})

    def _problem(self, st: dict, name: str, pid, reason: str, now: float, out: list) -> None:
        st["troubled"] = True
        if st["tries"] >= MAX_TRIES:
            if not st["gave_up"]:
                st["gave_up"] = True
                out.append(("gave_up", name, reason))
            return
        if now - st["last_action"] < SPACING:
            return
        st["tries"] += 1
        st["last_action"] = now
        self.pending[name] = now
        out.append(("rejoin", name, pid, reason))

    def step(self, snap: list[dict], now: float, names: dict[str, str]) -> list[tuple]:
        """snap: Reader.snapshot(); names: {user id: account name} of the accounts to watch."""
        out: list[tuple] = []
        seen: dict[str, dict] = {}
        for inst in snap:
            name = names.get(str(inst.get("user"))) if inst.get("user") else None
            if name and (name not in seen or inst["started"] > seen[name]["started"]):
                seen[name] = inst
        if snap:
            self.all_closed_noted = False
        # which account did our rejoin really start? (a Chrome profile signed in to the wrong Roblox account)
        for inst in snap:
            if inst["pid"] in self.known_pids or not inst.get("user"):
                continue
            self.known_pids.add(inst["pid"])
            who = names.get(str(inst["user"]))
            waiting = [n for n, t in self.pending.items() if now - t < GRACE + 120]
            if who in self.pending:
                self.pending.pop(who, None)
            elif waiting and len(waiting) == 1:
                name = waiting[0]
                self.pending.pop(name, None)
                st = self._state(name)
                st.update(tries=MAX_TRIES, gave_up=True, troubled=True)
                out.append(("wrong_account", name, who or f"user {inst['user']}"))
        self.known_pids &= {i["pid"] for i in snap}
        for n in [n for n, t in self.pending.items() if now - t >= GRACE + 120]:
            self.pending.pop(n, None)
        for name, inst in seen.items():
            st = self._state(name)
            st["gone_since"] = None
            if st["pid"] != inst["pid"]:
                st.update(pid=inst["pid"], started=inst["started"], hung_since=None)
            loading = now - max(st["last_action"], inst["started"]) < GRACE
            problem = None
            if inst.get("hung"):
                st["hung_since"] = st["hung_since"] or now
                if now - st["hung_since"] >= HUNG_AFTER:
                    problem = "not responding"
            else:
                st["hung_since"] = None
            lost = inst.get("lost_at")
            if not problem and inst.get("oom_at"):
                problem = "out of memory"
            if not problem and lost and now - lost >= LOST_AFTER:
                problem = "lost connection" + (f" ({inst.get('lost_why')})" if inst.get("lost_why") else "")
            if problem and not loading:
                self._problem(st, name, inst["pid"], problem, now, out)
            elif not problem and not loading and st["troubled"]:
                st.update(troubled=False, tries=0, gave_up=False)
                out.append(("ok", name))
        relaunching = any(now - st["last_action"] < GRACE for st in self.acc.values())
        for name, st in self.acc.items():
            if name in seen or st["pid"] is None:
                continue
            if not snap and relaunching:
                continue            # we closed it ourselves and the new Roblox is still starting
            if not snap:
                # every Roblox closed at the same time = you closed them: forget them, no rejoin
                st.update(pid=None, gone_since=None, hung_since=None)
                if not self.all_closed_noted:
                    self.all_closed_noted = True
                    out.append(("all_closed",))
                continue
            st["gone_since"] = st["gone_since"] or now
            if now - st["gone_since"] >= GONE_AFTER and now - st["last_action"] >= GRACE:
                self._problem(st, name, None, "Roblox closed or crashed", now, out)
        return out
