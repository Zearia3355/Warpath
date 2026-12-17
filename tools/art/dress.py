"""Page dressing (3.9.0): small repeated ornament printed on the paper, in the book's ink.

Writes Art/book/dress.tga (1024 x 1024, BLEND: RGB the ink, alpha the print's strength).
  pattern   0, 0, 480, 640     an all-over diaper of tiny sigils, faint (one page's worth; both pages use it)
  colL      488, 0, 24, 600    the vine column down the left page's spine edge
  colR      520, 0, 24, 600    the same, mirrored, for the right page
  flourish  560, 0, 256, 24    the heading ornament's scrolls (white: tinted rubric by vertex colour)
  corner    560, 32, 96, 96    the outer top corner piece (left page; the right page flips it)
  hedera    672, 32, 24, 16    the ivy leaf ending a chronicle's prose (white: tinted by vertex colour)
  tail      704, 32, 176, 32   the tailpiece under a page's closing note (white: tinted)
Run from the repo root: python tools/art/dress.py
"""
import math, random, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageChops
ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "art"))
from printing import stroke, jitter, bez, curl

U = 4
INK = (132, 75, 28)        # the printed border's ink on the paper
DEEP = (70, 38, 12)        # the column's ink: it lies in the spine's shadow

def P(pts): return [(x * U, y * U) for x, y in pts]
def pen(d, pts, w, seed=0, taper=(0, 0), swell=0.0, j=0.05):
    stroke(d, jitter(P(pts), j * U, seed), w * U, taper=taper, seed=seed, swell=swell)
def dot(d, x, y, r): d.ellipse([(x - r) * U, (y - r) * U, (x + r) * U, (y + r) * U], fill=255)
def loz(d, x, y, lx, ly): d.polygon(P([(x, y - ly), (x + lx, y), (x, y + ly), (x - lx, y)]), fill=255)
def circ(cx, cy, r, a0=0, a1=360, n=24):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
def leaf(d, x, y, ang, L, W):
    ca, sa = math.cos(ang), math.sin(ang); pts = []
    for i in range(13):
        t = i / 12; w = W * math.sin(math.pi * t) ** 0.8; pts.append((x + ca * L * t - sa * w, y + sa * L * t + ca * w))
    for i in range(12, -1, -1):
        t = i / 12; w = W * math.sin(math.pi * t) ** 0.8; pts.append((x + ca * L * t + sa * w * 0.3, y + sa * L * t - ca * w * 0.3))
    d.polygon(P(pts), fill=255)

# ---------------------------------------------------------------- the sigils: alchemical marks, 9 px
def sig(d, k, x, y, s=5.0, w=1.0):
    if k == 0:   # fire
        pen(d, [(x, y - s), (x + s, y + s * .8), (x - s, y + s * .8), (x, y - s)], w)
    elif k == 1: # water
        pen(d, [(x, y + s), (x + s, y - s * .8), (x - s, y - s * .8), (x, y + s)], w)
    elif k == 2: # air
        pen(d, [(x, y - s), (x + s, y + s * .8), (x - s, y + s * .8), (x, y - s)], w); pen(d, [(x - s * .9, y + s * .1), (x + s * .9, y + s * .1)], w)
    elif k == 3: # sun
        pen(d, circ(x, y, s * .85), w); dot(d, x, y, .8)
    elif k == 4: # moon
        pen(d, circ(x + s * .1, y, s * .85, 70, 290), w); pen(d, circ(x + s * .55, y, s * .6, 110, 250), w * .8)
    elif k == 5: # salt
        pen(d, circ(x, y, s * .85), w); pen(d, [(x - s * .85, y), (x + s * .85, y)], w)
    elif k == 6: # mercury
        pen(d, circ(x, y - s * .1, s * .5), w); pen(d, circ(x, y - s * .9, s * .45, 20, 160), w)
        pen(d, [(x, y + s * .4), (x, y + s * 1.1)], w); pen(d, [(x - s * .35, y + s * .8), (x + s * .35, y + s * .8)], w)
    elif k == 7: # star
        for a in range(4):
            an = a * math.pi / 4; pen(d, [(x - s * math.cos(an), y - s * math.sin(an)), (x + s * math.cos(an), y + s * math.sin(an))], w * .9)

