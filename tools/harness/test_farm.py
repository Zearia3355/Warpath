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
        self.run_zf(gold=30000, dur=60)
        self.run_zf(gold=50000, dur=80)
        self.toggle()
        r = self.w.eval(f"ns.Farm.Records({self.d()}.farm.farms)")
        [e] = self.farms()
        self.assertEqual((r.rich, r.n), (50000, 2))
        self.assertAlmostEqual(r.hour, 80000 / (e.stop - e.t) * 3600, 3)
        self.assertAlmostEqual(r.avg, e.clk / 2)

    def test_history_past_ten(self):
        self.run_zf()
        self.toggle()
        for _ in range(13): self.run_zf(ZF[:1], dur=20)
        t = self.farm().t
        self.toggle()
        hist = self.w.eval(f"ns.Deeds.Hist({self.d()})")
        self.assertEqual(len(hist), 14)
        self.assertEqual([hist[i].farm for i in range(1, 15)], [None] + [t] * 13)
        self.assertTrue(all(hist[i].clk == 2 for i in range(1, 15)))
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
        self.assertIn("Farming 11:", self.text("WarpathDungeonHUD", "farm1"))
        self.assertRegex(self.text("WarpathDungeonHUD", "farm1R"), r"\d+g\|r( an hour|/h)$")
        self.assertEqual(self.text("WarpathDungeonHUD", "farm2"), "Runs this hour 1 of 5")
        self.assertEqual(self.w.eval("WarpathDungeonHUD:GetHeight()"), h + self.w.eval("WarpathDungeonHUD.farmH"))
        self.toggle()
        self.assertEqual(self.w.eval("WarpathDungeonHUD:GetHeight()"), h)
        self.assertIsNone(self.text("WarpathDungeonHUD", "farm2"))

    def test_war_table(self):
        self.w.run("ns.cfg.hudShown = true ns.S.hud:Show() ns.UpdateHUD()")
        h = self.w.eval("ns.S.hud:GetHeight()")
        self.assertIn("Loot", self.text("ns.S.hud", "lootText"))
        self.toggle()
        self.assertIsNone(self.text("ns.S.hud", "lootText"))
        self.assertIn("No dungeon", self.text("ns.S.hud", "farm2"))
        self.assertGreater(self.w.eval("ns.S.hud:GetHeight()"), h)
        self.w.advance(120)
        self.toggle()
        self.assertEqual(self.w.eval("ns.S.hud:GetHeight()"), h)
        self.assertIn("Loot", self.text("ns.S.hud", "lootText"))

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


if __name__ == "__main__":
    unittest.main(verbosity=1)
