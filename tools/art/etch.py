"""The page etching (3.9.0, Joe approved fill-r14 on 2026-12-16): the art the book's Etch.lua lays by rule.

Writes, from the drawing below (our own, MIT; nothing traced or downloaded):
  Art/book/etch.tga        1024 x 1024 BLEND (RGB ink, alpha strength), drawn 1:1
      ground   0, 0, 475, 622     free scrollwork for one page (both pages use it), at the field's top (0.5)
      corner   480, 0, 96, 96     the corner piece, top-left way round (Lua flips it into the other seven)
      vigL     0, 624, 336, 400   the vignette for a page with no emblem, its strong arm to the lower left
      vigR     336, 624, 336, 400 the same, its strong arm to the upper right (the right page's)
      ray      672, 624, 336, 400 the scrollwork radiating from a page's own printed emblem
  Art/book/etch-run.tga    1024 x 1024 BLEND: the edge runners of the whole spread, 950 x 622 at (0, 0)
                           (canvas px 71, 77): tribal-tree limbs from each corner along the top, the foot
                           and the outer side, meeting at a knot
  Art/book/etch-fade-*.tga 32 x 32 masks (white, alpha): the soft edge of a clear-paper patch, eight pieces
  Art/book/etch-hole.tga   128 x 128 mask: the round clearing the ground leaves round a vignette or emblem
  Art/book/etch-emb-*.tga  a mask of each printed emblem's own ink (from print.tga's MOD layer, 3 px wider; 256 x 256,
                           the emblem's piece at its top-left):
                           the sketch radiating from an emblem never runs across the emblem itself

Where the strokes are densest they read as cut into the paper: a dark lip above-left, a pale lip below-right
(baked in, as the mock compositor did it).
Run from the repo root: python tools/art/etch.py
"""
import math, random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageOps
from scipy import ndimage as ndi

ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
ART = ROOT / "tools" / "art"
sys.path.insert(0, str(ART))
import dress as D
from dress import pen, dot, leaf, circ, U
from printing import bez, curl

OX, OY = 71, 77                      # the page block's top-left on the canvas
SW, SH = 950, 622                    # the spread's page block
INK = np.array(D.INK, float)
# the etched frame (render px): the side lines, the top and the foot, the spine column stems
L_X, R_X, TOP_Y, FOOT_Y = 85, 1006, 90, 680
SPINE = (513, 580)
R0 = 92                              # sprites are drawn for the largest clearing (R 92); Lua scales them down


def blurdown(m, w, h):
    return m.filter(ImageFilter.GaussianBlur(0.3 * U)).resize((w, h), Image.LANCZOS)


def layer(fn, w, h, k, mottle=True):
    m = Image.new("L", (w * U, h * U), 0)
    fn(ImageDraw.Draw(m))
    m = blurdown(m, w, h).point(lambda v: int(v * k))
    if mottle:
        m = ImageChops.multiply(m, D.mottle((w, h), 31, 0.8))
    return np.array(m).astype(float) / 255


def engrave(A):
    """RGBA of ink alpha A with the engraved lips where the print is densest (the mock's rule, as layers:
    ink, then a dark lip blended at s, then a pale lip at h)."""
    w = np.clip((ndi.uniform_filter(A, 15) * 6 - 0.35) / 0.4, 0, 1)
    sh = np.roll(np.roll(A, 1, 0), 1, 1)
    hl = np.roll(np.roll(A, -1, 0), -1, 1)
    s = 0.5 * w * np.clip(sh - A, 0, 1)
    h = 0.4 * w * np.clip(hl - A, 0, 1)
    a1 = A + s * (1 - A)                                  # ink, then black over it
    p1 = INK[None, None, :] * (A * (1 - s))[..., None]   # premultiplied
    a2 = h + (1 - h) * a1                                 # then white
    p2 = 255.0 * h[..., None] + p1 * (1 - h)[..., None]
    rgb = np.where(a2[..., None] > 1e-4, p2 / np.maximum(a2, 1e-4)[..., None], INK[None, None, :])
    out = np.dstack([rgb.clip(0, 255), (a2 * 255).clip(0, 255)]).astype("uint8")
    return out


