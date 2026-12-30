#!/usr/bin/env python3
"""Break the replay's window one way at a time; test_replay.py must notice each.

    python tools/harness/mutate_replay.py        # every mutant
    python tools/harness/mutate_replay.py 2/3    # the second of three parts (run_full.py runs them side by side)
"""

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
MUTANTS = [
    ("it starts from the middle of nowhere", "Replay.lua", "    R.from = not lift and RealView() or nil", "    R.from = nil"),
    ("the real map isn't handed back", "Replay.lua", "pcall(WorldMapFrame.SetMapID, WorldMapFrame, R.outZone)", "local _ = 0"),
    ("its own map change stops it", "Replay.lua", "                R.ourChange = true\n", ""),
    ("combat doesn't stop it", "Replay.lua", 'ev:RegisterEvent("PLAYER_REGEN_DISABLED")', ""),
    ("closing the map doesn't stop it", "Replay.lua", 'WorldMapFrame:HookScript("OnHide", R.MapHidden)', ""),
    ("the opening cuts", "Replay.lua", "cam = Blend(R.from, Shot(0), Ease(R.a / into))", "cam = Shot(0)"),
    ("the ending cuts", "Replay.lua", "cam = Blend(R.outFrom, R.outTo, f)", "cam = R.outTo"),
    ("a long way is as quick as a short one", "Replay.lua", "return Clamp(0.6 + 0.45 * far, least, 3)", "return least"),
    ("the end card stays as it hands over", "Replay.lua",
     'R.phase == "outro" and 1 - Ease(R.a / ((R.outT or OUTRO) * 0.7)) or 1)', "1)"),
    ("it never ends by itself", "Replay.lua", "if R.idle >= HOLD then R.Close() end", ""),
    ("a jump plays its sounds", "Replay.lua", ["or u - R.heard > 0.6 then", "    R.heard, R.riserHeard, R.idle = R.u, -99, 0\n"],
     ["or u - R.heard > 1e9 then", "    R.idle = 0\n"]),
    ("volume ignored", "Replay.lua", "local v = (cfg.replay.vol or 60) / 100 * share", "local v = share"),
    ("sound setting ignored", "Replay.lua", "    if not cfg.sound then return end\n    local v", "    local v"),
    ("a kill isn't the axe", "Replay.lua", "Play(46, 1)\n        Play(956", "Play(956, 1)\n        Play(956"),
    ("no thunder for a streak", "Replay.lua", "if (e.run or 0) >= 3 or (e.mk or 0) >= 2 or", "if (e.mk or 0) >= 2 or"),
    ("no horn", "Replay.lua", "zeppelin = function() Play(362252, 0.4) end,", ""),
    ("every deck is one vessel", "ReplayPlan.lua", "a.deck, b.deck = { a0, a1, kind }, { b0, b1, kind }",
     "a.deck, b.deck = { a0, a1, 'boat' }, { b0, b1, 'boat' }"),
    ("the button never greys", "Replay.lua", "b.can = Pick(id, true) and true or false", "b.can = true"),
    ("the layer can't hide the button", "Replay.lua", "cfg.layers.replay ~= false and not R.active", "true and not R.active"),
    ("a zone plays an older campaign", "Replay.lua", "for _, c in ipairs(Campaigns()) do\n        if HasPath(c, zone) then",
     "for i = #Campaigns(), 1, -1 do local c = Campaigns()[i]\n        if HasPath(c, zone) then"),
    ("following loses the moment", "Replay.lua", "    Use(S, t)\nend", "    Use(S)\nend"),
    ("next fight goes nowhere", "Replay.lua", "if dir > 0 and a > u + 0.15 then to = a break end", ""),
    ("seeking back leaves the trail", "ReplayDraw.lua", "while n > 0 and list[n].u + delay > u do", "while false do"),
    ("no grey on a death", "ReplayDraw.lua", "    if fx then drain, wave, rose = D.Drain(S, u, e0, age) end\n", ""),
    ("the grey never lifts", "ReplayDraw.lua", "if abs(s.grey - v) < 0.02 and not (v == 0 and s.grey ~= 0) then return end",
     "if v < s.grey then return end"),
    ("effects off still bleeds", "ReplayDraw.lua", 'if fx and e.kind ~= "fall" then', 'if e.kind ~= "fall" then'),
    ("effects off still shakes", "ReplayDraw.lua", "    if fx and e0 then\n        local run", "    if e0 then\n        local run"),
    ("no torn border at the seam", "ReplayDraw.lua", "                Bare(s, w[3] or 0)\n", ""),
    ("no neighbouring zones up close", "ReplayDraw.lua", "    if close > 0.01 then\n        local hw, hh", "    if false then\n        local hw, hh"),
    ("neighbours out of view drawn too", "ReplayDraw.lua",
     "if r.x < cam.x + hw and r.x + r.w > cam.x - hw and r.y < cam.y + hh and r.y + r.h > cam.y - hh then", "if true then"),
    ("a zone fades in again over itself", "ReplayDraw.lua", "Add(m.z, close * (near[m.z] and 1 or came))", "Add(m.z, close * came)"),
    ("zones are boxes", "ReplayDraw.lua", 'OUTLINE[z] and ART .. "zone\\\\" .. z or ', ""),
    ("the map snaps to pixels", "ReplayDraw.lua", "    if t.SetSnapToPixelGrid then\n", "    if false then\n"),
    ("tiles filter in past their edge", "ReplayDraw.lua",
     "t:SetTexCoord(0.5 / tw, (w - 0.5) / tw, 0.5 / th, (h - 0.5) / th)", "t:SetTexCoord(0, w / tw, 0, h / th)"),
    ("neighbours climb over the trail", "ReplayDraw.lua", "local lv = min(w[4] or i, 9)", "local lv = i"),
    ("long names spill out", "ReplayHud.lua", "Clamp(W * 0.96 / max(1, Width(s, size, face)), 1, 2.35)", "2.35"),
]
# the dice and the way back from the dead: caught by their own classes
DEEDS = [
    ("2x hurries the words", "ReplayPlan.lua", "    return Held(S, u, best, rate)\n", "    return best\n"),
    ("the second run drags again", "ReplayInside.lua", "local EARLY = { 1, 0.6, 0.57 }", "local EARLY = { 1, 1, 0.74 }"),
    ("the drops linger again", "ReplayRead.lua", " - (k.trim or 0)", ""),
    ("the dice come out of nowhere", "ReplayRead.lua", "Hold(at + 0.1, at + k.diceAt - 0.1, FIRST)", ""),
    ("she lingers at 2x", "ReplayPlan.lua", "local GIVES = 0.4", "local GIVES = 0"),
    ("the winner is gone in a second", "ReplayDice.lua", "L = win.at + STAND + EACH * #front,", "L = win.at + 1.2,"),
    ("greens get dice", "ReplayDice.lua", " or (d.q or 0) < QUALITY then", " then"),
    ("the winner lands early", "ReplayDice.lua", "if a.r ~= b.r then return a.r < b.r end", "if a.r ~= b.r then return a.r > b.r end"),
    ("your die drops to the back", "ReplayDice.lua", "    me.front = true\n", ""),
    ("your die dims when you lose", "ReplayDice.lua", "elseif e >= 0 and not mine then", "elseif e >= 0 then"),
    ("your die has no arrow", "ReplayDice.lua", 'Put(l.sign, ART .. "arrow"', 'Put(l.sign, ART .. "play"'),
    ("the drops name the winner before the dice", "ReplayInside.lua", "local late = a - (k.late or 0)", "local late = a"),
    ("the healer never stops talking", "ReplayHud.lua", "local s = HEALS[h.nth or 1]", "local s = HEALS[math.min(h.nth or 1, #HEALS)]"),
    ("colour comes back all at once", "ReplayDraw.lua", "                Bloom(s, V.rise, x0, y0, sc)\n", ""),
]


