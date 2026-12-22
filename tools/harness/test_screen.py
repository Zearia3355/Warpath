#!/usr/bin/env python3
"""How much Warpath keeps on screen (3.10.6, Screen.lua): the realm's kind,
the war table that counts quests and creatures, the three choices, the setup
card, and the mug counter that stays or comes and goes.

    python tools/harness/test_screen.py
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402

RULES = """Enum = Enum or {} Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
C_GameRules = { IsGameRuleActive = function(r) return (%s)[r] or false end }"""


def boot(rules=None, new=False, auto=True):
    w = Wow()
    if rules is not None:
        w.run(RULES % rules)
    if auto:
        w.run("ns.Tour.AUTO = true")
    w.login()
    if not new:
        w.run("ns.gdb.setup = nil ns.gdb.tour = { seen = '3.10.5' }")
    w.advance(1)
    return w


def step(w, secs, *frames):
    """Time passes: timers, the boxes' slides, and each frame's own OnUpdate."""
    for _ in range(round(secs / 0.05)):
        w.advance(0.05)
        w.run("if ns.Boxes.driver and ns.Boxes.driver:IsShown() then ns.Boxes.SlideStep(0.05) end")
        for f in frames:
            w.run(f"local f = {f} local fn = f and f:IsShown() and f:GetScript('OnUpdate') if fn then fn(f, 0.05) end")


FLY = ("WarpathMugFly", "WarpathMugArrive")


def text(w, i):
    return w.eval(f"(ns.S.hud.rows[{i}]:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''))")


class Realm(unittest.TestCase):
    def test_the_games_rules_say_which_realm(self):
        for rules, want in (("{ [1] = true }", "pvp"), ("{ [1] = true, [2] = true }", "pvp"), ("{}", "pve"),
                            ("{ [2] = true }", "pve"), ("{ [3] = true }", "pve")):
            self.assertEqual(boot(rules).eval("ns.Screen.Ruleset()"), want, rules)

    def test_a_client_that_doesnt_say_keeps_kills_and_deaths(self):
        w = boot()
        self.assertIsNone(w.eval("ns.Screen.Ruleset()"))
        self.assertFalse(w.eval("ns.Screen.PveTable()"))
        self.assertIn("Kills", text(w, 2))


class PveTable(unittest.TestCase):
    def setUp(self):
        self.w = boot("{}")
        self.w.run("""local m = C_Map.GetBestMapForUnit('player')
            ns.db.campaign.pve = { quests = 9, mobs = 214, gold = 0, runs = 0, lvls = 0 }
            ns.db.zstat[m] = { quests = 30, mobs = 446, lvls = 2, runs = 0, gold = 12345 }
            ns.db.campaign.start = time() - 7800 ns.session.yards = 14.2 * 1760 ns.UpdateHUD()""")

    def test_it_counts_quests_and_creatures(self):
        w = self.w
        self.assertEqual(text(w, 2), "Quests 9   Creatures 214")
        self.assertEqual(text(w, 3), "14.2 miles   2h 10m")
        self.assertEqual(text(w, 5), "Quests 30   Creatures 446")
        for part in ("rows[6]", "rows[7]", "grudgeBtn", "nearRow", "stand[1]"):
            self.assertFalse(w.eval(f"ns.S.hud.{part}:IsShown()"), part)
        self.assertEqual(w.eval("ns.S.hud:GetHeight()"), 195 - 34)
        self.assertEqual(w.eval("__H.errors and #__H.errors or 0"), 0)

    def test_its_hovers_and_collapsed_bar(self):
        w = self.w
        w.run("ns.ZoneShareTip(ns.S.hud.zoneRow) ns.CampaignTip(ns.S.hud.campRow)")
        w.run("ns.Boxes.SetCollapsed('world', true) ns.UpdateHUD()")
        self.assertIn("214", w.eval("ns.S.hud.compact:GetText()"))
        self.assertEqual(w.eval("__H.errors and #__H.errors or 0"), 0)

    def test_the_menu_switches_it_and_your_height_keeps_its_room(self):
        w = self.w
        w.run("ns.Boxes.SetDims(ns.S.hud, 240, 200) ns.UpdateHUD() ns.Screen.SetTable('pvp')")
        self.assertIn("Kills", text(w, 2))
        self.assertTrue(w.eval("ns.S.hud.grudgeBtn:IsShown() and ns.S.hud.rows[7]:IsShown()"))
        self.assertEqual(w.eval("ns.S.hud:GetHeight()"), 234)
        self.assertEqual(w.eval("ns.db.tableKind"), "pvp")
        w.run("ns.Screen.SetTable('pve')")
        self.assertEqual(w.eval("ns.S.hud:GetHeight()"), 200)
        self.assertIsNone(w.eval("ns.db.tableKind"), "the realm's own kind isn't saved")

    def test_the_tour_walks_it_without_the_missing_parts(self):
        w = self.w
        w.run("ns.Tour.Start(true)")
        self.assertEqual(w.eval("ns.Tour.N"), 10)
        for _ in range(12):
            w.run("ns.Tour.Next(true)")
            w.advance(1)
        self.assertFalse(w.eval("ns.Tour.Active()"))
        w.run("ns.Screen.SetTable('pvp') ns.Tour.Start(true)")
        self.assertEqual(w.eval("ns.Tour.N"), 12)
        self.assertEqual(w.eval("__H.errors and #__H.errors or 0"), 0)


class Choices(unittest.TestCase):
    def test_each_choice_sets_its_switches(self):
        w = boot()
        c = lambda k: w.eval(f"ns.cfg.{k}")  # noqa: E731
        w.run("ns.cfg.worldRolls = 'on'")
        self.assertEqual(w.eval("ns.Screen.Mode()"), "all")
        w.run("ns.Screen.Set('small')")
        self.assertEqual((c("hudShown"), c("mugStay"), c("dgHud"), c("announce")), (False, True, True, True))
        self.assertEqual(w.eval("ns.Screen.Mode()"), "small")
        w.run("ns.Screen.Set('none') ns.Screen.Set('none')")
        self.assertEqual((c("hudShown"), c("mugStay"), c("dgHud"), c("bgHud"), c("announce"), c("worldRolls")),
                         (False, False, False, False, False, "off"))
        self.assertEqual(w.eval("ns.Screen.Mode()"), "none")
        w.run("ns.Screen.Set('all')")
        self.assertEqual((c("hudShown"), c("announce"), c("worldRolls"), c("askBox")), (True, True, "on", None),
                         "what you had before comes back")
        self.assertTrue(w.eval("ns.S.hud:IsShown()"))
        w.run("ns.cfg.dgHud = false")
        self.assertIsNone(w.eval("ns.Screen.Mode()"), "a mix of your own lights no choice")
        self.assertEqual(w.eval("__H.errors and #__H.errors or 0"), 0)

    def test_an_ally_request_waits_on_its_page(self):
        w = boot()
        w.run("""ns.Allies.List = function() return { { st = 'req', main = 'x', at = time(), chars = { x = { n = 'Bo', k = 'MAGE', l = 20 } } } } end
            ns.Screen.Set('none') ns.AllyAskRefresh()""")
        self.assertFalse(w.eval("WarpathAllyAsk:IsShown()"))
        w.run("ns.cfg.hudShown = true ns.S.hud:Show() ns.AllyAskRefresh()")
        self.assertTrue(w.eval("WarpathAllyAsk:IsShown()"), "with the table back on, it shows")


class Card(unittest.TestCase):
    def test_a_new_install_is_asked_once_and_then_toured(self):
        w = boot(new=True)
        self.assertEqual(w.eval("ns.gdb.setup"), "due")
        w.run("ns.Tour.Maybe()")
        self.assertTrue(w.eval("ns.Screen.Shown()"))
        self.assertFalse(w.eval("ns.Tour.Active()"), "one card at a time")
        w.run("WarpathScreenCard.btn.all:GetScript('OnClick')()")
        self.assertFalse(w.eval("ns.Screen.Shown()"))
        self.assertTrue(w.eval("ns.Tour.Active()"))
        self.assertEqual(w.eval("ns.gdb.setup.how"), "all")
        self.assertEqual(w.eval("__H.errors and #__H.errors or 0"), 0)

    def test_nothing_skips_the_tour_and_clears_the_screen(self):
        w = boot(new=True)
        w.run("ns.Tour.Maybe() WarpathScreenCard.btn.none:GetScript('OnClick')()")
        self.assertFalse(w.eval("ns.Tour.Active() or ns.Screen.Shown() or ns.S.hud:IsShown()"))
        w.run("ns.Tour.Maybe()")
        self.assertFalse(w.eval("ns.Tour.Active() or ns.Screen.Shown()"), "asked once")

    def test_a_fight_puts_it_away_and_it_comes_back(self):
        w = boot(new=True)
        w.run("ns.Tour.Maybe() ns.Tour.events:GetScript('OnEvent')(ns.Tour.events, 'PLAYER_REGEN_DISABLED')")
        self.assertFalse(w.eval("ns.Screen.Shown()"))
        w.run("ns.Tour.Maybe()")
        self.assertTrue(w.eval("ns.Screen.Shown()"))

    def test_a_player_who_had_warpath_is_never_asked(self):
        w = boot()
        w.run("ns.Tour.Maybe()")
        self.assertFalse(w.eval("ns.Screen.Shown()"))
        w.run("ns.Dispatch('screen')")
        self.assertTrue(w.eval("ns.Screen.Shown()"), "/warpath screen")

    def test_its_words_fit(self):
        w = boot()
        w.run("ns.Screen.Show()")
        over = w.eval("""(function() local f = WarpathScreenCard for _, t in ipairs(f.texts) do
            if t[2] + t[1]:GetStringWidth() > f:GetWidth() - 8 then return t[1]:GetText() end end end)()""")
        self.assertIsNone(over)


class Counter(unittest.TestCase):
    MUG = "ns.Mugs.Total = function() return 7 end ns.Gesture.Arrive({ name = 'Maeva Thornfield', class = 'MAGE' }, 'for the run in Scholomance', false, 1, 'run', 'Scholomance')"
    UP = "WarpathMugCounter ~= nil and WarpathMugCounter:IsShown() or false"

    def test_nothing_slides_it_in_counts_the_mug_and_leaves(self):
        w = boot()
        w.run("ns.Boxes.SLIDE_T = 0.3 ns.Mugs.Total = function() return 6 end ns.Screen.Set('none')")
        self.assertFalse(w.eval(self.UP))
        w.run(self.MUG)
        self.assertTrue(w.eval(self.UP))
        self.assertEqual(w.eval("WarpathMugCounter.n:GetText()"), "6 mugs", "the mug is still in the air")
        step(w, 3, *FLY)
        self.assertEqual(w.eval("WarpathMugCounter.n:GetText()"), "7 mugs", "it landed")
        self.assertTrue(w.eval("WarpathMugArrive:IsShown()"))
        w.run("ns.Gesture.Leave(WarpathMugArrive)")
        step(w, 1, *FLY)
        self.assertFalse(w.eval("WarpathMugArrive:IsShown()"))
        self.assertTrue(w.eval(self.UP), "it lingers")
        step(w, 4, *FLY)
        self.assertFalse(w.eval(self.UP), "then it goes")
        self.assertEqual(w.eval("__H.errors and #__H.errors or 0"), 0)

    def test_small_keeps_it_up_even_with_no_mugs(self):
        w = boot()
        w.run("ns.Mugs.Total = function() return 0 end ns.Screen.Set('small')")
        w.advance(1)
        self.assertTrue(w.eval(self.UP))
        self.assertEqual(w.eval("WarpathMugCounter.n:GetText()"), "No mugs yet")
        w.run("ns.Screen.Set('all')")
        self.assertFalse(w.eval(self.UP), "the war table has its own")

    def test_an_offer_alone_doesnt_bring_it(self):
        w = boot()
        w.run("ns.Mugs.Total = function() return 6 end ns.Screen.Set('none') ns.Gesture.Offer({ name = 'Bo', class = 'MAGE' }, 'Good run with Bo', 1, 'run', 'x')")
        self.assertTrue(w.eval("WarpathMugOffer:IsShown()"))
        self.assertFalse(w.eval(self.UP))

    def test_the_card_opens_under_a_counter_you_moved(self):
        w = boot()
        w.run("ns.Screen.Set('small')")
        w.advance(1)
        w.run("ns.Boxes.Saved().WarpathMugCounter = { x = 600, y = 500 } ns.Boxes.Relayout() " + self.MUG)
        step(w, 1.2, *FLY)
        self.assertEqual(w.eval("select(2, WarpathMugArrive:GetPoint(1)) == WarpathMugCounter"), True)

    def test_a_click_raises_a_mug_to_your_target(self):
        w = boot()
        w.run("""ns.Screen.Set('small') got = nil
            ns.Gesture.Raise = function(who) got = who.name return true end
            ns.Mugs.Companion = function() return true end ns.Mugs.HasWarpath = function() return true end
            ns.Mugs.CanSendManual = function() return true end
            UnitExists = function() return true end UnitIsPlayer = function() return true end UnitIsUnit = function() return false end
            ns.FullName = function() return 'Bo Lind', 'Bo' end UnitClass = function() return 'Mage', 'MAGE' end""")
        w.advance(1)
        w.run("WarpathMugCounter:GetScript('OnMouseUp')(WarpathMugCounter, 'LeftButton')")
        self.assertIsNotNone(w.eval("got"))
        self.assertEqual(w.eval("__H.errors and #__H.errors or 0"), 0)


class Books(unittest.TestCase):
    def test_the_zone_row_opens_the_land_it_names(self):
        w = boot("{}")
        w.run("ns.S.hud.zoneRow:GetScript('OnMouseUp')(ns.S.hud.zoneRow, 'LeftButton')")
        self.assertEqual(w.eval("ns.ChronLedger.state.page .. ns.ChronLedger.state.lmode"), "5travels")
        w.run("ns.Screen.SetTable('pvp') ns.S.hud.zoneRow:GetScript('OnMouseUp')(ns.S.hud.zoneRow, 'LeftButton')")
        self.assertEqual(w.eval("ns.ChronLedger.state.page .. ns.ChronLedger.state.lmode"), "5war")
        self.assertEqual(w.eval("__H.errors and #__H.errors or 0"), 0)


if __name__ == "__main__":
    unittest.main()
