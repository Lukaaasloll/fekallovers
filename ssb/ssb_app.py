"""
SSB.exe - the SSB Discord bot with a window (WebView2: ui.html), tray icon, accounts, StatMonitor, settings, log.
Falls back to the plain Tk window (ssb_tk.py) when WebView2 can't start.

Files live next to SSB.exe: settings.txt (bot token, owner id), notify.json (everything else).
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
CHROME_DATA = Path(os.path.expandvars(r"%LOCALAPPDATA%\Google\Chrome\User Data"))
RES_DIR = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent))


def chrome_profiles() -> list[dict]:
    out = []
    try:
        for d in sorted(CHROME_DATA.iterdir()):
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
    return Path(os.path.expandvars(r"%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup")) / "SSB.cmd"


def restart_app():
    args = [sys.executable] if getattr(sys, "frozen", False) else [sys.executable, os.path.abspath(__file__)]
    subprocess.Popen(args, cwd=str(APP_DIR))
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
    """Downloaded updates next to the exe (SSB_next*.exe; SSB_update.exe from older builds), newest first."""
    found = list(APP_DIR.glob("SSB_next*.exe")) + ([APP_DIR / "SSB_update.exe"] if (APP_DIR / "SSB_update.exe").exists() else [])
    return sorted(found, key=lambda p: p.stat().st_mtime, reverse=True)


def apply_update_if_waiting():
    """A downloaded update next to SSB.exe: a tiny script waits until this process is gone, moves the update over
    the running exe (whatever it is called) and starts it again. Leftover older downloads are deleted."""
    if not getattr(sys, "frozen", False):
        return
    me = Path(sys.executable).resolve()
    ups = [p for p in _waiting_updates() if p.resolve() != me]
    if not ups:
        return
    new, old = ups[0], ups[1:]
    script = APP_DIR / "ssb_update.cmd"
    lines = ["@echo off", 'cd /d "%~dp0"', ":wait", "timeout /t 1 /nobreak >nul",
             f'move /y "{new.name}" "{me.name}" >nul 2>&1 || goto wait']
    lines += [f'del /q "{p.name}" >nul 2>&1' for p in old]
    lines += [f'start "" "{me.name}"', '(goto) 2>nul & del "%~f0"']
    script.write_text("\r\n".join(lines) + "\r\n", encoding="utf-8")
    subprocess.Popen(["cmd", "/c", str(script)], cwd=str(APP_DIR), creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    os._exit(0)


def check_update() -> dict:
    import urllib.request
    req = urllib.request.Request(RELEASE_API, headers={"User-Agent": "SSB", "Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(req, timeout=15) as r:
        rel = json.loads(r.read().decode())
    body = rel.get("body") or ""
    latest = body.split("Built from ", 1)[1].split(".")[0].strip() if "Built from " in body else ""
    asset = next((a for a in rel.get("assets", []) if a.get("name", "").lower() == "ssb.exe"), None)
    return {"latest": latest, "current": build_id(), "url": asset and asset.get("browser_download_url"),
            "newer": bool(latest and asset and latest != build_id() and build_id() != "dev")}


def download_update(url: str):
    """To a NEW file name every time (SSB_next_<time>.exe): replacing an existing SSB_update.exe failed with
    "access denied" when that very file was the one running."""
    import urllib.request
    target = APP_DIR / f"SSB_next_{int(time.time())}.exe"
    tmp = target.with_suffix(".part")
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "SSB"}), timeout=120) as r, open(tmp, "wb") as f:
        while True:
            chunk = r.read(1 << 16)
            if not chunk:
                break
            f.write(chunk)
    tmp.rename(target)


# ---------------------------------------------------------------- what the page calls (window.pywebview.api.*)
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

    def visible(self):
        return self._shown

    def mini_hide(self):
        if self._mini:
            self._mini.hide()

    def state(self, log_from: int = 0):
        cfg = ssb.bot.cfg
        hidden = set(cfg.get("hidden_accounts", []))
        accs = []
        for a in ssb.accounts():
            if a["name"] in hidden:
                continue
            c = cfg.get("accounts", {}).get(a["name"], {})
            accs.append({
                "name": a["name"], "honey": ssb.fmt_num(a.get("honey")), "farm": bool(a.get("farm")),
                "state": "disconnected" if a.get("disconnected") else ("online" if a["age"] < 120 else "offline"),
                "seen": ssb.fmt_age(a["age"]), "watch": c.get("watch", True),
                "chrome": c.get("chrome_profile") or "", "ownLink": bool(c.get("link")),
            })
        with _LOG_LOCK:
            total = len(LOG)
            lines = [] if log_from < 0 else (LOG[log_from:] if log_from <= total else LOG[-300:])
        return {"bot": RUN.status, "user": str(ssb.bot.user) if ssb.bot.is_ready() and ssb.bot.user else "",
                "accounts": accs, "log": lines, "logEnd": total}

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
                return {"ok": True, "text": f"{name} hidden. It comes back when it runs Pollenix again."}
        except Exception as e:
            return {"ok": False, "text": str(e)}
        return {"ok": False, "text": "?"}

    def account(self, name):
        c = ssb.bot.cfg.get("accounts", {}).get(name, {})
        return {"watch": c.get("watch", True), "chrome": c.get("chrome_profile", ""), "hasLink": bool(c.get("link")),
                "profiles": chrome_profiles()}

    def save_account(self, name, data):
        link = (data.get("link") or "").strip()
        if link and not ssb.launch_url(link):
            return {"ok": False, "text": "That doesn't look like a private server link."}
        c = ssb.account_cfg(name)
        c["watch"] = bool(data.get("watch"))
        c["chrome_profile"] = data.get("chrome") or ""
        if data.get("clearLink"):
            c["link"] = ""
        elif link:
            c["link"] = link
        ssb.bot.save()
        return {"ok": True, "text": "Saved."}

    def settings(self):
        cfg = ssb.bot.cfg
        return {"hasToken": bool(ssb.TOKEN), "owner": str(ssb.OWNER_ID or ""), "watchdog": cfg.get("watchdog", False),
                "minutes": int(cfg.get("watchdog_minutes", 4)), "hasLink": bool(cfg.get("private_link")),
                "statmonitor": cfg.get("statmonitor", True), "events": cfg.get("events", True),
                "autostart": startup_file().exists(), "folder": str(APP_DIR)}

    def save_settings(self, d):
        cfg = ssb.bot.cfg
        link = (d.get("link") or "").strip()
        if link and not ssb.launch_url(link):
            return {"ok": False, "text": "That doesn't look like a private server link."}
        if link:
            cfg["private_link"] = link
        cfg.update(watchdog=bool(d.get("watchdog")), watchdog_minutes=max(2, min(60, int(d.get("minutes") or 4))),
                   statmonitor=bool(d.get("statmonitor")), events=bool(d.get("events")))
        ssb.bot.save()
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
    img = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((6, 6, 58, 58), radius=16, fill=(32, 35, 42))
    d.polygon([(32, 14), (47, 23), (47, 41), (32, 50), (17, 41), (17, 23)], fill=(230, 180, 92))
    d.polygon([(32, 22), (40, 27), (40, 37), (32, 42), (24, 37), (24, 27)], fill=(32, 35, 42))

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
    menu = pystray.Menu(pystray.MenuItem("Open SSB", open_main, default=True),
                        pystray.MenuItem("Mini view", lambda i, it: api and api.mini(True)),
                        pystray.MenuItem("Quit", quit_all))
    icon = pystray.Icon("SSB", img, "SSB", menu)
    threading.Thread(target=icon.run, daemon=True).start()
    return icon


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
    html = (RES_DIR / "ui.html").read_text(encoding="utf-8")
    window = webview.create_window("SSB", html=html, js_api=api, width=1120, height=760, min_size=(860, 560),
                                   background_color="#14161B", hidden="--autostart" in sys.argv)
    api._window = window
    # the mini view: a small always-on-top card (bottom right) - shown when the big window is minimized
    mini_w, mini_h, mx, my = 300, 210, None, None
    try:
        sc = webview.screens[0]
        mx, my = sc.width - mini_w - 24, sc.height - mini_h - 64
    except Exception:
        pass
    mini = webview.create_window("SSB mini", html=(RES_DIR / "mini.html").read_text(encoding="utf-8"), js_api=api,
                                 width=mini_w, height=mini_h, x=mx, y=my, frameless=True, easy_drag=True, on_top=True,
                                 resizable=False, hidden=True, background_color="#14161B")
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
