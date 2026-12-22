"""Dungeon hero plates (stylist, 2026-12-17; Joe picked B + side banners).
Writes Art/book/hero-frame.tga (shared: laurel medallion frame, banner, ribbon,
arch) and Art/book/hero-scenes-N.tga (one engraved roundel per dungeon, 192 px
cells, 5 x 2 per 1024 x 512 sheet), and the still-*.tga tailpieces (stills.py). All drawn 1:1 at game size. MIT.
usage: gen_hero.py TREE_ROOT [--sheet out.png]"""
import math, sys, os
import numpy as np
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from engrave import Plate, WASH, INK, vgrad
import scenes
scenes._more()
from stills import stills

SS = 4
INKA = INK + (255,)
CELL, R = 192, 88               # scene cell, roundel radius (1:1)
ORDER = scenes.ORDER            # art keys in atlas order

def lozenge(d, cx, cy, r, fill=INKA):
    d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=fill)

def leaf(d, cx, cy, ang, L, wd, fill, line, lw):
    ca, sa = math.cos(ang), math.sin(ang)
    pts = []
    for i in range(13):
        s = i / 12; r = math.sin(math.pi * s) * wd / 2
        pts.append((cx + ca * L * s - sa * r, cy + sa * L * s + ca * r))
    for i in range(12, -1, -1):
        s = i / 12; r = math.sin(math.pi * s) * wd / 2
        pts.append((cx + ca * L * s + sa * r, cy + sa * L * s - ca * r))
    d.polygon(pts, fill=fill)
    d.line(pts + [pts[0]], fill=line, width=lw)
    d.line([(cx, cy), (cx + ca * L * 0.85, cy + sa * L * 0.85)], fill=line, width=max(1, lw * 2 // 3))

def frame():
    """256 x 256: the double ring and laurel wreath round a roundel of radius R, centre (128, 128)."""
    N = 256; S = SS
    c = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0)); d = ImageDraw.Draw(c)
    cx = cy = N / 2
    for rr, wd in ((R + 1, 1.8), (R + 5, 0.8)):
        d.ellipse([(cx - rr) * S, (cy - rr) * S, (cx + rr) * S, (cy + rr) * S], outline=INKA, width=int(wd * S))
    g = WASH["verdigris"] + (150,)
    rr = R + 13
    d.ellipse([(cx - rr) * S, (cy - rr) * S, (cx + rr) * S, (cy + rr) * S], outline=INK + (200,), width=int(0.9 * S))
    for side in (-1, 1):
        n = 22
        for i in range(n):
            t = i / (n - 1)
            th = math.pi / 2 + side * (0.42 + t * 2.5)
            px, py = cx + rr * math.cos(th), cy + rr * math.sin(th)
            tang = th + side * math.pi / 2
            L = 16 * (1 - 0.4 * t)
            for o in (-0.62, 0.62):
                sg = 1 if o > 0 else -1
                ox, oy = px + 2 * math.cos(th) * sg, py + 2 * math.sin(th) * sg
                leaf(d, ox * S, oy * S, tang + o * side, L * S, 6.2 * S * (1 - 0.3 * t), g, INKA, int(0.8 * S))
            if i % 5 == 2:
                bx, by = px + 9 * math.cos(th), py + 9 * math.sin(th)
                d.ellipse([(bx - 2.2) * S, (by - 2.2) * S, (bx + 2.2) * S, (by + 2.2) * S], fill=WASH["rubric"] + (230,), outline=INKA)
    ty = cy - R - 14
    lozenge(d, cx * S, ty * S, 6 * S); lozenge(d, cx * S, ty * S, 3 * S, fill=WASH["rubric"] + (255,))
    return c.resize((N, N), Image.LANCZOS)

