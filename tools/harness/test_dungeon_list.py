"""The Dungeons tab's list by level, and Blackrock Spire read as Lower and Upper (Joe, 2026-12-22)."""
import sys, unittest
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import harness
import book_render as B

# 12 runs of the Spire: two kept whole (one of each half), ten known only by their totals, of which
# Drakkisath's third and second kills say two were Upper.
SEED = r'''
ME = ns.myFull or ns.myName
ns.gdb.dgChars = { [ME] = { class = "DRUID", mates = {}, notes = {}, loot = {}, rolls = {},
  kept = { { t = 5, item = "|cnIQ3:|Hitem:1::|h[Rend's]|h|r", dg = 229, boss = "Warchief Rend Blackhand" } },
  dg = { [229] = { name = "Blackrock Spire", runs = 12, secs = 36000, kills = 3000, deaths = 7, gold = 900, wipes = 1, first = 100, last = 900,
    bosses = { ["Overlord Wyrmthalak"] = 9, ["Highlord Omokk"] = 8, ["General Drakkisath"] = 3, ["Warchief Rend Blackhand"] = 2 },
    fast = { w1 = { len = 1800, t = 100 }, w2 = { len = 6000, t = 200 } },
    feats = { wyrmthalak = { n = 9, first = 100, last = 800 }, drakkisath = { n = 3, first = 200, last = 900 }, untouched = { n = 6, first = 100, last = 800 } },
    log = { { t = 800, len = 2000, clk = 2, bosses = { "Highlord Omokk", "Overlord Wyrmthalak" }, kills = 200, deaths = 0, feats = { "wyrmthalak", "untouched" }, party = {}, drops = {} },
            { t = 900, len = 7000, clk = 2, bosses = { "Warchief Rend Blackhand", "General Drakkisath" }, kills = 500, deaths = 2, feats = { "drakkisath" }, party = {}, drops = {} } } },
    [36] = { name = "The Deadmines", runs = 1, secs = 1200, kills = 90, deaths = 0, first = 50, last = 50, bosses = {}, log = {} } } } }
ns.ChronDungeons.state.who = "me"
function D(id) return ns.ChronDungeons.Gather().dg[id] end
'''


