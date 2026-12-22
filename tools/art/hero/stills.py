"""The free-standing still lifes that close a page (3.10.5): Scholomance's and Hyjal's, with the soft shapes that lay
the page's paper back under them. Cut with the roundels' burin. Drawn by us, MIT."""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from engrave import Plate, hgrad, noisy
from kit import moon

SIZE = 256


def skull(p, cx, cy, r, lit=(0.0, 0.62)):
    def shade(q):
        d = np.clip(((q.X - cx) * 0.8 + (q.Y - cy) * 0.35) / r, -1, 1)
        return np.clip(lit[0] + (lit[1] - lit[0]) * np.clip(d + 0.25, 0, 1.2), 0, 1)
    jaw = p.poly([(cx - r * 0.5, cy + r * 0.62), (cx + r * 0.5, cy + r * 0.62), (cx + r * 0.46, cy + r * 1.08), (cx + r * 0.3, cy + r * 1.26), (cx - r * 0.3, cy + r * 1.26), (cx - r * 0.46, cy + r * 1.08)])
    p.region(jaw, shade, ang=78, sp=2.8, cross=0); p.outline(jaw, 1.0)
    pts = []
    for i in range(48):                 # brow broad, cheekbones out, then in to the teeth
        a = 2 * math.pi * i / 48
        x, y = math.cos(a), math.sin(a)
        w = 1.0 if y < 0.1 else 1.0 - 0.42 * ((y - 0.1) / 0.9) ** 1.6
        if 0.3 < y < 0.62: w += 0.07
        pts.append((cx + r * x * w * 0.98, cy + r * y * (0.98 if y < 0 else 0.84)))
    m = p.poly(pts)
    p.region(m, shade, ang=lambda q: 62 + (q.X - cx) / r * 34, sp=2.8, wav=0.2, cross=0); p.outline(m, 1.3)
    for s in (-1, 1):
        e = p.poly([(cx + s * r * 0.14, cy + r * 0.2), (cx + s * r * 0.34, cy + r * 0.02), (cx + s * r * 0.66, cy + r * 0.06), (cx + s * r * 0.72, cy + r * 0.3), (cx + s * r * 0.5, cy + r * 0.46), (cx + s * r * 0.22, cy + r * 0.4)])
        p.region(e, 1.0, ang=30, sp=1.8); p.outline(e, 1.0)
        p.stroke([(cx + s * r * 0.1, cy + r * 0.06), (cx + s * r * 0.4, cy - r * 0.1), (cx + s * r * 0.78, cy)], 0.9)
    n = p.poly([(cx, cy + r * 0.38), (cx - r * 0.13, cy + r * 0.62), (cx, cy + r * 0.57), (cx + r * 0.13, cy + r * 0.62)])
    p.region(n, 1.0, sp=1.8)
    for i in range(-3, 4):
        x = cx + i * r * 0.13
        p.stroke([(x, cy + r * 0.8), (x, cy + r * 1.12)], 0.7)
    p.stroke([(cx - r * 0.44, cy + r * 0.96), (cx + r * 0.44, cy + r * 0.96)], 0.8)
    p.stroke([(cx + r * 0.2, cy - r * 0.9), (cx + r * 0.12, cy - r * 0.66), (cx + r * 0.26, cy - r * 0.5), (cx + r * 0.16, cy - r * 0.3)], 0.8)


def candle(p, x, base, h, w=9, lit=True):
    m = p.poly([(x - w / 2, base), (x - w / 2, base - h), (x + w / 2, base - h + 2), (x + w / 2, base)])
    p.region(m, hgrad(x - w / 2, 0.02, x + w / 2, 0.42), ang=90, sp=2.6, cross=0); p.outline(m, 0.9)
    p.stroke([(x - w / 2, base - h * 0.7), (x - w / 2 - 2, base - h * 0.55), (x - w / 2, base - h * 0.5)], 0.9)
    if lit:
        f = p.poly([(x, base - h - 24), (x + 5, base - h - 11), (x + 3, base - h - 3), (x - 3, base - h - 3), (x - 5, base - h - 11)])
        p.region(f, 0.0, cross=0); p.outline(f, 0.9); p.wash(f, "ember", 0.8)
        fy = base - h - 12
        for i in range(12 if w > 7 else 0):         # the light, cut as short rays
            a = 2 * math.pi * (i + 0.5) / 12
            if math.sin(a) > 0.75:
                continue
            r0, r1 = 17, 25 if i % 2 else 31
            p.stroke([(x + r0 * math.cos(a), fy + r0 * math.sin(a)), (x + r1 * math.cos(a), fy + r1 * math.sin(a))], 0.7)