RIB_W, RIB_H = 208, 28          # ribbon cell; the band itself is RIB_BAND wide, tails beyond it
RIB_BAND = 168
def ribbon():
    S = SS; W, H = RIB_W, RIB_H
    c = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0)); d = ImageDraw.Draw(c)
    cx, by = W / 2, 1
    for s in (-1, 1):
        xe = cx + s * RIB_BAND / 2
        d.polygon([((xe - s * 6) * S, (by + 5) * S), ((xe + s * 20) * S, (by + 5) * S), ((xe + s * 13) * S, (by + 15) * S),
                   ((xe + s * 20) * S, (by + 25) * S), ((xe - s * 6) * S, (by + 25) * S)], fill=(120, 32, 22, 225), outline=INKA, width=int(0.9 * S))
    d.rectangle([(cx - RIB_BAND / 2) * S, by * S, (cx + RIB_BAND / 2) * S, (by + 21) * S], fill=WASH["rubric"] + (215,), outline=INKA, width=int(1.1 * S))
    # a fine inner rule along the band
    d.line([((cx - RIB_BAND / 2 + 4) * S, (by + 3) * S), ((cx + RIB_BAND / 2 - 4) * S, (by + 3) * S)], fill=(230, 190, 150, 110), width=int(0.6 * S))
    return c.resize((W, H), Image.LANCZOS)

BAN_W, BAN_H = 92, 194          # banner (left; the right is the same art mirrored)
def banner(seed=6):
    bw = BAN_W - 8; bh = BAN_H - 8
    p = Plate(BAN_W, BAN_H, k=4.0, seed=seed, spmul=1.0)
    x0, x1, top, bot, notch = 4, 4 + bw, 10, 4 + bh, 26
    pts = [(x0, top)]
    n = 30
    for i in range(n + 1):
        pts.append((x1 + 1.5 * math.sin(i * 0.5), top + (bot - top) * i / n))
    pts += [((x0 + x1) / 2, bot - notch)]
    for i in range(n, -1, -1):
        pts.append((x0 + 1.5 * math.sin(i * 0.5 + 1), top + (bot - top) * i / n))
    m = p.poly(pts)
    edge = lambda q: np.clip(1 - np.minimum(q.X - x0, x1 - q.X) / 9, 0, 1)
    tail = lambda q: np.clip((q.Y - (bot - notch - 2)) / 14, 0, 1)
    fold = lambda q: 0.42 * np.maximum(edge(q), tail(q) * (0.4 + 0.6 * (0.5 + 0.5 * np.sin((q.X - x0) / bw * math.pi * 2))))
    p.region(m, fold, ang=90, sp=2.6, wav=0.4, cross=0)
    p.outline(m, 1.0)
    for off in (4, bw - 4):
        p.stroke([(x0 + off, top + 8), (x0 + off, bot - notch - 6 + abs(off - bw / 2) * notch / bw * 1.6)], 0.7)
    sl = p.rect(x0 - 1, top - 6, x1 + 1, top + 6)
    p.region(sl, vgrad(top - 6, 0.15, top + 6, 0.55), ang=0, sp=2.4, cross=0)
    p.outline(sl, 1.0)
    return p.render(out=(BAN_W, BAN_H))

