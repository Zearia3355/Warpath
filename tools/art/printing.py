"""Printed tone-on-tone art for the chronicle (3.8.5-test7): the in-page frame and the five emblems.

Ported from the design sessions' scripts (review2/pages/paint.py: the pen, the frame, the horn and the banner
devices; review2/ledger/kit.py: the ink kit, the skull and the crossed blades). Drawn here, MIT, as the addon.

Everything printed is "the paper a shade darker, with a lit lip": per channel that is exactly
    page' = page * MOD + ADD
so each piece ships as two textures drawn over the page in that order: one with blend mode MOD (white where
nothing is printed) and one with blend mode ADD (black where nothing is lit). That holds on any paper tone,
the gutter's shadow included, which a baked BLEND colour would not.
"""
import math, random, contextlib
from PIL import Image, ImageDraw, ImageFilter, ImageChops

SS = 4

# ================================================================== the pages session's pen (paint.py)
import math, random
from PIL import Image, ImageDraw, ImageFilter, ImageChops

INK = (52, 30, 12)
RUB = (128, 24, 14)
RUB_LIT = (190, 64, 40)
GOLD, GOLD_LIT, GOLD_DK = (204, 150, 58), (250, 214, 120), (120, 72, 20)
OUT = (34, 16, 6)
SS = 4
# ------------------------------------------------------------------ pen
def jitter(pts, amt, seed):
    rr = random.Random(seed)
    out, o = [], 0.0
    for x, y in pts:
        o = 0.6 * o + rr.uniform(-amt, amt)
        out.append((x + o, y + rr.uniform(-amt, amt) * 0.6))
    return out


def bez(a, c, b, n=40):
    return [((1 - u) ** 2 * a[0] + 2 * (1 - u) * u * c[0] + u * u * b[0],
             (1 - u) ** 2 * a[1] + 2 * (1 - u) * u * c[1] + u * u * b[1]) for u in [i / n for i in range(n + 1)]]


def curl(cx, cy, r0, turns, a0, sgn=1, n=60):
    """A spiral curl ending at its centre: the scroll terminal of a pen flourish."""
    pts = []
    for i in range(n + 1):
        u = i / n
        a = a0 + sgn * u * turns * 2 * math.pi
        r = r0 * (1 - 0.78 * u)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def stroke(d, pts, w, fill=255, taper=(0.35, 0.35), seed=0, swell=0.25):
    """A pen stroke along pts: width swells mid-stroke and tapers at the ends, a little uneven."""
    rr = random.Random(seed)
    n = len(pts)
    if n < 2:
        return
    L, cum = 0.0, [0.0]
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        L += math.hypot(bx - ax, by - ay)
        cum.append(L)
    left, right = [], []
    nz = 0.0
    for i, (x, y) in enumerate(pts):
        u = cum[i] / (L or 1)
        t0 = min(1.0, u / taper[0]) if taper[0] else 1.0
        t1 = min(1.0, (1 - u) / taper[1]) if taper[1] else 1.0
        nz = 0.7 * nz + rr.uniform(-0.12, 0.12)
        ww = w * (0.35 + 0.65 * min(t0, t1) ** 0.7) * (1 + swell * math.sin(u * math.pi) + nz) / 2
        j, k = min(n - 1, i + 1), max(0, i - 1)
        tx, ty = pts[j][0] - pts[k][0], pts[j][1] - pts[k][1]
        tl = math.hypot(tx, ty) or 1
        nx, ny = -ty / tl, tx / tl
        left.append((x + nx * ww, y + ny * ww))
        right.append((x - nx * ww, y - ny * ww))
    d.polygon(left + right[::-1], fill=fill)


def rgba(mask, col):
    im = Image.new("RGBA", mask.size, col + (0,))
    im.putalpha(mask)
    return im


