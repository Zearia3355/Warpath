#!/usr/bin/env python3
"""/rolls for an item someone hands out, in Who Rolled What (HudRolls.lua,
"Called items"). Chat lines are built from the client's own strings.

    python tools/harness/test_rollcalls.py
"""
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402
from test_log import serialise  # noqa: E402

SETUP = r'''
BLADE = "|cnIQ3:|Hitem:13964::::::::60:1484::1:::::::|h[Witchblade]|h|r"
RUNE = "|cnIQ2:|Hitem:20520::::::::60:1484:::::::::|h[Dark Rune]|h|r"
R = {   -- raid1 leads, raid2 assists, raid3 is you
    { "Carl", "Brutanaluski", "PALADIN" }, { "Speen", "Spunt", "PALADIN" }, { "Lethality", "Starunner", "DRUID" },
    { "Sarah", "Park", "MAGE" }, { "Sarah", "Lee", "PRIEST" }, { "Dub", "Shammy", "SHAMAN" },
}
METHOD, ML = 2, 1
local function M(u) if u == "player" then return R[3] end return R[tonumber(tostring(u):match("^raid(%d+)$"))] end
IsInGroup = function() return true end
IsInRaid = function() return true end
IsInInstance = function() return KIND ~= "none", KIND end
KIND = "raid"
GetInstanceInfo = function() return "Hyjal", KIND, 1, "Normal", 40, 0, false, 534 end
UnitExists = function(u) return M(u) ~= nil end
UnitName = function(u) local m = M(u) if m then return m[1], m[2] end end
ns.FullName = function(u) local m = M(u) return m and m[1] .. "-" .. m[2] end
UnitClass = function(u) local m = M(u) if m then return m[3], m[3] end end
UnitIsUnit = function(a, b) return M(a) ~= nil and M(a) == M(b) end
UnitIsGroupLeader = function(u) return M(u) == R[1] end
UnitIsGroupAssistant = function(u) return M(u) == R[2] end
C_PartyInfo = C_PartyInfo or {}
C_PartyInfo.GetLootMethod = function() if METHOD == 2 then return 2, nil, ML end return METHOD end
ns.HudRolls._Reset()
ns.cfg.raidRolls = "auto"
function S() return ns.HudRolls.Sessions() end
function Row(name) return S()[1].players[name:lower()] end
function Rolled(name, n, top) return RANDOM_ROLL_RESULT:format(name, n, 1, top or 100) end
function Drawn()   -- the window's rows, top to bottom
    local out = {}
    local function Walk(f)
        for _, c in ipairs({ f:GetChildren() }) do
            if c.who and c.choice and c:IsShown() then
                out[#out + 1] = { select(5, c:GetPoint(1)) or 0, c.choice:GetText() .. " " .. c.who:GetText() .. " " .. c.roll:GetText() }
            end
            Walk(c)
        end
    end
    Walk(WarpathRollsHUD)
    table.sort(out, function(a, b) return a[1] > b[1] end)
    for i, r in ipairs(out) do out[i] = r[2] end
    return table.concat(out, "; ")
end
'''


