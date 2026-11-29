"""Export the book art as the textures the addon ships, and compare the ways of packing it.

    python tools/art/export.py            # draw, compare, and write the shipped textures to Art/book/
    python tools/art/export.py --compare  # also rebuild the comparison in tools/out/book-art/

Run from the repo root. The shipped files are the ones `LAYOUT` names; `compose.py` and the
harness's `ArtTextures` test read the same table.
"""
import json
import os
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat

sys.path.insert(0, str(Path(__file__).resolve().parent))
import book  # noqa: E402
import kit4  # noqa: E402
import atlas  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "Art" / "book"
OUT = ROOT / "tools" / "out" / "book-art-v4"
FW, FH = book.ART[2] - book.ART[0], book.ART[3] - book.ART[1]     # 1062 x 704

# ------------------------------------------------------------------ the shipped layout
# One 1024x1024 sheet at 1:1. The art (1062x704: the 1056x696 frame plus 6 px right and 8 px below
# for the corners' shadows) fills the sheet's top 704 rows with its first 1024 columns; the last
# 38 columns are cut into three pieces stacked side by side in the spare rows below. Each piece
# carries a 2 px apron of its neighbours' pixels, so bilinear filtering at a seam samples the
# real neighbour, never another piece. `src` is the piece's rect in the 1062x704 art and
# `at` is where that rect sits on the sheet (the apron is around it).
APRON = 2
STRIP_X = 1024
PIECES = [dict(name="main", src=(0, 0, 1024, 704), at=(0, 0))]
for i, (y0, y1) in enumerate(((0, 235), (235, 470), (470, 704))):
    PIECES.append(dict(name="edge%d" % (i + 1), src=(STRIP_X, y0, FW, y1),
                       at=(APRON + i * (FW - STRIP_X + 2 * APRON + 4), 708 + APRON)))

LAYOUT = {
    "book.tga": dict(size=(1024, 1024), what="the book background: leather, rule, corners, page stack, "
                     "parchment and burn, 1062x704 px at 1:1 (the 880x580 frame at 1.2 px per unit, "
                     "plus 6 px right and 8 px below for the corners' shadows)",
                     pieces=PIECES),
    # 9-slices: `rect` is the shape's own edge, `margin` px in from each side of the texture (anchor it on
    # the box that casts the shadow); `slice` is where to cut the texture (corners slice x slice).
    "book-shadow.tga": dict(size=(256, 256), margin=48, slice=104,
                            what="the book's drop shadow: the leather's rounded rect (radius 16) offset 6,10 "
                                 "and 4 px taller, blur 12, colour (8,3,1) at 80%"),
    "sheet-shadow.tga": dict(size=(64, 64), margin=16, slice=26,
                             what="the inset sheet's soft shadow: the sheet's rect offset 2,3, colour (60,30,10) "
                                  "at 130/255, blur 3"),
    "map-mask.tga": dict(size=(128, 128), slice=56,
                         what="the map pictures' soft mask: a rounded rect inset 10 px across and 8 down, radius 18, "
                              "blur 7; white = shown"),
}
BUDGET = 4 * 1024 * 1024          # all of Art/book together


# ------------------------------------------------------------------ the frame, drawn once
def frame_rgba(fresh=False):
    cache = OUT / "frame.png"
    if cache.exists() and not fresh:
        return Image.open(cache).convert("RGBA")
    full = kit4.build_rgba()          # book v4 (3.8.5-test7); book.book_rgba() was test6's
    alpha = full.getchannel("A")
    inside = Image.new("L", full.size, 0)
    ImageDraw.Draw(inside).rectangle((book.ART[0], book.ART[1], book.ART[2] - 1, book.ART[3] - 1), fill=255)
    spill = ImageChops.multiply(alpha, ImageChops.invert(inside)).point(lambda v: 255 if v > 2 else 0).getbbox()
    assert not spill, "art outside book.ART: %s" % (spill,)
    fr = full.crop(book.ART)
    OUT.mkdir(parents=True, exist_ok=True)
    fr.save(cache)
    return fr


