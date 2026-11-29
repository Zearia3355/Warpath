"""Proof of the shipped book art (3.8.5-test7): lay Art/book/*.tga back together the way MANIFEST.md says the
kit draws them, and set the result beside the approved mock-ups.

    python tools/art/proof.py [--design <review2 folder>]

Reads only the shipped textures and tools/out/book-art-v4/rects.json (written by export.py). The approved
pictures live in the main checkout's git-ignored design folder; without them only our own pictures are made.
Writes tools/out/book-art-v4/: proof_book.png (ours | approved, in-game size 1.175x), proof_crops.png (2x crops
of the foot and both bottom corners, ours above approved), proof_chrome.png (a spread with every piece).
"""
import argparse
import json
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

sys.path.insert(0, str(Path(__file__).resolve().parent))
import book  # noqa: E402
import export as E  # noqa: E402
import compose  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "Art" / "book"
OUT = ROOT / "tools" / "out" / "book-art-v4"
DESIGN = Path(r"C:\Users\Joe\Documents\Warpath\tools\out\design\review2")
GAME = 1.175


def load():
    return {n: Image.open(ART / n).convert("RGBA") for n in ("book.tga", "book-shadow.tga", "chrome.tga", "print.tga")}


def book_on(bg, tex):
    """The drop shadow 9-slice and book.tga's four pieces over bg (1092x748), as Book.Art draws them."""
    out = bg.convert("RGBA").copy()
    m = E.LAYOUT["book-shadow.tga"]["margin"]
    cx0, cy0, cx1, cy1 = book.COVER
    (ox, oy), (gx, gy) = book.DROP["offset"], book.DROP["grow"]
    box = (cx0 + ox - m, cy0 + oy - m, cx1 + ox + gx + m, cy1 + oy + gy + m)
    out.alpha_composite(compose.nine_slice(tex["book-shadow.tga"], E.LAYOUT["book-shadow.tga"]["slice"], box), box[:2])
    art = E.unpack_sheet(tex["book.tga"], E.PIECES)
    out.alpha_composite(art, (book.ART[0], book.ART[1]))
    return out


def sprite(tex, rects, name):
    x, y, w, h = rects[name]
    return tex.crop((x, y, x + w, y + h))


def put(img, spr, x, y):
    img.alpha_composite(spr, (int(x), int(y)))


def three(spr, w, caps, axis="x"):
    """A 3-slice of spr to length w along axis: caps kept, the middle stretched or cropped."""
    if axis == "y":
        return three(spr.transpose(Image.TRANSPOSE), w, caps).transpose(Image.TRANSPOSE)
    W, H = spr.size
    out = Image.new("RGBA", (w, H))
    out.paste(spr.crop((0, 0, caps, H)), (0, 0))
    out.paste(spr.crop((W - caps, 0, W, H)), (w - caps, 0))
    mid = spr.crop((caps, 0, W - caps, H))
    mw = w - 2 * caps
    out.paste(mid.crop((0, 0, mw, H)) if mw <= mid.width else mid.resize((mw, H), Image.BILINEAR), (caps, 0))
    return out


def nine(spr, w, h, cut):
    tex = spr
    return compose.nine_slice(tex, cut, (0, 0, w, h))


def printed(img, tex, rects, name, x, y, w=None, h=None, cut=None):
    """page * MOD + ADD over (x, y)."""
    mod, add = sprite(tex, rects, name + "-mod"), sprite(tex, rects, name + "-add")
    if w:
        mod, add = nine(mod, w, h, cut), nine(add, w, h, cut)
    reg = img.crop((x, y, x + mod.width, y + mod.height)).convert("RGB")
    out = ImageChops.add(ImageChops.multiply(reg, mod.convert("RGB")), add.convert("RGB"))
    img.paste(out, (x, y))


def label(img, xy, s, size, col, anchor="ls", shadow=None):
    f = None
    for name, k in (("frizqt__.ttf", 1.0), ("candara.ttf", 1.0), ("segoeui.ttf", 0.92), ("arial.ttf", 0.9)):
        try:
            f = ImageFont.truetype("C:/Windows/Fonts/" + name, int(size * k))
            break
        except OSError:
            continue
    f = f or ImageFont.load_default()
    d = ImageDraw.Draw(img)
    if shadow:
        d.text((xy[0] + 1, xy[1] + 1), s, font=f, fill=shadow, anchor=anchor)
    d.text(xy, s, font=f, fill=col, anchor=anchor)


