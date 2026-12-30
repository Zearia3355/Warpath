#!/usr/bin/env python3
"""Rares in a dungeon (HudRares.lua): the star on the nameplate and the silver overlay.

    python tools/harness/test_rares.py
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402

SETUP = """
IsInInstance = function() return true, 'party' end
GetInstanceInfo = function() return 'Blackrock Spire', 'party', 1, 'Normal', 5, 0, false, 229 end
ns.S.inInstance = true
U, P = {}, {}
-- a value the client hides: any use but drawing it is an error
local function boom() error('touched a hidden value') end
HIDDEN = newproxy(true)
do local m = getmetatable(HIDDEN) for _, k in ipairs({ '__concat', '__lt', '__le', '__len', '__index', '__call', '__add' }) do m[k] = boom end end
issecretvalue = function(v) return v == HIDDEN end
UnitExists = function(u) return U[u] ~= nil end
UnitName = function(u) return U[u] and U[u].name end
UnitClassification = function(u) return U[u] and U[u].rank or 'normal' end
UnitLevel = function(u) return U[u] and U[u].lv or 0 end
UnitCreatureType = function(u) return U[u] and U[u].kind or 'Humanoid' end
UnitIsDead = function(u) return U[u] and U[u].dead or false end
UnitIsPlayer = function() return false end
UnitPlayerControlled = function() return false end
UnitIsFriend = function() return false end
C_NamePlate.GetNamePlateForUnit = function(u) return P[u] end
C_NamePlate.GetNamePlates = function() local t = {} for _, p in pairs(P) do t[#t + 1] = p end return t end
function SEE(u, name, rank, lv)
    U[u] = { name = name, rank = rank or 'rareelite', lv = lv or 59 }
    PLATE = PLATE or {}
    P[u] = PLATE[u] or CreateFrame('Frame', nil, UIParent)
    PLATE[u] = P[u]
    -- the stub answers any unset field with a method; the client answers nil
    P[u].WarpathGrudgeMark = rawget(P[u], 'WarpathGrudgeMark') or false
    P[u].WarpathRareMark = rawget(P[u], 'WarpathRareMark') or false
    P[u].namePlateUnitToken = u
    __H.Fire('NAME_PLATE_UNIT_ADDED', u)
end
function LOSE(u) __H.Fire('NAME_PLATE_UNIT_REMOVED', u) U[u], P[u] = nil, nil end
function STAR(u) local m = PLATE[u] and PLATE[u].WarpathRareMark return m and m:IsShown() or false end
function RED() return WarpathDungeonHUD.__backdropBorder[1] end
"""


class Rares(unittest.TestCase):
    def setUp(self):
        self.a = Wow()
        self.a.login()
        self.a.run(SETUP)
        self.a.fire("PLAYER_ENTERING_WORLD")
        self.a.advance(1)

    def tearDown(self):
        self.assertEqual([str(e) for e in self.a.H.errors.values()] if self.a.H.errors else [], [])

    def ev(self, code):
        return self.a.eval(code)

    def titled(self):
        return self.ev("WarpathDungeonHUD.rareText and WarpathDungeonHUD.rareText:IsShown() and WarpathDungeonHUD.rareText:GetText() or nil")

    def test_star_and_title_then_back(self):
        self.a.run("SEE('nameplate1', 'Jed Runewatcher')")
        self.assertTrue(self.ev("STAR('nameplate1')"))
        self.assertIn("Jed Runewatcher", self.titled())
        self.assertTrue(self.ev("WarpathDungeonHUD.rareStar:IsShown()"))
        self.assertEqual(self.ev("WarpathDungeonHUD.title:GetAlpha()"), 0)
        self.a.advance(3)
        self.assertLess(self.ev("RED()"), 0.9, "silver while it's named")
        self.a.advance(4)
        self.assertIsNone(self.titled())
        self.assertEqual(self.ev("WarpathDungeonHUD.title:GetAlpha()"), 1)
        self.assertAlmostEqual(self.ev("RED()"), 1.0)
        self.assertTrue(self.ev("STAR('nameplate1')"), "the star stays")

    def test_star_goes_when_it_dies_and_on_a_reused_plate(self):
        self.a.run("SEE('nameplate1', 'Jed Runewatcher') U.nameplate1.dead = true")
        self.a.advance(1)
        self.assertFalse(self.ev("STAR('nameplate1')"))
        self.a.run("SEE('nameplate2', 'Crystal Fang') LOSE('nameplate2') SEE('nameplate2', 'Spire Spider', 'elite')")
        self.assertFalse(self.ev("STAR('nameplate2')"))

    def test_only_rares_only_in_dungeons_only_when_on(self):
        self.a.run("SEE('nameplate1', 'Blackhand Veteran', 'elite')")
        self.assertFalse(self.ev("STAR('nameplate1')"))
        self.assertIsNone(self.titled())
        self.a.run("ns.HudRares.Set(false) SEE('nameplate2', 'Jed Runewatcher')")
        self.assertFalse(self.ev("STAR('nameplate2')"))
        self.a.run("ns.HudRares.Set(true)")
        self.assertTrue(self.ev("STAR('nameplate2')"), "turned on with one in view")
        for where in ("false, 'none'", "true, 'raid'", "true, 'pvp'"):
            self.a.run(f"ns.HudRares.Reset() IsInInstance = function() return {where} end SEE('nameplate3', 'Mirelow', 'rare')")
            self.assertFalse(self.ev("STAR('nameplate3')"), where)

    def test_same_rare_is_named_once(self):
        self.a.run("SEE('nameplate1', 'Jed Runewatcher')")
        self.a.advance(7)
        self.a.run("LOSE('nameplate1')")
        self.a.advance(30)
        self.a.run("SEE('nameplate4', 'Jed Runewatcher')")
        self.assertTrue(self.ev("STAR('nameplate4')"))
        self.assertIsNone(self.titled())
        self.a.advance(200)
        self.a.run("U.target = U.nameplate4")
        self.a.fire("PLAYER_TARGET_CHANGED")
        self.assertIsNone(self.titled(), "in view all along")
        self.a.run("LOSE('nameplate4')")
        self.a.advance(130)
        self.a.run("SEE('nameplate1', 'Jed Runewatcher')")
        self.assertIn("Jed", self.titled())

    def test_two_at_once_take_turns(self):
        self.a.run("SEE('nameplate1', 'Spirestone Battle Lord', nil, 58) SEE('nameplate2', 'Spirestone Lord Magus', nil, 58)")
        self.assertIn("Battle Lord", self.titled())
        self.a.advance(6.5)
        self.assertIn("Lord Magus", self.titled())
        self.a.advance(7)
        self.assertIsNone(self.titled())

    def test_hidden_names_are_drawn_never_read(self):
        # the font string must take it as it is, and never be measured or read back
        self.a.run("""
            WarpathDungeonHUD:Show()
            SEE('nameplate1', HIDDEN)""")
        self.assertTrue(self.ev("STAR('nameplate1')"))
        self.assertTrue(self.ev("WarpathDungeonHUD.rareText:IsShown()"))
        self.assertTrue(self.ev("tostring(WarpathDungeonHUD.rareText:GetText()) == tostring(HIDDEN)"))
        self.a.run("SEE('nameplate2', HIDDEN)")          # a second one, same level and type
        self.a.advance(6.5)
        self.assertTrue(self.ev("WarpathDungeonHUD.rareText:IsShown()"), "the second gets its turn")
        self.a.advance(7)
        self.assertFalse(self.ev("WarpathDungeonHUD.rareText:IsShown()"))

    def test_hidden_rank_is_not_a_rare(self):
        self.a.run("SEE('nameplate1', HIDDEN, HIDDEN)")
        self.assertFalse(self.ev("STAR('nameplate1')"))

    def test_boss_pull_edge_comes_back_amber(self):
        self.a.fire("ENCOUNTER_START", 1, "Rend Blackhand")
        self.a.run("SEE('nameplate1', 'Jed Runewatcher')")
        self.a.advance(3)
        self.assertLess(self.ev("RED()"), 0.9)
        self.a.advance(5)
        self.assertAlmostEqual(self.ev("WarpathDungeonHUD.__backdropBorder[2]"), 0.78, places=2)

    def test_collapsed_strip(self):
        self.a.run("ns.Boxes.SetCollapsed('party', true) ns.HudInstance.Refresh() SEE('nameplate1', 'Jed Runewatcher')")
        self.assertIn("Jed", self.titled())
        self.assertFalse(self.ev("WarpathDungeonHUD.compactClockBtn:IsShown()"))
        self.a.advance(7)
        self.assertTrue(self.ev("WarpathDungeonHUD.compactClockBtn:IsShown()"))

    def test_leaving_clears_it(self):
        self.a.run("SEE('nameplate1', 'Jed Runewatcher')")
        self.a.fire("PLAYER_ENTERING_WORLD")
        self.a.advance(1)
        self.assertFalse(self.ev("STAR('nameplate1')"))
        self.assertIsNone(self.titled())

    def test_ragglesnout_by_id(self):
        self.a.run("""UnitGUID = function(u) return U[u] and U[u].guid end
            U.target = { name = 'Ragglesnout', rank = 'elite', lv = 40, guid = 'Creature-0-1-129-7-7354-00001A2B3C' }""")
        self.a.fire("PLAYER_TARGET_CHANGED")
        self.assertIn("Ragglesnout", self.titled())

    def test_menu_switch(self):
        self.a.run("ns.HudRares.Set(not ns.HudRares.On())")
        self.assertFalse(self.ev("ns.cfg.dgRares"))


if __name__ == "__main__":
    unittest.main()