# ---------------------------------------------------------------- the corner piece (all eight corners)
def corner_piece():
    cm = Image.new("L", (96 * U, 96 * U), 0)
    D.corner(ImageDraw.Draw(cm), 0, 0, 96)
    return np.array(blurdown(cm, 96, 96)).astype(float) / 255 * 0.85


# ---------------------------------------------------------------- the edge runners
def vine(d, x, y, h, bend, L, w, rr, depth, okat, seed):
    """A wispy branch: it leaves at heading h, bends slowly, may fork once, and winds into a spiral."""
    pts = [(x, y)]; t = 0.0; nextf = rr.uniform(L * 0.35, L * 0.6); forks = []
    while t < L:
        bend += rr.uniform(-0.004, 0.004); h += bend
        nx, ny = x + math.cos(h) * 1.2, y + math.sin(h) * 1.2
        if not okat(nx, ny): break
        x, y = nx, ny; pts.append((x, y)); t += 1.2
        if depth == 0 and t > nextf and rr.random() < 0.55:
            nextf = L + 1
            sg = 1 if bend >= 0 else -1
            forks.append((x, y, h - sg * rr.uniform(0.6, 1.0), -bend * rr.uniform(1.2, 2.0)))
    if len(pts) < 5: return
    sg = 1 if bend >= 0 else -1; r0 = rr.uniform(1.8, 3.2) * (1 if depth == 0 else 0.75)
    sp = curl(x + math.cos(h + sg * math.pi / 2) * r0, y + math.sin(h + sg * math.pi / 2) * r0, r0, 0.86, h - sg * math.pi / 2, sgn=sg)
    pen(d, pts + sp, w, taper=(0.05, 0.75), swell=0.3, seed=seed)
    for k, (fx, fy, fh, fb) in enumerate(forks):
        vine(d, fx, fy, fh, fb, L * rr.uniform(0.35, 0.55), w * 0.75, rr, depth + 1, okat, seed + 17 + k)
        if rr.random() < 0.6: leaf(d, fx, fy, fh + (0.9 if fb > 0 else -0.9), rr.uniform(4.5, 6.5), 1.5)


def edge_tree(d, A, B, inward, seed, okat):
    """Two limbs, one out of each corner piece's arm, meeting in the middle at a small knot; each a slow
    stem throwing wispy branches, mostly inward, longer and more often near its corner."""
    rr = random.Random(seed)
    (ax, ay), (bx, by) = A, B
    mx, my = (ax + bx) / 2, (ay + by) / 2
    for (sx, sy, ex, ey, lr) in ((ax, ay, mx, my, 0), (bx, by, mx, my, 1)):
        Lt = math.hypot(ex - sx, ey - sy); ux, uy = (ex - sx) / Lt, (ey - sy) / Lt
        ix, iy = inward
        stem = []; t = 0.0; nxt = rr.uniform(6, 12); ph = rr.uniform(0, 6)
        while t <= Lt:
            o = 1.3 * math.sin(t / 37.0 + ph) + 0.6 * math.sin(t / 13.0 + 2 * ph)
            stem.append((sx + ux * t + ix * o, sy + uy * t + iy * o))
            if t >= nxt:
                near = 1 - t / Lt
                side = 1 if rr.random() < 0.72 else -1
                dirx, diry = ux * 0.75 + ix * side * 0.66, uy * 0.75 + iy * side * 0.66
                h = math.atan2(diry, dirx) + rr.uniform(-0.25, 0.25)
                cross = ux * iy * side - uy * ix * side
                bend = (0.035 + rr.uniform(0, 0.03)) * (1 if cross < 0 else -1)
                L = (rr.uniform(10, 18) + 14 * near) * (1.0 if side > 0 else 0.45)
                bx_, by_ = stem[-1]
                vine(d, bx_, by_, h, bend, L, 1.0 if side > 0 else 0.8, rr, 0, okat, seed + int(t) * 3 + lr)
                if rr.random() < 0.25:
                    leaf(d, bx_, by_, math.atan2(-uy, -ux) + side * 0.8, rr.uniform(4.5, 6), 1.5)
                nxt = t + rr.uniform(9, 17) + 14 * (1 - near)
            t += 1.0
        pen(d, stem, 1.35, taper=(0.0, 0.35), swell=0.2, seed=seed + 50 + lr)
    pen(d, circ(mx, my, 2.2, 0, 360, 20), 0.8, seed=seed + 90); dot(d, mx, my, 0.9)


