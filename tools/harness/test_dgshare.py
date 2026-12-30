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

    def test_a_friends_rolls_are_kept_by_month_from_their_totals(self):
        """They send totals only, whatever their version: what those gained goes to the month of their latest run."""
        DEC, JAN = 1798650000, 1799500000
        def send(now, last, need, greed):
            self.w.H.now = now
            self.w.run(f"""local r = ns.gdb.dgChars[ns.myFull or ns.myName]
                r.dg[289].last = {last}
                r.rolls = {{ need = {{ n = {need[0]}, sum = 80, won = {need[1]} }}, greed = {{ n = {greed[0]}, sum = 372, won = {greed[1]} }} }}
                for _, m in ipairs(ns.Exchange.Pieces("1|U|0|", ns.DgShare.Pack(r))) do ns.DgShare.OnMessage(m, "Morgrath Ash", "WHISPER") end""")
        def months():
            return self.w.eval("""(function() local o = {} for id, m in pairs(ns.gdb.dgShared.guild['Morgrath Ash'].rolls.months) do
                o[#o + 1] = table.concat({ id, m.need.n, m.need.won, m.greed.n, m.greed.won }, ',') end table.sort(o) return table.concat(o, ' ') end)()""")
        send(DEC, DEC - 100, (4, 3), (100, 20))
        self.assertEqual(months(), "2026-12,4,3,100,20")
        send(DEC + 50, DEC - 100, (4, 3), (100, 20))
        self.assertEqual(months(), "2026-12,4,3,100,20", "the same record again adds nothing")
        send(JAN, JAN - 100, (5, 3), (130, 26))
        self.assertEqual(months(), "2026-12,4,3,100,20 2027-01,1,0,30,6")
        # a run of theirs from December, heard of in January
        send(JAN + 100, DEC, (5, 3), (131, 26))
        self.assertEqual(months(), "2026-12,4,3,101,20 2027-01,1,0,30,6")
        # their record began again: nothing kept is lost
        send(JAN + 200, JAN, (1, 1), (2, 0))
        self.assertEqual(months(), "2026-12,4,3,101,20 2027-01,2,1,32,6")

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

    def sent(self):
        """Every record put on the wire from here on: H_out, as text@channel."""
        self.w.advance(60)   # past the login's own
        self.w.run("ns.cfg.share = true H_out = {} ns.Wire.Send = function(m, ch, to) if m:find('^1|U|') then H_out[#H_out + 1] = m .. '@' .. ch end end")

    def test_a_player_with_no_runs_still_asks_for_everyone_elses(self):
        self.sent()
        self.w.advance(31 * 60)
        self.w.run("ns.gdb.dgChars = {} ns.DgShare.Announce()")
        self.assertEqual(self.w.eval("#H_out"), 1)
        self.assertTrue(self.w.eval("H_out[1]").startswith("1|U|1|"))
        # and a guildmate's empty hello isn't kept as a record
        self.w.run("ns.DgShare.OnMessage(H_out[1]:match('^(.*)@'), 'Morgrath Ash', 'GUILD')")
        self.assertIsNone(self.w.eval("ns.gdb.dgShared and ns.gdb.dgShared.guild and ns.gdb.dgShared.guild['Morgrath Ash']"))

    def test_replies_are_shared_among_warpath_players_not_the_whole_guild(self):
        self.w.run("""
            for i = 1, 60 do ns.Roster.online["guildie" .. i] = true end
            ns.gdb.mugPeers = { guildie1 = { t = 1, v = "3.10.4" }, guildie2 = { t = 1, v = "3.10.4" }, away = { t = 1, v = "3.10.4" } }
            math.random = function() return 0.99 end
            local list = ns.Exchange.Pieces("1|U|1|", ns.DgShare.Pack(ns.gdb.dgChars[ns.myFull or ns.myName]))
            for _, m in ipairs(list) do ns.DgShare.OnMessage(m, "Morgrath Ash", "GUILD") end
        """)
        self.assertEqual(self.w.eval("ns.DgShare.Peers()"), 2)
        self.assertEqual(self.w.eval("ns.DgShare.stats.replies"), 1)

    def test_a_full_record_stays_under_the_size_every_version_accepts(self):
        self.w.run("""
            local r = { class = "DRUID", dg = {} }
            for i = 1, 37 do
                local d = { runs = 10, secs = 40000, best = 2000, kills = 2600, deaths = 10, first = 1766000000, last = 1766000000 + i, bosses = {} }
                for b = 1, 11 do d.bosses["Boss with a long name " .. i .. " " .. b] = 10 end
                r.dg[1000 + i] = d
            end
            H_raw = ns.DgShare.Pack(r) H_r = ns.DgShare.Unpack(H_raw)
        """)
        self.assertLessEqual(self.w.eval("#H_raw"), 7800)
        self.assertEqual(self.w.eval("(function() local n = 0 for _ in pairs(H_r.dg) do n = n + 1 end return n end)()"), 37)
        self.assertEqual(self.w.eval("H_r.dg[1001].runs"), 10)
        self.assertIsNone(self.w.eval("next(H_r.dg[1001].bosses)"), "the oldest gives up its boss names")
        self.assertIsNotNone(self.w.eval("next(H_r.dg[1037].bosses)"), "the newest keeps them")

    def test_guildmates_dungeons_you_never_ran_have_names(self):
        self.w.run("""
            local d = { runs = 1, secs = 60, kills = 1, deaths = 0, first = 1, last = 1, bosses = {} }
            ns.gdb.dgShared = { guild = { ["Morgrath Ash"] = { class = "MAGE", guild = "Dryads", dg = { [2981] = d, [3001] = d } } } }
            ns.ChronDungeons.state.who = "circles" H_all = ns.ChronDungeons.Gather()
        """)
        self.assertEqual(self.w.eval("H_all.dg[2981].name"), "Hyjal Summit")
        self.assertIn("Shaper's Terrace", self.w.eval("H_all.dg[3001].name"))

    def test_a_run_half_an_hour_on_asks_again(self):
        self.sent()
        self.w.run("ns.DgShare.Announce()")          # the login asked a minute ago
        self.w.advance(31 * 60)
        self.w.run("ns.DgShare.Announce()")
        self.assertEqual([self.w.eval("H_out[%d]:sub(1, 6)" % i) for i in (1, 2)], ["1|U|0|", "1|U|1|"])

    def test_announced_inside_the_next_dungeon_goes_out_later(self):
        self.sent()
        self.w.run("ns.S.inInstance = true ns.DgShare.Announce()")
        self.assertEqual(self.w.eval("#H_out"), 0)
        self.w.run("ns.S.inInstance = false")
        self.w.advance(65)
        self.assertEqual(self.w.eval("#H_out"), 1)

    def test_a_partial_run_is_shared_and_a_raid_counts_nights(self):
        self.w.run("""
            local R = ns.gdb.dgChars[ns.myFull or ns.myName]
            R.open = { id = 329, name = "Stratholme", kind = "party", t = 1000, go = 1000, out = 3000, kills = 4, deaths = 0,
                       bosses = { { name = "Timmy the Cruel", t = 2000 } } }
            R.dg[2981] = { name = "Hyjal Summit", runs = 3, best = 900, bosses = {} }
            R.raids = { [2981] = { name = "Hyjal Summit", nights = 1, secs = 9, kills = 0, deaths = 0, wipes = 0, gold = 0, log = {}, bosses = {} } }
            H_raw = nil ns.cfg.share = true
            local real = ns.Exchange.Pieces
            ns.Exchange.Pieces = function(p, raw) H_raw = raw return real(p, raw) end
            ns.DgShare.Announce()
            H_r = ns.DgShare.Unpack(H_raw)
        """)
        self.assertEqual(self.w.eval("H_r.dg[329].runs"), 1)
        self.assertEqual(self.w.eval("H_r.dg[329].bosses['Timmy the Cruel']"), 1)
        self.assertEqual(self.w.eval("H_r.dg[2981].runs"), 1)

    def test_an_older_guildmate_answers_a_hello_with_no_runs_and_shows_nothing_for_it(self):
        from render import addon_from_ref
        self.w.run("H_raw = ns.DgShare.Pack({}) H_n = #ns.Exchange.Pieces('1|U|1|', H_raw)")
        self.assertEqual(self.w.eval("H_n"), 1)
        hello = self.w.eval("ns.Exchange.Pieces('1|U|1|', H_raw)[1]")
        for ref in ("3.10.2", "3.10.4"):
            old = harness.Wow(addon_dir=addon_from_ref(ref))
            old.login()
            old.run(SEED)
            old.run("""GetGuildInfo = function() return 'Dryads' end IsInGuild = function() return true end
                ns.cfg.share = true math.random = function(a) return a and 1 or 0 end H_out = {}
                ns.Wire.Send = function(m, ch, to) if m:sub(1, 6) == '1|U|0|' then H_out[#H_out + 1] = m:sub(1, 6) .. ch .. (to or '') end end""")
            old.run("ns.DgShare.OnMessage(%r, 'Morgrath Ash', 'GUILD')" % hello)
            old.advance(20)
            self.assertEqual(old.eval("H_out[1]"), "1|U|0|WHISPERMorgrath Ash", ref)
            self.assertIsNone(old.eval("next(ns.gdb.dgShared.guild['Morgrath Ash'].dg)"), ref)
            old.run("ns.ChronDungeons.state.who = 'guild' ns.Chronicle.Open('dungeons')")
            old.advance(1)

    WHO = """
        local me = ns.myFull or ns.myName
        local copy = function() return ns.DgShare.Unpack(ns.DgShare.Pack(ns.gdb.dgChars[me])) end
        ns.gdb.dgChars[me].dg[289].gold = 30000
        ns.gdb.dgChars["Otheralt-Realm"] = { class = "MAGE", dg = { [289] = { name = "Scholomance", runs = 3, secs = 900, bosses = {} } } }
        ns.gdb.dgShared = { guild = { ["Morgrath Ash"] = copy() }, allies = { ["Shazzra Vale"] = copy() } }
        ns.gdb.dgShared.guild["Morgrath Ash"].guild = "Dryads"
        function See(who) ns.ChronDungeons.state.who = who return ns.ChronDungeons.Gather() end
        function Tip(who, key)
            local L, rec = {}, See(who)
            local tip = ns.ChronDungeons.WhoTip("Total", ns.ChronDungeons.Shares(rec, false), key)
            if not tip then return "none" end
            local add, line = GameTooltip.AddDoubleLine, GameTooltip.AddLine
            GameTooltip.AddDoubleLine = function(_, a, b) L[#L + 1] = a:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. " = " .. b end
            GameTooltip.AddLine = function(_, a) L[#L + 1] = a end
            tip()
            GameTooltip.AddDoubleLine, GameTooltip.AddLine = add, line
            return table.concat(L, "\\n")
        end"""

    def test_guild_and_allies_count_your_own_characters(self):
        """Joe, 2026-12-22: "Yourself should be included in those shared tallies, I view them as the whole group together"."""
        self.w.run(self.WHO)
        runs = lambda who: self.w.eval(f"See('{who}').runs")
        self.assertEqual(runs("me"), 2)
        self.assertEqual(runs("guild"), 4, "you and Morgrath: the alt isn't known to the guild's log")
        self.assertEqual(runs("allies"), 7, "you, your alt and Shazzra")
        self.assertEqual(runs("circles"), 9)
        self.w.run("ns.cfg.allyAlts = false")
        self.assertEqual(runs("allies"), 4, "your other characters are left out of what allies see")
        self.w.run("IsInGuild = function() return false end GetGuildInfo = function() end")
        self.assertEqual(self.w.eval("See('guild').runs"), 0, "no guild, nobody in it")

    def test_a_total_says_who_it_is_made_of(self):
        self.w.run(self.WHO)
        self.assertEqual(self.w.eval("Tip('me', 'secs')"), "none")
        lines = self.w.eval("Tip('allies', 'runs')").split("\n")
        self.assertEqual(lines[0], "Total")
        self.assertEqual(lines[2], "In all = 7")
        self.assertTrue(lines[3].startswith("Otheralt") and lines[3].endswith("= 3, 43%"), lines)
        self.assertEqual(len(lines), 6)
        self.assertIn("= 15m, ", self.w.eval("Tip('allies', 'secs')"), "short, as the figure over it")
        gold = self.w.eval("Tip('allies', 'gold')")
        self.assertIn("Gold isn't shared: only your own is counted.", gold)
        self.assertNotIn("Shazzra", gold)
        self.assertIn("33% of 6", self.w.eval("Tip('allies', 'rolls')"))


if __name__ == "__main__":
    unittest.main()
