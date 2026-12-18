#!/usr/bin/env python3
"""The Atlas's lands (3.10): each zone's land, as its name's label point and
a coarse shape, so the Atlas's names sit wholly inside their own land.

    set WOW_DIR=<the folder holding .build.info>
    python tools/art/atlas_lands.py --game          # what ships: the game's own land shapes
    python tools/art/atlas_lands.py --trace <dir>   # mocks only: traced from map1414/1415.jpg
        both print AtlasMap.lua's AM.LANDS label points and AM.SHAPE grids

Joe, 3.9.0 test14: the Atlas's zone wash was "completely cursed". 3.10 tried
a political map (each land you travelled in its own ink); Joe dropped the
tint (2026-12-18: "Is that even necessary?"), so the lands keep the game's
print and only their names, days and one seal each go on it.

Where the land comes from:
  --game   the union of the zone's explored-area overlays, read from the
           installed game exactly as zone_masks.py does, but kept crisp.
  --trace  no game at hand (the cloud mocks): the core of each zone's outline
           (Art/replay/zone) seeds a watershed over the printed border lines
           of the continent's map art. Close, not exact: never ship it.
Nothing of the game's art ships: only a 32 x 32 grid of on/off cells per zone.
"""
import argparse, re, sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from skimage import filters, morphology
from skimage.segmentation import watershed

ROOT = Path(__file__).resolve().parents[2]
CONTINENTS = (1414, 1415)
CITY = {1453, 1454, 1455, 1456, 1457, 1458}
TW = 256                 # the land is sampled at this size
GRID = 32                # the label check's land map, cells per side


def rects():
    out = {}
    for line in (ROOT / "tools/harness/zone_rects.lua").read_text().splitlines():
        m = re.match(r"\s*\{\s*(\d+),\s*(\d+),\s*([\d.]+),\s*([\d.]+),\s*([\d.]+),\s*([\d.]+)", line)
        if m:
            z, c = int(m[1]), int(m[2])
            out[z] = (c, *map(float, m.groups()[2:]))
    return out


def trace(art, C, R):
    im = np.asarray(Image.open(art).convert("RGB")).astype(float) / 255
    H, W = im.shape[:2]
    land = filters.gaussian(im[..., 0] - im[..., 2], 1.5) > 0.30
    land[:, :300] = False; land[:, 720:] = False; land[:8] = False; land[660:] = False
    if C == 1414:
        land[:46] = False; land[626:] = False; land[:62, :392] = False                  # the torn frame touches Teldrassil and Tanaris
    land = morphology.opening(land, morphology.disk(2))
    land = morphology.remove_small_objects(land, max_size=300)
    land = ndi.binary_fill_holes(morphology.closing(land, morphology.disk(3)))
    dark = filters.gaussian(1 - im.mean(2), 1.2)
    rbv = filters.gaussian(im[..., 0] - im[..., 2], 1.0)
    dark[rbv < 0.22] = dark.min()
    ids, fields = [], []
    for z, (c, x0, x1, y0, y1) in sorted(R.items()):
        p = ROOT / f"Art/replay/zone/{z}.tga"
        if c != C or z in CITY or not p.exists():
            continue
        a = np.asarray(Image.open(p).split()[-1]).astype(float) / 255
        w, h = max(1, round((x1 - x0) * W)), max(1, round((y1 - y0) * H))
        sm = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)) / 255
        f = np.zeros((H, W)); X0, Y0 = round(x0 * W), round(y0 * H)
        ys, xs = slice(max(0, Y0), min(H, Y0 + h)), slice(max(0, X0), min(W, X0 + w))
        f[ys, xs] = sm[ys.start - Y0:ys.stop - Y0, xs.start - X0:xs.stop - X0]
        ids.append(z); fields.append(f)
    F = np.stack(fields)
    best, top, second = F.argmax(0), F.max(0), np.sort(F, 0)[-2]
    mk = np.where((top > 0.92) & (second < 0.35) & land, best + 1, 0)
    for i in range(len(ids)):
        c = ndi.binary_erosion(mk == i + 1, iterations=4)
        l, n = ndi.label(c)
        mk[mk == i + 1] = 0
        if n:
            mk[l == 1 + int(np.argmax(ndi.sum(c, l, range(1, n + 1))))] = i + 1
    comp, _ = ndi.label(land)                                    # only land a zone's core stands on
    land &= np.isin(comp, np.unique(comp[mk > 0])) & (comp > 0)
    lab = watershed(dark, mk, mask=land)
    return lab, ids, (W, H)


