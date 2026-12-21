"""
Vesper Hub (VesperHub.exe, was SSB.exe) - the SSB Discord bot with a window (WebView2: ui.html), tray icon, accounts,
StatMonitor, watchdog, settings, log. Falls back to the plain Tk window (ssb_tk.py) when WebView2 can't start.
Unchanged technical names: the ssb/ folder, the ssb-latest release tag, settings.txt, notify.json.

Files live next to VesperHub.exe: settings.txt (bot token, owner id), notify.json (everything else).
"""
import asyncio
import base64
import json
import os
import subprocess
import sys
import threading
import time
from pathlib import Path

# ---------------------------------------------------------------- log (shown in the Log page)
LOG: list[str] = []
_LOG_LOCK = threading.Lock()


class _Tee:
    def __init__(self, orig):
        self.orig, self.buf = orig, ""

    def write(self, s):
        if not s:
            return
        with _LOG_LOCK:
            self.buf += s
            while "\n" in self.buf:
                line, self.buf = self.buf.split("\n", 1)
                LOG.append(time.strftime("%H:%M:%S  ") + line)
                if len(LOG) > 2000:
                    del LOG[:500]
        try:
            if self.orig:
                self.orig.write(s)
        except Exception:
            pass

    def flush(self):
        pass


sys.stdout = _Tee(sys.stdout)
sys.stderr = _Tee(sys.stderr)

import bot as ssb  # noqa: E402

APP_DIR = ssb.HERE
SETTINGS = APP_DIR / "settings.txt"
_ACCOUNT_LOCK = threading.Lock()
RES_DIR = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent))


def chrome_profiles() -> list[dict]:
    out = []
    try:
        for d in sorted(ssb.CHROME_DATA.iterdir()):
            if d.is_dir() and (d.name == "Default" or d.name.startswith("Profile ")):
                name = d.name
                try:
                    prefs = json.loads((d / "Preferences").read_text(encoding="utf-8", errors="replace"))
                    name = prefs.get("profile", {}).get("name") or name
                except Exception:
                    pass
                out.append({"folder": d.name, "name": name})
    except Exception:
        pass
    return out


def startup_file() -> Path:
    return Path(os.path.expandvars(r"%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup")) / "VesperHub.cmd"


OLD_STARTUP = Path(os.path.expandvars(r"%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup")) / "SSB.cmd"
EXE_NAME = "VesperHub.exe"


def fresh_env() -> dict:
    """The environment for a NEW copy of the app. PyInstaller's onefile exe tells its children where it unpacked
    itself (_MEI* / _PYI_*): a restarted / updated SSB.exe that inherits that reuses the OLD temp folder, which
    disappears when the old copy exits -> "Failed to load Python DLL ... python312.dll" (seen after Update)."""
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith(("_MEI", "_PYI"))}
    env["PYINSTALLER_RESET_ENVIRONMENT"] = "1"
    return env


def restart_app():
    args = [sys.executable] if getattr(sys, "frozen", False) else [sys.executable, os.path.abspath(__file__)]
    subprocess.Popen(args, cwd=str(APP_DIR), env=fresh_env())
    os._exit(0)


# ---------------------------------------------------------------- the bot in a background thread
class Runner:
    def __init__(self):
        self.loop = None
        self.thread = None
        self.used = False

    def start(self) -> str:
        if self.thread and self.thread.is_alive():
            return "already running"
        if self.used:
            restart_app()
        if not ssb.TOKEN or not ssb.OWNER_ID:
            return "Add the bot token and your Discord user id in Settings first."
        self.used = True

        def run():
            self.loop = asyncio.new_event_loop()
            asyncio.set_event_loop(self.loop)
            try:
                self.loop.run_until_complete(ssb.bot.start(ssb.TOKEN))
            except Exception as e:
                print("Bot stopped:", repr(e))

        self.thread = threading.Thread(target=run, daemon=True)
        self.thread.start()
        return "starting"

    def stop(self):
        if self.loop and self.thread and self.thread.is_alive():
            asyncio.run_coroutine_threadsafe(ssb.bot.close(), self.loop)

    def call(self, coro_fn, *args, timeout=25):
        if self.loop and self.thread and self.thread.is_alive():
            return asyncio.run_coroutine_threadsafe(coro_fn(*args), self.loop).result(timeout)
        return None

    @property
    def status(self) -> str:
        if self.thread and self.thread.is_alive():
            return "online" if ssb.bot.is_ready() else "connecting"
        return "stopped"


RUN = Runner()

# ---------------------------------------------------------------- updates (GitHub release "ssb-latest")
RELEASE_API = "https://api.github.com/repos/Lukaaasloll/fekallovers/releases/tags/ssb-latest"
def build_id() -> str:
    try:
        return (RES_DIR / "build_id.txt").read_text(encoding="utf-8").strip()
    except Exception:
        return "dev"


def _waiting_updates() -> list[Path]:
    """Downloaded updates next to the exe (VesperHub_next*.exe; SSB_next*.exe / SSB_update.exe from older builds),
    newest first."""
    found = list(APP_DIR.glob("VesperHub_next*.exe")) + list(APP_DIR.glob("SSB_next*.exe"))
    found += [APP_DIR / "SSB_update.exe"] if (APP_DIR / "SSB_update.exe").exists() else []
    return sorted(found, key=lambda p: p.stat().st_mtime, reverse=True)