def main():
    missed = 0
    part, parts = map(int, sys.argv[1].split("/")) if len(sys.argv) > 1 else (1, 1)
    for name, file, a, b in (MUTANTS + DEEDS)[part - 1::parts]:
        tests = ["test_replay_deeds.py", "Dice", "BackFromTheDead", "TimeToRead",
                 "InsideTheMap.test_each_further_run_goes_quicker_and_still_stops_for_a_wipe"] if any(name == m[0] for m in DEEDS) else ["test_replay.py"]
        with tempfile.TemporaryDirectory() as tmp:
            at = Path(tmp) / "Warpath"
            shutil.copytree(REPO, at, ignore=shutil.ignore_patterns(".git", ".claude", "tools", "docs", "Art"))
            src = (at / file).read_text(encoding="utf-8")
            for x, y in zip(*((a, b) if isinstance(a, list) else ([a], [b]))):
                assert src.count(x) == 1, (name, src.count(x))
                src = src.replace(x, y)
            (at / file).write_text(src, encoding="utf-8", newline="\n")
            run = subprocess.run([sys.executable, str(HERE / tests[0]), *tests[1:], "-f"], capture_output=True, text=True,
                                 env={**os.environ, "WARPATH_ADDON": str(at)})
            caught = run.returncode != 0
            missed += not caught
            print("caught" if caught else "MISSED", "-", name)
    sys.exit(1 if missed else 0)


main()
