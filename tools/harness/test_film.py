#!/usr/bin/env python3
"""Your film (Film*.lua): played from start to end on the real characters.

    WARPATH_WTF=<account dir> python tools/harness/test_film.py
"""
import os
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import film_render as FR  # noqa: E402

WTF = os.environ.get("WARPATH_WTF")
WHO = {"Derelect-Armstrong": "WARRIOR", "Lethality-Starunner": "DRUID"}


@unittest.skipUnless(WTF, "needs WARPATH_WTF")
class RealFilms(unittest.TestCase):
    def play(self, who):
        save = next(Path(WTF).glob(f"*/{who}/SavedVariables/Warpath.lua"))
        w, _ = FR.start(save, WHO[who], who.split("-")[0])
        w.run("""local P, W = ns.Film.player, ns.Film
            assert(#W.S.cut > 0, "no scenes")
            assert(W.S.len > 100 and W.S.len < 330, "length " .. W.S.len)
            assert(W.S.shots[#W.S.shots].kind == "poster", "no last page")
            while W.t < P.S.len do STEP(0.05) end
            assert(not P.playing, "still going at the end")
            for _, u in ipairs({ 30, 5, 150, 60, 2 }) do P.drag = function() return u end STEP(0.02) end
            P.drag = nil
            W.Toggle() STEP(0.1)
            W.Close()
            for i = 1, 10 do if WarpathReplay:IsShown() then STEP(0.1) end end
            assert(not ns.Replay.active and not P.S, "not closed")
            for i = 1, 8 do assert(ns.ReplayHud.V.layers[i]:IsShown(), "a replay layer stayed hidden") end
            assert(not W.V.f:IsShown(), "the film stayed over the replay")
            local gongs = 0
            for _, s in ipairs(SOUNDS) do assert(type(s[3]) ~= "number" or s[2] == "stop" or s[3] <= 1, "too loud") if s[2] == 4654 then gongs = gongs + 1 end end
            assert(gongs == 2, "gongs " .. gongs)""")

    def test_derelect(self):
        self.play("Derelect-Armstrong")

    def test_lethality(self):
        self.play("Lethality-Starunner")

    def music(self, who, deaf):
        """The kits played as music, in order. deaf: the client never says a sound is playing."""
        save = next(Path(WTF).glob(f"*/{who}/SavedVariables/Warpath.lua"))
        w, _ = FR.start(save, WHO[who], who.split("-")[0])
        return w.eval("""(function()
            local P, W, clock, born, wait = ns.Film.player, ns.Film, 1000, {}, C_Sound.PlaySoundWithOptions
            GetTime = function() return clock end
            C_Sound.PlaySoundWithOptions = function(o) local ok, h = wait(o) born[h] = clock return ok, h end
            C_Sound.IsPlaying = function(h) return %s and clock - (born[h] or 0) < 50 end
            W.Close() for i = 1, 10 do if WarpathReplay:IsShown() then STEP(0.1) end end
            W.Command("")
            for i = 1, 8 do STEP(0.1) end
            while W.t < P.S.len do clock = clock + 0.1 STEP(0.1) end
            return table.concat(ns.FilmSound.log.list, "\\n") end)()""" % ("false" if deaf else "true")).split("\n")

    def test_no_track_twice(self):
        for deaf in (False, True):
            got = self.music("Lethality-Starunner", deaf)
            kits = [l.split()[2] for l in got]
            self.assertEqual(len(kits), len(set(kits)), got)
            self.assertFalse([l for l in got if "again" in l or "refused" in l], got)
            self.assertGreaterEqual(len({l.split()[2] for l in got if l.split()[1] == "fight"}), 3, got)

    def test_time_to_read(self):
        """At 2x the travel is quicker, and every line in the plan is up as long as at 1x."""
        for who in WHO:
            save = next(Path(WTF).glob(f"*/{who}/SavedVariables/Warpath.lua"))
            w, _ = FR.start(save, WHO[who], who.split("-")[0])
            w.run("""local W, S = ns.Film, ns.Film.S
                local function Real(a, b, rate) local t = 0 for u = a + 0.005, b, 0.01 do t = t + 0.01 / W.Speed(u, rate) end return t end
                assert(#S.words > 40, "words " .. #S.words)
                for _, q in ipairs(S.words) do
                    local one, two = Real(q[1], q[2], 1), Real(q[1], q[2], 2)
                    assert(two > one * 0.97 and one >= (q[2] - q[1]) * 0.93, ("%.1f: %.2f s at 1x, %.2f at 2x, %.2f of film"):format(q[1], one, two, q[2] - q[1]))
                end
                local one, two = Real(0, S.len, 1), Real(0, S.len, 2)
                assert(math.abs(one - W.Clock(S.len)) < 1, "the clock is off: " .. one .. " " .. W.Clock(S.len))
                assert(one > 100 and one < 300, "length " .. one)
                assert(two < one * 0.88, "2x saves too little: " .. two .. " of " .. one)
                assert(math.abs(Real(0, S.len, 0.5) - 2 * one) < 2, "half speed")
                for _, u in ipairs({ 0, 33.3, 120, S.len }) do assert(math.abs(W.AtClock(W.Clock(u)) - u) < 0.06, "there and back at " .. u) end""")

    def test_whoosh_lands_with_the_camera(self):
        """Each whoosh and each ring is heard once, and is at its loudest when the camera gets there, at any speed."""
        for rate in (1, 2):
            save = next(Path(WTF).glob("*/Lethality-Starunner/SavedVariables/Warpath.lua"))
            w, _ = FR.start(save, "DRUID", "Lethality")
            w.run("""local W, P, rate = ns.Film, ns.Film.player, %s
                P.rate = rate
                local now, land, heard = 0, {}, {}
                local air = ns.FilmSound.Plan(P.S).air
                local play = PlaySoundFile
                PlaySoundFile = function(f, ...)
                    local n = f:match("film.(%%a+%%d)[abc]%%.ogg$")
                    if n then heard[#heard + 1] = { n, now } end
                    return play(f, ...)
                end
                local by = {}
                for i, a in ipairs(air) do by[i] = a end
                while W.t < P.S.len - 0.01 do
                    local was = W.t
                    STEP(1 / 60)
                    now = now + 1 / 60
                    for i, a in pairs(by) do if W.t >= a[1] then land[i] = now by[i] = nil end end
                end
                assert(#air > 20 and #heard == #air, #heard .. " heard of " .. #air)
                for i, a in ipairs(air) do
                    assert(heard[i][1] == a[2], "out of order at " .. i)
                    local off = land[i] - heard[i][2] - a[3]
                    assert(math.abs(off) < 0.08, ("%%s at %%.1f is %%.2f s off at %%dx"):format(a[2], a[1], off, rate))
                end""" % rate)

    def test_a_roll_has_its_time(self):
        """A contested roll inside a dungeon scene takes as long at 2x as it needs."""
        save = next(Path(WTF).glob("*/Lethality-Starunner/SavedVariables/Warpath.lua"))
        w, _ = FR.start(save, "DRUID", "Lethality")
        w.run("""local W, S = ns.Film, ns.Film.S
            local s, q
            for _, x in ipairs(S.shots) do if x.kind == "trip" then s, q = x, x.e.trip.kills[2] end end
            q.dice, q.diceAt = { L = 3 }, 0.1
            W.Pace(S)
            local a, t = s.u0 + (q.a + 0.1) / s.rate, 0
            for u = a, a + 3 / s.rate, 0.01 do t = t + 0.01 / W.Speed(u, 2) end
            assert(t >= 2.9, "the roll is up for " .. t)""")


class NoLife(unittest.TestCase):
    def test_too_little_to_show(self):
        from harness import Wow
        w = Wow()
        w.login() if hasattr(w, "login") else None
        w.run('ns.Film.Command("") assert(not ns.Film.player.S, "a film of nothing")')


if __name__ == "__main__":
    unittest.main()
