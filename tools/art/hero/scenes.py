"""Hero scenes, engraved. Each scene fills a 600 x 420 unit box (y down);
frames crop it. Stratholme, Blackrock Depths, Scholomance."""
import math, numpy as np
from engrave import Plate, vgrad, hgrad, glow, add, noisy

W, H = 600, 420

def crenels(x0, x1, y, h=12, n=None):
    n = n or max(3, int((x1 - x0) / 16))
    step = (x1 - x0) / (2 * n - 1)
    pts = [(x0, y + h)]
    for i in range(n):
        a, b = x0 + 2 * i * step, x0 + (2 * i + 1) * step
        pts += [(a, y + h), (a, y), (b, y), (b, y + h)]
    pts += [(x1, y + h)]
    return pts

def tower(p, x0, x1, top, base, lit_left=True, cone=None, tone=(0.22, 0.6)):
    body = [(x0, top + 12)] + crenels(x0 - 4, x1 + 4, top, 12)[1:-1] + [(x1, top + 12), (x1, base), (x0, base)]
    m = p.poly(body)
    t0, t1 = tone
    p.region(m, noisy(hgrad(x0, t0 if lit_left else t1, x1, t1 if lit_left else t0), 0.05), ang=90, sp=4.2, wav=0.15)
    p.outline(m, 1.3)
    # stone courses with staggered joints
    y, row = top + 22, 0
    while y < base - 4:
        p.stroke([(x0 + 1, y), (x1 - 1, y)], 0.55)
        off = 9 if row % 2 else 0
        x = x0 + off + 6
        while x < x1 - 4:
            p.stroke([(x, y), (x, y + 11)], 0.5)
            x += 18
        y += 11; row += 1
    if cone:
        cm = p.poly([(x0 - 6, top + 2), ((x0 + x1) / 2, top - cone), (x1 + 6, top + 2)])
        p.region(cm, hgrad(x0, 0.3, x1, 0.75), ang=60, sp=5)
        p.outline(cm, 1.3)
    return m

def arch_gate(p, cx, w, top, base):
    r = w / 2
    m = p.mask(lambda d, k: (d.rectangle([(cx - r) * k, (top + r) * k, (cx + r) * k, base * k], fill=255),
                             d.pieslice([(cx - r) * k, top * k, (cx + r) * k, (top + 2 * r) * k], 180, 360, fill=255)))
    return m

def flames(p, xs, ybase, hmin, hmax, seed=0):
    r = np.random.default_rng(seed)
    allm = np.zeros((p.H, p.W), np.float32)
    for x in xs:
        h = r.uniform(hmin, hmax); w = h * r.uniform(0.28, 0.4)
        lean = r.uniform(-0.25, 0.25) * h
        pts = []
        for i in range(25):
            s = i / 24
            yy = ybase - h * s
            ww = w * (1 - s) ** 0.8 * (0.75 + 0.25 * math.sin(s * 9 + x))
            pts.append((x - ww / 2 + lean * s ** 1.6, yy))
        for i in range(24, -1, -1):
            s = i / 24
            yy = ybase - h * s
            ww = w * (1 - s) ** 0.8 * (0.75 + 0.25 * math.sin(s * 9 + x))
            pts.append((x + ww / 2 + lean * s ** 1.6, yy))
        m = p.poly(pts)
        allm = np.maximum(allm, m)
        p.stroke(pts + [pts[0]], 0.8)
        # tongue lines inside
        for j, f in enumerate((-0.22, 0.0, 0.22)):
            p.stroke([(x + f * w, ybase - 2), (x + f * w * 0.6 + lean * 0.3, ybase - h * (0.35 + 0.15 * (j == 1))),
                      (x + lean * 0.5, ybase - h * (0.5 + 0.2 * (j == 1)))], 0.5)
    return allm


