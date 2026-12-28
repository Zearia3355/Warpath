#!/usr/bin/env python3
"""What the player sees of the guild war log (LogView.lua, and its readers in
Map.lua, Ledger.lua, ChronLedgerWilds.lua and Commands.lua), against the real
addon code under Lua 5.1.

    python tools/harness/test_logview.py
    python tools/harness/test_logview.py LargeLog      # prints the timings
    python tools/harness/mutate_logview.py             # proves each test can fail

Built on test_log.py's helpers (boot, packing, filing).
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_log import ADDON_DIR, DAY, boot, file, kills, lua_str, pack_events, people  # noqa: E402

NOW = 1795400000
BOB = "bobsmith@abc"


def map_on(w, viewed=1448):
    w.run(f"ns.cfg.share = true; ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = {viewed}")


def pins(w):
    """The guild kills and deaths drawn now: {id or from: (kind, x, y, alpha, source)}.

    Kills close together share one sword (3.10.6, kind "many"): each kill it
    stands for is listed, at its own spot and strength."""
    w.eval("ns.Redraw()")
    rows = w.eval("""(function() local t = {}
        local function add(kind, d, x, y, a)
            if kind ~= "skill" and kind ~= "sdeath" then return end
            t[#t + 1] = table.concat({ d.id or d.from, kind, x, y, a, d.log and "log" or "live",
                d.from or "", d.vn or "", d.vc or "" }, ",")
        end
        for _, f in ipairs(WarpathOverlay.__children) do
            if f.kind and f.tex and f:IsShown() then
                if f.kind == "many" then
                    for _, q in ipairs(f.d.list) do add(q.kind, q.d, q.x, -q.y, q.a) end
                else
                    local _, _, _, a = f.tex:GetVertexColor()
                    local _, _, _, x, y = f:GetPoint(1)
                    add(f.kind, f.d, x, y, a)
                end
            end
        end
        return table.concat(t, ";") end)()""")
    out = {}
    for r in filter(None, (rows or "").split(";")):
        key, kind, x, y, a, src, frm, vn, vc = r.split(",")
        assert key not in out, f"{key} drawn twice"
        out[key] = dict(kind=kind, x=float(x), y=float(y), a=float(a), src=src, frm=frm, vn=vn, vc=vc)
    return out


def count_pins(w):
    """How many guild kills and deaths the map shows, counting each kill a shared sword stands for."""
    w.eval("ns.Redraw()")
    return w.eval("""(function() local n = 0
        for _, f in ipairs(WarpathOverlay.__children) do
            if f.kind and f.tex and f:IsShown() then
                for _, q in ipairs(f.kind == "many" and f.d.list or { f }) do
                    if q.kind == "skill" or q.kind == "sdeath" then n = n + 1 end
                end
            end
        end return n end)()""")


def fade(w, t):
    return w.eval(f"ns.GuildFade({{ t = {t} }}, time())")


def put(w, who, install, session, specs, ppl=None):
    recs = pack_events(w, specs, session)
    n, why = file(w, who, install, session, recs, ppl)
    assert n == len(specs), (n, why)


def ev(num, t, kind="K", x=0.3, y=0.7, map=1448, **kw):
    return dict(num=num, t=t, kind=kind, map=map, x=x, y=y, person=1, **kw)


def gmark(w, kind, x, y, t, frm, gid=None, ng=False):
    extra = (f", id = {lua_str(gid)}" if gid else "") + (", ng = true" if ng else "")
    w.run(f"""local z = ns.ZoneData(1448) z.gmarks = z.gmarks or {{}}
        z.gmarks[#z.gmarks + 1] = {{ kind = {lua_str(kind)}, x = {x}, y = {y}, t = {t}, from = {lua_str(frm)},
            full = {lua_str(frm)}{extra} }}""")


def chat(w):
    return "\n".join(w.chat)


class Pins(unittest.TestCase):
    def setUp(self):
        self.w = boot(now=NOW)
        map_on(self.w)
        self.ppl = people(self.w, {1: ("Grimtusk", "WARRIOR")})

    def test_an_event_from_two_days_ago_draws_as_a_guild_pin_at_its_place_with_the_right_fade(self):
        t = NOW - 2 * DAY
        put(self.w, "Bob Smith", "abc", t - 100, [ev(1, t)], self.ppl)
        got = pins(self.w)
        self.assertEqual(list(got), [f"{BOB}:{t - 100}:1"])
        p = got[f"{BOB}:{t - 100}:1"]
        self.assertEqual(p["kind"], "skill")
        self.assertEqual((p["frm"], p["vn"], p["vc"]), ("Bob Smith", "Grimtusk", "WARRIOR"))
        self.assertAlmostEqual(p["x"], 0.3 * 1002, delta=1.0)
        self.assertAlmostEqual(abs(p["y"]), 0.7 * 668, delta=1.0)
        want = fade(self.w, t)
        self.assertGreater(want, 0.03)
        self.assertLess(want, 0.9, "two days old: well into its fade")
        self.assertAlmostEqual(p["a"], want, places=4)
        # a death draws as a guild death; the tooltip's fields are the live pin's
        put(self.w, "Bob Smith", "abc", t - 100, [ev(2, t + 60, kind="D", x=0.6, y=0.2)])
        self.assertEqual(pins(self.w)[f"{BOB}:{t - 100}:2"]["kind"], "sdeath")
        self.assertEqual(self.w.eval("ns.LogView.Pins(1448)[1].from"), "Bob Smith")

    def test_a_live_pin_with_the_same_id_is_not_drawn_twice(self):
        t, s = NOW - 3600, NOW - 7200
        put(self.w, "Bob Smith", "abc", s, [ev(1, t)])
        gmark(self.w, "K", 0.3, 0.7, t + 2, "Bob Smith", gid=f"{BOB}:{s}:1")
        got = pins(self.w)
        self.assertEqual(len(got), 1)
        self.assertEqual(got[f"{BOB}:{s}:1"]["src"], "live")

    def test_an_unnumbered_live_pin_of_the_same_kill_is_not_drawn_twice(self):
        # Bob on 3.8.5: his kill reached you live, then his seed carries it
        t = NOW - 3 * 3600
        gmark(self.w, "K", 0.3001, 0.7002, t + 40, "Bob Smith")
        put(self.w, "Bob Smith", "seed", 1, [ev(1, t)])
        self.assertEqual(count_pins(self.w), 1)
        # someone else's kill on the same spot is a kill of its own
        put(self.w, "Ann Lee", "a1", NOW - 9000, [ev(1, t)])
        self.assertEqual(count_pins(self.w), 2)

    def test_a_pin_doesnt_jump_when_the_same_event_arrives_another_way(self):
        t, s = NOW - 2 * DAY, NOW - 2 * DAY - 500
        put(self.w, "Bob Smith", "abc", s, [ev(1, t)])
        before = pins(self.w)[f"{BOB}:{s}:1"]
        # a copy of it as a live pin, stamped when it reached you (now)
        gmark(self.w, "K", 0.3, 0.7, NOW, "Bob Smith", gid=f"{BOB}:{s}:1")
        after = pins(self.w)[f"{BOB}:{s}:1"]
        self.assertAlmostEqual(after["x"], before["x"], delta=0.5)
        self.assertAlmostEqual(after["y"], before["y"], delta=0.5)
        self.assertLessEqual(after["a"], before["a"] + 1e-6, "it may only fade")

    def test_shared_own_and_forgotten_events_are_not_drawn(self):
        t = NOW - 600
        put(self.w, "Ann Lee", "a1", NOW - 900, [ev(1, t, shared="true")])
        put(self.w, "Tester", "other-pc", NOW - 900, [ev(1, t, x=0.5)])
        put(self.w, "Cid Roe", "c1", NOW - 900, [ev(1, t, x=0.7)])
        put(self.w, "Bob Smith", "abc", NOW - 900, [ev(1, t, x=0.1)])
        self.assertEqual(sorted(pins(self.w)), sorted([f"{BOB}:{NOW - 900}:1", f"cidroe@c1:{NOW - 900}:1"]))
        self.w.eval('ns.Log.Forget("Cid Roe")')
        self.assertEqual(list(pins(self.w)), [f"{BOB}:{NOW - 900}:1"])

    def test_with_sharing_off_nothing_from_the_log_is_drawn(self):
        put(self.w, "Bob Smith", "abc", NOW - 900, [ev(1, NOW - 600)])
        self.assertEqual(count_pins(self.w), 1)
        self.w.run("ns.cfg.share = false")
        self.assertEqual(count_pins(self.w), 0)
        self.assertEqual(self.w.eval("#ns.LogView.Pins(1448)"), 0)
        self.assertEqual(self.w.eval("#ns.LogView.Maps({})"), 0)

    def test_the_guild_layer_switch_hides_them(self):
        put(self.w, "Bob Smith", "abc", NOW - 900, [ev(1, NOW - 600)])
        self.w.run("ns.cfg.layers.guildMarks = false")
        self.assertEqual(count_pins(self.w), 0)

    def test_a_map_this_character_never_visited_still_shows_them(self):
        map_on(self.w, 1440)
        self.assertIsNone(self.w.eval("ns.db.maps[1440]"))
        put(self.w, "Bob Smith", "abc", NOW - 900, [ev(1, NOW - 600, map=1440)])
        self.assertEqual(count_pins(self.w), 1)
        self.assertIsNone(self.w.eval("ns.db.maps[1440]"), "drawing adds nothing to saved data")

    def test_older_than_three_days_is_not_drawn(self):
        put(self.w, "Bob Smith", "abc", NOW - 5 * DAY, [ev(1, NOW - 4 * DAY), ev(2, NOW - 2 * DAY)])
        self.assertEqual(count_pins(self.w), 1)
        # past a pin's life it isn't even looked at (and "show all" doesn't
        # bring back the log's older days: only live pins are kept that long)
        self.assertEqual(self.w.eval("#ns.LogView.Pins(1448)"), 1)
        self.w.run("ns.S.showAll = true")
        self.assertEqual(count_pins(self.w), 1)


class Steadiness(unittest.TestCase):
    """As time passes with no new data, no pin appears and none gets more opaque."""

    def test_log_pins_only_fade(self):
        w = boot(now=NOW)
        map_on(w)
        s = NOW - 4 * DAY
        ages = [60, 1800, 7000, 7300, 20000, DAY, 2 * DAY, 2.6 * DAY]
        put(w, "Bob Smith", "abc", s, [ev(i + 1, NOW - int(a), x=0.1 + 0.1 * i, y=0.2 + 0.07 * i)
                                       for i, a in enumerate(ages)])
        # one of them also came live, stamped later; and Ann's, a minute old
        gmark(w, "K", 0.3, 0.34, NOW - 7000 + 30, "Bob Smith", gid=f"{BOB}:{s}:3")
        put(w, "Ann Lee", "a1", NOW - 300, [ev(1, NOW - 60, x=0.85, y=0.85)])
        last = pins(w)
        self.assertGreaterEqual(len(last), len(ages) - 2)
        for step in range(1, 90):
            w.H.now = NOW + step * 3600
            got = pins(w)
            for key, p in got.items():
                self.assertIn(key, last, f"{key} appeared after {step} h with no new data")
                self.assertLessEqual(p["a"], last[key]["a"] + 1e-6, f"{key} brightened after {step} h")
                self.assertAlmostEqual(p["x"], last[key]["x"], delta=0.01)
                self.assertAlmostEqual(p["y"], last[key]["y"], delta=0.01)
            last = got
        self.assertEqual(last, {}, "all faded out after 3 days")


class Near(unittest.TestCase):
    def setUp(self):
        self.w = boot(now=NOW, roster=["Tester", "Bob Smith", "Ann Lee", "Cid Roe", "Dan Old"])
        self.w.run("ns.cfg.share = true")

    def near(self, x=0.5, y=0.5, radius=2.5, since=None):
        r = self.w.eval(f"{{ ns.LogView.Near(1448, {x}, {y}, {radius}, {since if since else 'nil'}) }}")
        return r[2], r[3], len(r[1])

    def test_each_event_counts_once_and_since_is_honoured(self):
        s = NOW - 10 * DAY
        put(self.w, "Bob Smith", "abc", s, [ev(1, NOW - 3600, x=0.5, y=0.5), ev(2, NOW - 3500, kind="D", x=0.51, y=0.5),
                                            ev(3, NOW - 3400, x=0.9, y=0.1),                   # far away
                                            ev(4, NOW - 8 * DAY, x=0.5, y=0.5),                # old
                                            ev(5, NOW - 3300, x=0.5, y=0.5, shared="true")])   # shared
        gmark(self.w, "K", 0.5, 0.5, NOW - 3590, "Bob Smith", gid=f"{BOB}:{s}:1")   # the live copy of #1
        gmark(self.w, "K", 0.5, 0.5, NOW - 3000, "Bob Smith")                         # Bob's old unnumbered pin
        gmark(self.w, "D", 0.5, 0.52, NOW - 2000, "Dan Old")                          # no log: counts from the pin
        gmark(self.w, "K", 0.5, 0.5, NOW - 1000, "Stranger Joe", ng=True)             # off the roster
        self.assertEqual(self.near(), (2, 2, 4))          # Bob's #1 and #4, his death, Dan's death
        self.assertEqual(self.near(since=NOW - DAY), (1, 2, 3))
        self.assertEqual(self.near(since=NOW - 1500), (0, 0, 0))
        self.assertEqual(self.near(radius=0.01), (2, 0, 2), "a tight radius: only the spot itself")
        self.w.run("ns.cfg.share = false")
        self.assertEqual(self.near(), (0, 0, 0))

    def test_ground_warnings_count_relayed_deaths_from_the_log(self):
        # Your one kill here, and haze enough to speak: hunting ground.
        self.w.run("""
            ns.cfg.groundAfter = 2
            local z = ns.ZoneData(1448)
            z.marks[#z.marks + 1] = { 0.5, 0.5, time() - 7200, "kill" }
            ns.AddBattle(1448, 0.5, 0.5, 3)
            ns.Ground.Forget()""")
        self.assertEqual(self.w.eval("ns.Ground.ToneAt(1448, 0.5, 0.5)"), "hunting")
        # Three deaths of Bob's that only ever reached you through the log
        # (no pin): the ground is dangerous now.
        put(self.w, "Bob Smith", "abc", NOW - 5000, [ev(i, NOW - 4000 + i, kind="D", x=0.5, y=0.5) for i in (1, 2, 3)])
        self.w.run("ns.Ground.Forget()")
        self.assertEqual(self.w.eval("ns.Ground.ToneAt(1448, 0.5, 0.5)"), "danger")

    def test_forgotten_and_own_events_dont_count(self):
        put(self.w, "Tester", "other-pc", NOW - 900, [ev(1, NOW - 600, x=0.5, y=0.5)])
        put(self.w, "Cid Roe", "c1", NOW - 900, [ev(1, NOW - 600, x=0.5, y=0.5)])
        self.assertEqual(self.near(), (1, 0, 1))
        self.w.eval('ns.Log.Forget("Cid Roe")')
        self.assertEqual(self.near(), (0, 0, 0))


class GuildPages(unittest.TestCase):
    def rows(self, w):
        return w.eval("""(function() local out = {}
            for _, e in ipairs(ns.Ledger.Stats(ns.db, ns.gdb).guild.mates) do
                out[#out + 1] = e.name .. "=" .. e.kills .. "/" .. e.deaths .. (e.pins and "p" or "") end
            table.sort(out) return table.concat(out, " ") end)()""")

    def test_a_pin_from_off_the_roster_is_left_out_of_guild_counts(self):
        w = boot(now=NOW, roster=["Tester", "Dan Old"])
        gmark(w, "K", 0.4, 0.4, NOW - 60, "Dan Old")
        gmark(w, "K", 0.4, 0.4, NOW - 50, "Dan Old", ng=True)
        gmark(w, "K", 0.4, 0.4, NOW - 40, "Party Pal", ng=True)
        self.assertEqual(self.rows(w), "Dan Old=1/0p Tester=0/0")
        lands = w.eval("(function() local g = ns.Ledger.Stats(ns.db, ns.gdb).guild return g.lands[1448].kills end)()")
        self.assertEqual(lands, 1)
        self.assertEqual(w.eval("ns.Ledger.Stats(ns.db, ns.gdb).lands[1448].gkills"), 1)
        map_on(w)
        self.assertEqual(count_pins(w), 3, "still pinned on the map")

    def guild_page(self, roster_rank="Member"):
        import book_render as B
        from harness import Wow
        typ = B.Type("game")
        w = Wow(player={"name": "Tester", "guild": "Test Guild", "faction": "Horde"},
                **({"addon_dir": ADDON_DIR} if ADDON_DIR else {}))
        w.H.now = NOW
        w.H.measure = lambda path, size, text: typ.width(path, size, text)
        w.H.lines = lambda path, size, text, width, wrap: len(typ.lines(path, size, text, width, wrap))
        w.H.height = lambda n, size, spacing: typ.height(n, size, spacing)
        rows = ",".join("{%s,%s,60,%s,%s}" % (lua_str(n), lua_str(r), lua_str("MAGE"), lua_str(note))
                        for n, r, note in (("Tester", "Member", ""), ("Bob Smith", "Member", ""),
                                           ("Dan Old", roster_rank, "a long public note about raiding")))
        w.run("__H.roster = {" + rows + "}")
        w.login(settle=10)
        return w

    def detail(self, w, name):
        P = "ns.ChronLedger.WILDS.P7.roster.cur.rows"
        for i in range(1, 6):
            if w.eval(f"{P}[{i}] and {P}[{i}].frame.e.name") == name:
                return w.eval(f"{P}[{i}].detail:GetText()"), w.eval(f"ns.Book.Wpx({P}[{i}].detail)")
        raise AssertionError(f"no row for {name}")

    def test_rows_from_old_pins_are_marked_as_it_reached_you(self):
        w = self.guild_page()
        put(w, "Bob Smith", "abc", NOW - 900, [ev(1, NOW - 600)])
        gmark(w, "K", 0.4, 0.4, NOW - 60, "Dan Old")
        w.run("ns.Chronicle.Open(false, 'ledger') ns.ChronLedger.state.page = (function() for _, c in ipairs(ns.ChronLedger.CHAPTERS) do if c.name:find([[^The Guild]]) then return c.n end end end)() ns.Chron.Render()")
        self.assertEqual(self.detail(w, "Dan Old")[0], "Member · as it reached you")
        self.assertNotIn("as it reached", self.detail(w, "Bob Smith")[0])
        line = " ".join(w.eval(f"ns.ChronLedger.WILDS.P7.line.strs[{i}]:GetText()")
                        for i in range(1, w.eval("ns.ChronLedger.WILDS.P7.line.n") + 1))
        self.assertIn("as it reached you", line)

    def test_a_long_rank_gives_way_rather_than_running_out_of_the_frame(self):
        w = self.guild_page(roster_rank="Grand Marshal of the Eastern Kingdoms and Keeper of the Western Watch")
        put(w, "Bob Smith", "abc", NOW - 900, [ev(1, NOW - 600)])
        gmark(w, "K", 0.4, 0.4, NOW - 60, "Dan Old")
        w.run("ns.Chronicle.Open(false, 'ledger') ns.ChronLedger.state.page = (function() for _, c in ipairs(ns.ChronLedger.CHAPTERS) do if c.name:find([[^The Guild]]) then return c.n end end end)() ns.Chron.Render()")
        text, width = self.detail(w, "Dan Old")
        self.assertEqual(text, "as it reached you")
        self.assertLess(width, 496 - 8 - 136, "inside the roster's frame")

    def test_without_a_log_rows_are_not_marked(self):
        w = self.guild_page()
        w.run("ns.cfg.share = false")
        gmark(w, "K", 0.4, 0.4, NOW - 60, "Dan Old")
        w.run("ns.Chronicle.Open(false, 'ledger') ns.ChronLedger.state.page = (function() for _, c in ipairs(ns.ChronLedger.CHAPTERS) do if c.name:find([[^The Guild]]) then return c.n end end end)() ns.Chron.Render()")
        self.assertNotIn("as it reached", self.detail(w, "Dan Old")[0])


class Commands(unittest.TestCase):
    def setUp(self):
        self.w = boot(now=NOW)
        map_on(self.w)
        put(self.w, "Bob Smith", "abc", NOW - 900, [ev(1, NOW - 600), ev(2, NOW - 500, kind="D")])

    def slash(self, text):
        n = len(self.w.chat)
        self.w.run(f"SlashCmdList.WARPATH({lua_str(text)})")
        return "\n".join(self.w.chat[n:])

    def test_forget_and_undo(self):
        self.assertEqual(count_pins(self.w), 2)
        out = self.slash("share forget Bob Smith")
        self.assertIn("Bob Smith's kills and deaths are hidden", out)
        self.assertIn("/warpath share forget Bob Smith undo", out)
        self.assertEqual(len(out.strip().split("\n")), 1, "one chat line")
        self.assertEqual(count_pins(self.w), 0)
        self.assertNotIn("bobsmith", self.w.eval("(function() local T = ns.Log.Tally() local s = '' for k in pairs(T.names) do s = s .. k end return s end)()"))
        self.assertEqual(self.w.eval("ns.Log.Status().events"), 2, "hidden, not deleted")
        out = self.slash("share forget bob smith UNDO")
        self.assertIn("back on your map", out)
        self.assertEqual(count_pins(self.w), 2)
        self.assertIn("usage", self.slash("share forget"))

    def test_forget_is_in_help(self):
        self.assertIn("share forget <name> [undo]", self.slash("help all"))

    def test_the_status_line_without_the_exchange(self):
        self.w.run("ns.Exchange = nil")  # the exchange ships now; this is the fallback
        out = self.slash("share status")
        self.assertIn("guild log: 1 guildmate, 2 events held, 0 holes, no catch-up in this version.", out)

    def test_the_status_line_with_the_exchange(self):
        self.w.run("ns.Exchange = { Status = function() return { last = time() - 300, waiting = 4 } end }")
        self.assertIn("guild log: 1 guildmate, 2 events held, 0 holes, last sync 5 min ago, 4 waiting.",
                      self.slash("share status"))
        self.w.run("ns.Exchange = { Status = function() error('boom') end }")
        self.assertIn("no catch-up in this version", self.slash("share status"), "an exchange error isn't fatal")

    def test_the_status_line_with_no_guild(self):
        w = boot(now=NOW, guild=None, roster=None)
        n = len(w.chat)
        w.run("SlashCmdList.WARPATH('share status')")
        self.assertIn("guild log: not open yet", "\n".join(w.chat[n:]))


class LargeLog(unittest.TestCase):
    """Pins and Near on a 90,000-event log: 100 guildmates, 30 days, 30 a day."""

    ORIGINS, DAYS, PER_DAY = 100, 30, 30

    def test_pins_stays_fast_on_90000_events(self):
        roster = ["Tester"] + [f"Mate{i:03d}" for i in range(self.ORIGINS)]
        w = boot(roster=roster, now=NOW)
        map_on(w)
        w.run(f"""
            local P, Log = ns.LogPack, ns.Log
            local circle, rnd = Log.Circle(), 1
            local function R(n) rnd = (rnd * 1103515245 + 12345) % 2147483648 return math.floor(rnd / 65536) % n end
            for o = 0, {self.ORIGINS - 1} do
                local name, ppl = string.format("Mate%03d", o), {{}}
                for n = 1, 60 do ppl[n] = P.Person({{ name = "Foe" .. R(2000), class = P.CLASSES[1 + R(9)] }}) end
                local people = P.PackPeople(ppl)
                for d = {self.DAYS}, 1, -1 do
                    local session = {NOW} - d * 86400 + R(40000)
                    local out = {{}}
                    for i = 1, {self.PER_DAY} do
                        out[i] = P.Pack({{ num = i, t = session + i * 300, kind = R(5) == 0 and "D" or "K", shared = R(4) == 0,
                            person = 1 + R(60), map = 1440 + R(20), x = R(4096) / 4096, y = R(4096) / 4096, lv = 60 }}, session)
                    end
                    assert(Log.File(circle, name, "i" .. o, session, table.concat(out), people, name) == {self.PER_DAY})
                end
            end""")
        self.assertEqual(w.eval("ns.Log.Status().events"), self.ORIGINS * self.DAYS * self.PER_DAY)
        r = w.eval("""(function() local c, LV = os.clock, ns.LogView
            LV.Reset()
            local a = c() local n = #LV.Pins(1448) local b = c()
            for _ = 1, 100 do LV.Pins(1448) end local d = c()
            local all = 0 for _, m in ipairs(LV.Maps({})) do all = all + #LV.Pins(m) end local e = c()
            local P = ns.LogPack
            ns.Log.File(ns.Log.Circle(), "Mate001", "i1", time() - 100, P.Pack({ num = 1, t = time() - 50, kind = "K",
                map = 1448, x = 0.5, y = 0.5 }, time() - 100), nil, "Mate001")
            local f = c() local n2 = #LV.Pins(1448) local g = c()
            local _, k = LV.Near(1448, 0.5, 0.5, 2.5) local h = c()
            local _, k2 = LV.Near(1448, 0.5, 0.5, 2.5) local i = c()
            return { n, n2, all, b - a, (d - b) / 100, e - d, g - f, h - g, i - h, k + k2 } end)()""")
        n, n2, allpins, cold, warm, maps, after, near_cold, near_warm, _ = (r[i] for i in range(1, 11))
        self.assertGreater(n, 0)
        self.assertEqual(n2, n + 1)
        self.assertLess(cold, 1.0, "the first Pins on a large log")
        self.assertLess(warm, 0.001, "cached")
        self.assertLess(after, 1.0, "after a new event")
        print(f"\n  90,000 events: Pins(1448) cold {cold * 1000:.0f} ms ({int(n)} pins of {int(allpins)} in 3 days), "
              f"cached {warm * 1e6:.0f} us, every map {maps * 1000:.0f} ms, after one new event {after * 1000:.0f} ms; "
              f"Near over 30 days cold {near_cold * 1000:.0f} ms, warm {near_warm * 1000:.0f} ms", file=sys.stderr)


if __name__ == "__main__":
    unittest.main()
