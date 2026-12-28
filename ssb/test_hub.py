"""Astra Hub backend: bot identity, Roblox avatars, account state, chart data - with separate test data only
(temporary bridge folder, fake bot user, no Discord, no Roblox, no network)."""
import asyncio
import json
import sys
import tempfile
import time
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

_out, _err = sys.stdout, sys.stderr
import ssb_app  # noqa: E402  (it tees stdout/stderr into its log; give the test runner its streams back)
sys.stdout, sys.stderr = _out, _err
import statmonitor  # noqa: E402

ssb = ssb_app.ssb


def user(uid, name, avatar_url, global_name=None):
    return SimpleNamespace(id=uid, name=name, global_name=global_name, display_name=global_name or name,
                           display_avatar=SimpleNamespace(url=avatar_url))


class AccountLauncherTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.api = ssb_app.Api()
        self.cfg = {"accounts": {}, "hidden_accounts": []}
        self.enterContext(patch.object(ssb.bot, "cfg", self.cfg))
        for attr, path in (("CONFIG_PATH", self.root / "notify.json"), ("POLLENIX_BRIDGE", self.root),
                           ("CHROME_DATA", self.root / "Chrome"), ("PROFILE_ROOT", self.root / "Dedicated")):
            self.enterContext(patch.object(ssb, attr, path))
        self.enterContext(patch.object(ssb_app.IDENTITY, "get", return_value={}))
        self.enterContext(patch.object(ssb, "chrome_exe", return_value="chrome.exe"))
        self.start = self.enterContext(patch.object(ssb.cleanlaunch, "launch", return_value="clean-env"))

    def add(self, name, profile="Astra", link=""):
        return self.api.add_account(name, {"chrome": profile, "link": link, "watch": True})

    def test_two_dedicated_profiles_and_no_stored_credentials(self):
        for name in ("Demo1", "Demo2"):
            self.assertTrue(self.add(name)["ok"])
            self.assertTrue(self.api.action(name, "login")["ok"])
            args = self.start.call_args.args[0]
            self.assertIn(f"--user-data-dir={ssb.PROFILE_ROOT / ('user-' + name.lower())}", args)
            self.assertEqual(args[-1], "https://www.roblox.com/login")
        self.assertNotEqual(self.start.call_args_list[0], self.start.call_args_list[1])
        self.assertEqual(set(ssb.load_config()["accounts"]["Demo1"]), {"watch", "managed", "chrome_profile", "link"})
        self.assertEqual(ssb.accounts(), [])
        self.assertEqual([a["pending"] for a in self.api.state(-1)["accounts"]], [True, True])

    def test_first_heartbeat_merges_and_prevents_relaunch(self):
        self.assertTrue(self.add("demo")["ok"])
        self.assertFalse(self.add("Demo")["ok"])
        self.assertTrue(self.api.action("demo", "launch")["ok"])
        self.assertEqual(self.start.call_args.args[0][-1], "https://www.roblox.com/games/1537690962")
        (self.root / "heartbeat.json").write_text(json.dumps({"name": "Demo", "t": time.time()}))
        rows = self.api.state(-1)["accounts"]
        self.assertEqual([(a["name"], a["state"], a["chrome"]) for a in rows], [("Demo", "online", "Astra")])
        self.assertFalse(self.api.action("demo", "launch")["ok"])
        self.start.assert_called_once()
        self.api.action("Demo", "forget")
        self.assertEqual(self.api.state(-1)["accounts"], [])
        self.assertFalse(self.add("demo")["ok"])
        self.api.unhide("Demo")
        self.assertEqual(len(self.api.state(-1)["accounts"]), 1)

    def test_existing_profile_server_priority_and_rejoin(self):
        self.cfg["private_link"] = "https://www.roblox.com/share?code=main&type=Server"
        own = "https://www.roblox.com/games/1537690962/Bee-Swarm-Simulator?privateServerLinkCode=secret"
        folder = ssb.CHROME_DATA / "Profile 1"
        folder.mkdir(parents=True)
        self.assertTrue(self.add("Demo", folder.name, own)["ok"])
        self.assertFalse(self.add("Other", folder.name)["ok"])
        self.assertTrue(self.api.action("demo", "launch")["ok"])
        self.start.assert_called_once_with(["chrome.exe", "--profile-directory=Profile 1", own])
        ok, text = asyncio.run(ssb.rejoin_account("DEMO", "test", announce=False))
        self.assertTrue(ok)
        self.assertNotIn("secret", text + str(self.api.state(-1)) + str(self.api.account("demo")))
        self.assertEqual(self.start.call_args_list[0], self.start.call_args_list[1])
        self.api.save_account("Demo", {"chrome": folder.name, "clearLink": True})
        self.assertTrue(self.api.action("Demo", "launch")["ok"])
        self.assertEqual(self.start.call_args.args[0][-1], self.cfg["private_link"])
        folder.rmdir()
        self.assertFalse(self.api.action("Demo", "launch")["ok"])
        self.assertEqual(self.start.call_count, 3)

    def test_invalid_destinations_do_not_launch_or_overwrite_saved_profile(self):
        for username in ("../path", "A Name", "--profile", "", "user/name"):
            self.assertFalse(self.add(username)["ok"])
        self.assertFalse(self.add("Demo", "../profile")["ok"])
        self.assertTrue(self.add("Demo")["ok"])
        for bad in ("https://www.roblox.com.example.com/share?code=bad", "https://www.roblox.com@other.com/share?code=x",
                    "https://www.roblox.com/share?code=x&type=Experience", "http://roblox.com/share?code=x",
                    "file:///games/123?privateServerLinkCode=x", "https://[bad"):
            self.cfg["private_link"] = bad
            self.assertIsNone(ssb.launch_url(bad))
            self.assertFalse(self.api.save_account("Demo", {"link": bad})["ok"])
            self.assertFalse(self.api.action("Demo", "launch")["ok"])
        self.assertEqual(self.api.account("Demo")["chrome"], "Astra")
        self.start.assert_not_called()

    def test_failed_save_and_missing_chrome(self):
        with patch.object(ssb.bot, "save", side_effect=OSError):
            self.assertFalse(self.add("Demo")["ok"])
        self.assertEqual(self.cfg["accounts"], {})
        self.add("Demo")
        with patch.object(ssb, "chrome_exe", return_value=None):
            self.assertFalse(self.api.action("Demo", "login")["ok"])
        self.start.assert_not_called()

    def test_legacy_dedicated_profile_keeps_its_account_folder(self):
        self.assertTrue(self.add("Demo", "Vesper")["ok"])
        self.assertTrue(self.api.action("Demo", "login")["ok"])
        self.assertIn(f"--user-data-dir={ssb.PROFILE_ROOT / 'user-demo'}", self.start.call_args.args[0])
        self.assertEqual(ssb.profile_problem("Demo", "Vesper"), "")


