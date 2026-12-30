#!/usr/bin/env python3
"""Raise a mug (3.10, Mugs.lua + Gesture.lua): when the war table offers a
mug, the limits on offers, the words, the mug travelling between two real
clients (guild whisper, ally envelope), notes of a companion's firsts and
levels, the receipt, the stat keeper's counts and the sounds Joe picked.

    python tools/harness/test_mugs.py
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_sync_exchange import Guild, lua_str  # noqa: E402
from test_allies import net, pair  # noqa: E402

ANN, ROW, CID = "Ann Lee", "Rowena Ashby", "Cid Roe"

# A group: H.grp[unit] = { first, last, class, level, dead }
GROUP = r'''
local H = __H
H.grp = H.grp or {}
local bN, bF, bC, bL, bD = UnitName, UnitFullName, UnitClass, UnitLevel, UnitIsDeadOrGhost
UnitName = function(u) local p = H.grp[u] if p then return p.first end return bN(u) end
UnitFullName = function(u) local p = H.grp[u] if p then return p.first, p.last end return bF(u) end
UnitClass = function(u) local p = H.grp[u] if p then return p.class, p.class end return bC(u) end
UnitLevel = function(u) local p = H.grp[u] if p then return p.level end return bL(u) end
UnitIsDeadOrGhost = function(u) local p = H.grp[u] if p then return p.dead or false end return bD(u) end
IsInGroup = function() return next(H.grp) ~= nil end
UnitInParty = function(n)
    if type(n) ~= "string" then return false end
    for _, p in pairs(H.grp) do if n == p.first or n:gsub("%-", " ") == p.first .. " " .. p.last then return true end end
    return false
end
H.emotes = {}
DoEmote = function(token, name) H.emotes[#H.emotes + 1] = { token, name } end
'''


def group(w, unit, name, cls="DRUID", level=30):
    first, _, last = name.partition(" ")
    w.run(GROUP)
    w.run(f"__H.grp[{lua_str(unit)}] = {{ first = {lua_str(first)}, last = {lua_str(last)}, class = {lua_str(cls)}, level = {level} }}")


def shown(w, frame):
    return bool(w.eval(f"_G[{lua_str(frame)}] ~= nil and _G[{lua_str(frame)}]:IsShown()"))


def offer_line(w):
    return w.eval("WarpathMugOffer and WarpathMugOffer.line:GetText()")


def counts(w, kind):
    c = w.eval(f"ns.Mugs.Counts({lua_str(kind)})")
    return {k: c[k] for k in c.keys()} if c else {}


def moment(w, kind, name=ROW, cls="DRUID", detail=""):
    w.run(f"ns.Mugs.Moment({lua_str(kind)}, {{ name = {lua_str(name)}, class = {lua_str(cls)} }}, {lua_str(detail)})")


def click(w, button):
    """The stub's Click doesn't run OnClick: call it as the client would."""
    w.run(f"local b = {button} b:GetScript('OnClick')(b)")


def kit(w, name, fallback):
    """What ns.UISound plays for a kit: the client's SOUNDKIT id, else the fallback."""
    return w.eval(f"(SOUNDKIT and SOUNDKIT.{name}) or {fallback}")


def drive(w, frame, secs, dt=0.05):
    """Run a frame's OnUpdate for secs (the harness drives none)."""
    w.run(f"""local f = {frame} local fn = f and f:GetScript('OnUpdate')
        local t = 0 while fn and t < {secs} do fn(f, {dt}) t = t + {dt} fn = f:GetScript('OnUpdate') end""")


def land(w):
    """The mug flies in and thunks against the war table: the arrival shows then."""
    drive(w, "WarpathMugFly", 0.7)


def close_offer(w):
    """Let the shown offer go, as its countdown would (the harness drives no OnUpdate)."""
    w.run("if WarpathMugOffer then WarpathMugOffer:Hide() end")


def two(guilds=None):
    g, (a, b) = net(ANN, ROW, guilds=guilds or {ANN: "Blood Oath", ROW: "Blood Oath"})
    group(a, "party1", ROW, "DRUID")
    group(b, "party1", ANN, "WARRIOR")
    return g, a, b


class Words(unittest.TestCase):
    def setUp(self):
        _, self.a, _ = two()

    def words(self, kind, detail, cls=None):
        r = self.a.eval(f"{{ ns.Mugs.Words({lua_str(kind)}, {lua_str(detail)}, 'Shalla', {lua_str(cls) if cls else 'nil'}) }}")
        return r[1], r[2], r[3]

    def test_levels_and_class_moments(self):
        self.assertEqual(self.words("mile", "40")[1], "Shalla reached 40: go get a mount!")
        self.assertEqual(self.words("class", "20", "SHAMAN")[1], "Ghost Wolf: get moving, Shalla")   # 20 on Forever, not 30
        self.assertEqual(self.words("class", "40", "WARLOCK")[1], "Free horse! Shalla's demon steed")
        self.assertEqual(self.words("lvl", "37")[1:], ("Shalla reached 37!", "for reaching 37"))

    def test_rungs_climb_to_a_keg(self):
        # next version: 10k / 50k / 250k (Joe cut 1,000 as too fast)
        self.assertEqual(self.words("rung:mobs", "10000"), (1, "Shalla's 10,000th kill!", "for your 10,000th kill"))
        self.assertEqual(self.words("rung:mobs", "50000")[0], 2)
        self.assertEqual(self.words("rung:mobs", "250000")[0], 3)
        self.assertEqual(self.words("rung:quests", "1250")[0], 2, "seven steps, tiers 1/1/1/1/2/2/keg")
        self.assertEqual(self.words("rung:quests", "1500")[:2], (3, "Shalla has done 1,500 quests"))
        # 3.10.1 (Joe 05:55Z Dec 19): Warpath's own kills at 100 / 500 / 1,000
        self.assertEqual(self.words("rung:hk", "100"), (1, "Shalla's 100th player kill!", "You've killed 100 enemy players"))
        self.assertEqual(self.words("rung:hk", "500")[0], 2)
        self.assertEqual(self.words("rung:hk", "1000")[:2], (3, "Shalla's 1,000th player kill!"))
        self.assertEqual(self.words("rung:phours", "100")[1:], ("100 hours on the road with Shalla", "for 100 hours together"))

    def test_firsts_and_their_subjects(self):
        self.assertEqual(self.words("first", "city~Undercity")[1:], ("Shalla's first time in Undercity", "for your first time in Undercity"))
        self.assertEqual(self.words("first", "skill~Blacksmithing~300")[1], "Shalla hit 300 in Blacksmithing")
        self.assertEqual(self.words("run", "Scholomance~no deaths")[1:], ("Good run with Shalla: no deaths", "for the run in Scholomance"))
        self.assertEqual(self.words("first", "nonsense")[1], None)


class Gate(unittest.TestCase):
    def setUp(self):
        self.g, self.a, self.b = two()

    def test_an_offer_comes_and_is_counted(self):
        a = self.a
        moment(a, "duel")
        self.assertFalse(shown(a, "WarpathMugOffer"), "it waits out the moment's window")
        a.advance(2)
        self.assertTrue(shown(a, "WarpathMugOffer"))
        self.assertIn("Good duel", offer_line(a))
        self.assertEqual(counts(a, "duel"), {"fired": 1, "offered": 1, "raised": 0, "declined": 0, "timedout": 0, "got": 0})

    def test_the_higher_rank_wins_and_the_other_is_dropped(self):
        a = self.a
        moment(a, "run", detail="Scholomance")
        moment(a, "rez")
        a.advance(2)
        self.assertEqual(offer_line(a), "|cffff7c0aRowena|r brought you back")
        close_offer(a)
        a.advance(200)
        self.assertEqual(counts(a, "run").get("offered"), 0, "dropped, not queued")
        # a keg beats the run
        a.run("ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {}")
        moment(a, "run", detail="Scholomance")
        moment(a, "rung:mobs", detail="250000")
        a.advance(2)
        self.assertIn("250,000th kill", offer_line(a))

    def test_limits(self):
        a = self.a
        moment(a, "duel")
        a.advance(2)
        close_offer(a)
        moment(a, "inn")          # same companion, inside 3 minutes
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        a.advance(200)               # past 3 minutes, inside 10 for this companion
        moment(a, "inn")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        a.run(f"ns.Mugs.Heard({lua_str(CID)})")   # Cid runs Warpath too
        moment(a, "inn", name=CID, cls="MAGE")   # someone else may
        a.advance(2)
        self.assertTrue(shown(a, "WarpathMugOffer"))
        self.assertEqual(counts(a, "inn")["fired"], 3)
        self.assertEqual(counts(a, "inn")["offered"], 1)
        # 8 a session
        a.run("ns.Mugs.session.n = 8 ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {}")
        close_offer(a)
        moment(a, "duel")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"))

    def test_never_in_combat_or_inside_and_the_switches(self):
        a = self.a
        a.run("__H.combat = true")
        moment(a, "duel")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        a.run("__H.combat = false ns.S.inInstance = true")
        moment(a, "duel")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"), "inside: only a battleground's end")
        moment(a, "bg", detail="Arathi Basin")
        a.advance(2)
        self.assertTrue(shown(a, "WarpathMugOffer"))
        close_offer(a)
        a.run("ns.S.inInstance = false ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {} ns.cfg.mugRuns = false")
        moment(a, "duel")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        a.run("ns.cfg.mugRuns = true ns.cfg.mugOn = false")
        moment(a, "duel")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        self.assertEqual(counts(a, "duel")["fired"], 4, "fired is counted even when turned away")

    def test_three_not_nows_mute_a_moment(self):
        a = self.a
        for i in range(3):
            a.run("ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {}")
            moment(a, "duel")
            a.advance(2)
            self.assertTrue(shown(a, "WarpathMugOffer"), i)
            click(a, "WarpathMugOffer.no")
            close_offer(a)
        a.run("ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {}")
        moment(a, "duel")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        self.assertEqual(counts(a, "duel")["declined"], 3)
        moment(a, "fought")
        a.advance(2)
        self.assertTrue(shown(a, "WarpathMugOffer"), "only that moment")