def runners():
    """The whole spread's runners, in page-block px (canvas minus 71, 77)."""
    def inpage(x, y):
        x, y = x + OX, y + OY
        return 86 <= y < 697 and (80 <= x < 540 or 556 <= x < 1014)
    E = [((136, TOP_Y), (500, TOP_Y), (0, 1)), ((592, TOP_Y), (956, TOP_Y), (0, 1)),
         ((136, FOOT_Y), (500, FOOT_Y), (0, -1)), ((592, FOOT_Y), (956, FOOT_Y), (0, -1)),
         ((L_X, 136), (L_X, 640), (1, 0)), ((R_X, 136), (R_X, 640), (-1, 0))]
    def draw(d):
        for k, ((ax, ay), (bx, by), inw) in enumerate(E):
            edge_tree(d, (ax - OX, ay - OY), (bx - OX, by - OY), inw, 70 + k * 13, inpage)
    return layer(draw, SW, SH, 0.62)


# ---------------------------------------------------------------- the page sketches
def vignette(d, cx, cy, R):
    """A fleuron: a rosette in a double ring, four scrolled arms, leaves between, a trail of dots."""
    k = R / 56.0
    pen(d, circ(cx, cy, 11 * k, 0, 360, 48), 1.1, seed=91); pen(d, circ(cx, cy, 8 * k, 0, 360, 48), 0.5, seed=92)
    for j in range(12):
        an = j * math.pi / 6; leaf(d, cx + math.cos(an) * 1.4, cy + math.sin(an) * 1.4, an, 6.2 * k, 1.6 * k)
    dot(d, cx, cy, 1.6 * k)
    for sx in (-1, 1):
        for sy in (-1, 1):
            def Q(a, b): return (cx + sx * (12 * k + a * k), cy + sy * b * k)
            stem = bez(Q(0, 2), Q(18, 14), Q(38, 6), 30)
            cr = curl(*Q(42, 10.5), 4.6 * k, 0.9, math.radians(-90 if sy > 0 else 90), sgn=sx * sy * -1)
            pen(d, stem + cr, 1.4, taper=(0.15, 0.55), swell=0.4, seed=100 + sx + 2 * sy)
            leaf(d, *Q(12, 9), (math.pi if sx < 0 else 0) + sy * 0.9 * (sx), 8 * k, 2.0 * k)
        for t, r in ((60, 1.0), (66, 0.8), (71, 0.6)):
            dot(d, cx + sx * t * k, cy, r)
    for sy in (-1, 1):
        pen(d, [(cx, cy + sy * 12 * k), (cx, cy + sy * 24 * k)], 0.9, taper=(0, 0.6), seed=120 + sy)
        leaf(d, cx, cy + sy * 24 * k, sy * math.pi / 2, 7 * k, 2.2 * k)


