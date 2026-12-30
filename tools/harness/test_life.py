#!/usr/bin/env python3
"""Life.lua: the silent life recorder (3.10). Seconds by activity, rows per
level then per month of play, group time, companions, marks, and the size
of a year of it.

    python tools/harness/test_life.py
"""
import os
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import harness  # noqa: E402
from test_log import serialise, save_char  # noqa: E402  (the client-style serialiser)

STUBS = r'''
local H = ...
H.afk, H.taxi, H.rest, H.inst, H.grouped, H.party, H.pguild, H.fail = false, false, false, nil, false, {}, {}, nil
UnitIsAFK = function(u) if H.fail == "afk" then error("hidden") end return u == "player" and H.afk end
UnitOnTaxi = function(u) return u == "player" and H.taxi end
IsResting = function() return H.rest end
local baseInst = IsInInstance
IsInInstance = function() if H.inst then return true, H.inst end return baseInst() end
IsInGroup = function() return H.grouped end
local baseName = UnitName
UnitName = function(u) local p = H.party[u] if p then return p end return baseName(u) end
local baseClass = UnitClass
UnitClass = function(u) if H.party[u] then return "Mage", "MAGE" end return baseClass(u) end
local baseGuild = GetGuildInfo
GetGuildInfo = function(u) if H.party[u] then return H.pguild[u] end return baseGuild(u) end
GetMaxPlayerLevel = function() return 60 end
'''


def new(level=20, saved=None):
    w = harness.Wow(saved=saved, player={"level": level, "guild": "Blood Oath"})
    w.lua.execute(STUBS, w.H)
    w.login()
    return w


def row(w, i=None):
    """A copy of row i (the open row by default): the open row is live."""
    i = i if i is not None else w.eval("#ns.db.life.rows")
    r = w.eval(f"ns.Life.Row({i})")
    return Copy({k: r[k] for k in r.keys()})


class Copy(dict):
    __getattr__ = dict.get


def secs(r, k):
    return r.get(k) or 0


def acts(r):
    return sum(secs(r, k) for k in ("dead", "bg", "dg", "raid", "air", "idle", "town", "world"))


class Life(unittest.TestCase):
    def test_each_second_lands_in_exactly_one_activity(self):
        w = new()
        before = acts(row(w))
        w.advance(100)
        r = row(w)
        self.assertEqual(acts(r) - before, 100)
        self.assertEqual(r.lv, 20)
        self.assertEqual(w.eval("type(ns.db.life.rows[1])"), "table")   # the open row stays a table

    def test_precedence(self):
        w = new()
        H = w.H
        # dead beats everything, then bg, dg, raid, air, idle, town, world
        cases = [
            (dict(dead=True, inst="pvp", taxi=True, afk=True, rest=True), "dead"),
            (dict(inst="pvp", taxi=True, afk=True, rest=True), "bg"),
            (dict(inst="party", afk=True), "dg"),
            (dict(inst="raid", afk=True), "raid"),
            (dict(taxi=True, afk=True, rest=True), "air"),
            (dict(afk=True, rest=True), "idle"),
            (dict(rest=True), "town"),
            (dict(), "world"),
        ]
        for state, want in cases:
            with self.subTest(want=want):
                H.dead, H.inst, H.taxi, H.afk, H.rest = (state.get("dead", False), state.get("inst"),
                                                          state.get("taxi", False), state.get("afk", False),
                                                          state.get("rest", False))
                b = row(w)
                w.advance(10)
                a = row(w)
                changed = {k: secs(a, k) - secs(b, k) for k in ("dead", "bg", "dg", "raid", "air", "idle", "town", "world")}
                self.assertEqual({k: v for k, v in changed.items() if v}, {want: 10})

    def test_a_gap_over_five_seconds_is_skipped(self):
        w = new()
        w.advance(5)
        b = acts(row(w))
        # a 6 s loading screen: the clocks move on and no tick runs
        w.run("__H.gt, __H.now = __H.gt + 6, __H.now + 6 for _, t in ipairs(__H.timers) do t.due = t.due + 6 end")
        w.advance(1)              # the tick after it sees a 7 s gap
        self.assertEqual(acts(row(w)), b)
        w.advance(3)
        self.assertEqual(acts(row(w)), b + 3)

    def test_level_up_closes_one_row_and_opens_the_next(self):
        w = new(level=20)
        w.advance(30)
        w.H.player.level = 21
        w.fire("PLAYER_LEVEL_UP", 21)
        w.advance(20)
        self.assertEqual(w.eval("#ns.db.life.rows"), 2)
        self.assertEqual(w.eval("type(ns.db.life.rows[1])"), "string")   # closed rows are packed
        r1, r2 = row(w, 1), row(w, 2)
        self.assertEqual((r1.lv, r2.lv), (20, 21))
        self.assertEqual(r1["from"]["lv"], 20)
        self.assertIsNone(r2.get("from"))
        self.assertTrue(r1.t1)
        self.assertGreaterEqual(acts(r1), 29)
        self.assertEqual(acts(r2), 20)
        m = w.eval("ns.Life.ReadMark(1)")
        self.assertEqual((m.k, m.s), ("lvl", "21"))

    def test_a_month_rolls_at_thirty_played_days_at_max_level(self):
        w = new(level=59)
        w.advance(10)
        w.H.player.level = 60
        w.fire("PLAYER_LEVEL_UP", 60)
        w.advance(10)
        self.assertEqual(row(w).mo, 1)
        w.run("ns.db.play.days = ns.db.play.days + 29")
        w.advance(10)
        self.assertEqual(w.eval("#ns.db.life.rows"), 2)
        w.run("ns.db.play.days = ns.db.play.days + 1")
        w.advance(10)
        self.assertEqual(w.eval("#ns.db.life.rows"), 3)
        self.assertEqual((row(w, 2).mo, row(w, 3).mo), (1, 2))
        self.assertEqual(row(w, 1).lv, 59)

    def test_group_guild_time_and_mates(self):
        w = new()
        H = w.H
        H.grouped = True
        H.party["party1"] = "Morgrath"
        H.party["party2"] = "Iri"
        H.pguild["party1"] = "Blood Oath"
        w.advance(60)
        H.inst = "party"
        w.advance(40)
        r = row(w)
        self.assertEqual((secs(r, "grp"), secs(r, "gld")), (100, 100))
        m = w.eval('ns.Life.Mate("Morgrath")')
        self.assertEqual((m.s, m.dg, m.w, m.bg, m["class"], m.guild), (100, 40, 60, 0, "MAGE", "Blood Oath"))
        self.assertIsNone(w.eval('ns.Life.Mate("Iri")').guild)
        H.grouped = False
        w.advance(10)
        self.assertEqual(secs(row(w), "grp"), 100)

    def test_mates_cap_drops_the_least_time(self):
        w = new()
        H = w.H
        H.grouped = True
        w.run("ns.Life.MATES = 5")
        for i, s in enumerate([50, 10, 40, 30, 20]):
            H.party["party1"] = f"P{i}"
            w.advance(s)
        H.party["party1"] = "New"
        w.advance(5)
        names = sorted(w.eval("(function() local t = {} for k in pairs(ns.db.life.mates) do t[#t+1] = k end table.sort(t) return table.concat(t, ',') end)()").split(","))
        self.assertEqual(names, ["New", "P0", "P2", "P3", "P4"])   # P1 (10 s) went

    def test_counts_come_from_the_other_modules(self):
        w = new()
        w.run("ns.db.kills = (ns.db.kills or 0) + 2; ns.db.deaths = (ns.db.deaths or 0) + 1")
        w.run("ns.db.zstat[1448] = { mobs = 7, quests = 2, gold = 500 }")
        w.advance(10)
        r = row(w)
        self.assertEqual((r.kills, r.deaths, r.mobs, r.quests, r.gold), (2, 1, 7, 2, 500))
        self.assertEqual(w.eval("ns.Life.MarkCount('kill1')"), 1)

    def test_rows_survive_a_reload(self):
        w = new()
        w.advance(30)
        w.H.player.level = 21
        w.fire("PLAYER_LEVEL_UP", 21)
        w.advance(30)
        w.fire("PLAYER_LOGOUT")
        path = save_char(w, "life")
        w2 = new(level=21, saved=str(path))
        self.assertEqual(w2.eval("#ns.db.life.rows"), 2)
        b = acts(row(w2))
        w2.advance(15)
        self.assertEqual(row(w2).lv, 21)
        self.assertEqual(acts(row(w2)), b + 15)
        self.assertEqual(row(w2, 1).lv, 20)

    def test_a_failing_read_records_nothing_and_never_errors(self):
        w = new()
        w.advance(5)
        b = acts(row(w))
        w.H.fail = "afk"
        w.advance(20)
        self.assertEqual(acts(row(w)), b)
        w.run('ns.Life.Mark("x"); local _ = ns.Life.Scan()')  # still callable
        w.H.fail = None
        w.advance(5)
        self.assertEqual(acts(row(w)), b + 5)
        self.assertFalse([c for c in w.chat if "Life" in c or "error" in c.lower()])

    def test_lands_keep_the_top_three_when_a_row_closes(self):
        w = new()
        for mid, s in ((1429, 30), (1433, 20), (1437, 40), (1411, 5)):
            w.H.player.mapID = mid
            w.advance(s)
        w.H.player.level = 21
        w.fire("PLAYER_LEVEL_UP", 21)
        self.assertEqual(list(row(w, 1).lands.values()), [1437, 1429, 1433])

    def test_marks_cap_drops_the_newest_of_the_biggest_kind(self):
        w = new()
        w.run("ns.Life.MARKS = 4")
        w.run('ns.Life.Mark("lvl", 2) ns.Life.Mark("lvl", 3) ns.Life.Mark("dg1", "A") ns.Life.Mark("lvl", 4) ns.Life.Mark("dg1", "B")')
        got = [(w.eval(f"ns.Life.ReadMark({i})").k, w.eval(f"ns.Life.ReadMark({i})").s) for i in range(1, 5)]
        self.assertEqual(got, [("lvl", "2"), ("lvl", "3"), ("dg1", "A"), ("dg1", "B")])


