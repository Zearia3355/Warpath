"""The chronicle's chrome and printed art, packed into sheets, and the manifest the kit builds from.

    python tools/art/export.py        # writes these too (Art/book/chrome.tga, print.tga, MANIFEST.md)

Units: "px" are design-canvas pixels (1092x748, 1.2 px a UI unit, the book's top-left at 20.5, 40.4), the
same px Book.X/Book.Y convert. A texture px is a canvas px: every piece is drawn 1:1.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import book    # noqa: E402
import kit4    # noqa: E402
import chrome  # noqa: E402
import printing  # noqa: E402

APRON = 2                      # px of each piece's own edge repeated round it, so filtering never reads a neighbour
TABS = [("Campaigns", 65, 175), ("Grudges", 183, 293), ("Ledger", 301, 411), ("Settings", 813, 923),
        ("Warpath", 931, 1041)]
PAPER_Y = 86                   # where the chosen tab's field takes the paper's tone (chrome's page_tone)


# ------------------------------------------------------------------ packing
def apron(im, k=APRON):
    w, h = im.size
    out = Image.new(im.mode, (w + 2 * k, h + 2 * k))
    out.paste(im, (k, k))
    out.paste(im.crop((0, 0, w, 1)).resize((w, k)), (k, 0))
    out.paste(im.crop((0, h - 1, w, h)).resize((w, k)), (k, h + k))
    col_l = out.crop((k, 0, k + 1, h + 2 * k)).resize((k, h + 2 * k))
    col_r = out.crop((k + w - 1, 0, k + w, h + 2 * k)).resize((k, h + 2 * k))
    out.paste(col_l, (0, 0))
    out.paste(col_r, (w + k, 0))
    return out


def pack(pieces, width, fill=(0, 0, 0, 0)):
    """Shelf-pack [(name, image)] tallest first into a sheet `width` wide, the height the next power of two.
    Returns (sheet, {name: (x, y, w, h)}) with each piece's own rect (its apron is round it)."""
    order = sorted(pieces, key=lambda p: (-p[1].height, p[0]))
    x = y = shelf = 0
    at = {}
    for name, im in order:
        w, h = im.width + 2 * APRON, im.height + 2 * APRON
        if x + w > width:
            x, y, shelf = 0, y + shelf, 0
        at[name] = (x, y)
        x += w
        shelf = max(shelf, h)
    H = 1
    while H < y + shelf:
        H *= 2
    sheet = Image.new("RGBA", (width, H), fill)
    rects = {}
    for name, im in pieces:
        px, py = at[name]
        sheet.paste(apron(im.convert("RGBA")), (px, py))
        rects[name] = (px + APRON, py + APRON, im.width, im.height)
    return sheet, rects


# ------------------------------------------------------------------ what goes in
def paper_tone(book_rgba, x, y=PAPER_Y):
    c = book_rgba.convert("RGB").crop((x - 20, y, x + 20, y + 10)).resize((1, 1), Image.BOX).getpixel((0, 0))
    return c


