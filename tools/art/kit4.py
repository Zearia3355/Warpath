"""The chronicle's book art, the approved look of 3.8.5-test7 ("book v4", Joe, 2026-11-28).

Ported from the design session's `bookkit.py` (review2/art, the script that drew `book_calm_v4.png`), with only
the mock-only parts left behind (the screenshot backdrop, the pasted title plate and close, the cache folder).
Every piece is drawn here: Pillow noise, polygons, blurs and gradients; no outside image is read. MIT, as the addon.

cfg keys (V4 below is what ships):
  paper   Ktan2 (calm paper; pstep moves its tone toward the original's warmth)
  edges   fan (the original's seven frayed leaves, fanned at the foot; fdepth scales their steps)
  cover   C2 (tooled leather; gilt: a gold tooling line; margin: px of extra cover on each outer side)
  corners cast (cscale: their size)
  light   L2 (one light from the top left; stacklit keeps the stack out of it)
  print   2 (the printed border band and corner medallions; dev: heading device, "none" in v4)
Drawn at 2x (book.S), returned at 1x on the 1092x748 design canvas.
"""
import os, sys, math, random
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageEnhance, ImageMath

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import book as BK                     # noqa: E402  the 3.8.5 generator: noise, leather, deckle, parchment, shadows
import book as BK                     # noqa: E402  today's generator, read only

S = BK.S
W, H = BK.W, BK.H
GUT = BK.GUT
COVER = BK.COVER
PAPER = BK.PAPER
SEED = BK.SEED
DEVMODE = "mid"
TODAY = dict(dev="mid", cscale=1.0, print=0, paper="today", edges="today", cover="today", gilt=False, margin=0, corners="today", light="today",
             tone=None)
TONES = {"ktan": (228, 190, 126), "ktan1": (224, 192, 138), "kspell": (214, 176, 118), "kcream": (236, 220, 178),
         "today": (228, 180, 106), "sand": (226, 186, 120), "tan": (222, 192, 138), "quest": (214, 190, 146)}
# v4 paper steps. The original (test6) page reads on average (225, 167, 87) inside the text area; the calm paper
# darkens and cools its base by about (0.93, 0.905, 0.873) there, so the calm base that reads like the original
# is (242, 184, 100). cfg "pstep" = how far from v3's ktan toward that (0 = v3, 1 = the original's tone).
ORIG_EQ = (242, 184, 100)


def step_tone(t):
    return lerp(TONES["ktan"], ORIG_EQ, t)


def sc(box): return tuple(int(round(v * S)) for v in box)


def blank(size, v=0): return Image.new("L", size, v)


def solid(size, col): return Image.new("RGB", size, col)


def lerp(a, b, t): return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


def ramp_lut(stops):
    """A gradient map: stops [(pos 0..1, (r,g,b))] -> 3 lookup tables of 256."""
    luts = [[], [], []]
    for v in range(256):
        t = v / 255
        for i in range(len(stops) - 1):
            if stops[i][0] <= t <= stops[i + 1][0]:
                a, b = stops[i], stops[i + 1]
                k = (t - a[0]) / max(1e-6, b[0] - a[0])
                c = lerp(a[1], b[1], k)
                break
        else:
            c = stops[-1][1] if t > stops[-1][0] else stops[0][1]
        for j in range(3):
            luts[j].append(c[j])
    return luts


def gradmap(L, stops):
    luts = ramp_lut(stops)
    return Image.merge("RGB", [L.point(l) for l in luts])


def scale_rgb(img, k_img, gains=(1.0, 1.0, 1.0)):
    """Multiply each channel by k (an L image, 128 = 1.0, 255 = 2.0): darkening keeps hue, lifting saturates."""
    out = []
    for c, g in zip(img.split(), gains):
        out.append(ImageChops.multiply(c, k_img.point(lambda v: min(255, int(v * g)))).point(lambda v: min(255, v * 2)))
    return Image.merge("RGB", out)


def over(img, col, mask, pos=(0, 0)):
    img.paste(solid(mask.size, col), pos, mask)


# ================================================================== geometry
class Geo:
    def __init__(self, margin=0):
        m, my = margin, int(round(margin * 0.25))
        self.px0, self.py0, self.px1, self.py1 = BK.PX0 + m, BK.PY0 + my, BK.PX1 - m, BK.PY1 - my


# ================================================================== F3 the cover
def cover_today(big):
    cx0, cy0, cx1, cy1 = sc(COVER)
    cw, ch = cx1 - cx0, cy1 - cy0
    lea = BK.leather(cw, ch, BK.LEATHER, SEED, grain=0.45)
    sc_ = BK.fbm(cw, ch, [180 * S / 2, 60 * S / 2], SEED + 3, [0.9, 0.6]).point(lambda v: max(0, (v - 150) * 4))
    lea = Image.composite(solid((cw, ch), (58, 16, 10)), lea, sc_.filter(ImageFilter.GaussianBlur(6 * S)))
    wear = BK.dist_edge_mask(cw, ch, 9 * S, "lrtb", BK.noise(cw, ch, 22, SEED, blur=4), power=1.5, strength=190)
    lea = Image.composite(solid((cw, ch), (120, 44, 26)), lea, wear)
    bevel = BK.dist_edge_mask(cw, ch, 20 * S, "lrtb", power=1.3, strength=90)
    lea = Image.composite(solid((cw, ch), (12, 2, 0)), lea, bevel)
    big.paste(lea, (cx0, cy0), BK.rrect_mask((cw, ch), (0, 0, cw - 1, ch - 1), 14 * S))
    BK.pressed_rule(big, COVER, 8)


_cache = {}


def leather_new(cw, ch, level):
    """Pebble grain big enough to survive 1:1, a calm two-tone mottle, wear at the corners and edges."""
    key = ("lea", cw, ch, level)
    if key in _cache:
        return _cache[key].copy()
    base = (96, 20, 13)
    # pebbles: soft round cells about 2.5 px at 1x, dark between them, each lit on its top-left shoulder
    n = BK.noise(cw, ch, 2.3 * S, SEED + 71, blur=0.5 * S)
    peb = n.point(lambda v: int(255 / (1 + math.exp(-(v - 128) / 9.0)))).filter(ImageFilter.GaussianBlur(0.45 * S))
    lit_e = ImageChops.subtract(peb, ImageChops.offset(peb, int(0.7 * S), int(0.7 * S)))
    grain_amp = {"C1": 1.0, "C2": 1.0, "C3": 1.35}[level]
    shade = ImageChops.add(peb.point(lambda v: int(118 + v * 0.08 * grain_amp)),
                           lit_e.point(lambda v: int(v * 0.16 * grain_amp)), 1, 0)
    # calm mottle: two broad tones, not noise at every scale
    mot = BK.noise(cw, ch, 150 * S, SEED + 72, blur=40 * S).point(lambda v: int(128 + (v - 128) * 0.7))
    shade = ImageChops.add(shade, mot, 1, -128)
    lea = BK.colorize(shade, base, gain=0.9)
    # wear where hands touch: edges and above all the corners, lighter and browner (rubbed through the dye)
    wear = BK.dist_edge_mask(cw, ch, 7 * S, "lrtb", BK.noise(cw, ch, 14 * S, SEED + 73, blur=3 * S), power=1.4,
                             strength=210)
    corner = blank((cw, ch))
    cd = ImageDraw.Draw(corner)
    for x, y in ((0, 0), (cw, 0), (0, ch), (cw, ch)):
        cd.ellipse((x - 70 * S, y - 70 * S, x + 70 * S, y + 70 * S), fill=255)
    corner = corner.filter(ImageFilter.GaussianBlur(30 * S))
    patchy = BK.noise(cw, ch, 9 * S, SEED + 74, blur=1.2 * S).point(lambda v: 255 if v > 140 else int(v * 0.6))
    cw_ = ImageChops.multiply(corner, patchy).point(lambda v: int(v * (0.55 if level != "C3" else 0.8)))
    wear = ImageChops.lighter(wear, cw_)
    lea = Image.composite(solid((cw, ch), (138, 54, 30)), lea, wear.point(lambda v: int(v * 0.75)))
    # a few deliberate scuffs: short pale scratches near the corners and the fore-edges
    r = random.Random(SEED + 75)
    sk = blank((cw, ch))
    sd = ImageDraw.Draw(sk)
    for _ in range(26 if level != "C3" else 44):
        side = r.random()
        if side < 0.5:
            x = r.choice([r.uniform(0, 90), r.uniform(cw / S - 90, cw / S)]) * S
            y = r.uniform(0, ch / S) * S
        else:
            x = r.uniform(0, cw / S) * S
            y = r.choice([r.uniform(0, 30), r.uniform(ch / S - 30, ch / S)]) * S
        a, ln = r.uniform(-0.6, 0.6) + (0 if r.random() < 0.5 else math.pi / 2), r.uniform(4, 14) * S
        sd.line((x, y, x + math.cos(a) * ln, y + math.sin(a) * ln), fill=r.randint(90, 170), width=max(1, int(0.8 * S)))
    lea = Image.composite(solid((cw, ch), (164, 74, 44)), lea, sk.filter(ImageFilter.GaussianBlur(0.4 * S)))
    # the board's rounded edge: a hard lit rim on the top and left, deep oxblood on the bottom and right
    lit = BK.dist_edge_mask(cw, ch, 3 * S, "lt", power=1.0, strength=150)
    dark = BK.dist_edge_mask(cw, ch, 14 * S, "rb", power=1.4, strength=150)
    lea = Image.composite(solid((cw, ch), (176, 64, 34)), lea, lit)
    lea = Image.composite(solid((cw, ch), (30, 4, 2)), lea, dark)
    lea = Image.composite(solid((cw, ch), (30, 4, 2)), lea,
                          BK.dist_edge_mask(cw, ch, 8 * S, "lt", power=1.6, strength=70))
    _cache[key] = lea
    return lea.copy()


