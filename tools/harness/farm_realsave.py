#!/usr/bin/env python3
"""Farming off changes nothing: a real character's save (read-only, WARPATH_WTF) is loaded by two
checkouts, the same three runs are played in each, and everything the journal, the sharing, the
overlay and the records come to is compared.

    python tools/harness/farm_realsave.py <other checkout> <Character> [<Character> ...]
"""
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import REPO, Wow  # noqa: E402
from test_farm import STUBS, ZF  # noqa: E402

FLAT = r'''function(v)
    local out, on = {}, {}
    local function Walk(p, x)
        if type(x) ~= "table" then
            if type(x) ~= "function" and type(x) ~= "userdata" then out[#out + 1] = p .. "=" .. tostring(x) end
        elseif not on[x] then
            on[x] = true
            for k, y in pairs(x) do Walk(p .. "." .. (type(k) == "table" and "?" or tostring(k)), y) end
            on[x] = nil
        end
    end
    Walk("", v)
    return table.concat(out, "\n")
end'''
TEXTS = r'''(function(f) local out = { h = f:GetHeight(), w = f:GetWidth() }
    for k, x in pairs(f) do if type(x) == "table" and x.GetText and x.IsVisible then
        out[k] = x:IsVisible() and tostring(x:GetText()) or "hidden" end end
    return out end)(%s)'''


def book(char, addon):
    root = Path(os.environ["WARPATH_WTF"])
    saved = next(root.glob(f"*/{char}/SavedVariables/Warpath.lua"))
    first, last = char.split("-")
    w = Wow(saved, root / "SavedVariables/Warpath.lua", {"name": first, "realm": last}, addon_dir=addon)
    w.lua.execute(STUBS, w.H)
    H = w.H
    H.now = 1798700000
    w.login()
    got = {}

    def look(tag, expr):
        text = w.call(w.lua.eval(FLAT), w.eval(expr))
        text = text.decode("utf-8", "replace") if isinstance(text, bytes) else text
        for line in text.split("\n"):
            k, _, v = line.partition("=")
            got[tag + k] = v

    def all_of(tag):
        look(tag + " record", "ns.Deeds.Rec()")
        look(tag + " mugs", "ns.db.mugs or {}")
        look(tag + " deeds", "ns.db.deeds or {}")
        look(tag + " sent", "{ ns.DgShare.Pack(ns.Deeds.Rec()) }")
        for who in ("me", "all", "guild"):
            w.run(f"ns.ChronDungeons.state.who = '{who}'")
            look(f"{tag} page {who}", "ns.ChronDungeons.Gather()")
        w.run("ns.ChronDungeons.state.who = 'me'")

    assert w.eval("next(ns.Deeds.Rec().dg) ~= nil"), char + " has no dungeons: is it the right character?"
    all_of("loaded")
    for i, dur in enumerate((60, 20, 90)):
        H.dg = "Zul'Farrak"
        w.run("ns.S.inInstance = true")
        w.fire("ZONE_CHANGED_NEW_AREA")
        w.fire("PLAYER_REGEN_DISABLED")
        for b in ZF[: (10, 10, 4)[i]]:
            w.fire("ENCOUNTER_START", 1, b, 1, 5)
            w.advance(dur)
            w.fire("ENCOUNTER_END", 1, b, 1, 5, 1)
        w.fire("PLAYER_REGEN_ENABLED")
        w.run("ns.HudInstance.Refresh()")
        look(f"run {i} overlay", TEXTS % "WarpathDungeonHUD")
        H.dg = None
        w.run("ns.S.inInstance = false")
        w.fire("ZONE_CHANGED_NEW_AREA")
        w.advance(40)
        w.fire("CHAT_MSG_SYSTEM", "Zul'Farrak has been reset.")
        w.run("ns.S.hud:Show() ns.UpdateHUD()")
        look(f"run {i} war table", TEXTS % "ns.S.hud")
    all_of("after")
    e = H.errors
    got.update({f"error {i}": str(e[i]) for i in range(1, len(e or []) + 1)})
    return got


def main():
    bad = 0
    for char in sys.argv[2:]:
        a, b = book(char, sys.argv[1]), book(char, REPO)
        diff = [(k, a.get(k), b.get(k)) for k in sorted(set(a) | set(b)) if a.get(k) != b.get(k)]
        print(f"{char}: {len(a)} and {len(b)} values, {len(diff)} different")
        for d in diff[:40]:
            print("  ", *d, sep=" | ")
        bad += len(diff)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
