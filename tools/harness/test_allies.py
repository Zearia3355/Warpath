#!/usr/bin/env python3
"""Allies (docs/design/allies.md, steps 3 and 4: Allies.lua, AlliesSync.lua,
ChronAllies.lua): two or three real clients, each the addon under Lua 5.1,
their whispers and guild messages carried between them as in
test_sync_exchange.py. Whispers to non-guildmates have never been tried in
the game, so much of this is about failing quietly.

    python tools/harness/test_allies.py
    WARPATH_SEED=7 python tools/harness/test_allies.py Pairing
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_sync_exchange import Guild, key, held, kill, lua_str, HEX, KF  # noqa: E402
from test_log import save_global  # noqa: E402

ANN, ROW, CID, FEN = "Ann Lee", "Rowena Ashby", "Cid Roe", "Fennick Ashby"


def net(*names, guilds=None):
    """A Guild (the router) and one client per name, each in its own guild
    unless guilds says otherwise (None: no guild)."""
    g = Guild([n for n in names])
    out = []
    gn = {n: (guilds or {}).get(n, "Guild of " + n) for n in names}
    for n in names:
        # each client's roster is its own guild's: an ally elsewhere isn't on it
        g.roster = [m for m in names if gn[m] == gn[n] and gn[n]] or [n]
        out.append(g.join(n, guild=gn[n]))
    return g, out


def entry(w, name, field="st"):
    return w.eval(f"(function() local p = ns.Allies.Find({lua_str(name)}) return p and p.{field} end)()")


def pair(g, a, b, an=ANN, bn=ROW):
    a.run(f"ns.Allies.Add({lua_str(bn)})")
    g.step(3)
    b.run(f"ns.Allies.Accept(ns.Allies.Find({lua_str(an)}))")
    g.step(6)


def akill(w, victim, x=0.4, y=0.6, kind="K"):
    """A kill (or PvP death) as Record.lua sends it: minted, shared with the
    guild with its identity, then to allies (AlliesSync.LiveShare)."""
    if kind == "K":
        w.run(f"""local s, n = ns.Log.Mint("K", {{ map = 1448, x = {x}, y = {y}, lv = 60,
                person = {{ name = {lua_str(victim)}, class = "MAGE", guild = "Blood Oath" }} }})
            local f = "{KF.format(victim)}"
            ns.Share("K", 1448, {x}, {y}, nil, f .. ns.Exchange.LiveFields(s, n))
            ns.AlliesSync.LiveShare("K", 1448, {x}, {y}, f, s, n)""")
    else:
        w.run(f"""local s, n = ns.Log.Mint("D", {{ map = 1448, x = {x}, y = {y}, lv = 60, pvp = true, streak = 0,
                person = {{ name = {lua_str(victim)}, class = "MAGE" }} }})
            local f = "{victim}|0|1|"
            ns.Share("D", 1448, {x}, {y}, nil, f .. ns.Exchange.LiveFields(s, n))
            ns.AlliesSync.LiveShare("D", 1448, {x}, {y}, f, s, n)""")


def mine(w, name):
    """Events w's own circle (allies:<faction>) holds of an originator, by name."""
    return int(w.eval(f"""(function() local c = ns.Log.InAllies(ns.Log.Mem) local n = 0
        if not c then return 0 end
        for _, o in ipairs(c.origins) do if o.norm == {lua_str(key(name))} then
            for _, r in pairs(o.sess) do for _ in pairs(r) do n = n + 1 end end
            for _, top in pairs(o.foldTo) do n = n + top end end end
        return n end)()"""))


def wild(w, n=1):
    for _ in range(n):
        w.run("""ns.Log.Mint("W", { map = 1429, x = 0.3, y = 0.5, lv = 12, how = "beast", cause = "Kobold Tunneler",
            ckind = "Humanoid", place = "Fargodeep Mine" })""")


def gmarks(w, mapid=1448):
    return int(w.eval(f"#(ns.db.maps[{mapid}] and ns.db.maps[{mapid}].gmarks or {{}})"))


def whispers(g, since=0, sender=None, target=None):
    return [r for r in g.sent(since, sender=sender, channel="WHISPER", target=target)]


