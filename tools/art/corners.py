"""Art/book/corner.tga: the hover flourish at a lifted card's corners (Book.Raised, A.fitting). Penwork fleurons,
Joe's pick C (2026-12-17): a trefoil pointing into the corner, in rubric with a gilt edge, and two tendrils running
along the card's edge and curling. Shown only on the card under the mouse ("the red flourishes pop up when I mouse
over something"). Layout: 512 x 256 RGBA (BLEND), cells 80 x 80 texels = 40 x 40 px at 2 texels per px. Row 0 long
tendrils (reach 35 px), row 1 short (27 px), row 2 small (12 px, cards under 72 px), so a tendril never runs past ~30% of its side; columns tl, tr, bl, br.
A cell's outer corner is the card's. (motif's quiet sepia variant is kept for reference, unused.) Drawn by us
(Pillow + numpy + scipy), MIT. Run: python3 tools/art/corners.py ART_BOOK_DIR"""
import math, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

PX = 40            # cell, px
TPX = 2            # texels per px
SS = 8             # supersample per texel
K = TPX * SS       # canvas units per px
INK, RUB, GILT, KEY, SHADOW = (46, 28, 10), (122, 31, 15), (196, 146, 62), (58, 30, 8), (70, 12, 6)
IN = 4             # the inner rule, px in from the outer one

def P(x, y): return (x * K, y * K)

def canvas():
    m = Image.new("L", (PX * K, PX * K), 0); return m, ImageDraw.Draw(m)

def stroke(d, pts, w):
    d.line([P(*p) for p in pts], fill=255, width=max(1, int(w * K)), joint="curve")
    for p in (pts[0], pts[-1]):
        r = w * K / 2; d.ellipse((p[0] * K - r, p[1] * K - r, p[0] * K + r, p[1] * K + r), fill=255)

def dot(d, x, y, r): d.ellipse(P(x - r, y - r) + P(x + r, y + r), fill=255)

def spiral(cx, cy, r0, turns, start, sgn, n=80):
    out = []
    for i in range(n + 1):
        t = i / n; a = start + sgn * t * turns * 2 * math.pi; r = r0 * (1 - 0.78 * t)
        out.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return out

def petal(d, bx, by, ang, L, w, n=40):
    ca, sa = math.cos(ang), math.sin(ang); pts = []
    for side in (1, -1):
        rng = range(n + 1) if side == 1 else range(n, -1, -1)
        for i in rng:
            t = i / n * math.pi
            u = (1 - math.cos(t)) / 2 * L; v = side * math.sin(t) ** 1.4 * w * (1 - u / L * 0.55)
            pts.append((bx + u * ca - v * sa, by + u * sa + v * ca))
    d.polygon([P(*p) for p in pts], fill=255)

def motif(rich, short=False):
    """Top-left corner. Returns (pen, petals) masks. Everything but the trefoil stays in the band between
    the frame's edge and its .inner rect (10 px in), so it never meets the frame's content; the trefoil
    reaches at most 14 px into the corner, where no content sits."""
    pen, dp = canvas(); fl, df = canvas()
    y = 7.2                           # the tendrils ride between the inner rule (4) and .inner (10)
    w = 1.3
    end = 22.0 if short else 30.0     # the tendril's reach before its curl: 27 px short, 35 px long
    curl = spiral(end + 2.4, y, 2.5, 0.9, -math.pi, 1)
    stroke(dp, [(12.0, y), ((12.0 + end) / 2, y - 0.3), (end, y)] + curl[1:], w)
    curl = spiral(y, end + 2.4, 2.5, 0.9, -math.pi / 2, -1)
    stroke(dp, [(y, 12.0), (y - 0.3, (12.0 + end) / 2), (y, end)] + curl[1:], w)
    k = 1.3 if rich else 1.1
    bx = by = 10.0
    petal(df, bx, by, math.radians(225), 8.4 * k, 2.4 * k)
    petal(df, bx, by, math.radians(184), 6.2 * k, 1.7 * k)
    petal(df, bx, by, math.radians(266), 6.2 * k, 1.7 * k)
    dot(df, bx + 0.6, by + 0.6, 1.8 * k)
    dot(dp, 18.0, 9.4, 0.9); dot(dp, 9.4, 18.0, 0.9)
    if not short:
        dot(dp, 24.5, 9.2, 0.75); dot(dp, 9.2, 24.5, 0.75)   # a bud on each tendril
    return pen, fl