def chrome_pieces(book_rgba):
    """[(name, image, info)]: info = dict(anchor=..., at=(dx, dy), ...) for the manifest."""
    out = []
    for name, x0, x1 in TABS:
        tone = paper_tone(book_rgba, (x0 + x1) // 2)
        im, (dx, dy) = chrome.tab("on", tone)
        out.append(("tab-on-" + name.lower(), im, dict(anchor="tab's left edge x0 (%d) and canvas y 0" % x0,
                                                       at=(dx, dy), canvas=(x0 + dx, dy), tone=tone)))
    for st in ("off", "hover"):
        im, (dx, dy) = chrome.tab(st)
        out.append(("tab-" + st, im, dict(anchor="tab's left edge x0 and canvas y 0", at=(dx, dy))))
    for name, (im, (x, y)) in chrome.corners_overlay().items():
        out.append((name, im, dict(anchor="canvas", at=(x, y), canvas=(x, y))))
    for st in ("normal", "pushed", "highlight"):
        im, (dx, dy) = chrome.close(st)
        cx0, cy0 = chrome.CLOSE[:2]
        out.append(("close-" + st, im, dict(anchor="close box top-left (%d, %d)" % (cx0, cy0), at=(dx, dy),
                                            canvas=(cx0 + dx, cy0 + dy))))
    for side in ("left", "right"):
        for st in ("normal", "hover", "disabled"):
            im, (dx, dy) = chrome.roundel(side == "right", st)
            out.append(("arrow-%s-%s" % (side, st), im, dict(anchor="the roundel's centre", at=(dx, dy))))
    for st in ("normal", "hover", "tick"):
        im, (dx, dy) = chrome.checkbox(st)
        out.append(("check-" + st, im, dict(anchor="the 16 px box's top-left", at=(dx, dy))))
    im, _ = chrome.switch_frame()
    out.append(("switch-frame", im, dict(anchor="the switch's outer top-left", at=(0, 0), slice=8)))
    im, _ = chrome.switch_well()
    out.append(("switch-well", im, dict(anchor="the chosen half's top-left", at=(0, 0), caps=12)))
    for hv in (False, True):
        im, _ = chrome.switch_pillow(hv)
        out.append(("switch-pillow" + ("-hover" if hv else ""), im,
                    dict(anchor="the other half's top-left", at=(0, 0), caps=8)))
    im, (dx, dy) = chrome.scroll_groove()
    out.append(("scroll-groove", im, dict(anchor="bar x, top finial tip", at=(dx, dy), caps=10)))
    im, (dx, dy) = chrome.scroll_thumb()
    out.append(("scroll-thumb", im, dict(anchor="bar x, thumb top", at=(dx, dy))))
    return out


EMBLEMS = {   # name: (how it is drawn, where the mocks put it)
    "skull": (dict(kind="ledger", size=2.4, alpha=0.62), "The Wilds, left page: centred on x 296, y 520"),
    "blades": (dict(kind="ledger", size=2.0, alpha=0.8), "The Guild's War, left page: centred on x 296, y 560"),
    "horn": (dict(kind="pages", size=170), "Campaigns, a night with no blood (the Patrol), right page: centred on "
                                            "x 801, y 268"),
    "banner": (dict(kind="pages", size=170), "Grudges with none held, left page: centred on x 296, y 272"),
    # 3.9.0: sized to fit the third shelf, so nothing packed before it moves
    "shield": (dict(kind="ledger", size=1.2, alpha=0.8), "The Ledger's contents, The Classes card: fitted into its well"),
}


def print_pieces():
    out = []
    mod, add = printing.frame(128, 128)
    out.append(("frame", mod, add, dict(slice=40)))
    for name, (how, where) in EMBLEMS.items():
        if how["kind"] == "ledger":
            mod, add = printing.ledger_emblem(name, how["size"], how["alpha"])
        else:
            mod, add = printing.pages_emblem(name, how["size"])
        out.append((name, mod, add, dict(where=where)))
    return out


# ------------------------------------------------------------------ the safe content rect
SPINE = 0.10


def gutter_dark(d):
    """How much the spine's shadow darkens the paper d px from the gutter (x 546): kit4.top_leaf's shadow,
    (60,28,10) at 225 (1 - d/70)^2.2 / 255 (share of the way to that colour)."""
    return 225 * max(0.0, 1 - d / 70) ** 2.2 / 255

def safe_rects(book_rgba):
    """Where text and in-page frames may sit on each page: clear of the top leaf's deckle and its worn band, of
    the leaves fanned beyond it, and of the spine's shadow. Measured on the shipped art, not assumed:
    - the edge zone: rows/columns where the paper is not yet the calm page. The worn band darkens the paper
      toward the deckle; we take the first column (row) in from each edge where every pixel along that page edge
      is within the band's last 4% (more than 96% of the way to the calm paper in from it).
    - the spine: columns where the gutter shadow darkens the paper by SPINE (10%) or more.
    Returns per page dict(x0, y0, x1, y1) in px, exclusive right/bottom, plus the raw measures."""
    g = kit4.Geo(kit4.V4["margin"])
    S = book.S
    res = {}
    gut = book.GUT
    for side, box, sd in (("left", (g.px0, g.py0, gut + 30, g.py1), book.SEED + 20 + 101),
                          ("right", (gut - 30, g.py0, g.px1, g.py1), book.SEED + 20 + 202)):
        full = book.deckle((book.W * S, book.H * S), kit4.sc(box), sd, rough=3.2, jag=1.1)
        # the worn band: lerp toward dark at 0.55 x min(255, 1.6 (255 - blur6(mask))) (kit4.burn_new "worn")
        band = ImageChops.invert(full.filter(ImageFilter.GaussianBlur(6 * S))).point(lambda v: min(255, int(v * 1.6)))
        band = band.point(lambda v: int(v * 0.55))
        cover = ImageChops.lighter(band, ImageChops.invert(full))     # outside the leaf counts as fully "edge"
        cov = cover.resize((book.W, book.H), Image.BOX)
        px = cov.load()
        lim = int(255 * 0.04)
        bx0, by0, bx1, by1 = box
        x_lo, x_hi = (bx0, gut) if side == "left" else (gut, bx1)
        ys = range(by0 + 40, by1 - 40)
        xs = range(x_lo + 40, x_hi - 40)

        def clear_col(x):
            return all(px[x, y] <= lim for y in ys)

        def clear_row(y):
            return all(px[x, y] <= lim for x in xs)
        if side == "left":
            x0 = next(x for x in range(bx0, gut) if clear_col(x))
        else:
            x1 = next(x for x in range(bx1, gut, -1) if clear_col(x)) + 1
        y0 = next(y for y in range(by0, by1) if clear_row(y))
        y1 = next(y for y in range(by1, by0, -1) if clear_row(y)) + 1
        # the spine: kit4.top_leaf's gutter shadow, (60,28,10) at 225 (1 - dx/70)^2.2 /255
        dx = next(d for d in range(0, 200) if gutter_dark(d) < SPINE)
        if side == "left":
            x1 = gut - dx
        else:
            x0 = gut + dx
        res[side] = dict(x0=x0, y0=y0, x1=x1, y1=y1, spine_clear=dx)
    res["page"] = (g.px0, g.py0, g.px1, g.py1)
    res["border"] = dict(inset=15)          # the printed border band, kit4 print=2 (printed.mask, inset 15)
    return res


# ------------------------------------------------------------------ writing
def units(v):
    return round(v / 1.2, 3)


def write(art_dir, book_rgba, budget_check=True):
    chrome_list = chrome_pieces(book_rgba)
    sheet, rects = pack([(n, im) for n, im, _ in chrome_list], 512)
    sheet.save(art_dir / "chrome.tga", compression="tga_rle")
    pr = print_pieces()
    items = []
    for name, mod, add, _ in pr:
        items.append((name + "-mod", mod.convert("RGBA")))
        items.append((name + "-add", add.convert("RGBA")))
    # MOD pieces must be white round them and ADD pieces black: each carries its own apron (its edge is
    # already white / black), and the sheet's empty space is mid grey, used by nothing
    psheet, prects = pack(items, 1024, fill=(128, 128, 128, 255))
    psheet.save(art_dir / "print.tga", compression="tga_rle")
    safe = safe_rects(book_rgba)
    return dict(chrome=(sheet.size, rects, chrome_list), print=(psheet.size, prects, pr), safe=safe)


def tc(rect, size):
    x, y, w, h = rect
    W, H = size
    return "%.6f, %.6f, %.6f, %.6f" % (x / W, (x + w) / W, y / H, (y + h) / H)


OX, OY = 20.5, 40.4            # the book's top-left on the canvas (Book.OX, Book.OY)


def ux(px):
    return "%.2f" % ((px - OX) / 1.2)


def uy(py):
    return "%.2f" % ((py - OY) / 1.2)


def page_tone(book_rgba, safe):
    """The paper's average inside the safe rects (for Book.PAGE_TONE, the parchment under the map prints)."""
    rgb = book_rgba.convert("RGB")
    tot, n = [0, 0, 0], 0
    for side in ("left", "right"):
        r = safe[side]
        c = rgb.crop((r["x0"], r["y0"], r["x1"], r["y1"])).resize((1, 1), Image.BOX).getpixel((0, 0))
        for i in range(3):
            tot[i] += c[i]
        n += 1
    return tuple(round(t / n) for t in tot)
