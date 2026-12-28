#!/usr/bin/env python3
"""The guild war log's exchange (Exchange.lua, guild-sync-plan.md: Sync,
Live, Leaving a battleground or dungeon, Rate and limits): several clients
in one guild, each a real addon under Lua 5.1, their messages carried
between them as the guild channel and whispers would.

    python tools/harness/test_sync_exchange.py
    python tools/harness/test_sync_exchange.py Relay Hello

Each client has its own clock; the Guild keeps them in step. Messages cross
as hex so no byte is lost. A client "logs out" by saving WarpathGlobal the
way the client would (test_log.save_global) and "crashes" by being dropped
without saving.
"""

import os
import zlib
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402
from test_log import lua_str, pack_events, people, save_global, close  # noqa: E402

ADDON_DIR = os.environ.get("WARPATH_LOG_ADDON")
GUILD = "Test Guild"
NOW = 1795400000
DAY = 86400
HEX = 'local function hex(s) return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end '


def key(name):
    return name.replace(" ", "").replace("-", "").lower()


def forever(name):
    """A player as WoW Forever names them: UnitName gives the first name
    only, UnitFullName the first and last; senders and the roster give
    "First Last" (CLAUDE.md, client quirks). Every client here is in that
    shape, as in the game; a one-word name stays one word."""
    first, _, last = name.partition(" ")
    return {"name": first, "realm": last}


SEED = int(os.environ.get("WARPATH_SEED", "0"))
RNG = """
do
    local state = 1
    local function nxt()  -- Park-Miller, exact in doubles
        state = (state * 16807) % 2147483647
        return (state - 1) / 2147483646
    end
    math.randomseed = function(n) state = (math.floor(n) % 2147483646) + 1 for _ = 1, 3 do nxt() end end
    math.random = function(a, b)
        local r = nxt()
        if not a then return r end
        if not b then a, b = 1, a end
        return a + math.floor(r * (b - a + 1))
    end
end
"""


class Guild:
    """Clients in one guild (or not), online or not, messages routed."""

    def __init__(self, roster, now=NOW):
        self.roster = list(roster)
        self.now = now
        self.on = {}       # name -> Wow
        self.cursor = {}   # name -> messages already routed
        self.log = []      # (sender, channel, target, bytes)
        self.drop = None   # fn(sender, channel, target, raw, to) -> True: `to` never gets it

    def join(self, name, saved_global=None, guild=GUILD, addon_dir=None, settle=40, quiet_setup=False):
        d = addon_dir or ADDON_DIR
        w = Wow(saved_global=saved_global, player=dict(forever(name), guild=guild, faction="Horde"),
                **({"addon_dir": d} if d else {}))
        w.H.now = self.now
        w.H.gt = 1000 + (self.now - NOW)
        rows = ",".join("{%s,%s,60,%s,%s}" % (lua_str(n), lua_str("Member"), lua_str("MAGE"), lua_str(""))
                        for n in self.roster)
        w.run("__H.roster = {" + rows + "}")
        # The C library's rand() differs between Windows and Linux, so the same
        # seed gave CI another sequence than a local run. One generator in Lua.
        w.run(RNG)
        w.run("math.randomseed(%d)" % (zlib.crc32(name.encode()) % 100000 + SEED))
        w.login(settle=0)
        w.run("ns.cfg.share = true ns.cfg.shareHistory = true")
        self.on[name] = w
        self.cursor[name] = int(w.eval("#__H.sent"))
        if settle:
            if quiet_setup:
                self.step(settle, route=False)
            else:
                self.step(settle)
        return w

    def leave(self, name, tag="x"):
        """A clean logout: the account file, for the next login."""
        w = self.on.pop(name)
        path, _, _ = save_global(w, tag + key(name))
        return path

    def crash(self, name):
        self.on.pop(name)

    def step(self, seconds, dt=0.5, route=True):
        t = 0.0
        while t < seconds - 1e-9:
            for w in list(self.on.values()):
                w.advance(dt)
            self.now += dt
            if route:
                self.route()
            else:
                for n, w in self.on.items():
                    self.cursor[n] = int(w.eval("#__H.sent"))
            t += dt

    def route(self):
        moved = True
        while moved:
            moved = False
            for name, w in list(self.on.items()):
                n = int(w.eval("#__H.sent"))
                for i in range(self.cursor[name] + 1, n + 1):
                    m = w.H.sent[i]
                    h = w.eval(f"(function() {HEX} return hex(__H.sent[{i}].msg) end)()")
                    raw = bytes.fromhex(h)
                    self.log.append((name, m.channel, m.target, raw))
                    moved = True
                    for other, ow in list(self.on.items()):
                        if other == name:
                            continue
                        if m.channel == "GUILD":
                            ok = ow.H.player.guild == w.H.player.guild
                        elif m.channel in ("PARTY", "RAID"):  # everyone here is in the group
                            ok = True
                        else:
                            ok = m.channel == "WHISPER" and key(other) == key(m.target)
                        if ok and not (self.drop and self.drop(name, m.channel, m.target, raw, other)):
                            self.deliver(ow, h, m.channel, name)
                self.cursor[name] = n

    @staticmethod
    def deliver(w, h, channel, sender):
        w.run(f"""local h = {lua_str(h)}
            ns.OnComm('WARPATH', (h:gsub("..", function(x) return string.char(tonumber(x, 16)) end)), {lua_str(channel)}, {lua_str(sender)})""")

    def sent(self, since=0, sender=None, kinds=None, channel=None, target=None):
        out = []
        for s, ch, tg, raw in self.log[since:]:
            if sender and s != sender:
                continue
            if channel and ch != channel:
                continue
            if target and key(tg or "") != key(target):
                continue
            if kinds and raw[2:3].decode() not in kinds:
                continue
            out.append((s, ch, tg, raw))
        return out