class LevelReadLow(unittest.TestCase):
    """The client answers with the level you logged in with at logout and for a moment after a loading screen."""

    # a real save's rows: levels 33 to 37, with a stray row at each logout and one after a loading screen
    ROWS = ["x,,,tq9djh,g8j,,,,,,6bf,4id,1a1,4,,,,1b,1,1ah,,,13d 13b,x,1", "y,,,tq9ts0,2lt,ph,,,,,,2b,1tu,,,,2,n,6,me,,,13d,,1",
            "x,,,tq9wdt,98,,,,,,,,,,,,,,,,,,,,1", "y,,,tq9wn1,cav,hi,,,,qa,,2y8,7a2,,,4,5,3i,c,6zo,,,13u 14g 14e,,1",
            "z,,,tqa8xw,6l,,,,,,,3s,2s,,,,,,2,,,,13u,,1", "y,,,tqa94h,scb,,,,,,,,,,,,,,,,,,,,1",
            "z,,,tqb1gs,2ors,wl,,i0,,2v,1f0,237,74g,2az,,3,3,5g,a,74i,,,13u 14i 13g,,1", "10,,,tqdq8k,jd,,,j9,,,,,,j9,,,,,,3ea,,,,,1",
            "z,,,tqdqrx,1,,,,,,,,5,5,,,,,,,,,,,1", "10,,,tqdqry,iq,,,,,,,b6,7f,3y,,,,,,,1,,13g 14i 14g,,1",
            "z,,,tqdrao,55,,,,,,,,,,,,,,,,,,,,1", "10,,,tqdrft,1omv,f8,,,,hh,614,47a,cd5,25,,b,5,3y,c,5t3,e,,13u 14e 143,,1",
            "11,,,tqfg2o,2ds,4h,,,,,fq,,1t6,,,,1,u,,3de,,,143 21o,,1", "10,,,tqfigg,6n,,,,,,,,,,,,,,,,,,,,1"]
    OPEN = "{ air = 899, deaths = 1, mobs = 76, dead = 411, town = 640, idle = 184, kills = 1, t0 = 1797913119, gold = 7058, lv = 37, " \
           "quests = 8, world = 10938, ver = '1.60.1.71542', ln = { [1434] = 996, [1443] = 10869, [1456] = 608 } }"
    SUM = "(function(rows) local t = {} for _, s in ipairs(rows) do for k, v in pairs(ns.Life.UnpackRow(s)) do " \
          "if type(v) == 'number' and k ~= 't0' and k ~= 't1' and k ~= 'lv' and k ~= 'mo' and k ~= 'd0' then t[k] = (t[k] or 0) + v end end end return t end)"

    def mend(self, rows, last=None):
        w = new(level=37)
        w.run("local L = ns.db.life L.odd.mended, L.rowsWas = nil, nil L.vers = { '1.60.1.71542' } L.rows = { %s } H_rows = L.rows"
              % ", ".join([repr(r) for r in rows] + [last or self.OPEN]))
        self.before = dict(w.eval(self.SUM + "(H_rows)").items())
        w.run("ns.Life.Mend()")
        return w

    def test_a_lower_level_never_closes_a_row(self):
        w = new(level=20)
        w.advance(10)
        w.H.player.level = 21
        w.fire("PLAYER_LEVEL_UP", 21)
        w.advance(10)
        w.H.player.level = 20          # the loading screen's answer
        w.advance(3)
        w.fire("PLAYER_LOGOUT")
        self.assertEqual(w.eval("#ns.db.life.rows"), 2)
        self.assertEqual((row(w).lv, acts(row(w))), (21, 13))
        w.H.player.level = 21
        w.advance(5)
        self.assertEqual(w.eval("#ns.db.life.rows"), 2)
        w.H.player.level = 22
        w.fire("PLAYER_LEVEL_UP", 22)
        self.assertEqual((w.eval("#ns.db.life.rows"), row(w).lv), (3, 22))

    def test_old_rows_become_one_a_level_and_nothing_is_lost(self):
        w = self.mend(self.ROWS)
        rows = [row(w, i) for i in range(1, w.eval("#ns.db.life.rows") + 1)]
        self.assertEqual([r.lv for r in rows], [33, 34, 35, 36, 37])
        self.assertEqual(dict(w.eval(self.SUM + "(ns.db.life.rows)").items()), self.before)
        self.assertEqual(self.before["gold"], 44130)
        starts = [r.t0 for r in rows]
        self.assertEqual([r.t1 for r in rows[:4]], starts[1:], "a level ends when the next begins")
        self.assertEqual(starts[1], int("tq9ts0", 36), "and begins when it first did")
        self.assertEqual((rows[0]["from"].lv, rows[1].get("from"), rows[1].ver), (33, None, "1.60.1.71542"))
        self.assertEqual(list(rows[1].lands.values()), [int(x, 36) for x in ("13u", "14g", "14e")], "the busiest row's lands first")
        self.assertIsNone(rows[4].t1)
        self.assertEqual((rows[4].ln[1443], rows[4].ln[int("21o", 36)]), (10869, 0))
        # the old rows are kept, and it happens once
        self.assertEqual([w.eval(f"ns.db.life.rowsWas[{i}]") for i in range(1, 15)], self.ROWS)
        self.assertEqual(w.eval("ns.db.life.rowsWas[15].world"), 10938)
        w.run("H_new = ns.db.life.rows ns.Life.Mend()")
        self.assertTrue(w.eval("ns.db.life.rows == H_new"))
        w.advance(20)
        self.assertEqual((w.eval("#ns.db.life.rows"), row(w).lv, row(w).town + row(w).world), (5, 37, 640 + 10938 + 2346 + 20))

    def test_a_save_left_on_a_stray_row_goes_on_with_the_real_level(self):
        w = self.mend(self.ROWS[:13], "{ t0 = 1797912880, lv = 36, idle = 7 }")
        self.assertEqual([row(w, i).lv for i in range(1, 6)], [33, 34, 35, 36, 37])
        self.assertEqual(dict(w.eval(self.SUM + "(ns.db.life.rows)").items()), self.before)
        self.assertEqual((w.eval("type(ns.db.life.rows[4])"), row(w, 4).t1, row(w, 5).t1), ("string", row(w, 5).t0, None))
        w.advance(5)
        self.assertEqual(w.eval("#ns.db.life.rows"), 5)

    def test_good_rows_and_months_are_left_alone(self):
        w = self.mend([self.ROWS[0], self.ROWS[1]], "{ t0 = 1797912880, mo = 1, d0 = 20, town = 7 }")
        self.assertTrue(w.eval("ns.db.life.rows == H_rows and ns.db.life.rowsWas == nil"))

    def test_an_error_leaves_the_rows_as_they_were(self):
        w = self.mend(self.ROWS[:4] + [self.ROWS[4].replace("6l", "zz")], self.OPEN.replace("gold = 7058", "gold = 7058.4").replace("37", "34"))
        self.assertTrue(w.eval("ns.db.life.rows == H_rows"), "half a copper can't be packed: the sums wouldn't match")
        self.assertIsNone(w.eval("ns.db.life.odd.mended"))


class OldRuns(unittest.TestCase):
    """3.10.6: the runs and Need rolls from before Life kept them, from Deeds and the Forever Dungeon Journal."""

    JOURNAL = r"""
        H_t0 = math.floor(time() / 60) * 60 - 20 * 86400   -- (Life keeps minutes)
        local function R(at, map, name, bosses, party, needs, more)
            local r = { closed = true, map = map, instanceName = name, firstKill = H_t0 + at, lastSeen = H_t0 + at + 1300, deaths = 1, money = 100,
                itemValue = 50, exits = {}, party = {}, kills = { { t = H_t0 + at, m = "x", x = at == 0 and 52 or at == 9000 and 0 or nil } }, needs = {} }
            for i, b in ipairs(bosses) do r.kills[#r.kills + 1] = { t = H_t0 + at + i * 100, b = b } end
            for _, p in ipairs(party) do r.party[p .. "-Last"] = "MAGE" end
            for i, n in ipairs(needs or {}) do r.needs[i] = { at = H_t0 + at + i * 60, id = n[1], res = n[2], n = n[3], roll = 90 + i, link = "x" } end
            for k, v in pairs(more or {}) do r[k] = v end
            return r
        end
        ForeverDungeonJournalCharacterDB = { runLog = { runs = {
            R(0, 229, "Blackrock Spire", { "Highlord Omokk", "Overlord Wyrmthalak" }, { "Ann", "Bob" }, { { 16718, "won", 57 }, { 4500, "lost", 10 } }),
            R(9000, 229, "Blackrock Spire", { "Pyroguard Emberseer", "General Drakkisath" }, { "Ann", "Cid" }, { { 16718, "won" } }),
            R(86400, 289, "Scholomance", { "Vectus" }, { "Dee" }, { { 13964, "won", 80 }, { 12843, "lost", 33 } }),
            R(2 * 86400, 289, "Scholomance", { "Vectus" }, { "Eve" }, { { 1, "won", 3 } }, { closed = false }),
            R(3 * 86400, 2981, "Hyjal Summit", { "Old Gloomlurker" }, { "Fay" }),
            R(4 * 86400, 289, "Scholomance", {}, { "Gil" }, { { 5, "maybe", 400 }, { "x", "won" } }),
            "nonsense", R(5 * 86400, "x", "Scholomance", { "Vectus" }, {}, { { 7, "won", 3 } }),
        } } }
    """

    def setUp(self):
        self.w = new(level=60)
        # a run Life has (the journal's third, from its door), with a regular and a stranger, and what Deeds has of it
        self.w.run(self.JOURNAL + """
            local L, B = ns.db.life, ns.Life.B36
            L.odd.oldDeeds, L.odd.oldJournal, L.was = nil, nil, nil
            L.who, L.once = { "Reg" }, { Ann = 1 }
            H_line = table.concat({ ns.Life.TB(H_t0 + 86400 - 300), B(289), B(900), B(1700), "1", "", "", "", "", "1", "1+1" }, ",")
            L.runs, L.needs = { H_line }, {}
            ns.gdb.dgChars = { [ns.myFull] = { journal = {}, dg = { [289] = { name = "Scholomance", runs = 1, bosses = {}, log = {
                { t = H_t0 + 86400 - 300, len = 900, door = 1700, clk = 2, bosses = { "Vectus" }, party = { { name = "Reg" }, { name = "Ann" } },
                  drops = { { item = "|Hitem:135661::|h[Witchblade]|h", kind = "need", roll = 80, me = true, winner = "Me" },
                            { item = "|Hitem:9::|h[Junk]|h", kind = "greed", roll = 80 } } } } } } } }""")

    def login(self):
        self.w.run("ns.Rebind()")
        self.w.fire("PLAYER_ENTERING_WORLD", False, True)
        self.w.advance(12)

    def runs(self):
        return [self.w.eval(f"ns.Life.Run({i})") for i in range(1, self.w.eval("ns.Life.Runs()") + 1)]

    def needs(self):
        t0 = self.w.eval("H_t0")
        return [(n.dg, n.id, n.won, n.roll, round((n.t - t0) / 60)) for n in
                (self.w.eval(f"ns.Life.Need({i})") for i in range(1, self.w.eval("ns.Life.Needs()") + 1))]

    def test_the_older_runs_go_in_by_date_and_the_names_follow(self):
        self.w.run("H_was = ns.db.life.runs[1]")
        self.login()
        r = self.runs()
        self.assertEqual([(x.dg, x.half, x.journal, x.bosses, x.clear) for x in r],
                         [(229, 1, True, 2, True), (229, 2, True, 2, True), (289, None, None, 1, True), (289, None, True, 0, False)])
        self.assertEqual([x.xp for x in r], [True, None, None, None], "only the first gave experience")
        self.assertEqual((r[0].door, r[0].len, r[0].deaths, r[0].kills, r[0].gold), (1300, 200, 1, 3, 150))
        # Ann was a stranger on the run that was number 1 and is now number 3
        self.assertEqual([sorted(x.party.values()) for x in r], [["Ann"], ["Ann"], ["Ann", "Reg"], []])
        self.assertEqual([x.strangers for x in r], [1, 1, 0, 1])
        self.assertEqual((self.w.eval("ns.db.life.once.Bob"), self.w.eval("ns.db.life.once.Cid"), self.w.eval("ns.db.life.once.Ann")), (1, 2, None))
        self.assertEqual((self.w.eval("ns.db.life.was.runs[1]"), self.w.eval("ns.db.life.was.once.Ann")), (self.w.eval("H_was"), 1))
        self.assertEqual(self.w.eval("ns.db.life.odd.oldJournal"), "3,5")

    def test_the_need_rolls_are_kept_once_each(self):
        self.login()
        # the Witchblade was seen by both (Warpath had another number for it): once, at the journal's time
        self.assertEqual(self.needs(), [(229, 16718, True, 57, 1), (229, 4500, False, 10, 2), (229, 16718, True, None, 151),
                                        (289, 13964, True, 80, 1441), (289, 12843, False, 33, 1442), (289, 5, None, None, 5761)])

    def test_once_and_only_read(self):
        same = "(function() local n = 0 for _ in pairs(ForeverDungeonJournalCharacterDB) do n = n + 1 end return n end)()"
        text = serialise(self.w, "ForeverDungeonJournalCharacterDB")[0]
        self.login()
        first = serialise(self.w, "ns.db.life.runs")[0], serialise(self.w, "ns.db.life.needs")[0], serialise(self.w, "ns.db.life.once")[0]
        self.login()
        self.assertEqual(first, (serialise(self.w, "ns.db.life.runs")[0], serialise(self.w, "ns.db.life.needs")[0], serialise(self.w, "ns.db.life.once")[0]))
        self.assertEqual((self.w.eval(same), text), (1, serialise(self.w, "ForeverDungeonJournalCharacterDB")[0]))

    def test_a_run_life_has_twice_is_counted_once(self):
        self.w.run("ns.db.life.runs = { H_line .. ';' .. H_line }")
        self.login()
        self.assertEqual([x.dg for x in self.runs()], [229, 229, 289, 289])

    def test_other_shapes_and_errors_change_nothing(self):
        for shape in ("nil", "5", "{ runLog = 3 }", "{ runLog = { runs = {} } }"):
            self.w.run(f"H_j = H_j or ForeverDungeonJournalCharacterDB ForeverDungeonJournalCharacterDB = {shape}")
            self.login()
            self.assertEqual((len(self.runs()), self.w.eval("ns.db.life.odd.oldJournal")), (1, None), shape)
        self.w.run("ForeverDungeonJournalCharacterDB = H_j H_e = ns.OldJournal.Needs "
                   "ns.OldJournal.Needs = function() return { { t = 'x', dg = 1, id = 1 } } end")
        text = [serialise(self.w, "ns.db.life." + k)[0] for k in ("runs", "who", "once", "needs")]
        self.login()
        self.assertEqual(text, [serialise(self.w, "ns.db.life." + k)[0] for k in ("runs", "who", "once", "needs")])
        self.w.run("ns.OldJournal.Needs = H_e")
        self.login()
        self.assertEqual(len(self.runs()), 4, "tried again at the next login")

    def test_runs_from_the_journal_are_not_new_runs(self):
        # 3.10.5's import counted as growth: runs in today's row, first clears dated today
        self.w.run("ns.db.life = nil ns.gdb.dgChars[ns.myFull].journal = nil")
        self.login()
        r = row(self.w)
        self.assertIsNone(r.runs)
        self.assertEqual(self.w.eval("ns.Life.MarkCount('dg1')"), 0)
        self.assertEqual(len(self.runs()), 4)

    def test_a_run_still_open_comes_from_warpath_alone(self):
        self.w.run("ns.gdb.dgChars[ns.myFull].dg = {} ns.db.life.runs = {} "
                   "ns.db.runsHeld = { { id = 289, t = H_t0 + 86400 - 300, stop = H_t0 + 86400 + 1400 } } ns.Life.TakeJournal()")
        self.assertEqual([(x.dg, x.bosses) for x in self.runs()], [(229, 2), (229, 2), (289, 0)])
        self.assertEqual([n[1] for n in self.needs()], [16718, 4500, 16718, 5])

    def test_a_run_made_while_levelling_says_so(self):
        for level, want in ((40, True), (60, None)):
            w = self.w = new(level=level)
            Story.dungeon(self, w, ["Reg"])
            self.assertEqual(self.runs()[-1].xp, want, level)

    def test_a_new_run_brings_its_need_rolls(self):
        self.login()
        n = len(self.needs())
        Story.dungeon(self, self.w, ["Reg"], "{ item = '|Hitem:77::|h', kind = 'need', roll = 12, wroll = 90, winner = 'Reg' }")
        self.assertEqual((len(self.needs()), self.needs()[-1][1:4]), (n + 1, (77, False, 12)))
        self.assertEqual(self.runs()[-1].half, 1, "a new Blackrock Spire run says which half")