def groove(big, box, inset, wd, r=6, lit=(168, 60, 34), dark=(26, 4, 2), depth=1.0):
    """A pressed line: the wall facing away from the light is in shadow (top and left of the cut), the far wall
    catches it (bottom and right), the floor is dark oxblood."""
    d = ImageDraw.Draw(big)
    x0, y0, x1, y1 = [v * S for v in box]
    i = inset * S
    w = max(1, int(round(wd * S)))
    rr = r * S
    d.rounded_rectangle((x0 + i, y0 + i, x1 - i, y1 - i), rr, outline=(52, 8, 4), width=w)          # the floor
    off = max(1, int(round(0.6 * S * depth)))
    # walls: offset copies, clipped to the floor's band
    band = Image.new("L", big.size, 0)
    ImageDraw.Draw(band).rounded_rectangle((x0 + i - off, y0 + i - off, x1 - i + off, y1 - i + off), rr,
                                           outline=255, width=w + 2 * off)
    sh = Image.new("L", big.size, 0)
    ImageDraw.Draw(sh).rounded_rectangle((x0 + i - off, y0 + i - off, x1 - i - off, y1 - i - off), rr, outline=255,
                                         width=max(1, off + 1))
    lt = Image.new("L", big.size, 0)
    ImageDraw.Draw(lt).rounded_rectangle((x0 + i + w, y0 + i + w, x1 - i + off - w + w, y1 - i + off - w + w), rr,
                                         outline=255, width=max(1, off + 1))
    big.paste(solid(big.size, dark), (0, 0), sh)
    big.paste(solid(big.size, lit), (0, 0), lt.point(lambda v: int(v * 0.85)))


def gilt_line(big, box, inset, wd=1.3, r=6):
    """A gold tooling line: dark outline, gilt body, its top-left edge lit."""
    d = ImageDraw.Draw(big)
    x0, y0, x1, y1 = [v * S for v in box]
    i = inset * S
    d.rounded_rectangle((x0 + i - S * 0.5, y0 + i - S * 0.5, x1 - i + S * 0.5, y1 - i + S * 0.5), r * S,
                        outline=(36, 10, 2), width=int((wd + 1.0) * S))
    d.rounded_rectangle((x0 + i, y0 + i, x1 - i, y1 - i), r * S, outline=(196, 136, 46), width=int(wd * S))
    # the lit half: top and left runs brighter (saturated yellow), bottom and right deeper
    m = Image.new("L", big.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((x0 + i, y0 + i, x1 - i, y1 - i), r * S, outline=255, width=int(wd * S))
    tl = Image.new("L", big.size, 0)
    ImageDraw.Draw(tl).polygon([(x0, y0), (x1, y0), (x1 - 40 * S, y0 + 40 * S), (x0 + 40 * S, y1 - 40 * S),
                                (x0, y1)], fill=255)
    big.paste(solid(big.size, (246, 198, 78)), (0, 0), ImageChops.multiply(m, tl).point(lambda v: int(v * 0.75)))
    big.paste(solid(big.size, (130, 80, 22)), (0, 0), ImageChops.multiply(m, ImageChops.invert(tl)).point(
        lambda v: int(v * 0.55)))


def tooled_band(big, box, inset, r=6):
    """C3: a row of small pressed lozenges between the fillets, each a little different."""
    x0, y0, x1, y1 = box
    rr = random.Random(SEED + 9)
    d = ImageDraw.Draw(big)
    pts = []
    step = 9.0
    def run(a, b, fixed, horiz):
        n = int(abs(b - a) / step)
        for k in range(n + 1):
            t = a + (b - a) * k / max(1, n)
            pts.append((t, fixed) if horiz else (fixed, t))
    run(x0 + inset + 22, x1 - inset - 22, y0 + inset, True)
    run(x0 + inset + 22, x1 - inset - 22, y1 - inset, True)
    run(y0 + inset + 22, y1 - inset - 22, x0 + inset, False)
    run(y0 + inset + 22, y1 - inset - 22, x1 - inset, False)
    for x, y in pts:
        s = rr.uniform(1.6, 2.1)
        X, Y = x * S, y * S
        q = s * S
        d.polygon([(X, Y - q), (X + q, Y), (X, Y + q), (X - q, Y)], fill=(44, 8, 4))
        d.polygon([(X + q * 0.2, Y - q * 0.3), (X + q, Y), (X + q * 0.2, Y + q * 0.75)], fill=(150, 52, 30))


def cover_new(big, level, gilt=False, margin=0):
    cx0, cy0, cx1, cy1 = sc(COVER)
    cw, ch = cx1 - cx0, cy1 - cy0
    lea = leather_new(cw, ch, level)
    big.paste(lea, (cx0, cy0), BK.rrect_mask((cw, ch), (0, 0, cw - 1, ch - 1), 14 * S))
    # blind tooling with real depth: a broad fillet and a fine one, placed in the visible band
    ins = 7 + margin * 0.35
    groove(big, COVER, ins, 2.6, depth=1.6 if level != "C1" else 1.3)
    groove(big, COVER, ins + 5.5, 1.1, depth=1.0)
    if level == "C3":
        tooled_band(big, COVER, ins + 3.0)
    if gilt:
        gilt_line(big, COVER, ins + 9.0 + (0 if level != "C3" else 0.5))


# ================================================================== F1 the parchment
def wash(w, h, seed, n, size, alpha, dark_col, lite_col, angle=0.12):
    """Painter's washes: big soft elongated strokes, mostly near-horizontal, a few darker, a few lighter."""
    r = random.Random(seed)
    dk, lt = blank((w, h)), blank((w, h))
    for _ in range(n):
        tgt = ImageDraw.Draw(dk if r.random() < 0.55 else lt)
        cx, cy = r.uniform(-0.1, 1.1) * w, r.uniform(-0.1, 1.1) * h
        L = r.uniform(*size) * S
        T = L * r.uniform(0.18, 0.4)
        a = r.uniform(-angle, angle)
        pts = []
        for k in range(24):
            t = k / 24 * 2 * math.pi
            x, y = math.cos(t) * L / 2 * (1 + 0.15 * math.sin(3 * t + cx)), math.sin(t) * T / 2
            pts.append((cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)))
        tgt.polygon(pts, fill=r.randint(int(alpha * 0.5), alpha))
    blur = 22 * S
    return dk.filter(ImageFilter.GaussianBlur(blur)), lt.filter(ImageFilter.GaussianBlur(blur))


def blob(w, h, cx, cy, rx, ry, seed, jag=0.22):
    """An irregular closed shape (for stains)."""
    r = random.Random(seed)
    harm = [(r.uniform(0, jag), r.randint(2, 7), r.uniform(0, 6.3)) for _ in range(4)]
    pts = []
    for k in range(90):
        t = k / 90 * 2 * math.pi
        f = 1 + sum(a * math.sin(n * t + p) for a, n, p in harm)
        pts.append((cx + math.cos(t) * rx * f, cy + math.sin(t) * ry * f))
    m = blank((w, h))
    ImageDraw.Draw(m).polygon(pts, fill=255)
    return m


def tide(img, cx, cy, rx, ry, seed, col, strength, partial=None):
    """A tide-mark: faint interior, a crisper darker rim on the outside where the water dried."""
    w, h = img.size
    m = blob(w, h, cx, cy, rx, ry, seed)
    inner = m.filter(ImageFilter.GaussianBlur(3 * S))
    rim = ImageChops.subtract(m.filter(ImageFilter.GaussianBlur(0.8 * S)),
                              m.filter(ImageFilter.MinFilter(int(2.2 * S) * 2 + 1)).filter(ImageFilter.GaussianBlur(2.5 * S)))
    brk = BK.noise(w, h, 18 * S, seed + 1, blur=4 * S).point(lambda v: max(0, min(255, (v - 96) * 4)))
    rim = ImageChops.multiply(rim.filter(ImageFilter.GaussianBlur(0.6 * S)), brk)
    img.paste(solid((w, h), col), (0, 0), inner.point(lambda v: int(v * 0.10 * strength)))
    img.paste(solid((w, h), lerp(col, (90, 44, 14), 0.4)), (0, 0), rim.point(lambda v: min(255, int(v * 0.6 * strength))))


