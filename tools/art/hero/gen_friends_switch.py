"""The Friends & Foes switch: two medallions joined by a branch and a blade (3.10.6, Joe picked A 2026-12-22).
Writes Art/book/friends-switch.tga (1024 x 512), four whole pictures of 406 x 150, one for each state:
  0,0      Friends chosen            512,0    Foes chosen
  0,160    Friends chosen, Foes under the pointer
  512,160  Foes chosen, Friends under the pointer
The chosen medallion is the larger: knurled gilt rim, rays on enamel in its side's colour (green or rubric), the briar
wreath of the grudge plate, a ribbon in the same colour. The other is dull bronze with a plain ribbon; under the
pointer its rim turns gilt and its colours come up. A leafy branch runs to Friends and a sword to Foes, meeting at a
gem of both colours; the chosen side's half is drawn darker. The names go on the ribbons at run time.
Geometry (ChronGrudges.lua's G.switch mirrors it): the medallions' centres at (93, 64) and (313, 64); the ribbon's
band starts 46 px under the chosen centre, 34 px under the other.
Engraved with engrave.py and gen_grudge_plate.py's parts. All 1:1 at game size. Drawn by us, MIT.
usage: gen_friends_switch.py OUT_DIR   (OUT_DIR: the tree's Art/book)"""
import math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_grudge_plate as G
from engrave import Plate, WASH

K = 6                                      # drawn at 6 px to the pixel
W, H = 406, 150
CX, CY = (93, 313), 64                     # the medallions' centres
R = (31, 39)                               # a medallion's radius: the other, the chosen
RIBBON = (34, 46)                          # the ribbon's top under the centre, likewise
SIDE = ((46, 84, 48), (134, 26, 18))       # Friends, Foes
DULL = ((112, 112, 72), (156, 92, 58))     # the gem's halves on the side not chosen
INK, GILT, BRONZE = G.INKA, G.GILT, (126, 92, 54, 255)


def blank():
    return Image.new("RGBA", (W * K, H * K), (0, 0, 0, 0))

def ell(d, x, y, r, **kw):
    d.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], **kw)

def soft(c, x, y, r, col, a, blur):
    """A blurred disc: a shadow, or the light behind the chosen medallion."""
    m = Image.new("L", c.size, 0)
    ell(ImageDraw.Draw(m), x, y, r, fill=int(255 * a))
    s = Image.new("RGBA", c.size, col + (0,))
    s.putalpha(m.filter(ImageFilter.GaussianBlur(blur * K)))
    c.alpha_composite(s)