def motif_small():
    """The short-card set (cards under 72 px: Settings, Dungeons tiles): the trefoil at about two thirds and a
    single curl each way, reaching 12 px, so a 40 px tile keeps a bare middle. These cards have no inner rule,
    so it sits 4.5 px in from the edge."""
    pen, dp = canvas(); fl, df = canvas()
    y, w = 4.6, 1.1
    stroke(dp, [(7.5, y), (9.6, y)] + spiral(10.2, y + 1.9, 1.9, 0.85, -math.pi / 2 - 0.3, 1)[1:], w)
    stroke(dp, [(y, 7.5), (y, 9.6)] + spiral(y + 1.9, 10.2, 1.9, 0.85, math.pi + 0.3, -1)[1:], w)
    bx = by = 6.6
    petal(df, bx, by, math.radians(225), 6.0, 1.9)
    petal(df, bx, by, math.radians(184), 4.4, 1.35)
    petal(df, bx, by, math.radians(266), 4.4, 1.35)
    dot(df, bx + 0.4, by + 0.4, 1.4)
    return pen, fl

def disk(r):
    yy, xx = np.ogrid[-r:r + 1, -r:r + 1]; return xx * xx + yy * yy <= r * r

def over(dst, col, a):
    """alpha-composite a flat colour with alpha a (float array) onto dst (H,W,4 float, premultiplied-free)."""
    src_a = a[..., None]
    out_a = src_a + dst[..., 3:4] * (1 - src_a)
    rgb = (np.array(col, np.float32) * src_a + dst[..., :3] * dst[..., 3:4] * (1 - src_a)) / np.maximum(out_a, 1e-6)
    dst[..., :3] = rgb; dst[..., 3:4] = out_a

def cell(rich, fx, fy, short=False):
    pen, fl = motif_small() if short == "small" else motif(rich, short)
    ims = [pen, fl]
    if fx: ims = [i.transpose(Image.FLIP_LEFT_RIGHT) for i in ims]
    if fy: ims = [i.transpose(Image.FLIP_TOP_BOTTOM) for i in ims]
    pen, fl = (np.asarray(i).astype(np.float32) / 255 for i in ims)
    H, W = pen.shape
    out = np.zeros((H, W, 4), np.float32)
    if not rich:
        over(out, INK, np.maximum(pen, fl) * 0.8)
    else:
        over(out, INK, pen * 0.92)
        # light from the top left on every corner: the shadow always falls down and right
        sh = ndi.shift(fl, (0.7 * K, 0.7 * K), order=1)
        over(out, SHADOW, np.clip(sh - fl, 0, 1) * 0.85)
        key = np.clip(ndi.grey_dilation(fl, footprint=disk(int((0.35 if short == "small" else 0.45) * K))), 0, 1)
        over(out, KEY, key)
        # gilt leaf with a rubric heart: the leaf shows as an edge ~0.75 px wide
        core = np.clip(ndi.grey_erosion(fl, footprint=disk(int((0.55 if short == "small" else 0.95) * K))), 0, 1)
        over(out, GILT, fl)
        over(out, RUB, core)
    img = Image.fromarray(np.dstack([out[..., :3], out[..., 3] * 255]).clip(0, 255).astype(np.uint8), "RGBA")
    return img.resize((PX * TPX, PX * TPX), Image.LANCZOS)

def build():
    sheet = Image.new("RGBA", (512, 256), (0, 0, 0, 0))   # power-of-two texture
    for row, (rich, short) in enumerate(((True, False), (True, True), (True, "small"))):
        for col, (fx, fy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1))):
            sheet.alpha_composite(cell(rich, fx, fy, short), (col * PX * TPX, row * PX * TPX))
    return sheet

if __name__ == "__main__":
    build().save(sys.argv[1].rstrip("/") + "/corner.tga", compression="tga_rle")
