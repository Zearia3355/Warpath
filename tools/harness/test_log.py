#!/usr/bin/env python3
"""The guild war log's core (Log.lua, LogPack.lua, LogSeed.lua, the Ledger's
guild pages), against the real addon code under Lua 5.1.

    python tools/harness/test_log.py
    WARPATH_WTF="...\\WTF\\Account\\NAME" python tools/harness/test_log.py   # also seeds real characters
    python tools/harness/test_log.py LargeGuild                               # prints the sizes

Saved data is never written: "saving" here serialises WarpathGlobal the way
the client does (Lua source) into a temporary folder and boots a new client
from it.
"""

import hashlib
import os
import random
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402

CIRCLE = "guild:Horde:Test Guild"
ROSTER = ["Tester", "Bob Smith", "Ann Lee", "Cid Roe"]
DAY = 86400
TMP = Path(tempfile.mkdtemp(prefix="warpath-log-"))
# Load the addon from another folder (a mutated copy, to prove a test can fail).
ADDON_DIR = os.environ.get("WARPATH_LOG_ADDON")

# A Lua serialiser in the client's style (keys sorted so two runs compare),
# which also counts the distinct constants the file would hold.
SER = r"""
function(v)
    local out, consts, n = {}, {}, 0
    local function C(x) if not consts[x] then consts[x] = true n = n + 1 end end
    local function S(v, ind)
        local t = type(v)
        if t == "string" then C(v) out[#out + 1] = string.format("%q", v)
        elseif t == "number" then C(v)
            out[#out + 1] = (v == math.floor(v) and math.abs(v) < 2^53) and string.format("%d", v) or string.format("%.17g", v)
        elseif t == "boolean" then out[#out + 1] = tostring(v)
        elseif t == "table" then
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = k end
            table.sort(keys, function(a, b)
                if type(a) ~= type(b) then return type(a) < type(b) end
                return a < b
            end)
            out[#out + 1] = "{\n"
            for _, k in ipairs(keys) do
                out[#out + 1] = ind .. "\t["
                S(k, ind .. "\t")
                out[#out + 1] = "] = "
                S(v[k], ind .. "\t")
                out[#out + 1] = ",\n"
            end
            out[#out + 1] = ind .. "}"
        else out[#out + 1] = "nil" end
    end
    S(v, "")
    return { table.concat(out), n }
end"""


def lua_str(s):
    s = str(s)
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def roster_lua(names):
    rows = ",".join("{%s,%s,60,%s,%s}" % (lua_str(n), lua_str("Member"), lua_str("MAGE"), lua_str("")) for n in names)
    return "__H.roster = {" + rows + "}"


def boot(name="Tester", guild="Test Guild", roster=ROSTER, faction="Horde", saved=None, saved_global=None,
         now=None, settle=10, db=None, last=""):
    # last: the last name, for a player as WoW Forever names them (UnitName
    # the first name only, UnitFullName first and last; the roster "First Last")
    w = Wow(saved=saved, saved_global=saved_global,
            player={"name": name, "realm": last, "guild": guild, "faction": faction},
            **({"addon_dir": ADDON_DIR} if ADDON_DIR else {}))
    if now is not None:
        w.H.now = now
    if roster is not None:
        w.run(roster_lua(roster))
    if db:
        w.run(db)
    w.login(settle=settle)
    return w


def watch_seed(w):
    """Serialise WarpathDB just before and after the seed (and the circle
    load around it) runs: __seedBefore, __seedAfter."""
    w.run(f"""__SER = {SER}
        local real = ns.Log.SetCircle
        ns.Log.SetCircle = function(...)
            if __seedAfter then return real(...) end -- the first call, the one that seeds
            __seedBefore = __SER(WarpathDB)[1]
            local r = real(...)
            __seedAfter = __SER(WarpathDB)[1]
            return r
        end""")


def serialise(w, expr):
    r = w.call(w.lua.eval(SER), w.eval(expr))
    return r[1], r[2]


def save_global(w, tag):
    """Logout: the log saves, then WarpathGlobal is written as the client would."""
    w.fire("PLAYER_LOGOUT")
    text, n = serialise(w, "WarpathGlobal")
    path = TMP / f"{tag}-{random.randrange(1 << 30)}.lua"
    path.write_text("WarpathGlobal = " + text + "\n", encoding="utf-8")
    return path, len(text.encode("utf-8")), n


def save_char(w, tag):
    text, _ = serialise(w, "WarpathDB")
    path = TMP / f"{tag}-db-{random.randrange(1 << 30)}.lua"
    path.write_text("WarpathDB = " + text + "\n", encoding="utf-8")
    return path


def mint(w, kind="K", n=1, x=0.5, victim="Thrall", cls="SHAMAN", **kw):
    extra = "".join(f", {k} = {v}" for k, v in kw.items())
    w.run(f"""for i = 1, {n} do
        ns.Log.Mint({lua_str(kind)}, {{ map = 1448, x = {x}, y = 0.5, lv = 60{extra},
            person = {{ name = {lua_str(victim)} .. (i > 1 and i or ""), class = {lua_str(cls)}, guild = "Blood Oath" }} }})
    end""")


def status(w, key):
    return w.eval(f"ns.Log.Status().{key}")


def tally(w):
    return w.eval("""(function()
        local T = ns.Log.Tally()
        if not T then return nil end
        local out = {}
        for norm, r in pairs(T.names) do out[#out + 1] = norm .. "=" .. r.kills .. "/" .. r.deaths .. "/" .. r.ks end
        table.sort(out)
        local k, d = 0, 0
        for _, L in pairs(T.lands) do k, d = k + L.kills, d + L.deaths end
        return table.concat(out, " ") .. " | lands " .. k .. "/" .. d
    end)()""")


def pack_events(w, specs, session):
    """specs: list of dicts for P.Pack. Returns the packed records."""
    rows = []
    for s in specs:
        fields = ", ".join(f"{k} = {v if not isinstance(v, str) else lua_str(v)}" for k, v in s.items())
        rows.append("{" + fields + "}")
    return w.eval(f"""(function()
        local out = {{}}
        for _, e in ipairs({{{','.join(rows)}}}) do out[#out + 1] = ns.LogPack.Pack(e, {session}) end
        return table.concat(out)
    end)()""")


def file(w, name, install, session, records, people=None, sender=None, circle=CIRCLE):
    r = w.eval(f"""{{ ns.Log.File({lua_str(circle)}, {lua_str(name)}, {lua_str(install)}, {session},
        {lua_str(records)}, {lua_str(people) if people is not None else 'nil'},
        {lua_str(sender if sender is not None else name)}) }}""")
    return r[1], r[2]


def close(w, key, session, last):
    """A closure, as the originator's Have or Events message would bring it
    (exchange): only closed, whole sessions fold."""
    w.eval(f"ns.Log.Close({lua_str(key)}, {session}, {last})")


def people(w, entries):
    """{n: (name, class)} -> packed people entries."""
    body = ",".join(f"[{n}] = ns.LogPack.Person({{ name = {lua_str(a)}, class = {lua_str(c)} }})" for n, (a, c) in entries.items())
    return w.eval(f"ns.LogPack.PackPeople({{{body}}})")


def kills(w, n, t0, num0=1, person=1, shared=False, kind="K", step=60):
    return [dict(num=num0 + i, t=t0 + i * step, kind=kind, map=1448, x=0.4, y=0.6, person=person,
                 **({"shared": "true"} if shared else {})) for i in range(n)]


# ---------------------------------------------------------------------------


class Packing(unittest.TestCase):
    def setUp(self):
        self.w = boot()

    def roundtrip(self, e, session=1795400000):
        rec = pack_events(self.w, [e], session)
        return self.w.eval(f"ns.LogPack.Unpack({lua_str(rec)}, {session})"), rec

    def test_fields_at_their_limits_come_back(self):
        top = 2 ** 40 - 1
        cases = [
            dict(num=1, t=1795400000, kind="K", map=1, x=0, y=0, person=0),
            dict(num=top, t=1795400000 + 2 ** 38, kind="D", map=top, x=0.99999, y=0.99999, person=top,
                 lv=-1, streak=2 ** 20, pvp="true"),
            dict(num=7, t=1, kind="K", map=1448, x=0.5, y=0.25, person=3, lv=60, tier=255, feat="flawless", shared="true"),
            dict(num=8, t=1795400000, kind="K", map=1448, x=1.5, y=-1, lv=999, tier=999),  # clamped
        ]
        for e in cases:
            with self.subTest(e=e):
                d, _ = self.roundtrip(e)
                self.assertIsNotNone(d)
                self.assertEqual(d.num, e["num"])
                self.assertEqual(d.t, e["t"])
                self.assertEqual(d.kind, e["kind"])
                self.assertEqual(d.map, e["map"])
        d, _ = self.roundtrip(cases[1])
        self.assertEqual((d.lv, d.streak, d.pvp, d.person), (-1, 2 ** 20, True, top))
        self.assertGreater(d.x, 0.999)
        d, _ = self.roundtrip(cases[2])
        self.assertEqual((d.lv, d.tier, d.feat, d.shared), (60, 255, "flawless", True))
        self.assertAlmostEqual(d.x, 0.5, places=3)
        d, _ = self.roundtrip(cases[3])
        self.assertEqual((d.lv, d.tier), (62, 255))
        self.assertGreater(d.x, 0.999)
        self.assertLess(d.y, 0.001)

    def test_numbers_out_of_range_are_an_error_not_a_wrong_value(self):
        for v in (-1, 2 ** 40):
            with self.subTest(v=v):
                self.assertFalse(self.w.eval(f"(pcall(ns.LogPack.U, {v}))"))
        self.assertEqual(self.w.eval("ns.LogPack.RU(ns.LogPack.U(2^40 - 1), 1)"), 2 ** 40 - 1)

    def test_a_cut_or_corrupted_message_is_refused_without_an_error(self):
        recs = pack_events(self.w, kills(self.w, 3, 1795400000), 1795400000)
        ppl = people(self.w, {1: ("Thrall", "SHAMAN")})
        bad = [recs[:-1], recs[:5], "!!" + recs, recs.replace(recs[3], '"'), recs + "Z"]
        for b in bad:
            with self.subTest(b=b):
                self.assertIsNone(self.w.eval(f"ns.LogPack.Split({lua_str(b)})"))
                r, why = file(self.w, "Bob Smith", "abc", 1795400000, b)
                self.assertIsNone(r)
                self.assertEqual(why, "corrupt")
        # a whole record whose body doesn't read as version 1 (cut after the header)
        short = self.w.eval("(function() local P = ns.LogPack local b = P.U(1) .. P.U(1) .. P.S(0) .. '0' return P.U(#b) .. b end)()")
        self.assertIsNotNone(self.w.eval(f"ns.LogPack.Split({lua_str(short)})"))
        self.assertEqual(file(self.w, "Bob Smith", "abc", 1795400000, recs + short), (None, "corrupt"))
        r, why = file(self.w, "Bob Smith", "abc", 1795400000, recs, ppl[:-1])
        self.assertEqual(why, "corrupt")
        self.assertEqual(status(self.w, "events"), 0)

    def test_random_bytes_never_raise(self):
        rnd = random.Random(7)
        alphabet = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_\"\\|\x00\xff "
        for _ in range(300):
            s = "".join(rnd.choice(alphabet) for _ in range(rnd.randrange(0, 40)))
            self.w.run(f"""local s = {lua_str(s)}
                local P = ns.LogPack
                P.Split(s) P.Unpack(s, 1) P.UnpackFold(s) P.SplitPeople(s) P.ReadPerson(s)
                ns.Log.UnpackHave(s)
                ns.Log.File({lua_str(CIRCLE)}, "Bob Smith", "abc", 1795400000, s, s, "Bob Smith")""")

    def test_an_unknown_version_is_kept_passed_on_unchanged_and_left_out(self):
        P = "ns.LogPack"
        # version 9: the shared header (num 1, dt 5), then fields this release can't read
        rec = self.w.eval(f"""(function() local P = {P}
            local body = P.U(9) .. P.U(1) .. P.S(5) .. "zzzz" .. P.Str("a future field")
            return P.U(#body) .. body end)()""")
        known = pack_events(self.w, [dict(num=2, t=1795400010, kind="K", map=1448, x=0.4, y=0.6)], 1795400000)
        n, _ = file(self.w, "Bob Smith", "abc", 1795400000, rec + known)
        self.assertEqual(n, 2)
        self.assertEqual(self.w.eval('ns.Log.Events("bobsmith@abc", 1795400000, 1, 1)'), rec)
        self.assertIn("bobsmith=1/0/0", tally(self.w))  # the known one only
        self.assertEqual(self.w.eval("ns.Log.Tally().first"), 1795400010)  # nor does the unknown one date the log
        # and it survives a save and a reload, byte for byte
        path, _, _ = save_global(self.w, "unknown")
        w2 = boot(saved_global=path, now=self.w.H.now + 60)
        self.assertEqual(w2.eval('ns.Log.Events("bobsmith@abc", 1795400000, 1, 1)'), rec)

    def test_a_fold_packs_and_reads_back_identically(self):
        f = self.w.eval("""(function()
            local P = ns.LogPack
            local ev = {}
            for i = 1, 70 do ev[i] = { num = i, session = 5, t = 1795400000 + i * 3600, kind = i % 7 == 0 and "D" or "K",
                person = i, map = 1440 + i % 3, shared = i % 5 == 0 or nil, streak = i % 4 } end
            local f = P.FoldEvents(ev, function(n) return { name = "Foe" .. (n % 60), class = "MAGE", guild = "G" .. (n % 3) } end)
            local s = P.PackFold(f)
            return s == P.PackFold(P.UnpackFold(s)) and #f.foes == 50 and f.fdistinct > 0 and f.frest >= f.fdistinct and s
        end)()""")
        self.assertTrue(f)
        self.assertIsNone(self.w.eval(f"ns.LogPack.UnpackFold({lua_str(f[:-2])})"))


