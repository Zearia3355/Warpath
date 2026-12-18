"""The page etching stays out of the way of the mouse (3.9.0-test14, Joe: card hover "feels laggy... like it's
growing twice", "mousing over all the dungeon cards... super laggy"; "the book in general is getting kind of
laggy").

In test14 every hover re-laid the whole page's etching on the next frame (Etch.lua, ~60 ms in the harness): the
card grew, the client stalled, then the etching's edge round the card moved out after it. Now:
  * a card grown in place on hover (Contents cards, Dungeons tiles, Settings rows) or lifted where it lies (the
    BGs tab's cards) keeps its mark, so hovering lays nothing;
  * a layout that comes out the same as the last one draws nothing again (a Settings row relaying its words);
  * the page sketch's search (Bare) finds the same circle as walking every point, with far less work.
"""
import random
import sys
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

# The b10 search, point by point: the reference the faster one must match exactly.
REF = r"""
local function DistToRect(x, y, r)
    local dx = math.max(r[1] - x, 0, x - r[3])
    local dy = math.max(r[2] - y, 0, y - r[4])
    return math.sqrt(dx * dx + dy * dy), dx == 0 and dy == 0
end
local function Grow(r, dx, dy) return { r[1] - dx, r[2] - (dy or dx), r[3] + dx, r[4] + (dy or dx) } end
function __RefBare(E, P, side)
    local O, V = E.open[side], E.vig
    local obs = {}
    for _, r in ipairs(P.raised) do obs[#obs + 1] = Grow(r, V.keep) end
    for _, r in ipairs(P.blocks) do obs[#obs + 1] = Grow(r, E.calm.dx + V.keep, E.calm.dy + V.keep) end
    local best, bx, by, br = -1e9, nil, nil, 0
    for y = O[2], O[4], V.step do
        for x = O[1], O[3], V.step do
            local d = math.min(x - O[1], O[3] - x, y - O[2], O[4] - y)
            for _, r in ipairs(obs) do
                local q, inside = DistToRect(x, y, r)
                if inside then d = -1 break end
                if q < d then d = q end
                if d <= 0 then break end
            end
            if d > 0 then
                local s = d - V.lean * math.abs(x - E.axis[side])
                if s > best then best, bx, by, br = s, x, y, d end
            end
        end
    end
    return bx, by, br
end
function __EtchE()
    for i = 1, 60 do
        local k, v = debug.getupvalue(ns.Book.EtchBare, i)
        if k == nil then return end
        if k == "E" then return v end
    end
end
-- count every lay, and the ones that drew
__lays, __drawn = 0, 0
local E = ns.Book.etch
local lay = E.Lay
E.Lay = function(self)
    local sig = self.sig
    __lays = __lays + 1
    lay(self)
    if self.sig ~= sig then __drawn = __drawn + 1 end
end
"""