def stratholme(seed=1, k=3.0):
    p = Plate(W, H, k, seed)
    # sky: fine burin lines, dark aloft, burnt away to bare paper by the fire
    sky = p.rect(0, 0, W, H)
    p.region(sky, add(vgrad(0, 0.24, 250, 0.03), glow(300, 250, 300, -0.3, 0)), ang=0, sp=4, wav=0.2, cross=0)
    # smoke: billows leaning off to the right, light and open
    smoke = np.zeros((p.H, p.W), np.float32)
    for i in range(9):
        cx = 250 + i * 34 + 12 * math.sin(i * 1.3)
        cy = 150 - i * 17
        rr = 26 + i * 5
        smoke = np.maximum(smoke, p.ellipse(cx - rr, cy - rr * 0.55, cx + rr, cy + rr * 0.55))
    p.region(smoke, noisy(vgrad(0, 0.42, 160, 0.18), 0.06), ang=-12, sp=3.6, wav=0.9, cross=0)
    p.outline(smoke, 0.7)
    # the burning: a wall of fire behind the city, bare paper hand-tinted
    fire = flames(p, list(range(30, 590, 22)), 250, 60, 150, seed)
    p.region(fire, 0.0, cross=0)
    glowm = np.clip(glow(300, 240, 330, 1, 0)(p), 0, 1) * (p.Y < 262)
    p.wash(np.maximum(fire, glowm * 0.7), "ember", 0.6)
    # far city: roofs and spires in hard silhouette against the fire
    far = [(0, 300), (0, 232)]
    x = 0
    rr = np.random.default_rng(seed + 4)
    while x < 600:
        w_ = rr.uniform(14, 26)
        if rr.random() < 0.3:
            far += [(x, 222 - rr.uniform(0, 14)), (x + w_ / 2, 150 - rr.uniform(0, 36)), (x + w_, 222 - rr.uniform(0, 14))]
        else:
            hgt = 226 + rr.uniform(-12, 18)
            far += [(x, hgt), (x + w_ / 2, hgt - 16), (x + w_, hgt)]
        x += w_
    far += [(600, 232), (600, 300)]
    fm = p.poly(far)
    p.region(fm, noisy(0.78, 0.04), ang=90, sp=3.4, wav=0.1)
    p.outline(fm, 0.9)
    # the gatehouse between two towers
    gh = p.poly([(250, 192), (350, 192), (350, 360), (250, 360)])
    p.region(gh, noisy(hgrad(250, 0.18, 350, 0.34), 0.04), ang=90, sp=3.6, wav=0.1)
    p.outline(gh, 1.2)
    cm = p.poly(crenels(248, 352, 180, 12))
    p.region(cm, 0.22, ang=90, sp=3.6, wav=0.1); p.outline(cm, 1.1)
    y = 202
    while y < 300:
        p.stroke([(251, y), (349, y)], 0.45); y += 10
    tower(p, 168, 252, 118, 362, True, cone=74, tone=(0.12, 0.5))
    tower(p, 348, 432, 118, 362, False, cone=74, tone=(0.2, 0.64))
    g = arch_gate(p, 300, 60, 270, 362)
    p.region(g, 0.94, ang=90, sp=3)
    p.outline(g, 1.6)
    p.wash(g * glow(300, 362, 70, 1, 0)(p).clip(0, 1), "ember", 0.5)
    for x in range(276, 326, 8):
        p.stroke([(x, 276 if abs(x - 300) < 20 else 290), (x, 360)], 1.1)
    for y in range(292, 360, 10):
        p.stroke([(272, y), (328, y)], 0.9)
    for i in range(9):
        a = math.pi + i * math.pi / 8
        p.stroke([(300 + 30 * math.cos(a), 300 + 30 * math.sin(a)), (300 + 41 * math.cos(a), 300 + 41 * math.sin(a))], 0.8)
    for (wx, wy) in [(198, 170), (222, 170), (378, 170), (402, 170)]:
        wm = arch_gate(p, wx, 8, wy, wy + 18)
        p.region(wm, 0.0, cross=0); p.outline(wm, 0.9); p.wash(wm, "ember", 0.8)
    for bx in (210, 390):
        b = p.poly([(bx - 14, 204), (bx + 14, 204), (bx + 14, 276), (bx + 6, 264), (bx, 282), (bx - 7, 262), (bx - 14, 276)])
        p.region(b, 0.22, ang=95, sp=3.2, cross=0)
        p.outline(b, 1.0)
        p.wash(b, "rubric", 0.65)
        p.stroke([(bx - 17, 204), (bx + 17, 204)], 1.3)
        # a plague sigil on the banner: a ring and three drops
        p.ld.ellipse([(bx - 6) * k, 220 * k, (bx + 6) * k, 232 * k], outline=255, width=int(0.9 * k))
    for x0, x1 in ((0, 170), (430, 600)):
        wm = p.poly(crenels(x0, x1, 250, 9)[1:-1] + [(x1, 259), (x1, 362), (x0, 362)])
        p.region(wm, noisy(hgrad(0, 0.3, 600, 0.42), 0.04), ang=90, sp=3.6, wav=0.1)
        p.outline(wm, 1.0)
        y = 270
        while y < 360: p.stroke([(x0, y), (x1, y)], 0.4); y += 10
    ground = p.rect(0, 362, W, H)
    p.region(ground, noisy(vgrad(362, 0.25, 420, 0.5), 0.05), ang=0, sp=3.4, wav=0.6, cross=0)
    cw = p.poly([(266, 362), (334, 362), (384, 420), (216, 420)])
    p.region(cw, vgrad(362, 0.08, 420, 0.22), ang=90, sp=3.4, wav=0.1, cross=0)
    p.outline(cw, 1.1)
    for i in range(1, 6):
        y = 362 + i * 11
        s = (y - 362) / 58
        p.stroke([(266 - 50 * s, y), (334 + 50 * s, y)], 0.55)
    p.wash(p.rect(0, 366, W, H) * (1 - cw), "slate", 0.32)
    p.stroke([(0, 362), (W, 362)], 1.0)
    return p


