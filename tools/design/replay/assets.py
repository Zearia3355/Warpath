"""Real map art and sounds for the replay mock, read from the installed game (read only).

    python tools/design/replay/assets.py

Writes tools/out/design/replay/assets/ (git-ignored). Blizzard's files: for local mocks
only, never committed, shared or shipped. In the game Warpath asks the client for them.
"""
import io
import json
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import db2  # noqa: E402
from casc import Casc  # noqa: E402

OUT = Path(__file__).resolve().parents[3] / "tools/out/design/replay/assets"
SOUNDS = dict(
    axe=567668, sword=567894, axehit=567661, mace=567787, dagger=567702, execute=567983, eviscerate=569637,
    rend=568003, wardrum=567275, bellhorde=565853, belltribal=566027, bellscourge=566254, gong=565564,
    hardcore=5347804, orcdeath=541234, taurendeath=542895, deathcoil=568670, fear=567950,
    flagally=569200, flaghorde=568165, capally=569543, caphorde=568959, winally=569678, winhorde=568480,
    zephorn=566719, teleport=569735, resurrect=568667, horn=566726, thunder=569222, warhorn=1030922, adv1=3748668, adv2=3748828)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    c = Casc()
    print("client", c.version)
    art = {}
    for _, v, uimap in db2.rows(c.get(1957217)):
        if v[0] == 0:
            art.setdefault(uimap, v[1])
    tiles, overlays, parts = {}, {}, {}
    for _, (row, col, layer, fid), aid in db2.rows(c.get(1957210)):
        if layer == 0:
            tiles.setdefault(aid, []).append((row, col, fid))
    for oid, v, aid in db2.rows(c.get(1134579)):
        overlays.setdefault(v[1], []).append((oid, v[2], v[3], v[4], v[5]))
    for _, (row, col, layer, fid), oid in db2.rows(c.get(1957212)):
        parts.setdefault(oid, []).append((row, col, fid))

    def pic(fid):
        raw = c.get(fid)
        return Image.open(io.BytesIO(raw)).convert("RGBA") if raw else None

    for uimap, aid in sorted(art.items()):
        if aid not in tiles:
            continue
        w, h = (max(t[1] for t in tiles[aid]) + 1) * 256, (max(t[0] for t in tiles[aid]) + 1) * 256
        im = Image.new("RGBA", (w, h))
        for row, col, fid in tiles[aid]:
            t = pic(fid)
            if t:
                im.paste(t, (col * 256, row * 256))
        for oid, _, _, x, y in overlays.get(aid, []):
            for row, col, fid in parts.get(oid, []):
                t = pic(fid)
                if t:
                    im.alpha_composite(t, (x + col * 256, y + row * 256)) if x + col * 256 < w and y + row * 256 < h else None
        im = im.crop((0, 0, 1002, 668)) if w == 1024 else im
        im.convert("RGB").save(OUT / f"map{uimap}.jpg", quality=84)
        print(uimap, aid, im.size, len(overlays.get(aid, [])), end="; ")
    print()
    pic(136441).save(OUT / "poi.png")      # Interface/Minimap/POIIcons: 14 to a row, 18 px
    for name, fid in SOUNDS.items():
        raw = c.get(fid)
        if raw and raw[:4] == b"OggS":
            (OUT / f"{name}.ogg").write_bytes(raw)
        print(name, raw and len(raw), end="; ")
    (OUT / "sounds.json").write_text(json.dumps(SOUNDS))


main()
