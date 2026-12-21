import json
import socket
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path

import remote


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


class RemoteTest(unittest.TestCase):
    def setUp(self):
        self.calls = []
        h = {
            "state": lambda: {"ok": True, "accounts": [{"name": "Main"}]},
            "screen": lambda: b"\xff\xd8jpeg",
            "farm": lambda n, on: self.calls.append(("farm", n, on)) or {"ok": True, "text": "farm"},
            "tds": lambda n, g: self.calls.append(("tds", n, g)) or {"ok": True, "text": g},
            "launch": lambda n: {"ok": True, "text": "launch"},
            "rejoin": lambda n: {"ok": True, "text": "rejoin"},
            "hub": lambda a: {"ok": True, "text": a},
        }
        self.pc = []
        self.r = remote.Remote(h, Path(__file__).with_name("remote.html"), run_pc=self.pc.append)
        self.port = free_port()
        self.assertTrue(self.r.start("secret-key", self.port))
        time.sleep(0.2)

    def tearDown(self):
        self.r.stop()
        time.sleep(0.1)

    def req(self, path, body=None, key="secret-key"):
        data = json.dumps(body).encode() if body is not None else None
        rq = urllib.request.Request(f"http://127.0.0.1:{self.port}{path}", data=data,
                                    headers={"X-Vesper-Key": key, "Content-Type": "application/json"} if key else {})
        try:
            with urllib.request.urlopen(rq, timeout=5) as r:
                return r.status, r.read()
        except urllib.error.HTTPError as e:
            return e.code, e.read()

    def test_page_without_key(self):
        code, body = self.req("/", key=None)
        self.assertEqual(code, 200)
        self.assertIn(b"Vesper Remote", body)

    def test_auth(self):
        code, _ = self.req("/api/state", key="wrong")
        self.assertEqual(code, 401)
        code, body = self.req("/api/state")
        self.assertEqual(code, 200)
        d = json.loads(body)
        self.assertEqual(d["accounts"][0]["name"], "Main")
        self.assertIn("macs", d)

    def test_lockout(self):
        for _ in range(10):
            self.req("/api/state", key="bad")
        code, _ = self.req("/api/state")
        self.assertEqual(code, 401)       # locked for a minute even with the right key

    def test_actions(self):
        self.assertEqual(self.req("/api/farm", {"name": "Main", "on": True})[0], 200)
        self.assertEqual(self.req("/api/tds", {"name": "Main", "goal": "Gems"})[0], 200)
        self.assertEqual(self.req("/api/tds", {"name": "Main", "goal": "rm -rf"})[0], 400)
        self.assertEqual(self.calls, [("farm", "Main", True), ("tds", "Main", "Gems")])
        code, body = self.req("/api/pc", {"act": "restart"})
        self.assertEqual(code, 200)
        self.assertEqual(self.pc[0][:3], ["shutdown", "/r", "/t"])
        self.assertEqual(self.req("/api/pc", {"act": "format"})[0], 400)

    def test_screen_key_in_query(self):
        code, body = self.req("/api/screen?k=secret-key", key=None)
        self.assertEqual(code, 200)
        self.assertTrue(body.startswith(b"\xff\xd8"))


class HelpersTest(unittest.TestCase):
    def test_tailscale(self):
        self.assertTrue(remote.is_tailscale("100.101.5.2"))
        self.assertFalse(remote.is_tailscale("192.168.1.5"))
        self.assertFalse(remote.is_tailscale("100.20.1.1"))

    def test_macs(self):
        self.assertTrue(remote.mac_addresses())

    def test_key(self):
        self.assertGreater(len(remote.new_key()), 20)


if __name__ == "__main__":
    unittest.main()