def brd(seed=2, k=3.0):
    p = Plate(W, H, k, seed)
    sky = p.rect(0, 0, W, H)
    p.region(sky, add(vgrad(0, 0.3, 300, 0.05), glow(300, 60, 140, -0.25, 0)), ang=0, sp=4, wav=0.2, cross=0)
    # smoke from the crown, drifting left
    smoke = np.zeros((p.H, p.W), np.float32)
    for i in range(9):
        cx, cy, rr = 290 - i * 30, 40 - i * 3 + (i % 2) * 6, 18 + i * 4
        smoke = np.maximum(smoke, p.ellipse(cx - rr, cy - rr * 0.5, cx + rr, cy + rr * 0.5))
    p.region(smoke, noisy(0.3, 0.06), ang=-10, sp=3.4, wav=0.9, cross=0)
    p.outline(smoke, 0.7)
    # far peaks
    fp = p.poly([(0, 250), (70, 200), (120, 228), (170, 190), (210, 230), (390, 230), (440, 180), (500, 220), (560, 196), (600, 222), (600, 330), (0, 330)])
    p.region(fp, 0.32, ang=0, sp=3.4, wav=0.3, cross=0); p.outline(fp, 0.8)
    # the mountain: lit from the fire on its face, ridged
    mt = [(30, 400), (90, 340), (140, 300), (176, 250), (206, 200), (230, 140), (252, 90), (268, 62), (282, 76), (296, 50),
          (312, 70), (328, 58), (348, 104), (372, 150), (398, 196), (430, 240), (470, 290), (520, 340), (570, 400)]
    m = p.poly(mt)
    angf = lambda q: np.where(q.X < 300, 62, 118) + 0 * q.X
    p.region(m, noisy(add(hgrad(170, 0.28, 450, 0.78), glow(300, 300, 120, -0.3, 0)), 0.06), ang=angf, sp=3.4, wav=0.25)
    p.outline(m, 1.4)
    for pts in ([(268, 62), (258, 140), (236, 220), (200, 300), (170, 360)], [(296, 50), (300, 130), (290, 200)],
                [(328, 58), (352, 150), (396, 236), (452, 320), (490, 390)], [(230, 140), (196, 240), (150, 330)],
                [(372, 150), (384, 240), (420, 330)]):
        p.stroke(pts, 1.0)
    # the crown burning
    fl = flames(p, [270, 286, 302, 318], 78, 40, 70, seed)
    p.region(fl, 0.0, cross=0)
    # lava: a glowing river down the face into a pool
    lava = p.poly([(296, 70), (306, 120), (298, 170), (314, 220), (304, 262), (316, 290), (284, 290), (290, 262), (282, 220),
                   (294, 170), (286, 120)])
    p.region(lava, 0.0, cross=0); p.outline(lava, 0.9)
    for y in range(90, 290, 14): p.stroke([(296 + 6 * math.sin(y * 0.07), y), (300 + 6 * math.sin(y * 0.07 + 1), y + 8)], 0.5)
    # the great gate of the dark iron dwarves: square-cut, deep lintel, pillars
    door = p.rect(256, 318, 344, 392)
    p.region(door, 0.0, cross=0)
    p.outline(door, 1.8)
    for x in range(262, 344, 12): p.stroke([(x, 320), (x, 392)], 1.2)
    for x0 in (228, 346):
        pl = p.rect(x0, 300, x0 + 26, 394)
        p.region(pl, hgrad(x0, 0.15, x0 + 26, 0.6), ang=90, sp=3.2, wav=0.1)
        p.outline(pl, 1.3)
        for y in range(308, 394, 12): p.stroke([(x0, y), (x0 + 26, y)], 0.55)
        cap = p.rect(x0 - 4, 294, x0 + 30, 302); p.region(cap, 0.35, ang=0, sp=3); p.outline(cap, 1.0)
    lint = p.poly([(216, 290), (384, 290), (394, 306), (206, 306)])
    lint = p.poly([(212, 278), (388, 278), (380, 300), (220, 300)])
    p.region(lint, 0.3, ang=0, sp=3.2); p.outline(lint, 1.4)
    for x in range(228, 376, 12): p.stroke([(x, 281), (x + 6, 297)], 0.55)
    anv = p.poly([(280, 262), (320, 262), (313, 268), (306, 268), (311, 278), (289, 278), (294, 268), (287, 268)])
    p.region(anv, 0.55, ang=0, sp=2.6); p.outline(anv, 1.0)
    # pool of fire at the foot
    pool = p.poly([(150, 400), (220, 392), (380, 392), (460, 400), (380, 410), (220, 410)])
    p.region(pool, 0.0, cross=0); p.outline(pool, 0.9)
    ground = p.rect(0, 392, W, H) * (1 - pool)
    p.region(ground, noisy(0.55, 0.06), ang=-8, sp=3.4, wav=0.5, cross=0)
    hot = np.clip(glow(300, 370, 140, 1, 0)(p), 0, 1)
    p.wash(np.maximum.reduce([fl, lava, door, pool, hot * m * 0.6]), "ember", 0.65)
    p.wash(m * (p.X > 330) * (1 - hot), "slate", 0.3)
    p.wash(fp, "slate", 0.22)
    return p