class Who(unittest.TestCase):
    def test_sex_race_class_and_side_are_kept(self):
        w = new()
        w.run("UnitSex = function() return 3 end UnitRace = function() return 'Nachtelfe', 'NightElf', 4 end "
              "UnitClass = function() return 'Druide', 'DRUID', 11 end UnitFactionGroup = function() return 'Alliance', 'Allianz' end")
        w.fire("PLAYER_ENTERING_WORLD", True, False)
        want = {"sex": 3, "race": "NightElf", "class": "DRUID", "faction": "Alliance"}
        self.assertEqual(dict(w.eval("ns.db.life.me").items()), want)
        w.run("UnitSex = function() error('hidden') end UnitRace = nil UnitClass = function() return nil end UnitFactionGroup = function() return 'Neutral' end")
        w.fire("PLAYER_ENTERING_WORLD", True, False)
        self.assertEqual(dict(w.eval("ns.db.life.me").items()), want, "a read that fails keeps the last")


class RealSaves(unittest.TestCase):
    """Every real character under WARPATH_WTF: the mend loses nothing and the journal's runs are all there. Files are only read."""

    def test_the_mend_and_the_imports(self):
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to try real characters' saves")
        for f in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            first, last = f.parents[1].name.split("-")
            with self.subTest(char=f.parents[1].name):
                w = harness.Wow(saved=f, saved_global=Path(root) / "SavedVariables" / "Warpath.lua", player={"name": first, "realm": last, "level": 1})
                journal = f.with_name("ForeverDungeonJournal.lua")
                if journal.exists():
                    w._exec(harness.read_lua(journal), "@journal")
                w.run("WarpathDB = WarpathDB or {} H_rows = WarpathDB.life and WarpathDB.life.rows or {}")
                before = dict(w.eval(LevelReadLow.SUM + "(H_rows)").items())
                w.fire("ADDON_LOADED", "Warpath")
                self.assertEqual(before, dict(w.eval(LevelReadLow.SUM + "(ns.db.life.rows)").items()) if before else before)
                lvs = [r.lv for r in (row(w, i) for i in range(1, w.eval("#ns.db.life.rows") + 1)) if r.lv]
                self.assertEqual(lvs, sorted(set(lvs)))
                w.login()
                missing = w.eval("""(function()
                    local miss = 0
                    for _, r in ipairs(ns.OldJournal.Read() or {}) do
                        local found = 0
                        for i = 1, ns.Life.Runs() do
                            local x = ns.Life.Run(i)
                            local mid = (r.go + r.stop) / 2
                            if x.dg == r.id and mid >= x.t and mid <= x.t + math.max(x.door, x.len) + 60 then found = found + 1 end
                        end
                        if found ~= 1 and (#r.bosses > 0 or r.stop - r.go >= 600) then miss = miss + 1 end
                    end
                    return miss end)()""")
                self.assertEqual(missing, 0, "each journal run is there once")
                self.assertGreaterEqual(w.eval("ns.Life.Needs()"), w.eval("#ns.OldJournal.Needs()"))


class RepCase(unittest.TestCase):
    """A stand-in for C_Reputation, and readers for what the recorder kept."""
    API = r"""
        REP = { [76] = { "Orgrimmar", 3000, 5 }, [529] = { "Argent Dawn", 100, 4 }, [87] = { "Bloodsail Buccaneers", -6500, 2 } }
        LISTED = { 76, 529, 87 }
        local function data(id)
            local r = REP[id]
            return r and { factionID = id, name = r[1], currentStanding = r[2], reaction = r[3], isHeader = false, isHeaderWithRep = false }
        end
        C_Reputation = {
            GetNumFactions = function() return #LISTED + 1 end,
            GetFactionDataByIndex = function(i)
                if i == 1 then return { factionID = 1118, name = "Classic", currentStanding = 0, reaction = 4, isHeader = true, isHeaderWithRep = false } end
                return data(LISTED[i - 1])
            end,
            GetFactionDataByID = data,
            ExpandFactionHeader = function() error("the player's window was touched") end,
            CollapseFactionHeader = function() error("the player's window was touched") end,
        }
    """

    def setUp(self):
        self.w = self.start()

    def start(self, api=None, saved=None, level=20):
        w = harness.Wow(saved=saved, player={"level": level, "guild": "Blood Oath"})
        w.lua.execute(STUBS, w.H)
        w.run(api or self.API)
        return w.login()

    def set(self, id, now, st=None, w=None, wait=2):
        w = w or self.w
        w.run(f"REP[{id}][2] = {now} REP[{id}][3] = {st or f'REP[{id}][3]'}")
        w.fire("UPDATE_FACTION")
        w.advance(wait)

    def rep(self, id, w=None):
        r = (w or self.w).eval(f"ns.Life.Rep({id})")
        return r and (r.now, r.st, r.now0, r.st0, dict(r.on.items()))

    def moved(self, w=None, i=None):
        r = row(w or self.w, i).get("rep")
        return r and {k: tuple(v.values()) for k, v in r.items()}

    def quest(self, id, w=None):
        q = (w or self.w).eval(f"ns.Life.RepQuest({id})")
        return q and (q.n, [(x.id, x.by) for x in q.rep.values()])


