#!/usr/bin/env python3
"""Break Path.lua and its hooks one at a time; test_path.py must notice each."""

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
MUTANTS = [
    ("no hook when a stroke closes", "Record.lua", "if cur.map then pcall(ns.Path.Closed, s, cur.map) end", ""),
    ("nothing saved at logout", "Events.lua", "if db then pcall(ns.Path.Flush) end", ""),
    ("no first-login fill", "Events.lua", "pcall(ns.Path.Backfill)", ""),
    ("pauses are thinned away", "Path.lua", "local PAUSE = 6 ", "local PAUSE = 1e9 "),
    ("the line may stray 400 yards", "Path.lua", "local TOL_YD = 6 ", "local TOL_YD = 400 "),
    ("no cap", "Path.lua", "while size > Path.CAP and", "while false and"),
    ("a newer format is written over", "Path.lua", "if p.v ~= Path.VERSION then return end", ""),
    ("clearing the trail drops the walk", "Commands.lua", "pcall(ns.Path.Flush)", ""),
    ("every spell is a trip", "Path.lua", "or not TRIP[spell]", ""),
    ("falls aren't kept", "Record.lua", "pcall(ns.Path.Other, m, mapID)", ""),
    ("ghosts are kept as walking", "Path.lua", "P.U(mapID), P.U(MODES[s.k] or 0)", "P.U(mapID), P.U(0)"),
    ("damaged strokes aren't checked", "Path.lua", 'if type(rec) ~= "string" then return nil end', ""),
]


def main():
    missed = 0
    for name, file, a, b in MUTANTS:
        with tempfile.TemporaryDirectory() as tmp:
            at = Path(tmp) / "Warpath"
            shutil.copytree(REPO, at, ignore=shutil.ignore_patterns(".git", ".claude", "tools", "docs"))
            src = (at / file).read_text(encoding="utf-8")
            assert src.count(a) == 1, (name, src.count(a))
            (at / file).write_text(src.replace(a, b), encoding="utf-8", newline="\n")
            run = subprocess.run([sys.executable, str(HERE / "test_path.py"), "-f"], capture_output=True, text=True,
                                 env={**os.environ, "WARPATH_ADDON": str(at)})
            caught = run.returncode != 0
            missed += not caught
            print("caught" if caught else "MISSED", "-", name)
    sys.exit(1 if missed else 0)


main()
