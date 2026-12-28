"""Exercise the actual watchdog loops without Discord, Chrome or a running game."""
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import AsyncMock, Mock, patch

import bot


class EndOfTicks(Exception):
    """Stop the watchdog at its next sleep, outside the retry handler."""


class WatchdogTests(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.bridge = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.enterContext(patch.object(bot, "POLLENIX_BRIDGE", self.bridge))
        self.clock = self.enterContext(patch.object(bot, "time"))
        self.clock.time.return_value = 10000
        self.config = {"watchdog": True, "watchdog_minutes": 4,
                       "accounts": {"alt": {"chrome_profile": "Profile 1"}}}
        self.enterContext(patch.object(bot.bot, "cfg", self.config))
        self.enterContext(patch.object(bot.bot, "dm", AsyncMock()))
        self.restart = self.enterContext(patch.object(bot, "rejoin", AsyncMock()))
        self.single = self.enterContext(patch.object(bot, "rejoin_account", AsyncMock()))
        self.running = self.enterContext(patch.object(bot, "roblox_running", Mock(return_value=True)))
        # These tests cover the heartbeat fallback, regardless of whether the
        # machine running them has the optional native window reader installed.
        self.enterContext(patch.object(bot, "READER", Mock(available=False)))

    def heartbeat(self, name, age=0, disconnected=False):
        filename = "heartbeat.json" if name == "main" else f"heartbeat_{name}.json"
        data = {"name": name, "t": self.clock.time() - age, "disconnected": disconnected}
        (self.bridge / filename).write_text(json.dumps(data), encoding="utf-8")

    async def ticks(self, loop, *updates):
        remaining = iter(updates)

        async def advance(seconds):
            update = next(remaining, None)
            if update is None:
                raise EndOfTicks
            self.clock.time.return_value += seconds
            update()

        with patch.object(bot.asyncio, "sleep", advance), self.assertRaises(EndOfTicks):
            await loop()

    def one_down(self):
        self.heartbeat("main", age=10)
        self.heartbeat("alt", disconnected="lost connection")

    async def test_newer_disconnect_cannot_restart_a_live_account(self):
        await self.ticks(bot.watchdog_loop, *([self.one_down] * 6))
        self.restart.assert_not_awaited()

    async def test_unwatched_live_account_is_protected_even_when_process_check_fails(self):
        self.config["accounts"]["main"] = {"watch": False}
        self.running.return_value = False
        await self.ticks(bot.watchdog_loop, *([self.one_down] * 6))
        self.restart.assert_not_awaited()

    async def test_unreadable_sibling_does_not_hide_a_healthy_heartbeat(self):
        (self.bridge / "heartbeat_alt.json").write_text('{"t":"invalid"}', encoding="utf-8")
        (self.bridge / "heartbeat_other.json").write_text('{"t":', encoding="utf-8")
        self.heartbeat("main", age=240)
        self.assertEqual(["main"], bot.account_names())
        self.assertTrue(bot.account_alive(bot.accounts()[0], 240))

    async def test_only_the_failed_profile_rejoins(self):
        def healthy():
            self.heartbeat("main")
            self.heartbeat("alt")

        await self.ticks(bot.account_watch_loop, healthy, self.one_down, self.one_down, healthy)
        self.single.assert_awaited_once_with("alt", "stopped answering")
        self.restart.assert_not_awaited()

    async def test_all_down_waits_two_minutes_then_restarts_once(self):
        def down():
            self.heartbeat("main", age=300)
            self.heartbeat("alt", disconnected=True)

        def check_delay():
            self.restart.assert_not_awaited()
            down()

        await self.ticks(bot.watchdog_loop, down, down, down, down, check_delay, down)
        self.restart.assert_awaited_once()

    async def test_recovery_clears_the_restart_timer(self):
        def down():
            self.heartbeat("main", age=300)
            self.heartbeat("alt", disconnected=True)

        await self.ticks(bot.watchdog_loop, down, down, down, down, self.one_down, down, down)
        self.restart.assert_not_awaited()

    async def test_disabled_profile_does_not_rejoin(self):
        self.config["accounts"]["alt"]["watch"] = False
        await self.ticks(bot.account_watch_loop, lambda: self.heartbeat("alt"), self.one_down)
        self.single.assert_not_awaited()


if __name__ == "__main__":
    unittest.main()
