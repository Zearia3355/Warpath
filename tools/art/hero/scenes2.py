"""The other 26 hero scenes (Classic, Dalaran, Forever), built from kit.py."""
import math
import numpy as np
from engrave import Plate, vgrad, hgrad, glow, noisy
from scenes import crenels, tower, arch_gate, flames, W, H
from kit import *

def P(seed, k=3.0): return Plate(W, H, k, seed)

def diremaul(seed=11, k=3.0):          # ruined elven city: broken colonnade, a great arch, trees
    p = P(seed, k); sky(p, 0.26, 0.04)
    hills(p, 270, 30, 0.35, seed)
    pine(p, 130, 300, 120); pine(p, 470, 300, 140); pine(p, 150, 300, 90)
    ar = p.mask(lambda d, k: (d.rectangle([220 * k, 150 * k, 380 * k, 330 * k], fill=255)))
    hole = arch_gate(p, 300, 96, 176, 330)
    arm = ar * (1 - hole)
    p.region(arm, noisy(hgrad(220, 0.15, 380, 0.6), 0.04), ang=90, sp=3.2, wav=0.1); p.outline(arm, 1.3)
    p.region(hole, vgrad(176, 0.1, 330, 0.3), ang=0, sp=3.4, wav=0.2, cross=0)
    br = p.poly([(220, 150), (250, 150), (262, 132), (280, 146), (300, 128), (316, 150), (380, 150), (380, 162), (220, 162)])
    p.region(br, 0.35, ang=90, sp=3); p.outline(br, 1.1)
    for x, h, b in ((170, 140, 0), (200, 120, 22), (400, 130, 0), (430, 96, 18)):
        column(p, x, 330, h, broken=b)
    # vines on the arch
    for x0 in (232, 360):
        pts = [(x0 + 6 * math.sin(y * 0.09), y) for y in range(160, 320, 6)]
        p.stroke(pts, 1.0)
        for x, y in pts[::3]: p.stroke([(x, y), (x + 6, y - 4)], 0.8)
    p.wash(arm * (p.Y > 150), "verdigris", 0.25)
    ground(p, 330, 0.4, wash="verdigris")
    st = p.poly([(250, 330), (350, 330), (380, 420), (220, 420)]); p.region(st, 0.12, ang=0, sp=2.6, cross=0); p.outline(st, 1)
    for y in range(338, 420, 9): p.stroke([(250 - (y - 330) * 0.33, y), (350 + (y - 330) * 0.33, y)], 0.5)
    return p

def deadmines(seed=12, k=3.0):         # the mine mouth in a hillside, a ship's mast in the cove behind
    p = P(seed, k); sky(p, 0.28, 0.05)
    sea = water(p, 250, 0.25, "slate")
    # ship
    hull = p.poly([(340, 250), (470, 250), (452, 272), (356, 272)]); p.region(hull, 0.55, ang=0, sp=2.8); p.outline(hull, 1)
    p.stroke([(405, 250), (405, 120)], 1.6); p.stroke([(380, 140), (430, 140)], 1.0)
    sail = p.poly([(382, 144), (428, 144), (432, 210), (378, 210)]); p.region(sail, 0.08, ang=90, sp=3, cross=0); p.outline(sail, 0.9)
    p.wash(sail, "rubric", 0.45)
    hill = rock(p, [(60, 420), (90, 250), (170, 190), (260, 170), (330, 220), (360, 300), (380, 420)], (0.25, 0.6), ang=60, wash="ochre")
    # timber frame
    for x in (200, 284): 
        m = p.rect(x, 268, x + 14, 380); p.region(m, hgrad(x, 0.2, x + 14, 0.6), ang=90, sp=2.6); p.outline(m, 1.1)
        for y in range(276, 380, 12): p.stroke([(x + 2, y), (x + 12, y + 4)], 0.4)
    lin = p.rect(190, 256, 308, 272); p.region(lin, 0.35, ang=0, sp=2.6); p.outline(lin, 1.1)
    mouth = p.rect(214, 272, 284, 380); p.region(mouth, 0.94, ang=90, sp=3); p.outline(mouth, 1.2)
    # cart rails
    for dx in (-12, 12): p.stroke([(249 + dx * 0.4, 380), (249 + dx * 3, 420)], 1.0)
    for y in range(386, 420, 8): p.stroke([(249 - 6 - (y - 380) * 0.5, y), (249 + 6 + (y - 380) * 0.5, y)], 0.8)
    lamp = p.ellipse(186, 286, 198, 300); p.region(lamp, 0.0, cross=0); p.outline(lamp, 0.8); p.wash(lamp, "ember", 0.8)
    p.stroke([(192, 272), (192, 286)], 0.6)
    ground(p, 380, 0.45)
    return p

def zulfarrak(seed=13, k=3.0):         # desert troll city: a step pyramid, palms, a hard sun
    p = P(seed, k); sky(p, 0.22, 0.02)
    sun(p, 410, 90, 24)
    dunes = hills(p, 300, 26, 0.3, seed, ang=-5)
    p.wash(dunes, "ochre", 0.35)
    m, top = pyramid(p, 300, 330, 260, steps=6)
    temple = p.rect(282, top - 26, 318, top); p.region(temple, 0.3, ang=90, sp=2.6); p.outline(temple, 1)
    door = arch_gate(p, 300, 12, top - 18, top); p.region(door, 0.95); p.outline(door, 0.8)
    palm(p, 150, 340, 110); palm(p, 450, 340, 96, -0.2)
    g = ground(p, 330, 0.3, ang=-4); p.wash(g, "ochre", 0.4)
    return p