def shrink(im, k=SS):
    return im.resize((im.width // k, im.height // k), Image.LANCZOS)


def ink_soak(mask, seed):
    """Ink on paper: the edge softened a hair, the body a little uneven where the pen ran dry."""
    rr = random.Random(seed)
    w, h = mask.size
    n = Image.new("L", (w // 24 + 2, h // 24 + 2))
    n.putdata([rr.randint(200, 255) for _ in range(n.width * n.height)])
    n = n.resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(6))
    return ImageChops.multiply(mask.filter(ImageFilter.GaussianBlur(0.8)), n)


# ------------------------------------------------------------------ printed tone-on-tone
def frame_mask(w, h, seed=1, corner=30, band=True, head=None, corners="medallion"):
    """A printed border: an outer pen rule that swells and tapers, a thin inner rule, the corners cut by an
    inward quarter-arc holding a curl and a small lozenge (each corner a little different), and optional
    small rosettes at the middle of the long sides. head: (text width) leaves a gap at the top for a label."""
    W, H = w * SS, h * SS
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    rr = random.Random(seed)
    c = corner * SS
    o = 2 * SS                                   # outer rule's inset (round 4: slimmer)
    i_ = 6 * SS                                  # inner rule's inset
    def edge_runs(inset, wid, sd):
        # four edges, each a pen stroke between the corner notches
        k = c - inset * 0.3
        runs = [[(k, inset), (W - k, inset)], [(W - inset, k), (W - inset, H - k)],
                [(W - k, H - inset), (k, H - inset)], [(inset, H - k), (inset, k)]]
        for j, (a, b) in enumerate(runs):
            n = 40
            pts = [(a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n) for t in range(n + 1)]
            if head and j == 0 and inset == o:
                gap = head * SS / 2 + 14 * SS
                left = [p for p in pts if p[0] < W / 2 - gap]
                rightp = [p for p in pts if p[0] > W / 2 + gap]
                for part in (left, rightp):
                    stroke(d, jitter(part, 0.35 * SS, sd + j), wid, taper=(0.04, 0.04), seed=sd + j, swell=0.10)
                continue
            stroke(d, jitter(pts, 0.35 * SS, sd + j), wid, taper=(0.06, 0.06), seed=sd + j, swell=0.10)
    # the border band between the two rules, printed paler than the rules (the spellbook's band)
    bd = Image.new("L", (W, H), 0)
    bdd = ImageDraw.Draw(bd)
    bdd.rectangle((o, o, W - o, H - o), fill=70)
    bdd.rectangle((i_, i_, W - i_, H - i_), fill=0)
    for cx_, cy_ in (((0, 0), (W, 0), (W, H), (0, H)) if corners == "medallion" else ()):
        bdd.ellipse((cx_ - c * 0.8, cy_ - c * 0.8, cx_ + c * 0.8, cy_ + c * 0.8), fill=0)
    if head:
        gap = head * SS / 2 + 14 * SS
        bdd.rectangle((W / 2 - gap, 0, W / 2 + gap, i_ + SS), fill=0)
    m.paste(ImageChops.lighter(m, bd))
    d = ImageDraw.Draw(m)
    edge_runs(o, 2.4 * SS, seed * 10)
    edge_runs(i_, 1.1 * SS, seed * 10 + 5)
    if corners == "medallion":
        # corners: a printed medallion (a mid-tone disc in a double ring, a lozenge at its heart, four spokes),
        # with an acanthus flourish springing from it along each edge and curling back: a device, not a scratch
        for k_, (cx, cy, sx, sy) in enumerate(((0, 0, 1, 1), (W, 0, -1, 1), (W, H, -1, -1), (0, H, 1, -1))):
            mx, my = cx + sx * 9.5 * SS, cy + sy * 9.5 * SS
            R1 = (8.6 + rr.uniform(-0.3, 0.3)) * SS
            d.ellipse((mx - R1, my - R1, mx + R1, my + R1), fill=150)
            ring = [(mx + math.cos(t / 40 * 2 * math.pi) * R1, my + math.sin(t / 40 * 2 * math.pi) * R1) for t in range(41)]
            stroke(d, jitter(ring, 0.25 * SS, seed + k_), 2.8 * SS, taper=(0, 0), seed=seed + k_, swell=0.05)
            r2 = R1 * 0.62
            ring2 = [(mx + math.cos(t / 30 * 2 * math.pi) * r2, my + math.sin(t / 30 * 2 * math.pi) * r2) for t in range(31)]
            stroke(d, ring2, 1.3 * SS, fill=255, taper=(0, 0), seed=seed + 3 + k_)
            for t in range(4):
                an = t * math.pi / 2 + math.pi / 4
                d.line([(mx + math.cos(an) * r2, my + math.sin(an) * r2), (mx + math.cos(an) * R1, my + math.sin(an) * R1)],
                       fill=255, width=int(1.3 * SS))
            q = 3.8 * SS
            d.polygon([(mx, my - q), (mx + q, my), (mx, my + q), (mx - q, my)], fill=255)
            # flourishes: one along the top or bottom edge, one along the side, each ending in a curl turned inward
            for along in ("h", "v"):
                if along == "h":
                    p0 = (mx + sx * R1 * 0.8, my + sy * R1 * 0.55)
                    p2 = (mx + sx * (R1 + 26 * SS), my + sy * 5 * SS)
                    p1 = (mx + sx * (R1 + 10 * SS), my + sy * 11 * SS)
                    cc = curl(p2[0] - sx * 0.5 * SS, p2[1] + sy * 4.2 * SS, 4.2 * SS, 0.8, math.radians(-90 * sy), sgn=sx * sy)
                else:
                    p0 = (mx + sx * R1 * 0.55, my + sy * R1 * 0.8)
                    p2 = (mx + sx * 5 * SS, my + sy * (R1 + 26 * SS))
                    p1 = (mx + sx * 11 * SS, my + sy * (R1 + 10 * SS))
                    cc = curl(p2[0] + sx * 4.2 * SS, p2[1] - sy * 0.5 * SS, 4.2 * SS, 0.8, math.radians(180 if sx > 0 else 0), sgn=-sx * sy)
                stroke(d, bez(p0, p1, p2, 24) + cc, 3.0 * SS, taper=(0.3, 0.55), seed=seed + 11 + k_, swell=0.4)
    else:   # plain: the book already prints medallions in its own border; the list frame keeps a quiet
            # corner: the rules cross and stop past each other, a small lozenge in the crossing
        for cx, cy, sx, sy in ((0, 0, 1, 1), (W, 0, -1, 1), (W, H, -1, -1), (0, H, 1, -1)):
            lx, ly = cx + sx * o, cy + sy * o
            q = 2.6 * SS
            d.polygon([(lx, ly - q), (lx + q, ly), (lx, ly + q), (lx - q, ly)], fill=255)
            stroke(d, [(cx + sx * o, cy + sy * (o + 3 * SS)), (cx + sx * o, cy + sy * c)], 2.4 * SS, taper=(0.5, 0), seed=7)
            stroke(d, [(cx + sx * (o + 3 * SS), cy + sy * o), (cx + sx * c, cy + sy * o)], 2.4 * SS, taper=(0.5, 0), seed=8)
    # small rosettes at the middle of the long sides (left and right), quiet; none with plain corners
    for sx_ in ((o, W - o) if corners == "medallion" else ()):
        cy_ = H / 2
        for t in range(4):
            a = t * math.pi / 2 + 0.3
            pts = bez((sx_, cy_), (sx_ + math.cos(a) * 7 * SS, cy_ + math.sin(a) * 7 * SS),
                      (sx_ + math.cos(a + 0.9) * 4 * SS, cy_ + math.sin(a + 0.9) * 4 * SS), 16)
            stroke(d, pts, 1.6 * SS, taper=(0.2, 0.6), seed=seed + 30 + t)
        d.ellipse((sx_ - 2.2 * SS, cy_ - 2.2 * SS, sx_ + 2.2 * SS, cy_ + 2.2 * SS), fill=255)
    return shrink(m).filter(ImageFilter.GaussianBlur(0.35))


def _gem(im, x, y, r, col, lit, outline=OUT):
    d = ImageDraw.Draw(im)
    d.polygon([(x, y - r - SS), (x + r + SS, y), (x, y + r + SS), (x - r - SS, y)], fill=outline + (255,))
    d.polygon([(x, y - r), (x + r, y), (x, y + r), (x - r, y)], fill=col + (255,))
    d.polygon([(x, y - r), (x - r, y), (x - r * 0.2, y - r * 0.2)], fill=lit + (255,))


def tail_horn(w=168, h=84, seed=8):
    """A war horn: tapering curved body inked, engraved bands of hatching between gilt rings (outlined, lit),
    the bell's open mouth in shadow, a strap looping under, a rubric cord with a tassel."""
    W, H = w * SS, h * SS
    mk = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mk)
    a, c, b = (W * 0.15, H * 0.34), (W * 0.45, H * 0.86), (W * 0.82, H * 0.22)
    N = 90
    spine = bez(a, c, b, N)
    top, bot = [], []
    for i, (x, y) in enumerate(spine):
        u = i / N
        r = (0.034 + 0.17 * u ** 1.5) * H
        j, k = min(N, i + 1), max(0, i - 1)
        tx, ty = spine[j][0] - spine[k][0], spine[j][1] - spine[k][1]
        L = math.hypot(tx, ty) or 1
        nx, ny = -ty / L, tx / L
        top.append((x + nx * r, y + ny * r))
        bot.append((x - nx * r, y - ny * r))
    body = jitter(top, 0.4 * SS, seed) + jitter(bot[::-1], 0.4 * SS, seed + 1)
    d.polygon(body, fill=255)
    # engraving: curved hatch rings across the lower half of the body (shadow side)
    for i in range(6, N - 6, 3):
        tx_, ty_ = top[i]
        bx_, by_ = bot[i]
        mx, my = (tx_ * 0.45 + bx_ * 0.55), (ty_ * 0.45 + by_ * 0.55)
        d.line([(mx, my), (bx_ * 0.9 + tx_ * 0.1, by_ * 0.9 + ty_ * 0.1)], fill=0, width=int(0.8 * SS))
    # a lit line along the upper edge (cut)
    hl = [((t[0] * 3 + s[0]) / 4, (t[1] * 3 + s[1]) / 4) for t, s in list(zip(top, spine))[10:N - 10]]
    stroke(d, hl, 1.4 * SS, fill=0, taper=(0.3, 0.3), seed=seed + 3)
    # the bell's mouth
    bx, by = spine[-1]
    r = 0.17 * H
    d.ellipse((bx - r * 0.45, by - r, bx + r * 0.45, by + r), fill=255)
    d.ellipse((bx - r * 0.30, by - r * 0.78, bx + r * 0.30, by + r * 0.78), fill=0)
    # strap: a loop under the horn, two rings
    s0, s1 = bot[int(0.30 * N)], bot[int(0.80 * N)]
    loop = bez(s0, (W * 0.50, H * 1.15), s1, 40)
    stroke(d, loop, 2.6 * SS, taper=(0.05, 0.05), seed=seed + 4, swell=0.1)
    mk = ink_soak(mk, seed)
    im = rgba(mk, INK)
    dd = ImageDraw.Draw(im)
    # gilt bands, outlined, lit on the upper side
    for u in (0.30, 0.56, 0.80):
        i = int(u * N)
        p0, p1 = top[i], bot[i]
        q0, q1 = top[i + 2], bot[i + 2]
        dd.polygon([p0, q0, q1, p1], fill=GOLD + (255,), outline=OUT + (255,))
        dd.line([p0, q0], fill=GOLD_LIT + (255,), width=int(1.2 * SS))
    # the bell's rim in gilt
    dd.ellipse((bx - r * 0.45, by - r, bx + r * 0.45, by + r), outline=OUT + (255,), width=int(2.4 * SS))
    dd.ellipse((bx - r * 0.42, by - r * 0.95, bx + r * 0.42, by + r * 0.95), outline=GOLD + (255,), width=int(1.4 * SS))
    dd.arc((bx - r * 0.42, by - r * 0.95, bx + r * 0.42, by + r * 0.95), 180, 280, fill=GOLD_LIT + (255,), width=int(1.4 * SS))
    for (ax, ay) in (s0, s1):
        dd.ellipse((ax - 2.6 * SS, ay - 2.6 * SS, ax + 2.6 * SS, ay + 2.6 * SS), outline=OUT + (255,), width=int(1.6 * SS))
    # a rubric cord at the mouthpiece with a tassel
    tx, ty = spine[3]
    cord = bez((tx, ty), (tx - 0.04 * W, ty + 0.18 * H), (tx + 0.01 * W, ty + 0.36 * H), 20)
    cm = Image.new("L", (W, H), 0)
    stroke(ImageDraw.Draw(cm), cord, 1.8 * SS, taper=(0.1, 0.1), seed=seed + 9)
    im.alpha_composite(rgba(cm, RUB))
    ex, ey = cord[-1]
    dd.polygon([(ex - 3 * SS, ey), (ex + 3 * SS, ey), (ex + 2 * SS, ey + 0.14 * H), (ex - 2 * SS, ey + 0.14 * H)],
               fill=RUB + (255,), outline=OUT + (255,))
    dd.line([(ex - 1.5 * SS, ey + SS), (ex - 1 * SS, ey + 0.12 * H)], fill=RUB_LIT + (255,), width=SS)
    return shrink(im)


def tail_banner(w=120, h=104, seed=2):
    """A war banner: inked pole and spearhead, crossbar with finials, swallow-tailed cloth in rubric with a dark
    outline, folds hatched, a gilt lozenge with a lit facet."""
    W, H = w * SS, h * SS
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    mk = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mk)
    cx = W * 0.5
    stroke(d, jitter([(cx, H * 0.10 + t * H * 0.0087) for t in range(101)], 0.25 * SS, seed), 3.2 * SS,
           taper=(0.02, 0.15), seed=seed, swell=0.05)
    d.polygon(jitter([(cx, 0), (cx + 4 * SS, H * 0.07), (cx, H * 0.12), (cx - 4 * SS, H * 0.07)], 0.3 * SS, seed + 1),
              fill=255)
    stroke(d, [(cx - W * 0.32 + t * W * 0.0064, H * 0.155) for t in range(101)], 2.8 * SS, taper=(0.08, 0.08), seed=seed + 2)
    for sx in (-1, 1):
        x = cx + sx * W * 0.32
        d.ellipse((x - 3 * SS, H * 0.155 - 3 * SS, x + 3 * SS, H * 0.155 + 3 * SS), fill=255)
    im.alpha_composite(rgba(ink_soak(mk, seed), INK))
    x0, x1 = cx - W * 0.27, cx + W * 0.27
    y0, y1 = H * 0.175, H * 0.82
    cloth = jitter([(x0, y0), (cx, y0 + SS), (x1, y0), (x1 + 0.02 * W, y1), (cx, y1 - 0.16 * H), (x0 - 0.015 * W, y1 + SS)],
                   0.4 * SS, seed + 3)
    dd = ImageDraw.Draw(im)
    dd.polygon(cloth, fill=OUT + (255,))
    inner = [(x0 + 2 * SS, y0 + 2 * SS), (x1 - 2 * SS, y0 + 2 * SS), (x1 - 1.5 * SS, y1 - 3 * SS),
             (cx, y1 - 0.16 * H - 3 * SS), (x0 + 1.5 * SS, y1 - 3 * SS)]
    dd.polygon(inner, fill=RUB + (255,))
    # light from the top left: the left third lit, the folds dark, hatching in the shadow folds
    dd.polygon([(x0 + 2 * SS, y0 + 2 * SS), (x0 + (x1 - x0) * 0.3, y0 + 2 * SS), (x0 + (x1 - x0) * 0.27, y1 - 0.06 * H),
                (x0 + 1.5 * SS, y1 - 3 * SS)], fill=(150, 34, 20, 255))
    for fx in (0.34, 0.68):
        xx = x0 + (x1 - x0) * fx
        stroke(dd, [(xx, y0 + 4 * SS), (xx + 0.01 * W, (y0 + y1) / 2), (xx + 0.015 * W, y1 - 0.14 * H)],
               3.0 * SS, fill=(74, 10, 6, 255), taper=(0.3, 0.4), seed=seed + 5)
        for k in range(6):
            yy = y0 + 0.1 * H + k * 0.08 * H
            dd.line([(xx + 2 * SS, yy), (xx + 6 * SS, yy + 2 * SS)], fill=(84, 12, 6, 255), width=SS)
    dd.line([(x0 + 3 * SS, y0 + 3 * SS), (x1 - 3 * SS, y0 + 3 * SS)], fill=RUB_LIT + (255,), width=SS)
    cy_ = (y0 + y1) / 2 - 0.04 * H
    _gem(im, cx, cy_, 0.085 * H, GOLD, GOLD_LIT)
    return shrink(im)


TAILS = {"horn": tail_horn, "banner": tail_banner}


# ------------------------------------------------------------------ printed devices (watermarks)
def device(kind, size, seed=4):
    """A large emblem as a print mask: a ring of two rules with tick marks and four small lozenges (a compass
    rose's ring, as the spellbook prints its arcs), holding crossed blades, a horn or a banner in silhouette.
    The silhouette keeps its engraving: light parts print lighter."""
    S2 = 2
    W = size * SS
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    c = W / 2
    rr = random.Random(seed)
    for r_, wd in ((0.47, 2.6), (0.42, 1.2)):
        pts = [(c + math.cos(t / 120 * 2 * math.pi) * W * r_, c + math.sin(t / 120 * 2 * math.pi) * W * r_) for t in range(121)]
        stroke(d, jitter(pts, 0.4 * SS, seed + int(r_ * 100)), wd * SS * size / 160, taper=(0, 0), seed=seed, swell=0.08)
    for t in range(48):
        a = t / 48 * 2 * math.pi + rr.uniform(-0.01, 0.01)
        r0, r1 = W * 0.425, W * (0.445 if t % 4 else 0.465)
        d.line([(c + math.cos(a) * r0, c + math.sin(a) * r0), (c + math.cos(a) * r1, c + math.sin(a) * r1)],
               fill=255, width=int(1.0 * SS * size / 160))
    for t in range(4):
        a = t * math.pi / 2 - math.pi / 2
        x, y = c + math.cos(a) * W * 0.47, c + math.sin(a) * W * 0.47
        q = 6 * SS * size / 160
        d.polygon([(x, y - q), (x + q, y), (x, y + q), (x - q, y)], fill=255)
    m = shrink(m)
    t = TAILS[kind]()
    k = size * 0.70 / max(t.size)
    t = t.resize((int(t.width * k), int(t.height * k)), Image.LANCZOS)
    a = t.getchannel("A")
    lum = t.convert("L")
    sil = ImageChops.multiply(a, lum.point(lambda v: 255 - int(v * 0.45))).point(lambda v: min(255, int(v * 1.5)))
    m.paste(ImageChops.lighter(m.crop(((size - t.width) // 2, (size - t.height) // 2,
                                       (size - t.width) // 2 + t.width, (size - t.height) // 2 + t.height)), sil),
            ((size - t.width) // 2, (size - t.height) // 2))
    return m.filter(ImageFilter.GaussianBlur(0.4))



# ================================================================== the ledger session's ink kit (kit.py)
LAY_MODE = ["print"]
PRINT_TONE = (206, 180, 146)
PRINT_ALPHA = [0.5]
IRON = (44, 30, 16)


class Ink:
    """A 4x mask the size of a region; draw into it, then lay it on the page as ink."""
    S = 4

    def __init__(self, x0, y0, w, h):
        self.x0, self.y0, self.w, self.h = int(x0), int(y0), int(w), int(h)
        self.m = Image.new("L", (self.w * self.S, self.h * self.S), 0)
        self.d = ImageDraw.Draw(self.m)

    def P(self, x, y):
        return ((x - self.x0) * self.S, (y - self.y0) * self.S)

    def dot(self, x, y, r, v=255):
        X, Y = self.P(x, y)
        R = r * self.S
        self.d.ellipse((X - R, Y - R, X + R, Y + R), fill=v)

    def pen(self, pts, w0, w1=None, v=255, steps=None, pool=True, shade=None):
        """A pen line through pts (page coords), width w0 -> w1 (page px). The nib lands and lifts: a small
        pool of ink at the start (and a lesser one at the end), the line swelling a touch between.
        shade: light from the top left; segments whose outside faces down-right get heavier (x shade),
        up-left lighter, as an engraver weights an outline."""
        w1 = w0 if w1 is None else w1
        segs = list(zip(pts[:-1], pts[1:]))
        L = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in segs) or 1
        acc = 0
        if LAY_MODE[0] == "print":
            w0, w1 = w0 * 1.5, w1 * 1.5
        gx = sum(q[0] for q in pts) / len(pts)
        gy = sum(q[1] for q in pts) / len(pts)
        span = max(1.0, max(math.hypot(q[0] - gx, q[1] - gy) for q in pts))
        for a, b in segs:
            l = math.hypot(b[0] - a[0], b[1] - a[1])
            n = max(1, int(l * 3))
            k = 1.0
            if shade and l > 0:
                mx, my = (a[0] + b[0]) / 2 - gx, (a[1] + b[1]) / 2 - gy
                f = (mx + my) / 1.414 / span                       # +1 down-right of the shape, -1 up-left
                k = 1 + (shade - 1) * max(0.0, f) * 1.4 - 0.35 * max(0.0, -f)
            for i in range(n + 1):
                t = i / n
                x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
                u = (acc + l * t) / L
                w = w0 + (w1 - w0) * u
                if pool:
                    w *= 1 + 0.08 * math.sin(math.pi * u) + 0.12 * max(0.0, 1 - u * L / 3.0) + 0.06 * max(0.0, 1 - (1 - u) * L / 2.0)
                self.dot(x, y, w * k / 2, v)
            acc += l

    def poly(self, pts, v=255):
        self.d.polygon([self.P(x, y) for x, y in pts], fill=v)

    def lay(self, im, col, alpha=0.92, grain=0.12, seed=1, edges=1.0, streak=0.0):
        """Lay the mask as ink: a body a little lighter than the full colour, ink pooled darker along the
        edges (where a real nib's ink dries thickest), a faint grain. In print mode (LAY_MODE), the mask is
        pressed into the paper instead: the paper's own colour a shade darker, lit on its upper-left lip."""
        mk = self.m.resize((self.w, self.h), Image.LANCZOS)
        box = (self.x0, self.y0)
        if LAY_MODE[0] == "print":
            region = im.crop((self.x0, self.y0, self.x0 + self.w, self.y0 + self.h))
            dark = ImageChops.multiply(region, Image.new("RGB", region.size, PRINT_TONE))
            im.paste(dark, box, mk.point(lambda v: int(v * PRINT_ALPHA[0])))
            # pressed in: the upper-left inner edge in shadow, the lower-right inner edge catching the light
            sh = ImageChops.subtract(mk, ImageChops.offset(mk, 1, 1))
            hi = ImageChops.subtract(mk, ImageChops.offset(mk, -1, -1))
            deep = ImageChops.multiply(region, Image.new("RGB", region.size, (170, 138, 100)))
            lit = Image.blend(region, Image.new("RGB", region.size, (255, 226, 170)), 0.5)
            im.paste(deep, box, sh.point(lambda v: int(v * PRINT_ALPHA[0])))
            im.paste(lit, box, hi.point(lambda v: int(v * PRINT_ALPHA[0] * 0.8)))
            return
def bezier(a, c, b, n=12):
    return [((1 - t) ** 2 * a[0] + 2 * (1 - t) * t * c[0] + t * t * b[0],
             (1 - t) ** 2 * a[1] + 2 * (1 - t) * t * c[1] + t * t * b[1]) for t in (i / n for i in range(n + 1))]


def _hatch(ink, x0, y0, x1, y1, clip, step=2.2, ang=-0.9, w=0.7):
    """Hatch lines across a box, kept only inside clip(x, y)."""
    dx, dy = math.cos(ang), math.sin(ang)
    diag = math.hypot(x1 - x0, y1 - y0)
    k = -diag
    while k < diag:
        pts = []
        cx, cy = (x0 + x1) / 2 + k * -dy, (y0 + y1) / 2 + k * dx
        run = []
        for i in range(-int(diag), int(diag)):
            x, y = cx + dx * i * 0.5, cy + dy * i * 0.5
            if x0 <= x <= x1 and y0 <= y <= y1 and clip(x, y):
                run.append((x, y))
            elif run:
                if len(run) > 2:
                    ink.pen(run, w, w * 0.6)
                run = []
        if len(run) > 2:
            ink.pen(run, w, w * 0.6)
        k += step


def _sword(ink, cx, cy, ang, L=64, seed=0):
    """One sword, pommel to point along angle ang, centred on (cx, cy)."""
    ca, sa = math.cos(ang), math.sin(ang)
    def at(u, v):          # u along the blade, v across
        return (cx + u * ca - v * sa, cy + u * sa + v * ca)
    g = -L * 0.30          # guard position
    # blade: a long taper with a fuller
    bl = [at(g + 2, -3.0), at(L * 0.62, -2.4), at(L * 0.70, 0), at(L * 0.62, 2.4), at(g + 2, 3.0)]
    ink.pen(bl + [bl[0]], 1.5, 1.4, shade=1.9)
    ink.pen([at(g + 5, 0), at(L * 0.55, 0)], 0.8, 0.5)
    # guard: a bar curving toward the point at its ends, with knobs
    gu = [at(g + 3, -11), at(g, -6), at(g - 1, 0), at(g, 6), at(g + 3, 11)]
    ink.pen(gu, 3.0, 3.0)
    for v in (-11.5, 11.5):
        x, y = at(g + 3.5, v)
        ink.dot(x, y, 2.0)
    # grip with wrapping, and the pommel
    ink.pen([at(g - 1, 0), at(g - 15, 0)], 5.0, 4.6)
    for k in range(4):
        u = g - 3 - k * 3.2
        ink.pen([at(u, -2.4), at(u - 1.6, 2.4)], 0.8, 0.8, v=0)
    x, y = at(g - 18.5, 0)
    ink.dot(x, y, 3.8)
    ink.dot(x, y, 1.3, v=0)


def blades(p, cx, cy, size=1.0, col=IRON, alpha=0.82):
    ink = Ink(cx - 64 * size, cy - 48 * size, 128 * size, 96 * size)
    s = size
    _sword(ink, cx, cy, math.radians(-38), 74 * s)
    _sword(ink, cx, cy, math.radians(180 + 38), 74 * s)
    ink.lay(p.im, col, alpha, seed=11)


def skull(p, cx, cy, size=1.0, col=IRON, alpha=0.82):
    s = size
    ink = Ink(cx - 46 * s, cy - 40 * s, 92 * s, 80 * s)
    # crossed bones behind
    for sgn in (-1, 1):
        a, b = (cx - 34 * s * sgn, cy + 22 * s), (cx + 34 * s * sgn, cy - 6 * s)
        ink.pen([a, b], 4.2 * s, 4.2 * s)
        ink.pen([a, b], 2.0 * s, 2.0 * s, v=0)
        for (x, y) in (a, b):
            for dv in (-2.6, 2.6):
                ink.dot(x + dv * s * 0.5, y + dv * s * 0.9, 3.0 * s)
    # cranium: knock out the bones under it, then draw it
    cr = [(cx + 19 * s * math.cos(t), cy - 6 * s + 18 * s * math.sin(t)) for t in
          [math.pi * (1 + i / 30) for i in range(31)]]
    jaw = [(cx + 19 * s, cy - 6 * s), (cx + 17 * s, cy + 6 * s), (cx + 11 * s, cy + 10 * s), (cx + 10 * s, cy + 18 * s),
           (cx - 10 * s, cy + 18 * s), (cx - 11 * s, cy + 10 * s), (cx - 17 * s, cy + 6 * s), (cx - 19 * s, cy - 6 * s)]
    ink.poly(cr + jaw, v=0)
    ink.pen(cr + jaw + [cr[0]], 1.6 * s, 1.6 * s, shade=1.9)
    # sockets, nose, teeth, a crack
    for sgn in (-1, 1):
        ex, ey = cx + sgn * 8 * s, cy - 2 * s
        sock = [(ex + 5.4 * s * math.cos(t) + sgn * 0.8 * s * math.sin(t) * (1 if math.sin(t) < 0 else 0),
                 ey + 4.3 * s * math.sin(t) - sgn * 1.2 * s * math.cos(t) * (1 if math.sin(t) < 0 else 0)) for t in
                [2 * math.pi * k / 24 for k in range(24)]]
        ink.poly(sock)
    ink.poly([(cx, cy + 4 * s), (cx + 2.8 * s, cy + 9.5 * s), (cx - 2.8 * s, cy + 9.5 * s)])
    ink.pen([(cx - 9 * s, cy + 13 * s), (cx + 9 * s, cy + 13 * s)], 1.0 * s, 1.0 * s)
    for k in range(-3, 4):
        ink.pen([(cx + k * 2.6 * s, cy + 11 * s), (cx + k * 2.6 * s, cy + 16.5 * s)], 0.9 * s, 0.9 * s)
    ink.pen([(cx + 5 * s, cy - 24 * s), (cx + 3 * s, cy - 18 * s), (cx + 6 * s, cy - 14 * s), (cx + 4 * s, cy - 11 * s)], 1.0 * s, 0.5)
    # shade the dome's left side
    _hatch(ink, cx - 19 * s, cy - 24 * s, cx - 6 * s, cy + 4 * s,
           lambda x, y: ((x - cx) / (17 * s)) ** 2 + ((y - cy + 6 * s) / (16 * s)) ** 2 < 1 and x < cx - 9 * s,
           step=2.4 * s, ang=-1.05, w=0.6 * s)
    ink.lay(p.im, col, alpha, seed=12)


def shield(p, cx, cy, size=1.0, col=IRON, alpha=0.82):
    """The Classes (3.9.0, the Ledger's contents): a quartered heater shield, two quarters hatched, a boss where
    the lines cross, over a crossed staff and spear: every kind of fighter. Ink box 128 x 96 a unit, as blades."""
    s = size
    ink = Ink(cx - 64 * s, cy - 48 * s, 128 * s, 96 * s)
    # behind: a staff (knobbed head) and a spear, crossed
    for sgn, kind in ((-1, "staff"), (1, "spear")):
        a = (cx - sgn * 50 * s, cy + 40 * s); b = (cx + sgn * 46 * s, cy - 40 * s)
        ink.pen([a, b], 3.2 * s, 2.6 * s, shade=1.6)
        if kind == "staff":
            ink.dot(b[0], b[1], 5.0 * s); ink.dot(b[0], b[1], 2.0 * s, v=0)
            for k in (0.30, 0.36):
                x, y = a[0] + (b[0] - a[0]) * (1 - k), a[1] + (b[1] - a[1]) * (1 - k)
                ink.dot(x, y, 2.6 * s)
        else:
            ux, uy = (b[0] - a[0]), (b[1] - a[1]); L = math.hypot(ux, uy); ux, uy = ux / L, uy / L
            nx, ny = -uy, ux
            tip = (b[0] + ux * 12 * s, b[1] + uy * 12 * s)
            head = [(b[0] + nx * 4.5 * s, b[1] + ny * 4.5 * s), tip, (b[0] - nx * 4.5 * s, b[1] - ny * 4.5 * s)]
            ink.poly(head)
            ink.pen([(b[0] + nx * 5 * s, b[1] + ny * 5 * s), (b[0] - nx * 5 * s, b[1] - ny * 5 * s)], 2.0 * s)
    # the shield: a heater, knocked out over the shafts, then drawn
    top, bot, hw = cy - 30 * s, cy + 34 * s, 24 * s
    def edge(t):  # t 0..1 down one side
        y = top + (bot - top) * t
        w = hw if t < 0.45 else hw * math.cos((t - 0.45) / 0.55 * math.pi / 2) ** 0.8
        return w, y
    right = [(cx + edge(i / 24)[0], edge(i / 24)[1]) for i in range(25)]
    left = [(2 * cx - x, y) for x, y in reversed(right)]
    outline = [(cx - hw, top), (cx + hw, top)] + right + left
    ink.poly(outline, v=0)
    ink.pen(outline + [outline[0]], 1.8 * s, 1.8 * s, shade=1.9)
    # quartered: a pale and a fess, two quarters hatched
    midy = top + (bot - top) * 0.42
    ink.pen([(cx, top + 1 * s), (cx, bot - 1 * s)], 1.2 * s)
    ink.pen([(cx - hw + 1 * s, midy), (cx + hw - 1 * s, midy)], 1.2 * s)
    def inside(x, y):
        if y < top or y > bot: return False
        t = (y - top) / (bot - top)
        return abs(x - cx) < edge(t)[0] - 2 * s
    _hatch(ink, cx - hw, top, cx - 1 * s, midy - 1 * s, inside, step=2.4 * s, ang=-0.8, w=0.6 * s)
    _hatch(ink, cx + 1 * s, midy + 1 * s, cx + hw, bot, inside, step=2.4 * s, ang=-0.8, w=0.6 * s)
    # a small boss where the lines cross
    ink.dot(cx, midy, 4.0 * s); ink.dot(cx, midy, 1.6 * s, v=0)
    ink.lay(p.im, col, alpha, seed=13)


# ================================================================== as shipped: MOD and ADD layers
def _mul(a, b):
    return ImageChops.multiply(a, b)


def _flat(size, v):
    return Image.new("L", size, int(round(v)))


def pages_print(mask, tone, strength=1.0, lip=0.55, lip_col=(90, 74, 50)):
    """paint.printed() as two layers. printed(): out = P * (1 - m s (1 - t)), then a screen of lip_col at the
    lit lip: out' = out * (1 - l L) + l L. So MOD = (1 - m s (1 - t)) (1 - l L), ADD = l L, per channel."""
    m = mask.point(lambda v: min(255, int(v * strength)))
    sh = ImageChops.offset(mask, 1, 1)
    litm = ImageChops.subtract(sh, mask).point(lambda v: int(v * lip))
    mod, add = [], []
    for t, L in zip(tone, lip_col):
        dark = m.point(lambda v, t=t: int(round(255 - v * (255 - t) / 255)))
        keep = litm.point(lambda v, L=L: int(round(255 - v * L / 255)))
        mod.append(_mul(dark, keep))
        add.append(litm.point(lambda v, L=L: int(round(v * L / 255))))
    return Image.merge("RGB", mod), Image.merge("RGB", add)


def ledger_print(mk, alpha):
    """Ink.lay() in print mode as two layers (kit.py): dark = P*T at mk a; deep = P*D at sh a (sh: the upper-left
    inner edge); lit = blend(P, Lc, 0.5) at hi a 0.8. Sequentially: MOD = ((1 - mk a (1 - T))(1 - sa) + D sa)(1 - h)
    + 0.5 h, ADD = 0.5 h Lc."""
    T, D, Lc = PRINT_TONE, (170, 138, 100), (255, 226, 170)
    sh = ImageChops.subtract(mk, ImageChops.offset(mk, 1, 1))
    hi = ImageChops.subtract(mk, ImageChops.offset(mk, -1, -1))
    mod, add = [], []
    w, h = mk.size
    pm, ps, ph = mk.load(), sh.load(), hi.load()
    for c in range(3):
        o, a_ = Image.new("L", (w, h)), Image.new("L", (w, h))
        po, pa = o.load(), a_.load()
        t, d, lc = T[c] / 255.0, D[c] / 255.0, Lc[c]
        for y in range(h):
            for x in range(w):
                k = pm[x, y] / 255.0 * alpha
                s_ = ps[x, y] / 255.0 * alpha
                hh = ph[x, y] / 255.0 * alpha * 0.8
                m1 = (1 - k * (1 - t)) * (1 - s_) + d * s_
                po[x, y] = int(round(255 * (m1 * (1 - hh) + 0.5 * hh)))
                pa[x, y] = int(round(0.5 * hh * lc))
        mod.append(o)
        add.append(a_)
    return Image.merge("RGB", mod), Image.merge("RGB", add)


_CAPT = []


class _P:
    im = None


def _capture(self, im, col, alpha=0.92, **kw):
    _CAPT.append((self.m.resize((self.w, self.h), Image.LANCZOS), alpha))


Ink.lay = _capture


def ledger_emblem(kind, size, alpha):
    """The ledger's printed skull (Ink box 92 x 80 a unit), crossed blades or shield (128 x 96), as MOD and ADD."""
    bw, bh = {"skull": (92, 80), "blades": (128, 96), "shield": (128, 96)}[kind]
    cx, cy = bw * size / 2, bh * size / 2
    _CAPT.clear()
    {"skull": skull, "blades": blades, "shield": shield}[kind](_P, cx, cy, size, IRON, alpha)
    mk, a = _CAPT[-1]
    return ledger_print(mk, alpha)


def pages_emblem(kind, size=170, strength=0.75 * 1.18):
    """The pages' printed device (horn or banner in a ringed compass band), put_device() on the calm paper:
    strength 0.75 times the calm print gain 1.18, tone (206,178,140), lip 0.5."""
    return pages_print(device(kind, size), (206, 178, 140), strength, lip=0.5)


def frame(w=128, h=128, seed=9):
    """The printed in-page frame (printed_frame on a book that prints its own border: plain corners), strength
    1.0 times the calm print gain 1.18, tone (196,164,124), lip 0.55."""
    return pages_print(frame_mask(w, h, seed, corners="plain"), (196, 164, 124), 1.18, 0.55)