class Identity(unittest.TestCase):
    def test_a_crash_after_live_sends_gives_a_new_session_and_no_collision(self):
        before, _, _ = save_global(boot(), "pre")  # saved data as it was at the last logout
        w1 = boot(saved_global=before)
        mint(w1, n=3)
        name, inst, s1, num = w1.eval("{ ns.Log.Me() }").values()
        self.assertEqual(num, 3)
        sent = w1.eval(f'ns.Log.Events({lua_str("tester@" + inst)}, {s1}, 1, 3)')
        # crash: nothing saved. The next login starts from the same files.
        w2 = boot(saved_global=before, now=w1.H.now + 30)
        name2, inst2, s2, num2 = w2.eval("{ ns.Log.Me() }").values()
        self.assertEqual(inst2, inst)
        self.assertNotEqual(s2, s1)
        mint(w2, n=3, victim="Garrosh")
        # a guildmate sends the lost session back: all three rejoin, none dropped
        n, _ = file(w2, "Tester", inst, s1, sent)
        self.assertEqual(n, 3)
        self.assertEqual(status(w2, "events"), 6)
        self.assertEqual(w2.eval("WarpathDB.kills"), 0)  # your own totals aren't touched by it

    def test_a_restored_backup_never_reuses_a_session(self):
        w = boot()
        backup, _, _ = save_global(w, "backup")
        w1 = boot(saved_global=backup, now=w.H.now + 100)
        mint(w1, n=2)
        _, inst, s1, _ = w1.eval("{ ns.Log.Me() }").values()
        later, _, _ = save_global(w1, "later")
        w2 = boot(saved_global=later, now=w1.H.now + 100)
        mint(w2, n=1)
        sent = w2.eval(f'ns.Log.Events("tester@{inst}", {w2.eval("({ns.Log.Me()})[3]")}, 1, 9)')
        # restore the backup taken before both
        w3 = boot(saved_global=backup, now=w2.H.now + 100)
        _, _, s3, _ = w3.eval("{ ns.Log.Me() }").values()
        self.assertNotIn(s3, (s1, w2.eval("({ns.Log.Me()})[3]")))
        mint(w3, n=1, victim="Vol'jin")
        n, _ = file(w3, "Tester", inst, w2.eval("({ns.Log.Me()})[3]"), sent)
        self.assertEqual(n, 1)

    def test_a_clock_gone_back_doesnt_reuse_a_session(self):
        w1 = boot()
        mint(w1, n=1)
        s1 = w1.eval("({ns.Log.Me()})[3]")
        path, _, _ = save_global(w1, "clock")
        w2 = boot(saved_global=path, now=w1.H.now - 3600)  # the PC's clock an hour behind
        mint(w2, n=1)
        self.assertGreater(w2.eval("({ns.Log.Me()})[3]"), s1)

    def test_the_install_id_is_kept_account_wide(self):
        w1 = boot()
        inst = w1.eval("WarpathGlobal.log.install")
        self.assertEqual(len(inst), 8)
        path, _, _ = save_global(w1, "inst")
        w2 = boot(name="Ann Lee", saved_global=path, now=w1.H.now + 10)
        self.assertEqual(w2.eval("WarpathGlobal.log.install"), inst)


