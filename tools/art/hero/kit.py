"""Scene kit for the hero roundels: reusable engraved pieces (units, 600 x 420 box,
roundel shows x 90..510). Painter's order: call back to front."""
import math
import numpy as np
from engrave import Plate, vgrad, hgrad, glow, add, noisy
from scenes import crenels, tower, arch_gate, flames

def sky(p, top=0.3, low=0.05, horizon=300, sp=4):
    p.region(p.rect(0, 0, 600, 420), vgrad(0, top, horizon, low), ang=0, sp=sp, wav=0.2, cross=0)

def moon(p, cx, cy, r, crescent=True):
    m = p.ellipse(cx - r, cy - r, cx + r, cy + r)
    if crescent:
        m = m * (1 - p.ellipse(cx - r * 0.45, cy - r * 1.05, cx + r * 1.55, cy + r * 0.95))
    p.region(m, 0.0, cross=0); p.outline(m, 1.0); p.wash(m, "ochre", 0.5)

def sun(p, cx, cy, r):
    m = p.ellipse(cx - r, cy - r, cx + r, cy + r)
    p.region(m, 0.0, cross=0); p.outline(m, 1.2); p.wash(m, "ember", 0.5)
    for a in range(0, 360, 20):
        t = math.radians(a)
        p.stroke([(cx + (r + 6) * math.cos(t), cy + (r + 6) * math.sin(t)), (cx + (r + 16) * math.cos(t), cy + (r + 16) * math.sin(t))], 0.8)

def hills(p, y, amp, tone, seed=0, sp=3.4, ang=8, n=7):
    r = np.random.default_rng(seed)
    pts = [(0, 420), (0, y)]
    for i in range(n + 1):
        pts.append((600 * i / n, y - amp * r.random()))
    pts += [(600, y), (600, 420)]
    m = p.poly(pts)
    p.region(m, noisy(tone, 0.04), ang=ang, sp=sp, wav=0.3, cross=0); p.outline(m, 0.9)
    return m

def ground(p, y, tone=0.4, ang=0, sp=3.4, wash=None):
    m = p.rect(0, y, 600, 420)
    p.region(m, noisy(vgrad(y, tone * 0.6, 420, tone), 0.05), ang=ang, sp=sp, wav=0.6, cross=0)
    p.stroke([(0, y), (600, y)], 1.0)
    if wash: p.wash(m, wash, 0.3)
    return m

def water(p, y, tone=0.3, wash="verdigris"):
    m = p.rect(0, y, 600, 420)
    p.region(m, noisy(vgrad(y, tone * 0.5, 420, tone), 0.1), ang=0, sp=3.4, wav=1.3, cross=0)
    p.stroke([(0, y), (600, y)], 0.9)
    p.wash(m, wash, 0.42)
    return m

def rock(p, pts, lit=(0.25, 0.7), ang=70, x0=None, x1=None, wash=None, sp=3.4):
    m = p.poly(pts)
    xs = [x for x, _ in pts]
    x0 = min(xs) if x0 is None else x0; x1 = max(xs) if x1 is None else x1
    p.region(m, noisy(hgrad(x0, lit[0], x1, lit[1]), 0.06), ang=ang, sp=sp, wav=0.3); p.outline(m, 1.2)
    if wash: p.wash(m, wash, 0.28)
    return m

def cave(p, cx, base, w, h, tone=0.92, glowcol=None):
    m = arch_gate(p, cx, w, base - h, base)
    p.region(m, tone, ang=90, sp=3); p.outline(m, 1.6)
    if glowcol:
        g = np.clip(glow(cx, base, w * 0.9, 1, 0)(p), 0, 1) * m
        p.wash(g, glowcol, 0.7)
    return m

def wall(p, x0, x1, top, base, tone=0.35, cren=True, ang=90, stones=10):
    pts = (crenels(x0, x1, top, 9)[1:-1] + [(x1, top + 9), (x1, base), (x0, base)]) if cren else [(x0, top), (x1, top), (x1, base), (x0, base)]
    m = p.poly(pts)
    p.region(m, noisy(hgrad(x0, tone * 0.7, x1, tone * 1.2), 0.04), ang=ang, sp=3.4, wav=0.1); p.outline(m, 1.1)
    if stones:
        y = top + 18
        while y < base - 3:
            p.stroke([(x0 + 1, y), (x1 - 1, y)], 0.4); y += stones
    return m

