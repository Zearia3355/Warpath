"""Deeds.lua: the PvE recorder (dungeon runs, bosses, rolls, gear, quests, levels, coin, creatures)."""
import re, sys, unittest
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
        self.H.dead = True
        self.ev("ENCOUNTER_END", 2801, "Darkmaster Gandling", 1, 5, 0)   # a wipe
        self.H.dead = False
        self.w.advance(1800)
        self.ev("ENCOUNTER_END", 2801, "Darkmaster Gandling", 1, 5, 1)
        self.ev("PLAYER_DEAD")
        self.w.advance(300)
        self.leave()                                     # the end boss is down: over at the door
        d = self.rec("dg[289]")
        self.assertEqual((d.runs, d.kills, d.deaths, d.name), (1, 3, 1, "Scholomance"))
        self.assertEqual(d.bosses["Darkmaster Gandling"], 1)
        self.assertTrue(1790 <= d.log[1].len <= 1830, d.log[1].len)
        self.assertTrue(d.cleared)
        self.assertEqual(self.rec("mates.Morgrath.n"), 1)
        kinds = [self.db(f"deeds[{i}].k") for i in range(1, self.w.eval("#ns.db.deeds") + 1)]
        self.assertEqual(kinds, ["run", "boss"])
        run = self.db("deeds[1]")
        self.assertEqual((run.kind, run.bosses, run.last, run.kills), ("run", 1, "Darkmaster Gandling", 3))
        self.assertIsNone(self.db("run"))
        self.assertEqual(self.rec("notes.fast.dg"), 289)
        self.assertEqual(self.rec("notes.hard.deaths"), 1)
        self.assertEqual(self.w.eval("ns.db.campaign.pve.runs"), 1)

    def test_a_campaign_counts_the_runs_its_page_lists(self):
        self.enter()
        self.w.advance(1800)
        self.boss("Darkmaster Gandling")
        self.leave()
        runs = lambda: self.w.eval("(ns.ChronCampaigns.Runs(ns.db.campaign))")
        self.assertEqual(runs(), 1)
        # one put back later: in the list, never in the counter
        self.w.run("""local d = ns.db.deeds table.insert(d, 1, { t = d[1].t - 1, k = 'run', kind = 'run', dg = 289, name = 'Scholomance',
            stop = d[1].t - 1, bosses = 9 }) ns.db.campaign.start = d[1].t - 1""")
        self.assertEqual((self.w.eval("ns.db.campaign.pve.runs"), runs()), (1, 2))
        # cut from the list since: the counter still knows
        self.w.run("ns.db.campaign.pve.runs = 5 for i = 1, 3000 do ns.db.deeds[i] = { t = time(), k = 'quest' } end")
        self.assertEqual(runs(), 5)

    def test_a_door_whose_run_was_lost_is_a_look_in(self):
        self.w.run("""local t = time() - 9000 ns.db.campaign.start = t - 1 ns.db.deeds = {
            { t = t, k = 'run', dg = 289, name = 'Scholomance' },
            { t = t + 800, k = 'run', dg = 289, name = 'Scholomance' }, { t = t + 900, k = 'boss', dg = 289, name = 'Rattlegore' },
            { t = t + 3000, k = 'run', dg = 289, name = 'Scholomance' }, { t = t + 6000, k = 'run', kind = 'run', dg = 289, name = 'Scholomance' } }
            ns.db.runsHeld = { { t = t + 3000, id = 289 } }""")
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        kinds = [self.db(f"deeds[{i}].kind") for i in (1, 2, 4, 5)]
        self.assertEqual(kinds[:2], ["peek", None])   # the second had a boss: still a run
        self.assertNotEqual(kinds[2], "peek")          # held, to be filed later
        self.assertEqual(self.w.eval("(ns.ChronCampaigns.Runs(ns.db.campaign))"), 3)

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
        self.H.dead = True
        self.ev("ENCOUNTER_END", 2801, "Jandice Barov", 1, 5, 0)        # a wipe
        self.H.dead = False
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

    ALL = ("Jandice Barov", "Rattlegore", "Marduk Blackpool", "Vectus", "Ras Frostwhisper", "Instructor Malicia",
           "Doctor Theolen Krastinov", "Lorekeeper Polkelt", "The Ravenian", "Lord Alexei Barov", "Lady Illucia Barov")

    def clear(self, secs, skip=()):
        """A run of Scholomance to Gandling; Kirtonos, who has to be called, stays away."""
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(secs)
        for b in self.ALL:
            if b not in skip:
                self.boss(b)
        self.boss("Darkmaster Gandling")
        self.leave()

    def test_fastest_counts_only_full_clears_and_replaces_old_bests(self):
        self.w.run("local d = ns.Deeds.Rec() d.dg[289] = { name = 'Scholomance', runs = 1, kills = 0, deaths = 0, "
                   "bosses = {}, best = 2400, bestAt = 1, bestOld = true }")
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(300)
        self.boss("Jandice Barov")                       # not the end: no clear
        self.gone()
        self.assertEqual((self.rec("dg[289]").best, self.rec("dg[289]").bestOld), (2400, True))
        self.clear(1200, skip=("Vectus",))               # the end boss, but one left alive
        self.assertEqual((self.rec("dg[289]").best, self.rec("dg[289]").bestOld), (2400, True))
        self.clear(2700)
        d = self.rec("dg[289]")
        self.assertTrue(2695 <= d.best <= 2705, d.best)
        self.assertIsNone(d.bestOld)
        self.clear(3000)                                 # slower
        self.assertEqual(self.rec("dg[289]").best, d.fast["all"].len)

    def tip(self):
        """The overlay's Run clock tooltip: { label: figure }, and the overlay's clock line."""
        self.w.lua.globals().H = self.H
        self.w.run("""
            H.measure = function(_, size, t) return #t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") * size / 2 end
            IsInInstance = function() return true, "party" end
            ns.cfg.dgHud, ns.S.inInstance = true, true
            ns.HudInstance.Refresh()
            H_tip = {}
            GameTooltip.AddDoubleLine = function(_, l, r) H_tip[#H_tip + 1] = l .. "=" .. r end
            local b = WarpathDungeonHUD.row1Btn
            b:GetScript("OnEnter")(b)""")
        plain = re.sub(r"\|c\w{8}|\|r", "", self.w.eval("WarpathDungeonHUD.row1:GetText()"))
        return dict(x.split("=", 1) for x in self.w.eval("H_tip").values()), plain

    def test_best_and_average_are_of_the_same_runs(self):
        # Joe, 2026-12-28: a personal best of 1h 12m over an average of 54:56,
        # which counted the short runs too
        self.clear(4300)
        self.clear(2000, skip=("Vectus",))
        self.clear(4500)
        d = self.rec("dg[289]")
        self.assertEqual((d.full["all"].n, d.clk.n), (2, 3))
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(60)
        live = self.w.eval("ns.Deeds.Live()")
        self.assertAlmostEqual(live.avgFull, 4400, delta=10)
        self.assertGreaterEqual(live.avgFull, live.best)
        tip, line = self.tip()
        self.assertEqual((tip["Personal best"], tip["Average, full clear"]), ("1h 11m", "1h 13m"))
        self.assertEqual(tip["Left to beat it"], "1h 10m")
        self.assertNotIn("Average, any run", tip)
        self.assertRegex(line, r"^1:0\d  PB 1h 11m$")
        self.w.advance(4400)
        self.assertIn("Past your best by", self.tip()[0])
        for b in self.ALL + ("Darkmaster Gandling",):    # done: the time it took, however long you stay
            self.boss(b)
        self.w.advance(900)
        tip, _ = self.tip()
        self.assertEqual(tip["This full clear"], "1h 14m")
        self.assertNotIn("Past your best by", tip)

    def test_no_average_until_a_full_clear(self):
        # Joe, 2026-12-28 ("avg makes no sense"): one visit of 5:06 was
        # Blackrock Depths' average
        self.clear(306, skip=("Vectus",))
        self.w.run("local d = ns.Deeds.Rec().dg d[230] = { name = 'Blackrock Depths', runs = 1, secs = 606, kills = 6, deaths = 0, "
                   "bosses = { ['Lord Roccor'] = 1 }, clk = { n = 1, secs = 306 }, full = {} }")
        rows = {d.id: d for d in self.w.eval("ns.ChronDungeons.Gather()").rows.values()}
        for id in (289, 230):
            self.w.run(f"""H_figs = {{}} Book_tip = ns.Book.Tip.Fig
                ns.Book.Tip.Fig = function(l, v) H_figs[#H_figs + 1] = l end
                pcall(ns.ChronDungeons.AvgTip, ns.ChronDungeons.Gather().dg[{id}]) ns.Book.Tip.Fig = Book_tip""")
            self.assertTrue(rows[id].entered)
            self.assertEqual(len(self.w.eval("H_figs")), 0, id)
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(60)
        tip, line = self.tip()
        self.assertEqual(tip["Personal best"], "No full clear yet")
        self.assertEqual([k for k in tip if "verage" in k], [])
        self.assertRegex(line, r"^1:0\d$")
        # Blackrock Depths is timed to the Emperor: that's the run not done yet
        self.w.run("GetInstanceInfo = function() return 'Blackrock Depths', 'party', 1, 'Normal', 5, 0, false, 230 end")
        self.ev("ZONE_CHANGED_NEW_AREA")
        self.ev("PLAYER_REGEN_DISABLED")
        tip, line = self.tip()
        self.assertEqual(tip["Personal best"], "No Emperor run yet")
        self.assertNotIn("5:06", line + " ".join(tip.values()))

    def test_the_pages_times_are_all_of_full_clears(self):
        def figs():
            self.w.run("""local DG = ns.ChronDungeons
                H_figs = {} local was = DG.Hero
                DG.Hero = function(_, _, figs) for _, e in ipairs(figs or {}) do H_figs[e[1]] = e[2] or "none" end end
                ns.Chronicle.Open(false, "dungeons") DG.Open(289) DG.Hero = was""")
            return [self.w.eval("H_figs")[k] for k in ("Fastest", "Average", "Slowest")]
        self.clear(306, skip=("Vectus",))
        self.assertEqual(figs(), ["none"] * 3)
        self.clear(3600)
        self.clear(4800)
        self.clear(6000, skip=("Vectus",))
        self.assertEqual(figs(), ["1h 00m", "1h 10m", "1h 20m"])

    def test_the_clock_line_is_never_cut_short(self):
        self.clear(4300)
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(60)
        for width in (176, 216, 340):
            self.w.run(f"WarpathDungeonHUD.curW = {width}" if self.w.eval("WarpathDungeonHUD ~= nil") else "")
            _, line = self.tip()
            room = self.w.eval("WarpathDungeonHUD.row1:GetWidth()")
            self.assertLessEqual(self.w.eval("WarpathDungeonHUD.row1:GetStringWidth()"), room, (width, line))
            self.assertRegex(line, r"^1:0\d(  PB 1h 11m)?$")

    def test_full_clears_from_before_are_counted_once(self):
        # a record from before 3.10.6: the log's, and a fastest the log let go
        self.w.run("""ns.gdb.dgChars['Old-Realm'] = { dg = { [189] = { name = 'Scarlet Monastery', runs = 3, best = 300, bosses = {},
            fast = { w1 = { len = 300, t = 9 }, w2 = { len = 450, t = 2 }, w3 = { len = 200, t = 1, old = true } }, log = {
                { t = 8, len = 500, clk = 2, bosses = { 'Houndmaster Loksey', 'Arcanist Doan' } },
                { t = 9, len = 300, clk = 2, bosses = { 'Interrogator Vishas', 'Bloodmage Thalnos' } },
                { t = 10, len = 90, clk = 2, bosses = { 'Bloodmage Thalnos' } },
                { t = 11, len = 700, estimated = true, bosses = { 'Interrogator Vishas', 'Bloodmage Thalnos' } } } } } }""")
        for _ in range(2):
            self.w.run("ns.Rebind()")
        f = self.w.eval("ns.gdb.dgChars['Old-Realm'].dg[189].full")
        self.assertEqual({k: (v.n, v.secs) for k, v in f.items()}, {"w1": (1, 300), "w2": (2, 950)})

    def test_what_counts_as_a_full_clear(self):
        def full(id, *bosses):
            self.w.lua.globals().H_b = self.w.lua.table_from(list(bosses))
            return self.w.eval(f"(ns.DungeonLore.Full({id}, nil, H_b))")
        self.assertEqual(full(230, "Lord Roccor", "Emperor Dagran Thaurissan"), "run")
        self.assertIsNone(full(230, "Lord Roccor"))
        self.assertEqual(full(189, "Interrogator Vishas", "Bloodmage Thalnos", "Herod"), "w1w3")
        self.assertIsNone(full(189, "Bloodmage Thalnos"))
        self.assertEqual(full(429, "King Gordok"), "w3")      # a tribute run spares the guards
        self.assertEqual(full(33, "Rethilgore", "Razorclaw the Butcher", "Baron Silverlaine", "Commander Springvale",
                              "Odo the Blindwatcher", "Fenrus the Devourer", "Wolf Master Nandos", "Archmage Arugal"), "all")
        self.w.run("ns.DungeonLore.Adopt(2999, 'Ruins of Lordaeron')")
        self.assertEqual(full(2999, "The Baron", "Witherfang", "The Abandoned", "Bjork", "Viktor the Vile", "Rath'mael"), "all")   # its Captain is a rare
        self.assertIsNone(full(999999, "Anyone"), "a dungeon whose bosses aren't known has no full clear")
        self.assertEqual(self.w.eval("ns.DungeonLore.FullName(189, 'w1w3')"), "Graveyard and Armory")

    def test_the_best_of_before_is_kept_aside_once(self):
        self.w.run("""ns.gdb.dgFull = nil ns.gdb.dgChars['Old-Realm'] = { dg = {
            [289] = { name = 'Scholomance', runs = 2, best = 900, bestAt = 5, bosses = {}, log = {
                { t = 5, len = 900, clk = 2, clear = true, bosses = { 'Darkmaster Gandling' } } } },
            [189] = { name = 'Scarlet Monastery', runs = 2, best = 300, bestAt = 9, bosses = {}, log = {
                { t = 8, len = 500, clk = 2, clear = true, bosses = { 'Houndmaster Loksey', 'Arcanist Doan' } },
                { t = 9, len = 300, clk = 2, clear = true, bosses = { 'Interrogator Vishas', 'Bloodmage Thalnos' } } } } } }""")
        for _ in range(2):
            self.w.run("ns.Rebind()")
        d = self.w.eval("ns.gdb.dgChars['Old-Realm'].dg")
        self.assertEqual((d[289].best, d[289].bestWas.len, d[289].cleared), (None, 900, True))
        self.assertEqual((d[189].best, d[189].fast.w1.len, d[189].fast.w2.len), (300, 300, 500))

    # ---- the Forever Dungeon Journal's runs, once (OldJournal.lua)

    JOURNAL = r"""
        local t0 = time() - 20 * 86400
        local function R(at, map, name, bosses, more)
            local r = { closed = true, map = map, instanceName = name, firstKill = t0 + at, lastSeen = t0 + at + 1300, deaths = 1, money = 100,
                itemValue = 50, exits = {}, party = { [ns.myFull:gsub("%s", "-") .. ""] = "MAGE", ["Mic-Hael"] = "WARLOCK" }, kills = { { t = t0 + at, m = "x" } } }
            for i, b in ipairs(bosses) do r.kills[#r.kills + 1] = { t = t0 + at + i * 100, b = b } end
            for k, v in pairs(more or {}) do r[k] = v end
            return r
        end
        H_t0 = t0
        ForeverDungeonJournalCharacterDB = { runLog = { runs = {
            R(0, 189, "Scarlet Monastery", { "Interrogator Vishas", "Bloodmage Thalnos" }),
            R(9000, 329, "Stratholme", { "The Unforgiven", "Timmy the Cruel", "Cannon Master Willey", "Archivist Galford", "Balnazzar" }),
            R(10800, 329, "Stratholme", { "Magistrate Barthilas" }),
            R(86400, 289, "Scholomance", { "Vectus", "Darkmaster Gandling" }),
            R(2 * 86400, 289, "Scholomance", { "Vectus" }),
            R(3 * 86400, 2981, "Hyjal Summit", { "Old Gloomlurker" }),
            R(4 * 86400, 289, "Scholomance", { "Vectus" }, { closed = false }),
            "nonsense", { closed = true }, R(5 * 86400, "x", "Scholomance", { "Vectus" }), R(6 * 86400, 36, "The Deadmines", {}, { kills = "none" }),
        } } }
        ns.Deeds.Rec().journal = nil
        -- Warpath has the fourth, and lost the end of the fifth
        ns.db.deeds = { { k = "run", dg = 289, t = t0 + 86000, stop = t0 + 88000, kind = "run", z = 5 },
                        { k = "run", dg = 289, t = t0 + 2 * 86400 - 600, z = 5 } }
        ns.db.zstat[5] = { runs = 1 }
    """

    def journal(self):
        self.w.run(self.JOURNAL)
        self.w.run("H_was = {} for i, r in ipairs(ForeverDungeonJournalCharacterDB.runLog.runs) do H_was[i] = r end")
        self.ev("PLAYER_ENTERING_WORLD", False, True)

    def test_the_journal_brings_back_the_runs_warpath_does_not_have(self):
        self.journal()
        d = self.rec("dg")
        self.assertEqual(self.rec("journal.runs"), 3)
        self.assertEqual((d[189].runs, d[189].kills, d[189].deaths, d[189].gold), (1, 3, 1, 150))
        self.assertEqual((d[189].fast.w1.len, d[189].fast.w1.journal), (200, True))
        # the crossing into the Undead side is the same run, as Warpath would have kept it
        self.assertEqual((d[329].runs, self.w.eval("#ns.Deeds.Rec().dg[329].log[1].bosses")), (1, 6))
        # the lost run comes back from its own door; the one Warpath has isn't doubled
        self.assertEqual((d[289].runs, d[289].log[1].t), (1, self.w.eval("H_t0 + 2 * 86400 - 600")))
        self.assertTrue(d[289].log[1].journal)
        self.assertIsNone(d[289].log[1].wipes)
        self.assertEqual((self.db("deeds[2].kind"), self.db("deeds[2].bosses"), self.db("zstat[5].runs")), ("run", 1, 2))
        self.assertIsNone(d[2981], "raids aren't taken")
        self.assertIsNone(d[36])
        self.assertEqual((self.rec("mates.Mic.n"), self.w.eval("ns.Deeds.Rec().mates[ns.myFull:match('^[^%-]+')]")), (3, None))

    UPPER = r"""
        local t0 = time() - 20 * 86400
        local U = { "Pyroguard Emberseer", "Warchief Rend Blackhand", "The Beast", "General Drakkisath" }
        local function R(at, copies, exits)      -- copies: { minutes in, how many of U fell }, a boss every ten minutes
            local r = { closed = true, map = 229, instanceName = "Blackrock Spire", firstKill = t0 + at, deaths = 2, money = 100, itemValue = 50,
                exits = exits or {}, party = {}, kills = {} }
            for _, c in ipairs(copies) do
                r.kills[#r.kills + 1] = { t = t0 + at + c[1] * 60, m = "x" }
                for i = 1, c[2] do r.kills[#r.kills + 1] = { t = t0 + at + c[1] * 60 + i * 600, b = U[i], ev = 1 } end
            end
            r.lastSeen = r.kills[#r.kills].t + 60
            return r
        end
        ForeverDungeonJournalCharacterDB = { runLog = { runs = {
            R(0, { { 0, 2 }, { 85, 4 } }, { { t = t0 + 21 * 60 } }),     -- left after Rend, back in a new copy an hour later
            R(2 * 86400, { { 0, 4 } }),
        } } }
        H_t0 = t0
        ns.Deeds.Rec().journal, ns.Deeds.Rec().timesFrom = nil, nil
    """

    def test_two_copies_logged_as_one_are_two_runs(self):
        # Joe, 2026-12-28 ("The 2hr+ data seems odd"): his best Upper Spire was two runs
        self.w.run(self.UPPER)
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        d = self.rec("dg[229]")
        self.assertEqual((d.runs, d.fast.w2.len, d.full.w2.n, d.full.w2.secs), (3, 2400, 2, 4800))
        self.assertEqual((d.deaths, d.gold), (4, 300), "one figure for both copies is counted once")
        self.assertIsNone(d.feats.untouched)

    def test_a_best_already_taken_from_two_copies_is_put_right_once(self):
        self.w.run(self.UPPER)
        self.w.run("""local R = ns.Deeds.Rec() R.journal = { t = 1, runs = 2 }
            R.dg[229] = { name = "Blackrock Spire", runs = 27, bosses = {}, kills = 0, deaths = 0, best = 1895, log = {
                { t = 5000, len = 1700, clk = 2, bosses = { "Pyroguard Emberseer", "Warchief Rend Blackhand", "The Beast", "General Drakkisath" } } },
                fast = { w1 = { len = 1895, t = 77 }, w2 = { len = 7500, t = H_t0, journal = true } }, full = { w1 = { n = 1, secs = 1895 }, w2 = { n = 1, secs = 7500 } } }
            ns.db.mugs = ns.db.mugs or {} ns.db.mugs.n = ns.db.mugs.n or {} ns.db.mugs.n.best = { ["229w2"] = 7500 }""")
        for _ in range(2):
            self.ev("PLAYER_ENTERING_WORLD", False, True)
            d = self.rec("dg[229]")
            self.assertEqual((d.fast.w2.len, d.full.w2.n, d.full.w2.secs), (1700, 3, 1700 + 4800))
            self.assertEqual((d.fast.w1.len, d.full.w1.n, d.best), (1895, 1, 1700), "Warpath's own times stand")
            self.assertEqual((d.fastWas.w2.len, d.runs), (7500, 27))
            self.assertEqual(self.w.eval("ns.db.mugs.n.best['229w2']"), 1700)

    def test_one_full_clear_has_no_average(self):
        self.clear(4300)
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        tip, _ = self.tip()
        self.assertEqual(tip["Personal best"], "1h 11m")
        self.assertEqual([k for k in tip if "verage" in k], [])

    def test_the_journal_is_read_once(self):
        self.journal()
        self.w.run("table.insert(ForeverDungeonJournalCharacterDB.runLog.runs, H_was[1])")
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.assertEqual((self.rec("journal.runs"), self.rec("dg[189].runs")), (3, 1))

    def test_a_journal_of_another_shape_changes_nothing(self):
        for shape in ("nil", "5", "{}", "{ runLog = 3 }", "{ runLog = { runs = 'x' } }", "{ runLog = { runs = {} } }"):
            self.w.run(f"ForeverDungeonJournalCharacterDB = {shape} ns.Deeds.Rec().journal = nil")
            self.ev("PLAYER_ENTERING_WORLD", False, True)
            self.assertIsNone(self.rec("journal"), shape)
            self.assertIsNone(self.w.eval("next(ns.Deeds.Rec().dg)"), shape)

    def test_an_error_while_taking_the_journal_leaves_the_record_as_it_was(self):
        self.w.run(self.JOURNAL)
        self.w.run("ns.Deeds.Rec().dg[189] = { name = 'Scarlet Monastery', runs = 7, bosses = {}, first = 1, last = 2 } "
                   "H_e = ns.DungeonLore.Full ns.DungeonLore.Full = function(id, ...) if id == 329 then error('boom') end return H_e(id, ...) end")
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.assertEqual((self.rec("dg[189].runs"), self.rec("journal"), self.rec("dg[329]")), (7, None, None))
        self.w.run("ns.DungeonLore.Full = H_e")
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.assertEqual((self.rec("dg[189].runs"), self.rec("journal.runs")), (8, 3), "tried again at the next login")

    def test_old_bests_are_marked_once(self):
        self.w.run("ns.gdb.dgClock = nil ns.gdb.dgChars = ns.gdb.dgChars or {} ns.gdb.dgChars['Old-Realm'] = { dg = { [36] = { best = 1500 } }, "
                   "notes = { fast = { len = 1500 } } }")
        self.w.run("ns.Rebind()")
        self.assertTrue(self.w.eval("ns.gdb.dgChars['Old-Realm'].dg[36].bestOld or ns.gdb.dgChars['Old-Realm'].dg[36].bestWas.old"))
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

    def months(self, rl="ns.Deeds.Rec().rolls"):
        """{month: (need n, won, greed n, won)} of a record's rolls."""
        got = self.w.eval("(function() local o = {} for id, m in pairs(" + rl + ".months) do "
                          "o[#o + 1] = table.concat({ id, m.need.n, m.need.won, m.greed.n, m.greed.won }, ',') end return table.concat(o, ';') end)()")
        return {x.split(",")[0]: tuple(int(v) for v in x.split(",")[1:]) for x in got.split(";") if x}

    def test_rolls_are_kept_by_month(self):
        """Joe, 2026-12-29: all-time extremes all end at 99 to 100; need and greed won month by month don't."""
        DEC, JAN = 1798650000, 1799500000        # 30 December 2026, 9 January 2027
        self.H.now = DEC
        self.enter()
        def roll(k, state, win):
            self.w.lua.execute(f"""local H = ... H.drops[{k}] = {{ itemHyperlink = "|Hitem:{k}::|h[Thing]|h", winner = {{}}, rollInfos = {{
                {{ isSelf = true, roll = 50, state = {state}, isWinner = {str(win).lower()} }},
                {{ isSelf = false, playerName = "Goonie Guuguu", roll = 60, state = {state}, isWinner = {str(not win).lower()} }} }} }}""", self.H)
            self.ev("LOOT_HISTORY_UPDATE_DROP", 2801, k)
        roll(1, 0, True), roll(2, 3, False), roll(3, 3, True)
        self.assertEqual(self.months(), {"2026-12": (1, 1, 2, 1)})
        self.H.now = JAN
        roll(4, 3, False)
        self.assertEqual(self.months(), {"2026-12": (1, 1, 2, 1), "2027-01": (0, 0, 1, 0)})
        self.assertEqual((self.rec("rolls.need.n"), self.rec("rolls.greed.n"), self.rec("rolls.greed.won")), (1, 3, 1), "the totals stay")

    def test_rolls_from_before_the_months_keep_a_place(self):
        """Every roll so far is from December 2026; a first look after that can't tell, so they go under earlier."""
        SEED = "R = { need = { n = 6, sum = 300, won = 4 }, greed = { n = 321, sum = 16000, won = 69 } } "
        for now, id in ((1798650000, "2026-12"), (1799500000, "earlier")):
            self.H.now = now
            self.w.run(SEED + "ns.Deeds.RollMonths(R) ns.Deeds.RollMonths(R)")
            self.assertEqual(self.months("R"), {id: (6, 4, 321, 69)}, "once, however often it's looked at")
        # rolls an older version counted in between are this month's
        self.w.run("R.greed.n, R.greed.won = 331, 70 ns.Deeds.RollMonths(R)")
        self.assertEqual(self.months("R"), {"earlier": (6, 4, 321, 69), "2027-01": (0, 0, 10, 1)})
        self.assertEqual(self.w.eval("R.need.sum"), 300)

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

    def raid(self, on=True):
        self.w.run("""H_raid = %s
            if not H_gii0 then
                H_gii0 = GetInstanceInfo
                GetInstanceInfo = function() if H_raid then return "Hyjal Summit", "raid", 1, "Normal", 20, 0, false, 2981 end return H_gii0() end
                IsInRaid = function() return true end
                local un, uc = UnitName, UnitClass
                UnitName = function(u) if u == "raid1" then return "Morgrath" elseif u == "raid2" then return H_two end return un(u) end
                UnitClass = function(u) if u == "raid1" or u == "raid2" then return "Mage", "MAGE" end return uc(u) end
            end""" % ("true" if on else "false"))
        self.ev("ZONE_CHANGED_NEW_AREA")

    def pull(self, enc, name, ok=1, secs=60):
        self.ev("ENCOUNTER_START", enc, name, 1, 20)
        self.w.advance(secs)
        self.H.dead = not ok                             # a wipe: you're down
        self.ev("ENCOUNTER_END", enc, name, 1, 20, ok)
        self.H.dead = False

    def group(self, size, raid=True):
        """A group of `size` in sight, you among them; H_down of them are dead."""
        self.w.run("""
            H_down, H_me, H_size, H_away, H_group = 0, false, %d, {}, %s
            local pre = H_group and "raid" or "party"
            local un, last = UnitName, H_group and H_size or H_size - 1
            local function N(u) local n = tonumber(u:match("^" .. pre .. "(%%d+)$")) return n and n <= last and n or nil end
            local function Me(u) return u == "player" or H_group and N(u) == H_size end
            IsInRaid = function() return H_group end
            UnitExists = function(u) return Me(u) or N(u) ~= nil end
            UnitIsUnit = function(u, v) return u == v or Me(u) and Me(v) end
            UnitName = function(u) if Me(u) then return un("player") end local n = N(u) return n and "Mate" .. string.char(64 + n) or un(u) end
            UnitIsConnected = function(u) return H_away[u] ~= "off" end
            UnitIsVisible = function(u) return H_away[u] == nil end
            -- the dead: you if H_me, and the first of the others
            UnitIsDeadOrGhost = function(u)
                if Me(u) then return H_me end
                return N(u) ~= nil and N(u) <= H_down - (H_me and 1 or 0)
            end
        """ % (size, "true" if raid else "false"))

    def tries(self, enc, name, dead, me, ok=0):
        self.w.run("H_down, H_me = 0, false")
        self.ev("ENCOUNTER_START", enc, name, 1, 20)
        self.w.advance(60)
        self.w.run(f"H_down, H_me = {dead}, {'true' if me else 'false'}")
        self.ev("ENCOUNTER_END", enc, name, 1, 20, ok)
        self.w.advance(5)
        return self.w.eval("ns.Deeds.Live().wipes")

    def test_a_raid_night_as_the_game_reported_it(self):
        # Hyjal, 2026-12-19, from the raid probe's log: each failed encounter,
        # how many of the raid were dead when it ended, and whether you were.
        # Four were wipes; the others got their dead up again on the spot.
        self.raid()
        self.group(18)
        for enc, name, dead, me, wipes in [
                (3342, "The Restoration of Ala'ro", 6, False, 0), (3343, "Tracker Stillwind", 17, True, 1),
                (3345, "Gharalis the Abyssal", 0, False, 1), (3346, "Kathris the Haunted", 16, True, 2),
                (3346, "Kathris the Haunted", 17, True, 3), (3346, "Kathris the Haunted", 17, True, 4),
                (3347, "Council of Thorns", 2, False, 4), (3347, "Council of Thorns", 3, False, 4)]:
            self.assertEqual(self.tries(enc, name, dead, me), wipes, (name, dead))
        self.raid(False)
        self.w.advance(RESUME + 60)
        X = self.rec("raids[2981]")
        self.assertEqual((X.wipes, X.bosses[3346].wipes, X.bosses[3343].wipes), (4, 3, 1))
        self.assertEqual(self.w.eval("ns.Deeds.Rec().raids[2981].bosses[3347]"), None)

    def test_a_dicey_pull_is_no_wipe(self):
        # Joe in Upper Blackrock Spire, 2026-12-27: a trash pull set a boss off,
        # many of the ten died, he and others lived, and the boss went back
        self.enter("Blackrock Spire")
        self.group(10)
        for dead in (5, 7, 8):
            self.assertEqual(self.tries(1, "Pyroguard Emberseer", dead, False), 0, dead)
        self.assertEqual(self.tries(1, "Pyroguard Emberseer", 7, True), 0, "you're down, three stand")
        self.assertEqual(self.tries(1, "Pyroguard Emberseer", 9, False), 1, "only you got away")
        self.assertEqual(self.tries(1, "Pyroguard Emberseer", 9, True), 2)
        self.assertEqual(self.w.eval("ns.Deeds.Live().wiped['Pyroguard Emberseer']"), 2)

    def trash(self, dead, me, secs=20):
        self.w.run("H_down, H_me = 0, false")
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(secs)
        self.w.run(f"H_down, H_me = {dead}, {'true' if me else 'false'}")
        if me:
            self.ev("PLAYER_DEAD")
        self.w.advance(12)
        return self.w.eval("ns.Deeds.Live().wipes")

    def test_a_wipe_on_trash_is_a_wipe(self):
        # Joe, 2026-12-29: the group wiped in the Upper Spire, no boss up, and the count stayed 0
        self.enter("Blackrock Spire")
        self.group(10)
        self.assertEqual(self.trash(7, True), 0, "you're down, three stand")
        self.assertEqual(self.trash(10, True), 1)
        self.w.advance(120)
        self.assertEqual(self.w.eval("ns.Deeds.Live().wipes"), 1, "counted once, however long you lie there")
        self.assertEqual(self.trash(9, False), 2, "only you got away")
        # you fall first and let go; the last ones, out of your sight by then, hold on for a while
        self.w.run("H_down, H_me = 0, false")
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.run("H_down, H_me = 4, true")
        self.ev("PLAYER_DEAD")
        self.w.run("H_far = {} for i = 1, 9 do H_far['raid' .. i] = 'far' end H_away = H_far")
        self.leave()
        self.w.advance(20)
        self.assertEqual(self.w.eval("ns.Deeds.Live().wipes"), 2, "they're still at it")
        self.w.run("H_down = 10")
        self.w.advance(3)
        self.assertEqual(self.w.eval("ns.Deeds.Live().wipes"), 3)
        self.assertIsNone(self.w.eval("next(ns.Deeds.Live().wiped or {})"), "no boss's")

    def test_a_boss_wipe_is_counted_once_however_late(self):
        self.enter("Blackrock Spire")
        self.group(10)
        self.w.run("H_down, H_me = 0, false")
        self.ev("ENCOUNTER_START", 1, "Warchief Rend Blackhand", 1, 10)
        self.w.run("H_down, H_me = 10, true")
        self.ev("PLAYER_DEAD")                           # all down before the game says the fight is over
        self.w.advance(8)
        self.ev("ENCOUNTER_END", 1, "Warchief Rend Blackhand", 1, 10, 0)
        self.w.advance(5)
        self.assertEqual(self.w.eval("ns.Deeds.Live().wipes"), 1)
        self.w.run("H_down, H_me = 0, false")
        self.ev("ENCOUNTER_START", 1, "Warchief Rend Blackhand", 1, 10)
        self.w.run("H_down, H_me = 6, true")
        self.ev("PLAYER_DEAD")
        self.ev("ENCOUNTER_END", 1, "Warchief Rend Blackhand", 1, 10, 0)   # it went back; four still ran
        self.w.advance(10)
        self.w.run("H_down = 10")
        self.w.advance(5)
        live = self.w.eval("ns.Deeds.Live()")
        self.assertEqual((live.wipes, live.wiped["Warchief Rend Blackhand"]), (2, 2))
        self.assertEqual([p.reset for p in self.db("run.pullLog").values()], [None, None])

    def mates(self, *names, left=False):
        """Your party from now on; left: you left the old group for it."""
        self.w.run("H_mates = { %s }" % ", ".join(f'"{n}"' for n in names) + """
            if not H_un then
                H_un = UnitName
                UnitName = function(u)
                    local n = tonumber(u:match("^party(%d)$"))
                    if n then return H_mates[n] end
                    return H_un(u)
                end
                UnitExists = function(u) local n = tonumber(u:match("^party(%d)$")) return u == "player" or n ~= nil and H_mates[n] ~= nil end
                GetNumGroupMembers = function() return #H_mates > 0 and #H_mates + 1 or 0 end
            end""")
        if left:
            self.ev("GROUP_LEFT", 1, "Party-1")
        self.ev("GROUP_ROSTER_UPDATE")

    def filed(self, name=289):
        self.gone()
        return self.rec(f"dg[{name}]")

    def test_a_new_group_is_a_new_run(self):
        # Joe, 2026-12-29: "im in a NEW run right now with different people and it didnt reset"
        self.w.run("H_dead = false UnitIsDeadOrGhost = function() return H_dead end")
        self.mates("Ann", "Bob", "Cid", "Dee")
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.ev("PARTY_KILL", "secret", "secret")
        self.boss("Rattlegore")
        self.w.advance(600)
        self.w.run("H_dead = true")
        self.ev("PLAYER_DEAD")
        self.leave()                                     # the group broke up at the graveyard
        self.w.run("H_dead = false")
        self.w.advance(300)
        self.mates("Wes", "Xan", "Yve", "Zoe", left=True)
        self.enter()
        live = self.w.eval("ns.Deeds.Live()")
        self.assertEqual((live.deaths, live.kills, len(list(live.bosses.values())), live.elapsed), (0, 0, 0, 0))
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(60)
        self.boss("Jandice Barov")
        d = self.filed()
        self.assertEqual((d.runs, d.deaths, d.kills), (2, 1, 1))
        self.assertEqual([list(e.bosses.values()) for e in d.log.values()], [["Rattlegore"], ["Jandice Barov"]])
        self.assertEqual([e.len for e in d.log.values()], [0, 60])

    def test_who_is_in_the_group_decides_once_it_is_whole(self):
        self.mates("Ann", "Bob", "Cid", "Dee")
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.boss("Rattlegore")
        self.leave()
        self.mates(left=True)
        self.w.advance(120)
        self.enter()                                     # alone at first, a fight at the door, then the new group
        self.ev("PLAYER_REGEN_DISABLED")
        self.w.advance(60)
        self.mates("Ann", "Xan", "Yve", "Zoe")
        self.boss("Vectus")
        d = self.filed()
        self.assertEqual((d.runs, [list(e.bosses.values()) for e in d.log.values()]), (2, [["Rattlegore"], ["Vectus"]]))
        self.assertEqual(d.log[2].len, 60)

    def test_replacements_and_a_reformed_group_are_the_same_run(self):
        self.mates("Ann", "Bob", "Cid", "Dee")
        self.enter()
        self.ev("PLAYER_REGEN_DISABLED")
        self.boss("Rattlegore")
        self.leave()
        self.w.advance(120)
        self.mates("Ann", "Xan", "Yve", "Zoe")           # three left, you two found others
        self.enter()
        self.leave()
        self.mates("Yve", "Ann", "Zoe", "Wes", left=True)    # made anew, mostly the same
        self.enter()
        self.boss("Vectus")
        self.assertEqual(self.filed().runs, 1)

    def test_a_reload_keeps_who_was_there(self):
        self.mates("Ann", "Bob", "Cid", "Dee")
        self.enter()
        self.assertTrue(self.db("run.with")["Ann"] is not None)
        self.assertIsNone(self.w.eval("ns.db.run.door"))
        self.ev("PLAYER_REGEN_DISABLED")
        self.boss("Rattlegore")
        self.gone()
        self.assertIsNone(self.w.eval("ns.Deeds.Rec().dg[289].log[1].with"))

    def test_a_wipe_counts_who_is_there(self):
        self.enter()
        self.group(5, raid=False)
        self.w.run("H_away.party3 = 'off' H_away.party4 = 'far'")   # offline, and in town since before the pull
        self.assertEqual(self.tries(1, "Rattlegore", 3, True), 1)
        self.w.run("H_away = {}")
        # the last two fall a moment after the game calls the fight over
        self.w.run("H_down, H_me = 0, false")
        self.ev("ENCOUNTER_START", 1, "Rattlegore", 1, 5)
        self.w.run("H_down, H_me = 3, true")
        self.ev("ENCOUNTER_END", 1, "Rattlegore", 1, 5, 0)
        self.assertEqual(self.w.eval("ns.Deeds.Live().wipes"), 1)
        self.w.run("H_down = 5")
        self.w.advance(5)
        self.assertEqual(self.w.eval("ns.Deeds.Live().wipes"), 2)
        # someone alive out of your sight, in the fight from the start
        self.w.run("H_down, H_me = 0, false")
        self.ev("ENCOUNTER_START", 1, "Rattlegore", 1, 5)
        self.w.run("H_down, H_me, H_away.party2, H_away.party3, H_away.party4 = 2, true, 'far', 'far', 'far'")
        self.ev("ENCOUNTER_END", 1, "Rattlegore", 1, 5, 0)
        self.w.advance(5)
        self.assertEqual(self.w.eval("ns.Deeds.Live().wipes"), 2)

    def test_a_fight_the_boss_left_is_kept_as_a_reset(self):
        self.enter()
        self.group(5, raid=False)
        self.tries(1, "Rattlegore", 2, False)
        self.tries(1, "Rattlegore", 5, True)
        self.tries(2, "Darkmaster Gandling", 0, False, ok=1)
        self.leave()
        self.w.run("H_p = ns.Deeds.Pulls(ns.Deeds.Rec().dg[289].log[1].pulls)")
        got = [(self.w.eval(f"H_p[{i}].kill"), self.w.eval(f"H_p[{i}].reset or false")) for i in (1, 2, 3)]
        self.assertEqual(got, [(False, True), (False, False), (True, False)])
        self.assertEqual(self.rec("dg[289].log[1].wipes"), 1)

    def test_a_run_keeps_its_pulls(self):
        self.enter()
        self.w.advance(30)
        t = int(self.H.now)
        self.pull(1, "Rattlegore", ok=0, secs=45)
        self.pull(1, "Rattlegore")
        self.pull(2, "Darkmaster Gandling")
        self.leave()
        self.w.run("H_p = ns.Deeds.Pulls(ns.Deeds.Rec().dg[289].log[1].pulls)")
        self.assertEqual(self.w.eval("#H_p"), 3)
        self.assertEqual([self.w.eval("H_p[1]." + k) for k in ("t", "dur", "kill", "enc", "name")], [t, 45, False, 1, "Rattlegore"])
        self.assertTrue(self.w.eval("H_p[2].kill"))

    def test_an_open_run_shows_before_it_closes(self):
        self.enter()
        self.w.advance(30)
        self.pull(1, "Rattlegore")
        self.leave()
        self.assertIsNone(self.rec("dg[289]"), "not filed yet")
        self.w.run("H_v = ns.Deeds.View(ns.Deeds.Rec())")
        self.assertEqual(self.w.eval("H_v.dg[289].runs"), 1)
        self.assertTrue(self.w.eval("H_v.dg[289].log[1].open"))
        self.assertIsNone(self.rec("dg[289]"), "reading it files nothing")
        # what the journal and an alt read is the saved account data alone
        self.w.run("ns.ChronDungeons.state.who = 'all' H_g = ns.ChronDungeons.Gather()")
        self.assertEqual(self.w.eval("H_g.dg[289].runs"), 1)
        self.w.advance(RESUME + 60)
        self.assertIsNone(self.rec("open"))
        self.assertEqual(self.w.eval("ns.Deeds.View(ns.Deeds.Rec()).dg[289].runs"), 1, "counted once, not twice")
        self.assertIsNone(self.w.eval("ns.Deeds.View(ns.Deeds.Rec()).dg[289].log[1].open"))

    def test_a_raid_night_is_one_night_through_long_breaks(self):
        self.raid()
        self.pull(3337, "Bandalar, Summit Guardian", ok=0)
        self.pull(3337, "Bandalar, Summit Guardian")
        self.raid(False)
        self.w.advance(45 * 60)
        self.w.run("H_two = 'Latecomer'")
        self.raid()
        self.pull(3338, "Old Gloomlurker")
        self.raid(False)
        self.w.advance(RESUME + 60)
        X = self.rec("raids[2981]")
        self.assertEqual((X.nights, X.wipes, self.w.eval("#ns.Deeds.Rec().raids[2981].log")), (1, 1, 1))
        self.assertEqual((X.bosses[3337].name, X.bosses[3337].n, X.bosses[3337].wipes), ("Bandalar, Summit Guardian", 1, 1))
        self.assertEqual(self.w.eval("#ns.Deeds.Pulls(ns.Deeds.Rec().raids[2981].log[1].pulls)"), 3)
        self.assertEqual(self.rec("raids[2981].log[1].roster"), "Latecomer;MAGE,Morgrath;MAGE")
        # out of the dungeon totals, still on its own page
        self.w.run("ns.ChronDungeons.state.who = 'me' H_g = ns.ChronDungeons.Gather()")
        self.assertEqual((self.w.eval("H_g.runs"), self.w.eval("H_g.bosses"), self.w.eval("H_g.dg[2981].runs")), (0, 0, 1))
        self.assertIsNone(self.w.eval("H_g.dg[2981].best"))

    def test_a_death_is_put_down_to_the_boss_it_was_on(self):
        self.enter()
        self.w.advance(30)
        self.ev("PLAYER_DEAD")                           # on the way: no boss's
        self.ev("ENCOUNTER_START", 1, "Rattlegore", 1, 5)
        self.w.advance(20)
        self.ev("PLAYER_DEAD")
        self.ev("ENCOUNTER_END", 1, "Rattlegore", 1, 5, 0)
        self.pull(1, "Rattlegore")
        self.pull(2, "Darkmaster Gandling")
        self.gone()
        d = self.rec("dg[289]")
        self.assertEqual(d.deaths, 2)
        self.assertEqual((d.bdeaths["Rattlegore"], d.bdeaths["Darkmaster Gandling"]), (1, None))
        self.assertEqual(d.log[1].bdeaths["Rattlegore"], 1)
        self.w.run("H_v = ns.Deeds.View(ns.Deeds.Rec())")
        self.assertEqual(self.w.eval("H_v.dg[289].bdeaths['Rattlegore']"), 1)

    def test_a_raid_death_is_put_down_to_its_boss(self):
        self.raid()
        self.ev("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 1, 20)
        self.w.advance(20)
        self.ev("PLAYER_DEAD")
        self.ev("ENCOUNTER_END", 3337, "Bandalar, Summit Guardian", 1, 20, 0)
        self.pull(3337, "Bandalar, Summit Guardian")
        self.raid(False)
        self.w.advance(RESUME + 60)
        self.assertEqual(self.rec("raids[2981].bosses[3337].deaths"), 1)
        self.w.run("H_v = ns.Deeds.View(ns.Deeds.Rec())")
        self.assertEqual(self.w.eval("H_v.dg[2981].bdeaths['Bandalar, Summit Guardian']"), 1)

    def test_every_run_keeps_a_line_when_its_details_are_gone(self):
        """3.10.5: the run log holds the latest few; the history keeps one short line for each run."""
        self.enter()
        self.boss("Rattlegore")
        self.boss("Darkmaster Gandling")
        self.gone()
        self.assertEqual(self.w.eval("#ns.Deeds.Rec().dg[289].hist"), 1)
        # an older record without lines starts from the runs its log still has
        self.w.run("local d = ns.Deeds.Rec().dg[289] d.hist = nil for i = 1, 3 do table.insert(d.log, 1, { t = 1000 - i, len = 600 + i, bosses = { 'Rattlegore' }, deaths = 1, gold = 5 }) end")
        self.w.advance(3600)
        self.enter()
        self.boss("Darkmaster Gandling")
        self.gone()
        self.assertEqual(self.w.eval("#ns.Deeds.Rec().dg[289].hist"), 5)
        self.w.run("H_h = ns.Deeds.Hist(ns.Deeds.Rec().dg[289])")
        self.assertEqual(self.w.eval("#H_h"), 5)
        ts = [self.w.eval(f"H_h[{i}].t") for i in range(1, 6)]
        self.assertTrue(ts == sorted(ts) or ts == sorted(ts, reverse=True), ts)
        self.assertIn(601, [self.w.eval(f"H_h[{i}].len") for i in range(1, 6)])
        # shared records stay as they were: no line leaves this computer
        self.assertNotIn("hist", self.w.eval("ns.DgShare.Pack(ns.Deeds.Rec())"))

    def test_a_campaign_lists_a_raid_night_once(self):
        row = lambda: tuple(self.w.eval("table.concat(ns.ChronCampaigns.RunsRow(ns.db.campaign), '|')").split("|"))
        self.w.run("ns.db.campaign.start = time() - 1")
        self.raid()
        self.w.advance(1800)
        self.pull(3337, "Bandalar, Summit Guardian")
        self.raid(False)
        self.w.advance(45 * 60)
        self.raid()
        self.assertEqual(row(), ("Raids", "1 night"), "back in: still the one night")
        self.w.advance(1800)
        self.pull(3338, "Old Gloomlurker")
        self.raid(False)
        self.w.advance(RESUME + 60)
        self.assertEqual(self.w.eval("#ns.db.deeds"), 4, "both visits are still saved")   # two doors, two bosses
        self.assertEqual(self.w.eval("#ns.ChronCampaigns.Deeds(ns.db.campaign)"), 1)
        e = self.w.eval("ns.ChronCampaigns.Deeds(ns.db.campaign)[1]")
        self.assertTrue(e.what.startswith("1h 0") and e.what.endswith("2 bosses slain"), e.what)
        self.assertEqual(row(), ("Raids", "1 night"))
        # a second night with the same boss, and a dungeon
        self.raid()
        self.pull(3337, "Bandalar, Summit Guardian")
        self.raid(False)
        self.w.advance(RESUME + 60)
        self.assertEqual(row(), ("Raids", "2 nights"))
        self.enter()
        self.boss("Darkmaster Gandling")
        self.leave()
        self.assertEqual(row(), ("Dungeons", "1 run, 2 raids"))

    def test_the_same_raid_boss_again_is_another_night(self):
        for _ in range(2):
            self.raid()
            self.pull(3337, "Bandalar, Summit Guardian")
            self.raid(False)
            self.w.advance(RESUME + 60)
        self.assertEqual(self.rec("raids[2981].nights"), 2)
        self.assertEqual(self.rec("raids[2981].bosses[3337].n"), 2)

    def test_a_raid_night_keeps_all_its_loot(self):
        self.raid()
        for k in range(1, 73):
            if k % 9 == 1:
                self.pull(3300 + k, f"Boss {k // 9 + 1}")
            self.w.lua.execute(f'''local H = ... H.drops[{k}] = {{ itemHyperlink = "|cffa335ee|Hitem:{k}::|h[Thing]|h|r",
                winner = {{ playerName = "Shazzra", playerClass = "PRIEST" }}, rollInfos = {{}} }}''', self.H)
            self.ev("LOOT_HISTORY_UPDATE_DROP", 3300 + (k - 1) // 9 * 9 + 1, k)
        self.assertEqual(int(self.w.eval("#ns.db.run.drops")), 72)
        self.assertEqual(self.w.eval("ns.db.run.drops[1].boss"), "Boss 1")

    def test_after_ten_nights_a_called_item_keeps_its_leader_its_winner_and_you(self):
        """As with the drops: everyone's rolls for the last ten nights, the outcome for all fifty."""
        for night in range(12):
            self.raid()
            self.pull(3300, "Chillhowl")
            self.w.run("""local me = ns.myFull or ns.myName
                ns.Deeds.OnCall({ t = time(), item = "|Hitem:1::|h[Head]|h", winner = "Winner W", n = 4, roll = 5,
                    all = { "Leader L;MAGE;99;100;", "Other O;MAGE;80;100;", "Winner W;MAGE;50;100;", me .. ";DRUID;5;100;" } })""")
            self.raid(False)
            self.ev("ZONE_CHANGED_NEW_AREA")
            self.w.advance(RESUME + 60)
            self.H.now = self.H.now + 86400          # (advancing a day tick by tick takes 12 s)
        log = "raids[2981].log"
        self.assertEqual(int(self.w.eval("#ns.Deeds.Rec()." + log)), 12)
        self.assertEqual(int(self.w.eval(f"#ns.Deeds.Rec().{log}[12].calls[1].all")), 4)
        self.assertEqual(int(self.w.eval(f"#ns.Deeds.Rec().{log}[1].calls[1].all")), 3)
        self.assertEqual(int(self.w.eval(f"ns.Deeds.Rec().{log}[1].calls[1].n")), 4, "how many rolled stays")

    def test_ravus_and_darlissa_by_either_name(self):
        for name in ("Ravus and Darlissa", "Torment of the Sayaad"):
            self.assertEqual(self.w.eval(f"ns.DungeonLore.RaidBoss(3052, '{name}')"), "Ravus and Darlissa")
        self.assertEqual(self.w.eval("ns.DungeonLore.RaidBoss(3052, 'Chillhowl')"), "Chillhowl")

    def test_old_raid_visits_become_nights_once(self):
        self.w.run("""
            local t = time() - 86400
            ns.db.deeds = { { k = "boss", dg = 2981, name = "Old Gloomlurker", enc = 3338, t = t + 600 } }
            ns.Deeds.Rec().raidsFrom = nil
            ns.Deeds.Rec().dg[2981] = { name = "Hyjal Summit", runs = 2, kills = 9, deaths = 1, wipes = 1, first = t, last = t + 7000, best = 900,
                bosses = { ["Old Gloomlurker"] = 1, Two = 1 }, bwipes = { Three = 1 }, bfast = { ["Old Gloomlurker"] = 200 },
                log = { { t = t, len = 900, door = 5000, clear = true, bosses = { "Old Gloomlurker" }, kills = 4, deaths = 1, wipes = 1, coin = 5, gold = 5,
                          party = {}, drops = { { item = "x", all = { "Mic Hael;WARLOCK;93;need" } } } },
                        { t = t + 7000, len = 800, door = 1000, clear = true, bosses = { "Two" }, kills = 5, deaths = 0, wipes = 0, party = {} } } }
        """)
        for _ in range(2):
            self.ev("PLAYER_ENTERING_WORLD", False, True)
        X = self.rec("raids[2981]")
        self.assertEqual((X.nights, X.kills, X.gold, X.bosses[3338].best, X.bosses["Three"].wipes), (1, 9, 5, 200, 1))
        self.assertEqual(self.rec("raids[2981].log[1].roster"), "Mic Hael;WARLOCK")
        self.assertEqual(self.rec("dg[2981].runs"), 2, "the visits stay as they were")
        # a later kill with an ID takes over an entry known only by name
        self.raid()
        self.pull(3340, "Three")
        self.raid(False)
        self.w.advance(RESUME + 60)
        self.assertIsNone(self.rec("raids[2981].bosses.Three"))
        self.assertEqual((self.rec("raids[2981].bosses[3340].n"), self.rec("raids[2981].bosses[3340].wipes")), (1, 1))

    def test_an_error_in_a_raid_night_holds_the_visit(self):
        self.raid()
        self.pull(3337, "Bandalar, Summit Guardian")
        self.w.run("ns.Deeds.Rec().raids = setmetatable({}, { __newindex = function() error('boom') end })")
        self.raid(False)
        self.w.advance(RESUME + 60)
        self.assertEqual(self.w.eval("#ns.db.runsHeld"), 1)
        self.assertIsNone(self.rec("dg[2981]"))
        self.w.run("ns.Deeds.Rec().raids = nil")
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.assertEqual(self.rec("raids[2981].nights"), 1)


BAGS = r'''
local H = ...
H.bag, H.loot = {}, {}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
    GetContainerItemInfo = function(b, s)
        local v = b == 0 and H.bag[s]
        return v and { itemID = v[1], stackCount = v[2], hyperlink = "|cff1eff00|Hitem:" .. v[1] .. "::|h[Item " .. v[1] .. "]|h|r" } or nil
    end,
}
GetNumLootItems = function() return #H.loot end
GetLootSlotLink = function(i) local v = H.loot[i] return v and ("|cff1eff00|Hitem:" .. v[1] .. "::|h[Item " .. v[1] .. "]|h|r") end
GetLootSlotInfo = function(i) local v = H.loot[i] if v then return 1, "Item " .. v[1], v[2] end end
GetLootSourceInfo = function(i) return H.loot[i] and H.from, 1 end
'''


class LootCount(unittest.TestCase):
    """What a run (and the open world) counts as looted: worn gear moving in and
    out of the bags isn't, nor is what comes out of a disenchant."""
    RING, SWORD, ORE, DUST, SHARD = 7001, 7002, 7003, 10940, 10978
    PRICE = {RING: 1000, SWORD: 3000, ORE: 50, DUST: 7, SHARD: 11}

    ev, db, enter, leave, gone = Deeds.ev, Deeds.db, Deeds.enter, Deeds.leave, Deeds.gone

    def setUp(self):
        Deeds.setUp(self)
        self.w.lua.execute(BAGS, harness_H(self.w))
        for k, v in self.PRICE.items():
            self.H.price[k] = v
        self.H.gear[11] = self.RING
        self.H.gear[16] = self.SWORD
        self.ev("BAG_UPDATE_DELAYED")
        self.enter()

    def goods(self):
        self.w.advance(5)                                # whatever was held back is settled
        return self.db("run.goods") or 0

    def world(self):
        self.w.advance(5)
        return self.db("worldSession.goods") or 0

    def bag(self, slot, item=None, n=1):
        self.H.bag[slot] = self.w.lua.table(item, n) if item else None

    def bags(self):
        self.ev("BAG_UPDATE_DELAYED")

    def worn(self, slot, item=None, say=True):
        self.H.gear[slot] = item
        if say:
            self.ev("PLAYER_EQUIPMENT_CHANGED", slot, item is None)

    # -- gear -------------------------------------------------------------

    def test_a_piece_taken_off_is_not_loot(self):
        # in the bag and off the slot in one go
        self.H.gear[11] = None
        self.bag(1, self.RING)
        self.bags()
        self.ev("PLAYER_EQUIPMENT_CHANGED", 11, True)
        self.assertEqual(self.goods(), 0)

    def test_a_piece_in_the_bag_while_the_slot_still_shows_it(self):
        self.bag(1, self.RING)
        self.bags()
        self.w.advance(0.3)
        self.worn(11)
        self.assertEqual(self.goods(), 0)

    def test_a_piece_off_the_slot_before_it_is_in_the_bag(self):
        self.worn(11)
        self.bags()                                      # a bag update with the ring nowhere
        self.w.advance(0.5)
        self.bag(1, self.RING)
        self.bags()
        self.assertEqual(self.goods(), 0)

    def test_a_slot_read_late_with_no_event_after(self):
        self.ev("PLAYER_EQUIPMENT_CHANGED", 11, True)    # said, but the slot still reads the ring
        self.bag(1, self.RING)
        self.bags()
        self.worn(11, say=False)
        self.assertEqual(self.goods(), 0)

    def test_swapping_back_and_forth_nets_to_zero(self):
        self.bag(1, self.ORE)                            # looted: a second weapon to swap with
        self.bags()
        self.assertEqual(self.goods(), 50)
        for order in range(6):
            off, on = (self.SWORD, self.ORE) if order % 2 == 0 else (self.ORE, self.SWORD)
            if order < 2:                                # bag first
                self.bag(1, off); self.bags(); self.worn(16, on)
            elif order < 4:                              # slot first
                self.worn(16, on); self.bag(1); self.bags(); self.bag(1, off); self.bags()
            else:                                        # quicker than anything can settle
                self.worn(16, on); self.bag(1, off); self.bags(); self.w.advance(0.1)
                self.worn(16, off); self.bag(1, on); self.bags(); self.w.advance(0.1)
                self.worn(16, on); self.bag(1, off); self.bags()
        self.assertEqual(self.goods(), 50)

    def test_loot_of_something_you_wear_still_counts(self):
        self.bag(1, self.RING)                           # a second ring drops
        self.bags()
        self.assertEqual(self.goods(), 1000)
        self.worn(12, self.RING); self.bag(1); self.bags()   # on it goes, beside the first
        self.assertEqual(self.goods(), 1000)
        self.worn(11); self.worn(12)                     # both off, and a third looted at that moment
        self.bag(1, self.RING); self.bag(2, self.RING); self.bag(3, self.RING)
        self.bags()
        self.assertEqual(self.goods(), 2000)

    def test_a_destroyed_piece_hides_no_later_loot(self):
        self.worn(11)                                    # off the slot, and never in the bags
        self.w.advance(10)
        self.bag(1, self.RING)
        self.bags()
        self.assertEqual(self.goods(), 1000)

    def test_a_hidden_slot_is_not_an_empty_one(self):
        self.w.run("""local real = issecretvalue
            HID = {} issecretvalue = function(v) return v == HID or (real and real(v)) or false end""")
        self.w.run("local g = GetInventoryItemID GetInventoryItemID = function(u, s) if HIDE then return HID end return g(u, s) end HIDE = true")
        self.ev("PLAYER_EQUIPMENT_CHANGED", 11, False)
        self.bag(1, self.RING)                           # a real drop while the slots can't be read
        self.bags()
        self.assertEqual(self.goods(), 1000)

    def test_a_bag_taken_off_is_not_loot(self):
        self.H.gear[20] = self.ORE
        self.ev("PLAYER_EQUIPMENT_CHANGED", 20, False)
        self.w.advance(5)
        self.H.gear[20] = None
        self.bag(1, self.ORE)
        self.bags()
        self.assertEqual(self.goods(), 0)

    def test_a_piece_taken_off_first_thing_after_a_reload(self):
        self.H.gear[13] = 7004                           # worn since before, and never seen by a bag update
        self.H.price[7004] = 900
        self.ev("PLAYER_ENTERING_WORLD", False, True)
        self.H.gear[13] = None
        self.bag(1, 7004)
        self.bags()
        self.assertEqual(self.goods(), 0)

    def test_other_loot_counts_at_once(self):
        self.bag(1, self.ORE, 3)
        self.bags()
        self.assertEqual(self.db("run.goods"), 150)

    # -- disenchanting ----------------------------------------------------

    def lootable(self, source, *items):
        self.H["from"] = source
        self.H.loot = self.w.lua.table(*[self.w.lua.table(i, n) for i, n in items])

    def cast(self, spell=13262):
        self.ev("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", spell)

    def window(self, item, auto=True):
        self.ev("LOOT_READY", auto)
        self.ev("LOOT_OPENED", auto, item)

    def close(self):
        self.lootable(None)
        self.ev("LOOT_CLOSED")

    def disenchant(self, order="closed last"):
        """Slot 1 holds a looted sword; it turns into two dust and a shard."""
        self.bag(1, self.SWORD)
        self.bags()
        self.lootable("Item-1-0-400000001", (self.DUST, 2), (self.SHARD, 1))
        if order == "cast last":
            self.window(True); self.cast()
        else:
            self.cast(); self.window(True)
        def bagged():
            self.bag(1, self.DUST, 2); self.bag(2, self.SHARD)
            self.bags()
        if order == "closed first":
            self.close(); self.w.advance(0.5); bagged()
        elif order == "one by one":
            self.bag(1, self.DUST, 2); self.bags(); self.w.advance(4)
            self.bag(2, self.SHARD); self.bags(); self.close()
        else:
            bagged(); self.close()

    def test_a_disenchant_counts_the_item_and_not_the_dust(self):
        for i, order in enumerate(("closed last", "closed first", "one by one", "cast last")):
            with self.subTest(order):
                self.bag(1); self.bag(2); self.bags()
                self.disenchant(order)
                self.assertEqual(self.goods(), 3000 * (i + 1))

    def test_the_same_in_the_open_world(self):
        self.gone()
        was = self.world()
        self.disenchant()
        self.assertEqual(self.world() - was, 3000)
        self.worn(11); self.bag(3, self.RING); self.bags()
        self.assertEqual(self.world() - was, 3000)

    def test_a_disenchant_without_a_source_or_item_flag(self):
        for source in ("Player-1-00000001", "", None):   # named otherwise, or not at all
            with self.subTest(source):
                self.bag(1); self.bags()
                self.lootable(source, (self.DUST, 2))
                self.cast(); self.window(False)
                self.bag(1, self.DUST, 2); self.bags(); self.close()
                self.assertEqual(self.goods(), 0)

    def test_an_interrupted_cast_changes_nothing(self):
        self.ev("UNIT_SPELLCAST_SENT", "player", "", "Cast-1", 13262)
        self.ev("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-1", 13262)
        self.lootable("Creature-0-1-209-1-7272-0000000001", (self.DUST, 2))
        self.window(False)
        self.bag(1, self.DUST, 2); self.bags(); self.close()
        self.assertEqual(self.goods(), 14)

    def test_a_creature_looted_right_after_the_cast_counts(self):
        self.cast()                                      # nothing came of it (a full bag)
        self.lootable("Creature-0-1-209-1-7272-0000000001", (self.DUST, 2))
        self.window(False)
        self.bag(1, self.DUST, 2); self.bags(); self.close()
        self.assertEqual(self.goods(), 14)

    def test_loot_straight_after_a_disenchant_counts(self):
        # dust from a creature, bagged in the same update as the disenchant's
        self.lootable("Item-1-0-400000001", (self.DUST, 2))
        self.cast(); self.window(True); self.close()
        self.lootable("Creature-0-1-209-1-7272-0000000001", (self.DUST, 3), (self.ORE, 1))
        self.window(False)
        self.bag(1, self.DUST, 5); self.bag(2, self.ORE); self.bags(); self.close()
        self.assertEqual(self.goods(), 3 * 7 + 50)

    def test_dust_left_in_the_window_is_forgotten(self):
        self.lootable("Item-1-0-400000001", (self.DUST, 2))
        self.cast(); self.window(True); self.close()     # nothing taken
        self.w.advance(10)
        self.bag(1, self.DUST, 2); self.bags()
        self.assertEqual(self.goods(), 14)

    def test_someone_elses_or_another_spell_is_no_disenchant(self):
        for unit, spell in (("party1", 13262), ("player", 133)):
            self.ev("UNIT_SPELLCAST_SUCCEEDED", unit, "Cast-1", spell)
        self.lootable("Item-1-0-400000001", (self.ORE, 1))    # a lockbox
        self.window(True)
        self.bag(1, self.ORE); self.bags(); self.close()
        self.assertEqual(self.goods(), 50)


if __name__ == "__main__":
    unittest.main(verbosity=1)