class Travel(unittest.TestCase):
    def test_raised_to_a_guildmate_arrives_with_its_reason(self):
        g, a, b = two()
        moment(a, "lvl", detail="37")
        a.advance(2)
        click(a, "WarpathMugOffer.raise")
        self.assertEqual(a.eval("__H.emotes[1][1]"), "DRINK", "Forever lists no TOAST emote: the stand-in plays")
        g.step(2)
        land(b)
        self.assertTrue(shown(b, "WarpathMugArrive"))
        self.assertEqual(b.eval("WarpathMugArrive.line:GetText()"), "You reached 37!")   # reason-a headline
        self.assertEqual(b.eval("WarpathMugArrive.why:GetText()"), "A mug from |cffc69b6dAnn|r", "first name on the HUD")
        b.run("__H.tip = {} GameTooltip.AddLine = function(_, t) __H.tip[#__H.tip + 1] = t end "
              "WarpathMugArrive:GetScript('OnEnter')(WarpathMugArrive)")
        self.assertEqual(b.eval("__H.tip[1]"), "|cffc69b6dAnn Lee|r", "the full name in the hover")
        self.assertEqual(counts(a, "lvl")["raised"], 1)
        self.assertEqual(counts(b, "lvl")["got"], 1)
        self.assertEqual(a.eval("ns.db.mugs.pairs.rowenaashby.g"), 1)
        self.assertEqual(b.eval("ns.db.mugs.pairs.annlee.r"), 1)
        # received-only counting: sending does not bump db.campaign.mugs
        self.assertIsNone(a.eval(f"ns.db.campaign.mugs[{lua_str(ROW)}]"))
        # raised back: one only
        click(b, "WarpathMugArrive.back")
        click(b, "WarpathMugArrive.back")
        drive(b, "WarpathMugArrive", 0.5)
        self.assertFalse(shown(b, "WarpathMugArrive"), "raising back sends the arrival away")
        g.step(2)
        land(a)
        self.assertEqual(len([r for r in g.sent(sender=ROW, channel="WHISPER") if r[3].startswith(b"1|M|r")]), 1)
        self.assertIn("One back from", a.eval("WarpathMugArrive.why:GetText()"))   # reason-a: "Cheers!" / "One back from X"
        self.assertEqual(a.eval(f"ns.db.campaign.mugs[{lua_str(ROW)}].n"), 1, "received back bumps campaign count once")

    def test_a_stranger_cant_send_one(self):
        g, (a, c) = net(ANN, CID)   # different guilds, not grouped, not allies
        a.run(GROUP)
        c.run(GROUP)
        c.run(f"ns.Mugs.Send({{ name = {lua_str(ANN)} }}, 'lvl', '60', false, 1)")
        g.step(2)
        land(a)
        self.assertFalse(shown(a, "WarpathMugArrive"))

    def test_an_ally_in_another_guild_gets_it_in_the_envelope(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        a.run(GROUP)
        b.run(GROUP)
        since = len(g.log)
        a.run(f"ns.Gesture.Raise({{ name = {lua_str(ROW)}, class = 'DRUID' }}, nil, false, 3, 'rung:mobs', '100000')")
        g.step(2)
        land(b)
        sent = [r for r in g.sent(since, sender=ANN, channel="WHISPER") if b"|M|r|" in r[3]]
        self.assertEqual(len(sent), 1)
        self.assertTrue(sent[0][3].startswith(b"1|W|"))
        self.assertTrue(shown(b, "WarpathMugArrive"))
        self.assertIn("A keg from", b.eval("WarpathMugArrive.why:GetText()"))   # reason-a: rung on the from-line

    def test_hostile_text_is_dropped(self):
        g, a, b = two()
        for bad in ["M|r|9|0|lvl|x|DRUID", "M|r|1|0|lvl|" + "x|y" + "|DRUID", "M|n|first|flight|DRUID|abc||"]:
            b.run(f"ns.Mugs.OnMessage({lua_str(bad)}, {lua_str(ANN)}, 'WHISPER')")
        self.assertFalse(shown(b, "WarpathMugArrive"))
        self.assertFalse(shown(b, "WarpathMugOffer"))


class Notes(unittest.TestCase):
    def test_a_first_flight_reaches_a_guildmate_far_away(self):
        g, (a, b, c) = net(ANN, ROW, CID, guilds={ANN: "Blood Oath", ROW: "Blood Oath", CID: "Blood Oath"})
        for w in (a, b, c):
            w.run(GROUP)
        c.run("__H.player.x, __H.player.y = 0.9, 0.9")   # far away
        a.run("ns.db.mugs.firsts.flight = nil")   # a new character: never flown (an old one is marked flown at the first login)
        a.run("UnitOnTaxi = function() return true end")
        g.step(3)
        self.assertTrue(shown(b, "WarpathMugOffer"))
        self.assertEqual(offer_line(b).split("|r")[1], "'s first flight")
        self.assertTrue(shown(c, "WarpathMugOffer"), "a first reaches everyone, near or far")
        g.step(10)
        self.assertEqual(len([r for r in g.sent(sender=ANN) if b"|M|n|first|flight" in r[3]]), 1, "a first is told once")

    def test_a_plain_level_needs_you_close_a_milestone_doesnt(self):
        g, (a, b, c) = net(ANN, ROW, CID, guilds={ANN: "Blood Oath", ROW: "Blood Oath", CID: "Blood Oath"})
        for w in (a, b, c):
            w.run(GROUP)
        c.run("__H.player.x, __H.player.y = 0.9, 0.9")   # far away
        a.fire("PLAYER_LEVEL_UP", 23)
        g.step(3)
        self.assertFalse(shown(b, "WarpathMugOffer"), "every fifth level, not each one")
        a.fire("PLAYER_LEVEL_UP", 25)
        g.step(3)
        self.assertTrue(shown(b, "WarpathMugOffer"), "nearby: a plain level")
        self.assertFalse(shown(c, "WarpathMugOffer"), "far away: no plain level")
        close_offer(b)
        b.run("ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {}")
        a.fire("PLAYER_LEVEL_UP", 40)
        g.step(3)
        self.assertTrue(shown(c, "WarpathMugOffer"), "far away: level 40 still reaches them")
        self.assertIn("40", offer_line(c))

    def test_old_news_isnt_told_at_the_first_login(self):
        g, (a,) = net(ANN)
        self.assertEqual([r for r in g.sent(sender=ANN) if b"|M|n|" in r[3]], [])
        self.assertTrue(a.eval("ns.db.mugs.base ~= nil"))

    def test_a_companions_level_once_with_its_class_words(self):
        g, a, b = two()
        a.run("__H.grp.party1.class, __H.grp.party1.level = 'WARLOCK', 39")
        a.fire("UNIT_LEVEL", "party1")   # first seen this session at 39: quiet
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"), "first sight is not a level-up")
        a.run("__H.grp.party1.level = 40")
        a.fire("UNIT_LEVEL", "party1")
        a.advance(2)
        self.assertIn("Free horse!", offer_line(a))
        close_offer(a)
        a.run("ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {}")
        a.fire("UNIT_LEVEL", "party1")
        b.fire("PLAYER_LEVEL_UP", 40)   # and their own note of it
        g.step(3)
        self.assertFalse(shown(a, "WarpathMugOffer"), "once per companion per level")
        self.assertEqual(counts(a, "class")["fired"], 1)


    def test_already_60_when_first_seen_is_not_news(self):
        # Joe 22:50Z / 22:54Z Dec 19: joining a raid of 60s, or a groupmate
        # logging in at 60, offered "reached 60, the top!" for each of them
        g, a, b = two()
        a.run("__H.grp.party1.level = 60")
        a.fire("UNIT_LEVEL", "party1")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"), "first sight at 60")
        a.fire("UNIT_LEVEL", "party1")   # seen again (logs in, roster update)
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"), "seen again at 60")
        self.assertFalse(counts(a, "mile"), "nothing even fired")

    def test_a_level_seen_last_session_is_not_news(self):
        # 58 when you last grouped, 60 now: it happened while you were apart
        g, a, b = two()
        a.run(f"ns.db.mugs.lv[ns.Mugs.Key({lua_str(ROW)})] = 58 __H.grp.party1.level = 60")
        a.fire("UNIT_LEVEL", "party1")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        self.assertEqual(a.eval(f"ns.db.mugs.lv[ns.Mugs.Key({lua_str(ROW)})]"), 60)


class WarpathOnly(unittest.TestCase):
    """Joe 22:52Z Dec 19: offers name only players who run Warpath."""

    def test_a_groupmate_without_warpath_is_never_offered(self):
        g, a, b = two()
        group(a, "party2", "Dirt Stink", "ROGUE", 59)
        a.fire("UNIT_LEVEL", "party2")
        a.run("__H.grp.party2.level = 60")
        a.fire("UNIT_LEVEL", "party2")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"), "no Warpath: no offer")
        self.assertEqual(counts(a, "mile")["fired"], 1, "still counted as fired")
        moment(a, "duel", name="Dirt Stink", cls="ROGUE")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"))

    def test_any_warpath_message_marks_them(self):
        g, a, b = two()
        self.assertTrue(a.eval(f"ns.Mugs.HasWarpath({lua_str(ROW)})"), "Row's addon has spoken")
        self.assertFalse(a.eval("ns.Mugs.HasWarpath('Dirt Stink')"))
        a.run("ns.Mugs.Heard('Dirt Stink')")
        self.assertTrue(a.eval("ns.Mugs.HasWarpath('Dirt Stink')"))
        self.assertFalse(a.eval(f"ns.Mugs.HasWarpath({lua_str(ANN)})"), "never yourself")

    def test_the_list_is_capped(self):
        g, a, b = two()
        a.run("""ns.Mugs.WP_CAP = 5
            ns.gdb.mugPeers = {}
            local now = time()
            for i = 1, 9 do ns.gdb.mugPeers['peer' .. i] = { t = now - 100 + i } end
            ns.Mugs.Heard('Newcomer Q')""")
        a.run("local n = 0 for _ in pairs(ns.gdb.mugPeers) do n = n + 1 end __H.wpN = n")
        n = a.eval("__H.wpN")
        self.assertEqual(n, 5)
        self.assertTrue(a.eval("ns.Mugs.HasWarpath('Newcomer Q')"))


class Moments(unittest.TestCase):
    def test_avenged_by_a_guildmate(self):
        g, a, b = two()
        a.run("ns.Mugs.Died({ pvp = true, kf = 'Kragg-Forever' })")
        a.run(f"ns.Mugs.TheyKilled({lua_str(ROW)}, 'Kragg')")
        a.advance(2)
        self.assertIn("avenged you", offer_line(a))

    def test_typed_toast_at_a_companion_sends_the_mug(self):
        g, a, b = two()
        a.run("ns.Mugs.Reset() ns.Rebind()")   # the hook binds at login, after the stub's DoEmote
        a.run(f"DoEmote('TOAST', {lua_str(ROW)})")
        g.step(2)
        land(b)
        self.assertTrue(shown(b, "WarpathMugArrive"))
        self.assertEqual(b.eval("WarpathMugArrive.line:GetText()"), "A toast")   # reason-a: the reason is the headline
        self.assertIn("A mug from", b.eval("WarpathMugArrive.why:GetText()"))
        self.assertEqual(a.eval("#__H.emotes"), 1, "the emote played once")


    def test_typed_slash_toast_at_a_companion_raises_with_the_stand_in(self):
        # Forever has no /toast (Joe 00:55Z Dec 20): Warpath registers it
        g, a, b = two()
        self.assertEqual(a.eval("SLASH_WARPATHTOAST1"), "/toast")
        a.run(f"SlashCmdList.WARPATHTOAST({lua_str(' ' + ROW + ' ')})")
        self.assertEqual(a.eval("#__H.emotes"), 1, "the emote played once")
        self.assertEqual(a.eval("__H.emotes[1][1]"), "DRINK")
        g.step(2)
        land(b)
        self.assertTrue(shown(b, "WarpathMugArrive"))
        self.assertEqual(b.eval("WarpathMugArrive.line:GetText()"), "A toast")
        self.assertIn("raises a drink", a.eval("ns.Gesture.EmoteWords()"))

    def test_typed_drink_at_a_companion_raises_too(self):
        # Joe 01:05Z Dec 20: /drink and its client synonyms count as a raise
        g, a, b = two()
        a.run("ns.Mugs.Reset() ns.Rebind()")
        a.run(f"DoEmote('DRINK', {lua_str(ROW)})")
        g.step(2)
        land(b)
        self.assertTrue(shown(b, "WarpathMugArrive"))
        self.assertEqual(a.eval("#__H.emotes"), 1, "no second emote")
        a.run("__H.raised = 0 local r = ns.Gesture.Raise ns.Gesture.Raise = function(...) __H.raised = __H.raised + 1 return r(...) end")
        a.run(f"DoEmote('CHEER', {lua_str(ROW)})")
        self.assertEqual(a.eval("__H.raised"), 0, "a cheer is not a raise")

    def test_typed_slash_toast_at_a_stranger_only_plays_the_emote(self):
        g, a, b = two()
        a.run("SlashCmdList.WARPATHTOAST('Zed')")
        self.assertEqual(a.eval("__H.emotes[1][1]"), "DRINK")
        self.assertEqual(a.eval("__H.emotes[1][2]"), "Zed")
        g.step(2)
        land(b)
        self.assertFalse(shown(b, "WarpathMugArrive"), "no mug for a stranger")

    def test_a_client_with_toast_keeps_it(self):
        g, a, b = two()
        a.run("EMOTE411_TOKEN = 'TOAST'")
        self.assertEqual(a.eval("ns.Mugs.EmoteToken()"), "TOAST")
        self.assertIn("(/toast)", a.eval("ns.Gesture.EmoteWords()"))
        a.run("EMOTE411_TOKEN = nil EMOTE12_TOKEN = 'CHEER'")
        self.assertEqual(a.eval("ns.Mugs.EmoteToken()"), "CHEER", "no TOAST or DRINK: the next stand-in")


class RaiseBack(unittest.TestCase):
    """3.10.2, Joe 03:31Z Dec 20: "I just /toast someone but I didn't get a
    message for a raise back". A /drink back (typed, older Warpath, or no
    Warpath at all) shows "Cheers!" too, once."""
    EMOTE = "Rowena raises a drink to you. Cheers!"

    def raised(self):
        g, a, b = two()
        a.run(f"SlashCmdList.WARPATHTOAST({lua_str(ROW)})")
        g.step(2)
        land(b)
        self.assertTrue(shown(b, "WarpathMugArrive"))
        return g, a, b

    def cheers(self, w):
        return w.eval("WarpathMugArrive and WarpathMugArrive:IsShown() and WarpathMugArrive.line:GetText()")

    def test_their_drink_emote_back_shows_cheers_once(self):
        g, a, b = self.raised()
        a.fire("CHAT_MSG_TEXT_EMOTE", self.EMOTE, "Rowena-Forever")
        a.advance(3)   # it waits a moment for a mug it may belong to
        land(a)
        self.assertEqual(self.cheers(a), "Cheers!")
        self.assertIn("One back from", a.eval("WarpathMugArrive.why:GetText()"))
        self.assertEqual(counts(a, "toast")["got"], 1)
        # a second drink is just an emote
        a.run("WarpathMugArrive:Hide()")
        a.fire("CHAT_MSG_TEXT_EMOTE", self.EMOTE, "Rowena-Forever")
        a.advance(3)
        land(a)
        self.assertFalse(shown(a, "WarpathMugArrive"))
        self.assertEqual(counts(a, "toast")["got"], 1)

    def test_button_back_shows_once_though_the_emote_comes_too(self):
        g, a, b = self.raised()
        click(b, "WarpathMugArrive.back")
        a.fire("CHAT_MSG_TEXT_EMOTE", self.EMOTE, "Rowena-Forever")   # the emote often beats the whisper
        g.step(3)
        land(a)
        self.assertEqual(self.cheers(a), "Cheers!")
        a.run("WarpathMugArrive:Hide()")
        g.step(2)
        land(a)
        self.assertFalse(shown(a, "WarpathMugArrive"), "the whisper doesn't show it twice")
        self.assertEqual(counts(a, "toast")["got"], 1)

    def test_typed_drink_answers_the_open_arrival(self):
        g, a, b = self.raised()
        b.run("ns.Mugs.Reset() ns.Rebind()")
        b.run(f"DoEmote('DRINK', {lua_str(ANN)})")
        drive(b, "WarpathMugArrive", 0.5)
        self.assertFalse(shown(b, "WarpathMugArrive"), "answered: it slides out")
        g.step(2)
        land(a)
        self.assertEqual(self.cheers(a), "Cheers!", "a mug back, not a new mug")
        self.assertFalse(a.eval("WarpathMugArrive.back:IsShown()"))

    def test_only_after_your_mug_and_only_at_you(self):
        g, a, b = two()
        a.fire("CHAT_MSG_TEXT_EMOTE", self.EMOTE, "Rowena-Forever")
        land(a)
        self.assertFalse(shown(a, "WarpathMugArrive"), "no mug of yours: just an emote")
        a.run(f"SlashCmdList.WARPATHTOAST({lua_str(ROW)})")
        a.fire("CHAT_MSG_TEXT_EMOTE", "Rowena raises a drink. Cheers!", "Rowena-Forever")
        a.fire("CHAT_MSG_TEXT_EMOTE", "Rowena waves at you.", "Rowena-Forever")
        a.advance(3)
        land(a)
        self.assertFalse(shown(a, "WarpathMugArrive"))
        a.advance(121)
        a.fire("CHAT_MSG_TEXT_EMOTE", self.EMOTE, "Rowena-Forever")
        a.advance(3)
        land(a)
        self.assertFalse(shown(a, "WarpathMugArrive"), "too late to count")


class Scan(unittest.TestCase):
    """What other modules count, read every few seconds."""

    def setUp(self):
        self.g, self.a, self.b = two()
        self.a.advance(6)   # the first look sets the floor

    def test_a_run_ends_with_a_companion_and_their_blue(self):
        a = self.a
        a.run(f"""local key = ns.myFull or ns.myName
            ns.gdb.dgChars = ns.gdb.dgChars or {{}}
            local R = ns.gdb.dgChars[key] or {{ dg = {{}}, mates = {{}} }}
            ns.gdb.dgChars[key] = R
            R.dg = R.dg or {{}}
            R.dg[289] = {{ name = "Scholomance", runs = 1, log = {{ {{ t = time(), deaths = 0, bosses = {{ "Gandling" }}, clear = true,
                party = {{ {{ name = "Rowena", class = "DRUID" }} }},
                drops = {{ {{ item = "[Robe of the Void]", q = 4, winner = "Rowena", wclass = "DRUID" }} }} }} }} }}""")
        a.advance(8)
        self.assertEqual(offer_line(a), "|cffff7c0aRowena|r won Robe of the Void", "one row each: the run says less than what they won")
        self.assertEqual(counts(a, "run")["fired"], 1)
        self.assertEqual(counts(a, "run")["offered"], 0)

    def test_a_battleground_won_with_a_guildmate(self):
        a = self.a
        a.run(f"""local key = ns.myFull or ns.myName
            ns.gdb.bgChars = ns.gdb.bgChars or {{}}
            local B = ns.gdb.bgChars[key] or {{}}
            ns.gdb.bgChars[key] = B
            B.matches = B.matches or {{}}
            B.matches[#B.matches + 1] = {{ bg = "AB", res = "won", team = {{ {lua_str(ROW)}, "Someone Else" }}, teamC = {{ [{lua_str(ROW)}] = "DRUID" }} }}""")
        a.advance(8)
        self.assertIn("Won Arathi Basin with", offer_line(a))
        win = f"""local M = ns.gdb.bgChars[ns.myFull or ns.myName].matches
            M[#M + 1] = {{ bg = "AB", res = "won", team = {{ {lua_str(ROW)} }}, teamC = {{ [{lua_str(ROW)}] = "DRUID" }} }}"""
        a.run(win)
        a.advance(8)
        self.assertEqual(counts(a, "bg")["fired"], 1, "the day's second win is no news")
        a.run("ns.db.mugs.n.bgDay = '2000-01-01' " + win)
        a.advance(8)
        self.assertEqual(counts(a, "bg")["fired"], 2, "the next day's first is")

    def test_joins_you_is_once_a_day_for_each_friend(self):
        """Joe, Dec 28: "this should surely only pop once a day or something",
        "like once a day PER person, not overall"."""
        a = self.a
        a.run("__H.t9 = time() time = function() return __H.t9 end ns.Mugs.RegularRuns = function() return 5 end")

        def joins(name=ROW, cls="DRUID", relog=True):
            if relog:   # a /reload or another character: this session's memory is gone
                a.run("ns.Mugs.Reset() ns.Rebind()")
            a.run(f"ns.Mugs.Heard({lua_str(name)})")
            had = counts(a, "join").get("fired", 0)
            a.run(f"ns.Mugs.Joined({{ name = {lua_str(name)}, key = ns.Mugs.Key({lua_str(name)}), class = '{cls}' }})")
            return counts(a, "join").get("fired", 0) - had
        self.assertEqual(joins(), 1)
        self.assertEqual(joins(), 0, "back in the group after a /reload")
        self.assertEqual(joins(CID, "MAGE"), 1, "each friend has their own")
        self.assertEqual((joins(), joins(CID, "MAGE")), (0, 0))
        a.run("ns.db.mugs.pairs = {}")   # another character of yours
        self.assertEqual(joins(), 0)
        a.run("__H.t9 = __H.t9 + 86400")
        self.assertEqual((joins(), joins()), (1, 0), "the next day")
        self.assertTrue(a.eval("ns.Mugs.Day() ~= nil"))

    def test_what_older_friends_still_tell_is_let_go(self):
        self.a.run(f"ns.Mugs.OnMessage('M|n|do:twice|~42|DRUID|1432|0.5|0.5', {lua_str(ROW)}, 'PARTY')")
        self.a.run(f"ns.Mugs.OnMessage('M|n|do:blues3||DRUID|1432|0.5|0.5', {lua_str(ROW)}, 'PARTY')")
        self.a.advance(3)
        self.assertIsNone(offer_line(self.a) or None)
        self.a.run(f"ns.Mugs.OnMessage('M|n|do:greed100||DRUID|1432|0.5|0.5', {lua_str(ROW)}, 'PARTY')")
        self.a.advance(3)
        self.assertIn("100 on Greed", offer_line(self.a) or "")

    def test_the_counter_is_an_overall_total(self):
        """Received-only counting (3.10.3): sending adds +0 to the displayed
        total; receiving mugs adds +1 each and persists across campaigns and
        characters via WarpathGlobal.mugChars."""
        a = self.a
        a.run(f"ns.Gesture.Raise({{ name = {lua_str(ROW)}, class = 'DRUID' }}, nil, false, 1, 'duel', '')")
        self.assertEqual(a.eval("ns.Mugs.Total()"), 0, "sending alone adds +0")
        a.run(f"ns.Mugs.Record({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'duel', 'got') ns.Gesture.Keep({{ name = {lua_str(ROW)}, class = 'DRUID' }})")
        a.run(f"ns.Mugs.Record({{ name = {lua_str(CID)}, class = 'MAGE' }}, 'duel', 'got') ns.Gesture.Keep({{ name = {lua_str(CID)}, class = 'MAGE' }})")
        self.assertEqual(a.eval("ns.Gesture.counter.n:GetText()"), "2 mugs")
        a.run("ns.db.campaign.mugs = {} ns.Gesture.pip:Hide() ns.Rebind()")   # a new campaign, a reload
        a.advance(2)
        self.assertTrue(a.eval("ns.Gesture.pip:IsShown()"))
        self.assertEqual(a.eval("ns.Gesture.pip.n:GetText()"), "2")
        self.assertEqual(a.eval("ns.Gesture.counter.n:GetText()"), "2 mugs")
        a.run(f"ns.Mugs.Record({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'duel', 'got') ns.Gesture.Keep({{ name = {lua_str(ROW)}, class = 'DRUID' }})")
        self.assertEqual(a.eval("ns.Gesture.counter.n:GetText()"), "3 mugs")
        a.run("__H.tip = {} GameTooltip.AddLine = function(_, t) __H.tip[#__H.tip + 1] = t end "
              "GameTooltip.AddDoubleLine = function(_, l, r) __H.tip[#__H.tip + 1] = l .. '=' .. r end "
              "ns.Gesture.counter:GetScript('OnEnter')(ns.Gesture.counter)")
        tip = [a.H.tip[i] for i in range(1, len(a.H.tip) + 1)]
        self.assertEqual(tip[0], "Mugs received, all time")
        self.assertIn("This character: 3 · All characters: 3", tip)
        self.assertIn("This campaign: 1", tip)
        self.assertIn("|cffff7c0aRowena Ashby|r=2", tip)
        self.assertIn("|cff68ccefCid Roe|r=1", tip)


class Sounds(unittest.TestCase):
    def setUp(self):
        self.g, self.a, self.b = two()

    def played(self, w):
        return [w.H.sounds[i] for i in range(1, len(w.H.sounds) + 1)] if w.H.sounds else []

    def drive(self, w, frame, secs):
        drive(w, frame, secs)

    def test_offer_and_rungs(self):
        a, b = self.a, self.b
        a.run("__H.sounds = {}")
        moment(a, "duel")
        a.advance(2)
        self.drive(a, "WarpathMugOffer", 0.6)
        self.assertEqual(self.played(a), [], "3.10.3: offers are visually and audibly quieter")
        a.run("__H.sounds = {}")
        click(a, "WarpathMugOffer.no")
        self.drive(a, "WarpathMugOffer", 1)
        self.assertEqual(self.played(a), [], "Not now and the slide-out are silent")
        p1 = kit(b, "PICK_UP_GEMS", 1221)
        p2 = kit(b, "PUT_DOWN_GEMS", 1204)
        for tier, want in ((1, [p1, p1, p2]), (2, [p2, p2, p1, p1]), (3, [567567, 567567, p2])):
            b.run("if WarpathMugArrive then WarpathMugArrive:Hide() end __H.sounds = {}")
            b.run(f"ns.Gesture.Arrive({{ name = {lua_str(ANN)}, class = 'WARRIOR' }}, 'for a toast', false, {tier})")
            self.drive(b, "WarpathMugFly", 1.9)
            self.assertEqual(self.played(b), want, tier)

    def test_nothing_with_sound_off(self):
        b = self.b
        b.run("ns.cfg.sound = false __H.sounds = {}")
        b.run(f"ns.Gesture.Arrive({{ name = {lua_str(ANN)} }}, 'for a toast', false, 3)")
        self.drive(b, "WarpathMugFly", 3.2)
        self.assertEqual(self.played(b), [])


class MoreMoments(unittest.TestCase):
    """Next version (stat keeper's FINAL.md, Dec 19): your own moments
    ("do:<key>"), retuned rules, the sender cap and the reason log."""

    def test_every_line_is_short(self):
        """AD 05:23Z: two lines at headline size, never shrunk."""
        g, a, b = two()
        a.run("""local out = {}
            for k in pairs(ns.Mugs.DEEDS) do
                local tier, o, w = ns.Mugs.Words("do:" .. k, "Scholomance~10", "Shalla")
                out[#out + 1] = k .. "|" .. tostring(tier) .. "|" .. tostring(o) .. "|" .. tostring(w)
            end
            for k, L in pairs(ns.Mugs.LADDERS) do
                local n = L[ns.Mugs.Steps(L)]
                local tier, o, w = ns.Mugs.Words("rung:" .. k, tostring(n), "Shalla")
                out[#out + 1] = k .. "|" .. tostring(tier) .. "|" .. tostring(o) .. "|" .. tostring(w)
            end
            __ROWS = table.concat(out, "\\n")""")
        rows = a.eval("__ROWS")
        for row in rows.split("\n"):
            key, tier, offer, why = row.split("|")
            self.assertIn(tier, ("1", "2", "3"), key)
            self.assertNotEqual(offer, "nil", key)
            self.assertNotEqual(why, "nil", key)
            if why.startswith("for "):
                continue   # 3.10's lines: the reason headline turns them round (stylist reason-a)
            # the reason stylist's budgets (05:36Z, bigger mug): about 30 for
            # the offer at 12 pt and 36 for the headline at 14 pt; here with a
            # long dungeon name as the subject
            self.assertLessEqual(len(offer), 36, offer)
            self.assertLessEqual(len(why), 36, why)
            self.assertNotIn("%", offer + why, key)

    def test_a_funny_one_reaches_a_far_guildmate_and_lands_with_its_reason(self):
        g, (a, b, c) = net(ANN, ROW, CID, guilds={ANN: "Blood Oath", ROW: "Blood Oath", CID: "Blood Oath"})
        for w in (a, b, c):
            w.run(GROUP)
        c.run("__H.player.x, __H.player.y = 0.9, 0.9")   # far away
        a.run("ns.Mugs.Did('roll99')")
        g.step(3)
        self.assertTrue(shown(c, "WarpathMugOffer"), "everything but a plain level reaches everyone")
        self.assertEqual(offer_line(c).split("|r")[1], " rolled 99 and still lost")
        click(c, "WarpathMugOffer.raise")
        g.step(2)
        land(a)
        self.assertEqual(a.eval("WarpathMugArrive.line:GetText()"), "You rolled 99 and still lost")   # reason-a headline
        self.assertEqual(counts(c, "do:roll99")["raised"], 1, "the stat keeper sees each moment by name")

    def test_an_older_warpath_ignores_the_new_notes(self):
        g, a, b = two()
        b.run(f"ns.Mugs.OnMessage('M|n|do:nonsense|~1|WARRIOR|0||', {lua_str(ANN)}, 'GUILD')")
        b.advance(2)
        self.assertFalse(shown(b, "WarpathMugOffer"))

    def test_notes_made_inside_go_out_after_it_and_none_is_capped(self):
        """Joe, Dec 21: "I don't like capping jokes - shouldn't it just queue"."""
        g, a, b = two()
        a.run("ns.S.inInstance = true")
        for key in ("dry", "outbid", "afk", "hhome", "spend"):
            a.run(f"ns.Mugs.Did('{key}')")
        self.assertEqual([r for r in g.sent(sender=ANN) if b"|M|n|do:" in r[3]], [], "held while inside")
        a.run("ns.S.inInstance = false")
        a.advance(2)
        g.step(8)
        order = []
        for r in g.sent(sender=ANN):
            if b"|M|n|do:" in r[3] and r[3].split(b"|")[3] not in order:
                order.append(r[3].split(b"|")[3])
        self.assertEqual(len(order), 5, "all five, no hourly cap")
        self.assertEqual(order[0], b"do:spend", "the biggest first")

    def test_old_news_is_not_told_at_the_update(self):
        """A seasoned character past many thresholds: the first look after
        the update marks them quietly."""
        g, a, b = two()
        a.run("""ns.db.mugs.v2 = nil ns.db.flights = 900 ns.db.mugs.reach = {}
            GetMoney = function() return 20000000 end
            ns.Mugs.Reset() ns.Rebind()""")
        a.advance(12)
        g.step(5)
        self.assertEqual([r for r in g.sent(sender=ANN) if b"|M|n|do:" in r[3] or b"|M|n|rung:" in r[3]], [])
        self.assertEqual(a.eval("ns.db.mugs.reach.flights"), 500)
        self.assertTrue(a.eval("ns.db.mugs.firsts['do:gold1k'] ~= nil"))
        a.run("ns.db.flights = 1000")
        a.advance(6)
        g.step(5)
        self.assertEqual(len({r[3] for r in g.sent(sender=ANN) if b"|M|n|rung:flights|1000" in r[3]}), 1, "a new step is told")
        self.assertEqual(a.eval("ns.db.mugs.reach.flights"), 1000)

    def test_warpath_kills_retune_is_quiet_then_climbs(self):
        """3.10.1: the kill ladder is 100 / 500 / 1,000 now. A player whose
        3.10 reach said 100 (beta) and who is past 500 hears nothing at the
        update; the next step is told once, and 99 -> 100 is told."""
        g, a, b = two()
        a.run("""ns.db.kills = 600 ns.db.mugs.reach = ns.db.mugs.reach or {} ns.db.mugs.reach.hk = 100
            ns.db.mugs.reach.kills2 = nil
            ns.Mugs.Reset() ns.Rebind()""")
        a.advance(12)
        g.step(5)
        self.assertEqual([r for r in g.sent(sender=ANN) if b"|M|n|rung:hk" in r[3]], [], "no old news")
        self.assertEqual(a.eval("ns.db.mugs.reach.kills2"), 500)
        a.run("ns.db.kills = 1000")
        a.advance(6)
        g.step(5)
        self.assertEqual(len({r[3] for r in g.sent(sender=ANN) if b"|M|n|rung:hk|1000" in r[3]}), 1, "1,000 is told")

    def test_a_100th_warpath_kill_is_told(self):
        g, a, b = two()
        a.run("ns.db.kills = 99")
        a.advance(6)
        g.step(5)
        a.run("ns.db.kills = 100")
        a.advance(6)
        g.step(5)
        self.assertEqual(len({r[3] for r in g.sent(sender=ANN) if b"|M|n|rung:hk|100|" in r[3]}), 1)

    def test_a_run_s_rolls(self):
        g, a, b = two()
        a.advance(6)
        a.run("""local key = ns.myFull or ns.myName
            ns.gdb.dgChars = ns.gdb.dgChars or {}
            local R = ns.gdb.dgChars[key] or { dg = {}, mates = {} }
            ns.gdb.dgChars[key] = R
            R.dg = R.dg or {}
            R.dg[289] = { name = "Scholomance", runs = 1, best = 3000, log = { { t = time(), len = 3000, clear = true, wipes = 3, deaths = 4,
                bosses = { "Gandling" }, party = {},
                drops = {
                  { item = "[Z]", q = 3, roll = 1, kind = "need", me = true, all = { "Ann;WARRIOR;1;need" } },   -- alone: no "Ouch"
                  { item = "[A]", q = 3, roll = 99, kind = "need", winner = "Rowena", wroll = 100, all = { "Ann;WARRIOR;99;need", "Rowena;DRUID;100;need" } },
                  { item = "[B]", q = 3, roll = 7, kind = "greed", winner = "Rowena", all = { "Ann;WARRIOR;7;greed" } },
                  { item = "[C]", q = 3, roll = 7, kind = "greed", winner = "Rowena", all = { "Ann;WARRIOR;7;greed" } },
                } } } }""")
        a.advance(6)
        g.step(5)
        told = {r[3].split(b"|")[3] for r in g.sent(sender=ANN) if b"|M|n|do:" in r[3]}
        self.assertEqual(told, {b"do:roll99", b"do:wipes3", b"do:dgclear"})
        self.assertEqual(a.eval("ns.db.mugs.n.lost"), 3)
        self.assertEqual(a.eval("ns.db.mugs.n.dry"), 0, "the lone blue ended the dry spell")

    def test_only_a_run_worth_one_offers_a_mug(self):
        """Joe, Dec 28, on "Good run: no deaths": "this is gonna happen too often"."""
        def run(dg, name, runs, **e):
            g, a, b = two()
            a.advance(6)
            e = ", ".join(f"{k} = {v}" for k, v in {"deaths": 0, "wipes": 0, "clear": "true", **e}.items())
            a.run(f"""ns.gdb.dgChars = {{ [ns.myFull or ns.myName] = {{ mates = {{}}, dg = {{ [{dg}] = {{ name = "{name}", runs = {runs}, log = {{ {{
                t = time(), {e}, bosses = {{ "Boss" }}, party = {{ {{ name = "Rowena", class = "DRUID" }} }},
                drops = {{ {{ item = "[Robe]", q = 4, winner = "Rowena", wclass = "DRUID", wkind = "need" }} }} }} }} }} }} }} }}""")
            a.advance(8)
            return counts(a, "run").get("fired", 0), counts(a, "loot").get("fired", 0)
        self.assertEqual(run(289, "Scholomance", 5), (0, 1), "another clean run is a run; an epic there is news")
        self.assertEqual(run(289, "Scholomance", 1), (1, 1), "your first time through")
        self.assertEqual(run(289, "Scholomance", 1, clear="nil"), (0, 1), "not through it")
        self.assertEqual(run(289, "Scholomance", 5, wipes=1), (1, 1), "a dungeon you came back from a wipe in")
        self.assertEqual(run(2981, "Hyjal Summit", 5, wipes=2), (0, 0), "a raid night has wipes and epics")

    def test_lost_rolls_go_by_how_unlikely_the_streak_is(self):
        """Joe, Dec 28: "10 rolls lost in a roll might be a little.. low of a bar"."""
        g, a, b = two()
        a.advance(6)

        def lose(n, rollers, kind="greed", others=None, won=False):
            allr = ['"Ann;WARRIOR;5;%s"' % kind] + ['"P%d;MAGE;50;%s"' % (i, others or kind) for i in range(rollers - 1)]
            allr += ['"Q%d;MAGE;;pass"' % i for i in range(3)]   # passing isn't rolling
            for i in range(n):
                a.run(f"ns.Mugs.OnDrop({{ item = '[X]', q = 2, roll = {i % 40 + 5}, kind = '{kind}', me = {'true' if won else 'nil'}, all = {{ {', '.join(allr)} }} }}, {{ t = 1 }})")

        def told():
            g.step(3)
            return list(dict.fromkeys(r[3].split(b"|")[4] for r in g.sent(sender=ANN) if b"|M|n|do:lost10|" in r[3]))   # group and guild
        a.run("ns.db.mugs.n.lost = 9")          # the old bar's count: one short of it
        lose(19, 5)
        self.assertEqual(told(), [])
        lose(5, 5, others="need")               # a Greed under someone's Need was never yours to win
        self.assertEqual(told(), [])
        lose(1, 5)
        self.assertEqual(told(), [b"~20"])
        lose(30, 5)
        self.assertEqual(len(told()), 1, "once a streak")
        lose(1, 5, won=True)
        lose(42, 10)
        self.assertEqual(len(told()), 1, "a raid's rolls are lost more often")
        lose(1, 10)
        self.assertEqual(told()[1:], [b"~43"])
        lose(1, 5, won=True)
        lose(16, 4, kind="need")
        self.assertEqual(told()[2:], [b"~16"])
        self.assertIn("lost 20 rolls in a row", offer_line(b))
        self.assertEqual(b.eval("select(2, ns.Mugs.Words('do:lost10', '', 'Ann'))"), "Ann lost 10 rolls in a row", "from an older Warpath")

    def test_loot_offered_only_for_an_epic(self):
        g, a, b = two()
        a.advance(6)
        a.run("""local key = ns.myFull or ns.myName
            ns.gdb.dgChars = ns.gdb.dgChars or {}
            local R = ns.gdb.dgChars[key] or { dg = {}, mates = {} }
            ns.gdb.dgChars[key] = R
            R.dg = R.dg or {}
            R.dg[36] = { name = "The Deadmines", runs = 1, log = { { t = time(), deaths = 1, bosses = {}, party = { { name = "Rowena", class = "DRUID" } },
                drops = { { item = "[Blue Thing]", q = 3, winner = "Rowena", wclass = "DRUID" } } } } }""")
        a.advance(8)
        self.assertEqual(counts(a, "loot").get("fired", 0), 0, "a blue doesn't fire any more")

    def test_rez_inside_is_routine(self):
        g, a, b = two()
        a.run("ns.S.inInstance = true")
        a.fire("RESURRECT_REQUEST", "Rowena")
        a.run("ns.S.inInstance = false")
        a.fire("PLAYER_ALIVE")
        a.advance(2)
        self.assertEqual(counts(a, "rez").get("fired", 0), 0)

    def test_records_wait_for_ten_campaigns_and_ten_percent(self):
        g, a, b = two()
        a.run("ns.db.campaigns = {} for i = 1, 9 do ns.db.campaigns[i] = { start = i, kills = 10 } end ns.session = ns.session or {} ns.session.kills = 50")
        a.run("ns.Mugs.Records()")
        a.advance(2)
        self.assertEqual(counts(a, "record").get("fired", 0), 0, "9 campaigns: too early")
        a.run("ns.db.campaigns[10] = { start = 10, kills = 48 } ns.Mugs.Records()")
        a.advance(2)
        self.assertEqual(counts(a, "record").get("fired", 0), 0, "50 isn't 10% over 48")
        a.run("ns.session.kills = 53 ns.Mugs.Records()")
        a.advance(2)
        self.assertEqual(counts(a, "record")["fired"], 1)

    def test_battlegrounds_in_a_row_and_losses(self):
        g, a, b = two()
        a.advance(6)
        a.run("""local key = ns.myFull or ns.myName
            ns.gdb.bgChars = ns.gdb.bgChars or {}
            local B = ns.gdb.bgChars[key] or {}
            ns.gdb.bgChars[key] = B
            B.matches = B.matches or {}
            for i = 1, 7 do B.matches[#B.matches + 1] = { bg = "WSG", res = "lost", team = {} } end""")
        a.advance(6)
        a.run("local B = ns.gdb.bgChars[ns.myFull or ns.myName] B.matches[#B.matches + 1] = { bg = 'WSG', res = 'lost', team = {} }")
        a.advance(6)
        g.step(5)
        told = [r[3] for r in g.sent(sender=ANN) if b"|M|n|do:bglost8" in r[3]]
        self.assertEqual(len(set(told)), 1, "the eighth loss in a row (party and guild carry the same note)")

    def test_the_nemesis(self):
        g, a, b = two()
        for _ in range(3):
            a.run("ns.Mugs.Died({ pvp = true, kf = 'Kragg-Forever' })")
        a.advance(6)
        a.run("ns.db.victims = ns.db.victims or {} ns.db.victims['Kragg-Forever'] = 1")
        a.advance(6)
        g.step(5)
        told = [r[3] for r in g.sent(sender=ANN) if b"|M|n|do:nemesis|Kragg" in r[3]]
        self.assertEqual(len(set(told)), 1)

    def test_days_played_from_played(self):
        g, a, b = two()
        a.advance(6)
        a.fire("TIME_PLAYED_MSG", 86400 * 9 + 86000, 100)
        a.advance(6)   # the first reading sets the floor
        a.fire("TIME_PLAYED_MSG", 86400 * 10 + 5, 100)
        a.advance(6)
        g.step(5)
        told = [r[3] for r in g.sent(sender=ANN) if b"|M|n|do:day|" in r[3]]
        self.assertEqual(len(set(told)), 1)
        self.assertIn(b"10 full days~10", told[0])
        self.assertEqual(b.eval("ns.Mugs.Words('do:day', '10 full days~10')"), 2, "every tenth day is 2 mugs")

    def test_the_reason_log_keeps_200(self):
        g, a, b = two()
        a.run("for i = 1, 205 do ns.Mugs.Log(i % 2 == 0 and 'got' or 'gave', { name = 'Rowena Ashby' }, 'do:roll99', '~' .. i, 1) end")
        self.assertEqual(a.eval("#ns.db.mugs.log"), 200)
        first = a.eval("ns.Mugs.ReadLog(1)")
        self.assertEqual((first["dir"], first["who"], first["kind"], first["detail"]), ("r", "Rowena Ashby", "do:roll99", "~6"))
        # a real raise writes both ends
        moment(a, "duel")
        a.advance(2)
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        land(b)
        last = b.eval("ns.Mugs.ReadLog(#ns.db.mugs.log)")
        self.assertEqual((last["dir"], last["kind"]), ("r", "duel"))
        last = a.eval("ns.Mugs.ReadLog(#ns.db.mugs.log)")
        self.assertEqual((last["dir"], last["kind"]), ("g", "duel"))

    def test_nothing_is_held_since_3_10_1(self):
        g, a, b = two()
        self.assertFalse(a.eval("ns.Mugs.HOLD.fastmount"))


FOREVER = """GetNumSkillLines, GetSkillLineInfo, GetItemInfoInstant = nil, nil, nil
    C_Item = C_Item or {}
    C_Item.GetItemInfoInstant = function(link)
        local id = tonumber(tostring(link):match("item:(%d+)") or link)
        local t = __H.items and __H.items[id]
        if not t then return nil end
        return id, "Weapon", "", t.loc, 0, t.class, t.sub
    end"""


class Streaks(unittest.TestCase):
    """3.10.2 (Joe 22:55Z Dec 19): kill streaks of 5 and the steps after
    fire a mug, named as the book names them. Live only: a streak restored
    by a /reload or login is never told again."""

    def setUp(self):
        self.g, self.a, self.b = two()
        self.a.advance(6)

    def streak(self, n, secs=2):
        self.a.run(f"ns.session.streak = {n}")
        self.a.advance(secs)
        self.g.step(3)

    def notes(self):
        return [r[3] for r in self.g.sent(sender=ANN, channel="GUILD") if b"|M|n|do:streak|" in r[3]]

    def test_steps_and_tiers(self):
        steps = self.a.eval("""(function() local S = ns.Mugs.StreakStep return table.concat({
            tostring(S(0, 4)), tostring(S(4, 5)), tostring(S(5, 9)), tostring(S(4, 12)), tostring(S(14, 15)),
            tostring(S(19, 20)), tostring(S(20, 29)), tostring(S(29, 30)), tostring(S(35, 41)) }, ",") end)()""")
        self.assertEqual(steps, "nil,5,nil,10,15,20,nil,30,40")
        tiers = [self.a.eval(f"(ns.Mugs.Words('do:streak', 'X~{n}', 'Shalla'))") for n in (5, 10, 15, 20, 30)]
        self.assertEqual(tiers, [1, 2, 2, 3, 3])
        _, offer, why = self.a.eval("{ ns.Mugs.Words('do:streak', 'Legend of the Warpath~20', 'Shallandria') }").values()
        self.assertEqual(offer, "Shallandria: Legend of the Warpath!")
        self.assertEqual(why, "20 kills in a row, no deaths")

    def test_rampage_is_told_once_and_reaches_a_guildmate(self):
        a, b = self.a, self.b
        self.streak(0)
        for n in (1, 2, 3, 4):
            self.streak(n)
        self.assertEqual(self.notes(), [], "Bloodthirsty (3) gets no mug")
        self.streak(5)
        self.assertEqual(len(self.notes()), 1)
        self.assertIn(b"Rampage", self.notes()[0])
        self.assertIn("Rampage", offer_line(b) or "")
        self.streak(6)
        self.streak(7)
        self.assertEqual(len(self.notes()), 1, "nothing until the next step")

    def test_waits_for_combat_and_tells_only_the_highest(self):
        a = self.a
        self.streak(4)
        a.run("__inC = true UnitAffectingCombat = function(u) return u == 'player' and __inC end")
        self.streak(6)
        self.streak(11)
        self.assertEqual(self.notes(), [], "held while fighting")
        a.run("__inC = false")
        self.streak(11)
        notes = self.notes()
        self.assertEqual(len(notes), 1, "one mug for the fight")
        self.assertIn(b"Warmonger", notes[0])

    def test_a_restored_streak_is_not_told_again(self):
        """Login or /reload: the campaign restores the streak; the first
        look only notes it (the first-sighting lesson)."""
        a = self.a
        a.run("ns.session.streak = 12 ns.Mugs.StreakResetForTest()")
        self.streak(12)
        self.streak(13)
        self.assertEqual(self.notes(), [])
        self.streak(15)
        self.assertEqual(len(self.notes()), 1)
        self.assertIn(b"Unstoppable", self.notes()[0])

    def test_a_death_starts_again(self):
        self.streak(4)
        self.streak(5)
        self.streak(0)
        self.streak(5)
        self.assertEqual(len(self.notes()), 2)


def told(g, key):
    return {r[3] for r in g.sent(sender=ANN) if f"|M|n|do:{key}|".encode() in r[3]}


class Forever(unittest.TestCase):
    """3.10.1 (Joe's probe 07:14Z Dec 19): Forever has no skill list API and
    no global GetItemInfoInstant, and shows no Riding skill. The skill
    moments read the skill-up lines, the gear ones C_Item, the fast mount
    the ride's speed."""

    def setUp(self):
        self.g, self.a, self.b = two()
        self.a.run(FOREVER)
        self.a.advance(6)

    def skill(self, name, n):
        self.a.fire("CHAT_MSG_SKILL", self.a.line("SKILL_RANK_UP", name, n))   # the client's own wording

    def test_skills_come_from_the_skill_up_lines(self):
        a, g = self.a, self.g
        self.skill("Cooking", 300)
        self.skill("First Aid", 300)
        a.advance(3)
        g.step(5)
        self.assertEqual(told(g, "cff"), set(), "Fishing isn't known yet")
        self.assertEqual(a.eval("ns.db.mugs.sk['First Aid']"), 300)
        self.skill("Fishing", 299)
        self.skill("Fishing", 300)
        self.skill("Unarmed", 300)
        a.advance(3)
        g.step(5)
        self.assertEqual(len(told(g, "cff")), 1, "all three at 300, told within seconds")
        self.assertEqual(len(told(g, "unarmed")), 1)
        self.skill("Unarmed", 12)   # a stray lower line never lowers it
        self.assertEqual(a.eval("ns.db.mugs.sk.Unarmed"), 300)

    def test_a_skill_milestone_is_told(self):
        """The skill-up line lost its number to an "and" before 3.10.1."""
        self.skill("First Aid", 150)
        self.a.advance(2)
        self.g.step(5)
        notes = {r[3] for r in self.g.sent(sender=ANN) if b"|M|n|first|skill~" in r[3]}
        self.assertEqual(len(notes), 1)
        self.assertIn(b"First Aid", next(iter(notes)))

    def test_exalted_and_revered_are_told(self):
        a, g = self.a, self.g
        a.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", a.line("FACTION_STANDING_CHANGED", a.eval("FACTION_STANDING_LABEL7"), "Orgrimmar"))
        a.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", a.line("FACTION_STANDING_CHANGED", a.eval("FACTION_STANDING_LABEL8"), "Orgrimmar"))
        a.advance(2)
        g.step(5)
        self.assertEqual(len(told(g, "revered")), 1)
        self.assertEqual(len({r[3] for r in g.sent(sender=ANN) if b"|M|n|first|exalted~" in r[3]}), 1)

    def test_duel_lines_are_read(self):
        """The positional "%1$s" slots never matched before 3.10.1."""
        a, g = self.a, self.g
        a.run("ns.db.mugs.n.duels = 9")
        a.fire("CHAT_MSG_SYSTEM", a.line("DUEL_WINNER_KNOCKOUT", "Ann", "Rowena"))
        a.advance(2)
        self.assertIn("duel", offer_line(a) or "")
        g.step(5)
        self.assertEqual(len(told(g, "duels")), 1, "ten in a row")
        a.fire("CHAT_MSG_SYSTEM", a.line("DUEL_WINNER_RETREAT", "Rowena", "Ann"))   # %2$s (Ann) fled from %1$s
        self.assertEqual(a.eval("ns.db.mugs.n.duels"), 0, "a loss starts again")

    def test_a_full_set_reads_c_item(self):
        a, g = self.a, self.g
        a.run("""__H.items = { [100] = { class = 2, sub = 1, loc = "INVTYPE_2HWEAPON" } }
            GetInventoryItemQuality = function(_, slot) if slot == 17 then return nil end return 3 end
            GetInventoryItemLink = function(_, slot) if slot == 16 then return "|Hitem:100|h[Axe]|h" end end""")
        a.fire("PLAYER_EQUIPMENT_CHANGED", 16)
        a.advance(4)
        g.step(5)
        subs = {t.split(b"|")[4] for t in told(g, "fullset")}
        self.assertEqual(subs, {b"blue"}, "only the highest newly-reached set tier fires (green marked quietly)")
        self.assertTrue(a.eval("ns.db.mugs.firsts['do:fullset:green'] ~= nil"))

    def test_a_run_with_a_fishing_pole_reads_c_item(self):
        a, g = self.a, self.g
        a.run("""__H.items = { [6256] = { class = 2, sub = 20, loc = "INVTYPE_2HWEAPON" } }
            GetInventoryItemLink = function(_, slot) if slot == 16 then return "|Hitem:6256|h[Fishing Pole]|h" end end
            local key = ns.myFull or ns.myName
            ns.gdb.dgChars = ns.gdb.dgChars or {}
            local R = ns.gdb.dgChars[key] or { dg = {}, mates = {} }
            ns.gdb.dgChars[key] = R
            R.dg = R.dg or {}
            R.dg[289] = { name = "Scholomance", runs = 1, best = 3000, log = { { t = time(), len = 3000, clear = true, wipes = 0,
                deaths = 0, bosses = { "Gandling" }, party = {}, drops = {} } } }""")
        a.advance(6)
        g.step(5)
        self.assertEqual(len(told(g, "pole")), 1)

    def ride(self, speed, secs=4, taxi=False):
        self.a.run(f"""IsMounted = function() return {'true' if speed else 'false'} end
            UnitOnTaxi = function() return {'true' if taxi else 'false'} end
            GetUnitSpeed = function() return {speed or 7}, {speed or 7}, 0, 4.7 end""")
        self.a.advance(secs)
        self.a.run("IsMounted = function() return false end")
        self.g.step(5)

    def test_a_fast_mount_after_a_slow_one_is_told(self):
        a, g = self.a, self.g
        self.ride(11.2)
        self.ride(None)
        self.ride(14, secs=2)
        self.assertEqual(told(g, "fastmount"), set(), "needs 3 s at that speed")
        self.ride(14, taxi=True)
        self.assertEqual(told(g, "fastmount"), set(), "a flight isn't a mount")
        self.ride(14)
        self.assertEqual(len(told(g, "fastmount")), 1)
        self.assertEqual(a.eval("ns.db.mugs.n.ridingDay"), a.eval("date('%Y-%m-%d')"), "it beats the 500 g spend")

    def test_already_fast_at_the_update_is_old_news(self):
        a, g = self.a, self.g
        self.ride(14)
        self.assertEqual(told(g, "fastmount"), set())
        self.assertTrue(a.eval("ns.db.mugs.firsts['do:fastmount'] ~= nil"), "marked quietly")
        self.ride(11.2)
        self.ride(14)
        self.assertEqual(told(g, "fastmount"), set(), "and never told later")

    def test_not_inside_an_instance(self):
        a, g = self.a, self.g
        self.ride(11.2)
        a.run("ns.S.inInstance = true __H.instance = true")
        self.ride(14)
        self.assertEqual(told(g, "fastmount"), set())


class Welcome(unittest.TestCase):
    """3.10.1 (Joe 06:15Z Dec 19): a one-time welcome mug for updating, once
    per account, saved until someone is there to mug you."""

    def updated(self, w, online=1, v2=True):
        w.run(f"""ns.gdb.mugWelcome = nil ns.gdb.installed = "3.10.0"
            GetNumGuildMembers = function() return 3, {online} end
            {'' if v2 else 'ns.db.mugs.v2 = nil'}
            ns.Mugs.Reset() ns.Rebind()""")

    def told(self, g, sender=ANN):
        return [r for r in g.sent(sender=sender) if b"|M|n|do:welcome|" in r[3]]

    def test_saved_while_alone_then_lands_even_after_the_quiet_first_look(self):
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        self.updated(a, online=1, v2=False)   # the first look after the update is quiet
        g.step(90)
        self.assertEqual(self.told(g), [], "nobody else online: kept")
        self.assertFalse(a.eval("ns.gdb.mugWelcome.done ~= nil"))
        a.run("GetNumGuildMembers = function() return 3, 2 end")   # a guildmate comes online
        g.step(5)
        self.assertEqual(len(self.told(g)), 1)
        self.assertTrue(shown(b, "WarpathMugOffer"))
        self.assertEqual(offer_line(b).split("|r")[1], " got the mug update!")
        click(b, "WarpathMugOffer.raise")
        g.step(2)
        land(a)
        self.assertEqual(a.eval("WarpathMugArrive.line:GetText()"), "Welcome to the mug update!")
        self.assertTrue(a.eval("ns.gdb.mugWelcome.done ~= nil"))
        a.run("GetNumGuildMembers = function() return 3, 3 end")
        g.step(700)
        self.assertEqual(len(self.told(g)), 1, "done: never told again")

    def test_an_alt_doesnt_tell_it_again_and_a_peer_sees_one_account_once(self):
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        self.updated(a, online=2)
        g.step(40)
        self.assertEqual(len(self.told(g)), 1)
        self.assertTrue(shown(b, "WarpathMugOffer"))
        close_offer(b)
        by = a.eval("ns.gdb.mugWelcome.by")
        # nobody raised: told again when who's online changes, but the peer who saw it isn't asked twice
        b.run("ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {}")
        a.run("GetNumGuildMembers = function() return 3, 3 end")
        g.step(610)
        self.assertEqual(len(self.told(g)), 2)
        self.assertFalse(shown(b, "WarpathMugOffer"), "one offer per account")
        # the same account's welcome from an alt
        b.run(f"ns.Mugs.OnMessage('M|n|do:welcome|{by}|MAGE|0||', 'Cid Roe', 'GUILD')")
        b.advance(2)
        self.assertFalse(shown(b, "WarpathMugOffer"))
        # done on the account: an alt's login tells nothing
        a.run("ns.gdb.mugWelcome.done = 1 ns.Mugs.Reset() ns.Rebind()")
        g.step(700)
        self.assertEqual(len(self.told(g)), 2)

    def test_a_guild_updating_at_once_cant_flood(self):
        g, a, b = two()
        b.run("ns.db.mugs.n.welK = date('%Y-%m-%d') ns.db.mugs.n.welN = 3")
        b.run(f"ns.Mugs.OnMessage('M|n|do:welcome|Zed-Forever|MAGE|0||', {lua_str(ANN)}, 'GUILD')")
        b.advance(2)
        self.assertFalse(shown(b, "WarpathMugOffer"), "at most 3 welcomes a day")
        b.run("ns.db.mugs.n.welN = 0")
        b.run(f"ns.Mugs.OnMessage('M|n|do:welcome|Xia-Forever|MAGE|0||', {lua_str(ANN)}, 'GUILD')")
        b.advance(2)
        self.assertTrue(shown(b, "WarpathMugOffer"), "under the cap it's offered")

    def test_an_ally_in_another_guild_is_welcomed_too(self):
        """Joe 06:47Z: allies get the welcome as well."""
        g, (a, b) = net(ANN, ROW)
        self.updated(a, online=1)   # an updater, not a fresh install
        pair(g, a, b)
        g.step(5)
        close_offer(b)   # the "now your ally" mug from pairing
        b.run("ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {} ns.db.mugs.firsts = {}")
        a.run("ns.Mugs.Reset() ns.Rebind()")
        since = len(g.log)
        g.step(40)
        sent = [r for r in g.sent(since, sender=ANN, channel="WHISPER") if r[3].startswith(b"1|W|")]
        self.assertTrue(sent, "told in the ally envelope")
        self.assertTrue(shown(b, "WarpathMugOffer"))
        self.assertEqual(offer_line(b).split("|r")[1], " got the mug update!")

    def test_a_new_install_joins_warpath(self):
        """Joe 06:50Z: it lives on. A fresh install, on any later version, is welcomed to Warpath."""
        g, (a, b) = net(ANN, ROW, guilds={ANN: "Blood Oath", ROW: "Blood Oath"})
        a.run("""ns.gdb.mugWelcome = nil ns.gdb.installed = false
            GetNumGuildMembers = function() return 3, 2 end
            ns.Mugs.Reset() ns.Rebind()""")
        g.step(40)
        self.assertEqual(len([r for r in g.sent(sender=ANN) if b"|M|n|do:joined|" in r[3]]), 1)
        self.assertEqual(self.told(g), [], "not the update line")
        self.assertEqual(offer_line(b).split("|r")[1], " joined Warpath!")
        click(b, "WarpathMugOffer.raise")
        g.step(2)
        land(a)
        self.assertEqual(a.eval("WarpathMugArrive.line:GetText()"), "Welcome to Warpath!")
        self.assertTrue(a.eval("ns.gdb.mugWelcome.done ~= nil"))


class WelcomeFix(unittest.TestCase):
    """3.10.1 fixes (Joe 22:56Z/22:57Z Dec 19): a welcome heard while the gate
    was shut was dropped, so it came through hours late; and an arrival docked
    under an offer slid out with it, half off the screen's left edge."""

    def test_a_welcome_heard_while_the_gate_is_shut_waits_for_it(self):
        g, a, b = two()
        b.run("ns.Mugs.session.last = GetTime()")   # another offer a moment ago
        b.run(f"ns.Mugs.OnMessage('M|n|do:welcome|Zed-Forever|MAGE|0||', {lua_str(ANN)}, 'GUILD')")
        b.advance(2)
        self.assertFalse(shown(b, "WarpathMugOffer"), "the 3-minute gap holds it")
        self.assertEqual(counts(b, "do:welcome").get("offered", 0), 0)
        g.step(200)   # the gap passes: offered without the sender telling it again
        self.assertTrue(shown(b, "WarpathMugOffer"))
        self.assertEqual(offer_line(b).split("|r")[1], " got the mug update!")
        self.assertEqual(counts(b, "do:welcome")["offered"], 1)
        # once offered, the account's welcome isn't held or offered again
        close_offer(b)
        b.run("ns.Mugs.session.last = -1e9 ns.Mugs.session.pair = {}")
        b.run(f"ns.Mugs.OnMessage('M|n|do:welcome|Zed-Forever|MAGE|0||', {lua_str(ANN)}, 'GUILD')")
        g.step(10)
        self.assertFalse(shown(b, "WarpathMugOffer"))
        self.assertEqual(b.eval("next(ns.Mugs.held) == nil"), True)

    def test_a_welcome_loses_to_nothing_but_your_own_switches(self):
        g, a, b = two()
        b.run("ns.cfg.mugFirsts = false ns.Mugs.session.last = GetTime()")
        b.run(f"ns.Mugs.OnMessage('M|n|do:welcome|Zed-Forever|MAGE|0||', {lua_str(ANN)}, 'GUILD')")
        g.step(200)
        self.assertFalse(shown(b, "WarpathMugOffer"), "switched off: not held")
        b.run("ns.cfg.mugFirsts = true")
        g.step(10)
        self.assertFalse(shown(b, "WarpathMugOffer"))

    def test_a_held_welcome_gives_up_after_half_an_hour(self):
        g, a, b = two()
        b.run("__H.combat = true")
        b.run(f"ns.Mugs.OnMessage('M|n|do:welcome|Zed-Forever|MAGE|0||', {lua_str(ANN)}, 'GUILD')")
        b.advance(2)
        self.assertEqual(b.eval("next(ns.Mugs.held) ~= nil"), True)
        b.advance(1900)
        b.run("ns.Mugs.HeldTick()")
        self.assertEqual(b.eval("next(ns.Mugs.held) == nil"), True)

    def test_an_arrival_under_a_leaving_offer_stays_by_the_war_table(self):
        g, a, b = two()
        moment(b, "lvl", name=ANN, cls="WARRIOR", detail="37")   # b is offered a mug
        b.advance(2)
        self.assertTrue(shown(b, "WarpathMugOffer"))
        moment(a, "lvl", detail="38")
        a.advance(2)
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        land(b)                                         # a mug lands while b's offer is up
        drive(b, "WarpathMugArrive", 0.5)               # slid in
        # docked under the offer, as Dock does when the offer is the column's lowest
        # block (the stub has no geometry, so set the anchor Dock would)
        b.run("""local f = WarpathMugArrive f:ClearAllPoints()
            f:SetPoint("TOPLEFT", WarpathMugOffer, "BOTTOMLEFT", 0, -3) f.home = { f:GetPoint() }""")
        anchor = "(function() local p, rel, rp, x = WarpathMugArrive:GetPoint() return rel:GetName() .. ' ' .. x end)()"
        b.run("ns.Gesture.Leave(WarpathMugOffer)")      # the offer slides out (answered or time up)
        self.assertEqual(b.eval(anchor), "WarpathHUD 0", "pinned by the war table, not riding the offer out")
        drive(b, "WarpathMugOffer", 0.5)
        self.assertFalse(shown(b, "WarpathMugOffer"))
        self.assertEqual(b.eval(anchor), "WarpathHUD 0", "the column closed up under the table")
        self.assertTrue(shown(b, "WarpathMugArrive"))


try:                     # real text metrics (the book's renderer), for Fit below
    import book_render as B  # noqa: E402
except ImportError:
    B = None

# Every moment's words with the longest realistic fill-ins: a 12-letter first
# name, a two-part name, the longest dungeon, faction, item and city names.
EVERY_LINE = r"""
local M, G = ns.Mugs, ns.Gesture
local NAME, FULL = "Mordrakkhaal", "Thalrissa Duskwhisper"
local DG, FAC = "The Temple of Atal'Hakkar", "Wintersaber Trainers"
local SUB = { dgclear = DG, bgfirst = "Alterac Valley", revered = FAC, cont = "Eastern Kingdoms",
    fullset = "green", enemycap = "Thunder Bluff", nemesis = "Thalrissa", oldgrudge = FULL,
    fast = DG, record = "Bloodiest night", air = "12 whole days", day = "15 full days" }
local N = { bgrow = 20, lowwin = 5, queue = 120, corpse = 45, wipes3 = 12, back = 365, twice = 100 }
local DET = { run = DG .. "~Thalrissa's 1st", bg = "Alterac Valley", lvl = "60", grudge = FULL,
    reunion = "52 weeks", anniv = "One year~a year", record = "Bloodiest night~bloodiest night",
    loot = "Thunderfury, Blessed Blade of the Windsee", mile = "40" }
local FIRST = { city = "Thunder Bluff", skill = "Leatherworking~300", exalted = FAC }
local out = {}
local function add(kind, detail, class)
    local tier, o, w = M.Words(kind, detail, NAME, class)
    out[#out + 1] = { kind = kind .. " " .. detail, tier = tier, o = o, w = w, class = class }
end
for k in pairs(M.DEEDS) do add("do:" .. k, (SUB[k] or "") .. "~" .. tostring(N[k] or 10)) end
for k, L in pairs(M.LADDERS) do add("rung:" .. k, tostring(L[M.Steps(L)])) end
for k in pairs(M.FIRSTS) do add("first", k .. "~" .. (FIRST[k] or "")) end
for k in pairs(M.MOMENTS) do
    if k == "class" then
        for c, t in pairs(M.CLASS) do for lv in pairs(t) do add("class", tostring(lv), c) end end
    else
        add(k, DET[k] or "")
    end
end
__LINES = out
"""


@unittest.skipIf(B is None, "needs the book renderer (Pillow)")
class Fit(unittest.TestCase):
    """Joe 00:52Z Dec 20: "Sometimes the mug messages get cut off... that
    shouldnt be a thing". Every mug line, offer and arrival, in the client's
    Friz at its widest (--fonts worst), shows in full: it wraps, nothing is
    cut with "...", and the block is tall enough that no line reaches the
    buttons or the grey line."""

    @classmethod
    def setUpClass(cls):
        cls.wow, cls.typ = B.boot(fonts="worst")
        cls.wow.run(EVERY_LINE)
        cls.n = int(cls.wow.eval("#__LINES"))

    def fits(self, frame, fs, label):
        w, typ = self.wow, self.typ
        text = w.eval(f"{frame}.{fs}:GetText()")
        width = w.eval(f"{frame}.{fs}:GetWidth()")
        self.assertTrue(w.eval(f"{frame}.{fs}:GetWordWrap()"), f"{label}: {fs} must wrap")
        path, size = w.eval(f"(function() local p, s = {frame}.{fs}:GetFont() return p .. '|' .. s end)()").split("|")
        lines = typ.lines(path, float(size), text, width, True)
        cap = w.eval(f"{frame}.{fs}:GetMaxLines()")
        self.assertTrue(cap == 0 or cap >= len(lines), f"{label}: {len(lines)} lines over a cap of {cap}: cut")
        for ln in lines:
            t = "".join(r for r, _ in ln)
            self.assertNotIn("...", t, f"{label}: {text!r} cut")
            if " " in t:   # a single word wider than the box can't wrap; none here is
                self.assertLessEqual(typ.width(path, float(size), t), width + 0.01, f"{label}: {t!r} past the edge")
        return len(lines)

    def test_every_offer_shows_in_full(self):
        w = self.wow
        for i in range(1, self.n + 1):
            row = f"__LINES[{i}]"
            if not w.eval(f"{row}.o"):
                continue
            label = w.eval(f"{row}.kind")
            w.run(f"""if WarpathMugOffer then WarpathMugOffer:Hide() end
                ns.Gesture.Offer({{ name = "Mordrakkhaal Stonebreaker", class = {row}.class or "DRUID" }},
                    {row}.o, {row}.tier, "do:x")""")
            self.assertTrue(shown(w, "WarpathMugOffer"), label)
            n = self.fits("WarpathMugOffer", "line", label)
            h = w.eval("WarpathMugOffer:GetHeight()")
            self.assertGreaterEqual(h, 9 + n * 16 + 8 + 29, f"{label}: {n} lines in a {h} block reach the buttons")

    def test_every_arrival_shows_in_full(self):
        w = self.wow
        w.run("ns.S.hud:Hide()")   # lands at once (no flight to the war table)
        try:
            for i in range(1, self.n + 1):
                row = f"__LINES[{i}]"
                if not w.eval(f"{row}.w"):
                    continue
                label = w.eval(f"{row}.kind")
                for tier in (1, 2, 3):
                    w.run(f"""if WarpathMugArrive then WarpathMugArrive:Hide() end
                        ns.Gesture.Arrive({{ name = "Mordrakkhaal Stonebreaker", class = "DRUID" }}, {row}.w, false, {tier}, "do:x")""")
                    n = self.fits("WarpathMugArrive", "line", label)
                    m = self.fits("WarpathMugArrive", "why", label)
                    h = w.eval("WarpathMugArrive:GetHeight()")
                    top = 27 + (n - 1) * 16    # the grey line, under the headline
                    self.assertGreaterEqual(h, top + m * 12 + 8 + 29, f"{label}: grey line into the button row")
            w.run("""if WarpathMugArrive then WarpathMugArrive:Hide() end
                ns.Gesture.Arrive({ name = "Mordrakkhaal Stonebreaker", class = "DRUID" }, "", true, 1)""")
            self.fits("WarpathMugArrive", "why", "Cheers")
        finally:
            w.run("ns.S.hud:Show()")


class TriggerAuditFixes(unittest.TestCase):
    """Regression tests for the MUG trigger audit fixes."""

    def test_back_wait_is_120_and_away_wait_is_30(self):
        g, a, b = two()
        self.assertEqual(a.eval("ns.Mugs.BACK_WAIT"), 120)
        self.assertEqual(a.eval("ns.Mugs.AWAY_WAIT"), 30)
        a.run(f"ns.Gesture.Raise({{ name = {lua_str(ROW)}, class = 'DRUID' }}, nil, false, 1, 'toast', '')")
        a.advance(60)
        a.run(f"ns.Mugs.OnEmote('Rowena raises a drink to you. Cheers!', {lua_str(ROW)})")
        a.advance(3)
        land(a)
        self.assertTrue(shown(a, "WarpathMugArrive"), "emote reply at 60 s should still count")
        self.assertEqual(a.eval("WarpathMugArrive.line:GetText()"), "Cheers!")

    def test_regular_runs_matches_short_name_keys(self):
        _, a, _ = two()
        a.run("""local key = ns.myFull or ns.myName
            ns.gdb.dgChars = { [key] = { dg = {}, mates = { Rowena = { n = 3 } } } }""")
        self.assertEqual(a.eval(f"ns.Mugs.RegularRuns({lua_str(ROW)})"), 3)
        self.assertEqual(a.eval("ns.Mugs.RegularRuns('Rowena')"), 3)

    def test_capped_queue_and_matches_still_trigger(self):
        g, a, b = two()
        a.advance(6)
        a.run("""local key = ns.myFull or ns.myName
            ns.gdb.bgChars = ns.gdb.bgChars or {}
            local B = ns.gdb.bgChars[key] or {}
            ns.gdb.bgChars[key] = B
            B.queue = {}
            for i = 1, 300 do B.queue[i] = { bg = 'WSG', at = i, w = 600 } end
            B.matches = {}
            for i = 1, 43 do B.matches[i] = { bg = 'WSG', res = 'won', team = {} } end
            for i = 44, 50 do B.matches[i] = { bg = 'WSG', res = 'lost', team = {} } end""")
        a.advance(6)
        a.run("""local B = ns.gdb.bgChars[ns.myFull or ns.myName]
            table.remove(B.queue, 1)
            B.queue[#B.queue + 1] = { bg = 'WSG', at = 999, w = 3700 }
            table.remove(B.matches, 1)
            B.matches[#B.matches + 1] = { bg = 'WSG', res = 'lost', team = {} }""")
        a.advance(6)
        g.step(5)
        self.assertGreaterEqual(len(told(g, "queue")), 1, "queue at cap 300 still fires do:queue")
        self.assertGreaterEqual(len(told(g, "bglost8")), 1, "matches at cap 50 still fires do:bglost8")

    def test_capped_matches_still_trigger_bg_win(self):
        _, a, _ = two()
        a.run("""local key = ns.myFull or ns.myName
            ns.gdb.bgChars = { [key] = { matches = {}, totals = { AB = { n = 50, w = 25 } } } }
            local M = ns.gdb.bgChars[key].matches
            for i = 1, 50 do M[i] = { bg = 'AB', res = 'lost', team = {} } end""")
        a.advance(6)
        a.run(f"""local B = ns.gdb.bgChars[ns.myFull or ns.myName]
            table.remove(B.matches, 1)
            B.matches[#B.matches + 1] = {{ bg = 'AB', res = 'won', team = {{ {lua_str(ROW)} }}, teamC = {{ [{lua_str(ROW)}] = 'DRUID' }} }}
            B.totals.AB.n = 51 B.totals.AB.w = 26""")
        a.advance(6)
        self.assertIn("Won Arathi Basin with", offer_line(a))

    def test_pole_requires_clear(self):
        g, a, b = two()
        a.run("""__H.items = { [6256] = { class = 2, sub = 20, loc = "INVTYPE_2HWEAPON" } }
            GetInventoryItemLink = function(_, slot) if slot == 16 then return "|Hitem:6256|h[Fishing Pole]|h" end end
            local key = ns.myFull or ns.myName
            ns.gdb.dgChars = { [key] = { dg = { [289] = { name = "Scholomance", runs = 1, log = { { t = time(), len = 60, clear = false, wipes = 0, deaths = 0, bosses = {}, party = {}, drops = {} } } } }, mates = {} } }""")
        a.advance(6)
        g.step(5)
        self.assertEqual(len(told(g, "pole")), 0, "aborted run does not fire do:pole")

    def test_held_tick_respects_daily_welcome_cap(self):
        g, a, b = two()
        b.run("ns.Mugs.session.last = GetTime()")
        b.run(f"ns.Mugs.OnMessage('M|n|do:welcome|Zed-Forever|MAGE|0||', {lua_str(ANN)}, 'GUILD')")
        b.advance(2)
        self.assertEqual(b.eval("next(ns.Mugs.held) ~= nil"), True)
        b.run("ns.db.mugs.n.welK = date('%Y-%m-%d') ns.db.mugs.n.welN = ns.Mugs.WELCOME_DAY")
        g.step(200)
        self.assertFalse(shown(b, "WarpathMugOffer"), "held welcome must not exceed WELCOME_DAY")

    def test_inside_deeds_has_no_dead_epic(self):
        _, a, _ = two()
        self.assertFalse(a.eval("ns.Mugs.INSIDE_DEEDS.epic == true"))

    def test_typed_toast_other_name_does_not_copy_target_class(self):
        g, a, b = two()
        a.run("""UnitName = function(u) if u == 'target' then return 'Stranger' elseif u == 'player' then return 'Ann' end end
            UnitIsPlayer = function(u) return u == 'target' end
            UnitClass = function(u) if u == 'target' then return 'Mage', 'MAGE' else return 'Warrior', 'WARRIOR' end end
            ns.FullName = function(u) if u == 'target' then return 'Stranger One' end end
            ns.Mugs.Reset() ns.Rebind()""")
        a.run(f"SlashCmdList.WARPATHTOAST({lua_str(ROW)})")
        g.step(2)
        self.assertEqual(a.eval("ns.Mugs.Pairs()[ns.Mugs.Key('Rowena Ashby')].c"), None, "must not copy target's MAGE class")

    def test_chat_msg_loot_parses_forever_cniq_and_legacy_hex(self):
        g, a, b = two()
        a.run("ns.S.inInstance = false")
        a.run("ns.Mugs.events_test_loot = nil")
        # Forever |cnIQ4 outdoors fires wepic; inside does not
        a.run("""local f = CreateFrame('Frame')""")
        a.fire("CHAT_MSG_LOOT", "You receive loot: |cnIQ4:|Hitem:278215::::::::60:1484:::::::::|h[Drape]|h|r.")
        g.step(3)
        self.assertEqual(len(told(g, "wepic")), 1, "|cnIQ4 outdoors fires do:wepic")
        a.run("ns.S.inInstance = true")
        a.fire("CHAT_MSG_LOOT", "You receive loot: |cnIQ4:|Hitem:278216::::::::60:1484:::::::::|h[Belt]|h|r.")
        g.step(3)
        self.assertEqual(len(told(g, "wepic")), 1, "|cnIQ4 inside does not fire do:wepic")
        # Forever |cnIQ5 fires legend even inside
        a.fire("CHAT_MSG_LOOT", "You receive loot: |cnIQ5:|Hitem:19019::::::::60:::::::::|h[Thunderfury]|h|r.")
        g.step(3)
        self.assertEqual(len(told(g, "legend")), 1, "|cnIQ5 fires do:legend")
        # Legacy hex fallback still fires wepic outdoors
        a.run("ns.S.inInstance = false")
        a.fire("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:12345::::::::60:::::::::|h[Old Epic]|h|r.")
        g.step(3)
        wepics = [r for r in g.sent(sender=ANN) if b"|M|n|do:wepic|" in r[3] and r[1] == "GUILD"]
        self.assertEqual(len(wepics), 2, "legacy |cffa335ee still fires do:wepic")

    def test_inside_deeds_send_live_and_do_not_double_fire_at_run_close(self):
        g, a, b = two()
        a.run("ns.S.inInstance = true")
        a.run("""ns.db.mugs.firsts['do:blue1'] = nil
            __drops = {
                { q = 3, roll = 99, kind = 'need', me = false, all = { 'Ann;WARRIOR;99;need', 'Rowena;DRUID;100;need' } },
                { q = 3, roll = 99, kind = 'need', me = true,  all = { 'Ann;WARRIOR;99;need', 'Rowena;DRUID;50;need' } },
                { q = 3, roll = 80, kind = 'need', me = true,  all = { 'Ann;WARRIOR;80;need' } },
                { q = 3, roll = 70, kind = 'need', me = true,  all = { 'Ann;WARRIOR;70;need' } },
            }
            __run = { t = time() }
            for _, d in ipairs(__drops) do ns.Mugs.OnDrop(d, __run) end""")
        g.step(3)
        self.assertEqual(len(told(g, "roll99")), 1, "roll99 sent live inside instance")
        self.assertEqual(len(told(g, "twice")), 0, "the same roll twice is no news any more")
        self.assertEqual(len(told(g, "blue1")), 1, "blue1 sent live inside instance")
        self.assertEqual(len(told(g, "blues3")), 0, "three blues is only a colour")
        self.assertEqual(a.eval("#ns.db.mugs.out"), 0, "INSIDE_DEEDS bypass outbox")
        # Closing the run with the same drop tables must not double-fire any of them
        a.run("ns.Mugs.MyRun(289, { name = 'Scholomance', log = {} }, { t = __run.t, len = 1800, clear = true, wipes = 0, drops = __drops })")
        g.step(3)
        self.assertEqual(len(told(g, "roll99")), 1, "no double-fire for roll99")
        self.assertEqual(len(told(g, "blue1")), 1, "no double-fire for blue1")
        self.assertEqual(len(told(g, "blues3")), 0)

    def test_a_first_blue_is_one_you_needed(self):
        g, a, b = two()
        a.run("ns.db.mugs.firsts['do:blue1'] = nil")
        greed = "{ q = 3, roll = 50, kind = 'greed', me = true, all = { 'Ann;WARRIOR;50;greed' } }"
        a.run(f"ns.Mugs.OnDrop({greed}, {{ t = 1 }})")
        a.run(f"ns.Mugs.MyRun(289, {{ name = 'Scholomance', log = {{}} }}, {{ t = 2, len = 1800, clear = true, wipes = 0, drops = {{ {greed} }} }})")
        g.step(3)
        self.assertEqual(len(told(g, "blue1")), 0, "Greed: nobody wanted it")
        self.assertEqual(a.eval("ns.db.mugs.n.dry or 0"), 0, "but it isn't a dry run")
        a.run("ns.Mugs.OnDrop({ q = 3, roll = 50, kind = 'need', me = true, all = { 'Ann;WARRIOR;50;need' } }, { t = 3 })")
        g.step(3)
        self.assertEqual(len(told(g, "blue1")), 1)

    def test_old_runs_added_later_are_no_news_but_set_the_time_to_beat(self):
        g, a, b = two()
        a.run("""local R, log, all = ns.Deeds.Rec(), {}, ns.DungeonLore.BY[33].bosses
            for i = 1, 60 do log[i] = { t = i, len = 2000, clear = true, journal = true, bosses = all } end
            R.dg[33] = { name = 'Shadowfang Keep', runs = 60, bosses = {}, cleared = true, log = log, best = 2000,
                         fast = { all = { len = 2000, t = 1, journal = true } } }
            R.mates.Rowena = { n = 60 }
            ns.Mugs.OldRuns()""")
        g.step(30)
        for key in ("dgclear", "alldg"):
            self.assertEqual(len(told(g, key)), 0, key)
        self.assertEqual([r for r in g.sent(sender=ANN) if b"rung:runs" in r[3] or b"rung:pruns" in r[3] or b"~dg" in r[3]], [])
        # a full clear a tenth faster is a record; a short run isn't
        run = "ns.Mugs.MyRun(33, ns.Deeds.Rec().dg[33], { t = time(), len = %d, clear = true, wipes = 0, bosses = %s })"
        a.run(run % (900, "{ 'Archmage Arugal' }"))
        g.step(3)
        self.assertEqual(len(told(g, "fast")), 0)
        a.run(run % (1500, "ns.DungeonLore.BY[33].bosses"))
        g.step(3)
        self.assertEqual(len(told(g, "fast")), 1)


class RobustnessAudit(unittest.TestCase):
    """Deep audit regression tests: full-name identity, zero upgrade/backlog
    floods, transport delivery, trigger hygiene, and Gesture UI state machine."""

    def test_no_first_name_collision_in_has_warpath_or_levels(self):
        g, a, b = two()
        a.run("ns.Mugs.Heard('The Tank')")
        self.assertTrue(a.eval("ns.Mugs.HasWarpath('The Tank')"))
        self.assertFalse(a.eval("ns.Mugs.HasWarpath('The Daedra')"), "same first word must not match")
        self.assertFalse(a.eval("ns.Mugs.HasWarpath('The')"), "bare ambiguous first word must not match")
        # Seeing "The Lowbie" at 39 then "The Tank" at 60 must not fire level 60
        group(a, "party2", "The Lowbie", "WARRIOR", 39)
        a.fire("UNIT_LEVEL", "party2")
        group(a, "party3", "The Tank", "WARRIOR", 60)
        a.fire("UNIT_LEVEL", "party3")
        a.advance(2)
        self.assertFalse(shown(a, "WarpathMugOffer"), "different player sharing first name must not fire 60")

    def test_version_gating_and_ttl_for_peers(self):
        g, a, b = two()
        a.run("ns.Mugs.Heard('Old Guildie', '3.9.0')")
        self.assertFalse(a.eval("ns.Mugs.HasWarpath('Old Guildie')"), "pre-3.10 client is not mug-capable")
        a.run("ns.Mugs.Heard('Fresh Guildie', '3.10.3-test5')")
        self.assertTrue(a.eval("ns.Mugs.HasWarpath('Fresh Guildie')"))
        # Downgrading / old version clears stale entry
        a.run("ns.Mugs.Heard('Fresh Guildie', '3.8.6')")
        self.assertFalse(a.eval("ns.Mugs.HasWarpath('Fresh Guildie')"))
        # Expired beyond 30-day TTL returns false
        a.run("ns.gdb.mugPeers.stalepeer = { t = time() - (31 * 86400), v = '3.10.2' }")
        self.assertFalse(a.eval("ns.Mugs.HasWarpath('Stale Peer')"))

    def test_migration_preserves_counts_retires_first_name_wp_and_causes_no_backlog_flood(self):
        g, a, b = two()
        since = len(g.log)
        a.run("""
            ns.db.mugs.v3 = nil
            ns.db.mugs.pairs = { rowena = { n = 'Rowena Ashby', g = 4, r = 2, c = 'DRUID', f = 100, l = 200 } }
            ns.db.mugs.wp = { the = time() }
            ns.db.mugs.lv = { rowena = 60 }
            ns.db.mugs.firsts['welc:sneedle'] = 100
            ns.db.mugs.firsts['do:fullset:green'] = nil
            ns.db.mugs.firsts['do:fullset:blue'] = nil
            ns.db.mugs.firsts['do:fullset:epic'] = nil
            ns.db.mugs.firsts.epic = nil
            ns.db.mugs.firsts['do:legend'] = nil
            GetInventoryItemQuality = function(_, slot) return slot == 16 and 5 or 4 end
            ns.Mugs.Reset()
            ns.Rebind()
        """)
        # Pair counts preserved under full key; old ambiguous wp["the"] retired
        self.assertEqual(a.eval("ns.db.mugs.pairs.rowenaashby.g"), 4)
        self.assertEqual(a.eval("ns.db.mugs.pairs.rowenaashby.r"), 2)
        self.assertEqual(a.eval("ns.db.mugs.lv.rowenaashby"), 60)
        self.assertFalse(a.eval("ns.Mugs.HasWarpath('The Daedra')"))
        # Already-equipped epics/legendary/fullset seeded quietly — zero flood on login or gear swap
        a.fire("PLAYER_EQUIPMENT_CHANGED", 16)
        a.advance(6)
        g.step(5)
        notes = [r[3] for r in g.sent(since, sender=ANN) if b"|M|n|" in r[3]]
        self.assertEqual(notes, [], "existing gear must not trigger any backlog notes after upgrade")
        # Reloading while already grouped with a level-60 ally does not fire join or level 60
        group(a, "party1", ROW, "DRUID", 60)
        a.run("ns.Mugs.Reset() ns.Rebind()")
        a.fire("UNIT_LEVEL", "party1")
        a.advance(3)
        self.assertFalse(shown(a, "WarpathMugOffer"), "existing groupmates at login must not fire join or lvl 60")

    def test_best_skips_non_warpath_and_new_run_resolves_short_party_name_for_whisper(self):
        g, a, b = two()
        a.advance(6)
        # Non-Warpath party member has higher mate time, yet Best picks Warpath companion Rowena
        a.run("""
            local key = ns.myFull or ns.myName
            ns.gdb.dgChars = { [key] = { dg = { [289] = { name = 'Scholomance', runs = 1, log = { {
                t = time(), deaths = 0, bosses = { 'Gandling' }, clear = true,
                party = { { name = 'NoAddon', class = 'WARRIOR' }, { name = 'Rowena', class = 'DRUID' } },
                drops = {},
            } } } }, mates = {} } }
        """)
        a.advance(8)
        self.assertIn("Good run with", offer_line(a) or "")
        since = len(g.log)
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        land(b)
        sent = [r for r in g.sent(since, sender=ANN, channel="WHISPER") if b"|M|r|" in r[3]]
        self.assertEqual(len(sent), 1)
        self.assertEqual(sent[0][2], ROW, "whisper target resolved to full name 'Rowena Ashby'")
        self.assertTrue(shown(b, "WarpathMugArrive"), "mug actually reaches the other player")

    def test_mug_off_stops_auto_notes_but_manual_toast_and_raise_back_still_deliver(self):
        g, a, b = two()
        a.run("ns.cfg.mugOn = false")
        self.assertEqual(a.eval("ns.Mugs.Tell('do:roll99', '', false)"), 0, "auto notes off when mugOn=false")
        since = len(g.log)
        a.run(f"SlashCmdList.WARPATHTOAST({lua_str(ROW)})")
        g.step(2)
        land(b)
        self.assertTrue(shown(b, "WarpathMugArrive"), "manual /toast still reaches target when mugOn=false")
        b.run("ns.cfg.mugOn = false")
        click(b, "WarpathMugArrive.back")
        g.step(2)
        land(a)
        self.assertTrue(shown(a, "WarpathMugArrive"), "Raise back still delivers when mugOn=false")

    def test_manual_toast_at_non_warpath_companion_only_plays_emote(self):
        g, a, b = two()
        group(a, "party2", "NoAddon Pal", "MAGE", 60)
        since = len(g.log)
        a.run("SlashCmdList.WARPATHTOAST('NoAddon Pal')")
        g.step(2)
        sent = [r for r in g.sent(since, sender=ANN, channel="WHISPER") if b"|M|r|" in r[3]]
        self.assertEqual(sent, [], "no dead whisper to non-Warpath companion")
        self.assertEqual(a.eval("ns.Mugs.Pairs()[ns.Mugs.Key('NoAddon Pal')]"), None, "no fake pair/log entry")
        self.assertEqual(a.eval("__H.emotes[#__H.emotes][1]"), "DRINK", "game emote still plays")

    def test_roster_unloaded_holds_guild_whisper_and_accepts_guild_channel(self):
        g, a, b = two()
        b.run("ns.Roster.loaded = false ns.Roster.set = {}")
        # GUILD channel note accepted immediately even before roster loads
        b.run(f"ns.Mugs.OnMessage('M|n|do:roll99||WARRIOR|0||', {lua_str(ANN)}, 'GUILD')")
        b.advance(1)
        self.assertTrue(shown(b, "WarpathMugOffer"), "GUILD note accepted before roster loads")
        # WHISPER from non-grouped guildmate held until roster loads, then delivered
        b.run("__H.grp = {} ns.Mugs.session.withYou = {}")
        b.run(f"ns.Mugs.OnMessage('M|r|1|0|toast||WARRIOR', {lua_str(ANN)}, 'WHISPER')")
        self.assertEqual(b.eval("ns.Mugs.CharTotal()"), 0, "held while roster unloaded")
        b.run("ns.Roster.Refresh()")
        land(b)
        self.assertEqual(b.eval("ns.Mugs.CharTotal()"), 1, "replayed once roster loads")
        self.assertTrue(shown(b, "WarpathMugArrive"))

    def test_ally_mug_from_ungreeted_alt_accepted_via_proof(self):
        g, (a, b) = net(ANN, ROW)
        pair(g, a, b)
        # Simulate Ann logging on an alt that Rowena hasn't received a greeting from yet
        b.run("""
            local p = ns.Allies.Find('Ann Lee')
            local proof = ns.Allies.Proof(p.key, 'Ann Alt')
            ns.Allies.OnMessage('1|W|' .. proof .. '|M|r|1|0|toast||MAGE', 'Ann Alt')
        """)
        land(b)
        self.assertTrue(shown(b, "WarpathMugArrive"), "proven ally alt mug is accepted without prior greeting")

    def test_party_presence_ping_discovers_non_guild_warpath_peer(self):
        g, (a, c) = net(ANN, CID)   # different guilds, not allies
        group(a, "party1", CID, "MAGE", 60)
        group(c, "party1", ANN, "WARRIOR", 60)
        self.assertFalse(a.eval(f"ns.Mugs.HasWarpath({lua_str(CID)})"))
        a.run("ns.Mugs.PingGroup(true)")
        g.step(5)
        self.assertTrue(c.eval(f"ns.Mugs.HasWarpath({lua_str(ANN)})"), "receiver discovers sender from M|p")
        self.assertTrue(a.eval(f"ns.Mugs.HasWarpath({lua_str(CID)})"), "sender discovers receiver from M|P reply")

    def test_level_up_inside_instance_still_sends(self):
        g, a, b = two()
        a.run("ns.S.inInstance = true")
        since = len(g.log)
        a.fire("PLAYER_LEVEL_UP", 60)
        g.step(3)
        sent = [r for r in g.sent(since, sender=ANN) if b"|M|n|lvl|60|" in r[3]]
        self.assertTrue(sent, "level-up inside an instance is no longer dropped")
        self.assertTrue(shown(b, "WarpathMugOffer"))

    def test_loot_skips_greed_and_non_equippable_and_fill_handles_percent(self):
        g, a, b = two()
        a.advance(6)
        a.run(FOREVER)
        a.run("""
            __H.items = { [9001] = { class = 7, sub = 0, loc = '' }, [9002] = { class = 4, sub = 1, loc = 'INVTYPE_HEAD' } }
            local key = ns.myFull or ns.myName
            ns.gdb.dgChars = { [key] = { dg = { [289] = { name = 'Scholomance', runs = 1, log = { {
                t = time(), deaths = 0, bosses = { 'Gandling' }, clear = true,
                party = {},
                drops = {
                    { item = '|Hitem:9001|h[Omenfur Pelt]|h', q = 4, winner = 'Rowena Ashby', wclass = 'DRUID', wkind = 'need' },
                    { item = '|Hitem:9002|h[Epic Helm]|h', q = 4, winner = 'Rowena Ashby', wclass = 'DRUID', wkind = 'greed' },
                },
            } } } }, mates = {} } }
        """)
        a.advance(8)
        self.assertEqual(counts(a, "loot").get("fired", 0), 0, "crafting mats and Greed epics do not fire loot")
        # Percent sign in incoming detail must not throw a Lua gsub error
        _, o, w = a.eval("{ ns.Mugs.Words('loot', '100% Pure Blade', 'Rowena') }").values()
        self.assertEqual(o, "Rowena won 100% Pure Blade")
        self.assertEqual(w, "for winning 100% Pure Blade")

    def test_flush_arrive_multi_batch_and_mid_flight_merge_do_not_clobber(self):
        g, a, b = two()
        # Queue 3 distinct reasons during combat, then flush all 3 in one frame
        a.run("__H.combat = true")
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|DRUID', {lua_str(ROW)}, 'WHISPER')")
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|duel||DRUID', {lua_str(ROW)}, 'WHISPER')")
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|toast||DRUID', {lua_str(ROW)}, 'WHISPER')")
        a.run("__H.combat = false")
        a.fire("PLAYER_REGEN_ENABLED")
        a.advance(2.0)
        # First batch is in Fly() (state == 'flying'); batches 2 and 3 MUST be queued, not overwritten!
        self.assertEqual(a.eval("WarpathMugArrive.state"), "flying")
        self.assertEqual(a.eval("WarpathMugArrive.kind"), "lvl")
        self.assertEqual(a.eval("#ns.Gesture.arriveQueue"), 2, "distinct batches queued cleanly while first is flying")
        # Same-reason mug arriving mid-flight merges into the flying card cleanly
        a.run("ns.Gesture.Arrive({ name = 'Cid Roe', class = 'MAGE' }, 'for reaching 40', false, 2, 'lvl', '40')")
        self.assertEqual(a.eval("#WarpathMugArrive.senders"), 2)
        self.assertEqual(a.eval("WarpathMugArrive.tier"), 2)
        land(a)
        self.assertEqual(a.eval("WarpathMugArrive.state"), "shown")
        self.assertEqual(a.eval("WarpathMugArrive.back:GetText()"), "Raise back (2)")
        self.assertEqual(a.eval("WarpathMugArrive.qBadge:GetText()"), "+2 more")

    def test_offer_double_click_only_raises_or_declines_once(self):
        g, a, b = two()
        moment(a, "duel")
        a.advance(2)
        since = len(g.log)
        click(a, "WarpathMugOffer.raise")
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        sent = [r for r in g.sent(since, sender=ANN, channel="WHISPER") if b"|M|r|" in r[3]]
        self.assertEqual(len(sent), 1, "double-clicking Raise only sends once")
        self.assertEqual(counts(a, "duel")["raised"], 1)


class Audit(unittest.TestCase):
    """The mug audit (Dec 21): each of these failed on 3.10.4."""
    EMOTE = "Rowena raises a drink to you. Cheers!"

    def got(self, w):
        return w.eval("ns.Mugs.CharTotal()")

    # -- one mug, counted once -------------------------------------------
    def both_raise(self, emote_first):
        g, a, b = two()
        a.run(f"ns.Gesture.Raise({{ name = {lua_str(ROW)}, class = 'DRUID' }}, nil, false, 1, 'run', 'Scholomance')")
        g.step(2)
        b.run("ns.Mugs.session.inMoment = {}")
        # Rowena was offered the same run and raises too, before seeing yours
        if emote_first:
            a.fire("CHAT_MSG_TEXT_EMOTE", self.EMOTE, "Rowena-Forever")
        b.run(f"ns.Gesture.Raise({{ name = {lua_str(ANN)}, class = 'WARRIOR' }}, nil, false, 1, 'run', 'Scholomance')")
        g.step(1)
        if not emote_first:
            a.fire("CHAT_MSG_TEXT_EMOTE", self.EMOTE, "Rowena-Forever")
        g.step(4)
        return a

    def test_you_both_raise_and_the_emote_comes_first(self):
        a = self.both_raise(True)
        self.assertEqual(self.got(a), 1, "one mug was raised to you, one is counted")
        self.assertEqual(counts(a, "run")["got"], 1, "and it keeps its reason")

    def test_you_both_raise_and_the_whisper_comes_first(self):
        a = self.both_raise(False)
        self.assertEqual(self.got(a), 1)
        self.assertEqual(counts(a, "run")["got"], 1)

    # -- mugs that came in a fight -----------------------------------------
    def fight(self):
        g, a, b = two()
        a.run("__H.combat = true")
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|DRUID', {lua_str(ROW)}, 'WHISPER')")
        self.assertEqual(a.eval("ns.Mugs.QueuedCount()"), 1)
        return a

    def test_a_mug_from_a_long_fight_still_counts(self):
        a = self.fight()
        a.advance(700)
        self.assertEqual(a.eval("ns.Mugs.QueuedCount()"), 0)
        self.assertEqual(self.got(a), 1, "too old to show, still yours")

    def test_mugs_past_the_cap_still_count(self):
        a = self.fight()
        for lv in range(41, 53):
            a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|{lv}|DRUID', {lua_str(ROW)}, 'WHISPER')")
        a.run("__H.combat = false")
        a.fire("PLAYER_REGEN_ENABLED")
        a.advance(2)
        self.assertEqual(self.got(a), 13)

    def test_a_logout_mid_fight_keeps_the_mug(self):
        a = self.fight()
        a.fire("PLAYER_LOGOUT")
        self.assertEqual(self.got(a), 1)

    def test_a_mug_that_lands_as_the_fight_ends_isnt_stuck(self):
        g, a, b = two()
        a.fire("PLAYER_REGEN_ENABLED")
        a.run("__H.combat = true")   # UnitAffectingCombat trails the event
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|DRUID', {lua_str(ROW)}, 'WHISPER')")
        a.run("__H.combat = false")
        a.advance(5)
        self.assertEqual(a.eval("ns.Mugs.QueuedCount()"), 0, "shown without waiting for another fight")
        self.assertEqual(self.got(a), 1)

    def test_the_next_card_waits_for_the_fight(self):
        g, a, b = two()
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|DRUID', {lua_str(ROW)}, 'WHISPER')")
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|duel||DRUID', {lua_str(ROW)}, 'WHISPER')")
        land(a)
        self.assertEqual(a.eval("#ns.Gesture.arriveQueue"), 1)
        a.run("__H.combat = true __H.lockdown = true")
        drive(a, "WarpathMugArrive", 40, dt=0.25)
        self.assertEqual(a.eval("#ns.Gesture.arriveQueue"), 1, "nothing flies in mid-fight")
        self.assertEqual(a.eval("WarpathMugArrive.state"), "idle")
        a.run("__H.combat = false __H.lockdown = false")
        a.fire("PLAYER_REGEN_ENABLED")
        a.advance(3)
        self.assertEqual(a.eval("#ns.Gesture.arriveQueue"), 0)
        self.assertEqual(a.eval("WarpathMugArrive.kind"), "duel")

    # -- the interface hidden (Alt-Z, a cutscene): the client runs OnHide on
    #    every visible child, though each still says it's shown
    def ui_hidden(self, w, frame):
        w.run(f"local f = {frame} local fn = f:GetScript('OnHide') if fn then fn(f) end")

    def test_hiding_the_interface_mid_flight_doesnt_jam_mugs(self):
        g, a, b = two()
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|DRUID', {lua_str(ROW)}, 'WHISPER')")
        drive(a, "WarpathMugFly", 0.1)
        self.ui_hidden(a, "WarpathMugFly")
        drive(a, "WarpathMugFly", 3)
        self.assertEqual(a.eval("WarpathMugArrive.state"), "shown", "the card still comes")
        self.assertFalse(shown(a, "WarpathMugFly"), "and no mug hangs in the air")

    def test_hiding_the_interface_doesnt_freeze_the_card(self):
        g, a, b = two()
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|DRUID', {lua_str(ROW)}, 'WHISPER')")
        land(a)
        self.ui_hidden(a, "WarpathMugArrive")
        drive(a, "WarpathMugArrive", 40, dt=0.25)
        self.assertFalse(shown(a, "WarpathMugArrive"), "its countdown goes on once you're back")

    def test_a_stutter_doesnt_jam_mugs(self):
        g, a, b = two()
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|lvl|40|DRUID', {lua_str(ROW)}, 'WHISPER')")
        drive(a, "WarpathMugFly", 0.1)
        drive(a, "WarpathMugFly", 3, dt=0.9)   # one slow frame, right over the clink
        self.assertEqual(a.eval("WarpathMugArrive.state"), "shown")

    # -- the cards -----------------------------------------------------------
    def test_the_countdown_waits_while_you_reach_for_the_button(self):
        g, a, b = two()
        moment(a, "duel")
        a.advance(2)
        a.run("local f = WarpathMugOffer f:GetScript('OnEnter')(f) f:GetScript('OnLeave')(f) f.raise:GetScript('OnEnter')(f.raise)")
        drive(a, "WarpathMugOffer", 40, dt=0.25)
        self.assertTrue(shown(a, "WarpathMugOffer"), "over the button is still over the card")

    def test_the_campaign_line_follows_the_campaign(self):
        g, a, b = two()
        a.run(f"ns.Gesture.Keep({{ name = {lua_str(ROW)}, class = 'DRUID' }})")
        a.run("ns.db.campaign = { start = time() } __H.tip = {} GameTooltip.AddLine = function(_, t) __H.tip[#__H.tip + 1] = t end "
              "ns.Gesture.CounterTip(ns.Gesture.pip)")
        tip = [a.H.tip[i] for i in range(1, len(a.H.tip) + 1)]
        self.assertFalse([t for t in tip if "This campaign" in t], "a new campaign has none yet")

    # -- who gets asked, and who is heard ---------------------------------
    def test_a_ding_isnt_swallowed_by_the_first_sight_of_them(self):
        g, a, b = two()
        a.run("ns.db.mugs.lv = {} ns.Mugs.session.lv = {} __H.grp.party1.level = 35")
        a.fire("UNIT_LEVEL", "party1")   # they joined after your login: first seen as they ding
        b.fire("PLAYER_LEVEL_UP", 35)
        g.step(3)
        self.assertIn("reached 35", offer_line(a) or "")

    def test_a_mug_from_a_groupmate_who_just_left(self):
        g, a, b = two(guilds={ANN: "Red", ROW: "Blue"})
        b.advance(3)
        a.run("__H.grp = {}")
        b.run("__H.grp = {}")
        b.fire("GROUP_ROSTER_UPDATE")
        a.run(f"ns.Mugs.Send({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'run', 'Scholomance', false, 1)")
        g.step(3)
        self.assertEqual(self.got(b), 1, "the run's offer comes as the group breaks up")

    def test_a_reunion_with_someone_not_heard_from_in_months(self):
        g, a, b = two(guilds={ANN: "Red", ROW: "Blue"})
        k = a.eval(f"ns.Mugs.Key({lua_str(ROW)})")
        a.run(f"""ns.Mugs.Reset() ns.gdb.mugPeers = {{}} __H.grp = {{}} __H.fired = {{}}
            local M = ns.Mugs local old = M.Joined
            M.Joined = function(p, mate) __H.fired[#__H.fired + 1] = M.HasWarpath(p.name) return old(p, mate) end""")
        a.advance(2)
        a.run(f"__H.grp.party1 = {{ first = 'Rowena', last = 'Ashby', class = 'DRUID', level = 30 }}")
        a.advance(3)                        # not known to run Warpath yet
        a.run(f"ns.Mugs.Heard({lua_str(ROW)}, '3.10.4')")   # their answer to the ping
        a.advance(3)
        self.assertTrue(a.eval("__H.fired[#__H.fired]"), "looked at again once their Warpath answers")

    def test_a_resurrect_after_you_released(self):
        g, a, b = two()
        a.run("__H.ghost = true UnitIsGhost = function() return __H.ghost end")
        a.fire("RESURRECT_REQUEST", "Rowena")
        a.run("__H.ghost = false")
        a.fire("PLAYER_UNGHOST")
        a.advance(2)
        self.assertEqual(counts(a, "rez").get("offered"), 1)

    def test_a_raid_ends_with_a_friend_in_another_subgroup(self):
        g, a, b = two()
        a.advance(6)
        a.run("""__H.grp.raid7 = __H.grp.party1 __H.grp.party1 = nil IsInRaid = function() return true end
            GetNumGroupMembers = function() return 10 end
            local key = ns.myFull or ns.myName
            ns.gdb.dgChars = ns.gdb.dgChars or {}
            local R = ns.gdb.dgChars[key] or { dg = {}, mates = {} }
            ns.gdb.dgChars[key] = R
            R.dg = R.dg or {}
            R.dg[249] = { name = "Onyxia's Lair", runs = 1, log = { { t = time(), deaths = 1, bosses = { "Onyxia" }, clear = true,
                party = { { name = "Bob", full = "Bob Stranger", class = "MAGE" } } } } }""")
        a.advance(8)
        self.assertIn("Good run with", offer_line(a) or "")

    def test_a_raid_isnt_read_over_and_over_each_second(self):
        g, a, b = two()
        a.run("""__H.grp = {} for i = 1, 40 do __H.grp["raid" .. i] = { first = "Name" .. i, last = "Last" .. i, class = "MAGE", level = 60 } end
            IsInRaid = function() return true end GetNumGroupMembers = function() return 40 end
            __H.reads = 0 local un = UnitName UnitName = function(u) __H.reads = __H.reads + 1 return un(u) end""")
        a.advance(3)
        a.run("__H.reads = 0")
        a.advance(10)
        self.assertLess(a.eval("__H.reads") / 10, 400, "names read a second in a 40-player raid")

    def test_a_companion_you_have_mugs_with_is_never_pruned(self):
        g, a, b = two()
        a.run(f"""ns.Mugs.Record({{ name = {lua_str(ROW)}, class = 'DRUID' }}, 'duel', 'got')
            ns.db.mugs.pairs[ns.Mugs.Key({lua_str(ROW)})].l = 1
            for i = 1, 220 do ns.Mugs.Pair("Name" .. i .. " Last", "MAGE", true).l = time() end""")
        self.assertEqual(self.got(a), 1, "the count never goes down")

    def test_a_big_note_finds_room_in_a_full_outbox(self):
        g, a, b = two()
        a.run("ns.S.inInstance = true for i = 1, 30 do ns.Mugs.Tell('do:queue', '~' .. 60 + i) end ns.Mugs.Tell('do:legend', '') ns.Mugs.Tell('do:outbid', '')")
        self.assertEqual(a.eval("#ns.db.mugs.out"), a.eval("ns.Mugs.OUTBOX"))
        self.assertTrue(a.eval("(function() for _, o in ipairs(ns.db.mugs.out) do if o.k == 'do:legend' then return true end end return false end)()"))


def rows(w):
    """The list on the offer card: (who, words, raised) a row, top first."""
    out = []
    n = w.eval("WarpathMugOffer and WarpathMugOffer:IsShown() and WarpathMugOffer.view:IsShown() and #WarpathMugOffer.rows or 0")
    for i in range(1, int(n) + 1):
        b = f"WarpathMugOffer.pool[{i}]"
        name = w.eval(f"(({b}.name:GetText()):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''))")
        out.append((name, w.eval(f"{b}.what:GetText()"), bool(w.eval(f"{b}.row.done or false"))))
    return out


class Waiting(unittest.TestCase):
    """3.10.5 (Joe, Dec 21): several offers at once, and what can't be offered
    now waits. Same moment: one card, one button. Different ones: a list, the
    big ones on top, with a scroll bar when it's long."""

    def setUp(self):
        self.g, self.a, self.b = two()
        self.a.run(f"ns.Mugs.Heard({lua_str(CID)}) ns.Mugs.Heard('Dora Finch') ns.Mugs.Heard('Eli Marsh')")
        for u, n, c in (("party2", CID, "MAGE"), ("party3", "Dora Finch", "PRIEST"), ("party4", "Eli Marsh", "ROGUE")):
            group(self.a, u, n, c)

    def raised(self):
        return [r[3].split(b"|M|r|")[1] for r in self.g.sent(sender=ANN) if b"|M|r|" in r[3]]

    def test_a_fight_only_holds_it_back(self):
        a = self.a
        a.run("__H.combat = true")
        moment(a, "do:roll99")
        a.advance(30)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        a.run("__H.combat = false")
        a.advance(3)
        self.assertIn("rolled 99 and still lost", offer_line(a))
        self.assertEqual(a.eval("#ns.db.mugs.wait"), 0)

    def test_small_moments_do_not_wait(self):
        a = self.a
        a.run("__H.combat = true")
        for kind, detail in (("do:dgclear", "Gnomeregan"), ("do:bgfirst", "Arathi Basin"), ("lvl", "33"), ("do:late", ""), ("first", "city~Orgrimmar")):
            moment(a, kind, detail=detail)
            a.advance(1)
        self.assertEqual(a.eval("#ns.db.mugs.wait"), 0)

    def test_it_is_forgotten_after_its_time(self):
        a = self.a
        a.run("__H.combat = true")
        moment(a, "do:roll99")
        moment(a, "do:legend", name=CID, cls="MAGE")
        a.advance(1900)
        a.run("__H.combat = false")
        a.advance(3)
        self.assertIn("got a legendary", offer_line(a))
        self.assertEqual(rows(a), [], "the joke was half an hour old; the legendary keeps for two")

    def test_one_moment_shared_is_one_card_with_one_button(self):
        a = self.a
        for n, c in ((ROW, "DRUID"), (CID, "MAGE"), ("Dora Finch", "PRIEST")):
            moment(a, "run", name=n, cls=c, detail="Gnomeregan")
        a.advance(2)
        line = a.eval("(WarpathMugOffer.line:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''))")
        self.assertEqual(line, "Good run with Rowena, Cid and Dora")
        self.assertEqual(rows(a), [])
        self.assertEqual(a.eval("WarpathMugOffer.raise:GetText()"), "Raise to all 3")
        click(a, "WarpathMugOffer.raise")
        self.g.step(3)
        self.assertEqual(len(self.raised()), 3)
        self.assertEqual(a.eval("#__H.emotes"), 1, "one toast for the round")
        self.assertEqual(counts(a, "run")["raised"], 3)

    def test_the_words_fit_several_people(self):
        a = self.a
        moment(a, "do:revered", detail="Thunder Bluff")
        moment(a, "do:revered", name=CID, cls="MAGE", detail="Thunder Bluff")
        a.advance(2)
        self.assertIn("|r are Revered with Thunder Bluff", offer_line(a))
        self.assertEqual(a.eval("WarpathMugOffer.raise:GetText()"), "Raise to both")

    def test_different_moments_are_a_list_with_the_big_ones_on_top(self):
        a = self.a
        moment(a, "do:roll99")
        moment(a, "run", name="Dora Finch", cls="PRIEST", detail="Gnomeregan")
        moment(a, "run", name="Eli Marsh", cls="ROGUE", detail="Gnomeregan")
        moment(a, "do:raidclear", name=CID, cls="MAGE", detail="Hyjal Summit")
        a.advance(2)
        self.assertEqual(rows(a), [("Cid", "cleared Hyjal Summit", False), ("Dora and Eli", "Good run", False),
            ("Rowena", "rolled 99 and still lost", False)])
        self.assertEqual(a.eval("WarpathMugOffer.head:GetText()"), "4 mugs to raise")
        self.assertEqual(a.eval("WarpathMugOffer.raise:GetText()"), "Raise all 4")
        click(a, "WarpathMugOffer.pool[1].raise")
        self.assertTrue(shown(a, "WarpathMugOffer"), "the others are still there")
        self.assertEqual(rows(a)[0], ("Cid", "cleared Hyjal Summit", True))
        self.assertEqual(a.eval("WarpathMugOffer.raise:GetText()"), "Raise all 3")
        click(a, "WarpathMugOffer.pool[1].raise")   # a second press does nothing
        click(a, "WarpathMugOffer.raise")
        self.g.step(5)
        self.assertEqual(sorted(x.split(b"|")[2] for x in self.raised()), [b"do:raidclear", b"do:roll99", b"run", b"run"])
        self.assertEqual(a.eval("ns.Mugs.Counts('do:raidclear').raised"), 1)

    def test_not_now_to_a_list_does_not_mute(self):
        a = self.a
        for _ in range(3):
            moment(a, "do:roll99")
            moment(a, "do:roll99", name=CID, cls="MAGE")
            moment(a, "do:dry", name="Dora Finch", cls="PRIEST")
            a.advance(2)
            click(a, "WarpathMugOffer.no")
            close_offer(a)
            a.advance(200)
        self.assertEqual(counts(a, "do:roll99")["declined"], 6)
        self.assertFalse(a.eval("ns.Mugs.session.muted['do:roll99'] or false"))

    def test_a_new_moment_joins_the_card_that_is_up(self):
        a = self.a
        moment(a, "do:roll99")
        a.advance(2)
        self.assertEqual(rows(a), [])
        drive(a, "WarpathMugOffer", 10)
        moment(a, "do:legend", name=CID, cls="MAGE")
        a.advance(1)
        self.assertEqual([r[0] for r in rows(a)], ["Cid", "Rowena"])
        self.assertEqual(a.eval("WarpathMugOffer.left"), a.eval("WarpathMugOffer.maxLeft"), "its time starts again")

    def test_a_long_list_scrolls(self):
        a = self.a
        for i in range(12):
            a.run(f"ns.Mugs.Heard('Num{i} Last')")
            group(a, f"raid{i}", f"Num{i} Last", "MAGE")
        a.run("IsInRaid = function() return true end GetNumGroupMembers = function() return 13 end __H.grp.raid13 = __H.grp.raid0")
        for i in range(1, 12):
            moment(a, "do:corpse", name=f"Num{i} Last", cls="MAGE", detail=f"~{i + 5}")
        a.advance(2)
        self.assertEqual(len(rows(a)), 11)
        self.assertTrue(a.eval("WarpathMugOffer.thumb:IsShown()"))
        self.assertLess(a.eval("WarpathMugOffer:GetHeight()"), 230)
        off = "WarpathMugOffer.off"
        a.run("for i = 1, 50 do WarpathMugOffer:GetScript('OnMouseWheel')(WarpathMugOffer, -1) end")
        self.assertEqual(a.eval(off), a.eval("WarpathMugOffer.maxOff"))
        a.run("for i = 1, 50 do WarpathMugOffer:GetScript('OnMouseWheel')(WarpathMugOffer, 1) end")
        self.assertEqual(a.eval(off), 0)

    def test_a_full_list_drops_a_joke_before_a_big_one(self):
        a = self.a
        a.run("__H.combat = true")
        moment(a, "do:legend")
        a.advance(1)
        for i in range(35):
            moment(a, "do:corpse", detail=f"~{i + 5}")
        a.advance(1)
        self.assertEqual(a.eval("#ns.db.mugs.wait"), a.eval("ns.Mugs.LIST_MAX"))
        self.assertEqual(a.eval("ns.db.mugs.wait[1].k"), "do:legend")

    def test_it_lasts_through_a_reload(self):
        a = self.a
        a.run("__H.combat = true")
        moment(a, "do:legend", detail="")
        a.advance(1)
        a.run("ns.Mugs.Reset() ns.Rebind() __H.combat = false")   # what's in memory goes; db.mugs stays
        a.advance(8)
        self.assertIn("got a legendary", offer_line(a) or "")

    def test_someone_who_logged_off_waits_too(self):
        a = self.a
        a.run("__H.grp = {} __H.combat = true")
        moment(a, "do:legend")
        a.advance(1)
        a.run(f"__H.combat = false ns.Roster.online[ns.Roster.Key({lua_str(ROW)})] = false __on = ns.Roster.Online ns.Roster.Online = function() return false end")
        a.advance(5)
        self.assertFalse(shown(a, "WarpathMugOffer"), "a mug can't reach them")
        a.run("ns.Roster.Online = function() return true end")
        a.advance(3)
        self.assertTrue(shown(a, "WarpathMugOffer"))

    def test_your_big_one_is_kept_until_someone_is_there(self):
        g, a = self.g, self.a
        a.run("__peers = ns.Mugs.HasWarpath ns.Mugs.HasWarpath = function() return false end")
        a.run("ns.Mugs.Did('legend') ns.Mugs.Did('roll99')")
        g.step(3)
        self.assertEqual(len(told(g, "legend")), 0)
        self.assertEqual(a.eval("#ns.db.mugs.out"), 1, "the joke isn't kept")
        a.run("ns.Mugs.HasWarpath = __peers")
        a.advance(12)
        g.step(3)
        self.assertEqual(len(told(g, "legend")), 1)
        self.assertEqual(a.eval("#ns.db.mugs.out"), 0)

    def test_a_raids_first_full_clear_is_a_keg(self):
        g, a = self.g, self.a
        a.run("""__R = { { "Onyxia's Lair", 1, 1, 249 }, { 'Hyjal Summit', 13, 12, 2981 } }
            GetNumSavedInstances = function() return #__R end
            GetSavedInstanceInfo = function(i) local r = __R[i] return r[1], 1, 0, 9, false, false, 0, true, 20, '20 Player', r[2], r[3], true, r[4] end
            IsInInstance = function() return true, 'raid' end""")
        a.fire("UPDATE_INSTANCE_INFO")
        a.advance(6)
        g.step(3)
        self.assertEqual(len(told(g, "raidclear")), 0, "last month's Onyxia is old news")
        self.assertEqual(len(told(g, "raid")), 0, "walking in isn't the moment any more")
        a.run("__R[2][3] = 13")
        a.fire("UPDATE_INSTANCE_INFO")
        a.fire("UPDATE_INSTANCE_INFO")
        g.step(3)
        self.assertEqual(len(told(g, "raidclear")), 1)
        self.assertIn(b"Hyjal Summit", next(iter(told(g, "raidclear"))))
        self.assertEqual(a.eval("(ns.Mugs.Words('do:raidclear', 'Hyjal Summit', 'Cid'))"), 3)

    def test_a_raid_boss_down_asks_for_the_saved_raids(self):
        a = self.a
        a.run("__asked = 0 RequestRaidInfo = function() __asked = __asked + 1 end IsInInstance = function() return true, 'raid' end")
        a.fire("ENCOUNTER_END", 1, "Archimonde", 9, 20, 0)
        a.advance(25)
        self.assertEqual(a.eval("__asked"), 0, "a wipe")
        a.fire("ENCOUNTER_END", 1, "Archimonde", 9, 20, 1)
        a.advance(25)
        self.assertEqual(a.eval("__asked"), 2)

    def test_a_keg_opens_a_card_right_away(self):
        """Joe, Dec 22: a level 60 doesn't sit out the 3 minutes."""
        a = self.a
        moment(a, "do:roll99")
        a.advance(2)
        click(a, "WarpathMugOffer.no")
        close_offer(a)
        moment(a, "do:revered", detail="Thunder Bluff")   # one mug: waits out the 3 minutes
        a.advance(3)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        moment(a, "mile", name=CID, cls="MAGE", detail="60")
        a.advance(2)
        self.assertEqual([r[0] for r in rows(a)], ["Cid", "Rowena"], "and what waits comes with it")

    def test_a_keg_from_a_fight_comes_right_after_it(self):
        a = self.a
        moment(a, "do:roll99")
        a.advance(2)
        click(a, "WarpathMugOffer.no")
        close_offer(a)
        a.run("__H.combat = true")
        moment(a, "mile", name=CID, cls="MAGE", detail="60")
        a.advance(5)
        self.assertFalse(shown(a, "WarpathMugOffer"), "never in a fight")
        a.run("__H.combat = false")
        a.advance(2)
        self.assertTrue(shown(a, "WarpathMugOffer"))

    def test_a_round_leaves_nobody_out(self):
        a = self.a
        moment(a, "do:roll99")            # Rowena was offered one a moment ago
        a.advance(2)
        click(a, "WarpathMugOffer.no")
        close_offer(a)
        for n, c in ((ROW, "DRUID"), (CID, "MAGE")):
            moment(a, "run", name=n, cls=c, detail="Gnomeregan")
        a.advance(200)
        self.assertEqual(a.eval("WarpathMugOffer.raise:GetText()"), "Raise to both")

    def test_a_card_that_ran_out_in_a_fight_comes_back(self):
        a = self.a
        moment(a, "do:legend")
        a.advance(2)
        a.run("__H.combat = true")
        drive(a, "WarpathMugOffer", 40)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        a.run("__H.combat = false")
        a.advance(200)
        self.assertIn("got a legendary", offer_line(a) or "")
        drive(a, "WarpathMugOffer", 40)                # out of a fight it's your answer
        a.advance(200)
        self.assertFalse(shown(a, "WarpathMugOffer"))

    def test_a_card_up_at_a_reload_comes_back(self):
        a = self.a
        moment(a, "do:legend")
        moment(a, "do:roll99", name=CID, cls="MAGE")
        a.advance(2)
        click(a, "WarpathMugOffer.pool[1].raise")
        a.fire("PLAYER_LOGOUT")
        self.assertEqual(a.eval("#ns.db.mugs.wait"), 1, "only the one not raised")
        self.assertEqual(a.eval("ns.db.mugs.wait[1].k"), "do:roll99")

    def test_a_welcome_joins_the_card_that_is_up(self):
        a = self.a
        moment(a, "do:legend")
        a.advance(2)
        a.run("WarpathMugOffer.hovered = true")
        a.advance(200)                    # read for longer than the gap
        moment(a, "do:welcome", name=CID, cls="MAGE", detail="Cid Roe")
        a.advance(3)
        self.assertEqual(sorted(r[0] for r in rows(a)), ["Cid", "Rowena"])

    def test_a_welcome_with_the_hud_hidden_is_not_lost(self):
        a = self.a
        a.run("__om = ns.Gesture.OfferMany ns.Gesture.OfferMany = function() return false end")
        moment(a, "do:welcome", name=CID, cls="MAGE", detail="Cid Roe")
        a.advance(3)
        a.run("ns.Gesture.OfferMany = __om")
        a.advance(3)
        self.assertTrue(shown(a, "WarpathMugOffer"))

    def test_miles_walked_dead(self):
        g, a = self.g, self.a
        a.run("ns.db.ghostYards = 40 * 1760")
        a.advance(6)
        a.run("ns.db.ghostYards = 51 * 1760")
        a.advance(6)
        g.step(3)
        sent = {r[3] for r in g.sent(sender=ANN) if b"|M|n|rung:gmiles|50|" in r[3]}
        self.assertEqual(len(sent), 1)
        r = a.eval("{ ns.Mugs.Words('rung:gmiles', '50', 'Cid') }")
        self.assertEqual((r[1], r[2]), (2, "Cid has walked 50 miles dead"))

    def test_the_big_ones_are_big(self):
        a = self.a
        for kind, detail, tier in (("mile", "60", 3), ("mile", "40", 2), ("mile", "10", 1), ("do:fastmount", "", 3), ("do:ghost", "", 2),
                                   ("do:town", "", 2), ("do:air", "A whole day", 2), ("first", "epic", 2), ("do:roll1", "", 1)):
            self.assertEqual(a.eval(f"(ns.Mugs.Words({lua_str(kind)}, {lua_str(detail)}, 'Cid'))"), tier, kind)

    def test_a_new_guildmate_is_welcomed_once_their_warpath_speaks(self):
        a = self.a
        moment(a, "guild", name="Fay Holt", cls="")
        a.advance(3)
        self.assertFalse(shown(a, "WarpathMugOffer"))
        a.run("ns.Mugs.Heard('Fay Holt', '3.10.5')")
        a.advance(2)
        self.assertIn("Welcome to the guild", offer_line(a) or "")


class OneRound(unittest.TestCase):
    """3.10.6 (Joe, Dec 28: "it seems weird that he can raise back again and I
    can cheers... again"): a moment you both share is one mug each way."""

    def setUp(self):
        self.g, self.a, self.b = two()

    def both(self, kind="join", detail="", kind_b=None):
        moment(self.a, kind, detail=detail)
        moment(self.b, kind_b or kind, name=ANN, cls="WARRIOR", detail=detail)
        self.g.step(1)
        self.assertTrue(shown(self.a, "WarpathMugOffer") and shown(self.b, "WarpathMugOffer"))

    def open(self, w):
        return bool(w.eval("ns.Gesture.OfferOpen() ~= nil"))

    def got(self, w):
        return w.eval("(function() local t = 0 for _, p in pairs(ns.db.mugs.pairs) do t = t + (p.r or 0) end return t end)()")

    def arrival(self, w):
        """Let what flew in land: is it a Cheers, or does it offer Raise back?"""
        for _ in range(4):
            drive(w, "WarpathMugFly", 1)
        if not shown(w, "WarpathMugArrive"):
            return None
        return "cheers" if w.eval("WarpathMugArrive.isBack or false") else "raise back"

    def test_a_raise_answers_the_others_offer(self):
        g, a, b = self.g, self.a, self.b
        self.both()
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        self.assertFalse(self.open(b), "their mug is here: yours is the answer to it")
        self.assertEqual(self.arrival(b), "raise back")
        click(b, "WarpathMugArrive.back")
        g.step(2)
        self.assertEqual(self.arrival(a), "cheers")
        self.assertEqual((self.got(a), self.got(b)), (1, 1))

    def test_both_pressing_raise_is_a_cheers_for_both(self):
        g, a, b = self.g, self.a, self.b
        self.both()
        click(a, "WarpathMugOffer.raise")
        click(b, "WarpathMugOffer.raise")
        g.step(2)
        self.assertEqual((self.arrival(a), self.arrival(b)), ("cheers", "cheers"))
        self.assertEqual((self.got(a), self.got(b)), (1, 1))

    def test_two_words_for_one_meeting(self):
        g, a, b = self.g, self.a, self.b
        self.both("join", kind_b="reunion")
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        self.assertFalse(self.open(b))

    def test_an_offer_that_comes_after_the_mug_is_not_made(self):
        g, a, b = self.g, self.a, self.b
        moment(a, "run", detail="Gnomeregan~no deaths")
        a.advance(1)
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        moment(b, "run", name=ANN, cls="WARRIOR", detail="Gnomeregan")   # b's run closes later
        b.advance(2)
        self.assertFalse(self.open(b))
        b.advance(200)
        moment(b, "run", name=ANN, cls="WARRIOR", detail="Uldaman")
        b.advance(2)
        self.assertTrue(self.open(b), "another dungeon is another round")

    def test_an_offer_waiting_out_a_fight_goes_too(self):
        g, a, b = self.g, self.a, self.b
        b.run("__H.combat = true")
        moment(b, "run", name=ANN, cls="WARRIOR", detail="Gnomeregan")
        moment(a, "run", detail="Gnomeregan")
        g.step(1)
        self.assertEqual(b.eval("#ns.db.mugs.wait"), 1)
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        self.assertEqual(b.eval("#ns.db.mugs.wait"), 0)

    def test_in_a_group_only_the_one_who_raised_leaves_the_card(self):
        g, a, b = self.g, self.a, self.b
        b.run(f"ns.Mugs.Heard({lua_str(CID)}) ns.Mugs.Heard('Dora Finch')")
        group(b, "party2", CID, "MAGE")
        group(b, "party3", "Dora Finch", "PRIEST")
        for n, c in ((ANN, "WARRIOR"), (CID, "MAGE"), ("Dora Finch", "PRIEST")):
            moment(b, "run", name=n, cls=c, detail="Gnomeregan")
        moment(a, "run", detail="Gnomeregan")
        g.step(1)
        self.assertEqual(b.eval("WarpathMugOffer.raise:GetText()"), "Raise to all 3")
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        self.assertEqual(b.eval("WarpathMugOffer.raise:GetText()"), "Raise to both")
        self.assertNotIn("Ann", offer_line(b))

    def test_an_older_friend_who_raises_after_the_cheers(self):
        """3.10.5 keeps its own offer: their second mug counts, and asks nothing."""
        g, a, b = self.g, self.a, self.b
        self.both()
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        self.arrival(b)
        click(b, "WarpathMugArrive.back")
        g.step(2)
        self.assertEqual(self.arrival(a), "cheers")
        a.run("WarpathMugArrive:Hide() WarpathMugArrive.state = 'idle'")
        a.advance(20)
        a.run(f"ns.Mugs.OnMessage('M|r|1|0|join||DRUID', {lua_str(ROW)}, 'WHISPER')")
        self.assertIsNone(self.arrival(a))
        self.assertEqual(self.got(a), 2)

    def test_other_and_bigger_news_keeps_its_offer(self):
        g, a, b = self.g, self.a, self.b
        moment(a, "run", detail="Hyjal Summit")                       # Rowena cleared it before
        moment(b, "do:raidclear", name=ANN, cls="WARRIOR", detail="Hyjal Summit")
        moment(b, "do:legend", name=ANN, cls="WARRIOR")
        g.step(1)
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        self.assertTrue(self.open(b), "one mug for the run doesn't answer Ann's first clear")
        self.assertEqual(b.eval("#WarpathMugOffer.rows"), 2)
        click(b, "WarpathMugOffer.raise")
        g.step(2)
        self.assertEqual(self.got(a), 2)
        self.assertEqual(self.arrival(a), "cheers", "and it doesn't bounce")

    def test_a_favour_each_is_two_rounds(self):
        g, a, b = self.g, self.a, self.b
        moment(a, "rez")
        a.advance(1)
        click(a, "WarpathMugOffer.raise")
        g.step(2)
        moment(b, "rez", name=ANN, cls="WARRIOR")
        b.advance(2)
        self.assertTrue(self.open(b))

    def test_two_answers_in_a_row_both_count(self):
        """Raise all sent two; both raised back within the 30 s that keep an emote from doubling."""
        g, a, b = self.g, self.a, self.b
        for kind in ("do:legend", "do:roll99"):
            a.run(f"ns.Mugs.OnMessage('M|r|1|1|{kind}||DRUID', {lua_str(ROW)}, 'WHISPER')")
            a.advance(2)
        self.assertEqual(self.got(a), 2)
        a.run(f"ns.Mugs.OnMessage('M|r|1|1|do:legend||DRUID', {lua_str(ROW)}, 'WHISPER')")
        self.assertEqual(self.got(a), 2, "the same answer twice is one")


    # -- the counter (Joe, Dec 28: "the option to SEND a mug shouldnt show
    #    either, if one has already been sent and you now have offer cheers")
    def target(self, w, name, cls):
        first = name.split()[0]
        w.run(f"""local un, uc, up, ue, fn = UnitName, UnitClass, UnitIsPlayer, UnitExists, ns.FullName
            UnitName = function(u) if u == 'target' then return '{first}' end return un(u) end
            UnitClass = function(u) if u == 'target' then return '{cls}', '{cls}' end return uc(u) end
            UnitIsPlayer = function(u) return u == 'target' or up(u) end
            UnitExists = function(u) return u == 'target' or ue(u) end
            UnitIsUnit = function(x, y) return x == y end
            ns.FullName = function(u) if u == 'target' then return {lua_str(name)} end return fn(u) end""")
        self.assertTrue(w.eval("ns.Gesture.TargetCompanion() ~= nil"))

    def tip(self, w):
        w.run("__H.tip = {} GameTooltip.AddLine = function(_, t) __H.tip[#__H.tip + 1] = t end ns.Gesture.CounterTip(ns.Gesture.pip or UIParent)")
        return w.eval("__H.tip[1]")

    def raised_by_ann(self):
        moment(self.a, "run", detail="Uldaman")
        self.a.advance(1)
        self.target(self.b, ANN, "WARRIOR")
        self.assertIn("raise a mug to Ann", self.tip(self.b))
        click(self.a, "WarpathMugOffer.raise")

    def counter_answers(self):
        g, a, b = self.g, self.a, self.b
        self.assertIn("raise one back to Ann", self.tip(b))
        b.run("ns.Gesture.Toast() ns.Gesture.Toast()")
        self.assertNotIn("Click", self.tip(b), "answered: no new round on offer straight away")
        g.step(1)
        self.assertEqual((self.got(a), self.got(b)), (1, 1), "two clicks, one mug back")
        self.assertEqual(self.arrival(a), "cheers")

    def test_the_counter_raises_back_to_the_card_you_have(self):
        self.raised_by_ann()
        self.g.step(1)
        self.assertEqual(self.arrival(self.b), "raise back")
        self.counter_answers()

    def test_the_counter_raises_back_while_theirs_is_flying_in(self):
        self.raised_by_ann()
        self.g.step(0.1)
        self.assertEqual(self.b.eval("WarpathMugArrive.state"), "flying")
        self.counter_answers()
        self.assertEqual(self.arrival(self.b), "cheers", "it lands with nothing left to press")

    def test_the_counter_raises_back_behind_another_card(self):
        self.b.run("ns.Gesture.Arrive({ name = 'Zed Other', class = 'MAGE' }, 'for the duel', false, 1, 'duel', '')")
        self.raised_by_ann()
        self.g.step(0.1)
        self.assertEqual(self.b.eval("#ns.Gesture.arriveQueue"), 1)
        self.counter_answers()
        self.assertTrue(self.b.eval("ns.Gesture.arriveQueue[1].back"))
        self.assertEqual(self.arrival(self.b), "raise back", "Zed's still wants its answer")

    def test_the_counter_raises_back_in_a_fight(self):
        g, b = self.g, self.b
        b.run("__H.combat = true")
        self.raised_by_ann()
        g.step(0.1)
        self.assertEqual(b.eval("ns.Mugs.QueuedCount()"), 1)
        self.assertIn("raise one back to Ann", self.tip(b))
        b.run("ns.Gesture.Toast() ns.Gesture.Toast() __H.combat = false ns.Mugs.FlushArrive()")
        g.step(1)
        self.assertEqual((self.got(self.a), self.got(b)), (1, 1))
        self.assertEqual((self.arrival(self.a), self.arrival(b)), ("cheers", "cheers"))


# Every moment there is, as each side would be offered it: (kind, detail) for you and for them.
EVERY_MOMENT = r"""(function()
    local M, out = ns.Mugs, {}
    local function Add(k, d, k2, d2) out[#out + 1] = k .. "|" .. (d or "") .. "|" .. (k2 or k) .. "|" .. (d2 or d or "") end
    for k in pairs(M.MOMENTS) do
        if not M.ONE_WAY[k] and k ~= "deed" and k ~= "first" and k ~= "class" and k ~= "toast" then
            Add(k, k == "lvl" and "23" or k == "mile" and "60" or "Uldaman~3")
        end
    end
    Add("class", "10") Add("class", "20", "lvl", "20") Add("mile", "10", "class", "10")
    for k in pairs(M.FIRSTS) do Add("first", k .. "~Uldaman~150") end
    for k in pairs(M.DEEDS) do if not M.ONE_WAY["do:" .. k] then Add("do:" .. k, "Uldaman~5") end end
    for k, L in pairs(M.LADDERS) do Add("rung:" .. k, tostring(L[1])) end
    -- one event, each side with its own words
    Add("join", "", "reunion", "3 weeks") Add("join", "", "anniv", "A month~a month") Add("reunion", "3 weeks", "reunion", "two weeks")
    Add("run", "Uldaman", "run", "Uldaman~no deaths") Add("run", "Uldaman", "do:dgclear", "Uldaman")
    Add("do:fast", "Uldaman", "run", "Uldaman") Add("bg", "Arathi Basin", "do:bgfirst", "Arathi Basin")
    Add("do:queue", "~61", "do:queue", "~63") Add("do:wipes3", "~3", "do:wipes3", "~4")
    table.sort(out)
    return table.concat(out, "\n")
end)()"""


class GroupRound(unittest.TestCase):
    """Joe, Dec 28: "I feel like we should all share a round", "he's really
    sending a MUG to ALL of us for our first onyxia"."""
    KIND, DETAIL = "do:raidclear", "Onyxia's Lair"

    def setUp(self):
        self.g, (self.a, self.b, self.c) = net(ANN, ROW, CID, guilds={n: "Blood Oath" for n in (ANN, ROW, CID)})
        cls = {ANN: "WARRIOR", ROW: "DRUID", CID: "MAGE"}
        for me, w in zip((ANN, ROW, CID), (self.a, self.b, self.c)):
            for i, other in enumerate([n for n in cls if n != me], 1):
                group(w, f"party{i}", other, cls[other])
                w.run(f"ns.Mugs.Heard({lua_str(other)})")
        self.cls = cls

    def offer(self, kind=None, detail=None):
        for me, w in zip((ANN, ROW, CID), (self.a, self.b, self.c)):
            for other in self.cls:
                if other != me:
                    moment(w, kind or self.KIND, name=other, cls=self.cls[other], detail=self.DETAIL if detail is None else detail)
        self.g.step(2)

    def land(self, w):
        for _ in range(3):
            drive(w, "WarpathMugFly", 1)

    def open(self, w):
        return w.eval("ns.Gesture.OfferOpen() ~= nil")

    def got(self, w):
        return w.eval("(function() local t = 0 for _, p in pairs(ns.db.mugs.pairs) do t = t + (p.r or 0) end return t end)()")

    def test_one_raises_and_the_others_join_in(self):
        self.offer()
        self.assertEqual([self.open(w) for w in (self.a, self.b, self.c)], [True] * 3)
        click(self.a, "WarpathMugOffer.raise")
        self.g.step(1)
        self.assertEqual([self.open(w) for w in (self.b, self.c)], [False] * 2, "their own offers are gone")
        for w in (self.b, self.c):
            self.land(w)
        self.assertEqual(self.b.eval("WarpathMugArrive.back:GetText()"), "Join in")
        words = self.b.eval("WarpathMugArrive.why:GetText()")
        self.assertRegex(words, "^A keg from .*Ann.* for you and .*Cid")
        for w in (self.b, self.c):
            click(w, "WarpathMugArrive.back")
            self.g.step(1)
        for w in (self.a, self.b, self.c):
            self.land(w)
            self.assertEqual(self.got(w), 2, "one mug from each of the others")
            self.assertFalse(self.open(w))
        self.assertRegex(self.a.eval("WarpathMugArrive.why:GetText()"), "joined in$")

    def test_news_after_the_round_offers_nothing_more(self):
        self.offer()
        click(self.a, "WarpathMugOffer.raise")
        self.g.step(1)
        moment(self.b, self.KIND, name=CID, cls="MAGE", detail=self.DETAIL)
        self.g.step(40)
        self.assertFalse(self.open(self.b))
        moment(self.b, self.KIND, name=CID, cls="MAGE", detail="Molten Core")
        self.g.step(40)
        self.assertTrue(self.open(self.b), "another raid is another round")

    def test_all_raise_at_once(self):
        self.offer()
        for w in (self.a, self.b, self.c):
            click(w, "WarpathMugOffer.raise")
        self.g.step(2)
        for w in (self.a, self.b, self.c):
            self.land(w)
            self.assertEqual(self.got(w), 2)
            self.assertTrue(w.eval("WarpathMugArrive.isBack == true"), "nothing left to answer")

    def test_a_small_round_is_one_answer_each(self):
        """Joe, Dec 28: "It feels weird that EVERYONE gets to participate in
        this, maybe its okay in the first raid clear example, but thats a lot"."""
        self.offer("run", "Gnomeregan~first time through Gnomeregan")
        click(self.a, "WarpathMugOffer.raise")
        self.g.step(1)
        for w in (self.b, self.c):
            self.assertFalse(self.open(w), "their own offers still go")
            self.land(w)
            self.assertEqual(w.eval("WarpathMugArrive.back:GetText()"), "Raise back")
            click(w, "WarpathMugArrive.back")
            self.g.step(1)
        self.land(self.a)
        self.g.step(12)
        self.assertEqual([self.got(w) for w in (self.a, self.b, self.c)], [2, 1, 1], "only the one who raised hears back")
        for w in (self.a, self.b, self.c):
            self.assertFalse(w.eval("WarpathMugRound ~= nil and WarpathMugRound:IsShown()"), "no group cheers")

    def test_two_raise_a_small_round_at_once(self):
        self.offer("run", "Gnomeregan~first time through Gnomeregan")
        for w in (self.a, self.b):
            click(w, "WarpathMugOffer.raise")
        self.g.step(1)
        self.land(self.c)
        self.assertEqual(self.c.eval("WarpathMugArrive.back:GetText()"), "Raise back", "one to answer")
        click(self.c, "WarpathMugArrive.back")
        self.g.step(1)
        drive(self.c, "WarpathMugArrive", 3)
        self.land(self.c)
        self.assertTrue(self.c.eval("WarpathMugArrive.isBack == true"), "the other is a Cheers")
        self.assertEqual(sorted([self.got(self.a), self.got(self.b)]), [1, 2])

    def test_a_small_mug_is_no_answer_to_the_keg_after_it(self):
        """Found playing every case out (Dec 28): Sneedle's small mug counted as
        the answer to Karoney's keg, so it came as a Cheers with no button."""
        run = "Onyxia's Lair~first time through Onyxia's Lair"
        self.offer("run", run)
        click(self.a, "WarpathMugOffer.raise")
        self.g.step(1)
        self.land(self.b)
        self.land(self.c)                       # c's small card stays unanswered
        click(self.b, "WarpathMugArrive.back")
        self.g.step(1)
        drive(self.b, "WarpathMugArrive", 5)
        self.offer("do:raidclear", "Onyxia's Lair")
        click(self.b, "WarpathMugOffer.raise")
        self.g.step(1)
        self.land(self.a)
        drive(self.a, "WarpathMugArrive", 5)    # b's Cheers for the small one goes
        self.g.step(2)
        self.land(self.a)
        self.assertEqual(self.a.eval("WarpathMugArrive.back:GetText()"), "Join in", "the keg is there to answer")
        before = self.got(self.b)
        self.assertEqual(self.c.eval("WarpathMugArrive.back:GetText()"), "Raise back")
        click(self.c, "WarpathMugArrive.back")  # the small one: only to a
        self.g.step(1)
        self.assertEqual(self.got(self.b), before, "answering the small card doesn't join the keg")

    def test_the_one_who_raised_it_need_not_have_been_there(self):
        """Joe, Dec 30: "Karoney wasn't there in the Onyxia kill, he's our
        member 'outside' the group"."""
        g, (kar, a, b, c) = net("Karo Ney", ANN, ROW, CID, guilds={n: "Blood Oath" for n in ("Karo Ney", ANN, ROW, CID)})
        inside = {ANN: a, ROW: b, CID: c}
        for me, w in inside.items():
            for i, o in enumerate([n for n in inside if n != me], 1):
                group(w, f"party{i}", o, self.cls[o])
                w.run(f"ns.Mugs.Heard({lua_str(o)})")
            w.run("ns.Mugs.Heard('Karo Ney')")
            kar.run(f"ns.Mugs.Heard({lua_str(me)})")
        g.step(8)
        for n in inside:
            moment(kar, self.KIND, name=n, cls=self.cls[n], detail=self.DETAIL)
        g.step(2)
        click(kar, "WarpathMugOffer.raise")
        g.step(1)
        for w in (a, b):   # c is away
            self.land(w)
            self.assertEqual(w.eval("WarpathMugArrive.back:GetText()"), "Join in")
            click(w, "WarpathMugArrive.back")
            g.step(1)
        for w in (a, b):
            self.assertEqual(w.eval("(ns.Mugs.RoundIn('do:raidclear', \"Onyxia's Lair\"))"), 3, "you two and the one who raised it")

    def test_a_level_is_not_a_round(self):
        self.offer("mile", "60")
        click(self.a, "WarpathMugOffer.raise")
        self.g.step(1)
        self.land(self.b)
        self.assertEqual(self.b.eval("WarpathMugArrive.back:GetText()"), "Raise back")

    def test_the_list_only_reaches_people_you_were_with(self):
        self.b.run(f"ns.Mugs.OnMessage(\"M|g|3|do:raidclear|Onyxia's Lair|{ROW};Some Stranger\", {lua_str(ANN)}, 'PARTY')")
        self.assertEqual(self.b.eval("#ns.Mugs.RoundMates('do:raidclear', \"Onyxia's Lair\")"), 0)
        self.b.run(f"ns.Mugs.OnMessage(\"M|g|3|do:raidclear|Onyxia's Lair|{CID};Some Stranger\", {lua_str(ANN)}, 'PARTY')")
        self.assertEqual(self.b.eval("#ns.Mugs.RoundMates('do:raidclear', \"Onyxia's Lair\")"), 0, "a list you aren't on")

    def test_the_group_clinks_once_everyone_is_in(self):
        """Joe, Dec 28: "we now need a group cheers animation"."""
        def group_clink(w):
            return bool(w.eval("WarpathMugRound ~= nil and WarpathMugRound:IsShown()"))
        self.offer()
        click(self.a, "WarpathMugOffer.raise")
        self.g.step(1)
        self.land(self.b)
        self.land(self.c)
        click(self.b, "WarpathMugArrive.back")
        self.g.step(1)
        self.land(self.a)
        self.assertEqual([group_clink(w) for w in (self.a, self.b, self.c)], [False] * 3, "Cid isn't in yet")
        for w in (self.a, self.b, self.c):
            w.run("__H.clinks = 0 local p = PlaySound PlaySound = function(...) __H.clinks = __H.clinks + 1 return p and p(...) end")
        click(self.c, "WarpathMugArrive.back")
        self.g.step(1)
        drive(self.b, "WarpathMugArrive", 3)   # her own card slides away first
        self.assertEqual([group_clink(w) for w in (self.a, self.b, self.c)], [True] * 3)
        for w in (self.a, self.b, self.c):
            drive(w, "WarpathMugRound", 4)
            self.assertFalse(group_clink(w), "it ends by itself")
            self.assertTrue(w.eval("not ns.Gesture.hidePip"))
            self.assertFalse(w.eval(f"select(2, ns.Mugs.RoundIn({lua_str(self.KIND)}, {lua_str(self.DETAIL)}))"), "once a round")
        self.assertTrue(self.b.eval("WarpathMugArrive.isBack == true and (WarpathMugArrive.state == 'shown' or WarpathMugArrive.state == 'idle')"))
        self.assertGreater(self.c.eval("__H.clinks"), 0, "you pressed: a clink")
        self.assertEqual((self.a.eval("__H.clinks"), self.b.eval("__H.clinks")), (0, 0), "a Cheers arrives silently")

    def test_those_who_are_in_clink_when_someone_is_away(self):
        dora = "Dora Finch"
        for w in (self.a, self.b, self.c):
            group(w, "party3", dora, "PRIEST")
            w.run(f"ns.Mugs.Heard({lua_str(dora)})")
            moment(w, self.KIND, name=dora, cls="PRIEST", detail=self.DETAIL)
        self.offer()
        click(self.a, "WarpathMugOffer.raise")
        self.g.step(1)
        for w in (self.b, self.c):
            self.land(w)
            click(w, "WarpathMugArrive.back")
            self.g.step(1)
        self.land(self.a)
        drive(self.a, "WarpathMugArrive", 6)
        clinked = "WarpathMugRound ~= nil and WarpathMugRound:IsShown()"
        self.assertFalse(self.a.eval(clinked), "Dora may still join")
        total = self.a.eval("ns.Mugs.Total()")
        self.g.step(12)
        self.assertTrue(self.a.eval(clinked), "nobody new for a while: the three of you")
        drive(self.a, "WarpathMugRound", 1.5)
        self.assertRegex(self.a.eval("WarpathMugArrive.why:GetText()"), "Cid.* and .*Rowena.* are in$")
        drive(self.a, "WarpathMugRound", 4)
        self.assertEqual((self.a.eval("ns.Mugs.Total()"), self.got(self.a)), (total, 2), "nobody is counted twice")
        drive(self.a, "WarpathMugArrive", 6)
        self.g.step(40)
        self.assertFalse(self.a.eval(clinked), "once a round")

    def test_a_mug_to_answer_goes_before_a_cheers(self):
        self.offer()
        click(self.a, "WarpathMugOffer.raise")
        self.g.step(1)
        self.land(self.b)
        click(self.b, "WarpathMugArrive.back")
        self.g.step(1)   # Ann's still flying in at Cid's; Rowena's Cheers is behind it
        self.land(self.c)
        self.assertEqual(self.c.eval("WarpathMugArrive.back:GetText()"), "Join in")
        self.assertTrue(self.c.eval("not WarpathMugArrive.isBack"))
        click(self.c, "WarpathMugArrive.back")
        self.g.step(1)
        self.land(self.a)
        self.assertLessEqual(self.a.eval("WarpathMugArrive.left"), 4, "a Cheers stays short when another joins it")


class EveryMoment(OneRound):
    """Joe, Dec 28: "There's probably a TON of moments like that. Audit it."
    Whatever two people can be offered about each other, a round of it is one
    mug each way, and it ends."""

    def fresh(self):
        for w in (self.a, self.b):
            w.run("""for _, k in ipairs({ 'round', 'backs', 'backAt', 'gave', 'drinkAt', 'mugAt', 'inMoment', 'pair', 'no', 'muted' }) do
                    local t = ns.Mugs.session[k] for x in pairs(t) do t[x] = nil end end
                ns.Mugs.session.last, ns.Mugs.session.n = -1e9, 0 for _, p in pairs(ns.db.mugs.pairs) do p.g, p.r = 0, 0 end
                for i = #ns.db.mugs.wait, 1, -1 do ns.db.mugs.wait[i] = nil end
                for _, f in ipairs({ WarpathMugOffer or false, WarpathMugArrive or false, WarpathMugFly or false }) do
                    if f then f:Hide() f.phase, f.state, f.answered = nil, 'idle', nil end end
                local q = ns.Gesture.arriveQueue for i = #q, 1, -1 do q[i] = nil end""")

    def every(self, flow):
        bad = []
        for w in (self.a, self.b):
            w.run("ns.cfg.mugFell = true")
        for line in self.a.eval(EVERY_MOMENT).split("\n"):
            k, d, k2, d2 = line.split("|")
            self.fresh()
            n = (self.got(self.a), self.got(self.b))
            moment(self.a, k, detail=d)
            moment(self.b, k2, name=ANN, cls="WARRIOR", detail=d2)
            self.g.step(1)
            if not (self.open(self.a) and self.open(self.b)):
                bad.append((line, "not offered to both"))
                continue
            why = flow()
            mugs = (self.got(self.a) - n[0], self.got(self.b) - n[1])
            if why or mugs != (1, 1):
                bad.append((line, why, mugs))
        self.assertEqual(bad, [])

    def test_one_raises_and_the_other_answers(self):
        g, a, b = self.g, self.a, self.b

        def flow():
            # the bigger of the two goes first: a smaller mug doesn't take a bigger moment's offer
            x, y = (a, b) if a.eval("WarpathMugOffer.tier") >= b.eval("WarpathMugOffer.tier") else (b, a)
            click(x, "WarpathMugOffer.raise")
            g.step(1)
            if self.open(y):
                return "their offer still stands"
            if self.arrival(y) != "raise back":
                return "no way to answer"
            click(y, "WarpathMugArrive.back")
            g.step(1)
            if self.arrival(x) != "cheers":
                return "the answer asks for an answer"
        self.every(flow)

    def test_both_raise_at_once(self):
        def flow():
            click(self.a, "WarpathMugOffer.raise")
            click(self.b, "WarpathMugOffer.raise")
            self.g.step(1)
            got = (self.arrival(self.a), self.arrival(self.b))
            return None if got == ("cheers", "cheers") else got
        self.every(flow)


for _n in [n for n in dir(OneRound) if n.startswith("test_")]:
    setattr(EveryMoment, _n, None)   # only the helpers are shared


if __name__ == "__main__":
    unittest.main()
