"""G2: tone-on-tone ornament printed into the paper, in the paper's own hue a step darker.

A border band inset from each page's edge (two rules, small lozenges, corner flourishes) and a device behind each
top heading (a spiked ring, crossed war axes, swept wings). Three strengths, from barely there to Hearthstone-strong.
Drawn at 4x of 1x, delivered as an L mask over the 2x canvas.
"""
import math, random
from PIL import Image, ImageDraw, ImageFilter, ImageChops

U = 4


def _axe(d, cx, cy, ang, L=58):
    ca, sa = math.cos(ang), math.sin(ang)

    def P(x, y): return ((cx + x * ca - y * sa) * U, (cy + x * sa + y * ca) * U)
    d.polygon([P(-L / 2, -1.8), P(L / 2, -1.8), P(L / 2, 1.8), P(-L / 2, 1.8)], fill=255)
    d.polygon([P(L / 2 + 4, 0), P(L / 2 - 2, -3), P(L / 2 - 2, 3)], fill=255)
    hx = -L / 2 + 8
    for s in (-1, 1):
        d.polygon([P(hx - 4, 2 * s), P(hx - 11, 14 * s), P(hx - 3, 21 * s), P(hx + 7, 18 * s), P(hx + 3, 9 * s),
                   P(hx + 6, 2 * s)], fill=255)


def device(d, cx, cy, scale=1.0):
    r = 30 * scale
    d.ellipse(((cx - r) * U, (cy - r) * U, (cx + r) * U, (cy + r) * U), outline=255, width=int(3.2 * U * scale))
    for k in range(12):
        a = k / 12 * 2 * math.pi
        p = [(cx + math.cos(a - 0.07) * (r + 1), cy + math.sin(a - 0.07) * (r + 1)),
             (cx + math.cos(a + 0.07) * (r + 1), cy + math.sin(a + 0.07) * (r + 1)),
             (cx + math.cos(a) * (r + 8 * scale), cy + math.sin(a) * (r + 8 * scale))]
        d.polygon([(x * U, y * U) for x, y in p], fill=255)
    _axe(d, cx, cy, math.radians(45), 66 * scale)
    _axe(d, cx, cy, math.radians(135), 66 * scale)
    for side in (-1, 1):
        for k, (dy, ln, bow) in enumerate(((-11, 110, 1), (0, 150, -0.6), (11, 100, 1))):
            pts = []
            for i in range(30):
                t = i / 29
                x = cx + side * (r + 12 + t * ln * scale)
                y = cy + dy * scale * (1 - 0.3 * t) + math.sin(t * 2.8) * 6 * scale * bow * (1 if dy <= 0 else -1)
                w = (3.4 - 3.0 * t) * scale
                pts.append((x, y, w))
            top = [(x * U, (y - w / 2) * U) for x, y, w in pts]
            bot = [(x * U, (y + w / 2) * U) for x, y, w in pts]
            d.polygon(top + bot[::-1], fill=255)


def flourish(d, x, y, sx, sy, k=1.0):
    def P(px, py): return ((x + sx * px * k) * U, (y + sy * py * k) * U)
    for (cx, cy, rr, flip) in ((18, 7, 6, 1), (7, 18, 6, -1)):
        pts = []
        for i in range(40):
            t = i / 39 * 4.4
            r = rr * (1 - t / 5.2)
            pts.append(P(cx + math.cos(flip * t + 3.4) * r, cy + math.sin(flip * t + 3.4) * r))
        d.line(pts, fill=255, width=int(1.4 * U * k), joint="curve")
    d.polygon([P(0, 0), P(10, 3), P(3, 10)], fill=255)
    if k > 1:        # a corner device: a quarter medallion with a lozenge and a leaf spray along each rule
        r1, r2 = 26, 30
        d.arc(((x - sx * 0) * U - r2 * k * U, (y) * U - r2 * k * U, x * U + r2 * k * U, y * U + r2 * k * U),
              0, 360, fill=0)
        for rr in (r1, r2):
            box = [x * U - rr * k * U, y * U - rr * k * U, x * U + rr * k * U, y * U + rr * k * U]
            a0 = {(1, 1): 0, (-1, 1): 90, (-1, -1): 180, (1, -1): 270}[(sx, sy)]
            d.arc(box, a0, a0 + 90, fill=255, width=int((1.6 if rr == r2 else 0.9) * U * k))
        q = 5
        cx, cy = x + sx * 15 * k, y + sy * 15 * k
        d.polygon([(cx * U, (cy - q * k) * U), ((cx + q * k) * U, cy * U), (cx * U, (cy + q * k) * U),
                   ((cx - q * k) * U, cy * U)], fill=255)
        for t in range(3):
            lx, ly = x + sx * (36 + t * 9) * k, y + sy * 1.5 * k
            d.ellipse(((lx - 2.2 * k) * U, (ly - 1.1 * k) * U, (lx + 2.2 * k) * U, (ly + 1.1 * k) * U), fill=255)
            lx, ly = x + sx * 1.5 * k, y + sy * (36 + t * 9) * k
            d.ellipse(((lx - 1.1 * k) * U, (ly - 2.2 * k) * U, (lx + 1.1 * k) * U, (ly + 2.2 * k) * U), fill=255)