def scholomance(seed=3, k=3.0):
    p = Plate(W, H, k, seed)
    sky = p.rect(0, 0, W, H)
    p.region(sky, vgrad(0, 0.3, 260, 0.06), ang=0, sp=4, wav=0.2, cross=0)
    moon = p.ellipse(420, 40, 486, 106)
    p.region(moon, 0.0)
    p.outline(moon, 1.2)
    p.wash(moon, "ochre", 0.55)
    # clouds across the moon
    cl = p.poly([(380, 92), (430, 80), (470, 86), (520, 78), (560, 90), (520, 100), (460, 98), (410, 104)])
    p.region(cl, 0.45, ang=-8, sp=4.5, wav=1.4); p.outline(cl, 0.8)
    # far shore hills
    hill = p.poly([(0, 270), (80, 240), (160, 252), (240, 236), (330, 250), (420, 238), (520, 256), (600, 244), (600, 290), (0, 290)])
    p.region(hill, 0.5, ang=10, sp=5); p.outline(hill, 0.9)
    # the castle on the isle: keep, towers with spires
    parts = []
    def tw(x0, x1, top, base, cone):
        mm = p.poly([(x0, base), (x0, top), (x1, top), (x1, base)])
        p.region(mm, hgrad(x0, 0.25, x1, 0.7), ang=90, sp=4.5); p.outline(mm, 1.1)
        c = p.poly([(x0 - 4, top), ((x0 + x1) / 2, top - cone), (x1 + 4, top)])
        p.region(c, hgrad(x0, 0.4, x1, 0.85), ang=60, sp=4); p.outline(c, 1.1)
        for y in range(int(top) + 14, int(base), 22):
            wm = arch_gate(p, (x0 + x1) / 2, 6, y, y + 12)
            p.region(wm, 0.95, cross=1); p.outline(wm, 0.7)
    keep = p.poly([(232, 300)] + crenels(228, 372, 196, 10)[1:-1] + [(372, 300)])
    p.region(keep, hgrad(232, 0.2, 372, 0.62), ang=90, sp=5); p.outline(keep, 1.3)
    for y in range(218, 300, 10): p.stroke([(233, y), (371, y)], 0.45)
    hall = arch_gate(p, 300, 34, 244, 300)
    p.region(hall, 0.92); p.outline(hall, 1.3)
    tw(206, 236, 150, 300, 60)
    tw(364, 394, 132, 300, 74)
    tw(284, 316, 120, 198, 66)
    tw(176, 196, 214, 300, 36)
    tw(404, 424, 200, 300, 42)
    # rose window over the hall
    rw = p.ellipse(290, 214, 310, 234); p.region(rw, 0.1); p.outline(rw, 1)
    p.wash(rw, "rubric", 0.6)
    for a in range(0, 360, 45):
        p.stroke([(300, 224), (300 + 10 * math.cos(math.radians(a)), 224 + 10 * math.sin(math.radians(a)))], 0.6)
    isle = p.poly([(130, 300), (170, 288), (440, 288), (476, 300), (440, 312), (160, 312)])
    p.region(isle, 0.62, ang=-12, sp=4.5); p.outline(isle, 1.1)
    # dead trees on the isle
    for tx, s in ((150, 1), (456, -1)):
        p.stroke([(tx, 298), (tx + s * 2, 260), (tx - s * 6, 240)], 1.4)
        p.stroke([(tx + s * 2, 262), (tx + s * 14, 246), (tx + s * 18, 236)], 1.0)
        p.stroke([(tx + s * 1, 276), (tx - s * 10, 268)], 0.9)
    # the lake: water lines with the reflection broken up
    lake = p.rect(0, 312, W, H)
    p.region(lake, noisy(vgrad(312, 0.12, 420, 0.38), 0.1), ang=0, sp=3.4, wav=1.2, cross=0)
    refl = p.poly([(232, 312), (372, 312), (360, 380), (244, 380)])
    p.region(refl, noisy(0.5, 0.15), ang=0, sp=3.4, wav=1.6, cross=0)
    p.wash(lake, "verdigris", 0.45)
    p.wash(p.ellipse(440, 330, 470, 380), "ochre", 0.25)
    # a boat
    bt = p.poly([(90, 372), (150, 372), (140, 382), (100, 382)])
    p.region(bt, 0.7); p.outline(bt, 1.1)
    p.stroke([(118, 372), (118, 340)], 1.0)
    p.stroke([(108, 368), (136, 358)], 0.9)
    return p