def book(p, x0, y0, x1, y1, col, tone=0.4, seed=0):
    """A book lying flat, its spine toward us."""
    m = p.poly([(x0, y0), (x1 - 4, y0), (x1, y0 + 4), (x1, y1 - 4), (x1 - 4, y1), (x0, y1), (x0 - 4, (y0 + y1) / 2)])
    p.region(m, noisy(hgrad(x0, tone * 0.5, x1, tone * 1.5), 0.04), ang=0, sp=3, wav=0.2, cross=0); p.outline(m, 1.2)
    p.wash(m, col, 0.5)
    for t in (0.14, 0.2, 0.8, 0.86):
        x = x0 + (x1 - x0) * t
        p.stroke([(x, y0 + 1), (x, y1 - 1)], 0.9)


def still():
    """A scholar's still life: 330 x 330 units, free-standing on the page."""
    W, H = 330, 330
    p = Plate(W, H, k=3, seed=7)
    p.region(p.rect(0, 0, W, H), 0.0, cross=0)
    sh = p.ellipse(14, 278, 318, 318)
    p.region(sh, lambda q: 0.55 * np.clip(1 - np.hypot((q.X - 166) / 152, (q.Y - 298) / 20), 0, 1), ang=0, sp=3.2, wav=0.5, cross=0)
    book(p, 58, 268, 262, 300, "rubric", 0.45); book(p, 76, 240, 248, 268, "slate", 0.4); book(p, 64, 216, 232, 240, "ochre", 0.4)
    skull(p, 132, 162, 44)
    # the open book leaning on the pile
    for s, pts in ((-1, [(196, 292), (176, 226), (222, 218), (246, 288)]), (1, [(246, 288), (222, 218), (270, 214), (300, 284)])):
        m = p.poly(pts)
        p.region(m, 0.05 if s < 0 else 0.14, ang=80, sp=3, cross=0); p.outline(m, 1.3)
        a, b, c, d = pts[1], pts[2], pts[3], pts[0]
        for i in range(1, 8):
            t = 0.12 + i * 0.1
            l = (a[0] + (d[0] - a[0]) * t, a[1] + (d[1] - a[1]) * t); r = (b[0] + (c[0] - b[0]) * t, b[1] + (c[1] - b[1]) * t)
            p.stroke([(l[0] + 6, l[1]), (r[0] - 6 - (i % 3) * 5, r[1])], 0.7)
    candle(p, 214, 216, 74, 15)
    dish = p.ellipse(192, 208, 236, 222)
    p.region(dish, 0.45, ang=0, sp=2.6); p.outline(dish, 1.0)
    candle(p, 214, 214, 74, 15)
    candle(p, 40, 300, 48, 13); d2 = p.ellipse(22, 294, 58, 308); p.region(d2, 0.45, ang=0, sp=2.6); p.outline(d2, 1.0); candle(p, 40, 299, 48, 13)
    # a quill in its well
    well = p.poly([(276, 306), (272, 288), (280, 280), (302, 280), (310, 288), (306, 306)])
    p.region(well, 0.75, ang=0, sp=2.8); p.outline(well, 1.1)
    q = [(290, 282), (300, 236), (318, 186), (324, 160), (308, 184), (292, 230)]
    m = p.poly(q); p.region(m, 0.16, ang=55, sp=3, cross=0); p.outline(m, 1.0); p.stroke([(290, 282), (304, 226), (323, 162)], 0.8)
    p.wash(m, "verdigris", 0.35)
    return p.render(out=(660, 660))


def leaf(p, x, y, L, a, tone=0.25, w=0.3):
    c, s = math.cos(a), math.sin(a)
    pts = []
    for sd in (1, -1):
        for i in range(9):
            t = i / 8 if sd > 0 else 1 - i / 8
            v = sd * L * w * math.sin(math.pi * t ** 0.8)
            pts.append((x + L * t * c - v * s, y + L * t * s + v * c))
    m = p.poly(pts)
    p.region(m, tone, ang=math.degrees(a) + 50, sp=2.6, cross=0); p.outline(m, 1.0); p.wash(m, "verdigris", 0.6)
    p.stroke([(x, y), (x + L * 0.9 * c, y + L * 0.9 * s)], 0.8)