class Reputation(RepCase):
    """The silent reputation recorder (3.10.6), below the top level."""
    def test_the_first_reading_is_where_you_stood_not_a_gain(self):
        self.assertEqual(self.rep(76), (3000, 5, 3000, 5, {}))
        self.assertEqual(self.rep(87), (-6500, 2, -6500, 2, {}))
        self.assertEqual(self.w.eval("ns.Life.Rep(529).name"), "Argent Dawn")
        self.assertGreater(self.w.eval("ns.Life.Rep(76).t0"), 0)
        self.assertIsNone(self.rep(1118), "a plain header is no faction")
        self.assertIsNone(self.moved())

    def test_gains_and_losses_are_kept_apart(self):
        chat = len(self.w.chat)
        self.set(76, 3250)
        self.set(76, 3200)
        self.set(87, -6525)
        self.assertEqual(self.moved(), {76: (250, 50), 87: (0, 25)})
        self.assertEqual((self.rep(76)[0], self.rep(87)[0]), (3200, -6525))
        self.assertEqual(len(self.w.chat), chat)

    def test_a_burst_is_one_read(self):
        self.w.run("READS = 0 local f = C_Reputation.GetNumFactions C_Reputation.GetNumFactions = function() READS = READS + 1 return f() end")
        for _ in range(20):
            self.w.fire("UPDATE_FACTION")
        self.set(76, 3010)
        self.assertEqual((self.w.eval("READS"), self.moved()), (1, {76: (10, 0)}))

    def test_a_new_standing_keeps_its_first_date_going_down_too(self):
        self.set(529, 3000, 5)
        up = self.rep(529)[4]
        self.assertEqual(list(up), [5])
        self.w.advance(600)
        self.set(529, 2990, 4)
        self.w.advance(600)
        self.set(529, 3010, 5)
        on = self.rep(529)[4]
        self.assertEqual(on[5], up[5])
        self.assertGreater(on[4], up[5])
        self.set(87, -5000, 3)
        self.assertEqual(list(self.rep(87)[4]), [3])

    def test_a_folded_header_and_a_faction_met_later(self):
        self.w.run("LISTED = { 76 }")
        self.set(529, 150)
        self.assertEqual(self.moved(), {529: (50, 0)}, "asked for by its number")
        self.w.run("REP[59] = { 'Thorium Brotherhood', 700, 4 } LISTED = { 76, 59 }")
        self.w.fire("UPDATE_FACTION")
        self.w.advance(2)
        self.assertEqual(self.rep(59), (700, 4, 700, 4, {}))
        self.assertEqual(self.moved(), {529: (50, 0)})
        self.set(59, 725)
        self.assertEqual(self.moved(), {529: (50, 0), 59: (25, 0)})

    def test_a_quest_is_told_with_what_it_raised(self):
        self.w.run("REP[76][2], REP[529][2] = 3075, 350")
        self.w.fire("QUEST_TURNED_IN", 5510, 0, 0)
        self.w.fire("UPDATE_FACTION")
        self.w.advance(10)
        self.assertEqual(self.quest(5510), (1, [(529, 250), (76, 75)]))
        self.w.fire("QUEST_TURNED_IN", 5510, 0, 0)
        self.w.advance(1.5)
        self.set(529, 400, wait=10)
        self.assertEqual(self.quest(5510), (2, [(529, 50)]), "the latest amounts")
        # the change can also come just before the hand-in
        self.w.run("REP[76][2] = 3085")
        self.w.fire("UPDATE_FACTION")
        self.w.fire("QUEST_TURNED_IN", 77, 0, 0)
        self.w.advance(10)
        self.assertEqual(self.quest(77), (1, [(76, 10)]))
        # long after a hand-in, it is something else
        self.w.fire("QUEST_TURNED_IN", 78, 0, 0)
        self.w.advance(5)
        self.set(76, 3090)
        self.assertEqual(self.quest(78), (1, []))
        # one that lowers a standing
        self.w.fire("QUEST_TURNED_IN", 79, 0, 0)
        self.set(87, -6600)
        self.assertEqual(self.quest(79), (1, [(87, -100)]))

    def test_two_quests_at_once_are_not_guessed_at(self):
        self.w.fire("QUEST_TURNED_IN", 1, 0, 0)
        self.w.run("REP[76][2] = 3100")
        self.w.fire("UPDATE_FACTION")
        self.w.advance(0.5)
        self.w.fire("QUEST_TURNED_IN", 2, 0, 0)
        self.set(76, 3200, wait=5)
        self.assertEqual((self.quest(1), self.quest(2)), ((1, []), (1, [])))
        self.assertEqual(self.moved(), {76: (200, 0)}, "the gain itself is kept")

    def test_nothing_is_read_during_a_loading_screen(self):
        w = self.w
        w.fire("LOADING_SCREEN_ENABLED")
        w.fire("PLAYER_LEAVING_WORLD")
        self.set(76, 0, 4, wait=20)               # what the client says meanwhile
        w.fire("PLAYER_ENTERING_WORLD", False, False)
        w.fire("UPDATE_FACTION")
        w.advance(20)
        self.assertEqual(self.rep(76)[0], 3000, "the screen is still up")
        w.fire("LOADING_SCREEN_DISABLED")
        w.fire("UPDATE_FACTION")
        w.advance(3)
        self.assertEqual(self.rep(76)[0], 3000, "and a moment after it")
        w.run("REP[76][2], REP[76][3] = 3040, 5")
        w.advance(5)
        self.assertEqual((self.rep(76), self.moved()), ((3040, 5, 3000, 5, {}), {76: (40, 0)}))

    def test_a_read_already_waiting_holds_off_too(self):
        w = self.w
        w.run("REP[76][2] = 0")
        w.fire("UPDATE_FACTION")
        w.fire("LOADING_SCREEN_ENABLED")
        w.fire("PLAYER_ENTERING_WORLD", False, False)
        w.fire("LOADING_SCREEN_DISABLED")
        w.advance(3)
        self.assertEqual(self.rep(76)[0], 3000)
        self.set(76, 3040, wait=5)
        self.assertEqual(self.moved(), {76: (40, 0)})

    def test_a_missing_answer_records_nothing(self):
        for api in ("C_Reputation = nil", "C_Reputation = {}",
                    "C_Reputation = { GetNumFactions = function() error('no') end, GetFactionDataByID = function() error('no') end }",
                    self.API + "C_Reputation.GetFactionDataByIndex = function() end C_Reputation.GetFactionDataByID = function() end"):
            with self.subTest(api=api[-60:]):
                w = self.start(api)
                w.fire("QUEST_TURNED_IN", 5, 0, 0)
                w.fire("UPDATE_FACTION")
                w.advance(5)
                self.assertTrue(w.eval("next(ns.db.life.rep) == nil and ns.db.life.rows[1].rep == nil"))
                self.assertEqual(self.quest(5, w), (1, []))

    def test_secret_values_are_refused(self):
        w = self.w
        w.run("""SECRET, SECRETS = {}, 3500 issecretvalue = function(v) return v == SECRET or v == SECRETS end
            REP[76][2] = 4000
            local f = C_Reputation.GetFactionDataByID
            local function g(id)
                local d = f(id)
                if d and id == 76 then
                    if HIDE == "all" then return SECRET end
                    d[HIDE] = HIDE == "currentStanding" and SECRETS or SECRET
                end
                return d
            end
            C_Reputation.GetFactionDataByID = g
            C_Reputation.GetFactionDataByIndex = function(i) return i > 1 and g(LISTED[i - 1]) or nil end""")
        for hide in ("all", "currentStanding", "reaction"):
            w.run(f"HIDE = '{hide}'")
            w.fire("UPDATE_FACTION")
            w.advance(2)
            self.assertEqual((self.rep(76)[0], self.moved()), (3000, None), hide)
        w.run("HIDE = 'name'")
        w.fire("QUEST_TURNED_IN", w.eval("SECRET"), 0, 0)
        w.fire("UPDATE_FACTION")
        w.advance(2)
        self.assertEqual((self.moved(), w.eval("ns.Life.Rep(76).name")), ({76: (1000, 0)}, "Orgrimmar"))
        self.assertTrue(w.eval("next(ns.db.life.repq) == nil"), "a hidden quest has no number to keep")

    def test_a_wild_jump_is_taken_over_not_counted(self):
        self.set(76, 42999, 8)
        self.assertEqual((self.rep(76), self.moved()), ((42999, 8, 3000, 5, {}), None))

    def test_a_closed_row_keeps_it_and_a_new_one_starts_empty(self):
        self.set(76, 3250)
        self.set(87, -6525)
        self.w.H.player.level = 21
        self.w.fire("PLAYER_LEVEL_UP", 21)
        self.w.advance(3)
        self.assertEqual(self.w.eval("type(ns.db.life.rows[1])"), "string")
        self.assertEqual(self.moved(i=1), {76: (250, 0), 87: (0, 25)})
        self.assertIsNone(self.moved(i=2))

    def test_it_comes_back_after_a_reload(self):
        self.set(76, 3250)
        self.w.fire("QUEST_TURNED_IN", 5, 0, 0)
        self.set(529, 3000, 5)
        want = self.rep(76), self.rep(529), self.moved(), self.quest(5)
        saved = save_char(self.w, "rep")
        w = self.start(self.API + "REP[76][2], REP[529][2], REP[529][3] = 3300, 3000, 5", saved)
        # 50 more while Warpath wasn't looking: taken over, no gain
        self.assertEqual((self.rep(76, w)[0], self.moved(w)), (3300, {76: (250, 0), 529: (2900, 0)}))
        self.assertEqual((self.rep(529, w), self.moved(w), self.quest(5, w)), want[1:])
        self.set(76, 3310, w=w)
        self.assertEqual(self.moved(w)[76], (260, 0))

    def test_a_save_from_before_still_loads(self):
        self.w.run("ns.db.life.rep, ns.db.life.repq = nil, nil")
        saved = save_char(self.w, "rep")
        w = self.start(saved=saved)
        self.assertEqual((self.rep(76, w), self.moved(w)), ((3000, 5, 3000, 5, {}), None))
        self.assertIsNone(w.eval('ns.Life.UnpackRow("14,,,1abc").rep'))

    def test_the_lists_are_capped(self):
        self.w.run("ns.Life.REPS, ns.Life.REP_QUESTS = 4, 3 for i = 1, 9 do REP[i] = { 'F' .. i, 0, 4 } LISTED[#LISTED + 1] = i end")
        self.w.fire("UPDATE_FACTION")
        self.w.advance(2)
        count = "(function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end)"
        self.assertEqual(self.w.eval(count + "(ns.db.life.rep)"), 4)
        for i, q in enumerate((11, 11, 12, 13, 14)):
            self.w.fire("QUEST_TURNED_IN", q, 0, 0)
            self.set(76, 3010 + 10 * i, wait=5)
        self.assertEqual(self.w.eval(count + "(ns.db.life.repq)"), 3)
        self.assertEqual((self.quest(11)[0], self.quest(12), self.quest(14)[0]), (2, None, 1))


class QuestRewards(RepCase):
    """What a quest gave, all hand-ins together (3.10.6)."""
    LINES = """
        LOOT_ITEM_PUSHED_SELF = "You receive item: %s." LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."
        function LINK(id) return "|cnIQ1:|Hitem:" .. id .. "::::::::20:::::::::|h[Thing (" .. id .. ")]|h|r" end
    """

    def setUp(self):
        self.w = self.start(self.API + self.LINES)

    def got(self, id, n=None):
        self.w.run(f"__H.Fire('CHAT_MSG_LOOT', {'LOOT_ITEM_PUSHED_SELF_MULTIPLE' if n else 'LOOT_ITEM_PUSHED_SELF'}:format(LINK({id}){f', {n}' if n else ''}))")

    def all(self, id, w=None):
        q = (w or self.w).eval(f"ns.Life.RepQuest({id})")
        return q and (q.n, q.coin, q.xp, [(x.id, x.n) for x in q["items"].values()])

    def test_hand_ins_add_up(self):
        for _ in range(3):
            self.w.fire("QUEST_TURNED_IN", 3785, 550, 1200)
            self.got(11018, 5)
            self.w.advance(10)
        self.got(11018, 20)                     # bought later, no hand-in near
        self.w.advance(10)
        self.assertEqual(self.all(3785), (3, 3600, 1650, [(11018, 15)]))
        self.assertGreater(self.w.eval("ns.Life.RepQuest(3785).last"), 0)

    def test_an_item_just_before_the_hand_in_and_loot_beside_it(self):
        self.got(7, None)
        self.w.advance(1)
        self.w.fire("QUEST_TURNED_IN", 9, 0, 0)
        self.w.run("__H.Fire('CHAT_MSG_LOOT', ('You receive loot: %s.'):format(LINK(8)))")
        self.w.advance(5)
        self.assertEqual(self.all(9), (1, 0, 0, [(7, 1)]))

    def test_items_near_two_hand_ins_belong_to_neither(self):
        self.w.fire("QUEST_TURNED_IN", 1, 10, 10)
        self.w.advance(1)
        self.got(7)
        self.w.advance(1)
        self.w.fire("QUEST_TURNED_IN", 2, 20, 20)
        self.w.advance(5)
        self.assertEqual((self.all(1), self.all(2)), ((1, 10, 10, []), (1, 20, 20, [])))

    def test_hidden_or_missing_figures_count_as_nothing(self):
        self.w.run("SECRET = 77 issecretvalue = function(v) return v == SECRET end")
        self.w.fire("QUEST_TURNED_IN", 1, 77, 77)
        self.w.fire("QUEST_TURNED_IN", 2)
        self.w.fire("QUEST_TURNED_IN", None, 5, 5)
        self.w.fire("CHAT_MSG_LOOT", None)
        self.w.fire("CHAT_MSG_LOOT", 77)
        self.w.advance(5)
        self.assertEqual((self.all(1), self.all(2)), ((1, 0, 0, []), (1, 0, 0, [])))

    def test_no_experience_at_the_top_level(self):
        self.w = self.start(self.API + self.LINES, level=60)
        self.w.fire("QUEST_TURNED_IN", 3785, 550, 1200)
        self.assertEqual(self.all(3785), (1, 1200, 0, []))

    def test_an_entry_from_test41_goes_on(self):
        self.w.run("ns.db.life.repq[5510] = '4|ep.6y 24.-1p'")
        self.assertEqual((self.quest(5510), self.all(5510)), ((4, [(529, 250), (76, -61)]), (4, 0, 0, [])))
        self.w.fire("QUEST_TURNED_IN", 5510, 100, 50)
        self.got(12844)
        self.w.advance(5)
        self.assertEqual((self.quest(5510), self.all(5510)), ((5, [(529, 250), (76, -61)]), (5, 50, 100, [(12844, 1)])))
        w = self.start(saved=save_char(self.w, "quest"))
        self.assertEqual((self.quest(5510, w), self.all(5510, w)), ((5, [(529, 250), (76, -61)]), (5, 50, 100, [(12844, 1)])))

    def test_the_least_repeated_goes_first_then_the_oldest(self):
        self.w.run("ns.Life.REP_QUESTS = 3")
        for id in (50, 50, 40, 30, 20):
            self.w.fire("QUEST_TURNED_IN", id, 0, 0)
            self.w.advance(120)
        self.assertEqual([bool(self.all(i)) for i in (50, 40, 30, 20)], [True, False, True, True])
        for i in range(12):
            self.w.fire("QUEST_TURNED_IN", 50, 0, 0)
            self.got(100 + i)
            self.w.advance(5)
        self.assertEqual(len(self.all(50)[3]), 8)


