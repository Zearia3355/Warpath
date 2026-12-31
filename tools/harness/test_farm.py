#!/usr/bin/env python3
"""Farm.lua: farming a dungeon for its gold. Start and stop, what counts as its
time and gold, the copies entered this hour, and the records kept apart.

    python tools/harness/test_farm.py
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402
from test_log import save_char, save_global, serialise  # noqa: E402

STUBS = r'''
local H = ...
H.dg, H.id, H.kind, H.grouped, H.lead, H.money = nil, 209, "party", false, false, 100
local base = GetInstanceInfo
GetInstanceInfo = function() if H.dg then return H.dg, H.kind, 1, "Normal", 5, 0, false, H.id end return base() end
IsInInstance = function() if H.dg then return true, H.kind end return false, "none" end
IsInGroup = function() return H.grouped end
UnitIsGroupLeader = function(u) return u == "player" and H.lead end
GetMoney = function() return H.money end
INSTANCE_RESET_SUCCESS = "%s has been reset."
said = {}
'''
ZF = ["Antu'sul", "Theka the Martyr", "Witch Doctor Zum'rah", "Nekrum Gutchewer", "Shadowpriest Sezz'ziz",
      "Sergeant Bly", "Hydromancer Velratha", "Gahz'rilla", "Ruuzlu", "Chief Ukorz Sandscalp"]
UKORZ = ZF[-1]
RESET = 60
# everything of a dungeon's record that is a record, not a total
RECORDS = ["best", "bestAt", "bestOld", "fast", "full", "clk", "bfast"]


class Base(unittest.TestCase):
    def setUp(self):
        self.boot()

    def boot(self):
        self.w = Wow()
        self.w.lua.execute(STUBS, self.w.H)
        self.H = self.w.H
        self.w.login()
        self.H.now = int(self.H.now) + 0.5      # mid-second: sums of fractions never cross a whole one
        self.w.run("local p = ns.Print ns.Print = function(s) said[#said + 1] = tostring(s) p(s) end")

    def tearDown(self):
        e = self.w.H.errors
        self.assertEqual([str(e[i]) for i in range(1, len(e or []) + 1)], [])

    def ev(self, *a): self.w.fire(*a)
    def d(self, id=209): return f"ns.Deeds.Rec().dg[{id}]"
    def ser(self, expr): return serialise(self.w, expr)[0]
    def now(self): return self.w.eval("time()")
    def farm(self): return self.w.eval("ns.Farm.Live()")
    def farms(self, id=209):
        n = self.w.eval(f"{self.d(id)} and {self.d(id)}.farm and #{self.d(id)}.farm.farms or 0")
        return [self.w.eval(f"{self.d(id)}.farm.farms[{i + 1}]") for i in range(n)]
    def toggle(self): self.w.run("ns.Dispatch('farm')")

    def enter(self, name="Zul'Farrak", id=209, kind="party"):
        self.H.dg, self.H.id, self.H.kind = name, id, kind
        self.w.run(f"ns.S.inInstance = true")
        self.ev("ZONE_CHANGED_NEW_AREA")

    def leave(self):
        self.H.dg = None
        self.w.run("ns.S.inInstance = false")
        self.ev("ZONE_CHANGED_NEW_AREA")

    def fight(self):
        self.ev("PLAYER_REGEN_DISABLED")
        self.ev("PLAYER_REGEN_ENABLED")

    def coin(self, copper):
        self.ev("LOOT_OPENED")
        self.H.money = self.H.money + copper
        self.ev("PLAYER_MONEY")
        self.ev("LOOT_CLOSED")
        self.w.advance(3)

    def boss(self, name, dur=30):
        self.ev("ENCOUNTER_START", 1, name, 1, 5)
        self.w.advance(dur)
        self.ev("ENCOUNTER_END", 1, name, 1, 5, 1)

    def reset(self, name="Zul'Farrak"):
        self.ev("CHAT_MSG_SYSTEM", f"{name} has been reset.")

    def run_zf(self, bosses=ZF, gold=10000, dur=30, reset=True):
        self.enter()
        self.w.advance(10)
        self.fight()
        for b in bosses: self.boss(b, dur)
        self.coin(gold)
        self.leave()
        self.w.advance(RESET)
        if reset: self.reset()


    def reload(self, away=0, edit=None):
        """Log out (or /reload, away = 0) and back in, through the saved files."""
        if edit: self.w.run(edit)
        now, dg = self.H.now + away, self.H.dg
        account, char = save_global(self.w, "farm")[0], save_char(self.w, "farm")
        self.w = Wow(char, account)
        self.w.lua.execute(STUBS, self.w.H)
        self.H = self.w.H
        self.H.now, self.H.dg = now, dg
        self.w.login()
        self.w.run("local p = ns.Print ns.Print = function(s) said[#said + 1] = tostring(s) p(s) end")


class StartStop(Base):
    def test_outside_first(self):
        t0 = self.now()
        self.toggle()
        self.assertEqual((self.farm().t, self.farm().id), (t0, None))
        self.w.advance(120)
        self.enter()
        self.assertEqual((self.farm().t, self.farm().id), (t0, 209))
        self.assertAlmostEqual(self.farm().secs, 120, delta=1)
        self.assertEqual(self.w.eval("ns.db.run.farm"), t0)

    def test_mid_run_counts_from_the_door(self):
        self.enter()
        t = self.now()
        self.fight()
        self.coin(5000)
        self.w.advance(600)
        self.toggle()
        f = self.farm()
        self.assertEqual((f.t, f.gold, f.id), (t, 5000, 209))
        self.coin(700)
        self.assertEqual(self.farm().gold, 5700)
        self.boss(UKORZ)
        self.leave()
        self.w.advance(60)
        self.toggle()
        [e] = self.farms()
        self.assertEqual((e.t, e.gold, e.runs), (t, 5700, 1))
        self.assertEqual(e.stop, self.now())
        self.assertIsNone(self.w.eval("ns.db.farm"))
        self.assertIsNone(self.w.eval("ns.Deeds.Rec().farm"))
        self.assertEqual(self.w.eval(self.d() + ".best"), None)

    def test_five_runs_back_to_back(self):
        for own in (True, False):       # your own reset message, or a leader's nobody tells you of
            with self.subTest(own=own):
                self.boot()
                self.H.grouped = not own
                t0 = self.now()
                self.toggle()
                for i in range(5):
                    self.run_zf(gold=20000, reset=own)
                self.assertEqual(self.farm().n, 5)
                self.toggle()
                [e] = self.farms()
                self.assertEqual((e.runs, e.gold, e.t, e.stop), (5, 100000, t0, self.now()))
                self.assertEqual(self.w.eval(self.d() + ".runs"), 5)
                self.assertGreater(e.stop - e.t, e.secs + 4 * RESET)     # the resets are in its time

    def test_a_leaders_reset_short_of_the_last_boss(self):
        """No message, no end boss: the second copy shows only by its first boss standing again."""
        self.H.grouped = True
        self.toggle()
        for _ in range(3): self.run_zf(ZF[:3], reset=False)
        self.assertEqual(self.farm().n, 3)
        self.toggle()
        self.assertEqual((self.farms()[0].runs + 0, self.farms()[0].gold), (2, 30000))    # the third is still open
        self.w.advance(31 * 60)
        self.assertEqual(self.farms()[0].runs, 3)
        self.assertEqual(self.w.eval(self.d() + ".runs"), 3)

    def test_started_after_an_unseen_reset(self):
        """Farming begun in the second copy: the first run, only told apart later, stays a normal one."""
        self.H.grouped = True
        self.run_zf(ZF[:3], gold=4000, reset=False)
        self.enter()
        t2 = self.now()
        self.w.advance(100)
        self.fight()
        self.coin(300)
        self.toggle()
        self.boss(ZF[0])
        self.assertEqual((self.farm().t, self.farm().gold), (t2, 300))
        self.assertEqual(self.w.eval(self.d() + ".runs"), 1)
        self.assertIsNone(self.w.eval(self.d() + ".log[1].farm"))
        self.assertEqual(self.w.eval("ns.db.run.farm"), t2)

    def test_selling_between_is_time_not_gold(self):
        self.toggle()
        self.run_zf(gold=20000)
        gold, secs = self.farm().gold, self.farm().secs
        self.ev("MERCHANT_SHOW")
        self.H.money = self.H.money + 90000
        self.ev("PLAYER_MONEY")
        self.ev("MERCHANT_CLOSED")
        self.w.advance(300)
        self.assertEqual((self.farm().gold, self.farm().secs), (gold, self.farm().secs))
        self.assertAlmostEqual(self.farm().secs, secs + 300, delta=1)
        self.coin(150)      # a wolf on the road
        self.assertEqual(self.farm().gold, gold + 150)

    def test_items_count_at_vendor_price(self):
        self.toggle()
        self.enter()
        self.w.run("""local link = "|cff1eff00|Hitem:77::|h[Item 77]|h|r"
            C_Item = C_Item or {}
            C_Item.GetItemInfo = function(l) return "Item 77", link, 2, 30, 0, "Armor", "Cloth", 1, "INVTYPE_CHEST", 0, 1234 end
            LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
            ns.Deeds.Current().goods = 0""")
        ready = self.w.eval("ns.Farm.Live().gold")
        self.w.run("ns.Farm.Loot(0)")
        self.ev("CHAT_MSG_LOOT", "You receive loot: |cff1eff00|Hitem:77::|h[Item 77]|h|r.")
        got = self.w.eval("ns.db.run.goods")
        self.assertEqual(self.farm().gold - ready, got)

    def test_ends_by_itself(self):
        self.toggle()
        self.run_zf(gold=20000)
        last = self.w.eval("ns.db.farm.last")
        self.w.advance(29 * 60)
        self.assertIsNotNone(self.farm())
        self.w.advance(5 * 60)
        self.assertIsNone(self.w.eval("ns.db.farm"))
        [e] = self.farms()
        self.assertEqual(e.stop, last)
        self.coin(999)      # not counted into one that is over
        self.assertEqual(self.farms()[0].gold, 20000)
        self.toggle()       # and a new one is its own
        self.run_zf(gold=500)
        self.toggle()
        a, b = self.farms()
        self.assertEqual((a.gold, a.runs, b.gold, b.runs), (20000, 1, 500, 1))
        self.assertGreater(b.t, a.stop)

    def test_forgotten_farm_and_a_new_run(self):
        """Half an hour of nothing, then a run in the same breath: the run is a normal one."""
        self.toggle()
        self.run_zf(gold=20000)
        self.w.run("ns.db.farm.last = time() - 1801")
        self.run_zf(gold=30000)
        self.assertEqual(self.farms()[0].gold, 20000)
        self.assertIsNone(self.w.eval(self.d() + ".log[2].farm"))
        self.assertIsNotNone(self.w.eval(self.d() + ".best"))

    def test_fights_outside_keep_it_on(self):
        self.toggle()
        self.run_zf()
        for _ in range(3):
            self.w.advance(20 * 60)
            self.fight()
        self.assertIsNotNone(self.farm())

    def test_reload_in_the_middle(self):
        self.toggle()
        t = self.farm().t
        self.enter()
        self.fight()
        self.coin(4000)
        self.reload()
        f = self.farm()
        self.assertEqual((f.t, f.gold, f.id, f.n), (t, 4000, 209, 1))
        self.assertTrue(self.w.eval("rawequal(ns.db.farm, ns.Deeds.Rec().farm)"))
        self.coin(50)
        self.assertEqual(self.w.eval("ns.Deeds.Rec().farm.gold"), 4050)
        self.assertEqual(self.w.eval("ns.db.run.farm"), t)

    def test_logged_out_too_long(self):
        self.toggle()
        self.enter()
        self.fight()
        self.coin(4000)
        last = self.w.eval("ns.db.farm.last")
        self.reload(away=3 * 3600)
        self.assertIsNone(self.farm())
        [e] = self.farms()
        self.assertEqual((e.stop, e.gold, e.runs), (last, 4000, 1))

    def test_another_dungeon(self):
        self.toggle()
        self.run_zf(gold=20000)
        last = self.w.eval("ns.db.farm.last")
        self.w.advance(400)
        self.enter("Maraudon", 349)
        t = self.now()
        self.assertEqual((self.farm().t, self.farm().id, self.farm().gold), (t, 349, 0))
        [e] = self.farms()
        self.assertEqual((e.stop, e.gold, e.runs), (last, 20000, 1))
        self.fight()
        self.coin(77)
        self.boss("Noxxion")
        self.leave()
        self.w.advance(60)
        self.toggle()
        self.w.advance(31 * 60)         # (not its last boss: the run stays open a while)
        self.assertEqual((self.farms(349)[0].gold, self.farms(349)[0].runs), (77, 1))
        self.assertEqual(self.farms()[0].gold, 20000)

    def test_not_in_a_raid(self):
        self.enter("Molten Core", 409, "raid")
        self.toggle()
        self.assertIsNone(self.farm())
        self.leave()
        self.toggle()
        last = self.w.eval("ns.db.farm.last")
        self.enter("Molten Core", 409, "raid")
        self.w.advance(60)
        self.fight()
        self.coin(5000)
        self.assertEqual((self.farm().gold, self.farm().id, self.w.eval("ns.db.farm.last")), (0, None, last))
        self.assertIsNone(self.w.eval("ns.db.run.farm"))

    def test_started_by_mistake(self):
        self.enter()
        self.fight()
        self.toggle()
        self.w.advance(20)
        self.toggle()
        self.assertIsNone(self.w.eval("ns.db.run.farm"))
        for b in ZF: self.boss(b)
        self.leave()
        self.w.advance(30)
        self.assertEqual(self.farms(), [])
        self.assertIsNotNone(self.w.eval(self.d() + ".best"))

    def test_stopped_before_any_dungeon(self):
        self.toggle()
        self.w.advance(500)
        self.toggle()
        self.assertIsNone(self.w.eval("ns.db.farm"))
        self.assertIn("nothing to keep", self.w.eval("said[#said]"))

    def test_stopped_and_started_in_one_run(self):
        self.enter()
        self.fight()
        self.toggle()
        self.coin(1000)
        self.w.advance(300)
        self.toggle()
        self.w.advance(5)
        self.toggle()
        self.coin(20)
        self.assertEqual(self.farm().gold, 20)
        for b in ZF: self.boss(b)
        self.leave()
        self.w.advance(60)
        self.toggle()
        a, b = self.farms()
        self.assertEqual((a.gold, a.runs, b.gold, b.runs), (1000, 1, 20, 0))
        self.assertLessEqual(a.stop, b.t)


class Entries(Base):
    def hour(self): return self.w.eval("ns.Farm.Hour(209)")

    def test_counts_bossless_visits_before_farming(self):
        for _ in range(3):
            self.enter()
            self.w.advance(60)
            self.leave()
            self.w.advance(30)
            self.reset()
        self.toggle()
        self.enter()
        self.assertEqual(self.farm().n, 4)
        self.assertLessEqual(self.farm().free, 3600)
        self.w.advance(3600 - 4 * 60)
        self.fight()
        self.assertLess(self.w.eval("(ns.Farm.Hour(209))"), 4)

    def test_same_copy_again(self):
        self.enter()
        self.leave()
        self.w.advance(120)
        self.enter()                    # not reset: the same one
        self.assertEqual(self.w.eval("(ns.Farm.Hour(209))"), 1)
        self.boss(UKORZ)
        self.leave()
        self.w.advance(30)              # over, and the run is closed
        self.assertIsNone(self.w.eval("ns.db.run"))
        self.enter()                    # back for the loot: nobody else could have reset it
        self.assertEqual(self.w.eval("(ns.Farm.Hour(209))"), 1)
        self.leave()
        self.reset()
        self.enter()
        self.assertEqual(self.w.eval("(ns.Farm.Hour(209))"), 2)

    def test_a_new_copy_nobody_announced(self):
        """The recorder saw another copy (a dead boss stands again): it counts, whoever leads."""
        self.enter()
        self.leave()
        self.w.run("ns.Farm.Door(209, time(), true)")
        self.assertEqual(self.w.eval("(ns.Farm.Hour(209))"), 2)

    def test_other_dungeons_apart(self):
        self.enter()
        self.leave()
        self.enter("Maraudon", 349)
        self.assertEqual(self.w.eval("(ns.Farm.Hour(209))"), 1)
        self.assertEqual(self.w.eval("(ns.Farm.Hour(349))"), 1)

    def test_an_old_save_begins_from_its_deeds(self):
        for _ in range(2):
            self.enter()
            self.leave()
            self.reset()
        self.enter()
        self.reload(edit="ns.db.doors = nil ns.db.farm = nil")
        self.assertEqual(self.w.eval("(ns.Farm.Hour(209))"), 3)
        self.assertIsNone(self.farm())


class Records(Base):
    def records(self):
        return {k: self.ser(f"{self.d()}.{k}") if self.w.eval(f"{self.d()}.{k}") is not None else None for k in RECORDS}

    def normal_log(self):
        return self.ser(f"(function() local t = {{}} for _, e in ipairs({self.d()}.log) do if not e.farm then t[#t + 1] = e end end return t end)()")

    def test_normal_records_untouched_by_farming(self):
        self.run_zf(dur=30)
        self.run_zf(dur=40)
        before, log, notes = self.records(), self.normal_log(), self.ser("ns.Deeds.Rec().notes")
        best = self.ser("ns.db.mugs and ns.db.mugs.n and ns.db.mugs.n.best or {}")
        self.assertIsNotNone(before["best"])
        pack = self.w.eval("ns.DgShare.Pack and true or false")
        self.toggle()
        self.run_zf(dur=5)              # far faster than any, and the longest list of kills
        self.run_zf(dur=200)            # and far slower
        self.run_zf(ZF[:2], dur=1)
        for _ in range(12): self.run_zf(ZF[:1], dur=1)
        self.toggle()
        self.assertEqual(self.records(), before)
        self.assertEqual(self.normal_log(), log)
        self.assertEqual(self.ser("ns.Deeds.Rec().notes"), notes)
        self.assertEqual(self.ser("ns.db.mugs and ns.db.mugs.n and ns.db.mugs.n.best or {}"), best)
        self.assertEqual(self.w.eval(self.d() + ".runs"), 17)       # the totals have them
        self.assertEqual(self.w.eval(self.d() + ".bosses[\"Antu'sul\"]"), 17)
        F = self.d() + ".farm"
        self.assertEqual(self.w.eval(F + ".bfast[\"Antu'sul\"]"), 1)
        # and after it, a normal clear is held against the normal ones only
        self.run_zf(dur=29)
        self.assertLess(self.w.eval(self.d() + ".best"), int(before["best"]) if before["best"].isdigit() else 1e9)
        self.assertEqual(self.w.eval(self.d() + ".full.all.n"), 3)
        self.assertEqual(self.w.eval(self.d() + ".clk.n"), 3)
        self.assertEqual(self.w.eval(self.d() + ".bfast[\"Antu'sul\"]"), 29)

    def test_farm_records(self):
        self.toggle()
        self.run_zf(gold=30000, dur=90)
        self.run_zf(gold=50000, dur=110)         # half an hour or more, to be measured
        self.toggle()
        r = self.w.eval(f"ns.Farm.Records({self.d()}.farm.farms)")
        [e] = self.farms()
        self.assertEqual((r.rich, r.runs, e.n), (50000, 2, 2))
        self.assertAlmostEqual(r.hour, 80000 / (e.stop - e.t) * 3600, 3)
        self.assertAlmostEqual(self.w.eval("ns.Farm.BestIn(209).avg"), e.clk / 2)

    def test_history_past_ten(self):
        self.run_zf()
        self.toggle()
        for _ in range(13): self.run_zf(ZF[:1], dur=20)
        t = self.farm().t
        self.toggle()
        hist = self.w.eval(f"ns.Deeds.Hist({self.d()})")
        self.assertEqual(len(hist), 14)
        self.assertEqual([hist[i].farm for i in range(1, 15)], [None] + [t] * 13)
        self.assertTrue(all(hist[i].clk == (3 if hist[i].farm else 2) for i in range(1, 15)))
        n = self.w.eval(f"(function() local a, b = 0, 0 for _, e in ipairs({self.d()}.log) do if e.farm then a = a + 1 else b = b + 1 end end return a * 100 + b end)()")
        self.assertEqual(n, 1001)       # ten of the farm's, and the normal one still whole
        runs = self.w.eval("(function() local DG = ns.ChronDungeons local rec = DG.Gather() return DG.U.Runs(rec.dg[209]) end)()")
        self.assertEqual(len([1 for i in range(1, len(runs) + 1) if runs[i].farm == t]), 13)

    def test_older_versions_read_the_flagged_line(self):
        import re
        self.toggle()
        self.run_zf(ZF[:1])
        self.toggle()
        line = self.w.eval(self.d() + ".hist[1]")
        # Deeds.Hist's pattern as 3.10.6 to 3.11.0 have it
        self.assertRegex(line, r"^(\d+),(\d+),([^,]*),(\d+),(\d*),(\d*),?(\d*)$")
        old = self.w.eval("(function() return ns.Deeds.Hist({ hist = { '1794783347,2873,2,7,0,15439,90', '1794783347,2873,~,7,0,15439', '1794783347,2873,,7,0,' } }) end)()")
        self.assertEqual((old[1].clk, old[1].kills, old[2].estimated, old[3].clk, old[1].farm), (2, 90, True, None, None))

    def test_only_ever_farmed_then_a_reload(self):
        """Records from before are worked out from the log at login: a farm's runs stay out of that too."""
        self.toggle()
        self.run_zf(dur=5)
        self.toggle()
        self.reload(edit="WarpathGlobal.dgFull = nil")
        self.assertIsNone(self.w.eval(self.d() + ".best"))
        self.assertIsNone(self.w.eval(self.d() + ".fast and next(" + self.d() + ".fast)"))
        self.assertIsNone(self.w.eval(self.d() + ".full and next(" + self.d() + ".full)"))
        self.run_zf(dur=30)
        self.assertGreater(self.w.eval(self.d() + ".best"), 250)
        self.assertEqual(self.w.eval(self.d() + ".full.all.n"), 1)

    def test_live_compares_with_farms_only(self):
        self.run_zf(dur=10)
        self.toggle()
        self.enter()
        self.fight()
        live = self.w.eval("ns.Deeds.Live()")
        self.assertIsNone(live.best)
        self.assertIsNone(live.avgFull)
        self.assertEqual(len(list(live.bfast.items())), 0)
        self.w.run("best = {} ns.HudInstance.OnBossKill = function(n, d, b) best[#best + 1] = b end")
        self.boss("Antu'sul", 40)       # the first: nothing to beat
        self.leave()
        self.reset()
        self.enter()
        self.boss("Antu'sul", 35)
        self.leave()
        self.reset()
        self.enter()
        self.boss("Antu'sul", 38)
        self.assertEqual([self.w.eval(f"best[{i}]") for i in (1, 2, 3)], [False, True, False])

    def test_a_short_fight_is_a_farm_run(self):
        self.toggle()
        self.enter()
        self.fight()
        self.w.advance(200)
        self.coin(4000)
        self.leave()
        self.reset()
        self.enter()                    # and a look in, without a fight, is none
        self.leave()
        self.reset()
        self.toggle()
        self.assertEqual((self.farms()[0].runs, self.w.eval(self.d() + ".runs")), (1, 1))

    def test_view_and_split(self):
        self.enter("Blackrock Spire", 229)
        self.toggle()
        self.boss("The Beast")
        self.coin(900)
        V = "ns.Deeds.Split(ns.Deeds.View(ns.Deeds.Rec()))"
        self.assertEqual(self.w.eval(V + ".dg[229.2].farm.farms[1].gold"), 900)
        self.assertTrue(self.w.eval(V + ".dg[229.2].farm.farms[1].on"))
        self.assertFalse(self.w.eval(f"(function() local d = {V}.dg[229.1] return d and d.farm and true or false end)()"))
        self.assertIsNone(self.w.eval("ns.Deeds.Rec().dg[229]"))    # the record itself is not touched

    def test_nothing_of_it_is_sent(self):
        self.run_zf()
        a = self.w.eval("(function() local r = ns.DgShare.Pack(ns.Deeds.Rec()) return type(r) == 'table' and table.concat(r, '|') or tostring(r) end)()")
        self.toggle()
        self.run_zf(dur=3)
        self.toggle()
        b = self.w.eval("(function() local r = ns.DgShare.Pack(ns.Deeds.Rec()) return type(r) == 'table' and table.concat(r, '|') or tostring(r) end)()")
        self.assertNotIn("farm", b)
        best = self.w.eval(self.d() + ".best")
        self.assertIn(f":{best}:", a)
        self.assertIn(f":{best}:", b)