def stump():
    """A sapling of the world tree on an old stump, with a moon lantern: Hyjal's tailpiece."""
    W, H = 330, 330
    p = Plate(W, H, k=3, seed=9)
    p.region(p.rect(0, 0, W, H), 0.0, cross=0)
    sh = p.ellipse(8, 276, 322, 318)
    p.region(sh, lambda q: 0.55 * np.clip(1 - np.hypot((q.X - 166) / 156, (q.Y - 297) / 21), 0, 1), ang=0, sp=3.2, wav=0.5, cross=0)
    body = p.poly([(104, 206), (98, 250), (84, 278), (58, 300), (100, 296), (124, 306), (150, 296), (178, 308), (204, 296), (246, 302), (222, 280), (208, 250), (204, 206)])
    p.region(body, noisy(hgrad(84, 0.18, 226, 0.75), 0.08), ang=lambda q: 90 + (q.X - 154) * 0.25, sp=3.2, wav=0.8); p.outline(body, 1.4); p.wash(body, "ochre", 0.3)
    for x in (122, 142, 166, 188):
        p.stroke([(x, 214), (x + (x - 154) * 0.06, 246), (x + (x - 154) * 0.25, 284)], 1.0)
    top = p.ellipse(102, 188, 206, 224)
    p.region(top, 0.05, ang=0, sp=3, cross=0); p.outline(top, 1.4)
    for k in (0.75, 0.5, 0.26):
        t = np.linspace(0, 2 * math.pi, 40)
        p.stroke([(154 + 52 * k * math.cos(a), 206 + 18 * k * math.sin(a)) for a in t], 0.8)
    stem = [(152, 206), (156, 176), (150, 146), (156, 116), (152, 86)]
    p.stroke(stem, 4.2); p.stroke([(155, 160), (178, 140), (196, 134)], 2.2); p.stroke([(151, 144), (128, 126), (112, 122)], 2.2)
    for x, y, L, a in ((152, 88, 46, -1.6), (153, 96, 42, -0.7), (153, 96, 42, -2.45), (156, 118, 40, -0.15), (154, 118, 40, -3.0),
                       (196, 134, 34, -0.75), (196, 134, 34, 0.35), (112, 122, 34, -2.4), (112, 122, 34, 2.75), (178, 141, 26, 0.9), (130, 128, 26, 2.2)):
        leaf(p, x, y, L, a)
    # the lantern
    cx = 268
    p.stroke([(cx - 12, 216), (cx - 8, 202), (cx, 196), (cx + 8, 202), (cx + 12, 216)], 1.6)
    cap = p.poly([(cx - 24, 230), (cx - 10, 214), (cx + 10, 214), (cx + 24, 230)])
    p.region(cap, hgrad(cx - 24, 0.2, cx + 24, 0.8), ang=60, sp=2.8); p.outline(cap, 1.1)
    gl = p.poly([(cx - 18, 230), (cx + 18, 230), (cx + 22, 262), (cx + 14, 286), (cx - 14, 286), (cx - 22, 262)])
    p.region(gl, 0.0, cross=0); p.outline(gl, 1.2); p.wash(gl, "slate", 0.35)
    moon(p, cx, 258, 12)
    for x in (-9, 9):
        p.stroke([(cx + x, 230), (cx + x * 1.25, 262), (cx + x * 0.8, 286)], 0.9)
    ft = p.poly([(cx - 20, 298), (cx - 14, 286), (cx + 14, 286), (cx + 20, 298)])
    p.region(ft, 0.6, ang=0, sp=2.6); p.outline(ft, 1.1)
    # acorns
    for x, y in ((40, 292), (62, 282)):
        nut = p.ellipse(x - 9, y - 12, x + 9, y + 14); p.region(nut, hgrad(x - 9, 0.05, x + 9, 0.6), ang=80, sp=2.6, cross=0); p.outline(nut, 1.0); p.wash(nut, "ochre", 0.5)
        cup = p.poly([(x - 12, y - 4), (x - 9, y - 14), (x, y - 18), (x + 9, y - 14), (x + 12, y - 4)]); p.region(cup, 0.6, ang=45, sp=2.4); p.outline(cup, 1.0)
        p.stroke([(x, y - 18), (x + 3, y - 25)], 1.6)
    return p.render(out=(660, 660))


def silhouette(im):
    """The piece's own shape, soft at the edge: white, its alpha the shape."""
    m = im.split()[3].point(lambda v: 255 if v > 24 else 0).filter(ImageFilter.MaxFilter(9))
    pad = Image.new("L", (m.width + 2, m.height + 2), 0); pad.paste(m, (1, 1))
    ImageDraw.floodfill(pad, (0, 0), 128)
    full = pad.point(lambda v: 0 if v == 128 else 255).crop((1, 1, m.width + 1, m.height + 1))
    out = Image.new("RGBA", m.size, (255, 255, 255, 0))
    out.putalpha(full.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.GaussianBlur(9)))
    return out


def stills(book_dir):
    for name, fn in (("scholomance", still), ("hyjal", stump)):
        im = fn()
        for tag, src in (("", im), ("-mask", silhouette(im))):
            src.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(book_dir, "still-%s%s.tga" % (name, tag)), compression="tga_rle")