# ------------------------------------------------------------------ packing
def with_apron(frame, src, apron):
    """`src` cut from the frame with `apron` px of real neighbours, edge pixels repeated at the frame's edge."""
    x0, y0, x1, y1 = src
    w, h = x1 - x0 + 2 * apron, y1 - y0 + 2 * apron
    out = Image.new("RGBA", (w, h))
    px, po = frame.load(), out.load()
    for y in range(h):
        sy = min(FH - 1, max(0, y0 - apron + y))
        for x in range(w):
            po[x, y] = px[min(FW - 1, max(0, x0 - apron + x)), sy]
    return out


def pack_sheet(frame, pieces, size):
    sheet = Image.new("RGBA", size, (0, 0, 0, 0))
    for p in pieces:
        if p["name"] == "main":
            x0, y0, x1, y1 = p["src"]
            sheet.paste(frame.crop(p["src"]), p["at"])
            # repeat the main block's last row below it, so filtering never reads the empty gap
            sheet.paste(frame.crop((x0, y1 - 1, x1, y1)).resize((x1 - x0, 2)), (p["at"][0], p["at"][1] + y1 - y0))
        else:
            sheet.paste(with_apron(frame, p["src"], APRON), (p["at"][0] - APRON, p["at"][1] - APRON))
    return sheet


def unpack_sheet(sheet, pieces):
    """What the game draws: each piece's rect of the sheet placed at its rect in the frame."""
    fr = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    for p in pieces:
        x0, y0, x1, y1 = p["src"]
        ax, ay = p["at"]
        fr.paste(sheet.crop((ax, ay, ax + x1 - x0, ay + y1 - y0)), (x0, y0))
    return fr


def option_d(frame):
    """One 1024 sheet, 1:1, the right-edge strip folded into the spare rows (shipped)."""
    sheet = pack_sheet(frame, PIECES, (1024, 1024))
    return {"book.tga": sheet}, unpack_sheet(sheet, PIECES)


def option_a(frame):
    """Two 1024 sheets, the left and right halves, each cropped by texcoords (2 px overlap at the gutter)."""
    half = FW // 2
    L = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0)); L.paste(frame.crop((0, 0, half + 2, FH)), (0, 0))
    R = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0)); R.paste(frame.crop((half - 2, 0, FW, FH)), (0, 0))
    back = Image.new("RGBA", (FW, FH))
    back.paste(L.crop((0, 0, half, FH)), (0, 0))
    back.paste(R.crop((2, 0, 2 + FW - half, FH)), (half, 0))
    return {"book-left.tga": L, "book-right.tga": R}, back


def option_b(frame):
    """One 1024 sheet with the frame shrunk to 1024 wide, stretched back up 3% in game."""
    k = 1024 / FW
    w, h = 1024, round(FH * k)
    sheet = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    sheet.paste(frame.resize((w, h), Image.LANCZOS), (0, 0))
    back = sheet.crop((0, 0, w, h)).resize((FW, FH), Image.BILINEAR)     # the GPU's filter
    return {"book-scaled.tga": sheet}, back


