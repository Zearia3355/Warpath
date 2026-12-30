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

    def test_lower_and_upper_spire_are_counted_apart(self):
        """Sneedle, Dec 28: the film showed more Lower Spires in a day than were run. The game has one ID for both."""
        save = next(Path(WTF).glob("*/Lethality-Starunner/SavedVariables/Warpath.lua"))
        w, _ = FR.start(save, "DRUID", "Lethality")
        got = w.eval("""(function()
            local Life, P, day = ns.Life, ns.FilmPick, time({ year = 2026, month = 12, day = 28, hour = 9 })
            local was, wasRun = Life.Runs, Life.Run
            Life.Runs = function() return 7 end
            Life.Run = function(i) return { t = day + i * 5400, dg = 229, half = i <= 4 and 1 or 2, bosses = 7, kills = 200, deaths = 0, len = 3000, clear = true } end
            local db = { maps = {}, campaigns = {}, deeds = {
                { k = "run", kind = "run", dg = 229, t = day + 12 * 3600, stop = day + 13 * 3600, bosses = 1 },
                { k = "boss", dg = 229, t = day + 12 * 3600 + 900, name = "General Drakkisath" } } }
            local _, K, runs = P.Direct(db, P.All(db), 200)
            Life.Runs, Life.Run = was, wasRun
            local o = {}
            for _, c in ipairs(K) do if c.form == "grind" then o[#o + 1] = ns.Film.DgName(c.dg) .. " " .. #c.list end end
            table.sort(o)
            return table.concat(o, ", ") end)()""")
        self.assertEqual(got, "Lower Blackrock Spire 4, Upper Blackrock Spire 4")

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
        """At 2x the travel is quicker, and every line in the plan is up long enough to read at any speed."""
        for who in WHO:
            save = next(Path(WTF).glob(f"*/{who}/SavedVariables/Warpath.lua"))
            w, _ = FR.start(save, WHO[who], who.split("-")[0])
            w.run("""local W, S = ns.Film, ns.Film.S
                local function Real(a, b, rate) local t = 0 for u = a + 0.005, b, 0.01 do t = t + 0.01 / W.Speed(u, rate) end return t end
                assert(#S.words > 40, "words " .. #S.words)
                for _, q in ipairs(S.words) do
                    local need = math.min(q[4], (q[2] - q[1]) / q[3])
                    for _, rate in ipairs({ 1, 2 }) do
                        local up = Real(q[1], q[2], rate)
                        assert(up > need * 0.95 - 0.03, ("%.1f: up for %.2f s at %dx, needs %.2f"):format(q[1], up, rate, need))
                    end
                end
                local one, two = Real(0, S.len, 1), Real(0, S.len, 2)
                assert(math.abs(one - W.Clock(S.len)) < 1, "the clock is off: " .. one .. " " .. W.Clock(S.len))
                assert(one > 100 and one < 300, "length " .. one)
                assert(two < one * 0.96, "2x saves too little: " .. two .. " of " .. one)
                assert(math.abs(Real(0, S.len, 0.5) - 2 * one) < 2, "half speed")
                for _, u in ipairs({ 0, 33.3, 120, S.len }) do assert(math.abs(W.AtClock(W.Clock(u)) - u) < 0.06, "there and back at " .. u) end""")

    def test_an_even_pace(self):
        """It speeds up and slows down gently, and the camera takes its time back out of a land, at any speed."""
        for who in WHO:
            save = next(Path(WTF).glob(f"*/{who}/SavedVariables/Warpath.lua"))
            w, _ = FR.start(save, WHO[who], who.split("-")[0])
            w.run("""local W, S = ns.Film, ns.Film.S
                for _, rate in ipairs({ 1, 1.5, 2 }) do
                    local u, was, i = 0, {}, 0
                    while u < S.len do
                        local v = W.Speed(u, rate)
                        i = i + 1
                        was[i] = v
                        local p = was[i - 10] -- half a second ago
                        assert(not p or v / p < 1.6 and p / v < 1.6, ("a lurch at %.1f, %sx: %.2f to %.2f"):format(u, rate, p or 0, v))
                        u = u + v * 0.05
                    end
                    for j, s in ipairs(S.shots) do
                        local p = S.shots[j - 1]
                        if s.kind == "lapse" and p and (p.kind == "zone" or p.kind == "montage") then
                            local t = W.Until(s.u0, s.u0 + 0.75, rate, 9)
                            assert(t > 0.7, ("out of a land in %.2f s at %sx"):format(t, rate))
                        end
                    end
                end""")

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

    def test_pop_ups_and_side_shows(self):
        """Every pop-up says what and where, can be read at 2x and is never over a painting; two full-screen scenes at most."""
        for who in WHO:
            save = next(Path(WTF).glob(f"*/{who}/SavedVariables/Warpath.lua"))
            w, _ = FR.start(save, WHO[who], who.split("-")[0])
            w.run("""local W, S = ns.Film, ns.Film.S
                assert(#S.pops >= 3, "pop-ups " .. #S.pops)
                for i, e in ipairs(S.pops) do
                    local at = ("%s at %.1f"):format(e.kind, e.u)
                    assert(e.title and e.title ~= "" and e.place and e.place ~= "" and e.z and e.px and e.py, at .. " doesn't say what or where")
                    local up = W.Until(e.u, e.to, 2, 99)
                    assert(up >= 0.4 + 0.042 * #(e.title .. e.place) - 0.12, at .. " is up for " .. up)
                    for j = 1, i - 1 do local o = S.pops[j] assert(o.lane ~= e.lane or o.to <= e.u or e.to <= o.u, at .. " is over another") end
                    for _, s in ipairs(S.shots) do if s.kind == "lapse" then for _, v in ipairs(s.ev) do
                        assert(not (v.paint and v.open) or e.to <= v.u or e.u >= v.u + v.paint, at .. " is over a painting")
                    end end end
                end
                local n = 0
                for _, s in ipairs(S.shots) do if s.play then
                    n = n + 1
                    local a, b = W.Until(s.u0, s.u0 + s.len, 1, 99), W.Until(s.u0, s.u0 + s.len, 2, 99)
                    assert(math.abs(a - b) < 0.2, s.kind .. " is quicker at 2x: " .. a .. " " .. b)
                    assert(s.sub:find("^Day %d") and #s.where > 0, s.kind .. " doesn't say when or where")
                    for _, e in ipairs(s.list) do assert(e.place and e.place ~= "", s.kind .. " has one from nowhere") end
                    assert(W.DayAt(s.c.last) == s.c.day, s.kind .. " has the wrong day")
                end end
                assert(n >= 1 and n <= 2, "side shows " .. n)""")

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