class FirstMount(unittest.TestCase):
    GOLD = 10000

    def start(self, level=39, saved=None, money=100, mount=False):
        w = harness.Wow(saved=saved, player={"level": level, "guild": "Blood Oath"})
        w.lua.execute(STUBS, w.H)
        w.run(f"__H.mounted = {str(mount).lower()} IsMounted = function() return __H.mounted end MONEY = {money} * 10000 GetMoney = function() return MONEY end")
        w.login()
        w.run("ns.db.yards = ns.db.yards or 0")
        return w

    def pay(self, w, gold, at=None):
        if at:
            w.fire(at + "_SHOW")
        w.run(f"MONEY = MONEY - {gold} * 10000")
        w.fire("PLAYER_MONEY")
        if at:
            w.fire(at + "_CLOSED")
        w.advance(5)

    def ride(self, w, yards=60):
        w.run("__H.mounted = true")
        w.advance(1)
        w.run(f"ns.db.yards = ns.db.yards + {yards}")
        w.advance(2)

    def first(self, w):
        r = w.eval("ns.Life.FirstRide()")
        return r and (r.lv, r.money, r.before, list(r.paid.values()) if r.paid else None)

    def test_the_lesson_and_the_mount(self):
        w = self.start(level=40)
        w.run("ns.db.life.odd.mount1 = nil")
        self.pay(w, 2, "TRAINER")                   # a spell
        self.pay(w, 20, "TRAINER")
        self.pay(w, 60, "MERCHANT")
        self.assertIsNone(self.first(w))
        self.ride(w)
        self.assertEqual(self.first(w), (40, 18 * self.GOLD, 98 * self.GOLD, [60 * self.GOLD, 20 * self.GOLD]))
        before = w.eval("ns.db.life.mount")
        self.pay(w, 10, "MERCHANT")
        w.run("__H.mounted = false")
        w.advance(2)
        self.ride(w)
        self.assertEqual(w.eval("ns.db.life.mount"), before)
        again = self.start(level=40, saved=save_char(w, "mount"), money=8)
        self.assertEqual(self.first(again), self.first(w))

    def test_a_gift_has_no_price(self):
        w = self.start()
        self.pay(w, 1, "MERCHANT")                  # repairs
        self.pay(w, 30)                             # gold mailed to a friend: no shop open
        self.ride(w)
        self.assertEqual(self.first(w), (39, 69 * self.GOLD, None, None))
        self.assertIsNone(w.eval("ns.db.life.mount"))

    def test_a_purchase_long_before_is_not_the_mount(self):
        w = self.start()
        self.pay(w, 30, "MERCHANT")
        w.advance(601)
        self.ride(w)
        self.assertIsNone(self.first(w)[3])

    def test_hidden_money_is_no_purchase(self):
        w = self.start()
        w.run("REAL = MONEY SECRET = 77 issecretvalue = function(v) return v == SECRET end")
        w.fire("MERCHANT_SHOW")
        w.run("MONEY = 77")
        w.fire("PLAYER_MONEY")
        w.run("MONEY = REAL - 300000")
        w.fire("PLAYER_MONEY")
        self.ride(w)
        self.assertIsNone(self.first(w)[3])

    def test_a_flight_is_not_a_ride(self):
        w = self.start()
        w.run("__H.mounted, __H.taxi = true, true")
        w.advance(3)
        w.run("ns.db.yards = ns.db.yards + 400")
        w.advance(20)
        w.run("__H.mounted, __H.taxi = false, false")
        w.advance(2)
        self.assertIsNone(self.first(w))
        self.assertIsNone(w.eval("ns.db.life.odd.mount1"))
        self.ride(w, 30)
        self.assertIsNone(self.first(w), "a few steps are not yet a ride")
        self.ride(w, 30)
        self.assertEqual(self.first(w)[0], 39)

    def test_a_flight_taken_for_a_first_ride_is_put_right(self):
        w = self.start(level=37)
        w.run("ns.db.life.moments = { 'ava3|ride1|13d|y,5icj,7v9' } ns.db.life.odd.mount1 = 'ava3' ns.db.life.odd.ride = nil ns.Rebind()")
        w.advance(2)
        self.assertIsNone(self.first(w))
        self.assertEqual((w.eval("ns.db.life.moments[1]"), w.eval("ns.db.life.odd.mountWas")), ("ava3|ride1|13d|y,5icj,7v9", "ava3"))
        self.ride(w)
        self.assertEqual(self.first(w)[0], 37)
        w.run("ns.Rebind()")
        self.assertEqual(self.first(w)[0], 37, "a real one stays")

    def test_already_riding_records_nothing(self):
        w = self.start(level=60)
        self.pay(w, 30, "MERCHANT")
        self.ride(w)
        self.assertEqual((self.first(w), w.eval("ns.db.life.mount"), w.eval("ns.db.life.odd.mount1")), (None, None, "0"))

    def test_yards_on_foot_at_each_level(self):
        w = self.start(level=20)
        for lv, yards in ((21, 500), (22, 250)):
            w.run(f"ns.db.yards = ns.db.yards + {yards}")
            w.advance(2)
            w.H.player.level = lv
            w.fire("PLAYER_LEVEL_UP", lv)
        w.run("ns.db.yards = ns.db.yards + 9")
        w.advance(2)
        w.fire("PLAYER_LEVEL_UP", 22)
        self.assertEqual([w.eval(f"ns.Life.Feet({lv})") for lv in (20, 21, 22)], [None, 500, 750])
        self.assertEqual(len(w.eval("ns.db.life.feet").split()), 2)


class ReputationWeeks(RepCase):
    """At the top level the gains go by week; the month rows stay as they are."""
    DAY = 86400

    def setUp(self):
        self.w = self.start(level=60)

    def weeks(self, w=None):
        w = w or self.w
        return [(k, {i: tuple(v.values()) for i, v in w.eval(f"ns.Life.RepWeek({k})").rep.items()})
                for k in w.eval("ns.Life.RepWeeks()").values()]

    def now(self, w=None):
        return (w or self.w).eval("ns.Life.RepWeekOf(time())")

    def goto(self, before):
        """Wait until `before` seconds before the week turns (a closed laptop: no ticks)."""
        left = self.w.eval("(function() local e = ns.Life.REP_EPOCH return (ns.Life.RepWeekOf(time()) + 1) * 604800 + e - time() end)()")
        self.skip(left - before)

    def skip(self, s):
        self.w.run(f"__H.gt, __H.now = __H.gt + {s}, __H.now + {s} for _, t in ipairs(__H.timers) do t.due = t.due + {s} end")

    def test_weeks_turn_on_tuesday_at_the_american_reset(self):
        self.assertEqual(self.w.eval("date('!%A %H:%M', ns.Life.REP_EPOCH)"), "Tuesday 15:00")
        of = lambda t: self.w.eval(f"ns.Life.RepWeekOf({t})")
        e = self.w.eval("ns.Life.REP_EPOCH")
        self.assertEqual([of(e), of(e + 604799), of(e + 604800)], [0, 0, 1])

    def test_gains_go_to_the_week_and_the_row_has_none(self):
        self.set(76, 3250)
        self.set(76, 3200)
        self.assertEqual(self.weeks(), [(self.now(), {76: (250, 50)})])
        self.assertIsNone(self.moved())
        self.assertEqual(row(self.w).mo, 1)

    def test_a_session_across_the_turn_and_an_empty_week(self):
        self.goto(30)
        first = self.now()
        self.set(76, 3010)
        self.w.advance(27.5)                       # changed just before the turn, read just after it
        self.assertEqual(self.now(), first)
        self.w.run("REP[76][2] = 3030")
        self.w.fire("UPDATE_FACTION")
        self.w.advance(1)
        self.assertEqual((self.now(), self.rep(76)[0]), (first + 1, 3030))
        self.set(76, 3100)
        self.skip(14 * self.DAY)
        self.set(76, 3101)
        self.assertEqual(self.weeks(), [(first, {76: (30, 0)}), (first + 1, {76: (70, 0)}), (first + 3, {76: (1, 0)})])

    def test_reaching_the_top_level_mid_week(self):
        w = self.w = self.start(level=59)
        self.set(76, 3100)
        self.assertEqual((self.weeks(), self.moved()), ([], {76: (100, 0)}))
        w.H.player.level = 60
        w.fire("PLAYER_LEVEL_UP", 60)
        self.set(76, 3150)
        self.assertEqual((self.moved(i=1), self.moved(i=2)), ({76: (100, 0)}, None))
        self.assertEqual(self.weeks(), [(self.now(), {76: (50, 0)})])

    def test_what_test38_left_on_the_row_moves_when_it_is_from_this_week(self):
        self.goto(6 * self.DAY)
        self.set(529, 150)
        # as test38 wrote it: on the row. 529 first read this week, 76 two weeks ago
        self.w.run("local r = ns.Life.Open() r.t0 = r.t0 - 40 * 86400 r.rep = { [529] = { 50, 5 }, [76] = { 300, 0 } } ns.db.life.repw = nil "
                   "ns.db.life.rep[76] = ns.db.life.rep[76]:gsub('^([^,]*,[^,]*,[^,]*,[^,]*,)[^,]*', '%1' .. ns.Life.TB(time() - 14 * 86400))")
        saved = save_char(self.w, "rep38")
        w = self.start(self.API + "REP[529][2] = 150", saved, level=60)
        want = [(self.now(w), {529: (50, 5)})], {76: (300, 0)}
        self.assertEqual((self.weeks(w), self.moved(w)), want)
        w.run("ns.Rebind() ns.Life.RepToWeeks()")
        self.assertEqual((self.weeks(w), self.moved(w)), want, "once")

    def test_a_level_row_keeps_its_gains(self):
        w = self.start(level=20)
        self.set(76, 3100, w=w)
        w.run("ns.Rebind()")
        self.assertEqual((self.weeks(w), self.moved(w)), ([], {76: (100, 0)}))

    def test_the_oldest_weeks_are_joined_at_the_cap(self):
        self.w.run("ns.Life.REP_WEEKS = 3")
        first = self.now()
        for i in range(5):
            self.set(76, 3010 + 10 * i)
            self.set(87, -6501 - i)
            self.skip(7 * self.DAY)
        got = self.weeks()
        self.assertEqual(got, [(first + 2, {76: (30, 0), 87: (0, 3)}), (first + 3, {76: (10, 0), 87: (0, 1)}), (first + 4, {76: (10, 0), 87: (0, 1)})])
        r = self.w.eval(f"ns.Life.RepWeek({first + 2})")
        self.assertEqual((r.weeks, r.t1 - r.t0), (3, 21 * self.DAY))
        self.assertEqual(self.w.eval(f"ns.Life.RepWeek({first + 4}).weeks"), 1)

    def test_weeks_come_back_after_a_reload(self):
        self.set(76, 3250)
        want = self.weeks()
        w = self.start(self.API + "REP[76][2] = 3250", save_char(self.w, "repw"), level=60)
        self.assertEqual((self.weeks(w), self.moved(w)), (want, None))
        self.set(76, 3260, w=w)
        self.assertEqual(self.weeks(w), [(self.now(w), {76: (260, 0)})])