class NewRun(Base):
    """Joe, 2026-12-30: "the current instance counter in farm mode needs to reset
    when you re-enter not on first kill". The orders of events are his, from that
    afternoon's Zul'Farrak."""
    def live(self): return self.w.eval("ns.Deeds.Live()")
    def log(self):
        n = self.w.eval(f"{self.d()} and {self.d()}.log and #{self.d()}.log or 0")
        return [self.w.eval(f"{self.d()}.log[{i + 1}]") for i in range(n)]
    def hour(self): return self.w.eval("(ns.Farm.Hour(209))")
    def first(self, bosses=ZF):
        self.toggle()
        self.enter()
        self.w.advance(60)
        self.fight()
        for b in bosses: self.boss(b)
        self.ev("PARTY_KILL", "a", "b")
        self.coin(5000)
        self.leave()
        self.out = self.now()
    def fresh(self):
        l = self.live()
        self.assertEqual((l.elapsed, l.gold, l.kills, l.deaths, l.wipes, len(l.bosses)), (0, 0, 0, 0, 0, 0))

    def test_reset_then_in(self):                       # 15:54:25 out, :29 reset, :34 in
        for bosses in (ZF, ZF[:2]):
            with self.subTest(len(bosses)):
                self.boot()
                self.first(bosses)
                t0 = self.w.eval("ns.db.run.t")
                self.w.advance(4)
                self.reset()
                self.coin(300)                          # between the runs: the farm's, not a run's
                self.enter()
                self.fresh()
                self.w.advance(56)
                self.assertEqual(self.live().elapsed, 56)
                [e] = self.log()
                self.assertEqual((e.t, e.len, e.gold, e.kills, len(e.bosses)), (t0, self.out - t0, 5000, 1, len(bosses)))
                self.assertEqual((self.farm().gold, self.hour()), (5300, 2))

    def test_back_into_a_cleared_copy(self):            # 15:22:36 out, :41 in, 15:23:31 out, :36 reset
        self.first()
        t0 = self.w.eval("ns.db.run.t")
        self.w.advance(5)
        self.enter()                                    # the loot he left
        self.assertEqual((self.live().elapsed, self.live().gold), (self.now() - t0, 5000))
        self.coin(700)
        self.w.advance(40)
        self.leave()
        out = self.now()
        self.w.advance(5)
        self.reset()
        [e] = self.log()
        self.assertEqual((e.t, e.len, e.gold), (t0, out - t0, 5700))
        self.enter()
        self.fresh()
        self.assertEqual((self.hour(), self.farms()[0].runs), (2, 1))

    def test_same_copy_after_a_death_or_a_sale(self):
        self.first(ZF[:2])
        t0 = self.w.eval("ns.db.run.t")
        self.w.advance(300)
        self.enter()
        self.assertEqual((self.live().elapsed, self.live().gold, len(self.live().bosses)), (self.now() - t0, 5000, 2))
        self.boss(ZF[2])
        self.assertEqual((len(self.log()), len(self.live().bosses), self.hour()), (0, 3, 1))

    def test_a_reset_nobody_saw(self):                  # 14:27:14 out, 14:56:51 in, no message
        for bosses in (ZF, ZF[:2]):
            with self.subTest(len(bosses)):
                self.boot()
                self.first(bosses)
                t0 = self.w.eval("ns.db.run.t")
                self.w.advance(1700)
                self.enter()
                back = self.now()
                self.w.advance(20)
                self.ev("PARTY_KILL", "a", "b")
                self.coin(900)
                self.assertEqual(self.live().gold, 5900)    # nothing says yet that it's another copy
                self.ev("ENCOUNTER_START", 1, ZF[0], 1, 5)  # dead before, and here he stands
                l = self.live()
                self.assertEqual((l.t, l.elapsed, l.gold, l.kills, len(l.bosses)), (back, self.now() - back, 900, 1, 0))
                [e] = self.log()
                self.assertEqual((e.t, e.len, e.gold, e.kills), (t0, self.out - t0, 5000, 1))
                self.assertEqual(self.hour(), 1 if back - t0 >= 3600 else 2)

    def test_a_reset_whose_message_is_hidden(self):
        self.w.run("__H.HideValues()")
        self.first(ZF[:2])
        self.w.run("hidden = __H.HIDDEN")
        self.ev("CHAT_MSG_SYSTEM", self.w.eval("hidden"))   # anything else the game says
        self.assertIsNotNone(self.w.eval("ns.db.run"))
        self.w.run("ResetInstances()")
        self.ev("CHAT_MSG_SYSTEM", self.w.eval("hidden"))
        self.assertIsNone(self.w.eval("ns.db.run"))
        self.enter()
        self.fresh()
        self.assertEqual(self.hour(), 2)

    def test_stopped_before_the_reset(self):
        self.first()
        self.toggle()
        self.assertIsNone(self.w.eval("ns.db.run"))
        self.assertEqual((self.farms()[0].runs, len(self.log())), (1, 1))
        self.assertIn("1 run in", str(self.w.eval("said[#said]")))

    def test_a_leaders_farm_in_a_group_and_a_members(self):
        for lead in (True, False):
            with self.subTest(lead):
                self.boot()
                self.H.grouped, self.H.lead = True, lead
                self.first()
                self.assertEqual(self.w.eval("ns.db.run ~= nil"), lead)   # a member can't know: as before

    def test_reload_with_the_cleared_run_open(self):
        self.first()
        self.reload()
        self.enter()
        self.assertEqual(self.live().gold, 5000)

    def test_not_farming_is_as_it_was(self):
        self.enter()
        self.w.advance(60)
        self.assertEqual(self.live().elapsed, 0)
        self.fight()
        for b in ZF: self.boss(b)
        self.w.advance(30)
        self.leave()
        self.assertIsNone(self.w.eval("ns.db.run"))
        self.assertEqual((self.log()[0].len, self.log()[0].door), (300, 390))