def wailing(seed=14, k=3.0):           # cave of nightmares in an oasis: a fanged mouth, water
    p = P(seed, k); sky(p, 0.24, 0.05)
    hill = rock(p, [(40, 420), (80, 260), (160, 190), (300, 160), (440, 190), (520, 260), (560, 420)], (0.25, 0.68), ang=70, wash="verdigris")
    c = cave(p, 300, 330, 150, 120)
    for i, x in enumerate(range(236, 366, 18)):     # fangs hanging in the mouth
        h = 22 + 14 * (i % 2)
        f = p.poly([(x, 222 if abs(x - 300) < 50 else 240), (x + 12, 222 if abs(x - 300) < 50 else 240), (x + 6, 222 + h + (0 if abs(x - 300) < 50 else 18))])
        p.region(f, 0.08, cross=0); p.outline(f, 0.9)
    pool = water(p, 330, 0.25)
    for x in (110, 480): 
        for k in range(5): p.stroke([(x, 330), (x + 22 * math.cos(-2.6 + k * 0.5), 330 - 30 + 22 * math.sin(-2.6 + k * 0.5))], 1.0)
    return p

def shadowfang(seed=15, k=3.0):        # cursed keep on a crag under a crescent moon
    p = P(seed, k); sky(p, 0.42, 0.12)
    moon(p, 390, 80, 30)
    crag = rock(p, [(140, 420), (170, 330), (210, 300), (390, 300), (430, 340), (460, 420)], (0.4, 0.82), ang=65, wash="slate")
    wall(p, 200, 400, 236, 304, tone=0.42)
    spire(p, 214, 254, 130, 304, 54, tone=(0.3, 0.75), wash="rubric")
    spire(p, 350, 384, 170, 304, 44, tone=(0.3, 0.75), wash="rubric")
    g = arch_gate(p, 300, 30, 262, 304); p.region(g, 0.95); p.outline(g, 1.1)
    for x, y in ((236, 190), (368, 220), (300, 252)):
        w = arch_gate(p, x, 6, y, y + 12); p.region(w, 0.0, cross=0); p.outline(w, 0.6); p.wash(w, "ember", 0.8)
    for x in (130, 470): deadtree(p, x, 420, 90, 1 if x < 300 else -1)
    return p

def ragefire(seed=16, k=3.0):    # the fire under the city: a black cavern, a rock bridge over a lava lake, fire
    p = P(seed, k)
    cav = p.rect(0, 0, 600, 420)
    p.region(cav, noisy(add(vgrad(0, 0.85, 320, 0.45), glow(300, 330, 240, -0.55, 0)), 0.05), ang=70, sp=3.2, wav=0.5)
    for x, h in ((140, 110), (190, 70), (250, 50), (350, 60), (410, 90), (465, 120)):
        s_ = p.poly([(x - 16, 0), (x + 16, 0), (x + 3, h), (x - 2, h)]); p.region(s_, 0.92, ang=80, sp=2.8); p.outline(s_, 0.9)
    lake = p.poly([(0, 330), (600, 330), (600, 420), (0, 420)])
    p.region(lake, 0.04, ang=0, sp=3, wav=1.6, cross=0); p.outline(lake, 1)
    for y in range(340, 420, 12):
        p.stroke([(40 + 20 * math.sin(y), y), (120 + 20 * math.sin(y), y)], 0.7); p.stroke([(420 + 30 * math.cos(y), y), (520 + 30 * math.cos(y), y)], 0.7)
    fl = flames(p, [150, 190, 230, 270, 310, 350, 390, 430, 470], 334, 60, 150, seed); p.region(fl, 0.0, cross=0)
    br = p.poly([(60, 330), (110, 296), (200, 262), (300, 252), (400, 262), (490, 296), (540, 330), (510, 330), (470, 306), (390, 280),
                 (300, 272), (210, 280), (130, 306), (90, 330)])
    p.region(br, 0.95, ang=0, sp=2.6); p.outline(br, 1.4)
    for x0, x1 in ((0, 130), (470, 600)):
        cl = rock(p, [(x0, 420), (x0, 250 if x0 == 0 else 240), ((x0 + x1) / 2, 290), (x1, 330), (x1, 420)], (0.75, 0.95), ang=20)
    hot = np.clip(glow(300, 334, 260, 1, 0)(p), 0, 1)
    p.wash(np.maximum.reduce([fl, lake, hot * 0.5 * (p.Y < 334)]), "ember", 0.7)
    return p

def blackfathom(seed=17, k=3.0):       # the drowned temple: columns standing in dark water
    p = P(seed, k); sky(p, 0.36, 0.1)
    moon(p, 160, 80, 22, crescent=False)
    pd = p.poly([(200, 210), (400, 210), (420, 230), (180, 230)]); p.region(pd, 0.3, ang=0, sp=2.8); p.outline(pd, 1.1)
    tri = p.poly([(196, 210), (300, 168), (404, 210)]); p.region(tri, hgrad(196, 0.15, 404, 0.55), ang=0, sp=2.8); p.outline(tri, 1.1)
    for x in (208, 248, 288, 328, 368, 392): column(p, x, 330, 100, w=14, broken=0 if x not in (248, 368) else 14)
    for x, h, b in ((110, 120, 20), (490, 90, 16)): column(p, x, 330, h, w=16, broken=b)
    water(p, 300, 0.32)
    for x in (208, 288, 368):
        for k in range(4): p.stroke([(x - 14 + k * 2, 306 + k * 6), (x + 14 - k * 2, 306 + k * 6)], 0.6)
    return p