def chrome_demo(bg, tex, R):
    """A Ledger spread with every piece: Ledger chosen, Settings hovered, the close, the footer row (arrows,
    switch, checkbox), a printed frame with a scroll bar, the skull emblem."""
    c, cr, at = tex["chrome.tga"], R["chrome"]["rects"], R["chrome"]["at"]
    p, pr = tex["print.tga"], R["print"]["rects"]
    img = Image.new("RGBA", bg.size)
    img.paste(bg.convert("RGBA"))
    tabs = [("Campaigns", 65), ("Grudges", 183), ("Ledger", 301), ("Settings", 813), ("Warpath", 931)]
    for n, x0 in tabs:
        if n == "Ledger":
            continue
        k = "tab-hover" if n == "Settings" else "tab-off"
        put(img, sprite(c, cr, k), x0 + at[k][0], at[k][1])
    img = book_on(img, tex)
    x0 = 301
    put(img, sprite(c, cr, "tab-on-ledger"), x0 + at["tab-on-ledger"][0], at["tab-on-ledger"][1])
    for k in ("corner-tl", "corner-tr"):
        put(img, sprite(c, cr, k), *at[k])
    put(img, sprite(c, cr, "close-normal"), 1046 + at["close-normal"][0], 37 + at["close-normal"][1])
    for n, x0 in tabs:
        cx = x0 + 55
        if n == "Ledger":
            label(img, (cx, 33), n, 17, (40, 22, 8), "ms")
            label(img, (cx + 0.6, 33), n, 17, (40, 22, 8), "ms")
        else:
            hv = n == "Settings"
            label(img, (cx, 38 if hv else 42), n, 17, (255, 238, 160) if hv else (232, 184, 96), "ms", (10, 3, 0))
    # the footer row, y 676
    cy = 676
    for side, x, s in (("left", 89, "The Foes"), ("right", 1003, "The Guild")):
        k = "arrow-%s-normal" % side
        put(img, sprite(c, cr, k), x + at[k][0], cy + at[k][1])
        label(img, (x + 17, cy + 6) if side == "left" else (x - 17, cy + 6), s, 17, (46, 28, 10),
              "ls" if side == "left" else "rs")
    # switch at x 343
    ws = [96, 150]
    tw, th = sum(ws) + 8, 30
    sx, sy = 343 - tw // 2, cy - th // 2
    put(img, nine(sprite(c, cr, "switch-frame"), tw, th, 8), sx, sy)
    put(img, three(sprite(c, cr, "switch-well"), ws[0], 12), sx + 3, sy + 3)
    put(img, three(sprite(c, cr, "switch-pillow"), ws[1], 8), sx + 3 + ws[0] + 2, sy + 3)
    label(img, (sx + 3 + ws[0] / 2, sy + 3 + 24 - 6), "Lethality", 17, (255, 214, 104), "ms", (6, 1, 0))
    label(img, (sx + 5 + ws[0] + ws[1] / 2, sy + 3 + 24 - 7), "All characters", 17, (206, 164, 96), "ms", (6, 1, 0))
    # checkbox on the right page
    put(img, sprite(c, cr, "check-normal"), 640 + at["check-normal"][0], 668 + at["check-normal"][1])
    put(img, sprite(c, cr, "check-tick"), 640 + at["check-tick"][0], 668 + at["check-tick"][1])
    label(img, (666, 682), "show 7 quiet", 17, (46, 28, 10))
    # a printed frame on the right page, its scroll bar, and the skull on the left
    s = R["safe"]["right"]
    fx0, fy0, fx1, fy1 = s["x0"] + 9, 140, s["x1"] - 9, 460
    printed(img, p, pr, "frame", fx0, fy0, fx1 - fx0, fy1 - fy0, 40)
    gx, top, bot = fx1 - 16, fy0 + 14, fy1 - 14
    put(img, three(sprite(c, cr, "scroll-groove"), bot - top + 2, 10, "y"), gx + at["scroll-groove"][0],
        top + at["scroll-groove"][1])
    put(img, sprite(c, cr, "scroll-thumb"), gx + at["scroll-thumb"][0], top + 30 + at["scroll-thumb"][1])
    sk = pr["skull-mod"]
    printed(img, p, pr, "skull", 296 - sk[2] // 2, 520 - sk[3] // 2)
    # the safe rects, outlined for the proof only
    d = ImageDraw.Draw(img)
    for side in ("left", "right"):
        r = R["safe"][side]
        d.rectangle((r["x0"], r["y0"], r["x1"] - 1, r["y1"] - 1), outline=(0, 160, 220, 255))
    return img


def game(im):
    return im.resize((round(im.width * GAME), round(im.height * GAME)), Image.LANCZOS)


def caption(im, text):
    out = Image.new("RGB", (im.width, im.height + 30), (24, 20, 18))
    out.paste(im.convert("RGB"), (0, 30))
    ImageDraw.Draw(out).text((8, 6), text, fill=(236, 220, 190), font=ImageFont.truetype(r"C:\Windows\Fonts\segoeui.ttf", 16))
    return out


def row(ims, gap=16):
    w = sum(i.width for i in ims) + gap * (len(ims) - 1)
    h = max(i.height for i in ims)
    out = Image.new("RGB", (w, h), (24, 20, 18))
    x = 0
    for i in ims:
        out.paste(i, (x, 0))
        x += i.width + gap
    return out


def col(ims, gap=16):
    w = max(i.width for i in ims)
    h = sum(i.height for i in ims) + gap * (len(ims) - 1)
    out = Image.new("RGB", (w, h), (24, 20, 18))
    y = 0
    for i in ims:
        out.paste(i, (0, y))
        y += i.height + gap
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--design", default=str(DESIGN))
    a = ap.parse_args()
    des = Path(a.design)
    tex = load()
    R = json.loads((OUT / "rects.json").read_text())
    back = des / "chrome" / "_work" / "clean.png"
    bg = Image.open(back).convert("RGB") if back.exists() else Image.new("RGB", (1092, 748), (60, 40, 30))
    ours = book_on(bg, tex).convert("RGB")
    ref_p = des / "art" / "book_calm_v4.png"
    pics = [caption(game(ours), "Shipped textures, composed as the kit draws them (in-game size, 1.175x)")]
    ref = None
    if ref_p.exists():
        ref = Image.open(ref_p).convert("RGB")
        # the mock pasted the game's plate and close on: compare the book itself
        d = ImageChops.difference(ours, ref)
        mask = Image.new("L", ours.size, 0)
        ImageDraw.Draw(mask).rectangle((22, 70, 1070, 733), fill=255)
        st = ImageStat.Stat(d, mask)
        print("book body vs book_calm_v4: mean %s max %s" % ([round(v, 3) for v in st.mean], [e[1] for e in d.getextrema()]))
        pics.append(caption(game(ref), "Approved: review2/art/book_calm_v4.png (in-game size)"))
    row(pics).save(OUT / "proof_book.png")
    crops = (("foot", (300, 650, 800, 748)), ("bottom-left corner", (0, 600, 200, 748)),
             ("bottom-right corner", (892, 600, 1092, 748)))
    blocks = []
    for name, box in crops:
        pair = [caption(ours.crop(box).resize(((box[2] - box[0]) * 2, (box[3] - box[1]) * 2), Image.LANCZOS),
                        "ours: " + name + " (2x)")]
        if ref is not None:
            pair.append(caption(ref.crop(box).resize(((box[2] - box[0]) * 2, (box[3] - box[1]) * 2), Image.LANCZOS),
                                "approved: " + name + " (2x)"))
        blocks.append(row(pair))
    col(blocks).save(OUT / "proof_crops.png")
    demo = chrome_demo(bg, tex, R).convert("RGB")
    pics = [caption(game(demo), "Every chrome and printed piece from chrome.tga and print.tga (labels are stand-in "
                                "fonts; blue = the safe rects, proof only)")]
    mock = des / "ledger" / "combined_wilds_v4.png"
    if mock.exists():
        m = Image.open(mock).convert("RGB")
        pics.append(caption(m.crop((m.width // 2, 0, m.width, m.height)), "Approved: ledger/combined_wilds_v4.png (right half)"))
    col(pics).save(OUT / "proof_chrome.png")
    print("wrote", OUT / "proof_book.png", OUT / "proof_crops.png", OUT / "proof_chrome.png")


if __name__ == "__main__":
    main()