ARCH_W, ARCH_H = 404, 40        # Joe 06:51Z: the medallion's top half IS the arch; arms spring from its sides
ARM_Y, ARM_IN = 14, 70         # arm line (local y) and where it meets the wreath (local x from centre, each side)
BAN_X = (47, 357)               # banner centres, local x; local x 202 = CX
def arch():
    """Two gilt arms springing from the wreath, each ending in a finial with a cord-hung banner below."""
    S = SS; W, H = ARCH_W, ARCH_H
    c = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0)); d = ImageDraw.Draw(c)
    gilt = WASH["gilt"] + (255,)
    for side in (-1, 1):
        bx = BAN_X[0] if side < 0 else BAN_X[1]
        x_in = 202 + side * ARM_IN
        for e in (-42, 42):
            d.line([(bx * S, (ARM_Y + 7) * S), ((bx + e) * S, 30 * S)], fill=INK + (220,), width=int(0.9 * S))
        d.ellipse([(bx - 3.6) * S, (ARM_Y + 3.4) * S, (bx + 3.6) * S, (ARM_Y + 10.6) * S], outline=INKA, width=int(1.1 * S))
        P = [(bx * S, ARM_Y * S), (x_in * S, ARM_Y * S)]
        d.line(P, fill=INKA, width=int(7.4 * S)); d.line(P, fill=gilt, width=int(4.6 * S))
        d.line([(bx * S, (ARM_Y - 1) * S), (x_in * S, (ARM_Y - 1) * S)], fill=(236, 206, 140, 200), width=int(0.8 * S))
        # a scrolled bracket where the arm meets the wreath
        bx2 = 202 + side * 106
        d.ellipse([(bx2 - 6) * S, (ARM_Y - 6) * S, (bx2 + 6) * S, (ARM_Y + 6) * S], fill=gilt, outline=INKA, width=int(1.2 * S))
        d.ellipse([(bx2 - 2) * S, (ARM_Y - 2) * S, (bx2 + 2) * S, (ARM_Y + 2) * S], fill=WASH["rubric"] + (255,))
        lozenge(d, bx * S, ARM_Y * S, 7 * S); lozenge(d, bx * S, ARM_Y * S, 4.6 * S, fill=gilt); lozenge(d, bx * S, ARM_Y * S, 2.2 * S, fill=WASH["rubric"] + (255,))
    return c.resize((W, H), Image.LANCZOS)

# hero-frame.tga layout (px): frame 0,0 256x256 | banner 256,0 92x234 | ribbon 0,256 208x28 | arch 0,288 404x40
LAYOUT = {"frame": (0, 0, 256, 256), "banner": (256, 0, BAN_W, BAN_H), "ribbon": (0, 256, RIB_W, RIB_H), "arch": (0, 288, ARCH_W, ARCH_H)}

def roundel(key):
    p = scenes.SCENES[key](k=3.0)
    im = p.render()
    cx, cy, side = scenes.CROP.get(key, (300, 210, 420))     # units; the roundel's square
    k = p.k
    x0, y0 = int((cx - side / 2) * k), int(min(420 - side, max(0, cy - side / 2)) * k)
    im = im.crop((x0, y0, x0 + int(side * k), y0 + int(side * k))).resize((2 * R, 2 * R), Image.LANCZOS)
    mk = Image.new("L", (2 * R * SS, 2 * R * SS), 0)
    ImageDraw.Draw(mk).ellipse([0, 0, 2 * R * SS - 1, 2 * R * SS - 1], fill=255)
    mk = mk.resize((2 * R, 2 * R), Image.LANCZOS)
    a = np.asarray(im).copy()
    a[..., 3] = (a[..., 3].astype(np.float32) * np.asarray(mk, np.float32) / 255).astype(np.uint8)
    cell = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    cell.alpha_composite(Image.fromarray(a), ((CELL - 2 * R) // 2, (CELL - 2 * R) // 2))
    return cell

def save_tga(im, path):
    im.save(path, compression="tga_rle")

def main():
    root = sys.argv[1]
    book = os.path.join(root, "Art", "book")
    fr = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    fr.alpha_composite(frame(), (0, 0)); fr.alpha_composite(banner(), (256, 0))
    fr.alpha_composite(ribbon(), (0, 256)); fr.alpha_composite(arch(), (0, 288))
    save_tga(fr, os.path.join(book, "hero-frame.tga"))
    keys = [k for k in ORDER if k in scenes.SCENES]
    for sheet in range(4):
        sh = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
        for i in range(10):
            j = sheet * 10 + i
            if j < len(keys):
                sh.alpha_composite(roundel(keys[j]), ((i % 5) * CELL, (i // 5) * CELL))
        save_tga(sh, os.path.join(book, "hero-scenes-%d.tga" % (sheet + 1)))
    stills(book)
    print("keys", keys)

if __name__ == "__main__":
    main()