def stockade(seed=18, k=3.0):          # the city jail: a squat tower, a barred gate, a lantern
    p = P(seed, k); sky(p, 0.36, 0.1)
    wall(p, 60, 540, 250, 360, tone=0.4)
    tower(p, 220, 380, 130, 362, True, tone=(0.14, 0.55))
    g = arch_gate(p, 300, 70, 270, 362); p.region(g, 0.94, ang=90, sp=3); p.outline(g, 1.6)
    for x in range(272, 330, 9): p.stroke([(x, 280 if abs(x - 300) < 25 else 296), (x, 360)], 1.4)
    for y in (300, 330): p.stroke([(266, y), (334, y)], 1.2)
    for x in (250, 350):
        w = p.rect(x - 7, 170, x + 7, 196); p.region(w, 0.95); p.outline(w, 0.8)
        for xx in (x - 3, x + 3): p.stroke([(xx, 170), (xx, 196)], 0.8)
    lamp = p.ellipse(394, 270, 408, 288); p.region(lamp, 0.0, cross=0); p.outline(lamp, 0.8); p.wash(lamp, "ember", 0.8)
    p.stroke([(380, 266), (401, 266), (401, 270)], 1.0)
    ground(p, 362, 0.42, wash="slate")
    return p

def gnomeregan(seed=19, k=3.0):  # the fallen gnome city: a great brass cog door in a dark snowy peak
    p = P(seed, k); sky(p, 0.26, 0.04)
    mt = rock(p, [(0, 420), (60, 260), (150, 150), (240, 90), (300, 60), (380, 110), (470, 180), (560, 280), (600, 420)], (0.5, 0.86), ang=65)
    snow = p.poly([(200, 128), (240, 90), (300, 60), (380, 110), (420, 140), (380, 136), (350, 118), (320, 140), (290, 112), (260, 138), (230, 126)])
    p.region(snow, 0.0, cross=0); p.outline(snow, 0.9)
    face = p.ellipse(196, 176, 404, 384); p.region(face, 0.9, ang=0, sp=3); p.outline(face, 1.2)
    gear(p, 300, 280, 96, teeth=16, tone=(0.02, 0.32), wash="ochre")
    door = p.ellipse(258, 238, 342, 322)
    p.region(door, lambda q: 0.55 + 0.35 * np.clip((q.X - 258) / 84, 0, 1), ang=lambda q: np.degrees(np.arctan2(q.Y - 280, q.X - 300)), sp=2.6, cross=0)
    p.outline(door, 1.4)
    for a in range(0, 360, 60):
        t = math.radians(a); p.stroke([(300, 280), (300 + 42 * math.cos(t), 280 + 42 * math.sin(t))], 1.2)
    hub = p.ellipse(290, 270, 310, 290); p.region(hub, 0.05, cross=0); p.outline(hub, 1.0); p.wash(hub, "ochre", 0.6)
    for x0, y0 in ((150, 230), (450, 220)):
        pipe = p.rect(x0 - 9, y0, x0 + 9, 380); p.region(pipe, hgrad(x0 - 9, 0.05, x0 + 9, 0.45), ang=90, sp=2.6, cross=0); p.outline(pipe, 1.1)
        for y in range(y0 + 20, 380, 40): p.stroke([(x0 - 11, y), (x0 + 11, y)], 1.4)
        p.wash(pipe, "ochre", 0.35)
        smoke(p, x0, y0 - 14, n=5, dx=14 if x0 > 300 else -14, r0=10, tone=0.18)
    ground(p, 380, 0.3, wash="slate")
    return p

def kraul(seed=20, k=3.0):       # the thorn warrens: great thorned briars arching over a burrow
    p = P(seed, k); sky(p, 0.24, 0.04)
    dunes = hills(p, 300, 20, 0.3, seed); p.wash(dunes, "ochre", 0.3)
    mound = p.mask(lambda d, k_: d.pieslice([140 * k_, 250 * k_, 460 * k_, 450 * k_], 180, 360, fill=255))
    p.region(mound, noisy(hgrad(140, 0.2, 460, 0.6), 0.05), ang=lambda q: 90 + (q.X - 300) / 160 * 45, sp=3, wav=0.4)
    p.outline(mound, 1.2); p.wash(mound, "ochre", 0.3)
    c = cave(p, 300, 350, 76, 64)
    r = np.random.default_rng(seed)
    allv = np.zeros((p.H, p.W), np.float32)
    for x0, x1, h, w in ((90, 330, 230, 12), (270, 520, 250, 12), (150, 440, 200, 10), (60, 230, 150, 9), (380, 560, 160, 9), (200, 400, 290, 8)):
        cx, base = (x0 + x1) / 2, 352
        rx = (x1 - x0) / 2
        outer = p.mask(lambda d, k_: d.pieslice([(cx - rx) * k_, (base - h) * k_, (cx + rx) * k_, (base + h) * k_], 180, 360, fill=255))
        inner = p.mask(lambda d, k_: d.pieslice([(cx - rx + w) * k_, (base - h + w) * k_, (cx + rx - w) * k_, (base + h - w) * k_], 180, 360, fill=255))
        vine = outer * (1 - inner)
        p.region(vine, hgrad(x0, 0.45, x1, 0.9), ang=lambda q: np.degrees(np.arctan2(q.Y - base, q.X - cx)) + 90, sp=2.6, cross=0)
        p.outline(vine, 1.0); allv = np.maximum(allv, vine)
        for t in np.linspace(0.08, 0.92, 9):
            a = math.pi + t * math.pi
            x, y = cx + rx * math.cos(a), base + h * math.sin(a)
            nx, ny = math.cos(a), math.sin(a)
            th = p.poly([(x - 3 * ny, y + 3 * nx), (x + 3 * ny, y - 3 * nx), (x + 13 * nx + 4 * ny, y + 13 * ny - 4 * nx)])
            p.region(th, 0.9, cross=0); p.outline(th, 0.6)
    p.wash(allv, "verdigris", 0.3)
    ground(p, 352, 0.35, wash="ochre")
    return p

