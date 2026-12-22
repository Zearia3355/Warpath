"""The Chronicle's tooltips (BookTip.lua; docs/visual-language.md 8b): one look, laid on the client's own lines.

tooltip_sim.lua gives GameTooltip real font strings, so the emblem, the bars and the gold lines lay as they do in game.
"""
import json
import unittest
from pathlib import Path

from harness import Wow

SIM = (Path(__file__).parent / "tooltip_sim.lua").read_text(encoding="utf-8")


class Tips(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from test_warpath import LEDGER_SEED
        cls.w = Wow().login()
        cls.w.run(LEDGER_SEED)
        cls.w.run("ns.ChronLedger.state.page = 0 ns.Chronicle.Open(false, 'ledger')")
        cls.w.run(SIM)

    def tip(self, body):
        self.w.run("local T = ns.Book.Tip T.Open(UIParent) " + body + " T.Show()")
        return json.loads(self.w.eval("__TT()"))

    def text(self):
        return self.w.eval("__TIPTEXT()").split("\n")

    def test_the_emblem_sets_the_head_in_and_leaves_the_figures(self):
        t = self.tip("T.Emblem(T.CREST.Horde) T.Title('A') T.What('B') T.Note('C') T.Rule() T.Fig('D', 1)")
        self.assertEqual([("|T" in l["l"]) for l in t["lines"]], [True, True, True, False, False])
        self.assertEqual(sum(1 for x in t["tex"] if x["file"]), 1)

    def test_it_is_laid_once_however_often_it_is_shown(self):
        t = self.tip("T.Emblem(T.CREST.Horde) T.Title('A') T.Bar('B', 0.5, '50%') T.Show()")
        self.assertEqual(t["lines"][0]["l"].count("|T"), 1)
        self.assertEqual(t["lines"][1]["r"].count("|T"), 1)

    def test_bars_share_a_column(self):
        t = self.tip("T.Title('A') T.Bar('B', 0, '0%') T.Bar('C', 0.5, '1,234') T.Bar('D', 1, '100%')")
        wells = [x for x in t["tex"] if x["w"] == 74]
        self.assertEqual(len(wells), 3)
        self.assertEqual(len({x["x"] for x in wells}), 1)
        # an empty bar has no fill, a half one half
        fills = [x["w"] for x in t["tex"] if x["n"] == 3 and x["h"] == 5 and x["w"] != 72]
        self.assertEqual(fills, [36])

    def test_nothing_of_one_is_left_on_the_next(self):
        self.tip("T.Emblem(T.CREST.Horde) T.Title('A') T.Rule() T.Bar('B', 0.5, '50%')")
        self.assertEqual(self.tip("T.Title('A')")["tex"], [])
        self.tip("T.Emblem(T.CREST.Horde) T.Title('A') T.Bar('B', 0.5, '50%')")
        self.w.run("GameTooltip:SetOwner(UIParent, 'ANCHOR_TOP') GameTooltip:AddLine('the game') GameTooltip:Show()")
        self.assertEqual(json.loads(self.w.eval("__TT()"))["tex"], [], "the game's own tooltip is untouched")

    def test_a_person_reads_the_same_wherever_the_name_is(self):
        self.w.run("local k = next(ns.db.victims) __k = k ns.Book.FoeTooltip(UIParent, { key = k, name = 'Foe', class = 'MAGE', level = 60, guild = 'G' })")
        a = self.text()
        self.w.run("local T = ns.Book.Tip T.Open(UIParent) ns.ChronLedger.FoeTip(__k, { n = 'Foe', c = 'MAGE', lv = 60, gu = 'G' }) T.Show()")
        b = self.text()
        self.assertEqual(a[1:], b[1:])
        self.assertTrue(any(x.startswith("You slew them=") for x in a), a)

    def test_a_grey_tab_says_why_and_does_nothing(self):
        self.w.run("ns.Chron.Go('ledger') ns.ChronLedger.Turn(0) __d = nil for _, h in ipairs(ns.ChronLedger.Frames().views.halves) do if h.how == 'dead' then __d = h end end")
        self.assertTrue(self.w.eval("__d ~= nil and __d:IsMouseEnabled() ~= false"))
        self.w.run("__d:GetScript('OnEnter')(__d)")
        self.assertGreaterEqual(len(self.text()), 3)
        self.assertIn("Open a chapter", self.text()[-1])
        self.w.run("__was = ns.ChronLedger.state.circle __d:GetScript('OnClick')(__d)")
        self.assertTrue(self.w.eval("ns.ChronLedger.state.circle == __was"))


if __name__ == "__main__":
    unittest.main()
