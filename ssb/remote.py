"""Vesper Hub phone remote: a small HTTP server with one page (remote.html) for the phone.

Off until switched on in Settings. Every API call needs the remote key (header X-Vesper-Key, or ?k= for
the screenshot <img>); wrong keys are counted and lock the remote for a minute after 10 tries. Reach it from
the phone over Tailscale (100.x address) - nothing has to be opened on the router.

What it can do (the handlers come from ssb_app, so this file has no Discord / Roblox code):
  GET  /                      the page
  GET  /api/state             accounts, PC name, MACs (for Wake-on-LAN)
  GET  /api/screen?k=...      a JPEG of the screen
  POST /api/farm   {name,on}  Bee Swarm farm on / off for an account
  POST /api/tds    {name,goal}  Tower Defense: "Gems" / "Coins" / "stop"
  POST /api/launch {name}     open Roblox for an account   POST /api/rejoin {name}
  POST /api/pc     {act}      lock / sleep / restart / shutdown / cancel (restart and shutdown wait 30 s)
  POST /api/hub    {act}      restart Vesper Hub
"""
from __future__ import annotations

import hmac
import json
import secrets
import socket
import subprocess
import sys
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

DEFAULT_PORT = 8787


def new_key() -> str:
    return secrets.token_urlsafe(18)


def local_addresses() -> list[str]:
    """IPv4 addresses of this PC: Tailscale (100.64-127.x) first, then the home network."""
    found = set()
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            found.add(info[4][0])
    except OSError:
        pass
    try:  # the address used for outgoing traffic (no packet is sent)
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("10.255.255.255", 1))
        found.add(s.getsockname()[0])
        s.close()
    except OSError:
        pass
    found.discard("127.0.0.1")

    def tailscale(a):
        p = a.split(".")
        return p[0] == "100" and 64 <= int(p[1]) <= 127

    return sorted(found, key=lambda a: (not tailscale(a), a))


def is_tailscale(addr: str) -> bool:
    p = addr.split(".")
    return len(p) == 4 and p[0] == "100" and 64 <= int(p[1]) <= 127


def mac_addresses() -> list[dict]:
    """Network cards and their MAC addresses (for Wake-on-LAN). Windows: getmac; elsewhere: uuid's guess."""
    out = []
    if sys.platform == "win32":
        try:
            raw = subprocess.run(["getmac", "/v", "/fo", "csv", "/nh"], capture_output=True, text=True, timeout=8,
                                 creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0)).stdout
            for line in raw.splitlines():
                cols = [c.strip('"') for c in line.split('","')]
                if len(cols) >= 3 and "-" in cols[2]:
                    out.append({"name": cols[0] + (" / " + cols[1] if cols[1] else ""), "mac": cols[2].replace("-", ":")})
        except Exception:
            pass
    if not out:
        n = uuid.getnode()
        out.append({"name": "this PC", "mac": ":".join(f"{(n >> s) & 0xff:02X}" for s in range(40, -1, -8))})
    return out


def pc_command(act: str) -> list[str] | None:
    """The Windows command for a power action (restart / shutdown give 30 s to cancel)."""
    return {
        "lock": ["rundll32.exe", "user32.dll,LockWorkStation"],
        "sleep": ["rundll32.exe", "powrprof.dll,SetSuspendState", "0,1,0"],
        "restart": ["shutdown", "/r", "/t", "30", "/c", "Vesper Hub: restart from the phone"],
        "shutdown": ["shutdown", "/s", "/t", "30", "/c", "Vesper Hub: shut down from the phone"],
        "cancel": ["shutdown", "/a"],
    }.get(act)