class Pairing(unittest.TestCase):
    def test_ask_accept_one_key_and_one_line(self):
        g, (a, b) = net(ANN, ROW)
        a.run(f"ns.Dispatch('ally {ROW}')")
        g.step(3)
        self.assertEqual(entry(a, ROW), "asked")
        self.assertEqual(entry(b, ANN), "req")
        self.assertEqual(sum("asks to be your ally" in l for l in b.chat), 1)
        b.run(f"ns.Allies.Accept(ns.Allies.Find('{ANN}'))")
        g.step(6)
        self.assertEqual((entry(a, ROW), entry(b, ANN)), ("ok", "ok"))
        self.assertEqual(entry(a, ROW, "key"), entry(b, ANN, "key"))
        self.assertIsNotNone(entry(a, ROW, "key"))
        self.assertIsNone(a.H.errors)
        self.assertIsNone(b.H.errors)

    def test_both_adding_each_other_is_accepted_at_once(self):
        g, (a, b) = net(ANN, ROW)
        a.run(f"ns.Allies.Add('{ROW}')")
        b.run(f"ns.Allies.Add('{ANN}')")
        g.step(8)
        self.assertEqual((entry(a, ROW), entry(b, ANN)), ("ok", "ok"))
        self.assertEqual(entry(a, ROW, "key"), entry(b, ANN, "key"), "both sent a key: both keep the smaller")

    def test_declining_is_silent_and_one_request_a_session(self):
        g, (a, b) = net(ANN, ROW)
        a.run(f"ns.Allies.Add('{ROW}')")
        g.step(3)
        since = len(g.log)
        b.run(f"ns.Allies.Decline(ns.Allies.Find('{ANN}'))")
        g.step(5)
        self.assertEqual(whispers(g, since, sender=ROW), [], "nothing goes back")
        self.assertEqual(entry(a, ROW), "asked", "no answer yet, as if they don't run Warpath")
        self.assertIsNone(entry(b, ANN))
        # asked again the same session: not shown
        Guild.deliver(b, "1|J|R|3.8.7|MAGE|60".encode().hex(), "WHISPER", ANN)
        self.assertIsNone(entry(b, ANN))
        # and not sent
        a.run(f"ns.Allies.Remove(ns.Allies.Find('{ROW}')) ns.Allies.Add('{ROW}')")
        g.step(3)
        self.assertIsNone(entry(b, ANN))
        self.assertEqual(len([r for r in whispers(g, since, sender=ANN) if r[3].startswith(b"1|J|R")]), 0)

    def test_the_switch_refuses_requests(self):
        g, (a, b) = net(ANN, ROW)
        b.run("ns.cfg.allyAsk = false")
        a.run(f"ns.Allies.Add('{ROW}')")
        g.step(3)
        self.assertIsNone(entry(b, ANN))
        self.assertFalse(any("asks to be" in l for l in b.chat))

    def test_by_target_and_the_popup_prefilled(self):
        g, (a, b) = net(ANN, ROW)
        a.run(f"""__H.units = {{ target = {{ name = '{ROW}' }} }}
            UnitExists = function(u) return u == 'player' or u == 'target' end
            UnitIsPlayer = function(u) return u == 'player' or u == 'target' end
            UnitFactionGroup = function(u) return 'Horde', 'Horde' end""")
        a.run("ns.Dispatch('ally')")
        g.step(3)
        self.assertEqual(entry(a, ROW), "asked")
        a.run("ns.Allies.AskName()")
        self.assertEqual(a.eval("__H.popups[#__H.popups].which"), "WARPATH_ALLY_NAME")
        a.run("""local box = { t = '' } function box:SetText(t) self.t = t end function box:HighlightText() end
            StaticPopupDialogs.WARPATH_ALLY_NAME.OnShow({ editBox = box }) __H.box = box.t""")
        self.assertEqual(a.eval("__H.box"), ROW)

    def test_the_request_line_waits_out_combat(self):
        g, (a, b) = net(ANN, ROW)
        b.run("__H.combat = true")
        a.run(f"ns.Allies.Add('{ROW}')")
        g.step(3)
        self.assertFalse(any("asks to be" in l for l in b.chat))
        b.run("__H.combat = false")
        g.step(3)
        self.assertEqual(sum("asks to be" in l for l in b.chat), 1)

    def test_limits(self):
        names = [f"Asker {chr(65 + i)}x" for i in range(12)]
        g = Guild([ROW] + names)
        b = g.join(ROW, guild="Blue")
        for n in names:
            Guild.deliver(b, "1|J|R|3.8.7|MAGE|60".encode().hex(), "WHISPER", n)
        self.assertEqual(int(b.eval("#ns.Allies.List()")), 10, "at most ten waiting")
        b.run("for _, p in ipairs(ns.Allies.List()) do ns.Allies.Accept(p) end")
        for i in range(25):
            b.run(f"ns.Allies.Add('Added {chr(65 + i)}one')")
        self.assertEqual(int(b.eval("#ns.Allies.List()")), 30, "at most thirty allies, asked included")
        self.assertIsNone(b.H.errors)

    def test_lost_key_re_pairs(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        # a restored backup on Rowena's side: another key for the same pair
        b.run(f"ns.Allies.Find('{ANN}').key = 'restoredBackupKeyX' ns.Allies.Reset()")
        a.run("ns.Allies.Reset()")
        a.run("ns.Allies.GreetAll()")
        b.run("ns.Allies.GreetAll()")
        g.step(15)
        self.assertEqual(entry(a, ROW, "key"), entry(b, ANN, "key"))
        self.assertNotEqual(entry(b, ANN, "key"), "restoredBackupKeyX")
        self.assertEqual((entry(a, ROW), entry(b, ANN)), ("ok", "ok"))
        n = len(whispers(g))
        g.step(30)
        self.assertEqual(len(whispers(g)), n, "and then quiet: no loop")

    def test_another_character_proves_itself_with_the_key(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        path = g.leave(ROW, "alt")
        f = g.join(FEN, saved_global=str(path), guild=None, settle=30)
        g.step(15)
        self.assertEqual(a.eval(f"ns.Allies.Find('{FEN}') == ns.Allies.Find('{ROW}')"), True)
        self.assertTrue(a.eval(f"ns.Allies.Known('{FEN}')"))
        self.assertIsNone(f.H.errors)

    def test_nobody_can_accept_their_own_request(self):
        g, (a, b) = net(ANN, ROW)
        Guild.deliver(b, "1|J|R|3.8.7|MAGE|60".encode().hex(), "WHISPER", ANN)
        since = len(g.log)
        Guild.deliver(b, "1|J|A|AAAABBBBCCCCDDDD|3.8.7|MAGE|60".encode().hex(), "WHISPER", ANN)
        g.step(6)
        self.assertEqual(entry(b, ANN), "req", "still waiting for your answer")
        self.assertIsNone(entry(b, ANN, "key"))
        self.assertEqual(whispers(g, since, sender=ROW), [], "and nothing went to them")

    def test_declined_stays_declined_after_a_login(self):
        g, (a, b) = net(ANN, ROW)
        ask = "1|J|R|3.8.7|MAGE|60".encode().hex()
        Guild.deliver(b, ask, "WHISPER", ANN)
        b.run(f"ns.Allies.Decline(ns.Allies.Find('{ANN}')) ns.Allies.Reset()")  # Reset: the next session
        Guild.deliver(b, ask, "WHISPER", ANN)
        self.assertIsNone(entry(b, ANN))
        b.run(f"ns.Allies.Add('{ANN}')")  # your own change of mind
        Guild.deliver(b, ask, "WHISPER", ANN)
        self.assertEqual(entry(b, ANN), "ok")

    def test_an_unanswered_request_stops_after_two_weeks(self):
        g, (a, b) = net(ANN, ROW)
        a.run(f"ns.Allies.Add('{ROW}')")
        g.step(3)
        for days, n in ((1, 1), (20, 0)):
            a.run(f"ns.Allies.Find('{ROW}').at = time() - {days} * 86400 ns.Allies.Reset()")
            since = len(g.log)
            a.run("ns.Allies.GreetAll()")
            g.step(3)
            self.assertEqual(len([r for r in whispers(g, since, sender=ANN) if r[3].startswith(b"1|J|R")]), n)

    def test_two_characters_of_one_player_added_apart_are_one_ally(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        k = entry(a, ROW, "key")
        a.run(f"ns.Allies.Add('{FEN}')")
        Guild.deliver(a, f"1|J|A|{k}|3.8.7|MAGE|41".encode().hex(), "WHISPER", FEN)
        self.assertEqual(int(a.eval("#ns.Allies.List()")), 1)
        self.assertEqual(a.eval(f"ns.Allies.Find('{FEN}') == ns.Allies.Find('{ROW}')"), True)

    def test_an_ally_cant_claim_your_install_or_anothers(self):
        g, (a, b, c) = net(ANN, ROW, CID)
        pair(g, a, b)
        pair(g, a, c, bn=CID)
        mineI = a.eval("ns.Log.Root().install")
        cidI = c.eval("ns.Log.Root().install")
        proof = a.eval(f"ns.Allies.Proof(ns.Allies.Find('{ROW}').key, '{ROW}')")
        for claim in (mineI, cidI):
            Guild.deliver(a, f"1|J|g|{proof}|3.8.7|MAGE|60|0|{claim}".encode().hex(), "WHISPER", ROW)
            self.assertFalse(a.eval(f"ns.Allies.Find('{ROW}').inst['{claim}'] == true"), claim)
        # nor send under your name or another ally's from their own install
        own = b.eval("ns.Log.Root().install")
        for name in (ANN, CID):
            self.assertFalse(a.eval(f"ns.AlliesSync.Theirs(ns.Allies.Find('{ROW}'), '{name}', '{own}')"), name)
        self.assertTrue(a.eval(f"ns.AlliesSync.Theirs(ns.Allies.Find('{ROW}'), '{ROW}', '{own}')"))

    def test_a_stranger_gets_nothing(self):
        g, (a, b, c) = net(ANN, ROW, CID)
        pair(g, a, b)
        since = len(g.log)
        # the proof Rowena sends, replayed under another name
        proof = a.eval(f"ns.Allies.Proof(ns.Allies.Find('{ROW}').key, '{ROW}')")
        have = a.eval("ns.Wire.Encode(ns.Log.PackHave({}))")
        for msg in (f"1|J|G|{proof}|3.8.7|MAGE|60|0|abc", "1|J|G|XXXXXXXXXX|3.8.7|MAGE|60|0|abc", "1|J|A|abcdefghijklmnop|3|MAGE|60",
                    f"1|W|{proof}|O|abc", "1|J|Z|x", f"1|W|{proof}|V|01|01|{have}"):
            Guild.deliver(a, msg.encode().hex(), "WHISPER", CID)
        g.step(5)
        self.assertEqual(whispers(g, since, sender=ANN, target=CID), [])
        self.assertIsNone(entry(a, CID))
        self.assertGreaterEqual(int(a.eval("ns.Allies.stats.strangers + ns.Allies.stats.dropped")), 4)

    def test_hostile_text_is_dropped(self):
        g, (a, b) = net(ANN, ROW)
        for msg in ("1|J|R|" + "x" * 60 + "|MAGE|60", "1|J|R|3|MAGE|60" + "|x" * 20):
            Guild.deliver(a, msg.encode().hex(), "WHISPER", ROW)
        Guild.deliver(a, "1|J|R|3|MAGE|60".encode().hex(), "WHISPER", "Evil|cff00ff00Name")
        Guild.deliver(a, "1|J|R|3|MAGE|60".encode().hex(), "WHISPER", "Too Many Words Here")
        self.assertEqual(int(a.eval("#ns.Allies.List()")), 0)
        self.assertFalse(any("|cff00ff00" in l for l in a.chat))

    def test_removed_ally_gets_nothing_more(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        a.run(f"ns.Allies.Remove(ns.Allies.Find('{ROW}'))")
        since = len(g.log)
        b.run("ns.Allies.Reset() ns.Allies.GreetAll()")
        g.step(10)
        akill(a, "Thrall")
        g.step(5)
        self.assertEqual(whispers(g, since, sender=ANN, target=ROW), [])
        self.assertIsNone(entry(a, ROW))
        self.assertEqual(mine(b, ANN), 0)


class Exchange(unittest.TestCase):
    def test_each_gets_the_others_whole_record(self):
        g, (a, b) = net(ANN, ROW)
        for i in range(4):
            akill(a, f"Foe{i}")
        wild(a, 2)
        akill(b, "Thrall")
        akill(b, "Garona", kind="D")
        g.step(3)
        pair(g, a, b)
        g.step(40)
        self.assertEqual(mine(b, ANN), 6, "kills and deaths to the wilds")
        self.assertEqual(mine(a, ROW), 2)
        n = len(g.log)
        g.step(30)
        self.assertEqual(len(g.log), n, "then quiet")
        self.assertEqual(held(b, ANN), 0, "never in the guild's circle")
        self.assertIsNone(a.H.errors)
        self.assertIsNone(b.H.errors)

    def test_a_live_kill_reaches_an_ally_pinned_and_said_once(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        g.step(10)
        akill(a, "Thrall")
        g.step(4)
        self.assertEqual(gmarks(b), 1)
        self.assertTrue(b.eval("ns.db.maps[1448].gmarks[1].al"))
        self.assertTrue(b.eval("ns.db.maps[1448].gmarks[1].ng"), "never the guild's")
        self.assertEqual(sum("scored a kill" in l for l in b.chat), 1)
        self.assertEqual(mine(b, ANN), 1)
        self.assertEqual(len(b.eval("ns.LogView.Pins(1448)") or []), 0, "the log's copy isn't pinned again")

    def test_an_ally_who_hears_the_guild_gets_no_whisper(self):
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Red", ROW: "Red"})
        pair(g, a, b)
        g.step(10)
        since = len(g.log)
        akill(a, "Thrall")
        g.step(4)
        self.assertEqual([r for r in whispers(g, since, sender=ANN) if r[3][:4] == b"1|W|"], [])
        self.assertEqual(gmarks(b), 1, "the guild's message pinned it")

    def test_several_waiting_go_as_one(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        g.step(10)
        since = len(g.log)
        a.run("ns.Wire.Hold(true)")
        akill(a, "First")
        for i in range(5):
            akill(a, f"Foe{i}", x=0.1 + i / 10)
        a.advance(1)
        a.run("ns.Wire.Hold(false)")
        g.step(6)
        ws = [r for r in whispers(g, since, sender=ANN, target=ROW) if r[3][:4] == b"1|W|"]
        self.assertLessEqual(len(ws), 3, [r[3][:24] for r in ws])
        self.assertEqual(mine(b, ANN), 6)

    def test_other_characters_only_with_the_switch(self):
        for alts, want in ((True, 2), (False, 0)):
            g, (a, b) = net(ANN, ROW)
            a.run(f"ns.cfg.allyAlts = {'true' if alts else 'false'}")
            a.run("""ns.Log.InAllies(function()
                local c, P = ns.Log.Mem(), ns.LogPack
                local o = ns.Log.Origin(c, "Ann Alt", select(2, ns.Log.Me()))
                for i = 1, 2 do ns.Log.Put(c, o, 1795300000, i, P.Pack({ num = i, t = 1795300000 + i, kind = "K", map = 1448,
                    x = 0.5, y = 0.5, lv = 60, pvp = true }, 1795300000), 1795300000 + i) end
                ns.Log.Close(o.key, 1795300000, 2) end)""")
            pair(g, a, b)
            g.step(40)
            self.assertEqual(mine(b, "Ann Alt"), want, f"alts {alts}")

    def test_nothing_crosses_guild_and_allies(self):
        g, (a, b, c) = net(ANN, ROW, CID, guilds={ANN: "Red", CID: "Red", ROW: "Blue"})
        akill(c, "Guildmate Kill")
        akill(b, "Ally Kill")
        g.step(4)
        pair(g, a, b)
        g.step(40)
        akill(c, "Later Guild Kill")
        akill(b, "Later Ally Kill")
        g.step(10)
        self.assertEqual(held(a, CID), 2, "the guild's circle has the guildmate")
        self.assertEqual(held(a, ROW), 0, "and never the ally")
        self.assertEqual(mine(a, ROW), 2, "your own circle has the ally")
        self.assertEqual(mine(b, CID), 0, "a guildmate's events never go to an ally")
        self.assertEqual(held(c, ROW) + mine(c, ROW), 0, "nor an ally's to a guildmate")
        to_b = [r for r in whispers(g, target=ROW) if r[3][:4] != b"1|J|" and r[3][:4] != b"1|W|"]
        to_b = [m for m in to_b if not m[3].startswith(b"t|")]  # test builds' probe whispers itself (WPPROBE)
        self.assertEqual(to_b, [], "nothing but J and W to an ally")
        self.assertFalse(any(r[3][:4] == b"1|H|" for r in whispers(g, target=ROW)), "never a plain hello")

    def test_an_event_in_two_circles_counts_and_pins_once(self):
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Red", ROW: "Red"})
        pair(g, a, b)
        g.step(10)
        # the live copies never reach Rowena: both circles fill by catch-up
        g.drop = lambda s, ch, tg, raw, to: raw[:4] in (b"1|K|", b"1|D|")
        for i in range(3):
            akill(a, f"Foe{i}", x=0.2 + i / 10)
        g.step(5)
        b.run("ns.AlliesSync.Reset() ns.Allies.Reset() ns.Allies.GreetAll()")
        a.run("ns.AlliesSync.Reset() ns.Allies.Reset() ns.Sync.Hello(false)")
        g.step(40)
        self.assertEqual(held(b, ANN), 3, "the guild's circle")
        self.assertEqual(mine(b, ANN), 3, "and your own")
        all_kills = b.eval("ns.LedgerCircle.Data('all').T.names['annlee'].kills")
        self.assertEqual(all_kills, 3, "All counts each once")
        self.assertEqual(gmarks(b) + len(b.eval("ns.LogView.Pins(1448)") or []), 3, "one pin each")


    def test_never_relayed(self):
        # Ann is allied with Rowena and with Cid, who aren't each other's
        g, (a, b, c) = net(ANN, ROW, CID)
        pair(g, a, b)
        pair(g, a, c, an=ANN, bn=CID)
        akill(c, "Cid's Kill")
        g.step(4)
        # Rowena misses Ann's live kill: it comes at catch-up, where Cid's mustn't
        g.drop = lambda s_, ch, tg, raw, to: to == ROW and raw[:4] == b"1|W|"
        akill(a, "Ann's Kill")
        g.step(4)
        g.drop = None
        a.run("ns.AlliesSync.Reset() ns.Allies.Reset()")
        b.run("ns.AlliesSync.Reset() ns.Allies.Reset() ns.Allies.GreetAll()")
        c.run("ns.AlliesSync.Reset() ns.Allies.Reset() ns.Allies.GreetAll()")
        g.step(60)
        self.assertEqual(mine(a, CID), 1)
        self.assertEqual(mine(b, ANN), 1)
        self.assertEqual(mine(b, CID), 0, "an ally's events go no further")
        sent = [r[3] for r in whispers(g, sender=ANN, target=ROW)]
        self.assertFalse(any(b"|E|Cid Roe|" in m or b"|F|Cid Roe|" in m for m in sent), "not even sent")

    def test_an_ally_cant_send_someone_elses_events(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        g.step(10)
        proof = b.eval(f"ns.Allies.MyProof(ns.Allies.Find('{ANN}'))")
        body = b.eval("""ns.Wire.Encode(ns.LogPack.Str('') .. ns.LogPack.Pack({ num = 1, t = 1795400100, kind = 'K', map = 1448,
            x = 0.5, y = 0.5, lv = 60, pvp = true }, 1795400000))""")
        for name, inst in ((CID, "otherinst"), (CID, "seed")):
            Guild.deliver(a, f"1|W|{proof}|E|{name}|{inst}|1795400000|0|{body}".encode().hex(), "WHISPER", ROW)
        self.assertEqual(mine(a, CID), 0)
        Guild.deliver(a, f"1|W|{proof}|E|{ROW}|{b.eval('select(2, ns.Log.Me())')}|1795400000|0|{body}".encode().hex(), "WHISPER", ROW)
        self.assertEqual(mine(a, ROW), 1, "their own is filed")

    def test_a_guildmate_ally_heard_both_ways_pins_once(self):
        # Ann's roster hasn't got Rowena yet, so she whispers too; Rowena
        # hears the guild's copy as well
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Red", ROW: "Red"})
        pair(g, a, b)
        g.step(10)
        a.run("local known = ns.Roster.Known ns.Roster.Known = function(n) if ns.Roster.Key(n) == 'rowenaashby' then return false end return known(n) end")
        since = len(g.log)
        akill(a, "Thrall")
        g.step(4)
        self.assertTrue(any(r[3][:4] == b"1|W|" for r in whispers(g, since, sender=ANN)))
        self.assertEqual(gmarks(b), 1)
        self.assertEqual(sum("scored a kill" in l for l in b.chat), 1)


def ally_sights(w):
    return int(w.eval("(function() local n = 0 for _, s in ipairs(ns.shared) do if s.kind == 'S' and s.al then n = n + 1 end end return n end)()"))


def ally_heat(w, name, mapid=1448):
    return float(w.eval(f"""(function() local z = ns.db.maps[{mapid}]
        local t = z and z.allyBattle and z.allyBattle[{lua_str(key(name))}]
        local v = 0 for _, e in pairs(t or {{}}) do v = v + e.l end return v end)()"""))


def haze(w, mapid=1448):
    """The battle haze as drawn on mapid's map: the sum of its cells."""
    return float(w.eval(f"""(function() local v = 0
        for _, n in pairs(ns.BattleField(ns.ZoneData({mapid}))) do v = v + n end return v end)()"""))


def sight_wire(g, since, sender):
    return [r for r in whispers(g, since, sender=sender) if r[3][:4] == b"1|W|" and b"|S|1|S|" in r[3]]


class AlliesSightsAndHaze(unittest.TestCase):
    """3.9.0 (Joe 2026-12-17: "Allies should feed those"): allies' enemy
    sightings show with guildmates' sightings, and allies' kills and deaths
    build the battle haze with guildmates' fighting."""

    def paired(self, **kw):
        g, (a, b) = net(ANN, ROW, **kw)
        pair(g, a, b)
        g.step(10)
        return g, a, b

    def test_a_sighting_reaches_an_ally(self):
        g, a, b = self.paired()
        since = len(g.log)
        a.run("ns.AlliesSync.LiveSight(1448, 0.5, 0.5)")
        g.step(4)
        self.assertEqual(len(sight_wire(g, since, ANN)), 1)
        self.assertEqual(ally_sights(b), 1)
        self.assertEqual(mine(b, ANN), 0, "a sighting is never filed")
        self.assertIsNone(b.H.errors)

    def test_one_sighting_a_cell_a_minute(self):
        g, a, b = self.paired()
        since = len(g.log)
        a.run("ns.AlliesSync.LiveSight(1448, 0.5, 0.5) ns.AlliesSync.LiveSight(1448, 0.5, 0.5)")
        g.step(4)
        self.assertEqual(len(sight_wire(g, since, ANN)), 1)

    def test_an_ally_who_hears_the_guild_gets_no_sighting_whisper(self):
        g, a, b = self.paired(guilds={ANN: "Red", ROW: "Red"})
        a.run("ns.cfg.share = true")
        since = len(g.log)
        a.run("ns.AlliesSync.LiveSight(1448, 0.5, 0.5)")
        g.step(4)
        self.assertEqual(sight_wire(g, since, ANN), [])

    def test_guild_sharing_off_the_group_still_gets_whispers(self):
        g, a, b = self.paired()
        a.run(f"ns.cfg.share = false ns.Allies.InGroup = function() return true end")
        since = len(g.log)
        a.run("ns.AlliesSync.LiveSight(1448, 0.5, 0.5)")
        g.step(4)
        self.assertEqual(len(sight_wire(g, since, ANN)), 1, "with guild sharing off nothing goes to the group")

    def test_hostile_sighting_text_is_dropped(self):
        g, a, b = self.paired()
        head = a.eval(f"ns.AlliesSync.Head(ns.Allies.Find({lua_str(ROW)}))")
        for bad in ("1|S|1448|0.5|0.5|extra", "1|K|1448|0.5|0.5", "1|S|abc|0.5|0.5", "1|S|1448|" + "9" * 40 + "|0.5"):
            a.run(f"ns.Allies.Whisper({lua_str(ROW)}, {lua_str(head + 'S|' + bad)}, false, 'AS')")
        g.step(4)
        self.assertEqual(ally_sights(b), 0)
        self.assertIsNone(b.H.errors)

    def test_a_live_kill_builds_the_haze(self):
        g, a, b = self.paired()
        b.run("ns.cfg.share = false ns.cfg.guildHaze = true")
        before = haze(b)
        akill(a, "Thrall")
        g.step(4)
        self.assertAlmostEqual(ally_heat(b, ANN), 1.0, places=2)
        self.assertGreater(haze(b), before)
        b.run("ns.cfg.guildHaze = false")
        self.assertEqual(haze(b), before, "with guildmates' and allies' fighting off")
        b.run("ns.cfg.share = true ns.cfg.guildHaze = true")
        self.assertGreater(haze(b), before, "guild sharing on as well: still there")
        b.run("ns.cfg.guildHaze = true ns.cfg.allyShare = false")
        self.assertEqual(haze(b), before, "with sharing with allies off")

    def test_a_death_builds_it_too_and_once(self):
        g, a, b = self.paired()
        akill(a, "Garona", kind="D")
        g.step(4)
        a.run("ns.Allies.Reset() ns.Allies.GreetAll()")
        g.step(30)
        self.assertAlmostEqual(ally_heat(b, ANN), 1.0, places=2, msg="a catch-up of the same event adds nothing")

    def test_kills_from_before_come_in_with_the_catch_up(self):
        g, (a, b) = net(ANN, ROW)
        for i in range(3):
            akill(a, f"Foe{i}", x=0.2 + i / 10)
        g.step(3)
        pair(g, a, b)
        g.step(40)
        self.assertAlmostEqual(ally_heat(b, ANN), 3.0, places=1)

    def test_old_kills_count_for_less(self):
        g, a, b = self.paired()
        b.run(f"ns.AllyHeat(1448, 0.3, 0.3, {lua_str(ANN)}, time() - 14 * 86400 * ns.db.longDays / 14)")
        self.assertAlmostEqual(ally_heat(b, ANN), 0.5, places=2)

    def test_the_guild_and_allies_share_one_cap(self):
        g, a, b = self.paired()
        b.run("ns.cfg.share = true ns.cfg.guildHaze = true")
        b.run("local z = ns.ZoneData(1448) local c = ns.Cell(0.5, 0.5, ns.C.SW, ns.C.SH)"
              " ns.AddHeat(ns.GuildLayer(1448, 'guildBattle', 'Bob Smith'), c, 40)")
        guild_only = haze(b)
        b.run(f"ns.AllyHeat(1448, 0.5, 0.5, {lua_str(ANN)}, time())")
        self.assertLessEqual(haze(b), guild_only + 1e-6, "already at the cap")

    def test_a_removed_allys_haze_goes(self):
        g, a, b = self.paired()
        akill(a, "Thrall")
        g.step(4)
        self.assertGreater(ally_heat(b, ANN), 0)
        b.run(f"ns.Allies.Remove(ns.Allies.Find({lua_str(ANN)}))")
        self.assertEqual(ally_heat(b, ANN), 0)
        self.assertIsNone(b.eval("ns.db.maps[1448].allyBattle"))


class GroundWords(unittest.TestCase):
    def test_allies_are_never_called_the_guild(self):
        g, (a,) = net(ANN)
        t = lambda who: a.eval(f"ns.Ground.Text('hunting', 1, 0, 3, 1, {lua_str(who) if who else 'nil'})")
        self.assertIn("guild", t(None))
        self.assertNotIn("guild", t("allies"))
        self.assertIn("your allies", t("allies").lower())
        self.assertIn("your guild and allies", t("both").lower())
        d = a.eval("ns.Ground.Text('danger', 0, 1, 0, 4, 'allies')")
        self.assertTrue(d.startswith("Dangerous ground: your allies have"), d)

    def test_an_allys_kill_counts_in_the_warning(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        g.step(10)
        akill(a, "Thrall", x=0.5, y=0.5)
        g.step(4)
        n = b.eval("(function() local l = ns.LogView.Near(1448, 0.5, 0.5, 2.5) return #l end)()")
        ally = b.eval("(function() local l = ns.LogView.Near(1448, 0.5, 0.5, 2.5) return l[1] and l[1].ally end)()")
        self.assertEqual((n, ally), (1, True))


class Failing(unittest.TestCase):
    def run_guild(self, with_ally):
        g, (a, c, b) = net(ANN, CID, ROW, guilds={ANN: "Red", CID: "Red", ROW: "Blue"})
        if with_ally:
            pair(g, a, b)
            # from now on every whisper to or from the ally fails in the client
            a.run(f"""local send = C_ChatInfo.SendAddonMessage
                C_ChatInfo.SendAddonMessage = function(p, m, ch, t)
                    if ch == 'WHISPER' and t == '{ROW}' then
                        __H.allyFails = (__H.allyFails or 0) + 1
                        __H.allyMsgs = __H.allyMsgs or {{}}
                        if not __H.allyMsgs[m] then __H.allyMsgs[m] = true __H.allyDistinct = (__H.allyDistinct or 0) + 1 end
                        return 9
                    end
                    return send(p, m, ch, t)
                end""")
            a.run("ns.Allies.Reset() ns.Allies.GreetAll()")
        g.step(5)
        for i in range(4):
            akill(a, f"Foe{i}", x=0.1 + i / 10)
            akill(c, f"Bar{i}", x=0.1 + i / 10)
        g.step(60)
        guild = [(s, raw) for s, ch, tg, raw in g.log if ch == "GUILD" and raw[:4] in (b"1|K|", b"1|D|")]
        return g, a, c, guild

    def test_every_ally_whisper_failing_leaves_guild_sharing_the_same(self):
        _, a0, c0, plain = self.run_guild(False)
        g, a, c, failing = self.run_guild(True)
        self.assertEqual(len(plain), len(failing))
        self.assertEqual(held(c, ANN), held(c0, ANN))
        self.assertEqual(held(a, CID), held(a0, CID))
        self.assertGreater(int(a.eval("__H.allyFails or 0")), 0)
        n = int(a.eval("__H.allyFails"))
        g.step(120)
        self.assertEqual(int(a.eval("__H.allyFails")), n, "no retry loop")
        self.assertEqual(n, int(a.eval("__H.allyDistinct")), "each refused whisper tried once, the guild's queue not paused")
        self.assertEqual(entry(a, ROW), "ok")
        self.assertIsNone(a.H.errors)

    def test_inside_an_instance_nothing_goes_to_allies(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        g.step(10)
        since = len(g.log)
        a.run("ns.S.inInstance = true")
        akill(a, "Thrall")
        g.step(5)
        self.assertEqual(whispers(g, since, sender=ANN), [])

    def test_hostile_live_text_is_dropped(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        g.step(10)
        proof = a.eval(f"ns.Allies.MyProof(ns.Allies.Find('{ROW}'))")
        inst = a.eval("select(2, ns.Log.Me())")
        for body in ("1|K|1448|0.5|0.5||1|1||||||" + "X" * 80 + "|MAGE", "1|K|1448|0.5|0.5||1|1||||||Ok|MAGE"):
            msg = f"1|W|{proof}|L|{inst}|1795400000|||{body}"
            Guild.deliver(b, msg.encode().hex(), "WHISPER", ANN)
        self.assertEqual(gmarks(b), 1, "the long one dropped, the plain one pinned")
        self.assertFalse(any("XXXX" in l for l in b.chat))


class OldClients(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from render import addon_from_ref
        cls.dirs = {}
        for ref in ("3.8.6", "3.8.5"):
            try:
                cls.dirs[ref] = addon_from_ref(ref)
            except Exception:  # noqa: BLE001
                pass

    def test_3_8_6_and_3_8_5_stay_quiet_and_unharmed(self):
        self.assertEqual(sorted(self.dirs), ["3.8.5", "3.8.6"], "both tags are here")
        for ref, d in self.dirs.items():
            with self.subTest(ref=ref):
                g = Guild([ANN, "Old Timer"])
                g.roster = [ANN]
                a = g.join(ANN, guild="Red")
                g.roster = ["Old Timer"]
                o = g.join("Old Timer", guild="Blue", addon_dir=d)
                since = len(g.log)
                a.run("ns.Allies.Add('Old Timer')")
                g.step(10)
                # an ally greeting and an envelope too, as if they'd been paired
                Guild.deliver(o, b"1|J|G|abcdefghij|3.8.7|MAGE|60|0|abc".hex(), "WHISPER", ANN)
                Guild.deliver(o, b"1|W|abcdefghij|V|01|01|AAAA".hex(), "WHISPER", ANN)
                g.step(70)
                self.assertEqual(whispers(g, since, sender="Old Timer"), [], f"{ref} says nothing back")
                self.assertIsNone(o.H.errors)
                n = len(o.chat)
                o.run("ns.DiagStatus()")
                self.assertIn("0 errors", " ".join(o.chat[n:]))
                self.assertEqual(entry(a, "Old Timer"), "asked", "no answer yet")


class Quiet(unittest.TestCase):
    def test_instance_and_lockdown_send_nothing(self):
        g, (a, b) = net(ANN, ROW)
        a.run("ns.S.inInstance = true")
        since = len(g.log)
        a.run(f"ns.Allies.Add('{ROW}')")
        g.step(3)
        self.assertEqual(whispers(g, since, sender=ANN), [])
        a.run("ns.S.inInstance = false __H.lockdown = true ns.Allies.Reset()")
        a.run(f"ns.Allies.Remove(ns.Allies.Find('{ROW}')) ns.Allies.Add('{ROW}')")
        g.step(3)
        self.assertEqual(whispers(g, since, sender=ANN), [])

    def test_guild_sharing_off_allies_on_sends_only_to_allies(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        g.step(10)
        a.run("ns.Wire.Hold(true) ns.Wire.Send('1|S|1448|0.5|0.5', 'GUILD', nil, ns.Wire.NORMAL, nil, 'S')")
        a.run("ns.cfg.share = false ns.Wire.Hold(false)")
        since = len(g.log)
        akill(a, "Thrall")
        g.step(4)
        self.assertEqual([r for r in g.sent(since, sender=ANN) if r[1] == "GUILD"], [], "nothing to the guild")
        self.assertTrue(any(r[3][:4] == b"1|W|" for r in whispers(g, since, sender=ANN)), "the ally still gets it")
        self.assertEqual(mine(b, ANN), 1)

    def test_the_offline_line_is_hidden_only_for_our_own(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        g.crash(ROW)
        a.run("ns.Allies.Reset()")
        a.run(f"ns.Allies.Greet(ns.Allies.Find('{ROW}'), '{ROW}')")
        g.step(1)
        line = f"No player named '{ROW}' is currently playing."
        self.assertFalse(a.eval(f"__H.system({lua_str(line)})"), "our own greeting's line is hidden")
        self.assertTrue(a.eval("__H.system(\"No player named 'Cid Roe' is currently playing.\")"), "another name's shows")
        a.advance(10)
        self.assertTrue(a.eval(f"__H.system({lua_str(line)})"), "a while later it shows")
        a.run(f"ns.Allies.Reset() ns.Allies.Greet(ns.Allies.Find('{ROW}'), '{ROW}')")
        a.advance(1)
        a.run(f"SendChatMessage('hi', 'WHISPER', nil, '{ROW}')")
        self.assertTrue(a.eval(f"__H.system({lua_str(line)})"), "the player whispered them too: shown")
        self.assertFalse(a.eval(f"ns.Allies.Online('{ROW}')"), "and they're known offline")

    def test_with_no_filter_only_those_known_online_are_greeted(self):
        # this client has no chat filter: as if ChatFrame_AddMessageEventFilter were missing
        from harness import Wow
        import os
        d = os.environ.get("WARPATH_LOG_ADDON")
        x = Wow(player={"name": "Ann", "realm": "Lee", "guild": "Red", "faction": "Horde"}, **({"addon_dir": d} if d else {}))
        x.run("ChatFrame_AddMessageEventFilter = nil ChatFrameUtil = nil")
        x.run('__H.roster = { { "Ann Lee", "Member", 60, "MAGE", "" } }')
        x.login(settle=0)
        x.run("ns.cfg.share = true")
        x.run("""local l = ns.Allies.Root().list
            for i, n in ipairs({ 'Bea One', 'Cal Two', 'Dot Three', 'Eli Four' }) do
                l[#l + 1] = { st = 'ok', key = 'key' .. i .. 'abcdefghijk', main = ns.Roster.Key(n), at = time(),
                    chars = { [ns.Roster.Key(n)] = { n = n } }, inst = {} }
            end
            C_FriendList = { GetFriendInfo = function(n) if n == 'Cal Two' then return { connected = true } end end }""")
        self.assertFalse(x.eval("ns.Allies.FilterOn()"))
        x.advance(30)
        targets = sorted({x.eval(f"__H.sent[{i}].target") for i in range(1, int(x.eval("#__H.sent")) + 1)
                          if x.eval(f"__H.sent[{i}].channel") == "WHISPER"
                          and x.eval(f"__H.sent[{i}].prefix") != "WPPROBE"})  # test builds' probe whispers itself
        self.assertIn("Cal Two", targets, "a friend online is greeted")
        self.assertEqual(len(targets), 2, "and one more at most: " + repr(targets))


class Status(unittest.TestCase):
    def test_allies_status_says_the_figures(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        g.step(30)
        n = len(a.chat)
        a.run("ns.Dispatch('allies status')")
        out = " ".join(a.chat[n:])
        self.assertIn("allies: 1 (1 online)", out)
        self.assertRegex(out, r"whispers: \d+ sent, \d+ received, 0 dropped")
        self.assertIn("hidden for Warpath's own whispers", out)
        self.assertIn("Last catch-up", out)


class Pages(unittest.TestCase):
    """The Allies page at the game's font widths: long names clear Accept
    and Decline on every row kind; thirty allies scroll."""

    def book(self, n=4, long=True):
        import book_render as B
        from harness import Wow
        import os
        typ = B.Type("game")
        d = os.environ.get("WARPATH_LOG_ADDON")
        w = Wow(player={"name": "Lethality", "realm": "Starunner", "guild": "Thundertotem Waterhole", "faction": "Horde"},
                **({"addon_dir": d} if d else {}))
        w.H.measure = lambda path, size, text: typ.width(path, size, text)
        w.H.lines = lambda path, size, text, width, wrap: len(typ.lines(path, size, text, width, wrap))
        w.H.height = lambda n, size, spacing: typ.height(n, size, spacing)
        w.login(settle=20)
        w.run("ns.cfg.share = true")
        long_name = "Maximilianus Thunderbrewingtonshire" if long else "Bo Lee"
        w.run(f"""local l = ns.Allies.Root().list
            local function E(st, n, k) local e = {{ st = st, main = ns.Roster.Key(n), at = time(), chars = {{ [ns.Roster.Key(n)] = {{ n = n, k = k, l = 60, at = time() }} }}, inst = {{}} }}
                if st == 'ok' then e.key = 'k' .. #l .. 'abcdefghijklmn' end l[#l + 1] = e end
            E('req', {lua_str(long_name)}, 'PALADIN')
            E('asked', {lua_str(long_name + 'x')}, nil)
            for i = 1, {n} do E('ok', {lua_str(long_name[:28])} .. string.char(96 + i), 'MAGE') end""")
        B.open_book(w, "ledger")
        w.run('ns.ChronLedger.state.page = (function() for _, c in ipairs(ns.ChronLedger.CHAPTERS) do if c.name:find([[^The Guild]]) then return c.n end end end)() ns.ChronLedger.state.circle = "allies" ns.ChronLedger.Invalidate() ns.Chron.Render()')
        return w, typ, B

    def test_long_names_clear_the_buttons(self):
        w, typ, B = self.book()
        _, painter = B.render_book(w, typ)
        self.assertIsNone(w.H.errors)
        recs = painter.records
        btns = [r for r in recs if r["kind"] == "text" and r.get("text") in ("Accept", "Decline")]
        self.assertEqual(len(btns), 2)
        top = min(b["box"][1] for b in btns) - 4
        for r in recs:
            if r["kind"] != "text" or r.get("text") in ("Accept", "Decline"):
                continue
            x0, y0, x1, y1 = r["box"]
            if y1 > top and y0 < top + 24 and x0 < 480:
                for b in btns:
                    self.assertLess(x1, b["box"][0] - 6, f"{r.get('text')!r} runs into {b['text']}")
        name = [r for r in recs if r["kind"] == "text" and (r.get("text") or "").startswith("Maximilianus")][0]
        for b in btns:
            self.assertGreater(b["box"][1], name["box"][3] - 6, "on the row's second line, under the name")
        texts = [r.get("text") for r in recs if r["kind"] == "text"]
        self.assertIn("asks to be your ally", " ".join(t for t in texts if t))

    def test_thirty_allies_scroll(self):
        w, typ, B = self.book(n=28)
        self.assertIsNone(w.H.errors)
        rows = w.eval("(function() local n = 0 for _, p in ipairs(ns.Allies.List()) do n = n + 1 end return n end)()")
        self.assertEqual(rows, 30)
        _, painter = B.render_book(w, typ)
        add = [r for r in painter.records if r["kind"] == "text" and r.get("text") == "Add an ally..."]
        self.assertEqual(len(add), 1)
        self.assertLess(add[0]["box"][3], 640, "the Add button stays above the switch")


if __name__ == "__main__":
    unittest.main(verbosity=2)