def over(c, col, alpha):
    """A flat colour laid over c at a per-pixel alpha (0 to 1)."""
    s = np.zeros((H * K, W * K, 4), np.uint8)
    s[..., :3], s[..., 3] = col, (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    c.alpha_composite(Image.fromarray(s))

def emblem(i, n, lit, hover):
    p = Plate(64, 64, k=6.0, seed=5 + 6 * i, spmul=1.0)
    if i == 0:
        G.mug(p, 21.5, 35, 23, 12, -1)
        G.mug(p, 42.5, 35, 23, -12, 1)
    else:
        G.sword(p, 9, 56, 55, 8, 4.6, guard=1.7)
        G.sword(p, 55, 56, 9, 8, 4.6, guard=1.7)
        G.skull(p, 32, 33, 26)
    im = p.render(out=(n * K, n * K))
    if lit:                                # a pale keyline, so the ink reads on the dark enamel
        o = Image.new("RGBA", im.size, (244, 222, 170, 0))
        o.putalpha(im.getchannel("A").filter(ImageFilter.MaxFilter(2 * int(0.9 * K) + 1)))
        o.alpha_composite(im)
        return o
    if hover:
        return im
    a = np.asarray(im).astype(np.float32)
    grey = a[..., :3].mean(-1, keepdims=True) / 255 * np.array([255, 226, 176])
    a[..., :3] = a[..., :3] * 0.45 + grey * 0.55
    return Image.fromarray(a.astype(np.uint8))

def medallion(c, i, lit, hover):
    x, y, r = CX[i], CY, R[lit]
    bright = lit or hover
    soft(c, x + 1.5, y + 3.5, r, (30, 12, 2), 0.6, 2.2)
    d = ImageDraw.Draw(c)
    hi, lo = ((255, 232, 168), (110, 70, 22)) if bright else ((188, 146, 92), (74, 48, 24))
    band = 6.5 if lit else 5
    ell(d, x, y, r + 0.9, fill=INK)
    ell(d, x, y, r, fill=GILT if bright else BRONZE)
    ov = blank()                           # the rim's bevel: light from the top left
    od = ImageDraw.Draw(ov)
    for a in range(0, 360, 2):
        t = math.cos(math.radians(a - 225))
        for inset, col, k in ((0, hi if t > 0 else lo, 225), (band / 2, lo if t > 0 else hi, 130)):
            q = r - inset
            od.arc([(x - q) * K, (y - q) * K, (x + q) * K, (y + q) * K], a, a + 2.4, fill=col + (int(abs(t) * k),), width=int(band * 0.5 * K))
    c.alpha_composite(ov)
    d = ImageDraw.Draw(c)
    if lit:
        for j in range(60):
            a = j * math.pi / 30
            ell(d, x + math.cos(a) * (r - band / 2), y + math.sin(a) * (r - band / 2), 0.8, fill=(94, 58, 18, 255))
    f = r - band
    mix = 1 if lit else 0.6 if hover else 0.3
    ell(d, x, y, f + 0.9, fill=INK)
    ell(d, x, y, f, fill=tuple(int(a * mix + b * (1 - mix)) for a, b in zip(SIDE[i], (196, 150, 92))) + (255,))
    m = Image.new("L", c.size, 0)
    ell(ImageDraw.Draw(m), x, y, f, fill=255)
    field = np.asarray(m, np.float32) / 255
    yy, xx = np.mgrid[0:H * K, 0:W * K] / K
    dist = np.hypot(xx - x, yy - y)
    if lit:                                # enamel: light in the middle, engraved rays
        over(c, (255, 206, 120), np.clip(1 - dist / f, 0, 1) ** 1.1 * 0.55 * field)
        rays = (np.arctan2(yy - y, xx - x) * 36 / (2 * np.pi)) % 1 < 0.22
        over(c, (255, 220, 150), rays * 0.22 * np.clip((dist - 8) / 12, 0, 1) * field)
    over(c, (24, 8, 2), np.clip((np.hypot(xx - x - 0.8, yy - y - 1.6) - (f - 5)) / 6, 0, 1) * 0.55 * field)   # the rim's shade
    n = 56 if lit else 42
    c.alpha_composite(emblem(i, n, lit, hover), (int((x - n / 2) * K), int((y - n / 2) * K)))

def ribbon(c, i, lit, hover):
    a = np.asarray(G.ribbon().resize((210 * K, 34 * K), Image.LANCZOS)).astype(np.float32)
    lum = a[..., :3].mean(-1, keepdims=True) / np.mean(WASH["rubric"])
    to = np.array(SIDE[i], np.float32) * 1.12 if lit else np.array((236, 196, 128) if hover else (208, 164, 104), np.float32)
    a[..., :3] = np.clip(to * np.clip(lum, 0, 1.25), 0, 255)
    src = Image.fromarray(a.astype(np.uint8))
    e, w = 34 * K, (92 + 52) * K
    o = Image.new("RGBA", (w, 34 * K), (0, 0, 0, 0))
    o.paste(src.crop((0, 0, e, 34 * K)), (0, 0))
    o.paste(src.crop((60 * K, 0, 150 * K, 34 * K)).resize((w - 2 * e, 34 * K)), (e, 0))
    o.paste(src.crop((src.width - e, 0, src.width, 34 * K)), (w - e, 0))
    if not lit:
        o = o.resize((int(o.width * 0.84), int(o.height * 0.84)), Image.LANCZOS)
    at = (int(CX[i] * K - o.width / 2), (CY + RIBBON[lit]) * K)
    m = Image.new("L", c.size, 0)
    m.paste(o.getchannel("A"), (at[0] + K, at[1] + 2 * K))
    s = Image.new("RGBA", c.size, (30, 12, 2, 0))
    s.putalpha(m.filter(ImageFilter.GaussianBlur(1.5 * K)).point(lambda v: int(v * 0.45)))
    c.alpha_composite(s)
    c.alpha_composite(o, at)

def branch(p, x0, x1):
    n = 60
    f = lambda t: (x0 + (x1 - x0) * t, CY + 3.2 * math.sin(t * math.pi * 2.4))
    stem = p.mask(lambda d, k: d.line(p.P([f(t / n) for t in range(n + 1)]), fill=255, width=int(3.4 * k), joint="curve"))
    p.region(stem, 0.6, ang=80, sp=1.1, cross=0)
    p.wash(stem, "ochre", 0.45)
    p.outline(stem, 0.8)
    for t, s in ((0.16, 1), (0.34, -1), (0.52, 1), (0.70, -1), (0.86, 1)):
        x, y = f(t)
        an, L, w = math.pi + s * 0.85, 15, 8
        ca, sa = math.cos(an), math.sin(an)
        A, B = [], []
        for j in range(17):
            q = j / 16
            r = math.sin(math.pi * q) ** 0.75 * w / 2
            A.append((x + ca * L * q - sa * r, y + sa * L * q + ca * r))
            B.append((x + ca * L * q + sa * r, y + sa * L * q - ca * r))
        m = p.poly(A + B[::-1])
        p.region(m, 0.12, ang=math.degrees(an) + 38, sp=1.15, cross=0)
        p.wash(m, "verdigris", 0.75)
        p.outline(m, 0.8)
        p.stroke([(x, y), (x + ca * L * 0.85, y + sa * L * 0.85)], 0.6)

def joined(c, on):
    """The branch, the blade and the gem where they meet, in the middle of the gap the chosen wreath leaves."""
    mid = 219 if on == 0 else 187
    for i in (0, 1):
        p = Plate(W, H, k=K, seed=3, spmul=1.0)
        if i == 0:
            branch(p, mid - 8, CX[0] + (62 if on == 0 else 31))
        else:
            G.sword(p, mid + 6, CY, CX[1] - (66 if on == 1 else 32), CY, 8, guard=1.7)
        im = np.asarray(p.render()).copy()
        if i != on:
            im[..., 3] = (im[..., 3] * 0.62).astype(np.uint8)
        c.alpha_composite(Image.fromarray(im))
    d = ImageDraw.Draw(c)
    gem = lambda q: [(mid * K, (CY - q) * K), ((mid + q) * K, CY * K), (mid * K, (CY + q) * K), ((mid - q) * K, CY * K)]
    for q, col in ((12.4, INK), (11, GILT), (8, INK)):
        d.polygon(gem(q), fill=col)
    q = 6.8
    for i, s in ((0, -1), (1, 1)):
        d.polygon([(mid * K, (CY - q) * K), (mid * K, (CY + q) * K), ((mid + s * q) * K, CY * K)], fill=(SIDE if i == on else DULL)[i] + (255,))

def switch(on, hover):
    c = blank()
    soft(c, CX[on], CY, 50, (255, 232, 170), 0.85, 9)
    joined(c, on)
    w = blank()
    w.paste(G.wreath().resize((160 * K, 160 * K), Image.LANCZOS), ((CX[on] - 80) * K, (CY - 80) * K))
    c.alpha_composite(w)
    for i in (0, 1):
        medallion(c, i, i == on, hover and i != on)
    for i in (0, 1):
        ribbon(c, i, i == on, hover and i != on)
    return c.resize((W, H), Image.LANCZOS)

def main():
    sh = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
    for hover in (False, True):
        for on in (0, 1):
            sh.paste(switch(on, hover), (512 * on, 160 * hover))
    sh.save(os.path.join(sys.argv[1], "friends-switch.tga"), compression="tga_rle")

if __name__ == "__main__":
    main()