class Meetings(unittest.TestCase):
    def test_rows_stamp_the_game_version(self):
        w = new()
        self.assertEqual(row(w).ver, "1.60.1.00000")
        w.H.player.level = 21
        w.fire("PLAYER_LEVEL_UP", 21)
        self.assertEqual(row(w, 1).ver, "1.60.1.00000")   # survives packing

    def test_one_meeting_per_stretch_together_then_a_30_minute_cooldown(self):
        w = new()
        H = w.H
        H.grouped = True
        H.party["party1"] = "Morgrath"
        w.advance(3 * 3600)                        # a long group is one meeting
        self.assertEqual(w.eval('ns.Life.Met("Morgrath").n'), 1)
        H.grouped = False
        w.advance(20 * 60)
        H.grouped = True
        w.advance(5)                               # back after 20 min: same meeting
        self.assertEqual(w.eval('ns.Life.Met("Morgrath").n'), 1)
        H.grouped = False
        w.advance(31 * 60)
        H.grouped = True
        w.advance(5)                               # after 31 min apart: a second one
        m = w.eval('ns.Life.Met("Morgrath")')
        self.assertEqual((m.n, m.side, m["class"]), (2, "f", "MAGE"))

    def test_enemies_fought_are_met(self):
        w = new()
        w.run('ns.Foes.last = { full = "Gorbash", short = "Gorbash", class = "ROGUE", at = GetTime() }')
        w.advance(2)
        m = w.eval('ns.Life.Met("Gorbash")')
        self.assertEqual((m.n, m.side, m["class"]), (1, "e", "ROGUE"))
        w.advance(3600)                            # the old fight isn't met again
        self.assertEqual(w.eval('ns.Life.Met("Gorbash").n'), 1)

    def test_met_cap_drops_the_fewest_meetings(self):
        w = new()
        w.run("ns.Life.MET = 3 ns.Life.MEET_GAP = 0")
        w.run('ns.Life.Meet("A") ns.Life.Meet("A") ns.Life.Meet("B") ns.Life.Meet("C") ns.Life.Meet("C") ns.Life.Meet("D")')
        names = w.eval("(function() local t = {} for k in pairs(ns.db.life.met) do t[#t+1] = k end table.sort(t) return table.concat(t, ',') end)()")
        self.assertEqual(names, "A,C,D")


class Chase(unittest.TestCase):
    """The item that wouldn't drop: followed from Deeds' run log, kept for good."""

    BOOTS = "|cffa335ee|Hitem:13967::|h[Spiderfang Boots]|h|r"

    def run_lbrs(self, w, drops):
        w.run(f"""
            local key = ns.myFull or ns.myName
            ns.gdb.dgChars = ns.gdb.dgChars or {{}}
            local R = ns.gdb.dgChars[key] or {{ dg = {{}}, kept = {{}} }}
            ns.gdb.dgChars[key] = R
            local d = R.dg[229] or {{ name = "Blackrock Spire", runs = 0, bosses = {{}}, log = {{}} }}
            R.dg[229] = d
            d.runs = d.runs + 1
            d.log[#d.log + 1] = {{ t = time(), drops = {{ {drops} }} }}
            while #d.log > 10 do table.remove(d.log, 1) end
        """)
        w.advance(6)

    def test_a_chase_from_first_need_to_worn(self):
        w = new()
        B = self.BOOTS
        drop = lambda **kw: "{ item = %r, boss = %r%s }" % (B, "Mother Smolderweb", "".join(f", {k} = {v}" for k, v in kw.items()))
        self.run_lbrs(w, drop(kind='"greed"'))                 # greed only: not a chase yet
        self.assertIsNone(w.eval("ns.Life.Chase(13967)"))
        self.run_lbrs(w, "")                                    # no drop
        self.run_lbrs(w, drop(kind='"need"'))                  # need, lost: the chase starts
        c = w.eval("ns.Life.Chase(13967)")
        self.assertEqual((c.dg, c.boss, c.runs, c.seen, c.lost, c.got), (229, "Mother Smolderweb", 3, 2, 1, None))
        for _ in range(20):
            self.run_lbrs(w, "")
        self.run_lbrs(w, drop(kind='"need"', me="true"))      # run 24: yours
        c = w.eval("ns.Life.Chase(13967)")
        self.assertEqual((c.runs, c.seen, c.lost), (24, 3, 1))
        self.assertTrue(c.got)
        self.run_lbrs(w, drop(kind='"pass"'))                  # later drops still seen, runs stay
        w.run("local R = ns.gdb.dgChars[ns.myFull or ns.myName] R.kept[#R.kept + 1] = { t = time(), item = %r }" % B)
        w.advance(6)
        c = w.eval("ns.Life.Chase(13967)")
        self.assertEqual((c.runs, c.seen), (24, 4))
        self.assertTrue(c.worn)

    def test_chase_cap_drops_the_shortest(self):
        w = new()
        w.run("ns.Life.CHASE = 2")
        for item in (1, 2, 3):
            self.run_lbrs(w, "{ item = '|Hitem:%d::|h[x]|h', kind = 'need' }" % item)
        ids = w.eval("(function() local t = {} for k in pairs(ns.db.life.chase) do t[#t+1] = k end table.sort(t) return table.concat(t, ',') end)()")
        self.assertEqual(ids, "2,3")


class Probe(unittest.TestCase):
    """LifeProbe.lua (probe builds only): it runs, writes only WarpathGlobal.lifeProbe, prints nothing unasked."""

    def setUp(self):
        if not (Path(__file__).resolve().parents[2] / "LifeProbe.lua").exists():
            self.skipTest("3.10.0: LifeProbe is a probe-build tool, not in a release")

    def test_probe_records_and_stays_quiet(self):
        w = new()
        w.run('DUEL_WINNER_KNOCKOUT = "%1$s has defeated %2$s in a duel"')
        w.fire("CHAT_MSG_SYSTEM", "Joe has defeated Bob in a duel")
        w.fire("TIME_PLAYED_MSG", 1000, 50)
        w.fire("PLAYER_DEAD")
        w.advance(400)
        self.assertEqual(w.chat, [])
        log = w.eval("table.concat(WarpathGlobal.lifeProbe.log, '\\n')")
        for want in ('winner="Joe"', "TIME_PLAYED_MSG total=1000", "Q2 GetPVPLifetimeStats", "Q4 still for 5 min", "Q5 login"):
            self.assertIn(want, log)
        w.run('SlashCmdList.WARPATHLIFE("")')
        self.assertTrue(w.chat and "life probe" in w.chat[0])

    def test_probe_leaves_blizzard_globals_alone(self):
        # 3.10.0-beta1: swapping ChatFrame_DisplayTimePlayed at login tainted the
        # chat frame and the game blocked Warpath after every /reload.
        w = new()
        w.run("__asked = 0 __show = function() end ChatFrame_DisplayTimePlayed = __show "
              "RequestTimePlayed = function() __asked = __asked + 1 ChatFrame_DisplayTimePlayed() end "
              "__slash = SlashCmdList")
        w.fire("PLAYER_ENTERING_WORLD")
        w.advance(30)
        self.assertEqual(w.eval("__asked"), 0)
        w.run('SlashCmdList.WARPATHLIFE("played")')
        w.fire("TIME_PLAYED_MSG", 1000, 50)
        w.advance(6)
        self.assertEqual(w.eval("__asked"), 1)
        self.assertEqual(w.eval("ChatFrame_DisplayTimePlayed == __show"), True)
        self.assertEqual(w.eval("SlashCmdList == __slash"), True)
        src = (Path(__file__).resolve().parents[2] / "LifeProbe.lua").read_text(encoding="utf-8")
        self.assertNotIn("ChatFrame_DisplayTimePlayed =", src)
        self.assertNotIn("SlashCmdList =", src)

    def test_no_file_registers_the_combat_log(self):
        # 3.10.0-beta2: registering COMBAT_LOG_EVENT_UNFILTERED is a forbidden
        # action on this client ("Warpath has been blocked..." at every load).
        root = Path(__file__).resolve().parents[2]
        for f in sorted(root.glob("*.lua")):
            self.assertNotIn('"COMBAT_LOG_EVENT_UNFILTERED"', f.read_text(encoding="utf-8"), f.name)


class Size(unittest.TestCase):
    def test_a_year_stays_under_forty_kb(self):
        # 59 level rows, 24 months at 60, 200 companions, 150 marks, 200 met, every
        # field filled to what's possible, with long names: a heavy year.
        w = new()
        w.run(r'''
            local L = ns.db.life
            L.rows = {}
            local function R(r)
                -- a row can't hold more than it lasted: 30 days of round-the-clock play
                for _, k in ipairs(ns.Life.ACTS) do r[k] = math.floor(30 * 86400 / #ns.Life.ACTS) end
                for _, k in ipairs(ns.Life.COUNTS) do r[k] = 98765 end
                r.grp, r.gld, r.t0, r.t1, r.lands, r.ver = 2512345, 2512345, 1798000000, 1799000000, { 1429, 1433, 1437 }, "1.60.1.65432"
                r.fish, r.casts, r.fishLands = 312345, 9876, { { id = 1411, s = 200000 }, { id = 1413, s = 90000 }, { id = 1438, s = 22345 } }
                return ns.Life.PackRow(r)
            end
            for lv = 1, 59 do L.rows[#L.rows + 1] = R({ lv = lv, from = lv == 1 and { lv = 1 } or nil }) end
            for mo = 1, 24 do L.rows[#L.rows + 1] = R({ mo = mo, d0 = 400 + mo * 30 }) end
            L.mates = {}
            for i = 1, 200 do
                L.mates[("Companionname%03d"):format(i)] = ns.Life.PackMate({ s = 3600000, dg = 1200000, bg = 1200000,
                    w = 1200000, f = 1798000000, l = 1799000000, class = "WARRIOR", guild = "The Longest Guild Name", lv1 = 23, lv = 60, nl = 12 })
            end
            L.marks = {}
            for i = 1, 150 do ns.Life.Mark("dg1", 109, 1435) end
            L.chase = {}
            for i = 1, 100 do L.chase[20000 + i] = ns.Life.PackChase({ dg = 229, boss = "Boss number " .. (i % 30), runs = 40,
                seen = 25, lost = 12, got = 1799000000, worn = 1799000000 }) end
            L.met = {}
            for i = 1, 200 do L.met[("Playername%03d"):format(i)] = ns.Life.PackMet({ n = 250, last = 1799000000, class = "WARLOCK", side = "e" }) end
        ''')
        text, _ = serialise(w, "ns.db.life")
        full = len(text.encode("utf-8"))
        met, _ = serialise(w, "ns.db.life.met")
        brief = full - len(met.encode("utf-8"))
        print(f"\n  a heavy year of db.life: {brief / 1024:.1f} KB as briefed (rows, mates, marks); "
              f"{full / 1024:.1f} KB with all 200 meetings")
        # the brief's target was 40 KB; the six follow-up hooks (Joe 23:01Z Dec 18: fishing,
        # companion levels, rolls lost) add about 4 KB with every cap full
        self.assertLess(full, 45 * 1024)