def radiate(d, cx, cy, R, seed=7):
    """Scrollwork growing out of the centre: stems at even angles, a slow bend, a tendril or two, spirals;
    the right half grown, the left its mirror."""
    rr = random.Random(seed)
    k = R / 56.0; r0 = 14.5 * k
    for j, a0 in enumerate([-75, -45, -15, 15, 45, 75]):
        h = math.radians(a0) + rr.uniform(-0.08, 0.08)
        bend = (0.010 + rr.uniform(0, 0.008)) * (1 if j % 2 else -1)
        x, y = cx + math.cos(h) * r0, cy + math.sin(h) * r0
        Lmax = R * rr.uniform(0.85, 1.25)
        main = [(x, y)]; L = 0; nextb = rr.uniform(22, 32); branches = []
        while L < Lmax:
            bend += rr.uniform(-0.0015, 0.0015); h += bend
            x, y = x + math.cos(h) * 1.5, y + math.sin(h) * 1.5; main.append((x, y)); L += 1.5
            if L > nextb and L < Lmax - 14:
                nextb = L + rr.uniform(26, 40)
                sg = 1 if bend >= 0 else -1; bh = h - sg * rr.uniform(0.8, 1.1)
                bx, by = x, y; br = [(bx, by)]
                bb = -sg * rr.uniform(0.05, 0.08)
                for _ in range(int(rr.uniform(12, 22))):
                    bh += bb; bx, by = bx + math.cos(bh) * 1.5, by + math.sin(bh) * 1.5; br.append((bx, by))
                sgb = 1 if bb >= 0 else -1; rb = 2.8
                br += curl(bx + math.cos(bh + sgb * math.pi / 2) * rb, by + math.sin(bh + sgb * math.pi / 2) * rb, rb, 0.86, bh - sgb * math.pi / 2, sgn=sgb)
                branches.append((br, (x, y, h, sg)))
        sg = 1 if bend >= 0 else -1; rs = 4.2 * min(k, 1.4)
        main += curl(x + math.cos(h + sg * math.pi / 2) * rs, y + math.sin(h + sg * math.pi / 2) * rs, rs, 0.86, h - sg * math.pi / 2, sgn=sg)
        for flip in (False, True):
            def M(pts): return [(2 * cx - px, py) for px, py in pts] if flip else pts
            pen(d, M(main), 1.45, taper=(0.05, 0.7), swell=0.4, seed=300 + j)
            for bi, (br, (lx, ly, lh, lsg)) in enumerate(branches):
                pen(d, M(br), 1.0, taper=(0.1, 0.6), seed=330 + j * 5 + bi)
                (fx, fy), = M([(lx, ly)])
                la = lh + lsg * 1.1
                if flip: la = math.pi - la
                leaf(d, fx, fy, la, 7.5, 1.9)


SPR = (336, 400)                      # a sprite's box; its centre is the sketch's centre


def sprite(kind):
    w, h = SPR; cx, cy = w / 2, h / 2; R = R0
    yy, xx = np.mgrid[0:h, 0:w]
    dd = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    fall = np.clip(1 - ((dd - R * 0.25) / (R * 1.35)), 0, 1) ** 1.2
    if kind == "ray":                 # from a printed emblem: every arm alike
        rad = layer(lambda d: radiate(d, cx, cy, R * 1.1), w, h, 1.0)
        return rad * (0.2 + 0.55 * fall)
    emb = layer(lambda d: vignette(d, cx, cy, R * 0.95), w, h, 0.8)
    rad = layer(lambda d: radiate(d, cx, cy, R * 1.05), w, h, 1.0)
    th = np.arctan2(yy - cy, xx - cx)
    lobe = 0.5 + 0.5 * np.clip(np.cos(th - (2.4 if kind == "vigL" else -0.7)), 0, 1) ** 3   # one strong arm
    return np.maximum(emb, rad * lobe * (0.18 + 0.52 * fall))


# ---------------------------------------------------------------- the clear-paper masks
def smooth(t):
    t = np.clip(t, 0, 1); return t * t * (3 - 2 * t)