def scarlet(seed=21, k=3.0):           # the zealots' abbey: a cathedral front with a tall spire
    p = P(seed, k); sky(p, 0.3, 0.06)
    pine(p, 110, 360, 110); pine(p, 490, 360, 120)
    nave = p.poly([(200, 360), (200, 220), (300, 150), (400, 220), (400, 360)])
    p.region(nave, noisy(hgrad(200, 0.12, 400, 0.5), 0.04), ang=90, sp=3.2, wav=0.1); p.outline(nave, 1.3)
    spire(p, 282, 318, 110, 160, 90, tone=(0.2, 0.6), wash="rubric")
    rw = p.ellipse(282, 210, 318, 246); p.region(rw, 0.0, cross=0); p.outline(rw, 1.1); p.wash(rw, "rubric", 0.7)
    for a in range(0, 360, 45):
        t = math.radians(a); p.stroke([(300, 228), (300 + 17 * math.cos(t), 228 + 17 * math.sin(t))], 0.6)
    g = arch_gate(p, 300, 44, 290, 360); p.region(g, 0.94); p.outline(g, 1.4)
    for bx in (236, 364):
        b = p.poly([(bx - 12, 250), (bx + 12, 250), (bx + 12, 320), (bx, 310), (bx - 12, 320)]); p.region(b, 0.2, ang=95, sp=2.6, cross=0); p.outline(b, 1)
        p.wash(b, "rubric", 0.7)
    ground(p, 360, 0.38)
    return p

def downs(seed=22, k=3.0):             # the barrows: a mound with a bone-toothed door, frost, dead trees
    p = P(seed, k); sky(p, 0.34, 0.08)
    m = p.mask(lambda d, k: d.pieslice([110 * k, 200 * k, 490 * k, 480 * k], 180, 360, fill=255))
    p.region(m, noisy(hgrad(110, 0.25, 490, 0.66), 0.06), ang=lambda q: 90 + (q.X - 300) / 190 * 50, sp=3.2, wav=0.5); p.outline(m, 1.3)
    p.wash(m, "slate", 0.3)
    c = cave(p, 300, 340, 70, 76)
    for i in range(9):                                  # tusks round the door
        a = math.pi + (i + 0.5) * math.pi / 9
        x, y = 300 + 54 * math.cos(a), 310 + 54 * math.sin(a)
        t = p.poly([(x - 5, y), (x + 5, y), (x + 22 * math.cos(a), y + 22 * math.sin(a))]); p.region(t, 0.02, cross=0); p.outline(t, 0.9)
    for x in (130, 470): deadtree(p, x, 340, 110, 1 if x < 300 else -1)
    ground(p, 340, 0.3, wash="slate")
    return p

def uldaman(seed=23, k=3.0):           # the buried vault: a titan disc door cut in the cliff
    p = P(seed, k); sky(p, 0.24, 0.04)
    cl = rock(p, [(0, 420), (0, 120), (120, 90), (480, 90), (600, 120), (600, 420)], (0.3, 0.6), ang=0, wash="ochre")
    fr = p.rect(190, 130, 410, 360); p.region(fr, hgrad(190, 0.12, 410, 0.48), ang=90, sp=3, wav=0.05); p.outline(fr, 1.4)
    for x in (200, 400):
        for y in range(140, 360, 20): p.stroke([(x - 6, y), (x + 6, y)], 0.7)
    disc = p.ellipse(220, 156, 380, 316); p.region(disc, hgrad(220, 0.1, 380, 0.5), ang=lambda q: np.degrees(np.arctan2(q.Y - 236, q.X - 300)) + 90, sp=2.8, cross=0)
    p.outline(disc, 1.4)
    for r in (56, 30):
        p.outline(p.ellipse(300 - r, 236 - r, 300 + r, 236 + r), 1.0)
    for a in range(0, 360, 30):
        t = math.radians(a); p.stroke([(300 + 58 * math.cos(t), 236 + 58 * math.sin(t)), (300 + 76 * math.cos(t), 236 + 76 * math.sin(t))], 0.8)
    p.wash(disc, "slate", 0.3)
    ground(p, 360, 0.4)
    st = p.poly([(230, 360), (370, 360), (400, 420), (200, 420)]); p.region(st, 0.12, ang=0, sp=2.6, cross=0); p.outline(st, 1)
    for y in range(368, 420, 9): p.stroke([(230 - (y - 360) * 0.5, y), (370 + (y - 360) * 0.5, y)], 0.5)
    return p

