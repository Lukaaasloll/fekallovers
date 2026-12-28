"""Exercise the actual standalone unload entrypoint without Roblox or the network."""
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
class UnloadTests(unittest.TestCase):
    def test_unload_and_repeat(self):
        prefix = "local unloadSource=" + literal((ROOT / "unload.lua").read_text(encoding="utf-8"))
        prefix += "\nlocal startupSource=" + literal((ROOT / "startup.lua").read_text(encoding="utf-8"))
        fixture = (ROOT / "tests/unload_mocks.luau").read_text(encoding="utf-8")
        for scenario in ("loading", "running", "legacy", "cleanup_errors", "no_session", "no_player"):
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "unload_check.luau"
                path.write_text(prefix + "\nlocal scenario=" + literal(scenario) + "\n" + fixture,
                                encoding="utf-8")
                result = subprocess.run([LUAU, str(path)], capture_output=True, text=True, timeout=15)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
