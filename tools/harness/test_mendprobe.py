#!/usr/bin/env python3
"""MendProbe.lua (its own probe build only): resurrect offers and repair spend.

    python tools/harness/test_mendprobe.py
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import harness  # noqa: E402


class MendProbe(unittest.TestCase):
    def test_records_rez_and_repair_quietly(self):
        w = harness.Wow(player={"level": 60})
        w.login()
        w.run("__cost, __money = 5000, 100000 GetRepairAllCost = function() return __cost, true end "
              "GetMoney = function() return __money end CanMerchantRepair = function() return true end")
        w.fire("RESURRECT_REQUEST", "Priestly")
        w.fire("MERCHANT_SHOW")
        w.run("__cost, __money = 0, 95000")
        w.fire("PLAYER_MONEY")
        w.fire("MERCHANT_CLOSED")
        self.assertEqual(w.chat, [])
        n = w.eval("WarpathGlobal.mendProbe.n")
        self.assertEqual((n["Q8 name readable"], n["Q9 repair matched"]), (1, 1))

    def test_no_hooks_and_no_combat_log(self):
        src = (Path(__file__).resolve().parents[2] / "MendProbe.lua").read_text(encoding="utf-8")
        for bad in ("hooksecurefunc", '"COMBAT_LOG_EVENT_UNFILTERED"', "RepairAllItems =", "SlashCmdList ="):
            self.assertNotIn(bad, src)


if __name__ == "__main__":
    unittest.main(verbosity=2)
