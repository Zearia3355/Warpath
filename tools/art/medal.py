"""Laurel medallions (3.9.0): Art/book/medal.tga, 256 x 256, four 64 px cells per row (row 3 spare).

  columns  common | uncommon | rare | reach (not yet earned)
  rows     0 an upright sword (any other battleground) | 1 Arathi (five keeps in a ring) |
           2 a war banner (the every-field laurels, "*")
  common    a plain gilt coin, milled rim (beta b9: every earned laurel is gilt)
  uncommon  the gilt coin with a rubric wax seal poured on its face, the emblem raised in paler wax
  rare      a gilt medal in a laurel wreath tied with a rubric ribbon
  reach     a faint broken ring and the emblem in outline
Every cell: centre (32, 32); the face's radius is 21 px (R in Lua: drawn size = 64 * r / 21); the rare
wreath reaches 30 px. Colour is in the texture (no vertex tint); alpha is soft.
Run from the repo root: python tools/art/medal.py"""
import math, random, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageChops
ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
U = 8; C = 64; FACE = 21.0
OUT = 64      # the drawn cell's size in px (the design grid stays 64 units)
INK = (46, 28, 10); FADED = (77, 56, 31); PAPER_D = (150, 112, 66)
RUB = (122, 31, 15); RUB_D = (84, 18, 8); RUB_L = (178, 72, 44)
GOLD = (196, 150, 64); GOLD_L = (236, 200, 118); GOLD_D = (112, 74, 22); LEAF = (150, 108, 40)

def mask(): return Image.new("L", (C * U, C * U), 0)
def P(pts): return [(x * U, y * U) for x, y in pts]
def disc(d, cx, cy, r, f=255): d.ellipse([(cx - r) * U, (cy - r) * U, (cx + r) * U, (cy + r) * U], fill=f)
def ring(d, cx, cy, r, w, f=255):
    d.ellipse([(cx - r) * U, (cy - r) * U, (cx + r) * U, (cy + r) * U], outline=f, width=max(1, int(w * U)))
def line(d, a, b, w, f=255): d.line(P([a, b]), fill=f, width=max(1, int(w * U)))
def poly(d, pts, f=255): d.polygon(P(pts), fill=f)
def rot(pts, cx, cy, a):
    c, s = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in pts]

def sword(d, cx, cy, ang, L=24.0, f=255):
    """A sword along the axis at angle ang, centred on (cx, cy): blade with a point, guard, grip, pommel."""
    y0 = cy - L / 2
    bw = 2.3 * L / 24
    blade = [(cx, y0), (cx + bw, y0 + 4.5), (cx + bw * 0.85, y0 + L * 0.64), (cx - bw * 0.85, y0 + L * 0.64), (cx - bw, y0 + 4.5)]
    gw = 5.4 * L / 24
    guard = [(cx - gw, y0 + L * 0.62), (cx + gw, y0 + L * 0.62), (cx + gw * 0.85, y0 + L * 0.62 + 2.8), (cx - gw * 0.85, y0 + L * 0.62 + 2.8)]
    grip = [(cx - 1.7, y0 + L * 0.62 + 1.9), (cx + 1.7, y0 + L * 0.62 + 1.9), (cx + 1.7, y0 + L * 0.9), (cx - 1.7, y0 + L * 0.9)]
    for p in (blade, guard, grip): poly(d, rot(p, cx, cy, ang), f)
    px, py = rot([(cx, y0 + L * 0.95)], cx, cy, ang)[0]
    disc(d, px, py, 2.4 * L / 24, f)