def land(z, zm, rect, W, rng):
    """zm: the zone's land as floats over its own map (any size, 0..1).
    Returns the label point in the zone's 0..1 and the land's shape grid."""
    _, x0, x1, y0, y1 = rect
    zm = np.asarray(Image.fromarray((np.clip(zm, 0, 1) * 255).astype(np.uint8)).resize((TW, TW), Image.LANCZOS)) / 255
    px = TW / max(1.0, ((x1 - x0) * W + (y1 - y0) * W * 668 / 1002) / 2)   # sample px per continent map px
    fill = np.clip((zm - 0.5) * 2.2 * px + 0.5, 0, 1)
    inside = fill > 0.5
    dm = ndi.distance_transform_edt(np.pad(inside, 1))[1:-1, 1:-1]   # the rect's edge is not land's middle
    ly, lx = np.unravel_index(np.argmax(dm), dm.shape)
    # a coarse map of the land (GRID x GRID cells, row by row, as hex) so
    # labels can check they sit on their own land
    c = TW // GRID
    cells = inside.reshape(GRID, c, GRID, c).mean((1, 3)) > 0.6
    bits = "".join("1" if v else "0" for v in cells.reshape(-1))
    shape = "".join("%x" % int(bits[i:i + 4], 2) for i in range(0, len(bits), 4))
    return (lx + 0.5) / TW, (ly + 0.5) / TW, shape


def from_trace(art, R, rng):
    points = {}
    for C in CONTINENTS:
        lab, ids, (W, H) = trace(Path(art) / f"map{C}.jpg", C, R)
        for i, z in enumerate(ids):
            m = lab == i + 1
            m |= ndi.binary_fill_holes(m) & (lab == 0)        # lakes and specks the print left unseeded
            _, x0, x1, y0, y1 = R[z]
            l, n = ndi.label(m)                                 # one piece
            if n > 1:
                m = l == 1 + int(np.argmax(ndi.sum(m, l, range(1, n + 1))))
            if m.sum() < 40:
                continue
            sm = ndi.gaussian_filter(m.astype(float), 0.8)
            yy, xx = np.mgrid[0:668, 0:1002].astype(float)      # the zone's own map, sampled from the continent
            cx = x0 * W + (xx + 0.5) / 1002 * (x1 - x0) * W - 0.5
            cy = y0 * H + (yy + 0.5) / 668 * (y1 - y0) * H - 0.5
            zm = ndi.map_coordinates(sm, [cy, cx], order=3, mode="constant", cval=0)
            points[z] = land(z, zm, R[z], W, rng)
    return points


def from_game(R, rng):
    import zone_masks as ZM                                     # the game's overlays (casc, db2)
    from PIL import ImageFilter, ImageDraw
    c = ZM.Casc()
    art = {}
    for _, v, uimap in ZM.db2.rows(c.get(ZM.XART)):
        if v[0] == 0:
            art.setdefault(uimap, v[1])
    overlays, parts = {}, {}
    for oid, v, aid in ZM.db2.rows(c.get(ZM.OVERLAY)):
        overlays.setdefault(v[1], []).append((oid, v))
    for _, (row, col, layer, fid), oid in ZM.db2.rows(c.get(ZM.OVERLAY_TILE)):
        parts.setdefault(oid, []).append((row, col, fid))
    points = {}
    for z, r in sorted(R.items()):
        if r[0] not in CONTINENTS or z in CITY or not overlays.get(art.get(z)):
            continue
        m = ZM.land(c, overlays[art[z]], parts).point(lambda v: 255 if v > 40 else 0)
        m = m.filter(ImageFilter.MaxFilter(ZM.odd(ZM.CLOSE))).filter(ImageFilter.MinFilter(ZM.odd(ZM.CLOSE)))
        pad = Image.new("L", (m.width + 2, m.height + 2), 0)    # lakes inside are land
        pad.paste(m, (1, 1))
        ImageDraw.floodfill(pad, (0, 0), 128)
        m = pad.crop((1, 1, m.width + 1, m.height + 1)).point(lambda v: 0 if v == 128 else 255)
        zm = ndi.gaussian_filter(np.asarray(m).astype(float) / 255, 0.8)
        points[z] = land(z, zm, r, 1002, rng)
    return points


def main():
    ap = argparse.ArgumentParser()
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--game", action="store_true")
    g.add_argument("--trace")
    a = ap.parse_args()
    R, rng = rects(), np.random.default_rng(11)
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    points = from_game(R, rng) if a.game else from_trace(a.trace, R, rng)
    print("-- AM.LANDS label points")
    for z in sorted(points):
        print("    [%d] = { %.3f, %.3f }," % (z, *points[z][:2]))
    print("-- AM.SHAPE")
    for z in sorted(points):
        print('    [%d] = "%s",' % (z, points[z][2]))
    print(len(points), "lands")


if __name__ == "__main__":
    main()