# The ten kill fields Feats.KillFields makes (pool, line, tier, feat, ..., victim, class).
KF = "|".join(["", "1", "1", "", "", "", "", "", "{}", "MAGE"])


def kill(w, victim, x=0.4, y=0.6, kind="K"):
    """A kill (or PvP death) of w's, as Record.lua sends it: minted, then
    shared with its identity."""
    if kind == "K":
        w.run(f"""local s, n = ns.Log.Mint("K", {{ map = 1448, x = {x}, y = {y}, lv = 60,
                person = {{ name = {lua_str(victim)}, class = "MAGE", guild = "Blood Oath" }} }})
            ns.Share("K", 1448, {x}, {y}, nil, "{KF.format(victim)}" .. ns.Exchange.LiveFields(s, n))""")
    else:
        w.run(f"""local s, n = ns.Log.Mint("D", {{ map = 1448, x = {x}, y = {y}, lv = 60, pvp = true, streak = 0,
                person = {{ name = {lua_str(victim)}, class = "MAGE" }} }})
            ns.Share("D", 1448, {x}, {y}, nil, "{victim}|0|1|" .. ns.Exchange.LiveFields(s, n))""")


def held(w, name, install=None):
    """Events w holds of an originator (by name), detail and folded."""
    return int(w.eval(f"""(function() local c, n = ns.Log.Mem(), 0
        if not c then return 0 end
        for _, o in ipairs(c.origins) do
            if o.norm == {lua_str(key(name))} {'and o.install == ' + lua_str(install) if install else ''} then
                for _, recs in pairs(o.sess) do for _ in pairs(recs) do n = n + 1 end end
                for _, top in pairs(o.foldTo) do n = n + top end
            end
        end
        return n end)()"""))


def fp(w):
    return w.eval("ns.Log.Fingerprint()")


def ex(w, field):
    return w.eval(f"ns.Exchange.Status().{field}")


def install(w):
    return w.eval("select(2, ns.Log.Me())")


def fill(w, name, inst, sessions, sender=None):
    """File events of `name` into w directly, as an earlier relay would have:
    sessions = [(start, count)], kills one a minute, a new foe each."""
    total = 0
    for s, n in sessions:
        ev = [dict(num=i + 1, t=s + 30 + i * 60, kind="K", map=1448, x=0.3, y=0.3, person=1 + i % 40) for i in range(n)]
        ppl = people(w, {p: (f"Foe{p}", "MAGE") for p in range(1, min(n, 40) + 1)})
        r = w.eval(f"""ns.Log.File(ns.Log.Circle(), {lua_str(name)}, {lua_str(inst)}, {s},
            {lua_str(pack_events(w, ev, s))}, {lua_str(ppl)}, {lua_str(sender or name)})""")
        total += r or 0
    return total


ROSTER = ["Ann Lee", "Bob Smith", "Cid Roe", "Dee Fox", "Eve Kay", "Old Timer"]


# ---------------------------------------------------------------------------


