#!/usr/bin/env python3
"""Sending a whole campaign, with its route, to another player
(CampShare.lua, 3.9.0): the packing and the check on what arrives, who may
ask for a campaign, and a transfer between two real clients (each the addon
under Lua 5.1, their whispers carried as in test_sync_exchange.py). Joe
tests it between two players in the game; this is what can fail here.

    python tools/harness/test_campshare.py
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import Wow  # noqa: E402
from test_sync_exchange import Guild, key, lua_str  # noqa: E402
from test_replay_plan import world  # noqa: E402

ANN, ROW, CID = "Ann Lee", "Rowena Ashby", "Cid Roe"

# A closed campaign with kills, deaths, screenshots and a route of two
# strokes, put first in db.campaigns. Returns nothing.
CAMPAIGN = """
local Path = ns.Path
local now = time()
local c = { start = now - 7200, stop = now - 600, played = 6600, cur = 0, kills = 3, deaths = 1, best = 2,
    sightings = 12, zones = { [1448] = { k = 3, d = 1 } }, bestBy = "Thrall", bestEnded = true,
    kl = {}, dl = { { n = "Thrall", c = "SHAMAN", z = 1448, t = now - 3000, x = 0.4, y = 0.4 } },
    secret = "not for sending" }
for i = 1, 3 do
    c.kl[i] = { n = "Foe" .. i, c = "MAGE", z = 1448, t = now - 6000 + i * 300, x = 0.3 + i * 0.05, y = 0.5,
        st = i, shot = 40 + i, junk = { 1, 2 } }