SCENES = {"stratholme": stratholme, "brd": brd, "scholomance": scholomance}
def _more():
    from scenes2 import SCENES2
    from scenes3 import RAIDS
    SCENES.update(SCENES2); SCENES.update(RAIDS)

# atlas order (never reorder: Lua indexes cells by this list); FOCUS shifts the square crop (units)
ORDER = ["scholomance", "stratholme", "brd", "diremaul", "deadmines", "zulfarrak", "wailing", "shadowfang", "ragefire", "blackfathom",
         "stockade", "gnomeregan", "kraul", "scarlet", "downs", "uldaman", "maraudon", "sunken", "lbrs",
         "dalaran", "forever", "thanes", "lordaeron", "excavation", "kroldok", "alcaz", "blackmaw", "shaper", "drowned",
         "hyjal", "barrow", "onyxia", "core", "blackwing", "zulgurub", "ruins", "temple", "naxxramas"]     # the raids (scenes3.py)
FOCUS = {}
# per-scene square crop (centre x, centre y, side) in units, so the subject fills the roundel
CROP = {"stockade": (300, 262, 316), "blackfathom": (300, 250, 330), "sunken": (300, 250, 320), "drowned": (300, 250, 330),
        "excavation": (300, 262, 320), "kraul": (300, 270, 330), "zulfarrak": (300, 240, 340), "downs": (300, 262, 330),
        "diremaul": (300, 250, 350), "scarlet": (300, 236, 360), "dalaran": (300, 236, 350), "forever": (300, 262, 330),
        "kroldok": (300, 262, 330), "alcaz": (300, 210, 350), "blackmaw": (300, 262, 340), "shaper": (300, 236, 380),
        "lordaeron": (300, 250, 340), "wailing": (300, 262, 330), "shadowfang": (300, 236, 380), "deadmines": (300, 270, 340),
        "thanes": (300, 262, 330), "uldaman": (300, 250, 330), "lbrs": (300, 220, 400), "stratholme": (300, 240, 380),
        "brd": (300, 230, 400), "scholomance": (300, 230, 360)}
