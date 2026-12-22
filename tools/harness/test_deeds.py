"""Deeds.lua: the PvE recorder (dungeon runs, bosses, rolls, gear, quests, levels, coin, creatures)."""
import sys, unittest
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import harness

def harness_H(w):
    return w.H

STUBS = r'''
local H = ...
COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience."
H.dg = nil
local base = GetInstanceInfo
GetInstanceInfo = function()
    if H.dg then return H.dg, "party", 1, "Normal", 5, 0, false, 289 end
    return base()
end
H.gear = {}
H.ilvl = {}
GetInventoryItemID = function(u, slot) return H.gear[slot] end
GetInventoryItemLink = function(u, slot) local id = H.gear[slot] return id and ("|cff1eff00|Hitem:" .. id .. "::|h[Item " .. id .. "]|h|r") end
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function(id) return id, "Armor", "Cloth", "INVTYPE_CHEST", 1, 4, 1 end   -- Forever: C_Item only
C_Item.GetDetailedItemLevelInfo = function(link) local id = tonumber(link:match("item:(%d+)")) return H.ilvl[id] or 50 end
C_Item.GetItemQualityByID = function(id) return 3 end
H.money = 100
GetMoney = function() return H.money end
C_QuestLog = C_QuestLog or {}
C_QuestLog.GetTitleForQuestID = function(id) return "Quest " .. id end
H.drops = {}
C_LootHistory = { GetSortedInfoForDrop = function(e, k) return H.drops[k] end }
H.party = {}
local baseName = UnitName
UnitName = function(u) local p = H.party[u] if p then return p end return baseName(u) end
INSTANCE_RESET_SUCCESS = "%s has been reset."
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
H.price = {}
GetItemInfo = function(link)
    local id = tonumber(tostring(link):match("item:(%d+)"))
    local p = id and H.price[id]
    if not p then return nil end
    return "Item " .. id, link, 2, 30, 0, "Armor", "Cloth", 1, "INVTYPE_CHEST", 0, p
end
'''
RESUME = 30 * 60
def link(i): return f"|cff1eff00|Hitem:{i}::|h[Item {i}]|h|r"