end
local function stroke(t0, x0)
    local s = { k = "ground", t = t0, e = t0 + 600, ts = {} }
    for i = 1, 40 do
        s[#s + 1], s[#s + 2] = x0 + i * 0.004, 0.5 + math.sin(i / 4) * 0.03
        s.ts[i] = i * 15   -- seconds from the stroke's start
    end
    return s
end
c.path = { v = Path.VERSION, Path.Pack(stroke(c.start + 60, 0.2), 1448, c.start),
    Path.Pack(stroke(c.start + 2000, 0.4), 1448, c.start) }
table.insert(ns.db.campaigns, 1, c)
"""


def boot():
    return Wow(player={"name": "Ann", "realm": "Lee", "guild": "Test Guild", "faction": "Horde"}).login()


def recv(w):
    return int(w.eval("#ns.CampShare.Store().recv"))


class Packing(unittest.TestCase):
    def setUp(self):
        self.w = boot()
        self.w.run(CAMPAIGN)

    def test_a_campaign_round_trips_with_its_route(self):
        w = self.w
        w.run("""local CS, c = ns.CampShare, ns.db.campaigns[1]
            __H.got = CS.Clean(CS.Decode(CS.Encode(c)))""")
        self.assertEqual(w.eval("__H.got.kills"), 3)
        self.assertEqual(w.eval("__H.got.kl[2].n"), "Foe2")
        self.assertEqual(w.eval("#__H.got.path"), 2)
        self.assertEqual(w.eval("__H.got.path[2] == ns.db.campaigns[1].path[2]"), True)
        self.assertEqual(w.eval("ns.Path.Has(__H.got)"), True, "a received campaign replays")
        self.assertEqual(w.eval("#ns.Path.Read(__H.got)"), 2)

    def test_what_arrives_is_rebuilt_from_known_fields_only(self):
        w = self.w
        w.run("local CS = ns.CampShare __H.got = CS.Clean(CS.Decode(CS.Encode(ns.db.campaigns[1])))")
        self.assertIsNone(w.eval("__H.got.secret"), "unknown fields are dropped")
        self.assertIsNone(w.eval("__H.got.kl[1].shot"), "screenshot numbers stay at home")
        self.assertIsNone(w.eval("__H.got.kl[1].junk"))
        self.assertEqual(w.eval("__H.got.shared"), True)
        self.assertEqual(w.eval("__H.got.cur"), 0)

    def test_damaged_or_hostile_data_is_refused(self):
        w = self.w
        cases = {
            "cut short": "local s = CS.Encode(c) return CS.Decode(s:sub(1, #s - 3))",
            "trailing bytes": "return CS.Decode(CS.Encode(c) .. 'i1;')",
            "not a table": "return CS.Clean(CS.Decode('s3:abc'))",
            "too deep": "local s = ('{s1:a'):rep(10) .. 'i1;' .. ('}'):rep(10) return CS.Decode(s)",
            "a huge string": "return CS.Decode('s9000:' .. ('x'):rep(9000))",
            "a lying length": "return CS.Decode('s50:abc')",
        }
        for name, code in cases.items():
            with self.subTest(name):
                self.assertIsNone(w.eval(f"(function() local CS, c = ns.CampShare, ns.db.campaigns[1] {code} end)()"))

    def test_a_bad_route_stroke_is_dropped_not_the_campaign(self):
        w = self.w
        w.run("""local CS = ns.CampShare
            local c = CS.Decode(CS.Encode(ns.db.campaigns[1]))
            c.path[3] = "\\255\\255garbage"
            __H.got = CS.Clean(c)""")
        self.assertEqual(w.eval("__H.got.kills"), 3)
        self.assertEqual(w.eval("#__H.got.path"), 2)

    def test_the_link_names_the_campaign(self):
        w = self.w
        text = w.eval("ns.CampShare.Link(ns.db.campaigns[1])")
        self.assertTrue(text.startswith("[Warpath: ") and text.endswith("]"), text)
        self.assertLessEqual(len(text), 120)


class Asking(unittest.TestCase):
    """Who may have a campaign: only those it was shared with."""

    def setUp(self):
        self.w = boot()
        self.w.run(CAMPAIGN)
        self.text = self.w.eval("ns.CampShare.LinkText(ns.db.campaigns[1])")

    def offer(self, where, target=None):
        t = "nil" if target is None else lua_str(target)
        self.w.run(f"ns.CampShare.Offered(ns.db.campaigns[1], {lua_str(where)}, {t})")

    def ask(self, name):
        return self.w.eval(f"""(function() local c, why = ns.CampShare.Offer({lua_str(self.text)}, {lua_str(name)})
            return c and "ok" or why end)()""")

    def test_never_shared_is_gone(self):
        self.assertEqual(self.ask("Rowena Ashby"), "gone")

    def test_a_whisper_is_for_that_player_only(self):
        self.offer("whisper", "Rowena Ashby")
        self.assertEqual(self.ask("Rowena Ashby"), "ok")
        self.assertEqual(self.ask("Cid Roe"), "notyours")

    def test_said_aloud_is_for_anyone(self):
        self.offer("say")
        self.assertEqual(self.ask("Cid Roe"), "ok")

    def test_guild_means_the_guild_roster(self):
        self.w.run('__H.roster = { { "Ann Lee", "Member", 60, "MAGE", "" }, { "Rowena Ashby", "Member", 60, "MAGE", "" } }')
        self.w.fire("GUILD_ROSTER_UPDATE")
        self.w.advance(2)
        self.offer("guild")
        self.assertEqual(self.ask("Rowena Ashby"), "ok")
        self.assertEqual(self.ask("Cid Roe"), "notyours")

    def test_sample_campaigns_are_never_offered(self):
        self.w.run("local s = ns.Campaign.Sample() ns.CampShare.Offered(s, 'say') __H.n = s.sent")
        self.assertIsNone(self.w.eval("__H.n"))


class Transfer(unittest.TestCase):
    """Ann shares in guild chat; Rowena clicks the link."""

    def setUp(self):
        self.g = Guild([ANN, ROW])
        self.ann = self.g.join(ANN)
        self.row = world(self.g.join(ROW))
        self.row.run("WorldMapFrame.__shown = true")
        self.ann.run(CAMPAIGN)
        self.ann.run("ns.CampShare.Offered(ns.db.campaigns[1], 'guild')")
        self.text = self.ann.eval("ns.CampShare.LinkText(ns.db.campaigns[1])")

    def fetch(self, w, sender):
        w.run(f"ns.CampShare.Fetch({lua_str(sender)}, {lua_str(self.text)})")

    def test_the_whole_campaign_arrives_and_the_sender_hears(self):
        self.fetch(self.row, ANN)
        self.g.step(60)
        self.assertEqual(recv(self.row), 1)
        r = "ns.CampShare.Store().recv[1]"
        self.assertEqual(key(self.row.eval(f"{r}.from")), key(ANN))
        self.assertEqual(self.row.eval(f"{r}.c.kills"), 3)
        self.assertEqual(self.row.eval(f"#{r}.c.path"), 2)
        self.assertEqual(self.row.eval(f"{r}.c.path[1]") , self.ann.eval("ns.db.campaigns[1].path[1]"))
        self.assertEqual(self.row.eval(f"{r}.new"), True)
        self.assertEqual(self.ann.eval("ns.CampShare.Count(ns.db.campaigns[1].got)"), 1, "Ann hears it arrived")
        # Replaying it plays it, and tells Ann, once
        self.row.run(f"ns.CampShare.Replay({r})")
        self.assertTrue(self.row.eval("ns.Replay.active ~= nil"), "the replay runs")
        self.g.step(5)
        self.row.run(f"ns.CampShare.Replay({r})")
        self.g.step(5)
        self.assertEqual(self.ann.eval("ns.CampShare.Count(ns.db.campaigns[1].seen)"), 1)
        self.assertEqual(self.row.eval(f"{r}.replays"), 2)

    def test_asking_twice_keeps_one_copy(self):
        self.fetch(self.row, ANN)
        self.g.step(60)
        self.row.run(f"ns.CampShare.Store().recv[1].text = 'old'")  # so the second click asks again
        self.fetch(self.row, ANN)
        self.g.step(60)
        self.assertEqual(recv(self.row), 1)

    def test_lost_pieces_keep_nothing(self):
        self.g.drop = lambda s, ch, tg, raw, to: raw[:6] == b"1|C|P|" and raw.split(b"|")[4] == b"002"
        self.fetch(self.row, ANN)
        self.g.step(130)
        self.assertEqual(recv(self.row), 0)
        self.assertIn("stopped arriving", "\n".join(self.row.chat))

    def test_sharing_off_sends_nothing(self):
        self.ann.run("ns.cfg.share = false")
        self.fetch(self.row, ANN)
        self.g.step(30)
        self.assertEqual(recv(self.row), 0)
        self.assertIn("no answer", "\n".join(self.row.chat))


class Stranger(unittest.TestCase):
    """Cid, in another guild, sees the link pasted somewhere and asks."""

    def test_not_shared_with_them_is_refused(self):
        g = Guild([ANN, CID])
        g.roster = [ANN]
        ann = g.join(ANN)
        g.roster = [CID]
        cid = g.join(CID, guild="Other Guild")
        ann.run(CAMPAIGN)
        ann.run("ns.CampShare.Offered(ns.db.campaigns[1], 'guild')")
        text = ann.eval("ns.CampShare.LinkText(ns.db.campaigns[1])")
        cid.run(f"ns.CampShare.Fetch({lua_str(ANN)}, {lua_str(text)})")
        g.step(30)
        self.assertEqual(recv(cid), 0)
        self.assertIn("didn't share", "\n".join(cid.chat))


if __name__ == "__main__":
    unittest.main()
