#!/usr/bin/env python3
"""Renders for step 1b of docs/design/allies.md (the Ledger in circles).

    WARPATH_WTF="...\\WTF\\Account\\NAME" python tools/design/allies/render1b.py

The addon as it is in the working tree (no patches), booted on Lethality's
real saved data in Thundertotem Waterhole (the guild whose war log the
account holds), at the game's font widths. Every Ledger spread in Guild,
and the Wilds in Guild and in Lethality's own view; then the Wilds again
with made-up deaths to the wilds (named places, a second guildmate), as
the real log has too few for the deadliest-spot and takers lines
(_madeup in the names). Saved data is only read. Output:
tools/out/design/allies/1b_*.png and 1b_sheet.png (git-ignored).
"""
import os
import sys
from pathlib import Path

from PIL import Image, ImageDraw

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
NAMES = ["The Tally", "The Hours", "The Classes", "My Lands", "The Foes", "The Wilds", "The Guild"]

# Made-up deaths to the wilds (--madeup): Lethality's own in a named mine,
# and a guildmate's, so the deadliest spot and "who the wilds take most"
# have something to say. Filed into the open circles only, never saved.
MADEUP = r"""
local now = time()
for i = 1, 4 do
    ns.Log.Mint("W", { t = now - 86400 * i, map = 1429, x = 0.62, y = 0.41, lv = 14, how = "beast",
        cause = "Kobold Geomancer", ckind = "Humanoid", place = "Jasperlode Mine" })
    local z = ns.db.maps[1429] or { marks = {} }
    ns.db.maps[1429] = z
    z.marks = z.marks or {}
    table.insert(z.marks, { 0.62, 0.41, now - 86400 * i, "death", how = "beast", cause = "Kobold Geomancer",
        ct = "Humanoid", pl = "Jasperlode Mine", my = 14 })
end
local c = ns.Log.Mem()
local o = ns.Log.Origin(c, "Boomshakala Bonedaddy", "madeup")
local P = ns.LogPack
local s0 = now - 5 * 86400
for i = 1, 7 do
    ns.Log.Put(c, o, s0, i, P.PackWilds({ num = i, t = s0 + i * 600, map = 1436, x = 0.4, y = 0.7, lv = 23,
        how = i % 3 == 0 and "fall" or "beast", cause = i % 3 == 0 and nil or "Defias Pillager", ckind = "Humanoid",
        place = "The Deadmines" }, s0), s0 + i * 600)
end
ns.ChronLedger.Invalidate()
"""


def boot(madeup):
    typ = B.Type("game")
    w = Wow(saved=SV, saved_global=GL, player={"name": "Lethality", "realm": "Starunner", "guild": GUILD, "faction": "Horde"})
    w.H.now = int(SV.stat().st_mtime)
    w.H.measure = lambda path, size, text: typ.width(path, size, text)
    w.H.lines = lambda path, size, text, width, wrap: len(typ.lines(path, size, text, width, wrap))
    w.H.height = lambda n, size, spacing: typ.height(n, size, spacing)
    w.run('__H.roster = { { "Lethality Starunner", "Member", 60, "ROGUE", "" } }')
    w.login(settle=20)
    w.run("ns.cfg.share = true")
    if madeup:
        w.run(MADEUP)
    B.open_book(w, "ledger")
    return w, typ


def shot(w, typ, view, page, name):
    circle = "nil" if view in ("me", "account") else '"%s"' % view
    w.run(f"ns.ChronLedger.state.account = {'true' if view == 'account' else 'false'} ns.ChronLedger.state.circle = {circle} "
          f"ns.ChronLedger.state.page = {page} ns.ChronLedger.Invalidate() ns.Chron.Render()")
    img, _ = B.render_book(w, typ, "shot")
    if w.H.errors:
        print(name, "ERRORS", list(w.H.errors.values())[:3])
    img.save(OUT / name)
    print("wrote", OUT / name)
    return img


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    shots = []
    for madeup in (False, True):
        w, typ = boot(madeup)
        print("guild log:", w.eval("ns.Log.Circle()"), "events:", w.eval("ns.Log.Status().events"),
              "wilds in the circle:", w.eval("(ns.LedgerCircle.Data('guild') or {wilds={total=0}}).wilds.total"),
              "deadliest:", w.eval("(function() local s = ns.LedgerCircle.Data('guild') local g = s and s.wilds.spots[1] "
                                   "return g and (g.n .. ' ' .. tostring(g.place) .. ' ' .. tostring(g.who)) or 'none' end)()"))
        if not madeup:
            for p in range(1, 8):
                shots.append((f"Guild: {NAMES[p - 1]}", shot(w, typ, "guild", p, f"1b_{p}_guild.png")))
            shots.append(("Lethality: The Wilds", shot(w, typ, "me", 6, "1b_6_wilds_me.png")))
        else:
            shots.append(("Guild: The Wilds, with made-up deaths to the wilds",
                          shot(w, typ, "guild", 6, "1b_6_guild_madeup.png")))
            shots.append(("Lethality: The Wilds, with made-up deaths to the wilds",
                          shot(w, typ, "me", 6, "1b_6_wilds_me_madeup.png")))
    cols, sc = 3, 0.42
    tw, th = int(shots[0][1].width * sc), int(shots[0][1].height * sc)
    rows = (len(shots) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * tw, rows * (th + 22)), (24, 20, 16))
    d = ImageDraw.Draw(sheet)
    for i, (title, img) in enumerate(shots):
        x, y = (i % cols) * tw, (i // cols) * (th + 22)
        d.text((x + 8, y + 5), title, fill=(235, 220, 190))
        sheet.paste(img.resize((tw, th), Image.LANCZOS), (x, y + 22))
    sheet.save(OUT / "1b_sheet.png")
    print("wrote", OUT / "1b_sheet.png")


if __name__ == "__main__":
    main()