def spire(p, x0, x1, top, base, cone, tone=(0.2, 0.62), wash=None):
    m = p.poly([(x0, base), (x0, top), (x1, top), (x1, base)])
    p.region(m, hgrad(x0, tone[0], x1, tone[1]), ang=90, sp=3.2, wav=0.1); p.outline(m, 1.1)
    c = p.poly([(x0 - 4, top), ((x0 + x1) / 2, top - cone), (x1 + 4, top)])
    p.region(c, hgrad(x0, tone[0] + 0.15, x1, tone[1] + 0.2), ang=60, sp=3); p.outline(c, 1.1)
    if wash: p.wash(c, wash, 0.55)
    for y in range(int(top) + 12, int(base) - 10, 26):
        wm = arch_gate(p, (x0 + x1) / 2, 5, y, y + 11); p.region(wm, 0.95); p.outline(wm, 0.6)
    return m

def dome(p, cx, base, r, tone=(0.15, 0.6), wash=None):
    m = p.mask(lambda d, k: d.pieslice([(cx - r) * k, (base - r) * k, (cx + r) * k, (base + r) * k], 180, 360, fill=255))
    p.region(m, hgrad(cx - r, tone[0], cx + r, tone[1]), ang=lambda q: 90 + (q.X - cx) / r * 35, sp=3, wav=0.1); p.outline(m, 1.2)
    for a in (-0.5, 0, 0.5):
        p.stroke([(cx + r * 0.98 * math.sin(a) * math.cos(t), base - r * math.sin(t)) for t in np.linspace(0, math.pi / 2, 12)], 0.5)
    if wash: p.wash(m, wash, 0.45)
    p.stroke([(cx, base - r), (cx, base - r - 16)], 1.2)
    return m

def pyramid(p, cx, base, w, steps=5, top_w=None, tone=(0.15, 0.6), wash="ochre"):
    top_w = top_w or w * 0.25
    sh = 0
    allm = np.zeros((p.H, p.W), np.float32)
    hstep = (w - top_w) / 2 / steps
    for i in range(steps):
        x0, x1 = cx - w / 2 + i * hstep, cx + w / 2 - i * hstep
        y1 = base - i * 20; y0 = y1 - 20
        m = p.rect(x0, y0, x1, y1)
        allm = np.maximum(allm, m)
        p.region(m, hgrad(x0, tone[0], x1, tone[1]), ang=0, sp=3.2, wav=0.1, cross=0); p.outline(m, 1.0)
    # stairs up the face
    st = p.poly([(cx - 18, base), (cx + 18, base), (cx + 12, base - steps * 20), (cx - 12, base - steps * 20)])
    p.region(st, 0.12, ang=0, sp=2.4, cross=0); p.outline(st, 1.0)
    for y in range(int(base - steps * 20), int(base), 5): p.stroke([(cx - 16, y), (cx + 16, y)], 0.4)
    if wash: p.wash(allm, wash, 0.35)
    return allm, base - steps * 20

def palm(p, x, base, h, lean=0.15):
    trunk = [(x + lean * h * (i / 10) ** 1.5, base - h * i / 10) for i in range(11)]
    p.stroke(trunk, 2.2)
    for i in range(2, 10, 2): p.stroke([(trunk[i][0] - 3, trunk[i][1]), (trunk[i][0] + 3, trunk[i][1] - 2)], 0.6)
    tx, ty = trunk[-1]
    for a in (-2.6, -2.0, -1.3, -0.6, 0.0, 0.6):
        pts = [(tx + 34 * s * math.cos(a), ty + 34 * s * math.sin(a) + 18 * s * s) for s in np.linspace(0, 1, 10)]
        p.stroke(pts, 1.6)
        for s in np.linspace(0.2, 0.95, 6):
            bx, by = tx + 34 * s * math.cos(a), ty + 34 * s * math.sin(a) + 18 * s * s
            p.stroke([(bx, by), (bx + 4, by + 7)], 0.6)

def pine(p, x, base, h, tone=0.7):
    pts = [(x, base - h)]
    for i in range(1, 6):
        y = base - h + h * i / 6
        pts += [(x + h * 0.2 * i / 5 + 4, y), (x + h * 0.08 * i / 5, y - 4)]
    pts += [(x + 3, base - 8), (x + 3, base), (x - 3, base), (x - 3, base - 8)]
    for i in range(5, 0, -1):
        y = base - h + h * i / 6
        pts += [(x - h * 0.08 * i / 5, y - 4), (x - h * 0.2 * i / 5 - 4, y)]
    m = p.poly(pts); p.region(m, tone, ang=75, sp=2.8, cross=0); p.outline(m, 0.8)
    return m