class CalledItems(unittest.TestCase):
    def setUp(self):
        self.w = Wow(player={"name": "Lethality", "realm": "Starunner"})
        self.w.login(settle=5)
        self.w.run(SETUP)

    def say(self, text, who="Carl Brutanaluski", event="CHAT_MSG_RAID_WARNING"):
        self.w.fire(event, self.w.eval(text), who)

    def roll(self, name, n, top=100):
        self.w.fire("CHAT_MSG_SYSTEM", self.w.eval(f"Rolled('{name}', {n}, {top})"))

    def got(self, name, link="BLADE"):
        self.w.fire("CHAT_MSG_LOOT", self.w.eval(f"LOOT_ITEM:format('{name}', {link})"))

    def n(self):
        return self.w.eval("#S()")

    def rows(self):
        return self.w.eval("Drawn()")

    def winner(self):
        return self.w.eval("S()[1].winner")

    def test_called_rolled_and_handed_out(self):
        self.say("BLADE .. ' MS 100, OS 99'")
        self.assertEqual(self.n(), 0, "a link alone shows nothing")
        self.assertFalse(self.w.eval("ns.HudRolls.IsShown()"))
        self.roll("Sarah Park", 83)
        self.assertTrue(self.w.eval("ns.HudRolls.IsShown()"), "the first roll opens it")
        self.roll("Speen Spunt", 96, 99)
        self.roll("Lethality Starunner", 71)
        self.roll("Sarah Park", 100)
        self.assertEqual(self.rows(), "1-100 Sarah Park 83; 1-100 Lethality Starunner 71; 1-99 Speen Spunt 96",
                         "1-100 first; a second roll doesn't count")
        self.assertIsNone(self.winner(), "the highest roll isn't called the winner")
        self.assertEqual(self.w.eval("ns.HudRolls.ActiveCount()"), 1)
        self.got("Lethality Starunner")
        self.assertEqual(self.winner(), "Lethality Starunner", "whoever the game says got it, not the highest")
        self.assertEqual(self.w.eval("ns.HudRolls.ActiveCount()"), 0)
        self.roll("Dub Shammy", 99)
        self.assertEqual(self.w.eval("Row('Dub Shammy')"), None, "it's over once handed out")

    CALLS = "(function() local o = {} for _, c in ipairs(%s or {}) do o[#o + 1] = table.concat({ c.item:match('%%[(.-)%%]'), c.boss or '-', c.winner or '-', c.roll or '-', c.n, c.all[1] }, '/') end return table.concat(o, ' ') end)()"

    def test_the_night_keeps_them_apart_from_the_loot_and_the_counts(self):
        """Joe's Onyxia night: 35 rolls for the head, gone from the save by the next run."""
        self.w.fire("ZONE_CHANGED_NEW_AREA")
        self.assertEqual(self.w.eval("ns.db.run and ns.db.run.id"), 534)
        self.w.fire("ENCOUNTER_START", 618, "Rage Winterchill", 1, 40)
        self.w.advance(60)
        self.w.fire("ENCOUNTER_END", 618, "Rage Winterchill", 1, 40, 1)
        self.say("BLADE")
        self.roll("Speen Spunt", 96, 99)
        self.roll("Lethality Starunner", 71)
        self.assertEqual(self.w.eval(self.CALLS % "ns.db.run.calls"), "Witchblade/Rage Winterchill/-/71/2/Lethality Starunner;DRUID;71;100;")
        self.roll("Sarah Park", 83)
        self.got("Lethality Starunner")
        self.w.advance(5)
        self.w.run("METHOD = 3")
        self.say("RUNE")
        self.roll("Sarah Lee", 12)
        want = "Witchblade/Rage Winterchill/Lethality Starunner/71/3/Lethality Starunner;DRUID;71;100; " \
               "Dark Rune/Rage Winterchill/-/-/1/Sarah Lee;PRIEST;12;100;"
        self.assertEqual(self.w.eval(self.CALLS % "ns.db.run.calls"), want, "one entry an item, however often it's written")
        self.assertTrue(self.w.eval("ns.db.run.calls[1].me"))
        self.assertIsNone(self.w.eval("ns.db.run.drops"))
        self.assertEqual(self.w.eval("ns.Deeds.Rec().rolls.need.n + ns.Deeds.Rec().rolls.greed.n"), 0)
        self.assertIsNone(self.w.eval("next(ns.Deeds.Rec().rolls.months or {})"))
        # out of the raid: the night has them, and the window's clearing doesn't touch them
        self.w.run("KIND = 'none'")
        self.w.fire("ZONE_CHANGED_NEW_AREA")
        self.w.advance(3600)
        self.w.run("ns.HudRolls._Reset()")
        self.assertIsNone(self.w.eval("ns.db.run"))
        self.assertEqual(self.w.eval(self.CALLS % "ns.Deeds.Rec().raids[534].log[1].calls"), want)
        self.assertEqual(self.w.eval(self.CALLS % "ns.Deeds.View(ns.Deeds.Rec()).dg[534].log[1].calls"), want)

    def night(self):
        self.w.fire("ZONE_CHANGED_NEW_AREA")
        self.w.fire("ENCOUNTER_START", 618, "Rage Winterchill", 1, 40)
        self.w.advance(60)
        self.w.fire("ENCOUNTER_END", 618, "Rage Winterchill", 1, 40, 1)

    def given(self):
        return self.w.eval("(function() local o = {} for _, c in ipairs(ns.db.run.calls or {}) do o[#o + 1] = table.concat({ c.item:match('%[(.-)%]'), c.boss or '-', c.winner or '-', c.n, tostring(c.me) }, '/') end return table.concat(o, ' ') end)()")

    def test_handed_out_without_a_roll_is_kept_too(self):
        """Joe, Dec 31: the raid's Loot tab should fill on master loot."""
        self.w.run("GetLootThreshold = function() return 3 end")
        self.night()
        self.got("Dub Shammy", "RUNE")                       # under the threshold: ordinary loot
        self.assertEqual(self.given(), "")
        self.got("Dub Shammy")
        self.w.fire("CHAT_MSG_LOOT", self.w.eval("LOOT_ITEM_SELF:format(BLADE)"))
        self.assertEqual(self.given(), "Witchblade/Rage Winterchill/Dub Shammy/0/nil Witchblade/Rage Winterchill/Lethality Starunner/0/true")
        self.assertEqual(self.n(), 0, "and nothing in the window")
        self.w.advance(1200)
        self.got("Sarah Lee")
        self.assertIn("Witchblade/-/Sarah Lee/0/nil", self.given(), "trash, long after the boss")

    def test_the_master_looter_taking_it_says_nothing_yet(self):
        self.night()
        self.got("Carl Brutanaluski")
        self.assertEqual(self.given(), "Witchblade/Rage Winterchill/-/0/nil")
        self.w.advance(5)
        self.say("BLADE")
        self.roll("Sarah Park", 83)
        self.assertEqual(self.given(), "Witchblade/Rage Winterchill/-/1/nil", "one item, now rolled for")

    def test_group_loot_and_badges_are_not_hand_outs(self):
        self.w.run("METHOD = 3")
        self.night()
        self.got("Dub Shammy")
        self.assertEqual(self.given(), "", "group loot has its own record")
        self.w.run("METHOD = 2")
        for i in range(12):
            self.got("Sarah Park")
            self.w.advance(1)
        self.assertEqual(self.w.eval("#ns.db.run.calls"), 6)
        self.assertEqual(self.w.eval("#ns.ChronDungeons.Loot(ns.db.run)"), 0, "everybody's: not on the page")

    def test_no_run_nothing_kept(self):
        self.w.run("KIND = 'none' ns.db.run = nil")
        self.w.fire("ZONE_CHANGED_NEW_AREA")
        self.assertIsNone(self.w.eval("(function() ns.Deeds.OnCall({ t = 1, item = BLADE, all = {}, n = 1 }) return ns.db.run end)()"))

    def test_you_get_it(self):
        self.say("BLADE")
        self.roll("Lethality Starunner", 71)
        self.w.fire("CHAT_MSG_LOOT", self.w.eval("LOOT_ITEM_SELF:format(BLADE)"))
        self.assertEqual(self.winner(), "Lethality Starunner")

    def test_casual_rolls_and_links_do_nothing(self):
        self.roll("Sarah Park", 83)                                   # nothing called
        self.say("BLADE", who="Dub Shammy", event="CHAT_MSG_RAID")    # neither leads nor hands out loot
        self.roll("Sarah Park", 83)
        self.say("BLADE .. RUNE")                                     # a list of what dropped
        self.roll("Sarah Park", 83)
        self.say("'who needs a summon?'")
        self.roll("Sarah Park", 83)
        self.assertEqual(self.n(), 0)
        self.say("BLADE")
        self.roll("Passer By", 99)                                    # not in the group
        self.w.fire("CHAT_MSG_SYSTEM", self.w.eval("RANDOM_ROLL_RESULT:format('Sarah Park', 50, 50, 60)"))
        self.assertEqual(self.n(), 0)
        self.w.advance(61)
        self.roll("Sarah Park", 83)
        self.assertEqual(self.n(), 0, "a minute later the call has lapsed")

    def test_who_may_call(self):
        for who, event in (("Speen Spunt", "CHAT_MSG_RAID"), ("Carl Brutanaluski", "CHAT_MSG_RAID_LEADER")):
            self.w.run("ns.HudRolls._Reset()")
            self.say("BLADE", who=who, event=event)
            self.roll("Dub Shammy", 5)
            self.assertEqual(self.n(), 1, who)
        self.w.run("ns.HudRolls._Reset() ML = 6")
        self.say("BLADE", who="Dub Shammy", event="CHAT_MSG_RAID")
        self.roll("Sarah Park", 5)
        self.assertEqual(self.n(), 1, "the master looter may")
        self.w.run("ns.HudRolls._Reset() METHOD = 3")
        self.say("BLADE", who="Dub Shammy", event="CHAT_MSG_RAID")
        self.roll("Sarah Park", 5)
        self.assertEqual(self.n(), 0, "off master loot, not")

    def test_group_loot_names_no_winner(self):
        self.w.run("METHOD = 3")
        self.say("RUNE")
        self.roll("Sarah Park", 83)
        self.got("Sarah Park", "RUNE")     # another copy, off a corpse
        self.assertIsNone(self.winner())
        self.w.advance(61)
        self.assertEqual(self.w.eval("ns.HudRolls.ActiveCount()"), 0, "quiet for a minute: closed")
        self.assertIsNone(self.winner())

    def test_master_looter_taking_it_to_trade_is_no_winner(self):
        self.say("BLADE")
        self.roll("Sarah Park", 83)
        self.roll("Carl Brutanaluski", 12)
        self.got("Carl Brutanaluski")
        self.assertIsNone(self.winner())
        self.got("Dub Shammy")             # never rolled: another copy, or a mistake
        self.assertIsNone(self.winner())
        self.got("Sarah Park")
        self.assertEqual(self.winner(), "Sarah Park")

    def test_tie(self):
        self.say("BLADE")
        for name, n in (("Sarah Park", 83), ("Lethality Starunner", 83), ("Dub Shammy", 24)):
            self.roll(name, n)
        self.assertEqual(self.w.eval("S()[1].tie"), 83)
        self.roll("Dub Shammy", 99)
        self.assertEqual(self.w.eval("Row('Dub Shammy').roll"), 24, "only the tied roll again")
        self.roll("Sarah Park", 41)
        self.roll("Sarah Park", 90)        # has rolled the tie off already
        self.assertEqual(self.w.eval("S()[1].tie"), 83, "still waiting for the other")
        self.roll("Lethality Starunner", 41)
        self.assertEqual(self.w.eval("S()[1].tie"), 83, "tied again")
        self.roll("Sarah Park", 7)
        self.roll("Lethality Starunner", 8)
        self.assertIsNone(self.w.eval("S()[1].tie"))
        self.assertEqual(self.rows(), "83 tie Lethality Starunner 8; 83 tie Sarah Park 7; 1-100 Dub Shammy 24")

    def test_same_first_name(self):
        self.say("BLADE")
        self.roll("Sarah Park", 10)
        self.roll("Sarah Lee", 20)
        self.assertEqual(self.rows(), "1-100 Sarah Lee 20; 1-100 Sarah Park 10")
        self.roll("Sarah", 99)
        self.assertEqual(self.rows(), "1-100 Sarah Lee 20; 1-100 Sarah Park 10", "which Sarah? nobody's")

    def test_next_item_ends_the_last(self):
        self.say("BLADE")
        self.roll("Sarah Park", 10)
        self.say("'last call ' .. BLADE")
        self.roll("Dub Shammy", 20)
        self.assertEqual(self.n(), 1, "the same item again goes on")
        self.say("RUNE")
        self.assertEqual(self.w.eval("ns.HudRolls.ActiveCount()"), 0)
        self.roll("Sarah Park", 30)
        self.assertEqual(self.n(), 2)
        self.got("Sarah Park")             # the first one, handed out late
        self.assertEqual(self.w.eval("S()[2].winner"), "Sarah Park")
        self.assertIsNone(self.winner())

    def test_need_greed_stays_apart(self):
        self.say("BLADE")
        self.roll("Sarah Park", 10)
        self.w.run("""ns.HudRolls._IngestDrop(534, 1, { itemHyperlink = BLADE,
            rollInfos = { { playerName = 'Dub Shammy', playerClass = 'SHAMAN', state = 0 } } })""")
        self.assertEqual(self.n(), 2)
        self.assertIsNone(self.w.eval("S()[2].players.dub"))

    def test_reload_mid_roll(self):
        self.say("BLADE")
        self.roll("Sarah Park", 83)
        self.roll("Speen Spunt", 90, 99)
        self.roll("Dub Shammy", 83)
        saved = self.w.eval("ns.db.rollSessions")
        self.assertTrue(saved[1]["called"])
        self.assertEqual(saved[1]["tie"], 83)
        self.assertEqual(saved[1]["players"]["speen spunt"]["top"], 99)
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "Warpath.lua"
            f.write_text("WarpathDB = " + serialise(self.w, "WarpathDB")[0], encoding="utf-8")
            self.w = Wow(player={"name": "Lethality"}, saved=f)
        self.w.H.now = self.w.H.now + 20
        self.w.login(settle=5)
        self.w.run(SETUP.replace("ns.HudRolls._Reset()", ""))
        self.assertEqual(self.w.eval("S()[1].tie"), 83)
        self.roll("Dub Shammy", 5)
        self.roll("Sarah Park", 6)
        self.assertEqual(self.n(), 1)
        self.assertEqual(self.rows(), "83 tie Sarah Park 6; 83 tie Dub Shammy 5; 1-99 Speen Spunt 90")

    def test_battlegrounds(self):
        self.w.run("KIND = 'pvp'")
        self.say("BLADE")
        self.roll("Sarah Park", 10)
        self.assertEqual(self.n(), 0)

    def test_hidden_lines(self):
        """In chat lockdown the text is a hidden value: nothing heard, no error."""
        w = Wow(player={"name": "Lethality"})
        w.run("""SECRET = setmetatable({}, { __index = function() error('read a hidden value') end })
            issecretvalue = function(v) return rawequal(v, SECRET) end
            local t = type type = function(v) return rawequal(v, SECRET) and 'string' or t(v) end""")
        w.login(settle=5)
        w.run(SETUP)
        w.run("local p = pcall ERRS = {} pcall = function(f, ...) local r = { p(f, ...) } if not r[1] then ERRS[#ERRS + 1] = tostring(r[2]) end return unpack(r, 1, 9) end")
        sec = w.lua.globals()["SECRET"]
        for ev in ("CHAT_MSG_RAID_WARNING", "CHAT_MSG_RAID", "CHAT_MSG_SYSTEM"):
            w.fire(ev, sec, sec)
        w.fire("CHAT_MSG_RAID_WARNING", w.eval("BLADE"), sec)
        w.fire("CHAT_MSG_RAID_WARNING", w.eval("BLADE"), "Carl Brutanaluski")
        w.fire("CHAT_MSG_SYSTEM", sec, sec)
        self.assertEqual(w.eval("#S()"), 0)
        self.assertEqual(w.eval("table.concat(ERRS, ' / ')"), "")


if __name__ == "__main__":
    unittest.main()