def maraudon(seed=24, k=3.0):          # the crystal caves: crystals in a cavern, a waterfall
    p = P(seed, k)
    cav = p.rect(0, 0, 600, 420); p.region(cav, noisy(vgrad(0, 0.78, 300, 0.5), 0.06), ang=70, sp=3.4, wav=0.6)
    arch = arch_gate(p, 300, 340, 50, 420)
    p.region(arch, noisy(vgrad(50, 0.3, 300, 0.08), 0.05), ang=0, sp=3.4, wav=0.3, cross=0); p.outline(arch, 1.6)
    fall = p.rect(250, 90, 290, 340); p.region(fall, 0.06, ang=90, sp=2.4, wav=1.6, cross=0); p.outline(fall, 0.8)
    p.wash(fall, "verdigris", 0.35)
    for x, h, w, l in ((180, 150, 44, -10), (215, 100, 30, 8), (360, 180, 50, 12), (405, 120, 34, -8), (330, 90, 26, 0), (140, 80, 26, 6)):
        crystal(p, x, 350, h, w, l)
    pool = water(p, 340, 0.3)
    return p

def sunken(seed=25, k=3.0):            # the sunken temple: a stepped temple half under a swamp lake
    p = P(seed, k); sky(p, 0.32, 0.08)
    for x, h in ((80, 140), (520, 160)): palm(p, x, 300, h, 0.1 if x < 300 else -0.12)
    m, top = pyramid(p, 300, 330, 300, steps=6, wash="verdigris")
    temple = p.rect(278, top - 34, 322, top); p.region(temple, 0.3, ang=90, sp=2.6); p.outline(temple, 1)
    door = arch_gate(p, 300, 14, top - 24, top); p.region(door, 0.95); p.outline(door, 0.8)
    water(p, 270, 0.36)
    for x in range(120, 500, 46): p.stroke([(x, 270), (x + 22, 270)], 1.0)
    return p

def lbrs(seed=26, k=3.0):              # the dragon spire: a black tower on the mountain's peak, fire
    p = P(seed, k); sky(p, 0.3, 0.06)
    mt = rock(p, [(40, 420), (130, 330), (200, 260), (250, 210), (350, 210), (400, 260), (470, 330), (560, 420)], (0.3, 0.8), ang=65, wash="slate")
    sp_ = p.poly([(266, 212), (268, 80), (300, 30), (332, 80), (334, 212)]); p.region(sp_, hgrad(266, 0.3, 334, 0.82), ang=90, sp=2.8); p.outline(sp_, 1.2)
    for y in (100, 140, 180):
        p.stroke([(270, y), (330, y)], 0.8)
        w = arch_gate(p, 300, 6, y + 8, y + 22); p.region(w, 0.0, cross=0); p.outline(w, 0.6); p.wash(w, "ember", 0.8)
    for s in (-1, 1):
        sp2 = p.poly([(300 + s * 44, 230), (300 + s * 46, 130), (300 + s * 58, 100), (300 + s * 70, 130), (300 + s * 72, 230)])
        p.region(sp2, 0.6, ang=90, sp=2.8); p.outline(sp2, 1.0)
    fl = flames(p, [180, 210, 400, 430], 300, 30, 60, seed); p.region(fl, 0.0, cross=0); p.wash(fl, "ember", 0.6)
    smoke(p, 300, 26, n=6, dx=26, dy=-4, r0=12, tone=0.3)
    return p

def dalaran(seed=27, k=3.0):           # the city of mages: violet-roofed towers and domes
    p = P(seed, k); sky(p, 0.3, 0.06)
    for i in range(9):
        a = math.radians(200 + i * 18); p.stroke([(300 + 150 * math.cos(a), 300 + 150 * math.sin(a)), (300 + 200 * math.cos(a), 300 + 200 * math.sin(a))], 0.5)
    wall(p, 90, 510, 290, 360, tone=0.35)
    for x0, x1, top, cone in ((150, 180, 200, 60), (420, 450, 210, 56), (236, 262, 150, 80), (340, 366, 160, 76)):
        spire(p, x0, x1, top, 300, cone, tone=(0.15, 0.55), wash="slate")
    dome(p, 300, 230, 52, wash="slate")
    body = p.rect(244, 230, 356, 300); p.region(body, hgrad(244, 0.12, 356, 0.5), ang=90, sp=3); p.outline(body, 1.1)
    for x in range(256, 350, 18):
        w = arch_gate(p, x, 8, 246, 270); p.region(w, 0.0, cross=0); p.outline(w, 0.6); p.wash(w, "ochre", 0.6)
    g = arch_gate(p, 300, 36, 316, 360); p.region(g, 0.94); p.outline(g, 1.2)
    ground(p, 360, 0.36)
    return p

def forever(seed=28, k=3.0):           # any deep of the Forever lands: a stair down to a gate, two braziers
    p = P(seed, k); sky(p, 0.3, 0.06)
    hill = rock(p, [(40, 420), (90, 240), (200, 170), (400, 170), (510, 240), (560, 420)], (0.25, 0.65), ang=70)
    fr = p.poly([(220, 330), (220, 210), (300, 170), (380, 210), (380, 330)]); p.region(fr, hgrad(220, 0.15, 380, 0.5), ang=90, sp=3); p.outline(fr, 1.3)
    g = arch_gate(p, 300, 70, 230, 330); p.region(g, 0.95); p.outline(g, 1.4)
    for x in (190, 410):
        b = p.poly([(x - 14, 300), (x + 14, 300), (x + 6, 330), (x - 6, 330)]); p.region(b, 0.4, ang=0, sp=2.6); p.outline(b, 1)
        fl = flames(p, [x - 6, x + 6], 300, 22, 34, x); p.region(fl, 0.0, cross=0); p.wash(fl, "ember", 0.7)
    ground(p, 330, 0.4)
    st = p.poly([(250, 330), (350, 330), (390, 420), (210, 420)]); p.region(st, 0.12, ang=0, sp=2.6, cross=0); p.outline(st, 1)
    for y in range(338, 420, 9): p.stroke([(250 - (y - 330) * 0.44, y), (350 + (y - 330) * 0.44, y)], 0.5)
    return p