def seamless(tile):
    """Cross-fade a square with itself rolled by half, so it tiles without a seam."""
    w, h = tile.size
    rolled = ImageChops.offset(tile, w // 2, h // 2)
    m = Image.new("L", (w, h))
    m.putdata([int(255 * min(1.0, 2.2 * min(x, w - 1 - x, y, h - 1 - y) / (w / 2)))
               for y in range(h) for x in range(w)])
    return Image.composite(tile, rolled, m)


def option_c(frame):
    """A leather-and-edges frame plus a tiling parchment. Drawn by re-running the book with every
    piece of paper cut from one seamless 512 px tile, so the look (repeats) can be judged; the
    files are the border band, the tile and a quarter-size wash for the burn and the gutter."""
    T = 512 * book.S
    tile = seamless(book.parchment(T, T, book.PAPER, book.SEED + 900))
    orig = book.parchment

    def tiled(w, h, base, seed):
        out = Image.new("RGB", (w, h))
        for y in range(0, h, T):
            for x in range(0, w, T):
                out.paste(tile, (x, y))
        return out
    book.parchment = tiled
    try:
        lo, hi = 64, 192
        full = book.unmatte(book.build_book((lo,) * 3, False), book.build_book((hi,) * 3, False), lo, hi)
    finally:
        book.parchment = orig
    back = full.crop(book.ART)
    # what would ship: the band outside the parchment's inner box, the tile, and the wash
    ix0, iy0, ix1, iy1 = 62, 54, FW - 62, FH - 54
    band = {"c-top.tga": back.crop((0, 0, FW, iy0)), "c-bottom.tga": back.crop((0, iy1, FW, FH)),
            "c-left.tga": back.crop((0, iy0, ix0, iy1)), "c-right.tga": back.crop((ix1, iy0, FW, iy1))}
    files = dict(band)
    files["c-paper.tga"] = tile.resize((512, 512), Image.LANCZOS).convert("RGB")
    files["c-wash.tga"] = back.crop((ix0, iy0, ix1, iy1)).resize((256, 256), Image.BOX)
    return files, back


# ------------------------------------------------------------------ files and checks
def save_all(files, folder):
    """Each file as TGA, RLE TGA and Pillow's BLP; returns {format: total bytes} and BLP readbacks."""
    folder.mkdir(parents=True, exist_ok=True)
    sizes = {"tga": 0, "tga_rle": 0, "blp": 0}
    blp_back = {}
    for name, im in files.items():
        stem = name[:-4]
        p = folder / (stem + ".tga"); im.save(p); sizes["tga"] += p.stat().st_size
        p = folder / (stem + "-rle.tga"); im.save(p, compression="tga_rle"); sizes["tga_rle"] += p.stat().st_size
        p = folder / (stem + ".blp")
        try:
            q = im.convert("RGBA").quantize(256, method=Image.Quantize.FASTOCTREE)
            q.save(p, blp_version="blp2")
            sizes["blp"] += p.stat().st_size
            blp_back[name] = Image.open(p).convert("RGBA")
        except Exception as e:      # noqa: BLE001
            sizes["blp"] = "failed: %s" % e
    return sizes, blp_back


def flat(im, bg=(40, 30, 24)):
    base = Image.new("RGBA", im.size, bg + (255,))
    return Image.alpha_composite(base, im.convert("RGBA")).convert("RGB")


def diff_stats(a, b):
    d = ImageChops.difference(flat(a), flat(b))
    st = ImageStat.Stat(d)
    mx = max(hi for lo, hi in d.getextrema())
    return sum(st.mean) / 3, mx


CROPS = [("top-left corner", (0, 0, 260, 170)), ("gutter, head", (400, 0, 660, 170)),
         ("right edge, the folded strip", (886, 150, 1062, 320)), ("bottom-right corner", (802, 534, 1062, 704)),
         ("page", (180, 260, 440, 430))]


def comparison(frame, backs, path):
    """Rows: the reference, then each option as the game would draw it; columns: crops at 100%."""
    rows = [("reference (the frame as drawn)", frame)] + backs
    lab = 18
    cw = sum(c[1][2] - c[1][0] for c in CROPS) + 8 * (len(CROPS) - 1)
    ch = max(c[1][3] - c[1][1] for c in CROPS)
    sheet = Image.new("RGB", (cw, len(rows) * (ch + lab + 8)), (24, 20, 16))
    d = ImageDraw.Draw(sheet)
    y = 0
    for name, im in rows:
        d.text((4, y + 3), name, fill=(230, 210, 170))
        x = 0
        for _, box in CROPS:
            sheet.paste(flat(im.crop(box)), (x, y + lab))
            x += box[2] - box[0] + 8
        y += ch + lab + 8
    sheet.save(path)


# ------------------------------------------------------------------ small pieces
def nine_slice_shadow(size, margin, blur, colour, strength):
    """A soft shadow for a rectangle that fills the texture minus `margin`, ready to 9-slice."""
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rectangle((margin, margin, size - 1 - margin, size - 1 - margin), fill=strength)
    m = m.filter(ImageFilter.GaussianBlur(blur))
    out = Image.new("RGBA", (size, size), colour + (0,))
    out.putalpha(m)
    return out


def book_shadow():
    """The book's drop shadow: the leather's rounded rect, blur 12, colour (8,3,1), 80%. Anchor the
    shape's edge (`margin` px in from each side) on the cover rect moved by DROP's offset and grow."""
    size, margin, r = 256, LAYOUT["book-shadow.tga"]["margin"], book.DROP["radius"]
    m = Image.new("L", (size * 2, size * 2), 0)
    ImageDraw.Draw(m).rounded_rectangle((margin * 2, margin * 2, (size - margin) * 2 - 1, (size - margin) * 2 - 1),
                                        r * 2, fill=255)
    m = m.filter(ImageFilter.GaussianBlur(book.DROP["blur"] * 2)).resize((size, size), Image.LANCZOS)
    m = m.point(lambda v: int(v * book.DROP["alpha"]))
    out = Image.new("RGBA", (size, size), book.DROP["colour"] + (0,))
    out.putalpha(m)
    return out


def map_mask():
    """The canon's soft rounded mask: inset 10 px across and 8 down, radius 18, blur 7 (as the design
    renders made it). White = shown. It's 128 px square, so a picture of any size uses it as a 9-slice
    or as four corner quarters; stretched whole, the corners would stretch with it."""
    size = 128
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle((10, 8, size - 10, size - 8), 18, fill=255)
    m = m.filter(ImageFilter.GaussianBlur(7))
    out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out.putalpha(m)
    return out


def write_shipped(frame):
    ART.mkdir(parents=True, exist_ok=True)
    files = {"book.tga": option_d(frame)[0]["book.tga"], "book-shadow.tga": book_shadow(),
             "sheet-shadow.tga": nine_slice_shadow(64, LAYOUT["sheet-shadow.tga"]["margin"], 3, (60, 30, 10), 130), "map-mask.tga": map_mask()}
    for name, im in files.items():
        assert im.size == LAYOUT[name]["size"], name
        im.save(ART / name, compression="tga_rle")
    book_canvas = Image.new("RGBA", (book.W, book.H), (0, 0, 0, 0))
    book_canvas.paste(frame, (book.ART[0], book.ART[1]))
    info = atlas.write(ART, book_canvas)
    names = list(files) + ["chrome.tga", "print.tga"]
    total = sum((ART / n).stat().st_size for n in names)
    for n in names:
        print("  Art/book/%-18s %9d bytes" % (n, (ART / n).stat().st_size))
    print("  total %d bytes (budget %d)" % (total, BUDGET))
    assert total <= BUDGET
    write_manifest(info, {n: (ART / n).stat().st_size for n in names}, book_canvas)
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "rects.json").write_text(json.dumps(dict(
        chrome=dict(size=info["chrome"][0], rects=info["chrome"][1],
                    at={n: m["at"] for n, _, m in info["chrome"][2]}),
        print=dict(size=info["print"][0], rects=info["print"][1]), safe=info["safe"]), indent=1))