class BestTime(Base):
    """Joe, 2026-12-30: "Can we also add a pb for a single reset?" """
    def best(self): return self.w.eval("ns.Farm.BestIn(209)")
    def runs(self, *runs):
        for n, dur in runs: self.run_zf(ZF[:n], dur=dur)
    def secs(self, n, dur): return 10 + n * dur + 3

    def test_a_run_cut_short_is_no_best(self):
        self.toggle()
        self.runs((6, 100), (2, 20), (6, 90), (6, 120))
        B = self.best()
        self.assertEqual((B.best.secs, B.slow.secs, B.n, B.need), (self.secs(6, 90), self.secs(6, 120), 3, 6))
        self.assertAlmostEqual(B.avg, sum(self.secs(6, d) for d in (100, 90, 120)) / 3)
        self.assertEqual(self.w.eval("ns.Farm.Rule(ns.Farm.BestIn(209))"), "Only runs with at least 6 bosses count, your usual here.")

    def test_of_two_as_common_the_higher(self):
        self.toggle()
        self.runs((5, 50), (6, 100), (6, 110), (5, 60))
        self.assertEqual((self.best().need, self.best().best.secs), (6, self.secs(6, 100)))
        self.runs((5, 70), (8, 60))                 # and more than usual counts too
        self.assertEqual((self.best().need, self.best().best.secs, self.best().n), (5, self.secs(5, 50), 6))

    def test_no_bosses_goes_by_the_mobs(self):
        self.toggle()
        def run(kills, secs):
            self.enter()
            self.fight()
            for _ in range(kills): self.ev("PARTY_KILL", "a", "b")
            self.w.advance(secs)
            self.leave()
            self.reset()
        for kills, secs in ((40, 600), (44, 640), (12, 90), (38, 580), (31, 500), (29, 400)): run(kills, secs)
        B = self.best()                             # the middle one has 31: 24 or more will do
        self.assertEqual((B.mobs, B.need, B.n, B.best.secs), (True, 24, 5, 400))
        self.assertIn("at least 24 mobs", self.w.eval("ns.Farm.Rule(ns.Farm.BestIn(209))"))

    def test_the_older_clock(self):
        """Saved before test30: 1022 s from first fight to last boss, 1225 s from door to door."""
        self.toggle()
        self.runs((6, 100), (6, 90))
        d = self.d()
        self.reload(edit=f"""local d = {d} d.farm.door = nil
            d.log[1].clk, d.log[1].len, d.log[1].door = 2, 60, 500
            d.hist[1] = d.hist[1]:gsub("^(%d+),%d+,3f", "%1,60,2f")
            table.insert(d.hist, 1, "1700000000,30,2f1700000000,6,0,500,20")""")    # let go of by the log: nobody knows its doors
        B = self.best()
        self.assertEqual((B.n, B.best.secs, B.slow.secs), (2, 500, self.secs(6, 90)))
        self.assertEqual(self.w.eval(self.d() + ".log[1].len"), 60)                 # the run itself stays as it was
        self.assertEqual(self.w.eval("ns.ChronDungeons.U.Runs(ns.ChronDungeons.Gather().dg[209])[2].len"), 500)

    def test_a_way_in_or_out_nobody_saw(self):
        self.toggle()
        self.runs((6, 100),)
        self.enter()
        for b in ZF[:3]: self.boss(b)
        self.H.dg = "Zul'Farrak"
        self.reload(away=3000)                      # logged out inside: that run ends at the last sign of it,
        for b in ZF: self.boss(b, 5)                # and the next begins who knows when
        self.leave()
        self.reset()
        if not self.farm(): self.toggle()
        self.assertEqual((self.best().n, self.best().best.secs), (1, self.secs(6, 100)))

    def test_split_by_a_boss_who_stands_again(self):
        self.toggle()
        self.runs((6, 100),)
        self.run_zf(ZF[:6], dur=80, reset=False)    # nobody said so, but it was reset
        self.run_zf(ZF[:6], dur=70)
        self.assertEqual((self.best().n, self.best().best.secs), (3, self.secs(6, 70)))

    def test_outside_farming_nothing_changes(self):
        self.runs((10, 20),)
        a = {k: self.ser(f"{self.d()}.{k}") for k in RECORDS}
        self.toggle()
        self.runs((10, 5), (10, 6))
        self.assertEqual({k: self.ser(f"{self.d()}.{k}") for k in RECORDS}, a)

    def test_the_best_outlives_the_history(self):
        self.toggle()
        self.runs((6, 50),)
        t = self.best().best.t
        self.w.run(f"local h = {self.d()}.hist for i = 1, 999 do h[#h + 1] = ('%d,900,3f1800000000,6,0,100,20'):format(1800000000 + i) end")
        self.runs((6, 100),)
        self.assertEqual((self.w.eval(f"#{self.d()}.hist"), self.best().best.t), (1000, t))

    def test_halves(self):
        self.toggle()
        def run(name, secs):
            self.enter("Blackrock Spire", 229)
            self.boss(name, secs)
            self.coin(secs * 10)
            self.leave()
            self.reset("Blackrock Spire")
        run("The Beast", 300)
        run("Highlord Omokk", 100)
        self.enter("Blackrock Spire", 229)
        self.assertEqual(self.w.eval("ns.Farm.BestIn(229, ns.db.run).best.secs"), 103)  # as the last one
        self.boss("The Beast", 20)
        B = self.w.eval("ns.Farm.BestIn(229, ns.db.run)")
        self.assertEqual((B.best.secs, B.n, B.rich), (303, 1, 3000))


