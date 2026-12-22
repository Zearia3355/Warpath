"""The book's mouse-over (BookHover.lua) moves as one piece and never jumps (Joe, 2026-12-22: "clunky").

Before it, a card's gilt rim jumped to full size on the first frame and the card caught up over four more, and a card
left or entered mid-lift snapped to a pose it had not reached. Frames are stepped by hand, as test_etch_speed does.
"""
import unittest

from harness import Wow

CARD = "ns.ChronLedger.CONTENTS.P.cards[2]"


class Hover(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from test_warpath import LEDGER_SEED
        cls.w = Wow().login()
        cls.w.run(LEDGER_SEED)
        cls.w.run("ns.ChronLedger.state.page = 0 ns.Chronicle.Open(false, 'ledger')")
        cls.w.advance(0.05)
        cls.w.run("for _, t in ipairs(__H.timers) do if t.interval then t.cancelled = true end end WARPATH_STILL = nil")
        cls.w.run(f"__c = {CARD}")

    def setUp(self):
        self.w.run("ns.Book.Hover.Rest(__c.hot)")

    def fire(self, script):
        self.w.run(f"__c.hot:GetScript('{script}')(__c.hot)")

    def frame(self, n=1):
        for _ in range(n):
            self.w.advance(1 / 60)
            self.w.run("ns.Book.Motion.Step(GetTime())")

    def k(self):
        return self.w.eval("ns.Book.Hover.K(__c.hot)")

    def grown(self):
        return self.w.eval("__c.rect[1] - __c.card.rect[1]")

    def test_the_first_frame_answers_and_every_part_agrees(self):
        self.fire("OnEnter")
        self.assertGreater(self.k(), 0.1, "lit on the frame the mouse arrives")
        for _ in range(12):
            k = self.k()
            self.assertAlmostEqual(self.grown(), self.w.eval("ns.Book.Hover.GROW") * k, places=3)
            self.assertAlmostEqual(self.w.eval("__c.rim[1]:GetAlpha()"), k, places=3)
            self.assertAlmostEqual(self.w.eval("__c.card.fit[1]:GetAlpha()"), k, places=3)
            # the rim lies on the card's own edge, not where the card will be
            self.assertAlmostEqual(self.w.eval("select(4, __c.rim[1]:GetPoint())"), self.w.eval("select(4, __c.card.edge[3]:GetPoint())"), places=3)
            self.frame()
        self.assertEqual(self.k(), 1)

    def test_turning_round_starts_from_where_it_is(self):
        self.fire("OnEnter")
        self.frame(2)
        k = self.k()
        self.assertTrue(0 < k < 1)
        self.fire("OnLeave")
        self.assertAlmostEqual(self.k(), k, places=6, msg="leaving mid-lift moves nothing")
        self.frame()
        k = self.k()
        self.fire("OnEnter")
        self.assertGreaterEqual(self.k(), k - 1e-6, "coming back never drops it")
        self.frame(20)
        self.assertEqual(self.k(), 1)

    def test_onto_a_name_on_the_card_it_stays_lit(self):
        self.fire("OnEnter")
        self.frame(20)
        self.fire("OnLeave")     # the client's order when the mouse meets a frame on top: leave, then enter
        self.fire("OnEnter")
        self.assertEqual(self.k(), 1)

    def test_it_comes_back_to_rest_and_hiding_ends_it(self):
        self.fire("OnEnter")
        self.frame(20)
        self.fire("OnLeave")
        self.frame(20)
        self.assertEqual(self.k(), 0)
        self.assertEqual(self.grown(), 0)
        self.assertFalse(self.w.eval("__c.rim[1]:IsShown()"))
        self.fire("OnEnter")
        self.fire("OnHide")
        self.assertEqual(self.k(), 0)

    def test_motion_off_changes_at_once(self):
        self.w.run("ns.cfg.animate = false")
        try:
            self.fire("OnEnter")
            self.assertEqual(self.k(), 1)
            self.fire("OnLeave")
            self.assertEqual(self.k(), 0)
        finally:
            self.w.run("ns.cfg.animate = true")

    def test_a_row_only_ticks_and_shows_its_bar_when_a_click_does_something(self):
        w = self.w
        w.run("""__f = CreateFrame('Button', nil, WarpathChronicle) __f:SetSize(100, 20) __f:Show() __on = false
            ns.Book.Hover.Row(__f, { click = function() return __on end })
            __n = 0 __was = ns.Book.Sound ns.Book.Sound = function() __n = __n + 1 end""")
        try:
            for on in (False, True):
                w.run(f"__on = {str(on).lower()} __n = 0 __f:GetScript('OnEnter')(__f)")
                self.assertTrue(w.eval("__f.hoverWash:IsShown()"))
                self.assertEqual(w.eval("__f.hoverBar:IsShown()"), on)
                self.assertEqual(w.eval("__n"), 1 if on else 0)
                w.run("ns.Book.Hover.Rest(__f)")
        finally:
            w.run("ns.Book.Sound = __was __f:Hide()")

    def test_everything_in_the_book_that_takes_the_mouse_is_one_of_the_four(self):
        """A new page's own hover, or a target with a tooltip and no answer, fails here (visual-language.md, 8a).
        The game's red buttons, the tabs (they carry their art) and the ribbon keep their own."""
        w = self.w
        pages = [f"ns.Chron.Go('ledger') ns.ChronLedger.Turn({i})" for i in range(8)]
        pages += [f"ns.Chron.Go('{t}')" for t in ("battlegrounds", "dungeons", "campaigns", "grudges", "warpath")]
        pages += [f"ns.Chron.Go('battlegrounds') ns.ChronBattle.Open('{k}')" for k in ("AB", "ABT", "ABL")]
        pages += ["ns.Chron.Go('dungeons') local t = ns.Chron.book.dg.tiles[1] t.hot:GetScript('OnClick')(t.hot)"]
        pages += [f"ns.ChronDungeons.Topic('{t}') ns.Chron.Render()" for t in ("bosses", "loot", "with", "runs")]
        pages += ["local s = ns.ChronDungeons.state s.hall, s.open = 'raids', nil ns.Chron.Render()", "ns.ChronDungeons.Open(2981)",
                  "ns.ChronDungeons.Open(nil) local s = ns.ChronDungeons.state s.hall, s.tab = 'dungeons', 'history' ns.Chron.Render()",
                  "ns.ChronDungeons.state.tab = 'glance'", "ns.ShowSetup()"]
        for page in pages:
            w.run(page)
            got = w.eval("""(function() local out, any = {}, 0
                local lands = ns.ChronLedger.LANDS.P
                for _, f in ipairs(__H.frames) do
                    if f:IsVisible() and f:GetScript('OnEnter') then
                        local p = f while p and p ~= WarpathChronicle do p = p:GetParent() end
                        if p then
                            any = any + 1
                            local own = f.__template or f.art or f == WarpathChronicle.ribbons.button
                                or lands and lands.pmap and f == lands.pmap.hot
                            if not own and not ns.Book.Hover.Kind(f) then
                                out[#out + 1] = ('%dx%d at %d,%d'):format(f:GetWidth(), f:GetHeight(), f:GetLeft() or 0, f:GetTop() or 0)
                            end
                        end
                    end
                end
                return any .. ':' .. table.concat(out, '; ') end)()""")
            with self.subTest(page=page):
                n, bare = got.split(":", 1)
                self.assertGreater(int(n), 5)
                self.assertEqual(bare, "")
        w.run("ns.Chron.Go('ledger') ns.ChronLedger.Turn(0)")


if __name__ == "__main__":
    unittest.main()