class EtchSpeed(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from harness import Wow
        from test_warpath import LEDGER_SEED
        cls.w = Wow().login()
        cls.w.run(LEDGER_SEED)
        cls.w.run("ns.ChronLedger.state.page = 0 ns.ChronLedger.state.account = false ns.ChronLedger.state.circle = nil")
        cls.w.run("ns.Chronicle.Open(false, 'ledger')")
        cls.w.advance(0.01)
        cls.w.run(REF)

    def go(self, tab):
        if tab == "settings":
            self.w.run("ns.ShowSetup()")
        else:
            self.w.run(f"ns.Chron.Go('{tab}')")
        self.w.advance(0.01)

    def hover(self, hot, times=2):
        self.w.advance(0.01)
        self.w.run("__lays, __drawn = 0, 0")
        self.w.run(f"__h = {hot}")
        self.assertTrue(self.w.eval("__h:IsVisible()"), "the hover target is on the page")
        for _ in range(times):
            for ev in ("OnEnter", "OnLeave"):
                self.w.run(f"__h:GetScript('{ev}')(__h)")
                self.w.advance(0.01)
        return self.w.eval("__lays"), self.w.eval("__drawn")

    def test_hovering_a_contents_card_lays_nothing(self):
        self.go("ledger")
        lays, drawn = self.hover("ns.ChronLedger.CONTENTS.P.cards[2].hot")
        self.assertEqual((lays, drawn), (0, 0))

    def test_hovering_a_dungeon_tile_lays_nothing(self):
        self.go("dungeons")
        if not self.w.eval("(function() local t = WarpathChronicle.dg.tiles[1] return t.o ~= nil end)()"):
            self.w.run("WarpathChronicle.dg.tiles[1].o = { id = 389, name = 'Ragefire Chasm' }")
        lays, drawn = self.hover("WarpathChronicle.dg.tiles[1].hot")
        self.assertEqual((lays, drawn), (0, 0))

    def test_hovering_a_settings_row_draws_nothing_again(self):
        self.go("settings")
        self.w.run("""__P = nil for i = 1, 80 do local k, v = debug.getupvalue(ns.Settings.Render, i)
                      if k == nil then break end if k == 'P' then __P = v end end""")
        lays, drawn = self.hover("__P.rows[2].button")
        self.assertEqual(drawn, 0, "the row relays its words where they were: nothing new to etch")

    def test_a_card_that_moves_or_shrinks_still_lays_again(self):
        self.go("ledger")
        self.w.advance(0.01)
        C = "ns.ChronLedger.CONTENTS.P.cards[2]"
        self.assertTrue(self.w.eval(f"{C}.card.face:IsVisible()"))
        self.w.run(f"__r = {C}.card.rect __lays, __drawn = 0, 0")
        self.w.run(f"{C}.card:Set(__r[1] + 30, __r[2], __r[3] + 30, __r[4])")     # moved
        self.w.advance(0.01)
        self.assertEqual(self.w.eval("__drawn"), 1)
        self.w.run(f"{C}.card:Set(__r[1] + 33, __r[2] + 3, __r[3] + 27, __r[4] - 3)")  # shrunk in place
        self.w.advance(0.01)
        self.assertEqual(self.w.eval("__drawn"), 2)
        self.w.run(f"{C}.card:Set(__r[1], __r[2], __r[3], __r[4])")
        self.w.advance(0.01)
        self.assertEqual(self.w.eval("__drawn"), 3)

    def test_the_page_sketch_lands_where_the_full_walk_puts_it(self):
        rnd = random.Random(39)
        E = "__EtchE()"
        trials = []
        for side in ("L", "R"):
            O = self.w.eval(f"(function() local o = {E}.open['{side}'] return o[1]..','..o[2]..','..o[3]..','..o[4] end)()")
            o = [int(v) for v in O.split(",")]
            for _ in range(120):
                rects = {"raised": [], "blocks": []}
                for _ in range(rnd.randint(0, 24)):
                    x = rnd.randint(o[0] - 40, o[2]) + (0.5 if rnd.random() < 0.3 else 0)
                    y = rnd.randint(o[1] - 40, o[3])
                    rects[rnd.choice(("raised", "blocks"))].append((x, y, x + rnd.randint(4, 200), y + rnd.randint(4, 160)))
                trials.append((side, rects))
        lua = []
        for side, r in trials:
            def tbl(rs):
                return "{" + ",".join("{%s,%s,%s,%s}" % q for q in rs) + "}"
            lua.append(f"{{ '{side}', {{ raised = {tbl(r['raised'])}, blocks = {tbl(r['blocks'])} }} }}")
        self.w.run("__T = {" + ",".join(lua) + "}")
        got = self.w.eval("""(function()
            local E, out = __EtchE(), {}
            local tr, tn = 0, 0
            for i, t in ipairs(__T) do
                local c = os.clock() local a1, a2, a3 = __RefBare(E, t[2], t[1]) tr = tr + os.clock() - c
                c = os.clock() local b1, b2, b3 = ns.Book.EtchBare(t[2], t[1]) tn = tn + os.clock() - c
                if a1 ~= b1 or a2 ~= b2 or a3 ~= b3 then
                    out[#out + 1] = ('%d: %s,%s r%s vs %s,%s r%s'):format(i, tostring(a1), tostring(a2), tostring(a3),
                        tostring(b1), tostring(b2), tostring(b3))
                end
            end
            out[#out + 1] = ('%.6f %.6f'):format(tr, tn)
            return table.concat(out, ';')
        end)()""").split(";")
        tr, tn = (float(v) for v in got.pop().split())
        self.assertEqual(got, [], "the faster search must find the very same circle")
        self.assertLess(tn, tr / 3, f"walk {tr:.3f}s, search {tn:.3f}s")


class EtchOnShow(unittest.TestCase):
    """3.9.0-test16 (Joe): on opening the book the etching was drawn behind the campaign text until a second later
    or a page swap, and hovering a Settings row "undrew" it. The book laid its pages while still hidden, where every
    string and card reads as not there, so the etching was laid for a bare page and kept. A hidden book lays
    nothing; the lay happens as it shows."""

    @classmethod
    def setUpClass(cls):
        from harness import Wow
        cls.w = Wow().login()

    def sig(self):
        return self.w.eval("ns.Book.etch.sig or ''")

    def reopen(self, tab):
        self.w.run("ns.Chronicle.Hide()")
        self.w.advance(0.5)
        self.w.run(f"ns.Chronicle.Open(false, '{tab}')")

    def test_reopening_lays_for_the_page_it_shows(self):
        for tab in ("campaigns", "settings", "ledger"):
            with self.subTest(tab=tab):
                self.w.run(f"ns.Chronicle.Open(false, '{tab}')")
                self.w.advance(0.5)
                want = self.sig()
                self.assertIn("Lblocks;", want)
                self.reopen(tab)
                self.assertEqual(self.sig(), want, "the first frame shown already has the page's own etching")
                self.w.advance(0.5)
                self.assertEqual(self.sig(), want)

    def test_a_hidden_book_lays_nothing_and_lays_as_it_shows(self):
        self.w.run("ns.Chronicle.Open(false, 'campaigns')")
        self.w.advance(0.5)
        want = self.sig()
        self.w.run("ns.Chronicle.Hide()")
        self.w.run("ns.Book.etch.sig = 'stale' ns.Book.EtchLay()")
        self.assertEqual(self.sig(), "stale", "nothing is read from a hidden page")
        self.assertTrue(self.w.eval("ns.Book.etch.dirty"))
        # the client runs OnShow as the book shows
        self.w.run("WarpathChronicle:Show() WarpathChronicle:GetScript('OnShow')(WarpathChronicle)")
        self.assertEqual(self.sig(), want)

    def hover_keeps(self, tab, target, setup=""):
        self.reopen(tab)
        self.w.advance(0.05)
        if setup:
            self.w.run(setup)
        want = self.sig()
        self.w.run(f"__h = {target}")
        for ev in ("OnEnter", "OnLeave"):
            self.w.run(f"__h:GetScript('{ev}')(__h)")
            self.w.advance(0.05)
            self.assertEqual(self.sig(), want, f"{tab}: {ev} must not change what the etching reads")

    def test_hovering_a_settings_row_changes_nothing(self):
        # rows 3 to 7 are not the open section, so they grow and take the gilt rim on hover
        find = """__P = nil for i = 1, 80 do local k, v = debug.getupvalue(ns.Settings.Render, i)
                  if k == nil then break end if k == 'P' then __P = v end end"""
        for i in (1, 3, 5, 7):
            with self.subTest(row=i):
                self.hover_keeps("settings", f"__P.rows[{i}].button", find)

    def test_hovering_a_contents_card_or_dungeon_tile_changes_nothing(self):
        self.w.run("ns.ChronLedger.state.page = 0")
        self.hover_keeps("ledger", "ns.ChronLedger.CONTENTS.P.cards[2].hot", "ns.ChronLedger.state.page = 0 ns.Chronicle.Open(false, 'ledger')")
        self.hover_keeps("dungeons", "WarpathChronicle.dg.tiles[1].hot",
                         "if not WarpathChronicle.dg.tiles[1].o then WarpathChronicle.dg.tiles[1].o = { id = 389, name = 'Ragefire Chasm' } end")


class EtchLiftMotion(unittest.TestCase):
    """3.10.0-beta1 (Joe: "we've accidentally brought back the double grow on mouseover... clear phases instead of
    a single snappy transition"). 3.10 turned the card lift back on (Book.Motion, 80 ms), which the harness holds
    still (WARPATH_STILL), so the tests above never saw it: every frame of the lift passed a part-grown rect whose
    edges differed by float noise, and the whole page's etching was laid again on each frame. Here the lift runs
    frame by frame, as in the client, over every hover target in the book."""

    TABS = ("warpath", "ledger", "battlegrounds", "campaigns", "grudges", "dungeons", "settings")

    @classmethod
    def setUpClass(cls):
        from harness import Wow
        from test_warpath import LEDGER_SEED
        cls.w = Wow().login()
        cls.w.run(LEDGER_SEED)
        cls.w.run("ns.ChronLedger.state.page = 0 ns.ChronLedger.state.account = false ns.ChronLedger.state.circle = nil")
        cls.w.run("ns.Chronicle.Open(false, 'ledger')")
        cls.w.advance(0.05)
        cls.w.run(REF)
        # the recorder's tickers would sample LEDGER_SEED's hand-made zones (no road cells); this test only steps frames
        cls.w.run("for _, t in ipairs(__H.timers) do if t.interval then t.cancelled = true end end")
        cls.w.run("WARPATH_STILL = nil")

    @classmethod
    def tearDownClass(cls):
        cls.w.run("WARPATH_STILL = true")

    def frames(self, n=8):
        for _ in range(n):
            self.w.advance(1 / 60)
            self.w.run("ns.Book.Motion.Step(GetTime())")

    def go(self, tab):
        self.w.run("ns.ShowSetup()" if tab == "settings" else f"ns.Chron.Go('{tab}')")
        self.frames(10)

    def test_the_lift_really_runs_over_frames(self):
        self.assertTrue(self.w.eval("ns.Book.Motion.On()"), "3.10 lifts cards with motion; this guard needs it on")
        self.go("ledger")
        self.w.run("__h = ns.ChronLedger.CONTENTS.P.cards[2].hot __h:GetScript('OnEnter')(__h)")
        self.assertEqual(self.w.eval("ns.Book.Motion.Count()"), 1, "the card eases up over a few frames")
        self.frames()
        self.assertEqual(self.w.eval("ns.Book.Motion.Count()"), 0)
        self.w.run("__h:GetScript('OnLeave')(__h)")
        self.frames()

    def test_no_hover_in_the_book_lays_the_etching_while_it_lifts(self):
        for tab in self.TABS:
            self.go(tab)
            n = self.w.eval("""(function() __T = {} for _, f in ipairs(__H.frames) do
                if f:IsVisible() and f:GetScript('OnEnter') then
                    local p = f while p and p ~= WarpathChronicle do p = p:GetParent() end
                    if p then __T[#__T + 1] = f end
                end end return #__T end)()""")
            self.assertGreater(n, 3, tab)
            laid = []
            for i in range(1, n + 1):
                if not self.w.eval(f"__T[{i}]:IsVisible()"):
                    continue
                self.w.run("__lays, __drawn = 0, 0")
                self.w.run(f"__T[{i}]:GetScript('OnEnter')(__T[{i}])")
                self.frames()
                leave = self.w.eval(f"__T[{i}]:GetScript('OnLeave') ~= nil")
                if leave:
                    self.w.run(f"__T[{i}]:GetScript('OnLeave')(__T[{i}])")
                self.frames()
                if self.w.eval("__drawn") > 0:
                    laid.append((i, self.w.eval("__lays"), self.w.eval("__drawn")))
            with self.subTest(tab=tab):
                self.assertEqual(laid, [], f"{tab}: hover target (index, lays, redrawn) re-etched the page mid-lift")

if __name__ == "__main__":
    unittest.main()