def apply_update_if_waiting():
    """A downloaded update next to SSB.exe: a tiny script waits until this process is gone, moves the update over
    the running exe (whatever it is called) and starts it again. Leftover older downloads are deleted."""
    if not getattr(sys, "frozen", False):
        return
    me = Path(sys.executable).resolve()
    try:
        my_time = me.stat().st_mtime
    except OSError:
        my_time = 0
    ups = []
    for p in _waiting_updates():
        if p.resolve() == me:
            continue
        try:
            stale = p.stat().st_mtime <= my_time        # older than this copy: a leftover, never a downgrade
        except OSError:
            stale = True
        if stale:
            try:
                p.unlink()
            except OSError:
                pass
        else:
            ups.append(p)
    # the app is VesperHub.exe now: a copy started under another name (SSB.exe, a downloaded *_next_*.exe)
    # moves itself there, and its old file goes
    wrong_name = me.name.lower() != EXE_NAME.lower()
    if not ups and not wrong_name:
        return
    target = APP_DIR / EXE_NAME
    if ups:
        new, old = ups[0], ups[1:]
        if wrong_name:
            old = old + [me]
    else:
        new, old = me, []
    me = target
    script = APP_DIR / "ssb_update.cmd"
    lines = ["@echo off", 'cd /d "%~dp0"', ":wait", "timeout /t 1 /nobreak >nul",
             f'move /y "{new.name}" "{me.name}" >nul 2>&1 || goto wait']
    lines += [f'del /q "{p.name}" >nul 2>&1' for p in old]
    lines += [f'start "" "{me.name}"', '(goto) 2>nul & del "%~f0"']
    script.write_text("\r\n".join(lines) + "\r\n", encoding="utf-8")
    subprocess.Popen(["cmd", "/c", str(script)], cwd=str(APP_DIR), env=fresh_env(),
                     creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    os._exit(0)


def check_update() -> dict:
    import urllib.request
    req = urllib.request.Request(RELEASE_API, headers={"User-Agent": "SSB", "Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(req, timeout=15) as r:
        rel = json.loads(r.read().decode())
    body = rel.get("body") or ""
    latest = body.split("Built from ", 1)[1].split(".")[0].strip() if "Built from " in body else ""
    assets = {a.get("name", "").lower(): a for a in rel.get("assets", [])}
    asset = assets.get("vesperhub.exe") or assets.get("ssb.exe")
    return {"latest": latest, "current": build_id(), "url": asset and asset.get("browser_download_url"),
            "newer": bool(latest and asset and latest != build_id() and build_id() != "dev")}


def download_update(url: str):
    """To a NEW file name every time (VesperHub_next_<time>.exe): replacing an existing SSB_update.exe failed with
    "access denied" when that very file was the one running."""
    import urllib.request
    target = APP_DIR / f"VesperHub_next_{int(time.time())}.exe"
    tmp = target.with_suffix(".part")
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "SSB"}), timeout=120) as r, open(tmp, "wb") as f:
        while True:
            chunk = r.read(1 << 16)
            if not chunk:
                break
            f.write(chunk)
    tmp.rename(target)


# ---------------------------------------------------------------- the bot's own name and picture
class Identity:
    """Display name + avatar URL of the logged-in bot, plain strings only (never Discord objects or the token).
    Read from ssb.bot.user whenever the page asks; about once a minute it is also re-fetched through the running
    client (outside the UI thread) so a rename / new picture shows without a restart. A failed fetch keeps the
    last known identity; a different bot id replaces it at once (never shows another bot's profile)."""
    def __init__(self):
        self._lock = threading.Lock()
        self._data = {"id": "", "name": "", "avatar": ""}
        self._next = 0.0
        self._busy = False

    @staticmethod
    def from_user(u) -> dict:
        if u is None:
            return {}
        name = getattr(u, "global_name", None) or getattr(u, "display_name", None) or getattr(u, "name", None) or ""
        av = ""
        try:
            av = str(u.display_avatar.url)              # the default avatar when the picture was removed
        except Exception:
            pass
        return {"id": str(getattr(u, "id", "") or ""), "name": str(name)[:80], "avatar": av}

    def update(self, info: dict):
        if not info or not info.get("id"):
            return
        with self._lock:
            if info["id"] != self._data["id"]:
                self._data = {"id": info["id"], "name": "", "avatar": ""}
            if info.get("name"):
                self._data["name"] = info["name"]
            if info.get("avatar"):
                self._data["avatar"] = info["avatar"]

    def get(self) -> dict:
        try:
            if ssb.bot.is_ready() and ssb.bot.user:
                cur = self.from_user(ssb.bot.user)
                with self._lock:
                    known = self._data["id"] == cur.get("id")
                if not known:
                    self.update(cur)
        except Exception:
            pass
        self.maybe_refresh()
        with self._lock:
            return dict(self._data)

    def maybe_refresh(self):
        if self._busy or time.time() < self._next or RUN.status != "online":
            return
        self._busy, self._next = True, time.time() + 60

        def work():
            try:
                uid = ssb.bot.user.id

                async def fetch():
                    return await ssb.bot.fetch_user(uid)
                self.update(self.from_user(RUN.call(fetch, timeout=15)))
            except Exception:
                self._next = time.time() + 120        # Discord unreachable / rate limited: try again later
            finally:
                self._busy = False
        threading.Thread(target=work, daemon=True).start()