def pattern(d, W, H):
    """The page's ground: free-running scrollwork in the corner piece's hand, with no lattice. Stems wander
    with a slowly turning bend, throw off tendrils that bend the other way, and every end winds into a
    spiral. A coarse occupancy map keeps strokes from crossing, so the ground reads as one drawn surface."""
    rr = random.Random(1916)
    C = 7; gw, gh = W // C + 3, H // C + 3
    occ = [[0] * gw for _ in range(gh)]
    def free(x, y, own):
        i, j = int(x // C) + 1, int(y // C) + 1
        if not (0 <= i < gw and 0 <= j < gh): return False
        v = occ[j][i]; return v == 0 or v == own
    def mark(x, y, own):
        i, j = int(x // C) + 1, int(y // C) + 1
        if 0 <= i < gw and 0 <= j < gh and occ[j][i] == 0: occ[j][i] = own
    uid = [0]
    def grow(x, y, h, bend, maxL, w0, depth):
        uid[0] += 1; own = uid[0]
        pts = [(x, y)]; L = 0.0; nextb = rr.uniform(26, 40)
        while L < maxL:
            bend += rr.uniform(-0.004, 0.004) + 0.0009 * (1 if bend >= 0 else -1); bend = max(-0.11, min(0.11, bend))
            h += bend; nx, ny = x + math.cos(h) * 1.5, y + math.sin(h) * 1.5
            # look ahead a little for a collision
            ax, ay = x + math.cos(h) * 6, y + math.sin(h) * 6
            if not free(ax, ay, own) or not (-12 < nx < W + 12 and -12 < ny < H + 12): break
            x, y = nx, ny; pts.append((x, y)); L += 1.5
            if len(pts) > 5: mark(*pts[-5], own)
            if depth < 1 and L > nextb and L < maxL - 10:
                nextb = L + rr.uniform(32, 50)
                sg = 1 if bend >= 0 else -1
                bh = h - sg * rr.uniform(0.7, 1.1)
                grow(x + math.cos(bh) * 2, y + math.sin(bh) * 2, bh, -sg * rr.uniform(0.05, 0.08), rr.uniform(18, 34), w0 * 0.7, depth + 1)
                if rr.random() < 0.5:
                    leaf(d, x, y, h + sg * 1.2, rr.uniform(5, 7.5), 1.7)
        if len(pts) < 6: return
        sg = 1 if bend >= 0 else -1
        r0 = rr.uniform(4.5, 6.5) if depth == 0 else rr.uniform(2.8, 4.0)
        cx, cy = x + math.cos(h + sg * math.pi / 2) * r0, y + math.sin(h + sg * math.pi / 2) * r0
        sp = curl(cx, cy, r0, 0.86, h - sg * math.pi / 2, sgn=sg)
        if all(free(px, py, own) or True for px, py in sp):
            pts += sp
        for px, py in pts[-len(sp):]: mark(px, py, own)
        for px, py in pts[-5:]: mark(px, py, own)
        pen(d, pts, w0, taper=(0.25, 0.7), swell=0.5, seed=500 + own)
    seeds = []
    for _ in range(4000):
        x, y = rr.uniform(0, W), rr.uniform(0, H)
        if all((x - a) ** 2 + (y - b) ** 2 > 52 ** 2 for a, b in seeds): seeds.append((x, y))
    rr.shuffle(seeds)
    for x, y in seeds:
        if not free(x, y, -1): continue
        grow(x, y, rr.uniform(0, 2 * math.pi), rr.choice((-1, 1)) * rr.uniform(0.025, 0.05), rr.uniform(60, 120), 1.45, 0)

# ---------------------------------------------------------------- the vine column
def quatrefoil(d, x, y, r, w=0.7):
    for k in range(4):
        a = k * math.pi / 2
        pen(d, circ(x + math.cos(a) * r, y + math.sin(a) * r, r, 0, 360, 20), w)
    dot(d, x, y, r * 0.45)

def column(d, ox, W, H, flip):
    """The spine's climbing vine: a straight stem (the one rigid line on the page, kept for the gutter),
    with tendrils springing from it in turn, left and right, each winding into a spiral like the page's
    own scrollwork, a leaf at most joints. Seeded per side, so the two columns are not mirror copies;
    the rhythm drifts a little so no repeat shows."""
    rr = random.Random(7 if flip else 3)
    cx = ox + W / 2
    top, bot = 14, H - 14
    pen(d, [(cx, top), (cx, bot)], 1.0, taper=(0.05, 0.05), seed=11 + flip)
    y = top + 10; side = 1 if flip else -1
    while y < bot - 14:
        side = -side
        size = rr.uniform(0.8, 1.15)
        reach = 8.0 * size
        ty = y + rr.uniform(5.5, 8.5) * size
        tip = (cx + side * reach, ty)
        stem = bez((cx, y), (cx + side * reach * 0.55, y - 1.5), tip, 14)
        cr = curl(tip[0] - side * 2.6 * size, tip[1], 2.6 * size, 0.86, math.radians(0 if side > 0 else 180), sgn=side)
        pen(d, stem + cr, 0.85, taper=(0.1, 0.6), seed=int(y * 3) + flip)
        if rr.random() < 0.7:
            leaf(d, cx, y + 1, -math.pi / 2 - side * rr.uniform(0.5, 0.85), rr.uniform(4.2, 5.6), 1.4)
        if rr.random() < 0.3:
            dot(d, cx - side * 2.4, y + 4.5, 0.75)
        y += rr.uniform(15, 20)
    for yy, s in ((top, -1), (bot, 1)):
        for sd in (-1, 1):
            cr = curl(cx + sd * 3.2, yy + s * 0.5, 3.0, 0.86, math.radians(-90 * s), sgn=sd * s)
            pen(d, [(cx, yy)] + cr, 0.9, taper=(0.1, 0.6), seed=90 + sd)
        dot(d, cx, yy + s * 2.0, 1.1)

# ---------------------------------------------------------------- the heading flourish
def flourish(d, ox, oy, W, H):
    """The printer's swell: from the title's diamond each way a line that swells then thins to a hairline,
    turns down into a spiral, with a small counter-curl near the centre (the diamonds stay the book's own)."""
    cy = oy + H / 2 - 1; cx = ox + W / 2
    for s in (-1, 1):
        x0 = cx + s * 17
        L = 96
        # a wedge: 2.6 px at the diamond, a hairline at the end, the lower edge a touch curved
        up = [(x0 + s * t, cy - 1.6 * (1 - t / L) ** 1.3 - 0.3) for t in range(0, L + 1)]
        lo = [(x0 + s * t, cy + 1.6 * (1 - t / L) ** 1.3 + 0.3) for t in range(L, -1, -1)]
        d.polygon(P(up + lo), fill=255)
        # the end spiral, hanging below the line's end
        sp = curl(x0 + s * (L + 3.0), cy + 3.2, 3.2, 1.1, math.radians(-90), sgn=s)
        pen(d, [(x0 + s * L, cy)] + sp, 0.9, taper=(0.1, 0.7), seed=12 + s)
        # the counter-curl above, near the centre
        cc = curl(x0 + s * 12, cy - 3.2, 3.0, 0.9, math.radians(90), sgn=-s)
        pen(d, [(x0 + s * 4, cy)] + list(reversed(cc))[::-1], 0.8, taper=(0.2, 0.6), seed=14 + s)
        dot(d, x0 + s * (L * 0.62), cy + 3.4, 0.75)
        dot(d, x0 + s * (L * 0.70), cy + 3.4, 0.6)

# ---------------------------------------------------------------- the corner piece
def corner(d, ox, oy, S):
    """The outer top corner: a rosette in a ring on the corner point, and from it an arm along each rule:
    a swelling stem that rolls into a scroll, a counter-scroll inside it, two leaves and a trail of dots."""
    x, y = ox + 9, oy + 9
    pen(d, circ(x, y, 8.5, 0, 360, 40), 1.1, seed=21)
    pen(d, circ(x, y, 6.0, 0, 360, 40), 0.5, seed=23)
    for k in range(8):
        an = k * math.pi / 4
        leaf(d, x + math.cos(an) * 1.2, y + math.sin(an) * 1.2, an, 4.6, 1.4)
    dot(d, x, y, 1.3)
    for horiz in (True, False):
        def Q(a, b, k=0.78): return (x + a * k, y + b) if horiz else (x + b, y + a * k)
        sg = 1 if horiz else -1
        stem = bez(Q(10, 1), Q(34, 13), Q(58, 5), 40)
        cr = curl(*Q(63, 9.5), 5.2, 0.9, math.radians(-90 if horiz else 180), sgn=sg)
        pen(d, stem + cr, 1.7, taper=(0.15, 0.55), swell=0.45, seed=22 + horiz)
        inner = bez(Q(26, 10), Q(36, 19), Q(46, 15), 20)
        ci = curl(*Q(46, 12.5), 2.8, 0.85, math.radians(90 if horiz else 0), sgn=-sg)
        pen(d, inner + ci, 0.9, taper=(0.2, 0.6), seed=40 + horiz)
        a = 0.0 if horiz else math.pi / 2
        leaf(d, *Q(20, 7), a + (0.6 if horiz else -0.6), 10, 2.4)
        leaf(d, *Q(44, 9.5), a + (-0.7 if horiz else 0.7), 8, 2.0)
        for t, r in ((70, 0.9), (76, 0.7), (81, 0.55)):
            dot(d, *Q(t, 3), r)

def hedera(d, ox, oy):
    """The printer's ivy leaf (an end-of-prose mark): a heart-shaped leaf on a curled stalk, 22 x 14."""
    cx, cy = ox + 13, oy + 7
    pts = []
    for i in range(41):
        t = i / 40 * 2 * math.pi
        hx = 16 * math.sin(t) ** 3
        hy = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((cx + hx * 0.36, cy + hy * 0.36))
    # turned on its side, point to the right
    pts = [(cx + (py - cy), cy - (px - cx)) for px, py in pts]
    d.polygon(P(pts), fill=255)
    pen(d, [(cx - 3, cy), (cx + 3, cy)], 0.5)
    st = curl(cx - 8.5, cy - 1.5, 2.6, 0.8, math.radians(90), sgn=1)
    pen(d, [(cx - 5, cy)] + st, 0.9, taper=(0.1, 0.6))

def tail(d, ox, oy, W):
    """The tailpiece (cul-de-lampe): the heading swell, a shorter swell under it, and the ivy leaf hanging
    at the centre, the three narrowing to a point."""
    cx = ox + W / 2
    for (y, L, w) in ((oy + 5, 70, 1.5), (oy + 12, 38, 1.1)):
        for s in (-1, 1):
            x0 = cx + s * 6
            up = [(x0 + s * t, y - w * (1 - t / L) ** 1.3 - 0.25) for t in range(0, L + 1)]
            lo = [(x0 + s * t, y + w * (1 - t / L) ** 1.3 + 0.25) for t in range(L, -1, -1)]
            d.polygon(P(up + lo), fill=255)
        loz(d, cx, y, 3.0 if L > 50 else 2.2, 2.2 if L > 50 else 1.6)
    for s in (-1, 1):
        sp = curl(cx + s * 79, oy + 8, 3.0, 1.0, math.radians(-90), sgn=s)
        pen(d, [(cx + s * 76, oy + 5)] + sp, 0.9, taper=(0.1, 0.7))
    # the leaf, point down
    ly = oy + 22
    pts = []
    for i in range(41):
        t = i / 40 * 2 * math.pi
        hx = 16 * math.sin(t) ** 3
        hy = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((cx + hx * 0.3, ly - hy * 0.3))
    d.polygon(P(pts), fill=255)

def mottle(size, seed, lo):
    rr = random.Random(seed); w, h = size
    n = Image.new("L", (w // 22 + 2, h // 22 + 2)); n.putdata([rr.randint(int(lo * 255), 255) for _ in range(n.width * n.height)])
    return n.resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(5))

STRENGTH = {"pattern": 0.0, "col": 0.58, "flourish": 1.0, "corner": 0.52}

def build():
    W, H = 1024, 1024
    out = Image.new("RGBA", (W, H), INK + (0,))
    def layer(fn, box, k, col):
        m = Image.new("L", (W * U, H * U), 0); fn(ImageDraw.Draw(m))
        m = m.filter(ImageFilter.GaussianBlur(0.3 * U)).resize((W, H), Image.LANCZOS)
        a = m.point(lambda v: int(v * k))
        if k < 1: a = ImageChops.multiply(a, mottle((W, H), 31, 0.8))
        piece = Image.new("RGBA", (W, H), col + (0,)); piece.putalpha(a)
        out.paste(piece.crop(box), box[:2])
    layer(lambda d: pattern(d, 480, 640), (0, 0, 480, 640), STRENGTH["pattern"], INK)
    layer(lambda d: column(d, 488, 24, 560, False), (488, 0, 512, 560), STRENGTH["col"], DEEP)
    layer(lambda d: column(d, 520, 24, 560, True), (520, 0, 544, 560), STRENGTH["col"], DEEP)
    layer(lambda d: flourish(d, 560, 0, 256, 24), (560, 0, 816, 24), 1.0, (255, 255, 255))
    layer(lambda d: corner(d, 560, 32, 96), (560, 32, 656, 128), STRENGTH["corner"], INK)
    layer(lambda d: hedera(d, 672, 32), (672, 32, 696, 48), 1.0, (255, 255, 255))
    layer(lambda d: tail(d, 704, 32, 176), (704, 32, 880, 64), 1.0, (255, 255, 255))
    return out

if __name__ == "__main__":
    im = build(); dst = ROOT / "Art" / "book" / "dress.tga"; im.save(dst, compression="tga_rle"); print("wrote", dst, dst.stat().st_size)
