import io
import tempfile
import unittest
from pathlib import Path

from PIL import Image

import statmonitor


class ActivityTests(unittest.TestCase):
    def setUp(self):
        self.bridge = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def load(self, entries):
        lines = [f"{t},100,40,100,{state},0,0,0,0,0,0{tail}" for t, state, tail in entries]
        (self.bridge / "stats_log_alt.csv").write_text("\n".join(lines), encoding="utf-8")
        return statmonitor.load(self.bridge, "_alt")[0]

    def test_short_trips_and_combat_survive_a_gather_snapshot(self):
        rows = self.load([(10, "G", ",Haste=2,TTCCBBBOGG")])
        self.assertEqual(rows[0]["buffs"], {"Haste": 2})
        self.assertEqual(statmonitor._times(rows, 0), {"G": 2, "T": 2, "C": 2, "B": 3, "O": 1})

    def test_legacy_and_incomplete_rows_keep_the_original_state(self):
        rows = self.load([(10, "O", ""), (20, "C", ",Focus=1"), (30, "G", ",,TT")])
        self.assertEqual(statmonitor._times(rows, 0), {"G": 10, "C": 10, "O": 10, "T": 0, "B": 0})

    def test_window_edges_duplicate_rows_and_offline_time(self):
        rows = self.load([(10, "C", ",,TTTTTTCCCC"), (10, "C", ""), (15, "B", ""), (900, "G", "")])
        self.assertEqual(statmonitor._times(rows, 6), {"G": 10, "C": 4, "B": 5, "T": 0, "O": 0})

    def test_render_mixed_versions(self):
        self.load([(1700000000 + t, "G", ",,GGTTCBBOGG" if t > 30 else "") for t in range(10, 81, 10)])
        png = statmonitor.render(self.bridge, tag="_alt")
        with Image.open(io.BytesIO(png)) as image:
            self.assertEqual(image.size, (1500, 1040))
            image.verify()

    def test_equipment_purchase_does_not_erase_gains(self):
        balances = [1000, 1200, 100, 150]
        rows = [{"t": t, "honey": value} for t, value in enumerate(balances)]
        self.assertEqual(statmonitor._earnings(rows), [(0, 0), (1, 200), (2, 200), (3, 250)])


if __name__ == "__main__":
    unittest.main()