def write_manifest(info, sizes, book_canvas):
    """Art/book/MANIFEST.md: every file, every piece, where it goes. The kit (Book.lua) builds from it."""
    U = atlas.ux
    V = atlas.uy
    L = []
    w = L.append
    w("# Art/book: manifest (3.8.5-test7, book v4)")
    w("")
    w("Written by `tools/art/export.py`; do not edit by hand. Regenerate with `python tools/art/export.py --fresh`.")
    w("Repo-only: `.pkgmeta` and `tools/install.ps1` leave this file out of the addon.")
    w("")
    w("## Units")
    w("")
    w("- **px**: design-canvas pixels (1092x748), the px the page specs and `Book.X`/`Book.Y` use. The book's "
      "top-left is at px (20.5, 40.4); 1.2 px a UI unit.")
    w("- **units**: UI units from the book's top-left, x right and y **down** (pass `-y` to `SetPoint`, as "
      "`Book.Y` does). `units = (px - 20.5) / 1.2` across, `(px - 40.4) / 1.2` down.")
    w("- Every texture is drawn **1:1**: a texture pixel is a canvas px, so a piece w px wide is w/1.2 units wide.")
    w("- Texcoords are `left, right, top, bottom` for `SetTexCoord`.")
    w("")
    w("## Files")
    w("")
    w("| File | Pixels | Bytes | What |")
    w("|---|---|---|---|")
    dims = {"book.tga": (1024, 1024), "book-shadow.tga": (256, 256), "sheet-shadow.tga": (64, 64),
            "map-mask.tga": (128, 128), "chrome.tga": info["chrome"][0], "print.tga": info["print"][0]}
    what = {"book.tga": "the book: cover, tooling, cast corners, seven frayed leaves, paper, printed border, light",
            "book-shadow.tga": "the book's drop shadow, 9-slice (unchanged from test6)",
            "sheet-shadow.tga": "the old inset sheet's shadow, 9-slice (unchanged; the approved pages use the printed frame instead)",
            "map-mask.tga": "the map pictures' soft mask (unchanged)",
            "chrome.tga": "tabs, top corners as overlays, close, page arrows, checkbox, switch, scroll bar (32-bit RLE, BLEND)",
            "print.tga": "the printed in-page frame and the four emblems, each as a MOD layer and an ADD layer"}
    for n in sizes:
        w("| `%s` | %d x %d | %d | %s |" % (n, dims[n][0], dims[n][1], sizes[n], what[n]))
    w("| **total** | | **%d** | test6's `Art/book/` was 2,506,385 bytes |" % sum(sizes.values()))
    w("")
    w("All are 32-bit RLE TGA with power-of-two sides, the format the probe proved Forever loads.")
    w("")
    # ---------------------------------------------------------------- the book
    w("## book.tga")
    w("")
    w("Anchoring is **unchanged from test6**, so `Book.Art` and `Book.Parchment` work as they are: the art is "
      "1062 x 704 px with its top-left at canvas px (18, 40), i.e. units (%s, %s) from the book's top-left, "
      "packed as four pieces:" % (U(18), V(40)))
    w("")
    w("| Piece | Rect in the art (x0, y0, x1, y1) | At on the sheet | Texcoords | Size, units |")
    w("|---|---|---|---|---|")
    for p in PIECES:
        x0, y0, x1, y1 = p["src"]
        w("| %s | %d, %d, %d, %d | %d, %d | %s | %.3f x %.3f |" % (p["name"], x0, y0, x1, y1, p["at"][0], p["at"][1],
                                                               atlas.tc((p["at"][0], p["at"][1], x1 - x0, y1 - y0), (1024, 1024)),
                                                               (x1 - x0) / 1.2, (y1 - y0) / 1.2))
    w("")
    safe = info["safe"]
    px0, py0, px1, py1 = safe["page"]
    w("### The page block (changed from test6)")
    w("")
    w("The approved book shows 1.5x the cover, so the top leaf is smaller than test6's: **page rect px (%d, %d) to "
      "(%d, %d)**, units x %s to %s, y %s to %s (test6: px 60 to 1032 across, 74 to 702 down). The gutter is still "
      "x 546 (units %s). The cover's outer edge is unchanged: px (22, 44) to (1070, 733)." %
      (px0, py0, px1, py1, U(px0), U(px1), V(py0), V(py1), U(546)))
    w("")
    w("The seven fanned leaves lie **outside** the page rect only: at most about 17 px to the sides and 25 px "
      "below at the outer foot corners (to about y 724; 12 px at mid-foot). They never come over the page.")
    w("")
    w("### Safe content rects")
    w("")
    w("Where text, rows and in-page frames may sit without touching the frayed edge or the spine's shadow. "
      "Measured on the shipped art: in from each page edge to where the worn band round the deckle is under 4%% "
      "along that whole edge; in from the gutter to where its shadow darkens the paper by under %d%%. Right and "
      "bottom edges are exclusive." % round(atlas.SPINE * 100))
    w("")
    w("| Page | px x0, y0, x1, y1 | units x0, y0, x1, y1 (y down) | Size, units |")
    w("|---|---|---|---|")
    for side in ("left", "right"):
        r = safe[side]
        w("| %s | %d, %d, %d, %d | %s, %s, %s, %s | %.2f x %.2f |" % (side, r["x0"], r["y0"], r["x1"], r["y1"],
                                                                     U(r["x0"]), V(r["y0"]), U(r["x1"]), V(r["y1"]),
                                                                     (r["x1"] - r["x0"]) / 1.2, (r["y1"] - r["y0"]) / 1.2))
    w("")
    w("- Edge zone: %d px at the outer sides, %d px at the head, %d px at the foot (the deckle wobbles about 4 px; "
      "the worn band does the rest)." % (safe["left"]["x0"] - px0, safe["left"]["y0"] - py0, py1 - safe["left"]["y1"]))
    w("- Spine: %d px each side of x 546. The shadow's strength by distance from the gutter (share of the way to "
      "(60,28,10)): %s. Text set closer than the safe rect sits in visible shadow; the approved mocks run text "
      "columns to x 510 / from x 586 (18%% / 14%%), which is a layout choice, not art." %
      (safe["left"]["spine_clear"], ", ".join("%d px %d%%" % (d, round(atlas.gutter_dark(d) * 100))
                                              for d in (30, 36, 40, 44, 50, 55))))
    w("- The book's own **printed border** (tone-on-tone double rule, lozenges, corner medallions) runs 15 px "
      "inside each page edge and 22 px either side of the gutter: px x %d to %d and %d to %d, y %d to %d (its "
      "outer rule; the inner rule 4 px further in). A printed in-page frame laid along the safe rect's edge "
      "sits over that border's outer rule; inset it 9 px further (px x 90 / y 96 and in) to keep the two apart." %
      (px0 + 15, 546 - 22, 546 + 22, px1 - 15, py0 + 15, py1 - 15))
    tone = atlas.page_tone(book_canvas, safe)
    w("- The paper's average inside the safe rects is **%s** (0-255). `Book.PAGE_TONE` is test6's (226,161,78): "
      "re-measure the map print's fit against this paper." % (tone,))
    w("- The approved footer row (chrome round 5): centred on y 676, controls 661 to 691; page content ends by "
      "y 654. That row is inside the safe rect (it ends at y %d)." % safe["left"]["y1"])
    w("")
    # ---------------------------------------------------------------- chrome
    size, rects, lst = info["chrome"]
    w("## chrome.tga (%d x %d, BLEND)" % size)
    w("")
    w("Each piece's own rect on the sheet (a 2 px apron of its edge pixels surrounds it, so stretching and "
      "filtering never read a neighbour). **At** is where the piece's top-left goes, in px, relative to its "
      "anchor; shadows are inside the piece (alpha), so draw it whole.")
    w("")
    w("| Piece | Rect x, y, w, h | Texcoords | Size, units | Anchor | At (px) | Notes |")
    w("|---|---|---|---|---|---|---|")
    for name, im, meta in lst:
        x, y, ww, hh = rects[name]
        note = []
        if "canvas" in meta:
            note.append("canvas px %d, %d" % meta["canvas"])
        if "tone" in meta:
            note.append("field = paper %s" % (meta["tone"],))
        if "slice" in meta:
            note.append("9-slice, cut %d" % meta["slice"])
        if "caps" in meta:
            note.append("3-slice, caps %d" % meta["caps"])
        w("| %s | %d, %d, %d, %d | %s | %.2f x %.2f | %s | %d, %d | %s |" % (
            name, x, y, ww, hh, atlas.tc((x, y, ww, hh), size), ww / 1.2, hh / 1.2, meta["anchor"], meta["at"][0],
            meta["at"][1], "; ".join(note)))
    w("")
    w("How each is used (the approved mock's geometry, chrome round 5 on book v4):")
    w("")
    w("- **Tabs**: five, each 111 px wide (92 units) at x 65-175, 183-293, 301-411, 813-923, 931-1041. An unchosen "
      "tab (`tab-off`, `tab-hover`) is cut at y 45, the cover's top edge, so it reads as tucked behind the cover; "
      "hover is 4 px taller. The chosen tab uses its own `tab-on-<name>` (its field is the paper's tone under it) "
      "and runs down over the cover to y 78, its foot fading out so the page shows through. Draw order: unchosen "
      "tabs, the book, the chosen tab, then `corner-tl` and `corner-tr` over it. Keep one hit rect per tab whatever its state: "
      "the unchosen tab's visible rect, px x0 to x0 + 111, y 18 to 45 (92 x 22.5 units). Labels (font strings, Friz 17 px = 14.17 units): chosen, ink (40,22,8) no "
      "shadow, set twice 0.6 px apart, baseline at y 33; unchosen (232,184,96) with a (10,3,0) shadow offset "
      "1,1 px, baseline y 42; hover (255,238,160), baseline y 38. Centred on the tab.")
    w("- **Top corners** (`corner-tl`, `corner-tr`): exactly the book's own top corner pieces with their outline and "
      "cast shadow, for drawing over a chosen tab at the canvas px given. They match book.tga there (within 18/255). "
      "Their shadow reaches a few px into the page's edge zone, never into the safe rects.")
    w("- **Close**: the cast close, box px (1046, 37) to (1080, 69): `close-normal` as normal texture, "
      "`close-pushed` as pushed, `close-highlight` as the highlight (ADD). The mock shows only the normal state; "
      "pushed (darker field, X 1 px down-right) and highlight (a warm glow) are Claude's calls.")
    w("- **Page arrows**: roundels of radius 11 px centred on the footer row (y 676), at page x0 + 18 and x1 - 18 "
      "(px 89 and 1003 on v4). Labels Friz 17 px in ink (46,28,10), rubric (122,31,15) on hover, starting 17 px "
      "from the centre, baseline y 682. `disabled` has no shadow.")
    w("- **Checkbox**: the 16 px box; `check-tick` goes over it when checked. Label Friz 17 px ink, 26 px right of "
      "the box's left edge.")
    w("- **Switch**: `switch-frame` 9-sliced (cut 8) round both halves, 3 px padding: outer size = halves + 8 px "
      "wide (2 px between halves) x 30 px. Each half is 24 px tall, as wide as its label x 1.12 + 26 px. The "
      "chosen half is `switch-well` (label (255,214,104), shadow (6,1,0), baseline 6 px above its foot); the "
      "other `switch-pillow` / `-hover` (label (206,164,96) / (246,206,118), baseline 7 px above its foot). "
      "Both are drawn 160 px wide: crop the middle to fit (caps given), stretch only past 160.")
    w("- **Scroll bar**: `scroll-groove` is drawn for a bar from its top finial's tip (y top) to the bottom "
      "finial's tip (top + 64): 3-slice with 10 px caps, stretch the middle. `scroll-thumb` is drawn for a "
      "40 px thumb (sprite 47 px: the thumb's top edge is sprite row 1, its shadow runs to row 46). Five bands: "
      "top cap rows 0-8, body rows 8-18, grip rows 18-26, body rows 26-37, bottom cap rows 37-47 (end exclusive). "
      "For a thumb th px tall keep the caps and the grip whole, the grip centred, and stretch the two body bands "
      "to fill. Minimum th 26 px, as the mock. Bar x is the groove's centre.")
    w("")
    # ---------------------------------------------------------------- print
    size, rects, pr = info["print"]
    w("## print.tga (%d x %d): printed tone-on-tone" % size)
    w("")
    w("Printed things are the paper a shade darker with a lit lip, which per channel is exactly "
      "`page * MOD + ADD`. Each piece is therefore **two** textures drawn over the page, in this order: the "
      "`-mod` piece with `SetBlendMode(\"MOD\")` (white where nothing is printed) and the `-add` piece with "
      "`SetBlendMode(\"ADD\")` (black where nothing is lit). Same rect for both. No vertex colour, no alpha "
      "(alpha is 255 throughout). This holds on any paper tone, the spine's shadow included. MOD and ADD on "
      "Forever are proven by the map prints (`Book.WorldPrint`). Unused sheet space is grey: never sample it.")
    w("")
    w("| Piece | Rect x, y, w, h | Texcoords | Size, units | Use |")
    w("|---|---|---|---|---|")
    for name, mod, add, meta in pr:
        for k in ("mod", "add"):
            x, y, ww, hh = rects[name + "-" + k]
            use = ("9-slice, cut %d px: the frame of any size" % meta["slice"]) if "slice" in meta else meta["where"]
            w("| %s-%s | %d, %d, %d, %d | %s | %.2f x %.2f | %s |" % (name, k, x, y, ww, hh, atlas.tc((x, y, ww, hh), size),
                                                                  ww / 1.2, hh / 1.2, use))
    w("")
    w("- **The printed in-page frame** (`frame-*`): the pages session's printed frame with plain corners (the "
      "book prints its own medallions): an outer pen rule 2 px in from the frame's edge, an inner rule 6 px in, a "
      "pale band between, and at each corner the rules crossing with a small lozenge. 9-slice both layers the "
      "same way, cut at 40 px. Its edge **is** the rect you pass: keep that rect inside the page's safe rect. "
      "Smallest frame: 80 x 80 px. A heading set in a gap of the top rule (Encounters) is two top-edge middle "
      "pieces with the gap between them; their ends are cut square (the mock tapers them: not reproduced).")
    w("- **Emblems**: centred where the table says (the approved mocks' places). Drawn 1:1; never scale them up.")
    w("")
    w("## Not in this folder")
    w("")
    w("- The title plate and the red push buttons are the game's own (UIPanelButtonTemplate and today's plate): "
      "no art here.")
    w("- Row tiles and bar charts stay as test6 draws them (approved: \"original bar charts kept\").")
    w("- Text, headings, rules and diamonds are font strings and colour textures, as today.")
    (ART / "MANIFEST.md").write_text("\n".join(L) + "\n", encoding="utf-8", newline="\n")