class DungeonList(unittest.TestCase):
    def setUp(self):
        self.w = harness.Wow()
        self.w.login()
        self.w.run(SEED)

    def test_the_spire_is_two_places_whose_figures_add_up(self):
        w = self.w
        self.assertIsNone(w.eval("D(229)"))
        self.assertEqual((w.eval("D(229.1).name"), w.eval("D(229.2).name")), ("Lower Blackrock Spire", "Upper Blackrock Spire"))
        self.assertEqual((w.eval("D(229.1).runs"), w.eval("D(229.2).runs")), (9, 3))
        for key, total in (("runs", 12), ("secs", 36000), ("kills", 3000), ("deaths", 7), ("gold", 900), ("wipes", 1)):
            self.assertEqual(w.eval(f"D(229.1).{key} + D(229.2).{key}"), total, key)
        self.assertEqual(w.eval("ns.ChronDungeons.Gather().runs"), 13, "each run once in the Record")
        self.assertGreaterEqual(w.eval("D(229.2).secs"), 3 * 6000, "no Upper run is taken as shorter than the fastest")
        self.assertTrue(w.eval("D(229.1).guess and D(229.2).guess"), "the older runs' figures are marked as shared out")
        self.assertEqual((w.eval("D(229.1).best"), w.eval("D(229.2).best")), (1800, 6000))
        self.assertEqual((w.eval("D(229.1).log[1].t"), w.eval("D(229.2).log[1].t")), (800, 900))
        self.assertIsNone(w.eval("D(229.1).bosses['General Drakkisath']"))
        self.assertIsNone(w.eval("D(229.2).feats.wyrmthalak"))
        self.assertEqual(w.eval("D(229.2).feats.drakkisath.n"), 3)
        self.assertEqual(w.eval("(D(229.1).feats.untouched or { n = 0 }).n + (D(229.2).feats.untouched or { n = 0 }).n"), 6)
        self.assertEqual(w.eval("ns.ChronDungeons.Gather().kept[1].dg"), 229.2)

    def test_the_record_and_what_is_shared_keep_the_games_id(self):
        w = self.w
        w.run("ns.ChronDungeons.Gather() H_s = ns.DgShare.Pack(ns.gdb.dgChars[ME])")
        self.assertEqual(w.eval("ns.gdb.dgChars[ME].dg[229].runs"), 12)
        self.assertIsNone(w.eval("ns.gdb.dgChars[ME].dg[229.1]"))
        self.assertEqual(w.eval("ns.gdb.dgChars[ME].kept[1].dg"), 229)
        self.assertNotIn("229.", w.eval("H_s"))
        self.assertEqual(w.eval("ns.DgShare.Unpack(H_s).dg[229].runs"), 12)

    def test_a_shared_record_is_split_by_its_bosses(self):
        self.w.run("""ns.gdb.dgChars[ME].dg[229] = { name = "Blackrock Spire", runs = 3, secs = 9000, best = 2500, bosses = { ["Overlord Wyrmthalak"] = 3 } }""")
        self.assertEqual(self.w.eval("D(229.1).runs"), 3)
        self.assertEqual(self.w.eval("D(229.1).best"), 2500)
        self.assertFalse(self.w.eval("D(229.1).guess"), "all of it was one half's: nothing to share out")
        self.assertFalse(self.w.eval("D(229.2) and D(229.2).entered"))

    def test_a_new_run_is_exact(self):
        """From here on each run's figures go to its own half (d.parts)."""
        w = self.w
        w.run("""ns.gdb.dgChars[ME].dg[229] = nil
        local function Go(t, len, list, deaths)
            local bosses = {}
            for i, b in ipairs(list) do bosses[i] = { name = b, t = t + i * 60 } end
            local R = ns.gdb.dgChars[ME]
            R.open = { id = 229, name = "Blackrock Spire", t = t, go = t + 60, out = t + len, seen = t + len, bosses = bosses, kills = 10, deaths = deaths, party = {} }
            local V = ns.Deeds.View(R)
            R.open, R.dg[229] = nil, V.dg[229]
        end
        for i = 1, 14 do Go(1000 + i * 9000, 3000, { "Highlord Omokk", "Overlord Wyrmthalak" }, 0) end
        Go(200000, 8000, { "Warchief Rend Blackhand", "General Drakkisath" }, 4)
        for i = 1, 12 do Go(300000 + i * 9000, 3000, { "Highlord Omokk", "Overlord Wyrmthalak" }, 1) end""")
        self.assertEqual((w.eval("D(229.1).runs"), w.eval("D(229.2).runs")), (26, 1))
        self.assertEqual((w.eval("D(229.1).deaths"), w.eval("D(229.2).deaths")), (12, 4))
        self.assertEqual((w.eval("D(229.1).secs"), w.eval("D(229.2).secs")), (26 * 3000, 8000))
        self.assertFalse(w.eval("D(229.1).guess or D(229.2).guess"))
        self.assertEqual(w.eval("#D(229.2).old"), 1, "its one-line run is on its own page, long after the whole one went")

    def test_highest_first_and_it_scrolls(self):
        w, _ = B.boot(name="Lethality", fonts="game", faction="Horde")
        w.run(SEED)
        B.open_book(w, "dungeons")
        w.run("""ns.Chron.Render()
        P = ns.ChronDungeons.Frames() L = P.rp.lists.cards
        function Name(i) return P.tiles[i] and P.tiles[i].o.name end""")
        self.assertEqual([str(w.eval(f"Name({i})")) for i in range(1, 7)],
                         ["Upper Blackrock Spire", "Scholomance", "Stratholme", "Lower Blackrock Spire", "Dire Maul", "Blackrock Depths"])
        self.assertTrue(w.eval("L.s.bar:IsShown()"))
        last = int(w.eval("#ns.ChronDungeons.LIST"))      # (Forever's own join it once seen)
        w.run("local f = L.s.frame for i = 1, 40 do f:GetScript('OnMouseWheel')(f, -1) end")
        self.assertEqual(w.eval(f"Name({last})"), "Ragefire Chasm")
        self.assertGreater(w.eval("L.s.scroll"), 0)
        self.assertTrue(w.eval("(function() for i = 1, L.n do if L.tops[i] == L.s.scroll then return true end end end)()"), "it stops at a row's top")
        w.run("local h = P.tiles[LAST].hot h:GetScript('OnEnter')(h) ns.Book.Hover.Hold(h, 1) ns.Book.Hover.Hold(h, 0) P.tiles[LAST - 2].hot:GetScript('OnClick')(P.tiles[LAST - 2].hot)".replace("LAST", str(last)))
        self.assertEqual(w.eval("ns.ChronDungeons.state.open"), 36)


class FoldedMonths(unittest.TestCase):
    """The Run history's month bars, open and shut: "38 runs, folded" ran into the bosses (Joe, 2026-12-30)."""

    # needs the stand-in fonts, as test_spacing does (test.yml): GitHub's Linux has only a wider fallback
    @unittest.skipUnless((B.WINF / "Candara.ttf").exists(), "needs the Windows stand-in fonts")
    def test_a_month_bar_keeps_its_words_and_sums_apart(self):
        import test_spacing as S
        w, typ = B.boot(fonts="worst")
        w.run(SEED)
        # a busy month in each month of the last two years: three figures of bosses and gold, a day's worth of hours
        w.run("""local log, now = {}, time()
            for m = 0, 23 do for k = 1, 24 do
                log[#log + 1] = { t = now - m * 30.4 * 86400 - k * 60, len = 4100, clk = 2, bosses = { "Darkmaster Gandling", "Rattlegore",
                    "Ras Frostwhisper", "Instructor Malicia", "Lord Alexei Barov", "The Ravenian", "Doctor Theolen Krastinov", "Jandice Barov" },
                    kills = 90, deaths = 5, gold = 280000, party = {}, drops = {} }
            end end
            ns.gdb.dgChars[ME].dg = { [289] = { name = "Scholomance", runs = #log, secs = 1, kills = 1, deaths = 1, first = 1, last = now, bosses = {}, log = log } }""")
        B.open_book(w, "dungeons")
        for shut in ("true", "nil"):
            w.run(f"""local s = ns.ChronDungeons.state s.who, s.tab = "me", "history"
                for y = 2000, 2100 do for m = 1, 12 do s.folded[("run%d-%02d"):format(y, m)] = {shut} end end ns.Chron.Render()""")
            self.assertIsNone(w.H.errors)
            p = B.measure_book(w, typ)
            self.assertEqual(S.Scan(w, p).violations(), [], f"shut: {shut}")


if __name__ == "__main__":
    unittest.main()
