#!/usr/bin/env python3
"""RaidProbe.lua (its own probe build only): what a raid lets an addon read.

    python tools/harness/test_raidprobe.py
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import harness  # noqa: E402

SRC = Path(__file__).resolve().parents[2] / "RaidProbe.lua"


class RaidProbe(unittest.TestCase):
    def raid(self):
        w = harness.Wow(player={"level": 60})
        w.login()
        if not w.eval("ns.RaidProbe ~= nil"):
            self.skipTest("the probe loads only in test builds")
        w.run("""IsInInstance = function() return true, "raid" end
            GetInstanceInfo = function() return "Molten Core", "raid", 9, "40 Player", 40, 0, false, 409 end
            IsInRaid = function() return true end
            GetNumGroupMembers = function() return 3 end
            __dead = {}
            GetRaidRosterInfo = function(i) return "Raider" .. i, 0, 1, 60, "Warrior", "WARRIOR", "Molten Core", true, __dead["raid" .. i] or false end
            UnitName = function(u) local i = u:match("^raid(%d+)$") if i then return "Raider" .. i end return "Lethality" end
            UnitIsDeadOrGhost = function(u) return __dead[u] or false end""")
        return w

    def test_records_a_wipe_and_a_kill_quietly(self):
        w = self.raid()
        w.fire("PLAYER_ENTERING_WORLD")
        w.fire("ENCOUNTER_START", 663, "Lucifron", 9, 40)
        w.run('__dead["raid2"] = true __dead["raid3"] = true')
        w.advance(2)
        w.fire("ENCOUNTER_END", 663, "Lucifron", 9, 40, 0)
        w.run('__dead = {}')
        w.advance(2)
        w.fire("ENCOUNTER_START", 663, "Lucifron", 9, 40)
        w.fire("ENCOUNTER_END", 663, "Lucifron", 9, 40, 1)
        self.assertEqual(w.chat, [], "the probe prints nothing unasked")
        p = w.eval("WarpathGlobal.raidProbe")
        pulls = p["pulls"]
        self.assertEqual((pulls[1]["success"], pulls[1]["deadAtEnd"], pulls[1]["deaths"]), (0, 2, 2))
        self.assertEqual((pulls[2]["success"], pulls[2]["deadAtEnd"]), (1, 0))
        self.assertEqual((p["n"]["R2 kill"], p["n"]["R2 wipe or reset"]), (1, 1))

    def test_a_hidden_death_is_counted_not_read(self):
        w = self.raid()
        w.run("issecretvalue = function(v) return v == __SEC end __SEC = {} "
              "UnitIsDeadOrGhost = function() return __SEC end")
        w.advance(2)
        self.assertEqual(w.chat, [])
        self.assertTrue(w.eval('WarpathGlobal.raidProbe.n["R5 dead read SEC"] > 0'))

    def test_on_in_a_raid_group_outside_a_raid_instance(self):
        """raid2: a custom raid zone (Hyjal on this client) may not say "raid"."""
        w = self.raid()
        w.run('IsInInstance = function() return false, "none" end __dead["raid2"] = true')
        w.fire("GROUP_ROSTER_UPDATE")
        w.advance(2)
        n = w.eval("WarpathGlobal.raidProbe.n")
        self.assertEqual(n["R5 death seen"], 1)
        w.run("IsInRaid = function() return false end GetNumGroupMembers = function() return 0 end")
        w.run('__dead["raid3"] = true')
        w.advance(2)
        self.assertEqual(w.eval("WarpathGlobal.raidProbe.n")["R5 death seen"], 1, "off when not in a raid")
        self.assertEqual(w.chat, [])

    def test_no_hooks_no_combat_log_no_blizzard_globals(self):
        src = SRC.read_text(encoding="utf-8")
        for bad in ("hooksecurefunc", '"COMBAT_LOG_EVENT_UNFILTERED"', "SlashCmdList =", "SendAddonMessage"):
            self.assertNotIn(bad, src)


if __name__ == "__main__":
    unittest.main(verbosity=2)
