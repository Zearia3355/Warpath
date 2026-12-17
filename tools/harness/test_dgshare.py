"""DgShare.lua: dungeon records shared with the guild and allies (Dungeons tab's Guild / Allies)."""
import sys, unittest
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import harness

SEED = r'''
local me = ns.myFull or ns.myName
ns.gdb.dgChars = { [me] = { class = "DRUID",
  dg = { [289] = { name = "Scholomance", runs = 2, secs = 4200, best = 2000, kills = 260, deaths = 1, first = 100, last = 200,
                   bosses = { ["Darkmaster Gandling"] = 2, ["Rattlegore"] = 1 },
                   log = { { t = 200, len = 2000, party = { { name = "Iheal More", class = "PRIEST" } }, drops = {} } } } },
  rolls = { need = { n = 1, sum = 80, won = 1 }, greed = { n = 5, sum = 372, won = 1 }, best = { roll = 98, kind = "greed" },
            cruel = { roll = 83, beat = 95, kind = "greed" } },
  mates = { ["Iheal More"] = { n = 2, class = "PRIEST" } }, kept = { { t = 1, item = "x" } } } }
'''


class DgShare(unittest.TestCase):
    def setUp(self):
        self.w = harness.Wow()
        self.w.login()
        self.w.run(SEED)
        self.w.run("GetGuildInfo = function() return 'Dryads' end IsInGuild = function() return true end")

    def test_pack_round_trip_leaves_private_parts_out(self):
        self.w.run("local r = ns.gdb.dgChars[ns.myFull or ns.myName] H_raw = ns.DgShare.Pack(r) H_r = ns.DgShare.Unpack(H_raw)")
        raw = self.w.eval("H_raw")
        self.assertNotIn("Iheal", raw)            # no party, companions
        self.assertEqual(self.w.eval("H_r.class"), "DRUID")
        self.assertEqual(self.w.eval("H_r.dg[289].runs"), 2)
        self.assertEqual(self.w.eval("H_r.dg[289].secs"), 4200)
        self.assertEqual(self.w.eval("H_r.dg[289].bosses['Darkmaster Gandling']"), 2)
        self.assertEqual(self.w.eval("H_r.rolls.greed.sum"), 372)
        self.assertEqual(self.w.eval("H_r.rolls.cruel.beat"), 95)
        self.assertIsNone(self.w.eval("H_r.log"))

    def test_bad_text_is_refused(self):
        for bad in ["", "2;x", "1;DRUID;1,2;0,0,0;;", "1;DRUID;0,0,0;0,0,0;;;289:x"]:
            self.assertIsNone(self.w.eval("ns.DgShare.Unpack(%r)" % bad), bad)

    def test_guild_message_in_pieces_is_filed(self):
        self.w.run("""
            local raw = ns.DgShare.Pack(ns.gdb.dgChars[ns.myFull or ns.myName])
            local list = ns.Exchange.Pieces("1|U|0|", raw)
            for i = #list, 1, -1 do ns.DgShare.OnMessage(list[i], "Morgrath Ash", "WHISPER") end
        """)
        self.assertEqual(self.w.eval("ns.gdb.dgShared.guild['Morgrath Ash'].dg[289].runs"), 2)
        self.assertEqual(self.w.eval("ns.gdb.dgShared.guild['Morgrath Ash'].guild"), "Dryads")
        # another guild's records stay out of the Guild view
        self.w.run("GetGuildInfo = function() return 'Ashen Vow' end")
        self.assertIsNone(self.w.eval("ns.DgShare.Records('guild')['Morgrath Ash']"))

    def test_ally_record_is_filed(self):
        self.w.run("""
            local raw = ns.DgShare.Pack(ns.gdb.dgChars[ns.myFull or ns.myName])
            local list = ns.Exchange.Pieces("1|W|abc|U|", raw)
            for _, m in ipairs(list) do ns.DgShare.FromAlly(m:match("^1|W|abc|U|(.*)$"), "Shazzra Vale") end
        """)
        self.assertEqual(self.w.eval("ns.gdb.dgShared.allies['Shazzra Vale'].rolls.need.won"), 1)

    def test_guild_view_reads_shared_records(self):
        self.w.run("""
            ns.gdb.dgShared = { guild = { ["Morgrath Ash"] = ns.DgShare.Unpack(ns.DgShare.Pack(ns.gdb.dgChars[ns.myFull or ns.myName])) } }
        """)
        self.assertEqual(self.w.eval("ns.DgShare.Records('guild')['Morgrath Ash'].dg[289].kills"), 260)

    def test_everyone_view_merges_each_player_once(self):
        # test13 D6/K2: the Dungeons tab's Everyone tab: your characters, the
        # guild's and your allies' records together; a guildmate who's also an
        # ally counts once, and your own record wins over a shared copy of it
        self.w.run("""
            local me = ns.myFull or ns.myName
            local copy = function() return ns.DgShare.Unpack(ns.DgShare.Pack(ns.gdb.dgChars[me])) end
            ns.gdb.dgShared = { guild = { ["Morgrath Ash"] = copy(), [me] = copy() },
                                allies = { ["Morgrath Ash"] = copy(), ["Shazzra Vale"] = copy() } }
            local DG = ns.ChronDungeons
            DG.state.who = "circles" H_all = DG.Gather()
            DG.state.who = "me" H_me = DG.Gather()
        """)
        self.assertEqual(self.w.eval("H_all.dg[289].runs"), 3 * self.w.eval("H_me.dg[289].runs"),
                         "you, Morgrath once, Shazzra")
        self.assertEqual(self.w.eval("ns.ChronDungeons.WHO[5]"), "circles")

    def test_announce_sends_on_guild(self):
        self.w.run("ns.cfg.share = true ns.DgShare.Announce()")
        self.assertEqual(self.w.eval("ns.DgShare.stats.sent"), 1)
        self.w.run("ns.cfg.share = false ns.DgShare.Announce()")
        self.assertEqual(self.w.eval("ns.DgShare.stats.sent"), 1)


if __name__ == "__main__":
    unittest.main()
