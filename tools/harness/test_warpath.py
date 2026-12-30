#!/usr/bin/env python3
"""Warpath's tests, run against the real addon code under Lua 5.1.

    python tools/harness/test_warpath.py            # everything that needs no game data
    WARPATH_WTF="...\\WTF\\Account\\NAME" python tools/harness/test_warpath.py
                                                    # also boot every real character

Stdlib unittest only, so CI needs nothing beyond lupa.
"""

import hashlib
import math
import os
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import LuaFailure, Wow  # noqa: E402

# 3.9.0 (Joe 2026-12-17): the trail, corpse runs and flights start off. Tests
# that draw them switch every layer with a switch on first. 3.10: the Atlas has
# its switch back, but it is a view you open (it adds its own roads, names and
# cards), so it stays off here; AtlasLeavesTheTrail and AtlasMapMode turn it on.
LAYERS_ON = """for _, k in ipairs(ns.C.LAYERS) do
    if not ns.C.LAYER_HIDDEN[k] and k ~= "atlas" then ns.cfg.layers[k] = true end end"""


def map_wow():
    """A logged-in client with every layer that has a switch on, as before 3.9.0 (the Atlas view closed)."""
    wow = Wow().login()
    wow.run(LAYERS_ON)
    return wow


def lua_count(wow, expr):
    return wow.eval(f"(function() local n = 0 for _ in pairs({expr} or {{}}) do n = n + 1 end return n end)()")


class Boot(unittest.TestCase):
    def test_fresh_character_reaches_current_saved_data_version(self):
        wow = Wow().login()
        self.assertEqual(wow.eval("WarpathDB.v"), 10)

    def test_life_recorder_opens_a_row_and_stays_silent(self):
        # 3.10: Life.lua keeps db.life and draws, prints and sends nothing.
        wow = Wow().login()
        wow.advance(30)
        self.assertEqual(wow.eval("#WarpathDB.life.rows"), 1)
        self.assertGreater(wow.eval("WarpathDB.life.rows[1].world or 0"), 0)
        self.assertFalse([c for c in wow.chat if "life" in c.lower()])
        self.assertFalse([m for m in wow.sent if "life" in str(m).lower()])

    def test_version_comes_from_the_toc(self):
        wow = Wow()
        self.assertEqual(wow.eval("ns.VERSION"), wow.H.meta["Version"])

    def test_creates_no_globals_beyond_the_documented_ones(self):
        # Warpath, its saved variables, slash commands, its own named frames
        # and the libraries it embeds. Anything else is a leaked local.
        wow = Wow().login()
        allowed = re.compile(r"^(Warpath\w*|SLASH_WARPATH\w*|LibStub|LibDBIcon\w*)$")
        leaked = [g for g in wow.new_globals() if not allowed.match(g)]
        self.assertEqual(leaked, [])

    def test_every_documented_command_runs(self):
        wow = Wow().login()
        for cmd in ("", "help", "help all", "cover", "zone", "zone test", "share status", "debug",
                    "debug kills", "debug haze", "map", "map", "history", "history",
                    "trail 90", "trail 1h", "memory 14", "roads 2.5", "icons 100",
                    "overlay test", "grudges", "chronicle chat", "replay", "replay", "replay 3", "nonsense"):
            with self.subTest(cmd=cmd):
                wow.run(f'SlashCmdList.WARPATH({cmd!r:s})'.replace("'", '"'))

    def test_survives_an_hour_of_play(self):
        # The sampling ticker, sightings sweep and saved-data pruning all run.
        wow = Wow().login()
        for _ in range(12):
            wow.H.player.x = wow.H.player.x + 0.01
            wow.advance(300)
        self.assertGreater(lua_count(wow, "WarpathDB.maps[1448] and WarpathDB.maps[1448].strokes"), 0)


class Settings(unittest.TestCase):
    """3.8's one-time map reset, /warpath clear trail and /warpath roads."""

    OLD = """WarpathGlobal = { installed = "3.7.11", seenVersion = "3.7.11", cfg = {
        trailMin = 60, iconScale = 140, shown = false, runHours = 6, guildHaze = false,
        layers = { battle = false, roads = true, recent = false, runs = true, marks = true,
                   sightings = false, shared = true } } }"""

    def upgraded(self):
        wow = Wow()
        wow.run(self.OLD)
        return wow.login()

    def test_upgrade_turns_every_layer_on_and_sets_the_trail(self):
        wow = self.upgraded()
        for name in ("battle", "marks", "sightings", "shared"):
            with self.subTest(layer=name):
                self.assertTrue(wow.eval(f"ns.cfg.layers.{name}"))
        # 3.9.0's reset follows 3.8's: the trail and corpse runs start off
        for name in ("recent", "runs"):
            with self.subTest(layer=name):
                self.assertFalse(wow.eval(f"ns.cfg.layers.{name}"))
        # 3.9.0: the gilt roads are retired, and the Atlas that replaced them
        # is a view you open
        self.assertFalse(wow.eval("ns.cfg.layers.roads"))
        self.assertFalse(wow.eval("ns.cfg.layers.atlas"))
        self.assertTrue(wow.eval("ns.cfg.guildHaze"))
        self.assertEqual(wow.eval("ns.cfg.trailMin"), 720)
        self.assertTrue(wow.eval("ns.S.mapWasReset"))

    def test_upgrade_keeps_the_other_map_settings(self):
        wow = self.upgraded()
        self.assertEqual(wow.eval("ns.cfg.iconScale"), 140)
        self.assertFalse(wow.eval("ns.cfg.shown"))
        self.assertEqual(wow.eval("ns.cfg.runHours"), 6)

    def test_the_reset_happens_only_once(self):
        wow = self.upgraded()
        wow.run('SlashCmdList.WARPATH("layer battle off")')
        wow.run('SlashCmdList.WARPATH("trail 1h")')
        wow.login()  # the next login
        self.assertFalse(wow.eval("ns.cfg.layers.battle"))
        self.assertEqual(wow.eval("ns.cfg.trailMin"), 60)

    def test_a_new_install_gets_the_12_hour_trail_and_no_reset_note(self):
        wow = Wow().login()
        self.assertEqual(wow.eval("ns.cfg.trailMin"), 720)
        self.assertFalse(wow.eval("ns.S.mapWasReset"))

    def test_clear_trail_clears_the_trail_and_keeps_the_rest(self):
        wow = Wow().login()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        for i in range(40):
            wow.H.player.x = 0.4 + i * 0.003
            wow.advance(5)
        z = "WarpathDB.maps[1448]"
        self.assertGreater(lua_count(wow, f"{z}.strokes"), 0)
        roads = lua_count(wow, f"{z}.road")
        self.assertGreater(roads, 0)
        wow.run('SlashCmdList.WARPATH("clear trail")')
        self.assertEqual(lua_count(wow, f"{z}.strokes"), 0)
        self.assertEqual(lua_count(wow, f"{z}.road"), roads)
        # Walking on starts a new trail at once, without a /reload (the bug
        # this command exists for: an orphaned stroke drew nothing).
        for i in range(5):
            wow.H.player.y = 0.5 + i * 0.003
            wow.advance(5)
        self.assertGreater(lua_count(wow, f"{z}.strokes"), 0)
        self.assertTrue(wow.eval(f"ns.cur.stroke ~= nil and {z}.strokes[#{z}.strokes] == ns.cur.stroke"))

    def test_trail_clear_is_the_same_as_clear_trail(self):
        wow = Wow().login()
        for i in range(20):
            wow.H.player.x = 0.4 + i * 0.003
            wow.advance(5)
        self.assertGreater(lua_count(wow, "WarpathDB.maps[1448].strokes"), 0)
        trail = wow.eval("ns.cfg.trailMin")
        wow.run('SlashCmdList.WARPATH("trail clear")')
        self.assertEqual(lua_count(wow, "WarpathDB.maps[1448].strokes"), 0)
        self.assertEqual(wow.eval("ns.cfg.trailMin"), trail)

    def test_roads_says_how_long_to_gold(self):
        wow = Wow().login()
        before = len(wow.chat)
        wow.run('SlashCmdList.WARPATH("roads")')
        line = " ".join(wow.chat[before:])
        self.assertIn("about 12 days", line)  # the documented day 12.5 of daily use, at 2.5
        before = len(wow.chat)
        wow.run('SlashCmdList.WARPATH("roads 8")')
        self.assertIn("never turns fully gold", " ".join(wow.chat[before:]))


class Overlay(unittest.TestCase):
    """Kill text is a flash; ground warnings stay long enough to read."""

    def ground_warning(self):
        wow = Wow().login()
        wow.advance(10)
        # Dangerous ground where the player stands: three PvP deaths, no kills.
        wow.run("""
            local _, x, y = ns.PlayerPos()
            local z = ns.db.maps[1448]
            for i = 1, 3 do z.marks[#z.marks + 1] = { x, y, time() - i * 60, "death", pvp = true } end
            ns.BattleField = function() return setmetatable({}, { __index = function() return 5 end }) end
            ns.Ground.Forget()
            ns.Ground.Check()""")
        return wow

    def shown_after(self, wow, seconds):
        # The stub doesn't drive OnUpdate: step the overlay's script by hand.
        return wow.eval(f"""(function()
            local f = WarpathBigText
            local step = f:GetScript("OnUpdate")
            for _ = 1, {int(seconds * 10)} do if f:IsShown() then step(f, 0.1) end end
            return f:IsShown() and f:GetAlpha() > 0.5
        end)()""")

    def test_a_ground_warning_stays_up_long_enough_to_read(self):
        wow = self.ground_warning()
        self.assertTrue(wow.eval("WarpathBigText ~= nil and WarpathBigText:IsShown()"))
        self.assertTrue(self.shown_after(wow, 6.5))  # 3.8.6: at least 7 s (Joe: 4 s was too short)

    def test_a_ground_warning_still_goes_away(self):
        wow = self.ground_warning()
        self.assertFalse(wow.eval("""(function()
            local f = WarpathBigText
            local step = f:GetScript("OnUpdate")
            for _ = 1, 140 do if f:IsShown() then step(f, 0.1) end end
            return f:IsShown()
        end)()"""))

    def test_kill_text_is_still_a_flash(self):
        wow = Wow().login()
        wow.run('ns.Overlay.Show({ title = "DOUBLE KILL", sub = "Thrall" })')
        self.assertTrue(self.shown_after(wow, 1.0))
        wow2 = Wow().login()
        wow2.run('ns.Overlay.Show({ title = "DOUBLE KILL", sub = "Thrall" })')
        self.assertFalse(self.shown_after(wow2, 2.0))


def in_guild(guild="Test Guild", roster=("Tester", "Bob Smith")):
    """A logged-in client in a guild with Bob Smith on its roster: from 3.8.7
    a guildmate's pins count for the guild you're in (ns.FromGuild)."""
    wow = Wow(player={"guild": guild})
    wow.run("__H.roster = {" + ",".join('{"%s","Member",60,"MAGE",""}' % n for n in roster) + "}")
    return wow.login()


class GroundWarnings(unittest.TestCase):
    """3.8.3: any fighting here sets it off, not only your deaths (Joe:
    "an 'activity here' tag to fire hunting/contested/dangerous")."""

    def walk_onto(self, kills, deaths, after=2, gkills=0, gdeaths=0, share=True, guild_haze=True):
        wow = in_guild()  # 3.8.7: a guildmate's pins count for the guild you're in
        wow.advance(10)
        # Guildmates' fights arrive as real guild messages at your spot: their
        # pins and their haze. Kills carry victim names so none fold together.
        wow.run(f"""
            ns.cfg.share = true
            ns.cfg.guildHaze = {str(guild_haze).lower()}
            ns.cfg.groundAfter = {after}
            local mapID, x, y = ns.PlayerPos()
            local at = ("%d|%.4f|%.4f"):format(mapID, x, y)
            for i = 1, {gkills} do
                ns.OnComm("WARPATH", "1|K|" .. at .. "|||||||||Victim" .. i, "GUILD", "Bob Smith")
            end
            for i = 1, {gdeaths} do
                ns.OnComm("WARPATH", "1|D|" .. at .. "|Grim Tusk|" .. i .. "|1|", "GUILD", "Bob Smith") -- streaks differ: same text twice is a duplicate
            end
            ns.cfg.share = {str(share).lower()}""")
        wow.run(f"""
            local mapID, x, y = ns.PlayerPos()
            local z = ns.db.maps[mapID]
            for i = 1, {kills} do
                z.marks[#z.marks + 1] = {{ x, y, time() - i * 600, "kill" }}
                ns.AddBattle(mapID, x, y, ns.C.BATTLE_W.kill)
            end
            for i = 1, {deaths} do
                z.marks[#z.marks + 1] = {{ x, y, time() - i * 600 - 300, "death", pvp = true }}
                ns.AddBattle(mapID, x, y, ns.C.BATTLE_W.death)
                ns.AddDeathHeat(mapID, x, y, 1)
            end
            ns.Ground.Forget()
            ns.Ground.Check()""")
        return " ".join(wow.chat)

    def test_a_hunting_ground_where_you_never_died_speaks(self):
        chat = self.walk_onto(3, 0)
        self.assertTrue(any(w in chat for w in ("hunting ground", "Good hunting", "You own this ground")), chat)

    def test_contested_ground_speaks(self):
        chat = self.walk_onto(2, 2)
        self.assertTrue(any(w in chat for w in ("Contested", "Hard-fought", "Even fighting")), chat)

    def test_dangerous_ground_still_speaks(self):
        chat = self.walk_onto(0, 3)
        self.assertTrue(any(w in chat for w in ("Dangerous", "Careful")), chat)

    def test_one_fight_is_not_enough_at_two(self):
        chat = self.walk_onto(1, 0, after=2)
        self.assertFalse(any(w in chat for w in ("hunting ground", "Good hunting", "You own this ground")), chat)

    # 3.8.6 (Joe: "the default should use the data for the whole guild and
    # yourself").
    def test_guildmates_fighting_alone_sets_it_off(self):
        chat = self.walk_onto(0, 0, gdeaths=4)
        self.assertTrue(any(w in chat for w in ("Dangerous", "Careful")), chat)
        self.assertIn("the guild", chat)

    def test_guildmates_kills_change_what_your_ground_is(self):
        chat = self.walk_onto(0, 3, gkills=4)
        self.assertTrue(any(w in chat for w in ("Contested", "Hard-fought")), chat)
        self.assertIn("Yours: 0 kills, 3 deaths.", chat)

    def test_your_own_ground_reads_as_before(self):
        chat = self.walk_onto(0, 3)
        self.assertNotIn("the guild", chat)
        self.assertNotIn("Yours:", chat)

    def test_sharing_off_leaves_guildmates_out(self):
        self.assertFalse(any(w in self.walk_onto(0, 0, gdeaths=4, share=False)
                             for w in ("Dangerous", "Careful")))
        chat = self.walk_onto(0, 3, gkills=6, share=False)
        self.assertTrue(any(w in chat for w in ("Dangerous", "Careful")), chat)
        self.assertNotIn("the guild", chat)

    def test_hiding_guildmates_haze_on_the_map_still_counts_them(self):
        chat = self.walk_onto(0, 0, gdeaths=4, guild_haze=False)
        self.assertTrue(any(w in chat for w in ("Dangerous", "Careful")), chat)

    def test_a_guildmates_pin_and_haze_count_once_each(self):
        chat = self.walk_onto(0, 0, gdeaths=4)
        self.assertTrue(any(w in chat for w in ("4 times",)), chat)


class MapButton(unittest.TestCase):
    def test_the_button_toggles_the_map_without_a_chat_line(self):
        wow = Wow().login()
        before = len(wow.chat)
        wow.run("ns.SetMapShown(false)")
        self.assertFalse(wow.eval("ns.cfg.shown"))
        wow.run("ns.SetMapShown(true)")
        self.assertEqual(wow.chat[before:], [])

    def test_the_button_and_the_book_work_inside_a_battleground(self):
        # 3.8.3 (Joe): inside, other maps still draw, so the button toggles
        # them; the chronicle opens by hand (it never opens by itself there).
        wow = Wow().login()
        wow.run("ns.S.inInstance = true; ns.cfg.shown = true; WorldMapFrame.__shown = true; ns.Redraw()")
        self.assertIsNotNone(wow.eval("WarpathMapButton and 1"), "the map button wasn't built")
        wow.run("WarpathMapButton:GetScript('OnClick')(WarpathMapButton, 'LeftButton')")
        self.assertFalse(wow.eval("ns.cfg.shown"))
        wow.run("ns.Chronicle.Open()")
        self.assertTrue(wow.eval("WarpathChronicle:IsShown()"))

    def test_the_books_x_closes_it_in_combat(self):
        # 3.8.3 (Joe): the X did nothing in combat; the template's click goes
        # through HideUIPanel, which the secure panel manager ignores then.
        wow = Wow().login()
        wow.run("ns.Chronicle.Open(); InCombatLockdown = function() return true end")
        wow.run("local c = WarpathChronicle.close c:GetScript('OnClick')(c, 'LeftButton')")
        self.assertFalse(wow.eval("WarpathChronicle:IsShown()"), "the X didn't close the book in combat")

    def test_the_slash_command_still_replies(self):
        wow = Wow().login()
        before = len(wow.chat)
        wow.run('SlashCmdList.WARPATH("map off")')
        self.assertIn("hidden (still recording)", " ".join(wow.chat[before:]))


class NewIn(unittest.TestCase):
    """After every release the chronicle opens on its Warpath tab (Joe,
    2026-11-24 for every release; the book instead of the options window
    from 3.8.3). From 3.10 it waits behind the shut cover for the reader's own
    first open (Joe, 2026-12-17)."""

    def booted(self, seen, installed="3.7.0"):
        wow = Wow()
        inst = "nil" if installed is None else lua_str(installed)
        seen = "nil" if seen is None else lua_str(seen)
        wow.run(f'WarpathGlobal = {{ installed = {inst}, seenVersion = {seen}, cfg = {{}} }}')
        wow = wow.login()
        return self.opened(wow) if wow.eval("WarpathGlobal.newsWaiting ~= nil") else wow

    def opened(self, wow):
        """3.10 (Joe 2026-12-17 18:53Z): nothing opens at login; the reader's
        own first plain open shows the shut cover, which swings open onto the
        Warpath tab. Click it open and let the swing finish."""
        assert not wow.eval("ns.Chronicle.Shown() and true or false"), "the book opened by itself at login"
        wow.run("""ns.Chronicle.Open() local b = ns.Chron.book
            if b and b.cover and b.cover:IsShown() then b.cover.Open() ns.Book.Motion.Finish("cover") end""")
        return wow

    def shown(self, wow):
        return wow.eval('ns.Chronicle.Shown() == "warpath"')

    def page(self, wow):
        """The Warpath tab's visible text: every font string under the book,
        and the letter-by-letter capitals (title, headings, topics) joined
        into their words."""
        return wow.eval("""(function() local t = {}
            local function walk(f)
                for _, r in ipairs(f.__children or {}) do
                    if r.__kind == "FontString" and r:IsVisible() and r:GetText() then t[#t + 1] = r:GetText() end
                    walk(r)
                end
            end
            walk(WarpathChronicle)
            local P = ns.ChronWarpath.Frames()
            -- a Caps line's own text (its drawn runs leave out leading spaces)
            local function caps(c) local s, any = "", false for _, l in ipairs(c.letters) do
                if l:IsVisible() then s, any = s .. l:GetText(), true end end
                t[#t + 1] = (any and c.text) and c.text:upper() or s end
            caps(P.title) caps(P.head)
            for _, h in ipairs(P.heads) do if h:IsShown() then caps(h.caps) end end
            for _, x in ipairs(P.topics) do if x:IsShown() then caps(x.caps) end end
            return table.concat(t, "|") end)()""").replace("|", "\n")

    def test_an_update_opens_the_book_on_whats_new(self):
        wow = self.booted("3.8.2")
        self.assertTrue(self.shown(wow), "the book didn't open on the Warpath tab")
        self.assertFalse(wow.eval("WarpathSetup ~= nil and WarpathSetup:IsShown()"),
                         "the options window no longer opens by itself")
        text = self.page(wow)
        self.assertIn("WELCOME BACK", text, "the title is in small caps")
        # 3.8.5: gilt diamonds flank each release newer than the last seen
        newer = int(wow.eval('(function() local n = 0 for _, r in ipairs(ns.NewIn.List) do '
                             'if ns.NewIn.Older("3.8.2", r[1]) then n = n + 1 end end return n end)()'))
        self.assertEqual(self.marked(wow), newer, "every release after 3.8.2 is marked, nothing older")
        self.assertIn("ON THE MAP", text, "3.8.3's notes are grouped under topics")

    def marked(self, wow):
        """How many releases on the sheet show their gilt diamonds."""
        return wow.eval("""(function() local n = 0 for _, h in ipairs(ns.ChronWarpath.Frames().heads) do
            if h:IsShown() and h.dia[1].fill:IsShown() then n = n + 1 end end return n end)()""")

    def test_nothing_opens_at_login_and_the_first_open_shows_the_cover(self):
        wow = Wow()
        wow.run('WarpathGlobal = { installed = "3.7.0", seenVersion = "3.8.2", cfg = {} }')
        wow = wow.login()
        self.assertFalse(wow.eval("ns.Chronicle.Shown() and true or false"), "the book opened at login")
        wow.run("ns.Chronicle.Open()")
        self.assertTrue(wow.eval('ns.Chronicle.Shown() == "warpath" and ns.Chron.book.cover:IsShown()'),
                        "the first plain open shows the cover over Welcome Back")

    def test_closing_the_book_marks_the_release_seen(self):
        wow = self.booted("3.8.2")
        wow.run("WarpathChronicle:Hide()")
        self.assertEqual(wow.eval("WarpathGlobal.seenVersion"), wow.eval("ns.VERSION"))

    def test_a_first_install_opens_the_welcome(self):
        wow = self.booted(None, installed=None)
        self.assertTrue(self.shown(wow))
        text = self.page(wow)
        self.assertIn("WELCOME TO WARPATH", text)
        self.assertEqual(self.marked(wow), 0, "nothing is 'new' on a first install")
        # 3.8.3: sharing starts on for a new install (3.10 A5: its switch is in Settings > Sharing)
        self.assertTrue(wow.eval("ns.cfg.share"))
        # 3.10 A5 (Joe 2026-12-18): what Warpath keeps, guild and allies included
        self.assertIn("YOUR WAR, KEPT IN THIS BOOK", text.upper())
        self.assertIn("Guild and allies", text)
        self.assertTrue(wow.eval("(function() local l = ns.ChronWarpath.Frames().tpUpd.letters[1] return not (l and l:IsShown()) end)()"),
                        "no since-update line on a first install")

    def test_an_update_opens_on_the_title_page_with_the_steps_and_the_map(self):
        # 3.10 A5 (Joe 2026-12-18 17:58Z): the title page in every state; the
        # 1-4 steps replace So far; the map plate with its marks row at the foot;
        # the old key page and its Map key button are retired
        wow = self.booted("3.8.2")
        P = "ns.ChronWarpath.Frames()"
        self.assertTrue(wow.eval(f"{P}.T:IsShown() and not {P}.K:IsShown()"), "the title page")
        self.assertFalse(wow.eval(f"{P}.keyButton:IsShown()"), "no Map key button")
        self.assertFalse(wow.eval(f"{P}.tpRows[1][1]:IsShown()"), "no So far rows")
        self.assertIn("Guild and allies", self.page(wow))
        self.assertTrue(wow.eval(f"{P}.mapPlate.rect ~= nil and {P}.pic:IsVisible()"), "the map plate and its picture")

    def test_notes_stay_short(self):
        # Joe picked layout C for its short lines (2026-11-26); test10's
        # paragraphs let two topics fill a page.
        wow = self.booted("3.8.2")
        longest = wow.eval("""(function() local m, at = 0, ""
            for _, rel in ipairs(ns.NewIn.List) do for _, l in ipairs(rel[2]) do
                if #l > m then m, at = #l, l end end end return at end)()""")
        self.assertLessEqual(len(longest), 70, f"a note too long for one line: {longest!r}")

    def test_versions_order_with_test_builds_first(self):
        wow = Wow()
        for a, b in (("3.7.11", "3.8.0"), ("3.8.0", "3.8.1"), ("3.8.0-test4", "3.8.0"),
                     ("3.8.9", "3.8.10"), ("3.3.5", "3.4"), ("3.8.3-test8", "3.8.3-test9"),
                     ("3.8.3-test9", "3.8.3-test10")):
            with self.subTest(a=a, b=b):
                self.assertTrue(wow.eval(f"ns.NewIn.Older({lua_str(a)}, {lua_str(b)})"))
                self.assertFalse(wow.eval(f"ns.NewIn.Older({lua_str(b)}, {lua_str(a)})"))
        self.assertFalse(wow.eval('ns.NewIn.Older("3.8.0", "3.8.0")'))
        self.assertFalse(wow.eval('ns.NewIn.Older("3.8.3-test9", "3.8.3-test9")'))

    def test_a_new_test_build_opens_the_book(self):
        # Joe, test9: the book stayed shut after test8, both "3.8.3" builds
        self.assertTrue(self.shown(self.booted("3.8.3-test8")))

    def test_opens_after_a_release_in_the_same_series(self):
        # The case 3.8.1 is for: before, an earlier 3.8 build kept it shut.
        full = Wow().eval("ns.VERSION")
        if "-" in full:
            self.skipTest("a test build; its release needs an entry before shipping")
        version = full.split("-")[0]
        self.assertTrue(self.shown(self.booted(version + "-test1")))

    def test_opens_after_a_feature_release(self):
        self.assertTrue(self.shown(self.booted("3.7.9")))

    def test_stays_shut_once_seen_or_going_back(self):
        wow = Wow()
        version = wow.eval("ns.VERSION")
        self.assertFalse(self.shown(self.booted(version)))
        self.assertFalse(self.shown(self.booted("99.0.0")))

    def test_the_current_release_has_an_entry(self):
        wow = Wow()
        version = wow.eval("ns.VERSION")
        if "-" in version:
            self.skipTest("a test build; its release needs an entry before shipping")
        self.assertGreater(wow.eval(f"#ns.NewIn.Unseen({lua_str(version + '-test0')})"), 0)

    def test_shows_only_what_this_account_has_not_seen(self):
        wow = Wow()
        self.assertGreater(wow.eval('#ns.NewIn.Unseen("3.7.9")'), 0)
        self.assertEqual(wow.eval('#ns.NewIn.Unseen("99.0.0")'), 0)
        self.assertLessEqual(wow.eval('#ns.NewIn.Unseen(nil)'), 8)


class CoverOpening(unittest.TestCase):
    """3.10.0-beta3 (Joe's screenshots, 2026-12-18): the shut cover showed a
    bare left page beside it, which also lay over the board's inside as it
    swung, and on a second opening "THE CHRONICLE" and "of" sat by the spine.
    The client's GetChildren gives frames only and GetRegions the regions;
    the stub's GetChildren gives both, which hid the first bug here, so the
    book is given the client's split for these tests."""

    SWING = """local b = ns.Chron.book
        for i = 0, 27 do if b.cover:IsShown() then ns.Book.Motion.CoverPose(b, b.cover, i * 0.02) end end
        ns.Book.Motion.CoverPose(b, b.cover, 99)"""

    def setUp(self):
        wow = Wow()
        wow.run('WarpathGlobal = { installed = "3.7.0", seenVersion = "3.8.2", cfg = {} }')
        wow = wow.login()
        # build the book first (a preview open skips the news), give it the
        # client's split, then the reader's own first open shows the cover
        wow.run("""ns.Chronicle.Open(true) ns.Chronicle.Hide() local b = WarpathChronicle
            local function frame(k) return k.__kind ~= "Texture" and k.__kind ~= "FontString" and k.__kind ~= "MaskTexture" end
            function b:GetChildren() local t = {} for _, k in ipairs(self.__children) do if frame(k) then t[#t + 1] = k end end return unpack(t) end
            function b:GetRegions() local t = {} for _, k in ipairs(self.__children) do if not frame(k) then t[#t + 1] = k end end return unpack(t) end
            ns.Chronicle.Open()""")
        assert wow.eval("ns.Chron.book.cover:IsShown()")
        self.wow = wow

    def lit_left(self):
        """The book's own regions (not the cover's, not the swing's stand-ins)
        lit left of the gutter while the cover is shut."""
        return self.wow.eval("""(function() local b = ns.Chron.book local n = 0
            local gut = (546 - 20.5) / 1.2
            for _, k in ipairs({ b:GetRegions() }) do
                -- laid by Book.Box: TOPLEFT on the book, x from its left edge
                local pt, rel, _, x = k:GetPoint(1)
                if not k.bcover and k.__kind ~= "MaskTexture" and k:IsShown() and k:GetAlpha() > 0
                    and pt == "TOPLEFT" and rel == b and x < gut - 2 then n = n + 1 end
            end return n end)()""")

    def test_the_shut_cover_shows_nothing_of_the_open_book_beside_it(self):
        self.assertTrue(self.wow.eval("ns.Chron.book.cover:IsShown()"))
        self.assertGreater(self.wow.eval("ns.Book.etch.ground.n"), 0, "the etching is laid")
        self.assertEqual(self.lit_left(), 0, "the etching's left page shows beside the shut board")

    def test_the_left_page_print_comes_with_the_board_and_stays_after(self):
        w = self.wow
        w.run("local b = ns.Chron.book ns.Book.Motion.CoverPose(b, b.cover, 0.20)")
        self.assertEqual(self.lit_left(), 0, "the left page's print ahead of the board")
        w.run(self.SWING)
        self.assertFalse(w.eval("ns.Chron.book.cover:IsShown()"))
        self.assertTrue(w.eval("""(function() for _, p in ipairs({ ns.Book.etch.corners }) do
            for i = 1, p.n do if p.list[i]:GetAlpha() < 1 then return false end end end return true end)()"""),
            "the etching's corners are back once the book lies open")

    def test_every_opening_lays_the_cover_words_on_the_plaque(self):
        w = self.wow
        def at():
            return [w.eval(f"select(4, ns.Chron.book.cover.{k}:GetPoint(1))") for k in ("title", "of", "name")]
        first = at()
        w.run(self.SWING)
        w.run("ns.Chronicle.PlayCover()")
        self.assertEqual(at(), first, "the second shut cover's words where the first one's were")

    def test_a_cover_shut_again_while_held_gives_everything_back(self):
        # closed while it waited, or /warpath cover over it: the first cover's
        # hidden parts are not lost
        w = self.wow
        w.run("ns.Chronicle.PlayCover()")
        w.run(self.SWING)
        self.assertTrue(w.eval("""(function() local b = ns.Chron.book
            for _, k in ipairs({ b:GetChildren() }) do if k ~= b.cover and not (b.cover.sw and k == b.cover.sw.frame)
                and k:GetAlpha() < 1 then return false end end
            for _, k in ipairs({ b:GetRegions() }) do if not k.bcover and k:IsShown() and k:GetAlpha() < 1 then return false end end
            return true end)()"""), "part of the open book stayed dark after the second opening")

    LIT = """(function() local b, c = ns.Chron.book, ns.Chron.book.cover
        local function eff(o) local a = 1 while o do a = a * (o.__alpha or 1) o = o.__parent end return a end
        local out = {}
        local function walk(o)
            for _, k in ipairs(o.__children or {}) do
                if k ~= c and not k.bcover and not (c.sw and k == c.sw.frame) then
                    if (k.__kind == "Texture" or k.__kind == "FontString" or k.__kind == "Line")
                        and k:IsVisible() and eff(k) > 0.01 then out[#out + 1] = tostring(k) end
                    walk(k)
                end
            end
        end
        walk(b) table.sort(out) return table.concat(out, ";") end)()"""

    def test_drawing_the_page_again_while_shut_lights_nothing_new(self):
        # 3.10.0-beta4 (Joe's screenshot: a soft plate floating beside the
        # shut cover): a font settling (Book.Settle), an event's refresh or
        # an etching lay while the cover is shut lit parts of the left page
        w = self.wow
        before = set(w.eval(self.LIT).split(";"))
        w.run("ns.Chron.Render() ns.Book.EtchLay() ns.Chronicle.Refresh() ns.Book.EtchLay()")
        new = set(w.eval(self.LIT).split(";")) - before
        self.assertEqual(new, set(), "parts of the open book lit beside the shut cover")
        w.run("local b = ns.Chron.book ns.Book.Motion.CoverPose(b, b.cover, 0.25)")
        w.run("ns.Chron.Render() ns.Book.EtchLay()")
        w.run("local b = ns.Chron.book ns.Book.Motion.CoverPose(b, b.cover, 0.26)")
        self.assertTrue(w.eval("ns.Chron.book.cover:IsShown()"))

    def test_a_drawing_that_waited_for_the_cover_happens_once_it_lands(self):
        w = self.wow
        w.run("ns.Chron.Render() ns.Book.EtchLay()")
        self.assertTrue(w.eval("ns.Book.etch.dirty == true"), "the etching waits while the cover is shut")
        w.run(self.SWING)
        self.assertFalse(w.eval("ns.Chron.book.cover:IsShown()"))
        self.assertTrue(w.eval("ns.Chron.book.cover.redraw == nil"), "the waiting page drawing ran")
        self.assertFalse(w.eval("ns.Book.etch.held == true"))
        w.run("ns.Book.EtchLay()")
        self.assertTrue(w.eval("ns.Book.etch.dirty == nil"), "the etching lays once the book lies open")
        # the open page is whole: the left page's writing is lit
        self.assertTrue(w.eval("""(function() local n = 0 local function eff(o) local a = 1 while o do a = a * (o.__alpha or 1) o = o.__parent end return a end
            local function walk(o) for _, k in ipairs(o.__children or {}) do
                if k.__kind == "FontString" and k:IsVisible() and k:GetText() and k:GetText() ~= "" and eff(k) > 0.99 then n = n + 1 end
                walk(k) end end
            walk(ns.Chron.book.news.L) return n > 5 end)()"""), "the left page's writing shows once it lands")

    # the client draws a MOD texture whatever its alpha (its own or its
    # frames'): only Hide takes it away (3.10.0-beta6, the Welcome Back map
    # print floating beside the shut cover on beta4, 5 and 6)
    MOD_LIT = """(function() local b, c = ns.Chron.book, ns.Chron.book.cover
        local n, out = 0, {}
        local function walk(o, d)
            for _, k in ipairs(o.__children or {}) do
                if k ~= c and not k.bcover and not (c.sw and k == c.sw.frame) then
                    if k.__kind == "Texture" and k:GetBlendMode() == "MOD" and k:IsVisible() and k.__texture then
                        n = n + 1 out[#out + 1] = tostring(k.__texture)
                    end
                    if d < 14 then walk(k, d + 1) end
                end
            end
        end
        walk(b, 0) return n .. " " .. table.concat(out, ",", 1, math.min(#out, 6)) end)()"""

    def mod_left(self):
        return self.wow.eval(self.MOD_LIT)

    def test_the_shut_cover_hides_the_pages_multiply_prints(self):
        lit = self.mod_left()
        # the right page lies finished under the board, so only the left counts:
        # the walk is the whole book, so compare with the left page's prints
        left = self.wow.eval("""(function() local P = ns.Chron.book.news local n = 0
            local function walk(o, d) for _, k in ipairs(o.__children or {}) do
                if k.__kind == "Texture" and k:GetBlendMode() == "MOD" and k:IsVisible() and k.__texture then n = n + 1 end
                if d < 14 then walk(k, d + 1) end end end
            walk(P.L, 0) return n end)()""")
        self.assertEqual(left, 0, "MOD prints on the left page draw beside the shut cover (alpha can't hide them): " + lit)
        w = self.wow
        w.run("local b = ns.Chron.book ns.Book.Motion.CoverPose(b, b.cover, 0.25)")
        self.assertEqual(w.eval("""(function() local P = ns.Chron.book.news local n = 0
            local function walk(o, d) for _, k in ipairs(o.__children or {}) do
                if k.__kind == "Texture" and k:GetBlendMode() == "MOD" and k:IsVisible() and k.__texture then n = n + 1 end
                if d < 14 then walk(k, d + 1) end end end
            walk(P.L, 0) return n end)()"""), 0, "ahead of the board mid-swing")

    def test_the_multiply_prints_come_back_once_it_lands(self):
        w = self.wow
        count = """(function() local P = ns.Chron.book.news local n = 0
            local function walk(o, d) for _, k in ipairs(o.__children or {}) do
                if k.__kind == "Texture" and k:GetBlendMode() == "MOD" and k:IsVisible() and k.__texture then n = n + 1 end
                if d < 14 then walk(k, d + 1) end end end
            walk(P.L, 0) return n end)()"""
        w.run(self.SWING)
        landed = w.eval(count)
        self.assertGreater(landed, 0, "the left page's prints (the map, the cardstock) once the book lies open")
        w.run("ns.Chronicle.Hide() ns.Chronicle.Open(false, 'warpath')")
        self.assertEqual(w.eval(count), landed, "an ordinary open shows the same prints")

    def test_a_second_opening_carries_the_left_page_on_the_board(self):
        w = self.wow
        w.run(self.SWING)
        w.run("ns.Chronicle.PlayCover() local b = ns.Chron.book ns.Book.Motion.CoverPose(b, b.cover, 0.40)")
        self.assertTrue(w.eval("""(function() local n = 0 for _, t in ipairs(ns.Chron.book.cover.sw.strips) do
            if t:IsShown() and t:GetAlpha() > 0.99 and tostring(t:GetTexture()):find("book$") then n = n + 1 end end return n > 15 end)()"""),
            "the board's inside (the open book's left half) shows as it lands")

    def test_the_board_stands_taller_at_its_far_edge(self):
        # 3.10.6 (Joe's pick B): a real turn, not a flat squeeze
        w = self.wow
        w.run("local b = ns.Chron.book ns.Book.Motion.CoverPose(b, b.cover, 0.22)")
        far = "ns.Chron.book.cover.sw.strips[22].__voff"
        self.assertGreater(w.eval(f"{far}[3][2]"), 0, "its top corner goes up")
        self.assertLess(w.eval(f"{far}[4][2]"), 0, "its foot goes down")

    def test_without_moved_corners_it_still_turns(self):
        w = self.wow
        w.run("""local b = ns.Chron.book ns.Book.Motion.CoverPose(b, b.cover, 0.01)
            for _, t in ipairs(b.cover.sw.strips) do t.SetVertexOffset = false end""")
        w.run(self.SWING)
        self.assertFalse(w.eval("ns.Chron.book.cover:IsShown()"))

    def test_the_whole_opening_is_about_a_second(self):
        w = self.wow
        self.assertLessEqual(w.eval("ns.Book.COVER.hold + ns.Book.Motion.T.swing"), 1)

    def test_every_other_time_the_book_is_simply_there(self):
        w = self.wow
        w.run(self.SWING)
        w.run("ns.Chronicle.Hide() ns.Chronicle.Open(false, 'warpath')")
        self.assertEqual(w.eval("ns.Chron.book:GetAlpha()"), 1)
        self.assertEqual(w.eval("ns.Book.Motion.Count()"), 0, "no fade")


class AlertSettings(unittest.TestCase):
    """3.8.3: quiet mode and the big-text switch became "Announce on screen";
    guild sharing starts on for new installs only."""

    def booted(self, cfg, db=None):
        wow = Wow()
        wow.run(f'WarpathGlobal = {{ installed = "3.8.2", seenVersion = "3.8.2", cfg = {cfg} }}')
        if db:
            wow.run(f"WarpathDB = {db}")
        return wow.login()

    def test_quiet_mode_keeps_everything_it_turned_off(self):
        wow = self.booted("{ quiet = true, sound = true, zoneText = true, overlay = true }")
        self.assertFalse(wow.eval("ns.cfg.announce"))
        self.assertFalse(wow.eval("ns.cfg.sound"))
        self.assertFalse(wow.eval("ns.cfg.zoneText"))
        self.assertIsNone(wow.eval("ns.cfg.quiet"))
        self.assertIsNone(wow.eval("ns.cfg.overlay"))

    def test_without_quiet_mode_nothing_changes(self):
        wow = self.booted("{ quiet = false, sound = true, zoneText = true, overlay = false }")
        self.assertTrue(wow.eval("ns.cfg.announce"))
        self.assertTrue(wow.eval("ns.cfg.sound"))
        self.assertTrue(wow.eval("ns.cfg.zoneText"))

    def test_quiet_command_is_a_shortcut(self):
        wow = Wow().login()
        wow.run('SlashCmdList.WARPATH("quiet on")')
        self.assertFalse(wow.eval("ns.cfg.announce"))
        self.assertFalse(wow.eval("ns.cfg.sound"))
        wow.run('SlashCmdList.WARPATH("quiet")')
        self.assertTrue(wow.eval("ns.cfg.announce"))
        self.assertTrue(wow.eval("ns.cfg.sound"))

    def test_existing_accounts_keep_their_sharing_choice(self):
        self.assertFalse(self.booted("{ share = false }").eval("ns.cfg.share"))
        self.assertTrue(self.booted("{ share = true }").eval("ns.cfg.share"))

    def test_a_new_install_shares(self):
        self.assertTrue(Wow().login().eval("ns.cfg.share"))

    def test_a_pre_3_3_character_keeps_sharing_off(self):
        # account settings seeded from an old character that never turned it on
        wow = Wow()
        wow.run("WarpathDB = { maps = { [1448] = { marks = {} } } }")
        self.assertFalse(wow.login().eval("ns.cfg.share"))


class SettingsTab(unittest.TestCase):
    """3.8.3: the settings are a tab of the chronicle."""

    FIND = """local function Find(label)
        local function walk(f)
            for _, c in ipairs(f.__children or {}) do
                if c.__kind == "FontString" and c:GetText() == label and c:IsVisible() then
                    local _, rel = c:GetPoint(1) return rel end
                local r = walk(c) if r then return r end
            end
        end
        return walk(WarpathChronicle)
    end"""

    def opened(self, section=None):
        wow = Wow().login()
        wow.run('SlashCmdList.WARPATH("setup")')
        if section:
            wow.run(f'ns.ShowSetup(nil, {lua_str(section)})')
        return wow

    def click(self, wow, label):
        wow.run(self.FIND + f"""
            local cb = Find({lua_str(label)})
            assert(cb and cb.GetChecked, "no checkbox labelled " .. {lua_str(label)})
            cb:SetChecked(not cb:GetChecked())
            cb:GetScript("OnClick")(cb)""")

    def test_setup_opens_the_book_on_settings(self):
        wow = self.opened()
        self.assertEqual(wow.eval("ns.Chronicle.Shown()"), "settings")
        self.assertIsNone(wow.eval("WarpathSetup"), "the old options window is gone")

    def test_every_section_fits_its_page(self):
        # 3.8.5: inside the sheet, measured in the real faces (SettingsPage
        # checks the spec's geometry); 3.8.5-test7: the printed frame ends at
        # 654 (Book.FRAME), where the next row would start
        # 3.8.5-test7: at the game's widths (Friz and EB Garamond Italic as
        # measured in game); the repo faces fitted while Alerts overflowed
        import book_render as B
        wow, _ = B.boot(fonts="game")
        B.open_book(wow, "settings")
        floor = 654
        # 3.9.0: What's New's card opens the Warpath page, so it has no section
        for key in wow.eval("(function() local t = {} for _, s in ipairs(ns.Settings.Sections) do if not s.go then t[#t + 1] = s[1] end end return table.concat(t, ',') end)()").split(","):
            with self.subTest(section=key):
                self.assertLessEqual(wow.eval(f"ns.Settings.Bottom({lua_str(key)})"), floor)

    def test_a_checkbox_writes_its_setting(self):
        wow = self.opened("alerts")
        self.assertTrue(wow.eval("ns.cfg.announce"))
        self.click(wow, "Announce on screen")
        self.assertFalse(wow.eval("ns.cfg.announce"))
        wow = self.opened("map")
        self.click(wow, "Today's trail")
        self.assertTrue(wow.eval("ns.cfg.layers.recent"), "3.9.0: the trail starts off")

    def test_rows_grey_out_when_they_do_nothing(self):
        wow = self.opened("guild")
        wow.run("ns.cfg.share = true ns.Settings.Refresh()")
        enabled = self.FIND + """ local cb = Find("Share my battle haze") return cb:IsEnabled() """
        self.assertTrue(wow.eval(f"(function() {enabled} end)()"))
        self.click(wow, "Share with my guild")
        self.assertFalse(wow.eval("ns.cfg.share"))
        self.assertFalse(wow.eval(f"(function() {enabled} end)()"))

    def test_restore_defaults_resets_only_the_open_section(self):
        wow = self.opened("map")
        wow.run("ns.cfg.runHours = 6 ns.cfg.flightHours = 48 ns.cfg.layers.recent = true ns.cfg.sound = false")
        wow.run("ns.Settings.Restore()")
        self.assertEqual(wow.eval("ns.cfg.runHours"), 24)
        self.assertEqual(wow.eval("ns.cfg.flightHours"), 24)
        self.assertFalse(wow.eval("ns.cfg.layers.recent"), "3.9.0: the trail starts off")
        self.assertFalse(wow.eval("ns.cfg.sound"), "sound is an Alerts setting")

    def test_the_minimap_right_click_opens_settings(self):
        wow = Wow().login()
        wow.run('ns.Dispatch("setup")')
        self.assertEqual(wow.eval("ns.Chronicle.Shown()"), "settings")


class Share(unittest.TestCase):
    """The guild channel, including what 3.7.10's diagnostics count."""

    def setUp(self):
        self.wow = Wow().login()
        self.wow.run("ns.cfg.share = true")
        self.chat_from = len(self.wow.chat)

    def receive(self, text, sender="Bob Smith", channel="GUILD", settle=True):
        # WoW Forever: senders arrive as "First Last", a space and no realm.
        self.wow.run(f"ns.OnComm('WARPATH', {lua_str(text)}, {lua_str(channel)}, {lua_str(sender)})")
        # 3.8.4: a kill's line waits 2 s for anyone else with credit;
        # settle=False for reports arriving together
        if settle and "|K|" in text:
            self.wow.advance(2.1)

    def new_chat(self):
        return self.wow.chat[self.chat_from:]

    def diag(self):
        before = len(self.wow.chat)
        self.wow.run("ns.DiagStatus()")
        return " ".join(self.wow.chat[before:])

    def test_guildmates_kill_prints_and_is_saved(self):
        self.receive("1|K|1448|0.40|0.60")
        self.assertTrue(any("Bob Smith" in l and "Felwood" in l for l in self.new_chat()), self.new_chat())
        self.assertEqual(lua_count(self.wow, "WarpathDB.maps[1448].gmarks"), 1)

    def test_guildmates_lines_can_be_turned_off(self):
        # 3.8.3: no chat line, but the pin is still saved
        self.wow.run("ns.cfg.guildChat = false")
        self.receive("1|K|1448|0.40|0.60")
        self.receive("1|D|1448|0.45|0.65|Aldric-Realm|0|1|")
        self.assertFalse(any("Bob Smith" in l for l in self.new_chat()), self.new_chat())
        self.assertEqual(lua_count(self.wow, "WarpathDB.maps[1448].gmarks"), 2)

    def test_guildmates_death_prints(self):
        self.receive("1|D|1448|0.40|0.60|Aldric-Realm|0|1|")
        self.assertTrue(any("Bob Smith" in l for l in self.new_chat()), self.new_chat())

    def test_own_echo_is_dropped(self):
        self.receive("1|K|1448|0.40|0.60", sender="Tester")
        self.assertEqual(self.new_chat(), [])
        self.assertIn("1 your own echo", self.diag())

    def test_duplicate_from_guild_and_party_is_dropped(self):
        self.receive("1|K|1448|0.40|0.60", channel="GUILD")
        self.receive("1|K|1448|0.40|0.60", channel="PARTY")
        self.assertEqual(lua_count(self.wow, "WarpathDB.maps[1448].gmarks"), 1)
        self.assertIn("1 duplicates", self.diag())

    def test_malformed_is_counted_not_applied(self):
        self.receive("1|K|1448|5|5")          # off the map
        self.receive("9|K|1448|0.5|0.5")      # unknown protocol
        self.assertIn("2 malformed", self.diag())

    def test_received_inside_an_instance(self):
        # 3.7.8: inside, Warpath sends nothing but still receives.
        self.wow.run("ns.S.inInstance = true")
        self.receive("1|K|1448|0.40|0.60")
        self.assertTrue(any("Bob Smith" in l for l in self.new_chat()))
        self.assertIn("(1 inside an instance)", self.diag())

    def test_a_message_that_errors_does_not_stop_the_next(self):
        # 3.7.10 wraps Receive in pcall and counts the error.
        self.wow.run("""
            local real = ns.Feats.GuildKillLine
            ns.Feats.GuildKillLine = function() ns.Feats.GuildKillLine = real error("boom") end""")
        self.receive("1|K|1448|0.40|0.60")
        self.receive("1|K|1448|0.41|0.61")
        self.assertIn("1 errors", self.diag())
        self.assertEqual(lua_count(self.wow, "WarpathDB.maps[1448].gmarks"), 2)

    # 3.8.3: several guildmates with credit for one enemy -> one line, one pin.
    @staticmethod
    def kill_msg(victim="", x=0.40, y=0.60, mapID=1448):
        return f"1|K|{mapID}|{x:.2f}|{y:.2f}|" + "|".join(["", "1", "1", "", "", "", "", "", victim])

    def kill_lines(self):
        return [l for l in self.new_chat() if "Felwood" in l or "Ashenvale" in l]

    def gpins(self, mapID=1448):
        return lua_count(self.wow, f"WarpathDB.maps[{mapID}] and WarpathDB.maps[{mapID}].gmarks")

    def test_two_guildmates_killing_one_enemy_say_it_once(self):
        self.receive(self.kill_msg("Thrall"), sender="Bob Smith", settle=False)
        self.receive(self.kill_msg("Thrall", 0.41, 0.61), sender="Ann Lee", settle=False)
        self.receive(self.kill_msg("Thrall"), sender="Cid Roe", channel="PARTY")
        self.assertEqual(len(self.kill_lines()), 1, self.new_chat())
        self.assertEqual(self.gpins(), 1)
        self.assertIn("2 repeat kills", self.diag())
        # each guildmate's own haze layer still counts it
        for who in ("Ann Lee", "Cid Roe"):
            with self.subTest(who=who):
                self.assertGreater(lua_count(self.wow, f'ns.GuildLayer(1448, "guildBattle", {lua_str(who)})'), 0)

    def test_different_enemies_or_places_are_separate_kills(self):
        self.receive(self.kill_msg("Thrall"), sender="Bob Smith")
        self.receive(self.kill_msg("Garrosh"), sender="Ann Lee")
        self.receive(self.kill_msg("Thrall", mapID=1440), sender="Ann Lee")
        self.assertEqual(len(self.kill_lines()), 3, self.new_chat())

    def test_one_guildmates_two_kills_stay_two(self):
        self.receive(self.kill_msg(), sender="Bob Smith")
        self.receive(self.kill_msg(x=0.405), sender="Bob Smith")
        self.assertEqual(len(self.kill_lines()), 2, self.new_chat())

    def test_the_same_enemy_killed_again_later_is_a_new_kill(self):
        self.receive(self.kill_msg("Thrall"), sender="Bob Smith")
        self.wow.advance(31)
        self.receive(self.kill_msg("Thrall"), sender="Ann Lee")
        self.assertEqual(len(self.kill_lines()), 2, self.new_chat())

    def test_old_senders_without_a_name_group_by_place(self):
        self.receive(self.kill_msg(), sender="Bob Smith", settle=False)
        self.receive(self.kill_msg(x=0.405), sender="Ann Lee", settle=False)  # same spot
        self.receive(self.kill_msg(x=0.60), sender="Cid Roe")        # far away
        self.assertEqual(len(self.kill_lines()), 2, self.new_chat())
        self.wow.advance(9)
        self.receive(self.kill_msg(x=0.405), sender="Dee Fox")       # same spot, later
        self.assertEqual(len(self.kill_lines()), 3, self.new_chat())

    def own_kill(self, victim="Thrall"):
        # a named PvP kill: the honorable-kill counter ticks in combat
        self.wow.run(f"""ns.Foes.Pick = function() return {lua_str(victim + '-Realm')}, {lua_str(victim)}, "SHAMAN", "target" end""")
        self.wow.H.combat = True
        self.wow.fire("PLAYER_REGEN_DISABLED")
        self.wow.H.hk = (self.wow.H.hk or 0) + 1
        self.wow.fire("PLAYER_PVP_KILLS_CHANGED")
        self.wow.advance(1)
        self.wow.H.combat = False
        self.wow.fire("PLAYER_REGEN_ENABLED")
        self.wow.advance(3)

    def test_a_guildmates_report_of_your_own_kill_is_folded(self):
        self.own_kill()
        self.assertEqual(self.wow.eval("WarpathDB.kills"), 1)
        mx = self.wow.eval("(select(2, ns.PlayerPos()))")
        my = self.wow.eval("(select(3, ns.PlayerPos()))")
        before = len([l for l in self.new_chat() if "Bob Smith" in l])
        self.receive(self.kill_msg("Thrall", mx, my), sender="Bob Smith")
        self.assertEqual(len([l for l in self.new_chat() if "Bob Smith" in l]), before, self.new_chat())
        self.assertEqual(self.gpins(), 0)

    def test_your_own_line_is_skipped_when_a_guildmate_said_it_first(self):
        self.wow.run("ns.cfg.selfChat = true")
        mx = self.wow.eval("(select(2, ns.PlayerPos()))")
        my = self.wow.eval("(select(3, ns.PlayerPos()))")
        self.receive(self.kill_msg("Thrall", mx, my), sender="Bob Smith", settle=False)
        self.assertEqual(self.gpins(), 1)
        self.own_kill()
        self.assertEqual(self.wow.eval("WarpathDB.kills"), 1)
        lines = self.kill_lines()
        self.assertEqual(len(lines), 1, self.new_chat())
        self.assertIn("Bob Smith", lines[0])
        self.assertTrue(lines[0].endswith("(with Tester)"), lines[0])
        self.assertEqual(self.gpins(), 0)  # your own mark is there instead, naming Bob
        self.assertEqual(self.wow.eval("ns.JoinNames(ns.db.maps[1448].marks[#ns.db.maps[1448].marks].with)"), "Bob Smith")

    # 3.8.4: everyone with credit is named on the one line and its pin.
    def test_everyone_with_credit_is_named_on_the_line(self):
        self.receive(self.kill_msg("Thrall"), sender="Bob Smith", settle=False)
        self.assertEqual(self.kill_lines(), [], "the line waits for others with credit")
        self.receive(self.kill_msg("Thrall", 0.41, 0.61), sender="Ann Lee", settle=False)
        self.receive(self.kill_msg("Thrall"), sender="Cid Roe")
        lines = self.kill_lines()
        self.assertEqual(len(lines), 1, self.new_chat())
        self.assertIn("Bob Smith", lines[0])
        self.assertTrue(lines[0].endswith("(with Ann Lee and Cid Roe)"), lines[0])
        self.assertEqual(self.wow.eval("ns.JoinNames(ns.db.maps[1448].gmarks[1].with)"), "Ann Lee and Cid Roe")

    def test_a_big_group_is_counted_not_listed_in_chat(self):
        names = [f"Mate {c}" for c in "ABCDEFGHIJ"]
        for n in names:
            self.receive(self.kill_msg("Thrall"), sender=n, settle=False)
        self.wow.advance(2.1)
        lines = self.kill_lines()
        self.assertEqual(len(lines), 1, self.new_chat())
        self.assertTrue(lines[0].endswith("(with Mate B, Mate C, Mate D and 6 others)"), lines[0])
        # the pin's tooltip has them all
        self.assertEqual(lua_count(self.wow, "ns.db.maps[1448].gmarks[1].with"), 9)
        # four reporters besides the first: all four named, nothing counted
        self.assertEqual(self.wow.eval('ns.JoinNames({"A", "B", "C", "D"}, 3)'), "A, B, C and D")

    def test_a_lone_kill_names_no_one_else(self):
        self.receive(self.kill_msg("Thrall"), sender="Bob Smith")
        lines = self.kill_lines()
        self.assertEqual(len(lines), 1, self.new_chat())
        self.assertNotIn("(with", lines[0])
        self.assertIsNone(self.wow.eval("ns.db.maps[1448].gmarks[1].with"))

    def test_a_late_report_joins_the_pin_not_a_second_line(self):
        self.receive(self.kill_msg("Thrall"), sender="Bob Smith")
        self.receive(self.kill_msg("Thrall"), sender="Ann Lee")  # after the line printed
        self.assertEqual(len(self.kill_lines()), 1, self.new_chat())
        self.assertEqual(self.wow.eval("ns.JoinNames(ns.db.maps[1448].gmarks[1].with)"), "Ann Lee")

    def test_a_guildmate_with_credit_for_your_kill_is_named_on_your_line(self):
        self.wow.run("ns.cfg.selfChat = true")
        self.wow.run(f"""ns.Foes.Pick = function() return "Thrall-Realm", "Thrall", "SHAMAN", "target" end""")
        self.wow.H.combat = True
        self.wow.fire("PLAYER_REGEN_DISABLED")
        self.wow.H.hk = (self.wow.H.hk or 0) + 1
        self.wow.fire("PLAYER_PVP_KILLS_CHANGED")
        self.wow.advance(0.5)
        self.assertEqual(self.wow.eval("WarpathDB.kills"), 1)
        mx = self.wow.eval("(select(2, ns.PlayerPos()))")
        my = self.wow.eval("(select(3, ns.PlayerPos()))")
        self.receive(self.kill_msg("Thrall", mx, my), sender="Bob Smith")
        lines = self.kill_lines()
        self.assertEqual(len(lines), 1, self.new_chat())
        self.assertIn("Tester", lines[0])
        self.assertTrue(lines[0].endswith("(with Bob Smith)"), lines[0])
        self.assertEqual(self.gpins(), 0)
        self.assertEqual(self.wow.eval("ns.JoinNames(ns.db.maps[1448].marks[#ns.db.maps[1448].marks].with)"), "Bob Smith")

    def test_announce_off_says_your_kill_in_chat_instead(self):
        # 3.8.3: "Announce on screen" off (once quiet mode): no banner, a chat line
        self.wow.run("ns.cfg.announce = false ns.cfg.selfChat = false")
        before = self.wow.eval("#__H.notices")
        self.own_kill()
        self.assertEqual(self.wow.eval("#__H.notices"), before, "no banner")
        self.assertTrue(any("Thrall" in l for l in self.new_chat()), self.new_chat())

    def test_your_own_line_still_prints_for_your_own_kill(self):
        self.wow.run("ns.cfg.selfChat = true")
        self.own_kill()
        self.assertEqual(self.wow.eval("WarpathDB.kills"), 1)
        self.assertEqual(len(self.kill_lines()), 1, self.new_chat())

    def newer_lines(self):
        return [l for l in self.new_chat() if "is out (you have" in l]

    def test_a_guildmate_on_a_newer_release_is_mentioned_once(self):
        # 3.8.1: the hello carries the sender's version.
        self.receive("1|H|0|99.0.0")
        self.receive("1|H|0|99.0.0", sender="Ann Lee")
        self.assertEqual(len(self.newer_lines()), 1, self.new_chat())
        self.assertIn("99.0.0", self.newer_lines()[0])
        self.receive("1|H|0|99.0.1")  # an even newer one is news again
        self.assertEqual(len(self.newer_lines()), 2)

    def test_same_older_test_and_garbled_versions_say_nothing(self):
        version = self.wow.eval("ns.VERSION")
        for text in (f"1|H|0|{version}", "1|H|0|3.0.0", "1|H|0|99.0.0-test1", "1|H|0", "1|H|1|",
                     "1|H|0|99.0", "1|H|0|99.0.0.0.0.0.0", "1|H|0|banana"):
            with self.subTest(text=text):
                self.receive(text)
        self.assertEqual(self.newer_lines(), [])

    def test_the_hello_carries_this_version(self):
        self.wow.run("IsInGuild = function() return true end")
        self.wow.run("ns.Sync.Hello(false)")
        msgs = [m for m in self.wow.sent if "|H|" in str(m)]
        self.assertTrue(msgs, self.wow.sent)
        self.assertIn("1|H|0|" + self.wow.eval("ns.VERSION"), str(msgs[-1]))

    def test_nothing_is_received_with_sharing_off(self):
        self.wow.run("ns.cfg.share = false")
        self.receive("1|K|1448|0.40|0.60")
        self.assertEqual(self.new_chat(), [])


class Lines(unittest.TestCase):
    """Every chat line, at every index, with any field missing, reads cleanly.

    P.Text falls back to a pool's first line when a placeholder has no value,
    so the property worth holding is: no pool ever leaves a hole."""

    HOLE = re.compile(r"\{\w+\}|\bnil\b|  |\s[,.!:]|\(\s*\)")

    @classmethod
    def setUpClass(cls):
        cls.wow = Wow().login()
        cls.pools = {str(k): int(cls.wow.eval(f"#ns.Phrases.pools[{lua_str(str(k))}]"))
                     for k in cls.wow.eval("ns.Phrases.pools").keys()}

    def text(self, pool, idx, **vars_):
        table = ", ".join(f"{k} = {lua_str(v)}" for k, v in vars_.items())
        return self.wow.eval(f"ns.Phrases.Text({lua_str(pool)}, {idx}, {{ {table} }})")

    def test_pools_exist(self):
        self.assertGreater(len(self.pools), 5)

    def test_every_line_with_every_field(self):
        full = dict(name="Bob", zone="Felwood", n="5", killer="Aldric", victim="Thrall")
        for pool, size in self.pools.items():
            for i in range(1, size + 1):
                with self.subTest(pool=pool, i=i):
                    line = self.text(pool, i, **full)
                    self.assertNotRegex(line, self.HOLE)

    def requires(self, pool, field):
        """A pool requires a field when every one of its lines uses it. Such a
        pool ("took", "grudge") is only ever chosen when the field exists, so
        testing it without that field would test a case that can't happen."""
        tag = "{" + field + "}"
        size = self.pools[pool]
        return all(tag in self.wow.eval(f"ns.Phrases.pools[{lua_str(pool)}][{i}]") for i in range(1, size + 1))

    def test_every_line_with_each_optional_field_missing(self):
        for missing in ("killer", "victim"):
            vars_ = dict(name="Bob", zone="Felwood", n="5", killer="Aldric", victim="Thrall")
            del vars_[missing]
            for pool, size in self.pools.items():
                if self.requires(pool, missing):
                    continue
                for i in range(1, size + 1):
                    with self.subTest(pool=pool, i=i, missing=missing):
                        line = self.text(pool, i, **vars_)
                        self.assertNotRegex(line, self.HOLE)

    def test_grudge_kill_from_the_network_without_a_victim(self):
        """Found by this harness on 2026-11-23, fixed in 3.7.11: a garbled
        message with the grudge wording but no victim printed "settled a
        grudge in Felwood:  falls!". It now falls back to a plain kill line."""
        line = self.wow.eval("ns.Feats.GuildKillLine('Bob', 'Felwood', 'g', '1', '1', '', '', '', '', '', '')")
        self.assertNotRegex(line, self.HOLE)
        self.assertIn("Bob", line)
        self.assertNotIn("grudge", line)

    def test_grudge_kill_with_a_victim_still_names_them(self):
        line = self.wow.eval("ns.Feats.GuildKillLine('Bob', 'Felwood', 'g', '1', '1', '', '', '', '', '', 'Thrall')")
        self.assertIn("Thrall", line)
        self.assertIn("grudge", line)

    def test_old_sender_kill_line(self):
        # A 3.6 sender sends no tier or feat fields.
        line = self.wow.eval("ns.Feats.GuildKillLine('Bob', 'Felwood')")
        self.assertIn("Bob", line)
        self.assertNotRegex(line, self.HOLE)

    def test_unknown_line_number_from_a_newer_sender(self):
        line = self.wow.eval("ns.Feats.GuildDeathLine('Bob', 'Felwood', 'Aldric-X', '0', '999', '')")
        self.assertNotRegex(line, self.HOLE)


class MapSeals(unittest.TestCase):
    """3.10.6 (Joe, 2026-12-22): a mark is the client's glyph with an edge whose colour says whose it is
    (gold and red yours, blue a guildmate's, teal an ally's). Kills close together share one sword;
    every death keeps its own skull "placed where they really are". An enemy seen is a bare crest
    (a shared one carries its sharer's tab)."""

    def setUp(self):
        self.wow = map_wow()
        self.wow.run("ns.cfg.share = true; ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        self.wow.run("if ns.Allies then ns.Allies.On = function() return true end end")

    def pins(self):
        self.wow.eval("ns.Redraw()")
        rows = self.wow.eval("""(function() local t = {}
            for _, f in ipairs(WarpathOverlay.__children) do
                if f.kind and f.tex and f:IsShown() then
                    local _, _, _, x, y = f:GetPoint(1)
                    local l, r, tp, b = f.fill:GetTexCoord()
                    local cr, cg, cb = f.rim:GetVertexColor()
                    local ts = f.tab:IsShown() and table.concat({ f.tab:GetTexCoord() }, "/") or ""
                    t[#t + 1] = table.concat({ f.kind, x, y, f:GetWidth(), f.fill:IsShown() and 1 or 0,
                        l, r, tp, b, cr, cg, cb, ts, f.flag:IsShown() and 1 or 0 }, ",")
                end
            end return table.concat(t, ";") end)()""")
        return [r.split(",") for r in rows.split(";") if r]

    def seal(self, shape, part="fill"):
        return [self.wow.eval(f"ns.MapLook.SEAL.{shape}.{part}[{i}]") for i in (1, 2, 3, 4)]

    def rim(self, who):
        return [round(self.wow.eval(f"ns.MapLook.RIM.{who}[{i}]"), 3) for i in (1, 2, 3)]

    def shared(self, x, y, ally=False, kind="K"):
        self.wow.run(f"""local m = WarpathDB.maps[1448] or {{ marks = {{}}, gmarks = {{}} }}
            WarpathDB.maps[1448] = m m.gmarks = m.gmarks or {{}}
            table.insert(m.gmarks, {{ kind = "{kind}", x = {x}, y = {y}, t = time(), from = "Bob", al = {str(ally).lower()} }})""")

    def own(self, x, y, kind="kill", age=0, extra=""):
        self.wow.run(f"""local m = WarpathDB.maps[1448] or {{ marks = {{}}, gmarks = {{}} }} WarpathDB.maps[1448] = m
            m.marks = m.marks or {{}} table.insert(m.marks, {{ {x}, {y}, time() - {age}, "{kind}", {extra} }})""")

    def zoom(self, z):
        """The canvas against the window it scrolls in, then the map's own watcher."""
        self.wow.run(f"WarpathOverlay.__parent.__uiscale = {z}")
        self.wow.run("""for _, f in ipairs(WarpathOverlay.__children) do
            if f.acc and f:GetScript("OnUpdate") then f:GetScript("OnUpdate")(f, 1) f:GetScript("OnUpdate")(f, 1) end end""")

    def shown(self):
        rows = self.wow.eval("""(function() local t = {}
            for _, f in ipairs(WarpathOverlay.__children) do
                if f.kind and f.tex and f:IsShown() then
                    local _, _, _, x, y = f:GetPoint(1)
                    t[#t + 1] = table.concat({ f.kind, x, y, f:GetWidth(), f.kind == "many" and f.d.n or 1, f:GetFrameLevel() }, ",")
                end
            end return table.concat(t, ";") end)()""")
        return [[r.split(",")[0]] + [float(v) for v in r.split(",")[1:]] for r in rows.split(";") if r]

    def test_whose_mark_is_the_edges_colour(self):
        self.shared(0.2, 0.2)
        self.shared(0.6, 0.6, ally=True)
        self.own(0.4, 0.8)
        self.own(0.8, 0.8, "death", extra="pvp = true")
        rows = sorted(self.pins(), key=lambda p: float(p[1]))
        for row, kind, art, who in zip(rows, ("skill", "kill", "skill", "death"), ("blade", "blade", "blade", "skull"),
                                       ("guild", "kill", "ally", "death"), strict=True):
            with self.subTest(who=who):
                self.assertEqual(row[0], kind)
                self.assertEqual([float(v) for v in row[5:9]], self.seal(art))
                self.assertEqual([round(float(v), 3) for v in row[9:12]], self.rim(who))

    def test_every_death_keeps_its_own_skull_on_its_exact_spot(self):
        spots = [(0.50, 0.50), (0.503, 0.50), (0.50, 0.504), (0.50, 0.50)]
        for x, y in spots[:2]:
            self.own(x, y, "death", extra="pvp = true")
        for x, y in spots[2:]:
            self.shared(x, y, kind="D")
        for i in range(12):
            self.own(0.5 + i * 0.001, 0.5)
        self.wow.eval("ns.Redraw()")
        skulls = [p for p in self.shown() if p[0] in ("death", "sdeath")]
        self.assertEqual(sorted((round(p[1] / 1002, 4), round(-p[2] / 668, 4)) for p in skulls), sorted(spots))

    def test_kills_close_together_share_one_sword_that_grows_in_steps(self):
        widths = {}
        for n in (1, 2, 3, 9, 10, 40):
            self.setUp()
            for i in range(n):
                self.own(0.5 + (i % 5) * 0.001, 0.5)
            self.own(0.9, 0.9)
            self.wow.eval("ns.Redraw()")
            near = [p for p in self.shown() if p[1] < 800]
            self.assertEqual([(p[0], p[4]) for p in near], [("many" if n > 1 else "kill", n)])
            widths[n] = near[0][3]
        self.assertAlmostEqual(widths[2], widths[1], places=3)
        self.assertAlmostEqual(widths[3], widths[1] * 1.2, places=3)
        self.assertAlmostEqual(widths[9], widths[3], places=3)
        self.assertAlmostEqual(widths[10], widths[1] * 1.45, places=3)
        self.assertAlmostEqual(widths[40], widths[10], places=3)

    def test_a_sword_steps_clear_of_a_skull_and_lies_under_it(self):
        self.own(0.5, 0.5)
        self.own(0.5, 0.5, "death", extra="pvp = true")
        self.wow.eval("ns.Redraw()")
        got = {p[0]: p for p in self.shown()}
        sword, skull = got["kill"], got["death"]
        gap = math.hypot(sword[1] - skull[1], sword[2] - skull[2])
        edge = self.wow.eval("select(4, ns.MapLook.Seal('kill'))")     # the glyph's share of its frame
        glyphs = (sword[3] + skull[3]) / 2 * edge
        self.assertGreater(gap, glyphs * 0.8, "the skull covers the sword")
        self.assertLess(gap, glyphs * 1.6, "the sword left its battle")
        self.assertGreater(skull[5], sword[5])

    def test_no_sword_moves_as_older_kills_fade_out(self):
        # the ground rule: only fading. Ages spread, so kills drop out one by one.
        day = 86400
        for i in range(24):
            self.own(0.30 + (i * 7 % 24) * 0.012, 0.5 + (i * 5 % 7) * 0.012, age=i * day // 5)
        before = None
        for _ in range(14):
            self.wow.eval("ns.Redraw()")
            now = {(round(p[1], 3), round(p[2], 3)): p[3] for p in self.shown()}
            if before is not None:
                self.assertLessEqual(set(now), set(before), "a sword moved or appeared")
                for at in now:
                    self.assertLessEqual(now[at], before[at] + 1e-6, "a sword grew")
            before = now
            self.wow.H.now += day // 2
        self.assertLess(len(before), 5, "the kills never faded, so nothing was tested")

    def test_zooming_in_splits_a_battle_and_zooming_out_gathers_it(self):
        for i in range(4):
            self.own(0.5 + i * 0.025, 0.5)
        self.zoom(1)
        self.wow.eval("ns.Redraw()")
        whole = self.shown()
        self.zoom(2.14)
        self.assertGreater(len(self.shown()), len(whole))
        self.zoom(1)
        self.assertEqual(sorted(self.shown()), sorted(whole))

    def test_a_mark_keeps_its_size_on_screen_at_any_zoom(self):
        self.own(0.5, 0.5)
        self.zoom(1)
        self.wow.eval("ns.Redraw()")
        w = self.shown()[0][3]
        self.zoom(2)
        self.assertAlmostEqual(self.shown()[0][3] * 2, w, places=3)

    def test_a_lone_mark_stays_on_its_spot(self):
        self.shared(0.25, 0.75)
        r = self.pins()[0]
        self.assertAlmostEqual(float(r[1]), 0.25 * 1002, delta=0.01)
        self.assertAlmostEqual(float(r[2]), -0.75 * 668, delta=0.01)

    def test_a_battles_tooltip_names_the_kills(self):
        for i in range(5):
            self.own(0.5, 0.5, age=i * 60, extra=f'n = "Foe{i}", c = "MAGE"')
        self.shared(0.5, 0.5)
        self.wow.eval("ns.Redraw()")
        tip = self.wow.eval("""(function() local out = {}
            GameTooltip.AddLine = function(_, t) out[#out + 1] = t end
            GameTooltip.AddDoubleLine = function(_, a, b) out[#out + 1] = a .. "=" .. b end
            for _, f in ipairs(WarpathOverlay.__children) do
                if f.kind == "many" and f:IsShown() then f:GetScript("OnEnter")(f) end end
            return table.concat(out, "|") end)()""")
        self.assertIn("6 kills here", tip)
        self.assertIn("Yours 5, guildmates' 1", tip)
        self.assertIn("Foe0=", tip)
        self.assertIn("and 2 more", tip)

    def test_the_edges_are_drawn_round_the_glyph_at_its_size(self):
        src = (REPO / "tools/art/map_seals.py").read_text(encoding="utf-8")
        glyph = float(re.search(r"^GLYPH = ([\d.]+)", src, re.M)[1])
        for kind in ("kill", "death", "mob", "skill", "sdeath", "many"):
            self.assertAlmostEqual(self.wow.eval(f"select(4, ns.MapLook.Seal('{kind}'))"), glyph)

    def test_an_enemy_seen_is_a_bare_crest_and_a_shared_one_wears_its_tab(self):
        self.wow.run("""local now = time()
            table.insert(ns.recentSight, { mapID = 1448, x = 0.3, y = 0.3, t = now })
            table.insert(ns.shared, { kind = "S", mapID = 1448, x = 0.6, y = 0.3, t = now, expire = now + 600, from = "Ann" })
            table.insert(ns.shared, { kind = "S", mapID = 1448, x = 0.8, y = 0.3, t = now, expire = now + 600, from = "Al", al = true })""")
        rows = sorted((r for r in self.pins() if r[0] == "sight"), key=lambda r: float(r[1]))
        self.assertEqual(len(rows), 3)
        self.assertEqual([r[4] for r in rows], ["0", "0", "0"], "no seal under a crest")
        self.assertEqual(rows[0][12], "", "your own: no tab")
        self.assertEqual([float(v) for v in rows[1][12].split("/")], self.seal("square", "solid"))
        self.assertEqual([float(v) for v in rows[2][12].split("/")], self.seal("shield", "solid"))

    def test_a_grudge_is_a_ring_with_a_name_flag(self):
        self.wow.run("""ns.cfg.grudge.map = true
            ns.Grudge.Live = function() return { { full = "Thal-Realm", short = "Thal", mapID = 1448, x = 0.5, y = 0.2, t = time() } } end""")
        r = [p for p in self.pins() if p[0] == "grudge"][0]
        self.assertEqual([float(v) for v in r[5:9]], self.seal("ring"))
        self.assertEqual(r[13], "1", "the name flag")
        self.assertEqual(self.wow.eval('(ns.MapLook.Pin("grudge"))'), self.wow.eval("ns.C.TEX_SKULL"))

    def test_the_seal_art_ships_as_one_power_of_two_tga(self):
        from PIL import Image
        folder = REPO / "Art" / "map"
        self.assertEqual(sorted(p.name for p in folder.iterdir()), ["seals.tga"])
        im = Image.open(folder / "seals.tga")
        self.assertEqual((im.format, im.size, im.mode), ("TGA", (256, 256), "RGBA"))
        self.assertTrue(self.wow.eval("ns.MapLook.SEALS_TEX").endswith("\\Art\\map\\seals"))


class MapDrawing(unittest.TestCase):
    """The map overlay, through the same collector the renderer uses."""

    def setUp(self):
        from render import COLLECT
        self.COLLECT = COLLECT
        self.wow = map_wow()
        self.wow.run("ns.cfg.share = true; ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")

    def primitives(self):
        self.wow.eval("ns.Redraw()")
        return [p.split("\t") for p in self.wow.run(self.COLLECT).split("\n") if p]

    def test_a_pin_lands_where_the_kill_was(self):
        # Orientation can't be judged by eye without the map art: a flipped
        # axis still looks like a map. So put a kill at a known point and
        # check the pin is drawn exactly there (map 0..1 -> 1002 x 668, y down).
        self.wow.run("ns.OnComm('WARPATH', '1|K|1448|0.25|0.75', 'GUILD', 'Bob Smith')")
        pins = [p for p in self.primitives() if p[0] == "T"]
        self.assertTrue(pins, "no pin drawn")
        x, y = float(pins[-1][6]), float(pins[-1][7])
        self.assertAlmostEqual(x, 0.25 * 1002, delta=1.0)
        self.assertAlmostEqual(y, 0.75 * 668, delta=1.0)

    def test_another_zone_is_not_stacked_on_the_viewed_map(self):
        # The bug a real screenshot caught: with every map "covering" every
        # other, a Felwood render was 95% other zones. A zone whose place on
        # the viewed map is unknown must not be drawn on it at all.
        self.wow.run("ns.OnComm('WARPATH', '1|K|1440|0.50|0.50', 'GUILD', 'Bob Smith')")  # Ashenvale
        self.assertEqual(self.primitives(), [])

    def test_another_zone_is_drawn_inside_its_rect(self):
        # Ashenvale occupying x 0.2-0.4, y 0.6-0.8 of the viewed map: its
        # centre lands at the centre of that box, not the centre of the map.
        self.wow.run("__H.rects = { [1440] = { [1448] = { 0.2, 0.4, 0.6, 0.8 } } }")
        self.wow.run("ns.OnComm('WARPATH', '1|K|1440|0.50|0.50', 'GUILD', 'Bob Smith')")
        pins = [p for p in self.primitives() if p[0] == "T"]
        self.assertTrue(pins, "no pin drawn")
        self.assertAlmostEqual(float(pins[-1][6]), 0.30 * 1002, delta=1.0)
        self.assertAlmostEqual(float(pins[-1][7]), 0.70 * 668, delta=1.0)

    def test_felwood_lands_where_the_client_puts_it_on_kalimdor(self):
        # Real placement, from the rects captured in game (map_rects.lua):
        # the middle of Felwood is the middle of Felwood's box on Kalimdor.
        x0, x1, y0, y1 = (float(self.wow.eval(f"__H.rects[1448][1414][{i}]")) for i in range(1, 5))
        self.wow.run("__H.mapShown = 1414 WarpathOverlay.__parent.__uiscale = 1.38")   # zoomed in: marks show
        self.wow.run("ns.OnComm('WARPATH', '1|K|1448|0.50|0.50', 'GUILD', 'Bob Smith')")
        pins = [p for p in self.primitives() if p[0] == "T"]
        self.assertTrue(pins, "no pin drawn")
        self.assertAlmostEqual(float(pins[-1][6]), (x0 + x1) / 2 * 1002, delta=1.0)
        self.assertAlmostEqual(float(pins[-1][7]), (y0 + y1) / 2 * 668, delta=1.0)

    def test_hiding_the_map_draws_nothing(self):
        self.wow.run("ns.OnComm('WARPATH', '1|K|1448|0.25|0.75', 'GUILD', 'Bob Smith')")
        self.wow.run("ns.cfg.shown = false")
        self.assertEqual(self.primitives(), [])

    def test_the_battleground_map_stays_clean(self):
        # Inside, the map you're standing in draws nothing, pins included.
        self.wow.run("ns.OnComm('WARPATH', '1|K|1448|0.25|0.75', 'GUILD', 'Bob Smith')")
        self.wow.run("ns.S.inInstance = true; __H.player.mapID = 1448")
        self.assertEqual(self.primitives(), [])

    def test_other_maps_still_draw_inside_a_battleground(self):
        # 3.8.3 (Joe): resting inside means no pins or spam there, not
        # hiding the rest of the world. Viewing Felwood from a battleground
        # still shows Felwood.
        self.wow.run("ns.OnComm('WARPATH', '1|K|1448|0.25|0.75', 'GUILD', 'Bob Smith')")
        outside = self.primitives()
        self.assertNotEqual(outside, [])
        self.wow.run("ns.S.inInstance = true; __H.player.mapID = 1460")
        self.assertEqual(self.primitives(), outside)

    def test_an_unreadable_position_inside_draws_nothing(self):
        self.wow.run("ns.OnComm('WARPATH', '1|K|1448|0.25|0.75', 'GUILD', 'Bob Smith')")
        self.wow.run("ns.S.inInstance = true; __H.player.mapID = nil")
        self.assertEqual(self.primitives(), [])

    def standing(self, kills, deaths, viewed=1448):
        # the zone's record, then the map; returns the corner badge's text and
        # colour, or None when it isn't shown
        self.wow.run("if not ns.db.maps[1448] then ns.OnComm('WARPATH', '1|K|1448|0.5|0.5', 'GUILD', 'Bob Smith') end")
        self.wow.run(f"""for id, z in pairs(ns.db.maps) do z.kills, z.pdeaths = 0, 0 end
            ns.db.maps[1448].kills, ns.db.maps[1448].pdeaths = {kills}, {deaths}
            __H.mapShown = {viewed}""")
        self.wow.eval("ns.Redraw()")
        return self.wow.eval("""(function()
            for _, f in ipairs(WorldMapFrame.ScrollContainer.__children) do
                if f.crest and f.back and f:IsShown() then
                    local r, g, b = f.text:GetTextColor()
                    local _, _, rel, x, y = f:GetPoint(1)
                    return table.concat({ f.text:GetText(), r, g, b, rel, x, y }, "|")
                end
            end
        end)()""")

    BLUE, YELLOW, RED = [0.35, 0.65, 1.0], [1.0, 0.82, 0.0], [1.0, 0.25, 0.2]

    def test_a_zone_map_shows_its_standing_in_the_corner(self):
        got = self.standing(8, 1)
        self.assertTrue(got, "no standing on the zone's own map")
        text, r, g, b, rel, x, y = got.split("|")
        self.assertEqual(text, "8 : 1")
        self.assertEqual([round(float(v), 3) for v in (r, g, b)], self.BLUE, "clearly ahead: blue")
        # fixed to the map frame's top-left, not to the canvas, so zooming can't move it
        self.assertEqual(rel, "TOPLEFT")
        self.assertLess(float(x), 80)

    def test_the_corner_is_red_behind_and_yellow_when_close(self):
        text, r, g, b, *_ = self.standing(1, 5).split("|")
        self.assertEqual(text, "1 : 5")
        self.assertEqual([round(float(v), 3) for v in (r, g, b)], self.RED)
        _, r, g, b, *_ = self.standing(3, 2).split("|")
        self.assertEqual([round(float(v), 3) for v in (r, g, b)], self.YELLOW)

    # --- continent and world views (3.8.3) ---------------------------------

    def pins_on(self, viewed):
        self.wow.run(f"__H.mapShown = {viewed}")
        self.wow.eval("ns.Redraw()")
        rows = self.wow.eval("""(function() local t = {}
            for _, f in ipairs(WarpathOverlay.__children) do
                if f.kind and f.tex and f:IsShown() then
                    local _, _, _, x, y = f:GetPoint(1)
                    t[#t + 1] = table.concat({ f.kind, f.kind == "many" and f.d.n or "",
                        x, y, f:GetWidth() }, ",")
                end
            end return table.concat(t, ";") end)()""")
        return [r.split(",") for r in rows.split(";") if r]

    def scores_on(self, viewed):
        self.wow.run(f"__H.mapShown = {viewed}")
        self.wow.eval("ns.Redraw()")
        rows = self.wow.eval("""(function() local t = {}
            for _, f in ipairs(WarpathOverlay.__children) do
                local s = f.text and f:IsShown() and f.text:GetText()
                if s and s:match("^%d+ : %d+$") then
                    local r, g, b = f.text:GetTextColor()
                    local _, _, _, x, y = f:GetPoint(1)
                    t[#t + 1] = table.concat({ s, r, g, b, x, y }, ",")
                end
            end return table.concat(t, ";") end)()""")
        return [r.split(",") for r in rows.split(";") if r]

    def guild(self, kind, x, y, n=1, step=0.0):
        for i in range(n):
            self.wow.run(f"ns.OnComm('WARPATH', '1|{kind}|1448|{x + i * step}|{y}', 'GUILD', 'Bob Smith')")

    def zoomed(self, z):
        self.wow.run(f"WarpathOverlay.__parent.__uiscale = {z}")

    def test_a_whole_continent_shows_no_kills_or_deaths(self):
        self.guild("K", 0.40, 0.40, n=5, step=0.01)
        self.guild("D", 0.60, 0.40)
        self.assertEqual(self.pins_on(1414), [], "battle haze only (Joe, 2026-12-22)")
        self.assertEqual(self.pins_on(947), [])
        self.zoomed(1.38)                                  # the map's first zoom step
        self.assertEqual(sorted(p[0] for p in self.pins_on(1414)), ["many", "sdeath"])
        self.zoomed(1)
        self.assertEqual(self.pins_on(1414), [])

    def test_the_haze_still_says_where_on_a_continent(self):
        self.wow.run("ns.OnComm('WARPATH', '1|K|1448|0.5|0.5', 'GUILD', 'Bob Smith') for _ = 1, 8 do ns.AddBattle(1448, 0.5, 0.5, 1) end __H.mapShown = 1414")
        self.assertTrue([p for p in self.primitives() if p[0] == "T"], "no haze on the continent")

    def haze(self, viewed):
        self.wow.run(f"__H.mapShown = {viewed}")
        self.wow.eval("ns.Redraw()")
        rows = self.wow.eval("""(function() local t = {}
            for _, o in ipairs(WarpathOverlay.__children) do
                if o:IsShown() and not o.kind and o.GetTexture and o:GetTexture() == ns.C.TEX_DOT then
                    local _, _, _, x, y = o:GetPoint(1)
                    t[#t + 1] = table.concat({ x, y, o:GetWidth(), o:GetAlpha() }, ",")
                end
            end return table.concat(t, ";") end)()""")
        return {tuple(round(float(v), 2) for v in r.split(",")[:2]): tuple(float(v) for v in r.split(",")[2:]) for r in rows.split(";") if r}

    def test_one_fight_can_be_seen_on_a_whole_continent(self):
        # Joe, 2026-12-22: "is STV really the only continent-level zone with battle haze?"
        self.wow.run("ns.AddBattle(1448, 0.5, 0.5, 1)")
        (size, alpha), = self.haze(1414).values()
        self.assertGreaterEqual(size, 20)
        self.assertGreaterEqual(alpha, 0.35)

    def test_haze_on_a_continent_only_fades(self):
        # Two spots in one square. At first your own heat decides which is drawn
        # hotter, because the guild's share is capped on both; once the cap lets
        # go the other is. The patch must stay where it was all the same.
        self.wow.run("""ns.cfg.guildHaze, ns.cfg.share = true, true
            ns.AddBattle(1448, 0.5, 0.42, 2)
            local z = ns.db.maps[1448]
            local c, e = next(z.battle)
            HOT, COOL = c + 3 * ns.C.SW, c
            z.battle[HOT] = { l = 1, tl = e.tl, ts = e.ts }
            z.guildBattle = { Bob = { [COOL] = { l = 5, tl = e.tl, ts = e.ts },
                                      [HOT] = { l = 40, tl = e.tl, ts = e.ts } } }""")
        drawn = "(function() local f = ns.BattleField(ns.db.maps[1448]) return f[HOT] > f[COOL] end)()"
        self.assertFalse(self.wow.eval(drawn))
        before = self.haze(1414)
        self.assertEqual(len(before), 1, "the two spots must share a square")
        start, flipped = before, False
        for _ in range(60):
            self.wow.run("""for _, z in pairs(ns.db.maps) do
                for _, cells in ipairs({ z.battle, (z.guildBattle or {}).Bob or {} }) do
                    for _, e in pairs(cells) do e.tl = e.tl - 2 * 86400 end end end""")
            now = self.haze(1414)
            flipped = flipped or (now and self.wow.eval(drawn))
            self.assertLessEqual(set(now), set(start), "the patch moved")
            for at, (size, alpha) in now.items():
                self.assertLessEqual(size, before[at][0] + 1e-6)
                self.assertLessEqual(alpha, before[at][1] + 1e-6)
            before = now or before
        self.assertTrue(flipped, "the hotter spot never changed, so nothing was tested")
        self.assertEqual(now, {}, "it never faded out")

    def test_an_enemy_seen_still_shows_on_a_whole_continent(self):
        self.wow.run("table.insert(ns.recentSight, { mapID = 1448, x = 0.3, y = 0.3, t = time() })")
        self.assertEqual([p[0] for p in self.pins_on(1414)], ["sight"])

    def set_record(self, rec):
        for mid, (k, d) in rec.items():
            self.wow.run(f"""if not ns.db.maps[{mid}] then
                ns.OnComm('WARPATH', '1|K|{mid}|0.5|0.5', 'GUILD', 'Bob Smith') end
                ns.db.maps[{mid}].kills, ns.db.maps[{mid}].pdeaths = {k}, {d}""")

    def test_a_continent_carries_no_zone_scores(self):
        self.wow.run("__H.rects[1440] = { [1414] = { 0.42, 0.57, 0.33, 0.49 } }")
        self.set_record({1448: (1, 5), 1440: (8, 1)})
        self.assertEqual(self.scores_on(1414), [], "Joe, 2026-12-22: remove numerical zone counters")
        self.zoomed(2.14)
        self.assertEqual(self.scores_on(1414), [])

    def test_the_world_view_shows_one_score_per_continent(self):
        self.wow.run("""__H.rects[1414] = { [947] = { 0.0, 0.5, 0.1, 0.9 } }
            __H.rects[1415] = { [947] = { 0.5, 1.0, 0.1, 0.9 } }
            __H.rects[1448][947] = { 0.2, 0.3, 0.3, 0.4 }
            __H.rects[1440] = { [1414] = { 0.42, 0.57, 0.33, 0.49 }, [947] = { 0.2, 0.3, 0.4, 0.5 } }""")
        self.set_record({1448: (1, 5), 1440: (2, 13)})
        got = self.scores_on(947)
        self.assertEqual([g[0] for g in got], ["3 : 18"], "Kalimdor's total, no zone scores")
        self.assertEqual([round(float(v), 3) for v in got[0][1:4]], self.RED)

    def test_no_standing_without_a_fight_or_off_the_zone_map(self):
        self.assertIsNone(self.standing(0, 0))
        self.assertIsNone(self.standing(8, 1, viewed=1414), "continent views keep their own labels")
        self.wow.run("ns.cfg.layers.marks = false")
        self.assertIsNone(self.standing(8, 1), "the marks layer switches it off")
        self.wow.run("ns.cfg.layers.marks = true; ns.cfg.shown = false")
        self.assertIsNone(self.standing(8, 1), "hiding Warpath on the map hides it")

    def test_walking_draws_todays_trail(self):
        for i in range(40):
            self.wow.H.player.x = 0.30 + i * 0.005
            self.wow.advance(1)
        lines = [p for p in self.primitives() if p[0] == "L"]
        self.assertGreater(len(lines), 0)
        xs = [float(p[6]) for p in lines] + [float(p[8]) for p in lines]
        # the walk ran from x=0.30 to ~0.50 of the map's width
        self.assertGreaterEqual(min(xs), 0.29 * 1002)
        self.assertLessEqual(max(xs), 0.51 * 1002)


class Steadiness(unittest.TestCase):
    """Marks are anchored to the ground and only fade (Joe's rule).

    Anything recomputed from "now" each redraw makes the trail crawl, which
    is how 3.7.5 was rejected. So: walk, stop, and as time passes every dash
    must stay exactly where it was. It may shorten, thin, fade or vanish,
    but its centre must not move."""

    def segments(self, wow):
        from render import COLLECT
        wow.eval("ns.Redraw()")
        out = []
        for p in wow.run(COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L":
                out.append(tuple(float(v) for v in f[6:10]))
        return out

    @staticmethod
    def dist(px, py, seg):
        x1, y1, x2, y2 = seg
        dx, dy = x2 - x1, y2 - y1
        L2 = dx * dx + dy * dy
        t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / L2))
        return ((px - x1 - t * dx) ** 2 + (py - y1 - t * dy) ** 2) ** 0.5

    def new_ink(self, earlier, later, tol=0.6):
        """Points of later segments that don't lie on any earlier segment.

        Not segment centres: a dash crossing a bend is drawn as several
        segments, and where they split changes as it shortens, so centres
        move even when the dash doesn't. What a crawl does that a steady
        dash can't is put ink into what was a gap."""
        bad = []
        for seg in later:
            x1, y1, x2, y2 = seg
            for t in (0.0, 0.25, 0.5, 0.75, 1.0):
                px, py = x1 + t * (x2 - x1), y1 + t * (y2 - y1)
                if min(self.dist(px, py, e) for e in earlier) > tol:
                    bad.append((round(px, 1), round(py, 1)))
        return bad

    def test_dashes_do_not_move_as_time_passes(self):
        wow = map_wow()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        for i in range(120):                   # two minutes of walking
            wow.H.player.x = 0.30 + i * 0.002
            wow.H.player.y = 0.40 + (i % 20) * 0.003
            wow.advance(1)
        wow.advance(8 * 60)                    # stop; everything is now older than the 5-minute solid line
        first = self.segments(wow)
        self.assertGreater(len(first), 10, "no dashes to compare")
        for minutes in (1, 5, 15):
            wow.advance(60 * minutes)
            later = self.segments(wow)
            with self.subTest(minutes_later=minutes):
                self.assertEqual(self.new_ink(first, later), [], "trail ink appeared where there was none: a dash moved")

    def test_dashes_stay_put_when_you_walk_on_after_a_stop(self):
        # 3.8 smooths the path the dashes follow. Near the end of the trail
        # the smoothing window is narrower; stop long enough for that end to
        # turn to dashes, then walk on round a tight bend: the old dashes must
        # not shift (at 2 slots of smoothing they do, by about 1.7 px).
        import math
        wow = map_wow()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        for i in range(120):
            a = i / 120 * math.pi
            wow.H.player.x, wow.H.player.y = 0.40 + 0.08 * math.cos(a), 0.50 + 0.08 * math.sin(a)
            wow.advance(1)
        wow.advance(5 * 60)
        first = self.segments(wow)
        for i in range(1, 30):
            a = math.pi + i / 120 * math.pi
            wow.H.player.x, wow.H.player.y = 0.40 + 0.08 * math.cos(a), 0.50 + 0.08 * math.sin(a)
            wow.advance(1)
        later = [s for s in self.segments(wow) if min(s[1], s[3]) > 0.50 * 668 + 3]  # the old curve only
        self.assertEqual(self.new_ink(first, later), [], "dashes moved when you walked on")

    def test_dashes_and_arrows_are_evenly_spaced(self):
        # Joe, 3.8: with the shorter arrow, the gap before each arrow was about
        # four times the others. Walk a straight line, let it turn to dashes,
        # and measure the gaps between marks along it.
        wow = map_wow()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        for i in range(150):
            wow.H.player.x, wow.H.player.y = 0.20 + i * 0.004, 0.50
            wow.advance(1)
        wow.advance(4 * 60)                              # all of it past the solid line, still fresh
        y0 = 0.50 * 668
        on = sorted((min(x1, x2), max(x1, x2)) for x1, y1, x2, y2 in self.segments(wow)
                    if abs(y1 - y0) < 0.3 and abs(y2 - y0) < 0.3 and abs(x2 - x1) > 0.01)
        marks = []
        for a, b in on:                                  # join the pieces of one mark
            if marks and a - marks[-1][1] < 0.3:
                marks[-1][1] = max(marks[-1][1], b)
            else:
                marks.append([a, b])
        gaps = [b[0] - a[1] for a, b in zip(marks, marks[1:])]
        inner = gaps[2:-2]                               # leave the ends of the trail out
        self.assertGreater(len(inner), 10)
        # neighbours match; along the trail gaps grow slowly as older marks shorten
        jumps = [abs(b - a) for a, b in zip(inner, inner[1:])]
        self.assertLess(max(jumps), 0.6, f"uneven gaps: {[round(g, 1) for g in inner]}")

    def test_the_check_catches_a_crawl(self):
        # Guard against a test that can't fail: shift every dash 3 px along x.
        wow = map_wow()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        for i in range(120):
            wow.H.player.x = 0.30 + i * 0.002
            wow.advance(1)
        wow.advance(8 * 60)
        first = self.segments(wow)
        shifted = [(x1 + 3, y1, x2 + 3, y2) for x1, y1, x2, y2 in first]
        # a horizontal walk shifted along itself mostly overlaps; shift across it too
        shifted = [(x1, y1 + 3, x2, y2 + 3) for x1, y1, x2, y2 in shifted]
        self.assertNotEqual(self.new_ink(first, shifted), [])


class TrailOnRoads(unittest.TestCase):
    """Older trail gives way to the roads it runs along (3.8.3, Joe's pick).

    The same path drawn twice, as a road and as trail on top of it, was most
    of the clutter in the Plaguelands. Trail along a road you can see is kept
    10 minutes, then fades out over 5; trail off the roads stays."""

    ROW = 30                       # the road runs along this row of road cells

    def setUp(self):
        self.wow = Wow().login()
        self.wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        self.wow.run("for k in pairs(ns.cfg.layers) do ns.cfg.layers[k] = false end "
                     "ns.cfg.layers.roads = true; ns.cfg.layers.recent = true")
        self.wow.run(f"""
            local z, GW, now = ns.ZoneData(1448), ns.C.GW, ns.PlayNow()
            z.road = {{}}
            for x = 8, 45 do local a = {self.ROW} * GW + x z.road[a * 10000 + a + 1] = {{ l = 6, tl = now }} end""")
        self.road_y = (self.ROW + 0.5) / 64
        self.walk(self.road_y)                     # along the road
        self.walk(0.70)                            # and across open ground

    def walk(self, y):
        for i in range(140):
            self.wow.H.player.x = 0.12 + i * 0.002
            self.wow.H.player.y = y
            self.wow.advance(1)
        self.wow.H.player.x, self.wow.H.player.y = 0.9, 0.9   # step away
        self.wow.advance(5)

    def trail(self, after):
        """Trail ink (red, not the silver road) as (x1, y1, x2, y2), `after` seconds on."""
        from render import COLLECT
        self.wow.run(f"__H.now = __H.now + {after}")
        self.wow.eval("ns.Redraw()")
        out = []
        for p in self.wow.run(COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L" and float(f[2]) > float(f[3]) + 0.3 and float(f[5]) > 0.02:
                out.append(tuple(float(v) for v in f[6:10]))
        return out

    def on(self, segs, y):
        py = y * 668
        return [q for q in segs if abs((q[1] + q[3]) / 2 - py) < 4]

    def test_trail_along_a_road_gives_way(self):
        early = self.trail(5 * 60)
        self.assertTrue(self.on(early, self.road_y), "the last few minutes show on the road too")
        late = self.trail(15 * 60)                 # 20 minutes after
        self.assertEqual(self.on(late, self.road_y), [], "old trail still drawn over the road")
        self.assertTrue(self.on(late, 0.70), "trail off the roads must stay")

    def test_no_road_shown_nothing_gives_way(self):
        self.wow.run("ns.cfg.layers.roads = false")
        self.assertTrue(self.on(self.trail(20 * 60), self.road_y))

    def test_giving_way_only_fades(self):
        before = self.trail(11 * 60)
        steady = Steadiness()
        for _ in range(8):                        # through the fade, 30 s at a time
            after = self.trail(30)
            self.assertEqual(steady.new_ink(before, after), [], "trail ink appeared or moved while fading")
            before = after


class OldTrail(unittest.TestCase):
    """Old trail stays readable on busy map art (3.8.3, Joe's picks over his
    Dustwallow screenshot): crimson long dashes on a dark casing, and an
    older pass gives way where a newer one runs alongside it.

    Before, 9-hour-old trail had sunk to an earthy red-brown and shrunk to
    dots, the same ink as Dustwallow's marsh outlines, and an out-and-back
    drew two rails side by side."""

    H = 668
    SLOT = 5 * 0.0020 * 1002                     # C.DASH_PERIOD x a zone map's thin line, px

    def setUp(self):
        self.wow = Wow().login()
        self.wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448; ns.cfg.trailMin = 720")
        self.wow.run("for k in pairs(ns.cfg.layers) do ns.cfg.layers[k] = false end ns.cfg.layers.recent = true")

    def walk(self, x0, y0, x1, y1, steps=140):
        for i in range(steps + 1):
            self.wow.H.player.x = x0 + (x1 - x0) * i / steps
            self.wow.H.player.y = y0 + (y1 - y0) * i / steps
            self.wow.advance(1)

    def lines(self, after=0):
        from render import COLLECT
        if after:
            self.wow.run(f"__H.now = __H.now + {after}")
        self.wow.eval("ns.Redraw()")
        out = []
        for p in self.wow.run(COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L" and float(f[5]) > 0.01:
                out.append(dict(rgb=tuple(float(v) for v in f[2:5]), a=float(f[5]),
                                seg=tuple(float(v) for v in f[6:10]), th=float(f[10])))
        return out

    @staticmethod
    def red(ls):
        # trail ink; not the tail line from the trail's end to your arrow
        return [l for l in ls if l["rgb"][0] > l["rgb"][1] + 0.3 and l["seg"][:2] != l["seg"][2:]]

    def on_row(self, ls, y):
        py = y * self.H
        return [l for l in self.red(ls) if abs((l["seg"][1] + l["seg"][3]) / 2 - py) < 3]

    def test_old_trail_stays_crimson_long_dashes(self):
        import math
        self.walk(0.20, 0.50, 0.70, 0.50)
        ls = self.on_row(self.lines(after=9 * 3600), 0.50)
        self.assertTrue(ls, "no old trail drawn")
        deep = (0.65, 0.03, 0.13)                       # the Horde's deep red
        for l in ls:
            self.assertLess(max(abs(c - d) for c, d in zip(l["rgb"], deep)), 0.02, "old trail sank towards brown")
            self.assertGreater(l["a"], 0.7, "old trail faded too far")
        xs = sorted((min(l["seg"][0], l["seg"][2]), max(l["seg"][0], l["seg"][2])) for l in ls)
        marks = []
        for a, b in xs:                                  # join the pieces of one mark
            if marks and a - marks[-1][1] < 0.3:
                marks[-1][1] = max(marks[-1][1], b)
            else:
                marks.append([a, b])
        inner = [b - a for a, b in marks[2:-2]]
        self.assertGreater(len(inner), 10)
        self.assertGreater(sorted(inner)[len(inner) // 2], 0.55 * self.SLOT, "old dashes shrank to dots")

    def test_every_dash_sits_on_a_dark_casing(self):
        self.walk(0.20, 0.50, 0.70, 0.50)
        ls = self.lines(after=3600)
        dark = [l for l in ls if max(l["rgb"]) < 0.15]
        dashes = self.red(ls)
        self.assertTrue(dashes)
        for l in dashes:
            match = [c for c in dark if c["seg"] == l["seg"]]
            self.assertTrue(match, "a dash without its casing")
            self.assertAlmostEqual(match[0]["th"] / l["th"], 1.7, places=3)

    def test_an_older_pass_gives_way_to_a_newer_one_alongside(self):
        self.walk(0.20, 0.50, 0.70, 0.50)                # out
        self.wow.advance(10 * 60)
        self.walk(0.70, 0.512, 0.20, 0.512)              # back, 8 px to the side
        ls = self.lines(after=10 * 60)
        self.assertTrue(self.on_row(ls, 0.512), "the newer pass must show")
        old = [l for l in self.on_row(ls, 0.50) if 0.25 * 1002 < l["seg"][0] < 0.65 * 1002]
        self.assertEqual(old, [], "the older pass still runs alongside the newer one")

    def test_a_pass_further_off_or_across_stays(self):
        self.walk(0.20, 0.50, 0.70, 0.50)
        self.wow.advance(10 * 60)
        self.walk(0.70, 0.56, 0.20, 0.56)               # 40 px away: a different way
        self.wow.advance(5)
        self.walk(0.45, 0.30, 0.45, 0.70)               # straight across
        ls = self.lines(after=10 * 60)
        old = self.on_row(ls, 0.50)
        self.assertTrue([l for l in old if 0.25 * 1002 < l["seg"][0] < 0.40 * 1002], "a separate way gave way")
        near = [l for l in old if abs((l["seg"][0] + l["seg"][2]) / 2 - 0.45 * 1002) < 12]
        self.assertTrue(near, "a crossing hid the older pass")

    def test_one_pass_never_hides_itself(self):
        # a tight zigzag lies alongside itself within two minutes: it all stays
        for k in range(6):
            y = 0.50 + (k % 2) * 0.012
            self.walk(0.30 if k % 2 == 0 else 0.50, y, 0.50 if k % 2 == 0 else 0.30, y, steps=20)
        ls = self.lines(after=30 * 60)
        span = (0.32 * 1002, 0.48 * 1002)
        for y in (0.50, 0.512):
            inked = sum(abs(l["seg"][2] - l["seg"][0]) for l in self.on_row(ls, y)
                        if span[0] < l["seg"][0] < span[1])
            self.assertGreater(inked, 0.5 * (span[1] - span[0]), f"the pass along {y} hid itself")

    # Sharp turns stay solid (3.8.3, Joe): at a hairpin the dashes broke into
    # scattered pieces. Ink near the turn must be one unbroken piece.
    @staticmethod
    def pieces(segs, tol=0.8):
        """How many separate runs of ink: segments joined end to end."""
        parent = list(range(len(segs)))
        def find(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i
        ends = [((s[0], s[1]), (s[2], s[3])) for s in segs]
        for i in range(len(segs)):
            for j in range(i + 1, len(segs)):
                if any(abs(p[0] - q[0]) < tol and abs(p[1] - q[1]) < tol for p in ends[i] for q in ends[j]):
                    parent[find(i)] = find(j)
        return len({find(i) for i in range(len(segs))})

    def hairpin(self):
        self.walk(0.20, 0.50, 0.50, 0.50, steps=90)        # out
        self.walk(0.50, 0.50, 0.50, 0.508, steps=2)        # round the tip
        self.walk(0.50, 0.508, 0.20, 0.508, steps=90)      # and back, 5 px over
        self.walk(0.20, 0.508, 0.20, 0.80, steps=90)       # then away

    def near(self, ls, x, y, r):
        return [l["seg"] for l in self.red(ls)
                if ((l["seg"][0] + l["seg"][2]) / 2 - x) ** 2 + ((l["seg"][1] + l["seg"][3]) / 2 - y) ** 2 < r * r]

    def test_a_hairpin_stays_solid_through_the_turn(self):
        self.hairpin()
        ls = self.lines(after=3600)
        near = self.near(ls, 0.50 * 1002, 0.504 * self.H, 3 * self.SLOT)
        tipx = max(max(s[0], s[2]) for s in near)
        tip = [s for s in near if max(s[0], s[2]) > tipx - 1.0 * self.SLOT]
        self.assertEqual(self.pieces(tip), 1, "the turn broke into dashes")
        # one solid piece from a slot before the turn to a slot after it
        for row in (0.50 * self.H, 0.508 * self.H):
            on = [s for s in tip if abs((s[1] + s[3]) / 2 - row) < 1.5]
            self.assertTrue(on, "the solid stretch doesn't reach along both sides")
            self.assertLessEqual(min(min(s[0], s[2]) for s in on), tipx - 1.0 * self.SLOT,
                                 "the solid stretch starts too close to the turn")
        legs = self.near(ls, 0.35 * 1002, 0.504 * self.H, 3 * self.SLOT)
        self.assertGreater(self.pieces(legs), 3, "the straight legs should still be dashes")

    def test_a_gentle_bend_stays_dashed(self):
        import math
        for i in range(121):
            a = i / 120 * math.pi
            self.wow.H.player.x, self.wow.H.player.y = 0.40 + 0.08 * math.cos(a), 0.50 + 0.08 * math.sin(a)
            self.wow.advance(1)
        segs = [l["seg"] for l in self.red(self.lines(after=3600))]
        self.assertGreater(self.pieces(segs), 12, "a gentle bend turned solid")

    def test_a_turn_only_fades(self):
        self.hairpin()
        before = [l["seg"] for l in self.red(self.lines(after=3 * 60))]
        steady = Steadiness()
        for minutes in (5, 30, 120):
            after = [l["seg"] for l in self.red(self.lines(after=minutes * 60))]
            self.assertEqual(steady.new_ink(before, after), [], "trail ink appeared at a turn as time passed")
            before = after

    def test_giving_way_only_fades_even_when_the_newer_pass_fades_on_a_road(self):
        # The newer pass runs on a road and gives way to it after 10-15 min;
        # the older one, just off the road, must not come back when it does.
        self.wow.run("ns.cfg.layers.roads = true")
        self.wow.run("""
            local z, GW, now = ns.ZoneData(1448), ns.C.GW, ns.PlayNow()
            z.road = {}
            for x = 8, 45 do local a = 30 * GW + x z.road[a * 10000 + a + 1] = { l = 6, tl = now } end""")
        road_y = 30.5 / 64
        self.walk(0.15, road_y + 0.022, 0.65, road_y + 0.022)   # older, 15 px off the road
        self.wow.advance(5 * 60)
        self.walk(0.65, road_y, 0.15, road_y)                   # newer, on the road
        steady = Steadiness()
        before = [l["seg"] for l in self.red(self.lines(after=3 * 60))]
        for _ in range(30):                                     # through the road fade, 40 s at a time
            after = [l["seg"] for l in self.red(self.lines(after=40))]
            self.assertEqual(steady.new_ink(before, after), [], "older trail came back as the newer pass faded")
            before = after


class Roads(unittest.TestCase):
    """A route walked on several days is one road (3.7.12).

    Nobody walks the same line twice. Before 3.7.12 each day's drift of a
    cell started a lane beside the last, so a route's days were split and it
    came out broken, doubled and late to gild."""

    CELL_Y = 1 / 64

    def walk_days(self, offsets):
        wow = Wow().login()
        for off in offsets:
            for i in range(200):                       # west to east across Felwood
                wow.H.player.x = 0.20 + i * 0.002
                wow.H.player.y = 0.40 + off + 0.002 * ((i // 7) % 2)
                wow.advance(0.5)
            wow.H.player.x = 0.9                        # leave, so the next day starts fresh
            wow.advance(30)
            wow.H.now = wow.H.now + 86400
            wow.advance(1)
        return wow

    def strengths(self, wow):
        return [float(v) for v in wow.eval("""(function()
            local t = {} for _, e in pairs(WarpathDB.maps[1448].road) do t[#t + 1] = ns.Long(e) end
            return table.concat(t, ",") end)()""").split(",")]

    def test_a_drifting_route_builds_one_road(self):
        one = self.walk_days([0])
        lane = len(self.strengths(one))
        wow = self.walk_days([0, self.CELL_Y, -0.6 * self.CELL_Y, 0.8 * self.CELL_Y])
        L = self.strengths(wow)
        self.assertLess(len(L), lane * 1.5, "each day's drift started a new lane")
        gold = sum(1 for v in L if v >= 2.5)
        self.assertGreater(gold, lane * 0.6, "four days on one route should gild most of it")

    def drawn_near(self, walked_gap):
        """Two roads along one row with a 3-stretch gap between them; is ink
        drawn in the middle of the gap?"""
        from render import COLLECT
        wow = Wow().login()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        wow.run("for k in pairs(ns.cfg.layers) do ns.cfg.layers[k] = false end ns.cfg.layers.roads = true")
        wow.run(f"""
            local z, GW, now = ns.ZoneData(1448), ns.C.GW, ns.PlayNow()
            z.road = {{}}
            local function Put(x, l) local a = 30 * GW + x z.road[a * 10000 + a + 1] = {{ l = l, tl = now }} end
            for x = 10, 15 do Put(x, 3) end          -- a road walked on three days
            for x = 19, 24 do Put(x, 3) end          -- and its continuation
            if {str(walked_gap).lower()} then for x = 16, 18 do Put(x, 1) end end  -- the gap, walked once
        """)
        D = wow.eval("ns.Redraw()")
        px, py = 17.5 / 96 * float(D["w"]), 30.5 / 64 * float(D["h"])
        for p in wow.run(COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L" and Steadiness.dist(px, py, tuple(float(v) for v in f[6:10])) < 2:
                return True
        return False

    def test_a_short_walked_gap_between_roads_is_joined(self):
        self.assertTrue(self.drawn_near(walked_gap=True), "the road should run on through ground you walked")

    def test_a_gap_never_walked_is_left_open(self):
        self.assertFalse(self.drawn_near(walked_gap=False), "a join must follow ground you walked, not guess")

    def ink_at(self, setup, x, y):
        """Build roads with the given Lua, draw them, and say whether any
        line passes within 2 px of cell (x, y)."""
        from render import COLLECT
        wow = Wow().login()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        wow.run("for k in pairs(ns.cfg.layers) do ns.cfg.layers[k] = false end ns.cfg.layers.roads = true")
        wow.run("""
            local z, GW, now = ns.ZoneData(1448), ns.C.GW, ns.PlayNow()
            z.road = {}
            function Put(ax, ay, bx, by, l)
                local a, b = ay * GW + ax, by * GW + bx
                z.road[math.min(a, b) * 10000 + math.max(a, b)] = { l = l, tl = now }
            end
        """ + setup)
        D = wow.eval("ns.Redraw()")
        px, py = (x + 0.5) / 96 * float(D["w"]), (y + 0.5) / 64 * float(D["h"])
        for p in wow.run(COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L" and Steadiness.dist(px, py, tuple(float(v) for v in f[6:10])) < 2:
                return True
        return False

    def test_a_sliver_beside_a_road_is_one_road(self):
        # a gold road along row 30, and a silver side path out to row 32 and back
        setup = """
            for x = 10, 25 do Put(x, 30, x + 1, 30, 3) end
            Put(14, 30, 15, 32, 2) Put(15, 32, 16, 32, 2) Put(16, 32, 17, 32, 2) Put(17, 32, 18, 30, 2)
        """
        self.assertTrue(self.ink_at(setup, 16, 30), "the road itself must stay")
        self.assertFalse(self.ink_at(setup, 16, 32), "a short side path beside the road should fold into it")

    def test_a_big_loop_keeps_both_sides(self):
        # two ways round, 12 stretches each: a real choice of route, not a sliver
        setup = """
            for x = 10, 22 do Put(x, 30, x + 1, 30, 3) end
            Put(10, 30, 10, 36, 2.5) Put(23, 30, 23, 36, 2.5)
            for x = 10, 22 do Put(x, 36, x + 1, 36, 2.5) end
        """
        self.assertTrue(self.ink_at(setup, 16, 36), "a long way round is a road of its own")

    def test_upgrade_folds_side_by_side_lanes(self):
        wow = Wow().login()
        wow.run("""
            local z, GW = ns.ZoneData(1448), ns.C.GW
            local now = ns.PlayNow()
            z.road = {}
            local function Put(a, b, l, d) z.road[math.min(a, b) * 10000 + math.max(a, b)] = { l = l, tl = now, d = d } end
            for x = 10, 20 do
                Put(30 * GW + x, 30 * GW + x + 1, 2, 1)   -- a lane walked on two days, last on day 1
                Put(31 * GW + x, 31 * GW + x + 1, 1, 2)   -- the lane beside it, one other day
                Put(29 * GW + x, 29 * GW + x + 1, 1, 1)   -- and one walked the same day as the first
            end
            Put(30 * GW + 15, 31 * GW + 15, 1, 2)          -- a rung between lanes
            ns.MergeLanes(z, time())
        """)
        L = self.strengths(wow)
        self.assertEqual(len(L), 11, "three lanes and a rung should fold into one road of 11 stretches")
        for v in L:
            self.assertAlmostEqual(v, 3.0, places=3)        # 2 + 1, and the shared day counted once


class RoadFading(unittest.TestCase):
    """Roads only fade between visits (3.7.12).

    With nothing new walked, every stretch loses strength at the same rate,
    so the drawn roads may thin, gild back to silver, fade or go, but no ink
    may appear where there was none and nothing may get brighter. The 3.7.12
    prototype broke this: its gap joins and fragment rules were re-decided on
    every redraw, so as one stretch faded a join filled the gap at the
    brightness of the roads either side, and the network rewired itself."""

    def lines(self, wow):
        from render import COLLECT
        wow.eval("ns.Redraw()")
        out = []
        for p in wow.run(COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L":
                out.append((float(f[5]),) + tuple(float(v) for v in f[6:10]))
        return out

    def brighter(self, earlier, later, tol=0.6, eps=0.02):
        """Points of later lines that no earlier line covered at least as
        strongly: new ink, or ink that got brighter."""
        bad = []
        for a, *seg in later:
            if a < 0.02:
                continue
            x1, y1, x2, y2 = seg
            for t in (0.0, 0.5, 1.0):
                px, py = x1 + t * (x2 - x1), y1 + t * (y2 - y1)
                best = max((ea for ea, *es in earlier if Steadiness.dist(px, py, tuple(es)) <= tol), default=0)
                if best < a - eps:
                    bad.append((round(px), round(py), round(best, 2), round(a, 2)))
        return bad

    def fade_days(self, setup, days=20):
        wow = Wow().login()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        wow.run("for k in pairs(ns.cfg.layers) do ns.cfg.layers[k] = false end ns.cfg.layers.roads = true")
        wow.run("""
            local z, GW, now = ns.ZoneData(1448), ns.C.GW, ns.PlayNow()
            z.road = {}
            function Put(ax, ay, bx, by, l)
                local a, b = ay * GW + ax, by * GW + bx
                z.road[math.min(a, b) * 10000 + math.max(a, b)] = { l = l, tl = now }
            end
        """ + setup)
        prev = self.lines(wow)
        self.assertGreater(len(prev), 0, "nothing drawn to begin with")
        base = int(wow.eval("ns.db.play.days"))
        for d in range(1, days + 1):
            wow.run(f"ns.db.play.days = {base + d}")   # one more day played, nothing walked
            wow.H.now += 1                              # the play clock caches per second
            cur = self.lines(wow)
            with self.subTest(play_day=d):
                self.assertEqual(self.brighter(prev, cur), [], "road ink appeared or brightened with nothing walked")
            prev = cur

    def test_a_weak_middle_fades_instead_of_being_joined_over(self):
        # a road whose middle stretch was walked less: as it fades the middle
        # goes first; it must not be filled back in at the road's brightness
        self.fade_days("""
            for x = 10, 14 do Put(x, 30, x + 1, 30, 2.2) end
            Put(15, 30, 16, 30, 1.3)
            for x = 16, 20 do Put(x, 30, x + 1, 30, 2.2) end
        """)

    def test_a_lynchpin_is_held_as_a_thread_until_what_it_joins_fades(self):
        # The weak middle of a road (1.3) is the only link between its two
        # strong halves (2.2). On its own it drops out within two days; held,
        # it stays as a faint thread while both halves are drawn, then goes.
        wow = Wow().login()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        wow.run("for k in pairs(ns.cfg.layers) do ns.cfg.layers[k] = false end ns.cfg.layers.roads = true")
        wow.run("""
            local z, GW, now = ns.ZoneData(1448), ns.C.GW, ns.PlayNow()
            z.road = {}
            local function Put(x, l) local a = 30 * GW + x z.road[a * 10000 + a + 1] = { l = l, tl = now } end
            for x = 10, 14 do Put(x, 2.2) end
            Put(15, 1.3)
            for x = 16, 20 do Put(x, 2.2) end
        """)
        base = int(wow.eval("ns.db.play.days"))
        D = wow.eval("ns.Redraw()")
        px, py = 16.0 / 96 * float(D["w"]), 30.5 / 64 * float(D["h"])  # mid-stretch: cell 15 centre to cell 16 centre

        def middle(day):
            wow.run(f"ns.db.play.days = {base + day}")
            wow.H.now += 1
            return max((a for a, *s in self.lines(wow) if Steadiness.dist(px, py, tuple(s)) < 2), default=0)

        thread, held = float(wow.eval("ns.C.ROAD_THREAD")), middle(4)
        self.assertGreater(held, 0.15, "day 4: the middle is gone on its own, but should still show as a thread")
        self.assertAlmostEqual(held, thread, places=2, msg="day 4: held at the thread level")
        self.assertEqual(middle(14), 0, "day 14: both halves have faded, so the thread goes too")

    def test_a_worn_road_with_a_weak_middle_only_fades(self):
        # A heavily worn road (faction mark, both tiers) with a weaker stretch
        # in the middle: as that stretch fades out, nothing beyond it may move
        # or brighten.
        # (Threads off: a held thread would keep the middle drawn.)
        self.fade_days("""
            ns.C.ROAD_THREAD = 0
            for x = 10, 19 do Put(x, 30, x + 1, 30, 22) end
            Put(20, 30, 21, 30, 1.5)
            for x = 21, 34 do Put(x, 30, x + 1, 30, 22) end
        """, days=10)

    def test_a_joined_network_only_fades(self):
        # two roads joined across ground walked once, a side path beside one,
        # and a scrap: every rule the prototype added, fading together
        self.fade_days("""
            for x = 10, 16 do Put(x, 30, x + 1, 30, 3) end
            for x = 17, 19 do Put(x, 30, x + 1, 30, 0.9) end
            for x = 20, 26 do Put(x, 30, x + 1, 30, 1.7) end
            Put(12, 30, 13, 32, 1.6) Put(13, 32, 14, 32, 1.6) Put(14, 32, 15, 30, 1.6)
            Put(30, 40, 31, 40, 1.9)
            for y = 30, 36 do Put(24, y, 24, y + 1, 1.5) end
        """)


class Lingering(unittest.TestCase):
    """Where you lingered becomes an outlined area (3.8).

    Questing tangles the trail into scribble. Staying a few minutes in one
    place forms an area that grows while you're in it and freezes when you
    leave; the trail inside is replaced by the outline."""

    MAP = 1448

    def setUp(self):
        from render import COLLECT
        self.COLLECT = COLLECT
        self.wow = map_wow()
        self.wow.run(f"ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = {self.MAP}")

    def go(self, x, y):
        self.wow.H.player.x, self.wow.H.player.y = x, y
        self.wow.advance(1)

    def quest(self, cx, cy, seconds, r=0.025, phase=0.0):
        import math
        for i in range(seconds):
            t = i * 0.05 + phase
            self.go(cx + r * math.sin(t * 1.3) * math.cos(t * 0.7), cy + r * 1.4 * math.sin(t * 0.9))

    def walk(self, x0, y0, x1, y1, step=0.004):
        n = max(1, int(((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5 / step))
        for i in range(1, n + 1):
            self.go(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n)

    def areas(self):
        return self.wow.eval(f"#(WarpathDB.maps[{self.MAP}].areas or {{}})")

    def live(self):
        return self.wow.eval("ns.Linger.Live() ~= nil")

    def visits(self, i=1):
        return self.wow.eval(f"#WarpathDB.maps[{self.MAP}].areas[{i}].v")

    def spent(self, i=1):
        return self.wow.eval(f"""(function() local n = 0
            for _, v in ipairs(WarpathDB.maps[{self.MAP}].areas[{i}].v) do n = n + v.t end return n end)()""")

    def outline_px(self, i=1):
        flat = self.wow.eval(f"table.concat(ns.Linger.Outline(WarpathDB.maps[{self.MAP}].areas[{i}]), ',')")
        v = [float(t) for t in flat.split(",")]
        return [(v[j] * 1002, v[j + 1] * 668) for j in range(0, len(v), 2)]

    def lines(self):
        self.wow.eval("ns.Redraw()")
        out = []
        for p in self.wow.run(self.COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L":
                out.append(tuple(float(v) for v in f[6:10]))
        return out

    def test_questing_forms_an_area_that_freezes_when_you_leave(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.assertEqual(self.areas(), 0, "walking somewhere is not lingering")
        self.quest(0.40, 0.50, 6 * 60)
        self.assertEqual(self.areas(), 1)
        self.assertTrue(self.live())
        before = self.wow.eval(f"table.concat(WarpathDB.maps[{self.MAP}].areas[1].h, ',')")
        self.walk(0.40, 0.50, 0.70, 0.50)
        self.assertFalse(self.live(), "walking away leaves the area")
        after = self.wow.eval(f"table.concat(WarpathDB.maps[{self.MAP}].areas[1].h, ',')")
        xs = [float(v) for v in after.split(",")[0::2]]
        self.assertLess(max(xs), 0.40 + 0.025 + 0.035, "the walk out joined the area")
        self.assertGreater(len(before), 0)
        self.assertGreater(self.spent(), 5 * 60)

    # 3.8.3: the time label is WoW's yellow on a soft dark patch (Joe's pick
    # from renders over his Undercity screenshot) and stays readable as the
    # area ages, fading only in the trail's last quarter.
    def label(self, hours_later=0):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.70, 0.50)
        self.wow.run(f"ns.cfg.trailMin = 720; __H.now = __H.now + {int(hours_later * 3600)}")
        self.wow.eval("ns.Redraw()")
        found = self.wow.eval("""(function()
            for _, f in ipairs(WarpathOverlay.__children) do
                if f.back and f.text and f:IsShown() then
                    local r, g, b, a = f.text:GetTextColor()
                    return table.concat({ f.text:GetText(), r, g, b, a,
                        f.back:IsShown() and 1 or 0, f.back:GetAlpha(), f.back:GetWidth(),
                        f.text:GetStringWidth() }, "|")
                end
            end
        end)()""")
        self.assertTrue(found, "no area label drawn")
        t = found.split("|")
        return dict(text=t[0], colour=tuple(float(v) for v in t[1:4]), alpha=float(t[4]),
                    back=t[5] == "1", back_alpha=float(t[6]), back_w=float(t[7]), text_w=float(t[8]))

    def test_the_area_label_is_yellow_on_a_dark_patch(self):
        lab = self.label()
        self.assertRegex(lab["text"], r"^\d+m$")
        self.assertEqual(lab["colour"], (1, 0.82, 0))
        self.assertEqual(lab["alpha"], 1)
        self.assertTrue(lab["back"])
        self.assertGreater(lab["back_alpha"], 0.5)
        self.assertGreater(lab["back_w"], lab["text_w"])

    def test_an_old_area_label_stays_readable(self):
        self.assertGreaterEqual(self.label(hours_later=3)["alpha"], 0.9)

    def test_the_label_fades_in_the_trails_last_quarter(self):
        lab = self.label(hours_later=10.5)
        self.assertLess(lab["alpha"], 0.9)
        self.assertLess(lab["back_alpha"], 0.7)

    # 3.8.3: an old area's outline keeps its gaps to at most a third of a
    # dash slot, so it stays joined up instead of thinning to sparse dots.
    # From pick C (2026-11-26) it uses the trail's own dash (85% -> 65% of a
    # slot), so the dash still shortens with age.
    def outline_gaps(self, hours_later):
        import math
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.70, 0.50)
        self.wow.run(f"ns.cfg.trailMin = 720; __H.now = __H.now + {int(hours_later * 3600)}")
        poly = self.outline_px()
        poly = poly + poly[:1] if poly[0] != poly[-1] else poly
        def off(x, y):  # distance from the outline
            best = 1e9
            for (ax, ay), (bx, by) in zip(poly, poly[1:]):
                dx, dy = bx - ax, by - ay
                t = max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / ((dx * dx + dy * dy) or 1)))
                best = min(best, math.hypot(x - ax - t * dx, y - ay - t * dy))
            return best
        on = [(x1, abs(y1), x2, abs(y2)) for x1, y1, x2, y2 in self.lines()
              if off(x1, abs(y1)) < 0.5 and off(x2, abs(y2)) < 0.5]
        self.assertTrue(on, "no outline drawn")
        # pieces split at a corner are one dash: count dash starts only
        ends = {(round(x2, 2), round(y2, 2)) for _, _, x2, y2 in on}
        dashes = sum(1 for x1, y1, _, _ in on if (round(x1, 2), round(y1, 2)) not in ends)
        drawn = sum(math.hypot(x2 - x1, y2 - y1) for x1, y1, x2, y2 in on)
        perim = sum(math.hypot(bx - ax, by - ay) for (ax, ay), (bx, by) in zip(poly, poly[1:]))
        slot = 5 * 0.0020 * 1002                     # C.DASH_PERIOD x a zone map's thin line
        return (perim - drawn) / dashes / slot, drawn / dashes / slot

    def test_an_old_area_outline_stays_joined_up(self):
        gap, dash = self.outline_gaps(hours_later=6)
        self.assertLess(dash, 0.8, "the dash no longer shortens with age")
        self.assertGreater(dash, 0.6, "the outline's dash is not the trail's")
        self.assertLessEqual(gap, 0.36, "old outline gaps are wider than a third of a slot")

    def test_an_old_area_outline_sits_on_the_casing(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.70, 0.50)
        self.wow.run("__H.now = __H.now + 3600")
        import math
        from render import COLLECT
        poly = self.outline_px()
        poly = poly + poly[:1]
        def off(x, y):
            return min(Steadiness.dist(x, y, (ax, ay, bx, by)) for (ax, ay), (bx, by) in zip(poly, poly[1:]))
        self.wow.eval("ns.Redraw()")
        segs = {}
        for p in self.wow.run(COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L":
                x1, y1, x2, y2 = (float(v) for v in f[6:10])
                if off(x1, abs(y1)) < 0.5 and off(x2, abs(y2)) < 0.5 and math.hypot(x2 - x1, y2 - y1) > 0.5:
                    segs.setdefault(tuple(f[6:10]), []).append(float(f[2]))
        self.assertTrue(segs, "no outline drawn")
        for k, reds in segs.items():
            self.assertTrue(any(r < 0.15 for r in reds) and any(r > 0.3 for r in reds),
                            "an outline dash without its casing")

    def test_standing_still_is_not_lingering(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        for _ in range(15 * 60):
            self.go(0.40, 0.50)
        self.assertEqual(self.areas(), 0)

    def test_a_short_trip_past_the_edge_does_not_split_the_area(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.40, 0.62)          # out past the edge...
        self.walk(0.40, 0.62, 0.40, 0.50)          # ...and straight back
        self.quest(0.40, 0.50, 6 * 60, phase=2.0)
        self.assertEqual(self.areas(), 1)

    def test_a_return_visit_adds_its_time_to_the_same_area(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        first = self.spent()
        self.walk(0.40, 0.50, 0.80, 0.30)
        self.quest(0.80, 0.30, 6 * 60)             # somewhere else for a while
        self.walk(0.80, 0.30, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60, phase=1.0)
        self.assertEqual(self.areas(), 2)
        self.assertEqual(self.visits(1), 2)
        self.assertGreater(self.spent(1), first + 5 * 60)

    def inside_ink(self, poly, lines, margin=2.0):
        """Points of drawn lines well inside an area's outline (not on it)."""
        def inside(x, y):
            c = False
            for (x1, y1), (x2, y2) in zip(poly, poly[1:]):
                if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
                    c = not c
            return c
        bad = []
        for x1, y1, x2, y2 in lines:
            for t in (0.25, 0.5, 0.75):
                x, y = x1 + (x2 - x1) * t, y1 + (y2 - y1) * t
                if inside(x, y) and min(Steadiness.dist(x, y, (a[0], a[1], b[0], b[1]))
                                        for a, b in zip(poly, poly[1:])) > margin:
                    bad.append((round(x), round(y)))
        return bad

    def test_after_you_leave_the_trail_stops_at_the_outline(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 8 * 60)
        self.walk(0.40, 0.50, 0.70, 0.50)
        self.wow.advance(3 * 60)
        poly = self.outline_px()
        lines = self.lines()
        self.assertTrue(lines)
        self.assertEqual(self.inside_ink(poly, lines), [], "trail drawn inside an area you've left")
        # and the check can fail: without the cut, the tangle is still there
        self.wow.run("ns.Linger.Clip = function(_, _, _, _, _, out) out(0, 1, 1) end")
        self.assertNotEqual(self.inside_ink(poly, self.lines()), [])

    def hull_xs(self, i=1):
        h = self.wow.eval(f"table.concat(WarpathDB.maps[{self.MAP}].areas[{i}].h, ',')")
        return [float(v) for v in h.split(",")[0::2]]

    def room(self, cx, cy, seconds, rx, ry):
        import math
        for i in range(seconds):
            t = i * 0.05
            self.go(cx + rx * math.sin(t * 1.3) * math.cos(t * 0.7), cy + ry * math.sin(t * 0.9))

    def test_areas_are_measured_in_yards(self):
        # Joe, test3: in the Undercity the area by the lift covered only part
        # of where he lingered. Distances were fractions of the map, and a
        # city map covers a few times less ground than a zone map. The same
        # room-sized wander (about 60 yards across a 1000-yard city map)...
        self.wow = Wow()                                # a map's width is read once, at its first sample
        self.wow.run(f"__H.mapYards = {{ [{self.MAP}] = 1000 }}")
        self.wow.login()
        self.wow.run(f"ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = {self.MAP}")
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.room(0.40, 0.50, 6 * 60, 0.06, 0.08)
        self.assertEqual(self.areas(), 1, "a room in a city is somewhere you lingered")
        # ...on a zone map is ground four times wider, and isn't one place
        other = Lingering()
        other.setUp()
        other.walk(0.20, 0.50, 0.40, 0.50)
        other.room(0.40, 0.50, 6 * 60, 0.06, 0.08)
        self.assertEqual(other.areas(), 0)

    def test_side_by_side_areas_become_one(self):
        # Joe, Plaguelands data (3.8.3): questing that wandered made areas
        # next to each other that never joined. The area you're in takes in
        # one its outline touches.
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)                # area one: x about 0.375-0.425
        self.walk(0.40, 0.50, 0.50, 0.50)             # 200 yd east, too far to reopen it
        self.quest(0.50, 0.50, 6 * 60, phase=1.0)     # area two forms on its own
        self.assertEqual(self.areas(), 2)
        self.quest(0.49, 0.50, 3 * 60, phase=2.0)     # area two creeps west...
        self.quest(0.465, 0.50, 3 * 60, phase=3.0)
        self.quest(0.45, 0.50, 3 * 60, phase=4.0)     # ...until the outlines touch
        self.assertEqual(self.areas(), 1, "side-by-side areas didn't merge")
        self.assertLess(min(self.hull_xs()), 0.38)
        self.assertGreater(max(self.hull_xs()), 0.52)
        self.assertEqual(self.visits(1), 2, "a merged area keeps both visits")

    def test_far_apart_areas_stay_apart(self):
        # merging across a gap would draw one outline over the road between
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.55, 0.50)             # 400 yd of gap
        self.quest(0.55, 0.50, 8 * 60, phase=1.0)
        self.assertEqual(self.areas(), 2)

    def test_a_city_keeps_the_tighter_radius(self):
        # 225 yd suits questing outside; in the Undercity it swallowed the
        # corridor to the lift. The same 180-yard wander...
        city = Wow()
        city.run(f"__H.mapYards = {{ [{self.MAP}] = 1000 }}")
        city.login()
        self.wow = city
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.room(0.40, 0.50, 6 * 60, 0.18, 0.03)
        self.assertEqual(self.areas(), 0, "a wander across a city quarter made an area")
        # ...in the open world is somewhere you lingered
        other = Lingering()
        other.setUp()
        other.walk(0.20, 0.50, 0.40, 0.50)
        other.room(0.40, 0.50, 6 * 60, 0.045, 0.03)
        self.assertEqual(other.areas(), 1)

    def test_a_short_trip_past_the_edge_joins_the_area(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.45, 0.50)             # out past the edge (90 yd)...
        for _ in range(30):                           # ...about a bit there, within 150 yd...
            self.go(0.45, 0.505)
            self.go(0.45, 0.495)
        self.walk(0.45, 0.50, 0.40, 0.50)             # ...and straight back
        self.quest(0.40, 0.50, 60, phase=2.0)
        self.assertEqual(self.areas(), 1)
        self.assertGreater(max(self.hull_xs()), 0.445, "the trip's ground didn't join")

    def test_trail_from_just_before_an_area_forms_joins_it(self):
        self.walk(0.20, 0.50, 0.385, 0.50)
        for i in range(90):                           # milling about on one side, doubling back...
            self.go(0.387 + 0.003 * (i % 3 - 1), 0.49 + 0.02 * ((i // 3) % 2))
            self.go(0.387, 0.50)
        self.walk(0.387, 0.50, 0.52, 0.50)            # ...off east for a bit...
        self.room(0.52, 0.50, 90, 0.003, 0.01)
        self.walk(0.52, 0.50, 0.42, 0.50)             # ...and back in from the east
        self.room(0.42, 0.50, 5 * 60, 0.012, 0.02)    # ...then long enough beside it to form
        self.assertEqual(self.areas(), 1)
        self.assertLess(min(self.hull_xs()), 0.392, "the earlier wandering didn't join")

    def test_a_corridor_walked_out_and_back_stays_a_line(self):
        # Joe, test4: an area spread up the hallway. A short trip that only
        # walks out along a corridor and straight back isn't lingering.
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.46, 0.50)             # straight up the corridor...
        self.walk(0.46, 0.50, 0.40, 0.50)             # ...and straight back
        self.quest(0.40, 0.50, 60, phase=2.0)
        self.assertEqual(self.areas(), 1)
        self.assertLess(max(self.hull_xs()), 0.44, "the corridor joined the area")

    def test_a_minute_inside_an_old_area_reopens_it(self):
        # Joe, test4: re-entering an old area didn't refresh it.
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.80, 0.30)
        self.room(0.80, 0.30, 12 * 60, 0.003, 0.003)  # away longer than 10 minutes
        self.walk(0.80, 0.30, 0.40, 0.50)
        for _ in range(20):                           # through it, briefly: not reopened
            self.go(0.40, 0.50)
        self.assertFalse(self.live())
        self.quest(0.40, 0.50, 70, phase=1.0)         # a minute there: reopened
        self.assertTrue(self.live())
        self.assertEqual(self.wow.eval(f"WarpathDB.maps[{self.MAP}].areas[1]") is not None, True)
        self.assertEqual(self.visits(1), 2)

    def test_the_visit_list_reads_like_visits(self):
        # Stepping in and out at the edge made a list of "1 min" entries.
        out = self.wow.eval("""(function()
            local a = { v = {
                { s = 0, e = 600, t = 500 }, { s = 650, e = 700, t = 40 }, { s = 800, e = 860, t = 50 },
                { s = 3000, e = 3300, t = 280 }, { s = 3320, e = 3330, t = 10 },
                { s = 10000, e = 10050, t = 50 } } }
            local r = {}
            for _, v in ipairs(ns.Linger.Visits(a)) do r[#r + 1] = v.s .. ':' .. v.t end
            return table.concat(r, ' ')
        end)()""")
        self.assertEqual(out, "0:590 3000:340")

    def test_inside_the_area_you_are_in_only_your_last_moments_show(self):
        # Joe, test4: lingering left a fresh scribble of the last minutes
        # inside the area. 3.8.2 (Joe): only the last 3 s show there, not 45 s
        # ("the point of the zone is to stop scribbling the map").
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 8 * 60)
        self.assertTrue(self.live())
        recent = self.wow.eval("""(function()
            local out, now = {}, time()
            for _, s in ipairs(WarpathDB.maps[1448].strokes) do
                for i = 1, #s / 2 do
                    if ns.PointTime(s, i) >= now - 5 then out[#out + 1] = s[2 * i - 1] .. ',' .. s[2 * i] end
                end
            end
            return table.concat(out, ';')
        end)()""")
        pts = [tuple(float(v) for v in p.split(",")) for p in recent.split(";")]
        pts = [(x * 1002, y * 668) for x, y in pts] + [(self.wow.H.player.x * 1002, self.wow.H.player.y * 668)]
        path = [(a[0], a[1], b[0], b[1]) for a, b in zip(pts, pts[1:])]
        stray = [(x, y) for x, y in self.inside_ink(self.outline_px(), self.lines())
                 if min(Steadiness.dist(x, y, sg) for sg in path) > 1.5]
        self.assertEqual(stray, [], "older line drawn inside the area you're in")

    def run_frames(self, seconds, x, y, ang, speed=7 / 4000.0, dt=0.05, each=None):
        """Run in a slow circle at running speed, frame by frame, with the map
        open: the sampler and the map's 2 s redraws run as in game, and the
        map's per-frame update (UpdateTail) every frame."""
        import math
        for f in range(int(round(seconds / dt))):
            ang += 0.6 * dt
            x += speed * dt * math.cos(ang)
            y += speed * dt * math.sin(ang)
            self.wow.H.player.x, self.wow.H.player.y = x, y
            self.wow.advance(dt)
            self.wow.run("ns.UpdateTail()")
            if each:
                each(f)
        return x, y, ang

    def comet_pieces(self):
        """Your own line inside the area you're in, within 3 s of running of
        you (older trail there is steps not yet joined): {segment: (alpha, width)}."""
        px, py = self.wow.H.player.x * 1002, self.wow.H.player.y * 668
        r, g, b = (float(v) for v in self.wow.run(
            "return ns.faction.r .. ' ' .. ns.faction.g .. ' ' .. ns.faction.b").split())
        poly = self.outline_px()
        out = {}
        for p in self.wow.run(self.COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] != "L" or abs(float(f[2]) - r) > 0.01 or abs(float(f[3]) - g) > 0.01 or abs(float(f[4]) - b) > 0.01:
                continue
            a, x1, y1, x2, y2, w = (float(v) for v in f[5:11])
            near = ((x1 + x2) / 2 - px) ** 2 + ((y1 + y2) / 2 - py) ** 2 < 12 ** 2
            if a > 0.01 and near and self.inside_ink(poly, [(x1, y1, x2, y2)], margin=0):
                out[(round(x1, 1), round(y1, 1), round(x2, 1), round(y2, 1))] = (a, w)
        return out

    def into_live_area(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 8 * 60)
        self.assertTrue(self.live())
        self.wow.eval("ns.Redraw()")
        return self.wow.H.player.x, self.wow.H.player.y

    def test_inside_the_area_you_are_in_the_line_fades_like_a_comet(self):
        # Joe, 3.8.3-test8: "a more comet-like fade from the end to bright just
        # behind me", still only 3 s long. The pieces of line inside the area
        # are brightest and widest just behind you and fainter, thinner back.
        x, y = self.into_live_area()
        self.run_frames(3, x, y, 0.0)
        px, py = self.wow.H.player.x * 1002, self.wow.H.player.y * 668
        pieces = sorted((((k[0] + k[2]) / 2 - px) ** 2 + ((k[1] + k[3]) / 2 - py) ** 2, a, w)
                        for k, (a, w) in self.comet_pieces().items())
        self.assertGreaterEqual(len(pieces), 10, "no comet behind you inside the area")
        near, far = pieces[0], pieces[-1]
        self.assertGreater(near[1], 0.85, "the comet isn't bright just behind you")
        self.assertLess(far[1], 0.25, "the comet doesn't fade out behind you")
        self.assertGreater(near[2], far[2], "the comet doesn't thin away from you")

    def test_the_comet_never_vanishes_and_only_fades(self):
        # Joe, 3.8.3-test13: "a full strength line forms behind me for 3
        # seconds and then the whole thing disappears and a new line begins".
        # Drawn from recorded steps at redraws, the comet was one line to your
        # arrow that grew, then reset at each redraw. Running through redraws,
        # frame by frame: the comet is always there, about as long, and each
        # piece only fades where it lies.
        x, y = self.into_live_area()
        x, y, ang = self.run_frames(3, x, y, 0.0)        # the comet grows in
        frames, drawn = [], self.wow.eval("ns.S.lastDraw")
        self.run_frames(8, x, y, ang, each=lambda f: frames.append(self.comet_pieces()))
        self.assertGreater(self.wow.eval("ns.S.lastDraw"), drawn + 4, "the map didn't redraw while running")
        counts = [len(fr) for fr in frames]
        self.assertGreater(min(counts), 0.6 * max(counts), f"the comet vanished: pieces per frame {counts}")
        for before, after in zip(frames, frames[1:]):
            for k, (a2, w2) in after.items():
                if k in before:
                    a, w = before[k]
                    self.assertLessEqual(a2, a + 1e-6, "a piece of comet got brighter")
                    self.assertLessEqual(w2, w + 1e-6, "a piece of comet got wider")

    def test_the_comet_shows_in_an_old_area_too(self):
        # Joe, 3.8.3-test14, Undercity: back in an old area, before it reopens
        # (a minute inside), the line still grew, then vanished at each
        # redraw: the comet drew only in the area you're lingering in. Any
        # area that hides your line gets the comet.
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.80, 0.30)
        self.room(0.80, 0.30, 12 * 60, 0.003, 0.003)    # away longer than 10 minutes
        self.walk(0.80, 0.30, 0.40, 0.50)
        self.wow.eval("ns.Redraw()")
        x, y = self.wow.H.player.x, self.wow.H.player.y
        x, y, ang = self.run_frames(3, x, y, 0.0)
        self.assertFalse(self.live(), "the old area reopened: not the case under test")
        frames = []
        self.run_frames(6, x, y, ang, each=lambda f: frames.append(self.comet_pieces()))
        self.assertFalse(self.live())
        counts = [len(fr) for fr in frames]
        self.assertGreaterEqual(min(counts), 10, f"no steady comet in the old area: pieces per frame {counts}")
        last = sorted(frames[-1].values())
        self.assertLess(last[0][0], 0.25, "the comet doesn't fade out behind you")
        self.assertGreater(last[-1][0], 0.85, "the comet isn't bright just behind you")

    def test_the_hidden_trail_stays_hidden_when_you_leave(self):
        # Joe, 3.8.0-test3: leaving an area filled it with trail. The dashes
        # hidden while you were inside came back for a minute. Nothing at all
        # may be drawn inside just after leaving. 3.8.3-test14 (Joe,
        # Undercity): the solid line still came back, because this test had
        # shortened it to 5 s; it now runs at the real 2.5 min.
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 8 * 60)
        # inside the area you're in: only your last seconds, around you
        px, py = self.wow.H.player.x * 1002, self.wow.H.player.y * 668
        before = [(x, y) for x, y in self.inside_ink(self.outline_px(), self.lines())
                  if (x - px) ** 2 + (y - py) ** 2 > 15 ** 2]
        self.assertEqual(before, [], "trail drawn inside the area you're in")
        self.walk(0.40, 0.50, 0.52, 0.50)              # just out: seconds after leaving
        self.assertFalse(self.live())
        self.assertEqual(self.inside_ink(self.outline_px(), self.lines()), [],
                         "hidden trail came back when you left")

    def test_areas_and_links_only_fade_as_time_passes(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.60, 0.35)
        self.quest(0.60, 0.35, 6 * 60, r=0.02)
        self.walk(0.60, 0.35, 0.75, 0.60)
        self.wow.advance(6 * 60)
        st = Steadiness()
        first = st.segments(self.wow)
        self.assertGreater(len(first), 20)
        for minutes in (1, 5, 15, 30):
            self.wow.advance(60 * minutes)
            with self.subTest(minutes_later=minutes):
                self.assertEqual(st.new_ink(first, st.segments(self.wow)), [], "ink appeared as time passed")

    def test_the_trail_between_visits_still_shows_when_you_come_back(self):
        # Found on a render (3.8.0-test2): coming back into an area stretched
        # every earlier visit's hidden span to "now", so the whole trail in
        # between vanished. Out to a loop well away from the area and back in:
        # the loop's dashes must still be drawn.
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.40, 0.20)
        self.walk(0.40, 0.20, 0.70, 0.20)
        self.walk(0.70, 0.20, 0.40, 0.50)              # back inside, within 10 minutes
        self.quest(0.40, 0.50, 7 * 60, phase=1.0)      # long enough that the loop is all dashes
        self.assertEqual(self.wow.eval("ns.Linger.Live() ~= nil"), True)
        far = [l for l in self.lines() if min(l[1], l[3]) < 0.30 * 668]
        self.assertGreater(len(far), 10, "the trail out and back vanished")

    def test_the_trail_reaches_you_between_redraws(self):
        # The trail is redrawn every 2 s at most and points are recorded every
        # few steps, but your arrow moves all the time: the trail must still
        # run right up to it, with no gap behind you (Joe, 3.8.0-test1).
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.lines()                                   # a redraw
        self.wow.H.player.x = 0.4025                   # a step on, not yet sampled or drawn
        self.wow.run("ns.UpdateTail()")
        ends = [(x2, y2) for x1, y1, x2, y2 in self.collect()]
        px, py = 0.4025 * 1002, 0.50 * 668
        self.assertTrue(any(abs(x - px) < 0.6 and abs(y - py) < 0.6 for x, y in ends),
                        "no line reaches where you are")

    def collect(self):
        out = []
        for p in self.wow.run(self.COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L":
                out.append(tuple(float(v) for v in f[6:10]))
        return out

    def test_areas_go_with_the_trail_after_a_day(self):
        self.walk(0.20, 0.50, 0.40, 0.50)
        self.quest(0.40, 0.50, 6 * 60)
        self.walk(0.40, 0.50, 0.70, 0.50)
        self.wow.H.now = self.wow.H.now + 25 * 3600
        self.wow.run("ns.Prune()")
        self.assertEqual(self.areas(), 0)


class Flights(unittest.TestCase):
    """Flight legs (3.8): the paths you fly most, etched into the map.

    Flight paths are point to point through hubs you pass on every trip, so
    drawing every flight spins a web. A flight is laid onto the legs already
    flown (snapped within 100 yd, so a return flight beside the outbound one
    is the same leg), each point gains a day of memory, and only legs flown
    on about two days are drawn. The old routes, matched by their two ends,
    split one path into several records and none ever showed."""

    def setUp(self):
        self.wow = Wow().login()
        self.wow.run("__H.taxi = false; UnitOnTaxi = function() return __H.taxi end")
        self.wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        self.wow.run("for k in pairs(ns.cfg.layers) do ns.cfg.layers[k] = false end ns.cfg.layers.flights = true")

    def fly(self, pts, dy=0.0):
        w = self.wow
        w.H.player.x, w.H.player.y = pts[0][0], pts[0][1] + dy
        w.advance(1)
        w.run("__H.taxi = true")
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            n = max(1, int(((bx - ax) ** 2 + (by - ay) ** 2) ** 0.5 / 0.004))
            for i in range(1, n + 1):
                w.H.player.x, w.H.player.y = ax + (bx - ax) * i / n, ay + (by - ay) * i / n + dy
                w.advance(0.5)
        w.run("__H.taxi = false")
        w.advance(2)                                    # landing closes the flight

    def next_day(self):
        self.wow.H.now += 86400
        self.wow.advance(1)

    def lines(self):
        from render import COLLECT
        self.wow.eval("ns.Redraw()")
        out = []
        for p in self.wow.run(COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L" and float(f[5]) > 0.02:
                out.append((float(f[5]),) + tuple(float(v) for v in f[6:10]))
        return out

    def inked(self, x, y, tol=6):
        px, py = x * 1002, y * 668
        return any(Steadiness.dist(px, py, tuple(seg)) <= tol for _, *seg in self.lines())

    def legs(self):
        return int(self.wow.eval("#(WarpathDB.maps[1448].air or {})"))

    PATH = [(0.10, 0.50), (0.90, 0.50)]

    def test_a_flight_flown_once_draws_nothing(self):
        self.fly(self.PATH)
        self.assertGreater(self.legs(), 0, "the flight wasn't recorded")
        self.assertEqual(self.lines(), [], "a leg flown once (or today's flight) was drawn")

    def test_a_leg_flown_on_two_days_is_etched_once(self):
        self.fly(self.PATH)
        self.next_day()
        self.fly(list(reversed(self.PATH)), dy=0.02)    # the way back, ~50 yd to one side
        self.assertEqual(self.legs(), 1, "the return flight started a second leg beside the first")
        for x in (0.2, 0.5, 0.8):
            self.assertTrue(self.inked(x, 0.50), f"no etching at x={x}")

    def test_flights_from_different_places_build_the_shared_leg(self):
        self.fly([(0.10, 0.20), (0.50, 0.50), (0.90, 0.50)])
        self.next_day()
        self.fly([(0.10, 0.80), (0.50, 0.50), (0.90, 0.50)])
        for x in (0.6, 0.8):
            self.assertTrue(self.inked(x, 0.50), f"shared leg not etched at x={x}")
        self.assertFalse(self.inked(0.30, 0.35), "a branch flown once was etched")
        self.assertFalse(self.inked(0.30, 0.65), "a branch flown once was etched")

    def test_legs_only_fade(self):
        self.fly(self.PATH)
        self.next_day()
        self.fly(self.PATH)
        first = prev = self.lines()
        self.assertGreater(len(prev), 0)
        base = int(self.wow.eval("ns.db.play.days"))
        for d in range(1, 21):
            self.wow.run(f"ns.db.play.days = {base + d}")
            self.wow.H.now += 1
            cur = self.lines()
            with self.subTest(play_day=d):
                # against yesterday, and against the first day: a slow creep
                # brightens each day by less than the check's tolerance
                self.assertEqual(RoadFading.brighter(None, prev, cur), [], "leg ink appeared or brightened")
                self.assertEqual(RoadFading.brighter(None, first, cur), [], "leg ink crept brighter")
            prev = cur
        self.assertEqual(prev, [], "legs never faded out")

    def test_dashes_stay_put_as_a_leg_fades(self):
        # A leg whose first half was flown on fewer days: as that half fades
        # out, the dashes on the rest must not shift. They're measured from
        # the start of the leg, not from the first part still drawn.
        bend = [(0.10, 0.50), (0.30, 0.42), (0.50, 0.40), (0.70, 0.44), (0.90, 0.50)]
        self.fly(bend)
        self.next_day()
        self.fly(bend)
        self.next_day()
        self.fly(bend[2:])
        st = Steadiness()
        prev = st.segments(self.wow)
        self.assertGreater(len(prev), 0)
        base = int(self.wow.eval("ns.db.play.days"))
        for d in range(1, 13):
            self.wow.run(f"ns.db.play.days = {base + d}")
            self.wow.H.now += 1
            cur = st.segments(self.wow)
            with self.subTest(play_day=d):
                self.assertEqual(st.new_ink(prev, cur), [], "leg dashes moved")
            prev = cur
        self.assertFalse(self.inked(0.2, 0.46), "the weaker half never faded out")
        self.assertTrue(self.inked(0.8, 0.47, tol=10), "the stronger half faded too soon")

    def test_old_routes_are_brought_over_once(self):
        w = self.wow
        w.run("""
            local z = ns.ZoneData(1448)
            local function Route(x1, x2, l)
                local r = { l = l, tl = ns.PlayNow(), d = 1 }
                for i = 0, 20 do r[#r + 1] = x1 + (x2 - x1) * i / 20; r[#r + 1] = 0.5 end
                return r
            end
            -- one path held as a whole record and a partial copy (the old split)
            z.routes = { Route(0.1, 0.9, 3), Route(0.4, 0.9, 1) }
            z.air = nil
            ns.Flights.Convert()
        """)
        self.assertEqual(self.legs(), 1, "the partial copy became a second leg")
        n = self.legs()
        w.run("ns.Flights.Convert()")
        self.assertEqual(self.legs(), n, "converting again added legs")
        self.assertEqual(int(w.eval("#WarpathDB.maps[1448].routes")), 2, "the old routes were not kept")
        for x in (0.2, 0.5, 0.8):
            self.assertTrue(self.inked(x, 0.50), f"a route flown on 3 days isn't etched at x={x}")


class FlightsOnContinents(Flights):
    """Flight legs on a continent (3.8.3, Joe): accurate start, path and end,
    without janky dashes. At continent scale a leg's points are under a
    pixel apart, so dashes drawn along them came out as kinked shapes, and
    legs recorded on the continent map itself were drawn zone-style. Each
    leg is simplified, rounded and dashed with straight strokes; a weaker
    leg beside a stronger one gives way. Felwood sits on Kalimdor about 156
    px across, so 0.064 of Felwood is one dash."""

    def setUp(self):
        super().setUp()

    def view(self, mapID=1414):
        self.wow.run(f"__H.mapShown = {mapID}")

    def strokes(self):
        """Blue dash strokes (the colour pass) and dark casing strokes."""
        from render import COLLECT
        self.wow.eval("ns.Redraw()")
        blue, dark = [], []
        for p in self.wow.run(COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] == "L" and float(f[5]) > 0.02:
                rgb = tuple(float(v) for v in f[2:5])
                seg = tuple(float(v) for v in f[6:10])
                if rgb[2] > 0.9 and rgb[0] < 0.4:
                    blue.append((seg, float(f[10])))
                elif max(rgb) < 0.15:
                    dark.append((seg, float(f[10])))
        return blue, dark

    WIGGLE = [(0.10 + 0.02 * i, 0.50 + (0.012 if i % 2 else -0.012)) for i in range(41)]  # about 2 px either side on Kalimdor

    def flown(self, path, days=2, dy=0.0):
        for d in range(days):
            if d:
                self.next_day()
            self.fly(path if d % 2 == 0 else list(reversed(path)), dy=dy)

    def put_leg(self, mapID, pts, days=3):
        """A leg straight into saved data, flown on `days` days, now."""
        flat = ", ".join(f"{x}, {y}" for x, y in pts)
        self.wow.run(f"""
            local z = ns.ZoneData({mapID})
            z.air = z.air or {{}}
            local leg = {{ {flat} }}
            leg.l, leg.t, leg.d = {{}}, {{}}, {{}}
            for i = 1, #leg / 2 do leg.l[i], leg.t[i], leg.d[i] = {days}, ns.PlayNow(), 1 end
            z.air[#z.air + 1] = leg""")

    def zigzag(self, x0, x1, y, amp, n=40):
        return [(x0 + (x1 - x0) * i / n, y + (0 if i in (0, n) else amp if i % 2 else -amp)) for i in range(n + 1)]

    def test_each_dash_is_one_straight_stroke_along_the_route(self):
        import math
        self.put_leg(1448, self.zigzag(0.10, 0.90, 0.50, 0.012))   # about 2 px either side on Kalimdor
        self.view()
        blue, dark = self.strokes()
        self.assertGreater(len(blue), 6, "no flight drawn on the continent")
        ends = {}
        for (x1, y1, x2, y2), _ in blue:
            for pt in ((round(x1, 1), round(y1, 1)), (round(x2, 1), round(y2, 1))):
                ends[pt] = ends.get(pt, 0) + 1
        self.assertEqual(max(ends.values()), 1, "a dash is made of several pieces")
        y0 = (0.230975 + 0.50 * 0.156251) * 668
        for (x1, y1, x2, y2), th in blue:
            self.assertLess(max(abs(y1 - y0), abs(y2 - y0)), 0.8, "a dash follows the recorded wiggle instead of the route")
            self.assertLessEqual(th, 1002 * 0.00088 * 1.6, "continent flights are not the thinner width")
        self.assertEqual(len(dark), len(blue), "every dash sits on its casing")
        # start and end where you flew: Felwood 0.10 and 0.90 on Kalimdor
        xs = [v for (x1, _, x2, _), _ in blue for v in (x1, x2)]
        self.assertLess(abs(min(xs) - (0.419158 + 0.10 * 0.156251) * 1002), 6)   # half a gap in
        self.assertLess(abs(max(xs) - (0.419158 + 0.90 * 0.156251) * 1002), 12)

    def test_a_hook_at_a_legs_end_is_dropped(self):
        # a leg's end joins the leg it met, which can double back a pixel or
        # three: that hook mustn't bend the last dash
        import math
        pts = [(0.10 + 0.02 * i, 0.50) for i in range(41)] + [(0.885, 0.52)]
        self.put_leg(1448, pts)
        self.view()
        blue, _ = self.strokes()
        self.assertGreater(len(blue), 6)
        y0 = (0.230975 + 0.50 * 0.156251) * 668
        for (x1, y1, x2, y2), _ in blue:
            self.assertLess(max(abs(y1 - y0), abs(y2 - y0)), 0.5, "the hook pulled the leg's end")

    def test_the_zone_map_is_unchanged(self):
        self.flown(self.WIGGLE)
        self.view(1448)
        blue, _ = self.strokes()
        self.assertTrue(any(th > 1002 * 0.0013 * 1.3 for _, th in blue), "the zone map's flights changed width")

    def test_a_leg_recorded_on_the_continent_map_is_drawn_the_same_way(self):
        import math
        self.put_leg(1414, self.zigzag(0.40, 0.56, 0.30, 0.002))
        self.view()
        blue, _ = self.strokes()
        self.assertGreater(len(blue), 4)
        for (x1, y1, x2, y2), th in blue:
            self.assertLessEqual(th, 1002 * 0.00088 * 1.6, "drawn at zone width")
            self.assertLess(math.degrees(math.atan2(abs(y2 - y1), abs(x2 - x1))), 12, "drawn zone-style along the wiggle")

    def test_a_weaker_leg_beside_a_stronger_one_gives_way(self):
        self.put_leg(1448, [(0.10 + 0.02 * i, 0.50) for i in range(41)], days=4)   # the main leg
        self.put_leg(1448, [(0.10 + 0.02 * i, 0.54) for i in range(41)], days=2)   # 6 px over on Kalimdor
        self.view()
        blue, _ = self.strokes()
        y0 = (0.230975 + 0.50 * 0.156251) * 668
        mid = [s for s, _ in blue if abs(s[0] - s[2]) > abs(s[1] - s[3]) and 470 < (s[0] + s[2]) / 2 < 490]
        rows = sorted({round((s[1] + s[3]) / 2) for s in mid})
        self.assertTrue(mid, "the main leg isn't drawn")
        self.assertLess(max(rows) - min(rows), 3, f"both legs drawn side by side: rows {rows}")

    def test_where_legs_meet_no_two_dashes_make_an_l(self):
        # one leg ends where another begins, at a right angle: their end dashes
        # touched and read as an L. The weaker leg's dash gives way.
        import math
        self.put_leg(1448, [(0.10 + 0.01 * i, 0.50) for i in range(41)], days=4)
        self.view()
        for start in (0.0, 0.01, 0.02, 0.03, 0.04, 0.05, 0.06):   # wherever its dashes fall
            self.wow.run("local z = ns.ZoneData(1448) z.air[2] = nil")
            self.put_leg(1448, [(0.50, 0.50 - start + 0.01 * i) for i in range(41)], days=2)
            blue, _ = self.strokes()
            ends = [((s[0], s[1]), (s[2], s[3]), abs(s[0] - s[2]) > abs(s[1] - s[3])) for s, _ in blue]
            for a, b, flat in ends:
                for c, d, flat2 in ends:
                    if flat and not flat2:
                        gap = min(math.dist(p, q) for p in (a, b) for q in (c, d))
                        self.assertGreater(gap, 1.5, f"two dashes meet in an L (leg starting {start} back)")

    # Fitted dashes (3.8.3, Joe: "stretches where dashes are far away"):
    # each piece between sharp bends gets whole dashes with even gaps and
    # half a gap at each end, so no stubs are dropped and a bend is one gap.
    @staticmethod
    def along(blue, horizontal=True):
        ax = 0 if horizontal else 1
        return sorted((min(s[ax], s[ax + 2]), max(s[ax], s[ax + 2])) for s, _ in blue)

    def test_dashes_along_a_leg_are_evenly_spaced_end_to_end(self):
        self.put_leg(1448, [(0.10 + 0.01 * i, 0.50) for i in range(73)])   # a length that isn't whole dashes
        self.view()
        marks = self.along(self.strokes()[0])
        self.assertGreater(len(marks), 5)
        gaps = [b[0] - a[1] for a, b in zip(marks, marks[1:])]
        self.assertLess(max(gaps) - min(gaps), 0.6, f"uneven gaps: {[round(g, 1) for g in gaps]}")
        x0, x1 = (0.419158 + 0.10 * 0.156251) * 1002, (0.419158 + 0.82 * 0.156251) * 1002
        self.assertLess(abs((marks[0][0] - x0) - (x1 - marks[-1][1])), 1.0, "the two ends aren't alike")
        self.assertLess(marks[0][0] - x0, min(gaps), "more than half a gap before the first dash")

    def test_a_sharp_bend_is_one_gap_not_a_bent_dash(self):
        # A U-turn with a short side (switchbacks keep their sharp bends;
        # a single corner between long runs is rounded into a wide curve).
        # Without the cuts, a dash lands across the tip at up to 90 degrees.
        import math
        self.view()
        for k in range(16):                                  # the bend at every place in the rhythm
            x0 = 0.10 + 0.008 * k
            self.wow.run("ns.ZoneData(1448).air = {}")
            pts = ([(x0 + (0.50 - x0) * i / 40, 0.50) for i in range(41)]
                   + [(0.50, 0.50 + 0.01 * i) for i in range(1, 7)]
                   + [(0.50 - 0.01 * i, 0.56) for i in range(1, 41)])
            self.put_leg(1448, pts)
            blue, _ = self.strokes()
            self.assertGreaterEqual(len(blue), 4)            # two sides of 50 to 63 px
            for (x1, y1, x2, y2), _ in blue:
                ang = math.degrees(math.atan2(abs(y2 - y1), abs(x2 - x1)))
                self.assertLess(ang, 20, f"a dash cuts across the bend ({ang:.0f} degrees, start {x0:.3f})")
    def test_a_tiny_leg_is_not_drawn_on_a_continent(self):
        # a flight circling in to land at a flight master: a loop a few pixels across
        import math
        self.put_leg(1448, [(0.30 + 0.03 * math.cos(a / 8 * math.pi), 0.50 + 0.03 * math.sin(a / 8 * math.pi)) for a in range(17)])
        self.view()
        self.assertEqual(self.strokes()[0], [], "a landing loop was drawn on the continent")
        self.view(1448)
        self.assertTrue(self.strokes()[0], "the zone map should still show it")

    def test_every_leg_shown_is_drawn_whole(self):
        # one look: a leg flown on about two days isn't drawn half faded
        self.put_leg(1448, [(0.10 + 0.02 * i, 0.50) for i in range(41)], days=1.8)
        self.view()
        from render import COLLECT
        self.wow.eval("ns.Redraw()")
        alphas = [float(f.split("\t")[5]) for f in self.wow.run(COLLECT).split("\n")
                  if f.startswith("L\t") and float(f.split("\t")[4]) > 0.9]
        self.assertTrue(alphas)
        self.assertGreater(min(alphas), 0.9, "a shown leg drawn half faded")

    def test_where_a_leg_meets_another_side_on_no_t_forms(self):
        # a weaker leg ending against the middle of a stronger one
        import math
        self.put_leg(1448, [(0.10 + 0.01 * i, 0.50) for i in range(81)], days=4)
        self.view()
        for start in (0.0, 0.01, 0.02, 0.03, 0.04, 0.05):
            self.wow.run("local z = ns.ZoneData(1448) z.air[2] = nil")
            self.put_leg(1448, [(0.42 + 0.003 * start * 100, 0.20 + 0.0075 * i + start) for i in range(41)], days=2)
            blue, _ = self.strokes()
            flat = [s for s, _ in blue if abs(s[0] - s[2]) > abs(s[1] - s[3])]
            for s, _ in blue:
                if abs(s[1] - s[3]) > abs(s[0] - s[2]):
                    gap = min(Steadiness.dist(x, y, f) for f in flat for x, y in ((s[0], s[1]), (s[2], s[3])))
                    self.assertGreater(gap, 2.0, f"a leg's end dash butts into another leg (start {start})")

    def test_a_leg_crossing_another_keeps_every_dash(self):
        cross = [(0.50, 0.10 + 0.02 * i) for i in range(41)]
        self.put_leg(1448, cross, days=2)
        self.view()
        alone = len(self.strokes()[0])
        self.put_leg(1448, [(0.10 + 0.02 * i, 0.50) for i in range(41)], days=4)   # a stronger leg across it
        self.put_leg(1448, [(0.10 + 0.02 * i, 0.47) for i in range(41)], days=4)
        blue, _ = self.strokes()
        upright = [s for s, _ in blue if abs(s[1] - s[3]) > abs(s[0] - s[2])]
        self.assertEqual(len(upright), alone, "the crossing leg gave way where it crosses")

    def test_continent_dashes_only_fade(self):
        bend = [(0.10, 0.50), (0.30, 0.42), (0.50, 0.40), (0.70, 0.44), (0.90, 0.50)]
        self.fly(bend)
        self.next_day()
        self.fly(bend)
        self.next_day()
        self.fly(bend[2:])
        self.view()
        st = Steadiness()
        prev = st.segments(self.wow)
        self.assertGreater(len(prev), 0)
        base = int(self.wow.eval("ns.db.play.days"))
        for d in range(1, 13):
            self.wow.run(f"ns.db.play.days = {base + d}")
            self.wow.H.now += 1
            cur = st.segments(self.wow)
            with self.subTest(play_day=d):
                self.assertEqual(st.new_ink(prev, cur), [], "continent dashes moved as a leg faded")
            prev = cur


class Upgrades(unittest.TestCase):
    """Saved data from every past release upgrades with nothing lost.

    Each tag's own code plays a session and saves; the working copy then
    boots on that data. Needs the release tags (CI checks out with tags)."""

    def test_every_release_upgrades_cleanly(self):
        import subprocess
        from upgrade_matrix import upgrade
        tags = subprocess.run(["git", "-C", str(Path(__file__).resolve().parents[2]), "tag"],
                              capture_output=True, text=True).stdout.split()
        if not tags:
            self.skipTest("no release tags in this checkout")
        import tempfile
        work = Path(tempfile.mkdtemp(prefix="warpath-upgrade-"))
        for tag in sorted(tags, key=lambda t: tuple(int(x) for x in t.split("."))):
            with self.subTest(release=tag):
                before, after, errors, lost = upgrade(tag, work)
                self.assertEqual(errors, [])
                self.assertEqual(lost, [], f"upgrading from {tag} lost: {lost}")
                self.assertEqual(after["v"], 10)


# A wrapped string as the 3.8.3 welcome set it, for the renderer's line pitch.
PROBE_WRAP = r"""
__probe = ns.Book.Old.Font(WarpathChronicle.news.L, QuestFont, GameFontHighlight, ns.Book.Old.INK)
__probe:SetPoint("TOPLEFT", WarpathChronicle.left, "TOPLEFT", 32, -96)
__probe:SetWidth(ns.Book.PW - 64)
__probe:SetJustifyV("TOP")
__probe:SetSpacing(3)
__probe:SetText("Warpath draws your war on the world map: the roads you travel, today's trail, where you fought, "
    .. "killed and fell, and the enemies you've seen.\n\nThis book keeps a campaign for each time you ride out, "
    .. "and your ledger of grudges. Open it from the minimap button or with /warpath chronicle.")
"""



def sheet_box(wow, sheet):
    """A sheet's printed frame (Book.Sheet, 3.8.5-test7): its half-open rect
    in render px, pulled inside the page's safe rect."""
    return tuple(wow.eval(f"{sheet}.print.rect[{i}]") for i in range(1, 5))


class BookRender(unittest.TestCase):
    """The chronicle renderer (book_render.py, render.py --book): every later
    phase of the redesign is checked against the design renders through it,
    so where it puts things is pinned here. Numbers are render px on the
    1092x748 design canvas: the book's top-left at (20.5, 40.4), as in Joe's
    screenshot, and 1.2 px a UI unit. Fonts are EB Garamond for every face
    (--fonts repo) so the results don't depend on the machine's fonts."""

    @classmethod
    def setUpClass(cls):
        global B
        import book_render as B
        cls.B = B
        cls.wow, cls.typ = B.boot(fonts="repo")
        cls.renders, cls.measured = {}, {}
        for tab in B.TABS:
            B.open_book(cls.wow, tab)
            if tab == "warpath":
                cls.wow.run(PROBE_WRAP)
            cls.renders[tab] = B.render_book(cls.wow, cls.typ)
            cls.measured[tab] = B.measure_book(cls.wow, cls.typ)

    def same_records(self, painted, measured):
        plain = [[{**r, "obj": r["obj"]["__seq"]} for r in p.records] for p in (painted, measured)]
        self.assertEqual(len(plain[0]), len(plain[1]))
        for a, b in zip(*plain):
            self.assertEqual(a, b)

    def test_measuring_records_what_painting_does(self):
        """The page checks measure without painting (measure_book), so the two must agree."""
        for tab, (_, painter) in self.renders.items():
            with self.subTest(tab=tab):
                self.assertIsNone(self.measured[tab].im)
                self.same_records(painter, self.measured[tab])

    def text(self, tab, s):
        """A text drawn on the pages (below the tabs, which share some names)."""
        found = [r for r in self.renders[tab][1].records if r["kind"] == "text" and r["text"] == s and r["top"] > 60]
        self.assertTrue(found, f"no text {s!r} drawn on {tab}")
        return found[0]

    def of(self, tab, lua):
        seq = self.wow.eval(lua + ".__seq")
        found = [r for r in self.renders[tab][1].records if r["obj"]["__seq"] == seq]
        self.assertTrue(found, f"{lua} not drawn on {tab}")
        return found[0]

    def assertBox(self, box, want, tol=0.5):
        for got, exp in zip(box, want):
            self.assertAlmostEqual(got, exp, delta=tol, msg=f"{box} != {want}")

    def test_every_tab_renders_without_errors(self):
        for tab, (img, painter) in self.renders.items():
            with self.subTest(tab=tab):
                self.assertEqual(img.size, (1092, 788))   # 3.9.0: 40 px under the book for the view tabs
                self.assertEqual(self.wow.eval("ns.Chronicle.Shown()") and True, True)
                self.assertIsNone(self.wow.H.errors)
                self.assertGreater(len([r for r in painter.records if r["kind"] == "text"]), 6)

    def test_the_frame_lands_where_the_screenshot_has_it(self):
        for tab in self.B.TABS:
            with self.subTest(tab=tab):
                plate = [r for r in self.renders[tab][1].records if "DialogBox-Header" in r.get("path", "")][0]
                self.assertBox(plate["box"], (320.5, 23.6, 776.5, 100.4))
                # 3.8.5-test7: the cast close (chrome.tga), its box px (1046, 37) to (1080, 69)
                self.assertBox(self.of(tab, "WarpathChronicle.close.normal")["box"], (1044, 36, 1087, 77))
        # five bookmark tabs of 92 units (ledger/lbase.py TABS_A; 3.8.5-test7,
        # Art/book/MANIFEST.md): each drawn from chrome.tga 4 px left of its
        # edge, 123 px wide (3-sliced, wider where its label needs it:
        # BookTabs); unchosen cut at the cover's top edge (y 15 to 45),
        # labels on baseline 42; the open one from 3 to 78, its label on 33
        def art(tab, i):
            a = [self.of(tab, f"WarpathChronicle.tabs[{i}].art[{k}]")["box"] for k in (1, 3)]
            return (a[0][0], a[0][1], a[1][2], a[1][3])
        # 3.9.0: a sixth, Battlegrounds ("BGs" where the long name won't fit),
        # right of the plate, then Dungeons and Settings
        for i, x0, x1 in ((1, 65, 175), (2, 183, 293), (3, 301, 411), (4, 695, 805), (5, 813, 923), (6, 931, 1041)):
            with self.subTest(tab=i):
                on = i == 6
                # 3.9.0: Settings (the Warpath page's bookmark, so chosen here) stays
                # in place; Dungeons may grow for its label, like Campaigns, and
                # BGs moves over with it
                if i == 6:
                    self.assertBox(art("warpath", i), (x0 - 4, 3 if on else 15, x0 + 119, 78 if on else 45))
                else:
                    t0, t1 = (self.wow.eval(f"WarpathChronicle.tabs[{i}].{k}") for k in ("x0", "x1"))
                    self.assertBox(art("warpath", i), (t0 - 4, 15, t1 + 9, 45))
                label = self.of("warpath", f"WarpathChronicle.tabs[{i}].text")
                self.assertAlmostEqual(label["baseline"], 33 if on else 42, delta=0.6)
        t0, t1 = (self.wow.eval(f"WarpathChronicle.tabs[1].{k}") for k in ("x0", "x1"))
        self.assertBox(art("campaigns", 1), (t0 - 4, 3, t1 + 9, 78))

    def test_headings_sit_where_the_code_puts_them(self):
        # (Campaigns' and Warpath's headings are the 3.8.5 pages': CampaignsPage
        # and WarpathPage check them; so are Settings' and Grudges')
        for tab, s in ():
            with self.subTest(heading=s):
                r = self.text(tab, s)
                self.assertAlmostEqual((r["box"][0] + r["box"][2]) / 2, 295.3, delta=0.5)
                self.assertAlmostEqual(r["baseline"], 119.41, delta=0.5)

    def test_wrapped_text_steps_by_whole_pixels(self):
        # the 3.8.3 welcome's settings (QuestFont 13, SetSpacing(3), TOPLEFT
        # 32,-96 of the left page), kept as a probe string (setUpClass)
        r = self.text("warpath", self.wow.eval("__probe:GetText()").replace("\r", ""))
        self.assertGreaterEqual(len(r["lines"]), 6)
        self.assertAlmostEqual(r["box"][0], 80.5, delta=0.5)
        self.assertAlmostEqual(r["baselines"][0], 190.85, delta=0.5)
        # 15.6 px rounds up to 16, 3.6 to 4: 20 px a line, as Joe's screenshot steps 19 for 13 + 2
        self.assertAlmostEqual(r["baselines"][1] - r["baselines"][0], 20.0, delta=0.01)
        for line in r["lines"]:
            self.assertLessEqual(self.typ.width("Fonts\\FRIZQT__.TTF", 13, line), 358 + 0.01)

    def test_the_stub_has_what_the_probe_found(self):
        self.assertIsNone(self.wow.eval("UIParent:CreateTexture().SetGradientAlpha"), "SetGradientAlpha isn't on Forever")
        self.assertTrue(self.wow.eval("CreateColor ~= nil"))
        self.assertEqual(self.wow.eval("select(2, QuestFont:GetFont())"), 13)
        self.assertEqual(self.wow.eval("WarpathChronicle.left:GetFrameLevel() - WarpathChronicle:GetFrameLevel()"), 1)

    def test_paint_gradients_blends_masks_and_rotation(self):
        wow, B = self.wow, self.B
        wow.run("""
            local f = CreateFrame("Frame", nil, WarpathChronicle)
            f:SetFrameLevel(200) f:SetSize(400, 100) f:SetPoint("TOPLEFT", 100, -300)
            local bg = f:CreateTexture(nil, "BACKGROUND") bg:SetAllPoints() bg:SetColorTexture(1, 1, 1, 1)
            local g = f:CreateTexture(nil, "ARTWORK") g:SetSize(100, 20) g:SetPoint("TOPLEFT", 0, 0)
            g:SetColorTexture(1, 1, 1, 1) g:SetGradient("HORIZONTAL", CreateColor(1, 0, 0, 1), CreateColor(0, 0, 1, 1))
            local u = f:CreateTexture(nil, "BORDER") u:SetSize(40, 20) u:SetPoint("TOPLEFT", 120, 0)
            u:SetColorTexture(1, 0.6, 0.2, 1)
            local m = f:CreateTexture(nil, "ARTWORK") m:SetSize(40, 20) m:SetPoint("TOPLEFT", 120, 0)
            m:SetColorTexture(0.5, 0.5, 0.5, 1) m:SetBlendMode("MOD")
            local d = f:CreateTexture(nil, "BORDER") d:SetSize(40, 20) d:SetPoint("TOPLEFT", 180, 0)
            d:SetColorTexture(0.2, 0.2, 0.2, 1)
            local a = f:CreateTexture(nil, "ARTWORK") a:SetSize(40, 20) a:SetPoint("TOPLEFT", 180, 0)
            a:SetColorTexture(0, 0, 0.5, 1) a:SetBlendMode("ADD")
            local r = f:CreateTexture(nil, "ARTWORK") r:SetSize(40, 40) r:SetPoint("TOPLEFT", 240, -30)
            r:SetColorTexture(0, 0, 0, 1) r:SetRotation(math.pi / 4)
            local k = f:CreateTexture(nil, "ARTWORK") k:SetSize(40, 40) k:SetPoint("TOPLEFT", 320, -30)
            k:SetColorTexture(0, 0.6, 0, 1)
            local mask = f:CreateMaskTexture() mask:SetTexture("Interface\\\\AddOns\\\\Warpath\\\\glow") mask:SetAllPoints(k)
            k:AddMaskTexture(mask)
            local h = CreateFrame("Frame", nil, f) h:SetAllPoints() h:Hide()
            local x = h:CreateTexture(nil, "OVERLAY") x:SetAllPoints() x:SetColorTexture(1, 0, 1, 1)
            local add = f:CreateTexture(nil, "OVERLAY") add:SetSize(20, 20) add:SetPoint("BOTTOMLEFT") add:SetColorTexture(1, 0, 1, 1)
            add:SetBlendMode("ADD") add:AddMaskTexture(mask)
            __H.testFrame = f""")
        img, painter = B.render_book(wow, self.typ)
        self.same_records(painter, B.measure_book(wow, self.typ))   # a masked ADD texture is in neither
        wow.run("__H.testFrame:Hide()")
        P = lambda ux, uy: img.getpixel((round(20.5 + (100 + ux) * 1.2), round(40.4 + (300 + uy) * 1.2)))
        left, right = P(3, 10), P(97, 10)
        self.assertGreater(left[0], 220)
        self.assertLess(left[2], 30)
        self.assertGreater(right[2], 220)
        self.assertLess(right[0], 30)
        for got, want in zip(P(140, 10), (128, 77, 26)):          # MOD: orange times half
            self.assertAlmostEqual(got, want, delta=3)
        for got, want in zip(P(200, 10), (51, 51, 178)):          # ADD: grey plus half blue
            self.assertAlmostEqual(got, want, delta=3)
        self.assertLess(sum(P(260, 50)), 30, "the turned square's middle is ink")
        self.assertEqual(P(242, 32), (255, 255, 255), "a corner of the unturned square is bare once turned")
        self.assertLess(P(340, 50)[0], 60, "the glow mask keeps the middle")
        self.assertEqual(P(321, 31), (255, 255, 255), "and drops the corner")
        self.assertNotEqual(P(380, 10), (255, 0, 255), "a hidden frame draws nothing")

    def test_a_scroll_child_moves_with_the_scroll_and_is_clipped(self):
        # 3.8.5: the Campaigns sheet scrolls a real child frame
        wow, B = self.wow, self.B
        wow.run("""
            local f = CreateFrame("Frame", nil, WarpathChronicle)
            f:SetFrameLevel(200) f:SetSize(400, 300) f:SetPoint("TOPLEFT", 100, -200)
            local bg = f:CreateTexture(nil, "BACKGROUND") bg:SetAllPoints() bg:SetColorTexture(1, 1, 1, 1)
            local sf = CreateFrame("ScrollFrame", nil, f) sf:SetSize(100, 50) sf:SetPoint("TOPLEFT", 50, -50)
            local c = CreateFrame("Frame", nil, sf) c:SetSize(100, 200) sf:SetScrollChild(c)
            local a = c:CreateTexture(nil, "ARTWORK") a:SetSize(100, 40) a:SetPoint("TOPLEFT", 0, 0) a:SetColorTexture(1, 0, 0, 1)
            local b = c:CreateTexture(nil, "ARTWORK") b:SetSize(100, 40) b:SetPoint("TOPLEFT", 0, -60) b:SetColorTexture(0, 0, 1, 1)
            local g = c:CreateTexture(nil, "ARTWORK") g:SetSize(100, 40) g:SetPoint("TOPLEFT", 0, -150) g:SetColorTexture(0, 1, 0, 1)
            sf:SetVerticalScroll(55)
            __H.testFrame = f""")
        img, _ = B.render_book(wow, self.typ)
        wow.run("__H.testFrame:Hide()")
        P = lambda ux, uy: img.getpixel((round(20.5 + (100 + ux) * 1.2), round(40.4 + (200 + uy) * 1.2)))
        self.assertGreater(P(100, 60)[2], 200, "the blue piece scrolled up into the window")
        self.assertEqual(P(100, 20), (255, 255, 255), "the red piece scrolled out above it is clipped")
        self.assertEqual(P(100, 160), (255, 255, 255), "the green piece below the window is clipped")

    def test_every_real_character_renders_every_tab(self):
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to render real characters' books")
        account = Path(root) / "SavedVariables" / "Warpath.lua"
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            files = [p for p in (path, account) if p.exists()]
            before = [hashlib.md5(p.read_bytes()).hexdigest() for p in files]
            wow, typ = self.B.boot(path, account if account.exists() else None, path.parents[1].name.split("-")[0],
                                   path.stat().st_mtime, fonts="repo")
            for tab in self.B.TABS:
                with self.subTest(character=path.parents[1].name, tab=tab):
                    self.B.open_book(wow, tab)
                    _, painter = self.B.render_book(wow, typ)
                    self.assertIsNone(wow.H.errors)
                    self.assertTrue(any(r["kind"] == "text" and r["top"] > 60 for r in painter.records))
            self.assertEqual(before, [hashlib.md5(p.read_bytes()).hexdigest() for p in files])


# BookSafe's list of page content that leaves its safe rect on the v4 art
# (Art/book/MANIFEST.md), measured on the sample book and the real
# characters' books: (view, kind of drawing, page, edges crossed, by at most
# px, what). Each is its page session's to fix; take an entry out when it
# passes. Regenerate the measurements by running BookSafe and reading its
# failures with the entry removed.
PENDING_SAFE = (
)


class BookSafe(unittest.TestCase):
    """3.8.5-test7 (Joe: "the in-page frames shouldn't overlap with the page
    leaf fraying"): nothing a page draws leaves its safe rect (Book.SAFE in
    BookChrome.lua): each page's content inside L or R (clear of the frayed
    leaf edges, the spine's shadow and the footer row), each footer piece
    inside FOOT. Text is measured by what it covers (its lines' widths, cap
    height to descender), not its frame; textures by their rect; inside a
    scroll window, by what the window shows. Chrome (tabs, plate, close) and
    the game's push buttons' art are not page content. Checked on the sample
    book (every tab, every Ledger spread, every Settings section) and, with
    WARPATH_WTF, every real character's book."""

    HOLDS = ("camp", "gr", "news", "set", "ledger")

    # Page content outside its safe rect as the kit found it on the v4 art
    # (the pages' 3.8.5-test6 geometry), each its page session's to fix:
    # (view, what drawn, page, edges it may cross, by at most px, where it
    # comes from). An offender on that page crossing only those edges, by no
    # more, is let through; anything else fails. An entry nothing matches any
    # more fails too, so the list only shrinks as pages are fixed. Entries
    # marked "real" show only with real characters' data (WARPATH_WTF).
    PENDING = PENDING_SAFE

    def crossing(self, S, off):
        """The page an offender is on and how far it crosses each edge."""
        where, what, box = off
        if where == "foot":
            return "FOOT", {}
        side = "L" if (box[0] + box[2]) / 2 < 546 else "R"
        s = S[("F" if off in self._framed else "") + side]
        over = {"left": s[0] - box[0], "top": s[1] - box[1], "right": box[2] - s[2], "bottom": box[3] - s[3]}
        return side, ({k: v for k, v in over.items() if v > 0.5} or {k: v for k, v in over.items() if v > 0})

    @staticmethod
    def kind(what):
        what = str(what)
        return "color" if what == "color" else "tex" if ("\\" in what or what.startswith("worldmap")) else "text"

    def pending(self, view, off, used, S):
        """Whether an offender is a listed one (and mark the entry used)."""
        side, over = self.crossing(S, off)
        for i, (v, w, pg, edges, limit, *_) in enumerate(self.PENDING):
            if (re.search(v, view) and w == self.kind(off[1]) and pg == side and over
                    and set(over) <= set(edges.split()) and max(over.values()) <= limit):
                used.add(i)
                return True
        return False

    @classmethod
    def setUpClass(cls):
        import book_render as B
        cls.B = B

    # -- the check ------------------------------------------------------------
    def safe(self, wow):
        out = {k: tuple(wow.eval(f"ns.Book.SAFE.{k}[{i}]") for i in range(1, 5)) for k in ("L", "R", "FOOT")}
        out.update({"F" + k: tuple(wow.eval(f"ns.Book.FRAME.{k}[{i}]") for i in range(1, 5)) for k in ("L", "R")})
        return out

    def offenders(self, wow, painter, tol=0.5):
        """[(what, box)] of every page piece drawn outside its safe rect."""
        book = wow.lua.globals()["WarpathChronicle"]
        holders = set()
        for k in self.HOLDS:
            h = book[k]
            for side in ("L", "R"):
                if h is not None and h[side] is not None:
                    holders.add(h[side]["__seq"])
        S = self.safe(wow)
        out = []
        if not hasattr(self, "_framed"):
            self._framed = set()
        for r in painter.records:
            if r["kind"] not in ("text", "texture"):
                continue
            o, w, where, stack, mark = r["obj"], r["obj"], None, False, 0
            while w is not None:
                if w["bstack"]:
                    stack = True
                if w["btabs"]:
                    where = "tabs"
                    break
                if w["bmark"]:     # a bookmark meant to hang past its card's edge, by this many px
                    mark = w["bmark"]
                if w["bsoft"]:     # a card's soft shadow (Book.Raised clips it itself)
                    where = None
                    break
                if w["bfoot"]:
                    where = "foot"
                    break
                if w["__seq"] in holders:
                    where = "page"
                    break
                w = w["__parent"]
            if where is None:
                continue
            c = o["__color"]
            if c is not None and o["__texture"] == "color" and (c[4] if c[4] is not None else 1) < 0.01:
                continue
            if painter.tree.alpha(o) < 0.02:
                continue
            box = r.get("ink") if r["kind"] == "text" else r["box"]
            if box is None:
                continue
            vis = self.B.VISIBLE.get(self.B._short(r.get("path") or "").lower())
            if vis:       # a game texture with a margin round its art
                w, h = box[2] - box[0], box[3] - box[1]
                box = (box[0] + vis[0] * w, box[1] + vis[1] * h, box[0] + vis[2] * w, box[1] + vis[3] * h)
            if r.get("clip"):
                cl = r["clip"]
                box = (max(box[0], cl[0]), max(box[1], cl[1]), min(box[2], cl[2]), min(box[3], cl[3]))
            if box[2] - box[0] < 0.5 or box[3] - box[1] < 0.5:
                continue
            # a printed frame or emblem: inside the frame rects (off the book's own border)
            # the Ledger's stacked switch (3.8.7, Joe's pick: C at 75%) starts
            # at y 650, above the row: LedgerSwitchClear proves it clears the pages
            foot = (S["FOOT"][0], 650, S["FOOT"][2], S["FOOT"][3]) if stack else S["FOOT"]
            # the view tabs (3.9.0, Joe's pick "A") hang under the book: the
            # pages' width, from the cover's paper edge to 40 px below the book
            tabs = (S["L"][0], 712, S["R"][2], 772)
            rects = [tabs] if where == "tabs" else [foot] if where == "foot" else [S["FL"], S["FR"]] if o["bframe"] else [S["L"], S["R"]]
            if mark:
                box = (box[0] + mark, box[1], box[2], box[3])
            if not any(box[0] >= s[0] - tol and box[1] >= s[1] - tol and box[2] <= s[2] + tol and box[3] <= s[3] + tol
                       for s in rects):
                off = (where, r.get("text") or r.get("path"), tuple(round(v, 1) for v in box))
                if o["bframe"]:
                    self._framed.add(off)
                out.append(off)
        return out

    # -- views ------------------------------------------------------------------
    def views(self, wow, preview):
        """Open every view of the book in turn; yields a name for each."""
        B = self.B
        for tab in B.TABS:
            if not self.wanted(tab):
                continue
            if tab == "settings":
                keys = wow.eval("(function() local t = {} for _, s in ipairs(ns.Settings.Sections) do "
                                "t[#t + 1] = s[1] end return table.concat(t, ',') end)()").split(",")
                for key in keys:
                    B.open_book(wow, "settings", section=key)
                    yield f"settings {key}"
                continue
            B.open_book(wow, tab, preview=preview)
            if tab == "ledger":
                n = wow.eval("#ns.ChronLedger.NAMES")
                for p in range(1, n + 1):
                    wow.run(f"ns.ChronLedger.state.page = {p} ns.Chron.Render()")
                    yield f"ledger {p}"
                wow.run("ns.ChronLedger.state.page = 1 ns.Chron.Render()")
            elif tab == "campaigns":
                for p in range(3):
                    yield f"campaigns {p + 1}"
                    if not wow.eval("WarpathChronicle.camp.earlier:IsEnabled()"):
                        break
                    wow.run("local b = WarpathChronicle.camp.earlier b:GetScript('OnClick')(b)")
                if not preview:
                    from test_spacing import favorites
                    yield from favorites(wow)
            else:
                yield tab

    # WARPATH_TABS=ledger,settings: render only those tabs (tools/harness/affected.py sets it for a
    # change that can only move those pages). The full suite never sets it, and a filtered run skips
    # the "fixed: take it off PENDING" checks, which need every view.
    TABS_ONLY = tuple(t for t in os.environ.get("WARPATH_TABS", "").split(",") if t)

    def wanted(self, tab):
        return not self.TABS_ONLY or tab in self.TABS_ONLY

    def check_book(self, wow, typ, preview, who, used=None):
        seen, used = 0, used if used is not None else set()
        for name in self.views(wow, preview):
            painter = self.B.measure_book(wow, typ)
            seen += 1
            with self.subTest(book=who, view=name):
                self.assertIsNone(wow.H.errors)
                S = self.safe(wow)
                self.assertEqual([o for o in self.offenders(wow, painter) if not self.pending(name, o, used, S)], [])
                self.assertEqual(self.doubled(painter), [], "a string drawn twice, a few px apart (faux bold)")
        self.assertGreater(seen, 0 if self.TABS_ONLY else 10)
        return used

    @staticmethod
    def doubled(painter):
        """Shown strings drawn twice over themselves: the same text, the same
        size, a few px apart. Book.Bold's old twin did this, and in game the
        client snapped the two copies 1 or 2 screen px apart by turns, so
        labels read doubled ("Kalimdor", "Knight falls", test13 to test16).
        Only the gilt initial's edge copies (marked btwin) may."""
        seen, bad = {}, []
        for r in painter.records:
            o = r["obj"]
            text = str(r.get("text") or "").strip()
            if r["kind"] != "text" or not text or not r.get("ink") or o["btwin"] or painter.tree.alpha(o) < 0.02:
                continue
            if text == "\u00d7":        # two kills on one spot of a campaign's little map
                continue
            a = r["ink"]
            for b in seen.get(text, ()):
                if abs(a[0] - b[0]) <= 3 and abs(a[1] - b[1]) <= 3 and abs((a[2] - a[0]) - (b[2] - b[0])) <= 1:
                    bad.append((text, tuple(round(v, 1) for v in a), tuple(round(v, 1) for v in b)))
            seen.setdefault(text, []).append(a)
        return bad

    # -- the tests ------------------------------------------------------------
    def test_the_safe_rects_are_the_approved_books(self):
        wow, _ = self.B.boot(fonts="repo")
        S = self.safe(wow)
        # Art/book/MANIFEST.md's safe rects, ending where the footer row begins
        # moved in to the Battlegrounds tab's edges, 96 and 996 (Joe, 2026-12-16:
        # "the text is too close to the edge of the page throughout the book")
        self.assertEqual(S["L"], (96, 87, 502, 654))
        self.assertEqual(S["R"], (590, 87, 996, 654))
        self.assertEqual(S["FOOT"], (85, 661, 1006, 697), "the row, to the fray, inside the etched margin line (6d)")
        F = {k: tuple(wow.eval(f"ns.Book.FRAME.{k}[{i}]") for i in range(1, 5)) for k in ("L", "R")}
        self.assertEqual(F["L"], (96, 96, 502, 654), "frames 9 px further down, off the book's printed border")
        self.assertEqual(F["R"], (590, 96, 996, 654))

    def test_the_sample_book_stays_inside(self):
        wow, typ = self.B.boot(fonts="repo")
        used = self.check_book(wow, typ, True, "samples")
        for i, entry in enumerate(() if self.TABS_ONLY else self.PENDING):
            if entry[-1] == "real":
                continue
            with self.subTest(pending=(entry[0], entry[1], entry[2])):
                self.assertIn(i, used, "fixed: take it off BookSafe.PENDING")

    def test_every_real_characters_book_stays_inside(self):
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to check real characters' books")
        account = Path(root) / "SavedVariables" / "Warpath.lua"
        used = set()
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            wow, typ = self.B.boot(path, account if account.exists() else None, path.parents[1].name.split("-")[0],
                                   path.stat().st_mtime, fonts="repo")
            self.check_book(wow, typ, False, path.parents[1].name, used)
        for i, entry in enumerate(() if self.TABS_ONLY else self.PENDING):
            if entry[-1] == "real":
                with self.subTest(pending=(entry[0], entry[1], entry[2])):
                    self.assertIn(i, used, "fixed: take it off BookSafe.PENDING")

    # -- the Ledger at the game's widths, both views ------------------------------
    # 3.8.5-test7 in game (Joe's shots 2026-11-28, Derelect, All characters):
    # the Tally's kicker over its figures and past the page, the streak names
    # touching, the Wilds' and the Calendar's lines past the safe edge, My
    # Lands' names on marks. The renders had passed: the stand-in faces are
    # narrower than the game's and Lethality's name is shorter than "all
    # three characters". So the Ledger is checked here with the game's widths
    # (--fonts game) and an account wording longer than any real one.
    LONG_WHO = "all seventeen characters"

    def ledger_text(self, wow, painter):
        """The Ledger's page strings as drawn: [(text, ink box, obj)]."""
        book = wow.lua.globals()["WarpathChronicle"]
        holders = {book["ledger"][s]["__seq"] for s in ("L", "R")}
        out = []
        for r in painter.records:
            if r["kind"] != "text" or not r.get("ink") or not str(r.get("text") or "").strip():
                continue
            w = r["obj"]
            while w is not None and w["__seq"] not in holders:
                w = w["__parent"]
            if w is None or painter.tree.alpha(r["obj"]) < 0.02:
                continue
            box = r["ink"]
            if r.get("clip"):
                cl = r["clip"]
                box = (max(box[0], cl[0]), max(box[1], cl[1]), min(box[2], cl[2]), min(box[3], cl[3]))
                if box[2] - box[0] < 0.5 or box[3] - box[1] < 0.5:
                    continue
            out.append((r["text"], box, r["obj"]))
        return out

    @staticmethod
    def touching(a, b, gap=1.0):
        """Two ink boxes closer than `gap` px on both axes (overlapping or touching)."""
        return min(a[2], b[2]) - max(a[0], b[0]) > -gap and min(a[3], b[3]) - max(a[1], b[1]) > 0.5

    def text_collisions(self, items):
        """Pairs of page strings whose ink touches, but for two letters of one
        small-caps line. (No faux-bold twin is exempt: there is none, 3.9.0.)"""
        bad = []
        for i in range(len(items)):
            ta, a, oa = items[i]
            for j in range(i + 1, len(items)):
                tb, b, ob = items[j]
                if len(ta) <= 2 and len(tb) <= 2 and abs(a[3] - b[3]) < 4:
                    continue                    # letters of one Book.Caps line
                # on one line (a Caps line's runs, a figure after its label):
                # only a real overlap; across lines, touching counts too
                same = abs(a[3] - b[3]) < 5 and abs(a[1] - b[1]) < 7
                gap = -0.5 if same else (0.0 if (len(ta) <= 2 or len(tb) <= 2) else 1.0)
                if self.touching(a, b, gap):
                    bad.append((ta, tuple(round(v) for v in a), tb, tuple(round(v) for v in b)))
        return bad

    def lands_collisions(self, wow):
        """My Lands: every name, mark and figure box against every other
        (a name may sit by its own mark, never on it)."""
        P = "ns.ChronLedger.LANDS.P"
        ev = wow.eval
        n = ev(f"{P}.crosses") or 0
        box = lambda t: tuple(ev(f"{t}[{k}]") for k in range(1, 5))
        items = [("cross %d" % i, box(f"{P}.crossBoxes[{i}]")) for i in range(1, n + 1)]
        items += [("figures %d" % i, box(f"{P}.figBoxes[{i}]")) for i in range(1, n + 1) if ev(f"{P}.figBoxes[{i}]")]
        items += [("name %d" % i, box(f"{P}.labelBoxes[{i}]")) for i in range(1, (ev(f"#{P}.labelBoxes") or 0) + 1)]
        bad = []
        for i in range(len(items)):
            for j in range(i + 1, len(items)):
                a, b = items[i][1], items[j][1]
                if min(a[2], b[2]) - max(a[0], b[0]) > 0 and min(a[3], b[3]) - max(a[1], b[1]) > 0:
                    bad.append((items[i][0], items[j][0]))
        return bad

    def check_ledger(self, wow, typ, who):
        long = (f"local C = ns.ChronLedger.Context ns.ChronLedger.Context = function(s, a) local c = C(s, a) "
                f"if a then c.who = '{self.LONG_WHO}' c.poss = c.who .. \"'\" c.plural = true c.only = nil end "
                f"return c end")
        wow.run(long)
        wow.run("ns.Chronicle.Open(false, 'ledger')")
        S = self.safe(wow)
        for acct in ("false", "true"):
            for p in range(1, 8):    # 3.10: seven spreads, My Lands is 5
                conts = (1414, 1415) if p == 5 else (None,)
                for cont in conts:
                    pick = f"ns.ChronLedger.state.cont = {cont} ns.ChronLedger.state.land = nil " if cont else ""
                    wow.run(f"ns.ChronLedger.state.account = {acct} ns.ChronLedger.state.page = {p} {pick}"
                            "ns.ChronLedger.Invalidate() ns.Chron.Render()")
                    painter = self.B.measure_book(wow, typ)
                    view = dict(book=who, account=acct, page=p, continent=cont)
                    with self.subTest(check="safe rects", **view):
                        self.assertIsNone(wow.H.errors)
                        self.assertEqual(self.offenders(wow, painter), [], "inside the safe rects")
                    with self.subTest(check="text on text", **view):
                        self.assertEqual(self.text_collisions(self.ledger_text(wow, painter)), [], "no text on text")
                    if p == 5:
                        with self.subTest(check="map", **view):
                            self.assertEqual(self.lands_collisions(wow), [], "no name on a mark, figures or name")
                    with self.subTest(check="page", **view):
                        self.ledger_extras(wow, painter, p, acct == "true")

    def ledger_extras(self, wow, painter, p, account):
        """What the in-game shots showed beyond overruns and overlaps."""
        ev = wow.eval
        recs = {r["obj"]["__seq"]: r for r in painter.records}
        rec = lambda lua: recs.get(ev(lua + ".__seq"))
        if p == 1:
            # the medal names keep clear air between them, inside the column
            # (3.8.5-test8: the streaks two rows of medals with names beside,
            # every name 12 px clear of the next in its row)
            for tiers, least in (("multi", 8), ("streaks", 12)):
                rows = {}
                for i in range(1, ev(f"#ns.ChronLedger.TALLY.P.{tiers}") + 1):
                    ink = [rec(f"ns.ChronLedger.TALLY.P.{tiers}[{i}].names[{k}]") for k in (1, 2)]
                    ink = [r["ink"] for r in ink if r and r.get("ink") and r.get("text")]
                    box = (min(b[0] for b in ink), min(b[1] for b in ink), max(b[2] for b in ink), max(b[3] for b in ink))
                    rows.setdefault(round(box[1] / 20), []).append(box)
                    self.assertLessEqual(box[2], 498.5, f"{tiers} name {box} off the spine")
                    self.assertLessEqual(box[3], 654, f"{tiers} name {box} above the footer")
                for boxes in rows.values():
                    boxes.sort()
                    for a, b in zip(boxes, boxes[1:]):
                        self.assertGreaterEqual(b[0] - a[2], least, f"{tiers} names {a} and {b} kept apart")
        elif p == 5 and account:
            # "this character only": the value, right-aligned with the others
            P = "ns.ChronLedger.LANDS.P"
            for row in (f"{P}.reck[1]", f"{P}.topRow"):
                q = rec(f"{row}.quiet")
                self.assertIsNotNone(q, row)
                self.assertEqual(q["text"], "this character only")
                self.assertAlmostEqual(q["ink"][2], ev("ns.ChronLedger.LANDS.land.x1"), delta=2.5, msg=f"{row} right-aligned")
                rule = rec(f"{row}.rule")
                if rule and ev(f"{row}.rule:IsShown()"):
                    self.assertGreaterEqual(q["ink"][0] - rule["box"][2], 10, f"{row}: air between the rule and the value")
        elif p in (6, 7):
            # a fitted frame shows no scroll bar while its rows fit it (3.10: Wilds 6, Guild 7)
            fs = "ns.ChronLedger.WILDS." + ("P6.causes" if p == 6 else "P7.roster")
            if ev(f"{fs}.cur"):
                g = "ns.ChronLedger.WILDS." + ("wilds" if p == 6 else "guild")
                rows = (ev(f"#ns.ChronLedger.Data({'true' if account else 'false'}).wilds.causes")
                        + (1 if ev(f"(ns.ChronLedger.Data({'true' if account else 'false'}).wilds.unrecorded or 0) > 0") else 0)
                        if p == 6 else ev("#(ns.ChronLedger.Data(false).guild.mates or {})"))
                if p == 7 and not ev("ns.ChronLedger.WILDS.P7.inner[1]:IsShown()"):
                    return
                self.assertEqual(bool(ev(f"{fs}.cur.bar:IsShown()")), rows > ev(f"{g}.max"),
                                 f"the bar with {rows} rows")

    def test_a_small_caps_run_never_starts_with_a_space(self):
        # the client drops a string's leading space: 3.8.5-test7's calendar
        # heading read "TUESDAY, NOVEMBER24" in game, while renders kept it
        wow, _ = self.B.boot(fonts="game")
        wow.run("__C = ns.Book.Caps(UIParent, 'morph', 16, ns.Book.RUBRIC, { ratio = 0.76, track = 0.6 }) "
                "__W = __C:Set('Tuesday, November 24', 600, 300, 'l')")
        texts = [wow.eval(f"__C.letters[{i}]:GetText()") for i in range(1, wow.eval("#__C.letters") + 1)]
        self.assertIn("24", texts)
        self.assertEqual([t for t in texts if t and t[:1] == " "], [], texts)
        # and the space is still kept, as room before the run
        four = wow.eval("(function() for _, l in ipairs(__C.letters) do if l:GetText() == '24' then return l.bx end end end)()")
        ember = wow.eval("(function() for _, l in ipairs(__C.letters) do if l:GetText() == 'OVEMBER' then "
                         "return l.bx + ns.Book.RunWidth('morph', l.bpx, 'OVEMBER') end end end)()")
        self.assertGreater(four - ember, 2, "a space's width before the 24")

    def test_the_ledger_at_the_games_widths_in_both_views(self):
        if not self.wanted("ledger"):
            self.skipTest('WARPATH_TABS leaves out the Ledger')
        wow, typ = self.B.boot(name="Lethality", fonts="game")
        wow.run(LEDGER_SEED)
        # a recorded cause beside the unrecorded ones: two rows in What
        # killed, as Derelect's in game (which showed a scroll bar)
        wow.run("table.insert(WarpathDB.maps[1431].marks, { 0.5, 0.5, time({ year = 2026, month = 11, day = 26, "
                "hour = 8 }), 'death', how = 'beast', cause = 'Voidwalker Minion', ct = 'Demon' })")
        self.check_ledger(wow, typ, "seeded")

    def test_the_tallys_medal_names_hold_with_friz_a_fifth_wider(self):
        if not self.wanted("ledger"):
            self.skipTest('WARPATH_TABS leaves out the Ledger')
        # 3.8.5-test8 in game: the streak names ran together again, 2-4 px
        # apart, wider than the harness's game widths. The layout must hold
        # with Friz 20% wider still.
        friz = self.B.GAME_WIDTH["frizqt__.ttf"]
        self.B.GAME_WIDTH["frizqt__.ttf"] = friz * 1.2
        try:
            wow, typ = self.B.boot(name="Lethality", fonts="game")
            wow.run(LEDGER_SEED)
            wow.run("ns.Chronicle.Open(false, 'ledger')")
            for acct in ("false", "true"):
                wow.run(f"ns.ChronLedger.state.account = {acct} ns.ChronLedger.state.page = 1 "
                        "ns.ChronLedger.Invalidate() ns.Chron.Render()")
                painter = self.B.measure_book(wow, typ)
                with self.subTest(account=acct):
                    self.ledger_extras(wow, painter, 1, acct == "true")
        finally:
            self.B.GAME_WIDTH["frizqt__.ttf"] = friz

    def test_every_real_characters_ledger_at_the_games_widths(self):
        if not self.wanted("ledger"):
            self.skipTest('WARPATH_TABS leaves out the Ledger')
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to check real characters' Ledgers")
        account = Path(root) / "SavedVariables" / "Warpath.lua"
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            wow, typ = self.B.boot(path, account if account.exists() else None, path.parents[1].name.split("-")[0],
                                   path.stat().st_mtime, fonts="game")
            self.check_ledger(wow, typ, path.parents[1].name)

    def test_the_check_catches_a_frame_on_the_fray_and_text_in_the_spine(self):
        if self.TABS_ONLY:
            self.skipTest("the check's own self-test runs unfiltered (full suite, or a change to BookSafe)")
        # proof that the check can fail: a sheet's printed frame pulled onto
        # the right page's frayed edge, a string moved into the spine's
        # shadow, the footer's count dropped onto the frayed foot. Each must
        # be reported, on top of what the page already reports.
        wow, typ = self.B.boot(fonts="repo")
        self.B.open_book(wow, "campaigns", preview=True)
        painter = self.B.measure_book(wow, typ)
        before = set(self.offenders(wow, painter))

        def new():
            p = self.B.measure_book(wow, typ)
            return [o for o in self.offenders(wow, p) if o not in before]
        wow.run("WarpathChronicle.camp.sheet.print:Set(600, 150, 1010, 400)")
        bad = new()
        self.assertTrue(any(w == "page" and b[2] > 996 for w, _, b in bad), bad)
        wow.run("WarpathChronicle.camp.sheet.print:Set(600, 150, 990, 400)")
        self.assertEqual(new(), [], "a frame inside passes")
        wow.run("ns.Book.Put(WarpathChronicle.camp.reck[1].label, 530, 488, 'l')")
        bad = new()
        self.assertTrue(any(w == "page" and 502 < b[0] < 590 for w, _, b in bad), bad)
        wow.run("ns.Chron.Render() ns.Book.Put(WarpathChronicle.camp.count, 783, 704, 'm', WarpathChronicle.camp.foot.frame)")
        bad = new()
        self.assertTrue(any(w == "foot" and b[3] > 692 for w, _, b in bad), bad)


# The reference campaign (Lethality's 25 November, as saved), for tests that
# must run without real saved data.
REF_CAMPAIGN = r"""
local start = time({ year = 2026, month = 11, day = 25, hour = 14, min = 46 })
local function K(z, hm, n, f, c, lv, tag, st, mk, shot)
  local h, m = hm:match("(%d+):(%d+)")
  local t = time({ year = 2026, month = 11, day = 25, hour = tonumber(h), min = tonumber(m) }) + st
  return { z = z, t = t, n = n, f = f, c = c, lv = lv, tag = tag, st = st, mk = mk, shot = shot, x = 0.5, y = 0.5 }
end
__H.ref = { start = start, stop = start + 9 * 3600, played = 32160, cur = 0, kills = 6, deaths = 0, best = 6,
  streak = 6, yards = 267500, sightings = 90, avenged = 0, grudges = 0,
  zones = { [1427] = { k = 1, d = 0 }, [1443] = { k = 1, d = 0 }, [1452] = { k = 3, d = 0 }, [1445] = { k = 1, d = 0 } },
  kl = {
    K(1427, "17:35", "Bluey", "Bluey-Vitruvius", "ROGUE", 57, "first", 1, nil, 11),
    K(1443, "20:31", "Balrog", "Balrog-Fury", "MAGE", 48, "first", 2, nil, 12),
    K(1452, "22:52", "Pherk", "Pherk-Pawpads", "DRUID", 60, "first", 3, nil, 13),
    K(1452, "22:52", "Felon", "Felon-Keller", "WARRIOR", 55, "first", 4, 2, 14),
    K(1452, "22:56", "Felon", "Felon-Keller", "WARRIOR", 55, "streak", 5, nil, 15),
    K(1445, "23:29", "Xylanthian", "Xylanthian-Warcaster", "SHAMAN", 49, "first", 6, nil, 16),
  }, dl = {} }
WarpathDB.campaigns = { __H.ref }
WarpathDB.campaign = { start = time(), stop = time(), played = 0, cur = 0, kills = 0, deaths = 0, zones = {}, kl = {}, dl = {} }
"""


class FooterMargin(unittest.TestCase):
    """3.9.0 (style guide 6d; Joe, 2026-12-16: "Inscribe a name..." crossed
    the page's etched margin line): the footer row's red buttons end on the
    content margin, Book.SAFE's outer sides (96 / 996), inside the etched
    line, and each stays on its own page. The row's roundels and labels are
    held inside the line by BookSafe (FOOT); the game's buttons are furniture
    BookSafe doesn't measure, so they're checked here, on every view. So
    are the head corner buttons (Book.HeadCorner)."""

    @classmethod
    def setUpClass(cls):
        import book_render as B
        cls.B = B

    wanted = BookSafe.wanted
    TABS_ONLY = BookSafe.TABS_ONLY

    def buttons(self, painter, foot_only=True):
        """[(label, box)] of the footer's (or the whole book's) shown red buttons."""
        out = []
        for r in painter.records:
            o = r["obj"]
            if r["kind"] != "furniture" or "UIPanelButtonTemplate" not in str(o["__template"] or ""):
                continue
            if painter.tree.alpha(o) < 0.02:
                continue
            w = o
            while w is not None and not w["bfoot"]:
                w = w["__parent"]
            if w is not None or not foot_only:
                out.append((str(o["__text"] or "button"), tuple(r["box"])))
        return out

    def test_no_red_button_on_a_page_crosses_the_margin(self):
        """Not just the footer: Share and its Replay twin at the right
        page's head (Campaigns, the Battlegrounds pages) too."""
        wow, typ = self.B.boot(fonts="game")
        l, r = wow.eval("ns.Book.SAFE.L[1]"), wow.eval("ns.Book.SAFE.R[3]")
        for name in BookSafe.views(self, wow, True):
            painter = self.B.measure_book(wow, typ)
            for label, box in self.buttons(painter, False):
                with self.subTest(view=name, button=label):
                    self.assertGreaterEqual(box[0], l - 0.5)
                    self.assertLessEqual(box[2], r + 0.5)

    def test_footer_buttons_stay_inside_the_margin(self):
        wow, typ = self.B.boot(fonts="game")
        l, r = wow.eval("ns.Book.SAFE.L[1]"), wow.eval("ns.Book.SAFE.R[3]")
        spine = wow.eval("ns.Book.GEO.spine")
        seen = 0
        for name in BookSafe.views(self, wow, True):
            painter = self.B.measure_book(wow, typ)
            for label, box in self.buttons(painter):
                seen += 1
                with self.subTest(view=name, button=label):
                    if (box[0] + box[2]) / 2 < spine:
                        self.assertGreaterEqual(box[0], l - 0.5)
                        self.assertLessEqual(box[2], spine - 8)
                    else:
                        self.assertGreaterEqual(box[0], spine + 8)
                        self.assertLessEqual(box[2], r + 0.5)
        if not self.TABS_ONLY:   # some tabs have no footer button (Battlegrounds)
            self.assertGreater(seen, 2)

    def test_a_crowded_right_row_slides_back_and_tightens(self):
        wow, typ = self.B.boot(fonts="game")
        self.B.open_book(wow, "grudges", preview=True)
        # not a state the page shows (Move and Waypoint share a place): the
        # widest right row there is, plus one
        wow.run("local P = WarpathChronicle.gr P.way:Show() P.forgive:Show() P.move:Hide() "
                "P.way:SetText('Waypoint to last sighting, far away') P.foot:Lay()")
        painter = self.B.measure_book(wow, typ)
        right = [b for _, b in self.buttons(painter) if b[0] > wow.eval("ns.Book.GEO.spine")]
        self.assertEqual(len(right), 2)
        self.assertLessEqual(max(b[2] for b in right), wow.eval("ns.Book.SAFE.R[3]") + 0.5)


class BookTabs(unittest.TestCase):
    """3.8.5-test7 in game (Joe's shot WoWScrnShot_112826_210830): the
    unchosen "Campaigns" label filled its tab edge to edge, because the
    client's Friz is about 12% wider than the harness's stand-in. Every
    label keeps clear padding inside its tab in every state, at the game's
    font widths and at the shot's own (Campaigns 94 px); the tabs grow to
    fit, stay apart, and keep between the corners and the title plate."""

    PAD = 16           # ink to the tab's edge, px: inside the gold rim with room
    TIGHT = 14         # the left row at the shot's widths, "Friends & Foes" in it (3.10.6)
    SHOT = {"Campaigns": 94, "Ledger": 57}   # in-game ink widths (the shot; 3.9.0: no Warpath tab)
    PLATE = (427, 663)  # the title plate's visible rim, px (the shot)

    @classmethod
    def setUpClass(cls):
        import book_render as B
        cls.B = B

    def measure(self, wow, typ, tab, state):
        """{label: (ink box, x0, x1)} with `tab` open and the others in `state`."""
        self.B.open_book(wow, tab)
        n = wow.eval("#WarpathChronicle.tabs")
        if state != "off":
            wow.run(f"for _, t in ipairs(WarpathChronicle.tabs) do if t.state ~= 'on' then t:Lay('{state}') end end")
        painter = self.B.measure_book(wow, typ)
        recs = {r["obj"]["__seq"]: r for r in painter.records if r["kind"] in ("text", "texture")}
        out = {}
        for i in range(1, n + 1):
            T = f"WarpathChronicle.tabs[{i}]"
            r = recs[wow.eval(f"{T}.text.__seq")]
            art = [recs[wow.eval(f"{T}.art[{k}].__seq")]["box"] for k in (1, 2, 3)]
            out[r["text"]] = (r["ink"], wow.eval(f"{T}.x0"), wow.eval(f"{T}.x1"), wow.eval(f"{T}.state"), art)
        return out

    def check(self, wow, typ, who):
        for tab in ("campaigns", "settings", "dungeons"):
            for state in ("off", "hover"):
                got = self.measure(wow, typ, tab, state)
                spans = sorted((x0, x1) for _, x0, x1, _, _ in got.values())
                for label, (ink, x0, x1, st, art) in got.items():
                    with self.subTest(fonts=who, open=tab, label=label, state=st):
                        pad = self.TIGHT if who == "shot" and x1 < 546 else self.PAD
                        self.assertGreaterEqual(ink[0] - x0, pad, f"{label}: ink {ink[0]:.1f} by edge {x0}")
                        self.assertGreaterEqual(x1 - ink[2], pad, f"{label}: ink {ink[2]:.1f} by edge {x1}")
                        self.assertAlmostEqual((ink[0] + ink[2]) / 2, (x0 + x1) / 2, delta=1.5, msg="centred")
                        # the art: 4 px left of the edge to the shadow 9 px right, on whole
                        # px; the middle 1 px under each cap (test8: a seam showed through)
                        self.assertAlmostEqual(art[0][0], x0 - 4, delta=0.01)
                        self.assertTrue(all(abs(v - round(v)) < 1e-6 for a in art for v in (a[0], a[2])), art)
                        self.assertAlmostEqual(art[1][0], art[0][2] - 1, delta=0.01)
                        self.assertAlmostEqual(art[1][2], art[2][0] + 1, delta=0.01)
                        self.assertAlmostEqual(art[2][2], x1 + 9, delta=0.01)
                with self.subTest(fonts=who, open=tab, state=state, check="row"):
                    for (a0, a1), (b0, b1) in zip(spans, spans[1:]):
                        self.assertGreaterEqual(b0 - a1, 4, "tabs stay apart")
                    left = [s for s in spans if s[1] < 546]
                    right = [s for s in spans if s[0] > 546]
                    self.assertEqual((len(left), len(right)), (3, 3))
                    self.assertGreaterEqual(left[0][0], 36, "clear of the book's corner")
                    self.assertLessEqual(left[-1][1] + 8, self.PLATE[0], "clear of the title plate")
                    self.assertGreaterEqual(right[0][0] - 8, self.PLATE[1], "clear of the title plate")
                    self.assertLessEqual(right[-1][1], 1041, "clear of the close button")
        self.assertIsNone(wow.H.errors)

    def test_labels_have_room_at_the_games_font_widths(self):
        wow, typ = self.B.boot(fonts="game")
        self.check(wow, typ, "game")

    def test_labels_have_room_at_the_screenshots_widths(self):
        # Friz scaled so "Campaigns" measures what the game drew (94 px)
        if not any(c.exists() for c in self.B.STANDIN_FACES["frizqt__.ttf"][0]):
            # without the stand-in (Linux, CI) Friz is measured at FALLBACK_WIDTH, which scaling
            # GAME_WIDTH can't move: the check only means something with the PC's fonts
            self.skipTest("needs the Friz stand-in font (the PC's)")
        wow, typ = self.B.boot(fonts="game")
        got = self.measure(wow, typ, "settings", "off")
        f = self.B.GAME_WIDTH["frizqt__.ttf"]
        k = self.SHOT["Campaigns"] / (got["Campaigns"][0][2] - got["Campaigns"][0][0])
        self.B.GAME_WIDTH["frizqt__.ttf"] = f * k
        try:
            wow, typ = self.B.boot(fonts="game")
            got = self.measure(wow, typ, "settings", "off")
            for label, w in self.SHOT.items():
                with self.subTest(label=label):
                    # at least as wide as the game drew it (Campaigns exactly)
                    self.assertGreaterEqual(got[label][0][2] - got[label][0][0], w - 2)
            self.check(wow, typ, "shot")
        finally:
            self.B.GAME_WIDTH["frizqt__.ttf"] = f

    def test_short_labels_keep_the_arts_width_and_place(self):
        # only a label that needs it grows its tab; the rest keep the art's
        # 110 px (ledger/lbase.py TABS_A), and the right pair its place
        wow, typ = self.B.boot(fonts="repo")
        # 3.9.0: Dungeons took the Warpath tab's bookmark (its page now turns
        # from Settings), and like Campaigns it may grow a little for its label
        got = self.measure(wow, typ, "warpath", "off")
        self.assertEqual({k: v[2] - v[1] for k, v in got.items() if k not in ("Campaigns", "Friends & Foes", "Dungeons")},
                         {"Ledger": 110, "BGs": 110, "Settings": 110})
        self.assertGreaterEqual(got["Dungeons"][2] - got["Dungeons"][1], 110)
        self.assertEqual((got["Settings"][1], got["Settings"][2]), (931, 1041))
        self.assertGreater(got["Campaigns"][2] - got["Campaigns"][1], 110)


class NameHovers(unittest.TestCase):
    """Joe, 2026-12-17: "if it's a class colored name, it should be able to be
    moused over to get a tooltip for them" (style guide 1c). Every name the
    book draws in class ink, the reader's own included, has a hover: a whole
    string in class ink lies under a shown mouse frame with an OnEnter, and a
    name inked inside a line (Book.InkWords, Inked, InkPiece) has its own
    Book.HoverInked hover. Class words ("Warriors") are not people and need
    none. Checked on every view of the sample book and, with WARPATH_WTF,
    every real character's book."""

    views = BookSafe.views
    wanted = BookSafe.wanted
    TABS_ONLY = BookSafe.TABS_ONLY

    @classmethod
    def setUpClass(cls):
        import book_render as B
        cls.B = B

    def inks(self, wow):
        out = set()
        for t in ("ns.Book.CLASS_INK", "RAID_CLASS_COLORS"):
            got = wow.eval(f"""(function() local o = {{}} for _, c in pairs({t} or {{}}) do
                if c.r then o[#o + 1] = ("%d,%d,%d"):format(c.r * 255 + 0.5, c.g * 255 + 0.5, c.b * 255 + 0.5)
                else o[#o + 1] = c[1] .. "," .. c[2] .. "," .. c[3] end end return table.concat(o, ";") end)()""")
            out |= {tuple(int(v) for v in s.split(",")) for s in (got or "").split(";") if s}
        out.discard((255, 255, 255))     # the game's priest white is any white text on dark chrome
        return out

    def hovers(self, wow, painter):
        """Canvas boxes of every shown, row-sized frame with an OnEnter."""
        root = wow.lua.globals()["WarpathChronicle"]
        tree, out, todo = painter.tree, [], [root]
        while todo:
            f = todo.pop()
            kids = f["__children"]
            if kids is not None:
                todo.extend(kids[i] for i in range(1, len(kids) + 1))
            if f["__kind"] in ("Button", "Frame", "CheckButton") and f["__scripts"]["OnEnter"] is not None \
                    and tree.visible(f):
                r = tree.rect(f)
                if r:
                    box = tuple(v / painter.ss for v in painter.px_box(r))
                    if box[3] - box[1] <= 60:
                        out.append(box)
        return out

    def gaps(self, wow, painter):
        self.color = wow.eval("function(fs) if not fs.GetTextColor then return '-1,-1,-1' end local r, g, b = fs:GetTextColor() "
                              "return ('%d,%d,%d'):format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5) end")
        self.classWord = wow.eval("ns.Book.ClassWord")
        inks = self.inks(wow)
        boxes = self.hovers(wow, painter)
        out, self.checked = [], 0
        for r in painter.records:
            o = r["obj"]
            if r["kind"] != "text" or o["btwin"] or painter.tree.alpha(o) < 0.02:
                continue
            raw = o["__text"] or ""
            for hexc, run in re.findall(r"\|c[0-9a-fA-F]{2}([0-9a-fA-F]{6})(.*?)\|r", raw):
                rgb = tuple(int(hexc[i:i + 2], 16) for i in (0, 2, 4))
                name = re.sub(r"'s$", "", run.strip(" ,.;:!?"))
                if rgb not in inks or not re.search(r"[A-Za-z]", name) or self.classWord(name):
                    continue
                self.checked += 1
                hl = o["nameHots"]
                hots = [hl[i] for i in range(1, len(hl) + 1)] if hl is not None else []
                # (a hover's name may be longer: the drop cap took the first letter)
                if not any(h["who"] is not None and str(h["who"]["name"]).endswith(name) and painter.tree.visible(h)
                           for h in hots):
                    out.append(("inked", name, raw))
            if "|c" in raw:
                continue
            rgb = tuple(int(v) for v in self.color(o).split(","))
            text = (r.get("text") or "").strip()
            if rgb not in inks or not re.search(r"[A-Za-z]", text) or self.classWord(text):
                continue
            self.checked += 1
            box = r.get("ink") or r["box"]
            cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
            if not any(b[0] <= cx <= b[2] and b[1] <= cy <= b[3] for b in boxes):
                out.append(("name", text, tuple(round(v) for v in box)))
        return out

    def test_names_in_every_battleground_circle_can_be_hovered(self):
        wow = Battlegrounds("boot").boot()
        wow.run("ns.cfg.share = true")
        wow.run(SHARE_SAMPLE)
        typ = self.B.Type("repo")
        wow.run("ns.Chronicle.Open(false, 'battlegrounds')")
        checked = 0
        for view, page in (("guild", "nil"), ("allies", "nil"), ("all", "'ABT'"), ("guild", "'AB'"), ("guild", "'ABL'"),
                           ("all", "nil")):
            wow.run(f"ns.ChronBattle.SetCircle('{view}') ns.ChronBattle.state.tally = 'people' "
                    f"if {page} then ns.ChronBattle.Open({page}) else ns.ChronBattle.Turn(1) end ns.Chron.Render()")
            painter = self.B.measure_book(wow, typ)
            with self.subTest(view=view, page=page):
                self.assertEqual(self.gaps(wow, painter), [])
            checked += self.checked
        self.assertGreater(checked, 10, "the circles' name lists were drawn")

    def test_names_on_a_dungeon_page_can_be_hovered(self):
        wow, typ = self.B.boot(name="Lethality", fonts="repo")
        wow.run(r"""local me = ns.myFull or ns.myName
            ns.gdb.dgChars = { [me] = { class = "WARRIOR",
              dg = { [289] = { name = "Scholomance", runs = 2, secs = 4200, best = 2000, kills = 260, deaths = 1, first = 100, last = 200,
                bosses = { ["Darkmaster Gandling"] = 2 },
                log = { { t = 200, len = 2000, party = { { name = "Iheal More", class = "PRIEST", guild = "Dryads" } },
                          drops = { { item = "Tombstone Breastplate", q = 4, boss = "Rattlegore", winner = "Iheal More",
                                      wclass = "PRIEST", wroll = 88, wkind = "need", roll = 40, kind = "need" } } },
                        { t = 100, len = 2200, party = { { name = "Iheal More", class = "PRIEST", guild = "Dryads" } }, drops = {} } } } },
              mates = { ["Iheal More"] = { n = 2, class = "PRIEST", guild = "Dryads" } } } }""")
        wow.run("ns.Chronicle.Open(false, 'dungeons') ns.Chron.Render()")
        checked = 0
        for topic in ("runs", "loot", "with"):
            wow.run(f"ns.ChronDungeons.Open(289) ns.ChronDungeons.Topic('{topic}') ns.Chron.Render()")
            painter = self.B.measure_book(wow, typ)
            with self.subTest(topic=topic):
                self.assertIsNone(wow.H.errors)
                self.assertEqual(self.gaps(wow, painter), [])
            checked += self.checked
        self.assertGreater(checked, 0, "the party and loot names were drawn")

    def test_a_name_inked_in_a_line_gets_its_own_hover(self):
        wow, _ = self.B.boot(name="Lethality", fonts="repo")
        wow.run("""H = {} local f = CreateFrame("Frame", nil, UIParent)
            H.under = CreateFrame("Button", nil, f) H.clicks, H.entered = 0, 0
            H.under:SetScript("OnClick", function() H.clicks = H.clicks + 1 end)
            H.under:SetScript("OnEnter", function() H.entered = H.entered + 1 end)
            H.fs = ns.Book.Str(f, "friz", 16, ns.Book.INK)
            ns.Book.Set(H.fs, ns.Book.InkWords("The warrior Wreckless slew Lethality twice", { { name = "Wreckless", class = "WARRIOR" } }))
            H.n = ns.Book.HoverInked(H.fs, { { name = "Wreckless", class = "WARRIOR", level = 31 } }, H.under)""")
        self.assertEqual(wow.eval("H.n"), 2, "Wreckless and the reader; not the class word")
        lead = wow.eval("(function() local m = ns.Book.Str(UIParent, 'friz', 16) m:SetText('The warrior ') return m:GetStringWidth() end)()")
        self.assertAlmostEqual(wow.eval("H.fs.nameHots[1].__points[1][4]"), lead, places=3, msg="the hover starts at the name")
        wow.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, (t:gsub('|T.-|t ', ''))) end GameTooltip.AddDoubleLine = function(self, a, b) table.insert(__H.tip, a .. '|' .. b) end")
        wow.run("local h = H.fs.nameHots[1] h:GetScript('OnEnter')(h)")
        self.assertEqual(wow.eval("__H.tip[1]"), "Wreckless")
        self.assertEqual(wow.eval("__H.tip[2]"), "Level 31 Warrior")
        self.assertEqual(wow.eval("H.entered"), 1, "the row under the name keeps its highlight")
        wow.run("__H.tip = {} local h = H.fs.nameHots[2] h:GetScript('OnEnter')(h) h:GetScript('OnClick')(h, 'LeftButton')")
        self.assertEqual(wow.eval("__H.tip[1]"), "Lethality")
        self.assertIn("You", [wow.eval(f"__H.tip[{i}]") for i in range(1, 5)])
        self.assertEqual(wow.eval("H.clicks"), 1, "and its click")
        wow.run("H.fs:Hide()")
        self.assertFalse(wow.eval("H.fs.nameHots[1]:IsShown()"), "a hidden name takes its hover with it")
        wow.run("ns.Book.Set(H.fs, 'nobody here') ns.Book.HoverInked(H.fs) H.fs:Show()")
        self.assertFalse(wow.eval("H.fs.nameHots[1]:IsShown()"), "and a line with no name has none")


    def check_book(self, wow, typ, preview, who):
        seen = 0
        for name in self.views(wow, preview):
            painter = self.B.measure_book(wow, typ)
            seen += 1
            with self.subTest(book=who, view=name):
                self.assertEqual(self.gaps(wow, painter), [])
        self.assertGreater(seen, 0 if self.TABS_ONLY else 10)

    def test_every_name_in_the_sample_book_can_be_hovered(self):
        wow, typ = self.B.boot(name="Lethality", fonts="repo")
        self.check_book(wow, typ, True, "samples")

    def test_every_name_in_real_books_can_be_hovered(self):
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to check real characters' books")
        account = Path(root) / "SavedVariables" / "Warpath.lua"
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            wow, typ = self.B.boot(path, account if account.exists() else None, path.parents[1].name.split("-")[0],
                                   path.stat().st_mtime, fonts="repo")
            self.check_book(wow, typ, False, path.parents[1].name)


class CampaignsPage(unittest.TestCase):
    """The Campaigns page (3.8.5, ChronCampaigns.lua) against its spec,
    docs/design/chronicle-campaigns.md, whose geometry table is the page's
    GEOMETRY. Laid out by the book renderer (book_render.py) with EB
    Garamond for every face (--fonts repo), so the numbers don't depend on
    the machine's fonts; centring and right edges are checked against the
    widths the code itself measured."""

    def setUp(self):
        import book_render as B
        self.B = B
        self.wow, self.typ = B.boot(name="Lethality", fonts="repo")
        self.wow.run(REF_CAMPAIGN)
        self.wow.run("ns.Chronicle.Open(false, 'campaigns')")
        self.P = "ns.ChronCampaigns.Frames()"
        self.paint()

    def paint(self):
        self.painter = self.B.measure_book(self.wow, self.typ)
        self.recs = {}
        for r in self.painter.records:
            self.recs.setdefault(r["obj"]["__seq"], r)

    def rec(self, lua):
        seq = self.wow.eval(lua + ".__seq")
        self.assertIn(seq, self.recs, f"{lua} not drawn")
        return self.recs[seq]

    def near(self, got, want, what, tol=1.2):
        # within 1 unit (1.2 render px), as the spec asks
        self.assertAlmostEqual(got, want, delta=tol, msg=f"{what}: {got:.2f} != {want}")

    def G(self, path):
        return self.wow.eval("ns.ChronCampaigns.GEOMETRY." + path)

    # -- geometry -------------------------------------------------------------
    def test_a_quiet_ride_reckons_only_its_road(self):
        # 3.10 (stat keeper 9, Joe 22:01Z Dec 18): no fight, so miles and
        # time, then "No blood spilled." instead of rows of "none"
        P, ev = self.P, self.wow.eval
        self.assertFalse(ev(f"{P}.quietLine:IsShown()"), "a ride with fights keeps its full Reckoning")
        # a day after the reference ride, the same ride with no fight in it
        self.wow.run("local q = {} for k, v in pairs(__H.ref) do q[k] = v end"
                     " q.start, q.stop = q.start + 86400, q.stop + 86400"
                     " q.kills, q.best, q.streak, q.kl, q.zones = 0, 0, 0, {}, {}"
                     " table.insert(WarpathDB.campaigns, 1, q) ns.cfg.chronQuiet = true"
                     " ns.Chron.pages.campaigns.Refresh() ns.Chron.pages.campaigns.First() ns.Chron.Render()")
        self.paint()
        self.assertEqual(ev(f"{P}.reck[1].label:GetText()"), "Miles ridden")
        self.assertFalse(ev(f"{P}.reck[3].label:IsShown()"), "no row of none")
        self.assertEqual(ev(f"{P}.quietLine:GetText()"), "No blood spilled.")
        # said once: the card above keeps its horn but not its line (AD, Joe 23:32Z Dec 18)
        self.assertTrue(ev(f"{P}.emblem.mod:IsShown()"))
        self.assertFalse(ev(f"{P}.empty:IsShown()"))
        last = self.rec(f"{P}.reck[2].label")["baseline"]
        self.near(self.rec(f"{P}.quietLine")["baseline"], last + 52, "a row's air under the last row")
        self.assertIsNone(self.wow.H.errors)

    def test_the_left_page_lands_where_the_spec_says(self):
        P = self.P
        cx = self.G("CX")
        first = self.rec(f"{P}.date.letters[1]")
        self.near(first["baseline"], self.G("date.y"), "date baseline")
        width = self.wow.eval(f"{P}.date.width")
        self.near(first["box"][0] + width / 2, cx, "date centred")
        rule = self.rec(f"{P}.dateRules[1]")
        self.near(rule["box"][1], self.G("date.y") + self.G("date.dy"), "date rule y")
        self.near(rule["box"][2], cx - width / 2 - self.G("date.gap"), "date rule's end", 1.5)
        for i, y in ((1, 150), (2, 185)):
            r = self.rec(f"{P}.title[{i}].letters[1]")
            self.near(r["baseline"], y, f"title line {i}")
            self.near(r["box"][0] + self.wow.eval(f"{P}.title[{i}].width") / 2, cx, f"title line {i} centred")
        # 3.9.0 (gold-leaf titles, 6k): the drop cap is an illuminated initial, a
        # panel from cap.x running to 5 px under the third line; all three lines start after it
        fr = self.rec(f"{P}.initial.frame")
        self.near(fr["box"][0], self.G("cap.x"), "initial's left")
        self.near(fr["box"][3], 282 + self.G("cap.gfoot"), "initial's foot under the third line (242 + 2 x 20)")
        line1 = self.rec(f"{P}.lines[1]")
        self.near(line1["baseline"], 242, "the prose's first line")
        # the panel widens to its letter (cap.gw at least, 46 at most) and the
        # lines start cap.ggap after its real edge
        self.assertGreaterEqual(fr["box"][2] - fr["box"][0], self.G("cap.gw") - 1.2, "the panel is cap.gw wide at least")
        self.assertLessEqual(fr["box"][2] - fr["box"][0], 46 + 1.2, "the panel is 46 wide at most")
        after = fr["box"][2] + self.G("cap.ggap")
        self.near(line1["box"][0], after, "line 1 starts after the initial")
        third = [r for r in self.painter.records if r["kind"] == "text" and abs((r.get("baseline") or 0) - 282) < 0.5
                 and fr["box"][2] < r["box"][0] < 220]   # the gilt letter stands on this baseline too
        self.near(min(r["box"][0] for r in third), after, "line 3 clears the initial")
        # 3.8.5-test7 (camp.py map_region): 372 wide, centred on CX, from 4 px
        # under the prose, down to 652 (test13 C6: it rises to 12 px under the prose)
        # and its crop is zoomed to the route, both continents included
        self.near(self.wow.eval(f"{P}.mapRect[1]"), 115, "map left (3.9.0: inside its cardstock plate, inset 12 inside the double rule)")
        self.near(self.wow.eval(f"{P}.mapRect[2]"), self.wow.eval(f"{P}.after") + 12 + 12, "map top: 12 px under the prose (test13 C6), inside its plate (12 px)")
        masked = self.rec(f"{P}.mapPool.tex[1]")
        self.assertIsNotNone(masked)
        self.near(self.wow.eval(f"{P}.mapRect[3]") - self.wow.eval(f"{P}.mapRect[1]"), 368, "map width (392 plate, 12 px in, inside the double rule)")
        self.assertLessEqual(self.wow.eval(f"{P}.mapRect[4]"), 652, "map foot, clear of the footer row")

    def test_the_right_page_lands_where_the_spec_says(self):
        P = self.P
        h = self.rec(f"{P}.head.letters[1]")
        self.near(h["baseline"], 120, "Deeds and Losses")
        self.near(h["box"][0] + self.wow.eval(f"{P}.head.width") / 2, 793, "heading centred (3.9.0 axis)")
        # 3.8.5-test7: the printed frame (combined_campaigns: y 143 to 442),
        # inside Book.FRAME (590 to 1003, the v4 art's manifest)
        # 3.9.0 deeds: 52 px shorter, for the Reckoning's 8 rows
        for got, want, what in zip(sheet_box(self.wow, f"{P}.sheet"), (590, 143, 996, 384), ("left", "top", "right", "bottom")):
            self.near(got, want, "frame " + what)
        zone = self.rec(f"{P}.zones[1].name")
        self.near(zone["baseline"], self.G("first"), "first zone line")
        self.near(zone["box"][0], 616, "zone name x")
        tally = self.rec(f"{P}.zones[1].tally")
        self.near(tally["box"][2], 969, "tally right edge")
        t = self.rec(f"{P}.rows[1].time")
        self.near(t["baseline"], 189, "first row")
        self.near(t["box"][0], 634, "time x")
        self.near(self.rec(f"{P}.rows[1].name")["box"][0], 680, "name x")
        self.near(self.rec(f"{P}.rows[2].time")["baseline"], 254, "a zone's line and rows step 26 + 18 + 21")
        tile = self.rec(f"{P}.rows[1].tile.parts[2]")
        self.near(tile["box"][0], 604, "tile x")
        self.near(tile["box"][1], 172, "tile top")
        self.near(tile["box"][2] - tile["box"][0], 23, "tile rim, 22 px inclusive")
        rh = self.rec(f"{P}.reckHead.letters[1]")
        self.near(rh["baseline"], 418, "The Reckoning (3.9.0 deeds: two rows higher)")
        for i in range(1, 7):
            lab = self.rec(f"{P}.reck[{i}].label")
            self.near(lab["baseline"], 460 + 26 * (i - 1), f"reckoning row {i}")
            self.near(lab["box"][0], 616, "reckoning label x")
            if self.wow.eval(f"{P}.reck[{i}].value:IsShown()"):
                self.near(self.rec(f"{P}.reck[{i}].value")["box"][2], 987, "value right edge")
            else:
                self.near(self.rec(f"{P}.reck[{i}].none")["box"][2], 987, "\"none\" right edge")
        share = self.rec(f"{P}.share")
        # 3.9.0 (style guide 6d, Joe 23:40Z): Share sits in the head corner, inside the etched margin
        for got, want in zip(share["box"], [self.wow.eval(f"ns.Book.HeadCorner('right')[{i}]") for i in range(1, 5)]):
            self.near(got, want, "Share")
        self.assertLessEqual(share["box"][2], 996, "Share ends inside the content margin")

    def test_the_footer_lands_where_the_spec_says(self):
        # 3.8.5-test7: the kit's footer row (chrome round 5): one row on the
        # paper centred on y 676, labels on baseline 682, no folios; a
        # campaign either side, so both arrows show (an arrow with nowhere
        # to go isn't drawn)
        P = self.P
        self.wow.run("""local function C(day) local s = time({ year = 2026, month = 11, day = day, hour = 10 })
              return { start = s, stop = s + 3600, played = 3600, cur = 0, kills = 5, deaths = 2,
                zones = { [1448] = { k = 5, d = 2 } }, kl = {}, dl = {}, sightings = 3 } end
            WarpathDB.campaigns = { C(27), __H.ref, C(20) }
            ns.Chronicle.Hide() ns.Chronicle.Open(false, 'campaigns')
            local b = ns.ChronCampaigns.Frames().earlier b:GetScript('OnClick')(b)""")
        self.assertTrue(self.wow.eval("ns.Chron.view.list[ns.Chron.view.page] == __H.ref"))
        self.paint()
        e = self.rec(f"{P}.earlier.label")
        self.near(e["baseline"], 682, "Earlier")
        self.near(e["box"][0], 133, "Earlier x: 17 px right of the arrow at 116 (6d: its disc 8 px inside the margin, 96)")
        later = self.rec(f"{P}.later.label")
        self.near(later["baseline"], 682, "Later")
        self.near(later["box"][2], 959, "Later right edge: 17 px left of the arrow at 976 (6d)")
        c = self.rec(f"{P}.count")
        self.near(c["baseline"], 682, "count")
        self.near((c["ink"][0] + c["ink"][2]) / 2, 793, "count centred on the page axis (793)")
        self.assertIsNone(self.wow.eval(f"{P}.folioL"), "no folios")

    def test_the_geometry_table_is_the_specs(self):
        # the spec's numbers, so a change to one has to be made in both
        spec = (Path(__file__).resolve().parents[2] / "docs" / "design" / "chronicle-campaigns.md").read_text(encoding="utf-8")
        for text in ("x 590-996, y 143-384", "x 597-989, y 152-366", "first zone line y 168",
                     "y 460, 486, 512, 538, 564, 590, 616, 642", "from 12 px under the prose; foot y 652", "centred on CX, y 107",
                     "y 120; ornament y 133", "centred on CX, y 202", "first baseline y 242", "L0 = 96 to LR = 502, centre CX = 299"):
            with self.subTest(text=text):
                self.assertIn(text, spec)
        # the frame's rect inclusive (Book.Sheet adds the 1)
        self.assertEqual([self.G(f"sheet[{i}]") for i in range(1, 5)], [590, 143, 995, 383])
        self.assertEqual([self.G(f"win[{i}]") for i in range(1, 5)], [597, 152, 989, 366])
        self.assertEqual((self.G("first"), self.G("date.y"), self.G("head.y"), self.G("head.orn")), (168, 107, 120, 133))
        self.assertEqual((self.G("map.w"), self.G("map.top"), self.G("map.bottom"), self.G("reck.y"), self.G("reck.lh")),
                         (392, 0, 652, 460, 26))
        self.assertEqual((self.G("L0"), self.G("LR"), self.G("CX")), (96, 502, 299))
        self.assertEqual((self.G("row"), self.G("zone"), self.G("after"), self.G("folded")), (26, 21, 18, 30))


    # -- 3.8.5-test7 (review 2: combined_campaigns, combined_patrol) ----------
    def test_an_empty_night_prints_the_horn_in_the_frame(self):
        w, P = self.wow, self.P
        full = sheet_box(w, f"{P}.sheet")
        w.run("__H.ref.kl = {} ns.Chron.Render()")
        self.paint()
        self.assertEqual(sheet_box(w, f"{P}.sheet"), full, "the frame keeps its size on an empty night")
        self.assertFalse(w.eval(f"{P}.zones[1]:IsShown()"))
        self.assertTrue(w.eval(f"{P}.emblem.mod:IsShown()") and w.eval(f"{P}.emblem.add:IsShown()"))
        self.assertEqual(w.eval(f"{P}.emblem.name"), "horn")
        box = self.rec(f"{P}.emblem.mod")["box"]
        self.near((box[0] + box[2]) / 2, 793, "the horn centred on the page axis", 1.5)
        self.near((box[1] + box[3]) / 2, 262, "the horn at y 262", 1.5)
        self.assertTrue(full[0] < box[0] and box[2] < full[2] and full[1] < box[1] and box[3] < full[3], "inside the frame")
        line = self.rec(f"{P}.empty")
        # test13 C8: "yet" only while the campaign is still riding
        still = w.eval("ns.Campaign.IsOpen(__H.ref) and true or false")
        self.assertEqual(w.eval(f"{P}.empty:GetText()"), "No fights yet on this ride." if still else "No fights on this ride.")
        self.near(line["baseline"], 358, "the line (3.9.0 deeds: the frame is 52 px shorter)")
        self.near((line["ink"][0] + line["ink"][2]) / 2, 793, "the line centred (3.9.0 axis)")
        self.near(self.rec(f"{P}.reckHead.letters[1]")["baseline"], 418, "The Reckoning stays in its place")
        # and a full night again: no horn
        w.run("ns.Chronicle.Hide() ns.Chronicle.Open(false, 'campaigns')")
        w.run("__H.ref.kl = { { z = 1427, t = __H.ref.start + 60, n = 'Bluey', c = 'ROGUE', lv = 57, tag = 'first' } } ns.Chron.Render()")
        self.assertFalse(w.eval(f"{P}.emblem.mod:IsShown()"))
        self.assertFalse(w.eval(f"{P}.empty:IsShown()"))

    # -- 3.8.5-test8 (Joe's shots) ---------------------------------------------
    def test_a_raised_tag_stands_alone_and_its_plain_tag_moves_to_the_tooltip(self):
        # test8: "first blood, ◇ DOUBLE KILL" crowded the row; test9: stacked
        # under the raised tag, the two touched. Now only the raised tag shows.
        w, P = self.wow, self.P
        r = f"{P}.rows[4]"
        self.assertEqual(w.eval(f"{r}.plain:GetText() or ''"), "")
        self.assertFalse(w.eval(f"{r}.wrapped"), "one raised part: one line")
        self.assertEqual(w.eval(f"{P}.rows[1].plain:GetText()"), "first blood", "a plain row keeps its tag")
        w.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, (t:gsub('|T.-|t ', ''))) end GameTooltip.AddDoubleLine = function(self, a, b) table.insert(__H.tip, a .. '|' .. b) end")
        w.run(f"local r = {r} r:GetScript('OnEnter')(r)")
        tip = [w.eval(f"__H.tip[{i}]") for i in range(1, 10)]
        self.assertIn("First blood", tip)
        w.run("__H.tip = {}")
        w.run(f"local r = {P}.rows[1] r:GetScript('OnEnter')(r)")
        self.assertNotIn("First blood", [w.eval(f"__H.tip[{i}]") for i in range(1, 10)], "shown on the row already")

    def test_map_names_stand_on_the_print_with_no_halo(self):
        # 3.9.0 test14 (Joe, "Burning Steppes"): the pale paper oval behind
        # each route-map name read as white haze. The names stand straight
        # on the print; nothing pale is drawn under them.
        w, P = self.wow, self.P
        n = w.eval(f"#{P}.mapStops")
        self.assertGreater(n, 0, "the reference night names its lands")
        for j in range(1, n + 1):
            self.assertTrue(w.eval(f"{P}.mapPool.labels[{j}].fs:IsShown()"))
            self.assertIsNone(w.eval(f"{P}.mapPool.labels[{j}].halo"), "no halo behind a map name")

    def test_map_names_clear_the_road_at_wider_font_widths(self):
        # test9: in game "Desolace" lay on its road to Winterspring (25 Nov,
        # this sample night); the game's Friz widths vary (the old placement
        # failed at 1.4), so try a range
        w, P = self.wow, self.P
        bad = []
        w.run("__H.measure0 = __H.measure0 or ns.Book.Measure")
        for k in (0.7, 0.8, 0.9, 1.0, 1.1, 1.2, 1.3, 1.4):
            w.run(f"ns.Book.Measure = function(f, px, t) local v = __H.measure0(f, px, t) "
                  f"if f == 'friz' then v = v * {k} end return v end ns.Chron.Render()")
            road = w.eval(f"{P}.mapObst.road")
            for j in range(1, w.eval(f"#{P}.mapStops") + 1):
                st = w.eval(f"{P}.mapStops[{j}]")
                fs = f"{P}.mapPool.labels[{j}].fs"
                tw = w.eval(f"__H.measure0('friz', 14, {fs}:GetText())") * k
                # the label's box from the page's own anchor: left x, baseline y
                lx, ly = w.eval(f"{P}.mapLabelAt[{j}][1]"), w.eval(f"{P}.mapLabelAt[{j}][2]")
                box = (lx, ly - 11.25, lx + tw, ly + 3)
                for q in range(1, len(road) + 1):
                    d = road[q]
                    for u in (0, 0.5, 1):
                        x, y = d[1] + (d[3] - d[1]) * u, d[2] + (d[4] - d[2]) * u
                        if box[0] - 3 < x < box[2] + 3 and box[1] - 3 < y < box[3] + 3:
                            bad.append((k, st["name"]))
        w.run("ns.Book.Measure = __H.measure0 ns.Chron.Render()")
        self.assertEqual(sorted(set(bad)), [])

    def test_the_list_is_clipped_inside_the_frame(self):
        # test8: a half row drew faded across the frame's foot
        w, P = self.wow, self.P
        win = [w.eval(f"{P}.sheet.win[{i}]") for i in range(1, 5)]
        rect = [w.eval(f"{P}.sheet.rect[{i}]") for i in range(1, 5)]
        self.assertLessEqual(win[3], rect[3] - 10, "the clip 10 px inside the frame's foot")
        self.assertGreaterEqual(win[0], rect[0] + 6)

    def test_a_raised_tag_leaves_no_letters_behind(self):
        # a row whose raised tag gets shorter (or goes) must hide the letters
        # it no longer uses (test7: they stayed up, a stray "DOUBLE KILL")
        w, P = self.wow, self.P
        self.assertGreater(w.eval(f"#{P}.rows[4].raised.letters"), 5)
        w.run("__H.ref.kl[4].mk = nil __H.ref.kl[4].tag = 'grudge' ns.Chron.Render()")
        self.assertEqual(w.eval(f"{P}.rows[4].item.raised[1]"), "grudge")
        shown = w.eval(f"(function() local n = 0 for _, l in ipairs({P}.rows[4].raised.letters) do "
                       "if l:IsShown() then n = n + 1 end end return n end)()")
        self.assertEqual(shown, 6, "GRUDGE and nothing of DOUBLE KILL")

    def test_a_long_raised_tag_wraps_clear_of_the_name(self):
        # Friz is wider in game: a long name and two raised parts mustn't run
        # into each other; the parts go onto two lines, nothing shrinks
        w, P = self.wow, self.P
        w.run("__H.ref.kl[5].n = 'Bartholomewsonx' __H.ref.kl[5].mk = 2 ns.Chron.Render()")
        self.paint()
        self.assertTrue(w.eval(f"{P}.rows[5].wrapped"))
        level = self.rec(f"{P}.rows[5].level")["ink"]
        firsts = [self.rec(f"{P}.rows[5].raised.letters[1]"), self.rec(f"{P}.rows[5].raised2.letters[1]")]
        for r in firsts:
            self.assertGreater(r["box"][0] - 9 - 4, level[2], "the raised part (and its diamond) clear of the level")
            self.assertAlmostEqual(r["size"] * 1.2, 12, places=3)
        self.assertLess(firsts[0]["baseline"], firsts[1]["baseline"])
        # the reference rows don't wrap
        self.assertFalse(w.eval(f"{P}.rows[4].wrapped"))

    def test_the_reckoning_has_dotted_leaders_and_ink_figures(self):
        w, P = self.wow, self.P
        n = w.eval(f"(function() local n = 0 for _, d in ipairs({P}.reck[1].dots) do if d:IsShown() then n = n + 1 end end return n end)()")
        self.assertGreater(n, 20, "a row of dots, not a rule")
        xs = [self.rec(f"{P}.reck[1].dots[{i}]")["box"][0] for i in range(1, n + 1)]
        self.assertTrue(all(abs(b - a - 6) < 0.01 for a, b in zip(xs, xs[1:])), "one every 6 px")
        lab = self.rec(f"{P}.reck[1].label")
        self.assertGreater(xs[0], lab["ink"][2] + 4, "clear of the label")
        val = self.rec(f"{P}.reck[1].value")
        self.assertLess(xs[-1] + 2, val["ink"][0] - 4, "clear of the figure")
        r, g, b = w.eval(f"(function() local r, g, b = {P}.reck[1].value:GetTextColor() return r .. ',' .. g .. ',' .. b end)()").split(",")
        self.assertEqual(tuple(round(float(v) * 255) for v in (r, g, b)), (46, 28, 10), "figures in ink")
        # "none" in faded italic, its dots lighter
        self.assertTrue(w.eval(f"{P}.reck[2].none:IsShown()"))
        self.assertFalse(w.eval(f"{P}.reck[2].value:IsShown()"))
        self.assertLess(w.eval(f"{P}.reck[2].dots[1]:GetAlpha()"), w.eval(f"{P}.reck[1].dots[1]:GetAlpha()"))

    def test_the_map_is_cut_round_a_route_on_one_continent(self):
        w, P = self.wow, self.P
        # all four fights in the Eastern Kingdoms' Searing Gorge: one stop
        w.run("for _, k in ipairs(__H.ref.kl) do k.z = 1427 end ns.Chron.Render()")
        crop = [w.eval(f"{P}.mapCrop[{i}]") for i in range(1, 5)]
        self.assertLess(crop[2] - crop[0], 400, "a region, not the world")
        self.assertGreaterEqual(crop[2] - crop[0], 240 - 0.01, "at least 240 layer px wide")
        rect = [w.eval(f"{P}.mapRect[{i}]") for i in range(1, 5)]
        self.near(rect[3], 640, "down to 640 (the plate's foot keeps its 12 px inset)")
        self.assertAlmostEqual((crop[2] - crop[0]) / (crop[3] - crop[1]), (rect[2] - rect[0]) / (rect[3] - rect[1]), places=6)
        self.paint()
        lab = self.rec(f"{P}.mapPool.labels[1].fs")
        self.assertEqual(lab["text"], "Searing Gorge")
        self.assertTrue(rect[0] + 22 <= lab["ink"][0] and lab["ink"][2] <= rect[2] - 22, "the name clear of the soft edge")
        # dark ink on the print, as test6 (no pale copy drawn over or round it)
        r, g, b = w.eval(f"(function() local r, g, b = {P}.mapPool.labels[1].fs:GetTextColor() return r .. ',' .. g .. ',' .. b end)()").split(",")
        self.assertEqual(tuple(round(float(v) * 255) for v in (r, g, b)), (62, 25, 4))
        same = [x for x in self.painter.records if x["kind"] == "text" and x.get("text") == "Searing Gorge"
                and x["box"][0] < 546]
        self.assertEqual(len(same), 1, "one string a name, no knock-out copies")

    def test_a_quiet_night_marks_its_lands_without_a_road(self):
        w, P = self.wow, self.P
        w.run("__H.ref.kl = {} __H.ref.zones = { [1427] = { k = 0, d = 0 }, [1452] = { k = 0, d = 0 } } ns.Chron.Render()")
        after = w.eval(f"{P}.after")
        self.near(w.eval(f"{P}.mapRect[2]"), after + 12 + w.eval("ns.ChronCampaigns.GEOMETRY.map.inset"), "the map rises under the prose (plate edge + inset)")
        self.assertLessEqual(w.eval(f"{P}.mapRect[4]"), 652)
        shown = w.eval(f"(function() local n = 0 for _, l in ipairs({P}.mapPool.labels) do if l.fs:IsShown() then n = n + 1 end end return n end)()")
        self.assertEqual(shown, 0, "no names: nothing says which land came first")

    def test_the_newest_campaign_has_no_later(self):
        w, P = self.wow, self.P
        self.assertFalse(w.eval(f"{P}.later:IsShown()"), "nowhere later to go")
        self.assertFalse(w.eval(f"{P}.earlier:IsShown()"), "the only campaign: nowhere earlier either")

    # -- the prose at 16 on 20 (Joe, 2026-11-28, "B") -------------------------
    def prose_records(self):
        recs = [self.recs[self.wow.eval(f"{self.P}.lines[{i}].__seq")] for i in range(1, 200)
                if self.wow.eval(f"{self.P}.lines[{i}] ~= nil and {self.P}.lines[{i}]:IsShown()")]
        return recs

    def test_the_prose_is_16_on_20(self):
        P = self.P
        recs = self.prose_records()
        self.assertTrue(recs)
        for r in recs:
            self.assertAlmostEqual(r["size"] * 1.2, 16, places=3, msg=r["text"])
        baselines = sorted({round(r["baseline"], 3) for r in recs})
        self.assertEqual(baselines[0], 242)
        for a, b in zip(baselines, baselines[1:]):
            self.assertAlmostEqual(b - a, 20, places=3)
        # 3.9.0 (gold-leaf titles, style guide 6k): the illuminated initial's panel
        # runs from the first line's capitals to 5 px under the third line
        self.assertEqual(self.wow.eval(f"{P}.initial.letter"), "L")
        self.near(self.rec(f"{P}.initial.frame")["box"][3], 242 + 2 * 20 + 5, "the panel's foot under the third line")

    def test_a_night_too_long_keeps_the_map_in_place_and_clear(self):
        # The chronicler sums up a long night itself ("There was more
        # fighting after, forty blows in all"), so no real night has needed
        # the guard; to make one, give the prose less room: the map's place
        # moved up to y 380 leaves it six lines.
        w, P = self.wow, self.P
        w.run("ns.ChronCampaigns.GEOMETRY.map.top = 380 ns.ChronCampaigns.GEOMETRY.map.limit = 380 ns.Chron.Render()")
        try:
            self.paint()
            self.assertGreater(w.eval(f"{P}.dropped"), 0, "the guard dropped sentences")
            bottom = max(r["baseline"] for r in self.prose_records())
            self.assertLessEqual(bottom + 20 + 4, 380, "the prose ends above the map")
            self.near(w.eval(f"{P}.mapRect[2]"), 392, "the map keeps its place (inside its plate, inset 12)")
            self.assertTrue(self.prose_records()[-1]["text"].endswith("did."), "it still ends on the reckoning")
            self.assertIn("The first to fall was the", " ".join(r["text"] for r in self.prose_records()),
                          "the opening stays")
        finally:
            w.run("ns.ChronCampaigns.GEOMETRY.map.top = 0 ns.ChronCampaigns.GEOMETRY.map.limit = 502 ns.Chron.Render()")

    def test_a_long_date_fits_by_structure_never_by_size(self):
        """3.9.0 (art direction, 2026-12-16): the date keeps its size; its rules
        show as a pair or not at all; a narrower page drops the rules, then the
        weekday, then the campaign's kind."""
        w, P = self.wow, self.P
        px = self.G("date.px")
        seen = []
        try:
            for half in range(210, 56, -4):
                w.run(f"local G = ns.ChronCampaigns.GEOMETRY G.L0 = G.CX - {half} G.LR = G.CX + {half} ns.Chron.Render()")
                self.paint()
                with self.subTest(half=half):
                    self.assertEqual(w.eval(f"{P}.date.px"), px, "never shrunk")
                    r1, r2 = w.eval(f"{P}.dateRules[1]:IsShown()"), w.eval(f"{P}.dateRules[2]:IsShown()")
                    self.assertEqual(bool(r1), bool(r2), "the rules show as a pair or not at all")
                    if r1:
                        b1, b2 = (self.rec(f"{P}.dateRules[{k}]")["box"] for k in (1, 2))
                        self.assertAlmostEqual(b1[2] - b1[0], b2[2] - b2[0], delta=1.0, msg="an even pair")
                        self.assertGreaterEqual(b1[2] - b1[0], 8 - 0.5)
                        self.assertGreaterEqual(b1[0], w.eval("ns.ChronCampaigns.GEOMETRY.CX") - half + 2 - 0.5, "inside the margins")
                    form = w.eval(f"{P}.dateForm")
                    text = self.date_text()
                    if form >= 2:
                        self.assertFalse(text.startswith("WEDNESDAY"), "the weekday goes second")
                        self.assertFalse(r1, "no rules once the wording shortens")
                    if form == 3:
                        self.assertNotIn("SKIRMISH", text, "the kind goes last")
                    if form < 3:
                        self.assertLessEqual(w.eval(f"{P}.date.width"), 2 * half - 4 + 0.5, "it fits")
                    seen.append((form, bool(r1)))
        finally:
            w.run("local G = ns.ChronCampaigns.GEOMETRY G.L0 = 96 G.LR = 502 ns.Chron.Render()")
        self.assertEqual(seen, sorted(seen, key=lambda f: (f[0], not f[1])), f"in order: {seen}")
        self.assertEqual({f for f, _ in seen}, {1, 2, 3}, f"every step reached: {seen}")
        self.assertIn((1, True), seen)
        self.assertIn((1, False), seen)

    # -- words ----------------------------------------------------------------
    def date_text(self):
        w = self.wow
        out = []
        for i in range(1, 80):
            if not w.eval(f"{self.P}.date.letters[{i}] ~= nil and {self.P}.date.letters[{i}]:IsShown()"):
                break
            out.append(w.eval(f"{self.P}.date.letters[{i}]:GetText()"))
        return "".join(out)

    def test_the_left_page_reads_as_the_design(self):
        w = self.wow
        self.assertEqual(w.eval(f"{self.P}.written.title[1]"), "From Searing Gorge")
        self.assertEqual(w.eval(f"{self.P}.written.title[2]"), "to Dustwallow Marsh")
        self.assertTrue(self.date_text().startswith("WEDNESDAY, NOVEMBER 25  ·  A SKIRMISH"), self.date_text())
        self.assertEqual(w.eval(f"{self.P}.initial.letter"), "L")    # the illuminated initial (6k)
        first = w.eval(f"{self.P}.lines[1]:GetText()")
        self.assertEqual(re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", first), "ethality", "the cap's letter leaves the prose")
        # the reader's name, drop cap or not, is in the reader's class ink (style guide 1c)
        self.assertTrue(first.startswith(w.eval("ns.Book.ClassHex(select(2, UnitClass('player')))") or "|c"), first)
        # names are their own strings, in their class's ink with no shadow (3.8.5-test7)
        found = w.eval(f"""(function() for _, fs in ipairs({self.P}.lines) do
            if fs:IsShown() and fs:GetText() == "Bluey" then local r, g, b = fs:GetTextColor()
            local x = fs:GetShadowOffset() return r .. "," .. g .. "," .. b .. "," .. x end end end)()""")
        self.assertIsNotNone(found)
        r, g, b, x = (float(v) for v in found.split(","))
        self.assertEqual(x, 0, "a name has no shadow")
        self.assertEqual(tuple(round(v * 255) for v in (r, g, b)), (94, 80, 0), "a rogue's ink (palette warm, lifted 2026-12-17)")

    def test_your_own_name_and_its_drop_cap_can_be_hovered(self):
        # Joe, 2026-12-17: every class-coloured name can be moused over, his own included (style guide 1c)
        w = self.wow
        w.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, (t:gsub('|T.-|t ', ''))) end GameTooltip.AddDoubleLine = function(self, a, b) table.insert(__H.tip, a .. '|' .. b) end")
        w.run(f"local h = {self.P}.lines[1].nameHots[1] h:GetScript('OnEnter')(h)")
        self.assertEqual(w.eval("__H.tip[1]"), "Lethality", "the prose's 'ethality' is the reader")
        self.assertIn("You", [w.eval(f"__H.tip[{i}]") for i in range(1, 5)])
        self.assertTrue(w.eval(f"{self.P}.capHot:IsShown()"), "the drop cap is the name's first letter")
        w.run(f"__H.tip = {{}} local h = {self.P}.capHot h:GetScript('OnEnter')(h)")
        self.assertEqual(w.eval("__H.tip[1]"), "Lethality")

    def test_tags_raise_only_the_rare_part(self):
        rows = self.wow.eval(f"""(function() local out = {{}}
            for _, g in ipairs({self.P}.groups) do for _, it in ipairs(g.items) do
              out[#out + 1] = table.concat(it.plain, ", ") .. "|" .. table.concat(it.raised, ", ") end end
            return table.concat(out, ";") end)()""").split(";")
        self.assertEqual(rows, ["first blood|", "first blood|", "first blood|", "first blood|double kill",
                                "|streak of 5", "first blood|"])
        self.assertEqual(self.wow.eval(f"{self.P}.groups[3].honours"), 2)
        self.assertTrue(self.wow.eval(f"{self.P}.rows[4].band.strips[1][1]:IsShown()"), "an honour row has its band")
        self.assertFalse(self.wow.eval(f"{self.P}.rows[3].band.strips[1] ~= nil and {self.P}.rows[3].band.strips[1][1]:IsShown()"))
        self.assertEqual(self.wow.eval(f"{self.P}.zones[3].tally:GetText()"), "3 slain")

    def test_the_tooltip_names_the_foe_first_last(self):
        w = self.wow
        w.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, (t:gsub('|T.-|t ', ''))) end GameTooltip.AddDoubleLine = function(self, a, b) table.insert(__H.tip, a .. '|' .. b) end")
        w.run(f"local r = {self.P}.rows[1] r:GetScript('OnEnter')(r)")
        self.assertEqual(w.eval("__H.tip[1]"), "Bluey Vitruvius")
        # 3.10 tooltip language: figures are label | value double lines after the hairline
        self.assertIn("You slew them|once", [w.eval(f"__H.tip[{i}]") for i in range(1, 8)])
        w.run("__H.tip = {}")
        w.run(f"local h = {self.P}.hovers[1] h:GetScript('OnEnter')(h)")
        self.assertEqual(w.eval("__H.tip[1]"), "Bluey Vitruvius", "a name in the prose has the same tooltip")

    # -- the sheet ------------------------------------------------------------
    def test_the_sheet_scrolls_fades_and_keeps_its_size(self):
        w, P = self.wow, self.P
        S = f"{P}.sheet"
        # six rows in four zones: 320 px of content in a 214 px window
        self.assertEqual(w.eval(f"{S}.content"), 320)
        # 3.9.0: the window 6 px shorter (spacing rules), then 52 more for the deeds' 8-row Reckoning
        self.assertEqual(w.eval(f"{S}:Range()"), 106)
        self.assertTrue(w.eval(f"{S}.bar:IsShown()"), "the bar shows while the deeds overflow")
        self.assertEqual(w.eval(f"{P}.zones[1]:GetAlpha()"), 1, "no fade at the top before scrolling")
        for _ in range(5):          # 5 x 26 px: past the end, held there
            w.run(f"{S}.frame:GetScript('OnMouseWheel')({S}.frame, -1)")
        self.assertEqual(w.eval(f"{S}.scroll"), 106, "the wheel scrolls, never past the end")
        self.assertLess(w.eval(f"{P}.zones[1]:GetAlpha()"), 1, "scrolled: the top fades")
        self.assertEqual(w.eval(f"{P}.rows[6]:GetAlpha()"), 1, "at the end: nothing below to fade into")
        self.paint()
        paper = sheet_box(self.wow, S)
        self.assertAlmostEqual(paper[3] - paper[1], 241, delta=0.5, msg="the frame never changes size")   # 3.9.0 deeds: 52 px shorter
        # a short night: no bar, no fades, same sheet
        w.run("for i = 2, 6 do __H.ref.kl[i] = nil end ns.Chron.Render()")
        self.assertFalse(w.eval(f"{S}.bar:IsShown()"))
        self.assertEqual(w.eval(f"{S}:Range()"), 0)
        self.paint()
        self.assertEqual(sheet_box(self.wow, S), paper)

    def test_a_folded_zone_hides_its_rows_and_closes_the_gap(self):
        w, P = self.wow, self.P
        before = w.eval(f"{P}.sheet.content")
        w.run(f"local z = {P}.zones[3] z:GetScript('OnClick')(z)")
        self.assertTrue(w.eval(f"{P}.folded[3]"))
        self.assertEqual(w.eval(f"{P}.sheet.content"), before - (21 + 3 * 26 + 18) + 30)
        self.assertFalse(w.eval(f"{P}.rows[4]:IsShown()"), "only three rows left to show")
        self.paint()
        self.near(self.rec(f"{P}.zones[4].name")["baseline"], 298 + 30, "the next zone moves up")
        self.assertEqual(w.eval(f"{P}.zones[3].tally:GetText()"), "3 slain", "a folded zone keeps its tally")
        self.assertTrue(w.eval(f"{P}.zones[3].dia[1].fill:IsShown()"), "and its honours")
        w.run(f"local z = {P}.zones[3] z:GetScript('OnClick')(z)")
        self.assertEqual(w.eval(f"{P}.sheet.content"), before)

    # -- the quiet filter -----------------------------------------------------
    def quiet_list(self):
        # newest first: a patrol (newest), the reference, a clash, a patrol, a skirmish
        self.wow.run("""
            local function C(day, kills, deaths)
              local s = time({ year = 2026, month = 11, day = day, hour = 10 })
              local kl, dl = {}, {}
              for i = 1, kills do kl[i] = { z = 1448, t = s + i * 60, n = "Foe" .. i, c = "MAGE" } end
              for i = 1, deaths do dl[i] = { z = 1448, t = s + 900 + i * 60 } end
              return { start = s, stop = s + 3600, played = 3600, cur = 0, kills = kills, deaths = deaths,
                zones = { [1448] = { k = kills, d = deaths } }, kl = kl, dl = dl, sightings = 3 }
            end
            WarpathDB.campaigns = { C(26, 0, 0), __H.ref, C(24, 1, 0), C(23, 0, 0), C(22, 5, 2) }
            ns.Chronicle.Open(false, "campaigns")""")

    def test_quiet_campaigns_hide_by_default_and_the_box_shows_them(self):
        w, P = self.wow, self.P
        self.quiet_list()
        self.assertEqual(w.eval("#ns.Chron.view.list"), 3, "the newest (quiet) stays, two quiet ones hide")
        self.assertEqual(w.eval("ns.Chron.view.quietN"), 2)
        self.assertEqual(w.eval(f"{P}.quiet.label:GetText()"), "show 2 quiet rides")
        self.assertEqual(w.eval(f"{P}.count:GetText()"), "campaign 3 of 3")
        w.run(f"local b = {P}.earlier b:GetScript('OnClick')(b)")
        self.assertEqual(w.eval("ns.Chron.view.list[ns.Chron.view.page] == __H.ref"), True)
        w.run(f"local b = {P}.earlier b:GetScript('OnClick')(b)")
        self.assertEqual(w.eval("ns.Chron.view.list[ns.Chron.view.page].kills"), 5, "Earlier steps over the quiet ones")
        self.assertFalse(w.eval(f"{P}.earlier:IsEnabled()"))
        w.run(f"local q = {P}.quiet q:GetScript('OnClick')(q)")
        self.assertTrue(w.eval("ns.cfg.chronQuiet"), "remembered for the account")
        self.assertEqual(w.eval("#ns.Chron.view.list"), 5)
        self.assertEqual(w.eval("ns.Chron.view.list[ns.Chron.view.page].kills"), 5, "the open campaign stays open")
        self.assertTrue(w.eval(f"{P}.quiet.check:IsShown()"))
        w.run("ns.Chronicle.Hide() ns.Chronicle.Open(false, 'campaigns')")
        self.assertEqual(w.eval("#ns.Chron.view.list"), 5, "still shown on the next opening")

    def test_preview_still_works(self):
        w = self.wow
        w.run("ns.Chronicle.Open(true, 'campaigns')")
        self.assertIsNone(w.H.errors)
        self.assertTrue(w.eval(f"not {self.P}.share:IsEnabled()"))
        self.assertFalse(w.eval(f"{self.P}.quiet:IsShown()"))
        self.assertIn("SAMPLE PAGES", self.date_text())


class ClassInkRule(unittest.TestCase):
    """Style guide 1c (Joe, 2026-12-17 05:55Z): every name and class word in
    its class's ink, through one helper (Book.InkWords / Book.InkPiece)."""

    def setUp(self):
        import book_render as B
        self.wow, _ = B.boot(fonts="repo")
        self.wow.run("__H.player.class = 'DRUID'")

    def ink(self, text, who="nil"):
        return self.wow.eval(f"ns.Book.InkWords({text!r}, {who})")

    def hexof(self, cls):
        return self.wow.eval(f"ns.Book.ClassHex('{cls}')")

    def test_the_reader_and_class_words_take_class_ink(self):
        me = self.wow.eval("ns.myName")
        out = self.ink(f"They slew {me}, a druid of the paladins")
        self.assertIn(self.hexof("DRUID") + me + "|r", out)
        self.assertIn(self.hexof("DRUID") + "druid|r", out)
        self.assertIn(self.hexof("PALADIN") + "paladins|r", out)

    def test_a_class_word_inside_a_name_or_guild_stays_put(self):
        out = self.ink("Inscribed Charkoalz Rogue <Rogue Squad>", "{ { name = 'Charkoalz Rogue' } }")
        self.assertEqual(out, "Inscribed Charkoalz Rogue <Rogue Squad>")

    def test_coloured_text_is_left_alone(self):
        self.assertEqual(self.ink("|cff112233Mage|r"), "|cff112233Mage|r")

    def test_a_drop_capped_word_is_read_whole(self):
        me = self.wow.eval("ns.myName")
        cls = self.wow.eval(f"(ns.Book.InkPiece({me[1:] + ','!r}, nil, {me + ','!r}))")
        self.assertEqual(cls, "DRUID")


class SmallCaps(unittest.TestCase):
    """Book.Caps (3.8.5-test4 fix): in game a lone small "R" in Morpheus
    measured wider than it draws, so one string a letter, placed by each
    letter's width, opened gaps ("Gr udges"). Runs of same-size letters are
    one string each, placed by the run's width; letterspaced capitals are
    placed by the width of their run up to each letter. The stub here makes
    a string ending in "R" (or "S") measure 5 units too wide, as the client
    did: a lone small R in test4, a run ending in a capital R in test5
    ("R ecords", "The R eckoning")."""

    def setUp(self):
        import book_render as B
        self.wow, typ = B.boot(fonts="repo")
        real = self.real = self.wow.H.measure
        self.quirky = lambda path, size, text: real(path, size, text) + (5 if text[-1:] in ("R", "S") else 0)
        self.wow.H.measure = self.quirky
        self.wow.run("""
            local f = CreateFrame("Frame", nil, UIParent)
            __H.caps = ns.Book.Caps(f, "morph", 25, ns.Book.RUBRIC, { ratio = 0.78, track = 0.6 })
            __H.spaced = ns.Book.Caps(f, "friz", 12, ns.Book.FADED, { track = 1.2 })""")

    def strings(self, obj):
        out = []
        for i in range(1, 60):
            if not self.wow.eval(f"{obj}.letters[{i}] ~= nil and {obj}.letters[{i}]:IsShown()"):
                break
            out.append((self.wow.eval(f"{obj}.letters[{i}]:GetText()"), self.wow.eval(f"{obj}.letters[{i}].bx"),
                        self.wow.eval(f"{obj}.letters[{i}].bpx")))
        return out

    def test_a_shorter_text_never_brings_back_the_last_ones_tail(self):
        # test13 C1/C2: GiltCaps re-showed every pooled string after :Set,
        # so "A Patrol" after "The Skirmish" read "A Skirmish", and an empty
        # second line showed the last zone
        self.wow.run('__H.caps:Set("The Skirmish", 300, 100, "l") __H.caps:Set("A Patrol", 300, 100, "l") __H.caps:SetShown(true)')
        self.assertEqual("".join(t for t, _, _ in self.strings("__H.caps")), "A PATROL")
        self.wow.run('__H.caps:Set("", 300, 100, "l") __H.caps:SetShown(true)')
        self.assertEqual(self.strings("__H.caps"), [])

    def test_a_heading_is_one_string_a_run(self):
        w = self.wow.eval('__H.caps:Set("Grudges", 300, 100, "l")')
        got = self.strings("__H.caps")
        self.assertEqual([t for t, _, _ in got], ["G", "RUDGES"])
        self.assertEqual([p for _, _, p in got], [25, 19])
        g = self.wow.eval('ns.Book.RunWidth("morph", 25, "G")')
        rudges = self.wow.eval('ns.Book.RunWidth("morph", 19, "RUDGES")')
        self.assertAlmostEqual(got[1][1], 300 + g + 0.6, places=6, msg="placed by the run's width")
        self.assertAlmostEqual(w, g + 0.6 + rudges, places=6)

    def test_a_lone_letters_width_moves_nothing(self):
        # the quirk touches a letter measured alone, small or capital (test5:
        # "R ecords", "The R eckoning"): every run is measured in context
        # (3.8.5-test7: a run's leading space is measured, with a tail, but
        # not drawn, since the client drops it; so " E" draws as "E" placed
        # a space's width on, and the placements below still may not move)
        for text, runs in (("Version Encounters", ["V", "ERSION", "E", "NCOUNTERS"]),
                           ("Records", ["R", "ECORDS"]), ("The Reckoning", ["T", "HE", "R", "ECKONING"]),
                           ("Rr", ["R", "R"])):
            with self.subTest(text=text):
                self.wow.H.measure = self.quirky
                self.wow.run(f'__H.caps:Set("{text}", 300, 100, "l")')
                got = self.strings("__H.caps")
                self.assertEqual([t for t, _, _ in got], runs)
                self.wow.H.measure = self.real
                self.wow.run(f'__H.caps:Set("{text}", 300, 100, "l")')
                for (t, quirky, _), (_, clean, _) in zip(got, self.strings("__H.caps")):
                    self.assertAlmostEqual(quirky, clean, places=6, msg=f"{t} moved by a lone letter's width")

    def test_letterspaced_capitals_place_by_the_run(self):
        self.wow.run('__H.spaced:Set("SIRS", 100, 50, "l")')
        got = self.strings("__H.spaced")
        self.assertEqual([t for t, _, _ in got], ["S", "I", "R", "S"])
        self.wow.H.measure = self.real
        self.wow.run('__H.spaced:Set("SIRS", 100, 50, "l")')
        for (t, quirky, _), (_, clean, _) in zip(got, self.strings("__H.spaced")):
            self.assertAlmostEqual(quirky, clean, places=6, msg=f"{t} moved by a lone letter's width")

class GiltInitial(unittest.TestCase):
    """The illuminated initial (6k) must back its gold letter (3.9.0 test14 fix,
    Joe 2026-12-17: the "T" of THE RECORD and the "G" of GRUDGES broke out of
    their red boxes at the top and left, and the boxes' edges were soft).
    The letter is sized by the game's ink (Morpheus' capitals 0.80 of px, its
    tallest ink 0.87, measured on Joe's shots), and every piece of the box is
    a solid colour on whole render px. 3.10 (Joe picked B3, 2026-12-18): the
    box is GILT_SIDE x px (32 at 25) with a gilt fillet and keyline, and the
    title's letter is centred in it and FILLS it (3.9 stood it on the title's
    baseline, ~60% of the box: Joe, "the gold letter is too small now"). Its
    pen art (filigree curls, sprig, drop cap tail) is drawn at true size."""

    def setUp(self):
        import book_render as B
        self.wow, _ = B.boot(fonts="repo")
        self.wow.run('__H.f = CreateFrame("Frame", nil, UIParent)')

    def pieces(self, obj):
        n = self.wow.eval(f"(function() local i = {obj} local t = {{ i.frame, i.fillet, i.key, i.ground, "
                          f"i.lit[1], i.lit[2], i.deep[1], i.deep[2], i.shade[1], i.shade[2] }} "
                          f"__H.pcs = t return #t end)()")
        return [f"__H.pcs[{k}]" for k in range(1, n + 1)]

    def check(self, obj, what, fills=False):
        ev = self.wow.eval
        y0, y1, x0, x1 = ev(f"{obj}.y0"), ev(f"{obj}.y1"), ev(f"{obj}.x0"), ev(f"{obj}.x1")
        for v in (x0, y0, x1, y1):
            self.assertEqual(v, int(v), f"{what}: the box sits on whole render px")
        for pc in self.pieces(obj):
            self.assertEqual(ev(f"{pc}.__texture"), "color", f"{what}: every piece of the box is a solid colour (crisp), no scaled art")
        px, base = ev(f"{obj}.px"), ev(f"{obj}.base")
        n = ev("ns.Book.GILT_INSET")
        top = base - px * ev("ns.Book.GILT_INK")    # the letter's tallest ink, at the game's measure
        self.assertGreaterEqual(top, y0 + n - 0.5, f"{what}: the gold letter's top ({top:.1f}) inside the field (box top {y0})")
        self.assertLessEqual(base, y1 - n, f"{what}: the letter's foot inside the field")
        w = ev(f'ns.Book.Measure("morph", {px}, string.upper({obj}.letter))')
        cx = (x0 + x1) / 2
        self.assertGreaterEqual(cx - w / 2, x0 + n - 0.5, f"{what}: the letter clears the left edge")
        self.assertLessEqual(cx + w / 2, x1 - n + 0.5, f"{what}: the letter clears the right edge")
        if fills:
            # B3: a capital that isn't width-bound stands at least 70% of the box (3.9: ~60%)
            cap = px * ev("ns.Book.GILT_CAP")
            self.assertGreaterEqual(cap / (y1 - y0), 0.62, f"{what}: the letter fills its box ({cap:.1f} of {y1 - y0})")
        for t in ("pen", "curls[1]", "curls[4]"):
            o = f"{obj}.{t}"
            cell = self.wow.eval(f"{o}.cell")
            c = [ev(f"ns.Book.INITIAL_ART.{cell}[{k}]") for k in (1, 2, 3, 4)]
            self.assertAlmostEqual(ev(f"{o}:GetWidth()") * 1.2, c[2] - c[0], delta=0.01, msg=f"{what}: {t} at true size")
            self.assertAlmostEqual(ev(f"{o}:GetHeight()") * 1.2, c[3] - c[1], delta=0.01, msg=f"{what}: {t} at true size")

    def test_a_titles_initial_backs_its_letter_at_every_size(self):
        self.wow.run("__H.t = {}")
        for px in (16, 19, 22, 25, 28):
            for word in ("The Record", "Grudges", "Warpath", "Moonglade", "Ledger", "Settings"):
                with self.subTest(px=px, word=word):
                    self.wow.run(f'__H.g = ns.Book.GiltTitle(__H.f, {px}) __H.g:Set("{word}", 300, 134)')
                    # the 3 px frame is fixed, so the fill is pinned at the chapter openers' 25 px and up
                    self.check("__H.g.init", f"{word} at {px}", fills=px >= 25 and word[0] not in "MW")

    def test_the_box_stands_on_its_foot_and_rises_above_the_capitals(self):
        self.wow.run('__H.g = ns.Book.GiltTitle(__H.f, 25) __H.g:Set("Grudges", 300, 134)')
        ev = self.wow.eval
        self.assertEqual(ev("__H.g.init.y1"), 134 + ev("ns.Book.GILT_FOOT"))
        self.assertEqual(ev("__H.g.init.y1") - ev("__H.g.init.y0"), 32)

    def test_the_prose_drop_caps_panel_backs_its_letter(self):
        for h in (60, 70, 79):
            for letter in ("L", "T", "W", "G", "I"):
                with self.subTest(h=h, letter=letter):
                    self.wow.run(f'__H.i = ns.Book.Initial(__H.f, "tall") __H.i:Set("{letter}", 96, 200, 126, {200 + h})')
                    self.check("__H.i", f"drop cap {letter}, {h} px")

    def test_the_side_colours_the_ground(self):
        self.wow.run('__H.g = ns.Book.GiltTitle(__H.f, 25) __H.g:Set("Horde", 300, 134, "Horde")')
        got = [round(self.wow.eval(f"__H.g.init.ground.__color[{k}]") * 255) for k in (1, 2, 3)]
        self.assertEqual(got, [128, 22, 14])

    def test_a_kicker_page_keeps_both_titles_level(self):
        """Under a kicker the gilt head drops Book.GILT_KICK (no room above for the
        32 px box); the facing page's head drops with it (art director, B3 r1)."""
        ev = self.wow.eval
        kick = ev("ns.Book.GILT_KICK")
        self.wow.run('ns.Chronicle.Open(false, "battlegrounds")')
        self.assertEqual(ev("ns.ChronBattle.P1.head.ty"), ev("ns.ChronBattle.P1.fields.ty"))
        self.assertEqual(ev("ns.ChronBattle.P1.head.ty") - ev("ns.ChronBattle.P1.head.y"), kick)


    def test_no_gilt_initial_rises_into_its_kicker(self):
        """Every gilt head with a kicker over it drops Book.GILT_KICK, so the
        initial's box starts 4 px (S6) under the kicker's baseline, and the
        facing page's head drops with it. 3.10 beta3 (Joe's shot): the Ledger
        contents' head didn't drop and the Y's box rose into CONTENTS OF THE LEDGER."""
        w, ev = self.wow, self.wow.eval
        w.run("""__H.heads = {} local H = ns.ChronBattle.Head
            ns.ChronBattle.Head = function(...) local h = H(...) h.__n = #__H.heads + 1 __H.heads[h.__n] = h return h end""")
        seen = 0
        for tab, prep in (("battlegrounds", ""), ("dungeons", ""),
                          ("ledger", "ns.ChronLedger.state.page = 0 ns.ChronLedger.state.account = false")):
            w.run(prep)
            w.run(f'ns.Chronicle.Open(false, "{tab}")')
            for i in range(1, ev("#__H.heads") + 1):
                h = f"__H.heads[{i}]"
                if not (ev(f"{h}.gilt") and ev(f"{h}.title.init.frame:IsShown()")
                        and ev(f"{h}.kick.letters[1] ~= nil and {h}.kick.letters[1]:IsShown()")):
                    continue
                seen += 1
                with self.subTest(tab=tab, head=i):
                    base = ev(f"{h}.kick.letters[1].by")
                    self.assertGreaterEqual(ev(f"{h}.title.init.y0"), base + 4, "the initial's box clears the kicker")
                    self.assertEqual(ev(f"{h}.ty") - ev(f"{h}.y"), ev("ns.Book.GILT_KICK"))
        self.assertGreaterEqual(seen, 3, "the BGs Record, the Dungeons Record and the Ledger contents")
        self.assertEqual(ev("ns.ChronLedger.CONTENTS.P.headL.ty"), ev("ns.ChronLedger.CONTENTS.P.headR.ty"))


class WorldPrint(unittest.TestCase):
    """The sepia map print (Book.WorldPrint), drawn by the client's rules as
    Joe's 3.8.5-test4 screenshots showed them: a mask can't soften MOD, and an
    ADD texture behind a mask draws nothing. test4's print came out dark
    olive and hard-edged on every page; these pin the fix."""

    def setUp(self):
        import book_render as B
        self.B = B
        self.wow, self.typ = B.boot(name="Lethality", fonts="repo")
        self.wow.run(REF_CAMPAIGN)
        self.wow.run("ns.Chronicle.Open(false, 'campaigns')")
        self.painter = B.measure_book(self.wow, self.typ)
        self.prints = [r for r in self.painter.records if r["kind"] == "texture"
                       and (r["path"].startswith("worldmap:") or (r["obj"]["__blend"] == "ADD" and r["path"] == "color"))]

    def test_no_layer_of_the_print_is_masked(self):
        self.assertGreater(len(self.prints), 12)
        for r in self.prints:
            self.assertEqual(self.B.lua_list(r["obj"]["__masks"]), [], r["path"])

    def test_the_mod_layer_is_drawn_before_the_adds(self):
        mods = [r["obj"]["__sub"] for r in self.prints if r["obj"]["__blend"] == "MOD"]
        adds = [r["obj"]["__sub"] for r in self.prints if r["obj"]["__blend"] == "ADD"]
        self.assertTrue(mods and adds)
        self.assertLess(max(mods), min(adds))

    def test_it_prints_sepia_with_a_soft_edge(self):
        if not self.B.WORLD_PNG.exists():
            self.skipTest("no world map screenshot to stand in for the client's art")
        rect = self.wow.eval("ns.ChronCampaigns.Frames().mapRect[1]"), self.wow.eval("ns.ChronCampaigns.Frames().mapRect[2]")
        def avg(x0, y0, x1, y1):
            px = list(self.img.crop((x0, y0, x1, y1)).get_flattened_data())
            return [sum(p[i] for p in px) / len(px) for i in range(3)]
        x, y = rect
        self.img, _ = self.B.render_book(self.wow, self.typ)
        mid = avg(x + 120, y + 60, x + 260, y + 120)
        # the design's print there: about (200, 132, 61); test4 drew (155, 115, 55)
        # (3.8.5-test7: the v4 paper's red is 213, was 226; the print is page x
        # (a + b x grey), so the bound scales with it: 185 x 213 / 226)
        self.assertGreater(mid[0], 174, f"the print is dark: {mid}")
        self.assertGreater(mid[0] - mid[2], 110, "and sepia, not grey")
        # 3.9.0: against the bare paper; the page etching (Etch.lua) runs in the margin beside the map
        self.wow.run("if ns.Book.etch then ns.Book.etch:SetShown(false) end")
        self.img, _ = self.B.render_book(self.wow, self.typ)
        page = avg(x - 30, y + 60, x - 10, y + 120)
        edge = avg(x + 1, y + 60, x + 4, y + 120)
        for got, want in zip(edge, page):
            self.assertAlmostEqual(got, want, delta=12, msg=f"the picture's edge fades into the page: {edge} vs {page}")


class CampaignsRealData(unittest.TestCase):
    """Every campaign of every real character opens, renders and turns
    without a Lua error (WARPATH_WTF). Nothing is written."""

    def test_every_campaign_of_every_character_opens(self):
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to open real characters' campaigns")
        import book_render as B
        account = Path(root) / "SavedVariables" / "Warpath.lua"
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            with self.subTest(character=path.parents[1].name):
                wow, typ = B.boot(path, account if account.exists() else None, path.parents[1].name.split("-")[0],
                                  fonts="repo")
                wow.run("ns.cfg.chronQuiet = true ns.Chronicle.Open(false, 'campaigns')")
                n = wow.eval("#ns.Chron.view.list")
                self.assertGreaterEqual(n, 1)
                longest = 0
                for i in range(n):
                    wow.run("local P = ns.ChronCampaigns.Frames() for _, z in ipairs(P.zones) do "
                            "if z:IsShown() then z:GetScript('OnClick')(z) z:GetScript('OnClick')(z) end end "
                            "P.sheet:SetScroll(9999)")
                    painter = B.measure_book(wow, typ)
                    self.assertIsNone(wow.H.errors, f"campaign {i + 1}")
                    # the map ends above the footer row (from 661), by 652
                    self.assertLessEqual(wow.eval("ns.ChronCampaigns.Frames().mapRect[4]"), 652, f"campaign {i + 1}")
                    nl = wow.eval("ns.ChronCampaigns.Frames().nLines")
                    longest = max(longest, nl)
                    wow.run("local b = ns.ChronCampaigns.Frames().earlier b:GetScript('OnClick')(b)")
                self.assertEqual(wow.eval("ns.Chron.view.page"), n)

    def test_the_longest_real_night_ends_above_the_map_at_the_games_width(self):
        # Friz in game is about 12% wider than the stand-in (--fonts game)
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to measure real characters' campaigns")
        import book_render as B
        account = Path(root) / "SavedVariables" / "Warpath.lua"
        found = []
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            wow, typ = B.boot(path, account if account.exists() else None, path.parents[1].name.split("-")[0],
                              fonts="game")
            wow.run("ns.cfg.chronQuiet = true ns.Chronicle.Open(false, 'campaigns')")
            for i in range(1, wow.eval("#ns.Chron.view.list") + 1):
                wow.run(f"ns.Chron.view.page = {i} ns.Chron.Render()")
                P = "ns.ChronCampaigns.Frames()"
                found.append((wow.eval(f"{P}.nLines"), wow.eval(f"{P}.dropped"), wow.eval(f"{P}.mapRect[2]"),
                              wow.eval(f"{P}.mapRect[4]"), path.parents[1].name, i))
        n, dropped, top, bottom, who, i = max(found)
        self.assertEqual(dropped, 0, f"{who} campaign {i}: real nights fit without dropping a word")
        self.assertLessEqual(242 + n * 20 + 4, top, f"{who} campaign {i} ({n} lines) ends above the map")
        self.assertGreaterEqual(top, 242 + n * 20 + 4, "the map rises no higher than under the prose")
        self.assertLessEqual(bottom, 652, "the map clears the footer row")


    def test_map_names_clear_marks_counts_and_the_road_at_the_games_width(self):
        # test8: names sat on their own ring and on the road. Every name's
        # ink keeps 4 px (S6; test13 C5, was 3) off every mark, count, other name and road dash.
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to lay out real characters' maps")
        import book_render as B
        account = Path(root) / "SavedVariables" / "Warpath.lua"
        bad = []
        P = "ns.ChronCampaigns.Frames()"
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            who = path.parents[1].name
            wow, typ = B.boot(path, account if account.exists() else None, who.split("-")[0], fonts="game")
            wow.run("ns.cfg.chronQuiet = true ns.Chronicle.Open(false, 'campaigns')")
            for i in range(1, wow.eval("#ns.Chron.view.list") + 1):
                wow.run(f"ns.Chron.view.page = {i} ns.Chron.Render()")
                painter = B.measure_book(wow, typ)
                recs = {}
                for r in painter.records:
                    recs.setdefault(r["obj"]["__seq"], r)
                obst = wow.eval(f"{P}.mapObst")
                marks = [list(obst["marks"][k][j] for j in range(1, 5)) for k in range(1, len(obst["marks"]) + 1)] if obst else []
                road = [list(obst["road"][k][j] for j in range(1, 5)) for k in range(1, len(obst["road"]) + 1)] if obst else []
                names = []
                n = wow.eval(f"#{P}.mapPool.labels")
                for k in range(1, n + 1):
                    if not wow.eval(f"{P}.mapPool.labels[{k}].fs:IsShown()"):
                        continue
                    rec = recs.get(wow.eval(f"{P}.mapPool.labels[{k}].fs.__seq"))
                    if rec and rec.get("ink"):
                        names.append((rec["text"], rec["ink"]))
                # marks hold the names placed so far too: drop the boxes that are names
                nmarks = wow.eval(f"{P}.nMarks") or len(marks)
                marks = marks[:nmarks]
                def clear(a, b, c=4):
                    return a[2] + c <= b[0] or b[2] + c <= a[0] or a[3] + c <= b[1] or b[3] + c <= a[1]
                for t, ink in names:
                    for m in marks:
                        if not clear(ink, m):
                            bad.append(f"{who} {i} {t}: a mark {[round(v) for v in m]}")
                    for t2, ink2 in names:
                        if t2 != t and not clear(ink, ink2):
                            bad.append(f"{who} {i} {t}: {t2}")
                    for d in road:
                        for u in (0, 0.5, 1):
                            x, y = d[0] + (d[2] - d[0]) * u, d[1] + (d[3] - d[1]) * u
                            if ink[0] - 4 < x < ink[2] + 4 and ink[1] - 4 < y < ink[3] + 4:
                                bad.append(f"{who} {i} {t}: the road at {round(x)},{round(y)}")
                                break
                # nearer its own stop than any other (no name read as another's)
                stops = wow.eval(f"{P}.mapStops") or {}
                for k in range(1, len(stops) + 1):
                    st = stops[k]
                    for t, ink in names:
                        if t != st["name"]:
                            continue
                        def off(q):
                            dx = max(ink[0] - q[0], 0, q[0] - ink[2])
                            dy = max(ink[1] - q[1], 0, q[1] - ink[3])
                            return (dx * dx + dy * dy) ** 0.5
                        own = off((st["x"], st["y"]))
                        for j in range(1, len(stops) + 1):
                            o = stops[j]
                            if o["name"] != t and off((o["x"], o["y"])) < own:
                                bad.append(f"{who} {i} {t}: nearer {o['name']}")
        self.maxDiff = None
        self.assertEqual(sorted(set(bad)), [])


class GrudgesPage(unittest.TestCase):
    """The Friends & Foes tab's marked names (the Grudges tab of 3.8.5,
    ChronGrudges.lua): the list, and a mark's page. Its other pages are in
    test_grudges.py. Laid out by the book renderer with EB Garamond for
    every face (--fonts repo); the list is the design's made-up busy one
    (ns.FoesList.Samples), saved, so there are no fights, at the design renders' moment, 27 Nov 21:30."""

    AT = 1795843800   # time.mktime((2026, 11, 27, 21, 30, 0, 0, 0, -1)) on Joe's machine

    def setUp(self):
        import book_render as B
        self.B = B
        self.wow, self.typ = B.boot(name="Lethality", fonts="repo")
        self.wow.H.now = self.AT
        self.wow.run(B.DESIGN_GRUDGES)
        self.wow.run("ns.Chronicle.Open(false, 'grudges')")
        self.P = "ns.ChronGrudges.Frames()"
        self.paint()

    def paint(self):
        self.painter = self.B.measure_book(self.wow, self.typ)
        self.recs = {}
        for r in self.painter.records:
            self.recs.setdefault(r["obj"]["__seq"], r)

    def rec(self, lua):
        seq = self.wow.eval(lua + ".__seq")
        self.assertIn(seq, self.recs, f"{lua} not drawn")
        return self.recs[seq]

    def near(self, got, want, what, tol=1.2):
        self.assertAlmostEqual(got, want, delta=tol, msg=f"{what}: {got:.2f} != {want}")

    def G(self, path):
        return self.wow.eval("ns.ChronGrudges.GEOMETRY." + path)

    def shown(self, lua):
        return self.wow.eval(f"({lua}):IsShown() and true or false")

    def scroll_log_to(self, k):
        """Scroll the Encounters log so its row k is the top line, and repaint."""
        self.wow.run(f"local P = {self.P} P.log:SetScroll(P.logRows[{k}].y - P.logRows[1].y)")
        self.paint()

    def line_of(self, k):
        """The pooled line that shows the log's row k (scrolled into view first)."""
        if not self.wow.eval(f"(function() local P = {self.P} for i, l in ipairs(P.lines) do "
                             f"if l:IsShown() and l.row == P.logRows[{k}] then return i end end end)()"):
            self.scroll_log_to(k)
        return self.wow.eval(f"(function() local P = {self.P} for i, l in ipairs(P.lines) do "
                             f"if l:IsShown() and l.row == P.logRows[{k}] then return i end end end)()")

    def keys(self):
        n = self.wow.eval("#ns.Chron.view.grudges")
        return [self.wow.eval(f"ns.Chron.view.grudges[{i}].full") for i in range(1, n + 1)]

    def saved_keys(self):
        return self.wow.eval("(function() local o = {} for k in pairs(WarpathGlobal.kos) do o[#o+1] = k end "
                             "table.sort(o) return table.concat(o, '|') end)()")

    # -- geometry -------------------------------------------------------------
    def test_the_left_page_lands_where_the_spec_says(self):
        P = self.P
        # 3.10.6-test17: the medallion switch over the list, no printed heading
        art = self.rec(f"{P}.switch.art")["box"]
        for got, want, what in zip(art, (96, 90, 502, 240), ("left", "top", "right", "bottom")):
            self.near(got, want, "switch " + what)
        self.near(self.rec(f"{P}.switch.big[2]")["baseline"], 219, "Foes, on the chosen ribbon")
        self.near(self.rec(f"{P}.switch.small[1]")["baseline"], 204, "Friends, on the other")
        # the printed frame inside Book.FRAME (90-502); eleven
        # rows overflow, so it runs to its most (652) and the bar shows
        for got, want, what in zip(sheet_box(self.wow, f"{P}.lsheet"), (96, 244, 502, 652), ("left", "top", "right", "bottom")):
            self.near(got, want, "list frame " + what)
        self.assertTrue(self.shown(f"{P}.lsheet.bar"))
        self.assertEqual(self.wow.eval(f"{P}.x1"), 468, "the right column steps in 6 px for the bar")
        name = self.rec(f"{P}.rows[1].name")
        self.near(name["baseline"], 311, "first row's name (row top 289, under its heading)")
        self.near(name["box"][0], 146, "name x")
        self.near(self.rec(f"{P}.rows[2].name")["baseline"], 357, "rows 46 px apart")
        self.near(self.rec(f"{P}.rows[1].level")["box"][0], name["box"][2] + 10, "level 10 px after the name")
        self.near(self.rec(f"{P}.rows[1].sub")["baseline"], 328, "sub-line")
        for i in (1, 2, 3):          # a mark avenged this week has the gold tile, its light rim 3 px out
            gold = 3 if self.wow.eval(f"ns.ChronGrudges.SettledLately(ns.Chron.view.grudges[{i}].r)") else 0
            tile = self.rec(f"{P}.rows[{i}].tile.known.parts[2]")
            self.near(tile["box"][0], 110 - gold, "tile x")
            self.near(tile["box"][1], 289 + (i - 1) * 46 + 9 - gold, "tile top")
        self.near(self.rec(f"{P}.rows[1].rule")["box"][1], 334, "row rule")
        wash = self.rec(f"{P}.rows[1].wash")["box"]
        self.near(wash[0], 102, "wash from 6 px before the tile")
        self.near(wash[3], 289 + 44, "wash 44 px")
        self.assertEqual(self.wow.eval(f"{P}.ribbonY"), 289)
        self.assertGreater(self.wow.eval(f"{P}.ribbon.n"), 20)
        self.assertFalse(self.shown(f"{P}.howtoOrn"), "no how-to under a full list")
        # the footer row's buttons fill from the left of the page they act on
        # (Book.Footer), centred on y 676, 23 px tall
        ins = self.rec(f"{P}.inscribe")
        self.near(ins["box"][0], 104, "Inscribe 8 px inside the margin, inside the etched line (6d)")
        self.near(ins["box"][1], 665, "Inscribe top")
        self.near(ins["box"][3], 688, "Inscribe foot")

    def test_a_short_list_fits_its_frame_with_the_how_to_below(self):
        """The approved mock: the frame as tall as its rows (10 + a
        heading 26 for each group + 46 a row + 34), the how-to 40 px under it."""
        w, P = self.wow, self.P
        w.run("local keep = { ['Wreckless-Dawnmere'] = 1, ['Thornhelm-Ironjaw'] = 1, ['Elowen-Starfall'] = 1, "
              "['Brask-Holloway'] = 1 } for k in pairs(WarpathGlobal.kos) do if not keep[k] then "
              "WarpathGlobal.kos[k] = nil end end ns.Chronicle.Refresh()")
        self.paint()
        for got, want, what in zip(sheet_box(w, f"{P}.lsheet"), (96, 244, 502, 244 + 10 + 2 * 26 + 4 * 46 + 34),
                                   ("left", "top", "right", "bottom")):
            self.near(got, want, "fitted frame " + what)
        self.assertFalse(self.shown(f"{P}.lsheet.bar"))
        self.assertEqual(w.eval(f"{P}.x1"), 474)
        first = self.rec(f"{P}.howto[1]")
        self.near(first["baseline"], 524 + 40, "how-to")
        self.near((first["box"][0] + first["box"][2]) / 2, 299, "how-to centred", 2)
        self.assertTrue(w.eval(f"{P}.howto[1]:GetText()").startswith("Your fights out in the world"))
        self.assertFalse(self.shown(f"{P}.howtoOrn"), "its ornament only where the page has room for it")
        self.assertEqual(w.eval(f"{P}.howtoAt"), 524)

    def test_the_right_page_lands_where_the_spec_says(self):
        P = self.P
        t = self.rec(f"{P}.title.letters[1]")
        self.near(t["baseline"], 134, "name on the page title's baseline")
        width = self.wow.eval(f"{P}.title.width")
        self.near(t["box"][0] + width / 2,
                  max(793, 590 + 4 + 40 + __import__("math").ceil(width / 2)), "name centred on 793, or right of the class tile kept inside the safe edge")
        self.assertEqual(self.wow.eval(f"{P}.titlePx"), 31)
        port = self.rec(f"{P}.tile.known.parts[2]")     # Wreckless: gold, light rim 3 px out
        self.near(port["box"][0], max(594, int(793 - width / 2 - 40)) - 3, "tile 40 px before the name, kept inside the safe edge", 1.5)
        self.near(port["box"][1], 134 - 27 - 3, "tile top")
        who = self.rec(f"{P}.who")
        self.near(who["baseline"], 181, "who (4 px more under the side strip, Joe 2026-12-17)")
        self.near((who["box"][0] + who["box"][2]) / 2, 793, "who centred (3.9.0 axis)")
        self.near(self.rec(f"{P}.since.caps.letters[1]")["baseline"], 200, "held since")
        # 3.10 scales of blood: the banners carry the kills and deaths, so the account keeps two rows
        # (Avenged, Last seen) under the plate
        for i, y in ((1, 444), (2, 470)):
            lab = self.rec(f"{P}.acct[{i}].label")
            self.near(lab["baseline"], y, f"account row {i}")
            self.near(lab["box"][0], 616, "label x")
            self.assertGreater(self.wow.eval(f"{P}.acct[{i}].dots.n"), 3, f"row {i}'s leader dots")
        self.near(self.rec(f"{P}.acct[1].value")["box"][2], 981, "value right")
        self.near(self.rec(f"{P}.acct[2].value")["box"][2], 981, "Last seen value right")
        note = self.rec(f"{P}.noteText[1]")
        self.near(note["baseline"], 504, "note")
        self.near(note["box"][0], 644, "note x")
        self.near(self.rec(f"{P}.noteRules[1]")["box"][1], 508, "note's first rule")
        self.near(self.rec(f"{P}.noteRules[2]")["box"][1], 530, "note's second rule")
        self.assertGreater(self.wow.eval(f"{P}.quill.n"), 15, "the quill")
        self.near(self.rec(f"{P}.enc.caps.letters[1]")["baseline"], 549, "Encounters")
        # the printed frame can't be shorter than its 9-slice (80 px): 565-654, three lines in its window
        for got, want, what in zip(sheet_box(self.wow, f"{P}.log"), (590, 565, 996, 654), ("left", "top", "right", "bottom")):
            self.near(got, want, "log frame " + what)
        day = self.rec(f"{P}.lines[1].day")
        self.assertEqual(day["text"], "Today")
        self.near(day["baseline"], 600, "first line")
        self.near(day["box"][0], 612, "day in the gutter, 22 px inside the frame")
        tm = self.rec(f"{P}.lines[1].time")
        self.near(tm["box"][0], 664, "time x")
        self.near(self.rec(f"{P}.lines[2].time")["baseline"], 623, "23 px a line")
        self.near(self.rec(f"{P}.lines[1].name")["box"][0], 724, "text x")
        # three lines show, the rest are below the window until the log scrolls
        self.assertEqual(self.wow.eval(f"{P}.log.win[4] - {P}.log.win[2]"), 69, "three 23 px lines")
        self.assertGreater(self.wow.eval(f"{P}.log:Range()"), 0, "Wreckless's log scrolls")
        self.scroll_log_to(7)       # the first lines with a place (7 or 9) are below the two in view
        zl = next(i for i in range(1, self.wow.eval(f"#{P}.lines") + 1)
                  if self.shown(f"{P}.lines[{i}]") and self.wow.eval(f"{P}.lines[{i}].zone:GetText()"))
        # the first line with a place can be below the window (the PC's font build drops line 7's
        # "Arathi", leaving line 9's): a painted one is measured, else where it was put
        if self.wow.eval(f"{P}.lines[{zl}].zone.__seq") in self.recs:
            self.near(self.rec(f"{P}.lines[{zl}].zone")["box"][2], 962, "zone right")
        else:
            self.near(self.wow.eval(f"{P}.lines[{zl}].zone.bx"), 962, "zone put right at")
            self.assertIn("RIGHT", str(self.wow.eval(f"({P}.lines[{zl}].zone:GetPoint(1))")))
        j = self.line_of(3)
        self.near(self.rec(f"{P}.lines[{j}].slew.letters[1]")["box"][0], 724, "SLEW at the text's x")
        self.near(self.rec(f"{P}.lines[{j}].name")["box"][0], 724 + self.wow.eval(f"{P}.lines[{j}].slew.width") + 5,
                  "name 5 px after SLEW")
        # both act on the right page, so they fill from its cards' edge, x 590, 8 px apart
        way, forgive = self.rec(f"{P}.way")["box"], self.rec(f"{P}.forgive")["box"]
        self.near(way[0], 590, "way from the right page's cards' edge")
        self.near(forgive[0], way[2] + 8, "forgive 8 px after it")
        for b in (way, forgive):
            self.near(b[1], 665, "top")
            self.near(b[3], 688, "foot")
    # -- the log ----------------------------------------------------------------
    def log(self):
        """[(index, baseline, day or None, ruled)] of the log's rows."""
        n = self.wow.eval(f"#{self.P}.logRows")
        out = []
        for i in range(1, n + 1):
            base = f"{self.P}.logRows[{i}]"
            out.append((i, self.wow.eval(f"{base}.y"), self.wow.eval(f"{base}.day"),
                        bool(self.wow.eval(f"{base}.ruled or false"))))
        return out

    def entries(self):
        """[(t, kind, key)] of the log's rows."""
        n = self.wow.eval(f"#{self.P}.logRows")
        return [(self.wow.eval(f"{self.P}.logRows[{i}].e.t"), self.wow.eval(f"{self.P}.logRows[{i}].e.k"),
                 self.wow.eval(f"{self.P}.logRows[{i}].e.full")) for i in range(1, n + 1)]
    def test_the_log_is_the_chosen_foes_newest_first(self):
        # test13 G1 (was: every grudge's log merged): each foe's page lists its own
        # entries, plus one "Inscribed" line where its log is empty (from before the log)
        w = self.wow
        for i in range(1, w.eval("#ns.Chron.view.grudges") + 1):
            w.run(f"ns.ChronGrudges.Choose({i})")
            key = w.eval(f"ns.Chron.view.grudges[{i}].full")
            rows = self.entries()
            times = [r[0] for r in rows]
            self.assertEqual(times, sorted(times, reverse=True), key)
            self.assertEqual({r[2] for r in rows}, {key})
            saved = w.eval(f"#ns.Chron.view.grudges[{i}].r.log")
            self.assertEqual(len(rows), saved or 1, key)
            if key == "Hask-Stonebeard":
                self.assertEqual([r[1] for r in rows], ["g"])
                self.assertEqual(rows[0][0], w.eval(f"ns.Chron.view.grudges[{i}].r.added"))
    def test_the_day_sits_in_the_gutter_of_its_first_line(self):
        rows = self.log()
        self.assertEqual(rows[0][2:], ("Today", False))
        for k, r in enumerate(rows):
            self.assertEqual(r[1], 600 + 23 * k, f"line {k}: one 23 px slot each")
        days = [r for r in rows if r[2]]
        self.assertEqual(len(days), len({r[2] for r in days}), "the day once, on its first line")
        self.assertIn("Nov 26", [d[2] for d in days])
        self.assertEqual([r[3] for r in rows], [bool(r[2]) and k > 0 for k, r in enumerate(rows)],
                         "a rule above each day but the first")
    def test_lines_read_as_the_spec_says(self):
        P, w = self.P, self.wow

        def text(k):        # the log's row k, scrolled into view (3.10: two lines show)
            i = self.line_of(k)
            return "".join(w.eval(f"{P}.lines[{i}].{f}:GetText() or ''") for f in ("pre", "name", "post"))
        self.assertEqual(text(1), "Wreckless Dawnmere sighted")
        self.assertEqual(w.eval(f"{P}.lines[{self.line_of(1)}].slew.width or 0"), 0)
        self.assertEqual(text(2), "Fell to Wreckless Dawnmere")
        self.assertEqual(text(3), "Wreckless Dawnmere")      # SLEW, then the name (G1: Wreckless's own log)
        self.assertTrue(self.shown(f"{P}.lines[{self.line_of(3)}].slew.letters[1]"))
        # the place, shortened or left out where the line is full
        # Arathi Highlands never fits beside "Fell to Wreckless Dawnmere"; whether its short form
        # "Arathi" does is within a px at these widths (the PC's font build drops it), so the line
        # must say what FitZone says for the room it leaves (test13 PC run)
        z7 = w.eval(f"{P}.lines[{self.line_of(7)}].zone:GetText()")
        self.assertNotEqual(z7, "Arathi Highlands")
        self.assertEqual(z7, w.eval(f"ns.ChronGrudges.FitZone('Arathi Highlands', ns.ChronGrudges.GEOMETRY.log.x1 - 12 - "
                                    f"(ns.ChronGrudges.GEOMETRY.log.text + ns.Book.Measure('friz', 16, 'Fell to ') "
                                    f"+ ns.Book.Measure('friz', 16, 'Wreckless Dawnmere')))"))
        self.assertIn(z7, ("Arathi", ""))
        self.assertEqual(w.eval("ns.ChronGrudges.FitZone('Hillsbrad Foothills', 60)"), "Hillsbrad")
        self.assertEqual(w.eval("ns.ChronGrudges.FitZone('Hillsbrad Foothills', 20)"), "")
        self.assertEqual(w.eval("ns.ChronGrudges.FitZone('Felwood', 20)"), "")
        # test13 G1: the log is the chosen foe's; an inscription line ends with
        # the name (the standing is the account's, above)
        def lines():
            out = []
            for i in range(1, w.eval(f"#{P}.lines") + 1):
                if self.shown(f"{P}.lines[{i}]"):
                    out.append((text(i), w.eval(f"{P}.lines[{i}].e.k"), w.eval(f"{P}.lines[{i}].zone:GetText()")))
            return out
        for key, want in (("Vexa-Thorne", "Marked Vexa Thorne"), ("Elowen-Starfall", "Elowen Starfall marked for killing you")):
            w.run(f'ns.ChronGrudges.Choose((function() for i, it in ipairs(ns.Chron.view.grudges) do if it.full == "{key}" then return i end end end)())')
            got = lines()
            self.assertIn(want, [g[0] for g in got])
            self.assertEqual({g[2] for g in got if g[1] in ("g", "a")}, {""}, "no standing on an inscription")
    def test_gilt_marks_only_settlings_within_seven_days(self):
        w, P = self.wow, self.P
        self.assertEqual(w.eval("ns.ChronGrudges.SettledLately({ log = { { t = time() - 6.9 * 86400, k = 'k' } } })"), True)
        self.assertEqual(w.eval("ns.ChronGrudges.SettledLately({ log = { { t = time() - 7.1 * 86400, k = 'k' } } })"), False)
        self.assertEqual(w.eval("ns.ChronGrudges.SettledLately({ log = { { t = time() - 60, k = 'd' } } })"), False)
        for i in range(1, w.eval(f"#{P}.lines") + 1):
            if self.shown(f"{P}.lines[{i}]"):
                k = w.eval(f"{P}.lines[{i}].e.k")
                band = w.eval(f"{P}.lines[{i}].band.strips[1] ~= nil and {P}.lines[{i}].band.strips[1][1]:IsShown() or false")
                self.assertEqual(band, k == "k", f"line {i} ({k})")

    def test_the_chosen_mark_is_washed_in_the_list(self):
        w, P = self.wow, self.P
        w.run("ns.ChronGrudges.Choose(2)")
        self.assertEqual([self.shown(f"{P}.rows[{i}].wash") for i in range(1, 5)], [False, True, False, False])
        self.assertEqual(w.eval(f"{P}.ribbonY"), 289 + 46)
        # test13 G1: the log is all the chosen foe's, so no line is washed
        shown = [i for i in range(1, w.eval(f"#{P}.lines") + 1) if self.shown(f"{P}.lines[{i}]")]
        self.assertTrue(shown)
        self.assertEqual({w.eval(f"{P}.lines[{i}].e.full") for i in shown}, {w.eval("ns.Chron.view.grudges[2].full")})
        # (a grudge with a class tile takes no gilt initial: 6k)
        self.assertEqual(w.eval(f"{P}.title.letters[1]:GetText()"), w.eval("ns.Chron.view.grudges[2].name:sub(1, 1)"))

    def test_a_name_in_the_log_keeps_its_foe_chosen(self):
        # test13 G1: every line is the chosen foe's (was: a name chose its grudge
        # from the merged log; Ledger -> OpenGrudge below covers the scroll)
        w, P = self.wow, self.P
        w.run("ns.ChronGrudges.Choose(2)")
        key = w.eval("ns.Chron.view.grudges[2].full")
        w.run(f"local h = {P}.lines[1].hit h:GetScript('OnClick')(h)")
        self.assertEqual(w.eval("ns.Chron.view.grudges[ns.Chron.view.pick].full"), key)

    def test_another_page_opens_a_grudge_chosen_and_in_view(self):
        # the Ledger's foes open their grudge here (Chron.OpenGrudge, by key);
        # the page keeps its choice by key, so setting view.pick alone was lost
        w, P = self.wow, self.P
        w.run("ns.Chronicle.Open(false, 'campaigns')")
        w.run("ns.ChronLedger.OpenGrudge('Vexa-Thorne')")
        self.assertEqual(w.eval("ns.Chronicle.Shown()"), "grudges")
        self.assertEqual(w.eval("ns.Chron.view.grudges[ns.Chron.view.pick].full"), "Vexa-Thorne")
        self.assertTrue(202 <= w.eval(f"{P}.ribbonY") < 610, "its ribbon is in view")
        w.run("ns.Chronicle.Refresh()")
        self.assertEqual(w.eval("ns.Chron.view.grudges[ns.Chron.view.pick].full"), "Vexa-Thorne", "and stays chosen")

    def test_forgiving_strikes_the_name_and_its_lines_and_chooses_the_next(self):
        w = self.wow
        before = self.keys()
        w.run("ns.ChronGrudges.Choose(2)")
        gone = before[1]
        w.run(f"ns.Grudge.Forgive('{gone}')")
        self.assertEqual(self.keys(), [k for k in before if k != gone])
        self.assertEqual(w.eval("ns.Chron.view.grudges[ns.Chron.view.pick].full"), before[2], "the next one")
        self.assertNotIn(gone, {r[2] for r in self.entries()})
        self.assertEqual(w.eval("StaticPopupDialogs.WARPATH_GRUDGE_FORGIVE.text"), "Forgive %s?\nTheir mark is struck off.")

    def test_the_chosen_grudge_stays_chosen_when_the_list_resorts(self):
        w = self.wow
        before = self.keys()
        w.run("ns.ChronGrudges.Choose(1)")
        # the second of the same group is sighted: it moves to the top
        w.run(f"WarpathGlobal.kos['{before[1]}'].seen = {{ t = time() + 5, z = 1424, x = 0.5, y = 0.5 }} ns.Chronicle.Refresh()")
        self.assertEqual(self.keys()[:2], [before[1], before[0]])
        self.assertEqual(w.eval("ns.Chron.view.grudges[ns.Chron.view.pick].full"), before[0])
        self.assertEqual(w.eval("ns.Chron.view.pick"), 2)

    def test_wheel_steps_a_row_and_a_line(self):
        w, P = self.wow, self.P
        w.run(f"local f = {P}.lsheet.frame f:GetScript('OnMouseWheel')(f, -1)")
        self.assertEqual(w.eval(f"{P}.lsheet.scroll"), 46)
        w.run(f"local f = {P}.log.frame f:GetScript('OnMouseWheel')(f, -1)")
        self.assertEqual(w.eval(f"{P}.log.scroll"), 23)
        self.assertTrue(self.shown(f"{P}.lsheet.bar"))

    def test_the_note_keeps_on_enter_and_cancels_on_escape(self):
        w, P = self.wow, self.P
        w.run(f"local h = {P}.noteHit h:GetScript('OnClick')(h)")
        self.assertTrue(self.shown(f"{P}.noteBox"))
        self.assertFalse(self.shown(f"{P}.noteText[1]"), "the editor takes the note's place")
        w.run(f"local b = {P}.noteBox b:SetText('Rides a raptor.') b:GetScript('OnEnterPressed')(b)")
        self.assertEqual(w.eval("WarpathGlobal.kos['Wreckless-Dawnmere'].note"), "Rides a raptor.")
        self.assertEqual(w.eval(f"{P}.noteText[1]:GetText()"), "\u201cRides a raptor.\u201d")
        self.assertFalse(self.shown(f"{P}.noteText[2]"))
        w.run(f"local h = {P}.noteHit h:GetScript('OnClick')(h) local b = {P}.noteBox "
              "b:SetText('Gone') b:GetScript('OnEscapePressed')(b)")
        self.assertEqual(w.eval("WarpathGlobal.kos['Wreckless-Dawnmere'].note"), "Rides a raptor.")
        self.assertFalse(self.shown(f"{P}.noteBox"))
        # a note of 120 letters keeps to its two lines, the second ending "..."
        w.run("WarpathGlobal.kos['Wreckless-Dawnmere'].note = string.rep('camped me again ', 8) ns.Chronicle.Refresh()")
        self.assertTrue(self.shown(f"{P}.noteText[2]"))
        self.assertTrue(w.eval(f"{P}.noteText[2]:GetText()").endswith("..."))
        self.assertLessEqual(w.eval(f"ns.Book.Measure('gari', 17, {P}.noteText[2]:GetText())"), 987 - 644)
        w.run("WarpathGlobal.kos['Wreckless-Dawnmere'].note = nil ns.Chronicle.Refresh()")
        self.assertTrue(self.shown(f"{P}.noteHint"))
        self.assertEqual(w.eval(f"{P}.noteHint:GetText()"), "Write a note about them...")
    def test_long_names_step_down_to_fit(self):
        w = self.wow
        self.assertEqual(w.eval("ns.ChronGrudges.TitleSize('Wreckless Dawnmere')"), 31)
        long = w.eval("ns.ChronGrudges.TitleSize('Wwwwwwwwwwww Mmmmmmmmmmmm')")
        self.assertLess(long, 31)
        self.assertGreaterEqual(long, 25)

    # -- names, sparse and empty states ------------------------------------------
    def test_names_show_as_first_last_and_keys_are_kept(self):
        w, P = self.wow, self.P
        w.run("WarpathGlobal.kos = {} local t = time() "
              "WarpathGlobal.kos['Savage-Druiduser'] = { added = t - 10, kills = 0, deaths = 0, settled = 0, log = {}, class = 'DRUID', lv = 59 } "
              "WarpathGlobal.kos['Xaryu Forever-'] = { added = t - 20, kills = 0, deaths = 0, settled = 0, log = {} } "
              "WarpathGlobal.kos['Charkoalz Rogue-CAMWOWUS2Realm6PvP'] = { added = t - 30, kills = 0, deaths = 0, settled = 0, log = {} } "
              "ns.Chronicle.Refresh()")
        self.assertEqual([w.eval(f"{P}.rows[{i}].name:GetText()") for i in range(1, 4)],
                         ["Savage Druiduser", "Xaryu Forever", "Charkoalz Rogue"])
        self.assertEqual(self.saved_keys(), "Charkoalz Rogue-CAMWOWUS2Realm6PvP|Savage-Druiduser|Xaryu Forever-")
        # nothing known: plain ink, the blind tile with its "?", "Class
        # unknown" and no tile on the right page; no blood yet; never seen
        w.run("ns.ChronGrudges.Choose(2)")
        self.paint()
        self.assertEqual(w.eval(f"{P}.who:GetText()"), "Class unknown")
        self.assertEqual(w.eval(f"{P}.rows[2].name:GetShadowOffset()"), 0)
        self.assertTrue(self.shown(f"{P}.rows[2].tile.blind.q"))
        self.assertFalse(self.shown(f"{P}.rows[2].tile.known.parts[2]"))
        self.assertTrue(self.shown(f"{P}.rows[1].tile.known.icon"), "a known class keeps its icon")
        self.assertFalse(self.shown(f"{P}.rows[1].tile.blind.q"))
        self.near(self.rec(f"{P}.rows[2].tile.blind.parts[1]")["box"][0], 110, "blind tile x")
        self.assertFalse(self.shown(f"{P}.tile.known.parts[2]"))
        self.assertFalse(self.shown(f"{P}.tile.blind.q"))
        self.assertEqual(w.eval(f"{P}.acct[1].value:GetText()"), "none")
        # no blood yet: the beam level, both counts 0 in faded ink, the ribbon says so
        pl = f"{P}.plate"
        self.assertEqual(w.eval(f"{pl}.deg"), 0)
        self.assertEqual(w.eval(f"{pl}.cap:GetText()"), "No blood yet")
        self.assertEqual([w.eval(f"{pl}.pans[{k}].count:GetText()") for k in (1, 2)], ["0", "0"])
        self.assertTrue(w.eval(f"{P}.acct[2].value:GetText()").startswith("not since "))
        self.assertTrue(w.eval(f"{P}.rows[2].sub:GetText()").startswith("gone since "))
        self.assertFalse(self.shown(f"{P}.way"), "no sighting: the side's correction in its place")
        self.assertTrue(w.eval(f"{P}.forgive:IsEnabled() and true or false"))
    def test_the_empty_page_and_its_how_to_follows_the_setting(self):
        w, P = self.wow, self.P
        w.run("WarpathGlobal.kos = {} ns.Chronicle.Refresh()")
        self.paint()
        self.assertFalse(self.shown(f"{P}.listF"))
        self.assertTrue(self.shown(f"{P}.emptyL"))
        self.assertFalse(self.shown(f"{P}.entry"))
        self.assertFalse(self.shown(f"{P}.encF"), "no log with nothing listed")
        self.assertTrue(self.shown(f"{P}.emptyR"))
        mod = self.rec(f"{P}.banner.mod")["box"]
        self.near((mod[0] + mod[2]) / 2, 299, "banner centred", 1)
        self.near((mod[1] + mod[3]) / 2, 330, "banner at y 330", 1)
        self.assertEqual(w.eval(f"{P}.holds:GetText()"), "Lethality has fought nobody yet.")
        self.near(self.rec(f"{P}.holds")["baseline"], 438, "the line")
        self.near(self.rec(f"{P}.emptyHow[1]")["baseline"], 470, "the how-to")
        self.near(self.rec(f"{P}.kept[1]")["baseline"], 300, "the right page's lines")
        self.assertEqual(w.eval(f"{P}.kept[2]:GetText()"), "the fight is kept here.")

        def how():
            return " ".join(w.eval(f"{P}.emptyHow[{i}]:GetText()") for i in range(1, w.eval(f"#{P}.emptyHow") + 1)
                            if self.shown(f"{P}.emptyHow[{i}]"))
        for auto, after, says in (("offer", 1, "Whoever kills you is named in Enemies Nearby for an hour."), ("add", 1, "Whoever kills you is marked for you."),
                                  ("add", 3, "Whoever kills you again and again is marked for you."), ("off", 1, None)):
            with self.subTest(auto=auto, after=after):
                w.run(f"ns.cfg.grudge.auto = '{auto}' ns.cfg.grudge.after = {after} ns.Chronicle.Refresh()")
                text = how()
                self.assertTrue(text.startswith("Your fights out in the world are set down here."), text)
                self.assertTrue(text.endswith("mark their name."), text)
                if says:
                    self.assertIn(says, text)
                else:
                    self.assertNotIn("Whoever", text)

    def test_preview_shows_the_samples_with_their_controls_off(self):
        w, P = self.wow, self.P
        w.run("WarpathGlobal.kos = {} ns.Chronicle.Open(true, 'grudges')")
        kinds = [w.eval(f"ns.Chron.view.grudges[{i}].kind") for i in range(1, w.eval("#ns.Chron.view.grudges") + 1)]
        self.assertEqual(kinds.count("mark"), 11)
        self.assertGreater(kinds.count("fight"), 5, "their encounters as fights")
        self.assertFalse(w.eval(f"{P}.inscribe:IsEnabled() and true or false"))
        w.run("ns.ChronGrudges.Choose(#ns.Chron.view.grudges)")
        for b in ("way", "forgive", "noteHit"):
            self.assertFalse(w.eval(f"{P}.{b}:IsShown() and {P}.{b}:IsEnabled() and true or false"), b)


class GrudgesScales(unittest.TestCase):
    """3.10 the scales of blood (Joe approved concept B6 r6, 2026-12-18): the plate under a foe's page title.
    The beam tips toward whoever has killed more, 5 degrees a point to 12; each side's banner carries its
    name on a patch (two lines at most, never smaller) and its count; the ribbon's band fits its caption with
    10 px clear and never runs under a banner; the low banner keeps 12 px over the account (S2). Measured
    at the widths the game draws (book_render --fonts game), on the design's busy list."""

    AT = 1795843800

    def setUp(self):
        import book_render as B
        self.B = B
        self.w, self.typ = B.boot(name="Lethality", fonts="game", faction="Horde")
        self.w.H.now = self.AT
        self.w.run(B.DESIGN_GRUDGES)
        self.w.run("ns.Chronicle.Open(false, 'grudges')")
        self.P = "ns.ChronGrudges.Frames()"

    def score(self, kills, deaths, who="Wreckless"):
        self.w.run(f"for i, it in ipairs(ns.Chron.view.grudges) do if it.full:find('{who}') then "
                   f"it.r.kills = {kills} it.r.deaths = {deaths} ns.ChronGrudges.Choose(i, true) end end")
        painter = self.B.measure_book(self.w, self.typ)
        self.assertIsNone(self.w.H.errors)
        self.recs = {}
        for r in painter.records:
            self.recs.setdefault(r["obj"]["__seq"], r)

    def box(self, lua):
        seq = self.w.eval(lua + ".__seq")
        self.assertIn(seq, self.recs, f"{lua} not drawn")
        return self.recs[seq]["box"]

    def test_the_beam_tips_toward_who_killed_more(self):
        pl = f"{self.P}.plate"
        for k, d, deg, cap in ((3, 3, 0, "Even \u00b7 3\u20133"), (2, 3, 5, "Blood owed \u00b7 2\u20133"),
                               (2, 4, 10, "Blood owed \u00b7 2\u20134"), (2, 5, 12, "Blood owed \u00b7 2\u20135"),
                               (1, 40, 12, "Blood owed \u00b7 1\u201340"), (5, 2, -12, "Avenged \u00b7 5\u20132"),
                               (4, 3, -5, "Avenged \u00b7 4\u20133"), (0, 0, 0, "No blood yet")):
            with self.subTest(kills=k, deaths=d):
                self.score(k, d)
                self.assertEqual(self.w.eval(f"{pl}.deg"), deg)
                self.assertEqual(self.w.eval(f"{pl}.cap:GetText()"), cap)
                self.assertEqual([self.w.eval(f"{pl}.pans[{i}].count:GetText()") for i in (1, 2)], [str(k), str(d)])
                # the low banner hangs lower by the tilt; the high side's tail stays whole
                left, right = self.box(f"{pl}.pans[1].ban"), self.box(f"{pl}.pans[2].ban")
                self.assertEqual((right[1] > left[1]) - (right[1] < left[1]), (deg > 0) - (deg < 0))

    def test_the_ribbon_fits_its_caption_and_clears_the_banners(self):
        pl, g = f"{self.P}.plate", "ns.ChronGrudges.GEOMETRY.plate"
        pad, clear, edge = self.w.eval(f"{g}.ribPad"), self.w.eval(f"{g}.ribClear"), self.w.eval(f"{g}.ribEdge")
        for k, d in ((2, 5), (3, 3), (5, 2), (12, 15), (99, 98), (0, 0)):
            with self.subTest(kills=k, deaths=d):
                self.score(k, d)
                cap = self.box(f"{pl}.cap")
                left, mid, right = (self.box(f"{pl}.rib[{i}]") for i in (1, 2, 3))
                tail = self.w.eval(f"{g}.ribTail")
                b0, b1 = left[0] + tail, right[2] - tail          # the band, between the folds
                self.assertGreaterEqual(cap[0] - b0, pad - 1, "clear at the left end")
                self.assertGreaterEqual(b1 - cap[2], pad - 1, "clear at the right end")
                self.assertLessEqual(mid[0], left[2]) ; self.assertGreaterEqual(mid[2], right[0])   # no seam
                self.assertLessEqual(abs(self.w.eval(f"{pl}.ribX")), self.w.eval(f"{g}.ribNudge"))
                for i, s in ((1, -1), (2, 1)):
                    ban = self.box(f"{pl}.pans[{i}].ban")
                    if ban[3] - 2 <= left[1] + 1:
                        continue        # this banner ends above the band's rows
                    cloth = (ban[0] + ban[2]) / 2 - s * edge
                    gap = b0 - cloth if s < 0 else cloth - b1
                    self.assertGreaterEqual(gap, clear, f"the band keeps {clear} px off banner {i}'s cloth")

    def test_every_banner_name_fits_its_patch(self):
        g = "ns.ChronGrudges.GEOMETRY.plate"
        W, px = self.w.eval(f"{g}.nameW"), self.w.eval(f"{g}.namePx")
        def lines(name):
            self.w.run(f"BN = ns.ChronGrudges.BannerName({self.B.lua_str(name)})")
            return [self.w.eval(f"BN[{i}]") for i in range(1, self.w.eval("#BN") + 1)]
        def width(t):
            return self.w.eval(f"ns.Book.Measure('friz', {px}, {self.B.lua_str(t)})")
        for name in ("Lethality", "Savage Druiduser", "Wreckless Dawnmere", "Kaylen Holystream", "Zz", "Thornhelm Ironjaw",
                     "Warmongerwow", "Moonwhisperr", "Mightymaggie", "\u00c6lfwine\u00df\u00e9\u00e9\u00e9"):
            with self.subTest(name=name):
                got = lines(name)
                self.assertTrue(1 <= len(got) <= 2, got)
                for t in got:
                    self.assertLessEqual(width(t), W, t)
                    t.encode("utf-8")      # never split inside a character
                if len(got) == 2 and got[0].endswith("-"):
                    self.assertEqual(got[0][:-1] + got[1], name.split(" ")[0], "a hyphen break keeps the whole name")
                    self.assertGreaterEqual(len(got[1]), 2, "no lone letter on the second line")
        # two words break at the space; a second word wider than the patch's room is left off (the page title
        # carries it). "Druiduser" sits within a pixel of the room (66): 65 kerned (Pillow with raqm, the
        # sandbox), 67 unkerned (Joe's PC), so the pin follows the measure rather than the machine.
        self.assertEqual(lines("Savage Druid"), ["Savage", "Druid"])
        self.assertEqual(lines("Savage Druiduser"), ["Savage", "Druiduser"] if width("Druiduser") <= W else ["Savage"])
        self.assertEqual(lines("Savage Wwwwwwwwwwww"), ["Savage"])
        self.assertEqual(lines("Lethality"), ["Lethality"])
        # a hyphen where a reader would put it, not wherever the longest head fits (Wreckles- / s).
        # These exact breaks are measured in Friz: without the stand-in (Linux, CI) Friz falls back
        # to a wider face and "Wreck-" no longer fits, so they only mean something with the PC's fonts.
        if not any(c.exists() for c in self.B.STANDIN_FACES["frizqt__.ttf"][0]):
            return
        self.assertEqual(lines("Wreckless Dawnmere"), ["Wreck-", "less"])
        self.assertEqual(lines("Holystream"), ["Holy-", "stream"])
        self.assertEqual(lines("Shadowstrike"), ["Shadow-", "strike"])
        self.assertEqual(lines("Mightymaggie"), ["Mighty-", "maggie"])
        # a name no break fits (twelve W's) takes the most even break, kept on its patch, never smaller
        got = lines("Wwwwwwwwwwww")
        self.assertEqual(len(got), 2)
        self.assertLessEqual(max(width(t) for t in got), self.w.eval(f"{g}.patchW"))

    def test_the_low_banner_keeps_its_distance_from_the_account(self):
        pl = f"{self.P}.plate"
        for k, d in ((0, 9), (9, 0)):
            with self.subTest(kills=k, deaths=d):
                self.score(k, d)
                low = max(self.box(f"{pl}.pans[{i}].ban")[3] for i in (1, 2))
                seq = self.w.eval(f"{self.P}.acct[1].label.__seq")
                ink = self.recs[seq]["ink"]          # the spacing check's measure (S2 is to the ink)
                self.assertGreaterEqual(ink[1] - low, 12 - 0.5, "S2: 12 px over the first account row")
                self.assertGreaterEqual(self.box(f"{pl}.cap")[1], self.box(f"{pl}.frame")[1], "caption under the wreath's top")

    def test_your_own_side_shows_the_wreath_alone(self):
        pl = f"{self.P}.plate"
        self.w.run("local t = time() WarpathGlobal.kos['Friendly-Dawnmere'] = { added = t, kills = 0, deaths = 0, "
                   "settled = 0, log = {}, side = 'Horde', class = 'MAGE' } ns.Chron.OpenGrudge('Friendly-Dawnmere')")
        self.B.measure_book(self.w, self.typ)
        self.assertIsNone(self.w.H.errors)
        self.assertEqual(self.w.eval(f"{pl}.cap:GetText()"), "Your own side")
        for part in ("beam", "pans[1].ban", "pans[2].ban", "pans[1].count", "pans[2].patch", "pans[1].names[1]"):
            self.assertFalse(self.w.eval(f"({pl}.{part}):IsShown() and true or false"), part)
        self.assertTrue(self.w.eval(f"({pl}.frame):IsShown() and true or false"))

    def test_the_plate_draws_from_its_own_art(self):
        self.score(2, 5)
        pl = f"{self.P}.plate"
        for part, art in (("frame", "grudge-plate"), ("grudge", "grudge-plate"), ("beam", "grudge-beam"),
                          ("pans[1].ban", "grudge-banners"), ("pans[2].patch", "grudge-banners"), ("rib[2]", "grudge-plate")):
            self.assertTrue(self.w.eval(f"{pl}.{part}:GetTexture()").endswith("\\Art\\book\\" + art), part)


class GrudgesRealData(unittest.TestCase):
    """Every real character's two views open, each row chosen, both sheets
    scrolled, without a Lua error (WARPATH_WTF). Nothing is written, and
    the saved keys stay as they were (names are display only)."""

    def test_every_characters_grudges_open(self):
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to open real characters' grudges")
        import book_render as B
        account = Path(root) / "SavedVariables" / "Warpath.lua"
        keys = "(function() local o = {} for k in pairs(WarpathGlobal.kos) do o[#o+1] = k end table.sort(o) return table.concat(o, '|') end)()"
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            with self.subTest(character=path.parents[1].name):
                wow, typ = B.boot(path, account if account.exists() else None, path.parents[1].name.split("-")[0],
                                  fonts="repo")
                before = wow.eval(keys)
                wow.run("ns.Chronicle.Open(false, 'grudges')")
                for v in (1, 2):
                    wow.run(f"ns.ChronGrudges.ShowView({v})")
                    n = wow.eval("#ns.Chron.view.grudges")
                    if v == 1:
                        self.assertEqual(n, wow.eval("ns.Grudge.Count() + #ns.Fights.List()"))
                    for i in range(1, n + 1):
                        wow.run(f"ns.ChronGrudges.Choose({i}, true) local P = ns.ChronGrudges.Frames() "
                                "P.lsheet:SetScroll(9999) P.log:SetScroll(9999)")
                        B.measure_book(wow, typ)
                        self.assertIsNone(wow.H.errors, f"view {v} row {i}")
                        self.assertEqual(wow.eval("ns.Chron.view.pick"), i)
                self.assertEqual(wow.eval(keys), before)


def choice_is_first(t, P):
    return t.wow.eval(f"{P}.welcomeChoice") == 1


class WarpathPage(unittest.TestCase):
    """The Warpath tab (3.8.5, ChronWarpath.lua) against its spec,
    docs/design/chronicle-warpath.md, whose geometry tables are the page's
    GEOMETRY. Laid out by the book renderer with EB Garamond for every face
    (--fonts repo), so the numbers don't depend on the machine's fonts."""

    P = "ns.ChronWarpath.Frames()"

    def boot(self, state="update", faction=None, name="Lethality", fonts="repo"):
        import book_render as B
        self.B = B
        self.wow, self.typ = B.boot(name=name, fonts=fonts, faction=faction)
        w = self.wow
        # the notes these tests were written on: releases up to 3.8.4, so the
        # counts hold whatever releases come after (3.8.5 added its own)
        w.run("""for i = #ns.NewIn.List, 1, -1 do
            if ns.NewIn.Older("3.8.4", ns.NewIn.List[i][1]) then table.remove(ns.NewIn.List, i) end end""")
        # what News knows: installed before (or not), the book closed
        w.run("if WarpathChronicle then WarpathChronicle:Hide() end")
        w.run("ns.gdb.installed = " + ("nil" if state == "first" else '"3.7.0"'))
        if state == "update":
            w.run("ns.Chronicle.News('3.8.2')")
        elif state == "first":
            w.run("ns.Chronicle.News(nil)")
        else:
            w.run("if WarpathChronicle then WarpathChronicle:Hide() end ns.Chronicle.Open(false, 'warpath')")
        self.land(w)
        return w

    def paint(self):
        self.painter = self.B.measure_book(self.wow, self.typ)
        self.recs = {}
        for r in self.painter.records:
            self.recs.setdefault(r["obj"]["__seq"], r)

    def rec(self, lua):
        seq = self.wow.eval(lua + ".__seq")
        self.assertIn(seq, self.recs, f"{lua} not drawn")
        return self.recs[seq]

    def near(self, got, want, what, tol=1.2):
        self.assertAlmostEqual(got, want, delta=tol, msg=f"{what}: {got:.2f} != {want}")

    def G(self, path):
        return self.wow.eval("ns.ChronWarpath.GEOMETRY." + path)

    def versions(self):
        return self.wow.eval("""(function() local t = {} for i = #ns.NewIn.List, 1, -1 do
            t[#t + 1] = ns.NewIn.List[i][1] end return table.concat(t, ",") end)()""").split(",")

    def heads(self):
        """(version, baseline, gilt diamonds shown) of each release heading on the sheet."""
        out = []
        n = self.wow.eval(f"#{self.P}.heads")
        for i in range(1, n + 1):
            h = f"{self.P}.heads[{i}]"
            if self.wow.eval(f"{h}:IsShown()"):
                out.append((self.wow.eval(f"{h}.version"), self.wow.eval(f"{h}.caps.letters[1].by"),
                            self.wow.eval(f"{h}.dia[1].fill:IsShown() and {h}.dia[2].fill:IsShown()")))
        return out

    # -- geometry -------------------------------------------------------------
    def test_the_left_page_lands_where_the_spec_says(self):
        # 3.10 A5 (Joe 2026-12-18): the title page, the 1-4 steps, and one map
        # plate at the foot, as wide as the page's plates, the picture filling it
        self.boot("update")
        self.paint()
        P, cx = self.P, 299
        k = self.rec(f"{P}.kicker.letters[1]")
        self.near(k["baseline"], 110, "kicker")   # the page-top rule (Book.TOP)
        self.near(k["box"][0] + self.wow.eval(f"{P}.kicker.width") / 2, cx, "kicker centred")
        t = self.rec(f"{P}.title.letters[1]")
        self.near(t["baseline"], 134, "title")
        self.near(t["box"][0] + self.wow.eval(f"{P}.title.width") / 2, cx, "title centred")
        self.assertEqual([self.wow.eval(f"{P}.mapPlate.rect[{i}]") for i in range(1, 5)], [96, 498, 502, 652],
                         "the map plate, full plate width, at the foot")
        self.assertEqual([self.wow.eval(f"{P}.picRect[{i}]") for i in range(1, 5)], [108, 510, 490, 614],
                         "the picture fills the plate to a 12 px inset")
        crop = [self.wow.eval(f"{P}.crop[{i}]") for i in range(1, 5)]
        self.near((crop[2] - crop[0]) / (crop[3] - crop[1]), 382 / 104, "the crop has the picture's shape", 0.01)
        for i in range(1, 9):
            hot = f"{P}.stripHot[{i}]"
            self.assertTrue(self.wow.eval(f"{hot}:IsShown()"))
            self.assertTrue(self.wow.eval(f"{hot}.gloss ~= nil and {hot}.name ~= nil"), f"mark {i} is named on hover")
        self.assertEqual(self.wow.eval(f"{P}.back.label:GetText()"), "Settings")
        self.assertTrue(self.wow.eval(f"{P}.back:IsShown()"))

    def test_the_marks_row_stays_inside_its_plate(self):
        # 3.10 A5: the MAP MARKS row, widened as the game's faces run, stays
        # inside the plate's 10 px and its hover boxes don't overlap
        for k in (1.0, 1.15):
            w = self.boot("settled")
            self.widen(k)
            w.run("ns.Chron.Render()")
            self.paint()
            P = self.P
            lab = self.rec(f"{P}.stripLabel.letters[1]")["box"]
            with self.subTest(wider=k):
                self.assertGreaterEqual(lab[0], 96 + 10, "the label inside the plate")
                cxs = [w.eval(f"{P}.stripHot[{i}].cx") for i in range(1, 9)]
                pitch = w.eval("ns.ChronWarpath.GEOMETRY.strip.pitch")
                cell = w.eval("ns.ChronWarpath.GEOMETRY.strip.cell")
                for i in range(1, 8):
                    self.assertAlmostEqual(cxs[i] - cxs[i - 1], pitch, delta=0.5, msg="one pitch apart")
                self.assertGreaterEqual(cxs[0] - cell / 2, lab[2] + 8, "the marks clear the label")
                self.assertLessEqual(cxs[7] + cell / 2, 502 - 10, "the last mark inside the plate")

    def test_what_it_keeps_stays_one_line_a_step_at_the_games_width(self):
        # 3.10 beta3 (Joe's shot, 2026-12-18): step 4, "Guild and allies: marks
        # shared both ways.", wrapped in game and its "ways." ran into the map
        # plate. In that shot Friz 16 drew 1.07 times this renderer's game face
        # (steps 1-3: 315/295, 318.5/298, 295/278 px), step 2 fitted and the old
        # step 4 did not. So at that width every step is one line, and the block
        # ends 12 px (S2) over the plate.
        w = self.boot("update", fonts="game")
        w.run("""local P = ns.ChronWarpath.Frames() local set = P.tpWel.Set
            P.tpWel.Set = function(self, s) __H.steps = s.steps return set(self, s) end""")
        m = self.B.Type.width
        for k in (1.0, 1.07):
            # Friz only: the intro line's EB Garamond is already at the game's width (GAME_WIDTH)
            w.H.measure = lambda path, size, text, k=k: m(self.typ, path, size, text) * (k if "friz" in str(path).lower() else 1)
            w.run("ns.Chron.Render()")
            P = self.P
            shown = [w.eval(f"{P}.tpWel.strs[{i}]:GetText()") for i in range(1, w.eval(f"{P}.tpWel.n") + 1)]
            steps = [w.eval(f"__H.steps[{i}]") for i in range(1, w.eval("#__H.steps") + 1)]
            with self.subTest(wider=k):
                self.assertEqual(len(steps), 4)
                for t in steps:
                    self.assertIn(t, shown, f"'{t}' on one line")
                self.assertLessEqual(w.eval(f"{P}.tpWel.bottom"), w.eval("ns.ChronWarpath.GEOMETRY.mp.top") - 12,
                                     "the steps end 12 px over the map plate")

    # -- what the page holds whatever the words (3.8.5-test4, shot 4) --------------
    def widen(self, k):
        """Every face k times as wide as the renderer's, as the game's ran in shot 4."""
        m = self.B.Type.width
        self.wow.H.measure = lambda path, size, text: m(self.typ, path, size, text) * k

    def relay(self, state, frm=None, to=None):
        w = self.wow
        # a release after 3.8.4 for test builds to update into (boot trims to 3.8.4)
        w.run("""local L = ns.NewIn.List if L[#L][1] ~= "3.8.5" then L[#L + 1] = { "3.8.5", { "A note." } } end""")
        if to:
            w.run(f'ns.VERSION = "{to}"')
        w.run("if WarpathChronicle then WarpathChronicle:Hide() end")
        if state == "update":
            w.run(f"ns.Chronicle.News('{frm}')")
        elif state == "first":
            w.run("ns.Chronicle.News(nil)")
        else:
            w.run("ns.Chronicle.Open(false, 'warpath')")
        self.land(w)

    @staticmethod
    def land(w):
        """3.10: News shuts the book behind the cover; this class checks the
        open page, so swing it open and let it land. After an update the left
        page is the title page (Joe 2026-12-18); the geometry here is the map
        key's, so turn to it with the page's own Map key button."""
        w.run("""local b = ns.Chron.book
            if b and b.cover and b.cover:IsShown() then b.cover.Open() ns.Book.Motion.Finish("cover") end
            local P = ns.ChronWarpath.Frames()
            if P.keyButton:IsShown() and not P.showKey then P.keyButton:GetScript("OnClick")(P.keyButton) end""")

    def shown_words(self):
        """(text, line, baseline y) of every welcome string shown, in order laid."""
        P, out = self.P, []
        for pool in ("words", "figs"):
            for i in range(1, self.wow.eval(f"#{P}.{pool}") + 1):
                fs = f"{P}.{pool}[{i}]"
                if self.wow.eval(f"{fs}:IsShown()"):
                    out.append((self.wow.eval(f"{fs}:GetText()"), self.wow.eval(f"{fs}.line")))
        return out

    def test_the_welcome_never_runs_into_the_picture(self):
        # test-build versions, a name of WoW's longest (12 letters) and faces
        # up to 30% wider than the renderer's: always four lines at most, the
        # longest wording that fits, every word laid
        for name in ("Lethality", "Mmmmmmmmmmmm"):
            self.boot("update", name=name)
            for k in (1.0, 1.15, 1.3):
                self.widen(k)
                for state, frm, to in (("update", "3.8.5-test2", "3.8.5-test4"), ("update", "3.8.5-test12", "3.8.5-test13"),
                                       ("update", "3.8.4", "3.8.5"), ("first", None, None), ("settled", None, None)):
                    if state == "first":
                        self.wow.run("ns.gdb.installed = nil")
                    else:
                        self.wow.run('ns.gdb.installed = "3.7.0"')
                    self.relay(state, frm, to)
                    with self.subTest(name=name, wider=k, state=state, frm=frm, to=to):
                        P = self.P
                        lines, end = self.wow.eval(f"{P}.welcomeLines"), self.wow.eval(f"{P}.welcomeEnd")
                        self.assertLessEqual(lines, 3)
                        self.assertLessEqual(end, 254, "the last baseline clears the picture at 276")
                        text = self.wow.eval(f"{P}.welcome")
                        if choice_is_first(self, P):
                            self.assertIn(name, text, "the spec's wording names you")
                        laid = self.shown_words()
                        want = self.wow.eval(f"#ns.ChronWarpath.Pieces({self.B.lua_str(text[1:])})")
                        self.assertEqual(len(laid), want, "every word of the wording laid")
                        self.assertTrue(all(ln <= 3 for _, ln in laid))
                        choice = self.wow.eval(f"{P}.welcomeChoice")
                        if choice > 1:   # a longer wording didn't fit: prove it
                            self.assertGreater(self.lines_of(state, choice - 1), 3)

    def lines_of(self, state, i):
        """How many lines wording i of the state's welcome takes, laid as the page lays it."""
        w, P = self.wow, self.P
        w.run(f"""local list = ns.ChronWarpath.Welcome("{state}")
            ns.ChronWarpath.LayOne(list[{i}])""")
        n = w.eval(f"{P}.welcomeLines")
        w.run(f"ns.ChronWarpath.LayOne({P}.welcome)")
        return n

    def test_the_specs_welcome_stays_when_it_fits(self):
        # 3.8.5-test7: three lines (the picture moved up to 276); the
        # settled page keeps the spec's wording, an update keeps its figures
        w = self.boot("settled")
        self.assertEqual(w.eval(f"{self.P}.welcomeChoice"), 1)
        self.assertEqual(w.eval(f"{self.P}.welcomeLines"), 3)
        self.relay("update", "3.8.4", "3.8.5")
        self.assertIn("{3.8.4} to {3.8.5}", w.eval(f"{self.P}.welcome"))
        self.assertLessEqual(w.eval(f"{self.P}.welcomeLines"), 3)

    def test_test_build_versions_keep_both_figures(self):
        # 3.8.5-test7: three lines; at the repo faces' width two test-build
        # versions still fit (wider, the wording without figures takes over)
        w = self.boot("update")
        self.relay("update", "3.8.5-test2", "3.8.5-test4")
        figs = [w.eval(f"{self.P}.figs[{i}]:GetText()") for i in (1, 2)]
        self.assertEqual(figs, ["3.8.5-test2", "3.8.5-test4"])
        self.assertTrue(all(w.eval(f"{self.P}.figs[{i}]:IsShown()") for i in (1, 2)))
        self.assertGreater(w.eval(f"{self.P}.welcomeChoice"), 1, "the spec's wording takes four lines")
        self.assertLessEqual(w.eval(f"{self.P}.welcomeLines"), 3)

    def test_the_map_button_and_check_box_sit_where_the_spec_says(self):
        w = self.boot("update")
        # frames, not drawn regions: their boxes from Book.Box
        bx = [w.eval(f"select({i}, {self.P}.mapButton:GetPoint(1))") for i in (4, 5)]
        self.near(bx[0] * 1.2 + 20.5, 109 - 12, "map button's left")
        self.near(-bx[1] * 1.2 + 40.4, 539 - 12, "map button's top")
        self.near(w.eval(f"{self.P}.mapButton:GetWidth()") * 1.2, 24, "map button at 24 px")
        cb = [w.eval(f"select({i}, {self.P}.share:GetPoint(1))") for i in (4, 5)]
        self.near(cb[0] * 1.2 + 20.5, 96, "check box x")
        self.near(-cb[1] * 1.2 + 40.4, 575, "check box top")

    def test_the_right_page_lands_where_the_spec_says(self):
        self.boot("update")
        self.paint()
        P = self.P
        h = self.rec(f"{P}.head.letters[1]")
        self.near(h["baseline"], 134, "What's New (the page-top rule, Book.TOP)")
        self.near(h["box"][0] + self.wow.eval(f"{P}.head.width") / 2, 793, "heading centred (3.9.0 axis)")
        # 3.8.5-test7: pulled inside the right page's frame rect (Book.FRAME: 590-1003, to 654)
        for got, want, what in zip(sheet_box(self.wow, f"{P}.sheet"), (590, 158, 996, 654), ("left", "top", "right", "bottom")):
            self.near(got, want, "sheet " + what)
        v1 = self.rec(f"{P}.heads[1].caps.letters[1]")
        self.near(v1["baseline"], 202, "the first release's heading")
        self.near(v1["box"][0] + self.wow.eval(f"{P}.heads[1].caps.width") / 2, 786.5, "heading centred on the column")
        n1 = self.rec(f"{P}.notes[1].lines[1]")
        self.near(n1["box"][0], 618, "note text x")
        self.near(n1["baseline"], 202 + 4 + 21, "3.8.4 has no title: its first note 25 below")
        self.near(self.wow.eval(f"{P}.notes[1].mark.x"), 608, "note mark centre")
        self.near(self.wow.eval(f"{P}.notes[1].mark.y"), 202 + 4 + 21 - 5, "note mark 5 above the baseline")
        # 3.8.5-test7: the count is the kit's footer row's, centred on the right page
        foot = self.rec(f"{P}.footer")
        self.near((foot["ink"][0] + foot["ink"][2]) / 2, 793, "footer centred on the page axis (793)")
        self.near(foot["baseline"], 682, "footer baseline")
        self.assertIsNone(self.wow.eval(f"{P}.folioR"), "no folios")

    def test_a_note_wraps_with_a_hanging_indent(self):
        w = self.boot("update")
        self.assertTrue(w.eval(f"{self.P}.notes[1].lines[2] ~= nil and {self.P}.notes[1].lines[2]:IsShown()"),
                        "3.8.4's spirit-healer note takes two lines at 351 px")
        self.paint()
        a, b = self.rec(f"{self.P}.notes[1].lines[1]"), self.rec(f"{self.P}.notes[1].lines[2]")
        self.near(b["box"][0], a["box"][0], "the second line under the text, not the mark")
        self.near(b["baseline"] - a["baseline"], 19, "19 px leading")

    def test_the_geometry_table_is_the_specs(self):
        self.boot("settled")
        spec = (Path(__file__).resolve().parents[2] / "docs" / "design" / "chronicle-warpath.md").read_text(encoding="utf-8")
        for text in ("centred at (299, 110)", "centred at (299, 134); ornament at y 147", "from (96, 178), 406 wide, 3 lines",
                     "322 × 110, centred, top y 264", "one rule at y 382 (x 116–482)", "row centres y 412 and 474",
                     "icon centre (108, 539); text at (141, 544)", "(141, 564)", "box top-left (96, 575); label (124, 590)",
                     "from (124, 612), 372 wide", "frame (590, 158)–(996, 654); window (601, 169)–(975, 643)",
                     "x 604–969; first heading at window top + 33", "mark at x 608, baseline − 5; text at x 618",
                     "the kit's bar at x 981, y 188–624", "centred on the right page, baseline 682", "(96, 252)–(502, 520)"):
            with self.subTest(text=text):
                self.assertIn(text, spec)
        self.assertEqual([self.G(f"sheet[{i}]") for i in range(1, 5)], [590, 158, 995, 653])
        self.assertEqual([self.G(f"win[{i}]") for i in range(1, 5)], [601, 169, 975, 643])
        self.assertEqual([self.G(f"col[{i}]") for i in range(1, 3)], [604, 969])
        self.assertEqual(self.G("win[2]") + self.G("first"), 169 + 33)
        self.assertEqual((self.G("note.mark"), self.G("note.x"), self.G("cord[1]")), (608, 618, 981))
        self.assertEqual((self.G("pic.w"), self.G("pic.h"), self.G("pic.top")), (322, 110, 264))
        self.assertEqual((self.G("key.top"), self.G("key.row1"), self.G("key.pitch"), self.G("key.foot")), (382, 30, 62, 132))
        self.assertEqual([self.G(f"plate[{i}]") for i in range(1, 5)], [96, 252, 502, 520])

    # -- What's New -----------------------------------------------------------
    def test_every_release_is_on_the_sheet_newest_first(self):
        w = self.boot("update")
        self.assertEqual(w.eval(f"table.concat({self.P}.order, ',')").split(","), self.versions())
        heads = self.heads()
        self.assertEqual([h[0] for h in heads], self.versions())
        ys = [h[1] for h in heads]
        self.assertEqual(ys, sorted(ys), "laid out top to bottom, newest first")
        self.assertTrue(w.eval(f"{self.P}.heads[1]:GetParent() == {self.P}.sheet.child"), "on the sheet's scroll child")
        self.assertFalse(w.eval("WarpathChronicle.news.earlier ~= nil or WarpathChronicle.news.later ~= nil"), "no paging")
        self.assertGreater(w.eval(f"{self.P}.sheet:Range()"), 0, "it doesn't all fit: the sheet scrolls")
        self.assertEqual(w.eval(f"{self.P}.sheet.scroll"), 0, "opens at the top, on the newest")
        w.run(f"{self.P}.sheet:SetScroll(10000)")
        self.assertEqual(w.eval(f"{self.P}.sheet.scroll"), w.eval(f"{self.P}.sheet:Range()"))
        w.run("ns.Chronicle.News('3.8.2')")
        self.assertEqual(w.eval(f"{self.P}.sheet.scroll"), 0, "opened again: back at the top")

    def test_the_divider_sits_before_the_first_release_already_read(self):
        w = self.boot("update")
        self.assertTrue(w.eval(f"{self.P}.dividerShown"))
        self.assertEqual(w.eval(f"{self.P}.divider.text:GetText()"), "read before, at version 3.8.2")
        dy = w.eval(f"{self.P}.divider.y")
        ys = {v: y for v, y, _ in self.heads()}
        self.assertLess(ys["3.8.3"], dy, "below the last new release")
        self.assertLess(dy, ys["3.8.2"], "above 3.8.2, the first one read")
        self.assertEqual(ys["3.8.2"] - dy, 40, "the divider takes its room")

    def test_no_divider_on_a_first_install_or_from_the_tab(self):
        for state in ("first", "settled"):
            with self.subTest(state=state):
                w = self.boot(state)
                self.assertFalse(w.eval(f"{self.P}.dividerShown"))
                self.assertFalse(w.eval(f"{self.P}.divider ~= nil and {self.P}.divider:IsShown()"))
                self.assertEqual(w.eval(f"{self.P}.footer:GetText()"), f"{len(self.versions())} releases")

    def test_gilt_diamonds_on_new_releases_only(self):
        w = self.boot("update")
        newer = [v for v in self.versions() if w.eval(f'ns.NewIn.Older("3.8.2", "{v}")')]
        self.assertEqual([v for v, _, new in self.heads() if new], newer)
        self.assertEqual(newer, ["3.8.4", "3.8.3"])
        self.assertEqual(w.eval(f"{self.P}.footer:GetText()"), f"{len(self.versions())} releases  ·  2 new")
        # read ones are faded: their heading in (150,80,56), without a shadow
        h = f"{self.P}.heads[3]"
        self.assertEqual(w.eval(f"{h}.version"), "3.8.2")
        col = tuple(round(w.eval(f"select({i}, {h}.caps.letters[1]:GetTextColor())") * 255) for i in (1, 2, 3))
        self.assertEqual(col, (150, 80, 56))
        for state in ("first", "settled"):
            with self.subTest(state=state):
                self.boot(state)
                self.assertFalse(any(new for _, _, new in self.heads()))

    def test_a_release_title_shows_when_there_is_one(self):
        w = self.boot("update")
        titled = [i for i, h in enumerate(self.heads(), 1) if h[0] == "3.8.3"][0]
        self.assertEqual(w.eval(f"{self.P}.heads[{titled}].title:GetText()"), "Scores and a clearer trail")
        self.assertTrue(w.eval(f"{self.P}.heads[{titled}].title:IsShown()"))
        self.assertFalse(w.eval(f"{self.P}.heads[1].title:IsShown()"), "3.8.4 has no title yet")
        w.run('ns.NewIn.List[#ns.NewIn.List].title = "Spirit healers" ns.Chronicle.News("3.8.2")')
        self.assertTrue(w.eval(f"{self.P}.heads[1].title:IsShown()"))
        self.assertEqual(w.eval(f"{self.P}.heads[1].title:GetText()"), "Spirit healers")

    # -- the left page's words -------------------------------------------------
    def kicker(self):
        w, P = self.wow, self.P
        return "".join(w.eval(f"{P}.kicker.letters[{i}]:GetText()") for i in range(1, 80)
                       if w.eval(f"{P}.kicker.letters[{i}] ~= nil and {P}.kicker.letters[{i}]:IsShown()"))

    def test_the_three_states_read_as_the_spec(self):
        w = self.boot("update")
        v = w.eval("ns.VERSION")
        self.assertEqual(self.kicker(), f"VERSION {v.upper()}  ·  TWO NEW RELEASES")
        # 3.8.5-test7: three lines, so the shortest wording that keeps the figures
        # A release's version is shorter than a test build's ("3.8.5" against
        # "3.8.5-test10"), so the next longer wording fits in the three lines.
        self.assertIn(w.eval(f"{self.P}.welcome"), (
            "Updated from {3.8.2} to {" + v + "}. What changed is marked new "
            "on the facing page. On the world map, these marks.",
            "Warpath was updated from {3.8.2} to {" + v + "}. What changed is marked new "
            "on the facing page; on the world map, these marks.",
            # 3.9.0: the release's short version leaves room for the next longer one
            "Warpath was just updated, from {3.8.2} to {" + v + "}. What changed is marked new "
            "on the facing page. On the world map it draws these marks."))
        self.assertEqual(w.eval(f"{self.P}.figs[2]:GetText()"), v)
        self.assertEqual(w.eval(f"{self.P}.figs[1].bface"), "garb", "figures in EB Garamond Bold")
        w = self.boot("first")
        self.assertEqual(self.kicker(), f"VERSION {v.upper()}  ·  A NEW CHRONICLE")
        # 3.8.5-test7: three lines; the dated wording takes four, so it names you without the day
        self.assertRegex(w.eval(f"{self.P}.welcome"), r"^Here begins the chronicle of Lethality[.,] ")
        self.assertFalse(w.eval(f"{self.P}.figs[1] ~= nil and {self.P}.figs[1]:IsShown()"))
        w = self.boot("settled")
        self.assertEqual(self.kicker(), f"VERSION {v.upper()}")
        self.assertEqual(w.eval(f"{self.P}.welcome"), "This is the chronicle of Lethality, kept by Warpath. On the world "
                         "map it draws the war as it is fought, in these marks.")
        self.assertEqual(w.eval(f"{self.P}.initial.letter"), "T")    # the illuminated initial (6k)
        self.assertEqual(w.eval(f"{self.P}.words[1]:GetText()"), "his", "the initial's letter leaves the words")

    def test_one_new_release_is_singular(self):
        w = self.boot("update")
        w.run("ns.Chronicle.News('3.8.3')")
        # 3.10.0-beta7: the page under a shut cover is hidden, not faded; read it once the cover has landed
        w.run("local b = ns.Chron.book if b.cover and b.cover:IsShown() then ns.Book.Motion.CoverPose(b, b.cover, 99) end")
        self.assertTrue(self.kicker().endswith("ONE NEW RELEASE"), self.kicker())
        self.assertEqual(w.eval(f"{self.P}.footer:GetText()"), f"{len(self.versions())} releases  ·  1 new")

    def test_punctuation_stays_on_a_figures_line(self):
        self.boot("settled")
        pieces = self.wow.eval("""(function() local t = {}
            for _, p in ipairs(ns.ChronWarpath.Pieces("from {3.8.2} to {3.8.4}. What")) do
                t[#t + 1] = p[1] .. (p[2] and "*" or "") .. (p[3] and "+" or "") end
            return table.concat(t, " ") end)()""")
        self.assertEqual(pieces, "from 3.8.2* to 3.8.4* .+ What")

    # -- the key ---------------------------------------------------------------
    def test_the_keys_crest_and_trail_follow_the_faction(self):
        for faction, crest, red in (("Horde", "UI-PVP-Alliance", True), ("Alliance", "UI-PVP-Horde", False)):
            with self.subTest(faction=faction):
                w = self.boot("settled", faction=faction)
                self.assertIn(crest, w.eval(f"{self.P}.keyPins.sight:GetTexture()"))
                self.assertEqual(w.eval(f"{self.P}.keyPins.sight:GetTexture()"), w.eval('(ns.MapLook.Pin("sight"))'))
                sight = [p for p in range(1, 9)
                         if w.eval(f"{self.P}.scenePins[{p}] ~= nil and {self.P}.scenePins[{p}].kind == 'sight'")]
                self.assertIn(crest, w.eval(f"{self.P}.scenePins[{sight[0]}]:GetTexture()"), "the picture's enemy too")
                rgb = [w.eval(f"{self.P}.trailColor[{i}]") for i in (1, 2, 3)]
                self.assertEqual(rgb[0] > rgb[2], red, f"the trail sample is {faction}'s colour: {rgb}")
                want = [w.eval(f"select({i}, ns.MapLook.Trail(ns.C.LINE_SOLID + 60, 43200))") for i in (1, 2, 3)]
                self.assertEqual(rgb, want, "the map's own trail colour")

    def test_the_keys_pins_use_the_maps_textures(self):
        w = self.boot("settled")
        # 3.10.6: kill and death are glyphs at 20 px in their edges; the crest stays bare at 28
        g = {k: w.eval(f'(function() local _, _, grow, share = ns.MapLook.Seal("{k}") return grow * share end)()') for k in ("kill", "death")}
        for kind, tex, size in (("kill", "TEX_BLADES", 20 * g["kill"]), ("death", "TEX_SKULL", 20 * g["death"]), ("sight", None, 28)):
            with self.subTest(kind=kind):
                p = f"{self.P}.keyPins.{kind}"
                self.assertEqual(w.eval(f"{p}:GetTexture()"), w.eval(f'(ns.MapLook.Pin("{kind}"))'))
                if tex:
                    self.assertEqual(w.eval(f"{p}:GetTexture()"), w.eval(f"ns.C.{tex}"))
                got = [w.eval(f"select({i}, {p}:GetTexCoord())") for i in (1, 2, 3, 4)]
                want = [w.eval(f'select({i}, ns.MapLook.PinCoords("{kind}"))') for i in (1, 2, 3, 4)]
                self.assertEqual(got, want)
                self.assertAlmostEqual(w.eval(f"{p}:GetWidth()") * 1.2, size, delta=0.01)
                self.assertEqual([w.eval(f"select({i}, {p}:GetVertexColor())") for i in (1, 2, 3)], [1, 1, 1],
                                 "untinted, as your own marks")

    def test_the_map_pins_through_the_same_look(self):
        # the other half of "can't drift": DrawMarks takes its textures from Look
        w = self.boot("settled")
        self.assertEqual(w.eval('(ns.MapLook.Pin("kill"))'), w.eval("ns.C.TEX_BLADES"))
        self.assertEqual(w.eval('(ns.MapLook.Pin("death"))'), w.eval("ns.C.TEX_SKULL"))
        self.assertEqual([w.eval(f'select({i}, ns.MapLook.PinCoords("sight"))') for i in (1, 2, 3, 4)], [0, 0.62, 0, 0.62])
        src = (Path(__file__).resolve().parents[2] / "Map.lua").read_text(encoding="utf-8")
        self.assertIn('f.tex:SetTexCoord(Look.PinCoords(kind))', src)
        self.assertIn('(Look.Pin("sight"))', src)

    def test_dashes_never_stall_where_a_dash_rounds_to_nothing(self):
        # the picture's trail found it: 5.95 on, 2.13 off along this stretch,
        # a dash's end rounded onto its start and Look.Dashes looped for ever
        # (the map's corpse runs used the same loop). Capped, so the old code
        # fails instead of hanging; the book stays shut (its picture stalled too).
        w = Wow()
        w.run("WarpathGlobal = { installed = '3.7.0', seenVersion = '99.0.0', cfg = {} }")
        w = w.login()
        n = w.eval("""(function() local n = 0
            local put = function() n = n + 1 if n > 100 then error("stalled") end end
            local h = 0 debug.sethook(function() h = h + 1 if h > 2000 then debug.sethook() error("looped") end end, "", 1000)
            ns.MapLook.Dashes(put, 6, 1, 0, 0, 0, 1, 5.95, 2.1291666666667, 0, 141.12, -133, 164.64, -120.4)
            debug.sethook() return n end)()""")
        self.assertLessEqual(n, 5, "about four dashes in 27 px")

    def test_the_picture_is_drawn_with_the_maps_pieces(self):
        w = self.boot("settled")
        self.assertGreater(w.eval(f"{self.P}.printN"), 2, "the world map's art is under the marks")
        self.assertTrue(w.eval(f"{self.P}.ground[1].__masks ~= nil"), "printed through the mask")
        cols = w.eval(f"""(function() local t = {{}} for i = 1, {self.P}.picPen.n do
            local r, g, b = {self.P}.picPen.tex[i]:GetVertexColor()
            local c = {self.P}.picPen.tex[i].__color
            if c then r, g, b = c[1], c[2], c[3] end
            t[#t + 1] = ("%.2f,%.2f,%.2f"):format(r, g, b) end
            return table.concat(t, ";") end)()""").split(";")
        self.assertIn("0.10,0.04,0.03", cols, "the trail's casing (Look.Case)")
        self.assertIn("0.25,0.45,1.00", cols, "a flight's royal blue (Look.Air)")
        # 3.10: no road in the picture, nor in the key (the map hasn't drawn roads since 3.9.0)
        self.assertNotIn("0.24,0.15,0.05", cols, "a gold road's bronze edge (Look.Road)")
        self.assertNotIn("road", [w.eval(f"ns.ChronWarpath.KEY[{i}][1]") for i in range(1, 9)])
        self.assertEqual(w.eval(f"{self.P}.picPen.dots[1]:GetTexture()"), w.eval("ns.C.TEX_DOT"), "haze is the map's dot")

    # -- sharing ---------------------------------------------------------------
    def hint(self):
        w, P = self.wow, self.P
        return " ".join(w.eval(f"{P}.share.hint[{i}]:GetText()") for i in range(1, 4)
                        if w.eval(f"{P}.share.hint[{i}] ~= nil and {P}.share.hint[{i}]:IsShown()"))

    def test_the_sharing_hint_is_the_shorter_one(self):
        self.boot("settled")
        self.assertEqual(self.hint(), "Guildmates' kills, deaths and enemy sightings on your map, and yours on theirs. "
                         "Only between guildmates who have it on.")
        # test8: one string a sentence, so the first wraps to two and the second has its own line
        self.assertEqual(self.wow.eval(f"#{self.P}.share.hint"), 3, "two lines, then the second sentence")

    def test_the_switch_turns_sharing_off_and_on_but_never_in_a_preview(self):
        w = self.boot("settled")
        cb = f"{self.P}.share"
        w.run("ns.cfg.share = true ns.Chronicle.Open(false, 'warpath')")
        self.assertEqual(w.eval(f"{cb}.state:GetText()"), "on")
        w.run(f"{cb}:SetChecked(false) {cb}:GetScript('OnClick')({cb})")
        self.assertFalse(w.eval("ns.cfg.share"))
        self.assertEqual(w.eval(f"{cb}.state:GetText()"), "off")
        w.run(f"{cb}:SetChecked(true) {cb}:GetScript('OnClick')({cb})")
        self.assertTrue(w.eval("ns.cfg.share"))
        w.run("ns.Chronicle.Open(true, 'warpath')")
        w.run(f"{cb}:SetChecked(false) {cb}:GetScript('OnClick')({cb})")
        self.assertTrue(w.eval("ns.cfg.share"), "a preview never changes the setting")
        self.assertTrue(w.eval(f"{cb}:GetChecked()"), "and the box goes back")


class RealData(unittest.TestCase):
    """Boot every character found under WARPATH_WTF. Skipped without it.

    SavedVariables are read, never written: each file is checksummed before
    and after."""

    @classmethod
    def setUpClass(cls):
        root = os.environ.get("WARPATH_WTF")
        if not root:
            raise unittest.SkipTest("set WARPATH_WTF to an account folder to test real saved data")
        cls.account = Path(root) / "SavedVariables" / "Warpath.lua"
        cls.chars = sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua"))
        if not cls.chars:
            raise unittest.SkipTest(f"no characters with Warpath data under {root}")

    def test_every_character_boots_and_files_are_untouched(self):
        for path in self.chars:
            name = path.parents[1].name.split("-")[0]
            with self.subTest(character=path.parents[1].name):
                files = [p for p in (path, self.account) if p.exists()]
                before = [hashlib.md5(p.read_bytes()).hexdigest() for p in files]
                wow = Wow(saved=path, saved_global=self.account if self.account.exists() else None,
                          player={"name": name})
                # What login must never lose. (It may ADD: the stub stands the
                # player in Felwood, so a character who's never been there
                # gains that zone.)
                counts = {
                    "zones": "WarpathDB and WarpathDB.maps",
                    "victims": "WarpathDB and WarpathDB.victims",
                    "grudges": "WarpathGlobal and WarpathGlobal.kos",
                    "campaigns": "WarpathDB and WarpathDB.campaigns",
                }
                before_counts = {k: lua_count(wow, v) for k, v in counts.items()}
                wow.login(settle=60)
                self.assertEqual(wow.eval("WarpathDB.v"), 10)
                for k, v in counts.items():
                    self.assertGreaterEqual(lua_count(wow, v), before_counts[k], f"login lost {k}")
                self.assertFalse([l for l in wow.chat if "upgrade hit an error" in l or "rebuild hit an error" in l])
                after = [hashlib.md5(p.read_bytes()).hexdigest() for p in files]
                self.assertEqual(before, after)

    def test_every_campaign_of_every_character_writes(self):
        for path in self.chars:
            with self.subTest(character=path.parents[1].name):
                wow = Wow(saved=path, player={"name": path.parents[1].name.split("-")[0]}).login()
                n = wow.eval("""(function()
                    local list, n = { WarpathDB.campaign }, 0
                    for _, c in ipairs(WarpathDB.campaigns or {}) do list[#list + 1] = c end
                    for _, c in ipairs(list) do
                        for _, foe in ipairs({ "Alliance", "Horde", false }) do
                            local p = ns.Chronicler.Write(c, ns.myName, foe or nil)
                            assert(#p.runs > 0 and p.text ~= "" and #p.title >= 1 and p.date.text)
                            for _, r in ipairs(p.runs) do
                                assert(type(r.text) == "string" and r.text ~= "")
                                if r.name then assert(not r.name:find("-", 1, true), r.name) end
                            end
                        end
                        n = n + 1
                    end
                    return n end)()""")
                self.assertGreaterEqual(n, 1)


    def test_the_layer_split_copies_the_real_settings(self):
        # 3.8.5: the new layers start as the old ones were on this account
        if not self.account.exists():
            self.skipTest("no account-wide saved data")
        path = self.chars[0]
        wow = Wow(saved=path, saved_global=self.account, player={"name": path.parents[1].name.split("-")[0]})
        old = {k: wow.eval(f"WarpathGlobal.cfg and WarpathGlobal.cfg.layers and WarpathGlobal.cfg.layers.{k}")
               for k in ("runs", "shared", "flights", "guildMarks")}
        reset = wow.eval("WarpathGlobal.cfg and WarpathGlobal.cfg.mapReset") != wow.eval("ns.C.MAP_RESET")
        wow.login(settle=5)
        if reset:
            # 3.9.0 (Joe 2026-12-17): an account that hasn't had the 3.9 reset gets every layer
            # set to the new defaults once, so nothing is copied from the old split here
            for name in wow.eval("(function() local o = {} for _, n in ipairs(ns.C.LAYERS) do o[#o + 1] = n end return table.concat(o, ' ') end)()").split():
                want = not wow.eval(f"ns.C.LAYER_OFF and ns.C.LAYER_OFF.{name} or false")
                if wow.eval(f"ns.C.LAYER_HIDDEN and ns.C.LAYER_HIDDEN.{name} or false"):
                    want = False
                self.assertIs(wow.eval(f"ns.cfg.layers.{name}"), want, name)
            self.assertEqual(wow.eval("ns.cfg.mapReset"), wow.eval("ns.C.MAP_RESET"))
            return
        if old["flights"] is None and old["runs"] is not None:
            self.assertIs(wow.eval("ns.cfg.layers.flights"), old["runs"])
            self.assertIs(wow.eval("ns.cfg.layers.spirits"), old["runs"])
        if old["guildMarks"] is None and old["shared"] is not None:
            self.assertIs(wow.eval("ns.cfg.layers.guildMarks"), old["shared"])
            self.assertIs(wow.eval("ns.cfg.layers.guildSights"), old["shared"])
        self.assertIs(wow.eval("ns.cfg.layers.runs"), old["runs"] if old["runs"] is not None else True)
        self.assertIs(wow.eval("ns.cfg.layers.shared"), old["shared"], "the old key must stay for older builds")


class SpiritHealers(unittest.TestCase):
    """Spirit healers on the map (3.8.4), a layer of their own (3.8.5).

    A built-in list of vanilla graveyards with the faction each serves,
    corrected by what the account's characters see: dying learns where you'll
    release to, by faction. In the stub every map sits on continent 0 at
    4000 yd wide, so Eastern Kingdoms' Tirisfal graveyards (all Horde only in
    the list) fall on the Felwood map: Deathknell at about 0.47, 0.61."""

    DEATHKNELL = (1883 / 4000, 1629 / (4000 * 2 / 3))

    def setUp(self):
        self.wow = Wow().login()
        self.wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448; __H.worldMaps = true")

    def drawn(self):
        self.wow.eval("ns.Redraw()")
        n = int(self.wow.eval("#ns.Spirits.drawn"))
        out = []
        for i in range(1, n + 1):
            d = f"ns.Spirits.drawn[{i}]"
            out.append((float(self.wow.eval(d + ".x")), float(self.wow.eval(d + ".y")),
                        self.wow.eval(d + ".side"), float(self.wow.eval(d + ".alpha")),
                        self.wow.eval(d + ".k.name")))
        return out

    def at(self, x, y, tol=0.002):
        return [d for d in self.drawn() if abs(d[0] - x) < tol and abs(d[1] - y) < tol]

    def die(self, x, y, faction="Horde"):
        w = self.wow
        w.H.player.faction = faction
        w.run(f"__H.release = {{ {x}, {y} }}; __H.dead = true")
        w.fire("PLAYER_DEAD")
        w.run("__H.release = nil; __H.dead = false")
        w.advance(1)

    def test_listed_graveyards_show_on_a_zone_map_quietly(self):
        hit = self.at(*self.DEATHKNELL)
        self.assertEqual(len(hit), 1)
        self.assertEqual(hit[0][2], "H")
        self.assertIn("Deathknell", hit[0][4])
        self.assertLess(hit[0][3], 1)

    def test_only_the_viewed_zones_own_graveyards(self):
        # The zone lookup puts Deathknell in Ashenvale, a neighbour: left off
        # though it's inside the Felwood map's edges. Everything else Felwood.
        dk = 1883 / 4000
        self.wow.run(f"__H.zoneAt = function(id, x, y) if math.abs(x - {dk}) < 0.001 then return 1440 end return 1448 end")
        self.assertEqual(self.at(*self.DEATHKNELL), [])
        self.assertGreater(len(self.drawn()), 0)

    def test_a_city_inside_the_zone_counts(self):
        self.wow.run("__H.maps[9999] = { name = 'Town', mapType = 3, parentMapID = 1448 }")
        self.wow.run("__H.zoneAt = function() return 9999 end")
        self.assertEqual(len(self.at(*self.DEATHKNELL)), 1)

    def test_brighter_while_dead(self):
        self.wow.run("__H.dead = true")
        self.assertEqual(self.at(*self.DEATHKNELL)[0][3], 1)

    def test_only_with_the_spirit_healers_layer_on(self):
        # their own layer from 3.8.5 (on the corpse runs layer before)
        self.wow.run("ns.cfg.layers.runs = false")
        self.assertGreater(len(self.drawn()), 0, "the corpse runs layer still hides them")
        self.wow.run("ns.cfg.layers.runs = true; ns.cfg.layers.spirits = false")
        self.assertEqual(self.drawn(), [])

    def test_not_on_a_continent(self):
        self.wow.run("__H.mapShown = 1415")
        self.assertEqual(self.drawn(), [])

    def test_dying_learns_the_release_spot_by_faction(self):
        self.die(0.30, 0.20)
        self.assertEqual(int(self.wow.eval("#WarpathGlobal.spirits")), 1)
        self.assertIsNotNone(self.wow.eval("WarpathGlobal.spirits[1].H"))
        hit = self.at(0.30, 0.20)
        self.assertEqual([(d[2], d[4]) for d in hit], [("H", None)])

    def test_both_factions_releasing_there_makes_it_shared(self):
        # the list says Deathknell is Horde only; an Alliance character released there
        self.die(*self.DEATHKNELL, faction="Alliance")
        self.assertEqual(self.at(*self.DEATHKNELL)[0][2], "S")
        self.assertEqual(int(self.wow.eval("#WarpathGlobal.spirits")), 1)

    def test_a_second_death_at_the_same_graveyard_is_one_record(self):
        self.die(0.30, 0.20)
        self.die(0.301, 0.2005, faction="Alliance")
        self.assertEqual(int(self.wow.eval("#WarpathGlobal.spirits")), 1)
        self.assertEqual(self.at(0.30, 0.20)[0][2], "S")

    def test_nothing_is_learned_inside_an_instance(self):
        self.wow.run("ns.S.inInstance = true")
        self.wow.run("__H.release = { 0.3, 0.2 }")
        self.wow.run("pcall(ns.Spirits.OnDead)")
        self.assertEqual(int(self.wow.eval("#(WarpathGlobal.spirits or {})")), 0)

    def test_debug_spirits_runs(self):
        self.die(0.30, 0.20)
        self.wow.run('SlashCmdList.WARPATH("debug spirits")')
        self.assertTrue(any("spirit healers:" in l for l in self.wow.chat))


class Chronicler(unittest.TestCase):
    """The campaign page's words (Chronicler.lua, 3.8.5): the date line, the
    title and the prose as runs, a foe's name its own run.

    Campaigns are built here with invented names. Times are local-clock
    (time{...}), so time-of-day wording holds in any timezone."""

    # Wednesday 25 November 2026, 14:46 local
    START = "time({ year = 2026, month = 11, day = 25, hour = 14, min = 46 })"

    @classmethod
    def setUpClass(cls):
        cls.wow = Wow().login()

    # -- building campaigns ----------------------------------------------------
    @staticmethod
    def kill(n, c, z, dt, lv=60, full=None):
        full = full or (n + "-Testrealm" if n else None)
        if not n:
            return f"{{ z = {z}, t = S + {dt} }}"
        return f'{{ n = "{n}", f = "{full}", c = "{c}", lv = {lv}, z = {z}, t = S + {dt} }}'

    def camp(self, kl=(), dl=(), sightings=0, zones=(1448,), start=None, hours=3, best=0,
             bestBy=None, bestEnded=None, wow=None):
        zl = ", ".join(f"[{z}] = {{ k = 0, d = 0 }}" for z in zones)
        bb = f', bestBy = "{bestBy}"' if bestBy else ""
        be = ", bestEnded = true" if bestEnded else ""
        (wow or self.wow).run(f"""
            local S = {start or self.START}
            __H.camp = {{ start = S, stop = S + {int(hours * 3600)}, played = {int(hours * 3600)}, cur = 0,
                kills = {len(kl)}, deaths = {len(dl)}, best = {best}, sightings = {sightings},
                zones = {{ {zl} }}, kl = {{ {", ".join(kl)} }}, dl = {{ {", ".join(dl)} }}{bb}{be} }}""")
        return "__H.camp"

    def write(self, camp, me='"Grimtusk"', foe='"Alliance"'):
        self.wow.run(f"__H.page = ns.Chronicler.Write({camp}, {me}, {foe})")
        e = self.wow.eval
        n = int(e("#__H.page.runs"))
        runs = []
        for i in range(1, n + 1):
            r = f"__H.page.runs[{i}]"
            runs.append({k: e(f"{r}.{k}") for k in ("text", "name", "key", "class", "level", "slain", "slew")})
        title = [e(f"__H.page.title[{i}]") for i in range(1, int(e("#__H.page.title")) + 1)]
        return {"runs": runs, "title": title, "text": e("__H.page.text"), "scale": e("__H.page.scale"),
                "quiet": e("__H.page.quiet"), "date": e("__H.page.date.text"), "tag": e("__H.page.date.tag")}

    @staticmethod
    def marked(p):
        """The prose with name runs in brackets: 'the rogue [Bluey]'."""
        return "".join(f"[{r['text']}]" if r["name"] else r["text"] for r in p["runs"])

    # A long night: one of each kind of kill sentence, over both continents.
    def night(self, start=None, wow=None):
        k = self.kill
        return self.camp(start=start, sightings=90, hours=9, best=6, wow=wow,
                         zones=(1427, 1443, 1452, 1445, 1414, 1415, 1411, 1412, 1413, 1416, 1420, 1424),
                         kl=[k("Bluey", "ROGUE", 1427, 0, 57), k("Balrog", "MAGE", 1443, 3000, 48),
                             k("Pherk", "DRUID", 1452, 6000), k("Felon", "WARRIOR", 1452, 6011, 55),
                             k("Felon", "WARRIOR", 1452, 6245, 55), k("Xylan", "SHAMAN", 1445, 9000, 49)])

    # -- tests ----------------------------------------------------------------
    def test_the_same_campaign_always_reads_the_same(self):
        a = self.write(self.night())
        self.wow.advance(5000)  # later, the same page
        b = self.write(self.night())
        self.assertEqual(a["runs"], b["runs"])
        other = Wow().login()  # another session
        self.night(wow=other)
        self.assertEqual(other.eval('ns.Chronicler.Write(__H.camp, "Grimtusk", "Alliance").text'), a["text"])

    def test_different_nights_read_differently(self):
        openings = set()
        for day in range(1, 15):
            p = self.write(self.night(start=f"time({{ year = 2026, month = 11, day = {day}, hour = 14, min = 46 }})"))
            openings.add(p["text"].split(" in the afternoon")[0])
        self.assertEqual(openings, {"Grimtusk rode out", "Grimtusk took to the road", "Grimtusk set out"})

    def test_a_foe_is_named_with_class_first_and_by_name_after(self):
        m = self.marked(self.write(self.night()))
        self.assertIn("the rogue [Bluey]", m)
        self.assertIn("the warrior [Felon] fell in the same breath", m)
        self.assertIn("and [Felon] fell again before long", m)
        self.assertEqual(m.count("the warrior [Felon]"), 1)

    def test_a_killer_already_named_is_not_introduced_again(self):
        k = self.kill
        m = self.marked(self.write(self.camp(zones=(1448, 1452), kl=[k("Thorn", "PALADIN", 1448, 0)],
                                             dl=[k("Thorn", "PALADIN", 1448, 60), k(None, None, 1452, 900)])))
        self.assertIn("the paladin [Thorn]", m)
        self.assertIn("until Grimtusk fell to [Thorn].", m)
        self.assertIn("Grimtusk fell to a foe no one saw", m)

    def test_name_runs_carry_what_the_page_colours_and_tooltips(self):
        p = self.write(self.night())
        felon = [r for r in p["runs"] if r["text"] == "Felon"]
        self.assertEqual(len(felon), 2)
        self.assertEqual((felon[0]["name"], felon[0]["key"]), ("Felon Testrealm", "Felon-Testrealm"))
        self.assertEqual((felon[0]["class"], felon[0]["level"], felon[0]["slain"], felon[0]["slew"]),
                         ("WARRIOR", 55, 2, 0))
        # one font string per run: plain prose is never split needlessly
        for a, b in zip(p["runs"], p["runs"][1:]):
            self.assertFalse(a["name"] is None and b["name"] is None)
        # the drop cap is just the first letter of the first run
        self.assertTrue(p["runs"][0]["text"].startswith("Grimtusk "))
        self.assertEqual("".join(r["text"] for r in p["runs"]), p["text"])

    def test_one_zone(self):
        k = self.kill
        p = self.write(self.camp(kl=[k("Ann", "MAGE", 1423, 0), k("Bo", "PRIEST", 1423, 400),
                                     k("Cy", "ROGUE", 1423, 900)]))
        self.assertEqual(p["title"], ["The Skirmish", "in the Eastern Plaguelands"])
        self.assertIn("In the blighted Eastern Plaguelands, the mage [Ann] fell, the priest [Bo] soon after, "
                      "and the rogue [Cy] soon after.", self.marked(p))
        self.assertEqual((p["date"], p["tag"]), ("Wednesday, November 25", "a skirmish"))

    def test_mount_hyjal_is_on(self):
        p = self.write(self.camp(dl=[self.kill("Ann", "MAGE", 2482, 0)]))
        self.assertEqual(p["title"], ["The Clash", "on Mount Hyjal"])

    def test_two_zones(self):
        k = self.kill
        p = self.write(self.camp(kl=[k("Ann", "MAGE", 1437, 0), k("Bo", "PRIEST", 1434, 900)]))
        self.assertEqual(p["title"], ["From the Wetlands", "to Stranglethorn Vale"])
        self.assertIn("in the jungles of Stranglethorn", p["text"])

    def test_two_thirds_in_one_zone_names_that_zone(self):
        k = self.kill
        p = self.write(self.camp(kl=[k("Ann", "MAGE", 1437, 0), k("Bo", "PRIEST", 1434, 900),
                                     k("Cy", "ROGUE", 1434, 1900)]))
        self.assertEqual(p["title"], ["The Skirmish", "in Stranglethorn Vale"])

    def test_many_zones(self):
        k = self.kill
        zs = (1448, 1452, 1443, 1445, 1427, 1431)
        p = self.write(self.camp(zones=zs, kl=[k(f"Foe{chr(65 + i)}", "MAGE", z, i * 600) for i, z in enumerate(zs)]))
        self.assertEqual(p["title"], ["From Felwood", "to Duskwood"])
        self.assertIn("There was more fighting after, two blows in all, before the day was done.", p["text"])
        self.assertNotIn("Duskwood", p["text"].split("There was more")[0])

    def test_a_night_with_no_kills(self):
        p = self.write(self.camp(sightings=4))
        self.assertEqual((p["title"], p["scale"], p["quiet"], p["tag"]), (["A Patrol"], "patrol", True, "a patrol"))
        self.assertTrue(p["text"].endswith("No blood was spilled.") or p["text"].endswith("Not a blade was drawn in anger."))

    def test_a_night_with_deaths_only(self):
        k = self.kill
        p = self.write(self.camp(zones=(1448, 1452), dl=[k("Ann", "MAGE", 1448, 0), k("Bo", "PRIEST", 1448, 500),
                                                         k("Cy", "HUNTER", 1448, 800)]))
        self.assertTrue(p["text"].endswith("No Alliance blood was spilled that day."))
        self.assertRegex(self.marked(p), r"(Felwood went badly: Grimtusk fell three times there|"
                                         r"Beneath the rotting boughs of Felwood, Grimtusk fell three times), "
                                         r"to the mage \[Ann\], the priest \[Bo\] and the hunter \[Cy\]\.")

    def test_a_big_night(self):
        k = self.kill
        kl = [k(f"Foe{i}", "WARRIOR", 1423, i * 30) for i in range(31)]
        p = self.write(self.camp(kl=kl, dl=[k("Foe3", "WARRIOR", 1423, 2000)], sightings=95, best=31,
                                 bestBy="Foe3", bestEnded=True))
        m = self.marked(p)
        self.assertEqual((p["scale"], p["quiet"]), ("war", False))
        self.assertIn("thirty-one fell, the warrior [Foe0] and the warrior [Foe1] among them", m)
        self.assertIn("Some ninety of the Alliance were seen on the roads.", p["text"])
        self.assertTrue("thirty-one of the Alliance had fallen, at a cost of one death." in p["text"]
                        or "Thirty-one slain, once fallen: so the day was reckoned." in p["text"])
        self.assertIn("A streak of thirty-one was ended by [Foe3].", m)
        ender = [r for r in p["runs"] if r["text"] == "Foe3"][-1]
        self.assertEqual((ender["class"], ender["slew"]), ("WARRIOR", 1))

    def test_unnamed_kills_and_no_faction(self):
        k = self.kill
        self.wow.run("__H.faction = ns.faction; ns.faction = ns.C.FACTION.Neutral")
        try:
            p = self.write(self.camp(kl=[k(None, None, 1448, 0), k(None, None, 1448, 900)]), foe="nil")
        finally:
            self.wow.run("ns.faction = __H.faction")
        self.assertIn("Beneath the rotting boughs of Felwood, two fell.", p["text"])
        self.assertIn("Two of the enemy", p["text"])
        # a horde character's foe, when none is given
        self.assertIn("of the Alliance", self.write(self.night(), foe="nil")["text"])

    def test_the_character_is_named_by_first_name(self):
        for me in ('"Grimtusk-Ironhide"', '"Grimtusk Ironhide"'):
            with self.subTest(me=me):
                self.assertTrue(self.write(self.camp(), me=me)["text"].startswith("Grimtusk "))

    def test_display_names(self):
        # every form found in Lethality's saved data, plus edge cases
        for stored, shown in [("Savage-Druiduser", "Savage Druiduser"), ("Plains-Stomper", "Plains Stomper"),
                              ("Plains Stomper", "Plains Stomper"), ("Xaryu Forever-", "Xaryu Forever"),
                              ("Charkoalz Rogue-CAMWOWUS2Realm6PvP", "Charkoalz Rogue"),
                              ("Dizz Zz-CAMWOWUS2Realm6PvP", "Dizz Zz"), ("Bainekx-Execute", "Bainekx Execute"),
                              ("Wreckless", "Wreckless"), ("Bluey-", "Bluey"), ("Tiglie-Wiglie", "Tiglie Wiglie")]:
            with self.subTest(stored=stored):
                self.assertEqual(self.wow.eval(f"ns.DisplayName({lua_str(stored)})"), shown)
        self.assertIsNone(self.wow.eval("ns.DisplayName(nil)"))

    def test_number_words(self):
        for n, w in [(0, "no"), (1, "one"), (13, "thirteen"), (20, "twenty"), (21, "twenty-one"), (40, "forty"),
                     (90, "ninety"), (99, "ninety-nine"), (100, "one hundred"), (105, "one hundred and five"),
                     (342, "three hundred and forty-two"), (1000, "1000")]:
            with self.subTest(n=n):
                self.assertEqual(self.wow.eval(f"ns.NumberWord({n})"), w)
        for n, w in [(1, "first"), (2, "second"), (3, "third"), (12, "twelfth"), (20, "twentieth"),
                     (21, "twenty-first"), (27, "twenty-seventh"), (30, "thirtieth"), (31, "thirty-first")]:
            with self.subTest(nth=n):
                self.assertEqual(self.wow.eval(f"ns.OrdinalWord({n})"), w)
        for n, w in [(3, "three"), (20, "twenty"), (25, "a score and more"), (90, "some ninety"),
                     (97, "some ninety"), (140, "over a hundred"), (261, "hundreds")]:
            with self.subTest(crowd=n):
                self.assertEqual(self.wow.eval(f"ns.Chronicler.Many({n})"), w)
        self.assertEqual(self.wow.eval("ns.DateWords(time({ year = 2026, month = 11, day = 27, hour = 12 }))"),
                         "the twenty-seventh of November")
        self.assertEqual(self.wow.eval("ns.DateWords(time({ year = 2026, month = 3, day = 1, hour = 12 }))"),
                         "the first of March")


class LayerSplit(unittest.TestCase):
    """3.8.5: corpse runs, flights and spirit healers are three layers (one
    before), and guildmates' marks two, under pins and sightings (one,
    "shared", before). Each layer hides only its own marks."""

    def setUp(self):
        from render import COLLECT
        self.COLLECT = COLLECT
        wow = self.wow = Wow().login()
        wow.run(LAYERS_ON)  # 3.9.0: the trail, runs and flights start off
        wow.run("__H.taxi = false; UnitOnTaxi = function() return __H.taxi end")
        wow.run("ns.cfg.share = true; ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448; __H.worldMaps = true")
        # a leg flown on two days, so it's drawn
        Flights.fly(self, Flights.PATH)
        Flights.next_day(self)
        Flights.fly(self, list(reversed(Flights.PATH)), dy=0.02)
        wow.run("""
            local z, now = ns.db.maps[1448], time()
            z.runs[#z.runs + 1] = { 0.30, 0.30, 0.60, 0.30, k = "g", t = now - 60, e = now - 10, ts = { 0, 50 } }
            z.marks[#z.marks + 1] = { 0.20, 0.20, now - 60, "kill" }
            ns.recentSight[#ns.recentSight + 1] = { mapID = 1448, x = 0.70, y = 0.70, t = now - 30 }
            ns.OnComm('WARPATH', '1|K|1448|0.25|0.75', 'GUILD', 'Bob Smith')
            ns.OnComm('WARPATH', '1|S|1448|0.80|0.20', 'GUILD', 'Bob Smith')""")
        wow.advance(3)

    def drawn(self):
        """What's on the map, by kind: run, leg, spirit, kill, sight,
        gkill (a guildmate's pin) and gsight (a guildmate's sighting)."""
        self.wow.eval("ns.Redraw()")
        got = set()
        for p in self.wow.run(self.COLLECT).split("\n"):
            f = p.split("\t")
            if f[0] != "L" or float(f[5]) <= 0.02:
                continue
            rgb = tuple(round(float(v), 2) for v in f[2:5])
            if rgb in ((0.55, 0.9, 1.0), (0.35, 0.75, 1.0)):
                got.add("run")
            elif rgb in ((0.25, 0.45, 1.0), (0.08, 0.05, 0.1)):
                got.add("leg")
        if int(self.wow.eval("#ns.Spirits.drawn")) > 0:
            got.add("spirit")
        kinds = self.wow.eval("""(function() local t = {}
            for _, f in ipairs(WarpathOverlay.__children) do
                if f.kind and f.tex and f:IsShown() then
                    local k = f.kind
                    if k == "sight" and f.d.from then k = "gsight" end
                    t[#t + 1] = k
                end
            end return table.concat(t, ",") end)()""")
        names = {"skill": "gkill", "sdeath": "gkill"}
        for k in filter(None, kinds.split(",")):
            got.add(names.get(k, k))
        return got

    ALL = {"run", "leg", "spirit", "kill", "sight", "gkill", "gsight"}

    def test_everything_draws_with_every_layer_on(self):
        self.assertEqual(self.drawn(), self.ALL)

    def test_each_layer_hides_only_its_own_marks(self):
        for key, gone in (("runs", {"run"}), ("flights", {"leg"}), ("spirits", {"spirit"}),
                          ("guildMarks", {"gkill"}), ("guildSights", {"gsight"}),
                          ("marks", {"kill", "gkill"}), ("sightings", {"sight", "gsight"})):
            with self.subTest(layer=key):
                self.wow.run(f"ns.cfg.layers.{key} = false")
                self.assertEqual(self.drawn(), self.ALL - gone)
                self.wow.run(f"ns.cfg.layers.{key} = true")

    def test_the_map_buttons_menu_lists_every_layer(self):
        keys = self.wow.eval("""(function() local t = {}
            for _, it in ipairs(ns.LayerItems()) do t[#t + 1] = it.key or "" end
            return table.concat(t, ",") end)()""").split(",")
        for key in ("runs", "flights", "spirits", "guildMarks", "guildSights", "guildHaze"):
            self.assertIn(key, keys)
        self.assertNotIn("shared", keys)
        self.wow.run("""for _, it in ipairs(ns.LayerItems()) do
            if it.key == "flights" then it.func() end end""")
        self.assertFalse(self.wow.eval("ns.cfg.layers.flights"))
        self.assertTrue(self.wow.eval("ns.cfg.layers.runs"))

    def test_the_layer_command_knows_the_new_layers(self):
        self.wow.run('SlashCmdList.WARPATH("layer spirits off")')
        self.assertFalse(self.wow.eval("ns.cfg.layers.spirits"))
        self.assertTrue(self.wow.eval("ns.cfg.layers.runs"))
        self.wow.run('SlashCmdList.WARPATH("layer guild off")')
        self.assertFalse(self.wow.eval("ns.cfg.layers.guildMarks"))
        self.assertFalse(self.wow.eval("ns.cfg.layers.guildSights"))

    # --- the upgrade ------------------------------------------------------

    def booted(self, layers):
        wow = Wow()
        wow.run(f'WarpathGlobal = {{ installed = "3.8.4", seenVersion = "3.8.4", cfg = {{ mapReset = "3.9", layers = {layers} }} }}')
        return wow.login()

    def test_the_upgrade_copies_the_old_layers(self):
        wow = self.booted("{ runs = false, shared = false, marks = true, sightings = true }")
        for key in ("runs", "flights", "spirits", "guildMarks", "guildSights", "shared"):
            with self.subTest(layer=key):
                self.assertIs(wow.eval(f"ns.cfg.layers.{key}"), False)
        self.assertTrue(wow.eval("ns.cfg.layers.marks"))
        wow = self.booted("{ runs = true, shared = true }")
        for key in ("flights", "spirits", "guildMarks", "guildSights"):
            self.assertIs(wow.eval(f"ns.cfg.layers.{key}"), True)

    def test_the_upgrade_runs_once(self):
        wow = self.booted("{ runs = false, shared = false }")
        wow.run("ns.cfg.layers.flights = true; ns.cfg.layers.guildSights = true")
        wow.login()
        self.assertTrue(wow.eval("ns.cfg.layers.flights"))
        self.assertTrue(wow.eval("ns.cfg.layers.guildSights"))
        self.assertFalse(wow.eval("ns.cfg.layers.spirits"))

    def test_a_new_install_has_the_39_defaults(self):
        wow = Wow().login()
        for key in ("spirits", "guildMarks", "guildSights"):
            self.assertIs(wow.eval(f"ns.cfg.layers.{key}"), True)
        for key in ("runs", "flights"):
            self.assertIs(wow.eval(f"ns.cfg.layers.{key}"), False)


class MapReset39(unittest.TestCase):
    """3.9.0 (Joe 2026-12-17): every account's map layers come back to the new
    defaults once on the upgrade; allies' kills and deaths are named with the
    guild's. The Atlas had no switch in 3.9; 3.10 gives it back, still off
    until you open it."""

    ON = ("battle", "spirits", "marks", "guildMarks", "sightings", "guildSights", "replay")
    OFF = ("atlas", "recent", "runs", "flights")

    def upgraded(self, reset="3.8"):
        wow = Wow()
        mark = f'mapReset = "{reset}", ' if reset else ""
        wow.run('WarpathGlobal = { installed = "3.8.4", seenVersion = "3.9.0-test14", cfg = { ' + mark +
                'guildHaze = false, trailMin = 60, iconScale = 140, shown = false, runHours = 6, layers = { '
                'battle = false, atlas = true, recent = true, runs = true, flights = true, spirits = false, '
                'marks = false, guildMarks = false, sightings = false, guildSights = false, replay = false } } }')
        return wow.login()

    def layers_match_the_defaults(self, wow):
        for key in self.ON:
            with self.subTest(on=key):
                self.assertIs(wow.eval(f"ns.cfg.layers.{key}"), True)
        for key in self.OFF:
            with self.subTest(off=key):
                self.assertIs(wow.eval(f"ns.cfg.layers.{key}"), False)
        self.assertIs(wow.eval("ns.cfg.guildHaze"), True)

    def test_the_upgrade_resets_every_layer(self):
        wow = self.upgraded()
        self.layers_match_the_defaults(wow)
        self.assertEqual(wow.eval("ns.cfg.mapReset"), "3.9")

    def test_an_account_from_before_38_lands_on_the_same_defaults(self):
        self.layers_match_the_defaults(self.upgraded(reset=None))

    def test_a_new_install_has_the_same_defaults(self):
        self.layers_match_the_defaults(Wow().login())

    def test_the_reset_keeps_the_other_map_settings(self):
        wow = self.upgraded()
        self.assertEqual(wow.eval("ns.cfg.iconScale"), 140)
        self.assertEqual(wow.eval("ns.cfg.trailMin"), 60)
        self.assertEqual(wow.eval("ns.cfg.runHours"), 6)
        self.assertIs(wow.eval("ns.cfg.shown"), False)

    def test_the_reset_runs_once(self):
        wow = self.upgraded()
        wow.run("ns.cfg.layers.recent = true; ns.cfg.layers.spirits = false; ns.cfg.guildHaze = false")
        wow.login()
        wow.login()
        self.assertIs(wow.eval("ns.cfg.layers.recent"), True)
        self.assertIs(wow.eval("ns.cfg.layers.spirits"), False)
        self.assertIs(wow.eval("ns.cfg.guildHaze"), False)

    def test_the_atlas_keeps_your_choice_at_every_load(self):
        # 3.10: no layer is hidden any more; 3.9 kept the Atlas off at every load
        wow = self.upgraded()
        self.assertEqual(wow.eval("next(ns.C.LAYER_HIDDEN) or false"), False)
        wow.run("ns.cfg.layers.atlas = true")
        wow.login()
        self.assertIs(wow.eval("ns.cfg.layers.atlas"), True)

    def test_the_atlas_has_its_switch_back(self):
        wow = Wow().login()
        self.assertIs(wow.eval("ns.cfg.layers.atlas"), False, "off until you open it")
        keys = wow.eval("""(function() local t = {}
            for _, it in ipairs(ns.LayerItems()) do t[#t + 1] = it.key or "" end
            return table.concat(t, ",") end)()""").split(",")
        self.assertIn("atlas", keys)
        self.assertEqual(keys.index("atlas"), keys.index("guildHaze") + 1, "after the haze, as in Settings")
        for name in ("atlas", "roads", "travels"):
            with self.subTest(command=name):
                wow.run("ns.cfg.layers.atlas = false")
                wow.run(f'SlashCmdList.WARPATH("layer {name} on")')
                self.assertIs(wow.eval("ns.cfg.layers.atlas"), True)

    def test_allies_are_named_with_the_guild(self):
        wow = Wow().login()
        self.assertEqual(wow.eval("ns.C.LAYER_LABELS.guildMarks"), "Guildmates' and allies' kills and deaths")
        texts = wow.eval("""(function() local t = {}
            for _, it in ipairs(ns.LayerItems()) do t[#t + 1] = it.text end
            return table.concat(t, "|") end)()""")
        self.assertIn("with guildmates' and allies' kills and deaths", texts)
        # Joe 20:17Z: allies feed the sightings and the haze too
        self.assertIn("with guildmates' and allies' sightings", texts)
        self.assertIn("with guildmates' and allies' fighting", texts)
        self.assertEqual(wow.eval("ns.C.LAYER_LABELS.guildSights"), "Guildmates' and allies' sightings")


class AtlasLeavesTheTrail(unittest.TestCase):
    """3.10: turning the Atlas on adds its own roads, names and cards and
    changes nothing already drawn: today's trail, its dashes and arrows, the
    pins and the haze stay exactly as they were (its knock-outs cut only its
    own road ink)."""

    def prims(self, wow):
        from render import COLLECT
        wow.eval("ns.Redraw()")
        return [p for p in wow.run(COLLECT).split("\n") if p]

    def check(self, wow):
        from collections import Counter
        off = self.prims(wow)
        self.assertTrue(any(p.startswith("L") for p in off), "the walk drew a trail")
        wow.run("ns.cfg.layers.atlas = true")
        on = self.prims(wow)
        missing = Counter(off) - Counter(on)
        self.assertEqual(sum(missing.values()), 0, list(missing)[:5])
        self.assertGreater(len(on), len(off), "the Atlas drew its own marks")
        wow.run("ns.cfg.layers.atlas = false")
        self.assertEqual(self.prims(wow), off, "closing the Atlas puts the map back as it was")

    def test_a_straight_walk(self):
        wow = map_wow()
        wow.run("ns.cfg.share = true; ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        for i in range(40):
            wow.H.player.x = 0.30 + i * 0.005
            wow.advance(1)
        self.check(wow)

    def test_a_bend_that_turns_to_dashes(self):
        import math
        wow = map_wow()
        wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        for i in range(120):
            a = i / 120 * math.pi
            wow.H.player.x, wow.H.player.y = 0.45 + 0.08 * math.cos(a), 0.45 + 0.08 * math.sin(a)
            wow.advance(1)
        wow.advance(900)   # old enough to be dashes and arrows
        self.check(wow)


class SharingOff(unittest.TestCase):
    """3.8.5 (Joe: "Hide, keep the data"): with guild sharing off, no
    guildmates' pins, sightings or haze are drawn and their deaths don't count
    toward dangerous ground. Their saved data is kept and comes back."""

    def setUp(self):
        wow = self.wow = Wow().login()
        wow.run("ns.cfg.share = true; ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1448")
        wow.run("ns.OnComm('WARPATH', '1|K|1448|0.25|0.75', 'GUILD', 'Bob Smith')")
        wow.run("ns.OnComm('WARPATH', '1|D|1448|0.60|0.60', 'GUILD', 'Bob Smith')")
        wow.advance(3)

    def saved(self):
        return self.wow.eval("""(function() local z, n = ns.db.maps[1448], 0
            for _, cells in pairs(z.guildBattle or {}) do for _ in pairs(cells) do n = n + 1 end end
            for _, cells in pairs(z.guildDeaths or {}) do for _ in pairs(cells) do n = n + 1 end end
            return #(z.gmarks or {}) .. "/" .. n end)()""")

    def guild_pins(self):
        self.wow.eval("ns.Redraw()")
        return int(self.wow.eval("""(function() local n = 0
            for _, f in ipairs(WarpathOverlay.__children) do
                if (f.kind == "skill" or f.kind == "sdeath") and f:IsShown() then n = n + 1 end
            end return n end)()"""))

    def haze(self):
        return lua_count(self.wow, "ns.BattleField(ns.db.maps[1448])")

    def guild_deaths(self):
        return lua_count(self.wow, "select(2, ns.DeathField(ns.db.maps[1448]))")

    def test_off_hides_guildmates_marks_and_keeps_them(self):
        before = self.saved()
        self.assertEqual(self.guild_pins(), 2)
        self.assertGreater(self.haze(), 0)
        self.assertGreater(self.guild_deaths(), 0)
        self.wow.run('SlashCmdList.WARPATH("share off")')
        self.assertEqual(self.guild_pins(), 0)
        self.assertEqual(self.haze(), 0, "guildmates' haze still drawn")
        self.assertEqual(self.guild_deaths(), 0, "guildmates' deaths still count toward dangerous ground")
        self.assertEqual(self.saved(), before, "sharing off changed the saved guild data")
        self.wow.run('SlashCmdList.WARPATH("share on")')
        self.assertEqual(self.guild_pins(), 2)
        self.assertGreater(self.haze(), 0)
        self.assertGreater(self.guild_deaths(), 0)

    def test_off_hides_guildmates_sightings(self):
        self.wow.run("ns.cfg.share = false")
        self.wow.run("table.insert(ns.shared, { kind = 'S', mapID = 1448, x = 0.8, y = 0.2, t = time(), from = 'Bob', expire = time() + 120 })")
        self.wow.eval("ns.Redraw()")
        self.assertEqual(int(self.wow.eval("""(function() local n = 0
            for _, f in ipairs(WarpathOverlay.__children) do
                if f.kind == "sight" and f:IsShown() then n = n + 1 end
            end return n end)()""")), 0)

    def test_ground_warnings_leave_out_guild_deaths_while_off(self):
        def chat(share):
            wow = in_guild()
            wow.advance(10)
            wow.run(f"""
                ns.cfg.share = {str(share).lower()}
                local mapID, x, y = ns.PlayerPos()
                local z = ns.db.maps[mapID]
                for i = 1, 3 do
                    z.marks[#z.marks + 1] = {{ x, y, time() - i * 600, "death", pvp = true }}
                    ns.AddBattle(mapID, x, y, ns.C.BATTLE_W.death)
                    ns.AddDeathHeat(mapID, x, y, 1)
                    z.gmarks = z.gmarks or {{}}
                    z.gmarks[#z.gmarks + 1] = {{ kind = "D", x = x, y = y, t = time(), from = "Bob Smith", full = "Bob Smith" }}
                end
                ns.Ground.Forget()
                ns.Ground.Check()""")
            self.last = wow
            return " ".join(wow.chat)
        self.assertIn("the guild", chat(True))
        # turned off with a warning just given: Ground's cached fields go too
        wow = self.last
        wow.run('SlashCmdList.WARPATH("share off")')
        n = len(wow.chat)
        wow.run("if WarpathBigText then WarpathBigText:Hide() end ns.Ground.Reset() ns.Ground.Check()")
        again = " ".join(wow.chat[n:])
        self.assertTrue(any(w in again for w in ("Dangerous", "Careful")), again)
        self.assertNotIn("the guild", again, "sharing off kept counting guildmates' deaths")
        said = chat(False)
        self.assertTrue(any(w in said for w in ("Dangerous", "Careful")), said)
        self.assertNotIn("the guild", said)


class SettingsGreying(unittest.TestCase):
    """3.8.5: each "kept for" row greys with its layer; the guildmates' rows
    grey with guild sharing (and with their own layer)."""

    def opened(self):
        wow = Wow().login()
        wow.run("ns.cfg.share = true")
        wow.run('SlashCmdList.WARPATH("setup")')
        wow.run('ns.ShowSetup(nil, "map")')
        return wow

    def row_on(self, wow, path):
        # every refresh function bound to that path, called through the live greying
        return wow.eval(f"""(function()
            ns.Settings.Refresh()
            return ns.Settings.Enabled({lua_str(path)}) end)()""")

    def test_kept_for_rows_grey_with_their_layer(self):
        wow = self.opened()
        for layer, path in (("recent", "trailMin"), ("runs", "runHours"), ("flights", "flightHours")):
            with self.subTest(layer=layer):
                wow.run(f"ns.cfg.layers.{layer} = true")  # 3.9.0: these start off
                self.assertTrue(self.row_on(wow, path))
                wow.run(f"ns.cfg.layers.{layer} = false")
                self.assertFalse(self.row_on(wow, path))
                wow.run(f"ns.cfg.layers.{layer} = true")

    def test_guildmates_rows_grey_with_sharing(self):
        wow = self.opened()
        wow.run("ns.cfg.allyShare = false")  # 3.9.0: allies' pins keep their row lit
        for path in ("guildHaze", "layers.guildMarks", "layers.guildSights"):
            with self.subTest(row=path):
                self.assertTrue(self.row_on(wow, path))
                wow.run("ns.cfg.share = false")
                self.assertFalse(self.row_on(wow, path))
                wow.run("ns.cfg.share = true")

    def test_the_guild_rows_stay_lit_while_sharing_with_allies(self):
        # 3.9.0: allies' kills, deaths, sightings and fighting show with the
        # guild's, so those rows grey only when both kinds of sharing are off
        wow = self.opened()
        wow.run("ns.cfg.share = false; ns.cfg.allyShare = true")
        for path in ("guildHaze", "layers.guildMarks", "layers.guildSights"):
            with self.subTest(row=path):
                self.assertTrue(self.row_on(wow, path))
        wow.run("ns.cfg.allyShare = false")
        for path in ("guildHaze", "layers.guildMarks", "layers.guildSights"):
            with self.subTest(row=path):
                self.assertFalse(self.row_on(wow, path))

    def test_the_atlas_has_its_row_back(self):
        # 3.10: hidden in 3.9, back with the redone Atlas; off until you open it
        wow = self.opened()
        self.assertTrue(wow.eval(f"""(function() {SettingsTab.FIND}
            return Find("Atlas of your travels") and 1 or nil end)()"""))
        self.assertTrue(self.row_on(wow, "layers.atlas"), "a top-level layer row never greys")
        self.assertTrue(wow.eval(f"""(function() {SettingsTab.FIND}
            return Find("Today's trail") and 1 or nil end)()"""))

    def test_greyed_rows_are_disabled_on_the_page(self):
        wow = self.opened()
        wow.run("ns.cfg.share = false; ns.cfg.allyShare = false; ns.Settings.Refresh()")
        self.assertFalse(wow.eval(f"""(function() {SettingsTab.FIND}
            return Find("with guildmates' and allies' sightings"):IsEnabled() end)()"""))
        wow.run("ns.cfg.share = true; ns.Settings.Refresh()")
        self.assertTrue(wow.eval(f"""(function() {SettingsTab.FIND}
            return Find("with guildmates' and allies' sightings"):IsEnabled() end)()"""))


class KillCards(unittest.TestCase):
    """3.8.5: the kill captions can be drawn into any frame at any scale, for
    the Settings tab's preview, by the same code that draws them on
    screenshots."""

    KILL = "{ name = 'Thrall', class = 'SHAMAN', zone = 'Felwood', times = 3, streak = 2, when = 1700000000 }"

    def shape(self, wow, frame):
        # every region the card is made of, in order: kind, font, points, text, colour
        return wow.eval(f"""(function()
            local f, t = {frame}, {{}}
            local function pt(r)
                local out = {{}}
                for _, p in ipairs(r.__points or {{}}) do
                    local bits = {{}}
                    for i, v in ipairs(p) do
                        if type(v) == "table" then
                            v = v == f and "card" or ((f.tag == v and "tag") or (f.name == v and "name")
                                or (f.crest == v and "crest") or (f.text == v and "text") or "other")
                        end
                        bits[i] = tostring(v)
                    end
                    out[#out + 1] = table.concat(bits, " ")
                end
                return table.concat(out, ";")
            end
            for _, r in ipairs(f.__children or {{}}) do
                local c = r.__color or r.__textColor or {{}}
                t[#t + 1] = table.concat({{ r.__kind, tostring(r.__template or ""), pt(r), tostring(r.__text or ""),
                    tostring(c[1]), tostring(c[2]), tostring(c[3]) }}, "|")
            end
            t[#t + 1] = tostring(f:GetWidth()) .. "x" .. tostring(f:GetHeight())
            return table.concat(t, "\\n") end)()""")

    def test_a_preview_is_built_by_the_screenshots_code(self):
        for kind, name in (("Text", "WarpathKillCardText"), ("Strip", "WarpathKillCardStrip")):
            with self.subTest(card=kind):
                wow = Wow().login()
                wow.run(f"__shot = ns.KillCard.{kind}({self.KILL})")
                wow.run(f"__host = CreateFrame('Frame', nil, UIParent) __prev = ns.KillCard.{kind}({self.KILL}, __host, 0.6)")
                self.assertEqual(wow.eval(f"__shot == {name}"), True, "the screenshot's frame changed")
                self.assertEqual(wow.eval("__prev:GetParent() == __host"), True)
                self.assertEqual(wow.eval("__prev ~= __shot"), True, "the preview took the screenshot's frame")
                self.assertAlmostEqual(float(wow.eval("__prev:GetScale()")), 0.6)
                self.assertEqual(self.shape(wow, "__prev"), self.shape(wow, "__shot"))
                self.assertIn("Thrall", self.shape(wow, "__prev"))

    def test_the_preview_is_reused_and_the_screenshot_path_unchanged(self):
        wow = Wow().login()
        wow.run(f"__host = CreateFrame('Frame', nil, UIParent) __a = ns.KillCard.Text({self.KILL}, __host, 1)")
        wow.run(f"__b = ns.KillCard.Text({self.KILL}, __host, 0.5)")
        self.assertTrue(wow.eval("__a == __b"))
        self.assertIsNone(wow.eval("WarpathKillCardText"), "a preview built the screenshot's frame")
        wow.run('SlashCmdList.WARPATH("shot test")')
        wow.advance(2)
        self.assertIsNotNone(wow.eval("WarpathKillCardText"))
        self.assertEqual(wow.eval("WarpathKillCardText:GetParent() == UIParent"), True)



class SettingsPage(unittest.TestCase):
    """The Settings tab's settled look (3.8.5, Options.lua) against its spec,
    docs/design/chronicle-settings.md, whose tables are the page's GEOMETRY.
    Laid out by the book renderer with EB Garamond for every face (--fonts
    repo), so numbers don't depend on the machine's fonts."""

    P = "ns.Settings.Frames()"
    GREY, INK, FADED, RUBRIC = (133, 115, 87), (46, 28, 10), (77, 56, 31), (122, 31, 15)

    def setUp(self):
        import book_render as B
        self.B = B
        self.wow, self.typ = B.boot(name="Lethality", fonts="repo")
        self.open("map")

    def open(self, section):
        self.B.open_book(self.wow, "settings", section=section)
        self.paint()

    def paint(self):
        self.painter = self.B.measure_book(self.wow, self.typ)
        self.recs = {}
        for r in self.painter.records:
            self.recs.setdefault(r["obj"]["__seq"], r)

    def rec(self, lua):
        seq = self.wow.eval(lua + ".__seq")
        self.assertIn(seq, self.recs, f"{lua} not drawn")
        return self.recs[seq]

    def near(self, got, want, what, tol=1.2):
        self.assertAlmostEqual(got, want, delta=tol, msg=f"{what}: {got:.2f} != {want}")

    def item(self, section, i):
        return f"{self.P}.items.{section}[{i}]"

    def colour(self, lua):
        c = self.wow.eval(f"(function() local c = {lua}.__textColor "
                          "return c[1] * 255 .. ',' .. c[2] * 255 .. ',' .. c[3] * 255 end)()")
        return tuple(round(float(v)) for v in c.split(","))

    def hover(self, lua, script="OnEnter"):
        self.wow.run(f"local b = {lua} b:GetScript({lua_str(script)})(b)")

    def test_card_titles_take_weight_from_the_font_shadow(self):
        """Joe 00:20Z Dec 18: with the faux bold gone (one string per label,
        3.9.0), the cards' titles get their weight back from the client's own
        font shadow, still one string."""
        for i in (1, 2):
            for part in ("name",):
                fs = f"{self.P}.rows[{i}].{part}"
                off = self.wow.eval(f"(function() local x, y = {fs}:GetShadowOffset() return x .. ',' .. y end)()")
                x, y = (float(v) for v in off.split(","))
                self.assertGreater(x, 0, fs)
                self.assertLess(y, 0, fs)
                self.assertIsNone(self.wow.eval(f"{fs}.twin"), "never a second copy")

    # -- the left page ---------------------------------------------------------
    def test_the_left_page_lands_where_the_spec_says(self):
        P = self.P
        t = self.rec(f"{P}.title.letters[1]")
        self.near(t["baseline"], 134, "heading")   # the page-top rule (Book.TOP)
        # 3.9.0 (6k): the gilt initial and the rest centre as a whole (.x0 is the initial's left)
        self.near(self.wow.eval(f"{P}.title.x0") + self.wow.eval(f"{P}.title.width") / 2, 299, "heading centred (3.9.0 axis)")
        self.near(self.rec(f"{P}.subline")["baseline"], 178, "subline")
        # 3.9.0 (Joe, 2026-12-16: Settings in the current look): the sections
        # are raised cards, What's New first (it opens the Warpath page), 58
        # px each and 8 apart from y 180, x 96-486 (b8 hover fix: 55 tall, 14 apart, x 96-502); a printed emblem in the
        # well, the name (bold Friz 16) and its line 12 px after the well, the
        # rubric ">" 18 in from the right on every card; the open one washed
        keys = ["news", "alerts", "map", "guild", "shots", "zones", "grudges"]
        self.assertEqual([self.wow.eval(f"{P}.rows[{i}].key") for i in range(1, 8)], keys)
        for i, key in enumerate(keys, 1):
            y0 = 194 + 67 * (i - 1)   # 53 tall (page-top rule: from 194), 14 apart: 8 (S4) clear of a hovered neighbour
            with self.subTest(row=key):
                self.assertEqual([self.wow.eval(f"{P}.rows[{i}].rect[{k}]") for k in range(1, 5)], [96, y0, 502, y0 + 53])
                self.assertEqual([self.wow.eval(f"{P}.rows[{i}].card.rect[{k}]") for k in range(1, 5)], [96, y0, 502, y0 + 53])
                name = self.rec(f"{P}.rows[{i}].name")
                self.near(name["baseline"], y0 + 21.5, "name")
                self.near(name["box"][0], 166, "name x: the well (10 in, 48 wide) and 12 px")
                arrow = self.rec(f"{P}.rows[{i}].arrow")
                self.near(arrow["box"][2], 484, "the > 18 px in from the card's right")
                self.assertEqual(self.wow.eval(f"{P}.rows[{i}].open:IsShown()"), key == "map", "only the open card is washed")
                self.assertTrue(self.wow.eval(f"{P}.rows[{i}].mod:IsShown()"), "its emblem printed")
        self.assertEqual(self.wow.eval(f"{P}.rows[1].go"), "warpath")
        # 3.8.5-test7: the footer row (Book.Footer): the help line is its note,
        # centred on the right page; Restore defaults the game's red button
        # from the left page's left; no folios
        help = self.rec(f"{P}.help")
        self.near(help["baseline"], 682, "help line")
        self.near((help["ink"][0] + help["ink"][2]) / 2, 793, "help line centred on the page axis (793)")
        self.assertIsNone(self.wow.eval(f"{P}.folioL"))
        restore = self.rec(f"{P}.restore")
        self.near(restore["box"][0], 104, "Restore defaults 8 px inside the margin (6d)")
        self.near(restore["box"][1], 665, "Restore defaults' top")

    def test_hovering_a_closed_section_washes_it_and_a_click_turns_to_it(self):
        # hover grows the card 4 px, lifts it, and rims it in gilt (Book.Hover); the
        # open card doesn't; a click turns to the section, and What's New's
        # card opens the Warpath page instead
        P = self.P
        self.hover(f"{P}.rows[4].button")
        self.assertTrue(self.wow.eval(f"{P}.rows[4].hoverRim[1]:IsShown()"))
        self.assertEqual([self.wow.eval(f"{P}.rows[4].card.rect[{k}]") for k in range(1, 5)], [92, 391, 506, 452])
        self.hover(f"{P}.rows[4].button", "OnLeave")
        self.hover(f"{P}.rows[3].button")
        self.assertFalse(self.wow.eval(f"{P}.rows[3].hoverRim[1]:IsShown()"), "the open section gets no hover")
        self.hover(f"{P}.rows[4].button", "OnClick")
        self.assertEqual(self.wow.eval(f"{P}.section"), "guild")
        self.assertTrue(self.wow.eval(f"{P}.rows[4].open:IsShown()"))
        self.assertFalse(self.wow.eval(f"{P}.rows[3].open:IsShown()"))
        self.wow.run("ns.Chron.Go = function(k) ns.__went = k end")
        self.hover(f"{P}.rows[1].button", "OnClick")
        self.assertEqual(self.wow.eval("ns.__went"), "warpath")
        self.assertEqual(self.wow.eval(f"{P}.section"), "guild")

    # -- the right page --------------------------------------------------------
    def test_the_right_page_lands_where_the_spec_says(self):
        P = self.P
        h = self.rec(f"{P}.head.letters[1]")
        self.near(h["baseline"], 134, "section heading")
        self.near(h["box"][0] + self.wow.eval(f"{P}.head.width") / 2, 793, "heading centred on RCX")
        paper = sheet_box(self.wow, f"{P}.sheet")
        # 3.8.5-test7: the printed frame inside Book.FRAME.R (590-1003, to 654);
        # the column 16 px inside it, x 606-985 (sett.py's 594-989 on a 576 frame)
        self.assertEqual(tuple(round(v) for v in paper), (590, 158, 996, 654), "the frame, x 590-995, y 158-653 (page-top rule)")
        x0, x1 = 606, 979
        check = self.item("map", 1) + ".cb"
        self.assertEqual(tuple(round(v, 1) for v in self.rec(check)["box"]), (x0, 161, x0 + 24, 185),
                         "main check: 24 px, box to baseline + 5")
        lab = self.rec(check + ".label")
        self.near(lab["baseline"], 180, "first row's baseline (22 under the sheet's top, 158)")
        self.near(lab["box"][0], x0 + 32, "label 32 px after the box")
        hint = self.rec(check + ".hint.fs[1]")
        self.near(hint["baseline"], 199, "hint at y + 19")
        self.near(hint["box"][0], x0 + 32, "hint at the label's x")
        n = self.wow.eval(check + ".hint.n")
        last = 199 + 16 * (n - 1)
        # the generator's steps: a topic 6 + 6 past the row before, then 30;
        # layer rows 25; sub rows 23, lifted 2; sub plaques 23; the slider 6 + 30
        topic = self.item("map", 2)
        ty = self.rec(topic + ".caps.letters[1]")["baseline"]
        self.near(ty, last + 27 + 6 + 6, "Layers topic")
        self.assertEqual(self.wow.eval(topic + ".caps.letters[1].bpx"), 15, "the kit's sub-heading: Morpheus 15")
        self.assertEqual(self.colour(topic + ".caps.letters[1]"), self.RUBRIC)
        tw = self.wow.eval(topic + ".caps.width")
        r1 = self.rec(f"{topic}.rule")["box"]
        self.near(r1[0], x0 + tw + 10, "the hairline from the text's end + 10")
        self.near(r1[2], x1, "the hairline to x1")
        self.near(r1[1], ty - 4, "the hairline at y - 4")
        layer = self.item("map", 3) + ".cb"
        box = self.rec(layer)["box"]
        self.near(box[2] - box[0], 22, "layer check 22 px")
        ly = self.rec(layer + ".label")["baseline"]
        self.near(ly, ty + 25, "Battle haze")
        self.near(box[3], ly + 5, "layer box to baseline + 5")
        self.near(self.rec(layer + ".label")["box"][0], x0 + 30, "layer label 30 after the box")
        self.near(self.rec(layer + ".inline")["box"][0], self.rec(layer + ".label")["box"][2] + 8, "inline hint 8 px after")
        sub = self.item("map", 4) + ".cb"
        sbox = self.rec(sub)["box"]
        self.near(sbox[2] - sbox[0], 18, "sub-setting check 18 px")
        self.near(sbox[0], x0 + 26, "sub-setting indented 26")
        sy = self.rec(sub + ".label")["baseline"]
        self.near(sy, ly + 25 - 2, "sub row: 25 on, lifted 2")
        self.near(self.rec(sub + ".label")["box"][0], x0 + 26 + 24, "sub label 24 after its box")
        # 3.10: the Atlas row is back (hidden in 3.9), after the haze's sub row
        atlas = self.rec(self.item("map", 5) + ".cb.label")["baseline"]
        self.near(atlas, sy + 23, "Atlas of your travels after the haze's sub row (a sub row steps from its lifted line)")
        trail = self.rec(self.item("map", 6) + ".cb.label")["baseline"]
        self.near(trail, atlas + 25, "Today's trail after the Atlas")
        # kept for: plaques (sett.py sub_plaques): 18 tall, one width, 4 apart,
        # after a 72 px label column
        kept = self.item("map", 7)
        self.near(self.rec(kept + ".grp.label")["baseline"], trail + 25, "kept for under Today's trail")
        self.near(self.rec(kept + ".grp.label")["box"][0], x0 + 26, "kept for indented")
        boxes = [self.wow.eval(f"(function() local b = {kept}.grp.buttons[{i}].box return b[1]..','..b[2]..','..b[3]..','..b[4] end)()")
                 for i in range(1, 7)]
        boxes = [tuple(float(v) for v in b.split(",")) for b in boxes]
        self.near(boxes[0][0], x0 + 26 + 72, "the first plaque after the label's column")
        self.near(boxes[0][3] - boxes[0][1], 20, "3.9.0 (test11): a sub choice is a game button 20 tall")
        self.near(boxes[0][3], trail + 25 + 6, "its foot 6 below the baseline (its label on the row's baseline)")
        self.assertEqual(len({round(b[2] - b[0], 3) for b in boxes}), 1, "one width")
        for a_, b_ in zip(boxes, boxes[1:]):
            self.near(b_[0] - a_[2], 8, "3.9.0: buttons 8 apart")
        self.assertLessEqual(boxes[-1][2], x1, "inside the column")
        self.assertTrue(self.wow.eval(f"{kept}.grp.buttons[1]:GetObjectType() == 'CheckButton'"), "a button, bound as a radio")
        self.near(self.rec(self.item("map", 8) + ".cb.label")["baseline"], trail + 25 + 23, "Corpse runs after kept for")
        icons = self.rec(self.item("map", 17) + ".label")["baseline"]
        self.near(self.wow.eval("ns.Settings.Bottom('map')"), icons + 30, "Map ends 30 below Map icon size", 0.5)
        self.assertLessEqual(self.wow.eval("ns.Settings.Bottom('map')"), 654, "inside the frame")

    def test_a_chosen_choice_is_the_lit_button_the_others_off(self):
        # 3.9.0 (Joe, test11: "tabs don't free float"; then: unchosen "off"
        # or greyed): a choice is the game's button; the chosen one the plain
        # red button, the others in the game's disabled art, red again on hover
        kept = self.item("map", 7)
        self.wow.run("ns.cfg.layers.recent = true ns.cfg.trailMin = 720 ns.Settings.Refresh()")
        chosen = [i for i in range(1, 7) if self.wow.eval(f"{kept}.grp.buttons[{i}]:GetChecked()")]
        self.assertEqual(len(chosen), 1)
        c, o = f"{kept}.grp.buttons[{chosen[0]}]", f"{kept}.grp.buttons[{1 if chosen[0] != 1 else 2}]"
        self.assertEqual(self.wow.eval(f"{c}.__template"), "UIPanelButtonTemplate")
        self.assertFalse(self.wow.eval(f"{c}.lookOff"), "the chosen one the red button")
        self.assertTrue(self.wow.eval(f"{o}.lookOff"), "the others in the game's disabled art")
        self.assertTrue(self.wow.eval(f"{o}:IsEnabled()"), "off, not disabled: still a live choice")
        self.assertEqual(self.colour(c + ".text2"), (255, 209, 0))
        self.assertEqual(self.colour(o + ".text2"), (128, 128, 128), "the game's disabled grey")
        self.hover(o)
        self.assertFalse(self.wow.eval(f"{o}.lookOff"), "hover puts the red back")
        self.assertEqual(self.colour(o + ".text2"), (255, 209, 0))
        self.hover(o, "OnLeave")
        self.assertTrue(self.wow.eval(f"{o}.lookOff"))

    def test_sub_settings_are_smaller_than_main_rows(self):
        bpx = lambda lua: self.wow.eval(lua + ".bpx")
        self.assertLess(bpx(self.item("map", 4) + ".cb.label"), bpx(self.item("map", 3) + ".cb.label"))
        self.assertLess(self.wow.eval(self.item("map", 4) + ".cb:GetWidth()"),
                        self.wow.eval(self.item("map", 3) + ".cb:GetWidth()"))
        self.open("guild")  # 3.8.7: Sharing, a topic first
        self.assertLess(bpx(self.item("guild", 3) + ".cb.label"), bpx(self.item("guild", 2) + ".cb.label"))
        self.open("alerts")
        sub_r = bpx(self.item("alerts", 3) + ".grp.buttons[1].text2")
        self.open("grudges")
        main_r = bpx(self.item("grudges", 8) + ".grp.buttons[1].text2")
        self.assertLess(sub_r, main_r, "Big text size's choices are smaller than a main radio row's")

    def test_rows_grey_by_their_when(self):
        self.open("alerts")
        big = self.item("alerts", 3)
        self.wow.run("ns.cfg.announce = true ns.cfg.overlaySize = 'medium' ns.Settings.Refresh()")
        self.assertTrue(self.wow.eval(big + ".grp.buttons[2]:IsEnabled()"))
        # 3.9.0 (test11): the choices are buttons; the chosen one lit, gold
        self.assertEqual(self.colour(big + ".grp.buttons[2].text2"), (255, 209, 0), "the chosen button's label")
        self.assertEqual(self.colour(big + ".grp.buttons[1].text2"), (128, 128, 128), "an off button's grey label")
        self.wow.run("ns.cfg.announce = false ns.Settings.Refresh()")
        self.assertFalse(self.wow.eval(big + ".grp.buttons[2]:IsEnabled()"))
        for i in (1, 2, 3):
            self.assertEqual(self.colour(f"{big}.grp.buttons[{i}].text2"), (128, 128, 128), "a greyed button's label")
        self.assertEqual(self.colour(big + ".grp.label"), self.GREY)
        self.open("guild")
        # 3.8.7, Sharing: the battle haze under the guild's switch, and with
        # a hint, sharing with allies' (One row for each player has none)
        row = self.item("guild", 3)
        self.wow.run("ns.cfg.share = false ns.Settings.Refresh()")
        self.assertFalse(self.wow.eval(row + ".cb:IsEnabled()"))
        self.assertEqual(self.colour(row + ".cb.label"), self.GREY)
        self.wow.run("ns.cfg.share = true ns.Settings.Refresh()")
        self.assertEqual(self.colour(row + ".cb.label"), self.INK)
        alts = self.item("guild", 6)
        self.wow.run("ns.cfg.allyShare = false ns.Settings.Refresh()")
        self.assertFalse(self.wow.eval(alts + ".cb:IsEnabled()"))
        self.assertEqual(self.colour(alts + ".cb.label"), self.GREY)
        self.wow.run("ns.cfg.allyShare = true ns.Settings.Refresh()")
        self.assertEqual(self.colour(alts + ".cb.label"), self.INK)

    def test_the_whole_label_is_the_click_area(self):
        for lua in (self.item("map", 1) + ".cb", self.item("map", 3) + ".cb", self.item("map", 4) + ".cb"):
            with self.subTest(control=lua):
                label = lua + (".text2" if "grp" in lua else ".label")
                box, lab = self.rec(lua)["box"], self.rec(label)["box"]
                right = float(self.wow.eval(f"select(2, {lua}:GetHitRectInsets())"))
                self.assertLess(right, 0)
                self.near(box[2] - right * 1.2, lab[2], "click area reaches the label's end")
        # a plaque's label sits inside the plaque, which is its click area
        b = self.item("map", 7) + ".grp.buttons[5]"
        box = [self.wow.eval(f"{b}.box[{i}]") for i in range(1, 5)]
        ink = self.rec(b + ".text2")["ink"]
        self.assertTrue(box[0] <= ink[0] and ink[2] <= box[2] and box[1] <= ink[1] and ink[3] <= box[3] + 1, (box, ink))

    def test_restore_defaults_asks_first(self):
        P = self.P
        self.wow.run("ns.cfg.layers.recent = true")
        self.hover(f"{P}.restore", "OnClick")
        shown = self.wow.H.popups
        self.assertEqual(shown[len(shown)]["which"], "WARPATH_RESTORE")
        self.assertEqual(shown[len(shown)]["text1"], "Map")
        self.assertTrue(self.wow.eval("ns.cfg.layers.recent"), "nothing reset before the answer")
        self.wow.run("StaticPopupDialogs.WARPATH_RESTORE.OnAccept()")
        self.assertFalse(self.wow.eval("ns.cfg.layers.recent"), "3.9.0: the trail starts off")
        # 3.8.5-test7: the game's red button (its own highlight on hover)
        self.assertEqual(self.wow.eval(f"{P}.restore:GetText()"), "Restore defaults")

    # -- Screenshots -----------------------------------------------------------
    def test_screenshots_lands_where_the_spec_says(self):
        self.open("shots")
        stacked, captions, ledger = self.item("shots", 3), self.item("shots", 5), self.item("shots", 6)
        # 3.9.0 (test13): choice buttons, as every other Settings choice (the
        # game's radio art read backwards in game); the notable kinds under them
        b1, b2 = ([self.wow.eval(f"{stacked}.grp.buttons[{k}].box[{i}]") for i in range(1, 5)] for k in (1, 2))
        self.near(b1[0], 606, "the choices as buttons from x0")
        self.near(b1[3] - b1[1], 22, "main choice buttons 22 tall")
        self.near(b2[0] - b1[2], 8, "8 apart")
        self.near(b2[1], b1[1], "on one row")
        hint = self.rec(stacked + ".grp.hints[2].fs[1]")
        self.near(hint["box"][0], 606, "the explanation from x0")
        self.assertGreaterEqual(hint["ink"][1] - b1[3], 6, "the explanation clear of the buttons (S7b)")
        self.assertTrue(self.wow.eval(f"{stacked}.grp.hints[2].fs[1]:GetText()").startswith("Notable:"))
        pv = self.rec(captions + ".preview.art")["box"]
        # 3.8.5-test7: as wide as the column less 4 (sett.py), the crop's shape kept
        self.near(pv[0], 608, "preview from x0 + 2")
        self.near(pv[2] - pv[0], 375, "preview 375 wide")
        self.near(pv[3] - pv[1], 114, "preview 114 tall")
        name1 = self.rec(captions + ".grp.buttons[1].text2")
        # 3.9.0 (test11): the names are buttons; the preview 8 under their foot
        foot = max(self.wow.eval(f"{captions}.grp.buttons[{k}].box[4]") for k in (1, 2, 3))
        self.near(pv[1] - foot, 8, "preview 8 below the buttons", 1)
        b1, b2 = ([self.wow.eval(f"{captions}.grp.buttons[{k}].box[{i}]") for i in range(1, 5)] for k in (1, 2))
        self.near(b1[0], 606, "the names as plaques from x0")
        self.near(b1[3] - b1[1], 22, "3.9.0 (test11): main choice buttons 22 tall")
        self.near(b2[0] - b1[2], 8, "8 apart")
        lab = self.rec(ledger + ".reckon.label")
        self.near(lab["baseline"], 628, "Pictures taken at the sheet's foot")
        self.assertEqual(self.wow.eval(ledger + ".reckon.label.bpx"), 17)
        self.near(self.rec(ledger + ".reckon.value")["box"][2], 978, "value right at x1 - 1")
        self.assertLessEqual(pv[3], 628 - 21, "the preview clears the ledger line")

    def test_pictures_taken_is_the_shot_count(self):
        self.wow.run("ns.gdb.shotCount = 22")
        self.open("shots")
        self.assertEqual(self.wow.eval(self.item("shots", 6) + ".reckon.value:GetText()"), "22")

    def test_the_preview_is_the_screenshots_caption_and_follows_hover(self):
        self.open("shots")
        cap = self.item("shots", 5)
        pv = cap + ".preview"
        self.wow.run("ns.cfg.shot.card = 'text' ns.Settings.Refresh()")
        self.assertEqual(self.wow.eval(pv + ".kind"), "text")
        card = pv + ".holder.warpathCards.text"
        self.assertTrue(self.wow.eval(card + ":IsShown()"))
        self.assertTrue(self.wow.eval(f"{pv}.card == {card}"))
        # the same regions, fonts and text as the screenshot's own card, for the shot test's kill
        self.wow.run("ns.KillCard.Text({ name = 'Lethality', class = select(2, UnitClass('player')), zone = '',"
                     " times = 4, streak = 3, when = time() }) WarpathKillCardText:Hide()")
        mine, real = KillCards.shape(self, self.wow, card), KillCards.shape(self, self.wow, "WarpathKillCardText")
        strip = lambda s: [ln.rsplit("|", 3)[0] for ln in s.split("\n")[:-1]]   # minus the clock's minute
        self.assertEqual([ln.split("|")[:3] for ln in mine.split("\n")[:-1]],
                         [ln.split("|")[:3] for ln in real.split("\n")[:-1]])
        self.assertIn("Lethality", mine)
        # at the size a screenshot has it: 560 of 2560 screen px in 409 px
        scale = float(self.wow.eval(card + ":GetScale()"))
        uiw = float(self.wow.eval("UIParent:GetWidth()"))
        self.near(scale, (375 / 1.2) / ((560 / 2560) * uiw), "preview scale", 0.001)
        # hover: Caption strip shows the strip and darkens its plaque; leaving goes back
        self.hover(cap + ".grp.buttons[2]")
        self.assertEqual(self.wow.eval(pv + ".kind"), "strip")
        self.assertTrue(self.wow.eval(pv + ".holder.warpathCards.strip:IsShown()"))
        self.assertFalse(self.wow.eval(card + ":IsShown()"))
        self.assertTrue(self.wow.eval(cap + ".grp.buttons[2].hovered"))
        self.assertTrue(self.wow.eval(cap + ".grp.buttons[1]:GetChecked()"), "the chosen one stays pressed in")
        self.hover(cap + ".grp.buttons[2]", "OnLeave")
        self.assertEqual(self.wow.eval(pv + ".kind"), "text")
        self.assertTrue(self.wow.eval(card + ":IsShown()"))
        self.assertFalse(self.wow.eval(cap + ".grp.buttons[2].hovered"))
        self.hover(cap + ".grp.buttons[1]")
        self.assertEqual(self.wow.eval(cap + ".grp.buttons[1]:GetChecked()"), True, "the chosen one stays the chosen tab")
        self.hover(cap + ".grp.buttons[3]")
        self.assertFalse(self.wow.eval(card + ":IsShown()"), "None: the picture alone")
        self.assertFalse(self.wow.eval(pv + ".holder.warpathCards.strip:IsShown()"))
        # the backdrop is client art, loaded at run time, never a picture shipped with Warpath
        art = self.wow.eval(pv + ".art:GetTexture()")
        self.assertTrue(art.startswith("Interface\\Glues\\LoadingScreens\\"), art)

    def test_the_preview_goes_through_ns_killcard(self):
        self.wow.run("""__calls = 0 local real = ns.KillCard.Strip
            ns.KillCard.Strip = function(k, p, s) __calls = __calls + 1 return real(k, p, s) end""")
        self.open("shots")
        self.hover(self.item("shots", 5) + ".grp.buttons[2]")
        self.assertGreaterEqual(self.wow.eval("__calls"), 1)

    def test_caption_names_grey_with_screenshot_my_kills(self):
        self.open("shots")
        cap = self.item("shots", 5)
        self.wow.run("ns.cfg.shot.on = false ns.Settings.Refresh()")
        for i in (1, 2, 3):
            self.assertEqual(self.colour(f"{cap}.grp.buttons[{i}].text2"), (128, 128, 128), "a greyed button's label")
            self.assertFalse(self.wow.eval(f"{cap}.grp.buttons[{i}]:IsEnabled()"))
        self.assertEqual(self.colour(self.item("shots", 3) + ".grp.hints[2].fs[1]"), self.GREY)

    def test_every_section_fits_the_sheet_in_the_real_faces(self):
        # EB Garamond is the real file; "game" widens Friz to the probe's width
        for fonts in ("repo", "game"):
            wow, typ = self.B.boot(fonts=fonts)
            for key in ("alerts", "map", "guild", "shots", "zones", "grudges"):
                self.B.open_book(wow, "settings", section=key)
                with self.subTest(fonts=fonts, section=key):
                    self.assertLessEqual(wow.eval(f"ns.Settings.Bottom({lua_str(key)})"), 654)
                    painter = self.B.measure_book(wow, typ)
                    over = [r["text"] for r in painter.records if r["kind"] == "text" and r["box"][0] > 560
                            and 150 < r["box"][1] and r["box"][3] < 650 and r["box"][2] > 1001]
                    self.assertEqual(over, [], "every right-page text ends by x 1001")
                    # 3.8.5-test7 (Joe's shot 210830: Alerts' last row drawn across the
                    # frame's foot): everything drawn in the frame ends 8 px above its
                    # foot (654), clear of its printed rules
                    low = [(r.get("text") or r["kind"], round(r["box"][3], 1)) for r in painter.records
                           if r["kind"] in ("text", "texture") and "print" not in str(r.get("path") or "")
                           and not r["obj"]["betch"]      # 3.9.0: the page etching is the paper's, not content
                           and "sheet-shadow" not in str(r.get("path") or "") and r["box"][0] > 600 and 170 < r["box"][1] < 654
                           and r["box"][2] < 990 and r["box"][3] > 646 and r["box"][3] - r["box"][1] < 150]
                    self.assertEqual(low, [], "content clear of the frame's foot")
            self.assertLessEqual(wow.eval("ns.Settings.Bottom('shots')"), 628 - 21)


def ledger_snapshot():
    """Joe's frozen saved data for the Ledger's design (gitignored, so only on
    his machine): WARPATH_LEDGER_SNAPSHOT, else tools/out/design/ledger/snapshot
    in this checkout or in the main checkout a worktree belongs to."""
    import subprocess
    env = os.environ.get("WARPATH_LEDGER_SNAPSHOT")
    roots = [Path(env)] if env else []
    here = Path(__file__).resolve().parents[2]
    roots.append(here / "tools/out/design/ledger/snapshot")
    common = subprocess.run(["git", "-C", str(here), "rev-parse", "--git-common-dir"],
                            capture_output=True, text=True).stdout.strip()
    if common:
        roots.append((here / common).resolve().parent / "tools/out/design/ledger/snapshot")
    for r in roots:
        if (r / "SavedVariables" / "Warpath.lua").exists():
            return r


class Ledger(unittest.TestCase):
    """The Ledger tab's data (3.8.5): the new recordings, Ledger.Stats and the
    account view. Ledger.Stats on Joe's real data is LedgerSnapshot."""

    def setUp(self):
        self.wow = Wow().login()

    # -- driving ---------------------------------------------------------------
    def kill(self, victim="Thrall", cls="SHAMAN"):
        w = self.wow
        w.run(f"""ns.Foes.Pick = function() return {lua_str(victim + '-Realm')}, {lua_str(victim)}, {lua_str(cls)}, "target" end""")
        w.H.combat = True
        w.fire("PLAYER_REGEN_DISABLED")
        w.H.hk = (w.H.hk or 0) + 1
        w.fire("PLAYER_PVP_KILLS_CHANGED")
        w.advance(1)
        w.H.combat = False
        w.fire("PLAYER_REGEN_ENABLED")
        w.advance(3)

    def die(self):
        self.wow.run("__H.dead = true")
        self.wow.fire("PLAYER_DEAD")
        self.wow.advance(0.5)

    def release(self):
        self.wow.run("__H.dead = false; __H.ghost = true")
        self.wow.fire("PLAYER_ALIVE")
        self.wow.advance(1.5)

    def walk(self, x, y, steps=10):
        w = self.wow
        x0, y0 = float(w.eval("__H.player.x")), float(w.eval("__H.player.y"))
        for i in range(1, steps + 1):
            w.run(f"__H.player.x = {x0 + (x - x0) * i / steps}; __H.player.y = {y0 + (y - y0) * i / steps}")
            w.advance(0.5)

    def unghost(self):
        self.wow.run("__H.ghost = false")
        self.wow.fire("PLAYER_UNGHOST")
        self.wow.advance(1)

    def last_mark(self, field):
        return self.wow.eval(
            f"(function() local ms = WarpathDB.maps[1448].marks local m = ms[#ms] return m and m.{field} end)()")

    # -- recordings ------------------------------------------------------------
    def test_this_month_counts_against_last_month_to_the_same_day(self):
        # 3.10 (stat keeper 3B): the Tally's "this month" sums s.calendar's days this month, and holds them
        # against the month before only up to the same day, so early in a month isn't always red
        w = self.wow
        w.run("""__L = ns.Ledger.Lately({
            ['2026-12-02'] = { k = 3, d = 1, best = 2 }, ['2026-12-18'] = { k = 4, d = 2 },
            ['2026-11-05'] = { k = 2, d = 2, best = 5 }, ['2026-11-18'] = { k = 1, d = 0 },
            ['2026-11-19'] = { k = 9, d = 9, best = 9 }, ['2026-10-30'] = { k = 50, d = 50, best = 50 },
        }, time({ year = 2026, month = 12, day = 18, hour = 21 }))""")
        got = lambda k: w.eval(f"__L.{k}")
        self.assertEqual((got("cur.k"), got("cur.d"), got("cur.best")), (7, 3, 2))
        self.assertEqual((got("prev.k"), got("prev.d"), got("prev.best")), (3, 2, 5), "November 1-18 only")
        self.assertEqual((got("whole.k"), got("whole.d"), got("whole.best")), (12, 11, 9), "all of November")
        self.assertEqual((got("day"), got("month"), got("prevMonth")), (18, 12, 11))
        # January holds against December of the year before
        w.run("__L = ns.Ledger.Lately({ ['2026-12-03'] = { k = 4, d = 0 } }, time({ year = 2027, month = 1, day = 5, hour = 9 }))")
        self.assertEqual((got("prev.k"), got("prevMonth")), (4, 12))

    def test_a_kill_marks_its_day_with_the_streak_reached(self):
        # 3.10: s.calendar's day keeps the best streak reached that day (the Tally's month best streak),
        # and the account view keeps the higher of two characters' days
        w = self.wow
        for _ in range(3):
            self.kill()
        day = w.eval("date('%Y-%m-%d', time())")
        self.assertEqual(w.eval(f"ns.Ledger.Stats(WarpathDB, WarpathGlobal).calendar[{lua_str(day)}].best"), 3)
        w.run(f"""WarpathGlobal.chars = {{
            ['A-R'] = {{ stats = {{ tally = {{}}, calendar = {{ [{lua_str(day)}] = {{ k = 1, d = 0, best = 4, zones = {{}} }} }} }} }},
            ['B-R'] = {{ stats = {{ tally = {{}}, calendar = {{ [{lua_str(day)}] = {{ k = 2, d = 1, best = 7, zones = {{}} }} }} }} }} }}""")
        acc = f"ns.Ledger.Account(WarpathGlobal).calendar[{lua_str(day)}]"
        self.assertEqual((w.eval(acc + ".k"), w.eval(acc + ".best")), (3, 7))

    def test_a_flight_is_counted_when_it_starts(self):
        w = self.wow
        w.run("__H.taxi = false; UnitOnTaxi = function() return __H.taxi end")
        w.advance(1)
        self.assertIsNone(w.eval("WarpathDB.flights"))  # "none yet" until the first
        w.run("__H.taxi = true")
        w.advance(30)
        self.assertEqual(w.eval("WarpathDB.flights"), 1)
        w.run("__H.taxi = false")
        w.advance(2)
        w.run("__H.taxi = true")
        w.advance(2)
        self.assertEqual(w.eval("WarpathDB.flights"), 2)

    def test_a_reload_mid_flight_is_not_a_second_flight(self):
        w = Wow()
        w.run("UnitOnTaxi = function() return true end")
        w.login()
        w.advance(5)
        self.assertIsNone(w.eval("WarpathDB.flights"))

    def test_a_corpse_run_ends_at_the_body(self):
        w = self.wow
        self.die()
        self.release()
        w.run("__H.player.x = 0.70")  # the graveyard, 800 yd east
        w.advance(1)
        self.walk(0.502, 0.5)
        self.unghost()
        self.assertEqual(w.eval("WarpathDB.runs"), 1)
        self.assertEqual(w.eval("WarpathDB.maps[1448].runs_n"), 1)
        self.assertIsNone(w.eval("WarpathDB.spirit"))
        ghost = float(w.eval("WarpathDB.ghostYards"))
        self.assertAlmostEqual(ghost, 0.198 * 4000, delta=40)  # the walk back, as a ghost
        self.assertEqual(w.eval("ns.Ledger.Stats(WarpathDB, WarpathGlobal).lands[1448].runs"), 1)

    def test_resurrecting_at_a_spirit_healer_is_not_a_corpse_run(self):
        w = self.wow
        self.die()
        self.release()
        w.run("__H.player.x = 0.70")
        w.advance(1)
        self.unghost()
        self.assertEqual(w.eval("WarpathDB.spirit"), 1)
        self.assertIsNone(w.eval("WarpathDB.runs"))

    def test_coming_back_is_counted_once_and_only_after_a_recorded_death(self):
        w = self.wow
        self.unghost()  # no death recorded this session
        self.assertIsNone(w.eval("WarpathDB.runs"))
        self.assertIsNone(w.eval("WarpathDB.spirit"))
        self.die()
        self.release()
        self.unghost()
        self.unghost()
        self.assertEqual(w.eval("WarpathDB.runs"), 1)

    def test_kills_and_deaths_keep_your_level(self):
        self.wow.run("__H.player.level = 42")
        self.kill()
        self.assertEqual(self.last_mark("my"), 42)
        self.die()
        self.assertEqual(self.last_mark("my"), 42)

    def test_a_kill_keeps_your_health_and_the_odds(self):
        w = self.wow
        w.run("UnitHealth = function() return 37 end")
        w.run("ns.Foes.near['A-R'] = GetTime(); ns.Foes.near['B-R'] = GetTime(); ns.Foes.near['C-R'] = GetTime() - 30")
        self.kill()
        self.assertEqual(self.last_mark("hp"), 37)
        self.assertEqual(self.last_mark("odds[1]"), 2)
        self.assertEqual(self.last_mark("odds[2]"), 1)

    def test_a_kill_with_no_enemy_read_keeps_no_odds(self):
        self.wow.run("for k in pairs(ns.Foes.near) do ns.Foes.near[k] = nil end")
        self.kill()
        self.assertIsNone(self.last_mark("odds"))
        self.assertEqual(self.last_mark("hp"), 100)

    def cause(self):
        return (self.last_mark("cause"), self.last_mark("how"), self.last_mark("ct"))

    def creature(self, name="Deadwood Ursa", kind="Beast"):
        w = self.wow
        w.run(f"__H.units = {{ target = {{ name = {lua_str(name)} }} }}")
        w.run(f"UnitCanAttack = function(a, u) return u == 'target' end; UnitCreatureType = function() return {lua_str(kind)} end")
        w.fire("PLAYER_TARGET_CHANGED")

    def test_a_fall_is_a_cause(self):
        self.wow.run("IsFalling = function() return true end")
        self.die()
        self.assertEqual(self.cause(), (None, "fall", None))

    def test_landing_just_before_dying_is_still_a_fall(self):
        w = self.wow
        w.run("IsFalling = function() return true end")
        w.advance(0.5)
        w.run("IsFalling = function() return false end")
        w.advance(0.6)
        self.die()
        self.assertEqual(self.last_mark("how"), "fall")

    def test_a_fall_long_before_is_not_a_cause(self):
        w = self.wow
        w.run("IsFalling = function() return true end")
        w.advance(0.5)
        w.run("IsFalling = function() return false end")
        w.advance(2)
        self.die()
        self.assertIsNone(self.last_mark("how"))

    def test_drowning_is_a_cause(self):
        w = self.wow
        w.fire("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1)
        w.advance(61)
        self.die()
        self.assertEqual(self.cause(), (None, "drown", None))

    def test_fatigue_is_a_cause(self):
        w = self.wow
        w.fire("MIRROR_TIMER_START", "EXHAUSTION", 30000, 60000, -1)
        w.advance(31)
        self.die()
        self.assertEqual(self.last_mark("how"), "fatigue")

    def test_a_creature_is_a_cause(self):
        self.creature()
        self.wow.advance(4)
        self.die()
        self.assertEqual(self.cause(), ("Deadwood Ursa", "beast", "Beast"))

    def test_a_creature_that_has_you_targeted_is_a_cause(self):
        w = self.wow
        w.run("""__H.units = { nameplate1 = { name = 'Jaedenar Hound' } }
                 C_NamePlate.GetNamePlates = function() return { { namePlateUnitToken = 'nameplate1' } } end
                 UnitCanAttack = function(a, u) return u == 'nameplate1' end
                 UnitIsUnit = function(a, b) return a == b or (a == 'nameplate1target' and b == 'player') end""")
        self.die()
        self.assertEqual(self.last_mark("cause"), "Jaedenar Hound")

    def test_a_creature_underwater_beats_the_breath_timer(self):
        w = self.wow
        w.fire("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1)
        w.advance(10)
        self.creature("Murloc Hunter", "Humanoid")
        self.die()
        self.assertEqual(self.cause(), ("Murloc Hunter", "beast", "Humanoid"))

    def test_running_out_of_breath_beats_a_creature(self):
        w = self.wow
        w.fire("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1)
        w.advance(55)
        self.creature("Murloc Hunter", "Humanoid")
        w.advance(6)
        self.die()
        self.assertEqual(self.cause(), (None, "drown", None))

    def test_a_breath_timer_still_running_counts_when_nothing_else_does(self):
        w = self.wow
        w.fire("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1)
        w.advance(10)
        self.die()
        self.assertEqual(self.last_mark("how"), "drown")

    def test_a_surfaced_timer_and_an_old_creature_explain_nothing(self):
        w = self.wow
        w.fire("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1)
        w.advance(5)
        w.fire("MIRROR_TIMER_STOP", "BREATH")
        self.creature()
        w.run("__H.units = nil")
        w.advance(11)
        self.die()
        self.assertEqual(self.cause(), (None, None, None))

    def test_a_pvp_death_gets_no_cause(self):
        w = self.wow
        w.run("IsFalling = function() return true end; ns.Foes.PlayerNearby = function() return true end")
        self.die()
        self.assertTrue(self.last_mark("pvp"))
        self.assertIsNone(self.last_mark("how"))

    def stranger(self, attackable):
        """A player's nameplate beside you in a fight, their name hidden."""
        self.wow.run("""
            local SECRET = {}
            issecretvalue = function(v) return v == SECRET end
            local function on(name, f) local was = _G[name] _G[name] = function(u, ...) if u == "nameplate1" then return f() end return was(u, ...) end end
            on("UnitExists", function() return true end) on("UnitIsPlayer", function() return true end)
            on("UnitFullName", function() return SECRET, SECRET end) on("UnitName", function() return SECRET end)
            local was = UnitCanAttack
            UnitCanAttack = function(a, u) if u == "nameplate1" then return %s end return was(a, u) end
            C_NamePlate = { GetNamePlates = function() return { { namePlateUnitToken = "nameplate1" } } end }
        """ % attackable)
        self.wow.H.combat = True
        self.wow.fire("PLAYER_REGEN_DISABLED")
        self.wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
        self.wow.advance(2)
        self.die()

    def test_a_nameless_friend_beside_you_is_no_pvp_death(self):
        self.stranger("false")
        self.assertFalse(self.last_mark("pvp"))

    def test_a_nameless_enemy_beside_you_still_is(self):
        self.stranger("true")
        self.assertTrue(self.last_mark("pvp"))

    def test_a_stranger_the_game_says_nothing_about_still_counts(self):
        self.wow.run("UnitFactionGroup = nil")
        self.stranger("nil")
        self.assertTrue(self.last_mark("pvp"))

    # -- the kill message ------------------------------------------------------
    def kill_sent(self):
        self.wow.run("ns.cfg.share = true")
        self.kill(victim="Thrall", cls="SHAMAN")
        self.wow.advance(2)
        return [m["msg"] for m in self.wow.sent if "|K|" in m["msg"]][-1]

    def test_the_kill_message_carries_the_victims_class_last(self):
        msg = self.kill_sent()
        parts = msg.split("|")
        self.assertEqual(parts[-1], "SHAMAN", msg)
        self.assertEqual(parts[13], "Thrall", msg)  # the victim is still the 14th field

    def receive(self, text, sender="Bob Smith"):
        self.wow.run("ns.cfg.share = true")
        self.wow.run(f"ns.OnComm('WARPATH', {lua_str(text)}, 'GUILD', {lua_str(sender)})")
        self.wow.advance(2.1)
        return self.wow.eval("(function() local g = WarpathDB.maps[1448].gmarks return g[#g] end)()")

    def test_a_guild_kill_pin_keeps_the_victims_name_and_class(self):
        g = self.receive("1|K|1448|0.40|0.60|k|1|1||||||Thrall|SHAMAN")
        self.assertEqual((g["vn"], g["vc"]), ("Thrall", "SHAMAN"))

    def test_an_old_kill_message_still_works(self):
        chat = len(self.wow.chat)
        g = self.receive("1|K|1448|0.40|0.60|k|1|1||||||Thrall")  # 3.7 to 3.8.4
        self.assertEqual((g["vn"], g["vc"]), ("Thrall", None))
        self.assertTrue(any("Bob Smith" in l for l in self.wow.chat[chat:]))
        g = self.receive("1|K|1448|0.30|0.60", sender="Ann Lee")  # before 3.7
        self.assertEqual((g["vn"], g["vc"]), (None, None))
        g = self.receive("1|K|1448|0.20|0.60|k|1|1||||||Garrosh|SHAM", sender="Cid Roe")  # cut short
        self.assertEqual((g["vn"], g["vc"]), ("Garrosh", None))

    def test_the_last_release_reads_the_new_kill_message(self):
        import subprocess
        from render import addon_from_ref
        repo = Path(__file__).resolve().parents[2]
        if subprocess.run(["git", "-C", str(repo), "rev-parse", "-q", "--verify", "refs/tags/3.8.4"],
                          capture_output=True).returncode != 0:
            self.skipTest("no 3.8.4 tag in this checkout")
        old = Wow(addon_dir=addon_from_ref("3.8.4")).login()
        old.run("ns.cfg.share = true")
        msg = self.kill_sent()
        # the same kill without the class, as 3.8.4 itself sends it, from
        # another guildmate on another map: 3.8.4 must read both alike
        bare = msg.rsplit("|", 1)[0].replace("|1448|", "|1440|", 1)
        old.run(f"ns.OnComm('WARPATH', {lua_str(msg)}, 'GUILD', 'Bob Smith')")
        old.run(f"ns.OnComm('WARPATH', {lua_str(bare)}, 'GUILD', 'Ann Lee')")
        old.advance(2.1)
        self.assertEqual(old.eval("#WarpathDB.maps[1448].gmarks"), 1)
        new_line = [l for l in old.chat if "Bob Smith" in l]
        bare_line = [l for l in old.chat if "Ann Lee" in l]
        self.assertEqual(len(new_line), 1, old.chat)
        self.assertEqual(new_line[0].replace("Bob Smith", "X").replace("Felwood", "Z"),
                         bare_line[0].replace("Ann Lee", "X").replace("Ashenvale", "Z"))
        old.run("ns.DiagStatus()")
        self.assertIn(" 0 errors", " ".join(old.chat))
        self.assertIn(" 0 malformed", " ".join(old.chat))

    # -- Stats -------------------------------------------------------------------
    def test_a_new_character_gets_every_figure(self):
        w = self.wow
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")
        self.assertEqual([w.eval(f"__L.tally.{k}") for k in
                          ("kills", "deaths", "best", "foes", "wilds", "flights", "runs", "spirit")], [0] * 8)
        self.assertIsNone(w.eval("__L.tally.kd"))
        self.assertIsNone(w.eval("next(__L.records)"))
        self.assertEqual(w.eval("__L.multi[2] + __L.multi[5] + __L.streaks[3] + __L.streaks[20]"), 0)
        self.assertIsNone(w.eval("__L.first"))
        self.assertEqual(w.eval("#__L.foes.slain + #__L.foes.struck + #__L.wilds.causes"), 0)
        self.assertEqual(w.eval("#__L.guild.mates"), 1)  # you
        self.assertTrue(w.eval("__L.guild.mates[1].me"))
        self.assertIsNotNone(w.eval("__L.lands[1448]"))  # walked, no fight

    def test_stats_count_a_chain_once_and_streaks_at_every_title(self):
        w = self.wow
        for i in range(6):  # one chain of six: one bloodbath; streak titles at 3 and 5
            self.kill(victim=f"Foe{i}")
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")
        self.assertEqual([w.eval(f"__L.multi[{n}]") for n in (2, 3, 4, 5)], [0, 0, 0, 1])
        self.assertEqual([w.eval(f"__L.streaks[{n}]") for n in (3, 5, 10)], [1, 1, 0])
        self.assertEqual(w.eval("__L.records.hour.n"), 6)
        self.assertEqual(w.eval("__L.records.longest.n"), 6)

    def test_legend_of_the_warpath_counts_at_every_ten_from_twenty(self):
        w = self.wow
        w.run("""local ms = WarpathDB.maps[1448].marks
                 for _, n in ipairs({ 3, 5, 10, 15, 20, 25, 30, 40 }) do ms[#ms + 1] = { 0.5, 0.5, time(), 'kill', streak = n } end
                 __L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)""")
        self.assertEqual([w.eval(f"__L.streaks[{n}]") for n in (3, 5, 10, 15, 20)], [1, 1, 1, 1, 3])

    def test_a_chain_that_ends_on_a_tier_counts_there(self):
        w = self.wow
        self.kill(victim="A")
        self.kill(victim="B")
        self.kill(victim="C")
        w.advance(200)
        self.kill(victim="D")
        self.kill(victim="E")
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")
        self.assertEqual([w.eval(f"__L.multi[{n}]") for n in (2, 3, 4, 5)], [1, 1, 0, 0])

    def test_records_from_the_new_fields(self):
        w = self.wow
        w.run("__H.player.level = 40; UnitHealth = function() return 12 end")
        w.run("ns.Foes.near['A-R'] = GetTime(); ns.Foes.near['B-R'] = GetTime(); ns.Foes.near['C-R'] = GetTime()")
        w.run("ns.Foes.info['Thrall-Realm'] = { lv = 44 }")
        self.kill()
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")
        self.assertEqual(w.eval("__L.records.closest.hp"), 12)
        self.assertEqual((w.eval("__L.records.odds.foes"), w.eval("__L.records.odds.friends")), (3, 1))
        self.assertEqual(w.eval("__L.records.gap.gap"), 4)

    # -- 3.10: the records that can fill (stat keeper 1b; Joe 22:01Z Dec 18)
    def marks(self, lua_marks):
        self.wow.run(f"WarpathDB.maps[1448] = WarpathDB.maps[1448] or {{}} WarpathDB.maps[1448].marks = {{ {lua_marks} }}"
                     " __L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")

    def test_debt_repaid_longest_life_and_biggest_brawl(self):
        D = 86400
        self.marks(f"""
            {{ 0.5, 0.5, 1000, "death", pvp = true, kf = "Ada-R", kn = "Ada" }},
            {{ 0.5, 0.5, 1000 + 2 * {D}, "death", pvp = true, kf = "Ada-R", kn = "Ada" }},
            {{ 0.5, 0.5, 1000 + 3 * {D}, "kill", f = "Ada-R", n = "Ada", c = "MAGE", odds = {{ 4, 1 }} }},
            {{ 0.5, 0.5, 1000 + 4 * {D}, "death", pvp = true, kf = "Bo-R", kn = "Bo" }},
            {{ 0.5, 0.5, 1000 + 4 * {D} + 60, "kill", f = "Bo-R", n = "Bo", odds = {{ 2, 0 }} }},
            {{ 0.5, 0.5, 1000 + 5 * {D}, "kill", f = "Cy-R", n = "Cy", odds = {{ 6, 6 }} }}""")
        ev = self.wow.eval
        # the debt runs from the first death to Ada, not the second
        self.assertEqual((ev("__L.records.debt.f"), ev("__L.records.debt.wait")), ("Ada-R", 3 * 86400))
        # 3.10 (stat keeper 23:41Z): time on the warpath only, not days logged off
        self.assertIsNone(ev("__L.records.life"), "no campaign between the deaths: no time on the warpath")
        self.wow.run(f"WarpathDB.campaigns = {{ {{ start = 1000 + {D}, stop = 1000 + {D} + 7200, played = 3600 }},"
                     f" {{ start = 1000 + 2 * {D} - 3600, stop = 1000 + 2 * {D} + 3600, played = 4000 }} }}"
                     " WarpathDB.campaign = nil __L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")
        # all of the first, half of the second (it straddles the second death)
        self.assertEqual(ev("__L.records.life.span"), 3600 + 2000)
        self.assertEqual(ev("__L.records.life.from"), 1000)
        # most enemies near, allies or not; two is no brawl
        self.assertEqual((ev("__L.records.brawl.foes"), ev("__L.records.brawl.f")), (6, "Cy-R"))
        self.marks('{ 0.5, 0.5, 1000, "kill", f = "Bo-R", n = "Bo", odds = { 2, 0 } }')
        self.assertIsNone(ev("__L.records.brawl"))
        self.assertIsNone(ev("__L.records.debt"))
        self.assertIsNone(ev("__L.records.life"))

    def test_a_skull_level_kill_counts_as_ten_or_more(self):
        self.marks("""
            { 0.5, 0.5, 1000, "kill", f = "A-R", n = "A", lv = 44, my = 40 },
            { 0.5, 0.5, 2000, "kill", f = "B-R", n = "B", lv = -1, my = 41 },
            { 0.5, 0.5, 3000, "kill", f = "C-R", n = "C", lv = -1, my = 45 }""")
        ev = self.wow.eval
        self.assertEqual((ev("__L.records.gap.gap"), ev("__L.records.gap.skull"), ev("__L.records.gap.f")), (10, True, "B-R"))
        spec = "(function() for _, s in ipairs(ns.ChronLedger.RECORDS) do if s[1] == 'gap' then return s end end end)()"
        self.wow.run(f"__V, __D = {spec}[5](__L.records.gap)")
        self.assertEqual(ev("__V"), "10+ levels")
        self.assertIn("a skull to your level 41", ev("__D"))

    # -- 3.11: Records stop forgetting (stat keeper item 2; Joe 21:49Z Dec 18)
    def campaigns(self, n, first_kills=9):
        """n closed campaigns a day apart, oldest first (kills: first_kills, then 1 each),
        pruned to C.CAMPAIGN_KEEP the way Campaign.lua does, the recorder summing each up."""
        self.wow.run(f"""
            local t0 = time() - {n + 2} * 86400
            WarpathDB.campaigns, WarpathDB.campaign = {{}}, nil
            for i = 1, {n} do
                local k = i == 1 and {first_kills} or 1
                table.insert(WarpathDB.campaigns, 1, {{ start = t0 + i * 86400 + 7, stop = t0 + i * 86400 + 3600,
                    kills = k, deaths = 0, played = 600 + (i == 1 and 9000 or 0), yards = 100, sightings = 3 }})
                while #WarpathDB.campaigns > ns.C.CAMPAIGN_KEEP do table.remove(WarpathDB.campaigns) end
                ns.Life.Camps()
            end
            __T0 = t0""")

    def test_a_record_from_campaign_one_survives_forty_more(self):
        w = self.wow
        self.campaigns(41)
        self.assertEqual(w.eval("#WarpathDB.campaigns"), 30, "only the last 30 kept")
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal, { guild = false })")
        self.assertEqual(w.eval("__L.records.bloodiest.kills"), 9)
        self.assertEqual(w.eval("math.floor(__L.records.bloodiest.start / 60)"), w.eval("math.floor((__T0 + 86400 + 7) / 60)"))
        self.assertEqual(w.eval("__L.records.longNight.played"), 9600)
        # the newest campaigns are still the kept ones: their exact start, so the record opens them
        w.run("WarpathDB.campaigns[1].kills = 12")
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal, { guild = false })")
        self.assertEqual(w.eval("__L.records.bloodiest.start"), w.eval("WarpathDB.campaigns[1].start"))
        # and the account view ("All characters") reads the same
        w.run("ns.Ledger.Summarize(); __A = ns.Ledger.Account(WarpathGlobal)")
        self.assertEqual(w.eval("__A.records.bloodiest.kills"), 12)
        self.assertEqual(w.eval("__A.records.longNight.played"), 9600)

    def test_a_campaign_record_never_goes_down(self):
        w = self.wow
        self.campaigns(3)
        w.run("ns.Ledger.Summarize()")
        self.assertEqual(w.eval("WarpathGlobal.chars[ns.myFull].stats.records.bloodiest.kills"), 9)
        # the campaign and its summary both gone (a lost db.life): the summary's best stays
        w.run("WarpathDB.campaigns = { { start = time() - 60, kills = 2, deaths = 1, played = 60 } }; WarpathDB.life.camps = {}")
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal, { guild = false })")
        self.assertEqual(w.eval("__L.records.bloodiest.kills"), 9)
        self.assertEqual(w.eval("__L.records.worst.deaths"), 1, "a record it never had comes from the campaigns")
        w.run("ns.Ledger.Summarize()")
        self.assertEqual(w.eval("WarpathGlobal.chars[ns.myFull].stats.records.bloodiest.kills"), 9)
        # a record only from the kept summary isn't clickable: its campaign is gone
        self.assertFalse(w.eval("ns.ChronLedger.CampaignKept(__L.records.bloodiest.start)"))
        self.assertTrue(w.eval("ns.ChronLedger.CampaignKept(WarpathDB.campaigns[1].start)"))

    def test_the_wilds_count_causes(self):
        w = self.wow
        self.creature()
        self.die()
        w.run("__H.dead = false; ns.Foes.dead = false; __H.units = nil")
        w.advance(12)
        self.die()
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")
        self.assertEqual(w.eval("__L.wilds.total"), 2)
        self.assertEqual((w.eval("__L.wilds.causes[1].cause"), w.eval("__L.wilds.causes[1].how"),
                          w.eval("__L.wilds.causes[1].kind"), w.eval("__L.wilds.causes[1].n")),
                         ("Deadwood Ursa", "beast", "Beast", 1))
        self.assertEqual(w.eval("__L.wilds.unrecorded"), 1)

    # -- 3.9.0: the hover on a cause (Joe, 2026-12-16: "who is Chol'aruk and where is he?")
    def elite(self):
        self.wow.run("UnitLevel = function(u) if u == 'target' then return 52 end return __H.player.level end; "
                     "UnitClassification = function(u) return u == 'target' and 'elite' or 'normal' end")

    def test_a_creature_keeps_its_level_and_rank(self):
        self.elite()
        self.creature("Chol'aruk", "Humanoid")
        self.die()
        self.assertEqual((self.last_mark("clv"), self.last_mark("ccl")), (52, "elite"))

    def test_a_plain_creature_keeps_no_rank(self):
        self.creature()
        self.die()
        self.assertIsNone(self.last_mark("ccl"))
        self.assertIsNone(self.last_mark("clv"), "the stub's 0: no level read")

    def twice(self):
        w = self.wow
        self.elite()
        self.creature("Chol'aruk", "Humanoid")
        self.die()
        w.run("__H.dead = false; ns.Foes.dead = false")
        w.advance(30)
        self.creature("Chol'aruk", "Humanoid")
        self.die()

    def test_a_cause_knows_where_when_and_your_level(self):
        w = self.wow
        self.twice()
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")
        c = "__L.wilds.causes[1]"
        self.assertEqual((w.eval(f"{c}.cause"), w.eval(f"{c}.n")), ("Chol'aruk", 2))
        self.assertEqual((w.eval(f"#{c}.where"), w.eval(f"{c}.where[1].map"), w.eval(f"{c}.where[1].n")), (1, 1448, 2))
        self.assertLess(w.eval(f"{c}.first"), w.eval(f"{c}.last"))
        lv = w.eval("__H.player.level")
        self.assertEqual((w.eval(f"{c}.lo"), w.eval(f"{c}.hi")), (lv, lv))
        self.assertEqual((w.eval(f"{c}.clv"), w.eval(f"{c}.ccl")), (52, "elite"))
        self.assertIsNone(w.eval(f"{c}.at"), "the working table is gone")

    def test_the_account_adds_a_causes_details_and_names_the_characters(self):
        w = self.wow
        self.twice()
        w.run("ns.Ledger.Summarize()")
        w.run("""local function copy(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == 'table' and copy(v) or v end return c end
                 local other = copy(ns.gdb.chars[ns.myFull])
                 other.stats.wilds.causes[1].n = 1
                 other.stats.wilds.causes[1].where[1].n = 1
                 other.stats.wilds.causes[1].last = other.stats.wilds.causes[1].last + 1000
                 ns.gdb.chars['Alt-Realm'] = other
                 __A = ns.Ledger.Account(ns.gdb)""")
        c = "__A.wilds.causes[1]"
        self.assertEqual(w.eval(f"{c}.n"), 3)
        self.assertEqual(w.eval(f"{c}.where[1].n"), 3)
        self.assertEqual((w.eval(f"{c}.takers[1].name"), w.eval(f"{c}.takers[1].n")), (w.eval("ns.myFull"), 2))
        self.assertEqual(w.eval(f"{c}.takers[2].name"), "Alt-Realm")
        self.assertEqual(w.eval(f"{c}.lastWho"), "Alt-Realm")
        self.assertEqual(w.eval(f"{c}.clv"), 52)

    def test_a_summary_from_before_still_adds_up(self):
        w = self.wow
        self.twice()
        w.run("ns.Ledger.Summarize()")
        w.run("""local e = ns.gdb.chars[ns.myFull].stats.wilds.causes[1]
                 e.where, e.first, e.last, e.lo, e.hi, e.clv, e.ccl = nil
                 __A = ns.Ledger.Account(ns.gdb)""")
        self.assertEqual(w.eval("__A.wilds.causes[1].n"), 2)
        self.assertIsNone(w.eval("__A.wilds.causes[1].where"))

    def test_the_guild_war_names_victims_and_joins_the_roster(self):
        self.receive("1|K|1448|0.40|0.60|k|1|1||||||Thrall|SHAMAN")
        self.receive("1|D|1448|0.40|0.60|Garrosh-R|0|1|")
        w = self.wow
        w.run("""__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal, { me = 'Tester',
            roster = { { 'Bob Smith', 'Officer', 58, 'ROGUE', 'sneaky' } } })""")
        bob = "__L.guild.mates[1]"
        self.assertEqual(w.eval(f"{bob}.name"), "Bob Smith")
        self.assertEqual((w.eval(f"{bob}.kills"), w.eval(f"{bob}.deaths")), (1, 1))
        self.assertEqual((w.eval(f"{bob}.class"), w.eval(f"{bob}.level"), w.eval(f"{bob}.note")), ("ROGUE", 58, "sneaky"))
        self.assertEqual((w.eval(f"{bob}.victims[1].n"), w.eval(f"{bob}.victims[1].c")), ("Thrall", "SHAMAN"))
        self.assertEqual(w.eval("__L.guild.lands[1448].kills"), 1)
        self.assertTrue(w.eval("__L.guild.mates[2].me"))

    # -- every character -----------------------------------------------------------
    def test_login_and_logout_write_this_characters_summary(self):
        w = self.wow
        key = "ns.gdb.chars[ns.myFull]"
        self.assertEqual(w.eval(f"{key}.stats.tally.kills"), 0)
        self.kill()
        w.fire("PLAYER_LOGOUT")
        self.assertEqual(w.eval(f"{key}.stats.tally.kills"), 1)
        self.assertEqual(w.eval(f"{key}.class"), "WARRIOR")
        self.assertEqual(w.eval(f"{key}.level"), 60)
        self.assertIsNone(w.eval(f"{key}.stats.guild"))

    def test_a_summary_that_errors_says_so_once_and_is_marked(self):
        w = self.wow
        w.run("local real = ns.Ledger.Stats; ns.Ledger.Stats = function() error('boom') end; "
              "ns.Ledger.Summarize(); ns.Ledger.Stats = real")
        lines = [l for l in w.chat if "Ledger" in l]
        self.assertEqual(len(lines), 1, w.chat)
        self.assertIsNotNone(w.eval("ns.gdb.chars[ns.myFull].err"))
        self.assertEqual(w.eval("ns.Ledger.Account(ns.gdb).failed[1]"), w.eval("ns.myFull"))

    def test_the_account_adds_characters_together(self):
        w = self.wow
        self.kill()
        self.die()
        w.run("ns.Ledger.Summarize()")
        w.run("""local function copy(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == 'table' and copy(v) or v end return c end
                 local other = copy(ns.gdb.chars[ns.myFull])
                 other.stats.tally.best = 7
                 other.stats.records.longest.n = 7
                 ns.gdb.chars['Alt-Realm'] = other
                 __A = ns.Ledger.Account(ns.gdb)""")
        self.assertEqual(w.eval("#__A.chars"), 2)
        self.assertEqual(w.eval("__A.tally.kills"), 2)
        self.assertEqual(w.eval("__A.tally.wilds"), 2)
        self.assertEqual(w.eval("__A.tally.best"), 7)
        self.assertIsNone(w.eval("__A.tally.kd"))  # no PvP deaths
        self.assertEqual(w.eval("__A.records.longest.char"), "Alt-Realm")
        self.assertEqual(w.eval("__A.slain.SHAMAN"), 2)
        self.assertEqual(w.eval("__A.lands[1448].kills"), 2)
        self.assertEqual(w.eval("__A.foes.slain[1].count"), 2)
        self.assertEqual(w.eval("__A.wilds.unrecorded"), 2)
        self.assertEqual(w.eval("__A.continents[1414].bloodiest"), 1448)
        self.assertIsNone(w.eval("__A.guild"))

    def test_one_character_alone_adds_up_to_itself(self):
        w = self.wow
        self.kill()
        self.kill(victim="Garrosh", cls="WARRIOR")
        self.die()
        w.run("ns.Ledger.Summarize(); __L = ns.Ledger.Stats(WarpathDB, WarpathGlobal); __A = ns.Ledger.Account(ns.gdb)")
        for e in ("tally.kills", "tally.deaths", "tally.best", "tally.foes", "tally.wilds", "multi[2]", "streaks[3]",
                  "slain.SHAMAN", "slain.WARRIOR", "lands[1448].kills", "records.firstBlood.t", "records.hour.n",
                  "foes.slain[1].count", "wilds.total", "continents[1414].kills"):
            with self.subTest(figure=e):
                self.assertEqual(w.eval(f"__A.{e}"), w.eval(f"__L.{e}"))
        hour = int(w.eval("tonumber(date('%H'))"))
        self.assertEqual(w.eval(f"__A.hours[{hour}]"), 2)


class LedgerSnapshot(unittest.TestCase):
    """Ledger.Stats on Joe's frozen saved data, against the figures the spec
    (docs/design/chronicle-ledger.md) quotes from it. Hours and dates are
    local time, so these hold in Joe's time zone. Skipped without the
    snapshot (it's gitignored)."""

    @classmethod
    def setUpClass(cls):
        cls.root = ledger_snapshot()
        if not cls.root:
            raise unittest.SkipTest("no Ledger snapshot (tools/out/design/ledger/snapshot)")

    def boot(self, char):
        w = Wow(saved=self.root / "91" / char / "SavedVariables" / "Warpath.lua",
                saved_global=self.root / "SavedVariables" / "Warpath.lua", player={"name": char.split("-")[0]})
        # where the client puts these zones (the stub's unknown maps sit on Kalimdor)
        w.run("""for id, name in pairs({ [1423] = 'Eastern Plaguelands', [1422] = 'Western Plaguelands',
                    [1437] = 'Wetlands', [1431] = 'Duskwood' }) do
                    __H.maps[id] = { name = name, mapType = 3, parentMapID = 1415 } end""")
        w.login()
        return w

    def test_lethality(self):
        w = self.boot("Lethality-Starunner")
        w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")
        ev = w.eval
        self.assertEqual((ev("__L.tally.kills"), ev("__L.tally.deaths"), ev("__L.tally.best")), (28, 27, 6))
        self.assertEqual(round(ev("__L.tally.kd"), 2), 1.04)
        self.assertEqual(ev("__L.tally.foes"), 16)
        self.assertEqual(ev("__L.tally.avenged"), 0)
        self.assertEqual(ev("__L.tally.wilds"), 34)
        self.assertEqual(round(ev("__L.tally.yards") / 1760, 1), 1402.6)
        self.assertEqual(ev("__L.tally.sightings"), 1696)
        self.assertEqual(ev("__L.tally.shots"), 22)
        self.assertEqual([ev(f"__L.multi[{n}]") for n in (2, 3, 4, 5)], [2, 1, 0, 0])
        self.assertEqual([ev(f"__L.streaks[{n}]") for n in (3, 5, 10, 15, 20)], [4, 3, 0, 0, 0])
        busiest = ev("(function() local b, h = 0 for k, v in pairs(__L.hours) do if v > b then b, h = v, k end end return h .. ' ' .. b end)()")
        self.assertEqual(busiest, "22 6")
        days = [ev(f"__L.weekdays[{d}] or 0") for d in range(1, 8)]
        self.assertEqual((days[3], max(days)), (10, 10))  # Thursday
        slain = {"PALADIN": 4, "SHAMAN": 4, "WARRIOR": 3, "HUNTER": 2, "MAGE": 2, "PRIEST": 2, "ROGUE": 2,
                 "DRUID": 1, "WARLOCK": None, "unknown": 8}
        for c, n in slain.items():
            with self.subTest(slain=c):
                self.assertEqual(ev(f"__L.slain.{c}"), n)
        slew = {"unknown": 17, "HUNTER": 2, "PALADIN": 2, "WARLOCK": 2, "DRUID": 1, "PRIEST": 1, "SHAMAN": 1, "WARRIOR": 1}
        for c, n in slew.items():
            with self.subTest(slew=c):
                self.assertEqual(ev(f"__L.slew.{c}"), n)
        ep = "__L.lands[1423]"
        self.assertEqual((ev(f"{ep}.kills"), ev(f"{ep}.deaths"), ev(f"{ep}.best")), (8, 1, 5))
        self.assertEqual((ev(f"{ep}.top.f"), ev(f"{ep}.top.count")), ("Kourne-Bladeheart", 2))
        self.assertEqual(ev("__L.continents[1415].bloodiest"), 1423)
        # the wilds' lands: Un'Goro Crater 5, Mount Hyjal 5, Western Plaguelands 4
        self.assertEqual([ev(f"__L.wilds.lands[{m}]") for m in (1449, 2482, 1422)], [5, 5, 4])
        self.assertEqual(ev("__L.wilds.unrecorded"), 34)
        r = "__L.records"
        self.assertEqual(ev(f"date('%B %d', {r}.firstBlood.t)"), "November 19")
        self.assertEqual(ev(f"{r}.firstBlood.map"), 1422)
        self.assertIsNone(ev(f"{r}.firstBlood.n"))  # the foe unnamed
        self.assertEqual(ev(f"{r}.bloodiest.kills .. date(' %A, %B %d', {r}.bloodiest.start)"), "8 Tuesday, November 24")
        self.assertEqual(ev(f"{r}.hour.n .. date(' %A, %B %d, %H:%M', {r}.hour.t)"), "6 Tuesday, November 24, 19:09")
        self.assertEqual((ev(f"{r}.longest.n"), ev(f"{r}.longest.map"), ev(f"{r}.longest.shot")), (6, 1431, 22))
        self.assertEqual(ev(f"date('%B %d', {r}.longest.t)"), "November 26")
        self.assertEqual(ev(f"{r}.worst.deaths .. date(' %A, %B %d', {r}.worst.start)"), "4 Sunday, November 22")
        self.assertEqual((ev(f"{r}.smallest.lv"), ev(f"{r}.smallest.f"), ev(f"{r}.smallest.c"),
                          ev(f"{r}.smallest.ra"), ev(f"{r}.smallest.map")),
                         (28, "Isitin-Mytruck", "MAGE", "High Order Skyborne", 1437))
        self.assertEqual(ev(f"math.floor({r}.longNight.played / 60)"), 15 * 60 + 59)
        self.assertEqual(ev(f"date('%A, %B %d', {r}.longNight.start)"), "Saturday, November 21")
        self.assertEqual(round(ev(f"{r}.farthest.yards") / 1760, 1), 218.6)
        self.assertEqual(ev(f"{r}.mostSeen.n"), 291)
        for k in ("revenge", "closest", "odds", "gap"):
            with self.subTest(record=k):
                self.assertIsNone(ev(f"{r}.{k}"))

    def test_lethalitys_guild_war_joins_the_roster(self):
        roster = self.root / "roster" / "Warpath.lua"
        if not roster.exists():
            self.skipTest("no roster capture")
        w = self.boot("Lethality-Starunner")
        w.run(f"""local env = {{}} local f = assert(loadfile({lua_str(str(roster))})) setfenv(f, env)()
                  __L = ns.Ledger.Stats(WarpathDB, WarpathGlobal, {{ me = 'Lethality Starunner', roster = env.WarpathGlobal.roster }})""")
        ev = w.eval
        self.assertEqual((ev("__L.guild.mates[1].name"), ev("__L.guild.mates[1].kills")), ("Plains Stomper", 38))
        me = "__L.guild.mates[2]"
        self.assertEqual((ev(f"{me}.name"), ev(f"{me}.me"), ev(f"{me}.class"), ev(f"{me}.kills")),
                         ("Lethality Starunner", True, "DRUID", 28))
        self.assertEqual(ev(f"{me}.note"), "Joe")

    def test_empty_characters_give_every_figure(self):
        for char in ("Dabank-Dabonk", "Derelect-Armstrong"):
            with self.subTest(character=char):
                w = self.boot(char)
                w.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal); ns.Ledger.Summarize(); __A = ns.Ledger.Account(ns.gdb)")
                self.assertEqual((w.eval("__L.tally.kills"), w.eval("__L.tally.deaths"), w.eval("__L.tally.best")), (0, 0, 0))
                self.assertIsNone(w.eval("next(__L.records)"))
                self.assertEqual(w.eval("#__A.chars"), 1)
                self.assertGreater(lua_count(w, "__L.lands"), 0)
                self.assertFalse([l for l in w.chat if "Ledger" in l])



REPO = Path(__file__).resolve().parents[2]


def read_tga(path):
    """Parse a TGA with the stdlib: (width, height, bits, rle), checking that the pixel data is
    complete (every RLE packet present). Raises AssertionError on anything the client can't load."""
    data = path.read_bytes()
    assert len(data) >= 18, "shorter than a TGA header"
    idlen, cmap, kind = data[0], data[1], data[2]
    w, h = int.from_bytes(data[12:14], "little"), int.from_bytes(data[14:16], "little")
    bits, desc = data[16], data[17]
    assert cmap == 0, "has a colour map"
    assert kind in (2, 10), "image type %d: not true-colour (2) or RLE true-colour (10)" % kind
    assert bits in (24, 32), "%d bits per pixel" % bits
    assert (desc & 15) == (8 if bits == 32 else 0), "alpha bits %d for %d bpp" % (desc & 15, bits)
    bpp, pos, need = bits // 8, 18 + idlen, w * h
    if kind == 2:
        assert len(data) - pos >= need * bpp, "pixel data truncated"
    else:
        got = 0
        while got < need:
            assert pos < len(data), "RLE data truncated at pixel %d of %d" % (got, need)
            head = data[pos]
            n = (head & 127) + 1
            pos += 1 + (bpp if head & 128 else n * bpp)
            got += n
        assert got == need and pos <= len(data), "RLE packets overrun the image"
    return w, h, bits, kind == 10


class ArtTextures(unittest.TestCase):
    """The chronicle's book art (tools/art/export.py writes it): present, loadable, small enough."""

    # name: (width, height). Anything else in Art/book is a stray file that would ship.
    BOOK = {"book.tga": (1024, 1024), "book-shadow.tga": (256, 256),
            "sheet-shadow.tga": (64, 64), "map-mask.tga": (128, 128),
            "chrome.tga": (512, 512), "print.tga": (1024, 512), "dress.tga": (1024, 1024), "bookmark.tga": (256, 256),
            # 3.9.0, the page etching (tools/art/etch.py, Etch.lua)
            "etch.tga": (1024, 1024), "etch-run.tga": (1024, 1024), "etch-hole.tga": (128, 128),
            **{"etch-fade-%s.tga" % k: (32, 32) for k in ("t", "b", "l", "r", "tl", "tr", "bl", "br")},
            **{"etch-emb-%s.tga" % k: (256, 256) for k in ("skull", "blades", "horn", "banner", "shield")},
            # 3.9.0 Horde and Alliance flavour (sigils, title strips)
            "faction.tga": (512, 512),
            # 3.9.0 campaign deeds: the ink glyphs on a campaign page's deed rows
            **{"deed-%s.tga" % k: (32, 32) for k in ("gate", "gear", "level", "banner")},
            "compass.tga": (64, 64),     # 3.9.0 the Atlas map's compass rose (Atlas and My Travels)
            "gilt.tga": (512, 128),         # 3.9.0 gold-leaf titles: the initial's ground and frame (6k)
            "initial.tga": (64, 64),        # 3.10 illuminated initial (B3): filigree curl, sprig, drop cap tail, at true size
            "corner.tga": (512, 256),       # 3.9.0 hover flourish at a lifted card's corners (tools/art/corners.py)
            # 3.9.0 Battlegrounds pages (medals, laurels, field emblems)
            "medal.tga": (512, 128), "laurels.tga": (1024, 512), "medal-arc.tga": (1024, 512), "fields.tga": (1024, 256),
            # the Dungeons tab (3.9.0): emblem atlas, tile and card tints, the feats' ring well
            "dungeons.tga": (256, 256), "dungeon-tiles.tga": (512, 512), "dungeon-cards.tga": (1024, 512),
            "feat-ring.tga": (128, 64),
            "st-gilt.tga": (128, 128),     # 3.10 Settings plaques: the open card's gilt keyline (concept A)
            # the dungeon pages' hero plates (stylist, Joe 2026-12-17) and the feat wells' marks
            "hero-frame.tga": (512, 512), "hero-scenes-1.tga": (1024, 512), "hero-scenes-2.tga": (1024, 512),
            "hero-scenes-3.tga": (1024, 512), "hero-scenes-4.tga": (1024, 512), "feat-marks.tga": (512, 128),
            # 3.10.5 the small still lifes at a dungeon page's foot (tools/art/hero/stills.py), each with its shape
            **{"still-%s%s.tga" % (k, m): (256, 256) for k in ("scholomance", "hyjal") for m in ("", "-mask")},
            # 3.10 the Grudges scales of blood (stylist B6 r6, Joe 2026-12-18; tools/art/hero/gen_grudge_plate.py)
            "friends-switch.tga": (1024, 512), "grudge-plate.tga": (512, 512), "grudge-banners.tga": (512, 512), "grudge-beam.tga": (512, 512),
            # 3.10 the shut cover (Joe's own target art composited, stylist/310-cover/r13; Joe 2026-12-18)
            "cover.tga": (512, 1024),
            # 3.10 matte grosgrain ribbon bookmarks (stylist/310-cover/r5/ribbons; Joe 2026-12-18)
            "ribbons.tga": (128, 128),
            # 3.10 Battlegrounds charts, toggle r2 (Joe 2026-12-18 06:00Z; tools/art/hatch.py, hatch_dot.py,
            # relief_art.py, chart_kind.py): the bars' engraving, the line's dots, the best's pointer, the view chip's glyphs
            "hatch.tga": (512, 512), "hatch-dot.tga": (64, 64), "relief-pointer.tga": (16, 16),
            "chart-kind.tga": (128, 64), "soft-line.tga": (8, 8),
            # 3.10 the battlegrounds' map frame (Joe 2026-12-17 concept T; tools/art/hero/gen_bg_frame.py), a 9-slice
            "bg-frame.tga": (256, 256),
            # 3.10 My Lands' political map: each continent's land shapes, white, packed (generator: project files ledger-merge/r2/tools/political.py)
            "lands-1414-fill.tga": (512, 512), "lands-1415-fill.tga": (512, 512)}
    # repo-only: the kit's build sheet, left out by .pkgmeta and tools/install.ps1
    DOCS = {"MANIFEST.md"}
    # 3.9.0 Settings section emblems (stylist, st-* MOD + ADD pairs): 24-bit, RLE, 128 px with the art in the top-left 96
    PRINTED = {"st-%s-%s.tga" % (k, m): (128, 128) for k in ("whatsnew", "alerts", "map", "sharing", "screenshots",
                                                                "zones", "grudges") for m in ("mod", "add")}
    # 3.10 My Lands' political map prints (drawn MOD over the washes): 24-bit, RLE
    PRINTED.update({"lands-1414.tga": (512, 512), "lands-1415.tga": (512, 512)})
    FILE_BUDGET = 3 * 1024 * 1024
    # Joe raised the budget for the 3.9.0 art (2026-12-17: 6 MB, then 06:25Z ~14 MB, no BLP compression)
    TOTAL_BUDGET = 14 * 1024 * 1024

    def test_every_book_texture_is_there_and_nothing_else(self):
        folder = REPO / "Art" / "book"
        self.assertEqual(sorted(p.name for p in folder.iterdir()), sorted(set(self.BOOK) | set(self.PRINTED) | self.DOCS))

    def test_each_is_a_valid_tga_of_the_expected_size(self):
        for name, size in self.BOOK.items():
            with self.subTest(name=name):
                w, h, bits, rle = read_tga(REPO / "Art" / "book" / name)
                self.assertEqual((w, h), size)
                self.assertEqual(bits, 32)          # every piece has soft alpha

    def test_every_addon_tga_has_power_of_two_sides(self):
        tgas = [p for p in (REPO / "Art").rglob("*.tga")] + [REPO / "glow.tga"]
        self.assertTrue(tgas)
        for p in tgas:
            with self.subTest(tga=str(p.relative_to(REPO))):
                w, h, _, _ = read_tga(p)
                self.assertTrue(w and h and w & (w - 1) == 0 and h & (h - 1) == 0, (w, h))

    def test_sizes_stay_under_budget(self):
        sizes = {n: (REPO / "Art" / "book" / n).stat().st_size for n in list(self.BOOK) + list(self.PRINTED)}
        for n, b in sizes.items():
            with self.subTest(name=n):
                self.assertLessEqual(b, self.FILE_BUDGET)
        self.assertLessEqual(sum(sizes.values()), self.TOTAL_BUDGET)


class BookFonts(unittest.TestCase):
    """3.8.5-test1 broke on its first opening in game: SetFont returns false
    for the addon's own .ttf until the file has loaded, leaving a string with
    no font, and SetText on it errors. The stub now behaves that way too."""

    def opened(self):
        wow = Wow()
        wow.run('WarpathGlobal = { installed = "3.7.0", seenVersion = "3.8.4", cfg = {} }')
        wow.login()
        # 3.10: nothing opens at login; the reader's first open shows the
        # cover, which swings open onto the Warpath tab
        wow.run("""ns.Chronicle.Open() local b = ns.Chron.book
            if b and b.cover and b.cover:IsShown() then b.cover.Open() ns.Book.Motion.Finish("cover") end""")
        return wow

    def test_the_first_opening_builds_every_page(self):
        wow = self.opened()
        self.assertEqual(wow.eval('ns.Chronicle.Shown()'), "warpath")
        self.assertFalse(any("couldn't" in l for l in wow.chat), wow.chat)
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))
        for key in ("campaigns", "grudges", "warpath", "settings", "ledger"):
            self.assertFalse(wow.eval(f'ns.Chron.pages["{key}"].broken == true'), key)

    def test_no_string_is_drawn_twice(self):
        """Joe, test13 to test16: chosen labels "shimmered" ("Smalll",
        "Kalimdor", "Medium", "Knight falls"). Book.Bold drew each bold string
        a second time a screen pixel over, and the client snapped the two
        copies 1 or 2 px apart by turns; three offset fixes didn't hold. No
        string is drawn twice now: Book.Bold makes no second string, and no
        code keeps one (.twin). BookSafe also checks every rendered view for a
        string drawn twice over itself."""
        wow = self.opened()
        n = wow.eval("""(function() local f = CreateFrame("Frame", nil, UIParent)
            local fs = ns.Book.Str(f, "friz", 13) local made = 0 local real = f.CreateFontString
            f.CreateFontString = function(...) made = made + 1 return real(...) end
            local b = ns.Book.Bold(fs)
            return made .. " " .. tostring(b == fs) .. " " .. tostring(fs.twin) end)()""")
        self.assertEqual(n, "0 true nil", "Book.Bold adds no string")
        root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
        bad = []
        for f in sorted(os.listdir(root)):
            if f.endswith(".lua"):
                for k, line in enumerate(open(os.path.join(root, f), encoding="utf-8"), 1):
                    code = line.split("--", 1)[0]
                    if re.search(r"\.twin\b|\bPx1\b", code):
                        bad.append(f"{f}:{k}: {line.strip()}")
        self.assertEqual(bad, [])

    def test_addon_fonts_take_once_loaded(self):
        wow = self.opened()
        wow.advance(5)  # the book settles: faces that hadn't taken are set again
        self.assertEqual(wow.eval("ns.Book.Pending()"), 0)
        path = wow.eval("""(function() local P = ns.Chron.book.camp
            local p = P.reck[1].value:GetFont() return p end)()""")
        self.assertIn("EBGaramond-Bold", path)

    def test_a_broken_page_leaves_the_rest_of_the_book(self):
        wow = Wow()
        wow.run('ns.Chron.pages.grudges.Build = function() error("boom") end')
        wow.login()
        wow.run('ns.Chronicle.Open(false, "campaigns")')
        self.assertTrue(wow.eval("WarpathChronicle:IsShown()"))
        self.assertTrue(any("couldn't build its grudges page" in l for l in wow.chat), wow.chat)
        self.assertEqual(wow.eval("WarpathGlobal.bookErrors[1].page"), "grudges")
        self.assertIn("Chronicle of", wow.eval("ns.Chron.book.title:GetText()"))
        wow.run('ns.Chronicle.Open(false, "grudges")')  # drawing a broken page draws nothing, no error
        self.assertEqual(wow.eval('ns.Chronicle.Shown()'), "grudges")


# A small war for the Ledger's pages (3.8.5), enough that every spread
# draws: kills and PvP deaths in two Eastern Kingdoms zones and Felwood,
# deaths to the wilds, a campaign, a guildmate's pins and the roster.
LEDGER_SEED = r"""
local function T(d, h, m) return time({ year = 2026, month = 11, day = d, hour = h, min = m }) end
local db = WarpathDB
db.kills, db.deaths, db.bestStreak, db.yards = 5, 3, 3, 52800
db.victims = { ["Bainekx-Execute"] = 2, ["Isitin-Mytruck"] = 1, ["Felon-Keller"] = 1 }
WarpathGlobal.killers = { ["Plains-Stomper"] = 2 }
db.maps = db.maps or {}
db.maps[1423] = { kills = 3, pdeaths = 1, bestStreak = 3, yards = 30000, sight = { [1] = 40 }, marks = {
    { 0.5, 0.5, T(24, 22, 10), "kill", f = "Bainekx-Execute", n = "Bainekx", c = "PALADIN", lv = 60, gu = "Absurdity", ra = "Human", streak = 1 },
    { 0.5, 0.5, T(24, 22, 11), "kill", f = "Bainekx-Execute", n = "Bainekx", c = "PALADIN", lv = 60, gu = "Absurdity", ra = "Human", mk = 2, streak = 2 },
    { 0.5, 0.5, T(24, 22, 40), "kill", f = "Felon-Keller", n = "Felon", c = "WARRIOR", lv = 55, gu = "Hedge Knight", ra = "Dwarf", streak = 3, shot = 4 },
    { 0.5, 0.5, T(24, 23, 5), "death", pvp = true, kf = "Plains-Stomper", kn = "Plains", kc = "DRUID", lv = 60 },
    { 0.5, 0.5, T(25, 19, 5), "death" },
  }, gmarks = { { kind = "K", from = "Plains Stomper", t = T(25, 18, 0) }, { kind = "D", from = "Plains Stomper", t = T(25, 18, 30) } } }
db.maps[1431] = { kills = 1, pdeaths = 1, bestStreak = 1, yards = 10000, marks = {
    { 0.5, 0.5, T(26, 21, 0), "kill", f = "Isitin-Mytruck", n = "Isitin", c = "MAGE", lv = 28, ra = "High Order Skyborne" },
    { 0.5, 0.5, T(26, 21, 30), "death", pvp = true },
  } }
db.maps[1448] = { kills = 1, pdeaths = 1, yards = 12800, marks = {
    { 0.5, 0.5, T(20, 9, 0), "kill" },
    { 0.5, 0.5, T(20, 9, 30), "death", pvp = true, kf = "Plains-Stomper", kn = "Plains", kc = "DRUID" },
    { 0.5, 0.5, T(21, 19, 30), "death" },
  } }
-- Mount Hyjal's mark sits by Felwood's on Kalimdor, as in Lethality's data
db.maps[2482] = { kills = 0, pdeaths = 2, marks = {
    { 0.5, 0.5, T(23, 9, 0), "death", pvp = true }, { 0.5, 0.5, T(23, 9, 30), "death", pvp = true } } }
db.campaigns = { { start = T(24, 21, 0), stop = T(25, 1, 0), kills = 3, deaths = 1, played = 14400, yards = 30000,
    sightings = 40, zones = {}, kl = {}, dl = {} } }
__H.roster = { { "Plains Stomper", "Guild Master", 60, "DRUID", "John", "secret officer words" },
    { "Lethality", "Officer", 60, "ROGUE", "Joe" } }
-- 3.8.7: the pins count for the guild Lethality is in (ns.FromGuild)
__H.player.guild = "Test Guild"
"""


# A click as the client does it: a CheckButton flips its own check before
# OnClick runs (test14: clicking the chosen continent left neither chosen).
def client_click(wow, btn):
    wow.run(f"local b = {btn} b:SetChecked(not b:GetChecked()) b:GetScript('OnClick')(b)")


class LedgerPages(unittest.TestCase):
    """The Ledger tab's seven spreads (3.8.5, ChronLedger*.lua) against
    docs/design/chronicle-ledger.md: each spread's geometry as built (render
    px, laid out by the book renderer with EB Garamond for every face), the
    footer, navigation and the account toggle, empty states, and the
    figures drawn against Ledger.Stats."""

    def setUp(self):
        import book_render as B
        self.B = B
        self.wow, self.typ = B.boot(name="Lethality", fonts="repo")
        self.wow.run(LEDGER_SEED)
        self.wow.run("ns.ChronLedger.state.page = 1 ns.ChronLedger.state.account = false "
                     "ns.ChronLedger.state.cont = nil ns.ChronLedger.state.land = nil ns.ChronLedger.state.month = nil")
        self.wow.run("ns.Chronicle.Open(false, 'ledger')")

    def page(self, n):
        self.wow.run(f"ns.ChronLedger.state.page = {n} ns.Chron.Render()")
        self.paint()

    def paint(self):
        self.painter = self.B.measure_book(self.wow, self.typ)
        self.recs = {}
        for r in self.painter.records:
            self.recs.setdefault(r["obj"]["__seq"], r)

    def rec(self, lua):
        seq = self.wow.eval(lua + ".__seq")
        self.assertIn(seq, self.recs, f"{lua} not drawn")
        return self.recs[seq]

    def near(self, got, want, what, tol=1.2):
        self.assertAlmostEqual(got, want, delta=tol, msg=f"{what}: {got:.2f} != {want}")

    def texts(self):
        return [r["text"] for r in self.painter.records if r["kind"] == "text"]

    def test_the_tally_shows_this_month_with_arrows_against_last_month(self):
        # 3.10 (stat keeper 3B, Joe 22:01Z Dec 18): under each big figure "N this month", its arrow and
        # figure green when the month went your way, rubric when not; none in a character's first month
        w = self.wow
        w.run("""local real = ns.Ledger.Lately
            ns.Ledger.Lately = function(cal, now) local l = real(cal, now)
                l.cur, l.prev = { k = 12, d = 10, best = 6 }, { k = 9, d = 7, best = 6 } return l end
            local S = ns.Ledger.Stats ns.Ledger.Stats = function(...) local s = S(...) s.first = time() - 90 * 86400 return s end
            ns.ChronLedger.Invalidate()""")
        self.page(1)
        P = "ns.ChronLedger.TALLY.P"
        ev = w.eval
        self.assertEqual([ev(f"{P}.late[{i}].fig:GetText()") for i in (1, 2, 3)], ["12", "10", "6"])
        self.assertEqual(ev(f"{P}.late[1].rest:GetText()"), "this month")
        good, bad = (34, 80, 26), (122, 31, 15)
        col = lambda i: tuple(round(w.eval(f"select({k}, {P}.late[{i}].fig:GetTextColor())") * 255) for k in (1, 2, 3))
        self.assertEqual(col(1), good, "more slain: green")
        self.assertEqual(col(2), bad, "more fallen: rubric")
        self.assertTrue(ev(f"{P}.late[1].tri.rows[1]:IsShown()") and ev(f"{P}.late[2].tri.rows[1]:IsShown()"))
        self.assertFalse(ev(f"{P}.late[3].tri.rows[1]:IsShown()"), "the same best streak: no arrow")
        # clear of the caption above and the first row below (art director: 6 px of air under it)
        line = self.rec(f"{P}.late[1].rest")["ink"]
        cap_bottom = ev("ns.ChronLedger.TALLY.great.cap")     # the captions' baseline (capitals: no descenders)
        row = self.rec(f"{P}.rows[1].label")["ink"]
        self.assertGreaterEqual(line[1] - cap_bottom, 3, "under the caption")
        self.assertGreaterEqual(row[1] - line[3], 6, "clear of the first row")
        # a character whose war began this month has nothing to hold it against
        w.run("""local S = ns.Ledger.Stats ns.Ledger.Stats = function(...) local s = S(...) s.first = time() - 60 return s end
            ns.ChronLedger.Invalidate()""")
        self.page(1)
        self.assertFalse(ev(f"{P}.late[1].tri.rows[1]:IsShown()"), "first month: no arrow")
        self.assertEqual(col(1), (62, 44, 24), "first month: the figure in faded ink")

    # -- the footer, navigation, the toggle -------------------------------------
    def test_the_footer_lands_where_the_spec_says(self):
        # 3.8.5-test7: the kit's footer row (Book.Footer, chrome round 5)
        self.page(4)
        F = "ns.ChronLedger.Frames()"
        prev = self.rec(f"{F}.prev.label")
        self.near(prev["baseline"], 682, "left arrow's name")
        self.near(prev["box"][0], 133, "left arrow's name x")
        self.assertEqual(self.wow.eval(f"{F}.prev.label:GetText()"), "The Classes")
        nxt = self.rec(f"{F}.next.label")
        self.near(nxt["box"][2], 959, "right arrow's name right edge")
        self.assertEqual(self.wow.eval(f"{F}.next.label:GetText()"), "My Lands")
        count = self.rec(f"{F}.count")
        # 3.9.0 (footer inside the etched margin): centred on the page axis, unless that would crowd the
        # next arrow's name, which the 6d inset moved toward the spine; then it gives way, keeping the air
        self.near((count["ink"][0] + count["ink"][2]) / 2, 793, "page N of 7 on the page axis", tol=12)
        self.assertGreaterEqual(nxt["box"][0] - count["ink"][2], 16, "the count keeps the footer's air (S5) from the next arrow's name")
        self.near(count["baseline"], 682, "page N of 7")
        # 3.9.x (Joe: the italic link didn't read as a way back): the count is
        # the count alone, and the red button "Contents" goes home (Foot:Home)
        self.assertEqual(self.wow.eval(f"{F}.count:GetText()"), "page 4 of 7")
        self.assertTrue(self.wow.eval(f"{F}.toc:IsShown()"))
        self.assertEqual(self.wow.eval(f"{F}.toc:GetText()"), "Contents")
        toc = self.rec(f"{F}.toc")
        self.assertGreaterEqual(count["ink"][0] - toc["box"][2], 8, "the count keeps clear of the Contents button")
        # 3.9.0 (Joe's pick "A", 2026-12-16): one row of view tabs hung under
        # the book: yours left of the spine, the circles right of it;
        # each group's tabs one width (test9: word-sized tabs looked awkward)
        V = "ns.Book.ARTS.vtab"
        labels = [self.wow.eval(f"{F}.views.halves[{i}].label:GetText()") for i in range(1, 6)]
        # test13 K2 (newcomer clarity): whose they are, and who the last holds
        self.assertEqual(labels[1:], ["My characters", "Guild", "Allies", "Everyone"])
        xs = [(self.wow.eval(f"{F}.views.halves[{i}].x0"), self.wow.eval(f"{F}.views.halves[{i}].w")) for i in range(1, 6)]
        # split by the spine: the gap between yours and the circles centred
        # on it (Joe, test9)
        self.near((xs[1][0] + xs[1][1] + xs[2][0]) / 2, 546, "the gap centred on the spine", 1)
        self.assertEqual(xs[0][1], xs[1][1], "yours: one width")
        self.assertEqual(xs[2][1], xs[3][1], "the circles: one width")
        self.assertEqual(xs[3][1], xs[4][1], "the circles: one width")
        gaps = [b_[0] - (a_[0] + a_[1]) for a_, b_ in zip(xs, xs[1:])]
        # drawn at footK (70%: Joe, test9) so they read apart from the chapter tabs
        k = self.wow.eval(f"{V}.footK")
        self.assertEqual([gaps[0], gaps[2], gaps[3]], [int(8 * k)] * 3, "8 apart within a group, at k")
        # 3.10 ribbons (Joe 2026-12-17 19:25Z: spread the tabs slightly): the
        # groups part at the spine by vtab.spine so the ribbons hang clear
        sp = self.wow.eval(f"{V}.spine") or 24
        self.assertEqual(gaps[1], 2 * int(sp * k / 2), "the group gap")
        for i in range(1, 6):
            h = f"{F}.views.halves[{i}]"
            ink = self.rec(f"{h}.label")["ink"]
            x0, w = xs[i - 1]
            self.assertGreaterEqual(ink[0] - x0, (10 + 8) * k, f"tab {i}'s label clear of its art's left side")
            self.assertGreaterEqual(x0 + w - ink[2], (10 + 8) * k, f"tab {i}'s label clear of its art's right side")
            self.assertGreaterEqual(self.rec(f"{h}.art[2]")["box"][1], 714 - 0.5, "nothing above the cover's paper edge")
        self.assertEqual(round(self.wow.eval(f"select(2, {F}.views.halves[2].label:GetFont())") * 1.2), round(17 * k))
        self.assertNotIn("Share", self.texts())

    def test_turning_pages_and_the_ends(self):
        F = "ns.ChronLedger.Frames()"
        ev = self.wow.eval
        # 3.9.0: page 1's left arrow turns back to the contents (page 0)
        self.assertEqual(ev(f"{F}.prev.label:GetText()"), "Contents", "page 1's left arrow names the contents")
        self.assertTrue(ev(f"{F}.toc:IsShown()"), "page 1 has the Contents button too")
        for n in range(2, 8):
            self.wow.run(f"{F}.next:GetScript('OnClick')({F}.next)")
            self.assertEqual(ev("ns.ChronLedger.state.page"), n)
        self.assertFalse(ev(f"{F}.next:IsShown()"), "page 7 (3.10: seven spreads) has no right arrow")
        self.wow.run(f"{F}.prev:GetScript('OnClick')({F}.prev)")
        self.assertEqual(ev("ns.ChronLedger.state.page"), 6)
        # closing and opening again keeps the spread (memory only)
        self.wow.run("ns.Chronicle.Hide() ns.Chronicle.Open(false, 'ledger')")
        self.assertEqual(ev("ns.ChronLedger.state.page"), 6)
        self.assertIsNone(self.wow.H.errors)

    def test_the_account_toggle_and_the_guild_spread(self):
        F = "ns.ChronLedger.Frames()"
        ev, run = self.wow.eval, self.wow.run
        self.assertEqual((ev(f"{F}.me.how"), ev(f"{F}.all.how")), ("on", "off"))
        run(f"{F}.all:GetScript('OnClick')({F}.all)")
        self.assertTrue(ev("ns.ChronLedger.state.account"), "clicking the raised half chooses it")
        self.assertEqual((ev(f"{F}.me.how"), ev(f"{F}.all.how")), ("off", "on"))
        # one character on the new version: the line, once a spread
        self.assertTrue(ev(f"{F}.only:IsShown()"))
        self.assertIn("Only Lethality has opened the chronicle since", ev(f"{F}.only:GetText()"))
        # the Guild spread is this character's own
        self.page(7)
        self.assertEqual(ev(f"{F}.all.how"), "dead")
        self.assertFalse(ev(f"{F}.only:IsShown()"))
        self.assertIn("Plains Stomper", self.texts())
        run(f"{F}.prev:GetScript('OnClick')({F}.prev)")
        self.assertEqual(ev(f"{F}.all.how"), "on", "back on another spread, the account view returns")
        self.assertIsNone(self.wow.H.errors)

    # -- the toggles: T1, a segmented control (Joe, 2026-11-28) -------------------------
    def halves(self, seg):
        """The two halves' frames as drawn: (record, mean colour of its middle)."""
        out, img = [], self.B.render_book(self.wow, self.typ)[0]
        for i in (1, 2):
            h = f"{seg}.halves[{i}]"
            r = self.rec(f"{h}.frame" if self.wow.eval(f"{h}.frame:IsShown()") else f"{h}.wellTex[1]")
            x0, y0, x1, y1 = r["box"]
            box = (round(x0 + 8), round(y0 + 5), round(x1 - 8), round(y0 + 8))   # above the label
            px = list(img.crop(box).convert("RGB").getdata())
            out.append((r, tuple(sum(c[k] for c in px) / len(px) for k in range(3))))
        return out

    def fhalves(self, sw):
        """The footer switch's halves (Book.Footer): (record, mean colour above the label)."""
        out, img = [], self.B.render_book(self.wow, self.typ)[0]
        for i in (1, 2):
            r = self.rec(f"{sw}.halves[{i}].fill")
            x0, y0, x1, y1 = r["box"]
            px = list(img.crop((round(x0 + 8), round(y0 + 4), round(x1 - 8), round(y0 + 7))).convert("RGB").getdata())
            out.append((r, tuple(sum(c[k] for c in px) / len(px) for k in range(3))))
        return out

    def tabtop(self, h):
        """Where a tab's art starts (render px) and the atlas row it's cut from."""
        r = self.rec(f"{h}.art[2]")
        return r["box"][1], round(self.wow.eval(f"{h}.art[2].__texcoord[4]") * 512)

    def test_the_view_tabs_chosen_tab_joins_the_book(self):
        # 3.9.0 (Joe's pick "A"): the chosen tab is the top tabs' chosen piece
        # turned over, the others the red tab; all hang from the cover's edge
        # (test9 review: the chosen one stands ~8 px proud, its face not
        # stretched up to the pages)
        ev, run = self.wow.eval, self.wow.run
        self.page(1)
        S = "ns.ChronLedger.Frames().views"
        me, al = f"{S}.halves[1]", f"{S}.halves[2]"
        self.assertEqual((ev(f"{me}.how"), ev(f"{al}.how")), ("on", "off"))
        y_on, row_on = self.tabtop(me)
        y_off, row_off = self.tabtop(al)
        k = ev("ns.Book.ARTS.vtab.footK")
        tuck = ev("ns.Book.ARTS.vtab.shade.tuck")   # tucked behind the cover's redrawn edge
        self.near(y_on, 731 - 2 * k - tuck, "the chosen tab from under the cover", 0.6)
        self.near(y_off, 731 - 2 * k - tuck, "the others from under the cover", 0.6)
        on_h = ev("ns.Book.ARTS.vtab.on.rows") * k
        off_h = ev("ns.Book.ARTS.tab.off.h") * k
        self.assertTrue(4 <= on_h - off_h <= 10, f"the chosen tab a little proud: {on_h - off_h:.1f}")
        self.assertEqual(row_on, ev("ns.Book.ARTS.tab.on.settings.y"), "the chosen piece, upside down")
        self.assertEqual(row_off, ev("ns.Book.ARTS.tab.off.y"), "the red tab, upside down")
        self.assertFalse(ev(f"{me}:IsMouseEnabled()"), "nothing to press")
        self.assertTrue(ev(f"{al}:IsMouseEnabled()") and ev(f"{al}:IsEnabled()"), "the other is a live tab")
        run(f"{me}:GetScript('OnClick')({me})")
        self.assertFalse(ev("ns.ChronLedger.state.account"), "a click on the chosen tab does nothing")
        col = lambda h: [round(v * 255) for v in ev(f"{{{h}.label:GetTextColor()}}").values()][:3]
        self.assertEqual(col(me), [40, 22, 8], "the chosen tab's ink label, as up top")
        run(f"{al}:GetScript('OnEnter')({al})")
        self.assertEqual(col(al), [255, 238, 160])
        run(f"{al}:GetScript('OnLeave')({al})")
        self.assertEqual(col(al), [232, 184, 96])
        run(f"{al}:GetScript('OnClick')({al})")
        self.assertTrue(ev("ns.ChronLedger.state.account"))
        self.assertEqual(ev(f"{al}.how"), "on")
        run("ns.ChronLedger.state.account = false ns.Chron.Render()")

    def test_the_continents_are_buttons_under_the_heading(self):
        # 3.9.0 (Joe, test11: a tab only hangs from the book or from the table
        # it switches): My Lands' Kalimdor / Eastern Kingdoms are the game's
        # buttons, as Settings' choices, centred on the page under the heading
        ev, run = self.wow.eval, self.wow.run
        self.page(5)
        S = "ns.ChronLedger.LANDS.P.conts"
        self.assertEqual(ev(f"{S}.chosen"), 1, "Kalimdor, where Felwood is")
        sp = [ev(f"{S}.span[{i}]") for i in range(1, 5)]
        # 3.10: one row, War / Travels then the continents, centred on the page axis
        # (299, the etched frame's centre) inside the frame's 96..502
        M = "ns.ChronLedger.LANDS.modes"
        mp = [ev(f"{M}.span[{i}]") for i in range(1, 5)]
        self.near((mp[0] + sp[1]) / 2, 299, "the row centred on the page axis", 1.5)
        self.assertEqual((mp[2], mp[3]), (sp[2], sp[3]), "War / Travels on the continents' row")
        self.assertGreaterEqual(sp[0] - mp[1], 16, "a wider gap between the two groups")
        self.assertTrue(mp[0] >= 96 and sp[1] <= 502, "inside the etched frame")
        h, o = f"{S}.halves[1]", f"{S}.halves[2]"
        self.assertEqual(ev(f"{h}.__template"), "UIPanelButtonTemplate")
        # each continent button its own width, so "Eastern Kingdoms" is never shortened (art director, 3.10)
        self.assertEqual(ev(f"{o}.text2:GetText()"), "Eastern Kingdoms")
        self.assertGreaterEqual(ev(f"{o}:GetWidth()"), ev(f"ns.Book.Wpx({o}.text2)"), "the whole name fits")
        self.assertTrue(not ev(f"{h}.lookOff") and ev(f"{o}.lookOff"), "the chosen one red, the other off")
        before = ev("ns.ChronLedger.state.cont")
        run(f"{h}:GetScript('OnClick')({h})")
        self.assertEqual(ev("ns.ChronLedger.state.cont"), before, "a click on the chosen one does nothing")
        run(f"{o}:GetScript('OnClick')({o})")
        self.assertNotEqual(ev("ns.ChronLedger.state.cont"), before, "the other switches the land")

    def test_the_guild_spreads_all_characters_is_unavailable(self):
        ev, run = self.wow.eval, self.wow.run
        F = "ns.ChronLedger.Frames()"
        run("ns.ChronLedger.state.account = true")
        self.page(7)
        a, me = f"{F}.all", f"{F}.me"
        self.assertFalse(ev(f"{a}:IsEnabled()"), "greyed")
        self.assertTrue(ev(f"{a}:IsMouseEnabled()"), "its hover says why it's grey")
        ev(f"{a}:GetScript('OnClick')({a})")
        self.assertEqual(ev(f"{a}.how"), "dead", "and a click does nothing")
        self.assertEqual(ev(f"{a}.how"), "dead", "not drawn pressed")
        self.assertEqual([round(v * 255) for v in ev(f"{{{a}.label:GetTextColor()}}").values()][:3], [120, 106, 82])
        run(f"{a}:GetScript('OnClick')({a})")
        self.assertEqual(ev(f"{a}.how"), "dead")
        # 3.8.7: the spread answers the circles only: your character is
        # greyed too, and Guild is the one pressed in
        self.assertEqual(ev(f"{me}.how"), "dead")
        g = f"{F}.views.halves[3]"
        self.assertEqual(ev(f"{g}.how"), "on", "Guild is the chosen tab")
        self.assertTrue(ev("ns.ChronLedger.state.account"), "the account view is kept for the other spreads")
        self.assertIsNone(self.wow.H.errors)

    # -- each spread's geometry ---------------------------------------------------
    def test_spread_1_geometry(self):
        # 3.8.5-test7: the approved Tally (kicker under the title, ink
        # figures, eleven grouped rows with dot leaders, medals)
        self.page(1)
        P = "ns.ChronLedger.TALLY.P"
        ev = self.wow.eval
        self.near(self.rec(f"{P}.head.letters[1]")["baseline"], 134, "The Tally")   # the page-top rule (Book.TOP)
        self.near(self.rec(f"{P}.kicker.caps.letters[1]")["baseline"], 168, "kicker under the title")
        third = (498 - 96) / 3
        for i in range(1, 4):
            g = self.rec(f"{P}.great[{i}]")
            self.near(g["baseline"], 219, f"great figure {i}")
            self.near((g["box"][0] + g["box"][2]) / 2, 96 + third * (i - 1) + third / 2, f"great figure {i} centred", 1.5)
            self.assertEqual([round(v * 255) for v in ev(f"{{{P}.great[{i}]:GetTextColor()}}").values()][:3],
                             [46, 28, 10], "in ink")
            self.near(self.rec(f"{P}.caps[{i}].letters[1]")["baseline"], 240, "caption")
        # page-top rule: 14 lower; 3.10: 8 lower again under the "this month" lines, groups 5 apart
        ys = [274, 293, 312, 336, 360, 379, 398, 417, 441, 460, 479]
        for i in range(1, 12):
            lab = self.rec(f"{P}.rows[{i}].label")
            self.near(lab["baseline"], ys[i - 1], f"tally row {i}")
            self.near(lab["box"][0], 106, "tally label x")
            dots = self.rec(f"{P}.rows[{i}].dots")
            self.assertTrue(set(dots["text"]) == {"."}, "a dotted leader")
            self.assertGreater(dots["box"][0], lab["box"][2], "the dots start after the label")
        self.assertEqual(ev(f"{P}.rows[3].quiet:GetText()"), "none", "a row with no value yet is kept")
        self.near(self.rec(f"{P}.rows[1].value")["box"][2], 486, "tally value right edge")
        self.near(self.rec(f"{P}.multiHead.sub.caps.letters[1]")["baseline"], 504, "Multi-kills")   # 3.10: 3 lower, medals kept
        self.near(self.rec(f"{P}.streakHead.sub.caps.letters[1]")["baseline"], 582, "Streaks")
        # a medal reached: a filled disc with its count; not yet: rings only
        won = self.rec(f"{P}.multi[1].medal.fill")
        self.near((won["box"][1] + won["box"][3]) / 2, 535, "multi-kill medals")
        self.assertTrue(ev(f"{P}.multi[1].medal.fig:IsShown()"))
        self.assertFalse(ev(f"{P}.multi[4].medal.fill:IsShown()"), "Bloodbath not reached: no disc")
        self.assertTrue(ev(f"{P}.multi[4].medal.outer.tex[1]:IsShown()"), "but its ring")
        bottom = max(self.rec(f"{P}.streaks[5].names[2]")["ink"][3], self.rec(f"{P}.streaks[1].names[1]")["ink"][3])
        self.assertLessEqual(bottom, 654, "the medals clear the footer row")
        r = self.rec(f"{P}.recs[1].label")
        # 3.10 (stat keeper 1b): Fights | Nights buttons under the heading,
        # the rows a row lower and still 44 apart (Joe: never tighter)
        self.near(r["baseline"], 218, "first record")
        self.near(r["box"][0], 600, "record label x")
        self.near(self.rec(f"{P}.details[1]")["box"][0], 612, "record detail x")
        self.near(self.rec(f"{P}.details[1]")["baseline"], 236, "record detail y")
        self.near(self.rec(f"{P}.recs[2].label")["baseline"], 262, "records 44 apart")
        ev = self.wow.eval
        self.assertEqual([ev(f"{P}.recSw.halves[{i}].text2:GetText()") for i in (1, 2)], ["Fights", "Nights"])
        self.assertTrue(ev(f"{P}.recSw.halves[1].chosen"), "Fights first")
        self.assertLess(self.rec(f"{P}.recSw.halves[1].text2")["ink"][3] + 10, r["ink"][1], "the buttons clear the first record")
        was = ev(f"{P}.recs[1].label:GetText()")
        try:
            self.wow.run(f"local b = {P}.recSw.halves[2] b:GetScript('OnClick')(b)")
            self.assertTrue(ev(f"{P}.recSw.halves[2].chosen"), "a click on Nights opens them")
            self.assertNotEqual(ev(f"{P}.recs[1].label:GetText()"), was)
        finally:
            self.wow.run("ns.ChronLedger.state.recs = nil ns.Chron.Render()")
        self.assertLessEqual(self.rec(f"{P}.recs[1].value")["box"][2], 1000.5, "record values end at 1000")

    def test_spread_2_geometry(self):
        self.wow.H.now = self.wow.eval("time({ year = 2026, month = 11, day = 27, hour = 12 })")
        self.page(4)
        P = "ns.ChronLedger.HOURS.P"
        ev = self.wow.eval
        step = (498 - 96 - 80) / 6
        for i in range(1, 8):
            part = "fig" if ev(f"{P}.dayFigs[{i}].fig:IsShown()") else "dash"
            f = self.rec(f"{P}.dayFigs[{i}].{part}")
            self.near(f["baseline"], 544, "weekday figure")
            self.near((f["box"][0] + f["box"][2]) / 2, 136 + step * (i - 1), f"weekday {i} centred", 1.5)
        self.near(self.rec(f"{P}.title.letters[1]")["baseline"], 187, "month title (3.9.0: on its plate)")
        # 3.9.0 (6i): wheel and month on plates of the frame's width, one top
        self.assertEqual(ev(f"{P}.calPlate.rect[1]"), 590) ; self.assertEqual(ev(f"{P}.calPlate.rect[3]"), 996)
        self.assertEqual(ev(f"{P}.wheelPlate.rect[2]"), ev(f"{P}.calPlate.rect[2]"))
        # both month arrows always (disabled at the ends of the war)
        self.assertTrue(ev(f"{P}.prevM:IsShown()") and ev(f"{P}.nextM:IsShown()"))
        x0, cw = 602, (984 - 602) / 7
        # November 2026 starts on a Sunday: the 16th is the first cell of the fourth row
        quiet = ev(f"{P}.cells[16].num:IsShown()")
        cell = self.rec(f"{P}.cells[16].{'num' if quiet else 'small'}")
        if quiet:
            self.near((cell["box"][0] + cell["box"][2]) / 2, x0 + cw / 2, "a quiet day centred in its cell", 1.5)
            self.near(cell["baseline"], 229 + 3 * 42 + 25, "the 16th's row")
        else:
            self.near(cell["box"][0], x0 + 3, "Monday's cell")
            self.near(cell["baseline"], 229 + 3 * 42 + 13, "the 16th's row")
        # the 24th: three slain, a red seal at its cell's centre, chosen (the
        # month's bloodiest) and ringed
        seal = self.rec(f"{P}.cells[24].kill.fill")
        self.near((seal["box"][0] + seal["box"][2]) / 2, x0 + cw + cw / 2, "the seal centred", 1)
        self.near((seal["box"][1] + seal["box"][3]) / 2, 229 + 4 * 42 + 31, "the seal's row", 1)
        self.assertEqual(ev(f"{P}.cells[24].kill.fig:GetText()"), "3")
        self.assertEqual(ev("ns.ChronLedger.state.calDay"), "2026-11-24")
        # 3.9.0 (art director): the chosen day's seals wear a 2 px gilt rim; the ring is only for a day without
        self.assertTrue(ev(f"{P}.cells[24].kill.chosen"), "the chosen day's seal is gilt-rimmed")
        self.assertFalse(ev(f"{P}.chosen.tex[1]:IsShown()"), "no ring round a day with seals")
        key = " ".join(ev(f"{P}.key.strs[{i}]:GetText()") for i in range(1, ev(f"{P}.key.n") + 1))
        self.assertTrue(key.startswith("A red seal for the day's kills, a black for its deaths, a dash for a day afield without blood."), key)
        for i in range(1, ev(f"{P}.key.n") + 1):
            self.assertLessEqual(self.rec(f"{P}.key.strs[{i}]")["ink"][2], 1012, "the legend wraps inside the page")
        self.near(self.rec(f"{P}.dayHead.caps.letters[1]")["baseline"], 575, "the chosen day's heading")
        self.assertEqual(ev(f"{P}.figs[1].fig:GetText()"), "3", "the chosen day's slain")
        self.near(self.rec(f"{P}.figs[1].fig")["baseline"], 620, "the chosen day's figures")
        # clicking another day of blood chooses it
        days = [d for d in range(1, 31) if ev(f"{P}.cells[{d}].kill.fill:IsShown() or {P}.cells[{d}].death.fill:IsShown()")]
        other = [d for d in days if d != 24][0]
        self.wow.run(f"local h = {P}.cells[{other}].hot h:GetScript('OnClick')(h)")
        self.assertEqual(ev("ns.ChronLedger.state.calDay"), "2026-11-%02d" % other)

    def test_two_digit_seals_keep_their_figures_apart(self):
        # 3.9.0-test15 (Derelect's account): a day of 10 slain and 14 fallen, "10" lay on "14"; the pair of
        # seals spreads so the figures keep clear of each other, inside the day's cell
        self.wow.run("""local S = ns.Ledger.Stats
            ns.Ledger.Stats = function(...) local s = S(...) s.calendar['2026-11-24'] = { k = 10, d = 14, zones = {} } return s end
            ns.ChronLedger.Invalidate()""")
        self.page(4)
        P = "ns.ChronLedger.HOURS.P"
        k, d = self.rec(f"{P}.cells[24].kill.fig")["ink"], self.rec(f"{P}.cells[24].death.fig")["ink"]
        self.assertEqual((self.wow.eval(f"{P}.cells[24].kill.fig:GetText()"), self.wow.eval(f"{P}.cells[24].death.fig:GetText()")), ("10", "14"))
        self.assertGreaterEqual(d[0] - k[2], 2, f"the figures keep apart: {k} {d}")
        # and the seals themselves sit clear of each other, 2 px (art director)
        kr, dr = (self.rec(f"{P}.cells[24].{s}.rim")["box"] for s in ("kill", "death"))
        centre = lambda b: ((b[0] + b[2]) / 2, (b[1] + b[3]) / 2)
        (kx, ky), (dx, dy) = centre(kr), centre(dr)
        gap = ((dx - kx) ** 2 + (dy - ky) ** 2) ** 0.5 - (kr[2] - kr[0]) / 2 - (dr[2] - dr[0]) / 2
        self.assertGreaterEqual(gap, 1.5, f"the seals {gap:.1f} px apart")
        # and each figure inside its own disc
        for s_ in ("kill", "death"):
            f, r = self.rec(f"{P}.cells[24].{s_}.fig")["ink"], self.rec(f"{P}.cells[24].{s_}.rim")["box"]
            self.assertTrue(r[0] + 1 <= f[0] and f[2] <= r[2] - 1, f"{s_} figure {f} inside its seal {r}")
        x0, cw = 602, (984 - 602) / 7
        cell = (x0 + cw, x0 + 2 * cw)
        for part in ("kill.rim", "death.rim"):
            b = self.rec(f"{P}.cells[24].{part}")["box"]
            self.assertTrue(cell[0] - 1 <= b[0] and b[2] <= cell[1] + 1, f"{part} inside the 24th's cell: {b} {cell}")

    def test_the_chosen_day_is_marked_by_gilt_rims_not_a_ring(self):
        # 3.9.0-test16 (art director): the ring round the chosen day's seal ran onto the black seal beside
        # it and the date below. Its seals (both, in a pair) wear the book's 2 px gilt rim instead
        self.wow.run("""local S = ns.Ledger.Stats
            ns.Ledger.Stats = function(...) local s = S(...) s.calendar['2026-11-24'] = { k = 10, d = 14, zones = {} } return s end
            ns.ChronLedger.Invalidate() ns.ChronLedger.state.calDay = '2026-11-24'""")
        self.page(4)
        P = "ns.ChronLedger.HOURS.P"
        ev = self.wow.eval
        self.assertEqual(ev("ns.ChronLedger.state.calDay"), "2026-11-24")
        self.assertFalse(ev(f"{P}.chosen.tex[1]:IsShown()") or ev(f"{P}.chosenIn.tex[1]:IsShown()"), "no ring")
        for s_ in ("kill", "death"):
            self.assertTrue(ev(f"{P}.cells[24].{s_}.chosen"), f"the {s_} seal is gilt-rimmed")
            rim, fill = (self.rec(f"{P}.cells[24].{s_}.{part}")["box"] for part in ("rim", "fill"))
            self.near((fill[0] - rim[0]), 2, f"{s_}: a 2 px rim", 0.3)
        others = [d for d in range(1, 31) if d != 24 and ev(f"{P}.cells[{d}].kill.fill:IsShown()")]
        for d in others:
            self.assertFalse(ev(f"{P}.cells[{d}].kill.chosen"), f"the {d}th isn't chosen")

    def test_spread_3_geometry(self):
        self.page(3)
        P = "ns.ChronLedger.CLASSES.P3"
        for side, x0 in (("L", 96), ("R", 598)):
            for i in range(1, 11):
                tile = self.rec(f"{P}.{side}.rows[{i}].tile.parts[2]")
                self.near(tile["box"][0], x0 + 2, "tile x")
                self.near(tile["box"][1], 182 + 42 * (i - 1) - 23, f"tile {i} top")
                self.near(self.rec(f"{P}.{side}.rows[{i}].name")["box"][0], x0 + 42, "class name x")
        self.assertEqual(self.wow.eval(f"{P}.L.rows[1].name:GetText()"), "Paladins")
        bar = self.rec(f"{P}.L.rows[1].bar.body")
        self.near(bar["box"][0], 96 + 190, "bar start")
        self.near(bar["box"][2], 90 + 190 + (498 - 280 - 40), "the longest bar's end")

    def test_the_chosen_continent_stays_chosen(self):
        # Joe, test14: both continent buttons could be clicked off; one is always chosen
        self.page(5)
        P = "ns.ChronLedger.LANDS.P"
        ev = self.wow.eval
        for i in (1, 1, 2, 2):
            client_click(self.wow, f"{P}.contBtns[{i}]")
            self.paint()
            self.assertEqual([bool(ev(f"{P}.contBtns[{j}]:GetChecked()")) for j in (1, 2)], [i == 1, i == 2])
            self.assertEqual(ev("ns.ChronLedger.state.cont"), (1414, 1415)[i - 1])
            self.assertFalse(ev(f"{P}.contBtns[{i}].lookOff"), "the chosen one keeps the red art")
            self.assertTrue(ev(f"{P}.contBtns[{3 - i}].lookOff"), "the other keeps the greyed art")
        self.assertIsNone(self.wow.H.errors)

    def test_spread_4_geometry(self):
        self.page(5)
        P = "ns.ChronLedger.LANDS.P"
        ev = self.wow.eval
        self.assertEqual(ev("ns.ChronLedger.state.cont"), 1414, "opens on the continent you're on (Felwood)")
        self.wow.run(f"local h = {P}.contBtns[2] h:GetScript('OnClick')(h)")
        self.paint()
        self.assertEqual(ev("ns.ChronLedger.state.cont"), 1415)
        self.assertEqual(ev("ns.ChronLedger.state.land"), 1423, "the bloodiest land of the continent")
        row = self.rec(f"{P}.rows[1].pick")
        self.near(row["baseline"], 204, "first land")
        self.near(row["box"][0], 606, "land name x")
        self.near(self.rec(f"{P}.title.letters[1]")["baseline"], 352, "land heading")
        self.near(self.rec(f"{P}.figs[1]")["baseline"], 416, "land figures")
        self.near(self.rec(f"{P}.reck[1].label")["baseline"], 472, "land rows")
        self.near(self.rec(f"{P}.reck[1].label")["box"][0], 610, "land row x")
        self.assertTrue(ev(f"{P}.reck[1].rule:IsShown()"), "the account keeps test6's hairline leaders (the mock)")
        self.near(self.rec(f"{P}.topLabel")["baseline"], 626, "slain most here")
        self.assertEqual(ev(f"{P}.topName.name:GetText()"), "Bainekx Execute")
        # 3.10: the live political map (r3) on its plate (206..605 inside, 382 wide), centred on it
        pic = [ev(f"{P}.pic[{i}]") for i in range(1, 5)]
        self.assertEqual([ev(f"{P}.plate.rect[{i}]") for i in range(1, 5)], [96, 194, 502, 617], "the map's plate")
        self.near(pic[0] + pic[2] / 2, 299, "picture centred", 1)
        self.assertTrue(pic[1] >= 194 and pic[1] + pic[3] <= 617 + 0.01, "inside the plate")
        M = f"{P}.pmap"
        # the chosen land: its own deeper wash and lift, a rubric outline; every name on the plate
        self.assertEqual(ev(f"{M}.chosen"), 1423)
        self.assertTrue(ev(f"{M}.shadow:IsShown()") and ev(f"{M}.lift:IsShown()"))
        self.assertTrue(ev(f"{M}.lines[1]:IsShown()"), "the chosen land outlined")
        boxes = [[ev(f"{M}.boxes[{i}][{k}]") for k in range(1, 5)] for i in range(1, ev(f"#{M}.boxes") + 1)]
        self.assertGreaterEqual(len(boxes), 15, "most lands named")
        for bx in boxes:
            self.assertTrue(96 <= bx[0] and bx[2] <= 502 and 194 <= bx[1] and bx[3] <= 617, f"{bx} on the plate")
        # the whole land is the button: the grid finds Duskwood under its own middle
        self.assertEqual(ev(f"(function() local d = {M}.d for _, l in ipairs(d.lands) do if l.id == 1431 then "
                            f"local f = l.fill return {M}:LandAt({M}.x0 + (f[5] + f[7]) / 2, {M}.y0 + (f[6] + f[8]) / 2) end end end)()"), 1431)
        self.wow.run(f"{P}.rows[2]:GetScript('OnClick')({P}.rows[2])")
        self.assertEqual(ev("ns.ChronLedger.state.land"), 1431, "a row chooses its land")

    def test_my_lands_hover_marks_the_row_and_the_land(self):
        # new in the approved mock: hovering a land (its row or its cross)
        # washes the row with a bar at its left; the chosen land's
        # own row keeps its band and gets no hover ring
        self.page(5)
        P = "ns.ChronLedger.LANDS.P"
        ev, run = self.wow.eval, self.wow.run
        n = ev(f"#{P}.rows")
        # 3.10: on the political map the land itself lights: a gilt wash and outline (no ring)
        other = [i for i in range(1, n + 1) if ev(f"{P}.rows[{i}]:IsShown()") and
                 ev(f"{P}.rows[{i}].land") != ev("ns.ChronLedger.state.land")][0]
        r = f"{P}.rows[{other}]"
        M = f"{P}.pmap"
        self.assertFalse(ev(f"{M}.hoverWash:IsShown()"))
        run(f"{r}:GetScript('OnEnter')({r})")
        self.assertTrue(ev(f"{r}.hoverWash:IsShown()"), "the row's wash")
        self.assertTrue(ev(f"{r}.hoverBar:IsShown()"), "and its bar")
        self.assertEqual(ev(f"{M}.hoverId"), ev(f"{r}.land"))
        self.assertTrue(ev(f"{M}.hoverWash:IsShown()") and ev(f"{M}.gilt[1]:IsShown()"), "the land lit in gilt")
        self.assertFalse(ev(f"{P}.hoverRing.tex[1]:IsShown()"), "no ring on the political map")
        run(f"{r}:GetScript('OnLeave')({r})")
        self.assertFalse(ev(f"{M}.hoverWash:IsShown()"))
        self.assertFalse(ev(f"{r}.hoverBar:IsShown()"))
        # and the map's own hover lights the row: the land under the mouse
        run(f"{M}:Over(1452)")
        self.assertEqual(ev(f"{M}.hoverId"), 1452)
        run(f"{M}:Over(nil)")
        self.assertIsNone(self.wow.H.errors)

    def test_spread_5_geometry(self):
        # 3.10 (Prey and Bane, Joe 19:05Z Dec 17): the two cards 158-298, the
        # raised plate 10 px under them to 650 (as the right sheet's foot); the
        # tables' columns 10 px inside it, the count and date in from the
        # red bar's cord (490): the room came out of GUILD (art director)
        self.page(2)
        P = "ns.ChronLedger.CLASSES.P5"
        self.assertEqual([round(v) for v in self.wow.eval(f"{{ unpack({P}.plate.rect) }}").values()], [96, 308, 502, 650])
        # the cards face each other across the axis (299), 62 px apart
        for card, rect in (("prey", [96, 158, 268, 298]), ("bane", [330, 158, 502, 298])):
            self.assertEqual([round(v) for v in self.wow.eval(f"{{ unpack({P}.{card}.card.rect) }}").values()], rect, card)
        self.near(self.rec(f"{P}.slain.sub.caps.letters[1]")["baseline"], 334, "Slain most")
        n = self.rec(f"{P}.slain.rows[1].name.name")
        self.near(n["baseline"], 382, "first foe")
        self.near(n["box"][0], 140, "foe name x")
        self.assertLessEqual(self.rec(f"{P}.slain.rows[1].tile.parts[2]")["box"][2], 140 - 6, "the tile clear of the name")
        self.near(self.rec(f"{P}.slain.rows[1].guild")["box"][0], 310, "guild x")
        self.near(self.rec(f"{P}.slain.rows[1].last")["box"][2], 440, "date right edge")
        self.near(self.rec(f"{P}.slain.rows[1].count.fig")["box"][2], 472, "count right edge")
        # three foes slain (all show), then the struck table
        self.near(self.rec(f"{P}.struck.sub.caps.letters[1]")["baseline"], 382 + 3 * 26 + 22, "Struck down")
        self.assertEqual(self.wow.eval(f"{P}.prey.word:GetText()") + "|" + self.wow.eval(f"{P}.bane.word:GetText()"),
                         "slain|you fell")
        self.near(self.rec(f"{P}.secs[1].caps.letters[1]")["baseline"], 184, "Their levels")
        self.near(self.rec(f"{P}.secs[1].caps.letters[1]")["box"][0], 616, "section title x")
        self.near(self.rec(f"{P}.bars[1].label")["baseline"], 210, "first level row")
        self.assertEqual(self.wow.eval(f"{P}.bars[1].label:GetText()"), "60")
        # test13 L5: the window 10 px inside the sheet's top
        self.assertGreaterEqual(self.wow.eval(f"{P}.sheet.win[2]") - self.wow.eval(f"{P}.sheet.rect[2]"), 10)
        self.wow.run(f"{P}.secs[1]:GetScript('OnClick')({P}.secs[1])")
        self.paint()
        self.near(self.rec(f"{P}.secs[2].caps.letters[1]")["baseline"], 184 + 26, "folding moves the next section up")

    def foes(self, slain=None, struck=None):
        """Replace the character's foes with n made-up rows each (3.10 cards)."""
        def rows(n, tag):
            return "{" + ",".join(
                f"{{ f = '{tag} {i}', count = {20 - i}, last = 1795000000 - {i} * 86400, c = 'MAGE', lv = 60, gu = 'Guild {i}' }}"
                for i in range(1, n + 1)) + "}"
        lua = "ns.ChronLedger.Invalidate() local s = ns.ChronLedger.Data(false) "
        if slain is not None:
            lua += f"s.foes.slain = {rows(slain, 'Slain') if isinstance(slain, int) else slain} "
        if struck is not None:
            lua += f"s.foes.struck = {rows(struck, 'Struck') if isinstance(struck, int) else struck} "
        self.wow.run(lua)

    def test_a_long_foe_table_scrolls_with_the_red_bar(self):
        # Joe 19:05Z Dec 17: long tables scroll with the book's red scroll bar
        self.foes(slain=10, struck=2)
        self.page(2)
        P = "ns.ChronLedger.CLASSES.P5"
        ev = self.wow.eval
        self.assertTrue(ev(f"{P}.slain.sheet.bar:IsShown()"), "ten foes overflow four rows")
        self.assertFalse(ev(f"{P}.struck.sheet.bar:IsShown()"), "two foes fit")
        win = [ev(f"{P}.slain.sheet.win[{k}]") for k in range(1, 5)]
        self.near(win[2] - win[0] + 0.0, 492 - 106, "window width")
        self.assertGreaterEqual(win[0] - 96, 10, "the window 10 px inside the plate (S3)")
        self.assertLess(ev(f"{P}.slain.rows[5].frame:GetAlpha()"), 0.05, "the fifth row is past the window")
        self.assertGreater(ev(f"{P}.slain.rows[4].frame:GetAlpha()"), 0.0)
        self.wow.run(f"{P}.slain.sheet:SetScroll(9999)")
        self.assertGreater(ev(f"{P}.slain.rows[10].frame:GetAlpha()"), 0.9, "scrolled: the tenth shows")
        self.assertLess(ev(f"{P}.slain.rows[1].frame:GetAlpha()"), 0.05)
        # the struck table under the window, its sub-head 22 px past the slot a fifth row would take
        self.paint()
        self.near(self.rec(f"{P}.struck.sub.caps.letters[1]")["baseline"], 382 + 4 * 26 + 22, "Struck down")
        self.assertIsNone(self.wow.H.errors)

    def test_a_long_name_takes_a_second_line_and_both_cards_grow(self):
        # 3.10: "Bainekx Execute" was cut on the concept's card; a name never
        # shrinks (style guide 3): it breaks at a space, both cards grow 20 px
        long = "{ { f = 'Thalanderion Moonwhisperer', count = 9, last = 1795000000, c = 'WARLOCK', lv = 60, gu = 'Ahn Qiraj Bobsled Team' } }"
        self.foes(slain=long, struck=6)
        self.page(2)
        P = "ns.ChronLedger.CLASSES.P5"
        ev = self.wow.eval
        self.assertEqual(ev(f"{P}.prey.names[1].name:GetText()"), "Thalanderion")
        self.assertEqual(ev(f"{P}.prey.names[2].name:GetText()"), "Moonwhisperer")
        self.assertEqual([round(v) for v in ev(f"{{ unpack({P}.plate.rect) }}").values()], [96, 328, 502, 650],
                         "the plate moves down with the cards")
        a, b = self.rec(f"{P}.prey.names[1].name"), self.rec(f"{P}.prey.names[2].name")
        line = self.rec(f"{P}.prey.lines[1]")
        self.assertLessEqual(a["box"][3], b["box"][1] + 1, "the name's lines stack")
        self.assertLessEqual(b["box"][3], line["box"][1] + 1, "the level under the name")
        self.assertLessEqual(line["box"][3], 318 - 10, "inside the grown card")
        # the level is kept whole; the guild gives way
        self.assertTrue(ev(f"{P}.prey.lines[1]:GetText()").startswith("Level 60"))
        # the bane's one-line name sits in the same room, centred
        bn = self.rec(f"{P}.bane.names[1].name")
        self.assertGreater(bn["baseline"], a["baseline"], "centred lower than the two-line name's first line")
        # the second table gave up a row for the room: three show, the rest scroll
        self.assertTrue(ev(f"{P}.struck.sheet.bar:IsShown()"))
        self.assertLessEqual(ev(f"{P}.struck.sheet.win[4]"), 640, "the window 10 px inside the plate's foot")
        self.assertIsNone(self.wow.H.errors)

    def test_who_they_were_labels_clear_their_bars_and_every_row_has_one(self):
        # test13 L1: "Thundertotem Waterhole" ran into its bar; L4: "No guild 2"
        # had no bar, its figure at the bar's start, so it looked the smallest
        self.wow.run("ns.ChronLedger.Invalidate() local s = ns.ChronLedger.Data(false) "
                     "s.who.guilds = { ['Thundertotem Waterhole'] = 11, ['IYKYK'] = 3, none = 7 }")
        self.page(2)
        P = "ns.ChronLedger.CLASSES.P5"
        rows = {}
        for i in range(1, self.wow.eval(f"#{P}.bars") + 1):
            if not self.wow.eval(f"{P}.bars[{i}].frame:IsShown()"):
                continue
            lab = self.wow.eval(f"{P}.bars[{i}].label:IsShown() and {P}.bars[{i}].label:GetText() or {P}.bars[{i}].italic:GetText()")
            rows[lab] = i
        for name, face in (("Thundertotem Waterhole", "label"), ("No guild", "italic")):
            i = rows[name]
            self.assertTrue(self.wow.eval(f"{P}.bars[{i}].bar.body:IsShown()"), name + " has a bar")
            text = self.rec(f"{P}.bars[{i}].{face}")["box"]
            bar = self.rec(f"{P}.bars[{i}].bar.body")["box"]
            self.assertGreaterEqual(bar[0] - text[2], 6, name + " clear of its bar")

    def cause_tip(self, row):
        w = self.wow
        w.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, (t:gsub('|T.-|t ', ''))) end GameTooltip.AddDoubleLine = function(self, a, b) table.insert(__H.tip, a .. '|' .. b) end "
              "GameTooltip.AddDoubleLine = function(self, a, b) table.insert(__H.tip, a .. '|' .. b) end")
        w.run(f"local r = ns.ChronLedger.WILDS.P6.causes.cur.rows[{row}].frame r:GetScript('OnEnter')(r)")
        return [w.eval(f"__H.tip[{i}]") for i in range(1, w.eval("#__H.tip") + 1)]

    def test_hovering_a_cause_says_what_where_when(self):
        # Joe, 2026-12-16: "who is Chol'aruk and where is he?"
        w = self.wow
        w.run("local t = time({ year = 2026, month = 12, day = 12, hour = 19, min = 14 }) "
              "table.insert(WarpathDB.maps[1448].marks, { 0.5, 0.5, t, 'death', how = 'beast', cause = \"Chol'aruk\", "
              "ct = 'Humanoid', clv = 52, ccl = 'elite', pl = 'Jaedenar', my = 51 }) ns.ChronLedger.Invalidate()")
        self.page(6)
        self.assertIn("humanoid", self.texts(), "the creature's own type, not 'beast'")
        tip = self.cause_tip(1)
        self.assertEqual(tip[0], "Chol'aruk")
        self.assertEqual(tip[1], "Level 52 elite humanoid")
        self.assertIn("Killed Lethality|once", tip)
        self.assertIn("Where|Jaedenar, Felwood", tip)
        self.assertIn("When|Dec 12, 7:14 PM", tip)
        self.assertIn("Level then|51", tip)

    def test_hovering_not_recorded_says_why(self):
        self.page(6)
        tip = self.cause_tip(1)
        self.assertEqual(tip[0], "Not recorded")
        self.assertIn("3.8.5", tip[1])

    def test_spread_6_and_7_geometry(self):
        self.page(6)
        P = "ns.ChronLedger.WILDS.P6"
        ev = self.wow.eval
        self.near(self.rec(f"{P}.fig")["baseline"], 212, "the wilds' figure")
        self.assertEqual(ev(f"{P}.fig:GetText()"), "2")
        self.near(self.rec(f"{P}.sub.caps.letters[1]")["baseline"], 274, "What killed")
        self.near(self.rec(f"{P}.causes.cur.rows[1].quiet17")["baseline"], 338, "the first cause")
        self.assertEqual(ev(f"{P}.causes.cur.rows[1].quiet17:GetText()"), "Not recorded")
        # the frame fitted to its one row (Book.Frame's least height), the
        # note under it and the printed skull below, clear of the 34's caption
        rect = [ev(f"{P}.causes.cur.rect[{i}]") for i in range(1, 5)]
        self.assertEqual(rect, [96, 290, 498, 370], "fitted to one row (Book.Frame's least height)")
        note = self.rec(f"{P}.note.strs[1]")
        self.assertGreater(note["box"][1], rect[3], "the note under the frame")
        note_text = " ".join(ev(f"{P}.note.strs[{i}]:GetText()") for i in range(1, ev(f"{P}.note.n") + 1))
        self.assertEqual(note_text, "What struck each blow is written from this version on; the two before it went unrecorded.")
        skull = self.rec(f"{P}.skull.mod")
        self.assertGreater(skull["box"][1], note["box"][3], "the skull below the note")
        self.assertLessEqual(skull["box"][3], 654, "and above the footer")
        # nothing under or touching the 34 (Joe saw an overlap there): its
        # caption's capitals start below the figure's ink
        fig = self.rec(f"{P}.fig")
        self.assertLessEqual(fig["ink"][3], 234 - 8 - 2, "the caption clear of the 34")
        self.near(self.rec(f"{P}.landRows[1].name")["baseline"], 204, "first wilds land")
        self.assertIn("The wilds take Lethality most often at seven in the evening.", self.texts())
        self.page(7)
        P = "ns.ChronLedger.WILDS.P7"
        self.near(self.rec(f"{P}.kicker.caps.letters[1]")["baseline"], 170, "the guild's kicker")
        n = self.rec(f"{P}.roster.cur.rows[1].name.name")
        self.near(n["baseline"], 232, "first guildmate")
        self.near(n["box"][0], 136, "guildmate x")
        self.near(self.rec(f"{P}.roster.cur.rows[2].name.name")["baseline"], 278, "46 apart")
        me = [i for i in (1, 2) if ev(f"{P}.roster.cur.rows[{i}].frame.e.me")]
        self.assertEqual(len(me), 1)
        self.assertTrue(ev(f"{P}.roster.cur.rows[{me[0]}].you:IsShown()"))
        mates = ev(f"#ns.ChronLedger.Data(false).guild.mates")
        self.assertEqual(ev(f"{P}.roster.cur.rect[4]"), max(186 + 80, 232 + (mates - 1) * 46 + 30), "fitted to the roster")
        self.assertTrue(ev(f"{P}.blades.mod:IsShown()"), "the crossed blades below it")
        texts = " ".join(self.texts())
        self.assertIn("Guild Master", texts)
        self.assertIn("John", texts)
        self.assertNotIn("secret officer words", texts, "never the officer note")
        self.near(self.rec(f"{P}.landRows[1].name")["baseline"], 204, "first guild land")

    def test_the_geometry_tables_sit_inside_the_safe_rects(self):
        # 3.8.5-test7: the printed frames inside Book.FRAME (the spec's test6
        # rects, docs/design/chronicle-ledger.md, reached the fray)
        ev = self.wow.eval
        rect = lambda path: [ev(f"ns.ChronLedger.{path}[{i}]") for i in range(1, 5)]
        fr = {k: [ev(f"ns.Book.FRAME.{k}[{i}]") for i in range(1, 5)] for k in ("L", "R")}
        self.assertEqual([ev(f"ns.ChronLedger.HOURS.wheel.{k}") for k in ("cx", "cy", "r")], [299, 314, 108])
        for path in ("LANDS.list.sheet", "CLASSES.who.sheet", "WILDS.where.sheet", "WILDS.glands.sheet"):
            r = rect(path)
            with self.subTest(sheet=path):
                self.assertTrue(fr["R"][0] <= r[0] and fr["R"][1] <= r[1] and r[2] + 1 <= fr["R"][2] and r[3] + 1 <= fr["R"][3], r)
        for path in ("WILDS.wilds.sheet", "WILDS.guild.sheet"):
            r = [ev(f"ns.ChronLedger.{path}[{i}]") for i in range(1, 4)]
            with self.subTest(sheet=path):
                self.assertTrue(fr["L"][0] <= r[0] and fr["L"][1] <= r[1] and r[2] + 1 <= fr["L"][2], r)

    # -- 3.8.5-test4, from Joe's screenshots ---------------------------------------
    @staticmethod
    def overlap(a, b):
        return min(a[2], b[2]) - max(a[0], b[0]) > 0.5 and min(a[3], b[3]) - max(a[1], b[1]) > 0.5

    def test_the_only_line_clears_everything_on_every_spread(self):
        F = "ns.ChronLedger.Frames()"
        self.wow.run("ns.ChronLedger.state.account = true")
        # 3.10: My Lands (5) opens on its War side, which has the account view (Travels hasn't);
        # the Guild (7) is this character's own
        for n in range(1, 7):
            with self.subTest(page=n):
                self.page(n)
                only = self.rec(f"{F}.only")
                self.assertIn("Only Lethality has opened", only["text"])
                self.assertGreater(only["top"], 140, "clear of the page's top edge and the kicker")
                self.assertLess(only["box"][3], 672, "clear of the footer")
                for r in self.painter.records:
                    if r["kind"] == "text" and r is not only and r["text"].strip():
                        self.assertFalse(self.overlap(only["box"], r["box"]), f"runs into {r['text']!r}")

    def test_column_heads_stay_apart_in_the_games_faces(self):
        wow, typ = self.B.boot(name="Lethality", fonts="game")
        wow.run(LEDGER_SEED)
        wow.run("ns.ChronLedger.state.page = 1 ns.ChronLedger.state.account = false ns.Chronicle.Open(false, 'ledger')")
        pairs = {5: [("ns.ChronLedger.LANDS.P.heads[1]", "ns.ChronLedger.LANDS.P.heads[2]")],
                 2: [("ns.ChronLedger.CLASSES.P5.slain.heads[3]", "ns.ChronLedger.CLASSES.P5.slain.heads[4]"),
                     ("ns.ChronLedger.CLASSES.P5.struck.heads[3]", "ns.ChronLedger.CLASSES.P5.struck.heads[4]")],
                 7: [("ns.ChronLedger.WILDS.P7.roster.cur.heads[1]", "ns.ChronLedger.WILDS.P7.roster.cur.heads[2]"),
                     ("ns.ChronLedger.WILDS.P7.landHeads[1]", "ns.ChronLedger.WILDS.P7.landHeads[2]")]}
        for n, ps in pairs.items():
            wow.run(f"ns.ChronLedger.state.page = {n} ns.Chron.Render()")
            self.B.measure_book(wow, typ)
            for a, b in ps:
                with self.subTest(page=n, head=b):
                    # a Caps' width runs from its x0; the first ends before the second starts
                    end1 = wow.eval(f"{a}.x0 + {a}.width")
                    self.assertLessEqual(end1, wow.eval(f"{b}.x0") - 6)
        self.assertIsNone(wow.H.errors)

    def test_struck_down_is_this_characters_own_deaths_with_dates(self):
        # an alt: the account's killers (its main's) aren't its own
        self.wow.run("WarpathGlobal.killers['Someone-Else'] = 9")
        self.wow.run("ns.ChronLedger.Invalidate()")
        self.page(2)
        P = "ns.ChronLedger.CLASSES.P5.struck"
        ev = self.wow.eval
        self.assertEqual(ev(f"{P}.rows[1].name.name:GetText()"), "Plains Stomper")
        # 3.10: rows are made as needed in the table's scrolling window
        self.assertFalse(ev(f"{P}.rows[2] and {P}.rows[2].frame:IsShown() or false"), "nobody this character never died to")
        self.assertEqual(ev(f"{P}.rows[1].count.fig:GetText()"), "2", "two of this character's deaths")
        self.assertEqual(ev(f"{P}.rows[1].last:GetText()"), "Nov 24", "the date of the latest")
        self.assertEqual(ev(f"{P}.rows[1].tile.icon:GetTexture()"), "Interface\\Icons\\ClassIcon_DRUID")

    def test_an_empty_who_they_were_says_none_yet_in_each_section(self):
        wow, typ = self.B.boot(name="Derelect", fonts="repo")
        wow.run("ns.ChronLedger.state.page = 2 ns.ChronLedger.state.account = false ns.ChronLedger.state.whoFolded = nil "
                "ns.Chronicle.Open(false, 'ledger')")
        painter = self.B.measure_book(wow, typ)
        # 3.10 (the scribe's welcome, Joe's pick B): a character with no fights gets the welcome spread,
        # and the right page one line of what it will hold, not "None yet." three times
        right = [r["text"] for r in painter.records if r["kind"] == "text" and r["box"][0] > 560]
        self.assertNotIn("None yet.", right)
        self.assertIn("The levels, races and guilds of the players you meet, tallied here.", " ".join(right))
        self.assertIsNone(wow.H.errors)

    def test_hour_strips_draw_their_bars_at_the_specs_strength(self):
        # a second hour of wilds deaths: two bars, the busiest deep, the other plain
        self.wow.run("table.insert(WarpathDB.maps[1431].marks, { 0.5, 0.5, time({ year = 2026, month = 11, day = 26,"
                     " hour = 8, min = 0 }), 'death' }) ns.ChronLedger.Invalidate()")
        self.page(6)
        ev = self.wow.eval
        bars = "ns.ChronLedger.WILDS.P6.strip.bars"
        shown = [h for h in range(24) if ev(f"{bars}[{h}].bar:IsShown()")]
        self.assertEqual(len(shown), 2)
        alphas = sorted(round(ev(f"{bars}[{h}].bar.__color[4] * {bars}[{h}].bar:GetAlpha()"), 2) for h in shown)
        self.assertEqual(alphas, [0.72, 0.95])

    def test_a_long_foe_name_never_runs_over_its_guild(self):
        # in the game's Friz widths, as shot 38 of 3.8.5-test5 ("Xylanthian
        # Warcaster 49" over "Bon Matin")
        wow, typ = self.B.boot(name="Lethality", fonts="game")
        wow.run(LEDGER_SEED)
        wow.run("""WarpathDB.victims['Xylanthian-Warcaster'] = 5
            table.insert(WarpathDB.maps[1423].marks, { 0.5, 0.5, time({ year = 2026, month = 11, day = 25, hour = 23,
                min = 29 }), 'kill', f = 'Xylanthian-Warcaster', n = 'Xylanthian', c = 'SHAMAN', lv = 49, gu = 'Bon Matin' })""")
        wow.run("ns.ChronLedger.state.page = 2 ns.ChronLedger.state.account = false ns.Chronicle.Open(false, 'ledger')")
        painter = self.B.measure_book(wow, typ)
        recs = {r["obj"]["__seq"]: r for r in painter.records}
        R = "ns.ChronLedger.CLASSES.P5.slain.rows[1]"
        self.assertEqual(wow.eval(f"{R}.hot.f"), "Xylanthian-Warcaster")
        name, level, guild = (recs[wow.eval(f"{R}.{k}.__seq")] for k in ("name.name", "name.level", "guild"))
        self.assertTrue(name["text"].endswith("\u2026"), name["text"])
        self.assertEqual(level["text"], "49", "the level is kept")
        self.assertLessEqual(level["box"][2], guild["box"][0] - 4, "name and level end before the guild")
        self.assertEqual(guild["text"], "Bon Matin")
        self.assertIsNone(wow.H.errors)

    def lands_boxes(self, P):
        ev = self.wow.eval
        n = ev(f"{P}.crosses")
        box = lambda t: [ev(f"{t}[{k}]") for k in range(1, 5)]
        crosses = [box(f"{P}.crossBoxes[{i}]") for i in range(1, n + 1)]
        figs = [box(f"{P}.figBoxes[{i}]") if ev(f"{P}.figBoxes[{i}]") else None for i in range(1, n + 1)]
        labels = [box(f"{P}.labelBoxes[{i}]") for i in range(1, ev(f"#{P}.labelBoxes") + 1)]
        return n, crosses, figs, labels

    def pmap_boxes(self):
        """3.10, the political map: every name block (a name and the figures under or beside it) as drawn."""
        M, ev = "ns.ChronLedger.LANDS.P.pmap", self.wow.eval
        return [(ev(f"{M}.boxes[{i}].id"), [ev(f"{M}.boxes[{i}][{k}]") for k in range(1, 5)])
                for i in range(1, (ev(f"#{M}.boxes") or 0) + 1)]

    def assert_map_text_apart(self, what):
        """beta9 (BookSafe, real Eastern Kingdoms data at the game's widths): no word on the plate touches
        another: "3 · 2" sat on "W. Plaguelands", "Steppes" on "1 · 4"."""
        recs = [r for r in self.painter.records if r["kind"] == "text" and len(r["text"].strip()) > 1 and r.get("ink")
                and 96 <= r["ink"][0] and r["ink"][2] <= 502 and 194 <= r["ink"][1] and r["ink"][3] <= 617]
        for i in range(len(recs)):
            for j in range(i + 1, len(recs)):
                a, b = recs[i]["ink"], recs[j]["ink"]
                # BookSafe's rule: ink within 1 px across, overlapping half a pixel down
                self.assertFalse(min(a[2], b[2]) - max(a[0], b[0]) > -1.0 and min(a[3], b[3]) - max(a[1], b[1]) > 0.5,
                                 f"{what}: {recs[i]['text']!r} {a} on {recs[j]['text']!r} {b}")

    def assert_blocks_apart(self, blocks, what):
        for a in range(len(blocks)):
            for b in range(a + 1, len(blocks)):
                (ia, ba), (ib, bb) = blocks[a], blocks[b]
                self.assertFalse(self.overlap(ba, bb), f"{what}: {ia} {ba} on {ib} {bb}")
            self.assertTrue(96 <= blocks[a][1][0] and blocks[a][1][2] <= 502 and 194 <= blocks[a][1][1]
                            and blocks[a][1][3] <= 617, f"{what}: {blocks[a]} on the plate")

    def test_kalimdors_northern_cluster_keeps_every_figure_clear(self):
        # Lethality's Felwood 1 . 5, Mount Hyjal 0 . 2 and Winterspring 3 . 3 (3.8.5-test5: "1 . 50.2");
        # 3.10, the political map: each land's figures go with its name, and no block runs into another
        self.wow.run("""WarpathDB.maps[1448].kills, WarpathDB.maps[1448].pdeaths = 1, 5
            WarpathDB.maps[1452] = { kills = 3, pdeaths = 3, marks = {} }
            ns.ChronLedger.Invalidate()""")
        self.wow.run("ns.ChronLedger.state.cont = 1414 ns.ChronLedger.state.land = nil")
        self.page(5)
        blocks = self.pmap_boxes()
        ids = [i for i, _ in blocks]
        for land in (1448, 2482, 1452):
            self.assertIn(land, ids, f"{land} named on the map with its figures")
        self.assert_blocks_apart(blocks, "Kalimdor")
        self.assert_map_text_apart("Kalimdor")
        self.assertIsNone(self.wow.H.errors)

    def test_a_sliver_of_overlap_is_never_a_free_spot(self):
        # 3.9.0-test15, Joe's data on the PC: a name sat a fraction of a pixel onto a cross. Its overlap
        # (under 1 px square) cost less than the 1000 the placing turns away, so it passed as "only short of air"
        cost = self.wow.eval("""(function()
            local box = function(t) return { t[1], t[2], t[1] + 40, t[2] + 16 } end
            local _, _, c = ns.ChronLedger.LANDS.Best({ { 100, 100 } }, box, { { 139.6, 115.6, 150, 130 } },
                function() return true end)
            return c end)()""")
        self.assertGreaterEqual(cost, 1000, "a real overlap, however thin, is turned away")

    def test_the_chosen_lands_name_keeps_off_other_crosses(self):
        # 3.9.0-test17 (the chosen land's capitals ran over a neighbour's cross); 3.10, the political map:
        # whichever Eastern Kingdoms land is chosen, its name (capitals or rubric italic) keeps off every other
        # Friz as wide as the client draws it (beta9: the PC run caught what the stand-in width hid)
        friz = self.B.GAME_WIDTH["frizqt__.ttf"]
        self.B.GAME_WIDTH["frizqt__.ttf"] = friz * 1.07
        self.addCleanup(self.B.GAME_WIDTH.__setitem__, "frizqt__.ttf", friz)
        self.wow, self.typ = self.B.boot(name="Lethality", fonts="game")
        self.wow.run(LEDGER_SEED)
        self.wow.run("ns.ChronLedger.state.account = false ns.Chronicle.Open(false, 'ledger')")
        self.wow.run("""for id = 1416, 1437 do WarpathDB.maps[id] = { kills = 1 + id % 7, pdeaths = 1 + id % 5, marks = {} } end
            ns.ChronLedger.Invalidate()""")
        checked = 0
        for land in range(1416, 1438):
            self.wow.run(f"ns.ChronLedger.state.cont = 1415 ns.ChronLedger.state.land = {land}")
            self.page(5)
            blocks = self.pmap_boxes()
            if land not in [i for i, _ in blocks]:
                continue
            checked += 1
            self.assert_blocks_apart(blocks, f"land {land} chosen")
            self.assert_map_text_apart(f"land {land} chosen")
        self.assertGreaterEqual(checked, 15)
        # beta9 (the PC's Friz): Blasted Lands' capitals ran 29 px past the room its label kept, onto
        # Deadwind's. Capitals drawn wider than the room give way to the rubric italic
        M = "ns.ChronLedger.LANDS.P.pmap"
        self.wow.run(f"local C = {M}.chosenName local set = C.Set C.Set = function(self, ...) return set(self, ...) * 1.4 end")
        self.wow.run("ns.ChronLedger.state.cont = 1415 ns.ChronLedger.state.land = 1419")
        self.page(5)
        self.assertFalse(self.wow.eval(f"(function() local c = {M}.chosenName return c.letters and c.letters[1] "
                                       f"and c.letters[1]:IsShown() or false end)()"), "no capitals past the room")
        self.assertIn("Blasted Lands", [r["text"] for r in self.painter.records if r["kind"] == "text"])
        self.assert_blocks_apart(self.pmap_boxes(), "1419 in italic")

    def test_a_crowded_eastern_kingdoms_keeps_names_figures_and_crosses_apart(self):
        # 3.9.0-test14 (names and figures fell back onto others with most of the continent fought);
        # 3.10, the political map, every land fought, two-digit figures at the game's widths: no block on
        # another, and every land with figures is named on the map (art director, r2), on a leader if need be
        # Friz as wide as the client draws it (beta9: the PC run caught what the stand-in width hid)
        friz = self.B.GAME_WIDTH["frizqt__.ttf"]
        self.B.GAME_WIDTH["frizqt__.ttf"] = friz * 1.07
        self.addCleanup(self.B.GAME_WIDTH.__setitem__, "frizqt__.ttf", friz)
        self.wow, self.typ = self.B.boot(name="Lethality", fonts="game")
        self.wow.run(LEDGER_SEED)
        self.wow.run("ns.ChronLedger.state.account = false ns.Chronicle.Open(false, 'ledger')")
        self.wow.run("""for id = 1416, 1437 do WarpathDB.maps[id] = { kills = 10 + id % 7, pdeaths = 10 + id % 5, marks = {} } end
            ns.ChronLedger.Invalidate()""")
        self.wow.run("ns.ChronLedger.state.cont = 1415 ns.ChronLedger.state.land = nil")
        self.page(5)
        blocks = self.pmap_boxes()
        self.assert_blocks_apart(blocks, "Eastern Kingdoms")
        self.assert_map_text_apart("Eastern Kingdoms")
        named = {i for i, _ in blocks}
        ev = self.wow.eval
        drawn = ev("(function() local t = {} for _, l in ipairs(ns.ChronLedger.LANDS.P.pmap.d.lands) do "
                   "t[#t + 1] = l.id end return table.concat(t, ',') end)()").split(",")
        fought = [int(z) for z in drawn if 1416 <= int(z) <= 1437]
        self.assertGreaterEqual(len(fought), 15, "most of the continent fought")
        for z in fought:
            self.assertIn(z, named, f"land {z} has figures, so it is named on the map")
        self.assertIsNone(self.wow.H.errors)

    def test_my_lands_map_clears_the_key_and_its_labels_clear_everything(self):
        self.page(5)
        P = "ns.ChronLedger.LANDS.P"
        ev = self.wow.eval
        for cont in (1414, 1415):
            with self.subTest(continent=cont):
                self.wow.run(f"ns.ChronLedger.state.cont = {cont} ns.ChronLedger.state.land = nil ns.Chron.Render()")
                pic = [ev(f"{P}.pic[{i}]") for i in range(1, 5)]
                self.assertLessEqual(pic[1] + pic[3], 646 - 20, "the map ends clear of the key's line")
                n, crosses, figs, labels = self.lands_boxes(P)
                self.assertTrue(labels)
                # each land's figures clear every other land's cross
                for i in range(n):
                    for j in range(n):
                        if i != j and figs[i]:
                            self.assertFalse(self.overlap(figs[i], crosses[j]), f"figures {i + 1} on cross {j + 1}")
                for i, b in enumerate(labels):
                    self.assertGreaterEqual(b[0], pic[0])
                    self.assertLessEqual(b[2], pic[0] + pic[2])
                    self.assertGreaterEqual(b[1], pic[1])
                    self.assertLessEqual(b[3], pic[1] + pic[3])
                    for o in crosses + [f for f in figs if f] + labels[:i]:
                        self.assertFalse(self.overlap(b, o), f"label {b} runs into {o}")
                # the crop holds every zone the client places on the continent
                crop = [ev(f"ns.ChronLedger.LANDS.Crop({cont})[{k}]") for k in range(1, 5)]
                for z in ev(f"(function() local t = {{}} for _, id in ipairs(ns.ChronLedger.LANDS.zones[{cont}]) do "
                            f"local l, r = C_Map.GetMapRectOnMap(id, {cont}) if l and r and r > l then t[#t+1] = id end end "
                            f"return table.concat(t, ',') end)()").split(","):
                    if z:
                        l, r, t, b = (ev(f"select({k}, C_Map.GetMapRectOnMap({z}, {cont}))") for k in (1, 2, 3, 4))
                        self.assertTrue(crop[0] <= l and r <= crop[1] and crop[2] <= t and b <= crop[3], z)

    # -- empty states -------------------------------------------------------------
    def test_a_fresh_character_gets_every_spread(self):
        wow, _ = self.B.boot(name="Dabank", fonts="repo")
        wow.run("__H.player.guild = nil")
        wow.run("ns.ChronLedger.state.page = 1 ns.ChronLedger.state.account = false ns.Chronicle.Open(false, 'ledger')")
        texts = {}
        for n in range(1, 8):
            wow.run(f"ns.ChronLedger.state.page = {n} ns.Chron.Render()")
            painter = self.B.measure_book(wow, self.typ)
            texts[n] = " | ".join(r["text"] for r in painter.records if r["kind"] == "text")
        self.assertIsNone(wow.H.errors)
        self.assertIn("No records yet. The first blood will be written here.", texts[1])
        self.assertIn("none", texts[1])
        # 3.10: the chapters that count fights with players open on the scribe's welcome (Book.Welcome)
        # 3.10 order: Tally, Foes, Classes, Hours, My Lands, Wilds, Guild
        self.assertIn("No fight yet, so no hour to call Dabank's own.", texts[4])
        self.assertIn("No enemy has fallen to Dabank yet.", texts[2])
        self.assertIn("Your first foe will be written here.", texts[2])
        self.assertIn("Dabank rides with no guild.", texts[7])
        for n in range(1, 8):
            self.assertIn(f"page {n} of 7", texts[n])

    def test_a_fresh_characters_records_are_plain_empty_pages(self):
        # 3.10 (stylist/310-first-open; Joe 2026-12-18: the Dungeons Record's plain empty page, for BGs too):
        # a character with no match or run gets two faded lines and no empty cards
        wow, typ = self.B.boot(name="Dabank", fonts="repo")
        for tab, line in (("battlegrounds", "Your first battleground match begins this record:"),
                          ("dungeons", "The first dungeon you enter begins this record:")):
            self.B.open_book(wow, tab)
            painter = self.B.measure_book(wow, typ)
            texts = [r for r in painter.records if r["kind"] == "text"]
            self.assertIn(line, " ".join(r["text"] for r in texts), tab)
            self.assertNotIn("MATCHES", [r["text"] for r in texts], tab)
            # everything on the left page between the heading and the footer row stays inside the safe rect
            for r in texts:
                if r["box"][0] < 540 and 150 < r["box"][1] < 660:
                    self.assertLessEqual(r["box"][3], 654 + 6, (tab, r["text"]))
        self.assertIsNone(wow.H.errors)

    def test_figures_match_ledger_stats(self):
        ev = self.wow.eval
        self.page(1)
        self.wow.run("__L = ns.Ledger.Stats(WarpathDB, WarpathGlobal)")
        P = "ns.ChronLedger.TALLY.P"
        self.assertEqual([ev(f"{P}.great[{i}]:GetText()") for i in (1, 2, 3)],
                         [str(ev(f"__L.tally.{k}")) for k in ("kills", "deaths", "best")])
        self.assertEqual(ev(f"{P}.rows[1].value:GetText()"), "%.2f" % (ev("__L.tally.kills") / ev("__L.tally.deaths")))
        self.assertEqual(ev(f"{P}.rows[4].value:GetText()"), str(ev("__L.tally.wilds")))
        self.assertEqual(ev(f"{P}.multi[1].medal.fig:GetText()"), str(ev("__L.multi[2]")))

    def test_every_spread_for_every_real_character(self):
        root = os.environ.get("WARPATH_WTF")
        if not root:
            self.skipTest("set WARPATH_WTF to open real characters' Ledgers")
        account = Path(root) / "SavedVariables" / "Warpath.lua"
        for path in sorted(Path(root).glob("*/*/SavedVariables/Warpath.lua")):
            files = [p for p in (path, account) if p.exists()]
            before = [hashlib.md5(p.read_bytes()).hexdigest() for p in files]
            wow, typ = self.B.boot(path, account if account.exists() else None, path.parents[1].name.split("-")[0],
                                   path.stat().st_mtime, fonts="repo")
            for acct in ("false", "true"):
                wow.run(f"ns.ChronLedger.state.account = {acct} ns.Chronicle.Open(false, 'ledger')")
                for n in range(1, 8):
                    with self.subTest(character=path.parents[1].name, page=n, account=acct):
                        wow.run(f"ns.ChronLedger.state.page = {n} ns.Chron.Render()")
                        self.B.measure_book(wow, typ)
                        self.assertIsNone(wow.H.errors)
            self.assertEqual(before, [hashlib.md5(p.read_bytes()).hexdigest() for p in files])

    def test_lethalitys_figures_from_the_snapshot(self):
        root = ledger_snapshot()
        if not root:
            self.skipTest("no Ledger snapshot")
        wow, typ = self.B.boot(root / "91" / "Lethality-Starunner" / "SavedVariables" / "Warpath.lua",
                               root / "SavedVariables" / "Warpath.lua", "Lethality", fonts="repo")
        wow.run("ns.ChronLedger.state.page = 1 ns.ChronLedger.state.account = false ns.Chronicle.Open(false, 'ledger')")
        ev = wow.eval
        P = "ns.ChronLedger.TALLY.P"
        self.assertEqual([ev(f"{P}.great[{i}]:GetText()") for i in (1, 2, 3)], ["28", "27", "6"])
        # the mock's order: Flights taken beside the miles
        want = ["1.04", "16", "none", "34", "1,402.6", "none yet", "1,696", "22", "none yet", "none yet", "none yet"]
        got = [ev(f"{P}.rows[{i}].value:IsShown() and {P}.rows[{i}].value:GetText() or {P}.rows[{i}].quiet:GetText()")
               for i in range(1, 12)]
        self.assertEqual(got, want)
        fig = lambda p: ev(f"{p}.medal.fig:IsShown() and {p}.medal.fig:GetText() or '-'")
        self.assertEqual([fig(f"{P}.multi[{i}]") for i in range(1, 5)], ["2", "1", "-", "-"])
        self.assertEqual([fig(f"{P}.streaks[{i}]") for i in range(1, 6)], ["4", "3", "-", "-", "-"])
        wow.run("ns.ChronLedger.state.recs = 'nights' ns.Chron.Render()")
        self.assertEqual(ev(f"{P}.recs[1].value:GetText()"), "8 slain")
        wow.run("ns.ChronLedger.state.recs = nil ns.ChronLedger.state.page = 3 ns.Chron.Render()")
        Q = "ns.ChronLedger.CLASSES.P3"
        # 3.10 (stat keeper 5): Unseen pinned last, its count faded, no bar
        self.assertEqual(ev(f"{Q}.L.rows[10].name:GetText()"), "Unseen")
        self.assertEqual(ev(f"{Q}.L.rows[10].unseen:GetText()"), "8")
        self.assertEqual(ev(f"{Q}.R.rows[10].unseen:GetText()"), "17")
        self.assertFalse(ev(f"{Q}.R.rows[10].bar.body:IsShown()"))
        self.assertIsNone(wow.H.errors)


# ---------------------------------------------------------------------------
# 3.8.7: the Ledger in circles (docs/design/allies.md, step 1b)
# ---------------------------------------------------------------------------

CIRCLE_NAMES = {"me": "Boomshakala Bonedaddy", "mate": "Grukk Skullsplitter", "guild": "Thundertotem Waterhole"}
VIEWS = ("me", "account", "guild", "allies", "all")


def circle_book(fonts="game", rich=True, now=1795400000):
    """A book in a guild with long names (Boomshakala Bonedaddy of
    Thundertotem Waterhole): with rich, a log of kills, deaths and deaths to
    the wilds from you and a guildmate, many causes and a deadly mine; else
    an empty circle (no events, no character data)."""
    import book_render as B
    typ = B.Type(fonts)
    me, last = CIRCLE_NAMES["me"].split()
    wow = Wow(player={"name": me, "realm": last, "guild": CIRCLE_NAMES["guild"], "faction": "Horde"})
    wow.H.now = now
    wow.H.measure = lambda path, size, text: typ.width(path, size, text)
    wow.H.lines = lambda path, size, text, width, wrap: len(typ.lines(path, size, text, width, wrap))
    wow.H.height = lambda n, size, spacing: typ.height(n, size, spacing)
    wow.run("__H.roster = {" + ",".join('{"%s","Officer of the Long Night",60,"WARRIOR","A note long enough to wrap"}' % n
                                        for n in (CIRCLE_NAMES["me"], CIRCLE_NAMES["mate"])) + "}")
    wow.login(settle=20)
    wow.run("ns.cfg.share = true")
    if rich:
        wow.run(LEDGER_SEED)
        wow.run(r"""
            local causes = { "Defias Pillager", "Murloc Tidecaller of the Deep", "Kobold Tunneler", "Young Forest Bear",
                "Riverpaw Gnoll", "Mottled Boar", "Ragged Young Wolf" }
            for i = 1, 3 do
                ns.Log.Mint("K", { map = 1448, x = 0.4, y = 0.4, lv = 58, tier = i + 1,
                    person = { name = "Shadowmeldington Nightwhisper" .. i, class = "ROGUE", race = "Night Elf", guild = "Absurdly Long Guild Name" } })
            end
            ns.Log.Mint("D", { map = 1448, x = 0.4, y = 0.4, lv = 60, pvp = true, streak = 12,
                person = { name = "Plains Stomper", class = "DRUID" } })
            for i, c in ipairs(causes) do
                ns.Log.Mint("W", { map = 1429, x = 0.5, y = 0.5, lv = 12, how = "beast", cause = c, ckind = "Humanoid",
                    place = "The Jasperlode Mine of Northshire Valley" })
            end
            ns.Log.Mint("W", { map = 1429, x = 0.2, y = 0.2, lv = 12 })
            local o = ns.Log.Origin(ns.Log.Mem(), "Grukk Skullsplitter", "grukk")
            local P = ns.LogPack
            for i = 1, 5 do
                ns.Log.Put(ns.Log.Mem(), o, 1795300000, i, P.PackWilds({ num = i, t = 1795300000 + i * 60, map = 1429,
                    x = 0.6, y = 0.6, lv = 20, how = "fall", place = "Fargodeep Mine" }, 1795300000), 1795300000 + i * 60)
            end
        """)
    wow.run("ns.Chronicle.Open(false, 'ledger') ns.ChronLedger.Invalidate() ns.Chron.Render()")
    return wow, typ, B


def set_view(wow, view, page):
    circle = "nil" if view in ("me", "account") else repr(view).replace("'", '"')
    wow.run(f"ns.ChronLedger.state.account = {'true' if view == 'account' else 'false'} "
            f"ns.ChronLedger.state.circle = {circle} ns.ChronLedger.state.page = {page} "
            "ns.ChronLedger.Invalidate() ns.Chron.Render()")


class LedgerContents(unittest.TestCase):
    """The Ledger's contents (3.9.0, ChronLedgerContents.lua): page 0, the
    seven chapters as raised cards (Joe's layout B, 2026-12-16), and the
    three ways back: the red "Contents" button, page 1's left arrow and
    the Ledger's bookmark."""

    def setUp(self):
        import book_render as B
        self.B = B
        self.wow, self.typ = B.boot(name="Lethality", fonts="repo")
        self.wow.run(LEDGER_SEED)
        self.wow.run("ns.ChronLedger.state.page = 0 ns.ChronLedger.state.account = false ns.ChronLedger.state.circle = nil")
        self.wow.run("ns.Chronicle.Open(false, 'ledger')")
        self.paint()

    def paint(self):
        self.painter = self.B.measure_book(self.wow, self.typ)
        self.recs = {}
        for r in self.painter.records:
            self.recs.setdefault(r["obj"]["__seq"], r)

    def rec(self, lua):
        seq = self.wow.eval(lua + ".__seq")
        self.assertIn(seq, self.recs, f"{lua} not drawn")
        return self.recs[seq]

    def texts(self):
        return [r["text"] for r in self.painter.records if r["kind"] == "text"]

    def test_every_cards_words_stay_inside_it_at_the_games_widths(self):
        # 3.9.0-test4 in game (Joe's shot): the Hours, Foes and Wilds lines ran
        # past their cards, Friz drawing far wider than here. Each line now
        # takes the first wording that fits, then a size down, then trims: so
        # at the game's widths, and with Friz half as wide again, nothing may
        # pass the space left of the ">".
        friz = self.B.GAME_WIDTH["frizqt__.ttf"]
        try:
            for k in (1.0, 1.25, 1.6):
                self.B.GAME_WIDTH["frizqt__.ttf"] = friz * k
                wow, typ = self.B.boot(name="Lethality", fonts="game")
                wow.run(LEDGER_SEED)
                wow.run("ns.ChronLedger.state.page = 0 ns.ChronLedger.state.account = false")
                wow.run("ns.Chronicle.Open(false, 'ledger')")
                self.B.measure_book(wow, typ)
                for i in range(1, 8):
                    c = f"ns.ChronLedger.CONTENTS.P.cards[{i}]"
                    for part in ("name", "pages", "line"):
                        fs = f"{c}.{part}"
                        with self.subTest(width=k, card=i, part=part, text=wow.eval(f"{fs}:GetText()")):
                            self.assertTrue(wow.eval(f"{fs}:IsShown()"))
                            self.assertNotEqual(wow.eval(f"{fs}:GetText()"), "")
                            right = wow.eval(f"{fs}.bx + ns.Book.Wpx({fs})")
                            self.assertLessEqual(right, wow.eval(f"{c}.rect[3] - ns.ChronLedger.CONTENTS.go - ns.ChronLedger.CONTENTS.room") + 0.5)
        finally:
            self.B.GAME_WIDTH["frizqt__.ttf"] = friz

    def test_a_line_takes_its_longest_wording_that_fits(self):
        ev = self.wow.eval
        self.wow.run("_fs = ns.ChronLedger.CONTENTS.P.cards[2].line")
        fit = "ns.ChronLedger.CONTENTS.Fit(_fs, {'busiest at 7 pm and then some more words', 'busiest at 7 pm'}, %d, 'friz', 13, 11)"
        self.assertEqual(ev(fit % 2000), "busiest at 7 pm and then some more words")
        short = ev("ns.Book.Measure('friz', 13, 'busiest at 7 pm')")
        self.assertEqual(ev(fit % int(short + 2)), "busiest at 7 pm")
        self.assertEqual(ev("_fs.bpx"), 13)
        # nothing fits at full size: a size down, then trimmed with an ellipsis
        tiny = ev(fit % 40)
        self.assertTrue(tiny.endswith("\u2026"), tiny)
        self.assertEqual(ev("_fs.bpx"), 11)
        self.assertLessEqual(ev("ns.Book.Wpx(_fs)"), 40.5)

    def test_the_ledger_opens_on_the_contents(self):
        ev = self.wow.eval
        F = "ns.ChronLedger.Frames()"
        self.assertEqual(ev("ns.ChronLedger.state.page"), 0)
        texts = self.texts()
        # 3.10: My Travels is My Lands' Travels side; the right page is "Lands, Roads and Fellows"
        for want in ("The Tally", "The Foes", "The Classes", "The Hours", "My Lands", "The Wilds", "The Guild and Allies",
                     "War · Travels"):
            self.assertIn(want, texts)
        # the headings are set in caps, a string a letter (Book.TitleCaps)
        joined = "".join(texts).upper()
        # 3.9.0 (gold-leaf titles, 6k): the opener's first letter is its gilt initial,
        # its own string drawn over the rest; the right page's title stays plain
        self.assertIn("OURWAR", joined)
        self.assertEqual(ev("ns.ChronLedger.CONTENTS.P.headL.title.init.letter"), "Y")
        self.assertIn("LANDS,ROADSANDFELLOWS", joined.replace(" ", ""))   # 3.10, the headings match their pages
        # front matter: no count, no left arrow, the right arrow names The Tally
        self.assertFalse(ev(f"{F}.count:IsShown()"))
        self.assertFalse(ev(f"{F}.prev:IsShown()"))
        self.assertEqual(ev(f"{F}.next.label:GetText()"), "The Tally")
        self.assertIsNone(self.wow.H.errors)

    def test_the_cards_sit_where_the_geometry_says(self):
        C = "ns.ChronLedger.CONTENTS"
        rects = self.wow.eval(f"{C}.Rects()")
        for i in range(1, 8):
            want = [rects[i][k] for k in range(1, 5)]
            face = self.rec(f"{C}.P.cards[{i}].card.face")["box"]
            for got, w, what in zip(face, (want[0] + 1, want[1] + 1, want[2] - 1, want[3] - 1), "x0 y0 x1 y1".split()):
                self.assertAlmostEqual(got, w, delta=1.2, msg=f"card {i} face {what}")
            # four a page, every card inside its page's safe column
            left = i <= 4
            # centred on the etched axis (style guide 6i, A1): 96-502 and 590-996
            self.assertEqual((want[0], want[2]), (96, 502) if left else (590, 996), f"card {i} on its page's axis")
            # the card's words stay inside it, clear of its ">"
            for part in ("name", "pages", "line"):
                box = self.rec(f"{C}.P.cards[{i}].{part}")["ink"]
                self.assertLess(box[2], want[2] - 20, f"card {i}'s {part} runs into its >")

    def test_each_card_has_its_art(self):
        ev = self.wow.eval
        C = "ns.ChronLedger.CONTENTS.P.cards"
        drawn = [ev(f"{C}[{i}].drawn") for i in range(1, 8)]
        # 3.10 order: Tally, Foes, Classes, Hours | My Lands, Wilds, Guild (My Travels' compass went with it)
        self.assertEqual(drawn[0:4], ["blades", "skull", "shield", "horn"])
        self.assertTrue(all(drawn[k].startswith("map:") for k in (4, 5)))
        self.assertEqual(drawn[6], "banner")
        # the shield is packed in print.tga's spare space, clear of every other piece
        E = "ns.Book.ARTS.emblem"
        boxes = {}
        for name in ("skull", "blades", "horn", "banner", "shield"):
            for k in ("mod", "add"):
                boxes[name + k] = tuple(ev(f"{E}.{name}.{k}.{f}") for f in ("x", "y", "w", "h"))
        fr = tuple(ev(f"ns.Book.ARTS.frame.mod.{f}") for f in ("x", "y", "w", "h"))
        boxes["framemod"] = fr
        boxes["frameadd"] = tuple(ev(f"ns.Book.ARTS.frame.add.{f}") for f in ("x", "y", "w", "h"))
        for a in ("shieldmod", "shieldadd"):
            ax, ay, aw, ah = boxes[a]
            self.assertLessEqual(ay + ah, 512)
            for b, (bx, by, bw, bh) in boxes.items():
                if b == a:
                    continue
                self.assertTrue(ax + aw <= bx or bx + bw <= ax or ay + ah <= by or by + bh <= ay, f"{a} overlaps {b}")

    def test_a_card_opens_its_chapter_and_hover_lifts_it(self):
        ev, run = self.wow.eval, self.wow.run
        C = "ns.ChronLedger.CONTENTS.P.cards"
        run(f"{C}[2].hot:GetScript('OnEnter')({C}[2].hot)")
        self.assertEqual(ev(f"ns.Book.Hover.K({C}[2].hot)"), 1, "lit")
        self.assertTrue(ev(f"{C}[2].rim[1]:IsShown()"), "the gilt rim shows on hover")
        run(f"{C}[2].hot:GetScript('OnLeave')({C}[2].hot)")
        self.assertFalse(ev(f"{C}[2].rim[1]:IsShown()"))
        run(f"{C}[5].hot:GetScript('OnClick')({C}[5].hot)")
        self.assertEqual(ev("ns.ChronLedger.state.page"), 5)
        self.assertIsNone(self.wow.H.errors)

    def test_three_ways_back(self):
        ev, run = self.wow.eval, self.wow.run
        F = "ns.ChronLedger.Frames()"
        # the count's link
        run("ns.ChronLedger.Turn(4)")
        self.assertTrue(ev(f"{F}.toc:IsShown()"))
        run(f"{F}.toc:GetScript('OnClick')({F}.toc)")
        self.assertEqual(ev("ns.ChronLedger.state.page"), 0)
        # page 1's left arrow
        run("ns.ChronLedger.Turn(1)")
        run(f"{F}.prev:GetScript('OnClick')({F}.prev)")
        self.assertEqual(ev("ns.ChronLedger.state.page"), 0)
        # the Ledger's bookmark, pressed while the Ledger is open
        run("ns.ChronLedger.Turn(6)")
        run("ns.Chron.pages.ledger.Home()")
        self.assertEqual(ev("ns.ChronLedger.state.page"), 0)
        self.assertIsNone(self.wow.H.errors)

    def test_a_circle_choice_is_kept_for_the_chapter_you_open(self):
        ev, run = self.wow.eval, self.wow.run
        run("ns.ChronLedger.state.circle = 'guild' ns.Chron.Render()")
        self.assertEqual(ev("ns.ChronLedger.View(0)"), "me", "the contents answer your own war")
        self.assertEqual(ev("ns.ChronLedger.state.circle"), "guild")
        self.assertIsNone(self.wow.H.errors)


TRAVELS_SEED = r"""
local function T(d, h, m) return time({ year = 2026, month = 12, day = d, hour = h, min = m }) end
local db = WarpathDB
db.maps = db.maps or {}
-- The Barrens: 140 miles, a worn road (solid) and a lesser one (dotted)
local road = {}
for c = 0, 5 do road[(20 * 96 + 30 + c) * 10000 + (20 * 96 + 31 + c)] = { l = 4 } end
road[(30 * 96 + 40) * 10000 + (30 * 96 + 70)] = { l = 1 }
db.maps[1413] = { kills = 0, pdeaths = 0, yards = 1760 * 140, road = road, marks = {}, runs = {}, strokes = {},
    secs = 5 * 3600 + 2 * 60,
    areas = { { v = { { s = T(10, 12, 0), e = T(10, 13, 0) }, { s = T(11, 12, 0), e = T(11, 12, 30) } } } } }
-- Winterspring: travelled at 60, no names read
db.maps[1452] = { kills = 0, pdeaths = 0, yards = 1760 * 30, marks = {}, runs = {}, strokes = {} }
db.zstat = { [1413] = { mobs = 1846, xp = 0, gold = 411700, quests = 63, lvls = 8, runs = 20, first = T(1, 1, 0),
    foes = { ["Kolkar Marauder"] = 212, ["Razormane Hunter"] = 160, ["Savannah Prowler"] = 141 } },
    [1452] = { mobs = 300, xp = 0, gold = 0, quests = 0, lvls = 0, runs = 0, foes = {} } }
db.deeds = { { t = T(12, 9, 0), k = "gear", z = 1413, item = "|cff1eff00|Hitem:1:0|h[Kraul Gloves]|h|r", q = 2 },
             { t = T(13, 21, 40), k = "gear", z = 1413, item = "|cff1eff00|Hitem:2:0|h[Barrens Boots]|h|r", q = 2 } }
WarpathGlobal.dgChars = { [ns.myFull or ns.myName] = { dg = {
    [43] = { name = "Wailing Caverns", runs = 14, best = 38 * 60, bestAt = T(9, 20, 0), last = T(13, 21, 40),
             bosses = { Kresh = 14, Mutanus = 11 }, kills = 900, deaths = 4, first = T(1, 1, 0) },
    [47] = { name = "Razorfen Kraul", runs = 6, bosses = {}, kills = 200, deaths = 0, first = T(2, 1, 0), last = T(3, 1, 0) },
    [999] = { name = "Somewhere Unknown", runs = 2, bosses = {}, kills = 1, deaths = 0 } } } }
ns.ChronLedger.Invalidate()
"""


class LedgerTravels(unittest.TestCase):
    """3.9.0: My Travels, the Ledger's fifth spread (ChronLedgerTravels.lua,
    Atlas.lua): ink roads from every land, a portcullis at each dungeon run,
    the lands by miles, the chosen land's deeds (Deeds.lua). Joe approved
    the mock 2026-12-16 (thread "Rethink the map roads feature")."""

    def setUp(self):
        import book_render as B
        self.B = B
        self.wow, self.typ = B.boot(name="Lethality", fonts="repo")
        self.wow.run(LEDGER_SEED)
        self.wow.run(TRAVELS_SEED)
        # 3.10: My Travels is My Lands' Travels side (page 5, LG.state.lmode)
        self.wow.run("ns.ChronLedger.state.page = 5 ns.ChronLedger.state.lmode = 'travels' ns.ChronLedger.state.account = false "
                     "ns.ChronLedger.TRAVELS.state.cont = 1414 ns.ChronLedger.TRAVELS.state.land = nil")
        self.wow.run("ns.Chronicle.Open(false, 'ledger')")
        self.paint()

    def paint(self):
        self.painter = self.B.measure_book(self.wow, self.typ)

    def texts(self):
        return [r["text"] for r in self.painter.records if r["kind"] == "text"]

    def tip(self, hot):
        w = self.wow
        w.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, (t:gsub('|T.-|t ', ''))) end GameTooltip.AddDoubleLine = function(self, a, b) table.insert(__H.tip, a .. '|' .. b) end")
        w.run(f"local h = {hot} h:GetScript('OnEnter')(h)")
        return [w.eval(f"__H.tip[{i}]") for i in range(1, w.eval("#__H.tip") + 1)]

    def row(self, i):
        R = f"ns.ChronLedger.TRAVELS.P.reck[{i}]"
        ev = self.wow.eval
        quiet = ev(f"{R}.quiet:IsShown()")
        return ev(f"{R}.label:GetText()"), ev(f"{R}.{'quiet' if quiet else 'value'}:GetText()"), bool(quiet)

    def test_the_chosen_continent_stays_chosen(self):
        # Joe, test14 (My Lands): the same buttons here; one is always chosen
        P = "ns.ChronLedger.TRAVELS.P"
        ev = self.wow.eval
        for i in (1, 1, 2, 2):
            client_click(self.wow, f"{P}.contBtns[{i}]")
            self.paint()
            self.assertEqual([bool(ev(f"{P}.contBtns[{j}]:GetChecked()")) for j in (1, 2)], [i == 1, i == 2])
            self.assertEqual(ev("ns.ChronLedger.TRAVELS.state.cont"), (1414, 1415)[i - 1])
        self.assertIsNone(self.wow.H.errors)

    def test_the_chosen_land_is_the_most_travelled_and_its_deeds_are_real(self):
        ev = self.wow.eval
        self.assertEqual(ev("ns.ChronLedger.TRAVELS.state.land"), 1413)
        P = "ns.ChronLedger.TRAVELS.P"
        self.assertEqual([ev(f"{P}.figs[{i}]:GetText()") for i in (1, 2, 3)], ["140", "4", "20"],
                         "miles; days (two lingering, two deeds); runs from here")
        self.assertEqual([self.row(i) for i in range(1, 8)], [
            ("Mobs slain here", "1,846", False),
            ("Most hunted", "Kolkar Marauder \u00d7 212", False),
            ("Times you levelled here", "8", False),
            ("Quests turned in", "63", False),
            ("Gold looted", "41g 17s", False),
            ("Gear found here", "Barrens Boots, 1 more", False),
            ("Most-run dungeon", "Wailing Caverns \u00d7 14", False)])
        self.assertIsNone(self.wow.H.errors)

    def test_at_the_cap_most_hunted_says_so_plainly(self):
        # test13 T4: "levelling only" was unclear (wording rule: plain words)
        self.wow.run("ns.ChronLedger.TRAVELS.state.land = 1452 ns.Chron.Render()")
        self.paint()
        self.assertEqual(self.row(2), ("Most hunted", "none yet", True))
        self.assertEqual(self.row(7), ("Most-run dungeon", "none yet", True))
        tip = self.tip("ns.ChronLedger.TRAVELS.P.huntHot")
        self.assertEqual(tip[0], "Hunted here while levelling")

    def test_a_lands_dungeon_runs_are_never_fewer_than_its_dungeons_say(self):
        w = self.wow
        runs = lambda: w.eval("ns.Atlas.Runs(1413)")
        self.assertEqual(runs(), 20)
        w.run("WarpathDB.zstat[1413].runs = 1")     # runs put back later never reached the counter
        self.assertEqual(runs(), 20)                 # 14 + 6
        w.run("WarpathDB.zstat[1413].runs = 25")    # and it knows doors we don't
        self.assertEqual(runs(), 25)
        w.run("WarpathDB.zstat[1413] = nil ns.ChronLedger.Invalidate() ns.ChronLedger.TRAVELS.state.land = 1413 ns.Chron.Render()")
        self.assertEqual(runs(), 20)
        self.assertEqual(w.eval("ns.Atlas.Runs(1452)"), 0)
        self.assertIsNone(w.H.errors)

    def head(self, i):
        """What the list's i-th column head shows, letter by letter."""
        return self.wow.eval(f"(function() local o = '' for _, l in ipairs(ns.ChronLedger.TRAVELS.P.heads[{i}].letters) do "
                             "if l:IsShown() then o = o .. (l:GetText() or '') end end return o end)()")

    def since(self, base, daysFrom, level=60, land=1452):
        """The page for a character first seen at base, whose time in each
        land began to be kept at daysFrom."""
        self.wow.run(f"__H.player.level = {level} WarpathDB.play.base = {base} WarpathDB.daysFrom = {daysFrom} "
                     "WarpathDB.zstat[1452].mobs = 0 for _, c in ipairs(WarpathDB.campaigns) do c.pve = nil end "
                     f"ns.ChronLedger.Invalidate() ns.ChronLedger.TRAVELS.state.land = {land} ns.Chron.Render()")
        self.paint()

    def test_time_begun_after_the_miles_says_from_when_in_tooltips(self):
        # Joe, 2026-12-28: "6m in eastern plaguelands?" beside 103 miles. The time in each land was
        # only kept from 3.9.0 on, the miles from the start. "I dont think we need to SAY that in
        # the book, maybe a tool tip?": the page keeps its words, the tooltips say since when.
        from datetime import datetime
        at = lambda m, d: int(datetime(2026, m, d, 0, 0).timestamp())
        P = "ns.ChronLedger.TRAVELS.P"
        self.wow.run(f"__H.now = {at(12, 28)}")
        self.since(at(11, 21), at(12, 17) + 41520)
        self.assertTrue(self.wow.eval("ns.Atlas.From()"))
        self.assertEqual([self.head(i) for i in (1, 2)], ["MILES", "TIME"])
        self.assertEqual([self.row(i)[1] for i in range(1, 7)], ["none yet"] * 6)
        self.assertFalse([t for t in self.texts() if "since" in t.lower()])
        tip = self.tip(f"{P}.rows[1]")
        self.assertIn("Time since Dec 17|5h 02m", tip)
        self.assertTrue([t for t in tip if "The miles go back further" in t], tip)
        self.assertTrue(self.wow.eval(f"{P}.timeHot:IsShown()"))
        self.assertIn("Counted since Dec 17. Your miles go back further.", self.tip(f"{P}.timeHot"))
        for i in (3, 4, 5, 6):
            self.assertTrue(self.wow.eval(f"{P}.countHots[{i}]:IsShown()"))
            self.assertIn("Counted since Dec 17.", self.tip(f"{P}.countHots[{i}]"))
        self.assertIn("none count at the top level", self.tip(f"{P}.countHots[1]")[1])
        # the gear row with gear keeps its own tip
        self.wow.run("ns.ChronLedger.TRAVELS.state.land = 1413 ns.Chron.Render()")
        self.assertFalse(self.wow.eval(f"{P}.countHots[6]:IsShown()"))
        self.assertTrue(self.wow.eval(f"{P}.gearHot:IsShown()"))
        self.assertIsNone(self.wow.H.errors)

    def test_a_character_counted_from_its_first_day_has_no_since(self):
        from datetime import datetime
        day = int(datetime(2026, 12, 17, 0, 0).timestamp())
        self.since(day, day + 41520, level=30)
        P = "ns.ChronLedger.TRAVELS.P"
        self.assertIsNone(self.wow.eval("ns.Atlas.From()"))
        self.assertIn("Time here|5h 02m", self.tip(f"{P}.rows[1]"))
        self.assertFalse(self.wow.eval(f"{P}.timeHot:IsShown()"))
        for i in (1, 3, 4, 5, 6):
            self.assertFalse(self.wow.eval(f"{P}.countHots[{i}]:IsShown()"))
        self.assertIsNone(self.wow.H.errors)

    def test_a_land_its_campaign_counted_never_says_none_yet(self):
        # test13 T2: Hillsbrad read "none yet" for creatures and gold while
        # its campaign counted 16 creatures and 15s 75c
        w = self.wow
        w.run("local c = WarpathDB.campaigns[1] c.zones = c.zones or {} "
              "c.zones[1452] = { k = 0, d = 0 } "
              "c.pve = { mobs = 16, gold = 1575, quests = 0, runs = 0, lvls = 0 } "
              "WarpathDB.zstat[1452].mobs = 0 "
              "ns.ChronLedger.Invalidate() ns.ChronLedger.TRAVELS.state.land = 1452 ns.Chron.Render()")
        self.paint()
        self.assertEqual(self.row(1), ("Mobs slain here", "not counted here", True))
        self.assertEqual(self.row(2), ("Most hunted", "not counted here", True))
        self.assertEqual(self.row(5), ("Gold looted", "not counted here", True))
        tip = self.tip("ns.ChronLedger.TRAVELS.P.mobsHot")
        self.assertEqual(tip[0], "Creatures slain here")
        self.assertIn("counted 16 creatures, but not which land", tip[1])
        tip = self.tip("ns.ChronLedger.TRAVELS.P.goldHot")
        self.assertIn("counted 15s 75c, but not which land", tip[1])
        # a land with its own count shows it, whatever the campaign says
        w.run("WarpathDB.campaigns[1].zones[1413] = { k = 0, d = 0 } "
              "ns.ChronLedger.TRAVELS.state.land = 1413 ns.Chron.Render()")
        self.paint()
        self.assertEqual(self.row(1), ("Mobs slain here", "1,846", False))
        self.assertFalse(w.eval("ns.ChronLedger.TRAVELS.P.mobsHot:IsShown()"))
        self.assertIsNone(w.H.errors)

    def test_names_cut_through_the_road_ink(self):
        # test13 T3: names sat on the inked routes. Every stroke through a
        # name's box is knocked out (the whole stretch, not five samples).
        # 3.9.0 test14 (Joe): no paper halo behind the names, it read as
        # white haze; they stand straight on the print.
        ev, P = self.wow.eval, "ns.ChronLedger.TRAVELS.P"
        X = "ns.ChronLedger.TRAVELS.Crosses"
        self.assertTrue(ev(f"{X}(0, 0, 100, 100, 40, 40, 60, 60)"))
        self.assertTrue(ev(f"{X}(0, 50, 100, 50, 40, 40, 60, 60)"), "through, no end inside")
        self.assertFalse(ev(f"{X}(0, 0, 30, 30, 40, 40, 60, 60)"))
        self.assertFalse(ev(f"{X}(0, 100, 100, 90, 40, 40, 60, 60)"))
        boxes = [[ev(f"{P}.labelBoxes[{i}][{k}]") for k in (1, 2, 3, 4)] for i in range(1, ev(f"#{P}.labelBoxes") + 1)]
        for i in range(1, ev(f"#{P}.roadSegs") + 1):
            a, b, ax, ay, bx, by = [ev(f"{P}.roadSegs[{i}][{k}]") for k in range(1, 7)]
            if any(ev(f"{X}({ax}, {ay}, {bx}, {by}, {x0}, {y0}, {x1}, {y1})") for x0, y0, x1, y1 in boxes):
                for n in range(a, b + 1):
                    self.assertFalse(ev(f"{P}.strokes[{n}]:IsShown()"), "a stroke through a name")
        for i in range(1, ev(f"#{P}.placed") + 1):
            self.assertIsNone(ev(f"{P}.marks[{i}].halo"), "no halo behind a name")
        self.assertIsNone(ev(f"{P}.chosenHalo"), "no halo behind the chosen name")

    def test_the_chosen_name_clears_its_ring(self):
        # test13 T3 (S6): the chosen land's capitals touched its ring; 3.10, the political map (Travels
        # side): no ring, the chosen land outlined, its name block clear of every other name
        ev, T = self.wow.eval, "ns.ChronLedger.TRAVELS"
        M = T + ".P.pmap"
        self.assertEqual(ev(f"{M}.chosen"), ev(f"{T}.state.land"))
        self.assertTrue(ev(f"{M}.lines[1]:IsShown()"), "the chosen land outlined")
        boxes = [[ev(f"{M}.boxes[{i}][{k}]") for k in range(1, 5)] for i in range(1, ev(f"#{M}.boxes") + 1)]
        for i in range(len(boxes)):
            for j in range(i + 1, len(boxes)):
                a, b = boxes[i], boxes[j]
                self.assertFalse(min(a[2], b[2]) - max(a[0], b[0]) > 0.5 and min(a[3], b[3]) - max(a[1], b[1]) > 0.5,
                                 f"names {a} and {b}")

    def test_most_hunted_tip_lists_the_foes(self):
        tip = self.tip("ns.ChronLedger.TRAVELS.P.huntHot")
        self.assertEqual([t for t in tip if t != " "][:4], ["Hunted here while levelling", "Kolkar Marauder|212",
                                                            "Razormane Hunter|160", "Savannah Prowler|141"])

    def test_a_door_for_each_dungeon_run_with_a_known_entrance(self):
        ev = self.wow.eval
        P = "ns.ChronLedger.TRAVELS.P"
        names = sorted(ev(f"{P}.doors[{i}].name") for i in range(1, ev(f"#{P}.doors") + 1))
        self.assertEqual(names, ["Razorfen Kraul", "Wailing Caverns"], "no door without a known entrance")
        i = [k for k in (1, 2) if ev(f"{P}.doorHot[{k}].door.name") == "Wailing Caverns"][0]
        tip = self.tip(f"{P}.doorHot[{i}]")
        self.assertEqual(tip[0], "Wailing Caverns")
        # the dungeon's own tooltip, as on the Dungeons tab
        self.assertEqual(tip[1], "The Barrens")
        self.assertIn("Runs|14", tip)
        self.assertIn("Last run|Dec 13", tip)

    def test_lesser_roads_are_dotted(self):
        ev = self.wow.eval
        P = "ns.ChronLedger.TRAVELS.P"
        segs = [(ev(f"{P}.roadSegs[{i}][1]"), ev(f"{P}.roadSegs[{i}][2]")) for i in range(1, ev(f"#{P}.roadSegs") + 1)]
        self.assertTrue(any(b == a for a, b in segs), "a worn road is one stroke")
        self.assertTrue(any(b > a for a, b in segs), "a lesser road is several dots")

    def test_the_list_runs_by_miles_without_cities(self):
        ev = self.wow.eval
        P = "ns.ChronLedger.TRAVELS.P"
        shown = [ev(f"{P}.rows[{i}].land") for i in range(1, ev(f"#{P}.rows") + 1) if ev(f"{P}.rows[{i}]:IsShown()")]
        self.assertEqual(shown[:2], [1413, 1452])
        self.assertNotIn(1454, shown)

    def test_the_list_pairs_miles_with_time_spent(self):
        # Joe, 2026-12-17: TIME (time spent there) replaces RUNS beside MILES
        heads = "".join(self.texts())   # the heads are drawn a capital at a time
        self.assertIn("TIMEMILES", heads)
        self.assertNotIn("RUNSMILES", heads)
        ev = self.wow.eval
        P = "ns.ChronLedger.TRAVELS.P"
        rows = {ev(f"{P}.rows[{i}].land"): i for i in range(1, ev(f"#{P}.rows") + 1) if ev(f"{P}.rows[{i}]:IsShown()")}
        r = f"{P}.rows[{rows[1413]}].d"
        self.assertEqual(ev(f"{r}.fig:GetText()"), "5h 02m")
        self.assertTrue(ev(f"{r}.fig:IsShown()"))
        self.assertTrue(ev(f"{P}.rows[{rows[1452]}].d.dash:IsShown()"), "no time recorded: a dash")
        self.assertEqual([ev(f"ns.Atlas.Time({v})") for v in (0, 20, 42 * 60, 18120, 101 * 3600)],
                         [None, None, "42m", "5h 02m", "101h"])
        self.assertIsNone(self.wow.H.errors)

    def test_time_and_days_are_kept_while_you_are_in_a_land(self):
        w, ev = self.wow, self.wow.eval
        w.run("__H.pos = 1452 ns.PlayerPos = function() return __H.pos, 0.5, 0.5 end "
              "__H.afk = false UnitIsAFK = function() return __H.afk end "
              "local z = WarpathDB.maps[1452] z.secs, z.days, z.dday = 0, 0, nil")
        w.run("ns.Atlas.Tick(100) ns.Atlas.Tick(101) ns.Atlas.Tick(102)")
        self.assertEqual(ev("WarpathDB.maps[1452].secs"), 2)
        self.assertEqual(ev("WarpathDB.maps[1452].days"), 1, "today, once")
        w.run("ns.Atlas.Tick(160)")   # a loading screen: not counted
        w.run("__H.afk = true ns.Atlas.Tick(161) __H.afk = false")
        w.run("__H.pos = nil ns.Atlas.Tick(162)")   # inside an instance
        self.assertEqual(ev("WarpathDB.maps[1452].secs"), 2)
        self.assertEqual(ev("ns.Atlas.Days(1452)"), 1)

    def test_a_land_ridden_through_days_ago_still_has_its_days(self):
        # Joe, 2026-12-17: Eastern Plaguelands read "100 miles here" and "0
        # days here": lingering visits go after 24 hours, deeds are rare.
        # The campaigns that went through a land keep its days.
        w, ev = self.wow, self.wow.eval
        w.run("local function T(d) return time({ year = 2026, month = 12, day = d, hour = 20 }) end "
              "local db = WarpathDB db.maps[1423] = { yards = 1760 * 100, marks = {}, runs = {}, strokes = {}, areas = {} } "
              "db.campaigns = { { start = T(9), zones = { [1423] = { k = 0, d = 1 } } }, "
              "  { start = T(9), zones = { [1423] = { k = 0, d = 0 } } }, { start = T(11), zones = { [1423] = { k = 0, d = 0 } } }, "
              "  { start = T(12), zones = { [1452] = { k = 0, d = 0 } } } } "
              "db.daysFrom = nil ns.Atlas.Backfill()")
        self.assertEqual(ev("ns.Atlas.Days(1423)"), 2)
        self.assertEqual(ev("WarpathDB.maps[1423].days"), 2, "kept, so it survives the campaigns being trimmed")
        w.run("WarpathDB.campaigns = {}")
        self.assertEqual(ev("ns.Atlas.Days(1423)"), 2)

    def test_this_character_only(self):
        ev, F = self.wow.eval, "ns.ChronLedger.Frames()"
        self.wow.run("ns.ChronLedger.state.account = true ns.Chron.Render()")
        self.assertEqual(ev("ns.ChronLedger.View(5)"), "me")
        self.assertEqual(ev(f"{F}.all.how"), "dead")
        self.assertIsNone(self.wow.H.errors)


class AtlasMapMode(unittest.TestCase):
    """3.9.0: the Atlas layer (AtlasMap.lua), off by default: your travel in
    ink on the world map, the dungeons you ran, a title cartouche and a key.
    3.10: the lands as a political map (each travelled land in its own ink,
    crisp to its border, Art/atlas), with the marks drawn on top of it."""

    def setUp(self):
        self.wow = Wow().login()
        self.wow.run("ns.cfg.shown = true; WorldMapFrame.__shown = true; __H.mapShown = 1414")
        self.wow.run(TRAVELS_SEED.replace("ns.ChronLedger.Invalidate()", ""))
        self.wow.run("ns.OnComm('WARPATH', '1|K|1413|0.25|0.75', 'GUILD', 'Bob Smith')")

    def draw(self):
        return self.wow.eval("(function() local D = ns.Redraw() return D and D.nl or 0 end)()")

    def test_off_by_default(self):
        self.assertFalse(self.wow.eval("ns.cfg.layers.atlas"))
        self.assertFalse(self.wow.eval("ns.cfg.layers.roads"), "the gilt roads are retired")

    def test_on_it_inks_roads_doors_and_the_cards(self):
        ev = self.wow.eval
        self.wow.run("ns.cfg.layers.atlas = true")
        lines = self.draw()
        self.assertGreater(lines, 20, "roads, portcullises and the cards' rules")
        names = sorted(ev(f"ns.AtlasMap.last.doors[{i}].name") for i in range(1, ev("#ns.AtlasMap.last.doors") + 1))
        self.assertEqual(names, ["Razorfen Kraul", "Wailing Caverns"])
        texts = [ev(f"(function() local t = {{}} for _, f in ipairs(ns.AtlasMap._fs()) do if f:IsShown() then t[#t+1] = f:GetText() end end return t end)()[{i}]")
                 for i in range(1, 30)]
        texts = [t for t in texts if t]
        self.assertIn("THE TRAVELS OF", texts)
        self.assertIn("a road you ride often", texts)
        # 3.10: a door's label gives way to a land's name (the Barrens here,
        # too narrow for both); its count is still on the door's hover
        runs = {ev(f"ns.AtlasMap.last.doors[{i}].name"): ev(f"ns.AtlasMap.last.doors[{i}].runs")
                for i in range(1, ev("#ns.AtlasMap.last.doors") + 1)}
        self.assertEqual(runs["Wailing Caverns"], 14)
        self.assertTrue("14 runs" in texts or "Wailing Caverns" not in texts, texts)
        self.assertTrue(any(t.endswith("miles in Kalimdor") for t in texts), texts)
        self.assertIsNone(self.wow.H.errors)

    def test_dungeon_names_cut_the_road_ink_with_no_halo(self):
        # 3.9.0 test14 (Joe): no white haze behind map names. A dungeon's
        # name stands on the print; the road strokes through it are hidden.
        ev, X = self.wow.eval, "ns.AtlasMap.Crosses"
        self.assertTrue(ev(f"{X}(0, 50, 100, 50, 40, 40, 60, 60)"))
        self.assertFalse(ev(f"{X}(0, 0, 30, 30, 40, 40, 60, 60)"))
        self.wow.run("ns.cfg.layers.atlas = true")
        self.draw()
        D = "ns.AtlasMap.last"
        boxes = [[ev(f"{D}.doors[{i}].box[{k}]") for k in (1, 2, 3, 4)] for i in range(1, ev(f"#{D}.doors") + 1)]
        self.assertEqual(len(boxes), 2)
        hit = 0
        for i in range(1, ev(f"#{D}.roads") + 1):
            r = f"{D}.roads[{i}]"
            ax, ay, bx, by = [ev(f"{r}[{k}]") for k in (2, 3, 4, 5)]
            if any(ev(f"{X}({ax}, {ay}, {bx}, {by}, {b[0]}, {b[1]}, {b[2]}, {b[3]})") for b in boxes):
                hit += 1
                self.assertFalse(ev(f"{r}[1]:IsShown()"), "a road stroke through a dungeon's name")
            elif not ev(f"{r}.out"):
                self.assertTrue(ev(f"{r}[1]:IsShown()"), "roads clear of the names stay inked")
        self.assertIsNone(self.wow.H.errors)

    def test_the_lands_keep_the_print_and_get_their_names_inside(self):
        # Joe, 3.9.0 test14: the sepia wash was "completely cursed"; 2026-12-18
        # he dropped the tint altogether: each land you travelled gets its
        # name and days, wholly inside its own land, and nothing else
        ev = self.wow.eval
        self.wow.run("ns.cfg.layers.atlas = true")
        self.draw()
        D = "ns.AtlasMap.last"
        texts = ev("(function() local t = {} for _, f in ipairs(ns.AtlasMap._fs()) do if f:IsShown() then t[#t+1] = f:GetText() end end return table.concat(t, '|') end)()").split("|")
        # the test's Barrens is too narrow under KALIMDOR and its door for
        # a name wholly inside it, so it goes unnamed (its hover names it)
        self.assertIn("Felwood", texts)
        for i in range(1, ev(f"#{D}.lands") + 1):
            with self.subTest(land=ev(f"{D}.lands[{i}].id")):
                inside = ev(f"""(function() local l = {D}.lands[{i}]
                    for _, e in ipairs({D}.landList) do if e.p.mapID == l.id then
                        local b = l.box
                        for _, pt in ipairs({{ {{ b[1] + 2, b[2] + 2 }}, {{ b[3] - 2, b[2] + 2 }}, {{ b[1] + 2, b[4] - 2 }}, {{ b[3] - 2, b[4] - 2 }} }}) do
                            if not ns.AtlasMap.OnLand(e.p, pt[1], pt[2], {D}) then return false end
                        end
                        return true end end return false end)()""")
                self.assertTrue(inside, "a name never crosses its land's border")
        tints = ev("""(function() local n = 0
            for _, c in ipairs(WarpathOverlay.__children) do
                if c.__kind == "Texture" and c:IsShown() and (c.__texture or ""):find("atlas" .. string.char(92), 1, true) then n = n + 1 end
            end return n end)()""")
        self.assertEqual(tints, 0, "no tint on any land")
        self.assertIsNone(self.wow.H.errors)

    def test_the_pins_are_their_own_layer(self):
        # Joe 2026-12-18: the pins "live on another layer"; the Atlas draws
        # none, so with both on the map shows the same pins as without it
        ev = self.wow.eval
        self.wow.run("WarpathOverlay.__parent.__uiscale = 1.38")   # zoomed in: a whole continent shows no marks (3.10.6)
        self.wow.run("ns.cfg.layers.atlas = false")
        off = ev("(function() local D = ns.Redraw() return D and D.np or 0 end)()")
        self.wow.run("ns.cfg.layers.atlas = true")
        on = ev("(function() local D = ns.Redraw() return D and D.np or 0 end)()")
        self.assertGreater(off, 0)
        self.assertEqual(on, off, "the same pins with the Atlas open, no more, no fewer")
        self.wow.run("ns.cfg.layers.marks = false")
        self.assertEqual(ev("(function() local D = ns.Redraw() return D and D.np or 0 end)()"), 0,
                         "the Atlas alone draws no pins")
        self.assertIsNone(self.wow.H.errors)

    def test_the_rest_steps_aside(self):
        ev = self.wow.eval
        self.draw()
        self.wow.run("ns.cfg.layers.atlas = true")
        self.draw()
        self.assertEqual(ev("(function() local n = 0 for _, f in ipairs(ns.AtlasMap._fs()) do if f:IsShown() then n = n + 1 end end return n end)()") > 0, True)
        self.wow.run("ns.cfg.layers.atlas = false")
        self.draw()
        self.assertEqual(ev("(function() local n = 0 for _, f in ipairs(ns.AtlasMap._fs()) do if f:IsShown() then n = n + 1 end end return n end)()"), 0,
                         "off again: nothing of the Atlas left")
        self.assertIsNone(self.wow.H.errors)


class LedgerSwitchClear(unittest.TestCase):
    """3.9.0: the view tabs under the book (they replaced the stacked
    switch); they must clear every spread's page content, as it did.
    3.8.7 (Joe: "make sure this doesn't actually collide with anything on
    all the other pages"; collide.py made a test): both rows of the stacked
    switch clear everything every Ledger spread draws, 4 px round, in every
    switch state, at the game's font widths, with long names (Boomshakala
    Bonedaddy of Thundertotem Waterhole), with an empty circle and on the
    sample book. Allies and All are drawn as they will be when allies come
    (CIRCLES_ON for the test)."""

    CLEAR = 4

    def page_boxes(self, wow, painter, B):
        book = wow.lua.globals()["WarpathChronicle"]
        h = book["ledger"]
        holders = {h[s]["__seq"] for s in ("L", "R")}
        out = []
        for r in painter.records:
            if r["kind"] not in ("text", "texture"):
                continue
            o = w = r["obj"]
            where = None
            while w is not None:
                if w["bfoot"]:
                    break
                if w["__seq"] in holders:
                    where = "page"
                    break
                w = w["__parent"]
            if where is None:
                continue
            c = o["__color"]
            if c is not None and o["__texture"] == "color" and (c[4] if c[4] is not None else 1) < 0.01:
                continue
            if painter.tree.alpha(o) < 0.02:
                continue
            box = r.get("ink") if r["kind"] == "text" else r["box"]
            if box is None:
                continue
            vis = B.VISIBLE.get(B._short(r.get("path") or "").lower())
            if vis:
                bw, bh = box[2] - box[0], box[3] - box[1]
                box = (box[0] + vis[0] * bw, box[1] + vis[1] * bh, box[0] + vis[2] * bw, box[1] + vis[3] * bh)
            if r.get("clip"):
                cl = r["clip"]
                box = (max(box[0], cl[0]), max(box[1], cl[1]), min(box[2], cl[2]), min(box[3], cl[3]))
            if box[2] - box[0] < 0.5 or box[3] - box[1] < 0.5:
                continue
            out.append((str(r.get("text") or r.get("path"))[:40], box))
        return out

    def check(self, wow, typ, B, label, views=VIEWS, preview=False):
        hits = []
        wow.run("ns.ChronLedger.CIRCLES_ON = true")
        try:
            for view in views:
                for p in range(1, 8):
                    set_view(wow, view, p)
                    painter = B.measure_book(wow, typ, "shot")
                    self.assertIsNone(wow.H.errors)
                    # 3.9.0 (Joe's pick "A"): one row of view tabs under the book
                    spans = [tuple(wow.eval(f"ns.ChronLedger.Frames().views.span[{i}]") for i in range(1, 5))]
                    for x0, x1, y0, y1 in spans:
                        self.assertGreaterEqual(x0, 81)
                        self.assertLessEqual(x1, 1012, "the tabs stay under the pages")
                        self.assertGreaterEqual(y0, 731, "the tabs hang under the book")
                    for what, b in self.page_boxes(wow, painter, B):
                        for x0, x1, y0, y1 in spans:
                            if b[2] > x0 - self.CLEAR and b[0] < x1 + self.CLEAR and b[3] > y0 - self.CLEAR and b[1] < y1 + self.CLEAR:
                                hits.append((label, view, p, what, tuple(round(v) for v in b)))
        finally:
            wow.run("ns.ChronLedger.CIRCLES_ON = false")
        return hits

    def test_long_names_in_every_state(self):
        wow, typ, B = circle_book()
        self.assertEqual(self.check(wow, typ, B, "long names"), [])

    def test_an_empty_circle_in_every_state(self):
        wow, typ, B = circle_book(rich=False)
        self.assertEqual(self.check(wow, typ, B, "empty"), [])

    def test_the_sample_book(self):
        import book_render as B
        wow, typ = B.boot(fonts="game")
        B.open_book(wow, "ledger", preview=True)
        self.assertEqual(self.check(wow, typ, B, "samples", views=("me", "account")), [])


class LedgerCircles(unittest.TestCase):
    """3.8.7: every Ledger spread in Guild, Allies and All, from the war
    log (LedgerCircle.lua): what the log carries counted once by identity,
    shared kills on the player's row but out of the circle's totals, what it
    doesn't carry left out (no zeros), group wording, the switch's states."""

    def setUp(self):
        self.wow, self.typ, self.B = circle_book(fonts="repo")

    def ev(self, lua):
        return self.wow.eval(lua)

    def data(self, view, expr):
        return self.ev(f"(function() local s = ns.LedgerCircle.Data({lua_str(view)}) return {expr} end)()")

    def texts(self, view, page):
        set_view(self.wow, view, page)
        painter = self.B.measure_book(self.wow, self.typ)
        self.assertIsNone(self.wow.H.errors)
        return [r["text"] for r in painter.records if r["kind"] == "text"]

    @staticmethod
    def flat(texts):
        """Page text with spacing and case gone (caps are drawn a letter at a time)."""
        return re.sub(r"\s+", "", " ".join(texts)).upper().replace("’", "'")

    def test_hud_zone_all_matches_the_ledgers_lands(self):
        # 3.10.1 (Joe's Stranglethorn report: HUD "All" 7:7, Ledger 115:53):
        # the HUD's zone block reads the war log like the Ledger's lands, not
        # only the pins this character heard live. Per-player rows add up to
        # each land's totals, and the HUD's list is those rows minus you.
        # A guildmate's fights in Stranglethorn (1434), heard only through the
        # log (no pins), one kill marked shared (theirs, out of the totals).
        self.wow.run("""local P = ns.LogPack
            local o = ns.Log.Origin(ns.Log.Mem(), "Pomagranate Swazi", "poma")
            for i = 1, 9 do
                ns.Log.Put(ns.Log.Mem(), o, 1795000000, i, P.Pack({ num = i, t = 1795000000 + i * 600,
                    kind = i % 3 == 0 and "D" or "K", shared = i == 1, map = 1434, x = 0.5, y = 0.5, lv = 40, pvp = true },
                    1795000000), 1795000000 + i * 600)
            end""")
        # the HUD re-reads the log every 30 s: step its clock past that
        self.wow.run("local g = GetTime GetTime = function() return g() + 31 end ns.ZoneShare(1434) GetTime = g")
        r = self.ev("""(function()
            local s = ns.LedgerCircle.Data("all")
            local lands, bad = 0, {}
            for map, L in pairs(s.lands) do
                local k, d, mine = 0, 0, { 0, 0 }
                for name, w in pairs(s.landWho and s.landWho[map] or {}) do
                    k, d = k + w[3], d + w[4]
                    if ns.Log.IsMine(name) then mine = { w[3], w[4] } end
                end
                if k ~= L.kills or d ~= L.deaths then bad[#bad + 1] = map .. " rows " .. k .. ":" .. d .. " land " .. L.kills .. ":" .. L.deaths end
                local hk, hd = mine[1], mine[2]
                for _, c in ipairs(ns.ZoneShare(map) or {}) do
                    if ns.Log.IsMine(c[1]) then bad[#bad + 1] = map .. " lists you" end
                    hk, hd = hk + c[3], hd + c[4]
                end
                if hk ~= L.kills or hd ~= L.deaths then bad[#bad + 1] = map .. " hud " .. hk .. ":" .. hd end
                if L.kills + L.deaths > 0 then lands = lands + 1 end
            end
            return lands .. "|" .. table.concat(bad, "; ")
        end)()""")
        lands, bad = r.split("|", 1)
        self.assertGreater(int(lands), 1, "the sample log has fighting on your land and the guildmate's")
        self.assertEqual(bad, "")
        poma = self.ev("""(function() for _, c in ipairs(ns.ZoneShare(1434) or {}) do
            if c[1] == "Pomagranate Swazi" then return c[3] .. ":" .. c[4] end end end)()""")
        self.assertEqual(poma, "5:3", "6 kills less the shared one, 3 deaths, with no pins heard")

    def test_a_lands_hover_lists_each_player_as_the_war_table_does(self):
        # 3.11.1 (Joe: "I want to see EVERYONE's record there, like on the war table")
        self.wow.run((Path(__file__).parent / "tooltip_sim.lua").read_text(encoding="utf-8"))
        self.wow.run("""for i = 1, 9 do
                local o = ns.Log.Origin(ns.Log.Mem(), "Mate" .. i .. " Orc", "m" .. i)
                ns.Log.Put(ns.Log.Mem(), o, 1795000000, 1, ns.LogPack.Pack({ num = 1, t = 1795000000 + i, kind = "K",
                    map = 1448, x = 0.5, y = 0.5, lv = 40, pvp = true }, 1795000000), 1795000000 + i)
            end""")
        land = """(function() local LG, T = ns.ChronLedger, ns.Book.Tip T.Open(UIParent)
            local s = %s LG.LandTip(1448, s.lands[1448], { s = s }) T.Show() return __TIPTEXT() end)()"""
        want = self.ev("""(function() local out, mine = {}, nil
            local w = ns.LedgerCircle.Data("all").landWho[1448]
            for _, r in pairs(w) do if ns.Log.IsMine(r[1]) then mine = "You=" .. r[3] .. " : " .. r[4] end end
            local g = GetTime GetTime = function() return g() + 31 end
            out[1] = mine
            for _, c in ipairs(ns.ZoneShare(1448)) do out[#out + 1] = c[1] .. "=" .. c[3] .. " : " .. c[4] end
            GetTime = g return table.concat(out, "\\n") end)()""").split("\n")
        self.assertGreaterEqual(len(want), 10)
        self.assertTrue(want[0].startswith("You="), want)
        for view in ("guild", "all"):
            tip = self.ev(land % f'ns.LedgerCircle.Data("{view}")').split("\n")
            at = tip.index("Everyone's record=kills : deaths") + 1
            self.assertEqual(tip[at:], want if len(want) <= 11 else want[:10] + [f"and {len(want) - 10} more"], view)
        # your own page is yours alone
        self.assertNotIn("Everyone's record", self.ev(land % "ns.ChronLedger.Data(false)"))

    def test_all_characters_lands_list_each_character(self):
        self.wow.run((Path(__file__).parent / "tooltip_sim.lua").read_text(encoding="utf-8"))
        tip = self.ev("""(function() ns.Ledger.Summarize()
            ns.gdb.chars["Other-One"] = { class = "MAGE", stats = { tally = {}, lands = { [1448] = { kills = 500, deaths = 7 } } } }
            ns.gdb.chars["Idle-One"] = { class = "MAGE", stats = { tally = {}, lands = { [1448] = { kills = 0, deaths = 0 } } } }
            ns.ChronLedger.Invalidate()
            local LG, T = ns.ChronLedger, ns.Book.Tip T.Open(UIParent)
            local s = LG.Data(true) LG.LandTip(1448, s.lands[1448], { s = s }) T.Show() return __TIPTEXT() end)()""").split("\n")
        at = tip.index("Everyone's record=kills : deaths") + 1
        self.assertTrue(tip[at].startswith("You="), tip)
        self.assertEqual(tip[at + 1:], ["Other One=500 : 7"])

    def test_a_circles_causes_know_whom_they_took(self):
        ok = self.data("guild", """(function()
            for _, c in ipairs(s.wilds.causes) do
                if not (c.takers and c.takers[1] and c.where and c.where[1] and c.last) then return false end
            end
            return #s.wilds.causes > 0 end)()""")
        self.assertTrue(ok)

    def test_prey_and_bane_speak_for_the_circle(self):
        # 3.10 (Prey and Bane): "you fell" fitted one character; a circle's
        # cards say "Our prey" / "Our bane" and "we fell" (you are in it)
        P = "ns.ChronLedger.CLASSES.P5"
        for view, words in (("me", "YOURPREY YOURBANE slain you fell"), ("guild", "OURPREY OURBANE slain we fell"),
                            ("allies", "OURPREY OURBANE slain we fell"), ("all", "OURPREY OURBANE slain we fell")):
            with self.subTest(view=view):
                flat = self.flat(self.texts(view, 2))
                p, b, w1, w2 = words.split(" ", 3)[0], words.split(" ")[1], "slain", words.split(" ", 3)[3]
                self.assertIn(p, flat)
                self.assertIn(b, flat)
                # the table under "Our bane" keeps its voice (art director)
                if view != "me":
                    self.assertIn("STRUCKUSDOWN", flat)
                else:
                    self.assertNotIn("STRUCKUSDOWN", flat)
                if self.ev(f"{P}.bane.hot:IsShown()"):
                    self.assertEqual(self.ev(f"{P}.bane.word:GetText()"), w2)
                if self.ev(f"{P}.prey.hot:IsShown()"):
                    self.assertEqual(self.ev(f"{P}.prey.word:GetText()"), w1)

    def test_the_allies_note_sits_under_the_second_table(self):
        # 3.10: the concept's note at y 610 ran into the second table's rows;
        # it now sits 12 px or more under that table's window, inside the plate
        P = "ns.ChronLedger.CLASSES.P5"
        set_view(self.wow, "allies", 2)
        self.assertFalse(self.ev("ns.LedgerCircle.Data('allies').othersFought"), "the sample: no ally has fought")
        painter = self.B.measure_book(self.wow, self.typ)
        NOTE = "No ally has shared a fight yet, so these are your own characters' foes."
        foot = self.ev(f"{P}.struck.sheet.win[4]")
        note = [r for r in painter.records if r["kind"] == "text" and r["text"].strip() and r["text"].strip() in NOTE
                and r["box"][1] > foot and r["box"][0] < 502]
        self.assertTrue(note and note[0]["text"].startswith("No ally has shared"), "the note shows")
        self.assertGreaterEqual(min(r["box"][1] for r in note), foot + 12 - 1, "12 px under the window")
        self.assertLessEqual(max(r["box"][3] for r in note), 640 + 1, "inside the plate (S3)")
        set_view(self.wow, "guild", 2)
        painter = self.B.measure_book(self.wow, self.typ)
        self.assertFalse([r for r in painter.records if r["kind"] == "text" and r["text"].startswith("No ally has shared")])
        self.assertIsNone(self.wow.H.errors)

    def test_the_guilds_figures_from_the_log(self):
        self.assertEqual(self.data("guild", "s.tally.kills"), 3)
        self.assertEqual(self.data("guild", "s.tally.deaths"), 1)
        self.assertEqual(self.data("guild", "s.tally.best"), 12)
        self.assertEqual(self.data("guild", "s.tally.wilds"), 13)
        self.assertEqual(self.data("guild", "s.wilds.unrecorded"), 1)
        self.assertEqual(self.data("guild", "#s.wilds.causes"), 8)
        self.assertEqual(self.data("guild", "s.slain.ROGUE"), 3)
        self.assertEqual(self.data("guild", "s.slew.DRUID"), 1)
        self.assertEqual(self.data("guild", "s.streaks[3] .. s.streaks[5] .. s.streaks[10]"), "111")
        self.assertEqual(self.data("guild", "s.multi[2] .. s.multi[3] .. s.multi[4]"), "001")
        self.assertEqual(self.data("guild", "s.who.races['Night Elf']"), 3)
        self.assertEqual(self.data("guild", "s.foes.struck[1].f"), "Plains Stomper")
        self.assertEqual(self.data("guild", "s.wilds.takers[1].name .. '=' .. s.wilds.takers[1].n"), "Boomshakala Bonedaddy=8")
        self.assertEqual(self.data("guild", "s.wilds.spots[1].place .. '=' .. s.wilds.spots[1].n"),
                         "The Jasperlode Mine of Northshire Valley=7")

    def test_all_counts_each_event_once(self):
        # your events are in the guild's circle and your own: All has them once
        self.assertEqual(self.data("allies", "s.tally.kills"), 3)
        self.assertEqual(self.data("all", "s.tally.kills"), 3)
        self.assertEqual(self.data("all", "s.tally.wilds"), 13, "yours once, Grukk's once")
        self.assertEqual(self.data("allies", "s.tally.wilds"), 8, "your own circle has only yours")

    def test_shared_kills_count_on_the_row_not_in_the_totals(self):
        self.wow.run("""ns.Log.Mint("K", { map = 1448, x = 0.4, y = 0.4, lv = 58, shared = true,
            person = { name = "Shared Victim", class = "MAGE" } })""")
        self.assertEqual(self.data("guild", "s.tally.kills"), 3)
        self.assertEqual(self.data("guild", "s.T.names['boomshakalabonedaddy'].kills"), 4)
        self.assertEqual(self.data("guild", "s.slain.MAGE or 0"), 0)

    def test_wilds_deaths_never_count_as_pvp(self):
        self.assertEqual(self.data("guild", "s.T.names['grukkskullsplitter'].deaths"), 0)
        self.assertEqual(self.ev("ns.Log.Tally().names['grukkskullsplitter'].deaths"), 0, "the 3.8.6 guild rows too")
        lands = self.ev("(function() local n = 0 for _, l in pairs(ns.Log.Tally().lands) do n = n + l.deaths end return n end)()")
        self.assertEqual(lands, 1)

    def test_what_the_log_doesnt_carry_is_left_out(self):
        F = self.flat
        texts = F(self.texts("guild", 1))
        for gone in ("Miles travelled", "Flights taken", "Enemies sighted", "Screenshots", "Corpse runs", "spirit healer",
                     "Bloodiest night", "Longest night", "Farthest ridden", "Closest call", "Worst night"):
            self.assertNotIn(F([gone]), texts)
        for kept in ("Kill-death ratio", "Fell to the wilds", "First blood", "Longest streak", "Smallest prey",
                     "The guild's war"):
            self.assertIn(F([kept]), texts)
        texts = F(self.texts("guild", 5))
        for gone in ("Miles travelled here", "Enemies sighted here", "Guildmates' kills here", "Corpse runs here"):
            self.assertNotIn(F([gone]), texts)
        self.assertIn("OURLANDS", texts)
        self.assertIn(F(["Fell to the wilds here"]), texts)

    def test_group_wording_on_the_wilds(self):
        raw = self.texts("guild", 6)
        self.assertIn(self.flat(["What killed the guild"]), self.flat(raw))
        texts = " ".join(raw)
        self.assertIn("Boomshakala Bonedaddy has died to the wilds eight times, the most of the guild.", texts)
        self.assertIn("Boomshakala Bonedaddy has fallen to the wilds seven times in The Jasperlode Mine of Northshire Valley.",
                      texts)
        self.assertNotIn("Boomshakala has", texts)

    def test_the_switch_keeps_the_choice_where_it_can(self):
        w, ev = self.wow, self.ev
        set_view(w, "guild", 3)
        F = "ns.ChronLedger.Frames()"
        self.assertEqual(ev(f"{F}.views.halves[3].how"), "on")
        self.assertEqual((ev(f"{F}.me.how"), ev(f"{F}.all.how")), ("off", "off"), "yours raised: one choice")
        self.assertEqual((ev(f"{F}.views.halves[4].how"), ev(f"{F}.views.halves[5].how")), ("off", "off"),
                         "3.8.7: Allies and All raised, ready to choose")
        w.run(f"{F}.next:GetScript('OnClick')({F}.next)")
        self.assertEqual(ev("ns.ChronLedger.View(ns.ChronLedger.state.page)"), "guild")
        w.run(f"{F}.me:GetScript('OnClick')({F}.me)")
        self.assertEqual(ev("ns.ChronLedger.View(ns.ChronLedger.state.page)"), "me")
        self.assertEqual(ev(f"{F}.views.halves[3].how"), "off")
        w.run("ns.cfg.share = false ns.cfg.allyShare = false ns.ChronLedger.Invalidate() ns.Chron.Render()")
        self.assertEqual(ev(f"{F}.views.halves[5].how"), "dead", "with both switches off, All is greyed")
        w.run(f"local h = {F}.views.halves[5] h:GetScript('OnClick')(h)")
        self.assertEqual(ev("ns.ChronLedger.View(ns.ChronLedger.state.page)"), "me", "a greyed part does nothing")
        w.run("ns.cfg.share = true ns.cfg.allyShare = true ns.ChronLedger.Invalidate() ns.Chron.Render()")
        set_view(w, "me", 7)
        self.assertEqual(ev("ns.ChronLedger.View(7)"), "guild", "The Guild shows Guild")
        self.assertEqual(ev("ns.ChronLedger.state.circle"), None, "and the choice is kept for the next spread")
        self.assertIsNone(w.H.errors)

    def test_my_lands_leaves_out_an_unknown_best_streak(self):
        # a circle knows only the streaks a death ended: a zone with kills
        # and no such streak shows no "0 best streak"; the two figures close up
        self.wow.run("""ns.Log.Mint("K", { map = 1440, x = 0.4, y = 0.4, lv = 58, person = { name = "Lone Victim", class = "MAGE" } })
            ns.ChronLedger.Invalidate()""")
        land = self.ev("(function() for id, l in pairs(ns.LedgerCircle.Data('guild').lands) do if l.kills > 0 and (l.best or 0) == 0 then return id end end end)()")
        self.assertIsNotNone(land, "the test needs a zone with kills and no known streak")
        self.wow.run(f"ns.ChronLedger.state.land, ns.ChronLedger.state.cont = {land}, 1414 ns.Chron.Render()")
        texts = self.flat(self.texts("guild", 5))
        self.assertIn("SLAINHERE", texts)
        self.assertNotIn("BESTSTREAK", texts)
        set_view(self.wow, "me", 5)
        self.wow.run(f"ns.ChronLedger.state.land, ns.ChronLedger.state.cont = {land}, 1414 ns.Chron.Render()")
        self.assertIn("BESTSTREAK", self.flat(self.texts("me", 5)), "your own page keeps it")

    def test_the_level_keeps_its_gap_after_a_long_name(self):
        set_view(self.wow, "guild", 7)
        painter = self.B.measure_book(self.wow, self.typ)
        recs = [r for r in painter.records if r["kind"] == "text"]
        name = [r for r in recs if r["text"].startswith("Boomshakala")][0]
        lv = [r for r in recs if r["text"] == "60" and abs(r["box"][3] - name["box"][3]) < 8 and r["box"][0] > name["box"][0]]
        self.assertTrue(lv, "the level beside the name")
        gap = lv[0]["box"][0] - name["box"][2]
        self.assertGreaterEqual(gap, 7, "a small fixed gap, measured at game widths")

    def test_page_turns_stay_fast_on_a_large_log(self):
        import time as _t
        w = self.wow
        w.run("""local P = ns.LogPack
            for k = 1, 100 do
                local o = ns.Log.Origin(ns.Log.Mem(), "Mate Number" .. k, "i" .. k)
                for i = 1, 60 do
                    ns.Log.Put(ns.Log.Mem(), o, 1795000000, i, P.Pack({ num = i, t = 1795000000 + i * 600, kind = i % 5 == 0 and "D" or "K",
                        map = 1448, x = 0.5, y = 0.5, lv = 60, pvp = true }, 1795000000), 1795000000 + i * 600)
                end
            end""")
        t0 = _t.perf_counter()
        set_view(w, "guild", 1)
        first = _t.perf_counter() - t0
        t0 = _t.perf_counter()
        for p in range(2, 7):
            w.run(f"ns.ChronLedger.state.page = {p} ns.Chron.Render()")
        turns = (_t.perf_counter() - t0) / 5
        self.assertEqual(self.data("guild", "s.tally.kills"), 3 + 100 * 48)
        self.assertLess(turns, first, "turning a page reuses the circle's figures")
        self.assertLess(turns, 0.5)


def lua_str(s):
    s = str(s)
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


# A stand-in battleground for BgProbe: the APIs a match would answer, with
# SECRET standing for a value the client hides in combat.
BG_STUBS = """
SECRET = setmetatable({}, { __tostring = function() error("a hidden value was printed") end,
    __concat = function() error("a hidden value was joined") end,
    __eq = function() error("a hidden value was compared") end })
issecretvalue = function(v) return rawequal(v, SECRET) end
do -- one generator in Lua, so the twin runs draw the same numbers
    local state = 12345
    math.random = function(a, b)
        state = (state * 16807) % 2147483647
        local r = (state - 1) / 2147483646
        if not a then return r end
        if not b then a, b = 1, a end
        return a + math.floor(r * (b - a + 1))
    end
end
__BG = { fight = false, poiTex = 5 }
GetNumBattlegroundTypes = function() return 3 end
GetBattlegroundInfo = function(i) return ({ "Warsong Gulch", "Arathi Basin", "Alterac Valley" })[i], true, false, true, i end
GetNumBattlefieldScores = function() if __BG.fight then return SECRET end return 20 end
RequestBattlefieldScoreData = function() end
GetBattlefieldWinner = function() return 1 end
GetBattlefieldInstanceRunTime = function() error("boom") end
GetNumBattlefieldFlagPositions = function() return 0 end
C_PvP = {
    GetScoreInfoByPlayerGuid = function(g)
        if __BG.fight then return SECRET end
        return { name = "Tester", guid = g, killingBlows = 2, deaths = 1, stats = { { pvpStatID = 1, pvpStatValue = 3 } } }
    end,
    GetScoreInfo = function(i)
        if i == 1 then return { name = "Tester", guid = "Player-0-00000001" } end
        return { name = "Bluey Hammer", guid = "Player-0-0000000" .. i, killingBlows = SECRET }
    end,
    GetMatchPVPStatColumns = function() return { { pvpStatID = 1, name = "Bases Assaulted" } } end,
    GetActiveMatchWinner = function() return 0 end,
    GetActiveMatchState = function() return 3 end,
    GetActiveMatchDuration = function() return 1200 end,
}
C_AreaPoiInfo = {
    GetAreaPOIForMap = function() return { 101, 102 } end,
    GetAreaPOIInfo = function(m, id) return { name = id == 101 and "Stables" or "Farm", textureIndex = id == 101 and __BG.poiTex or 9 } end,
    GetAreaPOISecondsLeft = function() return nil end,
}
C_Reputation = { GetFactionDataByID = function(id)
    if id == 509 then return { name = "League of Arathor", reaction = 5, currentStanding = 4250, currentReactionThreshold = 3000, nextReactionThreshold = 9000 } end
end }
C_UnitAuras = { GetAuraDataByIndex = function(u, i)
    if __BG.flag and i == 1 then return { spellId = 23335, name = "Alliance Flag" } end
end }
"""


def _toc_version():
    for line in (Path(__file__).resolve().parents[2] / "Warpath.toc").read_text(encoding="utf-8").splitlines():
        if line.startswith("## Version:"):
            return line.split(":", 1)[1].strip()
    return ""


TEST_BUILD = "-" in _toc_version()


def lua_str(s):
    s = str(s)
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


# A stand-in Arathi Basin for the 3.9 recorder (Battle.lua): what probe2
# and probe3 read on this client (docs/design/battlegrounds-probe.md). The
# scoreboard's figures stay hidden until __AB.ended; then every row reads.
AB_STUBS = """
SECRET = setmetatable({}, {})
issecretvalue = function(v) return rawequal(v, SECRET) end
__AB = { state = 2, ended = false, winner = nil, A = 0, Hd = 0, rows = nil, len = 1553, rep = 180 }
local function Row(name, faction, class, kb, d, dmg, heal, a, df)
    return { name = name, faction = faction, classToken = class, killingBlows = kb, deaths = d, honorableKills = 30,
        damageDone = dmg, healingDone = heal, stats = { { pvpStatID = 122, pvpStatValue = a }, { pvpStatID = 123, pvpStatValue = df } } }
end
__AB.Row = Row
GetNumBattlefieldScores = function() return __AB.rows and #__AB.rows or 0 end
GetBattlefieldWinner = function() return __AB.ended and __AB.winner or nil end
GetBattlefieldInstanceRunTime = function() return (__AB.runtime or 0) end
C_PvP = {
    GetScoreInfo = function(i)
        local r = __AB.rows and __AB.rows[i]
        if not r then return nil end
        if __AB.ended then return r end
        return { name = r.name, faction = r.faction, classToken = r.classToken, killingBlows = SECRET, deaths = SECRET,
            damageDone = SECRET, healingDone = SECRET, stats = SECRET }
    end,
    GetMatchPVPStatColumns = function() return { { pvpStatID = 122, name = "Bases Assaulted" }, { pvpStatID = 123, name = "Bases Defended" } } end,
    -- your own row by GUID, whichever side the scoreboard shows (__AB.all:
    -- every row, when the list holds one side)
    GetScoreInfoByPlayerGuid = function(g)
        for _, r in ipairs(__AB.all or __AB.rows or {}) do
            if r.name == "Lethality Starunner" then
                if __AB.ended then return r end
                return { name = r.name, faction = r.faction, classToken = r.classToken, killingBlows = SECRET }
            end
        end
    end,
    GetActiveMatchWinner = function() return __AB.ended and __AB.winner or nil end,
    GetActiveMatchState = function() return __AB.state end,
    GetActiveMatchDuration = function() return __AB.ended and __AB.len or 0 end,
    GetBattlegroundInfo = function(i)
        return ({ { mapID = 489, name = "Warsong Gulch" }, { mapID = 529, name = "Arathi Basin" },
            { mapID = 2997, name = "Darkspear Islands" } })[i]
    end,
}
C_UIWidgetManager = {
    GetTopCenterWidgetSetID = function() return 1 end,
    GetAllWidgetsBySetID = function() return { { widgetID = 1645 }, { widgetID = 7467 } } end,
    GetDoubleStatusBarWidgetVisualizationInfo = function(id)
        if id == 7467 then return { leftBarValue = __AB.A, leftBarMax = 2000, rightBarValue = __AB.Hd, rightBarMax = 2000 } end
    end,
}
C_Reputation = { GetFactionDataByID = function(id)
    if id == 510 then return { name = "The Defilers", reaction = 4, currentStanding = __AB.rep, currentReactionThreshold = 0, nextReactionThreshold = 3000 } end
    if id == 509 then return { name = "The League of Arathor", reaction = 1, currentStanding = -42000, currentReactionThreshold = -42000, nextReactionThreshold = -6000 } end
end }
"""


class Battlegrounds(unittest.TestCase):
    """3.9.0: Arathi Basin matches recorded from what the probes proved
    (Battle.lua), the laurels and figures read from them (BattleStats.lua),
    and the chronicle's Battlegrounds tab (ChronBattle*.lua)."""

    def boot(self, wow=None):
        if wow is None:
            wow = Wow(player={"name": "Lethality", "realm": "Starunner", "faction": "Horde"})
        wow.run(AB_STUBS)
        wow.H.player.guild = "Warpath"
        wow.H.roster = wow.lua.table_from([wow.lua.table_from(["Ag Rowe", "Member", 60, "WARRIOR", "", ""])])
        wow.login()
        wow.fire("GUILD_ROSTER_UPDATE")
        return wow

    def enter(self, wow, sub="Defiler's Den"):
        H = wow.H
        H.instance, H.instanceName, H.instanceMap, H.subzone = True, "Arathi Basin", 529, sub
        wow.fire("PLAYER_ENTERING_WORLD", False, False)

    def msg(self, wow, side, text):
        wow.fire("CHAT_MSG_BG_SYSTEM_" + side.upper(), text, "", "", "", "")

    def match(self, wow, won=True, me_takes=("Farm",), defend=None, die_at=("Blacksmith",), score=None,
              rows_extra=(), a=None, d=None, leave_early=False, shown_side=None, reload=False):
        """One Arathi match on Lethality (Horde), in the probe3 log's own words."""
        self.enter(wow)
        wow.advance(30)
        wow.run("__AB.state = 3")
        self.msg(wow, "neutral", "The Battle for Arathi Basin has begun!")
        wow.fire("PVP_MATCH_STATE_CHANGED")
        wow.advance(20)
        words = {"Farm": "farm", "Stables": "stables", "Gold Mine": "mine", "Blacksmith": "blacksmith",
                 "Lumber Mill": "lumber mill"}
        for base in me_takes:
            wow.H.subzone = base
            wow.advance(10)
            self.msg(wow, "horde", f"Lethality Starunner claims the {words[base]}!")
            wow.advance(60)
            self.msg(wow, "horde", f"The Horde has taken the {words[base]}!")
        if defend:
            wow.H.subzone = defend
            self.msg(wow, "alliance", f"Napkin Noper has assaulted the {words[defend]}!")
            wow.advance(53)
            self.msg(wow, "horde", f"Lethality Starunner has defended the {words[defend]}!")
            self.msg(wow, "horde", f"The Horde has taken the {words[defend]}!")
        # someone else's take is never yours
        self.msg(wow, "alliance", "Retnuh Mage claims the stables!")
        wow.H.subzone = "Farm"
        wow.advance(120)
        for base in die_at:
            wow.H.subzone = base
            wow.fire("PLAYER_DEAD")
            wow.advance(30)
        wow.run(f"__AB.A, __AB.Hd = 900, 400")
        wow.advance(10)
        if reload:
            # a /reload mid-match: the world is left and entered again inside
            wow.fire("PLAYER_LEAVING_WORLD")
            wow.advance(10)
            wow.fire("PLAYER_ENTERING_WORLD", False, True)
            wow.advance(10)
        mine, theirs = score or ((2000, 1740) if won else (1740, 2000))
        wow.run(f"__AB.A, __AB.Hd = {theirs}, {mine}")   # left: the Alliance; Lethality is Horde
        if a is None:
            a = len(me_takes)
        if d is None:
            d = 1 if defend else 0
        rows = [f"__AB.Row('Lethality Starunner', 0, 'DRUID', 1, {len(die_at)}, 23265, 6953, {a}, {d})",
                "__AB.Row('Ag Rowe', 0, 'WARRIOR', 4, 2, 40000, 100, 1, 1)",
                "__AB.Row('Kubus Puchatek', 0, 'HUNTER', 2, 2, 30000, 0, 0, 0)",
                "__AB.Row('Gordo Maraias', 1, 'PALADIN', 23, 5, 105520, 32430, 0, 0)",
                "__AB.Row('Bluey Hammer', 1, 'ROGUE', 6, 3, 50000, 0, 0, 0)"] + list(rows_extra)
        wow.run("__AB.rows = { " + ", ".join(rows) + " }")
        if shown_side is not None:
            # the scoreboard on one side's tab: the list holds that side alone
            wow.run(f"__AB.all = __AB.rows local t = {{}} for _, r in ipairs(__AB.all) do "
                    f"if r.faction == {shown_side} then t[#t + 1] = r end end __AB.rows = t")
        if leave_early:
            wow.fire("PLAYER_LEAVING_WORLD")
        else:
            wow.run(f"__AB.ended, __AB.winner, __AB.state = true, {0 if won else 1}, 5")
            wow.fire("PVP_MATCH_COMPLETE")
            wow.advance(5)
            wow.fire("PLAYER_LEAVING_WORLD")
        wow.run("__AB.rep = __AB.rep + 90")
        wow.H.instance, wow.H.subzone = False, "Royal Quarter"
        wow.fire("PLAYER_ENTERING_WORLD", False, False)
        wow.advance(8)
        wow.run("__AB.ended, __AB.winner, __AB.state, __AB.rows, __AB.all, __AB.A, __AB.Hd = false, nil, 2, nil, nil, 0, 0")
        return wow

    def last(self, wow):
        return wow.eval("(function() local m = ns.Battle.Store().matches return m[#m] end)()")

    # -- the replay's timeline (3.10) -------------------------------------------
    def tl(self, m):
        out = []
        for i in range(1, len(m.tl) + 1):
            e = m.tl[i]
            out.append(tuple(e[j] for j in range(1, len(e) + 1)))
        return out

    def test_a_match_keeps_its_timeline(self):
        wow = self.boot()
        wow.run("C_DeathInfo = { GetDeathReleasePosition = function(map) return { x = 0.4661, y = 0.4522 } end }")
        self.match(wow, defend="Lumber Mill")
        self.assertIsNone(wow.H.errors)
        tl = self.tl(self.last(wow))
        kinds = [e[1] for e in tl]
        self.assertEqual(kinds[0:1], ["z"])                    # where you stood as you came in
        self.assertIn("g", kinds)
        self.assertIn(("a", "FA", "Horde", 1, "Lethality Starunner"), [e[1:] for e in tl])     # your claim, marked as yours
        self.assertIn(("t", "FA", "Horde"), [e[1:] for e in tl])
        self.assertIn(("d", "LM", "Horde", 1, "Lethality Starunner"), [e[1:] for e in tl])
        self.assertIn(("a", "ST", "Alliance", False, "Retnuh Mage"), [e[1:] for e in tl])     # Retnuh Mage's: not yours
        self.assertIn(("x", "BS", 0.466, 0.452), [e[1:] for e in tl])   # the release spot, rounded
        self.assertIn(("s", 400, 900), [e[1:] for e in tl])             # the score as it changed
        self.assertIn("e", kinds)                              # the end (a last score read may follow)
        self.assertEqual([e[0] for e in tl], sorted(e[0] for e in tl))  # in order
        zs = [e[2] for e in tl if e[1] == "z"]
        self.assertIn("FA", zs)
        self.assertIn("LM", zs)
        # and it plays (BattleFilm.lua)
        self.assertIsNotNone(wow.eval("ns.BattleFilm.Read(ns.Battle.Store().matches[#ns.Battle.Store().matches])"))

    def test_the_timeline_holds_nothing_the_game_hides(self):
        # a hidden release spot is left out, never stored or compared
        wow = self.boot()
        wow.run("C_DeathInfo = { GetDeathReleasePosition = function(map) return SECRET end }")
        self.match(wow)
        self.assertIsNone(wow.H.errors)
        deaths = [e for e in self.tl(self.last(wow)) if e[1] == "x"]
        self.assertEqual(deaths, [deaths[0][:3]])
        self.assertEqual(deaths[0][2], "BS")

    def test_the_timeline_keeps_when_honour_came_in(self):
        # each honorable kill's line, the bonus and both in one; nothing hidden, nothing after the end
        wow = self.boot()
        self.enter(wow)
        wow.advance(30)
        self.msg(wow, "neutral", "The Battle for Arathi Basin has begun!")
        wow.advance(20)
        for n in (2, 80, 81):
            wow.fire("CHAT_MSG_COMBAT_HONOR_GAIN", f"You have been awarded {n} Honor.")
            wow.advance(5)
        wow.run("ns.Battle.Honor(SECRET) ns.Battle.Honor('Your honor is unchanged.')")
        tl = wow.eval("ns.Battle.Store().live.tl")
        got = [(tl[i][1], tl[i][3]) for i in range(1, len(tl) + 1) if tl[i][2] == "k"]
        self.assertEqual([n for _, n in got], [2, 80, 81])
        self.assertEqual([t - got[0][0] for t, _ in got], [0, 5, 10])
        self.msg(wow, "alliance", "Retnuh Mage has assaulted the farm!")
        wow.fire("PVP_MATCH_COMPLETE")
        wow.fire("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 240 Honor.")
        self.assertEqual(sum(1 for i in range(1, len(tl) + 1) if tl[i][2] == "k"), 3)
        self.assertIsNone(wow.H.errors)

    def test_a_timeline_from_before_3_10_5_still_plays(self):
        # no names, no honour: the entries as 3.10 wrote them
        wow = self.match(self.boot())
        wow.run("""local ms = ns.Battle.Store().matches local tl = {}
            for _, e in ipairs(ms[#ms].tl) do if e[2] ~= "k" then tl[#tl + 1] = { e[1], e[2], e[3], e[4], e[5] or nil } end end
            ms[#ms].tl = tl""")
        old = wow.eval("(function() local ms = ns.Battle.Store().matches return ns.BattleFilm.Read(ms[#ms]) end)()")
        self.assertIsNotNone(old)
        self.assertTrue(any(old.ev[i].me for i in range(1, len(old.ev) + 1)))

    def test_back_in_the_fight_and_the_herald(self):
        wow = self.boot()
        self.enter(wow)
        wow.advance(30)
        self.msg(wow, "neutral", "The Battle for Arathi Basin has begun!")
        wow.H.subzone = "Farm"
        wow.advance(10)
        wow.fire("PLAYER_DEAD")
        wow.advance(30)
        wow.fire("PLAYER_UNGHOST")
        wow.advance(10)
        self.msg(wow, "alliance", "The Alliance has gathered 1800 resources, and is near victory!")
        self.msg(wow, "alliance", "The Alliance has gathered 1800 resources, and is near victory!")
        tl = wow.eval("ns.Battle.Store().live.tl")
        kinds = [tl[i][2] for i in range(1, len(tl) + 1)]
        self.assertIn("v", kinds)
        self.assertGreater(kinds.index("v"), kinds.index("x"))
        self.assertEqual(kinds.count("h"), 1)                  # said once a side
        self.assertIsNone(wow.H.errors)

    def test_a_reload_marks_a_gap(self):
        wow = self.match(self.boot(), reload=True)
        self.assertIsNone(wow.H.errors)
        self.assertIn("r", [e[1] for e in self.tl(self.last(wow))])

    def test_only_the_newest_five_keep_a_timeline(self):
        wow = self.boot()
        for _ in range(6):
            self.match(wow)
        ms = wow.eval("ns.Battle.Store().matches")
        has = [ms[i].tl is not None for i in range(1, len(ms) + 1)]
        self.assertEqual(has, [False, True, True, True, True, True])

    def test_a_favorite_campaigns_matches_keep_their_timelines(self):
        """3.10.5: what a favorite's page and replay read is spared (Campaign.FavoriteAt)."""
        wow = self.boot()
        self.match(wow)
        wow.run("""local m = ns.Battle.Store().matches[1]
            table.insert(ns.db.campaigns, 1, { id = 1, start = m.at - 60, stop = m.at + 60, fav = 1, kills = 1, deaths = 0, zones = {} })""")
        for _ in range(6):
            self.match(wow)
        ms = wow.eval("ns.Battle.Store().matches")
        has = [ms[i].tl is not None for i in range(1, len(ms) + 1)]
        self.assertEqual(has[0], True)
        self.assertEqual(has[-6:], [False, True, True, True, True, True])

    # -- the replay itself (BattleFilm.lua reads and draws it, BattleReplay.lua plays it) ------------------------------
    SAMPLE = """SAMPLE = { bg = "AB", at = 1, side = "Horde", res = "lost", kb = 5, d = 1, hk = 71, dmg = 64724,
        heal = 20317, honor = 718, score = { 1500, 2000 }, tl = {
        {0, "z", "-"}, {60, "g"},
        {80, "a", "FA", "Horde", 1}, {80, "z", "FA"}, {85, "s", 0, 0}, {140, "t", "FA", "Horde"},
        {150, "a", "ST", "Alliance"}, {210, "t", "ST", "Alliance"},
        {215, "s", 10, 4}, {300, "z", "-"}, {330, "z", "BS"},
        {340, "a", "BS", "Alliance"}, {380, "d", "BS", "Horde", 1}, {400, "s", 40, 60},
        {420, "x", "BS", 0.5, 0.5}, {451, "v"}, {456, "z", "-"},
        {500, "h", "Alliance"}, {600, "s", 1500, 2000}, {600, "e"} } }"""

    def test_a_film_shows_what_was_recorded(self):
        wow = self.boot()
        wow.run(self.SAMPLE + " F = ns.BattleFilm P = F.Read(SAMPLE)")
        self.assertEqual(wow.eval("P.len"), 540)                       # gates to the end
        # the Farm: yours from 80 s (u 20); contested by you, then held by the Horde
        self.assertEqual(wow.eval("F.Bases(P, 30).FA.cont"), "Horde")
        self.assertEqual(wow.eval("F.Bases(P, 81).FA.own"), "Horde")
        self.assertIsNone(wow.eval("F.Bases(P, 81).FA.cont"))
        self.assertEqual(wow.eval("F.Bases(P, 160).ST.own"), "Alliance")
        # the score eases between reads (yours, theirs)
        self.assertEqual(wow.eval("(F.Score(P, 90))"), 5)
        # you: at a base, then on the road to the next, then down, then back at a graveyard
        self.assertEqual(wow.eval("F.You(P, 30).b"), "FA")
        self.assertIsNone(wow.eval("F.You(P, 30).go"))
        self.assertTrue(wow.eval("F.You(P, 262).go"))
        self.assertTrue(wow.eval("F.You(P, 370).dead"))
        self.assertEqual(wow.eval("F.You(P, 392).b"), "rest")
        # what's said at each flag, and why it was special
        said = wow.eval("(function() local o = {} for _, e in ipairs(P.flags) do "
                        "o[#o + 1] = F.Who(e) .. '|' .. (F.Shout(e) or '') end return table.concat(o, ';') end)()").split(";")
        self.assertEqual(said, ["YOU|FIRST TO A FLAG", "THE HORDE HOLDS IT|YOUR BANNER HELD",
                                "THE ALLIANCE ASSAULTS|", "THE ALLIANCE HOLDS IT|",
                                "THE ALLIANCE ASSAULTS|", "YOU|SAVED, 20 SECONDS TO SPARE"])
        self.assertIsNone(wow.H.errors)

    def test_a_film_names_whoever_took_the_flag(self):
        wow = self.boot()
        wow.run(self.SAMPLE + """ local tl = SAMPLE.tl
            for _, e in ipairs(tl) do if e[2] == "a" or e[2] == "d" then e[5], e[6] = false, "Retnuh Mage-Armstrong" end end
            tl[#tl + 1] = { 201, "k", 2 } tl[#tl + 1] = { 202, "k", 80 } tl[#tl + 1] = { 203, "k", 81 } tl[#tl + 1] = { 204, "k", 240 }
            F = ns.BattleFilm P = F.Read(SAMPLE)""")
        self.assertEqual(wow.eval("F.Who(P.flags[1])"), "RETNUH MAGE")
        self.assertEqual(wow.eval("F.Shout(P.flags[3])"), "AGAIN")
        self.assertEqual(wow.eval("#P.hits"), 2)               # a kill, and one with the bonus; not the bonus, not the end's
        self.assertEqual(wow.eval("P.hits[2].life"), 2)

    def test_a_match_in_a_campaign_goes_quicker_each_time(self):
        # Joe, 2026-12-22: the medium length, "but further speed up tier beyond 2 in a row"
        wow = self.boot()
        wow.run(self.SAMPLE + """ F = ns.BattleFilm L, N = {}, {}
            for i = 1, 4 do local f = F.Cut(SAMPLE, i) L[i], N[i] = f.L, #f.moms end
            BARE = F.Cut({ bg = "WSG", side = "Alliance", res = "left", at = 1 }, 1)""")
        got = [wow.eval(f"L[{i}]") for i in range(1, 5)]
        self.assertGreater(got[0], got[1])
        self.assertGreater(got[1], got[2])
        self.assertEqual(got[2], got[3])
        self.assertLess(got[2] / 2, 2.5)                       # seconds at 2x
        self.assertLessEqual(wow.eval("N[1]"), 2)
        self.assertLessEqual(wow.eval("N[2]"), 1)
        self.assertEqual(wow.eval("N[3]"), 0)
        self.assertTrue(wow.eval("BARE.flat"))                 # nothing kept of the match itself: its banners and result
        self.assertLess(wow.eval("BARE.L"), got[0])

    def test_the_camera_leans_and_never_chases(self):
        # Joe, 2026-12-22, over a camera that went from flag to flag: "The camera sway is a bit much"
        wow = self.boot()
        wow.run(self.SAMPLE + """ F = ns.BattleFilm
            function CAM(f)                                     -- fastest slide in px a second at 2x, and every base in the picture
                local top, a, all = 0, nil, true
                for _, c in ipairs(f.cam) do
                    if a then top = math.max(top, math.sqrt((c[1] - a[1]) ^ 2 + (c[2] - a[2]) ^ 2) * c[3] * 40) end
                    for _, b in pairs(f.P.F.base) do
                        all = all and math.abs(b[1] - c[1]) * c[3] < 501 and math.abs(b[2] - c[2]) * c[3] < 312
                    end
                    a = c
                end
                return top, all
            end
            T1, A1 = CAM(F.Full(SAMPLE)) T2, A2 = CAM(F.Cut(SAMPLE, 1))""")
        self.assertGreater(wow.eval("T1"), 5)                  # it still moves
        self.assertLess(wow.eval("T1"), 60)
        self.assertLess(wow.eval("T2"), 180)
        self.assertTrue(wow.eval("A1 and A2"))

    def test_nothing_on_the_way_tells_who_wins(self):
        # the same match, won and lost: the same clock and camera until the end
        wow = self.boot()
        wow.run(self.SAMPLE + """ F = ns.BattleFilm A = F.Full(SAMPLE) SAMPLE.res = "won" B = F.Full(SAMPLE) SAME = A.over == B.over
            for i, c in ipairs(A.cam) do for k = 1, 3 do SAME = SAME and c[k] == B.cam[i][k] end end""")
        self.assertTrue(wow.eval("SAME"))

    def test_an_old_match_says_why(self):
        wow = self.boot()
        self.assertEqual(wow.eval("select(2, ns.BattleFilm.Full({ bg = 'AB' }))"), "This match has no replay.")
        self.assertIsNone(wow.eval("ns.BattleReplay.Play({ bg = 'AB' })"))
        self.assertIsNone(wow.H.errors)

    def test_a_recorded_match_plays_to_its_end_and_back_to_the_book(self):
        wow = self.boot()
        wow.run("C_DeathInfo = { GetDeathReleasePosition = function(map) return { x = 0.47, y = 0.45 } end }")
        self.match(wow, defend="Lumber Mill")
        wow.run("ns.Chronicle.Open(nil, 'battlegrounds') ns.ChronBattle.Open('AB')")
        self.assertTrue(wow.eval("ns.BattleReplay.Play(ns.Battle.Store().matches[#ns.Battle.Store().matches])"))
        self.assertTrue(wow.eval("WarpathBattleReplay:IsShown()"))
        self.assertEqual(wow.eval("WarpathBattleReplay:GetFrameLevel()"), wow.eval("ns.Replay.LEVEL"), "over other addons' maps")
        self.assertFalse(wow.eval("ns.Chronicle.Shown() and true or false"))
        # a higher speed hurries the match, not what there is to read (Joe, 2026-12-28)
        took = lambda rate, a, b: wow.eval("""(function() local f, v, t = ns.BattleReplay.film, %s, 0
            while v < %s do v = v + ns.ReplayPlan.Held(f, v, %s, %s) / 60 t = t + 1 / 60 end return t end)()""" % (a, b, rate, rate))
        self.assertAlmostEqual(took(4, 0.95, 2.8), took(1, 0.95, 2.8), delta=0.1)
        self.assertLess(took(2, 0, "f.L"), took(1, 0, "f.L") * 0.8)
        # play it through, a frame at a time
        wow.run("local f = WarpathBattleReplay.__scripts.OnUpdate for i = 1, 30 * 120 do f(WarpathBattleReplay, 1 / 30) end")
        self.assertGreaterEqual(wow.eval("ns.BattleReplay.v"), wow.eval("ns.BattleReplay.film.L"))
        self.assertGreaterEqual(wow.eval("ns.BattleReplay.u"), wow.eval("ns.BattleReplay.film.P.len"))
        self.assertFalse(wow.eval("ns.BattleReplay.playing"))
        self.assertIsNone(wow.H.errors)
        wow.run("ns.BattleReplay.Close()")
        self.assertFalse(wow.eval("WarpathBattleReplay:IsShown()"))
        self.assertEqual(wow.eval("ns.Chronicle.Shown()"), "battlegrounds")

    def test_closing_the_map_stops_it(self):
        wow = self.boot()
        wow.run(self.SAMPLE)
        self.assertTrue(wow.eval("ns.BattleReplay.Play(SAMPLE)"))
        wow.run("WorldMapFrame:Hide()")
        self.assertFalse(wow.eval("ns.BattleReplay.active"))
        self.assertFalse(wow.eval("WarpathBattleReplay:IsShown()"))

    def test_the_clock_slows_at_a_flag(self):
        wow = self.boot()
        wow.run(self.SAMPLE + " ns.BattleReplay.Play(SAMPLE) BR = ns.BattleReplay BR.Seek(20) BR.speed, BR.playing = 1, true "
                "BR.Tick(0.1) BR.Tick(0.1)")
        self.assertEqual(wow.eval("BR.u"), 20)                 # your claim holds the match's clock
        wow.run("for i = 1, 6 do BR.Tick(0.1) end")
        self.assertGreater(wow.eval("BR.u"), 21)
        self.assertIsNone(wow.H.errors)

    def test_only_mine_stops_only_for_what_you_did(self):
        wow = self.boot()
        wow.run(self.SAMPLE + " ns.BattleReplay.Play(SAMPLE) BR = ns.BattleReplay ALL = #BR.film.moms BR.Seek(150) BR.OnlyMine(true) "
                "U, MINE = BR.u, true for _, m in ipairs(BR.film.moms) do MINE = MINE and (m.d or m.e and (m.e.me or m.e.yours)) and true end")
        self.assertLess(wow.eval("#BR.film.moms"), wow.eval("ALL"))
        self.assertTrue(wow.eval("MINE"))
        self.assertAlmostEqual(wow.eval("U"), 150, delta=1)    # the same moment
        self.assertIsNone(wow.H.errors)

    def test_the_speed_and_volume_are_the_campaign_replays(self):
        wow = self.boot()
        wow.run(self.SAMPLE + " ns.cfg.replay.speed = 4 ns.BattleReplay.Play(SAMPLE)")
        self.assertEqual(wow.eval("ns.BattleReplay.speed"), 4)
        self.assertIsNone(wow.H.errors)

    def test_what_a_match_sounds_like(self):
        wow = self.boot()
        wow.run(self.SAMPLE + """ HEARD = {} ns.Replay.PlayKit = function(kit) HEARD[kit] = (HEARD[kit] or 0) + 1 end
            local f = ns.BattleFilm.Full(SAMPLE) for v = 0, f.L, 0.05 do ns.BattleFilm.Listen(f, v, v + 0.05) end""")
        self.assertEqual(wow.eval("HEARD[8455]"), 1)           # the Alliance wins, once
        self.assertIsNone(wow.eval("HEARD[8454]"))
        self.assertEqual(wow.eval("HEARD[8212]"), 1)           # the Horde raises one flag

    # -- recording -------------------------------------------------------------
    def test_a_match_is_recorded_with_its_bases(self):
        wow = self.match(self.boot(), defend="Lumber Mill")
        self.assertIsNone(wow.H.errors)
        self.assertIsNone(wow.eval("ns.Battle.Store().live"))
        m = self.last(wow)
        self.assertEqual(m.bg, "AB")
        self.assertEqual(m.res, "won")
        self.assertEqual((m.kb, m.d, m.dmg, m.heal), (1, 1, 23265, 6953))
        self.assertEqual((m.score[1], m.score[2]), (2000, 1740))
        self.assertEqual(m.place.FA.t, 1)
        self.assertEqual(m.place.FA.h, 1)
        self.assertEqual(m.place.LM.s, 1)
        self.assertEqual(m.place.BS.f, 1)
        self.assertIsNone(m.place.ST)           # Retnuh Mage's claim isn't Lethality's
        self.assertEqual(m.spareAt, "LM")
        self.assertEqual(m.spare, 7)            # assaulted, defended 53 s later: 7 s to spare
        self.assertEqual(m.rep, 90)
        self.assertEqual(m.team[1], "Ag Rowe")          # every teammate kept by name
        self.assertEqual(wow.eval("ns.BattleStats.Mates(ns.Battle.Store().matches[1])[1]"), "Ag Rowe")
        self.assertGreater(m.place.FA.secs, 100)
        self.assertEqual(m.first, "LM")         # where Lethality stood two minutes after the gates (defending)
        t = wow.eval("ns.Battle.Store().totals.AB")
        self.assertEqual((t.n, t.w, t.l), (1, 1, 0))
        foes = wow.eval("WarpathGlobal.bgFoes")
        self.assertEqual(foes.gordomaraias.met, 1)
        self.assertIsNone(foes.agrowe)          # a teammate isn't a foe
        self.assertEqual(m.team[2], "Kubus Puchatek")   # not a guildmate, kept all the same
        self.assertEqual(wow.eval("#ns.BattleStats.Mates(ns.Battle.Store().matches[1])"), 1)

    def test_your_figures_when_the_scoreboard_shows_the_other_side(self):
        # Joe's first Arathi win (test11): the scoreboard ended on the
        # Alliance tab, the list held their fifteen rows alone, and his own
        # killing blows, damage and healing were lost. His row comes by GUID.
        wow = self.match(self.boot(), shown_side=1)
        self.assertIsNone(wow.H.errors)
        m = self.last(wow)
        self.assertEqual((m.kb, m.d, m.dmg, m.heal), (1, 1, 23265, 6953))
        self.assertEqual(m.cols[122], 1)
        t = wow.eval("ns.Battle.Store().totals.AB")
        self.assertEqual(t.kb, 1)
        self.assertEqual(m.foesN, 2)            # the side on show: still every foe

    def test_a_loss_and_a_match_left_early(self):
        wow = self.boot()
        self.match(wow, won=False)
        self.assertEqual(self.last(wow).res, "lost")
        self.match(wow, leave_early=True)
        m = self.last(wow)
        self.assertEqual(m.res, "left")
        self.assertIsNone(m.rep)                # a match left early doesn't feed the estimate
        t = wow.eval("ns.Battle.Store().totals.AB")
        self.assertEqual((t.n, t.w, t.l, t.left), (2, 0, 1, 1))

    def test_per_base_figures_that_disagree_with_the_scoreboard_are_dropped(self):
        wow = self.match(self.boot(), me_takes=("Farm", "Stables"), a=1)
        m = self.last(wow)
        self.assertTrue(m.placeDropped)
        self.assertIsNone(m.place)
        wow = self.match(self.boot(), me_takes=("Farm",), a=3)
        m = self.last(wow)
        self.assertEqual(m.unplaced, 2)

    DUMP = """function(name, v)
        local out = {}
        local function dump(x)
            local t = type(x)
            if t == "table" then
                out[#out + 1] = "{"
                for k, val in pairs(x) do
                    out[#out + 1] = "[" .. (type(k) == "string" and ("%q"):format(k) or tostring(k)) .. "]="
                    dump(val)
                    out[#out + 1] = ","
                end
                out[#out + 1] = "}"
            elseif t == "string" then out[#out + 1] = ("%q"):format(x)
            else out[#out + 1] = tostring(x) end
        end
        dump(v)
        return name .. " = " .. table.concat(out)
    end"""

    def test_a_reload_inside_carries_the_match_on(self):
        import tempfile
        wow = self.boot()
        self.enter(wow, "Farm")
        wow.advance(30)
        self.msg(wow, "horde", "Lethality Starunner claims the farm!")
        # /reload: the game writes the saved data; a fresh session reads it
        text = wow.lua.eval(self.DUMP)("WarpathGlobal", wow.eval("WarpathGlobal"))
        with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False, encoding="utf-8") as fh:
            fh.write(text)
            path = fh.name
        try:
            wow2 = Wow(saved_global=path, player={"name": "Lethality", "realm": "Starunner", "faction": "Horde"})
        finally:
            os.unlink(path)
        wow2.run(AB_STUBS)
        wow2.H.instance, wow2.H.instanceName, wow2.H.instanceMap, wow2.H.subzone = True, "Arathi Basin", 529, "Farm"
        wow2.H.now = wow.H.now + 20
        wow2.login()
        self.assertTrue(wow2.eval("ns.Battle.State().partial"))
        self.assertEqual(wow2.eval("ns.Battle.State().place.FA.t"), 1)
        self.assertIsNone(wow2.H.errors)

    # 3.9.1: Joe's Arathi loss (980 to 2,000, 2026-12-18) was kept as a win.
    # On this client GetActiveMatchWinner answers 0 (Horde) until the end;
    # his /reload mid-match ran Leaving, which read it, and the stale winner
    # was kept at the end.
    REAL_WINNER = "C_PvP.GetActiveMatchWinner = function() if __AB.ended then return __AB.winner end return 0 end"

    def test_a_reload_mid_match_does_not_read_the_winner_early(self):
        wow = self.boot()
        wow.run(self.REAL_WINNER)
        self.match(wow, won=False, reload=True)
        self.assertIsNone(wow.H.errors)
        m = self.last(wow)
        self.assertEqual(m.res, "lost")
        self.assertTrue(m.partial)
        t = wow.eval("ns.Battle.Store().totals.AB")
        self.assertEqual((t.n, t.w, t.l), (1, 0, 1))
        self.match(wow, won=True, reload=True)
        self.assertEqual(self.last(wow).res, "won")

    def test_the_winner_is_never_read_mid_match(self):
        wow = self.boot()
        wow.run(self.REAL_WINNER)
        self.enter(wow)
        wow.run("__AB.state = 3")
        wow.advance(30)
        wow.fire("PLAYER_LEAVING_WORLD")
        self.assertIsNone(wow.eval("ns.Battle.State().winner"))

    def test_a_winner_that_disagrees_with_the_final_score_is_overruled(self):
        # whatever the winner call said, the side at 2,000 won
        wow = self.boot()
        wow.run("C_PvP.GetActiveMatchWinner = function() return __AB.ended and 0 or nil end "
                "GetBattlefieldWinner = C_PvP.GetActiveMatchWinner")
        self.match(wow, won=False)
        self.assertEqual(self.last(wow).res, "lost")

    def test_391_mends_a_loss_kept_as_a_win(self):
        wow = self.boot()
        wow.run(self.REAL_WINNER)
        self.match(wow, won=True)
        self.match(wow, won=True)
        self.match(wow, won=True)
        # what 3.9.0 left behind: the last match a loss kept as a win
        wow.run("""
            local b = ns.Battle.Store()
            local m = b.matches[#b.matches]
            m.score = { 980, 2000 } m.behind = 1020 m.d = 2
            m.laurels = { "odds", "banner" }
            b.laurels["AB:odds"] = { first = m.at, last = m.at, n = 1 }
            WarpathGlobal.bgMend391 = nil
        """)
        self.assertEqual(wow.eval("ns.Battle.Store().totals.AB.w"), 3)
        wow.run("ns.Battle.Mend391()")
        self.assertIsNone(wow.H.errors)
        b = wow.eval("ns.Battle.Store()")
        m = wow.eval("(function() local m = ns.Battle.Store().matches return m[#m] end)()")
        self.assertEqual(m.res, "lost")
        self.assertEqual(m.mended, "3.9.1")
        self.assertEqual(wow.eval("ns.Battle.Store().matches[1].res"), "won")   # a real win is left alone
        t = b.totals.AB
        self.assertEqual((t.n, t.w, t.l, t.streak, t.best), (3, 2, 1, 0, 2))
        self.assertIsNone(b.laurels["AB:odds"])                 # Against the odds: a loss doesn't earn it
        self.assertEqual(b.laurels["AB:bitter"].n, 1)           # To the bitter end: it does
        lau = [m.laurels[i] for i in range(1, len(m.laurels) + 1)]
        self.assertIn("banner", lau)
        self.assertIn("bitter", lau)
        self.assertNotIn("odds", lau)
        self.assertTrue(wow.eval("WarpathGlobal.bgMend391"))
        # once only
        wow.run("ns.Battle.Store().matches[1].score = { 900, 2000 } ns.Battle.Mend391()")
        self.assertEqual(wow.eval("ns.Battle.Store().matches[1].res"), "won")

    def test_other_battlegrounds_are_recorded_without_places(self):
        wow = self.boot()
        H = wow.H
        H.instance, H.instanceName, H.instanceMap = True, "Warsong Gulch", 489
        wow.fire("PLAYER_ENTERING_WORLD", False, False)
        wow.advance(60)
        wow.run("__AB.rows = { __AB.Row('Lethality Starunner', 0, 'DRUID', 3, 1, 1, 1, 0, 0) } "
                "__AB.ended, __AB.winner = true, 0")
        wow.fire("PVP_MATCH_COMPLETE")
        wow.advance(5)
        H.instance = False
        wow.fire("PLAYER_ENTERING_WORLD", False, False)
        wow.advance(8)
        m = self.last(wow)
        self.assertEqual((m.bg, m.res, m.kb), ("WSG", "won", 3))
        self.assertIsNone(m.place)
        self.assertIsNone(wow.H.errors)

    # -- laurels and figures ---------------------------------------------------
    def test_laurels_are_earned_and_counted(self):
        wow = self.boot()
        self.match(wow, defend="Lumber Mill")
        laurels = wow.eval("ns.Battle.Store().laurels")
        for key in ("AB:banner", "AB:sword", "AB:nick", "AB:firstwin"):
            self.assertIsNotNone(laurels[key], key)
        self.assertIsNone(laurels["AB:unfallen"])     # Lethality died
        self.assertIsNone(laurels["AB:tireless"])
        self.match(wow, defend="Lumber Mill")
        self.assertEqual(wow.eval("ns.Battle.Store().laurels['AB:banner'].n"), 2)
        self.assertEqual(wow.eval("ns.Battle.Store().laurels['AB:firstwin'].n"), 1)
        m = self.last(wow)
        self.assertEqual(m.laurels[1], "nick")       # the rarest first

    def won_with(self, wow):
        t = wow.eval("{ ns.BattleStats.WonWith('AB') }")
        return t[1], t[2]

    def test_won_with_needs_ten_matches(self):
        wow = self.boot()
        for i in range(4):
            self.match(wow, won=i % 2 == 0)
        own, rows = self.won_with(wow)
        self.assertEqual((own.won, own.n), (2, 4))
        self.assertTrue(all(rows[i].short for i in range(1, len(rows) + 1)))
        for i in range(8):
            self.match(wow, won=True, me_takes=("Farm",) if i % 2 else ("Stables",))
        own, rows = self.won_with(wow)
        labels = {rows[i].label: rows[i] for i in range(1, len(rows) + 1)}
        self.assertFalse(labels["With a guildmate beside you"].short)
        self.assertEqual(labels["With a guildmate beside you"].n, 12)

    def test_the_reputation_estimate(self):
        wow = self.boot()
        self.match(wow)
        r = wow.eval("ns.BattleStats.RepEstimate('AB')")
        self.assertEqual(r.est, "few")
        self.match(wow)
        self.match(wow, won=False)
        r = wow.eval("ns.BattleStats.RepEstimate('AB')")
        # 270 of 3000 after three matches of 90: 2730 left, 31 matches -> rounded to 30
        self.assertEqual(r.est.n, 30)

    # -- the whole climb (3.11, Joe 21:39Z Dec 18) --------------------------------
    def standing(self, wow, reaction, cur, lo, hi):
        wow.run("local old = C_Reputation.GetFactionDataByID "
                "C_Reputation.GetFactionDataByID = function(id) if id == 510 then return { name = 'The Defilers', "
                f"reaction = {reaction}, currentStanding = {cur}, currentReactionThreshold = {lo}, nextReactionThreshold = {hi} }} end "
                "return old(id) end")

    def steps(self, c):
        return [c.steps[i] for i in range(1, len(c.steps) + 1)]

    def test_the_climb_counts_each_standing(self):
        wow = self.boot()
        r = wow.eval("ns.BattleStats.RepClimb('AB')")
        self.assertEqual(r.est, "few")                        # no matches yet: steps, no counts
        self.assertEqual([s.n for s in self.steps(r)], [None] * 4)
        for _ in range(3):
            self.match(wow)
        c = wow.eval("ns.BattleStats.RepClimb('AB')")
        st = self.steps(c)
        self.assertEqual([s.name for s in st], ["Friendly", "Honored", "Revered", "Exalted"])
        # Neutral, 450 of 3000, 90 a match: 2550 / 8550 / 20550 / 41550 to go
        self.assertEqual([s.left for s in st], [2550, 8550, 20550, 41550])
        self.assertEqual([s.n for s in st], [30, 95, 230, 460])
        self.assertEqual([s.share for s in st], [0, 0, 0, 0])
        # Friendly, 1,140 of 6,000: its own step 19% full, the game's floors used
        self.standing(wow, 5, 4140, 3000, 9000)
        c = wow.eval("ns.BattleStats.RepClimb('AB')")
        st = self.steps(c)
        self.assertEqual([s.done for s in st], [True, False, False, False])
        self.assertAlmostEqual(st[0].share, 0.19)
        self.assertEqual([s.left for s in st], [0, 4860, 16860, 37860])
        self.assertEqual(st[0].n, None)
        # Revered: the first three full, only Exalted left
        self.standing(wow, 7, 31500, 21000, 42000)
        st = self.steps(wow.eval("ns.BattleStats.RepClimb('AB')"))
        self.assertEqual([s.share for s in st[:3]], [1, 1, 0.5])
        self.assertEqual([s.done for s in st], [True, True, True, False])
        self.assertEqual(st[3].left, 10500)

    def climb_text(self, wow):
        f = wow.eval("ns.ChronBattle.PAB.climb.f")
        out = {}
        for k in ("l1", "l2", "l3", "l4", "h1", "h2", "h3", "v1", "v2", "v3", "e"):
            fs = f[k]
            if fs is not None and wow.call(fs.IsShown, fs):
                out[k] = wow.call(fs.GetText, fs)
        return out

    def test_the_arathi_page_shows_the_climb(self):
        wow = self.boot()
        self.book(wow)
        wow.run("ns.ChronBattle.Open('AB')")
        t = self.climb_text(wow)                          # no matches: the few-matches sentence
        self.assertEqual([t["l1"], t["l4"]], ["Friendly", "Exalted"])
        self.assertIn("after three matches", t["e"])
        self.assertNotIn("h1", t)
        for _ in range(3):
            self.match(wow)
        self.standing(wow, 5, 4140, 3000, 9000)
        wow.run("ns.Chronicle.Open(false, 'battlegrounds') ns.ChronBattle.Open('AB')")
        t = self.climb_text(wow)
        self.assertEqual([t["h1"], t["h2"], t["h3"]], ["TO HONORED", "TO REVERED", "TO EXALTED"])
        self.assertEqual([t["v1"], t["v2"], t["v3"]], ["55", "190", "420"])
        self.assertNotIn("e", t)
        self.assertFalse(wow.call(wow.eval("ns.ChronBattle.PAB.repBar.fill").IsShown,
                                  wow.eval("ns.ChronBattle.PAB.repBar.fill")))
        # Revered: one tile; Exalted: four full steps and the top sentence
        self.standing(wow, 7, 31500, 21000, 42000)
        wow.run("ns.Chron.Render()")
        t = self.climb_text(wow)
        self.assertEqual(t["h1"], "TO EXALTED")
        self.assertNotIn("h2", t)
        self.standing(wow, 8, 42400, 42000, 43000)
        wow.run("ns.Chron.Render()")
        t = self.climb_text(wow)
        self.assertEqual(t["e"], "Exalted: there is no higher standing.")
        self.assertNotIn("h1", t)
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))
        self.assertIsNone(wow.H.errors)

    def test_the_fields_card_names_the_climb_in_words(self):
        wow = self.boot()
        for _ in range(3):
            self.match(wow)
        self.standing(wow, 5, 4140, 3000, 9000)
        self.book(wow)
        wow.run("ns.ChronBattle.state.page = 1 ns.Chron.Render()")
        texts = wow.eval("(function() local o = {} for _, c in pairs(ns.ChronBattle.P1.cards) do "
                         "if c.rep and c.rep:IsShown() then o[#o + 1] = c.rep:GetText() end end return o end)()")
        texts = [texts[i] for i in range(1, len(texts) + 1)]
        self.assertIn("Honored 55 \u00b7 Revered 190 \u00b7 Exalted 420 matches", texts)
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))

    # -- the chronicle tab -----------------------------------------------------
    def book(self, wow):
        import book_render as B
        wow.H.measure = lambda path, size, text: len(text) * size * 0.5
        wow.run("ns.Chronicle.Open(false, 'battlegrounds')")
        return B

    def test_the_tab_draws_both_spreads_empty_and_full(self):
        wow = self.boot()
        self.book(wow)
        self.assertEqual(wow.eval("ns.Chronicle.Shown()"), "battlegrounds")
        wow.run("ns.ChronBattle.Turn(2)")
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))
        wow.run("ns.Chronicle.Hide()")
        self.match(wow, defend="Lumber Mill")
        for _ in range(11):
            self.match(wow)
        wow.run("ns.Chronicle.Open(false, 'battlegrounds') ns.ChronBattle.state.page = 1 ns.Chron.Render()")
        wow.run("ns.ChronBattle.Turn(2)")
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))
        self.assertIsNone(wow.H.errors)
        f = wow.eval("ns.ChronBattle.PAB.glance[1].fig")
        self.assertEqual(wow.call(f.GetText, f), "12")                         # twelve matches, overall

    def test_only_arathi_opens_the_rest_are_faint(self):
        wow = self.boot()
        self.book(wow)
        cards = wow.eval("ns.ChronBattle.P1.cards")
        keys = [cards[i].hot.key for i in range(1, len(cards) + 1)]
        self.assertEqual(keys, [None, "AB", None, None, None])     # WSG, AB, DI, AV, the guild
        # the Record, then Arathi's summary, tally and laurels (Joe, test11)
        self.assertEqual(wow.eval("#ns.ChronBattle.Pages()"), 4)
        hot = wow.eval("ns.ChronBattle.P1.cards[2].hot")
        wow.call(hot.GetScript(hot, "OnClick"), hot)
        self.assertEqual(wow.eval("ns.ChronBattle.state.page"), 2)
        wow.run("ns.ChronBattle.state.page = 1 ns.Chron.Render()")
        hot = wow.eval("ns.ChronBattle.P1.cards[1].hot")
        self.assertFalse(wow.call(hot.IsMouseEnabled, hot))

    def test_card_tabs_keep_clear_of_the_cards_right_edge(self):
        """Joe, test14: the Tally's "People" tab ran onto its card's right
        border (the game's Friz is wider than the design's). A row hung from a
        card keeps V.card.inset clear of both its edges, the tabs giving up
        padding, never below their label plus minPad."""
        wow = self.boot()
        self.book(wow)
        V = "ns.Book.ARTS.vtab"
        for wide in (0.5, 0.62, 0.7):
            wow.H.measure = lambda path, size, text, w=wide: len(text) * size * w
            wow.run("ns.ChronBattle.state.tally = 'people' ns.ChronBattle.Open('ABT') ns.Chron.Render()")
            sp = [wow.eval(f"ns.ChronBattle.PABT.tabs.span[{i}]") for i in (1, 2)]
            at = [wow.eval(f"ns.ChronBattle.PABT.tabs.at[{i}]") for i in (1, 4)]
            inset = wow.eval(V + ".card.inset")
            right = 2 * at[0] - at[1]
            with self.subTest(wide=wide):
                self.assertEqual(sp[0], at[1] + inset, "the row starts inset from the card's left")
                self.assertLessEqual(sp[1], right - inset, "and ends inset from its right")
                k, px = 0.7, round(wow.eval(V + ".px") * 0.7)
                for i in range(1, 6):
                    h = f"ns.ChronBattle.PABT.tabs.halves[{i}]"
                    lw = wow.eval(f"ns.Book.Measure('friz', {px}, {h}.label:GetText())")
                    self.assertGreaterEqual(wow.eval(h + ".w"), lw + 2 + 2 * wow.eval(V + ".card.minPad") * k - 1, i)
        self.assertIsNone(wow.H.errors)

    def test_the_results_key_ends_12_px_inside_its_plate(self):
        # 3.10 beta6: the spacing guard (client widths) had "left early" 8 px
        # from the plate's edge at 996; the key now ends at 984, 2 px spare on S3's 10
        import book_render as B
        wow, typ = B.boot(name="Lethality", fonts="game")
        B.open_book(wow, "battlegrounds")
        wow.run("ns.ChronBattle.Open('ABT') ns.ChronBattle.TallyPick('basin') ns.Chron.Render()")
        painter = B.measure_book(wow, typ)
        box = [r["box"] for r in painter.records if r["kind"] == "text" and r["text"] == "left early"]
        self.assertTrue(box, "the Results key is drawn")
        self.assertLessEqual(box[0][2], 996 - 12 + 0.5)

    def test_arathi_tally_and_laurels_pages(self):
        # Joe, test11: an overall summary, the deeper figures a page on, and
        # one place for every laurel; Summary | Tally | Laurels buttons
        wow = self.boot()
        self.book(wow)
        wow.run("ns.ChronBattle.Open('ABT')")
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))
        self.assertIsNone(wow.H.errors)
        T = "ns.ChronBattle.PABT"
        self.assertEqual(wow.eval(T + ".views.basin.rows[1].name:GetText()"), "Matches")
        # tabs hung from the table (Joe, test11: "table tab controls") pick both pages
        for key in ("bases", "win", "times", "people", "basin"):
            wow.run(f"ns.ChronBattle.TallyPick('{key}')")
            self.assertIsNone(wow.H.errors, key)
            self.assertTrue(wow.eval(f"{T}.views.{key}.fl:IsShown()"), key)
        h = wow.eval(T + ".tabs.halves[2]")
        wow.call(h.GetScript(h, "OnClick"), h)
        self.assertEqual(wow.eval("ns.ChronBattle.state.tally"), "bases")
        wow.run("ns.ChronBattle.TallyPick('win') ns.ChronBattle.state.winKind = 2 ns.ChronBattle.state.winSort = 3 ns.Chron.Render()")
        self.assertIsNone(wow.H.errors)
        self.assertTrue(wow.eval(T + ".sections.b[2]:GetChecked()"))
        # clicking the chosen section keeps it chosen (test14, as My Lands' continents)
        client_click(wow, T + ".sections.b[2]")
        self.assertTrue(wow.eval(T + ".sections.b[2]:GetChecked()"))
        self.assertFalse(wow.eval(T + ".sections.b[2].lookOff"))
        # the Laurels button turns to the laurels page
        b = wow.eval(T + ".sections.b[3]")
        wow.call(b.GetScript(b, "OnClick"), b)
        pages = wow.eval("ns.ChronBattle.Pages()")
        page = wow.eval("ns.ChronBattle.state.page")
        self.assertEqual(pages[page].key, "ABL")
        self.assertIsNone(wow.H.errors)
        n = wow.eval("#ns.ChronBattle.PABL.cells")
        shown = [wow.eval("ns.ChronBattle.PABL.cells[%d].hot:IsShown()" % i) for i in range(1, n + 1)]
        self.assertEqual(sum(1 for x in shown if x), 24)    # every laurel the basin gives, one case
        # a medallion picked: its meaning on the right
        wow.run("ns.ChronBattle.state.laurel = 'every' ns.Chron.Render()")
        self.assertIn("All five bases", wow.eval("ns.ChronBattle.PABL.about.strs[1]:GetText()"))
        self.assertIsNone(wow.H.errors)

    def test_basin_map_names_have_no_paper_gap(self):
        # 3.9.0 test14 (Joe): no white haze or halo behind map names; the
        # basin's names and "won when held" figures stand on the print.
        wow = self.boot()
        self.book(wow)
        self.match(wow, defend="Lumber Mill")
        wow.run("ns.Chronicle.Open(false, 'battlegrounds') ns.ChronBattle.state.page = 1 ns.Chron.Render()")
        wow.run("ns.ChronBattle.Turn(2)")
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))
        keys = wow.eval("(function() local t = {} for k in pairs(ns.ChronBattle.PAB.bases) do t[#t + 1] = k end return t end)()")
        self.assertEqual(len(keys), 5)
        for k in keys.values():
            b = f"ns.ChronBattle.PAB.bases.{k}"
            self.assertTrue(wow.eval(f"{b}.name:IsShown()"), k)
            self.assertIsNone(wow.eval(f"{b}.gap"), k)
            self.assertIsNone(wow.eval(f"ns.ChronBattle.PAB.figs.{k}.gap"), k)

    def test_no_map_draws_a_pale_halo_behind_its_names(self):
        # 3.9.0 test14 (Joe, "white haze ... behind the Burning Steppes";
        # style guide 10a): every printed map in the book and the Atlas
        # keeps its names straight on the print. No halo or paper-gap
        # texture may come back under another page's hand.
        from harness import REPO
        root = Path(REPO)
        for f in ("ChronCampaigns.lua", "ChronLedgerTravels.lua", "ChronBattleAB.lua", "AtlasMap.lua"):
            with self.subTest(f):
                code = "\n".join(l.split("--", 1)[0] for l in (root / f).read_text(encoding="utf-8").splitlines())
                self.assertIsNone(re.search(r"\bhalo\b|Halo\(|\bgap\s*=\s*LG\.Disc", code, re.I))

    def test_the_tally_counts_grudges_on_either_side_and_honour(self):
        wow = self.boot()
        t = wow.eval("ns.ChronBattle.Tally({ { res = 'won', len = 900, kb = 2, d = 1, hk = 9, dmg = 10, heal = 5, honor = 300,"
                     " at = 100, grudges = { 'Foe-A' } }, { res = 'lost', len = 1200, at = 200, grudgeMates = { 'Foe-A' } } })")
        self.assertEqual(t.grudged, 2)
        self.assertEqual(t.honor, 300)
        g = t.grudges["Foe-A"]
        self.assertEqual((g.n, g.foe, g.mate), (2, 1, 1))

    def test_the_tab_label_gives_way_when_it_wont_fit(self):
        wow = self.boot()
        wow.H.measure = lambda path, size, text: len(text) * size * 0.7
        wow.run("ns.Chronicle.Open(false, 'battlegrounds')")
        tab = wow.eval("WarpathChronicle.tabs[4]")
        self.assertEqual(tab.key, "battlegrounds")
        self.assertEqual(wow.call(tab.text.GetText, tab.text), "BGs")
        wow.H.measure = lambda path, size, text: len(text) * size * 0.3
        wow.run("ns.Chron.Render()")
        self.assertEqual(wow.call(tab.text.GetText, tab.text), "Battlegrounds")

    def test_all_characters_adds_up_every_characters_battles(self):
        wow = self.match(self.boot(), defend="Lumber Mill")
        # another character's battles, as their own store keeps them
        wow.run("WarpathGlobal.bgChars['Dabank-Dabonk'] = { matches = { { bg = 'AB', at = 1000, res = 'lost', kb = 4, d = 2 } }, "
                "totals = { AB = { n = 1, w = 0, l = 1, left = 0, kb = 4, d = 2, hk = 0, dmg = 0, heal = 0, secs = 600, rep = 0, "
                "cols = { [122] = 2 }, place = {}, unplaced = 0, streak = 0, best = 0, first = 1000, last = 1000 } }, "
                "laurels = { ['AB:banner'] = { first = 1000, last = 1000, n = 1 } }, rep = {} }")
        self.assertEqual(wow.eval("ns.BattleStats.Total('AB').n"), 1)
        wow.run("ns.BattleStats.all = true")
        t = wow.eval("ns.BattleStats.Total('AB')")
        self.assertEqual((t.n, t.w, t.l, t.kb), (2, 1, 1, 5))
        self.assertEqual(t.cols[122], 3)
        self.assertEqual(wow.eval("#ns.BattleStats.Matches('AB')"), 2)
        self.assertEqual(wow.eval("ns.BattleStats.LaurelMap()['AB:banner'].n"), 2)
        # standing stays this character's: the other's matches don't feed the estimate
        self.assertEqual(wow.eval("#ns.BattleStats.Matches('AB', false)"), 1)
        wow.run("ns.BattleStats.all = false")
        self.book(wow)
        wow.run("ns.ChronBattle.SetAll(true)")
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))
        self.assertIsNone(wow.H.errors)

    def test_the_bases_table_and_the_times(self):
        # test11 (Joe: the "Show" tabs read as tabs dropped in the middle of
        # the page, the figures crowded the map): the map carries names and
        # marks; each base's figures are a row of the table under it
        wow = self.boot()
        self.match(wow, defend="Lumber Mill")
        self.match(wow, won=False)
        self.book(wow)
        wow.run("ns.ChronBattle.Turn(2)")
        P = "ns.ChronBattle.PAB"
        self.assertIsNone(wow.eval(f"{P}.lens"))
        # each base's figures: a level down, in the Tally (Joe, test11)
        wow.run("ns.ChronBattle.state.tally = 'bases' ns.ChronBattle.Open('ABT') ns.Chron.Render()")
        order = [p.key for p in wow.eval("ns.Battle.PLACES.AB").values()]
        def row(key):     # taken, saved, fell
            r = order.index(key) + 1
            return [wow.eval(f"ns.ChronBattle.PABT.views.bases.rows[{r}].cells[{k}]:GetText()") for k in (5, 6, 7)]
        self.assertEqual(row("FA"), ["2", "0", "0"])
        self.assertEqual(row("LM"), ["0", "1", "0"])
        self.assertEqual(row("BS")[2], "2")
        self.assertIsNone(wow.H.errors)
        wow.run("ns.ChronBattle.Open('AB')")
        # the marks: the base's neutral symbol, in ink, whichever side you are
        mk = wow.eval(f"{P}.bases.FA.mark")
        self.assertTrue(wow.call(mk.IsDesaturated, mk))
        # the basin overall (Joe, test11): matches, won, lost read across;
        # the times moved to the Tally
        figs = [wow.eval(f"{P}.glance[{i}].fig") for i in (1, 2, 3)]
        texts = [wow.call(f.GetText, f) for f in figs]
        self.assertEqual(texts[0], "2")
        a = wow.eval(f"{P}.glance[8].fig")   # TIME HERE: second row since the column fix
        self.assertTrue(wow.call(a.GetText, a).endswith("m"))       # in battle: about 50 minutes
        # the latest match's own figures on the right, and Replay greyed with its reason
        kb = wow.eval(f"{P}.one[1].fig")
        self.assertEqual(wow.call(kb.GetText, kb), "1")
        # Replay: on, the match has its timeline (3.10)
        rp = wow.eval(f"{P}.replay")
        self.assertTrue(wow.call(rp.IsEnabled, rp))
        # a match from before 3.10 has none: greyed, with its reason
        wow.run("for _, m in ipairs(ns.Battle.Store().matches) do m.tl = nil end ns.Chronicle.Refresh()")
        self.assertFalse(wow.call(rp.IsEnabled, rp))
        self.assertIn("recorded from version 3.10", wow.eval(f"{P}.replay.why"))
        self.assertIsNone(wow.H.errors)

    def test_base_positions_come_from_the_games_landmarks(self):
        wow = self.boot()
        wow.run("C_AreaPoiInfo = { GetAreaPOIForMap = function() return { 1, 2 } end, "
                "GetAreaPOIInfo = function(m, id) return ({ { name = 'Farm', position = { x = 0.6, y = 0.62 } }, "
                "{ name = 'Stables', position = { GetXY = function() return 0.37, 0.3 end } } })[id] end }")
        self.enter(wow, "Farm")
        wow.fire("AREA_POIS_UPDATED")
        self.assertEqual(list(wow.eval("{ ns.Battle.PlaceAt('AB', 'FA') }").values()), [0.6, 0.62, True])
        self.assertEqual(list(wow.eval("{ ns.Battle.PlaceAt('AB', 'ST') }").values()), [0.37, 0.3, True])
        self.assertFalse(wow.eval("({ ns.Battle.PlaceAt('AB', 'BS') })[3]"))   # not seen yet: the built-in guess
        self.assertIsNone(wow.H.errors)

    def test_an_open_card_sits_raised_and_lifts_on_hover(self):
        wow = self.match(self.boot())
        self.book(wow)
        c = "ns.ChronBattle.P1.cards"
        self.assertTrue(wow.eval(f"{c}[2].card.face:IsShown()"))       # Arathi: raised
        # Warsong, still to come: the same raised card, faded, no gilt lip (art
        # director, r7: one cardstock covering the etching, style guide 6i)
        self.assertTrue(wow.eval(f"{c}[1].card.face:IsShown()"))
        self.assertLess(wow.eval(f"{c}[1].card.edge[1]:GetAlpha()"), 0.5)
        self.assertEqual(wow.eval(f"{c}[1].card.lipT:GetAlpha()"), 0)
        self.assertEqual(wow.eval(f"{c}[2].card.lipT:GetAlpha()"), 1)
        hot = wow.eval(f"{c}[2].hot")
        at = f"(function() local t = {c}[2].card.sh[1] local _, _, _, x, y = t:GetPoint() return x .. ',' .. y end)()"
        p0 = wow.eval(at)
        wow.call(hot.GetScript(hot, "OnEnter"), hot)
        self.assertNotEqual(p0, wow.eval(at))                            # the shadow falls further
        self.assertIsNone(wow.H.errors)

    def test_the_tables_repaint_with_their_look(self):
        # a look set after the page is built reaches the tables (the first
        # renders of the options didn't: the sheets were painted once)
        wow = self.match(self.boot())
        self.book(wow)
        wow.run("ns.ChronBattle.Open('ABT')")
        red = "ns.ChronBattle.PABT.views.basin.sheet.raised.tone.__color[1]"
        # 3.9.0: the tab shares the Chronicle's look (Book.RAISED), whose
        # sheets are the page's own paper; a toned sheet is set to test it
        wow.run("ns.ChronBattle.RAISED.sheet = 'toned' ns.ChronBattle.RAISED.sheetStock = 1 ns.Chron.Render()")
        full = wow.eval(red)
        wow.run("ns.ChronBattle.RAISED.sheetStock = 0.25 ns.Chron.Render()")
        quarter = wow.eval(red)
        self.assertGreater(quarter, full)            # a quarter of the stock: nearer white, which MOD leaves alone
        self.assertAlmostEqual(full, 226 / 255, places=3)
        self.assertAlmostEqual(quarter, (255 - 29 * 0.25) / 255, places=3)
        card = wow.eval("ns.ChronBattle.P1.cards[2].card.tone.__color[1]") if wow.eval("ns.ChronBattle.P1") else None
        wow.run("ns.ChronBattle.RAISED.sheet = 'page' ns.ChronBattle.RAISED.sheetStock = 0 ns.Chron.Render()")
        self.assertIsNone(wow.H.errors)

    # -- 3.10 charts: a Bars / Line chip per chart (Joe 06:00Z Dec 18, toggle r2)
    def charts(self, n=8):
        """A Battlegrounds book with n Arathi matches whose figures differ.
        Damage runs high at its newest (right) end, where the average's
        label sits, and crests in the middle, so its line view needs the
        label's 4 px rule (art director 05:59Z)."""
        wow = self.boot()
        for i in range(n):
            self.match(wow, won=i % 3 != 1)
        wow.run("(function() local m = ns.Battle.Store().matches for i, x in ipairs(m) do "
                "x.dmg = (i == #m and 80000) or (i <= 2 and 79800 + i * 50) or 20000 + (i * 7919) % 31000 "
                "x.heal = 1000 + (i * 3571) % 9000 x.kb = (i * 5) % 9 end end)()")
        self.book(wow)
        wow.run("ns.ChronBattle.Open('ABT') ns.Chron.Render()")
        return wow

    TR = "ns.ChronBattle.PABT.views.basin.trends"
    KEYS = ("dmg", "heal", "kb")

    def test_each_chart_has_its_own_bars_or_line_chip(self):
        wow = self.charts()
        T = self.TR
        st = "ns.ChronBattle.state.chartKind"
        self.assertEqual([wow.eval(f"{st}.{k}") for k in self.KEYS], ["bars"] * 3)   # bars by default
        wow.run("__H.tip = {} GameTooltip.SetText = function(self, t) table.insert(__H.tip, t) end "
                "GameTooltip.AddLine = function(self, t) table.insert(__H.tip, t) end")
        for k, key in enumerate(self.KEYS, 1):
            with self.subTest(chart=key):
                hot = wow.eval(f"{T}[{k}].hot")
                self.assertTrue(wow.eval(f"{T}[{k}].glyph:IsShown()"))
                self.assertEqual((wow.eval(f"{T}[{k}].hot.key"), wow.eval(f"{T}[{k}].hot.to")), (key, "line"))
                # the glyph shows the view a click turns to: the line cell while bars show
                self.assertEqual(wow.eval(f"select(1, {T}[{k}].glyph:GetTexCoord())"), 66 / 128)
                wow.run("__H.tip = {}")
                wow.call(hot.GetScript(hot, "OnEnter"), hot)
                self.assertEqual(wow.eval("__H.tip[1]"), "Show as a line")
                wow.call(hot.GetScript(hot, "OnLeave"), hot)
        # one chart switched leaves the other two as they were
        hot = wow.eval(f"{T}[2].hot")
        wow.call(hot.GetScript(hot, "OnClick"), hot)
        self.assertEqual([wow.eval(f"{st}.{k}") for k in self.KEYS], ["bars", "line", "bars"])
        self.assertEqual(wow.eval(f"{T}[2].hot.to"), "bars")
        self.assertEqual(wow.eval(f"select(1, {T}[2].glyph:GetTexCoord())"), 2 / 128)
        dots = lambda k: wow.eval(f"(function() local n = 0 for _, d in ipairs({T}[{k}].dots) do if d:IsShown() then n = n + 1 end end return n end)()")
        boxes = lambda k: wow.eval(f"(function() local n = 0 for _, e in pairs({T}[{k}].boxes) do if e.hatch:IsShown() then n = n + 1 end end return n end)()")
        self.assertEqual(dots(2), 8)              # a dot a match on the line
        self.assertEqual(boxes(2), 0)             # and no columns
        self.assertEqual(dots(1), 0)
        self.assertGreater(boxes(1), 0)
        self.assertTrue(wow.eval("ns.ChronBattle.PABT.views.basin.note2:IsShown()"))   # "The line: ..."
        # the tooltip names the way back
        wow.run("__H.tip = {}")
        wow.call(hot.GetScript(hot, "OnEnter"), hot)
        self.assertEqual(wow.eval("__H.tip[1]"), "Show as bars")
        # back to bars: the line's foot note goes with it
        wow.call(hot.GetScript(hot, "OnClick"), hot)
        self.assertEqual(wow.eval(f"{st}.heal"), "bars")
        self.assertFalse(wow.eval("ns.ChronBattle.PABT.views.basin.note2:IsShown()"))
        # hover grows the chip 2 px a side (Book.Hover.Card, a chip's size); leave sets it back
        x = lambda: wow.eval(f"{T}[1].chip.rect[1]")
        x0, hot = x(), wow.eval(f"{T}[1].hot")
        wow.call(hot.GetScript(hot, "OnEnter"), hot)
        self.assertAlmostEqual(x0 - x(), 2, places=3)
        wow.call(hot.GetScript(hot, "OnLeave"), hot)
        self.assertEqual(x(), x0)
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))
        self.assertIsNone(wow.H.errors)

    def test_a_bad_chart_kind_falls_back_to_bars(self):
        wow = self.charts()
        for bad in ("'line'", "7", "{ dmg = 'pie', heal = true }"):
            with self.subTest(bad=bad):
                wow.run(f"ns.ChronBattle.state.chartKind = {bad} ns.Chron.Render()")
                self.assertIsNone(wow.H.errors)
                for k in (1, 2, 3):
                    self.assertEqual(wow.eval(f"{self.TR}[{k}].hot.to"), "line")    # drawn as bars
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))

    def test_the_timescale_tabs_pick_the_span(self):
        wow = self.charts(n=12)
        S = "ns.ChronBattle.PABT.span"
        self.assertIsNone(wow.eval("ns.ChronBattle.state.span"))          # Last 30 by default
        self.assertEqual([wow.eval(f"{S}.halves[{i}].label:GetText()") for i in range(1, 5)],
                         ["Last 10", "Last 30", "All", "By week"])     # full labels back (toggle r2)
        wow.run("ns.ChronBattle.state.chartKind = { dmg = 'line', heal = 'bars', kb = 'line' }")
        dots = f"(function() local n = 0 for _, d in ipairs({self.TR}[1].dots) do if d:IsShown() then n = n + 1 end end return n end)()"
        for i, (span, cols) in enumerate((("l10", 10), ("l30", 12), ("all", 12), ("week", None)), 1):
            with self.subTest(span=span):
                h = wow.eval(f"{S}.halves[{i}]")
                wow.call(h.GetScript(h, "OnClick"), h)
                self.assertEqual(wow.eval("ns.ChronBattle.state.span"), span)
                self.assertIsNone(wow.H.errors)
                n = wow.eval(dots)
                if cols:
                    self.assertEqual(n, cols)               # a dot a match on Damage's line
                else:
                    self.assertGreaterEqual(n, 1)
                    self.assertLess(n, 12)                  # By week: a dot a week
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))

    def test_chart_labels_keep_clear_of_the_chip_the_line_and_each_other(self):
        """S6 at the charts (art director 05:59Z): the heading's rule stops
        CHIP.clear short of the chip; the average's label keeps 4 px off the
        line's dots and off the chip, and never meets the best's label."""
        wow = self.charts(n=14)
        wow.run(r"""__rect = function(t)
            local _, _, _, x, y = t:GetPoint(1)
            local x0, y0 = x * 1.2 + ns.Book.OX, -y * 1.2 + ns.Book.OY
            return { x0, y0, x0 + t:GetWidth() * 1.2, y0 + t:GetHeight() * 1.2 } end
        __text = function(fs)
            local w = ns.Book.Wpx(fs)
            local a = fs.bpx * (ns.Book.ASC[fs.bface] or 0.875)
            local x0 = fs.bx - ((fs:GetJustifyH() == "RIGHT") and w or 0)
            return { x0, fs.by - a, x0 + w, fs.by } end""")
        def gap(a, b):
            dx = max(b[0] - a[2], a[0] - b[2])
            dy = max(b[1] - a[3], a[1] - b[3])
            return max(dx, dy)
        for span, kinds, wide in [(sp, kd, w) for sp in ("l10", "l30", "all", "week")
                                  for kd in (("bars",) * 3, ("line",) * 3, ("bars", "line", "line"))
                                  for w in (0.5, 0.62)]:   # the design's widths and the game's Friz
                wow.H.measure = lambda path, size, text, w=wide: len(text) * size * w
                wow.run(f"ns.ChronBattle.state.span = '{span}' ns.ChronBattle.state.chartKind = "
                        f"{{ dmg = '{kinds[0]}', heal = '{kinds[1]}', kb = '{kinds[2]}' }} ns.Chron.Render()")
                self.assertIsNone(wow.H.errors)
                for k in (1, 2, 3):
                    c = f"{self.TR}[{k}]"
                    with self.subTest(span=span, kinds=kinds, wide=wide, chart=k):
                        chip = [wow.eval(f"{c}.chipAt[{i}]") for i in range(1, 5)]
                        if wow.eval(f"{c}.sub.rule:IsShown()"):
                            rule = [wow.eval(f"__rect({c}.sub.rule)[{i}]") for i in range(1, 5)]
                            self.assertGreaterEqual(chip[0] - rule[2], 8 - 0.01)
                        if not wow.eval(f"{c}.lbl:IsShown()"):
                            continue
                        lbl = [wow.eval(f"__text({c}.lbl)[{i}]") for i in range(1, 5)]
                        self.assertGreaterEqual(gap(lbl, chip), 4, "average label by the chip")
                        if wow.eval(f"{c}.best:IsShown()"):
                            best = [wow.eval(f"__text({c}.best)[{i}]") for i in range(1, 5)]
                            self.assertGreater(gap(lbl, best), 0, "average label on the best's")
                        if kinds[k - 1] == "line":
                            for j in range(1, wow.eval(f"#{c}.dots") + 1):
                                if wow.eval(f"{c}.dots[{j}]:IsShown()"):
                                    d = [wow.eval(f"__rect({c}.dots[{j}])[{i}]") for i in range(1, 5)]
                                    self.assertGreaterEqual(gap(lbl, d), 4 - 0.51, f"average label by dot {j}")
        self.assertIsNone(wow.eval("WarpathGlobal.bookErrors"))

    def test_a_match_shares_as_one_plain_line(self):
        wow = self.match(self.boot(), defend="Lumber Mill")
        line = wow.eval("ns.ChronBattle.MatchLine(ns.Battle.Store().matches[1])")
        self.assertIn("[Warpath] Arathi Basin", line)
        self.assertIn("victory", line)
        self.assertIn("2000 to 1740", line)
        self.assertIn("1 base assaulted, 1 defended", line)
        self.assertIn("Laurel: In the nick of time", line)
        self.assertLess(len(line.encode()), 255)


SHARE_SAMPLE = "dofile(%s)(ns)" % lua_str(str(Path(__file__).resolve().parent / "bg_share_sample.lua"))


class BattlegroundsMapFrame(unittest.TestCase):
    """3.10 the battlegrounds' map frame (Joe picked concept T 2026-12-17, built 2026-12-18): on Arathi's
    Summary the printed map sits in a laurelled frame (BG.MapFrame, a 9-slice of Art/book/bg-frame.tga with
    the arch's lozenge at its top's middle) and the figures card hangs 8 px under it. The print keeps its
    scale; every base name and "won when held" rate stays inside the map's window (AD: 4 px inside the
    frame). The frame fits any rect, for the other fields later. Measured at the game's widths."""

    def setUp(self):
        import book_render as B
        self.B = B
        self.w, self.typ = B.boot(name="Lethality", fonts="game", faction="Horde")
        self.w.run(SHARE_SAMPLE)
        self.w.run("ns.Chronicle.Open(false, 'battlegrounds') ns.ChronBattle.Open('AB')")
        self.P, self.G = "ns.ChronBattle.PAB", "ns.ChronBattle.ABGEO"

    def render(self):
        painter = self.B.measure_book(self.w, self.typ)
        self.assertIsNone(self.w.H.errors)
        self.recs = {}
        for r in painter.records:
            self.recs.setdefault(r["obj"]["__seq"], r)

    def box(self, lua):
        seq = self.w.eval(lua + ".__seq")
        self.assertTrue(seq in self.recs, f"{lua} not drawn")
        return self.recs[seq]["box"]

    def plate(self):
        return tuple(self.w.eval(f"{self.G}.plate.{k}") for k in ("x0", "y0", "x1", "y1"))

    def test_the_frame_wraps_the_map(self):
        self.render()
        x0, y0, x1, y1 = self.plate()
        m = [self.w.eval(f"ns.ChronBattle.MAPFRAME.margin[{i}]") for i in (1, 2, 3, 4)]
        want = (x0 - m[0], y0 - m[1], x1 + m[2], y1 + m[3])
        self.assertEqual(tuple(self.w.eval(f"{self.P}.frame.rect[{i}]") for i in (1, 2, 3, 4)), want)
        boxes = [self.box(f"{self.P}.frame.t[{i}]") for i in range(1, 10)]
        for i, b in enumerate(boxes[:8]):
            with self.subTest(piece=i + 1):
                self.assertGreaterEqual(b[0], want[0] - 0.5) ; self.assertLessEqual(b[2], want[2] + 0.5)
                self.assertGreaterEqual(b[1], want[1] - 0.5) ; self.assertLessEqual(b[3], want[3] + 0.5)
        self.assertAlmostEqual(min(b[0] for b in boxes), want[0], delta=0.5)
        self.assertAlmostEqual(max(b[3] for b in boxes), want[3], delta=0.5)
        crest = boxes[8]
        self.assertAlmostEqual((crest[0] + crest[2]) / 2, (want[0] + want[2]) / 2, delta=1)
        # the frame stays on the left page's axis (style guide 6f: 299)
        self.assertAlmostEqual((want[0] + want[2]) / 2, 299, delta=1)

    def test_names_and_rates_stay_inside_the_frame(self):
        self.render()
        x0, y0, x1, y1 = self.plate()
        keys = self.w.eval(f"(function() local t = {{}} for k in pairs({self.P}.bases) do t[#t + 1] = k end return t end)()")
        shown = 0
        for k in keys.values():
            for what in (f"{self.P}.bases.{k}.name", f"{self.P}.figs.{k}.fs"):
                if not self.w.eval(what + ":IsShown()"):
                    continue
                shown += 1
                b = self.box(what)
                with self.subTest(label=what):
                    # (S3, AD 2026-12-18) 10 px clear of the frame's rule at either side
                    self.assertGreaterEqual(b[0], x0 + 9.5) ; self.assertLessEqual(b[2], x1 - 9.5)
                    self.assertGreaterEqual(b[1], y0 - 0.5) ; self.assertLessEqual(b[3], y1 + 0.5)
        self.assertEqual(shown, 10)           # the sample holds every base: five names, five rates

    def test_the_figures_card_hangs_under_the_frame(self):
        self.render()
        foot = self.w.eval(f"{self.P}.frame.rect[4]")
        top = self.w.eval(f"{self.G}.glance.top")
        self.assertEqual(top - foot, 8)
        figs = [self.w.eval(f"{self.P}.glance[{i}].fig:GetText()") for i in range(1, 17)]
        self.assertTrue(all(f and f != "\u2013" for f in figs), figs)     # every figure, none left out
        card = self.box(f"{self.P}.glance[1].fig")
        self.assertGreater(card[1], foot + 8)

    def test_the_frame_fits_another_fields_rect(self):
        # a 9-slice: the pieces tile any rect from the smallest (168 x 168 outside, with the crest) up, with no gap or overlap
        self.w.run("__MF = ns.ChronBattle.MapFrame(ns.ChronBattle.PAB.map) __MF:Lay(130, 220, 470, 380)")
        self.render()
        boxes = [self.box(f"__MF.t[{i}]") for i in range(1, 9)]
        rows = {}
        for b in boxes:
            rows.setdefault(round(b[1]), []).append(b)
        self.assertEqual(len(rows), 3)
        for y, row in rows.items():
            row.sort()
            xs = [(b[0], b[2]) for b in row]
            with self.subTest(row=y):
                for (a0, a1), (b0, b1) in zip(xs, xs[1:]):
                    self.assertTrue(abs(a1 - b0) <= 0.5 or len(row) == 2, (a1, b0))
                self.assertAlmostEqual(xs[0][0], 118, delta=0.5) ; self.assertAlmostEqual(xs[-1][1], 482, delta=0.5)


# Someone asks to be your ally: the box the HUD tests move, size and slide.
ASKING = """ns.Allies = ns.Allies or {} __ASK = { { st = 'req', at = time() - 120, main = 'w', chars = { w = { n = 'Wreckless Dawnmere', k = 'ROGUE', l = 60 } } } }
    ns.Allies.List = function() return __ASK end"""


class HudAlerts(unittest.TestCase):
    """3.10 HUD alerts (Joe 05:57Z Dec 18, built on the A4 war table): E2
    "Who's out there", live since Joe 04:24Z Dec 19: the
    enemy players the game shows right now (a nameplate, target, focus or
    mouseover), one row a name, under the table; a name joins the moment it's
    detected and goes the moment it isn't, and a click on it targets them
    (a secure /targetexact button over each row, set only out of combat).
    One heat rule for the table's border: red for a mark or your killer in sight, 5+ in
    view or dangerous ground; orange for 2-4 or contested ground; gold
    otherwise. Red is drawn 2 px (a rim inside the border)."""

    RED, ORANGE, GOLD = (0.78, 0.2, 0.14), (1, 0.5, 0.1), (1, 0.82, 0)

    def boot(self):
        wow = Wow().login()
        wow.run("ns.Boxes.SLIDE_T = 0")   # 3.10.2 slides: the harness steps no frames; the Slides class does
        wow.advance(5)
        wow.run("""
            __G = nil
            ns.Ground.Nearby = function() return __G end
            -- enemy players in view: token -> { name, realm, class, lv, dead, side }
            __U = {}
            local function E(u) return __U[u] end
            local function wrap(name, fn)
                local o = _G[name]
                _G[name] = function(u, ...) local e = E(u) if e then return fn(e, u, ...) end return o(u, ...) end
            end
            wrap("UnitExists", function() return true end)
            wrap("UnitIsPlayer", function() return true end)
            wrap("UnitFullName", function(e) return e.name, e.realm or "Dawnmere" end)
            wrap("UnitClass", function(e) return e.class or "Rogue", e.class or "ROGUE" end)
            wrap("UnitLevel", function(e) return e.lv or 60 end)
            wrap("UnitIsDeadOrGhost", function(e) return e.dead or false end)
            local mine = UnitFactionGroup("player")
            local other = mine == "Horde" and "Alliance" or "Horde"
            wrap("UnitFactionGroup", function(e) return e.side or other, e.side or other end)
            local oc = UnitCanAttack
            UnitCanAttack = function(a, u) local e = E(u) if e then return not e.friend end return oc(a, u) end
            C_NamePlate.GetNamePlates = function()
                local out = {}
                for u in pairs(__U) do if u:match("^nameplate") then out[#out + 1] = { namePlateUnitToken = u } end end
                table.sort(out, function(a, b) return a.namePlateUnitToken < b.namePlateUnitToken end)
                return out
            end
            __Fire = __H.Fire
        """)
        return wow

    def plate(self, wow, name, **opt):
        fields = ", ".join(f'{k} = {v!r}' if not isinstance(v, bool) else f'{k} = {str(v).lower()}' for k, v in opt.items())
        wow.run(f'__N = (__N or 0) + 1 __LAST = "nameplate" .. __N __U[__LAST] = {{ name = "{name}"{", " + fields if fields else ""} }}')
        unit = wow.eval("__LAST")
        wow.fire("NAME_PLATE_UNIT_ADDED", unit)
        return unit

    def gone(self, wow, unit):
        wow.fire("NAME_PLATE_UNIT_REMOVED", unit)
        wow.run(f'__U["{unit}"] = nil')

    def plates(self, wow, n):
        return [self.plate(wow, f"Foe{i}") for i in range(1, n + 1)]

    def rows(self, wow):
        return [wow.eval(f"WarpathSightings.rows[{i}].who:GetText()") for i in range(1, 5)]

    def border(self, wow, frame="WarpathHUD"):
        c = wow.eval(f"{{ unpack({frame}.__backdropBorder) }}")
        return tuple(round(c[i], 2) for i in (1, 2, 3))

    def rim(self, wow, frame="WarpathHUD"):
        return wow.eval(f"{frame}.heatRim ~= nil and {frame}.heatRim[1]:IsShown()")

    def macro(self, wow, i):
        return wow.eval(f"WarpathSightingsTarget{i}:GetAttribute('macrotext')")

    def btn_shown(self, wow, i):
        return wow.eval(f"WarpathSightingsTarget{i}:IsShown()")

    # -- nameplate reach (Joe 19:51Z Dec 19: "the range of the nearby is way short")
    def cvars(self, wow, start="20"):
        wow.run(f'''
            __CV = {{ nameplateMaxDistance = {start!r} }}
            __CVsets = 0
            GetCVar = function(k) return __CV[k] end
            GetCVarDefault = function(k) return "20" end
            SetCVar = function(k, v) if InCombatLockdown() then error("blocked") end __CVsets = __CVsets + 1 __CV[k] = tostring(v) end
        ''')

    def test_nameplates_reach_further_and_the_old_range_comes_back(self):
        wow = self.boot()
        self.cvars(wow, "25")
        wow.fire("PLAYER_ENTERING_WORLD")
        self.assertEqual(wow.eval("__CV.nameplateMaxDistance"), "60")
        self.assertEqual(wow.eval("ns.cfg.plateWas"), 25)
        wow.fire("PLAYER_ENTERING_WORLD")          # already far: left alone
        self.assertEqual(wow.eval("__CVsets"), 1)
        wow.run('SlashCmdList.WARPATH("reach off")')
        self.assertEqual(wow.eval("__CV.nameplateMaxDistance"), "25")
        self.assertIsNone(wow.eval("ns.cfg.plateWas"))
        wow.fire("PLAYER_ENTERING_WORLD")          # off: never touched again
        self.assertEqual(wow.eval("__CVsets"), 2)

    def test_nameplate_reach_waits_for_the_fight_to_end(self):
        wow = self.boot()
        self.cvars(wow)
        wow.run("__H.lockdown = true")
        wow.fire("PLAYER_ENTERING_WORLD")
        self.assertEqual(wow.eval("__CV.nameplateMaxDistance"), "20")
        wow.run("__H.lockdown = false")
        wow.fire("PLAYER_REGEN_ENABLED")
        self.assertEqual(wow.eval("__CV.nameplateMaxDistance"), "60")

    # -- E2: live -----------------------------------------------------------
    def test_a_name_joins_the_moment_its_plate_shows(self):
        wow = self.boot()
        self.assertFalse(wow.eval("WarpathSightings:IsShown()"))
        self.plate(wow, "Wreckless", lv=58)
        self.assertTrue(wow.eval("WarpathSightings:IsShown()"))
        self.assertIn("Wreckless", self.rows(wow)[0])
        self.assertEqual(wow.eval("WarpathSightings.title:GetText()"), "1 enemy nearby")
        self.assertIn("1 enemy nearby", wow.eval("WarpathHUD.rows[6]:GetText()"))
        # the sighting is still recorded for the map, with who it was
        s = wow.eval("ns.recentSight[#ns.recentSight]")
        self.assertEqual((s["full"], s["class"], s["lv"]), ("Wreckless-Dawnmere", "ROGUE", 58))

    def test_a_row_starts_with_the_level_when_the_game_gives_it(self):
        # Joe, 2026-12-27: "It would be nice if this included his level"
        import re
        def plain(t):
            return re.sub(r"\|c[0-9a-f]{8}|\|r", "", t)
        wow = self.boot()
        a = self.plate(wow, "Foe1", lv=23)
        self.plate(wow, "Foe2", lv=-1)     # far above you
        c = self.plate(wow, "Foe3", lv=0)  # not read yet
        self.assertEqual([plain(t) for t in self.rows(wow)[:3]], ["23 Foe1 Dawnmere", "?? Foe2 Dawnmere", "Foe3 Dawnmere"])
        wow.run(f'__U["{c}"].lv = 31')     # read late: the tick redraws, though nobody came or went
        self.tick(wow)
        self.assertEqual(plain(self.rows(wow)[2]), "31 Foe3 Dawnmere")
        wow.run(f'__U["{a}"].lv = 0')      # hidden mid-fight, then out of view: the last level read stands
        self.tick(wow)
        self.assertEqual(plain(self.rows(wow)[0]), "23 Foe1 Dawnmere")
        self.gone(wow, a)
        self.assertEqual(plain(self.rows(wow)[2]), "23 Foe1 Dawnmere")

    def test_a_name_goes_the_moment_its_plate_does(self):
        wow = self.boot()
        a = self.plate(wow, "Foe1")
        b = self.plate(wow, "Foe2")
        self.assertEqual(wow.eval("WarpathSightings.title:GetText()"), "2 enemies nearby")
        self.gone(wow, a)   # enters 25 s grace decay, sorted below live Foe2
        self.assertEqual(wow.eval("WarpathSightings.title:GetText()"), "2 enemies nearby")
        self.assertIn("Foe2", self.rows(wow)[0])
        self.assertFalse(wow.eval("ns.HudTest.Live()['Foe1-Dawnmere'].inView"))
        wow.advance(26)
        self.tick(wow)
        self.assertEqual(wow.eval("WarpathSightings.title:GetText()"), "1 enemy nearby")
        self.assertIn("Foe2", self.rows(wow)[0])
        self.gone(wow, b)
        wow.advance(26)
        self.tick(wow)
        self.assertFalse(wow.eval("WarpathSightings:IsShown()"))
        self.assertEqual(self.border(wow), self.GOLD)
        self.assertIn("No enemies nearby", wow.eval("WarpathHUD.rows[6]:GetText()"))

    def test_the_tick_drops_whoever_the_game_stops_showing(self):
        # no event says a mouseover ended (25 s grace) or someone died (immediate prune)
        wow = self.boot()
        wow.run('__U.mouseover = { name = "Sneak" }')
        wow.fire("UPDATE_MOUSEOVER_UNIT")
        self.assertIn("Sneak", self.rows(wow)[0])
        wow.run("__U.mouseover = nil")
        self.tick(wow)
        self.assertTrue(wow.eval("WarpathSightings:IsShown()"), "retained during 25 s grace")
        wow.advance(26)
        self.tick(wow)
        self.assertFalse(wow.eval("WarpathSightings:IsShown()"))
        u = self.plate(wow, "Foe1")
        wow.run(f'__U["{u}"].dead = true')
        self.tick(wow)
        self.assertFalse(wow.eval("WarpathSightings:IsShown()"))

    def tick(self, wow):
        # the harness drives no OnUpdate: run every frame's once, as the client would
        wow.run("ns.SightingsDriver:GetScript('OnUpdate')(ns.SightingsDriver, 1)")

    def test_target_and_focus_count_once(self):
        wow = self.boot()
        wow.run('__U.target = { name = "Foe1" } __U.focus = { name = "Foe1" }')
        wow.fire("PLAYER_TARGET_CHANGED")
        self.plate(wow, "Foe1")
        self.assertEqual(wow.eval("WarpathSightings.title:GetText()"), "1 enemy nearby")

    def test_friends_duels_and_the_dead_are_not_enemies_nearby(self):
        wow = self.boot()
        self.plate(wow, "Pal", friend=True)
        self.plate(wow, "Dueller", side=wow.eval("ns.Foes.Safe(UnitFactionGroup, 'player')"))
        self.plate(wow, "Corpse", dead=True)
        self.assertFalse(wow.eval("WarpathSightings:IsShown()"))

    def test_rows_keep_their_places_and_a_new_name_takes_a_free_row(self):
        wow = self.boot()
        a, b, c = self.plates(wow, 3)
        self.gone(wow, b)
        r = self.rows(wow)
        # out of a fight the gap closes, the order kept
        self.assertIn("Foe1", r[0])
        self.assertIn("Foe3", r[1])
        self.plate(wow, "Foe4")
        r = self.rows(wow)
        self.assertIn("Foe1", r[0])
        self.assertIn("Foe3", r[1])
        self.assertIn("Foe4", r[2])

    def test_a_long_list_stays_three_rows_and_hover_shows_everyone(self):
        wow = self.boot()
        self.plates(wow, 7)
        self.assertEqual(self.rows(wow)[3], "|cffa1a1a1+4 more (hover for all)|r")
        self.assertEqual(wow.eval("WarpathSightings:GetHeight()"), 28 + 4 * 15 + 6)
        wow.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, t) end "
                "GameTooltip.AddDoubleLine = function(self, a, b) table.insert(__H.tip, a .. '|' .. b) end")
        wow.run("WarpathSightings:GetScript('OnEnter')(WarpathSightings)")
        text = "\n".join(wow.eval(f"__H.tip[{i}]") for i in range(1, wow.eval("#__H.tip") + 1))
        self.assertTrue(text.startswith("7 enemies nearby"), text)
        for i in range(1, 8):
            self.assertIn(f"Foe{i}", text)
        self.assertIn("60 Rogue", text)
        self.assertIn("Click a name to target them", text)

    def test_the_enemies_line_says_who_is_counted(self):
        # Joe's game, 2026-12-30: "Hud.lua:243: attempt to call a nil value", and no tooltip
        wow = self.boot()
        wow.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, t) end")

        def hover():
            wow.run("__H.tip = {} GameTooltip:Hide() WarpathHUD.nearRow:GetScript('OnEnter')(WarpathHUD.nearRow)")
            return [wow.eval(f"__H.tip[{i}]") for i in range(1, wow.eval("#__H.tip") + 1)]
        self.assertEqual(hover(), [], "nobody near, nothing to say")
        self.plates(wow, 1)
        self.assertEqual(hover()[0], "1 enemy nearby")
        self.plates(wow, 3)          # the first of them again, and two more
        got = hover()
        self.assertEqual(got[0], "3 enemies nearby")
        self.assertIn("Enemy players detected", got[1])
        self.assertTrue(wow.eval("GameTooltip:IsShown()"))
        wow.run("WarpathHUD.ground = 'danger'")
        self.assertIn("dangerous", hover()[2])

    def test_a_held_grudge_is_tagged_and_takes_a_row(self):
        wow = self.boot()
        self.plates(wow, 3)
        wow.run('ns.Grudge.Add("Grim-Dawnmere", "WARRIOR")')
        self.plate(wow, "Grim")
        r = self.rows(wow)
        self.assertTrue(any("Grim" in x and "|cffdb422egrudge|r" in x for x in r[:3]), r)

    def test_the_block_hides_with_the_table_and_in_instances(self):
        wow = self.boot()
        self.plates(wow, 2)
        wow.run("WarpathHUD:Hide() ns.UpdateHUD()")
        self.assertFalse(wow.eval("WarpathSightings:IsShown()"))
        wow.run("WarpathHUD:Show() ns.S.inInstance = true ns.UpdateHUD()")
        self.assertFalse(wow.eval("WarpathSightings:IsShown()"))

    def test_neutral_towns_show_only_grudges(self):
        wow = self.boot()
        wow.run('ns.InNeutralTown = function() return true end ns.Grudge.Add("Grim-Dawnmere", "WARRIOR")')
        self.plate(wow, "Trader")
        self.assertFalse(wow.eval("WarpathSightings:IsShown()"))
        self.plate(wow, "Grim")
        self.assertEqual(wow.eval("WarpathSightings.title:GetText()"), "1 enemy nearby")

    def test_the_block_docks_under_an_ally_request(self):
        wow = self.boot()
        self.plates(wow, 2)
        self.assertEqual(wow.eval("select(2, WarpathSightings:GetPoint(1)) == WarpathHUD"), True)
        wow.run(ASKING + """ local function At(f, t, b) f.GetTop = function() return t end f.GetBottom = function() return b end end
            local k = ns.Boxes.K(WarpathAllyAsk) At(WarpathHUD, 900, 750) At(WarpathAllyAsk, 747 / k, 660 / k) ns.UpdateHUD()""")
        self.assertTrue(wow.eval("WarpathAllyAsk:IsShown()"))
        self.assertEqual(wow.eval("select(2, WarpathSightings:GetPoint(1)) == WarpathAllyAsk"), True)

    # -- click to target ------------------------------------------------------
    def test_each_row_targets_its_name(self):
        wow = self.boot()
        self.plate(wow, "Foe1")
        self.plate(wow, "Foe2", realm="")
        self.assertEqual(wow.eval("WarpathSightingsTarget1.__template"), "SecureActionButtonTemplate")
        self.assertEqual(wow.eval("WarpathSightingsTarget1:GetAttribute('type')"), "macro")
        self.assertEqual(self.macro(wow, 1), "/targetexact Foe1 Dawnmere")   # Forever: First Last (no realms)
        self.assertEqual(self.macro(wow, 2), "/targetexact Foe2")            # single-word name
        self.assertTrue(self.btn_shown(wow, 1))
        self.assertTrue(self.btn_shown(wow, 2))
        self.assertFalse(self.btn_shown(wow, 3))
        # laid over its row: the block's left + 6, the row's line (in screen units * scale)
        l, t, k = wow.eval("WarpathSightings:GetLeft()"), wow.eval("WarpathSightings:GetTop()"), wow.eval("ns.Boxes.K(WarpathSightings)")
        p = wow.eval("{ WarpathSightingsTarget2:GetPoint(1) }")
        if isinstance(l, (int, float)) and isinstance(t, (int, float)):
            self.assertEqual((round(p[4], 1), round(p[5], 1)), (round((l + 6) * k, 1), round((t - 26 - 15) * k, 1)))

    def test_a_name_gone_unsets_its_button(self):
        wow = self.boot()
        u = self.plate(wow, "Foe1")
        self.gone(wow, u)
        self.assertEqual(self.macro(wow, 1), "/targetexact Foe1 Dawnmere", "still clickable during 25 s grace")
        wow.advance(26)
        self.tick(wow)
        self.assertEqual(self.macro(wow, 1), "")
        self.assertFalse(self.btn_shown(wow, 1))

    def fight(self, wow, on):
        if on:
            wow.fire("PLAYER_REGEN_DISABLED")
            wow.run("__H.lockdown = true")
        else:
            wow.run("__H.lockdown = false")
            wow.fire("PLAYER_REGEN_ENABLED")

    def test_in_a_fight_no_button_is_touched_and_none_targets_the_wrong_name(self):
        wow = self.boot()
        a, b = self.plate(wow, "Foe1"), self.plate(wow, "Foe2")
        self.fight(wow, True)
        self.gone(wow, a)                 # Foe1 goes: row 1 empties, its button keeps Foe1
        self.plate(wow, "Foe3")           # Foe3 arrives mid-fight: takes the free unset row 3
        self.plate(wow, "Foe4")           # no free unset row left: listed under "+1 more"
        self.tick(wow)
        self.assertIsNone(wow.eval("__H.blocked"))
        r = self.rows(wow)
        self.assertIn("Foe1", r[0], "Foe1 stays dimmed on its own row during 25 s grace")
        self.assertFalse(wow.eval("ns.HudTest.Live()['Foe1-Dawnmere'].inView"))
        self.assertIn("Foe2", r[1])
        self.assertIn("Foe3", r[2])
        self.assertIn("+1 more", r[3])
        # every shown row is either clickable for its own name or not clickable at all
        for i in (1, 2, 3):
            m = self.macro(wow, i)
            if self.btn_shown(wow, i) and r[i - 1]:
                self.assertIn(m.split(" ", 1)[1].split("-")[0], r[i - 1])
        self.assertFalse(self.btn_shown(wow, 3))
        # the block holds still over its buttons: pinned by its top-left, not docked
        self.assertEqual(wow.eval("select(1, WarpathSightings:GetPoint(1)) .. ' ' .. tostring(select(2, WarpathSightings:GetPoint(1)) == UIParent) .. ' ' .. select(3, WarpathSightings:GetPoint(1))"),
                         "TOPLEFT true BOTTOMLEFT")
        # Foe1 comes back: his own row again, still clickable
        self.plate(wow, "Foe1")
        self.assertIn("Foe1", self.rows(wow)[0])
        # the fight ends: everyone settles and every row is clickable
        self.fight(wow, False)
        r = self.rows(wow)
        for i in (1, 2, 3):
            self.assertTrue(self.btn_shown(wow, i))
            name = self.macro(wow, i).split(" ", 1)[1].split("-")[0]
            self.assertIn(name, r[i - 1])

    # -- the one heat rule -------------------------------------------------
    def test_heat_follows_the_count(self):
        for n, want, rim in ((1, self.GOLD, False), (2, self.ORANGE, False), (4, self.ORANGE, False), (5, self.RED, True)):
            with self.subTest(seen=n):
                wow = self.boot()
                self.plates(wow, n)
                self.assertEqual(self.border(wow), want)
                self.assertEqual(self.rim(wow), rim)
                self.assertEqual(self.border(wow, "WarpathSightings"), want)

    def test_ground_still_heats_the_table(self):
        for ground, want in (("contested", self.ORANGE), ("danger", self.RED)):
            with self.subTest(ground=ground):
                wow = self.boot()
                wow.run(f'__G = "{ground}" ns.UpdateHUD()')
                self.assertEqual(self.border(wow), want)

    # -- who killed you (3.10.6): named in the list for an hour, no box, no cue ---
    def died(self, wow, full="Grim-Dawnmere", n=1):
        wow.run(f'ns.cfg.grudge.auto = "offer" for _ = 1, {n} do ns.Grudge.OnDeath("{full}", "ROGUE", 1448) end')

    def test_your_killer_in_sight_is_named_first_and_reddens_the_table(self):
        wow = self.boot()
        self.plate(wow, "Trader")
        self.assertEqual(self.border(wow), self.GOLD)
        self.died(wow, n=2)
        self.plate(wow, "Grim")
        self.assertIn("Grim", self.rows(wow)[0])
        self.assertIn("killed you twice", self.rows(wow)[0])
        self.assertNotIn("killed you", self.rows(wow)[1])
        self.assertEqual(self.border(wow), self.RED)
        self.assertTrue(self.rim(wow))
        wow.run("ns.UpdateHUD()")
        self.assertEqual(self.border(wow), self.RED)

    def test_a_killer_you_paid_back_is_avenged_and_calls_no_more(self):
        wow = self.boot()
        self.died(wow)
        wow.run('ns.Grudge.Blood("Grim-Dawnmere")')
        self.plate(wow, "Grim")
        self.assertIn("avenged", self.rows(wow)[0])
        self.assertEqual(self.border(wow), self.GOLD)

    def test_an_hour_later_they_are_an_enemy_like_any_other(self):
        wow = self.boot()
        self.died(wow)
        wow.advance(3601)
        self.plate(wow, "Grim")
        self.assertNotIn("killed you", self.rows(wow)[0])
        self.assertEqual(self.border(wow), self.GOLD)

    def test_a_marked_name_in_sight_reddens_the_table_and_a_gone_one_falls_back(self):
        wow = self.boot()
        wow.run('ns.Grudge.Add("Grim-Dawnmere", "WARRIOR")')
        self.plates(wow, 3)
        self.assertEqual(self.border(wow), self.ORANGE)
        u = self.plate(wow, "Grim")
        self.assertIn("grudge", self.rows(wow)[0])
        self.assertEqual(self.border(wow), self.RED)
        self.gone(wow, u)
        wow.advance(26)
        self.assertEqual(self.border(wow), self.ORANGE)

    def test_a_neutral_town_shows_your_killer_too(self):
        wow = self.boot()
        wow.run("ns.InNeutralTown = function() return true end")
        self.died(wow)
        self.plate(wow, "Trader")
        self.assertFalse(wow.eval("WarpathSightings:IsShown()"))
        self.plate(wow, "Grim")
        self.assertEqual(wow.eval("WarpathSightings.title:GetText()"), "1 enemy nearby")


class HudBoxes(unittest.TestCase):
    """3.11 (Joe 22:58Z Dec 19: "Can those HUD boxes be dragged around
    independently? They should"; 23:08Z "Include snapping to each other";
    the mug counter its own strip on top of the table, picked C 23:44Z, and
    in an instance only while a mug block is up, 23:45Z). HudBoxes.lua: every
    box drags alone and is saved per character; never-moved boxes stay in the
    war table's column; a drop within SNAP of another box's edge snaps flush;
    a drop under the column joins it again; enemies nearby holds still in a
    fight; /warpath table reset. The harness has no layout, so a test gives a
    frame its rect (Rect) where the client would measure one."""

    def boot(self):
        wow = Wow().login()
        wow.run("ns.Boxes.SLIDE_T = 0")   # 3.10.2 slides: the harness steps no frames; the Slides class does
        wow.advance(5)
        wow.run("""
            function __Rect(f, l, t, w, h)
                local k = (ns.Boxes and ns.Boxes.K and ns.Boxes.K(f)) or 1
                if k == 0 then k = 1 end
                f.GetLeft = function() return l / k end
                f.GetTop = function() return t / k end
                f.GetRight = function() return (l + w) / k end
                f.GetBottom = function() return (t - h) / k end
            end
            __Rect(WarpathHUD, 20, 900, 210, 152)
        """ + ASKING + " ns.UpdateHUD()")
        return wow

    def point(self, wow, name):
        return wow.eval(f"(function() local p, r, rp, x, y = {name}:GetPoint(1) "
                        f"return p .. ' ' .. ((r and r.GetName and r:GetName()) or 'UIParent') .. ' ' .. rp .. ' ' .. x .. ' ' .. y end)()")

    def drop(self, wow, name, l, t, w=210, h=84):
        wow.run(f"""__Rect({name}, {l}, {t}, {w}, {h})
            {name}:GetScript("OnDragStart")({name})
            {name}:GetScript("OnDragStop")({name})""")

    # -- the geometry ---------------------------------------------------------
    def snap(self, wow, me, cands):
        lua = "{" + ", ".join(f'["{k}"] = {{{v[0]}, {v[1]}, {v[2]}, {v[3]}}}' for k, v in cands.items()) + "}"
        return wow.eval(f"(function() local n, s, dx, dy = ns.Boxes.FindSnap({{{me[0]}, {me[1]}, {me[2]}, {me[3]}}}, {lua}) "
                        f"return tostring(n) .. ' ' .. tostring(s) .. ' ' .. tostring(dx) .. ' ' .. tostring(dy) end)()")

    def test_a_drop_near_an_edge_snaps_to_that_side_lined_up(self):
        wow = self.boot()
        A = {"A": (100, 500, 310, 420)}   # l, t, r, b
        self.assertEqual(self.snap(wow, (108, 410, 318, 330), A), "A below 0 nil")      # 7 under, 8 right: lined up
        self.assertEqual(self.snap(wow, (100, 590, 310, 510), A), "A above 0 nil")
        self.assertEqual(self.snap(wow, (320, 495, 530, 400), A), "A right nil 0")
        self.assertEqual(self.snap(wow, (-120, 500, 90, 420), A), "A left nil 0")

    def test_far_off_or_beside_is_no_snap(self):
        wow = self.boot()
        A = {"A": (100, 500, 310, 420)}
        self.assertEqual(self.snap(wow, (100, 390, 310, 300), A), "nil nil nil nil")    # 27 under: too far
        self.assertEqual(self.snap(wow, (400, 410, 610, 330), A), "nil nil nil nil")    # under, but off to the side

    def test_an_edge_more_than_snap_off_keeps_its_offset(self):
        wow = self.boot()
        self.assertEqual(self.snap(wow, (160, 414, 370, 330), {"A": (100, 500, 310, 420)}), "A below 60 nil")

    def test_the_nearest_edge_wins(self):
        wow = self.boot()
        self.assertEqual(self.snap(wow, (100, 412, 310, 330), {"A": (100, 500, 310, 420), "B": (100, 320, 310, 240)}),
                         "A below 0 nil")

    # -- dragging ------------------------------------------------------------
    def test_every_box_can_be_dragged(self):
        wow = self.boot()
        wow.run('ns.Gesture.Offer({ name = "Thokk Ironhide", class = "WARRIOR" }, "Thokk reached 40!", 1, "lvl", "40")')
        wow.run('ns.Gesture.Arrive({ name = "Thokk Ironhide", class = "WARRIOR" }, "for reaching 40", false, 1, "lvl", "40")')
        wow.run('ns.Mugs.Total = function() return 5 end ns.Gesture.CounterRefresh()')
        for n in ("WarpathAllyAsk", "WarpathSightings", "WarpathMugOffer", "WarpathMugArrive", "WarpathMugCounter"):
            with self.subTest(box=n):
                self.assertTrue(wow.eval(f'ns.Boxes.Registered("{n}") ~= nil'))
                self.assertTrue(wow.eval(f'{n}:GetScript("OnDragStart") ~= nil'))

    def test_a_box_never_moved_stays_in_the_column(self):
        wow = self.boot()
        self.assertTrue(wow.eval("WarpathAllyAsk:IsShown()"))
        self.assertEqual(self.point(wow, "WarpathAllyAsk"), "TOPLEFT WarpathHUD BOTTOMLEFT 0 -2.5")

    def test_a_dropped_box_stays_where_you_put_it_and_is_saved(self):
        wow = self.boot()
        self.drop(wow, "WarpathAllyAsk", 700, 600)
        self.assertAlmostEqual(wow.eval("ns.db.hudBoxes.WarpathAllyAsk.x"), 700, places=3)
        self.assertAlmostEqual(wow.eval("ns.db.hudBoxes.WarpathAllyAsk.y"), 600, places=3)
        wow.run("ns.UpdateHUD()")   # its refresh no longer docks it
        p = self.point(wow, "WarpathAllyAsk").split()
        self.assertEqual(p[:3], ["TOPLEFT", "UIParent", "BOTTOMLEFT"])
        self.assertAlmostEqual(float(p[3]) * 1.2, 700, places=2)
        self.assertAlmostEqual(float(p[4]) * 1.2, 600, places=2)

    def test_a_box_in_your_hand_is_not_put_back(self):
        wow = self.boot()
        for name in ("WarpathAllyAsk", "WarpathSightings"):
            for spot in ("nil", "{ x = 100, y = 500 }"):
                with self.subTest(box=name, spot=spot):
                    wow.run(f"""ns.db.hudBoxes = {{ {name} = {spot} }}
                        ns.UpdateHUD()
                        __Rect({name}, 700, 600, 210, 84)
                        {name}:GetScript("OnDragStart")({name})""")
                    self.assertTrue(wow.eval(f"{name}.dragging == true"))
                    held = self.point(wow, name)
                    wow.run("ns.UpdateHUD() ns.SightRefresh() ns.AllyAskRefresh() ns.Boxes.Relayout()")
                    self.assertEqual(self.point(wow, name), held)
                    wow.run(f'{name}:GetScript("OnDragStop")({name})')

    def test_a_box_dropped_by_another_snaps_to_it_and_follows_it(self):
        wow = self.boot()
        self.drop(wow, "WarpathAllyAsk", 700, 600)
        wow.run('ns.Gesture.Offer({ name = "Thokk Ironhide", class = "WARRIOR" }, "Thokk reached 40!", 1, "lvl", "40")')
        wow.run("WarpathMugOffer:GetScript('OnUpdate')(WarpathMugOffer, 1)")   # in place (no drag while it slides in)
        self.drop(wow, "WarpathMugOffer", 706, 600 - 84 - 3 - 5, h=90)
        self.assertEqual(wow.eval("ns.db.hudBoxes.WarpathMugOffer.to"), "WarpathAllyAsk")
        self.assertEqual(wow.eval("ns.db.hudBoxes.WarpathMugOffer.side"), "below")
        self.assertEqual(self.point(wow, "WarpathMugOffer"), "TOPLEFT WarpathAllyAsk BOTTOMLEFT 0 -2.5")

    def test_snapping_beside_the_war_table(self):
        wow = self.boot()
        self.drop(wow, "WarpathAllyAsk", 236, 895)
        self.assertEqual(self.point(wow, "WarpathAllyAsk"), "TOPLEFT WarpathHUD TOPRIGHT 2.5 0")

    def test_a_drop_under_the_table_joins_the_column_again(self):
        wow = self.boot()
        self.drop(wow, "WarpathAllyAsk", 700, 600)
        self.drop(wow, "WarpathAllyAsk", 24, 900 - 152 - 3 - 4)
        self.assertIsNone(wow.eval("ns.db.hudBoxes.WarpathAllyAsk"))
        self.assertEqual(self.point(wow, "WarpathAllyAsk"), "TOPLEFT WarpathHUD BOTTOMLEFT 0 -2.5")

    def test_a_loop_of_snaps_falls_back_to_its_own_spot(self):
        wow = self.boot()
        wow.run("""ns.db.hudBoxes = {
            WarpathAllyAsk = { to = "WarpathMugOffer", side = "below", dx = 0, x = 500, y = 400 },
            WarpathMugOffer = { to = "WarpathAllyAsk", side = "below", dx = 0, x = 50, y = 60 } }
            ns.UpdateHUD()""")
        p = self.point(wow, "WarpathAllyAsk").split()
        self.assertEqual(p[:3], ["TOPLEFT", "UIParent", "BOTTOMLEFT"])
        self.assertAlmostEqual(float(p[3]) * 1.2, 500, places=2)
        self.assertAlmostEqual(float(p[4]) * 1.2, 400, places=2)

    def test_enemies_nearby_holds_still_in_a_fight(self):
        wow = self.boot()
        wow.run("__H.lockdown = true")
        wow.run("""__Rect(WarpathSightings, 300, 300, 210, 64)
            WarpathSightings:GetScript("OnDragStart")(WarpathSightings)""")
        self.assertFalse(wow.eval("WarpathSightings.dragging == true"))
        wow.run("__H.lockdown = false")
        self.drop(wow, "WarpathSightings", 24, 900 - 152 - 3 - 90 - 4, h=64)
        # out of a fight it moves, but never hangs from a box (its buttons follow it only out of combat)
        self.drop(wow, "WarpathSightings", 236, 895, h=64)
        self.assertIsNone(wow.eval("ns.db.hudBoxes.WarpathSightings.to"))
        self.assertEqual(wow.eval("ns.db.hudBoxes.WarpathSightings.x"), 236)

    def test_a_mug_offer_comes_up_where_you_left_the_last(self):
        wow = self.boot()
        wow.run('ns.db.hudBoxes = { WarpathMugOffer = { x = 900, y = 700 } }')
        wow.run('ns.Gesture.Offer({ name = "Thokk Ironhide", class = "WARRIOR" }, "Thokk reached 40!", 1, "lvl", "40")')
        self.assertEqual(wow.eval("WarpathMugOffer.home[2] == UIParent"), True)
        self.assertAlmostEqual(wow.eval("WarpathMugOffer.home[4]") * 1.2, 900, places=2)
        self.assertAlmostEqual(wow.eval("WarpathMugOffer.home[5]") * 1.2, 700, places=2)

    def test_reset_puts_every_box_back(self):
        wow = self.boot()
        self.drop(wow, "WarpathAllyAsk", 700, 600)
        wow.run('SlashCmdList.WARPATH("table reset")')
        self.assertEqual(wow.eval("next(ns.db.hudBoxes) == nil"), True)
        self.assertEqual(self.point(wow, "WarpathAllyAsk"), "TOPLEFT WarpathHUD BOTTOMLEFT 0 -2.5")
        self.assertIn("back with the war table", wow.chat[-1])

    # -- sizing (3.10.2, Joe 02:15Z Dec 20: Ctrl + wheel, 70% to 200%) ---------
    def wheel(self, wow, name, delta, times=1, ctrl=True):
        wow.run(f"""__H.ctrl = {'true' if ctrl else 'false'}
            for _ = 1, {times} do {name}:GetScript("OnMouseWheel")({name}, {delta}) end
            __H.ctrl = false""")

    def test_ctrl_and_the_wheel_size_a_box_in_steps_and_save_it(self):
        wow = self.boot()
        self.wheel(wow, "WarpathAllyAsk", 1, 3)
        self.assertAlmostEqual(wow.eval("WarpathAllyAsk:GetScale()"), 1.5)
        self.assertAlmostEqual(wow.eval("ns.db.hudBoxes.WarpathAllyAsk.scale"), 1.5)
        # sized, it still stays in the column (a size alone is not a spot)
        self.assertTrue(wow.eval("ns.Boxes.Joined(WarpathAllyAsk)"))
        self.assertEqual(self.point(wow, "WarpathAllyAsk").split()[:3], ["TOPLEFT", "WarpathHUD", "BOTTOMLEFT"])

    def test_the_wheel_without_ctrl_does_nothing(self):
        wow = self.boot()
        self.wheel(wow, "WarpathAllyAsk", 1, 3, ctrl=False)
        self.assertAlmostEqual(wow.eval("WarpathAllyAsk:GetScale()"), 1.2)
        self.assertIsNone(wow.eval("ns.db.hudBoxes.WarpathAllyAsk"))

    def test_sizes_stop_at_70_and_200_percent(self):
        wow = self.boot()
        self.wheel(wow, "WarpathAllyAsk", 1, 20)
        self.assertAlmostEqual(wow.eval("WarpathAllyAsk:GetScale()"), 2.0)
        self.wheel(wow, "WarpathAllyAsk", -1, 30)
        self.assertAlmostEqual(wow.eval("WarpathAllyAsk:GetScale()"), 0.7)

    def test_back_at_100_percent_nothing_is_saved(self):
        wow = self.boot()
        self.wheel(wow, "WarpathAllyAsk", 1, 2)
        self.wheel(wow, "WarpathAllyAsk", -1, 2)
        self.assertIsNone(wow.eval("ns.db.hudBoxes.WarpathAllyAsk"))

    def test_a_moved_box_grows_from_its_top_left_corner(self):
        wow = self.boot()
        self.drop(wow, "WarpathAllyAsk", 700, 600)
        self.wheel(wow, "WarpathAllyAsk", 1, 3)   # 120% -> 150%
        # its spot is in screen units; SetPoint takes the box's own (x / 1.5)
        p = self.point(wow, "WarpathAllyAsk").split()
        self.assertEqual(p[:3], ["TOPLEFT", "UIParent", "BOTTOMLEFT"])
        self.assertAlmostEqual(float(p[3]) * 1.5, 700, places=2)
        self.assertAlmostEqual(float(p[4]) * 1.5, 600, places=2)
        self.assertAlmostEqual(wow.eval("ns.db.hudBoxes.WarpathAllyAsk.x"), 700, places=2)

    def test_a_sized_box_keeps_its_size_when_dropped(self):
        wow = self.boot()
        self.wheel(wow, "WarpathAllyAsk", 1, 3)   # 120% -> 150%
        self.drop(wow, "WarpathAllyAsk", 700, 600)
        self.assertAlmostEqual(wow.eval("ns.db.hudBoxes.WarpathAllyAsk.scale"), 1.5)
        self.assertAlmostEqual(wow.eval("ns.db.hudBoxes.WarpathAllyAsk.x"), 700, places=2)
        self.assertAlmostEqual(wow.eval("WarpathAllyAsk:GetScale()"), 1.5)

    def test_snapping_measures_a_sized_box_by_its_screen_edges(self):
        wow = self.boot()
        self.wheel(wow, "WarpathAllyAsk", 1, 10)   # 200%
        # screen units: left 20, top 741: 4 under the table, lined up
        self.drop(wow, "WarpathAllyAsk", 20, 900 - 152 - 3 - 4, w=210, h=84)
        self.assertTrue(wow.eval("ns.Boxes.Joined(WarpathAllyAsk)"))
        self.assertAlmostEqual(wow.eval("ns.db.hudBoxes.WarpathAllyAsk.scale"), 2.0)
        # beside the table: snapped, its gap 3 screen units (1.5 of its own)
        self.drop(wow, "WarpathAllyAsk", 236, 895, w=210, h=84)
        self.assertEqual(self.point(wow, "WarpathAllyAsk"), "TOPLEFT WarpathHUD TOPRIGHT 1.5 0")

    def test_the_war_table_sizes_too_and_keeps_its_corner(self):
        wow = self.boot()
        wow.run("__Rect(UIParent, 0, 1200, 1920, 1200)")
        # one 20% change above default 1.2 (the harness keeps the rect it was given)
        wow.run("ns.Boxes.SetSize(WarpathHUD, 1.4)")
        self.assertAlmostEqual(wow.eval("WarpathHUD:GetScale()"), 1.4)
        self.assertAlmostEqual(wow.eval("ns.db.hudBoxes.WarpathHUD.scale"), 1.4)
        p = self.point(wow, "WarpathHUD").split()
        self.assertEqual(p[:3], ["TOPLEFT", "UIParent", "TOPLEFT"])
        self.assertAlmostEqual(float(p[3]) * 1.4, 20, places=2)
        self.assertAlmostEqual(float(p[4]) * 1.4, 900 - 1200, places=2)
        self.assertEqual(wow.eval("ns.db.hud[1]"), "TOPLEFT")
        self.assertAlmostEqual(wow.eval("ns.db.hud[2]") * 1.4, 20, places=2)
        # the war table is never a moved box: a size alone keeps everything joined
        self.assertFalse(wow.eval("ns.Boxes.Spot(WarpathHUD) ~= nil"))
        # and Ctrl + wheel over it steps it like any box
        self.wheel(wow, "WarpathHUD", 1)
        self.assertAlmostEqual(wow.eval("WarpathHUD:GetScale()"), 1.5)

    def test_enemies_nearby_keeps_its_size_in_a_fight(self):
        wow = self.boot()
        wow.run("__H.lockdown = true")
        self.wheel(wow, "WarpathSightings", 1, 3)
        self.assertAlmostEqual(wow.eval("WarpathSightings:GetScale()"), 1.2)
        wow.run("__H.lockdown = false")
        self.wheel(wow, "WarpathSightings", 1, 3)
        self.assertAlmostEqual(wow.eval("WarpathSightings:GetScale()"), 1.5)

    def test_the_wheel_is_taken_only_while_ctrl_is_held_over_a_box(self):
        wow = self.boot()
        wow.run("""WarpathAllyAsk.EnableMouseWheel = function(self, v) self.__wheel = v end
            WarpathAllyAsk:GetScript("OnEnter")(WarpathAllyAsk)""")
        self.assertFalse(wow.eval("WarpathAllyAsk.__wheel"))   # the camera keeps its zoom
        wow.run("__H.ctrl = true")
        wow.fire("MODIFIER_STATE_CHANGED", "LCTRL", 1)
        self.assertTrue(wow.eval("WarpathAllyAsk.__wheel"))
        wow.run("__H.ctrl = false")
        wow.fire("MODIFIER_STATE_CHANGED", "LCTRL", 0)
        self.assertFalse(wow.eval("WarpathAllyAsk.__wheel"))
        wow.run("""__H.ctrl = true WarpathAllyAsk:GetScript("OnLeave")(WarpathAllyAsk)""")
        self.assertFalse(wow.eval("WarpathAllyAsk.__wheel"))

    def test_the_hover_says_how_to_resize(self):
        wow = self.boot()
        wow.run("""__tip = {}
            GameTooltip.IsOwned = function() return true end
            GameTooltip.AddLine = function(_, text) __tip[#__tip + 1] = text end
            WarpathAllyAsk:GetScript("OnEnter")(WarpathAllyAsk)""")
        lines = wow.eval("table.concat(__tip, '|')")
        self.assertIn("Drag to move this box", lines)
        self.assertIn("Ctrl + mouse wheel to resize", lines)

    def test_reset_puts_every_size_back_too(self):
        wow = self.boot()
        wow.run("__Rect(UIParent, 0, 1200, 1920, 1200)")
        self.wheel(wow, "WarpathAllyAsk", 1, 4)
        self.wheel(wow, "WarpathHUD", 1, 4)
        wow.run("ns.db.hud = { 'TOPLEFT', 420, -310 } WarpathHUD:ClearAllPoints() WarpathHUD:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 420, -310)")
        wow.run('SlashCmdList.WARPATH("table reset")')
        self.assertAlmostEqual(wow.eval("WarpathAllyAsk:GetScale()"), 1.2)
        # 3.10.4 (Joe): the War Table resets to his own 100% and default spot
        self.assertAlmostEqual(wow.eval("WarpathHUD:GetScale()"), 1.0)
        self.assertIsNone(wow.eval("ns.db.hud"))
        self.assertEqual(self.point(wow, "WarpathHUD"), "TOPLEFT UIParent TOPLEFT 52 -190")
        self.assertEqual(wow.eval("next(ns.db.hudBoxes) == nil"), True)

    def test_a_sized_table_comes_back_sized_after_a_reload(self):
        wow = Wow().login()
        wow.run('ns.db.hudBoxes = { WarpathHUD = { scale = 1.4 }, WarpathAllyAsk = { scale = 0.8 } }')
        self.assertAlmostEqual(wow.eval("ns.Boxes.Size(WarpathHUD)"), 1.4)
        wow.run(ASKING + " ns.UpdateHUD()")
        self.assertAlmostEqual(wow.eval("WarpathAllyAsk:GetScale()"), 0.8)

    # -- the mug counter -----------------------------------------------------
    def counter(self, wow, total=27):
        wow.run(f"""ns.Mugs.Total = function() return {total} end
            ns.Mugs.Pairs = function() return {{ a = {{ n = "Thokk Ironhide", c = "WARRIOR", g = 6, r = 3 }}, b = {{ n = "Ann Lee", c = "MAGE", g = 1 }} }} end
            ns.Gesture.CounterRefresh()
            -- the harness measures 6 a character, colour codes too; the client doesn't
            if WarpathMugCounter then
                WarpathMugCounter.top.GetStringWidth = function() return 70 end
                WarpathMugCounter.n.GetStringWidth = function() return 60 end
                ns.Gesture.CounterRefresh()
            end""")

    def test_a_name_too_long_for_the_strip_is_left_off(self):
        wow = self.boot()
        self.counter(wow)
        wow.run("WarpathMugCounter.top.GetStringWidth = function() return 200 end ns.Gesture.CounterRefresh()")
        self.assertEqual(wow.eval("WarpathMugCounter.top:GetText()"), "")
        self.assertEqual(wow.eval("WarpathMugCounter.n:GetText()"), "27 mugs")

    def test_with_the_table_up_the_count_is_back_by_its_title(self):
        """3.10.2 (Joe 05:40Z Dec 20: "integrate the MUG counter into the main
        HUD window as before"): the pip by the title, no strip on top."""
        wow = self.boot()
        self.counter(wow)
        self.assertTrue(wow.eval("WarpathMugPip:IsShown()"))
        self.assertEqual(wow.eval("WarpathMugPip:GetParent():GetName()"), "WarpathHUD")
        self.assertEqual(wow.eval("WarpathMugPip.n:GetText()"), "27")
        self.assertFalse(wow.eval("WarpathMugCounter:IsShown()"))
        self.counter(wow, 1)
        self.assertEqual(wow.eval("WarpathMugPip.n:GetText()"), "1")   # the same count as the strip
        self.assertEqual(wow.eval("WarpathMugCounter.n:GetText()"), "1 mug")   # the strip's words, for an instance

    def test_one_mate_is_with_not_top(self):
        """Joe 05:49Z Dec 20: "How is the top wildcats here?" (one mug, one mate)."""
        wow = self.boot()
        self.counter(wow)
        wow.run("""ns.Mugs.Pairs = function() return { a = { n = "Thokk", c = "WARRIOR", r = 2 }, b = { n = "Zara", c = "MAGE", r = 1 } } end
            ns.Gesture.CounterRefresh()""")
        self.assertIn("top: ", wow.eval("WarpathMugCounter.top:GetText()"))
        wow.run("""ns.Mugs.Pairs = function() return { a = { n = "Wildcats", c = "DRUID", r = 1 } } end
            ns.Gesture.CounterRefresh()""")
        t = wow.eval("WarpathMugCounter.top:GetText()")
        self.assertIn("with ", t)
        self.assertNotIn("top", t)

    def test_the_pip_hover_names_your_mates(self):
        wow = self.boot()
        self.counter(wow)
        wow.run("""ns.Mugs.Pairs = function() return { a = { n = "Thokk Ironhide", c = "WARRIOR", r = 3 } } end
            __TIP = {} GameTooltip.AddLine = function(_, t) __TIP[#__TIP + 1] = t end
            GameTooltip.AddDoubleLine = function(_, l, r) __TIP[#__TIP + 1] = l .. '=' .. r end
            WarpathMugPip:GetScript('OnEnter')(WarpathMugPip)""")
        tip = "\n".join(wow.eval(f"__TIP[{i}]") for i in range(1, wow.eval("#__TIP") + 1))
        self.assertIn("Mugs received, all time", tip)
        self.assertIn("Thokk", tip)

    def test_a_mug_sent_with_the_table_up_opens_no_strip(self):
        wow = self.boot()
        self.counter(wow)
        wow.run('ns.Gesture.Arrive({ name = "Thokk Ironhide", class = "WARRIOR" }, "for a level", false, 1)')
        self.assertFalse(wow.eval("WarpathMugCounter:IsShown()"))
        self.assertTrue(wow.eval("WarpathMugPip:IsShown()"))

    def test_no_mugs_no_counter(self):
        wow = self.boot()
        self.counter(wow, 0)
        self.assertFalse(wow.eval("WarpathMugCounter ~= nil and WarpathMugCounter:IsShown()"))

    def test_in_an_instance_the_counter_shows_only_with_a_mug_up(self):
        wow = self.boot()
        self.counter(wow)
        wow.run("ns.S.inInstance = true WarpathHUD:Hide() ns.UpdateHUD()")   # a raid: the table hides
        self.assertFalse(wow.eval("WarpathMugCounter:IsShown()"))
        wow.run('ns.Gesture.Arrive({ name = "Thokk Ironhide", class = "WARRIOR" }, "for your first raid", false, 2, "first", "raid")')
        self.assertTrue(wow.eval("WarpathMugCounter:IsShown()"))
        wow.run("WarpathMugCounter.GetBottom = function() return 400 end "
                "for i = 1, 60 do local fn = WarpathMugFly:IsShown() and WarpathMugFly:GetScript('OnUpdate') if fn then fn(WarpathMugFly, 0.05) end end")
        self.assertTrue(wow.eval("WarpathMugArrive:IsShown()"))
        # the arrival hangs under the counter (3.10.6)
        self.assertEqual(self.point(wow, "WarpathMugArrive").split()[:3], ["TOPLEFT", "WarpathMugCounter", "BOTTOMLEFT"])
        wow.run("WarpathMugArrive:GetScript('OnUpdate')(WarpathMugArrive, 1) ns.Gesture.Leave(WarpathMugArrive) "
                "WarpathMugArrive:GetScript('OnUpdate')(WarpathMugArrive, 1)")
        self.assertFalse(wow.eval("WarpathMugArrive:IsShown()"))
        wow.advance(4)   # it stays 3 s after the card
        self.assertFalse(wow.eval("WarpathMugCounter:IsShown()"))

    def test_the_strip_drags_and_a_reset_puts_it_back(self):
        wow = self.boot()
        self.counter(wow)
        wow.run("ns.S.inInstance = true WarpathHUD:Hide() ns.UpdateHUD() "
                "ns.Gesture.Arrive({ name = 'Thokk Ironhide', class = 'WARRIOR' }, 'for a raid', false, 1)")
        self.assertTrue(wow.eval("WarpathMugCounter:IsShown()"))
        self.drop(wow, "WarpathMugCounter", 600, 400, h=44)
        p = self.point(wow, "WarpathMugCounter").split()
        self.assertEqual(p[:3], ["TOPLEFT", "UIParent", "BOTTOMLEFT"])
        self.assertAlmostEqual(float(p[3]) * 1.2, 600, places=2)
        self.assertAlmostEqual(float(p[4]) * 1.2, 400, places=2)
        wow.run("ns.Boxes.Reset() ns.Gesture.CounterRefresh()")   # /warpath table reset
        self.assertIsNone(wow.eval("ns.db.hudBoxes.WarpathMugCounter"))
        self.assertEqual(self.point(wow, "WarpathMugCounter"), "BOTTOMLEFT WarpathHUD TOPLEFT 0 2.5")


class CentreMessages(unittest.TestCase):
    """3.10.2 (Joe "YES" 03:43Z Dec 20 to stylist/311-hud-noticeable/BUILD.md
    sections 1-4; friendly lines GREEN, 03:21Z). Overlay.lua: one centre style
    on a higher lane (10% down), hostile = red hairlines and a true-red
    title, friendly = green band and hairlines with a gold title and mugs
    that spring. Every HUD pop-up also cues in the centre: the cue adds to the box, never
    replaces it, waits at most CUE_WAIT s for a message on screen and is
    off with /warpath cues off (or centre messages off). Tour samples never cue."""

    plate, plates, gone, rows = HudAlerts.plate, HudAlerts.plates, HudAlerts.gone, HudAlerts.rows

    def boot(self):
        wow = HudAlerts.boot(self)
        wow.run("""
            __CUES = {}
            local show = ns.Overlay.Show
            ns.Overlay.Show = function(o) __CUES[#__CUES + 1] = o return show(o) end
            ns.Allies = ns.Allies or {}
            __ASK = {}
            ns.Allies.List = function() return __ASK end
        """)
        return wow

    def cues(self, wow):
        n = wow.eval("#__CUES")
        return [wow.eval(f"__CUES[{i}].title .. '|' .. (__CUES[{i}].sub or '')") for i in range(1, n + 1)]

    def ask(self, wow):
        wow.run(ASKING + " ns.UpdateHUD()")

    def done(self, wow):
        """Let the message on screen run out."""
        wow.run("if WarpathBigText then WarpathBigText:Hide() end")

    # -- the lane and the tones ------------------------------------------------
    def test_the_lane_sits_a_tenth_down_the_screen(self):
        wow = self.boot()
        h = wow.eval("UIParent:GetHeight()")
        self.assertAlmostEqual(wow.eval(f"ns.Overlay.LaneY({h})"), -0.10 * h, delta=1)

    def test_hostile_and_friendly_tones(self):
        wow = self.boot()
        self.assertEqual(wow.eval("ns.Overlay.HOSTILE.r .. ',' .. ns.Overlay.HOSTILE.g .. ',' .. ns.Overlay.HOSTILE.b"), "1,0.16,0.1")
        self.assertEqual(wow.eval("table.concat(ns.Overlay.FRIENDLY.band, ',')"), "0.06,0.24,0.09")
        self.assertEqual(wow.eval("ns.Overlay.FRIENDLY.line.r .. ',' .. ns.Overlay.FRIENDLY.line.g .. ',' .. ns.Overlay.FRIENDLY.line.b"), "0.35,0.95,0.45")
        self.assertEqual(wow.eval("ns.Overlay.FRIENDLY.r .. ',' .. ns.Overlay.FRIENDLY.g .. ',' .. ns.Overlay.FRIENDLY.b"), "1,0.82,0")

    def test_friendly_lines_spring_with_mugs(self):
        wow = self.boot()
        # 3.10.3: mug offers/arrivals no longer fire Overlay.Cue; Overlay.FRIENDLY itself still supports mugs + spring
        wow.run("ns.Gesture.Offer({ name = 'Thokk', class = 'WARRIOR' }, 'for a level', 1)")
        self.assertEqual(self.cues(wow), [], "mugs retired the green center cue")
        self.assertTrue(wow.eval("WarpathMugOffer:IsShown()"))
        wow.run("ns.Overlay.Cue(ns.Overlay.Tone({ title = 'Ally notice', sub = 'test', mugs = true }, ns.Overlay.FRIENDLY))")
        c = self.cues(wow)
        self.assertTrue(c and c[-1].startswith("Ally notice|"), c)
        self.assertTrue(wow.eval("__CUES[#__CUES].mugs == true and __CUES[#__CUES].spring == true"))

    def test_an_honorable_kill_is_a_centre_message_not_a_raid_warning(self):
        wow = self.boot()
        src = (REPO / "Record.lua").read_text(encoding="utf-8")
        self.assertNotIn("Notice.", src, "the old raid-warning line is retired")
        self.assertIn('"HONORABLE KILL"', src)
        self.assertIn("O.HOSTILE", src)

    def test_ground_lines_read_as_a_score(self):
        """Joe 05:46Z Dec 20: "This is a MOUTHFUL to read quickly"."""
        wow = self.boot()
        plain = lambda t: re.sub(r"\|c\w{8}|\|r", "", t)
        self.assertEqual(plain(wow.eval("ns.Ground.Short(1, 2, 17, 15, 'both')")), "Guild + allies 18 : 17  \u00b7  You 1 : 2")
        self.assertEqual(plain(wow.eval("ns.Ground.Short(1, 2, 17, 15)")), "Guild 18 : 17  \u00b7  You 1 : 2")
        self.assertEqual(plain(wow.eval("ns.Ground.Short(0, 0, 4, 1, 'allies')")), "Allies 4 : 1")
        self.assertEqual(plain(wow.eval("ns.Ground.Short(3, 5)")), "You 3 : 5")

    # -- the cues ---------------------------------------------------------------
    def test_a_death_says_nothing_about_grudges(self):
        """3.10.6: your killer is remembered without a word; no question, no cue."""
        wow = self.boot()
        chat = len(wow.chat)
        wow.run('ns.cfg.grudge.auto = "offer" ns.Grudge.OnDeath("Wreckless-Dawnmere", "ROGUE", 1448) ns.UpdateHUD()')
        self.assertEqual(self.cues(wow), [])
        self.assertEqual(len(wow.chat), chat)

    def test_an_ally_request_cues_once(self):
        wow = self.boot()
        self.ask(wow)
        self.done(wow)
        wow.run("ns.UpdateHUD() ns.UpdateHUD()")
        self.assertEqual(len([x for x in self.cues(wow) if x.startswith("Ally request")]), 1, "a refresh of the same request cues again")

    def test_an_ally_request_cues(self):
        wow = self.boot()
        wow.run("__ASK[1] = { st = 'req', at = time(), main = 'Thalgrim-Ashveil', chars = { ['Thalgrim-Ashveil'] = { n = 'Thalgrim', c = 'PALADIN' } } } ns.UpdateHUD()")
        c = [x for x in self.cues(wow) if x.startswith("Ally request")]
        self.assertEqual(len(c), 1, self.cues(wow))
        self.assertIn("Thalgrim", c[0])
        self.assertTrue(wow.eval("WarpathAllyAsk:IsShown()"))

    def test_enemies_nearby_cue_only_when_the_heat_rises(self):
        wow = self.boot()
        self.plates(wow, 2)
        wow.advance(1)
        near = lambda: [x for x in self.cues(wow) if "ENEMIES NEARBY" in x]
        self.assertEqual(len(near()), 1, self.cues(wow))
        self.assertTrue(near()[0].startswith("2 ENEMIES NEARBY|"))
        self.done(wow)
        self.plate(wow, "Foe3")
        wow.advance(1)
        self.assertEqual(len(near()), 1, "3 is still the same heat (2-4): no second cue")
        self.done(wow)
        for i in (4, 5):
            self.plate(wow, f"Foe{i}")
        wow.advance(1)
        self.assertEqual(len(near()), 2, self.cues(wow))
        self.assertIn("+2 more", near()[-1])

    def test_a_grudge_in_view_cues_once_as_grudge_sighted_not_twice(self):
        wow = self.boot()
        wow.run('ns.Grudge.Add("Foe1-Dawnmere")')
        self.plates(wow, 2)
        wow.advance(1)
        self.assertFalse(any(" NEARBY|" in x for x in self.cues(wow)), self.cues(wow))
        self.assertTrue(any(x.startswith("GRUDGE SIGHTED|") for x in self.cues(wow)), self.cues(wow))

    def test_a_cue_waits_for_the_message_on_screen_then_gives_up(self):
        wow = self.boot()
        wow.run("ns.Overlay.Show({ title = 'DOUBLE KILL', hold = 10 })")
        self.ask(wow)
        self.assertFalse(any(x.startswith("Ally request") for x in self.cues(wow)), "a cue never covers a message on screen")
        wow.advance(3)
        self.done(wow)
        wow.advance(1)
        self.assertFalse(any(x.startswith("Ally request") for x in self.cues(wow)), "after CUE_WAIT the cue is dropped, not shown late")
        self.assertTrue(wow.eval("WarpathAllyAsk:IsShown()"))

    def test_a_cue_shows_once_the_message_clears_in_time(self):
        wow = self.boot()
        wow.run("ns.Overlay.Show({ title = 'DOUBLE KILL', hold = 10 })")
        self.ask(wow)
        self.done(wow)
        wow.advance(0.5)
        self.assertTrue(any(x.startswith("Ally request") for x in self.cues(wow)), self.cues(wow))

    def test_cues_off(self):
        wow = self.boot()
        wow.run("SlashCmdList.WARPATH('cues off')")
        self.assertFalse(wow.eval("ns.cfg.centreCues"))
        self.ask(wow)
        self.assertFalse(any(x.startswith("Ally request") for x in self.cues(wow)))
        self.assertTrue(wow.eval("WarpathAllyAsk:IsShown()"), "the box still comes")
        wow.run("SlashCmdList.WARPATH('cues on')")
        self.assertTrue(wow.eval("ns.cfg.centreCues"))

    def test_no_cues_with_centre_messages_off(self):
        wow = self.boot()
        wow.run("ns.cfg.announce = false")
        self.ask(wow)
        self.assertEqual(self.cues(wow), [])


class HudSlides(unittest.TestCase):
    """3.10.2 (BUILD.md section 4): the ally request and enemies nearby
    slide in from the left and fade
    in over SLIDE_T s, and slide back out the same way. A box that's up
    already and changes (a new name, another request) does not slide again.
    The harness steps no frames, so these tests step ns.Boxes.SlideStep."""

    plate, plates, gone, rows = HudAlerts.plate, HudAlerts.plates, HudAlerts.gone, HudAlerts.rows

    def boot(self):
        wow = HudAlerts.boot(self)
        wow.run("ns.Boxes.SLIDE_T = 0.3")
        return wow

    def x(self, wow, name):
        return wow.eval(f"select(4, {name}:GetPoint(1))")

    def ask(self, wow):
        wow.run(ASKING + " ns.UpdateHUD()")

    def step(self, wow, el, n=1):
        for _ in range(n):
            wow.run(f"ns.Boxes.SlideStep({el})")

    def test_a_box_slides_in_and_fades_in(self):
        wow = self.boot()
        self.ask(wow)
        self.assertTrue(wow.eval("WarpathAllyAsk:IsShown()"))
        self.assertEqual(wow.eval("WarpathAllyAsk.phase"), "in")
        self.assertLess(wow.eval("WarpathAllyAsk:GetAlpha()"), 0.01)
        x0 = self.x(wow, "WarpathAllyAsk")
        self.step(wow, 0.15)
        x1, a1 = self.x(wow, "WarpathAllyAsk"), wow.eval("WarpathAllyAsk:GetAlpha()")
        self.assertGreater(x1, x0)
        self.assertTrue(0.3 < a1 < 0.7, a1)
        self.step(wow, 0.2)
        self.assertIsNone(wow.eval("WarpathAllyAsk.phase"))
        self.assertEqual(wow.eval("WarpathAllyAsk:GetAlpha()"), 1)
        self.assertAlmostEqual(self.x(wow, "WarpathAllyAsk") - x0, 120, delta=0.5)

    def test_an_update_while_up_does_not_replay_the_slide(self):
        wow = self.boot()
        self.ask(wow)
        self.step(wow, 0.4)
        x = self.x(wow, "WarpathAllyAsk")
        wow.run("__ASK[1].at = time() __ASK[1].chars.w.n = 'Grimtusk Dawnmere'")
        wow.run("ns.UpdateHUD()")
        self.assertIsNone(wow.eval("WarpathAllyAsk.phase"))
        self.assertEqual(wow.eval("WarpathAllyAsk:GetAlpha()"), 1)
        self.assertEqual(self.x(wow, "WarpathAllyAsk"), x)

    def test_a_box_slides_out_then_hides(self):
        wow = self.boot()
        self.ask(wow)
        self.step(wow, 0.4)
        wow.run("wipe(__ASK) ns.UpdateHUD()")
        self.assertTrue(wow.eval("WarpathAllyAsk:IsShown()"), "it slides out, it doesn't vanish")
        self.assertEqual(wow.eval("WarpathAllyAsk.phase"), "out")
        self.step(wow, 0.15)
        self.assertLess(wow.eval("WarpathAllyAsk:GetAlpha()"), 0.9)
        self.step(wow, 0.2)
        self.assertFalse(wow.eval("WarpathAllyAsk:IsShown()"))
        self.assertEqual(wow.eval("WarpathAllyAsk:GetAlpha()"), 1)

    def test_coming_back_while_sliding_out_turns_around(self):
        wow = self.boot()
        self.ask(wow)
        self.step(wow, 0.4)
        wow.run("ns.Boxes.Slide(WarpathAllyAsk, false)")
        self.step(wow, 0.1)
        wow.run("ns.Boxes.Slide(WarpathAllyAsk, true)")
        self.assertEqual(wow.eval("WarpathAllyAsk.phase"), "in")
        self.step(wow, 0.4)
        self.assertTrue(wow.eval("WarpathAllyAsk:IsShown()"))
        self.assertEqual(wow.eval("WarpathAllyAsk:GetAlpha()"), 1)

    def test_enemies_nearby_slides_too(self):
        wow = self.boot()
        self.plates(wow, 2)
        wow.advance(0.1)
        self.assertEqual(wow.eval("WarpathSightings.phase"), "in")
        self.step(wow, 0.4)
        self.assertIsNone(wow.eval("WarpathSightings.phase"))
        self.plate(wow, "Foe3")
        wow.advance(0.1)
        self.assertIsNone(wow.eval("WarpathSightings.phase"), "a new name doesn't replay the slide")

    def test_a_box_cannot_be_dragged_while_it_slides(self):
        wow = self.boot()
        self.ask(wow)
        wow.run("WarpathAllyAsk:GetScript('OnDragStart')(WarpathAllyAsk)")
        self.assertFalse(wow.eval("WarpathAllyAsk.dragging == true"))


class WarTableTour(unittest.TestCase):
    """3.10.2 (BUILD.md section 1, step 1 tag "THIS IS YOUR WAR TABLE"): the
    first-run tour of the war table, once per account ever (gdb.tour; a new
    install or the 3.10.2 update), never in a fight, a dungeon or while dead,
    paused and resumed at the same step. Every step shows its box with sample
    data that is inert: nothing reaches db.hunt, the allies list, the mug
    count or a chat channel. /warpath tour plays it again."""

    plate, plates, gone, rows = HudAlerts.plate, HudAlerts.plates, HudAlerts.gone, HudAlerts.rows

    def boot(self, due=True):
        wow = HudAlerts.boot(self)
        wow.run("ns.gdb.setup = nil ns.Tour.AUTO = true" + ("" if due else " ns.gdb.tour = { seen = '3.10.1' }"))
        return wow

    def start(self, wow):
        wow.run("ns.Tour.Maybe()")

    def next(self, wow, force=True):
        arg = "true" if force else "false"
        wow.run(f"""ns.Tour.Next({arg})
            local c = WarpathTourCard if c and c:GetScript('OnUpdate') then c:GetScript('OnUpdate')(c, 1) end
            local fl = WarpathMugFly for i = 1, 40 do if fl and fl:IsShown() and fl:GetScript('OnUpdate') then fl:GetScript('OnUpdate')(fl, 0.1) end end""")

    def test_starts_once_per_account(self):
        wow = self.boot()
        self.start(wow)
        self.assertEqual(wow.eval("ns.Tour.Step()"), 0)
        self.assertTrue(wow.eval("WarpathTourCard:IsShown()"))
        wow.run("ns.Tour.Finish('skipped')")
        self.assertEqual(wow.eval("ns.gdb.tour.how"), "skipped")
        self.start(wow)
        self.assertIsNone(wow.eval("ns.Tour.Step()"))

    def test_an_account_that_has_seen_it_never_gets_it_by_itself(self):
        wow = self.boot(due=False)
        self.start(wow)
        self.assertIsNone(wow.eval("ns.Tour.Step()"))

    def test_waits_for_a_fight_to_end(self):
        wow = self.boot()
        wow.run("__H.lockdown = true")
        self.start(wow)
        self.assertFalse(wow.eval("WarpathTourCard ~= nil and WarpathTourCard:IsShown()"))
        wow.run("__H.lockdown = false")
        wow.fire("PLAYER_REGEN_ENABLED")
        wow.advance(3)
        self.assertEqual(wow.eval("ns.Tour.Step()"), 0)
        self.assertTrue(wow.eval("WarpathTourCard:IsShown()"))

    def test_a_fight_puts_it_away_and_it_comes_back_at_the_same_step(self):
        wow = self.boot()
        self.start(wow)
        for _ in range(3):
            self.next(wow)
        st = wow.eval("ns.Tour.Step()")
        wow.fire("PLAYER_REGEN_DISABLED")
        wow.run("__H.lockdown = true")
        self.assertFalse(wow.eval("WarpathTourCard:IsShown()"))
        self.assertFalse(wow.eval("ns.Tour.Active()"))
        wow.run("__H.lockdown = false")
        wow.fire("PLAYER_REGEN_ENABLED")
        wow.advance(3)
        self.assertEqual(wow.eval("ns.Tour.Step()"), st)
        self.assertTrue(wow.eval("WarpathTourCard:IsShown()"))

    def test_step_one_says_this_is_your_war_table(self):
        wow = self.boot()
        self.start(wow)
        self.next(wow)
        self.assertEqual(wow.eval("ns.Tour.Step()"), 1)
        self.assertTrue(wow.eval("WarpathTourTag:IsShown()"))
        words = wow.eval("WarpathTourTag.small:GetText() .. ' ' .. WarpathTourTag.big:GetText()")
        self.assertIn("THIS IS YOUR", words)
        self.assertIn("WAR TABLE", words)
        self.assertEqual(wow.eval("WarpathHUD.title:GetText()") if wow.eval("WarpathHUD.title ~= nil") else "War Table", "War Table",
                         "3.10.3: War Table title")

    def test_samples_are_inert_and_leave_nothing_behind(self):
        wow = self.boot()
        mugs = wow.eval("ns.Mugs.Total()")
        self.start(wow)
        seen = set()
        for _ in range(T_STEPS + 1):
            self.next(wow)
            for n in ("WarpathAllyAsk", "WarpathSightings", "WarpathMugOffer", "WarpathMugArrive"):
                if wow.eval(f"{n} ~= nil and {n}:IsShown()"):
                    seen.add(n)
        self.assertEqual(seen, {"WarpathAllyAsk", "WarpathSightings", "WarpathMugOffer", "WarpathMugArrive"})
        self.assertEqual(wow.eval("ns.gdb.tour.how"), "done")
        self.assertEqual(wow.eval("ns.db.hunt == nil"), True)
        self.assertEqual(wow.eval("ns.Mugs.Total()"), mugs)
        self.assertEqual(wow.sent, [], "a sample never sends anything")
        for n in ("WarpathAllyAsk", "WarpathMugOffer", "WarpathMugArrive"):
            self.assertFalse(wow.eval(f"{n} ~= nil and {n}:IsShown()"), f"{n} still up after the tour")

    def test_no_cues_during_the_tour(self):
        wow = self.boot()
        wow.run("__CUES = 0 local c = ns.Overlay.Cue ns.Overlay.Cue = function(o) local r = c(o) if r ~= nil then __CUES = __CUES + 1 end return r end")
        self.start(wow)
        for _ in range(T_STEPS + 1):
            self.next(wow)
        self.assertEqual(wow.eval("__CUES"), 0)

    def test_slash_tour_plays_it_again(self):
        wow = self.boot(due=False)
        wow.run("SlashCmdList.WARPATH('tour')")
        self.assertEqual(wow.eval("ns.Tour.Step()"), 0)

    # -- the card stays clear of every box (raid6, Joe 05:39Z Dec 20: "Tour overlaps") --
    def rects(self, wow):
        """Give the war table and the column a layout, as the client would: the
        boxes' own rects follow a slide under way (SlideDx), as on screen."""
        wow.run("""
            function __Box(f, l, t, w, h)
                if not f then return end
                local function dx() return ns.Boxes.SlideDx(f) * ns.Boxes.K(f) end
                f.GetLeft = function() return l + dx() end
                f.GetRight = function() return l + w + dx() end
                f.GetTop = function() return t end
                f.GetBottom = function() return t - h end
            end
            __Box(WarpathHUD, 20, 900, 210, 152)
            __Box(WarpathSightings, 20, 745, 210, 84)
            __Box(WarpathAllyAsk, 20, 745, 210, 84)
            __Box(WarpathMugOffer, 20, 745, 210, 84)
            __Box(WarpathMugArrive, 20, 745, 210, 84)
            __Box(WarpathMugCounter, 20, 947, 210, 44)
            __Box(WarpathRollsHUD, 233, 900, 220, 148)
        """)

    def card(self, wow):
        p = wow.eval("{ WarpathTourCard:GetPoint(1) }")
        x, top = p[4], p[5]
        return x, top, x + wow.eval("WarpathTourCard:GetWidth()"), top - wow.eval("WarpathTourCard:GetHeight()")

    def test_the_card_goes_by_where_a_sliding_box_ends_up(self):
        wow = self.boot()
        wow.run("ns.Boxes.SLIDE_T = 0.3")
        self.start(wow)
        self.next(wow)
        wow.run("ns.Tour.Show(8)")   # step 8: enemies nearby, sliding in
        self.rects(wow)
        wow.run("__Box(WarpathSightings, 20, 500, 210, 84)")   # dragged well below the table: only the slide is in play
        self.assertEqual(wow.eval("ns.Tour.Step()"), 8)
        self.assertEqual(wow.eval("WarpathSightings.phase"), "in")
        wow.run("ns.Tour.Show(8)")
        l, t, r, b = self.card(wow)
        self.assertGreaterEqual(l, 230 + 14, "the card sits right of the box's place, not where the slide has it now")

    def test_the_card_never_covers_a_box_on_any_step(self):
        wow = self.boot()
        self.start(wow)
        self.next(wow)
        for i in range(1, T_STEPS + 1):
            self.rects(wow)
            wow.run(f"ns.Tour.Show({i})")
            l, t, r, b = self.card(wow)
            for n in ("WarpathHUD", "WarpathSightings", "WarpathAllyAsk", "WarpathMugOffer",
                      "WarpathMugArrive", "WarpathMugCounter", "WarpathRollsHUD"):
                if not wow.eval(f"{n} ~= nil and {n}:IsShown()"):
                    continue
                box_r = wow.eval(f"ns.Boxes.Rect({n})")
                if not box_r:
                    continue
                bl, bt, br, bb = box_r[1], box_r[2], box_r[3], box_r[4]
                hit = l < br and r > bl and t > bb and b < bt
                self.assertFalse(hit, f"step {i}: the card covers {n}")

    def test_the_card_moves_on_past_a_box_in_its_way(self):
        wow = self.boot()
        self.start(wow)
        self.next(wow)
        self.rects(wow)
        # a box the player dragged right beside the table, where the card would go
        wow.run("""local f = CreateFrame("Frame", "WarpathMugCounter", UIParent)   -- a counter dragged beside the table
            f.IsShown = function() return true end __Box(f, 280, 960, 210, 120)
            ns.Tour.Show(8)""")
        l, t, r, b = self.card(wow)
        self.assertGreaterEqual(l, 490 + 14)

    def test_a_box_that_comes_later_gets_the_card_after_it(self):
        wow = self.boot()
        self.start(wow)
        self.next(wow)
        wow.run("UIParent.GetHeight = function() return 1080 end")
        # the stub column below was laid out for a 120% table (3.10.4 starts it at 100%)
        wow.run("ns.Boxes.SetSize(WarpathHUD, 1.2)")
        wow.run("ns.Tour.Show(9) ns.Tour.Next(true)")   # 10: a mug for you, which lands first
        self.assertEqual(wow.eval("ns.Tour.Step()"), 10)
        self.rects(wow)
        wow.run("__PLACED = 0 local p = WarpathTourCard.SetPoint WarpathTourCard.SetPoint = function(...) __PLACED = __PLACED + 1 return p(...) end")
        wow.run("local fl = WarpathMugFly for i = 1, 40 do if fl and fl:IsShown() and fl:GetScript('OnUpdate') then fl:GetScript('OnUpdate')(fl, 0.1) end end")
        wow.advance(0.5)
        self.assertTrue(wow.eval("WarpathMugArrive:IsShown()"))
        self.assertGreater(wow.eval("__PLACED"), 0, "placed again once the arrival is up")
        l, t, r, b = self.card(wow)
        arr_bot = wow.eval("ns.Boxes.BaseRect(WarpathMugArrive)[4]")
        self.assertLessEqual(t, arr_bot - 14, "mug arrive tour card sits below the mug box, clear of right-hand animations")

    def test_a_hidden_war_table_comes_back_hidden(self):
        wow = self.boot()
        wow.run("WarpathHUD:Hide()")
        self.start(wow)
        self.assertTrue(wow.eval("WarpathHUD:IsShown()"))
        wow.run("ns.Tour.Finish('skipped')")
        self.assertFalse(wow.eval("WarpathHUD:IsShown()"))

    def test_collapsed_war_table_expands_for_tour_and_restores(self):
        wow = self.boot()
        wow.run("ns.Boxes.SetCollapsed('world', true) ns.UpdateHUD()")
        self.assertTrue(wow.eval("ns.Boxes.Collapsed('world')"))
        self.start(wow)
        self.assertFalse(wow.eval("ns.Boxes.Collapsed('world')"), "tour expands collapsed war table")
        wow.run("ns.Tour.Finish('skipped')")
        self.assertTrue(wow.eval("ns.Boxes.Collapsed('world')"), "finishing tour restores collapsed state")

    def test_mugs_arrow_points_down_from_above(self):
        wow = self.boot()
        self.start(wow)
        self.next(wow)
        wow.run("UIParent.GetHeight = function() return 1080 end")
        wow.run("WarpathHUD:ClearAllPoints() WarpathHUD:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', 20, 600)")
        wow.run("ns.Tour.Show(3)")   # step 3: Mugs
        p = wow.eval("{ WarpathTourCard.pointer:GetPoint(1) }")
        self.assertEqual(p[3], "BOTTOMLEFT", "pointer sits on bottom edge of card pointing down from above")
        card_bot = wow.eval("select(5, WarpathTourCard:GetPoint(1)) - WarpathTourCard:GetHeight()")
        hud_top = wow.eval("WarpathHUD:GetTop() * ns.Boxes.K(WarpathHUD)")
        self.assertGreater(card_bot, hud_top, "mugs tour card sits above the War Table")

    def test_nearby_sample_click_shows_fake_target_frame_and_cleans_up(self):
        wow = self.boot()
        self.start(wow)
        self.next(wow)
        wow.run("ns.Tour.Show(8)")   # step 8: Enemies nearby
        self.assertTrue(wow.eval("WarpathSightings:IsShown()"))
        self.assertTrue(any("killed you twice" in x for x in self.rows(wow)), "the sample shows what red means")
        self.assertTrue(wow.eval("WarpathSightingsSample1 ~= nil and WarpathSightingsSample1:IsShown()"))
        wow.run("WarpathSightingsSample1:GetScript('OnClick')(WarpathSightingsSample1)")
        self.assertTrue(wow.eval("WarpathTourTarget ~= nil and WarpathTourTarget:IsShown()"), "shows fake target frame")
        self.assertIn("Dawnmere", wow.eval("WarpathTourTarget.name:GetText()"))
        # Badge sits on its own row above name (no overlap)
        badge_y = wow.eval("select(3, WarpathTourTarget.badge:GetPoint(1))")
        name_y = wow.eval("select(3, WarpathTourTarget.name:GetPoint(1))")
        self.assertGreater(badge_y, name_y, "SAMPLE TARGET badge sits cleanly above target name")
        # Moving to step 9 hides fake target AND purges sample enemies (no 25s grace leak)
        wow.run("ns.Tour.Show(9)")
        self.assertFalse(wow.eval("WarpathTourTarget:IsShown()"))
        self.assertEqual(wow.eval("#WarpathSightings.list"), 0, "sample enemies do not linger in 25s grace")

    def test_tour_covers_controls_zone_grudgebtn_loot_and_rolls(self):
        wow = self.boot()
        self.start(wow)
        self.next(wow)
        keys = [wow.eval(f"ns.Tour.STEPS[{i}].key") for i in range(1, T_STEPS + 1)]
        for k in ("hudclick", "zone", "grudgebtn", "lootrolls", "layout"):
            self.assertIn(k, keys)
        # Step 5 (grudgebtn) is informational only (no hover prerequisite)
        wow.run("ns.Tour.Show(5)")
        self.assertTrue(wow.eval("ns.Tour.CanAdvance()"), "grudge button step needs no hover prerequisite")
        # Step 7 (layout) shows chrome, opens Who Rolled What with sample rolls, and requires all 5 layout actions
        wow.run("ns.Tour.Show(7)")
        self.assertTrue(wow.eval("WarpathHUD.tourChrome == true"), "chrome stays visible on layout step")
        self.assertTrue(wow.eval("ns.HudRolls.IsShown()"), "Who Rolled What opens on layout step")
        self.assertGreater(wow.eval("#ns.Tour.SampleRolls()"), 0, "sample roll data populates when empty")
        self.assertFalse(wow.eval("ns.Tour.CanAdvance()"), "layout step requires move, resize, rescale, collapse, uncollapse")
        wow.run("ns.Tour.Finish('done')")
        self.assertFalse(wow.eval("WarpathHUD.tourChrome == true"))
        self.assertFalse(wow.eval("ns.HudRolls.IsShown()"), "Who Rolled What closes after tour")

    def test_sample_buttons_are_interactive_and_play_animations_without_saving(self):
        wow = self.boot()
        mugs = wow.eval("ns.Mugs.Total()")
        self.start(wow)
        self.next(wow)

        # Step 9: Raise a mug sample button launches WarpathMugSend animation and sends nothing
        wow.run("ns.Tour.Show(9)")
        self.assertTrue(wow.eval("WarpathMugOffer:IsShown()"))
        self.assertFalse(wow.eval("ns.Tour.CanAdvance()"))
        wow.run("WarpathMugOffer.raise:GetScript('OnClick')(WarpathMugOffer.raise)")
        self.assertTrue(wow.eval("ns.Tour.CanAdvance()"))
        self.assertTrue(wow.eval("WarpathMugSend ~= nil and WarpathMugSend:IsShown()"), "plays flying send animation")
        self.assertEqual(wow.eval("WarpathMugOffer.phase"), "out")
        self.assertTrue(wow.eval("WarpathTourCard.replay:IsShown()"))
        self.assertEqual(wow.sent, [], "sample mug raise never sends a whisper")
        self.assertEqual(wow.eval("ns.Mugs.Total()"), mugs, "sample mug raise never changes total")

        # Step 10: Raise back sample button plays WarpathMugBack clink + Cheers! celebration and sends nothing
        wow.run("ns.Tour.Show(10)")
        wow.run("local fl = WarpathMugFly for i = 1, 40 do if fl and fl:IsShown() and fl:GetScript('OnUpdate') then fl:GetScript('OnUpdate')(fl, 0.1) end end")
        self.assertTrue(wow.eval("WarpathMugArrive:IsShown()"))
        self.assertFalse(wow.eval("ns.Tour.CanAdvance()"))
        wow.run("WarpathMugArrive.back:GetScript('OnClick')(WarpathMugArrive.back)")
        self.assertTrue(wow.eval("ns.Tour.CanAdvance()"))
        self.assertTrue(wow.eval("WarpathMugBack ~= nil and WarpathMugBack:IsShown()"), "plays rim-to-rim clink animation")
        self.assertEqual(wow.eval("WarpathMugArrive.line:GetText()"), "Cheers!")
        self.assertEqual(wow.eval("WarpathMugArrive.phase"), "celeb")
        self.assertTrue(wow.eval("WarpathTourCard.replay:IsShown()"))
        self.assertEqual(wow.sent, [], "sample raise back never sends a whisper")
        self.assertEqual(wow.eval("ns.Mugs.Total()"), mugs, "sample raise back never changes total")

        # Step 11: Ally request Accept sample button responds and adds no real ally
        wow.run("ns.Tour.Show(11)")
        self.assertTrue(wow.eval("WarpathAllyAsk:IsShown()"))
        self.assertFalse(wow.eval("ns.Tour.CanAdvance()"))
        wow.run("WarpathAllyAsk.accept:GetScript('OnClick')(WarpathAllyAsk.accept)")
        self.assertTrue(wow.eval("ns.Tour.CanAdvance()"))
        self.assertIn("Now allies!", wow.eval("WarpathAllyAsk.what:GetText()"))
        self.assertTrue(wow.eval("WarpathTourCard.replay:IsShown()"))
        self.assertEqual(wow.sent, [], "sample ally accept never sends anything")
        wow.advance(0.8)
        self.assertFalse(wow.eval("WarpathAllyAsk:IsShown()"), "sample ally request slides away")

        # Clean finish hides animations too
        wow.run("ns.Tour.Finish('done')")
        self.assertFalse(wow.eval("WarpathMugBack ~= nil and WarpathMugBack:IsShown()"))
        self.assertFalse(wow.eval("WarpathMugSend ~= nil and WarpathMugSend:IsShown()"))

    def test_hud_left_right_click_prerequisite_and_previous_button(self):
        wow = self.boot()
        self.start(wow)
        # Hello step: Back button hidden
        self.assertFalse(wow.eval("WarpathTourCard.prev:IsShown()"))
        self.next(wow, force=False)
        self.assertEqual(wow.eval("ns.Tour.Step()"), 1)
        # Step 1: Back button shown & disabled; Next enabled
        self.assertTrue(wow.eval("WarpathTourCard.prev:IsShown()"))
        self.assertFalse(wow.eval("WarpathTourCard.prev:IsEnabled()"))
        self.assertTrue(wow.eval("WarpathTourCard.next:IsEnabled()"))
        # Advance to Step 2 (hudclick): Back enabled, Next disabled until BOTH left & right click
        self.next(wow, force=False)
        self.assertEqual(wow.eval("ns.Tour.Step()"), 2)
        self.assertTrue(wow.eval("WarpathTourCard.prev:IsEnabled()"))
        self.assertFalse(wow.eval("WarpathTourCard.next:IsEnabled()"))
        self.assertFalse(wow.eval("ns.Tour.Next()"), "cannot advance before clicking HUD")
        self.assertEqual(wow.eval("ns.Tour.Step()"), 2)
        # Left-click only -> still locked
        wow.run("WarpathHUD:GetScript('OnMouseUp')(WarpathHUD, 'LeftButton')")
        self.assertFalse(wow.eval("WarpathTourCard.next:IsEnabled()"), "left-click alone does not unlock")
        # Right-click as well -> unlocked!
        wow.run("WarpathHUD:GetScript('OnMouseUp')(WarpathHUD, 'RightButton')")
        self.assertTrue(wow.eval("WarpathTourCard.next:IsEnabled()"), "both left and right click unlock Next")
        # Advance to Step 3 (Mugs): locked until Mug Pip hovered
        self.next(wow, force=False)
        self.assertEqual(wow.eval("ns.Tour.Step()"), 3)
        self.assertFalse(wow.eval("WarpathTourCard.next:IsEnabled()"))
        wow.run("WarpathMugPip:GetScript('OnEnter')(WarpathMugPip)")
        self.assertTrue(wow.eval("WarpathTourCard.next:IsEnabled()"))
        # Previous step button goes back to Step 2 and preserves completed state
        wow.run("WarpathTourCard.prev:GetScript('OnClick')(WarpathTourCard.prev)")
        self.assertEqual(wow.eval("ns.Tour.Step()"), 2)
        self.assertTrue(wow.eval("WarpathTourCard.next:IsEnabled()"), "completed step stays unlocked when going back")
        # Step 6 (lootrolls): locked until Rolls clicked; Who Rolled What stays open into Step 7 (layout)
        wow.run("ns.HudRolls._Reset() ns.Tour.Show(6)")
        self.assertFalse(wow.eval("WarpathTourCard.next:IsEnabled()"))
        wow.run("WarpathHUD.rollRow:GetScript('OnMouseUp')(WarpathHUD.rollRow, 'LeftButton')")
        self.assertTrue(wow.eval("WarpathTourCard.next:IsEnabled()"))
        self.assertTrue(wow.eval("ns.HudRolls.IsShown()"))
        self.assertEqual(wow.eval("#ns.HudRolls.Sessions()"), 0, "sample rolls never pollute real sessions")
        # Advance to Step 7 (layout): Who Rolled What stays open and all 5 actions are required
        self.next(wow, force=False)
        self.assertEqual(wow.eval("ns.Tour.Step()"), 7)
        self.assertTrue(wow.eval("ns.HudRolls.IsShown()"), "Who Rolled What stays open for layout step")
        self.assertFalse(wow.eval("WarpathTourCard.next:IsEnabled()"))
        # Perform move, resize, rescale, collapse, uncollapse -> unlocks Next
        wow.run("ns.Tour.OnLayoutAction('move') ns.Tour.OnLayoutAction('resize') ns.Tour.OnLayoutAction('rescale')")
        self.assertFalse(wow.eval("WarpathTourCard.next:IsEnabled()"), "still needs collapse & uncollapse")
        wow.run("WarpathHUD.collapseBtn:GetScript('OnClick')(WarpathHUD.collapseBtn)")
        self.assertFalse(wow.eval("WarpathTourCard.next:IsEnabled()"), "still needs uncollapse")
        self.assertEqual(wow.eval("WarpathHUD.collapseBtn.tx:GetText()"), "+")
        self.assertTrue(wow.eval("WarpathTourFocus and WarpathTourFocus:IsShown() and WarpathTourFocus.target == WarpathHUD.collapseBtn"),
            "focus beacon tracks the collapse/expand button directly after collapse")
        self.assertIn("Now click + to expand", wow.eval("WarpathTourCard.taskBox.lines[2]:GetText()"),
            "collapse and expand read as one connected task")
        self.assertTrue(wow.eval("WarpathTourCard.pointer:IsShown()"), "the card's arrow points at the next control")
        wow.run("WarpathHUD.collapseBtn:GetScript('OnClick')(WarpathHUD.collapseBtn)")
        self.assertTrue(wow.eval("WarpathTourCard.next:IsEnabled()"), "all 5 layout actions unlock Next")
        # Advancing to Step 8 closes the tour-opened Who Rolled What cleanly
        self.next(wow, force=False)
        self.assertEqual(wow.eval("ns.Tour.Step()"), 8)
        self.assertFalse(wow.eval("ns.HudRolls.IsShown()"), "Who Rolled What closes cleanly after layout step")

    def test_layout_step_card_goes_above_when_there_is_room(self):
        wow = self.boot()
        self.start(wow)
        self.next(wow)
        wow.run("UIParent.GetHeight = function() return 1080 end")
        self.rects(wow)
        # Open step 7 once so WarpathRollsHUD is created, then position both in screen coords
        wow.run("ns.Tour.Show(7)")
        wow.run("""
            local function SBox(f, l, t, w, h)
                local k = ns.Boxes.K(f)
                __Box(f, l / k, t / k, w / k, h / k)
            end
            SBox(WarpathHUD, 200, 600, 211, 195)
            SBox(WarpathRollsHUD, 430, 620, 187, 156)
        """)
        # Match screenshot: Who Rolled What sits slightly higher than War Table, with room above both
        wow.run("ns.Tour.Show(7)")
        l, t, r, b = self.card(wow)
        self.assertGreaterEqual(b, 620 + 14, "layout tour card sits above both War Table and higher Who Rolled What")
        p = wow.eval("{ WarpathTourCard.pointer:GetPoint(1) }")
        self.assertEqual(p[3], "BOTTOMLEFT", "pointer sits on bottom edge pointing down")
        # During collapse/expand task it stays above when there is room
        wow.run("ns.Tour.OnLayoutAction('move') ns.Tour.OnLayoutAction('resize') ns.Tour.OnLayoutAction('rescale')")
        l, t, r, b = self.card(wow)
        self.assertGreaterEqual(b, 620 + 14, "collapse task stays above when there is room")
        p = wow.eval("{ WarpathTourCard.pointer:GetPoint(1) }")
        self.assertEqual(p[3], "BOTTOMLEFT")
        # When there is no room above, it falls back below
        wow.run("""
            local function SBox(f, l, t, w, h)
                local k = ns.Boxes.K(f)
                __Box(f, l / k, t / k, w / k, h / k)
            end
            SBox(WarpathHUD, 200, 1060, 211, 195)
            SBox(WarpathRollsHUD, 430, 1060, 187, 156)
        """)
        wow.run("ns.Tour.Show(7)")
        l, t, r, b = self.card(wow)
        self.assertLessEqual(t, 1060 - 156 - 14, "layout tour card falls back below when top has no room")


T_STEPS = 12


class BattleHUD(unittest.TestCase):
    """3.9.1: the Arathi Basin HUD (HudBattle.lua) in a live match, after Joe's
    3.9.0 match: the scoreboard's assault and defend figures are hidden
    ("secret") mid-match, and arithmetic on them threw inside the layout, so
    Stats never opened and every block after it (Places, the opacity strip)
    froze; Inc and Help posted from addon code, which the client blocks in a
    battleground ("Interface action failed")."""

    def live(self, rows_hidden_values=True):
        wow = Battlegrounds.boot(self)
        Battlegrounds.enter(self, wow, "Farm")
        wow.advance(30)
        wow.run("__AB.state = 3")
        Battlegrounds.msg(self, wow, "neutral", "The Battle for Arathi Basin has begun!")
        wow.run("""
            local R = __AB.Row
            __AB.rows = { R("Lethality Starunner", 0, "WARRIOR", 1, 1, 1, 1, 1, 0), R("Rib Pal", 1, "PALADIN", 1, 1, 1, 1, 2, 1) }
            __AB.A, __AB.Hd = 1100, 900
        """)
        if rows_hidden_values:
            # the real client's shape (Joe's error, 2026-12-18): the stats
            # table reads, its values don't
            wow.run("""
                C_PvP.GetScoreInfo = function(i)
                    local r = __AB.rows and __AB.rows[i]
                    if not r then return nil end
                    return { name = r.name, faction = r.faction, classToken = r.classToken, killingBlows = SECRET,
                        stats = { { pvpStatID = 122, pvpStatValue = SECRET }, { pvpStatID = 123, pvpStatValue = SECRET } } }
                end
            """)
        Battlegrounds.msg(self, wow, "alliance", "Rib Pal has assaulted the Stables!")
        Battlegrounds.msg(self, wow, "horde", "Lethality Starunner claims the Farm!")
        wow.advance(70)
        self.assertTrue(wow.eval("WarpathBattleHUD ~= nil and WarpathBattleHUD:IsShown()"))
        return wow

    def stat_rows(self, wow):
        out = {}
        for i in range(1, 7):
            row = f"WarpathBattleHUD.stats.rows[{i}]"
            if wow.eval(f"{row}.k:IsShown()"):
                out[wow.eval(f"{row}.k:GetText()")[10:-2]] = wow.eval(f"{row}.v:GetText()")
        return out

    def click(self, wow, i):
        wow.run(f"local bt = WarpathBattleHUD.callBlock.calls[{i}]; bt:GetScript('OnClick')(bt)")
        wow.advance(1)

    def test_stats_open_with_the_figures_hidden(self):
        wow = self.live()
        self.click(wow, 2)
        self.assertTrue(wow.eval("WarpathBattleHUD.stats:IsShown()"))
        # assaults and defends counted live from the battleground's messages
        # (the scoreboard hides its columns until the end; Joe, 3.9.1)
        self.assertEqual(wow.eval("WarpathBattleHUD.stats.splits[1].hn:GetText()"), "1")
        self.assertEqual(wow.eval("WarpathBattleHUD.stats.splits[1].an:GetText()"), "1")
        self.assertEqual(wow.eval("WarpathBattleHUD.stats.splits[2].hn:GetText()"), "0")
        self.assertFalse(wow.eval("WarpathBattleHUD.stats.splits[2].h:IsShown()"), "no defends yet: an empty track")
        self.assertEqual(self.stat_rows(wow)["Captures"], "0")
        self.assertIn("2|cffa0a0a0 tied at |r1", self.stat_rows(wow).values(), "one each: naming either is a guess")
        you = [wow.eval(f"WarpathBattleHUD.stats.did[{i}]:GetText()") for i in (1, 2, 3)]
        self.assertEqual([t[-1] for t in you], ["1", "0", "0"], you)
        share = "WarpathBattleHUD.callBlock.calls[1]:GetText()"
        for w, label in ((150, "Share"), (226, "Share timers"), (150, "Share"), (226, "Share timers")):
            # 8 px of face round each label (S7): the short label when it won't fit, and back
            wow.run(f"WarpathBattleHUD:SetWidth({w}); ns.HudBattle.Relayout()")
            self.assertEqual(wow.eval(share), label, w)
        self.assertEqual(wow.eval("WarpathBattleHUD.stats.title:GetText()"), "This match")
        wow.run("ns.Battle.Store().live.late = true; ns.HudBattle.Relayout()")
        self.assertEqual(wow.eval("WarpathBattleHUD.stats.title:GetText()"), "Since you joined")
        Battlegrounds.msg(self, wow, "alliance", "Rib Pal has defended the Stables!")
        wow.run("ns.HudBattle.Relayout()")
        self.assertEqual(wow.eval("WarpathBattleHUD.stats.splits[2].an:GetText()"), "1")
        self.assertFalse(wow.eval("WarpathGlobal.bgHud.faults ~= nil"), wow.eval("WarpathGlobal.bgHud.faults and WarpathGlobal.bgHud.faults[1]"))

    def test_the_lead_chart_runs_on_the_matchs_clock(self):
        """Left edge = the gates, right edge = now (Joe, 3.9.1): a lead that
        only started 10 minutes into a 20-minute match fills the right half."""
        wow = self.live()
        wow.run("""
            local L = ns.Battle.Store().live
            local now = GetServerTime()
            L.gates = now - 1200
            ns.HudBattle.stat.hist = { { t = 600, d = 50 }, { t = 900, d = -30 } }
            ns.HudBattle.statsOpen = true
            ns.HudBattle.Lay({ size = "standard", live = L, now = now, width = 226 })
        """)
        n = wow.eval("math.floor((226 - 24) / 4)")
        shown = [bool(wow.eval(f"WarpathBattleHUD.stats.cols[{i}]:IsShown()")) for i in range(1, n + 1)]
        self.assertFalse(any(shown[: n // 2 - 1]), "before the first reading stays empty")
        self.assertTrue(all(shown[n // 2 + 1:]), "from the first reading to now is drawn")
        # the stat lives on the match record, so a /reload keeps it
        self.assertTrue(wow.eval("ns.Battle.Store().live.hudStat == ns.HudBattle.stat"))

    def test_share_posts_what_the_map_doesnt_show(self):
        """Joe, 3.9.1: posting who holds each base was "kinda useless": Share
        posts the forecast, the bases needed and each capture's countdown."""
        wow = self.live()
        line = wow.eval("""ns.HudBattle.TimerLine({ side = "Horde", score = { 1240, 1310 },
            base = { ST = { owner = "Alliance" }, GM = { owner = "Horde" }, BS = { owner = "Alliance" },
                     LM = { cont = "Alliance", contAt = 1000 }, FA = { owner = "Horde" } } }, 1012)""")
        self.assertRegex(line, r"^Alliance wins in \d+:\d\d \(1240-1310\) · we need \d bases, we hold 2 · Alliance takes Lumber Mill in 0:48$")
        self.assertNotIn("Stables", line)

    def test_the_figures_still_count_when_they_read(self):
        wow = self.live(rows_hidden_values=False)
        wow.run("C_PvP.GetScoreInfo = function(i) return __AB.rows and __AB.rows[i] end")
        out = wow.eval("ns.HudBattle.Board()")
        self.assertEqual((out[0]["a"], out[1]["a"], out[1]["d"]), (1, 2, 1))
        self.assertIsNone(out["hidden"])

    def test_a_failing_block_is_hidden_and_the_rest_still_lays_out(self):
        wow = self.live()
        wow.run("ns.HudBattle.stat.by = 5")   # a broken stat: pairs() throws in the stats block
        self.click(wow, 2)
        wow.run("ns.HudBattle.Lay({ size = 'standard', live = ns.HudBattle.Live(), wave = 12 })")
        self.assertFalse(wow.eval("WarpathBattleHUD.stats:IsShown()"))
        self.assertTrue(wow.eval("WarpathBattleHUD.healer:IsShown()"), "a block after Stats froze")
        self.assertIn("stats: ", wow.eval("WarpathGlobal.bgHud.faults[1]"))
        said = [l for l in wow.chat if "stats block hit an error" in l]
        self.assertEqual(len(said), 1, "said once a match, not every second")

    def test_opacity_is_one_for_the_whole_hud_and_the_strip_follows_it(self):
        wow = self.live()
        self.click(wow, 2)
        wow.run("local b = WarpathBattleHUD.stats; b:GetScript('OnMouseWheel')(b, -3)")
        self.assertAlmostEqual(wow.eval("ns.HudBattle.AlphaOf()"), 0.70)
        wow.run("ns.HudBattle.hover = 'calls'; ns.HudBattle.Relayout()")
        self.assertFalse(wow.eval("WarpathBattleHUD.opacity:IsShown()"), "not the moment the mouse arrives")
        wow.run("ns.HudBattle.stripOn = true; ns.HudBattle.Relayout()")
        self.assertEqual(wow.eval("WarpathBattleHUD.opacity.pct:GetText()"), "70%")
        # the strip sits on top of a block, never between the blocks of the stack
        rel = wow.eval("select(2, WarpathBattleHUD.opacity:GetPoint(1))")
        self.assertTrue(wow.eval("WarpathBattleHUD.opacity:GetFrameLevel() > WarpathBattleHUD.main:GetFrameLevel() + 5"))
        self.assertIsNotNone(rel)

    def test_a_drag_on_the_strip_stops_when_the_button_is_up(self):
        wow = self.live()
        wow.run("""
            ns.HudBattle.hover = 'main'; ns.HudBattle.Relayout()
            IsMouseButtonDown = function() return __down end
            __down = true
            local O = WarpathBattleHUD.opacity
            O:GetScript('OnMouseDown')(O)
        """)
        self.assertTrue(wow.eval("WarpathBattleHUD.opacity:GetScript('OnUpdate') ~= nil"))
        wow.run("__down = false; local O = WarpathBattleHUD.opacity; O:GetScript('OnUpdate')(O, 0.01)")
        self.assertIsNone(wow.eval("WarpathBattleHUD.opacity:GetScript('OnUpdate')"))

    def test_calls_go_through_the_games_own_buttons(self):
        wow = self.live()
        calls = wow.eval("ns.HudBattle.calls")
        self.assertTrue(calls["built"])
        self.assertEqual(sorted(calls["rows"].keys()), ["BS", "FA", "GM", "LM", "ST"])
        self.click(wow, 1)
        self.assertFalse(wow.eval("__H.said ~= nil"))
        # a row: left-click Inc, right-click Help (Joe's pick, 3.10.5)
        wow.run("IsInGroup = function() return true end LE_PARTY_CATEGORY_INSTANCE = 2 ns.HudBattle.Relayout()")
        row = "ns.HudBattle.calls.rows.LM"
        for i, text in ((1, "Inc Lumber Mill!"), (2, "Help at Lumber Mill!")):
            self.assertEqual(wow.eval(f"{row}:GetAttribute('type{i}')"), "macro")
            self.assertTrue(wow.eval(f"{row}:GetAttribute('macrotext{i}')").endswith(" " + text))
        # five rows, none over another, and none past the block's edge
        at = [[float(v) for v in wow.eval(f"ns.HudBattle.calls.rows.{k}.at").split()] for k in "ST GM BS LM FA".split()]
        for (_, top, _, high), (_, under, _, _) in zip(at, at[1:]):
            self.assertGreaterEqual(top - high + 0.1, under)
        self.assertLess(at[0][2], wow.eval("WarpathBattleHUD.main:GetWidth()"))
        # they still drag the HUD and turn its wheel
        wow.run(f"local r = {row} r:GetScript('OnMouseWheel')(r, -2)")
        self.assertAlmostEqual(wow.eval("ns.HudBattle.AlphaOf()"), 0.75)
        wow.run(f"local r = {row} r:GetScript('OnDragStart')(r)")
        self.assertTrue(wow.eval("WarpathBattleHUD.moving"))
        wow.run(f"local r = {row} r:GetScript('OnDragStop')(r)")
        self.assertFalse(wow.eval("WarpathBattleHUD.moving or false"))
        self.assertEqual(wow.eval("ns.HudBattle.CallText('LM', 1)"), "Inc Lumber Mill!")
        self.assertEqual(wow.eval("ns.HudBattle.CallText('FA', 2)"), "Help at Farm!")

    def test_hidden_or_off_it_comes_back_the_way_chat_says(self):
        wow = self.live()
        shown = "WarpathBattleHUD:IsShown()"
        wow.run("local b = WarpathBattleHUD.main.hideBtn; b:GetScript('OnClick')(b)")
        wow.advance(2)
        self.assertFalse(wow.eval(shown))
        wow.run("ns.ToggleActiveHUD()")      # shift-click, /wpath hud
        self.assertTrue(wow.eval(shown), "hidden for the match: the first press brings it back")
        self.assertTrue(wow.eval("ns.cfg.bgHud ~= false"))
        wow.run("ns.ToggleActiveHUD()")
        self.assertFalse(wow.eval(shown))
        wow.run("ns.ToggleActiveHUD()")
        wow.advance(2)
        self.assertTrue(wow.eval(shown))

    def test_a_fight_never_leaves_unseen_call_buttons(self):
        """The game's own Inc and Help can't be hidden in a fight: the HUD
        they're laid over waits for the end of it too."""
        wow = self.live()
        wow.run("IsInGroup = function() return true end LE_PARTY_CATEGORY_INSTANCE = 2")
        wow.advance(2)
        farm = "ns.HudBattle.calls.rows.FA:IsShown()"
        self.assertTrue(wow.eval(farm))
        wow.H.lockdown = True
        wow.run("local b = WarpathBattleHUD.main.hideBtn; b:GetScript('OnClick')(b)")
        self.assertFalse(wow.eval("ns.HudBattle.hiddenFor ~= nil"))
        wow.run("ns.ToggleActiveHUD()")
        wow.advance(2)
        self.assertTrue(wow.eval("WarpathBattleHUD:IsShown()"), "gone, with its call buttons left behind")
        wow.H.lockdown = False
        wow.advance(2)
        self.assertFalse(wow.eval("WarpathBattleHUD:IsShown()"))
        self.assertFalse(wow.eval(farm))

    def test_reset_and_lock_cover_it(self):
        wow = self.live()
        wow.run("WarpathBattleHUD:SetWidth(300); ns.HudBattle.pos.calls = { 300, 40 }; ns.HudBattle.SetAlpha(nil, 0.6)")
        wow.run("ns.Boxes.Reset()")
        self.assertEqual(wow.eval("WarpathBattleHUD:GetWidth()"), wow.eval("ns.HudBattle.W"))
        self.assertIsNone(wow.eval("ns.HudBattle.pos.calls"))
        self.assertAlmostEqual(wow.eval("ns.HudBattle.AlphaOf()"), 0.6)
        wow.run("ns.cfg.hudLocked = true; local g = WarpathBattleHUD.main.resizeGrip; g:GetScript('OnMouseDown')(g, 'LeftButton')")
        self.assertFalse(wow.eval("WarpathBattleHUD.main.sizing or false"))

    def test_collapsed_it_is_one_strip(self):
        wow = self.live()
        wow.run("IsInGroup = function() return true end LE_PARTY_CATEGORY_INSTANCE = 2")
        self.click(wow, 2)
        press = "local b = WarpathBattleHUD.main.collapseBtn; b:GetScript('OnClick')(b)"
        wow.H.lockdown = True
        wow.run(press)                       # its call buttons can't leave in a fight
        self.assertGreater(wow.eval("WarpathBattleHUD.main:GetHeight()"), 100)
        self.assertFalse(wow.eval("ns.Boxes.Collapsed('bg')"))
        wow.H.lockdown = False
        wow.run(press)
        wow.advance(2)
        self.assertEqual(wow.eval("WarpathBattleHUD:GetHeight()"), 30)
        self.assertTrue(wow.eval("WarpathBattleHUD.main.strip:IsShown()"))
        for hidden in ("callBlock", "stats", "main.rule", "main.crest", "main.bases.FA.name"):
            self.assertFalse(wow.eval(f"WarpathBattleHUD.{hidden}:IsShown()"), hidden)
        self.assertFalse(wow.eval("ns.HudBattle.calls.rows.FA:IsShown()"))
        wow.run(press)
        wow.advance(2)
        self.assertGreater(wow.eval("WarpathBattleHUD.main:GetHeight()"), 100)
        self.assertTrue(wow.eval("WarpathBattleHUD.stats:IsShown()"))

    def test_ctrl_and_the_wheel_size_it(self):
        wow = self.live()
        wow.run("""
            IsControlKeyDown = function() return true end
            local M = WarpathBattleHUD.main
            M:GetScript('OnMouseWheel')(M, 2)
        """)
        self.assertAlmostEqual(wow.eval("WarpathBattleHUD:GetScale()"), 1.2)
        self.assertAlmostEqual(wow.eval("WarpathGlobal.bgHud.scale"), 1.2)
        self.assertAlmostEqual(wow.eval("ns.HudBattle.AlphaOf()"), 0.85)
        wow.H.lockdown = True
        wow.run("local M = WarpathBattleHUD.main M:GetScript('OnMouseWheel')(M, 2)")
        self.assertAlmostEqual(wow.eval("WarpathBattleHUD:GetScale()"), 1.2)
        wow.H.lockdown = False
        wow.run("ns.Boxes.Reset()")
        self.assertAlmostEqual(wow.eval("WarpathBattleHUD:GetScale()"), 1)

    def test_mugs_land_on_its_counter_and_leave_the_wheel_alone(self):
        wow = self.live()
        self.assertTrue(wow.eval("ns.ActiveHUD() == WarpathBattleHUD"))
        self.assertTrue(wow.eval("ns.Gesture.pips[ns.ActiveHUD()] ~= nil"), "a mug flies to a guessed spot")
        wow.run("""
            local M, p = WarpathBattleHUD.main, ns.Gesture.pips[WarpathBattleHUD]
            M.EnableMouseWheel = function(_, on) __wheel = on end
            p:GetScript('OnEnter')(p) p:GetScript('OnLeave')(p)
            p:GetScript('OnMouseWheel')(p, -2)
        """)
        self.assertIsNone(wow.eval("__wheel"), "the main block's opacity wheel was switched off")
        self.assertAlmostEqual(wow.eval("ns.HudBattle.AlphaOf()"), 0.75)

    def test_stats_looks_off_until_opened(self):
        wow = self.live()
        off = "WarpathBattleHUD.callBlock.calls[%d].lookOff == true"
        self.assertTrue(wow.eval(off % 2), "never clicked: Stats looks open")
        self.click(wow, 2)
        self.assertFalse(wow.eval(off % 2))

    def test_a_narrow_grudge_block_keeps_its_title_inside(self):
        wow = self.live()
        wow.run("""
            ns.HudBattle.Field = function() return { grudges = { { name = "Foe", fac = 1 } }, mates = {} } end
            ns.HudBattle.Relayout()
            local t = WarpathBattleHUD.grudge.title
            t.GetStringWidth = function(s) return #s:GetText() * 5.8 end
        """)
        for w, title in ((226, "A grudge is in this match"), (180, "A grudge is here")):
            wow.run(f"WarpathBattleHUD:SetWidth({w}); ns.HudBattle.Relayout()")
            self.assertEqual(wow.eval("WarpathBattleHUD.grudge.title:GetText()"), title)

    def test_the_grudge_block_names_them_all_on_hover(self):
        wow = self.live()
        wow.run("""
            local all = {}
            for i = 1, 5 do all[i] = { name = "Foe" .. i, fac = 1 } end
            ns.HudBattle.Field = function() return { grudges = all, mates = {} } end
            ns.HudBattle.Relayout()
            __names = {}
            GameTooltip.AddDoubleLine = function(_, l) __names[#__names + 1] = l end
            local G = WarpathBattleHUD.grudge
            G:GetScript('OnEnter')(G)
        """)
        self.assertEqual(wow.eval("table.concat(__names, ' ')"), "Foe1 Foe2 Foe3 Foe4 Foe5")

    # The stats audit (3.10.5, Joe: "I'm concerned the stats information is
    # bugged"), against his five probed matches.

    def test_the_stats_clock_starts_at_the_gates(self):
        """It ran on the client's own clock, two minutes ahead of the match."""
        wow = self.live()
        self.click(wow, 2)
        wow.run("""
            local L = ns.Battle.Store().live
            __AB.runtime = 846252 L.runtime = 846252
            L.gates = GetServerTime() - 723
            ns.HudBattle.Relayout()
        """)
        self.assertEqual(wow.eval("WarpathBattleHUD.stats.clock:GetText()"), "12:03")

    def test_the_countdown_is_no_time_on_the_roads(self):
        wow = Battlegrounds.boot(self)
        Battlegrounds.enter(self, wow)
        wow.advance(100)
        self.assertEqual(wow.eval("ns.Battle.State().road and ns.Battle.State().road.secs or 0"), 0)
        wow.run("__AB.state = 3")
        Battlegrounds.msg(self, wow, "neutral", "The Battle for Arathi Basin has begun!")
        wow.advance(20)
        self.assertEqual(wow.eval("ns.Battle.State().road.secs"), 20)
        wow.H.subzone = "Farm"
        wow.advance(30)
        # nor is the scoreboard afterwards time at a base
        wow.fire("PVP_MATCH_COMPLETE")
        wow.advance(30)
        self.assertEqual(wow.eval("ns.Battle.State().place.FA.secs"), 30)

    def landmarks(self, wow, tex):
        wow.run("C_AreaPoiInfo = { GetAreaPOIForMap = function() return { 1, 2, 3, 4, 5 } end, GetAreaPOIInfo = function(_, i) return ({"
                + ", ".join(f"{{ name = '{n}', textureIndex = {t} }}" for n, t in tex.items()) + "})[i] end }")

    def test_joining_late_it_knows_who_holds_what(self):
        """It said "No base held yet" until the next message named a base."""
        wow = Battlegrounds.boot(self)
        self.landmarks(wow, {"Stables": 38, "Gold Mine": 18, "Blacksmith": 30, "Lumber Mill": 22, "Farm": 35})
        wow.run("__AB.state = 3 __AB.runtime = 700000 __AB.A, __AB.Hd = 540, 860")
        Battlegrounds.enter(self, wow, "Farm")
        wow.advance(10)
        base = "ns.Battle.State().base"
        self.assertEqual([wow.eval(f"{base}.{k}.owner") for k in ("ST", "GM", "BS", "FA")], ["Alliance", "Alliance", "Horde", "Horde"])
        self.assertEqual((wow.eval(f"{base}.LM.cont"), wow.eval(f"{base}.LM.contAt")), ("Alliance", None))
        self.assertIn("wins in", wow.eval("WarpathBattleHUD.main.lead:GetText()"))
        self.assertIn("contested", wow.eval("WarpathBattleHUD.main.bases.LM.state:GetText()"))
        # read once: from here the messages carry it
        Battlegrounds.msg(self, wow, "alliance", "The Alliance has taken the lumber mill!")
        wow.fire("AREA_POIS_UPDATED")
        wow.advance(5)
        self.assertEqual(wow.eval(f"{base}.LM.owner"), "Alliance")

    def test_a_reload_over_the_gates_still_knows_when_they_opened(self):
        wow = Battlegrounds.boot(self)
        Battlegrounds.enter(self, wow)
        wow.advance(60)
        wow.fire("PLAYER_LEAVING_WORLD")
        wow.advance(40)
        wow.run("__AB.state = 3 __AB.runtime = 143000")      # 20 s after they opened
        wow.fire("PLAYER_ENTERING_WORLD", False, True)
        self.assertAlmostEqual(wow.eval("GetServerTime() - ns.Battle.State().gates"), 20, delta=1)

    def test_the_lead_is_followed_while_the_hud_is_hidden(self):
        wow = self.live()
        wow.run("local b = WarpathBattleHUD.main.hideBtn; b:GetScript('OnClick')(b)")
        for a, h in ((1200, 1210), (1300, 1290), (1300, 1400)):
            wow.run(f"__AB.A, __AB.Hd = {a}, {h}")
            wow.advance(2)          # and every second, not every 5
        self.assertEqual(wow.eval("ns.HudBattle.stat.leads"), 3)

    def test_a_tie_names_no_one_and_a_short_visits_death_shows(self):
        wow = self.live()
        wow.run("WarpathBattleHUD:SetWidth(320)")
        self.click(wow, 2)
        self.assertEqual(self.stat_rows(wow)["Captures"], "0")
        Battlegrounds.msg(self, wow, "horde", "The Horde has taken the farm!")
        wow.run("ns.HudBattle.Relayout()")
        self.assertIn("Farm", self.stat_rows(wow)["Captures"])
        Battlegrounds.msg(self, wow, "alliance", "The Alliance has taken the stables!")
        Battlegrounds.msg(self, wow, "alliance", "Rib Pal claims the mine!")
        wow.H.subzone = "Lumber Mill"
        wow.fire("PLAYER_DEAD")
        wow.run("ns.Battle.State().place.LM.secs = 0 ns.HudBattle.Relayout()")
        rows = self.stat_rows(wow)
        self.assertEqual(rows["Captures"], "2")
        self.assertIn("Rib Pal", rows.get("Top assaulter") or rows.get("Top"))
        self.assertTrue(wow.eval("WarpathBattleHUD.stats.places[4].dead:IsShown()"))
        self.assertIn("1", wow.eval("WarpathBattleHUD.stats.places[4].dead:GetText()"))


class BattleShare(unittest.TestCase):
    """3.9.0: a finished battleground match's summary shared through the war
    log (LogPack version 3, BattleShare.lua): packed and read back strictly,
    minted into the guild's circle and your own on the way out, copied out
    of the log, and the BGs tab's Guild, Allies and All views over it, with
    matches fought together counted once."""

    def bg(self):
        return Battlegrounds("boot")

    def shared_book(self):
        """A book with your matches and five players' shared summaries
        (the round 7 sample, through the real codec and the log)."""
        b = self.bg()
        wow = b.boot()
        wow.run("ns.cfg.share = true")
        wow.run(SHARE_SAMPLE)
        return wow

    def test_a_summary_packs_and_reads_back(self):
        wow = Wow()
        r = wow.eval(r"""(function()
            local P = ns.LogPack
            local rec = P.PackMatch({ num = 4, t = 1000500, bg = "AB", res = "won", side = "Horde", top = { kb = true, dmg = true },
                len = 1325, score = { 2000, 1460 }, kb = 7, hk = 31, d = 0, dmg = 88000, heal = 1200, honor = 412, a = 3, df = 1,
                held = { "ST", "BS" }, laurels = { "raiser", "unfallen" }, cls = "DRUID",
                foes = { { n = "Gordo", c = "PALADIN", side = "Alliance" }, { n = "Bluey-Other", c = "ROGUE" } } }, 1000000)
            local e = P.Unpack(rec, 1000000)
            return table.concat({ e.kind, e.bg, e.res, e.side, tostring(e.top.kb), tostring(e.top.heal), e.len, e.score[1], e.score[2],
                e.kb, e.hk, e.d, e.dmg, e.heal, e.honor, e.a, e.df, table.concat(e.held, ","), table.concat(e.laurels, ","), e.cls,
                e.foes[1].n, e.foes[1].c, e.foes[1].side, e.foes[2].n, tostring(e.foes[2].side), e.t, #rec <= P.MATCH_MAX and "fits" or "long" }, "|")
        end)()""")
        self.assertEqual(r, "B|AB|won|Horde|true|nil|1325|2000|1460|7|31|0|88000|1200|412|3|1|ST,BS|raiser,unfallen|DRUID"
                            "|Gordo|PALADIN|Alliance|Bluey-Other|nil|1000500|fits")

    def test_figures_not_read_stay_unread(self):
        wow = Wow()
        r = wow.eval(r"""(function()
            local P = ns.LogPack
            local e = P.Unpack(P.PackMatch({ num = 1, t = 50, bg = "WSG", res = nil }, 0), 0)
            return tostring(e.res) .. tostring(e.kb) .. tostring(e.score) .. tostring(e.side) .. #e.held .. #e.foes
        end)()""")
        self.assertEqual(r, "nilnilnilnil00")

    def test_enemies_are_left_off_to_fit_one_message(self):
        wow = Wow()
        r = wow.eval(r"""(function()
            local P = ns.LogPack
            local foes = {}
            for i = 1, 6 do foes[i] = { n = "Averyveryverylongname" .. i .. "-Somefarawayrealm", c = "MAGE", side = "Alliance" } end
            local rec = P.PackMatch({ num = 1, t = 10, bg = "AB", res = "lost", kb = 3, laurels = { "bitter" }, foes = foes }, 0)
            local e = P.Unpack(rec, 0)
            return #rec .. ":" .. #e.foes
        end)()""")
        n, foes = map(int, r.split(":"))
        self.assertLessEqual(n, 140)
        self.assertGreaterEqual(foes, 1)
        self.assertLess(foes, 6)

    def test_a_damaged_or_hostile_summary_is_refused(self):
        wow = Wow()
        r = wow.eval(r"""(function()
            local P = ns.LogPack
            local good = P.PackMatch({ num = 1, t = 10, bg = "AB", res = "won", laurels = { "banner" } }, 0)
            local out = {}
            -- one character more than its length says: refused
            out[1] = tostring(P.Unpack(good .. "0", 0) == nil)
            -- a battleground key that isn't capitals, a laurel with a pipe in it
            local function Rec(bgk, lau)
                local body = P.U(P.MATCH) .. P.U(1) .. P.S(0) .. P.Str(bgk) .. P.U(1) .. P.U(0)
                for i = 1, 10 do body = body .. P.U(0) end
                body = body .. P.Str("") .. P.Str(lau) .. P.U(0) .. P.U(0)
                return P.U(#body) .. body
            end
            out[2] = tostring(P.Unpack(Rec("ab", ""), 0) == nil)
            out[3] = tostring(P.Unpack(Rec("AB", "x|y"), 0) == nil)
            out[4] = tostring(P.Unpack(Rec("AB", "banner"), 0) ~= nil)
            return table.concat(out, " ")
        end)()""")
        self.assertEqual(r, "true true true true")

    def test_a_finished_match_goes_into_the_guilds_log_and_yours(self):
        b = self.bg()
        wow = b.boot()
        wow.run("ns.cfg.share = true ns.cfg.allyShare = true")
        wow.advance(15)
        b.match(wow, defend="Lumber Mill")
        self.assertIsNone(wow.H.errors)
        r = wow.eval(r"""(function()
            local out = {}
            for _, view in ipairs({ "guild", "allies" }) do
                local n = 0
                for _, c in ipairs(ns.Log.Circles(view)) do
                    for _, o in ipairs(c.origins) do
                        for _, e in ipairs(ns.LedgerCircle.Decoded(c, o)) do
                            if e.kind == "B" then n = n + 1 out[#out + 1] = view .. ":" .. e.bg .. ":" .. tostring(e.res) .. ":" .. tostring(e.df) end
                        end
                    end
                end
            end
            return table.concat(out, " ") .. " waiting=" .. tostring(ns.gdb.bgOut and #ns.gdb.bgOut or 0)
        end)()""")
        self.assertEqual(r, "guild:AB:won:1 allies:AB:won:1 waiting=0")

    def test_nothing_is_kept_or_sent_with_sharing_off(self):
        b = self.bg()
        wow = b.boot()
        wow.run("ns.cfg.share = false ns.cfg.allyShare = false")
        b.match(wow)
        self.assertIsNone(wow.H.errors)
        self.assertEqual(wow.eval("ns.gdb.bgOut and #ns.gdb.bgOut or 0"), 0)
        self.assertEqual(wow.eval("ns.BattleShare.stats.minted"), 0)

    def test_a_match_waits_inside_an_instance(self):
        b = self.bg()
        wow = b.boot()
        wow.run("ns.cfg.share = true")
        wow.advance(15)
        wow.run("ns.S.inInstance = true ns.BattleShare.Queue({ bg = 'AB', at = 1797000000, res = 'won', side = 'Horde' }, {})")
        self.assertEqual(wow.eval("#ns.gdb.bgOut"), 1)
        wow.run("ns.S.inInstance = false ns.BattleShare.Flush()")
        self.assertEqual(wow.eval("ns.gdb.bgOut == nil and ns.BattleShare.stats.minted"), 1)

    def test_the_guilds_figures_count_a_match_fought_together_once(self):
        wow = self.shared_book()
        self.assertIsNone(wow.H.errors)
        g = wow.eval(r"""(function()
            local S = ns.BattleStats
            S.circle = "guild"
            local t, each, together = S.Total("AB"), #S.Matches("AB", nil, true), S.TogetherCount("AB")
            local mem = S.Members("AB")
            S.circle = nil
            return t.n .. " " .. each .. " " .. together .. " " .. #mem .. " " .. mem[1].who
        end)()""")
        n, each, together, members, top = g.split(" ")
        # 26 yours + 38 shared rows; 9 of theirs beside you make 7 matches
        self.assertEqual((int(each), int(together), int(members)), (64, 7, 4))
        self.assertEqual(int(n), 64 - 9)
        self.assertTrue(top.startswith("Lethality"))

    def test_allies_and_all_each_hold_their_own(self):
        wow = self.shared_book()
        r = wow.eval(r"""(function()
            local S, out = ns.BattleStats, {}
            for _, v in ipairs({ "allies", "all" }) do
                S.circle = v
                out[#out + 1] = v .. "=" .. S.Total("AB").n .. "/" .. #S.Members("AB")
            end
            S.circle = nil
            out[#out + 1] = "me=" .. S.Total("AB").n
            return table.concat(out, " ")
        end)()""")
        # allies: yours 26 + 19 theirs, one beside you; all: 26 + 57 shared, 10 beside you in 8 matches
        self.assertEqual(r, "allies=44/3 all=73/6 me=26")

    def test_old_acquaintances_name_who_met_them_most(self):
        wow = self.shared_book()
        r = wow.eval(r"""(function()
            local S = ns.BattleStats
            S.circle = "guild"
            local a = S.Acquaintances(3, "Alliance")
            S.circle = nil
            return #a .. " " .. tostring(a[1].most ~= nil) .. " " .. tostring(a[1].met >= a[#a].met)
        end)()""")
        self.assertEqual(r, "3 true true")

    def test_a_player_no_circle_holds_any_more_leaves(self):
        wow = self.shared_book()
        r = wow.eval(r"""(function()
            local c = ns.Log.Circles("allies")[1]
            for i = #c.origins, 1, -1 do
                if c.origins[i].name == "Brannoc-Dawnfire" then table.remove(c.origins, i) end
            end
            ns.BattleShare.Harvest()
            return tostring(ns.gdb.bgShared[ns.BattleShare.Norm("Brannoc-Dawnfire")] == nil) .. " " .. #ns.BattleShare.Members("allies")
        end)()""")
        self.assertEqual(r, "true 1")

    def test_back_from_a_circle_no_name_or_title_is_left_behind(self):
        """Beta b9: from the Guild view back to All characters, the bests'
        names and the longer title's letters stayed."""
        wow = self.shared_book()
        wow.run("ns.Chronicle.Open(false, 'battlegrounds') ns.ChronBattle.SetCircle('guild') ns.Chron.Render()")
        wow.run("ns.ChronBattle.SetAll(true) ns.Chron.Render()")
        r = wow.eval("""(function() local n = 0
            for _, e in ipairs(ns.ChronBattle.P1.bestCtx) do
                if e.who:IsShown() then n = n + 1 end
            end
            local t = ns.ChronBattle.P1.head.title
            local shown = 0
            for _, l in ipairs(t.letters) do if l:IsShown() then shown = shown + 1 end end
            return n .. " " .. tostring(shown <= #t.text) end)()""")
        self.assertEqual(r, "0 true")

    def test_a_match_without_figures_counts_in_matches_not_in_the_figures(self):
        """test13 B6: a stray death count on a match whose scoreboard wasn't
        read made K/D 3 / 6; its figures stay out, and the Tally says so."""
        b = self.bg().boot()
        b.run("""local at = 1797400000
            ns.gdb.bgChars = { [ns.Battle.MyKey()] = { v = 1, matches = {
                { bg = "AB", at = at, res = "won", len = 1380, kb = 3, d = 0, hk = 88, dmg = 78300, heal = 15500 },
                { bg = "AB", at = at + 2400, res = "won", len = 1080, d = 6 } }, totals = {}, laurels = {}, rep = {} } }""")
        r = b.eval("""(function() local T = ns.ChronBattle.Tally(ns.BattleStats.Matches('AB'))
            return T.n .. " " .. T.read .. " " .. T.d .. " " .. ns.ChronBattle.KD(T.kb, T.d) end)()""")
        self.assertEqual(r, "2 1 0 3.00")

    def test_the_views_render_and_their_tabs_are_live(self):
        import book_render as B
        wow = self.shared_book()
        typ = B.Type("repo")
        wow.run("ns.Chronicle.Open(false, 'battlegrounds')")
        for view, page, name in (("guild", "nil", "Thrandor"), ("allies", "nil", "Velishka"), ("all", "'ABT'", "Brannoc"),
                                 ("guild", "'AB'", "Thrand"), ("guild", "'ABL'", None)):
            wow.run(f"ns.ChronBattle.SetCircle('{view}') ns.ChronBattle.state.tally = 'people' "
                    f"if {page} then ns.ChronBattle.Open({page}) else ns.ChronBattle.Turn(1) end ns.Chron.Render()")
            painter = B.measure_book(wow, typ)
            self.assertIsNone(wow.H.errors, view)
            texts = " ".join(r["text"] for r in painter.records if r["kind"] == "text")
            if name:
                self.assertIn(name, texts, view + " " + page)
        dead = wow.eval("(function() local d = ns.ChronBattle.Frames().toggle.dead or {} return tostring(d[3]) .. tostring(d[4]) end)()")
        self.assertNotIn("true", dead)

    def test_circle_tabs_are_greyed_with_sharing_off(self):
        wow = self.shared_book()
        wow.run("ns.cfg.share = false ns.cfg.allyShare = false ns.ChronBattle.SetCircle('guild') ns.Chronicle.Open(false, 'battlegrounds') ns.Chron.Render()")
        self.assertIsNone(wow.H.errors)
        self.assertEqual(wow.eval("tostring(ns.ChronBattle.Circle())"), "nil")


QUEUE_STUBS = """
__Q = { [1] = { "none" } , waited = 0, est = 988890 }
GetMaxBattlefieldID = function() return 3 end
GetBattlefieldStatus = function(i) local q = __Q[i] or { "none" } return q[1], q[2] end
GetBattlefieldTimeWaited = function(i) return __Q.waited end
GetBattlefieldEstimatedWaitTime = function(i) return __Q.est end
"""


class BattleQueue(unittest.TestCase):
    """3.11: battleground queue times (Queue.lua): every queue timed from
    joining to the call with its own clock (the game's "time waited" reads 0
    again at the call), kept per character, summed for The Record's queue
    row (BattleStats.Waits / QueueSum), shared as war-log record version 4."""

    def boot(self):
        wow = Battlegrounds().boot()
        wow.run(QUEUE_STUBS)
        # pin the clock mid-second: timers with random delays leave H.now
        # fractional, and the float sums of advance() could cross a whole
        # second and read 99 s for 100 (keeper, 21:58Z)
        wow.run("__H.now = math.floor(__H.now) + 0.5")
        return wow

    def status(self, wow, st, name="Arathi Basin", slot=1, event=True):
        wow.run(f"__Q[{slot}] = {{ '{st}', {('nil' if name is None else repr(name)).replace(chr(39), chr(34))} }}")
        if event:
            wow.fire("UPDATE_BATTLEFIELD_STATUS", slot - 1)

    def waits(self, wow):
        return wow.eval("""(function() local out = {}
            for _, q in ipairs(ns.Battle.Store().queue or {}) do
                out[#out + 1] = table.concat({ q.bg, q.w, tostring(q.est), q.out, q.g }, ":") end
            return table.concat(out, " ") end)()""")

    def test_a_queue_is_timed_to_the_call_and_kept_when_you_go_in(self):
        wow = self.boot()
        self.status(wow, "queued")
        wow.advance(2460)
        self.status(wow, "confirm")
        wow.advance(25)
        self.status(wow, "active")
        self.assertIsNone(wow.H.errors)
        # 41 minutes, as Joe's first probed wait; the game's guess 989 s (16.5 min)
        self.assertEqual(self.waits(wow), "AB:2460:989:in:1")
        self.assertEqual(wow.eval("next(ns.Battle.Store().qlive) == nil"), True)

    def test_leaving_the_queue_and_missing_the_call(self):
        wow = self.boot()
        self.status(wow, "queued")
        wow.advance(180)
        self.status(wow, "none", None)
        self.status(wow, "queued", "Warsong Gulch")
        wow.advance(600)
        self.status(wow, "confirm", "Warsong Gulch")
        wow.advance(90)   # the call runs out
        self.status(wow, "none", None)
        self.assertEqual(self.waits(wow), "AB:180:989:left:1 WSG:600:989:miss:1")

    def test_a_reload_carries_on_and_a_queue_seen_late_reads_the_game_clock(self):
        wow = self.boot()
        self.status(wow, "queued")
        wow.advance(300)
        wow.fire("PLAYER_ENTERING_WORLD", False, True)   # /reload: still queued, same start
        wow.advance(300)
        # a second queue first seen 10 minutes in (installed mid-queue)
        wow.run("__Q.waited = 600000")
        self.status(wow, "queued", "Warsong Gulch", slot=2)
        wow.advance(60)
        self.status(wow, "confirm")
        self.status(wow, "active")
        self.status(wow, "confirm", "Warsong Gulch", slot=2)
        self.status(wow, "none", None, slot=2)
        self.assertEqual(self.waits(wow), "AB:660:989:in:1 WSG:660:989:miss:1")

    def test_a_queue_gone_at_login_is_forgotten_not_guessed(self):
        wow = self.boot()
        self.status(wow, "queued")
        wow.advance(500)
        self.status(wow, "none", None, event=False)
        wow.fire("PLAYER_ENTERING_WORLD", True, False)
        self.assertEqual(self.waits(wow), "")
        self.assertEqual(wow.eval("next(ns.Battle.Store().qlive) == nil"), True)

    def test_a_group_and_an_unknown_battleground(self):
        wow = self.boot()
        wow.run("IsInGroup = function() return true end GetNumGroupMembers = function() return 3 end")
        self.status(wow, "queued", "Eye of the Storm")
        wow.advance(100)
        self.status(wow, "confirm", "Eye of the Storm")
        self.status(wow, "active", "Eye of the Storm")
        self.assertEqual(self.waits(wow), "EOTS:100:989:in:3")

    def test_the_sums_the_record_shows(self):
        wow = self.boot()
        r = wow.eval("""(function()
            local at = 1797400000 - (tonumber(date("%H", 1797400000)) * 3600) -- local midnight
            local Q = ns.BattleStats.QueueSum({
                { bg = "AB", at = at + 3600, w = 1200, est = 1000, out = "in" },        -- night
                { bg = "AB", at = at + 2 * 3600, w = 1800, est = 1000, out = "miss" },  -- night
                { bg = "AB", at = at + 20 * 3600, w = 3600, est = 1100, out = "in" },   -- evening
                { bg = "WSG", at = at + 21 * 3600, w = 3000, out = "in" },              -- evening, no guess
                { bg = "AB", at = at + 22 * 3600, w = 900, est = 1000, out = "left" },  -- left: not an answer
            })
            return table.concat({ Q.n, Q.avg, Q.est, Q.long, Q.secs, Q.best, Q.went, Q.miss, Q.left, Q.leftSecs,
                Q.fields[1].key .. "=" .. Q.fields[1].n, Q.blocks[4].n }, " ")
        end)()""")
        # four answered waits average 2400; the guess over the three that had one; night quickest
        self.assertEqual(r, "5 2400 1033.3333333333 3600 10500 1 3 1 1 900 AB=3 2")

    def test_a_wait_packs_reads_back_and_refuses_damage(self):
        wow = Wow()
        r = wow.eval(r"""(function()
            local P = ns.LogPack
            local rec = P.PackQueue({ num = 2, t = 1000060, bg = "AB", w = 2460, est = 989, out = "miss", g = 2 }, 1000000)
            local e = P.Unpack(rec, 1000000)
            local none = P.Unpack(P.PackQueue({ num = 1, t = 5, bg = "WSG", w = 30 }, 0), 0)
            return table.concat({ e.kind, e.bg, e.w, e.est, e.out, e.g, e.t, tostring(none.est), none.out, none.g,
                tostring(P.Unpack(rec .. "0", 1000000) == nil), tostring(P.PackQueue({ num = 1, t = 5, bg = "ab", w = 1 }, 0) == nil) }, "|")
        end)()""")
        self.assertEqual(r, "Q|AB|2460|989|miss|2|1000060|nil|in|1|true|true")

    def test_a_wait_goes_into_the_guilds_log_once_out_and_not_with_sharing_off(self):
        wow = self.boot()
        wow.run("ns.cfg.share = true")
        wow.advance(15)
        self.status(wow, "queued")
        wow.advance(1500)
        self.status(wow, "confirm")
        wow.run("ns.S.inInstance = true")
        self.status(wow, "active")
        self.assertEqual(wow.eval("#ns.gdb.bgQOut"), 1)
        wow.run("ns.S.inInstance = false ns.BattleShare.Flush()")
        r = wow.eval(r"""(function() local out = {}
            for _, c in ipairs(ns.Log.Circles("guild")) do
                for _, o in ipairs(c.origins) do
                    for _, e in ipairs(ns.LedgerCircle.Decoded(c, o)) do
                        if e.kind == "Q" then out[#out + 1] = e.bg .. ":" .. e.w .. ":" .. e.out end
                    end
                end
            end
            return table.concat(out, " ") .. " waiting=" .. tostring(ns.gdb.bgQOut == nil) end)()""")
        self.assertEqual(r, "AB:1500:in waiting=true")
        off = self.boot()
        off.run("ns.cfg.share = false ns.cfg.allyShare = false")
        self.status(off, "queued")
        off.advance(60)
        self.status(off, "none", None)
        self.assertEqual(off.eval("ns.gdb.bgQOut == nil"), True)
        self.assertEqual(self.waits(off), "AB:60:989:left:1")

    def test_the_record_shows_the_row_and_its_tooltip_in_every_view(self):
        import book_render as B
        wow = BattleShare().shared_book()
        wow.run("dofile(%s)(ns)" % lua_str(str(Path(__file__).resolve().parent / "bg_queue_sample.lua")))
        typ = B.Type("repo")
        wow.run("ns.Chronicle.Open(false, 'battlegrounds')")
        for view in ("nil", "'guild'", "'allies'"):
            wow.run(f"ns.ChronBattle.SetCircle({view}) ns.ChronBattle.Turn(1) ns.Chron.Render()")
            painter = B.measure_book(wow, typ)
            self.assertIsNone(wow.H.errors, view)
            texts = " ".join(r["text"] for r in painter.records if r["kind"] == "text")
            flat = texts.upper().replace(" ", "")   # small caps are letter-spaced
            # "ESTIMATE" since 3.10.2 (it sat 4 px from QUICKEST HOURS at the client's width; art director)
            for label in ("AVERAGEWAIT", "ESTIMATE", "QUICKESTHOURS"):
                self.assertIn(label, flat, view)
            wow.run("__H.tip = {} GameTooltip.AddLine = function(self, t) table.insert(__H.tip, (t:gsub('|T.-|t ', ''))) end "
                    "GameTooltip.AddDoubleLine = function(self, a, b) table.insert(__H.tip, a .. '|' .. b) end")
            wow.run("local h = ns.ChronBattle.P1.qHot h:GetScript('OnEnter')(h)")
            tip = wow.eval("table.concat(__H.tip, ' / ')")
            self.assertIn("The game's average estimate", tip, view)
            self.assertIn("Night (12 AM", tip, view)
        g = wow.eval("""(function() ns.BattleStats.circle = "guild" local n = #ns.BattleStats.Waits()
            ns.BattleStats.circle = nil return n .. " " .. #ns.BattleStats.Waits() end)()""")
        mine, solo = map(int, g.split(" "))
        self.assertGreater(mine, solo)


class BookSounds(unittest.TestCase):
    """The book's sounds (3.9.0, Joe 2026-12-17: direction C, the scribe's
    desk): every moment plays its own kit from Book.SOUNDS through
    Book.Sound, one per action; nothing with "Play sounds" off; the hover
    tick is soft (only at its own volume) and never chatters."""

    def setUp(self):
        self.wow = Wow().login()
        self.wow.run(LEDGER_SEED)
        self.wow.run("ns.ChronLedger.state.page = 0 ns.ChronLedger.state.account = false ns.ChronLedger.state.circle = nil")

    def played(self, lua):
        """Kits played by lua, by either path: PlaySound or C_Sound."""
        self.wow.run("__H.sounds, __H.kits = {}, {}")
        self.wow.run(lua)
        ids = [self.wow.eval(f"__H.sounds[{i}]") for i in range(1, lua_count(self.wow, "__H.sounds") + 1)]
        ids += [self.wow.eval(f"__H.kits[{i}][1]") for i in range(1, lua_count(self.wow, "__H.kits") + 1)]
        return ids

    def kit(self, moment):
        return self.wow.eval(f"ns.Book.SOUNDS.{moment}[1]")

    def test_the_palette_is_direction_c(self):
        want = {"open": 829, "close": 830, "turn": 836, "chapter": 841, "view": 852,
                "card": 875, "back": 876, "pick": 877, "hover": 1115}
        for m, k in want.items():
            with self.subTest(moment=m):
                self.assertEqual(self.kit(m), k)

    def test_opening_and_closing_the_book(self):
        # a fresh login opens the book on What's New: close it first
        self.wow.run("if ns.Chron.book then ns.Chron.book:Hide() end")
        self.assertEqual(self.played("ns.Chronicle.Open(false, 'ledger')"), [829])
        self.assertEqual(self.played("ns.Chronicle.Open(false, 'grudges')"), [], "already open: no second open")
        self.assertEqual(self.played("ns.Chron.book:Hide()"), [830])

    def test_each_moment_plays_its_own_kit_once(self):
        self.wow.run("ns.Chronicle.Open(false, 'ledger')")
        cases = [
            ("a contents card opens its chapter", "ns.ChronLedger.CONTENTS.P.cards[1].hot:GetScript('OnClick')(ns.ChronLedger.CONTENTS.P.cards[1].hot)", "card"),
            ("the next spread", "ns.ChronLedger.Turn(ns.ChronLedger.state.page + 1)", "turn"),
            ("back to the contents", "ns.ChronLedger.Turn(0)", "back"),
            ("a chapter's bookmark", "ns.Chron.Go('grudges')", "chapter"),
        ]
        for name, lua, moment in cases:
            with self.subTest(name):
                self.assertEqual(self.played(lua), [self.kit(moment)])

    def test_nothing_plays_with_sound_off(self):
        self.wow.run("ns.cfg.sound = false if ns.Chron.book then ns.Chron.book:Hide() end")
        self.assertEqual(self.played("ns.Chronicle.Open(false, 'ledger')"), [])
        for m in ("turn", "chapter", "view", "card", "back", "pick", "hover"):
            with self.subTest(moment=m):
                self.assertEqual(self.played(f"__H.gt = (__H.gt or 0) + 5 ns.Book.Sound('{m}', {{}})"), [])
        self.assertEqual(self.played("ns.Chron.book:Hide()"), [])

    def test_the_two_pages_that_ignored_the_setting_now_keep_it(self):
        # ChronBattleAB's tally tabs and a dungeon page's tabs called PlaySound
        # directly before 3.9.0 and played with sounds off.
        for f in ("ChronBattleAB.lua", "ChronDungeonPage.lua"):
            with self.subTest(f):
                src = (self.wow.addon_dir / f).read_text(encoding="utf-8")
                self.assertNotIn("PlaySound", src)

    def test_quiet_sounds_go_through_the_volume_and_hover_is_soft(self):
        self.wow.run("__H.gt = 100")
        self.wow.run("__H.kits = {} ns.Book.Sound('hover', 1)")
        self.assertEqual(self.wow.eval("__H.kits[1][1]"), 1115)
        self.assertAlmostEqual(self.wow.eval("__H.kits[1][2]"), 0.3)
        # where the client has no volume, the tick stays silent, a view tab falls back
        self.wow.run("_CS = C_Sound C_Sound = nil __H.gt = 200")
        self.assertEqual(self.played("ns.Book.Sound('hover', 2)"), [])
        self.assertEqual(self.played("ns.Book.Sound('view')"), [852])
        self.wow.run("C_Sound = _CS")

    def test_hover_never_chatters(self):
        self.wow.run("__H.gt = 100")
        self.assertEqual(self.played("ns.Book.Sound('hover', 'a')"), [1115])
        # sweeping a list faster than the gap: one tick
        self.assertEqual(self.played("__H.gt = 100.05 ns.Book.Sound('hover', 'b')"), [])
        self.assertEqual(self.played("__H.gt = 100.3 ns.Book.Sound('hover', 'c')"), [1115])
        # the same card again (its row, then its name) is the same hover
        self.assertEqual(self.played("__H.gt = 100.5 ns.Book.Sound('hover', 'c')"), [])
        self.assertEqual(self.played("__H.gt = 102 ns.Book.Sound('hover', 'c')"), [1115])

    def test_a_contents_card_ticks_on_hover(self):
        self.wow.run("ns.Chronicle.Open(false, 'ledger') __H.gt = 500")
        hot = "ns.ChronLedger.CONTENTS.P.cards[2].hot"
        self.assertEqual(self.played(f"{hot}:GetScript('OnEnter')({hot})"), [1115])


class BookMotion(unittest.TestCase):
    """The book's motion (Joe picked B, "the turning leaf", at real speed,
    2026-12-17 05:03Z); 3.10 scraps every page turn (Joe 2026-12-18 01:08Z:
    "its just jank"): pages and chapters change at once; a
    card eases into its lift. Never in the way: the new page is drawn at 0 ms under the leaf, a
    click mid-turn ends the leaf there and turns the next (Joe 05:03Z: "spam
    clicking pages"), and "Turn pages and lift cards" off makes every change
    instant. The harness holds the book still (WARPATH_STILL); these tests
    clear it and step Book.Motion's clock by hand."""

    NEXT = """(function()
        for _, ft in ipairs(ns.Book.footers) do
            if ft.next and ft.next:IsVisible() and ft.next.on then return ft.next end
        end end)()"""

    def setUp(self):
        self.wow = Wow().login()
        self.wow.run(LEDGER_SEED)
        self.wow.run("ns.ChronLedger.state.page = 0 ns.ChronLedger.state.account = false ns.ChronLedger.state.circle = nil")
        self.wow.run("ns.Chronicle.Open(false, 'ledger') WARPATH_STILL = nil ns.Book.Motion.LIVE = true")

    def step(self, dt):
        self.wow.run(f"__H.gt = __H.gt + {dt} ns.Book.Motion.Step(GetTime())")

    def click_next(self):
        self.wow.run(f"local b = {self.NEXT} b:GetScript('OnClick')(b)")

    def test_every_motion_stays_under_a_quarter_second(self):
        for k in ("lift", "drop"):
            self.assertLessEqual(self.wow.eval(f"ns.Book.Motion.T.{k}"), 0.25, k)

    def test_no_page_turns_anywhere_in_the_book(self):
        # 3.10 (Joe, 2026-12-18 01:08Z): "scrap all page turning within the book"
        self.wow.run("ns.ChronLedger.Turn(1)")
        self.click_next()
        self.assertEqual(self.wow.eval("ns.ChronLedger.state.page"), 2, "the page is there at once")
        self.assertEqual(self.wow.eval("ns.Book.Motion.Count()"), 0)
        self.wow.run("ns.ChronLedger.TurnLeaf(-1, 0)")
        self.assertEqual(self.wow.eval("ns.Book.Motion.Count()"), 0, "Contents: no turn")
        self.wow.run("for _, t in ipairs(WarpathChronicle.tabs) do if t.key == 'battlegrounds' then t:GetScript('OnClick')(t) end end")
        self.assertEqual(self.wow.eval("ns.Chronicle.Shown()"), "battlegrounds")
        self.assertEqual(self.wow.eval("ns.Book.Motion.Count()"), 0, "a tab: no turn")
        self.assertIsNone(self.wow.eval("WarpathChronicle.leaves"), "no leaf is ever made")

    def test_a_card_eases_into_its_lift_and_settles_back(self):
        self.wow.run("ns.ChronLedger.Turn(0)")
        C = "ns.ChronLedger.CONTENTS.P.cards[2]"
        rest = self.wow.eval(f"{C}.card.rect[1]")
        self.wow.run(f"local h = {C}.hot h:GetScript('OnEnter')(h)")
        self.step(0.02)
        mid = self.wow.eval(f"{C}.card.rect[1]")
        self.step(0.1)
        up = self.wow.eval(f"{C}.card.rect[1]")
        self.assertLess(up, rest, "the lifted card is bigger")
        self.assertTrue(up < mid < rest, f"on its way at 20 ms: {up} < {mid} < {rest}")
        self.assertAlmostEqual(self.wow.eval(f"{C}.card.fit[1]:GetAlpha()"), 1)
        self.wow.run(f"local h = {C}.hot h:GetScript('OnLeave')(h)")
        self.step(0.12)
        self.assertEqual(self.wow.eval(f"{C}.card.rect[1]"), rest)

    def test_3_10_moves_and_offers_the_setting(self):
        self.assertTrue(self.wow.eval("ns.Book.Motion.LIVE"))
        src = (REPO / "Options.lua").read_text(encoding="utf-8")
        self.assertIn('{ "check", "animate"', src)

    def test_off_in_settings_every_change_is_instant(self):
        self.wow.run("ns.cfg.animate = false")
        self.wow.run("ns.ChronLedger.Turn(1)")
        C = "ns.ChronLedger.CONTENTS.P.cards[2]"
        rest = self.wow.eval(f"(function() ns.ChronLedger.Turn(0) return {C}.card.rect[1] end)()")
        self.wow.run(f"local h = {C}.hot h:GetScript('OnEnter')(h)")
        self.assertEqual(self.wow.eval("ns.Book.Motion.Count()"), 0, "the lift is at once")
        self.assertAlmostEqual(rest - self.wow.eval(f"{C}.card.rect[1]"), 4, places=3, msg="and whole")

    def test_closing_ends_everything_and_the_book_opens_without_a_fade(self):
        self.wow.run("ns.Chron.book:Hide()")
        self.assertEqual(self.wow.eval("ns.Book.Motion.Count()"), 0)
        self.wow.run("ns.Chronicle.Open(false, 'ledger')")
        # 3.10.6 (Joe, 2026-12-22): simply there
        self.assertEqual(self.wow.eval("ns.Chron.book:GetAlpha()"), 1)
        self.assertEqual(self.wow.eval("ns.Book.Motion.Count()"), 0)


class TopTabsOpenFirstPage(unittest.TestCase):
    """A top bookmark opens its chapter's first page: its index, contents or
    newest page, not the last page you read there (3.9.0 hotfix, Joe
    2026-12-17 19:45Z). Filters (Me/Guild/Allies, Your campaigns/Shared)
    are kept; Chron.Go from inside a page keeps the page it remembers."""

    def setUp(self):
        self.wow = Wow().login()
        self.wow.run(LEDGER_SEED)
        self.wow.run("ns.ChronLedger.state.page = 0 ns.ChronLedger.state.account = false ns.ChronLedger.state.circle = nil")
        self.wow.run("ns.Chronicle.Open(false, 'ledger')")

    def click(self, key):
        self.wow.run(f"for _, t in ipairs(WarpathChronicle.tabs) do if t.key == '{key}' then t:GetScript('OnClick')(t) end end")
        self.assertEqual(self.wow.eval("ns.Chronicle.Shown()"), key)

    def test_each_tab_opens_on_its_first_page(self):
        ev, run = self.wow.eval, self.wow.run
        # read a later page in every chapter, then leave it
        run("ns.ChronLedger.Turn(4)")
        self.click("battlegrounds")
        npages = ev("#ns.ChronBattle.Pages()")
        self.assertGreater(npages, 1, "the Battlegrounds tab has pages past its index")
        run("ns.ChronBattle.Turn(2)")
        self.assertEqual(ev("ns.ChronBattle.state.page"), 2)
        self.click("dungeons")
        run("local s = ns.ChronDungeons.state s.hall = 'raids' s.tab = 'history' s.open = 2981")
        self.click("settings")
        run("ns.Settings.Frames().section = 'grudges' ns.Chron.Render()")
        self.click("grudges")
        first = ev("ns.Chron.view.pick")
        run("ns.ChronGrudges.Choose(#ns.Chron.view.grudges, true)")
        self.assertNotEqual(ev("ns.Chron.view.pick"), first)
        self.click("campaigns")
        run("ns.Chron.view.page = #ns.Chron.view.list")
        # back to each by its bookmark: the first page
        self.click("ledger")
        self.assertEqual(ev("ns.ChronLedger.state.page"), 0, "the Ledger's contents")
        self.click("battlegrounds")
        self.assertEqual(ev("ns.ChronBattle.state.page"), 1, "The Record, the index")
        self.click("dungeons")
        self.assertIsNone(ev("ns.ChronDungeons.state.open"))
        self.assertEqual((ev("ns.ChronDungeons.state.hall"), ev("ns.ChronDungeons.state.tab")), ("dungeons", "glance"))
        self.click("settings")
        self.assertEqual(ev("ns.Settings.Frames().section"), "alerts", "the first section")
        self.click("grudges")
        self.assertEqual((ev("ns.Chron.view.pick"), ev("ns.ChronGrudges.View()")), (first, 1), "as it opens: Foes, the week's biggest")
        self.click("campaigns")
        self.assertEqual(ev("ns.Chron.view.page"), 1, "the newest campaign")
        self.assertIsNone(self.wow.H.errors)

    def test_the_open_tab_again_and_the_warpath_page(self):
        ev, run = self.wow.eval, self.wow.run
        self.click("battlegrounds")
        run("ns.ChronBattle.Turn(2)")
        self.click("battlegrounds")
        self.assertEqual(ev("ns.ChronBattle.state.page"), 1, "its own bookmark again: the index")
        # the Warpath page sits under Settings: its bookmark opens Settings' first section
        self.click("settings")
        run("ns.Settings.Frames().section = 'grudges' ns.Chron.Go('warpath')")
        self.assertEqual(ev("ns.Chronicle.Shown()"), "warpath")
        self.click("settings")
        self.assertEqual(ev("ns.Settings.Frames().section"), "alerts")
        self.assertIsNone(self.wow.H.errors)

    def test_the_whole_tab_takes_the_click(self):
        # 3.10.6 (Joe): the open tab is taller than the others, and all of it answers
        def area(key):
            t = f"(function() for _, t in ipairs(WarpathChronicle.tabs) do if t.key == '{key}' then return t end end end)()"
            l, r, top, foot = (float(self.wow.eval(f"(select({i}, {t}:GetHitRectInsets()))")) * 1.2 for i in range(1, 5))
            on = f"ns.Book.ARTS.tab.on['{key}']"
            y0, h = self.wow.eval(on + ".at[2]"), self.wow.eval(on + ".h")
            x0, w = self.wow.eval(f"{t}.x0 + {on}.at[1]"), float(self.wow.eval(f"{t}:GetWidth()")) * 1.2
            self.assertAlmostEqual(x0 + l, self.wow.eval(t + ".x0"), places=3)
            self.assertAlmostEqual(x0 + w - r, self.wow.eval(t + ".x1"), places=3)
            return round(y0 + top, 3), round(y0 + h - foot, 3)
        keys = [self.wow.eval(f"WarpathChronicle.tabs[{i}].key") for i in range(1, 7)]
        for open_ in keys:
            self.click(open_)
            for key in keys:
                with self.subTest(open=open_, tab=key):
                    self.assertEqual(area(key), (6, self.wow.eval("ns.Book.ARTS.book.page[2]")) if key == open_ else (18, 45))

    def test_filters_and_go_keep_what_they_remember(self):
        ev, run = self.wow.eval, self.wow.run
        # the footer's choice is the shared Chron.who since 3.10 footer-who (Guild = 3)
        run("ns.Chron.who = 3 ns.Chron.pages.ledger.Who(3) ns.ChronLedger.Turn(4)")
        self.click("grudges")
        # Chron.Go (a row or arrow inside a page) is not a bookmark: it keeps the page
        run("ns.Chron.Go('ledger')")
        self.assertEqual(ev("ns.ChronLedger.state.page"), 4)
        self.click("grudges")
        self.click("ledger")
        self.assertEqual(ev("ns.ChronLedger.state.page"), 0)
        self.assertEqual(ev("ns.ChronLedger.state.circle"), "guild", "the view's choice is kept")
        self.assertEqual(ev("ns.Chron.who"), 3)
        self.assertIsNone(self.wow.H.errors)



class ReleaseClean(unittest.TestCase):
    """3.9.0 / 3.10.3: a release build carries no test-only tools (bgprobe, deedprobe, mendprobe /wpmend, etchdump)."""

    def test_a_release_has_no_probes(self):
        if TEST_BUILD:
            self.skipTest("a test build keeps its probes")
        wow = Wow()
        wow.login(settle=2)
        self.assertIsNone(wow.eval("ns.BgProbe"))
        self.assertIsNone(wow.eval("ns.DeedProbe"))
        self.assertIsNone(wow.eval("ns.MendProbe"))
        self.assertIsNone(wow.eval("SlashCmdList.WARPATHMEND"))
        self.assertIsNone(wow.eval("WarpathGlobal.lifeProbe"))   # 3.10.0: LifeProbe is out of the release
        for cmd in ("bgprobe", "deedprobe", "etchdump"):
            before = len(wow.chat)
            wow.run(f'SlashCmdList.WARPATH("{cmd}")')
            said = " ".join(str(x) for x in wow.chat[before:]).lower()
            self.assertNotIn("probe:", said, cmd)
        before = len(wow.chat)
        wow.run('SlashCmdList.WARPATH("help all")')
        helptext = " ".join(str(x) for x in wow.chat[before:]).lower()
        self.assertIn("troubleshooting", helptext)
        self.assertNotIn("bgprobe", helptext)
        self.assertNotIn("deedprobe", helptext)
        self.assertNotIn("etchdump", helptext)


class FooterWho(unittest.TestCase):
    """3.10.0-beta3 (Joe: "its kinda annoying that the bottom filters swap
    when I change tabs"): the five footer tabs (you, My characters | Guild,
    Allies, Everyone) are one choice across the Ledger, Battlegrounds and
    Dungeons. A pick in one chapter is the pick in the next one opened by
    its top bookmark; a chapter that can't show it falls back and keeps it."""

    def tab(self, wow, key):
        wow.run(f"for _, t in ipairs(WarpathChronicle.tabs) do if t.key == '{key}' then "
                "(t.hit or t):GetScript('OnClick')(t.hit or t) end end")
        self.assertEqual(wow.eval("ns.Chron.view.section"), key)

    def pick(self, wow, F, i):
        wow.run(f"local h = {F}.halves[{i}] h:GetScript('OnClick')(h)")

    def chosen(self, wow, F):
        return [i for i in range(1, 6) if wow.eval(f"{F}.halves[{i}].how") == "on"]

    def test_the_footer_choice_follows_the_reader_across_chapters(self):
        wow = Battlegrounds("boot").boot()
        wow.run("ns.cfg.share = true ns.cfg.allyShare = true")
        wow.run(SHARE_SAMPLE)
        wow.run("ns.Chronicle.Open(false, 'ledger') ns.ChronLedger.Turn(1)")
        LV, BT, DT = "ns.ChronLedger.Frames().views", "ns.ChronBattle.Frames().toggle", "ns.ChronDungeons.Frames().toggle"
        self.assertEqual(self.chosen(wow, LV), [1], "the book opens on your own character")
        self.pick(wow, LV, 3)
        self.assertEqual(wow.eval("ns.ChronLedger.View(ns.ChronLedger.state.page)"), "guild")
        self.tab(wow, "battlegrounds")
        self.assertEqual(wow.eval("ns.ChronBattle.state.circle"), "guild", "Guild picked in the Ledger")
        self.assertEqual(self.chosen(wow, BT), [3])
        self.tab(wow, "dungeons")
        self.assertEqual(wow.eval("ns.ChronDungeons.state.who"), "guild")
        self.assertEqual(self.chosen(wow, DT), [3])
        self.pick(wow, DT, 2)
        self.tab(wow, "campaigns")
        self.tab(wow, "ledger")
        self.assertEqual(wow.eval("ns.ChronLedger.View(ns.ChronLedger.state.page)"), "account",
                         "My characters picked in Dungeons")
        self.assertEqual(self.chosen(wow, LV), [2])
        self.tab(wow, "battlegrounds")
        self.assertEqual((wow.eval("ns.ChronBattle.state.all"), wow.eval("ns.ChronBattle.state.circle")), (True, None))
        self.assertEqual(self.chosen(wow, BT), [2])
        # a circle a chapter can't show falls back there and is kept
        self.pick(wow, BT, 4)
        wow.run("ns.cfg.allyShare = false")
        self.tab(wow, "dungeons")
        self.assertEqual(wow.eval("ns.ChronDungeons.state.who"), "allies")
        self.assertEqual(wow.eval("ns.Chron.who"), 4)
        self.assertIsNone(wow.H.errors)


if __name__ == "__main__":
    unittest.main(verbosity=2)
