#!/usr/bin/env python3
"""Break ReplayPlan.lua one way at a time; test_replay_plan.py must notice each."""

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
MUTANTS = [
    ("fights aren't held", "held = (b and b.hold or HOLD[e.kind] or 0) * scale", "held = 0"),
    ("many fights drag", "min(1, 14 / max(1, #ev)) ^ 0.6", "1"),
    ("waiting isn't skipped", "elseif h.gap >= LATER and not CITY[b.z] then", "elseif false then"),
    ("towers are unknown", "{ zeppelin = TOWERS, boat = DOCKS }", "{ boat = DOCKS }"),
    ("casts are ignored", "local spell = Cast(trips, A[3], B[3])", "local spell = nil"),
    ("no graveyard flight", 'elseif b.k == "g" and Dist(A, B) > 80 then', "elseif false then"),
    ("the camera isn't smoothed", "X, Y = Blur(X, 0.65), Blur(Y, 0.65)", ""),
    ("a teleport is a cut", "local g = Ease((u - h.u0 - J.off) / (J.land - J.off))", "local g = u - h.u0 < J.land and 0 or 1"),
    ("a stay leaves the zone", "local stay = S.stay and Plan.Rect(S.stay)\n    local pockets", "local stay = nil\n    local pockets"),
    ("fights are no closer", "if highStakes then tightW = tightW * 0.89 end", "tightW = tightW + 5000"),
    ("names don't move up", "for i, o in ipairs(list) do if o == v then table.remove(list, i) break end end", "goto_ = nil"),
]


def main():
    missed = 0
    for name, a, b in MUTANTS:
        with tempfile.TemporaryDirectory() as tmp:
            at = Path(tmp) / "Warpath"
            shutil.copytree(REPO, at, ignore=shutil.ignore_patterns(".git", ".claude", "tools", "docs"))
            src = (at / "ReplayPlan.lua").read_text(encoding="utf-8")
            assert src.count(a) == 1, (name, src.count(a))
            (at / "ReplayPlan.lua").write_text(src.replace(a, b), encoding="utf-8", newline="\n")
            run = subprocess.run([sys.executable, str(HERE / "test_replay_plan.py"), "-f"], capture_output=True, text=True,
                                 env={**os.environ, "WARPATH_ADDON": str(at), "WARPATH_NIGHT": ""})
            caught = run.returncode != 0
            missed += not caught
            print("caught" if caught else "MISSED", "-", name)
    sys.exit(1 if missed else 0)


main()
