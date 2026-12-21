#!/usr/bin/env python3
"""Compile-check every Lua file Warpath ships, under real Lua 5.1.

WoW runs Lua 5.1, and Lua 5.1's own compiler enforces the limits that bit
this addon before: 200 local variables per function (the top level of a file
counts as one function) and 60 upvalues per closure. So compiling with the
real 5.1 compiler catches those exactly, along with every syntax error,
without needing the game.

Files are taken from Warpath.toc, in load order, so a file that exists but is
not listed is reported too: WoW would silently never load it.

Usage:  python tools/harness/check.py      (exit 1 on any failure)
"""

import re
import sys
from pathlib import Path

from lupa.lua51 import LuaRuntime

REPO = Path(__file__).resolve().parents[2]


def toc_files():
    files = []
    for line in (REPO / "Warpath.toc").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        files.append(line.replace("\\", "/"))
    return files


LOCAL_LIMIT = 200
WARN_BELOW = 30   # flag a file once fewer than this many top-level locals remain


def headroom(compile_only, src):
    """How many more top-level locals this file could declare.

    Asked of the real compiler rather than counted by hand: append k fresh
    locals to the end of the chunk, where every top-level local is still in
    scope, and binary-search the largest k that still compiles.
    """
    def fits(k):
        if k == 0:
            return True
        extra = "\nlocal " + ",".join(f"__hr{i}" for i in range(k))
        return compile_only(src + extra, "@headroom")[0]

    lo, hi = 0, LOCAL_LIMIT
    while lo < hi:
        mid = (lo + hi + 1) // 2
        if fits(mid):
            lo = mid
        else:
            hi = mid - 1
    return lo


# -- Lua traps that compile fine but never work in game (3.10.1 audit) --------

# `local a, b = p and text:match(p)` keeps only the FIRST value: `and`/`or`
# cut a call's returns to one. This hid the skill, reputation and duel mug
# moments for all of 3.10.0. Write `if p then a, b = text:match(p) end`.
_MULTI = re.compile(r"^\s*(?:local\s+)?[A-Za-z_][\w.]*(?:\s*,\s*[A-Za-z_][\w.]*)+\s*=\s*(.+?)\s*(?:--.*)?$")

# APIs Joe's in-game probes showed Forever does NOT have. Add a name when a
# probe says nil; take it out if a later client adds it. A plain guard
# (type(X) == "function", pcall(X)) is not enough: it only makes the feature
# silently dead on Forever, which is how five mug moments never fired. A use
# passes only beside a Forever path: a fallback (C_Item.X or X) or a
# `-- forever: <what covers it>` note on that line or the three before.
FOREVER_ABSENT = {
    "GetNumSkillLines": "probe 2026-12-19 07:14Z",
    "GetSkillLineInfo": "probe 2026-12-19 07:14Z",
    "GetItemInfoInstant": "probe 2026-12-19 07:14Z (C_Item.GetItemInfoInstant works)",
    "UnitPVPRank": "probe 2026-12-19 07:14Z",
}


def _depth0(s):
    out, d, q = [], 0, None
    for c in s:
        if q:
            q = None if c == q else q
            continue
        if c in "\"'":
            q = c
        elif c in "([{":
            d += 1
        elif c in ")]}":
            d -= 1
        elif d == 0:
            out.append(c)
    return "".join(out)


def lua_traps(rel, src):
    """[(line, message)] for the two traps above."""
    found, lines = [], src.splitlines()
    for i, line in enumerate(lines, 1):
        code = line.split("--", 1)[0] if not line.lstrip().startswith("--") else ""
        m = _MULTI.match(code)
        if m:
            top = _depth0(m.group(1))
            if "," not in top and re.search(r"\b(and|or)\b", top) and m.group(1).rstrip().endswith(")"):
                found.append((i, "only the first value survives `and`/`or`: " + line.strip()))
        for name, why in FOREVER_ABSENT.items():
            if not re.search(r"(?<![\w.])" + name + r"\b", code):
                continue
            near = "\n".join(lines[max(0, i - 4):i])
            ok = (re.search(r"\bor\s+" + name + r"\b|(?<![\w.])" + name + r"\s+or\b", code)
                  or "-- forever:" in near)
            if not ok:
                found.append((i, f"{name} does not exist on Forever ({why}): " + line.strip()))
    return found


def test_fakes(root):
    """Tests that define a Forever-absent API as a global, so code that calls
    it passes the test and fails in game (test_deeds faked GetItemInfoInstant)."""
    found = []
    for f in sorted((root / "tools" / "harness").glob("*.py")):
        for i, line in enumerate(f.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            for name in FOREVER_ABSENT:
                if re.search(r"(?<![\w.])" + name + r"\s*=\s*function", line):
                    found.append((f.name, i, name))
    return found


def main():
    lua = LuaRuntime(unpack_returned_tuples=True)
    compile_only = lua.eval("function(src, name) local f, err = loadstring(src, name) return f ~= nil, err end")

    listed = toc_files()
    failures = 0
    for rel in listed:
        path = REPO / rel
        if not path.exists():
            print(f"MISSING  {rel}  (listed in Warpath.toc)")
            failures += 1
            continue
        # Lua 5.1 reads bytes; WoW strips a UTF-8 BOM, so do the same.
        src = path.read_bytes().removeprefix(b"\xef\xbb\xbf").decode("utf-8")
        ok, err = compile_only(src, "@" + rel)
        if ok and not rel.startswith("Libs/"):
            for line, msg in lua_traps(rel, src):
                print(f"TRAP     {rel}:{line}: {msg}")
                failures += 1
        if ok:
            room = headroom(compile_only, src)
            used = LOCAL_LIMIT - room
            flag = "  <-- close to Lua's limit" if room < WARN_BELOW and not rel.startswith("Libs/") else ""
            print(f"ok       {rel:<52} {used:>3}/{LOCAL_LIMIT} top-level locals{flag}")
        else:
            print(f"FAIL     {err}")
            failures += 1

    on_disk = {p.relative_to(REPO).as_posix() for p in REPO.glob("*.lua")}
    on_disk |= {p.relative_to(REPO).as_posix() for p in (REPO / "Libs").rglob("*.lua")}
    for rel in sorted(on_disk - set(listed)):
        print(f"UNLISTED {rel}  (exists but Warpath.toc never loads it)")
        failures += 1

    for name, line, api in test_fakes(REPO):
        print(f"FAKE     tools/harness/{name}:{line}: defines {api}, which Forever lacks (fake C_Item.* or nil it instead)")
        failures += 1

    print()
    print(f"{len(listed)} files, {failures} problem(s)")
    # A nudge, not a failure: every session reads CLAUDE.md, and it once grew to 55 KB
    guide = REPO / "CLAUDE.md"
    if guide.exists() and guide.stat().st_size > 10_000:
        print(f"warning: CLAUDE.md is {guide.stat().st_size / 1000:.0f} KB; keep it under 10 (see its last section)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