def banner(d, cx, cy, s=1.0, f=255):
    """A war banner: a pole with a spear-point finial and a crossbar, a swallow-tailed cloth hanging from
    it with a diamond cut through. Reads as a flag, never as a mark of warning, down to 20 px."""
    def S(pts): return [(cx + x * s, cy + y * s) for x, y in pts]
    px = -6.5
    poly(d, S([(px - 1.1, -10.5), (px + 1.1, -10.5), (px + 1.1, 13.5), (px - 1.1, 13.5)]), f)        # the pole
    poly(d, S([(px, -15.5), (px + 2.0, -11.5), (px, -10.0), (px - 2.0, -11.5)]), f)                # finial
    poly(d, S([(px - 1.5, -10.3), (9.5, -10.3), (9.5, -8.3), (px - 1.5, -8.3)]), f)               # crossbar
    poly(d, S([(px + 1.1, -8.3), (8.5, -8.3), (8.5, 7.5), (2.3, 3.2), (px + 1.1, 7.5)]), f)        # the cloth
    poly(d, S([(2.0, -4.6), (4.6, -1.6), (2.0, 1.4), (-0.6, -1.6)]), 0)                           # a diamond cut through
    disc(d, cx + 9.5 * s, cy - 9.3 * s, 1.5 * s, f)                                                 # crossbar knob

def emblem(d, kind, cx, cy, s=1.0, f=255):
    if kind == 2:
        banner(d, cx, cy, s, f); return
    if kind == 0:
        sword(d, cx, cy + 0.5, 0, 33 * s, f)   # one upright sword: crossed blades read as a close button at 20 px
    else:
        
        for i in range(5):
            a = i * 2 * math.pi / 5 - math.pi / 2
            x, y = cx + 10.0 * s * math.cos(a), cy + 10.0 * s * math.sin(a)
            h = 3.2 * s   # a small keep: a square with a battlement notch on top
            poly(d, [(x - h, y - h + 1.2), (x - h, y + h), (x + h, y + h), (x + h, y - h + 1.2), (x + h * 0.35, y - h + 1.2),
                     (x + h * 0.35, y - h), (x - h * 0.35, y - h), (x - h * 0.35, y - h + 1.2)], f)
        ring(d, cx, cy, 3.2 * s, 1.2, f); disc(d, cx, cy, 1.0 * s, f)

def finish(m, blur=0.35): return m.filter(ImageFilter.GaussianBlur(blur * U)).resize((OUT, OUT), Image.LANCZOS)
def layer(out, m, col, a=1.0):
    piece = Image.new("RGBA", (OUT, OUT), col + (0,)); piece.putalpha(m.point(lambda v: int(v * a)))
    out.alpha_composite(piece)
def shift(m, dx, dy): k = OUT // 64; return ImageChops.offset(m, dx * k, dy * k)

def sprigs(d, c, r, n=4, L=4.4, W=1.6):
    """Two laurel sprigs hugging the lower rim: a stem along the rim from the foot up each side, leaves
    pointing up along it in pairs."""
    for side in (-1, 1):
        arc = [(c + r * math.cos(math.radians(90 + side * t)), c + r * math.sin(math.radians(90 + side * t))) for t in range(14, 126, 4)]
        d.line(P(arc), fill=255, width=int(0.8 * U))
        for k in range(n):
            a = math.radians(90 + side * (26 + k * 26))
            x, y = c + r * math.cos(a), c + r * math.sin(a)
            tang = a - side * math.pi / 2
            for o in (-1, 1):
                la = tang + o * 0.42
                pts = []
                for i in range(13):
                    t = i / 12; w = W * math.sin(math.pi * t) ** 0.8
                    pts.append((x + math.cos(la) * L * t - math.sin(la) * w, y + math.sin(la) * L * t + math.cos(la) * w))
                for i in range(12, -1, -1):
                    t = i / 12; w = W * math.sin(math.pi * t) ** 0.8
                    pts.append((x + math.cos(la) * L * t + math.sin(la) * w * 0.2, y + math.sin(la) * L * t - math.cos(la) * w * 0.2))
                poly(d, pts)

def gilt_disc(out, c, r):
    """A gilt coin: dark-gold body with a bevelled rim, the face lit from the top left, a struck inner line."""
    m = mask(); d = ImageDraw.Draw(m); disc(d, c, c, r + 0.4); body = finish(m, 0.25)
    layer(out, shift(body, 1, 1), (40, 24, 6), 0.45); layer(out, body, GOLD_D)
    m = mask(); d = ImageDraw.Draw(m); disc(d, c, c, r - 1.6); face = finish(m, 0.25)
    layer(out, face, GOLD)
    g = Image.linear_gradient("L").rotate(45, resample=Image.BICUBIC, expand=False).resize((OUT, OUT))
    layer(out, ImageChops.multiply(ImageChops.invert(g), face).point(lambda v: int(v * 0.55)), GOLD_L)
    return body