IDENTITY = Identity()


class RobloxAvatars:
    """Head shots from Roblox's public thumbnail API by user id: batched, cached per id for an hour, no cookies."""
    API = "https://thumbnails.roblox.com/v1/users/avatar-headshot?size=150x150&format=Png&isCircular=false&userIds="

    def __init__(self, fetch=None):
        self._cache: dict[str, tuple[float, str]] = {}
        self._fetch = fetch or self._http

    @staticmethod
    def _http(url: str) -> dict:
        import urllib.request
        req = urllib.request.Request(url, headers={"User-Agent": "VesperHub"})
        with urllib.request.urlopen(req, timeout=10) as r:
            return json.loads(r.read().decode())

    def get(self, ids) -> dict:
        now = time.time()
        ids = [str(i) for i in ids if str(i).isdigit()]
        want = [i for i in ids if i not in self._cache or now - self._cache[i][0] > 3600]
        if want:
            try:
                data = self._fetch(self.API + ",".join(want[:100]))
                for e in data.get("data", []):
                    url = e.get("imageUrl") or ""
                    if e.get("state") == "Completed" and url.startswith("https://"):
                        self._cache[str(e.get("targetId"))] = (now, url)
            except Exception:
                pass                                   # offline: initials in the page
        return {i: self._cache[i][1] for i in ids if i in self._cache}


class BeeFaces(RobloxAvatars):
    """Public thumbnails for the exact faceplate textures in the player's hive."""
    API = "https://thumbnails.roblox.com/v1/assets?size=150x150&format=Png&isCircular=false&assetIds="


AVATARS = RobloxAvatars()
BEE_FACES = BeeFaces()


class Activity:
    """Real per-account events for the account pages: online / offline / disconnected and farm on / off, from
    the heartbeats every few seconds (the app log rarely names an account). Kept in events_hub.json next to the
    exe so the history survives a restart."""
    FILE = "events_hub.json"

    def __init__(self, path: Path | None = None):
        self._lock = threading.Lock()
        self._path = path or (APP_DIR / self.FILE)
        self._last: dict[str, tuple] = {}
        self.events: list[dict] = []
        try:
            data = json.loads(self._path.read_text(encoding="utf-8"))
            self.events = [e for e in data.get("events", []) if isinstance(e, dict)][-500:]
            self._last = {k: tuple(v) for k, v in data.get("last", {}).items()}
        except Exception:
            pass

    def _add(self, name, kind, text, t=None):
        t = t or time.time()
        self.events.append({"t": t, "time": time.strftime("%H:%M:%S", time.localtime(t)), "account": name, "kind": kind, "text": text})
        if len(self.events) > 500:
            del self.events[:-500]

    def scan(self, accs: list[dict]):
        changed = False
        with self._lock:
            for a in accs:
                st = "disconnected" if a.get("disconnected") else ("online" if a["age"] < 120 else "offline")
                farm = bool(a.get("farm")) and st == "online"
                prev = self._last.get(a["name"])
                if prev != (st, farm):
                    changed = True
                    pst, pfarm = prev if prev else (None, False)
                    n = a["name"]
                    if st != pst:
                        if st == "online":
                            self._add(n, "Connection", f"{n} is online" + (" again" if pst else ""))
                        elif st == "disconnected":
                            self._add(n, "Connection", f"{n} was disconnected")
                        elif pst:                       # first sight of an old heartbeat isn't news
                            self._add(n, "Connection", f"{n} went offline (no heartbeat)")
                    if farm != pfarm and (st == "online" or pfarm):
                        self._add(n, "Farming", f"{n} started farming" if farm else f"{n} stopped farming")
                    self._last[n] = (st, farm)
            if changed:
                try:
                    self._path.write_text(json.dumps({"events": self.events, "last": self._last}), encoding="utf-8")
                except Exception:
                    pass

    def recent(self, limit=300) -> list[dict]:
        with self._lock:
            return list(self.events[-limit:])


ACTIVITY = Activity()


def _activity_loop():
    while True:
        try:
            ACTIVITY.scan(ssb.accounts())
        except Exception:
            pass
        time.sleep(5)


def _num(v):
    try:
        f = float(v)
        return f if f == f else None
    except (TypeError, ValueError):
        return None


def _status_fields(lines) -> dict:
    """Pick field / route / farm out of Pollenix's status lines (Now: ..., Farm running, field X, Route: ...)."""
    out = {}
    for line in lines or []:
        line = str(line)
        if line.startswith("Now: "):
            out["now"] = line[5:]
        elif line.startswith("Farm ") and ", field " in line:
            out["field"] = line.split(", field ", 1)[1]
        elif line.startswith("Route: "):
            out["route"] = line[7:]
        elif line.startswith("Last error: "):
            out["error"] = line[12:]
    return out


