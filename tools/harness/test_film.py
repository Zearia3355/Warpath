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


class NoLife(unittest.TestCase):
    def test_too_little_to_show(self):
        from harness import Wow
        w = Wow()
        w.login() if hasattr(w, "login") else None
        w.run('ns.Film.Command("") assert(not ns.Film.player.S, "a film of nothing")')


if __name__ == "__main__":
    unittest.main()
