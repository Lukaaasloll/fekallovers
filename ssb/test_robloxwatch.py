"""Roblox reader: log parsing and the per-account rejoin decisions (no Windows needed)."""
import tempfile
import unittest
from pathlib import Path

import robloxwatch as rw

JOIN = ("2026-12-24T19:00:00.000Z,1.0,1a2b,6 [FLog::GameJoinLoadTime] Report game_join_loadtime: "
        "placeid:1537690962, gameid:abc, userid:271936084, loadtime:12.5\n")
LOST = ("2026-12-24T19:30:00.000Z,2.0,1a2b,7 [FLog::Network] Disconnection Notification. Reason: 277\n")
REJOIN = "2026-12-24T19:31:00.000Z,3.0,1a2b,6 [FLog::Output] ! Joining game 'x' place 1537690962 at y\n"
T_LOST = 1798140600.0   # 2026-12-24T19:30:00Z

NAMES = {"1": "AbsoluteLucky", "2": "JustLukas_cz12", "3": "gprim3"}


def inst(pid, user, started=0.0, hung=False, lost_at=None, why=""):
    return {"pid": pid, "user": user, "started": started, "hung": hung, "lost_at": lost_at, "lost_why": why}


class LogTailTests(unittest.TestCase):
    def test_account_disconnect_and_own_rejoin(self):
        t = rw.LogTail(Path("x"))
        t.feed(JOIN, now=0)
        self.assertEqual((t.user, t.place, t.lost_at), ("271936084", "1537690962", None))
        t.feed(LOST, now=5)
        self.assertEqual((t.lost_at, t.lost_why), (T_LOST, "277"))
        t.feed(REJOIN, now=6)
        self.assertIsNone(t.lost_at)

    def test_teleport_to_lobby_is_not_lost(self):
        t = rw.LogTail(Path("x"))
        t.feed(JOIN + LOST, now=0)
        t.feed("2026-12-24T19:30:05.000Z,9.0,1a2b,6 [FLog::SessionTransitionFSM] Teleported\n", now=1)
        self.assertIsNone(t.lost_at)

    def test_reads_only_finished_lines_incrementally(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "0.1_20261224T185900Z_Player_ab12_last.log"
            p.write_text(JOIN + LOST[:30], encoding="utf-8")
            t = rw.LogTail(p)
            t.update(now=1)
            self.assertEqual(t.user, "271936084")
            self.assertIsNone(t.lost_at)
            with open(p, "a", encoding="utf-8") as f:
                f.write(LOST[30:])
            t.update(now=2)
            self.assertEqual(t.lost_why, "277")

    def test_log_matched_by_launch_time(self):
        logs = [Path("0.1_20261224T185900Z_Player_ab12_last.log"), Path("0.1_20261224T190500Z_Player_cd34_last.log")]
        self.assertEqual(rw._log_by_time(T_LOST - 25 * 60 + 5, logs), logs[1])   # 19:05:05
        self.assertIsNone(rw._log_by_time(T_LOST + 3600, logs))


class WatchTests(unittest.TestCase):
    def setUp(self):
        self.w = rw.Watch()

    def run_until(self, snaps, start=1000.0, step=15.0):
        acts, now = [], start
        for snap in snaps:
            acts += self.w.step(snap, now, NAMES)
            now += step
        return acts

    def test_frozen_window_rejoins_that_account_only(self):
        healthy = [inst(10, "1"), inst(20, "2")]
        frozen = [inst(10, "1"), inst(20, "2", hung=True)]
        acts = self.run_until([healthy] * 2 + [frozen] * 8)
        self.assertEqual(acts, [("rejoin", "JustLukas_cz12", 20, "not responding")])

    def test_short_freeze_is_ignored(self):
        acts = self.run_until([[inst(10, "1", hung=True)]] * 4 + [[inst(10, "1")]] * 4)
        self.assertEqual(acts, [])

    def test_lost_connection_rejoins_after_a_minute(self):
        acts = self.run_until([[inst(10, "1"), inst(20, "3", lost_at=1000.0, why="277")]] * 6)
        self.assertEqual(acts, [("rejoin", "gprim3", 20, "lost connection (277)")])

    def test_out_of_memory_rejoins_right_away(self):
        acts = self.run_until([[inst(10, "1"), dict(inst(20, "3"), oom_at=1000.0)]] * 3)
        self.assertEqual(acts, [("rejoin", "gprim3", 20, "out of memory")])

    def test_log_marks_out_of_memory(self):
        t = rw.LogTail(Path("x"))
        t.feed(JOIN + "2026-12-25T09:58:05.459Z,1.0,5ae0,6,Error [FLog::CreatorError] Error: not enough memory\n", now=0)
        self.assertIsNotNone(t.oom_at)

    def test_crashed_while_others_run(self):
        acts = self.run_until([[inst(10, "1"), inst(20, "2")]] + [[inst(10, "1")]] * 4)
        self.assertEqual(acts, [("rejoin", "JustLukas_cz12", None, "Roblox closed or crashed")])

    def test_everything_closed_together_is_you(self):
        acts = self.run_until([[inst(10, "1"), inst(20, "2")]] + [[]] * 10)
        self.assertEqual(acts, [("all_closed",)])

    def test_fresh_roblox_gets_time_to_load(self):
        acts = self.run_until([[inst(10, "1", started=1000.0, hung=True)]] * 10)   # 135 s < GRACE
        self.assertEqual(acts, [])

    def test_killing_the_only_window_is_not_all_closed(self):
        frozen = [inst(10, "1", hung=True)]
        acts = self.run_until([[inst(10, "1")]] + [frozen] * 8 + [[]] * 8)
        self.assertEqual(acts, [("rejoin", "AbsoluteLucky", 10, "not responding")])

    def test_unknown_or_unwatched_account_is_left_alone(self):
        acts = self.run_until([[inst(10, None, hung=True), inst(20, "99", hung=True)]] * 10)
        self.assertEqual(acts, [])

    def test_retries_spaced_then_gives_up_then_recovers(self):
        now = 1000.0
        acts = []
        for _ in range(int(3 * rw.SPACING / 15) + 200):
            acts += self.w.step([inst(10, "1", lost_at=900.0)], now, NAMES)
            now += 15
        kinds = [a[0] for a in acts]
        self.assertEqual(kinds, ["rejoin"] * rw.MAX_TRIES + ["gave_up"])
        rejoin_times = [a for a in acts if a[0] == "rejoin"]
        self.assertEqual(len(rejoin_times), 3)
        acts, relaunched = [], now
        for _ in range(30):
            acts += self.w.step([inst(11, "1", started=relaunched)], now, NAMES)
            now += 15
        self.assertEqual(acts, [("ok", "AbsoluteLucky")])

    def test_rejoin_that_starts_the_right_account(self):
        frozen = [inst(10, "1"), inst(20, "2", hung=True)]
        back = [inst(10, "1"), inst(21, "2", started=2000.0)]
        acts = self.run_until([[inst(10, "1"), inst(20, "2")]] + [frozen] * 8 + [[inst(10, "1")]] * 3 + [back] * 30)
        self.assertEqual([a[0] for a in acts], ["rejoin"])

    def test_rejoin_that_starts_another_account_stops(self):
        frozen = [inst(10, "1"), inst(20, "2", hung=True)]
        wrong = [inst(11, "1", started=2000.0)]          # profile of JustLukas_cz12 is signed in to AbsoluteLucky
        acts = self.run_until([[inst(10, "1"), inst(20, "2")]] + [frozen] * 8 + [wrong] * 80)
        self.assertEqual(acts[:2], [("rejoin", "JustLukas_cz12", 20, "not responding"),
                                    ("wrong_account", "JustLukas_cz12", "AbsoluteLucky")])
        self.assertNotIn("rejoin", [a[0] for a in acts[2:]])


if __name__ == "__main__":
    unittest.main()


def test_hub_account_linked_to_roblox_user_after_launch(monkeypatch):
    import time as _t
    import bot as b
    cfg = {"accounts": {"KryStof": {"managed": True, "watch": True}}}
    monkeypatch.setattr(b.bot, "cfg", cfg)
    monkeypatch.setattr(b, "accounts", lambda: [])
    monkeypatch.setattr(b, "save_config", lambda c: None)
    now = _t.time()
    monkeypatch.setattr(b, "CHROME_OPENED", {"krystof": (now - 30, "dir")})
    monkeypatch.setattr(b, "USER_NAMES", {"777": "krystof_29", "5": "AbsoluteLucky"})
    snap = [{"user": "777", "started": now - 10}, {"user": "5", "started": now - 3600}]
    assert b.link_launched_accounts(snap) == [("KryStof", "777", "krystof_29")]
    assert b.USER_NAMES["777"] == "KryStof"
    assert cfg["accounts"]["KryStof"]["user_id"] == "777" and cfg["accounts"]["KryStof"]["roblox_name"] == "krystof_29"
    assert b.link_launched_accounts(snap) == []       # already linked