# ---------------------------------------------------------------- what the page calls (window.pywebview.api.*)
def _night_reports(bridge, name):
    """Only return the selected account's public summaries, never its job or session IDs."""
    if not name or not name.replace("_", "").isalnum():
        return None
    try:
        raw = json.loads((bridge / f"overnight_{name}.json").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(raw, dict) or raw.get("account") != name:
        return None
    result = {}
    for key in ("night", "prior"):
        row = raw.get(key)
        if isinstance(row, dict) and isinstance(row.get("day"), str) and isinstance(row.get("seconds"), (int, float)):
            result[key] = row
    return result if "night" in result else None


class Api:
    # no public attributes besides the methods: pywebview walks the js_api object and a Window in it broke the
    # whole bridge (the page showed, every call failed - no accounts, "Bot stopped")
    _window = None
    _mini = None

    def mini(self, on):
        """on: the small always-on-top view instead of the big window; off: back to the big one."""
        if not (self._window and self._mini):
            return
        if on:
            self._mini.show()
            self._window.hide()
            self._shown = False
        else:
            self._mini.hide()
            self._window.show()
            self._shown = True
            try:
                self._window.restore()
            except Exception:
                pass

    _shown = True

    def open_account(self, name):
        """Mini view: a click on an account opens the big window right on that account's page."""
        self.mini(False)
        if self._window:
            try:
                self._window.evaluate_js("window.hubOpenAccount && window.hubOpenAccount(" + json.dumps(str(name)) + ")")
            except Exception:
                pass

    def visible(self):
        return self._shown

    def mini_hide(self):
        if self._mini:
            self._mini.hide()

    def state(self, log_from: int = 0):
        cfg = ssb.bot.cfg
        hidden = set(cfg.get("hidden_accounts", []))
        hidden_keys = {n.casefold() for n in hidden}
        accs = []
        seen = set()
        for a in ssb.accounts():
            key = a["name"].casefold()
            if key in hidden_keys or key in seen:
                continue
            seen.add(key)
            c = ssb.account_settings(a["name"])
            hn = _num(a.get("honey"))
            accs.append({
                "name": a["name"], "honey": ssb.fmt_num(hn) if hn is not None else "\u2014", "honeyN": hn,
                "farm": bool(a.get("farm")),
                "state": "disconnected" if a.get("disconnected") else ("online" if a["age"] < 120 else "offline"),
                "seen": ssb.fmt_age(a["age"]), "ageS": int(a["age"]), "watch": c.get("watch", True),
                "chrome": c.get("chrome_profile") or "", "ownLink": bool(c.get("link")),
                "userId": str(a.get("user") or ""),
            })
        # A saved profile is visible before first launch, but is never a heartbeat
        # for the watchdog, stats or Discord commands.
        for name, c in cfg.get("accounts", {}).items():
            if not c.get("managed") or name.casefold() in hidden_keys or name.casefold() in seen:
                continue
            accs.append({"name": name, "honey": "\u2014", "honeyN": None, "farm": False,
                         "state": "offline", "pending": True, "seen": "Never", "ageS": None,
                         "watch": c.get("watch", True), "chrome": c.get("chrome_profile", ""),
                         "ownLink": bool(c.get("link")), "userId": ""})
        with _LOG_LOCK:
            total = len(LOG)
            lines = [] if log_from < 0 else (LOG[log_from:] if log_from <= total else LOG[-300:])
        me = IDENTITY.get()
        if log_from >= 0:
            ACTIVITY.scan(ssb.accounts())
        return {"events": ACTIVITY.recent() if log_from >= 0 else [], "bot": RUN.status, "user": me.get("name", ""), "botName": me.get("name", ""), "botAvatar": me.get("avatar", ""),
                "botId": me.get("id", ""), "hasToken": bool(ssb.TOKEN and ssb.OWNER_ID),
                "accounts": accs, "hidden": sorted(hidden), "log": lines, "logEnd": total}

    def bot(self, cmd):
        if cmd == "start":
            return RUN.start()
        if cmd == "stop":
            RUN.stop()
            return "stopping"
        if cmd == "restart":
            threading.Timer(0.3, restart_app).start()
            return "restarting"

    def action(self, name, act, arg=None):
        try:
            if act in ("login", "launch"):
                with _ACCOUNT_LOCK:
                    if act == "launch" and any(a["name"].casefold() == name.casefold() and
                                               ssb.account_alive(a, 120) for a in ssb.accounts()):
                        return {"ok": False, "text": f"{name} is already online."}
                    ok, text = ssb.open_roblox(name, act)
                return {"ok": ok, "text": text}
            if act in ("status", "stats"):
                return ssb.account_call_sync(name, act)
            if act == "farm":
                return ssb.account_call_sync(name, "farm", bool(arg))
            if act == "rejoin":
                r = RUN.call(ssb.rejoin_account, name, "rejoin asked")
                return {"ok": bool(r and r[0]), "text": r[1] if r else "Start the bot first."}
            if act == "rejoin_all":
                r = RUN.call(ssb.rejoin, "rejoin asked")
                return {"ok": bool(r), "text": "Restarting Roblox and joining your private server." if r else
                        ("Start the bot first." if r is None else "No private server link saved yet.")}
            if act == "forget":
                h = ssb.bot.cfg.setdefault("hidden_accounts", [])
                if name not in h:
                    h.append(name)
                ssb.bot.save()
                return {"ok": True, "text": f"{name} hidden. Bring it back in Settings."}
        except Exception as e:
            return {"ok": False, "text": str(e)}
        return {"ok": False, "text": "?"}

    def account(self, name):
        c = ssb.account_settings(name)
        return {"watch": c.get("watch", True), "chrome": c.get("chrome_profile", ""), "hasLink": bool(c.get("link")),
                "profiles": chrome_profiles()}

    def avatars(self, ids):
        """{userId: headshot url} for the cards (cached; missing ids -> initials in the page)."""
        return AVATARS.get(ids or [])

    def bee_faces(self, ids):
        return BEE_FACES.get(ids or [])

    def account_detail(self, name, hours=1):
        """Everything the account page shows that doesn't need the game to answer (works offline too)."""
        a = next((x for x in ssb.accounts() if x["name"] == name), None)
        c = ssb.account_settings(name)
        out = {"name": name, "found": a is not None, "watch": c.get("watch", True), "chrome": c.get("chrome_profile", ""),
               "ownLink": bool(c.get("link")), "server": ("Own private server" if c.get("link") else
                                                          ("Private server" if ssb.bot.cfg.get("private_link") else None))}
        if a:
            out["nights"] = _night_reports(ssb.POLLENIX_BRIDGE, name)
            out.update(state="disconnected" if a.get("disconnected") else ("online" if a["age"] < 120 else "offline"),
                       ageS=int(a["age"]), seen=ssb.fmt_age(a["age"]), honeyN=_num(a.get("honey")), farm=bool(a.get("farm")),
                       userId=str(a.get("user") or ""))
            # Use only the selected account's snapshot. A renamed main account
            # can temporarily have a new heartbeat and an old, untagged file.
            try:
                path = ssb.POLLENIX_BRIDGE / ("stats_extra" + a.get("tag", "") + ".json")
                extra = json.loads(path.read_text(encoding="utf-8"))
                if extra.get("player") == name and isinstance(extra.get("profile"), dict):
                    out.update(profile=extra["profile"], profileTime=extra.get("updated"))
                ant = extra.get("ant")
                if extra.get("player") == name and isinstance(ant, dict) and ant.get("player") == name:
                    out["ant"] = ant
            except (OSError, ValueError, AttributeError):
                pass
            try:
                sm = ssb.statmonitor.summary(ssb.POLLENIX_BRIDGE, float(hours or 1), a.get("tag", ""))
            except Exception:
                sm = None
            if sm and (not sm.get("player") or sm["player"] == name):
                out.update(earned=sm["earned"], hourly=sm["hourly"], pollen=sm["pollen"], capacity=sm["capacity"],
                           activity=sm["activity"])
        return out

    def account_status(self, name):
        """The game's own status lines (online accounts only; asked once when the page opens)."""
        r = ssb.account_call_sync(name, "status")
        r = r if isinstance(r, dict) else {"ok": False}
        r["fields"] = _status_fields(r.get("lines"))
        r["name"] = name
        return r

    def stat_data(self, name, hours):
        """The StatMonitor numbers for the interactive chart (the PNG export uses the same maths)."""
        tag = next((a.get("tag", "") for a in ssb.accounts() if a["name"] == name), None)
        if tag is None:
            return {"name": name, "hours": hours, "data": None}
        try:
            data = ssb.statmonitor.summary(ssb.POLLENIX_BRIDGE, float(hours or 1), tag, expanded=True)
            if data and data.get("player") and data["player"] != name:
                data = None
        except Exception:
            data = None
        return {"name": name, "hours": hours, "data": data}

    def unhide(self, name):
        h = ssb.bot.cfg.setdefault("hidden_accounts", [])
        if name in h:
            h.remove(name)
            ssb.bot.save()
        return {"ok": True, "text": f"{name} is back."}

    def add_account(self, name, data):
        name = str(name).strip()
        if ssb.profile_problem(name, ssb.DEDICATED):
            return {"ok": False, "text": "Enter a Roblox username (3–20 letters, digits or underscores)."}
        with _ACCOUNT_LOCK:
            if any(n.casefold() == name.casefold() for n in ssb.bot.cfg.get("hidden_accounts", [])):
                return {"ok": False, "text": "Account hidden. Restore it in Settings."}
            if ssb.account_settings(name) or any(n.casefold() == name.casefold() for n in ssb.account_names()):
                return {"ok": False, "text": "Account already exists. Open its account settings."}
            return self._store_account(name, data, new=True)

    def save_account(self, name, data):
        with _ACCOUNT_LOCK:
            return self._store_account(name, data, new=False)

    def _store_account(self, name, data, new):
        link = (data.get("link") or "").strip()
        if link and not ssb.server_link(link):
            return {"ok": False, "text": "That doesn't look like a private server link."}
        profile = data.get("chrome") or ""
        if new or profile:
            problem = ssb.profile_problem(name, profile)
            if problem:
                return {"ok": False, "text": problem}
            if profile != ssb.DEDICATED and not (ssb.CHROME_DATA / profile).is_dir():
                return {"ok": False, "text": "Chrome profile missing. Choose another profile."}
        key = ssb.account_key(name)
        accounts = ssb.bot.cfg.setdefault("accounts", {})
        previous = accounts.get(key)
        c = dict(previous or {"link": ""})
        if new:
            c["managed"] = True
        c["watch"] = bool(data.get("watch"))
        c["chrome_profile"] = profile
        if data.get("clearLink"):
            c["link"] = ""
        elif link:
            c["link"] = link
        accounts[key] = c
        try:
            ssb.bot.save()
        except OSError:
            if previous is None:
                del accounts[key]
            else:
                accounts[key] = previous
            return {"ok": False, "text": "Couldn't save the account. Check folder permissions."}
        return {"ok": True, "text": "Saved."}

    def settings(self):
        cfg = ssb.bot.cfg
        return {"hasToken": bool(ssb.TOKEN), "owner": str(ssb.OWNER_ID or ""), "watchdog": cfg.get("watchdog", False),
                "minutes": int(cfg.get("watchdog_minutes", 4)), "hasLink": bool(cfg.get("private_link")),
                "statmonitor": cfg.get("statmonitor", True), "events": cfg.get("events", True),
                "autostart": startup_file().exists(), "folder": str(APP_DIR), "miniOnMinimize": cfg.get("mini_on_minimize", True),
                **self.remote_info()}

    def remote_info(self):
        cfg = ssb.bot.cfg
        info = {"remoteOn": bool(cfg.get("remote_on")), "remotePort": int(cfg.get("remote_port") or 8787),
                "remoteRunning": bool(REMOTE and REMOTE.running), "remoteError": (REMOTE.error if REMOTE else "unavailable"),
                "remoteUrls": REMOTE.urls() if (REMOTE and REMOTE.running) else [], "remoteQr": ""}
        if info["remoteUrls"]:
            try:
                import segno
                best = info["remoteUrls"][0]["url"]
                info["remoteQr"] = segno.make(best, error="m").svg_data_uri(scale=5, dark="#12121D", light="#ffffff")
            except Exception:
                pass
        try:
            import remote
            info["macs"] = remote.mac_addresses()
        except Exception:
            info["macs"] = []
        return info

    def remote_new_key(self):
        import remote
        ssb.bot.cfg["remote_key"] = remote.new_key()
        ssb.bot.save()
        remote_apply()
        return self.remote_info()

    def save_settings(self, d):
        cfg = ssb.bot.cfg
        link = (d.get("link") or "").strip()
        if link and not ssb.server_link(link):
            return {"ok": False, "text": "That doesn't look like a private server link."}
        if link:
            cfg["private_link"] = link
        cfg.update(watchdog=bool(d.get("watchdog")), watchdog_minutes=max(2, min(60, int(d.get("minutes") or 4))),
                   statmonitor=bool(d.get("statmonitor")), events=bool(d.get("events")))
        if "miniOnMinimize" in d:
            cfg["mini_on_minimize"] = bool(d.get("miniOnMinimize"))
        remote_changed = False
        if "remoteOn" in d:
            port = max(1024, min(65535, int(d.get("remotePort") or 8787)))
            remote_changed = cfg.get("remote_on") != bool(d.get("remoteOn")) or cfg.get("remote_port") != port
            cfg["remote_on"], cfg["remote_port"] = bool(d.get("remoteOn")), port
        ssb.bot.save()
        if remote_changed:
            remote_apply()
        msg = "Saved."
        tok, own = (d.get("token") or "").strip(), (d.get("owner") or "").strip()
        if tok or (own and own != str(ssb.OWNER_ID)):
            keep = []
            try:
                keep = [l for l in SETTINGS.read_text(encoding="utf-8").splitlines()
                        if not l.startswith(("DISCORD_TOKEN=", "OWNER_ID="))]
            except FileNotFoundError:
                pass
            tok, own = tok or ssb.TOKEN, own or str(ssb.OWNER_ID)
            SETTINGS.write_text("\n".join([f"DISCORD_TOKEN={tok}", f"OWNER_ID={own}"] + keep) + "\n", encoding="utf-8")
            ssb.TOKEN, ssb.OWNER_ID = tok, int(own or 0)
            msg = "Saved. Restart the bot to log in with it."
        sf = startup_file()
        try:
            if OLD_STARTUP.exists():
                OLD_STARTUP.unlink()
            if d.get("autostart"):
                run = (f'"{sys.executable}"' if getattr(sys, "frozen", False)
                       else f'"{sys.executable}" "{os.path.abspath(__file__)}"')
                sf.write_text(f'@echo off\ncd /d "{APP_DIR}"\nstart "" {run} --autostart\n', encoding="utf-8")
            elif sf.exists():
                sf.unlink()
        except Exception as e:
            msg += f" (Windows start-up entry: {e})"
        return {"ok": True, "text": msg}

    def statmonitor(self, name, hours):
        tag = next((a.get("tag", "") for a in ssb.accounts() if a["name"] == name), "")
        png = ssb.statmonitor.render(ssb.POLLENIX_BRIDGE, float(hours or 1), tag)
        return ("data:image/png;base64," + base64.b64encode(png).decode()) if png else ""

    def save_png(self, name, hours):
        import webview
        tag = next((a.get("tag", "") for a in ssb.accounts() if a["name"] == name), "")
        png = ssb.statmonitor.render(ssb.POLLENIX_BRIDGE, float(hours or 1), tag)
        if not png:
            return {"ok": False, "text": "No stats yet."}
        p = self._window.create_file_dialog(webview.SAVE_DIALOG, save_filename=f"statmonitor_{name}.png")
        if p:
            Path(p if isinstance(p, str) else p[0]).write_bytes(png)
            return {"ok": True, "text": "Saved."}
        return {"ok": False, "text": ""}

    def update_info(self):
        try:
            return check_update()
        except Exception as e:
            return {"error": str(e), "current": build_id()}

    def update_now(self):
        try:
            info = check_update()
            if not info.get("url"):
                return {"ok": False, "text": "No download found."}
            download_update(info["url"])
        except Exception as e:
            return {"ok": False, "text": f"Update failed: {e}"}
        RUN.stop()
        threading.Timer(1.5, apply_update_if_waiting).start()
        return {"ok": True, "text": "Updating - SSB restarts in a moment."}

    def open_folder(self):
        os.startfile(str(APP_DIR))

    def hide(self):
        if self._window:
            self._window.hide()


# ---------------------------------------------------------------- tray
def make_tray(window, api=None):
    try:
        import pystray
        from PIL import Image, ImageDraw
    except Exception:
        return None
    try:
        img = Image.open(RES_DIR / "VesperMacro.png").convert("RGBA").resize((64, 64))
    except Exception:                     # the VM mark from shapes when the picture isn't bundled
        img = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.polygon([(14, 15), (24, 15), (14, 52), (2, 57)], fill=(150, 110, 245))
        d.polygon([(50, 15), (40, 15), (50, 52), (62, 57)], fill=(150, 110, 245))
        d.polygon([(14, 15), (25, 15), (32, 35), (39, 15), (50, 15), (32, 58)], fill=(238, 232, 255))

    def quit_all(icon=None, item=None):
        try:
            RUN.stop()
            time.sleep(1.2)
        finally:
            try:
                icon.stop()
            except Exception:
                pass
            os._exit(0)

    def open_main(i=None, it=None):
        if api and api._mini:
            api.mini(False)
        else:
            window.show()
            if api:
                api._shown = True
    menu = pystray.Menu(pystray.MenuItem("Open Vesper Hub", open_main, default=True),
                        pystray.MenuItem("Mini view", lambda i, it: api and api.mini(True)),
                        pystray.MenuItem("Quit", quit_all))
    icon = pystray.Icon("SSB", img, "Vesper Hub", menu)
    threading.Thread(target=icon.run, daemon=True).start()
    return icon


def with_art(html: str) -> str:
    """The Vesper pictures (banner sky, VM mark) go into the page as data URLs, so the built EXE needs no web
    access for them. A missing file leaves an empty URL and the page's plain gradient shows instead."""
    for token, name in (("__SKY_SVG__", "vesper_sky.svg"), ("__VM_SVG__", "vesper_mark.svg")):
        try:
            data = "data:image/svg+xml;base64," + base64.b64encode((RES_DIR / name).read_bytes()).decode()
        except Exception:
            data = ""
        html = html.replace(token, data)
    for token, name in (("/* dashboard styles */", "dashboard.css"), ("/* dashboard scripts */", "dashboard.js")):
        if token in html:
            html = html.replace(token, (RES_DIR / name).read_text(encoding="utf-8"))
    return html


# ---------------------------------------------------------------- phone remote (remote.py)
def _bridge_accounts() -> list[dict]:
    """Accounts whose Pollenix bridge is alive (any game), from Pollenix_bridge/<name>/bridge_alive.txt."""
    out = []
    root = ssb.POLLENIX_BRIDGE
    try:
        for d in root.iterdir():
            f = d / "bridge_alive.txt"
            if d.is_dir() and f.exists():
                out.append({"name": d.name, "age": int(time.time() - f.stat().st_mtime)})
    except OSError:
        pass
    return out


def _tds_job(name: str, goal: str, timeout: float = 12) -> dict:
    """Start / stop the Tower Defense farm through the account's bridge (games/tds.lua T.startFarm)."""
    root = ssb.POLLENIX_BRIDGE
    folder = root / name if (root / name).is_dir() else root
    job_id = f"{int(time.time() * 1000)}"
    res = root / f"remote_res_{job_id}.json"
    call = "T.stopFarm()" if goal == "stop" else f"T.startFarm({json.dumps(goal)})"
    lua = ("local HS = game:GetService('HttpService')\n"
           "local T = getgenv().PollenixTDS\n"
           "local r\n"
           "if not T or not T.startFarm then r = {ok = false, text = 'Tower Defense script not running (old version?)'}\n"
           f"else local ok, st = pcall(function() return {call} end) r = {{ok = ok, text = tostring(st)}} end\n"
           f"writefile('Pollenix_bridge/{res.name}', HS:JSONEncode(r))\n")
    job = folder / f"remote_tds_{job_id}.lua"
    job.write_text(lua, encoding="utf-8")
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        time.sleep(0.3)
        if res.exists():
            time.sleep(0.1)
            try:
                data = json.loads(res.read_text(encoding="utf-8"))
            except Exception as e:
                data = {"ok": False, "text": f"bad answer: {e}"}
            try:
                res.unlink()
            except OSError:
                pass
            return data
    try:
        job.unlink()
    except OSError:
        pass
    return {"ok": False, "text": f"No answer from {name} - is Roblox open with the bridge running?"}


def make_remote(api: "Api"):
    import remote

    def state():
        st = api.state(-1)
        alive = {b["name"].casefold(): b["age"] for b in _bridge_accounts()}
        names = {a["name"].casefold() for a in st["accounts"]}
        accs = [{"name": a["name"], "state": a["state"], "honey": a["honey"], "farm": a["farm"], "seen": a["seen"],
                 "bridge": alive.get(a["name"].casefold(), 10 ** 6) < 120} for a in st["accounts"]]
        for b in _bridge_accounts():      # Tower Defense only accounts (no Bee Swarm heartbeat)
            if b["name"].casefold() not in names and b["age"] < 3600:
                accs.append({"name": b["name"], "state": "online" if b["age"] < 120 else "offline", "honey": "\u2014",
                             "farm": False, "seen": ssb.fmt_age(b["age"]), "bridge": b["age"] < 120})
        return {"ok": True, "bot": st["bot"], "accounts": accs, "events": ACTIVITY.recent(20)}

    def screen():
        buf = ssb.grab_screen()
        return buf.getvalue() if buf else None

    def hub(act):
        if act == "restart":
            threading.Timer(1.0, restart_app).start()
            return {"ok": True, "text": "Vesper Hub restarts."}
        return {"ok": False, "text": "act: restart"}

    handlers = {
        "state": state, "screen": screen, "hub": hub,
        "farm": lambda n, on: api.action(n, "farm", on),
        "tds": _tds_job,
        "launch": lambda n: api.action(n, "launch"),
        "rejoin": lambda n: api.action(n, "rejoin"),
    }
    return remote.Remote(handlers, RES_DIR / "remote.html")


REMOTE = None


def remote_apply():
    """Start / stop the phone remote from the settings (remote_on, remote_key, remote_port)."""
    cfg = ssb.bot.cfg
    if REMOTE is None:
        return
    if cfg.get("remote_on"):
        if not cfg.get("remote_key"):
            import remote
            cfg["remote_key"] = remote.new_key()
            ssb.bot.save()
        REMOTE.start(cfg["remote_key"], int(cfg.get("remote_port") or 8787))
    else:
        REMOTE.stop()


def main():
    apply_update_if_waiting()
    try:
        import webview
    except Exception as e:
        print("WebView window unavailable, using the simple window:", e)
        import ssb_tk
        ssb_tk.main()
        return
    api = Api()
    global REMOTE
    try:
        REMOTE = make_remote(api)
        remote_apply()
    except Exception as e:
        print("Phone remote unavailable:", e)
    html = with_art((RES_DIR / "ui.html").read_text(encoding="utf-8"))
    window = webview.create_window("Vesper Hub", html=html, js_api=api, width=1120, height=760, min_size=(860, 560),
                                   background_color="#12121D", hidden="--autostart" in sys.argv)
    api._window = window
    # the mini view: a small always-on-top card (bottom right) - shown when the big window is minimized
    mini_w, mini_h, mx, my = 300, 210, None, None
    try:
        sc = webview.screens[0]
        mx, my = sc.width - mini_w - 24, sc.height - mini_h - 64
    except Exception:
        pass
    mini = webview.create_window("Vesper Hub mini", html=with_art((RES_DIR / "mini.html").read_text(encoding="utf-8")), js_api=api,
                                 width=mini_w, height=mini_h, x=mx, y=my, frameless=True, easy_drag=True, on_top=True,
                                 resizable=False, hidden=True, background_color="#171724")
    api._mini = mini

    def on_minimized():
        if ssb.bot.cfg.get("mini_on_minimize", True):
            api.mini(True)
    try:
        window.events.minimized += on_minimized
    except Exception:
        pass
    mini.events.closing += lambda: (mini.hide(), False)[1]
    tray = make_tray(window, api)

    def on_closing():
        if tray is None:
            return True            # no tray: closing quits
        window.hide()
        api._shown = False
        return False
    window.events.closing += on_closing
    threading.Thread(target=_activity_loop, daemon=True).start()
    if ssb.TOKEN and ssb.OWNER_ID:
        threading.Timer(0.8, RUN.start).start()
    try:
        webview.start(gui="edgechromium", debug=False)
    except Exception as e:
        print("WebView2 failed, using the simple window:", e)
        import ssb_tk
        ssb_tk.main()
        return
    os._exit(0)


if __name__ == "__main__":
    main()