class Zulfarrak(Base):
    def test_ruuzlu(self):
        n = self.w.eval("#ns.DungeonLore.BY[209].bosses")
        self.assertEqual(n, 10)
        def full(l): return self.w.eval("ns.DungeonLore.Full(209, \"Zul'Farrak\", { %s })" % ", ".join('"%s"' % b for b in l))
        self.assertEqual(full(ZF), "all")
        self.assertEqual(full([b for b in ZF if b != "Ruuzlu"]), "all")
        self.assertEqual(full([b for b in ZF if b not in ("Ruuzlu", "Gahz'rilla")]), "all")
        self.assertIsNone(full(ZF[:-1]))
        end = lambda b: self.w.eval("(ns.DungeonLore.IsEnd(209, \"Zul'Farrak\", \"%s\"))" % b)
        self.assertTrue(end(UKORZ))
        self.assertFalse(end("Ruuzlu"))
        self.run_zf()
        self.assertEqual(self.w.eval(self.d() + ".feats.sweep.n"), 1)
        self.assertEqual(self.w.eval(self.d() + ".feats.stairs.n"), 1)


class Overlays(Base):
    def text(self, f, k): return self.w.eval(f"{f}.{k} and {f}.{k}:IsShown() and {f}.{k}:GetText() or nil")

    def test_dungeon_overlay(self):
        self.enter()
        self.fight()
        self.w.run("ns.HudInstance.Refresh()")
        h = self.w.eval("WarpathDungeonHUD:GetHeight()")
        self.assertIsNone(self.text("WarpathDungeonHUD", "farm1"))
        self.toggle()
        self.w.advance(700)
        self.coin(50000)
        self.w.run("ns.HudInstance.Refresh()")
        self.assertEqual([r[0].rsplit(":", 1)[0] for r in self.rows(self.DG)], ["This run 11", "Farm 11", "Gold an hour", "Runs this hour 1 of 5", "B 0  W 0  D 0  M 0"])
        self.assertEqual(self.w.eval("WarpathDungeonHUD:GetHeight()"), h + self.w.eval("WarpathDungeonHUD.farmH"))
        self.toggle()
        self.assertEqual(self.w.eval("WarpathDungeonHUD:GetHeight()"), h)
        self.assertIsNone(self.text("WarpathDungeonHUD", "farm2"))
        self.assertIsNone(self.w.eval("WarpathDungeonHUD.farmH"))

    def test_war_table(self):
        self.w.run("ns.cfg.hudShown = true ns.S.hud:Show() ns.UpdateHUD()")
        h = self.w.eval("ns.S.hud:GetHeight()")
        self.assertIn("Loot", self.text("ns.S.hud", "lootText"))
        self.toggle()
        self.assertIsNone(self.text("ns.S.hud", "lootText"))
        self.assertIn("No dungeon", self.text("ns.S.hud", "farm3"))
        self.assertGreater(self.w.eval("ns.S.hud:GetHeight()"), h)
        self.w.advance(120)
        self.toggle()
        self.assertEqual(self.w.eval("ns.S.hud:GetHeight()"), h)
        self.assertIn("Loot", self.text("ns.S.hud", "lootText"))

    # --- the gold of this run and of the farm (3.11.1, test27)
    DG, WT = "WarpathDungeonHUD", "ns.S.hud"

    def boot(self):
        super().boot()
        self.letters(5.2)

    def letters(self, px):
        """Widths by the letter, without the colour codes."""
        import re
        self.H.measure = lambda path, size, t: px * len(re.sub(r"\|c[0-9a-f]{8}|\|r", "", str(t)))

    def plain(self, f, k):
        import re
        t = self.text(f, k)
        return t and re.sub(r"\|c[0-9a-f]{8}|\|r", "", t)

    def rows(self, f):
        """The farming rows from the top: (left, right), and their order on screen."""
        out = []
        for l, r in [(f"farm{i}", f"farm{i}R") for i in range(5)] + ([("row3RText", None)] if f == self.DG else [("rollText", None)]):
            if self.text(f, l) is not None:
                out.append((self.w.eval(f"select(3, {f}.{l}:GetPoint(1))"), self.plain(f, l), r and self.plain(f, r)))
        if f == self.DG and self.counters():
            out.append((self.w.eval(f"select(3, {f}.count[1]:GetPoint(1))"), "  ".join(self.counters()), None))
        elif f == self.DG and self.text(f, "bossText"):
            out.append((self.w.eval(f"select(3, {f}.bossBtn:GetPoint(1))"), self.plain(f, "bossText"), None))
        ys = [o[0] for o in out]
        self.assertEqual(len(set(ys)), len(ys), out)
        return [o[1:] for o in sorted(out, key=lambda o: -o[0])]
    def counters(self, f=None):
        """The counters that show, without their colours."""
        import re
        f = f or self.DG
        return [re.sub(r"\|c[0-9a-f]{8}|\|r", "", t) for t in self.w.eval(f"(function() local t = {{}} for _, c in ipairs({f} and {f}.count or {{}}) do if c:IsShown() then t[#t + 1] = c:GetText() end end return t end)()").values()]
    def gold(self, f): return self.plain(f, "farm0R"), self.plain(f, "farm1R")
    def shown(self, f, k): return bool(self.w.eval(f"{f}.{k} and {f}.{k}:IsShown() or false"))
    def table(self): self.w.run("ns.cfg.hudShown = true ns.S.hud:Show() ns.UpdateHUD()")
    def overlay(self): self.w.run("ns.HudInstance.Refresh()")
    def goods(self, copper):
        self.w.run(f"ns.db.run.goods = (ns.db.run.goods or 0) + {copper} ns.Farm.Loot({copper}, ns.db.run)")

    def tip(self, f, k):
        self.w.run("""tipped = {}
            local L, D = GameTooltip.AddLine, GameTooltip.AddDoubleLine
            GameTooltip.AddLine = function(s, t, ...) tipped[#tipped + 1] = tostring(t) return L and L(s, t, ...) end
            GameTooltip.AddDoubleLine = function(s, a, b, ...) tipped[#tipped + 1] = tostring(a) .. " = " .. tostring(b) return D and D(s, a, b, ...) end
            local h = %s.%s h:GetScript("OnEnter")(h)
            GameTooltip.AddLine, GameTooltip.AddDoubleLine = L, D""" % (f, k))
        import re
        return re.sub(r"\|c[0-9a-f]{8}|\|r", "", self.w.eval("table.concat(tipped, '\\n')"))

    def test_this_run_and_the_farm(self):
        self.toggle()
        self.run_zf(gold=140100)
        self.enter()
        self.fight()
        self.coin(29200)
        self.overlay()
        self.assertEqual(self.gold(self.DG), ("2g 92s", "16g 93s"))
        self.assertEqual(self.farm().gold, 169300)
        self.assertIsNone(self.text(self.DG, "row3"))
        self.assertIsNone(self.text(self.DG, "row3RText"))
        self.assertFalse(self.shown(self.DG, "row3Left") or self.shown(self.DG, "row3Right"))
        self.goods(800)                                  # an item: the next tick has it
        self.w.advance(2)
        self.assertEqual(self.gold(self.DG), ("3g 0s", "17g 1s"))
        self.assertIsNone(self.text(self.DG, "row1"))        # the bare clock: never the same time twice
        self.assertFalse(self.shown(self.DG, "row1Btn"))

    def test_the_run_has_its_time(self):
        """Joe: "I dont see a timer for this reset, only this run on gold"."""
        self.toggle()
        self.enter()
        self.assertEqual(self.rows(self.DG)[0], ("This run 0:00", "0c"))
        self.w.advance(40)
        self.assertEqual(self.rows(self.DG)[0], ("This run 0:40", "0c"))     # counting, nothing fought yet
        self.fight()
        self.w.advance(49)
        self.assertEqual(self.rows(self.DG)[0], ("This run 1:29", "0c"))
        self.assertEqual(self.w.eval("ns.Deeds.Live().elapsed"), 89)
        self.boss(ZF[0])
        self.boss(ZF[1])
        self.assertEqual(self.rows(self.DG)[-1], ("B 2  W 0  D 0  M 0", None))
        self.assertEqual(len(self.rows(self.DG)), 5)
        self.w.advance(20)                                                   # the walk out counts
        self.leave()
        self.w.advance(30)
        self.table()
        self.assertEqual(self.rows(self.WT)[0], ("Last run 2:49", "0c"))     # not reset yet
        self.reset()
        self.table()
        length = self.w.eval(self.d() + ".log[1].len")                       # as the Farming tab has it
        self.assertEqual(length, 169)
        self.assertEqual(self.rows(self.WT)[0], ("Last run 2:49", "0c"))
        self.assertEqual([x[0].split(" ")[0] for x in self.rows(self.WT)], ["Last", "Farm", "Gold", "Runs", "Best"])

    def test_a_pull_beside_the_time(self):
        self.toggle()
        self.enter()
        self.fight()
        self.ev("ENCOUNTER_START", 1, "Antu'sul", 1, 5)
        self.w.advance(12)
        self.overlay()
        self.assertEqual(self.rows(self.DG)[0][0], "This run 0:12  Antu'sul · 0:12")
        self.letters(5.8)
        self.w.run("local h = WarpathDungeonHUD h.curW = 176 h:SetWidth(176) ns.db.run.gold = 1284500 ns.HudInstance.Refresh()")
        self.assertEqual(self.rows(self.DG)[0], ("This run 0:12", "128g 45s"))

    def test_same_figures_as_the_rate_and_the_tab(self):
        self.toggle()
        self.run_zf(gold=140100)
        self.enter()
        self.fight()
        self.coin(29200)
        f = self.farm()
        self.assertAlmostEqual(f.hour, f.gold / f.secs * 3600)
        self.assertEqual(self.w.eval("ns.ChronDungeons.Gather().dg[209].farm.farms[1].gold"), f.gold)
        self.assertEqual(self.w.eval("ns.Farm.LastRun().gold"), self.w.eval("ns.Deeds.Live().gold"))

    def test_tips(self):
        self.toggle()
        self.run_zf(gold=140100)
        self.enter()
        self.fight()
        self.coin(29200)
        self.goods(800)
        self.overlay()
        self.assertIn("Since you came in", self.tip(self.DG, "farm0Btn"))
        self.assertNotIn("irst fight", self.tip(self.DG, "farm0Btn"))
        self.assertIn("Best farm run = 5:13", self.tip(self.DG, "farm0Btn"))
        t = self.tip(self.DG, "farm0BtnR")
        for s in ("Loot value, this run", "Coin looted = 2g 92s", "Items (vendor) = 8s", "Total (vendor) = 3g 0s", "The farm so far = 17g 1s"): self.assertIn(s, t)
        self.assertIn("Gold looted = 17g 1s", self.tip(self.DG, "farmBtn"))
        self.leave()
        self.table()
        self.assertIn("Loot value, last run", self.tip(self.WT, "farm0BtnR"))
        self.reset()
        self.run_zf(dur=40)
        self.table()
        t = self.tip(self.WT, "farm0Btn")
        for x in ("From coming in to leaving = 6:53", "Best farm run = 5:13", "Average farm run = 6:03"): self.assertIn(x, t)

    def test_bests(self):
        self.toggle()
        self.run_zf(ZF[:6], gold=29200, dur=100)
        self.enter()
        self.overlay()
        rows = self.rows(self.DG)
        self.assertEqual(rows[4], ("Best time 10:13", "Best gold 2g 92s"))
        self.assertEqual(len(rows), 6)
        self.leave()
        self.reset()
        self.table()
        self.assertEqual(self.rows(self.WT)[0], ("Last run 10:13", "2g 92s"))        # the first has nothing to beat
        self.assertEqual(self.rows(self.WT)[-1], ("Best time 10:13", "Best gold 2g 92s"))
        self.run_zf(ZF[:6], gold=100, dur=90, reset=False)
        for _ in range(2):                                                          # out, then filed
            self.table()
            self.assertEqual(self.rows(self.WT)[0], ("Last run 9:13  new best", "1s"))
            self.reset()
        self.assertEqual(self.rows(self.WT)[-1][0], "Best time 9:13")
        t = self.tip(self.WT, "farm4Btn")
        for x in ("Best time = 9:13", "Average of 2 runs = 9:43", "Slowest = 10:13", "at least 6 bosses", "Most gold in a run = 2g 92s"): self.assertIn(x, t)
        self.run_zf(ZF[:2], dur=10)                                                 # cut short: quick, and no best
        self.table()
        self.assertEqual(self.rows(self.WT)[0][0], "Last run 0:33")
        self.assertEqual(self.rows(self.WT)[-1][0], "Best time 9:13")
        self.w.run("ns.Chronicle.Open(false, 'dungeons') ns.ChronDungeons.Open(209) ns.ChronDungeons.Topic('farm') ns.Chron.Render()")

    def test_no_best_no_row(self):
        self.toggle()
        self.enter()
        self.fight()
        self.overlay()
        self.assertEqual(len(self.rows(self.DG)), 5)
        self.assertFalse(self.shown(self.DG, "farm4") or self.shown(self.DG, "farm4Btn"))

    def test_bests_fit(self):
        self.toggle()
        self.run_zf(ZF[:6], gold=1284500, dur=100)
        self.w.run(f"local d = {self.d()} d.hist[1] = d.hist[1]:gsub(',%d+,3f', ',6120,3f')")
        self.enter()
        for wide in (5.2, 5.2 * 1.12):
            self.letters(wide)
            for w in (176, 200, 216, 340):
                self.w.run(f"local h = WarpathDungeonHUD h.curW = {w} h:SetWidth({w}) ns.HudInstance.Refresh()")
                a, b = self.rows(self.DG)[4]
                self.assertEqual(a, "Best time 1h 42m")
                self.assertLessEqual((len(a) + len(b)) * wide, w - 32, (w, a, b))
                self.assertIn(b, {176: ("",), 200: ("Best gold 128g", ""), 216: ("Best gold 128g 45s", "Best gold 128g"), 340: ("Best gold 128g 45s",)}[w])

    def test_between_runs(self):
        self.table()
        self.toggle()
        self.assertEqual(self.gold(self.WT), (None, "0c"))      # before the first
        self.assertEqual([x[0].split(" ")[0] for x in self.rows(self.WT)], ["Farm", "Gold", "No"])
        self.assertFalse(self.shown(self.WT, "farm0Btn") or self.shown(self.WT, "farm0BtnR"))
        self.assertIn("Gold looted", self.tip(self.WT, "farmBtn"))
        self.coin(150)                                             # a wolf on the road
        self.assertEqual(self.gold(self.WT), (None, "1s 50c"))
        self.run_zf(gold=140100, reset=False)                      # out, and not reset yet
        self.table()
        self.assertEqual(self.gold(self.WT), ("14g 1s", "14g 2s"))
        self.reset()                                               # and now it's filed
        self.table()
        self.assertEqual(self.gold(self.WT), ("14g 1s", "14g 2s"))
        self.coin(10000)
        self.assertEqual(self.gold(self.WT), ("14g 1s", "15g 2s"))
        for k in ("lootText", "lootRow", "rollText", "rollRow"): self.assertFalse(self.shown(self.WT, k), k)
        self.reload()
        self.letters(5.2)
        self.table()
        self.assertEqual(self.gold(self.WT), ("14g 1s", "15g 2s"))

    def test_another_farm_has_no_last_run(self):
        self.toggle()
        self.run_zf()
        self.toggle()
        self.w.advance(100)
        self.toggle()
        self.table()
        self.assertEqual(self.gold(self.WT), (None, "0c"))

    def test_rolls_in_a_group(self):
        self.toggle()
        self.enter()
        self.fight()
        self.coin(100)
        self.overlay()
        h, step = self.w.eval("WarpathDungeonHUD:GetHeight()"), self.w.eval("WarpathDungeonHUD.farmH") / 2
        self.H.grouped = True
        self.overlay()
        self.assertEqual(self.text(self.DG, "row3RText"), "Rolls 0")
        self.assertTrue(self.shown(self.DG, "row3Right"))
        self.assertEqual(self.gold(self.DG)[1], "1s")
        self.assertEqual(self.w.eval("WarpathDungeonHUD:GetHeight()"), h + step)
        self.assertEqual([x[0].split(" ")[0] for x in self.rows(self.DG)], ["This", "Rolls", "Farm", "Gold", "Runs", "B"])
        self.assertEqual(self.w.eval("WarpathDungeonHUD.farmH"), 3 * step)      # the grip takes it off the box's own height
        self.leave()
        self.table()
        self.assertEqual([x[0].split(" ")[0] for x in self.rows(self.WT)], ["Last", "Rolls", "Farm", "Gold", "Runs"])
        self.assertEqual(self.w.eval("ns.S.hud.farmH"), 4 * 17)
        self.H.grouped = False
        self.w.run("ns.UpdateHUD()")
        self.assertIsNone(self.text(self.WT, "rollText"))

    def test_rolls_stay_in_the_menu(self):
        self.toggle()
        self.enter()
        self.overlay()
        self.assertFalse(self.w.eval("ns.HudRolls.IsShown() or false"))
        self.w.run("ns.HudInstance.RollMenuSub('party')[1].func()")
        self.assertTrue(self.w.eval("ns.HudRolls.IsShown()"))

    def look(self, f):
        """Every line of an overlay: shown, text, place, width."""
        keys = {self.DG: ("row1", "row2", "row3", "row3RText", "row3Left", "row3Right"), self.WT: ("lootText", "rollText", "lootRow", "rollRow")}[f]
        out = [self.w.eval(f"{f}:GetHeight()")]
        for k in keys:
            out.append((k, self.shown(f, k), self.w.eval(f"{f}.{k}.GetText and {f}.{k}:GetText()"), self.w.eval(f"{f}.{k}.GetJustifyH and {f}.{k}:GetJustifyH()"),
                        self.w.eval(f"(function() local a, _, _, x, y = {f}.{k}:GetPoint(1) return table.concat({{ tostring(a), tostring(x), tostring(y), {f}.{k}:GetNumPoints(), tostring({f}.{k}:GetWidth()), tostring({f}.{k}:GetHeight()) }}, ' ') end)()")))
        return out

    def test_as_before_when_not_farming(self):
        for grouped in (False, True):
            with self.subTest(grouped=grouped):
                self.boot()
                self.H.grouped = grouped
                self.table()
                table = self.look(self.WT)
                self.enter()
                self.fight()
                self.overlay()
                dungeon = self.look(self.DG)
                self.assertEqual((dungeon[3][2], dungeon[4][2]), ("Loot |cffeda55f0c|r", "Rolls 0"))
                self.toggle()
                self.w.advance(5)
                self.toggle()
                self.overlay()
                self.assertEqual(self.look(self.DG)[0:1] + self.look(self.DG)[2:], dungeon[0:1] + dungeon[2:])
                self.assertFalse(any(self.shown(self.DG, k) for k in ("farm0", "farm0R", "farm0Btn", "farm0BtnR", "farm1", "farm2", "farm3", "farmBtn")))
                self.leave()
                self.toggle()
                self.toggle()
                self.w.run("ns.UpdateHUD()")
                self.assertEqual(self.look(self.WT), table)
                self.assertFalse(any(self.shown(self.WT, k) for k in ("farm0", "farm0R", "farm0Btn", "farm0BtnR", "farm1", "farm2", "farm3", "farmBtn")))

    def test_loot_value_hidden(self):
        """He left that section out: farming doesn't bring it back."""
        self.w.run("ns.cfg.dgShow = { loot = false }")
        self.toggle()
        self.enter()
        self.overlay()
        self.assertEqual(self.gold(self.DG), ("", ""))         # those halves only
        self.assertEqual([x[0].split(" ")[0] for x in self.rows(self.DG)], ["This", "Farm", "Gold", "Runs", "B"])
        self.assertFalse(self.shown(self.DG, "farm0BtnR"))
        self.w.run("ns.cfg.dgShow = { stats = false } ns.HudInstance.Refresh()")
        self.assertEqual(self.gold(self.DG), ("0c", "0c"))
        self.assertEqual(self.rows(self.DG)[-1], ("B 0", None))      # the count always stays

    def test_collapsed(self):
        self.toggle()
        self.enter()
        self.overlay()
        self.table()
        self.w.run("ns.Boxes.Collapsed = function() return true end ns.HudInstance.Refresh() ns.S.hud:Show() ns.UpdateHUD()")
        for f in (self.DG, self.WT):
            self.assertFalse(any(self.shown(f, k) for k in ("farm0", "farm0R", "farm0Btn", "farm0BtnR", "farm1", "farm2", "farm3", "farmBtn")), f)

    def test_large_sums_lose_their_silver(self):
        """The farm's first, then the run's; nothing runs into the other, with 12% wider letters too."""
        self.toggle()
        self.enter()
        self.fight()
        self.overlay()
        seen = set()
        for wide in (5.2, 5.2 * 1.12):
            self.letters(wide)
            for w in (176, 200, 216, 340):
                for run, farm in ((29200, 150400), (1284500, 1284500), (1284500, 12849900)):
                    self.w.run(f"""local h, r = WarpathDungeonHUD, ns.db.run h.curW = {w} h:SetWidth({w}) r.gold, ns.db.farm.gold, r.kills = {run}, {farm}, 248
                        r.t = time() - 6120 ns.HudInstance.Refresh()""")
                    rows = self.rows(self.DG)
                    for a, b in rows[:-1]: self.assertLessEqual((len(a) + len(b)) * wide, w - 32, (w, a, b))
                    self.assertEqual((rows[0][0], rows[-1][0]), ("This run 1h 42m", "B 0  W 0  D 0  M 248"))
                    self.assertIn("%dg" % (run // 10000), rows[0][1])
                    self.assertIn("%dg" % (farm // 10000), rows[1][1])
                    if w == 340: self.assertEqual((rows[0][1][-1], rows[1][1][-1]), ("s", "s"))

    # --- the counters (Joe, 2026-12-30: "I want the text/colors of it to be more readable somehow")
    def count(self, bosses=0, wipes=0, deaths=0, mobs=0, w=185):
        self.w.run(f"""local h, r = WarpathDungeonHUD, ns.db.run h.curW = {w} h:SetWidth({w}) r.wipes, r.deaths, r.kills = {wipes}, {deaths}, {mobs}
            local L = ns.Deeds.Live().bossList for i = #r.bosses, 1, -1 do r.bosses[i] = nil end
            for i = 1, {bosses} do r.bosses[i] = {{ name = L[i] or "Rare " .. i, t = time() }} end ns.HudInstance.Refresh()""")
        return self.w.eval("(function() local t = {} for i, c in ipairs(WarpathDungeonHUD.count) do t[i] = { (select(2, c:GetPoint(1))), c:GetStringWidth(), c:GetText() } end return t end)()")

    def test_counters_are_spread_evenly(self):
        """At every width, farming or not, with the largest numbers and letters 12% wider."""
        self.enter()
        self.fight()
        self.overlay()
        for farming in (False, True):
            if farming: self.toggle()
            for wide in (5.2, 5.2 * 1.12):
                self.letters(wide)
                for w in (176, 185, 216, 340):
                    for n in ((4, 0, 0, 48), (248, 12, 25, 248)):
                        with self.subTest(farming=farming, wide=wide, w=w, n=n):
                            c = self.count(*n, w=w)
                            self.assertEqual(self.counters(), ["B %d" % n[0], "W %d" % n[1], "D %d" % n[2], "M %d" % n[3]])
                            at = [(c[i][1], c[i][1] + c[i][2]) for i in range(1, 5)]
                            gaps = [b[0] - a[1] for a, b in zip(at, at[1:])]
                            self.assertAlmostEqual(min(gaps), max(gaps), 4)
                            self.assertGreaterEqual(min(gaps), 1.5 * wide)          # wider than between a letter and its number
                            self.assertAlmostEqual(at[0][0], 12)
                            self.assertAlmostEqual(at[-1][1], w - 14)
                            self.assertIsNone(self.text(self.DG, "bossText"))       # the count shows once
                            self.assertIsNone(self.text(self.DG, "row2"))

    def test_counters_colours(self):
        self.enter()
        self.fight()
        self.overlay()
        def inks(*n):
            c = self.count(*n)
            import re
            return [re.findall(r"\|c(?:ff)?([0-9a-f]{6})", c[i][3]) for i in range(1, 5)]
        L = "d1c7b2"
        self.assertEqual(inks(4, 0, 0, 48), [[L, "ffd100"], [L, "ffffff"], [L, "ffffff"], [L, "ffffff"]])
        self.assertEqual(inks(10, 1, 2, 48), [[L, "40ff40"], [L, "ff4030"], [L, "ff4030"], [L, "ffffff"]])

    # --- B goes up by one a boss (Joe, 2026-12-30: "an overall boss counter incrementer"; overall: "farm")
    def bosses(self, n):
        """B says n, and so do the runs of this farm on the journal's Farming tab."""
        self.overlay()
        self.assertEqual(self.counters()[0], "B %d" % n)
        self.assertEqual(self.w.eval("""(function() local n = 0 for _, e in ipairs(ns.ChronDungeons.Gather().dg[209].farm.runs) do
            if e.farm == ns.db.farm.t then n = n + e.n end end return n end)()"""), n)

    def test_bosses_of_a_run(self):
        """Not farming: this run's, one the list doesn't have included, green once the listed are down."""
        self.enter()
        self.fight()
        self.overlay()
        self.count(9)
        self.w.run("""local b = ns.db.run.bosses b[#b + 1] = { name = "Somebody Rare", t = time() } ns.HudInstance.Refresh()""")
        self.assertEqual(self.counters()[0], "B 10")
        self.assertIn("ffd100", self.w.eval("WarpathDungeonHUD.count[1]:GetText()"))
        self.assertIn("Bosses = 9 of 10 + 1 more", self.tip(self.DG, "row2Btn"))
        self.w.run("""local b = ns.db.run.bosses b[#b + 1] = { name = ns.Deeds.Live().bossList[10], t = time() } ns.HudInstance.Refresh()""")
        self.assertEqual(self.counters()[0], "B 11")
        self.assertIn("40ff40", self.w.eval("WarpathDungeonHUD.count[1]:GetText()"))
        self.leave()
        self.reset()
        self.enter()
        self.overlay()
        self.assertEqual(self.counters()[0], "B 0")

    def test_bosses_of_the_farm(self):
        """Across resets, and only a new farm starts at 0. W, D and M are the run's."""
        self.run_zf(ZF[:5])                 # before the farm: not its
        self.toggle()
        self.run_zf()
        self.run_zf(ZF[:4])
        self.enter()
        self.bosses(14)
        self.boss(ZF[0])
        self.bosses(15)
        self.count(10, 1, 2, 48)            # all down in this run, and still gold: a farm is never all down
        self.bosses(24)
        self.assertEqual(self.counters()[1:], ["W 1", "D 2", "M 48"])
        self.assertIn("ffd100", self.w.eval("WarpathDungeonHUD.count[1]:GetText()"))
        tip = self.tip(self.DG, "bossBtn").split("\n")
        self.assertEqual(tip[:3], ["Zul'Farrak bosses", "Bosses this farm = 24", "Bosses this run = 10 of 10"])
        self.assertIn("Wipes, deaths and mobs: this run", tip)
        self.assertEqual(self.tip(self.DG, "row2Btn").split("\n"), ["Bosses this farm = 24", "Bosses this run = 10 of 10",
            "Wipes this run = 1", "Deaths this run = 2", "Mobs this run = 48"])
        self.leave()
        self.reset()
        self.toggle()
        self.toggle()
        self.enter()
        self.bosses(0)

    def test_bosses_of_the_farm_after_a_reload(self):
        self.toggle()
        self.run_zf(ZF[:6])
        self.enter()
        for b in ZF[:3]: self.boss(b)
        self.bosses(9)
        self.reload()
        self.enter()
        self.bosses(9)
        self.boss(ZF[3])
        self.bosses(10)
        self.reload(away=300)               # logged out inside, and back
        self.enter()
        self.bosses(10)

    def test_bosses_of_a_run_carried_on(self):
        """Out to sell and back into the same copy; then into one reset unseen, told by its first boss standing again."""
        self.toggle()
        self.run_zf(ZF[:6])
        self.run_zf(ZF[:3], reset=False)
        self.enter()
        self.bosses(9)
        self.boss(ZF[3])
        self.bosses(10)
        self.leave()
        self.w.advance(60)
        self.enter()
        runs = self.w.eval("#" + self.d() + ".hist")
        self.boss(ZF[4])                    # the new copy's, though nothing says so yet
        self.bosses(11)
        self.boss(ZF[0])                    # dead before: here it splits
        self.assertEqual(self.w.eval("#" + self.d() + ".hist"), runs + 1)
        self.bosses(12)
        self.leave()
        self.reset()
        self.enter()
        self.bosses(12)

    def test_counters_say_their_words(self):
        self.enter()
        self.fight()
        self.overlay()
        self.count(4, 1, 2, 48)
        tip = self.tip(self.DG, "row2Btn")
        for line in ("Bosses = 4 of 10", "Wipes = 1", "Deaths = 2", "Mobs = 48"): self.assertIn(line, tip)
        self.assertIn("Zul'Farrak bosses = 4 of 10", self.tip(self.DG, "bossBtn"))
        # hidden: the bosses alone, by the clock
        self.w.run("ns.cfg.dgShow = { stats = false } ns.HudInstance.Refresh()")
        self.assertEqual((self.counters(), self.plain(self.DG, "bossText"), self.shown(self.DG, "row2Btn")), ([], "B 4", False))
        self.w.run("ns.cfg.dgShow = nil ns.HudInstance.Refresh()")
        self.assertEqual((len(self.counters()), self.text(self.DG, "bossText")), (4, None))
        self.w.run("ns.Boxes.Collapsed = function() return true end ns.HudInstance.Refresh()")
        self.assertEqual((self.counters(), self.plain(self.DG, "compactBossText")), ([], "B 4"))

    def test_menu_items(self):
        self.assertEqual(self.w.eval("ns.Farm.MenuItem().text"), "Start farming")
        self.w.run("ns.Farm.MenuItem().func()")
        self.assertEqual(self.w.eval("ns.Farm.MenuItem().text"), "Stop farming")

    def test_page_tab_only_where_farmed(self):
        self.run_zf()
        self.w.run("ns.Chronicle.Open(false, 'dungeons') ns.ChronDungeons.Open(209) ns.ChronDungeons.Topic('farm') ns.Chron.Render()")
        self.assertIsNone(self.w.eval("ns.ChronDungeons.Gather().dg[209].farm"))
        self.toggle()
        self.run_zf()
        self.w.run("ns.Chron.Render()")
        self.assertEqual(self.w.eval("#ns.ChronDungeons.Gather().dg[209].farm.farms"), 1)
        self.w.run("ns.ChronDungeons.state.who = 'guild' ns.Chron.Render()")
        self.assertIsNone(self.w.eval("(ns.ChronDungeons.Gather().dg[209] or {}).farm"))
        self.w.run("ns.ChronDungeons.state.who = 'all' ns.Chron.Render() ns.ChronDungeons.Topic('runs') ns.Chron.Render()")


class RunTimes(Base):
    """Joe, 2026-12-30: "do we track each reset time? would be cool to see stats on that stuff"; then
    "Let's build it. Use the txt color coding on the right page that we use on the dungeons overall page"."""
    INK, TIME, GOOD, FADED, GOLD = "46,28,10", "52,66,104", "34,80,26", "77,56,31", "122,74,4"

    def boot(self):
        import book_render as B
        self.B = B
        self.w, self.typ = B.boot(None, None, "Tester", None, "standin", faction="Horde")
        self.w.lua.execute(STUBS, self.w.H)
        self.H = self.w.H
        self.H.now = int(self.H.now) + 0.5

    def page(self, topic="farm", metric=None):
        self.w.run(f"ns.Chronicle.Open(false, 'dungeons') ns.ChronDungeons.Open(209) ns.ChronDungeons.Topic('{topic}') ns.Chron.Render()")

    def words(self, left):
        """What stands on a page: (text, colour), top to bottom."""
        out = []
        for r in self.B.measure_book(self.w, self.typ).records:
            if r["kind"] == "text" and r.get("text") and (r["box"][0] < 545) == left:
                c = self.w.eval("function(f) local r, g, b = f:GetTextColor() return ('%d,%d,%d'):format(r * 255 + .5, g * 255 + .5, b * 255 + .5) end")(r["obj"])
                out.append((round(r["box"][1]), round(r["box"][0]), r["text"].strip(), c))
        return [(t, c) for _, _, t, c in sorted(out)]
    def text(self, left): return [t for t, _ in self.words(left)]
    def heads(self, left): return "".join(self.text(left)).replace(" ", "").upper()       # small capitals come in pieces

    def row(self): return self.w.eval("ns.ChronDungeons.Gather().dg[209].farm.farms[1]")
    def best_hour(self): return self.w.eval("ns.Farm.Records(ns.ChronDungeons.Gather().dg[209].farm.farms).hour")
    def outside(self): return self.w.eval("(function() local o = ns.ChronDungeons.Gather().dg[209] local _, sum = ns.Farm.Gaps(o.farm.runs, o.farm.farms) return sum[o.farm.farms[1].t] end)()")

    def test_best_an_hour_takes_the_farm_going_on(self):
        self.toggle()
        self.enter(); self.fight(); self.coin(500000)
        for _ in range(4): self.w.advance(600); self.fight()        # long enough, but its first run isn't over
        self.assertIsNone(self.best_hour())
        self.leave(); self.reset()
        f = self.farm()
        self.assertAlmostEqual(self.best_hour(), f.hour, 3)
        self.assertIsNone(self.w.eval(f"ns.Farm.Records({self.d()}.farm.farms).hour"))      # saved only when it ends

    def test_a_few_lucky_minutes_are_no_best(self):
        for on in (True, False):
            with self.subTest(on=on):
                self.toggle()
                self.run_zf(ZF[:6], gold=900000, dur=60)
                if not on: self.toggle()
                self.assertIsNone(self.best_hour())
                if on: self.toggle()
        self.toggle()
        for _ in range(5): self.run_zf(ZF[:6], gold=10000, dur=60)      # 36 minutes
        self.toggle()
        self.assertLess(self.best_hour(), 100000)

    def test_a_farm_with_no_run_done_is_no_best(self):
        self.run_zf()
        self.toggle()
        self.enter(); self.leave()
        self.coin(900000)
        for _ in range(3): self.w.advance(900); self.fight()
        self.toggle()
        self.assertIsNone(self.best_hour())

    def test_outside_is_between_runs_only(self):
        self.toggle()
        self.w.advance(900)                                 # on the way there
        self.run_zf(ZF[:6])
        self.assertIsNone(self.outside())
        self.w.advance(140)
        self.enter()
        self.assertEqual(self.outside(), 200)               # in at the door of the second
        self.w.advance(5); self.fight(); self.boss(ZF[0])
        self.assertEqual(self.outside(), 200)
        self.leave(); self.reset()
        self.w.advance(700)                                 # after the last
        self.assertEqual(self.outside(), 200)
        self.toggle()
        self.assertEqual(self.outside(), 200)
        self.assertGreater(self.row().stop - self.row().t, 1800)        # the farm's own time has it all
        self.toggle(); self.run_zf(ZF[:6])                  # another farm: the time between farms is nobody's
        self.assertIsNone(self.outside())

    def test_the_chart_is_of_the_farms_runs(self):
        for dur in (100, 90, 110): self.run_zf(dur=dur)
        self.page("runs")
        was = self.words(True)
        self.assertIn("TIMEBYRUN", self.heads(True))
        self.toggle()
        for n, dur in ((6, 60), (6, 50), (2, 10), (6, 400), (6, 55), (6, 58), (6, 61)): self.run_zf(ZF[:n], dur=dur)
        self.page("runs")
        self.assertIn("TIMEBYRUN", self.heads(True))
        self.page()
        t = self.words(True)
        words = [x for x, _ in t]
        self.assertIn("ARMRUNTIMES", self.heads(True))
        self.assertIn("pale: cut short", words)
        self.assertNotIn("TIMEBYRUN", self.heads(True))
        self.assertIn("5:13", words)                        # the best, over its bar
        self.assertEqual([c for x, c in t if x == "11:37"], [self.TIME])      # (373 + 313 + 2413 + 343 + 361 + 379) / 6
        self.assertEqual([c for x, c in t if x == "1:00"][:1], [self.TIME])
        # its choices are its own: the other tabs' chart stays as it was left
        self.w.run("ns.ChronDungeons.state.metric = 'mobs' local V = ns.ChronDungeons.state.farm V.metric, V.span = 'outside', 5 ns.Chron.Render()")
        self.assertIn("TIMEOUTSIDE", self.heads(True))
        self.page("runs")
        self.assertEqual(self.w.eval("ns.ChronDungeons.state.span"), None)
        self.w.run("ns.ChronDungeons.state.metric = nil ns.Chron.Render()")
        chart = lambda ws: [x for x in ws if x[0] in ("17m", "15m", "18m", "1:40", "trend +2m")]
        self.assertEqual(chart(self.words(True)), chart(was))

    def test_none_and_one(self):
        self.toggle()
        self.enter()
        self.page()
        self.toggle()                                       # stopped at once: nothing
        self.w.advance(120)
        self.toggle(); self.w.advance(120); self.coin(500); self.toggle()
        self.page()
        self.assertFalse([x for x in self.text(True) if "aren't charted" in x])
        self.toggle(); self.leave(); self.reset()
        self.run_zf(ZF[:6], gold=0)
        self.page()
        self.assertIn("FARMRUNTIMES", self.heads(True))
        self.assertIn("The chart starts with your second farm run.", self.text(True))
        self.assertIn("none", self.text(False))
        for _ in range(2):
            self.run_zf(ZF[:6], gold=0)                     # nothing looted at all
            for m in ("time", "gold", "outside", "mobs"):
                self.w.run(f"ns.ChronDungeons.state.farm = {{ metric = '{m}' }} ns.Chron.Render()")
                self.assertIn("TIMEARUN", self.heads(True))

    def test_a_long_history(self):
        self.toggle()
        self.run_zf(ZF[:6])
        f = int(self.row().t)
        self.w.run(f"local h = {self.d()}.hist for i = 1, 400 do table.insert(h, 1, ('%d,%d,3f{f},%d,0,%d,20'):format(1700000000 - i * 1000, 500 + i % 90, i % 7 == 0 and 2 or 6, 100000 + i)) end")
        for m in ("time", "gold", "outside", "mobs"):
            self.w.run(f"ns.ChronDungeons.state.farm = {{ metric = '{m}' }}")
            self.page()
            self.assertNotIn("pale: cut short", self.text(True))        # a line has no pale bars

    def test_colours_as_on_the_contents_page(self):
        self.toggle()
        for _ in range(4): self.run_zf(ZF[:6], gold=200000, dur=90)
        self.w.advance(700)
        self.toggle()
        self.toggle()
        for _ in range(3): self.run_zf(ZF[:6], gold=130000, dur=90)
        self.page()
        t = self.words(False)
        by = {}
        for x, c in t: by.setdefault(x, set()).add(c)
        self.assertEqual(by["9:13"], {self.TIME})           # best and average time
        self.assertEqual(by["9m"], {self.TIME})
        self.assertEqual(by["2:00"], {self.TIME})           # outside, twice a minute
        self.assertEqual(by["6"], {self.GOOD})              # bosses
        self.assertEqual(by["13"], {self.GOLD})
        self.assertTrue(any(x.endswith("g") and c == {self.GOLD} for x, c in by.items()))       # gold an hour, large
        self.assertEqual(by["4"], {self.INK})               # a count of runs


if __name__ == "__main__":
    unittest.main(verbosity=1)