class Remote:
    """handlers: state(), screen() -> bytes, farm(name, on), tds(name, goal), launch(name), rejoin(name),
    hub(act); each returns a dict with ok / text (screen: JPEG bytes or None)."""

    def __init__(self, handlers: dict, page: Path, run_pc=None):
        self.h = handlers
        self.page = page
        self.run_pc = run_pc or (lambda cmd: subprocess.Popen(cmd, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0)))
        self.key = ""
        self.port = DEFAULT_PORT
        self.server: ThreadingHTTPServer | None = None
        self.error = ""
        self._fails: list[float] = []
        self._lock = threading.Lock()

    # ------------------------------------------------------------------ control
    @property
    def running(self) -> bool:
        return self.server is not None

    def start(self, key: str, port: int = DEFAULT_PORT) -> bool:
        self.stop()
        if not key:
            self.error = "No remote key."
            return False
        self.key, self.port = key, int(port or DEFAULT_PORT)
        remote = self

        class Handler(_Handler):
            owner = remote

        try:
            self.server = ThreadingHTTPServer(("0.0.0.0", self.port), Handler)
        except OSError as e:
            self.server, self.error = None, f"Port {self.port} is busy or blocked: {e}"
            return False
        self.server.daemon_threads = True
        threading.Thread(target=self.server.serve_forever, daemon=True, name="vesper-remote").start()
        self.error = ""
        return True

    def stop(self):
        if self.server:
            srv, self.server = self.server, None
            def close():
                srv.shutdown()
                srv.server_close()
            threading.Thread(target=close, daemon=True).start()

    def urls(self) -> list[dict]:
        return [{"url": f"http://{a}:{self.port}/#k={self.key}", "tailscale": is_tailscale(a), "address": a}
                for a in local_addresses()]

    # ------------------------------------------------------------------ auth
    def check_key(self, given: str) -> bool:
        with self._lock:
            now = time.monotonic()
            self._fails = [t for t in self._fails if now - t < 60]
            if len(self._fails) >= 10:
                return False
            ok = bool(self.key) and hmac.compare_digest(str(given or ""), self.key)
            if not ok:
                self._fails.append(now)
            return ok

    # ------------------------------------------------------------------ api
    def api(self, method: str, path: str, body: dict) -> tuple[int, dict]:
        h = self.h
        name = str(body.get("name") or "")
        if method == "GET" and path == "/api/state":
            data = h["state"]()
            data["pc"] = socket.gethostname()
            data["macs"] = mac_addresses()
            return 200, data
        if method == "POST" and path == "/api/farm":
            return 200, h["farm"](name, bool(body.get("on")))
        if method == "POST" and path == "/api/tds":
            goal = str(body.get("goal") or "")
            if goal not in ("Gems", "Coins", "stop"):
                return 400, {"ok": False, "text": "goal: Gems, Coins or stop"}
            return 200, h["tds"](name, goal)
        if method == "POST" and path == "/api/launch":
            return 200, h["launch"](name)
        if method == "POST" and path == "/api/rejoin":
            return 200, h["rejoin"](name)
        if method == "POST" and path == "/api/pc":
            cmd = pc_command(str(body.get("act") or ""))
            if not cmd:
                return 400, {"ok": False, "text": "act: lock, sleep, restart, shutdown or cancel"}
            try:
                self.run_pc(cmd)
            except Exception as e:
                return 200, {"ok": False, "text": str(e)}
            act = body.get("act")
            return 200, {"ok": True, "text": {"restart": "Restarting in 30 s (Cancel stops it).",
                                              "shutdown": "Shutting down in 30 s (Cancel stops it).",
                                              "cancel": "Cancelled.", "sleep": "Going to sleep.",
                                              "lock": "Locked."}.get(act, "Done.")}
        if method == "POST" and path == "/api/hub":
            return 200, h["hub"](str(body.get("act") or ""))
        return 404, {"ok": False, "text": "unknown"}


class _Handler(BaseHTTPRequestHandler):
    owner: Remote = None  # set by Remote.start
    server_version = "VesperHub"

    def log_message(self, *a):  # quiet
        pass

    def _send(self, code: int, body: bytes, ctype: str, extra: dict | None = None):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def _json(self, code: int, data: dict):
        self._send(code, json.dumps(data).encode("utf-8"), "application/json; charset=utf-8")

    def _authed(self, query: dict) -> bool:
        given = self.headers.get("X-Vesper-Key") or (query.get("k") or [""])[0]
        if self.owner.check_key(given):
            return True
        self._json(401, {"ok": False, "text": "Wrong or missing remote key."})
        return False

    def do_GET(self):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        if u.path in ("/", "/index.html"):
            try:
                body = self.owner.page.read_bytes()
            except OSError:
                body = b"remote.html missing"
            # the key travels in the #fragment, never to the server in the page request
            return self._send(200, body, "text/html; charset=utf-8",
                              {"Content-Security-Policy": "default-src 'self'; img-src 'self' blob: data:; "
                                                          "style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'"})
        if u.path == "/api/screen":
            if not self._authed(q):
                return
            try:
                img = self.owner.h["screen"]()
            except Exception as e:
                return self._json(500, {"ok": False, "text": str(e)})
            if not img:
                return self._json(500, {"ok": False, "text": "No screenshot."})
            return self._send(200, img, "image/jpeg")
        if u.path.startswith("/api/"):
            if not self._authed(q):
                return
            try:
                code, data = self.owner.api("GET", u.path, {})
            except Exception as e:
                code, data = 500, {"ok": False, "text": str(e)}
            return self._json(code, data)
        self._json(404, {"ok": False, "text": "not found"})

    def do_POST(self):
        u = urlparse(self.path)
        if not self._authed(parse_qs(u.query)):
            return
        try:
            n = min(int(self.headers.get("Content-Length") or 0), 10000)
            body = json.loads(self.rfile.read(n) or b"{}") if n else {}
            if not isinstance(body, dict):
                body = {}
        except Exception:
            return self._json(400, {"ok": False, "text": "bad json"})
        try:
            code, data = self.owner.api("POST", u.path, body)
        except Exception as e:
            code, data = 500, {"ok": False, "text": str(e)}
        self._json(code, data)