class NoDoubleCounts(unittest.TestCase):
    def setUp(self):
        self.w = boot()

    def test_the_same_event_live_from_its_maker_and_from_a_relayer_counts_once(self):
        recs = pack_events(self.w, kills(self.w, 2, 1795400000), 1795400000)
        self.assertEqual(file(self.w, "Bob Smith", "abc", 1795400000, recs, sender="Bob Smith")[0], 2)
        self.assertEqual(file(self.w, "Bob Smith", "abc", 1795400000, recs, sender="Ann Lee")[0], 0)
        self.assertEqual(file(self.w, "Bob Smith", "abc", 1795400000, recs[:len(recs) // 2], sender="Cid Roe")[0], 0)
        self.assertIn("bobsmith=2/0/0", tally(self.w))
        self.assertEqual(self.w.eval("ns.Log.stats.dup"), 3)

    def test_a_kill_three_guildmates_share_counts_once_in_guild_totals(self):
        t = 1795400000
        for who, sh in (("Bob Smith", False), ("Ann Lee", True), ("Cid Roe", True)):
            recs = pack_events(self.w, kills(self.w, 1, t, shared=sh), t)
            file(self.w, who, "x" + who[:3], t, recs)
        tl = tally(self.w)
        for row in ("bobsmith=1/0/0", "annlee=1/0/1", "cidroe=1/0/1"):
            self.assertIn(row, tl)
        self.assertTrue(tl.endswith("lands 1/0"), tl)
        g = self.w.eval("(function() local g = ns.Ledger.Stats(ns.db, ns.gdb).guild local k = 0 for _, l in pairs(g.lands) do k = k + l.kills end return k end)()")
        self.assertEqual(g, 1)

    def test_a_fold_plus_the_events_it_covers_counts_once(self):
        t = 1795400000 - 40 * DAY
        recs = pack_events(self.w, kills(self.w, 5, t), t)
        file(self.w, "Bob Smith", "abc", t, recs)
        self.assertEqual(self.w.eval("ns.Log.FoldBefore()"), 0)  # open: it may still grow
        close(self.w, "bobsmith@abc", t, 5)
        self.assertEqual(self.w.eval("ns.Log.FoldBefore()"), 5)
        self.assertIn("bobsmith=5/0/0", tally(self.w))
        self.assertEqual(file(self.w, "Bob Smith", "abc", t, recs)[0], 0)  # arriving again: held in the fold
        self.assertIn("bobsmith=5/0/0", tally(self.w))

    def test_a_guildmate_with_a_log_has_their_old_pins_left_out(self):
        # three pins from Bob (an older version, as they reached you) and one from Ann
        self.w.run("""local z = ns.ZoneData(1448) z.gmarks = z.gmarks or {}
            for i = 1, 3 do z.gmarks[#z.gmarks + 1] = { kind = "K", x = 0.4, y = 0.4, t = time() - i, from = "Bob Smith", full = "Bob Smith" } end
            z.gmarks[#z.gmarks + 1] = { kind = "D", x = 0.4, y = 0.4, t = time(), from = "Ann Lee", full = "Ann Lee" }""")
        rows = lambda: self.w.eval("""(function() local out = {}
            for _, e in ipairs(ns.Ledger.Stats(ns.db, ns.gdb).guild.mates) do
                out[#out + 1] = e.name .. "=" .. e.kills .. "/" .. e.deaths .. (e.pins and "p" or "") .. (e.me and "*" or "") end
            table.sort(out) return table.concat(out, " ") end)()""")
        self.assertEqual(rows(), "Ann Lee=0/1p Bob Smith=3/0p Tester=0/0*")
        # Bob updates: his seed carries the same three kills
        t = self.w.H.now - 10
        file(self.w, "Bob Smith", "seed", 1, pack_events(self.w, kills(self.w, 3, t - 1, step=0), 1))
        self.assertEqual(rows(), "Ann Lee=0/1p Bob Smith=3/0 Tester=0/0*")


class Folding(unittest.TestCase):
    EVENTS = None

    def holder(self, tz_hours, now):
        w = boot(now=now)
        if tz_hours:
            # a PC in another timezone: every local-time call shifts
            w.run(f"""local real = date
                date = function(fmt, t) if type(fmt) == "string" and fmt:sub(1, 1) == "!" then return real(fmt, t) end
                    return real("!" .. (fmt or "%c"), (t or time()) + {tz_hours * 3600}) end""")
        t0 = 1795400000 - 45 * DAY
        rnd = random.Random(3)
        for who in ("Bob Smith", "Ann Lee"):
            for s in range(4):
                session = t0 + s * DAY + rnd.randrange(3600)
                ev = [dict(num=i + 1, t=session + i * 1800, kind="D" if i % 6 == 5 else "K", map=1440 + i % 3,
                           x=0.3, y=0.3, person=1 + i % 30, streak=i % 4, **({"shared": "true"} if i % 9 == 0 else {}))
                      for i in range(40)]
                ppl = people(w, {n: (f"Foe{n}", "MAGE") for n in range(1, 31)})
                file(w, who, "i" + who[:2], session, pack_events(w, ev, session), ppl)
                close(w, who.replace(" ", "").lower() + "@i" + who[:2], session, 40)
        return w

    def folds(self, w):
        return w.eval("""(function() local out = {}
            for _, o in ipairs(ns.Log.Mem().origins) do out[#out + 1] = o.key .. "=" .. tostring(o.foldRaw) end
            table.sort(out) return table.concat(out, "\\n") end)()""")

    def test_two_holders_in_different_timezones_fold_identically(self):
        a = self.holder(0, 1795400000)
        b = self.holder(-8, 1795400000 + 3 * 3600)
        cutoff = (1795400000 // DAY - 30) * DAY
        self.assertEqual(a.eval(f"ns.Log.FoldBefore({cutoff})"), 320)
        self.assertEqual(b.eval(f"ns.Log.FoldBefore({cutoff})"), 320)
        self.assertEqual(self.folds(a), self.folds(b))
        self.assertEqual(a.eval("ns.Log.Fingerprint()"), b.eval("ns.Log.Fingerprint()"))

    def test_folding_on_different_days_gives_the_same_totals(self):
        a = self.holder(0, 1795400000)
        b = self.holder(0, 1795400000)
        fp = a.eval("ns.Log.Fingerprint()")
        a.eval(f"ns.Log.FoldBefore({1795400000 - 43 * DAY})")  # some sessions one day,
        a.eval(f"ns.Log.FoldBefore({1795400000 - 30 * DAY})")  # the rest the next
        b.eval(f"ns.Log.FoldBefore({1795400000 - 30 * DAY})")
        self.assertEqual(tally(a), tally(b))
        self.assertEqual(self.folds(a), self.folds(b))  # under 50 foes each, so the cut is exact
        self.assertEqual(a.eval("ns.Log.Fingerprint()"), fp)  # folding never changes it

    def test_a_hole_or_an_unknown_version_stops_the_fold(self):
        w = boot()
        t = 1795400000 - 40 * DAY
        recs = pack_events(w, [dict(num=1, t=t, kind="K", map=1448, x=0.1, y=0.1),
                                dict(num=3, t=t + 9, kind="K", map=1448, x=0.1, y=0.1)], t)
        file(w, "Bob Smith", "abc", t, recs)
        later = pack_events(w, kills(w, 2, t + DAY), t + DAY)
        file(w, "Bob Smith", "abc", t + DAY, later)
        close(w, "bobsmith@abc", t, 3)
        close(w, "bobsmith@abc", t + DAY, 2)
        self.assertEqual(w.eval("ns.Log.FoldBefore()"), 0)  # session one has a hole: nothing after it folds
        self.assertEqual(status(w, "holes"), 1)


class Time(unittest.TestCase):
    def test_an_event_dated_ahead_is_refused(self):
        w = boot()
        now = w.H.now
        recs = pack_events(w, [dict(num=1, t=now + 660, kind="K", map=1448, x=0.1, y=0.1),
                               dict(num=2, t=now + 540, kind="K", map=1448, x=0.1, y=0.1)], now)
        self.assertEqual(file(w, "Bob Smith", "abc", now, recs)[0], 1)
        self.assertEqual(w.eval("ns.Log.stats.ahead"), 1)

    def test_event_times_are_server_time(self):
        w = boot()
        w.run("GetServerTime = function() return time() + 5000 end")
        mint(w, n=1)
        t = w.eval("(function() local o = ns.Log.Mem().byKey['tester@' .. WarpathGlobal.log.install] "
                   "for s, ts in pairs(o.times) do return ts[1] end end)()")
        self.assertEqual(t, w.H.now + 5000)


class Circles(unittest.TestCase):
    def test_two_guilds_on_one_account_never_meet(self):
        a = boot(name="Tester", guild="Test Guild")
        mint(a, n=2)
        file(a, "Bob Smith", "abc", a.H.now, pack_events(a, kills(a, 1, a.H.now - 100), a.H.now))
        path, _, _ = save_global(a, "two")
        b = boot(name="Derelect", guild="Other Guild", roster=["Derelect", "Zed"], saved_global=path, now=a.H.now + 60)
        self.assertEqual(b.eval("ns.Log.Circle()"), "guild:Horde:Other Guild")
        mint(b, n=1)
        have = b.eval("ns.Log.PackHave(ns.Log.Have())")
        self.assertNotIn("Bob", have)
        self.assertNotIn("Tester", have)
        self.assertEqual(b.eval('ns.Log.Events("bobsmith@abc", %d, 1, 9)' % a.H.now), None)
        self.assertNotIn("bobsmith", tally(b))
        self.assertNotIn("tester", tally(b))
        r, why = file(b, "Bob Smith", "abc", a.H.now, pack_events(b, kills(b, 1, a.H.now), a.H.now), circle=CIRCLE)
        self.assertEqual(why, "circle")
        # and the first guild's log is still there for the first character
        path2, _, _ = save_global(b, "two-b")
        a2 = boot(saved_global=path2, now=b.H.now + 60)
        self.assertIn("bobsmith=1/0/0", tally(a2))
        self.assertNotIn("derelect", tally(a2))

    def test_a_late_guild_files_nothing_early(self):
        w = boot(roster=[])  # in a guild, roster not loaded yet
        self.assertIsNone(w.eval("ns.Log.Circle()"))
        mint(w, n=1)
        self.assertIsNone(w.eval("next(WarpathGlobal.log.circles)"))
        w.run(roster_lua(ROSTER))
        w.fire("GUILD_ROSTER_UPDATE")
        self.assertEqual(w.eval("ns.Log.Circle()"), CIRCLE)
        self.assertEqual(w.eval("({ns.Log.Me()})[4]"), 1)  # filed now, numbered 1
        self.assertIn("tester=1/0/0", tally(w))

    def test_no_guild_files_nothing_in_a_guild_circle(self):
        # 3.8.7: only in your own circle (Allies tests), never a guild's
        w = boot(guild=None, roster=[], settle=20)
        self.assertTrue(w.eval("ns.Log.Status().decided"))
        mint(w, n=2)
        self.assertIsNone(w.eval("ns.Log.Circle()"))
        w.fire("PLAYER_LOGOUT")
        self.assertEqual(w.eval("(function() local o = {} for id in pairs(WarpathGlobal.log.circles) do o[#o + 1] = id end return table.concat(o, ',') end)()"),
                         "allies:Horde")

    def test_leaving_hides_and_rejoining_picks_it_up(self):
        w = boot()
        file(w, "Bob Smith", "abc", w.H.now, pack_events(w, kills(w, 2, w.H.now - 100), w.H.now))
        w.H.player.guild = None
        w.advance(8)
        self.assertIsNone(w.eval("ns.Log.Circle()"))
        self.assertIsNone(tally(w))
        w.H.player.guild = "Test Guild"
        w.advance(3)
        self.assertIn("bobsmith=2/0/0", tally(w))

    def test_a_moment_without_a_guild_hides_nothing(self):
        w = boot()
        w.H.player.guild = None
        w.advance(2.1)  # one check says "no guild"
        self.assertEqual(w.eval("ns.Log.Circle()"), CIRCLE)
        w.H.player.guild = "Test Guild"
        w.advance(10)
        self.assertEqual(w.eval("ns.Log.Circle()"), CIRCLE)

    def renamed(self, roster):
        a = boot(guild="Old Name")
        old = "guild:Horde:Old Name"
        file(a, "Bob Smith", "abc", a.H.now, pack_events(a, kills(a, 2, a.H.now - 100), a.H.now), circle=old)
        file(a, "Ann Lee", "def", a.H.now, pack_events(a, kills(a, 1, a.H.now - 100), a.H.now), circle=old)
        self.assertIn("bobsmith=2/0/0", tally(a))
        path, _, _ = save_global(a, "rename")
        return boot(guild="New Name", roster=roster, saved_global=path, now=a.H.now + 600)

    def test_a_renamed_guild_keeps_its_log(self):
        b = self.renamed(["Tester", "Bob Smith"])  # Tester, Bob of Tester/Bob/Ann: 2 of 3
        self.assertEqual(b.eval("ns.Log.Circle()"), "guild:Horde:New Name")
        self.assertIn("bobsmith=2/0/0", tally(b))
        self.assertIn("annlee=1/0/0", tally(b))

    def test_a_different_guild_doesnt_take_the_old_log(self):
        b = self.renamed(["Tester", "Zed", "Yan", "Xi"])  # Tester only: 1 of 3
        self.assertNotIn("bobsmith", tally(b))


class Limits(unittest.TestCase):
    def test_the_daily_cap(self):
        w = boot()
        t = (w.H.now // DAY) * DAY - DAY  # yesterday, from midnight
        recs = pack_events(w, kills(w, 501, t, step=60), t)
        self.assertEqual(file(w, "Bob Smith", "abc", t, recs)[0], 500)
        self.assertEqual(w.eval("ns.Log.stats.capped"), 1)
        nxt = pack_events(w, kills(w, 3, t + DAY + 10, num0=502), t)
        self.assertEqual(file(w, "Bob Smith", "abc", t, nxt)[0], 3)  # the next day is fine

    def test_a_relay_for_a_stranger_is_refused(self):
        w = boot()
        recs = pack_events(w, kills(w, 1, w.H.now - 5), w.H.now)
        self.assertEqual(file(w, "Mallory", "evil", w.H.now, recs, sender="Bob Smith"), (None, "stranger"))
        # a guildmate who has since left, already in the log, is fine
        self.assertEqual(file(w, "Ann Lee", "a", w.H.now, recs)[0], 1)
        w.run(roster_lua(["Tester", "Bob Smith"]))
        more = pack_events(w, kills(w, 1, w.H.now - 5, num0=2), w.H.now)
        self.assertEqual(file(w, "Ann Lee", "a", w.H.now, more, sender="Bob Smith")[0], 1)

    def test_sharing_off_mints_and_files_nothing(self):
        w = boot()
        w.run("ns.cfg.share = false")
        mint(w, n=2)
        self.assertEqual(file(w, "Bob Smith", "abc", w.H.now, pack_events(w, kills(w, 1, w.H.now), w.H.now)), (None, "off"))
        # sharing with allies is on by default and still numbers them; with both off nothing is
        number = "({ns.Log.Me()})[4]"
        used = w.eval(number)
        w.run("ns.cfg.allyShare = false")
        mint(w, n=2)
        self.assertEqual(w.eval(number), used, "a number was used up")
        w.run("ns.cfg.share = true")
        self.assertNotIn("tester=", tally(w))

    def test_nothing_is_minted_inside_an_instance(self):
        w = boot()
        w.run("ns.S.inInstance = true")
        mint(w, n=1)
        self.assertEqual(w.eval("({ns.Log.Me()})[4]"), 0)


class Forgetting(unittest.TestCase):
    def test_forget_hides_stops_relaying_and_undo_brings_it_back(self):
        w = boot()
        t = w.H.now
        recs = pack_events(w, kills(w, 2, t - 100), t)
        file(w, "Bob Smith", "abc", t, recs)
        fp = w.eval("ns.Log.Fingerprint()")
        self.assertEqual(w.eval('ns.Log.Forget("Bob Smith")'), 1)
        self.assertNotIn("bobsmith", tally(w))
        self.assertNotIn("bobsmith@abc", w.eval("ns.Log.PackHave(ns.Log.Have())").lower().replace(" ", ""))
        self.assertIsNone(w.eval(f'ns.Log.Events("bobsmith@abc", {t}, 1, 9)'))
        self.assertEqual(file(w, "Bob Smith", "abc", t, pack_events(w, kills(w, 1, t - 5, num0=3), t)), (None, "forgotten"))
        self.assertNotEqual(w.eval("ns.Log.Fingerprint()"), fp)
        # hidden, not deleted: it's still saved
        path, _, _ = save_global(w, "forget")
        w2 = boot(saved_global=path, now=t + 60)
        self.assertNotIn("bobsmith", tally(w2))
        w2.eval('ns.Log.Forget("Bob Smith", true)')
        self.assertIn("bobsmith=2/0/0", tally(w2))
        self.assertEqual(w2.eval("ns.Log.Fingerprint()"), fp)


class Exchange(unittest.TestCase):
    """The pieces the exchange will use, between two clients by hand."""

    def test_have_missing_events_fill_every_hole(self):
        a, b = boot(), boot(name="Ann Lee")
        t = a.H.now
        for s, n in ((t - 2 * DAY, 30), (t - DAY, 10)):
            ev = kills(a, n, s + 5, person=1)
            file(a, "Bob Smith", "abc", s, pack_events(a, ev, s), people(a, {1: ("Thrall", "SHAMAN")}))
        # b holds part of the first session, with a hole
        s0 = t - 2 * DAY
        part = pack_events(b, [e for e in kills(b, 30, s0 + 5) if e["num"] not in range(10, 20)], s0)
        file(b, "Bob Smith", "abc", s0, part)
        self.assertNotEqual(a.eval("ns.Log.Fingerprint()"), b.eval("ns.Log.Fingerprint()"))
        their = b.eval("ns.Log.PackHave(ns.Log.Have())")
        give = a.eval(f"""(function() local give = ns.Log.Missing(ns.Log.UnpackHave({lua_str(their)}))
            local out = {{}} for _, g in ipairs(give) do out[#out + 1] = {{ g.n, g.id, g.session, g.from, g.to }} end return out end)()""")
        rows = [tuple(give[i].values()) for i in range(1, len(give) + 1)]
        self.assertEqual([(r[2], r[3], r[4]) for r in rows], [(t - DAY, 1, 10), (s0, 10, 19)])  # newest first
        for n, inst, s, lo, hi in rows:
            recs, ppl = a.eval(f'{{ ns.Log.Events("bobsmith@abc", {s}, {lo}, {hi}) }}').values()
            file(b, n, inst, s, recs, ppl, sender="Tester")
        self.assertEqual(a.eval("ns.Log.Fingerprint()"), b.eval("ns.Log.Fingerprint()"))
        self.assertEqual(b.eval("ns.Log.Status().holes"), 0)
        want = b.eval(f"""(function() local _, want = ns.Log.Missing(ns.Log.UnpackHave({lua_str(a.eval("ns.Log.PackHave(ns.Log.Have())"))}))
            return #want end)()""")
        self.assertEqual(want, 0)

    def test_equal_holdings_match_whatever_each_folded(self):
        a, b = boot(), boot(name="Ann Lee")
        s = a.H.now - 40 * DAY
        for w in (a, b):
            file(w, "Bob Smith", "abc", s, pack_events(w, kills(w, 5, s + 5), s))
            close(w, "bobsmith@abc", s, 5)
        a.eval("ns.Log.FoldBefore()")
        self.assertEqual(a.eval("ns.Log.Fingerprint()"), b.eval("ns.Log.Fingerprint()"))
        give, want = b.eval(f"""(function() local g, w = ns.Log.Missing(ns.Log.UnpackHave({lua_str(a.eval("ns.Log.PackHave(ns.Log.Have())"))}))
            return {{ #g, #w }} end)()""").values()
        self.assertEqual(give, 0)  # a holds them folded: nothing to send
        self.assertEqual(want, 1)  # b sees a's fold is ahead (a fold to fetch, phase 2)


class Recording(unittest.TestCase):
    """Record.lua's own kill and death paths mint events."""

    def own_kill(self, w, victim="Thrall"):
        w.run(f"""ns.Foes.Pick = function() return {lua_str(victim + '-Realm')}, {lua_str(victim)}, "SHAMAN", "target" end""")
        w.H.combat = True
        w.fire("PLAYER_REGEN_DISABLED")
        w.H.hk = (w.H.hk or 0) + 1
        w.fire("PLAYER_PVP_KILLS_CHANGED")
        w.advance(1)
        w.H.combat = False
        w.fire("PLAYER_REGEN_ENABLED")
        w.advance(3)

    def last_event(self, w):
        return w.eval("""(function() local o = ns.Log.Mem().byKey['tester@' .. WarpathGlobal.log.install]
            for s, recs in pairs(o.sess) do local e = ns.LogPack.Unpack(recs[#recs], s)
                local p = ns.LogPack.ReadPerson(ns.Log.Mem().people[o.pmap[e.person]])
                return { kind = e.kind, shared = e.shared or false, who = p.name, class = p.class, n = #recs } end end)()""")

    def test_an_own_kill_is_minted(self):
        w = boot()
        self.own_kill(w)
        e = self.last_event(w)
        self.assertEqual((e.kind, e.shared, e.who, e["class"]), ("K", False, "Thrall-Realm", "SHAMAN"))

    def test_a_kill_a_guildmate_reported_first_is_marked_shared(self):
        w = boot()
        mx, my = w.eval("(select(2, ns.PlayerPos()))"), w.eval("(select(3, ns.PlayerPos()))")
        msg = f"1|K|1448|{mx:.2f}|{my:.2f}|" + "|".join(["", "1", "1", "", "", "", "", "", "Thrall"])
        w.run(f"ns.OnComm('WARPATH', {lua_str(msg)}, 'GUILD', 'Bob Smith')")
        self.own_kill(w)
        self.assertTrue(self.last_event(w).shared)

    def test_a_pvp_death_is_minted(self):
        w = boot()
        w.run("""ns.Foes.last = { full = "Thrall-Realm", short = "Thrall", class = "SHAMAN", at = GetTime() }""")
        w.fire("PLAYER_DEAD")
        e = self.last_event(w)
        self.assertEqual((e.kind, e.who), ("D", "Thrall-Realm"))


SEED_DB = """
WarpathDB = { v = 10, share = true, kills = 40, deaths = 9, bestStreak = 6, victims = { ["Thrall-Realm"] = 25, ["Garrosh"] = 12, ["Old One"] = 3 },
  maps = {
    [1448] = { kills = 30, pdeaths = 6, marks = {
      { 0.1, 0.1, 1795400000 - 100 * 86400, "kill", f = "Old One", n = "Old One", c = "MAGE" },
      { 0.2, 0.2, 1795400000 - 3 * 86400, "kill", f = "Thrall-Realm", n = "Thrall", c = "SHAMAN", lv = 60, with = { "Ann Lee" } },
      { 0.3, 0.3, 1795400000 - 3 * 86400, "kill", f = "Thrall-Realm", n = "Thrall", c = "SHAMAN", mk = 2 },
      { 0.3, 0.3, 1795400000 - 2 * 86400, "death", pvp = true, kf = "Garrosh", kn = "Garrosh", kc = "WARRIOR" },
      { 0.4, 0.4, 1795400000 - 2 * 86400, "death" },
    } },
    [1440] = { kills = 10, pdeaths = 3, marks = {
      { 0.5, 0.5, 1795400000 - 1 * 86400, "kill", n = "Garrosh", f = "Garrosh", c = "WARRIOR", with = { "Zed" } },
    } },
  } }
"""


class ForeverNames(unittest.TestCase):
    """On WoW Forever UnitName is "Zed" while guildmates, senders and the
    roster know "Zed Stone" (3.8.6-test1 filed you under the first name)."""
    ROSTER = ["Zed Stone", "Bob Smith", "Ann Lee"]

    def zed(self, **kw):
        return boot(name="Zed", last="Stone", roster=self.ROSTER, db=SEED_DB, **kw)

    def test_the_log_names_you_as_the_guild_does(self):
        w = self.zed()
        self.assertEqual(w.eval("ns.myName"), "Zed")  # the client's shape
        self.assertEqual(w.eval("ns.Log.Me()"), "Zed Stone")
        self.assertIsNotNone(w.eval("ns.Log.Mem().byKey['zedstone@seed']"))
        self.assertIsNone(w.eval("ns.Log.Mem().byKey['zed@seed']"))
        mint(w)
        self.assertIsNotNone(w.eval(f"ns.Log.Mem().byKey['zedstone@{w.eval('select(2, ns.Log.Me())')}']"))
        self.assertEqual(w.eval("WarpathGlobal.log.chars.zedstone.seed"), 1)
        self.assertIsNone(w.eval("WarpathGlobal.log.chars.zed"))

    def test_the_seed_row_matches_the_roster_row(self):
        w = self.zed()
        w.run('__H.roster[1][2] = "Officer" __H.roster[1][4] = "WARRIOR"')
        rows = w.eval("""(function() local g = ns.Ledger.Stats(ns.db, ns.gdb).guild local out = {}
            for _, e in ipairs(g.mates) do out[#out + 1] = e.name .. "/" .. tostring(e.me) .. "/" .. tostring(e.rank)
                .. "/" .. tostring(e.class) .. "/" .. e.kills end
            return table.concat(out, " ") end)()""")
        self.assertEqual(rows, "Zed Stone/true/Officer/WARRIOR/40")

    def test_a_first_name_forgets_the_one_guildmate(self):
        w = self.zed()
        s = 1795400000 - DAY
        file(w, "Ann Lee", "ann1", s, pack_events(w, [dict(num=1, t=s + 60, kind="K")], s))
        self.assertEqual(w.eval('ns.Log.Forget("ann")'), 1)
        self.assertEqual(file(w, "Ann Lee", "ann1", s, pack_events(w, [dict(num=2, t=s + 90, kind="K")], s))[1],
                         "forgotten")
        self.assertEqual(w.eval('ns.Log.Forget("Ann", true)'), 1)

    def short_names(self, path):
        """test1's shape: the log's own entries under the first name only."""
        text = path.read_text(encoding="utf-8")
        self.assertIn('"Zed Stone"', text)
        out = path.with_name(path.stem + "-test1.lua")
        out.write_text(text.replace('"Zed Stone"', '"Zed"').replace('["zedstone"]', '["zed"]'), encoding="utf-8")
        return out

    def test_test1s_short_name_entries_carry_over_once(self):
        w = self.zed()
        before = w.eval("ns.Log.Fingerprint()")
        path, _, _ = save_global(w, "forever")
        db = save_char(w, "forever")
        old = self.short_names(path)
        w2 = boot(name="Zed", last="Stone", roster=self.ROSTER, saved=db, saved_global=old, now=w.H.now + 60)
        self.assertEqual(w2.eval("WarpathGlobal.log.chars.zedstone.seed"), 1)
        self.assertIsNone(w2.eval("WarpathGlobal.log.chars.zed"))
        self.assertIsNone(w2.eval("ns.Log.Mem().byKey['zed@seed']"))
        self.assertEqual(tally(w2), tally(w))  # counted once, under the full name
        self.assertIn("zedstone=40/9/", tally(w2))
        self.assertEqual(w2.eval("ns.Log.Fingerprint()"), before)

    def test_an_alts_short_entries_carry_over_from_any_character(self):
        w = self.zed()
        path, _, _ = save_global(w, "forever-alt")
        old = self.short_names(path)
        yan = boot(name="Yan", last="Moss", roster=self.ROSTER + ["Yan Moss"], saved_global=old, now=w.H.now + 60)
        self.assertEqual(yan.eval("WarpathGlobal.log.chars.zedstone.seed"), 1)
        self.assertIsNone(yan.eval("ns.Log.Mem().byKey['zed@seed']"))
        self.assertIsNotNone(yan.eval("ns.Log.Mem().byKey['zedstone@seed']"))


class Seeding(unittest.TestCase):
    def seeded(self, **kw):
        return boot(db=SEED_DB, **kw)

    def test_the_seed_matches_kills_and_deaths(self):
        w = self.seeded()
        self.assertIn("tester=40/9/", tally(w))
        f = w.eval("ns.Log.Mem().byKey['tester@seed'].fold")
        self.assertEqual((f.kills, f.deaths, f.best, f.seed), (37, 8, 6, 1))  # 3 kills and one PvP death as events
        self.assertEqual(w.eval("ns.Log.Mem().byKey['tester@seed'].sess[1] and #ns.Log.Mem().byKey['tester@seed'].sess[1]"), 4)
        self.assertEqual(w.eval("ns.Log.Mem().byKey['tester@seed'].fold.maps[1448][1]"), 28)
        foes = {w.eval(f"ns.Log.Mem().byKey['tester@seed'].fold.foes[{i}][1]"): w.eval(f"ns.Log.Mem().byKey['tester@seed'].fold.foes[{i}][2]") for i in (1, 2, 3)}
        self.assertEqual(foes, {"Thrall-Realm": 23, "Garrosh": 11, "Old One": 3})  # Old One's pin is outside the window
        # the pin Ann shared, Ann sorting first: marked shared; Zed's: not
        self.assertEqual(w.eval("ns.Log.Tally().names.tester.ks"), 1)

    def test_the_seed_run_twice_is_identical(self):
        a = self.seeded()
        b = self.seeded(now=1795400000 + 28 * DAY)  # after a crash, weeks later: the window is the pins', not now's
        dump = """(function() local o = ns.Log.Mem().byKey['tester@seed']
            local out = { o.foldRaw } for n = 1, #o.sess[1] do out[#out + 1] = o.sess[1][n] end
            for n = 1, o.maxPerson do out[#out + 1] = ns.Log.Mem().people[o.pmap[n]] end
            return table.concat(out, "/") end)()"""
        self.assertEqual(a.eval(dump), b.eval(dump))
        # a guildmate who has the first copy files nothing new from the second
        recs = b.eval("ns.Log.Events('tester@seed', 1, 1, 99)")
        c = boot(name="Ann Lee")
        self.assertEqual(file(c, "Tester", "seed", 1, a.eval("ns.Log.Events('tester@seed', 1, 1, 99)"))[0], 4)
        self.assertEqual(file(c, "Tester", "seed", 1, recs)[0], 0)

    def test_the_seed_runs_once_per_character(self):
        w = self.seeded()
        path, _, _ = save_global(w, "seed-once")
        db = save_char(w, "seed-once")
        w2 = boot(saved=db, saved_global=path, now=w.H.now + 60)
        self.assertEqual(w2.eval("WarpathGlobal.log.chars.tester.seed"), 1)
        self.assertIn("tester=40/9/", tally(w2))
        # play on: a kill is pinned, counted and minted live. The next login
        # must not seed it a second time.
        Recording.own_kill(None, w2)
        self.assertEqual(w2.eval("WarpathDB.kills"), 41)
        self.assertIn("tester=41/9/", tally(w2))
        path2, _, _ = save_global(w2, "seed-once-2")
        db2 = save_char(w2, "seed-once-2")
        w3 = boot(saved=db2, saved_global=path2, now=w2.H.now + 60)
        self.assertIn("tester=41/9/", tally(w3))

    def test_the_seed_leaves_character_data_unchanged(self):
        w = Wow(player={"name": "Tester", "guild": "Test Guild"}, **({"addon_dir": ADDON_DIR} if ADDON_DIR else {}))
        w.run(roster_lua(ROSTER))
        w.run(SEED_DB)
        watch_seed(w)
        w.login()
        self.assertTrue(w.eval("ns.Log.Mem().byKey['tester@seed'] ~= nil"))
        self.assertTrue(w.eval("__seedBefore ~= nil"))
        self.assertEqual(w.eval("__seedBefore"), w.eval("__seedAfter"))

    def test_a_seed_error_is_one_line_and_the_log_goes_on(self):
        w = Wow(player={"name": "Tester", "guild": "Test Guild"}, **({"addon_dir": ADDON_DIR} if ADDON_DIR else {}))
        w.run(roster_lua(ROSTER))
        w.run("WarpathDB = { share = true, maps = { [1448] = { marks = { { 0.1, 0.1, 5, 'kill' } } } }, victims = 'broken' }")
        w.login()
        lines = [l for l in w.chat if "past kills" in l]
        self.assertEqual(len(lines), 1, w.chat)
        mint(w, n=1)
        self.assertIn("tester=1/0/0", tally(w))


class Loading(unittest.TestCase):
    def test_a_day_this_release_cant_read_is_kept_as_it_was(self):
        w = boot()
        file(w, "Bob Smith", "abc", w.H.now, pack_events(w, kills(w, 2, w.H.now - 100), w.H.now))
        w.fire("PLAYER_LOGOUT")
        day = w.eval("next(WarpathGlobal.log.circles[%s].days)" % lua_str(CIRCLE))
        w.run("WarpathGlobal.log.circles[%s].days[%d] = '9zzzz'" % (lua_str(CIRCLE), day))
        path, _, _ = save_global(w, "bad")
        w2 = boot(saved_global=path, now=w.H.now + 60)
        self.assertEqual(len([l for l in w2.chat if "couldn't read one day" in l]), 1)
        mint(w2, n=1)
        w2.fire("PLAYER_LOGOUT")
        self.assertEqual(w2.eval("WarpathGlobal.log.circles[%s].bad[%d]" % (lua_str(CIRCLE), day)), "9zzzz")

    def test_a_log_from_a_newer_release_is_left_alone(self):
        w = Wow(player={"name": "Tester", "guild": "Test Guild"}, **({"addon_dir": ADDON_DIR} if ADDON_DIR else {}))
        w.run(roster_lua(ROSTER))
        w.run("WarpathGlobal = { log = { v = 99, install = 'x', future = 'kept' } }")
        w.login()
        mint(w, n=1)
        w.fire("PLAYER_LOGOUT")
        self.assertEqual(w.eval("WarpathGlobal.log.future"), "kept")
        self.assertIsNone(w.eval("WarpathGlobal.log.circles"))


class LargeGuild(unittest.TestCase):
    """100 originators, 30 days, 30 events a day each (90,000 events)."""

    ORIGINS, DAYS, PER_DAY = 100, 30, 30

    def test_a_large_guild_saves_reloads_and_stays_small(self):
        roster = ["Tester"] + [f"Mate{i:03d}" for i in range(self.ORIGINS)]
        w = boot(roster=roster)
        now = w.H.now
        w.run(f"""
            local P, Log = ns.LogPack, ns.Log
            local circle, rnd = Log.Circle(), 1
            local function R(n) rnd = (rnd * 1103515245 + 12345) % 2147483648 return rnd % n end
            for o = 0, {self.ORIGINS - 1} do
                local name, ppl = string.format("Mate%03d", o), {{}}
                for n = 1, 60 do ppl[n] = P.Person({{ name = "Foe" .. R(2000) .. "-Realm", class = P.CLASSES[1 + R(9)],
                    race = "Human", guild = "Guild" .. R(40) }}) end
                local people = P.PackPeople(ppl)
                for d = {self.DAYS}, 1, -1 do
                    local session = {now} - d * 86400 + R(40000)
                    local out = {{}}
                    for i = 1, {self.PER_DAY} do
                        out[i] = P.Pack({{ num = i, t = session + i * 300, kind = R(5) == 0 and "D" or "K", shared = R(4) == 0,
                            person = 1 + R(60), map = 1400 + R(60), x = R(4096) / 4096, y = R(4096) / 4096, lv = 50 + R(11),
                            tier = R(3), streak = R(6) }}, session)
                    end
                    assert(Log.File(circle, name, "i" .. o, session, table.concat(out), people, name) == {self.PER_DAY})
                end
            end""")
        total = self.ORIGINS * self.DAYS * self.PER_DAY
        self.assertEqual(status(w, "events"), total)
        fp = w.eval("ns.Log.Fingerprint()")
        timing = w.eval("""(function() local c = os.clock
            local a = c() ns.Log.Mem().days = (function() local d = {} for k in pairs(ns.Log.Mem().byKey) do end
                for _, o in ipairs(ns.Log.Mem().origins) do for day in pairs(o.perDay) do d[day] = true end end return d end)()
            ns.Log.Mem().meta = true ns.Log.Save() local b = c() ns.Log.Tally() local t = c() ns.Log.Fingerprint()
            local f = c() ns.Log.PackHave(ns.Log.Have()) local h = c()
            return string.format("save %.2f s, pages %.2f s, fingerprint %.3f s, Have %.3f s", b - a, t - b, f - t, h - f) end)()""")
        path, size, consts = save_global(w, "large")
        days = w.eval("(function() local n = 0 for _ in pairs(WarpathGlobal.log.circles[%s].days) do n = n + 1 end return n end)()" % lua_str(CIRCLE))
        # the file loads as one chunk under real Lua 5.1 (262,144 constants at most)
        ok = w.eval(f"(function() local f = io.open({lua_str(str(path))}) local s = f:read('*a') f:close() return loadstring(s) ~= nil end)()")
        self.assertTrue(ok)
        w2 = boot(roster=roster, saved_global=path, now=now + 60)
        self.assertEqual(status(w2, "events"), total)
        self.assertEqual(w2.eval("ns.Log.Fingerprint()"), fp)
        self.assertLess(consts, 262144 // 20)
        print(f"\n  large guild: {total} events from {self.ORIGINS} originators over {self.DAYS} days -> "
              f"WarpathGlobal {size / 1024:.0f} KB ({size / total:.1f} bytes an event), {consts} distinct constants "
              f"({consts / 262144:.2%} of the limit), {days} day strings; {timing}", file=sys.stderr)
        self.__class__.measured = (size, consts, days)


# ---------------------------------------------------------------------------
# 3.8.7, docs/design/allies.md step 1: the three faults, your own circle,
# former guilds, class and level. tools/harness/mutate_log.py puts each bug
# back and checks these fail.


def switch(w, guild, roster=None, settle=8):
    """The player changes guild (None: leaves) without logging out."""
    w.H.player.guild = guild
    if roster is not None:
        w.run(roster_lua(roster))
    w.fire("PLAYER_GUILD_UPDATE")
    w.fire("GUILD_ROSTER_UPDATE")
    w.advance(settle)


def own_rows(w, which="own", key=None):
    """Your events in a circle as "session:num:victim:x" (x to 1 place), sorted."""
    c = "ns.Log.OwnCircle()" if which == "own" else "ns.Log.Mem()"
    k = lua_str(key) if key else "ns.Log.Key(ns.Log.Me())"
    return w.eval(f"""(function() local c = {c} if not c then return "" end
        local o = c.byKey[{k}] if not o then return "" end
        local out = {{}}
        for s, recs in pairs(o.sess) do for n, rec in pairs(recs) do
            local e = ns.LogPack.Unpack(rec, s)
            local p = e.person and o.pmap[e.person] and ns.LogPack.ReadPerson(c.people[o.pmap[e.person]])
            out[#out + 1] = string.format("%d:%d:%s:%.1f", s, n, p and p.name or "-", e.x)
        end end
        table.sort(out) return table.concat(out, " ") end)()""")


def mates(w, expr="ns.Ledger.Stats(ns.db, ns.gdb).guild"):
    return w.eval(f"""(function() local g = {expr} local out = {{}}
        for _, e in ipairs(g.mates) do out[#out + 1] = e.name .. "=" .. e.kills .. "/" .. e.deaths end
        table.sort(out) return table.concat(out, " ") end)()""")


def strip_387(path):
    """A 3.8.7 account file in 3.8.6's shape: no own circle, no guild record,
    no class or level."""
    w = Wow(saved_global=path, **({"addon_dir": ADDON_DIR} if ADDON_DIR else {}))
    w.run("""local L = WarpathGlobal.log
        for id in pairs(L.circles) do if id:match("^allies:") then L.circles[id] = nil end end
        for _, ch in pairs(L.chars) do ch.guilds = nil end
        for _, sv in pairs(L.circles) do for _, so in ipairs(sv.o or {}) do so.k, so.l = nil, nil end end""")
    text, _ = serialise(w, "WarpathGlobal")
    out = TMP / f"386-{random.randrange(1 << 30)}.lua"
    out.write_text("WarpathGlobal = " + text + "\n", encoding="utf-8")
    return out


def guild_pin(w, sender, victim="Thrall", x=0.4, y=0.6):
    msg = f"1|K|1448|{x:.2f}|{y:.2f}|" + "|".join(["", "1", "1", "", "", "", "", "", victim])
    w.run(f"ns.OnComm('WARPATH', {lua_str(msg)}, 'GUILD', {lua_str(sender)})")
    w.advance(3)


class OldGuildPins(unittest.TestCase):
    """Fault 1: saved guild pins didn't say whose guild they came from."""

    def test_an_old_guilds_pins_leave_the_new_guilds_counts_but_stay_on_the_map(self):
        w = boot(roster=ROSTER + ["Old Mate"])
        guild_pin(w, "Old Mate", victim="Garrosh", x=0.3)
        self.assertEqual(w.eval("ns.db.maps[1448].gmarks[1].gc"), CIRCLE)
        self.assertIn("Old Mate=1/0", mates(w))
        # an unstamped pin from 3.8.6: counted while its sender is on the roster
        w.run("table.insert(ns.db.maps[1448].gmarks, { kind = 'K', x = 0.5, y = 0.6, t = time(), from = 'Bob Smith', full = 'Bob Smith' })")
        w.run("table.insert(ns.db.maps[1448].gmarks, { kind = 'K', x = 0.5, y = 0.6, t = time(), from = 'Gone Guy', full = 'Gone Guy' })")
        self.assertIn("Bob Smith=1/0", mates(w))
        self.assertNotIn("Gone Guy", mates(w))
        switch(w, "Other Guild", ["Tester", "Zed"])
        self.assertEqual(w.eval("ns.Log.Circle()"), "guild:Horde:Other Guild")
        rows = mates(w)
        for name in ("Old Mate", "Bob Smith", "Gone Guy"):
            self.assertNotIn(name, rows)
        self.assertEqual(w.eval("ns.Ledger.Stats(ns.db, ns.gdb).lands[1448].gkills"), 0)
        self.assertEqual(w.eval("select(2, ns.LogView.Near(1448, 0.4, 0.6, 50))"), 0)  # ground warnings
        self.assertEqual(w.eval("#ns.db.maps[1448].gmarks"), 3)  # nothing deleted: the map draws them till they fade
        guild_pin(w, "Zed", victim="Vol'jin", x=0.6)
        self.assertIn("Zed=1/0", mates(w))
        self.assertEqual(w.eval("ns.Ledger.Stats(ns.db, ns.gdb).lands[1448].gkills"), 1)


class GuildChangeSessions(unittest.TestCase):
    """Fault 2: a guild change mid-session went on counting the session."""

    def test_a_guild_change_starts_a_new_session_with_no_holes(self):
        w = boot(roster=ROSTER + ["Zed"])
        mint(w, n=3)
        _, inst, s1, n1 = w.eval("{ ns.Log.Me() }").values()
        self.assertEqual(n1, 3)
        w.H.now += 30
        switch(w, "Other Guild", ["Tester", "Zed"])
        mint(w, n=2, victim="Garrosh")
        _, _, s2, n2 = w.eval("{ ns.Log.Me() }").values()
        self.assertGreater(s2, s1)
        self.assertEqual(n2, 2)
        # the old guild's copy of the first session was closed as you left
        self.assertTrue(w.eval(f"""(function() for _, so in ipairs(WarpathGlobal.log.circles[{lua_str(CIRCLE)}].o) do
            if so.id == {lua_str(inst)} then return so.c ~= nil end end end)()"""))
        self.assertEqual(status(w, "holes"), 0)
        self.assertNotIn(f"{s1}:", own_rows(w, "guild"))           # the old session isn't the new guild's
        self.assertEqual(own_rows(w, "guild").count(f"{s2}:"), 2)  # 1 and 2
        self.assertEqual(w.eval("ns.Log.MyClosed()"), 0)  # nothing of yours closed in this guild
        # and back, in the same second: a third session, never an id reused
        switch(w, "Test Guild", ROSTER, settle=3)
        _, _, s3, n3 = w.eval("{ ns.Log.Me() }").values()
        self.assertGreater(s3, s2)
        self.assertEqual(n3, 0)
        key = "tester@" + inst
        self.assertEqual(w.eval(f"ns.Log.Closed({lua_str(key)}, {s1})"), 3)  # the first guild's session ended at 3
        self.assertEqual(list(w.eval("{ ns.Log.MyClosed() }").values()), [s1, 3])
        mint(w, n=1)
        self.assertEqual(status(w, "holes"), 0)
        self.assertEqual(w.eval(f"ns.Log.Closed({lua_str(key)}, {s3})"), None)  # this session stays open
        # your own circle holds all three, the finished ones closed
        rows = own_rows(w)
        self.assertEqual([rows.count(f"{s}:") for s in (s1, s2, s3)], [3, 2, 1])
        self.assertEqual(w.eval(f"ns.Log.OwnCircle().byKey[{lua_str(key)}].closed[{s2}]"), 2)


class SmallGuildCarry(unittest.TestCase):
    """Fault 3: a small guild's log followed you into the next guild."""

    def old_log(self, others):
        a = boot(guild="Old Name", roster=["Tester"] + others)
        old = "guild:Horde:Old Name"
        mint(a, n=2)  # you are in the old log
        for i, o in enumerate(others):
            file(a, o, f"i{i}", a.H.now, pack_events(a, kills(a, 1, a.H.now - 100), a.H.now), circle=old)
        path, _, _ = save_global(a, "small")
        return a, path

    def test_you_and_one_other_never_carry(self):
        a, path = self.old_log(["Bob Smith"])
        b = boot(guild="New Name", roster=["Tester", "Zed"], saved_global=path, now=a.H.now + 600)
        self.assertNotIn("bobsmith", tally(b))
        b2 = boot(guild="New Name", roster=["Tester", "Bob Smith"], saved_global=path, now=a.H.now + 600)
        self.assertNotIn("bobsmith", tally(b2))  # one other alone: unsure, so nothing carries

    def test_two_others_of_two_on_the_roster_still_carry(self):
        a, path = self.old_log(["Bob Smith", "Ann Lee"])
        b = boot(guild="New Name", roster=["Tester", "Bob Smith", "Ann Lee"], saved_global=path, now=a.H.now + 600)
        self.assertIn("bobsmith=1/0/0", tally(b))
        c = boot(guild="New Name", roster=["Tester", "Zed"], saved_global=path, now=a.H.now + 600)
        self.assertNotIn("bobsmith", tally(c))


class OwnCircle(unittest.TestCase):
    """Your own events in allies:<faction>, in any guild or none."""

    def test_your_events_go_to_both_circles_with_one_identity(self):
        w = boot()
        mint(w, n=3)
        self.assertEqual(w.eval("ns.Log.OwnCircle().id"), "allies:Horde")
        self.assertEqual(own_rows(w), own_rows(w, "guild"))
        self.assertEqual(own_rows(w).count(":Thrall:"), 1)

    def test_with_no_guild_your_events_are_still_kept(self):
        w = boot(guild=None, roster=[], settle=20)
        mint(w, n=2)
        self.assertEqual(own_rows(w).count(":"), 2 * 3)
        path, _, _ = save_global(w, "noguild")
        w2 = boot(guild=None, roster=[], saved_global=path, now=w.H.now + 60, settle=20)
        self.assertEqual(own_rows(w2).count(" ") + 1, 2)
        self.assertIsNone(w2.eval("ns.Log.Circle()"))
        self.assertIsNone(w2.eval("ns.Log.Tally()"))

    def test_sharing_off_keeps_nothing(self):
        # 3.8.7: both switches off (guild sharing, sharing with allies)
        w = boot()
        w.run("ns.cfg.share = false ns.cfg.allyShare = false")
        mint(w, n=2)
        self.assertEqual(own_rows(w), "")
        self.assertEqual(own_rows(w, "guild"), "")

    def test_guild_sharing_off_keeps_your_own_circle_only(self):
        # 3.8.7: with sharing with allies on, your own circle goes on; the
        # guild's is written only with guild sharing on
        w = boot()
        w.run("ns.cfg.share = false ns.cfg.allyShare = true")
        mint(w, n=2)
        self.assertNotEqual(own_rows(w), "")
        self.assertEqual(own_rows(w, "guild"), "")

    def test_a_character_with_no_guild_is_seeded_into_it(self):
        w = boot(guild=None, roster=[], db=SEED_DB, settle=20)
        self.assertEqual(w.eval("WarpathGlobal.log.chars.tester.seed"), 0)  # no guild seed (decision 3)
        f = w.eval("ns.Log.OwnCircle().byKey['tester@seed'].fold")
        self.assertEqual((f.kills, f.deaths), (37, 8))

    def test_a_guild_seed_is_copied_not_rebuilt(self):
        w = boot(db=SEED_DB)
        a = w.eval("ns.Log.OwnCircle().byKey['tester@seed'].foldRaw")
        self.assertEqual(a, w.eval("ns.Log.Mem().byKey['tester@seed'].foldRaw"))

    def test_first_run_fills_from_every_guild_of_the_faction_and_nothing_else(self):
        a = boot(guild="Old Guild", roster=["Tester", "Bob Smith"], db=SEED_DB)
        mint(a, n=1, victim="Alpha", x=0.1)
        file(a, "Bob Smith", "bob1", a.H.now, pack_events(a, kills(a, 2, a.H.now - 100), a.H.now), circle="guild:Horde:Old Guild")
        p1, _, _ = save_global(a, "fill1")
        b = boot(name="Derelect", guild="Other Guild", roster=["Derelect", "Zed"], saved_global=p1, now=a.H.now + 60)
        mint(b, n=1, victim="Beta", x=0.9)
        file(b, "Zed", "zed1", b.H.now, pack_events(b, kills(b, 1, b.H.now - 50), b.H.now), circle="guild:Horde:Other Guild")
        p2, _, _ = save_global(b, "fill2")
        c = boot(name="Allyx", guild="Alliance Guild", faction="Alliance", roster=["Allyx"], saved_global=p2, now=b.H.now + 60)
        mint(c, n=1, victim="Gamma")
        p3 = strip_387(save_global(c, "fill3")[0])  # as 3.8.6 left it: no own circle yet
        w = boot(guild="Old Guild", roster=["Tester", "Bob Smith"], db=SEED_DB, saved_global=p3, now=c.H.now + 60)
        names = w.eval("""(function() local o = {} for _, x in ipairs(ns.Log.OwnCircle().origins) do o[#o + 1] = x.key:gsub("@.*", "@") .. (x.install == "seed" and "seed" or "") end
            table.sort(o) return table.concat(o, " ") end)()""")
        self.assertEqual(names, "derelect@ tester@ tester@seed")  # yours from both guilds; no Bob, no Zed, no Alliance
        self.assertIn("Alpha", own_rows(w))
        self.assertIn("Beta", own_rows(w, key="derelect@" + w.eval("WarpathGlobal.log.install")))
        self.assertIsNone(w.eval("WarpathGlobal.log.circles['allies:Alliance']"))
        # the guild logs are untouched by it
        self.assertNotIn("derelect", tally(w))

    def test_remapped_people_keep_their_names(self):
        a = boot(guild="Guild A", roster=["Tester"])
        mint(a, n=1, victim="Alpha", x=0.1)
        p1, _, _ = save_global(a, "remap1")
        b = boot(guild="Guild B", roster=["Tester"], saved_global=p1, now=a.H.now + 600)
        mint(b, n=1, victim="Beta", x=0.9)
        mint(b, n=1, victim="Alpha", x=0.2)
        p2 = strip_387(save_global(b, "remap2")[0])
        w = boot(guild="Guild B", roster=["Tester"], saved_global=p2, now=b.H.now + 600)
        rows = own_rows(w).split(" ")
        self.assertEqual(len(rows), 3)
        for r in rows:
            name, x = r.split(":")[2], float(r.split(":")[3])
            self.assertEqual(name, "Alpha" if x < 0.5 else "Beta", rows)

    def test_an_unchanged_record_repacks_to_the_same_bytes(self):
        w = boot()
        recs = pack_events(w, [dict(num=1, t=w.H.now + 5, kind="K", map=1448, x=0.1234, y=0.987, person=3, lv=61, tier=2, feat="clutch"),
                               dict(num=2, t=w.H.now - 7, kind="D", pvp="true", map=1440, x=0.5, y=0.5, person=1, lv=-1, streak=4)], w.H.now)
        same = w.eval(f"""(function() local out = {{}} for _, r in ipairs(ns.LogPack.Split({lua_str(recs)})) do
            out[#out + 1] = ns.LogPack.Pack(ns.LogPack.Unpack(r, {w.H.now}), {w.H.now}) end return table.concat(out) end)()""")
        self.assertEqual(same, recs)

    def test_an_error_in_your_circle_leaves_the_guilds_alone(self):
        w = Wow(player={"name": "Tester", "guild": "Test Guild", "faction": "Horde"}, **({"addon_dir": ADDON_DIR} if ADDON_DIR else {}))
        w.run(roster_lua(ROSTER))
        w.run("WarpathGlobal = { log = { v = 1, install = 'abcdefgh', chars = {}, circles = { ['allies:Horde'] = { v = 1, people = '\\255\\255', o = {}, days = {} } } } }")
        w.login()
        self.assertEqual(len([l for l in w.chat if "your own war log" in l]), 1, w.chat)
        self.assertIsNone(w.eval("ns.Log.OwnCircle()"))
        mint(w, n=2)
        self.assertIn("tester=2/0/0", tally(w))
        w.fire("PLAYER_LOGOUT")
        self.assertTrue(w.eval("WarpathGlobal.log.circles['allies:Horde'].people == '\\255\\255'"))  # left as it was

    def test_nothing_of_your_own_circle_is_ever_sent(self):
        import test_sync_exchange as X
        old = boot(name="Ann", last="Lee", guild="Old Guild", roster=["Ann Lee", "Bob Smith"])
        mint(old, n=4, victim="Zmarkold")
        path = strip_387(save_global(old, "nothing-sent")[0])  # as 3.8.6 left it: the first run fills
        g = X.Guild(["Ann Lee", "Cid Roe"], now=old.H.now + 600)
        ann = g.join("Ann Lee", saved_global=path)
        self.assertIn("Zmarkold", own_rows(ann))         # your own circle has the old guild's events
        X.kill(ann, "Freshkill")
        cid = g.join("Cid Roe")
        g.step(240)
        ann_key = "annlee@" + ann.eval("WarpathGlobal.log.install")
        self.assertGreater(X.held(cid, "Ann Lee"), 0)     # the exchange ran
        self.assertIn("Freshkill", own_rows(cid, "guild", key=ann_key))
        self.assertNotIn("Zmarkold", own_rows(cid, "guild", key=ann_key))
        self.assertEqual(ann.eval("ns.Log.Fingerprint()"), cid.eval("ns.Log.Fingerprint()"))
        for _, _, _, raw in g.sent(sender="Ann Lee"):
            self.assertNotIn(b"Zmarkold", raw)
            self.assertNotIn(b"allies", raw)


class Upgrade386(unittest.TestCase):
    """3.8.6's saved log upgrades with nothing lost; 3.8.6 still loads 3.8.7's."""

    def make(self):
        a = boot(db=SEED_DB)
        mint(a, n=3)
        file(a, "Bob Smith", "abc", a.H.now, pack_events(a, kills(a, 2, a.H.now - 100), a.H.now), people(a, {1: ("Thrall", "SHAMAN")}))
        return a, strip_387(save_global(a, "u386")[0])

    def test_a_386_file_upgrades_and_reloads(self):
        a, p386 = self.make()
        db = save_char(a, "u386")
        before = (tally(a), a.eval("ns.Log.Fingerprint()"))
        w = boot(db=None, saved=db, saved_global=p386, now=a.H.now + 60)
        self.assertEqual((tally(w), w.eval("ns.Log.Fingerprint()")), before)
        own = own_rows(w)
        self.assertEqual(own.count(":"), 3 * 3)
        path, _, _ = save_global(w, "u387")
        self.assertTrue(w.eval("WarpathGlobal.log.circles['allies:Horde'].filled"))
        w2 = boot(saved=db, saved_global=path, now=w.H.now + 60)
        self.assertEqual((tally(w2), w2.eval("ns.Log.Fingerprint()")), before)
        self.assertEqual(own_rows(w2), own)
        self.assertIsNotNone(w2.eval("ns.Log.OwnCircle().byKey['tester@seed']"))
        self.assertEqual(w2.eval("WarpathGlobal.log.v"), 1)

    def test_386_still_reads_a_387_file(self):
        import subprocess
        d = TMP / "addon-3.8.6"
        if not d.exists():
            repo = Path(__file__).resolve().parents[2]
            try:
                tar = subprocess.run(["git", "-C", str(repo), "archive", "--format=tar", "3.8.6"], capture_output=True, check=True).stdout
            except (subprocess.CalledProcessError, FileNotFoundError):
                self.skipTest("tag 3.8.6 isn't here")
            import io, tarfile
            tarfile.open(fileobj=io.BytesIO(tar)).extractall(d)
        a = boot(db=SEED_DB)
        mint(a, n=2)
        before = tally(a)
        path, _, _ = save_global(a, "for386")
        w = Wow(saved_global=path, player={"name": "Tester", "guild": "Test Guild", "faction": "Horde"}, addon_dir=d)
        w.run(roster_lua(ROSTER))
        w.H.now = a.H.now + 60
        w.login(settle=10)
        self.assertIsNone(w.H.errors)
        self.assertEqual(tally(w), before)


def addon_386():
    """Tag 3.8.6's addon files, extracted once (None when the tag isn't here)."""
    import io
    import subprocess
    import tarfile
    d = TMP / "addon-3.8.6"
    if not d.exists():
        repo = Path(__file__).resolve().parents[2]
        try:
            tar = subprocess.run(["git", "-C", str(repo), "archive", "--format=tar", "3.8.6"], capture_output=True, check=True).stdout
        except (subprocess.CalledProcessError, FileNotFoundError):
            return None
        tarfile.open(fileobj=io.BytesIO(tar)).extractall(d)
    return d


def wilds(w, n=1, place="Fargodeep Mine", how="beast", cause="Kobold Tunneler", x=0.3):
    for _ in range(n):
        w.run(f"""ns.Log.Mint("W", {{ map = 1429, x = {x}, y = 0.5, lv = 12, how = {lua_str(how) if how else 'nil'},
            cause = {lua_str(cause) if cause else 'nil'}, ckind = "Humanoid", place = {lua_str(place) if place else 'nil'} }})""")


def own_records(w, circle="Mem"):
    return w.eval(f"""(function() local o = ns.Log.{circle}().byKey['tester@' .. WarpathGlobal.log.install]
        local out = {{}}
        for s, recs in pairs(o and o.sess or {{}}) do for n, r in pairs(recs) do out[#out + 1] = s .. ":" .. n .. ":" .. r end end
        table.sort(out) return table.concat(out, "\\n") end)()""")


class WildsEvent(unittest.TestCase):
    """3.8.7 (docs/design/allies.md, step 1b): a death to the wilds is a new
    event version, filed in every open circle, never sent live, never a PvP
    death anywhere; 3.8.6 keeps it, relays it and leaves it out of its counts.
    Past deaths go in once as a seed of their own."""

    def test_it_packs_and_reads_back(self):
        w = boot()
        for e in ({"how": "beast", "cause": "Hogger", "ckind": "Humanoid", "place": "Forest's Edge", "lv": 11},
                  {"how": "fall", "lv": -1}, {}):
            fields = ", ".join(f"{k} = {lua_str(v) if isinstance(v, str) else v}" for k, v in e.items())
            got = w.eval(f"""(function() local P = ns.LogPack
                local rec = P.PackWilds({{ num = 7, t = 1795400100, map = 1429, x = 0.25, y = 0.75, {fields} }}, 1795400000)
                local e = P.Unpack(rec, 1795400000)
                return {{ e.kind, e.ver, e.num, e.t, e.map, math.floor(e.x * 100 + 0.5), math.floor(e.y * 100 + 0.5),
                    tostring(e.lv), tostring(e.how), tostring(e.cause), tostring(e.ckind), tostring(e.place) }} end)()""")
            want = ["W", 2, 7, 1795400100, 1429, 25, 75, str(e.get("lv", "nil")), *(str(e.get(k, "nil")) for k in ("how", "cause", "ckind", "place"))]
            self.assertEqual([got[i] for i in range(1, 13)], want)
        self.assertIsNone(w.H.errors)

    def test_filed_in_every_open_circle_and_never_a_pvp_death(self):
        w = boot()
        mint(w, n=2)
        wilds(w, 3)
        self.assertEqual(tally(w), "testerbonedaddy=2/0/0 | lands 2/0".replace("testerbonedaddy", "tester"))
        mine = own_records(w)
        self.assertEqual(len(mine.split("\n")), 5)
        self.assertEqual(own_records(w, "OwnCircle"), mine, "the same identities in your own circle")
        self.assertEqual(w.eval("ns.LedgerCircle.Data('guild').tally.deaths"), 0)
        self.assertEqual(w.eval("ns.LedgerCircle.Data('guild').wilds.total"), 3)

    def test_a_death_to_the_wilds_is_minted_with_its_place_and_never_sent(self):
        w = boot()
        w.H.subzone = "Jasperlode Mine"
        w.run("ns.Foes.creature = { name = 'Kobold Tunneler', kind = 'Humanoid', at = GetTime() }")
        before = len(w.sent)
        w.fire("PLAYER_DEAD")
        w.advance(5)
        live = [m["msg"] for m in w.sent[before:] if m.get("msg", "").split("|")[1:2] not in (["H"], ["O"], ["E"], ["F"])]
        self.assertEqual(live, [], "nothing sent live (the hello and the exchange may run)")
        self.assertFalse(any("Kobold" in m.get("msg", "") or "Jasperlode" in m.get("msg", "") for m in w.sent[before:]))
        mark = w.eval("""(function() for _, z in pairs(WarpathDB.maps) do for _, m in ipairs(z.marks) do
            if m[4] == "death" then return { m.pl, m.cause, tostring(m.pvp) } end end end end)()""")
        self.assertEqual([mark[1], mark[2], mark[3]], ["Jasperlode Mine", "Kobold Tunneler", "nil"])
        e = w.eval("""(function() local o = ns.Log.Mem().byKey['tester@' .. WarpathGlobal.log.install]
            for s, recs in pairs(o.sess) do for _, r in pairs(recs) do local e = ns.LogPack.Unpack(r, s)
                return { e.kind, e.place, e.cause, e.how } end end end)()""")
        self.assertEqual([e[1], e[2], e[3], e[4]], ["W", "Jasperlode Mine", "Kobold Tunneler", "beast"])
        self.assertEqual(w.eval("ns.Log.Tally().names.tester.deaths"), 0)
        # a guildmate's: never a pin, never in a ground warning's count
        t = int(w.H.now)
        rec = w.eval(f"ns.LogPack.PackWilds({{ num = 1, t = {t - 60}, map = 1448, x = 0.5, y = 0.5, how = 'fall' }}, {t - 100})")
        rec += w.eval(f"ns.LogPack.Pack({{ num = 2, t = {t - 50}, kind = 'D', pvp = true, map = 1448, x = 0.5, y = 0.5 }}, {t - 100})")
        self.assertEqual(file(w, "Bob Smith", "abc", t - 100, rec), (2, None))
        self.assertEqual(w.eval("#ns.LogView.Pins(1448)"), 1, "the PvP death only")
        self.assertEqual(w.eval("select(3, ns.LogView.Near(1448, 0.5, 0.5, 3))"), 1)

    def test_386_keeps_relays_and_doesnt_count_it(self):
        d = addon_386()
        if not d:
            self.skipTest("tag 3.8.6 isn't here")
        a = boot()
        mint(a, n=2)
        mint(a, kind="D", pvp="true", streak=3)
        before = tally(a)
        wilds(a, 4)
        self.assertEqual(tally(a), before, "this version's guild rows don't count it either")
        recs = own_records(a)
        path, _, _ = save_global(a, "wild386")
        w = Wow(saved_global=path, player={"name": "Tester", "guild": "Test Guild", "faction": "Horde"}, addon_dir=d)
        w.run(roster_lua(ROSTER))
        w.H.now = a.H.now + 60
        w.login(settle=10)
        self.assertIsNone(w.H.errors)
        self.assertEqual(tally(w), before, "3.8.6 counts the same: the wilds aren't deaths")
        self.assertEqual(own_records(w), recs, "kept as they were")
        key = w.eval("'tester@' .. WarpathGlobal.log.install")
        session = int(recs.split(":")[0])
        relayed, _ = w.eval(f"{{ ns.Log.Events({lua_str(key)}, {session}) }}").values()
        self.assertEqual(relayed, "".join(r.split(":", 2)[2] for r in recs.split("\n")), "relayed unchanged")
        # and 3.8.6 files one from a guildmate, keeps it, doesn't count it
        rec = a.eval("ns.LogPack.PackWilds({ num = 1, t = 1795400000, map = 1429, x = 0.5, y = 0.5, how = 'fall' }, 1795400000)")
        self.assertEqual(file(w, "Bob Smith", "abc", 1795400000, rec), (1, None))
        self.assertEqual(w.eval("ns.Log.Tally().names.bobsmith.deaths"), 0)

    def test_a_week_with_one_never_folds_and_nothing_is_dropped(self):
        w = boot()
        t = 1795400000 - 40 * DAY
        recs = pack_events(w, kills(w, 3, t), t)
        recs += w.eval(f"ns.LogPack.PackWilds({{ num = 4, t = {t + 500}, map = 1429, x = 0.5, y = 0.5, how = 'fall' }}, {t})")
        self.assertEqual(file(w, "Bob Smith", "abc", t, recs), (4, None))
        close(w, "bobsmith@abc", t, 4)
        t2 = t + 8 * DAY
        file(w, "Bob Smith", "abc", t2, pack_events(w, kills(w, 2, t2), t2))
        close(w, "bobsmith@abc", t2, 2)
        fp = w.eval("ns.Log.Fingerprint()")
        self.assertEqual(w.eval("ns.Log.FoldBefore()"), 0, "the week with a wilds death stays in detail, and stops the rest")
        self.assertEqual(status(w, "events"), 6)
        self.assertEqual(w.eval("ns.Log.Fingerprint()"), fp)
        # the fold itself never counts one (only version 1 events fold)
        n = w.eval(f"""(function() local P = ns.LogPack
            local f = P.FoldEvents({{ P.Unpack(P.PackWilds({{ num = 1, t = {t}, map = 1 }}, {t}), {t}) }})
            return f.deaths + f.kills end)()""")
        self.assertEqual(n, 0)

    def test_past_deaths_are_seeded_once_with_a_fixed_identity(self):
        db = SEED_DB.replace('{ 0.4, 0.4, 1795400000 - 2 * 86400, "death" },',
                             '{ 0.4, 0.4, 1795400000 - 2 * 86400, "death" },\n'
                             '      { 0.5, 0.5, 1795400000 - 1 * 86400, "death", how = "beast", cause = "Hogger", ct = "Humanoid", my = 10 },')
        a = boot(db=db, now=1795400000)
        seeded = a.eval("""(function() local o = ns.Log.Mem().byKey['tester@seed'] local out = {}
            for n, r in pairs(o.sess[2] or {}) do local e = ns.LogPack.Unpack(r, 2) out[#out + 1] = n .. "=" .. tostring(e.how) .. "/" .. tostring(e.cause) end
            table.sort(out) return table.concat(out, " ") end)()""")
        self.assertEqual(seeded, "1=nil/nil 2=beast/Hogger", "the old death unrecorded, the new with its cause")
        first = a.eval("ns.Log.Mem().byKey['tester@seed'].fold and 1")
        self.assertEqual(first, 1, "the first seed is there as before")
        self.assertEqual(a.eval("ns.LedgerCircle.Data('guild').wilds.unrecorded"), 1)
        self.assertEqual(a.eval("ns.LedgerCircle.Data('all').wilds.total"), 2, "once in All")
        # a wilds death after the cutoff is minted (and marked), never seeded again
        wilds(a, 1)
        a.run('table.insert(WarpathDB.maps[1448].marks, { 0.6, 0.6, 1795400000 + 30, "death", how = "fall" })')
        path, _, _ = save_global(a, "wseed")
        dbp = save_char(a, "wseed")
        b = boot(guild="New Guild", roster=["Tester"], db=None, now=1795400000 + 600)
        b = Wow(saved=dbp, saved_global=path, player={"name": "Tester", "guild": "New Guild", "faction": "Horde"},
                **({"addon_dir": ADDON_DIR} if ADDON_DIR else {}))
        b.run(roster_lua(["Tester"]))
        b.H.now = 1795400000 + 600
        b.login(settle=10)
        again = b.eval("""(function() local o = ns.Log.Mem().byKey['tester@seed'] local n = 0
            for _ in pairs(o and o.sess[2] or {}) do n = n + 1 end return n end)()""")
        self.assertEqual(again, 2, "a circle opened later gets the same two, and not the one minted since")
        rec = lambda w: w.eval("ns.Log.Mem().byKey['tester@seed'].sess[2][2]")
        self.assertEqual(rec(b), rec(a), "the same bytes")
        self.assertIsNone(b.H.errors)


class ClassAndLevel(unittest.TestCase):
    def test_saved_per_originator_from_the_client_and_the_roster(self):
        w = boot()
        w.H.player["class"], w.H.player.level = "WARRIOR", 58
        w.run('__H.roster[2][3] = 44 __H.roster[2][4] = "ROGUE"')
        mint(w, n=1)
        file(w, "Bob Smith", "abc", w.H.now, pack_events(w, kills(w, 1, w.H.now - 100), w.H.now))
        w.run("ns.Log.NoteRoster()")
        path, _, _ = save_global(w, "looks")
        text = path.read_text(encoding="utf-8")
        self.assertIn('["k"] = "ROGUE"', text)
        self.assertIn('["l"] = 44', text)
        self.assertIn('["k"] = "WARRIOR"', text)
        # in another guild, the old one's rows keep them
        w2 = boot(guild="Other Guild", roster=["Tester"], saved_global=path, now=w.H.now + 60)
        f = w2.eval("ns.Log.Formers()[1].id")
        row = w2.eval(f"""(function() for _, e in ipairs(ns.Ledger.Former({lua_str(f)}).mates) do
            if e.name == "Bob Smith" then return e.class .. "/" .. e.level end end end)()""")
        self.assertEqual(row, "ROGUE/44")


class FormerGuilds(unittest.TestCase):
    def two_guilds(self):
        a = boot(guild="Old Guild", roster=["Tester", "Bob Smith"])
        mint(a, n=2)
        file(a, "Bob Smith", "abc", a.H.now - 3 * DAY, pack_events(a, kills(a, 3, a.H.now - 3 * DAY + 10), a.H.now - 3 * DAY),
             circle="guild:Horde:Old Guild")
        path, _, _ = save_global(a, "former")
        return a, path

    def test_listed_read_only_and_opened_without_changing_the_guild(self):
        a, path = self.two_guilds()
        w = boot(saved_global=path, now=a.H.now + 600)
        before = serialise(w, "WarpathGlobal.log.circles['guild:Horde:Old Guild']")[0]
        f = w.eval("ns.Log.Formers()")
        self.assertEqual(len(f), 1)
        e = f[1]
        self.assertEqual((e.id, e.name, e.riders), ("guild:Horde:Old Guild", "Old Guild", 2))
        self.assertEqual(e.first, a.H.now - 3 * DAY + 10)
        sent = w.eval("#__H.sent")
        g = w.eval("ns.Ledger.Former('guild:Horde:Old Guild')")
        self.assertEqual(mates(w, "ns.Ledger.Former('guild:Horde:Old Guild')"), "Bob Smith=3/0 Tester=2/0")
        self.assertEqual(w.eval("ns.Log.Circle()"), CIRCLE)
        self.assertEqual(serialise(w, "WarpathGlobal.log.circles['guild:Horde:Old Guild']")[0], before)
        w.fire("PLAYER_LOGOUT")
        self.assertEqual(serialise(w, "WarpathGlobal.log.circles['guild:Horde:Old Guild']")[0], before)
        self.assertEqual(w.eval("#__H.sent"), sent)
        self.assertTrue(g)

    def test_from_386_data_with_no_guild_and_never_another_faction(self):
        a, path = self.two_guilds()
        p386 = strip_387(path)  # chars.tester has last = the old guild, no guilds record
        w = boot(guild=None, roster=[], saved_global=p386, now=a.H.now + 600, settle=20)
        self.assertEqual([x.name for x in w.eval("ns.Log.Formers()").values()], ["Old Guild"])
        h = boot(name="Tester", faction="Alliance", guild="Old Guild", saved_global=p386, now=a.H.now + 600)
        self.assertEqual(len(h.eval("ns.Log.Formers()")), 0)

    def test_the_guild_youre_in_is_never_a_former_one(self):
        a, path = self.two_guilds()
        w = boot(guild="Old Guild", roster=["Tester", "Bob Smith"], saved_global=path, now=a.H.now + 600)
        self.assertEqual(len(w.eval("ns.Log.Formers()")), 0)


def book(guild="Test Guild", roster=ROSTER, saved_global=None, now=None, name="Tester"):
    """A client with real text metrics (book_render), for page geometry."""
    import book_render as B
    typ = B.Type("repo")
    w = Wow(saved_global=saved_global, player={"name": name, "guild": guild, "faction": "Horde"},
            **({"addon_dir": ADDON_DIR} if ADDON_DIR else {}))
    if now:
        w.H.now = now
    w.H.measure = lambda path, size, text: typ.width(path, size, text)
    w.H.lines = lambda path, size, text, width, wrap: len(typ.lines(path, size, text, width, wrap))
    w.H.height = lambda n, size, spacing: typ.height(n, size, spacing)
    if roster is not None:
        w.run(roster_lua(roster))
    w.login(settle=20)
    w.run("ns.Chronicle.Open(false, 'ledger') ns.ChronLedger.state.page = (function() for _, c in ipairs(ns.ChronLedger.CHAPTERS) do if c.name:find([[^The Guild]]) then return c.n end end end)() ns.ChronLedger.Invalidate() ns.Chron.Render()")
    return w, B, typ


class FormerGuildsPage(unittest.TestCase):
    """Spread 7: former guilds under the roster, opened on the same spread."""

    def accounts(self, n_old, mates_now):
        path = None
        t = 1795400000
        for i in range(n_old):
            a = boot(guild=f"Old Guild {i + 1}", roster=["Tester", "Bob Smith"], saved_global=path, now=t)
            mint(a, n=1)
            path, _, _ = save_global(a, f"page{i}")
            t += 600
        w, B, typ = book(roster=["Tester"] + mates_now, saved_global=path, now=t)
        for i, m in enumerate(mates_now):
            file(w, m, f"m{i}", t, pack_events(w, kills(w, 1, t - 100), t))
        w.run("ns.ChronLedger.Invalidate() ns.Chron.Render()")
        return w, B, typ

    def paint(self, w, B, typ):
        painter = B.measure_book(w, typ)
        return [r for r in painter.records if r["kind"] == "text"]

    def boxes(self, recs, words):
        return [r["box"] for r in recs if any(x in r["text"] for x in words)]

    def test_listed_under_the_roster_opened_and_back(self):
        w, B, typ = self.accounts(1, ["Bob Smith"])
        recs = self.paint(w, B, typ)
        texts = [r["text"] for r in recs]
        self.assertIn("Old Guild 1", texts)
        self.assertTrue(any("1 rider" in t for t in texts), texts)
        P7 = "ns.ChronLedger.WILDS.P7"
        self.assertTrue(w.eval(f"{P7}.frows[1].arrow:IsShown()"))
        w.run(f"{P7}.frows[1].arrow:GetScript('OnClick')({P7}.frows[1].arrow)")
        recs = self.paint(w, B, typ)
        texts = " ".join(r["text"] for r in recs)
        self.assertIn("OLDGUILD1·AFORMERGUILD", texts.upper().replace(" ", "").replace("\ufffd", "·"))  # the kicker names it
        self.assertIn("Back to Test Guild", texts)
        self.assertEqual(w.eval("ns.Log.Circle()"), CIRCLE)
        w.run(f"{P7}.back:GetScript('OnClick')({P7}.back)")
        texts = " ".join(r["text"] for r in self.paint(w, B, typ))
        self.assertIn("1 rider", texts)
        self.assertNotIn("Back to", texts)
        self.assertIsNone(w.H.errors)

    def test_a_full_roster_and_many_former_guilds_never_overlap(self):
        w, B, typ = self.accounts(4, [f"Mate {c}" for c in "ABCDEFGHIJ"])
        recs = self.paint(w, B, typ)
        olds = self.boxes(recs, ["Old Guild"])
        self.assertGreaterEqual(len(olds), 1)
        self.assertLess(len(olds), 4)  # a page at a time
        self.assertTrue(any("of 4" in r["text"] for r in recs))
        rows = [r["box"] for r in recs if r["text"].startswith("Mate ") or r["text"].startswith("Tester")]
        head = self.boxes(recs, ["FORMER", "Former"])
        for b in olds + head + self.boxes(recs, ["rider"]):
            self.assertLessEqual(b[3], 652, b)  # above the page's foot
            for rb in rows:
                self.assertTrue(b[1] >= rb[3] or b[3] <= rb[1] or rb[1] > 560, (b, rb))  # under the roster
        frame_foot = w.eval("(function() local P = ns.ChronLedger.WILDS.P7 return P.fhead.width and 1 end)()")
        self.assertTrue(frame_foot)
        # paging shows the rest
        P7 = "ns.ChronLedger.WILDS.P7"
        seen = set(r["text"] for r in recs if "Old Guild" in r["text"])
        for _ in range(4):
            if not w.eval(f"{P7}.fnext:IsShown()"):
                break
            w.run(f"{P7}.fnext:GetScript('OnClick')({P7}.fnext)")
            seen |= set(r["text"] for r in self.paint(w, B, typ) if "Old Guild" in r["text"])
        self.assertEqual(len(seen), 4)
        self.assertIsNone(w.H.errors)

    def test_with_no_guild_the_page_still_lists_them(self):
        a = boot(guild="Old Guild", roster=["Tester", "Bob Smith"])
        mint(a, n=1)
        path, _, _ = save_global(a, "page-none")
        w, B, typ = book(guild=None, roster=[], saved_global=path, now=a.H.now + 600)
        texts = [r["text"] for r in self.paint(w, B, typ)]
        self.assertTrue(any("rides with no guild" in t for t in texts))
        self.assertIn("Old Guild", texts)


class RealSeed(unittest.TestCase):
    """Seed every real character under WARPATH_WTF. Read-only: files checksummed."""

    @classmethod
    def setUpClass(cls):
        root = os.environ.get("WARPATH_WTF")
        if not root:
            raise unittest.SkipTest("set WARPATH_WTF to an account folder to seed real characters")
        cls.account = Path(root) / "SavedVariables" / "Warpath.lua"
        cls.chars = sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua"))
        if not cls.chars:
            raise unittest.SkipTest("no characters with Warpath data")

    def test_every_real_character_seeds_to_its_own_totals(self):
        for path in self.chars:
            name = path.parents[1].name.split("-")[0]
            with self.subTest(character=name):
                files = [p for p in (path, self.account) if p.exists()]
                before = [hashlib.md5(p.read_bytes()).hexdigest() for p in files]
                w = Wow(saved=path, saved_global=self.account if self.account.exists() else None,
                        player={"name": name, "guild": "Test Guild"})
                w.run(roster_lua([name, "Bob Smith"]))
                w.run("if WarpathGlobal and WarpathGlobal.cfg then WarpathGlobal.cfg.share = true end")
                watch_seed(w)
                w.login(settle=30)
                share = w.eval("ns.cfg.share")
                if share:
                    key = name.lower() + "@seed"
                    k, d = w.eval("WarpathDB.kills or 0"), w.eval("WarpathDB.deaths or 0")
                    row = w.eval(f"(function() local r = ns.Log.Tally().names[{lua_str(name.lower())}] return r and {{ r.kills, r.deaths }} end)()")
                    if k == 0 and d == 0:
                        self.assertIsNone(row)  # nothing to seed
                    else:
                        self.assertEqual((row[1], row[2]), (k, d))
                    n = w.eval(f"(function() local o = ns.Log.Mem().byKey[{lua_str(key)}] return o and #(o.sess[1] or {{}}) or 0 end)()")
                    print(f"\n  {name}: {k} kills, {d} deaths -> seed of {n} events plus a fold", file=sys.stderr)
                self.assertEqual(w.eval("__seedBefore"), w.eval("__seedAfter"))
                self.assertEqual([hashlib.md5(p.read_bytes()).hexdigest() for p in files], before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