def deadtree(p, x, base, h, s=1):
    p.stroke([(x, base), (x + s * 2, base - h * 0.6), (x - s * 6, base - h)], 1.4)
    p.stroke([(x + s * 2, base - h * 0.6), (x + s * 14, base - h * 0.78), (x + s * 18, base - h * 0.9)], 1.0)
    p.stroke([(x + s * 1, base - h * 0.35), (x - s * 10, base - h * 0.45)], 0.9)

def crystal(p, x, base, h, w, lean=0, tone=0.2, wash="verdigris"):
    m = p.poly([(x - w / 2, base), (x - w / 2 + lean * 0.6, base - h * 0.8), (x + lean, base - h), (x + w / 2 + lean * 0.6, base - h * 0.8), (x + w / 2, base)])
    p.region(m, hgrad(x - w / 2, tone, x + w / 2, tone + 0.4), ang=80, sp=2.8, cross=0); p.outline(m, 1.0)
    p.stroke([(x, base), (x + lean, base - h)], 0.6)
    p.wash(m, wash, 0.55)
    return m

def column(p, x, base, h, w=16, broken=0, tone=(0.1, 0.55)):
    top = base - h
    pts = [(x - w / 2, base), (x - w / 2, top + 6)]
    if broken:
        pts += [(x - w / 4, top), (x, top + broken), (x + w / 4, top + 3)]
    else:
        pts += [(x - w / 2 - 4, top + 6), (x - w / 2 - 4, top), (x + w / 2 + 4, top), (x + w / 2 + 4, top + 6)]
    pts += [(x + w / 2, top + 6), (x + w / 2, base)]
    m = p.poly(pts)
    p.region(m, hgrad(x - w / 2, tone[0], x + w / 2, tone[1]), ang=90, sp=2.8, wav=0.05, cross=0); p.outline(m, 1.0)
    for dx in (-w / 4, w / 4): p.stroke([(x + dx, top + 8), (x + dx, base - 2)], 0.4)
    return m

def gear(p, cx, cy, r, teeth=12, tone=(0.15, 0.6), wash="ochre"):
    pts = []
    for i in range(teeth * 4):
        a = 2 * math.pi * i / (teeth * 4)
        rr = r if (i % 4) in (0, 1) else r * 0.84
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    m = p.poly(pts) * (1 - p.ellipse(cx - r * 0.42, cy - r * 0.42, cx + r * 0.42, cy + r * 0.42))
    p.region(m, hgrad(cx - r, tone[0], cx + r, tone[1]), ang=45, sp=3, cross=0); p.outline(m, 1.2)
    if wash: p.wash(m, wash, 0.4)
    return m

def smoke(p, cx, cy, n=7, dx=24, dy=-14, r0=14, tone=0.3):
    m = np.zeros((p.H, p.W), np.float32)
    for i in range(n):
        x, y, r = cx + i * dx, cy + i * dy, r0 + i * 3.5
        m = np.maximum(m, p.ellipse(x - r, y - r * 0.6, x + r, y + r * 0.6))
    p.region(m, noisy(tone, 0.05), ang=-12, sp=3.4, wav=0.9, cross=0); p.outline(m, 0.7)
    return m

def thorns(p, cx, base, w, h, tone=0.45, wash="ochre"):
    """A domed tangle of thorny briar."""
    m = p.mask(lambda d, k: d.pieslice([(cx - w / 2) * k, (base - h) * k, (cx + w / 2) * k, (base + h) * k], 180, 360, fill=255))
    p.region(m, noisy(hgrad(cx - w / 2, tone * 0.6, cx + w / 2, tone * 1.4), 0.08), ang=30, sp=3.2, wav=1.2)
    p.outline(m, 1.2)
    r = np.random.default_rng(int(cx))
    for i in range(16):
        a = math.pi + r.uniform(0.1, math.pi - 0.1)
        rr = r.uniform(0.5, 1.0)
        x, y = cx + w / 2 * rr * math.cos(a), base + h * rr * math.sin(a)
        L = r.uniform(18, 34)
        b = a + r.uniform(-0.8, 0.8)
        p.stroke([(x, y), (x + L * math.cos(b), y + L * math.sin(b))], 1.3)
        for s in (0.35, 0.7):
            tx, ty = x + L * s * math.cos(b), y + L * s * math.sin(b)
            p.stroke([(tx, ty), (tx + 6 * math.cos(b + 1.2), ty + 6 * math.sin(b + 1.2))], 0.8)
    if wash: p.wash(m, wash, 0.35)
    return m