def mask(a):
    out = np.zeros(a.shape + (4,), "uint8"); out[..., :3] = 255; out[..., 3] = (a * 255).round().clip(0, 255)
    return Image.fromarray(out, "RGBA")


def fades(n=32):
    """A patch is full inside its rect and fades to nothing over `f` px outside it; the eight pieces of that
    band, named by where they sit (t = above the rect, tl = its top-left corner...)."""
    c = (np.arange(n) + 0.5) / n                 # 0 at the piece's outer side .. 1 at the rect
    out = {}
    out["t"] = np.tile(smooth(c)[:, None], (1, n)); out["b"] = out["t"][::-1, :]
    out["l"] = out["t"].T; out["r"] = out["l"][:, ::-1]
    yy, xx = np.meshgrid(c, c, indexing="ij")
    r = np.sqrt((1 - xx) ** 2 + (1 - yy) ** 2)
    out["tl"] = smooth(1 - r); out["tr"] = out["tl"][:, ::-1]; out["bl"] = out["tl"][::-1, :]; out["br"] = out["bl"][:, ::-1]
    return out


def hole(n=128):
    """The ground's clearing round a vignette or an emblem: clear within 0.9 R, back to full at 1.6 R; the
    mask's box is 3.2 R across."""
    c = (np.arange(n) + 0.5) / n * 2 - 1
    yy, xx = np.meshgrid(c, c, indexing="ij")
    dd = np.sqrt(xx ** 2 + yy ** 2) * 1.6     # in R
    return 1 - np.clip((dd - 0.9) / 0.7, 0, 1)


# The printed emblems' MOD pieces on print.tga (BookChrome's A.emblem: x, y, w, h)
EMBLEMS = {"skull": (746, 2, 220, 192), "blades": (262, 2, 256, 192), "horn": (524, 198, 170, 170),
           "banner": (176, 198, 170, 170), "shield": (159, 372, 153, 115)}


def emblem_masks(book):
    pr = np.array(Image.open(book / "print.tga").convert("RGB")).astype(float)
    for name, (x, y, w, h) in EMBLEMS.items():
        ink = (255 - pr[y:y + h, x:x + w].min(-1)) > 12
        ink = ndi.binary_dilation(ink, iterations=3)
        a = np.zeros((256, 256))            # power-of-two sides: the emblem at the top-left, Lua maps 256 px
        a[:h, :w] = ndi.gaussian_filter(ink.astype(float), 1.0)
        mask(np.clip(a * 1.6, 0, 1)).save(book / ("etch-emb-%s.tga" % name), compression="tga_rle")


def build():
    book = ROOT / "Art" / "book"
    sheet = np.zeros((1024, 1024, 4), "uint8"); sheet[..., :3] = INK.astype("uint8")
    g = np.array(Image.open(ART / "etch-ground.png")).astype(float) / 255 * 0.5
    sheet[0:622, 0:475] = engrave(g)
    sheet[0:96, 480:576] = engrave(corner_piece())
    for i, kind in enumerate(("vigL", "vigR", "ray")):
        sheet[624:1024, i * 336:(i + 1) * 336] = engrave(sprite(kind))
    Image.fromarray(sheet, "RGBA").save(book / "etch.tga", compression="tga_rle")
    run = np.zeros((1024, 1024, 4), "uint8"); run[..., :3] = INK.astype("uint8")
    run[0:SH, 0:SW] = engrave(runners())
    Image.fromarray(run, "RGBA").save(book / "etch-run.tga", compression="tga_rle")
    for k, a in fades().items():
        mask(a).save(book / ("etch-fade-%s.tga" % k), compression="tga_rle")
    mask(hole()).save(book / "etch-hole.tga", compression="tga_rle")
    emblem_masks(book)
    print("wrote", book / "etch.tga", book / "etch-run.tga", "and the masks")


if __name__ == "__main__":
    build()