class Deeds(unittest.TestCase):
    def setUp(self):
        self.w = harness.Wow()
        self.w.lua.execute(STUBS, harness_H(self.w))
        self.w.login()
        self.H = self.w.H

    def ev(self, *a):
        self.w.fire(*a)

    def db(self, expr):
        return self.w.eval("ns.db." + expr)

    def rec(self, expr):
        return self.w.eval("ns.Deeds.Rec()." + expr)

    def enter(self, name="Scholomance"):
        self.H.dg = name
        self.ev("ZONE_CHANGED_NEW_AREA")

    def leave(self):
        self.H.dg = None
        self.ev("ZONE_CHANGED_NEW_AREA")

    def gone(self):
        # out of the door and not back: the run ends once the window closes
        self.leave()
        self.w.advance(RESUME + 60)

    def boss(self, name, ok=1):
        self.ev("ENCOUNTER_END", 2801, name, 1, 5, ok)

    def test_run_bosses_kills_and_mates(self):
        self.H.party["party1"] = "Morgrath"
        self.enter()
        for _ in range(3):
            self.ev("PARTY_KILL", "secret", "secret")
        self.ev("ENCOUNTER_END", 2801, "Darkmaster Gandling", 1, 5, 0)   # a wipe
        self.w.advance(1800)
        self.ev("ENCOUNTER_END", 2801, "Darkmaster Gandling", 1, 5, 1)
        self.ev("PLAYER_DEAD")
        self.w.advance(300)
        self.leave()                                     # the end boss is down: over at the door
        d = self.rec("dg[289]")
        self.assertEqual((d.runs, d.kills, d.deaths, d.name), (1, 3, 1, "Scholomance"))
        self.assertEqual(d.bosses["Darkmaster Gandling"], 1)
        self.assertTrue(1790 <= d.best <= 1830, d.best)
        self.assertEqual(self.rec("mates.Morgrath.n"), 1)
        kinds = [self.db(f"deeds[{i}].k") for i in range(1, self.w.eval("#ns.db.deeds") + 1)]
        self.assertEqual(kinds, ["run", "boss"])
        run = self.db("deeds[1]")
        self.assertEqual((run.kind, run.bosses, run.last, run.kills), ("run", 1, "Darkmaster Gandling", 3))
        self.assertIsNone(self.db("run"))
        self.assertEqual(self.rec("notes.fast.dg"), 289)
        self.assertEqual(self.rec("notes.hard.deaths"), 1)
        self.assertEqual(self.w.eval("ns.db.campaign.pve.runs"), 1)

    def test_no_boss_no_companions(self):
        self.H.party["party1"] = "Pug"
        self.enter()
        self.ev("PARTY_KILL", "secret", "secret")
        self.w.advance(1800)
        self.gone()
        self.assertEqual(self.rec("dg[289]").runs, 1)
        self.assertIsNone(self.w.eval("ns.Deeds.Rec().mates.Pug"))

    def test_short_visit_without_boss_is_a_peek(self):
        self.enter()
        self.w.advance(60)
        self.gone()
        self.assertEqual(self.rec("dg[289]").runs, 0)
        self.assertEqual(self.db("deeds[1]").kind, "peek")

    def test_logged_out_inside_ends_at_last_seen(self):
        self.enter()
        self.w.advance(600)
        seen = self.db("run.seen")
        self.H.now += 3 * 3600
        self.H.dg = None
        self.ev("PLAYER_ENTERING_WORLD", True, False)
        self.assertEqual(self.db("deeds[1]").stop, seen)

    def test_reload_inside_keeps_the_run(self):
        self.enter()
        t = self.db("run.t")
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.assertEqual(self.db("run.t"), t)
        self.assertEqual(self.w.eval("#ns.db.deeds"), 1)

    def test_wipes_kill_times_and_feats(self):
        self.enter()
        self.ev("ENCOUNTER_START", 2801, "Jandice Barov", 1, 5)
        self.ev("ENCOUNTER_END", 2801, "Jandice Barov", 1, 5, 0)        # a wipe
        self.ev("ENCOUNTER_START", 2801, "Jandice Barov", 1, 5)
        self.w.advance(90)
        self.ev("ENCOUNTER_END", 2801, "Jandice Barov", 1, 5, 1)
        for b in ("Lord Alexei Barov", "Lady Illucia Barov"):
            self.ev("ENCOUNTER_END", 2802, b, 1, 5, 1)
        self.w.advance(1800)
        self.gone()
        d = self.rec("dg[289]")
        self.assertEqual((d.wipes, d.bwipes["Jandice Barov"]), (1, 1))
        self.assertTrue(85 <= d.bfast["Jandice Barov"] <= 95, d.bfast["Jandice Barov"])
        self.assertEqual(d.feats.barov.n, 1)
        self.assertEqual(d.feats.untouched.n, 1)
        self.assertIsNone(d.feats.sweep)
        self.assertEqual(d.log[1].wipes, 1)

    def test_strat_45(self):
        self.H.dg = "Stratholme"
        self.w.run("local b = GetInstanceInfo GetInstanceInfo = function() local r = { b() } if r[1] == 'Stratholme' then r[8] = 329 end return unpack(r) end")
        self.ev("ZONE_CHANGED_NEW_AREA")
        self.w.advance(40 * 60)
        self.ev("ENCOUNTER_END", 9, "Baron Rivendare", 1, 5, 1)
        self.leave()
        self.assertEqual(self.rec("dg[329]").feats.ysida.n, 1)

    # ---- the 3.10 run clock (Joe 05:07Z Dec 18)

    def test_clock_runs_from_first_fight_to_last_boss(self):
        self.enter()
        self.w.advance(600)                              # waiting, buffing
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(1200)
        self.boss("Darkmaster Gandling")
        self.ev("PLAYER_REGEN_ENABLED")
        self.w.advance(300)                              # looting, the walk out
        self.leave()
        self.assertIsNone(self.db("run"))
        d = self.rec("dg[289]")
        run = d.log[1]
        self.assertTrue(1195 <= run.len <= 1205, run.len)
        self.assertTrue(2095 <= run.door <= 2110, run.door)
        self.assertEqual((run.clk, run.clear, run.wing), (2, True, "Darkmaster Gandling"))
        self.assertEqual(d.best, run.len)
        self.assertIsNone(d.bestOld)
        self.assertEqual((d.clk.n, d.clk.secs), (1, run.len))

    def test_released_and_back_is_one_run(self):
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.boss("Jandice Barov")
        self.w.advance(600)
        self.leave()                                     # a wipe, released to the graveyard
        self.assertIsNotNone(self.db("run"))
        self.w.advance(300)
        self.enter()
        self.w.advance(600)
        self.boss("Darkmaster Gandling")
        self.leave()
        d = self.rec("dg[289]")
        self.assertEqual(d.runs, 1)
        self.assertEqual(self.w.eval("#ns.Deeds.Rec().dg[289].log"), 1)
        run = d.log[1]
        self.assertTrue(1495 <= run.len <= 1510, run.len)  # the time outside stays on the clock
        self.assertEqual(list(run.bosses.values()), ["Jandice Barov", "Darkmaster Gandling"])
        self.assertTrue(1195 <= d.secs <= 1210, d.secs)   # time inside leaves it out
        kinds = [self.db(f"deeds[{i}].k") for i in range(1, self.w.eval("#ns.db.deeds") + 1)]
        self.assertEqual(kinds.count("run"), 1)

    def test_out_too_long_ends_the_run_where_you_left(self):
        self.enter()
        self.ev("PARTY_KILL", "secret", "secret")
        self.w.advance(900)
        self.leave()
        left = self.w.eval("ns.db.run.out")
        self.w.advance(RESUME + 30)
        self.assertIsNone(self.db("run"))
        self.assertEqual(self.db("deeds[1]").stop, left)
        self.enter()                                     # a fresh run
        self.assertNotEqual(self.db("run.t"), self.db("deeds[1].t"))

    def test_reset_message_ends_a_run_you_are_out_of(self):
        self.enter()
        self.ev("PARTY_KILL", "secret", "secret")
        self.w.advance(900)
        self.leave()
        self.ev("CHAT_MSG_SYSTEM", "Scholomance has been reset.")
        self.assertIsNone(self.db("run"))
        self.assertEqual(self.rec("dg[289]").runs, 1)

    def test_fastest_counts_only_clears_and_replaces_old_bests(self):
        self.w.run("local d = ns.Deeds.Rec() d.dg[289] = { name = 'Scholomance', runs = 1, kills = 0, deaths = 0, "
                   "bosses = {}, best = 2400, bestAt = 1, bestOld = true }")
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(300)
        self.boss("Jandice Barov")                       # not the end: no clear
        self.gone()
        self.assertEqual((self.rec("dg[289]").best, self.rec("dg[289]").bestOld), (2400, True))
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(2700)                             # slower than the old door-to-door best
        self.boss("Darkmaster Gandling")
        self.leave()
        d = self.rec("dg[289]")
        self.assertTrue(2695 <= d.best <= 2705, d.best)
        self.assertIsNone(d.bestOld)

    def test_old_bests_are_marked_once(self):
        self.w.run("ns.gdb.dgClock = nil ns.gdb.dgChars = ns.gdb.dgChars or {} ns.gdb.dgChars['Old-Realm'] = { dg = { [36] = { best = 1500 } }, "
                   "notes = { fast = { len = 1500 } } }")
        self.w.run("ns.Rebind()")
        self.assertTrue(self.w.eval("ns.gdb.dgChars['Old-Realm'].dg[36].bestOld"))
        self.assertTrue(self.w.eval("ns.gdb.dgChars['Old-Realm'].notes.fast.old"))
        self.assertEqual(self.w.eval("ns.gdb.dgClock"), 2)
        self.w.run("ns.gdb.dgChars['Old-Realm'].dg[36].bestOld = nil ns.Rebind()")
        self.assertIsNone(self.w.eval("ns.gdb.dgChars['Old-Realm'].dg[36].bestOld"))

    def test_strat_live_side_stays_open_for_the_baron(self):
        self.w.run("local b = GetInstanceInfo GetInstanceInfo = function() local r = { b() } if r[1] == 'Stratholme' then r[8] = 329 end return unpack(r) end")
        self.enter("Stratholme")
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(1200)
        self.boss("Balnazzar")
        self.leave()                                     # round to the other gate
        self.assertIsNotNone(self.db("run"))
        self.w.advance(120)
        self.enter("Stratholme")
        self.w.advance(1200)
        self.boss("Baron Rivendare")
        self.leave()
        d = self.rec("dg[329]")
        self.assertEqual((d.runs, d.log[1].wing), (1, "Baron Rivendare"))
        self.assertEqual(d.feats.city.n, 1)

    def test_run_gold_counts_looted_items_at_vendor_price(self):
        self.H.price[4500] = 125
        self.H.price[4501] = 40
        self.enter()
        self.ev("PARTY_KILL", "secret", "secret")
        self.ev("LOOT_OPENED"); self.H.money = 600; self.ev("PLAYER_MONEY"); self.ev("LOOT_CLOSED")
        self.ev("CHAT_MSG_LOOT", "You receive loot: " + link(4500) + ".")
        self.ev("CHAT_MSG_LOOT", "You receive loot: " + link(4501) + "x3.")
        self.ev("CHAT_MSG_LOOT", "Morgrath receives loot: " + link(4500) + ".")   # someone else's
        self.ev("CHAT_MSG_LOOT", "You receive loot: " + link(9999) + ".")         # no vendor price
        self.boss("Darkmaster Gandling")
        self.leave()
        self.H.money = 5000; self.ev("PLAYER_MONEY")                               # a sale outside: not the run's
        d = self.rec("dg[289]")
        run = d.log[1]
        self.assertEqual((run.coin, run.goods, run.gold), (500, 245, 745))
        self.assertEqual((d.gold, d.goods), (745, 245))

    def test_roll_stats(self):
        self.enter()
        def drop(k, mine, win, top, who="Goonie Guuguu"):
            self.w.lua.execute(f'''
                local H = ...
                H.drops[{k}] = {{ itemHyperlink = "|cffa335ee|Hitem:{k}::|h[Thing]|h|r", winner = {{}}, rollInfos = {{
                    {{ isSelf = true, roll = {mine}, state = 3, isWinner = {str(win).lower()} }},
                    {{ isSelf = false, playerName = "{who}", playerClass = "ROGUE", roll = {top}, state = 3, isWinner = {str(not win).lower()} }} }} }}''', self.H)
            self.ev("LOOT_HISTORY_UPDATE_DROP", 2801, k)
        drop(1, 1, False, 40)
        drop(2, 60, False, 61)
        drop(3, 30, False, 90)
        drop(4, 12, True, 10)
        r = self.rec("rolls")
        self.assertEqual((r.ones, r.hairLost, r.hairWon, r.dry, r.streak), (1, 1, 1, 3, 0))
        self.assertEqual((r.robbery.roll, r.robbery.beat), (12, 10))
        self.assertEqual(r.nemesis["Goonie Guuguu"].n, 3)
        self.w.advance(1800)
        self.gone()
        self.assertEqual((self.rec("dg[289]").rolls.n, self.rec("dg[289]").rolls.won), (4, 1))

    def test_rolls(self):
        self.enter()
        drop = lambda k, mine, state, win, top: self.w.lua.execute(f'''
            local H = ...
            H.drops[{k}] = {{ itemHyperlink = "|cffa335ee|Hitem:{k}::|h[Witchblade]|h|r",
              winner = {{}}, rollInfos = {{
                {{ isSelf = true, roll = {mine}, state = {state}, isWinner = {str(win).lower()} }},
                {{ isSelf = false, roll = {top}, state = 0, isWinner = {str(not win).lower()} }} }} }}''', self.H)
        drop(13964, 80, 0, True, 40)
        self.ev("LOOT_HISTORY_UPDATE_DROP", 2801, 13964)
        self.ev("LOOT_HISTORY_UPDATE_DROP", 2801, 13964)   # counted once
        drop(12843, 96, 3, False, 98)
        self.ev("LOOT_HISTORY_UPDATE_DROP", 2801, 12843)
        drop(5, 50, 5, False, 98)                           # a pass: not counted
        self.ev("LOOT_HISTORY_UPDATE_DROP", 2801, 5)
        r = self.rec("rolls")
        self.assertEqual((r.need.n, r.need.sum, r.need.won), (1, 80, 1))
        self.assertEqual((r.greed.n, r.greed.won), (1, 0))
        self.assertEqual((r.best.roll, r.cruel.roll, r.cruel.beat), (80, 96, 98))
        self.assertEqual(self.w.eval("ns.Deeds.Average('need')"), 80)
        self.assertEqual(self.rec("loot[13964]").dg, 289)
        self.assertEqual(self.db("deeds[2]").k, "roll")
        # still rolling: nothing yet
        self.w.lua.execute('local H = ... H.drops[7] = { rollInfos = { { isSelf = true, roll = 10, state = 0 } } }', self.H)
        self.ev("LOOT_HISTORY_UPDATE_DROP", 2801, 7)
        self.assertEqual(self.rec("rolls.need.n"), 1)

    def test_gear_kept_on_for_half_an_hour(self):
        self.H.gear[5] = 100; self.H.ilvl[100] = 50
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.H.gear[5] = 13964; self.H.ilvl[13964] = 60
        self.ev("PLAYER_EQUIPMENT_CHANGED", 5, True)
        self.w.advance(20 * 60)
        self.assertEqual(self.w.eval("#ns.db.deeds"), 0)
        self.w.advance(11 * 60)
        g = self.db("deeds[1]")
        self.assertEqual((g.k, g.slot, g.id, g.ilvl, g.oldIlvl), ("gear", 5, 13964, 60, 50))

    def test_gear_won_in_a_dungeon_is_kept_from_it(self):
        self.H.gear[5] = 100; self.H.ilvl[100] = 50
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.enter()
        self.w.lua.execute('''local H = ...
            H.drops[1] = { itemHyperlink = "|cffa335ee|Hitem:13964::|h[Witchblade]|h|r", winner = {},
              rollInfos = { { isSelf = true, roll = 80, state = 0, isWinner = true },
                            { isSelf = false, playerName = "Morgrath", playerClass = "WARRIOR", roll = 61, state = 0 },
                            { isSelf = false, playerName = "Shazzra", playerClass = "PRIEST", state = 5 } } }''', self.H)
        self.ev("LOOT_HISTORY_UPDATE_DROP", 2801, 1)
        self.assertEqual(self.rec("loot[13964].rivals[1].roll"), 61)
        self.assertEqual(self.rec("loot[13964].rivals[2].kind"), "pass")
        # everyone's roll is kept on the run's drop, for the item's tooltip
        self.assertEqual(self.w.eval("ns.db.run.drops[1].all[1]"), "Morgrath;WARRIOR;61;need")
        self.assertEqual(self.w.eval("ns.db.run.drops[1].all[2]"), "Shazzra;PRIEST;;pass")
        self.H.gear[5] = 13964; self.H.ilvl[13964] = 60
        self.ev("PLAYER_EQUIPMENT_CHANGED", 5, True)
        self.w.advance(31 * 60)
        self.assertEqual(self.rec("kept[1].dg"), 289)
        self.assertEqual((self.rec("kept[1].roll"), self.rec("kept[1].kind")), (80, "need"))
        self.assertEqual(self.w.eval("ns.db.deeds[#ns.db.deeds].dg"), 289)

    def test_gear_swapped_back_is_not_a_deed(self):
        self.H.gear[5] = 100; self.H.ilvl[100] = 50
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.H.gear[5] = 200; self.H.ilvl[200] = 60
        self.ev("PLAYER_EQUIPMENT_CHANGED", 5, True)
        self.w.advance(60)
        self.H.gear[5] = 100
        self.ev("PLAYER_EQUIPMENT_CHANGED", 5, True)
        self.w.advance(40 * 60)
        self.assertEqual(self.w.eval("#ns.db.deeds"), 0)

    def test_a_fishing_pole_is_not_an_upgrade(self):
        """3.10.1: Forever has only C_Item.GetItemInfoInstant, so the pole was
        never told apart (the old fake global hid it)."""
        self.w.run("""local base = C_Item.GetItemInfoInstant
            C_Item.GetItemInfoInstant = function(id) if id == 6256 then return id, "Weapon", "Fishing Poles", "INVTYPE_2HWEAPON", 1, 2, 20 end return base(id) end""")
        self.H.gear[16] = 100; self.H.ilvl[100] = 20
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.H.gear[16] = 6256; self.H.ilvl[6256] = 30
        self.ev("PLAYER_EQUIPMENT_CHANGED", 16, True)
        self.w.advance(40 * 60)
        self.assertEqual(self.w.eval("#ns.db.deeds"), 0)

    def test_worse_gear_and_shirts_are_ignored(self):
        self.H.gear[5] = 100; self.H.ilvl[100] = 60; self.H.gear[4] = 1
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.H.gear[5] = 200; self.H.ilvl[200] = 40
        self.ev("PLAYER_EQUIPMENT_CHANGED", 5, True)
        self.H.gear[4] = 2
        self.ev("PLAYER_EQUIPMENT_CHANGED", 4, True)
        self.w.advance(40 * 60)
        self.assertEqual(self.w.eval("#ns.db.deeds"), 0)

    def test_outdoor_kills_quests_levels_and_gold(self):
        z = self.w.eval("C_Map.GetBestMapForUnit('player')")
        self.ev("CHAT_MSG_COMBAT_XP_GAIN", "Scarlet Monk dies, you gain 120 experience. (+60 exp Rested bonus)")
        self.ev("CHAT_MSG_COMBAT_XP_GAIN", "Scarlet Monk dies, you gain 120 experience.")
        self.ev("CHAT_MSG_COMBAT_XP_GAIN", "You gain 500 experience.")   # a quest's XP: no kill
        self.ev("QUEST_TURNED_IN", 5051, 500, 0)
        self.ev("PLAYER_LEVEL_UP", 42)
        self.ev("LOOT_OPENED"); self.H.money = 150; self.ev("PLAYER_MONEY"); self.ev("LOOT_CLOSED")
        self.w.advance(5)
        self.H.money = 1150; self.ev("PLAYER_MONEY")                        # a sale: not loot
        s = self.db(f"zstat[{z}]")
        self.assertEqual((s.mobs, s.xp, s.quests, s.lvls, s.gold), (2, 240, 1, 1, 50))
        self.assertEqual(s.foes["Scarlet Monk"], 2)
        q = self.db("deeds[1]")
        self.assertEqual((q.k, q.name, q.z), ("quest", "Quest 5051", z))
        self.assertEqual(self.db("deeds[2]").lvl, 42)
        self.assertEqual(self.w.eval("ns.db.campaign.pve.mobs"), 2)

    def test_kills_and_coin_go_to_the_land_you_are_in_now(self):
        # test13 T2: a zone change the recorder missed sent Hillsbrad's kills
        # and coin to no land while the campaign counted them. The land is
        # read at each count now.
        self.H.player.mapID = 1424                    # no ZONE_CHANGED_NEW_AREA
        self.ev("CHAT_MSG_COMBAT_XP_GAIN", "Hillsbrad Farmer dies, you gain 90 experience.")
        self.ev("LOOT_OPENED"); self.H.money = 175; self.ev("PLAYER_MONEY"); self.ev("LOOT_CLOSED")
        s = self.db("zstat[1424]")
        self.assertEqual((s.mobs, s.gold), (1, 75))
        self.assertEqual(s.foes["Hillsbrad Farmer"], 1)
        self.assertEqual((self.w.eval("ns.db.campaign.pve.mobs"), self.w.eval("ns.db.campaign.pve.gold")), (1, 75))

    def test_inside_a_run_counts_stay_with_its_entrance(self):
        z = self.w.eval("C_Map.GetBestMapForUnit('player')")
        self.enter()
        self.H.player.mapID = 306                     # the dungeon's own map
        self.ev("QUEST_TURNED_IN", 5051, 500, 0)
        self.assertEqual(self.db(f"zstat[{z}].quests"), 1)
        self.assertIsNone(self.w.eval("ns.db.zstat[306]"))

    def test_foes_keep_the_ten_most_slain(self):
        for i in range(12):
            self.ev("CHAT_MSG_COMBAT_XP_GAIN", f"Mob {i} dies, you gain 10 experience.")
        z = self.w.eval("C_Map.GetBestMapForUnit('player')")
        n = self.w.eval(f"(function() local n=0 for _ in pairs(ns.db.zstat[{z}].foes) do n=n+1 end return n end)()")
        self.assertEqual(n, 10)

    def test_campaign_with_only_deeds_is_kept(self):
        self.ev("PLAYER_LEVEL_UP", 42)
        self.w.run("ns.Campaign.Save()")
        self.H.now += 5 * 3600
        kept = self.w.run("return ns.Campaign.Begin()")
        self.assertTrue(kept)
        self.assertEqual(self.w.eval("#ns.db.campaigns"), 1)

    def test_close_run_handles_legacy_dungeon_without_kills_or_deaths(self):
        # 3.10.3: pre-3.10 estimated dungeon records (e.g. Scholomance from Dec 16)
        # had no kills/deaths fields; CloseRun previously threw nil arithmetic on
        # d.kills + r.kills and dropped the completed run before logging it.
        self.w.run("""
            local R = ns.Deeds.Rec()
            R.dg[289] = {
                name = "Scholomance", runs = 1, secs = 2492, best = 2492, bestOld = true,
                bosses = { ["Darkmaster Gandling"] = 1 },
                first = 1000, last = 1000,
                log = { { t = 1000, len = 2492, estimated = true, bosses = { "Darkmaster Gandling" } } },
            }
        """)
        self.enter("Scholomance")
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(30)
        self.ev("ENCOUNTER_START", 1853, "Darkmaster Gandling", 1, 5)
        self.w.advance(45)
        self.ev("ENCOUNTER_END", 1853, "Darkmaster Gandling", 1, 5, 1)
        self.ev("PLAYER_REGEN_ENABLED")
        self.gone()
        d = self.rec("dg[289]")
        self.assertEqual(d.runs, 2)
        self.assertEqual(d.kills, 0)
        self.assertEqual(d.deaths, 0)
        self.assertEqual(d.bosses["Darkmaster Gandling"], 2)
        self.assertEqual(self.w.eval("#ns.Deeds.Rec().dg[289].log"), 2)
        self.assertEqual(self.db("deeds[1].kind"), "run")
        self.assertEqual(self.db("deeds[1].bosses"), 1)

    # --- the Dec 2026 stress test: runs that used to be lost, split or merged ---

    def runs(self, id=289):
        """The log of a dungeon as (bosses, kills, party) rows."""
        return self.w.eval("""(function() local o = {}
            for _, l in ipairs((ns.Deeds.Rec().dg[%d] or {}).log or {}) do
                local p = {} for _, m in ipairs(l.party or {}) do p[#p + 1] = m.name end
                o[#o + 1] = table.concat(l.bosses, "+") .. "|" .. l.kills .. "|" .. table.concat(p, ",") .. "|" .. #(l.drops or {})
            end return table.concat(o, "; ") end)()""" % id)

    def test_an_error_in_filing_holds_the_run_and_files_it_at_the_next_login(self):
        self.enter()
        self.ev("PARTY_KILL", "secret", "secret")
        self.w.advance(600)
        self.boss("Darkmaster Gandling")
        self.w.run("H_note = ns.Deeds.Rec().notes setmetatable(H_note, { __newindex = function() error('boom') end })")
        self.leave()
        self.assertIsNone(self.rec("dg[289]"), "nothing half written")
        self.assertEqual(self.w.eval("#ns.db.runsHeld"), 1)
        self.w.run("ns.Deeds.Rec().notes = {}")
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.assertEqual(self.runs(), "Darkmaster Gandling|1||0")
        self.assertEqual(self.rec("dg[289].runs"), 1)
        self.assertIsNone(self.db("runsHeld"))
        self.assertEqual(self.db("deeds[1].kind"), "run")

    def test_released_on_the_end_boss_the_run_waits_for_you(self):
        self.w.run("H_dead = false UnitIsDeadOrGhost = function() return H_dead end")
        self.enter()
        self.w.advance(600)
        self.ev("PLAYER_DEAD")
        self.w.run("H_dead = true")
        self.boss("Darkmaster Gandling")
        self.leave()
        self.w.advance(120)
        self.assertIsNotNone(self.db("run"), "still that run on the way back")
        self.enter()
        self.w.run("H_dead = false")
        self.ev("PLAYER_ALIVE")
        self.H.money = 5100
        self.ev("PLAYER_MONEY")
        self.leave()
        self.assertIsNone(self.db("run"))
        self.assertEqual(self.rec("dg[289].runs"), 1)
        self.assertEqual(self.rec("dg[289].gold"), 5000)

    def test_companions_are_the_party_at_the_boss_not_the_next_group(self):
        self.H.party["party1"] = "Alice"
        self.enter()
        self.w.advance(600)
        self.boss("Rattlegore")
        self.leave()
        self.H.party["party1"] = "Newguy"
        self.w.advance(RESUME + 60)
        self.assertEqual(self.rec("mates.Alice.n"), 1)
        self.assertIsNone(self.rec("mates.Newguy"))

    def test_a_dead_boss_standing_again_starts_a_new_run(self):
        # someone else reset the dungeon: no message reaches you
        self.H.party["party1"] = "Alice"
        self.enter()
        for _ in range(3):
            self.ev("PARTY_KILL", "secret", "secret")
        self.w.advance(300)
        self.boss("Rattlegore")
        self.leave()
        self.w.advance(300)
        self.enter()
        back = self.db("run.back")
        self.ev("PARTY_KILL", "secret", "secret")
        self.w.advance(200)
        self.boss("Marduk Blackpool")     # another boss first
        self.w.advance(200)
        self.ev("ENCOUNTER_START", 1, "Rattlegore", 1, 5)
        self.assertEqual(self.runs(), "Rattlegore|3|Alice|0", "the first run, as it stood at the door")
        self.boss("Rattlegore")
        self.gone()
        self.assertEqual(self.runs(), "Rattlegore|3|Alice|0; Marduk Blackpool+Rattlegore|1|Alice|0")
        self.assertEqual(self.rec("dg[289].runs"), 2)
        self.assertEqual(self.rec("dg[289].kills"), 4)
        self.assertEqual(self.rec("mates.Alice.n"), 2)
        kinds = self.w.eval("(function() local o = {} for _, d in ipairs(ns.db.deeds) do o[#o + 1] = d.k end return table.concat(o, ' ') end)()")
        self.assertEqual(kinds, "run boss run boss boss")
        self.assertEqual(self.db("deeds[3].t"), back)

    def test_a_boss_pulled_twice_without_leaving_is_one_run(self):
        self.enter()
        self.w.advance(300)
        self.boss("Rattlegore")
        self.boss("Rattlegore")
        self.leave()
        self.w.advance(60)
        self.enter()                      # back in, on to a boss still standing
        self.boss("Darkmaster Gandling")
        self.leave()
        self.assertEqual(self.rec("dg[289].runs"), 1)

    def test_a_hidden_place_changes_nothing(self):
        self.enter()
        self.w.advance(600)
        self.w.run("""H_sec = {} issecretvalue = function(v) return v == H_sec end
            H_gii = GetInstanceInfo GetInstanceInfo = function() return "x", H_sec, 1, "Normal", 5, 0, false, 289 end""")
        self.ev("ZONE_CHANGED_NEW_AREA")
        self.assertIsNone(self.db("run.out"))
        self.w.run("GetInstanceInfo = H_gii")
        self.leave()
        self.assertIsNotNone(self.db("run.out"))

    def test_shapers_terrace_is_known_by_the_name_the_client_uses(self):
        L = "ns.DungeonLore."
        self.assertIsNotNone(self.w.eval(L + "Adopt(3001, \"The Shaper's Terrace\")"))
        self.assertFalse(self.w.eval(L + "IsEnd(3001, \"The Shaper's Terrace\", 'Cinder') or false"))
        self.assertTrue(self.w.eval(L + "IsEnd(3001, \"The Shaper's Terrace\", 'Nanaya')"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
