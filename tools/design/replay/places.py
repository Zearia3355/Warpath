"""Check ReplayPlaces.lua against the installed game, and see it drawn (read only).

    python tools/design/replay/places.py

For every dungeon in ReplayPlaces.lua: is each floor map and boss portrait it names
in the client? Copies them to tools/out/design/replay/assets/client/ (git-ignored,
Blizzard's: local renders only) for replay_render.py, and draws every floor with its
ways, doors and rooms to places-<instance id>.png beside them.
"""
import io
import sys
from pathlib import Path

import lupa
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from casc import Casc  # noqa: E402

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "tools/out/design/replay/assets/client"
SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
ROUND = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    lua = lupa.LuaRuntime()
    ns = lua.table()
    load = lua.eval("function(src, ns) return assert((loadstring or load)(src, '@ReplayPlaces.lua'))('Warpath', ns) end")
    load((ROOT / "ReplayPlaces.lua").read_text(encoding="utf-8"), ns)
    P, c, bad = ns.ReplayPlaces, Casc(), 0

    def fetch(path):
        nonlocal bad
        raw = c.get(path if isinstance(path, int) else path.replace("\\", "/") + ".blp")
        if not raw:
            print("MISSING", path)
            bad += 1
            return None
        im = Image.open(io.BytesIO(raw)).convert("RGBA")
        im.save(OUT / (str(path).lower().replace("\\", "_") + ".png"))
        return im

    fetch(SKULL)
    fetch(ROUND)
    for pid, place in sorted(P.BY.items()):
        net = P.Net(place)
        pts = list(net.pts.values())
        floors = sorted({n.f for n in pts} | ({place.lead[1]} if place.lead else set()))
        for name in net.room:
            face = P.Face(place, name)
            if isinstance(face, str):
                fetch(face)
        fetch(P.Painting(place))
        sheets = []
        for f in floors:
            im = Image.new("RGBA", (1024, 768))
            for i in range(1, 13):
                t = fetch(P.Tile(place, f, i))
                if t:
                    im.paste(t, ((i - 1) % 4 * 256, (i - 1) // 4 * 256))
            im = im.crop((0, 0, 1002, 668)).convert("RGB")
            if place.own:  # no floor map: the pictures it's made of, before their toning
                fetch("Interface\\AdventureMap\\AdventureMapParchmentTile")
                t, s = list(place.own.tiles.values()), round(place.own.size)
                for file, x, y in zip(t[0::3], t[1::3], t[2::3]):
                    got = fetch(file)
                    if got:
                        im.paste(got.convert("RGB").resize((s, s)), (round(x), round(y)))
            d = ImageDraw.Draw(im)
            if place.lead and place.lead[1] == f:
                p = list(place.lead.values())[1:]
                d.line(list(zip(p[::2], p[1::2])), fill=(230, 160, 40), width=4)
            for n in pts:
                if n.f == f:
                    for m in n.to.values():
                        d.line((n.x, n.y, m.x, m.y), fill=(210, 40, 30), width=4)
            for n in pts:
                if n.f == f and n.door == n:
                    d.ellipse((n.x - 8, n.y - 8, n.x + 8, n.y + 8), fill=(60, 220, 90), outline=(0, 0, 0))
            for name, n in net.room.items():
                if n.f == f:
                    d.ellipse((n.x - 6, n.y - 6, n.x + 6, n.y + 6), fill=(255, 210, 0), outline=(0, 0, 0))
                    d.text((n.x + 9, n.y - 6), name, fill=(255, 255, 255), stroke_width=2, stroke_fill=(0, 0, 0))
            sheets.append(im)
        cols = 2 if len(sheets) > 1 else 1
        out = Image.new("RGB", (1002 * cols, 668 * ((len(sheets) + cols - 1) // cols)))
        for i, im in enumerate(sheets):
            out.paste(im, (i % cols * 1002, i // cols * 668))
        out.save(OUT.parent / f"places-{pid}.png")
        print(pid, place.own.art if place.own else place.art, len(floors), "floors,", len(list(net.room)), "rooms")
    print("client", c.version, "|", bad, "missing")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