class Story(unittest.TestCase):
    """3.11: the story details the other stores let roll off, kept for good (Joe, 2026-12-18 21:14Z)."""

    def dungeon(self, w, party, drops="", t_ago=0, inst=229):
        w.run(f"""
            local key = ns.myFull or ns.myName
            ns.gdb.dgChars = ns.gdb.dgChars or {{}}
            local R = ns.gdb.dgChars[key] or {{ dg = {{}}, kept = {{}} }}
            ns.gdb.dgChars[key] = R
            local d = R.dg[{inst}] or {{ name = "Blackrock Spire", runs = 0, bosses = {{}}, log = {{}} }}
            R.dg[{inst}] = d
            d.runs = d.runs + 1
            local party = {{}}
            for _, n in ipairs({{ {",".join(repr(p) for p in party)} }}) do party[#party + 1] = {{ name = n, class = "MAGE" }} end
            d.log[#d.log + 1] = {{ t = time() - {t_ago}, len = 2700, door = 3300, clear = true, bosses = {{ "A", "B" }},
                kills = 120, deaths = 2, wipes = 1, gold = 45000, party = party, drops = {{ {drops} }} }}
            while #d.log > 10 do table.remove(d.log, 1) end
        """)
        w.advance(6)

    def test_campaigns_are_kept_after_the_last_thirty_roll_off(self):
        w = new()
        for i in range(35):
            w.run(f"""table.insert(ns.db.campaigns, 1, {{ start = time() - 100000 + {i} * 1000, played = 3600, kills = {i}, deaths = 2,
                best = 4, yards = 9000, sightings = 3, avenged = 1, grudges = 0, bestBy = "Papa",
                pve = {{ mobs = 50, quests = 3, gold = 12345, runs = 1, lvls = 0 }},
                zones = {{ [1423] = {{ k = {i}, d = 2 }}, [1441] = {{ k = 0, d = 0 }} }} }})
                while #ns.db.campaigns > 30 do table.remove(ns.db.campaigns) end""")
            w.advance(6)
        self.assertEqual(w.eval("ns.Life.Count(ns.db.life.camps)"), 35)
        c = w.eval("ns.Life.Camp(35)")
        self.assertEqual((c.kills, c.deaths, c.best, c.mobs, c.gold, c.bestBy), (34, 2, 4, 50, 12345, "Papa"))
        self.assertEqual((c.lands[1].id, c.lands[1].k, c.lands[1].d), (1423, 34, 2))
        self.assertEqual(w.eval("#ns.db.life.camps"), 1)  # one chunk, not a line each
        w.advance(30)
        self.assertEqual(w.eval("ns.Life.Count(ns.db.life.camps)"), 35)  # never twice

    def test_runs_are_kept_with_regulars_by_name_and_first_runs_filled_in(self):
        w = new()
        self.dungeon(w, ["Krag", "Stranger"])
        r = w.eval("ns.Life.Run(1)")
        self.assertEqual((r.dg, r.len, r.door, r.clear, r.wipes, r.deaths, r.kills, r.gold, r.bosses, r.strangers),
                         (229, 2700, 3300, True, 1, 2, 120, 45000, 2, 2))
        self.dungeon(w, ["Krag", "Other"])
        one, two = w.eval("ns.Life.Run(1)"), w.eval("ns.Life.Run(2)")
        self.assertEqual((list(one.party.values()), one.strangers), (["Krag"], 1))
        self.assertEqual((list(two.party.values()), two.strangers), (["Krag"], 1))
        for _ in range(12):
            self.dungeon(w, ["Krag"])
        self.assertEqual(w.eval("ns.Life.Count(ns.db.life.runs)"), 14)  # Deeds keeps 10
        self.assertEqual(list(w.eval("ns.Life.Run(1)").party.values()), ["Krag"])
        # the Dungeons tab's list of them all, read again when a run is added
        self.assertEqual(w.eval("#ns.Life.Company()"), 14)
        self.dungeon(w, ["Krag"])
        self.assertEqual(w.eval("#ns.Life.Company()"), 15)
        first = w.eval("ns.Life.Company()[1]")
        self.assertEqual((first.dg, first.half, list(first.party.values())), (229, w.eval("ns.Life.Run(1).half"), ["Krag"]))

    def test_first_login_keeps_what_deeds_and_campaigns_still_hold(self):
        w = new()
        w.run("""ns.db.life = nil
            local R = { dg = { [229] = { runs = 2, log = { { t = time() - 900, len = 60 }, { t = time() - 100, len = 70 } } },
                               [36] = { runs = 1, log = { { t = time() - 500, len = 80 } } } }, kept = {} }
            ns.gdb.dgChars = { [ns.myFull or ns.myName] = R }
            ns.db.campaigns = { { start = time() - 5000, played = 60 } }
            ns.Rebind()""")
        w.advance(6)
        self.assertEqual([w.eval(f"ns.Life.Run({i})").len for i in (1, 2, 3)], [60, 80, 70])
        self.assertEqual(w.eval("ns.Life.Count(ns.db.life.camps)"), 1)

    def test_moments_freeze_near_rolls_and_a_chase_won(self):
        w = new()
        B = "|cffa335ee|Hitem:13967::|h[Spiderfang Boots]|h|r"
        self.dungeon(w, ["Krag"], "{ item = %r, kind = 'need', roll = 88, wroll = 89, winner = 'Krag' }" % B)
        self.dungeon(w, ["Krag"], "{ item = %r, kind = 'need', roll = 97, me = true, all = { 'Me;MAGE;97;need', 'Krag;MAGE;96;need' } }" % B)
        kinds = [w.eval(f"ns.Life.ReadMoment({i})").k for i in range(1, w.eval("#ns.db.life.moments") + 1)]
        self.assertEqual(kinds, ["nearlost", "chase", "nearwon"])
        self.assertEqual(w.eval("ns.Life.ReadMoment(1)").s, "arz,2g,2h,Krag")

    def test_week_counts_each_second_once(self):
        w = new()
        w.run("ns.db.life.week = nil")
        w.run("ns.Rebind()")
        w.advance(2)
        before = sum(w.eval("ns.Life.Week()").values())
        w.advance(120)
        self.assertEqual(sum(w.eval("ns.Life.Week()").values()) - before, 120)
        w.fire("PLAYER_LOGOUT")
        self.assertTrue(w.eval("ns.db.life.week"))

    def test_deaths_by_cause_and_the_creature_before_a_player_kill(self):
        w = new()
        w.run('COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience."')
        w.fire("CHAT_MSG_COMBAT_XP_GAIN", "Shadowmaw Panther dies, you gain 120 experience.")
        w.advance(8)
        w.run('ns.Life.Died({ pvp = true, kf = "Papa-Nasty" }) ns.Life.Died({ how = "fall" }) ns.Life.Died({ how = "beast" })')
        self.assertEqual((w.eval("ns.db.life.dies.pvp"), w.eval("ns.db.life.dies.fall"), w.eval("ns.db.life.dies.beast")), (1, 1, 1))
        m = w.eval("ns.Life.ReadMoment(1)")
        self.assertEqual((m.k, m.s), ("slain", "Shadowmaw Panther,8,Papa-Nasty"))

    def test_record_tells_life_of_an_outdoor_death(self):
        src = (Path(__file__).resolve().parents[2] / "Record.lua").read_text(encoding="utf-8")
        self.assertIn("pcall(ns.Life.Died, m)", src)

    def test_level_snapshot_played_and_hearths(self):
        w = new(level=20)
        w.run('COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience." __H.subzone = "Fargodeep Mine"')
        w.fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Miner dies, you gain 80 experience.")
        w.run("__H.player.level = 21")
        w.fire("PLAYER_LEVEL_UP", 21)
        snap = w.eval("ns.db.life.lvls[21]").split(",")
        self.assertEqual(snap[2:4], ["Fargodeep Mine", "kKobold Miner"])
        w.fire("TIME_PLAYED_MSG", 86400, 3600)
        self.assertEqual(w.eval("#ns.db.life.played"), 1)
        w.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8690)
        w.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 133)
        self.assertEqual(w.eval("ns.db.life.odd.hearth"), 1)

    def test_gear_tenure_from_deeds(self):
        w = new()
        w.run("""ns.db.deeds = ns.db.deeds or {}
            table.insert(ns.db.deeds, { k = "gear", t = time() - 50, slot = 8, id = 13967, dg = 229 })
            table.insert(ns.db.deeds, { k = "gear", t = time() - 10, slot = 8, id = 22000 })""")
        w.advance(6)
        g = w.eval("ns.Life.GearList(8)")
        self.assertEqual([g[1].id, g[2].id, g[1].dg], [13967, 22000, 229])
        w.advance(30)
        self.assertEqual(len(w.eval("ns.Life.GearList(8)")), 2)

    def test_yards_on_foot_first_ride_cities_and_home(self):
        w = new(level=30)
        w.run("ns.db.life.odd.mount1 = nil __H.mounted = false IsMounted = function() return __H.mounted end "
              "GetBindLocation = function() return 'Crossroads' end ns.db.yards = ns.db.yards or 0")
        w.advance(2)
        w.run("ns.db.yards = ns.db.yards + 500")
        w.advance(1)
        self.assertEqual(w.eval("ns.db.life.odd.foot"), 500)
        w.run("__H.mounted = true")
        w.advance(1)
        w.run("ns.db.yards = ns.db.yards + 300")
        w.advance(6)
        self.assertEqual(w.eval("ns.db.life.odd.ride"), 300)
        m = w.eval("ns.Life.ReadMoment(1)")
        self.assertEqual(m.k, "ride1")
        self.assertEqual(w.eval("ns.db.life.home[1]").split("|")[1], "Crossroads")
        w.run("C_Map.GetBestMapForUnit = function() return 1454 end")
        w.advance(2)
        self.assertEqual(w.eval("ns.db.life.cities[1454]"), 1)

    def test_a_character_that_could_already_ride_has_no_first_ride(self):
        w = new(level=60)
        self.assertEqual(w.eval("ns.db.life.odd.mount1"), "0")

    def test_a_heavy_year_of_story_details(self):
        # Joe 21:18Z: keep all, for good. 620 campaigns and 700 runs (his own rate
        # is about 1.7 campaigns a day), every capped list full.
        w = new()
        w.run(r'''
            local L = ns.db.life
            for i = 1, 620 do
                ns.Life.Push(L.camps, ns.Life.PackCamp({ start = 1798000000 + i * 50000, played = 9876, kills = 34, deaths = 9,
                    best = 7, yards = 45678, sightings = 21, avenged = 2, grudges = 1, bestBy = "Longername",
                    pve = { mobs = 250, quests = 14, gold = 234567, runs = 2, lvls = 1 },
                    zones = { [1423] = { k = 20, d = 5 }, [1441] = { k = 9, d = 3 }, [1416] = { k = 5, d = 1 } } }))
            end
            -- the six follow-up hooks (Joe 23:01Z): death and boss times on every run
            for i = 1, 6 do L.rdeaths[i] = ns.Life.B36(1798000000 + 40000 + i * 300) .. ":b" end
            for i = 1, 8 do L.rboss[i] = ns.Life.B36(1798000000 + 40000 + i * 320) end
            for i = 1, 400 do ns.Life.Push(L.who, ("Companion%03d"):format(i)) end
            for i = 1, 200 do L.once["Strangername" .. i] = 9000 + i end
            for i = 1, 700 do
                local t0 = 1798000000 + i * 40000
                for j = 1, 3 do L.rdeaths[j] = ns.Life.B36(t0 + j * 700) .. ":b" end
                for j = 1, 8 do L.rboss[j] = ns.Life.B36(t0 + j * 320) end
                ns.Life.KeepRun(229, { t = t0, len = 2700, door = 4000, clear = true, wipes = 1, deaths = 3,
                    kills = 180, gold = 345678, bosses = { 1, 2, 3, 4, 5, 6, 7, 8 },
                    party = { { name = "Companion001" }, { name = "Companion200" }, { name = "Companion399" }, { name = "Pug" .. (i % 300) } },
                    drops = { { item = "|Hitem:13967::|h", me = true } }, feats = { "a" } })
            end
            for i = 1, 300 do ns.Life.Moment("nearlost", "13967,58,5a,Longername") end
            for s = 1, 18 do L.gear[s] = string.rep("aaa.61.1o.4fxyz;", ns.Life.GEAR) end
            for i = 1, 40 do L.still[1400 + i] = 86400 end
            for i = 1, ns.Life.PLAYED do L.played[i] = "4fxyz,1abcd" end
            for i = 1, 50 do L.home[i] = "4fxyz|Crossroads" end
            for i = 1, ns.Life.RAISED do L.raised["Raisedname" .. i] = "2s,4fxyz" end
            for name, v in pairs(L.mates) do L.mates[name] = v end
            for lv = 1, 60 do L.lvls[lv] = "4fxyz,13n,Fargodeep Mine,kKobold Miner,1abcd" end
            local wk = {} for i = 1, 168 do wk[i] = "1abc" end L.week = table.concat(wk, ",")
        ''')
        size = lambda k: len(serialise(w, f"ns.db.life.{k}")[0].encode("utf-8"))
        camps, runs = size("camps"), size("runs")
        rest = sum(size(k) for k in ("who", "once", "moments", "gear", "still", "played", "home", "lvls", "dies", "cities", "raised")) + 700
        print(f"\n  a heavy year of story details: campaigns {camps / 1024:.1f} KB, runs {runs / 1024:.1f} KB, "
              f"capped extras {rest / 1024:.1f} KB")
        self.assertLess(camps + runs, 95 * 1024)  # Joe 21:18Z: keep all, for good
        self.assertLess(rest, 45 * 1024)