def crease(img, pts, seed, strength):
    """A fold: a soft shadow line with a lit lip above-left, tapering at both ends, broken here and there."""
    w, h = img.size
    sh, lt = blank((w, h)), blank((w, h))
    ds, dl = ImageDraw.Draw(sh), ImageDraw.Draw(lt)
    r = random.Random(seed)
    path = []
    for i in range(len(pts) - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        for k in range(30):
            t = k / 30
            path.append((x0 + (x1 - x0) * t + r.uniform(-0.3, 0.3), y0 + (y1 - y0) * t + r.uniform(-0.3, 0.3)))
    n = len(path)
    for i in range(n - 1):
        t = i / n
        a = math.sin(t * math.pi) ** 0.7
        if r.random() < 0.06:
            continue
        (x0, y0), (x1, y1) = path[i], path[i + 1]
        ds.line((x0 * S + 0.6 * S, y0 * S + 0.6 * S, x1 * S + 0.6 * S, y1 * S + 0.6 * S), fill=int(200 * a), width=int(1.3 * S))
        dl.line((x0 * S - 0.7 * S, y0 * S - 0.7 * S, x1 * S - 0.7 * S, y1 * S - 0.7 * S), fill=int(160 * a), width=int(1.0 * S))
    img.paste(solid((w, h), (120, 70, 28)), (0, 0), sh.filter(ImageFilter.GaussianBlur(0.9 * S)).point(lambda v: int(v * 0.42 * strength)))
    img.paste(solid((w, h), (250, 212, 136)), (0, 0), lt.filter(ImageFilter.GaussianBlur(0.6 * S)).point(lambda v: int(v * 0.35 * strength)))


def foxing(img, cx, cy, spread, n, seed, strength):
    w, h = img.size
    r = random.Random(seed)
    m = blank((w, h))
    d = ImageDraw.Draw(m)
    for _ in range(n):
        x, y = cx + r.gauss(0, spread), cy + r.gauss(0, spread * 0.7)
        q = r.choice([0.7, 0.9, 1.2, 1.6, 2.2, 3.0]) * S
        d.ellipse((x * S - q, y * S - q, x * S + q, y * S + q), fill=r.randint(70, 200))
    m = m.filter(ImageFilter.GaussianBlur(0.9 * S))
    img.paste(solid((w, h), (150, 78, 30)), (0, 0), m.point(lambda v: int(v * 0.55 * strength)))


# per variant: tone, wash strength, tooth, accents (stains etc.) strength, margin vignette
PAPERS = {
    "P1": dict(tone="today", wash=0.55, tooth=0.6, acc=0.8, vig=0.6),
    "P2": dict(tone="sand", wash=0.8, tooth=0.5, acc=1.0, vig=0.8),
    "P3": dict(tone="tan", wash=0.9, tooth=0.5, acc=1.0, vig=0.9),
    "P4": dict(tone="sand", wash=2.2, tooth=0.4, acc=1.8, vig=2.0),
    "P3q": dict(tone="quest", wash=0.9, tooth=0.5, acc=1.0, vig=0.9),
    # G1: calm, neutral paper. A few large soft tonal shifts, a worn margin, almost no speckle, no stains.
    "Korange": dict(tone="today", calm=True, vig=0.9),
    "Ktan": dict(tone="ktan", calm=True, vig=1.0),
    "Ktan2": dict(tone="ktan", calm=True, vig=1.9, shifts=2.0),
    "Korange2": dict(tone="today", calm=True, vig=1.9, shifts=2.0),
    "Kspell2": dict(tone="kspell", calm=True, vig=2.0, shifts=2.0),
    "Kcream2": dict(tone="kcream", calm=True, vig=1.8, shifts=2.0),
    "Kspell": dict(tone="kspell", calm=True, vig=1.1),
    "Kcream": dict(tone="kcream", calm=True, vig=0.9),
}


def paper_new(pw, ph, variant, side, bx0, by0, tone=None):
    """One page of painted vellum, in page-local 2x pixels. Accents are placed by hand in design coordinates."""
    v = PAPERS[variant]
    base = tone or TONES[v["tone"]]
    key = ("paper", pw, ph, variant, side, base)
    if key in _cache:
        return _cache[key].copy()
    sd = SEED + (11 if side == "l" else 23)
    img = solid((pw, ph), base)
    if v.get("calm"):
        img = paper_calm(pw, ph, base, sd, v["vig"], v.get("shifts", 1.0))
        _cache[key] = img
        return img.copy()
    # 1. very broad tone: one or two slow swells, low amplitude
    swell = BK.noise(pw, ph, 260 * S, sd, blur=60 * S).point(lambda x: int(128 + (x - 128) * 0.9 * v["wash"]))
    img = BK.colorize(swell, base, gain=0.22)
    # 2. washes: big soft painted strokes
    dk, lt = wash(pw, ph, sd + 1, 16, (160, 420), 120, None, None)
    img.paste(solid((pw, ph), lerp(base, (176, 108, 44), 0.6)), (0, 0), dk.point(lambda x: min(255, int(x * 1.5 * v["wash"]))))
    img.paste(solid((pw, ph), (min(255, base[0] + 10), min(255, base[1] + 12), min(255, base[2] + 2))), (0, 0),
              lt.point(lambda x: min(255, int(x * 1.6 * v["wash"]))))
    # 3. tooth: one fine scale only, very low, so the paper isn't plastic at 1:1
    tooth = BK.noise(pw, ph, 1.6 * S, sd + 2, blur=0.5 * S).point(lambda x: int(128 + (x - 128) * 0.08 * v["tooth"]))
    img = scale_rgb(img, tooth)
    # 4. the accents, placed like a painter would (design coordinates, converted to this page)
    a = v["acc"]
    ox, oy = bx0 / S, by0 / S                   # page-local 1x = design - (ox, oy)
    if side == "l":
        tide(img, (118 - ox) * S, (128 - oy) * S, 58 * S, 40 * S, sd + 5, (186, 120, 56), 1.1 * a)
        foxing(img, 92 - ox, 630 - oy, 7, 9, sd + 6, a)
        foxing(img, 476 - ox, 100 - oy, 6, 6, sd + 8, 0.8 * a)
    else:
        tide(img, (1000 - ox) * S, (470 - oy) * S, 52 * S, 70 * S, sd + 9, (186, 120, 56), 1.0 * a)
        crease(img, [(930 - ox, 694 - oy), (986 - ox, 646 - oy), (1036 - ox, 604 - oy)], sd + 10, 1.0 * a)
        foxing(img, 612 - ox, 662 - oy, 8, 10, sd + 11, a)
        foxing(img, 1002 - ox, 420 - oy, 5, 5, sd + 12, 0.7 * a)
    # 5. painted margin: the outer third warms and darkens (burnt sienna, saturated), the middle stays calm
    vg = blank((pw, ph))
    ImageDraw.Draw(vg).rounded_rectangle((60 * S, 50 * S, pw - 60 * S, ph - 50 * S), 80 * S, fill=255)
    vg = ImageChops.invert(vg.filter(ImageFilter.GaussianBlur(70 * S)))
    img.paste(solid((pw, ph), lerp(base, (168, 96, 36), 0.6)), (0, 0), vg.point(lambda x: min(255, int(x * 0.75 * v["vig"]))))
    _cache[key] = img
    return img.copy()


def paper_calm(pw, ph, base, sd, vig, shifts=1.0):
    """G1: a flat calm tone with two or three very large soft shifts (one lighter pool high on the page, slow
    darker drifts), one barely-there tooth, and a margin that darkens in the paper's own hue."""
    dark = (int(base[0] * 0.84), int(base[1] * 0.74), int(base[2] * 0.58))     # darker AND warmer, never grey
    lite = tuple(min(255, int(c * 1.035 + 3)) for c in base)
    img = solid((pw, ph), base)
    drift = BK.noise(pw, ph, 320 * S, sd + 61, blur=90 * S).point(lambda x: max(0, min(255, (x - 118) * 5)))
    img.paste(solid((pw, ph), lerp(base, dark, 0.55)), (0, 0), drift.point(lambda x: min(255, int(x * 0.35 * shifts))))
    if shifts > 1:     # two painted washes: a warm amber one low on the page, a deeper one along one side
        wa = blank((pw, ph))
        ImageDraw.Draw(wa).ellipse((pw * 0.05, ph * 0.55, pw * 0.75, ph * 1.05), fill=255)
        img.paste(solid((pw, ph), (min(255, base[0] + 2), int(base[1] * 0.9), int(base[2] * 0.72))), (0, 0),
                  wa.filter(ImageFilter.GaussianBlur(70 * S)).point(lambda x: int(x * 0.45)))
    pool = blank((pw, ph))
    ImageDraw.Draw(pool).ellipse((pw * 0.12, ph * 0.08, pw * 0.88, ph * 0.62), fill=255)
    img.paste(solid((pw, ph), lite), (0, 0), pool.filter(ImageFilter.GaussianBlur(90 * S)).point(lambda x: int(x * 0.8)))
    tooth = BK.noise(pw, ph, 1.6 * S, sd + 2, blur=0.5 * S).point(lambda x: int(128 + (x - 128) * 0.035))
    img = scale_rgb(img, tooth)
    vg = blank((pw, ph))
    ImageDraw.Draw(vg).rounded_rectangle((50 * S, 40 * S, pw - 50 * S, ph - 40 * S), 70 * S, fill=255)
    vg = ImageChops.invert(vg.filter(ImageFilter.GaussianBlur(55 * S)))
    img.paste(solid((pw, ph), lerp(base, dark, 0.9)), (0, 0), vg.point(lambda x: min(255, int(x * 0.6 * vig))))
    return img


# ================================================================== F2 the burn and the page stack
def edge_dist(mask, reach_px):
    """Approximate distance from the mask's edge, in 1x px (x6, capped at reach): repeated erosion, rounded."""
    d = blank(mask.size)
    cur = mask.point(lambda v: 255 if v > 128 else 0)
    steps = int(reach_px * S)
    inc = max(1, int(255 / steps))
    for _ in range(steps):
        d = ImageChops.add(d, cur.point(lambda v: inc if v else 0))
        cur = cur.filter(ImageFilter.MinFilter(3))
    return d.filter(ImageFilter.GaussianBlur(0.8 * S)), steps * inc / reach_px      # value per 1x px


def burn_new(paper, sub, variant, sd, base, full=None):
    """Edges: a hard, irregular charred lip, a narrow scorch with a sharp inner line, a soft toned halo inside it.
    clean: no burn; a crisp deckle with a thin toned rim and an umber hairline. `full` is the deckle before the
    gutter cut, so the spine never burns."""
    pw, ph = sub.size
    src = full if full is not None else sub
    if variant == "worn":
        # G4: no fire. The edge darkens a little in the paper's own hue (handled), a soft worn band, and thickness:
        # a lit lip on the edges facing the top left, a darker one on the others.
        dark = (int(base[0] * 0.72), int(base[1] * 0.6), int(base[2] * 0.42))
        band = ImageChops.invert(src.filter(ImageFilter.GaussianBlur(6 * S))).point(lambda v: min(255, int(v * 1.6)))
        paper.paste(solid((pw, ph), lerp(base, dark, 0.7)), (0, 0), band.point(lambda v: int(v * 0.55)))
        rim = ImageChops.subtract(src, src.filter(ImageFilter.MinFilter(int(1.2 * S) * 2 + 1)))
        facing = ImageChops.subtract(src, ImageChops.offset(src, int(3 * S), int(3 * S))).filter(
            ImageFilter.MaxFilter(int(1.5 * S) * 2 + 1))
        away = ImageChops.subtract(src, ImageChops.offset(src, -int(3 * S), -int(3 * S))).filter(
            ImageFilter.MaxFilter(int(1.5 * S) * 2 + 1))
        lip_in = ImageChops.subtract(src.filter(ImageFilter.MinFilter(int(1.0 * S) * 2 + 1)),
                                     src.filter(ImageFilter.MinFilter(int(2.2 * S) * 2 + 1)))
        paper.paste(solid((pw, ph), (min(255, int(base[0] * 1.1 + 12)), min(255, int(base[1] * 1.1 + 6)), int(base[2] * 1.0))),
                    (0, 0), ImageChops.multiply(lip_in, facing))
        paper.paste(solid((pw, ph), lerp(base, (70, 40, 16), 0.75)), (0, 0),
                    ImageChops.multiply(rim, away).point(lambda v: int(v * 0.8)))
        paper.paste(solid((pw, ph), lerp(base, (90, 52, 20), 0.6)), (0, 0),
                    ImageChops.multiply(rim, facing).point(lambda v: int(v * 0.45)))
        return paper
    if variant == "clean":
        halo = ImageChops.invert(src.filter(ImageFilter.GaussianBlur(22 * S))).point(lambda v: min(255, int(v * 1.2)))
        paper.paste(solid((pw, ph), lerp(base, (150, 92, 40), 0.6)), (0, 0), halo.point(lambda v: int(v * 0.5)))
        rim = ImageChops.subtract(src, src.filter(ImageFilter.MinFilter(int(2.5 * S) * 2 + 1)))
        paper.paste(solid((pw, ph), lerp(base, (140, 84, 36), 0.7)), (0, 0),
                    rim.filter(ImageFilter.GaussianBlur(1.2 * S)).point(lambda v: int(v * 0.7)))
        line = ImageChops.subtract(src, src.filter(ImageFilter.MinFilter(3)))
        paper.paste(solid((pw, ph), (70, 36, 12)), (0, 0), line.point(lambda v: int(v * 0.8)))
        return paper
    kb, kc = {"E1": (0.55, 0.8), "E2": (1.0, 1.0), "E3": (1.7, 1.3)}[variant]
    reach = 34
    dist, per = edge_dist(src, reach)
    nb = BK.noise(pw, ph, 110 * S, sd + 31, blur=24 * S).point(lambda v: max(0, min(255, int((v - 100) * 2.4))))
    # the footer line sits 10 px above the foot: the fire may not bite there (nor deep at the head)
    calm = Image.new("L", (1, ph))
    calm.putdata([int(255 * min(1.0, max(0.12, (ph - y) / S - 12) / 30.0, max(0.35, (y / S - 6) / 30.0)))
                  for y in range(ph)])
    nb = ImageChops.multiply(nb, calm.resize((pw, ph)))
    nm = BK.noise(pw, ph, 10 * S, sd + 32, blur=1.5 * S)
    nf = BK.noise(pw, ph, 2.4 * S, sd + 33, blur=0.4 * S)
    from PIL import ImageMath
    # f: distance in 1x px minus how deep the fire reached here (bites where nb is high), ragged
    f = ImageMath.lambda_eval(lambda e: e["d"] / per - (e["b"] / 255.0) * 9.0 * kb - (e["m"] - 128) / 128.0 * 1.6
                              - (e["f"] - 128) / 128.0 * 0.6,
                              d=dist.convert("F"), b=nb.convert("F"), m=nm.convert("F"), f=nf.convert("F"))
    def below(t, soft):
        m = ImageMath.lambda_eval(lambda e: e["max"](e["min"]((t - e["f"]) * 255.0 / soft, 255.0), 0.0), f=f)
        return m.convert("L")
    char = below(1.6 * kc, 0.5)
    scorch = below(4.2 * kc, 0.7)
    halo = below(11.0 * kc, 9.0).filter(ImageFilter.GaussianBlur(2 * S))
    tone_ = ImageChops.invert(src.filter(ImageFilter.GaussianBlur(26 * S))).point(lambda v: min(255, int(v * 1.1)))
    paper.paste(solid((pw, ph), lerp(base, (170, 104, 44), 0.55)), (0, 0), tone_.point(lambda v: int(v * 0.45)))
    paper.paste(solid((pw, ph), lerp(base, (150, 78, 26), 0.7)), (0, 0), halo.point(lambda v: int(v * 0.6)))
    paper.paste(solid((pw, ph), (104, 46, 14)), (0, 0), scorch)
    sl = ImageChops.subtract(scorch, scorch.filter(ImageFilter.MinFilter(int(0.8 * S) * 2 + 1)))
    paper.paste(solid((pw, ph), (70, 28, 8)), (0, 0), sl.point(lambda v: int(v * 0.85)))
    paper.paste(solid((pw, ph), (30, 13, 6)), (0, 0), char)
    return paper


def side_light(size, g):
    """Which way each leaf edge faces: 255 on the lit left fore-edge and head, low on the right and foot."""
    m = blank(size, 128)
    d = ImageDraw.Draw(m)
    X0, Y0, X1, Y1 = sc((g.px0, g.py0, g.px1, g.py1))
    w, h = size
    d.polygon([(0, 0), (X0, Y0), (X0, Y1), (0, h)], fill=150)        # left: faces the light
    d.polygon([(0, 0), (w, 0), (X1, Y0), (X0, Y0)], fill=144)        # head
    d.polygon([(w, 0), (w, h), (X1, Y1), (X1, Y0)], fill=116)        # right: turned away
    d.polygon([(0, h), (w, h), (X1, Y1), (X0, Y1)], fill=104)        # foot: in shadow
    return m.filter(ImageFilter.GaussianBlur(10 * S))


def leaves_new(img, variant, g, base, union):
    """The block under the top leaf as paper: thin flat leaves, each a clean band of edge colour (no grain),
    a dark gap between leaves, a hard lit lip only on the sides facing the light, uneven steps and lengths,
    splayed toward the corners, a smudge where thumbs turn the pages."""
    big = img.size
    r = random.Random(SEED + 20)
    x0, y0, x1, y1 = g.px0, g.py0, g.px1, g.py1
    half = (x1 - x0) / 2
    steps = variant == "worn"
    n = {"E1": 7, "E2": 9, "E3": 9, "clean": 8, "worn": 3}[variant]
    offs, acc = [], 0.0
    for _ in range(n):
        acc += r.uniform(5.6, 6.8) if steps else r.uniform(1.5, 3.1)
        offs.append(acc)
    sl = side_light(big, g)
    edge_col = lerp(base, (236, 170, 80), 0.45)     # cut paper edges are a touch paler and less orange
    thumbs = blank(big)
    td = ImageDraw.Draw(thumbs)
    for (tx, ty) in ((x0 - 10, y1 - 30), (x1 + 10, y1 - 30), (x1 + 8, y0 + 280)):
        td.ellipse(((tx - 26) * S, (ty - 60) * S, (tx + 26) * S, (ty + 60) * S), fill=255)
    thumbs = thumbs.filter(ImageFilter.GaussianBlur(18 * S))

    def ripple(rr, amp):
        waves = [(rr.uniform(0.3, 1.0) * amp, rr.uniform(60, 220), rr.uniform(0, 6.3)) for _ in range(2)]
        return lambda t: sum(a * math.sin(t / wl * 6.283 + ph) for a, wl, ph in waves)

    if steps:          # the block's own shadow on the cover: wide, warm, down-right
        X0, Y0, X1, Y1 = x0 - offs[-1] - 2, y0 - 3, x1 + offs[-1] + 2, y1 + offs[-1] * 0.9 + 2
        bs = blank(big)
        ImageDraw.Draw(bs).rounded_rectangle(sc((X0 + 3, Y0 + 4, X1 + 5, Y1 + 7)), 6 * S, fill=255)
        img.paste(solid(big, (14, 2, 0)), (0, 0), bs.filter(ImageFilter.GaussianBlur(6 * S)).point(lambda v: int(v * 0.85)))
    for i in range(n - 1, -1, -1):
        o = offs[i]
        rr = random.Random(SEED * 31 + i * 7)
        amp = 0.3 if steps else 0.8
        rt, rl, rb, rrt = ripple(rr, amp), ripple(rr, amp), ripple(rr, amp), ripple(rr, amp)
        # uneven lengths: each leaf stops a little short or long at the corners
        cut = [rr.uniform(0, 4 if steps else 10) for _ in range(4)]
        def fan(x): return 0.6 + 0.7 * min(1.0, abs(x - GUT) / half) ** 1.6
        pts = []
        for x in range(int(x0 + cut[0]), int(x1 - cut[1]) + 1, 3):
            pts.append((x, y0 - o * 0.16 - abs(rt(x)) * 0.25))
        for y in range(int(y0 + cut[1]), int(y1) + 1, 3):
            k = 0.7 + 0.5 * (y - y0) / (y1 - y0)
            pts.append((x1 + o * k + rrt(y), y))
        for x in range(int(x1), int(x0) - 1, -3):
            pts.append((x, y1 + (o * fan(x) + rb(x)) * BK.FOOT_FAN))
        for y in range(int(y1), int(y0 + cut[0]) - 1, -3):
            k = 0.7 + 0.5 * (y - y0) / (y1 - y0)
            pts.append((x0 - o * k - rl(y), y))
        mk = blank(big)
        ImageDraw.Draw(mk).polygon([(px * S, py * S) for px, py in pts], fill=255)
        mk = mk.filter(ImageFilter.GaussianBlur(0.35 * S))
        if union is not None:
            union[0] = mk if union[0] is None else ImageChops.lighter(union[0], mk)
        # the leaf's own soft shadow on the one below, toward the bottom right
        shd = mk.filter(ImageFilter.GaussianBlur((2.2 if steps else 1.2) * S)).point(lambda v: int(v * (0.95 if steps else 0.8)))
        img.paste(solid(big, (54, 22, 6) if not steps else (30, 10, 2)), (int((1.5 if steps else 0.6) * S), int((2.2 if steps else 1.0) * S)), shd)
        depth = 1 - (i / n) * 0.16
        col = tuple(int(c * depth * r.uniform(0.97, 1.02)) for c in edge_col)
        leaf = scale_rgb(solid(big, col), sl if not steps else sl.point(lambda v: int(128 + (v - 128) * 1.8)))
        # thumb smudges: greyer and darker where hands turn the pages
        if not steps:
            leaf = Image.composite(Image.blend(leaf, solid(big, (128, 82, 42)), 0.4), leaf, thumbs.point(lambda v: int(v * 0.35)))
        img.paste(leaf, (0, 0), mk)
        if steps:
            # a thick, smooth step: it rolls off toward its outer edge, and its lit edge carries a soft lip
            roll = ImageChops.subtract(mk, mk.filter(ImageFilter.MinFilter(int(3.4 * S) * 2 + 1))).filter(
                ImageFilter.GaussianBlur(1.4 * S))
            img.paste(solid(big, (int(col[0] * 0.42), int(col[1] * 0.36), int(col[2] * 0.3))), (0, 0), roll)
            # the step's top face catches the light: a broad warm band just inside its edge on the lit sides
            face = ImageChops.subtract(mk.filter(ImageFilter.MinFilter(int(1.0 * S) * 2 + 1)),
                                       mk.filter(ImageFilter.MinFilter(int(3.2 * S) * 2 + 1)))
            face = ImageChops.multiply(face, sl.point(lambda v: max(0, min(255, (v - 120) * 10))))
            img.paste(solid(big, (min(255, int(col[0] * 1.16)), min(255, int(col[1] * 1.12)), int(col[2] * 1.0))), (0, 0),
                      face.filter(ImageFilter.GaussianBlur(0.5 * S)))
        rim = ImageChops.subtract(mk, mk.filter(ImageFilter.MinFilter(3)))
        # the gap: an umber line on every edge; on lit sides a saturated amber lip just inside it
        img.paste(solid(big, (52, 22, 6)), (0, 0), rim.point(lambda v: int(v * r.uniform(0.75, 0.95))))
        lip = ImageChops.subtract(mk.filter(ImageFilter.MinFilter(3)), mk.filter(ImageFilter.MinFilter(5)))
        lip = ImageChops.multiply(lip, sl.point(lambda v: max(0, min(255, (v - 128) * 12))))
        img.paste(solid(big, (255, 214, 128)), (0, 0), lip.point(lambda v: int(v * 0.55)))


def leaves_fan(img, g, base, union, depth=1.0):
    """v4: the original's page stack (test6, book.py build_leaves, copied): seven separate leaves, each its own
    rippling, frayed outline, further out at the fore-edge and fanning toward the foot's outer corners (FOOT_FAN),
    a soft shadow on the one below, a lit lip, a dark hairline and the paper's grain. Only the leaf colour follows
    the new paper's tone; the geometry is v3's page block."""
    big = img.size
    seed = SEED + 20
    r = random.Random(seed)
    grain = BK.parchment(big[0], big[1], base, seed + 500)
    x0, y0, x1, y1 = g.px0, g.py0, g.px1, g.py1
    half = (x1 - x0) / 2
    n = 7
    offs, acc = [], 0.0
    for _ in range(n):
        acc += r.uniform(2.4, 3.4) * depth
        offs.append(acc)

    def ripple(rr):
        waves = [(rr.uniform(0.5, 1.3), rr.uniform(40, 150), rr.uniform(0, 6.3)) for _ in range(3)]
        return lambda t: sum(amp * math.sin(t / wl * 6.283 + ph) for amp, wl, ph in waves)

    for i in range(n - 1, -1, -1):
        o = offs[i]
        rr = random.Random(seed * 31 + i)
        rt, rl, rb, rrt = ripple(rr), ripple(rr), ripple(rr), ripple(rr)
        pts = []
        def fan(x): return 0.55 + 0.75 * min(1.0, abs(x - GUT) / half) ** 1.5
        for x in range(int(x0), int(x1) + 1, 4):
            pts.append((x, y0 - o * 0.18 - abs(rt(x)) * 0.3))
        for y in range(int(y0), int(y1) + 1, 4):
            k = 0.75 + 0.45 * (y - y0) / (y1 - y0)
            pts.append((x1 + o * k + rrt(y), y))
        for x in range(int(x1), int(x0) - 1, -4):
            pts.append((x, y1 + (o * fan(x) + rb(x)) * BK.FOOT_FAN))
        for y in range(int(y1), int(y0) - 1, -4):
            k = 0.75 + 0.45 * (y - y0) / (y1 - y0)
            pts.append((x0 - o * k - rl(y), y))
        mk = blank(big)
        ImageDraw.Draw(mk).polygon([(px * S, py * S) for px, py in pts], fill=255)
        fray = BK.noise(big[0], big[1], 1.2 * S, seed + i).point(lambda v: 255 if v > 70 else 0)
        edge = ImageChops.subtract(mk, mk.filter(ImageFilter.MinFilter(3)))
        mk = ImageChops.subtract(mk, ImageChops.multiply(edge, ImageChops.invert(fray)))
        mk = mk.filter(ImageFilter.GaussianBlur(0.5 * S))
        if union is not None:
            union[0] = mk if union[0] is None else ImageChops.lighter(union[0], mk)
        shd = mk.filter(ImageFilter.GaussianBlur(1.8 * S)).point(lambda v: int(v * 0.72))
        img.paste(solid(big, (46, 20, 6)), (S, int(1.5 * S)), shd)
        tone = r.uniform(0.86, 0.97) * (1 - i * 0.035)
        leaf = Image.merge("RGB", [c.point(lambda v, k=k: int(v * k)) for c, k in
                                   zip(grain.split(), (tone, tone * 0.94, tone * 0.8))])
        img.paste(leaf, (0, 0), mk)
        rim = ImageChops.subtract(mk, mk.filter(ImageFilter.MinFilter(3)))
        lip = ImageChops.subtract(mk.filter(ImageFilter.MinFilter(3)), mk.filter(ImageFilter.MinFilter(5)))
        img.paste(solid(big, (240, 204, 140)), (0, 0), lip.point(lambda v: int(v * 0.45)))
        img.paste(solid(big, (64, 30, 10)), (0, 0), rim.point(lambda v: int(v * r.uniform(0.7, 0.95))))


def top_leaf(img, g, paper_v, edges_v, tone, prt=0):
    """The two visible pages: deckle, paper, burn, gutter shadow. Today's or new, per piece."""
    big = img.size
    for side, box, sd in (("l", (g.px0, g.py0, GUT + 30, g.py1), SEED + 20 + 101),
                          ("r", (GUT - 30, g.py0, g.px1, g.py1), SEED + 20 + 202)):
        soft = edges_v in ("clean", "worn")
        rough = 4.5 if not soft else 3.2
        mk = BK.deckle(big, sc(box), sd, rough=rough, jag=1.6 if not soft else 1.1)
        halfm = blank(big)
        ImageDraw.Draw(halfm).rectangle(sc((0, 0, GUT, H)) if side == "l" else sc((GUT, 0, W, H)), fill=255)
        full = mk
        mk = ImageChops.multiply(mk, halfm)
        bx0, by0, bx1, by1 = mk.getbbox()
        pw, ph = bx1 - bx0, by1 - by0
        sub = mk.crop((bx0, by0, bx1, by1))
        if paper_v == "today":
            base = PAPER
            paper = BK.age_paper(pw, ph, base, sd)
        else:
            base = tone or TONES[PAPERS[paper_v]["tone"]]
            paper = paper_new(pw, ph, paper_v, side, bx0, by0, base)
        if prt:
            import printed
            pm = printed.mask(g.px0, g.py0, g.px1, g.py1, GUT, W, H, S, DEVMODE).crop((bx0, by0, bx1, by1))
            paper = printed.apply(paper, pm, base, prt)
        if edges_v == "today":
            wide, tight = BK.burn(sub, sd)
            paper = Image.composite(solid((pw, ph), (176, 106, 44)), paper, wide)
            paper = Image.composite(solid((pw, ph), (110, 56, 20)), paper, tight)
        else:
            paper = burn_new(paper, sub, edges_v, sd, base, full.crop((bx0, by0, bx1, by1)))
        # the gutter: today's shadow, and its soft crest
        gx = GUT * S - bx0
        gv, cv = [], []
        for x in range(pw):
            dx = abs(x - gx) / S
            gv.append(int(225 * max(0.0, 1 - dx / 70) ** 2.2))
            cv.append(int(60 * math.exp(-((dx - 105) / 50) ** 2)))
        gg = Image.new("L", (pw, 1)); gg.putdata(gv)
        cc = Image.new("L", (pw, 1)); cc.putdata(cv)
        paper = Image.composite(solid((pw, ph), (60, 28, 10)), paper, gg.resize((pw, ph)))
        paper = Image.composite(solid((pw, ph), tuple(min(255, int(v * 1.06)) for v in base)), paper, cc.resize((pw, ph)))
        shd = sub.filter(ImageFilter.GaussianBlur(2.5 * S)).point(lambda v: int(v * 0.55))
        img.paste(solid((pw, ph), (40, 18, 6)), (bx0 + S, by0 + 2 * S), shd)
        img.paste(paper, (bx0, by0), sub)


# ================================================================== F4 corners
GOLD = [(0.0, (28, 10, 0)), (0.2, (84, 40, 6)), (0.42, (150, 90, 20)), (0.6, (202, 140, 38)),
        (0.78, (236, 180, 56)), (0.9, (252, 210, 80)), (1.0, (255, 232, 118))]
BRONZE_R = [(0.0, (24, 10, 4)), (0.25, (78, 40, 16)), (0.5, (138, 84, 40)), (0.72, (190, 128, 62)),
            (0.9, (226, 168, 86)), (1.0, (246, 200, 110))]
IRON_R = [(0.0, (12, 10, 10)), (0.3, (36, 32, 32)), (0.55, (66, 60, 58)), (0.75, (104, 94, 86)),
          (0.9, (150, 132, 108)), (1.0, (196, 170, 126))]
K4 = 4                      # corner sprites are drawn at 4x of 1x (2x of the canvas)


def bevel_height(mask, width_px, profile=0.6):
    """A height field rising from the mask's edge over width_px (sprite pixels): repeated erosion."""
    h = blank(mask.size)
    cur = mask
    steps = max(1, int(width_px))
    inc = 255.0 / steps
    for _ in range(steps):
        h = ImageChops.add(h, cur.point(lambda v: int(inc) if v > 128 else 0))
        cur = cur.filter(ImageFilter.MinFilter(3))
    return h.point(lambda v: int(255 * (v / 255) ** profile))


def shade_height(hmap, light=(-1, -1), strength=3.0, flat=150):
    """Lambert-ish shading of a height field, light from the top left; flat tops = `flat`."""
    kx = ImageFilter.Kernel((3, 3), [-1, 0, 1, -2, 0, 2, -1, 0, 1], 1, 128)
    ky = ImageFilter.Kernel((3, 3), [-1, -2, -1, 0, 0, 0, 1, 2, 1], 1, 128)
    gx, gy = hmap.filter(kx), hmap.filter(ky)
    # light from the top left: slopes rising toward the top left (negative gx/gy) are lit
    return ImageChops.add(gx.point(lambda v: int(flat / 2 - (v - 128) * strength * 0.5)),
                          gy.point(lambda v: int(flat / 2 - (v - 128) * strength * 0.5)))


def posterize_soft(L, levels=7, soft=0.8):
    q = L.point(lambda v: int(round(v / 255 * (levels - 1)) * 255 / (levels - 1)))
    return Image.blend(L, q, 0.55).filter(ImageFilter.GaussianBlur(soft))


def corner_shape(design, L):
    """Canonical top-left piece in a (L x L) sprite at K4: returns (outline mask, parts) where parts are lists of
    (mask, height_add, kind)."""
    U = K4
    sz = (L * U, L * U)
    def P(pts): return [(x * U, y * U) for x, y in pts]
    body = blank(sz)
    d = ImageDraw.Draw(body)
    feats = []
    if design == "cast":
        a = 21                                            # arm width
        ln = 86
        d.polygon(P([(2, 2), (ln - 10, 2), (ln, a / 2 + 2), (ln - 10, a + 2), (a + 2, a + 2), (a + 2, ln - 10),
                     (a / 2 + 2, ln), (2, ln - 10)]), fill=255)
        boss = blank(sz)
        ImageDraw.Draw(boss).ellipse(P([(4, 4), (32, 32)])[0] + P([(32, 32)])[0], fill=255)
        feats.append(("boss", boss, (18, 18, 14)))
        for (cx, cy) in ((ln - 14, a / 2 + 2), (a / 2 + 2, ln - 14)):
            m = blank(sz)
            ImageDraw.Draw(m).ellipse(P([(cx - 4, cy - 4)])[0] + P([(cx + 4, cy + 4)])[0], fill=255)
            feats.append(("rivet", m, (cx, cy, 4)))
        panel = blank(sz)
        ImageDraw.Draw(panel).polygon(P([(36, 7), (ln - 22, 7), (ln - 22, a - 3), (36, a - 3)]), fill=255)
        ImageDraw.Draw(panel).polygon(P([(7, 36), (a - 3, 36), (a - 3, ln - 22), (7, ln - 22)]), fill=255)
        feats.append(("panel", panel, None))
    elif design == "filigree":
        a = 20
        ln = 90
        d.polygon(P([(2, 2), (ln - 14, 2), (ln - 2, 6), (ln, a / 2 + 2), (ln - 2, a - 2), (ln - 14, a + 2),
                     (a + 2, a + 2), (a + 2, ln - 14), (a - 2, ln - 2), (a / 2 + 2, ln), (6, ln - 2), (2, ln - 14)]),
               fill=255)
        boss = blank(sz)
        ImageDraw.Draw(boss).ellipse(P([(5, 5)])[0] + P([(31, 31)])[0], fill=255)
        feats.append(("gem", boss, (18, 18, 13)))
        # engraved scrolls along each arm
        eng = blank(sz)
        e = ImageDraw.Draw(eng)
        for horiz in (True, False):
            for k, x in enumerate((40, 56, 72)):
                cx, cy = (x, a / 2 + 2) if horiz else (a / 2 + 2, x)
                r = 5.2 - k * 0.6
                st = 200 if k % 2 == 0 else 20
                box = P([(cx - r, cy - r)])[0] + P([(cx + r, cy + r)])[0]
                e.arc(box, st if horiz else st + 90, st + 250 if horiz else st + 340, fill=255, width=int(1.1 * U))
            if horiz:
                e.line(P([(34, 6.5), (ln - 16, 6.5)]), fill=255, width=int(0.9 * U))
                e.line(P([(34, a - 2.5), (ln - 16, a - 2.5)]), fill=255, width=int(0.9 * U))
            else:
                e.line(P([(6.5, 34), (6.5, ln - 16)]), fill=255, width=int(0.9 * U))
                e.line(P([(a - 2.5, 34), (a - 2.5, ln - 16)]), fill=255, width=int(0.9 * U))
        feats.append(("engrave", eng, None))
    else:   # iron: an angular plate with a bronze rim, spiked ends and big rivets
        a = 23
        ln = 88
        d.polygon(P([(2, 2), (ln - 6, 2), (ln + 2, a / 2 + 2), (ln - 6, a + 2), (a + 2, a + 2), (a + 2, ln - 6),
                     (a / 2 + 2, ln + 2), (2, ln - 6)]), fill=255)
        rim_inner = blank(sz)
        ImageDraw.Draw(rim_inner).polygon(P([(6, 6), (ln - 9, 6), (ln - 3, a / 2 + 2), (ln - 9, a - 2), (a - 2, a - 2),
                                             (a - 2, ln - 9), (a / 2 + 2, ln - 3), (6, ln - 9)]), fill=255)
        feats.append(("plate", rim_inner, None))
        for (cx, cy, rr) in ((15, 15, 6.5), (44, a / 2 + 2, 3.6), (66, a / 2 + 2, 3.6), (a / 2 + 2, 44, 3.6),
                             (a / 2 + 2, 66, 3.6)):
            m = blank(sz)
            ImageDraw.Draw(m).ellipse(P([(cx - rr, cy - rr)])[0] + P([(cx + rr, cy + rr)])[0], fill=255)
            feats.append(("rivet", m, (cx, cy, rr)))
    return body, feats


def dome(sz, cx, cy, r):
    """A spherical height field (L) centred at sprite coords."""
    w, h = sz
    m = Image.new("L", sz, 0)
    px = m.load()
    x0, x1 = max(0, int(cx - r)), min(w, int(cx + r) + 1)
    y0, y1 = max(0, int(cy - r)), min(h, int(cy + r) + 1)
    for y in range(y0, y1):
        for x in range(x0, x1):
            d2 = ((x - cx) ** 2 + (y - cy) ** 2) / (r * r)
            if d2 < 1:
                px[x, y] = int(255 * math.sqrt(1 - d2))
    return m


_corner_cache = {}


def corner_sprite(design, seed=0):
    """The top-left piece, shaded, as RGBA at 2x canvas scale. The height field is built canonically and
    mirrored per corner by the caller BEFORE shading, so every corner keeps the light from the top left."""
    key = (design, seed)
    if key in _corner_cache:
        return _corner_cache[key]
    L = 96
    U = K4
    body, feats = corner_shape(design, L)
    sz = body.size
    h = bevel_height(body, 4.5 * U, 0.55).point(lambda v: int(v * 0.55))
    metal = {"cast": "gold", "filigree": "gold", "iron": "iron"}[design]
    kind = blank(sz)            # 0 gold/iron body, 255 secondary metal (bronze rim), 128 gem
    for name, m, arg in feats:
        if name == "panel":         # a sunken panel with its own bevel
            ph = bevel_height(m, 2.0 * U, 0.7)
            h = ImageChops.subtract(h, ph.point(lambda v: int(v * 0.22)))
        elif name == "plate":       # iron plate raised inside the bronze rim
            ph = bevel_height(m, 2.5 * U, 0.6)
            h = ImageChops.add(h, ph.point(lambda v: int(v * 0.18)))
            kind = ImageChops.lighter(kind, ImageChops.invert(m).point(lambda v: 255 if v > 128 else 0))
        elif name in ("boss", "gem"):
            cx, cy, r = arg
            dm = dome(sz, cx * U, cy * U, r * U)
            base_ring = dome(sz, cx * U, cy * U, (r + 1.6) * U).point(lambda v: 255 if v else 0)
            h = ImageChops.subtract(h, ImageChops.subtract(base_ring, dm.point(lambda v: 255 if v else 0)).filter(
                ImageFilter.GaussianBlur(0.5 * U)).point(lambda v: int(v * 0.3)))
            h = ImageChops.lighter(h, dm.point(lambda v: int(70 + v * 0.72) if v else 0))
            if name == "gem":
                inner = dome(sz, cx * U, cy * U, (r - 3.2) * U)
                kind = ImageChops.lighter(kind, inner.point(lambda v: 128 if v else 0))
                ring = ImageChops.subtract(dm.point(lambda v: 255 if v else 0), inner.point(lambda v: 255 if v else 0))
                h = ImageChops.subtract(h, ImageChops.subtract(ring, ring.filter(ImageFilter.MinFilter(2 * U + 1))).point(lambda v: int(v * 0.25)))
        elif name == "rivet":
            cx, cy, r = arg
            dm = dome(sz, cx * U, cy * U, r * U)
            base_ring = dome(sz, cx * U, cy * U, (r + 1.0) * U).point(lambda v: 255 if v else 0)
            h = ImageChops.subtract(h, ImageChops.subtract(base_ring, dm.point(lambda v: 255 if v else 0)).filter(
                ImageFilter.GaussianBlur(0.4 * U)).point(lambda v: int(v * 0.3)))
            h = ImageChops.lighter(h, dm.point(lambda v: int(80 + v * 0.6) if v else 0))
            if metal == "iron":
                kind = ImageChops.lighter(kind, dm.point(lambda v: 255 if v else 0))
        elif name == "engrave":
            g = m.filter(ImageFilter.GaussianBlur(0.5 * U))
            h = ImageChops.subtract(h, g.point(lambda v: int(v * 0.30)))
    # dents and scratches: wear where it would be knocked (the outer corner and arm ends)
    r = random.Random(seed + 5)
    dn = blank(sz)
    dd = ImageDraw.Draw(dn)
    for _ in range(4):
        x, y = r.choice([(r.uniform(4, 30), r.uniform(2, 8)), (r.uniform(2, 8), r.uniform(4, 30)),
                         (r.uniform(60, 84), r.uniform(4, 18)), (r.uniform(4, 18), r.uniform(60, 84))])
        q = r.uniform(0.8, 1.5) * U
        dd.ellipse((x * U - q, y * U - q, x * U + q, y * U + q), fill=255)
    for _ in range(5):
        x, y = r.uniform(30, 80), r.uniform(4, 18)
        if r.random() < 0.5:
            x, y = y, x
        a = r.uniform(0, math.pi)
        dd.line((x * U, y * U, (x + math.cos(a) * 5) * U, (y + math.sin(a) * 5) * U), fill=160, width=U)
    dn = ImageChops.multiply(dn.filter(ImageFilter.GaussianBlur(0.8 * U)), body)
    h = ImageChops.subtract(h, dn.point(lambda v: int(v * 0.16)))
    _corner_cache[key] = (body, h, kind, metal)
    return _corner_cache[key]


GOLD_M = [(0.0, (24, 8, 0)), (0.18, (70, 32, 4)), (0.34, (130, 74, 14)), (0.46, (178, 116, 28)),
          (0.53, (150, 92, 20)), (0.6, (196, 134, 34)), (0.7, (218, 156, 42)), (0.84, (248, 196, 64)),
          (0.94, (255, 222, 96)), (1.0, (255, 236, 132))]
IRON_M = [(0.0, (10, 8, 8)), (0.2, (26, 22, 22)), (0.38, (46, 42, 42)), (0.47, (68, 62, 60)), (0.53, (52, 46, 44)),
          (0.62, (74, 68, 64)), (0.7, (88, 80, 74)), (0.86, (140, 124, 100)), (1.0, (204, 176, 126))]
BRONZE_M = [(0.0, (22, 8, 2)), (0.2, (64, 30, 10)), (0.38, (118, 66, 28)), (0.47, (156, 96, 42)),
            (0.53, (130, 76, 32)), (0.62, (170, 108, 50)), (0.7, (186, 124, 58)), (0.88, (232, 172, 84)), (1.0, (250, 206, 112))]
GEM_M = [(0.0, (26, 2, 2)), (0.35, (80, 8, 6)), (0.6, (140, 18, 10)), (0.8, (200, 44, 18)), (0.92, (240, 96, 36)),
         (1.0, (255, 170, 80))]


def metal_value(h, hpx=14.0, gain=0.95):
    """Height (L, 0..255 = 0..hpx sprite px) -> a ramp position (L): Lambert from the top left, re-centred so a
    flat face sits mid-ramp, minus cavity occlusion, plus a broad top-left to bottom-right sweep."""
    from PIL import ImageMath
    kx = ImageFilter.Kernel((3, 3), [-1, 0, 1, -2, 0, 2, -1, 0, 1], 4, 128)
    ky = ImageFilter.Kernel((3, 3), [1, 2, 1, 0, 0, 0, -1, -2, -1], 4, 128)    # Pillow flips rows
    hs = h.filter(ImageFilter.GaussianBlur(0.7 * K4))
    gx, gy = hs.filter(kx), hs.filter(ky)
    ao = ImageChops.subtract(hs.filter(ImageFilter.GaussianBlur(5 * K4)), hs)        # recesses
    w, hh = h.size
    sweep = Image.blend(Image.linear_gradient("L").rotate(90).resize((w, hh)).transpose(Image.FLIP_LEFT_RIGHT),
                        Image.linear_gradient("L").resize((w, hh)), 0.5)
    if sweep.getpixel((0, 0)) > 128:
        sweep = ImageChops.invert(sweep)
    lx, ly, lz = -0.62, -0.62, 0.48
    k = hpx / 255.0 * 0.5        # (v-128)*4/8 = slope in height units per px
    v = ImageMath.lambda_eval(lambda e: (
        0.70 + ((-(e["gx"] - 128) * k * 4 * lx - (e["gy"] - 128) * k * 4 * ly + lz)
                / (((e["gx"] - 128) * k * 4) ** 2 + ((e["gy"] - 128) * k * 4) ** 2 + 1.0) ** 0.5 - lz) * gain
        - e["ao"] / 255.0 * 1.6 + (0.5 - e["sw"] / 255.0) * 0.12) * 255.0,
        gx=gx.convert("F"), gy=gy.convert("F"), ao=ao.convert("F"), sw=sweep.convert("F"))
    return ImageMath.lambda_eval(lambda e: e["max"](e["min"](e["v"], 255.0), 0.0), v=v).convert("L")


def shade_corner(body, h, kind, metal, design):
    val = metal_value(h)
    # a cast surface: faint pitting on the flats, so it isn't plastic
    pit = BK.noise(h.width, h.height, 1.2 * K4, 41, blur=0.5 * K4).point(lambda v: int(128 + (v - 128) * 0.07))
    val = posterize_soft(val, 9, 0.6 * K4)
    val = ImageChops.add(val, pit, 1, -128)
    if metal == "gold":
        col = gradmap(val, GOLD_M)
    else:
        col = gradmap(val, IRON_M)
        col = Image.composite(gradmap(val, BRONZE_M), col, kind.point(lambda v: 255 if v > 200 else 0))
    if design == "filigree":
        col = Image.composite(gradmap(val, GEM_M), col, kind.point(lambda v: 255 if 100 < v < 160 else 0))
    # hard rim light on the outer edges facing the top left
    edge = ImageChops.subtract(body, body.filter(ImageFilter.MinFilter(int(1.0 * K4) * 2 + 1)))
    facing = ImageChops.subtract(body, ImageChops.offset(body, int(1.5 * K4), int(1.5 * K4)))
    rim = ImageChops.multiply(edge, facing.filter(ImageFilter.MaxFilter(int(1.0 * K4) * 2 + 1)))
    rimc = (255, 228, 120) if metal == "gold" else (226, 182, 112)
    col.paste(solid(col.size, rimc), (0, 0), rim.point(lambda v: int(v * 0.95)))
    rgba = col.convert("RGBA")
    rgba.putalpha(body)
    return rgba


CORNER_SCALE = 1.0


def corner_paste(big, design, corner):
    """corner: 'tl','tr','bl','br'. The dark outline and a warm cast shadow go under the piece."""
    body, h, kind, metal = corner_sprite(design, 3)
    fx, fy = corner[1] == "r", corner[0] == "b"
    tr = lambda im: (im.transpose(Image.FLIP_LEFT_RIGHT) if fx else im).transpose(Image.FLIP_TOP_BOTTOM) if fy else (
        im.transpose(Image.FLIP_LEFT_RIGHT) if fx else im)
    b, hh, kk = tr(body), tr(h), tr(kind)
    rgba = shade_corner(b, hh, kk, metal, design)
    tgt = (int(rgba.width * S / K4 * CORNER_SCALE), int(rgba.height * S / K4 * CORNER_SCALE))
    rgba = rgba.resize(tgt, Image.LANCZOS)
    bm = b.resize(tgt, Image.LANCZOS)
    cx0, cy0, cx1, cy1 = sc(COVER)
    ins = int(-1 * S)
    x = cx0 + ins if not fx else cx1 - tgt[0] - ins
    y = cy0 + ins if not fy else cy1 - tgt[1] - ins
    # cast shadow (warm, down-right) and the dark outline
    shadow = bm.filter(ImageFilter.GaussianBlur(2.5 * S)).point(lambda v: int(v * 0.7))
    big.paste(solid(bm.size, (20, 4, 0)), (x + int(2 * S), y + int(3 * S)), shadow)
    outline = bm.filter(ImageFilter.MaxFilter(int((1.2 + 0.8 * (CORNER_SCALE > 1)) * S) * 2 + 1))
    big.paste(solid(bm.size, (26, 10, 2)), (x, y), outline)
    big.paste(rgba.convert("RGB"), (x, y), rgba.split()[3])


# ================================================================== F6 one light
def relight(img, level, g):
    """One light from the top left across the whole book: a broad falloff on the cover, the left page darker as
    it curves down into the spine (turned away from the light), the right page catching a ridge as it rises."""
    if level == "today":
        return img
    k = {"L1": 0.5, "L2": 1.0, "L3": 1.6}[level]
    w, h = img.size
    # the broad diagonal: +6% at the top left to -16% at the bottom right (x k)
    hx = Image.linear_gradient("L").rotate(90).resize((w, h))          # 0 left .. 255 right
    hx = hx.transpose(Image.FLIP_LEFT_RIGHT) if hx.getpixel((0, 0)) > 128 else hx
    vy = Image.linear_gradient("L").resize((w, h))                     # 0 top .. 255 bottom
    dg = Image.blend(hx, vy, 0.5)
    gl = dg.point(lambda v: int(128 * (1 + 0.06 * k - (v / 255) * 0.22 * k)))
    img = scale_rgb(img, gl)
    # page curvature (the pages only)
    pg = blank((w, 1))
    vals = []
    for x in range(w):
        X = x / S
        if X < GUT:
            dx = GUT - X
            v = 128 * (1 - 0.13 * k * math.exp(-((dx - 40) / 70) ** 2))        # left: turning away
        else:
            dx = X - GUT
            v = 128 * (1 + 0.07 * k * math.exp(-((dx - 70) / 45) ** 2) - 0.05 * k * math.exp(-((dx - 8) / 18) ** 2))
        vals.append(max(0, min(255, int(v))))
    pg.putdata(vals)
    pm = blank((w, h))
    ImageDraw.Draw(pm).rectangle(sc((g.px0 - 30, g.py0 - 10, g.px1 + 30, g.py1 + 30)), fill=255)
    lit = scale_rgb(img, pg.resize((w, h)))
    return Image.composite(lit, img, pm.filter(ImageFilter.GaussianBlur(10 * S)))

# ================================================================== the book
V4 = dict(paper="Ktan2", edges="fan", pstep=0.7, cover="C2", gilt=True, corners="cast", light="L2", margin=11,
          cscale=1.25, dev="none", fdepth=1.3, stacklit=1.0, **{"print": 2})


def _draw(c, bg):
    """The book before the light, at 2x, over a flat grey `bg`. Returns (image, the leaves' union mask)."""
    g = Geo(c["margin"])
    global CORNER_SCALE, DEVMODE
    CORNER_SCALE = c["cscale"]
    DEVMODE = c["dev"]
    big = Image.new("RGB", (W * S, H * S), (bg, bg, bg))
    cover_new(big, c["cover"], c["gilt"], c["margin"])
    bare = big.copy()
    for cn in ("bl", "br"):
        corner_paste(big, c["corners"], cn)
    gold = ImageChops.difference(big, bare).convert("L").point(lambda v: 255 if v > 6 else 0)
    union = [None]
    tone = step_tone(c["pstep"])
    leaves_fan(big, g, tone, union, c.get("fdepth", 1.0))
    top_leaf(big, g, c["paper"], "worn", tone, c["print"])
    BK.stack_shadow(big, gold, union[0])
    for cn in ("tl", "tr"):
        corner_paste(big, c["corners"], cn)
    return big, union[0]


def unmatte(on_a, on_b, a, b):
    """RGBA from the same art drawn over two flat greys a < b (difference matting), with ImageMath."""
    ca, cb = on_a.split(), on_b.split()
    span = float(b - a)
    d = ImageMath.lambda_eval(lambda e: (e["b0"] - e["a0"] + e["b1"] - e["a1"] + e["b2"] - e["a2"]) / 3.0,
                              a0=ca[0].convert("F"), a1=ca[1].convert("F"), a2=ca[2].convert("F"),
                              b0=cb[0].convert("F"), b1=cb[1].convert("F"), b2=cb[2].convert("F"))
    al = ImageMath.lambda_eval(lambda e: e["max"](e["min"](1.0 - e["d"] / span, 1.0), 0.0), d=d)
    out = []
    for ch in ca:
        v = ImageMath.lambda_eval(lambda e: e["max"](e["min"]((e["c"] - (1.0 - e["al"]) * a) / e["max"](e["al"], 0.004),
                                                               255.0), 0.0), c=ch.convert("F"), al=al)
        out.append(v.convert("L"))
    A = ImageMath.lambda_eval(lambda e: e["al"] * 255.0 + 0.5, al=al).convert("L")
    A = A.point(lambda v: 0 if v <= 0 else v)
    return Image.merge("RGBA", out + [A])


def build_rgba(cfg=None):
    """The book alone, 1092x748 RGBA at 1x, lit, without its drop shadow (that ships as a 9-slice)."""
    c = dict(V4)
    c.update(cfg or {})
    lo, hi = 64, 192
    big_a, union = _draw(c, lo)
    big_b, _ = _draw(c, hi)
    rgba = unmatte(big_a, big_b, lo, hi)
    g = Geo(c["margin"])
    rgb = rgba.convert("RGB")
    lit = relight(rgb, c["light"], g)
    if c.get("stacklit") and union is not None:
        page = blank(rgb.size)
        ImageDraw.Draw(page).rectangle(sc((g.px0 + 4, g.py0 + 4, g.px1 - 4, g.py1 - 4)), fill=255)
        m = ImageChops.subtract(union, page.filter(ImageFilter.GaussianBlur(2 * S)))
        lit = Image.composite(rgb, lit, m.point(lambda v: int(v * c["stacklit"])))
    lit.putalpha(rgba.getchannel("A"))
    small = lit.convert("RGBa").resize((W, H), Image.LANCZOS).convert("RGBA")
    return small


def build_on(bg, cfg=None):
    """The book over a 1092x748 RGB background (with its drop shadow), for proofs."""
    out = bg.convert("RGB").resize((W, H))
    out = Image.composite(Image.new("RGB", out.size, BK.DROP["colour"]), out, BK.drop_shadow_mask(out.size, 1))
    out.paste(build_rgba(cfg), (0, 0), build_rgba(cfg))
    return out