def keyline(out, c, r):
    """A dark ink keyline round a gilt coin: gilt under ~10 px goes pale on warm paper without one."""
    m = mask(); d = ImageDraw.Draw(m); ring(d, c, c, r + 0.3, 1.5); layer(out, finish(m, 0.25), INK, 0.95)

def common(kind):
    """Earned, common (laurel polish, beta b9 B9: every earned laurel is gilt): a plain gilt coin in a dark
    keyline, its rim milled with dark struck ticks. No wreath (that is the rare's) and no wax (the uncommon's).
    AD 06:10Z: the first pass read paler than the ink stamp it replaced, so the rim and emblem are dark ink."""
    out = Image.new("RGBA", (OUT, OUT), (0, 0, 0, 0)); c = 32
    gilt_disc(out, c, FACE)
    m = mask(); d = ImageDraw.Draw(m)
    for i in range(36):                                           # the milled edge: dark ticks in the rim
        a = i * 2 * math.pi / 36
        line(d, (c + (FACE - 3.4) * math.cos(a), c + (FACE - 3.4) * math.sin(a)),
             (c + (FACE - 0.2) * math.cos(a), c + (FACE - 0.2) * math.sin(a)), 0.9)
    layer(out, finish(m, 0.2), GOLD_D, 0.95)
    m = mask(); d = ImageDraw.Draw(m); ring(d, c, c, FACE - 3.8, 1.2); layer(out, finish(m), INK, 0.8)
    keyline(out, c, FACE)
    m = mask(); d = ImageDraw.Draw(m); emblem(d, kind, c, c, 0.86); em = finish(m, 0.3)
    layer(out, shift(em, -1, -1), GOLD_L, 0.7); layer(out, em, INK, 0.95)
    return out

def wax_edge(rr, c, r, n=120):
    pts = []; ph = [rr.uniform(0, 6.3) for _ in range(4)]
    for i in range(n):
        a = i * 2 * math.pi / n
        k = r + 0.9 * math.sin(3 * a + ph[0]) + 0.6 * math.sin(5 * a + ph[1]) + 0.5 * math.sin(8 * a + ph[2]) + 0.4 * math.sin(13 * a + ph[3])
        pts.append((c + k * math.cos(a), c + k * math.sin(a)))
    return pts

