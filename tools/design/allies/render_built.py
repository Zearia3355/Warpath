#!/usr/bin/env python3
"""Renders of the built Allies page and Sharing settings (docs/design/
allies.md, steps 3 and 4), to compare with the approved mocks (mock.py:
1_allies, 4_all, 6_sharing).

    WARPATH_WTF="...\\WTF\\Account\\NAME" python tools/design/allies/render_built.py

The addon as it is in the working tree (no patches), booted on Lethality's
real saved data (read only) at the game's font widths. The allies are made
up: a request, allies with events filed in your own circle as their
whispers would file them, another character of one of them, one asked and
waiting, and one very long name. Output (git-ignored):
tools/out/design/allies/built_allies.png, built_all.png,
built_allies_empty.png, built_sharing.png.
"""
import os
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / "tools" / "harness"))
import book_render as B  # noqa: E402
from harness import Wow  # noqa: E402

OUT = REPO / "tools" / "out" / "design" / "allies"
WTF = Path(os.environ["WARPATH_WTF"])
CHAR = "Lethality-Starunner"
GUILD = "Thundertotem Waterhole"
SV = next(WTF.glob(f"*/{CHAR}/SavedVariables/Warpath.lua"))
GL = WTF / "SavedVariables" / "Warpath.lua"

ALLIES = r"""
local A, Log, P = ns.Allies, ns.Log, ns.LogPack
local list = A.Root().list
for i = #list, 1, -1 do list[i] = nil end
local now = time()
local function Entry(st, chars, extra)
    local e = { st = st, main = ns.Roster.Key(chars[1][1]), at = now - 3 * 86400, chars = {}, inst = {} } -- inst: their installs (greetings)
    for _, c in ipairs(chars) do e.chars[ns.Roster.Key(c[1])] = { n = c[1], k = c[2], l = c[3], at = c[4] } end
    for k, v in pairs(extra or {}) do e[k] = v end
    if st == "ok" then e.key = "madeupkey" .. #list end
    list[#list + 1] = e
    return e
end
Entry("req", { { "Bramwick Stone", "WARRIOR", 52 } })
Entry("ok", { { "Rowena Ashby", "HUNTER", 60, now - 600 }, { "Fennick Ashby", "MAGE", 41, now - 86400 } }, { inst = { madeup1 = true } })
Entry("ok", { { "Torvald Grimm", "ROGUE", 58, now - 86400 } }, { inst = { madeup2 = true } })
Entry("ok", { { "Maximilianus Thunderbrewington", "PALADIN", 60, now - 3 * 86400 } }, { inst = { madeup3 = true } })
Entry("asked", { { "Cassia Thorne" } }, { at = now - 3 * 86400 })
A.Heard("Rowena Ashby")
-- their events, as their whispers would file them in your own circle
local function Fill(name, inst, kills, deaths)
    Log.InAllies(function()
        local c = Log.Mem()
        local o = Log.Origin(c, name, inst)
        local s0 = now - 4 * 86400
        for i = 1, kills + deaths do
            local t = s0 + i * 1800
            Log.Put(c, o, s0, i, P.Pack({ num = i, t = t, kind = i <= kills and "K" or "D", map = ({ 1434, 1417, 1440, 1423 })[i % 4 + 1],
                x = 0.5, y = 0.5, lv = 60, pvp = true }, s0), t)
        end
    end)
end
Fill("Rowena Ashby", "madeup1", 51, 22)
Fill("Fennick Ashby", "madeup1", 7, 4)
Fill("Torvald Grimm", "madeup2", 40, 31)
Fill("Maximilianus Thunderbrewington", "madeup3", 12, 9)
ns.ChronLedger.Invalidate()
"""


def boot(allies=True):
    typ = B.Type("game")
    w = Wow(saved=SV, saved_global=GL, player={"name": "Lethality", "realm": "Starunner", "guild": GUILD, "faction": "Horde"})
    w.H.now = int(SV.stat().st_mtime)
    w.H.measure = lambda path, size, text: typ.width(path, size, text)
    w.H.lines = lambda path, size, text, width, wrap: len(typ.lines(path, size, text, width, wrap))
    w.H.height = lambda n, size, spacing: typ.height(n, size, spacing)
    w.run('__H.roster = { { "Lethality Starunner", "Member", 60, "ROGUE", "" } }')
    w.login(settle=20)
    w.run("ns.cfg.share = true")
    if allies:
        w.run(ALLIES)
    else:
        w.run("local l = ns.Allies.Root().list for i = #l, 1, -1 do l[i] = nil end ns.ChronLedger.Invalidate()")
    B.open_book(w, "ledger")
    return w, typ


def shot(w, typ, view, name, page=7):
    w.run(f'ns.ChronLedger.state.account = false ns.ChronLedger.state.circle = "{view}" '
          f"ns.ChronLedger.state.page = {page} ns.ChronLedger.Invalidate() ns.Chron.Render()")
    img, _ = B.render_book(w, typ, "shot")
    if w.H.errors:
        print(name, "ERRORS", list(w.H.errors.values())[:3])
    img.save(OUT / name)
    print("wrote", OUT / name)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    w, typ = boot()
    shot(w, typ, "allies", "built_allies.png")
    w.run("ns.ChronLedger.CIRCLES_ON = true")
    shot(w, typ, "all", "built_all.png")
    B.open_book(w, "settings", section="guild")
    img, _ = B.render_book(w, typ, "shot")
    img.save(OUT / "built_sharing.png")
    print("wrote", OUT / "built_sharing.png")
    w, typ = boot(allies=False)
    shot(w, typ, "allies", "built_allies_empty.png")


if __name__ == "__main__":
    main()