def thanes(seed=29, k=3.0):            # the hall of the dwarf lords: great doors in the rock, hammers carved over
    p = P(seed, k); sky(p, 0.28, 0.06)
    mt = rock(p, [(0, 420), (0, 160), (120, 110), (240, 60), (360, 70), (480, 120), (600, 170), (600, 420)], (0.25, 0.6), ang=65)
    fr = p.poly([(200, 360), (200, 190), (220, 170), (380, 170), (400, 190), (400, 360)]); p.region(fr, hgrad(200, 0.1, 400, 0.45), ang=90, sp=3); p.outline(fr, 1.4)
    for x0 in (226, 304):
        d = p.rect(x0, 210, x0 + 70, 360); p.region(d, hgrad(x0, 0.4, x0 + 70, 0.7), ang=90, sp=2.6); p.outline(d, 1.2)
        for y in (240, 290, 330): p.stroke([(x0 + 4, y), (x0 + 66, y)], 1.0)
        ring = p.ellipse(x0 + (60 if x0 < 300 else 4), 276, x0 + (68 if x0 < 300 else 12), 290); p.outline(ring, 0.9)
    for s in (-1, 1):   # crossed hammers over the door
        a = s * 0.55
        h = [(-3, -40), (3, -40), (3, 30), (-3, 30)]; head = [(-14, -52), (14, -52), (14, -38), (-14, -38)]
        for part in (h, head):
            pts = [(300 + x * math.cos(a) - y * math.sin(a), 186 + x * math.sin(a) + y * math.cos(a)) for x, y in part]
            m = p.poly(pts); p.region(m, 0.3, ang=0, sp=2.4); p.outline(m, 0.9); p.wash(m, "ochre", 0.6)
    ground(p, 360, 0.4)
    return p

def lordaeron(seed=30, k=3.0):         # the ruined capital: broken walls and a shattered throne-hall arch
    p = P(seed, k); sky(p, 0.36, 0.1)
    smoke(p, 360, 120, n=6, dx=22, dy=-12, r0=14, tone=0.28)
    wall(p, 60, 220, 250, 350, tone=0.42); wall(p, 380, 540, 260, 350, tone=0.42)
    br = p.poly([(220, 350), (220, 170), (250, 140), (270, 160), (280, 130), (300, 120), (320, 150), (330, 136), (360, 160), (380, 180), (380, 350)])
    hole = arch_gate(p, 300, 90, 180, 350)
    m = br * (1 - hole)
    p.region(m, noisy(hgrad(220, 0.15, 380, 0.6), 0.05), ang=90, sp=3, wav=0.1); p.outline(m, 1.3)
    p.region(hole, vgrad(180, 0.12, 350, 0.35), ang=0, sp=3.4, wav=0.2, cross=0)
    for x, y in ((160, 350), (420, 350), (270, 350)):
        rb = p.poly([(x - 22, y), (x - 10, y - 14), (x + 8, y - 10), (x + 22, y)]); p.region(rb, 0.4); p.outline(rb, 0.9)
    for bx in (140, 460):
        b = p.poly([(bx - 10, 270), (bx + 10, 270), (bx + 10, 320), (bx + 2, 310), (bx - 4, 324), (bx - 10, 314)]); p.region(b, 0.2, ang=95, sp=2.6, cross=0); p.outline(b, 1)
        p.wash(b, "slate", 0.5)
    ground(p, 350, 0.42)
    return p

def excavation(seed=31, k=3.0):        # the dig site: a pit cut into the earth, scaffold and a crane
    p = P(seed, k); sky(p, 0.26, 0.05)
    hills(p, 250, 26, 0.32, seed)
    g = ground(p, 270, 0.36, ang=-6, wash="ochre")
    pit = p.poly([(130, 270), (470, 270), (420, 380), (180, 380)]); p.region(pit, noisy(vgrad(270, 0.4, 380, 0.75), 0.05), ang=0, sp=3, wav=0.6); p.outline(pit, 1.3)
    for y in (300, 330, 356): p.stroke([(130 + (y - 270) * 0.46, y), (470 - (y - 270) * 0.46, y)], 0.8)
    ruin = arch_gate(p, 300, 70, 292, 380); p.region(ruin, 0.12, ang=90, sp=2.8, cross=0); p.outline(ruin, 1.3)
    inner = arch_gate(p, 300, 40, 312, 380); p.region(inner, 0.94); p.outline(inner, 1.0)
    for x in (380, 440):
        p.stroke([(x, 270), (x, 160)], 1.6)
    for y in (180, 220, 260): p.stroke([(380, y), (440, y)], 1.0)
    p.stroke([(380, 220), (440, 180)], 0.8)
    p.stroke([(410, 160), (300, 150), (300, 290)], 1.2)
    box = p.rect(292, 260, 308, 276); p.region(box, 0.4); p.outline(box, 0.9); p.wash(box, "ochre", 0.5)
    for x in (190, 230):
        t = p.poly([(x - 20, 270), (x, 238), (x + 20, 270)]); p.region(t, 0.08, ang=60, sp=2.6, cross=0); p.outline(t, 1); p.wash(t, "ochre", 0.4)
    return p

