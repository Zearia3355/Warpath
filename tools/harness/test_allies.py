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
from test_sync_exchange import Guild, key, held, kill, lua_str, HEX  # noqa: E402
from test_log import save_global  # noqa: E402

ANN, ROW, CID, FEN = "Ann Lee", "Rowena Ashby", "Cid Roe", "Fennick Ashby"


def net(*names, guilds=None):
    """A Guild (the router) and one client per name, each in its own guild
    unless guilds says otherwise (None: no guild)."""
    g = Guild([n for n in names])
    out = []
    for n in names:
        gname = (guilds or {}).get(n, "Guild of " + n)
        out.append(g.join(n, guild=gname))
    return g, out


def entry(w, name, field="st"):
    return w.eval(f"(function() local p = ns.Allies.Find({lua_str(name)}) return p and p.{field} end)()")


def pair(g, a, b, an=ANN, bn=ROW):
    a.run(f"ns.Allies.Add({lua_str(bn)})")
    g.step(3)
    b.run(f"ns.Allies.Accept(ns.Allies.Find({lua_str(an)}))")
    g.step(6)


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

    def test_a_stranger_gets_nothing(self):
        g, (a, b, c) = net(ANN, ROW, CID)
        pair(g, a, b)
        since = len(g.log)
        # the proof Rowena sends, replayed under another name
        proof = a.eval(f"ns.Allies.Proof(ns.Allies.Find('{ROW}').key, '{ROW}')")
        for msg in (f"1|J|G|{proof}|3.8.7|MAGE|60|0|abc", "1|J|G|XXXXXXXXXX|3.8.7|MAGE|60|0|abc", "1|J|A|abcdefghijklmnop|3|MAGE|60",
                    f"1|W|{proof}|O|abc", "1|J|Z|x"):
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
        kill(a, "Thrall")
        g.step(5)
        self.assertEqual(whispers(g, since, sender=ANN, target=ROW), [])
        self.assertIsNone(entry(a, ROW))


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
                          if x.eval(f"__H.sent[{i}].channel") == "WHISPER"})
        self.assertIn("Cal Two", targets, "a friend online is greeted")
        self.assertEqual(len(targets), 2, "and one more at most: " + repr(targets))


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
        w.run('ns.ChronLedger.state.page = 7 ns.ChronLedger.state.circle = "allies" ns.ChronLedger.Invalidate() ns.Chron.Render()')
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