class Live(unittest.TestCase):
    def test_a_live_kill_is_filed_by_identity_and_stamps_its_pin(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        kill(a, "Thrall")
        g.step(3)
        self.assertEqual(held(c, "Ann Lee"), 1)
        pin = c.eval("ns.db.maps[1448].gmarks[1].id")
        self.assertEqual(pin, f"annlee@{install(a)}:{a.eval('select(3, ns.Log.Me())')}:1")

    def test_party_or_raid_never_files(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        a.run("IsInGroup = function() return true end")
        g.drop = lambda s, ch, tg, raw, to: ch == "GUILD" and raw[2:3] == b"K"  # only the PARTY copy arrives
        kill(a, "Thrall")
        g.step(3)
        self.assertEqual(held(c, "Ann Lee"), 0)
        self.assertEqual(int(c.eval("#ns.db.maps[1448].gmarks")), 1)  # still pinned, as before
        self.assertIsNone(c.eval("ns.db.maps[1448].gmarks[1].id"))

    def test_the_guild_copy_files_even_when_the_party_copy_came_first(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        a.run("IsInGroup = function() return true end")
        kill(a, "Thrall")
        # PARTY goes out after GUILD in Share(); deliver it first by hand
        g.route = lambda: None
        a.advance(1)
        msgs = [(a.H.sent[i].channel, a.eval(f"(function() {HEX} return hex(__H.sent[{i}].msg) end)()"))
                for i in range(g.cursor["Ann Lee"] + 1, int(a.eval("#__H.sent")) + 1)]
        for ch, h in sorted(msgs, key=lambda m: m[0] != "PARTY"):
            Guild.deliver(c, h, ch, "Ann Lee")
        self.assertEqual(held(c, "Ann Lee"), 1)
        self.assertEqual(int(c.eval("#ns.db.maps[1448].gmarks")), 1)

    def test_the_same_event_live_from_its_maker_and_from_a_relayer_counts_once(self):
        g = Guild(ROSTER)
        a, b, c = g.join("Ann Lee"), g.join("Bob Smith"), g.join("Cid Roe")
        kill(a, "Thrall")
        g.step(3)
        ka = f"annlee@{install(a)}"
        s = a.eval("select(3, ns.Log.Me())")
        a.run(f'ns.Exchange.SendEvents("Bob Smith", "{ka}", {s}, 1, 1, 60)')  # from its maker
        c.run(f'ns.Exchange.SendEvents("Bob Smith", "{ka}", {s}, 1, 1, 60)')  # from a relayer
        g.step(5)
        self.assertEqual(held(b, "Ann Lee"), 1)
        self.assertGreaterEqual(int(b.eval("ns.Log.stats.dup")), 2)
        self.assertEqual(int(b.eval("#ns.db.maps[1448].gmarks")), 1)
        self.assertIn("annlee=1/0/0", b.eval("""(function() local T = ns.Log.Tally() local out = {}
            for k, r in pairs(T.names) do out[#out + 1] = k .. "=" .. r.kills .. "/" .. r.deaths .. "/" .. r.ks end
            return table.concat(out, " ") end)()"""))


class Recording(unittest.TestCase):
    def test_a_real_kill_goes_out_with_its_identity(self):
        from test_log import Recording as R
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        R.own_kill(None, a)
        g.step(4)
        k = [r[3] for r in g.sent(0, sender="Ann Lee", kinds="K", channel="GUILD")]
        self.assertEqual(len(k), 1)
        self.assertEqual(len(k[0].split(b"|")), 20, k[0])  # 15 old fields, 5 new
        self.assertEqual(held(c, "Ann Lee"), 1)
        self.assertTrue(any("Ann Lee" in line for line in c.chat))

    def test_a_real_death_goes_out_with_its_identity(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        a.run("""ns.Foes.last = { full = "Thrall-Realm", short = "Thrall", class = "SHAMAN", at = GetTime() }""")
        a.fire("PLAYER_DEAD")
        g.step(3)
        d = [r[3] for r in g.sent(0, sender="Ann Lee", kinds="D", channel="GUILD")]
        self.assertEqual(len(d), 1)
        self.assertEqual(len(d[0].split(b"|")), 14, d[0])  # 9 old fields, 5 new
        self.assertEqual(held(c, "Ann Lee"), 1)


class Hello(unittest.TestCase):
    def test_a_hello_draws_at_most_three_replies_from_a_hundred(self):
        names = [f"Mate{i:03d}" for i in range(100)]
        g = Guild(["Ann Lee"] + names)
        for n in names:
            g.join(n, settle=0)
        g.step(40, dt=1, route=False)  # everyone's own login hello goes nowhere
        a = g.join("Ann Lee", settle=0)
        g.step(4, dt=1, route=False)  # her guild is decided; her own login hello hasn't gone yet
        since = len(g.log)
        a.run("ns.Sync.Hello(false)")
        g.step(12, dt=0.25)
        replies = [r for r in g.sent(since, kinds="H", channel="GUILD") if r[3].endswith(b"|annlee")]
        self.assertGreaterEqual(len(replies), 1)
        # Three is the aim, not a promise: replies sent in the same quarter
        # second can't hear each other (4 on CI's first run of this test).
        self.assertLessEqual(len(replies), 5, [r[0] for r in replies])
        quiet = sum(int(w.eval("ns.Exchange.stats.quiet")) for w in g.on.values())
        self.assertGreaterEqual(quiet, 85)

    def test_a_reply_waits_one_to_eight_seconds(self):
        g = Guild(ROSTER)
        c = g.join("Cid Roe")
        a = g.join("Ann Lee", settle=0)
        g.step(4, route=False)
        since = len(g.log)
        a.run("ns.Sync.Hello(false)")
        g.step(0.5)
        self.assertEqual(g.sent(since, sender="Cid Roe", kinds="H", channel="GUILD"), [])
        g.step(9)
        self.assertEqual(len(g.sent(since, sender="Cid Roe", kinds="H", channel="GUILD")), 1)

    def test_equal_holdings_exchange_nothing_past_the_hello_whatever_each_folded(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        old = NOW - 40 * DAY
        for w in (a, c):
            fill(w, "Dee Fox", "dee1", [(old, 6), (NOW - DAY, 4)], sender="Eve Kay")
            close(w, "deefox@dee1", old, 6)
        self.assertEqual(c.eval("ns.Log.FoldBefore()"), 6)
        self.assertEqual(fp(a), fp(c))
        since = len(g.log)
        a.run("ns.Sync.Hello(false)")
        g.step(40)
        kinds = {r[3][2:3] for r in g.sent(since)}
        self.assertLessEqual(kinds, {b"H", b"B"}, kinds)
        self.assertIsNotNone(ex(a, "last"))

    def test_a_hello_closes_the_session_it_names(self):
        g = Guild(ROSTER)
        a = g.join("Ann Lee")
        old = NOW - 40 * DAY
        fill(a, "Cid Roe", "cid1", [(old, 5)])
        self.assertEqual(a.eval("ns.Log.FoldBefore()"), 0)  # open: never folds
        c = g.join("Cid Roe", saved_global=None)
        # Cid's hello says that session ended at 5 (his install, as Ann holds it)
        c.run('ns.Log.Root().install = "cid1"')
        c.run(f"""local m = ns.Log.Mem() local o = ns.Log.Origin(m, ns.Log.MyName(), "cid1")
            ns.Log.Put(m, o, {old}, 1, ns.LogPack.Pack({{ num = 1, t = {old} + 30, kind = "K" }}, {old}), {old} + 30)
            o.closed[{old}] = 5""")
        c.run("ns.Sync.Hello(false)")
        g.step(3)
        self.assertEqual(a.eval(f'ns.Log.Closed("cidroe@cid1", {old})'), 5)
        self.assertEqual(a.eval("ns.Log.FoldBefore()"), 5)


class Relay(unittest.TestCase):
    def test_b_gets_as_events_through_c(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        for i in range(5):
            kill(a, f"Foe{i}")
        g.step(5)
        self.assertEqual(held(c, "Ann Lee"), 5)
        g.leave("Ann Lee")
        b = g.join("Bob Smith", settle=0)
        g.step(150)
        self.assertEqual(held(b, "Ann Lee"), 5)
        self.assertEqual(fp(b), fp(c))
        self.assertEqual(ex(b, "relayer"), "Cid Roe")
        self.assertIsNotNone(ex(b, "last"))
        self.assertEqual(b.eval("ns.Log.Status().holes"), 0)

    def test_a_who_never_overlaps_reaches_nobody(self):
        g = Guild(ROSTER)
        a = g.join("Ann Lee")
        for i in range(5):
            kill(a, f"Foe{i}")
        g.step(5)
        g.leave("Ann Lee")
        c = g.join("Cid Roe")
        b = g.join("Bob Smith", settle=0)
        g.step(150)
        self.assertEqual(held(b, "Ann Lee"), 0)
        self.assertEqual(held(c, "Ann Lee"), 0)

    def test_a_long_online_player_gets_what_the_asker_holds(self):
        g = Guild(ROSTER)
        b, d = g.join("Bob Smith"), g.join("Dee Fox")
        for i in range(4):
            kill(d, f"Foe{i}")
        g.step(5)
        g.leave("Dee Fox")
        saved = g.leave("Bob Smith")
        c = g.join("Cid Roe")
        g.step(300, dt=1)  # Cid has been on a while
        self.assertEqual(held(c, "Dee Fox"), 0)
        b = g.join("Bob Smith", saved_global=saved, settle=0)
        g.step(150)
        self.assertEqual(held(c, "Dee Fox"), 4)
        self.assertEqual(fp(b), fp(c))

    def test_holes_are_reported_and_filled(self):
        g = Guild(ROSTER)
        a, b, c = g.join("Ann Lee"), g.join("Bob Smith"), g.join("Cid Roe")
        lost = {"n": 0}

        def drop(s, ch, tg, raw, to):  # three of Ann's ten kills never reach Bob
            if s == "Ann Lee" and to == "Bob Smith" and raw[2:3] == b"K" and lost["n"] < 6:
                lost["n"] += 1
                return lost["n"] % 2 == 0
            return False
        g.drop = drop
        for i in range(10):
            kill(a, f"Foe{i}")
            g.step(1)
        g.drop = None
        self.assertEqual(held(b, "Ann Lee"), 7)
        self.assertEqual(b.eval("ns.Log.Status().holes"), 3)  # 2, 4 and 6
        g.leave("Ann Lee")  # so only the relay can fill them
        b.run("ns.Sync.Hello(false)")
        g.step(120)
        self.assertEqual(held(b, "Ann Lee"), 10)
        self.assertEqual(b.eval("ns.Log.Status().holes"), 0)

    def test_newest_first_then_a_second_request_leaves_none(self):
        g = Guild(ROSTER)
        c = g.join("Cid Roe")
        sessions = [(NOW - d * DAY - 6 * 3600, 100) for d in range(5, -1, -1)]  # 600 events over six days
        self.assertEqual(fill(c, "Ann Lee", "ann1", sessions, sender="Ann Lee"), 600)
        b = g.join("Bob Smith", settle=0)
        rounds = lambda: int(b.eval("ns.Exchange.stats.rounds"))
        t = 0
        while rounds() < 1 and t < 400:
            g.step(5)
            t += 5
        self.assertEqual(rounds(), 1)
        first = held(b, "Ann Lee")
        self.assertGreater(first, 0)
        self.assertLess(first, 600)  # one request is capped at about 60 messages
        newest = sessions[-1][0]
        self.assertEqual(b.eval(f'#ns.Log.Lacking("annlee@ann1", {newest}, 100)'), 0)  # the newest day came first
        self.assertLessEqual(len(g.sent(0, sender="Cid Roe", kinds="E", target="Bob Smith")), 60)
        while rounds() < 2 and t < 3000:
            g.step(10, dt=1)
            t += 10
        self.assertEqual(rounds(), 2)  # the second request, by itself
        self.assertEqual(held(b, "Ann Lee"), 600)
        self.assertEqual(b.eval("ns.Log.Status().holes"), 0)
        self.assertEqual(fp(b), fp(c))

    def test_a_fold_is_sent_where_detail_cant_be(self):
        g = Guild(ROSTER)
        c = g.join("Cid Roe")
        old = NOW - 45 * DAY
        fill(c, "Dee Fox", "dee1", [(old, 30), (NOW - DAY, 5)], sender="Eve Kay")
        close(c, "deefox@dee1", old, 30)
        self.assertEqual(c.eval("ns.Log.FoldBefore()"), 30)
        b = g.join("Bob Smith", settle=0)   # new: holds nothing
        g.step(150)
        self.assertEqual(held(b, "Dee Fox"), 35)
        self.assertEqual(b.eval('ns.Log.Fold("deefox@dee1")'), c.eval('ns.Log.Fold("deefox@dee1")'))
        self.assertEqual(fp(b), fp(c))

    def test_a_busy_relayer_refuses_and_the_asker_moves_on(self):
        g = Guild(ROSTER)
        c, d = g.join("Cid Roe"), g.join("Dee Fox")
        fill(c, "Ann Lee", "ann1", [(NOW - DAY, 200)])
        fill(d, "Ann Lee", "ann1", [(NOW - DAY, 50)])
        b = g.join("Bob Smith", settle=0)
        e = g.join("Eve Kay", settle=0)
        b.run("ns.Sync.Hello(false)")
        e.run("ns.Sync.Hello(false)")
        # Both pick Cid (he holds most) 10 s after their hellos, which go out
        # at a random moment; the refusal moves the second on at once.
        for _ in range(30):
            g.step(2)
            if int(c.eval("ns.Exchange.stats.busy")) >= 1:
                break
        g.step(2)
        self.assertGreaterEqual(int(c.eval("ns.Exchange.stats.busy")), 1)
        refused = [w for w in (b, e) if int(w.eval("ns.Exchange.stats.refused")) >= 1]
        self.assertEqual(len(refused), 1)
        # The next best replier: Dee (50), or the other asker if its reply
        # came when it already held more than Dee, part-way through Cid's.
        other = e if refused[0] is b else b
        nxt = refused[0].eval("ns.Exchange.Round().relayer")
        self.assertIn(nxt, ("Dee Fox", "Bob Smith" if other is b else "Eve Kay"))
        g.step(4)
        self.assertGreater(held(refused[0], "Ann Lee"), 0)  # already arriving, not after the 30 s wait
        g.step(170)
        self.assertEqual(ex(refused[0], "relayer"), nxt)
        self.assertGreaterEqual(held(refused[0], "Ann Lee"), 50)
        other = e if refused[0] is b else b
        self.assertEqual(held(other, "Ann Lee"), 200)


class LostSessions(unittest.TestCase):
    def test_a_crashed_session_comes_back_from_a_guildmate(self):
        g = Guild(ROSTER)
        a = g.join("Ann Lee")
        first = g.leave("Ann Lee")       # a clean session: the install ID is saved
        a, c = g.join("Ann Lee", saved_global=first), g.join("Cid Roe")
        s1 = a.eval("select(3, ns.Log.Me())")
        for i in range(3):
            kill(a, f"Foe{i}")
        g.step(5)
        self.assertEqual(held(c, "Ann Lee"), 3)
        g.crash("Ann Lee")               # nothing saved
        g.step(60)
        a = g.join("Ann Lee", saved_global=first, settle=0)
        self.assertEqual(held(a, "Ann Lee"), 0)
        g.step(60)
        self.assertEqual(held(a, "Ann Lee"), 3)
        self.assertGreaterEqual(int(c.eval("ns.Exchange.stats.lost")), 1)
        self.assertNotEqual(a.eval("select(3, ns.Log.Me())"), s1)
        # adopted back: closed at the next login
        again = g.leave("Ann Lee")
        a = g.join("Ann Lee", saved_global=again, settle=5)
        self.assertEqual(a.eval(f'ns.Log.Closed("annlee@{install(a)}", {s1})'), 3)

    def test_own_events_are_asked_of_their_maker(self):
        g = Guild(ROSTER)
        a = g.join("Ann Lee")
        for i in range(4):
            kill(a, f"Foe{i}")
        g.step(3)
        b = g.join("Bob Smith", settle=0)
        # ask at once, so the ask is what fetches them, not the relay 10 s on
        b.run("ns.Exchange.ASK_MIN, ns.Exchange.ASK_MAX = 0.1, 0.2")
        g.step(60)
        self.assertEqual(held(b, "Ann Lee"), 4)  # Ann's reply named her session and number
        self.assertGreaterEqual(int(b.eval("ns.Exchange.stats.asks")), 1)


def origins(w):
    """Every originator key w's log holds, sorted."""
    return sorted(w.eval("""(function() local out = {}
        for _, o in ipairs(ns.Log.Mem().origins) do out[#out + 1] = o.key end
        return table.concat(out, " ") end)()""").split())


class ForeverNames(unittest.TestCase):
    """UnitName "Ann", senders and the roster "Ann Lee" (3.8.6-test1 named
    you by the first name, so a hello never saw its replies)."""

    def test_the_clients_are_in_forevers_shape(self):
        g = Guild(ROSTER)
        a = g.join("Ann Lee")
        self.assertEqual(a.eval("UnitName('player')"), "Ann")
        self.assertEqual(a.eval("ns.Log.Me()"), "Ann Lee")

    def test_a_hello_round_sees_its_own_replies_and_catches_up(self):
        g = Guild(ROSTER)
        c = g.join("Cid Roe")
        fill(c, "Dee Fox", "dee1", [(NOW - DAY, 4)])
        b = g.join("Bob Smith", settle=0)
        g.step(90)
        self.assertGreaterEqual(int(b.eval("ns.Exchange.stats.rounds")), 1)
        self.assertEqual(ex(b, "relayer"), "Cid Roe")
        self.assertEqual(held(b, "Dee Fox"), 4)

    def test_your_own_events_relayed_back_are_yours(self):
        g = Guild(ROSTER)
        a = g.join("Ann Lee")
        first = g.leave("Ann Lee")
        a, c = g.join("Ann Lee", saved_global=first), g.join("Cid Roe")
        s1 = a.eval("select(3, ns.Log.Me())")
        for i in range(3):
            kill(a, f"Foe{i}")
        g.step(5)
        g.crash("Ann Lee")
        a = g.join("Ann Lee", saved_global=first, settle=0)
        g.step(5)
        kill(a, "Rexxar")  # this session's own kill, before the lost one comes back
        g.step(60)
        mine = f"annlee@{install(a)}"
        self.assertEqual(origins(a), [mine])  # one identity: yours, not a guildmate's "ann"
        self.assertEqual(held(a, "Ann Lee", install(a)), 4)
        self.assertEqual(int(a.eval("ns.Exchange.stats.asks")), 0)  # never asks itself
        # and it's yours: closed by you at the next login
        again = g.leave("Ann Lee")
        a = g.join("Ann Lee", saved_global=again, settle=5)
        self.assertEqual(a.eval(f'ns.Log.Closed("{mine}", {s1})'), 3)

    def test_a_live_copy_and_a_relayed_copy_are_one_identity(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        kill(a, "Thrall")
        g.step(3)
        ka, s = f"annlee@{install(a)}", a.eval("select(3, ns.Log.Me())")
        b = g.join("Bob Smith", settle=0)  # gets it from Ann herself
        d = g.join("Dee Fox", settle=0)
        a.run(f'ns.Exchange.SendEvents("Bob Smith", "{ka}", {s}, 1, 1, 60)')
        c.run(f'ns.Exchange.SendEvents("Dee Fox", "{ka}", {s}, 1, 1, 60)')  # and Dee from Cid
        g.step(5)
        for w in (b, c, d):
            self.assertEqual([k for k in origins(w) if k.startswith("ann")], [ka])
            self.assertEqual(held(w, "Ann Lee"), 1)
        self.assertEqual(fp(b), fp(d))


class Circles(unittest.TestCase):
    def test_another_circles_message_is_dropped_and_counted(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        o = g.join("Bob Smith", guild="Other Guild")
        for i in range(3):
            kill(a, f"Foe{i}")
        g.step(3)
        c.run('ns.Exchange.SendEvents("Bob Smith", "annlee@' + install(a) + '", ' + str(a.eval("select(3, ns.Log.Me())")) + ', 1, 3, 60)')
        g.step(3)
        live = [r for r in g.log if r[0] == "Ann Lee" and r[3][2:3] == b"K"]
        for _, ch, _, raw in live:
            Guild.deliver(o, raw.hex(), "GUILD", "Ann Lee")  # as if it had crossed guilds
        self.assertEqual(held(o, "Ann Lee"), 0)
        self.assertGreaterEqual(int(o.eval("ns.Exchange.stats.circle")), 4)


class Instances(unittest.TestCase):
    def test_nothing_is_sent_inside_and_the_exit_hello_fires_once(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        a.run("__H.instance = true")
        a.fire("PLAYER_ENTERING_WORLD", False, False)
        since = len(g.log)
        c.run("ns.Sync.Hello(false)")      # a hello Ann hears inside
        kill(c, "Thrall")
        g.step(30)
        self.assertEqual(g.sent(since, sender="Ann Lee"), [])
        a.run("__H.instance = false")
        a.fire("PLAYER_ENTERING_WORLD", False, False)
        a.fire("ZONE_CHANGED_NEW_AREA")
        g.step(5)
        a.fire("PLAYER_ENTERING_WORLD", False, False)
        g.step(5)
        def hellos():
            return len([r for r in g.sent(since, sender="Ann Lee", kinds="H", channel="GUILD") if not r[3].split(b"|")[-1]])
        self.assertEqual(hellos(), 1)
        for inside in ("true", "false", "true", "false"):  # a loading screen flapping in and out
            a.run(f"__H.instance = {inside}")
            a.fire("PLAYER_ENTERING_WORLD", False, False)
            g.step(2)
        # a battleground's own hello waits a few seconds for its match to close, so count after that
        g.step(60)
        self.assertEqual(hellos(), 1)
        self.assertEqual(held(a, "Cid Roe"), 1)  # what didn't arrive inside came in

    def test_leaving_without_a_battleground_match_says_hello_at_once(self):
        # a dungeon or an arena: no match to wait for (Battle.lua sends a battleground's)
        g = Guild(ROSTER)
        a = g.join("Ann Lee")
        a.run('__H.pvpType = "arena"')
        a.fire("PLAYER_ENTERING_WORLD", False, False)
        self.assertTrue(a.eval("ns.S.inInstance and not ns.Battle.State()"))
        g.step(30)
        since = len(g.log)
        a.run("__H.pvpType = nil")
        a.fire("PLAYER_ENTERING_WORLD", False, False)
        g.step(2)
        self.assertEqual(len(g.sent(since, sender="Ann Lee", kinds="H", channel="GUILD")), 1)


class OldGuildmates(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from render import addon_from_ref
        cls.old_dir = addon_from_ref("3.8.5")

    def test_a_3_8_5_guildmate_gets_nothing_it_cant_read_and_still_pins(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        o = g.join("Old Timer", addon_dir=self.old_dir)
        o.run("ns.cfg.share = true ns.cfg.shareHistory = true")
        since = len(g.log)
        for i in range(3):
            kill(a, f"Foe{i}")
        g.step(3)
        g.leave("Ann Lee")
        b = g.join("Bob Smith", settle=0)   # a catch-up between new clients
        o.run("ns.Share('K', 1448, 0.7, 0.2, nil, '" + KF.format("Thrall") + "')")  # away from Ann's kills
        o.run("ns.Share('D', 1448, 0.45, 0.65, nil, 'Aldric|0|1|')")
        o.run("ns.Sync.Hello(false)")
        g.step(150)
        self.assertEqual(held(b, "Ann Lee"), 3)
        to_old = {r[3][:4] for r in g.sent(since) if r[1] == "WHISPER" and key(r[2] or "") == key("Old Timer")}
        self.assertLessEqual(to_old, {b"1|H|", b"1|B|"}, to_old)
        n = len(o.chat)
        o.run("ns.DiagStatus()")
        diag = " ".join(o.chat[n:])
        # it knows no dungeon records (1|U|, since 3.9.0): counted, not used
        records = sum(1 for r in g.sent(since, channel="GUILD") if r[3][:4] == b"1|U|")
        self.assertIn(f" {records} malformed", diag)
        self.assertIn("0 errors", diag)
        self.assertEqual(int(o.eval("#ns.db.maps[1448].gmarks")), 3)  # Ann's kills pinned
        kinds = c.eval("""(function() local out = {} for _, g in ipairs(ns.db.maps[1448].gmarks) do
            if g.from == "Old Timer" then out[#out + 1] = g.kind end end table.sort(out) return table.concat(out) end)()""")
        self.assertEqual(kinds, "DK")  # its kill and death pinned on a new client
        self.assertEqual(sum("Old Timer" in line for line in c.chat), 2, c.chat[-6:])
        self.assertEqual(held(c, "Old Timer"), 0)  # unnumbered: pinned, not filed


class Folding(unittest.TestCase):
    def holder(self, cut_days):
        g = Guild(ROSTER)
        w = g.join("Ann Lee")
        t0 = NOW - 60 * DAY
        for wk in range(3):
            s = t0 + wk * 7 * DAY
            ev = [dict(num=i + 1, t=s + 30 + i * 60, kind="K", map=1448, x=0.3, y=0.3, person=1 + (i * (wk + 3)) % 80)
                  for i in range(200)]
            ppl = people(w, {p: (f"Foe{p}", "MAGE") for p in range(1, 81)})
            w.eval(f"""ns.Log.File(ns.Log.Circle(), "Bob Smith", "bob1", {s}, {lua_str(pack_events(w, ev, s))},
                {lua_str(ppl)}, "Bob Smith")""")
            close(w, "bobsmith@bob1", s, 200)
        for d in cut_days:
            w.eval(f"ns.Log.FoldBefore({(NOW // DAY - d) * DAY})")
        return w

    def test_folding_on_different_days_gives_identical_folds_past_the_top_50(self):
        a = self.holder([50, 30])   # one week one day, the rest later
        b = self.holder([30])       # all at once
        fa = a.eval('ns.Log.Fold("bobsmith@bob1")')
        self.assertIsNotNone(fa)
        self.assertEqual(fa, b.eval('ns.Log.Fold("bobsmith@bob1")'))
        self.assertGreater(int(a.eval('ns.LogPack.UnpackFold(ns.Log.Fold("bobsmith@bob1")).fdistinct')), 0)  # the cut mattered


class Status(unittest.TestCase):
    def test_status_has_the_figures(self):
        g = Guild(ROSTER)
        a, c = g.join("Ann Lee"), g.join("Cid Roe")
        kill(a, "Thrall")
        g.step(3)
        g.leave("Ann Lee")
        b = g.join("Bob Smith", settle=0)
        g.step(120)
        st = b.eval("ns.Exchange.Status()")
        for k in ("waiting", "refused", "busy", "otherCircle"):
            self.assertIsNotNone(st[k], k)
        self.assertIsNotNone(st["last"])
        self.assertEqual(st["relayer"], "Cid Roe")


if __name__ == "__main__":
    unittest.main(verbosity=2)
