"""Offline loader integration; synthetic modules never connect to Roblox or the network."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
LUAU = os.environ.get("LUAU_BIN") or shutil.which("luau")


def literal(value):
    marker = "="
    while "]" + marker + "]" in value:
        marker += "="
    return "[" + marker + "[" + value + "]" + marker + "]"


@unittest.skipUnless(LUAU, "Install Luau or set LUAU_BIN")
class LoaderStartupTests(unittest.TestCase):
    def test_passive_until_splash_completion(self):
        prefix = "local loaderSource=" + literal((ROOT / "loader.lua").read_text(encoding="utf-8"))
        prefix += "\nlocal startupSource=" + literal((ROOT / "startup.lua").read_text(encoding="utf-8"))
        fixture = (ROOT / "tests/loader_mocks.luau").read_text(encoding="utf-8")
        for scenario in ("success", "skip", "failure", "no_intro", "superseded_during_load",
                         "superseded_before_reveal", "reveal_failure", "no_bridge_marker", "bridge_disabled"):
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "loader_check.luau"
                path.write_text(prefix + "\nlocal scenario=" + literal(scenario) + "\n" + fixture,
                                encoding="utf-8")
                result = subprocess.run([LUAU, str(path)], capture_output=True, text=True, timeout=15)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
