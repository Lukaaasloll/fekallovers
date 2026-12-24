"""The Hub closes only the Chrome of the Vesper profile it opened, never another Chrome."""
import unittest
from types import SimpleNamespace
from unittest.mock import patch

import bot


def proc(pid, name, cmd):
    return SimpleNamespace(pid=pid, info={"pid": pid, "name": name, "cmdline": cmd})


class ProfileChromeTests(unittest.TestCase):
    def test_matches_only_that_user_data_dir(self):
        d = "/tmp/Vesper Hub/Chrome/user-justlukas_cz12"
        procs = [proc(1, "chrome.exe", ["chrome.exe", f"--user-data-dir={d}", "--no-first-run"]),
                 proc(2, "chrome.exe", ["chrome.exe", "--type=renderer", f"--user-data-dir={d}"]),
                 proc(3, "chrome.exe", ["chrome.exe", "--user-data-dir=/tmp/Vesper Hub/Chrome/user-absolutelucky"]),
                 proc(4, "chrome.exe", ["chrome.exe", "--profile-directory=Default"]),
                 proc(5, "RobloxPlayerBeta.exe", ["x", f"--user-data-dir={d}"])]
        fake = SimpleNamespace(process_iter=lambda attrs: procs)
        with patch.object(bot.robloxwatch, "psutil", fake):
            self.assertEqual([p.pid for p in bot.profile_chrome(d)], [1, 2])


if __name__ == "__main__":
    unittest.main()