def compare(frame):
    results = []
    backs = []
    for key, fn in (("a", option_a), ("b", option_b), ("c", option_c), ("d", option_d)):
        print("option", key, "...")
        files, back = fn(frame)
        sizes, blp = save_all(files, OUT / key)
        mean, mx = diff_stats(frame, back)
        dims = {n: im.size for n, im in files.items()}
        pow2 = all((w & (w - 1)) == 0 and (h & (h - 1)) == 0 for w, h in dims.values())
        blp_err = None
        if key == "d" and "book.tga" in blp:
            bm, bx = diff_stats(frame, unpack_sheet(blp["book.tga"], PIECES))
            blp_err = (round(bm, 2), bx)
            backs.append(("d as Pillow BLP (256-colour palette)", unpack_sheet(blp["book.tga"], PIECES)))
        results.append(dict(option=key, doc=fn.__doc__.split("\n")[0], files=len(files), dims=dims, pow2=pow2,
                            bytes=sizes, mean_err=round(mean, 2), max_err=mx, blp_err=blp_err))
        backs.append(("option " + key + ": " + fn.__doc__.split("\n")[0], back))
        print(json.dumps(results[-1], default=str))
    backs.sort(key=lambda b: b[0])
    comparison(frame, backs, OUT / "compare-100pct.png")
    (OUT / "compare.json").write_text(json.dumps(results, indent=1, default=str))


if __name__ == "__main__":
    fr = frame_rgba(fresh="--fresh" in sys.argv)
    if "--compare" in sys.argv:
        compare(fr)
    write_shipped(fr)