_cache = {}


# where the heading devices sit. mid: centred on the title (round 2 and v2). lift: raised so the title sits in the
# device's lower third. fade: mid, but faded to a third behind the title's rule-and-diamond line.
DEV = {"mid": ((146, 1.0), (112, 0.85)), "lift": ((104, 0.95), (90, 0.8)), "fade": ((146, 1.0), (112, 0.85)),
       # v3: centred on each page's text axis (x 296 and 801), behind the title itself, inside y 100 to 150
       "v3": ((125, 0.55), (125, 0.55)), "none": None}
AXIS = (296, 801)
FADE_Y = (153, 133)      # the rule-and-diamond lines under the Tally and Records titles


def mask(px0, py0, px1, py1, gut, W, H, S, dev="mid"):
    key = (px0, py0, px1, py1, dev)
    if key in _cache:
        return _cache[key]
    m = Image.new("L", (W * U, H * U), 0)
    d = ImageDraw.Draw(m)
    inset = 15
    for (x0, x1) in ((px0 + inset, gut - 22), (gut + 22, px1 - inset)):
        y0, y1 = py0 + inset, py1 - inset
        for k, w in ((0, 2.2), (4, 1.0)):
            d.rectangle(((x0 + k) * U, (y0 + k) * U, (x1 - k) * U, (y1 - k) * U), outline=255, width=int(w * U))
        r = random.Random(int(x0))
        for horiz, a, b, fixed in ((True, x0 + 40, x1 - 40, y0 + 2), (True, x0 + 40, x1 - 40, y1 - 2),
                                   (False, y0 + 40, y1 - 40, x0 + 2), (False, y0 + 40, y1 - 40, x1 - 2)):
            t = a
            while t < b:
                px, py = (t, fixed) if horiz else (fixed, t)
                q = 2.4
                d.polygon([(px * U, (py - q) * U), ((px + q) * U, py * U), (px * U, (py + q) * U),
                           ((px - q) * U, py * U)], fill=255)
                t += 46 + r.uniform(-1.5, 1.5)
        for (cx, cy, sx, sy) in ((x0, y0, 1, 1), (x1, y0, -1, 1), (x0, y1, 1, -1), (x1, y1, -1, -1)):
            flourish(d, cx + sx * 6, cy + sy * 6, sx, sy, 1.25)
    if DEV[dev] is None:
        pass
    elif dev == "v3":
        (ly, ls), (ry, rs) = DEV[dev]
        device(d, AXIS[0], ly, ls)
        device(d, AXIS[1], ry, rs)
    elif dev == "fade":
        (ly, ls), (ry, rs) = DEV[dev]
        dv = Image.new("L", m.size, 0)
        dd = ImageDraw.Draw(dv)
        device(dd, (px0 + gut) / 2, ly, ls)
        device(dd, (gut + px1) / 2, ry, rs)
        band = Image.new("L", (1, H * U))
        band.putdata([int(255 * (1 - 0.68 * max(math.exp(-((y / U - FADE_Y[0]) / 9.0) ** 2),
                                               0.0))) for y in range(H * U)])
        bandr = Image.new("L", (1, H * U))
        bandr.putdata([int(255 * (1 - 0.68 * math.exp(-((y / U - FADE_Y[1]) / 9.0) ** 2))) for y in range(H * U)])
        bl = band.resize(m.size)
        br = bandr.resize(m.size)
        side = Image.new("L", m.size, 0)
        ImageDraw.Draw(side).rectangle((0, 0, gut * U, H * U), fill=255)
        att = Image.composite(bl, br, side)
        m = ImageChops.lighter(m, ImageChops.multiply(dv, att))
    else:
        (ly, ls), (ry, rs) = DEV[dev]
        device(d, (px0 + gut) / 2, ly, ls)
        device(d, (gut + px1) / 2, ry, rs)
    m = m.filter(ImageFilter.GaussianBlur(0.5 * U)).resize((W * S, H * S), Image.LANCZOS)
    # ink takes unevenly on a real print
    rnd = random.Random(909)
    sw, sh = W // 24, H // 24
    n = Image.new("L", (sw, sh))
    n.putdata([rnd.randint(0, 255) for _ in range(sw * sh)])
    take = n.resize((W * S, H * S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(6 * S)).point(
        lambda v: int(185 + (v - 128) * 0.6))
    m = ImageChops.multiply(m, take)
    _cache[key] = m
    return m


def apply(paper, mask_crop, base, strength):
    if not strength:
        return paper
    a = {1: 0.3, 2: 0.55, 3: 0.85}[strength]
    ink = (int(base[0] * 0.78), int(base[1] * 0.66), int(base[2] * 0.5))
    paper.paste(Image.new("RGB", paper.size, ink), (0, 0), mask_crop.point(lambda v: int(v * a)))
    return paper
