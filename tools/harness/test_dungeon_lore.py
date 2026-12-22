"""Dungeons tab data (3.9.0): Forever's own dungeons in DungeonLore, wing sweeps, side-fight bosses, and runs
saved by the test12 recorder (no run log) coming back as a history row with their kept loot (Joe, 2026-12-17)."""
import sys, unittest
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import harness

# Joe's warrior's City of Dalaran run as test12 saved it: totals only (his SavedVariables, 2026-12-17).
T = 1797480513
SEED = r'''
ns.gdb.dgChars = { ["Derelect-Armstrong"] = { class = "WARRIOR",
  dg = { [2959] = { name = "City of Dalaran", runs = 1, best = 3016, bestAt = %(t)d, first = %(t)d - 245, last = %(t)d,
    kills = 137, deaths = 1, bosses = { ["Arcane Anomaly"] = 1, ["Atrexis the Grave Knight"] = 1, ["Fel Ancient"] = 1,
      ["Mana Devourer"] = 1, ["Mana Elemental"] = 1, ["Shade of the Archmage"] = 1, ["Unstable Sentinel"] = 1 } } },
  mates = { Race = { n = 1, last = %(t)d, class = "Priest" }, Maginus = { n = 1, last = %(t)d, class = "Warlock" },
            Old = { n = 3, last = %(t)d - 86400, class = "Mage" } },
  loot = { [9797] = { t = %(t)d + 1305, dg = 2959 } },
  rolls = { greed = { n = 12, sum = 640, won = 1 }, need = { n = 0, sum = 0, won = 0 },
    best = { t = %(t)d + 1305, kind = "greed", roll = 99, item = "|cnIQ2:|Hitem:9797::|h[Ivycloth Pants of Nature Protection]|h|r" },
    cruel = { t = %(t)d + 1554, kind = "greed", roll = 91, beat = 95, item = "|cnIQ3:|Hitem:273035::|h[Mana-Warped Chain Shirt]|h|r" } },
  kept = {}, notes = {} } }
ns.ChronDungeons.state.who = "all"
''' % {"t": T}


class DungeonLore(unittest.TestCase):
    def setUp(self):
        self.w = harness.Wow()
        self.w.login()

    def test_dalaran_is_known_with_its_seven_bosses(self):
        self.assertEqual(self.w.eval("ns.DungeonLore.BY[2959].name"), "City of Dalaran")
        self.assertEqual(self.w.eval("#ns.DungeonLore.BY[2959].bosses"), 7)
        self.assertEqual(self.w.eval("ns.ChronDungeons.LIST[9].id"), 2959)     # after Razorfen Kraul, by level

    def test_forever_dungeon_is_adopted_by_name(self):
        self.assertIsNone(self.w.eval("ns.DungeonLore.BY[99001]"))
        self.assertEqual(self.w.eval("ns.DungeonLore.Adopt(99001, 'Alcaz Prison').place"), "Dustwallow Marsh")
        self.assertEqual(self.w.eval("ns.DungeonLore.BY[99001].bosses[5]"), "Blazeroar")

    def test_sweep_counts_one_wing(self):
        cath = "{ 'High Inquisitor Fairbanks', 'Scarlet Commander Mograine', 'High Inquisitor Whitemane' }"
        got = self.w.eval("table.concat(ns.DungeonLore.Earned(189, { t = 0, len = 900, deaths = 1, bosses = %s }), ',')" % cath)
        self.assertIn("sweep", got.split(","))
        got = self.w.eval("table.concat(ns.DungeonLore.Earned(189, { t = 0, len = 900, deaths = 1, bosses = { 'Herod', 'Arcanist Doan' } }), ',')")
        self.assertIn("sweep", got.split(","))                                   # the Armory is Herod alone
        got = self.w.eval("table.concat(ns.DungeonLore.Earned(189, { t = 0, len = 900, deaths = 1, bosses = { 'Arcanist Doan' } }), ',')")
        self.assertNotIn("sweep", got.split(","))
        self.assertEqual(self.w.eval("ns.DungeonLore.Feats(189)[#ns.DungeonLore.Feats(189) - 1].short"), "A whole wing, one run")
        self.assertEqual(self.w.eval("ns.DungeonLore.Feats(36)[#ns.DungeonLore.Feats(36) - 1].short"), "Every boss, one run")

    def test_side_fights_never_block_a_sweep(self):
        self.w.run("H_got = table.concat(ns.DungeonLore.Earned(36, { t = 0, len = 900, deaths = 0, bosses = ns.DungeonLore.BY[36].bosses }), ',')")
        got = self.w.eval("H_got")
        self.assertIn("sweep", got.split(","))
        self.assertEqual(self.w.eval("ns.DungeonLore.BY[36].extra[1]"), "Miner Johnson")

    def test_test12_run_comes_back_as_a_history_row(self):
        self.w.run(SEED)
        self.w.run("H = ns.ChronDungeons.Gather() H_o = H.dg[2959] H_r = H_o.log[1]")
        self.assertEqual(self.w.eval("#H_o.log"), 1)
        self.assertEqual(self.w.eval("H_r.len"), 3016)
        self.assertEqual(self.w.eval("H_r.t"), T)
        self.assertEqual(self.w.eval("#H_r.bosses"), 7)
        self.assertTrue(self.w.eval("H_r.early"))
        self.assertEqual(self.w.eval("#H_r.party"), 2)                           # the day's companions, not older ones
        self.assertEqual(self.w.eval("#H_r.drops"), 2)                           # the pants won, the shirt lost
        self.assertTrue(self.w.eval("H_r.drops[1].me"))
        self.assertEqual(self.w.eval("H_r.drops[2].wroll"), 95)
        self.assertEqual(self.w.eval("H_o.secs"), 3016)                          # Average run: 50m, not none
        self.assertEqual(self.w.eval("H_o.feats.sweep.n"), 1)                    # all seven: Clean sweep (D2)
        self.assertIsNone(self.w.eval("H_o.feats.untouched"))                    # one death
        self.assertEqual(self.w.eval("H.entered .. ' of ' .. #H.rows"), "1 of 21")    # (the Spire is two)

    def test_logged_runs_are_left_alone(self):
        self.w.run(SEED)
        self.w.run("local d = ns.gdb.dgChars['Derelect-Armstrong'].dg[2959] d.log = { { t = 5, len = 60, bosses = {} } } "
                   "H = ns.ChronDungeons.Gather()")
        self.assertEqual(self.w.eval("#H.dg[2959].log"), 1)
        self.assertIsNone(self.w.eval("H.dg[2959].log[1].early"))


if __name__ == "__main__":
    unittest.main()
