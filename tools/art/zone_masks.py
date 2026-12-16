#!/usr/bin/env python3
"""Each zone's real outline, feathered, as a mask for the replay's zone maps.

    set WOW_DIR=<the folder holding .build.info, e.g. ...\\World of Warcraft>
    python tools/art/zone_masks.py            # writes Art/replay/zone/<uiMapID>.tga
    python tools/art/zone_masks.py --sheet    # and a contact sheet in tools/out/art/

The replay draws a zone's map over its continent's. A plain rectangle showed
as a box (Winterspring, Searing Gorge, Loch Modan: Joe, 2026-12-16), so each
zone map is masked by its own land instead: the union of the zone's explored
area overlays (WorldMapOverlay), which between them cover the zone and none
of its neighbours. Read from the installed game, read only, like
tools/design/replay/assets.py. What ships is only a blurred 128 x 128 alpha
silhouette per zone, no picture; the game's art itself is never written.

Zones without overlays (the cities, the newer zones) keep Art/replay/soft.
The script prints the zones it made, for OUTLINE in ReplayDraw.lua. It
also writes tools/harness/zone_rects.lua: every zone's place on its
continent from the game's UiMapAssignment, which the replay's renders use
for zones the in-game capture (map_rects.lua) never covered.
"""

import io
import struct
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/design/replay"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import db2  # noqa: E402
from casc import Casc  # noqa: E402
from replay_art import edge, field  # noqa: E402

OUT = ROOT / "Art/replay/zone"
SIZE = 128            # the mask's side; stretched over the 1002 x 668 map
CLOSE = 15            # map pixels: gaps between overlays closed
GROW = 24             # map pixels the outline is pushed out before the feather
FEATHER = 14          # Gaussian radius in map pixels: the edge fades over about 4% of the width
CONTINENTS = (1414, 1415)
UIMAP, XART, OVERLAY, OVERLAY_TILE, ASSIGN = 1957206, 1957217, 1134579, 1957212, 1957219


def odd(n):
    return n | 1


def land(c, overlays, parts):
    """The union of a zone's overlays' alpha, 1002 x 668."""
    m = Image.new("L", (1024, 768))
    for _, v in overlays:
        x, y = v[4], v[5]
        for row, col, fid in parts.get(v[0], []):
            raw = c.get(fid)
            if not raw:
                continue
            t = Image.open(io.BytesIO(raw)).convert("RGBA").getchannel("A")
            at = (x + col * 256, y + row * 256)
            box = (at[0], at[1], at[0] + t.width, at[1] + t.height)
            m.paste(ImageChops.lighter(m.crop(box), t), at)
    return m.crop((0, 0, 1002, 668))


def outline(m):
    """Solid land, holes and gaps closed, feathered at its edge, inside the
    torn border's soft edge."""
    m = m.point(lambda v: 255 if v > 40 else 0)
    m = m.filter(ImageFilter.MaxFilter(odd(CLOSE))).filter(ImageFilter.MinFilter(odd(CLOSE)))
    # holes inside the land (a lake no overlay covers) are land too
    pad = Image.new("L", (m.width + 2, m.height + 2), 0)
    pad.paste(m, (1, 1))
    ImageDraw.floodfill(pad, (0, 0), 128)
    m = pad.crop((1, 1, m.width + 1, m.height + 1)).point(lambda v: 0 if v == 128 else 255)
    m = m.filter(ImageFilter.MaxFilter(odd(GROW)))
    m = m.filter(ImageFilter.GaussianBlur(FEATHER))
    soft = field(1002 // 6, 668 // 6, lambda x, y: edge(x, 0.14, 0.14) * edge(y, 0.14, 0.14)).resize((1002, 668))
    return ImageChops.multiply(m, soft).resize((SIZE, SIZE), Image.LANCZOS)


def rects(c, zones):
    """Each zone's rect on its continent, as GetMapRectOnMap gives it:
    the map's x runs along the world's -y, its y along -x."""
    fl = lambda u: struct.unpack("<f", struct.pack("<I", u))[0]
    reg = {}
    for _, v, _ in db2.rows(c.get(ASSIGN)):
        reg.setdefault(v[4], [fl(x) for x in v[2]])
    rows = []
    for z, on in zones:
        if z in reg and on in reg:
            x0, y0, _, x1, y1, _ = reg[on]
            a0, b0, _, a1, b1, _ = reg[z]
            rows.append((z, on, (y1 - b1) / (y1 - y0), (y1 - b0) / (y1 - y0), (x1 - a1) / (x1 - x0), (x1 - a0) / (x1 - x0)))
    out = ROOT / "tools/harness/zone_rects.lua"
    out.write_text("-- Every zone's place on its continent, from the game's UiMapAssignment\n"
                   "-- (tools/art/zone_masks.py). { child, parent, minX, maxX, minY, maxY }, as\n"
                   "-- map_rects.lua; the in-game capture there wins where it has a zone.\n"
                   "return {\n" + "".join("    { %d, %d, %.6f, %.6f, %.6f, %.6f },\n" % r for r in rows) + "}\n",
                   encoding="utf-8", newline="\n")
    return rows


def main():
    c = Casc()
    on = {z: v[2] for z, v, _ in db2.rows(c.get(UIMAP)) if v[2] in CONTINENTS and v[5] == 3}
    zones = sorted(on)
    rects(c, sorted(on.items()))
    art = {}
    for _, v, uimap in db2.rows(c.get(XART)):
        if v[0] == 0:
            art.setdefault(uimap, v[1])
    overlays, parts = {}, {}
    for oid, v, aid in db2.rows(c.get(OVERLAY)):
        overlays.setdefault(v[1], []).append((oid, v))
    for _, (row, col, layer, fid), oid in db2.rows(c.get(OVERLAY_TILE)):
        parts.setdefault(oid, []).append((row, col, fid))
    OUT.mkdir(parents=True, exist_ok=True)
    made = {}
    for z in zones:
        ov = overlays.get(art.get(z), [])
        if not ov:
            continue
        a = outline(land(c, ov, parts))
        im = Image.new("RGBA", a.size, (255, 255, 255, 0))
        im.putalpha(a)
        im.save(OUT / f"{z}.tga", compression="tga_rle")
        made[z] = im
    total = sum(p.stat().st_size for p in OUT.glob("*.tga"))
    print(len(made), "zones,", total // 1024, "KB; skipped (no overlays):", [z for z in zones if z not in made])
    print("OUTLINE = { " + ", ".join(f"[{z}] = true" for z in made) + " }")
    if "--sheet" in sys.argv:
        maps = ROOT / "tools/out/design/replay/assets"
        cols = 6
        sheet = Image.new("RGB", (cols * 170, (len(made) + cols - 1) // cols * 128), (40, 40, 90))
        for i, (z, im) in enumerate(made.items()):
            pic = maps / f"map{z}.jpg"
            base = Image.open(pic).convert("RGB").resize((167, 111)) if pic.exists() else Image.new("RGB", (167, 111), "grey")
            a = im.getchannel("A").resize((167, 111))
            tile = Image.composite(base, Image.new("RGB", base.size, (40, 40, 90)), a)
            at = (i % cols * 170, i // cols * 128)
            sheet.paste(tile, at)
            ImageDraw.Draw(sheet).text((at[0] + 3, at[1] + 112), str(z), fill="white")
        out = ROOT / "tools/out/art"
        out.mkdir(parents=True, exist_ok=True)
        sheet.save(out / "zone-masks.png")


if __name__ == "__main__":
    main()