def uncommon(kind):
    """Earned, uncommon: the gilt coin with a rubric wax seal poured on its face (every earned laurel is
    gilt; the wax marks the rarer deed, the wreath the rarest)."""
    rr = random.Random(5 + kind); out = Image.new("RGBA", (OUT, OUT), (0, 0, 0, 0)); c = 32
    gilt_disc(out, c, FACE)
    keyline(out, c, FACE)
    W = FACE - 4.2                                                 # the wax, leaving a gilt bezel
    m = mask(); d = ImageDraw.Draw(m); poly(d, wax_edge(rr, c, W)); body = finish(m, 0.25)
    layer(out, shift(body, 1, 1), (60, 30, 8), 0.45)
    layer(out, body, RUB)
    m = mask(); d = ImageDraw.Draw(m); ring(d, c, c, W - 3.0, 1.3); pr = finish(m)
    layer(out, shift(pr, 0, -1), RUB_D, 0.8); layer(out, shift(pr, 0, 1), RUB_L, 0.55)   # the pressed ring
    sh = Image.radial_gradient("L").resize((C * 2, C * 2)).crop((C // 2 + 10, C // 2 + 10, C // 2 + 10 + C, C // 2 + 10 + C)).resize((OUT, OUT))
    sh = ImageChops.multiply(ImageChops.invert(sh), body).point(lambda v: int(v * 0.35))
    layer(out, sh, (214, 110, 80))
    m = mask(); d = ImageDraw.Draw(m); emblem(d, kind, c, c, 0.8); em = finish(m, 0.3)
    layer(out, shift(em, 1, 1), RUB_D, 0.9); layer(out, em, (226, 150, 112), 0.95); layer(out, shift(em, -1, -1), (246, 200, 170), 0.25)
    return out

def rare(kind):
    out = Image.new("RGBA", (OUT, OUT), (0, 0, 0, 0)); c = 32
    # the wreath: two branches from the foot round to the top, leaves paired along them
    m = mask(); d = ImageDraw.Draw(m)
    for side in (-1, 1):
        for k in range(9):
            a = math.radians(100 + k * 19) if side < 0 else math.radians(80 - k * 19)
            rr_ = FACE + 4.6
            x, y = c + rr_ * math.cos(a), c + rr_ * math.sin(a)
            tang = a + side * math.pi / 2 * -1
            for o, sz in ((-1, 1.0), (1, 0.85)):
                la = tang + o * 0.55
                L, W = 5.4 * sz, 1.9 * sz
                pts = []
                for i in range(13):
                    t = i / 12; w = W * math.sin(math.pi * t) ** 0.8
                    pts.append((x + math.cos(la) * L * t - math.sin(la) * w, y + math.sin(la) * L * t + math.cos(la) * w))
                for i in range(12, -1, -1):
                    t = i / 12; w = W * math.sin(math.pi * t) ** 0.8
                    pts.append((x + math.cos(la) * L * t + math.sin(la) * w * 0.2, y + math.sin(la) * L * t - math.cos(la) * w * 0.2))
                poly(d, pts)
        ring(d, c, c, FACE + 4.4, 0.8)
    wr = finish(m, 0.3)
    layer(out, shift(wr, 1, 1), (40, 24, 6), 0.4); layer(out, wr, LEAF)
    # ribbon at the foot
    m = mask(); d = ImageDraw.Draw(m)
    poly(d, [(c - 6, c + FACE + 2), (c + 6, c + FACE + 2), (c + 7.5, c + FACE + 7), (c + 4, c + FACE + 5.2), (c, c + FACE + 6.4),
             (c - 4, c + FACE + 5.2), (c - 7.5, c + FACE + 7)])
    layer(out, finish(m, 0.25), RUB)
    gilt_disc(out, c, FACE)                                         # the disc: gilt, lit from the top left
    m = mask(); d = ImageDraw.Draw(m); ring(d, c, c, FACE - 3.6, 0.7); layer(out, finish(m), GOLD_D, 0.8)
    m = mask(); d = ImageDraw.Draw(m); emblem(d, kind, c, c, 0.88); em = finish(m, 0.3)
    layer(out, shift(em, -1, -1), GOLD_L, 0.7); layer(out, em, (92, 58, 14), 0.95)
    return out

def reach(kind):
    out = Image.new("RGBA", (OUT, OUT), (0, 0, 0, 0)); c = 32
    m = mask(); d = ImageDraw.Draw(m)
    for i in range(16):
        a0 = i * 2 * math.pi / 16
        pts = [(c + FACE * math.cos(a0 + t * 0.22), c + FACE * math.sin(a0 + t * 0.22)) for t in range(0, 6)]
        d.line(P(pts), fill=255, width=int(1.0 * U))
    em = mask(); de = ImageDraw.Draw(em); emblem(de, kind, c, c, 0.92)
    inner = em.filter(ImageFilter.MinFilter(int(1.2 * U) | 1))
    m = ImageChops.lighter(m, ImageChops.subtract(em, inner))     # the emblem in outline
    layer(out, finish(m, 0.3), FADED, 0.75)
    return out

def build():
    sheet = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    for row in range(3):
        for col, fn in enumerate((common, uncommon, rare, reach)):
            sheet.alpha_composite(fn(row), (col * C, row * C))
    return sheet

if __name__ == "__main__":
    im = build(); dst = ROOT / "Art" / "book" / "medal.tga"; im.save(dst, compression="tga_rle"); print("wrote", dst)