class StartupMigrationTests(unittest.TestCase):
    def test_legacy_entries_migrate_without_duplicate_autostart(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            current, old, legacy = (root / name for name in ("AstraHub.cmd", "SSB.cmd", "VesperHub.cmd"))
            old.write_text("old")
            legacy.write_text("legacy")
            with patch.object(ssb_app, "startup_file", return_value=current), \
                 patch.object(ssb_app, "OLD_STARTUP", old), patch.object(ssb_app, "LEGACY_STARTUP", legacy), \
                 patch.object(ssb.bot, "cfg", {}), patch.object(ssb.bot, "save"):
                api = ssb_app.Api()
                self.assertTrue(api.settings()["autostart"])
                self.assertTrue(api.save_settings({"autostart": True})["ok"])
                self.assertTrue(current.exists())
                self.assertFalse(old.exists() or legacy.exists())
                self.assertIn("--autostart", current.read_text())
                self.assertTrue(api.save_settings({"autostart": False})["ok"])
                self.assertFalse(api.settings()["autostart"])


class IdentityTests(unittest.TestCase):
    def test_new_avatar_replaces_old_one(self):
        ident = ssb_app.Identity()
        ident.update(ident.from_user(user(5, "astra", "https://cdn/avatars/5/aaa.png")))
        ident.update(ident.from_user(user(5, "astra", "https://cdn/avatars/5/bbb.png")))
        self.assertEqual(ident._data["avatar"], "https://cdn/avatars/5/bbb.png")

    def test_rename_shows_without_restart(self):
        ident = ssb_app.Identity()
        ident.update(ident.from_user(user(5, "old", "https://cdn/a.png")))
        ident.update(ident.from_user(user(5, "old", "https://cdn/a.png", global_name="Astra Bot")))
        self.assertEqual(ident._data["name"], "Astra Bot")

    def test_missing_profile_keeps_last_known(self):
        ident = ssb_app.Identity()
        ident.update(ident.from_user(user(5, "Astra Bot", "https://cdn/a.png")))
        ident.update(ident.from_user(None))
        ident.update({"id": "5", "name": "", "avatar": ""})
        self.assertEqual(ident._data, {"id": "5", "name": "Astra Bot", "avatar": "https://cdn/a.png"})

    def test_other_bot_id_never_shows_old_profile(self):
        ident = ssb_app.Identity()
        ident.update(ident.from_user(user(5, "Old Bot", "https://cdn/old.png")))
        ident.update({"id": "9", "name": "", "avatar": ""})
        self.assertEqual(ident._data, {"id": "9", "name": "", "avatar": ""})

    def test_removed_picture_uses_default_avatar_url(self):
        info = ssb_app.Identity.from_user(user(5, "b", "https://cdn.discordapp.com/embed/avatars/3.png"))
        self.assertIn("embed/avatars", info["avatar"])

    def test_only_plain_strings_go_to_the_page(self):
        info = ssb_app.Identity.from_user(user(5, "b", "https://cdn/a.png"))
        self.assertTrue(all(isinstance(v, str) for v in info.values()))
        self.assertEqual(json.loads(json.dumps(info)), info)


class AvatarTests(unittest.TestCase):
    def test_faceplates_use_asset_ids_and_skip_placeholders(self):
        def fetch(url):
            self.assertIn("/assets?", url)
            self.assertTrue(url.endswith("assetIds=123,456"))
            return {"data": [{"targetId": 123, "state": "Completed", "imageUrl": "https://tr.rbxcdn.com/a"},
                             {"targetId": 456, "state": "Pending", "imageUrl": "https://tr.rbxcdn.com/b"}]}
        faces = ssb_app.BeeFaces(fetch)
        self.assertEqual(faces.get(["123", "456", "bad"]), {"123": "https://tr.rbxcdn.com/a"})

    def test_batched_cached_and_offline_safe(self):
        calls = []

        def fetch(url):
            calls.append(url)
            ids = url.split("userIds=")[1].split(",")
            return {"data": [{"targetId": int(i), "state": "Completed", "imageUrl": f"https://tr.rbxcdn.com/{i}.png"} for i in ids]}
        av = ssb_app.RobloxAvatars(fetch)
        self.assertEqual(av.get(["1", "2", "x"]), {"1": "https://tr.rbxcdn.com/1.png", "2": "https://tr.rbxcdn.com/2.png"})
        av.get(["1", "2"])
        self.assertEqual(len(calls), 1)                    # cached by id, one batched request

        def down(url):
            raise OSError("offline")
        self.assertEqual(ssb_app.RobloxAvatars(down).get(["3"]), {})   # -> initials in the page


class StateTests(unittest.TestCase):
    def test_native_pages_embed_one_star_and_fit_webview_limit(self):
        for name in ("ui.html", "mini.html"):
            with self.subTest(page=name):
                page = ssb_app.with_art((ssb_app.RES_DIR / name).read_text(encoding="utf-8"))
                self.assertEqual(page.count("data:image/png;base64,"), 1)
                self.assertLess(len(page.encode("utf-8")), 2 * 1024 * 1024)
                for token in ("__VM_SVG__", "/* astra styles */", "/* intro scripts */"):
                    self.assertNotIn(token, page)

    def setUp(self):
        self.bridge = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.enterContext(patch.object(ssb, "POLLENIX_BRIDGE", self.bridge))
        self.enterContext(patch.object(ssb.bot, "cfg", {"accounts": {}, "hidden_accounts": []}))
        self.enterContext(patch.object(ssb_app.IDENTITY, "get", lambda: {"id": "1", "name": "Bot", "avatar": ""}))

    def hb(self, name, honey, age, user_id=0, farm=False, disconnected=False):
        fn = "heartbeat.json" if name == "main" else f"heartbeat_{name}.json"
        (self.bridge / fn).write_text(json.dumps({"name": name, "honey": honey, "t": time.time() - age, "user": user_id,
                                                  "farm": farm, "disconnected": disconnected}), encoding="utf-8")

    def test_zero_one_three_accounts_and_numbers(self):
        api = ssb_app.Api()
        self.assertEqual(api.state(-1)["accounts"], [])
        self.hb("main", 22.13e9, 5, 271936084)
        self.assertEqual(api.state(-1)["accounts"][0]["honeyN"], 22.13e9)
        self.hb("alt", "?", 10, 1065609, farm=True)
        self.hb("old_one_with_a_really_long_name_" + "x" * 40, 9.57e12, 3000)
        accs = api.state(-1)["accounts"]
        self.assertEqual(len(accs), 3)
        alt = next(a for a in accs if a["name"] == "alt")
        self.assertIsNone(alt["honeyN"])                  # unknown balance stays unknown, not 0
        self.assertEqual(alt["honey"], "—")
        self.assertEqual([a["state"] for a in accs if a["honeyN"] == 9.57e12], ["offline"])

    def test_disconnected_is_not_farm_off(self):
        self.hb("alt", 5, 10, farm=True, disconnected=True)
        a = ssb_app.Api().state(-1)["accounts"][0]
        self.assertEqual((a["state"], a["farm"]), ("disconnected", True))

    def test_tds_account_gets_tds_look_and_numbers(self):
        cfg = {"accounts": {"Riczi234": {"managed": True, "chrome_profile": "Astra"}}, "hidden_accounts": []}
        self.enterContext(patch.object(ssb.bot, "cfg", cfg))
        self.enterContext(patch.object(ssb, "ROBLOX_STATE", {"riczi234": {"pid": 1, "hung": False, "lost": False,
                                                                            "bss": False, "tds": True, "user": "5",
                                                                            "game": "Tower Defense Simulator"}}))
        (self.bridge / "tds_Riczi234.json").write_text(json.dumps({"player": "Riczi234", "where": "lobby", "job": "x",
                                                                   "coins": 5404, "gems": 1762, "level": 443,
                                                                   "triumphs": 437, "loses": 838}), encoding="utf-8")
        a = ssb_app.Api().state(-1)["accounts"][0]
        self.assertEqual(a["gameKey"], "tds")
        self.assertEqual((a["tds"]["coins"], a["tds"]["gems"], a["tds"]["running"]), (5404, 1762, True))
        self.hb("main", 22.13e9, 5, 271936084)
        main = next(x for x in ssb_app.Api().state(-1)["accounts"] if x["name"] == "main")
        self.assertEqual((main["gameKey"], main["tds"]), ("bss", None))

    def test_rejoin_one_account_uses_only_that_account(self):
        seen = []

        def call(fn, *args, **kw):
            seen.append((fn, args))
            return (True, "ok")
        with patch.object(ssb_app.RUN, "call", call):
            r = ssb_app.Api().action("alt", "rejoin")
        self.assertTrue(r["ok"])
        self.assertEqual(seen, [(ssb.rejoin_account, ("alt", "rejoin asked"))])

    def test_chart_answer_names_its_account_and_window(self):
        now = int(time.time())
        lines = [f"{now - 600 + i * 10},{1000 + i * 100},10,100,G,0,0,0,0,0,0" for i in range(60)]
        (self.bridge / "stats_log_alt.csv").write_text("\n".join(lines), encoding="utf-8")
        self.hb("alt", 7000, 5)
        api = ssb_app.Api()
        r = api.stat_data("alt", 3)
        self.assertEqual((r["name"], r["hours"]), ("alt", 3))  # the page drops answers for another account / window
        self.assertAlmostEqual(r["data"]["earned"], 5900)
        self.assertIsNone(api.stat_data("nobody", 1)["data"])

    def test_profiles_and_charts_are_scoped_to_the_selected_player(self):
        api = ssb_app.Api()
        for name, tag, count in (("main", "", 2), ("alt", "_alt", 1)):
            self.hb(name, 100, 5)
            extra = {"player": name, "updated": 100, "profile": {"bees": [{"level": 9}] * count}}
            (self.bridge / f"stats_extra{tag}.json").write_text(json.dumps(extra))
            log = [f"{i*10},{count*i},5,10,G,1,2,3,4,5,0,Haste=3" for i in range(1, 4)]
            (self.bridge / f"stats_log{tag}.csv").write_text("\n".join(log))
        for name, count in (("main", 2), ("alt", 1)):
            d = api.account_detail(name)
            self.assertEqual(len(d["profile"]["bees"]), count)
            self.assertEqual(d["profileTime"], 100)
            self.assertEqual(api.stat_data(name, 1)["data"]["dashboard"]["rates"][-1], count / 10)
        # A previous account's untagged snapshot must not leak into the main account.
        (self.bridge / "stats_extra.json").write_text(json.dumps(extra))
        self.assertNotIn("profile", api.account_detail("main"))
        self.assertNotIn("earned", api.account_detail("main"))
        self.assertIsNone(api.stat_data("main", 1)["data"])

    def test_dashboard_handles_spending_disconnects_and_buff_samples(self):
        log = ["10,100,10,100,G,0,0,0,0,0,0,Haste=4",
               "20,200,125,100,G,0,0,0,0,0,1,Haste=10",
               "30,150,20,100,C,0,0,0,0,0,1,",
               "600,950,25,100,T,1,2,3,4,5,2,"]
        (self.bridge / "stats_log.csv").write_text("\n".join(log))
        d = statmonitor.summary(self.bridge, expanded=True)["dashboard"]
        self.assertEqual(d["times"], [10, 20, 30, 600])
        self.assertEqual(d["rates"], [0, 10, 0, 0])
        self.assertEqual(d["bags"], [10, 125, 20, 25])
        self.assertEqual(d["nectars"], [1, 2, 3, 4, 5])
        self.assertEqual(d["buffs"][0]["uptime"], 50)
        self.assertEqual(d["session"]["kills"], 2)
        day = statmonitor.summary(self.bridge, 24, expanded=True)["dashboard"]
        self.assertEqual(max(day["rates"]), 10)
        self.assertEqual(max(day["bags"]), 125)
        self.assertLessEqual(len(day["times"]), 360)

    def test_ant_rounds_never_cross_accounts(self):
        self.hb("main", 80, 5)
        path = self.bridge / "stats_extra.json"
        api = ssb_app.Api()
        history = {"player": "main", "rounds": [{"score": 123}], "best": 123}
        path.write_text(json.dumps({"player": "main", "ant": history}))
        self.assertEqual(api.account_detail("main")["ant"]["best"], 123)
        history["player"] = "alt"
        path.write_text(json.dumps({"player": "main", "ant": history}))
        self.assertNotIn("ant", api.account_detail("main"))

    def test_dashboard_assets_in_page(self):
        html = ssb_app.with_art((ssb_app.RES_DIR / "ui.html").read_text(encoding="utf-8"))
        self.assertIn("function dashboardView(", html)
        self.assertIn("function antHistoryView(", html)
        self.assertIn(".hive-layout", html)

    def test_night_reports_keep_accounts_and_private_state_separate(self):
        api = ssb_app.Api()
        self.hb("main", 80, 5)
        self.hb("alt", 20, 1)
        path = self.bridge / "overnight_main.json"
        row = {"day": "2026-12-17", "seconds": 50, "honey": 40}
        prior = {"day": "2026-12-16", "seconds": 80, "honey": 20}
        path.write_text(json.dumps({"account": "main", "night": row, "prior": prior, "previous": {"job": "private"}}))
        self.assertEqual(api.account_detail("main")["nights"], {"night": row, "prior": prior})
        self.assertIsNone(api.account_detail("alt")["nights"])
        path.write_text(json.dumps({"account": "alt", "night": row}))
        self.assertIsNone(api.account_detail("main")["nights"])
        path.write_text("{")
        self.assertIsNone(api.account_detail("main")["nights"])
        path.write_text(json.dumps({"account": "main", "night": row}))
        self.assertEqual(api.account_detail("main")["nights"], {"night": row})

    def test_status_lines_to_fields(self):
        f = ssb_app._status_fields(["Now: farming Pine Tree Forest", "Honey: 1M", "Farm running, field Pine Tree Forest",
                                    "Route: Blue Hive - step 26/70"])
        self.assertEqual(f["field"], "Pine Tree Forest")
        self.assertEqual(f["route"], "Blue Hive - step 26/70")


class ActivityTests(unittest.TestCase):
    def test_state_changes_become_events_and_survive_restart(self):
        path = Path(self.enterContext(tempfile.TemporaryDirectory())) / "events.json"
        act = ssb_app.Activity(path)
        act.scan([{"name": "alt", "age": 3000}])               # first sight of an old heartbeat: no event
        self.assertEqual(act.recent(), [])
        act.scan([{"name": "alt", "age": 5, "farm": True}])
        act.scan([{"name": "alt", "age": 5, "farm": False}])
        act.scan([{"name": "alt", "age": 5, "disconnected": True}])
        texts = [(e["kind"], e["text"]) for e in act.recent()]
        self.assertEqual(texts, [("Connection", "alt is online again"), ("Farming", "alt started farming"),
                                 ("Farming", "alt stopped farming"), ("Connection", "alt was disconnected")])
        self.assertEqual(len(ssb_app.Activity(path).recent()), 4)   # kept next to the exe
        act.scan([{"name": "alt", "age": 5, "disconnected": True}])
        self.assertEqual(len(act.recent()), 4)                  # no change, no event


class SummaryTests(unittest.TestCase):
    def setUp(self):
        self.bridge = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def write(self, rows):
        (self.bridge / "stats_log.csv").write_text("\n".join(f"{t},{h},0,100,{s},0,0,0,0,0,0" for t, h, s in rows), encoding="utf-8")

    def test_no_data(self):
        self.assertIsNone(statmonitor.summary(self.bridge))
        self.write([(1, 5, "G")])
        self.assertIsNone(statmonitor.summary(self.bridge))

    def test_purchase_is_not_a_loss_and_offline_time_not_counted(self):
        self.write([(1000, 100, "G"), (1010, 300, "G"), (1020, 50, "C"), (1030, 80, "G"), (2000, 90, "G")])
        s = statmonitor.summary(self.bridge, 1)
        self.assertEqual(s["earned"], 240)                 # +200, purchase, +30, +10
        self.assertEqual(sum(s["activity"].values()), 50)  # 5 rows x 10 s each; the 970 s gap (offline) is not filled
        self.assertEqual(s["points"][-1], [2000, 240.0])

    def test_long_logs_are_thinned_but_keep_the_end(self):
        self.write([(t, t, "G") for t in range(1000, 1000 + 10 * 2000, 10)])
        s = statmonitor.summary(self.bridge, 24, max_points=100)
        self.assertEqual(len(s["points"]), 100)
        self.assertEqual(s["points"][-1][1], s["earned"])


if __name__ == "__main__":
    unittest.main()
