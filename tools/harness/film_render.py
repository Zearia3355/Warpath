#!/usr/bin/env python3
"""Frames of your film (Film.lua), outside the game.

    python tools/harness/film_render.py <character Warpath.lua> --class WARRIOR --name Derelect --list
    python tools/harness/film_render.py <...> --at 3,45.5,120 --out sheet.png

Starts it as /warpath film would and ticks the player's own OnUpdate; the
painting is replay_render.py's. --list prints the running order, --time how
long making the plan and each tick take here."""
import argparse
import sys
import time
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import replay_render as RR  # noqa: E402

if not RR.ASSETS.exists():      # a copy of the repo under tools/out: the real one's
    for up in RR.REPO.parents:
        if (up / "tools/out/design/replay/assets").exists():
            RR.ASSETS = up / "tools/out/design/replay/assets"
            break
_old = RR.client_art
WHITE = Image.new("RGBA", (8, 8), (255, 255, 255, 255))


def art(path):
    return WHITE if str(path).upper().endswith("WHITE8X8") else _old(path)


RR.client_art = art


def start(save, cls, name, side="Horde", icons=None):
    """icons: item id to its picture's file id; the client knows them all, here the rest get a question mark."""
    w, typ = RR.boot(save, "2026-12-20 12:00")
    w.run("local ICON = {" + ",".join(f"[{k}]={v}" for k, v in (icons or {}).items()) + "} C_Item = C_Item or {} C_Item.GetItemIconByID = function(id) return ICON[id] or 134400 end")
    w.run(f"""UnitClass = function() return {RR.BR.lua_str(cls.title())}, {RR.BR.lua_str(cls)} end
        UnitName = function() return {RR.BR.lua_str(name)} end
        UnitFactionGroup = function() return {RR.BR.lua_str(side)}, {RR.BR.lua_str(side)} end
        SOUNDS = {{}}
        local n = 0
        C_Sound = {{ PlaySoundWithOptions = function(o) n = n + 1 SOUNDS[#SOUNDS + 1] = {{ ns.Film.t, o.soundKitID, o.volumeOverride, n }} return true, n end, IsPlaying = function() return true end }}
        PlaySoundFile = function(f) n = n + 1 SOUNDS[#SOUNDS + 1] = {{ ns.Film.t, f, 1, n }} return true, n end
        StopSound = function(h, f) SOUNDS[#SOUNDS + 1] = {{ ns.Film.t, "stop", f, h }} end
        ns.Film.Command("")
        function STEP(dt) WarpathReplay.__scripts.OnUpdate(WarpathReplay, dt) end
        for _ = 1, 8 do STEP(0.1) end""")
    return w, typ


def at(w, u):
    w.run(f"ns.Film.player.playing = true ns.Film.t = {max(0, u - 0.03)} STEP(0.03) ns.Film.player.playing = false")


LIST = """(function() local o = {} for _, s in ipairs(ns.Film.S.shots) do o[#o + 1] = ("%7.2f %-8s %5.2f %s"):format(s.u0, s.kind, s.len, tostring(s.name or s.dg or "")) end
    o[#o + 1] = "length " .. ns.Film.S.len return table.concat(o, "\\n") end)()"""

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("save")
    p.add_argument("--class", dest="cls", default="WARRIOR")
    p.add_argument("--name", default="Derelect")
    p.add_argument("--at", default="")
    p.add_argument("--out", default="film.png")
    p.add_argument("--list", action="store_true")
    p.add_argument("--time", action="store_true")
    p.add_argument("--full", action="store_true", help="full-size frames")
    a = p.parse_args()
    w, typ = start(a.save, a.cls, a.name)
    if a.list:
        print(w.eval(LIST))
    if a.time:
        n = float(w.eval("ns.Film.S.len"))
        t = time.time()
        w.run('ns.Film.Make(ns.db, "x", "WARRIOR")')
        print("plan %.0f ms" % ((time.time() - t) * 1000))
        w.run("ns.Film.player.playing = true ns.Film.t = 0")
        t = time.time()
        w.run(f"for i = 1, {int(n * 10)} do STEP(0.1) end")
        print("a tick %.2f ms" % ((time.time() - t) * 1000 / (n * 10)))
    if a.at:
        want = [float(x) for x in a.at.split(",")]
        W, H = (1002, 668) if a.full else (668, 446)
        cols = 1 if len(want) == 1 else 3
        O = Image.new("RGB", (cols * W, ((len(want) + cols - 1) // cols) * H))
        for i, u in enumerate(want):
            at(w, u)
            im, _ = RR.render(w, typ)
            O.paste(im.convert("RGB").resize((W, H)), (i % cols * W, i // cols * H))
        O.save(a.out)