def kroldok(seed=32, k=3.0):           # the ogre stronghold: a log palisade, a crude gate, skull poles
    p = P(seed, k); sky(p, 0.3, 0.06)
    hills(p, 260, 30, 0.34, seed)
    pal = np.zeros((p.H, p.W), np.float32)
    for x in range(70, 530, 20):
        h = 220 + 14 * ((x // 20) % 3)
        m = p.poly([(x, 360), (x, h + 12), (x + 9, h), (x + 18, h + 12), (x + 18, 360)])
        p.region(m, hgrad(x, 0.2, x + 18, 0.6), ang=90, sp=2.6, wav=0.2); p.outline(m, 0.9); pal = np.maximum(pal, m)
    p.wash(pal, "ochre", 0.3)
    for x0, x1, top in ((200, 236, 160), (364, 400, 160)):
        t = p.poly([(x0, 360), (x0, top), (x1, top), (x1, 360)]); p.region(t, hgrad(x0, 0.2, x1, 0.6), ang=90, sp=2.6); p.outline(t, 1.1)
        r = p.poly([(x0 - 8, top), ((x0 + x1) / 2, top - 30), (x1 + 8, top)]); p.region(r, 0.5, ang=30, sp=2.6); p.outline(r, 1.0)
    g = p.rect(246, 260, 354, 360); p.region(g, 0.92, ang=90, sp=3); p.outline(g, 1.4)
    for x in range(250, 354, 14): p.stroke([(x, 262), (x, 360)], 1.2)
    p.stroke([(246, 290), (354, 330)], 1.6)
    for bx in (218, 382):
        b = p.poly([(bx - 12, 180), (bx + 12, 180), (bx + 12, 230), (bx, 220), (bx - 12, 230)]); p.region(b, 0.2, ang=95, sp=2.6, cross=0); p.outline(b, 1)
        p.wash(b, "ember", 0.6)
    ground(p, 360, 0.42)
    return p

def alcaz(seed=33, k=3.0):             # the island prison: a fortress on a rock in the sea, a beacon
    p = P(seed, k); sky(p, 0.34, 0.08)
    sea = water(p, 300, 0.32, "slate")
    isle = rock(p, [(130, 320), (170, 270), (430, 270), (470, 320)], (0.4, 0.8), ang=20)
    wall(p, 180, 420, 200, 280, tone=0.38)
    tower(p, 270, 330, 110, 280, True, tone=(0.15, 0.55))
    b = p.ellipse(290, 96, 310, 112); p.region(b, 0.0, cross=0); p.outline(b, 0.8); p.wash(b, "ember", 0.8)
    for a in (-0.3, 0, 0.3):
        p.stroke([(300 + 16 * math.cos(math.pi + a), 104 + 16 * math.sin(a)), (300 + 60 * math.cos(math.pi + a), 104 + 60 * math.sin(a))], 0.5)
        p.stroke([(300 + 16 * math.cos(a), 104 + 16 * math.sin(a)), (300 + 60 * math.cos(a), 104 + 60 * math.sin(a))], 0.5)
    for x in range(196, 410, 24):
        w = p.rect(x, 230, x + 6, 248); p.region(w, 0.95); p.outline(w, 0.5)
    return p

def blackmaw(seed=34, k=3.0):          # the furbolg hold: a cave in a wooded hill, carved totems
    p = P(seed, k); sky(p, 0.28, 0.05)
    for x, h in ((80, 150), (130, 120), (470, 160), (520, 130)): pine(p, x, 330, h)
    hill = rock(p, [(140, 420), (170, 240), (240, 180), (360, 180), (430, 240), (460, 420)], (0.25, 0.65), ang=70, wash="verdigris")
    c = cave(p, 300, 330, 100, 96)
    for x in (226, 374):
        t = p.rect(x - 9, 220, x + 9, 330); p.region(t, hgrad(x - 9, 0.15, x + 9, 0.55), ang=90, sp=2.6); p.outline(t, 1.1)
        for y in (236, 270, 304):
            p.stroke([(x - 9, y), (x + 9, y)], 0.8)
            e = p.ellipse(x - 4, y + 6, x + 4, y + 12); p.region(e, 0.9); p.outline(e, 0.5)
        wing = p.poly([(x - 22, 226), (x + 22, 226), (x + 9, 236), (x - 9, 236)]); p.region(wing, 0.3); p.outline(wing, 0.9)
        p.wash(t, "rubric", 0.35)
    ground(p, 330, 0.4, wash="verdigris")
    return p

def shaper(seed=35, k=3.0):      # the terrace of giants: a vast stepped terrace in the jungle, obelisks, a smoking peak
    p = P(seed, k); sky(p, 0.26, 0.04)
    vol = rock(p, [(170, 230), (270, 70), (330, 70), (430, 230)], (0.45, 0.85), ang=65)
    smoke(p, 300, 56, n=7, dx=22, dy=-6, r0=12, tone=0.3)
    m, top = pyramid(p, 300, 350, 400, steps=5, top_w=150, tone=(0.08, 0.6), wash="ochre")
    for x in (246, 354):
        ob = p.poly([(x - 10, top), (x - 7, top - 70), (x, top - 82), (x + 7, top - 70), (x + 10, top)])
        p.region(ob, hgrad(x - 10, 0.1, x + 10, 0.65), ang=90, sp=2.4); p.outline(ob, 1.1)
        for y in range(int(top) - 60, int(top), 14): p.stroke([(x - 4, y), (x + 4, y)], 0.6)
    for x, h, s_ in ((80, 170, 0.1), (130, 120, 0.15), (520, 160, -0.1), (470, 110, -0.15)): palm(p, x, 360, h, s_)
    for x in range(40, 600, 46):          # ferns at the foot
        for a in (-2.4, -1.9, -1.2, -0.7):
            p.stroke([(x + 28 * s2 * math.cos(a), 360 + 22 * s2 * math.sin(a) + 8 * s2 * s2) for s2 in np.linspace(0, 1, 8)], 1.0)
    ground(p, 360, 0.42, wash="verdigris")
    return p

def drowned(seed=36, k=3.0):           # the drowned troll city: troll towers rising from the sea, waves
    p = P(seed, k); sky(p, 0.34, 0.08)
    m, top = pyramid(p, 300, 320, 240, steps=5, wash="verdigris")
    for x in (170, 430):
        t = p.poly([(x - 18, 320), (x - 12, 200), (x, 180), (x + 12, 200), (x + 18, 320)]); p.region(t, hgrad(x - 18, 0.15, x + 18, 0.6), ang=90, sp=2.8); p.outline(t, 1.1)
        mask = p.ellipse(x - 10, 214, x + 10, 236); p.region(mask, 0.5); p.outline(mask, 0.8)
    water(p, 280, 0.36)
    for i in range(6):
        x = 90 + i * 80
        p.stroke([(x + 30 * s, 300 - 10 * math.sin(s * math.pi)) for s in np.linspace(0, 1, 10)], 1.0)
    return p

SCENES2 = {k: v for k, v in globals().items() if k in (
    "diremaul deadmines zulfarrak wailing shadowfang ragefire blackfathom stockade gnomeregan kraul scarlet downs "
    "uldaman maraudon sunken lbrs dalaran forever thanes lordaeron excavation kroldok alcaz blackmaw shaper drowned").split()}

def shaper_colossus(seed=35, k=3.0):   # variant: a stone colossus stands on the terrace
    p = P(seed, k); sky(p, 0.26, 0.04)
    vol = rock(p, [(330, 230), (420, 80), (460, 80), (560, 230)], (0.45, 0.85), ang=65)
    smoke(p, 440, 66, n=6, dx=20, dy=-6, r0=11, tone=0.3)
    # the colossus: blocky stone body, lit from the left, weathered with cracks
    parts = [
        [(258, 124), (270, 114), (330, 114), (342, 124), (336, 152), (264, 152)],          # shoulders
        [(266, 150), (334, 150), (324, 206), (318, 232), (282, 232), (276, 206)],          # chest, waist
        [(280, 230), (299, 230), (297, 266), (299, 302), (272, 302), (277, 266)],          # left leg, knee
        [(301, 230), (320, 230), (323, 266), (328, 302), (301, 302), (303, 266)],          # right leg
        [(244, 126), (262, 122), (264, 170), (258, 208), (244, 206), (240, 168)],          # left arm
        [(338, 122), (356, 126), (360, 168), (356, 206), (342, 208), (336, 170)],          # right arm
        [(240, 204), (262, 204), (263, 222), (241, 224)],                                  # fists
        [(338, 204), (360, 204), (359, 224), (337, 222)],
    ]
    head = p.ellipse(284, 78, 316, 118)
    body = head.copy()
    for pts in parts:
        m = p.poly(pts); body = np.maximum(body, m)
    p.region(body, noisy(hgrad(240, 0.08, 360, 0.72), 0.06), ang=lambda q: 90 + (q.X - 300) * 0.15, sp=2.6, wav=0.25)
    p.outline(body, 1.2)
    for pts in parts[2:4]: p.stroke([(pts[1][0] - 9, 266), (pts[1][0] + 1, 266)], 0.6)
    crown = p.poly([(282, 84), (318, 84), (316, 92), (284, 92)]); p.region(crown, 0.3, ang=0, sp=2.2); p.outline(crown, 0.9)
    p.wash(crown, "ochre", 0.5)
    # face and detail: brow band, eye slits, belt, a crack
    for ex in (294, 306): p.stroke([(ex - 3, 100), (ex + 3, 100)], 1.3)
    p.stroke([(300, 102), (299, 108)], 0.7)
    p.stroke([(276, 200), (324, 200)], 1.0)
    p.stroke([(318, 150), (310, 172), (316, 190)], 0.7)
    for x in (248, 352): p.stroke([(x - 4, 224), (x + 4, 224)], 1.0)
    glowe = p.ellipse(290, 97, 310, 103); p.wash(glowe, "verdigris", 0.8)
    p.wash(body, "slate", 0.22)
    m, top = pyramid(p, 300, 360, 420, steps=3, top_w=200, tone=(0.08, 0.6), wash="ochre")
    for x, h, s_ in ((70, 170, 0.1), (120, 120, 0.15), (530, 160, -0.1), (480, 110, -0.15)): palm(p, x, 360, h, s_)
    for x in range(40, 600, 46):
        for a in (-2.4, -1.9, -1.2, -0.7):
            p.stroke([(x + 28 * s2 * math.cos(a), 360 + 22 * s2 * math.sin(a) + 8 * s2 * s2) for s2 in np.linspace(0, 1, 8)], 1.0)
    ground(p, 360, 0.42, wash="verdigris")
    return p

SCENES2["shaper_colossus"] = shaper_colossus
SCENES2["shaper"] = shaper_colossus   # Joe 06:49Z: "colussus better"