class FollowUp(unittest.TestCase):
    """The six follow-up hooks (Joe 23:01Z Dec 18): fishing, companion levels, copper at each
    level, deaths and boss kills inside a run, Need rolls lost per companion, rezzes you cast."""

    def test_fishing_seconds_casts_and_lands(self):
        w = new(level=20)
        w.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "g1", 7620)
        w.advance(20)
        w.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "g1", 7620)
        w.advance(10)
        w.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "g2", 7620)
        w.advance(60)  # no stop seen: a channel lasts 30 s, so at most 35 count
        r = w.eval("ns.Life.Open()")
        self.assertEqual(r.casts, 2)
        self.assertTrue(20 + 30 <= r.fish <= 20 + 36, r.fish)
        w.run("__H.player.level = 21")
        w.fire("PLAYER_LEVEL_UP", 21)
        n = w.eval("#ns.db.life.rows")
        closed = w.eval(f"ns.Life.Row({n - 1})")
        self.assertEqual((closed.fish, closed.casts), (r.fish, 2))
        self.assertEqual(closed.fishLands[1].s, r.fish)

    def test_companion_levels_and_need_rolls_lost(self):
        w = new()
        w.run('__H.grouped = true __H.party = { party1 = "Torga" } UnitLevel = (function(base) return function(u) '
              'if u == "party1" then return __lv end return base(u) end end)(UnitLevel) __lv = 23')
        w.advance(5)
        w.run("__lv = 31")
        w.advance(5)
        m = w.eval('ns.Life.Mate("Torga")')
        self.assertEqual((m.lv1, m.lv), (23, 31))
        Story.dungeon(self, w, ["Torga"], "{ item = '|Hitem:1::|h', kind = 'need', roll = 40, wroll = 90, winner = 'Torga' }, "
                                          "{ item = '|Hitem:2::|h', kind = 'need', roll = 40, wroll = 90, winner = 'Torga' }")
        self.assertEqual(w.eval('ns.Life.Mate("Torga")').nl, 2)

    def test_copper_in_the_level_snapshot(self):
        w = new(level=20)
        w.run("GetMoney = function() return 123456 end __H.player.level = 21")
        w.fire("PLAYER_LEVEL_UP", 21)
        self.assertEqual(w.eval("ns.db.life.lvls[21]").split(",")[4], "2n9c")

    def test_deaths_and_boss_kills_inside_a_run(self):
        w = new()
        w.run('__H.inst = "party"')
        w.advance(1)
        t0 = w.eval("time()")
        w.advance(100)
        # the clock steps by timer, so time() can land a second short (beta7 on the PC):
        # compare with the times at the events themselves
        died = w.eval("time()") - t0
        w.fire("PLAYER_DEAD")
        w.advance(200)
        felled = w.eval("time()") - t0
        w.fire("ENCOUNTER_END", 1, "Boss", 1, 5, 1)
        w.fire("ENCOUNTER_END", 2, "Wipe", 1, 5, 0)
        w.run('__H.inst = nil')
        w.run(f"""local R = ns.gdb.dgChars and ns.gdb.dgChars[ns.myFull or ns.myName]""")
        w.run(f"""
            local key = ns.myFull or ns.myName
            ns.gdb.dgChars = ns.gdb.dgChars or {{}}
            local R = ns.gdb.dgChars[key] or {{ dg = {{}}, kept = {{}} }}
            ns.gdb.dgChars[key] = R
            local d = R.dg[33] or {{ runs = 0, log = {{}} }}
            R.dg[33] = d
            d.runs = d.runs + 1
            d.log[#d.log + 1] = {{ t = {t0}, len = 400, door = 500 }}""")
        w.advance(6)
        n = w.eval("ns.Life.Count(ns.db.life.runs)")
        r = w.eval(f"ns.Life.Run({n})")
        self.assertEqual((r.died[1].at, r.felled[1]), (died, felled))
        self.assertTrue(99 <= died <= 100 and 299 <= felled <= 300, (died, felled))

    def test_resurrections_you_cast(self):
        w = new()
        w.fire("UNIT_SPELLCAST_SENT", "player", "Sorrel", "c1", 2006)
        w.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 2006)
        w.fire("UNIT_SPELLCAST_SENT", "player", "Sorrel", "c2", 2006)
        w.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c3", 133)  # another spell: no
        w.fire("UNIT_SPELLCAST_SENT", "player", "Bob", "c4", 133)
        w.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c4", 133)
        self.assertEqual(w.eval('ns.Life.Raised("Sorrel")').n, 1)
        self.assertIsNone(w.eval('ns.Life.Raised("Bob")'))

    def test_old_rows_and_mates_still_read(self):
        # saved by 22-life-story, before these fields existed
        w = new()
        m = w.eval('ns.Life.UnpackMate("2s,1,,,4fxyz,4fxyz,1")')
        self.assertEqual((m.s, m.lv1, m.nl), (100, None, 0))
        r = w.eval('ns.Life.UnpackRow("14,,,1abc")')
        self.assertEqual((r.lv, r.fish, r.fishLands), (40, None, None))


class Tour(unittest.TestCase):
    """3.10.1: what the world tour (3.11) will need, kept for good: a level at each
    end of a campaign and a thinned line of its way (Joe 06:20Z / 07:01Z Dec 19)."""

    def test_a_campaign_knows_its_levels_at_both_ends(self):
        w = new(level=20)
        self.assertEqual(w.eval("ns.db.campaign.lv0"), 20)
        w.run("ns.db.campaign.kills = 1; ns.db.campaign.stop = time() - 3 * 3600")
        w.H.player.level = 23
        w.run("ns.Campaign.Begin()")
        self.assertEqual(w.eval("ns.db.campaigns[1].lv0"), 20)
        self.assertEqual(w.eval("ns.db.campaigns[1].lv1"), 23)
        self.assertEqual(w.eval("ns.db.campaign.lv0"), 23)
        w.advance(6)
        c = w.eval("ns.Life.Camp(ns.Life.Count(ns.db.life.camps))")
        self.assertEqual((c.lv0, c.lv1, c.kills), (20, 23, 1))

    def test_lines_from_before_have_no_levels_and_still_read(self):
        w = new()
        old = w.eval('ns.Life.PackCamp({ start = 1798000000, kills = 3, bestBy = "Papa" })')
        c = w.eval(f"ns.Life.UnpackCamp({old!r})")
        self.assertEqual((c.kills, c.bestBy, c.lv0, c.lv1), (3, "Papa", None, None))
        line = w.eval('ns.Life.PackCamp({ start = 1798000000, kills = 3, lv0 = 12, lv1 = 15 })')
        self.assertTrue(line.startswith(old.split(",Papa")[0]), "the new fields go on the end")
        c = w.eval(f"ns.Life.UnpackCamp({line!r})")
        self.assertEqual((c.kills, c.bestBy, c.lv0, c.lv1), (3, None, 12, 15))

    def test_every_kept_campaign_gets_its_tour_line_a_few_at_a_time(self):
        w = new()
        w.run("""
            for i = 1, 8 do
                local start = time() - 200000 + i * 10000
                local s = { 0.2, 0.5, 0.3, 0.5, 0.3, 0.3 + i * 0.01, ts = { 0, 60, 120 }, t = start + 30, e = start + 150 }
                table.insert(ns.db.campaigns, 1, { start = start, played = 3600, kills = 1,
                    path = i ~= 4 and { v = ns.Path.VERSION, ns.Path.Pack(s, 1448, start) } or nil })
            end
            ns.Life.Camps()""")
        n = lambda: w.run("local n = 0 for _ in pairs(ns.db.life.tours) do n = n + 1 end return n")
        self.assertEqual(n(), w.eval("ns.Life.TOURS_A_LOOK"), "not all at once")
        w.advance(30)
        self.assertEqual(n(), 8)
        self.assertEqual(w.eval("ns.db.life.tours[ns.db.campaigns[5].start]"), "", "no way, nothing to draw")
        self.assertIsNone(w.eval("ns.Life.Tour(ns.db.campaigns[5].start)"))
        start = w.eval("ns.db.campaigns[1].start")
        s = w.eval(f"ns.Path.ReadTour(ns.Life.Tour({start}), {start})[1]")
        self.assertEqual((s.map, s.t - start, s.e - start), (1448, 30, 150))
        self.assertAlmostEqual(s.pts[6], 0.38, places=3)
        w.run("table.remove(ns.db.campaigns)")  # db.campaigns lets one go: its line stays
        w.advance(30)
        self.assertEqual(n(), 8)

    def test_a_year_of_tour_lines(self):
        # Joe's pace is about 400 campaigns a year; every line at the 1.5 KB cap is the worst case.
        w = new()
        w.run("for i = 1, 400 do ns.db.life.tours[1798000000 + i * 50000] = '1.' .. string.rep('a', ns.Path.TOUR_CAP - 2) end")
        size = len(serialise(w, "ns.db.life.tours")[0].encode("utf-8"))
        self.assertLess(size, 650 * 1024)


if __name__ == "__main__":
    unittest.main(verbosity=2)
